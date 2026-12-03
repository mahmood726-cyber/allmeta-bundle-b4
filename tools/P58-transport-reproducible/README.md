# transport-reproducible

Validation archive for three sources that transport a meta-analytic effect to a target population (P58):

- **AT** - allmeta `transportability/` web page (commit 080d997494be06627abbb9a34b787bde2e2f08bc): random-effects
  meta-regression on one effect modifier (Paule-Mandel tau2, Knapp-Hartung t(k-2) with the max(1, .) floor), the effect
  predicted at the target's modifier value, and an unmeasured-modifier sensitivity. Engine `shared/transportability-v1.js`
  (+ `shared/ma-core.js`), driven through the page's own fields and test hook.
- **TN** - allmeta `transported-nma/` web page (same commit): entropy-balancing weights that make the studies' weighted
  covariate means equal a target profile, variance inflation by weight, random-effects NMA (Paule-Mandel tau2) for the source
  and the target, league tables and P-scores. Engine `shared/transported-nma-v1.js` (+ `shared/multiplicative-nma.js`,
  `shared/ma-core.js`).
- **MTE** - metaTransportEngine R package (commit 07dce3aa0fe2cbfa7c46a4679958a4ca8f183101): `fit_transport_engine()`
  (metafor meta-regression, target estimates with CI and PI, overlap and extrapolation diagnostics, transport gaps,
  leave-one-out and risk-of-bias sensitivity). The Bayesian engine (`fit_bayesian_transport()`, Stan) was **not run**: see Limits.

Corrected sources: local branches `f1000/p58-transport` (not pushed): allmeta 73ef8e1, 2199ca5, 4cc2dcf; metaTransportEngine
ffff02a. `app/fix-allmeta.patch` and `app/fix-metaTransportEngine.patch` show the changes; `tests/` holds the regression
tests added to each repository (each failed before its fix).

## One command

    Rscript --no-environ R/validate.R              # rebuilds the R reference, scores all captures (as pre-registered and
                                                   # as amended), runs the planted defects, checks expected/paper_values.json
    Rscript --no-environ R/validate.R --recapture  # also re-runs every capture (Node.js pages, R package) and requires
                                                   # byte-identical output

Exit status 0 = GATE PASS. Version checks fail closed (R 4.6.0, metafor 5.2.1, metadat 1.6.0, netmeta 3.7.0, ebal 0.2.1,
jsonlite 2.0.0, ggplot2 4.0.3); packages are read from `../Rlib` or from the folder named in `P58_RLIB`. Node.js 24 for the
page captures. `python -I verify_archive.py` checks the inventory.

## Result (3 Nov 2026)

| tier | configurations | original sources | corrected, as pre-registered | corrected, with post-hoc A8 |
|---|---|---|---|---|
| A1-AT | 83 | 1755/1784 | 1784/1784 | 1784/1784 |
| A2-TN | 39 | 11898/12440 | 12430/12435 | 12435/12435 |
| A3-MTE | 11 | 1873/2054 | 3475/3475 | 3475/3475 |
| all | 133 | 15526/16278 | 17689/17694 | 17694/17694 |

Oracle self-checks (app-independent): 289/289 after the post-hoc amendments A5-A7 (233/289 before them). Planted defects:
P1, P2, P3 rejected; P4 (pre-registered) NOT REJECTED, because its 1e-8 relative change to a weight of 0.042 is below the
1e-9 absolute tolerance; P4b (post hoc, A8) rejected. The MTE denominators differ because five original configurations stopped
with an error (defect 8) and were scored as one refusal check each. Every amendment and its reason is in PREREG.md.
Table 1: `results/table1.csv`; failures by defect: `results/failures_by_defect.csv`; every failing original check with its
defect: `results/failure_attribution.csv` (752 of 752 attributed).

## Defects found and corrected

1. AT: the local Student-t CDF (slope p-value) stopped its continued fraction at 3e-7 and used a 6-term log-gamma; scaled
   error up to 1.2e-8 (29 checks).
2. TN: P-scores used the Abramowitz-Stegun 7.1.26 normal CDF; error up to 8.4e-8 (497 checks, P-scores and their shifts).
3. TN: a multi-arm study was fitted as independent contrasts (neither refused nor modelled). Now refused with a message.
4. TN: the variance inflation was sei/sqrt(w + 1e-12) instead of the documented sei/sqrt(w); with small weights the SE of a
   treatment reached through a down-weighted study differed (scaled error up to 2.5e-7, 44 checks). With the exact inflation
   a target outside the covariate hull leaves the transported network not estimable; the page now says that entropy
   balancing did not converge.
5. MTE: 1.96 in place of qnorm(0.975) in target CIs and PIs, coefficient CIs, risk-of-bias sensitivity and the plot.
6. MTE: `r2_meta` was not truncated at 0 (values down to -0.29 on the bundled example).
7. MTE: the Mahalanobis covariance always carried a 1e-8 ridge, which moved d2 by up to 0.39% on the bundled example
   (near-collinear moderators); exact inverse now, ridge only if the covariance is singular.
8. MTE: two studies with the same label stopped `fit_transport_engine()` (forest-plot factor levels); 5 of 11 configurations.

## Oracles

- AT: Paule-Mandel tau2 by `uniroot()` on the generalised Q equation; `metafor::rma(..., tau2 = <that>, test = "adhoc")` and
  `predict()`; the page's documented rules for q, the weighted trial mean and the sensitivity.
- TN: entropy-balancing weights by Newton on the convex dual (checked against `ebal::ebalance()`); Paule-Mandel tau2 on the
  contrast design; effects, league and SEs from `netmeta::netmeta(tau.preset = ...)`, P-scores from `netmeta::netrank()`;
  the page's documented t(n - p) CI rule (netmeta itself uses z). One transported fit (N2_baker@T3) uses the closed-form WLS
  because netmeta could not invert it (PREREG A2; recorded in `refs/oracle.json`).
- MTE: fresh `metafor::rma.uni()` fits and `predict.rma()` (z-based CI and PI), metafor's R2, `stats::mahalanobis()`.

Corpus (`R/build_corpus.R`, seed 5801): 11 metadat data sets with one continuous modifier (7 targets each) and 6 probes
for AT; 5 networks (Senn2013, Baker2009, Dong2013, Dogliotti2014 from netmeta, two-arm studies only, plus one synthetic
network; covariates partly synthetic and labelled so) with 7 target settings each and 4 probes for TN; the package's
example data under REML, PM and DL plus 7 metadat configurations and one missing-value probe for MTE. These data are test
inputs for numerical agreement only.

## Limits

- **Bayesian transport (MTE `fit_bayesian_transport()`) was not validated.** It needs a C++ toolchain (Rtools) to compile
  the Stan models; none is installed on the validation machine and installing it is a download outside this lane's remit.
  PREREG Tier B states the deterministic reference that would be used (analytic integration over the regression
  coefficients, quadrature over tau) and the Monte Carlo criterion.
- No worked example: no data set was found whose source page shows a CC BY (or equivalent) licence and which has a
  study-level effect modifier (checked: Linde 2015, Ann Fam Med - copyright notice, no open licence; Knapp 2017, Psychol Med
  - copyright Cambridge University Press; Woods 2010, BMC Med Res Methodol is open but has no modifier).
- MTE delegates tau2 estimation to metafor with default control; for method = "PM" that is uniroot with tol 1.22e-4, so the
  package's PM tau2 is accurate to about 1e-4 (PREREG A7).
- MTE prediction intervals are z-based (metafor's default for a z-test fit); with tau2 = 0 the PI equals the CI. Whether
  to switch to t-based intervals is a method decision, not changed here.
- On transport weights the gate detects relative errors of 1e-8 only for weights above 0.1 (PREREG A8).
- TN: transport corrects only for the supplied modifiers; multi-arm trials are refused, not modelled. AT: one modifier,
  linear meta-regression. Not validated: plotting, the pages' UI-only scripts (`toast.js`, `a11y-landmarks.js`, not loaded by
  the harness), `run_from_csv.R`/demo scripts, and the nmatransport repository that TN cites as its origin.
- Overlap: C-Stream (published as Synthesis #17) pools effects that are already transported; it does not compute the
  transport. This archive is distinct from the MAIC paper (P35).

## Licences

Archive tooling: MIT (LICENSE). Source snapshots under `app/` keep their repositories' licences (allmeta: `app/*/allmeta/LICENSE`;
metaTransportEngine: `app/*/metaTransportEngine/LICENSE`; its DESCRIPTION file is not included). `corpus/corpus.json` holds
effect sizes derived from data in the R packages metadat and netmeta (both GPL), used as test inputs.

Cite the validated sources via <ALLMETA_RELEASE> (<ALLMETA_RELEASE_DOI>) and <MTE_RELEASE> (<MTE_RELEASE_DOI>).

## Fresh-copy check

`R/validate.R --recapture` was re-run on 3 Nov 2026 in a `git archive` copy of archive commit
0476e952bb49010ff1bb95ba1d2cafef634eeca4 made outside the lane (the copy's `COMMIT` file holds that sha and the log prints
it): all four recaptures identical, the counts above reproduced, expected/paper_values.json MATCH, GATE PASS, exit status 0;
`verify_archive.py` 0 problems. Log: `results/fresh_copy_validate.log`.
