'use strict';
// Re-run of comprehensive_feature_test_v2.py (the source of the "79/79" claim) without Selenium:
// the same JavaScript assertions, the same XPath tab clicks, the same sample-data step and the same button / canvas /
// console checks, executed in headless Microsoft Edge through the DevTools protocol (Node.js built-in WebSocket).
// node harness/test79_cdp.cjs <pageDir> <out.json> <edgeProfileDir (outside the archive; deleted at the end)>
const fs = require('node:fs');
const path = require('node:path');
const http = require('node:http');
const { spawn } = require('node:child_process');

const EDGE = 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const PORT_HTTP = 8772, PORT_CDP = 9361;
const sleep = (ms) => new Promise(r => setTimeout(r, ms));
const TYPES = { '.html': 'text/html', '.js': 'text/javascript', '.wasm': 'application/wasm', '.css': 'text/css', '.json': 'application/json', '.png': 'image/png' };

// Assertions copied verbatim from comprehensive_feature_test_v2.py (category, name, expression, value-on-exception)
const T = [];
const add = (cat, list, onErr = false) => list.forEach(([n, e]) => T.push({ cat, name: n, expr: e, onErr }));
add('data_handling', [
  ['Validation: Empty arrays', "EdgeCaseHandler.validatePaired([], []).valid === false"],
  ['Validation: Mismatched lengths', "EdgeCaseHandler.validatePaired([1,2], [0.1]).valid === false"],
  ['Validation: Zero SE rejection', "EdgeCaseHandler.validatePaired([1,2,3], [0.1, 0, 0.2]).valid === false"],
  ['Validation: Negative SE rejection', "EdgeCaseHandler.validatePaired([1,2,3], [0.1, -0.1, 0.2]).valid === false"],
  ['Validation: Valid data accepted', "EdgeCaseHandler.validatePaired([1,2,3], [0.1, 0.2, 0.3]).valid === true"],
  ['Validation: NaN effect rejection', "EdgeCaseHandler.validatePaired([NaN, 2, 3], [0.1, 0.2, 0.3]).valid === false"],
  ['Validation: Infinity rejection', "EdgeCaseHandler.validatePaired([Infinity, 2, 3], [0.1, 0.2, 0.3]).valid === false"]]);
const DR = [
  ['DoseResponseModels exists', "typeof window.DoseResponseModels !== 'undefined'"],
  ['Linear model', "typeof window.DoseResponseModels?.linear === 'function'"],
  ['Emax model', "typeof window.DoseResponseModels?.emax === 'function'"],
  ['Quadratic model', "typeof window.DoseResponseModels?.quadratic === 'function'"],
  ['Dose chart exists', "document.getElementById('doseChart') !== null"],
  ['GaussianProcess DR', "typeof window.GaussianProcessDoseResponse !== 'undefined'"],
  ['OptimalDoseFinder', "typeof window.OptimalDoseFinder !== 'undefined'"]];
const RANK = [
  ['RankingAnalysis exists', "typeof window.RankingAnalysis !== 'undefined'"],
  ['SUCRA calculation', "typeof window.calculateSUCRA === 'function' || typeof window.RankingAnalysis?.calculateSUCRA === 'function'"],
  ['P-score calculation', "typeof window.calculatePScore === 'function' || typeof window.RankingAnalysis?.calculatePScore === 'function'"],
  ['Rank chart exists', "document.getElementById('rankChart') !== null"]];
const NET = [
  ['Network chart exists', "document.getElementById('networkChart') !== null"],
  ['NetworkVisualization', "typeof window.NetworkVisualization !== 'undefined'"],
  ['renderNetwork function', "typeof window.renderNetwork === 'function' || typeof window.NetworkVisualization?.renderNetwork === 'function'"],
  ['ComponentNMA', "typeof window.ComponentNMA !== 'undefined'"],
  ['TransitivityAssessment', "typeof window.TransitivityAssessment !== 'undefined'"]];
const BIAS = [
  ["Egger's test", "typeof EggerTest !== 'undefined'"],
  ['Begg-Mazumdar test', "typeof BeggMazumdarTest !== 'undefined'"],
  ['Trim and Fill', "typeof TrimAndFill !== 'undefined'"],
  ["Peters' test", "typeof PetersTest !== 'undefined'"],
  ['PET-PEESE', "typeof PETPEESE !== 'undefined'"],
  ['Z-Curve analysis', "typeof ZCurveAnalysis !== 'undefined'"],
  ['SelectionModelComparison', "typeof window.SelectionModelComparison !== 'undefined'"],
  ['ContourFunnelPlot', "typeof window.ContourFunnelPlot !== 'undefined'"],
  ['Bias chart exists', "document.getElementById('biasChart') !== null"],
  ['Egger test execution', "new EggerTest([-0.5,-0.3,-0.7,-0.4,-0.6],[0.1,0.15,0.12,0.11,0.13]).run().intercept !== undefined"],
  ['Begg test execution', "new BeggMazumdarTest([-0.5,-0.3,-0.7,-0.4],[0.1,0.15,0.12,0.11]).test().tau !== undefined"],
  ['Trim-Fill execution', "new TrimAndFill([-0.5,-0.3,-0.7,-0.4],[0.1,0.15,0.12,0.11]).run().adjusted !== undefined"]];
const DIAG = [
  ['Influence diagnostics', "typeof InfluenceDiagnostics !== 'undefined'"],
  ['Leave-one-out analysis', "typeof LeaveOneOutBias !== 'undefined'"],
  ['Cumulative meta-analysis', "typeof CumulativeMetaAnalysis !== 'undefined'"],
  ['Model fit statistics', "typeof ModelFitStatistics !== 'undefined'"],
  ['Diagnostics chart exists', "document.getElementById('diagnosticsChart') !== null"],
  ['Influence analysis', "new InfluenceDiagnostics([-0.5,-0.3,-0.7,-0.4],[0.1,0.15,0.12,0.11]).run().cooksDistance !== undefined"],
  ['Model fit stats', "new ModelFitStatistics([-0.5,-0.3,-0.7],[0.1,0.15,0.12]).run().fixed !== undefined"],
  ['Cumulative MA', "new CumulativeMetaAnalysis([-0.5,-0.3,-0.7],[0.1,0.15,0.12]).run() !== undefined"]];
const STAT = [
  ['Normal CDF', "Math.abs(StatUtils.normalCDF(1.96) - 0.975) < 0.01"],
  ['Normal quantile', "Math.abs(StatUtils.normalQuantile(0.975) - 1.96) < 0.01"],
  ['t-distribution CDF', "Math.abs(StatUtils.tCDF(0, 10) - 0.5) < 0.01"],
  ['Chi-square CDF', "StatUtils.chiSquareCDF(10, 5) > 0.9"],
  ['DLEstimator exists', "typeof window.DLEstimator !== 'undefined'"],
  ['DLEstimator.calculate', "typeof window.DLEstimator?.calculate === 'function'"],
  ['REML estimator', "typeof REMLEstimator !== 'undefined'"],
  ['Bootstrap CI', "typeof BootstrapCI !== 'undefined'"],
  ['Validation suite', "typeof ValidationSuite !== 'undefined'"],
  ['predictionInterval', "typeof window.predictionInterval === 'function'"],
  ['hartungKnappAdjustment', "typeof window.hartungKnappAdjustment === 'function'"],
  ['DL calculation works', "(function(){ var r = window.DLEstimator.calculate([-0.5,-0.3,-0.7,-0.4,-0.6],[0.1,0.15,0.12,0.11,0.13]); return r && r.effect !== undefined; })()"],
  ['ValidationSuite.validateDL', "ValidationSuite.validateDL().passed === true"]];
const EXPORT = [
  ['ExportManager exists', "typeof window.ExportManager !== 'undefined'"],
  ['exportToCSV function', "typeof window.exportToCSV === 'function' || typeof window.ExportManager?.exportToCSV === 'function'"],
  ['exportToPNG function', "typeof window.exportToPNG === 'function' || typeof window.ExportManager?.exportToPNG === 'function'"],
  ['exportSummaryCsv', "typeof window.exportSummaryCsv === 'function'"],
  ['exportCharts', "typeof window.exportCharts === 'function'"],
  ['exportJson', "typeof window.exportJson === 'function'"]];
const ADV = [
  ['NMAStudio namespace', "typeof window.NMAStudio !== 'undefined'"],
  ['DesignByTreatmentInteraction', "typeof window.DesignByTreatmentInteraction !== 'undefined'"],
  ['Bootstrap CI execution', "new BootstrapCI([-0.5,-0.3,-0.7],[0.1,0.15,0.12],{nBoot:20}).run().effect !== undefined"],
  ['REML estimation', "typeof REMLEstimator.estimate === 'function' || typeof REMLEstimator !== 'undefined'"]];
const ERR = [
  ['Handles empty input', "EdgeCaseHandler.validatePaired([], []).error !== undefined"],
  ['Handles null input', "EdgeCaseHandler.validatePaired(null, null).valid === false"],
  ['Handles single study', "EdgeCaseHandler.validatePaired([1], [0.1]).valid === false"],
  ['Returns error message', "EdgeCaseHandler.validatePaired([1,2], [0, 0.1]).error.includes('SE')"]];

// what each assertion actually tests (for judging the "against R" wording)
function kind(name, expr) {
  if (/typeof|!== null/.test(expr) && !/new |\.calculate\(|validateDL/.test(expr)) return 'exists';
  if (/Math\.abs\(StatUtils|chiSquareCDF\(10, 5\) > 0\.9/.test(expr)) return 'numeric vs a constant (tolerance 0.01)';
  if (/validateDL\(\)/.test(expr)) return 'page self-check (ValidationSuite)';
  if (/validatePaired/.test(expr)) return 'input validation';
  return 'runs without error (result defined)';
}

function serve(dir) {
  const srv = http.createServer((req, res) => {
    const u = decodeURIComponent(req.url.split('?')[0]); const f = path.join(dir, u === '/' ? 'index.html' : u);
    if (!f.startsWith(path.resolve(dir)) || !fs.existsSync(f) || fs.statSync(f).isDirectory()) { res.writeHead(404); res.end(); return; }
    res.writeHead(200, { 'Content-Type': TYPES[path.extname(f)] || 'application/octet-stream' }); res.end(fs.readFileSync(f));
  });
  return new Promise(r => srv.listen(PORT_HTTP, '127.0.0.1', () => r(srv)));
}

async function cdpConnect() {
  for (let i = 0; i < 100; i++) {
    try {
      const list = await (await fetch(`http://127.0.0.1:${PORT_CDP}/json`)).json();
      const pg = list.find(t => t.type === 'page'); if (pg) return pg.webSocketDebuggerUrl;
    } catch (_) {}
    await sleep(200);
  }
  throw new Error('Edge DevTools endpoint not reachable');
}

async function main() {
  const [pageDir, outFile, profile] = process.argv.slice(2);
  const srv = await serve(path.resolve(pageDir));
  fs.mkdirSync(profile, { recursive: true });
  const edge = spawn(EDGE, ['--headless=new', '--disable-gpu', '--window-size=1920,1080', '--no-sandbox', '--disable-dev-shm-usage',
    '--disable-extensions', `--remote-debugging-port=${PORT_CDP}`, `--user-data-dir=${profile}`, '--no-first-run', '--disable-background-networking', '--disable-component-update', '--disable-sync', 'about:blank'], { stdio: 'ignore' });
  const results = { edge_pid: edge.pid };
  try {
    const ws = new WebSocket(await cdpConnect());
    await new Promise((r, j) => { ws.onopen = r; ws.onerror = j; });
    let id = 0; const pending = new Map(); const severe = [];
    ws.onmessage = (ev) => {
      const m = JSON.parse(ev.data);
      if (m.id && pending.has(m.id)) { pending.get(m.id)(m); pending.delete(m.id); return; }
      if (m.method === 'Page.javascriptDialogOpening') send('Page.handleJavaScriptDialog', { accept: true });
      if (m.method === 'Runtime.consoleAPICalled' && m.params.type === 'error') severe.push(m.params.args.map(a => a.value ?? a.description ?? '').join(' '));
      if (m.method === 'Runtime.exceptionThrown') severe.push(m.params.exceptionDetails.exception?.description || m.params.exceptionDetails.text);
      if (m.method === 'Log.entryAdded' && m.params.entry.level === 'error') severe.push(m.params.entry.text + ' ' + (m.params.entry.url || ''));
    };
    const send = (method, params = {}) => new Promise(r => { const k = ++id; pending.set(k, r); ws.send(JSON.stringify({ id: k, method, params })); });
    const ev = async (expr) => (await send('Runtime.evaluate', { expression: expr, returnByValue: true, awaitPromise: true })).result?.result?.value;
    await send('Page.enable'); await send('Runtime.enable'); await send('Log.enable'); await send('Network.enable');
    // no downloads from the internet in this lane: CDN scripts (chart.js, docx) are blocked; the page runs without them
    await send('Network.setBlockedURLs', { urls: ['*://cdn.jsdelivr.net/*', '*://cdn.plot.ly/*', '*://unpkg.com/*', '*://webr.r-wasm.org/*'] });
    results.blocked = ['cdn.jsdelivr.net', 'cdn.plot.ly', 'unpkg.com', 'webr.r-wasm.org'];
    await send('Page.navigate', { url: `http://127.0.0.1:${PORT_HTTP}/index.html` });
    await sleep(3000);
    const title = await ev('document.title');
    const R = { data_handling: [], dose_response_tab: [], ranking_tab: [], network_tab: [], bias_tab: [], diagnostics_tab: [],
      statistical_functions: [], ui_elements: [], export_features: [], error_handling: [], advanced_features: [] };
    R.ui_elements.push({ test: 'App Load', passed: true, detail: title, kind: 'always true in the original script' });
    // [2.1] sample data: same XPath selectors; the original marks this passed whether a button was found or data were injected
    const clicked = await ev(`(function(){ const sels = [
      "//button[contains(translate(text(), 'ABCDEFGHIJKLMNOPQRSTUVWXYZ', 'abcdefghijklmnopqrstuvwxyz'), 'sample')]",
      "//button[contains(@id, 'sample') or contains(@id, 'Sample')]", "//button[@id='loadSample']", "//button[contains(text(), 'Load')]"];
      for (const s of sels) { const it = document.evaluate(s, document, null, XPathResult.ORDERED_NODE_SNAPSHOT_TYPE, null);
        for (let i = 0; i < it.snapshotLength; i++) { const b = it.snapshotItem(i); const t = (b.innerText || '').toLowerCase();
          if (t.includes('sample') || t.includes('load')) { b.click(); return 'clicked: ' + (b.id || t.slice(0, 30)); } } }
      return 'injected'; })()`);
    await sleep(1000);
    R.data_handling.push({ test: 'Load Sample Data', passed: true, detail: clicked, kind: 'always true in the original script' });
    const tab = (word) => ev(`(function(){ const it = document.evaluate("//button[contains(text(), '${word.toUpperCase()}') or contains(text(), '${word}')]", document, null, XPathResult.FIRST_ORDERED_NODE_TYPE, null).singleNodeValue; if (it) it.click(); return !!it; })()`);
    const runList = async (cat, list, onErr = false) => {
      for (const [n, e] of list) {
        const v = await ev(`(function(){ try { return ${e}; } catch(e) { return ${onErr}; } })()`);
        R[cat].push({ test: n, passed: !!v, detail: '', kind: kind(n, e), expression: e });
      }
    };
    await runList('data_handling', T.map(t => [t.name.replace('Validation: ', 'Validation: '), t.expr]));
    await tab('Dose'); await sleep(500); await runList('dose_response_tab', DR);
    await tab('Rank'); await sleep(500); await runList('ranking_tab', RANK);
    await tab('Network'); await sleep(500); await runList('network_tab', NET);
    await tab('Bias'); await sleep(500); await runList('bias_tab', BIAS);
    await tab('Diag'); await sleep(500); await runList('diagnostics_tab', DIAG);
    await runList('statistical_functions', STAT);
    // UI elements
    const notif = await ev(`(function(){ try { showNotification('Test notification', 'success'); return 'ok'; } catch(e) { return 'error: ' + e.message; } })()`);
    await sleep(500);
    if (notif === 'ok') { const c = await ev("document.getElementById('notification-container') !== null"); R.ui_elements.push({ test: 'Notification system', passed: !!c, detail: '', kind: 'exists' }); }
    else R.ui_elements.push({ test: 'Notification system', passed: false, detail: notif, kind: 'exists' });
    const nbtn = await ev(`Array.from(document.querySelectorAll('button')).filter(b => { const s = getComputedStyle(b); return b.getClientRects().length > 0 && s.visibility !== 'hidden' && s.display !== 'none' && !b.disabled; }).length`);
    R.ui_elements.push({ test: 'Functional buttons', passed: nbtn > 50, detail: nbtn + ' buttons', kind: 'count > 50 (displayed approximated by getClientRects/visibility)' });
    const canv = await ev("Array.from(document.querySelectorAll('canvas')).map(c => c.id || 'unnamed')");
    for (const c of canv) R.ui_elements.push({ test: 'Canvas: ' + c, passed: true, detail: 'exists', kind: 'always true per canvas present' });
    await runList('export_features', EXPORT);
    await runList('advanced_features', ADV);
    await runList('error_handling', ERR, true);
    const ignore = ['favicon', 'wasm', 'WebAssembly', 'net::ERR', 'atob', 'msn.com', 'assets.msn', 'microsoft', 'bing.com', 'edgeChromium'];
    results.console_errors = severe.filter(m => !ignore.some(p => m.toLowerCase().includes(p.toLowerCase()))).map(m => m.slice(0, 200));
    results.console_errors_all = severe.map(m => m.slice(0, 200));
    let pass = 0, tot = 0; const byKind = {};
    for (const cat of Object.keys(R)) for (const t of R[cat]) { tot++; if (t.passed) pass++; byKind[t.kind] = (byKind[t.kind] || 0) + 1; }
    results.categories = R; results.passed = pass; results.total = tot; results.by_kind = byKind; results.title = title;
    results.r_comparisons = 0;  // no assertion compares a page value with an R value
    ws.close();
  } finally {
    try { const v = await (await fetch(`http://127.0.0.1:${PORT_CDP}/json/version`)).json();
      const bw = new WebSocket(v.webSocketDebuggerUrl); await new Promise((r, j) => { bw.onopen = r; bw.onerror = j; });
      bw.send(JSON.stringify({ id: 1, method: 'Browser.close' })); await sleep(1500); } catch (_) {}
    try { edge.kill(); } catch (_) {}
    srv.close(); await sleep(1500);
    try { fs.rmSync(profile, { recursive: true, force: true }); } catch (_) {}
  }
  fs.writeFileSync(outFile, JSON.stringify(results, null, 1));
  console.log(`79-test re-run: ${results.passed}/${results.total} passed; console errors (filtered as the original): ${results.console_errors.length}; edge pid ${results.edge_pid}`);
  console.log('assertion kinds: ' + JSON.stringify(results.by_kind));
}
main().catch(e => { console.error(e); process.exit(1); });
