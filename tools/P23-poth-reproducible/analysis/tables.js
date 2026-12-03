// Builds results/table1.csv (checks by quantity, original vs fixed page), results/table2.csv (corpus) and
// expected/paper_values.json from the archived results and reference.   node analysis/tables.js   (from the archive root)
"use strict";
const fs = require("fs");
const J = (f) => JSON.parse(fs.readFileSync(f, "utf8"));
const ref = J("reference/reference.json"), before = J("results/results-original.json"), after = J("results/results-fixed.json");
const QTY = [
  ["POTH from P-scores, page (full precision)", (c) => /^page POTH/.test(c.what), "1e-9"],
  ["POTH from P-scores, engine call", (c) => /^engine POTH/.test(c.what), "1e-9"],
  ["Number of treatments", (c) => c.what === "n", "0"],
  ["Displayed POTH (3 decimals)", (c) => /^displayed/.test(c.what), "0"],
  ["Displayed table rows (label, value)", (c) => /^table row/.test(c.what), "0"],
  ["P-scores, allmeta NMA engine", (c) => /^NMA-engine P-score/.test(c.what), "1e-9"],
  ["POTH from NMA-engine P-scores", (c) => /^POTH from NMA/.test(c.what), "1e-9"],
  ["SUCRA from rank-probability matrix", (c) => /^SUCRA from rank/.test(c.what), "1e-9"],
  ["POTH from rank-probability matrix", (c) => /^POTH from rank matrix/.test(c.what), "1e-9"],
  ["Input handling (probes R1-R7)", (c) => /^R\d/.test(c.id), "0"],
];
const real = (r) => r.checks.filter((c) => !c.info_only);
const stat = (r, f) => { const s = real(r).filter(f); return { n: s.length, p: s.filter((c) => c.ok).length,
  m: s.some((c) => typeof c.diff === "number") ? Math.max(0, ...s.filter((c) => typeof c.diff === "number" && isFinite(c.diff)).map((c) => c.diff)) : "" }; };
const used = new Set(); const rows = [["quantity", "checks_before", "passed_before", "checks_after", "passed_after", "max_difference_before", "max_difference_after", "tolerance"]];
const tot = [0, 0, 0, 0];
for (const [q, f, tol] of QTY) {
  const b = stat(before, f), a = stat(after, f);
  real(after).filter(f).forEach((c) => used.add(c));
  rows.push([q, b.n, b.p, a.n, a.p, b.m === "" ? "" : b.m.toExponential(2), a.m === "" ? "" : a.m.toExponential(2), tol]);
  tot[0] += b.n; tot[1] += b.p; tot[2] += a.n; tot[3] += a.p;
}
if (used.size !== real(after).length) throw new Error("table 1 does not cover every check: " + used.size + " of " + real(after).length);
rows.push(["TOTAL", ...tot, "", "", ""]);
const csv = (R) => R.map((r) => r.map((x) => (/[",]/.test(String(x)) ? '"' + String(x).replace(/"/g, '""') + '"' : x)).join(",")).join("\n") + "\n";
fs.writeFileSync("results/table1.csv", csv(rows));
const t2 = [["dataset", "summary_measure", "contrasts", "treatments", "configurations"]];
for (const d of ref.datasets) t2.push([d.dataset, d.sm, d.n_contrasts, d.trts.length, ref.configs.filter((c) => c.dataset === d.dataset).length]);
for (const r of ref.refusals) t2.push([r.dataset, "OR", "", "", "0 (refused by netmeta)"]);
fs.writeFileSync("results/table2.csv", csv(t2));
const man = J("app/source-manifest.json");
const o1 = after.checks.find((c) => c.id === "O1" && c.info_only);
const pv = { original: { commit: man.snapshots.original.commit, passed: before.summary.passed, checks: before.summary.checks },
  fixed: { commit: man.snapshots.fixed.commit, commit_short: man.snapshots.fixed.commit.slice(0, 7), passed: after.summary.passed, checks: after.summary.checks,
    max_rel_diff: after.summary.max_rel_diff },
  configurations: ref.configs.length, rankable_datasets: ref.datasets.length, refused_datasets: ref.refusals.map((r) => r.dataset),
  probes: after.summary.probes, worked_example_W1_poth: ref.probes.find((p) => p.id === "W1").poth, O1_R_minus_app: o1.info,
  planted: ["P1", "P2", "P3"].map((p) => ({ plant: p, gate: J(`results/results-plant-${p}.json`).summary.gate })) };
fs.mkdirSync("expected", { recursive: true });
fs.writeFileSync("expected/paper_values.json", JSON.stringify(pv, null, 1) + "\n");
console.log(csv(rows)); console.log(csv(t2)); console.log(JSON.stringify(pv));
