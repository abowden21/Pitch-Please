"""Build the original Pitch Please first-person arms and held camp mallet.

Run from the repository root with the bundled Blender:
BLENDER_SYSTEM_RESOURCES="$PWD/.tools/blender/Contents/Resources/5.2" \
  .tools/bin/blender -b --factory-startup --python assets/blender/build_first_person_arms.py
"""
import bpy
import math
import os
import json
from math import sin, cos, pi
from mathutils import Vector, Matrix, Euler

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
BLEND_DIR = os.path.join(ROOT, "assets", "blender")
MODEL_DIR = os.path.join(ROOT, "assets", "models")
PREVIEW_PATH = os.environ.get(
    "ARMS_PREVIEW_PATH",
    "/private/var/folders/ks/l_bsgwn152b0ngnlq1qk440c0000gn/T/opencode/first_person_arms_preview.png",
)
os.makedirs(BLEND_DIR, exist_ok=True)
os.makedirs(MODEL_DIR, exist_ok=True)
os.makedirs(os.path.dirname(PREVIEW_PATH), exist_ok=True)


def linear(v):
    return v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4


def color(hex_value):
    h = hex_value.lstrip("#")
    return tuple(linear(int(h[i:i + 2], 16) / 255.0) for i in (0, 2, 4)) + (1.0,)


def material(name, hex_value, roughness=0.8, metallic=0.0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    rgba = color(hex_value)
    mat.diffuse_color = rgba
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = rgba
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Specular IOR Level"].default_value = 0.3
    return mat


def reset():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    for block in list(bpy.data.collections):
        bpy.data.collections.remove(block)
    collection = bpy.data.collections.new("first_person_arms")
    bpy.context.scene.collection.children.link(collection)
    bpy.context.view_layer.active_layer_collection = bpy.context.view_layer.layer_collection.children[collection.name]
    scene = bpy.context.scene
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.scale_length = 1.0
    scene.render.fps = 24
    return collection


def assign(obj, mat):
    obj.data.materials.append(mat)
    return obj


def smooth(obj):
    if obj.type == "MESH":
        for polygon in obj.data.polygons:
            polygon.use_smooth = True
    return obj


def apply_modifiers(obj):
    bpy.context.view_layer.objects.active = obj
    for modifier in list(obj.modifiers):
        bpy.ops.object.modifier_apply(modifier=modifier.name)
    return obj


def mesh_obj(name, verts, faces, mat, do_smooth=True):
    mesh = bpy.data.meshes.new(name + "_mesh")
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    assign(obj, mat)
    for polygon in mesh.polygons:
        polygon.use_smooth = do_smooth
    return obj


def bind(obj, bone):
    group = obj.vertex_groups.get(bone) or obj.vertex_groups.new(name=bone)
    group.add(list(range(len(obj.data.vertices))), 1.0, "REPLACE")
    return obj


def uv(name, loc, scale, mat, bone=None, segments=16, rings=10, rotation=None):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segments, ring_count=rings, radius=1, location=loc)
    obj = bpy.context.object
    obj.name = name
    obj.scale = scale
    if rotation:
        obj.rotation_euler = rotation
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    assign(obj, mat)
    smooth(obj)
    if bone:
        bind(obj, bone)
    return obj


def signed_power(value, exponent):
    return math.copysign(abs(value) ** exponent, value)


def superellipsoid(name, loc, scale, mat, bone, rotation=(0, 0, 0), exponent=0.78, segments=20, rings=12):
    """Rounded, slightly boxy volume used for mitten palms instead of raw spheres."""
    verts = []
    faces = []
    transform = Euler(rotation).to_matrix()
    origin = Vector(loc)
    for i in range(rings + 1):
        latitude = -pi / 2 + pi * i / rings
        cl = signed_power(cos(latitude), exponent)
        sl = signed_power(sin(latitude), exponent)
        for j in range(segments):
            longitude = 2 * pi * j / segments
            point = Vector((
                scale[0] * cl * signed_power(cos(longitude), exponent),
                scale[1] * cl * signed_power(sin(longitude), exponent),
                scale[2] * sl,
            ))
            verts.append(origin + transform @ point)
    for i in range(rings):
        for j in range(segments):
            a = i * segments + j
            b = i * segments + (j + 1) % segments
            faces.append((a, b, b + segments, a + segments))
    obj = mesh_obj(name, verts, faces, mat)
    bind(obj, bone)
    return obj


def cube(name, loc, dimensions, mat, bone=None, bevel=0.0, rotation=None):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc)
    obj = bpy.context.object
    obj.name = name
    obj.dimensions = dimensions
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if rotation:
        obj.rotation_euler = rotation
    assign(obj, mat)
    if bevel:
        modifier = obj.modifiers.new("soft_chamfers", "BEVEL")
        modifier.width = bevel
        modifier.segments = 3
        apply_modifiers(obj)
        smooth(obj)
        weighted = obj.modifiers.new("weighted_corner_normals", "WEIGHTED_NORMAL")
        weighted.keep_sharp = True
        apply_modifiers(obj)
    if bone:
        bind(obj, bone)
    return obj


def cylinder(name, a, b, radius, mat, bone=None, vertices=16, radius2=None):
    a, b = Vector(a), Vector(b)
    direction = b - a
    bpy.ops.mesh.primitive_cone_add(
        vertices=vertices,
        radius1=radius,
        radius2=radius if radius2 is None else radius2,
        depth=direction.length,
        location=(a + b) / 2,
    )
    obj = bpy.context.object
    obj.name = name
    obj.rotation_mode = "QUATERNION"
    obj.rotation_quaternion = direction.to_track_quat("Z", "Y")
    assign(obj, mat)
    smooth(obj)
    if bone:
        bind(obj, bone)
    return obj


def torus(name, loc, major, minor, mat, bone=None, rotation=(0, 0, 0), major_segments=20, minor_segments=6):
    bpy.ops.mesh.primitive_torus_add(
        major_radius=major,
        minor_radius=minor,
        major_segments=major_segments,
        minor_segments=minor_segments,
        location=loc,
        rotation=rotation,
    )
    obj = bpy.context.object
    obj.name = name
    assign(obj, mat)
    smooth(obj)
    if bone:
        bind(obj, bone)
    return obj


def tube(name, points, radius, mat, bone=None, sides=8, closed=False, radii=None):
    pts = [Vector(point) for point in points]
    if closed and (pts[0] - pts[-1]).length > 0.00001:
        pts.append(pts[0].copy())
    verts, faces = [], []
    for i, point in enumerate(pts):
        if i == 0:
            tangent = pts[1] - point
        elif i == len(pts) - 1:
            tangent = point - pts[i - 1]
        else:
            tangent = pts[i + 1] - pts[i - 1]
        tangent.normalize()
        reference = Vector((0, 0, 1)) if abs(tangent.z) < 0.92 else Vector((0, 1, 0))
        u = tangent.cross(reference).normalized()
        v = tangent.cross(u).normalized()
        r = radii[i] if radii else radius
        for j in range(sides):
            verts.append(point + r * (u * cos(2 * pi * j / sides) + v * sin(2 * pi * j / sides)))
    for i in range(len(pts) - 1):
        for j in range(sides):
            faces.append((i * sides + j, i * sides + (j + 1) % sides,
                          (i + 1) * sides + (j + 1) % sides, (i + 1) * sides + j))
    if not closed:
        faces.append(tuple(reversed(range(sides))))
        faces.append(tuple((len(pts) - 1) * sides + j for j in range(sides)))
    obj = mesh_obj(name, verts, faces, mat)
    if bone:
        bind(obj, bone)
    return obj


def sleeve(name, centers, radii, upper_bone, forearm_bone, mat):
    """One continuous sleeve surface with two-bone weights around the elbow."""
    pts = [Vector(point) for point in centers]
    radii = list(radii)
    # A short inset shoulder bevel gives a clean cutoff without a spherical cap.
    start_tangent = (pts[1] - pts[0]).normalized()
    pts.insert(0, pts[0] - start_tangent * 0.040)
    radii.insert(0, radii[0] * 0.64)
    sides = 16
    verts, faces = [], []
    previous_u = None
    for i, (point, radius) in enumerate(zip(pts, radii)):
        if i == 0:
            tangent = pts[1] - point
        elif i == len(pts) - 1:
            tangent = point - pts[i - 1]
        else:
            tangent = pts[i + 1] - pts[i - 1]
        tangent.normalize()
        if previous_u is None:
            u = tangent.cross(Vector((1, 0, 0))).normalized()
        else:
            # Parallel transport avoids a 180-degree ring flip when the elbow turns inward.
            u = previous_u - tangent * previous_u.dot(tangent)
            if u.length < 0.001:
                u = tangent.cross(Vector((0, 0, 1)))
            u.normalize()
        v = tangent.cross(u).normalized()
        previous_u = u.copy()
        for j in range(sides):
            angle = 2 * pi * j / sides
            # A subtly oval cross-section keeps the silhouette soft but not inflatable.
            verts.append(point + radius * (u * cos(angle) + 0.94 * v * sin(angle)))
    for i in range(len(pts) - 1):
        for j in range(sides):
            faces.append((i * sides + j, i * sides + (j + 1) % sides,
                          (i + 1) * sides + (j + 1) % sides, (i + 1) * sides + j))
    faces.append(tuple(reversed(range(sides))))
    faces.append(tuple((len(pts) - 1) * sides + j for j in range(sides)))
    obj = mesh_obj(name, verts, faces, mat)
    obj.data.polygons[-1].use_smooth = False
    obj.data.polygons[-2].use_smooth = False
    upper = obj.vertex_groups.new(name=upper_bone)
    forearm = obj.vertex_groups.new(name=forearm_bone)
    chest = obj.vertex_groups.new(name="chest")
    for i in range(len(pts)):
        if i == 0:
            weights = {chest: 0.50, upper: 0.50}
        elif i == 1:
            weights = {chest: 0.25, upper: 0.75}
        elif i == 2:
            weights = {upper: 1.0}
        elif i == 3:
            weights = {upper: 0.78, forearm: 0.22}
        elif i == 4:
            weights = {upper: 0.32, forearm: 0.68}
        else:
            weights = {forearm: 1.0}
        for j in range(sides):
            index = i * sides + j
            for group, weight in weights.items():
                group.add([index], weight, "REPLACE")
    return obj


def join(objects, name):
    objects = [obj for obj in objects if obj and obj.type == "MESH"]
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.object.join()
    obj = bpy.context.object
    obj.name = name
    return obj


def make_rig():
    data = bpy.data.armatures.new("first_person_arms_skeleton")
    rig = bpy.data.objects.new("FP_Arms_Rig", data)
    bpy.context.collection.objects.link(rig)
    bpy.context.view_layer.objects.active = rig
    rig.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    specs = {
        "chest": ((0, 0, -0.03), (0, 0, 0.07), None),
        "upper_arm.L": ((0.185, -0.035, -0.055), (0.285, 0.185, -0.240), "chest"),
        "forearm.L": ((0.285, 0.185, -0.240), (0.215, 0.390, -0.190), "upper_arm.L"),
        "hand.L": ((0.215, 0.390, -0.190), (0.205, 0.555, -0.105), "forearm.L"),
        "upper_arm.R": ((-0.185, -0.035, -0.055), (-0.310, 0.160, -0.290), "chest"),
        "forearm.R": ((-0.310, 0.160, -0.290), (-0.215, 0.365, -0.195), "upper_arm.R"),
        "hand.R": ((-0.215, 0.365, -0.195), (-0.210, 0.475, -0.070), "forearm.R"),
    }
    mallet_base = Vector((-0.210, 0.425, -0.215))
    mallet_direction = Vector((-0.10, 0.16, 1.0)).normalized()
    specs["mallet"] = (mallet_base, mallet_base + mallet_direction * 0.18, "hand.R")
    for name, (head, tail, parent) in specs.items():
        bone = data.edit_bones.new(name)
        bone.head, bone.tail = head, tail
        if parent:
            bone.parent = data.edit_bones[parent]
        if name.startswith("forearm") or name.startswith("hand"):
            bone.use_connect = True
    bpy.ops.object.mode_set(mode="OBJECT")
    rig.show_in_front = True
    data.display_type = "OCTAHEDRAL"
    for bone in rig.pose.bones:
        bone.rotation_mode = "XYZ"
    rig["asset_origin"] = "Upper-chest / shoulder center; attach this rig origin to the first-person camera."
    rig["forward"] = "Blender +Y authored; Godot/glTF -Z after export."
    rig["mallet_usage"] = "Hide held_tent_mallet_mesh when supplying a separate gameplay tool visual."
    return rig, mallet_base, mallet_direction


def make_arms(palette):
    parts = []
    arm_specs = {
        "L": {
            "side": 1,
            "centers": [
                (0.185, -0.035, -0.055),
                (0.240, 0.045, -0.130),
                (0.278, 0.135, -0.210),
                (0.285, 0.185, -0.240),
                (0.275, 0.235, -0.232),
                (0.232, 0.325, -0.205),
                (0.215, 0.390, -0.190),
            ],
            "radii": [0.125, 0.119, 0.107, 0.105, 0.102, 0.089, 0.073],
        },
        "R": {
            "side": -1,
            "centers": [
                (-0.185, -0.035, -0.055),
                (-0.245, 0.025, -0.145),
                (-0.300, 0.105, -0.255),
                (-0.310, 0.160, -0.290),
                (-0.275, 0.210, -0.270),
                (-0.240, 0.300, -0.225),
                (-0.215, 0.365, -0.195),
            ],
            "radii": [0.125, 0.120, 0.108, 0.106, 0.102, 0.089, 0.074],
        },
    }
    for side_name, spec in arm_specs.items():
        s = spec["side"]
        centers = [Vector(point) for point in spec["centers"]]
        radii = spec["radii"]
        upper = "upper_arm." + side_name
        forearm = "forearm." + side_name
        hand = "hand." + side_name
        parts.append(sleeve("sleeve_" + side_name, centers, radii, upper, forearm, palette["teal"]))
        # A reinforced elbow patch reads clearly without adding visual noise to the sleeve.
        elbow = centers[3]
        patch_location = elbow + Vector((s * radii[3] * 0.91, 0.005, 0.005))
        parts.append(uv("elbow_patch_" + side_name, patch_location, (0.018, 0.072, 0.065), palette["elbow"], forearm, 16, 8))
        # Cuff is a separate chunky fabric band with two understated rolled ribs.
        wrist = centers[-1]
        tangent = (centers[-1] - centers[-2]).normalized()
        cuff_a = wrist - tangent * 0.032
        cuff_b = wrist + tangent * 0.025
        parts.append(cylinder("charcoal_cuff_" + side_name, cuff_a, cuff_b, radii[-1] + 0.010,
                              palette["dark"], forearm, 16, radii[-1] + 0.005))
        for offset in (-0.021, 0.014):
            middle = wrist + tangent * offset
            parts.append(cylinder("cuff_rib_" + side_name, middle - tangent * 0.003,
                                  middle + tangent * 0.003, radii[-1] + 0.012,
                                  palette["cuff_rib"], forearm, 16))
        tab_location = wrist + Vector((s * 0.074, -0.012, 0.016))
        parts.append(cube("cuff_tab_" + side_name, tab_location, (0.025, 0.052, 0.016),
                          palette["rust"], forearm, 0.006, (0.10, 0, s * 0.12)))

    # Left hand: open, softly cupped mitten with a clearly separated inward thumb.
    left_rot = (0.24, -0.04, -0.045)
    parts.append(superellipsoid("left_open_mitten", (0.208, 0.492, -0.133),
                                (0.083, 0.113, 0.052), palette["mitten"], "hand.L", left_rot))
    parts.append(tube(
        "left_open_thumb",
        [(0.146, 0.446, -0.132), (0.112, 0.468, -0.103),
         (0.099, 0.502, -0.073), (0.107, 0.532, -0.057)],
        0.04, palette["mitten"], "hand.L", 12,
        radii=[0.043, 0.043, 0.034, 0.014],
    ))
    parts.append(superellipsoid("left_mitten_reinforcement", (0.208, 0.493, -0.080),
                                (0.055, 0.065, 0.006), palette["mitten_light"], "hand.L", left_rot,
                                exponent=0.82, segments=16, rings=8))
    # Simple sewn U-edge, not a texture, so it remains crisp without external maps.
    parts.append(tube(
        "left_mitten_seam",
        [(0.164, 0.450, -0.074), (0.156, 0.495, -0.066),
         (0.172, 0.540, -0.064), (0.208, 0.554, -0.063),
         (0.245, 0.538, -0.066), (0.259, 0.493, -0.075)],
        0.0024, palette["mitten_seam"], "hand.L", 6,
    ))
    parts.append(tube(
        "left_thumb_seam",
        [(0.123, 0.462, -0.071), (0.113, 0.485, -0.054), (0.112, 0.510, -0.043)],
        0.0024, palette["mitten_seam"], "hand.L", 6,
    ))

    # Right hand: closed grip wrapped around the mallet's rubber handle.
    parts.append(superellipsoid("right_gripping_mitten", (-0.210, 0.432, -0.108),
                                (0.088, 0.083, 0.094), palette["mitten"], "hand.R",
                                (-0.08, 0.02, 0.02), exponent=0.72))
    parts.append(superellipsoid("right_knuckle_roll", (-0.210, 0.374, -0.085),
                                (0.078, 0.035, 0.066), palette["mitten_light"], "hand.R",
                                (0.04, 0, 0), exponent=0.75, segments=16, rings=10))
    parts.append(tube(
        "right_wrapped_thumb",
        [(-0.142, 0.431, -0.106), (-0.140, 0.391, -0.065),
         (-0.168, 0.363, -0.036), (-0.215, 0.360, -0.030)],
        0.035, palette["mitten"], "hand.R", 12,
        radii=[0.041, 0.039, 0.032, 0.014],
    ))
    parts.append(tube(
        "right_thumb_seam",
        [(-0.149, 0.379, -0.048), (-0.172, 0.356, -0.025), (-0.202, 0.352, -0.022)],
        0.0022, palette["mitten_seam"], "hand.R", 6,
    ))

    mesh = join(parts, "first_person_arms_mesh")
    mesh["style"] = "Original chunky teal camping sleeves and warm sand mittens; no image textures."
    return mesh


def make_mallet(palette, base, direction):
    """The same dimensions, colors, and construction as the existing tent_mallet kit asset."""
    parts = []
    parts.append(cylinder("wooden_handle", (0, 0, 0.018), (0, 0, 0.315), 0.025,
                          palette["wood"], vertices=12, radius2=0.021))
    parts.append(cylinder("rubber_grip", (0, 0, 0.018), (0, 0, 0.130), 0.029,
                          palette["dark"], vertices=12, radius2=0.026))
    for z in (0.035, 0.058, 0.081, 0.104):
        parts.append(torus("grip_rib", (0, 0, z), 0.028, 0.0035, palette["metal_dark"],
                           major_segments=12, minor_segments=4))
    parts.append(cylinder("head_socket", (0, 0, 0.275), (0, 0, 0.342), 0.031,
                          palette["metal_dark"], vertices=12))
    parts.append(cylinder("rubber_mallet_head", (-0.095, 0, 0.338), (0.095, 0, 0.338), 0.057,
                          palette["dark"], vertices=16))
    for side in (-1, 1):
        parts.append(cylinder("striking_face", (side * 0.094, 0, 0.338), (side * 0.103, 0, 0.338),
                              0.050, palette["metal_dark"], vertices=16))
        parts.append(torus("head_end_rim", (side * 0.102, 0, 0.338), 0.043, 0.004,
                           palette["dark"], rotation=(0, pi / 2, 0), major_segments=16, minor_segments=5))
    lanyard = []
    for i in range(25):
        angle = 2 * pi * i / 24
        lanyard.append((0.032 * cos(angle), -0.008 - 0.045 * sin(angle), 0.024 + 0.018 * sin(angle)))
    parts.append(tube("wrist_lanyard", lanyard, 0.0035, palette["cream"], sides=6, closed=True))
    mesh = join(parts, "held_tent_mallet_mesh")
    rest_transform = Matrix.Translation(base) @ direction.to_track_quat("Z", "Y").to_matrix().to_4x4()
    mesh.matrix_world = rest_transform @ mesh.matrix_world
    bind(mesh, "mallet")
    mesh["source_visual"] = "Matches assets/models/tent_mallet.glb; held grip aligned to right mitten."
    mesh["optional_visual"] = True
    return mesh


def skin_to_rig(obj, rig):
    obj.parent = rig
    modifier = obj.modifiers.new("first_person_deformation", "ARMATURE")
    modifier.object = rig
    modifier.use_deform_preserve_volume = True


def make_animations(rig):
    bpy.context.view_layer.objects.active = rig
    rig.animation_data_create()
    durations = {"idle": 96, "grab": 32, "hammer": 40}

    def key(name, frame, rotation=(0, 0, 0), location=None):
        pose_bone = rig.pose.bones[name]
        pose_bone.rotation_euler = rotation
        pose_bone.keyframe_insert(data_path="rotation_euler", frame=frame, group=name)
        if location is not None:
            pose_bone.location = location
            pose_bone.keyframe_insert(data_path="location", frame=frame, group=name)

    def begin(name):
        rig.animation_data.action = None
        for pose_bone in rig.pose.bones:
            pose_bone.rotation_euler = (0, 0, 0)
            pose_bone.location = (0, 0, 0)
        action = bpy.data.actions.new(name)
        action.use_fake_user = True
        rig.animation_data.action = action
        return action

    def finish(name, action):
        action["loop"] = name == "idle"
        action["frames"] = durations[name] + 1
        track = rig.animation_data.nla_tracks.new()
        track.name = name
        strip = track.strips.new(name, 1, action)
        strip.name = name
        track.mute = True
        rig.animation_data.action = None

    action = begin("idle")
    for frame, t in ((1, 0), (25, 0.25), (49, 0.5), (73, 0.75), (97, 1)):
        wave = 2 * pi * t
        key("chest", frame, (0.007 * sin(wave), 0.004 * sin(wave + 0.4), 0.005 * sin(wave)),
            (0, 0.003 * sin(wave), 0.002 * sin(wave)))
        key("upper_arm.L", frame, (0.018 * sin(wave), 0.008 * sin(wave + 0.6), 0.009 * sin(wave)))
        key("forearm.L", frame, (0.022 * sin(wave + 0.5), 0, 0.008 * sin(wave)))
        key("hand.L", frame, (0.018 * sin(wave + 0.9), 0.008 * sin(wave), 0))
        key("upper_arm.R", frame, (-0.014 * sin(wave), -0.006 * sin(wave + 0.6), -0.007 * sin(wave)))
        key("forearm.R", frame, (-0.016 * sin(wave + 0.5), 0, -0.006 * sin(wave)))
        key("hand.R", frame, (-0.012 * sin(wave + 0.9), -0.006 * sin(wave), 0))
    finish("idle", action)

    action = begin("grab")
    for frame, reach in ((1, 0), (9, 0.35), (17, 1), (25, 1), (33, 0)):
        key("chest", frame, (-0.025 * reach, 0, 0.012 * reach), (0, -0.009 * reach, 0))
        key("upper_arm.L", frame, (0.16 * reach, 0.025 * reach, 0.07 * reach))
        key("forearm.L", frame, (0.20 * reach, 0, -0.025 * reach), (0, 0.050 * reach, 0))
        key("hand.L", frame, (-0.10 * reach, -0.05 * reach, -0.04 * reach))
        key("upper_arm.R", frame, (0.055 * reach, 0, -0.025 * reach))
        key("forearm.R", frame, (0.06 * reach, 0, 0))
        key("hand.R", frame, (0.03 * reach, 0, 0))
    finish("grab", action)

    action = begin("hammer")
    # Camera-safe anticipation, lift, strike, follow-through, and exact rest recovery.
    hammer_keys = (
        (1, 0.00, 0.00, 0.00, 0.00),
        (9, -0.10, -0.06, -0.04, -0.01),
        (17, 0.36, -0.14, -0.10, -0.025),
        (23, -0.16, 0.13, 0.16, 0.025),
        (29, -0.19, 0.15, 0.17, 0.030),
        (41, 0.00, 0.00, 0.00, 0.00),
    )
    for frame, upper_angle, fore_angle, hand_angle, chest_angle in hammer_keys:
        key("chest", frame, (chest_angle, 0, -chest_angle * 0.5))
        key("upper_arm.R", frame, (upper_angle, upper_angle * 0.04, -upper_angle * 0.08))
        key("forearm.R", frame, (fore_angle, 0, fore_angle * 0.04))
        key("hand.R", frame, (hand_angle, 0, -hand_angle * 0.05))
        key("upper_arm.L", frame, (0.04 * abs(upper_angle), 0, 0.02 * abs(upper_angle)))
        key("forearm.L", frame, (0.03 * abs(upper_angle), 0, 0), (0, 0, 0))
    finish("hammer", action)
    return list(durations)


def studio():
    scene = bpy.context.scene
    target = Vector((0, 0.92, -0.06))
    bpy.ops.object.camera_add(location=(0, -0.08, 0.04))
    camera = bpy.context.object
    camera.name = "preview_camera_first_person"
    camera.rotation_euler = (target - camera.location).to_track_quat("-Z", "Y").to_euler()
    camera.data.lens = 25
    scene.camera = camera

    def area(name, location, energy, size, tint):
        bpy.ops.object.light_add(type="AREA", location=location)
        light = bpy.context.object
        light.name = name
        light.data.energy = energy
        light.data.shape = "DISK"
        light.data.size = size
        light.data.color = tint
        light.rotation_euler = (target - light.location).to_track_quat("-Z", "Y").to_euler()

    area("preview_key_light", (1.4, 0.3, 1.8), 330, 2.4, (1.0, 0.84, 0.68))
    area("preview_fill_light", (-1.2, -0.2, 0.8), 210, 2.0, (0.68, 0.83, 1.0))
    area("preview_rim_light", (0.0, 1.3, 1.0), 260, 1.8, (1.0, 0.91, 0.74))
    scene.world.use_nodes = True
    background = scene.world.node_tree.nodes.get("Background")
    background.inputs["Color"].default_value = (0.055, 0.075, 0.085, 1)
    background.inputs["Strength"].default_value = 0.35
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 48
    scene.cycles.use_denoising = True
    scene.render.resolution_x = 1200
    scene.render.resolution_y = 900
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.film_transparent = False
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"


def export_asset(rig, arms, mallet, animations):
    scene = bpy.context.scene
    scene.frame_start = 1
    scene.frame_end = 97
    scene.frame_set(1)
    scene["asset_name"] = "first_person_arms"
    scene["asset_authoring"] = "Original procedural low-poly artwork for Pitch Please"
    scene["forward_convention"] = "Blender +Y front; glTF/Godot -Z front; meters; Z-up authored / Y-up exported"
    scene["origin_convention"] = "Upper-chest shoulder center at (0,0,0), suitable for first-person camera attachment"
    studio()
    bpy.ops.object.select_all(action="DESELECT")
    for obj in (rig, arms, mallet):
        obj.select_set(True)
    bpy.context.view_layer.objects.active = rig
    meshes = (arms, mallet)
    triangles = 0
    vertices = 0
    depsgraph = bpy.context.evaluated_depsgraph_get()
    for obj in meshes:
        evaluated = obj.evaluated_get(depsgraph)
        mesh = evaluated.to_mesh()
        triangles += sum(max(0, len(polygon.vertices) - 2) for polygon in mesh.polygons)
        vertices += len(mesh.vertices)
        evaluated.to_mesh_clear()
    manifest_path = os.path.join(BLEND_DIR, "asset_manifest.json")
    with open(manifest_path) as handle:
        manifest = json.load(handle)
    manifest["first_person_arms"] = {
        "animations": animations,
        "mesh_objects": 2,
        "triangles": triangles,
        "vertices": vertices,
    }
    with open(manifest_path, "w") as handle:
        json.dump(manifest, handle, indent=2, sort_keys=True)
        handle.write("\n")
    blend_path = os.path.join(BLEND_DIR, "first_person_arms.blend")
    glb_path = os.path.join(MODEL_DIR, "first_person_arms.glb")
    bpy.ops.wm.save_as_mainfile(filepath=blend_path)
    bpy.ops.export_scene.gltf(
        filepath=glb_path,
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
        export_animations=True,
        export_animation_mode="NLA_TRACKS",
        export_frame_range=False,
        export_force_sampling=True,
        export_anim_slide_to_zero=True,
        export_frame_step=1,
        export_optimize_animation_size=True,
    )
    print("ARMS_EXPORTED", {"triangles": triangles, "vertices": vertices, "animations": animations}, flush=True)
    scene.render.filepath = PREVIEW_PATH
    bpy.ops.render.render(write_still=True)
    print("ARMS_PREVIEW", PREVIEW_PATH, flush=True)


def main():
    reset()
    palette = {
        "teal": material("fabric_deep_teal", "#397E7B", 0.88),
        "teal_light": material("fabric_seam_teal", "#73AAA0", 0.90),
        "elbow": material("fabric_reinforced_teal", "#2F6868", 0.92),
        "rust": material("fabric_camp_rust", "#C9613D", 0.88),
        "dark": material("rubber_charcoal", "#252C2D", 0.92),
        "cuff_rib": material("fabric_cuff_rib", "#3B494B", 0.94),
        "mitten": material("mittens_warm_sand", "#DDA477", 0.90),
        "mitten_light": material("mittens_reinforced_palm", "#E5B488", 0.92),
        "mitten_seam": material("mittens_stitched_seam", "#A96F50", 0.94),
        "metal_dark": material("metal_graphite", "#3B494B", 0.48, 0.65),
        "cream": material("canvas_warm_cream", "#E8D9B8", 0.88),
        "wood": material("wood_honey", "#A97142", 0.88),
    }
    rig, mallet_base, mallet_direction = make_rig()
    arms = make_arms(palette)
    mallet = make_mallet(palette, mallet_base, mallet_direction)
    skin_to_rig(arms, rig)
    skin_to_rig(mallet, rig)
    animations = make_animations(rig)
    export_asset(rig, arms, mallet, animations)


if __name__ == "__main__":
    main()
