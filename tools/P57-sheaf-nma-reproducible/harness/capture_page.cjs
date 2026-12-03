'use strict';
// Scope B capture: evaluates the web page's own inline script in a Node vm with a minimal simulated document and drives it
// as the page does: CSV text -> parseContrastCSV -> buildNetwork -> sheafAnalysis.  No statistic is computed here.
// node harness/capture_page.cjs <page.html> corpus/corpus.json <out.json>
const fs = require('node:fs'); const vm = require('node:vm');
const [pageFile, corpusFile, outFile] = process.argv.slice(2);
const html = fs.readFileSync(pageFile, 'utf8');
function el(id) { return { id, value: '', innerHTML: '', textContent: '', className: '', style: {}, dataset: {}, width: 800, height: 600,
  classList: { add() {}, remove() {}, toggle() {}, contains() { return false; } }, addEventListener() {}, removeEventListener() {},
  setAttribute() {}, getAttribute() { return null; }, querySelectorAll() { return []; }, querySelector() { return null; },
  appendChild() {}, focus() {}, getBoundingClientRect() { return { left: 0, top: 0, width: 800, height: 600 }; },
  getContext() { return new Proxy({}, { get: (t, k) => (k in t ? t[k] : () => ({ addColorStop() {} })), set: (t, k, v) => { t[k] = v; return true; } }); } }; }
const els = new Map();
const document = { readyState: 'complete', body: el('body'), documentElement: el('html'),
  getElementById(id) { if (!els.has(id)) els.set(id, el(id)); return els.get(id); },
  querySelectorAll() { return []; }, querySelector() { return null; }, addEventListener() {}, createElement(t) { return el(t); } };
const sandbox = { document, console: { log() {}, warn() {}, error() {} }, Math, JSON, Number, String, Array, Object, Set, Map, Date,
  Float64Array, isFinite, parseFloat, parseInt, Proxy, Error, setTimeout() {}, clearTimeout() {}, requestAnimationFrame() {},
  localStorage: { getItem() { return null; }, setItem() {}, removeItem() {} }, navigator: {}, location: { href: 'file://page' } };
sandbox.window = sandbox; sandbox.globalThis = sandbox;
const ctx = vm.createContext(sandbox);
const scripts = [...html.matchAll(/<script([^>]*)>([\s\S]*?)<\/script>/gi)];
if (scripts.length !== 1 || /\bsrc=/.test(scripts[0][1])) throw new Error('expected exactly one inline script');
vm.runInContext(scripts[0][2] + '\n;globalThis.__api = { parseContrastCSV, buildNetwork, sheafAnalysis };', ctx, { filename: 'page#inline' });
const api = sandbox.__api;
const corpus = JSON.parse(fs.readFileSync(corpusFile, 'utf8'));
const out = { engine: 'sheaf_nma.html inline script', networks: {} };
for (const n of corpus.networks) {
  // The page splits CSV lines on every comma (no quoting). Study labels do not enter the page's computation, so a comma in a
  // study label is replaced by ';' and counted (PREREG A1); a comma in a treatment name would change the network -> stop.
  let relabelled = 0;
  for (const r of n.rows) for (const k of ['treat1', 'treat2']) if (/[,"\t\r\n]/.test(String(r[k]))) throw new Error('CSV-unsafe treatment in ' + n.id);
  const lab = r => { const s = String(r.study); if (/[,"\t\r\n]/.test(s)) { relabelled++; return s.replace(/[,"\t\r\n]/g, ';'); } return s; };
  const csv = ['study,treat1,treat2,effect,se', ...n.rows.map(r => [lab(r), r.treat1, r.treat2, String(r.effect), String(r.se)].join(','))].join('\n');
  const rec = { study_labels_relabelled: relabelled };
  try {
    const contrasts = api.parseContrastCSV(csv);
    rec.n_rows_in = n.rows.length; rec.n_rows_parsed = contrasts.length;
    const net = api.buildNetwork(contrasts);
    const res = api.sheafAnalysis(net);
    const m = net.edges.length, nn = net.nodes.length;
    rec.ok = true; rec.gii = res.gii; rec.df = m - (nn - 1);
    rec.edges = net.edges.map((e, i) => ({ treat1: e.treat1, treat2: e.treat2, resid: res.edgeResiduals[i] }));
  } catch (e) { rec.ok = false; rec.error = String(e && e.message || e); }
  out.networks[n.id] = rec;
}
fs.writeFileSync(outFile, JSON.stringify(out, null, 1) + '\n');
console.log('captured', Object.keys(out.networks).length, 'networks');
