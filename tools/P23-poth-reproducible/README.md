# POTH (precision of treatment hierarchy) in the browser: validation against the R package poth

Validated page: the allmeta `poth` app (`poth/index.html` with `shared/poth.js`) at allmeta release v1.8.0, commit
`1cb3f8409c7af75ed41f7e1811f9c502f900fc79` (`app/original`), and at commit `a8471b25242054661150280cf06a498711a8b3ab` on branch
`f1000/p23-poth` (`app/fixed`; not merged into allmeta main at archive build time). Upstream repository:
https://github.com/mahmood726-cyber/allmeta. Release: allmeta v1.10.0, https://github.com/mahmood726-cyber/allmeta/releases/tag/v1.10.0; DOI 10.5281/zenodo.24515927.
`app/source-manifest.json` lists the git blob of every snapshot file; `analysis/verify_archive.py` recomputes them.

## Scope (two scopes, both validated)
1. **POTH from SUCRA or P-score values** — what the page does: one value per line (0–1 or percent), POTH =
   [12(n−1)/(n+1)]·(1/n)Σ(SUCRAᵢ − 0.5)², the displayed number and the ranked table. Reference: `poth::poth()` (poth 0.3-0) on
   `netmeta::netrank()` P-scores.
2. **Integration with the allmeta NMA engine and rank matrices** — P-scores computed by the allmeta NMA app's engine
   (`shared/nma-multiarm-v1.js`, `analyse()`) from the same contrasts, fed to `AlmPOTH.poth` (reference `poth::poth(netmeta object)`),
   and SUCRA/POTH from rank-probability matrices via `AlmPOTH.sucraFromRankProbs` (reference `poth::poth(ranking matrix)` and
   `poth::poth(rankogram object)`).
Not in scope: poth's leave-one-out (`loo`), best-k (`bestk`), subset (`subset.poth`) and reference-distribution (`refdist`) functions,
which the app does not implement; Bayesian MCMC input; any browser other than Edge 155 (screenshots only).

## Corpus and result
Every netmeta 3.7-0 dataset (13): 12 rankable, Dong2013 refused by netmeta (as pre-registered). Each × pooled {common, random} ×
small values {desirable, undesirable} = **48 configurations**; plus 19 probes (two treatments, ties, all-equal scores, n = 20 as
P-scores, percent and simulated rank matrix, the page's own example, the real worked example, an off-centre input and eight
input-handling cases; R6 and R7 were added after the first results, PREREG amendment A2). Tolerance |app − R|/max(1, |R|) ≤ 1e-9; counts, labels, displayed strings and refusals exact (`PREREG.md`, written before
any result).

- Original page (1cb3f84): **1530/1535** checks pass. The 5 failures are input handling: `0.4oops` read as 0.4 and `4O.4` (letter O)
  as 4; a non-numeric line silently dropped (n changed without notice); −0.1 clamped to 0 and 120% clamped to 100% while POTH was
  still shown. (Before amendment A2: 1529/1533.)
- Fixed page (a8471b2): **1535/1535** checks pass; largest normalised difference 1.36e-13 (NMA-engine P-scores; every POTH value ≤ 1.2e-14).
- Planted defects (P1 one POTH ×(1+1e-8); P2 one configuration dropped; P3 one NMA-engine P-score ×(1+1e-8)): each makes the gate FAIL.
- Off-centre input (published SUCRAs summing to 250.1% for n = 5): poth 0.3-0 uses an uncentred formula, so R − app =
  12(n−1)/(n(n+1))·(Σ − n/2) = 0.0016; checked as an identity, reported as a convention difference.

Worked example (`data/worked_example.json`): Zhao et al. 2026, BMC Cardiovasc Disord 26:878, doi:10.1186/s12872-026-06278-7, PMCID
PMC13640276, CC BY 4.0; Table 2 mortality SUCRAs (6 treatments): POTH = 0.231 (low certainty).

## Reproduce
Requirements: R 4.6.0 with exactly poth 0.3-0, netmeta 3.7-0, meta 8.5-0, jsonlite 2.0.0; Node.js (tested v24.22.0; no npm modules);
Python 3 (standard library) for the verifier. No network access is needed. From the archive root:

```text
Rscript validate.R            # optional: --lib=<library holding the pinned packages>
python analysis/verify_archive.py
```

`validate.R` refuses any other version, SHA-256 checks the inventory (`SOURCE_SHA256.json`), regenerates the R reference from scratch
and requires it to equal `reference/reference.json` (1e-12), runs the page's own scripts in Node (`analysis/harness.js`) for both
snapshots against the fresh reference, requires the counts in `expected/paper_values.json` and that all three planted defects fail.
An existing `.validate-work/` is refused. Last line: `1535/1535 checks pass (fixed page, a8471b2)`.

## Layout
`app/` page snapshots + manifest; `reference/` R reference (corpus contrasts, P-scores, rank matrices, poth values; 17 significant
digits); `analysis/` make_reference.R, versions.R, harness.js, run_gates.js, tables.js, verify_archive.py; `results/` archived gate
runs (`results-*.json`, `gate-*.log`), `table1.csv`, `table2.csv`; `expected/paper_values.json`; `figures/` capture.js (headless Edge
via the DevTools protocol on the real page), the PNG captures, `out/capture_log.json`, Figure1.png/.tif and `figure_check.json`, `totif.py` (stacking, LZW TIFF at 300 dpi), and
`original_on_fig1B.js/.json` (what the original page shows for the Figure 1B input);
`data/worked_example.json`; `PREREG.md`.

## Limits
- The 1535 checks run the page's unmodified scripts in Node with a minimal simulated document, not in a browser; a read-only spy on
  `AlmPOTH.poth` reads the full-precision value behind the 3-decimal display. Edge 155 was used only for the figure captures.
- The NMA-engine scope uses netmeta's default DerSimonian–Laird τ² and normal-based P-scores; Bayesian rankings are not covered.
- R refits do not re-run the browser; the archived Node results are compared by `validate.R` re-running the harness.
- MIT licence for the archive tooling; allmeta files keep the allmeta MIT licence (`app/*/LICENSE`); the worked-example values are from
  a CC BY 4.0 article (attribution above).
