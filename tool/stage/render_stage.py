"""자료 40개를 유리 블록으로 세운 무대 장면을 Blender 로 렌더링합니다.

실행: blender -b -P tool/stage/render_stage.py -- [--preview] [--day | --night]

만드는 파일 (assets/stage/):
  day_base.jpg / day_lit.jpg      밝은 무대. 닫힌 블록은 흰색, 열린 블록은 등급 색.
  night_base.jpg / night_lit.jpg  어두운 무대. 유리 블록에 등급 색 불이 켜진다.
  tiles.json  블록마다 화면에서 차지하는 다각형과 꼭대기 위치 (0~1 좌표)

두 무대는 블록 배치와 카메라가 같아 tiles.json 하나를 함께 씁니다.
앱은 base 위에, 열리는 자료의 블록 자리에만 lit 를 겹쳐 그립니다.
블록 높이는 자료의 레코드 수(로그 눈금)이고, 앞줄일수록 민감한 자료입니다.
"""
import json
import math
import os
import sys

import bpy
from bpy_extras.object_utils import world_to_camera_view
from mathutils import Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "stage")
PREVIEW = "--preview" in sys.argv
MODES = [m for m in ("day", "night") if f"--{m}" in sys.argv] or ["day", "night"]

COLS, ROWS = 8, 5
PITCH = 1.3  # 블록 중심 사이 거리
SIZE = 1.0   # 블록 한 변

HIGH_ALONE = {"rrn", "health", "credential"}
EXTRA = {"address", "account", "birth"}
DIRECT = {"phone", "studentId", "email", "snsId", "plate", "license", "signature"}


def grade(pii):
    """lib/exposure.dart 의 gradeFor 와 같은 규칙. 0 높음, 1 중간, 2 낮음, 3 없음."""
    s = set(pii)
    if not s:
        return 3
    if s & HIGH_ALONE:
        return 0
    if "name" in s and s & EXTRA:
        return 0
    if "name" in s and s & DIRECT:
        return 1
    if "photo" in s:
        return 1
    return 2


# 밝은 무대의 블록 색: 높음 빨강, 중간 주황, 낮음 노랑, 개인정보 없음 파랑.
DAY = [(0.93, 0.07, 0.06), (1.0, 0.36, 0.02), (1.0, 0.74, 0.05), (0.07, 0.33, 1.0)]
DAY_CLOSED = (0.74, 0.72, 0.69)

# 어두운 무대의 불빛 색: 민감할수록 뜨겁게. 개인정보가 없는 자료는 차가운 흰빛.
GLOW = [
    ((1.0, 0.10, 0.03), 1.5),
    ((1.0, 0.40, 0.04), 1.05),
    ((1.0, 0.74, 0.34), 0.8),
    ((0.50, 0.66, 1.0), 0.6),
]


def load_resources():
    with open(os.path.join(ROOT, "assets", "data", "org.json"), encoding="utf-8") as f:
        data = json.load(f)
    rs = []
    for r in data["resources"]:
        pii = r["classification"]["piiTypes"]
        rs.append({"id": r["id"], "name": r["name"], "records": r["records"], "grade": grade(pii)})
    # 앱의 sortedResources 와 같은 순서: 등급, 레코드 많은 순, 이름
    rs.sort(key=lambda r: (r["grade"], -r["records"], r["name"]))
    return rs


def height(r, max_records):
    if r["grade"] == 3:
        return 0.16
    return 0.22 + 1.7 * math.log10(r["records"] + 1) / math.log10(max_records + 1)


def principled(name):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    return m, m.node_tree.nodes["Principled BSDF"]


def set_input(node, names, value):
    for n in names:
        if n in node.inputs:
            node.inputs[n].default_value = value
            return


def box(name, x, y, z0, z1, half, bevel):
    bpy.ops.mesh.primitive_cube_add(size=1, location=(x, y, (z0 + z1) / 2))
    o = bpy.context.active_object
    o.name = name
    o.scale = (half * 2, half * 2, z1 - z0)
    bpy.ops.object.transform_apply(scale=True)
    if bevel > 0:
        b = o.modifiers.new("bevel", "BEVEL")
        b.width = bevel
        b.segments = 4
        bpy.ops.object.shade_smooth()
    return o


def build(mode):
    day = mode == "day"
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    rs = load_resources()
    assert len(rs) == COLS * ROWS, len(rs)
    max_records = max(r["records"] for r in rs)

    glass, g = principled("glass")
    set_input(g, ["Base Color"], (0.92, 0.96, 1.0, 1))
    set_input(g, ["Roughness"], 0.06)
    set_input(g, ["IOR"], 1.46)
    set_input(g, ["Transmission Weight", "Transmission"], 1.0)

    floor_m, f = principled("floor")
    if day:
        set_input(f, ["Base Color"], (0.74, 0.70, 0.64, 1))
        set_input(f, ["Roughness"], 0.7)
    else:
        set_input(f, ["Base Color"], (0.006, 0.006, 0.007, 1))
        set_input(f, ["Roughness"], 0.3)

    def clay(name, color):
        m, b = principled(name)
        set_input(b, ["Base Color"], (*color, 1))
        set_input(b, ["Roughness"], 0.5)
        set_input(b, ["Coat Weight", "Coat"], 0.12)
        return m

    clay_closed = clay("closed", DAY_CLOSED)
    clay_open = [clay(f"open{i}", c) for i, c in enumerate(DAY)]

    glow_m = []
    for i, (color, strength) in enumerate(GLOW):
        m = bpy.data.materials.new(f"glow{i}")
        m.use_nodes = True
        nt = m.node_tree
        nt.nodes.clear()
        e = nt.nodes.new("ShaderNodeEmission")
        e.inputs["Color"].default_value = (*color, 1)
        e.inputs["Strength"].default_value = strength
        out = nt.nodes.new("ShaderNodeOutputMaterial")
        nt.links.new(e.outputs[0], out.inputs[0])
        glow_m.append(m)

    bpy.ops.mesh.primitive_plane_add(size=400, location=(0, 0, 0))
    bpy.context.active_object.data.materials.append(floor_m)

    tiles, cores, shells = [], [], []
    for i, r in enumerate(rs):
        row, col = divmod(i, COLS)  # row 0 이 카메라에 가장 가까운 앞줄
        x = (col - (COLS - 1) / 2) * PITCH
        y = (row - (ROWS - 1) / 2) * PITCH
        h = height(r, max_records)
        if day:
            shell = box(f"shell_{r['id']}", x, y, 0.0, h, SIZE / 2, 0.13)
            shell.data.materials.append(clay_closed)
            shell["open_material"] = clay_open[r["grade"]].name
            shells.append(shell)
        else:
            shell = box(f"shell_{r['id']}", x, y, 0.0, h, SIZE / 2, 0.06)
            shell.data.materials.append(glass)
            shells.append(shell)
            inset = 0.17
            core = box(f"core_{r['id']}", x, y, 0.03, max(h - 0.07, 0.06), SIZE / 2 - inset, 0.03)
            core.data.materials.append(glow_m[r["grade"]])
            cores.append(core)
        tiles.append((r, x, y, h))

    # 조명: 위·뒤의 큰 면광으로 유리 가장자리에 빛줄기를 만든다.
    def area(name, loc, rot, size, power, color=(1, 1, 1)):
        bpy.ops.object.light_add(type="AREA", location=loc, rotation=rot)
        l = bpy.context.active_object
        l.name = name
        l.data.shape = "RECTANGLE"
        l.data.size, l.data.size_y = size
        l.data.energy = power
        l.data.color = color
        return l

    if day:
        bpy.ops.object.light_add(type="SUN", rotation=(math.radians(38), math.radians(-24), math.radians(20)))
        sun = bpy.context.active_object
        sun.data.energy = 2.3
        sun.data.angle = math.radians(14)
        sun.data.color = (1.0, 0.96, 0.9)
    else:
        # 면광은 유리 블록만 비춘다. 바닥까지 비추면 무대가 뿌옇게 뜬다.
        only_glass = bpy.data.collections.new("only_glass")
        for sh in shells:
            only_glass.objects.link(sh)
        for name, loc, rot, size, power, color in [
            ("back", (0, 9.5, 5.0), (math.radians(-62), 0, 0), (16, 3.0), 1500, (0.86, 0.92, 1.0)),
            ("top", (0, 0.5, 8.5), (0, 0, 0), (9, 5), 260, (1, 1, 1)),
            ("left", (-10.5, -2, 3.2), (0, math.radians(-70), 0), (2.2, 9), 360, (0.8, 0.88, 1.0)),
        ]:
            l = area(name, loc, rot, size, power, color)
            l.light_linking.receiver_collection = only_glass

    world = bpy.data.worlds.new("world")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs[0].default_value = (0.9, 0.94, 1.0, 1) if day else (0, 0, 0, 1)
    bg.inputs[1].default_value = 0.5 if day else 1.0

    bpy.ops.object.camera_add()
    cam = bpy.context.active_object
    scene.camera = cam
    cam.data.lens = 58
    target = Vector((0, 0.15, 0.35))
    direction = Vector((0, -1.0, 1.5)).normalized()
    scene.render.resolution_x, scene.render.resolution_y = 2000, 1250

    def place(dist):
        cam.location = target + direction * dist
        cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
        bpy.context.view_layer.update()

    def corners(x, y, h):
        s = SIZE / 2
        return [Vector((x + dx, y + dy, z)) for dx in (-s, s) for dy in (-s, s) for z in (0, h)]

    def project(p):
        v = world_to_camera_view(scene, cam, p)
        return (v.x, 1 - v.y)

    # 모든 블록이 여백을 두고 화면에 들어올 때까지 물러난다.
    dist = 8.0
    while True:
        place(dist)
        pts = [project(p) for (_, x, y, h) in tiles for p in corners(x, y, h)]
        xs, ys = [p[0] for p in pts], [p[1] for p in pts]
        if min(xs) > 0.085 and max(xs) < 0.915 and min(ys) > 0.13 and max(ys) < 0.87:
            break
        dist += 0.15

    def hull(points):
        pts = sorted(set(points))
        def cross(o, a, b):
            return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])
        lower, upper = [], []
        for p in pts:
            while len(lower) >= 2 and cross(lower[-2], lower[-1], p) <= 0:
                lower.pop()
            lower.append(p)
        for p in reversed(pts):
            while len(upper) >= 2 and cross(upper[-2], upper[-1], p) <= 0:
                upper.pop()
            upper.append(p)
        return lower[:-1] + upper[:-1]

    meta = {"aspect": 2000 / 1250, "tiles": []}
    for r, x, y, h in tiles:
        poly = hull([project(p) for p in corners(x, y, h)])
        top = project(Vector((x, y, h)))
        meta["tiles"].append({
            "id": r["id"],
            "poly": [[round(a, 4), round(b, 4)] for a, b in poly],
            "top": [round(top[0], 4), round(top[1], 4)],
        })
    os.makedirs(OUT, exist_ok=True)
    with open(os.path.join(OUT, "tiles.json"), "w", encoding="utf-8") as fjson:
        json.dump(meta, fjson, ensure_ascii=False, separators=(",", ":"))

    scene.render.engine = "CYCLES"
    prefs = bpy.context.preferences.addons["cycles"].preferences
    try:
        prefs.compute_device_type = "METAL"
        prefs.get_devices()
        for d in prefs.devices:
            d.use = True
        scene.cycles.device = "GPU"
    except Exception as e:  # GPU 가 없으면 CPU 로 렌더링한다.
        print("GPU 사용 불가:", e)
    scene.cycles.samples = 48 if PREVIEW else 420
    scene.cycles.use_denoising = True
    scene.cycles.max_bounces = 14
    scene.cycles.transmission_bounces = 14
    scene.cycles.glossy_bounces = 8
    scene.cycles.caustics_refractive = True
    scene.cycles.sample_clamp_indirect = 8.0
    if PREVIEW:
        scene.render.resolution_percentage = 50
    if day:
        scene.view_settings.view_transform = "Standard"
    else:
        scene.view_settings.view_transform = "AgX"
        scene.view_settings.look = "AgX - Medium High Contrast"
    scene.render.image_settings.file_format = "JPEG"
    scene.render.image_settings.quality = 90

    def render(name, lit):
        for c in cores:
            c.hide_render = not lit
        if day:
            for sh in shells:
                sh.data.materials[0] = bpy.data.materials[sh["open_material"]] if lit else clay_closed
        scene.render.filepath = os.path.join(OUT, name)
        bpy.ops.render.render(write_still=True)

    render(f"{mode}_base.jpg", False)
    render(f"{mode}_lit.jpg", True)


for mode in MODES:
    build(mode)
