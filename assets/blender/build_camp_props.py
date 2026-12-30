"""Build original low-poly campsite props for Pitch Please.

Run with blender -b --factory-startup --python assets/blender/build_camp_props.py
Authored in meters, Blender Z-up, front along +Y (glTF exports Y-up / -Z).
"""
import json
import os

import bpy
from mathutils import Vector
from math import sin, cos, pi

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT_BLEND = os.path.join(ROOT, "assets", "blender")
OUT_MODEL = os.path.join(ROOT, "assets", "models")
os.makedirs(OUT_BLEND, exist_ok=True)
os.makedirs(OUT_MODEL, exist_ok=True)


def srgb(h):
    vals = [int(h[i : i + 2], 16) / 255 for i in (1, 3, 5)]
    return tuple(
        v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in vals
    ) + (1,)


def mat(name, hexval, rough=0.75, metal=0):
    m = bpy.data.materials.new(name)
    m.diffuse_color = srgb(hexval)
    m.use_nodes = True
    bs = m.node_tree.nodes.get("Principled BSDF")
    bs.inputs["Base Color"].default_value = srgb(hexval)
    bs.inputs["Roughness"].default_value = rough
    bs.inputs["Metallic"].default_value = metal
    return m


def reset(name):
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    for c in list(bpy.data.collections):
        bpy.data.collections.remove(c)
    c = bpy.data.collections.new(name)
    bpy.context.scene.collection.children.link(c)
    bpy.context.view_layer.active_layer_collection = (
        bpy.context.view_layer.layer_collection.children[c.name]
    )
    bpy.context.scene.unit_settings.system = "METRIC"
    bpy.context.scene.unit_settings.scale_length = 1
    return c


def box(name, loc, dims, material, bevel=0):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc)
    o = bpy.context.object
    o.name = name
    o.dimensions = dims
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    o.data.materials.append(material)
    if bevel:
        b = o.modifiers.new("soft_edges", "BEVEL")
        b.width = bevel
        b.segments = 1
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.modifier_apply(modifier=b.name)
    return o


def cylinder(name, a, b, r, material, verts=12, r2=None):
    a, b = Vector(a), Vector(b)
    d = b - a
    bpy.ops.mesh.primitive_cone_add(
        vertices=verts,
        radius1=r,
        radius2=r if r2 is None else r2,
        depth=d.length,
        location=(a + b) / 2,
    )
    o = bpy.context.object
    o.name = name
    o.rotation_mode = "QUATERNION"
    o.rotation_quaternion = d.to_track_quat("Z", "Y")
    o.data.materials.append(material)
    return o


def ring(name, loc, major, minor, material, rot=(0, 0, 0), seg=16):
    bpy.ops.mesh.primitive_torus_add(
        major_radius=major,
        minor_radius=minor,
        major_segments=seg,
        minor_segments=5,
        location=loc,
        rotation=rot,
    )
    o = bpy.context.object
    o.name = name
    o.data.materials.append(material)
    return o


def tube(name, pts, r, material, sides=8):
    pts = [Vector(p) for p in pts]
    verts = []
    faces = []
    for i, p in enumerate(pts):
        tangent = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        ref = Vector((0, 0, 1)) if abs(tangent.z) < 0.9 else Vector((0, 1, 0))
        u = tangent.cross(ref).normalized()
        v = tangent.cross(u).normalized()
        for j in range(sides):
            verts.append(
                p + r * (u * cos(2 * pi * j / sides) + v * sin(2 * pi * j / sides))
            )
    for i in range(len(pts) - 1):
        for j in range(sides):
            faces.append(
                (
                    i * sides + j,
                    i * sides + (j + 1) % sides,
                    (i + 1) * sides + (j + 1) % sides,
                    (i + 1) * sides + j,
                )
            )
    faces += [
        tuple(reversed(range(sides))),
        tuple((len(pts) - 1) * sides + j for j in range(sides)),
    ]
    me = bpy.data.meshes.new(name + "_mesh")
    me.from_pydata(verts, [], faces)
    me.materials.append(material)
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    return o


def panel(name, verts, material):
    me = bpy.data.meshes.new(name + "_mesh")
    me.from_pydata(verts, [], [tuple(range(len(verts)))])
    me.materials.append(material)
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    return o


def faceted_ico(name, loc, scale, materials, rotation=(0, 0, 0), seed=0):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=1, location=loc)
    o = bpy.context.object
    o.name = name
    o.scale = scale
    o.rotation_euler = rotation
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    for material in materials:
        o.data.materials.append(material)
    for i, face in enumerate(o.data.polygons):
        face.material_index = (i * 7 + seed) % len(materials)
    return o


def join_export(name, target, camloc):
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    bpy.ops.object.join()
    root = bpy.context.object
    root.name = name
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    # A stable origin at world ground center keeps placement predictable in Godot.
    bpy.context.scene.cursor.location = (0, 0, 0)
    bpy.ops.object.origin_set(type="ORIGIN_CURSOR", center="MEDIAN")
    # presentation rig in editable source only
    bpy.ops.object.camera_add(location=camloc)
    cam = bpy.context.object
    cam.name = "preview_camera"
    cam.rotation_euler = (
        (Vector(target) - cam.location).to_track_quat("-Z", "Y").to_euler()
    )
    bpy.context.scene.camera = cam
    for loc, power, size, n in [
        ((2.4, 3.2, 3.2), 500, 3, "preview_key_light"),
        ((-2, 1.5, 2.3), 230, 2.6, "preview_fill_light"),
    ]:
        bpy.ops.object.light_add(type="AREA", location=loc)
        l = bpy.context.object
        l.name = n
        l.data.energy = power
        l.data.shape = "DISK"
        l.data.size = size
        l.rotation_euler = (
            (Vector(target) - l.location).to_track_quat("-Z", "Y").to_euler()
        )
    scene = bpy.context.scene
    scene["asset_name"] = name
    scene["asset_authoring"] = "Original procedural low-poly artwork for Pitch Please"
    scene[
        "forward_convention"
    ] = "Blender +Y front; glTF -Z front; meters; Z-up authored / Y-up exported"
    dg = bpy.context.evaluated_depsgraph_get()
    ev = root.evaluated_get(dg)
    me = ev.to_mesh()
    tri = sum(max(0, len(p.vertices) - 2) for p in me.polygons)
    vert = len(me.vertices)
    ev.to_mesh_clear()
    bpy.ops.object.select_all(action="DESELECT")
    root.select_set(True)
    bpy.context.view_layer.objects.active = root
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT_BLEND, name + ".blend"))
    bpy.ops.export_scene.gltf(
        filepath=os.path.join(OUT_MODEL, name + ".glb"),
        export_format="GLB",
        use_selection=True,
        export_apply=True,
        export_yup=True,
        export_texcoords=False,
        export_normals=True,
        export_materials="EXPORT",
        export_extras=True,
        export_cameras=False,
        export_lights=False,
        export_animations=False,
    )
    print(
        "PROP", name, "triangles", tri, "vertices", vert, "mesh_objects", 1, flush=True
    )
    return {"triangles": tri, "vertices": vert, "mesh_objects": 1, "animations": []}


def build_chair():
    reset("camp_chair")
    teal = mat("canvas_deep_teal", "#397E7B")
    rust = mat("canvas_rust", "#C9613D")
    seam = mat("canvas_seam_light", "#8AB8AC")
    metal = mat("frame_satin_aluminum", "#899594", 0.4, 0.68)
    dark = mat("frame_graphite", "#354345", 0.48, 0.55)
    cap = mat("rubber_feet", "#252C2D", 0.9)
    # Wide folding X-frame; front is +Y. Seat and back are slightly sagged fabric planes.
    for side in [-1, 1]:
        x = side * 0.285
        tube(
            "front_leg",
            [(x, 0.30, 0.04), (x, 0.255, 0.27), (x, 0.20, 0.49)],
            0.018,
            metal,
        )
        tube(
            "rear_leg",
            [(x, -0.30, 0.04), (x, -0.235, 0.28), (x, -0.155, 0.53), (x, -0.08, 0.78)],
            0.018,
            metal,
        )
        tube(
            "back_upright",
            [(x, -0.08, 0.70), (x, -0.10, 0.82), (x, -0.12, 0.98)],
            0.021,
            metal,
        )
        tube(
            "arm_support",
            [(x * 0.83, 0.20, 0.48), (x * 0.83, 0.18, 0.63), (x * 0.83, 0.12, 0.70)],
            0.015,
            dark,
        )
        cylinder("rubber_foot", (x, 0.30, 0.015), (x, 0.30, 0.07), 0.025, cap, 8)
        cylinder("rubber_foot", (x, -0.30, 0.015), (x, -0.30, 0.07), 0.025, cap, 8)
    tube(
        "front_crossbar",
        [(-0.30, 0.20, 0.49), (0, 0.20, 0.50), (0.30, 0.20, 0.49)],
        0.018,
        metal,
    )
    tube(
        "rear_crossbar",
        [(-0.30, -0.155, 0.53), (0, -0.155, 0.54), (0.30, -0.155, 0.53)],
        0.018,
        metal,
    )
    # seat panel, teal with rust central stripe and stitched borders
    panel(
        "seat_canvas",
        [
            (-0.265, -0.12, 0.505),
            (0.265, -0.12, 0.505),
            (0.265, 0.205, 0.485),
            (-0.265, 0.205, 0.485),
        ],
        teal,
    )
    panel(
        "seat_rust_inlay",
        [
            (-0.045, -0.12, 0.508),
            (0.045, -0.12, 0.508),
            (0.045, 0.205, 0.488),
            (-0.045, 0.205, 0.488),
        ],
        rust,
    )
    tube(
        "seat_seam_left",
        [(-0.245, -0.095, 0.511), (-0.245, 0.18, 0.49)],
        0.004,
        seam,
        5,
    )
    tube(
        "seat_seam_right", [(0.245, -0.095, 0.511), (0.245, 0.18, 0.49)], 0.004, seam, 5
    )
    # backrest fabric face frontward, with bold rust side stripe and top roll
    panel(
        "back_canvas",
        [
            (-0.265, -0.112, 0.72),
            (0.265, -0.112, 0.72),
            (0.265, 0.025, 0.958),
            (-0.265, 0.025, 0.958),
        ],
        teal,
    )
    panel(
        "back_rust_stripe",
        [
            (-0.265, -0.111, 0.72),
            (-0.205, -0.111, 0.72),
            (-0.205, 0.026, 0.958),
            (-0.265, 0.026, 0.958),
        ],
        rust,
    )
    panel(
        "back_rust_stripe",
        [
            (0.205, -0.111, 0.72),
            (0.265, -0.111, 0.72),
            (0.265, 0.026, 0.958),
            (0.205, 0.026, 0.958),
        ],
        rust,
    )
    tube(
        "back_top_hem",
        [(-0.25, 0.02, 0.95), (0, 0.02, 0.957), (0.25, 0.02, 0.95)],
        0.009,
        seam,
        6,
    )
    for side in [-1, 1]:
        x = side * 0.24
        tube(
            "armrest_bracket",
            [(x, 0.12, 0.69), (x, 0.17, 0.715), (x, 0.24, 0.715)],
            0.017,
            dark,
        )
        tube("armrest_pad", [(x, 0.04, 0.735), (x, 0.20, 0.735)], 0.035, teal, 8)
        ring("hinge", (side * 0.287, 0.0, 0.47), 0.035, 0.008, dark, (pi / 2, 0, 0), 12)
    return join_export("camp_chair", (0, -0.01, 0.48), (1.8, 2.2, 1.45))


def build_cooler():
    reset("cooler")
    orange = mat("cooler_enamel_orange", "#D96C3F", 0.4)
    cream = mat("cooler_lid_cream", "#E8D9B8", 0.42)
    ivory = mat("cooler_trim_ivory", "#F4E7CC")
    metal = mat("cooler_chrome", "#899594", 0.36, 0.72)
    dark = mat("cooler_shadow", "#354345", 0.55, 0.45)
    teal = mat("thermos_teal", "#397E7B", 0.32)
    mug = mat("mug_ceramic_cream", "#F2E4C7", 0.32)
    coffee = mat("coffee", "#563B2B", 0.38)
    # body 0.70 wide, 0.43 deep; base is at 0
    box("rounded_cooler_body", (0, 0, 0.23), (0.70, 0.43, 0.40), orange, 0.045)
    box("lower_band", (0, 0, 0.085), (0.708, 0.438, 0.065), dark, 0.018)
    box("base_rim", (0, 0, 0.115), (0.716, 0.444, 0.035), ivory, 0.01)
    box("cooler_lid", (0, -0.005, 0.45), (0.74, 0.46, 0.10), cream, 0.035)
    box("lid_gasket", (0, -0.005, 0.394), (0.715, 0.438, 0.025), dark, 0.008)
    box("lid_top_inset", (0, -0.005, 0.505), (0.59, 0.33, 0.018), ivory, 0.025)
    # front badge and closure hardware
    box("front_badge", (0, 0.222, 0.27), (0.24, 0.012, 0.085), ivory, 0.012)
    box("badge_mark", (0, 0.231, 0.27), (0.11, 0.006, 0.018), orange, 0.003)
    for x in [-0.23, 0.23]:
        box("latch_mount", (x, 0.228, 0.405), (0.07, 0.018, 0.055), metal, 0.008)
        box("latch_handle", (x, 0.242, 0.367), (0.045, 0.02, 0.065), metal, 0.007)
        cylinder(
            "hinge_pin",
            (x - 0.028, 0.244, 0.402),
            (x + 0.028, 0.244, 0.402),
            0.009,
            dark,
            10,
        )
        # molded feet
        box("foot", (x * 0.86, -0.14, 0.025), (0.12, 0.12, 0.05), dark, 0.012)
    # side handles with metal brackets and loop
    for s in [-1, 1]:
        x = s * 0.355
        for y in [-0.11, 0.11]:
            box("handle_mount", (x, y, 0.29), (0.018, 0.055, 0.07), metal, 0.007)
        tube(
            "side_handle",
            [
                (x, -0.12, 0.32),
                (x + s * 0.045, -0.12, 0.31),
                (x + s * 0.055, 0, 0.31),
                (x + s * 0.045, 0.12, 0.31),
                (x, 0.12, 0.32),
            ],
            0.013,
            dark,
            8,
        )

    # two compact mugs and a thermos on the lid, all grounded atop lid
    def cup(x, y, z, r, h, body, name):
        cylinder(name, (x, y, z), (x, y, z + h), r, body, 12, r * 0.83)
        cylinder(
            name + "_drink",
            (x, y, z + h - 0.012),
            (x, y, z + h - 0.006),
            r * 0.78,
            coffee,
            12,
        )
        tube(
            name + "_handle",
            [
                (x + r * 0.75, y, z + h * 0.72),
                (x + r * 1.15, y, z + h * 0.76),
                (x + r * 1.18, y, z + h * 0.38),
                (x + r * 0.78, y, z + h * 0.35),
            ],
            0.009,
            body,
            6,
        )

    cup(-0.205, 0.005, 0.515, 0.047, 0.065, mug, "camp_mug")
    cup(0.205, 0.075, 0.515, 0.043, 0.060, orange, "second_mug")
    cylinder(
        "thermos_body",
        (-0.015, -0.035, 0.515),
        (-0.015, -0.035, 0.695),
        0.045,
        teal,
        12,
        0.04,
    )
    cylinder(
        "thermos_base",
        (-0.015, -0.035, 0.515),
        (-0.015, -0.035, 0.535),
        0.047,
        dark,
        12,
    )
    cylinder(
        "thermos_collar",
        (-0.015, -0.035, 0.677),
        (-0.015, -0.035, 0.70),
        0.044,
        metal,
        12,
    )
    cylinder(
        "thermos_cap",
        (-0.015, -0.035, 0.70),
        (-0.015, -0.035, 0.735),
        0.039,
        cream,
        12,
        0.035,
    )
    ring("thermos_band", (-0.015, -0.035, 0.59), 0.044, 0.005, cream, seg=12)
    return join_export("cooler", (0, 0, 0.36), (1.7, 2.2, 1.45))


def build_alpine_shrub():
    reset("alpine_shrub")
    greens = [
        mat("spruce_deep", "#285D4B"),
        mat("spruce_leaf", "#397957"),
        mat("spruce_sunlit", "#548E60"),
        mat("spruce_mint_new_growth", "#9ACB82"),
    ]
    stem = mat("shrub_warm_stems", "#796041")
    flower_cream = mat("tiny_flower_cream", "#F6E9C6")
    flower_gold = mat("tiny_flower_sun_gold", "#F4C64D")

    # Four overlapping faceted boughs make a broad, lopsided alpine mound.
    boughs = [
        ((-0.39, -0.01, 0.32), (0.42, 0.36, 0.31), 0),
        ((0.35, 0.02, 0.35), (0.45, 0.38, 0.34), 1),
        ((-0.02, -0.01, 0.55), (0.43, 0.37, 0.31), 2),
        ((0.02, 0.08, 0.25), (0.34, 0.31, 0.24), 3),
    ]
    for i, (loc, scale, seed) in enumerate(boughs):
        faceted_ico("faceted_bough", loc, scale, greens[:3], seed=seed + i)
    for x, y, z, angle in [
        (-0.57, 0.02, 0.12, -0.35),
        (-0.18, 0.12, 0.16, 0.3),
        (0.30, 0.08, 0.14, -0.2),
        (0.55, 0.03, 0.20, 0.48),
    ]:
        cylinder("little_woody_stem", (x, y, 0), (x, y, z), 0.018, stem, 6, 0.009)
        faceted_ico(
            "mint_new_growth",
            (x + 0.03, y, z + 0.04),
            (0.12, 0.09, 0.08),
            greens[2:],
            rotation=(0, angle, angle),
            seed=1,
        )

    # Tiny flower sparks sit on the front and upper bough faces.
    blossoms = [
        (-0.65, 0.12, 0.32),
        (-0.48, 0.20, 0.52),
        (-0.18, 0.26, 0.72),
        (0.16, 0.27, 0.56),
        (0.48, 0.20, 0.54),
        (0.68, 0.12, 0.34),
        (0.10, 0.30, 0.28),
    ]
    for x, y, z in blossoms:
        faceted_ico(
            "flower_gold_center",
            (x, y + 0.012, z),
            (0.022, 0.018, 0.022),
            [flower_gold],
        )
        for dx, dz in [(-0.032, 0), (0.032, 0), (0, -0.032), (0, 0.032)]:
            faceted_ico(
                "flower_cream_petals",
                (x + dx, y, z + dz),
                (0.022, 0.014, 0.018),
                [flower_cream],
            )
    return join_export("alpine_shrub", (0, 0, 0.43), (1.8, 2.5, 1.65))


def build_toadstools():
    reset("toadstools")
    stalk = mat("toadstool_warm_cream_stalk", "#EBD9AF")
    stalk_light = mat("stalk_sunlit", "#F5E8C8")
    cap_red = mat("cap_tomato_red", "#D94B35")
    cap_orange = mat("cap_persimmon", "#F0783D")
    cap_light = mat("cap_sunlit_orange", "#F79A4A")
    ivory = mat("cap_ivory_spots", "#F7E9C9")
    leaf_dark = mat("leaf_forest", "#32684A")
    leaf_green = mat("leaf_meadow", "#568653")
    leaf_mint = mat("leaf_tips", "#9BC879")

    # Three squat stalks hold broad, rounded faceted caps of different sizes.
    mushrooms = [
        (-0.31, 0.00, 0.30, 0.38, (0.235, 0.22, 0.15), cap_red, 0),
        (0.04, -0.015, 0.25, 0.33, (0.275, 0.25, 0.18), cap_orange, 1),
        (0.38, 0.035, 0.19, 0.27, (0.205, 0.20, 0.14), cap_red, 2),
    ]
    for x, y, stem_top, cap_z, cap_scale, cap_material, seed in mushrooms:
        cylinder("cream_stalk", (x, y, 0.025), (x, y, stem_top), 0.075, stalk, 7, 0.052)
        cylinder(
            "stalk_collar",
            (x, y, stem_top - 0.035),
            (x, y, stem_top - 0.018),
            0.082,
            stalk_light,
            9,
            0.076,
        )
        faceted_ico(
            "rounded_toadstool_cap",
            (x, y, cap_z),
            cap_scale,
            [cap_material, cap_orange, cap_light],
            seed=seed,
        )
        # Ivory oval spots follow the upper, camera-facing surface of each cap.
        rx, ry, rz = cap_scale
        for u, v, size in [
            (-0.48, 0.42, 0.85),
            (0.12, 0.70, 1.0),
            (0.52, 0.38, 0.82),
            (-0.12, 0.24, 0.72),
        ]:
            dx, dz = u * rx, v * rz
            depth = max(0.18, 1 - u * u - v * v) ** 0.5
            py = y + ry * depth + 0.008
            faceted_ico(
                "ivory_cap_patch",
                (x + dx, py, cap_z + dz),
                (0.033 * size, 0.012, 0.024 * size),
                [ivory],
            )

    # Broad, low leaves fan out at the shared base.
    leaves = [
        (-0.42, -0.02, 0.075, (-0.15, -0.20, -0.65), (0.22, 0.12, 0.055), leaf_dark),
        (-0.20, 0.04, 0.080, (0.10, -0.22, 0.15), (0.23, 0.12, 0.055), leaf_green),
        (0.16, -0.07, 0.075, (-0.08, -0.18, 0.65), (0.24, 0.12, 0.055), leaf_dark),
        (0.46, 0.01, 0.080, (0.12, -0.20, -0.30), (0.22, 0.12, 0.055), leaf_green),
        (0.00, 0.12, 0.095, (0.0, -0.18, 0.1), (0.18, 0.12, 0.06), leaf_mint),
    ]
    for x, y, z, rotation, scale, leaf_material in leaves:
        faceted_ico(
            "broad_playful_leaf",
            (x, y, z),
            scale,
            [leaf_material, leaf_mint],
            rotation,
            seed=1,
        )
    return join_export("toadstools", (0, 0, 0.28), (1.6, 2.4, 1.35))


def build_firewood():
    reset("firewood")
    bark = mat("bark_warm_brown", "#614735", 0.92)
    bark2 = mat("bark_sunlit", "#806047", 0.92)
    end = mat("wood_cut_honey", "#D6A86A", 0.88)
    rings = mat("growth_rings", "#A97142", 0.9)
    stump = mat("stump_bark", "#594433", 0.95)
    top = mat("stump_cut", "#C5945E", 0.9)
    moss = mat("moss_sage", "#71855A", 0.95)
    # chopped stump on left, broad faceted top with radial growth-ring scoring
    cylinder("chopping_stump", (-0.40, 0, 0), (-0.40, 0, 0.34), 0.24, stump, 10, 0.205)
    cylinder(
        "stump_cut_surface", (-0.40, 0, 0.335), (-0.40, 0, 0.365), 0.205, top, 10, 0.205
    )
    for r in [0.055, 0.105, 0.155]:
        ring("growth_ring", (-0.40, 0, 0.369), r, 0.0035, rings, seg=20)
    cylinder("stump_heart", (-0.40, 0, 0.368), (-0.40, 0, 0.371), 0.012, rings, 8)
    # bark chips/facets along the stump; subtle moss patches
    for a in [0.5, 2.5, 4.4]:
        x = -0.40 + 0.205 * cos(a)
        y = 0.205 * sin(a)
        box("bark_facet", (x, y, 0.19), (0.025, 0.026, 0.13), bark2, 0.006)
    for x, y in [(-0.55, 0.04), (-0.30, -0.12)]:
        cylinder("moss_patch", (x, y, 0.345), (x, y, 0.351), 0.035, moss, 7)
    # Split logs run along X, with three across the base and two nested above.
    logs = [
        (0.27, -0.22, 0.105, 0.72, 0.105),
        (0.27, 0.00, 0.105, 0.72, 0.105),
        (0.27, 0.22, 0.105, 0.72, 0.105),
        (0.27, -0.11, 0.285, 0.68, 0.10),
        (0.27, 0.11, 0.285, 0.68, 0.10),
    ]
    for i, (x, y, z, length, rad) in enumerate(logs):
        # split logs rendered as low-sided cylinders with honey cut ends
        a = (x - length / 2, y, z)
        b = (x + length / 2, y, z)
        cylinder("split_log_bark", a, b, rad, bark if i % 2 == 0 else bark2, 9)
        cylinder(
            "cut_end_left",
            (x - length / 2 - 0.006, y, z),
            (x - length / 2 + 0.006, y, z),
            rad * 0.91,
            end,
            9,
        )
        cylinder(
            "cut_end_right",
            (x + length / 2 - 0.006, y, z),
            (x + length / 2 + 0.006, y, z),
            rad * 0.91,
            end,
            9,
        )
        # distinct off-center growth marks on visible cut faces
        for xx in [x - length / 2 - 0.007, x + length / 2 + 0.007]:
            ring(
                "growth_mark", (xx, y, z), rad * 0.48, 0.0028, rings, (0, pi / 2, 0), 12
            )
            cylinder(
                "heartwood",
                (xx, y, z),
                (xx + (0.002 if xx < x else -0.002), y, z),
                rad * 0.11,
                rings,
                7,
            )
        # a few angular bark facets down the length
        for k in range(3):
            ang = 2 * pi * k / 3 + 0.25 * i
            xx = x + (k - 1) * length * 0.23
            yy = y + (rad + 0.001) * sin(ang)
            zz = z + (rad + 0.001) * cos(ang)
            cylinder(
                "bark_ridge", (xx - 0.07, yy, zz), (xx + 0.07, yy, zz), 0.009, bark2, 6
            )
    # Two closed twine bands wrap the full Y/Z cross-section of the stack.
    for xx in [0.08, 0.46]:
        loop = [
            (xx, -0.34, 0.08),
            (xx, -0.34, 0.23),
            (xx, -0.29, 0.34),
            (xx, -0.20, 0.39),
            (xx, 0.00, 0.40),
            (xx, 0.20, 0.39),
            (xx, 0.29, 0.34),
            (xx, 0.34, 0.23),
            (xx, 0.34, 0.08),
            (xx, 0.29, 0.015),
            (xx, 0.00, 0.005),
            (xx, -0.29, 0.015),
            (xx, -0.34, 0.08),
        ]
        loop.append(loop[0])
        tube(
            "bundle_twine",
            loop,
            0.009,
            moss,
            6,
        )
    return join_export("firewood", (0, 0, 0.25), (1.8, 2.4, 1.55))


if __name__ == "__main__":
    path = os.path.join(OUT_BLEND, "asset_manifest.json")
    with open(path, encoding="utf-8") as source:
        manifest = json.load(source)
    manifest["camp_chair"] = build_chair()
    manifest["cooler"] = build_cooler()
    manifest["firewood"] = build_firewood()
    manifest["alpine_shrub"] = build_alpine_shrub()
    manifest["toadstools"] = build_toadstools()
    with open(path, "w", encoding="utf-8") as output:
        json.dump(manifest, output, indent=2, sort_keys=True)
        output.write("\n")
