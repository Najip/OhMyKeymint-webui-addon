// The Keybox tab shows map[8] of a keybox's RKP extension (1.3.6.1.4.1.11129.2.1.30): the Verified Boot state its key
// was provisioned with. Run the WebUI's own DER/CBOR reader on certificates built here byte by byte; it must find key 8
// past other keys (nested ones too), give up on what it cannot measure, and never throw on damaged input.
const fs = require('fs');
const path = require('path');
const assert = require('assert');
const src = fs.readFileSync(path.join(__dirname, '..', 'module', 'webroot', 'app.js'), 'utf8');
const grab = (a, b) => { const i = src.indexOf(a), j = src.indexOf(b); assert(i >= 0 && j > i, 'cannot find ' + a); return src.slice(i, j); };
const code = grab('  function derTLV(b, p) {', '  function derKids(') + grab('  const RKP_OID = ', '  function derHas(b, pat) {');
const { rkpVbState } = new Function(code + '; return { rkpVbState };')();

const text = (s) => [0x60 | s.length, ...Buffer.from(s)];
const OID = [0x06, 0x0a, 0x2b, 0x06, 0x01, 0x04, 0x01, 0xd6, 0x79, 0x02, 0x01, 0x1e];
const cert = (cbor, critical) => Uint8Array.from([0x30, 0x10, 0xa0, 0x03, ...OID, ...(critical ? [0x01, 0x01, 0x00] : []), 0x04, cbor.length, ...cbor, 0x30, 0x00]);
const cases = [
  ['orange', cert([0xa3, 0x01, ...text('x'), 0x03, ...text('Google'), 0x08, ...text('orange')]), 'orange'],
  ['green, critical flag', cert([0xa2, 0x03, ...text('Xiaomi'), 0x08, ...text('green')], true), 'green'],
  ['no key 8', cert([0xa1, 0x03, ...text('Xiaomi')]), ''],
  ['nested key 5 and a 4-byte uint before key 8', cert([0xa3, 0x01, 0x1a, 0, 0, 1, 0, 0x05, 0xa1, 0x01, 0x82, 0x01, 0x02, 0x08, ...text('red')]), 'red'],
  ['indefinite-length map', cert([0xbf, 0x08, ...text('red'), 0xff]), ''],
  ['value cut short', Uint8Array.from([...OID, 0x04, 0x09, 0xa1, 0x08, 0x66, 0x6f]), ''],
  ['no extension', Uint8Array.from([0x30, 0x03, 0x02, 0x01, 0x00]), ''],
];
for (const [name, b, want] of cases) assert.strictEqual(rkpVbState(b), want, name);
for (let i = 0; i < 3000; i++) {
  const b = cases[i % 4][1].slice();
  for (let k = 0; k < 3; k++) b[(Math.random() * b.length) | 0] = (Math.random() * 256) | 0;
  rkpVbState(b.slice(0, (Math.random() * b.length) | 0));   // must not throw
}
console.log('rkp_vb ok (' + cases.length + ' certificates, 3000 damaged ones)');
