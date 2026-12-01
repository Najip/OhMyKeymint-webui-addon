/* Version helpers for the update checks. Full releases only: drafts, pre-releases and tags with a
   "-" suffix (v1.2.3-pre.1) are never offered as an update. Works in the WebUI and in node tests. */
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
      if (!isFull(rel)) return;
      if (!first) first = rel;
      var v = parse(rel.tag_name);
      if (v && (!bestV || cmp(v, bestV) > 0)) { best = rel; bestV = v; }
    });
    return best || first;
  }

  // true / false when both sides are versions, null when they cannot be compared.
  // ignorePre: the installed side may carry a build suffix that is not a real pre-release (e.g. git describe).
  function isNewer(current, latest, ignorePre) {
    var a = parse(current), b = parse(latest);
    return a && b ? cmp(a, b, ignorePre) < 0 : null;
  }

  var api = { parse: parse, cmp: cmp, isFull: isFull, pickLatestFull: pickLatestFull, isNewer: isNewer };
  if (typeof module !== 'undefined' && module.exports) module.exports = api;
  else root.OMKVer = api;
})(typeof window !== 'undefined' ? window : this);
