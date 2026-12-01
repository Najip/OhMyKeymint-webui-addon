// Checks the bundled data: the exclude list and the AOSP software keybox.
const fs = require('fs');
const path = require('path');
const assert = require('assert');
const vm = require('vm');
const ctx = { window: {} };
vm.runInNewContext(fs.readFileSync(path.join(__dirname, '..', 'module', 'webroot', 'data.js'), 'utf8'), ctx);
const ex = ctx.window.OMK_EXCLUDE;
assert(Array.isArray(ex) && ex.length > 10, 'exclude list missing');
for (const p of ex) assert(/^[A-Za-z0-9_.]+$/.test(p), 'bad package name: ' + p);
const xml = Buffer.from(ctx.window.OMK_AOSP_B64, 'base64').toString();
assert(/<AndroidAttestation[\s>]/.test(xml) && /<Keybox[\s>]/.test(xml), 'AOSP keybox is not a keybox');
assert(xml.includes('DeviceID="sw"'), 'AOSP keybox should be the software one');
console.log('data ok (' + ex.length + ' excluded packages, AOSP keybox ' + xml.length + ' bytes)');
