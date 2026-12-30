"""Пошаговая доработка Пивоварни по флорентийским референсам.

Этапы:
  1. blocking  — крупные объёмы и архитектурные проёмы;
  2. instances — повторяющиеся детали через связанные инстансы.
  3. pbr       — процедурные PBR-материалы без изменения света.
  4. lighting  — закатный свет, небо и заполнение интерьеров.
Камера, масштаб и основание 4 x 4 берутся из проверенного sprite-пайплайна
и не изменяются.

Запуск:
    blender --background --factory-startup --python blender/build_brewery_upgrade.py -- --stage blocking
    blender --background --factory-startup --python blender/build_brewery_upgrade.py -- --stage instances
    blender --background --factory-startup --python blender/build_brewery_upgrade.py -- --stage pbr
    blender --background --factory-startup --python blender/build_brewery_upgrade.py -- --stage lighting
"""

import math
import os
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Matrix, Vector


HERE = Path(__file__).resolve().parent
WORKSPACE = HERE.parent
EXPORT = HERE / "brewery_lvl1_export.blend"
OUT_DIR = HERE / "brewery_upgrade"

STAGE = "blocking"
RES = 1024
SAMPLES = 48


def parse_args():
    global STAGE, RES, SAMPLES
    argv = sys.argv
    if "--" in argv:
        argv = argv[argv.index("--") + 1:]
    else:
        argv = []
    index = 0
    while index < len(argv):
        key = argv[index]
        value = argv[index + 1] if index + 1 < len(argv) else ""
        if key == "--stage":
            STAGE = value
        elif key == "--res":
            RES = int(value)
        elif key == "--samples":
            SAMPLES = int(value)
        index += 2
    if STAGE not in {"blocking", "instances", "pbr", "lighting"}:
        raise SystemExit("Поддерживаются этапы blocking, instances, pbr и lighting")


parse_args()


def srgb_channel(value):
    value = value / 255.0
    return value / 12.92 if value <= 0.04045 else ((value + 0.055) / 1.055) ** 2.4


def color_from_hex(value):
    value = value.lstrip("#")
    return (
        srgb_channel(int(value[0:2], 16)),
        srgb_channel(int(value[2:4], 16)),
        srgb_channel(int(value[4:6], 16)),
        1.0,
    )


def make_blocking_material(name, color, roughness=0.82, metallic=0.0):
    """Плоский глиняный материал: без финального PBR и процедурных текстур."""
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    material.diffuse_color = color_from_hex(color)
    bsdf = next(node for node in material.node_tree.nodes if node.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = color_from_hex(color)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    return material


def camera_signature(camera):
    return {
        "name": camera.name,
        "type": camera.data.type,
        "location": tuple(round(float(v), 8) for v in camera.location),
        "rotation": tuple(round(float(v), 8) for v in camera.rotation_euler),
        "scale": tuple(round(float(v), 8) for v in camera.scale),
        "ortho_scale": round(float(camera.data.ortho_scale), 8),
        "lens": round(float(camera.data.lens), 8),
        "sensor_width": round(float(camera.data.sensor_width), 8),
        "sensor_fit": str(camera.data.sensor_fit),
    }


def light_signature(scene):
    result = {}
    for light in scene.objects:
        if light.type != "LIGHT":
            continue
        result[light.name] = {
            "type": light.data.type,
            "location": tuple(round(float(v), 8) for v in light.location),
            "rotation": tuple(round(float(v), 8) for v in light.rotation_euler),
            "energy": round(float(light.data.energy), 5),
            "color": tuple(round(float(v), 6) for v in light.data.color),
        }
    return result


def link_to_collection(obj, collection):
    for old in list(obj.users_collection):
        old.objects.unlink(obj)
    collection.objects.link(obj)


def new_mesh_object(
    name, verts, faces, material, origin=(0.0, 0.0, 0.0), yaw=0.0,
    smooth=False, bevel=0.0, parent=None,
):
    mesh = bpy.data.meshes.new(name + "_mesh")
    mesh.from_pydata(verts, [], faces)
    mesh.validate()
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    brewery.objects.link(obj)
    obj.location = origin
    obj.rotation_euler = (0.0, 0.0, yaw)
    if material is not None:
        mesh.materials.append(material)
    if parent is not None:
        obj.parent = parent
    if smooth:
        for polygon in mesh.polygons:
            polygon.use_smooth = True
    if bevel > 0.0:
        add_bevel(obj, bevel)
    return obj


def add_bevel(obj, width, segments=2, angle=38.0):
    modifier = obj.modifiers.new("Blocking_Soft_Edges", "BEVEL")
    modifier.width = width
    modifier.segments = segments
    modifier.limit_method = "ANGLE"
    modifier.angle_limit = math.radians(angle)
    modifier.harden_normals = True
    return modifier


def add_box(name, center, dims, material, yaw=0.0, bevel=0.0, parent=None):
    cx, cy, cz = center
    dx, dy, dz = (dim * 0.5 for dim in dims)
    verts = [
        (cx - dx, cy - dy, cz - dz), (cx + dx, cy - dy, cz - dz),
        (cx + dx, cy + dy, cz - dz), (cx - dx, cy + dy, cz - dz),
        (cx - dx, cy - dy, cz + dz), (cx + dx, cy - dy, cz + dz),
        (cx + dx, cy + dy, cz + dz), (cx - dx, cy + dy, cz + dz),
    ]
    faces = [
        (0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4),
        (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7),
    ]
    return new_mesh_object(name, verts, faces, material, yaw=yaw, bevel=bevel, parent=parent)


def recalc_normals(obj):
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()


def apply_modifier(obj, modifier):
    for selected in list(bpy.context.selected_objects):
        selected.select_set(False)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.modifier_apply(modifier=modifier.name)
    obj.select_set(False)


def boolean_cut(target, cutter):
    modifier = target.modifiers.new("Blocking_Opening", "BOOLEAN")
    modifier.operation = "DIFFERENCE"
    modifier.solver = "EXACT"
    modifier.object = cutter
    apply_modifier(target, modifier)
    bpy.data.objects.remove(cutter, do_unlink=True)


def add_cylinder(
    name, radius, depth, center, material, segments=32, smooth=True,
    bevel=0.0, yaw=0.0, parent=None,
):
    verts = []
    for z in (-depth * 0.5, depth * 0.5):
        for index in range(segments):
            angle = 2.0 * math.pi * index / segments
            verts.append((radius * math.cos(angle), radius * math.sin(angle), z))
    faces = []
    for index in range(segments):
        nxt = (index + 1) % segments
        faces.append((index, nxt, segments + nxt, segments + index))
    faces.append(tuple(reversed(range(segments))))
    faces.append(tuple(range(segments, segments * 2)))
    obj = new_mesh_object(
        name, verts, faces, material, origin=center, yaw=yaw, bevel=bevel, parent=parent,
    )
    if smooth:
        for index, polygon in enumerate(obj.data.polygons):
            polygon.use_smooth = index < segments
    recalc_normals(obj)
    return obj


def add_cylinder_between(name, point_a, point_b, radius, material, segments=10, parent=None):
    point_a = Vector(point_a)
    point_b = Vector(point_b)
    delta = point_b - point_a
    depth = delta.length
    if depth <= 1e-6:
        return None
    quat = Vector((0.0, 0.0, 1.0)).rotation_difference(delta.normalized())
    verts = []
    for z in (-depth * 0.5, depth * 0.5):
        for index in range(segments):
            angle = 2.0 * math.pi * index / segments
            verts.append((radius * math.cos(angle), radius * math.sin(angle), z))
    faces = []
    for index in range(segments):
        nxt = (index + 1) % segments
        faces.append((index, nxt, segments + nxt, segments + index))
    faces.append(tuple(reversed(range(segments))))
    faces.append(tuple(range(segments, segments * 2)))
    obj = new_mesh_object(name, verts, faces, material, origin=(point_a + point_b) * 0.5, parent=parent)
    obj.rotation_mode = "QUATERNION"
    obj.rotation_quaternion = quat
    for polygon in obj.data.polygons:
        polygon.use_smooth = True
    recalc_normals(obj)
    return obj


def add_sphere(name, radius, center, material, segments=28, rings=16, scale=None, parent=None):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segments, v_segments=rings, radius=radius)
    mesh = bpy.data.meshes.new(name + "_mesh")
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    brewery.objects.link(obj)
    obj.location = center
    if scale is not None:
        obj.scale = scale
    if material is not None:
        mesh.materials.append(material)
    if parent is not None:
        obj.parent = parent
    for polygon in mesh.polygons:
        polygon.use_smooth = True
    return obj


def add_lathe_vertical(name, center_xy, rings, material, segments=28, bevel=0.0, parent=None):
    """Тело вращения вокруг Z: клёпки/обручи бочек и округлые чаны."""
    verts = []
    for z, radius in rings:
        for index in range(segments):
            angle = 2.0 * math.pi * index / segments
            verts.append((radius * math.cos(angle), radius * math.sin(angle), z))
    ring_count = len(rings)
    faces = []
    for ring in range(ring_count - 1):
        for index in range(segments):
            nxt = (index + 1) % segments
            faces.append((
                ring * segments + index, ring * segments + nxt,
                (ring + 1) * segments + nxt, (ring + 1) * segments + index,
            ))
    faces.append(tuple(reversed(range(segments))))
    faces.append(tuple(range((ring_count - 1) * segments, ring_count * segments)))
    obj = new_mesh_object(
        name, verts, faces, material, origin=(center_xy[0], center_xy[1], 0.0),
        bevel=bevel, parent=parent,
    )
    side_faces = (ring_count - 1) * segments
    for index, polygon in enumerate(obj.data.polygons):
        polygon.use_smooth = index < side_faces
    recalc_normals(obj)
    return obj


def add_torus_xz(name, center, major_radius, minor_radius, material, major_segments=24, minor_segments=8, parent=None):
    """Тор в плоскости XZ: ручка пивной кружки на вертикальной вывеске."""
    cx, cy, cz = center
    verts = []
    for index in range(major_segments):
        angle = 2.0 * math.pi * index / major_segments
        radial = Vector((math.cos(angle), 0.0, math.sin(angle)))
        for jndex in range(minor_segments):
            tube = 2.0 * math.pi * jndex / minor_segments
            point = Vector((cx, cy, cz)) + radial * (major_radius + minor_radius * math.cos(tube))
            point.y += minor_radius * math.sin(tube)
            verts.append(tuple(point))
    faces = []
    for index in range(major_segments):
        nxt = (index + 1) % major_segments
        for jndex in range(minor_segments):
            jnext = (jndex + 1) % minor_segments
            faces.append((
                index * minor_segments + jndex, nxt * minor_segments + jndex,
                nxt * minor_segments + jnext, index * minor_segments + jnext,
            ))
    obj = new_mesh_object(name, verts, faces, material, parent=parent, smooth=True)
    recalc_normals(obj)
    return obj


def add_text(name, body, size, center, rotation, material, extrude=0.004, font=None, parent=None):
    curve = bpy.data.curves.new(name + "_font", "FONT")
    curve.body = body
    curve.align_x = "CENTER"
    curve.align_y = "CENTER"
    curve.size = size
    curve.space_character = 1.08
    curve.extrude = extrude
    curve.bevel_depth = 0.0012
    curve.bevel_resolution = 1
    curve.resolution_u = 4
    if font is not None:
        curve.font = font
    obj = bpy.data.objects.new(name, curve)
    brewery.objects.link(obj)
    obj.location = center
    obj.rotation_euler = rotation
    curve.materials.append(material)
    obj.parent = parent
    return obj


def finalize_proto(obj, name):
    """Объект-прототип: применяем фаску и переносим в скрытую коллекцию."""
    for modifier in list(obj.modifiers):
        apply_modifier(obj, modifier)
    obj.parent = None
    obj.name = name
    obj.data.name = name + "_mesh"
    for old_collection in list(obj.users_collection):
        old_collection.objects.unlink(obj)
    prototypes.objects.link(obj)
    return obj


def spawn_instance(proto, label, matrix):
    """Связанный дубликат: новый объект, но те же mesh-данные, что у прототипа."""
    name = "INST_%s_%04d" % (label, len(spawned_instances) + 1)
    obj = bpy.data.objects.new(name, proto.data)
    details.objects.link(obj)
    obj.parent = root
    obj.matrix_world = matrix
    spawned_instances.append(obj)
    return obj


def make_frame_matrix(x_axis, y_axis, z_axis, origin, length=1.0):
    """Матрица ската: X — вдоль карниза, Y — вверх по скату, Z — наружу."""
    return Matrix((
        (x_axis.x, y_axis.x * length, z_axis.x, origin.x),
        (x_axis.y, y_axis.y * length, z_axis.y, origin.y),
        (x_axis.z, y_axis.z * length, z_axis.z, origin.z),
        (0.0, 0.0, 0.0, 1.0),
    ))


def add_combined_boxes(name, parts, material, bevel=0.0):
    """Несколько коробок одним мешем: створка ставни с рамой и ламелями."""
    verts = []
    faces = []
    box_faces = [
        (0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4),
        (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7),
    ]
    for center, dims in parts:
        cx, cy, cz = center
        dx, dy, dz = (value * 0.5 for value in dims)
        base = len(verts)
        verts.extend([
            (cx - dx, cy - dy, cz - dz), (cx + dx, cy - dy, cz - dz),
            (cx + dx, cy + dy, cz - dz), (cx - dx, cy + dy, cz - dz),
            (cx - dx, cy - dy, cz + dz), (cx + dx, cy - dy, cz + dz),
            (cx + dx, cy + dy, cz + dz), (cx - dx, cy + dy, cz + dz),
        ])
        for face in box_faces:
            faces.append(tuple(base + index for index in face))
    obj = new_mesh_object(name, verts, faces, material, bevel=bevel, parent=None)
    recalc_normals(obj)
    return obj


def add_arch_band(name, radius, thickness, y_front=-0.055, y_back=0.015, material=None, arc_segments=16):
    """Полукольцевая аркада: передняя грань, тыльная грань, щёки и торцы."""
    inner = radius
    outer = radius + thickness
    verts = []
    for y_value in (y_front, y_back):
        for index in range(arc_segments + 1):
            angle = math.pi * index / arc_segments
            for current_radius in (inner, outer):
                verts.append((
                    current_radius * math.cos(angle), y_value, current_radius * math.sin(angle),
                ))
    stride = (arc_segments + 1) * 2

    def vertex(row, index, kind):
        return row * stride + index * 2 + kind

    faces = []
    for index in range(arc_segments):
        faces.append((vertex(0, index, 0), vertex(0, index, 1), vertex(0, index + 1, 1), vertex(0, index + 1, 0)))
        faces.append((vertex(1, index + 1, 0), vertex(1, index + 1, 1), vertex(1, index, 1), vertex(1, index, 0)))
        faces.append((vertex(0, index, 1), vertex(1, index, 1), vertex(1, index + 1, 1), vertex(0, index + 1, 1)))
        faces.append((vertex(0, index + 1, 0), vertex(1, index + 1, 0), vertex(1, index, 0), vertex(0, index, 0)))
    faces.append((vertex(0, 0, 0), vertex(0, 0, 1), vertex(1, 0, 1), vertex(1, 0, 0)))
    faces.append((vertex(0, arc_segments, 1), vertex(0, arc_segments, 0), vertex(1, arc_segments, 0), vertex(1, arc_segments, 1)))
    obj = new_mesh_object(name, verts, faces, material, parent=None)
    recalc_normals(obj)
    return obj


def make_arch_family(prefix, radius, thickness, spring, bottom, with_sill=True, material=None):
    """Семейство прототипов обрамления: локальный ноль по Z — центр арки."""
    material = material or clay_stone
    jamb_height = spring - bottom
    jamb = add_box(
        prefix + "_Jamb", (0.0, -0.020, -jamb_height * 0.5),
        (thickness, 0.070, jamb_height), material, bevel=0.008,
    )
    impost = add_box(
        prefix + "_Impost", (0.0, -0.020, -0.012),
        (thickness * 1.45, 0.082, 0.045), material, bevel=0.006,
    )
    archivolt = add_arch_band(prefix + "_Archivolt", radius, thickness, material=material)
    keystone = add_box(
        prefix + "_Keystone", (0.0, -0.020, radius + thickness * 0.72),
        (max(0.075, thickness * 1.55), 0.094, thickness * 1.20), material, bevel=0.007,
    )
    family = {
        "jamb": finalize_proto(jamb, "PROTO_" + prefix + "_Jamb"),
        "impost": finalize_proto(impost, "PROTO_" + prefix + "_Impost"),
        "archivolt": finalize_proto(archivolt, "PROTO_" + prefix + "_Archivolt"),
        "keystone": finalize_proto(keystone, "PROTO_" + prefix + "_Keystone"),
        "sill": None,
        "height": jamb_height,
    }
    if with_sill:
        sill = add_box(
            prefix + "_Sill", (0.0, -0.020, -jamb_height - 0.026),
            (radius * 2.0 + thickness * 2.0 + 0.085, 0.105, 0.046), material, bevel=0.008,
        )
        family["sill"] = finalize_proto(sill, "PROTO_" + prefix + "_Sill")
    return family


def place_arch_instances(label, family, openings):
    """Ставит связанные обрамления в проёмы с общей локальной геометрией."""
    for spec in openings:
        base = Matrix.Translation((spec["face_x"], spec["face_y"], spec["spring"])) @ Matrix.Rotation(spec["yaw"], 4, "Z")
        offset = spec["radius"] + spec["thickness"] * 0.5
        for side in (-1.0, 1.0):
            part_matrix = base @ Matrix.Translation((side * offset, 0.0, 0.0))
            spawn_instance(family["jamb"], label + "_Jamb", part_matrix)
            spawn_instance(family["impost"], label + "_Impost", part_matrix)
        spawn_instance(family["archivolt"], label + "_Archivolt", base)
        spawn_instance(family["keystone"], label + "_Keystone", base)
        if family["sill"] is not None:
            spawn_instance(family["sill"], label + "_Sill", base)


def arch_profile(radius, spring_z, bottom_z, arc_segments=16):
    points = [(-radius, bottom_z), (radius, bottom_z), (radius, spring_z)]
    for index in range(1, arc_segments + 1):
        angle = math.pi * index / arc_segments
        points.append((radius * math.cos(angle), spring_z + radius * math.sin(angle)))
    return points


def add_arch_prism(name, radius, spring_z, bottom_z, y_front, y_back, face, yaw, arc_segments=16):
    points = arch_profile(radius, spring_z, bottom_z, arc_segments)
    count = len(points)
    verts = [(x, y_front, z) for x, z in points] + [(x, y_back, z) for x, z in points]
    faces = [tuple(reversed(range(count))), tuple(range(count, count * 2))]
    for index in range(count):
        nxt = (index + 1) % count
        faces.append((index, nxt, count + nxt, count + index))
    obj = new_mesh_object(name, verts, faces, None, origin=face, yaw=yaw, parent=root)
    recalc_normals(obj)
    return obj


def add_arch_glass(name, radius, spring_z, bottom_z, local_y, face, yaw, material, arc_segments=16):
    points = arch_profile(radius, spring_z, bottom_z, arc_segments)
    verts = [(x, local_y, z) for x, z in points]
    obj = new_mesh_object(
        name, verts, [tuple(range(len(verts)))], material, origin=face, yaw=yaw, parent=root,
    )
    return obj


def regular_prism(name, sides, radius, z_bottom, z_top, phase, material, bevel=0.0, parent=None):
    verts = []
    for z in (z_bottom, z_top):
        for index in range(sides):
            angle = phase + 2.0 * math.pi * index / sides
            verts.append((radius * math.cos(angle), radius * math.sin(angle), z))
    faces = [tuple(reversed(range(sides))), tuple(range(sides, sides * 2))]
    for index in range(sides):
        nxt = (index + 1) % sides
        faces.append((index, nxt, sides + nxt, sides + index))
    obj = new_mesh_object(name, verts, faces, material, parent=parent, bevel=bevel)
    recalc_normals(obj)
    return obj


def radial_pyramid(name, sides, radius_bottom, radius_top, z_bottom, z_top, phase, material, parent=None):
    verts = []
    for z, radius in ((z_bottom, radius_bottom), (z_top, radius_top)):
        for index in range(sides):
            angle = phase + 2.0 * math.pi * index / sides
            verts.append((radius * math.cos(angle), radius * math.sin(angle), z))
    faces = [tuple(reversed(range(sides))), tuple(range(sides, sides * 2))]
    for index in range(sides):
        nxt = (index + 1) % sides
        faces.append((index, nxt, sides + nxt, sides + index))
    obj = new_mesh_object(name, verts, faces, material, parent=parent)
    recalc_normals(obj)
    return obj


# ---------------------------------------------------------------------------
# Сцена, защита камеры и материаловедение блокинга
# ---------------------------------------------------------------------------

bpy.ops.wm.open_mainfile(filepath=str(EXPORT))
scene = bpy.context.scene
camera = scene.camera
if camera is None:
    raise RuntimeError("В brewery_lvl1_export.blend нет камеры")
CAMERA_BEFORE = camera_signature(camera)
LIGHTS_BEFORE = light_signature(scene)

# Удаляем только геометрию старой Пивоварни. Camera/Light и их коллекция
# TemplateRig остаются нетронутыми.
for obj in list(bpy.data.objects):
    if obj.type in {"CAMERA", "LIGHT"}:
        continue
    bpy.data.objects.remove(obj, do_unlink=True)
for collection in list(bpy.data.collections):
    if any(obj.type in {"CAMERA", "LIGHT"} for obj in collection.objects):
        continue
    bpy.data.collections.remove(collection)
for material in list(bpy.data.materials):
    if material.users == 0:
        bpy.data.materials.remove(material)
for datablocks in (bpy.data.meshes, bpy.data.curves):
    for datablock in list(datablocks):
        if datablock.users == 0:
            datablocks.remove(datablock)

brewery = bpy.data.collections.new("Brewery_Upgrade")
scene.collection.children.link(brewery)
root = bpy.data.objects.new("Brewery_Upgrade_Root", None)
root.empty_display_type = "PLAIN_AXES"
root.empty_display_size = 0.25
brewery.objects.link(root)
root["stage"] = STAGE
root["reference"] = "florence_tuscany_19_visuals.png"
root["style"] = "Florentine palazzo brewery / campanile"
root["base_width_m"] = 4.0
root["base_depth_m"] = 4.0
root["camera_locked"] = True

# Повторяющиеся детали: сами прототипы лежат в отдельной скрытой коллекции,
# а на фасады ставятся связанные дубликаты (у них общие mesh-данные).
prototypes = bpy.data.collections.new("Brewery_Upgrade_Prototypes")
scene.collection.children.link(prototypes)
details = bpy.data.collections.new("Brewery_Upgrade_Details")
brewery.children.link(details)
spawned_instances = []

# Глиняные тона блокинга: архитектура, кровля, проёмы и интерьер.
clay = make_blocking_material("BLK_Main_Clay", "#C9C0B0", roughness=0.80)
clay_roof = make_blocking_material("BLK_Roof_Clay", "#A79882", roughness=0.86)
clay_stone = make_blocking_material("BLK_Trim_Clay", "#D8CEBC", roughness=0.76)
clay_dark = make_blocking_material("BLK_Opening_Clay", "#2D2823", roughness=0.93)
clay_interior = make_blocking_material("BLK_Interior_Clay", "#655747", roughness=0.92)
clay_copper = make_blocking_material("BLK_Brew_Clay", "#9C6747", roughness=0.55, metallic=0.24)
clay_gold = make_blocking_material("BLK_Gold_Clay", "#C99A45", roughness=0.42, metallic=0.34)
clay_wood = make_blocking_material("BLK_Oak_Clay", "#5A3D28", roughness=0.80)
clay_foam = make_blocking_material("BLK_Foam_Clay", "#F1E5CE", roughness=0.82)
clay_green = make_blocking_material("BLK_Shutter_Clay", "#3E5944", roughness=0.70)
clay_tile = make_blocking_material("BLK_TileRoll_Clay", "#B2A087", roughness=0.86)

serif_font = bpy.data.fonts.load(
    str(WORKSPACE / "assets" / "fonts" / "CormorantGaramond-Bold.ttf"), check_existing=True,
)


# ---------------------------------------------------------------------------
# Шаг 3: процедурные PBR-материалы
# ---------------------------------------------------------------------------

def new_pbr_material(name):
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    material.use_backface_culling = False
    nodes = material.node_tree.nodes
    links = material.node_tree.links
    bsdf = next(node for node in nodes if node.type == "BSDF_PRINCIPLED")
    return material, nodes, links, bsdf


def set_color_ramp(ramp_node, colors):
    """Заполняет ColorRamp цветами из sRGB-палитры (перевод в linear)."""
    ordered = sorted(colors, key=lambda item: item[0])
    elements = ramp_node.color_ramp.elements
    ramp_node.color_ramp.interpolation = "LINEAR"
    elements[0].position = ordered[0][0]
    elements[0].color = color_from_hex(ordered[0][1])
    elements[1].position = ordered[-1][0]
    elements[1].color = color_from_hex(ordered[-1][1])
    for position, hex_color in ordered[1:-1]:
        element = elements.new(position)
        element.color = color_from_hex(hex_color)


def make_noise_pbr(
    name, colors, *, noise_scale=4.0, noise_detail=6.0, noise_roughness=0.6,
    distortion=0.2, metallic=0.0, metallic_range=None, roughness_range=(0.7, 0.85), bump_strength=0.1,
    bump_distance=0.01, bump_scale=40.0, bump_detail=3.0, mapping_scale=None,
    coat=0.0, coat_roughness=0.1, emission_hex=None, emission_strength=0.0,
):
    material, nodes, links, bsdf = new_pbr_material(name)
    geometry = nodes.new("ShaderNodeNewGeometry")
    geometry.location = (-1050, 150)
    vector_source = geometry.outputs["Position"]
    if mapping_scale is not None:
        mapping = nodes.new("ShaderNodeMapping")
        mapping.location = (-860, 150)
        mapping.inputs["Scale"].default_value = mapping_scale
        links.new(vector_source, mapping.inputs["Vector"])
        vector_source = mapping.outputs["Vector"]

    noise = nodes.new("ShaderNodeTexNoise")
    noise.location = (-660, 230)
    noise.inputs["Scale"].default_value = noise_scale
    noise.inputs["Detail"].default_value = noise_detail
    noise.inputs["Roughness"].default_value = noise_roughness
    noise.inputs["Distortion"].default_value = distortion
    links.new(vector_source, noise.inputs["Vector"])
    ramp = nodes.new("ShaderNodeValToRGB")
    ramp.location = (-410, 230)
    set_color_ramp(ramp, colors)
    links.new(noise.outputs["Factor"], ramp.inputs["Factor"])
    links.new(ramp.outputs["Color"], bsdf.inputs["Base Color"])

    if metallic_range is None:
        bsdf.inputs["Metallic"].default_value = metallic
    else:
        metallic_map = nodes.new("ShaderNodeMapRange")
        metallic_map.location = (-170, 90)
        metallic_map.inputs["From Min"].default_value = 0.15
        metallic_map.inputs["From Max"].default_value = 0.85
        metallic_map.inputs["To Min"].default_value = metallic_range[0]
        metallic_map.inputs["To Max"].default_value = metallic_range[1]
        links.new(noise.outputs["Factor"], metallic_map.inputs["Value"])
        links.new(metallic_map.outputs["Result"], bsdf.inputs["Metallic"])
    if roughness_range is None:
        bsdf.inputs["Roughness"].default_value = 0.7
    else:
        roughness_map = nodes.new("ShaderNodeMapRange")
        roughness_map.location = (-170, -30)
        roughness_map.inputs["From Min"].default_value = 0.0
        roughness_map.inputs["From Max"].default_value = 1.0
        roughness_map.inputs["To Min"].default_value = roughness_range[0]
        roughness_map.inputs["To Max"].default_value = roughness_range[1]
        links.new(noise.outputs["Factor"], roughness_map.inputs["Value"])
        links.new(roughness_map.outputs["Result"], bsdf.inputs["Roughness"])

    if bump_strength > 0.0:
        bump_noise = nodes.new("ShaderNodeTexNoise")
        bump_noise.location = (-660, -250)
        bump_noise.inputs["Scale"].default_value = bump_scale
        bump_noise.inputs["Detail"].default_value = bump_detail
        bump_noise.inputs["Roughness"].default_value = 0.58
        bump_noise.inputs["Distortion"].default_value = 0.15
        links.new(vector_source, bump_noise.inputs["Vector"])
        bump = nodes.new("ShaderNodeBump")
        bump.location = (-170, -250)
        bump.inputs["Strength"].default_value = bump_strength
        bump.inputs["Distance"].default_value = bump_distance
        links.new(bump_noise.outputs["Factor"], bump.inputs["Height"])
        links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])

    if coat > 0.0:
        bsdf.inputs["Coat Weight"].default_value = coat
        bsdf.inputs["Coat Roughness"].default_value = coat_roughness
    if emission_hex is not None:
        bsdf.inputs["Emission Color"].default_value = color_from_hex(emission_hex)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    material.diffuse_color = color_from_hex(sorted(colors)[len(colors) // 2][1])
    return material


def make_masonry_pbr(
    name, color_a, color_b, mortar, *, brick_width=0.46, row_height=0.23, mortar_size=0.008,
    roughness_range=(0.78, 0.9), bump_strength=0.26, bump_distance=0.016,
    micro_scale=44.0, mottle_scale=3.0,
):
    """Каменная кладка: Brick Texture по (x+y, z) + шумовая вариация и швы."""
    material, nodes, links, bsdf = new_pbr_material(name)
    geometry = nodes.new("ShaderNodeNewGeometry")
    geometry.location = (-1120, 160)
    position = geometry.outputs["Position"]
    separate = nodes.new("ShaderNodeSeparateXYZ")
    separate.location = (-940, 160)
    links.new(position, separate.inputs["Vector"])
    add_xy = nodes.new("ShaderNodeMath")
    add_xy.operation = "ADD"
    add_xy.location = (-750, 240)
    links.new(separate.outputs["X"], add_xy.inputs[0])
    links.new(separate.outputs["Y"], add_xy.inputs[1])
    combine = nodes.new("ShaderNodeCombineXYZ")
    combine.location = (-560, 240)
    links.new(add_xy.outputs[0], combine.inputs["X"])
    links.new(separate.outputs["Z"], combine.inputs["Y"])
    combine.inputs["Z"].default_value = 0.0

    brick = nodes.new("ShaderNodeTexBrick")
    brick.location = (-370, 260)
    brick.offset = 0.5
    brick.offset_frequency = 2
    brick.inputs["Vector"].default_value = (0.0, 0.0, 0.0)
    links.new(combine.outputs["Vector"], brick.inputs["Vector"])
    brick.inputs["Color1"].default_value = color_from_hex(color_a)
    brick.inputs["Color2"].default_value = color_from_hex(color_b)
    brick.inputs["Mortar"].default_value = color_from_hex(mortar)
    brick.inputs["Scale"].default_value = 1.0
    brick.inputs["Mortar Size"].default_value = mortar_size
    brick.inputs["Mortar Smooth"].default_value = 0.22
    brick.inputs["Bias"].default_value = 0.0
    brick.inputs["Brick Width"].default_value = brick_width
    brick.inputs["Row Height"].default_value = row_height

    mottle_noise = nodes.new("ShaderNodeTexNoise")
    mottle_noise.location = (-750, -140)
    mottle_noise.inputs["Scale"].default_value = mottle_scale
    mottle_noise.inputs["Detail"].default_value = 4.0
    mottle_noise.inputs["Roughness"].default_value = 0.55
    mottle_noise.inputs["Distortion"].default_value = 0.25
    links.new(position, mottle_noise.inputs["Vector"])
    brightness_map = nodes.new("ShaderNodeMapRange")
    brightness_map.location = (-540, -100)
    brightness_map.inputs["From Min"].default_value = 0.20
    brightness_map.inputs["From Max"].default_value = 0.80
    brightness_map.inputs["To Min"].default_value = 0.82
    brightness_map.inputs["To Max"].default_value = 1.10
    links.new(mottle_noise.outputs["Factor"], brightness_map.inputs["Value"])
    hsv = nodes.new("ShaderNodeHueSaturation")
    hsv.location = (-80, 200)
    hsv.inputs["Hue"].default_value = 0.5
    hsv.inputs["Saturation"].default_value = 1.0
    hsv.inputs["Value"].default_value = 1.0
    hsv.inputs["Factor"].default_value = 1.0
    links.new(brick.outputs["Color"], hsv.inputs["Color"])
    links.new(brightness_map.outputs["Result"], hsv.inputs["Value"])
    links.new(hsv.outputs["Color"], bsdf.inputs["Base Color"])

    roughness_map = nodes.new("ShaderNodeMapRange")
    roughness_map.location = (-540, -300)
    roughness_map.inputs["From Min"].default_value = 0.2
    roughness_map.inputs["From Max"].default_value = 0.8
    roughness_map.inputs["To Min"].default_value = roughness_range[0]
    roughness_map.inputs["To Max"].default_value = roughness_range[1]
    links.new(mottle_noise.outputs["Factor"], roughness_map.inputs["Value"])
    links.new(roughness_map.outputs["Result"], bsdf.inputs["Roughness"])
    bsdf.inputs["Metallic"].default_value = 0.0

    micro_noise = nodes.new("ShaderNodeTexNoise")
    micro_noise.location = (-750, -520)
    micro_noise.inputs["Scale"].default_value = micro_scale
    micro_noise.inputs["Detail"].default_value = 3.0
    micro_noise.inputs["Roughness"].default_value = 0.55
    micro_noise.inputs["Distortion"].default_value = 0.1
    links.new(position, micro_noise.inputs["Vector"])
    joint_bump = nodes.new("ShaderNodeBump")
    joint_bump.location = (-350, -480)
    joint_bump.inputs["Strength"].default_value = bump_strength
    joint_bump.inputs["Distance"].default_value = bump_distance
    links.new(brick.outputs["Factor"], joint_bump.inputs["Height"])
    micro_bump = nodes.new("ShaderNodeBump")
    micro_bump.location = (-100, -440)
    micro_bump.inputs["Strength"].default_value = 0.16
    micro_bump.inputs["Distance"].default_value = bump_distance * 0.55
    links.new(micro_noise.outputs["Factor"], micro_bump.inputs["Height"])
    links.new(joint_bump.outputs["Normal"], micro_bump.inputs["Normal"])
    links.new(micro_bump.outputs["Normal"], bsdf.inputs["Normal"])
    material.diffuse_color = color_from_hex(color_a)
    return material


def make_glass_pbr(name):
    material, nodes, links, bsdf = new_pbr_material(name)
    geometry = nodes.new("ShaderNodeNewGeometry")
    geometry.location = (-800, 160)
    noise = nodes.new("ShaderNodeTexNoise")
    noise.location = (-580, 180)
    noise.inputs["Scale"].default_value = 5.5
    noise.inputs["Detail"].default_value = 3.0
    noise.inputs["Roughness"].default_value = 0.5
    noise.inputs["Distortion"].default_value = 0.35
    links.new(geometry.outputs["Position"], noise.inputs["Vector"])
    ramp = nodes.new("ShaderNodeValToRGB")
    ramp.location = (-340, 180)
    set_color_ramp(ramp, [(0.22, "#6B2A10"), (0.52, "#B95820"), (0.80, "#F1A14B"), (0.94, "#FFD083")])
    links.new(noise.outputs["Factor"], ramp.inputs["Factor"])
    links.new(ramp.outputs["Color"], bsdf.inputs["Emission Color"])
    bsdf.inputs["Base Color"].default_value = color_from_hex("#3B1A0F")
    bsdf.inputs["Metallic"].default_value = 0.0
    bsdf.inputs["Roughness"].default_value = 0.16
    bsdf.inputs["IOR"].default_value = 1.45
    bsdf.inputs["Emission Strength"].default_value = 1.35
    bsdf.inputs["Coat Weight"].default_value = 0.14
    bsdf.inputs["Coat Roughness"].default_value = 0.08
    material.diffuse_color = color_from_hex("#C56A2A")
    return material


def apply_pbr_materials():
    """Заменяет плоские глиняные заменители на процедурные PBR-материалы."""
    pbr_carved = make_noise_pbr(
        "PBR_Carved_Travertine",
        [(0.18, "#ECDFC9"), (0.45, "#E0CCAF"), (0.72, "#CEB594"), (0.90, "#BC9F78"), (1.0, "#A98C68")],
        noise_scale=4.2, noise_detail=7.0, distortion=0.25, roughness_range=(0.56, 0.76),
        bump_strength=0.11, bump_distance=0.008, bump_scale=42.0, bump_detail=3.0,
    )
    pbr_base_stone = make_noise_pbr(
        "PBR_Travertine_Plinth",
        [(0.16, "#E3D2B6"), (0.45, "#D5C09F"), (0.74, "#C3AA85"), (0.92, "#B29670")],
        noise_scale=4.8, noise_detail=7.0, distortion=0.22, roughness_range=(0.64, 0.82),
        bump_strength=0.14, bump_distance=0.011, bump_scale=36.0, bump_detail=3.0,
    )
    pbr_stucco = make_noise_pbr(
        "PBR_Stucco_Warm",
        [(0.16, "#E9D8BE"), (0.45, "#DCC5A5"), (0.72, "#CEB38E"), (0.90, "#BFA077")],
        noise_scale=3.2, noise_detail=6.0, distortion=0.18, roughness_range=(0.77, 0.90),
        bump_strength=0.07, bump_distance=0.006, bump_scale=62.0, bump_detail=3.0,
    )
    pbr_marble = make_noise_pbr(
        "PBR_Marble_Duomo",
        [(0.16, "#F0E5D5"), (0.42, "#DFCBBA"), (0.66, "#CBB8A6"), (0.82, "#D7B9A2"), (0.95, "#BDB19B")],
        noise_scale=3.6, noise_detail=8.0, distortion=0.8, roughness_range=(0.34, 0.52),
        bump_strength=0.045, bump_distance=0.003, bump_scale=48.0, bump_detail=3.0,
        coat=0.18, coat_roughness=0.10,
    )
    pbr_ground_stone = make_masonry_pbr(
        "PBR_Rustic_Stone",
        "#C2A983", "#B2956E", "#81694F",
        brick_width=0.46, row_height=0.23, mortar_size=0.008,
        roughness_range=(0.78, 0.90), bump_strength=0.27, bump_distance=0.017,
        micro_scale=42.0, mottle_scale=3.0,
    )
    pbr_tower_stone = make_masonry_pbr(
        "PBR_Tower_Ashlar",
        "#D0BD9F", "#BFA98A", "#9C8567",
        brick_width=0.35, row_height=0.185, mortar_size=0.006,
        roughness_range=(0.65, 0.83), bump_strength=0.22, bump_distance=0.014,
        micro_scale=56.0, mottle_scale=4.0,
    )
    pbr_terracotta_roof = make_noise_pbr(
        "PBR_Terracotta_Roof",
        [(0.15, "#742F1E"), (0.38, "#933E29"), (0.62, "#A84F33"), (0.82, "#B65E3C"), (0.95, "#C06B45")],
        noise_scale=7.5, noise_detail=6.0, distortion=0.35, roughness_range=(0.68, 0.84),
        bump_strength=0.20, bump_distance=0.014, bump_scale=27.0, bump_detail=3.0,
    )
    pbr_terracotta_dome = make_noise_pbr(
        "PBR_Terracotta_Dome",
        [(0.15, "#783222"), (0.40, "#97412C"), (0.66, "#AA5035"), (0.85, "#B85E3C"), (0.96, "#C06B46")],
        noise_scale=5.5, noise_detail=7.0, distortion=0.42, roughness_range=(0.63, 0.80),
        bump_strength=0.16, bump_distance=0.012, bump_scale=25.0, bump_detail=3.0,
    )
    pbr_terracotta_tile = make_noise_pbr(
        "PBR_Terracotta_TileRolls",
        [(0.15, "#893A25"), (0.40, "#A64A31"), (0.65, "#B85739"), (0.85, "#C26642")],
        noise_scale=16.0, noise_detail=5.0, distortion=0.30, roughness_range=(0.66, 0.84),
        bump_strength=0.20, bump_distance=0.010, bump_scale=44.0, bump_detail=3.0,
    )
    pbr_copper = make_noise_pbr(
        "PBR_Copper_Aged",
        [(0.15, "#8A4A2B"), (0.40, "#B66B40"), (0.65, "#D48C56"), (0.82, "#E6A56D"), (0.95, "#F0B67E")],
        noise_scale=8.0, noise_detail=5.0, distortion=0.22, metallic_range=(0.12, 0.72),
        roughness_range=(0.50, 0.26), bump_strength=0.04, bump_distance=0.003,
        bump_scale=58.0, bump_detail=3.0, coat=0.1, coat_roughness=0.12,
    )
    pbr_brass = make_noise_pbr(
        "PBR_Brass_Fittings",
        [(0.15, "#9C6B2A"), (0.40, "#C08C3C"), (0.62, "#DCAD55"), (0.82, "#ECCB7B"), (0.95, "#F4DDA0")],
        noise_scale=11.0, noise_detail=5.0, distortion=0.20, metallic_range=(0.15, 0.72),
        roughness_range=(0.40, 0.22), bump_strength=0.025, bump_distance=0.002,
        bump_scale=72.0, bump_detail=2.0,
    )
    pbr_gold = make_noise_pbr(
        "PBR_Gold_Gilded",
        [(0.15, "#AE7C32"), (0.40, "#D2A04B"), (0.62, "#E6B966"), (0.82, "#F0CD83"), (0.95, "#F8E1A7")],
        noise_scale=12.0, noise_detail=5.0, distortion=0.20, metallic_range=(0.12, 0.65),
        roughness_range=(0.42, 0.26), bump_strength=0.018, bump_distance=0.0015,
        bump_scale=80.0, bump_detail=2.0,
    )
    pbr_bell = make_noise_pbr(
        "PBR_Bell_Bronze",
        [(0.18, "#281F18"), (0.45, "#4B3525"), (0.68, "#6A4E32"), (0.85, "#4B5C49"), (0.96, "#3A4D40")],
        noise_scale=5.5, noise_detail=7.0, distortion=0.5, metallic_range=(0.30, 0.80),
        roughness_range=(0.64, 0.35), bump_strength=0.05, bump_distance=0.004,
        bump_scale=52.0, bump_detail=3.0,
    )
    pbr_iron = make_noise_pbr(
        "PBR_Wrought_Iron",
        [(0.15, "#181715"), (0.45, "#292520"), (0.70, "#3A322A"), (0.88, "#4A392A"), (0.97, "#5F452E")],
        noise_scale=14.0, noise_detail=5.0, distortion=0.25, metallic_range=(0.35, 0.80),
        roughness_range=(0.66, 0.42), bump_strength=0.05, bump_distance=0.004,
        bump_scale=62.0, bump_detail=3.0,
    )
    pbr_oak = make_noise_pbr(
        "PBR_Oak_Wood",
        [(0.15, "#2A1C13"), (0.40, "#442E20"), (0.65, "#5B3D28"), (0.85, "#704D31"), (0.96, "#7D5939")],
        noise_scale=3.0, noise_detail=6.0, distortion=0.35, roughness_range=(0.55, 0.74),
        bump_strength=0.09, bump_distance=0.007, bump_scale=50.0, bump_detail=3.0,
        mapping_scale=(6.5, 6.5, 1.25),
    )
    pbr_shutter = make_noise_pbr(
        "PBR_Green_PaintedWood",
        [(0.15, "#273A2E"), (0.40, "#304937"), (0.65, "#3A5440"), (0.85, "#435F49"), (0.94, "#36543F")],
        noise_scale=4.2, noise_detail=6.0, distortion=0.25, roughness_range=(0.42, 0.58),
        bump_strength=0.04, bump_distance=0.004, bump_scale=55.0, bump_detail=3.0,
        mapping_scale=(8.0, 8.0, 1.3),
    )
    pbr_ivory = make_noise_pbr(
        "PBR_Ivory_Paint",
        [(0.20, "#E5D5B8"), (0.50, "#F3E6CC"), (0.80, "#DECAA8")],
        noise_scale=15.0, noise_detail=4.0, distortion=0.15, roughness_range=(0.50, 0.63),
        bump_strength=0.015, bump_distance=0.002, bump_scale=68.0, bump_detail=2.0,
    )
    pbr_soot = make_noise_pbr(
        "PBR_Soot_Charcoal",
        [(0.20, "#0B0907"), (0.55, "#17130F"), (0.85, "#241C14")],
        noise_scale=10.0, noise_detail=4.0, distortion=0.2, roughness_range=(0.84, 0.95),
        bump_strength=0.06, bump_distance=0.004, bump_scale=60.0, bump_detail=3.0,
    )
    pbr_interior_plaster = make_noise_pbr(
        "PBR_Interior_Plaster",
        [(0.15, "#715138"), (0.45, "#916A48"), (0.72, "#B0845A"), (0.90, "#C19667")],
        noise_scale=4.0, noise_detail=6.0, distortion=0.35, roughness_range=(0.78, 0.90),
        bump_strength=0.08, bump_distance=0.007, bump_scale=52.0, bump_detail=3.0,
    )
    pbr_interior_floor = make_noise_pbr(
        "PBR_Interior_Floor",
        [(0.20, "#443326"), (0.50, "#5F4A38"), (0.80, "#775C45")],
        noise_scale=6.0, noise_detail=6.0, distortion=0.25, roughness_range=(0.65, 0.82),
        bump_strength=0.10, bump_distance=0.007, bump_scale=38.0, bump_detail=3.0,
    )
    pbr_recess = make_noise_pbr(
        "PBR_Dark_Stone_Recess",
        [(0.20, "#2E261E"), (0.50, "#453427"), (0.80, "#59432F")],
        noise_scale=5.0, noise_detail=6.0, distortion=0.25, roughness_range=(0.80, 0.92),
        bump_strength=0.10, bump_distance=0.007, bump_scale=42.0, bump_detail=3.0,
    )
    pbr_glass = make_glass_pbr("PBR_Amber_Glass")

    pbr_materials = [
        pbr_carved, pbr_base_stone, pbr_stucco, pbr_marble, pbr_ground_stone,
        pbr_tower_stone, pbr_terracotta_roof, pbr_terracotta_dome, pbr_terracotta_tile,
        pbr_copper, pbr_brass, pbr_gold, pbr_bell, pbr_iron, pbr_oak, pbr_shutter,
        pbr_ivory, pbr_soot, pbr_interior_plaster, pbr_interior_floor, pbr_recess, pbr_glass,
    ]
    pbr_by_old = {
        clay.name: pbr_stucco, clay_roof.name: pbr_terracotta_roof,
        clay_stone.name: pbr_carved, clay_dark.name: pbr_soot,
        clay_interior.name: pbr_interior_plaster, clay_copper.name: pbr_copper,
        clay_gold.name: pbr_gold, clay_wood.name: pbr_oak,
        clay_foam.name: pbr_ivory, clay_green.name: pbr_shutter,
        clay_tile.name: pbr_terracotta_tile,
    }

    def source_material_name(data):
        for material in data.materials:
            if material is not None:
                return material.name
        return ""

    def target_for(old_name, raw_name):
        name = raw_name[:-5] if raw_name.endswith("_mesh") else raw_name
        if old_name == clay.name:
            if name.startswith("Ground_Wall"):
                return pbr_ground_stone
            if name.startswith("Upper_Storey_Stucco"):
                return pbr_stucco
            if name in {"Tower_Shaft", "Tower_Belfry"}:
                return pbr_tower_stone
            if name in {"Tower_Belfry_Floor", "Tower_Belfry_Ceiling", "Tower_Sill_Band",
                        "Entablature_Frieze", "String_Course_Fillet"}:
                return pbr_carved
            if name == "Plinth_Upper_Step":
                return pbr_base_stone
            if name in {"Lantern_Octagonal", "Drum_Octagonal"}:
                return pbr_marble
            return pbr_stucco
        if old_name == clay_roof.name:
            if name.startswith("Cask_") and name.endswith("_Head"):
                return pbr_oak
            if name == "Base_Shadow_Reveal":
                return pbr_recess
            if name == "Dome_Octagonal_Mass":
                return pbr_terracotta_dome
            return pbr_terracotta_roof
        if old_name == clay_stone.name:
            if name == "Plinth_Lower_4x4" or (name.startswith("Kettle_") and name.endswith("_Base")):
                return pbr_base_stone
            return pbr_carved
        if old_name == clay_dark.name:
            if "Glass" in name or "Niche" in name:
                return pbr_glass
            if "Hoop" in name or "Iron" in name or "Hanger" in name:
                return pbr_iron
            if "Clapper" in name:
                return pbr_bell
            if "Mouth" in name:
                return pbr_soot
            if "Bung" in name:
                return pbr_oak
            return pbr_soot
        if old_name == clay_copper.name:
            if name.startswith("Kettle_"):
                return pbr_copper
            if name.startswith("Tower_Bell"):
                return pbr_bell
            return pbr_gold
        if old_name == clay_gold.name:
            if name.startswith("Kettle_"):
                return pbr_brass
            return pbr_gold
        if old_name == clay_interior.name:
            if name == "Interior_Floor":
                return pbr_interior_floor
            return pbr_interior_plaster
        return pbr_by_old.get(old_name)

    assigned = 0
    unmatched = []
    for mesh in bpy.data.meshes:
        if mesh.users <= 0:
            continue
        old_name = source_material_name(mesh)
        target = target_for(old_name, mesh.name)
        if target is None:
            unmatched.append((mesh.name, old_name))
            target = pbr_carved
        mesh.materials.clear()
        mesh.materials.append(target)
        for polygon in mesh.polygons:
            polygon.material_index = 0
        assigned += 1
    curve_count = 0
    for curve in bpy.data.curves:
        if curve.users <= 0:
            continue
        old_name = source_material_name(curve)
        target = target_for(old_name, "Balcony_Nameboard_Text")
        if target is None:
            unmatched.append((curve.name, old_name))
            target = pbr_gold
        curve.materials.clear()
        curve.materials.append(target)
        curve_count += 1

    root["pbr_materials"] = len(pbr_materials)
    root["pbr_assigned_meshes"] = assigned
    print("PBR_MATERIALS", len(pbr_materials))
    print("PBR_ASSIGNED_MESHES", assigned, "PBR_ASSIGNED_CURVES", curve_count)
    print("PBR_UNMATCHED", unmatched[:12])


# ---------------------------------------------------------------------------
# Шаг 4: закатный свет, небо и заполнение интерьеров
# ---------------------------------------------------------------------------

def look_at(obj, target):
    direction = Vector(target) - obj.location
    obj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()


def add_golden_area_light(collection, name, position, target, energy, color_hex, size):
    data = bpy.data.lights.new(name + "_data", "AREA")
    data.energy = energy
    data.color = color_from_hex(color_hex)[:3]
    data.shape = "DISK"
    data.size = size
    obj = bpy.data.objects.new(name, data)
    collection.objects.link(obj)
    obj.location = position
    look_at(obj, target)
    return obj


def setup_golden_hour_world(scene):
    world = bpy.data.worlds.new("GoldenHour_Sky")
    world.use_nodes = True
    nodes = world.node_tree.nodes
    links = world.node_tree.links
    background = next(node for node in nodes if node.type == "BACKGROUND")
    coordinates = nodes.new("ShaderNodeTexCoord")
    coordinates.location = (-900, 120)
    split = nodes.new("ShaderNodeSeparateXYZ")
    split.location = (-700, 120)
    links.new(coordinates.outputs["Generated"], split.inputs["Vector"])
    height = nodes.new("ShaderNodeMapRange")
    height.location = (-500, 120)
    height.inputs["From Min"].default_value = -0.4
    height.inputs["From Max"].default_value = 0.9
    height.inputs["To Min"].default_value = 0.0
    height.inputs["To Max"].default_value = 1.0
    links.new(split.outputs["Z"], height.inputs["Value"])
    sky = nodes.new("ShaderNodeValToRGB")
    sky.location = (-270, 120)
    set_color_ramp(sky, [
        (0.00, "#1A1219"), (0.22, "#34222A"), (0.30, "#9A5040"), (0.35, "#EE9C5C"),
        (0.45, "#D38B85"), (0.60, "#8394BB"), (0.80, "#4B6392"), (1.00, "#293C60"),
    ])
    links.new(height.outputs["Result"], sky.inputs["Factor"])
    links.new(sky.outputs["Color"], background.inputs["Color"])
    background.inputs["Strength"].default_value = 0.60
    scene.world = world
    return world


def setup_golden_hour_lighting():
    # Убираем временный студийный свет шаблона, камера остаётся нетронутой.
    for light_obj in [obj for obj in scene.objects if obj.type == "LIGHT"]:
        bpy.data.objects.remove(light_obj, do_unlink=True)
    lighting = bpy.data.collections.new("GoldenHour_Lighting")
    scene.collection.children.link(lighting)

    azimuth = math.radians(-45.0)
    elevation = math.radians(30.0)
    towards_camera = Vector((math.cos(azimuth), math.sin(azimuth), 0.0))
    screen_right = Vector((math.cos(azimuth + math.pi * 0.5), math.sin(azimuth + math.pi * 0.5), 0.0))
    screen_up = Vector((
        -math.sin(elevation) * math.cos(azimuth),
        -math.sin(elevation) * math.sin(azimuth),
        math.cos(elevation),
    ))
    target = Vector((0.0, 0.0, 1.35))

    # Низкое тёплое солнце слева-спереди: длинные тёплые тени и золотые грани.
    sun_position = target + towards_camera * 3.5 - screen_right * 5.0 + screen_up * 2.5
    sun_data = bpy.data.lights.new("GoldenHour_KeySun_data", "SUN")
    sun_data.energy = 2.4
    sun_data.color = color_from_hex("#FFD4A6")[:3]
    sun_data.angle = math.radians(3.0)
    sun = bpy.data.objects.new("GoldenHour_KeySun", sun_data)
    lighting.objects.link(sun)
    sun.location = sun_position
    look_at(sun, target)

    # Большое прохладное небесное заполнение с правой стороны.
    fill_position = target + towards_camera * 5.0 + screen_right * 5.0 + screen_up * 2.2
    add_golden_area_light(lighting, "GoldenHour_SkyFill", fill_position, target, 470.0, "#A3B9E8", 6.5)

    # Тёплый контровой свет сзади-справа: купол, фонарь, кампанила и гребни кровли.
    rim_position = target + Vector((3.6, 4.2, 3.4))
    add_golden_area_light(lighting, "GoldenHour_BackRim", rim_position, target, 480.0, "#FFAF82", 4.5)

    # Мягкая тёплая заливка арочных интерьеров: медь, дуб и бочки в лоджии.
    add_golden_area_light(
        lighting, "GoldenHour_InteriorA",
        (-0.30, -0.80, 1.18), (-0.39, -1.34, 0.55), 12.0, "#FFAD66", 0.85,
    )
    add_golden_area_light(
        lighting, "GoldenHour_InteriorB",
        (0.85, 0.10, 1.18), (1.28, -0.38, 0.55), 10.0, "#FFAD66", 0.80,
    )

    # Очень мягкий тёплый отскок на балкон, BIRRA и нижнюю часть фасада.
    add_golden_area_light(
        lighting, "GoldenHour_SignBounce",
        (0.55, -3.60, 1.78), (0.35, -1.90, 1.64), 24.0, "#FFD09A", 2.4,
    )

    setup_golden_hour_world(scene)
    try:
        scene.view_settings.look = "AgX - Medium High Contrast"
    except Exception as exc:
        print("LOOK_WARNING", repr(exc))
    scene.view_settings.exposure = 0.15
    scene["lighting_setup"] = "Golden hour: low warm sun, cool sky fill, warm back rim, interior fill"
    root["golden_hour_lighting"] = True
    root["golden_hour_lights"] = len(lighting.objects)
    print("LIGHTING_SETUP", scene["lighting_setup"])
    print("LIGHTING_LOOK", scene.view_settings.look, "EXPOSURE", scene.view_settings.exposure)
    return lighting


# ---------------------------------------------------------------------------
# Неизменное основание 4 x 4
# ---------------------------------------------------------------------------

BASE_HALF = 2.0
PLINTH_LOWER_H = 0.12
PLINTH_UPPER_H = 0.12
PLINTH_TOP = PLINTH_LOWER_H + PLINTH_UPPER_H
add_box("Plinth_Lower_4x4", (0.0, 0.0, PLINTH_LOWER_H * 0.5), (4.0, 4.0, PLINTH_LOWER_H), clay_stone, bevel=0.03)
add_box(
    "Plinth_Upper_Step", (0.0, 0.0, PLINTH_LOWER_H + PLINTH_UPPER_H * 0.5),
    (3.84, 3.84, PLINTH_UPPER_H), clay, bevel=0.025,
)
add_box("Base_Shadow_Reveal", (0.0, 0.0, 0.145), (3.70, 3.70, 0.035), clay_roof, bevel=0.008)


# ---------------------------------------------------------------------------
# Основной объём: четыре фасадные стены с арочной лоджией
# ---------------------------------------------------------------------------

BODY_HALF = 1.775
WALL_T = 0.18
INNER_HALF = BODY_HALF - WALL_T
GROUND_BOTTOM = PLINTH_TOP
GROUND_TOP = 1.38
UPPER_BOTTOM = 1.38
UPPER_TOP = 2.30
ROOF_EAVE_Z = 2.40
ROOF_TOP_Z = 2.64
ROOF_EAVE_HALF = 1.97
ROOF_TOP_HALF = 0.72

GROUND_ARCH_RADIUS = 0.265
GROUND_ARCH_SPRING = 0.86
GROUND_BAYS = {
    "front": [-1.17, -0.39, 0.39, 1.17],
    "right": [-1.17, -0.39, 0.39],
    "back": [-1.17, -0.39, 0.39],
    "left": [-1.17, -0.39, 0.39, 1.17],
}


def facade_geometry(side):
    """Возвращает стену, точку фасада, yaw и смещения арок вдоль стены."""
    if side == "front":
        origin = (0.0, -BODY_HALF, 0.0)
        yaw = 0.0
        center = (0.0, -(BODY_HALF - WALL_T * 0.5), (GROUND_BOTTOM + GROUND_TOP) * 0.5)
        dims = (BODY_HALF * 2.0, WALL_T, GROUND_TOP - GROUND_BOTTOM)
        offsets = GROUND_BAYS["front"]
    elif side == "right":
        origin = (BODY_HALF, 0.0, 0.0)
        yaw = math.pi * 0.5
        center = (BODY_HALF - WALL_T * 0.5, 0.0, (GROUND_BOTTOM + GROUND_TOP) * 0.5)
        dims = (WALL_T, INNER_HALF * 2.0, GROUND_TOP - GROUND_BOTTOM)
        offsets = GROUND_BAYS["right"]
    elif side == "back":
        origin = (0.0, BODY_HALF, 0.0)
        yaw = math.pi
        center = (0.0, BODY_HALF - WALL_T * 0.5, (GROUND_BOTTOM + GROUND_TOP) * 0.5)
        dims = (BODY_HALF * 2.0, WALL_T, GROUND_TOP - GROUND_BOTTOM)
        offsets = GROUND_BAYS["back"]
    else:
        origin = (-BODY_HALF, 0.0, 0.0)
        yaw = -math.pi * 0.5
        center = (-(BODY_HALF - WALL_T * 0.5), 0.0, (GROUND_BOTTOM + GROUND_TOP) * 0.5)
        dims = (WALL_T, INNER_HALF * 2.0, GROUND_TOP - GROUND_BOTTOM)
        offsets = GROUND_BAYS["left"]
    return origin, yaw, center, dims, offsets


ground_walls = {}
for side in ("front", "right", "back", "left"):
    origin, yaw, center, dims, offsets = facade_geometry(side)
    wall = add_box("Ground_Wall_" + side.capitalize(), center, dims, clay)
    # Видимые лоджии открыты насквозь; служебные стороны получают неглубокие
    # ниши, чтобы модель оставалась замкнутой и полноценной с любой стороны.
    through = side in {"front", "right"}
    for index, offset in enumerate(offsets):
        cutter = add_arch_prism(
            "CUT_Ground_%s_%d" % (side, index), GROUND_ARCH_RADIUS, GROUND_ARCH_SPRING,
            GROUND_BOTTOM, -0.06, (WALL_T + 0.08) if through else 0.11,
            (origin[0], origin[1], 0.0), yaw,
        )
        if side == "front":
            cutter.location.x = offset
        elif side == "right":
            cutter.location.y = offset
        elif side == "back":
            cutter.location.x = offset
        else:
            cutter.location.y = offset
        boolean_cut(wall, cutter)
        if not through:
            glass_y = 0.10
            add_arch_glass(
                "Ground_%s_Niche_%d" % (side, index), GROUND_ARCH_RADIUS - 0.003,
                GROUND_ARCH_SPRING, GROUND_BOTTOM + 0.008, glass_y,
                (origin[0] + (offset if side in {"front", "back"} else 0.0),
                 origin[1] + (offset if side in {"right", "left"} else 0.0), 0.0),
                yaw, clay_dark,
            )
    add_bevel(wall, 0.008, segments=2, angle=34.0)
    ground_walls[side] = wall

# Тёплый внутренний объём: видимые фасады смотрят в реальную лоджию с чанами.
add_box("Interior_Backwall", (0.0, 1.50, (GROUND_BOTTOM + GROUND_TOP) * 0.5), (3.0, 0.03, GROUND_TOP - GROUND_BOTTOM), clay_interior)
add_box("Interior_Leftwall", (-1.50, 0.0, (GROUND_BOTTOM + GROUND_TOP) * 0.5), (0.03, 3.0, GROUND_TOP - GROUND_BOTTOM), clay_interior)
add_box("Interior_Floor", (0.0, 0.0, GROUND_BOTTOM + 0.008), (3.18, 3.18, 0.016), clay_interior)


# ---------------------------------------------------------------------------
# Верхний этаж и ритм арочных окон
# ---------------------------------------------------------------------------

upper_body = add_box(
    "Upper_Storey_Stucco", (0.0, 0.0, (UPPER_BOTTOM + UPPER_TOP) * 0.5),
    (BODY_HALF * 2.0, BODY_HALF * 2.0, UPPER_TOP - UPPER_BOTTOM), clay,
)

UPPER_WINDOW_RADIUS = 0.165
UPPER_WINDOW_SPRING = 2.01
UPPER_WINDOW_BOTTOM = 1.63
UPPER_BAYS = {
    "front": [-1.17, -0.39, 0.39, 1.17],
    "right": [-1.17, -0.39, 0.39],
    "back": [-1.17, -0.39, 0.39],
    "left": [-1.17, -0.39, 0.39, 1.17],
}
UPPER_FACES = {
    "front": ((0.0, -BODY_HALF, 0.0), 0.0),
    "right": ((BODY_HALF, 0.0, 0.0), math.pi * 0.5),
    "back": ((0.0, BODY_HALF, 0.0), math.pi),
    "left": ((-BODY_HALF, 0.0, 0.0), -math.pi * 0.5),
}

for side, offsets in UPPER_BAYS.items():
    origin, yaw = UPPER_FACES[side]
    for index, offset in enumerate(offsets):
        window_bottom = UPPER_WINDOW_BOTTOM
        # Два центральных окна южного фасада — французские двери на балкон.
        if side == "front" and index in (1, 2):
            window_bottom = 1.505
        face = (origin[0] + (offset if side in {"front", "back"} else 0.0),
                origin[1] + (offset if side in {"right", "left"} else 0.0), 0.0)
        cutter = add_arch_prism(
            "CUT_Upper_%s_%d" % (side, index), UPPER_WINDOW_RADIUS, UPPER_WINDOW_SPRING,
            window_bottom, -0.06, 0.11, face, yaw,
        )
        boolean_cut(upper_body, cutter)
        add_arch_glass(
            "Upper_%s_Glass_%d" % (side, index), UPPER_WINDOW_RADIUS - 0.002,
            UPPER_WINDOW_SPRING, window_bottom + 0.005, 0.099, face, yaw, clay_dark,
        )
add_bevel(upper_body, 0.008, segments=2, angle=34.0)


# ---------------------------------------------------------------------------
# Горизонтальные пояса: карнизы и антаблемент
# ---------------------------------------------------------------------------

add_box("String_Course_Main", (0.0, 0.0, 1.43), (3.64, 3.64, 0.065), clay_stone, bevel=0.013)
add_box("String_Course_Fillet", (0.0, 0.0, 1.393), (3.60, 3.60, 0.035), clay, bevel=0.008)
add_box("Entablature_Architrave", (0.0, 0.0, 2.315), (3.64, 3.64, 0.065), clay_stone, bevel=0.012)
add_box("Entablature_Frieze", (0.0, 0.0, 2.365), (3.60, 3.60, 0.050), clay, bevel=0.008)
add_box("Entablature_Cornice_Lower", (0.0, 0.0, 2.407), (3.83, 3.83, 0.050), clay_stone, bevel=0.013)
add_box("Entablature_Cornice_Upper", (0.0, 0.0, 2.447), (3.96, 3.96, 0.045), clay_stone, bevel=0.015)

# Балкон над главным входом: в блокинге это цельный каменный парапет.
# На этапе повторяющихся деталей парапет будет заменён точёными балясинами.
add_box("Balcony_Slab", (0.0, -1.855, 1.47), (1.36, 0.20, 0.08), clay_stone, bevel=0.012)
for side, x_pos in (("L", -0.48), ("R", 0.48)):
    add_box("Balcony_Corbel_" + side, (x_pos, -1.84, 1.38), (0.12, 0.16, 0.11), clay_stone, bevel=0.012)
if STAGE == "blocking":
    # В блокинге парапет условный; на этапе инстансов его заменяют балясины.
    add_box("Balcony_Parapet_Block", (0.0, -1.918, 1.61), (1.22, 0.055, 0.20), clay, bevel=0.008)
for side, x_pos in (("L", -0.655), ("R", 0.655)):
    add_box("Balcony_End_Post_" + side, (x_pos, -1.918, 1.63), (0.07, 0.085, 0.30), clay_stone, bevel=0.011)
add_box("Balcony_Handrail", (0.0, -1.918, 1.735), (1.36, 0.105, 0.050), clay_stone, bevel=0.012)

# Печная труба на левом скате: тёплый силуэт, уравновешивающий кампанилу.
add_box("Brewhouse_Flue", (-1.20, -0.35, 2.78), (0.22, 0.22, 0.66), clay_stone, bevel=0.010)
add_box("Brewhouse_Flue_Cap", (-1.20, -0.35, 3.13), (0.33, 0.33, 0.06), clay_stone, bevel=0.012)
add_cylinder("Brewhouse_Flue_Pot", 0.088, 0.165, (-1.20, -0.35, 3.225), clay_roof, segments=24, bevel=0.010)
add_cylinder("Brewhouse_Flue_Mouth", 0.064, 0.012, (-1.20, -0.35, 3.310), clay_dark, segments=24)


# ---------------------------------------------------------------------------
# Кровля: широкий карнизный свес и пологий шатёр под барабаном
# ---------------------------------------------------------------------------

roof_verts = [
    (-ROOF_EAVE_HALF, -ROOF_EAVE_HALF, ROOF_EAVE_Z),
    (ROOF_EAVE_HALF, -ROOF_EAVE_HALF, ROOF_EAVE_Z),
    (ROOF_EAVE_HALF, ROOF_EAVE_HALF, ROOF_EAVE_Z),
    (-ROOF_EAVE_HALF, ROOF_EAVE_HALF, ROOF_EAVE_Z),
    (-ROOF_TOP_HALF, -ROOF_TOP_HALF, ROOF_TOP_Z),
    (ROOF_TOP_HALF, -ROOF_TOP_HALF, ROOF_TOP_Z),
    (ROOF_TOP_HALF, ROOF_TOP_HALF, ROOF_TOP_Z),
    (-ROOF_TOP_HALF, ROOF_TOP_HALF, ROOF_TOP_Z),
]
roof_faces = [(0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7), (4, 5, 6, 7)]
roof = new_mesh_object("Roof_Hip_Mass", roof_verts, roof_faces, clay_roof, parent=root, bevel=0.012)
solidify = roof.modifiers.new("Roof_Thickness", "SOLIDIFY")
solidify.thickness = 0.045
solidify.offset = 0.0


# ---------------------------------------------------------------------------
# Восьмигранный барабан, купол и фонарь — главный силуэт
# ---------------------------------------------------------------------------

OCT_PHASE = math.pi / 8.0
DRUM_RADIUS = 1.00
DRUM_BOTTOM = 2.50
DRUM_TOP = 3.035
DRUM_APOTHEM = DRUM_RADIUS * math.cos(math.pi / 8.0)
DOME_BOTTOM = 3.010
DOME_RADIUS = 0.99
DOME_HEIGHT = 0.65
DOME_TOP_RADIUS = 0.16
LANTERN_BOTTOM = 3.635
LANTERN_TOP = 3.752
LANTERN_RADIUS = 0.170
LANTERN_APOTHEM = LANTERN_RADIUS * math.cos(math.pi / 8.0)
FINIAL_TOP = 3.825

add_box("Roof_Upper_Deck", (0.0, 0.0, ROOF_TOP_Z - 0.018), (ROOF_TOP_HALF * 2.0, ROOF_TOP_HALF * 2.0, 0.036), clay_roof, bevel=0.006)
regular_prism("Drum_Octagonal", 8, DRUM_RADIUS, DRUM_BOTTOM, DRUM_TOP, OCT_PHASE, clay)
regular_prism("Drum_Base_Cornice", 8, 1.085, 2.475, 2.535, OCT_PHASE, clay_stone, bevel=0.011)
regular_prism("Drum_Top_Cornice", 8, 1.075, 3.005, 3.065, OCT_PHASE, clay_stone, bevel=0.011)
regular_prism("Drum_Lower_Band", 8, 1.015, 2.58, 2.625, OCT_PHASE, clay_stone, bevel=0.006)

drum = bpy.data.objects.get("Drum_Octagonal")
for index in range(8):
    angle = index * math.pi / 4.0
    normal = Vector((math.cos(angle), math.sin(angle), 0.0))
    face = (normal.x * DRUM_APOTHEM, normal.y * DRUM_APOTHEM, 0.0)
    yaw = angle + math.pi * 0.5
    cutter = add_arch_prism(
        "CUT_Drum_Window_%d" % index, 0.120, 2.875, 2.66, -0.06, 0.085, face, yaw,
    )
    boolean_cut(drum, cutter)
    add_arch_glass(
        "Drum_Window_Glass_%d" % index, 0.118, 2.875, 2.665, 0.078, face, yaw, clay_dark, arc_segments=12,
    )
add_bevel(drum, 0.007, segments=2, angle=34.0)

dome_rings = 18
t_max = math.acos(DOME_TOP_RADIUS / DOME_RADIUS)
dome_verts = []
for ring in range(dome_rings + 1):
    t = t_max * ring / dome_rings
    radius = DOME_RADIUS * math.cos(t)
    z = DOME_BOTTOM + DOME_HEIGHT * math.sin(t)
    for side in range(8):
        angle = OCT_PHASE + side * math.pi / 4.0
        dome_verts.append((radius * math.cos(angle), radius * math.sin(angle), z))
dome_faces = []
for ring in range(dome_rings):
    for side in range(8):
        nxt = (side + 1) % 8
        dome_faces.append((ring * 8 + side, ring * 8 + nxt, (ring + 1) * 8 + nxt, (ring + 1) * 8 + side))
new_mesh_object("Dome_Octagonal_Mass", dome_verts, dome_faces, clay_roof, parent=root, smooth=True)
regular_prism("Dome_Base_Ring", 8, 1.035, 3.002, 3.038, OCT_PHASE, clay_stone, bevel=0.008)
regular_prism("Dome_Top_Collar", 8, 0.203, 3.628, 3.662, OCT_PHASE, clay_stone, bevel=0.007)

regular_prism("Lantern_Octagonal", 8, LANTERN_RADIUS, LANTERN_BOTTOM, LANTERN_TOP, OCT_PHASE, clay)
regular_prism("Lantern_Base_Ring", 8, 0.210, 3.622, 3.661, OCT_PHASE, clay_stone, bevel=0.007)
regular_prism("Lantern_Top_Ring", 8, 0.205, LANTERN_TOP - 0.018, LANTERN_TOP + 0.018, OCT_PHASE, clay_stone, bevel=0.007)
radial_pyramid("Lantern_Terracotta_Cap", 8, 0.230, 0.016, LANTERN_TOP + 0.012, 3.787, OCT_PHASE, clay_roof)
add_sphere("Lantern_Finial_Ball", 0.022, (0.0, 0.0, 3.790), clay_copper, segments=20, rings=10)
add_cylinder("Lantern_Finial_Spike", 0.008, 0.034, (0.0, 0.0, FINIAL_TOP - 0.017), clay_copper, segments=12, smooth=True)


# ---------------------------------------------------------------------------
# Угловая кампанила: силуэт, контрастный куполу
# ---------------------------------------------------------------------------

TOWER_CX = 1.58
TOWER_CY = 1.58
TOWER_HALF = 0.31
TOWER_SHAFT_TOP = 2.82
TOWER_BELLY_BOTTOM = 2.86
TOWER_BELLY_TOP = 3.27

add_box(
    "Tower_Shaft", (TOWER_CX, TOWER_CY, (PLINTH_TOP + TOWER_SHAFT_TOP) * 0.5),
    (TOWER_HALF * 2.0, TOWER_HALF * 2.0, TOWER_SHAFT_TOP - PLINTH_TOP), clay, bevel=0.009,
)
add_box("Tower_Lower_Cornice", (TOWER_CX, TOWER_CY, 2.82), (0.74, 0.74, 0.070), clay_stone, bevel=0.012)
add_box("Tower_Sill_Band", (TOWER_CX, TOWER_CY, 2.885), (0.68, 0.68, 0.055), clay, bevel=0.008)

tower_belly = add_box(
    "Tower_Belfry", (TOWER_CX, TOWER_CY, (TOWER_BELLY_BOTTOM + TOWER_BELLY_TOP) * 0.5),
    (0.60, 0.60, TOWER_BELLY_TOP - TOWER_BELLY_BOTTOM), clay,
)

bell_face_centres = {
    "front": ((TOWER_CX, TOWER_CY - 0.30, 0.0), 0.0, "x"),
    "right": ((TOWER_CX + 0.30, TOWER_CY, 0.0), math.pi * 0.5, "y"),
    "back": ((TOWER_CX, TOWER_CY + 0.30, 0.0), math.pi, "x"),
    "left": ((TOWER_CX - 0.30, TOWER_CY, 0.0), -math.pi * 0.5, "y"),
}
for side, (origin, yaw, axis) in bell_face_centres.items():
    cutter = add_arch_prism(
        "CUT_Tower_%s" % side, 0.155, 3.075, 2.905, -0.055, 0.16, origin, yaw,
    )
    boolean_cut(tower_belly, cutter)
add_bevel(tower_belly, 0.007, segments=2, angle=34.0)

# Пол и перекрытие звонной камеры, чтобы проёмы читались как помещение.
add_box("Tower_Belfry_Floor", (TOWER_CX, TOWER_CY, 2.885), (0.56, 0.56, 0.028), clay, bevel=0.005)
add_box("Tower_Belfry_Ceiling", (TOWER_CX, TOWER_CY, 3.255), (0.56, 0.56, 0.028), clay, bevel=0.005)

# Простая форма колокола: силуэт читается в открытых арках.
add_cylinder("Tower_Bell_Crown", 0.050, 0.045, (TOWER_CX, TOWER_CY, 3.195), clay_copper, segments=20, bevel=0.006)
add_sphere("Tower_Bell_Body", 0.105, (TOWER_CX, TOWER_CY, 3.095), clay_copper, segments=24, rings=14, scale=(0.85, 0.85, 1.08))
add_cylinder("Tower_Bell_Lip", 0.090, 0.026, (TOWER_CX, TOWER_CY, 3.005), clay_copper, segments=24, bevel=0.004)
add_sphere("Tower_Bell_Clapper", 0.032, (TOWER_CX, TOWER_CY, 2.957), clay_dark, segments=18, rings=10)

add_box("Tower_Upper_Cornice", (TOWER_CX, TOWER_CY, 3.300), (0.74, 0.74, 0.070), clay_stone, bevel=0.012)
tower_cap = radial_pyramid("Tower_Terracotta_Cap", 4, 0.490, 0.008, 3.335, 3.680, math.pi * 0.25, clay_roof)
tower_cap.location = (TOWER_CX, TOWER_CY, 0.0)
add_cylinder("Tower_Finial_Stem", 0.012, 0.055, (TOWER_CX, TOWER_CY, 3.695), clay_copper, segments=12, smooth=True)
add_sphere("Tower_Finial_Ball", 0.022, (TOWER_CX, TOWER_CY, 3.718), clay_copper, segments=20, rings=10)
add_cylinder("Tower_Finial_Spike", 0.008, 0.030, (TOWER_CX, TOWER_CY, 3.725), clay_copper, segments=12, smooth=True)


# ---------------------------------------------------------------------------
# Пивоваренные чаны, бочки и вывеска: функция здания читается уже в блокинге
# ---------------------------------------------------------------------------

def add_blocking_kettle(prefix, x, y):
    add_cylinder(prefix + "_Base", 0.225, 0.055, (x, y, PLINTH_TOP + 0.0275), clay_stone, segments=32, bevel=0.01)
    add_cylinder(prefix + "_Body", 0.200, 0.40, (x, y, PLINTH_TOP + 0.235), clay_copper, segments=36, bevel=0.016)
    add_cylinder(prefix + "_Band_Lower", 0.205, 0.020, (x, y, PLINTH_TOP + 0.13), clay_gold, segments=36, bevel=0.005)
    add_cylinder(prefix + "_Band_Upper", 0.205, 0.020, (x, y, PLINTH_TOP + 0.36), clay_gold, segments=36, bevel=0.005)
    add_sphere(prefix + "_Lid", 0.200, (x, y, PLINTH_TOP + 0.435), clay_copper, segments=32, rings=16, scale=(1.0, 1.0, 0.50))
    add_cylinder(prefix + "_Stack", 0.044, 0.20, (x, y, PLINTH_TOP + 0.59), clay_copper, segments=20, bevel=0.007)
    add_cylinder(prefix + "_Stack_Ring", 0.060, 0.026, (x, y, PLINTH_TOP + 0.692), clay_gold, segments=20, bevel=0.004)
    add_cylinder(prefix + "_Stack_Mouth", 0.030, 0.008, (x, y, PLINTH_TOP + 0.708), clay_dark, segments=20)


def add_blocking_barrel(prefix, x, y):
    """Пузатая дубовая бочка с тёмными обручами — главный «пивной» силуэт."""
    height = 0.46
    rings = [
        (PLINTH_TOP, 0.132),
        (PLINTH_TOP + 0.045, 0.155),
        (PLINTH_TOP + 0.160, 0.176),
        (PLINTH_TOP + 0.300, 0.176),
        (PLINTH_TOP + 0.415, 0.155),
        (PLINTH_TOP + height, 0.132),
    ]
    add_lathe_vertical(prefix + "_Body", (x, y), rings, clay_wood, segments=28, bevel=0.005)
    for index, (z, radius) in enumerate(((0.080, 0.165), (0.230, 0.186), (0.380, 0.165))):
        add_cylinder(
            "%s_Hoop_%d" % (prefix, index), radius, 0.022,
            (x, y, PLINTH_TOP + z), clay_dark, segments=28, bevel=0.004,
        )
    add_cylinder(prefix + "_Head", 0.126, 0.012, (x, y, PLINTH_TOP + height + 0.002), clay_roof, segments=28, bevel=0.004)
    add_cylinder(prefix + "_Bung", 0.026, 0.020, (x, y, PLINTH_TOP + height + 0.014), clay_dark, segments=18, bevel=0.004)


add_blocking_kettle("Kettle_South_Left", -0.39, -1.34)
add_blocking_kettle("Kettle_South_Right", 0.39, -1.34)
add_blocking_kettle("Kettle_East", 1.30, -0.38)
add_blocking_barrel("Cask_South_Left", -1.17, -1.33)
add_blocking_barrel("Cask_South_Right", 1.17, -1.33)

# Главная вывеска на балконе: тёмная дубовая доска, золотые буквы BIRRA.
add_box("Balcony_Nameboard", (0.0, -1.972, 1.625), (0.84, 0.024, 0.240), clay_wood, bevel=0.012)
add_box("Balcony_Nameboard_Border_Top", (0.0, -1.986, 1.733), (0.83, 0.008, 0.014), clay_gold, bevel=0.003)
add_box("Balcony_Nameboard_Border_Bottom", (0.0, -1.986, 1.517), (0.83, 0.008, 0.014), clay_gold, bevel=0.003)
add_text(
    "Balcony_Nameboard_Text", "BIRRA", 0.180, (0.0, -1.990, 1.624),
    (math.pi * 0.5, 0.0, 0.0), clay_gold, extrude=0.005, font=serif_font,
)

# Подвесная вывеска у входа: кронштейн, доска, кружка пены и малая надпись.
SIGN_X = 1.55
add_cylinder_between("Sign_Iron_Arm", (SIGN_X, -BODY_HALF, 2.065), (SIGN_X, -1.912, 2.065), 0.016, clay_dark)
add_cylinder_between("Sign_Iron_Brace", (SIGN_X, -BODY_HALF, 1.985), (SIGN_X, -1.885, 2.052), 0.011, clay_dark)
add_cylinder_between(
    "Sign_Iron_Crossbar", (SIGN_X - 0.175, -1.910, 2.052), (SIGN_X + 0.175, -1.910, 2.052),
    0.011, clay_dark,
)
for side, x_pos in (("L", SIGN_X - 0.160), ("R", SIGN_X + 0.160)):
    add_cylinder_between("Sign_Hanger_" + side, (x_pos, -1.910, 2.052), (x_pos, -1.910, 1.982), 0.007, clay_dark, segments=8)
add_box("Sign_Oak_Board", (SIGN_X, -1.908, 1.800), (0.40, 0.032, 0.370), clay_wood, bevel=0.018)
add_box("Sign_Border_Top", (SIGN_X, -1.927, 1.973), (0.39, 0.008, 0.016), clay_gold, bevel=0.003)
add_box("Sign_Border_Bottom", (SIGN_X, -1.927, 1.627), (0.39, 0.008, 0.016), clay_gold, bevel=0.003)

# Крупная пивная кружка на подвесной доске: корпус, ручка, пенная шапка.
add_box("Sign_Mug_Body", (SIGN_X, -1.935, 1.795), (0.130, 0.020, 0.200), clay_gold, bevel=0.014)
add_box("Sign_Mug_Foot", (SIGN_X, -1.937, 1.694), (0.144, 0.024, 0.020), clay_gold, bevel=0.007)
add_box("Sign_Mug_Rim", (SIGN_X, -1.938, 1.888), (0.146, 0.024, 0.022), clay_gold, bevel=0.008)
add_torus_xz("Sign_Mug_Handle", (SIGN_X + 0.082, -1.936, 1.795), 0.057, 0.015, clay_gold)
for suffix, offset in (("L", -0.042), ("C", 0.0), ("R", 0.042)):
    add_sphere(
        "Sign_Mug_Foam_" + suffix, 0.033, (SIGN_X + offset, -1.937, 1.925),
        clay_foam, segments=18, rings=10, scale=(1.0, 0.75, 0.90),
    )


# ---------------------------------------------------------------------------
# Шаг 2: повторяющиеся детали через связанные инстансы
# ---------------------------------------------------------------------------

BODY_YAW = {"front": 0.0, "right": math.pi * 0.5, "back": math.pi, "left": -math.pi * 0.5}


def body_face_xy(side, offset):
    if side == "front":
        return offset, -BODY_HALF
    if side == "right":
        return BODY_HALF, offset
    if side == "back":
        return offset, BODY_HALF
    return -BODY_HALF, offset


def opening_spec(side, offset, radius, thickness, spring, bottom):
    face_x, face_y = body_face_xy(side, offset)
    return {
        "face_x": face_x, "face_y": face_y, "yaw": BODY_YAW[side],
        "radius": radius, "thickness": thickness, "spring": spring, "bottom": bottom,
    }


# --- Аркады первого этажа: 14 арочных проёмов, каждый собран из 6 инстансов ---
ground_specs = []
for face_side in ("front", "right", "back", "left"):
    for bay_offset in GROUND_BAYS[face_side]:
        ground_specs.append(opening_spec(
            face_side, bay_offset, GROUND_ARCH_RADIUS, 0.060, GROUND_ARCH_SPRING, GROUND_BOTTOM,
        ))
ground_frame_family = make_arch_family(
    "Ground", GROUND_ARCH_RADIUS, 0.060, GROUND_ARCH_SPRING, GROUND_BOTTOM, with_sill=False,
)
place_arch_instances("Ground", ground_frame_family, ground_specs)


# --- Окна второго этажа: 12 обычных окон и 2 французские двери ---
upper_regular_specs = []
upper_door_specs = []
for face_side in ("front", "right", "back", "left"):
    for bay_index, bay_offset in enumerate(UPPER_BAYS[face_side]):
        is_door = face_side == "front" and bay_index in (1, 2)
        spec = opening_spec(
            face_side, bay_offset, UPPER_WINDOW_RADIUS, 0.045, UPPER_WINDOW_SPRING,
            1.505 if is_door else UPPER_WINDOW_BOTTOM,
        )
        (upper_door_specs if is_door else upper_regular_specs).append(spec)

upper_frame_family = make_arch_family(
    "UpperRegular", UPPER_WINDOW_RADIUS, 0.045, UPPER_WINDOW_SPRING,
    UPPER_WINDOW_BOTTOM, with_sill=True,
)
upper_door_family = make_arch_family(
    "UpperDoor", UPPER_WINDOW_RADIUS, 0.045, UPPER_WINDOW_SPRING, 1.505, with_sill=False,
)
place_arch_instances("UpperRegular", upper_frame_family, upper_regular_specs)
place_arch_instances("UpperDoor", upper_door_family, upper_door_specs)


# --- Окна барабана купола и арки звонницы ---
drum_specs = []
for drum_index in range(8):
    drum_angle = drum_index * math.pi * 0.25
    drum_specs.append({
        "face_x": DRUM_APOTHEM * math.cos(drum_angle),
        "face_y": DRUM_APOTHEM * math.sin(drum_angle),
        "yaw": drum_angle + math.pi * 0.5,
        "radius": 0.120, "thickness": 0.030, "spring": 2.875, "bottom": 2.660,
    })
drum_frame_family = make_arch_family("Drum", 0.120, 0.030, 2.875, 2.660, with_sill=True)
place_arch_instances("Drum", drum_frame_family, drum_specs)

belfry_specs = []
for belfry_side, (belfry_origin, belfry_yaw, _belfry_axis) in bell_face_centres.items():
    belfry_specs.append({
        "face_x": belfry_origin[0], "face_y": belfry_origin[1], "yaw": belfry_yaw,
        "radius": 0.155, "thickness": 0.035, "spring": 3.075, "bottom": 2.905,
    })
belfry_frame_family = make_arch_family("Belfry", 0.155, 0.035, 3.075, 2.905, with_sill=False)
place_arch_instances("Belfry", belfry_frame_family, belfry_specs)


# --- Зелёные ставни: одна створка с рамой и ламелями, 24 связанных экземпляра ---
SHUTTER_WIDTH = 0.125
SHUTTER_HEIGHT = 0.360
shutter_parts = [
    ((0.0, -0.012, 0.0), (SHUTTER_WIDTH, 0.024, SHUTTER_HEIGHT)),
    ((-0.0515, -0.014, 0.0), (0.022, 0.030, SHUTTER_HEIGHT)),
    ((0.0515, -0.014, 0.0), (0.022, 0.030, SHUTTER_HEIGHT)),
    ((0.0, -0.015, 0.169), (SHUTTER_WIDTH, 0.032, 0.022)),
    ((0.0, -0.015, -0.169), (SHUTTER_WIDTH, 0.032, 0.022)),
]
for louver_z in (-0.120, -0.060, 0.0, 0.060, 0.120):
    shutter_parts.append(((0.0, -0.027, louver_z), (0.086, 0.010, 0.018)))
shutter_proto = finalize_proto(
    add_combined_boxes("ShutterProto", shutter_parts, clay_green, bevel=0.004), "PROTO_Shutter",
)
for shutter_spec in upper_regular_specs:
    shutter_base = (
        Matrix.Translation((shutter_spec["face_x"], shutter_spec["face_y"], 1.810))
        @ Matrix.Rotation(shutter_spec["yaw"], 4, "Z")
    )
    for shutter_side in (-1.0, 1.0):
        spawn_instance(
            shutter_proto, "Shutter",
            shutter_base @ Matrix.Translation((shutter_side * 0.2775, 0.0, 0.0)),
        )


# --- Пилястры второго этажа: база, ствол и капитель ---
pilaster_base_proto = finalize_proto(
    add_box("PilasterBaseProto", (0.0, -0.025, 0.035), (0.145, 0.075, 0.070), clay_stone, bevel=0.008),
    "PROTO_Pilaster_Base",
)
pilaster_shaft_proto = finalize_proto(
    add_box("PilasterShaftProto", (0.0, -0.020, 0.380), (0.085, 0.045, 0.620), clay_stone, bevel=0.006),
    "PROTO_Pilaster_Shaft",
)
pilaster_capital_proto = finalize_proto(
    add_box("PilasterCapitalProto", (0.0, -0.030, 0.725), (0.155, 0.085, 0.070), clay_stone, bevel=0.008),
    "PROTO_Pilaster_Capital",
)
for face_side, (face_origin, face_yaw) in UPPER_FACES.items():
    pilaster_base = (
        Matrix.Translation((face_origin[0], face_origin[1], 1.475))
        @ Matrix.Rotation(face_yaw, 4, "Z")
    )
    for local_x in (-1.600, -0.780, 0.0, 0.780, 1.600):
        pilaster_matrix = pilaster_base @ Matrix.Translation((local_x, 0.0, 0.0))
        spawn_instance(pilaster_base_proto, "Pilaster_Base", pilaster_matrix)
        spawn_instance(pilaster_shaft_proto, "Pilaster_Shaft", pilaster_matrix)
        spawn_instance(pilaster_capital_proto, "Pilaster_Capital", pilaster_matrix)


# --- Балясины балкона вместо временного парапета ---
baluster_rings = [
    (0.000, 0.031), (0.010, 0.040), (0.026, 0.033), (0.050, 0.024),
    (0.075, 0.030), (0.100, 0.037), (0.124, 0.031), (0.150, 0.024),
    (0.170, 0.029), (0.190, 0.021),
]
baluster_proto = finalize_proto(
    add_lathe_vertical("BalusterProto", (0.0, 0.0), baluster_rings, clay_stone, segments=20),
    "PROTO_Baluster",
)
for baluster_x in (-0.520, -0.390, -0.260, -0.130, 0.0, 0.130, 0.260, 0.390, 0.520):
    spawn_instance(
        baluster_proto, "Baluster",
        Matrix.Translation((baluster_x, -1.918, 1.510)),
    )


# --- Черепичные рёбра скатов и коньковые валики ---
roof_rib_proto = finalize_proto(
    add_box("RoofRibProto", (0.0, 0.5, 0.018), (0.052, 1.0, 0.036), clay_tile, bevel=0.014),
    "PROTO_RoofRib",
)
roof_run = ROOF_EAVE_HALF - ROOF_TOP_HALF
roof_rise = ROOF_TOP_Z - ROOF_EAVE_Z
roof_slope_length = math.hypot(roof_run, roof_rise)
roof_x_axis = Vector((1.0, 0.0, 0.0))
roof_y_axis = Vector((0.0, roof_run, roof_rise)).normalized()
roof_normal = Vector((0.0, -roof_rise, roof_run)).normalized()
roof_row_x = []
roof_cursor = -1.900
while roof_cursor <= 1.901:
    roof_row_x.append(round(roof_cursor, 4))
    roof_cursor += 0.135
for face_yaw in (0.0, math.pi * 0.5, math.pi, math.pi * 1.5):
    face_rotation = Matrix.Rotation(face_yaw, 3, "Z")
    for row_x in roof_row_x:
        if abs(row_x) <= ROOF_TOP_HALF:
            t_end = 1.0
        else:
            t_end = (ROOF_EAVE_HALF - abs(row_x)) / roof_run
        start_length = 0.018
        end_length = t_end * roof_slope_length - 0.012
        if end_length - start_length < 0.050:
            continue
        rib_origin = Vector((row_x, -ROOF_EAVE_HALF, ROOF_EAVE_Z)) + roof_y_axis * start_length
        spawn_instance(
            roof_rib_proto, "RoofRib",
            make_frame_matrix(
                face_rotation @ roof_x_axis, face_rotation @ roof_y_axis,
                face_rotation @ roof_normal, face_rotation @ rib_origin, end_length - start_length,
            ),
        )

hip_roll_proto = finalize_proto(
    add_cylinder("HipRollProto", 0.026, 1.0, (0.0, 0.0, 0.0), clay_tile, segments=14, smooth=True),
    "PROTO_HipRoll",
)
for hip_x in (-1.0, 1.0):
    for hip_y in (-1.0, 1.0):
        hip_start = Vector((hip_x * ROOF_EAVE_HALF, hip_y * ROOF_EAVE_HALF, ROOF_EAVE_Z))
        hip_end = Vector((hip_x * ROOF_TOP_HALF, hip_y * ROOF_TOP_HALF, ROOF_TOP_Z))
        hip_delta = hip_end - hip_start
        hip_direction = hip_delta.normalized()
        hip_quat = Vector((0.0, 0.0, 1.0)).rotation_difference(hip_direction)
        spawn_instance(
            hip_roll_proto, "HipRoll",
            Matrix.Translation((hip_start + hip_end) * 0.5)
            @ hip_quat.to_matrix().to_4x4()
            @ Matrix.Diagonal((1.0, 1.0, hip_delta.length, 1.0)),
        )


# --- Белокаменные рёбра восьмигранного купола ---
dome_rib_proto = finalize_proto(
    add_cylinder("DomeRibSegmentProto", 0.022, 1.0, (0.0, 0.0, 0.0), clay_stone, segments=12, smooth=True),
    "PROTO_DomeRibSegment",
)
dome_t_max = math.acos(DOME_TOP_RADIUS / DOME_RADIUS)
dome_rib_segments = 16
for dome_side in range(8):
    dome_angle = OCT_PHASE + dome_side * math.pi * 0.25
    for dome_ring in range(dome_rib_segments):
        t0 = dome_t_max * dome_ring / dome_rib_segments
        t1 = dome_t_max * (dome_ring + 1) / dome_rib_segments
        r0 = DOME_RADIUS * math.cos(t0) + 0.014
        r1 = DOME_RADIUS * math.cos(t1) + 0.014
        z0 = DOME_BOTTOM + DOME_HEIGHT * math.sin(t0) + 0.007
        z1 = DOME_BOTTOM + DOME_HEIGHT * math.sin(t1) + 0.007
        p0 = Vector((r0 * math.cos(dome_angle), r0 * math.sin(dome_angle), z0))
        p1 = Vector((r1 * math.cos(dome_angle), r1 * math.sin(dome_angle), z1))
        delta = p1 - p0
        quat = Vector((0.0, 0.0, 1.0)).rotation_difference(delta.normalized())
        spawn_instance(
            dome_rib_proto, "DomeRib",
            Matrix.Translation((p0 + p1) * 0.5)
            @ quat.to_matrix().to_4x4()
            @ Matrix.Diagonal((1.0, 1.0, delta.length * 1.05, 1.0)),
        )


# --- Зубцы под главным карнизом и под карнизом кампанилы ---
dentil_proto = finalize_proto(
    add_box("DentilProto", (0.0, 0.0, 0.0), (0.042, 0.070, 0.032), clay_stone, bevel=0.006),
    "PROTO_Dentil",
)
main_dentil_positions = []
dentil_cursor = -1.720
while dentil_cursor <= 1.721:
    main_dentil_positions.append(round(dentil_cursor, 4))
    dentil_cursor += 0.115
for face_side, (face_origin, face_yaw) in UPPER_FACES.items():
    dentil_base = (
        Matrix.Translation((face_origin[0], face_origin[1], 2.360))
        @ Matrix.Rotation(face_yaw, 4, "Z")
    )
    for dentil_x in main_dentil_positions:
        spawn_instance(
            dentil_proto, "Dentil",
            dentil_base @ Matrix.Translation((dentil_x, -0.060, 0.0)),
        )

tower_dentil_proto = finalize_proto(
    add_box("TowerDentilProto", (0.0, 0.0, 0.0), (0.032, 0.050, 0.026), clay_stone, bevel=0.004),
    "PROTO_TowerDentil",
)
tower_dentil_positions = (-0.240, -0.160, -0.080, 0.0, 0.080, 0.160, 0.240)
for face_side, (face_origin, face_yaw) in {
    "front": ((TOWER_CX, TOWER_CY - 0.300, 0.0), 0.0),
    "right": ((TOWER_CX + 0.300, TOWER_CY, 0.0), math.pi * 0.5),
    "back": ((TOWER_CX, TOWER_CY + 0.300, 0.0), math.pi),
    "left": ((TOWER_CX - 0.300, TOWER_CY, 0.0), -math.pi * 0.5),
}.items():
    tower_dentil_base = (
        Matrix.Translation((face_origin[0], face_origin[1], 3.244))
        @ Matrix.Rotation(face_yaw, 4, "Z")
    )
    for dentil_x in tower_dentil_positions:
        spawn_instance(
            tower_dentil_proto, "TowerDentil",
            tower_dentil_base @ Matrix.Translation((dentil_x, -0.025, 0.0)),
        )


# --- Рустованные камни на углах кампанилы ---
tower_quoin_long_proto = finalize_proto(
    add_box("TowerQuoinLongProto", (0.0, 0.0, 0.0), (0.160, 0.055, 0.130), clay_stone, bevel=0.008),
    "PROTO_TowerQuoin_Long",
)
tower_quoin_short_proto = finalize_proto(
    add_box("TowerQuoinShortProto", (0.0, 0.0, 0.0), (0.100, 0.055, 0.130), clay_stone, bevel=0.008),
    "PROTO_TowerQuoin_Short",
)
for corner_x in (-1.0, 1.0):
    for corner_y in (-1.0, 1.0):
        for course_index in range(16):
            course_z = 0.300 + course_index * 0.160
            x_face_length = 0.160 if course_index % 2 == 0 else 0.100
            y_face_length = 0.100 if course_index % 2 == 0 else 0.160
            x_face_proto = tower_quoin_long_proto if x_face_length > 0.15 else tower_quoin_short_proto
            y_face_proto = tower_quoin_long_proto if y_face_length > 0.15 else tower_quoin_short_proto
            spawn_instance(
                x_face_proto, "TowerQuoin_X",
                Matrix.Translation((
                    TOWER_CX + corner_x * (TOWER_HALF + 0.0275),
                    TOWER_CY + corner_y * (TOWER_HALF - x_face_length * 0.5),
                    course_z,
                )) @ Matrix.Rotation(math.pi * 0.5, 4, "Z"),
            )
            spawn_instance(
                y_face_proto, "TowerQuoin_Y",
                Matrix.Translation((
                    TOWER_CX + corner_x * (TOWER_HALF - y_face_length * 0.5),
                    TOWER_CY + corner_y * (TOWER_HALF + 0.0275),
                    course_z,
                )),
            )


# Прототипы больше не участвуют в рендере; на сцену выходят только их инстансы.
prototypes.hide_render = True
prototypes.hide_viewport = True
details.hide_render = STAGE == "blocking"
root["instance_objects"] = len(spawned_instances)
root["prototype_objects"] = len(prototypes.objects)
if STAGE in {"pbr", "lighting"}:
    apply_pbr_materials()
if STAGE == "lighting":
    setup_golden_hour_lighting()


# ---------------------------------------------------------------------------
# Рендер и проверки
# ---------------------------------------------------------------------------

scene.render.resolution_x = RES
scene.render.resolution_y = RES
scene.render.resolution_percentage = 100
scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
scene.cycles.samples = SAMPLES
scene.cycles.use_denoising = True
scene.render.film_transparent = True
scene.render.image_settings.file_format = "PNG"
scene.render.image_settings.color_mode = "RGBA"
scene.render.image_settings.color_depth = "8"
scene.render.image_settings.compression = 35

bpy.context.view_layer.update()

CAMERA_AFTER = camera_signature(camera)
LIGHTS_AFTER = light_signature(scene)
if CAMERA_BEFORE != CAMERA_AFTER:
    raise RuntimeError("Камера изменилась: %s -> %s" % (CAMERA_BEFORE, CAMERA_AFTER))
if STAGE != "lighting" and LIGHTS_BEFORE != LIGHTS_AFTER:
    raise RuntimeError("Свет блокинга изменён: %s -> %s" % (LIGHTS_BEFORE, LIGHTS_AFTER))

bounds_min = Vector((1e9, 1e9, 1e9))
bounds_max = Vector((-1e9, -1e9, -1e9))
mesh_count = 0
for obj in brewery.all_objects:
    if obj.type not in {"MESH", "CURVE", "FONT"}:
        continue
    mesh_count += 1
    for corner in obj.bound_box:
        point = obj.matrix_world @ Vector(corner)
        bounds_min.x = min(bounds_min.x, point.x)
        bounds_min.y = min(bounds_min.y, point.y)
        bounds_min.z = min(bounds_min.z, point.z)
        bounds_max.x = max(bounds_max.x, point.x)
        bounds_max.y = max(bounds_max.y, point.y)
        bounds_max.z = max(bounds_max.z, point.z)

size = bounds_max - bounds_min
if abs(size.x - 4.0) > 1e-4 or abs(size.y - 4.0) > 1e-4:
    raise RuntimeError("Основание перестало быть 4 x 4: %s" % str(size))
if abs(bounds_min.z) > 1e-4:
    raise RuntimeError("Основание не на уровне земли: %.5f" % bounds_min.z)
if bounds_min.x < -2.0001 or bounds_min.y < -2.0001 or bounds_max.x > 2.0001 or bounds_max.y > 2.0001:
    raise RuntimeError("Модель вышла за основание 4 x 4: %s .. %s" % (bounds_min, bounds_max))
if bounds_max.z > FINIAL_TOP + 1e-4:
    raise RuntimeError("Верхняя точка вышла за прежнюю высоту: %.5f > %.5f" % (bounds_max.z, FINIAL_TOP))

root["camera_signature"] = str(CAMERA_AFTER)
if STAGE == "lighting":
    root["lighting_signature"] = str(LIGHTS_AFTER)
else:
    root["template_light_signature"] = str(LIGHTS_AFTER)
root["measured_bounds_min"] = tuple(round(float(v), 5) for v in bounds_min)
root["measured_bounds_max"] = tuple(round(float(v), 5) for v in bounds_max)
root["footprint_m"] = (4.0, 4.0)
root["height_m"] = round(float(size.z), 5)
root["mesh_objects"] = mesh_count

OUT_DIR.mkdir(parents=True, exist_ok=True)
STAGE_FILES = {
    "blocking": ("01_blocking.blend", "01_blocking.png"),
    "instances": ("02_instances.blend", "02_instances.png"),
    "pbr": ("03_pbr.blend", "03_pbr.png"),
    "lighting": ("04_lighting.blend", "04_lighting.png"),
}
blend_name, render_name = STAGE_FILES[STAGE]
blend_path = OUT_DIR / blend_name
render_path = OUT_DIR / render_name
scene.render.filepath = str(render_path)
bpy.ops.wm.save_as_mainfile(filepath=str(blend_path), check_existing=False)

print("STAGE", STAGE)
print("CAMERA_UNCHANGED", CAMERA_BEFORE == CAMERA_AFTER)
print("CAMERA", CAMERA_AFTER)
print("LIGHTS_UNCHANGED", LIGHTS_BEFORE == LIGHTS_AFTER)
print("BOUNDS", tuple(round(float(v), 5) for v in bounds_min), tuple(round(float(v), 5) for v in bounds_max))
print("SIZE", tuple(round(float(v), 5) for v in size))
print("MESH_COUNT", mesh_count)
print("INSTANCE_OBJECTS", len(spawned_instances))
print("PROTOTYPE_OBJECTS", len(prototypes.objects))
print("PBR_APPLIED", STAGE in {"pbr", "lighting"})
print("LIGHTING_APPLIED", STAGE == "lighting")
print("TOP_LINKED_FAMILIES", sorted(
    ((name, mesh.users - 1) for name, mesh in
     ((proto.data.name, proto.data) for proto in prototypes.objects) if mesh.users > 1),
    key=lambda item: (-item[1], item[0]),
)[:6])
print("BLEND", blend_path)
print("RENDER", render_path)
bpy.ops.render.render(write_still=True)
print("STAGE_RENDERED", render_path)
