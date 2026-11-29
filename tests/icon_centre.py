# Dev-only (tests/ is not shipped). 3.2.2 (user: "What about other icons? Are they also centered properly"): reads game
# icons (BLP) from the local CASC storage and prints how far the visible shape's middle is from the picture's middle.
#   python -I tests/icon_centre.py Interface/GossipFrame/ActiveQuestIcon.blp [...]
import os, struct, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import casc_read


def _c565(v):
    return ((v >> 11) & 31) * 255 // 31, ((v >> 5) & 63) * 255 // 63, (v & 31) * 255 // 31


def _dxt_alpha(data, w, h, kind):
    """alpha of mip 0 for DXT1 (kind 0), DXT3 (1), DXT5 (7)"""
    out = [0] * (w * h)
    bs = 8 if kind == 0 else 16
    bw, bh = max(1, (w + 3) // 4), max(1, (h + 3) // 4)
    for by in range(bh):
        for bx in range(bw):
            b = data[(by * bw + bx) * bs:(by * bw + bx + 1) * bs]
            alpha = [255] * 16
            col = b if kind == 0 else b[8:]
            c0, c1 = struct.unpack_from("<HH", col, 0)
            bits = struct.unpack_from("<I", col, 4)[0]
            if kind == 0:
                for i in range(16):
                    code = (bits >> (2 * i)) & 3
                    if c0 <= c1 and code == 3: alpha[i] = 0
            elif kind == 1:
                a64 = int.from_bytes(b[:8], "little")
                for i in range(16): alpha[i] = ((a64 >> (4 * i)) & 15) * 17
            else:
                a0, a1 = b[0], b[1]
                pal = [a0, a1]
                if a0 > a1: pal += [((6 - i) * a0 + (i + 1) * a1) // 7 for i in range(6)]
                else: pal += [((4 - i) * a0 + (i + 1) * a1) // 5 for i in range(4)] + [0, 255]
                idx = int.from_bytes(b[2:8], "little")
                for i in range(16): alpha[i] = pal[(idx >> (3 * i)) & 7]
            for i in range(16):
                x, y = bx * 4 + i % 4, by * 4 + i // 4
                if x < w and y < h: out[y * w + x] = alpha[i]
    return out


def blp_alpha(raw):
    assert raw[:4] == b"BLP2", raw[:4]
    enc, adepth, atype, mips = raw[8], raw[9], raw[10], raw[11]
    w, h = struct.unpack_from("<II", raw, 12)
    off = struct.unpack_from("<I", raw, 20)[0]
    size = struct.unpack_from("<I", raw, 84)[0]
    data = raw[off:off + size]
    if enc == 1:  # palette
        n = w * h
        if adepth == 0: return w, h, [255] * n
        a = data[n:]
        if adepth == 8: return w, h, list(a[:n])
        if adepth == 1: return w, h, [255 if (a[i // 8] >> (i % 8)) & 1 else 0 for i in range(n)]
        if adepth == 4: return w, h, [((a[i // 2] >> (4 * (i % 2))) & 15) * 17 for i in range(n)]
    if enc == 2:
        return w, h, _dxt_alpha(data, w, h, 0 if adepth <= 1 else (1 if atype == 1 else 7))
    if enc == 3:  # raw BGRA
        return w, h, [data[i * 4 + 3] for i in range(w * h)]
    raise ValueError("encoding %d" % enc)


def centre(w, h, alpha, cut=40):
    xs = [i % w for i, a in enumerate(alpha) if a > cut]
    ys = [i // w for i, a in enumerate(alpha) if a > cut]
    if not xs: return None
    return ((min(xs) + max(xs)) / 2 - (w - 1) / 2) / w, ((min(ys) + max(ys)) / 2 - (h - 1) / 2) / h


if __name__ == "__main__":
    c = casc_read.Casc("wowf")
    for path in sys.argv[1:]:
        fdid = c.fdid_for(path)
        if not fdid:
            print(path, "not found"); continue
        w, h, a = blp_alpha(c.read_fdid(fdid))
        r = centre(w, h, a)
        print("%-55s %dx%d  off: x %+.1f%%  y %+.1f%% of its size" % (path, w, h, r[0] * 100, r[1] * 100) if r else path + " empty")
