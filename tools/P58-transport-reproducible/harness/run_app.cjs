'use strict';
// node harness/run_app.cjs <app variant dir> <corpus.json> <out.json>
// Fills each page's own input fields with a corpus configuration, presses run through the page's test hook and
// records what the page's engine returned (or the message the page showed when it refused).
const fs = require('node:fs');
const path = require('node:path');
const { loadPage } = require('./page.cjs');

const [appDir, corpusFile, outFile] = process.argv.slice(2);
const corpus = JSON.parse(fs.readFileSync(corpusFile, 'utf8'));
const S = (x) => String(x);           // shortest round-trip representation of the double

function strip(html) { return String(html).replace(/<[^>]+>/g, ' ').replace(/\s+/g, ' ').trim(); }

const out = { harness: 'harness/run_app.cjs', node: process.version, app: path.basename(appDir), at: {}, tn: {}, loaded: {} };

const atFile = path.join(appDir, 'allmeta', 'transportability', 'index.html');
for (const c of corpus.at) {
  const pg = loadPage(atFile);              // fresh page per configuration
  out.loaded.at = pg.loaded;
  const d = pg.document;
  d.getElementById('f-data').value = c.rows.map(r => [r.label, S(r.est), S(r.se), S(r.x)].join(', ')).join('\n');
  d.getElementById('f-target').value = S(c.target);
  d.getElementById('f-modname').value = 'x';
  d.getElementById('f-log').checked = false;
  let r = null, err = null;
  try { r = pg.ctx.window.__almTransport.run(); } catch (e) { err = String(e && e.stack || e); }
  out.at[c.id] = r ? { refused: false, result: r } : { refused: true, message: err || strip(d.getElementById('result').innerHTML) };
}

const tnFile = path.join(appDir, 'allmeta', 'transported-nma', 'index.html');
for (const c of corpus.tn) {
  c.covnames = [].concat(c.covnames);   // a one-element array is written as a scalar by jsonlite auto_unbox
  const pg = loadPage(tnFile);
  out.loaded.tn = pg.loaded;
  const d = pg.document;
  d.getElementById('f-contrasts').value = c.rows.map(r => [r.study, r.trtA, r.trtB, S(r.yi), S(r.sei)].join(', ')).join('\n');
  d.getElementById('f-cov').value = [['study'].concat(c.covnames).join(', ')]
    .concat(c.cov.map(r => [r.study].concat(c.covnames.map(n => S(r[n]))).join(', '))).join('\n');
  d.getElementById('f-target').value = Object.keys(c.target).map(k => k + '=' + S(c.target[k])).join(', ');
  d.getElementById('f-ref').value = c.ref;
  d.getElementById('f-higher').checked = !!c.higher;
  let r = null, err = null;
  try { r = pg.ctx.window.__almTransportedNMA.run(); } catch (e) { err = String(e && e.stack || e); }
  out.tn[c.id] = r ? { refused: false, reference_used: d.getElementById('f-ref').value, result: r }
                   : { refused: true, message: err || strip(d.getElementById('result').innerHTML) };
}

fs.writeFileSync(outFile, JSON.stringify(out));
console.log(`captured ${Object.keys(out.at).length} AT and ${Object.keys(out.tn).length} TN configurations from ${appDir}`);
