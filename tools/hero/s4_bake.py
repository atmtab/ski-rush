"""Швы и цвет, упрощённая сетка, развёртка, запекание карт, веса костей, экспорт hero.glb"""
from common import *
import bmesh, time
from mathutils.kdtree import KDTree
SIZE = int(os.environ.get('HERO_TEX', 2048)); T0 = time.time()
def log(*a): print('[%5.1f]' % (time.time() - T0), *a, flush=True)
load('s3')
rig = bpy.data.objects['rig']; body = bpy.data.objects['body']
H = {b.name: np.array(b.head_local) for b in rig.data.bones}
for o in list(bpy.data.objects):
    if o.name.startswith('_') or o.name in ('eyes', 'brows'): bpy.data.objects.remove(o)
up = H['spine_03'] - H['pelvis']; up /= np.linalg.norm(up); P0 = H['pelvis']
sm = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1))
def seg(p, a, b): d = H[b] - H[a]; return ((p - H[a]) @ d) / (d @ d)
def lr(p, a, b): return np.where(p[:, 0] > 0, seg(p, a + '_l', b + '_l'), seg(p, a + '_r', b + '_r'))
# ------------------------------------------------ веса с тела
names = [g.name for g in body.vertex_groups]; BP = co(body); BW = np.zeros((len(BP), len(names)), 'f')
for v in body.data.vertices:
    for g in v.groups: BW[v.index, g.group] = g.weight
BW /= np.maximum(BW.sum(1, keepdims=True), 1e-6)
kd = KDTree(len(BP)); [kd.insert(p, i) for i, p in enumerate(BP)]; kd.balance()
def weights(pts, k=6):
    r = np.zeros((len(pts), len(names)), 'f')
    for i, p in enumerate(pts):
        f = kd.find_n(p, k); w = np.array([1 / (d + 4e-3) for _, _, d in f]); w /= w.sum()
        for (_, j, _), a in zip(f, w): r[i] += BW[j] * a
    return r
ix = {n: i for i, n in enumerate(names)}
def noise(p, f, s=0):
    r = np.random.default_rng(s); o = 0
    for _ in range(5): k = r.normal(size=3) * f; o = o + np.sin(p @ k + r.random() * 6.28)
    return o / 5
def attrs(o, c, rough):
    me = o.data; n = len(me.vertices); c = np.concatenate([c, np.ones((n, 1))], 1).astype('f'); mr = np.zeros((n, 4), 'f'); mr[:, 0] = rough; mr[:, 3] = 1
    for nm, d in (('Col', c), ('Mr', mr)):
        if nm in me.color_attributes: me.color_attributes.remove(me.color_attributes[nm])
        me.color_attributes.new(nm, 'FLOAT_COLOR', 'POINT').data.foreach_set('color', d.ravel())
def normals(o): a = np.empty(len(o.data.vertices) * 3, 'f'); o.data.vertices.foreach_get('normal', a); return a.reshape(-1, 3)
ORANGE, YOKE, BLACK, PIPE = np.array([(.54, .112, .024), (.050, .056, .068), (.016, .017, .020), (.66, .66, .62)])
PANTS, KNEE = np.array([(.105, .112, .122), (.042, .046, .054)])
lows = {}
def low_of(o, tris):
    l = o.copy(); l.data = o.data.copy(); bpy.context.collection.objects.link(l); l.name = 'low_' + o.name; n = sum(len(p.vertices) - 2 for p in l.data.polygons)
    if n > tris: m = l.modifiers.new('d', 'DECIMATE'); m.ratio = tris / n; m.use_collapse_triangulate = True; apply_mods(l)
    lows[l] = o; return l
# ------------------------------------------------ куртка и штаны: шов = канавка + стяжка
def dress(o, tris, paint):
    l = low_of(o, tris); m = o.modifiers.new('s', 'SUBSURF'); m.levels = 2; apply_mods(o)
    p = co(o); c, seam, bump, rough = paint(p, normals(o)); pk = 1 + .5 * noise(p, 420, 3)
    d = -.0020 * np.exp(-(seam / .0022) ** 2) + .0011 * np.exp(-((seam - .006) / .004) ** 2) * pk + bump
    set_co(o, p + normals(o) * d[:, None]); attrs(o, c * (1 + .05 * noise(p, 30, 5))[:, None], rough); log(o.name, len(p), '->', len(l.data.vertices))
def p_jacket(p, n):
    q = p - P0; h = q @ up; x = np.abs(p[:, 0]); front = n[:, 1] < 0; fy = -(q - np.outer(h, up))[:, 1]
    ua, fa = lr(p, 'upperarm', 'lowerarm'), lr(p, 'lowerarm', 'hand'); sho = np.where(p[:, 0] > 0, H['upperarm_l'][0], -H['upperarm_r'][0]); arm = (x > sho + .015) & (h < .50)
    c = np.tile(ORANGE, (len(p), 1)); S = np.full(len(p), 1.); yl = .385 + .055 * np.cos(np.clip(x / .2, 0, 1) * 3.14)
    a_l = .30; yoke = np.where(arm, ua < a_l, h > yl); dy = np.where(arm, np.abs(ua - a_l) * .25, np.abs(h - yl))
    c[yoke] = YOKE; c[dy < .0045] = PIPE; S = np.minimum(S, np.abs(dy - .0045))
    zip_ = front & ~arm & (fy > .05); dz = np.where(zip_, np.abs(p[:, 0]), 1.); c[dz < .0045] = BLACK; S = np.minimum(S, np.abs(dz - .016))
    for (h0, x0, h1, x1) in ((.05, .150, .185, .098), (.262, .060, .335, .112)):       # карманы на молнии
        a, b = np.array([h0, x0]), np.array([h1, x1]); w = np.stack([h, x], 1) - a; t = np.clip(w @ (b - a) / ((b - a) @ (b - a)), 0, 1); d = np.linalg.norm(w - t[:, None] * (b - a), axis=1); d = np.where(zip_, d, 1.); c[(d < .0035) & (h0 > .2)] = BLACK; S = np.minimum(S, np.abs(d - .010))
    sd = np.where(arm, 1., np.abs(fy + .01)); S = np.minimum(S, np.where(h < yl, sd, 1.))         # боковой шов
    S = np.minimum(S, np.where(arm, np.abs(fa - .02) * .24, 1.)); S = np.minimum(S, np.where(arm, 1., np.abs(h + .068)))
    cuff = arm & (fa > .86); c[cuff] = YOKE; S = np.minimum(S, np.where(arm, np.abs(fa - .86) * .24, 1.))
    collar = h > .565; S = np.minimum(S, np.abs(h - .565)); c[collar] = YOKE
    return c, S, .0012 * noise(p, 60, 1) + .0005 * noise(p, 150, 2), .80
def p_pants(p, n):
    h = (p - P0) @ up; th, ca = lr(p, 'thigh', 'calf'), lr(p, 'calf', 'foot'); s = np.sign(p[:, 0]); out = n[:, 0] * s; c = np.tile(PANTS, (len(p), 1)); S = np.full(len(p), 1.)
    cx = np.abs(p[:, 0]) - np.interp(p[:, 2], [H['foot_l'][2], H['calf_l'][2], H['thigh_l'][2]], [H['foot_l'][0], H['calf_l'][0], H['thigh_l'][0]])
    ang = np.abs(cx); fr = n[:, 1] < -.2; kn = fr & (th > .72) & (ca < .34) & (ang < .062); dk = np.where(fr, np.minimum(np.minimum(np.abs(th - .72) * .43, np.abs(ca - .34) * .45), np.abs(ang - .062)), 1.)
    c[kn] = KNEE; S = np.minimum(S, np.where((th > .68) & (ca < .38) & (ang < .07), dk, 1.))
    leg = H['calf_l'] - H['thigh_l']; w = p.copy(); w[:, 0] = np.abs(w[:, 0]); w = w - H['thigh_l']; t = np.clip(w @ leg / (leg @ leg), 0, 1); r = w - np.outer(t, leg); fy = -r[:, 1] * .75 + r[:, 2] * .6
    side = (out > .5) & (h < .02); dz = np.where(side & (th > .12) & (ca < .0), np.abs(fy - .012), 1.); c[dz < .0035] = ORANGE; S = np.minimum(S, np.abs(dz - .009)); S = np.minimum(S, np.where(n[:, 0] * s < -.6, np.abs(fy), 1.))
    pk = (out > .35) & (th > .38) & (th < .72) & (fy < -.004) & (fy > -.10); c[pk] = c[pk] * .82
    dn = np.minimum(np.abs(th - .38), np.abs(th - .72)) * .43; S = np.minimum(S, np.where((out > .3) & (th > .36) & (th < .74) & (fy < .0), np.minimum(dn, np.abs(fy + .004)), 1.))
    c[ca > .80] = KNEE; S = np.minimum(S, np.abs(ca - .80) * .45)
    return c, S, .0012 * noise(p, 60, 4) + .0004 * noise(p, 160, 6) + .004 * pk * sm(0, .012, dn), .82
dress(bpy.data.objects['jacket'], 7000, p_jacket); dress(bpy.data.objects['pants'], 5200, p_pants)
# ------------------------------------------------ лицо из исходного тела
face = body.copy(); face.data = body.data.copy(); face.modifiers.clear(); face.parent = None; bpy.context.collection.objects.link(face); face.name = 'face'
R = np.array(M.Rotation(.10, 3, 'X')); fq = (co(face) - H['Head']) @ R; hw = BW[:, ix['Head']] + BW[:, ix['neck_01']]
bm = bmesh.new(); bm.from_mesh(face.data); bm.verts.ensure_lookup_table()
bmesh.ops.delete(bm, geom=[v for v in bm.verts if not (hw[v.index] > .5 and -fq[v.index][1] > -.045 and -.075 < fq[v.index][2] < .10)], context='VERTS'); bm.to_mesh(face.data); bm.free()
low_of(face, 1400); m = face.modifiers.new('s', 'SUBSURF'); m.levels = 2; apply_mods(face)
# ------------------------------------------------ остальные вещи
TR = dict(helmet=2600, rim=500, ear=260, strap=120, lens=420, frame=900, band=420, buff=900, hood=900, gloves=6400, pack=1100, pocket=420, zip=60, cs=160, loop=90, shoulder=420, web=140, sternum=120, boot=700, cuff=420, sole=160, hinge=48, b=44, b2=44, bk=44, clip=44)
GROUPS = {}
for o in list(bpy.data.objects):
    if o.type != 'MESH' or 'bone' not in o.keys(): continue
    k = o.name.split('.')[0].split('_')[0]; low_of(o, TR.get(k, 300))
bpy.data.objects.remove(bpy.data.objects['body'])
# веса
for l, o in lows.items():
    l.vertex_groups.clear(); bn = o.get('bone', ''); n = len(l.data.vertices)
    if bn: l.vertex_groups.new(name=bn).add(list(range(n)), 1., 'REPLACE'); continue
    w = weights(co(l), 3 if o.name.startswith(('gloves', 'face')) else 8)
    if o.name.startswith('face'): w[:] = 0; w[:, ix['Head']] = 1
    if not o.name.startswith(('gloves', 'face')):                   # сгладить по рёбрам, снять пальцы
        e = np.empty(len(l.data.edges) * 2, 'i'); l.data.edges.foreach_get('vertices', e); e = e.reshape(-1, 2); dg = np.bincount(e.ravel(), minlength=n)[:, None]
        for _ in range(5): a = np.zeros_like(w); np.add.at(a, e[:, 0], w[e[:, 1]]); np.add.at(a, e[:, 1], w[e[:, 0]]); w = w * .5 + a / np.maximum(dg, 1) * .5
        for s in 'lr':
            for nm in names:
                if nm.endswith('_' + s) and nm.startswith(('hand', 'index', 'middle', 'ring', 'pinky', 'thumb')): w[:, ix['lowerarm_' + s]] += w[:, ix[nm]]; w[:, ix[nm]] = 0
                if nm.startswith(('foot_', 'ball_')) and nm.endswith('_' + s): w[:, ix['calf_' + s]] += w[:, ix[nm]]; w[:, ix[nm]] = 0
        if not o.name.startswith('pants'):
            for s in 'lr': t = w[:, ix['thigh_' + s]] * .55; w[:, ix['thigh_' + s]] -= t; w[:, ix['pelvis']] += t
    top = np.argsort(-w, 1)[:, :4]; v = np.take_along_axis(w, top, 1); v[v < .02] = 0; v /= v.sum(1, keepdims=True)
    gs = {}
    for i in range(n):
        for j in range(4):
            if v[i, j] > 0:
                k = names[top[i, j]]; g = gs.get(k) or gs.setdefault(k, l.vertex_groups.new(name=k)); g.add([i], float(v[i, j]), 'REPLACE')
log('weights; tris', sum(sum(len(p.vertices) - 2 for p in l.data.polygons) for l in lows))
# ------------------------------------------------ развёртка
bpy.ops.object.select_all(action='DESELECT')
for l in lows:
    for u in list(l.data.uv_layers): l.data.uv_layers.remove(u)
    l.data.uv_layers.new(name='UV'); l.select_set(True); bpy.context.view_layer.objects.active = l
    for p in l.data.polygons: p.use_smooth = True
bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT')
bpy.ops.uv.smart_project(angle_limit=1.15, island_margin=.002); bpy.ops.uv.select_all(action='SELECT'); bpy.ops.uv.average_islands_scale(); bpy.ops.uv.pack_islands(margin=.003, rotate=True)
bpy.ops.object.mode_set(mode='OBJECT'); log('uv')
# ------------------------------------------------ запекание
sc = bpy.context.scene; sc.render.engine = 'CYCLES'; sc.cycles.device = 'CPU'; sc.cycles.use_denoising = False
def emit(attr, tex=None, chan=None):
    m = bpy.data.materials.new('e'); m.use_nodes = True; t = m.node_tree; t.nodes.clear(); o = t.nodes.new('ShaderNodeOutputMaterial'); e = t.nodes.new('ShaderNodeEmission'); t.links.new(e.outputs[0], o.inputs[0])
    if tex: a = t.nodes.new('ShaderNodeTexImage'); a.image = bpy.data.images.load(tex, check_existing=True)
    else: a = t.nodes.new('ShaderNodeVertexColor'); a.layer_name = attr
    if tex and attr == 'Mr': a.image.colorspace_settings.name = 'Non-Color'
    t.links.new(a.outputs[0], e.inputs[0]); return m
src = os.path.join(HERE, 'src'); MAT = {'Col': emit('Col'), 'Mr': emit('Mr')}
FM = {'Col': emit('Col', os.path.join(src, 'T_Superhero_Male_Ligh.png')), 'Mr': emit('Mr', os.path.join(src, 'T_Superhero_Male_Roughness.png'))}
bakem = bpy.data.materials.new('bake'); bakem.use_nodes = True; node = bakem.node_tree.nodes.new('ShaderNodeTexImage'); bakem.node_tree.nodes.active = node
IM = {}
for k in ('Col', 'Mr', 'N', 'AO'):
    IM[k] = bpy.data.images.new(k, SIZE, SIZE, float_buffer=True); IM[k].colorspace_settings.name = 'Non-Color'; IM[k].generated_color = (.5, .5, 1, 1) if k == 'N' else (1, 1, 1, 1) if k == 'AO' else (0, 0, 0, 1)
for l in lows: l.data.materials.clear(); l.data.materials.append(bakem); l.hide_render = True
grp = {}
for l, o in lows.items():                    # группы не перекрывающихся вещей — меньше запусков
    k = o.name.split('.')[0].split('_')[0]; k = {'ear': 'g1', 'cuff': 'g1', 'pocket': 'g1', 'band': 'g1', 'strap': 'g2', 'sole': 'g2', 'zip': 'g2', 'shoulder': 'g2', 'rim': 'g2', 'boot': 'g3', 'frame': 'g3', 'pack': 'g3', 'web': 'g3', 'b': 'g4', 'cs': 'g4', 'sternum': 'g4', 'lens': 'g4', 'b2': 'g5', 'bk': 'g5', 'hinge': 'g5', 'clip': 'g5', 'loop': 'g5', 'buff': 'g6', 'hood': 'g7', 'helmet': 'g7'}.get(k, k); grp.setdefault(k, []).append((l, o))
highs = [o for o in lows.values()]
def join(obs, nm):
    ds = []
    for o in obs: d = o.copy(); d.data = o.data.copy(); bpy.context.collection.objects.link(d); ds.append(d)
    bpy.ops.object.select_all(action='DESELECT'); [d.select_set(True) for d in ds]; bpy.context.view_layer.objects.active = ds[0]
    if len(ds) > 1: bpy.ops.object.join()
    r = bpy.context.view_layer.objects.active; r.name = nm; return r
def setm(o, m): o.data.materials.clear(); o.data.materials.append(m); o.data.polygons.foreach_set('material_index', np.zeros(len(o.data.polygons), 'i'))
for h in highs: h.hide_render = True
for g, pr in grp.items():
    L = join([a for a, _ in pr], 'L'); L.hide_render = False; D = join([b for _, b in pr], 'D'); D.hide_render = False; fm = FM if g == 'face' else MAT
    ext = .012 if g in ('jacket', 'pants') else .004
    for k in ('Col', 'Mr', 'N', 'AO'):
        node.image = IM[k]; setm(D, fm['Mr' if k == 'Mr' else 'Col'])
        if k == 'AO':
            for h in highs: h.hide_render = h in [b for _, b in pr]
        sc.cycles.samples = 24 if k == 'AO' else 2
        bpy.ops.object.select_all(action='DESELECT'); D.select_set(True); L.select_set(True); bpy.context.view_layer.objects.active = L
        bpy.ops.object.bake(type={'N': 'NORMAL', 'AO': 'AO'}.get(k, 'EMIT'), use_selected_to_active=True, cage_extrusion=ext, max_ray_distance=ext * 2.5, margin=5, use_clear=False)
        if k == 'AO':
            for h in highs: h.hide_render = True
    bpy.data.objects.remove(L); bpy.data.objects.remove(D); log('bake', g)
def px(k): a = np.empty(SIZE * SIZE * 4, 'f'); IM[k].pixels.foreach_get(a); return a.reshape(SIZE, SIZE, 4)[::-1, :, :3]
from PIL import Image
c, mr, nn, ao = px('Col'), px('Mr'), px('N'), px('AO'); srgb = lambda a: np.where(a < .0031308, a * 12.92, 1.055 * np.maximum(a, 0) ** (1 / 2.4) - .055)
wr = lambda a, n: Image.fromarray((np.clip(a, 0, 1) * 255 + .5).astype('u1')).save(os.path.join(OUT, n + '.png'), optimize=True)
wr(srgb(c), 'hero_color'); wr(nn, 'hero_normal'); wr(np.stack([ao[..., 0], mr[..., 0], mr[..., 1]], -1), 'hero_orm')
# ------------------------------------------------ экспорт
hero = join(list(lows), 'Hero'); hero.hide_render = False
for a in list(hero.data.color_attributes): hero.data.color_attributes.remove(a)
for o in list(bpy.data.objects):
    if o not in (hero, rig): bpy.data.objects.remove(o)
hero.data.materials.clear(); hm = bpy.data.materials.new('Hero'); hero.data.materials.append(hm); hero.data.polygons.foreach_set('material_index', np.zeros(len(hero.data.polygons), 'i'))
hero.parent = rig; hero.modifiers.new('a', 'ARMATURE').object = rig
bpy.ops.object.select_all(action='SELECT')
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, 'hero.glb'), export_format='GLB', use_selection=True, export_animations=False, export_materials='EXPORT', export_yup=True)
save('s4'); log('done', len(hero.data.vertices), 'verts', len(hero.data.polygons), 'polys')
