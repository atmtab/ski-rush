"""Жёсткие вещи: шлем, маска, ботинки, перчатки, бафф, капюшон, рюкзак. Каждая вещь хранит цвет, шероховатость/металл и кости."""
from common import *
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree
load('s1')
rig = bpy.data.objects['rig']; body = bpy.data.objects['body']
with bpy.data.libraries.load(os.path.join(OUT, 's2_jacket.blend')) as (a, b): b.objects = ['jacket']
with bpy.data.libraries.load(os.path.join(OUT, 's2_pants.blend')) as (a, b): b.objects = ['pants']
jacket, pants = bpy.data.objects['jacket'], bpy.data.objects['pants']
for o in (jacket, pants): bpy.context.collection.objects.link(o)
H = {b.name: V(b.head_local) for b in rig.data.bones}
bvh = lambda o: BVHTree.FromPolygons([v.co for v in o.data.vertices], [p.vertices for p in o.data.polygons])
B_BODY = bvh(body)
PARTS = []
BLACK, CHAR, WHITE, ORANGE, SAND = (.018, .019, .022), (.045, .05, .058), (.72, .71, .68), (.60, .115, .022), (.42, .26, .12)

def mk(name, verts, faces, col, rough=.6, metal=0., bone=None, sub=0, thick=0., bevel=0., offset=-1., fn=None):
    """bone — имя кости (жёсткая привязка) или None (веса с тела). fn(co)->цвет"""
    me = bpy.data.meshes.new(name); me.from_pydata([tuple(v) for v in verts], [], [tuple(f) for f in faces]); me.update()
    o = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(o); active(o)
    bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.mesh.remove_doubles(threshold=1e-5); bpy.ops.mesh.normals_make_consistent(inside=False); bpy.ops.object.mode_set(mode='OBJECT')
    if thick: m = o.modifiers.new('t', 'SOLIDIFY'); m.thickness = thick; m.offset = offset
    if bevel: m = o.modifiers.new('b', 'BEVEL'); m.width = bevel; m.segments = 2; m.limit_method = 'ANGLE'; m.angle_limit = .6
    if sub: m = o.modifiers.new('s', 'SUBSURF'); m.levels = m.render_levels = sub
    apply_mods(o); finish(o, col, rough, metal, bone, fn); return o
def finish(o, col, rough, metal, bone, fn=None):
    me = o.data; n = len(me.vertices)
    c = np.ones((n, 4), 'f'); c[:, :3] = col
    if fn:
        for i, v in enumerate(me.vertices):
            r = fn(v.co)
            if r is not None: c[i, :3] = r
    for nm, d in (('Col', c), ('Mr', np.tile(np.array([rough, metal, 0, 1], 'f'), (n, 1)))):
        if nm in me.color_attributes: me.color_attributes.remove(me.color_attributes[nm])
        a = me.color_attributes.new(nm, 'FLOAT_COLOR', 'POINT'); a.data.foreach_set('color', d.ravel())
    for p in me.polygons: p.use_smooth = True
    o['bone'] = bone or ''; PARTS.append(o)
def loft(rings, cap=True, closed=False):
    n = len(rings[0]); vs = [p for r in rings for p in r]; fs = []
    for i in range(len(rings) - (0 if closed else 1)):
        j = (i + 1) % len(rings)
        for k in range(n): fs.append((i * n + k, i * n + (k + 1) % n, j * n + (k + 1) % n, j * n + k))
    if cap and not closed:
        for i in (0, len(rings) - 1):
            vs.append(sum(rings[i], V()) / n); c = len(vs) - 1
            for k in range(n): fs.append((c, i * n + k, i * n + (k + 1) % n))
    return vs, fs
def ring(c, X, Y, a, b, p=2., n=24):
    f = lambda t: math.copysign(abs(t) ** (2 / p), t)
    return [c + X * a * f(math.cos(k / n * math.tau)) + Y * b * f(math.sin(k / n * math.tau)) for k in range(n)]
def tube(path, r, n=10, closed=False, flat=1.):
    out = []; m = len(path); up = V((0, 0, 1))
    for i in range(m):
        t = (path[(i + 1) % m if closed else min(i + 1, m - 1)] - path[i - 1 if closed or i else 0]).normalized()
        s = t.cross(up).normalized() if abs(t.dot(up)) < .95 else t.cross(V((0, 1, 0))).normalized(); u = s.cross(t)
        rr = r[i * (len(r) - 1) // max(1, m - 1)] if isinstance(r, list) else r
        out.append(ring(path[i], s, u, rr, rr * flat, 2, n))
    return loft(out, closed=closed)
def box(name, c, X, Y, Z, a, b, d, col, rough, metal, bone, bev=.002):
    vs = [c + X * a * i + Y * b * j + Z * d * k for i in (-1, 1) for j in (-1, 1) for k in (-1, 1)]
    return mk(name, vs, [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)], col, rough, metal, bone, bevel=bev)
sm = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(min(1, max(0, (x - a) / (b - a))))
def crom(ps, n):
    ps = [V(p) for p in ps]; o = []; q = [2 * ps[0] - ps[1]] + ps + [2 * ps[-1] - ps[-2]]
    for i in range(len(ps) - 1):
        for k in range(n):
            t = k / n; a, b, c, d = q[i:i + 4]; o.append(.5 * ((2 * b) + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    return o + [ps[-1]]

# ---------------------------------------------------------------- голова
HR = M.Rotation(.10, 3, 'X'); h0 = H['Head']
def hp(x, f, u): return h0 + HR @ V((x, -f, u))
RX, RF, RU, CF, CU = .108, .136, .128, .012, .122
def shell(th, u, k=1.):                     # th: 0 — вперёд
    e = math.sqrt(max(0., 1 - ((u - CU) / RU) ** 2)) if u > CU else 1 - .10 * ((CU - u) / .12) ** 2
    e *= 1 + .02 * math.cos(th * 2)
    return hp(RX * k * e * math.sin(th), CF + RF * k * e * math.cos(th) - (.012 * sm(.06, -.01, u) if math.cos(th) < 0 else 0), CU + (u - CU) * k)
def low(th):                                # нижний край шлема
    a = abs((th + math.pi) % math.tau - math.pi)
    return .152 + (.055 - .152) * sm(1.05, 1.42, a) + (.028 - .055) * sm(1.9, 2.7, a)
def vent(th, a, u):
    cut = 0.
    for c, uu in ((.55, .205), (-.55, .205), (1.15, .212), (-1.15, .212), (2.1, .205), (-2.1, .205), (2.75, .205), (-2.75, .205)):
        d = abs((th - c + math.pi) % math.tau - math.pi) * math.cos(a) * .115; cut = max(cut, sm(.0085, .0055, d) * sm(.030, .024, abs(u - uu)))
    return cut
NT, NU = 192, 56; rs = []
for j in range(NU):
    t = j / (NU - 1); row = []
    for i in range(NT):
        th = i / NT * math.tau; l = low(th); a0 = math.asin(max(-1, min(1, (l - CU) / RU))) if l > CU else (l - CU) / RU
        a = a0 + (math.pi / 2 * .985 - a0) * t; u = CU + RU * (math.sin(a) if a > 0 else a)
        cut = vent(th, a, u)
        ridge = .004 * sm(.05, .02, abs(abs(math.sin(th)) * math.cos(a) - .42)) * sm(.13, .19, u)
        row.append((shell(th, u, 1 + ridge - .055 * cut), cut))
    rs.append(row)
vs, fs = loft([[p for p, _ in r] for r in rs]); fs = [f for f in fs if NT * NU != f[0]]    # низ открыт
def hcol(p):
    q = HR.transposed() @ (p - h0)
    u = q.z; th = math.atan2(q.x / RX, (-q.y - CF) / RF)
    if u > CU and vent(th, math.asin(min(1, (u - CU) / RU)), u) > .5: return BLACK
    if abs(q.x) < .012 and q.z > .15: return ORANGE
    return None
mk('helmet', vs, fs, WHITE, .32, 0, 'Head', 1, .014, fn=hcol)
mk('rim', *loft([ring(shell(i / 72 * math.tau, low(i / 72 * math.tau) + .001, .962), (shell(i / 72 * math.tau, .12) - hp(0, CF, .12)).normalized(), HR @ V((0, 0, 1)), .010, .006, 2, 8) for i in range(72)], closed=True), BLACK, .7, 0, 'Head', 1)
for sd in (-1, 1):                           # мягкие уши и ремешок
    c = hp(sd * .093, .000, .040)
    mk('ear', *loft([ring(c + V((sd * x, 0, 0)), V((0, 1, 0)), HR @ V((0, 0, 1)), a, b, 2.6, 20) for x, a, b in ((-.022, .030, .036), (-.016, .040, .048), (.004, .042, .050), (.012, .034, .042), (.015, .015, .02))]), CHAR, .92, 0, 'Head', 1)
    mk('strap', *tube([shell(sd * 1.45, .05, .99), hp(sd * .090, .020, .005), hp(sd * .068, .052, -.030), hp(sd * .028, .078, -.047), hp(0, .083, -.050)], .0085, 6, flat=.35), BLACK, .8, 0, 'Head', 1)
# маска
def gs(a, v, out=0.): return hp((.096 + out) * math.sin(a), .030 + (.112 + out) * math.cos(a) - .10 * v * v * 4, .098 + v)
def gout(t, k=1.):
    c, s = math.cos(t), math.sin(t); a = 1.22 * math.copysign(abs(c) ** .72, c); v = .047 * math.copysign(abs(s) ** .80, s)
    if s < 0: v += .020 * math.exp(-(a / .20) ** 2)            # вырез под нос
    return a * k, v * k
N = 64; vs = [gs(*gout(i / N * math.tau, k), .008 * (1 - k ** 4)) for k in (.93, .8, .6, .4, .2) for i in range(N)] + [gs(0, .002, .008)]
fs = [(r * N + i, r * N + (i + 1) % N, (r + 1) * N + (i + 1) % N, (r + 1) * N + i) for r in range(4) for i in range(N)] + [(4 * N + i, 4 * N + (i + 1) % N, 5 * N) for i in range(N)]
LENS = mk('lens', vs, fs, (.42, .12, .02), .07, .85, 'Head', 1, fn=lambda p: (lambda t: (.55 * (1 - t) + .10 * t, .20 * (1 - t) + .05 * t, .02 * (1 - t) + .20 * t))(sm(.07, .14, (HR.transposed() @ (p - h0)).z)))
rr = []
for i in range(N):
    t = i / N * math.tau; rr.append([gs(*gout(t, .92), .004), gs(*gout(t, .95), .013), gs(*gout(t, 1.02), .012), gs(*gout(t, 1.06), -.004), gs(*gout(t, 1.05), -.026), gs(*gout(t, .97), -.034), gs(*gout(t, .93), -.012)])
mk('frame', *loft(rr, closed=True), CHAR, .5, 0, 'Head', 1)
band = []
for i in range(41):
    th = 1.22 + (math.tau - 2.44) * i / 40; band.append([shell(th, .100 + w - .012 * math.sin((th - 1.22) / (math.tau - 2.44) * math.pi), k) for w, k in ((-.018, 1.012), (-.018, 1.045), (.018, 1.045), (.018, 1.012))])
mk('band', *loft(band), BLACK, .85, 0, 'Head', 1, fn=lambda p: ORANGE if abs(((HR.transposed() @ (p - h0)).z - .094)) < .005 else None)

# ---------------------------------------------------------------- ботинки (горнолыжные)
for s, sd in (('l', 1), ('r', -1)):
    A = H['foot_' + s]; d = H['ball_' + s] - A; d.z = 0; d.normalize(); r = V((-d.y, d.x, 0)); c = (H['calf_' + s] - A).normalized(); g = V((A.x, A.y, 0)); up = V((0, 0, 1))
    prof = [(-.100, .030, .050, .3), (-.092, .042, .118, .5), (-.05, .047, .150, .5), (.0, .049, .155, .5), (.05, .051, .140, .5), (.10, .054, .112, .5), (.15, .054, .092, .5), (.195, .050, .078, .5), (.222, .040, .064, .5), (.232, .026, .046, .5)]
    mk('boot_' + s, *loft([ring(g + d * f + up * (h * .5 + .012), r, up, w, h * .5, 3.2, 24) for f, w, h, _ in prof]), (.78, .77, .74), .36, 0, 'foot_' + s, 1)
    mk('sole_' + s, *loft([ring(g + d * f + up * .014, r, up, w, .014, 5, 20) for f, w in ((-.104, .030), (-.098, .040), (-.04, .042), (.05, .044), (.14, .047), (.20, .043), (.232, .032), (.240, .022))]), BLACK, .8, 0, 'foot_' + s, 0, bevel=.002)
    fr = (d - c * d.dot(c)).normalized()
    cr = [(.015, .052, .066), (.03, .056, .070), (.08, .057, .069), (.14, .057, .065), (.20, .057, .063), (.235, .056, .062)]
    mk('cuff_' + s, *loft([ring(A + c * h + fr * (.004 + .010 * (1 - h / .235)), r, fr, a, b, 2.8, 24) for h, a, b in cr]), (.70, .69, .66), .36, 0, 'calf_' + s, 1, fn=lambda p, A=A, c=c: ORANGE if abs((p - A).dot(c) - .115) < .008 else None)
    mk('hinge_' + s, *loft([ring(A + c * .03 + r * x, d, up, a, a, 2, 16) for sg in (-1, 1) for x, a in ((sg * .050, .014),)][:1] + [ring(A + c * .03 + r * .050 * q, d, up, .012, .012, 2, 16) for q in (0, 1, 1.24)]), (.35, .36, .38), .35, .8, 'foot_' + s)
    for k, (f, h, n) in enumerate(((.055, .148, (.45, 1)), (.115, .112, (.42, 1)))):                       # клипсы на стопе
        nn = (d * n[0] + up * n[1]).normalized(); t = nn.cross(r)
        box('b', g + d * f + up * (h + .010) + r * sd * .012, r, t, nn, .034, .008, .004, (.55, .56, .58), .3, .9, 'foot_' + s); box('b2', g + d * f + up * (h + .009) - r * sd * .034, r, t, nn, .014, .011, .005, BLACK, .6, 0, 'foot_' + s)
    for h in ():
        q = A + c * h + fr * (.078 if h < .1 else .076); box('b', q + r * sd * .010, r, c, fr, .036, .008, .004, (.55, .56, .58), .3, .9, 'calf_' + s); box('b2', q - r * sd * .034, r, c, fr, .013, .011, .005, BLACK, .6, 0, 'calf_' + s)

# ---------------------------------------------------------------- перчатки
names = [g.name for g in body.vertex_groups]
hd = [i for i, n in enumerate(names) if n.startswith(('hand', 'index', 'middle', 'ring', 'pinky', 'thumb'))]; hs = set(hd); palm = {i for i in hd if names[i].startswith('hand')}
kd = KDTree(len(body.data.vertices)); [kd.insert(v.co, v.index) for v in body.data.vertices]; kd.balance()
g = body.copy(); g.data = body.data.copy(); g.modifiers.clear(); g.parent = None; g.name = 'gloves'; bpy.context.collection.objects.link(g)
wh = [sum(x.weight for x in v.groups if x.group in hs) for v in body.data.vertices]; wp = [sum(x.weight for x in v.groups if x.group in palm) for v in body.data.vertices]
for v in g.data.vertices: v.co = v.co + body.data.vertices[v.index].normal * (.0035 + .003 * wp[v.index])
import bmesh
def cut(o, test):
    bm = bmesh.new(); bm.from_mesh(o.data); bmesh.ops.delete(bm, geom=[v for v in bm.verts if not test(v)], context='VERTS'); bm.to_mesh(o.data); bm.free()
def fa(p):
    s = 'l' if p.x > 0 else 'r'; a, b = H['lowerarm_' + s], H['hand_' + s]; return (p - a).dot(b - a) / (b - a).length_squared
near = lambda p: kd.find(p)[1]
cut(g, lambda v: wh[v.index] > .02 and fa(v.co) > .74)
bm = bmesh.new(); bm.from_mesh(g.data); bmesh.ops.holes_fill(bm, edges=[e for e in bm.edges if e.is_boundary]); bm.to_mesh(g.data); bm.free()
m = g.modifiers.new('r', 'REMESH'); m.mode = 'VOXEL'; m.voxel_size = .0026; m = g.modifiers.new('s', 'SMOOTH'); m.factor = .5; m.iterations = 5; apply_mods(g); g.data.materials.clear()
def gcol(p):                                 # ладонь и пальцы — кожа, тыл — ткань
    s = 'l' if p.x > 0 else 'r'; i = near(p); w = {names[x.group]: x.weight for x in body.data.vertices[i].groups}
    j = [a for a in ('index', 'middle', 'ring', 'pinky') if any(k.startswith(a) for k in w)]
    a, b = H['middle_01_' + s], H['hand_' + s]; t = (p - b).dot(a - b) / (a - b).length_squared
    n = (H['index_01_' + s] - H['pinky_01_' + s]).cross(a - b).normalized() * (1 if s == 'l' else -1)
    side = (p - b).dot(n)
    if fa(p) > .97 and fa(p) < 1.03: return BLACK
    return SAND if side * GS > .004 else CHAR
GS = -1
finish(g, CHAR, .72, 0, None, gcol)

# ---------------------------------------------------------------- бафф, капюшон
up = (H['spine_03'] - H['pelvis']).normalized(); NK = H['neck_01']; nd = (H['Head'] - NK).normalized(); nf = V((0, -1, 0)); nf = (nf - nd * nf.dot(nd)).normalized(); X = V((1, 0, 0)); rs = []
for j in range(15):
    t = j / 14; row = []
    for i in range(48):
        th = i / 48 * math.tau; fo = .0035 * math.sin(j * 2.1 + 1.2 * math.sin(th * 2 + j)) + .002 * math.sin(th * 5 + j * 1.7)
        c = NK + nd * (-.02 + .115 * t) + nf * (.012 + .030 * t * t); o = nf * math.cos(th) + X * math.sin(th)
        row.append(c + o * (.073 - .004 * t + fo + (.008 * max(0, math.cos(th)) * t)) - nd * (.030 * t * max(0, -math.cos(th))) + nd * .012 * t * max(0, math.cos(th)))
    rs.append(row)
mk('buff', *loft(rs, cap=False), (.035, .10, .12), .95, 0, 'neck_01', 1, .004)
BJ = bvh(jacket); rs = []
for i in range(33):                          # капюшон свёрнут валиком за воротником
    a = -2.05 + 4.1 * i / 32; o = -nf * math.cos(a) + X * math.sin(a); k = math.cos(a * .62); c = NK + nd * (-.012 - .020 * k) + o * (.108 + .020 * k); row = []
    for q in range(16):
        b = q / 16 * math.tau; R = (.020 + .024 * k) * (1 + .13 * math.sin(3 * b + i * .55) + .08 * math.sin(a * 9 + b)); row.append(c + o * math.cos(b) * R * 1.05 + nd * math.sin(b) * R * .85 - nd * .02 * k * (math.cos(b) > 0) * math.cos(b))
    rs.append(row)
mk('hood', *loft(rs), (.54, .112, .024), .88, 0, 'spine_03', 1)

# ---------------------------------------------------------------- рюкзак и лямки
bk = V((0, 1, 0)); bk = (bk - up * bk.dot(up)).normalized(); P0 = H['pelvis']
def surf(h, x=0., o=.0):
    c = P0 + up * h + X * x; hit = BJ.ray_cast(c + bk * .6, -bk); return hit[0] + bk * o if hit[0] else c + bk * (.12 + o)
prof = [(.085, .085, .030), (.10, .118, .052), (.16, .138, .074), (.27, .142, .082), (.38, .138, .078), (.45, .124, .064), (.485, .095, .044), (.497, .05, .022)]
mid = sum((surf(h).dot(bk) for h in (.15, .25, .35, .42)), 0.) / 4
def pc(h): return P0 + up * h + bk * (mid - P0.dot(bk) + .006 + .02 * sm(.3, .5, h))
def pk(p): q = p - P0; return q.dot(X), q.dot(up), q.dot(bk)
GREEN = (.060, .085, .075)
def pcol(p):
    x, h, b = pk(p)
    if abs(h - .405) < .004 or abs(abs(x) - .098) < .003: return BLACK
    return tuple(c * .55 for c in GREEN) if h < .125 else None
mk('pack', *loft([ring(pc(h) + bk * d, X, bk, a, d, 4, 32) for h, a, d in prof]), GREEN, .82, 0, 'spine_03', 2, fn=pcol)
mk('pocket', *loft([ring(pc(h) + bk * (.145 + d * .5), X, bk, a, d, 4, 28) for h, a, d in ((.125, .060, .010), (.135, .088, .024), (.20, .096, .032), (.29, .092, .030), (.325, .075, .016))]), tuple(c * .8 for c in GREEN), .82, 0, 'spine_03', 2)
mk('zip', *tube([pc(.300) + bk * .185 + X * x - bk * abs(x) * .12 for x in (-.075, -.04, 0, .04, .075)], .003, 6), BLACK, .5, .3, 'spine_03', 1)
for sd in (-1, 1):
    mk('cs', *tube(crom([pc(.44) + bk * .02 + X * sd * .135, pc(.435) + bk * .10 + X * sd * .118, pc(.41) + bk * .162 + X * sd * .062, pc(.33) + bk * .182 + X * sd * .060, pc(.21) + bk * .186 + X * sd * .060, pc(.13) + bk * .165 + X * sd * .060], 5), .010, 6, flat=.3), BLACK, .8, 0, 'spine_03', 1)
    box('bk', pc(.36) + bk * .180 + X * sd * .061, X, up, bk, .015, .020, .005, BLACK, .4, 0, 'spine_03')
mk('loop', *tube(crom([pc(.485) + bk * .03 - X * .035, pc(.525) + bk * .035 - X * .022, pc(.525) + bk * .035 + X * .022, pc(.485) + bk * .03 + X * .035], 6), .006, 8), BLACK, .8, 0, 'spine_03', 1)
def strap(name, pts, w, col, th=.009, n=8, off=.004, closed=False):
    ps = crom(pts, n); nr = []; q = []
    for p in ps: c, nn, _, _ = BJ.find_nearest(p); ax = P0 + up * (p - P0).dot(up); nn = nn if nn.dot(c - ax) > 0 else -nn; q.append(c + nn * off); nr.append(nn)
    for _ in range(4):
        q = [q[0]] + [(q[i - 1] + q[i] * 2 + q[i + 1]) / 4 for i in range(1, len(q) - 1)] + [q[-1]]; nr = [nr[0]] + [(nr[i - 1] + nr[i] * 2 + nr[i + 1]).normalized() for i in range(1, len(nr) - 1)] + [nr[-1]]
    rs = []
    for i, p in enumerate(q):
        t = (q[min(i + 1, len(q) - 1)] - q[max(i - 1, 0)]).normalized(); s = t.cross(nr[i]).normalized(); ww = w(i / (len(q) - 1)) if callable(w) else w
        rs.append(ring(p + nr[i] * th * .5, s, nr[i], ww, th, 4, 12))
    return mk(name, *loft(rs), col, .85, 0, None, 1), q
for sd in (-1, 1):
    f = -bk
    _, q = strap('shoulder', [pc(.43) + X * sd * .065, P0 + up * .62 + bk * .07 + X * sd * .112, P0 + up * .66 + f * .0 + X * sd * .130, P0 + up * .52 + f * .16 + X * sd * .124, P0 + up * .34 + f * .18 + X * sd * .118, P0 + up * .22 + f * .15 + X * sd * .150],
        lambda t: .031 if t < .8 else .031 - .016 * (t - .8) / .2, CHAR, .011)
    strap('web', [P0 + up * .23 + f * .15 + X * sd * .148, P0 + up * .16 + f * .06 + X * sd * .20, P0 + up * .13 + bk * .04 + X * sd * .20, pc(.13) + X * sd * .12], .011, BLACK, .004)
_, q = strap('sternum', [P0 + up * .345 + f * .2 + X * x for x in (-.115, -.06, 0, .06, .115)], .010, BLACK, .005, off=.012)
box('clip', q[len(q) // 2] + f * .008, X, up, f, .020, .013, .005, ORANGE, .45, 0, 'spine_03')
# штаны под курткой не должны вылезать наружу
import collections
ec = collections.Counter(k for p in jacket.data.polygons for k in p.edge_keys); bd = [jacket.data.vertices[i].co for k, n in ec.items() if n == 1 for i in k]
kb = KDTree(len(bd)); [kb.insert(p, i) for i, p in enumerate(bd)]; kb.balance()
for v in pants.data.vertices:
    if (v.co - P0).dot(up) > -.16 and kb.find(BJ.find_nearest(v.co)[0])[2] > .012:
        c, nn, _, _ = BJ.find_nearest(v.co); ax = P0 + V((0, .01, 0)) + up * (v.co - P0).dot(up); nn = nn if nn.dot(c - ax) > 0 else -nn
        d = (v.co - c).dot(nn)
        if d > -.010 and (c - v.co).length < .06: v.co -= nn * (d + .010)
for s in 'lr':                                # и ботинок не должен протыкать штанину
    A = H['foot_' + s]; c = (H['calf_' + s] - A).normalized(); cf = next(o for o in PARTS if o.name == 'cuff_' + s); BC = bvh(cf)
    for v in pants.data.vertices:
        if (v.co.x > 0) != (s == 'l') or not -.02 < (v.co - A).dot(c) < .29: continue
        ax = A + c * (v.co - A).dot(c); o = v.co - ax; hit = BC.ray_cast(ax + o.normalized() * .25, -o.normalized())
        if hit[0]:
            need = (hit[0] - ax).length + .009
            if o.length < need: v.co = ax + o.normalized() * need
pants.data.update()
print('parts', len(PARTS), sum(len(o.data.vertices) for o in PARTS))
for o in bpy.data.objects:
    if o.type == 'MESH' and o not in PARTS and o not in (jacket, pants, body): o.hide_render = True
    if o in PARTS:
        o.data.materials.clear(); a = o.data.color_attributes['Mr'].data[0].color
        o.data.materials.append(mat('m_%s_%.2f_%.1f' % ('c', a[0], a[1]), (1, 1, 1), a[0], a[1], 'Col'))
shots('s3', [(.5, .1), (1.57, .05), (2.7, .2)], samples=12)
shots('s3h', [(.45, .05), (1.4, .1)], size=(640, 560), samples=16, target=tuple(H['Head'] + V((0, 0, .06))), dist=1.1)
save('s3')
