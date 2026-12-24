# Run from the repo root: python -I tests/make_worldhelpers.py (dev-only; tests/ is not shipped).
# The waypoint arrow of the Trail look (Objectives/arrow/Pin.lua), our own drawing:
#   Textures/ArrowTip.tga   (128x128): the gold point that sits outside the round pin and turns round it (light left, dark right)
#   Textures/ArrowShape.tga (128x128): the pin's ring and point in white (tinted: the light under the mouse, the red "click again")
# The pin's disc is DISC / HALF of the picture wide: Pin.lua TIP_SIZE is HALF / DISC. 4x4 supersampling, 32-bit TGA.
import math, struct
N, SS = 128, 4
HALF, DISC = 140.0, 89.5
TIP, BASE, WIDE = 133.0, 78.0, 36.0  # from the middle: the point, its two back corners, half their distance
LIGHT, DARK, EDGE = (1.0, 0.89, 0.604), (0.725, 0.51, 0.169), (0.10, 0.07, 0.035)

def save(name, fn):
    out = bytearray(struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, N, N, 32, 8 | 0x20))
    for y in range(N):
        for x in range(N):
            r = g = b = a = 0.0
            for sy in range(SS):
                for sx in range(SS):
                    k = 2 * HALF / N
                    c = fn((x + (sx + .5) / SS) * k - HALF, HALF - (y + (sy + .5) / SS) * k)
                    if c: r += c[0]; g += c[1]; b += c[2]; a += 1
            if a: r, g, b = r / a, g / a, b / a
            else: r = g = b = 1.0 if name == "ArrowShape" else 0.1
            out += bytes(int(round(v * 255)) for v in (b, g, r, a / SS ** 2))
    open("Textures/%s.tga" % name, "wb").write(out)

# how far inside the point (x right, y up), less than 0 outside
def inside(x, y):
    slope = math.hypot(TIP - BASE, WIDE)
    return ((TIP - y) * WIDE - abs(x) * (TIP - BASE)) / slope

def tip(x, y):
    d = inside(x, y)
    if d < 0 or math.hypot(x, y) < DISC - 4 or y < 0: return None
    if d < 3.2 or abs(x) < 0.8: return EDGE
    return LIGHT if x < 0 else DARK
save("ArrowTip", tip)
def shape(x, y):
    r = math.hypot(x, y)
    if DISC * 0.874 < r < DISC or (y > 0 and r >= DISC and inside(x, y) >= 0): return (1, 1, 1)
save("ArrowShape", shape)
print("wrote Textures/ArrowTip.tga, Textures/ArrowShape.tga")
