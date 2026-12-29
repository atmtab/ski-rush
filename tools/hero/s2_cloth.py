"""Куртка и штаны: раздутая оболочка тела + симуляция ткани с припуском. python s2_cloth.py jacket|pants"""
from common import *
from mathutils.kdtree import KDTree
which = sys.argv[1]
load('s0'); bpy.context.scene.frame_set(1)
rig = bpy.data.objects['rig']; body = bpy.data.objects['body']
H = {b.name: np.array(b.head_local) for b in rig.data.bones}
names = [g.name for g in body.vertex_groups]
P = co(body); W = np.zeros((len(P), len(names)), 'f')
for v in body.data.vertices:
    for g in v.groups: W[v.index, g.group] = g.weight
W /= np.maximum(W.sum(1, keepdims=True), 1e-6)
kd = KDTree(len(P)); [kd.insert(p, i) for i, p in enumerate(P)]; kd.balance()
def weights(pts):
    r = np.zeros((len(pts), W.shape[1]), 'f')
    for i, p in enumerate(pts):
        f = kd.find_n(p, 4); w = np.array([1 / (d + 1e-3) for _, _, d in f]); w /= w.sum()
        r[i] = sum(W[k] * a for (_, k, _), a in zip(f, w))
    return r
def grp(w, *pre): return sum(w[:, i] for i, n in enumerate(names) if n.startswith(pre))
def along(p, a, b): d = H[b] - H[a]; return ((p - H[a]) @ d) / (d @ d)
FING = ('hand', 'index', 'middle', 'pinky', 'ring', 'thumb')
up = H['spine_03'] - H['pelvis']; up /= np.linalg.norm(up)
sm = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1))
def feats(p, w):
    left = p[:, 0] > 0
    fa = np.where(left, along(p, 'lowerarm_l', 'hand_l'), along(p, 'lowerarm_r', 'hand_r'))
    ca = np.where(left, along(p, 'calf_l', 'foot_l'), along(p, 'calf_r', 'foot_r'))
    ua = np.where(left, along(p, 'upperarm_l', 'lowerarm_l'), along(p, 'upperarm_r', 'lowerarm_r'))
    return dict(hand=grp(w, *FING), fore=grp(w, 'lowerarm'), upper=grp(w, 'upperarm'), thigh=grp(w, 'thigh'), calf=grp(w, 'calf'), foot=grp(w, 'foot', 'ball'),
                head=grp(w, 'Head'), neck=grp(w, 'neck'), fa=fa, ca=ca, ua=ua, h=(p - H['pelvis']) @ up)
# оболочка
sh = body.copy(); sh.data = body.data.copy(); sh.name = which; bpy.context.collection.objects.link(sh)
sh.modifiers.clear(); sh.parent = None
f = feats(P, W); arm0 = f['fore'] + f['upper'] + f['hand']; arm = f['fore'] + f['upper'] + f['hand']
if which == 'jacket':
    inf = 0.030 * (1 - arm) + arm * 0.036 - f['fore'] * 0.016 * sm(0.75, 0.95, f['fa'])
    inf = inf + 0.012 * sm(0.05, -0.08, f['h']) * (1 - arm); inf = inf * (1 - f['neck'] * 0.35)
else:
    inf = 0.018 - 0.010 * sm(-0.12, 0.0, f['h']) + 0.012 * f['calf'] + 0.026 * f['calf'] * sm(0.35, 0.75, f['ca']) + f['foot'] * 0.03
n = np.empty(len(P) * 3, 'f'); body.data.vertices.foreach_get('normal', n); n = n.reshape(-1, 3)
set_co(sh, P + n * inf[:, None])
m = sh.modifiers.new('r', 'REMESH'); m.mode = 'VOXEL'; m.voxel_size = 0.0115; apply_mods(sh)
m = sh.modifiers.new('s', 'SMOOTH'); m.factor = 0.6; m.iterations = 10; apply_mods(sh)
p = co(sh); w = weights(p); f = feats(p, w)
if which == 'jacket':
    keep = (f['hand'] < 0.5) & ~((f['fore'] + f['hand'] > 0.5) & (f['fa'] > 0.95)) & (f['h'] > -0.10) & (f['calf'] < 0.3) & (f['head'] < 0.35)
    pin = np.maximum(sm(0.86, 0.93, f['fa']) * (f['fore'] + f['hand'] > 0.5), np.maximum(sm(0.4, 0.8, f['neck'] + f['head']), 0.30 * sm(-0.07, -0.095, f['h'])))
    grow, frames = -0.045, 38
else:
    keep = (f['h'] < 0.10) & (arm.max() > 0) & ((f['fore'] + f['hand'] + f['upper']) < 0.3) & ~((f['calf'] + f['foot'] > 0.5) & (f["ca"] > 0.86)) & (f['foot'] < 0.6)
    pin = np.maximum(sm(0.05, 0.09, f['h']), sm(0.79, 0.85, f["ca"]) * (f['calf'] + f['foot'] > 0.5))
    grow, frames = -0.03, 40
import bmesh
bm = bmesh.new(); bm.from_mesh(sh.data); bm.verts.ensure_lookup_table()
pl = bm.verts.layers.float.new('pin')
for v in bm.verts: v[pl] = pin[v.index]
bmesh.ops.delete(bm, geom=[v for v in bm.verts if not keep[v.index]], context='VERTS')
seen, best = set(), []                      # оставить самый большой кусок
for v in bm.verts:
    if v in seen: continue
    st, isl = [v], []; seen.add(v)
    while st:
        a = st.pop(); isl.append(a)
        for e in a.link_edges:
            b = e.other_vert(a)
            if b not in seen: seen.add(b); st.append(b)
    if len(isl) > len(best): best = isl
bs = set(best); bmesh.ops.delete(bm, geom=[v for v in bm.verts if v not in bs], context='VERTS')
for _ in range(6):                          # ровный край
    bd = [v for v in bm.verts if v.is_boundary]
    new = {v: sum((e.other_vert(v).co for e in v.link_edges if e.is_boundary), V()) / max(1, sum(e.is_boundary for e in v.link_edges)) for v in bd}
    for v, c in new.items(): v.co = c
bm.to_mesh(sh.data); bm.free()
pin = np.empty(len(sh.data.vertices), 'f'); sh.data.attributes['pin'].data.foreach_get('value', pin)
sh.vertex_groups.clear(); g = sh.vertex_groups.new(name='pin')
for i, a in enumerate(pin): g.add([i], float(a), 'REPLACE')
print(which, 'verts', len(pin))
col = body.copy(); col.data = body.data.copy(); col.modifiers.clear(); col.parent = None; col.name = 'col'; bpy.context.collection.objects.link(col)
f = feats(P, W); set_co(col, P + n * (0.004 + (0.030 * f['calf'] * sm(0.40, 0.62, f['ca']) if which == 'pants' else 0.010 * sm(0.10, -0.02, f['h']) * (1 - arm0)))[:, None]); a = col.modifiers.new('a', 'ARMATURE'); a.object = rig; col.modifiers.new('c', 'COLLISION'); col.collision.thickness_outer = 0.004; col.collision.cloth_friction = 12
sw = weights(co(sh))
for i, nm in enumerate(names):
    idx = np.nonzero(sw[:, i] > .01)[0]
    if len(idx):
        q = sh.vertex_groups.new(name=nm)
        for k in idx: q.add([int(k)], float(sw[k, i]), 'REPLACE')
a = sh.modifiers.new('a', 'ARMATURE'); a.object = rig
c = sh.modifiers.new('cloth', 'CLOTH'); s = c.settings; s.quality = 6; s.mass = 0.25; s.air_damping = 2
s.tension_stiffness = s.compression_stiffness = 18; s.shear_stiffness = 8; s.bending_stiffness = 5.0 if which == 'jacket' else 3.5
s.tension_damping = s.compression_damping = 8; s.vertex_group_mass = 'pin'; s.pin_stiffness = 1.0; s.shrink_min = grow; s.effector_weights.gravity = 0.55
cs = c.collision_settings; cs.use_collision = True; cs.collision_quality = 3; cs.distance_min = 0.004; cs.use_self_collision = True; cs.self_distance_min = 0.003
c.point_cache.frame_end = frames
import time; t = time.time()
for fr in range(1, frames + 1): bpy.context.scene.frame_set(fr)
print('sim', round(time.time() - t, 1), 's'); active(sh); apply_mods(sh)
m = sh.modifiers.new('s', 'SMOOTH'); m.factor = 0.5; m.iterations = 4; apply_mods(sh); set_co(sh, co(sh) - [0, 0, float(open(os.path.join(OUT, 'lo.txt')).read())])
for o in [body] + [o for o in bpy.data.objects if o.name in ('eyes', 'brows')]: apply_mods(o); set_co(o, co(o) - [0, 0, float(open(os.path.join(OUT, 'lo.txt')).read())])
bpy.data.objects.remove(col)
for o in list(bpy.data.objects):
    if o.type == 'MESH' and o != sh and o != body: o.hide_render = True
sh.data.materials.clear(); sh.data.materials.append(mat('p', (0.35, 0.12, 0.05) if which == 'jacket' else (0.08, 0.09, 0.11)))
for q in sh.data.polygons: q.use_smooth = True; q.material_index = 0
shots('s2_' + which, [(0.3, 0.1), (1.57, 0.05), (3.0, 0.15)], samples=10)
for o in list(bpy.data.objects):
    if o != sh: bpy.data.objects.remove(o)
save('s2_' + which)
