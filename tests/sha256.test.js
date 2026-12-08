// Locks the bundled SHA-256 to the standard, since the owner-key check depends on it.
const assert = require('assert');
const path = require('path');
global.window = {};
require(path.join(__dirname, '..', 'module', 'webroot', 'sha256.js'));
const s = global.window.sha256;
assert.strictEqual(s('abc'), 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad');
assert.strictEqual(s(''), 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855');
assert.strictEqual(s('The quick brown fox jumps over the lazy dog'), 'd7a8fbb307d7809469ca9abcb0082e4f8d5651e46d3cdb762d02d0bf37c9e592');
assert.strictEqual(/^[0-9a-f]{64}$/.test(s('héllo wörld')), true); // the UTF-8 path returns a valid digest, not ''
console.log('sha256 ok');
