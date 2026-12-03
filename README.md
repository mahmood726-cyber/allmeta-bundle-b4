# Network meta-analysis in the browser: estimation, inconsistency, components, regression and ranking: validation archive

Bundle B4 of the allmeta paper series (restructure plan of 2 Dec 2026). It collects the per-paper validation archives for the network meta-analysis tools: each archive checks a browser page or package against an R reference (netmeta, poth, metafor, multinma) under a pre-registered protocol and holds the inputs, reference values, results and its own verifier.

This repository holds, unchanged, the validation archive of each paper in the bundle. Each folder under `tools/` is
the exact file tree of that paper's own archive at the pinned commit (exported with `git archive`, so every file has
the committed bytes). Nothing inside `tools/` was added or edited. Where each archive came from, its commit, git tree
and file count, its own verifier command and the result of running it are in `SOURCES.json`. Papers listed for the
bundle but not included are in `EXCLUDED.md`, with the reason.

## Contents

| Paper | Tool | Folder | Pinned commit | Per-tool DOI | Status |
|---|---|---|---|---|---|
| P04 | allmeta nma page (netmeta) | `tools/P04-nma-reproducible/` | `f8168ff6a5fe` | https://doi.org/10.5281/zenodo.23550322 | released v1.1.0 |
| P16 | allmeta nma-inconsistency page (netmeta) | `tools/P16-nma-inconsistency-reproducible/` | `c50629964786` | https://doi.org/10.5281/zenodo.23574711 | released v1.0.0 |
| P19 | allmeta component-nma page (netmeta) | `tools/P19-component-nma-reproducible/` | `50808c84a835` | https://doi.org/10.5281/zenodo.23527300 | released v1.0.0 |
| P23 | allmeta poth page (poth) | `tools/P23-poth-reproducible/` | `c87257ce6a7d` | none | public, not released |
| P28 | allmeta nma-meta-reg page (netmeta::netmetareg) | `tools/P28-nma-meta-reg-reproducible/` | `bd3908f50223` | none | public, not released; placeholders unfilled |
| P57 | sheaf-nma (Python) vs netmeta | `tools/P57-sheaf-nma-reproducible/` | `2ebce05e3e7f` | none | not public; placeholder unfilled |
| P58 | allmeta transportability + transported-nma pages; metaTransportEngine | `tools/P58-transport-reproducible/` | `cbcbf39b9cca` | none | not public; placeholders unfilled |
| P61 | allmeta dose-response NMA page (netmeta, metafor) | `tools/P61-dosenma-reproducible/` | `292fd5e1aa7a` | none | not public; placeholders unfilled |
| P65 | nma_pool and bias_nma_adv (Python) vs netmeta, metafor, multinma | `tools/P65-mlnmr-reproducible/` | `34818e357daa` | none | not public; no LICENSE file |
| P70 | R package nmaconsistent 0.2.0 vs netmeta | `tools/P70-nmaconsistent-archive/` | `ceecc0aaba4f` | none | not public; no archive licence |

## How to verify

1. `python verify_bundle.py` (Python 3, standard library only). It re-hashes every file against `MANIFEST.sha256`,
   reports missing or extra files, and checks the file count of every `tools/` folder against `SOURCES.json`.
   It prints `BUNDLE PASS` and exits 0, or lists each problem and exits 1.
2. Each tool's own checks: run the command recorded under `verifier` in `SOURCES.json` from inside that tool's
   folder (some need R, Node.js or Python packages; see the tool's own README).
3. To compare with the source repository: the file tree of `tools/<folder>/` equals `git archive <commit>` of the
   recorded commit, and its git tree hash is recorded in `SOURCES.json`.

## Licence

The bundle tooling (top-level files) is MIT, see `LICENSE`. Each `tools/` folder keeps its own licence. P04, P16, P19, P23, P28, P57, P58 and P61 carry an MIT LICENSE file. P65 has no LICENSE file at the pinned commit (its .zenodo.json declares MIT). P70 has no licence file for its archive tooling; its tool/ snapshot of nmaconsistent is MIT. Third-party material inside the folders (for example R data sets, webR files, node_modules) keeps the licence stated there.

## Files at the top level

`README.md`, `SOURCES.json`, `EXCLUDED.md`, `MANIFEST.sha256` (SHA-256 of every file except itself),
`verify_bundle.py`, `.zenodo.json`, `LICENSE`, `.gitattributes` (`* -text`, so no line endings are converted).
