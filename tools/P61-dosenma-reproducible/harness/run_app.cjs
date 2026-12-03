'use strict';
// node harness/run_app.cjs <pageDir> <corpus.json> <out.json> [idFilter]
// For every run in the corpus: open the page fresh, put the CSV into #csvInput, set the controls, call the click
// listener the page registered on #parseCsv; capture the page's own state; then click again (Q5 identity check).
// For Emax/Hill runs, also call the page's own fitModel() on each treatment's final points (Q4 input).
const fs = require('node:fs');
const { loadPage } = require('./page.cjs');

const MODE_TAU = { dl: 'dl', reml: 'reml', pm: 'pm', sj: 'sj', eb: 'eb' };

function setControls(doc, run, csv) {
  const g = (id) => { const e = doc.getElementById(id); if (!e) throw new Error('page has no #' + id); return e; };
  g('csvInput').value = csv;
  g('modelSelect').value = run.model;
  g('baselineToggle').checked = !!run.freeBaseline;
  g('randomEffectsToggle').checked = run.mode !== 'fe';
  if (run.mode !== 'fe') g('tau2Method').value = MODE_TAU[run.mode];
  g('multiArmToggle').checked = !!run.multiArm;
  g('referenceSelect').value = run.reference;
  g('targetDose').value = String(run.targetDose);
}

function num(x) { return (typeof x === 'number') ? (Number.isFinite(x) ? x : String(x)) : x; }
function clean(o) {
  if (Array.isArray(o)) return o.map(clean);
  if (o && typeof o === 'object') { const r = {}; for (const k of Object.keys(o)) r[k] = clean(o[k]); return r; }
  return num(o);
}

function snapshot(api, run) {
  const st = api.state;
  const fits = {};
  for (const [t, f] of Object.entries(st.fits)) {
    fits[t] = { model: f.model, e0: f.e0, slope: f.slope, emax: f.emax, ed50: f.ed50, hill: f.hill, shift: f.shift,
      betas: f.betas, knots: f.knots, powers: f.powers, includeIntercept: f.includeIntercept, sse: f.sse, n: f.n, k: f.k,
      df: f.df, aicc: f.aicc };
  }
  const rows = st.data.map(r => ({ study: r.study, treatment: r.treatment, dose: r.dose, effect: r.effect,
    baseWeight: r.baseWeight, weight: r.weight, studyOffset: r.studyOffset, tau2: r.tau2,
    fitted: st.fits[r.treatment] ? r.studyOffset + api.predictModel(st.fits[r.treatment], r.dose) : null }));
  const stats = st.lastStats.map(s => ({ treatment: s.treatment, target: s.target, model: s.model, piLow: s.piLow, piHigh: s.piHigh }));
  const out = { fits, rows, stats, tau2ByTreatment: { ...st.tau2ByTreatment }, targetDoseUsed: st.targetDose,
    reference: st.reference, relativeMode: st.relativeMode, warnings: [...(st.validation.warnings || [])] };
  if (run.kind === 'split') {
    const ref = st.fits.Placebo;
    out.nodes = {};
    for (const [t, f] of Object.entries(st.fits)) {
      if (t === 'Placebo') continue;
      const d = st.data.find(r => r.treatment === t).dose;
      out.nodes[t] = api.predictModel(f, d) - (ref ? api.predictModel(ref, 0) : 0);
    }
    out.placeboFitted = !!ref;
  }
  return clean(out);
}

async function main() {
  const [pageDir, corpusFile, outFile, filter] = process.argv.slice(2);
  const corpus = JSON.parse(fs.readFileSync(corpusFile, 'utf8'));
  const res = {};
  let n = 0;
  for (const run of corpus.runs) {
    if (filter && !run.id.includes(filter)) continue;
    const p = await loadPage(pageDir);
    const api = p.ctx.__p61;
    const parse = p.document.getElementById('parseCsv');
    const csv = corpus.datasets[run.dataset].csv;
    setControls(p.document, run, csv);
    parse.click();
    const first = snapshot(api, run);
    const s1 = JSON.stringify(first);
    // Q5: click again with identical inputs (the page state is NOT reset in between; this is what a user sees)
    setControls(p.document, run, csv);
    parse.click();
    const s2 = JSON.stringify(snapshot(api, run));
    first.q5_identical = (s1 === s2);
    // Q4 input (after Q5, so that it cannot disturb Q5): the page's own fitModel on each treatment's final points
    if (run.model === 'emax' || run.model === 'hill') {
      first.q4 = {};
      for (const t of Object.keys(api.state.fits)) {
        const pts = api.state.data.filter(r => r.treatment === t).map(r => ({ dose: r.dose, value: r.value, weight: r.weight }));
        const f = api.fitModel(pts, run.model);
        first.q4[t] = clean({ points: pts, sse: f ? f.sse : null, e0: f && f.e0, emax: f && f.emax, ed50: f && f.ed50, hill: f && f.hill });
      }
    }
    first.consoleErrors = p.consoleErrors.slice(0, 5);
    res[run.id] = first;
    n++;
    if (typeof global.gc === 'function') global.gc();   // memory only; no effect on results
  }
  fs.writeFileSync(outFile, JSON.stringify(res));
  console.log('captured ' + n + ' runs -> ' + outFile);
}
main().catch(e => { console.error(e); process.exit(1); });
