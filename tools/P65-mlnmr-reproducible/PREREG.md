# PREREG: P65 ML-NMR and design-stratified bias adjustment, parity evidence

Date 4 Nov 2026. Committed before any engine value was computed on this corpus.

## What was done before this commit (disclosed)
- Both repositories were read. Two defects and one design limit below are predicted from reading the code, so the tiers that
  expose them are not blind.
- R package install, a toy multinma fit and the R reference scripts were run to debug them. They were also run once with the
  engine harness on non-corpus seeds (15xx/16xx), and only crashes and the refusal list were read; no engine value was compared
  with any reference. Those files are outside this archive.
- Corpus edits made during that debugging, all before any comparison: social_anxiety dropped (reference arm has no y/se);
  smoking kept out of T3 (zero cell, where the two engines use different continuity rules by design);
  baker2009 has no REML keys because netmeta's REML did not converge on it; pairwise() is called with allstudies = TRUE so that
  double-zero contrasts are kept, matching the engines' study-level 0.5 rule.

## Engines under test (Python, no browser engine exists in either repository)
Pinned: advanced-nma-pooling b8e2e246faed0080ec02651b44872c46199d3059, bias-adjusted-nma-adv 7254ecf429b47691a9d0a42a1a2204b79e522263.
- E1 nma_pool ADNMAPooler (contrast NMA). E2 nma_pool BiasAdjustedNMAPooler. E3 nma_pool MLNMRPooler.
- E4 bias_nma_adv AdvancedBiasAdjustedNMAPooler with hksj=False, down_weight=False, exact_binomial=False.
- E5 bias_nma_adv fit_multiarm_gls, given exactly the contrasts netmeta receives.

## Corpus (22 networks, corpus/networks.json, rebuilt by R/build_corpus.R and hash-checked)
- Real, from the R packages' own data, as numeric inputs only: parkinsons, smoking, thrombolytics, diabetes, statins (multinma);
  Dong2013, Gurusamy2011, Baker2009 (netmeta).
- Synthetic, seeded: syn1-syn8 (mixed RCT/NRS, 2- and 3-arm, continuous and binary); ml1-ml3 (IPD plus AgD), ag1-ag3 (AgD only;
  ag3 has equal covariate means across arms within each study).
- T3 labels on parkinsons and diabetes are pseudo-labels (every third study "nrs"), a test input and not a real design.

## Tiers, references and tolerances
Tolerance is on |engine - reference| and, unless stated, relative to max(1,|reference|).
| Tier | N | Engines | Reference | Tolerance | Reason |
|---|---|---|---|---|---|
| T1 common-effect NMA | 402 | E1 E4 E5 | netmeta 3.7-0 common | 1e-9 | closed form |
| T2 RE, gDL | 150 | E5 | netmeta method.tau="DL" | 1e-9 | closed form |
| T2 RE, REML | 210 | E1 (effect, se, tau), E4 (effect, tau) | netmeta method.tau="REML" | 1e-4 | iterative; E1 grid search stops at bracket 1e-4, E4 bounded search xatol about 1e-5 |
| T3 bias model | 698 | E2 E4 | closed form in R/oracle.R, sd 0.25 and 1, fixed and REML | 1e-9 fixed, 1e-4 REML | written from the stated model |
| T3x external | 302 | E2 E4 | metafor rma.mv at bias prior sd 1e4 | 1e-5 fixed, 1e-4 REML | flat prior limit and iterative |
| T4 metamorphic | 1230 | E1 E2 E4 | the engine's own base fit, target difference 0 | 1e-9 fixed, 1e-4 REML, absolute | arm-id reversal, study relabel and reorder, reference change |
| T5 ML model | 70 | E3 | closed-form full-likelihood normal model with study intercepts | 1e-9 on ag1-ag3; a tenth of the reference SE, absolute, on ml1-ml3 | engine calls itself an approximation, so a lenient bar is set |
| T6o reference standing | 28 | none | netmeta or closed form vs multinma posterior | as T6 rule | checks that the deterministic reference stands for multinma |
| T6e engine vs multinma | 28 | E1 (parkinsons), E3 (ml1, ml2) | multinma 0.9.1 posterior | as T6 rule | stochastic |

Total N = 3,118. E4 random-effects SE is outside the gate because it carries a Kenward-Roger style term with no matching reference; it
is reported descriptively as a ratio (results/descriptive_kr_se.csv). An engine refusal or a missing row counts as a FAIL.

### Stochastic rule (T6), fixed before any Stan run on the corpus
- multinma fixed-effect fits, normal likelihood, identity link, priors N(0,100) on intercepts, treatment effects and regression terms,
  half-N(10) on the residual SD; 4 chains, 2000 iterations, 1000 warmup, seed 20261104; n_int 32 for ml1, ml2.
- Usable only if Rhat <= 1.01, bulk and tail ESS >= 400, zero divergences for every d and beta. One escalation to 4000/2000 is allowed;
  otherwise the case is reported NOT USABLE and validate.R does not reproduce.
- Mean tolerance: 4 x MCSE + 2% of posterior SD, MCSE = SD/sqrt(bulk ESS). The 2% covers the prior and sigma uncertainty.
- SD tolerance: 5% of posterior SD + 4 x SD/sqrt(2 x bulk ESS). The 5% covers posterior SD vs a plug-in SE at these sample sizes.

## Predictions
- D1: E1 and E2 use tau2*I on multi-arm contrast rows where tau2/2 off-diagonals are needed (E4 and E5 already have them). Expected T2/T3/T4
  failures on networks with multi-arm studies under REML.
- D2: E2 and E4 add the design shift as +1 on the row "non-baseline arm minus lowest arm id", so the sign follows arm labels. Expected T4
  arm-reversal failures for E2 and E4 on networks with NRS rows.
- L1: E3 collapses IPD to arm means and fits contrasts, so within-trial covariate information is not used. Expected T5 and T6e failures on
  ml1-ml3, and refusal on ag3. No fix is planned: it is the architecture, and the point of the plan row is to state where it does not match.
- E4 on gurusamy2011 and other zero-cell data uses Sweeting's adaptive correction, netmeta does not. T1/T2 failures there are a stated
  convention difference, not a defect.

## Fixes (pre-specified)
- F1 for D1: apply tau2/2 off-diagonals in nma_pool core_ad and bias_adjusted.
- F2 for D2: code the design shift by treatment, not by arm id: s = 0 for the arm with the lowest-sorted treatment in the study and 1 for others,
  row value s(plus) - s(minus). In corpus networks arm ids follow treatment order, so T3 keys are unaffected.
- Anything else changed after results is an amendment labelled post hoc below (A1, A2, ...), and both counts are reported.
- If fixes follow failures on this corpus, the fixed count is corpus-fitted and is reported as such.

## Planted defects (validate.R, all must lower the pass count)
- PD1 one T1 engine value moved by 10 times its tolerance. PD2 one configuration dropped (E5, syn2, T1).
- PD3 engine-level: E4 random-effects block made diagonal. PD4 engine-level: E2 design column sign reversed.
- PD5 one T6e value moved by 2 times its tolerance.

## Worked example
None planned. The packages' data are GPL package data or simulated, not data with a CC BY licence read on a licence page.


Note, not an amendment: the run of 4 Nov was stopped by the coordinator during the oracle stage, before any engine ran
(results held four partial reference pairwise files and no engine or checks file). Resumed 7 Nov with the same scripts,
library and corpus. corpus/networks.json is committed here, before any engine value on it, sha256 22E531CA...B617E.
## Amendments
A1 (technical, made before any engine result). validate.R called the harness with `python -I`, which also hides the user site
holding numpy on this machine, so the 7 Nov run stopped at `import numpy` before any engine ran. Confirmed by hand: `python -I` fails,
`python -P` imports numpy 2.4.4 and scipy 1.17.1 from the user site. Changed to `-P`, which keeps the script directory off sys.path.
Same issue as the P64 archive, amendment A1b there. The earlier smoke run called plain `python`, so it did not show this.
The multinma references of 7 Nov are reused, not refitted: results/multinma.csv and results/oracle.csv are committed here, on the same
corpus hash, with max Rhat 1.0032, min bulk ESS 760, min tail ESS 1226, 0 divergences, all at 2000 iterations with no escalation.

A2 (post hoc, after the first engine result). Reference for T2 REML. The pre-registered call gave netmeta TE and seTE only, and in that mode netmeta's
REML uses a diagonal V (netmeta source: `else V <- dat.tau$seTE^2`), dropping the multi-arm sampling covariance. That is my calling error, not a netmeta
defect. Found because E4 passed every T3 and T3x REML row (including metafor rma.mv) yet failed T2. The call now passes the pairwise object, so netmeta builds V
with calcV. Frozen pre-registered references stay in results/prereg and are scored as well.

A3 (post hoc, after the first engine result). Reference for T6 on ml1 and ml2. T6o failed on 7 of 20 ML-NMR rows. Hypothesis: with n_int 32 the quadrature
points of N(0,1) have mean -0.052 and SD 0.952, not 0 and 1, which shifts each aggregate covariate mean by about 0.05 SD and, with interactions near 1,
moves d by about 0.05. n_int raised to 1024 (mean -0.003, SD 0.998) and multinma re-run with the same seed and rules. This changes no engine.

Fixes F1 and F2 were applied as pre-specified, after the first result, on the same corpus, so the fixed counts are corpus-fitted.

A2 and A3 outcome. Both hypotheses held: with the references corrected, T6o is 28/28 and fixed E1 is 135/135 on T2. A file sync on 7 Nov overwrote PREREG.md and validate.R (commit 315fba0); the text and python -P were restored in 18e98cb, and multinma was refitted once at that point at n_int 1024 under the same seed and rules. Run order for the amended counts is in the git log.

Fresh copy, 7 Nov: git archive of d2c9a14 extracted outside the lane, multinma refitted (P65_STAN=1), every recorded count reproduced. Log: results/fresh_copy_log.txt.
