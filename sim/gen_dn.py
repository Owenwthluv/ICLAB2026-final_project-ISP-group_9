#!/usr/bin/env python3
# DN golden model (bilateral 5x5, Bayer same-colour taps), bit-exact with hdl/DN.v
import argparse, math, os
import numpy as np

SIGMA_R = 200
LUT_SHIFT = 3
W_D0, W_D2, W_D4, W_D8 = 255, 164, 105, 43
RECIP_FRAC = 8
RECIP_F = 12
SIZES = {0: (256, 256), 1: (512, 512), 2: (640, 480), 3: (1280, 720), 4: (1920, 1080)}

# tap list: (dr, dc, spatial weight, green only)
TAPS = [(-2, -2, W_D8, 0), (-2, 0, W_D4, 0), (-2, 2, W_D8, 0),
        (0, -2, W_D4, 0), (0, 0, W_D0, 0), (0, 2, W_D4, 0),
        (2, -2, W_D8, 0), (2, 0, W_D4, 0), (2, 2, W_D8, 0),
        (-1, -1, W_D2, 1), (-1, 1, W_D2, 1), (1, -1, W_D2, 1), (1, 1, W_D2, 1)]


def range_lut():
    t = []
    while True:
        d = (len(t) << LUT_SHIFT) + (1 << (LUT_SHIFT - 1))
        v = int(math.floor(255 * math.exp(-d * d / (2.0 * SIGMA_R * SIGMA_R)) + 0.5))
        if v == 0:
            return t
        t.append(v)


def recip_lut():
    return [int(math.floor(2 ** (8 + RECIP_F) / (256 + i + 0.5) + 0.5)) for i in range(1 << RECIP_FRAC)]


def old_range_lut():
    return [int(math.floor(255 * math.exp(-d * d / 80000.0) + 0.5)) for d in range(4096)]


def taps(img):
    h, w = img.shape
    pad = np.zeros((h + 4, w + 4), dtype=np.int64)
    pad[2:h + 2, 2:w + 2] = img
    rr, cc = np.mgrid[0:h, 0:w]
    g = ((rr ^ cc) & 1).astype(np.int64)
    ps = [pad[2 + dr:2 + dr + h, 2 + dc:2 + dc + w] for dr, dc, _, _ in TAPS]
    return ps, g


def dn_new(img):
    r = range_lut()
    lut = np.array(r + [0] * (4096 - len(r)), dtype=np.int64)
    rec = np.array(recip_lut(), dtype=np.int64)
    ps, g = taps(img)
    c = ps[4]
    num = np.zeros_like(c)
    den = np.zeros_like(c)
    for (dr, dc, wd, gonly), p in zip(TAPS, ps):
        if dr == 0 and dc == 0:
            wt = np.full_like(c, W_D0 * 255)
        else:
            wt = wd * lut[np.abs(p - c) >> LUT_SHIFT]
            if gonly:
                wt = wt * g
        num += wt * p
        den += wt
    k = np.zeros_like(den)
    for b in range(15, 20):
        k = np.where(den >= (1 << b), b, k)
    idx = (den >> (k - 8)) & 0xFF
    r = rec[idx]
    q = (num * r + (np.int64(1) << (k + RECIP_F - 1))) >> (k + RECIP_F)
    return np.minimum(q, 4095)


def dn_old(img):
    lut = np.array(old_range_lut(), dtype=np.int64)
    ps, g = taps(img)
    c = ps[4]
    num = np.zeros_like(c)
    den = np.zeros_like(c)
    for (dr, dc, wd, gonly), p in zip(TAPS, ps):
        wt = wd * lut[np.abs(p - c)]
        if gonly:
            wt = wt * g
        num += wt * p
        den += wt
    return np.minimum(num // den, 4095)


def synth(w, h, seed):
    rng = np.random.default_rng(seed)
    yy, xx = np.mgrid[0:h, 0:w]
    base = 300 + 2500 * (xx / w) * (0.5 + 0.5 * np.sin(yy / 23.0))
    base[(xx // 40 + yy // 40) % 2 == 0] += 800
    img = base + rng.normal(0, 60, (h, w))
    spots = rng.random((h, w))
    img[spots < 0.01] = 0
    img[spots > 0.99] = 4095
    return np.clip(np.rint(img), 0, 4095).astype(np.int64)


def read_hex(path, w, h):
    v = [int(x, 16) for x in open(path).read().split()]
    return np.array(v[:w * h], dtype=np.int64).reshape(h, w)


def write_hex(path, a):
    with open(path, 'w') as f:
        for v in a.reshape(-1):
            f.write('%03x\n' % v)


def write_luts(outdir):
    with open(os.path.join(outdir, 'dn_range_lut.txt'), 'w') as f:
        for i, v in enumerate(range_lut()):
            f.write('%d %d\n' % (i, v))
    with open(os.path.join(outdir, 'dn_recip_lut.txt'), 'w') as f:
        for i, v in enumerate(recip_lut()):
            f.write('%d %d\n' % (i, v))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--size', type=int, default=0)
    ap.add_argument('--in', dest='inp', default=None, help='raster hex input (e.g. golden_blc.hex)')
    ap.add_argument('--seed', type=int, default=1)
    ap.add_argument('--out', default='.')
    ap.add_argument('--luts', action='store_true')
    a = ap.parse_args()
    os.makedirs(a.out, exist_ok=True)
    w, h = SIZES[a.size]
    img = read_hex(a.inp, w, h) if a.inp else synth(w, h, a.seed)
    new = dn_new(img)
    write_hex(os.path.join(a.out, 'in_dn.hex'), img)
    write_hex(os.path.join(a.out, 'golden_dn.hex'), new)
    if a.luts:
        write_luts(a.out)
    old = dn_old(img)
    e = np.abs(new - old)
    print('size %dx%d  |new-old| max %d  mean %.3f  >2LSB %.4f%%' % (w, h, e.max(), e.mean(), 100.0 * (e > 2).mean()))


if __name__ == '__main__':
    main()
