"""Scope A capture: run the snapshot's own sheafnma package on every corpus network.
PYTHONHASHSEED=0 python -B harness/capture_py.py <snapshot_dir> corpus/corpus.json <out.json>
The original design_by_treatment_chi2 depends on set iteration order of treatment names, i.e. on the string hash seed (PREREG A5),
so the capture refuses to run unless PYTHONHASHSEED=0.
No statistic is computed here; every number comes from the snapshot's functions."""
import json, sys, os
snap, corpus_path, out_path = sys.argv[1:4]
if os.environ.get("PYTHONHASHSEED") != "0" or sys.flags.ignore_environment:
    sys.exit("capture_py.py: run with PYTHONHASHSEED=0 and without -E/-I (PREREG A5)")
sys.path.insert(0, os.path.abspath(snap))
import sheafnma
from sheafnma import core, validate, comparators

def attempt(fn):
    try:
        return {"ok": True, "value": fn()}
    except Exception as exc:  # recorded, not hidden
        return {"ok": False, "error": type(exc).__name__ + ": " + str(exc)}

def net_of(rows):
    nodes = sorted({r["treat1"] for r in rows} | {r["treat2"] for r in rows})
    return {"nodes": nodes, "edges": [dict(study=r["study"], treat1=r["treat1"], treat2=r["treat2"],
                                           effect=float(r["effect"]), se=float(r["se"])) for r in rows]}

corpus = json.load(open(corpus_path, encoding="utf-8"))
out = {"engine": "sheafnma " + sheafnma.__version__, "networks": {}}
for n in corpus["networks"]:
    net = net_of(n["rows"])
    rec = {"validate": attempt(lambda: (validate.validate_network(net), True)[1]),
           "gii": attempt(lambda: core.gii(net)),
           "residuals": attempt(lambda: core.edge_residuals(net).tolist()),
           "dbt": attempt(lambda: comparators.design_by_treatment_chi2(net))}
    pooled = attempt(lambda: comparators._pool_edges_by_pair(net))
    if pooled["ok"]:
        keys = list(pooled["value"].keys())
        pnet = {"nodes": net["nodes"], "edges": [dict(study="pooled:" + k[0] + "|" + k[1], treat1=k[0], treat2=k[1], **pooled["value"][k]) for k in keys]}
        rec["pooled_gii"] = attempt(lambda: core.gii(pnet))
        rec["pooled_residuals"] = attempt(lambda: [{"treat1": k[0], "treat2": k[1], "resid": r}
                                                   for k, r in zip(keys, core.edge_residuals(pnet).tolist())])
    out["networks"][n["id"]] = rec
def finite_or_none(x):  # JSON has no NaN/Inf: a non-finite app value is written as null (scored as non-finite)
    if isinstance(x, float) and (x != x or x in (float("inf"), float("-inf"))):
        return None
    if isinstance(x, dict):
        return {k: finite_or_none(v) for k, v in x.items()}
    if isinstance(x, (list, tuple)):
        return [finite_or_none(v) for v in x]
    return x


with open(out_path, "w", encoding="utf-8", newline="\n") as fh:
    json.dump(finite_or_none(out), fh, indent=1, sort_keys=True, allow_nan=False)
print("captured", len(out["networks"]), "networks with", out["engine"])
