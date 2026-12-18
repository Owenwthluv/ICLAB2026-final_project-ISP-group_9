#!/usr/bin/env python3
"""Pattern generator + bit-exact golden model for the demosaic stage.

Group 9 ISP, EE4292 IC Lab Fall 2026.

Writes (in --out directory):
  in_bayer.hex     12-bit RGGB Bayer, one pixel per line, raster order
  golden_dm.hex    36-bit {R,G,B} (12 bit each) = MHC demosaic output
  golden_isp.hex   24-bit {R,G,B} (8 bit each) = full ISP with current stubs
                   (BLC/bilateral/AWB/CCM pass-through, gamma = >>4)

When the real stages are written, replace golden_isp with the full Python
pipeline from the verification plan. The MHC function below must stay
bit-exact with hdl/demosaic.v.

Usage: python3 gen_pattern.py --w 64 --h 64 [--img some.png] [--seed 1]
"""
import argparse
import os
import random


def mirror(i, n):
    """Mirror padding without edge repeat: -1->1, -2->2, n->n-2, n+1->n-3."""
    if i < 0:
        return -i
    if i >= n:
        return 2 * (n - 1) - i
    return i


def clip12(x):
    return 0 if x < 0 else (4095 if x > 4095 else x)


def mhc_demosaic(bay, w, h):
    """Malvar-He-Cutler demosaic, same integer math as demosaic.v."""
    out = []
    for r in range(h):
        for c in range(w):
            def p(dr, dc):
                return bay[mirror(r + dr, h)][mirror(c + dc, w)]
            C = p(0, 0)
            ns1 = p(-1, 0) + p(1, 0)
            we1 = p(0, -1) + p(0, 1)
            ns2 = p(-2, 0) + p(2, 0)
            we2 = p(0, -2) + p(0, 2)
            dg = p(-1, -1) + p(-1, 1) + p(1, -1) + p(1, 1)
            k_g = 4 * C + 2 * (ns1 + we1) - (ns2 + we2)
            k_row = 10 * C + 8 * we1 - 2 * we2 - 2 * dg + ns2
            k_col = 10 * C + 8 * ns1 - 2 * ns2 - 2 * dg + we2
            k_diag = 12 * C + 4 * dg - 3 * (ns2 + we2)
            v_g = clip12((k_g + 4) >> 3)
            v_row = clip12((k_row + 8) >> 4)
            v_col = clip12((k_col + 8) >> 4)
            v_diag = clip12((k_diag + 8) >> 4)
            site = ((r & 1) << 1) | (c & 1)
            if site == 0:      # R
                rgb = (C, v_g, v_diag)
            elif site == 1:    # Gr
                rgb = (v_row, C, v_col)
            elif site == 2:    # Gb
                rgb = (v_col, C, v_row)
            else:              # B
                rgb = (v_diag, v_g, C)
            out.append(rgb)
    return out


def make_rgb(w, h, img_path, rnd):
    """12-bit linear RGB scene: an image file if given, else a synthetic one."""
    if img_path:
        from PIL import Image  # only needed with --img
        im = Image.open(img_path).convert("RGB").resize((w, h))
        px = im.load()
        return [[tuple((v / 255.0) ** 2.2 * 4095 for v in px[x, y])
                 for x in range(w)] for y in range(h)]
    rgb = []
    for y in range(h):
        row = []
        for x in range(w):
            r = 4095 * x / max(w - 1, 1)
            g = 4095 * y / max(h - 1, 1)
            b = 4095 if ((x // 8) + (y // 8)) % 2 else 300   # edges
            row.append((r, g, b))
        rgb.append(row)
    return rgb


def to_bayer(rgb, w, h, rnd, noise):
    bay = []
    for y in range(h):
        row = []
        for x in range(w):
            ch = [0, 1, 1, 2][((y & 1) << 1) | (x & 1)]   # RGGB
            v = rgb[y][x][ch] + rnd.gauss(0, noise)
            row.append(int(clip12(round(v))))
        bay.append(row)
    return bay


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--w", type=int, default=64)
    ap.add_argument("--h", type=int, default=64)
    ap.add_argument("--img", default=None, help="optional image file (needs Pillow)")
    ap.add_argument("--noise", type=float, default=40.0)
    ap.add_argument("--seed", type=int, default=1)
    ap.add_argument("--out", default=".")
    a = ap.parse_args()

    rnd = random.Random(a.seed)
    rgb = make_rgb(a.w, a.h, a.img, rnd)
    bay = to_bayer(rgb, a.w, a.h, rnd, a.noise)
    dm = mhc_demosaic(bay, a.w, a.h)

    os.makedirs(a.out, exist_ok=True)
    with open(os.path.join(a.out, "in_bayer.hex"), "w") as f:
        for row in bay:
            for v in row:
                f.write(f"{v:03x}\n")
    with open(os.path.join(a.out, "golden_dm.hex"), "w") as f:
        for r, g, b in dm:
            f.write(f"{(r << 24) | (g << 12) | b:09x}\n")
    with open(os.path.join(a.out, "golden_isp.hex"), "w") as f:
        for r, g, b in dm:
            f.write(f"{((r >> 4) << 16) | ((g >> 4) << 8) | (b >> 4):06x}\n")
    print(f"wrote {a.w}x{a.h} pattern to {a.out}")


if __name__ == "__main__":
    main()
