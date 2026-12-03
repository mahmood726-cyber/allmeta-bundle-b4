"""Derives the draft's printed numbers (at their printed precision) from the trace outputs -> results/trace/trace_values.json.
python -B harness/summarise_trace.py results/trace"""
import csv, json, os, sys
d = sys.argv[1]
def cells(tag=""):
    return list(csv.DictReader(open(os.path.join(d, f"power_mc_detail{tag}.csv"), encoding="utf-8")))
f3 = lambda x: f"{x:.3f}"
def block(tag):
    R = cells(tag); thr = json.load(open(os.path.join(d, f"threshold{tag}.json"), encoding="utf-8"))["threshold"]
    at = lambda t: [r for r in R if abs(float(r["tau_inc"]) - t) < 1e-12]
    fpr0 = [1 - float(r["specificity"]) for r in at(0.0)]
    s5 = [float(r["sensitivity"]) for r in at(0.5)]; p5 = [float(r["specificity"]) for r in at(0.5)]
    p1 = [float(r["specificity"]) for r in at(1.0)]; s2 = [float(r["sensitivity"]) for r in at(0.2)]
    ex = [r for r in at(0.5) if r["is_training_cell"] == "0"]
    return {"threshold": f"{thr:.4f}", "typeI_mean": f3(sum(fpr0) / len(fpr0)), "typeI_range": f"{f3(min(fpr0))}-{f3(max(fpr0))}",
            "sens_tau05_mean": f3(sum(s5) / len(s5)), "sens_tau05_range": f"{f3(min(s5))}-{f3(max(s5))}",
            "spec_tau05_mean": f3(sum(p5) / len(p5)), "spec_tau05_range": f"{f3(min(p5))}-{f3(max(p5))}",
            "spec_tau1_range": f"{f3(min(p1))}-{f3(max(p1))}", "sens_tau02_range": f"{f3(min(s2))}-{f3(max(s2))}",
            "sens_tau05_mean_excl_training": f3(sum(float(r["sensitivity"]) for r in ex) / len(ex)),
            "spec_tau05_mean_excl_training": f3(sum(float(r["specificity"]) for r in ex) / len(ex)),
            "null_mean_gii_over_df_range": f"{min(float(r['mean_gii_over_df']) for r in at(0.0)):.3f}-{max(float(r['mean_gii_over_df']) for r in at(0.0)):.3f}",
            "max_mc_se_sensitivity": f"{max(float(r['se_sensitivity']) for r in R):.4f}",
            "max_mc_se_specificity": f"{max(float(r['se_specificity_clustered']) for r in R):.4f}",
            "dbt_reject_tau0_range": f"{f3(min(float(r['dbt_reject_rate']) for r in at(0.0)))}-{f3(max(float(r['dbt_reject_rate']) for r in at(0.0)))}"}
c = json.load(open(os.path.join(d, "corpus_summary.json"), encoding="utf-8"))["t2.6912"]
corpus = {"n_nma": str(c["n_nma"]), "dbt_nonrejecting": str(c["dbt_nonrejecting"]), "nma_flagged": str(c["nma_flagged_among_dbt_nonrejecting"]),
          "pct_flagged_nma": f"{c['pct_flagged_nma']:.1f}", "edges_with_netsplit_p": str(c["edges_with_netsplit_p"]),
          "edges_without_netsplit_p": str(c["edges_without_netsplit_p"]), "agreement_pct": f"{c['agreement_pct']:.1f}",
          "spec_vs_netsplit": f"{c['tn']}/{c['neg']}", "spec_pct": f"{c['spec_pct']:.0f}", "sens_vs_netsplit": f"{c['tp']}/{c['netsplit_flagged']}",
          "sens_pct": f"{c['sens_pct']:.1f}", "netsplit_flagged": f"{c['netsplit_flagged']}/{c['edges_with_netsplit_p']}",
          "pct_netsplit_flagged": f"{c['pct_netsplit_flagged']:.1f}", "sheaf_flagged": f"{c['sheaf_flagged_all']}/{c['n_edges']}",
          "pct_sheaf_flagged": f"{c['pct_sheaf_flagged_all']:.1f}"}
out = {"power": block(""), "power_S1_calibrated": block("_S1_calibrated"), "corpus": corpus}
json.dump(out, open(os.path.join(d, "trace_values.json"), "w", encoding="utf-8", newline="\n"), indent=1)
print(json.dumps(out, indent=1))
