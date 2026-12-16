/* Version helpers for the update checks. Three channels:
   release     the highest full release (drafts, pre-releases and tags with a "-" suffix are never offered here)
   pre-release the highest published release or pre-release (v1.2.3-pre.1 counts), never the rolling canary
   canary      the rolling CI build that the workflow keeps under the release tag "canary" (see canaryInfo)
   Works in the WebUI and in node tests. */
(function (root) {
  'use strict';

  // "v1.2.3", "1.2", "v1.2.3-pre.4" -> { n: [1,2,3], pre: 'pre.4' }; null when it is not a version.
  function parse(v) {
    var m = /^v?(\d+)\.(\d+)(?:\.(\d+))?(?:-([0-9A-Za-z.-]+))?(?:\+[0-9A-Za-z.-]+)?$/.exec(String(v == null ? '' : v).trim());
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

  // The rolling canary release is not a normal pre-release.
  function isCanary(rel) {
    var tag = String((rel && rel.tag_name) || '');
    return tag === 'canary' || /-canary-/.test(tag);
  }

  // From the same list: the highest published release or pre-release, a pre-release sorting below its full release.
  function pickLatestPre(list) {
    var best = null, bestV = null, first = null;
    (list || []).forEach(function (rel) {
      if (!rel || rel.draft || isCanary(rel)) return;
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

  // ---- Play Integrity providers (Play Integrity tab). Two channels:
  //   release  the maintainer's own newest full release (KOWX712 / osm0sis)
  //   canary   a daily build of the maintainer's newest commit, kept as one rolling pre-release under the tag "Canary" in
  //            the forks Najip/PlayIntegrityFix and Najip-dev/PlayIntegrityFork. Its notes start with the marker
  //            "<!-- canary:sha=<commit> code=<versionCode> -->" and a line "Version `<version>`".

  // Leading numbers of a provider version: "v17" -> [17], "v4.5-inject-s" -> [4,5]; null when there are none.
  function pifNum(v) { var m = String(v == null ? '' : v).match(/(\d+(?:\.\d+)*)/); return m ? m[1].split('.').map(Number) : null; }
  // -1, 0, 1 by those numbers; null when either side is not a version.
  function pifCmp(a, b) {
    var x = pifNum(a), y = pifNum(b);
    if (!x || !y) return null;
    for (var i = 0; i < Math.max(x.length, y.length); i++) {
      var xi = x[i] || 0, yi = y[i] || 0;
      if (xi !== yi) return xi < yi ? -1 : 1;
    }
    return 0;
  }

  // From the maintainer's release list (newest first): the newest published full release of this variant. KOWX712 keeps
  // two lines in one repo: the inject builds ("v4.9-inject-s", earlier "-inject-vending") and the final non-inject PIF
  // ("v19.2"), so a "main" install must not be offered an inject build or the other way round.
  function pifPickRelease(list, variant) {
    for (var i = 0; i < (list || []).length; i++) {
      var rel = list[i];
      if (!rel || rel.draft || rel.prerelease) continue;
      var inj = /inject/i.test(String(rel.tag_name || ''));
      if (variant === 'inject' && !inj) continue;
      if (variant === 'main' && inj) continue;
      return rel;
    }
    return null;
  }

  // The Canary release (GET releases/tags/Canary). Returns { tag, sha, code, asset } or null; tag is the version that
  // module.prop carries once it is installed ("v4.9-inject-s-Canary (261211-84bd463)").
  function pifCanaryInfo(rel) {
    if (!rel || rel.draft) return null;
    var body = String(rel.body || '');
    var mk = /<!-- canary:sha=([0-9a-f]{7,40}) code=(\d+) -->/.exec(body);
    var ver = /^Version `([^`]+)`/m.exec(body);
    var asset = null;
    (rel.assets || []).forEach(function (a) { if (!asset && /\.zip$/i.test(String((a && a.name) || ''))) asset = a; });
    if (!mk || !asset) return null;
    return { tag: ver ? ver[1] : String(rel.name || rel.tag_name || ''), sha: mk[1], code: +mk[2], asset: asset };
  }

  // A Canary build says so in its version ("...-Canary (yymmdd-sha)").
  function pifIsCanary(version) { return /-Canary\b/.test(String(version == null ? '' : version)); }

  // What a channel offers for one installed module (a Play Integrity provider, or Oh My Keymint):
  //   update   a newer build on the channel that is installed now
  //   switch   the other channel is installed now (Canary -> Release can be an older build: it is a change of channel)
  //   current  nothing newer
  //   ahead    a release channel, but the installed build is newer than any release (self-built)
  //   null     cannot tell
  // installed { version, code }, channel 'release' | 'canary', latest { tag, code }. On Release the versionCodes are
  // compared when both are known (Oh My Keymint: its tags differ only by the commit, "1.3.0-7742865"), else the version.
  function pifAction(installed, channel, latest) {
    if (!latest || !latest.tag) return null;
    var mine = installed || {};
    var onCanary = pifIsCanary(mine.version);
    if (channel === 'canary') {
      if (!onCanary) return 'switch';
      var a = parseInt(mine.code, 10), b = parseInt(latest.code, 10);
      if (a > 0 && b > 0) return a < b ? 'update' : 'current';
      return latest.tag === mine.version ? 'current' : 'update';
    }
    if (onCanary) return 'switch';
    var x = parseInt(mine.code, 10), y = parseInt(latest.code, 10);
    if (x > 0 && y > 0) return x < y ? 'update' : x > y ? 'ahead' : 'current';
    var c = pifCmp(mine.version, latest.tag);
    if (c === null) return latest.tag === mine.version ? 'current' : null;
    return c < 0 ? 'update' : c > 0 ? 'ahead' : 'current';
  }

  // The module id a provider build carries, as far as it can be told before the download. PIF Inject (and KOWX712's
  // non-inject PIF) is playintegrityfix. Play Integrity Fork used that id too up to its release v19; osm0sis renamed
  // it to playintegrityfork after that, so the daily Canary of his newest commit and any later release carry the new
  // one. It matters because a zip always lands on its own id: one that carries the id of another installed provider
  // takes that provider's place. selfupdate.sh checks the real id again before it installs.
  function pifZipId(variant, channel, tag) {
    if (variant !== 'fork') return 'playintegrityfix';
    if (channel === 'canary') return 'playintegrityfork';
    var n = pifNum(tag);
    return n && n[0] <= 19 ? 'playintegrityfix' : 'playintegrityfork';
  }

  // The "What's new" history of a Canary release, for the changelog popup. The notes keep the newest builds between
  // <!-- history:start --> and <!-- history:end -->, one per <!-- entry -->:
  //   ### <date> UTC · [`<sha7>`](https://github.com/<upstream>/commit/<sha>)
  //   <n> new commits since <...> · [compare](https://github.com/<upstream>/compare/<a>...<b>)
  //   - <subject> ([`<sha7>`](https://github.com/<upstream>/commit/<sha>))
  //   - …and <n> more
  // A link is kept only when it points into the maintainer's own repo (upstream, "owner/name"): the popup is there so
  // people can check the changes are theirs. Returns [{ when, sha, url, summary, compare, commits: [{ subject, sha, url }],
  // more }], newest first.
  function pifCanaryLog(body, upstream) {
    var m = /<!-- history:start -->([\s\S]*?)<!-- history:end -->/.exec(String(body || ''));
    if (!m) return [];
    var up = String(upstream || '').trim().toLowerCase();
    var basePath = up ? '/' + up + '/' : '';
    var own = function (u) {
      if (!u || !basePath || /[\s"'<>]/.test(u)) return '';
      try {
        var p = new URL(String(u));
        if (p.protocol !== 'https:' || p.hostname.toLowerCase() !== 'github.com' || p.username || p.password || p.port) return '';
        var pathL = p.pathname.toLowerCase();
        if (pathL.indexOf('%2e') >= 0 || pathL.indexOf('%2f') >= 0) return '';
        return pathL.indexOf(basePath) === 0 ? String(u) : '';
      } catch (e) { return ''; }
    };
    var plain = function (s) {
      return String(s).replace(/\[([^\]]*)\]\(([^)\s]*)\)/g, '$1').replace(/`/g, '')
        .replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&amp;/g, '&').trim();
    };
    var out = [];
    m[1].split('<!-- entry -->').forEach(function (chunk) {
      var lines = chunk.split('\n').map(function (l) { return l.trim(); }).filter(Boolean);
      var hd = lines.length ? /^### (.+?) · \[`([0-9a-f]+)`\]\(([^)\s]+)\)/.exec(lines[0]) : null;
      if (!hd) return;
      var e = { when: hd[1], sha: hd[2], url: own(hd[3]), summary: '', compare: '', commits: [], more: '' };
      lines.slice(1).forEach(function (l) {
        var c = /^- (.*) \(\[`([0-9a-f]+)`\]\(([^)\s]+)\)\)$/.exec(l);
        if (c) { e.commits.push({ subject: plain(c[1]), sha: c[2], url: own(c[3]) }); return; }
        if (/^- /.test(l)) { e.more = plain(l.slice(2)); return; }
        if (!e.summary) {
          var cmp = /\[compare\]\(([^)\s]+)\)/.exec(l);
          if (cmp) e.compare = own(cmp[1]);
          e.summary = plain(l.replace(/\s*·\s*\[compare\]\([^)]*\)/, ''));
        }
      });
      out.push(e);
    });
    return out;
  }

  var api = { parse: parse, cmp: cmp, isFull: isFull, pickLatestFull: pickLatestFull, isCanary: isCanary, pickLatestPre: pickLatestPre, canaryInfo: canaryInfo, canaryNewer: canaryNewer, isNewer: isNewer,
    pifCmp: pifCmp, pifPickRelease: pifPickRelease, pifCanaryInfo: pifCanaryInfo, pifIsCanary: pifIsCanary, pifAction: pifAction, pifZipId: pifZipId, pifCanaryLog: pifCanaryLog };
  if (typeof module !== 'undefined' && module.exports) module.exports = api;
  else root.OMKVer = api;
})(typeof window !== 'undefined' ? window : this);
