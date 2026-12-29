from common import *
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=os.path.join(HERE, 'src', 'Superhero_Male_FullBody.gltf'))
rig = next(o for o in bpy.data.objects if o.type == 'ARMATURE'); rig.name = 'rig'
ms = [o for o in bpy.data.objects if o.type == 'MESH' and any(m.type == 'ARMATURE' for m in o.modifiers)]
for o in [o for o in bpy.data.objects if o not in ms and o != rig]: bpy.data.objects.remove(o)
for o in ms:
    n = o.data.materials[0].name; o.name = 'body' if 'Superhero' in n else ('eyes' if 'Eye' in n else 'brows'); print(o.name, len(o.data.vertices))
# герой обычного сложения: убрать рельеф мышц (под одеждой его всё равно не видно)
b = next(o for o in ms if o.name == 'body'); active(b); bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.mesh.remove_doubles(threshold=2e-5); bpy.ops.mesh.customdata_custom_splitnormals_clear(); bpy.ops.object.mode_set(mode='OBJECT'); print('welded', len(b.data.vertices))
gn = [g.name for g in b.vertex_groups]; sl = np.zeros(len(b.data.vertices)); th = sl.copy()
for v in b.data.vertices:
    for g in v.groups:
        n = gn[g.group]
        if n.startswith(('spine', 'clavicle', 'upperarm', 'lowerarm', 'pelvis', 'thigh', 'calf')): sl[v.index] += g.weight
        th[v.index] += g.weight * {'upperarm': .004, 'clavicle': .010, 'spine_03': .008, 'lowerarm': .005, 'thigh_l': .006, 'thigh_r': .006}.get(n if n[:5] in ('spine', 'thigh') else n[:-2], 0)
nn = np.empty(len(sl) * 3, 'f'); b.data.vertices.foreach_get('normal', nn); g = b.vertex_groups.new(name='slim')
for i, a in enumerate(sl): g.add([i], float(min(1, a)), 'REPLACE')
m = b.modifiers.new('slim', 'SMOOTH'); m.factor = .5; m.iterations = 14; m.vertex_group = 'slim'; active(b)
bpy.ops.object.modifier_move_to_index(modifier='slim', index=0); bpy.ops.object.modifier_apply(modifier='slim'); b.vertex_groups.remove(b.vertex_groups['slim'])
set_co(b, co(b) - nn.reshape(-1, 3) * th[:, None])
def aim(b, d, roll=None):
    """повернуть кость так, чтобы она смотрела по d (кратчайшим поворотом)"""
    pb = rig.pose.bones[b]; bpy.context.view_layer.update()
    m = pb.matrix.copy(); q = m.col[1].to_3d().rotation_difference(V(d).normalized())
    pb.matrix = M.Translation(m.translation) @ (q.to_matrix() @ m.to_3x3()).to_4x4(); bpy.context.view_layer.update()
def spin(b, ax, a):
    pb = rig.pose.bones[b]; bpy.context.view_layer.update(); m = pb.matrix.copy()
    pb.matrix = M.Translation(m.translation) @ (M.Rotation(a, 3, V(ax)) @ m.to_3x3()).to_4x4(); bpy.context.view_layer.update()
for b in rig.pose.bones: b.rotation_mode = 'QUATERNION'
for b, a in [('pelvis', 0.10), ('spine_01', 0.10), ('spine_02', 0.08), ('spine_03', 0.06), ('Head', -0.24)]: spin(b, (1, 0, 0), a)
for s, sd in (('l', 1), ('r', -1)):
    aim('clavicle_' + s, (sd * 0.90, 0.36, -0.10))
    aim('upperarm_' + s, (sd * 0.52, -0.22, -0.83))
    aim('lowerarm_' + s, (sd * 0.20, -0.70, -0.68))
    aim('hand_' + s, (sd * 0.10, -0.74, -0.66))
    aim('thigh_' + s, (sd * 0.10, -0.62, -0.78))
    aim('calf_' + s, (sd * 0.02, 0.27, -0.96))
    aim('foot_' + s, (sd * 0.02, -0.89, -0.45))
for b in rig.pose.bones:                     # кадр 1 — прямая фигура, кадр 24 — стойка: на этом движении шьётся одежда
    b.keyframe_insert('rotation_quaternion', frame=24); b.keyframe_insert('location', frame=24)
    q, l = b.rotation_quaternion.copy(), b.location.copy(); b.rotation_quaternion = (1, 0, 0, 0); b.location = (0, 0, 0)
    b.keyframe_insert('rotation_quaternion', frame=1); b.keyframe_insert('location', frame=1); b.rotation_quaternion, b.location = q, l
save('s0'); bpy.context.scene.frame_set(24); rig.animation_data_clear(); bpy.context.view_layer.update()
for o in ms: apply_mods(o)
active(rig); bpy.ops.object.mode_set(mode='POSE'); bpy.ops.pose.armature_apply(selected=False); bpy.ops.object.mode_set(mode='OBJECT')
# стопы на ноль
lo = min(co(o)[:, 2].min() for o in ms if o.name == 'body')
for o in ms: set_co(o, co(o) - [0, 0, lo])
open(os.path.join(OUT, 'lo.txt'), 'w').write(repr(float(lo)))
active(rig); bpy.ops.object.mode_set(mode='EDIT')
for e in rig.data.edit_bones: e.use_connect = False
for e in rig.data.edit_bones: e.head.z -= lo; e.tail.z -= lo
bpy.ops.object.mode_set(mode='OBJECT')
for n in ['pelvis','spine_01','spine_02','spine_03','neck_01','Head','upperarm_l','lowerarm_l','hand_l','middle_01_l','thigh_l','calf_l','foot_l','ball_l']:
    print(n, [round(c, 3) for c in rig.data.bones[n].head_local])
save('s1'); shots('s1', [(0, 0.05), (1.57, 0.05), (2.6, 0.2)])
