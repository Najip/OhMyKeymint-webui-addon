/* Version helpers for the update checks. Three channels:
   release     the highest full release (drafts, pre-releases and tags with a "-" suffix are never offered here)
   pre-release the highest published release or pre-release (v1.2.3-pre.1 counts), never the rolling canary
   canary      the rolling CI build that the workflow keeps under the release tag "canary" (see canaryInfo)
   Works in the WebUI and in node tests. */
(function (root) {
  'use strict';

  // "v1.2.3", "1.2", "v1.2.3-pre.4" -> { n: [1,2,3], pre: 'pre.4' }; null when it is not a version.
  function parse(v) {
    var m = /^v?(\d+)\.(\d+)(?:\.(\d+))?(?:-([0-9A-Za-z.-]+))?/.exec(String(v == null ? '' : v).trim());
    return m ? { n: [+m[1], +m[2], +(m[3] || 0)], pre: m[4] || '' } : null;
  }

  function cmpPre(a, b) {
    var x = a.split('.'), y = b.split('.');
    for (var i = 0; i < Math.max(x.length, y.length); i++) {
      if (x[i] === undefined) return -1;
      if (y[i] === undefined) return 1;
      var xn = /^\d+$/.test(x[i]), yn = /^\d+$/.test(y[i]);
      if (xn && yn) { if (+x[i] !== +y[i]) return +x[i] < +y[i] ? -1 : 1; }
      else if (xn !== yn) return xn ? -1 : 1;
      else if (x[i] !== y[i]) return x[i] < y[i] ? -1 : 1;
    }
    return 0;
  }

  // -1, 0, 1 (a pre-release sorts below the full release with the same numbers).
  function cmp(a, b, ignorePre) {
    for (var i = 0; i < 3; i++) if (a.n[i] !== b.n[i]) return a.n[i] < b.n[i] ? -1 : 1;
    if (ignorePre || a.pre === b.pre) return 0;
    if (!a.pre) return 1;
    if (!b.pre) return -1;
    return cmpPre(a.pre, b.pre);
  }

  // A GitHub release object counts only when it is a published, full release.
  function isFull(rel) {
    return !!rel && !rel.draft && !rel.prerelease && !/-/.test(String(rel.tag_name || ''));
  }

  // From the list GitHub returns (newest first): the highest full release; if tags do not parse, the first one.
  function pickLatestFull(list) {
    var best = null, bestV = null, first = null;
    (list || []).forEach(function (rel) {
      if (!isFull(rel) || isSbh(rel)) return;
      if (!first) first = rel;
      var v = parse(rel.tag_name);
      if (v && (!bestV || cmp(v, bestV) > 0)) { best = rel; bestV = v; }
    });
    return best || first;
  }

  // The rolling canary release is not a normal pre-release.
  function isCanary(rel) {
    var tag = String((rel && rel.tag_name) || '');
    return tag === 'canary' || /-canary-/.test(tag);
  }

  // Not this addon: the patched-OMK (omk-sbh) builds are hosted as releases in the same repo. They are never
  // addon updates, so the channel pickers must ignore them (otherwise the "first" fallback below would grab one).
  function isSbh(rel) {
    return /^omk-sbh-/i.test(String((rel && rel.tag_name) || ''));
  }

  // From the same list: the highest published release or pre-release, a pre-release sorting below its full release.
  function pickLatestPre(list) {
    var best = null, bestV = null, first = null;
    (list || []).forEach(function (rel) {
      if (!rel || rel.draft || isCanary(rel) || isSbh(rel)) return;
      if (!first) first = rel;
      var v = parse(rel.tag_name);
      if (v && (!bestV || cmp(v, bestV) > 0)) { best = rel; bestV = v; }
    });
    return best || first;
  }

  // The canary release (GET releases/tags/canary): the CI workflow uploads one zip named
  // OhMyKeymint-webui-addon-canary-<vX.Y.Z>-<sha>.zip and writes "versionCode: N" into the release notes.
  // Returns { tag, sha, code, asset } or null. tag is what module.prop says after installing it (vX.Y.Z-canary-<sha>).
  function canaryInfo(rel) {
    if (!rel || rel.draft) return null;
    var asset = null, m = null;
    (rel.assets || []).forEach(function (a) {
      var mm = /^OhMyKeymint-webui-addon-canary-(v\d+\.\d+\.\d+)-([0-9a-f]{7,40})\.zip$/.exec(String((a && a.name) || ''));
      if (mm && !asset) { asset = a; m = mm; }
    });
    if (!asset) return null;
    var c = /^versionCode:\s*(\d+)\s*$/m.exec(String(rel.body || ''));
    return { tag: m[1] + '-canary-' + m[2], sha: m[2], code: c ? +c[1] : 0, asset: asset };
  }

  // Canary builds are compared by versionCode (a time stamp that only grows); unknown (null) when either side is missing.
  function canaryNewer(installedCode, info) {
    var a = parseInt(installedCode, 10);
    if (!info || !info.code || !(a > 0)) return null;
    return a < info.code;
  }

  // true / false when both sides are versions, null when they cannot be compared.
  // ignorePre: the installed side may carry a build suffix that is not a real pre-release (e.g. git describe).
  function isNewer(current, latest, ignorePre) {
    var a = parse(current), b = parse(latest);
    return a && b ? cmp(a, b, ignorePre) < 0 : null;
  }

  var api = { parse: parse, cmp: cmp, isFull: isFull, pickLatestFull: pickLatestFull, isCanary: isCanary, pickLatestPre: pickLatestPre, canaryInfo: canaryInfo, canaryNewer: canaryNewer, isNewer: isNewer };
  if (typeof module !== 'undefined' && module.exports) module.exports = api;
  else root.OMKVer = api;
})(typeof window !== 'undefined' ? window : this);
