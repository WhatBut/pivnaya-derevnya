"""Общий набор инструментов для новых моделей «Пивной деревни».

Модуль используется новыми asset-скриптами после утверждённой Пивоварни:
единая камера спрайтового пайплайна, общий глиняный блокинг-палитры,
примитивы, арки, обрезка проёмов и заготовки для будущих этапов
(инстансы, PBR, свет добавляются сюда по мере надобности).
"""

import math
from pathlib import Path

import bmesh
import bpy
from mathutils import Vector


HERE = Path(__file__).resolve().parent
TEMPLATE = HERE / "sprite_template.blend"
STATE = {}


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


def _make_blocking_material(name, color, roughness, metallic):
    material = bpy.data.materials.get(name)
    if material is None:
        material = bpy.data.materials.new(name)
    material.use_nodes = True
    material.use_backface_culling = False
    material.diffuse_color = color_from_hex(color)
    bsdf = next(node for node in material.node_tree.nodes if node.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = color_from_hex(color)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    return material


PALETTE_SPECS = {
    "clay": ("BLK_Main_Clay", "#C9C0B0", 0.80, 0.0),
    "stucco": ("BLK_Stucco_Clay", "#D6C9B4", 0.82, 0.0),
    "stucco_cream": ("BLK_StuccoCream_Clay", "#D9D1C3", 0.82, 0.0),
    "stone": ("BLK_Stone_Clay", "#B9AA94", 0.86, 0.0),
    "trim": ("BLK_Trim_Clay", "#E1D4BE", 0.76, 0.0),
    "roof": ("BLK_Roof_Clay", "#A79882", 0.86, 0.0),
    "tile": ("BLK_TileRoll_Clay", "#B2A087", 0.86, 0.0),
    "oak": ("BLK_Oak_Clay", "#5A3D28", 0.80, 0.0),
    "oak_dark": ("BLK_OakDark_Clay", "#3E2A1C", 0.82, 0.0),
    "iron": ("BLK_Iron_Clay", "#2D2924", 0.55, 0.30),
    "gold": ("BLK_Gold_Clay", "#C99A45", 0.42, 0.34),
    "copper": ("BLK_Copper_Clay", "#9C6747", 0.55, 0.24),
    "glass": ("BLK_Glass_Clay", "#2D2823", 0.90, 0.0),
    "glass_blue": ("BLK_GlassBlue_Clay", "#3E779D", 0.50, 0.12),
    "ivory": ("BLK_Ivory_Clay", "#F1E5CE", 0.82, 0.0),
    "green": ("BLK_Green_Clay", "#3E5944", 0.70, 0.0),
    "fabric_cream": ("BLK_FabricCream_Clay", "#E5D4B7", 0.90, 0.0),
    "fabric_terracotta": ("BLK_FabricTerracotta_Clay", "#B45D42", 0.90, 0.0),
    "blue": ("BLK_Blue_Clay", "#4C91C7", 0.55, 0.10),
    "blue_paint": ("BLK_BluePaint_Clay", "#3E729B", 0.55, 0.04),
    "blue_glaze": ("BLK_BlueGlaze_Clay", "#4A8FC0", 0.28, 0.08),
    "interior": ("BLK_Interior_Clay", "#655747", 0.92, 0.0),
    "floor": ("BLK_Floor_Clay", "#4A3A2D", 0.88, 0.0),
    "leaves": ("BLK_Leaves_Clay", "#506B45", 0.82, 0.0),
    "flowers": ("BLK_Flowers_Clay", "#C35A43", 0.78, 0.0),
    "marble": ("BLK_Marble_Clay", "#E8DAC4", 0.68, 0.0),
    "soot": ("BLK_Soot_Clay", "#2A231B", 0.90, 0.0),
    "water_honey": ("BLK_WaterHoney_Clay", "#C98B2E", 0.24, 0.06),
    "water_blue": ("BLK_WaterBlue_Clay", "#3A84B8", 0.22, 0.06),
    "foam": ("BLK_Foam_Clay", "#EFE0C1", 0.56, 0.0),
    "foam_blue": ("BLK_FoamBlue_Clay", "#DCECF7", 0.56, 0.0),
    "rope": ("BLK_Rope_Clay", "#B69768", 0.86, 0.0),
    "ochre": ("BLK_Ochre_Clay", "#CC9A4F", 0.64, 0.04),
    "bronze": ("BLK_Bronze_Clay", "#8C6B42", 0.46, 0.62),
    "earth": ("BLK_Earth_Clay", "#8A7054", 0.90, 0.0),
    "grass": ("BLK_Grass_Clay", "#647B4A", 0.90, 0.0),
    "plaza": ("BLK_Plaza_Clay", "#CCB795", 0.78, 0.0),
    "cypress": ("BLK_Cypress_Clay", "#304B34", 0.88, 0.0),
    "cypress_light": ("BLK_CypressLight_Clay", "#476B4B", 0.86, 0.0),
    "olive": ("BLK_Olive_Clay", "#73836A", 0.86, 0.0),
    "olive_light": ("BLK_OliveLight_Clay", "#96A589", 0.86, 0.0),
    "lavender": ("BLK_Lavender_Clay", "#8470B0", 0.78, 0.0),
}


def ensure_palette():
    palette = {}
    for key, (name, color, roughness, metallic) in PALETTE_SPECS.items():
        palette[key] = _make_blocking_material(name, color, roughness, metallic)
    STATE["palette"] = palette
    return palette


def resolve_material(material):
    if material is None:
        return None
    if isinstance(material, str):
        return STATE["palette"][material]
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


def open_template():
    bpy.ops.wm.open_mainfile(filepath=str(TEMPLATE))
    scene = bpy.context.scene
    camera = scene.camera
    if camera is None:
        raise RuntimeError("В sprite_template.blend нет камеры")
    for obj in list(bpy.data.objects):
        if obj.type in {"CAMERA", "LIGHT"}:
            continue
        bpy.data.objects.remove(obj, do_unlink=True)
    for collection in list(bpy.data.collections):
        if any(obj.type in {"CAMERA", "LIGHT"} for obj in collection.objects):
            continue
        bpy.data.collections.remove(collection)
    STATE.update({
        "scene": scene,
        "camera": camera,
        "camera_before": camera_signature(camera),
        "collection": None,
        "root": None,
    })
    ensure_palette()
    return scene, camera


def begin_asset(name):
    scene = STATE["scene"]
    collection = bpy.data.collections.new(name)
    scene.collection.children.link(collection)
    root = bpy.data.objects.new(name + "_Root", None)
    root.empty_display_type = "PLAIN_AXES"
    root.empty_display_size = 0.2
    collection.objects.link(root)
    prototypes = bpy.data.collections.new(name + "_Prototypes")
    scene.collection.children.link(prototypes)
    details = bpy.data.collections.new(name + "_Details")
    collection.children.link(details)
    STATE["collection"] = collection
    STATE["root"] = root
    STATE["prototypes"] = prototypes
    STATE["details"] = details
    STATE["spawned_instances"] = []
    return collection, root


def new_mesh_object(
    name, verts, faces, material, origin=(0.0, 0.0, 0.0), yaw=0.0,
    smooth=False, bevel=0.0, parent=None,
):
    mesh = bpy.data.meshes.new(name + "_mesh")
    mesh.from_pydata(verts, [], faces)
    mesh.validate()
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    STATE["collection"].objects.link(obj)
    obj.location = origin
    obj.rotation_euler = (0.0, 0.0, yaw)
    material = resolve_material(material)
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
    modifier = obj.modifiers.new("Soft_Edges", "BEVEL")
    modifier.width = width
    modifier.segments = segments
    modifier.limit_method = "ANGLE"
    modifier.angle_limit = math.radians(angle)
    modifier.harden_normals = True
    return modifier


def add_box(name, center, dims, material, yaw=0.0, bevel=0.0, parent=None):
    cx, cy, cz = center
    dx, dy, dz = (value * 0.5 for value in dims)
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


def add_beam_between(name, point_a, point_b, width, depth, material, bevel=0.0, parent=None):
    """Прямоугольная балка от точки A до точки B (локальная ось Z — вдоль балки)."""
    point_a = Vector(point_a)
    point_b = Vector(point_b)
    delta = point_b - point_a
    length = delta.length
    if length <= 1e-6:
        return None
    obj = add_box(name, (0.0, 0.0, 0.0), (width, depth, length), material, bevel=bevel, parent=parent)
    obj.rotation_mode = "QUATERNION"
    obj.rotation_quaternion = Vector((0.0, 0.0, 1.0)).rotation_difference(delta.normalized())
    obj.location = (point_a + point_b) * 0.5
    return obj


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
    modifier = target.modifiers.new("Opening", "BOOLEAN")
    modifier.operation = "DIFFERENCE"
    modifier.solver = "EXACT"
    modifier.object = cutter
    apply_modifier(target, modifier)
    bpy.data.objects.remove(cutter, do_unlink=True)


def add_cylinder(
    name, radius, depth, center, material, segments=28, smooth=True,
    bevel=0.0, rotation=(0.0, 0.0, 0.0), parent=None,
):
    verts = []
    for z_value in (-depth * 0.5, depth * 0.5):
        for index in range(segments):
            angle = 2.0 * math.pi * index / segments
            verts.append((radius * math.cos(angle), radius * math.sin(angle), z_value))
    faces = []
    for index in range(segments):
        nxt = (index + 1) % segments
        faces.append((index, nxt, segments + nxt, segments + index))
    faces.append(tuple(reversed(range(segments))))
    faces.append(tuple(range(segments, segments * 2)))
    obj = new_mesh_object(
        name, verts, faces, material, origin=center, bevel=bevel, parent=parent,
    )
    obj.rotation_euler = rotation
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
    for z_value in (-depth * 0.5, depth * 0.5):
        for index in range(segments):
            angle = 2.0 * math.pi * index / segments
            verts.append((radius * math.cos(angle), radius * math.sin(angle), z_value))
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


def add_sphere(name, radius, center, material, segments=24, rings=14, scale=None, parent=None):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segments, v_segments=rings, radius=radius)
    mesh = bpy.data.meshes.new(name + "_mesh")
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    STATE["collection"].objects.link(obj)
    obj.location = center
    if scale is not None:
        obj.scale = scale
    material = resolve_material(material)
    if material is not None:
        mesh.materials.append(material)
    if parent is not None:
        obj.parent = parent
    for polygon in mesh.polygons:
        polygon.use_smooth = True
    return obj


def add_lathe_vertical(name, center_xy, rings, material, segments=24, bevel=0.0, parent=None):
    verts = []
    for z_value, radius in rings:
        for index in range(segments):
            angle = 2.0 * math.pi * index / segments
            verts.append((radius * math.cos(angle), radius * math.sin(angle), z_value))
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


def add_torus_horizontal(name, center, major_radius, minor_radius, material, major_segments=28, minor_segments=8, parent=None):
    """Горизонтальный тор: кольцо лежит в плоскости XY."""
    cx, cy, cz = center
    verts = []
    for index in range(major_segments):
        angle = 2.0 * math.pi * index / major_segments
        radial = Vector((math.cos(angle), math.sin(angle), 0.0))
        for jndex in range(minor_segments):
            tube = 2.0 * math.pi * jndex / minor_segments
            point = Vector((cx, cy, cz)) + radial * (major_radius + minor_radius * math.cos(tube))
            point.z += minor_radius * math.sin(tube)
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
    STATE["collection"].objects.link(obj)
    obj.location = center
    obj.rotation_euler = rotation
    material = resolve_material(material)
    if material is not None:
        curve.materials.append(material)
    if parent is not None:
        obj.parent = parent
    return obj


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
    obj = new_mesh_object(name, verts, faces, None, origin=face, yaw=yaw)
    recalc_normals(obj)
    return obj


def add_arch_glass(name, radius, spring_z, bottom_z, local_y, face, yaw, material, arc_segments=16):
    points = arch_profile(radius, spring_z, bottom_z, arc_segments)
    verts = [(x, local_y, z) for x, z in points]
    return new_mesh_object(
        name, verts, [tuple(range(len(verts)))], material, origin=face, yaw=yaw,
    )


def add_arch_solid(name, radius, spring_z, bottom_z, y_front, y_back, face, yaw, material, arc_segments=16):
    points = arch_profile(radius, spring_z, bottom_z, arc_segments)
    count = len(points)
    verts = [(x, y_front, z) for x, z in points] + [(x, y_back, z) for x, z in points]
    faces = [tuple(reversed(range(count))), tuple(range(count, count * 2))]
    for index in range(count):
        nxt = (index + 1) % count
        faces.append((index, nxt, count + nxt, count + index))
    obj = new_mesh_object(name, verts, faces, material, origin=face, yaw=yaw)
    recalc_normals(obj)
    return obj


def regular_prism(name, sides, radius, z_bottom, z_top, phase, material, bevel=0.0, parent=None):
    verts = []
    for z_value in (z_bottom, z_top):
        for index in range(sides):
            angle = phase + 2.0 * math.pi * index / sides
            verts.append((radius * math.cos(angle), radius * math.sin(angle), z_value))
    faces = [tuple(reversed(range(sides))), tuple(range(sides, sides * 2))]
    for index in range(sides):
        nxt = (index + 1) % sides
        faces.append((index, nxt, sides + nxt, sides + index))
    obj = new_mesh_object(name, verts, faces, material, parent=parent, bevel=bevel)
    recalc_normals(obj)
    return obj


def radial_pyramid(name, sides, radius_bottom, radius_top, z_bottom, z_top, phase, material, center=(0.0, 0.0), parent=None):
    verts = []
    for z_value, radius in ((z_bottom, radius_bottom), (z_top, radius_top)):
        for index in range(sides):
            angle = phase + 2.0 * math.pi * index / sides
            verts.append((center[0] + radius * math.cos(angle), center[1] + radius * math.sin(angle), z_value))
    faces = [tuple(reversed(range(sides))), tuple(range(sides, sides * 2))]
    for index in range(sides):
        nxt = (index + 1) % sides
        faces.append((index, nxt, sides + nxt, sides + index))
    obj = new_mesh_object(name, verts, faces, material, parent=parent)
    recalc_normals(obj)
    return obj


def add_xz_prism(name, points, y_front, y_back, material, bevel=0.0, parent=None):
    """Призма из полигона в плоскости XZ, выдавленная по Y (фронтоны)."""
    count = len(points)
    verts = [(x, y_front, z) for x, z in points] + [(x, y_back, z) for x, z in points]
    faces = [tuple(reversed(range(count))), tuple(range(count, count * 2))]
    for index in range(count):
        nxt = (index + 1) % count
        faces.append((index, nxt, count + nxt, count + index))
    obj = new_mesh_object(name, verts, faces, material, bevel=bevel, parent=parent)
    recalc_normals(obj)
    return obj


def finalize_proto(obj, name):
    """Применяет фаску и переносит объект в коллекцию прототипов."""
    for modifier in list(obj.modifiers):
        apply_modifier(obj, modifier)
    for selected in list(bpy.context.selected_objects):
        selected.select_set(False)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    # Прототипы всегда храним с началом координат в (0, 0, 0): так связанные
    # инстансы можно свободно вращать и переносить, не наследуя сдвиг объекта.
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    obj.select_set(False)
    obj.parent = None
    obj.name = name
    obj.data.name = name + "_mesh"
    for old_collection in list(obj.users_collection):
        old_collection.objects.unlink(obj)
    STATE["prototypes"].objects.link(obj)
    return obj


def finish_prototypes():
    STATE["prototypes"].hide_render = True
    STATE["prototypes"].hide_viewport = True


def spawn_instance(proto, label, matrix):
    """Связанный дубликат: новый объект с общими mesh-данными прототипа."""
    name = "INST_%s_%04d" % (label, len(STATE["spawned_instances"]) + 1)
    obj = bpy.data.objects.new(name, proto.data)
    STATE["details"].objects.link(obj)
    obj.parent = STATE["root"]
    obj.matrix_world = matrix
    STATE["spawned_instances"].append(obj)
    return obj


def make_frame_matrix(x_axis, y_axis, z_axis, origin, length=1.0):
    from mathutils import Matrix
    return Matrix((
        (x_axis.x, y_axis.x * length, z_axis.x, origin.x),
        (x_axis.y, y_axis.y * length, z_axis.y, origin.y),
        (x_axis.z, y_axis.z * length, z_axis.z, origin.z),
        (0.0, 0.0, 0.0, 1.0),
    ))


def add_combined_boxes(name, parts, material, bevel=0.0):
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


def add_arch_band(name, radius, thickness, y_front=-0.055, y_back=0.015, material="trim", arc_segments=16):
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


def make_arch_family(prefix, radius, thickness, spring, bottom, with_sill=True, material="trim"):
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
    }
    if with_sill:
        sill = add_box(
            prefix + "_Sill", (0.0, -0.020, -jamb_height - 0.026),
            (radius * 2.0 + thickness * 2.0 + 0.085, 0.105, 0.046), material, bevel=0.008,
        )
        family["sill"] = finalize_proto(sill, "PROTO_" + prefix + "_Sill")
    return family


def place_arch_instances(label, family, openings):
    from mathutils import Matrix
    for spec in openings:
        base = Matrix.Translation((spec["face_x"], spec["face_y"], spec["spring"])) @ Matrix.Rotation(spec["yaw"], 4, "Z")
        offset = spec["radius"] + spec["thickness"] * 0.5
        for side in (-1.0, 1.0):
            part_matrix = base @ Matrix.Translation((side * offset, 0.0, 0.0))
            spawn_instance(family["jamb"], label + "_Jamb", part_matrix)
            spawn_instance(family["impost"], label + "_Impost", part_matrix)
        spawn_instance(family["archivolt"], label + "_Archivolt", base)
        spawn_instance(family["keystone"], label + "_Keystone", base)
        if family.get("sill") is not None:
            spawn_instance(family["sill"], label + "_Sill", base)


# ---------------------------------------------------------------------------
# Общий PBR-набор для новых моделей
# ---------------------------------------------------------------------------

def new_pbr_material(name):
    material = bpy.data.materials.get(name)
    if material is None:
        material = bpy.data.materials.new(name)
    material.use_nodes = True
    material.use_backface_culling = False
    nodes = material.node_tree.nodes
    links = material.node_tree.links
    bsdf = next(node for node in nodes if node.type == "BSDF_PRINCIPLED")
    return material, nodes, links, bsdf


def set_color_ramp(ramp_node, colors):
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
    distortion=0.2, metallic=0.0, metallic_range=None, roughness_range=(0.7, 0.85),
    bump_strength=0.1, bump_distance=0.01, bump_scale=40.0, bump_detail=3.0,
    mapping_scale=None, coat=0.0, coat_roughness=0.1, emission_hex=None, emission_strength=0.0,
):
    material, nodes, links, bsdf = new_pbr_material(name)
    geometry = nodes.new("ShaderNodeNewGeometry")
    vector_source = geometry.outputs["Position"]
    if mapping_scale is not None:
        mapping = nodes.new("ShaderNodeMapping")
        mapping.inputs["Scale"].default_value = mapping_scale
        links.new(vector_source, mapping.inputs["Vector"])
        vector_source = mapping.outputs["Vector"]
    noise = nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = noise_scale
    noise.inputs["Detail"].default_value = noise_detail
    noise.inputs["Roughness"].default_value = noise_roughness
    noise.inputs["Distortion"].default_value = distortion
    links.new(vector_source, noise.inputs["Vector"])
    ramp = nodes.new("ShaderNodeValToRGB")
    set_color_ramp(ramp, colors)
    links.new(noise.outputs["Factor"], ramp.inputs["Factor"])
    links.new(ramp.outputs["Color"], bsdf.inputs["Base Color"])
    if metallic_range is None:
        bsdf.inputs["Metallic"].default_value = metallic
    else:
        metallic_map = nodes.new("ShaderNodeMapRange")
        metallic_map.inputs["From Min"].default_value = 0.15
        metallic_map.inputs["From Max"].default_value = 0.85
        metallic_map.inputs["To Min"].default_value = metallic_range[0]
        metallic_map.inputs["To Max"].default_value = metallic_range[1]
        links.new(noise.outputs["Factor"], metallic_map.inputs["Value"])
        links.new(metallic_map.outputs["Result"], bsdf.inputs["Metallic"])
    roughness_map = nodes.new("ShaderNodeMapRange")
    roughness_map.inputs["From Min"].default_value = 0.0
    roughness_map.inputs["From Max"].default_value = 1.0
    roughness_map.inputs["To Min"].default_value = roughness_range[0]
    roughness_map.inputs["To Max"].default_value = roughness_range[1]
    links.new(noise.outputs["Factor"], roughness_map.inputs["Value"])
    links.new(roughness_map.outputs["Result"], bsdf.inputs["Roughness"])
    if bump_strength > 0.0:
        bump_noise = nodes.new("ShaderNodeTexNoise")
        bump_noise.inputs["Scale"].default_value = bump_scale
        bump_noise.inputs["Detail"].default_value = bump_detail
        bump_noise.inputs["Roughness"].default_value = 0.58
        bump_noise.inputs["Distortion"].default_value = 0.15
        links.new(vector_source, bump_noise.inputs["Vector"])
        bump = nodes.new("ShaderNodeBump")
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
    material, nodes, links, bsdf = new_pbr_material(name)
    geometry = nodes.new("ShaderNodeNewGeometry")
    separate = nodes.new("ShaderNodeSeparateXYZ")
    links.new(geometry.outputs["Position"], separate.inputs["Vector"])
    add_xy = nodes.new("ShaderNodeMath")
    add_xy.operation = "ADD"
    links.new(separate.outputs["X"], add_xy.inputs[0])
    links.new(separate.outputs["Y"], add_xy.inputs[1])
    combine = nodes.new("ShaderNodeCombineXYZ")
    links.new(add_xy.outputs[0], combine.inputs["X"])
    links.new(separate.outputs["Z"], combine.inputs["Y"])
    combine.inputs["Z"].default_value = 0.0
    brick = nodes.new("ShaderNodeTexBrick")
    brick.offset = 0.5
    brick.offset_frequency = 2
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
    mottle_noise.inputs["Scale"].default_value = mottle_scale
    mottle_noise.inputs["Detail"].default_value = 4.0
    mottle_noise.inputs["Roughness"].default_value = 0.55
    mottle_noise.inputs["Distortion"].default_value = 0.25
    links.new(geometry.outputs["Position"], mottle_noise.inputs["Vector"])
    brightness_map = nodes.new("ShaderNodeMapRange")
    brightness_map.inputs["From Min"].default_value = 0.20
    brightness_map.inputs["From Max"].default_value = 0.80
    brightness_map.inputs["To Min"].default_value = 0.82
    brightness_map.inputs["To Max"].default_value = 1.10
    links.new(mottle_noise.outputs["Factor"], brightness_map.inputs["Value"])
    hsv = nodes.new("ShaderNodeHueSaturation")
    hsv.inputs["Hue"].default_value = 0.5
    hsv.inputs["Saturation"].default_value = 1.0
    hsv.inputs["Value"].default_value = 1.0
    hsv.inputs["Factor"].default_value = 1.0
    links.new(brick.outputs["Color"], hsv.inputs["Color"])
    links.new(brightness_map.outputs["Result"], hsv.inputs["Value"])
    links.new(hsv.outputs["Color"], bsdf.inputs["Base Color"])
    roughness_map = nodes.new("ShaderNodeMapRange")
    roughness_map.inputs["From Min"].default_value = 0.2
    roughness_map.inputs["From Max"].default_value = 0.8
    roughness_map.inputs["To Min"].default_value = roughness_range[0]
    roughness_map.inputs["To Max"].default_value = roughness_range[1]
    links.new(mottle_noise.outputs["Factor"], roughness_map.inputs["Value"])
    links.new(roughness_map.outputs["Result"], bsdf.inputs["Roughness"])
    bsdf.inputs["Metallic"].default_value = 0.0
    micro_noise = nodes.new("ShaderNodeTexNoise")
    micro_noise.inputs["Scale"].default_value = micro_scale
    micro_noise.inputs["Detail"].default_value = 3.0
    micro_noise.inputs["Roughness"].default_value = 0.55
    micro_noise.inputs["Distortion"].default_value = 0.1
    links.new(geometry.outputs["Position"], micro_noise.inputs["Vector"])
    joint_bump = nodes.new("ShaderNodeBump")
    joint_bump.inputs["Strength"].default_value = bump_strength
    joint_bump.inputs["Distance"].default_value = bump_distance
    links.new(brick.outputs["Factor"], joint_bump.inputs["Height"])
    micro_bump = nodes.new("ShaderNodeBump")
    micro_bump.inputs["Strength"].default_value = 0.16
    micro_bump.inputs["Distance"].default_value = bump_distance * 0.55
    links.new(micro_noise.outputs["Factor"], micro_bump.inputs["Height"])
    links.new(joint_bump.outputs["Normal"], micro_bump.inputs["Normal"])
    links.new(micro_bump.outputs["Normal"], bsdf.inputs["Normal"])
    material.diffuse_color = color_from_hex(color_a)
    return material


def make_amber_glass_pbr(name):
    material, nodes, links, bsdf = new_pbr_material(name)
    geometry = nodes.new("ShaderNodeNewGeometry")
    noise = nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 5.5
    noise.inputs["Detail"].default_value = 3.0
    noise.inputs["Roughness"].default_value = 0.5
    noise.inputs["Distortion"].default_value = 0.35
    links.new(geometry.outputs["Position"], noise.inputs["Vector"])
    ramp = nodes.new("ShaderNodeValToRGB")
    set_color_ramp(ramp, [(0.22, "#6B2A10"), (0.52, "#B95820"), (0.80, "#F1A14B"), (0.94, "#FFD083")])
    links.new(noise.outputs["Factor"], ramp.inputs["Factor"])
    links.new(ramp.outputs["Color"], bsdf.inputs["Emission Color"])
    bsdf.inputs["Base Color"].default_value = color_from_hex("#3B1A0F")
    bsdf.inputs["Roughness"].default_value = 0.16
    bsdf.inputs["Emission Strength"].default_value = 1.35
    bsdf.inputs["Coat Weight"].default_value = 0.14
    bsdf.inputs["Coat Roughness"].default_value = 0.08
    material.diffuse_color = color_from_hex("#C56A2A")
    return material


def make_blue_glass_pbr(name):
    material, nodes, links, bsdf = new_pbr_material(name)
    bsdf.inputs["Base Color"].default_value = color_from_hex("#1F547D")
    bsdf.inputs["Roughness"].default_value = 0.10
    bsdf.inputs["IOR"].default_value = 1.46
    bsdf.inputs["Coat Weight"].default_value = 0.35
    bsdf.inputs["Coat Roughness"].default_value = 0.04
    bsdf.inputs["Transmission Weight"].default_value = 0.20
    material.diffuse_color = color_from_hex("#1F547D")
    return material


def apply_pbr_materials():
    """Заменяет глиняные ключи палитры на общие PBR-материалы."""
    pbr_stucco = make_noise_pbr(
        "PBR_Stucco_Warm",
        [(0.16, "#E9D8BE"), (0.45, "#DCC5A5"), (0.72, "#CEB38E"), (0.90, "#BFA077")],
        noise_scale=3.2, noise_detail=6.0, distortion=0.18, roughness_range=(0.77, 0.90),
        bump_strength=0.07, bump_distance=0.006, bump_scale=62.0, bump_detail=3.0,
    )
    pbr_carved = make_noise_pbr(
        "PBR_Carved_Travertine",
        [(0.18, "#ECDFC9"), (0.45, "#E0CCAF"), (0.72, "#CEB594"), (0.90, "#BC9F78"), (1.0, "#A98C68")],
        noise_scale=4.2, noise_detail=7.0, distortion=0.25, roughness_range=(0.56, 0.76),
        bump_strength=0.11, bump_distance=0.008, bump_scale=42.0, bump_detail=3.0,
    )
    pbr_stucco_cream = make_noise_pbr(
        "PBR_Stucco_Cream",
        [(0.16, "#E7DFD3"), (0.45, "#DCD1C0"), (0.72, "#CDBFAA"), (0.90, "#BCAB92")],
        noise_scale=3.2, noise_detail=6.0, distortion=0.18, roughness_range=(0.77, 0.90),
        bump_strength=0.07, bump_distance=0.006, bump_scale=62.0, bump_detail=3.0,
    )
    pbr_stone = make_masonry_pbr(
        "PBR_Warm_Ashlar",
        "#C2A983", "#B2956E", "#81694F",
        brick_width=0.44, row_height=0.22, mortar_size=0.007,
        roughness_range=(0.78, 0.90), bump_strength=0.27, bump_distance=0.017,
        micro_scale=42.0, mottle_scale=3.0,
    )
    pbr_marble = make_noise_pbr(
        "PBR_Marble_Duomo",
        [(0.16, "#F0E5D5"), (0.42, "#DFCBBA"), (0.66, "#CBB8A6"), (0.82, "#D7B9A2"), (0.95, "#BDB19B")],
        noise_scale=3.6, noise_detail=8.0, distortion=0.8, roughness_range=(0.34, 0.52),
        bump_strength=0.045, bump_distance=0.003, bump_scale=48.0, bump_detail=3.0,
        coat=0.18, coat_roughness=0.10,
    )
    pbr_roof = make_noise_pbr(
        "PBR_Terracotta_Roof",
        [(0.15, "#742F1E"), (0.38, "#933E29"), (0.62, "#A84F33"), (0.82, "#B65E3C"), (0.95, "#C06B45")],
        noise_scale=7.5, noise_detail=6.0, distortion=0.35, roughness_range=(0.68, 0.84),
        bump_strength=0.20, bump_distance=0.014, bump_scale=27.0, bump_detail=3.0,
    )
    pbr_tile = make_noise_pbr(
        "PBR_Terracotta_TileRolls",
        [(0.15, "#893A25"), (0.40, "#A64A31"), (0.65, "#B85739"), (0.85, "#C26642")],
        noise_scale=16.0, noise_detail=5.0, distortion=0.30, roughness_range=(0.66, 0.84),
        bump_strength=0.20, bump_distance=0.010, bump_scale=44.0, bump_detail=3.0,
    )
    pbr_oak = make_noise_pbr(
        "PBR_Oak_Wood",
        [(0.15, "#2A1C13"), (0.40, "#442E20"), (0.65, "#5B3D28"), (0.85, "#704D31"), (0.96, "#7D5939")],
        noise_scale=3.0, noise_detail=6.0, distortion=0.35, roughness_range=(0.55, 0.74),
        bump_strength=0.09, bump_distance=0.007, bump_scale=50.0, bump_detail=3.0,
        mapping_scale=(6.5, 6.5, 1.25),
    )
    pbr_oak_dark = make_noise_pbr(
        "PBR_Oak_Dark",
        [(0.15, "#1E140D"), (0.40, "#332317"), (0.65, "#48311E"), (0.85, "#57402A")],
        noise_scale=3.2, noise_detail=6.0, distortion=0.35, roughness_range=(0.58, 0.78),
        bump_strength=0.09, bump_distance=0.007, bump_scale=50.0, bump_detail=3.0,
        mapping_scale=(6.5, 6.5, 1.25),
    )
    pbr_iron = make_noise_pbr(
        "PBR_Wrought_Iron",
        [(0.15, "#181715"), (0.45, "#292520"), (0.70, "#3A322A"), (0.88, "#4A392A"), (0.97, "#5F452E")],
        noise_scale=14.0, noise_detail=5.0, distortion=0.25, metallic_range=(0.35, 0.80),
        roughness_range=(0.66, 0.42), bump_strength=0.05, bump_distance=0.004,
        bump_scale=62.0, bump_detail=3.0,
    )
    pbr_gold = make_noise_pbr(
        "PBR_Gold_Gilded",
        [(0.15, "#AE7C32"), (0.40, "#D2A04B"), (0.62, "#E6B966"), (0.82, "#F0CD83"), (0.95, "#F8E1A7")],
        noise_scale=12.0, noise_detail=5.0, distortion=0.20, metallic_range=(0.12, 0.65),
        roughness_range=(0.42, 0.26), bump_strength=0.018, bump_distance=0.0015,
        bump_scale=80.0, bump_detail=2.0,
    )
    pbr_copper = make_noise_pbr(
        "PBR_Copper_Aged",
        [(0.15, "#8A4A2B"), (0.40, "#B66B40"), (0.65, "#D48C56"), (0.82, "#E6A56D"), (0.95, "#F0B67E")],
        noise_scale=8.0, noise_detail=5.0, distortion=0.22, metallic_range=(0.12, 0.72),
        roughness_range=(0.50, 0.26), bump_strength=0.04, bump_distance=0.003,
        bump_scale=58.0, bump_detail=3.0, coat=0.1, coat_roughness=0.12,
    )
    pbr_ivory = make_noise_pbr(
        "PBR_Ivory_Paint",
        [(0.20, "#E5D5B8"), (0.50, "#F3E6CC"), (0.80, "#DECAA8")],
        noise_scale=15.0, noise_detail=4.0, distortion=0.15, roughness_range=(0.50, 0.63),
        bump_strength=0.015, bump_distance=0.002, bump_scale=68.0, bump_detail=2.0,
    )
    pbr_shutter = make_noise_pbr(
        "PBR_Green_PaintedWood",
        [(0.15, "#273A2E"), (0.40, "#304937"), (0.65, "#3A5440"), (0.85, "#435F49"), (0.94, "#36543F")],
        noise_scale=4.2, noise_detail=6.0, distortion=0.25, roughness_range=(0.42, 0.58),
        bump_strength=0.04, bump_distance=0.004, bump_scale=55.0, bump_detail=3.0,
        mapping_scale=(8.0, 8.0, 1.3),
    )
    pbr_blue_paint = make_noise_pbr(
        "PBR_Blue_PaintedWood",
        [(0.15, "#284F73"), (0.40, "#356A92"), (0.65, "#4380AA"), (0.85, "#5594BD"), (0.94, "#3C749B")],
        noise_scale=4.2, noise_detail=6.0, distortion=0.25, roughness_range=(0.40, 0.56),
        bump_strength=0.04, bump_distance=0.004, bump_scale=55.0, bump_detail=3.0,
        mapping_scale=(8.0, 8.0, 1.3),
    )
    pbr_blue_glaze = make_noise_pbr(
        "PBR_Blue_Glaze",
        [(0.15, "#245D87"), (0.40, "#347CAE"), (0.65, "#4C98C8"), (0.85, "#6BB4DB"), (0.94, "#3A82B2")],
        noise_scale=9.0, noise_detail=5.0, distortion=0.35, roughness_range=(0.18, 0.36),
        bump_strength=0.035, bump_distance=0.003, bump_scale=52.0, bump_detail=3.0,
        coat=0.35, coat_roughness=0.07,
    )
    pbr_fabric_cream = make_noise_pbr(
        "PBR_Fabric_Cream",
        [(0.20, "#D8C6A5"), (0.50, "#E9D9BD"), (0.80, "#DDC8A6")],
        noise_scale=22.0, noise_detail=4.0, distortion=0.18, roughness_range=(0.82, 0.92),
        bump_strength=0.05, bump_distance=0.003, bump_scale=86.0, bump_detail=2.0,
    )
    pbr_fabric_terracotta = make_noise_pbr(
        "PBR_Fabric_Terracotta",
        [(0.20, "#843A29"), (0.50, "#B2553B"), (0.80, "#9B4630")],
        noise_scale=22.0, noise_detail=4.0, distortion=0.18, roughness_range=(0.82, 0.92),
        bump_strength=0.05, bump_distance=0.003, bump_scale=86.0, bump_detail=2.0,
    )
    pbr_fabric_blue = make_noise_pbr(
        "PBR_Fabric_Blue",
        [(0.20, "#315F87"), (0.50, "#4C86B6"), (0.80, "#3E76A3")],
        noise_scale=22.0, noise_detail=4.0, distortion=0.18, roughness_range=(0.78, 0.90),
        bump_strength=0.05, bump_distance=0.003, bump_scale=86.0, bump_detail=2.0,
    )
    pbr_interior = make_noise_pbr(
        "PBR_Interior_Plaster",
        [(0.15, "#715138"), (0.45, "#916A48"), (0.72, "#B0845A"), (0.90, "#C19667")],
        noise_scale=4.0, noise_detail=6.0, distortion=0.35, roughness_range=(0.78, 0.90),
        bump_strength=0.08, bump_distance=0.007, bump_scale=52.0, bump_detail=3.0,
    )
    pbr_floor = make_noise_pbr(
        "PBR_Interior_Floor",
        [(0.20, "#443326"), (0.50, "#5F4A38"), (0.80, "#775C45")],
        noise_scale=6.0, noise_detail=6.0, distortion=0.25, roughness_range=(0.65, 0.82),
        bump_strength=0.10, bump_distance=0.007, bump_scale=38.0, bump_detail=3.0,
    )
    pbr_leaves = make_noise_pbr(
        "PBR_Foliage_Leaves",
        [(0.15, "#2F4B2F"), (0.45, "#466B3D"), (0.72, "#668A53"), (0.92, "#7C9B62")],
        noise_scale=11.0, noise_detail=5.0, distortion=0.45, roughness_range=(0.62, 0.82),
        bump_strength=0.07, bump_distance=0.004, bump_scale=72.0, bump_detail=3.0,
        coat=0.10, coat_roughness=0.20,
    )
    pbr_flowers = make_noise_pbr(
        "PBR_Flowers_Red",
        [(0.20, "#A9362F"), (0.50, "#D75C42"), (0.80, "#ED8456")],
        noise_scale=18.0, noise_detail=3.0, distortion=0.2, roughness_range=(0.48, 0.64),
        bump_strength=0.02, bump_distance=0.002, bump_scale=90.0, bump_detail=2.0,
    )
    pbr_soot = make_noise_pbr(
        "PBR_Soot_Charcoal",
        [(0.20, "#0B0907"), (0.55, "#17130F"), (0.85, "#241C14")],
        noise_scale=10.0, noise_detail=4.0, distortion=0.2, roughness_range=(0.84, 0.95),
        bump_strength=0.06, bump_distance=0.004, bump_scale=60.0, bump_detail=3.0,
    )
    pbr_water_honey = make_noise_pbr(
        "PBR_Water_Honey",
        [(0.15, "#8C531C"), (0.40, "#C18A35"), (0.70, "#DDA944"), (0.92, "#F1CA70")],
        noise_scale=7.0, noise_detail=4.0, distortion=0.75, roughness_range=(0.10, 0.22),
        bump_strength=0.035, bump_distance=0.002, bump_scale=48.0, bump_detail=3.0,
        coat=0.55, coat_roughness=0.05, emission_hex="#B8781F", emission_strength=0.06,
    )
    pbr_water_blue = make_noise_pbr(
        "PBR_Water_Blue",
        [(0.15, "#1D4E77"), (0.40, "#2F79AA"), (0.70, "#4C97C6"), (0.92, "#8EC4E4")],
        noise_scale=7.0, noise_detail=4.0, distortion=0.75, roughness_range=(0.10, 0.22),
        bump_strength=0.035, bump_distance=0.002, bump_scale=48.0, bump_detail=3.0,
        coat=0.55, coat_roughness=0.05, emission_hex="#2E7FB4", emission_strength=0.06,
    )
    pbr_foam = make_noise_pbr(
        "PBR_Fountain_Foam",
        [(0.20, "#D9C5A0"), (0.50, "#EEE0C5"), (0.80, "#F8F0E2")],
        noise_scale=18.0, noise_detail=4.0, distortion=0.30, roughness_range=(0.42, 0.58),
        bump_strength=0.06, bump_distance=0.004, bump_scale=70.0, bump_detail=3.0,
        coat=0.15, coat_roughness=0.15,
    )
    pbr_foam_blue = make_noise_pbr(
        "PBR_Fountain_FoamBlue",
        [(0.20, "#B9D5E7"), (0.50, "#D6E9F5"), (0.80, "#F1FAFF")],
        noise_scale=18.0, noise_detail=4.0, distortion=0.30, roughness_range=(0.42, 0.58),
        bump_strength=0.06, bump_distance=0.004, bump_scale=70.0, bump_detail=3.0,
        coat=0.15, coat_roughness=0.15,
    )
    pbr_rope = make_noise_pbr(
        "PBR_Rope_Fiber",
        [(0.18, "#7D643F"), (0.45, "#A28458"), (0.72, "#C0A273"), (0.92, "#D9BE8F")],
        noise_scale=24.0, noise_detail=5.0, distortion=0.45, roughness_range=(0.78, 0.92),
        bump_strength=0.13, bump_distance=0.004, bump_scale=88.0, bump_detail=3.0,
        mapping_scale=(3.0, 3.0, 26.0),
    )
    pbr_ochre = make_noise_pbr(
        "PBR_Ochre_LimePlaster",
        [(0.16, "#B98740"), (0.42, "#D1A258"), (0.70, "#DDB66B"), (0.90, "#E7C583")],
        noise_scale=5.0, noise_detail=6.0, distortion=0.25, roughness_range=(0.58, 0.74),
        bump_strength=0.085, bump_distance=0.006, bump_scale=46.0, bump_detail=3.0,
        coat=0.12, coat_roughness=0.20,
    )
    pbr_bronze = make_noise_pbr(
        "PBR_Bronze_Statue",
        [(0.14, "#4F3D28"), (0.38, "#765B37"), (0.62, "#9A7747"), (0.84, "#B58F59"), (0.95, "#C7A56F")],
        noise_scale=6.0, noise_detail=7.0, distortion=0.40, metallic_range=(0.45, 0.88),
        roughness_range=(0.56, 0.34), bump_strength=0.05, bump_distance=0.004, bump_scale=34.0, bump_detail=3.0,
    )
    pbr_earth = make_noise_pbr(
        "PBR_Earth_Bank",
        [(0.16, "#6D5540"), (0.42, "#8A6D52"), (0.70, "#A58768"), (0.90, "#B99C7B")],
        noise_scale=3.5, noise_detail=7.0, distortion=0.40, roughness_range=(0.82, 0.94),
        bump_strength=0.35, bump_distance=0.040, bump_scale=22.0, bump_detail=4.0,
    )
    pbr_grass = make_noise_pbr(
        "PBR_Lawn_Grass",
        [(0.16, "#364B2B"), (0.40, "#4C6338"), (0.66, "#637B47"), (0.86, "#7A9056"), (0.96, "#8B9D64")],
        noise_scale=4.5, noise_detail=7.0, distortion=0.50, roughness_range=(0.82, 0.95),
        bump_strength=0.22, bump_distance=0.015, bump_scale=28.0, bump_detail=4.0,
    )
    pbr_plaza = make_noise_pbr(
        "PBR_Plaza_Travertine",
        [(0.16, "#BBA27B"), (0.42, "#CEB792"), (0.70, "#DCC7A4"), (0.90, "#C8AF88")],
        noise_scale=4.8, noise_detail=7.0, distortion=0.30, roughness_range=(0.58, 0.78),
        bump_strength=0.14, bump_distance=0.012, bump_scale=32.0, bump_detail=4.0,
        mapping_scale=(1.0, 1.0, 14.0),
    )
    pbr_cypress = make_noise_pbr(
        "PBR_Cypress_Needles",
        [(0.14, "#24392A"), (0.36, "#315035"), (0.60, "#426341"), (0.82, "#55774F"), (0.94, "#66885C")],
        noise_scale=13.0, noise_detail=7.0, distortion=0.55, roughness_range=(0.82, 0.95),
        bump_strength=0.16, bump_distance=0.010, bump_scale=82.0, bump_detail=4.0,
    )
    pbr_cypress_light = make_noise_pbr(
        "PBR_Cypress_Tips",
        [(0.16, "#2D4A33"), (0.40, "#3F6245"), (0.64, "#567856"), (0.84, "#6C8E6C"), (0.95, "#7EA07E")],
        noise_scale=14.0, noise_detail=7.0, distortion=0.55, roughness_range=(0.80, 0.94),
        bump_strength=0.15, bump_distance=0.010, bump_scale=84.0, bump_detail=4.0,
    )
    pbr_olive = make_noise_pbr(
        "PBR_Olive_Leaves",
        [(0.16, "#56624B"), (0.42, "#6D7B5F"), (0.68, "#859376"), (0.88, "#9CA98B")],
        noise_scale=13.0, noise_detail=7.0, distortion=0.60, roughness_range=(0.82, 0.95),
        bump_strength=0.12, bump_distance=0.008, bump_scale=78.0, bump_detail=4.0,
    )
    pbr_olive_light = make_noise_pbr(
        "PBR_Olive_LeavesLight",
        [(0.16, "#74816A"), (0.42, "#8B977F"), (0.68, "#A2AE96"), (0.88, "#B8C2AC")],
        noise_scale=13.0, noise_detail=7.0, distortion=0.60, roughness_range=(0.82, 0.95),
        bump_strength=0.12, bump_distance=0.008, bump_scale=78.0, bump_detail=4.0,
    )
    pbr_lavender = make_noise_pbr(
        "PBR_Lavender_Bloom",
        [(0.16, "#514175"), (0.40, "#6A5792"), (0.64, "#8570B3"), (0.86, "#A18ACD"), (0.96, "#B59FD9")],
        noise_scale=18.0, noise_detail=6.0, distortion=0.45, roughness_range=(0.72, 0.88),
        bump_strength=0.18, bump_distance=0.006, bump_scale=90.0, bump_detail=4.0,
    )
    pbr_glass = make_amber_glass_pbr("PBR_Amber_Glass")
    pbr_blue_glass = make_blue_glass_pbr("PBR_Blue_Glass")
    pbr_by_old = {
        "BLK_Main_Clay": pbr_stucco,
        "BLK_Stucco_Clay": pbr_stucco,
        "BLK_StuccoCream_Clay": pbr_stucco_cream,
        "BLK_Stone_Clay": pbr_stone,
        "BLK_Trim_Clay": pbr_carved,
        "BLK_Roof_Clay": pbr_roof,
        "BLK_TileRoll_Clay": pbr_tile,
        "BLK_Oak_Clay": pbr_oak,
        "BLK_OakDark_Clay": pbr_oak_dark,
        "BLK_Iron_Clay": pbr_iron,
        "BLK_Gold_Clay": pbr_gold,
        "BLK_Copper_Clay": pbr_copper,
        "BLK_Glass_Clay": pbr_glass,
        "BLK_GlassBlue_Clay": pbr_blue_glass,
        "BLK_Ivory_Clay": pbr_ivory,
        "BLK_Green_Clay": pbr_shutter,
        "BLK_FabricCream_Clay": pbr_fabric_cream,
        "BLK_FabricTerracotta_Clay": pbr_fabric_terracotta,
        "BLK_Blue_Clay": pbr_fabric_blue,
        "BLK_BluePaint_Clay": pbr_blue_paint,
        "BLK_BlueGlaze_Clay": pbr_blue_glaze,
        "BLK_Interior_Clay": pbr_interior,
        "BLK_Floor_Clay": pbr_floor,
        "BLK_Leaves_Clay": pbr_leaves,
        "BLK_Flowers_Clay": pbr_flowers,
        "BLK_Marble_Clay": pbr_marble,
        "BLK_Soot_Clay": pbr_soot,
        "BLK_WaterHoney_Clay": pbr_water_honey,
        "BLK_WaterBlue_Clay": pbr_water_blue,
        "BLK_Foam_Clay": pbr_foam,
        "BLK_FoamBlue_Clay": pbr_foam_blue,
        "BLK_Rope_Clay": pbr_rope,
        "BLK_Ochre_Clay": pbr_ochre,
        "BLK_Bronze_Clay": pbr_bronze,
        "BLK_Earth_Clay": pbr_earth,
        "BLK_Grass_Clay": pbr_grass,
        "BLK_Plaza_Clay": pbr_plaza,
        "BLK_Cypress_Clay": pbr_cypress,
        "BLK_CypressLight_Clay": pbr_cypress_light,
        "BLK_Olive_Clay": pbr_olive,
        "BLK_OliveLight_Clay": pbr_olive_light,
        "BLK_Lavender_Clay": pbr_lavender,
    }
    assigned = 0
    unmatched = []
    for mesh in bpy.data.meshes:
        if mesh.users <= 0:
            continue
        old_name = ""
        for material in mesh.materials:
            if material is not None:
                old_name = material.name
                break
        target = pbr_by_old.get(old_name)
        if target is None:
            unmatched.append((mesh.name, old_name))
            # Чужие/уже готовые PBR-материалы не трогаем: это важно при
            # сборке карты из импортированных ассетов.
            continue
        mesh.materials.clear()
        mesh.materials.append(target)
        for polygon in mesh.polygons:
            polygon.material_index = 0
        assigned += 1
    curve_count = 0
    for curve in bpy.data.curves:
        if curve.users <= 0:
            continue
        old_name = ""
        for material in curve.materials:
            if material is not None:
                old_name = material.name
                break
        target = pbr_by_old.get(old_name)
        if target is None:
            unmatched.append((curve.name, old_name))
            continue
        curve.materials.clear()
        curve.materials.append(target)
        curve_count += 1
    STATE["pbr_assigned"] = assigned
    STATE["pbr_curves"] = curve_count
    print("PBR_MESHES", assigned, "PBR_CURVES", curve_count)
    print("PBR_UNMATCHED", unmatched[:10])


# ---------------------------------------------------------------------------
# Общий закатный свет для новых моделей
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


def setup_golden_hour_world():
    scene = STATE["scene"]
    world = bpy.data.worlds.new("GoldenHour_Sky")
    world.use_nodes = True
    nodes = world.node_tree.nodes
    links = world.node_tree.links
    background = next(node for node in nodes if node.type == "BACKGROUND")
    coordinates = nodes.new("ShaderNodeTexCoord")
    split = nodes.new("ShaderNodeSeparateXYZ")
    links.new(coordinates.outputs["Generated"], split.inputs["Vector"])
    height = nodes.new("ShaderNodeMapRange")
    height.inputs["From Min"].default_value = -0.4
    height.inputs["From Max"].default_value = 0.9
    height.inputs["To Min"].default_value = 0.0
    height.inputs["To Max"].default_value = 1.0
    links.new(split.outputs["Z"], height.inputs["Value"])
    sky = nodes.new("ShaderNodeValToRGB")
    set_color_ramp(sky, [
        (0.00, "#1A1219"), (0.22, "#34222A"), (0.30, "#9A5040"), (0.35, "#EE9C5C"),
        (0.45, "#D38B85"), (0.60, "#8394BB"), (0.80, "#4B6392"), (1.00, "#293C60"),
    ])
    links.new(height.outputs["Result"], sky.inputs["Factor"])
    links.new(sky.outputs["Color"], background.inputs["Color"])
    background.inputs["Strength"].default_value = 0.60
    scene.world = world
    return world


def setup_golden_hour_lighting(target_z=1.35, interior_lights=None, sign_target=None, sign_energy=24.0, scale=1.0):
    scene = STATE["scene"]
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
    target = Vector((0.0, 0.0, target_z))
    sun_position = target + (towards_camera * 3.5 - screen_right * 5.0 + screen_up * 2.5) * scale
    sun_data = bpy.data.lights.new("GoldenHour_KeySun_data", "SUN")
    sun_data.energy = 2.4
    sun_data.color = color_from_hex("#FFD4A6")[:3]
    sun_data.angle = math.radians(3.0)
    sun = bpy.data.objects.new("GoldenHour_KeySun", sun_data)
    lighting.objects.link(sun)
    sun.location = sun_position
    look_at(sun, target)
    fill_position = target + (towards_camera * 5.0 + screen_right * 5.0 + screen_up * 2.2) * scale
    add_golden_area_light(
        lighting, "GoldenHour_SkyFill", fill_position, target,
        470.0 * scale * scale, "#A3B9E8", 6.5 * scale,
    )
    rim_position = target + Vector((3.6, 4.2, 3.4)) * scale
    add_golden_area_light(
        lighting, "GoldenHour_BackRim", rim_position, target,
        480.0 * scale * scale, "#FFAF82", 4.5 * scale,
    )
    if interior_lights:
        for index, item in enumerate(interior_lights):
            add_golden_area_light(
                lighting, "GoldenHour_Interior_%d" % index,
                item["position"], item["target"], item["energy"], item.get("color", "#FFAD66"), item.get("size", 0.8),
            )
    if sign_target is not None:
        add_golden_area_light(
            lighting, "GoldenHour_SignBounce",
            (sign_target[0] + 0.20, sign_target[1] - 1.70, sign_target[2] + 0.14), sign_target,
            sign_energy, "#FFD09A", 2.4,
        )
    setup_golden_hour_world()
    try:
        scene.view_settings.look = "AgX - Medium High Contrast"
    except Exception:
        pass
    scene.view_settings.exposure = 0.15
    STATE["lighting_collection"] = lighting
    print("LIGHTING_SETUP_TARGET", target_z, "SCALE", scale, "LIGHTS", len(lighting.objects))
    return lighting


def configure_render(scene, res, samples, transparent=True):
    scene.render.resolution_x = res
    scene.render.resolution_y = res
    scene.render.resolution_percentage = 100
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = samples
    scene.cycles.use_denoising = True
    scene.render.film_transparent = transparent
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA" if transparent else "RGB"
    scene.render.image_settings.color_depth = "8"
    scene.render.image_settings.compression = 35


def mesh_bounds(collection):
    bounds_min = Vector((1e9, 1e9, 1e9))
    bounds_max = Vector((-1e9, -1e9, -1e9))
    geometry_count = 0
    for obj in collection.all_objects:
        if obj.type not in {"MESH", "CURVE", "FONT"}:
            continue
        geometry_count += 1
        for corner in obj.bound_box:
            point = obj.matrix_world @ Vector(corner)
            bounds_min.x = min(bounds_min.x, point.x)
            bounds_min.y = min(bounds_min.y, point.y)
            bounds_min.z = min(bounds_min.z, point.z)
            bounds_max.x = max(bounds_max.x, point.x)
            bounds_max.y = max(bounds_max.y, point.y)
            bounds_max.z = max(bounds_max.z, point.z)
    return bounds_min, bounds_max, geometry_count
