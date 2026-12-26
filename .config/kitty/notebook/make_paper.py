"""Squared-paper tile for kitty's background_image, gridded on cell boundaries.

Cells are ~1:2, so vertical lines go every `--xstep` columns.
"""
import argparse

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter

p = argparse.ArgumentParser()
p.add_argument("cw", type=int, help="cell width, px")
p.add_argument("ch", type=int, help="cell height, px")
p.add_argument("--ox", type=int, default=0, help="x offset of first cell (left padding)")
p.add_argument("--oy", type=int, default=0, help="y offset of first cell (tab bar + top padding)")
p.add_argument("--xstep", type=int, default=2, help="columns between vertical lines")
p.add_argument("--cols", type=int, default=48)
p.add_argument("--rows", type=int, default=24)
p.add_argument("--paper", default="FBF9F3")
p.add_argument("--line", default="DCE3EC")
p.add_argument("--grain", type=float, default=2.5, help="texture strength, 0 = flat")
p.add_argument("-o", "--out", default="paper.png")
a = p.parse_args()

W = a.cw * a.cols
H = a.ch * a.rows
hexrgb = lambda h: np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)], float)
paper, line = hexrgb(a.paper), hexrgb(a.line)

rng = np.random.default_rng(7)
# mode="wrap" so the tile edges match
fine = gaussian_filter(rng.normal(size=(H, W)), 0.6, mode="wrap")
soft = gaussian_filter(rng.normal(size=(H, W)), 18, mode="wrap")
fibre = gaussian_filter(rng.normal(size=(H, W)), (0.5, 6), mode="wrap")
tex = fine / fine.std() + 0.8 * soft / soft.std() + 0.4 * fibre / fibre.std()
img = paper[None, None, :] + a.grain * tex[..., None]

mask = np.zeros((H, W))
mask[(np.arange(H) - a.oy) % a.ch == 0, :] = 1
mask[:, (np.arange(W) - a.ox) % (a.cw * a.xstep) == 0] = 1
img = img * (1 - mask[..., None]) + (line + 0.5 * a.grain * tex[..., None]) * mask[..., None]

Image.fromarray(np.clip(img, 0, 255).astype(np.uint8)).save(a.out)
print(f"{a.out}: {W}x{H}")
