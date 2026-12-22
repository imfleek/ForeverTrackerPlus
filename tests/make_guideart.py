# Run from the repo root: python -I tests/make_guideart.py (dev-only; tests/ is not shipped).
# The RestedXP guide in the tracker (Objectives/tracker/Header.lua, Rows.lua):
#   GuideCard.tga   64x64 nine-slice card (corners 16 texels, as TrailCard): dark brown, rounded, a gold edge
#   GuideSigns.tga  256x128, 8 cells of 64: prev, next, down, minus / plus, box (gold), tick, done (gold disc, dark check)
# White signs are tinted in the game. 4x4 supersampling, 32-bit TGA.
import math, struct
SS = 4
def save(name, w, h, fn):
    out = bytearray(struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, w, h, 32, 8 | 0x20))
    for y in range(h):
        for x in range(w):
            r = g = b = a = 0.0
            for sy in range(SS):
                for sx in range(SS):
                    c = fn(x + (sx + .5) / SS, y + (sy + .5) / SS)
                    if c: r += c[0] * c[3]; g += c[1] * c[3]; b += c[2] * c[3]; a += c[3]
            if a: r, g, b = r / a, g / a, b / a
            else: r = g = b = 1.0
            out += bytes(int(round(v * 255)) for v in (b, g, r, a / SS ** 2))
    open("Textures/%s.tga" % name, "wb").write(out)

EDGE, TOP, LOW = (0.541, 0.416, 0.184), (0.141, 0.118, 0.082), (0.082, 0.071, 0.055)
def rounded(x, y, w, h, rad):  # how far inside a rounded box (below 0: outside)
    dx, dy = min(x, w - x), min(y, h - y)
    return rad - math.hypot(rad - dx, rad - dy) if dx < rad and dy < rad else min(dx, dy)
def card(x, y):
    d = rounded(x, y, 64, 64, 9.0)
    if d < 0: return None
    if d < 1.0: return EDGE + (1,)
    t = y / 64
    return tuple(a + (b - a) * t for a, b in zip(TOP, LOW)) + (0.97,)
save("GuideCard", 64, 64, card)

def seg(px, py, ax, ay, bx, by):
    vx, vy = bx - ax, by - ay
    t = max(0, min(1, ((px - ax) * vx + (py - ay) * vy) / (vx * vx + vy * vy)))
    return math.hypot(px - ax - t * vx, py - ay - t * vy)
def line(points, w, c=(1, 1, 1)):
    return lambda u, v: c + (1,) if min(seg(u, v, *a, *b) for a, b in zip(points, points[1:])) <= w / 2 else None
def box(u, v):
    d = rounded(u - 1.5, v - 1.5, 13, 13, 3.2) if 1.5 <= u <= 14.5 and 1.5 <= v <= 14.5 else -1
    if d < 0: return None
    return (0.788, 0.635, 0.29, 1) if d < 1.7 else (0.102, 0.082, 0.067, 1)
CHECK = [(3, 8.5), (6.3, 12), (13, 4.5)]
dark = line([(4.6, 8.4), (7, 11), (11.6, 5.6)], 1.7, (0.102, 0.071, 0.035))
def done(u, v):
    r = math.hypot(u - 8, v - 8)
    if r > 7.8: return None
    if r > 7: return (0.941, 0.753, 0.376, 1)
    t = v / 16
    return dark(u, v) or tuple(a + (b - a) * t for a, b in zip((0.788, 0.635, 0.29), EDGE)) + (1,)
SIGNS = [line([(10, 3), (5, 8), (10, 13)], 2), line([(6, 3), (11, 8), (6, 13)], 2), line([(3, 6), (8, 11), (13, 6)], 2),
    line([(4, 8), (12, 8)], 2), lambda u, v: line([(4, 8), (12, 8)], 2)(u, v) or line([(8, 4), (8, 12)], 2)(u, v),
    box, line(CHECK, 2.6), done]
save("GuideSigns", 256, 128, lambda x, y: SIGNS[int(y // 64) * 4 + int(x // 64)](x % 64 / 4, y % 64 / 4))
