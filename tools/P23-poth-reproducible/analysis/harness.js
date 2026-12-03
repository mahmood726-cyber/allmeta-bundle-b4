// POTH validation harness (paper 23): runs the allmeta POTH page's own scripts in Node and compares with the R reference.
//   node analysis/harness.js --app <snapshot dir> --ref <reference.json> [--out results.json] [--plant P1|P2|P3]
// The snapshot dir holds poth/index.html with the files it loads (shared/, hub/). The page's <script> elements are run in
// document order in one vm context with a minimal simulated document; a read-only spy records the full-precision value
// returned by AlmPOTH.poth (the page shows 3 decimals). The NMA engine (shared/nma-multiarm-v1.js) is run in its own context.
// Prints "PASS N/N" (exit 0) only if every check passes and the configuration/probe list equals the reference list.
"use strict";
const fs = require("fs"), path = require("path"), vm = require("vm");
const arg = (k, d) => { const i = process.argv.indexOf("--" + k); return i > 0 ? process.argv[i + 1] : d; };
const APP = path.resolve(arg("app")), REF = JSON.parse(fs.readFileSync(arg("ref"), "utf8")), OUT = arg("out"), PLANT = arg("plant", "");
const TOL = 1e-9;

// ---------- page loader ----------
function loadPage() {
  const pageFile = path.join(APP, "poth", "index.html"), html = fs.readFileSync(pageFile, "utf8");
  const els = {}, el = (id) => (els[id] = els[id] || { id, value: "", innerHTML: "", _l: {}, addEventListener(t, f) { (this._l[t] = this._l[t] || []).push(f); } });
  ["data", "out", "btn-run", "btn-example"].forEach(el);
  const document = { readyState: "complete", getElementById: (id) => els[id] || null, querySelectorAll: () => [], addEventListener() {} };
  const ctx = vm.createContext({ document, console, Math, JSON, isFinite, parseFloat, Number, String, Array, Object });
  ctx.window = ctx; ctx.globalThis = ctx;
  const spy = { calls: [] };
  const re = /<script\b([^>]*)>([\s\S]*?)<\/script>/g; let m, scripts = [];
  while ((m = re.exec(html))) {
    const src = (m[1].match(/\bsrc\s*=\s*["']([^"']+)["']/) || [])[1];
    if (src) scripts.push({ name: src, code: fs.readFileSync(path.resolve(path.dirname(pageFile), src), "utf8") });
    else scripts.push({ name: "inline", code: m[2] });
  }
  for (const s of scripts) {
    vm.runInContext(s.code, ctx, { filename: s.name });
    if (ctx.AlmPOTH && !ctx.AlmPOTH.__spy) {
      const orig = ctx.AlmPOTH.poth;
      ctx.AlmPOTH.poth = function (v) { const r = orig.apply(this, arguments); spy.calls.push({ input: Array.from(v), result: r }); return r; };
      ctx.AlmPOTH.__spy = true; spy.orig = orig;
    }
  }
  const unesc = (s) => s.replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&amp;/g, "&");
  return {
    scripts: scripts.map((s) => s.name), engine: { poth: spy.orig, sucraFromRankProbs: ctx.AlmPOTH.sucraFromRankProbs },
    run(text) {
      spy.calls = []; els.data.value = text; (els.data._l.input || []).forEach((f) => f({ target: els.data }));
      const h = els.out.innerHTML, big = h.match(/<div class='big (\w+)'>([^<]*)<\/div>/);
      const rows = []; const tb = (h.match(/<tbody>([\s\S]*?)<\/tbody>/) || [])[1] || "";
      const rr = /<tr><td>([\s\S]*?)<\/td><td>([\s\S]*?)<\/td>/g; let q; while ((q = rr.exec(tb))) rows.push([unesc(q[1]), q[2]]);
      const nm = h.match(/n = (\d+) treatments/);
      const last = spy.calls.length ? spy.calls[spy.calls.length - 1] : null;
      return { html: h, shown: !!big, band: big && big[1], text: big && big[2], rows, n: nm ? Number(nm[1]) : null,
        poth: last && last.result ? last.result.poth : null, input: last ? last.input : null };
    },
  };
}
function loadNmaEngine() {
  const ctx = vm.createContext({ console, Math, JSON, isFinite, Number, String, Array, Object }); ctx.window = ctx; ctx.globalThis = ctx;
  vm.runInContext(fs.readFileSync(path.join(APP, "shared", "nma-multiarm-v1.js"), "utf8"), ctx, { filename: "nma-multiarm-v1.js" });
  return ctx.AlmNmaMultiarm;
}

// ---------- checks ----------
const checks = [];
const rel = (a, r) => Math.abs(a - r) / Math.max(1, Math.abs(r));
function num(id, what, app, r) { const d = typeof app === "number" && isFinite(app) ? rel(app, r) : Infinity; checks.push({ id, what, app, ref: r, diff: d, ok: d <= TOL }); }
function exact(id, what, app, r) { checks.push({ id, what, app, ref: r, ok: JSON.stringify(app) === JSON.stringify(r) }); }
function bool(id, what, ok, detail) { checks.push({ id, what, ok: !!ok, detail }); }
const f3 = (x) => x.toFixed(3); // the R side uses sprintf("%.3f"); see PREREG (ties at the 4th decimal are flagged by the R script)
const p17 = (x) => Number(x).toPrecision(17);
const plantRel = (x) => x * (1 + 1e-8);

const page = loadPage(), E = loadNmaEngine();
const seen = [];

function pageVectorChecks(id, values, trts, refPoth, typed, opts = {}) {
  const lines = values.map((v, i) => (typed ? typed[i] : p17(v)) + ", " + trts[i]).join("\n");
  const o = page.run(lines);
  let appPoth = o.poth, direct = page.engine.poth(values.slice()).poth;
  if (PLANT === "P1" && id === REF.configs[0].id) appPoth = plantRel(appPoth);
  const target = opts.expectPoth !== undefined ? opts.expectPoth : refPoth;
  num(id, "page POTH (full precision)", appPoth, target);
  num(id, "engine POTH (direct call)", direct, target);
  exact(id, "n", o.n, values.length);
  exact(id, "displayed POTH (3 d.p.)", o.text, f3(target));
  const ord = values.map((v, i) => ({ v, i })).sort((a, b) => b.v - a.v); // stable: ties keep input order
  ord.forEach((x, k) => exact(id, "table row " + (k + 1), o.rows[k] || null, [trts[x.i], f3(x.v)]));
  return o;
}

// Scope 1 + 2 + 3 over the netmeta corpus
for (const c of REF.configs) {
  if (PLANT === "P2" && c === REF.configs[REF.configs.length - 1]) continue; // planted: drop one configuration
  seen.push(c.id);
  pageVectorChecks(c.id, c.pscore, c.trts, c.poth_netrank);
  // scope 2: allmeta NMA engine -> POTH
  const ds = REF.datasets.find((d) => d.dataset === c.dataset);
  const rows = ds.contrasts.map((k) => ({ study: k.studlab, t1: k.treat2, t2: k.treat1, est: k.TE, se: k.seTE }));
  const a = E.analyse(rows, { smallValues: c.small_values });
  if (!a.ok) { bool(c.id, "NMA engine fit", false, a.error); continue; }
  const ps = c.trts.map((t) => { const i = a.treatments.indexOf(t); return i < 0 ? NaN : (c.pooled === "common" ? a.pscore.common : a.pscore.random)[i]; });
  if (PLANT === "P3" && c === REF.configs[0]) ps[0] = plantRel(ps[0]);
  ps.forEach((v, i) => num(c.id, "NMA-engine P-score " + c.trts[i], v, c.netmeta_pscore[i]));
  num(c.id, "POTH from NMA-engine P-scores", page.engine.poth(ps).poth, c.poth_netmeta);
  // scope 3: rank-probability matrix -> SUCRA -> POTH
  const s = page.engine.sucraFromRankProbs(c.rank_matrix);
  s.forEach((v, i) => num(c.id, "SUCRA from rank matrix " + c.trts[i], v, c.rank_sucra[i]));
  const pm = page.engine.poth(s).poth;
  num(c.id, "POTH from rank matrix (vs poth(matrix))", pm, c.poth_rank_matrix);
  num(c.id, "POTH from rank matrix (vs poth(rankogram))", pm, c.poth_rankogram);
}

// Edge, worked-example and off-centre probes
for (const p of REF.probes) {
  seen.push(p.id);
  if (p.kind === "matrix") {
    const s = page.engine.sucraFromRankProbs(p.rank_matrix);
    s.forEach((v, i) => num(p.id, "SUCRA from rank matrix " + p.trts[i], v, p.rank_sucra[i]));
    num(p.id, "POTH from rank matrix", page.engine.poth(s).poth, p.poth);
    continue;
  }
  const typed = p.typed ? p.typed : p.page_scale === 100 ? p.values.map((v) => p17(v * 100)) : null;
  if (p.id === "O1") { // stated convention difference: app = R - 12(n-1)/(n(n+1)) * (sum - n/2), checked as an identity
    const n = p.n, expect = p.poth - 12 * (n - 1) / (n * (n + 1)) * (p.ranking_sum - n / 2);
    pageVectorChecks(p.id, p.values, p.trts, p.poth, typed, { expectPoth: expect });
    checks.push({ id: p.id, what: "R minus app (reported, not a check)", info: p.poth - expect, ok: true, info_only: true });
  } else pageVectorChecks(p.id, p.values, p.trts, p.poth, typed);
}

// Refusal / input probes (page only)
const R = [
  ["R1", "0.7, A", (o) => !o.shown, "one value: page refuses"],
  ["R2", "", (o) => !o.shown, "empty input: page refuses"],
  ["R3", "0.4oops, A\n0.6, B\n0.5, C", (o) => !o.shown || !(o.input || []).includes(0.4), "'0.4oops' is not read as a number"],
  ["R4", "0.7, A\nfoo, B\n0.3, C\n0.5, D", (o) => !o.shown && /line 2/.test(o.html), "a non-numeric line does not silently change n"],
  ["R5a", "-0.1, A\n0.6, B\n0.5, C", (o) => !o.shown && /line 1/.test(o.html), "negative value is not silently altered"],
  ["R5b", "50, A\n120, B\n30, C", (o) => !o.shown && /line 2/.test(o.html), "value > 100 on the percent scale is not silently altered"],
  // PREREG amendment A2 (added after the first results, while reviewing the fix): letter-O typo; values typed with a % sign
  ["R6", "68.4, A\n62.7, B\n4O.4, C\n26, D", (o) => !o.shown && /line 3/.test(o.html), "'4O.4' (letter O) is not read as 4"],
  ["R7", "68.4%, ISDN\n62.7%, Nitroglycerin\n66.2%, nitroprusside\n36.3%, rhBNP\n40.4%, Urapidil\n26%, placebo",
    (o) => o.shown && o.n === 6 && Math.abs(o.poth - REF.probes.find((p) => p.id === "W1").poth) <= TOL, "values with a % sign give the W1 POTH"],
];
for (const [id, text, pass, what] of R) { seen.push(id); const o = page.run(text); bool(id, what, pass(o), o.html.replace(/<[^>]+>/g, " ").replace(/\s+/g, " ").trim().slice(0, 200)); }

// ---------- gate ----------
const expected = REF.configs.map((c) => c.id).concat(REF.probes.map((p) => p.id), R.map((r) => r[0]));
const listOk = JSON.stringify(seen) === JSON.stringify(expected);
const real = checks.filter((c) => !c.info_only), passed = real.filter((c) => c.ok).length;
const maxDiff = Math.max(0, ...real.filter((c) => typeof c.diff === "number" && isFinite(c.diff)).map((c) => c.diff));
const ok = listOk && passed === real.length;
const summary = { app: path.relative(process.cwd(), APP).replace(/\\/g, "/"), plant: PLANT || null, scripts: page.scripts, configurations: REF.configs.length, probes: REF.probes.length + R.length,
  expected_items: expected.length, seen_items: seen.length, list_ok: listOk, checks: real.length, passed, max_rel_diff: maxDiff, gate: ok ? "PASS" : "FAIL" };
if (OUT) fs.writeFileSync(OUT, JSON.stringify({ summary, failures: real.filter((c) => !c.ok), checks }, null, 1));
for (const f of real.filter((c) => !c.ok).slice(0, 40)) console.log("  FAIL", f.id, "|", f.what, "| app", JSON.stringify(f.app), "ref", JSON.stringify(f.ref), f.detail ? "| " + f.detail : "");
if (!listOk) console.log("  FAIL configuration/probe list differs from reference: expected", expected.length, "items, saw", seen.length);
console.log(`${summary.gate} ${passed}/${real.length} checks; ${seen.length}/${expected.length} configurations+probes; max normalised difference ${maxDiff.toExponential(2)}${PLANT ? " [planted " + PLANT + "]" : ""}`);
process.exit(ok ? 0 : 1);
