# Run from the repo root: python -I tests/make_icons.py [name ...] (dev-only; tests/ is not shipped).
# Textures/Icons/*.tga (64x64, 32-bit): our own small pictures on a see-through background, in place of the game's
# Interface\Icons pictures (user: "None of the icons we use across our addon should have a ugly black background.").
# Each is a list of shapes, drawn back to front, with a colour from top to bottom and the thin dark outline of
# Book.tga and LootBag.tga. The drawing stays 6 px from the edge: places that crop 8% still show all of it.
import math, os, struct, sys

N, SS, OUT = 64, 4, 2.0
EDGE = (0.13, 0.08, 0.05)


def ci(x, y, r): return lambda px, py: math.hypot(px - x, py - y) - r
def el(x, y, rx, ry): return lambda px, py: (math.hypot((px - x) / rx, (py - y) / ry) - 1) * min(rx, ry)
def seg(x0, y0, x1, y1, r):
    vx, vy = x1 - x0, y1 - y0
    l = vx * vx + vy * vy or 1
    def f(px, py):
        k = max(0, min(1, ((px - x0) * vx + (py - y0) * vy) / l))
        return math.hypot(px - x0 - vx * k, py - y0 - vy * k) - r
    return f
def poly(pts, r=1.0):
    n = len(pts)
    def f(px, py):
        d, inside = 1e9, False
        for i in range(n):
            (ax, ay), (bx, by) = pts[i], pts[i - 1]
            ex, ey, wx, wy = bx - ax, by - ay, px - ax, py - ay
            k = max(0, min(1, (wx * ex + wy * ey) / (ex * ex + ey * ey or 1)))
            d = min(d, math.hypot(wx - ex * k, wy - ey * k))
            if (ay > py) != (by > py) and px < (bx - ax) * (py - ay) / (by - ay) + ax: inside = not inside
        return (-d if inside else d) - r
    return f
def box(x0, y0, x1, y1, r=2): return poly([(x0 + r, y0 + r), (x1 - r, y0 + r), (x1 - r, y1 - r), (x0 + r, y1 - r)], r)
def ring(x, y, r, w): return lambda px, py: abs(math.hypot(px - x, py - y) - r) - w / 2
def un(*fs): return lambda x, y: min(f(x, y) for f in fs)
def cut(a, b): return lambda x, y: max(a(x, y), -b(x, y))
def both(a, b): return lambda x, y: max(a(x, y), b(x, y))
def arc(cx, cy, r, a0, a1, w):   # degrees, 0 = right, down is +
    p = [(cx + r * math.cos(math.radians(a0 + (a1 - a0) * i / 14)), cy + r * math.sin(math.radians(a0 + (a1 - a0) * i / 14))) for i in range(15)]
    return un(*[seg(*p[i], *p[i + 1], w / 2) for i in range(14)])
def star(cx, cy, R, r, n=5, a=-90): return poly([(cx + (R if i % 2 == 0 else r) * math.cos(math.radians(a + i * 180 / n)),
    cy + (R if i % 2 == 0 else r) * math.sin(math.radians(a + i * 180 / n))) for i in range(2 * n)], 1)

def c(h): return tuple(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))
GOLD, SILVER, COPPER = (c("ffe27a"), c("cc8f22")), (c("f2f5fa"), c("8c96a6")), (c("f0a877"), c("a3552a"))
STEEL, WOOD, PAPER = (c("e6ecf4"), c("7f8b9c")), (c("b97a42"), c("6f4020")), (c("fbeecb"), c("d9b87c"))
RED, BLUE, GREEN, PURPLE = (c("e8604a"), c("9c2418")), (c("6fb2f2"), c("2459a8")), (c("8fd46a"), c("3b8530")), (c("d79bff"), c("7a35c4"))
LEATHER, DARK, WHITE = (c("b2703a"), c("6b3617")), (c("4a3020"), c("2c1b10")), (c("ffffff"), c("ffffff"))
INK = (c("8a6136"), c("8a6136"))

# (shape, colours, outline?)  no outline: a detail inside a shape
def S(f, col, line=True): return (f, col, line)
def D(f, col): return (f, col, False)
def coin(x, y, r, col): return [S(ci(x, y, r), col), D(ring(x, y, r * 0.68, 1.6), (col[1], col[1])), D(el(x - r * 0.28, y - r * 0.3, r * 0.2, r * 0.14), WHITE)]
def banner(col): return [S(seg(17, 10, 17, 55, 2), WOOD), S(poly([(19, 12), (51, 12), (51, 46), (35, 38), (19, 46)]), col),
    S(ci(17, 9, 3), GOLD), D(star(35, 25, 8, 3.6), GOLD)]
def sword(fl):
    m = (lambda x: 64 - x) if fl else (lambda x: x)
    return [S(poly([(m(10), 9), (m(17), 11), (m(45), 39), (m(40), 44), (m(12), 16)], .8), STEEL), D(seg(m(14), 13, m(40), 39, .7), (STEEL[1], STEEL[1])),
        S(seg(m(36), 47, m(48), 35, 2.2), GOLD), S(seg(m(45), 44, m(51), 50, 2.2), LEATHER), S(ci(m(53), 52, 3.2), GOLD)]
def hourglass():
    glass = poly([(18, 14), (46, 14), (45, 22), (34, 32), (45, 42), (46, 50), (18, 50), (19, 42), (30, 32), (19, 22)], 1)
    return [S(glass, (c("dff0fb"), c("a9c8dd"))), D(poly([(23, 22), (41, 22), (32, 30)], 1), GOLD), D(seg(32, 30, 32, 44, .9), GOLD), D(poly([(21, 48), (43, 48), (32, 39)], 1), GOLD),
        S(box(13, 8, 51, 15, 3), WOOD), S(box(13, 49, 51, 56, 3), WOOD)]

ICONS = {
    "CoinGold": coin(32, 32, 24, GOLD), "CoinSilver": coin(32, 32, 24, SILVER), "CoinCopper": coin(32, 32, 24, COPPER),
    "Coins": coin(23, 40, 15, GOLD) + coin(43, 42, 13, SILVER) + coin(35, 21, 13.5, GOLD),
    "BannerRed": banner(RED), "BannerBlue": banner(BLUE),
    "Swords": sword(False) + sword(True),
    "Crate": [S(box(9, 11, 55, 55, 3), WOOD), D(box(16, 18, 48, 48, 1), (c("8a5529"), c("5a3217"))), S(seg(18, 46, 46, 20, 2.6), WOOD, True),
        D(ci(13, 15, 1.4), DARK), D(ci(51, 15, 1.4), DARK), D(ci(13, 51, 1.4), DARK), D(ci(51, 51, 1.4), DARK)],
    "Chest": [S(box(8, 12, 56, 34, 9), WOOD), S(box(8, 28, 56, 54, 3), WOOD), S(box(13, 12, 20, 54, 2), GOLD), S(box(44, 12, 51, 54, 2), GOLD),
        S(box(26, 25, 38, 39, 3), GOLD), D(un(ci(32, 31, 2), seg(32, 31, 32, 35, 1)), DARK)],
    "Armor": [S(poly([(22, 10), (27, 15), (37, 15), (42, 10), (55, 17), (51, 31), (45, 29), (45, 54), (19, 54), (19, 29), (13, 31), (9, 17)], 1.5), STEEL),
        D(seg(32, 18, 32, 52, .9), (STEEL[1], STEEL[1])), D(arc(25, 25, 8, 20, 120, 1.6), (STEEL[1], STEEL[1])), D(arc(39, 25, 8, 60, 160, 1.6), (STEEL[1], STEEL[1])),
        S(box(18, 42, 46, 48, 1.5), LEATHER), S(box(28, 40, 36, 50, 1.5), GOLD)],
    "Shard": [S(poly([(33, 7), (44, 24), (38, 56), (26, 56), (21, 26)], 1), PURPLE), D(poly([(33, 9), (33, 54), (27, 54), (23, 27)], 0), (c("f1d8ff"), c("a85fe6"))),
        S(poly([(50, 28), (56, 38), (50, 56), (43, 54), (43, 38)], 1), PURPLE), S(poly([(14, 34), (20, 42), (21, 56), (13, 55), (8, 43)], 1), PURPLE)],
    "Letter": [S(box(7, 15, 57, 50, 3), PAPER), D(un(seg(10, 47, 27, 33, .8), seg(54, 47, 37, 33, .8)), INK), S(poly([(10, 17), (54, 17), (32, 37)], 1.5), PAPER), S(ci(32, 35, 6), RED)],
    "Bag": [S(arc(32, 19, 10, 180, 360, 4), LEATHER), S(box(10, 20, 54, 55, 11), LEATHER), S(poly([(13, 20), (51, 20), (49, 35), (32, 41), (15, 35)], 3), (c("cf8a4c"), c("8a4c22"))), S(box(27, 34, 37, 45, 2.5), GOLD)],
    "Fish": [S(poly([(44, 32), (57, 19), (54, 32), (57, 45)], 1), BLUE), S(poly([(22, 20), (34, 11), (40, 22)], 1), BLUE), S(el(27, 32, 20, 13), (c("9fd6f5"), c("3f7fb5"))),
        D(arc(19, 32, 9, -55, 55, 1.6), (BLUE[1], BLUE[1])), D(arc(27, 32, 9, -50, 50, 1.6), (BLUE[1], BLUE[1])), D(ci(15, 29, 2.6), WHITE), D(ci(14.6, 29, 1.5), DARK)],
    "Flower": [S(seg(32, 34, 32, 56, 2), GREEN), S(poly([(32, 53), (45, 41), (52, 43), (46, 51)], 2), GREEN), S(poly([(32, 55), (20, 44), (13, 46), (19, 53)], 2), GREEN)]
        + [S(ci(32 + 11 * math.cos(math.radians(a)), 23 + 11 * math.sin(math.radians(a)), 6.2), PURPLE) for a in range(-90, 270, 72)] + [S(ci(32, 23, 5.4), GOLD)],
    "Palette": [S(cut(el(31, 33, 24, 21), ci(39, 43, 5)), WOOD), S(ci(18, 33, 4.2), RED), S(ci(25, 21, 4.2), GOLD), S(ci(38, 19, 4.2), GREEN), S(ci(48, 28, 4.2), BLUE)],
    "Gift": [S(box(12, 28, 52, 56, 2), RED), S(box(8, 20, 56, 31, 2), RED), S(box(28, 20, 36, 56, 1), GOLD), S(un(ring(24, 14, 5, 4), ring(40, 14, 5, 4)), GOLD), S(ci(32, 18, 4), GOLD)],
    "Gate": [S(poly([(8, 9), (16, 9), (16, 14), (22, 14), (22, 9), (30, 9), (34, 9), (42, 9), (42, 14), (48, 14), (48, 9), (56, 9), (56, 56), (8, 56)], 1), (c("aab0ba"), c("636a76"))),
        D(un(seg(10, 22, 54, 22, .7), seg(10, 34, 17, 34, .7), seg(47, 34, 54, 34, .7), seg(10, 45, 17, 45, .7), seg(47, 45, 54, 45, .7)), (c("4d535e"), c("4d535e"))),
        S(un(ci(32, 38, 12), box(20, 38, 44, 56, 0)), (c("5b2f91"), c("2a1350"))), D(un(seg(27, 28, 27, 55, 1), seg(32, 27, 32, 55, 1), seg(37, 28, 37, 55, 1), seg(21, 42, 43, 42, 1)), (STEEL[1], STEEL[1]))],
    "Key": [S(un(seg(29, 35, 52, 12, 3), seg(44, 20, 51, 27, 2.8), seg(51, 13, 57, 19, 2.8)), GOLD), S(ring(20, 44, 9.5, 6.5), GOLD)],
    "Map": [S(poly([(8, 15), (24, 10), (40, 15), (56, 10), (56, 49), (40, 54), (24, 49), (8, 54)], 1), PAPER), D(poly([(24, 10), (40, 15), (40, 54), (24, 49)], 0), (c("ecd3a0"), c("c49f62"))),
        D(un(ci(15, 43, 1.6), ci(21, 37, 1.6), ci(28, 38, 1.6), ci(34, 32, 1.6)), (RED[1], RED[1])), D(un(seg(41, 22, 49, 30, 1.8), seg(49, 22, 41, 30, 1.8)), (RED[0], RED[1]))],
    "Note": [S(poly([(13, 8), (42, 8), (52, 18), (52, 56), (13, 56)], 1.5), PAPER), S(poly([(42, 8), (52, 18), (42, 18)], 1), (c("d9b87c"), c("c49f62"))),
        D(un(*[seg(20, y, 45, y, 1.2) for y in (27, 34, 41)], seg(20, 48, 36, 48, 1.2)), INK)],
    "Scroll": [S(box(15, 12, 49, 52, 2), PAPER), D(un(*[seg(22, y, 42, y, 1.2) for y in (24, 31, 38)]), INK), S(box(9, 8, 55, 18, 5), PAPER), S(box(9, 46, 55, 56, 5), PAPER), D(un(ci(14, 13, 1.8), ci(50, 13, 1.8), ci(14, 51, 1.8), ci(50, 51, 1.8)), INK)],
    "Watch": [S(ring(32, 11, 4.5, 3), GOLD), S(box(28, 14, 36, 21, 1.5), GOLD), S(ci(32, 37, 20), GOLD), S(ci(32, 37, 14.5), (c("ffffff"), c("dfe3ea"))), D(un(seg(32, 37, 32, 27, 1.5), seg(32, 37, 39, 41, 1.5)), DARK), D(ci(32, 37, 2.2), RED)],
    "Question": [S(un(arc(32, 23, 11, 170, 400, 8), seg(40, 30.5, 32, 38, 4), seg(32, 38, 32, 41, 4)), GOLD), S(ci(32, 52, 4.8), GOLD)],
    "Magnifier": [S(seg(38, 38, 52, 52, 4), WOOD), S(ci(26, 26, 18), GOLD), S(ci(26, 26, 12), (c("d6f0ff"), c("7db7dc"))), D(arc(26, 26, 8, 185, 255, 2.4), WHITE)],
    "Ore": [S(poly([(10, 46), (15, 27), (28, 12), (44, 15), (55, 33), (53, 51), (34, 56), (16, 54)], 1.5), (c("a7a3a0"), c("5c5856"))),
        D(poly([(28, 13), (33, 29), (17, 30)], 0), (c("c9c5c1"), c("a19c98"))), S(poly([(34, 22), (42, 21), (45, 29), (38, 33), (33, 28)], 1), COPPER), S(poly([(21, 38), (29, 37), (30, 45), (22, 47)], 1), COPPER), S(poly([(41, 40), (48, 39), (47, 47), (40, 47)], 1), COPPER)],
    "Boot": [S(poly([(20, 9), (37, 9), (36, 33), (51, 41), (55, 49), (18, 49), (19, 33)], 2), LEATHER), S(box(15, 48, 57, 55, 2), DARK), S(box(16, 8, 41, 17, 3), (c("e7c79a"), c("b58a55"))), D(un(seg(29, 24, 35, 24, 1.1), seg(29, 30, 35, 30, 1.1), seg(33, 36, 39, 35, 1.1)), GOLD)],
    "Sparkle": [S(star(27, 35, 21, 6, 4), (c("c9f1ff"), c("3f9be0"))), S(star(48, 17, 10, 3.2, 4), GOLD), S(star(49, 49, 7, 2.6, 4), PURPLE)],
    "Portal": [S(el(32, 32, 19, 25), (c("8ad0ff"), c("3d2bb0"))), D(el(32, 33, 13.5, 19), (c("2b1c7a"), c("140b40"))), D(un(arc(32, 32, 11, 200, 380, 2.4), arc(31, 34, 7, 20, 220, 2.4), arc(32, 32, 3.5, 200, 380, 2)), (c("bfe9ff"), c("8f7bff")))],
    "Hourglass": hourglass(),
    "Heal": [S(ci(32, 32, 24), (c("fff3b8"), c("e0a63a"))), S(un(box(27, 15, 37, 49, 2), box(15, 27, 49, 37, 2)), (c("ffffff"), c("f3ead2")))],
    "Anvil": [S(poly([(8, 19), (21, 17), (55, 17), (55, 25), (43, 29), (39, 37), (40, 44), (50, 49), (50, 55), (16, 55), (16, 49), (26, 44), (27, 35), (20, 30)], 1), (c("a9b2c0"), c("4d5563"))), D(seg(23, 20, 52, 20, 1.2), WHITE)],
    "Gear": [S(cut(un(ci(32, 32, 17), *[seg(32, 32, 32 + 22 * math.cos(math.radians(a)), 32 + 22 * math.sin(math.radians(a)), 4.2) for a in range(0, 360, 45)]), ci(32, 32, 7)), STEEL), D(ring(32, 32, 12, 1.6), (STEEL[1], STEEL[1]))],
    "Wand": [S(seg(13, 53, 38, 28, 3.2), WOOD), S(star(43, 22, 15, 6.4), (c("a8f0ff"), c("3c8fe0"))), S(star(17, 18, 7, 2.5, 4), GOLD), S(star(51, 49, 6.5, 2.4, 4), GOLD)],
    "Warning": [S(poly([(32, 12), (54, 51), (10, 51)], 4), GOLD), D(un(seg(32, 25, 32, 38, 2.6), ci(32, 46, 2.9)), DARK)],
    "Star": [S(star(32, 34, 25, 11), GOLD)],
}


def draw(shapes):
    px, inv = [], 1 / SS
    # each shape's height, for its colour from top to bottom
    span = []
    for f, _, _ in shapes:
        ys = [y for y in range(0, N) if any(f(x + .5, y + .5) <= 0 for x in range(0, N, 1))]
        span.append((ys[0], ys[-1] + 1) if ys else (0, N))
    for y in range(N):
        for x in range(N):
            r = g = b = a = 0
            for sy in range(SS):
                for sx in range(SS):
                    X, Y = x + (sx + .5) * inv, y + (sy + .5) * inv
                    col = None
                    for i in range(len(shapes) - 1, -1, -1):
                        f, cs, line = shapes[i]
                        d = f(X, Y)
                        if d <= 0:
                            t0, t1 = span[i]
                            k = min(max((Y - t0) / max(t1 - t0, 1), 0), 1)
                            col = tuple(p + (q - p) * k for p, q in zip(*cs))
                            break
                        if line and d <= OUT:
                            col = EDGE
                            break
                    if col: r += col[0]; g += col[1]; b += col[2]; a += 1
            n = SS * SS
            px.append((r / a, g / a, b / a, a / n) if a else (0, 0, 0, 0))
    return px


if __name__ == "__main__":
    os.makedirs("Textures/Icons", exist_ok=True)
    for name in sys.argv[1:] or ICONS:
        px = draw(ICONS[name])
        with open(f"Textures/Icons/{name}.tga", "wb") as f:
            f.write(struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, N, N, 32, 0x28))
            f.write(b"".join(bytes(int(v * 255 + .5) for v in (p[2], p[1], p[0], p[3])) for p in px))
    # SoftMask: full in the middle, nothing at the edges (Tracker/Core.lua api.softIcon)
    k = lambda v: (lambda t: t * t * (3 - 2 * t))(min(max((min(v, N - v) / N - .03) / .19, 0), 1))
    with open("Textures/SoftMask.tga", "wb") as f:
        f.write(struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, N, N, 32, 0x28))
        f.write(b"".join(bytes((255, 255, 255, int(255 * k(x + .5) * k(y + .5) + .5))) for y in range(N) for x in range(N)))
    print("wrote", len(sys.argv[1:] or ICONS), "icons")
