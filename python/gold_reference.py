"""Golden reference for the 14x14 IFM testbench: expected OFM of the RTL.

kernel_size 3, act_size 9, NOUT 7; 14x14 IFM padded to 16x16, one channel, one
filter, stride 1 -> 14x14 OFM in 2 x 2 = 4 tile passes.
IFM (iact_init in the testbench): inner[r][c] = (r*5 + c*3 + 7) % 31 - 15.
The RTL computes output[r][c] = ReLU(sum_j sum_k W[j][k] * IFM_padded[r+j][c+k]).

    python gold_reference.py
"""
import numpy as np

# 3x3 weights, as wght_init in the testbench: wght_init[j*kernel_size + k] = W[j][k]
W = np.array([
    [ 3, -1,  2],   # kernel row 0
    [-4,  1, -2],   # kernel row 1
    [ 5, -3,  1],   # kernel row 2
], dtype=np.int16)

# Padded 16x16 IFM: zero border, inner 14x14 as iact_init in the testbench
IFM_padded = np.zeros((16, 16), dtype=np.int16)
for r in range(14):
    for c in range(14):
        IFM_padded[r + 1, c + 1] = (r * 5 + c * 3 + 7) % 31 - 15
print(IFM_padded)
# 2-D cross-correlation (no flip), valid region -> 14x14
K = W.shape[0]  # = 3
OFM_H = IFM_padded.shape[0] - K + 1  # = 14
OFM_W = IFM_padded.shape[1] - K + 1  # = 14
output_raw = np.zeros((OFM_H, OFM_W), dtype=np.int32)
for r in range(OFM_H):
    for c in range(OFM_W):
        for j in range(K):
            for kk in range(K):
                output_raw[r, c] += int(W[j, kk]) * int(IFM_padded[r + j, c + kk])

# The cluster applies ReLU to the accumulated output
output_relu = np.maximum(output_raw, 0)

print("=== Raw cross-correlation (before ReLU) ===")
print(output_raw)

print("\n=== After ReLU (expected RTL output) ===")
print(output_relu)

# Row by row, in the testbench display format: col_tile 0 -> cols 0..6, col_tile 1 -> cols 7..13
NOUT = 7
print("\n=== Row-by-row (matches display_ofm_from_glb in TB) ===")
print(f"{'OFM Row':<20}  {'cols 0-6':<35} | cols 7-13")
for r in range(OFM_H):
    left  = "  ".join(f"{v:5d}" for v in output_relu[r, 0:NOUT])
    right = "  ".join(f"{v:5d}" for v in output_relu[r, NOUT:OFM_W])
    print(f"Row {r:2d} [0..13]: {left} | {right}")
