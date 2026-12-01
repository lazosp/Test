"""
AK-47 + First-Person-Hände für Roblox – komplett prozedural in Blender erzeugt.

Erzeugt:
  assets/ak47/AK47.fbx          Waffe (MeshParts: Receiver, Barrel, Wood, Mag)
  assets/ak47/textures/*.png    PBR-Texturen (Color, Normal, Roughness, Metalness)
  assets/arms/Arms.fbx          Hände/Ärmel (MeshParts: GloveL/R, SleeveL/R, ArmsRef)
  assets/arms/textures/*.png
  src/shared/AK47MeshData.luau  Maße/Offsets für den Roblox-Code
  docs/ak47-render-*.png        Vorschaubilder

Ausführen (eins von beiden):
  blender -b -P tools/blender/build_ak47.py -- <repo-ordner> [--quick] [--no-render]
  python tools/blender/build_ak47.py <repo-ordner>      (mit pip-Paket "bpy")

Koordinaten in Blender: X = rechts, +Y = Laufrichtung (vorne), Z = oben, Einheit Meter.
Beim Export wird nach Roblox umgerechnet (-Z vorne, Y oben) und auf Studs skaliert.
"""

import math
import os
import sys

import bpy  # muss vor bmesh/mathutils importiert werden
import bmesh
from mathutils import Euler, Matrix, Vector

argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else sys.argv[1:]
ROOT = os.path.abspath(next((a for a in argv if not a.startswith("--")), "."))
QUICK = "--quick" in argv
RENDER = "--no-render" not in argv
TEX = 512 if QUICK else 1024
STUD = 0.28  # 1 Stud = 0,28 m
# Position des Griffs relativ zur Kamera im Spiel (Studs) + Drehung (Grad: Gieren, Rollen).
# Wird auch in AK47MeshData.luau geschrieben, damit Spiel und Vorschau übereinstimmen.
_vm = [float(v) for v in os.environ.get("VM", "0.42,-0.46,-0.55,4,-3").split(",")]
VM_OFFSET, VM_YAW, VM_ROLL = Vector(_vm[:3]), _vm[3], _vm[4]
TRI_LIMIT = 19000  # Roblox-Limit pro MeshPart ist 20k Dreiecke

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene

CHANNELS = {}  # Materialname -> Sockets für das Baken


# ════════════════════════════════════════════════════════════════════
# Geometrie-Helfer (alles direkt in Weltkoordinaten)
# ════════════════════════════════════════════════════════════════════

def mesh_obj(name, bm):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    scene.collection.objects.link(ob)
    return ob


def add_bevel(ob, width, segments=3, angle=40):
    m = ob.modifiers.new("Bevel", "BEVEL")
    m.width = width
    m.segments = segments
    m.limit_method = "ANGLE"
    m.angle_limit = math.radians(angle)
    return ob


def box(name, size, center, rot=(0, 0, 0), bevel=0.0012, seg=3, slant=None):
    """Quader. slant=(punkt, normale) schneidet eine Ecke schräg ab (z. B. AKM-Gasblock)."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    mat = Matrix.Translation(center) @ Euler([math.radians(a) for a in rot]).to_matrix().to_4x4()
    for v in bm.verts:
        v.co = mat @ Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
    if slant:
        co, no = slant
        res = bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:],
                                     plane_co=co, plane_no=Vector(no).normalized(), clear_outer=True)
        edges = [e for e in res["geom_cut"] if isinstance(e, bmesh.types.BMEdge)]
        bmesh.ops.holes_fill(bm, edges=edges)
    ob = mesh_obj(name, bm)
    if bevel:
        add_bevel(ob, bevel, seg)
    return ob


def cylinder(name, radius, p0, p1, segments=32, bevel=0.0007, radius2=None, slant=None):
    """Zylinder von p0 nach p1. slant=(punkt, normale) schneidet schräg ab (Mündungsbremse)."""
    p0, p1 = Vector(p0), Vector(p1)
    d = p1 - p0
    bm = bmesh.new()
    bmesh.ops.create_cone(
        bm, cap_ends=True, cap_tris=False, segments=segments,
        radius1=radius, radius2=radius2 if radius2 else radius, depth=d.length,
    )
    rot = Vector((0, 0, 1)).rotation_difference(d.normalized()).to_matrix().to_4x4()
    bmesh.ops.transform(bm, matrix=Matrix.Translation((p0 + p1) / 2) @ rot, verts=bm.verts)
    if slant:
        co, no = slant
        res = bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:],
                                     plane_co=co, plane_no=Vector(no).normalized(), clear_outer=True)
        edges = [e for e in res["geom_cut"] if isinstance(e, bmesh.types.BMEdge)]
        bmesh.ops.holes_fill(bm, edges=edges)
    ob = mesh_obj(name, bm)
    if bevel:
        add_bevel(ob, bevel, 2, 30)
    return ob


def superellipse(n, p):
    pts = []
    for j in range(n):
        t = 2 * math.pi * j / n
        c, s = math.cos(t), math.sin(t)
        pts.append((math.copysign(abs(c) ** (2 / p), c), math.copysign(abs(s) ** (2 / p), s)))
    return pts


def arch(n, p):
    """Profil mit flachem Boden und gewölbter Oberseite (Staubschutzdeckel, oberer Handschutz)."""
    half = n * 2 // 3
    pts = []
    for j in range(half + 1):
        t = math.pi * j / half
        c, s = math.cos(t), math.sin(t)
        pts.append((math.copysign(abs(c) ** (2 / p), c), -1 + 2 * abs(s) ** (2 / p)))
    rest = n - len(pts)
    for j in range(1, rest + 1):
        pts.append((-1 + 2 * j / (rest + 1), -1))
    return pts


def loft(name, sections, profile, cap=True):
    """sections: (mitte, breiten-richtung, höhen-richtung, breite, höhe)"""
    bm = bmesh.new()
    rings = []
    for c, wd, hd, w, h in sections:
        c, wd, hd = Vector(c), Vector(wd).normalized(), Vector(hd).normalized()
        rings.append([bm.verts.new(c + wd * (x * w / 2) + hd * (y * h / 2)) for x, y in profile])
    n = len(profile)
    for a, b in zip(rings, rings[1:]):
        for j in range(n):
            bm.faces.new((a[j], a[(j + 1) % n], b[(j + 1) % n], b[j]))
    if cap:
        caps = [bm.faces.new(list(reversed(rings[0]))), bm.faces.new(rings[-1])]
        bmesh.ops.triangulate(bm, faces=caps)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return mesh_obj(name, bm)


def catmull(points, steps=8):
    pts = [Vector(p) for p in points]
    pts = [pts[0]] + pts + [pts[-1]]
    out = []
    for i in range(1, len(pts) - 2):
        p0, p1, p2, p3 = pts[i - 1], pts[i], pts[i + 1], pts[i + 2]
        for k in range(steps):
            t = k / steps
            t2, t3 = t * t, t * t * t
            out.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (-p0 + 3 * p1 - 3 * p2 + p3) * t3))
    out.append(pts[-2])
    return out


def sweep(name, path, width, height, profile, xdir=(1, 0, 0), widths=None, heights=None):
    X = Vector(xdir)
    secs = []
    for i, p in enumerate(path):
        t = (Vector(path[min(i + 1, len(path) - 1)]) - Vector(path[max(i - 1, 0)])).normalized()
        hd = t.cross(X).normalized()
        secs.append((p, X, hd, widths[i] if widths else width, heights[i] if heights else height))
    return loft(name, secs, profile)


# ════════════════════════════════════════════════════════════════════
# Materialien (prozedural, werden danach in Texturen gebacken)
# ════════════════════════════════════════════════════════════════════

def socket_in(n, ident):
    return next(s for s in n.inputs if s.identifier == ident)


def socket_out(n, ident):
    return next(s for s in n.outputs if s.identifier == ident)


class NT:
    def __init__(self, mat):
        mat.use_nodes = True
        self.mat = mat
        self.nt = mat.node_tree
        self.nt.nodes.clear()
        self.obj = self.new("ShaderNodeTexCoord").outputs["Object"]

    def new(self, t, **props):
        n = self.nt.nodes.new(t)
        for k, v in props.items():
            setattr(n, k, v)
        return n

    def link(self, a, b):
        if isinstance(a, (int, float)):
            b.default_value = a
        elif isinstance(a, tuple):
            b.default_value = a if len(a) == 4 or b.type != "RGBA" else (*a, 1)
        else:
            self.nt.links.new(a, b)

    def math(self, op, a, b=None, c=None, clamp=False):
        n = self.new("ShaderNodeMath", operation=op, use_clamp=clamp)
        for i, v in enumerate((a, b, c)):
            if v is not None:
                self.link(v, n.inputs[i])
        return n.outputs[0]

    def mapping(self, vec, scale=(1, 1, 1), loc=(0, 0, 0)):
        n = self.new("ShaderNodeMapping")
        self.link(vec, n.inputs["Vector"])
        n.inputs["Scale"].default_value = scale
        n.inputs["Location"].default_value = loc
        return n.outputs[0]

    def noise(self, vec, scale, detail=4.0, rough=0.5, distortion=0.0):
        n = self.new("ShaderNodeTexNoise")
        self.link(vec, n.inputs["Vector"])
        n.inputs["Scale"].default_value = scale
        n.inputs["Detail"].default_value = detail
        n.inputs["Roughness"].default_value = rough
        n.inputs["Distortion"].default_value = distortion
        return n.outputs["Fac"]

    def ramp(self, fac, stops):
        n = self.new("ShaderNodeValToRGB")
        self.link(fac, n.inputs["Fac"])
        els = n.color_ramp.elements
        while len(els) < len(stops):
            els.new(0.5)
        for el, (pos, col) in zip(els, stops):
            el.position = pos
            el.color = col if len(col) == 4 else (*col, 1) if isinstance(col, tuple) else (col, col, col, 1)
        return n.outputs["Color"]

    def mix(self, fac, a, b):
        n = self.new("ShaderNodeMix", data_type="RGBA")
        self.link(fac, socket_in(n, "Factor_Float"))
        self.link(a, socket_in(n, "A_Color"))
        self.link(b, socket_in(n, "B_Color"))
        return socket_out(n, "Result_Color")

    def mixf(self, fac, a, b):
        n = self.new("ShaderNodeMix", data_type="FLOAT")
        self.link(fac, socket_in(n, "Factor_Float"))
        self.link(a, socket_in(n, "A_Float"))
        self.link(b, socket_in(n, "B_Float"))
        return socket_out(n, "Result_Float")

    def edge_mask(self, radius, sharpness, breakup=None):
        bev = self.new("ShaderNodeBevel", samples=8)
        bev.inputs["Radius"].default_value = radius
        geo = self.new("ShaderNodeNewGeometry")
        dot = self.new("ShaderNodeVectorMath", operation="DOT_PRODUCT")
        self.link(bev.outputs["Normal"], dot.inputs[0])
        self.link(geo.outputs["Normal"], dot.inputs[1])
        e = self.math("SUBTRACT", 1.0, dot.outputs["Value"])
        e = self.math("MULTIPLY", e, sharpness, clamp=True)
        if breakup is not None:
            e = self.math("MULTIPLY", e, breakup, clamp=True)
        return e

    def ao(self, distance):
        n = self.new("ShaderNodeAmbientOcclusion", samples=12)
        n.inputs["Distance"].default_value = distance
        return n.outputs["AO"]

    def finish(self, color, rough, metal, height, bump_strength=0.4, bump_dist=0.0004):
        p = self.new("ShaderNodeBsdfPrincipled")
        self.link(color, p.inputs["Base Color"])
        self.link(rough, p.inputs["Roughness"])
        self.link(metal, p.inputs["Metallic"])
        bump = self.new("ShaderNodeBump")
        bump.inputs["Strength"].default_value = bump_strength
        bump.inputs["Distance"].default_value = bump_dist
        self.link(height, bump.inputs["Height"])
        self.link(bump.outputs["Normal"], p.inputs["Normal"])
        out = self.new("ShaderNodeOutputMaterial")
        self.link(p.outputs[0], out.inputs["Surface"])
        CHANNELS[self.mat.name] = dict(color=color, rough=rough, metal=metal, principled=p, out=out)
        return self.mat


def mat_steel(name, base=(0.022, 0.022, 0.025), wear=(0.20, 0.20, 0.21), rough=0.42):
    m = NT(bpy.data.materials.new(name))
    fine = m.noise(m.obj, 90, 10, 0.6)
    blotch = m.noise(m.obj, 9, 3, 0.5)
    scratch = m.noise(m.mapping(m.obj, (1100, 30, 1100)), 1.0, 2, 0.5)
    scratch = m.ramp(scratch, [(0.70, (0, 0, 0)), (0.73, (1, 1, 1))])
    breakup = m.ramp(m.noise(m.obj, 45, 6, 0.6), [(0.42, (0, 0, 0)), (0.6, (1, 1, 1))])
    edge = m.edge_mask(0.0010, 9, breakup)
    ao = m.ao(0.008)

    col = m.mix(m.ramp(blotch, [(0.3, (0, 0, 0)), (0.7, (1, 1, 1))]), base, tuple(c * 1.6 for c in base))
    col = m.mix(m.math("MULTIPLY", scratch, 0.12), col, wear)
    col = m.mix(edge, col, wear)
    col = m.mix(m.math("SUBTRACT", 1.0, ao), col, (0.012, 0.011, 0.010))  # Schmutz in Ritzen

    r = m.math("MULTIPLY_ADD", fine, 0.2, rough - 0.1)
    r = m.mixf(edge, r, 0.22)
    r = m.mixf(scratch, r, 0.3)
    r = m.mixf(m.math("SUBTRACT", 1.0, ao), r, 0.75)
    metal = m.math("SUBTRACT", 1.0, m.math("MULTIPLY", m.math("SUBTRACT", 1.0, ao), 0.6))
    height = m.math("MULTIPLY_ADD", fine, 0.3, m.math("MULTIPLY", scratch, -0.4))
    return m.finish(col, r, metal, height, 0.25)


def mat_wood(name):
    m = NT(bpy.data.materials.new(name))
    grain_vec = m.mapping(m.obj, (1.0, 0.03, 1.0), (0.35, 0.0, 0.6))
    wave = m.new("ShaderNodeTexWave", wave_type="RINGS")
    m.link(grain_vec, wave.inputs["Vector"])
    wave.inputs["Scale"].default_value = 35
    wave.inputs["Distortion"].default_value = 14
    wave.inputs["Detail"].default_value = 6
    grain = wave.outputs["Fac"]
    pores = m.noise(m.mapping(m.obj, (900, 60, 900)), 1.0, 2)
    var = m.noise(m.obj, 6, 3)
    edge = m.edge_mask(0.001, 4, m.ramp(m.noise(m.obj, 30, 5), [(0.5, (0, 0, 0)), (0.65, (1, 1, 1))]))
    ao = m.ao(0.01)

    col = m.ramp(grain, [(0.0, (0.026, 0.005, 0.002)), (0.45, (0.080, 0.015, 0.005)), (1.0, (0.145, 0.030, 0.009))])
    col = m.mix(m.math("MULTIPLY", var, 0.5), col, (0.09, 0.02, 0.007))
    col = m.mix(m.math("MULTIPLY", pores, 0.25), col, (0.07, 0.02, 0.008))
    col = m.mix(m.math("MULTIPLY", edge, 0.15), col, (0.20, 0.08, 0.035))  # abgegriffener Lack an Kanten
    col = m.mix(m.math("SUBTRACT", 1.0, ao), col, (0.03, 0.012, 0.006))

    dents = m.new("ShaderNodeTexVoronoi")
    m.link(m.obj, dents.inputs["Vector"])
    dents.inputs["Scale"].default_value = 140
    dent = m.ramp(dents.outputs["Distance"], [(0.0, (0, 0, 0)), (0.08, (1, 1, 1))])  # kleine Dellen
    r = m.math("MULTIPLY_ADD", var, 0.10, 0.20)  # glänzender Lack
    r = m.mixf(edge, r, 0.5)
    height = m.math("ADD", m.math("MULTIPLY_ADD", grain, 0.15, m.math("MULTIPLY", pores, 0.25)), m.math("MULTIPLY", dent, 0.35))
    return m.finish(col, r, 0.0, height, 0.15)


def mat_glove(name):
    m = NT(bpy.data.materials.new(name))
    vor = m.new("ShaderNodeTexVoronoi")
    m.link(m.obj, vor.inputs["Vector"])
    vor.inputs["Scale"].default_value = 900
    grainy = vor.outputs["Distance"]
    var = m.noise(m.obj, 40, 6)
    edge = m.edge_mask(0.003, 6, None)
    ao = m.ao(0.012)
    col = m.mix(var, (0.010, 0.010, 0.011), (0.022, 0.022, 0.024))  # schwarzes Leder
    col = m.mix(m.math("MULTIPLY", edge, 0.5), col, (0.05, 0.05, 0.052))  # abgenutzte Knöchel
    col = m.mix(m.math("SUBTRACT", 1.0, ao), col, (0.01, 0.01, 0.01))
    r = m.math("MULTIPLY_ADD", var, 0.15, 0.55)
    r = m.mixf(edge, r, 0.75)
    return m.finish(col, r, 0.0, m.math("MULTIPLY_ADD", grainy, 0.6, m.math("MULTIPLY", var, 0.3)), 0.35)


def mat_fabric(name):
    m = NT(bpy.data.materials.new(name))
    weave_a = m.new("ShaderNodeTexWave", wave_type="BANDS", bands_direction="X")
    weave_b = m.new("ShaderNodeTexWave", wave_type="BANDS", bands_direction="Z")
    for w in (weave_a, weave_b):
        m.link(m.obj, w.inputs["Vector"])
        w.inputs["Scale"].default_value = 700
    weave = m.math("MULTIPLY", weave_a.outputs["Fac"], weave_b.outputs["Fac"])
    var = m.noise(m.obj, 25, 6)
    ao = m.ao(0.02)
    col = m.mix(var, (0.012, 0.013, 0.015), (0.026, 0.028, 0.032))  # schwarzer Anzug
    col = m.mix(m.math("MULTIPLY", weave, 0.3), col, (0.006, 0.006, 0.007))
    col = m.mix(m.math("SUBTRACT", 1.0, ao), col, (0.003, 0.003, 0.004))
    return m.finish(col, m.math("MULTIPLY_ADD", var, 0.1, 0.82), 0.0, weave, 0.3)


# ════════════════════════════════════════════════════════════════════
# AK-47 modellieren
# ════════════════════════════════════════════════════════════════════

X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))
P_STOCK = superellipse(40, 2.8)
P_ROUND = superellipse(32, 2.4)
P_SQ = superellipse(32, 6.0)
P_ARCH = arch(36, 2.3)

receiver, barrel, wood, mag, bolt = [], [], [], [], []

# --- Gehäuse ---------------------------------------------------------
_recv = box("Receiver", (0.030, 0.315, 0.052), (0, 0.0075, 0.004), bevel=0)
# Typische eingeprägte Mulde über dem Magazinschacht (beide Seiten, ~1,2 mm tief)
CUTTERS = []
for side in (-1, 1):
    cutter = box("DimpleCut", (0.004, 0.044, 0.016), (side * (0.015 + 0.002 - 0.0012), 0.072, 0.010), bevel=0.003)
    cutter.hide_render = True
    CUTTERS.append(cutter)
    booly = _recv.modifiers.new("Dimple", "BOOLEAN")
    booly.operation = "DIFFERENCE"
    booly.object = cutter
# Auswurföffnung rechts (echter Ausschnitt, dahinter sieht man den Verschlussträger)
_port = box("PortCut", (0.008, 0.072, 0.012), (0.0158, 0.100, 0.0245), bevel=0.0015)
_port.hide_render = True
CUTTERS.append(_port)
booly = _recv.modifiers.new("Port", "BOOLEAN")
booly.operation = "DIFFERENCE"
booly.object = _port
add_bevel(_recv, 0.0026, 3)  # weiche Kanten wie beim gestanzten Blechgehäuse
receiver.append(_recv)
receiver.append(box("FrontTrunnion", (0.032, 0.040, 0.054), (0, 0.185, 0.011), bevel=0.0016))
# Staubschutzdeckel mit typischer Form (gewölbt, hinten spitz zulaufend)
cover = [(-0.162, 0.006, 0.012), (-0.158, 0.016, 0.024), (-0.150, 0.026, 0.031),
         (0.110, 0.028, 0.031), (0.118, 0.022, 0.029)]
receiver.append(loft("DustCover", [((0, y, 0.030 + h / 2), X, Z, w, h) for y, h, w in cover], P_ARCH))
for y in (-0.112, -0.076, -0.040, -0.004):  # Versteifungsrippen quer über den Deckel
    receiver.append(loft("CoverRib", [((0, y + dy, 0.030 + 0.0148), X, Z, 0.0322, 0.0296) for dy in (-0.003, 0.003)], P_ARCH))
receiver.append(cylinder("SpringButton", 0.0042, (0, -0.168, 0.037), (0, -0.160, 0.037)))
# Visier hinten
receiver.append(box("RearSightBase", (0.026, 0.050, 0.018), (0, 0.19, 0.046), bevel=0.0025))
receiver.append(box("RearSightLeaf", (0.015, 0.050, 0.004), (0, 0.188, 0.057), rot=(3, 0, 0), bevel=0.001))
for k in range(9):  # Entfernungsskala auf dem Kimmenblatt
    details_extra = box("SightTick", (0.008 if k % 2 == 0 else 0.005, 0.0007, 0.0006),
                        (0, 0.168 + k * 0.0045, 0.0595 - k * 0.00025), bevel=0)
    receiver.append(details_extra)
receiver.append(box("RearSightSlider", (0.021, 0.012, 0.008), (0, 0.192, 0.061), bevel=0.0015))
receiver.append(box("RearSightNotch", (0.017, 0.005, 0.007), (0, 0.166, 0.060), bevel=0.001))
# Sicherungshebel (rechts) & Spannhebel
receiver.append(box("Selector", (0.003, 0.170, 0.010), (0.0165, 0.035, 0.020), bevel=0.0008, seg=2))
receiver.append(box("SelectorTab", (0.004, 0.022, 0.016), (0.017, 0.112, 0.016), bevel=0.001))
receiver.append(box("SelectorLever", (0.004, 0.012, 0.022), (0.017, -0.046, 0.011), bevel=0.001))
for k in range(4):  # Riffeln am Sicherungshebel
    receiver.append(box("SelectorRidge", (0.0012, 0.0015, 0.018), (0.0195, -0.051 + k * 0.0033, 0.011), bevel=0))
# Abzugsbolzen links mit dem typischen gebogenen Haltedraht ("Schäferstab")
for y, z in [(0.012, -0.010), (0.030, -0.012), (-0.020, -0.004)]:
    receiver.append(cylinder("PinHead", 0.0026, (-0.0148, y, z), (-0.0165, y, z), 16, 0.0005))
    receiver.append(cylinder("PinHead", 0.0022, (0.0148, y, z), (0.0160, y, z), 16, 0.0004))
crook = catmull([(-0.0168, -0.020, -0.004), (-0.0170, -0.004, -0.006), (-0.0170, 0.012, -0.010),
                 (-0.0170, 0.026, -0.016), (-0.0170, 0.034, -0.010), (-0.0168, 0.030, -0.012)], 6)
receiver.append(sweep("RetainerSpring", crook, 0.0012, 0.0012, P_ROUND, xdir=(0, 0, 1)))


def stamp(name, text, center, right_side, size=0.0042):
    """Eingeprägte Schrift (leicht erhaben, wird ins Normal-Map gebacken)."""
    cu = bpy.data.curves.new(name, "FONT")
    cu.body = text
    cu.size = size
    cu.extrude = 0.00022
    cu.align_x = "CENTER"
    cu.align_y = "CENTER"
    ob = bpy.data.objects.new(name, cu)
    scene.collection.objects.link(ob)
    if right_side:  # von rechts lesbar: Schrift läuft nach vorne (+Y)
        basis = Matrix(((0, 0, 1), (1, 0, 0), (0, 1, 0)))
    else:  # von links lesbar: Schrift läuft nach hinten (-Y)
        basis = Matrix(((0, 0, -1), (-1, 0, 0), (0, 1, 0)))
    m = basis.to_4x4()
    m.translation = Vector(center)
    ob.matrix_world = m
    return ob


# Markierungen wie beim Original: АВ (Dauerfeuer) / ОД (Einzelfeuer) neben dem Hebel,
# Seriennummer & Baujahr links
receiver.append(stamp("StampAB", "АВ", (0.0152, 0.120, 0.006), True))
receiver.append(stamp("StampOD", "ОД", (0.0152, 0.120, -0.006), True))
receiver.append(stamp("Serial", "ЕМ 4731   1974", (-0.0152, -0.090, -0.006), False, 0.0036))
receiver.append(stamp("Factory", "▲", (-0.0152, -0.125, -0.006), False, 0.005))
# Verschluss (eigenes Mesh "Bolt", fährt beim Schießen zurück)
bolt.append(cylinder("ChargingStem", 0.0035, (0.015, 0.135, 0.037), (0.032, 0.135, 0.037)))
bolt.append(cylinder("ChargingKnob", 0.0068, (0.030, 0.135, 0.037), (0.041, 0.135, 0.037), bevel=0.002))
bolt.append(box("BoltCarrier", (0.006, 0.068, 0.010), (0.0105, 0.100, 0.0245), bevel=0.0008, seg=2))
bolt.append(box("BoltFace", (0.004, 0.010, 0.008), (0.0115, 0.140, 0.0245), bevel=0.0006, seg=2))
# Nieten
for side in (-1, 1):
    for y, z in [(0.085, -0.012), (0.100, -0.012), (0.045, -0.012), (0.060, -0.012),
                 (-0.012, -0.008), (0.010, -0.008), (-0.045, 0.0), (0.140, 0.0), (0.150, -0.012)]:
        receiver.append(cylinder("Rivet", 0.0022, (side * 0.0146, y, z), (side * 0.0163, y, z), 16, 0.0006))
# Abzugsbügel & Abzug
guard = catmull([(0, 0.060, -0.021), (0, 0.059, -0.032), (0, 0.048, -0.044), (0, 0.020, -0.047),
                 (0, -0.004, -0.045), (0, -0.013, -0.036), (0, -0.012, -0.022)], 6)
receiver.append(sweep("TriggerGuard", guard, 0.011, 0.0035, P_SQ))
trig = catmull([(0, 0.029, -0.020), (0, 0.027, -0.030), (0, 0.022, -0.038), (0, 0.016, -0.041)], 6)
receiver.append(sweep("Trigger", trig, 0.006, 0.004, P_ROUND))
receiver.append(box("MagRelease", (0.018, 0.006, 0.013), (0, 0.036, -0.030), rot=(-15, 0, 0), bevel=0.0012))
# hinterer Schaftbeschlag
receiver.append(box("RearTang", (0.027, 0.065, 0.004), (0, -0.180, 0.027), rot=(-4, 0, 0), bevel=0.0012))
receiver.append(box("LowerTang", (0.020, 0.060, 0.004), (0, -0.165, -0.026), rot=(14, 0, 0), bevel=0.0012))

# --- Lauf, Gasrohr, Visier vorne --------------------------------------
barrel.append(cylinder("BarrelBase", 0.0135, (0, 0.200, 0.020), (0, 0.262, 0.020)))
barrel.append(cylinder("Barrel", 0.0105, (0, 0.260, 0.020), (0, 0.624, 0.020)))
barrel.append(box("Ferrule", (0.050, 0.010, 0.058), (0, 0.209, 0.013), bevel=0.0022))
_tube = cylinder("GasTube", 0.0115, (0, 0.383, 0.063), (0, 0.434, 0.063), bevel=0)
for y in (0.392, 0.402, 0.412):  # Entlüftungslöcher
    hole = cylinder("VentCut", 0.0022, (-0.02, y, 0.063), (0.02, y, 0.063), 12, 0)
    hole.hide_render = True
    CUTTERS.append(hole)
    bm_ = _tube.modifiers.new("Vent", "BOOLEAN")
    bm_.operation = "DIFFERENCE"
    bm_.object = hole
add_bevel(_tube, 0.0007, 2, 30)  # Bevel nach den Löchern
barrel.append(_tube)
barrel.append(box("GasBlock", (0.026, 0.030, 0.052), (0, 0.443, 0.041), bevel=0.003,
                  slant=((0, 0.450, 0.060), (0, 1, 1))))  # AKM: 45°-Schräge vorne oben
receiver.append(box("GasTubeLever", (0.004, 0.014, 0.016), (0.018, 0.209, 0.060), bevel=0.001))
swivel_front = catmull([(-0.019, 0.443 + 0.008 * math.cos(t), 0.024 + 0.008 * math.sin(t))
                        for t in [math.pi * 2 * k / 12 for k in range(13)]], 3)
barrel.append(sweep("SwivelFront", swivel_front, 0.0026, 0.0026, P_ROUND, xdir=(1, 0, 0)))
barrel.append(cylinder("GasBlockRing", 0.0152, (0, 0.430, 0.020), (0, 0.456, 0.020)))
barrel.append(box("Retainer", (0.052, 0.012, 0.056), (0, 0.402, 0.013), bevel=0.0022))
barrel.append(box("RetainerLever", (0.004, 0.022, 0.010), (0.0275, 0.394, 0.013), bevel=0.001))
barrel.append(cylinder("CleaningRod", 0.0029, (0, 0.405, 0.004), (0, 0.600, 0.004), 16))
barrel.append(cylinder("RodTip", 0.0040, (0, 0.598, 0.004), (0, 0.612, 0.004), 16))
barrel.append(cylinder("FrontSightRing", 0.0160, (0, 0.565, 0.020), (0, 0.596, 0.020)))
barrel.append(box("FrontSightTower", (0.016, 0.022, 0.042), (0, 0.580, 0.045), bevel=0.003))
barrel.append(cylinder("FrontSightPost", 0.0017, (0, 0.580, 0.064), (0, 0.580, 0.083), 12, 0.0004))
for side in (-1, 1):
    barrel.append(box("SightEar", (0.003, 0.020, 0.030), (side * 0.0095, 0.580, 0.071), rot=(0, side * 8, 0), bevel=0.001))
barrel.append(box("BayonetLug", (0.008, 0.026, 0.010), (0, 0.598, 0.001), bevel=0.001))
barrel.append(cylinder("MuzzleBrake", 0.0125, (0, 0.622, 0.020), (0, 0.672, 0.020),
                       slant=((0, 0.662, 0.020), (0, 1, -0.6))))
barrel.append(cylinder("Bore", 0.0052, (0, 0.640, 0.020), (0, 0.6705, 0.020), 16, 0))

# --- Holz -------------------------------------------------------------
def handguard_width(y):  # AKM: seitliche Wülste vorne für die Hand
    return 0.045 + 0.007 * math.exp(-((y - 0.335) / 0.032) ** 2) + 0.002 * math.exp(-((y - 0.25) / 0.03) ** 2)

lower = [((0, 0.213, 0.012), X, Z, 0.042, 0.047), ((0, 0.218, 0.012), X, Z, 0.048, 0.053)]
for i in range(30):
    y = 0.225 + i * (0.385 - 0.225) / 29
    lower.append(((0, y, 0.012), X, Z, handguard_width(y), 0.052))
lower += [((0, 0.392, 0.013), X, Z, 0.047, 0.052), ((0, 0.397, 0.013), X, Z, 0.041, 0.046)]
wood.append(loft("LowerHandguard", lower, P_STOCK))

upper = [(0.213, 0.018, 0.024), (0.222, 0.027, 0.031), (0.300, 0.029, 0.033), (0.368, 0.027, 0.031),
         (0.381, 0.022, 0.027), (0.387, 0.013, 0.019)]
wood.append(loft("UpperHandguard", [((0, y, 0.048 + h / 2), X, Z, w, h) for y, h, w in upper], arch(36, 2.0)))

GRIP_ANGLE = math.radians(18)
CT = Vector((0, -0.030, -0.020))  # Oberkante Pistolengriff
A_G = Vector((0, -math.sin(GRIP_ANGLE), -math.cos(GRIP_ANGLE)))  # Griffachse (nach unten/hinten)
F_G = Vector((0, math.cos(GRIP_ANGLE), -math.sin(GRIP_ANGLE)))  # "vorne" senkrecht zur Griffachse
grip = []
for s, w, h in [(-0.004, 0.029, 0.039), (0.02, 0.031, 0.042), (0.05, 0.032, 0.044), (0.08, 0.032, 0.044),
                (0.100, 0.031, 0.043), (0.108, 0.028, 0.039), (0.113, 0.020, 0.028), (0.115, 0.010, 0.014)]:
    grip.append((CT + A_G * s, X, F_G, w, h))
wood.append(loft("PistolGrip", grip, P_ROUND))
for side in (-1, 1):  # Riffelung wie beim Bakelit-Griff
    for k in range(5):
        a = CT + A_G * 0.012 + X * side * 0.0152 + F_G * (-0.013 + k * 0.0065)
        b = CT + A_G * 0.092 + X * side * 0.0152 + F_G * (-0.013 + k * 0.0065)
        wood.append(sweep("GripRidge", [a, a.lerp(b, 0.5), b], 0.0016, 0.0028, P_ROUND, xdir=F_G))

stock = [(-0.148, 0.004, 0.050, 0.029), (-0.20, -0.004, 0.056, 0.032), (-0.28, -0.019, 0.071, 0.034),
         (-0.36, -0.034, 0.089, 0.037), (-0.44, -0.049, 0.106, 0.039), (-0.505, -0.060, 0.119, 0.040),
         (-0.521, -0.0625, 0.122, 0.040)]
wood.append(loft("Stock", [((0, y, zc), X, Z, w, h) for y, zc, h, w in stock], P_STOCK))
receiver.append(loft("ButtPlate", [((0, -0.520, -0.0625), X, Z, 0.041, 0.124), ((0, -0.528, -0.0628), X, Z, 0.041, 0.124),
                                    ((0, -0.531, -0.063), X, Z, 0.037, 0.118)], P_STOCK))
receiver.append(box("TrapDoor", (0.026, 0.003, 0.050), (0, -0.531, -0.058), bevel=0.001))
swivel_stock = catmull([(0, -0.430 + 0.008 * math.cos(t), -0.108 + 0.008 * math.sin(t))
                        for t in [math.pi * 2 * k / 12 for k in range(13)]], 3)
receiver.append(sweep("SwivelStock", swivel_stock, 0.0026, 0.0026, P_ROUND))
receiver.append(box("SwivelBase", (0.010, 0.016, 0.006), (0, -0.430, -0.100), bevel=0.001))

# --- Magazin (gebogen) -----------------------------------------------
MAG_TOP = Vector((0, 0.072, -0.010))
MAG_R = 0.30  # echte AK-Magazine sind stark gebogen


def mag_point(phi):
    return MAG_TOP + Vector((0, MAG_R * (1 - math.cos(phi)), -MAG_R * math.sin(phi)))


def mag_dir(phi):  # Tiefenrichtung (vorne/hinten) senkrecht zur Krümmung
    return Vector((0, math.cos(phi), math.sin(phi)))


PHI_END = 0.250 / MAG_R
steps = 40
body = [(mag_point(PHI_END * i / steps), X, mag_dir(PHI_END * i / steps), 0.027, 0.064 - 0.004 * i / steps) for i in range(steps + 1)]
mag.append(loft("MagBody", body, P_SQ))
for off in (-0.017, 0.017):  # Verstärkungsrippen
    rib = [(mag_point(phi) + mag_dir(phi) * off, X, mag_dir(phi), 0.0288, 0.007)
           for phi in [0.06 + (PHI_END - 0.1) * i / 30 for i in range(31)]]
    mag.append(loft("MagRib", rib, P_SQ))
spine = [(mag_point(phi) - mag_dir(phi) * 0.0322, X, mag_dir(phi), 0.010, 0.004)
         for phi in [0.03 + (PHI_END - 0.05) * i / 30 for i in range(31)]]
mag.append(loft("MagSpine", spine, P_SQ))  # Rückenrippe
mag.append(box("MagFrontLug", (0.012, 0.007, 0.008), mag_point(0.02) + mag_dir(0.02) * 0.034 + Vector((0, 0, 0.004)), bevel=0.001))
mag.append(box("MagRearLug", (0.016, 0.005, 0.006), mag_point(0.02) - mag_dir(0.02) * 0.034 + Vector((0, 0, 0.002)), bevel=0.001))
mag.append(loft("MagBase", [(mag_point(PHI_END - 0.004), X, mag_dir(PHI_END), 0.030, 0.069),
                            (mag_point(PHI_END + 0.022), X, mag_dir(PHI_END), 0.030, 0.068)], P_SQ))
for o in mag:
    add_bevel(o, 0.0012, 2, 35)

# ════════════════════════════════════════════════════════════════════
# Zusammenführen, Glätten, UVs
# ════════════════════════════════════════════════════════════════════

def tri_count(me):
    return sum(len(p.vertices) - 2 for p in me.polygons)


def merge(name, objs, mat, smooth_angle=38):
    dg = bpy.context.evaluated_depsgraph_get()
    bm = bmesh.new()
    for ob in objs:
        me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
        me.transform(ob.matrix_world)
        bm.from_mesh(me)
        bpy.data.meshes.remove(me)
    for ob in objs:
        bpy.data.objects.remove(ob)
    out = mesh_obj(name, bm)
    out.data.materials.append(mat)
    if tri_count(out.data) > TRI_LIMIT:
        dec = out.modifiers.new("Decimate", "DECIMATE")
        dec.ratio = TRI_LIMIT / tri_count(out.data)
        dg = bpy.context.evaluated_depsgraph_get()
        me = bpy.data.meshes.new_from_object(out.evaluated_get(dg))
        out.modifiers.clear()
        old = out.data
        out.data = me
        bpy.data.meshes.remove(old)
    set_smooth(out, smooth_angle)
    print(f"  {name}: {tri_count(out.data)} Dreiecke")
    return out


def set_smooth(ob, angle):
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    for f in bm.faces:
        f.smooth = True
    for e in bm.edges:
        e.smooth = len(e.link_faces) == 2 and e.calc_face_angle(0) < math.radians(angle)
    bm.to_mesh(ob.data)
    bm.free()


def select_only(ob):
    for o in scene.objects:
        o.select_set(False)
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob


def unwrap(ob, margin=0.004):
    select_only(ob)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(55), island_margin=margin)
    bpy.ops.object.mode_set(mode="OBJECT")


print("Modelliere AK-47 ...")
# Gehäuse-Kern (für die Ausrichtung im Spiel); alle Kleinteile kommen ins Mesh "Details"
RECEIVER_CORE = {"Receiver", "FrontTrunnion", "DustCover", "CoverRib", "SpringButton", "RearSightBase",
                 "Rivet", "PinHead", "RetainerSpring", "StampAB", "StampOD", "Serial", "Factory"}
receiver_core = [o for o in receiver if o.name.split(".")[0] in RECEIVER_CORE]
receiver_details = [o for o in receiver if o.name.split(".")[0] not in RECEIVER_CORE]
steel = mat_steel("Steel")
steel_mag = mat_steel("MagSteel", base=(0.030, 0.029, 0.029), wear=(0.18, 0.18, 0.19), rough=0.48)
woodmat = mat_wood("Wood")
gun = {
    "Receiver": merge("Receiver", receiver_core, steel),
    "Details": merge("Details", receiver_details, steel),
    "Barrel": merge("Barrel", barrel, steel),
    "Wood": merge("Wood", wood, woodmat, 50),
    "Mag": merge("Mag", mag, steel_mag),
    "Bolt": merge("Bolt", bolt, steel),
}

for _c in CUTTERS:  # Hilfsobjekte für die Magazinmulde entfernen
    bpy.data.objects.remove(_c)
GRIP_POINT = CT + A_G * 0.030 - F_G * 0.004  # dort "hält" das Roblox-Handle
MUZZLE_POINT = Vector((0, 0.672, 0.020))
EJECT_POINT = Vector((0.024, 0.098, 0.034))  # Auswurföffnung rechts


def bbox_center(ob):
    vs = [v.co for v in ob.data.vertices]
    lo = Vector((min(v.x for v in vs), min(v.y for v in vs), min(v.z for v in vs)))
    hi = Vector((max(v.x for v in vs), max(v.y for v in vs), max(v.z for v in vs)))
    return (lo + hi) / 2, hi - lo


RECV_CENTER, RECV_SIZE = bbox_center(gun["Receiver"])

# ════════════════════════════════════════════════════════════════════
# Hände im Roblox-Stil: eckige Blöcke wie beim Avatar, mit Handschuhen & Ärmeln
# ════════════════════════════════════════════════════════════════════

def obox(name, center, xdir, ydir, size, bevel=0.004):
    """Quader mit beliebiger Ausrichtung: Breite entlang xdir, Länge entlang ydir."""
    x = Vector(xdir).normalized()
    y = Vector(ydir)
    y = (y - x * y.dot(x)).normalized()
    z = x.cross(y)
    mat = Matrix((x, y, z)).transposed().to_4x4()
    mat.translation = Vector(center)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = mat @ Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
    ob = mesh_obj(name, bm)
    if bevel:
        add_bevel(ob, bevel, 3)
    return ob


def beam(name, a, b, w, h, bevel=0.004):
    """Eckiger Balken von a nach b (Unterarm, Finger)."""
    a, b = Vector(a), Vector(b)
    d = (b - a).normalized()
    side = d.cross(Z)
    if side.length < 1e-4:
        side = X.copy()
    return obox(name, (a + b) / 2, side, d, (w, (b - a).length, h), bevel)


# Kameraposition im Spiel (aus dem Viewmodel-Offset), damit der linke Unterarm
# wie bei klassischen Shootern groß unten links durchs Bild läuft.
_rot = Matrix.Rotation(math.radians(VM_YAW), 3, "Y") @ Matrix.Rotation(math.radians(VM_ROLL), 3, "Z")
_grip_rbx = Vector((GRIP_POINT.x, GRIP_POINT.z, -GRIP_POINT.y))
_cam_rbx = _grip_rbx - _rot.inverted() @ (VM_OFFSET * STUD)
CAM_POS = Vector((_cam_rbx.x, -_cam_rbx.z, _cam_rbx.y))

print("Modelliere Hände (Roblox-Stil) ...")
gloves, sleeves = [], []
SLEEVE_W, SLEEVE_H = 0.096, 0.090

# --- Rechte Hand am Pistolengriff ------------------------------------
CG = CT + A_G * 0.045  # Mitte des Griffs
gloves.append(obox("PalmR", CG + X * 0.0325 - F_G * 0.003, F_G, A_G, (0.058, 0.090, 0.034)))
gloves.append(obox("FingersR", CG + F_G * 0.037 + A_G * 0.008 - X * 0.002, X, A_G, (0.056, 0.066, 0.032)))
gloves.append(obox("ThumbR", CT + A_G * 0.012 - X * 0.0290 + F_G * 0.012, F_G, A_G, (0.054, 0.026, 0.027)))
gloves.append(beam("IndexR", (0.027, -0.012, -0.029), (0.011, 0.023, -0.038), 0.024, 0.024))
wrist_r = CG + X * 0.022 + A_G * 0.040
elbow_r = CAM_POS + Vector((0.20, 0.0, -0.30))
dir_r = (elbow_r - wrist_r).normalized()
gloves.append(beam("CuffR", wrist_r - dir_r * 0.005, wrist_r + dir_r * 0.060, 0.112, 0.108))  # Stulpe über dem Ärmel
sleeves.append(beam("SleeveR", wrist_r + dir_r * 0.040, elbow_r + dir_r * 0.25, SLEEVE_W, SLEEVE_H, 0.008))

# --- Linke Hand am Handschutz ----------------------------------------
HG_C = Vector((0, 0.300, 0.012))  # Mitte des Handschutzes
N_BL = Vector((-1, 0, -1)).normalized()  # unten links
T_BL = Vector((1, 0, -1)).normalized()
# Handfläche an der linken Seite, Daumen oben drauf, Finger greifen unten herum
gloves.append(obox("PalmL", HG_C + Vector((-0.045, 0, -0.002)), Y, Z, (0.092, 0.076, 0.038)))
gloves.append(obox("ThumbL", (-0.020, 0.320, 0.052), Y, X, (0.062, 0.032, 0.030)))
gloves.append(obox("FingersBottomL", (0.0, 0.302, -0.032), X, Y, (0.068, 0.074, 0.030)))
gloves.append(obox("FingersL", (0.041, 0.302, 0.0), Z, Y, (0.046, 0.074, 0.030)))
wrist_l = HG_C + Vector((-0.042, -0.032, -0.032))
elbow_l = CAM_POS + Vector((-0.10, 0.10, -0.42))
dir_l = (elbow_l - wrist_l).normalized()
gloves.append(beam("CuffL", wrist_l - dir_l * 0.005, wrist_l + dir_l * 0.060, 0.112, 0.108))  # Stulpe über dem Ärmel
sleeves.append(beam("SleeveL", wrist_l + dir_l * 0.040, elbow_l + dir_l * 0.30, SLEEVE_W, SLEEVE_H, 0.008))

gloves_r = [o for o in gloves if o.name.endswith("R")]
gloves_l = [o for o in gloves if o.name.endswith("L")]
# Handschuhe insgesamt dicker: jedes Teil um die Mitte der Hand vergrößern (wächst nach außen)
GLOVE_SCALE = 1.18
for group, hand_center in ((gloves_r, CG), (gloves_l, HG_C)):
    for o in group:
        if o.name.startswith("Cuff"):
            continue
        o.data.transform(Matrix.Translation(hand_center) @ Matrix.Scale(GLOVE_SCALE, 4) @ Matrix.Translation(-hand_center))
sleeves_r = [o for o in sleeves if o.name.endswith("R")]
sleeves_l = [o for o in sleeves if o.name.endswith("L")]
glovemat = mat_glove("Glove")
fabric = mat_fabric("Fabric")
arms = {
    # links & rechts getrennt, damit die linke Hand beim Nachladen animiert werden kann
    "GloveR": merge("GloveR", gloves_r, glovemat, 60),
    "GloveL": merge("GloveL", gloves_l, glovemat, 60),
    "SleeveR": merge("SleeveR", sleeves_r, fabric, 60),
    "SleeveL": merge("SleeveL", sleeves_l, fabric, 60),
}
ref = box("ArmsRef", (0.01, 0.01, 0.01), RECV_CENTER, bevel=0)
ref.data.materials.append(fabric)
arms["ArmsRef"] = ref

# ════════════════════════════════════════════════════════════════════
# Texturen backen
# ════════════════════════════════════════════════════════════════════

scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
scene.cycles.samples = 16 if not QUICK else 4
scene.render.bake.margin = 8


def save_image(img, path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()


def bake(ob, outdir):
    mat = ob.data.materials[0]
    ch = CHANNELS[mat.name]
    nt = mat.node_tree
    select_only(ob)
    emit = nt.nodes.new("ShaderNodeEmission")
    img_node = nt.nodes.new("ShaderNodeTexImage")
    nt.nodes.active = img_node
    paths = {}
    for key, sock, space in (("Color", ch["color"], "sRGB"), ("Roughness", ch["rough"], "Non-Color"),
                             ("Metalness", ch["metal"], "Non-Color")):
        img = bpy.data.images.new(f"{ob.name}_{key}", TEX, TEX)
        img.colorspace_settings.name = space
        img_node.image = img
        if isinstance(sock, float):
            emit.inputs["Color"].default_value = (sock, sock, sock, 1)
            for l in list(emit.inputs["Color"].links):
                nt.links.remove(l)
        else:
            nt.links.new(sock, emit.inputs["Color"])
        nt.links.new(emit.outputs[0], ch["out"].inputs["Surface"])
        bpy.ops.object.bake(type="EMIT", use_clear=True)
        paths[key] = os.path.join(outdir, f"{ob.name}_{key}.png")
        save_image(img, paths[key])
    img = bpy.data.images.new(f"{ob.name}_Normal", TEX, TEX)
    img.colorspace_settings.name = "Non-Color"
    img_node.image = img
    nt.links.new(ch["principled"].outputs[0], ch["out"].inputs["Surface"])
    bpy.ops.object.bake(type="NORMAL", normal_space="TANGENT", use_clear=True)
    paths["Normal"] = os.path.join(outdir, f"{ob.name}_Normal.png")
    save_image(img, paths["Normal"])
    nt.nodes.remove(emit)
    nt.nodes.remove(img_node)

    # Fertiges PBR-Material mit den gebackenen Texturen (wird mit exportiert)
    pbr = bpy.data.materials.new(ob.name + "_PBR")
    m = NT(pbr)
    p = m.new("ShaderNodeBsdfPrincipled")
    out = m.new("ShaderNodeOutputMaterial")
    m.link(p.outputs[0], out.inputs["Surface"])
    for key, target in (("Color", "Base Color"), ("Roughness", "Roughness"), ("Metalness", "Metallic")):
        t = m.new("ShaderNodeTexImage")
        t.image = bpy.data.images.load(paths[key])
        if key != "Color":
            t.image.colorspace_settings.name = "Non-Color"
        m.link(t.outputs["Color"], p.inputs[target])
    t = m.new("ShaderNodeTexImage")
    t.image = bpy.data.images.load(paths["Normal"])
    t.image.colorspace_settings.name = "Non-Color"
    nm = m.new("ShaderNodeNormalMap")
    m.link(t.outputs["Color"], nm.inputs["Color"])
    m.link(nm.outputs["Normal"], p.inputs["Normal"])
    ob.data.materials[0] = pbr


for group, outdir in ((gun, "assets/ak47/textures"), (arms, "assets/arms/textures")):
    for name, ob in group.items():
        if name == "ArmsRef":
            continue
        print(f"Backe {name} ...")
        unwrap(ob)
        bake(ob, os.path.join(ROOT, outdir))

# ════════════════════════════════════════════════════════════════════
# Vorschau-Renders
# ════════════════════════════════════════════════════════════════════

def look_at(cam, target):
    d = (Vector(target) - cam.location).normalized()
    cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()


def setup_render(w, h, samples):
    scene.render.resolution_x = w
    scene.render.resolution_y = h
    scene.cycles.samples = samples
    scene.cycles.use_denoising = True
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"


def world(color_top, color_bottom, strength=1.0):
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
    ramp.color_ramp.elements[0].color = (*color_bottom, 1)
    ramp.color_ramp.elements[1].color = (*color_top, 1)
    bg = nt.nodes.new("ShaderNodeBackground")
    bg.inputs["Strength"].default_value = strength
    nt.links.new(ramp.outputs["Color"], bg.inputs["Color"])
    out = nt.nodes.new("ShaderNodeOutputWorld")
    nt.links.new(bg.outputs[0], out.inputs["Surface"])


def area_light(name, loc, target, energy, size, color=(1, 1, 1)):
    l = bpy.data.lights.new(name, "AREA")
    l.energy = energy
    l.size = size
    l.color = color
    ob = bpy.data.objects.new(name, l)
    ob.location = loc
    scene.collection.objects.link(ob)
    look_at(ob, target)
    return ob


def render(path):
    scene.render.filepath = path
    scene.render.image_settings.file_format = "PNG"
    bpy.ops.render.render(write_still=True)
    print("Render:", path)


if RENDER:
    os.makedirs(os.path.join(ROOT, "docs"), exist_ok=True)
    cam_data = bpy.data.cameras.new("Cam")
    cam = bpy.data.objects.new("Cam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam
    samples = 24 if QUICK else 96

    # 1) Studio: Waffe von der rechten Seite
    for ob in arms.values():
        ob.hide_render = True
    world((0.05, 0.055, 0.06), (0.015, 0.016, 0.018), 1.0)
    lights = [area_light("Key", (0.9, 0.3, 0.8), (0, 0.05, 0), 70, 0.8, (1, 0.96, 0.9)),
              area_light("Rim", (-0.6, -0.8, 0.5), (0, 0.05, 0), 80, 0.6, (0.85, 0.9, 1)),
              area_light("Fill", (0.6, -0.3, -0.5), (0, 0.05, 0), 25, 1.0)]
    floor_mat = bpy.data.materials.new("Floor")
    floor_mat.use_nodes = True
    floor_mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.03, 0.03, 0.033, 1)
    floor_mat.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.6
    bm = bmesh.new()
    bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=3)
    floor = mesh_obj("Floor", bm)
    floor.location = (0, 0, -0.26)
    floor.data.materials.append(floor_mat)

    setup_render(1600, 800, samples)
    cam_data.lens = 50
    cam.location = (2.05, 0.07, 0.10)
    look_at(cam, (0, 0.07, -0.05))
    render(os.path.join(ROOT, "docs/ak47-render-side.png"))

    cam.location = (0.85, 1.35, 0.42)
    look_at(cam, (0, 0.10, -0.04))
    render(os.path.join(ROOT, "docs/ak47-render-front.png"))

    # Nahaufnahme: Gehäuse rechts (Auswurföffnung, Sicherungshebel, Prägungen, Nieten)
    cam_data.lens = 60
    cam.location = (0.34, 0.16, 0.10)
    look_at(cam, (0, 0.05, 0.0))
    render(os.path.join(ROOT, "docs/ak47-render-detail-right.png"))
    # Nahaufnahme: Gehäuse links (Seriennummer, Haltedraht, Griff-Riffelung)
    cam.location = (-0.34, 0.02, 0.06)
    look_at(cam, (0, -0.02, -0.02))
    render(os.path.join(ROOT, "docs/ak47-render-detail-left.png"))

    # 2) First Person – genau wie im Spiel (Viewmodel-Offset & FOV aus dem Code)
    for ob in arms.values():
        ob.hide_render = ob.name == "ArmsRef"
    floor.hide_render = True
    for l in lights:
        l.hide_render = True
    world((0.06, 0.18, 0.60), (0.80, 0.72, 0.58), 1.0)
    sun_data = bpy.data.lights.new("Sun", "SUN")
    sun_data.energy = 4.5
    sun_data.angle = math.radians(2)
    sun = bpy.data.objects.new("Sun", sun_data)
    sun.rotation_euler = Euler((math.radians(50), 0, math.radians(140)))
    scene.collection.objects.link(sun)

    ground_mat = bpy.data.materials.new("Ground")
    g = NT(ground_mat)
    tiles = g.new("ShaderNodeTexBrick")
    g.link(g.mapping(g.obj, (1, 1, 1)), tiles.inputs["Vector"])
    tiles.inputs["Scale"].default_value = 1.4
    tiles.inputs["Color1"].default_value = (0.55, 0.42, 0.30, 1)
    tiles.inputs["Color2"].default_value = (0.48, 0.36, 0.25, 1)
    tiles.inputs["Mortar"].default_value = (0.35, 0.28, 0.2, 1)
    dirt = g.noise(g.obj, 3, 6)
    col = g.mix(g.math("MULTIPLY", dirt, 0.5), tiles.outputs["Color"], (0.3, 0.24, 0.18))
    g.finish(col, 0.85, 0.0, tiles.outputs["Fac"], 0.3, 0.01)
    bm = bmesh.new()
    bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=40)
    ground = mesh_obj("Ground", bm)
    ground.data.materials.append(ground_mat)

    # Kamera aus dem Viewmodel-Offset berechnen (Roblox: Handle = Kamera * (0.7,-0.72,-1.25) * RotY(6°))
    def to_rbx(v):
        return Vector((v.x, v.z, -v.y))

    def to_bl(v):
        return Vector((v.x, -v.z, v.y))

    # Roblox: HandleCFrame = Kamera * CFrame.new(VM_OFFSET) * Angles(0, yaw, roll)
    # Die Kamera bleibt waagerecht im Ursprung; Waffe & Hände werden davor gesetzt (wie im Spiel).
    conv = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))  # Roblox -> Blender
    rot = (Matrix.Rotation(math.radians(VM_YAW), 4, "Y") @ Matrix.Rotation(math.radians(VM_ROLL), 4, "Z"))
    m_rbx = Matrix.Translation(VM_OFFSET * STUD) @ rot @ Matrix.Translation(-to_rbx(GRIP_POINT))
    m_bl = conv @ m_rbx @ conv.inverted()
    for ob in list(gun.values()) + list(arms.values()):
        ob.matrix_world = m_bl @ ob.matrix_world
    cam.location = (0, 0, 0)
    cam.rotation_euler = Euler((math.radians(90), 0, 0))  # waagerecht nach vorne (+Y)
    ground.location = (0, 0, -4.5 * STUD)  # Augenhöhe ≈ 4,5 Studs über dem Boden
    cam_data.lens_unit = "FOV"
    cam_data.sensor_fit = "VERTICAL"
    cam_data.angle = math.radians(75)
    cam_data.clip_start = 0.01
    setup_render(1600, 900, samples)
    render(os.path.join(ROOT, "docs/ak47-render-firstperson.png"))

# ════════════════════════════════════════════════════════════════════
# Export nach Roblox (Studs, -Z vorne, Y oben)
# ════════════════════════════════════════════════════════════════════

def to_rbx_studs(v):
    return Vector((v.x, v.z, -v.y)) / STUD


for ob in list(gun.values()) + list(arms.values()):
    ob.matrix_world = Matrix.Identity(4)  # Vorschau-Verschiebung zurücksetzen
    ob.data.transform(Matrix.Scale(1 / STUD, 4))


def export(objs, path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    for o in scene.objects:
        o.select_set(o in objs)
    bpy.ops.export_scene.fbx(
        filepath=path, use_selection=True, object_types={"MESH"},
        axis_forward="-Z", axis_up="Y", bake_space_transform=True,
        apply_unit_scale=True, global_scale=1.0, mesh_smooth_type="FACE",
        path_mode="COPY", embed_textures=True, use_mesh_modifiers=False, add_leaf_bones=False,
    )
    print("Export:", path)


# Hinweis: Blender +Y (vorne) wird beim Export zu Roblox -Z, Blender +Z wird zu Roblox +Y.
export(list(gun.values()), os.path.join(ROOT, "assets/ak47/AK47.fbx"))
export(list(arms.values()), os.path.join(ROOT, "assets/arms/Arms.fbx"))


def v3(v):
    return f"Vector3.new({v.x:.4f}, {v.y:.4f}, {v.z:.4f})"


recv_center = RECV_CENTER  # in Metern (vor dem Skalieren berechnet)
recv_size_rbx = Vector((RECV_SIZE.x, RECV_SIZE.z, RECV_SIZE.y)) / STUD
lua = f"""-- AUTOMATISCH ERZEUGT von tools/blender/build_ak47.py – nicht von Hand ändern.
-- Maße des Blender-Modells in Studs (Roblox-Achsen), relativ zur Mitte des "Receiver"-Meshes.

return {{
	ReceiverSize = {v3(recv_size_rbx)},
	GripOffset = {v3(to_rbx_studs(GRIP_POINT - recv_center))},
	MuzzleOffset = {v3(to_rbx_studs(MUZZLE_POINT - recv_center))},
	EjectOffset = {v3(to_rbx_studs(EJECT_POINT - recv_center))},
	ArmsRefSize = {v3(Vector((0.01, 0.01, 0.01)) / STUD)},
	-- Viewmodel: Griff relativ zur Kamera (Studs) und Drehung (Grad)
	ViewmodelOffset = {v3(VM_OFFSET)},
	ViewmodelYaw = {VM_YAW},
	ViewmodelRoll = {VM_ROLL},
}}
"""
with open(os.path.join(ROOT, "src/shared/AK47MeshData.luau"), "w", encoding="utf-8") as f:
    f.write(lua)
print("Fertig.")
