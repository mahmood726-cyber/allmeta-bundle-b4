'use strict';
// Runs the web page's own in-page test suite (runTests) in a Node vm with a minimal simulated document; prints its summary line.
// node harness/page_selftests.cjs <page.html>
const fs = require('node:fs'); const vm = require('node:vm');
const html = fs.readFileSync(process.argv[2], 'utf8');
const ctx2d = () => new Proxy({}, { get: (t, k) => (k in t ? t[k] : () => ({ addColorStop() {} })), set: (t, k, v) => { t[k] = v; return true; } });
const els = new Map();
function el(id) { return { id, value: id === 'datasetSelect' ? 'smoking' : '', innerHTML: '', textContent: '', className: '', style: {}, dataset: {},
  width: 800, height: 600, offsetWidth: 800, offsetHeight: 600, clientWidth: 800, clientHeight: 600, readOnly: false,
  classList: { add() {}, remove() {}, toggle() {}, contains() { return false; } }, addEventListener() {}, removeEventListener() {},
  setAttribute() {}, getAttribute() { return null; }, querySelectorAll() { return []; }, querySelector() { return null; }, appendChild() {},
  click() {}, focus() {}, getBoundingClientRect() { return { left: 0, top: 0, width: 800, height: 600 }; }, getContext: ctx2d, parentElement: null }; }
const document = { readyState: 'complete', body: el('body'), documentElement: el('html'),
  getElementById(id) { if (!els.has(id)) els.set(id, el(id)); return els.get(id); },
  querySelectorAll() { return []; }, querySelector() { return null; }, addEventListener() {}, createElement: el };
const sb = { document, console: { log() {}, warn() {}, error() {} }, Math, JSON, Number, String, Array, Object, Set, Map, Date, Float64Array,
  isFinite, parseFloat, parseInt, Proxy, Error, Blob: function () {}, URL: { createObjectURL() { return ''; }, revokeObjectURL() {} },
  setTimeout() {}, clearTimeout() {}, requestAnimationFrame() {}, devicePixelRatio: 1, alert() {},
  localStorage: { getItem() { return null; }, setItem() {}, removeItem() {} }, navigator: {}, location: { href: 'file://page' } };
sb.window = sb; sb.globalThis = sb;
const ctx = vm.createContext(sb);
const code = html.match(/<script>([\s\S]*?)<\/script>/)[1];
vm.runInContext(code + '\n;runTests();', ctx);
const out = document.getElementById('testResults').innerHTML;
const fails = [...out.matchAll(/FAIL: ([^<]*)/g)].map(m => m[1]);
console.log((out.match(/Total: \d+ \| Passed: \d+ \| Failed: \d+/) || ['no summary'])[0]); fails.forEach(f => console.log('  FAIL ' + f));
