# PREREG - P58 transport validation (written 3 Nov 2026, before any result)

Paper (plan row 58): "Transporting meta-analytic effects to a target population: standardisation, Bayesian transport and
entropy-balanced NMA" (methods paper). This file is committed before any app output or oracle value is computed. Every
change made after the first result is an amendment labelled **post hoc** (A1, A2, ...) with its reason, and both the
pre-registered and the amended counts are reported.

## Sources (pinned)

| id | source | commit | validated part |
|---|---|---|---|
| AT | allmeta `transportability/index.html` + `shared/transportability-v1.js` + `shared/ma-core.js` | 080d997494be06627abbb9a34b787bde2e2f08bc | the page's own engine, driven through its test hook `__almTransport.run()` after filling the page's text fields |
| TN | allmeta `transported-nma/index.html` + `shared/transported-nma-v1.js` + `shared/multiplicative-nma.js` + `shared/ma-core.js` | same | the page's own engine via `__almTransportedNMA.run()` |
| MTE | metaTransportEngine R package, `R/frequentist_engine.R`, `R/common.R`, `R/bayesian_engine.R`, `inst/stan/*.stan` | 07dce3aa0fe2cbfa7c46a4679958a4ca8f183101 | `fit_transport_engine()` (frequentist); `fit_bayesian_transport()` (Tier B, see below) |

Overlap note (not validated): C-Stream (eebe72da0686a72b0498b28717d59989713e3f70, published as Synthesis #17) pools study
effects that are already transported (supplied `trans.mean`/`trans.var`) with DerSimonian-Laird and decomposes tau2; it
does not compute the transport. The sources here compute it (meta-regression standardisation, a Bayesian hierarchical
regression, entropy-balancing weights for an NMA). Distinct from the MAIC paper (P35): no individual patient data and no
anchored MAIC weights per arm. TN states it is integrated from the nmatransport repository; that repository is not validated.

Pages are loaded in Node.js 24 with the page scripts executed in a vm context (UI-only scripts `../shared/toast.js` and
`../hub/shared/a11y-landmarks.js` are not loaded; they contain no engine code). MTE is sourced from its R files with
R 4.6.0 (no package install, so `rstan` is not needed for the frequentist engine).

## Comparators and versions (fail closed if different)

R 4.6.0, metafor 5.2.1, metadat 1.6.0, netmeta 3.7.0, ebal 0.2.1, jsonlite 2.0.0, ggplot2 4.0.3 (MTE builds a plot object).
Node.js 24.x. Packages from the system library or the lane-local `Rlib`.

## Tolerance

Default: |app - ref| <= 1e-9 * max(1, |ref|), all numbers on the analysis scale, plus back-transformed values where the
source reports them. Logical flags, refusals, labels and counts must be identical. Exceptions, justified in advance:

- MTE `mahalanobis_d2`: 1e-6 relative. MTE adds a documented ridge of 1e-8 * mean(diag(cov)) to the covariance before
  inverting; the reference is the exact `stats::mahalanobis()`. Flags and severity labels must still be identical.
- MTE quantities that depend on metafor's iterative REML/ML tau2: the reference calls `metafor::rma.uni()` with the same
  method and default control (MTE delegates estimation to metafor by design; the gate checks its use of metafor and its own
  arithmetic). Oracle self-check, app-independent: default-control REML tau2 within 1e-5 absolute of a tight-control fit
  (`control=list(threshold=1e-12, maxiter=10000)`), which documents metafor's own convergence accuracy.
- Paule-Mandel tau2 (AT, TN): reference = R `uniroot()` on the generalised Q equation, tol 1e-15, bracket doubled from
  [0, 1]; 1e-9 relative applies (both apps bisect to well below that). Self-check: metafor `method="PM"` within 1e-6.
- Entropy-balancing weights (TN): reference = R Newton on the convex dual iterated to |gradient| < 1e-14 (unique optimum);
  1e-9 applies. Self-check: `ebal::ebalance()` (base weights uniform, constraint.tolerance 1e-10) within 1e-6.

## Corpus (built by `R/build_corpus.R`, seed 5801, written to `corpus/corpus.json` with 17 significant digits)

### Tier A1 - AT (one modifier, standardisation by meta-regression prediction)

Effect sizes from metadat via `metafor::escalc()`; one continuous modifier; complete cases only:
dat.bcg (RR ~ ablat; RR ~ year), dat.raudenbush1985 (SMD ~ weeks), dat.bangertdrowns2004 (SMD ~ length),
dat.konstantopoulos2011 (SMD ~ year), dat.hackshaw1998 (logOR ~ year), dat.molloy2014 (ZCOR ~ meanage),
dat.laopaiboon2015 (RR ~ age), dat.crede2010 (ZCOR ~ year), dat.anand1999 (RR ~ year), dat.dorn2007 (RR ~ year),
dat.baskerville2012 (SMD from smd/se ~ duration). Seven targets per data set: the 0, 25, 50, 75, 100% quantiles (type 7)
of the modifier, min - range/2 and max + range/2 (extrapolation).
Probes: k = 3 (df = 1); k = 2 (must refuse); constant modifier (must refuse); a row with SE = 0 (the page documents that
such rows are dropped: reference drops it and k must match); a homogeneous synthetic set (tau2 = 0, floor active);
a synthetic set with large modifier values (x ~ 2000).

Quantities: k, tau2, q, df, trialMean (weighted mean of x with w = 1/(v+tau2)), slope est/se/ciLo/ciHi/t/p, atTrialMean
est/se/ciLo/ciHi, transported est/se/ciLo/ciHi, shift, sensitivity.biasToNull, sensitivity.significant, refusal.
Reference: tau2 as above; then `metafor::rma(yi, vi, mods = ~x, tau2 = <tau2>, test = "adhoc")` (Knapp-Hartung with the
max(1, .) floor, t_{k-2}) and `predict(fit, newmods = .)`; q = max(1, RSS/(k-2)); biasToNull = distance from the nearer CI
bound to 0 when the CI excludes 0, else 0 (the page's documented rule).

### Tier A2 - TN (entropy-balanced reweighting + random-effects NMA)

Networks (two-arm studies only unless stated): N1 netmeta::Senn2013 (MD; Willms1999 three-arm study removed) with
covariates year (from the study label) and `sev` (synthetic, seeded); N2 netmeta::Baker2009 (logOR via
`netmeta::pairwise`) with covariate year; N3 netmeta::Dong2013 (logOR) with synthetic covariate `age`; N4
netmeta::Dogliotti2014 (logOR) with synthetic `age`; N5 synthetic 8-study, 4-treatment network with two synthetic
covariates. Synthetic covariates are labelled as synthetic in the corpus.
Targets (convex combinations of study covariate vectors, so inside or outside the hull is known by construction):
T0 = study mean (uniform weights); T1 = (mean + study with minimum first covariate)/2; T2 = (mean + study with maximum
first covariate)/2; T3 = 0.1 mean + 0.9 study-with-maximum; T4 = study-with-maximum + 0.25 (study-with-maximum - mean)
(outside the hull). T0-T3 with higher = better; T0 and T2 also with higher = worse. Reference treatment fixed per network.
Probes: multi-arm (Senn2013 including Willms1999: the app must refuse or agree with netmeta's multi-arm model);
disconnected network (must refuse); target covariate absent from the covariate table (must refuse); one study (must refuse).

Quantities: weights, ess, essRatio, achieved, maxImbalance, converged; for the source and transported fits: tau2, Q, df,
tCrit, effects (estimate, se, ciLo, ciHi vs the reference), full league (estimate, se, ciLo, ciHi), pScore; shifts.delta;
caution. For T4 (outside the hull) only converged == false and caution == true are checked (the weights then depend on the
iteration path and have no reference).
Reference: weights as above; variance inflation v_i / (w_i / mean(w)) as documented; tau2 PM on the contrast design
(independent rows); effects, league and SEs from `netmeta::netmeta(TE, seTE, treat1, treat2, studlab, tau.preset =
sqrt(tau2), common = FALSE)`; P-scores from `netmeta::netrank()` on the same object; Q from the WLS fit at tau2;
tCrit = qt(0.975, max(1, n - p)) and CI = estimate +/- tCrit * se (the page's documented rule; netmeta itself uses z);
caution = essRatio < 0.5 or maxImbalance > 0.05 or not converged.

### Tier A3 - MTE frequentist (`fit_transport_engine`)

E1-E3: the package's example data (12 studies, moderators mean_age, female_pct, baseline_risk, followup_months; 3 targets;
log_rr; rob_col = risk_of_bias) with method REML, PM and DL. E4: dat.bcg RR ~ ablat (log_rr, REML). E5: dat.bcg RR ~ ablat +
year. E6: dat.raudenbush1985 ~ weeks (identity). E7: dat.konstantopoulos2011 ~ year. E8: dat.hackshaw1998 ~ year (log_or).
E9: dat.molloy2014 ZCOR ~ meanage. E10: dat.bangertdrowns2004 ~ length + grade (complete cases). Targets for E4-E10: the
25/50/75% quantiles of every moderator and an outside target (max + range/4 of every moderator).
Probe: dat.bangertdrowns2004 with its missing moderator values left in (the engine must refuse, or give results equal to
the complete-case analysis).

Quantities: pooled_mean; tau2 baseline and transport; coefficients estimate/se/lci/uci; target transported_mean, lci, uci,
lpi, upi (and *_bt when the scale is a log ratio), delta_vs_pooled; overlap checks (study_min, study_max, outside_support,
distance_to_support); extrapolation (mahalanobis_d2, extrapolation_flag, extrapolation_severity); transport gaps
(predicted_study_effect, transport_gap); leave-one-out detail estimates and summary (max/median abs delta, fits_failed);
r2_meta; bias-sensitivity transported_mean/lci/uci and studies_remaining.
Reference: fresh `metafor::rma.uni()` fits; `predict.rma(newmods = .)` for mean, CI and PI (z-based, qnorm(0.975), as the
fitted model's test = "z"); coefficient CIs = metafor `ci.lb/ci.ub`; r2_meta = metafor's `R2`/100 of the transport fit
(metafor truncates at 0); exact Mahalanobis; qchisq thresholds.

### Tier B - MTE Bayesian (`fit_bayesian_transport`, Stan)

Reference (deterministic): the Stan model integrated analytically over beta0, beta (Gaussian given tau) and numerically
over tau (half-normal(0, 0.5) prior; adaptive grid until two successive refinements agree to 1e-9), giving the posterior
mean and 2.5/97.5% quantiles of theta_T and theta_T_pred. Criterion: |MCMC - reference| <= 4 Monte Carlo SE (MCSE from
rstan's effective sample size), Rhat < 1.01, no divergences; 4 chains, 2000 iterations, seed 1234 (package defaults) on
E1 and E4. This tier needs a C++ toolchain to compile Stan models. If none is available without a download beyond CRAN
packages, Tier B is reported as NOT RUN (not as a pass) and becomes a decision.

## Hypotheses from reading the code before any run (to be confirmed or refuted)

H1 MTE uses 1.96 in place of qnorm(0.975) for target CIs/PIs and coefficient CIs. H2 TN computes P-scores with the
Abramowitz-Stegun 7.1.26 normal CDF (error up to ~1.5e-7). H3 TN treats the contrasts of a multi-arm study as independent
and neither refuses nor models the correlation. H4 AT's local Student-t CDF (slope p-value) stops its continued fraction at
3e-7. H5 MTE's r2_meta can be negative (no truncation). These are listed so that they cannot be added after the fact; a
hypothesis that does not show up as a failing check is reported as refuted.

## Gate

For each tier, count checks passed / total for the original sources and for the corrected sources. GATE PASS only if every
check of the corrected sources passes, every oracle self-check passes, and every planted defect is rejected. A count that is
not N/N is reported as such and never called a pass.

Planted defects (each must add failing checks to the corrected capture): P1 AT transported.est of the first non-refused
configuration x (1 + 1e-8); P2 TN one configuration dropped from the capture; P3 MTE first target lci x (1 + 1e-8);
P4 TN first transported weight x (1 + 1e-8).

Corrections: failing regression test first, root cause, one fix per defect, committed on local branches
`f1000/p58-transport` (allmeta and metaTransportEngine clones). Nothing is pushed.

Fresh copy: `validate.R` is re-run from a `git archive` copy made outside the lane; the copy's commit sha is written into
the copy (file COMMIT) and printed in the log.

Worked example: only from a data set whose CC BY (or equivalent open) licence has been read on the source's licence page;
otherwise none, and that is reported. Corpus data sets above are test inputs for numerical agreement, not worked examples.

## Amendments

A1 (3 Nov 2026, before any result): dat.laopaiboon2015 removed from Tier A1. Its `age` column is categorical
("adults"/"children"), not a continuous modifier; found while building the corpus, before any app or reference value was
computed. Tier A1 therefore has 11 data sets (77 data configurations) plus the 6 probes.

A2 (3 Nov 2026, after the app captures existed but before any check was scored; post hoc with respect to the oracle):
the first oracle run stopped because `netmeta()` could not invert the transported network of at least one configuration
(near-zero entropy-balancing weights inflate a study's variance by up to ~1e20; `solve()` reported reciprocal condition
number 3.6e-18). Change: where netmeta errors, the reference for that fit is the closed-form WLS (same documented variance
inflation, equilibrated inverse without the condition-number stop), P-scores from the same pnorm formula; the reference
records which source was used (`reference_source`). The WLS inverse in the oracle now also uses the equilibrated inverse.
Tolerances unchanged.

A3 (3 Nov 2026, same stage as A2, before any check was scored): the oracle then stopped with an exactly singular
transported design: an entropy-balancing weight underflows to 0, so under the documented inflation v_i / (w_i / mean(w))
the study's variance is infinite and an edge it alone supplies carries no information. Change: if the transported fit is
not estimable under the documented inflation, the reference records `not_estimable` (with the zero-weight studies); the
check is "app refuses the configuration (transported fit not estimable)". If the app does not refuse, that check fails and
its weights, diagnostics and source fit are still checked; its transported numbers have no reference and are not checked.

A4 (3 Nov 2026, same stage, before any check was scored): the corpus named the N4 (Dogliotti2014) reference treatment
"VKA"; the data set's label is "VKAs", so the oracle design had an empty column. Corrected to "VKAs", and the corpus builder
now stops if a reference treatment is not in its network. Corpus rebuilt and both page captures re-run.

### Results of run 1 (commit 488c9e3, all amendments above made before any check was scored)

Original sources: A1-AT 1755/1784, A2-TN 11898/12440, A3-MTE 1873/2054, all 15526/16278. Oracle self-checks 233/289.
Correction to A2: its stated cause was wrong. The singular netmeta fit came from the "VKA" naming error fixed in A4, not
from near-zero weights; the A2 fallback is kept and every use of it is recorded in `refs/oracle.json` (`reference_source`).

A5 (post hoc, after run 1): the TN self-check "metafor PM tau2 within 1e-6 of uniroot PM" failed 44/59. On N1 (source
fit) `rma(method = "PM", intercept = FALSE)` with the contrast design returned tau2 = 0.2052, at which the generalised Q is
9.81, not df = 16; the uniroot value 0.1111 gives Q = 16 exactly and equals the app's tau2. The reason for metafor's value
was not determined. The self-check is replaced by a direct check of the pre-registered equation: Q(tau2) = df to 1e-9
relative (or tau2 = 0 with Q(0) <= df). Reference values are unchanged.

A6 (post hoc, after run 1): the TN self-check against `ebal::ebalance()` failed 11/30; ebal reported converged = FALSE
(maximum moment gap 1.1 on N1 T2, covariate year ~ 2000). ebal is now given covariates centred at the target and divided by
their SD; the weights are invariant to this transformation. Reference values are unchanged.

A7 (post hoc, after run 1): the MTE self-check "default control within 1e-5 of tight control" failed 1/22 (E_example_PM
transport fit: 0.013954 vs 0.013977). For method = "PM" metafor's default is uniroot with tol = .Machine$double.eps^0.25
(1.22e-4); the bound for PM is set to that documented value. Reference values are unchanged (the reference uses
metafor's default control, as MTE does), so MTE's PM tau2 is accurate only to about 1e-4; this is reported as a limit.

### Results of run 2 (corrected sources, before A8)

Corrected sources, scored as pre-registered: A1-AT 1784/1784, A2-TN 12430/12435, A3-MTE 3475/3475, all 17689/17694.
Oracle self-checks (after A5-A7) 289/289. Planted P1-P3 rejected; P4 NOT REJECTED. The A3-MTE denominator differs from the
original (2054) because five original configurations stopped with an error (duplicate study labels) and were scored as one
refusal check each. The five TN failures are the outside-hull targets T4: after the variance-inflation correction the
corrected page refuses them (all but one weight underflow to 0, so the transported network is not estimable) instead of
returning a transported league with converged = false.

A8 (post hoc, after run 2):
(a) Outside-hull targets: a refusal whose message states that entropy balancing did not converge is accepted in place of the
pre-registered "converged = false and caution = true" (an un-estimable transported league is not a result; this matches the
rule of A3). The page's message was made explicit for this case (allmeta commit 4cc2dcf, test first). Counts are reported
both ways: `validate.R` scores every capture as pre-registered (`results/*-prereg.csv`) and as amended.
(b) Planted defect P4 (first transport weight x (1 + 1e-8)) targets N1_senn@T0, whose weights are uniform (1/24 = 0.042);
the change, 4.2e-10, is below the pre-registered tolerance of 1e-9 x max(1, |ref|), so P4 cannot be rejected by design; it
stays reported as NOT REJECTED. A first replacement, "largest weight of the same configuration x (1 + 1e-8)", was also not
rejected (the same uniform weights; run 3, not committed as a result). The required replacement P4b is the largest weight
over all converged TN configurations x (1 + 1e-8). Consequence for the paper: on the weights, the gate detects relative
errors of 1e-8 only for weights above 0.1; smaller weights are checked to 1e-9 absolute.
