"""Florentine Renaissance brewery for the existing default Blender camera/light.

The scene is rebuilt idempotently from the default Camera/Light scene.  The
camera transform/lens/sensor and all light objects are never touched.  Only
the render aspect is changed to square so the whole dome fits at 50 mm.
"""

import bpy
import bmesh
import math
import os
from mathutils import Matrix, Vector


WORKSPACE = r"C:\Users\levan\Downloads\COCNOMERDVA"
OUT_DIR = os.path.join(WORKSPACE, "blender")
BLEND_PATH = os.path.join(OUT_DIR, "florentine_brewery.blend")
RENDER_PATH = os.path.join(OUT_DIR, "florentine_brewery.png")
os.makedirs(OUT_DIR, exist_ok=True)

scene = bpy.context.scene
camera = scene.camera
lights = [obj for obj in scene.objects if obj.type == "LIGHT"]
if camera is None or not lights:
    raise RuntimeError("В стартовой сцене нет Camera/Light — камеру и свет нельзя сохранить.")


def camera_signature():
    return {
        "name": camera.name,
        "location": tuple(round(v, 8) for v in camera.location),
        "rotation": tuple(round(v, 8) for v in camera.rotation_euler),
        "scale": tuple(round(v, 8) for v in camera.scale),
        "lens": round(float(camera.data.lens), 8),
        "sensor_width": round(float(camera.data.sensor_width), 8),
        "sensor_height": round(float(camera.data.sensor_height), 8),
        "sensor_fit": str(camera.data.sensor_fit),
        "camera_type": str(camera.data.type),
    }


def light_signature():
    result = {}
    for light in lights:
        result[light.name] = {
            "location": tuple(round(v, 8) for v in light.location),
            "rotation": tuple(round(v, 8) for v in light.rotation_euler),
            "scale": tuple(round(v, 8) for v in light.scale),
            "type": str(light.data.type),
            "energy": round(float(light.data.energy), 8),
            "color": tuple(round(v, 8) for v in light.data.color),
            "shadow_soft_size": round(float(getattr(light.data, "shadow_soft_size", 0.0)), 8),
        }
    return result


CAMERA_BEFORE = camera_signature()
LIGHTS_BEFORE = light_signature()

# Rebuild only our own content.  Camera and Light objects stay in their original
# collection and are never selected, moved, re-created or have data changed.
for obj in list(bpy.data.objects):
    if obj.type in {"CAMERA", "LIGHT"}:
        continue
    bpy.data.objects.remove(obj, do_unlink=True)
for collection_name in ("Brewery", "Environment"):
    old = bpy.data.collections.get(collection_name)
    if old is not None:
        bpy.data.collections.remove(old)
for material in list(bpy.data.materials):
    bpy.data.materials.remove(material)
for block_collection in (bpy.data.meshes, bpy.data.curves):
    for datablock in list(block_collection):
        if datablock.users == 0:
            block_collection.remove(datablock)

brewery = bpy.data.collections.new("Brewery")
scene.collection.children.link(brewery)
environment = bpy.data.collections.new("Environment")
scene.collection.children.link(environment)

root = bpy.data.objects.new("Brewery_Root", None)
root.empty_display_type = "CUBE"
root.empty_display_size = 0.25
brewery.objects.link(root)
root["style"] = "Florentine Renaissance"
root["base_width_m"] = 4.0
root["base_depth_m"] = 4.0
root["base_height_m"] = 0.24
root["camera_and_light_untouched"] = True

env_root = bpy.data.objects.new("Environment_Root", None)
env_root.empty_display_type = "PLAIN_AXES"
env_root.empty_display_size = 0.35
environment.objects.link(env_root)


# ---------------------------------------------------------------------------
# Materials and procedural textures
# ---------------------------------------------------------------------------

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


def make_material(
    name,
    color_a,
    color_b=None,
    roughness=0.82,
    metallic=0.0,
    noise_scale=5.0,
    noise_detail=3.0,
    bump_strength=0.0,
    emission=None,
    emission_strength=0.0,
):
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    material.use_backface_culling = False
    nodes = material.node_tree.nodes
    links = material.node_tree.links
    bsdf = next(node for node in nodes if node.type == "BSDF_PRINCIPLED")
    a = color_from_hex(color_a)
    b = color_from_hex(color_b) if color_b else a
    material.diffuse_color = a
    bsdf.inputs["Base Color"].default_value = a
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic

    texcoord = None
    noise = None
    if color_b is not None or bump_strength > 0.0:
        texcoord = nodes.new("ShaderNodeTexCoord")
        texcoord.location = (-720, 80)
        noise = nodes.new("ShaderNodeTexNoise")
        noise.location = (-520, 80)
        noise.inputs["Scale"].default_value = noise_scale
        noise.inputs["Detail"].default_value = noise_detail
        noise.inputs["Roughness"].default_value = 0.62
        links.new(texcoord.outputs["Object"], noise.inputs["Vector"])

    if color_b is not None:
        ramp = nodes.new("ShaderNodeValToRGB")
        ramp.location = (-290, 140)
        ramp.color_ramp.elements[0].position = 0.27
        ramp.color_ramp.elements[0].color = a
        ramp.color_ramp.elements[1].position = 0.73
        ramp.color_ramp.elements[1].color = b
        links.new(noise.outputs["Fac"], ramp.inputs["Fac"])
        links.new(ramp.outputs["Color"], bsdf.inputs["Base Color"])

    if bump_strength > 0.0:
        bump = nodes.new("ShaderNodeBump")
        bump.location = (-250, -140)
        bump.inputs["Strength"].default_value = bump_strength
        bump.inputs["Distance"].default_value = 0.045
        links.new(noise.outputs["Fac"], bump.inputs["Height"])
        links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])

    if emission is not None:
        bsdf.inputs["Emission Color"].default_value = color_from_hex(emission)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    return material


mat_travertine = make_material(
    "01_Travertine_Plinth", "#E2D1B0", "#CDBA96", roughness=0.84,
    noise_scale=4.0, bump_strength=0.14,
)
mat_stone_rustic = make_material(
    "02_Rusticated_Pietra_Serena", "#A99D88", "#8A7F6E", roughness=0.91,
    noise_scale=6.5, bump_strength=0.28,
)
mat_stucco = make_material(
    "03_Warm_Stucco", "#F1E2C5", "#DFCDAC", roughness=0.88,
    noise_scale=3.0, bump_strength=0.08,
)
mat_carved_stone = make_material(
    "04_Carved_Travertine_Trim", "#F0E2C6", "#D8C8A8", roughness=0.78,
    noise_scale=4.0, bump_strength=0.12,
)
mat_terracotta = make_material(
    "05_Terracotta_Roof", "#C16643", "#9A492F", roughness=0.86,
    noise_scale=19.0, bump_strength=0.35,
)
mat_terracotta_dome = make_material(
    "06_Terracotta_Dome", "#BA5838", "#93422D", roughness=0.83,
    noise_scale=13.0, bump_strength=0.28,
)
mat_terracotta_ridge = make_material(
    "07_Terracotta_Tile_Ribs", "#CE7854", "#AC593C", roughness=0.8,
    noise_scale=24.0, bump_strength=0.16,
)
mat_dome_rib = make_material(
    "08_Dome_Stone_Ribs", "#E8D7B8", "#CFBC98", roughness=0.74,
    noise_scale=9.0, bump_strength=0.1,
)
mat_wood = make_material(
    "09_Dark_Oak", "#573522", "#332015", roughness=0.68,
    noise_scale=8.0, bump_strength=0.2,
)
mat_iron = make_material(
    "10_Wrought_Iron", "#292522", "#161311", roughness=0.48,
    metallic=0.72, noise_scale=9.0, bump_strength=0.08,
)
mat_copper = make_material(
    "11_Brewing_Copper", "#F2A96C", "#C47742", roughness=0.31,
    metallic=0.42, noise_scale=17.0, bump_strength=0.05,
    emission="#9A461D", emission_strength=0.52,
)
mat_copper_dark = make_material(
    "12_Copper_Bands", "#8D5835", "#5D3620", roughness=0.34,
    metallic=0.78, noise_scale=12.0, bump_strength=0.05,
)
mat_bronze = make_material(
    "13_Finial_Bronze", "#9B783E", "#6C5028", roughness=0.3,
    metallic=0.92, noise_scale=11.0, bump_strength=0.05,
)
mat_warm_glass = make_material(
    "14_Warm_Window_Glass", "#24150C", "#1B1009", roughness=0.18,
    metallic=0.0, noise_scale=14.0, bump_strength=0.0,
    emission="#FFB45A", emission_strength=0.40,
)
mat_interior_glow = make_material(
    "15_Brewery_Interior_Glow", "#7A3518", "#51210F", roughness=0.9,
    noise_scale=6.0, bump_strength=0.12,
    emission="#FF8836", emission_strength=0.72,
)
mat_ground = make_material(
    "16_Piazza_Stone", "#7C7163", "#62584C", roughness=0.96,
    noise_scale=1.7, bump_strength=0.2,
)
mat_plaque = make_material(
    "17_Bronze_Frieze_Plaque", "#33291C", "#211A11", roughness=0.42,
    metallic=0.52, noise_scale=9.0, bump_strength=0.05,
)
mat_gilt = make_material(
    "18_Gilded_BIRRA_Lettering", "#D7AC58", "#A77C34", roughness=0.32,
    metallic=0.68, noise_scale=10.0, bump_strength=0.03,
    emission="#FFD58A", emission_strength=0.32,
)


# ---------------------------------------------------------------------------
# Mesh helpers
# ---------------------------------------------------------------------------

def link_to_collection(obj, collection):
    for collection_old in list(obj.users_collection):
        collection_old.objects.unlink(obj)
    collection.objects.link(obj)


def new_mesh_object(
    name, verts, faces, material, collection=None, origin=(0.0, 0.0, 0.0),
    yaw=0.0, quat=None, parent=root, smooth=False, bevel=0.0,
):
    mesh = bpy.data.meshes.new(name + "_mesh")
    mesh.from_pydata(verts, [], faces)
    mesh.validate()
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    (collection or brewery).objects.link(obj)
    obj.location = origin
    if quat is not None:
        obj.rotation_mode = "QUATERNION"
        obj.rotation_quaternion = quat
    else:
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


def add_bevel(obj, width, segments=2, angle=40.0):
    modifier = obj.modifiers.new("Soft_Edges", "BEVEL")
    modifier.width = width
    modifier.segments = segments
    modifier.limit_method = "ANGLE"
    modifier.angle_limit = math.radians(angle)
    modifier.harden_normals = True
    return modifier


def add_box(
    name, center, dims, material, origin=(0.0, 0.0, 0.0), yaw=0.0,
    collection=None, parent=root, bevel=0.0,
):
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
    return new_mesh_object(
        name, verts, faces, material, collection=collection, origin=origin,
        yaw=yaw, parent=parent, bevel=bevel,
    )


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
    modifier = target.modifiers.new("Architectural_Cut", "BOOLEAN")
    modifier.operation = "DIFFERENCE"
    modifier.object = cutter
    apply_modifier(target, modifier)
    bpy.data.objects.remove(cutter, do_unlink=True)


def add_cylinder(
    name, radius, depth, center, material, segments=32, smooth=True,
    bevel=0.0, collection=None, parent=root,
):
    verts = []
    for z in (-depth * 0.5, depth * 0.5):
        for i in range(segments):
            angle = 2.0 * math.pi * i / segments
            verts.append((radius * math.cos(angle), radius * math.sin(angle), z))
    faces = []
    for i in range(segments):
        j = (i + 1) % segments
        faces.append((i, j, segments + j, segments + i))
    faces.append(tuple(reversed(range(segments))))
    faces.append(tuple(range(segments, segments * 2)))
    obj = new_mesh_object(
        name, verts, faces, material, collection=collection, origin=center,
        parent=parent, smooth=False, bevel=bevel,
    )
    if smooth:
        for index, polygon in enumerate(obj.data.polygons):
            polygon.use_smooth = index < segments
    recalc_normals(obj)
    return obj


def add_cylinder_between(
    name, point_a, point_b, radius, material, segments=8, smooth=False,
    collection=None, parent=root,
):
    point_a = Vector(point_a)
    point_b = Vector(point_b)
    delta = point_b - point_a
    depth = delta.length
    if depth <= 1e-6:
        return None
    quat = Vector((0.0, 0.0, 1.0)).rotation_difference(delta.normalized())
    center = (point_a + point_b) * 0.5
    return _add_cylinder_quat(
        name, radius, depth, center, quat, material, segments, smooth, collection, parent
    )


def _add_cylinder_quat(name, radius, depth, center, quat, material, segments, smooth, collection, parent):
    # Will be filled right below by assigning _cylinder_mesh.
    verts = []
    for z in (-depth * 0.5, depth * 0.5):
        for i in range(segments):
            angle = 2.0 * math.pi * i / segments
            verts.append((radius * math.cos(angle), radius * math.sin(angle), z))
    faces = []
    for i in range(segments):
        j = (i + 1) % segments
        faces.append((i, j, segments + j, segments + i))
    faces.append(tuple(reversed(range(segments))))
    faces.append(tuple(range(segments, segments * 2)))
    obj = new_mesh_object(
        name, verts, faces, material, collection=collection, origin=center,
        quat=quat, parent=parent, smooth=False,
    )
    if smooth:
        for index, polygon in enumerate(obj.data.polygons):
            polygon.use_smooth = index < segments
    recalc_normals(obj)
    return obj


def add_torus(
    name, major_radius, minor_radius, center, material, collection=None, parent=root,
    major_segments=48, minor_segments=10,
):
    bpy.ops.mesh.primitive_torus_add(
        major_radius=major_radius, minor_radius=minor_radius,
        major_segments=major_segments, minor_segments=minor_segments, location=center,
    )
    obj = bpy.context.active_object
    obj.name = name
    link_to_collection(obj, collection or brewery)
    obj.data.materials.append(material)
    for polygon in obj.data.polygons:
        polygon.use_smooth = True
    obj.parent = parent
    return obj


def add_sphere(name, radius, center, material, segments=32, rings=16, scale=None, collection=None, parent=root):
    bpy.ops.mesh.primitive_uv_sphere_add(
        segments=segments, ring_count=rings, radius=radius, location=center,
    )
    obj = bpy.context.active_object
    obj.name = name
    link_to_collection(obj, collection or brewery)
    obj.data.materials.append(material)
    for polygon in obj.data.polygons:
        polygon.use_smooth = True
    if scale is not None:
        obj.scale = scale
    obj.parent = parent
    return obj


def add_text(
    name, body, size, center, rotation, material, extrude=0.004,
    collection=None, parent=root, font=None,
):
    curve = bpy.data.curves.new(name + "_font", "FONT")
    curve.body = body
    curve.align_x = "CENTER"
    curve.align_y = "CENTER"
    curve.size = size
    curve.space_character = 1.14
    curve.extrude = extrude
    curve.bevel_depth = 0.0015
    curve.bevel_resolution = 1
    curve.resolution_u = 4
    if font is not None:
        curve.font = font
    obj = bpy.data.objects.new(name, curve)
    (collection or brewery).objects.link(obj)
    obj.location = center
    obj.rotation_euler = rotation
    curve.materials.append(material)
    if parent is not None:
        obj.parent = parent
    return obj


# ---------------------------------------------------------------------------
# Architectural profiles, arched openings and frames
# ---------------------------------------------------------------------------

def arch_profile(radius, spring_z, bottom_z, arc_segments=16):
    points = [(-radius, bottom_z), (radius, bottom_z), (radius, spring_z)]
    for index in range(1, arc_segments + 1):
        angle = math.pi * index / arc_segments
        points.append((radius * math.cos(angle), spring_z + radius * math.sin(angle)))
    return points


def add_arch_prism(name, radius, spring_z, bottom_z, y_front, y_back, face, yaw, material=None, arc_segments=16):
    points = arch_profile(radius, spring_z, bottom_z, arc_segments)
    count = len(points)
    verts = [(x, y_front, z) for x, z in points] + [(x, y_back, z) for x, z in points]
    faces = [tuple(reversed(range(count))), tuple(range(count, count * 2))]
    for index in range(count):
        nxt = (index + 1) % count
        faces.append((index, nxt, count + nxt, count + index))
    obj = new_mesh_object(
        name, verts, faces, material, origin=face, yaw=yaw, parent=root,
    )
    recalc_normals(obj)
    return obj


def add_arch_glass(name, radius, spring_z, bottom_z, local_y, face, yaw, arc_segments=16):
    points = arch_profile(radius, spring_z, bottom_z, arc_segments)
    verts = [(x, local_y, z) for x, z in points]
    obj = new_mesh_object(name, verts, [tuple(range(len(verts)))], mat_warm_glass, origin=face, yaw=yaw, parent=root)
    return obj


def add_arch_frame(
    name, radius, spring_z, bottom_z, thickness, y_outer, y_inner, face, yaw,
    with_sill=False, with_imposts=False, arc_segments=16,
):
    collection = brewery
    # Jambs as local boxes; the object origin remains the facade point.
    for side, sign in (("L", -1.0), ("R", 1.0)):
        center_x = sign * (radius + thickness * 0.5)
        add_box(
            "%s_Jamb_%s" % (name, side),
            (center_x, (y_outer + y_inner) * 0.5, (bottom_z + spring_z) * 0.5),
            (thickness, abs(y_inner - y_outer), spring_z - bottom_z),
            mat_carved_stone, origin=face, yaw=yaw, bevel=0.008,
        )
    # Semicircular archivolt: a half annulus with visible front, back and edges.
    inner = radius
    outer = radius + thickness
    rows = 2
    verts = []
    for y in (y_outer, y_inner):
        for index in range(arc_segments + 1):
            angle = math.pi * index / arc_segments
            for r in (inner, outer):
                verts.append((r * math.cos(angle), y, spring_z + r * math.sin(angle)))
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
    archivolt = new_mesh_object(
        name + "_Archivolt", verts, faces,
        mat_carved_stone, origin=face, yaw=yaw, parent=root,
    )
    recalc_normals(archivolt)
    # Carved keystone.
    add_box(
        name + "_Keystone",
        (0.0, (y_outer + y_inner) * 0.5 - 0.012, spring_z + radius + thickness * 0.72),
        (max(0.075, thickness * 1.55), abs(y_inner - y_outer) + 0.028, thickness * 1.2),
        mat_carved_stone, origin=face, yaw=yaw, bevel=0.009,
    )
    if with_imposts:
        for side, sign in (("L", -1.0), ("R", 1.0)):
            add_box(
                "%s_Impost_%s" % (name, side),
                (sign * (radius + thickness * 0.55), (y_outer + y_inner) * 0.5 - 0.008, spring_z - 0.012),
                (thickness * 1.4, abs(y_inner - y_outer) + 0.025, 0.052),
                mat_carved_stone, origin=face, yaw=yaw, bevel=0.008,
            )
    if with_sill:
        add_box(
            name + "_Sill",
            (0.0, (y_outer + y_inner) * 0.5 - 0.015, bottom_z - 0.025),
            (radius * 2.0 + thickness * 2.0 + 0.09, abs(y_inner - y_outer) + 0.055, 0.05),
            mat_carved_stone, origin=face, yaw=yaw, bevel=0.012,
        )


def regular_prism(name, sides, radius, z_bottom, z_top, phase, material, bevel=0.0):
    verts = []
    for z in (z_bottom, z_top):
        for index in range(sides):
            angle = phase + 2.0 * math.pi * index / sides
            verts.append((radius * math.cos(angle), radius * math.sin(angle), z))
    faces = [tuple(reversed(range(sides))), tuple(range(sides, sides * 2))]
    for index in range(sides):
        nxt = (index + 1) % sides
        faces.append((index, nxt, sides + nxt, sides + index))
    obj = new_mesh_object(name, verts, faces, material, parent=root, bevel=bevel)
    recalc_normals(obj)
    return obj


def radial_pyramid(name, sides, radius_bottom, radius_top, z_bottom, z_top, phase, material):
    verts = []
    for index in range(sides):
        angle = phase + 2.0 * math.pi * index / sides
        verts.append((radius_bottom * math.cos(angle), radius_bottom * math.sin(angle), z_bottom))
    for index in range(sides):
        angle = phase + 2.0 * math.pi * index / sides
        verts.append((radius_top * math.cos(angle), radius_top * math.sin(angle), z_top))
    faces = [tuple(reversed(range(sides))), tuple(range(sides, sides * 2))]
    for index in range(sides):
        nxt = (index + 1) % sides
        faces.append((index, nxt, sides + nxt, sides + index))
    obj = new_mesh_object(name, verts, faces, material, parent=root)
    recalc_normals(obj)
    return obj


# ---------------------------------------------------------------------------
# Dimensions shared by all parts
# ---------------------------------------------------------------------------

BASE_HALF = 2.0
PLINTH_LOWER_H = 0.12
PLINTH_UPPER_H = 0.12
PLINTH_TOP = PLINTH_LOWER_H + PLINTH_UPPER_H
BODY_HALF = 1.775
WALL_T = 0.22
INNER_HALF = BODY_HALF - WALL_T
GROUND_BOTTOM = PLINTH_TOP
GROUND_TOP = 1.28
UPPER_BOTTOM = 1.36
UPPER_TOP = 2.16
ROOF_EAVE_Z = 2.36
ROOF_TOP_Z = 2.57
ROOF_EAVE_HALF = 1.98
ROOF_TOP_HALF = 1.18


# ---------------------------------------------------------------------------
# Base and piazza
# ---------------------------------------------------------------------------

add_box(
    "Plinth_Lower_4x4", (0.0, 0.0, PLINTH_LOWER_H * 0.5),
    (4.0, 4.0, PLINTH_LOWER_H), mat_travertine, bevel=0.03,
)
add_box(
    "Plinth_Upper_Step", (0.0, 0.0, PLINTH_LOWER_H + PLINTH_UPPER_H * 0.5),
    (3.84, 3.84, PLINTH_UPPER_H), mat_carved_stone, bevel=0.025,
)
add_box(
    "Base_Shadow_Reveal", (0.0, 0.0, 0.145),
    (3.70, 3.70, 0.035), mat_stone_rustic, bevel=0.008,
)

bpy.ops.mesh.primitive_plane_add(size=16.0, location=(0.0, 0.0, -0.008))
ground = bpy.context.active_object
ground.name = "Piazza_Ground"
link_to_collection(ground, environment)
ground.data.materials.append(mat_ground)
ground.parent = env_root


# ---------------------------------------------------------------------------
# Ground-storey shell with real arched loggia openings
# ---------------------------------------------------------------------------

front_wall = add_box(
    "Ground_Wall_Front", (0.0, -(BODY_HALF - WALL_T * 0.5), (GROUND_BOTTOM + GROUND_TOP) * 0.5),
    (BODY_HALF * 2.0, WALL_T, GROUND_TOP - GROUND_BOTTOM), mat_stone_rustic, bevel=0.0,
)
back_wall = add_box(
    "Ground_Wall_Back", (0.0, BODY_HALF - WALL_T * 0.5, (GROUND_BOTTOM + GROUND_TOP) * 0.5),
    (BODY_HALF * 2.0, WALL_T, GROUND_TOP - GROUND_BOTTOM), mat_stone_rustic, bevel=0.0,
)
right_wall = add_box(
    "Ground_Wall_Right", (BODY_HALF - WALL_T * 0.5, 0.0, (GROUND_BOTTOM + GROUND_TOP) * 0.5),
    (WALL_T, INNER_HALF * 2.0, GROUND_TOP - GROUND_BOTTOM), mat_stone_rustic, bevel=0.0,
)
left_wall = add_box(
    "Ground_Wall_Left", (-(BODY_HALF - WALL_T * 0.5), 0.0, (GROUND_BOTTOM + GROUND_TOP) * 0.5),
    (WALL_T, INNER_HALF * 2.0, GROUND_TOP - GROUND_BOTTOM), mat_stone_rustic, bevel=0.0,
)

GROUND_ARCH_RADIUS = 0.30
GROUND_ARCH_SPRING = 0.86
GROUND_ARCH_BOTTOM = GROUND_BOTTOM

# Three-arched front loggia.
for index, x in enumerate((-1.06, 0.0, 1.06)):
    cutter = add_arch_prism(
        "CUT_Ground_Front_%d" % index, GROUND_ARCH_RADIUS, GROUND_ARCH_SPRING,
        GROUND_ARCH_BOTTOM, -0.06, WALL_T + 0.08, (x, -(BODY_HALF), 0.0), 0.0,
    )
    boolean_cut(front_wall, cutter)
# Two open arches on the visible right flank.
for index, y in enumerate((-0.78, 0.78)):
    cutter = add_arch_prism(
        "CUT_Ground_Right_%d" % index, 0.28, GROUND_ARCH_SPRING,
        GROUND_ARCH_BOTTOM, -0.06, WALL_T + 0.08, (BODY_HALF, y, 0.0), math.pi * 0.5,
    )
    boolean_cut(right_wall, cutter)
for wall in (front_wall, back_wall, right_wall, left_wall):
    add_bevel(wall, 0.008, segments=2, angle=35.0)

# Arched surrounds on the open loggia and blind arcades on the service sides.
for index, x in enumerate((-1.06, 0.0, 1.06)):
    add_arch_frame(
        "Ground_Front_Arch_%d" % index, GROUND_ARCH_RADIUS, GROUND_ARCH_SPRING,
        GROUND_ARCH_BOTTOM, 0.075, -0.075, 0.006, (x, -BODY_HALF, 0.0), 0.0,
        with_imposts=True,
    )
for index, y in enumerate((-0.78, 0.78)):
    add_arch_frame(
        "Ground_Right_Arch_%d" % index, 0.28, GROUND_ARCH_SPRING,
        GROUND_ARCH_BOTTOM, 0.075, -0.075, 0.006, (BODY_HALF, y, 0.0), math.pi * 0.5,
        with_imposts=True,
    )
    # Blind arches on the two non-visible sides keep the object complete.
    add_arch_frame(
        "Ground_Left_Niche_%d" % index, 0.28, GROUND_ARCH_SPRING,
        GROUND_ARCH_BOTTOM, 0.075, -0.04, 0.004, (-BODY_HALF, y, 0.0), -math.pi * 0.5,
        with_imposts=True,
    )
    add_arch_glass(
        "Ground_Left_Niche_Dark_%d" % index, 0.265, GROUND_ARCH_SPRING - 0.01,
        GROUND_ARCH_BOTTOM + 0.02, -0.025, (-BODY_HALF, y, 0.0), -math.pi * 0.5,
    )
    add_arch_frame(
        "Ground_Back_Niche_%d" % index, 0.28, GROUND_ARCH_SPRING,
        GROUND_ARCH_BOTTOM, 0.075, -0.04, 0.004, (-0.78 if index == 0 else 0.78, BODY_HALF, 0.0), math.pi,
        with_imposts=True,
    )
    add_arch_glass(
        "Ground_Back_Niche_Dark_%d" % index, 0.265, GROUND_ARCH_SPRING - 0.01,
        GROUND_ARCH_BOTTOM + 0.02, -0.025, (-0.78 if index == 0 else 0.78, BODY_HALF, 0.0), math.pi,
    )


# ---------------------------------------------------------------------------
# Upper storey (solid block; windows are cut as true recesses)
# ---------------------------------------------------------------------------

upper_body = add_box(
    "Upper_Storey_Stucco", (0.0, 0.0, (UPPER_BOTTOM + UPPER_TOP) * 0.5),
    (BODY_HALF * 2.0, BODY_HALF * 2.0, UPPER_TOP - UPPER_BOTTOM), mat_stucco, bevel=0.0,
)

UPPER_WINDOW_RADIUS = 0.21
UPPER_WINDOW_SPRING = 1.80
UPPER_WINDOW_BOTTOM = 1.48
front_windows = [(-1.06, 0.0), (0.0, 0.0), (1.06, 0.0)]
side_windows = [(-0.86, math.pi * 0.5), (0.86, math.pi * 0.5)]
back_windows = [(-1.06, math.pi), (0.0, math.pi), (1.06, math.pi)]
left_windows = [(-0.86, -math.pi * 0.5), (0.86, -math.pi * 0.5)]

for index, (x, _) in enumerate(front_windows):
    cutter = add_arch_prism(
        "CUT_Upper_Front_%d" % index, UPPER_WINDOW_RADIUS, UPPER_WINDOW_SPRING,
        UPPER_WINDOW_BOTTOM, -0.05, 0.135, (x, -BODY_HALF, 0.0), 0.0,
    )
    boolean_cut(upper_body, cutter)
for index, (y, yaw) in enumerate(side_windows):
    cutter = add_arch_prism(
        "CUT_Upper_Right_%d" % index, UPPER_WINDOW_RADIUS, UPPER_WINDOW_SPRING,
        UPPER_WINDOW_BOTTOM, -0.05, 0.135, (BODY_HALF, y, 0.0), yaw,
    )
    boolean_cut(upper_body, cutter)
for index, (x, yaw) in enumerate(back_windows):
    cutter = add_arch_prism(
        "CUT_Upper_Back_%d" % index, UPPER_WINDOW_RADIUS, UPPER_WINDOW_SPRING,
        UPPER_WINDOW_BOTTOM, -0.05, 0.135, (x, BODY_HALF, 0.0), yaw,
    )
    boolean_cut(upper_body, cutter)
for index, (y, yaw) in enumerate(left_windows):
    cutter = add_arch_prism(
        "CUT_Upper_Left_%d" % index, UPPER_WINDOW_RADIUS, UPPER_WINDOW_SPRING,
        UPPER_WINDOW_BOTTOM, -0.05, 0.135, (-BODY_HALF, y, 0.0), yaw,
    )
    boolean_cut(upper_body, cutter)
add_bevel(upper_body, 0.008, segments=2, angle=35.0)


def add_upper_window(prefix, face, yaw):
    add_arch_glass(
        prefix + "_Glass", UPPER_WINDOW_RADIUS + 0.004, UPPER_WINDOW_SPRING,
        UPPER_WINDOW_BOTTOM, 0.102, face, yaw,
    )
    # A slim wooden mullion makes the warm glass read as a real window.
    add_box(
        prefix + "_Mullion",
        (0.0, 0.085, (UPPER_WINDOW_BOTTOM + UPPER_WINDOW_SPRING + UPPER_WINDOW_RADIUS * 0.45) * 0.5),
        (0.026, 0.022, UPPER_WINDOW_SPRING + UPPER_WINDOW_RADIUS * 0.45 - UPPER_WINDOW_BOTTOM),
        mat_wood, origin=face, yaw=yaw, bevel=0.005,
    )
    add_arch_frame(
        prefix + "_Frame", UPPER_WINDOW_RADIUS, UPPER_WINDOW_SPRING,
        UPPER_WINDOW_BOTTOM, 0.055, -0.05, 0.012, face, yaw,
        with_sill=True, with_imposts=False,
    )


for index, (x, yaw) in enumerate(front_windows):
    add_upper_window("Upper_Front_Window_%d" % index, (x, -BODY_HALF, 0.0), yaw)
for index, (y, yaw) in enumerate(side_windows):
    add_upper_window("Upper_Right_Window_%d" % index, (BODY_HALF, y, 0.0), yaw)
for index, (x, yaw) in enumerate(back_windows):
    add_upper_window("Upper_Back_Window_%d" % index, (x, BODY_HALF, 0.0), yaw)
for index, (y, yaw) in enumerate(left_windows):
    add_upper_window("Upper_Left_Window_%d" % index, (-BODY_HALF, y, 0.0), yaw)

# Classical pilasters on the piano nobile, all four facades.
def add_pilaster(prefix, face, yaw, tangent_x):
    add_box(
        prefix + "_Base", (tangent_x, -0.035, 1.455),
        (0.165, 0.085, 0.065), mat_carved_stone, origin=face, yaw=yaw, bevel=0.012,
    )
    add_box(
        prefix + "_Shaft", (tangent_x, -0.025, 1.775),
        (0.105, 0.056, 0.58), mat_carved_stone, origin=face, yaw=yaw, bevel=0.008,
    )
    add_box(
        prefix + "_Capital", (tangent_x, -0.04, 2.105),
        (0.17, 0.092, 0.075), mat_carved_stone, origin=face, yaw=yaw, bevel=0.012,
    )


for index, x in enumerate((-1.58, -0.53, 0.53, 1.58)):
    add_pilaster("Pilaster_Front_%d" % index, (0.0, -BODY_HALF, 0.0), 0.0, x)
    add_pilaster("Pilaster_Back_%d" % index, (0.0, BODY_HALF, 0.0), math.pi, x)
for index, y in enumerate((-1.58, -0.53, 0.53, 1.58)):
    add_pilaster("Pilaster_Right_%d" % index, (BODY_HALF, 0.0, 0.0), math.pi * 0.5, y)
    add_pilaster("Pilaster_Left_%d" % index, (-BODY_HALF, 0.0, 0.0), -math.pi * 0.5, y)


# ---------------------------------------------------------------------------
# Cornices, string courses and entablature
# ---------------------------------------------------------------------------

add_box(
    "String_Course_Main", (0.0, 0.0, 1.305),
    (3.72, 3.72, 0.05), mat_carved_stone, bevel=0.012,
)
add_box(
    "String_Course_Fillet", (0.0, 0.0, 1.34),
    (3.64, 3.64, 0.04), mat_travertine, bevel=0.01,
)
add_box(
    "Entablature_Architrave", (0.0, 0.0, 2.195),
    (3.67, 3.67, 0.07), mat_carved_stone, bevel=0.014,
)
add_box(
    "Entablature_Frieze", (0.0, 0.0, 2.26),
    (3.61, 3.61, 0.06), mat_stucco, bevel=0.01,
)
add_box(
    "Entablature_Cornice_Lower", (0.0, 0.0, 2.315),
    (3.80, 3.80, 0.05), mat_carved_stone, bevel=0.012,
)
add_box(
    "Entablature_Cornice_Upper", (0.0, 0.0, 2.355),
    (3.93, 3.93, 0.06), mat_carved_stone, bevel=0.016,
)


# ---------------------------------------------------------------------------
# Terracotta hipped roof skirt with tile ribs and ridge caps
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
roof_faces = [
    (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7),
]
roof = new_mesh_object("Roof_Terracotta_Hip", roof_verts, roof_faces, mat_terracotta)
solidify = roof.modifiers.new("Roof_Thickness", "SOLIDIFY")
solidify.thickness = 0.035
solidify.offset = 0.0
add_bevel(roof, 0.01, segments=1, angle=35.0)

# Rows of raised terracotta tiles.  Rows run perpendicular to each eave and
# shorten automatically where they meet the four hips.
tile_bottom_half = ROOF_EAVE_HALF - 0.015
tile_top_half = ROOF_TOP_HALF - 0.015
tile_offsets = []
x = -tile_bottom_half + 0.055
while x <= tile_bottom_half - 0.04:
    tile_offsets.append(x)
    x += 0.145

for slope_index, yaw in enumerate((0.0, math.pi * 0.5, math.pi, math.pi * 1.5)):
    rotation = Matrix.Rotation(yaw, 3, "Z")
    # front-slope up normal in local coordinates
    slope_dy = tile_bottom_half - tile_top_half
    slope_dz = ROOF_TOP_Z - ROOF_EAVE_Z
    normal_local = Vector((0.0, -slope_dz, slope_dy)).normalized()
    for row_index, x0 in enumerate(tile_offsets):
        absx = abs(x0)
        if absx <= tile_top_half:
            t = 1.0
        else:
            t = (tile_bottom_half - absx) / max(slope_dy, 1e-6)
        if t <= 0.02:
            continue
        y0 = -tile_bottom_half
        y1 = -tile_bottom_half + slope_dy * t
        z0 = ROOF_EAVE_Z
        z1 = ROOF_EAVE_Z + slope_dz * t
        a = Vector((x0, y0, z0)) + normal_local * 0.018
        b = Vector((x0, y1, z1)) + normal_local * 0.018
        a = rotation @ a
        b = rotation @ b
        add_cylinder_between(
            "Roof_Tile_Rib_%d_%02d" % (slope_index, row_index), a, b, 0.022,
            mat_terracotta_ridge, segments=8, smooth=False,
        )
    # Hip roll at each corner.
    for sign_x, sign_y in ((-1.0, -1.0), (1.0, -1.0), (1.0, 1.0), (-1.0, 1.0)):
        if slope_index != 0:
            continue
        a = Vector((sign_x * (tile_bottom_half - 0.045), sign_y * (tile_bottom_half - 0.045), ROOF_EAVE_Z + 0.02))
        b = Vector((sign_x * (tile_top_half - 0.045), sign_y * (tile_top_half - 0.045), ROOF_TOP_Z + 0.02))
        add_cylinder_between(
            "Roof_Hip_Roll_%d" % (0 if sign_x < 0 and sign_y < 0 else 1 if sign_x > 0 and sign_y < 0 else 2 if sign_x > 0 else 3),
            a, b, 0.034, mat_terracotta_ridge, segments=10, smooth=True,
        )


# ---------------------------------------------------------------------------
# Octagonal drum, Florentine octagonal dome with stone ribs, lantern
# ---------------------------------------------------------------------------

OCT_PHASE = math.pi / 8.0
DRUM_RADIUS = 1.08
DRUM_BOTTOM = 2.58
DRUM_TOP = 2.80
DOME_BOTTOM = 2.845
DOME_HEIGHT = 0.535
DOME_RADIUS = 1.04
DOME_TOP_RADIUS = 0.20
LANTERN_BOTTOM = 3.36
LANTERN_TOP = 3.52

regular_prism("Drum_Octagonal", 8, DRUM_RADIUS, DRUM_BOTTOM, DRUM_TOP, OCT_PHASE, mat_stucco)
regular_prism("Drum_Base_Cornice", 8, 1.17, 2.54, 2.595, OCT_PHASE, mat_carved_stone, bevel=0.012)
regular_prism("Drum_Top_Cornice", 8, 1.15, 2.775, 2.845, OCT_PHASE, mat_carved_stone, bevel=0.012)
add_torus("Dome_Base_Ring", 1.115, 0.045, (0.0, 0.0, DOME_BOTTOM - 0.005), mat_dome_rib)

# Small arched lights around the drum, one per face.
drum_apothem = DRUM_RADIUS * math.cos(math.pi / 8.0)
for index in range(8):
    angle = index * math.pi / 4.0
    normal = Vector((math.cos(angle), math.sin(angle), 0.0))
    face = (normal.x * drum_apothem, normal.y * drum_apothem, 0.0)
    yaw = angle + math.pi * 0.5
    add_arch_glass(
        "Drum_Window_Glass_%d" % index, 0.065, 2.685, 2.625, -0.012, face, yaw,
    )
    add_arch_frame(
        "Drum_Window_Frame_%d" % index, 0.064, 2.685, 2.625, 0.02, -0.038, 0.004, face, yaw,
    )
    add_box(
        "Drum_Window_Sill_%d" % index, (0.0, -0.025, 2.61),
        (0.25, 0.07, 0.025), mat_carved_stone, origin=face, yaw=yaw, bevel=0.005,
    )

# Octagonal dome surface.
dome_rings = 14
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
        dome_faces.append((
            ring * 8 + side, ring * 8 + nxt,
            (ring + 1) * 8 + nxt, (ring + 1) * 8 + side,
        ))
dome = new_mesh_object("Dome_Octagonal_Terracotta", dome_verts, dome_faces, mat_terracotta_dome, smooth=True)
add_torus("Dome_Top_Collar", 0.225, 0.032, (0.0, 0.0, LANTERN_BOTTOM), mat_dome_rib)

# Eight stone ribs following the octagon meridians.
for side in range(8):
    angle = OCT_PHASE + side * math.pi / 4.0
    for ring in range(dome_rings):
        t0 = t_max * ring / dome_rings
        t1 = t_max * (ring + 1) / dome_rings
        radius0 = DOME_RADIUS * math.cos(t0) + 0.012
        radius1 = DOME_RADIUS * math.cos(t1) + 0.012
        z0 = DOME_BOTTOM + DOME_HEIGHT * math.sin(t0) + 0.006
        z1 = DOME_BOTTOM + DOME_HEIGHT * math.sin(t1) + 0.006
        a = (radius0 * math.cos(angle), radius0 * math.sin(angle), z0)
        b = (radius1 * math.cos(angle), radius1 * math.sin(angle), z1)
        add_cylinder_between(
            "Dome_Stone_Rib_%d_%02d" % (side, ring), a, b, 0.026,
            mat_dome_rib, segments=8, smooth=True,
        )


regular_prism("Lantern_Octagonal", 8, 0.205, LANTERN_BOTTOM, LANTERN_TOP, OCT_PHASE, mat_stucco)
regular_prism("Lantern_Base_Ring", 8, 0.245, 3.34, 3.375, OCT_PHASE, mat_carved_stone, bevel=0.009)
regular_prism("Lantern_Top_Ring", 8, 0.245, 3.495, 3.53, OCT_PHASE, mat_carved_stone, bevel=0.009)
radial_pyramid("Lantern_Terracotta_Cap", 8, 0.27, 0.035, 3.52, 3.64, OCT_PHASE, mat_terracotta)
add_sphere("Bronze_Finial_Ball", 0.043, (0.0, 0.0, 3.665), mat_bronze, segments=24, rings=12)
add_cylinder("Bronze_Finial_Spike", 0.011, 0.16, (0.0, 0.0, 3.745), mat_bronze, segments=12, smooth=True)

lantern_apothem = 0.205 * math.cos(math.pi / 8.0)
for index in range(8):
    angle = index * math.pi / 4.0
    normal = Vector((math.cos(angle), math.sin(angle), 0.0))
    face = (normal.x * lantern_apothem, normal.y * lantern_apothem, 0.0)
    yaw = angle + math.pi * 0.5
    add_arch_glass(
        "Lantern_Glass_%d" % index, 0.036, 3.425, 3.385, -0.008, face, yaw, arc_segments=8,
    )
    add_arch_frame(
        "Lantern_Frame_%d" % index, 0.035, 3.425, 3.385, 0.012, -0.025, 0.003, face, yaw,
        arc_segments=8,
    )


# ---------------------------------------------------------------------------
# Brewery interior: warm glow, copper brewhouse kettles and oak casks
# ---------------------------------------------------------------------------

add_box(
    "Interior_Warm_Backwall", (0.0, 1.532, 0.77),
    (3.0, 0.018, 0.96), mat_interior_glow, bevel=0.0,
)
add_box(
    "Interior_Warm_Leftwall", (-1.532, 0.0, 0.77),
    (0.018, 2.90, 0.96), mat_interior_glow, bevel=0.0,
)


def add_kettle(prefix, center_x, center_y):
    add_cylinder(
        prefix + "_Stone_Base", 0.30, 0.18, (center_x, center_y, GROUND_BOTTOM + 0.09),
        mat_stone_rustic, segments=40, smooth=True, bevel=0.012,
    )
    add_cylinder(
        prefix + "_Copper_Body", 0.25, 0.48, (center_x, center_y, 0.66),
        mat_copper, segments=48, smooth=True, bevel=0.018,
    )
    add_sphere(
        prefix + "_Copper_Lid", 0.25, (center_x, center_y, 0.90),
        mat_copper, segments=48, rings=20, scale=(1.0, 1.0, 0.42),
    )
    add_torus(
        prefix + "_Base_Band", 0.252, 0.017, (center_x, center_y, 0.475), mat_copper_dark,
    )
    add_torus(
        prefix + "_Middle_Band", 0.252, 0.014, (center_x, center_y, 0.79), mat_copper_dark,
    )
    add_cylinder(
        prefix + "_Vapour_Pipe", 0.052, 0.18, (center_x, center_y, 1.055),
        mat_copper_dark, segments=24, smooth=True, bevel=0.008,
    )
    add_torus(
        prefix + "_Pipe_Collar", 0.062, 0.013, (center_x, center_y, 1.143), mat_bronze,
    )


def add_barrel(prefix, center_x, center_y, radius=0.215, height=0.56):
    add_cylinder(
        prefix + "_Oak_Body", radius, height, (center_x, center_y, GROUND_BOTTOM + height * 0.5),
        mat_wood, segments=32, smooth=True, bevel=0.055,
    )
    for index, z in enumerate((GROUND_BOTTOM + 0.045, GROUND_BOTTOM + height - 0.045)):
        add_torus(
            "%s_Iron_Hoop_%d" % (prefix, index), radius + 0.004, 0.014,
            (center_x, center_y, z), mat_iron, major_segments=32, minor_segments=8,
        )
    # Two thin oak heads sit under the hoops.
    add_cylinder(
        prefix + "_Top_Head", radius * 0.86, 0.018, (center_x, center_y, GROUND_BOTTOM + height + 0.002),
        mat_wood, segments=32, smooth=True, bevel=0.004,
    )


# Kettles sit on sight lines through the three visible open arches: two near
# the front loggia and one behind the right flank.  Oak casks fill the
# remaining shaded floor area.
add_kettle("Kettle_1", -0.68, -1.24)
add_kettle("Kettle_2", 0.30, -1.20)
add_kettle("Kettle_3", 1.20, -0.15)
add_barrel("Cask_Left_Front", -1.28, -1.25, radius=0.175, height=0.46)
add_barrel("Cask_Left_Middle", -1.28, -0.50, radius=0.175, height=0.46)
add_barrel("Cask_Back_Right", 0.55, 1.03, radius=0.20, height=0.52)


# A period-appropriate wrought-iron bracket carries a painted oak tavern sign
# with gilded serif lettering.  Everything stays inside the 4 x 4 footprint.
serif_font = bpy.data.fonts.load(
    os.path.join(WORKSPACE, "assets", "fonts", "CormorantGaramond-Bold.ttf"), check_existing=True
)
add_cylinder_between(
    "Tavern_Sign_Iron_Arm", (1.55, -BODY_HALF, 2.085), (1.55, -1.952, 2.085),
    0.017, mat_iron, segments=12, smooth=True,
)
add_cylinder_between(
    "Tavern_Sign_Iron_Brace", (1.55, -BODY_HALF, 1.975), (1.55, -1.925, 2.065),
    0.012, mat_iron, segments=10, smooth=True,
)
add_cylinder_between(
    "Tavern_Sign_Wall_Rosette", (1.55, -BODY_HALF + 0.004, 2.085),
    (1.55, -BODY_HALF - 0.03, 2.085), 0.038, mat_iron, segments=24, smooth=True,
)
for suffix, x_pos in (("L", 1.385), ("R", 1.715)):
    add_cylinder_between(
        "Tavern_Sign_Hanger_" + suffix, (x_pos, -1.91, 2.075), (x_pos, -1.91, 1.892),
        0.008, mat_iron, segments=8, smooth=True,
    )
add_box(
    "Tavern_Sign_Oak_Board", (1.55, -1.905, 1.775),
    (0.405, 0.035, 0.235), mat_wood, bevel=0.022,
)
add_box(
    "Tavern_Sign_Border_Top", (1.55, -1.926, 1.886),
    (0.415, 0.012, 0.020), mat_bronze, bevel=0.004,
)
add_box(
    "Tavern_Sign_Border_Bottom", (1.55, -1.926, 1.664),
    (0.415, 0.012, 0.020), mat_bronze, bevel=0.004,
)
add_text(
    "Tavern_Sign_Inscription", "BIRRA",
    size=0.100, center=(1.55, -1.929, 1.774),
    rotation=(math.pi * 0.5, 0.0, 0.0), material=mat_gilt, extrude=0.006,
    font=serif_font,
)


# ---------------------------------------------------------------------------
# Render setup: camera and light objects/data stay untouched.
# ---------------------------------------------------------------------------

scene.render.resolution_x = 1600
scene.render.resolution_y = 1600
scene.render.resolution_percentage = 100
scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
scene.cycles.samples = 96
scene.cycles.use_denoising = True
scene.render.image_settings.file_format = "PNG"
scene.render.image_settings.color_mode = "RGB"
scene.render.image_settings.color_depth = "8"
scene.render.image_settings.compression = 35
scene.render.film_transparent = False
scene.render.filepath = RENDER_PATH
scene.render.use_file_extension = True

for selected in list(bpy.context.selected_objects):
    selected.select_set(False)
bpy.context.view_layer.objects.active = upper_body

# Verify the protected camera/light before saving.
CAMERA_AFTER = camera_signature()
LIGHTS_AFTER = light_signature()
if CAMERA_BEFORE != CAMERA_AFTER:
    raise RuntimeError("Камера изменилась: %s -> %s" % (CAMERA_BEFORE, CAMERA_AFTER))
if LIGHTS_BEFORE != LIGHTS_AFTER:
    raise RuntimeError("Свет изменился: %s -> %s" % (LIGHTS_BEFORE, LIGHTS_AFTER))

root["camera_signature"] = str(CAMERA_AFTER)
root["light_signature"] = str(LIGHTS_AFTER)

try:
    bpy.ops.file.pack_all()
except Exception as exc:
    print("PACK_WARNING", repr(exc))

bpy.context.view_layer.update()
bounds_min = Vector((1e9, 1e9, 1e9))
bounds_max = Vector((-1e9, -1e9, -1e9))
for obj in brewery.all_objects:
    if obj.type not in {"MESH", "CURVE"}:
        continue
    for corner in obj.bound_box:
        point = obj.matrix_world @ Vector(corner)
        bounds_min.x = min(bounds_min.x, point.x)
        bounds_min.y = min(bounds_min.y, point.y)
        bounds_min.z = min(bounds_min.z, point.z)
        bounds_max.x = max(bounds_max.x, point.x)
        bounds_max.y = max(bounds_max.y, point.y)
        bounds_max.z = max(bounds_max.z, point.z)
root["measured_bounds_min"] = tuple(round(v, 4) for v in bounds_min)
root["measured_bounds_max"] = tuple(round(v, 4) for v in bounds_max)
bpy.ops.wm.save_as_mainfile(filepath=BLEND_PATH, check_existing=False)

print("BUILD_OK")
print("CAMERA_UNCHANGED", CAMERA_BEFORE == CAMERA_AFTER, CAMERA_AFTER)
print("LIGHT_UNCHANGED", LIGHTS_BEFORE == LIGHTS_AFTER, LIGHTS_AFTER)
print("BUILDING_BOUNDS", tuple(round(v, 4) for v in bounds_min), tuple(round(v, 4) for v in bounds_max))
print("BREWERY_OBJECTS", len(brewery.all_objects))
print("RESOLUTION", scene.render.resolution_x, scene.render.resolution_y)
print("SAVED", BLEND_PATH)
