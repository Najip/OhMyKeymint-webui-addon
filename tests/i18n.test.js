// Checks that every translation has the same keys and placeholders as English,
// and that every key used by the WebUI exists.
const fs = require('fs');
const path = require('path');
const assert = require('assert');
const web = path.join(__dirname, '..', 'module', 'webroot');
const I = require(path.join(web, 'i18n.js'));
const en = I.I18N.en;
const names = (s) => [...s.matchAll(/\{(\w+)\}/g)].map((m) => m[1]).sort().join(',');

for (const lang of ['zh']) {
  const d = I.I18N[lang];
  assert.deepStrictEqual(Object.keys(d).sort(), Object.keys(en).sort(), lang + ': keys differ from English');
  for (const k of Object.keys(en)) assert.strictEqual(names(d[k]), names(en[k]), lang + ': placeholders differ for ' + k);
}

const src = fs.readFileSync(path.join(web, 'app.js'), 'utf8') + fs.readFileSync(path.join(web, 'index.html'), 'utf8');
const used = new Set();
for (const m of src.matchAll(/\bt\('([a-zA-Z0-9_]+\.[a-zA-Z0-9_.]*[a-zA-Z0-9_])'/g)) used.add(m[1]);
for (const m of src.matchAll(/(?:labelKey|hintKey):\s*'([^']+)'/g)) used.add(m[1]);
for (const m of src.matchAll(/data-i18n="([^"]+)"/g)) used.add(m[1]);
for (const m of src.matchAll(/'(val\.[a-zA-Z]+)'/g)) used.add(m[1]);
for (const k of used) assert(k in en, 'missing English key: ' + k);
for (const k of ['selected', 'name', 'install', 'used']) assert('targets.sort.' + k in en);
for (const k of ['auto', 'latest', 'random', 'custom']) assert('pick.' + k in en);
for (const k of ['system', 'en', 'zh']) assert('lang.' + k in en);
// Play Integrity tab: channel names, the per-channel 'none' note and the switch button
for (const c of ['canary', 'release']) for (const k of ['pif.ch.', 'pif.ch.none.', 'pif.ch.switch.', 'pif.row.']) assert(k + c in en, 'missing ' + k + c);
for (const k of ['system', 'light', 'dark', 'amoled']) assert('theme.' + k in en);
for (const k of ['targets', 'main', 'omk', 'trust', 'device', 'filter', 'keybox', 'raw', 'tools', 'settings']) assert('tab.' + k in en);
console.log('i18n ok (' + Object.keys(en).length + ' keys, 2 languages)');
