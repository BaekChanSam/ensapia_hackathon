"""소품 그림의 그림자 가장자리를 다듬습니다.

render_objects.py 가 만든 PNG 는 그림자받이 바닥 때문에 네모난 옅은 얼룩이 남습니다.
옅은 알파를 0 으로 깎고, 그림 가장자리로 갈수록 그림자를 지운 뒤, 여백을 잘라 냅니다.

    python3 tool/stage/clean_objects.py <이름 ...>

이름은 방금 뽑은 물건만 적습니다. 이미 다듬은 그림에 다시 돌리면 그림자가 한 번 더 깎입니다.
"""
import os
import sys

import numpy as np
from PIL import Image

ROOT = os.path.join(os.path.dirname(__file__), '..', '..')
DIRS = [os.path.join(ROOT, 'assets', 'objects')]
NAMES = sys.argv[1:]
if not NAMES:
    sys.exit('다듬을 물건 이름을 적어 주세요. 예: python3 tool/stage/clean_objects.py calendar lens')
PATHS = [p for n in NAMES for p in (os.path.join(d, n + '.png') for d in DIRS) if os.path.exists(p)]
FLOOR = 0.045   # 이보다 옅은 그림자는 지웁니다.
EDGE = 90       # 그림 가장자리에서 이만큼 안쪽까지 그림자를 서서히 지웁니다.
PAD = 12

for path in PATHS:
    im = Image.open(path).convert('RGBA')
    px = np.asarray(im).astype(np.float32) / 255
    a = px[..., 3]
    h, w = a.shape

    solid = a > 0.9
    soft = np.clip((a - FLOOR) / (0.9 - FLOOR), 0, 1) * 0.9
    ys, xs = np.mgrid[0:h, 0:w]
    edge = np.minimum.reduce([xs, ys, w - 1 - xs, h - 1 - ys]).astype(np.float32)
    fade = np.clip(edge / EDGE, 0, 1)
    fade = fade * fade * (3 - 2 * fade)
    px[..., 3] = np.where(solid, a, soft * fade)

    keep = px[..., 3] > 0.004
    rows, cols = np.where(keep.any(1))[0], np.where(keep.any(0))[0]
    box = (
        max(cols[0] - PAD, 0), max(rows[0] - PAD, 0),
        min(cols[-1] + PAD + 1, w), min(rows[-1] + PAD + 1, h),
    )
    out = Image.fromarray((px * 255 + 0.5).astype(np.uint8), 'RGBA').crop(box)
    out.save(path, optimize=True)
    print(os.path.basename(path), out.size)
