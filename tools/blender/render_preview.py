"""
Vorschau-Bilder der Spiel-Animationen in Blender.

Lädt die exportierten Modelle (assets/ak47/AK47.fbx, assets/arms/Arms.fbx) und stellt
Szenen nach, wie sie der Roblox-Code erzeugt – mit denselben Keyframes wie in
src/client/Viewmodel.luau:
  1. First Person ruhig            2. Schuss (Rückstoß, Mündungsfeuer, Hülse)
  3. Nachladen: Magazin raus       4. Nachladen: neues Magazin kommt
  5. Leer nachladen: Spannhebel    6. Block-Avatar-Gegner mit Blut an der Wand

Ausführen:  python tools/blender/render_preview.py <repo-ordner>   (pip-Paket "bpy")
"""

import math
import os
import re
import sys

import bpy  # vor bmesh/mathutils importieren
from mathutils import Euler, Matrix, Quaternion, Vector

argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else sys.argv[1:]
ROOT = os.path.abspath(next((a for a in argv if not a.startswith("--")), "."))
STUD = 0.28
OUT = os.path.join(ROOT, "docs")
SAMPLES = 48

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene

# ── Daten aus AK47MeshData.luau ─────────────────────────────────────────
src = open(os.path.join(ROOT, "src/shared/AK47MeshData.luau"), encoding="utf-8").read()
DATA = {}
for name, x, y, z in re.findall(r"(\w+) = Vector3\.new\(([-\d.]+), ([-\d.]+), ([-\d.]+)\)", src):
    DATA[name] = Vector((float(x), float(y), float(z)))
for name, v in re.findall(r"(\w+) = ([-\d.]+),", src):
    DATA[name] = float(v)


def to_bl(v):  # Roblox-Achsen -> Blender-Achsen
    return Vector((v.x, -v.z, v.y))


def to_rbx(v):
    return Vector((v.x, v.z, -v.y))


CONV = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))  # rbx -> bl
CONV_INV = CONV.inverted()


# ── Modelle laden & in Meter-Koordinaten des Original-Modells bringen ─────
def import_fbx(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.fbx(filepath=path, axis_forward="-Z", axis_up="Y")
    new = [o for o in bpy.data.objects if o not in before]
    meshes = []
    for o in new:
        if o.type == "MESH":
            mw = o.matrix_world.copy()
            o.parent = None
            o.data.transform(mw)
            o.matrix_world = Matrix.Identity(4)
            meshes.append(o)
    for o in new:
        if o.type != "MESH":
            bpy.data.objects.remove(o)
    return {o.name.split(".")[0]: o for o in meshes}


def bbox(objs):
    vs = [v.co for o in objs for v in o.data.vertices]
    lo = Vector((min(v.x for v in vs), min(v.y for v in vs), min(v.z for v in vs)))
    hi = Vector((max(v.x for v in vs), max(v.y for v in vs), max(v.z for v in vs)))
    return lo, hi


def normalize(objs, ref, expected_len_y):
    lo, hi = bbox([ref])
    k = expected_len_y / (hi - lo).y
    for o in objs:
        o.data.transform(Matrix.Scale(k, 4))
    print(f"  Skalierung x{k:.4f}")


gun = import_fbx(os.path.join(ROOT, "assets/ak47/AK47.fbx"))
normalize(gun.values(), gun["Receiver"], DATA["ReceiverSize"].z * STUD)
arms = import_fbx(os.path.join(ROOT, "assets/arms/Arms.fbx"))
normalize(arms.values(), arms["ArmsRef"], DATA["ArmsRefSize"].z * STUD)
arms["ArmsRef"].hide_render = True
print("Geladen:", sorted(gun), sorted(arms))

lo, hi = bbox([gun["Receiver"]])
RECV_C = (lo + hi) / 2
GRIP_BL = RECV_C + to_bl(DATA["GripOffset"]) * STUD
G_RBX = to_rbx(GRIP_BL)
MUZZLE_H = (DATA["MuzzleOffset"] - DATA["GripOffset"]) * STUD  # im Griff-Raum (Roblox-Achsen, m)
EJECT_H = (DATA["EjectOffset"] - DATA["GripOffset"]) * STUD

# Magazin-Drehpunkt (vordere Oberkante) im Griff-Raum
mag_pts = [to_rbx(v.co) - G_RBX for v in gun["Mag"].data.vertices]
MAG_PIVOT = Vector((0, max(p.y for p in mag_pts), min(p.z for p in mag_pts)))

def center_h(o):  # bbox-Mitte eines Teils im Griff-Raum (Roblox-Achsen, m)
    l, h = bbox([o])
    return to_rbx((l + h) / 2) - G_RBX


HAND_REST = center_h(arms["GloveL"])
ELBOW = center_h(arms["SleeveL"]) * 2 - HAND_REST


def left_cf(delta_studs):
    d = delta_studs * STUD
    a = HAND_REST - ELBOW
    b = HAND_REST + d - ELBOW
    rot = a.rotation_difference(b).to_matrix().to_4x4()
    slide = (HAND_REST + d) - (ELBOW + rot.to_3x3() @ a)
    return Matrix.Translation(slide) @ Matrix.Translation(ELBOW) @ rot @ Matrix.Translation(-ELBOW)


# ── CFrame-Helfer (Roblox-Achsen, Verschiebungen in Studs) ────────────────
def cf(x=0.0, y=0.0, z=0.0):
    return Matrix.Translation(Vector((x, y, z)) * STUD)


def deg(x, y, z):
    return (Matrix.Rotation(math.radians(x), 4, "X") @ Matrix.Rotation(math.radians(y), 4, "Y")
            @ Matrix.Rotation(math.radians(z), 4, "Z"))


def lerp(a, b, u):
    la, ra, _ = a.decompose()
    lb, rb, _ = b.decompose()
    return Matrix.Translation(la.lerp(lb, u)) @ ra.slerp(rb, u).to_matrix().to_4x4()


def ease(u):
    return u * u * (3 - 2 * u)


def sample(keys, t):
    if t <= keys[0][0]:
        return keys[0][1]
    for (ta, a), (tb, b) in zip(keys, keys[1:]):
        if t <= tb:
            u = ease((t - ta) / (tb - ta))
            return lerp(a, b, u) if isinstance(a, Matrix) else a + (b - a) * u
    return keys[-1][1]


I = Matrix.Identity(4)
# Keyframes 1:1 aus Viewmodel.luau
HOLD = cf(-0.12, 0.10, 0.02) @ deg(5, -4, -24)
GUN_TACTICAL = [(0.00, I), (0.12, HOLD), (0.40, HOLD @ deg(-2, 0, -2)),
                (0.52, HOLD @ cf(0, 0.07, -0.02) @ deg(6, 0, 3)), (0.58, HOLD), (0.80, I), (1.00, I)]
GUN_EMPTY = [(0.00, I), (0.12, HOLD), (0.40, HOLD @ deg(-2, 0, -2)),
             (0.52, HOLD @ cf(0, 0.07, -0.02) @ deg(6, 0, 3)), (0.60, HOLD),
             (0.68, cf(-0.05, 0.04, 0.03) @ deg(3, 12, 14)), (0.75, cf(-0.05, 0.02, 0.08) @ deg(5, 12, 16)),
             (0.80, cf(-0.05, 0.06, -0.03) @ deg(1, 12, 13)), (0.92, I), (1.00, I)]
MAG = [(0.00, I), (0.14, I), (0.22, deg(18, 0, 0)), (0.30, cf(0, -1.2, 0.1) @ deg(25, 0, 0)),
       (0.40, cf(0, -1.4, 0.2) @ deg(30, 0, 5)), (0.48, deg(18, 0, 0)), (0.55, I), (1.00, I)]
V = Vector
GRAB_MAG = V((0.08, -0.30, 0.78))
CHARGE = V((0.30, 0.0, 0.59))
Z0 = V((0, 0, 0))
LEFT_TACTICAL = [(0.00, Z0), (0.16, Z0), (0.24, GRAB_MAG), (0.32, V((0, -1.7, 0.5))), (0.40, V((0, -1.3, 0.6))),
                 (0.48, GRAB_MAG), (0.55, GRAB_MAG + V((0, 0.06, -0.03))), (0.68, Z0), (1.00, Z0)]
LEFT_EMPTY = LEFT_TACTICAL[:7] + [(0.66, CHARGE), (0.75, CHARGE + V((0, 0, 0.38))),
                                  (0.79, CHARGE + V((0, 0.12, 0.30))), (0.92, Z0), (1.00, Z0)]
BOLT_EMPTY = [(0.00, 0.0), (0.69, 0.0), (0.75, 1.0), (0.765, 1.0), (0.785, 0.0), (1.00, 0.0)]
BOLT_TRAVEL = 0.38

VM = cf(*DATA["ViewmodelOffset"]) @ deg(0, DATA["ViewmodelYaw"], DATA["ViewmodelRoll"])
GUN_PARTS = [n for n in gun if n not in ("Mag", "Bolt")]  # alles, was fest am Griff hängt


def place(objs_matrix):
    for o, m in objs_matrix:
        o.matrix_world = m


def world(handle_rbx, local=I):
    """Modell-Koordinaten (Blender) -> Welt, für ein Teil mit Zusatz-Transform im Griff-Raum."""
    return CONV @ handle_rbx @ local @ Matrix.Translation(-G_RBX) @ CONV_INV


# ── Materialien & Hilfsobjekte ───────────────────────────────────────────
def mat(name, color, rough=0.5, metal=0.0, emit=None, alpha=1.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    p = m.node_tree.nodes["Principled BSDF"]
    p.inputs["Base Color"].default_value = (*color, 1)
    p.inputs["Roughness"].default_value = rough
    p.inputs["Metallic"].default_value = metal
    if emit:
        p.inputs["Emission Color"].default_value = (*emit[0], 1)
        p.inputs["Emission Strength"].default_value = emit[1]
    if alpha < 1:
        p.inputs["Alpha"].default_value = alpha
    return m


def cube(name, size, matrix, material):
    bpy.ops.mesh.primitive_cube_add(size=1)
    o = bpy.context.active_object
    o.name = name
    o.scale = size
    bpy.ops.object.transform_apply(scale=True)
    o.matrix_world = matrix
    o.data.materials.append(material)
    return o


def cylinder(name, radius, depth, matrix, material):
    bpy.ops.mesh.primitive_cylinder_add(radius=radius, depth=depth, vertices=24)
    o = bpy.context.active_object
    o.name = name
    o.matrix_world = matrix
    o.data.materials.append(material)
    return o


FLASH_CORE = mat("FlashCore", (1, 0.9, 0.6), emit=((1, 0.85, 0.5), 40))
FLASH_PRONG = mat("FlashProng", (1, 0.6, 0.2), emit=((1, 0.55, 0.15), 30))
BRASS = mat("Brass", (0.77, 0.59, 0.24), 0.3, 1.0)

# Mündungsfeuer & Hülse (werden nur im Schuss-Bild gezeigt)
flash_objs = [cube("Flash", Vector((0.22, 0.45, 0.22)) * STUD, I, FLASH_CORE)]
for i in range(3):
    flash_objs.append(cube(f"Prong{i}", Vector((0.05, 0.05, 0.55)) * STUD, I, FLASH_PRONG))
shell = cylinder("Shell", 0.0225 * STUD * 2 / 2, 0.14 * STUD, I, BRASS)
light_data = bpy.data.lights.new("FlashLight", "POINT")
light_data.energy = 40
light_data.color = (1, 0.7, 0.4)
flash_light = bpy.data.objects.new("FlashLight", light_data)
scene.collection.objects.link(flash_light)


def show_shot(handle_rbx, visible):
    for o in flash_objs + [shell, flash_light]:
        o.hide_render = not visible
    if not visible:
        return
    m = MUZZLE_H
    flash_objs[0].matrix_world = CONV @ handle_rbx @ Matrix.Translation(m + Vector((0, 0, -0.2 * STUD))) @ CONV_INV
    for i, o in enumerate(flash_objs[1:]):
        rot = Matrix.Rotation(math.radians(60 * i + 15), 4, "Z")
        o.matrix_world = CONV @ handle_rbx @ Matrix.Translation(m + Vector((0, 0, -0.12 * STUD))) @ rot @ CONV_INV
    flash_light.location = (CONV @ handle_rbx @ Matrix.Translation(m)).to_translation()
    e = EJECT_H + Vector((0.32, 0.18, 0.05)) * STUD  # Hülse schon ein Stück rausgeflogen
    shell.matrix_world = CONV @ handle_rbx @ Matrix.Translation(e) @ deg(20, 60, 90) @ CONV_INV


def pose(gun_extra=I, mag_cf=I, left_cf=I, bolt=0.0, shot=False, mag_hidden=False):
    h = VM @ gun_extra
    for n in GUN_PARTS:
        gun[n].matrix_world = world(h)
    gun["Bolt"].matrix_world = world(h, Matrix.Translation(Vector((0, 0, BOLT_TRAVEL * STUD * bolt))))
    gun["Mag"].matrix_world = world(h, Matrix.Translation(MAG_PIVOT) @ mag_cf @ Matrix.Translation(-MAG_PIVOT))
    gun["Mag"].hide_render = mag_hidden
    for n in ("GloveR", "SleeveR"):
        arms[n].matrix_world = world(h)
    for n in ("GloveL", "SleeveL"):
        arms[n].matrix_world = world(h, left_cf)
    show_shot(h, shot)


# ── Umgebung ─────────────────────────────────────────────────────────────
def setup_world():
    w = bpy.data.worlds.new("World")
    scene.world = w
    w.use_nodes = True
    nt = w.node_tree
    nt.nodes.clear()
    tc = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(tc.outputs["Generated"], sep.inputs[0])
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    nt.links.new(sep.outputs["Z"], ramp.inputs["Fac"])
    ramp.color_ramp.elements[0].color = (0.8, 0.72, 0.58, 1)
    ramp.color_ramp.elements[1].color = (0.06, 0.18, 0.6, 1)
    bg = nt.nodes.new("ShaderNodeBackground")
    nt.links.new(ramp.outputs["Color"], bg.inputs["Color"])
    out = nt.nodes.new("ShaderNodeOutputWorld")
    nt.links.new(bg.outputs[0], out.inputs["Surface"])
    sun_data = bpy.data.lights.new("Sun", "SUN")
    sun_data.energy = 4.5
    sun_data.angle = math.radians(2)
    sun = bpy.data.objects.new("Sun", sun_data)
    sun.rotation_euler = Euler((math.radians(50), 0, math.radians(140)))
    scene.collection.objects.link(sun)


setup_world()
CONCRETE = mat("Concrete", (0.42, 0.42, 0.44), 0.9)
WALL = mat("Wall", (0.55, 0.53, 0.5), 0.85)
ground = cube("Ground", (60, 60, 0.2), Matrix.Translation((0, 0, -4.5 * STUD - 0.1)), CONCRETE)

cam_data = bpy.data.cameras.new("Cam")
cam = bpy.data.objects.new("Cam", cam_data)
scene.collection.objects.link(cam)
scene.camera = cam
cam_data.lens_unit = "FOV"
cam_data.sensor_fit = "VERTICAL"
cam_data.angle = math.radians(75)
cam_data.clip_start = 0.01
cam.location = (0, 0, 0)
cam.rotation_euler = Euler((math.radians(90), 0, 0))

scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
scene.cycles.samples = SAMPLES
scene.cycles.use_denoising = True
scene.render.resolution_x = 1280
scene.render.resolution_y = 720
scene.view_settings.view_transform = "AgX"
scene.view_settings.look = "AgX - Medium High Contrast"
scene.render.image_settings.file_format = "PNG"


def render(name):
    path = os.path.join(OUT, name)
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    print("Render:", path)
    return path


frames = []
# 1) ruhig
pose()
frames.append(render("preview-1-idle.png"))
# 2) Schuss: Federn auf dem Höhepunkt (ca. 0,1 Studs zurück, ~4° hoch), Verschluss hinten
pose(gun_extra=cf(0.02, 0.05, 0.11) @ Matrix.Rotation(0.07, 4, "X") @ Matrix.Rotation(0.03, 4, "Z"), bolt=1.0, shot=True)
frames.append(render("preview-2-shot.png"))
# 3) Nachladen: Magazin rausgekippt
t = 0.24
pose(sample(GUN_TACTICAL, t), sample(MAG, t), left_cf(sample(LEFT_TACTICAL, t)))
frames.append(render("preview-3-reload-mag-out.png"))
# 4) Nachladen: neues Magazin wird eingehakt
t = 0.47
pose(sample(GUN_TACTICAL, t), sample(MAG, t), left_cf(sample(LEFT_TACTICAL, t)))
frames.append(render("preview-4-reload-new-mag.png"))
# 5) Leer nachladen: Spannhebel gezogen
t = 0.755
pose(sample(GUN_EMPTY, t), sample(MAG, t), left_cf(sample(LEFT_EMPTY, t)), sample(BOLT_EMPTY, t))
frames.append(render("preview-5-reload-charging.png"))

# ── 6) Block-Avatar mit AK & Blut an der Wand ───────────────────────────
for o in list(arms.values()):
    o.hide_render = True
show_shot(I, False)

SKIN = mat("Skin", (0.82, 0.55, 0.38), 0.6)
SHIRT = mat("Shirt", (0.035, 0.05, 0.11), 0.7)
PANTS = mat("Pants", (0.025, 0.025, 0.03), 0.7)
GLOVE = mat("GloveMat", (0.06, 0.06, 0.07), 0.6)
VEST = mat("Vest", (0.07, 0.09, 0.045), 0.8)
BLACK = mat("Black", (0.01, 0.01, 0.01), 0.5)
BLOOD = mat("Blood", (0.14, 0.004, 0.004), 0.3)

root = Matrix.Translation(Vector((0, 3 * STUD, 0)))  # Roblox-Raum: Gegner schaut nach -Z


def rbx_box(name, size_studs, cfm, material):
    s = Vector(size_studs) * STUD
    return cube(name, Vector((s.x, s.z, s.y)), CONV @ cfm @ CONV_INV, material)


def mk(m):  # Roblox-CFrame (Studs) relativ zum Root
    return root @ m


rbx_box("Torso", (2, 2, 1), mk(I), SHIRT)
head = mk(cf(0, 1.6, 0))
rbx_box("Head", (1.2, 1.2, 1.2), head, SKIN)
for x in (-0.22, 0.22):  # Gesicht
    rbx_box("Eye", (0.12, 0.2, 0.02), head @ cf(x, 0.12, -0.6), BLACK)
rbx_box("Mouth", (0.42, 0.06, 0.02), head @ cf(0, -0.22, -0.6), BLACK)
rbx_box("LegR", (1, 2, 1), mk(cf(0.5, -2, 0)), PANTS)
rbx_box("LegL", (1, 2, 1), mk(cf(-0.5, -2, 0)), PANTS)
arm_r = mk(cf(1.5, 0.5, 0) @ deg(90, 0, 0) @ cf(0, -0.5, 0))
arm_l = mk(cf(-1.5, 0.5, 0) @ deg(0, -35, 0) @ deg(90, 0, 0) @ cf(0, -0.5, 0))
for arm in (arm_r, arm_l):
    rbx_box("Arm", (1, 2, 1), arm, SHIRT)
    rbx_box("Glove", (1.06, 0.55, 1.06), arm @ cf(0, -0.75, 0), GLOVE)
rbx_box("Vest", (2.1, 1.4, 1.12), mk(cf(0, 0.15, 0)), VEST)
gun_h = mk(cf(0.75, 0.45, -1.75))
for n, o in gun.items():
    o.matrix_world = world(gun_h)
    o.hide_render = False

# Wand hinter dem Gegner (Roblox +Z = hinter ihm) mit Blutspritzern, Flecken am Boden
wall_z = 7.0
cube("WallBack", Vector((14, 0.6, 12)) * STUD, CONV @ Matrix.Translation(Vector((0, 2, wall_z)) * STUD) @ CONV_INV, WALL)
import random

random.seed(4)


def splat(center_rbx, normal_axis, size):
    for i in range(random.randint(3, 5)):
        r = size * random.uniform(0.35, 1.0)
        off = Vector((random.uniform(-0.4, 0.4) * size, random.uniform(-0.4, 0.4) * size, 0))
        if normal_axis == "Z":  # Wand
            p = center_rbx + Vector((off.x, off.y, -0.012 * i))
            m = Matrix.Translation(p * STUD) @ Matrix.Rotation(math.radians(90), 4, "X")
        else:  # Boden
            p = center_rbx + Vector((off.x, 0.01 * i, off.y))
            m = Matrix.Translation(p * STUD)
        cylinder("Splat", r * STUD / 2, 0.02 * STUD, CONV @ m @ CONV_INV if normal_axis == "Z" else
                 CONV @ m @ CONV_INV @ Matrix.Rotation(0, 4, "X"), BLOOD)


splat(Vector((0.3, 4.6, wall_z - 0.31)), "Z", 1.4)
splat(Vector((-0.6, 3.9, wall_z - 0.31)), "Z", 0.8)
splat(Vector((0.8, 0.02, 2.2)), "Y", 1.1)
for _ in range(10):  # fliegende Tropfen
    p = Vector((random.uniform(-0.6, 0.9), random.uniform(3.8, 5.0), random.uniform(0.8, 3.5)))
    cube("Drop", Vector((0.1, 0.1, 0.1)) * STUD, CONV @ Matrix.Translation(p * STUD) @ CONV_INV, BLOOD)

ground.location.z = -0.1
cam_data.angle = math.radians(55)
cam_rbx = Vector((-5.5, 4.6, -11.0)) * STUD
cam.location = to_bl(cam_rbx)
target = to_bl(Vector((0.3, 3.4, 1.5)) * STUD)
cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
frames.append(render("preview-6-enemy-blood.png"))
print("Fertig.")
