# Run from the repo root: python tests/make_tracker.py (dev-only; tests/ is not shipped).
# The quest tracker's own parts of the "Trail" look (Tracker/Own/Frame.lua):
#   TrailEdge.tga     64x64 nine-slice: only the edge line of TrailCard.tga, white (tinted gold or orange on the quest card)
# 4x4 supersampling, 32-bit TGA.
import math, struct
SS = 4
def save(name, n, fn, bg):
    out = bytearray(struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, n, n, 32, 8 | 0x20))
    for y in range(n):
        for x in range(n):
            r = g = b = a = 0.0
            for sy in range(SS):
                for sx in range(SS):
                    c = fn(x + (sx + .5) / SS, y + (sy + .5) / SS)
                    if c: r += c[0] * c[3]; g += c[1] * c[3]; b += c[2] * c[3]; a += c[3]
            if a: r, g, b = r / a, g / a, b / a
            else: r, g, b = bg
            out += bytes(int(round(v * 255)) for v in (b, g, r, a / SS ** 2))
    open("Textures/%s.tga" % name, "wb").write(out)

def edge(x, y, n=64, rad=9.0):
    dx, dy = min(x, n - x), min(y, n - y)
    d = rad - math.hypot(rad - dx, rad - dy) if dx < rad and dy < rad else min(dx, dy)
    return (1, 1, 1, 1) if 0 <= d < 1.15 else None
save("TrailEdge", 64, edge, (1, 1, 1))
