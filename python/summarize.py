#!/usr/bin/env python3
"""
Turn nz_hist.npz (from array_avg.py) into per-layer rail fractions, array power,
and comparisons against the fixed-voltage baselines. Writes per_layer.csv and
summary.csv.

    python summarize.py --npz results/nz_hist.npz --out results
"""
import argparse, csv, os
import numpy as np

# Post-route per-PE power at the 1.80 ns clock, mW: means of six place-and-route runs
# under the 0.40 ns input hold condition (paper Tables 3-4 and Sec. 4.3.2).
# The 0.95 V baseline is at the slow (+125 C) corner, the corner of the DVS-PG LO rail.
P_DVS = {"HI": 12.879, "MED": 8.656, "LO": 6.128, "OFF": 0.761}
P_BASE = {"1.25": 5.159, "1.10": 3.525, "0.95": 2.540}
NPE, NACT = 49, 21
CYC_BASE, CYC_DVS = 170, 185   # cycles per pass from RTL simulation of the final designs
HI_T, LO_T = 10, 5


def rail_of(v, hi=HI_T, lo=LO_T):
    if v == 0: return "OFF"
    if v > hi: return "HI"
    if v >= lo: return "MED"
    return "LO"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--npz", required=True)
    ap.add_argument("--out", required=True)
    a = ap.parse_args()
    d = np.load(a.npz, allow_pickle=True)
    hist, passes, layers = d["hist"], d["passes"], [str(x) for x in d["layers"]]
    n = hist.shape[0]
    frac = hist / hist.sum(-1, keepdims=True)              # [img, layer, 22] share of the 21 active-column PEs
    rails = ["HI", "MED", "LO", "OFF"]
    sel = {r: np.array([rail_of(v) == r for v in range(22)]) for r in rails}
    cnt = {r: (frac[..., sel[r]].sum(-1) * NACT) for r in rails}   # mean PEs per pass, columns j<K
    cnt["OFF"] = cnt["OFF"] + (NPE - NACT)                        # plus the 28 structurally idle PEs
    power = sum(cnt[r] * P_DVS[r] for r in rails)                 # [img, layer] mW
    pg_only = (NPE - cnt["OFF"]) * P_DVS["HI"] + cnt["OFF"] * P_DVS["OFF"]
    useful = (frac * np.arange(22)).sum(-1) / 21.0                # fraction of MACs with both operands non-zero

    base = {k: NPE * v for k, v in P_BASE.items()}
    tr = CYC_DVS / CYC_BASE
    rows = []
    for li, L in enumerate(layers):
        p = power[:, li]
        rows.append({
            "layer": L,
            "in_act_sparsity_%": 100 * d["in_sp"][:, li].mean(),
            "out_act_sparsity_%": 100 * d["out_sp"][:, li].mean(),
            "out_act_sparsity_unpruned_%": 100 * d["out_sp_ref"][:, li].mean(),
            "wgt_sparsity_%": 100 * float(d["wsp"][li]),
            "useful_MAC_%": 100 * useful[:, li].mean(),
            "HI": cnt["HI"][:, li].mean(), "MED": cnt["MED"][:, li].mean(),
            "LO": cnt["LO"][:, li].mean(), "OFF": cnt["OFF"][:, li].mean(),
            "power_mW": p.mean(), "power_std_mW": p.std(ddof=1),
            "power_min_mW": p.min(), "power_max_mW": p.max(),
            "pg_only_mW": pg_only[:, li].mean(),
            "saving_vs_1.25V_%": 100 * (1 - p.mean() / base["1.25"]),
            "saving_vs_0.95V_%": 100 * (1 - p.mean() / base["0.95"]),
            "energy_saving_vs_1.25V_%": 100 * (1 - p.mean() * tr / base["1.25"]),
            "energy_saving_vs_0.95V_%": 100 * (1 - p.mean() * tr / base["0.95"]),
            "pap_reduction_vs_1.25V_%": 100 * (1 - p.mean() * 8575 / (base["1.25"] * 7158)),
            "passes": passes[li],
        })
    os.makedirs(a.out, exist_ok=True)
    with open(os.path.join(a.out, "per_layer.csv"), "w", newline="") as f:
        w = csv.DictWriter(f, fieldnames=list(rows[0].keys())); w.writeheader()
        for r in rows: w.writerow({k: (f"{v:.4f}" if isinstance(v, float) else v) for k, v in r.items()})

    lay_mean = power.mean(0)
    wts = passes / passes.sum()
    summ = {
        "images": n,
        "layer_mean_power_mW": lay_mean.mean(),
        "layer_mean_power_std_over_images_mW": power.mean(1).std(ddof=1),
        "pass_weighted_power_mW": float((lay_mean * wts).sum()),
        "pg_only_layer_mean_mW": pg_only.mean(0).mean(),
        "baseline_1.25V_mW": base["1.25"], "baseline_1.10V_mW": base["1.10"], "baseline_0.95V_mW": base["0.95"],
        "time_ratio": tr,
    }
    for tag, pw in (("layer_mean", summ["layer_mean_power_mW"]), ("pass_weighted", summ["pass_weighted_power_mW"])):
        for b in ("1.25", "0.95"):
            summ[f"{tag}_power_saving_vs_{b}V_%"] = 100 * (1 - pw / base[b])
            summ[f"{tag}_energy_saving_vs_{b}V_%"] = 100 * (1 - pw * tr / base[b])
    summ["layer_mean_pap_reduction_vs_1.25V_%"] = float(np.mean([r["pap_reduction_vs_1.25V_%"] for r in rows]))
    with open(os.path.join(a.out, "summary.csv"), "w", newline="") as f:
        w = csv.writer(f); w.writerow(["quantity", "value"])
        for k, v in summ.items(): w.writerow([k, f"{v:.4f}" if isinstance(v, float) else v])

    print(f"{'layer':8} {'in%':>5} {'out%':>5} {'ref%':>5} {'wgt%':>5} {'use%':>5} {'HI':>5} {'MED':>5} {'LO':>5} {'OFF':>5} {'mW':>6} {'sd':>5} {'v1.25':>6} {'v0.95':>6}")
    for r in rows:
        print(f"{r['layer']:8} {r['in_act_sparsity_%']:5.1f} {r['out_act_sparsity_%']:5.1f} {r['out_act_sparsity_unpruned_%']:5.1f} {r['wgt_sparsity_%']:5.1f} {r['useful_MAC_%']:5.1f} "
              f"{r['HI']:5.2f} {r['MED']:5.2f} {r['LO']:5.2f} {r['OFF']:5.2f} {r['power_mW']:6.1f} {r['power_std_mW']:5.1f} {r['saving_vs_1.25V_%']:6.1f} {r['saving_vs_0.95V_%']:6.1f}")
    for k, v in summ.items(): print(f"{k:45} {v:.2f}" if isinstance(v, float) else f"{k:45} {v}")


if __name__ == "__main__":
    main()
