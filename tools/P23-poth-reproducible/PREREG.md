# PREREG — paper 23: POTH app (allmeta `poth/`) vs R `poth` 0.3-0

Written 2026-10-21 BEFORE any app-vs-R result was computed. Changes after this point are appended under "Amendments" with a reason.

## Object under test
- allmeta `main` at commit **1cb3f8409c7af75ed41f7e1811f9c502f900fc79** (release v1.8.0): `poth/index.html` (page) loading
  `shared/build-info.js` and `shared/poth.js` exactly as the page does; for the integration scope also `shared/nma-multiarm-v1.js`
  (the allmeta NMA app's engine, `analyse()`).
- Node.js runs the unmodified scripts in a `vm` context with a minimal simulated document (textarea, buttons, `#out`).
  A read-only spy wraps `AlmPOTH.poth` to record the full-precision value the page computed (the page displays 3 decimals).

## Oracle (pinned; validate.R aborts on any other version)
R 4.6.0; poth 0.3-0 (Wigle et al. 2025); netmeta 3.7-0 (netmeta(), netrank(), rankogram()); meta 8.5-0; jsonlite 2.0.0.

## Corpus (pre-registered)
**Datasets**: every dataset shipped with netmeta 3.7-0 that netmeta can fit and rank: Baker2009, Dogliotti2014, Dong2013, Franchini2012,
Gurusamy2011, Linde2015, Linde2016, Senn2013, Stowe2010, Woods2010, dietaryfat, parkinson, smokingcessation (13). Contrasts are built
with pairwise() and the summary measure each dataset is documented with (mapping copied from allmeta
`hub/shared/tests/_nma_parity_gen.R`). A dataset netmeta refuses (expected: Dong2013, one three-arm study with an undefined comparison)
is recorded as a refusal and excluded from ranking checks. netmeta(..., common = TRUE, random = TRUE), default DerSimonian–Laird τ².

**Configurations**: each rankable dataset × pooled ∈ {common, random} × small.values ∈ {desirable, undesirable} = 4 per dataset
(48 if 12 datasets are rankable).

**Scope 1 — POTH from SUCRA / P-score values (the page).** Input: netrank() P-scores (17 significant digits) typed into the page as
`value, treatment` lines. Reference: `poth::poth(netrank object, pooled = ...)`. Checks per configuration:
  (a) page POTH (spy, full precision) vs R; (b) engine-direct `AlmPOTH.poth(vector)` vs R; (c) n (exact);
  (d) displayed POTH string (3 d.p.) equals `sprintf("%.3f", R)`; (e) each displayed table row (treatment label and value to 3 d.p.,
  in the page's descending order) equals R's P-scores sorted descending, `sprintf("%.3f")` (n checks; ties ordered by input order in both).
**Scope 2 — integration with the allmeta NMA engine.** Input: the same contrasts into `AlmNmaMultiarm.analyse()`; its P-scores feed
`AlmPOTH.poth`. Reference: `poth::poth(netmeta object, pooled, small.values)` (poth's own P-scores from TE/seTE). Checks per configuration:
  each P-score (n) and POTH (1).
**Scope 3 — POTH from rank-probability matrices.** Reference matrix: `rankogram(net, nsim = 1000, pooled, small.values)` after
`set.seed(23)` per configuration, exported with 17 significant digits. App: `AlmPOTH.sucraFromRankProbs(matrix)` then `AlmPOTH.poth`.
Reference: `poth::poth(ranking.matrix)` (variance-of-ranks formula) for POTH and its `$ranking` for SUCRA. Checks per configuration:
  each SUCRA (n) and POTH (1); plus POTH vs `poth::poth(rankogram object)` (1).

**Edge probes (fixed list, POTH vs `poth::poth()` with the same input, scope-1 checks (a)–(e) where the page computes)**:
  E1 two treatments, P-scores from a 2-treatment TE/seTE (`poth(TE, se)`); E2 two treatments certain (0, 1) → POTH 1;
  E3 ties: 4 treatments where two pairs have identical effects (`poth(TE, se)`); E4 all-equal scores (all TE = 0 → every P-score 0.5,
  POTH 0); E5 n = 20 treatments (TE/seTE generated with `set.seed(2320)`, `poth(TE, se)`); E6 the page's built-in example
  (6 SUCRAs summing to 3); E7 percent input (E5's P-scores × 100) — page must divide by 100 and match R on the 0–1 values;
  E8 n = 20 via rank matrix (scope 3) from E5's TE/seTE simulated in R (100,000 draws, set.seed(2321), `rankMCMC`-style via
  `poth(samples)`), app from the exported matrix.
**Refusal / input probes (expected behaviour fixed now, from the page's own help text "Need ≥2 treatments" and normal numeric rules)**:
  R1 one value → page refuses (no POTH shown); R2 empty input → refuses; R3 a line `0.4oops` must NOT be read as a number;
  R4 a non-numeric line among valid lines must not silently change n; R5 a negative value or a value > 1 on the 0–1 scale (>100 on the
  percent scale) must not be silently altered. (R does not refuse n = 1 — poth() returns 0 — this is a stated convention difference.)

## Off-centre inputs (stated convention difference, not a pass/fail on agreement)
poth 0.3-0 computes POTH from a ranking vector as 3[(1−n)/(n+1) + 4(n−1)/(n(n+1)) Σ rᵢ²]; the app uses the centred form
[12(n−1)/(n+1)]·(1/n)Σ(rᵢ−0.5)². They are identical when Σrᵢ = n/2 (true for exact P-scores/SUCRAs). For a vector with Σrᵢ ≠ n/2
(e.g. rounded published SUCRAs) R − app = [12(n−1)/(n(n+1))]·(Σrᵢ − n/2) (before the app's [0,1] clamp). Probe O1: the worked example's
published (rounded) values, if they do not sum to n/2, are checked against this identity at 1e-9 and the size of the difference reported.

## Tolerances
Normalised difference |app − R| / max(1, |R|) ≤ **1e-9** for every real-valued quantity (all computations are closed-form; rankogram
matrices are fixed reference inputs, not re-simulated by the app). Counts, labels, strings and refusals: exact.

## Gate
`node` harness prints `PASS N/N` only if every check passes AND the configuration list equals the R reference list (dataset × pooled ×
small.values and every probe id); otherwise prints FAIL and exits non-zero.
**Planted defects (each must make the gate FAIL, recorded)**: P1 perturb one app POTH by 1e-8 relative; P2 drop one configuration
from the app results; P3 perturb one app P-score in scope 2 by 1e-8 relative.

## Defect handling
Any app disagreement or probe failure: write a failing test first, find the root cause, fix on branch `f1000/p23-poth`, re-run; report
original-page vs fixed-page counts.

## Amendments
- A1 (2026-10-21, before any result): worked-example probes fixed from WORKED_EXAMPLE.md (Zhao et al. 2026, PMC13640276, Table 2,
  values typed in percent exactly as published): **W1** mortality (n = 6), **W2** cardiovascular adverse events (n = 4) — scope-1 checks
  vs `poth::poth(values/100)`; **O1** = re-admission (n = 5, sum 250.1%), the off-centre probe above.
- A2 (2026-10-21, AFTER the first results; declared post hoc): while reviewing the input fix, two page probes were added:
  **R6** `4O.4` (letter O) must not be read as 4 (a further instance of the R3 defect); **R7** the W1 values typed with a `%` sign
  must compute (n = 6) and give the W1 POTH within 1e-9 (guards against the first fix, 25b1b76, which refused `26%`).
  The first results (original 1529/1533, fixed 25b1b76/65f1034 1533/1533) are kept in the lane log; the archive reports the amended set.
