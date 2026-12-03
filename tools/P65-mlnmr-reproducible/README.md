# Validation archive: nma_pool and bias_nma_adv against netmeta and multinma

Evidence for paper P65 in the F1000 series. It compares two Python packages with netmeta 3.7-0, metafor 5.2.1 and multinma 0.9.1 and states where they do not match.
Neither package has a browser engine; each repository's index.html is a landing page.

## Scope
- advanced-nma-pooling at b8e2e246 (package nma_pool) and bias-adjusted-nma-adv at 7254ecf4 (package bias_nma_adv).
- Five engines: E1 contrast NMA, E2 design-stratified bias model, E3 "ML-NMR" pooler (all nma_pool); E4 advanced bias pooler and E5 multi-arm GLS (bias_nma_adv).
- 22 networks: 8 from the R packages' own data as numeric inputs, 14 seeded synthetic. Design labels on real networks are pseudo-labels.
- PREREG.md holds the plan, the tolerances, the predictions and amendments A1 to A3.

## Run
    set P65_RLIB=<lane-local R library>
    Rscript validate.R          (P65_STAN=1 also refits multinma)
    python -P verify_archive.py
validate.R checks versions, rebuilds the corpus and references, runs both engine snapshots, scores them against the amended references and the frozen
pre-registered references (results/prereg), runs the planted defects and compares every count with expected/paper_values.json.
It exits 0 when the recorded counts reproduce. That is not a claim of N/N: the gate is not N/N, on any count.

## Results (expected/paper_values.json gives each source file)
| Engines | Pre-registered references | Amended references (A2, A3) |
|---|---|---|
| original | 2,489/3,118 | 2,537/3,118 |
| fixed (F1, F2) | 2,852/3,118 | 2,985/3,118 |

Fixed counts are corpus-fitted: the fixes came after failures on this corpus. They were pre-specified, because D1 and D2 were predicted from reading the code.
Planted defects: 5 of 5 lowered the count.

## Where the engines do not match (133 rows on fixed engines, amended references)
- E3 (62 rows, 43 in T5 and 19 in T6e). E3 is not ML-NMR. It reduces IPD to arm means and fits contrast GLS, so its result with IPD equals its result with the same arm summaries
  (difference at most 1e-14, results/capability.csv). Effect-modifier terms come from between-study differences in covariate means. It matched on aggregate-only ag1 and ag2 (24/24), and
  refused ag3 (equal covariate means across arms). It supports continuous outcomes only, and random_effects=True changes nothing beyond a warning.
- E4 on zero-cell data (71 rows). E4 uses an adaptive continuity correction, netmeta uses 0.5. This is a convention difference. With that rule a closed form reproduces E4 on all
  common-effect rows (results/e4_sweeting_check.csv). REML rows on these networks were not separately reproduced.

Matches on fixed engines: E1 and E5 are 134/134 on T1. T2 is E1 135/135 and E5 150/150. T3 and T3x (the bias model against its closed form and metafor) are E2 547/547 and E4 453/453.
T4 (arm relabelling, study relabelling, reference change) is 1,230/1,230. E1 is 8/8 against multinma on parkinsons. The closed-form ML model stands for multinma on all 20 ML rows (T6o, after A3).

## Limits
- The bias model has no external software that fits it as such. Its references are a closed form written from the stated model and metafor at an effectively flat prior.
- The sign convention in F2 (lowest-sorted treatment carries no shift) is a modelling choice that follows treatment labels.
- T6 is three fixed-effect models with normal likelihood. There is no random-effects or binary multinma comparison.
- baker2009 has no REML reference, because netmeta's REML did not converge. REML rows on zero-cell networks compare different continuity conventions.
- E4 random-effects SE is outside the gate. It carries a Kenward-Roger style term and runs 1.01 to 1.64 times the REML SE (results/descriptive_kr_se.csv).
- The tau2*I pattern fixed in core_ad and bias_adjusted remains in bayesian_bias_adjusted.py and survival_nph.py.
- Not checked: Bayesian backends, survival, HKSJ, down-weighting, exact binomial, sponsor bias, transportability, DTA, component NMA, pairwise modules, simulation claims.
- Worked example: none. No data set here has a CC BY licence read on a licence page.

## Layout
app/ engine snapshots and SOURCE_SHA256; patches/ the fixes as diffs; corpus/; R/ references and scoring; harness/ engine runners; results/, with results/prereg frozen;
expected/paper_values.json; PREREG.md; MANIFEST.sha256.
