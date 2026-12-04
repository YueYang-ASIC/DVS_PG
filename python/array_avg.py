#!/usr/bin/env python3
"""
Array-level DVS-PG rail assignment averaged over all tile passes and images.

Exact average over every (image, input channel, filter, tile) pass of each of
the 13 VGG-16 CONV layers; writes <out>/nz_hist.npz for summarize.py.

    python array_avg.py --weights <vgg16 weights> --val <imagenette>/val --out results
"""
import argparse, csv, os
import numpy as np
import torch, torchvision
from torchvision import transforms
from PIL import Image

K, NOUT, A = 3, 7, 9
MAXNZ = K * NOUT  # 21
LAYERS = ["conv1_1", "conv1_2", "conv2_1", "conv2_2", "conv3_1", "conv3_2", "conv3_3",
          "conv4_1", "conv4_2", "conv4_3", "conv5_1", "conv5_2", "conv5_3"]


def load_model(weights, prune_amount):
    m = torchvision.models.vgg16()
    m.load_state_dict(torch.load(weights, map_location="cpu"))
    m.eval()
    convs = [l for l in m.features if isinstance(l, torch.nn.Conv2d)]
    assert len(convs) == 13
    if prune_amount > 0:
        # global unstructured L1 magnitude pruning over the 13 CONV weight tensors
        allw = torch.cat([c.weight.detach().abs().flatten() for c in convs])
        kth = int(prune_amount * allw.numel())
        thr = torch.kthvalue(allw, kth).values
        with torch.no_grad():
            for c in convs:
                c.weight.mul_((c.weight.abs() > thr).float())
    return m, convs


def pattern_hist(conv):
    """H[c, j, p]: number of filters whose kernel row j for input channel c has
    non-zero pattern p (bit k set <=> w[f,c,j,k] != 0)."""
    wnz = (conv.weight.detach() != 0)                      # [F, C, 3, 3]
    pid = (wnz[..., 0].long() + 2 * wnz[..., 1].long() + 4 * wnz[..., 2].long())  # [F,C,3]
    Fo, C, _ = pid.shape
    H = torch.zeros(C, K, 8, dtype=torch.float64)
    for p in range(8):
        H[:, :, p] = (pid == p).sum(0).double()
    return H


BITS = torch.tensor([[(p >> k) & 1 for k in range(K)] for p in range(8)], dtype=torch.float32)  # [8,3]


def layer_hist(x, H):
    """x: [C, Hin, Win] input feature map of a CONV layer. Returns hist[22]:
    count of (filter, channel, tile, PE in columns j<K) per nz value."""
    C, Hin, Win = x.shape
    assert Hin % NOUT == 0 and Win % NOUT == 0
    T = Win // NOUT
    xp = torch.nn.functional.pad((x != 0).float(), (1, 1, 1, 1))          # [C, Hin+2, Win+2]
    # S[c, r, tc, k] = non-zeros in columns tc*7+k .. tc*7+k+6 of padded row r
    S = torch.stack([xp[:, :, k:k + Win].reshape(C, Hin + 2, T, NOUT).sum(-1) for k in range(K)], -1)
    hist = torch.zeros(MAXNZ + 1, dtype=torch.float64)
    for j in range(K):
        Sj = S[:, j:j + Hin]                                              # rows tr*7+i+j
        nz = (Sj @ BITS.T).long()                                         # [C, Hin, T, 8]
        idx = (torch.arange(8).view(1, 1, 1, 8) * (MAXNZ + 1) + nz)       # pattern*22 + nz
        idx = idx + torch.arange(C).view(C, 1, 1, 1) * 8 * (MAXNZ + 1)
        cnt = torch.bincount(idx.flatten(), minlength=C * 8 * (MAXNZ + 1)).view(C, 8, MAXNZ + 1).double()
        hist += (cnt * H[:, j, :, None]).sum((0, 1))
    return hist


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--weights", required=True)
    ap.add_argument("--val", required=True, help="ImageNette val directory")
    ap.add_argument("--out", required=True)
    ap.add_argument("--per-class", type=int, default=10)
    ap.add_argument("--prune", type=float, default=0.5)
    a = ap.parse_args()
    torch.set_num_threads(min(32, os.cpu_count()))

    model, convs = load_model(a.weights, a.prune)
    ref, _ = load_model(a.weights, 0.0)        # unpruned, only to compare sparsity with Fig. 5
    Hs = [pattern_hist(c) for c in convs]
    wsp = [float((c.weight == 0).float().mean()) for c in convs]

    files = []
    for cls in sorted(os.listdir(a.val)):
        fs = sorted(os.listdir(os.path.join(a.val, cls)))[:a.per_class]
        files += [os.path.join(a.val, cls, f) for f in fs]
    tf = transforms.Compose([transforms.Resize(256), transforms.CenterCrop(224), transforms.ToTensor(),
                             transforms.Normalize([0.485, 0.456, 0.406], [0.229, 0.224, 0.225])])

    cap = {}
    def mk(i):
        def hook(mod, inp):
            cap[i] = inp[0][0].detach()
        return hook
    for i, c in enumerate(convs):
        c.register_forward_pre_hook(mk(i))

    n = len(files)
    hist = np.zeros((n, 13, MAXNZ + 1))
    in_sp = np.zeros((n, 13)); out_sp = np.zeros((n, 13)); out_sp_ref = np.zeros((n, 13))
    relu_after = [i + 1 for i, l in enumerate(model.features) if isinstance(l, torch.nn.Conv2d)]
    with torch.no_grad():
        for t, f in enumerate(files):
            img = tf(Image.open(f).convert("RGB")).unsqueeze(0)
            for mdl, dst in ((model, out_sp), (ref, out_sp_ref)):
                y = img; li = 0
                for i, l in enumerate(mdl.features):
                    y = l(y)
                    if i in relu_after:
                        dst[t, li] = float((y == 0).float().mean()); li += 1
            for li in range(13):
                in_sp[t, li] = float((cap[li] == 0).float().mean())
                hist[t, li] = layer_hist(cap[li], Hs[li]).numpy()
            if (t + 1) % 10 == 0:
                print(f"{t + 1}/{n} images", flush=True)

    os.makedirs(a.out, exist_ok=True)
    passes = np.array([c.in_channels * c.out_channels for c in convs], dtype=np.float64)
    hin = np.array([224, 224, 112, 112, 56, 56, 56, 28, 28, 28, 14, 14, 14], dtype=np.float64)
    passes *= (hin / NOUT) ** 2
    assert np.allclose(hist.sum(-1), passes * MAXNZ), "histogram does not cover every PE of every pass"
    np.savez(os.path.join(a.out, "nz_hist.npz"), hist=hist, in_sp=in_sp, out_sp=out_sp,
             out_sp_ref=out_sp_ref, wsp=np.array(wsp), passes=passes, layers=np.array(LAYERS),
             files=np.array([os.path.relpath(f, a.val) for f in files]))
    print("saved", os.path.join(a.out, "nz_hist.npz"))


if __name__ == "__main__":
    main()
