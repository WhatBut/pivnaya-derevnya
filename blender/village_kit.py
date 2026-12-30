"""Shared modelling helpers for the 3D village art set.

All models share the camera, lights and scale of ``sprite_template.blend``.
Geometry is built directly with bmesh/primitives so the whole set can be
rebuilt from source scripts.  The palette is deliberately warm and slightly
muted, matching the existing Florentine brewery render.
"""

from __future__ import annotations

import math
from types import SimpleNamespace

import bmesh
import bpy
from mathutils import Vector


ROOT = None
COLLECTION = None
M = SimpleNamespace()


def srgb_channel(value: float) -> float:
    value /= 255.0
    return value / 12.92 if value <= 0.04045 else ((value + 0.055) / 1.055) ** 2.4


def color_from_hex(value: str):
    value = value.lstrip("#")
    return (
        srgb_channel(int(value[0:2], 16)),
        srgb_channel(int(value[2:4], 16)),
        srgb_channel(int(value[4:6], 16)),
        1.0,
    )


def make_material(
    name, color_a, color_b=None, roughness=0.82, metallic=0.0, noise_scale=5.0,
    noise_detail=3.0, bump_strength=0.0, emission=None, emission_strength=0.0,
):
    material = bpy.data.materials.get(name)
    if material is not None:
        return material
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
        bump.inputs["Distance"].default_value = 0.035
        links.new(noise.outputs["Fac"], bump.inputs["Height"])
        links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    if emission is not None:
        bsdf.inputs["Emission Color"].default_value = color_from_hex(emission)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    return material


def _mat(name, *args, **kwargs):
    return make_material("V3D_" + name, *args, **kwargs)


def init_palette():
    """Create the shared material set once."""
    M.stone_cream = _mat("Stone_Cream", "#E6D2AE", "#CDB58D", roughness=0.86, noise_scale=5.0, bump_strength=0.12)
    M.stone_light = _mat("Stone_Light", "#F1E2C5", "#DCC6A1", roughness=0.8, noise_scale=4.5, bump_strength=0.1)
    M.stone_warm = _mat("Stone_Warm", "#C9AA7E", "#AE8C63", roughness=0.9, noise_scale=5.5, bump_strength=0.16)
    M.stone_mortar = _mat("Stone_Mortar", "#9B7F5D", "#816749", roughness=0.95, noise_scale=8.0)
    M.marble = _mat("Marble", "#F4E8D3", "#DFCDB0", roughness=0.58, noise_scale=5.0, bump_strength=0.04)
    M.marble_shade = _mat("Marble_Shade", "#D9C7A8", "#C0AA87", roughness=0.65, noise_scale=5.0, bump_strength=0.05)
    M.plaster_honey = _mat("Plaster_Honey", "#E8BD7A", "#D4A05A", roughness=0.88, noise_scale=4.0, bump_strength=0.08)
    M.plaster_cream = _mat("Plaster_Cream", "#F0DCB2", "#D9BF8C", roughness=0.87, noise_scale=4.0, bump_strength=0.07)
    M.plaster_peach = _mat("Plaster_Peach", "#E6A675", "#CF8A5C", roughness=0.88, noise_scale=4.0, bump_strength=0.08)
    M.roof = _mat("Roof_Terracotta", "#C9623F", "#A94A30", roughness=0.82, noise_scale=16.0, bump_strength=0.18)
    M.roof_rib = _mat("Roof_Rib", "#E08258", "#CC6B46", roughness=0.78, noise_scale=18.0, bump_strength=0.1)
    M.roof_rib_alt = _mat("Roof_Rib_Alt", "#D57750", "#BE5E3D", roughness=0.8, noise_scale=18.0, bump_strength=0.1)
    M.roof_dark = _mat("Roof_Dark", "#96432D", "#7B3524", roughness=0.82, noise_scale=12.0)
    M.wood = _mat("Oak", "#8A5936", "#5F3A22", roughness=0.72, noise_scale=8.0, bump_strength=0.14)
    M.wood_dark = _mat("Dark_Oak", "#52321F", "#382011", roughness=0.72, noise_scale=8.0, bump_strength=0.14)
    M.wood_light = _mat("Light_Oak", "#B17C4F", "#8C5C36", roughness=0.7, noise_scale=8.0, bump_strength=0.1)
    M.copper = _mat("Copper", "#C87942", "#9B522B", roughness=0.32, metallic=0.6, noise_scale=14.0, bump_strength=0.04)
    M.copper_light = _mat("Copper_Light", "#E2A069", "#BD7640", roughness=0.28, metallic=0.65, noise_scale=14.0, bump_strength=0.04)
    M.gold = _mat("Gold", "#E3B456", "#B48530", roughness=0.3, metallic=0.75, noise_scale=10.0, bump_strength=0.03)
    M.gold_dark = _mat("Gold_Dark", "#B5883A", "#876128", roughness=0.36, metallic=0.7, noise_scale=10.0)
    M.bronze_dark = _mat("Bronze_Dark", "#6B482B", "#49301D", roughness=0.4, metallic=0.62, noise_scale=10.0)
    M.iron = _mat("Iron", "#3B3733", "#23201D", roughness=0.5, metallic=0.45, noise_scale=9.0)
    M.rope = _mat("Rope", "#B48C5B", "#8C6B43", roughness=0.9, noise_scale=20.0)
    M.glass_amber = _mat("Glass_Amber", "#F2A64B", "#D9822B", roughness=0.22, noise_scale=8.0, emission="#FFB24A", emission_strength=2.2)
    M.glass_blue = _mat("Glass_Blue", "#63C9FF", "#2A89D2", roughness=0.2, noise_scale=8.0, emission="#4DB7FF", emission_strength=1.7)
    M.water_honey = _mat("Water_Honey", "#E8A525", "#C78316", roughness=0.14, noise_scale=18.0, bump_strength=0.12, emission="#FFB733", emission_strength=0.12)
    M.water_blue = _mat("Water_Blue", "#2D94D6", "#1B6CA6", roughness=0.14, noise_scale=18.0, bump_strength=0.12, emission="#38A8FF", emission_strength=0.18)
    M.foam = _mat("Foam", "#FFF6DE", "#EAD6AB", roughness=0.45, noise_scale=9.0, bump_strength=0.04)
    M.foam_blue = _mat("Foam_Blue", "#D7F4FF", "#9FDCF5", roughness=0.4, noise_scale=9.0, bump_strength=0.04)
    M.blue_cloth = _mat("Blue_Cloth", "#2F5E9C", "#1F416E", roughness=0.86, noise_scale=22.0, bump_strength=0.06)
    M.blue_glaze = _mat("Blue_Glaze", "#2F75B5", "#21578A", roughness=0.25, noise_scale=8.0)
    M.blue_light = _mat("Blue_Light", "#7AB9E8", "#508EBB", roughness=0.4, noise_scale=8.0)
    M.green = _mat("Leaf_Green", "#527A43", "#355D31", roughness=0.76, noise_scale=11.0, bump_strength=0.07)
    M.green_light = _mat("Leaf_Light", "#7FA45B", "#5D8442", roughness=0.76, noise_scale=11.0)
    M.flower_red = _mat("Flower_Red", "#D95748", "#AD3D34", roughness=0.65, noise_scale=10.0)
    M.flower_pink = _mat("Flower_Pink", "#F1A28E", "#D67F6C", roughness=0.65, noise_scale=10.0)
    M.flower_yellow = _mat("Flower_Yellow", "#F1D16D", "#D2AA47", roughness=0.65, noise_scale=10.0)
    M.skin = _mat("Skin", "#D89B6D", "#B97C50", roughness=0.6, noise_scale=8.0)
    M.hair = _mat("Hair", "#4B2C1A", "#2D190D", roughness=0.65, noise_scale=9.0)
    M.cloth_dark = _mat("Cloth_Dark", "#3E4A5C", "#2A3242", roughness=0.8, noise_scale=18.0)
    M.steel = _mat("Steel", "#A7B4BF", "#74838F", roughness=0.38, metallic=0.58, noise_scale=8.0)
    M.honey_glaze = _mat("Honey_Glaze", "#D9A443", "#B47D26", roughness=0.3, metallic=0.25, noise_scale=8.0)
    M.sack = _mat("Sack_Cloth", "#D8C298", "#BEA579", roughness=0.94, noise_scale=20.0, bump_strength=0.06)


def set_target(collection, root, palette=True):
    global COLLECTION, ROOT
    COLLECTION = collection
    ROOT = root
    if palette and not hasattr(M, "stone_cream"):
        init_palette()


def add_bevel(obj, width, segments=2, angle=38.0):
    if width <= 0.0:
        return None
    modifier = obj.modifiers.new("Soft_Edges", "BEVEL")
    modifier.width = width
    modifier.segments = segments
    modifier.limit_method = "ANGLE"
    modifier.angle_limit = math.radians(angle)
    modifier.harden_normals = True
    return modifier


def _register(obj, name, material=None, bevel=0.0, smooth=False, parent=True):
    obj.name = name
    if material is not None:
        if not obj.data.materials:
            obj.data.materials.append(material)
        else:
            obj.data.materials[0] = material
    if smooth:
        for polygon in obj.data.polygons:
            polygon.use_smooth = True
    if bevel > 0.0:
        add_bevel(obj, bevel)
    if parent and ROOT is not None:
        obj.parent = ROOT
    return obj


def _recalc(mesh):
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()


def mesh_object(name, verts, faces, material, location=(0, 0, 0), rotation=(0, 0, 0), quat=None, bevel=0.0, smooth=False):
    mesh = bpy.data.meshes.new(name + "_mesh")
    mesh.from_pydata(verts, [], faces)
    _recalc(mesh)
    mesh.materials.append(material)
    obj = bpy.data.objects.new(name, mesh)
    COLLECTION.objects.link(obj)
    obj.location = Vector(location)
    if quat is not None:
        obj.rotation_mode = "QUATERNION"
        obj.rotation_quaternion = quat
    else:
        obj.rotation_euler = rotation
    _register(obj, name, None, bevel, smooth)
    return obj


def box(name, center, size, material, bevel=0.025, rotation=(0, 0, 0), quat=None):
    dx, dy, dz = (float(value) * 0.5 for value in size)
    verts = [
        (-dx, -dy, -dz), (dx, -dy, -dz), (dx, dy, -dz), (-dx, dy, -dz),
        (-dx, -dy, dz), (dx, -dy, dz), (dx, dy, dz), (-dx, dy, dz),
    ]
    faces = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
    return mesh_object(name, verts, faces, material, location=center, rotation=rotation, quat=quat, bevel=bevel)


def beam_between(name, p1, p2, width, depth, material, bevel=0.02):
    p1 = Vector(p1)
    p2 = Vector(p2)
    direction = p2 - p1
    length = direction.length
    quat = Vector((0, 0, 1)).rotation_difference(direction.normalized())
    return box(name, (p1 + p2) * 0.5, (width, depth, length), material, bevel=bevel, quat=quat)


def _adopt_primitive(name, material, bevel=0.0, smooth_all=False, smooth_sides=False):
    obj = bpy.context.object
    obj.name = name
    for owner in list(obj.users_collection):
        owner.objects.unlink(obj)
    COLLECTION.objects.link(obj)
    obj.data.materials.append(material)
    if smooth_all:
        for polygon in obj.data.polygons:
            polygon.use_smooth = True
    elif smooth_sides:
        for polygon in obj.data.polygons:
            if abs(polygon.normal.z) < 0.6:
                polygon.use_smooth = True
    if bevel > 0.0:
        add_bevel(obj, bevel)
    if ROOT is not None:
        obj.parent = ROOT
    return obj


def cyl(name, center, radius, depth, material, vertices=24, rotation=(0, 0, 0), quat=None, bevel=0.0, smooth=True):
    bpy.ops.mesh.primitive_cylinder_add(
        vertices=vertices, radius=radius, depth=depth, end_fill_type="NGON", location=center,
    )
    obj = _adopt_primitive(name, material, bevel, smooth_sides=smooth)
    if quat is not None:
        obj.rotation_mode = "QUATERNION"
        obj.rotation_quaternion = quat
    else:
        obj.rotation_euler = rotation
    return obj


def cyl_between(name, p1, p2, radius, material, vertices=12, bevel=0.0, smooth=True):
    p1 = Vector(p1)
    p2 = Vector(p2)
    direction = p2 - p1
    if direction.length < 1e-6:
        return None
    quat = Vector((0, 0, 1)).rotation_difference(direction.normalized())
    return cyl(name, (p1 + p2) * 0.5, radius, direction.length, material, vertices=vertices, quat=quat, bevel=bevel, smooth=smooth)


def sphere(name, center, radius, material, scale=None, segments=24, rings=12):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segments, ring_count=rings, radius=radius, location=center)
    obj = _adopt_primitive(name, material, smooth_all=True)
    if scale is not None:
        obj.scale = Vector(scale)
    return obj


def torus(name, center, major_radius, minor_radius, material, normal=(0, 0, 1), major_segments=28, minor_segments=8):
    bpy.ops.mesh.primitive_torus_add(
        major_radius=major_radius, minor_radius=minor_radius,
        major_segments=major_segments, minor_segments=minor_segments,
        location=center,
    )
    obj = _adopt_primitive(name, material, smooth_all=True)
    obj.rotation_mode = "QUATERNION"
    obj.rotation_quaternion = Vector((0, 0, 1)).rotation_difference(Vector(normal).normalized())
    return obj


def lathe(name, profile, material, location=(0, 0, 0), sides=24, smooth=True, rotation=(0, 0, 0), quat=None, bevel=0.0):
    """Revolve a list of (radius, z) around the local Z axis.

    Endpoints may lie on the axis.  With both endpoints on the axis the
    resulting skin is a closed solid of revolution (bowls, barrels, urns).
    """
    verts = []
    rings = []
    for radius, z in profile:
        if radius <= 1e-6:
            rings.append([len(verts)])
            verts.append((0.0, 0.0, z))
        else:
            start = len(verts)
            for index in range(sides):
                angle = math.tau * index / sides
                verts.append((math.cos(angle) * radius, math.sin(angle) * radius, z))
            rings.append(list(range(start, start + sides)))
    faces = []
    for ring_a, ring_b in zip(rings, rings[1:]):
        if len(ring_a) == 1 and len(ring_b) == 1:
            continue
        if len(ring_a) == 1:
            for index in range(sides):
                faces.append((ring_a[0], ring_b[index], ring_b[(index + 1) % sides]))
        elif len(ring_b) == 1:
            for index in range(sides):
                faces.append((ring_a[index], ring_a[(index + 1) % sides], ring_b[0]))
        else:
            for index in range(sides):
                nxt = (index + 1) % sides
                faces.append((ring_a[index], ring_a[nxt], ring_b[nxt], ring_b[index]))
    return mesh_object(name, verts, faces, material, location=location, rotation=rotation, quat=quat, bevel=bevel, smooth=smooth)


def plate(name, points, thickness, material, location=(0, 0, 0), yaw=0.0, bevel=0.01):
    """Extrude an (x, vertical_y) polygon outward by thickness.

    Local Z is the outward normal.  The default rotation (90 deg about X)
    maps local Y to world Z, so the polygon stands upright.
    """
    count = len(points)
    verts = [(x, y, 0.0) for x, y in points] + [(x, y, thickness) for x, y in points]
    faces = []
    faces.append(tuple(range(count - 1, -1, -1)))
    faces.append(tuple(range(count, count * 2)))
    for index in range(count):
        nxt = (index + 1) % count
        faces.append((index, nxt, count + nxt, count + index))
    return mesh_object(name, verts, faces, material, location=location, rotation=(math.pi * 0.5, 0.0, yaw), bevel=bevel)


def arch_points(width, height, segments=14):
    radius = width * 0.5
    spring = height - radius
    points = [(-radius, 0.0), (radius, 0.0), (radius, spring)]
    for index in range(1, segments + 1):
        angle = math.pi * index / segments
        points.append((radius * math.cos(angle), spring + radius * math.sin(angle)))
    return points


def arch_plate(name, width, height, thickness, material, location, yaw=0.0, segments=14, bevel=0.01):
    return plate(name, arch_points(width, height, segments), thickness, material, location, yaw, bevel)


def arch_ring(name, inner_radius, outer_radius, thickness, material, base_center, yaw=0.0, segments=20, bevel=0.012):
    """Semicircular arch ring in the vertical plane.

    base_center is the world point at the centre of the spring line (below
    the arc).  The ring rises from there.
    """
    verts = []
    for index in range(segments + 1):
        angle = math.pi * index / segments
        for radius in (inner_radius, outer_radius):
            x = math.cos(angle) * radius
            y = math.sin(angle) * radius
            verts.append((x, y, 0.0))
            verts.append((x, y, thickness))
    faces = []
    for index in range(segments):
        a = index * 4
        b = (index + 1) * 4
        # Front face (outer pair between consecutive segments), back, inner, outer.
        faces.append((a + 3, b + 3, b + 1, a + 1))
        faces.append((a, a + 2, b + 2, b))
        faces.append((a + 1, b + 1, b + 2, a + 2))
        faces.append((a, b, b + 3, a + 3))
    faces.append((0, 1, 3, 2))
    end = segments * 4
    faces.append((end, end + 2, end + 3, end + 1))
    return mesh_object(name, verts, faces, material, location=base_center, rotation=(math.pi * 0.5, 0.0, yaw), bevel=bevel)


def _side_yaw(side):
    return {"front": 0.0, "right": math.pi * 0.5, "back": math.pi, "left": -math.pi * 0.5}[side]


def face_point(side, width, depth, u, z, out=0.0):
    if side == "front":
        return Vector((u, -depth * 0.5 - out, z))
    if side == "right":
        return Vector((width * 0.5 + out, u, z))
    if side == "back":
        return Vector((-u, depth * 0.5 + out, z))
    return Vector((-width * 0.5 - out, -u, z))


def face_box(name, side, width, depth, u, z_center, box_width, box_height, thickness, material, out=0.0, bevel=0.02):
    yaw = _side_yaw(side)
    point = face_point(side, width, depth, u, z_center, out + thickness * 0.5)
    return box(name, point, (box_width, thickness, box_height), material, bevel=bevel, rotation=(0.0, 0.0, yaw))


def face_disc(name, side, width, depth, u, z, radius, thickness, material, out=0.0, vertices=24, bevel=0.0):
    yaw = _side_yaw(side)
    point = face_point(side, width, depth, u, z, out + thickness * 0.5)
    return cyl(name, point, radius, thickness, material, vertices=vertices, rotation=(math.pi * 0.5, 0.0, yaw), bevel=bevel)


def face_torus(name, side, width, depth, u, z, major_radius, minor_radius, material, out=0.0):
    yaw = _side_yaw(side)
    point = face_point(side, width, depth, u, z, out)
    return torus(name, point, major_radius, minor_radius, material, normal=Vector((0.0, -1.0, 0.0) if side == "front" else (1.0, 0.0, 0.0) if side == "right" else (0.0, 1.0, 0.0) if side == "back" else (-1.0, 0.0, 0.0)))


def arch_opening(
    prefix, side, width, depth, u, zbase, opening_width, opening_height, border, frame_material, fill_material,
    out=0.0, bars=True, bar_material=None, plates=True, outer_thickness=0.055, bar_width=0.035,
):
    """Layered arched surround with a recessed-looking coloured infill."""
    yaw = _side_yaw(side)
    bar_material = bar_material or frame_material
    outer_w = opening_width + 2.0 * border
    outer_h = opening_height + border
    arch_plate(prefix + "_Surround", outer_w, outer_h, outer_thickness, frame_material, face_point(side, width, depth, u, zbase, out), yaw, bevel=0.012)
    inner_out = out + outer_thickness + 0.004
    arch_plate(prefix + "_Infill", opening_width, opening_height, 0.022, fill_material, face_point(side, width, depth, u, zbase + border, inner_out), yaw, bevel=0.008)
    front = inner_out + 0.022
    if plates:
        top_spring = opening_height - opening_width * 0.5
        if bars and opening_width > 0.34:
            bar_height = max(0.02, top_spring - 0.025)
            bar_z = zbase + border + 0.012 + bar_height * 0.5
            face_box(prefix + "_Mullion", side, width, depth, u, bar_z, bar_width, bar_height, 0.022, bar_material, out=front, bevel=0.008)
            cross_z = zbase + border + opening_height * 0.54
            face_box(prefix + "_Transom", side, width, depth, u, cross_z, opening_width * 0.93, bar_width, 0.024, bar_material, out=front, bevel=0.008)
        if opening_height > 0.75:
            # Raised keystone and small sill beads make the scale readable at 256 px.
            key_z = zbase + outer_h - 0.055
            face_box(prefix + "_Keystone", side, width, depth, u, key_z, max(0.10, border * 1.5), 0.11, 0.028, bar_material, out=out + outer_thickness, bevel=0.014)


def hip_roof(prefix, center, width, depth, height, roof_material, rib_material, rib_alt_material=None, trim_material=None, finial_material=None, rib_step=0.20, finial_scale=1.0, bevel=0.02):
    """Hip roof with real raised tile ribs, built on a square/rectangular plan."""
    if depth > width + 1e-6:
        raise ValueError("hip_roof expects width >= depth")
    cx, cy, base_z = center
    w = width
    d = depth
    h = height
    ridge_half = max((w - d) * 0.5, 0.0)
    a = Vector((-w * 0.5, -d * 0.5, base_z))
    b = Vector((w * 0.5, -d * 0.5, base_z))
    c = Vector((w * 0.5, d * 0.5, base_z))
    dd = Vector((-w * 0.5, d * 0.5, base_z))
    r1 = Vector((-ridge_half, 0.0, base_z + h))
    r2 = Vector((ridge_half, 0.0, base_z + h))
    for point in (a, b, c, dd, r1, r2):
        point.x += cx
        point.y += cy
    verts = [tuple(a), tuple(b), tuple(c), tuple(dd), tuple(r1), tuple(r2)]
    faces = [(0, 1, 5, 4), (1, 2, 5), (2, 3, 4, 5), (3, 0, 4), (3, 2, 1, 0)]
    mesh_object(prefix + "_Roof", verts, faces, roof_material, bevel=bevel)
    if trim_material is not None:
        box(prefix + "_Eave", (cx, cy, base_z - 0.045), (w + 0.06, d + 0.06, 0.09), trim_material, bevel=0.018)
    if ridge_half > 0.01:
        cyl_between(prefix + "_RidgeCap", r1, r2, 0.05, rib_material, vertices=10)
    else:
        sphere(prefix + "_RidgeCap", (cx, cy, base_z + h), 0.06, rib_material, segments=16, rings=8)
    if rib_material is not None:
        count = max(4, round(w / rib_step))
        for index in range(count):
            u = (index + 0.5) / count
            material = rib_material if (rib_alt_material is None or index % 2 == 0) else rib_alt_material
            # front slope
            start = a.lerp(b, u) + Vector((0.0, -0.008, 0.025))
            end = r1.lerp(r2, u) + Vector((0.0, -0.005, 0.025))
            cyl_between(f"{prefix}_Tile_F{index:02d}", start, end, 0.028, material, vertices=8)
            # back slope
            start = dd.lerp(c, u) + Vector((0.0, 0.008, 0.025))
            end = r1.lerp(r2, u) + Vector((0.0, 0.005, 0.025))
            cyl_between(f"{prefix}_Tile_B{index:02d}", start, end, 0.028, material, vertices=8)
        hips = max(3, round(d / rib_step * 0.72))
        for index in range(hips):
            u = (index + 0.5) / hips
            material = rib_material if (rib_alt_material is None or index % 2 == 0) else rib_alt_material
            start = b.lerp(c, u) + Vector((0.008, 0.0, 0.025))
            cyl_between(f"{prefix}_Tile_R{index:02d}", start, r2 + Vector((0.008, 0.0, 0.025)), 0.028, material, vertices=8)
            start = dd.lerp(a, u) + Vector((-0.008, 0.0, 0.025))
            cyl_between(f"{prefix}_Tile_L{index:02d}", start, r1 + Vector((-0.008, 0.0, 0.025)), 0.028, material, vertices=8)
    apex = Vector((cx, cy, base_z + h))
    if finial_material is not None:
        cyl(prefix + "_FinialNeck", apex + Vector((0, 0, 0.085 * finial_scale)), 0.035 * finial_scale, 0.17 * finial_scale, M.gold_dark, vertices=12)
        sphere(prefix + "_Finial", apex + Vector((0, 0, 0.20 * finial_scale)), 0.075 * finial_scale, finial_material, segments=20, rings=10)
        cyl(prefix + "_FinialTip", apex + Vector((0, 0, 0.29 * finial_scale)), 0.012 * finial_scale, 0.11 * finial_scale, finial_material, vertices=8)
    return apex


def barrel(prefix, center_xy, base_z, radius=0.21, height=0.48, wood_material=None, band_material=None, bands=3, rotation_z=0.0):
    wood_material = wood_material or M.wood
    band_material = band_material or M.iron
    cx, cy = center_xy
    r = radius
    h = height
    profile = [
        (0.0, 0.0), (r * 0.70, 0.0), (r * 0.80, h * 0.05), (r * 0.97, h * 0.28),
        (r, h * 0.50), (r * 0.93, h * 0.75), (r * 0.84, h * 0.94), (r * 0.70, h), (0.0, h),
    ]
    lathe(prefix + "_Staves", profile, wood_material, location=(cx, cy, base_z), sides=24)
    # dark rim shadow at the top
    cyl(prefix + "_Top", (cx, cy, base_z + h + 0.002), r * 0.69, 0.012, M.wood_dark, vertices=24)
    for index in range(bands):
        t = 0.13 + index * (0.74 / max(bands - 1, 1))
        band_radius = r * (0.79 + 0.21 * (1.0 - abs(t - 0.5) * 2.0) ** 0.55)
        torus(f"{prefix}_Band{index}", (cx, cy, base_z + h * t), band_radius, max(0.012, r * 0.055), band_material)
    # small bung
    cyl(prefix + "_Bung", (cx + r * 0.72, cy - r * 0.72, base_z + h * 0.5), 0.035, 0.07, band_material, vertices=12, rotation=(0.0, math.pi * 0.5, 0.0))
    return (cx, cy, base_z + h)


def sack(prefix, center, scale=1.0, material=None, tied=True):
    material = material or M.sack
    cx, cy, z = center
    profile = [
        (0.0, 0.0), (0.15, 0.01), (0.23, 0.08), (0.24, 0.18), (0.21, 0.28),
        (0.12, 0.36), (0.075, 0.39), (0.06, 0.42), (0.035, 0.43), (0.0, 0.435),
    ]
    lathe(prefix + "_Body", [(r * scale, zz * scale) for r, zz in profile], material, location=(cx, cy, z), sides=18)
    if tied:
        torus(prefix + "_Tie", (cx, cy, z + 0.39 * scale), 0.082 * scale, 0.016 * scale, M.rope, major_segments=16, minor_segments=6)


def lantern(prefix, side, width, depth, u, z, out=0.08, cool=False):
    """Small wrought bracket lantern with emissive glass."""
    yaw = _side_yaw(side)
    end = face_point(side, width, depth, u, z, out + 0.24)
    start = face_point(side, width, depth, u, z, out)
    beam_between(prefix + "_Arm", start, end, 0.032, 0.032, M.iron, bevel=0.008)
    # short hanging stem and cap
    cyl(prefix + "_Stem", end + Vector((0, 0, -0.04)), 0.012, 0.11, M.iron, vertices=8)
    cyl(prefix + "_Cap", end + Vector((0, 0, -0.11)), 0.10, 0.045, M.bronze_dark, vertices=12)
    glass = M.glass_blue if cool else M.glass_amber
    cyl(prefix + "_Glass", end + Vector((0, 0, -0.215)), 0.068, 0.17, glass, vertices=10)
    torus(prefix + "_Band", end + Vector((0, 0, -0.14)), 0.073, 0.012, M.bronze_dark, major_segments=16, minor_segments=6)
    sphere(prefix + "_Bottom", end + Vector((0, 0, -0.31)), 0.045, M.bronze_dark, scale=(1.0, 1.0, 0.7), segments=14, rings=8)
    return end + Vector((0, 0, -0.31))


def window_box(prefix, side, width, depth, u, z, box_width=0.48, cool=False):
    """Terracotta flower box with foliage and three little blossoms."""
    face_box(prefix + "_Box", side, width, depth, u, z, box_width, 0.12, 0.18, M.plaster_peach, out=0.03, bevel=0.025)
    face_box(prefix + "_Soil", side, width, depth, u, z + 0.065, box_width * 0.9, 0.025, 0.13, M.wood_dark, out=0.04, bevel=0.008)
    # The foliage is placed just outside the sill using another 3D offset.
    if side == "front":
        base = Vector((u, -depth * 0.5 - 0.12, z + 0.13))
    else:
        base = Vector((width * 0.5 + 0.12, u, z + 0.13))
    for index, shift in enumerate((-0.15, 0.0, 0.15)):
        px = base.x + (shift if side == "front" else 0.0)
        py = base.y + (0.0 if side == "front" else shift)
        sphere(f"{prefix}_Leaf{index}", (px, py, base.z + 0.04 * (index % 2)), 0.095, M.green, segments=14, rings=8)
        sphere(f"{prefix}_LeafB{index}", (px + (0.07 if side == "front" else 0.04), py - (0.03 if side == "front" else 0.07), base.z + 0.09), 0.075, M.green_light, segments=12, rings=7)
        flower = [M.flower_red, M.flower_yellow, M.flower_pink][index % 3]
        sphere(f"{prefix}_Flower{index}", (px - (0.05 if side == "front" else 0.04), py + (0.04 if side == "front" else -0.05), base.z + 0.14), 0.042, flower, scale=(1.0, 1.0, 0.8), segments=12, rings=7)


def beer_mug_emblem(prefix, side, width, depth, u, z, scale=1.0, out=0.0, material=None, handle_side="right"):
    """Flat golden beer-mug relief for signs and plaques."""
    material = material or M.gold
    yaw = _side_yaw(side)
    face_box(prefix + "_Mug", side, width, depth, u, z, 0.17 * scale, 0.20 * scale, 0.035, material, out=out, bevel=0.02)
    # handle: a small vertical torus beside the body
    handle_u = u + (0.115 * scale if handle_side == "right" else -0.115 * scale)
    point = face_point(side, width, depth, handle_u, z - 0.005, out + 0.018)
    normal = Vector((0.0, -1.0, 0.0) if side == "front" else (1.0, 0.0, 0.0) if side == "right" else (0.0, 1.0, 0.0) if side == "back" else (-1.0, 0.0, 0.0))
    torus(prefix + "_Handle", point, 0.064 * scale, 0.024 * scale, material, normal=normal, major_segments=18, minor_segments=6)
    # foam cap
    face_box(prefix + "_Foam", side, width, depth, u, z + 0.12 * scale, 0.19 * scale, 0.07 * scale, 0.055, M.foam, out=out - 0.005, bevel=0.03)
