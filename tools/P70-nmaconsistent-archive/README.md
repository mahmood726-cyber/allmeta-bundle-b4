# P70 validation archive: nmaconsistent (inconsistency detection for network meta-analysis) checked against netmeta

What this is: a pre-registered check of the R package nmaconsistent 0.2.0 (GitHub mahmood726-cyber/nmaconsistent, commit
876c095, MIT) against R netmeta's design-by-treatment decomposition (`decomp.design`) and node splitting (`netsplit`).
Only the outputs that netmeta also computes are validated (families A1-A3, PREREG.md section 1); the package's other
outputs (KL divergence, spectral, graph heuristic, contrast model, ensemble score, bootstrap distribution, Bayesian PPP)
have no R equivalent and are reported descriptively only (results/descriptive.csv).

Run (from this folder): `Rscript --vanilla R/validate.R` -> one `[ok]`/`[FAIL]` line per gate item and `GATE PASS` or
`GATE FAIL`. Needs R 4.6.0, netmeta 3.6-1 (with meta), jsonlite, digest. The package under test is NOT installed: its 17
R/ files in `tool/` are loaded with `sys.source()` (R/common.R `load_tool`). Run time is long (netmeta refits; about an hour).

Layout:
- PREREG.md (frozen protocol + amendments A1-A4), SNAPSHOT.md (tool blobs), tool/ (snapshot, MIT)
- R/common.R, fixtures.R, reference.R (Reference N = netmeta, Reference U = base R; self-checks), run_tool.R (tool + synthetic
  controls), controls.R (positive control and planted defects M1-M6), score.R, validate.R, trace_numbers.R
- fixtures/ (32 constructed networks + manifest; the 13 real networks are the data sets shipped with netmeta, regenerated
  from the package, not redistributed)
- expected/ (references, inclusion, denominators, self-checks, tool blob list), results/ (raw tool output, per-check verdicts,
  summaries, planted-defect counts, descriptive runs, logs)

The tool's pass/fail counts are the result of the study; GATE PASS means the archive reproduces and its checks can both pass
correct values and fail planted defects. It does not mean the tool passed.
