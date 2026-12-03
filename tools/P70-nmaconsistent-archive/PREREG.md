# P70 pre-registration: the nmaconsistent R package (inconsistency detection for network meta-analysis) checked against netmeta

Status: FROZEN by the git commit that adds this file to the lane repository `C:/Users/mahmo/wtd/P70_lane` (the commit sha and
its timestamp are the freeze record). Written 2 Dec 2026 (lane LANE1202/P70, Claude Opus 5.5). Any later change is an
amendment (section 10), dated, with its reason; a result obtained before an amendment is still reported.

What had been done before this file was frozen (disclosed):
- The repository mahmood726-cyber/nmaconsistent was cloned (one commit, 876c095105df686fc1548c79f086c5def3e23d1a,
  19 Mar 2026, "Initial release: nmaconsistent v0.2.0"). Its DESCRIPTION, NAMESPACE, README, R/ensemble_nma.R,
  R/sid_inconsistency.R, R/local_global_hybrid.R (lines 1-600), R/kl_divergence_inconsistency.R (lines 100-330),
  R/utils.R (lines 56-80), R/comparison.R (lines 27-60) and the first lines of two manuscript drafts in inst/manuscripts
  were READ. Function signatures of bootstrap_inconsistency, contrast_inconsistency and gnn_inconsistency were read.
- netmeta-only engineering (no package code run): on netmeta 3.6-1, the field names of a netmeta object, of netsplit() and
  of decomp.design() were listed on Senn2013; decomp.design(Senn2013 fit)$Q.decomp was printed (between designs Q 22.53027,
  df 7) and equals the fit's Q.inconsistency. The column names and row counts of the 13 netmeta data sets were listed.
  netmeta 3.7-0 was found in the library C:/Users/mahmo/wt/rlib2 (loads with meta 8.5-0).
- NO function of nmaconsistent has been run on any input, and no comparison of any kind has been made.

## 1. System under test

nmaconsistent 0.2.0, GitHub mahmood726-cyber/nmaconsistent, commit 876c095105df686fc1548c79f086c5def3e23d1a (the only
commit). Licence MIT (LICENSE, "Copyright (c) 2024 Mahmood Ahmad"). Snapshot into `tool/` (section 8): DESCRIPTION
(blob ca5d0e35), NAMESPACE (0b6fe09a), LICENSE (8fad5e91) and the 17 files of R/ (blobs listed in SNAPSHOT.md).
The package is NOT installed (installing is not allowed in this lane; its Imports include patchwork, which is not on this
machine and is used only inside a requireNamespace() branch of a plot function). It is loaded by `sys.source()` of the 17
R/ files, in the DESCRIPTION Collate order, into one new environment whose parent is the global environment, after
`library(netmeta)`. NAMESPACE has no import directives, and the code calls other packages with `::`, so this gives the same
functions as an installed copy. This loading method is part of the protocol and is reported.

Exported functions and their netmeta counterparts (decided here, from the source, before any run):

| tool output | netmeta counterpart | validated? |
|---|---|---|
| `local_global_hybrid(x, include_all = TRUE, min_n_studies = 1)$stage1`: `statistic`, `df`, `p_value` (code: "Design-by-Treatment (modified)") | `decomp.design(x)$Q.decomp["Between designs", c("Q","df","pval")]` (common-effect design-by-treatment Q) | yes, family A1 |
| same call, `$stage2` rows: `direct`, `direct_se`, `indirect`, `indirect_se`, `difference`, `z_statistic`, `p_value` per comparison (`treat1`, `treat2`) (code comment: "Uses netmeta's netsplit function") | `netsplit(x)` common effect: `direct.common`, `indirect.common` (TE, seTE), `compare.common` (TE, statistic, p), oriented as treat1 vs treat2 | yes, family A2 |
| `bootstrap_inconsistency(x, B = 100, seed = 20261202)$observed_statistic` (type "global") | `decomp.design(x)$Q.decomp["Between designs","Q"]` | yes, family A3 |
| KL divergence per loop (`kl_inconsistency`), permutation p | none | no (section 6) |
| stage-2 adjusted p (Hochberg) and the stage-1 alpha split | none in netmeta (base R p.adjust only) | no |
| bootstrap distribution, CI, stability index | none | no |
| contrast-based model (`contrast_inconsistency`, frequentist) | none (its own model) | no |
| graph heuristic score (`gnn_inconsistency`) | none | no |
| spectral method (`sid_inconsistency`: Laplacian eigenvalues, graph Fourier energy, flagged edges) | none (not an inconsistency statistic netmeta computes) | no |
| ensemble (`ensemble_nma`: Inconsistency Confidence Score per edge, inflated-SE refit) | none | no |
| Bayesian posterior predictive (`bayesian_ppp_inconsistency`, needs a fitted Stan model; rstan absent) | none | not run |

Predictions from reading the code (to be confirmed or refuted by the runs, not assumed): (a) stage 1 reads
`network$Q.inconsistency` and `network$df.inconsistency`; netmeta 3.6-1 names the latter `df.Q.inconsistency`, so the df
may be missing; (b) stage 2's `get_all_comparisons()` indexes a column "t2" that does not exist, which may stop the call;
(c) `perform_nodesplit()` looks up netsplit results by `rownames()`, which a netsplit object (a list) does not have, and its
fallback treats the network estimate as the indirect estimate; (d) `sid_inconsistency()` loops over `nrow(network$studies)`,
and `network$studies` is a character vector. Whatever happens is recorded; an error is a result, not a reason to change
the protocol.

## 2. References (built before any tool run; neither reads package code)

- **Reference N (netmeta).** Primary: netmeta 3.6-1 (user library), R 4.6.0. For each network object x (common and
  random effects fitted with netmeta defaults): `decomp.design(x)$Q.decomp` "Between designs" Q, df, pval; `netsplit(x)`
  common effect, every comparison with both direct and indirect evidence (non-missing `direct.common$TE` and
  `indirect.common$TE`): direct TE and seTE, indirect TE and seTE, difference (`compare.common$TE`), z
  (`compare.common$statistic`), p (`compare.common$p`). netsplit labels comparisons "A:B" meaning A versus B; the
  reference is stored for both orientations (sign of TE, difference and z reversed; SEs and p unchanged) and matched to
  the tool's row by its (treat1, treat2).
- **Reference U (base R, independent of netmeta), two-arm networks only.** Weighted least squares network estimate with
  design matrix of basic parameters; Q total = residual sum of squares; Q within designs = sum over designs of the
  inverse-variance Q of the studies of that design; between designs = total - within, df = number of designs - (number of treatments - 1);
  p from the chi-square upper tail. Node split by
  back-calculation: direct = inverse-variance pool of the comparison's own studies, prop = var(network)/var(direct),
  indirect = (network - prop * direct)/(1 - prop), var(indirect) = 1/(1/var(network) - 1/var(direct)), difference,
  z = difference/sqrt(var(direct) + var(indirect)), p = 2 * pnorm(-|z|).
- **Secondary:** Reference N recomputed with netmeta 3.7-0 (library C:/Users/mahmo/wt/rlib2), tool re-run under the same
  version (section 7).

## 3. Inputs (fixtures), generated deterministically by `R/fixtures.R`; frozen with the denominators before any tool run

**Grid C (32 constructed networks).** Factors: topology in {"tri": A-B, B-C, A-C; "sqd": A-B, B-C, C-D, A-D, A-C;
"k4": all six pairs of A-D; "bow": A-B, B-C, A-C, A-D, D-E, A-E}; two two-arm studies per edge; multi-arm in {none, one
extra three-arm study A/B/C}; inconsistency delta in {0, 0.6} added to every study of the B-C edge (and to the B-C contrast
of the three-arm study); seed in {1, 2}. True effects versus A: B 0.3, C 0.6, D 0.2, E -0.1. Study standard errors
se = 0.15 + 0.25 * U(0,1) per study arm-contrast, effects = true + delta + se * N(0,1), drawn with `set.seed(20261202 +
100 * seed + index)` in a fixed order. Three-arm studies are given as arm-level means (mean, sd = se * sqrt(n/2), n = 50)
and turned into contrasts by `netmeta::pairwise(..., sm = "MD")`; two-arm studies are given as contrasts (TE, seTE).
4 x 2 x 2 x 2 = 32 networks. These are constructed numbers, not clinical data.

**Real networks R (the 13 data sets shipped with netmeta 3.6-1).** Senn2013 (MD, TE/seTE as given); smokingcessation (OR,
events); parkinson, Franchini2012, Stowe2010 (MD, arm means); Woods2010, Baker2009, Dogliotti2014, Dong2013, Gurusamy2011,
Linde2015 (responders) (OR, events); Linde2016 (OR, lnOR/selnOR as given); dietaryfat (IRR, events and person-years).
`pairwise()` with its defaults (0.5 added only to studies with a zero cell). Inclusion rule, applied before any tool run
and recorded: netmeta fits without error AND decomp.design's between-designs df > 0. Excluded data sets are listed.

## 4. Check families and tolerance

Tolerance for every continuous value: |tool - reference| <= 1e-9 + 1e-9 * |reference|. df must be equal exactly.
A missing, NA, non-finite or non-numeric tool value fails. A tool call that stops with an error fails every check of that
call (status "error", message recorded). A reference comparison with no tool row fails (status "missing"); tool rows with
no reference counterpart are counted and reported, not scored.

| family | what | reference | per network |
|---|---|---|---|
| A1 | global design-by-treatment Q, df, p from `local_global_hybrid` stage 1 | N | 3 checks |
| A2 | node split: direct, direct SE, indirect, indirect SE, difference, z, p from `local_global_hybrid` stage 2 | N | 7 x (comparisons with direct and indirect evidence) |
| A3 | observed global statistic of `bootstrap_inconsistency` | N | 1 check |

Denominators are computed by `R/reference.R` from the frozen fixtures and committed in `expected/denominators.json` BEFORE
any tool run. Families A1-A3 are run on networks C and R. Calls: `local_global_hybrid(x, alpha = 0.05,
alpha_allocation = 0.5, p_adjust = "hochberg", min_n_studies = 1, include_all = TRUE)`; `bootstrap_inconsistency(x,
B = 100, inconsistency_type = "global", seed = 20261202)`. Each call is wrapped in tryCatch and timed; output printed by
the functions (cat) is captured and discarded.

## 5. Reference self-checks and controls (must pass before the tool is scored)

- S1: Reference N and Reference U agree on every shared quantity on the two-arm networks of grid C (16) at
  1e-10 + 1e-10 |x|.
- S2: on Senn2013, decomp.design's between-designs Q equals the fit's `Q.inconsistency` (internal consistency of netmeta).
- Positive control `__control_correct` (synthetic, never counted with the tool): an adapter that returns the tool's output
  shape (stage1 list, stage2 data frame, observed_statistic) filled from netmeta through a different route (the fit's
  `Q.inconsistency`/`df.Q.inconsistency`/`pval.Q.inconsistency`; `TE.direct.common`, `seTE.direct.common`,
  `TE.indirect.common`, `seTE.indirect.common` matrices; z and p recomputed). It must pass 100% of A1-A3 checks on all
  networks. This proves the scorer can pass correct values.
- Planted defects (synthetic copies of the positive control, never counted with the tool; each must fail at least one
  check in its target family on the networks where the defect changes a value):
  - M1 (A1, A3): within-designs Q reported instead of between-designs Q.
  - M2 (A1): df reduced by 1 and p recomputed with that df.
  - M3 (A2): z and p computed with the direct SE only (indirect variance dropped).
  - M4 (A2): the network (NMA) estimate and its SE reported as the indirect estimate.
  - M5 (A2): direct and indirect estimates not re-oriented when a comparison is stored in the other direction.
  - M6 (A2): random-effects instead of common-effect node split.
  M5 targets only rows whose stored orientation differs; M6 changes values only where tau2 > 0; both are scored where they
  change a value by more than the tolerance (counted per defect in results/mutants.csv).

## 6. Not validated against R (descriptive only, reported, never called "validated")

On every network C and R, each wrapped in tryCatch with a 300-second limit (`setTimeLimit`), after `set.seed(20261202)`:
`kl_inconsistency(x, n_permutations = 200)`, `sid_inconsistency(x)`, `gnn_inconsistency(x)`,
`contrast_inconsistency(x, estimation_method = "frequentist")`, and on networks R only `ensemble_nma(x, n_bootstrap = 50)`.
Recorded: status (ok / error / timeout), the error message, run time, and the number of flagged loops / comparisons / edges
or modes where the output has one. No correctness statement is made about these outputs. Bayesian PPP is not run (it needs a
fitted Stan model; rstan is not installed).

## 7. Secondary: netmeta 3.7-0

Families A1-A3 (tool and positive control) are re-run with netmeta 3.7-0 loaded from C:/Users/mahmo/wt/rlib2 and Reference N
rebuilt under 3.7-0. Reported as a separate table; not part of the gate. Differences between 3.6-1 and 3.7-0 references are
reported.

## 8. Archive, gate and outcome

Lane repository = archive (git): PREREG.md, SNAPSHOT.md, tool/ (MIT snapshot), R/ (common.R, fixtures.R, reference.R,
run_tool.R, controls.R, score.R, validate.R, trace_numbers.R), fixtures/, expected/, results/.

The tool's pass/fail counts in A1-A3 are the RESULT of this study, reported whatever they are; there is no threshold the
tool must reach. The GATE is about the validity and reproducibility of the archive. `Rscript --vanilla R/validate.R`
prints `GATE PASS` only if all hold:
- G1 tool/ files equal the git blobs of 876c095 (blob sha recomputed);
- G2 fixtures regenerate byte-identical;
- G3 S1 and S2 pass;
- G4 Reference N regenerates equal to the archived reference (17 significant digits);
- G5 denominators equal the frozen expected/denominators.json;
- G6 positive control passes every A1-A3 check;
- G7 each of the six planted defects fails at least one check in its target family;
- G8 re-running the tool and the scorer reproduces the archived per-check file results/checks.csv byte-identically
  (status of every check, tool value to 17 significant digits).
A fresh `git clone` of the archive followed by `Rscript --vanilla R/validate.R` must print GATE PASS (user path). A
fresh-copy re-run of the whole pipeline (fixtures, references, tool, scorer) in a new clone must reproduce
results/checks.csv byte-identically.

## 9. Reporting

Report: networks included/excluded, denominators, tool pass/fail/error/missing per family and network kind (C, R),
the largest difference where values exist, each error message verbatim, planted-defect counts, the descriptive results of
section 6, the 3.7-0 table, and which outputs have no R equivalent (section 1 table). No confidence intervals or tests
about the tool. No claim of validity for any method of section 6. No priority claim.

## 10. Amendments

- A1 (2 Dec 2026, before any tool run; found while writing R/fixtures.R): section 3 said delta is also added "to the B-C
  contrast of the three-arm study". A three-arm study given as arm means cannot carry a B-C shift without also shifting
  A-C or A-B (its three contrasts are consistent by construction). The three-arm study therefore carries no delta; delta
  is added only to the two-arm B-C studies. Grid size and every other factor are unchanged. The seed index in
  `set.seed(20261202 + 100 * seed + index)` is the network's position 1-16 within its seed (order: topology tri, sqd, k4,
  bow; multi-arm none, one; delta 0, 0.6), and draws are made study by study in edge order.
- A2 (2 Dec 2026, before any tool run; reason: run time). One `netmeta()` fit of Senn2013 takes about 11 s on an idle node
  (baseimage, netmeta 3.7-0: 5 fits 56 s elapsed) and longer on pc2, and `bootstrap_inconsistency()` refits the network B
  times, so B = 100 on 45 networks would take more than 12 hours per run (and the gate re-runs it). The scored output,
  `observed_statistic`, is computed from the original fit before any resampling and does not depend on B; the bootstrap
  distribution is not scored. B is therefore 2 (`bootstrap_inconsistency(x, B = 2, inconsistency_type = "global",
  seed = 20261202)`). The package warns when B < 100; the warning is captured, as all warnings are.
- A3 (2 Dec 2026, before any tool run; reason: run time). The descriptive calls of section 6 run on networks R and on the
  16 seed-1 networks of grid C (not seed 2), with a 120-second limit per call instead of 300. Timeouts are reported as such.
- A4 (2 Dec 2026, before any tool run; a coding error in the reference script, not a protocol change). The first build of
  the real networks passed `studlab = d$Study`-style vectors to `meta::pairwise()` without `data =`, which fails for
  arm-level data ("cannot coerce class environment to a data.frame"); the recipes now pass `data = d` and column names, as in
  the netmeta documentation. Inclusion is re-applied with the corrected recipes.
- A5 (2 Dec 2026, POST HOC, written after the primary results were seen; reported separately, never gated, never pooled
  with the pre-registered counts). Every pre-registered tool call stopped with an error, so no tool value could be scored.
  To show whether the package's own computations would agree with netmeta when those errors are avoided, R/posthoc.R runs,
  on every included network under netmeta 3.6-1: P1 `local_global_hybrid(x)` with its default arguments (include_all =
  FALSE, min_n_studies = 2); P2 `bootstrap_inconsistency(x, B = 2, seed = 20261202, progress = FALSE)`; P3 the package's
  internal `run_global_inconsistency_test(x, 0.025)` (stage 1 as called by local_global_hybrid with alpha 0.05 and
  allocation 0.5); P4 the package's internal `perform_nodesplit(x, a, b)` for every comparison netsplit reports with direct
  and indirect evidence. Outputs are scored with the same references and tolerance (families A1-A3 shapes) into
  results/posthoc_checks_3.6-1.csv. Internal functions are not part of the package's exported interface; this is stated
  wherever P3/P4 are reported.

