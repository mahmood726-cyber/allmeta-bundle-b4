"""Paper-value trace for the power study (PREREG 'Paper-value trace', MC SEs, calibration diagnostic, sensitivity S1).
python -E -B harness/trace_power.py <snapshot_dir> <out_dir> [reps] [seed]
1. Runs the snapshot's own analysis/power_simulation.py main() unmodified (--reps 1000 --seed 42) -> power_results.csv, threshold.json
2. Re-runs the same cells with the snapshot's _run_one_rep/_seed to keep per-rep counts (for Monte Carlo SEs and mean GII/df at
   tau=0) and asserts that the per-cell rates equal the CSV of step 1.
3. Sensitivity S1: identical grid with noise SD = each study's SE (copy of the generator, one change marked below), threshold
   re-selected by the snapshot's own Youden procedure (its main() with the generator swapped)."""
import csv, json, math, os, string, sys
snap, out_dir = sys.argv[1], sys.argv[2]
REPS = int(sys.argv[3]) if len(sys.argv) > 3 else 1000
SEED = int(sys.argv[4]) if len(sys.argv) > 4 else 42
sys.path.insert(0, os.path.abspath(snap))
os.makedirs(out_dir, exist_ok=True)
import numpy as np
import analysis.power_simulation as ps
from sheafnma import simulate, core
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from calibrated_gen import calibrated_generator

def run_main(tag):
    argv = sys.argv
    sys.argv = ["power_simulation", "--reps", str(REPS), "--seed", str(SEED),
                "--out", os.path.join(out_dir, f"power_results{tag}.csv"),
                "--threshold-out", os.path.join(out_dir, f"threshold{tag}.json")]
    try:
        rc = ps.main()
    finally:
        sys.argv = argv
    assert rc == 0
    rows = list(csv.DictReader(open(os.path.join(out_dir, f"power_results{tag}.csv"), encoding="utf-8")))
    thr = json.load(open(os.path.join(out_dir, f"threshold{tag}.json"), encoding="utf-8"))["threshold"]
    return rows, thr

def per_rep(rows, thr):
    """Per-cell MC detail with the snapshot's own rep function; asserts equality with the CSV rates."""
    out = []
    for c_idx, row in enumerate(rows):
        nt, ns, tau = int(row["n_treatments"]), int(row["n_studies_per_edge"]), float(row["tau_inc"])
        tp = fn = 0; fp_r = []; neg_r = []; dbt = 0; gii_df = []
        for rep in range(REPS):
            seed = ps._seed(SEED, c_idx, rep)
            r = ps._run_one_rep(nt, ns, tau, seed)
            res = r["residuals"]; pl = r["planted_idx"]
            hit = bool(res[pl] > thr); tp += hit; fn += (not hit)
            fp = sum(1 for i, v in enumerate(res) if i != pl and v > thr); fp_r.append(fp); neg_r.append(len(res) - 1)
            dbt += r["dbt_p"] < 0.05
            m = r["n_edges"]; gii_df.append(float(np.sum(res ** 2)) / (m - (nt - 1)))
        sens = tp / REPS; fpr = sum(fp_r) / sum(neg_r); spec = 1 - fpr; dr = dbt / REPS
        # rep-clustered (ratio-estimator) SE for specificity
        fp_a = np.array(fp_r, float); n_a = np.array(neg_r, float)
        se_spec = math.sqrt(np.sum((fp_a - fpr * n_a) ** 2) / (REPS * (REPS - 1))) / n_a.mean()
        for key, mine in (("sheaf_edge_sensitivity", sens), ("sheaf_edge_specificity", spec), ("dbt_reject_rate", dr)):
            assert abs(round(mine, 6) - float(row[key])) < 1e-12, (row["cell_id"], key, mine, row[key])
        out.append(dict(cell_id=row["cell_id"], tau_inc=tau, is_training_cell=row["is_training_cell"],
                        sensitivity=sens, se_sensitivity=math.sqrt(sens * (1 - sens) / REPS), tp=tp,
                        specificity=spec, se_specificity_clustered=se_spec, false_pos=int(sum(fp_r)), negatives=int(sum(neg_r)),
                        dbt_reject_rate=dr, se_dbt=math.sqrt(dr * (1 - dr) / REPS), dbt_rejections=dbt,
                        mean_gii_over_df=float(np.mean(gii_df))))
    return out

def write(rows, name):
    with open(os.path.join(out_dir, name), "w", encoding="utf-8", newline="") as fh:
        w = csv.DictWriter(fh, fieldnames=list(rows[0].keys())); w.writeheader(); w.writerows(rows)

rows, thr = run_main("")
write(per_rep(rows, thr), "power_mc_detail.csv")
orig_gen = ps.generate_planted_network
ps.generate_planted_network = calibrated_generator
try:
    rows_s1, thr_s1 = run_main("_S1_calibrated")
    write(per_rep(rows_s1, thr_s1), "power_mc_detail_S1_calibrated.csv")
finally:
    ps.generate_planted_network = orig_gen
print("threshold", thr, "S1 threshold", thr_s1)
