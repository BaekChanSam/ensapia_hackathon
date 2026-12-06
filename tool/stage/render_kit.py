"""블록을 한 개씩 따로 렌더링해 "블록 묶음"을 만듭니다.

render_stage.py 의 무대는 가상 자료 40개에 맞춘 그림 한 장이라 자료 수가 다르면 쓸 수 없습니다.
사용자가 올린 드라이브 스캔처럼 자료 수와 높이가 제각각일 때는, 여기서 뽑아 둔 블록 그림을
앱이 자료 수만큼 줄 세워 놓습니다. 재질, 조명, 보는 각도는 render_stage.py 와 같습니다.

실행: blender -b -P tool/stage/render_kit.py -- [--preview] [--day | --night]
      python3 tool/stage/pack_kit.py

만드는 파일 (tool/stage/.kit/): 블록마다 PNG 한 장과 meta.json. pack_kit.py 가 이것을
assets/stage/kit_day.webp, kit_night.webp, kit.json 으로 묶습니다.
"""
import json
import math
import os
import sys

import bpy
from bpy_extras.object_utils import world_to_camera_view
from mathutils import Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "tool", "stage", ".kit")
PREVIEW = "--preview" in sys.argv
MODES = [m for m in ("day", "night") if f"--{m}" in sys.argv] or ["day", "night"]

SIZE = 1.0
# 높이 단계. 0번은 개인정보가 없는 자료의 납작한 블록, 1~8번은 레코드 수(로그 눈금)에 따른 높이.
HEIGHTS = [0.16] + [round(0.22 + 1.7 * k / 7, 3) for k in range(8)]

PX = 240                    # 블록 한 변이 차지하는 픽셀 수
FRAME = (1.6, 2.6)          # 블록 그림 한 장의 크기 (블록 한 변 = 1)
SHADOW_PX = 120
SHADOW_FRAME = (4.4, 4.4)

# 아래 색과 재질 값은 render_stage.py 와 같아야 합니다.
DAY = [(0.93, 0.07, 0.06), (1.0, 0.36, 0.02), (1.0, 0.74, 0.05), (0.07, 0.33, 1.0)]
DAY_CLOSED = (0.74, 0.72, 0.69)
GLOW = [
    ((1.0, 0.10, 0.03), 1.5),
    ((1.0, 0.40, 0.04), 1.05),
    ((1.0, 0.74, 0.34), 0.8),
    ((0.50, 0.66, 1.0), 0.6),
]
DIRECTION = Vector((0, -1.0, 1.5)).normalized()  # 블록에서 카메라 쪽


def principled(name):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    return m, m.node_tree.nodes["Principled BSDF"]


def set_input(node, names, value):
    for n in names:
        if n in node.inputs:
            node.inputs[n].default_value = value
            return


def box(name, z0, z1, half, bevel):
    bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 0, (z0 + z1) / 2))
    o = bpy.context.active_object
    o.name = name
    o.scale = (half * 2, half * 2, z1 - z0)
    bpy.ops.object.transform_apply(scale=True)
    b = o.modifiers.new("bevel", "BEVEL")
    b.width = bevel
    b.segments = 4
    bpy.ops.object.shade_smooth()
    return o


def variants(level):
    """이 높이 단계에서 필요한 그림. 개인정보 없음(3)은 0번 높이만, 나머지 등급은 1번부터."""
    return ["base"] + (["g3"] if level == 0 else ["g0", "g1", "g2"])


def build(mode, meta):
    day = mode == "day"
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene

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

    clay_m = {"base": clay("closed", DAY_CLOSED)}
    for i, c in enumerate(DAY):
        clay_m[f"g{i}"] = clay(f"open{i}", c)

    glow_m = {}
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
        glow_m[f"g{i}"] = m

    # 바닥은 블록에 빛을 되비추는 데만 쓰고 그림에는 넣지 않습니다. 그림자 그림에서만 보입니다.
    bpy.ops.mesh.primitive_plane_add(size=400, location=(0, 0, 0))
    floor = bpy.context.active_object
    floor.data.materials.append(floor_m)
    floor.visible_camera = False

    only_glass = None
    if day:
        bpy.ops.object.light_add(type="SUN", rotation=(math.radians(38), math.radians(-24), math.radians(20)))
        sun = bpy.context.active_object
        sun.data.energy = 2.3
        sun.data.angle = math.radians(14)
        sun.data.color = (1.0, 0.96, 0.9)
    else:
        only_glass = bpy.data.collections.new("only_glass")
        for name, loc, rot, size, power, color in [
            ("back", (0, 9.5, 5.0), (math.radians(-62), 0, 0), (16, 3.0), 1500, (0.86, 0.92, 1.0)),
            ("top", (0, 0.5, 8.5), (0, 0, 0), (9, 5), 260, (1, 1, 1)),
            ("left", (-10.5, -2, 3.2), (0, math.radians(-70), 0), (2.2, 9), 360, (0.8, 0.88, 1.0)),
        ]:
            bpy.ops.object.light_add(type="AREA", location=loc, rotation=rot)
            l = bpy.context.active_object
            l.name = name
            l.data.shape = "RECTANGLE"
            l.data.size, l.data.size_y = size
            l.data.energy = power
            l.data.color = color
            l.light_linking.receiver_collection = only_glass

    world = bpy.data.worlds.new("world")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs[0].default_value = (0.9, 0.94, 1.0, 1) if day else (0, 0, 0, 1)
    bg.inputs[1].default_value = 0.5 if day else 1.0

    # 원근 없는 카메라. 블록이 어디에 놓이든 같은 그림이라 줄 세워 붙일 수 있습니다.
    bpy.ops.object.camera_add()
    cam = bpy.context.active_object
    scene.camera = cam
    cam.data.type = "ORTHO"
    up = Vector((0, DIRECTION.z, -DIRECTION.y))  # 화면 위쪽 방향 (0, 0.832, 0.555)

    def frame(size, px, center_up):
        w, h = size
        scene.render.resolution_x, scene.render.resolution_y = round(w * px), round(h * px)
        cam.data.ortho_scale = max(w, h)
        target = up * center_up
        cam.location = target + DIRECTION * 30
        cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
        bpy.context.view_layer.update()
        v = world_to_camera_view(scene, cam, Vector((0, 0, 0)))
        # 블록 바닥 가운데가 그림에서 놓이는 자리(픽셀, 왼쪽 위 기준)
        return [round(v.x * w * px, 2), round((1 - v.y) * h * px, 2)]

    scene.render.engine = "CYCLES"
    prefs = bpy.context.preferences.addons["cycles"].preferences
    try:
        prefs.compute_device_type = "METAL"
        prefs.get_devices()
        for d in prefs.devices:
            d.use = True
        scene.cycles.device = "GPU"
    except Exception as e:
        print("GPU 사용 불가:", e)
    scene.cycles.samples = 32 if PREVIEW else 320
    scene.cycles.use_denoising = True
    scene.cycles.max_bounces = 14
    scene.cycles.transmission_bounces = 14
    scene.cycles.glossy_bounces = 8
    scene.cycles.caustics_refractive = True
    scene.cycles.sample_clamp_indirect = 8.0
    scene.render.film_transparent = True
    if day:
        scene.view_settings.view_transform = "Standard"
    else:
        scene.view_settings.view_transform = "AgX"
        scene.view_settings.look = "AgX - Medium High Contrast"
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"

    def render(name):
        scene.render.filepath = os.path.join(OUT, name)
        bpy.ops.render.render(write_still=True)

    # 블록 가운데가 그림 가운데쯤 오도록, 가장 높은 블록 기준으로 화면 가운데를 잡습니다.
    span_lo = -up.y * SIZE / 2
    span_hi = up.y * SIZE / 2 + up.z * HEIGHTS[-1]
    block_center = (span_lo + span_hi) / 2

    for level, h in enumerate(HEIGHTS):
        if day:
            shell = box("shell", 0.0, h, SIZE / 2, 0.13)
            shell.data.materials.append(clay_m["base"])
            core = None
        else:
            shell = box("shell", 0.0, h, SIZE / 2, 0.06)
            shell.data.materials.append(glass)
            only_glass.objects.link(shell)
            core = box("core", 0.03, max(h - 0.07, 0.06), SIZE / 2 - 0.17, 0.03)
            core.data.materials.append(glow_m["g0"])

        anchor = frame(FRAME, PX, block_center)
        for v in variants(level):
            if day:
                shell.data.materials[0] = clay_m[v]
            else:
                core.hide_render = v == "base"
                if v != "base":
                    core.data.materials[0] = glow_m[v]
            name = f"{mode}_{v}_{level}.png"
            render(name)
            meta[mode][f"{v}_{level}"] = {"file": name, "anchor": anchor, "unit": PX}

        if day:
            # 바닥에 떨어지는 그림자만 따로 뽑습니다. 블록은 그림자를 만들되 그림에는 넣지 않습니다.
            floor.is_shadow_catcher = True
            floor.visible_camera = True
            shell.visible_camera = False
            anchor = frame(SHADOW_FRAME, SHADOW_PX, 0.0)
            name = f"day_shadow_{level}.png"
            render(name)
            meta[mode][f"shadow_{level}"] = {"file": name, "anchor": anchor, "unit": SHADOW_PX}
            floor.is_shadow_catcher = False
            floor.visible_camera = False

        for o in (shell, core):
            if o is not None:
                bpy.data.objects.remove(o, do_unlink=True)

    meta["view"] = {"y": round(up.y, 5), "z": round(up.z, 5)}


os.makedirs(OUT, exist_ok=True)
meta_path = os.path.join(OUT, "meta.json")
meta = json.load(open(meta_path, encoding="utf-8")) if os.path.exists(meta_path) else {}
meta["heights"] = HEIGHTS
for mode in MODES:
    meta[mode] = {}
    build(mode, meta)
with open(meta_path, "w", encoding="utf-8") as fjson:
    json.dump(meta, fjson, ensure_ascii=False, indent=1)
