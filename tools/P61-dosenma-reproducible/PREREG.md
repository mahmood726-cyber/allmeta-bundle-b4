# PREREG - paper 61 (dose-response network meta-analysis web page) - written 2026-11-03, BEFORE any result

No app-versus-R comparison has been run when this file is committed. The harness has not yet been run on any
corpus configuration. Any change after this commit is logged below as an amendment (A1, A2, ...), labelled
**before any result** or **post hoc**, and both the pre-registered and the amended results are reported.

## Sources (pinned)
- `mahmood726-cyber/nma-dose-response-app` commit `9a052b4d13682f6fabb04cd595aabbfe332e15e1` (validated web page:
  `index.html`, `app.js`, `js/utils/exports.js`; the engine code is in `app.js`).
- `mahmood726-cyber/nma-dose-response-studio` commit `4c5ae60a5efb015776319a477720c89bb2a413ad`. Its `app.js`,
  `index.html`, `paper/F1000_Software_Tool_Article.md` and `tests/bench/benchmark.R` are byte-identical to the app
  repository (SHA-256 in `app/SOURCE_SHA256`); the studio repository contains no executable test file, only
  `tests/comprehensive_test_results_v2.json` and `tests/bench/`. The two repositories are therefore treated as ONE web
  page; the "merge" asked for by the plan is a merge of documentation, not of code.
- Claims under test, quoted from the repositories: studio README "79/79 tests PASS against R metafor, netmeta, and
  dosresmeta"; app README "Heterogeneity Estimation: ... REML (default) ...", "validated to match R packages like
  metafor, netmeta, and dosresmeta"; app paper "All 79 comprehensive integration tests passed" and "An additional 28
  unit tests ... All 28 tests pass".

## Scope of the gate ("the dose-response NMA engine")
The page's main analysis (`updateAnalysis` in `app.js`): `parseCSV` -> `prepareData` (arm weight 1/se^2, divided by
the number of arms in the study when "Multi-arm adjust" is on, the default) -> `fitNetwork` (3 alternating sweeps of
(i) a separate dose-response curve per treatment fitted by weighted least squares to effect minus study offset and
(ii) study offsets = weighted mean residual per study; per-treatment tau^2 in random-effects mode) -> `computeStats`
(per treatment, `target` = its curve at the target dose minus the reference curve at the target dose).

The page is driven in Node.js as a user drives it: the CSV text is put into `#csvInput`, the controls (`#modelSelect`,
`#baselineToggle`, `#randomEffectsToggle`, `#tau2Method`, `#multiArmToggle`, `#referenceSelect`, `#targetDose`) are
set, and the click listener that the page registered on `#parseCsv` is called. The harness appends ONE line inside the
app's closure, `window.__p61 = { state, fitModel, predictModel };`, so that `state` (the page's own results object) can
be read; no engine line is changed. All other page scripts are loaded as the page loads them; the two CDN libraries
(chart.js, docx) are replaced by inert stubs (drawing and export only; recorded in README).

Out of scope of the gate (listed in README as NOT CHECKED, with reasons): every Bayesian/MCMC component (MBNMAdose needs
JAGS, which is not installed and may not be installed in this lane; the page's own Bayesian classes use a simplified
sampler); the bootstrap (SUCRA, P(best), target CIs: Monte Carlo with no external reference for this estimand);
random-effects target values and study offsets (no external estimand: offsets use fixed-effect weights while curves use
random-effects weights, so no single objective is optimised); node-splitting, loop and design-by-treatment inconsistency
(arms of multi-arm studies are treated as independent; no R package computes this estimand); the selection-bias (Copas)
adjustment; covariate adjustment; the pairwise meta-analysis, publication-bias, DTA, IPD, survival and "advanced"
classes (claims for them are to be removed from the paper, not validated here); the page's "prediction interval"
(critical value 1.959964 and no estimation-uncertainty term: not a prediction interval in the Cochrane sense, which
uses t_{k-1} and includes the SE; reported as a finding, not as a check).

## Oracles
- **O1 (base R `lm.wfit`, QR)**: the joint weighted least-squares solution of the model the page iterates towards:
  effect_ik = offset_i + f_t(dose_ik) over all rows whose treatment the page fits; weights = the page's arm weights;
  f_t = the page's basis for treatment t (log-linear: [1 if free baseline] + log(dose + shift_t), shift_t = half the
  smallest positive dose of t, or 1 if t has none; RCS: the page's knots, Harrell unnormalised truncated-power basis,
  intercept if free baseline; FP: the powers the page finally selected for t, x = dose + shift_t, power 0 -> log x,
  repeated power -> x^p log x, intercept if free baseline). Fitted values are unique even if the design is rank
  deficient. A target is compared only if it is estimable (contrast vector in the row space of the design, to 1e-8);
  non-estimable targets that the page nevertheless reports are counted and listed separately (not in the gate).
- **O2 (netmeta 3.7-0, common effect)**: dose-split networks (node = agent@dose; every dose-0 arm = Placebo). Contrasts
  from every pair of arms in a study (TE = y_a - y_b, seTE = sqrt(se_a^2 + se_b^2)); `netmeta(..., common = TRUE,
  random = FALSE, reference.group = "Placebo")`; quantity = TE.common[node, "Placebo"]. Network = rows of nodes with
  >= 2 arms in the data set (the page's minimum of 2 points per treatment), restricted to the component connected to
  Placebo; studies left with < 2 arms are dropped; studies with two arms of the same node are dropped. Page side: the
  same rows as CSV (treatment = node), model log-linear, free baseline off, fixed effect, multi-arm adjust off; page
  value = curve of the node at its own dose minus the Placebo curve at dose 0 (from `state.fits`, evaluated with the
  page's own `predictModel`).
- **O3 (metafor 5.2-1, `rma(yi, vi, mods = X, intercept = FALSE, method = M)`)**: per treatment, the residual
  heterogeneity the page reports in random-effects mode (`state.tau2ByTreatment`), with yi = effect - studyOffset (the
  page's final offsets), vi = 1/(page arm weight), X = the O1 basis, p = rank(X) (zero columns dropped). Option mapping:
  `dl`->DL, `reml`->REML, `pm`->PM, `sj`->SJ, `eb`->EB; iterative methods with `control = list(threshold = 1e-12,
  maxiter = 10000)`. When X has rank 0 (for example the placebo group under log-linear without free baseline, whose
  basis is identically 0) the reference is the R closed form of the same estimator with no fixed effects (labelled
  "R closed form", not metafor). When k <= p the reference value is 0.
- **O4 (R `optim`, multi-start L-BFGS-B, 200 seeded starts)**: for Emax and sigmoid Emax (Hill), the minimum weighted SSE
  over the page's own search region for each treatment's final input points (effect - final offset, final weights):
  Emax: e0 fixed at 0 unless free baseline (then in [min - R, max + R]), emax in [-2R, 3R], ed50 in [0.01 m+, 5 D]
  (R = effect range, m+ = smallest positive dose, D = largest dose); Hill: hill in [0.4, 5.5], ed50 in
  [10^logMin, 10^logMax] as defined in `fitHill`, emax free, e0 free or 0. The page passes if its SSE
  <= R SSE x (1 + 1e-6) + 1e-12 (a lower SSE outside the region also passes).
- **O5 (self-consistency)**: the same CSV and settings run twice in succession must give identical `state.lastStats`
  and `state.fits` (exact equality). A property of the page, not an external oracle; in the gate because the README
  claims reproducible results from a seeded generator.

## Corpus (fixed now)
- **C1** the page's built-in `SAMPLE_CSV` (4 studies).
- **C2** MBNMAdose 0.5.1 data sets (CRAN, GPL-3): `alog_pcfb`, `gout`, `osteopain` (continuous: effect = y, se as given)
  and `psoriasis75`, `ssri`, `triptans` (binary: effect = log odds of r/n, se = sqrt(1/r + 1/(n - r)), 0.5 added to r
  and n - r only when r = 0 or r = n). Every arm with dose 0 is relabelled treatment "Placebo"; other arms keep their
  agent name; study = studyID.
- **C3** probes: (a) two agents, one observed at a single dose only; (b) one study disconnected from Placebo; (c) an
  agent with exactly 2 distinct doses (RCS must not be fitted for it); (d) identical se in all arms.
- Target dose per data set = median of the positive doses of all arms (R `median`); reference = Placebo.

## Configurations and quantities (gate)
Agent-level runs: every data set x model {log_linear, rcs, fp, emax, hill} x free baseline {off, on} x mode {fixed
effect, RE dl, RE reml, RE pm, RE sj, RE eb} x multi-arm adjust {on (page default), off}.
- Q0 (linear models, fixed effect): the set of treatments the page fits equals the set implied by the page's rule
  (>= 2 rows; RCS >= 3 distinct knots; FP at least one non-singular candidate). 1 check per run.
- Q1 (O1; linear models, fixed effect): every row's fitted value (offset + curve) and every estimable target value.
- Q3 (O3; linear models, the 5 random-effects options): tau^2 of every fitted treatment.
- Q4 (O4; emax and hill, every mode): SSE of every fitted treatment.
- Q5 (O5; every run): 1 identity check per run.
Dose-split runs, every C1/C2 data set, multi-arm adjust off (gate):
- Q2 (O2): every node in the Placebo component.
Dose-split runs with multi-arm adjust ON (the page default) are run and reported as a DESCRIPTIVE deviation table, not
in the gate: dividing arm weights by the number of arms has no counterpart in an arm-based model and no external
estimand exists.

## Tolerances
- Q0 exact set equality. Q1, Q2: |app - R| <= 1e-9 x max(1, |R|). Q3 DL and SJ (closed forms): 1e-9 x max(1, |R|);
  Q3 REML, PM, EB (iterative in both programs): 1e-7 x max(1, |R|), justified by the R threshold 1e-12 on tau^2 changes
  and the page's own bisection. Q4 as stated in O4. Q5 exact.
- R oracle self-checks (app-independent, in the gate): (i) O1 fitted values equal `lm()` with the formula interface on 3
  configurations; (ii) O3 DL equals (RSS - (k - p))/tr(P) computed by hand; (iii) O2 on a two-arm-only network equals
  inverse-variance pooling of the direct contrasts.

## Planted defects (each must make the gate FAIL on the corrected capture)
- P1 one Q1 target value multiplied by (1 + 1e-8) (10x the tolerance).
- P2 one configuration dropped from the capture.
- P3 one Q3 REML tau^2 multiplied by (1 + 1e-6) (10x the tolerance).

## Reporting
- Original-page and corrected-page counts are both reported as passed/total, overall and per quantity; a result that is
  not N/N is reported as a failure with exact counts. Corrections are made on the local branch `f1000/p61-dosenma` of a
  fresh clone, each with a failing test first; the gate is then re-run on the corrected page. No amendment changes a
  tolerance after results.
- The "79/79" claim is re-run, not quoted. The original `comprehensive_feature_test_v2.py` needs Selenium, which is not
  installed and may not be downloaded here; its 79 assertions (the same JavaScript expressions, the same XPath tab
  clicks, the same sample-data step, the same button, canvas and console checks) are re-executed in headless Microsoft
  Edge through the DevTools protocol by `harness/test79_cdp.cjs`. Each assertion is classified (existence / runs without
  error / numeric versus a constant / numeric versus R) so that the phrase "against R metafor, netmeta, and dosresmeta"
  can be judged.
- Existing suites: `node node_test.js` (dependency-free; claimed 28/28) is re-run. The Jest suites under `src/` (74
  test()/it() calls) need `npm install`, a download not permitted in this lane: NOT RE-RUN.
- Worked example: only from a data set whose open licence is read on the licence page and recorded; otherwise none.
- Overlap: P2 (pairwise dose-response, dosresmeta) and P4 (contrast-based NMA, netmeta) validate other estimands. This
  paper's estimand is the page's arm-based dose-response network model (study offsets + per-treatment dose curves);
  netmeta is used here only as the oracle for the dose-split special case (O2).

## Amendments

### A1 (2026-11-03, before any result) - precise definitions written while building the harness
- Q4: the page value is the SSE returned by the page's own `fitModel(points, model)` called on each treatment's final
  points (value = effect - final study offset, weight = final weight), i.e. the page's optimiser and R `optim` see the
  same input. The page's displayed fit was computed on the previous sweep's points, so its own `sse` field is not
  comparable to a minimum over the final points.
- Q5: the two clicks are made in a freshly loaded page with no other action in between; the Q4 `fitModel` calls are
  made after the second click so that they cannot affect Q5. The first click's state is the captured result.
- One page load per run (a user opening the page and running that analysis).
- O1 basis inputs: shift_t and RCS knots are derived in R by the page's documented rules (shift = half the smallest
  positive dose, else 1; knots at sorted-dose positions floor(q (n - 1)) for q = .1,.5,.9 (3 knots) or
  .05,.35,.65,.95 (4 knots), duplicates removed) and must equal the page's; FP powers are taken from the page.

### A2 (2026-11-03, before any result) - planted-defect targets
- P1 perturbs the gated Q1 target with the largest |R reference| and P3 the gated Q3 REML tau^2 with the largest
  |R reference|, so that the relative perturbation exceeds the tolerance (which is relative to max(1, |R|)); P2 drops the
  run that contains the P1 target. Planted defects are applied to the corrected capture (to the original capture only
  while no corrected capture exists).

### A3 (2026-11-03, before any app-versus-R result) - RCS reference basis and an extra self-check
While testing the R oracle on the corpus (no app output involved), the first draft of the R basis had copied the
page's loop `for (j = 1; j < k - 1; j++)` over 0-based knots. That loop skips the first knot and its last term uses
knot K-1, for which the Harrell term is identically zero. The R reference now uses Harrell's definition (one term for
each of knots 1..K-2), and a self-check compares it with `Hmisc::rcspline.eval(x, knots, inclx = TRUE, norm = 0)`
(Hmisc 5.3-0, CRAN, lane Rlib) on 3 knot sets. Prediction recorded now, before running the page: because the page's
last spline column is identically zero, its weighted normal equations are singular and `fitRcs` returns no fit, so Q0
is expected to fail for every RCS run in which R fits at least one treatment.

### A4 (2026-11-03, POST HOC, after the first scoring of the original page) - script corrections
The first scoring run (original page only, 2,503 of 12,132 gated checks passed; kept in `results/pre-A4/`) exposed
two script faults, corrected here. Neither changes a tolerance, a quantity or the corpus.
- O4: for a treatment whose doses are all 0 (Placebo) the page's own ed50 bounds are inverted (upper = 5 x max dose = 0)
  and R `optim` returned 0 instead of an error. Both curves are constant there, so the reference is now the closed form
  (weighted sum of squares about the weighted mean with free baseline, about 0 without). This affects only Placebo Q4
  checks.
- `o1_joint` stopped the run when R fits no treatment in a run (RCS runs in which no treatment has 3 distinct knots);
  such runs now contribute no Q1 checks (Q0 still checks them). The descriptive multi-arm table skipped data sets with an
  empty dose-split network for the same reason.
- `harness/run_app.cjs` now calls the garbage collector between runs when Node is started with `--expose-gc` (the first
  capture peaked at 3.1 GB); this changes memory use only.

### A5 (2026-11-03, POST HOC) - the R side reads the exact values the page received
`corpus.json` stores each data set twice: as the CSV text given to the page (17 significant digits) and as JSON rows,
which `jsonlite::toJSON(digits = NA)` writes with 15 significant digits. The R side used the JSON rows, so its exact
row matching (study, treatment, dose, effect) failed for every row whose effect needs more than 15 digits (all logit
data sets and gout): 3,392 Q1 checks were scored "row not matched" and 1,190 to 1,310 Q3 checks "treatment not fitted by
page" for this reason only. `ds_df()` now parses the CSV text. In O3, numerically dependent columns are removed with
R `qr()` pivoting (metafor refuses rank-deficient designs).

### A6 (2026-11-03, POST HOC) - O3 for designs without a constant column
metafor 5.2-1 `rma.uni` computes the residual statistic on the mean-centred response
(`ymci <- scale(yi, center = TRUE, scale = FALSE)`) also when `intercept = FALSE` and no column of the design is constant;
for such designs its QE differs from the weighted residual sum of squares of the same fit (in the corpus, alog_pcfb
RCS without free baseline: QE 33.27 against 18.40 from `lm.wfit`; a synthetic demonstration is
`R/a6_metafor_centring.R`, output in `results/a6_metafor_centring.txt`). With free baseline off, the page's
log-linear, RCS and FP designs have no constant column. For these designs the O3 reference is now R code of the
textbook generalised estimators on the uncentred response with a QR projection (`tau2_qr`: DL and SJ closed forms, PM/EB
root of y'P y = k - p, REML root of the score); metafor remains the reference whenever the design contains a constant.
A self-check shows `tau2_qr` equals metafor (with `tol = 1e-15`; the default uniroot tolerance of metafor's PM is
1.2e-4) on 15 designs with a constant. The pre-registered metafor-everywhere scoring is still computed and reported
(`results/prereg-O3/`). Decision for the author: whether this metafor behaviour should be reported to its maintainer.

### A7 (2026-11-03, POST HOC) - planted-defect rejection rule
The rule "more failing checks than the unperturbed capture" did not reject P2 (one configuration dropped) while the
corrected capture still had failures: dropping a run removes that run's failing checks and adds one "run missing"
failure (5,068 against 5,069 failing checks). A planted defect is now rejected when at least one gated check fails that
did not fail on the unperturbed capture (here the "run present" check). The pre-A7 outcome is reported with the
pre-A7 counts.

### A8 (2026-11-03, POST HOC) - O3 when metafor refuses
On some FP and RCS designs metafor stops ("Model matrix not of full rank", from its eigenvalue check of X'X, or "Fisher
scoring algorithm did not converge") although R `qr()` finds full rank. Such checks had no reference and were scored as
failures. The reference is now `tau2_qr` (labelled in the `note` column of the check tables). The scoring before this
amendment is in `results/pre-A8/`: original 3,401 of 12,132, corrected 12,028 of 12,132, planted 3 of 3.

### A9 (2026-11-04, POST HOC) - harness notes, no effect on any value
`harness/page.cjs` waits for page start-up by time as well as by event-loop turns (one capture stopped on a slow start);
`o4_min` is memoised (speed only). The first 79-test re-run served the page from `app/original`, which lacks `src/`;
it is replaced by a run served from the full clone at the pinned commit (both 78 of 79). The first original capture was
overwritten by a re-capture with `--expose-gc`; their scores agree on every quantity not touched by A4.
