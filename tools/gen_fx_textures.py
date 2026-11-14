"""Узоры магических кругов (1–5 колец): кольца, руны-засечки, звезда. Белое по прозрачному, сглажено.
Пишет art/fx/circle_<N>.png. Запуск: python tools/gen_fx_textures.py (нужен Pillow)."""
import math, os
from PIL import Image, ImageDraw

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "art", "fx")
os.makedirs(OUT, exist_ok=True)
SS = 4          # рисуем крупно и уменьшаем — сглаживание
N = 512


def make(rings):
    n = N * SS
    img = Image.new("RGBA", (n, n), (255, 255, 255, 0))
    d = ImageDraw.Draw(img)
    c = n / 2
    w = lambda k: int(k * SS)
    r0 = n / 2 - 8 * SS
    step = (r0 * 0.55) / max(1, rings)
    radii = [r0 - k * step for k in range(rings)]
    for k, r in enumerate(radii):
        d.ellipse([c - r, c - r, c + r, c + r], outline=(255, 255, 255, 255), width=w(3 if k == 0 else 2))
        rr = r - step * 0.5 if k + 1 < len(radii) else r - 14 * SS
        cnt = 12 + 6 * k
        for i in range(cnt):
            a = 2 * math.pi * i / cnt
            dx, dy = math.cos(a), math.sin(a)
            if i % 3 == 0:
                d.line([c + dx * (rr - 7 * SS), c + dy * (rr - 7 * SS), c + dx * (rr + 7 * SS), c + dy * (rr + 7 * SS)], fill=(255, 255, 255, 255), width=w(2))
            else:
                q = 2.5 * SS
                d.ellipse([c + dx * rr - q, c + dy * rr - q, c + dx * rr + q, c + dy * rr + q], fill=(255, 255, 255, 255))
    inner = radii[-1] - (step * 0.6 if rings > 1 else 16 * SS)
    pts = 6 if rings >= 3 else 5
    star = [(c + math.cos(-math.pi / 2 + 2 * math.pi * i / pts) * inner, c + math.sin(-math.pi / 2 + 2 * math.pi * i / pts) * inner) for i in range(pts)]
    if pts == 6:
        for tri in ([0, 2, 4], [1, 3, 5]):
            d.line([star[tri[0]], star[tri[1]], star[tri[2]], star[tri[0]]], fill=(255, 255, 255, 255), width=w(2))
    else:
        order = [0, 2, 4, 1, 3, 0]
        d.line([star[i] for i in order], fill=(255, 255, 255, 255), width=w(2))
    for r in (inner, inner * 0.28):
        d.ellipse([c - r, c - r, c + r, c + r], outline=(255, 255, 255, 255), width=w(2))
    img = img.resize((N, N), Image.LANCZOS)
    img.save(os.path.join(OUT, "circle_%d.png" % rings))


for k in range(1, 6):
    make(k)
    print("circle", k)
