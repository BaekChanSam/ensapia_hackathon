"""render_kit.py 가 뽑은 블록 그림을 한 장으로 묶습니다.

실행: python3 tool/stage/pack_kit.py   (Pillow 필요)

만드는 파일 (assets/stage/):
  kit_day.webp, kit_night.webp  블록 그림을 빈틈없이 잘라 붙인 한 장
  kit.json                      그림마다 자리 [x, y, 폭, 높이, 기준점 x, 기준점 y, 한 변의 픽셀 수]
기준점은 블록 바닥 가운데가 그 그림 안에서 놓이는 자리입니다.
"""
import json
import os

from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SRC = os.path.join(ROOT, "tool", "stage", ".kit")
OUT = os.path.join(ROOT, "assets", "stage")
WIDTH = 2048
PAD = 2

meta = json.load(open(os.path.join(SRC, "meta.json"), encoding="utf-8"))
out = {"heights": meta["heights"], "view": meta["view"]}

for mode in ("day", "night"):
    items = []
    for key, m in meta[mode].items():
        im = Image.open(os.path.join(SRC, m["file"])).convert("RGBA")
        # 거의 안 보이는 가장자리는 버립니다.
        box = im.getchannel("A").point(lambda a: 255 if a > 3 else 0).getbbox()
        im = im.crop(box)
        items.append((key, im, m["anchor"][0] - box[0], m["anchor"][1] - box[1], m["unit"]))
    items.sort(key=lambda t: -t[1].height)

    x = y = row = 0
    placed = []
    for key, im, ax, ay, unit in items:
        if x + im.width > WIDTH:
            x, y, row = 0, y + row + PAD, 0
        placed.append((key, im, x, y, ax, ay, unit))
        x += im.width + PAD
        row = max(row, im.height)
    atlas = Image.new("RGBA", (WIDTH, y + row), (0, 0, 0, 0))
    sprites = {}
    for key, im, x, y, ax, ay, unit in placed:
        atlas.paste(im, (x, y))
        sprites[key] = [x, y, im.width, im.height, round(ax, 2), round(ay, 2), unit]
    name = f"kit_{mode}.webp"
    atlas.save(os.path.join(OUT, name), "WEBP", quality=92, method=6)
    out[mode] = {"image": name, "size": [atlas.width, atlas.height], "sprites": dict(sorted(sprites.items()))}
    print(name, atlas.size, len(sprites), "장", os.path.getsize(os.path.join(OUT, name)) // 1024, "KB")

with open(os.path.join(OUT, "kit.json"), "w", encoding="utf-8") as f:
    json.dump(out, f, ensure_ascii=False, separators=(",", ":"))
