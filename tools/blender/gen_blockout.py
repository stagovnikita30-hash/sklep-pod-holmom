"""Шаг 2 конвейера тел (CHARACTER_PIPELINE.md): суставы + форма -> болванка с костями -> .glb.

Запуск (без окна, Blender не трогает открытые файлы капитана):
  blender -b --factory-startup -P tools/blender/gen_blockout.py -- art/characters/hero/hero.joints.json [...]

Вход — файл из tools/char_joints.gd (координаты Godot: Y вверх, модель смотрит на +Z, +X — её левая рука).
Выход — .glb по пути из поля "glb": скелет с именами костей KayKit Rig_Medium и меш, привязанный к ним.
Всё строится из простых форм кодом (трубки, эллипсоиды) — это своё, без чужих мешей.
Меш — болванка: читаемый силуэт и пропорции; лепка поверх неё — следующий шаг (см. CHARACTER_PIPELINE.md §5).
"""
import json
import math
import os
import sys

import bpy
from mathutils import Vector

FWD = Vector((0.0, 0.0, 1.0))
UP = Vector((0.0, 1.0, 0.0))


def to_blender(v):
    """Godot (x, y, z) -> Blender (x, -z, y); glTF-экспорт с Y вверх вернёт обратно."""
    return Vector((v[0], -v[2], v[1]))


class Mesh:
    def __init__(self):
        self.verts = []      # Vector (координаты Godot)
        self.weights = []    # {кость: вес}
        self.faces = []      # (индексы, материал)
        self.mats = []       # (имя, цвет, шероховатость, свечение)
        self.mat_index = {}

    def mat(self, name, color, rough=0.78, glow=0.0):
        if name not in self.mat_index:
            self.mat_index[name] = len(self.mats)
            self.mats.append((name, color, rough, glow))
        return self.mat_index[name]

    def v(self, p, w):
        self.verts.append(Vector(p))
        self.weights.append(dict(w))
        return len(self.verts) - 1

    @staticmethod
    def axes(d):
        ref = FWD if abs(d.dot(FWD)) < 0.9 else UP
        a1 = d.cross(ref).normalized()
        a2 = a1.cross(d).normalized()
        return a1, a2

    def ring(self, c, d, rx, rz, n, w):
        a1, a2 = self.axes(d)
        out = []
        for k in range(n):
            t = 2.0 * math.pi * k / n
            out.append(self.v(c + a1 * (math.cos(t) * rx) + a2 * (math.sin(t) * rz), w))
        return out

    def tube(self, pts, mats, n=12, cap0=True, cap1=True, loop=False):
        """pts: [(центр, rx, rz, веса)], mats: материал на каждый отрезок (или один)."""
        if not isinstance(mats, list):
            mats = [mats] * len(pts)
        rings = []
        m = len(pts)
        for i, (c, rx, rz, w) in enumerate(pts):
            if loop:
                d = (pts[(i + 1) % m][0] - pts[(i - 1) % m][0])
            else:
                d = pts[min(i + 1, m - 1)][0] - pts[max(i - 1, 0)][0]
            if d.length < 1e-6:
                d = UP.copy()
            rings.append(self.ring(c, d.normalized(), rx, rz, n, w))
        segs = m if loop else m - 1
        for i in range(segs):
            r0, r1 = rings[i], rings[(i + 1) % m]
            mt = mats[min(i, len(mats) - 1)]
            for k in range(n):
                k1 = (k + 1) % n
                self.faces.append(([r0[k], r0[k1], r1[k1], r1[k]], mt))
        if not loop:
            if cap0:
                c = self.v(pts[0][0], pts[0][3])
                for k in range(n):
                    self.faces.append(([c, rings[0][(k + 1) % n], rings[0][k]], mats[0]))
            if cap1:
                c = self.v(pts[-1][0], pts[-1][3])
                for k in range(n):
                    self.faces.append(([c, rings[-1][k], rings[-1][(k + 1) % n]], mats[-1]))
        return rings

    def ellipsoid(self, c, r, w, mt, rings=10, segs=16, lat_max=180.0, tilt=0.0):
        """Эллипсоид (r — полуоси x, y, z); lat_max < 180 — шапочка от макушки вниз до этого угла."""
        lat_max = math.radians(lat_max)
        top = self.v(c + Vector((0.0, r[1], 0.0)), w)
        prev = None
        rows = []
        for i in range(1, rings + 1):
            th = lat_max * i / rings
            row = []
            for j in range(segs):
                ph = 2.0 * math.pi * j / segs
                p = Vector((math.sin(th) * math.cos(ph) * r[0], math.cos(th) * r[1], math.sin(th) * math.sin(ph) * r[2]))
                if tilt != 0.0:
                    p = Vector((p.x, p.y * math.cos(tilt) - p.z * math.sin(tilt), p.y * math.sin(tilt) + p.z * math.cos(tilt)))
                row.append(self.v(c + p, w))
            rows.append(row)
        for j in range(segs):
            self.faces.append(([top, rows[0][(j + 1) % segs], rows[0][j]], mt))
        for i in range(len(rows) - 1):
            a, b = rows[i], rows[i + 1]
            for j in range(segs):
                j1 = (j + 1) % segs
                self.faces.append(([a[j], a[j1], b[j1], b[j]], mt))
        last = rows[-1]
        if lat_max >= math.pi - 1e-3:
            pass
        else:
            cc = self.v(c + Vector((0.0, math.cos(lat_max) * r[1], 0.0)), w)
            for j in range(segs):
                self.faces.append(([cc, last[j], last[(j + 1) % segs]], mt))

    def cone(self, base, tip, r, w, mt, n=6):
        self.tube([(base, r, r, w), (tip, 0.004, 0.004, w)], mt, n=n, cap0=True, cap1=False)


def blend(a, b, t):
    t = max(0.0, min(1.0, t))
    if t <= 0.0:
        return {a: 1.0}
    if t >= 1.0:
        return {b: 1.0}
    return {a: 1.0 - t, b: t}


def lerp(a, b, t):
    return a + (b - a) * t


def build(data):
    J = {b["name"]: Vector(b["pos"]) for b in data["bones"]}
    sh = data["shape"]
    of = data["outfit"]
    sk = data["skeleton"]
    M = Mesh()
    skin = M.mat("skin", of["skin"], 0.7)
    shirt = M.mat("shirt", of["shirt"], 0.85)
    pants = M.mat("pants", of["pants"], 0.9)
    boots = M.mat("boots", of["boots"], 0.75)
    gloves = M.mat("gloves", of["gloves"], 0.8)
    belt = M.mat("belt", of["belt"], 0.6)
    hair = M.mat("hair", of["hair"], 0.9)
    scarf = M.mat("scarf", of["scarf"], 0.85)
    glow = float(of.get("eyes_glow", 0.0))
    eyes = M.mat("eyes", of["eyes"], 0.3, glow)
    white = M.mat("eye_white", "#f4f1ea", 0.35)

    # ---------- корпус: кольца от промежности до шеи, веса по высоте (таз -> спина -> грудь)
    hip_y = J["upperleg.l"].y
    crotch = hip_y - sh["leg"][0] * 0.7
    y_sp, y_ch, y_hd = J["spine"].y, J["chest"].y, J["head"].y

    def torso_w(y):
        if y < y_sp - 0.05:
            return {"hips": 1.0}
        if y < y_sp + 0.05:
            return blend("hips", "spine", (y - (y_sp - 0.05)) / 0.1)
        if y < y_ch - 0.05:
            return {"spine": 1.0}
        if y < y_ch + 0.05:
            return blend("spine", "chest", (y - (y_ch - 0.05)) / 0.1)
        return {"chest": 1.0}

    pts = []
    for dy, wd, dp in sh["torso"]:
        y = crotch + dy
        pts.append((Vector((0.0, y, 0.0)), wd * 0.5, dp * 0.5, torso_w(y)))
    M.tube(pts, shirt, n=16)
    top_y = pts[-1][0].y
    # шея
    nr = sh["neck_r"]
    M.tube([(Vector((0.0, top_y - 0.04, 0.0)), nr, nr, {"chest": 1.0}),
            (Vector((0.0, y_hd + 0.06, 0.0)), nr * 0.9, nr * 0.9, {"head": 1.0})], skin, n=10)

    # подол рубахи (юбка туники) — расширяется вниз, на тазе
    sk_h, sk_w, sk_d = of.get("skirt", [0.12, 0.28, 0.24])
    def torso_at(y):
        rows = [(crotch + a, b, c) for a, b, c in sh["torso"]]
        for i in range(len(rows) - 1):
            if rows[i][0] <= y <= rows[i + 1][0]:
                t = (y - rows[i][0]) / max(1e-5, rows[i + 1][0] - rows[i][0])
                return lerp(rows[i][1], rows[i + 1][1], t), lerp(rows[i][2], rows[i + 1][2], t)
        return rows[0][1], rows[0][2]
    belt_y = crotch + sk_h
    bw, bd = torso_at(belt_y)
    M.tube([(Vector((0.0, belt_y + 0.005, 0.0)), bw * 0.5 + 0.006, bd * 0.5 + 0.006, {"hips": 1.0}),
            (Vector((0.0, crotch - 0.07, 0.0)), sk_w * 0.5, sk_d * 0.5, {"hips": 1.0})], shirt, n=16, cap0=False, cap1=True)
    # пояс и пряжка
    M.tube([(Vector((0.0, belt_y - 0.025, 0.0)), bw * 0.5 + 0.016, bd * 0.5 + 0.016, {"hips": 1.0}),
            (Vector((0.0, belt_y + 0.03, 0.0)), bw * 0.5 + 0.016, bd * 0.5 + 0.016, torso_w(belt_y + 0.03))], belt, n=16)
    M.ellipsoid(Vector((0.0, belt_y + 0.003, bd * 0.5 + 0.02)), (0.04, 0.035, 0.015), {"hips": 1.0}, M.mat("buckle", "#e8c66a", 0.35), 4, 8)

    # ---------- руки: плечо -> локоть -> запястье, рукав по выбору, крупный кулак
    a0, a1, a2 = sh["arm"]
    sleeve = of.get("sleeve", "short")
    for s in ("l", "r"):
        sh_j, el, wr, hd = J["upperarm." + s], J["lowerarm." + s], J["wrist." + s], J["hand." + s]
        inward = Vector((-0.04 if s == "l" else 0.04, 0.0, 0.0))
        p = [(sh_j + inward, a0 * 1.05, a0 * 1.05, {"upperarm." + s: 1.0}),
             (lerp(sh_j, el, 0.5), a0, a0, {"upperarm." + s: 1.0}),
             (el, a1, a1, blend("upperarm." + s, "lowerarm." + s, 0.5)),
             (lerp(el, wr, 0.5), lerp(a1, a2, 0.5), lerp(a1, a2, 0.5), {"lowerarm." + s: 1.0}),
             (wr, a2, a2, {"lowerarm." + s: 1.0})]
        if sleeve == "long":
            mats = [shirt, shirt, shirt, shirt]
        elif sleeve == "none":
            mats = [skin, skin, skin, skin]
        else:
            mats = [shirt, skin, skin, skin]
        M.tube(p, mats, n=10)
        # манжета перчатки и кулак (крупнее «реального» — меч и щит видно издалека)
        M.tube([(lerp(el, wr, 0.75), a2 * 1.25, a2 * 1.25, {"lowerarm." + s: 1.0}),
                (wr, a2 * 1.2, a2 * 1.2, {"lowerarm." + s: 1.0})], gloves, n=10)
        hr = sh["hand_r"]
        M.ellipsoid(hd + (hd - wr).normalized() * hr * 0.35, (hr, hr * 0.95, hr * 1.05), {"hand." + s: 1.0}, gloves, 6, 10)
        if of.get("pauldrons"):
            pm = M.mat("pauldron", of["pauldrons"], 0.45)
            M.ellipsoid(sh_j + Vector((0.0, a0 * 0.4, 0.0)), (a0 * 1.9, a0 * 1.4, a0 * 1.9), {"upperarm." + s: 1.0}, pm, 6, 12, lat_max=110)

    # ---------- ноги: бедро -> колено -> лодыжка; штаны, сапоги; стопа
    l0, l1, l2 = sh["leg"]
    fw, fl, fh = sh["foot"]
    for s in ("l", "r"):
        hp, kn, an, to = J["upperleg." + s], J["lowerleg." + s], J["foot." + s], J["toes." + s]
        M.tube([(hp + Vector((0.0, 0.03, 0.0)), l0, l0 * 1.05, {"upperleg." + s: 1.0}),
                (lerp(hp, kn, 0.5), l0 * 0.92, l0 * 0.95, {"upperleg." + s: 1.0}),
                (kn, l1, l1, blend("upperleg." + s, "lowerleg." + s, 0.5)),
                (lerp(kn, an, 0.4), l1 * 0.95, l1, {"lowerleg." + s: 1.0})], pants, n=10, cap0=False)
        M.tube([(lerp(kn, an, 0.35), l1 * 1.12, l1 * 1.15, {"lowerleg." + s: 1.0}),
                (lerp(kn, an, 0.8), l2 * 1.2, l2 * 1.25, {"lowerleg." + s: 1.0}),
                (an, l2 * 1.15, l2 * 1.2, blend("lowerleg." + s, "foot." + s, 0.5))], boots, n=10)
        # сапог-стопа: эллипсоид от пятки к носку; передняя треть — на носке (toes)
        fwd = Vector((0.0, 0.0, 1.0))
        cen = Vector((an.x, fh * 0.5, an.z + fl * 0.22))
        start = len(M.verts)
        M.ellipsoid(cen, (fw * 0.5, fh * 0.55, fl * 0.5), {"foot." + s: 1.0}, boots, 6, 12)
        for i in range(start, len(M.verts)):
            if M.verts[i].z > to.z - 0.01:
                M.weights[i] = blend("foot." + s, "toes." + s, (M.verts[i].z - (to.z - 0.01)) / 0.04)

    # ---------- голова: крупная, читаемые глаза; волосы / капюшон
    hw, hh, hdp = sh["head"]
    hc = Vector((0.0, y_hd + hh * 0.5 + sh.get("head_lift", 0.0), 0.0))
    W = {"head": 1.0}
    M.ellipsoid(hc, (hw * 0.5, hh * 0.5, hdp * 0.5), W, skin, 12, 18)
    es = of.get("eye_size", 0.07)
    ey = hc.y - hh * 0.04
    front = hdp * 0.5
    for sx in (-1.0, 1.0):
        ex = sx * hw * 0.19
        ez = front * math.sqrt(max(0.0, 1.0 - (ex / (hw * 0.5)) ** 2 - ((ey - hc.y) / (hh * 0.5)) ** 2)) - es * 0.25
        if glow > 0.0:
            M.ellipsoid(Vector((ex, ey, ez + es * 0.2)), (es * 0.75, es * 0.5, es * 0.35), W, eyes, 5, 10)
        else:
            M.ellipsoid(Vector((ex, ey, ez)), (es * 0.7, es, es * 0.45), W, white, 6, 10)
            M.ellipsoid(Vector((ex + sx * -0.004, ey - es * 0.12, ez + es * 0.3)), (es * 0.42, es * 0.62, es * 0.25), W, eyes, 5, 10)
        # бровь
        M.ellipsoid(Vector((ex, ey + es * 1.25, ez + 0.004)), (es * 0.85, es * 0.18, es * 0.25), W, hair, 3, 8)
        # ухо
        M.ellipsoid(Vector((sx * hw * 0.5, hc.y - hh * 0.02, -hdp * 0.04)), (0.025, hh * 0.13, hdp * 0.09), W, skin, 4, 8)
    M.ellipsoid(Vector((0.0, ey - es * 1.1, front * 0.97)), (es * 0.4, es * 0.38, es * 0.4), W, skin, 4, 8)

    style = of.get("hair_style", "tousled")
    if style == "tousled":
        cap_c = hc + Vector((0.0, hh * 0.09, -hdp * 0.05))
        M.ellipsoid(cap_c, (hw * 0.535, hh * 0.5, hdp * 0.55), W, hair, 8, 18, lat_max=96)
        # чёлка и вихры: короткие пряди спереди-сверху и одна сзади (не в стороны — иначе «ушки»)
        for ang, fwd_k, ln in ((-0.45, 0.9, 0.08), (-0.12, 1.0, 0.1), (0.2, 0.95, 0.09), (0.5, 0.85, 0.07), (0.0, -1.0, 0.08), (0.15, 0.2, 0.09)):
            base = cap_c + Vector((math.sin(ang) * hw * 0.22, hh * 0.4, fwd_k * hdp * 0.2))
            tip = base + Vector((math.sin(ang) * ln * 0.4, ln * 0.5, fwd_k * ln * 0.8))
            M.cone(base, tip, 0.04, W, hair, 6)
    elif style == "helm":
        metal = M.mat("helm", of.get("pauldrons", "#7a7a82"), 0.4)
        M.ellipsoid(hc + Vector((0.0, hh * 0.05, -hdp * 0.02)), (hw * 0.56, hh * 0.5, hdp * 0.56), W, metal, 8, 18, lat_max=88)
        M.tube([(hc + Vector((0.0, hh * 0.02, -hdp * 0.02)), hw * 0.6, hdp * 0.6, W),
                (hc + Vector((0.0, hh * 0.08, -hdp * 0.02)), hw * 0.6, hdp * 0.6, W)], metal, n=18)
        M.tube([(hc + Vector((0.0, hh * 0.08, hdp * 0.5)), 0.03, 0.02, W),
                (hc + Vector((0.0, -hh * 0.12, hdp * 0.56)), 0.03, 0.02, W)], metal, n=6)
    elif style == "hood":
        hood_c = hc + Vector((0.0, hh * 0.04, -hdp * 0.09))
        M.ellipsoid(hood_c, (hw * 0.6, hh * 0.58, hdp * 0.6), W, hair, 8, 18, lat_max=118)
        M.cone(hood_c + Vector((0.0, hh * 0.3, -hdp * 0.35)), hood_c + Vector((0.0, hh * 0.05, -hdp * 0.78)), 0.08, W, hair, 6)

    if of.get("scarf_on"):
        sy = top_y - 0.01
        rr = nr + 0.04
        loop = []
        for k in range(12):
            t = 2.0 * math.pi * k / 12
            loop.append((Vector((math.cos(t) * rr * 1.15, sy + (0.01 if math.sin(t) > 0 else -0.005), math.sin(t) * rr)), 0.032, 0.032, {"chest": 1.0}))
        M.tube(loop, scarf, n=8, loop=True)
        M.tube([(Vector((0.06, sy, -rr)), 0.03, 0.045, {"chest": 1.0}),
                (Vector((0.1, sy - 0.12, -rr - 0.06)), 0.025, 0.04, {"chest": 1.0})], scarf, n=6)

    return M


def make_material(name, color, rough, glow):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    c = color.lstrip("#")
    rgb = [int(c[i:i + 2], 16) / 255.0 for i in (0, 2, 4)]
    lin = [x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in rgb]
    bsdf.inputs["Base Color"].default_value = (lin[0], lin[1], lin[2], 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    if glow > 0.0:
        for key in ("Emission Color", "Emission"):
            if key in bsdf.inputs:
                bsdf.inputs[key].default_value = (lin[0], lin[1], lin[2], 1.0)
                break
        if "Emission Strength" in bsdf.inputs:
            bsdf.inputs["Emission Strength"].default_value = glow
    return mat


def make_armature(data):
    arm = bpy.data.armatures.new("Rig")
    obj = bpy.data.objects.new("Rig", arm)
    bpy.context.scene.collection.objects.link(obj)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    pos = {b["name"]: to_blender(b["pos"]) for b in data["bones"]}
    par = {b["name"]: b["parent"] for b in data["bones"]}
    kids = {}
    for b in data["bones"]:
        kids.setdefault(b["parent"], []).append(b["name"])
    prefer = {"chest": "head", "root": "hips", "hips": "spine"}
    for b in data["bones"]:
        nm = b["name"]
        eb = arm.edit_bones.new(nm)
        eb.head = pos[nm]
        ch = prefer.get(nm) or (kids.get(nm, [None])[0])
        tail = None
        if ch and ch in pos and (pos[ch] - pos[nm]).length > 0.02:
            tail = pos[ch]
        if tail is None:
            p = par.get(nm, "")
            d = (pos[nm] - pos[p]) if p in pos and (pos[nm] - pos[p]).length > 1e-4 else Vector((0.0, 0.0, 1.0))
            if nm == "head":
                d = Vector((0.0, 0.0, 1.0))
            tail = pos[nm] + d.normalized() * 0.06
        eb.tail = tail
    for b in data["bones"]:
        if b["parent"]:
            arm.edit_bones[b["name"]].parent = arm.edit_bones[b["parent"]]
            arm.edit_bones[b["name"]].use_connect = False
    bpy.ops.object.mode_set(mode="OBJECT")
    return obj


def make_mesh(M, rig, name):
    me = bpy.data.meshes.new(name)
    me.from_pydata([to_blender(v) for v in M.verts], [], [f for f, _m in M.faces])
    me.update()
    for nm, col, rough, glow in M.mats:
        me.materials.append(make_material(nm, col, rough, glow))
    for i, (_f, m) in enumerate(M.faces):
        me.polygons[i].material_index = m
        me.polygons[i].use_smooth = True
    obj = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(obj)
    groups = {}
    for i, w in enumerate(M.weights):
        for bone, val in w.items():
            if bone not in groups:
                groups[bone] = obj.vertex_groups.new(name=bone)
            groups[bone].add([i], val, "REPLACE")
    # нормали наружу у замкнутых частей
    bpy.context.view_layer.objects.active = obj
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    obj.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    obj.parent = rig
    mod = obj.modifiers.new("Armature", "ARMATURE")
    mod.object = rig
    return obj


def export(path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    kw = dict(filepath=path, export_format="GLB", export_animations=False, export_skins=True, export_yup=True,
              export_apply=False)
    try:
        bpy.ops.export_scene.gltf(**kw)
    except TypeError:
        bpy.ops.export_scene.gltf(filepath=path, export_format="GLB")


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    for jp in args:
        with open(jp, encoding="utf-8") as f:
            data = json.load(f)
        bpy.ops.wm.read_factory_settings(use_empty=True)
        rig = make_armature(data)
        M = build(data)
        make_mesh(M, rig, "Body_" + data["id"])
        out = data["glb"]
        export(out)
        # исходник для лепки — в папке, которую Godot не импортирует (.gdignore)
        src_dir = os.path.join(os.path.dirname(os.path.dirname(out)), "_src")
        os.makedirs(src_dir, exist_ok=True)
        open(os.path.join(src_dir, ".gdignore"), "a").close()
        bpy.ops.wm.save_as_mainfile(filepath=os.path.join(src_dir, data["id"] + "_blockout.blend"))
        print("BLOCKOUT %s: %d verts, %d faces -> %s" % (data["id"], len(M.verts), len(M.faces), out))


main()
