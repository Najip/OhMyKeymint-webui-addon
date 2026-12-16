const V = require('../module/webroot/version.js');
const assert = require('assert');
const rel = (tag, o) => Object.assign({ tag_name: tag, draft: false, prerelease: false }, o || {});

assert.deepStrictEqual(V.parse('v1.2.3'), { n: [1, 2, 3], pre: '' });
assert.deepStrictEqual(V.parse('1.2'), { n: [1, 2, 0], pre: '' });
assert.deepStrictEqual(V.parse('v0.1.1-pre.1'), { n: [0, 1, 1], pre: 'pre.1' });
assert.strictEqual(V.parse('latest'), null);
assert.strictEqual(V.parse('v1.2.3rc1'), null, 'unanchored trailing text is not a full release');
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
// ---- Play Integrity providers (Play Integrity tab)
assert.strictEqual(V.pifCmp('v4.9-inject-s', 'v4.10-inject-s'), -1);
assert.strictEqual(V.pifCmp('v19', 'v19'), 0);
assert.strictEqual(V.pifCmp('v19.2', 'v19'), 1);
assert.strictEqual(V.pifCmp('latest', 'v19'), null);
// KOWX712 keeps inject builds and the final non-inject PIF in one repo: each variant gets its own line
const kow = [rel('v4.9-inject-s'), rel('v5.0-inject-s', { prerelease: true }), rel('v4.8-inject-s'), rel('v19.2'), rel('v3.3-inject-vending')];
assert.strictEqual(V.pifPickRelease([rel('v5.0-inject-s', { draft: true })].concat(kow), 'inject').tag_name, 'v4.9-inject-s', 'no drafts or pre-releases');
assert.strictEqual(V.pifPickRelease(kow, 'main').tag_name, 'v19.2', 'main is never offered an inject build');
assert.strictEqual(V.pifPickRelease([rel('v19'), rel('v18')], 'fork').tag_name, 'v19');
assert.strictEqual(V.pifPickRelease([], 'fork'), null);
assert.strictEqual(V.pifPickRelease(null, 'inject'), null);
// the Canary release of the forks
const pc = { tag_name: 'Canary', name: 'Canary · v4.9-inject-s · 261211-84bd463', html_url: 'https://github.com/Najip/PlayIntegrityFix/releases/tag/Canary',
  body: '<!-- canary:sha=84bd463301ec9a3c7f0109de1fa5f016cb1c2ec3 code=26121109 -->\nUnofficial **Canary** build\n\nVersion `v4.9-inject-s-Canary (261211-84bd463)` · versionCode `26121109`\n',
  assets: [{ name: 'changelog.md' }, { name: 'PlayIntegrityFix-v4.9-inject-s-Canary-261211-84bd463.zip', size: 698607 }, { name: 'update.json' }] };
const pci = V.pifCanaryInfo(pc);
assert.strictEqual(pci.tag, 'v4.9-inject-s-Canary (261211-84bd463)');
assert.strictEqual(pci.code, 26121109);
assert.strictEqual(pci.sha, '84bd463301ec9a3c7f0109de1fa5f016cb1c2ec3');
assert.strictEqual(pci.asset.size, 698607);
assert.strictEqual(V.pifCanaryInfo(Object.assign({}, pc, { body: 'no marker' })), null);
assert.strictEqual(V.pifCanaryInfo(Object.assign({}, pc, { assets: [{ name: 'update.json' }] })), null, 'no zip -> nothing to offer');
assert.strictEqual(V.pifCanaryInfo(Object.assign({}, pc, { draft: true })), null);
assert.strictEqual(V.pifCanaryInfo(Object.assign({}, pc, { body: pc.body.replace(/^Version.*$/m, '') })).tag, pc.name, 'no Version line -> the title');
assert.ok(V.pifIsCanary('v19-Canary (261211-ae1aa8e)'));
assert.ok(!V.pifIsCanary('v19'));
assert.ok(!V.pifIsCanary('v19(190001)-CI #12'), "osm0sis's own CI builds are not Canary");
// what each channel offers
const onRel = { version: 'v4.9-inject-s', code: '490' }, onCan = { version: 'v4.9-inject-s-Canary (261211-84bd463)', code: '26121109' };
assert.strictEqual(V.pifAction(onRel, 'release', { tag: 'v4.9-inject-s' }), 'current');
assert.strictEqual(V.pifAction(onRel, 'release', { tag: 'v5.0-inject-s' }), 'update');
assert.strictEqual(V.pifAction({ version: 'v5.1-inject-s' }, 'release', { tag: 'v5.0-inject-s' }), 'ahead');
assert.strictEqual(V.pifAction(onRel, 'canary', { tag: pci.tag, code: pci.code }), 'switch');
assert.strictEqual(V.pifAction(onCan, 'canary', { tag: pci.tag, code: 26121109 }), 'current');
assert.strictEqual(V.pifAction(onCan, 'canary', { tag: 'v4.9-inject-s-Canary (261212-0000000)', code: 26121221 }), 'update');
assert.strictEqual(V.pifAction(onCan, 'canary', { tag: 'older', code: 26120101 }), 'current', 'never offers an older Canary');
assert.strictEqual(V.pifAction({ version: onCan.version }, 'canary', { tag: onCan.version }), 'current', 'no versionCode: by version text');
assert.strictEqual(V.pifAction(onCan, 'release', { tag: 'v4.9-inject-s' }), 'switch', 'Canary installed, Release picked: a switch, even if older');
assert.strictEqual(V.pifAction(onRel, 'release', null), null);
assert.strictEqual(V.pifAction({ version: 'custom' }, 'release', { tag: 'v19' }), null);
// the Canary "What's new" history, as the forks' canary.yml writes it
const hist = [
  '<!-- canary:sha=84bd463301ec9a3c7f0109de1fa5f016cb1c2ec3 code=26121209 -->', 'Unofficial', '', '## What\'s new', '<!-- history:start -->',
  '### 2026-12-12 21:20 UTC · [`9f1c2aa`](https://github.com/KOWX712/PlayIntegrityFix/commit/9f1c2aa000)', '',
  '2 new commits since the previous Canary [`84bd463`](https://github.com/KOWX712/PlayIntegrityFix/commit/84bd463) · [compare](https://github.com/KOWX712/PlayIntegrityFix/compare/84bd463...9f1c2aa000)', '',
  '- fix: a &lt;thing&gt; for @​someone (#​12) ([`9f1c2aa`](https://github.com/KOWX712/PlayIntegrityFix/commit/9f1c2aa000))',
  '- sneaky ([`1111111`](https://github.com/evil/repo/commit/1111111))', '', '<!-- entry -->',
  '### 2026-12-11 09:31 UTC · [`84bd463`](https://github.com/KOWX712/PlayIntegrityFix/commit/84bd463)', '', 'Rebuild of the same upstream commit, no new commits.',
  '<!-- entry -->', '### 2026-12-10 09:31 UTC · [`0000001`](https://github.com/KOWX712/PlayIntegrityFix/commit/0000001)', '', '14 new commits since release v4.9-inject-s · [compare](https://github.com/KOWX712/PlayIntegrityFix/compare/a...b)', '',
  '- one ([`0000001`](https://github.com/KOWX712/PlayIntegrityFix/commit/0000001))', '- …and 13 more', '<!-- history:end -->'].join('\n');
const lg = V.pifCanaryLog(hist, 'KOWX712/PlayIntegrityFix');
assert.strictEqual(lg.length, 3, 'one entry per build, newest first');
assert.strictEqual(lg[0].when, '2026-12-12 21:20 UTC');
assert.strictEqual(lg[0].summary, '2 new commits since the previous Canary 84bd463');
assert.ok(lg[0].compare.startsWith('https://github.com/KOWX712/PlayIntegrityFix/compare/'));
assert.strictEqual(lg[0].commits[0].subject, 'fix: a <thing> for @​someone (#​12)', 'escapes undone, mentions stay broken');
assert.strictEqual(lg[0].commits[1].url, '', 'a link outside the maintainer\'s repo is dropped');
assert.strictEqual(lg[1].summary, 'Rebuild of the same upstream commit, no new commits.');
assert.strictEqual(lg[1].commits.length, 0);
assert.strictEqual(lg[2].more, '…and 13 more');
assert.deepStrictEqual(V.pifCanaryLog('no history here', 'KOWX712/PlayIntegrityFix'), []);
assert.strictEqual(V.pifCanaryLog(hist, 'someone/else')[0].url, '', 'other repo: no links at all');
const trav = '<!-- history:start -->\n### 2026-12-12 21:20 UTC · [`9f1c2aa`](https://github.com/KOWX712/PlayIntegrityFix/../../evil/repo/commit/9f1c2aa)\n<!-- history:end -->';
assert.strictEqual(V.pifCanaryLog(trav, 'KOWX712/PlayIntegrityFix')[0].url, '', 'dot-dot traversal outside repo is dropped');
const uinfo = '<!-- history:start -->\n### 2026-12-12 21:20 UTC · [`9f1c2aa`](https://evil@github.com:8443/KOWX712/PlayIntegrityFix/commit/9f1c2aa)\n<!-- history:end -->';
assert.strictEqual(V.pifCanaryLog(uinfo, 'KOWX712/PlayIntegrityFix')[0].url, '', 'userinfo/port URL is dropped');
// Oh My Keymint: tags differ only by the commit, so Release compares versionCodes
assert.strictEqual(V.pifAction({ version: '1.3.0-7742865', code: '182' }, 'release', { tag: '1.3.0-9abc123', code: 190 }), 'update');
assert.strictEqual(V.pifAction({ version: '1.3.0-7742865', code: '182' }, 'release', { tag: '1.3.0-7742865', code: 182 }), 'current');
assert.strictEqual(V.pifAction({ version: '1.3.0-de7d06e-Canary', code: '188' }, 'release', { tag: '1.3.0-7742865', code: 182 }), 'switch');
assert.strictEqual(V.pifAction({ version: '1.3.0-de7d06e-Canary', code: '188' }, 'canary', { tag: '1.3.0-f00ba11-Canary', code: 191 }), 'update');
// Which module id a provider build carries: PIF Inject always playintegrityfix; Play Integrity Fork that id up to its
// release v19, playintegrityfork after it and on Canary (built from the newest commit).
assert.strictEqual(V.pifZipId('inject', 'release', 'v4.9-inject-s'), 'playintegrityfix');
assert.strictEqual(V.pifZipId('inject', 'canary', 'v4.9-inject-s-Canary (261213-3bf1c3b)'), 'playintegrityfix');
assert.strictEqual(V.pifZipId('main', 'release', 'v19.2'), 'playintegrityfix');
assert.strictEqual(V.pifZipId('fork', 'release', 'v19'), 'playintegrityfix');
assert.strictEqual(V.pifZipId('fork', 'release', 'v16'), 'playintegrityfix');
assert.strictEqual(V.pifZipId('fork', 'release', 'v20'), 'playintegrityfork');
assert.strictEqual(V.pifZipId('fork', 'canary', 'v19-Canary (261213-ae1aa8e)'), 'playintegrityfork');
assert.strictEqual(V.pifZipId('fork', 'release', ''), 'playintegrityfork', 'not known yet: the id of his newer builds');
console.log('version ok');
