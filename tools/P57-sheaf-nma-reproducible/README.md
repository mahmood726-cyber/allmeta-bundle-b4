# sheaf-nma-reproducible

Validation archive for the sheaf-Laplacian inconsistency method of network meta-analysis (NMA) in the repository
`mahmood726-cyber/sheaf-nma` (commit d3db49a3100cdb983b259d56ca1891fe5d4da430, v0.2.0), against netmeta 3.7-0 (R 4.6.0).

- **Scope A** - the Python package `sheafnma/` (engine of the v0.2 draft `paper/sheafnma_v2.md`): `gii`, `edge_residuals`,
  `validate_network`, `design_by_treatment_chi2`, plus the draft's two orchestrators (power study, real-corpus run).
- **Scope B** - the web page `sheaf_nma.html` (v0.1 dashboard, unchanged in v0.2): its inline script run in Node.js as the page
  runs it (CSV text -> `parseContrastCSV` -> `buildNetwork` -> `sheafAnalysis`).
- Corrected engine: local branch `f1000/p57-sheafnma`, commits ff36166 (failing tests) and c84f83b (fix); not pushed.

## One command

    Rscript --no-environ R/validate.R              # rebuilds corpus and netmeta reference (must be byte-identical), scores the
                                                   # original and fixed captures, runs the planted defects, re-checks the trace
    Rscript --no-environ R/validate.R --recapture  # also re-runs both captures (Python with PYTHONHASHSEED=0, Node.js 24)

Exit status 0 = GATE PASS. Version checks fail closed (R 4.6.0, netmeta 3.7.0, meta 8.5.0, jsonlite 2.0.0); packages from the
default library or the folder named in `P57_RLIB`. The oracle rebuild takes about 5 minutes.

## What the method computes, and what it equals

Each contrast row e (study, treat1, treat2, effect, se) gives coboundary entries -1/se and +1/se; L = F'F; node values are the
weighted least-squares solution; r_e = (effect_e - fitted_e)/se_e; GII = sum r_e^2. This is the common-effect NMA fit with every
row treated as independent, so:

- **GII = netmeta common-effect Q (total = within-design + between-design heterogeneity)** for networks of two-arm studies:
  7 of 7 such networks agree at 1e-9 (checks A1, A2). It equals the between-designs Q ("Q inconsistency", `decomp.design`) only
  after pooling rows within design (check A5, 7/7). On unpooled study-level data the "Global Inconsistency Index" therefore
  contains within-design heterogeneity (e.g. Senn2013: GII 97.09 vs between-designs Q 22.53).
- **Multi-arm studies**: rows of one study are correlated; the engine ignores this, so GII != netmeta Q (e.g. Woods2010
  0.5696 vs 0.5688; Baker2009 84.72 vs 60.86). All 13 repository datasets contain at least one multi-arm study
  (12 per netmeta; netmeta refuses the 13th, Dong2013, as exported: a multi-arm study with an incomplete set of contrasts). The
  engine is common-effect only (no tau^2), so the random-effects multi-arm covariance (tau^2/2) does not arise.
- **Leverage identity**: on a comparison-pooled network, the netsplit common-effect direct-vs-indirect z of comparison e equals
  r_e / sqrt(1 - h_e) with h_e = netsplit's direct-evidence proportion (36/36 checks A3; also on every comparison of the 600
  localisation networks, maximum relative deviation 2.96e-12). The sheaf score |r_e| is |z| shrunk by sqrt(1 - h_e); a fixed threshold on |r_e| is a stricter,
  leverage-dependent threshold on |z|.
- **Web page**: pools rows per treatment pair and reports GII = Q/df, df = pairs - (n - 1); page GII x df = between-designs Q on
  two-arm networks (7/7, B1) - a different quantity from the Python GII under the same name.
- **`design_by_treatment_chi2` (original)** sums squared Bucher z over a fundamental cycle basis, ignoring loop correlation, floors
  df at 1, and builds the basis by iterating Python sets, so its value depends on the string hash seed. It equals the
  between-designs Q only on single-loop networks.

## Gate (checks in PREREG; tolerance 1e-9 relative to max(1, |R|))

| scoring | original engine + page | corrected |
|---|---|---|
| pre-registered (R03 unscorable) | 248 / 871 | 870 / 871 |
| with post hoc amendment A3 (inputs netmeta refuses must be refused) | 248 / 872 | 872 / 872 |

The corrected engine reaches its count on the 12 real multi-arm networks and S07/S08 **by refusing them** (fail closed), not by
computing a covariance-aware statistic. Planted defects (GII x (1+1e-8); one network removed; one residual sign flipped): 3 of 3
rejected. Oracle self-checks (Q = within + between; loop-free df = 0): 22/23; inside netmeta, Linde2016 (SEs rounded to 6 dp, 14
multi-arm studies) gives Q - (within + between) = 5.3e-6 (relative 5e-8). `results/oracle-selfchecks.csv`.

## Defects found and corrected (branch f1000/p57-sheafnma)

1. Multi-arm studies analysed as independent rows (silently wrong GII and residuals) -> refused in `validate_network`,
   `edge_residuals`/`gii` and the DBT comparator.
2. `design_by_treatment_chi2` != between-designs Q on networks with more than one loop, df floored at 1 on loop-free networks,
   hash-seed dependent -> replaced by the between-designs Q of the design decomposition (df may be 0, p = NaN then).
3. Web page: rows with se <= 0 dropped silently; disconnected networks returned node values 0 and finite numbers;
   multi-arm studies pooled per pair -> all three now raise an error.

## Paper-value trace (re-run with pinned seeds; `results/trace/`)

All 24 numbers of the v0.2 draft / methods note / README headline were reproduced at their printed precision (power study:
threshold 2.6912, Type-I 0.000, sensitivity 0.981 [0.832-1.000], specificity 0.945 [0.528-1.000], tau = 1.0 specificity
0.200-0.998, tau = 0.2 sensitivity 0.000-0.974; real corpus: 13, 13/13, 5 = 38.5%, 436, 70, 45.4%, 186/186, 12/250 = 4.8%,
250/436 = 57.3%, 12/506 = 2.4%). Reproduced is not the same as correct:

- **Simulator calibration**: the generator's per-study noise SD is 0.05 while the reported SE is 0.10-0.20; under tau = 0 the
  mean GII/df is 0.132-0.145 (calibrated value 1). Type-I 0.000 is a consequence. With noise SD = SE (sensitivity S1, threshold
  re-selected by the repository's own procedure = 3.1037): GII/df 0.977-1.011, tau = 0.5 sensitivity 0.902 (0.434-1.000),
  specificity 0.956 (0.737-0.998).
- The "held-out" training cell (6 treatments, 5 studies, tau = 0.5) is included in the tau = 0.5 means; without it 0.979 / 0.938.
- "Type-I error" in the draft is the per-edge false-positive rate, not the size of a test.
- Monte Carlo SE: at most 0.0126 (sensitivity, binomial, 1,000 reps) and 0.0077 (specificity, rep-clustered).
- **Claim C1** ("the design-by-treatment test did not reject in any of the 13"): the repository's statistic gives 13/13 with
  the hash seed of that run, but 12/13 in 28 of 100 hash seeds (Linde2016). netmeta's between-designs Q (common effect) rejects
  at 0.05 in Senn2013 (Q 22.53, df 7, p 0.002) and smokingcessation (Q 15.22, df 7, p 0.033); under random effects none rejects.
- The 13 datasets contain Franchini2012 and parkinson, which are the same 9 contrasts with different labels.
- netsplit in the real-corpus run is random-effects (a different model from the common-effect GII) and is run on networks
  whose multi-arm structure the sheaf statistic ignores.

## Localisation study (`results/loc/`)

Networks from the repository's own generator (L1) and from the calibrated copy (L2): 4, 6 or 8 treatments, all pairs
compared, one row per pair, 5 studies pooled per pair, one planted edge with tau_inc 0.5 or 1.0; seeds 1-50 per cell
(PREREG A6: 200 pre-registered, reduced for runtime before any result) = 300 + 300 networks.

| design | networks | planted edge = unique max of sheaf abs(r) | = unique max of netsplit abs(z), common | = unique min of netsplit p, random | same edge chosen (sheaf, netsplit common) | ties |
|---|---|---|---|---|---|---|
| L1 | 300 | 300 | 300 | 300 | 300 | 0 |
| L2 | 300 | 299 | 300 | 300 | 299 | 0 |

Leverage identity on every comparison of the 600 networks: maximum relative deviation 2.96e-12. In these complete networks the
leverages are similar across edges, so the two orderings almost coincide; a difference can only come from leverage (the one L2
network where they differ). These are large planted shifts in complete graphs; the counts do not describe sparse networks,
single loops (where no method can localise: all edges of one loop share the same netsplit z) or heterogeneous real data.

## Worked example (real data, CC BY)

Woods, Hawkins & Scott 2010, BMC Med Res Methodol 10:54 (PMC2906500), Table 1 mortality counts, typed from the article; licence
"Creative Commons Attribution License", read on the PMC article page and listed as "cc by" by Europe PMC (2026-11-03). The
repository's Woods2010 CSV equals the log odds ratios from these counts (max deviation 4e-15). netmeta Q (common) 0.5688 (df 2);
original engine GII 0.5696 (the 4-arm TRISTAN trial's covariance ignored); corrected engine refuses the network.
`results/worked_example.json`.

## Layout

| path | content |
|---|---|
| PREREG.md | pre-registration and amendments A1-A5 (A3-A5 post hoc) |
| app/original, app/fixed, app/fix.patch | snapshots (engine, page, analysis scripts, tests, draft) and diff |
| corpus/ | `build_corpus.R` output `corpus.json` (11 synthetic + 13 repository datasets), `real/` the repository CSVs |
| refs/oracle.json | netmeta 3.7-0 reference values |
| harness/ | `capture_py.py` (Scope A), `capture_page.cjs` (Scope B), trace, localisation and hash-seed scripts |
| R/ | `build_corpus.R`, `oracle.R`, `compare.R`, `validate.R`, `localisation.R`, `claims.R`, `worked_example.R`, `common.R` |
| captured/, results/ | captures; per-check tables, trace, localisation, claims, gate counts; the page's own test suite
  (`page_selftests.txt`: 70/71 original and fixed, the one failure is a tab-switch DOM check the simulated document cannot
  satisfy) and the repository pytest runs (57 original, 61 fixed) |
| expected/paper_values.json | every reported number with its source file |

## Limits

Not validated: the GII permutation test (`inference.py`; no external reference), Bucher per-loop p-values, the page's
eigen-decomposition, plots, exports (the page's R export omits study labels and fixes sm = "OR"), and the v0.1 manuscripts. The
page's built-in "Smoking Cessation (Hasselblad 1998)" example does not match the Hasselblad data (design counts differ) and was
not used. The page splits CSV on every comma; R04 study labels containing commas were relabelled for Scope B (PREREG A1).
Covariance-aware multi-arm handling (GLS, as in netmeta) is not implemented; refusing is the corrected behaviour pending a decision.

## Licences

Archive code MIT (as the source repository). Repository datasets come from netmeta (GPL >= 2) and the cited publications.
