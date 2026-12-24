# Run from the repo root: python tests/make_trail.py (dev-only; tests/ is not shipped).
# The "Boss trail" look of the dungeon card and the Gold per Hour card (Dungeon.lua, DungeonBosses.lua, GoldFarm.lua):
#   TrailCard.tga   64x64 nine-slice card (corners 16 texels: Dungeon.lua CARD_CORNER): near black, rounded, a faint edge
#   TrailCover.tga  the card's colour with a round hole: over a square portrait it makes it round
#   TrailRing.tga   a white ring on the hole's edge (tinted)    TrailGlow.tga  a white glow outside the ring (tinted)
#   TrailCheck.tga  an orange disc with a dark check (a killed boss)
#   TrailBook / TrailReset / TrailPause / TrailPlay / TrailGoal / TrailPlayers.tga  white line icons (tinted)
# 4x4 supersampling, 32-bit TGA.
import math, struct
SS = 4
INSIDE = (0.055, 0.059, 0.071)  # (Dungeon.lua has no copy of it: the cover and the card both come from here)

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
            else: r = g = b = 1.0 if name not in ("TrailCard", "TrailCover", "TrailCheck", "TrailLock") else 0.05
            out += bytes(int(round(v * 255)) for v in (b, g, r, a / SS ** 2))
    open("Textures/%s.tga" % name, "wb").write(out)

def card(x, y, n=64, rad=9.0):
    dx, dy = min(x, n - x), min(y, n - y)
    d = rad - math.hypot(rad - dx, rad - dy) if dx < rad and dy < rad else min(dx, dy)
    if d < 0: return None
    if d < 1.0: return (0.24, 0.25, 0.27, 0.96)
    return INSIDE + (0.96,)
save("TrailCard", 64, 64, card)

N, HOLE = 128, 0.465
def rad(x, y): return math.hypot(x - N / 2, y - N / 2) / N
save("TrailCover", N, N, lambda x, y: INSIDE + (1.0,) if rad(x, y) > HOLE else None)
save("TrailRing", N, N, lambda x, y: (1, 1, 1, 1) if 0.437 < rad(x, y) < 0.497 else None)
# shown 1.5 times the portrait's size: the ring's outer edge is at 0.5 / 1.5 here
def glow(x, y):
    r, e = rad(x, y), 0.497 / 1.5
    if r < e - 0.01 or r > 0.5: return None
    return (1, 1, 1, 0.75 * (1 - min(max((r - e) / (0.5 - e), 0), 1)) ** 2)
save("TrailGlow", N, N, glow)

def seg(px, py, ax, ay, bx, by):
    vx, vy = bx - ax, by - ay
    L = vx * vx + vy * vy
    t = max(0, min(1, ((px - ax) * vx + (py - ay) * vy) / L)) if L else 0
    return math.hypot(px - ax - t * vx, py - ay - t * vy)
def strokes(lines, w):  # lines in a 24x24 grid
    segs = [(a, b) for l in lines for a, b in zip(l, l[1:])]
    def fn(x, y):
        u, v = x * 24 / 64, y * 24 / 64
        return (1, 1, 1, 1) if any(seg(u, v, *a, *b) <= w / 2 for a, b in segs) else None
    return fn
def arc(cx, cy, r, a0, a1, n=28):
    return [(cx + r * math.cos(math.radians(a0 + (a1 - a0) * i / n)), cy + r * math.sin(math.radians(a0 + (a1 - a0) * i / n))) for i in range(n + 1)]

def check(x, y):
    u, v = x * 24 / 64, y * 24 / 64
    r = math.hypot(u - 12, v - 12)
    if r > 12: return None
    if r > 10.6: return INSIDE + (1,)
    if min(seg(u, v, 6.8, 12.4, 10.4, 16), seg(u, v, 10.4, 16, 17.2, 8.6)) < 1.5: return (0.14, 0.07, 0.01, 1)
    return (1.0, 0.616, 0.27, 1)
save("TrailCheck", 64, 64, check)

W = 2.3
save("TrailBook", 64, 64, strokes([[(12, 6.5), (9.5, 5), (2.5, 4.5), (2.5, 18), (9.5, 18.5), (12, 20)],
    [(12, 6.5), (14.5, 5), (21.5, 4.5), (21.5, 18), (14.5, 18.5), (12, 20)], [(12, 6.5), (12, 20)]], W))
save("TrailReset", 64, 64, strokes([arc(12, 12.5, 8, 35, 330), [(20.2, 3), (19.6, 9), (13.8, 8.4)]], W))
save("TrailPause", 64, 64, strokes([[(8, 5), (8, 19)], [(16, 5), (16, 19)]], 3.2))
def play(x, y):
    u, v = x * 24 / 64, y * 24 / 64
    return (1, 1, 1, 1) if 7 <= u <= 20 and abs(v - 12) <= (20 - u) * 8 / 13 else None
save("TrailPlay", 64, 64, play)
save("TrailGoal", 64, 64, strokes([[(5, 21.5), (5, 3.5), (19, 3.5), (15.5, 8.2), (19, 13), (5, 13)]], W))
def players(x, y):
    u, v = x * 24 / 64, y * 24 / 64
    if math.hypot(u - 12, v - 7.2) <= 4.6: return (1, 1, 1, 1)
    if v <= 21.5 and v >= 13.2 and ((u - 12) / 8.6) ** 2 + ((v - 21.5) / 8.3) ** 2 <= 1: return (1, 1, 1, 1)
save("TrailPlayers", 64, 64, players)
# a boss that is dead in your raid lock: a light disc with a dark padlock
def lock(x, y):
    u, v = x * 24 / 64, y * 24 / 64
    r = math.hypot(u - 12, v - 12)
    if r > 12: return None
    if r > 10.6: return INSIDE + (1,)
    if 7.4 <= u <= 16.6 and 11 <= v <= 17.6: return (0.10, 0.10, 0.12, 1)
    if v <= 11 and 2.3 <= math.hypot(u - 12, v - 10) <= 4.0: return (0.10, 0.10, 0.12, 1)
    if 10.4 <= v <= 11 and 2.3 <= abs(u - 12) <= 4.0: return (0.10, 0.10, 0.12, 1)
    return (0.82, 0.83, 0.86, 1)
save("TrailLock", 64, 64, lock)
print("wrote Textures/Trail*.tga")
