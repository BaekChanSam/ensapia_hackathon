"""화면 가장자리에 놓는 3D 물건을 Blender 로 만들어 배경이 투명한 그림으로 뽑습니다.

실행: blender -b -P tool/stage/render_objects.py -- [--preview] [이름 ...]

물건은 바닥에 눕혀 놓고 위에서 내려다봅니다. 바닥은 그림자만 받습니다.
만드는 파일: assets/objects/<이름>.png
(folder, docs, key, lock, card, mail, toggle, calendar, lens, calc, clipboard, sheet)

뽑은 뒤에는 python3 tool/stage/clean_objects.py <이름 ...> 으로 그림자 가장자리를 다듬습니다.
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "objects")
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
PREVIEW = "--preview" in ARGS
ONLY = [a for a in ARGS if not a.startswith("--")]

WHITE = (0.9, 0.89, 0.87)
GRAY = (0.62, 0.63, 0.66)
DARK = (0.03, 0.03, 0.035)
RED = (0.93, 0.07, 0.06)
ORANGE = (1.0, 0.36, 0.02)
YELLOW = (1.0, 0.70, 0.04)
BLUE = (0.07, 0.33, 1.0)
GREEN = (0.02, 0.72, 0.42)

_materials = {}


def material(color, rough=0.42):
    key = (color, rough)
    if key not in _materials:
        m = bpy.data.materials.new(f"m{len(_materials)}")
        m.use_nodes = True
        b = m.node_tree.nodes["Principled BSDF"]
        b.inputs["Base Color"].default_value = (*color, 1)
        b.inputs["Roughness"].default_value = rough
        for name in ("Coat Weight", "Coat"):
            if name in b.inputs:
                b.inputs[name].default_value = 0.18
                break
        _materials[key] = m
    return _materials[key]


def finish(obj, color, bevel, rough=0.42):
    """재질을 입히고 모서리를 둥글린다."""
    bpy.context.view_layer.objects.active = obj
    for o in bpy.context.selected_objects:
        o.select_set(False)
    obj.select_set(True)
    obj.data.materials.append(material(color, rough))
    if bevel > 0:
        b = obj.modifiers.new("bevel", "BEVEL")
        b.width = bevel
        b.segments = 5
        b.limit_method = "ANGLE"
    try:
        bpy.ops.object.shade_smooth_by_angle(angle=math.radians(50))
    except Exception:
        bpy.ops.object.shade_smooth()
    return obj


def outline_plate(points, t, z, color, bevel=None, rot=0.0, at=(0, 0)):
    """평면 다각형을 두께 t 만큼 올린 판. points 는 (x, y) 목록."""
    mesh = bpy.data.meshes.new("plate")
    bm = bmesh.new()
    verts = [bm.verts.new((x, y, 0)) for x, y in points]
    face = bm.faces.new(verts)
    ext = bmesh.ops.extrude_face_region(bm, geom=[face])
    top = [v for v in ext["geom"] if isinstance(v, bmesh.types.BMVert)]
    bmesh.ops.translate(bm, verts=top, vec=(0, 0, t))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new("plate", mesh)
    bpy.context.collection.objects.link(obj)
    obj.location = (at[0], at[1], z)
    obj.rotation_euler = (0, 0, math.radians(rot))
    return finish(obj, color, min(t * 0.42, 0.06) if bevel is None else bevel)


def rounded(w, h, r, seg=10):
    r = min(r, w / 2 - 1e-4, h / 2 - 1e-4)
    pts = []
    for cx, cy, a0 in ((w / 2 - r, h / 2 - r, 0), (-w / 2 + r, h / 2 - r, 90),
                       (-w / 2 + r, -h / 2 + r, 180), (w / 2 - r, -h / 2 + r, 270)):
        for i in range(seg + 1):
            a = math.radians(a0 + 90 * i / seg)
            pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return pts


def plate(w, h, t, r, z, color, rot=0.0, at=(0, 0), bevel=None):
    return outline_plate(rounded(w, h, r), t, z, color, bevel, rot, at)


def disc(radius, t, z, color, at=(0, 0), bevel=None):
    pts = [(radius * math.cos(2 * math.pi * i / 48), radius * math.sin(2 * math.pi * i / 48)) for i in range(48)]
    return outline_plate(pts, t, z, color, bevel, 0.0, at)


def torus(major, minor, z, color, at=(0, 0), flatten=1.0):
    bpy.ops.mesh.primitive_torus_add(major_radius=major, minor_radius=minor,
                                     major_segments=72, minor_segments=24, location=(at[0], at[1], z))
    o = bpy.context.active_object
    o.scale = (1, 1, flatten)
    return finish(o, color, 0)


def ball(radius, z, color, at=(0, 0), flatten=1.0):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=radius, segments=48, ring_count=24, location=(at[0], at[1], z))
    o = bpy.context.active_object
    o.scale = (1, 1, flatten)
    return finish(o, color, 0)


# ---- 물건들 ----

def folder():
    plate(2.7, 1.95, 0.10, 0.16, 0.0, (0.92, 0.55, 0.02))            # 뒤판
    plate(1.0, 0.5, 0.10, 0.14, 0.0, (0.92, 0.55, 0.02), at=(-0.78, 1.02))  # 색인 귀
    plate(2.35, 1.7, 0.03, 0.06, 0.11, WHITE, rot=3, at=(0.05, 0.22))  # 삐져나온 종이
    plate(2.35, 1.7, 0.03, 0.06, 0.15, (0.97, 0.96, 0.95), rot=-2.5, at=(-0.05, 0.13))
    plate(2.7, 1.62, 0.12, 0.16, 0.19, YELLOW, at=(0, -0.165))          # 앞판
    plate(0.9, 0.2, 0.03, 0.1, 0.31, (1.0, 0.86, 0.45), at=(-0.62, 0.25))   # 이름표


def docs():
    plate(2.0, 2.6, 0.04, 0.12, 0.0, (0.86, 0.85, 0.83), rot=-9, at=(-0.1, 0.0))
    plate(2.0, 2.6, 0.04, 0.12, 0.05, (0.9, 0.89, 0.87), rot=6, at=(0.08, 0.04))
    plate(2.0, 2.6, 0.04, 0.12, 0.10, WHITE, rot=-2)
    z = 0.14
    a = math.radians(-2)

    def at(x, y):
        return (x * math.cos(a) - y * math.sin(a), x * math.sin(a) + y * math.cos(a))

    disc(0.24, 0.03, z, BLUE, at=at(-0.55, 0.85))
    plate(0.8, 0.12, 0.03, 0.06, z, GRAY, rot=-2, at=at(0.2, 0.92))
    plate(0.55, 0.12, 0.03, 0.06, z, (0.78, 0.79, 0.81), rot=-2, at=at(0.075, 0.72))
    for i, (w, c) in enumerate([(1.5, (0.78, 0.79, 0.81)), (1.5, RED), (1.2, (0.78, 0.79, 0.81)), (1.5, (0.78, 0.79, 0.81)), (0.9, (0.78, 0.79, 0.81))]):
        plate(w, 0.13, 0.03, 0.065, z, c, rot=-2, at=at(-0.75 + w / 2, 0.3 - i * 0.3))


def key():
    c = BLUE
    torus(0.58, 0.2, 0.2, c, at=(-1.0, 0), flatten=0.9)
    plate(1.95, 0.34, 0.3, 0.15, 0.05, c, at=(0.45, 0))
    plate(0.26, 0.42, 0.3, 0.08, 0.05, c, at=(1.2, -0.3))
    plate(0.26, 0.3, 0.3, 0.08, 0.05, c, at=(0.82, -0.24))


def lock():
    torus(0.52, 0.15, 0.3, (0.75, 0.76, 0.79), at=(0, 0.72), flatten=1.0)   # 고리
    plate(1.75, 1.45, 0.6, 0.34, 0.0, RED, at=(0, -0.2), bevel=0.14)        # 몸통
    disc(0.17, 0.04, 0.6, DARK, at=(0, -0.08))
    plate(0.13, 0.36, 0.04, 0.06, 0.6, DARK, at=(0, -0.3))


def card():
    plate(2.6, 1.65, 0.08, 0.2, 0.0, GREEN)
    z = 0.09
    plate(0.78, 0.95, 0.03, 0.14, z, (0.8, 0.96, 0.9), at=(-0.75, 0.05))
    disc(0.17, 0.03, z + 0.03, GREEN, at=(-0.75, 0.2))
    plate(0.5, 0.26, 0.03, 0.13, z + 0.03, GREEN, at=(-0.75, -0.2))
    for i, w in enumerate([1.15, 0.85, 1.15]):
        plate(w, 0.13, 0.03, 0.065, z, (0.8, 0.96, 0.9), at=(0.05 + w / 2, 0.35 - i * 0.3))
    plate(2.2, 0.1, 0.03, 0.05, z, (0.01, 0.5, 0.3), at=(0, -0.6))


def mail():
    plate(2.7, 1.8, 0.1, 0.14, 0.0, WHITE)
    # 봉투 덮개: 위쪽 두 모서리에서 가운데로 내려오는 세모
    outline_plate([(-1.28, 0.84), (1.28, 0.84), (0.14, -0.2), (-0.14, -0.2)], 0.05, 0.1, (0.84, 0.83, 0.81), bevel=0.02)
    disc(0.24, 0.07, 0.15, RED, at=(0, -0.12))


def toggle():
    plate(2.2, 1.14, 0.36, 0.57, 0.0, GREEN, bevel=0.12)
    ball(0.44, 0.38, WHITE, at=(0.53, 0), flatten=0.72)


def calendar():
    plate(2.2, 2.3, 0.14, 0.24, 0.0, WHITE)
    plate(2.2, 0.66, 0.17, 0.24, 0.0, RED, at=(0, 0.82))               # 달 이름 띠
    for x in (-0.55, 0.55):
        plate(0.17, 0.46, 0.12, 0.085, 0.14, (0.75, 0.76, 0.79), at=(x, 1.1))  # 고리
    for r in range(3):
        for c in range(4):
            color = RED if (r, c) == (1, 2) else (0.8, 0.8, 0.81)
            plate(0.3, 0.3, 0.035, 0.08, 0.14, color, at=(-0.69 + c * 0.46, 0.14 - r * 0.44))


def lens():
    ink = (0.13, 0.14, 0.17)
    plate(1.35, 0.36, 0.3, 0.16, 0.04, ORANGE, rot=-45, at=(0.68, -0.68))    # 손잡이
    disc(0.74, 0.07, 0.1, (0.62, 0.8, 1.0), at=(-0.4, 0.4), bevel=0.02)      # 유리
    torus(0.78, 0.17, 0.2, ink, at=(-0.4, 0.4), flatten=0.9)


def calc():
    ink = (0.13, 0.14, 0.17)
    plate(1.9, 2.5, 0.22, 0.28, 0.0, ink, bevel=0.08)
    plate(1.5, 0.56, 0.04, 0.12, 0.22, (0.74, 0.9, 0.82), at=(0, 0.78))      # 숫자 창
    for r in range(4):
        for c in range(4):
            color = WHITE
            if c == 3:
                color = GREEN if r == 3 else ORANGE
            plate(0.3, 0.28, 0.1, 0.09, 0.22, color, at=(-0.6 + c * 0.4, 0.2 - r * 0.38))


def clipboard():
    plate(2.0, 2.6, 0.1, 0.2, 0.0, BLUE)
    plate(1.66, 2.1, 0.03, 0.08, 0.1, WHITE, at=(0, -0.1))
    plate(0.9, 0.36, 0.13, 0.13, 0.1, (0.75, 0.76, 0.79), at=(0, 1.1))       # 집게
    line = (0.78, 0.79, 0.81)
    for i, mark in enumerate([GREEN, GREEN, RED, line]):
        y = 0.5 - i * 0.42
        plate(0.22, 0.22, 0.035, 0.06, 0.13, mark, at=(-0.56, y))
        plate(0.95 if i % 2 == 0 else 0.7, 0.12, 0.03, 0.06, 0.13, line, at=(-0.3 + (0.95 if i % 2 == 0 else 0.7) / 2, y))


def sheet():
    plate(2.6, 2.0, 0.1, 0.18, 0.0, WHITE)
    plate(2.36, 0.3, 0.035, 0.08, 0.1, GREEN, at=(0, 0.72))                  # 열 이름 줄
    for r in range(4):
        for c in range(4):
            color = (1.0, 0.33, 0.28) if c == 2 else (0.82, 0.82, 0.83)
            plate(0.53, 0.24, 0.035, 0.07, 0.1, color, at=(-0.915 + c * 0.61, 0.33 - r * 0.33))


OBJECTS = {
    # 이름: (만드는 함수, 화면에서 기울이는 각도, 화면에 담을 반지름)
    "folder": (folder, -12, 1.85),
    "docs": (docs, 14, 1.9),
    "key": (key, 32, 1.75),
    "lock": (lock, -10, 1.45),
    "card": (card, 18, 1.75),
    "mail": (mail, -8, 1.75),
    "toggle": (toggle, 16, 1.45),
    "calendar": (calendar, -10, 1.8),
    "lens": (lens, 8, 1.85),
    "calc": (calc, 12, 1.8),
    "clipboard": (clipboard, 10, 1.8),
    "sheet": (sheet, -14, 1.85),
}


def render(name):
    make, tilt, radius = OBJECTS[name]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _materials.clear()
    scene = bpy.context.scene
    make()

    # 물건 전체를 한 번에 기울인다.
    bpy.ops.object.empty_add(location=(0, 0, 0))
    pivot = bpy.context.active_object
    for o in list(scene.objects):
        if o is not pivot:
            o.parent = pivot
    pivot.rotation_euler = (0, 0, math.radians(tilt))

    bpy.ops.mesh.primitive_plane_add(size=60, location=(0, 0, 0))
    ground = bpy.context.active_object
    ground.is_shadow_catcher = True

    bpy.ops.object.light_add(type="AREA", location=(-3.2, 3.4, 6.5))
    key_light = bpy.context.active_object
    key_light.data.size = 5.5
    key_light.data.energy = 360
    key_light.rotation_euler = (math.radians(-24), math.radians(-22), 0)
    bpy.ops.object.light_add(type="AREA", location=(4, -3, 4))
    fill = bpy.context.active_object
    fill.data.size = 6
    fill.data.energy = 70
    fill.rotation_euler = (math.radians(35), math.radians(40), 0)

    world = bpy.data.worlds.new("world")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs[0].default_value = (1, 1, 1, 1)
    bg.inputs[1].default_value = 0.42

    bpy.ops.object.camera_add()
    cam = bpy.context.active_object
    scene.camera = cam
    cam.data.lens = 85
    target = Vector((0, 0, 0.15))
    direction = Vector((0, -0.22, 1)).normalized()
    # 85mm, 정사각 화면에서 반지름 radius 가 가장자리에 닿는 거리
    dist = radius / math.tan(math.atan(18 / 85)) * 1.04
    cam.location = target + direction * dist
    cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()

    scene.render.engine = "CYCLES"
    try:
        prefs = bpy.context.preferences.addons["cycles"].preferences
        prefs.compute_device_type = "METAL"
        prefs.get_devices()
        for d in prefs.devices:
            d.use = True
        scene.cycles.device = "GPU"
    except Exception as e:
        print("GPU 사용 불가:", e)
    scene.cycles.samples = 32 if PREVIEW else 220
    scene.cycles.use_denoising = True
    scene.render.film_transparent = True
    size = 420 if PREVIEW else 1000
    scene.render.resolution_x = scene.render.resolution_y = size
    scene.view_settings.view_transform = "Standard"
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.filepath = os.path.join(OUT, f"{name}.png")
    bpy.ops.render.render(write_still=True)


os.makedirs(OUT, exist_ok=True)
for n in (ONLY or list(OBJECTS)):
    render(n)
