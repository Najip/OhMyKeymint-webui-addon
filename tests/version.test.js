const V = require('../module/webroot/version.js');
const assert = require('assert');
const rel = (tag, o) => Object.assign({ tag_name: tag, draft: false, prerelease: false }, o || {});

assert.deepStrictEqual(V.parse('v1.2.3'), { n: [1, 2, 3], pre: '' });
assert.deepStrictEqual(V.parse('1.2'), { n: [1, 2, 0], pre: '' });
assert.deepStrictEqual(V.parse('v0.1.1-pre.1'), { n: [0, 1, 1], pre: 'pre.1' });
assert.strictEqual(V.parse('latest'), null);
assert.strictEqual(V.parse(''), null);
assert.strictEqual(V.parse(undefined), null);

// full releases only
assert.ok(V.isFull(rel('v1.0.0')));
assert.ok(!V.isFull(rel('v1.0.0', { prerelease: true })));
assert.ok(!V.isFull(rel('v1.0.0', { draft: true })));
assert.ok(!V.isFull(rel('v1.0.0-pre.2')), 'a "-" tag is never full, even if marked as a release');
assert.ok(!V.isFull(null));

const list = [rel('v0.3.0-pre.1', { prerelease: true }), rel('v0.2.1'), rel('v0.2.0'), rel('v0.3.0-pre.0')];
assert.strictEqual(V.pickLatestFull(list).tag_name, 'v0.2.1');
assert.strictEqual(V.pickLatestFull([rel('v0.1.0'), rel('v0.2.0'), rel('v0.1.5')]).tag_name, 'v0.2.0', 'highest, not just first');
assert.strictEqual(V.pickLatestFull([rel('v1.0.0', { prerelease: true })]), null);
assert.strictEqual(V.pickLatestFull([]), null);
assert.strictEqual(V.pickLatestFull(null), null);
assert.strictEqual(V.pickLatestFull([rel('nightly'), rel('stable')]).tag_name, 'nightly', 'unparseable tags: first full one');

// comparing
assert.strictEqual(V.isNewer('v0.1.0', 'v0.2.0'), true);
assert.strictEqual(V.isNewer('v0.2.0', 'v0.2.0'), false);
assert.strictEqual(V.isNewer('v0.2.1', 'v0.2.0'), false);
assert.strictEqual(V.isNewer('v0.9.0', 'v0.10.0'), true, 'numeric, not text');
assert.strictEqual(V.isNewer('v0.1.1-pre.1', 'v0.1.1'), true, 'pre-release is older than its full release');
assert.strictEqual(V.isNewer('v0.1.1-pre.1', 'v0.1.0'), false);
assert.strictEqual(V.isNewer('v0.1.1-pre.2', 'v0.1.1-pre.10'), true);
assert.strictEqual(V.isNewer('v1.2.3-4-gabc', 'v1.2.3', true), false, 'build suffix ignored when asked');
assert.strictEqual(V.isNewer('abc', 'v1.0.0'), null);
assert.strictEqual(V.isNewer('v1.0.0', 'x'), null);
// pre-release channel: newest published release or pre-release, never the rolling canary
const pl = [rel('canary', { prerelease: true }), rel('v0.3.0-pre.2', { prerelease: true }), rel('v0.3.0-pre.10', { prerelease: true }), rel('v0.2.1'), rel('v0.4.0', { draft: true }), rel('v0.3.0-canary-abc1234', { prerelease: true })];
assert.strictEqual(V.pickLatestPre(pl).tag_name, 'v0.3.0-pre.10');
assert.strictEqual(V.pickLatestPre([rel('v0.3.0-pre.1', { prerelease: true }), rel('v0.3.0')]).tag_name, 'v0.3.0', 'the full release beats its own pre-release');
assert.strictEqual(V.pickLatestPre([rel('canary', { prerelease: true })]), null);
assert.strictEqual(V.pickLatestPre([]), null);
assert.ok(V.isCanary(rel('canary')) && V.isCanary(rel('v1.0.0-canary-abc1234')) && !V.isCanary(rel('v1.0.0-pre.1')));

// canary channel: the rolling release
const zipName = 'OhMyKeymint-webui-addon-canary-v0.1.1-abc1234.zip';
const cr = { tag_name: 'canary', prerelease: true, body: 'Rolling CI build\nversion: v0.1.1-canary-abc1234\nversionCode: 1770123456\n', assets: [{ name: 'notes.txt' }, { name: zipName, browser_download_url: 'https://github.com/x/y/releases/download/canary/' + zipName }] };
const ci = V.canaryInfo(cr);
assert.strictEqual(ci.tag, 'v0.1.1-canary-abc1234');
assert.strictEqual(ci.sha, 'abc1234');
assert.strictEqual(ci.code, 1770123456);
assert.strictEqual(ci.asset.name, zipName);
assert.strictEqual(V.canaryInfo({ assets: [{ name: 'OhMyKeymint-webui-addon-v1.0.0.zip' }] }), null, 'only the canary zip name counts');
assert.strictEqual(V.canaryInfo(null), null);
assert.strictEqual(V.canaryInfo({ draft: true, assets: cr.assets }), null);
assert.strictEqual(V.canaryInfo({ assets: cr.assets }).code, 0, 'no versionCode line -> 0');
assert.strictEqual(V.canaryNewer('1770000000', ci), true);
assert.strictEqual(V.canaryNewer('1770123456', ci), false);
assert.strictEqual(V.canaryNewer('1770999999', ci), false, 'never offers a downgrade');
assert.strictEqual(V.canaryNewer('?', ci), null);
assert.strictEqual(V.canaryNewer('1770000000', { code: 0 }), null);
console.log('version ok');
