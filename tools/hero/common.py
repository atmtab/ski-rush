import bpy, math, os, sys
from mathutils import Vector as V, Matrix as M, Quaternion as Q
import numpy as np
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.environ.get('HERO_OUT', os.path.join(HERE, 'out'))
os.makedirs(OUT, exist_ok=True)

def active(o):
    bpy.ops.object.select_all(action='DESELECT'); o.select_set(True); bpy.context.view_layer.objects.active = o
def apply_mods(o):
    active(o)
    for m in list(o.modifiers): bpy.ops.object.modifier_apply(modifier=m.name)
def co(o):
    a = np.empty(len(o.data.vertices) * 3, 'f'); o.data.vertices.foreach_get('co', a); return a.reshape(-1, 3)
def set_co(o, a): o.data.vertices.foreach_set('co', np.asarray(a, 'f').ravel()); o.data.update()
def save(n): bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, n + '.blend'), compress=True)
def load(n): bpy.ops.wm.open_mainfile(filepath=os.path.join(OUT, n + '.blend'))
def mat(name, col, rough=0.7, metal=0.0, attr=None):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name); m.use_nodes = True
    b = next(n for n in m.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
    b.inputs['Base Color'].default_value = (*col, 1); b.inputs['Roughness'].default_value = rough; b.inputs['Metallic'].default_value = metal
    if attr:
        a = m.node_tree.nodes.new('ShaderNodeVertexColor'); a.layer_name = attr
        m.node_tree.links.new(a.outputs[0], b.inputs['Base Color'])
    return m

def shots(name, views, size=(480, 640), samples=12, target=(0, 0, 0.9), dist=3.4, lens=50):
    sc = bpy.context.scene; sc.render.engine = 'CYCLES'; sc.cycles.device = 'CPU'; sc.cycles.samples = samples
    sc.cycles.use_denoising = False; sc.render.resolution_x, sc.render.resolution_y = size; sc.render.resolution_percentage = 100
    if not sc.world: sc.world = bpy.data.worlds.new('w')
    sc.world.use_nodes = True
    for n in sc.world.node_tree.nodes:
        if n.type == 'BACKGROUND': n.inputs[0].default_value = (0.55, 0.65, 0.8, 1); n.inputs[1].default_value = 0.7
    sun = bpy.data.objects.get('_sun')
    if not sun:
        sun = bpy.data.objects.new('_sun', bpy.data.lights.new('_sun', 'SUN')); sc.collection.objects.link(sun); sun.data.energy = 3.2; sun.data.angle = 0.05
        cam = bpy.data.objects.new('_cam', bpy.data.cameras.new('_cam')); sc.collection.objects.link(cam); sc.camera = cam
    sun.rotation_euler = (0.75, 0.25, -0.6); cam = bpy.data.objects['_cam']; cam.data.lens = lens
    t = V(target); files = []
    for i, (yaw, el) in enumerate(views):   # yaw 0 — спереди
        d = V((math.sin(yaw) * math.cos(el), -math.cos(yaw) * math.cos(el), math.sin(el)))
        cam.location = t + d * dist; cam.rotation_euler = (-d).to_track_quat('-Z', 'Y').to_euler()
        sun.rotation_euler = (0.8, 0.1, yaw + 0.7)
        sc.render.filepath = os.path.join(OUT, f'_{name}{i}.png'); bpy.ops.render.render(write_still=True); files.append(sc.render.filepath)
    from PIL import Image
    ims = [Image.open(f) for f in files]; w = Image.new('RGB', (sum(i.width for i in ims), ims[0].height)); x = 0
    for i in ims: w.paste(i, (x, 0)); x += i.width
    w.save(os.path.join(OUT, name + '.jpg'), quality=90)
    for f in files: os.remove(f)
