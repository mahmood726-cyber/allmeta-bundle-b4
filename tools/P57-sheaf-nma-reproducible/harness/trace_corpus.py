"""Paper-value trace for the real-corpus application.
python -E -B harness/trace_corpus.py <snapshot_dir> <out_dir>
Runs the snapshot's own analysis/run_real_corpus.py main() unmodified on its own corpus/data with --threshold 2.6912 (the draft's
frozen value) and with the script default (0.30), then derives the draft's summary numbers from the per-edge CSV with the
definitions the draft states (agreement over edges with a netsplit p; specificity/sensitivity against netsplit p < 0.05).
Needs RSCRIPT pointing to Rscript (R 4.6.0 + netmeta)."""
import csv, json, os, sys
snap, out_dir = sys.argv[1], sys.argv[2]
sys.path.insert(0, os.path.abspath(snap))
os.makedirs(out_dir, exist_ok=True)
import analysis.run_real_corpus as rc

def run(thr, tag):
    out = os.path.join(out_dir, f"corpus_results_{tag}.csv")
    argv = sys.argv
    sys.argv = ["run_real_corpus", "--corpus-dir", os.path.join(snap, "corpus", "data"), "--out", out, "--threshold", str(thr)]
    try:
        assert rc.main() == 0
    finally:
        sys.argv = argv
    rows = list(csv.DictReader(open(out, encoding="utf-8")))
    nmas = sorted({r["nma_id"] for r in rows})
    by = {k: [r for r in rows if r["nma_id"] == k] for k in nmas}
    dbt_nonrej = [k for k in nmas if float(by[k][0]["dbt_p"]) >= 0.05]
    flagged_nma = [k for k in dbt_nonrej if any(r["sheaf_flagged"] == "1" for r in by[k])]
    with_ns = [r for r in rows if r["netsplit_p"] != ""]
    ns_pos = [r for r in with_ns if r["netsplit_flagged"] == "1"]; ns_neg = [r for r in with_ns if r["netsplit_flagged"] == "0"]
    tp = sum(r["sheaf_flagged"] == "1" for r in ns_pos); tn = sum(r["sheaf_flagged"] == "0" for r in ns_neg)
    nsp_missing = sorted({r["nma_id"] for r in rows if r["netsplit_p"] == ""})
    s = {"threshold": thr, "n_nma": len(nmas), "n_edges": len(rows), "dbt_nonrejecting": len(dbt_nonrej),
         "dbt_nonrejecting_ids": dbt_nonrej, "nma_flagged_among_dbt_nonrejecting": len(flagged_nma), "nma_flagged_ids": flagged_nma,
         "pct_flagged_nma": round(100 * len(flagged_nma) / len(dbt_nonrej), 1) if dbt_nonrej else None,
         "edges_with_netsplit_p": len(with_ns), "edges_without_netsplit_p": len(rows) - len(with_ns), "nmas_with_missing_netsplit": nsp_missing,
         "netsplit_flagged": len(ns_pos), "pct_netsplit_flagged": round(100 * len(ns_pos) / len(with_ns), 1),
         "sheaf_flagged_all": sum(r["sheaf_flagged"] == "1" for r in rows),
         "pct_sheaf_flagged_all": round(100 * sum(r["sheaf_flagged"] == "1" for r in rows) / len(rows), 1),
         "tp": tp, "tn": tn, "neg": len(ns_neg), "agreement_pct": round(100 * (tp + tn) / len(with_ns), 1),
         "sens_pct": round(100 * tp / len(ns_pos), 1) if ns_pos else None,
         "spec_pct": round(100 * tn / len(ns_neg), 1) if ns_neg else None}
    return s

summary = {"t2.6912": run(2.6912, "t2.6912"), "t0.30_default": run(0.30, "t0.30")}
with open(os.path.join(out_dir, "corpus_summary.json"), "w", encoding="utf-8", newline="\n") as fh:
    json.dump(summary, fh, indent=1)
print(json.dumps(summary, indent=1))
