# dosenma-reproducible

Validation archive for the dose-response network engine of the web page NMA Dose-Response Studio:

- original page: `mahmood726-cyber/nma-dose-response-app` commit 9a052b4d13682f6fabb04cd595aabbfe332e15e1 (the repository
  `nma-dose-response-studio`, commit 4c5ae60a5efb015776319a477720c89bb2a413ad, holds the byte-identical `app.js` and
  `index.html`; hashes in `app/SOURCE_SHA256`);
- corrected page: local branch `f1000/p61-dosenma`, commit 5723730250b0e150257e401d73acbc57c468eb47 (not pushed; `app/fix.patch`).

## One command

    Rscript --no-environ R/validate.R              # scores both captures, runs planted defects, checks expected/paper_values.json
    Rscript --no-environ R/validate.R --recapture  # also re-runs the page captures in Node.js (about 1 h) and requires identical output

Exit status 0 = GATE PASS. Version checks fail closed (R 4.6.0, jsonlite 2.0.0, metafor 5.2-1, netmeta 3.7-0,
MBNMAdose 0.5.1, Hmisc 5.3-0); packages are read from `../Rlib` or the folder in the environment variable `P61_RLIB`.
Node.js 24 is used for captures; its `--expose-gc` flag is recommended (peak about 3 GB).

## Result

Gated checks, all 18 data-set variants, 1,334 runs (`results/gate_counts.json`, `results/summary-*.csv`):

| scoring | original page | corrected page | planted defects |
|---|---|---|---|
| first scoring, before A4 | 2,503 / 12,132 | not yet run | not run |
| after A4 (corrected page at 5cff6f5) | 2,767 / 12,132 | 7,063 / 12,132 | 2 of 3 |
| after A5-A7 (corrected page at 9ffc4cb) | 3,401 / 12,132 | 12,028 / 12,132 | 3 of 3 |
| final, after A8 (corrected page at 5723730) | **3,449 / 12,132** | **12,132 / 12,132** | 3 of 3 |
| final captures, pre-registered O3 (metafor for every design, no fallback) | 3,320 / 12,132 | 11,429 / 12,132 | not applicable |

The original page does not pass. The corrected page is 12,132 of 12,132 only under the post hoc amendments A4-A8; under
the pre-registered O3 it is 11,429 of 12,132, and all 703 remaining failures are Q3 checks (metafor centring, A6; metafor
refusals, A8). The corrections were made after seeing failures on this same corpus, so the corrected count is a
regression check, not an independent test. Oracle self-checks 25 of 25.

| quantity | original | corrected |
|---|---|---|
| Q0 fitted set | 104/132 | 132/132 |
| Q1 fitted values | 238/5,316 | 5,316/5,316 |
| Q1 targets | 66/178 | 178/178 |
| Q2 netmeta dose-split | 0/64 | 64/64 |
| Q3 tau^2 (5 options; original has 320 further checks on treatments it could not fit) | 1,065/2,420 | 2,420/2,420 |
| Q4 Emax SSE | 474/1,344 | 1,344/1,344 |
| Q4 sigmoid Emax SSE | 432/1,344 | 1,344/1,344 |
| Q5 same result on a second click | 1,070/1,334 | 1,334/1,334 |

306 target values the page reports are not estimable (for example absolute values when the reference is not fitted);
they are listed in the check tables and not gated. Q3 reference used on the corrected page, 2,420 checks: metafor 1,100;
R QR code 930 (no constant column, A6) and 79 (metafor refused, A8); R closed form with no fixed effects 110; k <= p 201.
Q3 is conditional on the page's offsets. In random-effects mode those offsets are not externally checked.

**The "79/79" claim.** Re-run in headless Edge through the DevTools protocol (Selenium not available; CDN scripts
blocked): 78 of 79 on the original and on the corrected page (`results/tests/`). The failure is "more than 50 functional
buttons" (38 counted; visibility is approximated and chart.js was blocked, so it may not be a page defect). None of the 79
assertions compares a page value with R: 47 test existence, 11 input validation, 8 only that a call returns something,
4 a numeric constant at tolerance 0.01, 1 the page's own self-check, 1 a button count, 7 cannot fail (2 hard-coded true, 5
one per canvas present). "79/79 tests PASS against R metafor, netmeta, and dosresmeta" is therefore unsupported.
`node node_test.js`: 28 of 28 on both pages. New regression tests `tests/p61_engine.test.cjs`: 12 of 12 on the corrected
page; each fails on the original page or on the revision before its fix. The "24 tests" in the plan row could not be
located in either repository.

**Worked example.** osteopain (15 dose nodes, 18 studies; licence evidence and its limits in `LICENCES.md`): page equals
netmeta to 9.3e-15 (`results/worked_example_osteopain.csv`), fixed effect, multi-arm adjust off. With the page default
(multi-arm adjust on) dose-split estimates on the 5 networks differ from netmeta by up to 0.376 on the corrected page
(3.82 on the original; `results/descriptive_multiarm_on.csv`).

## Defects found and corrected (branch f1000/p61-dosenma)

| id | defect | commits |
|---|---|---|
| D1 | network fit stopped after 3 sweeps, not at the model's solution; now a direct QR solve for fixed-effect linear models | e12de9e, 5cff6f5 |
| D2 | RCS basis skipped the first knot and had an all-zero last column: no RCS fit was ever returned | a122934 |
| D3 | REML, SJ and EB options ran an intercept-only DL formula; DL and PM wrong for regression designs (REML is the page default) | 8b4665b, d90ece1 |
| D4 | sigmoid Emax was a random search that did not reach a minimum | 5197637, 9ffc4cb, 5723730 |
| D5 | generator state carried over, so a second click changed sigmoid Emax results | dc140c8 |
| D6 | bounded Nelder-Mead stopped away from the Emax minimum (SSE 918 against 9.49 in one case) | b4c5156, 40b4c4e |
| D7 | singular designs accepted by an absolute pivot test (round-off fits) | 0727541, daf0a8a |

Docs: 8d38451 (app README), ea0bee2 (studio README, separate branch of the same name). Tests: dbac2aa, c7ce35f, a9a2cec, 0cdf3d8.

## Scope and oracles

Gate: the page's main analysis, driven in Node.js as a user drives it (CSV text area, controls, click on Parse CSV). One
line is appended inside the app closure by the harness to read the page's own `state`; chart.js and docx (CDN, drawing
and export only) are replaced by inert stubs.

| quantity | oracle | tolerance |
|---|---|---|
| Q0 fitted-treatment set (linear models, fixed effect) | the page's rule in R | exact |
| Q1 fitted values, estimable target contrasts (log-linear, RCS, FP; fixed effect) | joint weighted least squares, R `lm.wfit`; RCS basis = `Hmisc::rcspline.eval(norm = 0)` | 1e-9 relative to max(1,\|R\|) |
| Q2 dose-split network (agent@dose nodes; multi-arm adjust off) | netmeta 3.7-0 common-effect | 1e-9 |
| Q3 residual tau^2 per treatment, 5 options, given the page's offsets | metafor 5.2-1 when the design contains a constant; R QR code of the textbook estimators otherwise (PREREG A6) | 1e-9 (DL, SJ), 1e-7 (REML, PM, EB) |
| Q4 Emax and sigmoid Emax SSE on fixed input points | R `optim` L-BFGS-B, 200 starts, the page's search region | SSE <= R x (1 + 1e-6) |
| Q5 identical result on a second click | page against itself | exact |

Corpus: built-in sample, six MBNMAdose 0.5.1 data sets (alog_pcfb, gout, osteopain, psoriasis75, ssri, triptans), four
probes; 1,334 runs. `sample` and `gout` have an empty dose-split network under the page's 2-arm minimum, so Q2 covers
alog_pcfb, osteopain, psoriasis75, ssri and triptans.

## NOT CHECKED (and why)

- **Everything that needs MBNMAdose MCMC.** MBNMAdose 0.5.1 is installed only for its data sets; `mbnma.run()` needs JAGS,
  which is not installed and needs the author's approval. No page result was compared with an MBNMAdose fit. The page's
  model also differs from MBNMAdose by construction (separate per-treatment curves with study offsets, shift = half the
  smallest positive dose, no shared placebo constraint at dose 0 unless log(dose + shift) vanishes), so agreement would
  not be expected without changing the model. The title "validated against MBNMAdose" is not supported.
- Page Bayesian/MCMC classes; bootstrap (SUCRA, P(best), target CIs; its seed is `Date.now()`, so it is not reproducible);
  random-effects target values and offsets (offsets use fixed-effect weights, curves random-effects weights: no single
  objective); covariate adjustment; selection-bias adjustment; model averaging ("auto" mode as a whole; each candidate is
  checked individually); node-splitting, loop and design-by-treatment inconsistency; the "prediction interval" (critical
  value 1.959964 and no estimation-uncertainty term: not a t_{k-1} prediction interval, a finding, not a check); tau^2 for
  Emax and sigmoid Emax (a method-of-moments value whatever option is selected); pairwise, publication-bias, DTA, IPD and
  survival modules; the Jest suites under `src/` (need `npm install`, a download not permitted in this lane).

## Findings not corrected (need a decision)

- "Multi-arm adjust" (default on) divides each arm's weight by the number of distinct treatments in the study, also in
  two-arm trials. An arm-based model needs no such correction, and it changes Q, I^2 and tau^2. Deviation from netmeta on
  dose-split networks with the default setting: `results/descriptive_multiarm_on.csv`.
- metafor 5.2-1 centres yi before computing QE and the tau^2 estimators also for no-intercept designs (PREREG A6).

## Layout

| path | content |
|---|---|
| PREREG.md | pre-registration and amendments A1-A7 (A1-A3 before any result; A4-A7 post hoc) |
| app/original, app/fixed, app/fix.patch, app/SOURCE_SHA256 | page snapshots, diff, source hashes |
| corpus/corpus.json | data sets (CSV text as given to the page) and run list; built by R/build_corpus.R |
| harness/ | `page.cjs` (page in a Node vm), `run_app.cjs` (captures), `test79_cdp.cjs` (79-test re-run in Edge) |
| R/ | `common.R`, `compare.R` (oracles, scoring), `validate.R`, `build_corpus.R`, `make_values.R`, `a6_metafor_centring.R` |
| refs/netmeta_split.json | netmeta reference values |
| captured/ | page outputs (original, fixed) |
| results/ | per-check tables, summaries, self-checks, gate counts, `tests/`, `prereg-O3/`, `pre-A4/`, `pre-A5/` |
| expected/paper_values.json | headline numbers with their source files |
| tests/p61_engine.test.cjs | regression tests added on the fix branch |
| MANIFEST.sha256, verify_archive.py | inventory and checker |
