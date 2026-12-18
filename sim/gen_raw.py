#!/usr/bin/env python3
"""RAW/DNG -> 12-bit RGGB input pattern with one fixed black level.

Group 9 ISP, EE4292 IC Lab Fall 2026.

Reads a camera RAW file (DNG, CR2, NEF, ARW, ... anything rawpy/LibRaw opens),
removes the camera's own black level, rescales to 12 bit with the white
level, then adds back the fixed black level that the RTL BLC uses. This way
every dataset image (MIT-Adobe FiveK, SIDD, ...) reaches the RTL with the
same black level.

  out = clip(BL_c + gain * (raw - black_c) * (4095 - BL_c) / (white - black_c))

Steps: align the Bayer phase to RGGB (drop 1 row / 1 col if needed), bin
(average k x k same-color pixels) or crop to one of the 5 manual sizes,
normalize as above.

Writes (in --out directory):
  in_bayer.hex    12-bit RGGB, one pixel per line, raster (same as gen_pattern.py)
  golden_blc.hex  12-bit BLC output = max(p - BL_c, 0)
  golden_dm.hex   36-bit {R,G,B} = MHC demosaic of golden_blc (no denoise)
  meta.txt        size code, black levels, source info
  preview.png     optional (--preview, needs Pillow)

Usage:
  python3 gen_raw.py --raw a.dng --size 4 --out pat_raw
  python3 gen_raw.py --raw a.dng --size 0 --bl 240,256,260,272 --fit crop
Needs: pip install rawpy numpy (Pillow only for --preview)
"""
import argparse
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gen_pattern import mhc_demosaic  # noqa: E402

SIZES = {0: (256, 256), 1: (512, 512), 2: (640, 480),
         3: (1280, 720), 4: (1920, 1080)}
CH_NAMES = ("R", "Gr", "Gb", "B")


def parse_bl(text):
    v = [int(x, 0) for x in text.split(",")]
    if len(v) == 1:
        v = v * 4
    if len(v) != 4 or not all(0 <= x < 4095 for x in v):
        sys.exit("--bl needs 1 or 4 values in [0, 4094] (R,Gr,Gb,B)")
    return v


def read_raw(path, white_override):
    """Return (bayer float array, per-site black [4], white) with (0,0)=R."""
    import rawpy
    with rawpy.imread(path) as r:
        if r.raw_type != rawpy.RawType.Flat:
            sys.exit("not a single-plane Bayer RAW (sRAW / linear DNG?)")
        pat = np.array(r.raw_pattern)
        desc = r.color_desc.decode()
        if pat.shape != (2, 2):
            sys.exit(f"CFA pattern {pat.tolist()} is not 2x2 Bayer (X-Trans?)")
        raw = r.raw_image_visible.astype(np.float32)
        black = list(r.black_level_per_channel)
        white = white_override or r.white_level
    names = [[desc[pat[y][x]] for x in range(2)] for y in range(2)]
    rsite = [(y, x) for y in (0, 1) for x in (0, 1) if names[y][x] == "R"]
    if len(rsite) != 1:
        sys.exit(f"CFA {names} has no single R site")
    oy, ox = rsite[0]
    if names[oy][ox ^ 1] != "G" or names[oy ^ 1][ox] != "G" \
            or names[oy ^ 1][ox ^ 1] != "B":
        sys.exit(f"CFA {names} is not RGGB/GRBG/GBRG/BGGR")
    raw = raw[oy:, ox:]
    h, w = raw.shape
    raw = raw[:h & ~1, :w & ~1]
    site_black = [black[pat[(oy + sy) & 1][(ox + sx) & 1]]
                  for sy in (0, 1) for sx in (0, 1)]
    return raw, site_black, white, (oy, ox), names


def planes(bay):
    """Split even-sized RGGB array into [R, Gr, Gb, B] half-res planes."""
    return [bay[0::2, 0::2], bay[0::2, 1::2], bay[1::2, 0::2], bay[1::2, 1::2]]


def fit(pl, tw, th, mode, x0, y0):
    """Bin (k x k average per channel) and/or crop to tw x th."""
    ch, cw = pl[0].shape
    tch, tcw = th // 2, tw // 2
    k = 1
    if mode == "bin":
        k = max(1, min(ch // tch, cw // tcw))
        if k > 1:
            hh, ww = (ch // k) * k, (cw // k) * k
            pl = [p[:hh, :ww].reshape(hh // k, k, ww // k, k).mean(axis=(1, 3))
                  for p in pl]
            ch, cw = pl[0].shape
    if ch < tch or cw < tcw:
        sys.exit(f"image {2 * cw}x{2 * ch} smaller than target {tw}x{th}")
    cy = (ch - tch) // 2 if y0 is None else y0 // 2
    cx = (cw - tcw) // 2 if x0 is None else x0 // 2
    if cy + tch > ch or cx + tcw > cw:
        sys.exit("crop window outside image")
    return [p[cy:cy + tch, cx:cx + tcw] for p in pl], k, (2 * cx, 2 * cy)


def merge(pl):
    th, tw = pl[0].shape
    bay = np.empty((2 * th, 2 * tw), dtype=pl[0].dtype)
    bay[0::2, 0::2], bay[0::2, 1::2], bay[1::2, 0::2], bay[1::2, 1::2] = pl
    return bay


def write_preview(path, blc, bl):
    from PIL import Image
    pl = planes(blc.astype(np.float32))
    rgb = np.stack([pl[0], (pl[1] + pl[2]) / 2, pl[3]], axis=-1)
    rgb *= rgb[..., 1].mean() / np.maximum(rgb.reshape(-1, 3).mean(0), 1e-3)
    rgb /= max(np.percentile(rgb, 99.5), 1.0)
    rgb = np.clip(rgb, 0, 1) ** (1 / 2.2)
    Image.fromarray((rgb * 255 + 0.5).astype(np.uint8)).save(path)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--raw", required=True, help="RAW/DNG file")
    ap.add_argument("--size", type=int, default=0, choices=sorted(SIZES),
                    help="img_size code: 0=256x256 1=512x512 2=640x480 "
                         "3=1280x720 4=1920x1080")
    ap.add_argument("--bl", default="256",
                    help="fixed black level of the RTL, 1 value or R,Gr,Gb,B")
    ap.add_argument("--fit", choices=("bin", "crop"), default="bin",
                    help="bin = downscale by same-color averaging then crop "
                         "center, crop = crop only")
    ap.add_argument("--x0", type=int, default=None, help="crop x (default center)")
    ap.add_argument("--y0", type=int, default=None, help="crop y (default center)")
    ap.add_argument("--gain", type=float, default=1.0,
                    help="exposure gain on the signal above black")
    ap.add_argument("--white", type=int, default=None,
                    help="override sensor white level")
    ap.add_argument("--no-dm", action="store_true", help="skip golden_dm.hex")
    ap.add_argument("--preview", action="store_true", help="write preview.png")
    ap.add_argument("--out", default=".")
    a = ap.parse_args()

    tw, th = SIZES[a.size]
    bl = parse_bl(a.bl)
    raw, sblack, white, shift, cfa = read_raw(a.raw, a.white)

    pl = planes(raw)
    for i in range(4):
        pl[i] = (pl[i] - sblack[i]) / float(white - sblack[i])
    pl, k, (cx, cy) = fit(pl, tw, th, a.fit, a.x0, a.y0)
    out = []
    for i in range(4):
        v = bl[i] + a.gain * pl[i] * (4095 - bl[i])
        out.append(np.clip(np.rint(v), 0, 4095).astype(np.int32))
    bay = merge(out)
    blc_pl = [np.maximum(out[i] - bl[i], 0) for i in range(4)]
    blc = merge(blc_pl)

    os.makedirs(a.out, exist_ok=True)
    np.savetxt(os.path.join(a.out, "in_bayer.hex"), bay.reshape(-1, 1), fmt="%03x")
    np.savetxt(os.path.join(a.out, "golden_blc.hex"), blc.reshape(-1, 1), fmt="%03x")
    if not a.no_dm:
        dm = mhc_demosaic(blc.tolist(), tw, th)
        with open(os.path.join(a.out, "golden_dm.hex"), "w") as f:
            for r, g, b in dm:
                f.write(f"{(r << 24) | (g << 12) | b:09x}\n")
    if a.preview:
        write_preview(os.path.join(a.out, "preview.png"), blc, bl)

    sat = int((bay == 4095).sum())
    low = int((bay < np.array(bl).max()).sum())
    with open(os.path.join(a.out, "meta.txt"), "w") as f:
        f.write(f"source={os.path.basename(a.raw)}\n")
        f.write(f"img_size={a.size}\nwidth={tw}\nheight={th}\n")
        for i in range(4):
            f.write(f"bl_{CH_NAMES[i].lower()}={bl[i]}\n")
        f.write(f"src_cfa={''.join(cfa[0] + cfa[1])}\n")
        f.write(f"src_shift_row={shift[0]}\nsrc_shift_col={shift[1]}\n")
        f.write(f"src_black={','.join(str(x) for x in sblack)}\n")
        f.write(f"src_white={white}\nbin={k}\ncrop_x={cx}\ncrop_y={cy}\n")
        f.write(f"gain={a.gain}\nsaturated_px={sat}\n")
    print(f"{os.path.basename(a.raw)}: CFA {''.join(cfa[0] + cfa[1])} "
          f"shift {shift}, black {sblack}, white {white}, bin {k} -> "
          f"{tw}x{th} BL {bl}, {sat} px saturated, {low} px below BL")
    print(f"wrote {a.out}/in_bayer.hex golden_blc.hex"
          f"{'' if a.no_dm else ' golden_dm.hex'} meta.txt")


if __name__ == "__main__":
    main()
