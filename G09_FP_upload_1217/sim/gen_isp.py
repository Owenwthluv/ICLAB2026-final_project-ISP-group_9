#!/usr/bin/env python3
"""Full-ISP golden model, bit-exact with hdl/ISP_TOP_draft.v.

Group 9 ISP, EE4292 IC Lab Fall 2026.

Pipeline (same order and integer math as the RTL):
  BLC (black levels from cfg, --bl) -> DN (gen_dn.py) -> demosaic MHC -> AWB (gray
  world, gains from the previous feed) -> CCM (Q4.12 from cfg, --ccm) -> gamma (64-seg PWL from
  hdl/GAMMA_LUT.v)

The same image is run --frames times without reset, like tb_ISP.v, so frame 0
uses AWB gain 1.0 and frame k uses the gains measured on frame k-1.

Input (pick one):
  --in  in_bayer.hex      12-bit RGGB raster (e.g. from gen_raw.py)
  --raw photo.dng         runs gen_raw.py first (needs rawpy)
  (none)                  synthetic test image (--seed), colour cast so AWB moves
  --pattern NAME          corner-case image instead of the synthetic one:
                          zero, max, bl, checker, colcheck, noise, ramp, stripe,
                          cast, sparse, spikes (see corner())

Writes (in --out):
  in_bayer.hex            input Bayer (raster, 12b)
  golden_blc.hex          BLC output, raster (12b)
  golden_dn.hex           DN output (12b)
  golden_dm.hex           demosaic output {R,G,B} 12b each (36b)
  golden_awb_f<k>.hex     AWB output {R,G,B} (36b), frame k
  golden_ccm_f<k>.hex     CCM output {R,G,B} (36b), frame k
  cfg.hex                 config writes {addr10, data32} for tb_ISP (BL + CCM)
  golden_isp_f<k>.hex     final output {R,G,B} 8b each (24b), frame k
  meta.txt                size, frames, AWB gains per frame

Usage:
  python3 gen_isp.py --size 0 --out pat_isp0
  python3 gen_isp.py --size 4 --raw a.dng --out pat_raw4
  python3 gen_isp.py --size 2 --in pat_raw2/in_bayer.hex --out pat_raw2 --check
"""
import argparse
import os
import re
import subprocess
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import gen_dn as dn  # noqa: E402

SIZES = dn.SIZES
BL = (256, 256, 256, 256)
CCM = ((4096, 0, 0), (0, 4096, 0), (0, 0, 4096))
AWB_LOW, AWB_HIGH = 64, 4000
SYNTH_TINT = (0.55, 0.9, 0.9, 0.7)
GAMMA_LUT_V = os.path.join(HERE, "..", "hdl", "GAMMA_LUT.v")


# ---------------------------------------------------------------- stages
def blc(bay, BL=BL):
    h, w = bay.shape
    rr, cc = np.mgrid[0:h, 0:w]
    bl = np.array(BL, dtype=np.int64)[((rr & 1) << 1) | (cc & 1)]
    return np.maximum(bay - bl, 0)


def demosaic(bay):
    """MHC, mirror padding without edge repeat, same math as gen_pattern.py."""
    h, w = bay.shape
    p = np.pad(bay.astype(np.int64), 2, mode="reflect")

    def s(dr, dc):
        return p[2 + dr:2 + dr + h, 2 + dc:2 + dc + w]

    C = s(0, 0)
    ns1 = s(-1, 0) + s(1, 0)
    we1 = s(0, -1) + s(0, 1)
    ns2 = s(-2, 0) + s(2, 0)
    we2 = s(0, -2) + s(0, 2)
    dg = s(-1, -1) + s(-1, 1) + s(1, -1) + s(1, 1)
    v_g = np.clip((4 * C + 2 * (ns1 + we1) - (ns2 + we2) + 4) >> 3, 0, 4095)
    v_row = np.clip((10 * C + 8 * we1 - 2 * we2 - 2 * dg + ns2 + 8) >> 4, 0, 4095)
    v_col = np.clip((10 * C + 8 * ns1 - 2 * ns2 - 2 * dg + we2 + 8) >> 4, 0, 4095)
    v_diag = np.clip((12 * C + 4 * dg - 3 * (ns2 + we2) + 8) >> 4, 0, 4095)
    rr, cc = np.mgrid[0:h, 0:w]
    site = ((rr & 1) << 1) | (cc & 1)
    r = np.choose(site, [C, v_row, v_col, v_diag])
    g = np.choose(site, [v_g, C, C, v_g])
    b = np.choose(site, [v_diag, v_col, v_row, C])
    return r, g, b


def awb(rgb, gains):
    """Apply gains (Q4.12), then measure the gains for the next frame."""
    r, g, b = rgb
    rg, bg = gains
    pr, pb = r * rg, b * bg
    ro = np.where(pr >= (1 << 24), 4095, pr >> 12)
    bo = np.where(pb >= (1 << 24), 4095, pb >> 12)
    ok = ((r >= AWB_LOW) & (r <= AWB_HIGH) & (g >= AWB_LOW) & (g <= AWB_HIGH)
          & (b >= AWB_LOW) & (b <= AWB_HIGH))
    acc_r, acc_g, acc_b = (int(x[ok].sum()) for x in (r, g, b))

    def div(acc, old):
        if acc == 0:
            return old
        q = (acc_g << 12) // acc
        return 0xFFFF if q > 0xFFFF else q

    return (ro, g.copy(), bo), (div(acc_r, rg), div(acc_b, bg)), (acc_r, acc_g, acc_b)


def ccm(rgb, CCM=CCM):
    out = []
    for row in CCM:
        s = rgb[0] * row[0] + rgb[1] * row[1] + rgb[2] * row[2] + 2048
        out.append(np.clip(s >> 12, 0, 4095))
    return tuple(out)


def gamma_table(path=GAMMA_LUT_V):
    y0 = [0] * 64
    dy = [0] * 64
    pat = re.compile(r"6'd(\d+):\s*begin\s*y0\s*=\s*12'd(\d+);\s*delta_y\s*=\s*10'd(\d+);")
    n = 0
    for m in pat.finditer(open(path).read()):
        i = int(m.group(1))
        y0[i], dy[i] = int(m.group(2)), int(m.group(3))
        n += 1
    if n != 64:
        sys.exit(f"gamma table: found {n} entries in {path}, need 64")
    return np.array(y0, dtype=np.int64), np.array(dy, dtype=np.int64)


def gamma(rgb, tab):
    y0, dy = tab
    out = []
    for x in rgb:
        s = (y0[x >> 6] * 64 + dy[x >> 6] * (x & 63) + 512) & 0x3FFFF
        out.append(s >> 10)
    return tuple(out)


# ---------------------------------------------------------------- corner cases
PATTERNS = ("zero", "max", "bl", "checker", "colcheck", "noise", "ramp", "stripe",
            "cast", "sparse", "spikes")


def corner(name, w, h, seed):
    """Extreme input images (12b RGGB raster)."""
    rng = np.random.default_rng(seed)
    rr, cc = np.mgrid[0:h, 0:w]
    site = ((rr & 1) << 1) | (cc & 1)
    if name == "zero":
        img = np.zeros((h, w))
    elif name == "max":
        img = np.full((h, w), 4095)
    elif name == "bl":
        img = 254 + rng.integers(0, 5, (h, w))
    elif name == "checker":
        img = np.where((rr + cc) & 1, 4095, 0)
    elif name == "colcheck":
        img = np.where(((rr >> 1) + (cc >> 1)) & 1, 4095, 0)
    elif name == "noise":
        img = rng.integers(0, 4096, (h, w))
    elif name == "ramp":
        img = (rr * w + cc) % 4096
    elif name == "stripe":
        img = np.where((cc % 7 == 0) | (rr % 5 == 0), 4095, 300)
    elif name == "cast":
        img = np.choose(site, [256 + 70, 256 + 3800, 256 + 3800, 256 + 70])
        img = np.minimum(img + rng.integers(0, 30, (h, w)), 4095)
    elif name == "sparse":
        img = np.full((h, w), 256)
        img[rng.random((h, w)) < 0.001] = 4095
    elif name == "spikes":
        img = np.full((h, w), 2048)
        img[0, :] = 4095
        img[-1, :] = 0
        img[:, 0] = 0
        img[:, -1] = 4095
        img[0, 0] = img[-1, -1] = 4095
    else:
        sys.exit(f"unknown pattern {name}")
    return np.clip(img, 0, 4095).astype(np.int64)


def parse_coef(x):
    """CCM coefficient: float -> Q4.12 (round, clamp to 16b signed), or 0x.. raw."""
    if x.lower().startswith(("0x", "-0x")):
        v = int(x, 16)
        return v - 0x10000 if v >= 0x8000 else v
    return max(-32768, min(32767, int(round(float(x) * 4096))))


# ---------------------------------------------------------------- file io
def write12(path, a):
    np.savetxt(path, a.reshape(-1, 1), fmt="%03x")


def write36(path, rgb):
    v = (rgb[0].astype(np.int64) << 24) | (rgb[1].astype(np.int64) << 12) | rgb[2]
    np.savetxt(path, v.reshape(-1, 1), fmt="%09x")


def write24(path, rgb):
    v = (rgb[0].astype(np.int64) << 16) | (rgb[1].astype(np.int64) << 8) | rgb[2]
    np.savetxt(path, v.reshape(-1, 1), fmt="%06x")


def check_demosaic(bay):
    from gen_pattern import mhc_demosaic
    h, w = bay.shape
    ref = np.array(mhc_demosaic(bay.tolist(), w, h)).reshape(h, w, 3)
    r, g, b = demosaic(bay)
    ok = (ref[..., 0] == r).all() and (ref[..., 1] == g).all() and (ref[..., 2] == b).all()
    print("check demosaic vs gen_pattern.mhc_demosaic:", "OK" if ok else "MISMATCH")
    return ok


# ---------------------------------------------------------------- main
def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--size", type=int, default=0, choices=sorted(SIZES))
    ap.add_argument("--in", dest="inp", help="in_bayer.hex (raster, 12b)")
    ap.add_argument("--raw", help="RAW/DNG file, converted with gen_raw.py")
    ap.add_argument("--fit", default="bin", choices=("bin", "crop"), help="gen_raw.py --fit")
    ap.add_argument("--seed", type=int, default=1)
    ap.add_argument("--pattern", choices=PATTERNS, help="corner-case input image")
    ap.add_argument("--bl", default="256,256,256,256", help="black level R,Gr,Gb,B")
    ap.add_argument("--ccm", default="1,0,0,0,1,0,0,0,1",
                    help="CCM c00..c22 as floats (rounded to Q4.12) or 0x.. raw 16b")
    ap.add_argument("--frames", type=int, default=2)
    ap.add_argument("--check", action="store_true", help="cross-check demosaic (slow)")
    ap.add_argument("--out", default=".")
    a = ap.parse_args()
    os.makedirs(a.out, exist_ok=True)
    w, h = SIZES[a.size]

    if a.raw:
        subprocess.check_call([sys.executable, os.path.join(HERE, "gen_raw.py"), "--raw", a.raw,
                               "--size", str(a.size), "--fit", a.fit, "--no-dm", "--out", a.out])
        a.inp = os.path.join(a.out, "in_bayer.hex")
    if a.inp:
        bay = dn.read_hex(a.inp, w, h)
    elif a.pattern:
        bay = corner(a.pattern, w, h, a.seed)
    else:
        rr, cc = np.mgrid[0:h, 0:w]
        tint = np.array(SYNTH_TINT)[((rr & 1) << 1) | (cc & 1)]
        bay = np.clip(np.rint(dn.synth(w, h, a.seed) * tint) + 256, 0, 4095).astype(np.int64)

    bl = tuple(int(x, 0) for x in a.bl.split(","))
    cm = [parse_coef(x) for x in a.ccm.split(",")]
    assert len(bl) == 4 and len(cm) == 9
    with open(os.path.join(a.out, "cfg.hex"), "w") as f:
        for i, v in enumerate(bl):
            f.write(f"{(i << 32) | v:011x}\n")
        for i, v in enumerate(cm):
            f.write(f"{((0x50 + i) << 32) | (v & 0xFFFF):011x}\n")
    cm = (tuple(cm[0:3]), tuple(cm[3:6]), tuple(cm[6:9]))

    write12(os.path.join(a.out, "in_bayer.hex"), bay)
    s_blc = blc(bay, bl)
    write12(os.path.join(a.out, "golden_blc.hex"), s_blc)
    s_dn = dn.dn_new(s_blc)
    write12(os.path.join(a.out, "golden_dn.hex"), s_dn)
    if a.check:
        check_demosaic(s_dn)
    s_dm = demosaic(s_dn)
    write36(os.path.join(a.out, "golden_dm.hex"), s_dm)

    tab = gamma_table()
    gains = (0x1000, 0x1000)
    log = []
    for k in range(a.frames):
        s_awb, nxt, acc = awb(s_dm, gains)
        s_ccm = ccm(s_awb, cm)
        s_gm = gamma(s_ccm, tab)
        write36(os.path.join(a.out, f"golden_awb_f{k}.hex"), s_awb)
        write36(os.path.join(a.out, f"golden_ccm_f{k}.hex"), s_ccm)
        write24(os.path.join(a.out, f"golden_isp_f{k}.hex"), s_gm)
        log.append(f"frame{k}_gain_r={gains[0]:#06x} frame{k}_gain_b={gains[1]:#06x} "
                   f"acc_r={acc[0]} acc_g={acc[1]} acc_b={acc[2]}")
        gains = nxt

    with open(os.path.join(a.out, "meta.txt"), "w") as f:
        f.write(f"img_size={a.size}\nwidth={w}\nheight={h}\nframes={a.frames}\n")
        f.write(f"bl={a.bl}\nccm={a.ccm}\n")
        f.write(f"source={a.raw or a.inp or a.pattern or 'synthetic seed %d' % a.seed}\n")
        f.write("\n".join(log) + "\n")
    print(f"size {w}x{h}, {a.frames} frames -> {a.out}")
    for line in log:
        print("  " + line)


if __name__ == "__main__":
    main()
