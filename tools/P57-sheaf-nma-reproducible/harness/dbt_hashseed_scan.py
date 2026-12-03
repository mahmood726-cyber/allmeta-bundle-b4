"""Post hoc (PREREG A5): how the original design_by_treatment_chi2 on the 13 repository datasets depends on the string hash seed.
python -B harness/dbt_hashseed_scan.py <snapshot_dir> <out.csv> [n_seeds]   (spawns one child per PYTHONHASHSEED value)"""
import csv, json, os, subprocess, sys
snap, out = sys.argv[1], sys.argv[2]; n = int(sys.argv[3]) if len(sys.argv) > 3 else 100
child = r'''
import json, os, sys
sys.path.insert(0, sys.argv[1])
from sheafnma.io import load_csv
from sheafnma.comparators import design_by_treatment_chi2
d = os.path.join(sys.argv[1], "corpus", "data"); res = {}
for f in sorted(os.listdir(d)):
    if f.endswith(".csv"):
        r = design_by_treatment_chi2(load_csv(os.path.join(d, f))); res[f[:-4]] = [r["chi2"], r["df"], r["p_value"]]
print(json.dumps(res))
'''
rows = []
for seed in range(n):
    env = dict(os.environ, PYTHONHASHSEED=str(seed))
    res = json.loads(subprocess.run([sys.executable, "-B", "-c", child, os.path.abspath(snap)], env=env, capture_output=True, text=True, check=True).stdout)
    for k, (c, df, p) in sorted(res.items()):
        rows.append({"hashseed": seed, "dataset": k, "chi2": repr(c), "df": df, "p": repr(p)})
with open(out, "w", encoding="utf-8", newline="") as fh:
    w = csv.DictWriter(fh, fieldnames=list(rows[0])); w.writeheader(); w.writerows(rows)
by = {}
for r in rows: by.setdefault(r["hashseed"], []).append(float(r["p"]))
nonrej = [sum(p >= 0.05 for p in v) for v in by.values()]
print(json.dumps({"seeds": n, "min_nonrejecting": min(nonrej), "max_nonrejecting": max(nonrej),
                  "seeds_with_13_of_13": sum(x == 13 for x in nonrej)}))
