"""Pitch Please original asset kit. Run with Blender 5.2 in background mode."""
import bpy
import math
import os
import json
import random
from mathutils import Vector, Euler
from math import sin, cos, pi

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
BLEND_DIR = os.path.join(ROOT, "assets", "blender")
MODEL_DIR = os.path.join(ROOT, "assets", "models")
os.makedirs(BLEND_DIR, exist_ok=True)
os.makedirs(MODEL_DIR, exist_ok=True)
random.seed(19)
MANIFEST = {}


def linear(v):
    return v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4


def color(hex_value):
    h = hex_value.lstrip('#')
    return tuple(linear(int(h[i:i+2], 16) / 255.0) for i in (0, 2, 4)) + (1.0,)


def material(name, hex_value, roughness=0.75, metallic=0.0, emission=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    c = color(hex_value)
    m.diffuse_color = c
    bsdf = m.node_tree.nodes.get('Principled BSDF')
    bsdf.inputs['Base Color'].default_value = c
    bsdf.inputs['Roughness'].default_value = roughness
    bsdf.inputs['Metallic'].default_value = metallic
    if emission:
        bsdf.inputs['Emission Color'].default_value = c
        bsdf.inputs['Emission Strength'].default_value = emission
    return m


def reset(name):
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.object.delete(use_global=False)
    for block in list(bpy.data.collections):
        bpy.data.collections.remove(block)
    base = bpy.data.collections.new(name)
    bpy.context.scene.collection.children.link(base)
    bpy.context.view_layer.active_layer_collection = bpy.context.view_layer.layer_collection.children[base.name]
    bpy.context.scene.unit_settings.system = 'METRIC'
    bpy.context.scene.unit_settings.scale_length = 1.0
    bpy.context.scene.render.fps = 24
    bpy.context.scene.world.color = (0.08, 0.08, 0.08)
    return base


def link(obj):
    return obj


def assign(obj, mat):
    obj.data.materials.append(mat)
    return obj


def smooth(obj):
    if obj.type == 'MESH':
        for p in obj.data.polygons:
            p.use_smooth = True
    return obj


def apply_modifiers(obj):
    bpy.context.view_layer.objects.active = obj
    for mod in list(obj.modifiers):
        bpy.ops.object.modifier_apply(modifier=mod.name)
    return obj


def cube(name, loc, scale, mat, bevel=0.0, rotation=None):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc)
    o = bpy.context.object
    o.name = name
    o.dimensions = scale
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if rotation:
        o.rotation_euler = rotation
    assign(o, mat)
    if bevel:
        mod = o.modifiers.new('soft_chamfers', 'BEVEL')
        mod.width = bevel
        mod.segments = 2
        mod.affect = 'EDGES'
        apply_modifiers(o)
    return o


def uv(name, loc, scale, mat, segments=16, rings=8):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segments, ring_count=rings, radius=1, location=loc)
    o = bpy.context.object
    o.name = name
    o.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    assign(o, mat)
    smooth(o)
    return o


def ico(name, loc, scale, mat, subdivisions=1):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=subdivisions, radius=1, location=loc)
    o = bpy.context.object
    o.name = name
    o.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    assign(o, mat)
    return o


def cylinder(name, a, b, radius, mat, vertices=12, radius2=None):
    a, b = Vector(a), Vector(b)
    d = b - a
    mid = (a + b) / 2
    bpy.ops.mesh.primitive_cone_add(vertices=vertices, radius1=radius,
                                   radius2=radius if radius2 is None else radius2,
                                   depth=d.length, location=mid)
    o = bpy.context.object
    o.name = name
    o.rotation_mode = 'QUATERNION'
    o.rotation_quaternion = d.to_track_quat('Z', 'Y')
    assign(o, mat)
    smooth(o)
    return o


def torus(name, loc, major, minor, mat, rotation=(0, 0, 0), major_segments=20, minor_segments=6):
    bpy.ops.mesh.primitive_torus_add(major_radius=major, minor_radius=minor,
                                    major_segments=major_segments, minor_segments=minor_segments,
                                    location=loc, rotation=rotation)
    o = bpy.context.object
    o.name = name
    assign(o, mat)
    smooth(o)
    return o


def mesh_obj(name, verts, faces, mats, indices=None, do_smooth=False):
    me = bpy.data.meshes.new(name + '_mesh')
    me.from_pydata(verts, [], faces)
    me.update()
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    for m in mats:
        me.materials.append(m)
    for i, p in enumerate(me.polygons):
        p.use_smooth = do_smooth
        if indices:
            p.material_index = indices[i]
    return o


def tube(name, points, radius, mat, sides=8, closed=False):
    pts = [Vector(p) for p in points]
    if closed and (pts[0] - pts[-1]).length > 0.00001:
        pts.append(pts[0].copy())
    verts, faces = [], []
    for i, p in enumerate(pts):
        if i == 0:
            tangent = pts[1] - p
        elif i == len(pts)-1:
            tangent = p - pts[i-1]
        else:
            tangent = pts[i+1] - pts[i-1]
        tangent.normalize()
        ref = Vector((0, 0, 1)) if abs(tangent.z) < 0.92 else Vector((0, 1, 0))
        u = tangent.cross(ref).normalized()
        v = tangent.cross(u).normalized()
        for j in range(sides):
            verts.append(p + radius * (u*cos(2*pi*j/sides) + v*sin(2*pi*j/sides)))
    for i in range(len(pts)-1):
        for j in range(sides):
            faces.append((i*sides+j, i*sides+(j+1)%sides,
                          (i+1)*sides+(j+1)%sides, (i+1)*sides+j))
    faces.append(tuple(reversed(range(sides))))
    faces.append(tuple((len(pts)-1)*sides+j for j in range(sides)))
    return mesh_obj(name, verts, faces, [mat], do_smooth=True)


def join(objects, name):
    objects = [o for o in objects if o and o.type == 'MESH']
    if not objects:
        return None
    bpy.ops.object.select_all(action='DESELECT')
    for o in objects:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.object.join()
    o = bpy.context.object
    o.name = name
    return o


def asset_objects():
    return [o for o in bpy.context.scene.objects if o.type in {'MESH', 'ARMATURE', 'EMPTY'}]


def studio(asset_name, target, camera_loc):
    # Presentation helpers stay in the source file but are excluded from the GLB.
    bpy.ops.object.camera_add(location=camera_loc)
    cam = bpy.context.object
    cam.name = 'preview_camera'
    cam.rotation_euler = (Vector(target)-cam.location).to_track_quat('-Z', 'Y').to_euler()
    cam.data.lens = 55
    bpy.context.scene.camera = cam
    bpy.ops.object.light_add(type='AREA', location=(2.5, 3.5, 5))
    key = bpy.context.object
    key.name = 'preview_key_light'
    key.data.energy = 550
    key.data.shape = 'DISK'
    key.data.size = 4
    key.rotation_euler = (Vector(target)-key.location).to_track_quat('-Z', 'Y').to_euler()
    bpy.ops.object.light_add(type='AREA', location=(-3, 1, 2.5))
    fill = bpy.context.object
    fill.name = 'preview_fill_light'
    fill.data.energy = 250
    fill.data.size = 3
    fill.rotation_euler = (Vector(target)-fill.location).to_track_quat('-Z', 'Y').to_euler()


def export_asset(name, target, camera_loc, animations=False):
    scene = bpy.context.scene
    scene.frame_start = 1
    scene.frame_end = 96 if animations else 1
    scene['asset_name'] = name
    scene['asset_authoring'] = 'Original procedural low-poly artwork for Pitch Please'
    scene['forward_convention'] = 'Blender +Y front; glTF -Z front; meters; Z-up authored / Y-up exported'
    studio(name, target, camera_loc)
    bpy.ops.object.select_all(action='DESELECT')
    for o in asset_objects():
        o.select_set(True)
    meshes = [o for o in asset_objects() if o.type == 'MESH']
    triangles = 0
    vertices = 0
    dg = bpy.context.evaluated_depsgraph_get()
    for o in meshes:
        ev = o.evaluated_get(dg)
        me = ev.to_mesh()
        triangles += sum(max(0, len(p.vertices)-2) for p in me.polygons)
        vertices += len(me.vertices)
        ev.to_mesh_clear()
    MANIFEST[name] = {'triangles': triangles, 'vertices': vertices,
                      'animations': MANIFEST.get(name, {}).get('animations', []),
                      'mesh_objects': len(meshes)}
    blend_path = os.path.join(BLEND_DIR, name + '.blend')
    glb_path = os.path.join(MODEL_DIR, name + '.glb')
    bpy.ops.wm.save_as_mainfile(filepath=blend_path)
    kwargs = dict(filepath=glb_path, export_format='GLB', use_selection=True,
                  export_apply=True, export_yup=True, export_texcoords=False,
                  export_normals=True, export_materials='EXPORT', export_extras=True,
                  export_cameras=False, export_lights=False)
    if animations:
        kwargs.update(export_animations=True, export_animation_mode='NLA_TRACKS',
                      export_frame_range=False, export_force_sampling=True,
                      export_anim_slide_to_zero=True, export_frame_step=1,
                      export_optimize_animation_size=True)
    else:
        kwargs.update(export_animations=False)
    bpy.ops.export_scene.gltf(**kwargs)
    print('ASSET_EXPORTED', name, MANIFEST[name], flush=True)


def make_palette():
    return {
        'teal': material('fabric_deep_teal', '#397E7B'),
        'teal_light': material('fabric_seam_teal', '#73AAA0'),
        'rust': material('fabric_camp_rust', '#C9613D'),
        'ochre': material('fabric_tent_ochre', '#D8A348'),
        'ochre_light': material('fabric_sunlit_gold', '#F0C66B'),
        'olive': material('fabric_trail_olive', '#657452'),
        'dark': material('rubber_charcoal', '#252C2D', 0.92),
        'metal': material('metal_brushed_pewter', '#899594', 0.42, 0.72),
        'metal_dark': material('metal_graphite', '#3B494B', 0.48, 0.65),
        'cream': material('canvas_warm_cream', '#E8D9B8'),
        'wood': material('wood_honey', '#A97142', 0.88),
        'wood_light': material('wood_cut_end', '#D6A86A', 0.9),
        'bark': material('bark_warm_brown', '#614735', 0.95),
        'skin': material('skin_warm_peach', '#DDA477', 0.82),
        'hair': material('hair_chestnut', '#51362C', 0.9),
        'white': material('eye_warm_white', '#F5EBD9', 0.7),
        'black': material('eye_ink', '#182224', 0.72),
        'pine': material('needles_forest', '#2F6652'),
        'pine_light': material('needles_sunlit', '#467B59'),
        'pine_dark': material('needles_shadow', '#244D44'),
        'stone': material('stone_granite', '#777C75'),
        'stone_light': material('stone_sunlit', '#92968A'),
        'stone_dark': material('stone_shadow', '#595F5B'),
        'moss': material('moss_sage', '#71855A'),
        'ash': material('ash_soft_gray', '#4B504C'),
        'ember': material('charred_wood', '#332E2A'),
    }


# --- Camper -----------------------------------------------------------------
def bind(obj, bone):
    vg = obj.vertex_groups.new(name=bone)
    vg.add(list(range(len(obj.data.vertices))), 1.0, 'REPLACE')
    return obj


def ring_body(name, rings, mat, bone, sides=12):
    # rings: center z, half width, half depth
    verts = []
    for z, w, d in rings:
        for i in range(sides):
            a = 2*pi*i/sides
            verts.append((w*cos(a), d*sin(a), z))
    faces = []
    for j in range(len(rings)-1):
        for i in range(sides):
            faces.append((j*sides+i, j*sides+(i+1)%sides,
                          (j+1)*sides+(i+1)%sides, (j+1)*sides+i))
    faces.extend([tuple(reversed(range(sides))), tuple((len(rings)-1)*sides+i for i in range(sides))])
    return bind(mesh_obj(name, verts, faces, [mat], do_smooth=True), bone)


def make_rig(p):
    data = bpy.data.armatures.new('camper_skeleton')
    rig = bpy.data.objects.new('camper_rig', data)
    bpy.context.collection.objects.link(rig)
    bpy.context.view_layer.objects.active = rig
    rig.select_set(True)
    bpy.ops.object.mode_set(mode='EDIT')
    specs = {
        'root': ((0,0,0), (0,0,.20), None),
        'pelvis': ((0,0,.82), (0,0,.97), 'root'),
        'spine': ((0,0,.97), (0,0,1.22), 'pelvis'),
        'chest': ((0,0,1.22), (0,0,1.43), 'spine'),
        'neck': ((0,0,1.43), (0,0,1.51), 'chest'),
        'head': ((0,0,1.51), (0,0,1.80), 'neck'),
    }
    for side, s in [('l',1), ('r',-1)]:
        specs['clavicle_'+side] = ((s*.10,0,1.39),(s*.34,0,1.39),'chest')
        specs['upper_arm_'+side] = ((s*.34,0,1.39),(s*.49,0,1.10),'clavicle_'+side)
        specs['forearm_'+side] = ((s*.49,0,1.10),(s*.47,.015,.83),'upper_arm_'+side)
        specs['hand_'+side] = ((s*.47,.015,.83),(s*.46,.055,.68),'forearm_'+side)
        specs['thigh_'+side] = ((s*.18,0,.87),(s*.19,0,.49),'pelvis')
        specs['shin_'+side] = ((s*.19,0,.49),(s*.19,0,.15),'thigh_'+side)
        specs['foot_'+side] = ((s*.19,0,.15),(s*.19,.25,.09),'shin_'+side)
    for name, (head, tail, parent) in specs.items():
        b = data.edit_bones.new(name)
        b.head, b.tail = head, tail
        if parent:
            b.parent = data.edit_bones[parent]
    bpy.ops.object.mode_set(mode='OBJECT')
    rig.show_in_front = True
    data.display_type = 'OCTAHEDRAL'
    for b in rig.pose.bones:
        b.rotation_mode = 'XYZ'
    return rig


def make_camper(p):
    reset('camper')
    jacket = [p['teal'],
              material('variant_rust', '#B9573E'),
              material('variant_mustard', '#C99A3E'),
              material('variant_plum', '#775A78')]
    rig = make_rig(p)
    parts = []
    parts.append(ring_body('jacket_body', [(.91,.25,.16),(.98,.30,.19),(1.20,.34,.20),
                                          (1.38,.32,.18),(1.44,.20,.14)], jacket[0], 'chest'))
    parts.append(ring_body('jacket_hem', [(.90,.255,.165),(.96,.29,.18)], p['dark'], 'pelvis'))
    # Zipper, pockets, collar and scarf are intentionally chunky and readable.
    parts.append(bind(cube('jacket_zipper',(0,.203,1.18),(.023,.018,.40),p['cream'],.007),'chest'))
    for s in (-1,1):
        parts.append(bind(cube('jacket_pocket', (s*.19,.185,1.08),(.17,.035,.12),jacket[0],.025,
                               (0,0,s*.10)),'chest'))
        parts.append(bind(cube('pocket_flap', (s*.19,.211,1.13),(.18,.018,.035),p['teal_light'],.009),'chest'))
    parts.append(bind(torus('scarf_wrap',(0,0,1.455),.165,.047,p['rust'],major_segments=16),'neck'))
    parts.append(bind(cube('scarf_tail',(-.13,.18,1.34),(.095,.035,.25),p['rust'],.02,(0,.15,-.12)),'chest'))
    # Head and expressive face, looking down Blender +Y.
    parts.append(bind(uv('head_shape',(0,.005,1.655),(.245,.213,.255),p['skin'],20,12),'head'))
    for s in (-1,1):
        parts.append(bind(uv('ear',(s*.241,0,1.65),(.047,.038,.066),p['skin'],12,8),'head'))
        parts.append(bind(uv('eye_white',(s*.087,.202,1.69),(.051,.023,.061),p['white'],12,8),'head'))
        parts.append(bind(uv('eye_pupil',(s*.087,.224,1.69),(.022,.012,.035),p['black'],12,8),'head'))
        parts.append(bind(cube('eyebrow',(s*.088,.208,1.775),(.084,.024,.021),p['hair'],.008,
                               (0,s*.08,s*.06)),'head'))
        parts.append(bind(uv('hair_sideburn',(s*.205,.055,1.71),(.055,.12,.105),p['hair'],12,8),'head'))
    parts.append(bind(uv('nose',(0,.229,1.625),(.047,.056,.047),p['skin'],12,8),'head'))
    parts.append(bind(tube('smile',[(-.055,.207,1.565),(0,.221,1.55),(.055,.207,1.565)],.009,p['hair'],6),'head'))
    # Beanie has a broad folded band, faceted crown, and small top button.
    parts.append(bind(uv('beanie_crown',(0,-.008,1.84),(.25,.22,.17),p['rust'],16,8),'head'))
    parts.append(bind(torus('beanie_fold',(0,0,1.775),.205,.055,p['rust'],major_segments=20),'head'))
    parts.append(bind(uv('beanie_button',(0,-.01,2.002),(.035,.035,.026),p['ochre_light'],10,6),'head'))
    for i in range(12):
        a=2*pi*i/12
        parts.append(bind(cylinder('beanie_rib',( .218*cos(a),.218*sin(a),1.755),
                                   (.225*cos(a),.225*sin(a),1.80),.009,p['ochre'],6),'head'))
    # Arms and mittens.
    for side,s in [('l',1),('r',-1)]:
        shoulder=(s*.34,0,1.39); elbow=(s*.49,0,1.10); wrist=(s*.47,.015,.83)
        parts.append(bind(uv('shoulder_'+side,shoulder,(.13,.13,.13),jacket[0]),'upper_arm_'+side))
        parts.append(bind(cylinder('upper_sleeve_'+side,shoulder,elbow,.115,jacket[0],12,.095),'upper_arm_'+side))
        parts.append(bind(uv('elbow_'+side,elbow,(.10,.10,.10),jacket[0]),'forearm_'+side))
        parts.append(bind(cylinder('lower_sleeve_'+side,elbow,wrist,.095,jacket[0],12,.072),'forearm_'+side))
        parts.append(bind(cylinder('cuff_'+side,(s*.472,.012,.86),(s*.464,.025,.79),.079,p['dark'],12),'forearm_'+side))
        parts.append(bind(uv('mitten_'+side,(s*.46,.035,.745),(.087,.071,.115),p['skin'],12,8),'hand_'+side))
        parts.append(bind(uv('thumb_'+side,(s*.39,.065,.76),(.04,.045,.065),p['skin'],10,6),'hand_'+side))
        # Trouser legs and oversized trail boots.
        hip=(s*.18,0,.87); knee=(s*.19,0,.49); ankle=(s*.19,0,.15)
        parts.append(bind(uv('hip_'+side,hip,(.145,.145,.14),p['olive']),'thigh_'+side))
        parts.append(bind(cylinder('thigh_'+side,hip,knee,.14,p['olive'],12,.115),'thigh_'+side))
        parts.append(bind(uv('knee_'+side,knee,(.118,.12,.115),p['olive']),'shin_'+side))
        parts.append(bind(cylinder('shin_'+side,knee,ankle,.115,p['olive'],12,.083),'shin_'+side))
        parts.append(bind(cube('boot_'+side,(s*.19,.075,.115),(.235,.40,.19),p['bark'],.045),'foot_'+side))
        parts.append(bind(cube('boot_sole_'+side,(s*.19,.085,.045),(.25,.415,.07),p['dark'],.025),'foot_'+side))
        parts.append(bind(cube('boot_toe_'+side,(s*.19,.235,.145),(.21,.12,.10),p['wood'],.035),'foot_'+side))
        for z in (.135,.175):
            parts.append(bind(cube('boot_lace_'+side,(s*.19,.19,z),(.13,.018,.012),p['cream'],.004),'foot_'+side))
    # A small enamel camp badge gives the chest a strong focal point.
    badge=bind(cylinder('camp_badge',(-.16,.191,1.30),(-.16,.213,1.30),.043,p['ochre_light'],12),'chest')
    parts.append(badge)
    mesh=join(parts,'camper_mesh')
    for m in jacket[1:]:
        mesh.data.materials.append(m)
    mesh['color_variants']='fabric_deep_teal, variant_rust, variant_mustard, variant_plum'
    mesh['variant_instructions']='Duplicate the jacket material slot or assign variant materials to jacket faces in Godot.'
    mod=mesh.modifiers.new('camper_skin','ARMATURE')
    mod.object=rig
    mod.use_deform_preserve_volume=True
    mesh.parent=rig
    make_camper_animations(rig)
    export_asset('camper',(0,0,1.0),(3.2,4.5,2.6),True)


def make_camper_animations(rig):
    bpy.context.view_layer.objects.active=rig
    rig.animation_data_create()
    durations={'idle':96,'walk':32,'run':24,'jump':48,'grab':32,'hammer':40,'lift':48,'stumble':48}

    def key(name,f,rot=(0,0,0),loc=None):
        pb=rig.pose.bones[name]
        pb.rotation_euler=rot
        pb.keyframe_insert(data_path='rotation_euler',frame=f,group=name)
        if loc is not None:
            pb.location=loc
            pb.keyframe_insert(data_path='location',frame=f,group=name)

    def begin(name):
        rig.animation_data.action=None
        for pb in rig.pose.bones:
            pb.rotation_euler=(0,0,0)
            pb.location=(0,0,0)
        a=bpy.data.actions.new(name)
        a.use_fake_user=True
        rig.animation_data.action=a
        return a

    def finish(name,a):
        a['loop']=name in {'idle','walk','run'}
        a['frames']=durations[name]+1
        track=rig.animation_data.nla_tracks.new()
        track.name=name
        strip=track.strips.new(name,1,a)
        strip.name=name
        track.mute=True
        rig.animation_data.action=None

    a=begin('idle')
    for f,t in [(1,0),(25,.25),(49,.5),(73,.75),(97,1)]:
        w=2*pi*t
        key('pelvis',f,(0,0,.008*sin(w)),(0,.009*sin(w),0))
        key('chest',f,(.012*sin(w),0,.012*sin(w)))
        key('head',f,(.015*sin(w+.4),.02*sin(w*.5),0))
        key('upper_arm_l',f,(.025*sin(w),0,.018))
        key('upper_arm_r',f,(-.025*sin(w),0,-.018))
    finish('idle',a)

    for name,period,stride,arm,bob in [('walk',32,.48,.36,.025),('run',24,.78,.62,.047)]:
        a=begin(name)
        for f in range(1,period+2,4 if name=='walk' else 3):
            t=(f-1)/period; w=2*pi*t
            key('pelvis',f,(0,0,.035*sin(w*2)),(0,bob*abs(cos(w)),0))
            key('chest',f,(-.06 if name=='run' else .015, .06*sin(w),.045*sin(w)))
            key('head',f,(.03 if name=='run' else 0,-.03*sin(w),-.025*sin(w)))
            for side,sgn in [('l',1),('r',-1)]:
                phase=w if side=='l' else w+pi
                key('thigh_'+side,f,(stride*sin(phase),0,0))
                key('shin_'+side,f,(max(0,-sin(phase))*(.75 if name=='run' else .48),0,0))
                key('foot_'+side,f,(-.18*sin(phase),0,0))
                key('upper_arm_'+side,f,(-arm*sin(phase),0,sgn*.06))
                key('forearm_'+side,f,(-.25-max(0,sin(phase))*.3,0,0))
        finish(name,a)

    a=begin('jump')
    jump_keys=[(1,0,.15,.15),(9,-.16,.65,.8),(15,.10,-.35,-.15),(27,.16,-.15,.25),(37,-.10,.5,.7),(49,0,.15,.15)]
    for f,bob,leg,arm in jump_keys:
        key('pelvis',f,loc=(0,bob,0))
        key('chest',f,(-bob*.3,0,0))
        for side in ('l','r'):
            key('thigh_'+side,f,(leg,0,0))
            key('shin_'+side,f,(max(0,leg)*.8,0,0))
            key('foot_'+side,f,(-leg*.25,0,0))
            key('upper_arm_'+side,f,(arm,0,.15 if side=='l' else -.15))
            key('forearm_'+side,f,(-.3,0,0))
        key('head',f,(bob*.2,0,0))
    finish('jump',a)

    a=begin('grab')
    for f,reach in [(1,0),(9,.35),(17,1),(25,1),(33,0)]:
        key('chest',f,(-.14*reach,0,0))
        key('head',f,(-.12*reach,0,0))
        for side in ('l','r'):
            key('upper_arm_'+side,f,(-1.05*reach,0,.18*reach if side=='l' else -.18*reach))
            key('forearm_'+side,f,(-.32*reach,0,0))
            key('hand_'+side,f,(.22*reach,0,0))
        key('pelvis',f,loc=(0,-.035*reach,0))
    finish('grab',a)

    a=begin('hammer')
    for f,swing in [(1,0),(9,-.25),(17,-1),(23,.75),(29,.85),(41,0)]:
        key('chest',f,(-.12+.20*max(0,swing),0,-.12))
        key('head',f,(-.15*max(0,swing),0,-.12))
        key('upper_arm_r',f,(-1.65*swing,0,-.20))
        key('forearm_r',f,(-.75*abs(swing),0,0))
        key('hand_r',f,(.35*swing,0,0))
        key('upper_arm_l',f,(-.55,0,.12))
        key('forearm_l',f,(-.35,0,0))
        key('thigh_l',f,(.12,0,0)); key('thigh_r',f,(-.10,0,0))
    finish('hammer',a)

    a=begin('lift')
    for f,amount in [(1,0),(9,.15),(17,1),(33,1),(41,.3),(49,0)]:
        key('pelvis',f,loc=(0,-.10*sin(amount*pi),0))
        key('chest',f,(-.28*amount,0,0))
        key('head',f,(.15*amount,0,0))
        for side in ('l','r'):
            key('upper_arm_'+side,f,(-1.15*amount,0,.22 if side=='l' else -.22))
            key('forearm_'+side,f,(-.70*amount,0,0))
            key('thigh_'+side,f,(.48*sin(amount*pi),0,0))
            key('shin_'+side,f,(-.70*sin(amount*pi),0,0))
    finish('lift',a)

    a=begin('stumble')
    for f,t in [(1,0),(7,.15),(15,.35),(23,.6),(31,.8),(39,.92),(49,1)]:
        w=2*pi*t
        fade=sin(pi*t)
        key('pelvis',f,(0,.16*sin(w)*fade,0),(0,-.07*fade,0))
        key('spine',f,(.16*fade,.12*sin(w),-.25*sin(w)*fade))
        key('head',f,(-.12*fade,.1*sin(w+.5),.18*sin(w)*fade))
        key('thigh_l',f,(.55*sin(w)*fade,0,0))
        key('thigh_r',f,(-.45*sin(w)*fade,0,0))
        key('shin_l',f,(.4*max(0,sin(w)),0,0))
        key('upper_arm_l',f,(-.9*sin(w)*fade,0,.45*fade))
        key('upper_arm_r',f,(.9*sin(w)*fade,0,-.45*fade))
        key('forearm_l',f,(-.35,0,0)); key('forearm_r',f,(-.35,0,0))
    finish('stumble',a)
    MANIFEST['camper']={'animations':list(durations)}


# --- Small camp tools -------------------------------------------------------
def make_tent_pole(p):
    reset('tent_pole')
    # Seven readable shock-corded sections, a subtle relaxed arc, and wider ferrules.
    points=[]
    for i in range(43):
        x=-.91+1.82*i/42
        points.append((x,0,.045+.055*(1-(x/.91)**2)))
    tube('flexible_composite_pole',points,.015,p['metal_dark'],10)
    for i in range(8):
        x=-.91+i*(1.82/7)
        z=.045+.055*(1-(x/.91)**2)
        cylinder('ferrule_%02d'%i,(x-.026,0,z),(x+.026,0,z),.020,p['metal'],12)
    for x in (-.925,.925):
        cylinder('rounded_end_cap',(x-.012,0,.045),(x+.012,0,.045),.018,p['rust'],12)
    # Two grip bands make orientation and segmentation legible at campsite scale.
    for x in (-.40,.40):
        z=.045+.055*(1-(x/.91)**2)
        cylinder('color_coded_sleeve',(x-.045,0,z),(x+.045,0,z),.017,p['ochre'],12)
    export_asset('tent_pole',(0,0,.08),(1.4,2.4,1.2))


def make_tent_peg(p):
    reset('tent_peg')
    # Forged stake with a tapered ground point and an open, unmistakable top hook.
    cylinder('stake_shaft',(0,0,.025),(0,0,.235),.013,p['metal'],10,.011)
    cylinder('ground_point',(0,0,0),(0,0,.038),.001,p['metal_dark'],10,.014)
    hook=[]
    for i in range(17):
        a=pi*.12+pi*1.48*i/16
        hook.append((0,.033*cos(a),.247+.033*sin(a)))
    tube('top_hook',[(0,0,.222)]+hook+[(0,-.023,.222)],.012,p['metal'],10)
    cylinder('orange_hook_grip',(0,-.005,.278),(0,.035,.278),.017,p['rust'],12)
    # A small stamped hole near the head adds scale without a texture.
    torus('stake_eye',(0,0,.225),.018,.005,p['metal_dark'],(pi/2,0,0),16,6)
    export_asset('tent_peg',(0,0,.14),(.42,.60,.35))


def make_tent_mallet(p):
    reset('tent_mallet')
    cylinder('wooden_handle',(0,0,.018),(0,0,.315),.025,p['wood'],12,.021)
    cylinder('rubber_grip',(0,0,.018),(0,0,.13),.029,p['dark'],12,.026)
    for z in (.035,.058,.081,.104):
        torus('grip_rib',(0,0,z),.028,.0035,p['metal_dark'],major_segments=12,minor_segments=4)
    cylinder('head_socket',(0,0,.275),(0,0,.342),.031,p['metal_dark'],12)
    cylinder('rubber_mallet_head',(-.095,0,.338),(.095,0,.338),.057,p['dark'],16)
    for s in (-1,1):
        cylinder('striking_face',(s*.094,0,.338),(s*.103,0,.338),.050,p['metal_dark'],16)
        torus('head_end_rim',(s*.102,0,.338),.043,.004,p['dark'],(0,pi/2,0),16,5)
    # Lanyard at the base.
    pts=[]
    for i in range(25):
        a=2*pi*i/24
        pts.append((.032*cos(a),-.008-.045*sin(a),.024+.018*sin(a)))
    tube('wrist_lanyard',pts,.0035,p['cream'],6,True)
    export_asset('tent_mallet',(0,0,.19),(.58,.78,.46))


# --- Tent canopy ------------------------------------------------------------
def canopy_point(side,u,v):
    # u runs front to back; v runs ridge to ground hem.
    y=1.20-2.40*u
    x=side*1.10*v
    z=1.43*(1-v)+.045*v
    z-=.045*sin(pi*u)*sin(pi*v)
    z+=.009*sin(u*pi*10+v*3)*sin(pi*v)
    return (x,y,z)


def make_tent_canopy(p):
    reset('tent_canopy')
    verts=[]; faces=[]; indices=[]
    nu,nv=16,10
    for side in (-1,1):
        offset=len(verts)
        for i in range(nu+1):
            for j in range(nv+1):
                verts.append(canopy_point(side,i/nu,j/nv))
        for i in range(nu):
            for j in range(nv):
                a=offset+i*(nv+1)+j
                face=(a,a+nv+1,a+nv+2,a+1)
                faces.append(face if side==1 else tuple(reversed(face)))
                indices.append(0)
    canopy=mesh_obj('ochre_fly_panels',verts,faces,[p['ochre']],indices,True)
    solid=canopy.modifiers.new('fabric_edge_thickness','SOLIDIFY'); solid.thickness=.008
    # Closed triangular end walls.
    mesh_obj('rear_tent_wall',[(-1.10,-1.20,.045),(1.10,-1.20,.045),(0,-1.20,1.43)],[(0,1,2)],[p['ochre']])
    mesh_obj('front_tent_wall',[(-1.10,1.20,.045),(0,1.20,1.43),(1.10,1.20,.045)],[(0,1,2)],[p['ochre']])
    # Recessed front door, bordered by a contrasting double zipper.
    door_verts=[(-.43,1.211,.055),(.43,1.211,.055),(.40,1.211,.61),(0,1.211,1.22),(-.40,1.211,.61)]
    mesh_obj('closed_front_door',door_verts,[(0,1,2,3,4)],[p['olive']])
    tube('door_zipper_outer',door_verts+[door_verts[0]],.009,p['dark'],6)
    tube('door_zipper_highlight',[(-.39,1.221,.065),(-.36,1.221,.60),(0,1.221,1.18),(.36,1.221,.60),(.39,1.221,.065)],.004,p['cream'],6)
    cube('zipper_pull',(.025,1.235,.64),(.026,.015,.06),p['metal'],.006,(0,0,-.2))
    # Ridge, hem piping, and panel seams.
    tube('ridge_seam',[(0,-1.23,1.445),(0,0,1.425),(0,1.23,1.445)],.017,p['rust'],8)
    for side in (-1,1):
        tube('ground_hem',[canopy_point(side,i/32,1) for i in range(33)],.013,p['rust'],8)
        tube('front_edge',[canopy_point(side,0,j/20) for j in range(21)],.012,p['rust'],8)
        tube('rear_edge',[canopy_point(side,1,j/20) for j in range(21)],.012,p['rust'],8)
        for u in (.25,.50,.75):
            tube('panel_seam',[canopy_point(side,u,j/20) for j in range(21)],.0065,p['ochre_light'],6)
    # Individually modeled stitch dashes, joined to keep the scene node count low.
    stitches=[]
    for side in (-1,1):
        for u in (.25,.50,.75):
            for j in range(22):
                v=.06+j*.041
                a=Vector(canopy_point(side,u,max(0,v-.008)))
                b=Vector(canopy_point(side,u,min(1,v+.008)))
                # Move just above the fly surface.
                a.x+=side*.008; b.x+=side*.008
                stitches.append(cylinder('stitch',a,b,.0028,p['cream'],5))
        for i in range(35):
            u=.025+i*.027
            a=Vector(canopy_point(side,u,.975)); b=Vector(canopy_point(side,min(.99,u+.012),.975))
            a.z+=.012; b.z+=.012
            stitches.append(cylinder('hem_stitch',a,b,.0028,p['cream'],5))
    join(stitches,'cream_stitch_dashes')
    # Reinforcement patches and real geometry grommets at all four hem corners.
    for side in (-1,1):
        for u in (0,1):
            patch=[canopy_point(side,u,.77),canopy_point(side,max(0,min(1,u+(.055 if u==0 else -.055))),1),
                   canopy_point(side,u,1)]
            patch=[(x+side*.009,y,z+.009) for x,y,z in patch]
            mesh_obj('reinforced_corner',patch,[(0,1,2)],[p['rust']])
            x,y,z=canopy_point(side,u,1)
            torus('metal_grommet',(x+side*.014,y,z+.018),.023,.006,p['metal'],(0,side*pi/2,0),16,6)
            # Short webbing tie-out tab below each grommet.
            tube('tie_out_loop',[(x,y,z+.015),(x+side*.08,y,z-.005),(x+side*.10,y,z-.045)],.009,p['dark'],6)
    # Small ridge vents on either side: dark slit with a raised rain brow.
    for side in (-1,1):
        u=.12
        c=Vector(canopy_point(side,u,.28))
        tube('vent_slit',[(c.x+side*.008,c.y-.12,c.z+.008),(c.x+side*.008,c.y+.12,c.z+.008)],.013,p['dark'],6)
        tube('vent_rain_brow',[(c.x+side*.025,c.y-.14,c.z+.025),(c.x+side*.045,c.y,c.z+.045),(c.x+side*.025,c.y+.14,c.z+.025)],.012,p['ochre_light'],6)
    export_asset('tent_canopy',(0,0,.65),(3.2,4.0,2.5))


# --- Environment ------------------------------------------------------------
def pine_tier(name,z,radius,height,matlist,seed):
    rng=random.Random(seed)
    n=12
    verts=[(0,0,z+height)]
    # Shoulder and irregular drooping lower rim give each tier a graphic silhouette.
    for ring,(zz,rr) in enumerate([(z+height*.34,radius*.70),(z,radius)]):
        for i in range(n):
            a=2*pi*i/n
            r=rr*rng.uniform(.90,1.10)
            verts.append((r*cos(a),r*sin(a),zz+rng.uniform(-.06,.035)))
    faces=[]; ids=[]
    for i in range(n):
        faces.append((0,1+i,1+(i+1)%n)); ids.append(i%len(matlist))
        faces.append((1+i,n+1+i,n+1+(i+1)%n,1+(i+1)%n)); ids.append((i+1)%len(matlist))
    faces.append(tuple(reversed([n+1+i for i in range(n)]))); ids.append(2)
    return mesh_obj(name,verts,faces,matlist,ids)


def make_pine_tree(p):
    reset('pine_tree')
    cylinder('tapered_pine_trunk',(0,0,0),(0,0,3.25),.18,p['bark'],10,.075)
    for i,(z,r,h) in enumerate([(.95,1.12,1.30),(1.48,.98,1.35),(2.02,.76,1.28),(2.52,.52,1.15)]):
        pine_tier('needle_tier_%02d'%i,z,r,h,[p['pine'],p['pine_light'],p['pine_dark']],71+i)
    for i in range(6):
        a=2*pi*i/6
        cylinder('exposed_root',(.06*cos(a),.06*sin(a),.18),(.43*cos(a),.43*sin(a),.025),.075,p['bark'],7,.025)
    for i in range(9):
        a=i*2.4; z=.45+i*.18
        cylinder('bare_branch',(0,0,z),(.30*cos(a),.30*sin(a),z-.09),.035,p['bark'],7,.012)
    # Thin bark bands break up the trunk without a texture.
    for z in (.22,.49,.76):
        torus('bark_band',(0,0,z),.165-z*.025,.012,p['wood'],major_segments=10,minor_segments=4)
    export_asset('pine_tree',(0,0,1.65),(5.4,6.4,3.6))


def make_rock(p):
    reset('rock')
    o=ico('granite_boulder',(0,0,.27),(.62,.48,.38),p['stone'],2)
    for v in o.data.vertices:
        co=v.co
        factor=1+random.uniform(-.12,.12)
        co.x*=factor; co.y*=factor
        co.z=max(-.245,co.z*random.uniform(.94,1.06))
    for m in (p['stone_light'],p['stone_dark'],p['moss']):
        o.data.materials.append(m)
    for face in o.data.polygons:
        z=sum(o.data.vertices[i].co.z for i in face.vertices)/len(face.vertices)
        r=random.random()
        if z>.20 and r<.20:
            face.material_index=3
        elif r<.30:
            face.material_index=1
        elif r<.45:
            face.material_index=2
    export_asset('rock',(0,0,.25),(1.4,1.8,.95))


def make_campfire(p):
    reset('campfire')
    cylinder('ash_bed',(0,0,.005),(0,0,.035),.53,p['ash'],32)
    for i in range(11):
        a=2*pi*i/11
        o=ico('ring_stone_%02d'%i,(.51*cos(a),.51*sin(a),.105),(.17,.13,.115),p['stone'],1)
        o.rotation_euler=(random.random()*.25,random.random()*.25,a)
        for v in o.data.vertices:
            v.co*=random.uniform(.9,1.1)
        o.data.materials.append(p['stone_light']); o.data.materials.append(p['stone_dark'])
        for f in o.data.polygons:
            f.material_index=random.choices([0,1,2],[.65,.2,.15])[0]
    # Three logs, each with separate pale cut ends and dark growth rings.
    log_specs=[((-.37,-.22,.12),(.34,.20,.15)),((-.33,.24,.13),(.34,-.20,.19)),((-.28,-.29,.22),(.27,.27,.25))]
    for i,(a,b) in enumerate(log_specs):
        va,vb=Vector(a),Vector(b); d=(vb-va).normalized()
        cylinder('fire_log_%02d'%i,a,b,.085,p['ember'] if i==2 else p['bark'],11,.072)
        for pos,sign in [(va,-1),(vb,1)]:
            end=pos+d*sign*.004
            cylinder('cut_log_end',end, end+d*sign*.008,.069,p['wood_light'],11)
            # Simple dark central cut mark is robust in glTF and readable from above.
            cylinder('cut_end_core',end+d*sign*.009,end+d*sign*.010,.035,p['wood'],10)
    for i in range(7):
        a=random.random()*2*pi; r=random.uniform(.08,.32)
        ico('charcoal_chunk',(r*cos(a),r*sin(a),.055),(.055,.035,.025),p['ember'],1)
    export_asset('campfire',(0,0,.15),(1.4,1.8,1.25))


# --- Camp equipment ---------------------------------------------------------
def make_backpack(p):
    reset('backpack')
    cube('main_pack',(0,0,.40),(.49,.30,.64),p['olive'],.09)
    cube('top_lid',(0,-.005,.73),(.53,.34,.17),p['teal'],.055)
    cube('front_pocket',(0,.175,.34),(.38,.13,.29),p['teal'],.05)
    cube('front_pocket_flap',(0,.24,.47),(.40,.035,.08),p['rust'],.025)
    # Side pockets and visible stitched lips.
    for s in (-1,1):
        cube('side_pocket',(s*.285,.005,.30),(.13,.24,.30),p['teal'],.045)
        tube('side_pocket_binding',[(s*.30,-.10,.43),(s*.34,0,.46),(s*.30,.11,.43)],.009,p['cream'],6)
        # Compression straps with rectangular metal buckles.
        cube('compression_strap',(s*.16,.183,.62),(.045,.025,.24),p['rust'],.008)
        cube('compression_buckle',(s*.16,.205,.62),(.067,.022,.068),p['metal_dark'],.009)
        cube('buckle_inset',(s*.16,.220,.62),(.033,.012,.036),p['ochre'],.004)
        # Padded shoulder straps on the back, curved away from the bag.
        pts=[(s*.16,-.13,.72),(s*.20,-.25,.65),(s*.22,-.29,.44),(s*.18,-.24,.20),(s*.15,-.13,.15)]
        tube('shoulder_padding',pts,.039,p['dark'],8)
        tube('shoulder_strap_edge',[(x+s*.027,y-.005,z) for x,y,z in pts],.008,p['cream'],6)
        cube('hip_belt',(s*.29,-.08,.19),(.24,.075,.095),p['dark'],.03,(0,0,s*.18))
    # Top carry handle.
    tube('carry_handle',[(-.11,-.02,.80),(-.09,-.02,.88),(0,-.02,.91),(.09,-.02,.88),(.11,-.02,.80)],.018,p['dark'],8)
    # Front zipper and pull.
    tube('pocket_zipper',[(-.15,.246,.43),(0,.254,.45),(.15,.246,.43)],.006,p['metal'],6)
    cube('zipper_pull',(.13,.26,.405),(.024,.015,.055),p['ochre_light'],.005,(0,0,.18))
    # Rolled sleeping mat, held by two straps below the lid.
    cylinder('bedroll',(-.32,-.005,.80),(.32,-.005,.80),.095,p['ochre'],16)
    for s in (-1,1):
        torus('bedroll_spiral',(s*.323,-.005,.80),.057,.009,p['cream'],(0,pi/2,0),16,5)
        torus('bedroll_strap',(s*.18,-.005,.80),.098,.014,p['rust'],(0,pi/2,0),16,6)
    # Tiny woven brand patch, deliberately generic.
    cube('mountain_patch',(0,.249,.33),(.11,.012,.09),p['cream'],.012)
    mesh_obj('patch_mountain',[(-.038,.258,.31),(0,.258,.36),(.038,.258,.31)],[(0,1,2)],[p['pine_dark']])
    export_asset('backpack',(0,0,.43),(1.35,1.75,1.18))


def make_lantern(p):
    reset('lantern')
    cylinder('lantern_fuel_base',(0,0,.02),(0,0,.105),.115,p['teal'],20,.105)
    torus('base_rim',(0,0,.035),.106,.012,p['metal_dark'],major_segments=20)
    cylinder('base_top',(0,0,.10),(0,0,.135),.093,p['metal_dark'],16)
    glass=material('lantern_warm_glass','#F4D995',.28,0,.45)
    cylinder('warm_glass_chimney',(0,0,.13),(0,0,.285),.073,glass,20,.083)
    # A visible inner mantle adds depth while remaining self-contained.
    cylinder('inner_mantle',(0,0,.14),(0,0,.25),.022,p['cream'],10,.032)
    cylinder('vented_top_cap',(0,0,.28),(0,0,.34),.113,p['teal'],20,.084)
    cylinder('top_vent',(0,0,.34),(0,0,.375),.055,p['metal_dark'],16,.043)
    torus('top_cap_rim',(0,0,.295),.105,.009,p['metal'],major_segments=20)
    for i in range(4):
        a=pi/4+i*pi/2
        x,y=.093*cos(a),.093*sin(a)
        cylinder('protective_cage',(x,y,.10),(x,y,.315),.009,p['metal_dark'],8)
    # Side uprights and a generous swinging carry handle.
    for s in (-1,1):
        cylinder('handle_support',(s*.105,0,.24),(s*.105,0,.39),.012,p['metal_dark'],8)
        torus('handle_pivot',(s*.11,0,.35),.022,.007,p['metal'],(pi/2,0,0),14,6)
    pts=[]
    for i in range(25):
        a=pi*i/24
        pts.append((.11*cos(a),0,.36+.18*sin(a)))
    tube('arched_carry_handle',pts,.012,p['metal_dark'],8)
    cylinder('handle_grip',(-.055,0,.518),(.055,0,.518),.018,p['wood'],10)
    cylinder('adjustment_knob',(.10,.015,.11),(.145,.015,.11),.025,p['dark'],12)
    export_asset('lantern',(0,0,.26),(.72,.95,.67))


def main():
    p=make_palette()
    make_camper(p)
    make_tent_pole(p)
    make_tent_peg(p)
    make_tent_mallet(p)
    make_tent_canopy(p)
    make_pine_tree(p)
    make_rock(p)
    make_campfire(p)
    make_backpack(p)
    make_lantern(p)
    # The arms and campsite props have independent generators.
    path = os.path.join(BLEND_DIR, 'asset_manifest.json')
    manifest = {}
    if os.path.isfile(path):
        with open(path) as f:
            manifest = json.load(f)
    manifest.update(MANIFEST)
    with open(path, 'w') as f:
        json.dump(manifest, f, indent=2, sort_keys=True)
        f.write('\n')
    print('ALL_ASSETS_COMPLETE',flush=True)


if __name__=='__main__':
    main()
