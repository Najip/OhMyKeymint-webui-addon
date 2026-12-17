/* OhMyKeymint-webui-addon - WebUI for OhMyKeymint (config.toml / injector.toml) */
(function () {
  'use strict';
  // Timings of this WebUI session and the last script errors, for the hidden "Save log to Download" (developer options).
  const perf = [];
  const perfMark = (name, ms) => { perf.push([name, Math.round(ms)]); };
  const jsErrors = [];
  const noteErr = (s) => { jsErrors.push(new Date().toISOString().slice(11, 19) + ' ' + s); if (jsErrors.length > 30) jsErrors.shift(); };
  window.addEventListener('error', (e) => noteErr((e && e.message) + ' @' + (e && e.filename ? String(e.filename).split('/').pop() : '') + ':' + (e && e.lineno)));
  window.addEventListener('unhandledrejection', (e) => noteErr('promise: ' + String((e && e.reason && (e.reason.message || e.reason)) || '?')));

  const T = window.Toml;
  const I = window.I18n;
  const t = I.t;

  const OMK = '/data/misc/keystore/omk';
  const CFG = OMK + '/config.toml';
  const INJ = OMK + '/injector.toml';
  const KB_TEE = OMK + '/keybox.xml';
  const KB_SB = OMK + '/keybox_strongbox.xml';
  const HOME = '/data/adb/omk_control';
  const BK = HOME + '/backup';
  const AUTO_FLAG = HOME + '/auto_target';
  const AUTO_LOG = HOME + '/auto_target.log';
  // Telephony values (IMEI, IMEI2, MEID) typed in the Device tab, key=value per line. Private (600): never in logs.
  const TEL_USER = HOME + '/telephony_user';
  // Update check when the WebUI opens (Settings > Updates, off unless switched on): the switch, the last answer from
  // GitHub (reused for AUTO_GAP so opening the WebUI often does not use up GitHub's 60 requests an hour), and the
  // updates you put off with "Later" (one line each: "self|<channel>|<tag>" or "omk|<tag>").
  const AUTO_CHECK = HOME + '/update_autocheck', UPD_CACHE = HOME + '/update_cache.json', UPD_LATER = HOME + '/update_later';
  const AUTO_GAP = 6 * 3600 * 1000;
  // The companion module. Its WebUI writes this note when it finds a newer version on its chosen channel (any install of it
  // removes the note). With both installed, Main shows that too, with a button that opens its WebUI (crosswebui.sh).
  const RKP = { id: 'rkp_mfr_auto', name: 'RKP-Mfr-Auto-Match', note: '/data/adb/rkp_mfr_auto.update.note', repo: 'https://github.com/Najip/RKP-Mfr-Auto-Match' };
  // The newer keybox features (real-maker detection, the auto-match status line) rely on the RKP companion speaking a
  // known contract. RKP advertises a capability level in its .abi file and an RKP_ABI line in --status; OMK trusts its
  // real-maker reading and shows the full status only from RKP_MIN_ABI up, and nudges to update RKP below that. Paired
  // use only: with RKP absent, OMK uses the phone's own props and shows no nudge; RKP on its own ignores all of this.
  const RKP_ABI_FILE = '/data/adb/' + RKP.id + '.abi';
  // RKP-Mfr-Auto-Match's boot-state kernel patch: its loader, and the apps picked for it besides Duck Detector (always
  // on). Both WebUIs read and write that one list, so a pick made in either shows in the other; "sync" hands it to the
  // loaded kernel object at once. The hint opens RKP's WebUI on a card ("lkm": its kernel patch card).
  const RKPVB = { sh: '/data/adb/modules/' + RKP.id + '/rkpvb_lkm.sh', bk: '/data/adb/modules/' + RKP.id + '/backup.sh',
    apps: '/data/adb/' + RKP.id + '.vb_apps', hint: '/data/adb/' + RKP.id + '.open_hint', duck: 'com.eltavine.duckdetector' };
  const RKP_MIN_ABI = 2;
  // Dated advisory on the Play Integrity tab (the Pixel 11 fingerprint note): it hides itself after this day, and the
  // scheduled workflow expire-play-integrity-note opens a PR to strip it from the source around the same time. This is
  // the one place to change the date; keep the YYYY-MM-DD literal on this line so that workflow can read it.
  const PIXEL_NOTE_UNTIL = Date.parse('2027-03-13T23:59:59+07:00');
  // Apps the user switched off here: the new-app monitor does not switch them on again when they are reinstalled.
  const AUTO_SKIP = HOME + '/auto_skip.list';
  const SB_ACK = HOME + '/strongbox_ack';
  // Canary and pre-release builds open with a red "experimental build" popup. Once it is confirmed (I understand plus a
  // small sum) this file is written (it holds the version it was confirmed on) and the popup is not shown again.
  const EXP_ACK = HOME + '/experimental_ack';
  // The Canary note of the Play Integrity tab, closed with its Dismiss button (kept in a file: some managers wipe browser storage)
  const PIF_ACK = HOME + '/pif_canary_ack';
  const OMK_ACK = HOME + '/omk_canary_ack';
  // Language, theme and the update channels (this addon, Play Integrity provider). Kept in the browser storage for a fast start, and in this file too: some managers
  // do not keep a WebUI's browser storage between openings, and then the choice was lost. The file wins at start.
  const PREFS = HOME + '/webui_prefs';
  const AUTO_SH = '/data/adb/modules/omk_control/autotarget.sh';

  const THEME_KEY = 'omk_control_theme';
  const UPD_KEY = 'omk_control_update_channel';
  const REPO_URL = 'https://github.com/Najip/OhMyKeymint-webui-addon';
  const UPSTREAM_URL = 'https://github.com/qwq233/OhMyKeymint';
  const USER_URL = 'https://github.com/Najip';
  const OMK_RELEASES = UPSTREAM_URL + '/releases/latest';
  const OMK_EMOJI = { active: '\u2705', restart: '\uD83D\uDD04', inactive: '\uD83D\uDCA4', missing: '\uD83D\uDD0D', error: '\u26A0\uFE0F' };

  const state = { loading: { tee: true, pif: true }, selfVersion: '?', selfLatest: null, cfg: '', inj: '', cfgOk: false, injOk: false, needReboot: false, omk: null, props: {}, pifUpd: {} };
  const CHECK = '/data/adb/modules/omk_control/omk_check.sh';
  const PIF_CHECK = '/data/adb/modules/omk_control/pif_check.sh';
  // Patch dates whose choice is "PIF" follow PIF's date (patch_sync.sh): the follow file has one key=date line for each,
  // the date written last. The new-app monitor keeps them in step in the background; the WebUI does it when it opens.
  const PATCH_SH = '/data/adb/modules/omk_control/patch_sync.sh';
  const PATCH_FOLLOW = HOME + '/patch_follow';
  const followOf = (txt) => {
    const o = {};
    String(txt || '').replace(/\r/g, '').split('\n').forEach((l) => {
      const m = /^(security_patch|os_patchlevel|vendor_patchlevel|boot_patchlevel)=(\d{4}-\d{2}-\d{2})$/.exec(l.trim());
      if (m) o[m[1]] = m[2];
    });
    return o;
  };
  const LINK_SH = '/data/adb/modules/omk_control/link.sh';
  const SELFUPD = '/data/adb/modules/omk_control/selfupdate.sh';
  const TEE_SH = '/data/adb/modules/omk_control/tee_setup.sh';
  const DBG_SH = '/data/adb/modules/omk_control/debuglog.sh';
  const DL_JAR = '/data/adb/modules/omk_control/bin/dl.jar';   // the module's own downloader (see selfupdate.sh)
  // GitHub repos of the providers, for the public releases API (no login). inject and main are both KOWX712's PIF repo.
  const PIF_REPO = { inject: 'KOWX712/PlayIntegrityFix', main: 'KOWX712/PlayIntegrityFix', fork: 'osm0sis/PlayIntegrityFork' };
  // Canary channel of the providers: forks that build the maintainer's newest commit every day and keep it as one rolling
  // pre-release under the tag "Canary" (their .github/workflows/canary.yml). KOWX712's non-inject PIF ("main") has none.
  const PIF_CANARY = { inject: 'Najip/PlayIntegrityFix', fork: 'Najip-dev/PlayIntegrityFork' };
  // Who to tell when a Canary breaks: it is the maintainer's own code, unchanged
  const PIF_DEV = { inject: ['PIF Inject', 'KOWX712'], fork: ['Play Integrity Fork', 'osm0sis'] };
  const PIF_CH_KEY = 'omk_control_pif_channel';
  const PIF_CHANNELS = ['canary', 'release'];

  // ---------- shell bridge ----------
  // Never end a command with "exit" (or call exit anywhere in it): the manager runs each command in a root shell that
  // learns the command has finished from an end marker printed after it, together with its exit code. "exit" closes
  // that shell before the marker, so the command is reported as failed, without any error text, although every step
  // before it (the file write) was done: the old "Write failed (CFG-01), but the change is there after reopening". To
  // hand back a code, end with "(exit $rc)" (a subshell sets $? and leaves the shell running), or with a test that is
  // false. tests/no_exit.test.js checks this.
  function sh(cmd) {
    return new Promise((resolve) => {
      if (typeof ksu === 'undefined' || !ksu.exec) {
        resolve({ ok: false, out: '', err: t('err.noBridge') });
        return;
      }
      const cb = 'cb_' + Date.now() + '_' + Math.random().toString(36).slice(2);
      window[cb] = (errno, stdout, stderr) => {
        delete window[cb];
        resolve({ ok: Number(errno) === 0, code: Number(errno), out: stdout || '', err: stderr || '' });
      };
      try { ksu.exec(cmd, '{}', cb); } catch (e) { delete window[cb]; resolve({ ok: false, out: '', err: String(e) }); }
    });
  }

  // A long command without freezing the page. KernelSU runs every command on the page's own thread, so the page cannot
  // draw (or read progress) until a command ends. shBg starts the command in the background (that call returns at
  // once), then reads its exit code every 500 ms with short commands, so the page keeps moving in between. The result
  // has the same shape as sh(). If the command dies without an exit code (killed), it ends as failed.
  const BG_DIR = '/data/adb/omk_control/bg';
  const nextFrame = () => new Promise((res) => requestAnimationFrame(() => setTimeout(res, 60)));
  // Show a greyed, input-blocked "working" state on a card while a slow hot-apply runs, and let it paint (nextFrame)
  // before the work starts - so a blocking shell call or a synchronous redraw right after does not swallow the first
  // frame and leave the screen looking frozen. The state is cleared even if the work throws or returns early.
  async function withBusyEl(el, fn) {
    if (el) { el.classList.add('busy-wait'); el.setAttribute('aria-busy', 'true'); }
    await nextFrame();
    try { return await fn(); }
    finally { if (el) { el.classList.remove('busy-wait'); el.removeAttribute('aria-busy'); } }
  }
  async function shBg(cmd) {
    const id = Date.now().toString(36) + Math.random().toString(36).slice(2, 6);
    const base = BG_DIR + '/' + id;
    // the folder first, on its own: "a && b && ( ... ) &" would put the mkdir in the background too
    const st = await sh('if mkdir -p ' + q(BG_DIR) + ' && chmod 700 ' + q(BG_DIR) + '; then ( sh -c ' + q(cmd) + ' > ' + q(base + '.out') + ' 2> ' + q(base + '.err') +
      '; echo $? > ' + q(base + '.rc') + ' ) </dev/null >/dev/null 2>&1 & echo $! > ' + q(base + '.pid') + '; else false; fi');
    if (!st.ok) return sh(cmd);   // could not start in the background: run it the plain way
    // The exit code is looked for again once the job is gone: it may have ended between the two tests. An answer with
    // neither a code nor RUNNING/GONE (the bridge lost the read, or the code file was caught half-written) is asked
    // again, for 10 s at most, instead of ending the wait as failed while the job still runs or has just succeeded.
    let blind = 0;
    for (;;) {
      await new Promise((res) => setTimeout(res, 500));
      const r = await sh('B=' + q(base) + '; if [ -f "$B.rc" ]; then echo "RC=$(cat "$B.rc")"; elif kill -0 "$(cat "$B.pid" 2>/dev/null)" 2>/dev/null; then echo RUNNING; ' +
        'elif [ -f "$B.rc" ]; then echo "RC=$(cat "$B.rc")"; else echo GONE; fi');
      const o = r.out || '';
      if (/^RUNNING/m.test(o)) { blind = 0; continue; }
      const m = o.match(/^RC=(\d+)/m);
      if (!m && !/^GONE/m.test(o) && ++blind < 20) continue;
      const rc = m ? parseInt(m[1], 10) : 1;
      const res = await sh('B=' + q(base) + '; cat "$B.out" 2>/dev/null; echo "@@BGERR@@"; cat "$B.err" 2>/dev/null; rm -f "$B.out" "$B.err" "$B.rc" "$B.pid"');
      // the manager trims the last newline of an answer: with nothing after the marker (no error text) there is none
      const parts = String(res.out || '').split(/@@BGERR@@\n?/);
      return { ok: !!m && rc === 0, out: parts[0] || '', err: (parts[1] || '') + (/^GONE/m.test(o) ? ' (stopped)' : '') };
    }
  }

  const b64 = (s) => btoa(unescape(encodeURIComponent(s)));
  const errOf = (r, step) => ((r && r.err) || '').trim().split('\n').pop() || ((step ? step + ': ' : '') + 'exit ' + (r && r.code !== undefined ? r.code : '?'));
  const q = (p) => "'" + String(p).replace(/'/g, "'\\''") + "'";
  const stamp = () => new Date().toISOString().replace(/[:.]/g, '-');
  // Backups: every save, restore and keybox change keeps the old file as <name>.<time> in BK (the new-app monitor writes
  // injector.toml.auto.<time>). The newest BK_KEEP of each file are kept.
  const BK_KEEP = 20;
  const pruneCmd = (base) => '; ls -1t ' + q(BK) + ' 2>/dev/null | while read -r o; do case "$o" in ' + q(base) + '.*) echo "$o" ;; esac; done | tail -n +' +
    (BK_KEEP + 1) + ' | while read -r o; do rm -f ' + q(BK) + '/"$o"; done';

  async function readFile(path) {
    const r = await sh('cat ' + q(path));
    return r.ok ? { ok: true, text: r.out } : { ok: false, text: '', err: r.err };
  }

  // ---- Saves are judged by the file, not by the exit code.
  // On some phones and managers the bridge reports a failure (often with no error text) although the command finished
  // and the file already holds the new content: the WebUI said "Write failed" (CFG-01), yet the change was there after
  // closing it or rebooting. So when a write reports a failure, the file is read back: holding what was written, it
  // counts as saved (and the false alarm goes into the saved log); otherwise it is a real failure, with the exit code
  // as the reason when the shell gave no text.
  // KernelSU trims the trailing newline of a command's output, so texts are compared without trailing newlines.
  const sameText = (a, b) => String(a).replace(/\r/g, '').replace(/\n+$/, '') === String(b).replace(/\r/g, '').replace(/\n+$/, '');
  async function confirmed(r, label, check) {
    if (r.ok) return r;
    let good = false;
    // twice, a moment apart: the first read can race the end of the write on a slow phone
    for (let i = 0; i < 2 && !good; i++) {
      if (i) await new Promise((res) => setTimeout(res, 400));
      try { good = !!(await check()); } catch (e) { good = false; }
    }
    if (good) {
      noteErr(label + ': reported a failure (' + errOf(r) + ', out: ' + String(r.out || '').trim().slice(0, 120) + ') but the change is in place: counted as saved');
      return { ok: true, code: 0, out: r.out || '', err: '', verified: true };
    }
    return Object.assign({}, r, { err: errOf(r, label) });
  }
  // true when the file holds exactly this text
  const fileIs = async (path, text) => { const f = await readFile(path); return f.ok && sameText(f.text, text); };
  // A small write (a flag, a settings file): checkCmd is a test that holds when the change is in place.
  const shSaved = async (cmd, label, checkCmd) =>
    confirmed(await sh(cmd), label, async () => /^@@SAVED@@$/m.test((await sh('{ ' + checkCmd + '; } && echo @@SAVED@@')).out || ''));

  async function writeFile(path, text) {
    // OMK generates its secrets when it first creates these files; never create them from here.
    if ((path === CFG && !state.cfgOk) || (path === INJ && !state.injOk)) return { ok: false, out: '', err: t('err.waitFirstStart') };
    const base = path.split('/').pop();
    const r = await sh(
      'mkdir -p ' + q(BK) + ' && chmod 700 ' + q(HOME) + ' ' + q(BK) + '; ' +
      '[ -f ' + q(path) + ' ] && cp ' + q(path) + ' ' + q(BK + '/' + base + '.' + stamp()) + '; ' +
      "echo '" + b64(text) + "' | base64 -d > " + q(path + '.new') + ' && ' +
      'cat ' + q(path + '.new') + ' > ' + q(path) + '; rc=$?; rm -f ' + q(path + '.new') + pruneCmd(base) + '; (exit $rc)');
    return confirmed(r, base, () => fileIs(path, text));
  }

  // Atomic replace in the same folder (temp name, then one rename), as OMK's FAQ recommends
  // for keyboxes. Keeps owner/SELinux label of the old file and backs it up first.
  // sameAs: a file the result must equal (a restored backup); a reported failure then counts only when they differ.
  async function atomicReplace(dest, fillCmd, sameAs) {
    const name = dest.split('/').pop();
    const r = await sh(
      'T=' + q(dest + '.incoming.tmp') + '; D=' + q(dest) + '; mkdir -p ' + q(BK) + ' && chmod 700 ' + q(HOME) + ' ' + q(BK) + '; ' +
      '( ' + fillCmd + ' ) > "$T" && chmod 600 "$T" && { ' +
      'if [ -f "$D" ]; then cp "$D" ' + q(BK + '/' + name + '.' + stamp()) + '; chmod "$(stat -c %a "$D")" "$T"; chown $(stat -c %u:%g "$D") "$T"; chcon --reference="$D" "$T" 2>/dev/null; fi; ' +
      'mv -f "$T" "$D" && { restorecon "$D" 2>/dev/null; true; }; }; rc=$?; rm -f "$T"' + pruneCmd(name) + '; (exit $rc)');
    if (!sameAs) return r;
    return confirmed(r, name, async () => /^@@SAME@@$/m.test((await sh('[ -s ' + q(sameAs) + ' ] && [ "$(sha256sum < ' + q(sameAs) + ')" = "$(sha256sum < ' + q(dest) + ')" ] && echo @@SAME@@')).out || ''));
  }

  // ---------- tiny DOM helper ----------
  function h(tag, attrs) {
    const el = document.createElement(tag);
    if (attrs) for (const k in attrs) {
      if (k === 'class') el.className = attrs[k];
      else if (k.startsWith('on')) el.addEventListener(k.slice(2), attrs[k]);
      else if (attrs[k] !== undefined && attrs[k] !== null) el.setAttribute(k, attrs[k]);
    }
    for (let i = 2; i < arguments.length; i++) {
      const c = arguments[i];
      if (c === null || c === undefined || c === false) continue;
      el.appendChild(typeof c === 'string' ? document.createTextNode(c) : c);
    }
    return el;
  }

  let toastTimer, toastCode = '';
  // code: an error code (e.g. UPD-03). The toast then says "Tap for help" and a tap opens that section of the
  // troubleshooting page (docs/troubleshooting.md#upd-03, in Chinese when the WebUI is in Chinese).
  // One toast only: the manager's own system toast (ksu.toast) when it has one. The page's toast is the fallback for
  // managers without it; only that one can be tapped, so with the system toast the code is shown in the text instead.
  function toast(msg, bad, ms, code) {
    if (typeof ksu !== 'undefined' && typeof ksu.toast === 'function') {
      try { ksu.toast(msg + (code ? ' (' + code + ')' : '')); return; } catch (e) { /* fall back to the page's toast */ }
    }
    const el = document.getElementById('toast');
    el.textContent = msg + (code ? ' · ' + t('err.tapHelp', { code }) : '');
    toastCode = code || '';
    el.className = 'show' + (bad ? ' bad' : '') + (code ? ' help' : '');
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => { el.className = ''; toastCode = ''; }, ms || (code ? 9000 : 3200));
  }
  // every error toast also goes into the saved log (developer options), so a report shows what the user saw
  const toastErr = (code, msg) => { noteErr(code + ' ' + msg); toast(msg, true, 9000, code); };
  // ---- Error codes: every failure has one, and each points to its own section of docs/troubleshooting.md.
  const UPD_CODE = { badurl: 'UPD-01', nodownloader: 'UPD-02', nodownload: 'UPD-03', badhash: 'UPD-04', badzip: 'UPD-05', nomanager: 'UPD-06', failed: 'UPD-07', clash: 'UPD-10' };
  const INS_CODE = { badurl: 'INS-01', nodownloader: 'INS-02', noapi: 'INS-03', noasset: 'INS-04', nodownload: 'INS-05', badzip: 'INS-06', nomanager: 'INS-07', failed: 'INS-08' };
  const LNK_CODE = { noomk: 'LNK-01', noweb: 'LNK-02', blocked: 'LNK-03', ownweb: 'LNK-03', failed: 'LNK-04' };
  // Where each code's help is: problems of Oh My Keymint itself open OMK's own FAQ (by qwq233); everything about this
  // WebUI opens our troubleshooting page (docs/troubleshooting.md, in Chinese when the WebUI is). Our page lists every
  // code too, with the same outside links.
  const HELP_EXT = {
    'HC-01': 'https://github.com/qwq233/OhMyKeymint/blob/master/docs/FAQ.md#how-should-i-install-omk',
    'HC-02': 'https://github.com/qwq233/OhMyKeymint/blob/master/docs/FAQ.md#what-happens-if-i-disable-or-uninstall-omk',
    'HC-03': 'https://github.com/qwq233/OhMyKeymint/blob/master/docs/FAQ.md#what-should-i-check-first-when-omk-appears-not-to-work',
    'HC-04': 'https://github.com/qwq233/OhMyKeymint/blob/master/docs/FAQ.md#where-are-the-active-settings',
    'HC-05': 'https://github.com/qwq233/OhMyKeymint/blob/master/docs/FAQ.md#where-are-the-active-settings',
    'HC-06': 'https://github.com/qwq233/OhMyKeymint/blob/master/docs/FAQ.md#what-makes-a-keybox-valid',
    'HC-07': 'https://github.com/qwq233/OhMyKeymint/blob/master/docs/FAQ.md#what-makes-a-keybox-valid',
    'HC-08': 'https://github.com/qwq233/OhMyKeymint/blob/master/docs/FAQ.md#can-i-use-omk-with-other-root-or-keystore-modules',
    'KBX-02': 'https://github.com/qwq233/OhMyKeymint/blob/master/docs/FAQ.md#what-makes-a-keybox-valid',
    'KBX-05': 'https://github.com/qwq233/OhMyKeymint/blob/master/docs/FAQ.md#why-does-a-detector-say-that-the-certificate-is-expired-or-revoked',
    // AOSP tab (test branch): its codes are explained in the branch's own page
    'ENG-01': REPO_URL + '/blob/feat/aosp-app-scope/docs/aosp-app-scope.md#when-it-does-not-work',
    'ENG-02': REPO_URL + '/blob/feat/aosp-app-scope/docs/aosp-app-scope.md#when-it-does-not-work',
    'ENG-03': REPO_URL + '/blob/feat/aosp-app-scope/docs/aosp-app-scope.md#when-it-does-not-work'
  };
  const helpUrl = (code) => HELP_EXT[code] || (REPO_URL + '/blob/main/docs/' + (I.getLang() === 'zh' ? 'zh-CN/' : '') + 'troubleshooting.md#' + String(code || '').toLowerCase());
  document.getElementById('toast').addEventListener('click', () => { if (toastCode) openExternal(helpUrl(toastCode)); });

  // Button that needs a second tap within 3s.
  function confirmBtn(label, cls, action) {
    let armed = false, timer;
    const b = h('button', { class: cls || 'btn' }, label);
    b.addEventListener('click', () => {
      if (!armed) {
        armed = true; b.textContent = t('btn.confirm');
        timer = setTimeout(() => { armed = false; b.textContent = label; }, 3000);
        return;
      }
      clearTimeout(timer); armed = false; b.textContent = label; action();
    });
    return b;
  }

  function openExternal(url) {
    const u = String(url).replace(/'/g, '%27');
    return sh("am start -a android.intent.action.VIEW -d '" + u + "' >/dev/null 2>&1 || /system/bin/am start -a android.intent.action.VIEW -d '" + u + "' >/dev/null 2>&1")
      .then((r) => { if (!r.ok) { try { window.open(u, '_blank'); } catch (e) { /* ignore */ } } });
  }

  // System properties shown as "Default: ..." hints (read only).
  const PROP_NAMES = ['ro.product.brand', 'ro.product.device', 'ro.product.name', 'ro.product.manufacturer', 'ro.product.model',
    'ro.serialno', 'ro.build.version.release', 'ro.build.version.security_patch', 'ro.vendor.build.security_patch',
    'ro.vendor.boot_security_patch', 'ro.boot.vbmeta.public_key_digest', 'ro.boot.vbmeta.digest'];
  // Other places Android keeps the same identity (partition props). OMK writes the system values into config.toml when it
  // creates it; a value equal to any of these counts as "the system value", so the field stays empty (Default). This also
  // covers RKP-Mfr-Auto-Match, which changes ro.product.manufacturer: its saved real manufacturer counts too.
  const PROP_ALTS = {};
  ['brand', 'device', 'name', 'manufacturer', 'model'].forEach((x) => {
    PROP_ALTS['ro.product.' + x] = ['vendor', 'system', 'odm', 'product', 'system_ext'].map((pt) => 'ro.product.' + pt + '.' + x);
  });
  PROP_ALTS['ro.product.manufacturer'].push('rkp.real_mfr');
  PROP_ALTS['ro.serialno'] = ['ro.boot.serialno'];
  const ALL_PROPS = PROP_NAMES.concat(...Object.values(PROP_ALTS).map((l) => l.filter((n) => n.startsWith('ro.'))));
  // One getprop call (one process) for all of them. Some phones list nothing (or not everything) that way, so every main
  // property still missing is then read on its own, the way it was done before.
  const PROPS_CMD = "o=$(getprop 2>/dev/null | grep -E '^\\[(" + ALL_PROPS.map((n) => n.replace(/\./g, '\\.')).join('|') + ")\\]'); " +
    '[ -n "$o" ] && printf \'%s\\n\' "$o"; ' +
    'for k in ' + PROP_NAMES.join(' ') + '; do case "$o" in *"[$k]:"*) ;; *) v=$(getprop "$k" 2>/dev/null); [ -n "$v" ] && printf \'[%s]: [%s]\\n\' "$k" "$v" ;; esac; done; ' +
    "r=$(head -n 1 /data/adb/rkp_mfr_auto.real_mfr 2>/dev/null); [ -n \"$r\" ] && printf '[rkp.real_mfr]: [%s]\\n' \"$r\"; true";

  // ---- Loading is split so the first screen does not wait for the slow checks.
  //  core  (one root shell, blocking): the two config files, this module's version, OMK's status, who owns OMK's WebUI link, the props.
  //        Everything the Main tab needs for its first paint.
  //  slow  (background, a spinner at the bottom right): other keystore injectors, the Play Integrity module check (the
  //        slowest script). The cards that need them show up as soon as they are known.
  //  Nothing here touches the internet: GitHub is only asked when you press a check button.
  // Several commands in ONE root shell: every ksu.exec starts its own su, which is the expensive part. Each part is
  // wrapped in markers so the output can be told apart again.
  // "nodownload" plus what each downloader answered (PREFIX_DETAIL=... from the script), kept short for a toast.
  function withDetail(res, out, prefix) {
    const d = (String(out || '').match(new RegExp('^' + prefix + '_DETAIL=(.*)$', 'm')) || [])[1];
    return d ? res + ': ' + d.slice(0, 160) : res;
  }
  async function shParts(parts) {
    const script = parts.map(([name, cmd]) => "printf '\\n@@OMK:" + name + "@@\\n'; { " + cmd + "\n} 2>/dev/null; printf '\\n@@OMK-RC:%s@@\\n' \"$?\"").join('\n');
    const r = await sh(script);
    const res = {};
    const re = /\n@@OMK:(\w+)@@\n([\s\S]*?)\n@@OMK-RC:(\d+)@@\n/g;
    // KernelSU trims the trailing newline of the output: put it back, or the last part (the props) is never matched.
    const text = '\n' + r.out.replace(/\r/g, '') + '\n';
    let m;
    while ((m = re.exec(text))) res[m[1]] = { ok: m[3] === '0', out: m[2] };
    return res;
  }
  const kvOf = (out) => { const m = {}; String(out || '').split('\n').forEach((l) => { const k = l.indexOf('='); if (k > 0) m[l.slice(0, k)] = l.slice(k + 1).trim(); }); return m; };

  // Background work with a small rotating icon at the bottom right while any of it is running.
  let bgCount = 0;
  function bgSpin() {
    let el = document.getElementById('bgspin');
    if (!el) { el = h('div', { id: 'bgspin', class: 'bg-spin', role: 'status', 'aria-label': t('app.loading') }); document.body.appendChild(el); }
    el.style.display = bgCount > 0 ? 'block' : 'none';
  }
  function bg(promise) {
    bgCount += 1; bgSpin();
    const done = () => { bgCount = Math.max(0, bgCount - 1); bgSpin(); };
    return Promise.resolve(promise).then((v) => { done(); return v; }, (e) => { done(); throw e; });
  }
  // Redraw once background data arrived, but never under the user's hands: not while a field has focus, and an open
  // dialog or unsaved list is left alone (tried again a moment later).
  let softTimer = null;
  function softRender(tries) {
    clearTimeout(softTimer);
    const ae = document.activeElement;
    const typing = ae && /^(INPUT|TEXTAREA|SELECT)$/.test(ae.tagName);
    const unsaved = Array.from(document.querySelectorAll('.unsaved')).some((e) => e.textContent);
    if ((typing || unsaved) && (tries || 0) < 20) { softTimer = setTimeout(() => softRender((tries || 0) + 1), 1500); return; }
    render();
  }

  // Once per page: the first fix for an OMK install this addon has not seen yet (keepkeys.sh). It runs before
  // config.toml is read, so the page shows the file as it then is. An install it was already done for is left alone.
  let keepFirstAsked = false;
  async function loadCore() {
    const firstFix = keepFirstAsked ? [] : [['kk', 'sh /data/adb/modules/omk_control/keepkeys.sh first webui 2>/dev/null; true']];
    keepFirstAsked = true;
    const p = await shParts(firstFix.concat([
      ['cfg', 'cat ' + q(CFG)], ['inj', 'cat ' + q(INJ)],
      ['ver', "sed -n 's/^version=//p;s/^versionCode=/code=/p' /data/adb/modules/omk_control/module.prop"],
      ['omk', 'sh ' + q(CHECK)], ['link', 'sh ' + q(LINK_SH)], ['props', PROPS_CMD], ['tel', 'cat ' + q(TEL_USER) + ' 2>/dev/null; true'], ['prefs', 'cat ' + q(PREFS) + ' 2>/dev/null; true'],
      ['exp', '[ -f ' + q(EXP_ACK) + ' ] && echo 1 || echo 0'], ['pifack', '[ -f ' + q(PIF_ACK) + ' ] && echo 1 || echo 0'], ['omkack', '[ -f ' + q(OMK_ACK) + ' ] && echo 1 || echo 0'],
      ['follow', 'cat ' + q(PATCH_FOLLOW) + ' 2>/dev/null; true'],
      ['upd', 'cat ' + q(AUTO_CHECK) + ' 2>/dev/null; echo "@@CACHE"; cat ' + q(UPD_CACHE) + ' 2>/dev/null; echo "@@LATER"; cat ' + q(UPD_LATER) + ' 2>/dev/null; true'],
    ]));
    const g = (k) => p[k] || { ok: false, out: '' };
    if (/^KEEP_RESULT=switched$/m.test(g('kk').out || '')) setTimeout(() => toast(t('retire.firstDone'), false, 9000), 800);
    state.telUser = kvOf(g('tel').out);
    state.prefs = kvOf(g('prefs').out);
    state.expAck = String(g('exp').out || '').trim() === '1';
    state.pifAck = String(g('pifack').out || '').trim() === '1';
    state.omkAck = String(g('omkack').out || '').trim() === '1';
    state.patchFollow = followOf(g('follow').out);
    {
      const u = String(g('upd').out || ''), i = u.indexOf('@@CACHE'), j = u.indexOf('@@LATER');
      state.autoCheck = u.slice(0, Math.max(0, i)).trim() === '1';
      try { state.updCache = JSON.parse(u.slice(i + 7, j).trim() || 'null'); } catch (e) { state.updCache = null; }
      state.later = u.slice(j + 7).split('\n').map((x) => x.trim()).filter(Boolean);
    }
    state.props = {};
    g('props').out.split('\n').forEach((l) => { const m = /^\[([^\]]+)\]: \[(.*)\]$/.exec(l); if (m) state.props[m[1]] = m[2].trim(); });
    const ver = g('ver').out.replace(/\r/g, '').split('\n');
    state.selfVersion = (ver.find((l) => l && !l.startsWith('code=')) || '').trim() || '?';
    state.selfCode = ((ver.find((l) => l.startsWith('code=')) || '').slice(5)).trim();
    state.cfg = g('cfg').ok ? g('cfg').out : ''; state.cfgOk = g('cfg').ok;
    state.inj = g('inj').ok ? g('inj').out : ''; state.injOk = g('inj').ok;
    const o = g('omk'), lk = g('link');
    state.omk = { status: 'error', reason: 'checkfail', version: '?', author: '?', running: false, config: false, disabled: false, mfr: 'missing', mfrVersion: '' };
    if (o.ok && /^OMK_STATE=/m.test(o.out)) {
      const m = kvOf(o.out);
      state.omk = { status: m.OMK_STATUS || 'missing', reason: m.OMK_REASON || '', version: m.OMK_VERSION || '?', author: m.OMK_AUTHOR || '?',
        running: m.OMK_RUNNING === '1', config: m.OMK_CONFIG === '1' || m.OMK_CONFIG === 'ok', disabled: m.OMK_DISABLED === '1',
        variant: m.OMK_STATE || 'ok', mfr: m.MFR_STATE || 'missing', mfrVersion: m.MFR_VERSION || '', mfrErr: m.MFR_ERROR || '', code: parseInt(m.OMK_VERSION_CODE || '0', 10) || 0,
        checked: true };   // omk_check.sh answered: what it says about the companion module can be relied on
    }
    // Whose WebUI opens from the OhMyKeymint card (ours, Tricky Addon's, none) and Tricky Addon's own state
    state.link = null;
    if (lk.ok && /^LINK_OMK=/m.test(lk.out)) {
      const m = kvOf(lk.out);
      state.link = { omk: m.LINK_OMK === 'present', kind: m.LINK_KIND || 'none', want: m.LINK_WANT === '1',
        ta: { state: m.TA_STATE || 'absent', version: m.TA_VERSION || '' }, selfRemoving: m.SELF_STATE === 'removing',
        own: m.LINK_OWN === '1', ownHidden: m.LINK_OWN === 'hidden' };
    }
  }

  // Other keystore injectors (Tricky Store, TEESimulator, ...) that would fight with OhMyKeymint
  async function loadTee() {
    const te = (await shParts([['tee', 'sh ' + q(TEE_SH) + ' scan']])).tee || { ok: false, out: '' };
    state.kbMods = (te.ok ? te.out : '').split('\n').filter((l) => l.startsWith('TEE_KB=')).map((l) => {
      const a = l.slice(7).split('|');
      return { id: a[0], name: a[1] || a[0], version: a[2] || '', on: a[3] === '1' };
    });
    state.teeTA = te.ok && /^TEE_TA=1$/m.test(te.out);
    state.tee = (te.ok ? te.out : '').split('\n').filter((l) => l.startsWith('TEE_OTHER=')).map((l) => {
      const a = l.slice(10).split('|');
      return { id: a[0], name: a[1] || a[0], version: a[2] || '', on: a[3] === '1' };
    });
    state.loading.tee = false;
  }
  // Play Integrity provider (PIF Inject / PIF by KOWX712, Play Integrity Fork by osm0sis, ...) and Zygisk
  async function loadPif() {
    const pf = (await shParts([['pif', 'sh ' + q(PIF_CHECK)]])).pif || { ok: false, out: '' };
    state.pif = null;
    state.pifPatch = '';
    state.pifPatchFrom = null;
    if (pf.ok && /^PIF_STATUS=/m.test(pf.out)) {
      const m = kvOf(pf.out);
      // The security patch date of the provider at work, from the file that provider itself reads (pif_check.sh): the
      // "PIF" choice of the Trust tab's patch dates. from: which provider and file, and whether that provider runs now.
      if (/^\d{4}-\d{2}-\d{2}$/.test(m.PIF_PATCH || '')) state.pifPatch = m.PIF_PATCH;
      state.pifPatchFrom = { id: m.PIF_PATCH_ID || '', src: m.PIF_PATCH_SRC || '', live: m.PIF_PATCH_LIVE !== '0' };
      const mods = pf.out.split('\n').filter((l) => l.startsWith('PIF_MOD=')).map((l) => {
        const a = l.slice(8).split('|');
        // loaded: its Zygisk part is in memory since boot; paused (by hot swap) is always the last field
        return { id: a[0], name: a[1] || a[0], version: a[2] || '', variant: a[3] || 'other', on: a[4] === '1', status: a[5] || 'inactive', reason: a[6] || '', code: a[7] || '', want: a[8] === undefined ? a[4] === '1' : a[8] === '1', web: a[9] !== '0', act: a[10] !== '0',
          loaded: a.length > 12 ? a[11] === '1' : a[4] === '1', paused: a.length > 11 && a[a.length - 1] === '1' };
      });
      // mgr: the root manager; keep2: it lets PIF Inject and Play Integrity Fork stay installed together (pif_check.sh)
      // inject: what PIF Inject is doing, when it is installed (injecting, failed, scriptonly, paused, off)
      state.pif = { status: m.PIF_STATUS, mods, conflict: m.PIF_CONFLICT || '', pick: m.PIF_PICK || '', mgr: m.PIF_MGR || '', keep2: m.PIF_KEEP2 === '1',
        zygisk: m.ZYGISK_STATE === 'found' ? { name: m.ZYGISK_NAME || 'Zygisk', on: m.ZYGISK_ENABLED === '1' } : null, inject: m.PIF_INJECT || '' };
    }
    state.loading.pif = false;
    await followPif();
  }
  // Patch dates that follow PIF: when PIF's date is not the one in config.toml (a new print was fetched, or another
  // provider took over), bring them in step now with the same script the background monitor uses, then read config.toml
  // again so the Trust tab shows it. patch_sync.sh also lets go of a date that was changed outside this addon.
  async function followPif() {
    const keys = Object.keys(state.patchFollow || {});
    if (!keys.length || !/^\d{4}-\d{2}-\d{2}$/.test(state.pifPatch || '') || !state.cfgOk) return;
    if (keys.every((k) => T.get(state.cfg, 'trust', k) === state.pifPatch)) return;
    const p = await shParts([['sync', 'sh ' + q(PATCH_SH) + ' sync webui'], ['cfg', 'cat ' + q(CFG)], ['follow', 'cat ' + q(PATCH_FOLLOW) + ' 2>/dev/null; true']]);
    const r = kvOf((p.sync || {}).out);
    if (p.cfg && p.cfg.ok && p.cfg.out.trim()) state.cfg = p.cfg.out;
    if (p.follow && p.follow.ok) state.patchFollow = followOf(p.follow.out);
    if (r.PATCH_RESULT === 'synced') toast(t('toast.pifFollowed', { date: fmtDate(r.PATCH_DATE || state.pifPatch) }), false, 5000);
    else if (r.PATCH_RESULT === 'failed') toastErr('CFG-01', t('toast.writeFailed', { err: 'config.toml' }));
    else if (r.PATCH_STOPPED) toast(t('toast.pifFollowStopped'), false, 7000);
  }
  const timed = (name, p) => { const t0 = performance.now(); return Promise.resolve(p).then((v) => { perfMark(name, performance.now() - t0); return v; }); };
  const loadSlow = () => Promise.all([timed('background: other keystore injectors (tee_setup.sh scan)', loadTee()), timed('background: Play Integrity check (pif_check.sh)', loadPif())]);

  // Everything, waited for (used after an action, when the screen is redrawn right away).
  async function loadAll() {
    await loadCore();
    await loadSlow();
  }

  // OMK restarts a daemon when /data/adb/omk/restart.<keymint|injector|all> appears (its README). The property is kept
  // for older OMK versions only: it used to come first, and as setting a property never fails, the file was never made.
  // Play Store and the Play Integrity process are restarted too, so the next check does not use an older answer.
  // Play Store and the Play services process that attests: closed so they ask the engine again.
  const PLAY_KICK = 'am force-stop com.android.vending >/dev/null 2>&1; ' +
    'killall com.google.android.gms.unstable >/dev/null 2>&1 || pkill -f com.google.android.gms.unstable >/dev/null 2>&1; true';
  const restartCmd = (which) => 'mkdir -p /data/adb/omk && touch /data/adb/omk/restart.' + which + '; rc=$?; ' +
    'resetprop persist.sys.omk.restart.' + which + ' 1 >/dev/null 2>&1; ' + PLAY_KICK + '; (exit $rc)';
  async function restart(which, quiet) {
    const r = await sh(restartCmd(which));
    if (!quiet || !r.ok) toast(r.ok ? t('toast.restartRequested', { which }) : t('toast.restartFailed', { err: errOf(r) }), !r.ok);
    return r.ok;
  }
  // OMK's documented injector.toml (docs/CONFIGURATION.md): the original OMK rejects the whole file for any other setting,
  // and then routes no app. The same list as omk_guard.sh.
  const INJ_ALLOWED = {
    '': ['version', 'scoop'], main: ['enabled', 'log_level'],
    filter: ['enabled', 'deny_packages', 'block_android_package', 'allow_unknown_package'],
    intercept: ['get_security_level', 'get_key_entry', 'update_subcomponent', 'list_entries', 'delete_key', 'grant', 'ungrant',
      'get_number_of_entries', 'list_entries_batched', 'get_supplementary_attestation_info'],
  };
  function injUnknown(text) {
    const out = [];
    let sec = '', skip = false, depth = 0;
    String(text).replace(/\r/g, '').split('\n').forEach((line) => {
      const l = line.replace(/^\s+/, '');
      if (depth > 0) { depth += (l.split('[').length - 1) - (l.split(']').length - 1); return; }
      if (!l || l[0] === '#') return;
      const hd = l.match(/^\[([^\]]*)\]/);
      if (hd) { sec = hd[1].replace(/\s/g, ''); skip = !Object.prototype.hasOwnProperty.call(INJ_ALLOWED, sec) || sec === ''; if (skip) out.push('[' + sec + ']'); return; }
      if (skip) return;
      const key = l.replace(/\s*=.*$/, '').replace(/^"|"$/g, '');
      if (!(INJ_ALLOWED[sec] || []).includes(key)) out.push((sec ? sec + '.' : '') + key);
      const v = l.replace(/^[^=]*=\s*/, '').replace(/#.*$/, '');
      if (v.startsWith('[')) depth = (v.split('[').length - 1) - (v.split(']').length - 1);
    });
    return out;
  }

  const restartKeymintBtn = () => h('button', { class: 'btn', onclick: () => restart('keymint') }, t('btn.restartKeymint'));
  const restartInjectorBtn = () => h('button', { class: 'btn', onclick: () => restart('injector') }, t('btn.restartInjector'));

  // ---------- form engine ----------
  // def: {heading?, fold?} starts a group, otherwise
  //   {file:'cfg'|'inj', section, key, type:'str'|'raw'|'bool'|'list'|'enum'|'pick', labelKey?, hintKey?, defaultVal?, validate?,
  //    options? (enum), picks? (pick: preset tokens, plus a custom box), numeric? (pick: custom number written unquoted),
  //    cues? (pick: {token: {key, prop?|fn?}} small "Default: ..." text), prop? (str: system property used when left empty)}
  function cueFor(d, val) {
    const c = d.cues && d.cues[val];
    if (!c) return '';
    const v = c.fn ? c.fn() : (c.prop ? state.props[c.prop] : '');
    return t(c.key, { v: v || t('cue.unknown') });
  }

  function buildForm(defs, extraFooter) {
    const box = h('div', { class: 'form' });
    const ctrls = [];
    let parent = box;
    defs.forEach((d) => {
      if (d.heading) {
        const body = h('div', { class: 'grp-body' });
        box.appendChild(d.fold
          ? h('details', { class: 'grp' }, h('summary', {}, t(d.heading)), body)
          : h('div', { class: 'grp' }, h('div', { class: 'grp-title' }, t(d.heading)), body));
        parent = body;
        return;
      }
      const text = d.file === 'cfg' ? state.cfg : state.inj;
      const label = d.labelKey ? t(d.labelKey) : (d.label || d.key);
      const hint = d.hintKey ? t(d.hintKey) : null;
      let cur, ctrl, getVal, cueEl = null, wrapper = 'label', defVal = '', follows = null;
      if (d.type === 'bool') {
        cur = T.getBool(text, d.section, d.key);
        ctrl = h('input', { type: 'checkbox' });
        ctrl.checked = cur === null ? !!d.defaultVal : cur;
        getVal = () => ctrl.checked;
      } else if (d.type === 'list') {
        cur = T.getArray(text, d.section, d.key);
        ctrl = h('textarea', { rows: '3', placeholder: t('form.listPlaceholder'), spellcheck: 'false', autocapitalize: 'off' });
        ctrl.value = (cur || []).join('\n');
        getVal = () => ctrl.value.split('\n').map((x) => x.trim()).filter(Boolean);
      } else if (d.type === 'enum') {
        cur = T.get(text, d.section, d.key);
        const opts = d.options.slice();
        if (cur !== null && !opts.includes(cur)) opts.push(cur);
        ctrl = h('select', {}, ...opts.map((o) => h('option', { value: o }, o)));
        ctrl.value = cur !== null ? cur : (d.defaultVal !== undefined ? d.defaultVal : opts[0]);
        getVal = () => ctrl.value;
      } else if (d.type === 'pick') {
        cur = T.get(text, d.section, d.key);
        const sel = h('select', {}, ...d.picks.map((p) => h('option', { value: p }, t('pick.' + p))), h('option', { value: '__custom' }, t('pick.custom')));
        const inp = h('input', { type: 'text', class: 'pick-input', placeholder: d.placeholder || '', autocomplete: 'off', autocapitalize: 'off', spellcheck: 'false' });
        const initial = cur === null ? d.defaultVal : cur;
        if (d.picks.includes(initial)) sel.value = initial; else { sel.value = '__custom'; inp.value = initial; }
        cueEl = h('small', { class: 'cue' });
        const sync = () => { inp.style.display = sel.value === '__custom' ? '' : 'none'; cueEl.textContent = cueFor(d, sel.value); };
        sel.addEventListener('change', sync);
        sync();
        ctrl = h('div', { class: 'pick' }, sel, inp);
        getVal = () => (sel.value === '__custom' ? inp.value.trim() : sel.value);
        wrapper = 'div';
      } else if (d.type === 'datepick') {
        // Preset buttons, then a typed field with a calendar, for a patch-level date. auto/latest keep OMK's keywords;
        // "5th" pins the 5th of this month; "PIF" takes the date of the Play Integrity provider at work and, from the
        // save on, keeps it in step whenever that date changes (patch_sync.sh); custom is any date. OMK stores these as
        // plain YYYY-MM-DD strings, so getVal always returns ISO (or a keyword) and the save/validate path is unchanged.
        // The field shows the chosen order+separator (Settings > Date format); its calendar button opens the phone's
        // native picker, which can't be told which format to display.
        cur = T.get(text, d.section, d.key);
        const initial = cur === null ? d.defaultVal : cur;
        const fifth = latestDate();
        const autoPrev = d.autoProp ? String(state.props[d.autoProp] || '') : '';
        const pifPatch = isIso(state.pifPatch) ? state.pifPatch : '';
        // Already following PIF: "PIF" stays the choice even while config.toml still holds PIF's previous date (it is
        // brought in step on its own). While PIF has no date at all, the one kept in config.toml is shown.
        const follow = d.file === 'cfg' && !!(state.patchFollow || {})[d.key];
        const pifDate = pifPatch || (follow && isIso(initial) ? initial : '');
        let iso = isIso(initial) ? initial : '';
        let mode = follow ? 'pif' : isIso(initial)
          ? (initial === fifth ? 'fifth' : (pifPatch && initial === pifPatch ? 'pif' : 'custom'))
          : (initial === 'latest' ? 'latest' : 'auto');
        follows = () => mode === 'pif';
        // What the PIF choice means now: the provider and file the date is from (is it PIF Inject or the Fork?), and
        // whether it is kept in step. A file in the provider's own folder is named alone, one under /data/adb in full.
        const pifCue = () => {
          const f = state.pifPatchFrom || {}, mod = ((state.pif && state.pif.mods) || []).find((x) => x.id === f.id);
          const name = mod ? pifShort(mod) : (f.id || 'PIF');
          const file = /\/modules(_update)?\/[^/]+\/[^/]+$/.test(f.src || '') ? f.src.split('/').pop() : (f.src || '?');
          if (!pifPatch) return t('cue.pifNone', { date: isIso(pifDate) ? fmtDate(pifDate) : '?' });
          if (mod && mod.variant === 'inject' && state.pif.inject === 'scriptonly') return t('cue.pifScriptOnly', { name, file });
          if (!f.live) return t('cue.pifNext', { name, file });
          return t(follow ? 'cue.pif' : 'cue.pifSave', { name, file });
        };
        cueEl = h('small', { class: 'cue' });
        const disp = h('input', { type: 'text', class: 'pick-input date-disp', inputmode: 'numeric', autocomplete: 'off', autocapitalize: 'off', spellcheck: 'false', placeholder: fmtDate('2026-01-05') });
        const native = h('input', { type: 'date', class: 'date-native', 'aria-label': t('pick.custom') });
        const calBtn = h('span', { class: 'date-cal', role: 'button', 'aria-label': t('pick.custom') }, h('span', { class: 'date-cal-ico', 'aria-hidden': 'true' }, '📅'), native);
        const entry = h('div', { class: 'date-entry' }, disp, calBtn);
        // PIF is always offered, right after Auto; when PIF has no usable patch (not installed, or none configured) its
        // button is greyed and a tap just explains why, rather than hiding the option and leaving people guessing where
        // it went.
        const modes = [['auto', 'pick.auto'], ['pif', 'pick.pif'], ['latest', 'pick.latest'], ['fifth', 'pick.fifth'], ['custom', 'pick.custom']];
        const btns = modes.map(([m, k]) => h('button', { type: 'button', class: 'btn small' + (m === 'pif' && !pifDate ? ' off' : '') }, t(k)));
        const shownFor = (mo) => mo === 'auto' ? autoPrev : mo === 'latest' ? '' : mo === 'fifth' ? fifth : mo === 'pif' ? pifDate : iso;
        const sync = () => {
          btns.forEach((b, i) => b.classList.toggle('primary', modes[i][0] === mode));
          disp.readOnly = mode !== 'custom';
          entry.classList.toggle('readonly', mode !== 'custom');
          const shown = shownFor(mode);
          if (mode !== 'custom') disp.value = isIso(shown) ? fmtDate(shown) : '';
          native.value = isIso(shown) ? shown : (isIso(fifth) ? fifth : '');
          cueEl.textContent = mode === 'pif' ? pifCue() : cueFor(d, mode === 'auto' ? 'auto' : mode === 'latest' ? 'latest' : (isIso(shown) ? shown : fifth));
        };
        modes.forEach(([m], i) => btns[i].addEventListener('click', () => {
          if (m === 'pif' && !pifDate) { toast(t((state.pif && state.pif.mods && state.pif.mods.length) ? 'pick.pifNoneSet' : 'pick.pifMissing')); return; }
          const prevShown = shownFor(mode);
          mode = m;
          if (m === 'custom') { if (!isIso(iso)) iso = isIso(prevShown) ? prevShown : fifth; disp.value = fmtDate(iso); }
          sync();
          if (m === 'custom') disp.focus();
        }));
        disp.addEventListener('input', () => { if (mode === 'custom') iso = parseDate(disp.value); });
        disp.addEventListener('change', () => { if (mode !== 'custom') return; iso = parseDate(disp.value); if (iso) disp.value = fmtDate(iso); sync(); });
        native.addEventListener('change', () => { if (!native.value) return; iso = native.value; mode = 'custom'; disp.value = fmtDate(iso); sync(); });
        if (mode === 'custom') disp.value = fmtDate(iso);
        sync();
        ctrl = h('div', { class: 'pick datepick' }, h('div', { class: 'actions' }, ...btns), entry);
        getVal = () => (mode === 'auto' ? 'auto' : mode === 'latest' ? 'latest' : mode === 'fifth' ? fifth : mode === 'pif' ? pifDate : iso);
        wrapper = 'div';
      } else {
        cur = T.get(text, d.section, d.key);
        ctrl = h('input', { type: 'text', autocomplete: 'off', autocapitalize: 'off', spellcheck: 'false' });
        ctrl.value = cur === null ? '' : cur;
        if (d.prop !== undefined) {
          // Empty means "use the system value": show it as the placeholder and as a small Default line. Typing a value
          // overrides it.
          const pv = d.prop ? (state.props[d.prop] || '') : '';
          // OMK itself fills these keys with the system values when it creates config.toml. A value that is one of the
          // system's own values is shown as empty (= Default), not as something typed in, and saving keeps it as it is.
          const sys = d.prop ? [pv].concat((PROP_ALTS[d.prop] || []).map((n) => state.props[n] || '')).filter(Boolean) : [];
          if (cur && sys.includes(cur)) { ctrl.value = ''; defVal = cur; } else defVal = pv;
          ctrl.placeholder = defVal;
          // Telephony (IMEI, IMEI2, MEID; no system property): with "Override telephony values" off, OMK finds these on
          // the phone and writes them into config.toml itself. A value that you did not type here (the WebUI remembers
          // what you typed, TEL_USER) is such a found one: shown empty, under Default, and kept as it is when you save.
          if (!d.prop && cur && T.getBool(text, 'device', 'overrideTelephonyProperties') !== true && (state.telUser || {})[d.key] !== cur) {
            ctrl.value = ''; defVal = cur; ctrl.placeholder = cur;
          }
          cueEl = h('small', { class: 'cue' }, d.prop ? t('cue.default', { v: defVal || t('cue.unknown') })
            : (defVal ? t('cue.telFound', { v: defVal }) : t('cue.defaultEmpty')));
        }
        getVal = () => ctrl.value.trim();
      }
      const missing = cur === null;
      const missingTxt = !missing ? null : h('em', { class: 'dim' },
        d.defaultVal !== undefined ? t('form.notInFileDefault', { d: String(d.defaultVal) }) : t('form.notInFile'));
      if (d.type === 'bool') {
        parent.appendChild(h('div', { class: 'setting-row' },
          h('div', { class: 'text' }, h('span', { class: 'lbl' }, label, missingTxt), hint ? h('small', {}, hint) : null),
          h('label', { class: 'switch' }, ctrl, h('span', { class: 'slider' }))));
      } else {
        parent.appendChild(h(wrapper, { class: 'field' }, h('span', { class: 'lbl' }, label, missingTxt), ctrl, cueEl, hint ? h('small', {}, hint) : null));
      }
      ctrls.push({ d, ctrl, cur, missing, label, getVal, defVal, follows });
    });

    const save = h('button', { class: 'btn primary' }, t('btn.save'));
    save.addEventListener('click', () => withBusyEl(box, async () => {
      // Apply the changes onto the files as they are now, not onto the copy read when the WebUI opened: if OMK (or
      // anything else) changed them since, those changes stay. Only the fields changed here are rewritten.
      const fresh = await shParts([['cfg', 'cat ' + q(CFG)], ['inj', 'cat ' + q(INJ)]]);
      if (fresh.cfg && fresh.cfg.ok && fresh.cfg.out.trim()) state.cfg = fresh.cfg.out;
      if (fresh.inj && fresh.inj.ok && fresh.inj.out.trim()) state.inj = fresh.inj.out;
      let cfg = state.cfg, inj = state.inj, changed = 0, needReboot = false, needKeymint = false;
      // OMK applies these four config.toml settings at once; every other one only after a keymint restart
      const HOT = ['security_patch', 'os_patchlevel', 'vendor_patchlevel', 'boot_patchlevel'];
      for (const c of ctrls) {
        let v = c.getVal();
        // Device identity: empty means "use the system property value". OMK needs these keys present, so write the value.
        if (c.d.prop && v === '') { v = c.defVal || ''; if (v === '') continue; }
        // a telephony value OMK found: left empty, it stays as it is
        if (c.d.prop === '' && v === '' && c.defVal) continue;
        // OMK: leaving "random" for another value only takes effect after a reboot.
        if ((c.d.key === 'vb_key' || c.d.key === 'vb_hash') && c.cur === 'random' && v !== 'random') needReboot = true;
        const same = c.d.type === 'bool' ? (c.missing ? v === !!c.d.defaultVal : v === c.cur)
          : c.d.type === 'list' ? JSON.stringify(v) === JSON.stringify(c.cur || [])
          : (c.missing ? (c.d.defaultVal !== undefined ? v === c.d.defaultVal : v === '') : v === c.cur);
        if (same) continue;
        if (c.d.type !== 'bool' && c.d.type !== 'list' && v === '' && c.missing) continue;
        if (c.d.validate) {
          const errKey = c.d.validate(v);
          if (errKey) { toast(t('form.fieldError', { label: c.label, err: t(errKey) }), true); return; }
        }
        let lit;
        if (c.d.type === 'bool') lit = v ? 'true' : 'false';
        else if (c.d.type === 'list') {
          for (const p of v) if (!T.PKG_RE.test(p)) { toast(t('toast.invalidPkgNamed', { p }), true); return; }
          lit = T.arrayLiteral(v, false);
        } else if (c.d.type === 'raw' || (c.d.type === 'pick' && c.d.numeric)) lit = /^-?\d+$|^(true|false)$/.test(v) ? v : T.quote(v);
        else lit = T.quote(v);
        if (c.d.file === 'cfg') { cfg = T.set(cfg, c.d.section, c.d.key, lit); if (!HOT.includes(c.d.key)) needKeymint = true; }
        else inj = T.set(inj, c.d.section, c.d.key, lit);
        changed++;
      }
      // Patch dates whose choice is "PIF" follow PIF's date from this save on (patch_sync.sh set, below). Choosing PIF,
      // or leaving it, is a change even when the date itself stays the same.
      const fc = ctrls.filter((c) => c.follows);
      const followWant = fc.filter((c) => c.follows()).map((c) => c.d.key).sort();
      const followHave = fc.map((c) => c.d.key).filter((k) => (state.patchFollow || {})[k]).sort();
      const followChanged = followWant.join(' ') !== followHave.join(' ');
      if (!changed && !followChanged) { toast(t('toast.nothingChanged')); return; }
      const jobs = [];
      if (cfg !== state.cfg) jobs.push(['cfg', CFG, cfg]);
      if (inj !== state.inj) jobs.push(['inj', INJ, inj]);
      // config.toml and injector.toml are separate files and writeFile uses a per-file temp, so there is nothing to
      // clobber: write them together. State is updated only for the ones that actually succeeded.
      const wr = await Promise.all(jobs.map((j) => writeFile(j[1], j[2])));
      jobs.forEach((j, i) => { if (wr[i].ok) state[j[0]] = j[2]; });
      const bad = wr.findIndex((r) => !r.ok);
      if (bad !== -1) { toastErr('CFG-01', t('toast.writeFailed', { err: errOf(wr[bad]) })); return; }
      if (needReboot) state.needReboot = true;
      if (followChanged || followWant.length) {
        // which dates follow PIF now, recorded from config.toml as just written (keys of other forms are kept)
        const keys = Object.keys(state.patchFollow || {}).filter((k) => !fc.some((c) => c.d.key === k)).concat(followWant);
        const f = await shParts([['set', 'sh ' + q(PATCH_SH) + ' set ' + keys.join(' ')], ['follow', 'cat ' + q(PATCH_FOLLOW) + ' 2>/dev/null; true']]);
        if (f.follow && f.follow.ok) state.patchFollow = followOf(f.follow.out);
        if (!changed) changed = 1;
      }
      // remember which telephony values were typed here (see the Device tab), so they keep showing as typed
      const tel = ctrls.filter((c) => c.d.section === 'device' && c.d.prop === '');
      if (tel.length) {
        const next = Object.assign({}, state.telUser || {});
        tel.forEach((c) => { const v = String(c.getVal() || '').trim(); if (v) next[c.d.key] = v; else delete next[c.d.key]; });
        if (JSON.stringify(next) !== JSON.stringify(state.telUser || {})) {
          const lines = Object.keys(next).filter((k) => /^[a-z0-9]+$/.test(k) && /^[0-9A-Fa-f]{1,20}$/.test(next[k])).map((k) => k + '=' + next[k]);
          const want = lines.join('\n');
          const w = await confirmed(await sh(lines.length ? "printf '%s\\n' " + lines.map(q).join(' ') + ' > ' + q(TEL_USER) + '; chmod 600 ' + q(TEL_USER) : 'rm -f ' + q(TEL_USER)),
            'telephony_user', async () => (lines.length ? fileIs(TEL_USER, want) : /^@@GONE@@$/m.test((await sh('[ ! -f ' + q(TEL_USER) + ' ] && echo @@GONE@@')).out || '')));
          if (w.ok) state.telUser = next; else toastErr('CFG-01', t('toast.writeFailed', { err: w.err }));
        }
      }
      // without the restart, OMK keeps using the old values until the next reboot
      if (needKeymint && !needReboot && await restart('keymint', true)) toast(t('toast.savedRestarted', { n: changed }));
      else toast(t(needReboot ? 'toast.savedReboot' : 'toast.saved', { n: changed }));
      render();
    }));
    box.appendChild(h('div', { class: 'actions' }, save, extraFooter || null));
    return box;
  }

  // ---------- field definitions ----------
  const LOG_LEVELS = ['off', 'error', 'warn', 'info', 'debug', 'trace'];
  const logOk = (v) => (LOG_LEVELS.includes(v) || v === 'warning' ? '' : 'val.logLevel');
  const osOk = (v) => (/^(auto|\d{1,2})$/.test(v) ? '' : 'val.os');
  const patchOk = (v) => (/^(auto|latest|\d{4}-\d{2}-\d{2})$/.test(v) ? '' : 'val.patch');
  const bootPatchOk = (v) => (/^(auto|latest|\d{4}-\d{2}-\d{2}|\d{1,10})$/.test(v) ? '' : 'val.bootPatch');
  const vbOk = (v) => (/^(auto|random|[0-9a-fA-F]{64})$/.test(v) ? '' : 'val.vb');
  const latestDate = () => { const n = new Date(); return n.getFullYear() + '-' + String(n.getMonth() + 1).padStart(2, '0') + '-05'; };
  const osMajor = () => String(state.props['ro.build.version.release'] || '').split('.')[0];
  const patchCues = (auto) => ({ auto, latest: { key: 'cue.latest', fn: latestDate } });
  const vbCues = (prop) => ({ auto: { key: 'cue.vbAuto', prop }, random: { key: 'cue.random' } });
  const cfgDef = (section, key, o) => Object.assign({ file: 'cfg', section, key }, o);

  const MAIN = [
    cfgDef('main', 'log_level', { type: 'enum', options: LOG_LEVELS, defaultVal: 'debug', labelKey: 'field.keymintLog', hintKey: 'hint.logLevel', validate: logOk }),
    cfgDef('main', 'force_skip_system_biometric_hat_verification', { type: 'bool', defaultVal: false, hintKey: 'hint.biometric', labelKey: 'field.biometric' }),
  ];

  // Trust, grouped like TEESimulator's profile editor: pick a preset or type a custom value, with the default shown below.
  const TRUST = [
    { heading: 'trust.grp.version' },
    cfgDef('trust', 'os_version', { type: 'pick', picks: ['auto'], numeric: true, defaultVal: 'auto', placeholder: '15', labelKey: 'field.osVersion', hintKey: 'hint.osVersion',
      validate: osOk, cues: { auto: { key: 'cue.osAuto', fn: osMajor } } }),
    cfgDef('trust', 'security_patch', { type: 'datepick', autoProp: 'ro.build.version.security_patch', defaultVal: 'auto', placeholder: 'YYYY-MM-DD', labelKey: 'field.securityPatch', hintKey: 'hint.securityPatch',
      validate: patchOk, cues: patchCues({ key: 'cue.spAuto', prop: 'ro.build.version.security_patch' }) }),
    { heading: 'trust.grp.levels', fold: true },
    cfgDef('trust', 'os_patchlevel', { type: 'datepick', defaultVal: 'auto', placeholder: 'YYYY-MM-DD', labelKey: 'field.osPatch', validate: patchOk,
      cues: patchCues({ key: 'cue.osPatchAuto' }) }),
    cfgDef('trust', 'vendor_patchlevel', { type: 'datepick', autoProp: 'ro.vendor.build.security_patch', defaultVal: 'auto', placeholder: 'YYYY-MM-DD', labelKey: 'field.vendorPatch', validate: patchOk,
      cues: patchCues({ key: 'cue.vendorAuto', prop: 'ro.vendor.build.security_patch' }) }),
    cfgDef('trust', 'boot_patchlevel', { type: 'datepick', autoProp: 'ro.vendor.boot_security_patch', defaultVal: 'auto', placeholder: 'YYYY-MM-DD', labelKey: 'field.bootPatch', validate: bootPatchOk,
      cues: patchCues({ key: 'cue.bootAuto', prop: 'ro.vendor.boot_security_patch' }) }),
    { heading: 'trust.grp.boot' },
    cfgDef('trust', 'vb_key', { type: 'pick', picks: ['auto', 'random'], defaultVal: 'auto', placeholder: '64 hex', labelKey: 'field.vbKey', hintKey: 'hint.vb', validate: vbOk,
      cues: vbCues('ro.boot.vbmeta.public_key_digest') }),
    cfgDef('trust', 'vb_hash', { type: 'pick', picks: ['auto', 'random'], defaultVal: 'auto', placeholder: '64 hex', labelKey: 'field.vbHash', hintKey: 'hint.vb', validate: vbOk,
      cues: vbCues('ro.boot.vbmeta.digest') }),
    cfgDef('trust', 'verified_boot_state', { type: 'bool', defaultVal: true, labelKey: 'field.verifiedBoot' }),
    cfgDef('trust', 'device_locked', { type: 'bool', defaultVal: true, labelKey: 'field.deviceLocked' }),
  ];

  // Device identity. Empty = use the system property (OMK requires these keys, so the value is written, never left out).
  const DEVICE = [{ heading: 'device.grp.identity' },
    cfgDef('device', 'brand', { type: 'str', prop: 'ro.product.brand', labelKey: 'field.brand' }),
    cfgDef('device', 'device', { type: 'str', prop: 'ro.product.device', labelKey: 'field.device' }),
    cfgDef('device', 'product', { type: 'str', prop: 'ro.product.name', labelKey: 'field.product' }),
    cfgDef('device', 'manufacturer', { type: 'str', prop: 'ro.product.manufacturer', labelKey: 'field.manufacturer' }),
    cfgDef('device', 'model', { type: 'str', prop: 'ro.product.model', labelKey: 'field.model' }),
    cfgDef('device', 'serial', { type: 'str', prop: 'ro.serialno', labelKey: 'field.serial' }),
    { heading: 'device.grp.telephony' },
    cfgDef('device', 'overrideTelephonyProperties', { type: 'bool', defaultVal: false, labelKey: 'field.overrideTel', hintKey: 'hint.overrideTel' }),
    cfgDef('device', 'meid', { type: 'str', prop: '', label: 'MEID' }),
    cfgDef('device', 'imei', { type: 'str', prop: '', label: 'IMEI' }),
    cfgDef('device', 'imei2', { type: 'str', prop: '', label: 'IMEI2' }),
  ];

  const FILTER = [
    { file: 'inj', section: 'main', key: 'enabled', type: 'bool', labelKey: 'field.injectorEnabled' },
    { file: 'inj', section: 'main', key: 'log_level', type: 'enum', options: LOG_LEVELS, defaultVal: 'debug', labelKey: 'field.injectorLog', hintKey: 'hint.injectorLog', validate: logOk },
    { file: 'inj', section: 'filter', key: 'enabled', type: 'bool', labelKey: 'field.filterEnabled' },
    { file: 'inj', section: 'filter', key: 'deny_packages', type: 'list' },
    { file: 'inj', section: 'filter', key: 'block_android_package', type: 'bool' },
    { file: 'inj', section: 'filter', key: 'allow_unknown_package', type: 'bool', hintKey: 'hint.allowUnknown' },
  ];

  const INTERCEPT = ['get_security_level', 'get_key_entry', 'update_subcomponent', 'list_entries', 'delete_key',
    'grant', 'ungrant', 'get_number_of_entries', 'list_entries_batched', 'get_supplementary_attestation_info']
    .map((k) => ({ file: 'inj', section: 'intercept', key: k, type: 'bool' }));

  // ---------- installed apps (same data as RKP-Mfr-Auto-Match: install time and last used) ----------
  const APPS_AWK = String.raw`$1=="U"{gsub(/\r/,"",$2); if($2!="")u[$2]=1; next}
$1=="I"{p=$3; sub(/^\/data\/user\/0\//,"",p); if(p!=""&&$2+0>it[p]+0)it[p]=$2+0; next}
$1=="L"{p=$3; sub(/^\/data\/user\/0\//,"",p); sub(/\/.*$/,"",p); if(p!=""&&$2+0>ut[p]+0)ut[p]=$2+0; next}
$1=="A"{p=$2; gsub(/\r/,"",p); if(p=="")next; i=(p in it)?it[p]:0; x=(p in ut)?ut[p]:i; printf "%s|%s|%d|%d\n",p,((p in u)?"user":"sys"),i,x}`;
  const APPS_CMD =
    "{ pm list packages -3 2>/dev/null | sed -n 's/^package:/U|/p'; " +
    "stat -c 'I|%Y|%n' /data/user/0/* 2>/dev/null; " +
    "stat -c 'L|%Y|%n' /data/user/0/*/cache /data/user/0/*/code_cache /data/user/0/*/shared_prefs /data/user/0/*/databases 2>/dev/null; " +
    "pm list packages 2>/dev/null | sed -n 's/^package:/A|/p' | sort -u; } | awk -F'|' '" + APPS_AWK + "'";

  // App names (labels) come from the manager's WebUI bridge, ksu.getPackagesInfo, when it has one. Without it (or on any
  // error) the list simply shows the package names, as before.
  async function loadLabels(pkgs) {
    const out = {};
    try {
      if (typeof ksu === 'undefined' || typeof ksu.getPackagesInfo !== 'function') return out;
      for (let i = 0; i < pkgs.length; i += 120) {
        let r = ksu.getPackagesInfo(JSON.stringify(pkgs.slice(i, i + 120)));
        if (r && typeof r.then === 'function') r = await r;
        if (typeof r === 'string') r = JSON.parse(r);
        if (!Array.isArray(r)) continue;
        r.forEach((x) => { if (x && x.packageName && typeof x.appLabel === 'string' && x.appLabel.trim()) out[x.packageName] = x.appLabel.trim(); });
      }
    } catch (e) { /* names are optional */ }
    return out;
  }
  const appTitle = (a) => a.label || a.pkg;

  let appCache = null; // null = not loaded, [] = loaded (maybe empty)
  async function loadApps() {
    if (appCache) return appCache;
    const r = await sh(APPS_CMD);
    if (!r.ok && !r.out) return null;
    appCache = r.out.split('\n').filter(Boolean).map((line) => {
      const p = line.split('|');
      return { pkg: p[0], type: p[1] || 'user', installTs: parseInt(p[2] || '0', 10) || 0, usedTs: parseInt(p[3] || '0', 10) || 0 };
    }).filter((a) => a.pkg);
    const names = await bg(timed('app names (ksu.getPackagesInfo)', loadLabels(appCache.map((a) => a.pkg))));
    appCache.forEach((a) => { if (names[a.pkg]) a.label = names[a.pkg]; });
    return appCache;
  }

  const appUi = { search: '', showSystem: false, sortKey: 'selected', asc: true, layer: 'omk' };
  // Apps switched on or off in a saved target list, until they are closed with "Close changed apps". OMK's own docs:
  // after changing app routing, close and reopen the affected app (CONFIGURATION.md). Kept while the WebUI is open.
  const pendingClose = new Set();
  // Never closed from here: the root managers (this WebUI may be running inside one) and core Android processes.
  const NO_CLOSE = ['android', 'com.android.systemui', 'com.android.phone', 'com.android.shell'];

  // App icons come from the manager (ksu://icon/<package>). A letter stands in until one loads,
  // and for good when the manager has no icon support (after three misses and no hit).
  const iconStat = { ok: 0, bad: 0, failed: new Set() };
  function iconLetter(pkg) {
    const generic = ['app', 'apps', 'android', 'mobile', 'free', 'lite', 'pro', 'beta', 'client'];
    const parts = pkg.split('.').filter(Boolean);
    for (let i = parts.length - 1; i >= 1; i--) if (!generic.includes(parts[i].toLowerCase())) return parts[i].charAt(0).toUpperCase();
    return (parts[parts.length - 1] || '?').charAt(0).toUpperCase();
  }
  function appIcon(a) {
    const box = h('span', { class: 'app-icon', 'aria-hidden': 'true' }, h('span', { class: 'ph' }, iconLetter(a.pkg)));
    if (a.missing || iconStat.failed.has(a.pkg) || (iconStat.ok === 0 && iconStat.bad >= 3)) return box;
    const img = h('img', { alt: '', loading: 'lazy', decoding: 'async', width: '40', height: '40' });
    img.addEventListener('load', () => { iconStat.ok++; box.classList.add('has-img'); });
    img.addEventListener('error', () => { iconStat.bad++; iconStat.failed.add(a.pkg); img.remove(); });
    img.src = 'ksu://icon/' + a.pkg;
    box.appendChild(img);
    return box;
  }

  // ---------- tabs ----------
  function tabTargets() {
    const wrap = h('div');
    const stored = T.getArray(state.inj, '', 'scoop');
    const list = (stored || []).slice();
    let baseline = JSON.stringify(list);
    // The same list can set the other thing too: with RKP-Mfr-Auto-Match's boot-state patch there, a switch above the
    // list turns its switches into that module's per-app picks (Duck Detector always on), shared with its WebUI. Only
    // while RKP's own "Boot state switch on each app" (Settings) is on, and the keybox in use records a boot state other
    // than green, as RKP shows it; green switches, yellow when the keybox records yellow.
    if (state.kbUse === undefined) loadKbUse().then(() => { if (active === 'targets') softRender(); });
    const kbVb = state.kbUse && state.kbUse.tee ? (state.kbUse.tee.rkp ? state.kbUse.tee.vb || 'none' : '') : null;   // null: not read yet
    const vbOk = !!(state.rkpvb && state.rkpvb.have && state.rkpvb.st.APPS_OFF !== '1' && (kbVb === null || (kbVb && kbVb !== 'none' && kbVb !== 'green')));
    let vbl = vbOk && appUi.layer === 'vb';
    const vbSet = new Set(vbOk ? state.rkpvb.apps : []);
    const vbOn = (p) => p === RKPVB.duck || vbSet.has(p);

    const unsaved = h('span', { class: 'unsaved' });
    const spin = h('span', { class: 'mini-spin', style: 'display:none', 'aria-label': 'saving' });
    const refreshDirty = () => { unsaved.textContent = JSON.stringify(list) === baseline ? '' : t('targets.unsaved'); };

    // A change here saves itself: a toggle, a typed package or a bulk action writes injector.toml on its own, so
    // there is no separate step to miss. Quick repeated changes are folded into one write (a short settle delay);
    // while a write runs the whole scope is greyed and takes no input, so a half-applied list is never seen or
    // written over. A change that lands while a write is in flight queues one more write after it.
    let committing = false, pendingCommit = false, commitTimer = null;
    const busyEls = [];
    // hard = a big one-shot change (Select all / Deselect unnecessary): grey the scope and block input while it
    // writes. A single toggle runs soft (no block) so you can keep tapping; the settle delay then saves only the
    // final on/off state of each app. spin shows for both.
    const setBusy = (on, hard) => { spin.style.display = on ? '' : 'none'; busyEls.forEach((el) => el.classList.toggle('greyed', !!(on && hard))); };
    const scheduleCommit = () => { clearTimeout(commitTimer); commitTimer = setTimeout(() => runCommit(false), 450); };
    const markChanged = () => { refreshDirty(); scheduleCommit(); };
    const commitNow = (hard) => { refreshDirty(); clearTimeout(commitTimer); runCommit(hard); };
    async function runCommit(hard) {
      if (committing) { pendingCommit = true; return; }
      if (JSON.stringify(list) === baseline) return;
      committing = true; setBusy(true, hard);
      try { await commit(); } finally {
        committing = false; setBusy(false, hard);
        if (pendingCommit) { pendingCommit = false; scheduleCommit(); }
      }
    }
    // A bulk action (Select all / Deselect unnecessary): grey and block the whole scope from the first click -
    // through its own work (the deselect scan can take seconds) and the write - then clear. Input is blocked while
    // greyed, so bulk actions can't overlap; a single-toggle soft write already in flight is waited out first.
    async function runBulk(mutate) {
      setBusy(true, true);
      await nextFrame();   // let the greyed/blocked state paint before the scan and the (synchronous) list redraw
      try {
        while (committing) await new Promise((r) => setTimeout(r, 50));
        committing = true;
        try {
          await mutate();
          draw();
          if (JSON.stringify(list) !== baseline) await commit();
        } finally { committing = false; }
      } finally {
        setBusy(false, true);
        if (pendingCommit) { pendingCommit = false; scheduleCommit(); }
      }
    }

    const input = h('input', { type: 'text', placeholder: 'com.example.app', autocapitalize: 'off', spellcheck: 'false' });
    const countEl = h('span', {}, t('targets.loading'));
    const container = h('div', { class: 'app-list' });

    const add = (p) => {
      p = p.trim();
      if (!T.PKG_RE.test(p)) { toast(t('toast.invalidPkg'), true); return; }
      if (list.includes(p)) { toast(t('toast.alreadyInList')); return; }
      list.push(p); markChanged(); draw();
    };

    let shown = [];
    const draw = () => {
      if (appCache === null) { container.textContent = ''; return; }
      const map = new Map();
      appCache.forEach((a) => { if (appUi.showSystem || a.type === 'user' || list.includes(a.pkg)) map.set(a.pkg, a); });
      list.forEach((p) => { if (!map.has(p)) map.set(p, { pkg: p, type: 'user', installTs: 0, usedTs: 0, missing: true }); });
      const s = appUi.search.trim().toLowerCase();
      const dir = appUi.asc ? 1 : -1;
      const items = Array.from(map.values()).filter((a) => !s || a.pkg.toLowerCase().includes(s) || (a.label || '').toLowerCase().includes(s)).sort((a, b) => {
        if (appUi.sortKey === 'selected') {
          const x = vbl ? vbOn(a.pkg) : list.includes(a.pkg), y = vbl ? vbOn(b.pkg) : list.includes(b.pkg);
          if (x !== y) return (x ? -1 : 1) * dir;
        } else if (appUi.sortKey === 'install' && a.installTs !== b.installTs) return (a.installTs - b.installTs) * dir;
        else if (appUi.sortKey === 'used' && a.usedTs !== b.usedTs) return (a.usedTs - b.usedTs) * dir;
        else if (appUi.sortKey === 'name') return appTitle(a).localeCompare(appTitle(b)) * dir || a.pkg.localeCompare(b.pkg);
        return appTitle(a).localeCompare(appTitle(b)) || a.pkg.localeCompare(b.pkg);
      });
      shown = items;
      const countNow = () => (vbl ? t('targets.vb.count', { n: items.length, e: vbSet.size }) : t('targets.count', { n: items.length, e: list.length }));
      countEl.textContent = countNow();
      container.textContent = '';
      if (!items.length) { container.appendChild(h('div', { class: 'setting-desc' }, t('targets.noMatch'))); return; }
      items.forEach((a) => {
        const cb = h('input', { type: 'checkbox' });
        const duck = vbl && a.pkg === RKPVB.duck;
        cb.checked = vbl ? vbOn(a.pkg) : list.includes(a.pkg);
        if (duck) { cb.disabled = true; cb.setAttribute('aria-disabled', 'true'); }
        cb.addEventListener('change', () => {
          if (vbl) {
            if (duck) return;
            if (cb.checked) vbSet.add(a.pkg); else vbSet.delete(a.pkg);
            saveVbSoon();
            countEl.textContent = countNow();
            return;
          }
          const i = list.indexOf(a.pkg);
          if (cb.checked && i < 0) list.push(a.pkg);
          if (!cb.checked && i >= 0) list.splice(i, 1);
          markChanged();
          countEl.textContent = countNow();
        });
        const badges = [];
        if (duck) badges.push(h('span', { class: 'pill info' }, t('targets.vb.duck')));
        if (a.type === 'sys') badges.push(h('span', { class: 'pill info' }, t('targets.system')));
        if (a.missing) badges.push(h('span', { class: 'pill warn' }, t('targets.notInstalled')));
        container.appendChild(h('div', { class: 'app-item' },
          appIcon(a),
          h('div', { class: 'info' }, a.label && a.label !== a.pkg ? h('div', { class: 'app-name' }, a.label) : null, h('div', { class: a.label && a.label !== a.pkg ? 'app-pkg app-sub' : 'app-pkg' }, a.pkg), badges.length ? h('div', { class: 'badges' }, ...badges) : null),
          h('label', { class: 'switch' + (vbl ? ' vb' + (kbVb === 'yellow' ? ' yellow' : '') : '') + (duck ? ' locked' : ''), title: duck ? t('targets.vb.duckLocked') : null }, cb, h('span', { class: 'slider' }))));
      });
    };

    // The boot-state picks: RKP-Mfr-Auto-Match's list file (backed up by that module first), then handed to its loaded
    // kernel object, which takes the new list at once. Quick taps fold into one write.
    let vbTimer = null;
    const saveVbSoon = () => { clearTimeout(vbTimer); vbTimer = setTimeout(saveVb, 400); };
    async function saveVb() {
      const pkgs = Array.from(vbSet).filter((p) => T.PKG_RE.test(p) && p !== RKPVB.duck).sort();
      spin.style.display = '';
      const r = await sh('sh ' + q(RKPVB.bk) + ' save vbapps >/dev/null 2>&1; ' + (pkgs.length ? "printf '%s\\n' " + pkgs.map(q).join(' ') : ':') +
        ' > ' + q(RKPVB.apps) + ' && chmod 0644 ' + q(RKPVB.apps) + ' && sh ' + q(RKPVB.sh) + ' sync');
      spin.style.display = 'none';
      if (state.rkpvb) state.rkpvb.apps = pkgs;
      const o = r.out || '';
      if (/RKPVB_SYNC=(ok|reloaded)/.test(o)) toast(t('targets.vb.applied'));
      else if (/RKPVB_SYNC=off/.test(o)) toast(t('targets.vb.savedOff'));
      else toastErr('TGT-02', t('targets.vb.failed', { err: (r.err || o || '?').trim().split('\n').pop().slice(0, 80) }));
      loadRkpVb();
    }

    // card 1: note, manual add, quick add, actions
    // "Close changed apps (n)": force-stops the apps whose routing changed, so they start again with the new setting.
    // Play services: only its DroidGuard process (com.google.android.gms.unstable), as Play Integrity fixes do, so the
    // rest of Google services keeps running.
    const closeBtn = h('button', { class: 'btn', style: 'display:none' });
    const syncClose = () => {
      closeBtn.textContent = t('targets.closeApps', { n: pendingClose.size });
      closeBtn.style.display = pendingClose.size ? '' : 'none';
    };
    closeBtn.addEventListener('click', async () => {
      const pkgs = Array.from(pendingClose).filter((p) => T.PKG_RE.test(p) && !NO_CLOSE.includes(p) && !MANAGER_PKGS.includes(p));
      if (!pkgs.length) { pendingClose.clear(); syncClose(); return; }
      closeBtn.disabled = true;
      const r = await sh(pkgs.map((p) => p === 'com.google.android.gms'
        ? 'killall com.google.android.gms.unstable 2>/dev/null || pkill -f com.google.android.gms.unstable 2>/dev/null; true'
        : 'am force-stop ' + p).join('; '));
      closeBtn.disabled = false;
      if (!r.ok) { toastErr('TGT-01', t('targets.closeFailed', { err: r.err || '?' })); return; }
      pendingClose.clear(); syncClose();
      toast(t('targets.closedApps', { n: pkgs.length }));
    });
    syncClose();

    // Writes the current list into injector.toml's scoop, then lines up the routing-changed apps to close and keeps
    // the new-app monitor's skip list in step. Driven by the auto-save above, never a button. The monitor may have
    // added apps since the tab opened, so the file is re-read first and anything it added is kept (extra).
    async function commit() {
      let base = state.inj;
      const fresh = await readFile(INJ);
      let extra = 0;
      let before = JSON.parse(baseline);
      if (fresh.ok) {
        before = T.getArray(fresh.text, '', 'scoop') || [];
        base = fresh.text;
        const was = JSON.parse(baseline);
        (T.getArray(fresh.text, '', 'scoop') || []).forEach((p) => { if (!was.includes(p) && !list.includes(p)) { list.push(p); extra++; } });
      }
      const next = T.set(base, '', 'scoop', T.arrayLiteral(list, true));
      const r = await writeFile(INJ, next);
      if (!r.ok) { toastErr('CFG-01', t('toast.writeFailed', { err: errOf(r) })); return; }
      state.inj = next;
      // Apps whose routing just flipped (added or removed) - managers, this WebUI's host and core Android excluded.
      const changed = before.concat(list).filter((p, i, a) => a.indexOf(p) === i && before.includes(p) !== list.includes(p)
        && T.PKG_RE.test(p) && !NO_CLOSE.includes(p) && !MANAGER_PKGS.includes(p));
      const off = before.filter((p) => !list.includes(p) && T.PKG_RE.test(p));
      const on = list.filter((p) => !before.includes(p));
      if (off.length || on.length) {
        const cur = (await sh('cat ' + q(AUTO_SKIP) + ' 2>/dev/null')).out.split('\n').map((x) => x.trim()).filter((x) => T.PKG_RE.test(x));
        const skip = Array.from(new Set(cur.concat(off))).filter((p) => !on.includes(p));
        const want = skip.join('\n');
        const w = await confirmed(await sh(skip.length ? "printf '%s\\n' " + skip.map(q).join(' ') + ' > ' + q(AUTO_SKIP) : 'rm -f ' + q(AUTO_SKIP)),
          'auto_skip', async () => (skip.length ? fileIs(AUTO_SKIP, want) : /^@@GONE@@$/m.test((await sh('[ ! -f ' + q(AUTO_SKIP) + ' ] && echo @@GONE@@')).out || '')));
        if (!w.ok) toastErr('CFG-01', t('toast.writeFailed', { err: w.err }));
      }
      baseline = JSON.stringify(list);
      refreshDirty();
      if (extra) draw();
      // Make the new routing take hold now: stop each changed app and drop its cache (cache only, never data, so
      // logins and settings stay), then restart keymint once so OMK rereads the scope. A toast says what it did.
      if (changed.length) {
        const act = changed.map((p) => p === 'com.google.android.gms'
          ? 'killall com.google.android.gms.unstable 2>/dev/null || pkill -f com.google.android.gms.unstable 2>/dev/null; true'
          : 'am force-stop ' + q(p) + ' 2>/dev/null; rm -rf ' + q('/data/data/' + p + '/cache') + '/* ' + q('/data/data/' + p + '/code_cache') + '/* 2>/dev/null; true');
        await sh(act.join('; '));
        const a0 = changed.length === 1 && appCache ? appCache.find((x) => x.pkg === changed[0]) : null;
        const who = changed.length === 1 ? (a0 && a0.label ? a0.label : changed[0]) : t('targets.appsN', { n: changed.length });
        if (await restart('keymint', true)) toast(t('targets.applied', { who }));
      }
    }

    const cardManual = h('div', { class: 'card' },
      h('p', { class: 'note' }, t('targets.note') + (stored === null ? ' ' + t('targets.noList') : '')),
      h('div', { class: 'card-title' }, t('targets.manual')),
      h('div', { class: 'setting-desc', style: 'margin:-4px 0 8px' }, t('targets.manualDesc')),
      h('div', { class: 'addrow' }, input, h('button', { class: 'btn', onclick: () => { add(input.value); input.value = ''; } }, t('btn.add'))),
      h('div', { class: 'presets' }, h('span', { class: 'dim' }, t('targets.quick')),
        ...['com.google.android.gms', 'com.google.android.gsf', 'com.android.vending', 'io.github.vvb2060.keyattestation']
          .map((p) => h('button', { class: 'btn small', onclick: () => add(p) }, p.split('.').pop()))),
      h('div', { class: 'actions' }, restartInjectorBtn(), spin, unsaved));
    busyEls.push(cardManual);

    // card: add new apps automatically (on by default; the monitor is autotarget.sh)
    const autoCb = h('input', { type: 'checkbox' });
    autoCb.checked = true; autoCb.disabled = true;
    const autoInfo = h('div', { class: 'setting-desc auto-info' });
    const loadAuto = async () => {
      const [fl, st, lg] = await Promise.all([
        sh('cat ' + q(AUTO_FLAG) + ' 2>/dev/null'), sh('sh ' + q(AUTO_SH) + ' status 2>/dev/null'), sh('tail -n 20 ' + q(AUTO_LOG) + ' 2>/dev/null')]);
      autoCb.checked = fl.out.trim() !== '0';
      autoCb.disabled = false;
      const running = /running/.test(st.out);
      const added = [];
      lg.out.split('\n').reverse().forEach((l) => {
        const m = /^\d+ ([A-Za-z0-9_.]+)$/.exec(l.trim());
        if (m && !added.includes(m[1]) && added.length < 5) added.push(m[1]);
      });
      autoInfo.textContent = '';
      autoInfo.appendChild(h('span', { class: 'pill ' + (running ? 'ok' : 'warn') }, t(running ? 'targets.auto.running' : 'targets.auto.stopped')));
      if (added.length) autoInfo.appendChild(h('div', { class: 'auto-recent' }, t('targets.auto.recent', { list: added.join(', ') })));
    };
    autoCb.addEventListener('change', async () => {
      autoCb.disabled = true;
      const on = autoCb.checked;
      const r = await shSaved('mkdir -p ' + q(HOME) + ' && chmod 700 ' + q(HOME) + '; echo ' + (on ? '1' : '0') + ' > ' + q(AUTO_FLAG) + (on ? '; sh ' + q(AUTO_SH) + ' start' : ''),
        'auto_target', '[ "$(cat ' + q(AUTO_FLAG) + ' 2>/dev/null)" = ' + (on ? '1' : '0') + ' ]');
      if (!r.ok) { toastErr('CFG-01', t('toast.writeFailed', { err: r.err })); autoCb.checked = !on; }
      else toast(t(on ? 'targets.auto.onToast' : 'targets.auto.offToast'));
      await loadAuto();
    });
    loadAuto();
    const cardAuto = h('div', { class: 'card' },
      h('div', { class: 'setting-row' },
        h('div', { class: 'text' }, h('span', { class: 'lbl' }, t('targets.auto.title')), h('small', {}, t('targets.auto.desc'))),
        h('label', { class: 'switch' }, autoCb, h('span', { class: 'slider' }))),
      autoInfo);

    // card 2: app list
    const search = h('input', { type: 'search', class: 'search-input', placeholder: t('targets.search'), autocapitalize: 'off', spellcheck: 'false' });
    search.value = appUi.search;
    search.addEventListener('input', () => { appUi.search = search.value; draw(); });
    const sys = h('input', { type: 'checkbox' });
    sys.checked = appUi.showSystem;
    sys.addEventListener('change', () => { appUi.showSystem = sys.checked; draw(); });
    const sortSel = h('select', { 'aria-label': t('targets.sortDir') },
      ...['selected', 'name', 'install', 'used'].map((k) => h('option', { value: k }, t('targets.sort.' + k))));
    sortSel.value = appUi.sortKey;
    const dirBtn = h('button', { class: 'sort-dir-btn', 'aria-label': t('targets.sortDir') }, appUi.asc ? '↑' : '↓');
    sortSel.addEventListener('change', () => {
      appUi.sortKey = sortSel.value;
      appUi.asc = appUi.sortKey === 'selected' || appUi.sortKey === 'name';
      dirBtn.textContent = appUi.asc ? '↑' : '↓';
      draw();
    });
    dirBtn.addEventListener('click', () => { appUi.asc = !appUi.asc; dirBtn.textContent = appUi.asc ? '↑' : '↓'; draw(); });


    // Select all (what is listed right now), deselect unnecessary (root tools, Xposed modules, ...), refresh the app list
    const selectAll = () => runBulk(async () => {
      let n = 0;
      shown.forEach((a) => { if (!a.missing && !list.includes(a.pkg)) { list.push(a.pkg); n++; } });
      refreshDirty();
      toast(t('targets.selectedN', { n }));
    });
    const deselectUnnecessary = () => {
      if (!list.length) { toast(t('targets.nothingToDeselect')); return; }
      runBulk(async () => {
        const names = list.filter((p) => T.PKG_RE.test(p));
        // Xposed/LSPosed modules: the APK ships xposed_init or xposed/module.prop (same check as Tricky Addon).
        // The APK of every listed app comes from ONE package-manager call ("package:<apk>=<name>"; the path itself can
        // hold "="): a "pm path" per app started a Java process each, seconds for a long list with the page frozen.
        const r = await sh('W=" ' + names.join(' ') + ' "; pm list packages -f 2>/dev/null | while IFS= read -r l; do l=${l#package:}; p=${l##*=}; ' +
          'case "$W" in *" $p "*) a=${l%=*}; unzip -l "$a" 2>/dev/null | grep -qE "xposed_init|xposed/module.prop" && echo "$p" ;; esac; done');
        const drop = new Set((window.OMK_EXCLUDE || []).concat(r.out.split('\n').map((x) => x.trim()).filter(Boolean)));
        const before = list.length;
        for (let i = list.length - 1; i >= 0; i--) if (drop.has(list[i])) list.splice(i, 1);
        refreshDirty();
        toast(t('targets.deselectedN', { n: before - list.length }));
      });
    };
    const refreshApps = async (btn) => {
      btn.disabled = true;
      countEl.textContent = t('targets.loading');
      appCache = null;
      const apps = await loadApps();
      btn.disabled = false;
      if (apps === null) { countEl.textContent = t('targets.couldNotList'); appCache = null; return; }
      draw();
      toast(t('targets.refreshed', { n: apps.length }));
    };
    const bSel = h('button', { class: 'btn small', onclick: selectAll }, t('targets.selectAll'));
    const bUnn = h('button', { class: 'btn small', onclick: () => deselectUnnecessary(bUnn) }, t('targets.deselectUnnecessary'));
    const bRef = h('button', { class: 'btn small', onclick: () => refreshApps(bRef) }, t('targets.refresh'));

    const listTitle = h('div', { class: 'card-title' }, t(vbl ? 'targets.vb.title' : 'targets.listTitle'));
    const bulk = h('div', { class: 'presets list-actions' }, bSel, bUnn, bRef);
    const vbNote = h('div', { class: 'setting-desc vb-note' });
    const setLayer = (x) => {
      appUi.layer = x === 'vb' && vbOk ? 'vb' : 'omk';
      vbl = appUi.layer === 'vb';
      Array.from(seg.children).forEach((b) => b.classList.toggle('on', b.dataset.layer === appUi.layer));
      listTitle.textContent = t(vbl ? 'targets.vb.title' : 'targets.listTitle');
      bSel.style.display = bUnn.style.display = vbl ? 'none' : '';
      cardAuto.style.display = cardManual.style.display = vbl ? 'none' : '';
      vbNote.style.display = vbl ? '' : 'none';
      if (vbl) {
        const loaded = /^loaded/.test(state.rkpvb.st.STATE || '');
        vbNote.textContent = '';
        vbNote.appendChild(h('div', {}, t('targets.vb.desc')));
        vbNote.appendChild(h('div', { class: 'actions' }, h('span', { class: 'pill ' + (loaded ? 'ok' : 'warn') }, t(loaded ? 'targets.vb.live' : 'targets.vb.notLoaded')),
          h('button', { class: 'btn small', onclick: () => openRkpAt('lkm') }, t('keybox.vbOpen'))));
      }
      draw();
    };
    const seg = h('div', { class: 'seg', role: 'group', 'aria-label': t('targets.vb.layer') },
      h('button', { class: 'seg-btn', 'data-layer': 'omk', onclick: () => setLayer('omk') }, t('targets.vb.omk')),
      h('button', { class: 'seg-btn', 'data-layer': 'vb', onclick: () => setLayer('vb') }, t('targets.vb.vb')));
    const cardList = h('div', { class: 'card' },
      vbOk ? seg : null,
      listTitle,
      vbNote,
      bulk,
      search,
      h('div', { class: 'filter-row' }, countEl, h('label', {}, h('span', {}, t('targets.showSystem')), sys)),
      h('div', { class: 'sort-row' }, sortSel, dirBtn),
      container);
    busyEls.push(cardList);
    // Order: the app list on top, then the auto-add monitor, then the "add by package name" box at the bottom.
    wrap.appendChild(cardList);
    wrap.appendChild(cardAuto);
    wrap.appendChild(cardManual);
    setLayer(appUi.layer);

    loadApps().then((apps) => {
      if (apps === null) { countEl.textContent = t('targets.couldNotList'); appCache = null; return; }
      draw();
    });
    // The monitor may have changed the file since the WebUI started: pick that up unless there are unsaved edits.
    readFile(INJ).then((r) => {
      if (!r.ok || r.text === state.inj || JSON.stringify(list) !== baseline) return;
      state.inj = r.text;
      const fresh = T.getArray(r.text, '', 'scoop') || [];
      list.length = 0; fresh.forEach((p) => list.push(p));
      baseline = JSON.stringify(list);
      draw();
    });
    return wrap;
  }

  // Large state glyphs for the hero card watermark (own drawings; static strings only).
  const GLYPH = {
    active: '<svg viewBox="0 0 24 24"><path d="M5 12.5l4.5 4.5L19 7.5" fill="none" stroke="currentColor" stroke-width="3.2" stroke-linecap="round" stroke-linejoin="round"/></svg>',
    error: '<svg viewBox="0 0 24 24"><path d="M12 5v9" fill="none" stroke="currentColor" stroke-width="3.2" stroke-linecap="round"/><circle cx="12" cy="19" r="1.9" fill="currentColor"/></svg>',
    restart: '<svg viewBox="0 0 24 24"><path d="M19 12a7 7 0 1 1-2.1-5" fill="none" stroke="currentColor" stroke-width="3" stroke-linecap="round"/><path d="M19.5 4v4.5H15" fill="none" stroke="currentColor" stroke-width="3" stroke-linecap="round" stroke-linejoin="round"/></svg>',
    inactive: '<svg viewBox="0 0 24 24"><path d="M9 6v12M15 6v12" fill="none" stroke="currentColor" stroke-width="3.4" stroke-linecap="round"/></svg>',
    missing: '<svg viewBox="0 0 24 24"><circle cx="10.5" cy="10.5" r="5.5" fill="none" stroke="currentColor" stroke-width="3"/><path d="M15 15l5 5" fill="none" stroke="currentColor" stroke-width="3.2" stroke-linecap="round"/></svg>'
  };

  // First-page status card. Layout idea (tinted rounded hero with a big state glyph, then a
  // label/value card) follows the ITxiao6666/OhMyKeymint WebUI (Apache-2.0); code is our own.
  function omkCard() {
    const o = state.omk;
    const st = o.status;
    const kind = { active: 'ok', restart: 'info', inactive: 'dim', missing: 'warn', error: 'bad' }[st] || 'warn';
    let detail;
    if (st === 'active') detail = t('omk.d.active', { version: o.version });
    else if (st === 'restart') detail = t('omk.d.restart', { version: o.version });
    else if (st === 'inactive') detail = t(o.reason === 'disabled' ? 'omk.d.disabled' : 'omk.d.stopped', { version: o.version });
    else if (st === 'error') detail = t('omk.d.' + (o.reason || 'checkfail'), { author: o.author });
    else detail = t('omk.d.missing');
    const glyph = h('span', { class: 'hero-glyph', 'aria-hidden': 'true' });
    glyph.innerHTML = GLYPH[st] || GLYPH.error;
    // the keybox in use and how long it is still valid (heroKbFill); not when OMK is not installed
    const heroKb = st === 'missing' ? null : h('div', { class: 'hero-kb', id: 'heroKb' });
    if (heroKb) { if (state.kbUse === undefined) loadKbUse(); else heroKbFill(heroKb); }
    const hero = h('div', { class: 'status-hero ' + kind },
      h('div', { class: 'hero-text' },
        h('div', { class: 'hero-label' }, (OMK_EMOJI[st] || OMK_EMOJI.error) + ' ' + t('omk.st.' + st)),
        h('div', { class: 'hero-sub' }, detail),
        heroKb),
      glyph);
    hero.addEventListener('click', devTap);

    const yes = (v) => t(v ? 'omk.yes' : 'omk.no');
    const present = st !== 'missing';
    const rows = [[t('omk.row.module'), 'OhMyKeymint', false]];
    if (present) {
      rows.push([t('omk.row.version'), o.version, false]);
      rows.push([t('omk.row.author'), o.author, false]);
      rows.push([t('omk.row.daemon'), st === 'restart' ? t('omk.pending') : yes(o.running), st !== 'restart' && !o.running]);
      rows.push([t('omk.row.config'), st === 'restart' ? t('omk.pending') : yes(state.cfgOk), st !== 'restart' && !state.cfgOk]);
    }
    const info = h('div', { class: 'card info-rows' },
      ...rows.map((r) => h('div', { class: 'info-row' }, h('span', { class: 'info-k' }, r[0]), h('span', { class: 'info-v' + (r[2] ? ' bad' : '') }, r[1]))));

    const actions = h('div', { class: 'actions' });
    if (st === 'missing') {
      actions.appendChild(h('button', { class: 'btn primary', onclick: () => installOmkLatest() }, t('omk.install')));
    }
    if (st === 'restart') actions.appendChild(confirmBtn(t('btn.rebootNow'), 'btn primary', () => { sh('reboot'); }));
    actions.appendChild(h('button', { class: 'btn', onclick: async () => { state.kbUse = undefined; await loadAll(); await refreshManagerStatus(); render(); toast(t('omk.refreshed')); } }, t('omk.refresh')));
    // a fork (or an OMK that cannot be verified) is a variant of OMK, not an error: a quiet note says so
    const variantNote = present && (o.variant === 'fork' || o.variant === 'unverified')
      ? h('p', { class: 'note' }, t(o.variant === 'fork' ? 'omk.forkNote' : 'omk.unverifiedNote', { author: o.author || '?' })) : null;
    return h('div', { class: 'keep-active' }, h('div', { class: 'page-title' }, t('main.title')), hero, info, variantNote, actions, present ? null : omkChannelField());
  }

  // Rewrites the description shown in the module manager (module/status.sh).
  function refreshManagerStatus() {
    return sh('sh /data/adb/modules/omk_control/status.sh');
  }
  // The same, but never in the page's way. Nothing on screen needs its result, and the manager freezes the page while
  // a command runs, so this one is started detached; requests close together (opening the WebUI makes up to three)
  // become one run.
  let statusTimer = null;
  function statusSoon() {
    clearTimeout(statusTimer);
    statusTimer = setTimeout(() => { sh('( sh /data/adb/modules/omk_control/status.sh ) </dev/null >/dev/null 2>&1 &'); }, 1200);
  }

  // Oh My Keymint updates, on two channels (the dropdown on its card, saved like the other choices):
  //   release  qwq233's releases, read from OMK's own update link (the update.json on its "changelog" branch, the same
  //            file the module manager reads; one small file, not the GitHub API)
  //   canary   the daily build of qwq233's newest commit from the fork Najip/OhMyKeymint (one rolling pre-release tagged
  //            "Canary"; its code is unmodified, only the version and update link differ), read from the GitHub API
  // Compared by versionCode (OMK's commit count), so the "-<commit>" part of the tags does not matter. The check made by
  // itself when the WebUI opens (quiet: no toasts) reads the update.json, and the Canary release only when Canary is the
  // chosen channel; Check for update reads both. Size and SHA-256 of a release zip come from its GitHub release.
  const OMK_UPDATE_JSON = 'https://raw.githubusercontent.com/qwq233/OhMyKeymint/changelog/update.json';
  const OMK_DL = 'https://github.com/qwq233/OhMyKeymint/releases/download/';
  const OMK_CANARY = 'Najip/OhMyKeymint';
  const OMK_CH_KEY = 'omk_control_omk_channel';
  function omkChannel() {
    let c = 'release';
    try { c = localStorage.getItem(OMK_CH_KEY) || 'release'; } catch (e) { /* ignore */ }
    return PIF_CHANNELS.includes(c) ? c : 'release';
  }
  async function omkRelease() {
    const r = await fetch(OMK_UPDATE_JSON + '?t=' + Date.now(), { cache: 'no-store' });
    if (!r.ok) throw new Error('http ' + r.status);
    const u = await r.json();
    const tag = String(u.version || ''), code = parseInt(u.versionCode, 10) || 0;
    if (!tag || !code) return { none: true };
    const zip = String(u.zipUrl || '').startsWith(OMK_DL) && /\.zip$/i.test(u.zipUrl) ? String(u.zipUrl) : '';
    // OMK's own changelog (the "changelog" link of its update.json, on its changelog branch), for What's new
    const changelog = String(u.changelog || '').startsWith('https://raw.githubusercontent.com/qwq233/OhMyKeymint/') ? String(u.changelog) : '';
    return { tag, code, zip, size: 0, sha: '', url: 'https://github.com/qwq233/OhMyKeymint/releases/tag/' + encodeURIComponent(tag), changelog };
  }
  async function omkCanary() {
    const page = 'https://github.com/' + OMK_CANARY + '/releases/tag/Canary';
    try {
      const rel = await ghJson('https://api.github.com/repos/' + OMK_CANARY + '/releases/tags/Canary');
      const ci = window.OMKVer.pifCanaryInfo(rel);
      if (!ci) return { none: true };
      const zip = String(ci.asset.browser_download_url || '').startsWith('https://github.com/' + OMK_CANARY + '/releases/download/Canary/') ? ci.asset.browser_download_url : '';
      return { tag: ci.tag, code: ci.code, zip, size: ci.asset.size || 0, sha: shaOk(ci.asset), url: rel.html_url || page, body: String(rel.body || '') };
    } catch (e) { return /http 404/.test((e && e.message) || '') ? { none: true } : { err: true, url: page }; }
  }
  // The chosen channel's offer as state.latest (what the card, the Main prompt and the module description show):
  // action is update | switch | current | ahead (or install when OMK is missing); "newer" is what counts as an update
  // (a switch to Canary does, it is built from the newest commit; a switch back to Release does not).
  async function omkSelect() {
    const ch = omkChannel(), lt = ch === 'canary' ? state.omkCan : state.omkRel, o = state.omk || {};
    if (!lt || !lt.tag) { state.latest = lt ? Object.assign({ channel: ch }, lt) : null; return; }
    const action = o.status === 'missing' ? 'install' : window.OMKVer.pifAction({ version: o.version, code: o.code }, ch, lt);
    const newer = action === 'update' || (action === 'switch' && ch === 'canary');
    // a release zip to install: its size and SHA-256 from the GitHub release (the zip is checked either way)
    if (ch === 'release' && (newer || action === 'switch' || action === 'install') && lt.zip && !lt.sha) {
      try {
        const rel = await ghJson('https://api.github.com/repos/qwq233/OhMyKeymint/releases/tags/' + encodeURIComponent(lt.tag));
        const a = (rel.assets || []).find((x) => x.browser_download_url === lt.zip);
        if (a) { lt.size = a.size || 0; lt.sha = shaOk(a); }
      } catch (e) { /* only the checksum is skipped; the zip is still checked to be the original OMK */ }
    }
    state.latest = Object.assign({}, lt, { channel: ch, action, newer, comparable: (o.code || 0) > 0 });
    // "OMK-update" on the card, so it cannot be mistaken for an update of this WebUI ("WebUI-update").
    const note = newer ? '⬆️ OMK-update: ' + lt.tag : '';
    await sh('N=/data/adb/omk_control/update.note; ' + (note ? "printf '%s\\n' " + q(note) + ' > "$N"' : 'rm -f "$N"'));
    statusSoon();
  }
  async function checkUpdate(quiet) {
    quiet = quiet === true;
    if (!quiet) toast(t('omk.checking'));
    const ch = omkChannel();
    try { state.omkRel = await omkRelease(); } catch (e) {
      if (ch === 'release') { if (!quiet) toastErr('UPD-08', t('omk.checkFailed')); return; }
    }
    if (!quiet || ch === 'canary') state.omkCan = await omkCanary();
    await omkSelect();
    const l = state.latest;
    if (quiet) { if (l && l.newer) softRender(); return; }
    render();
    if (!l || l.err) toastErr('UPD-08', t('omk.checkFailed'));
    else if (l.none) toast(t('pif.ch.none.' + ch), true);
    else toast(l.newer || l.action === 'switch' ? t('omk.update.newer', { tag: l.tag }) : t('omk.update.current'));
  }

  // Install Oh My Keymint from the Main tab (shown when none is present), from the chosen channel: the same source and
  // installer as the update (installSelfUpdate downloads it with the module's own downloader, bin/dl.jar, and hands it
  // to the root manager). OMK's native service starts at the next boot.
  async function installOmkLatest() {
    if (selfUi.busy) return;
    toast(t('omk.checking'));
    const ch = omkChannel();
    try {
      if (ch === 'canary') state.omkCan = await omkCanary(); else state.omkRel = await omkRelease();
    } catch (e) { toastErr('UPD-08', t('omk.checkFailed')); return; }
    await omkSelect();
    const l = state.latest;
    if (!l || !l.tag || !l.zip) { toast(t(l && l.err ? 'omk.checkFailed' : 'upd.noFull'), true); return; }
    installSelfUpdate(Object.assign({}, l, { newer: true }), 'omk', true);
  }
  // Oh My Keymint updates, in one card laid out like the Settings updater: channel, installed and latest version, then
  // the update button next to What's new and Check for update, so a found update is always right where it was checked.
  // "Revert to <version>": puts back the copy of the module that the last update replaced (selfupdate.sh keeps one per
  // kind); runs in the same update window, applied live or at the next boot like an update. Tap twice.
  function revertBtn(kind, pv, id, cls) {
    return confirmBtn(t('rev.btn', { v: pv.version }), cls || 'btn', () => installSelfUpdate({ tag: pv.version, revert: true, id, variant: pv.variant || '' }, kind));
  }
  async function loadPrev() {
    const r = await sh('sh ' + q(SELFUPD) + ' prev omk; echo @@; sh ' + q(SELFUPD) + ' prev pif');
    const parts = String(r.out || '').split('@@');
    const one = (x) => { const g = (k) => ((x || '').match(new RegExp('^' + k + '=(.*)$', 'm')) || [])[1] || ''; return g('PREV_VERSION') ? { id: g('PREV_ID'), version: g('PREV_VERSION') } : null; };
    state.prev = { omk: one(parts[0]), pif: one(parts[1]) };
  }
  const omkGo = (l) => (l.channel === 'canary'
    ? canaryGate([['Oh My Keymint', 'qwq233']], OMK_ACK, 'omk_canary_ack', state.omkAck, () => { state.omkAck = true; }, () => installSelfUpdate(l, 'omk'))
    : installSelfUpdate(l, 'omk'));
  function omkUpdateCard() {
    const o = state.omk || {}, l = state.latest;
    const rows = [h('div', { class: 'info-row' }, h('span', { class: 'info-k' }, t('upd.installed')), h('span', { class: 'info-v' }, o.version || '?'))];
    if (l && l.tag) rows.push(h('div', { class: 'info-row' }, h('span', { class: 'info-k' }, t('pif.row.' + l.channel)), h('span', { class: 'info-v' }, l.tag)));
    const notes = [], acts = [];
    const done = selfUi.kind === 'omk' && !selfUi.busy;
    if (done && selfUi.updated) {
      if (selfUi.apply !== 'reboot') notes.push(h('p', { class: 'note' }, t('omk.liveNote')));
      else if (!selfUi.rebootLater) {
        notes.push(h('p', { class: 'note warn' }, t({ boot: 'omk.rebootBoot', restart: 'omk.rebootRestart' }[selfUi.why] || 'omk.rebootNote')));
        acts.push(confirmBtn(t('btn.rebootDevice'), 'btn primary', () => { sh('reboot'); }));
        acts.push(h('button', { class: 'btn', onclick: () => { selfUi.rebootLater = true; render(); } }, t('btn.rebootLater')));
      }
    }
    // the update button stays here after an update too (like the Settings updater): Update / Switch, or Install again
    if (l && l.tag) {
      if (!(done && selfUi.updated)) {
        if (l.action === 'current') notes.push(h('p', { class: 'note' }, t('pif.upd.current')));
        else if (l.action === 'ahead') notes.push(h('p', { class: 'note' }, t('pif.upd.canary')));
      }
      if (l.action === 'update' || l.action === 'switch') {
        // a Canary version is long and already shown in the row above: its buttons do not repeat it
        const lbl = l.action === 'switch' ? t('pif.ch.switch.' + l.channel, { tag: l.tag }) : l.channel === 'canary' ? t('pif.ch.updateCanary') : t('omk.updateTo', { tag: l.tag });
        acts.push(l.zip ? confirmBtn(lbl, 'btn primary', () => omkGo(l)) : h('button', { class: 'btn primary', onclick: () => openExternal(l.url || OMK_RELEASES) }, lbl));
      } else if (l.action === 'current' && l.zip) acts.push(confirmBtn(t('rec.reinstall'), 'btn', () => omkGo(l)));
    } else if (l && l.none) notes.push(h('p', { class: 'note' }, t('pif.ch.none.' + l.channel)));
    else if (l && l.err) notes.push(h('p', { class: 'note warn' }, t('omk.checkFailed')));
    if (done && selfUi.failed) notes.push(h('p', { class: 'note warn' }, t('prog.failed', { why: selfUi.failed })));
    if (done && (selfUi.updated || selfUi.failed)) acts.push(h('button', { class: 'btn', onclick: () => updWinOpen(true) }, t('prog.showOutput')));
    if (l && l.tag) acts.push(h('button', { class: 'btn', onclick: () => openOmkLog(l) }, t('log.btn')));
    acts.push(h('button', { class: 'btn', disabled: selfUi.busy ? 'disabled' : null, onclick: () => checkUpdate() }, t('omk.checkUpdate')));
    const pv = state.prev && state.prev.omk;
    if (pv && pv.version) acts.push(revertBtn('omk', pv, 'oh_my_keymint'));
    return h('div', { class: 'card', id: 'omk-upd-card' },
      h('div', { class: 'card-title' }, t('omk.ch.label')),
      updOpts('omkauto', 'omkmain'),
      omkChannelField(),
      h('div', { class: 'info-list' }, ...rows),
      ...notes,
      h('div', { class: 'actions' }, ...acts));
  }
  // Channel picker of the OMK card, with the short Canary note under it (closed for good with its Dismiss button)
  function omkChannelField() {
    const ch = omkChannel();
    const sel = h('select', { 'aria-label': t('omk.ch.label') }, ...PIF_CHANNELS.map((c) => h('option', { value: c }, t('pif.ch.' + c))));
    sel.value = ch;
    sel.addEventListener('change', async () => {
      lsSet(OMK_CH_KEY, sel.value); bg(savePrefs());
      if (sel.value === 'canary' && !state.omkCan) state.omkCan = await omkCanary();
      await omkSelect(); render();
    });
    return h('div', {},
      h('div', { class: 'field', style: 'margin:10px 0' }, h('span', { class: 'lbl' }, t('upd.channel')), sel),
      null);
  }

  // This addon's own update check (Settings). Three channels, all looked up in one press (two GitHub requests, no login):
  //   release      newest full release
  //   pre          newest release or pre-release (never the rolling canary)
  //   canary (CI)  the rolling build that the CI workflow publishes under the release tag "canary". CI artifacts themselves
  //                need a GitHub login to download, so the workflow also attaches each CI build to that public release.
  // The dropdown picks which channel the Update button and the line in the module description follow.
  const UPD_CHANNELS = ['canary', 'pre', 'release'];
  function updChannel() {
    let c = 'release';
    try { c = localStorage.getItem(UPD_KEY) || 'release'; } catch (e) { /* ignore */ }
    return UPD_CHANNELS.includes(c) ? c : 'release';
  }
  async function ghJson(url) {
    const r = await fetch(url, { headers: { Accept: 'application/vnd.github+json' } });
    if (!r.ok) throw new Error('http ' + r.status);
    return r.json();
  }
  async function writeSelfNote() {
    const sl = state.selfLatest && state.selfLatest[updChannel()];
    // "WebUI-update" plus the chosen channel, so it is not mistaken for an OhMyKeymint update ("OMK-update").
    const CH = { release: 'Release', pre: 'Pre-release', canary: 'Canary' };
    const snote = sl && sl.newer ? '⬆️ WebUI-update: ' + sl.tag + ' (' + CH[updChannel()] + ')' : '';
    await sh('N=/data/adb/omk_control/self_update.note; ' + (snote ? "printf '%s\\n' " + q(snote) + ' > "$N"' : 'rm -f "$N"'));
    statusSoon();
  }
  async function checkSelfUpdate(quiet) {
    quiet = quiet === true;
    if (!quiet) toast(t('omk.checking'));
    const repo = REPO_URL.replace('https://github.com/', '');
    const V = window.OMKVer;
    let list;
    try { list = await ghJson('https://api.github.com/repos/' + repo + '/releases?per_page=30'); } catch (e) { if (!quiet) toastErr('UPD-08', t('omk.checkFailed') + ' (' + ((e && e.message) || '?') + ')'); return; }
    let cj = null;
    try { cj = await ghJson('https://api.github.com/repos/' + repo + '/releases/tags/canary'); } catch (e) { cj = null; }
    const dl = 'https://github.com/' + repo + '/releases/download/';
    const assetOf = (rel) => (rel.assets || []).find((x) => /\.zip$/i.test(x.name || '') && String(x.browser_download_url || '').startsWith(dl));
    const mk = (rel) => {
      if (!rel) return { none: true };
      const cmp = V.isNewer(state.selfVersion, rel.tag_name, false);
      const a = assetOf(rel);
      return { tag: String(rel.tag_name), url: rel.html_url || (REPO_URL + '/releases'), zip: a ? a.browser_download_url : '', size: (a && a.size) || 0, sha: (a && a.digest) || '', newer: cmp === true, comparable: cmp !== null, body: String(rel.body || '') };
    };
    let canary = { none: true };
    const ci = V.canaryInfo(cj);
    if (ci) {
      const n = V.canaryNewer(state.selfCode, ci);
      const zip = String(ci.asset.browser_download_url || '').startsWith(dl) ? ci.asset.browser_download_url : '';
      canary = { tag: ci.tag, url: cj.html_url || (REPO_URL + '/releases/tag/canary'), zip, size: ci.asset.size || 0, sha: ci.asset.digest || '', newer: n === null ? ci.tag !== state.selfVersion : n, comparable: n !== null, body: String(cj.body || '') };
    }
    state.selfLatest = { release: mk(V.pickLatestFull(list)), pre: mk(V.pickLatestPre(list)), canary };
    // kept for the check when the WebUI opens (valid while this version is installed)
    state.updCache = { t: Date.now(), v: state.selfVersion, latest: state.selfLatest };
    sh('mkdir -p ' + q(HOME) + ' && echo ' + q(b64(JSON.stringify(state.updCache))) + ' | base64 -d > ' + q(UPD_CACHE));
    await writeSelfNote();
    if (quiet) { softRender(); return; }
    render();
    const sl = state.selfLatest[updChannel()];
    if (sl.none) toast(t('upd.none.' + updChannel()), true);
    else toast(sl.newer ? t('omk.update.newer', { tag: sl.tag }) : sl.comparable ? t('upd.current.' + updChannel()) : t('omk.update.unknown', { tag: sl.tag }));
  }

  // Recommended pair: RKP-Mfr-Auto-Match (omk_check.sh). Five states:
  //   installed  switched on and it ran at this boot  -> "Connected" (green)
  //   disabled   switched off in the module manager   -> "Installed, switched off" (grey), with how to switch it on
  //   pending    just installed, starts after a reboot
  //   error      switched on but not working (mfrErr: fork | files | notrun | zygisk) -> red, with the reason; a module
  //              that is not the original or misses files can be installed again from here
  //   missing    not installed -> a quiet grey "optional" pill, what the pair adds, and a plain (not highlighted)
  //              Install button: it is a suggestion, OMK works without it
  function recommendedCard() {
    const o = state.omk;
    const st = o.mfr, ver = o.mfrVersion || '?';
    const err = st === 'error' ? (o.mfrErr || 'notrun') : '';
    const pill = {
      installed: ['ok', '\uD83D\uDD17 ' + t('rec.connected', { version: ver })],
      pending: ['ok', '\uD83D\uDFE2 ' + t('rec.pending')],
      disabled: ['info', '\u23F8\uFE0F ' + t('rec.disabled', { version: ver })],
      error: ['bad', '\u26A0\uFE0F ' + t('rec.error', { version: ver })],
    }[st] || ['info', t('rec.missing')];
    const canInstall = st === 'missing' || err === 'fork' || err === 'files';
    const installBtn = canInstall ? h('div', { class: 'actions' }, h('button', { class: 'btn', disabled: teeUi.busy ? 'disabled' : null, onclick: () => teeRun('rkp', 'rec.done') },
      teeUi.busy ? t('tee.working') : t(st === 'missing' ? 'rec.install' : 'rec.reinstall'))) : null;
    return h('div', { class: 'card keep-active' },
      h('div', { class: 'card-title' }, t('rec.title')),
      h('div', { class: 'rec-row' },
        h('div', { class: 'rec-text' }, h('div', { class: 'app-pkg' }, 'RKP-Mfr-Auto-Match'), h('small', {}, t('rec.mfr.desc'))),
        h('span', { class: 'pill ' + pill[0] }, pill[1])),
      st === 'disabled' ? h('p', { class: 'note' }, t('rec.disabledNote')) : null,
      err ? h('p', { class: 'note warn' }, t('rec.err.' + err)) : null,
      h('div', { class: 'rec-pair' }, h('small', { class: 'rec-pair-title' }, t(st === 'installed' ? 'rec.pairOn' : 'rec.pairOff')),
        h('ul', {}, h('li', {}, t('rec.pair.1')), h('li', {}, t('rec.pair.2')), h('li', {}, t('rec.pair.3')))),
      h('p', { class: 'note' }, t('rec.optional')),
      installBtn,
      canInstall ? h('p', { class: 'dim small-label' }, t('rec.note')) : null);
  }

  // Play Integrity provider health: which module, whether it is on, whether a restart is still needed, Zygisk.
  // A short "checking" row for something that is still loading in the background.
  const checkingRow = () => h('div', { class: 'inline-load' }, h('span', { class: 'mini-spin', 'aria-hidden': 'true' }), t('app.checking'));
  const pifName = (m) => (['inject', 'main', 'fork'].includes(m.variant) ? t('pif.v.' + m.variant) : m.name);
  const pifShort = (m) => (['inject', 'main', 'fork'].includes(m.variant) ? t('pif.s.' + m.variant) : m.name);   // without the maintainer
  const PIF_EM = { active: '✅', restart: '🔄', inactive: '💤', missing: '🟡', paused: '⏸️' };
  // The two providers the Play Integrity tab can install: always in its list, installed or not.
  const PIF_ADD = ['inject', 'fork'];
  // What the Play Integrity tab remembers while the WebUI is open: the switch (busy) or action (act) under way, which
  // "More" rows are open, the output of each provider's last action, and when updates were last checked.
  const pifUi = { busy: '', act: '', more: {}, out: {}, checkedAt: 0 };
  const PIF_KIND = { active: 'ok', restart: 'info', inactive: 'info', missing: 'warn', paused: 'info' };
  // Is PIF Inject really injecting? pif_check.sh's PIF_INJECT: its own script-only switch (set in its WebUI, not by a hot
  // swap) or a failed last injection (its own status line) leave it loaded and "on", but Play Integrity gets nothing
  // from it. The note for that provider, or ''.
  const pifInjNote = (m) => (m && m.variant === 'inject' && m.loaded && !m.paused && state.pif &&
    ['scriptonly', 'failed'].includes(state.pif.inject) ? t('pif.inj.' + state.pif.inject) : '');
  // What the provider list (pif_check.sh) means, worked out once for every card that shows it:
  //   hot      PIF Inject and Play Integrity Fork on a manager that can keep both: they are switched live (pif_pick.sh)
  //   run      the ones at work right now: loaded at boot and not paused
  //   pick     the one a hot pair is set to
  //   pending  that pick is not loaded yet: it takes over at the next reboot, and until then nothing changes
  //   clash    the ids of the ones that are at work at the same time (they get in each other's way)
  //   reboot   something is waiting for a reboot
  function pifView() {
    const p = state.pif, mods = (p && p.mods) || [];
    const hot = !!(p && p.keep2) && mods.length > 1 && mods.every((m) => m.variant === 'inject' || m.variant === 'fork');
    const run = mods.filter((m) => m.status === 'active' || (m.loaded && !m.paused));
    const pick = hot && p.pick ? mods.find((m) => m.id === p.pick) || null : null;
    const pending = pick && !pick.loaded ? pick : null;
    const restart = mods.filter((m) => m.status === 'restart');
    // Two at work at once: both switched on and none paused (pif_check.sh), or, in a hot pair, both loaded and none
    // paused while one of them is already marked to go (so it no longer counts as switched on).
    const clash = (p && p.conflict ? p.conflict.split(' ') : []).concat(hot && run.length > 1 ? run.map((m) => m.id) : []);
    return { p, mods, hot, run, pick, pending, restart, clash, reboot: restart.length > 0 || !!pending };
  }
  // Magisk removes marked modules once more right after the boot scripts, and Play Integrity Fork (id playintegrityfork)
  // marks PIF Inject's id from its boot script: there, switching to the Fork means PIF Inject is gone at that reboot.
  const pifEats = (v) => !!v.p && v.p.mgr === 'magisk' && v.mods.some((m) => m.id === 'playintegrityfork') &&
    v.mods.some((m) => m.variant === 'inject' && m.id === 'playintegrityfix');
  // The card on Main: one row per installed provider, and with several installed one selector for which one runs.
  // The pill says what runs now; the selector says what runs after the next boot. Everything else about the providers
  // (install, updates, their own WebUI) is on the Play Integrity tab.
  function pifCard() {
    if (state.loading.pif) return h('div', { class: 'card keep-active' }, h('div', { class: 'card-title' }, t('pif.title')), checkingRow());
    const v = pifView(), p = v.p;
    if (!p) return null;
    const rows = [];
    if (!p.mods.length) {
      rows.push(h('div', { class: 'rec-row' }, h('div', { class: 'rec-text' }, h('small', {}, t('pif.d.missing'))),
        h('span', { class: 'pill warn' }, PIF_EM.missing + ' ' + t('pif.st.missing'))));
    } else {
      const many = p.mods.length > 1;
      p.mods.forEach((m) => {
        const known = ['inject', 'main', 'fork'].includes(m.variant);
        const chosen = v.pick ? m === v.pick : m.want;
        rows.push(h('div', { class: 'rec-row pif-row' + (many && !chosen ? ' dim' : '') },
          h('div', { class: 'rec-text' }, h('div', { class: 'app-pkg' }, pifName(m)),
            h('small', {}, [known && m.name !== t('pif.v.' + m.variant) ? m.name : '', m.version].filter(Boolean).join(' · '))),
          h('span', { class: 'pill ' + (PIF_KIND[m.status] || 'warn') }, (PIF_EM[m.status] || '⚠️') + ' ' + t('pif.st.' + m.status))));
        // why a restart is needed is said for every provider: with two installed, "to be removed" must not go unseen
        if (m.status === 'restart') rows.push(h('p', { class: 'note' }, t('pif.r.' + m.reason)));
        else if (m.status === 'inactive' && !many) rows.push(h('p', { class: 'note' }, t('pif.d.disabled')));
        // PIF Inject switched on and loaded, yet not injecting: its own script-only switch, or its last try failed
        if (pifInjNote(m)) rows.push(h('p', { class: 'note warn' }, pifInjNote(m)));
      });
    }
    if (p.conflict) rows.push(h('p', { class: 'note warn' }, t('pif.conflict', { ids: p.conflict.split(' ').join(', ') })));
    rows.push(h('div', { class: 'rec-row' }, h('div', { class: 'rec-text' }, h('small', {}, 'Zygisk' + (p.zygisk ? ': ' + p.zygisk.name : ''))),
      h('span', { class: 'pill ' + (p.zygisk && p.zygisk.on ? 'ok' : 'warn') },
        p.zygisk ? (p.zygisk.on ? '✅ ' + t('pif.zy.on') : '💤 ' + t('pif.zy.off')) : '🟡 ' + t('pif.zy.missing'))));
    // which one runs, at the bottom of the card
    if (p.mods.length > 1) {
      // the pick of a hot pair, else the only one switched on
      const on = p.mods.filter((m) => m.want);
      const cur = v.pick ? v.pick.id : on.length === 1 ? on[0].id : '';
      rows.push(h('div', { class: 'field', style: 'margin:10px 0 4px' }, h('span', { class: 'lbl' }, t('pif.use.title')),
        h('div', { class: 'seg', role: 'radiogroup', 'aria-label': t('pif.use.title') },
          ...p.mods.map((m) => h('button', { type: 'button', role: 'radio', 'aria-checked': m.id === cur ? 'true' : 'false', disabled: pifUi.busy ? 'disabled' : null,
            class: 'seg-btn' + (m.id === cur ? ' on' : ''), onclick: () => { if (m.id !== cur) pifUse(m.id); } }, pifName(m))))));
      if (v.pending) rows.push(h('p', { class: 'note warn' }, t('pi.h.later', { name: pifName(v.pending) })));
      else if (!v.restart.length) rows.push(h('p', { class: 'note' }, t(v.hot ? 'pif.use.noteHot' : 'pif.use.note')));
      if (pifEats(v)) rows.push(h('p', { class: 'note warn' }, t('pi.add.magisk')));
    }
    const actions = [];
    if (v.reboot) actions.push(confirmBtn(t('btn.rebootDevice'), 'btn primary', () => { sh('reboot'); }));
    // none installed: the list on the Play Integrity tab installs one from here
    if (!p.mods.length && active !== 'integrity') actions.push(h('button', { class: 'btn primary', onclick: () => goTab('integrity', 'pif-list') }, t('pif.new.go')));
    return h('div', { class: 'card keep-active' + (pifUi.busy ? ' busy-wait' : ''), id: 'pif-card' },
      h('div', { class: 'card-title' }, t('pif.title')),
      h('p', { class: 'note' }, t('pif.desc')),
      (Date.now() <= PIXEL_NOTE_UNTIL ? h('p', { class: 'note' }, t('pif.pixelNote')) : null),
      ...rows,
      actions.length ? h('div', { class: 'actions' }, ...actions) : null);
  }

  // Switch to one provider: the others are paused (a hot pair, live) or get the manager's disable marker (a reboot).
  // A provider of a hot pair that is not loaded yet takes over at the next reboot; nothing changes before that, and
  // picking the one that runs takes it back. Then the list is read again and the toast says which of these it was.
  // Trace PIF provider actions to the debug log so the two-provider setup is easier to follow over time. The line is kept
  // only while the Debug log switch is on (debuglog.sh drops it otherwise). It carries provider ids, the result and any
  // clash only - never accounts, emails or keys.
  const logPif = (m) => bg(sh('sh ' + q(DBG_SH) + ' log PIF ' + q(m)));

  async function pifUse(id) {
    if (pifUi.busy || selfUi.busy) return;
    const was = pifView();
    pifUi.busy = id; render();
    await nextFrame();
    try {
      const ids = was.mods.map((m) => m.id);
      const r = await sh('sh ' + q(SELFUPD) + ' pif-use ' + q(id) + ' ' + ids.map(q).join(' '));
      const done = /UPD_RESULT=ok/.test(r.out || '');
      const hot = /PICK_HOT=1/.test(r.out || ''), live = !/PICK_LIVE=0/.test(r.out || '');
      await loadPif();
      { const nv = pifView(); logPif('use ' + id + (done ? ' ok' : ' failed') + (hot ? ' hot' : '') + (done && !live ? ' reboot' : '') + (nv.clash && nv.clash.length ? ' clash=' + nv.clash.join(',') : '')); }
      if (!done) { toastErr('CFG-01', t('toast.writeFailed', { err: errOf(r) })); return; }
      const now = pifView(), picked = now.mods.find((m) => m.id === id);
      if (now.clash.length) toast(t('pif.use.both'), true);
      else if (hot && !live) toast(t('pi.h.later', { name: picked ? pifShort(picked) : id }), false, 6000);
      else if (hot && was.pending && was.run.some((m) => m.id === id)) toast(t('pif.use.same'));
      else if (hot) toast(t('pif.use.hot'));
      else if (picked && picked.status === 'restart') toast(t('pif.use.reboot'));
      else toast(t('pif.use.same'));
    } finally { pifUi.busy = ''; render(); }
  }
  // A provider that is marked for removal at the next reboot stays after all.
  async function pifKeep(id) {
    if (pifUi.busy) return;
    pifUi.busy = id; render();
    await nextFrame();
    try {
      const r = await sh('sh ' + q(SELFUPD) + ' pif-keep ' + q(id));
      await loadPif();
      const ok = /UPD_RESULT=ok/.test(r.out || '');
      logPif('keep ' + id + (ok ? ' ok' : ' failed'));
      if (ok) toast(t('pi.kept')); else toastErr('CFG-01', t('toast.writeFailed', { err: errOf(r) }));
    } finally { pifUi.busy = ''; render(); }
  }
  async function pifRefresh() {
    await loadPif(); await loadPrev();
    render(); toast(t('omk.refreshed'));
  }
  // Provider updates, on two channels (saved like the Settings channel):
  //   release  the maintainer's own newest release of the installed variant (KOWX712 / osm0sis)
  //   canary   the daily build of the maintainer's newest commit from the Canary forks (PIF_CANARY): unofficial, may break
  // A check looks up both channels of a provider (two GitHub requests, no login), so changing the channel needs no new
  // request. Updating downloads the zip with this module's own downloader and hands it to the root manager
  // (selfupdate.sh pif-fetch / pif-install, same window as this addon's own update). Fingerprints and spoof settings stay
  // in the provider's own WebUI (KOWX712 asks that prints not be fetched with third-party tools).
  function pifChannel() {
    let c = 'release';
    try { c = localStorage.getItem(PIF_CH_KEY) || 'release'; } catch (e) { /* ignore */ }
    return PIF_CHANNELS.includes(c) ? c : 'release';
  }
  const shaOk = (a) => (a && /^sha256:[0-9a-f]{64}$/i.test(a.digest || '') ? a.digest : '');
  // quiet: started by the WebUI itself (the check when it opens), so the page is only drawn again when nobody is typing.
  // What an earlier check found is kept while a new one runs, and where GitHub could not be asked this time: the
  // channel then keeps its last answer and says why it is not a fresh one (why: rate | net).
  async function checkPifUpdate(variant, quiet) {
    const repo = PIF_REPO[variant]; if (!repo) return;
    const V = window.OMKVer;
    const old = state.pifUpd[variant] || {};
    if (old.checking) return;
    const draw = () => { if (quiet || active !== 'integrity') softRender(); else render(); };
    state.pifUpd[variant] = Object.assign({}, old, { checking: true }); draw();
    const dl = (r) => 'https://github.com/' + r + '/releases/download/';
    const whyOf = (e) => (/http (403|429)/.test((e && e.message) || '') ? 'rate' : 'net');
    const failed = (was, e, url) => (was && was.tag ? Object.assign({}, was, { why: whyOf(e) }) : { err: true, why: whyOf(e), url });
    const out = {};
    try {
      const rel = V.pifPickRelease(await ghJson('https://api.github.com/repos/' + repo + '/releases?per_page=20'), variant);
      const a = rel && (rel.assets || []).find((x) => /\.zip$/i.test(x.name || '') && String(x.browser_download_url || '').startsWith(dl(repo)));
      out.release = rel ? { tag: String(rel.tag_name || ''), url: rel.html_url || ('https://github.com/' + repo + '/releases'), zip: a ? a.browser_download_url : '', size: (a && a.size) || 0, sha: shaOk(a), body: String(rel.body || '') } : { none: true };
    } catch (e) { out.release = failed(old.release, e, 'https://github.com/' + repo + '/releases'); }
    const cr = PIF_CANARY[variant];
    if (!cr) out.canary = { unsupported: true };
    else {
      const page = 'https://github.com/' + cr + '/releases/tag/Canary';
      try {
        const rel = await ghJson('https://api.github.com/repos/' + cr + '/releases/tags/Canary');
        const ci = V.pifCanaryInfo(rel);
        const zip = ci && String(ci.asset.browser_download_url || '').startsWith(dl(cr) + 'Canary/') ? ci.asset.browser_download_url : '';
        out.canary = ci ? { tag: ci.tag, code: ci.code, url: rel.html_url || page, zip, size: ci.asset.size || 0, sha: shaOk(ci.asset), body: String(rel.body || '') } : { none: true };
      } catch (e) {
        // 404: no Canary posted (or it is being reposted right now); anything else: could not ask GitHub
        out.canary = /http 404/.test((e && e.message) || '') ? { none: true } : failed(old.canary, e, page);
      }
    }
    out.at = Date.now();
    state.pifUpd[variant] = out;
    draw();
  }
  // One press for every installed provider, and for one that is not installed when it was looked up before (or when
  // none is installed at all: then the press is for the two that can be).
  async function checkPifAll(quiet) {
    const vs = [], mods = (state.pif || {}).mods || [];
    mods.forEach((m) => { if (PIF_REPO[m.variant] && !vs.includes(m.variant)) vs.push(m.variant); });
    PIF_ADD.forEach((x) => { if ((state.pifUpd[x] || !mods.length) && !vs.includes(x)) vs.push(x); });
    await Promise.all(vs.map((x) => checkPifUpdate(x, quiet)));
    pifUi.checkedAt = Date.now();
    if (quiet || active !== 'integrity') softRender(); else render();
  }
  // The Canary notice as text: bold "UNMODIFIED ...", then where to send reports (the maintainers in bold)
  function canaryText(devs) {
    const who = devs.map((d) => t('pif.ch.dev', { module: d[0], handle: d[1] }));
    const names = [];
    who.forEach((w, i) => { if (i) names.push(t('pif.ch.or')); names.push(h('b', {}, w)); });
    const MARK = '\u0000';
    const parts = t('pif.ch.warn', { dev: MARK }).split(MARK);
    const rest = parts.length === 2 ? [parts[0], ...names, parts[1]] : [t('pif.ch.warn', { dev: who.join(t('pif.ch.or')) })];
    return h('div', {}, h('b', {}, t('pif.ch.unmod')), ' ', ...rest);
  }
  // Before the first Canary install: a popup with the notice, once. Continue saves that it was read (ackFile) and goes
  // on; Cancel does nothing. Afterwards Canary installs go straight on.
  function canaryGate(devs, ackFile, ackName, acked, setAcked, proceed) {
    if (acked) { proceed(); return; }
    logWin.title.textContent = t('pif.ch.popTitle');
    logWin.note.textContent = '';
    logWin.body.textContent = '';
    logWin.body.appendChild(h('div', { class: 'note warn pif-warn' }, canaryText(devs)));
    logWin.actions.textContent = '';
    logWin.actions.appendChild(h('button', { class: 'btn', onclick: () => logWinOpen(false) }, t('btn.cancel')));
    logWin.actions.appendChild(h('button', { class: 'btn primary', onclick: async () => {
      const w = await shSaved('mkdir -p ' + q(HOME) + ' && chmod 700 ' + q(HOME) + ' && touch ' + q(ackFile), ackName, '[ -f ' + q(ackFile) + ' ]');
      if (!w.ok) { toastErr('CFG-01', t('toast.writeFailed', { err: w.err })); return; }
      setAcked(); logWinOpen(false); proceed();
    } }, t('pif.ch.proceed')));
    logWinOpen(true);
  }
  const pifDevs = (mods) => {
    let devs = [];
    (mods || []).forEach((m) => { const d = PIF_DEV[m.variant]; if (d && devs.indexOf(d) < 0) devs.push(d); });
    return devs.length ? devs : [PIF_DEV.inject, PIF_DEV.fork];
  };
  const pifGo = (sl, ch, mods) => (ch === 'canary'
    ? canaryGate(pifDevs(mods), PIF_ACK, 'pif_canary_ack', state.pifAck, () => { state.pifAck = true; }, () => installSelfUpdate(sl, 'pif'))
    : installSelfUpdate(sl, 'pif'));
  const pifAct = (m, ch, lt) => window.OMKVer.pifAction({ version: m.version, code: m.code }, ch, lt);
  // A build always lands on its own module id. When another installed provider has that id (Play Integrity Fork up to
  // v19 uses PIF Inject's), installing the build puts it in that provider's place: the one it would replace, or null.
  const pifTakes = (mods, variant, ch, tag, self) => {
    const id = window.OMKVer.pifZipId(variant, ch, tag);
    return mods.find((x) => x !== self && x.id === id && x.variant !== variant) || null;
  };

  // ---------- Play Integrity tab ----------
  // Top: what runs now, and what a reboot would change. Then one list of the providers: each row has its state, the
  // switch to it, its update and the shortcuts into its own tools, so nothing about one provider is in two places.
  function piHero() {
    const v = pifView(), p = v.p;
    let kind = 'ok', glyph = 'active', title, subs = [];
    if (!p) { kind = 'bad'; glyph = 'error'; title = t('pi.h.failed'); subs = [t('pi.h.failedSub')]; }
    else if (!v.mods.length) { kind = 'warn'; glyph = 'missing'; title = t('pi.h.none'); subs = [t('pi.h.noneSub')]; }
    else if (v.clash.length) { kind = 'bad'; glyph = 'error'; title = t('pi.h.conflict'); subs = [t('pi.h.conflictSub')]; }
    else {
      if (v.run.length) title = t('pi.h.run', { name: pifShort(v.run[0]) });
      if (v.reboot) {
        kind = 'info'; glyph = 'restart'; if (!title) title = t('pi.h.reboot');
        if (v.pending) subs.push(t('pi.h.later', { name: pifShort(v.pending) }));
        v.restart.forEach((m) => subs.push(pifShort(m) + ': ' + t('pif.r.' + m.reason)));
      } else if (v.run.length) subs.push(v.run[0].version);
      else { kind = 'dim'; glyph = 'inactive'; title = t('pi.h.off'); subs = [t('pi.h.offSub')]; }
      const ni = pifInjNote(v.run.find((m) => m.variant === 'inject'));
      if (ni) { subs.push(ni); if (kind === 'ok') kind = 'warn'; }
    }
    const g = h('span', { class: 'hero-glyph', 'aria-hidden': 'true' });
    g.innerHTML = GLYPH[glyph] || GLYPH.error;
    // Zygisk: one quiet line while it is fine, a warning when the providers have nothing to load them
    let zy = null;
    if (p && v.mods.length) {
      zy = p.zygisk && p.zygisk.on ? h('div', { class: 'hero-kb-stat ok' }, t('pi.h.zyOk', { name: p.zygisk.name }))
        : h('div', { class: 'hero-kb-stat warn' }, p.zygisk ? t('pi.h.zyOff', { name: p.zygisk.name }) : t('pi.h.zyNone'));
    }
    return h('div', { class: 'keep-active', id: 'pif-card' },
      h('div', { class: 'pi-top' }, h('div', { class: 'page-title' }, t('tab.integrity')),
        h('button', { class: 'btn small', onclick: () => pifRefresh() }, '↻ ' + t('omk.refresh'))),
      h('div', { class: 'status-hero ' + kind },
        h('div', { class: 'hero-text' }, h('div', { class: 'hero-label' }, title), ...subs.map((s) => h('div', { class: 'hero-sub' }, s)), zy), g),
      // not while two are switched on: a reboot would start both, so that is settled first
      p && v.reboot && !v.clash.length ? h('div', { class: 'actions pi-hero-acts' }, confirmBtn(t('btn.rebootDevice'), 'btn primary', () => { sh('reboot'); })) : null);
  }
  // One installed provider: its name and state, then the switch to it, then its update on the chosen channel, then the
  // shortcuts into its own tools. What is rarely wanted (install again, revert, release page, outputs) is under More.
  function piTile(m, v) {
    const p = v.p, ch = pifChannel();
    const name = pifName(m), busy = !!pifUi.busy || selfUi.busy;
    const running = v.run.includes(m), removed = m.status === 'restart' && m.reason === 'removed', next = v.pending === m;
    const inConflict = v.clash.includes(m.id);
    const pill = removed ? ['warn', '🗑️ ' + t('pi.st.removed')] : next ? ['info', '🔄 ' + t('pi.st.next')]
      : [inConflict ? 'bad' : PIF_KIND[m.status] || 'warn', (inConflict ? '⚠️' : PIF_EM[m.status] || '⚠️') + ' ' + t('pif.st.' + m.status)];
    const note = (text, warn) => h('p', { class: 'note' + (warn ? ' warn' : '') }, text);
    const lock = (b) => { if (busy) b.disabled = true; return b; };
    const sw = [], upd = [], more = [];
    // ---- its state, and the switch
    const swBtn = (key) => lock(h('button', { class: 'btn primary', onclick: () => pifUse(m.id) }, pifUi.busy === m.id ? t('pi.sw.busy') : t(key)));
    if (removed) {
      sw.push(note(t('pif.r.removed'), true));
      sw.push(h('div', { class: 'actions' }, lock(h('button', { class: 'btn primary', onclick: () => pifKeep(m.id) }, t('pi.keep')))));
    } else if (inConflict) {
      if (m.status === 'restart') sw.push(note(t('pif.r.' + m.reason)));
      sw.push(h('div', { class: 'actions' }, swBtn('pi.sw.only')));
    }
    else if (next) {
      sw.push(note(t('pi.n.next', { name: v.run.length ? pifName(v.run[0]) : '' })));
      if (v.run.length) sw.push(h('div', { class: 'actions' }, lock(h('button', { class: 'btn', onclick: () => pifUse(v.run[0].id) }, t('pi.sw.cancel')))));
    } else if (m.status === 'restart') sw.push(note(t('pif.r.' + m.reason)));
    else if (!running) {
      // what the switch would do: live (a loaded one of a hot pair), at the next reboot, or after its first boot
      if (m.status === 'paused' && m.reason === 'updated') sw.push(note(t('pi.n.pausedUpd')));
      if (m.id === 'playintegrityfork' && pifEats(v)) sw.push(note(t('pi.add.magisk'), true));
      sw.push(h('div', { class: 'actions' }, swBtn(v.mods.length > 1 ? 'pi.sw.use' : 'pi.sw.on')));
      sw.push(h('small', { class: 'pi-hint' }, v.hot && !m.loaded ? t('pi.n.notLoaded') : (m.status === 'inactive' ? t('pif.d.disabled') + ' ' : '') + t(v.hot ? 'pi.sw.live' : 'pi.sw.reboot')));
    }
    // ---- its update on the chosen channel
    const u = state.pifUpd[m.variant] || {}, lt = u[ch];
    const mine = selfUi.kind === 'pif' && selfUi.variant === m.variant && !selfUi.busy;
    if (mine && selfUi.failed) upd.push(note(t('prog.failed', { why: selfUi.failed }), true));
    if (PIF_REPO[m.variant]) {
      const why = (lt && lt.why) ? t('pi.u.' + (lt.why === 'rate' ? 'rate' : 'net')) : '';
      if (u.checking) upd.push(checkingRow());
      else if (lt && lt.unsupported) upd.push(note(t('pif.ch.noCanary')));
      else if (lt && lt.none) upd.push(note(t('pif.ch.none.' + ch)));
      else if (lt && lt.err) upd.push(note(why, true));
      else if (lt && lt.tag) {
        const a = pifAct(m, ch, lt), same = a === 'current' || a === 'ahead';
        // The build would land on another provider's module id and take its place. That is said here, and the
        // install is under More: it is rarely what is wanted.
        const takes = same ? null : pifTakes(v.mods, m.variant, ch, lt.tag, m);
        const go = () => pifGo(Object.assign({ variant: m.variant, id: m.id, mode: takes ? 'replace' : '' }, lt), ch, v.mods);
        const news = () => h('button', { class: 'btn' + (same || takes ? ' small' : ''), onclick: () => openPifLog(m.variant, ch, lt) }, t('log.btn'));
        if (a === 'current') upd.push(h('div', { class: 'pi-upd ok' }, '✓ ' + t('pif.upd.current')));
        else if (a === 'ahead') upd.push(h('div', { class: 'pi-upd' }, t('pif.upd.canary')));
        else upd.push(h('div', { class: 'pi-upd' + (a === 'update' && !takes ? ' new' : '') }, a === 'update' ? '⬆ ' + t('pi.u.avail', { tag: lt.tag }) : t('pif.row.' + ch) + ': ' + lt.tag));
        if (why) upd.push(note(why + ' ' + t('pi.u.stale')));
        // a Canary version is long and already shown in the line above: its button does not repeat it
        const label = a === 'switch' ? t('pif.ch.switch.' + ch, { tag: lt.tag }) : ch === 'canary' ? t('pif.ch.updateCanary') : t('self.update', { tag: lt.tag });
        if (takes) {
          upd.push(note(t('pi.replace', { name: pifName(takes) }) + (p.keep2 && m.variant === 'fork' && ch === 'release' ? ' ' + t('pi.replaceHint') : '')));
          if (lt.zip) more.push(confirmBtn(label, 'btn small', go));
        } else if (!same) {
          upd.push(h('div', { class: 'actions' }, lt.zip ? confirmBtn(label, 'btn primary', go) : h('button', { class: 'btn primary', onclick: () => openExternal(lt.url) }, label),
            lt.body != null ? news() : null));
        } else if (a === 'current' && lt.zip) more.push(confirmBtn(t('rec.reinstall'), 'btn small', go));
        if (lt.body != null && (same || takes)) more.push(news());
        more.push(h('button', { class: 'btn small', onclick: () => openExternal(lt.url) }, t('pif.upd.open')));
      }
      // Revert: the version the last update of a provider replaced (one kept copy; shown with the provider it came from)
      const pv = state.prev && state.prev.pif;
      if (pv && pv.version && (pv.id === m.id || v.mods.length === 1)) more.push(revertBtn('pif', Object.assign({ variant: m.variant }, pv), m.id, 'btn small'));
    }
    if (mine && (selfUi.updated || selfUi.failed)) more.push(h('button', { class: 'btn small', onclick: () => updWinOpen(true) }, t('prog.showOutput')));
    if (pifUi.out[m.id]) more.push(h('button', { class: 'btn small', onclick: () => showPifOut(m) }, t('pi.act.out')));
    // ---- shortcuts into its own tools: only the ones its card in the manager has, and greyed out while it is not the
    // one at work (paused, switched off, waiting for a reboot): they act on a provider that does nothing right now.
    const acting = pifUi.act === m.id, open = !!pifUi.more[m.id];
    const idle = running ? null : t('pi.offTools');
    const quick = [];
    if (m.web) quick.push(h('button', { class: 'btn small', disabled: idle ? 'disabled' : null, title: idle, onclick: () => openPifWebui(m.id, name) }, t('pif.sc.webui')));
    if (m.act) quick.push(h('button', { class: 'btn small', disabled: idle || pifUi.act ? 'disabled' : null, title: idle, onclick: () => runPifAction(m) }, acting ? t('pi.act.busy') : t('pif.sc.action')));
    if (more.length) quick.push(h('button', { class: 'btn small', 'aria-expanded': open ? 'true' : 'false', onclick: () => { pifUi.more[m.id] = !open; render(); } }, t('pi.more') + (open ? ' ▴' : ' ▾')));
    return h('div', { class: 'pi-tile' + (running && !inConflict ? ' on' : '') },
      h('div', { class: 'pi-head' },
        h('div', { class: 'pi-id' }, h('div', { class: 'pi-name' }, name), h('small', { class: 'pi-ver' }, m.version || '?')),
        h('span', { class: 'pill ' + pill[0] }, pill[1])),
      ...sw, ...upd,
      quick.length ? h('div', { class: 'actions pi-quick' }, ...quick) : null,
      acting ? h('div', { class: 'inline-load' }, h('span', { class: 'mini-spin', 'aria-hidden': 'true' }), t('pif.sc.running')) : null,
      more.length && open ? h('div', { class: 'actions pi-quick' }, ...more) : null);
  }
  // One of the two providers that is not installed: what installing it would do here, then the install itself (same
  // downloader, checks and window as an update). Nothing is asked of GitHub before the button is pressed.
  function piAdd(x, v) {
    const p = v.p, ch = pifChannel(), u = state.pifUpd[x], lt = u && u[ch];
    const name = t('pif.v.' + x), cur = v.run[0] || v.mods[0];
    const notes = [], main = [];
    const takes = lt && lt.tag ? pifTakes(v.mods, x, ch, lt.tag, null) : null;
    // beside the one that runs: paused (a hot pair) or switched off; where the two cannot be kept, it takes over
    const pair = cur && (cur.variant === 'inject' || cur.variant === 'fork') && v.mods.length === 1;
    const mode = takes ? 'replace' : !cur ? '' : p.keep2 ? 'off' : 'switch';
    if (takes) notes.push(h('p', { class: 'note warn' }, t('pi.replace', { name: pifName(takes) }) + (p.keep2 && x === 'fork' && ch === 'release' ? ' ' + t('pi.replaceHint') : '')));
    else if (!cur) notes.push(h('p', { class: 'note' }, t('pi.add.first')));
    else if (mode === 'off') notes.push(h('p', { class: 'note' }, t(pair ? 'pi.add.hot' : 'pi.add.plain', { name: pifName(cur) })));
    else notes.push(h('p', { class: 'note' }, t('pi.add.switch', { name: pifName(cur) }) + (p.mgr === 'magisk' && pair ? ' ' + t('pi.add.magisk') : '')));
    const mine = selfUi.kind === 'pif' && selfUi.variant === x && !selfUi.busy;
    if (mine && selfUi.failed) notes.push(h('p', { class: 'note warn' }, t('prog.failed', { why: selfUi.failed })));
    if (!u) main.push(h('button', { class: 'btn', onclick: () => checkPifUpdate(x) }, t('pi.add.check')));
    else if (u.checking) notes.push(checkingRow());
    else if (lt && lt.unsupported) notes.push(h('p', { class: 'note' }, t('pif.ch.noCanary')));
    else if (lt && lt.none) notes.push(h('p', { class: 'note' }, t('pif.ch.none.' + ch)));
    else if (lt && lt.err) {
      notes.push(h('p', { class: 'note warn' }, t('pi.u.' + (lt.why === 'rate' ? 'rate' : 'net'))));
      main.push(h('button', { class: 'btn', onclick: () => checkPifUpdate(x) }, t('pi.add.check')));
    } else if (lt && lt.tag) {
      notes.push(h('div', { class: 'pi-upd' }, t('pif.row.' + ch) + ': ' + lt.tag));
      const sl = Object.assign({ variant: x, id: takes ? takes.id : '', mode }, lt);
      main.push(lt.zip ? confirmBtn(t('pif.new.install'), 'btn primary', () => pifGo(sl, ch, [{ variant: x }])) : h('button', { class: 'btn primary', onclick: () => openExternal(lt.url) }, t('pif.upd.open')));
      if (lt.body != null) main.push(h('button', { class: 'btn', onclick: () => openPifLog(x, ch, lt) }, t('log.btn')));
    }
    if (mine && selfUi.failed) main.push(h('button', { class: 'btn', onclick: () => updWinOpen(true) }, t('prog.showOutput')));
    return h('div', { class: 'pi-tile add' },
      h('div', { class: 'pi-head' }, h('div', { class: 'pi-id' }, h('div', { class: 'pi-name' }, name)), h('span', { class: 'pill info' }, t('pif.st.missing'))),
      ...notes,
      main.length ? h('div', { class: 'actions' }, ...main) : null);
  }
  function piProviders() {
    const v = pifView(), p = v.p;
    if (!p) return null;
    const ch = pifChannel();
    const known = v.mods.filter((m) => PIF_REPO[m.variant]);
    // a dot on the channel that is not chosen: an installed build of that channel has a newer one there
    const avail = (c) => c !== ch && known.some((m) => {
      const lt = (state.pifUpd[m.variant] || {})[c];
      return !!(lt && lt.tag) && pifAct(m, c, lt) === 'update';
    });
    const seg = h('div', { class: 'seg pi-ch', role: 'radiogroup', 'aria-label': t('upd.channel') },
      ...['release', 'canary'].map((c) => h('button', { type: 'button', role: 'radio', 'aria-checked': c === ch ? 'true' : 'false', class: 'seg-btn' + (c === ch ? ' on' : ''),
        onclick: () => { if (c !== ch) { lsSet(PIF_CH_KEY, c); bg(savePrefs()); render(); } } }, t('pif.ch.' + c) + (avail(c) ? ' •' : ''))));
    const checking = Object.keys(state.pifUpd).some((k) => (state.pifUpd[k] || {}).checking);
    const check = h('button', { class: 'btn small', onclick: () => checkPifAll() }, checking ? t('app.checking') : '↻ ' + t('pi.check'));
    if (checking || !(known.length || !v.mods.length || PIF_ADD.some((x) => state.pifUpd[x]))) check.disabled = true;
    const at = pifUi.checkedAt && !checking ? h('small', { class: 'pi-at' }, t('pi.checkedAt', { t: new Date(pifUi.checkedAt).toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' }) })) : null;
    const missing = PIF_ADD.filter((x) => !v.mods.some((m) => m.variant === x));
    return h('div', { class: 'card keep-active', id: 'pif-list' },
      h('div', { class: 'pi-bar' }, h('div', { class: 'card-title' }, t('pi.list')), check),
      h('div', { class: 'pi-bar pi-bar-ch' }, h('small', {}, t('upd.channel')), at),
      seg,
      ...v.mods.map((m) => piTile(m, v)),
      ...missing.map((x) => piAdd(x, v)),
      v.mods.length ? h('p', { class: 'note pi-own' }, t('pi.own')) : null);
  }
  // The two switches of the provider updater, folded away at the bottom: they are set once.
  let piOptOpen = false;
  function piOptions() {
    const fold = h('details', { class: 'grp' }, h('summary', {}, t('pi.opt')), updOpts('pifauto', 'pifmain'));
    fold.open = piOptOpen;
    fold.addEventListener('toggle', () => { piOptOpen = fold.open; });
    return h('div', { class: 'card pi-opt' }, fold);
  }

  // Shortcuts into the provider's own tooling: its action (its fingerprint fetch), and a best-effort "open its WebUI"
  // (asks the root manager to open that module's WebUI; the intent differs per manager).
  // The action is the provider's own script, run as its Action button in the manager would, and only offered when the
  // manager shows that button. It downloads, which can take a minute, so it runs in the background: the page stays
  // usable and its output is shown at the end.
  async function runPifAction(m) {
    if (pifUi.act) return;
    pifUi.act = m.id; render();
    await nextFrame();
    toast(t('pif.sc.running'));
    const d = '/data/adb/modules/' + m.id;
    let r;
    try {
      r = await shBg('d=' + q(d) + '; ' +
        'if [ -f "$d/action.sh" ]; then cd "$d" && MODDIR="$d" MODPATH="$d" MODID=' + q(m.id) + ' sh "$d/action.sh" 2>&1; else echo "@@NOACT"; false; fi');
    } finally { pifUi.act = ''; }
    const none = /@@NOACT/.test(r.out || '');
    pifUi.out[m.id] = { ok: r.ok, text: none ? '' : String(r.out || '').trimEnd() + (r.err && r.err.trim() ? '\n' + r.err.trim() : ''), at: Date.now() };
    render();
    if (none) { delete pifUi.out[m.id]; toast(t('pif.sc.noAction'), true); return; }
    if (r.ok) toast(t('pif.sc.actionDone')); else toastErr('PIF-01', t('pi.act.fail'));
    if (active === 'integrity' && updWin.wrap.style.display === 'none' && logWin.wrap.style.display === 'none') showPifOut(m);
  }
  function showPifOut(m) {
    const o = pifUi.out[m.id]; if (!o) return;
    openLog({ title: t('pi.act.title', { name: pifName(m) }), note: t(o.ok ? 'pif.sc.actionDone' : 'pi.act.fail'), pre: o.text });
  }
  async function openPifWebui(id, name) {
    // Open the provider's WebUI in the app that is showing this one. crosswebui.sh follows the current app and passes the
    // id the way each expects, so it works with KernelSU and its forks, APatch, MMRL, WebUI X and KsuWebUI alike - not
    // just the few managers a fixed am-start list would cover.
    const r = await sh('sh /data/adb/modules/omk_control/crosswebui.sh open ' + q(id) + ' ' + q(name || id));
    toast(/OPENED/.test(r.out || '') ? t('pif.sc.webuiOpen') : t('pif.sc.webuiHint'));
  }

  // Keystore injector conflicts. Two injectors on at once fight, so: install the original OMK (latest GitHub release) and
  // switch the other one off, or just switch the other one off when OMK is already here. Nothing is ever removed.
  const teeUi = { busy: false };
  async function teeRun(args, doneKey) {
    if (teeUi.busy) return;
    teeUi.busy = true; render();
    try {
      toast(t('tee.working'));
      const r = await sh('sh ' + q(TEE_SH) + ' ' + args);
      const res = (r.out.match(/^TEE_RESULT=(.*)$/m) || [])[1];
      if (res !== 'ok') { toastErr(INS_CODE[res] || 'INS-08', t('tee.failed', { why: withDetail(res || r.err || '?', r.out, 'TEE') })); return; }
      toast(t(doneKey));
      await sh('sh /data/adb/modules/omk_control/status.sh');
    } finally { teeUi.busy = false; await loadAll(); render(); }
  }
  function teeCard() {
    const o = state.omk, others = (state.tee || []).filter((x) => x.on);
    const noOmk = o.status === 'missing';
    if (!noOmk && !others.length) return null;                                   // nothing to decide
    if (!noOmk && o.reason === 'disabled') return null;                            // the user runs the other one on purpose
    const rows = [];
    (state.tee || []).forEach((x) => rows.push(h('div', { class: 'rec-row' },
      h('div', { class: 'rec-text' }, h('div', { class: 'app-pkg' }, x.name), h('small', {}, x.version)),
      h('span', { class: 'pill ' + (x.on ? 'warn' : 'info') }, t(x.on ? 'tee.on' : 'tee.off')))));
    const actions = [];
    if (noOmk) {
      const first = others[0];
      actions.push(confirmBtn(teeUi.busy ? t('tee.working') : first ? t('tee.replace', { name: first.name }) : t('tee.install'), 'btn primary',
        () => teeRun('replace', 'tee.done.replace')));
    } else {
      others.forEach((x) => actions.push(confirmBtn(teeUi.busy ? t('tee.working') : t('tee.disable', { name: x.name }), 'btn primary',
        () => teeRun('disable ' + q(x.id), 'tee.done.disable'))));
    }
    if (teeUi.busy) actions.forEach((b) => { b.disabled = true; });
    return h('div', { class: 'card keep-active' },
      h('div', { class: 'card-title' }, t('tee.title')),
      h('p', { class: 'note' }, t(noOmk ? (others.length ? 'tee.desc.replace' : 'tee.desc.install') : 'tee.desc.conflict')),
      ...rows,
      h('div', { class: 'actions' }, ...actions),
      state.teeTA ? h('p', { class: 'note' }, t('tee.ta')) : null,
      h('p', { class: 'note' }, t('tee.note')));
  }

  // ---- Startup check: Oh My Keymint must be the only keystore engine. Another engine (Tricky Store, TEESimulator, an OMK
  // copy under another id) or a keybox module counts as a conflict. A fork of OMK in OMK's own place (the ITxiao6666
  // variant, ...) is OMK and never a conflict.
  // While there is one, the WebUI still opens, but everything that edits OMK is locked (like before OMK's first start);
  // the Main tab shows a red card with what to switch off. Not while OMK is missing: the injector card offers to install
  // it then (switching the other one off alone would leave none).
  function conflicts() {
    if (state.loading.tee || !state.omk || state.omk.status === 'missing') return [];
    const out = [];
    (state.tee || []).filter((x) => x.on).forEach((x) => out.push(Object.assign({ kind: 'engine' }, x)));
    (state.kbMods || []).filter((x) => x.on).forEach((x) => out.push(Object.assign({ kind: 'keybox' }, x)));
    return out;
  }
  const conflictLocked = () => conflicts().length > 0;
  function conflictCard() {
    const list = conflicts();
    if (!list.length) return null;
    // The fix lives in the Health check (switch off, with Undo and one Reboot for all).
    const rows = list.map((x) => h('div', { class: 'rec-row' },
      h('div', { class: 'rec-text' }, h('div', { class: 'app-pkg' }, x.name), h('small', {}, t('conflict.kind.' + x.kind) + (x.version ? ' \u00B7 ' + x.version : '')))));
    const toHealth = h('div', { class: 'actions' }, h('button', { class: 'btn primary', onclick: () => goTab('health') }, t('conflict.toHealth')));
    return h('div', { class: 'card keep-active conflict-card', role: 'alert' },
      h('div', { class: 'card-title' }, t('conflict.cardTitle')),
      h('p', { class: 'note' }, t('conflict.desc')),
      ...rows,
      toHealth,
      state.teeTA && list.some((x) => x.kind === 'engine') ? h('p', { class: 'note' }, t('tee.ta')) : null,
      h('p', { class: 'note warn' }, t('conflict.lockNote')));
  }

  // ---- Experimental build warning: canary and pre-release builds (a version with a "-": vX.Y.Z-canary-<sha>,
  // vX.Y.Z-pre.N). A red popup over the whole page, like the update window, says the build is still experimental. It
  // closes after "I understand" and a small × or ÷ question; that choice is saved (EXP_ACK), so it is not shown again.
  const isTestBuild = () => /-/.test(String(state.selfVersion || ''));
  let expShown = false;   // closed in this session (even if saving that failed)
  const expWin = (() => {
    const box = h('div', { class: 'upd-win exp-win', role: 'alertdialog', 'aria-modal': 'true' });
    const wrap = h('div', { class: 'upd-overlay', style: 'display:none' }, box);
    document.body.appendChild(wrap);
    return { wrap, box };
  })();
  function expWinOpen(on) {
    expWin.wrap.style.display = on ? '' : 'none';
    document.querySelectorAll('body > .top, body > .container').forEach((el) => {
      el.classList.toggle('upd-dim', on);
      if (on) el.setAttribute('inert', ''); else el.removeAttribute('inert');
    });
  }
  function maybeExpPopup() {
    if (!isTestBuild() || state.expAck || expShown) return;
    if (expWin.wrap.style.display !== 'none' || updWin.wrap.style.display !== 'none') return;
    // Easy sums (school grade 1-2): a × b with one-digit factors (now and then 10), so the answer is 100 at most;
    // or a ÷ b where every number is 10 at most and the answer is whole (8 ÷ 2, 9 ÷ 3, 10 ÷ 5, ...).
    const pick = () => (Math.random() < 0.1 ? 10 : 2 + Math.floor(Math.random() * 8));
    const DIVS = [[4, 2], [6, 2], [8, 2], [10, 2], [6, 3], [9, 3], [8, 4], [10, 5]];
    const div = Math.random() < 0.5;
    const [a, b] = div ? DIVS[Math.floor(Math.random() * DIVS.length)] : [pick(), pick()];
    const op = div ? '\u00F7' : '\u00D7', want = div ? a / b : a * b;
    const cb = h('input', { type: 'checkbox', id: 'expAck' });
    const ans = h('input', { type: 'text', inputmode: 'numeric', autocomplete: 'off', class: 'exp-math-in', 'aria-label': t('exp.math', { a, op, b }) });
    const go = h('button', { class: 'btn primary exp-go', disabled: 'disabled' }, t('exp.continue'));
    const sync = () => { go.disabled = !(cb.checked && parseInt(ans.value.trim(), 10) === want); };
    cb.addEventListener('change', sync); ans.addEventListener('input', sync);
    go.addEventListener('click', async () => {
      if (go.disabled) return;
      go.disabled = true;
      expShown = true;
      const w = await shSaved('mkdir -p ' + q(HOME) + ' && chmod 700 ' + q(HOME) + ' && echo ' + q(state.selfVersion) + ' > ' + q(EXP_ACK),
        'experimental_ack', '[ -f ' + q(EXP_ACK) + ' ]');
      if (w.ok) state.expAck = true; else toastErr('CFG-01', t('toast.writeFailed', { err: w.err }));
      expWinOpen(false);
      render();
    });
    const chan = /-canary-/.test(state.selfVersion) ? 'Canary' : 'Pre-release';
    expWin.box.textContent = '';
    expWin.box.append(
      h('div', { class: 'card-title exp-title' }, '⚠️ ' + t('exp.title', { chan })),
      h('p', { class: 'note' }, t('exp.desc', { version: state.selfVersion })),
      h('ul', { class: 'exp-list' }, h('li', {}, t('exp.li1')), h('li', {}, t('exp.li2')), h('li', {}, t('exp.li3'))),
      h('label', { class: 'sb-warn-ack' }, cb, h('span', {}, t('exp.ack'))),
      h('label', { class: 'exp-math' }, h('span', {}, t('exp.math', { a, op, b })), ans),
      h('div', { class: 'actions' }, go),
      h('p', { class: 'dim small-label' }, t('exp.once')));
    expWinOpen(true);
  }

  // Which WebUI opens from the OhMyKeymint card. Ours can be linked there (link.sh), which also puts Tricky Addon's link
  // (or whatever was there) back when it is switched off or this module is uninstalled.
  let ownGiveback = false;
  function linkCard() {
    const l = state.link;
    if (!l || !l.omk) return null;
    // OMK's own WebUI was put aside by an older version: give it back now (once per session), then redraw
    if (l.ownHidden && !ownGiveback) {
      ownGiveback = true;
      bg(sh('sh ' + q(LINK_SH) + ' sync').then(() => loadAll()).then(() => { render(); toast(t('link.ownBack')); }));
    }
    // This OMK ships its own WebUI (some forks do): its card keeps it, this WebUI stays on its own card. No switch.
    if (l.own || l.ownHidden) {
      return h('div', { class: 'card keep-active' },
        h('div', { class: 'card-title' }, t('link.title')),
        h('p', { class: 'note' }, t('link.ownNote')));
    }
    const ours = l.kind === 'ours';
    const run = async (cmd, okMsg) => {
      const r = await sh('sh ' + q(LINK_SH) + ' ' + cmd);
      const res = (r.out.match(/^LINK_RESULT=(.*)$/m) || [])[1];
      // link.sh says how it went (LINK_RESULT): that counts, not the shell's exit code (which can be misreported)
      if (res !== 'ok') { toastErr(LNK_CODE[res] || 'LNK-04', t('link.failed', { why: res || errOf(r) })); await loadAll(); render(); return; }
      toast(okMsg);
      await loadAll(); render();
    };
    // One switch, instant, and it follows the last state: on = this WebUI is the default WebUI of the OMK card.
    const sw = h('input', { type: 'checkbox' });
    sw.checked = ours;
    sw.addEventListener('change', () => (sw.checked ? run('on', t('link.done')) : run('off', t('link.undone'))));
    const rows = [
      h('div', { class: 'setting-row' },
        h('div', { class: 'text' }, h('div', { class: 'setting-title' }, t('link.switch')),
          h('small', {}, ours ? t('link.cur') : t('link.now', { what: t('link.k.' + l.kind) }))),
        h('label', { class: 'switch' }, sw, h('span', { class: 'slider' })))];
    if (ours) rows.push(h('p', { class: 'note' }, t('link.oursNote')));
    // Only while Tricky Addon is really there. Uninstalled by hand (or marked for removal) -> this part is not shown at all.
    const ta = l.ta;
    if (ta.state === 'installed' || ta.state === 'disabled') {
      rows.push(h('div', { class: 'rec-row' }, h('div', { class: 'rec-text' }, h('div', { class: 'app-pkg' }, 'Tricky Addon'), h('small', {}, ta.version)),
        h('span', { class: 'pill info' }, t('link.ta.' + ta.state))));
      rows.push(h('p', { class: 'note' }, t(ours ? 'link.ta.note' : 'link.ta.note2')));
      // Tricky Addon is back (or was never replaced): take the OMK card over without removing it. Switching off gives its link back.
      if (!ours) rows.push(h('div', { class: 'actions' },
        h('button', { class: 'btn primary', onclick: () => run('on', t('link.done')) }, t('link.ta.replace'))));
    }
    return h('div', { class: 'card keep-active' },
      h('div', { class: 'card-title' }, t('link.title')),
      h('p', { class: 'note' }, t('link.desc')),
      ...rows);
  }


  // ---- Debug log (Settings): a switch, a snapshot of diagnostics, copy, and a pre-filled GitHub bug report.
  // Nothing is sent anywhere by this page; the report button only opens the GitHub form in the browser.
  function buildIssueUrl(raw) {
    const fields = {};
    const logLines = [];
    let inLog = false;
    String(raw || '').split('\n').forEach((line) => {
      if (inLog) { logLines.push(line); return; }
      if (line === 'LOG_BEGIN') { inLog = true; return; }
      const eq = line.indexOf('=');
      if (eq > 0) fields[line.slice(0, eq)] = line.slice(eq + 1).trim();
    });
    let log = logLines.join('\n').trim();
    if (log.length > 2400) log = log.slice(0, 1100) + '\n...\n[truncated for the link, use Copy for the full log]\n...\n' + log.slice(-1100);
    const params = [['template', 'bug_report.yml'], ['version', fields.VERSION], ['device', fields.DEVICE], ['root', fields.ROOT],
      ['omk', fields.OMK], ['engines', fields.TEE], ['pif', fields.PIF], ['log', log]];
    const qs = params.filter((p) => p[1]).map((p) => encodeURIComponent(p[0]) + '=' + encodeURIComponent(p[1]).replace(/'/g, '%27'));
    return REPO_URL + '/issues/new?' + qs.join('&');
  }
  function copyText(txt) {
    try { if (navigator.clipboard && navigator.clipboard.writeText) return navigator.clipboard.writeText(txt).then(() => true, () => false); } catch (e) { /* fall through */ }
    return new Promise((resolve) => {
      const ta = document.createElement('textarea');
      ta.value = txt; ta.style.position = 'fixed'; ta.style.opacity = '0'; document.body.appendChild(ta); ta.select();
      let ok = false; try { ok = document.execCommand('copy'); } catch (e) { ok = false; }
      document.body.removeChild(ta); resolve(ok);
    });
  }
  // ---- Developer option (hidden), as in bindhosts: tap the OhMyKeymint status card on Main 5 times within 2 seconds.
  // Not saved: it lasts until the WebUI is closed. It shows the log viewer, Copy, Clear and "Save log to Download"
  // (greyed out until the debug log is on) in the Debug log card. Everyone else reports through Report Issue.
  let devUnlocked = false, devTaps = 0, devTimer = null;
  function devTap() {
    devTaps += 1;
    clearTimeout(devTimer);
    devTimer = setTimeout(() => { devTaps = 0; }, 2000);
    if (devTaps < 5) return;
    devTaps = 0;
    if (devUnlocked) { toast(t('dev.already')); return; }
    devUnlocked = true;
    toast(t('dev.on'));
  }
  // Each check run on its own, timed from here (includes starting the root shell, as the WebUI sees it).
  async function measure(cmd) { const t0 = performance.now(); const r = await sh(cmd); return [Math.round(performance.now() - t0), r.ok]; }
  async function saveDevLog() {
    toast(t('dev.measuring'));
    const L = [];
    L.push('--- WebUI ---');
    L.push('addon version: ' + state.selfVersion + ' (code ' + (state.selfCode || '?') + ')');
    L.push('user agent: ' + navigator.userAgent);
    L.push('screen: ' + window.innerWidth + 'x' + window.innerHeight + ' @' + (window.devicePixelRatio || 1) + 'x, language ' + (navigator.language || '?') + ', ui ' + I.getLang());
    L.push('bridge: exec=' + (typeof ksu !== 'undefined' && !!ksu.exec) + ' getPackagesInfo=' + (typeof ksu !== 'undefined' && typeof ksu.getPackagesInfo === 'function') + ' exit=' + (typeof ksu !== 'undefined' && typeof ksu.exit === 'function'));
    L.push('OMK: ' + JSON.stringify(state.omk));
    L.push('link: ' + JSON.stringify(state.link));
    L.push('');
    L.push('--- timings of this session (ms since the WebUI was opened, or duration) ---');
    perf.forEach(([n, ms]) => L.push('  ' + n + ': ' + ms));
    L.push('');
    L.push('--- measured now, each in its own root shell (ms) ---');
    const runs = [];
    for (let i = 0; i < 3; i++) runs.push((await measure('true'))[0]);
    L.push('  empty root shell (3 runs): ' + runs.join(', '));
    const one = [['omk_check.sh', 'sh ' + q(CHECK)], ['link.sh status', 'sh ' + q(LINK_SH)], ['tee_setup.sh scan', 'sh ' + q(TEE_SH) + ' scan'],
      ['pif_check.sh', 'sh ' + q(PIF_CHECK)], ['status.sh', 'sh /data/adb/modules/omk_control/status.sh'], ['getprop (filtered)', PROPS_CMD],
      ['cat config.toml', 'cat ' + q(CFG) + ' >/dev/null'], ['cat injector.toml', 'cat ' + q(INJ) + ' >/dev/null']];
    for (const [n, c] of one) { const [ms, ok] = await measure(c); L.push('  ' + n + ': ' + ms + (ok ? '' : ' (failed)')); }
    const t0 = performance.now(); await loadCore(); L.push('  first data again (1 root shell): ' + Math.round(performance.now() - t0));
    L.push('');
    L.push('--- WebUI script errors (last 30) ---');
    L.push(jsErrors.length ? jsErrors.join('\n') : '  none');
    const r = await sh('sh ' + q(DBG_SH) + ' export ' + q(b64(L.join('\n'))));
    const f = ((r.out || '').match(/^EXPORT_FILE=(.*)$/m) || [])[1];
    if (f) toast(t('dev.saved', { file: f.replace(/^\/(sdcard|storage\/emulated\/0)\//, '') }), false, 9000);
    else toastErr('DEV-01', t('dev.failed', { why: (r.err || r.out || '?').trim().slice(0, 80) }));
    return f;
  }

  function debugCard() {
    const DEV_FLAG = HOME + '/dev_options';   // set by "Keep developer options"; keeps the dev tools after a reload
    const box = h('div', { class: 'log-box' }, t('debug.empty'));
    const sw = h('input', { type: 'checkbox' });
    const report = h('button', { class: 'btn primary', disabled: 'disabled' }, t('btn.report'));
    const hint = h('p', { class: 'note' }, t('debug.reportHint'));
    const confirm = h('div', { class: 'note warn', style: 'display:none' }, h('div', {}, t('debug.reportWarn')));
    // Developer options: Save log to Download stays greyed out (still tappable, to say why) until the debug log is on.
    let devBusy = false;
    const devHint = h('p', { class: 'note' }, t('dev.needLog'));
    const devSave = h('button', { class: 'btn primary locked', 'aria-disabled': 'true', onclick: async () => {
      if (!sw.checked) { toast(t('dev.needLog'), true); return; }
      if (devBusy) return;
      devBusy = true; devSave.classList.add('locked');
      try { await withBusyEl(devBox, async () => { await saveDevLog(); await load(); }); }
      finally { devBusy = false; devSave.classList.toggle('locked', !sw.checked); }
    } }, t('dev.save'));
    // "Keep developer options": persists the unlock in a root-only flag so Save log to Download stays after a reload.
    const devKeep = h('input', { type: 'checkbox' });
    devKeep.addEventListener('change', async () => {
      await sh(devKeep.checked ? ('mkdir -p ' + q(HOME) + ' && chmod 700 ' + q(HOME) + '; : > ' + q(DEV_FLAG) + ' && chmod 0600 ' + q(DEV_FLAG)) : ('rm -f ' + q(DEV_FLAG)));
      devUnlocked = true;   // stays unlocked this session either way
    });
    let devBox = null;
    const load = async () => {
      const [st, tl, df] = await Promise.all([sh('sh ' + q(DBG_SH) + ' status'), sh('tail -n 100 ' + q(HOME + '/debug.log') + ' 2>/dev/null'), sh('[ -f ' + q(DEV_FLAG) + ' ] && echo 1 || echo 0')]);
      const on = /^DBG_ON=1$/m.test(st.out);
      const keep = /^1$/m.test((df.out || '').trim());
      if (keep) devUnlocked = true;   // the toggle was left on in an earlier session
      devKeep.checked = keep;
      if (devBox) devBox.style.display = devUnlocked ? '' : 'none';
      sw.checked = on; report.disabled = !on; hint.style.display = on ? 'none' : '';
      devSave.classList.toggle('locked', !on || devBusy); devSave.setAttribute('aria-disabled', on ? 'false' : 'true'); devHint.style.display = on ? 'none' : '';
      box.textContent = (tl.out || '').trim() || t('debug.empty');
      box.scrollTop = box.scrollHeight;
    };
    sw.addEventListener('change', async () => {
      const on = sw.checked;
      await sh('sh ' + q(DBG_SH) + (on ? ' on' : ' off'));
      // Single log switch: also set OhMyKeymint's own log level (config.toml + injector.toml) to match, and hot-apply it
      // with a keymint restart so one toggle governs all logging. The restart is hot (no reboot) and does not swap the
      // WebUI's files, so it will not make this page go stale the way a zip hot-update can.
      try {
        const fresh = await shParts([['cfg', 'cat ' + q(CFG)], ['inj', 'cat ' + q(INJ)]]);
        const cfg0 = (fresh.cfg && fresh.cfg.ok && fresh.cfg.out.trim()) ? fresh.cfg.out : state.cfg;
        const inj0 = (fresh.inj && fresh.inj.ok && fresh.inj.out.trim()) ? fresh.inj.out : state.inj;
        const lvl = T.quote(on ? 'debug' : 'off');
        const cfg1 = cfg0 ? T.set(cfg0, 'main', 'log_level', lvl) : cfg0;
        const inj1 = inj0 ? T.set(inj0, 'main', 'log_level', lvl) : inj0;
        // Two separate files, per-file temp in writeFile: write them together, nothing to clobber.
        const lw = [];
        if (cfg1 && cfg1 !== state.cfg) lw.push(['cfg', CFG, cfg1]);
        if (inj1 && inj1 !== state.inj) lw.push(['inj', INJ, inj1]);   // injector re-reads per app, no restart
        const lr = await Promise.all(lw.map((j) => writeFile(j[1], j[2])));
        let hotNeeded = false;
        lw.forEach((j, i) => { if (lr[i].ok) { state[j[0]] = j[2]; if (j[0] === 'cfg') hotNeeded = true; } });
        if (hotNeeded) await restart('keymint', true);   // config.toml log level applies after a (hot) keymint restart
      } catch (e) { /* the debug switch itself already applied; OMK's own level is best-effort */ }
      await load();
    });
    const capture = h('button', { class: 'btn primary', onclick: async () => { await sh('sh ' + q(DBG_SH) + ' snapshot'); await load(); toast(t('toast.captured')); } }, t('btn.capture'));
    const refresh = h('button', { class: 'btn', onclick: async () => { await load(); toast(t('toast.logRefreshed')); } }, t('btn.refresh'));
    const copy = h('button', { class: 'btn', onclick: async () => {
      const ok = await copyText(box.textContent || ''); toast(t(ok ? 'toast.copied' : 'toast.copyFailed'), !ok);
    } }, t('btn.copy'));
    const clear = h('button', { class: 'btn', onclick: async () => { await sh('sh ' + q(DBG_SH) + ' clear'); await load(); toast(t('toast.cleared')); } }, t('btn.clear'));
    report.addEventListener('click', () => { confirm.style.display = 'block'; });
    const open = h('button', { class: 'btn primary', onclick: async () => {
      confirm.style.display = 'none';
      const r = await sh('sh ' + q(DBG_SH) + ' report');
      await load();
      openExternal(buildIssueUrl(r.out));
    } }, t('btn.openGithub'));
    const cancel = h('button', { class: 'btn', onclick: () => { confirm.style.display = 'none'; } }, t('btn.cancel'));
    confirm.appendChild(h('div', { class: 'actions' }, open, cancel));
    // Everyone gets the switch, Capture Snapshot and Report Issue (the pre-filled GitHub form). Reading, copying and
    // saving the log is for developers only (hidden option), so logs go to GitHub issues and not into chats.
    devBox = h('div', { class: 'dev-box', style: devUnlocked ? '' : 'display:none' },
      h('div', { class: 'setting-title' }, t('dev.title')),
      h('small', { class: 'dim' }, t('dev.desc')),
      h('div', { class: 'setting-row' },
        h('div', { class: 'text' }, h('div', { class: 'setting-title' }, t('dev.keep')), h('small', {}, t('dev.keepDesc'))),
        h('label', { class: 'switch' }, devKeep, h('span', { class: 'slider' }))),
      devHint,
      h('div', { class: 'actions' }, devSave, refresh, copy, clear),
      box);
    load();
    return h('div', { class: 'card keep-active' },
      h('div', { class: 'card-title' }, t('debug.title')),
      h('div', { class: 'setting-row' },
        h('div', { class: 'text' }, h('div', { class: 'setting-title' }, t('debug.enable')), h('small', {}, t('debug.desc'))),
        h('label', { class: 'switch' }, sw, h('span', { class: 'slider' }))),
      h('div', { class: 'actions' }, capture, report),
      hint, confirm,
      devBox);
  }

  // ---- What's new: a popup with the release notes of an update, or (Play Integrity Canary) the list of the maintainer's
  // commits it was built from, each linking to that commit in the maintainer's own repo, so anyone can check what changed.
  // Text only (no HTML from GitHub is ever put in the page): a small Markdown subset (headings, lists, **bold**, `code`,
  // [links](https://...)); links open outside the WebUI. A tap outside the box or Close shuts it.
  const logWin = (() => {
    const title = h('div', { class: 'card-title' });
    const note = h('p', { class: 'note' });
    const body = h('div', { class: 'log-body' });
    const actions = h('div', { class: 'actions' });
    const box = h('div', { class: 'upd-win log-win', role: 'dialog', 'aria-modal': 'true' }, title, note, body, actions);
    const wrap = h('div', { class: 'upd-overlay', style: 'display:none' }, box);
    wrap.addEventListener('click', (e) => { if (e.target === wrap) logWinOpen(false); });
    document.body.appendChild(wrap);
    return { wrap, title, note, body, actions };
  })();
  function logWinOpen(on) {
    logWin.wrap.style.display = on ? '' : 'none';
    document.querySelectorAll('body > .top, body > .container').forEach((el) => {
      el.classList.toggle('upd-dim', on);
      if (on) el.setAttribute('inert', ''); else el.removeAttribute('inert');
    });
  }
  const httpsOk = (u) => /^https:\/\/[^\s"'<>]+$/.test(String(u || ''));
  const extLink = (text, url, cls) => (httpsOk(url) ? h('a', { href: '#', class: cls || 'log-link', onclick: (e) => { e.preventDefault(); openExternal(url); } }, text) : text);
  function mdInline(s) {
    const out = [];
    const re = /\[([^\]]+)\]\(([^)\s]+)\)|`([^`]+)`|\*\*([^*]+)\*\*/g;
    let i = 0, m;
    while ((m = re.exec(s))) {
      if (m.index > i) out.push(s.slice(i, m.index));
      if (m[1] !== undefined) out.push(extLink(m[1].replace(/`/g, ''), m[2]));
      else if (m[3] !== undefined) out.push(h('code', {}, m[3]));
      else out.push(h('b', {}, m[4]));
      i = re.lastIndex;
    }
    if (i < s.length) out.push(s.slice(i));
    return out;
  }
  function mdLite(text) {
    const nodes = [];
    let list = null;
    const clean = String(text || '').replace(/\r/g, '').replace(/<!--[\s\S]*?-->/g, '')
      .replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&amp;/g, '&');
    clean.split('\n').forEach((raw) => {
      const l = raw.trim();
      if (!l) { list = null; return; }
      let m;
      if ((m = /^#{1,6}\s+(.*)$/.exec(l))) { list = null; nodes.push(h('div', { class: 'log-h' }, ...mdInline(m[1]))); return; }
      if ((m = /^(?:[-*+]|\d+\.)\s+(.*)$/.exec(l))) {
        if (!list) { list = h('ul', {}); nodes.push(list); }
        list.appendChild(h('li', {}, ...mdInline(m[1])));
        return;
      }
      list = null;
      nodes.push(h('p', {}, ...mdInline(l)));
    });
    return nodes;
  }
  // o: { title, note, text | entries (from OMKVer.pifCanaryLog) | pre (plain output), url, loading, failed }
  function openLog(o) {
    logWin.title.textContent = o.title;
    logWin.note.textContent = o.note || '';
    logWin.note.style.display = o.note ? '' : 'none';
    logWin.body.textContent = '';
    logWin.actions.textContent = '';
    if (o.loading) logWin.body.appendChild(h('div', { class: 'inline-load' }, h('span', { class: 'mini-spin', 'aria-hidden': 'true' }), t('app.loading')));
    else if (o.entries && o.entries.length) {
      o.entries.forEach((e) => {
        logWin.body.appendChild(h('div', { class: 'log-entry' },
          h('div', { class: 'log-h' }, e.when + ' · ', extLink(e.sha, e.url, 'log-link mono')),
          e.summary ? h('p', { class: 'dim' }, e.summary, e.compare ? ' · ' : '', e.compare ? extLink(t('log.compare'), e.compare) : '') : null,
          e.commits.length ? h('ul', {}, ...e.commits.map((c) => h('li', {}, c.subject + ' ', extLink(c.sha, c.url, 'log-link mono log-sha')))) : null,
          e.more ? h('p', { class: 'dim' }, e.more) : null));
      });
    } else if (o.pre != null) logWin.body.appendChild(h('pre', { class: 'mono pi-out' }, o.pre || t('log.empty')));   // a command's output, as it came
    else if (o.text && o.text.trim()) mdLite(o.text).forEach((n) => logWin.body.appendChild(n));
    else logWin.body.appendChild(h('p', { class: 'dim' }, t(o.failed ? 'log.failed' : 'log.empty')));
    if (httpsOk(o.url)) logWin.actions.appendChild(h('button', { class: 'btn', onclick: () => openExternal(o.url) }, t('log.open')));
    logWin.actions.appendChild(h('button', { class: 'btn primary', onclick: () => logWinOpen(false) }, t('btn.close')));
    logWin.body.scrollTop = 0;
    logWinOpen(true);
  }
  // Play Integrity provider: Canary -> the maintainer's commits it was built from (links only into their repo);
  // Release -> the maintainer's own release notes.
  function openPifLog(variant, ch, lt) {
    const repo = PIF_REPO[variant];
    const title = t('log.title', { name: t('pif.v.' + variant) + ' · ' + lt.tag });
    if (ch === 'canary') openLog({ title, note: t('log.pifCanary', { repo }), entries: window.OMKVer.pifCanaryLog(lt.body, repo), url: lt.url });
    else openLog({ title, note: t('log.pifRelease', { repo }), text: lt.body, url: lt.url });
  }
  // This addon: the notes of the release (or canary) the chosen channel offers.
  function openSelfLog(sl) {
    openLog({ title: t('log.title', { name: 'OhMyKeymint-webui-addon ' + sl.tag }), note: t('log.self'), text: sl.body, url: sl.url });
  }
  // Oh My Keymint: its own changelog file (the "changelog" link of its update.json), else the notes of its GitHub release.
  async function openOmkLog(ol) {
    if (ol.channel === 'canary') {
      openLog({ title: t('log.title', { name: 'Oh My Keymint ' + ol.tag }), note: t('log.pifCanary', { repo: 'qwq233/OhMyKeymint' }),
        entries: window.OMKVer.pifCanaryLog(ol.body, 'qwq233/OhMyKeymint'), url: ol.url });
      return;
    }
    const base = { title: t('log.title', { name: 'Oh My Keymint ' + ol.tag }), note: t('log.omk'), url: ol.url };
    openLog(Object.assign({ loading: true }, base));
    let text = '';
    if (ol.changelog) {
      try { const r = await fetch(ol.changelog + '?t=' + Date.now(), { cache: 'no-store' }); if (r.ok) text = await r.text(); } catch (e) { /* the release notes below */ }
    }
    if (!text.trim()) {
      try { text = String((await ghJson('https://api.github.com/repos/qwq233/OhMyKeymint/releases/tags/' + encodeURIComponent(ol.tag))).body || ''); } catch (e) { /* shown as failed */ }
    }
    if (logWin.wrap.style.display === 'none') return;   // closed while loading
    openLog(Object.assign({ text, failed: !text.trim() }, base));
  }

  // ---- Updates (Settings): the same whether the WebUI is opened from this module's own card or from the OhMyKeymint card.
  const selfUi = { busy: false, updated: '', apply: 'hot', count: 0, failed: '', failCount: 0, conn: false };
  // After a hot update the manager keeps showing its cached copy of the module. Closing the manager app lets it read the new
  // one when it is opened again, so a short countdown (cancellable) closes it. Only a known root manager is ever closed;
  // for anything else the WebUI just closes itself.
  const CLOSE_SECS = 8;
  const MANAGER_PKGS = ['me.weishu.kernelsu', 'com.rifsxd.ksunext', 'com.sukisu.nova', 'com.sukisu.ultra', 'com.resukisu.resukisu', 'me.bmax.apatch', 'com.topjohnwu.magisk', 'com.dergoogler.mmrl.wx', 'com.dergoogler.mmrl', 'io.github.a13e300.ksuwebui'];
  const PROG_FILE = HOME + '/update.progress';
  const ZIP_FILE = '/data/local/tmp/omk_control_update.zip';
  const FAIL_KEY = 'omk_control_upd_failcount';

  // ---- Progress: one bar (download 0-60 %, install 60-100 %, then the close countdown) and the live output under it.
  // These nodes are made once and only updated, never rebuilt, so the bar moves smoothly (CSS transition) even when the
  // rest of the page is drawn again.
  const prog = (() => {
    const label = h('span', { class: 'prog-label' });
    const pct = h('span', { class: 'prog-pct' });
    const fill = h('div', { class: 'prog-fill' });
    const cli = h('pre', { class: 'mono prog-cli' });
    const wrap = h('div', { class: 'prog', style: 'display:none' },
      h('div', { class: 'prog-head' }, label, pct), h('div', { class: 'prog-bar' }, fill), cli);
    return { wrap, label, pct, fill, cli };
  })();
  function progShow(on) { prog.wrap.style.display = on ? '' : 'none'; }

  // ---- The update window: on top of everything while an update runs. The page stays visible behind it (faded) but
  // cannot be touched. It holds the bar, the live output (scrollable),
  // and, when the update is over, the notes and buttons. Made once and kept, so the bar keeps moving smoothly.
  const updWin = (() => {
    const notes = h('div', { class: 'upd-win-notes' });
    const actions = h('div', { class: 'actions' });
    const title = h('div', { class: 'card-title' });
    const box = h('div', { class: 'upd-win', role: 'dialog', 'aria-modal': 'true' }, title, prog.wrap, notes, actions);
    const wrap = h('div', { class: 'upd-overlay', style: 'display:none' }, box);
    document.body.appendChild(wrap);
    return { wrap, title, notes, actions };
  })();
  function updWinOpen(on) {
    updWin.wrap.style.display = on ? '' : 'none';
    document.querySelectorAll('body > .top, body > .container').forEach((el) => {
      el.classList.toggle('upd-dim', on);
      if (on) el.setAttribute('inert', ''); else el.removeAttribute('inert');
    });
  }
  // Notes and buttons of the window, for the state the update is in (nothing while it runs: it cannot be stopped midway).
  function renderUpdWin() {
    updWin.title.textContent = selfUi.kind === 'omk' ? t(selfUi.fresh ? 'omk.instTitle' : 'omk.updTitle') : selfUi.kind === 'pif' ? t('pif.inst.title') : t('upd.title');
    updWin.notes.textContent = ''; updWin.actions.textContent = '';
    const closeBtn = (later) => h('button', { class: 'btn', onclick: () => { if (later) selfUi.rebootLater = true; stopClose(); stopRetryTimer(); updWinOpen(false); render(); } }, t(later ? 'btn.rebootLater' : 'btn.close'));
    if (selfUi.busy) return;
    if (selfUi.updated) {
      // a Play Integrity provider or Oh My Keymint applied live: the page behind has refreshed; nothing to close or reload
      if ((selfUi.kind === 'pif' || selfUi.kind === 'omk') && selfUi.apply !== 'reboot') {
        // a provider that is not running (added beside the one that runs, or updated while off or paused): nothing was restarted
        const pifNote = selfUi.why !== 'off' ? t('pif.inst.liveNote') : selfUi.added ? t('pi.done.added', { name: t('pif.v.' + selfUi.variant) }) : t('pif.inst.offNote');
        updWin.notes.appendChild(h('p', { class: 'note' }, selfUi.kind === 'omk' ? t('omk.liveNote') : pifNote));
        updWin.actions.appendChild(closeBtn());
        return;
      }
      if (selfUi.apply === 'reboot') {
        // a provider: a first install, one that takes over (switch), a new module id, or changed Zygisk code
        const pifWhy = selfUi.why === 'id' ? 'pif.inst.rebootId' : selfUi.why === 'switch' ? 'pi.done.switch' : selfUi.added ? 'pif.new.done' : 'pif.inst.rebootNote';
        const omkWhy = { boot: 'omk.rebootBoot', restart: 'omk.rebootRestart' }[selfUi.why] || 'omk.rebootNote';
        updWin.notes.appendChild(h('p', { class: 'note warn' }, t({ omk: omkWhy, pif: pifWhy }[selfUi.kind] || 'prog.rebootNote', { name: selfUi.kind === 'pif' ? t('pif.v.' + selfUi.variant) : '' })));
        updWin.actions.appendChild(confirmBtn(t('btn.rebootDevice'), 'btn primary', () => { sh('reboot'); }));
        // Oh My Keymint only starts at the next boot, but its files are in place now: reopening the WebUI re-reads its
        // state (the greyed-out controls come back), so offer a reload beside the reboot.
        if (selfUi.kind === 'omk') updWin.actions.appendChild(h('button', { class: 'btn', onclick: () => location.reload() }, t('self.reloadBtn')));
        updWin.actions.appendChild(closeBtn(true));
      } else if (selfUi.count > 0) {
        updWin.actions.appendChild(h('button', { class: 'btn primary', onclick: () => { closeManager(); } }, t('self.closeNow')));
        updWin.actions.appendChild(h('button', { class: 'btn', onclick: () => { stopClose(); progSet(t('prog.notClosed'), 100, 'ok'); toast(t('self.closeCancelled'), false, 9000); renderUpdWin(); } }, t('btn.cancel')));
      } else {
        updWin.actions.appendChild(h('button', { class: 'btn primary', onclick: () => location.reload() }, t('self.reloadBtn')));
        updWin.actions.appendChild(closeBtn());
      }
      return;
    }
    if (selfUi.failed) {
      updWin.notes.appendChild(h('button', { class: 'btn small', onclick: () => openExternal(helpUrl(selfUi.failCode)) }, t('err.help', { code: selfUi.failCode })));
      if (selfUi.conn) {
        // all tries failed: Try again unlocks after RETRY_LOCK seconds; a quiet report link in case the internet is fine
        updWin.notes.appendChild(h('p', { class: 'note warn' }, t('prog.connGiveUp', { m: NET_TRIES })));
        const again = h('button', { class: 'btn primary', onclick: () => { if (Date.now() >= (selfUi.retryAt || 0)) installSelfUpdate(selfUi.lastSl, selfUi.kind); } });
        const paint = () => {
          const left = Math.ceil(((selfUi.retryAt || 0) - Date.now()) / 1000);
          again.textContent = left > 0 ? t('prog.tryAgainIn', { n: left }) : t('prog.tryAgainBtn');
          again.classList.toggle('locked', left > 0);
          if (left <= 0) stopRetryTimer();
        };
        stopRetryTimer(); paint(); retryTimer = setInterval(paint, 1000);
        updWin.actions.appendChild(again);
        updWin.actions.appendChild(closeBtn());
        updWin.notes.appendChild(h('button', { class: 'btn small link-quiet', onclick: reportUpdateBug }, t('prog.reportConn')));
        return;
      }
      if (selfUi.failCount >= 2) {
        updWin.notes.appendChild(h('p', { class: 'note warn' }, t('prog.reportAsk', { n: selfUi.failCount })));
        updWin.actions.appendChild(h('button', { class: 'btn primary', onclick: reportUpdateBug }, t('prog.reportBtn')));
      } else updWin.notes.appendChild(h('p', { class: 'note warn' }, t('prog.tryAgain')));
      updWin.actions.appendChild(closeBtn());
    }
  }
  // Bar animation. A small module can download in a blink, so the shown value never jumps: it glides towards the real one
  // at a capped speed (fast when far, gentle when close). It is drawn with transform: scaleX, which the GPU composites,
  // and the close countdown drains it continuously. progWait() resolves once the bar has caught up.
  // Lighter on modest phones: 30 frames per second instead of 60 when the phone has few cores or little memory, and no
  // smooth scrolling when the system asks for less motion ("Remove animations").
  const LITE = (navigator.hardwareConcurrency || 8) <= 4 || (navigator.deviceMemory || 8) <= 2;
  const LESS_MOTION = (() => { try { return window.matchMedia('(prefers-reduced-motion: reduce)').matches; } catch (e) { return false; } })();
  const tw = { shown: 0, target: 0, raf: 0, last: 0, count: null, pct: true, waiters: [] };
  function twFrame(now) {
    if (LITE && tw.last && now - tw.last < 30) { tw.raf = requestAnimationFrame(twFrame); return; }
    const dt = tw.last ? Math.min(0.1, (now - tw.last) / 1000) : 0;
    tw.last = now;
    if (tw.count) tw.shown = 100 * Math.max(0, tw.count.end - now) / tw.count.dur;
    else {
      const d = tw.target - tw.shown;
      const speed = Math.min(70, Math.max(10, Math.abs(d) * 3));   // % per second
      tw.shown += Math.sign(d) * Math.min(Math.abs(d), speed * dt);
    }
    prog.fill.style.transform = 'scaleX(' + (tw.shown / 100).toFixed(4) + ')';
    if (!tw.count && tw.pct) prog.pct.textContent = Math.round(tw.shown) + '%';
    const settled = tw.count ? now >= tw.count.end : Math.abs(tw.target - tw.shown) < 0.05;
    if (settled) {
      if (!tw.count) { tw.shown = tw.target; tw.waiters.splice(0).forEach((w) => w()); }
      tw.raf = 0; tw.last = 0;
      return;
    }
    tw.raf = requestAnimationFrame(twFrame);
  }
  function twKick() { if (!tw.raf) { tw.last = 0; tw.raf = requestAnimationFrame(twFrame); } }
  function progWait() {
    if (!tw.count && Math.abs(tw.target - tw.shown) < 0.05) return Promise.resolve();
    return new Promise((res) => { tw.waiters.push(res); twKick(); });
  }
  // text, percent (null: no number), kind (run | ok | bad), instant (jump, e.g. back to 0 for a new update)
  function progSet(text, percent, kind, instant) {
    prog.label.textContent = text;
    prog.wrap.className = 'prog' + (kind ? ' ' + kind : '');
    tw.count = null;
    tw.pct = percent != null;
    if (!tw.pct) prog.pct.textContent = '';
    tw.target = Math.max(0, Math.min(100, percent == null ? tw.shown : percent));
    if (instant) { tw.shown = tw.target; prog.fill.style.transform = 'scaleX(' + (tw.shown / 100) + ')'; if (tw.pct) prog.pct.textContent = Math.round(tw.shown) + '%'; }
    twKick();
  }
  function progCountdown(secs) { tw.count = { end: performance.now() + secs * 1000, dur: secs * 1000 }; twKick(); }
  // live output: follows new lines with a smooth scroll while you are at the bottom; left alone when you scrolled up
  // It keeps following until you scroll it yourself (touch or wheel): up stops following, back to the bottom follows
  // again. Our own smooth scroll does not count, so a burst of lines (the installer's banner) cannot make it stop.
  const cliFollow = { on: true, hand: false, t: 0 };
  (() => {
    const c = prog.cli;
    const handOn = () => { cliFollow.hand = true; clearTimeout(cliFollow.t); };
    const handOff = () => { clearTimeout(cliFollow.t); cliFollow.t = setTimeout(() => { cliFollow.hand = false; }, 800); };
    c.addEventListener('touchstart', handOn, { passive: true });
    c.addEventListener('touchend', handOff, { passive: true });
    c.addEventListener('wheel', () => { handOn(); handOff(); }, { passive: true });
    c.addEventListener('scroll', () => { if (cliFollow.hand) cliFollow.on = c.scrollTop + c.clientHeight >= c.scrollHeight - 24; }, { passive: true });
  })();
  function progCli(text) {
    const c = prog.cli, txt = text || '';
    if (!txt) cliFollow.on = true;   // a new run starts following again
    if (c.textContent === txt) return;
    c.textContent = txt;
    if (cliFollow.on) { try { c.scrollTo({ top: c.scrollHeight, behavior: LESS_MOTION ? 'auto' : 'smooth' }); } catch (e) { c.scrollTop = c.scrollHeight; } }
  }

  let closeTimer = null;
  function stopClose() { if (closeTimer) { clearInterval(closeTimer); closeTimer = null; } selfUi.count = 0; }
  async function closeManager() {
    stopClose();
    const r = await sh('dumpsys window 2>/dev/null | grep -m1 mCurrentFocus');
    const m = /([A-Za-z][A-Za-z0-9_]*(?:\.[A-Za-z0-9_]+)+)\//.exec((r && r.out) || '');
    const pkg = m ? m[1] : '';
    // a known root manager, or any app whose screen in front is a WebUI screen (a fork with another package name)
    const webuiApp = /\/[A-Za-z0-9_.$]*webui[A-Za-z0-9_.$]*/i.test((r && r.out) || '');
    if (pkg && (MANAGER_PKGS.includes(pkg) || webuiApp)) { await sh('am force-stop ' + pkg); return; }
    try { if (window.ksu && typeof window.ksu.exit === 'function') window.ksu.exit(); else window.close(); } catch (e) { /* ignore */ }
  }
  // The countdown lives in the bar: it empties second by second and the text counts down with it.
  function startClose() {
    stopClose();
    selfUi.count = CLOSE_SECS;
    renderUpdWin();   // the Close now / Cancel buttons; the bar itself is only updated from here on
    const label = () => { prog.label.textContent = t('prog.closing', { n: selfUi.count }); prog.pct.textContent = selfUi.count + 's'; };
    progSet(t('prog.closing', { n: selfUi.count }), null, 'ok');
    tw.shown = 100; progCountdown(CLOSE_SECS); label();
    closeTimer = setInterval(() => {
      selfUi.count -= 1;
      if (selfUi.count <= 0) { prog.label.textContent = t('prog.closingNow'); prog.pct.textContent = ''; closeManager(); return; }
      label();
    }, 1000);
  }
  const selfResult = (out) => ((out || '').match(/^UPD_RESULT=(.*)$/m) || [])[1] || '';

  // Connection trouble (no internet, timeouts, GitHub server errors) is not a bug: it only asks to try again. Anything else
  // that fails twice in a row asks the user to report it.
  function isConnFail(res, detail) {
    if (res !== 'nodownload' && res !== 'noapi') return false;
    return /UnknownHost|Unable to resolve|timed? ?out|Timeout|ConnectException|SocketException|SSL|handshake|unreachable|Network|connection|refused|reset|HTTP 5\d\d|HTTP 429|bad address|could not resolve/i.test(detail || '') || !detail;
  }
  function failCount() { try { return parseInt(localStorage.getItem(FAIL_KEY) || '0', 10) || 0; } catch (e) { return 0; } }
  function setFailCount(n) { try { if (n) localStorage.setItem(FAIL_KEY, String(n)); else localStorage.removeItem(FAIL_KEY); } catch (e) { /* ignore */ } }
  async function reportUpdateBug() {
    const r = await sh('sh ' + q(DBG_SH) + ' report');
    const head = String(r.out || '').split('\nLOG_BEGIN')[0];
    const log = 'Update failed ' + selfUi.failCount + ' times: ' + selfUi.failed + '\n\n' + (prog.cli.textContent || '');
    openExternal(buildIssueUrl(head + '\nLOG_BEGIN\n' + log));
  }

  // Connection trouble is retried by itself (3 tries in all, with a short wait shown in the bar). If all 3 fail, the window
  // says so and "Try again" unlocks after 30 seconds, to give time to fix what blocks it (internet, VPN, DNS, ad blocker).
  const NET_TRIES = 3, NET_WAIT = [5, 10], RETRY_LOCK = 30;
  let retryTimer = null;
  function stopRetryTimer() { if (retryTimer) { clearInterval(retryTimer); retryTimer = null; } }
  const sleep = (ms) => new Promise((res) => setTimeout(res, ms));

  // kind: 'self' (this addon), 'omk' (Oh My Keymint itself) or 'pif' (the Play Integrity provider: sl.variant, sl.id is
  // the id installed now, sl.mode how one that is not installed yet goes in: off | switch | replace, see selfupdate.sh).
  // The last two use the same window with their own zip and checks.
  async function installSelfUpdate(sl, kind, fresh) {
    if (selfUi.busy) return;
    kind = kind === 'omk' || kind === 'pif' ? kind : 'self';
    const ZIP = { omk: '/data/local/tmp/omk_original_update.zip', pif: '/data/local/tmp/omk_pif_update.zip' }[kind] || ZIP_FILE;
    const CMD = kind === 'self' ? '' : kind + '-';
    stopClose(); stopRetryTimer();
    selfUi.busy = true; selfUi.kind = kind; selfUi.updated = ''; selfUi.apply = 'hot'; selfUi.failed = ''; selfUi.conn = false; selfUi.lastSl = sl;
    selfUi.variant = kind === 'pif' ? sl.variant : ''; selfUi.why = ''; selfUi.rebootLater = false;
    selfUi.added = kind === 'pif' && !sl.revert && (!sl.id || sl.mode === 'replace');   // a provider that was not installed before
    selfUi.fresh = kind === 'omk' && fresh === true;   // a first install, not an update: changes only the wording shown
    let cliPrefix = '';
    progCli(''); progShow(true); progSet(t(sl.revert ? 'rev.running' : 'prog.downloading', { tag: sl.tag }), 0, 'run', true);
    renderUpdWin(); updWinOpen(true);
    await nextFrame();   // draw the window before the first command
    let phase = 'download', t0 = Date.now(), done = false, poller = null;
    // While the download / install runs (one root shell), a second one reads the progress every 400 ms.
    // The interval follows the phone: 2.5 x the time the last read took, between 0.4 and 1.5 s, so a slow phone is not
    // kept busy reading progress while its installer runs.
    let pollGap = 400;
    const poll = async () => {
      while (!done) {
        const pt0 = Date.now();
        const r = await sh('for f in ' + q(ZIP + '.part') + ' ' + q(ZIP) + '; do [ -f "$f" ] && { echo "SIZE=$(wc -c < "$f")"; break; }; done; echo "@@"; cat ' + q(PROG_FILE) + ' 2>/dev/null | tail -n 200');
        if (done) break;
        const out = String(r.out || '');
        const size = parseInt(((out.match(/^SIZE=\s*(\d+)/m) || [])[1]) || '0', 10);
        progCli(cliPrefix + out.split('@@\n').slice(1).join('@@\n').trimEnd());
        if (phase === 'download') {
          const p = sl.size > 0 ? Math.min(99, size / sl.size * 100) : 95 * (1 - Math.exp(-(Date.now() - t0) / 4000));
          progSet(t('prog.downloading', { tag: sl.tag }) + (sl.size > 0 && size ? ' (' + (size / 1048576).toFixed(1) + ' / ' + (sl.size / 1048576).toFixed(1) + ' MB)' : ''), p * 0.6, 'run');
        } else {
          // the installer gives no percentage: creep towards 97 % while it runs, a little faster with every new line
          const lines = (out.match(/\n/g) || []).length;
          const p = 97 * (1 - Math.exp(-((Date.now() - t0) / 5000 + lines / 40)));
          progSet(t('prog.installing'), 60 + p * 0.4, 'run');
        }
        pollGap = Math.max(400, Math.min(1500, (Date.now() - pt0) * 2.5));
        await sleep(pollGap);
      }
    };
    const stopPoll = async () => {
      done = true; if (poller) await poller;
      const r = await sh('cat ' + q(PROG_FILE) + ' 2>/dev/null | tail -n 200');
      progCli(cliPrefix + String(r.out || '').trimEnd());
    };
    const startPoll = () => { done = false; poller = poll(); };
    const detailOf = (out) => (String(out || '').match(/^UPD_DETAIL=(.*)$/m) || [])[1] || '';
    const fail = (res, out) => {
      const detail = detailOf(out);
      selfUi.failed = res + (detail ? ': ' + detail : '');
      selfUi.failCode = UPD_CODE[res] || 'UPD-07';
      selfUi.conn = isConnFail(res, detail);
      selfUi.failCount = selfUi.conn ? failCount() : failCount() + 1;
      setFailCount(selfUi.failCount);
      progSet(t('prog.failed', { why: res }) + ' [' + (UPD_CODE[res] || 'UPD-07') + ']', tw.shown, 'bad');
      toastErr(UPD_CODE[res] || 'UPD-07', t('self.failed', { why: withDetail(res || '?', out, 'UPD') }));
    };
    try {
      let r, res;
      if (sl.revert) res = 'ok';
      else for (let tryNo = 1; ; tryNo++) {
        // Start from an empty output: the previous update's progress file and zip are still there until the script
        // gets to them, and the first reads would show them.
        await sh('rm -f ' + q(PROG_FILE) + ' ' + q(ZIP) + ' ' + q(ZIP + '.part'));
        t0 = Date.now(); startPoll();
        r = await shBg('sh ' + q(SELFUPD) + ' ' + CMD + 'fetch ' + q(sl.zip) + (sl.sha ? ' ' + q(sl.sha) : ''));
        res = selfResult(r.out);
        await stopPoll();
        if (res === 'ok' || !isConnFail(res, detailOf(r.out)) || tryNo >= NET_TRIES) break;
        // connection trouble: wait a little and try again, counting down in the bar
        const wait = NET_WAIT[tryNo - 1] || 10;
        cliPrefix = prog.cli.textContent + '\n- No connection (try ' + tryNo + ' of ' + NET_TRIES + '), trying again in ' + wait + 's\n\n';
        progCli(cliPrefix);
        for (let n = wait; n > 0; n--) { progSet(t('prog.retryIn', { n, k: tryNo + 1, m: NET_TRIES }), tw.shown, 'run'); await sleep(1000); }
        progSet(t('prog.downloading', { tag: sl.tag }), 0, 'run', true);   // a new try starts from zero (no sliding back)
      }
      if (res !== 'ok') { fail(res || r.err || '?', r.out); if (selfUi.conn) selfUi.retryAt = Date.now() + RETRY_LOCK * 1000; return; }
      if (sl.revert) await sh('rm -f ' + q(PROG_FILE));
      phase = 'install'; t0 = Date.now();
      progSet(t('prog.installing'), 60, 'run');
      startPoll();
      // the provider's installed id goes along: a change of channel can change it (see pif_swap in selfupdate.sh)
      // and how: beside the one that runs (off), taking over at the next reboot (switch), or in the place of another
      // provider with the same module id (replace)
      r = await shBg('sh ' + q(SELFUPD) + ' ' + CMD + (sl.revert ? 'revert' + (kind === 'pif' ? ' ' + q(sl.id || '') : '')
        : 'install' + (kind === 'pif' ? " '' " + q(sl.id || '') + (['off', 'switch', 'replace'].includes(sl.mode) ? ' ' + sl.mode : '') : '')));
      res = selfResult(r.out);
      await stopPoll();
      if (res !== 'ok') { fail(res || r.err || '?', r.out); return; }
      setFailCount(0); selfUi.failCount = 0;
      if (kind !== 'pif') await sh('rm -f /data/adb/omk_control/' + (kind === 'omk' ? 'update.note' : 'self_update.note') + '; sh /data/adb/modules/omk_control/status.sh');
      selfUi.updated = sl.tag;
      selfUi.apply = ((r.out || '').match(/^UPD_APPLY=(.*)$/m) || [])[1] === 'reboot' ? 'reboot' : 'hot';
      selfUi.why = ((r.out || '').match(/^UPD_WHY=(.*)$/m) || [])[1] || '';
      // a provider that is not running (added beside the one that runs, or updated while off or paused) is in place, but
      // nothing went live and nothing was restarted
      const pifOff = kind === 'pif' && selfUi.why === 'off';
      const doneKey = kind === 'omk' ? (selfUi.apply === 'reboot' ? 'omk.progDone' : 'omk.doneHot') : kind === 'pif' ? (selfUi.apply === 'reboot' ? 'pif.inst.progDone' : pifOff ? 'pi.done.offBar' : 'pif.inst.doneHot')
        : (selfUi.apply === 'reboot' ? 'prog.doneReboot' : 'prog.doneHot');
      progSet(t(doneKey, { tag: sl.tag }), 100, 'ok');
      await progWait();   // let the bar reach 100 % before anything else
      if (kind === 'omk') toast(t(selfUi.apply === 'reboot' ? 'omk.doneReboot' : 'omk.liveToast', { tag: sl.tag }), false, 9000);
      // a provider: the Play Integrity tab refreshes behind the window (finally below); the WebUI stays open
      else if (kind === 'pif') toast(t(selfUi.apply === 'reboot' ? 'pif.inst.doneReboot' : pifOff ? 'pi.done.offBar' : 'pif.inst.liveToast', { tag: sl.tag }), false, 9000);
      else if (selfUi.apply === 'reboot') toast(t('self.doneReboot', { tag: sl.tag }), false, 9000);
      else { toast(t('self.doneHot', { tag: sl.tag, n: CLOSE_SECS }), false, 9000); setTimeout(startClose, 700); }
    } finally {
      done = true; selfUi.busy = false; renderUpdWin();
      if (kind === 'omk' && selfUi.updated) await loadAll();
      if (kind === 'pif' && selfUi.updated) await loadPif();   // the provider now shows "restart: updated"
      if (kind !== 'self') await loadPrev();                   // what Revert offers now
      render();
    }
  }
  function updateCard() {
    const removing = !!(state.link && state.link.selfRemoving);
    const ch = updChannel();
    const all = state.selfLatest;
    const sl = all && all[ch];
    const label = (c) => t('upd.ch.' + c) + (all && all[c] && all[c].newer ? ' · ' + t('upd.avail') : '');
    const sel = h('select', { 'aria-label': t('upd.channel') }, ...UPD_CHANNELS.map((c) => h('option', { value: c }, label(c))));
    sel.value = ch;
    sel.addEventListener('change', async () => {
      lsSet(UPD_KEY, sel.value);
      bg(savePrefs());
      await writeSelfNote();
      render();
    });
    const rows = [h('div', { class: 'info-row' }, h('span', { class: 'info-k' }, t('upd.installed')), h('span', { class: 'info-v' }, state.selfVersion || '?'))];
    if (sl && sl.tag) rows.push(h('div', { class: 'info-row' }, h('span', { class: 'info-k' }, t('omk.row.latest')), h('span', { class: 'info-v' }, sl.tag)));
    if (sl && sl.none) rows.push(h('div', { class: 'info-row' }, h('span', { class: 'info-k' }, t('omk.row.latest')), h('span', { class: 'info-v' }, t('upd.noneShort'))));
    const actions = [];
    const notes = [];
    // the window may hold an Oh My Keymint update (shown on the Main tab) or a provider update (Play Integrity tab)
    const mine = (selfUi.kind || 'self') === 'self';
    if (selfUi.updated && mine) {
      // the update window has the details; the card offers the next step again in case the window was closed
      if (selfUi.apply === 'reboot') {
        notes.push(h('p', { class: 'note warn' }, t('prog.rebootNote')));
        actions.push(confirmBtn(t('btn.rebootDevice'), 'btn primary', () => { sh('reboot'); }));
      } else actions.push(h('button', { class: 'btn primary', onclick: () => location.reload() }, t('self.reloadBtn')));
      actions.push(h('button', { class: 'btn', onclick: () => updWinOpen(true) }, t('prog.showOutput')));
    } else if (removing) {
      notes.push(h('p', { class: 'note warn' }, t('self.removingNote')));
      actions.push(h('button', { class: 'btn', onclick: async () => { await sh('sh ' + q(SELFUPD) + ' keep'); toast(t('self.kept')); await loadAll(); render(); } }, t('self.undo')));
      actions.push(confirmBtn(t('btn.rebootDevice'), 'btn primary', () => { sh('reboot'); }));
    } else {
      if (ch !== 'release') notes.push(h('p', { class: 'note warn' }, t('upd.warn.' + ch)));
      if (mine && selfUi.failed && !selfUi.busy) notes.push(h('p', { class: 'note warn' }, t('prog.failed', { why: selfUi.failed })));
      if (sl && sl.newer && sl.zip) actions.push(confirmBtn(t('self.update', { tag: sl.tag }), 'btn primary', () => installSelfUpdate(sl)));
      else if (sl && sl.newer) actions.push(h('button', { class: 'btn primary', onclick: () => openExternal(sl.url) }, t('omk.update')));
      if (sl && sl.tag) actions.push(h('button', { class: 'btn', onclick: () => openSelfLog(sl) }, t('log.btn')));
      actions.push(h('button', { class: 'btn', disabled: selfUi.busy ? 'disabled' : null, onclick: checkSelfUpdate }, t('omk.checkUpdate')));
      if (mine && selfUi.failed && !selfUi.busy) actions.push(h('button', { class: 'btn', onclick: () => updWinOpen(true) }, t('prog.showOutput')));
    }
    // check when the WebUI opens (off unless switched on)
    const autoCb = h('input', { type: 'checkbox' });
    autoCb.checked = !!state.autoCheck;
    autoCb.addEventListener('change', async () => {
      const on = autoCb.checked;
      const r = await shSaved('mkdir -p ' + q(HOME) + ' && chmod 700 ' + q(HOME) + ' && ' + (on ? 'echo 1 > ' + q(AUTO_CHECK) : 'rm -f ' + q(AUTO_CHECK)),
        'update_autocheck', (on ? '' : '! ') + '[ -f ' + q(AUTO_CHECK) + ' ]');
      if (!r.ok) { autoCb.checked = !on; toastErr('CFG-01', t('toast.writeFailed', { err: r.err })); return; }
      state.autoCheck = on;
      toast(t(on ? 'upd.auto.onToast' : 'upd.auto.offToast'));
      if (on && !state.selfLatest) checkSelfUpdate(true);
    });
    const autoRow = h('div', { class: 'setting-row', style: 'margin-top:10px' },
      h('div', { class: 'text' }, h('span', { class: 'lbl' }, t('upd.auto.title')), h('small', {}, t('upd.auto.desc'))),
      h('label', { class: 'switch' }, autoCb, h('span', { class: 'slider' })));
    return h('div', { class: 'card keep-active', id: 'upd-card' },
      h('div', { class: 'card-title' }, t('upd.title')),
      h('div', { class: 'setting-desc' }, t('upd.desc')),
      autoRow,
      updOpts(null, 'selfmain'),
      h('div', { class: 'field', style: 'margin:10px 0' }, h('span', { class: 'lbl' }, t('upd.channel')), sel),
      h('div', { class: 'info-list' }, ...rows),
      ...notes,
      h('div', { class: 'actions' }, ...actions));
  }

  // The companion module's update note, and whether the app showing this page can open its WebUI (see crosswebui.sh).
  async function loadCross() {
    // No companion module on this phone (omk_check.sh looked): nothing to probe, so no root shell for it.
    if (state.omk && state.omk.checked && state.omk.mfr === 'missing') { state.cross = null; state.rkpOpen = ''; return; }
    const r = await shBg('sh /data/adb/modules/omk_control/crosswebui.sh probe ' + RKP.id + ' ' + q(RKP.note) + ' ' + RKP.id);
    const kv = {};
    String(r.out || '').replace(/\r/g, '').split('\n').forEach((l) => { const i = l.indexOf('='); if (i > 0) kv[l.slice(0, i)] = l.slice(i + 1); });
    const m = /:\s*(\S+)\s*\(([^)]+)\)/.exec(kv.NOTE || '');
    state.cross = kv.HOST && kv.OPEN && m && m[1] !== kv.VER ? { host: kv.HOST, open: kv.OPEN, tag: m[1], ch: m[2] } : null;
    state.rkpOpen = kv.HOST && kv.OPEN ? kv.OPEN : '';   // the Health card's "Open RKP WebUI" button
    softRender();
  }
  // RKP-Mfr-Auto-Match's boot-state patch: there (a loader that knows "sync"), its status, and the apps picked for it.
  async function loadRkpVb() {
    const r = await shBg('S=' + q(RKPVB.sh) + '; M=${S%/*}; if [ -f "$S" ] && grep -q "  sync)" "$S" && [ ! -f "$M/disable" ] && [ ! -f "$M/remove" ]; then ' +
      'echo HAVE=1; sh "$S" status 2>/dev/null; echo "@@APPS"; cat ' + q(RKPVB.apps) + ' 2>/dev/null; else echo HAVE=0; fi');
    const out = String(r.out || '').replace(/\r/g, '');
    const i = out.indexOf('@@APPS');
    const head = i >= 0 ? out.slice(0, i) : out;
    const st = {};
    head.split('\n').forEach((l) => { const m = /^RKPVB_([A-Z_]+)=(.*)$/.exec(l.trim()); if (m) st[m[1]] = m[2]; });
    state.rkpvb = { have: /^HAVE=1/m.test(head), st,
      apps: (i >= 0 ? out.slice(i + 6) : '').split('\n').map((x) => x.trim()).filter((x) => T.PKG_RE.test(x) && x !== RKPVB.duck) };
    return state.rkpvb;
  }
  // Open RKP-Mfr-Auto-Match's WebUI on one of its cards: it reads the hint as it starts, and removes it.
  async function openRkpAt(hint) {
    await sh('printf "%s\\n" ' + q(hint) + ' > ' + q(RKPVB.hint) + ' 2>/dev/null; true');
    if (!state.rkpOpen) { toast(t('rkp.openThere', { name: RKP.name })); return; }
    await openCross({ open: state.rkpOpen });
  }
  async function openCross(c) {
    const r = await sh('sh /data/adb/modules/omk_control/crosswebui.sh open ' + q(c.open) + ' ' + q(RKP.name));
    if (!/^OPENED/m.test(r.out || '')) toastErr('UPD-09', t('prompt.openFailed', { name: RKP.name }) + ' (' + String(r.out || r.err || '?').replace(/^FAILED /, '').trim() + ')');
  }
  // ---- Health card (top of Main): healthcheck.sh with HC_ROWS=1 gives one @@ROW line per test; the card shows them as
  // they come (the check runs in the background: KernelSU freezes the page while a command runs, so only short reads of
  // the output file are made), with a fix button where there is one. It runs when the WebUI opens, after each fix and on
  // Refresh. Fixes only switch modules on or off with the manager's own toggle (never Oh My Keymint off, nothing deleted);
  // they are listed in health_changes until the reboot, so the card can offer Undo and one Reboot button for all of them.
  const HC_SH = '/data/adb/modules/omk_control/healthcheck.sh', HC_OUT = HOME + '/health.rows', HC_CHANGES = HOME + '/health_changes';
  const HC_N = 13;   // the tests in healthcheck.sh
  // The StrongBox keybox row (place 5) is only drawn when there is a StrongBox keybox, and the Play Integrity update
  // guard row (place 13) only when a provider is installed: healthcheck.sh answers "sb.none" / "pg.none" for those
  // places otherwise, and nothing is shown, counted or reported for them.
  const hcHidden = (r, i) => (i === 4 && (!r || r.key === 'sb.none')) || (i === 12 && (!r || r.key === 'pg.none'));
  const hcs = { rows: [], running: false, rowBusy: 0, at: 0, changes: [], pick: null, busy: false };
  const HC_ICON = { ok: '✅', warn: '⚠️', bad: '❌', info: '➖', wait: '⏳' };
  function hcParse(txt) {
    const rows = [];
    String(txt || '').split('\n').forEach((l) => {
      if (!l.startsWith('@@ROW|')) return;
      const f = l.split('|');
      rows.push({ state: f[1], code: f[2] === '-' ? '' : f[2], key: f[3], fix: f[4] === '-' ? '' : f[4], arg: f[5] || '', text: f.slice(6).join('|') });
    });
    return rows;
  }
  // "id=name;id=name" -> [{id, name}]
  const hcList = (arg) => String(arg || '').split(';').filter(Boolean).map((x) => { const i = x.indexOf('='); return { id: x.slice(0, i), name: x.slice(i + 1) }; });
  // When the WebUI opens (and after a fix) the tests run straight through. "Refresh all" shows them one by one, half a
  // second each. only = n: just that row again (its own ↻ button).
  async function runHealth(paced, only) {
    if (hcs.running || hcs.rowBusy) return;
    const step = paced === true ? '0.5' : '0';
    if (only) return runHealthRow(only);
    hcs.running = true; hcs.pick = null;
    // what was there stays, faded, until its new result comes
    hcs.rows = hcs.rows.map((r) => Object.assign({}, r, { old: true }));
    softRender();
    await sh('rm -f ' + q(HC_OUT) + '; ( HC_ROWS=1 HC_STEP=' + step + ' sh ' + q(HC_SH) + ' > ' + q(HC_OUT) + '.tmp 2>/dev/null; echo "HC_EXIT=$?" >> ' + q(HC_OUT) +
      '.tmp; mv -f ' + q(HC_OUT) + '.tmp ' + q(HC_OUT) + ' ) </dev/null >/dev/null 2>&1 &');
    let last = '', still = 0;
    for (;;) {
      await new Promise((res) => setTimeout(res, 400));
      const r = await sh('cat ' + q(HC_OUT) + ' 2>/dev/null || cat ' + q(HC_OUT + '.tmp') + ' 2>/dev/null; echo "@@CHANGES"; cat ' + q(HC_CHANGES) + ' 2>/dev/null; true');
      const out = String(r.out || '');
      const k = out.indexOf('@@CHANGES');
      const body = out.slice(0, k);
      hcs.changes = out.slice(k + 9).split('\n').map((x) => x.trim()).filter(Boolean);
      if (body !== last) {
        last = body; still = 0;
        const fresh = hcParse(body);
        hcs.rows = fresh.concat(hcs.rows.slice(fresh.length));
        softRender();
      } else still += 1;
      if (/^HC_EXIT=/m.test(body) || still > 75) break;   // done, or nothing new for 30 s
    }
    hcs.rows = hcs.rows.filter((r) => !r.old);
    hcs.running = false; hcs.at = Date.now();
    softRender();
  }
  // one row again: short enough to run in the background and read once it is done
  async function runHealthRow(n) {
    hcs.rowBusy = n; hcs.pick = null; render();
    try {
      const r = await shBg('HC_ROWS=1 HC_STEP=0 HC_ONLY=' + n + ' sh ' + q(HC_SH) + '; echo "@@CHANGES"; cat ' + q(HC_CHANGES) + ' 2>/dev/null; true');
      const out = String(r.out || ''), k = out.indexOf('@@CHANGES');
      const row = hcParse(out.slice(0, k))[0];
      hcs.changes = out.slice(k + 9).split('\n').map((x) => x.trim()).filter(Boolean);
      if (row) { hcs.rows[n - 1] = row; hcs.at = Date.now(); }
    } finally { hcs.rowBusy = 0; render(); }
  }
  // A keybox was applied, restored or removed: RKP-Mfr-Auto-Match only reads it at boot or on its Hot Apply, so Hot Apply
  // it right away (in the background, only when it is installed and on), then check the keybox rows and RKP again.
  async function afterKeyboxChange() {
    loadKbUse();   // the Main tab's status card shows the keybox in use
    const r = await shBg('sh ' + q(HC_SH) + ' fix rkp-sync');
    if (/^FIX=ok/m.test(r.out || '')) toast(t('hc.done.rkpSync'));
    if (hcs.running) return;   // a full check is on its way anyway
    hcRows([4, 5, 11]);
  }
  // rows: the tests a fix can change; only those are checked again afterwards (one after the other).
  // msgKey: the toast instead of okKey when the fix says what it did (FIX_MSG, as {v})
  const hcRows = (rows) => rows.reduce((p, n) => p.then(() => runHealthRow(n)), Promise.resolve());
  async function hcFix(args, okKey, rows, msgKey) {
    if (hcs.busy) return;
    hcs.busy = true; render();
    try {
      const r = await sh('sh ' + q(HC_SH) + ' fix ' + args);
      const res = ((r.out || '').match(/^FIX=(.*)$/m) || [])[1] || r.err || '?';
      if (res !== 'ok') { toastErr('HC-12', t('hc.fixFailed', { why: res })); return; }
      const msg = (((r.out || '').match(/^FIX_MSG=(.*)$/m) || [])[1] || '').trim();
      toast(msgKey && msg ? t(msgKey, { v: msg }) : t(okKey), false, msgKey && msg ? 6000 : undefined);
    } finally {
      hcs.busy = false;
      bg(loadAll().then(render));   // the other cards (Main) follow in the background
      await hcRows(rows || [2, 6, 7, 11]);
    }
  }
  function goTab(id, anchor) {
    active = id; render();
    setTimeout(() => { const el = anchor && document.getElementById(anchor); if (el) el.scrollIntoView({ behavior: 'smooth', block: 'start' }); else window.scrollTo(0, 0); }, 50);
  }
  // the buttons of one row
  function hcButtons(r) {
    const b = [];
    const dis = (x) => { if (hcs.busy || teeUi.busy) x.disabled = true; return x; };
    const actionable = r.state === 'bad' || r.state === 'warn' || ['rkp-install', 'pif'].includes(r.fix);
    if (!actionable || !r.fix) return b;
    switch (r.fix) {
      case 'omk-install': b.push(dis(confirmBtn(t('hc.fix.installOmk'), 'btn small primary', () => teeRun('replace', 'tee.done.replace').then(runHealth)))); break;
      case 'omk-on': b.push(dis(confirmBtn(t('hc.fix.omkOn'), 'btn small primary', () => hcFix('omk-on', 'hc.done.on', [1, 2])))); break;
      case 'reboot': b.push(confirmBtn(t('btn.rebootNow'), 'btn small primary', () => { sh('reboot'); })); break;
      case 'keybox': b.push(h('button', { class: 'btn small primary', onclick: () => goTab('keybox') }, t('hc.fix.keybox'))); break;
      case 'tee-off': hcList(r.arg).forEach((x) => b.push(dis(confirmBtn(t('hc.fix.off', { name: x.name }), 'btn small primary', () => hcFix('tee-off ' + q(x.id), 'hc.done.off', [6]))))); break;
      case 'pif-pick': b.push(h('button', { class: 'btn small primary', onclick: () => { hcs.pick = hcs.pick ? null : { id: '' }; render(); } }, t('hc.fix.pick'))); break;
      case 'pif': b.push(h('button', { class: 'btn small', onclick: () => goTab('integrity', 'pif-card') }, t('hc.fix.pif'))); break;
      case 'updates': b.push(h('button', { class: 'btn small primary', onclick: () => goTab('settings', 'upd-card') }, t('hc.fix.updates'))); break;
      case 'rkp-install': b.push(dis(confirmBtn(t('rec.install'), 'btn small primary', () => teeRun('rkp', 'rec.done').then(() => runHealthRow(11))))); break;
      case 'rkp-apply': b.push(dis(confirmBtn(t('hc.fix.rkpApply'), 'btn small primary', () => hcFix('rkp-apply', 'hc.done.rkpApply', [11])))); break;
      case 'guard-fix': b.push(dis(confirmBtn(t('hc.fix.guard'), 'btn small primary', () => hcFix('guard-fix', 'hc.done.guard', [12])))); break;
      // the Play Integrity update guard: boot script, a repair of an update made in the manager, record, monitor
      case 'pg-deploy': b.push(dis(confirmBtn(t('hc.fix.pg'), 'btn small primary', () => hcFix('pg-deploy', 'hc.done.pg', [7, 13], 'hc.done.pgFixed')))); break;
      case 'rkp-ui': if (state.rkpOpen) b.push(h('button', { class: 'btn small primary', onclick: () => openCross({ open: state.rkpOpen }) }, t('hc.fix.rkpUi'))); break;
      // the keybox's RKP boot state is not green and RKP's kernel patch is not loaded: its kernel patch card
      case 'rkp-vb': b.push(h('button', { class: 'btn small primary', onclick: () => openRkpAt('lkm') }, t('keybox.vbOpen'))); break;
      default: break;
    }
    if (r.code) b.push(h('button', { class: 'btn small link-quiet', onclick: () => openExternal(helpUrl(r.code)) }, t('err.help', { code: r.code })));
    return b;
  }
  // Several Play Integrity providers on: pick the one to keep, the others are switched off.
  function hcPicker(r) {
    const list = hcList(r.arg);
    const choice = hcs.pick.id;
    const opts = list.map((x) => {
      const rb = h('input', { type: 'radio', name: 'pifkeep', value: x.id });
      rb.checked = choice === x.id;
      rb.addEventListener('change', () => { hcs.pick.id = x.id; render(); });
      return h('label', { class: 'hc-opt' }, rb, h('span', {}, x.name));
    });
    const keep = list.find((x) => x.id === choice);
    const go = confirmBtn(keep ? t('hc.fix.keep', { name: keep.name }) : t('hc.fix.keepPick'), 'btn small primary', () => hcFix('pif-keep ' + q(choice), 'hc.done.keep', [7]));
    if (!keep || hcs.busy) go.disabled = true;
    return h('div', { class: 'hc-pick' }, h('small', {}, t('hc.pickNote')), ...opts, h('div', { class: 'actions' }, go));
  }
  function hcReport() {
    const lines = ['OhMyKeymint-webui-addon ' + (state.selfVersion || '?') + ' health check, ' + new Date(hcs.at || Date.now()).toISOString().slice(0, 16).replace('T', ' ')];
    hcs.rows.forEach((r, i) => { if (!hcHidden(r, i)) lines.push((HC_ICON[r.state] || '?') + ' ' + t('hc.sec.' + (i + 1)) + ': ' + r.text + (r.code ? ' [' + r.code + ']' : '')); });
    return lines.join('\n');
  }
  // counts and the summary pill, shared by the Health tab, the line on Main and the tab name
  function hcSummary() {
    const rows = hcs.rows;
    const n = { ok: 0, warn: 0, bad: 0 };
    rows.forEach((r) => { if (!r.old && n[r.state] !== undefined) n[r.state] += 1; });
    const done = rows.filter((r) => !r.old).length;
    const trouble = n.warn + n.bad > 0;
    const sum = hcs.running ? t('hc.running', { n: Math.min(done, HC_N), m: HC_N }) : !rows.length ? t('hc.notRun')
      : trouble ? t('hc.sumTrouble', { w: n.warn, f: n.bad }) : t('hc.sumOk');
    return { n, trouble, sum, pill: () => h('span', { class: 'pill ' + (hcs.running ? 'info' : n.bad ? 'bad' : n.warn ? 'warn' : 'ok') }, sum) };
  }
  // Main: one line only, tap it for the Health tab
  function healthLine() {
    const s = hcSummary();
    return h('div', { class: 'card keep-active hc-line', role: 'button', tabindex: '0', onclick: () => goTab('health') },
      h('div', { class: 'card-title', style: 'margin:0' }, t('hc.title')), s.pill(), h('span', { class: 'hc-go', 'aria-hidden': 'true' }, '›'));
  }
  // Main keeps the OMK status card; the OMK tab holds its updates and the restart buttons.
  // OMK tab status: the same facts as the Main hero, as plain rows with pills (laid out like the Play Integrity card).
  function omkStatusCard() {
    const o = state.omk || {};
    const st = o.status || 'error';
    const kind = { active: 'ok', restart: 'info', inactive: 'info', missing: 'warn', error: 'bad' }[st] || 'info';
    const pend = st === 'restart';
    const row = (name, sub, cls, text) => h('div', { class: 'rec-row', style: 'padding:6px 0' },
      h('div', { class: 'rec-text' }, h('div', { style: 'font-weight:600' }, name), sub ? h('small', {}, sub) : null),
      h('span', { class: 'pill ' + cls }, text));
    const rows = [row('Oh My Keymint', [o.version, o.author].filter(Boolean).join(' · '), kind, (OMK_EMOJI[st] || OMK_EMOJI.error) + ' ' + t('omk.st.' + st))];
    if (st !== 'missing') {
      rows.push(pend ? row(t('omk.row.daemon'), '', 'info', '🔄 ' + t('omk.pending'))
        : row(t('omk.row.daemon'), '', o.running ? 'ok' : 'bad', o.running ? '✅ ' + t('omk.yes') : '❌ ' + t('omk.no')));
      rows.push(pend ? row(t('omk.row.config'), '', 'info', '🔄 ' + t('omk.pending'))
        : row(t('omk.row.config'), '', state.cfgOk ? 'ok' : 'bad', state.cfgOk ? '✅ ' + t('omk.yes') : '❌ ' + t('omk.no')));
    }
    return h('div', { class: 'card' }, h('div', { class: 'card-title' }, t('omk.statusTitle')), ...rows,
      h('div', { class: 'actions' }, h('button', { class: 'btn', onclick: async () => { state.kbUse = undefined; await loadAll(); await refreshManagerStatus(); render(); toast(t('omk.refreshed')); } }, t('omk.refresh'))));
  }
  function omkRestartCard() {
    return h('div', { class: 'card' },
      h('div', { class: 'card-title' }, t('tools.restart')),
      h('p', { class: 'note' }, t('omk.restartNote')),
      h('div', { class: 'actions', style: 'margin-top:0' },
        h('button', { class: 'btn', onclick: () => restart('keymint') }, t('btn.keymint')),
        h('button', { class: 'btn', onclick: () => restart('injector') }, t('btn.injector')),
        h('button', { class: 'btn', onclick: () => restart('all') }, t('btn.both'))),
      h('p', { class: 'note', style: 'margin-top:10px' }, t('tools.rebootNote')),
      h('div', { class: 'actions', style: 'margin-top:0' }, confirmBtn(t('btn.rebootDevice'), 'btn', () => { sh('reboot'); })));
  }
  function tabOmk() {
    const st = state.omk && state.omk.status;
    const live = st && st !== 'missing' && st !== 'restart';
    const present = st && st !== 'missing';
    return h('div', {}, omkStatusCard(),
      present ? omkUpdateCard() : h('div', { class: 'card' }, h('p', { class: 'note' }, t('omk.tabMissing')),
        h('div', { class: 'actions' }, h('button', { class: 'btn primary', onclick: () => goTab('main') }, t('omk.toMain')))),
      live ? omkRestartCard() : null);
  }
  function tabHealth() {
    const s = hcSummary();
    return h('div', {}, h('div', { class: 'page-title' }, t('hc.page')), h('p', { class: 'note' }, t('hc.desc')), healthCard(s));
  }

  // "Check integrity": 1) open an installed checker app (the first found below), 2) none: Play Store at Play Integrity
  // API Checker, 3) no Play Store: that page in the browser, 4) nothing opens: how to use Play Store's own check, with the
  // link to copy. Optionally restarts Play Store and the Play Integrity process first, so the answer is a fresh one.
  const CHECKERS = [
    ['gr.nikolasspyr.integritycheck', 'Play Integrity API Checker'],
    ['com.henrikherzig.playintegritychecker', 'Play Integrity Checker'],
    ['krypton.tbsafetychecker', 'TB Checker'],
    ['io.github.vvb2060.keyattestation', 'Key Attestation'],
  ];
  const CHECKER_STORE_ID = 'gr.nikolasspyr.integritycheck';
  const CHECKER_WEB = 'https://play.google.com/store/apps/details?id=' + CHECKER_STORE_ID;
  const ic = { fresh: true, busy: false, fallback: false };
  function integrityCheckCard() {
    const fresh = h('input', { type: 'checkbox' });
    fresh.checked = ic.fresh;
    fresh.addEventListener('change', () => { ic.fresh = fresh.checked; });
    const go = h('button', { class: 'btn primary', disabled: ic.busy ? 'disabled' : null, onclick: () => runIntegrityCheck() }, ic.busy ? t('tee.working') : t('integ.btn'));
    return h('div', { class: 'card keep-active', id: 'integ-card' },
      h('div', { class: 'pi-check' }, h('div', { class: 'pi-check-text' }, h('div', { class: 'card-title' }, t('integ.title')), h('small', {}, t('integ.desc'))), go),
      h('label', { class: 'sb-warn-ack plain pi-fresh' }, fresh, h('span', {}, t('integ.fresh'))),
      ic.fallback ? h('div', { class: 'note warn' }, h('p', {}, t('integ.none')),
        h('div', { class: 'actions' }, h('button', { class: 'btn small', onclick: async () => toast(t(await copyText(CHECKER_WEB) ? 'integ.copied' : 'hc.copyFailed')) }, t('integ.copy')))) : null);
  }
  async function runIntegrityCheck() {
    if (ic.busy) return;
    ic.busy = true; ic.fallback = false; render();
    try {
      // which of them are installed: one package-manager call for all (a "pm path" each was a Java process each)
      const pk = CHECKERS.map((c) => c[0]).concat('com.android.vending');
      const r = await sh('pm list packages 2>/dev/null; true');
      const all = new Set(String(r.out || '').split('\n').map((l) => l.trim().replace(/^package:/, '')));
      const has = pk.filter((p) => all.has(p));
      if (ic.fresh) await sh('am force-stop com.android.vending >/dev/null 2>&1; killall com.google.android.gms.unstable >/dev/null 2>&1 || pkill -f com.google.android.gms.unstable >/dev/null 2>&1; true');
      const app = CHECKERS.find((c) => has.includes(c[0]));
      if (app) {
        // the app's launcher activity, or monkey as a fallback (both only start the app)
        const o = await sh('A=$(cmd package resolve-activity --brief -c android.intent.category.LAUNCHER ' + q(app[0]) + ' 2>/dev/null | tail -n 1); ' +
          'case "$A" in */*) am start -n "$A" >/dev/null 2>&1 && echo OPENED ;; esac; true');
        let opened = /OPENED/.test(o.out || '');
        if (!opened) opened = /Events injected: 1/.test((await sh('monkey -p ' + q(app[0]) + ' -c android.intent.category.LAUNCHER 1 2>&1')).out || '');
        if (opened) { toast(t('integ.opening', { name: app[1] })); return; }
      }
      if (has.includes('com.android.vending')) {
        const o = await sh('am start -a android.intent.action.VIEW -d ' + q('market://details?id=' + CHECKER_STORE_ID) + ' -p com.android.vending >/dev/null 2>&1 && echo OPENED; true');
        if (/OPENED/.test(o.out || '')) { toast(t('integ.store')); return; }
      }
      const w = await sh('am start -a android.intent.action.VIEW -d ' + q(CHECKER_WEB) + ' >/dev/null 2>&1 && echo OPENED; true');
      if (/OPENED/.test(w.out || '')) { toast(t('integ.web')); return; }
      ic.fallback = true;
    } finally { ic.busy = false; render(); }
  }
  function healthCard(s) {
    const rows = hcs.rows;
    const ago = hcs.at && !hcs.running ? h('small', { class: 'hc-ago' }, t('hc.ago', { t: new Date(hcs.at).toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' }) })) : null;
    const head = h('div', { class: 'hc-head' }, h('div', { class: 'card-title', style: 'margin:0' }, t('hc.title')), s.pill());
    const refresh = h('button', { class: 'btn small', onclick: () => runHealth(true) }, hcs.running ? t('hc.checking') : '↻ ' + t('hc.refresh'));
    if (hcs.running || hcs.rowBusy) refresh.disabled = true;
    const body = [];
    {
      // placeholders for the tests that have not answered yet (first run)
      const shown = rows.length ? rows : [];
      const list = h('div', { class: 'hc-table' });
      for (let i = 0; i < Math.max(shown.length, hcs.running ? HC_N : 0); i++) {
        const r = shown[i];
        if (hcHidden(r, i)) continue;
        const st = !r || (r.old && hcs.running) ? 'wait' : r.state;
        const text = r ? t('hc.r.' + r.key, { v: r.arg.includes('=') ? hcList(r.arg).map((x) => x.name).join(', ') : r.arg, n: hcList(r.arg).length }) : '';
        list.appendChild(h('div', { class: 'hc-row ' + st + (r && r.old ? ' old' : '') },
          h('span', { class: 'hc-ic', 'aria-hidden': 'true' }, HC_ICON[st]),
          h('div', { class: 'hc-txt' }, h('div', { class: 'hc-sec' }, h('span', {}, t('hc.sec.' + (i + 1))),
            r && !r.old && !hcs.running ? (() => {
              const b = h('button', { class: 'hc-re', title: t('hc.refreshRow'), 'aria-label': t('hc.refreshRow'), onclick: () => runHealth(false, i + 1) }, hcs.rowBusy === i + 1 ? '⏳' : '↻');
              if (hcs.rowBusy) b.disabled = true;
              return b;
            })() : null),
            r ? h('small', {}, text.startsWith('hc.r.') ? r.text : text) : null,
            r && !r.old && r.fix === 'pif-pick' && hcs.pick ? hcPicker(r) : null,
            r && !r.old ? (() => { const b = hcButtons(r); return b.length ? h('div', { class: 'hc-btns' }, ...b) : null; })() : null)));
      }
      body.push(list);
      const offs = hcs.changes.filter((c) => c.startsWith('off ')).length;
      if (hcs.changes.length) {
        body.push(h('div', { class: 'hc-reboot' }, h('span', {}, t('hc.changes', { n: hcs.changes.length })),
          h('div', { class: 'hc-btns' },
            offs ? confirmBtn(t('hc.undo'), 'btn small', () => hcFix('undo', 'hc.done.undo', [6, 7])) : null,
            confirmBtn(t('btn.rebootNow'), 'btn small primary', () => { sh('reboot'); }))));
      }
      body.push(h('div', { class: 'actions' }, refresh, rows.length && !hcs.running ? h('button', { class: 'btn small', onclick: async () => {
        toast(t(await copyText(hcReport()) ? 'hc.copied' : 'hc.copyFailed'));
      } }, t('hc.copy')) : null, ago));
    }
    return h('div', { class: 'card keep-active hc-card' }, head, ...body);
  }
  // "Later": the update is not shown on Main again until a newer one comes (the Settings card still offers it).
  async function putOff(key) {
    state.later = (state.later || []).filter((x) => x.split('|').slice(0, -1).join('|') !== key.split('|').slice(0, -1).join('|')).concat(key);
    const want = state.later.join('\n');
    const w = await confirmed(await sh('mkdir -p ' + q(HOME) + "; printf '%s\\n' " + state.later.map(q).join(' ') + ' > ' + q(UPD_LATER)),
      'update_later', () => fileIs(UPD_LATER, want));
    if (!w.ok) toastErr('CFG-01', t('toast.writeFailed', { err: w.err }));
    render();
  }
  // Update prompts at the top of Main: this WebUI (when the check found one for your channel) and Oh My Keymint.
  function updatePrompts() {
    const out = [];
    const CH = { release: 'Release', pre: 'Pre-release', canary: 'Canary' };
    const ch = updChannel(), sl = state.selfLatest && state.selfLatest[ch];
    const card = (title, onUpdate, news, key) => h('div', { class: 'card upd-prompt keep-active' },
      h('div', { class: 'upd-prompt-title' }, title),
      h('div', { class: 'actions' },
        confirmBtn(t('prompt.update'), 'btn primary', onUpdate),
        h('button', { class: 'btn', onclick: () => putOff(key) }, t('prompt.later')),
        h('button', { class: 'btn link-quiet', onclick: news }, t('prompt.news'))));
    if (flagOn('selfmain') && sl && sl.newer && sl.zip && !selfUi.busy && !(selfUi.updated && (selfUi.kind || 'self') === 'self')) {
      const key = 'self|' + ch + '|' + sl.tag;
      if (!(state.later || []).includes(key)) out.push(card(t('prompt.self', { tag: sl.tag, ch: CH[ch] }), () => installSelfUpdate(sl), () => openSelfLog(sl), key));
    }
    const ol = state.latest;
    if (flagOn('omkmain') && ol && ol.newer && ol.zip && !selfUi.busy && !(selfUi.kind === 'omk' && selfUi.updated)) {
      const key = 'omk|' + ol.tag;
      if (!(state.later || []).includes(key)) out.push(card(t('prompt.omk', { tag: ol.tag }), () => omkGo(ol), () => openOmkLog(ol), key));
    }
    // the Play Integrity provider, on its own channel (only when "Show updates on Main" is on in its updater)
    const pmods = (state.pif && state.pif.mods) || [];
    if (flagOn('pifmain') && !selfUi.busy) {
      const pch = pifChannel();
      pmods.forEach((m) => {
        const lt = ((state.pifUpd || {})[m.variant] || {})[pch];
        if (!lt || !lt.tag || !lt.zip || (selfUi.kind === 'pif' && selfUi.updated && selfUi.variant === m.variant)) return;
        const a = pifAct(m, pch, lt);
        if (a !== 'update' && a !== 'switch') return;
        // a build that would take the place of another installed provider is only offered in the Play Integrity tab,
        // where that is said first
        if (pifTakes(pmods, m.variant, pch, lt.tag, m)) return;
        const key = 'pif|' + m.variant + '|' + lt.tag;
        if ((state.later || []).includes(key)) return;
        out.push(card(t('prompt.pif', { name: t('pif.v.' + m.variant), tag: lt.tag }), () => pifGo(Object.assign({ variant: m.variant, id: m.id }, lt), pch, pmods),
          () => openPifLog(m.variant, pch, lt), key));
      });
    }
    const c = state.cross;
    if (c) {
      const key = 'x|' + RKP.id + '|' + c.tag;
      if (!(state.later || []).includes(key)) {
        out.push(h('div', { class: 'card upd-prompt keep-active' },
          h('div', { class: 'upd-prompt-title' }, t('prompt.cross', { name: RKP.name, tag: c.tag, ch: c.ch })),
          h('p', { class: 'note' }, t('prompt.crossHint')),
          h('div', { class: 'actions' },
            h('button', { class: 'btn primary', onclick: () => openCross(c) }, t('prompt.open')),
            h('button', { class: 'btn', onclick: () => putOff(key) }, t('prompt.later')),
            h('button', { class: 'btn link-quiet', onclick: () => openExternal(RKP.repo + '/releases/tag/' + encodeURIComponent(c.tag)) }, t('prompt.news')))));
      }
    }
    return out;
  }
  // Key retirement (config.toml [main] retire_stale_keybox_bound_keys): switched on, a keybox change deletes app keys
  // and signs apps out. So it lives where nobody passes by: the last card of the Settings tab, folded shut, and it
  // cannot be switched on by a stray tap: the tick comes first. Switching it off needs no tick. Saved at once.
  // The Keybox tab only says so while it is on.
  let retireOpen = false;
  function retireCard() {
    if (!state.cfgOk) return null;
    const cur = T.getBool(state.cfg, 'main', RETIRE);
    if (cur === null) return null;
    const sw = h('input', { type: 'checkbox', 'aria-label': t('field.retire') });
    sw.checked = cur;
    const swBox = h('label', { class: 'switch' }, sw, h('span', { class: 'slider' }));
    const ack = h('input', { type: 'checkbox', id: 'retireAck' });
    const lock = () => { sw.disabled = !cur && !ack.checked; swBox.classList.toggle('off-locked', sw.disabled); };
    ack.addEventListener('change', lock);
    lock();
    sw.addEventListener('change', async () => {
      const want = sw.checked;
      sw.disabled = true; ack.disabled = true;
      const fresh = await shParts([['cfg', 'cat ' + q(CFG)]]);
      if (fresh.cfg && fresh.cfg.ok && fresh.cfg.out.trim()) state.cfg = fresh.cfg.out;
      if (T.getBool(state.cfg, 'main', RETIRE) === null) { render(); return; }
      const next = T.set(state.cfg, 'main', RETIRE, want ? 'true' : 'false');
      const r = await writeFile(CFG, next);
      if (!r.ok) { toastErr('CFG-01', t('toast.writeFailed', { err: errOf(r) })); render(); return; }
      state.cfg = next;
      // from here on the setting is the user's own for this OMK install: the first fix never touches it again
      await sh('sh ' + q(KEEPKEYS) + ' mine');
      if (await restart('keymint', true)) toast(t('toast.savedRestarted', { n: 1 })); else toast(t('toast.saved', { n: 1 }));
      render();
    });
    const fold = h('details', { class: 'grp' }, h('summary', {}, t('retire.title')),
      h('div', { class: 'grp-body' },
        h('p', { class: cur ? 'note warn' : 'note' }, t(cur ? 'retire.on' : 'retire.off')),
        cur ? null : h('label', { class: 'sb-warn-ack' }, ack, h('span', {}, t('retire.ack'))),
        h('div', { class: 'setting-row' },
          h('div', { class: 'text' }, h('div', { class: 'setting-title' }, t('field.retire')), h('small', {}, t('retire.once'))),
          swBox)));
    fold.open = retireOpen;                      // stays as the user left it across the redraw after a change
    fold.addEventListener('toggle', () => { retireOpen = fold.open; });
    return h('div', { class: 'card' }, fold);
  }
  function tabMain() {
    return h('div', {}, ...updatePrompts(), conflictCard(), healthLine(), omkCard(), conflictLocked() ? null : teeCard(), pifCard(), linkCard(), recommendedCard(),
      h('div', { class: 'card' }, h('p', { class: 'note' }, t('main.note')), buildForm(MAIN, restartKeymintBtn())));
  }
  function tabTrust() {
    return h('div', { class: 'card' }, h('p', { class: 'note' }, t('trust.note')), buildForm(TRUST, restartKeymintBtn()));
  }
  function tabDevice() {
    return h('div', { class: 'card' }, h('p', { class: 'note' }, t('device.note')), buildForm(DEVICE, restartKeymintBtn()));
  }
  function tabFilter() {
    const adv = h('details', {}, h('summary', {}, t('filter.intercept')),
      h('p', { class: 'note warn' }, t('filter.interceptWarn')), buildForm(INTERCEPT));
    return h('div', {},
      h('div', { class: 'card' }, h('p', { class: 'note' }, t('filter.note')), buildForm(FILTER, restartInjectorBtn())),
      h('div', { class: 'card' }, adv));
  }

  // ---------- keybox ----------
  // Like TEESimulator: a local library of named keybox files. Import one (file, paste, AOSP, URL, repository page),
  // inspect it, then use it for TEE and/or StrongBox. OMK reads keybox.xml (TEE) and the optional
  // keybox_strongbox.xml; StrongBox follows TEE while that file is absent. Applying copies the stored file byte for byte,
  // so the keybox in use is recognised by its sha256.
  const KB_LIB = HOME + '/keyboxes';
  const KB_LIB_SB = HOME + '/keyboxes_strongbox';
  const KB_SET = HOME + '/keybox_settings.json';   // {auto: bool, limit: n}: the library clean-up
  const KB_DAY = 86400000, KB_MAX_AGE_DAYS = 30;
  // A saved keybox that has expired and is not in use is removed this many days after it expired, or after it was
  // last in use when that is later (Keybox tab, "Remove expired keyboxes").
  const KB_EXPIRED_KEEP_DAYS = 2;
  const KB_SRC_FILE = HOME + '/keybox_sources.json';
  const KB_SLOTS = [
    { id: 'tee', path: KB_TEE, titleKey: 'keybox.tee' },
    { id: 'sb', path: KB_SB, titleKey: 'keybox.sb' },
  ];
  const REPO_KB_URL = 'https://keybox.kowx712.cc';
  const ADDON_KB_URL = 'https://raw.githubusercontent.com/KOWX712/Tricky-Addon-Update-Target-List/keybox/.extra';
  const KB_NAME_RE = /^[A-Za-z0-9._-]+\.xml$/;

  // Coerce any text to a safe *.xml basename, or null.
  function kbSafeName(raw) {
    let n = String(raw == null ? '' : raw).trim().split(/[\/\\]/).pop();
    if (!n) return null;
    n = n.replace(/\.xml$/i, '').replace(/[^A-Za-z0-9._-]/g, '_').replace(/\.{2,}/g, '.') + '.xml';
    return KB_NAME_RE.test(n) ? n : null;
  }

  const utf8 = (bin) => { try { return decodeURIComponent(escape(bin)); } catch (e) { return bin; } };
  function kbDecode(text, mode) {
    const clean = text.replace(/\s+/g, '');
    if (mode === 'base64') return utf8(atob(clean));
    if (mode === 'hexb64') {
      if (!/^([0-9a-fA-F]{2})+$/.test(clean)) throw new Error('hex');
      let b = '';
      for (let i = 0; i < clean.length; i += 2) b += String.fromCharCode(parseInt(clean.substr(i, 2), 16));
      return utf8(atob(b.replace(/\s+/g, '')));
    }
    return text;
  }
  // Plain XML, base64, or hex of base64 (Tricky Addon's format): no setting to get wrong.
  function kbAutoDecode(text) {
    for (const mode of ['none', 'base64', 'hexb64']) {
      try { const x = kbDecode(text, mode); if (/<AndroidAttestation[\s>]/.test(x)) return x; } catch (e) { /* try the next */ }
    }
    throw new Error(t('keybox.badXml'));
  }

  // Parse, require the keybox structure, drop comments and re-serialize. Throws when it is not a keybox.
  function kbNormalize(text) {
    const doc = new DOMParser().parseFromString(text.trim(), 'text/xml');
    if (doc.querySelector('parsererror') || !doc.documentElement || doc.documentElement.nodeName !== 'AndroidAttestation' || !doc.querySelector('Keybox')) throw new Error(t('keybox.badXml'));
    const walker = doc.createTreeWalker(doc, NodeFilter.SHOW_COMMENT);
    const comments = [];
    while (walker.nextNode()) comments.push(walker.currentNode);
    comments.forEach((n) => n.parentNode.removeChild(n));
    return '<?xml version="1.0"?>\n' + new XMLSerializer().serializeToString(doc.documentElement) + '\n';
  }

  let kbFetchVia = '';   // 'page' or 'shell': how the last kbFetch got its answer (for the developer log)
  async function kbFetch(url) {
    if (!/^https:\/\//i.test(url)) throw new Error(t('keybox.httpsOnly'));
    try {
      const r = await fetch(url, { cache: 'no-store' });
      if (!r.ok) throw new Error('HTTP ' + r.status);
      const txt = await r.text();
      kbFetchVia = 'page';
      return txt;
    } catch (e) {
      // The page could not read it (a host that refuses cross-origin reads, such as Google's revocation list). Stock
      // Android has no curl, so the shell side uses the module's own downloader first - bin/dl.jar on app_process,
      // which rides the phone's HTTPS stack and its certificate checks - and curl only where a ROM ships one.
      const out = '/data/local/tmp/omk_kbfetch_' + Date.now().toString(36) + Math.random().toString(36).slice(2, 6);
      const r = await shBg('O=' + q(out) + '; rm -f "$O"; CLASSPATH=' + q(DL_JAR) +
        ' /system/bin/app_process /system/bin najip.dl.Main ' + q(url) + ' "$O" ' + q('*/*') + ' >/dev/null 2>&1; ' +
        '[ -s "$O" ] || { command -v curl >/dev/null 2>&1 && curl -fsSL --connect-timeout 10 -o "$O" ' + q(url) + ' 2>/dev/null; }; ' +
        'cat "$O" 2>/dev/null; rm -f "$O"');
      if (r.ok && r.out.trim()) { kbFetchVia = 'shell'; return r.out; }
      throw new Error(t('keybox.fetchFailed', { err: String((e && e.message) || e) }));
    }
  }

  // ---- inspect: a small DER reader for the certificate dates and serials (no network, no libraries)
  function derTLV(b, p) {
    const tag = b[p]; let len = b[p + 1], o = p + 2;
    if (len & 0x80) { const n = len & 0x7f; len = 0; for (let i = 0; i < n; i++) len = len * 256 + b[o + i]; o += n; }
    return { tag, start: o, end: o + len };
  }
  function derKids(b, t0) { const out = []; let p = t0.start; while (p < t0.end) { const c = derTLV(b, p); out.push(c); p = c.end; } return out; }
  function derTime(b, tlv) {
    const s = String.fromCharCode.apply(null, Array.from(b.slice(tlv.start, tlv.end)));
    const m = tlv.tag === 0x17 ? /^(\d\d)(\d\d)(\d\d)(\d\d)(\d\d)(\d\d)?Z$/.exec(s) : /^(\d{4})(\d\d)(\d\d)(\d\d)(\d\d)(\d\d)?Z$/.exec(s);
    if (!m) return null;
    const yr = tlv.tag === 0x17 ? (parseInt(m[1], 10) >= 50 ? 1900 : 2000) + parseInt(m[1], 10) : parseInt(m[1], 10);
    return Date.UTC(yr, parseInt(m[2], 10) - 1, parseInt(m[3], 10), parseInt(m[4], 10), parseInt(m[5], 10), parseInt(m[6] || '0', 10));
  }
  function kbCert(pem) {
    try {
      const bin = atob(pem.replace(/-----[A-Z ]+-----/g, '').replace(/\s+/g, ''));
      const b = new Uint8Array(bin.length);
      for (let i = 0; i < bin.length; i++) b[i] = bin.charCodeAt(i);
      const tbs = derKids(b, derTLV(b, 0))[0];
      const k = derKids(b, tbs);
      const i = k[0].tag === 0xa0 ? 1 : 0;
      const serial = Array.from(b.slice(k[i].start, k[i].end)).map((x) => ('0' + x.toString(16)).slice(-2)).join('');
      const v = derKids(b, k[i + 3]);
      const notAfter = derTime(b, v[1]);
      return notAfter === null ? null : { serial, notBefore: derTime(b, v[0]), notAfter, rkp: derHas(b, RKP_OID), vb: rkpVbState(b) };
    } catch (e) { return null; }
  }
  // A certificate from Remote Key Provisioning carries the extension 1.3.6.1.4.1.11129.2.1.30 (the same mark
  // RKP-Mfr-Auto-Match looks for). Such keys live for days or weeks, a factory keybox for years, so the two are
  // warned about on different scales (kbLeft).
  const RKP_OID = [0x06, 0x0a, 0x2b, 0x06, 0x01, 0x04, 0x01, 0xd6, 0x79, 0x02, 0x01, 0x1e];
  // map[8] of that extension: the Verified Boot state the key was provisioned with ("green", "orange", ...), signed in
  // by Google's RKP server; Duck Detector warns about anything but green. The value is a CBOR map: its definite-length
  // items are walked as RKP-Mfr-Auto-Match does, and '' comes back when there is no key 8 or it cannot be read.
  function rkpVbState(b) {
    outer: for (let i = 0; i + RKP_OID.length <= b.length; i++) {
      for (let j = 0; j < RKP_OID.length; j++) if (b[i + j] !== RKP_OID[j]) continue outer;
      let p = i + RKP_OID.length;
      if (b[p] === 0x01) p = derTLV(b, p).end;              // "critical", when present
      if (b[p] !== 0x04) return '';
      const os = derTLV(b, p);
      return cborVb(b, os.start, Math.min(os.end, b.length));
    }
    return '';
  }
  function cborHead(b, p, end) {                            // { major, arg, next } or null
    if (p >= end) return null;
    const ai = b[p] & 31, n = ai < 24 ? 0 : ai === 24 ? 1 : ai === 25 ? 2 : ai === 26 ? 4 : ai === 27 ? 8 : -1;
    if (n < 0 || p + 1 + n > end) return null;              // indefinite or reserved: not measured
    let arg = n ? 0 : ai;
    for (let k = 0; k < n; k++) arg = arg * 256 + b[p + 1 + k];
    return { major: b[p] >> 5, arg, next: p + 1 + n };
  }
  function cborSkip(b, p, end, depth) {                     // the position after one item, or -1
    const hd = cborHead(b, p, end);
    if (!hd || depth > 16) return -1;
    if (hd.major === 2 || hd.major === 3) return hd.next + hd.arg <= end ? hd.next + hd.arg : -1;
    if (hd.major === 4 || hd.major === 5) {
      let q = hd.next;
      for (let k = 0; k < (hd.major === 5 ? hd.arg * 2 : hd.arg); k++) { q = cborSkip(b, q, end, depth + 1); if (q < 0) return -1; }
      return q;
    }
    if (hd.major === 6) return cborSkip(b, hd.next, end, depth + 1);
    return hd.next;                                         // integers, simple values, floats
  }
  function cborVb(b, p, end) {
    const m = cborHead(b, p, end);
    if (!m || m.major !== 5) return '';
    let q = m.next;
    for (let k = 0; k < m.arg; k++) {
      const key = cborHead(b, q, end), val = cborSkip(b, q, end, 0);
      if (!key || val < 0) return '';
      if (key.major === 0 && key.arg === 8) {
        const v = cborHead(b, val, end);
        if (!v || v.major !== 3 || v.next + v.arg > end) return '';
        return String.fromCharCode.apply(null, Array.from(b.slice(v.next, v.next + v.arg))).toLowerCase();
      }
      q = cborSkip(b, val, end, 0);
      if (q < 0) return '';
    }
    return '';
  }
  function derHas(b, pat) {
    outer: for (let i = 0; i + pat.length <= b.length; i++) {
      for (let j = 0; j < pat.length; j++) if (b[i + j] !== pat[j]) continue outer;
      return true;
    }
    return false;
  }
  // How long a keybox is still good, counted in calendar days of the phone's own time zone (0 = it expires today,
  // 1 = tomorrow), and how loud to be about it:
  //   factory keybox  yellow from 30 days left, red from 15
  //   RKP keybox      yellow under 5 days left, red under 2
  // The last two days (today, tomorrow) are red for both.
  function kbLeft(info, now) {
    const ms = info.until - now;
    const a = new Date(now); a.setHours(0, 0, 0, 0);
    const z = new Date(info.until); z.setHours(0, 0, 0, 0);
    const days = Math.round((z.getTime() - a.getTime()) / KB_DAY);
    let level = '';
    if (ms <= 0) level = 'bad';
    else if (info.rkp) level = ms < 2 * KB_DAY ? 'bad' : ms < 5 * KB_DAY ? 'warn' : '';
    else level = days <= 15 ? 'bad' : days <= 30 ? 'warn' : '';
    if (ms > 0 && days <= 1) level = 'bad';
    return { ms, days, level };
  }
  const fmtDayLocal = (ms) => { const d = new Date(ms); const p = (n) => ('0' + n).slice(-2); return d.getFullYear() + '-' + p(d.getMonth() + 1) + '-' + p(d.getDate()); };
  const fmtDay = (ms) => new Date(ms).toISOString().slice(0, 10);
  function kbInspect(xml) {
    const out = { deviceId: '', keys: [], serials: [], verdict: 'unreadable', until: null, rkp: false, vb: '' };
    let doc;
    try { doc = new DOMParser().parseFromString(xml, 'text/xml'); } catch (e) { return out; }
    if (doc.querySelector('parsererror')) return out;
    const kb = doc.querySelector('Keybox');
    out.deviceId = kb ? (kb.getAttribute('DeviceID') || '') : '';
    let incomplete = false, unreadable = false, earliest = null;
    doc.querySelectorAll('Key').forEach((k) => {
      const certs = Array.from(k.querySelectorAll('Certificate')).map((c) => kbCert(c.textContent));
      const hasPriv = !!(k.querySelector('PrivateKey') && k.querySelector('PrivateKey').textContent.trim());
      if (!certs.length || !hasPriv) incomplete = true;
      if (certs.some((c) => !c)) unreadable = true;
      certs.filter(Boolean).forEach((c) => { if (earliest === null || c.notAfter < earliest) earliest = c.notAfter; if (c.rkp) out.rkp = true; if (c.vb && !out.vb) out.vb = c.vb; if (c.serial) out.serials.push(c.serial); });
      out.keys.push({ algorithm: k.getAttribute('algorithm') || '?', certs: certs.length, hasPriv, leaf: certs[0] || null });
    });
    out.until = earliest;
    if (!out.keys.length || unreadable || earliest === null) out.verdict = 'unreadable';
    else if (earliest < Date.now()) out.verdict = 'expired';
    else if (incomplete) out.verdict = 'incomplete';
    else out.verdict = 'valid';
    return out;
  }

  // Google's attestation revocation list (the official CRL). A keybox is revoked when any of its certificate serials is
  // listed REVOKED. Fetched once and cached on state.crl (undefined = not tried, null = could not reach it, object =
  // ready). When it cannot be reached we simply do not claim a revocation status either way.
  const CRL_URL = 'https://android.googleapis.com/attestation/status';
  const normSerial = (s) => String(s || '').toLowerCase().replace(/^0+/, '') || '0';
  async function kbCrl() {
    if (state.crl !== undefined) return state.crl;
    state.crl = null;
    try {
      const j = JSON.parse(await kbFetch(CRL_URL));
      const set = {};
      Object.keys(j.entries || {}).forEach((k) => { set[normSerial(k)] = (j.entries[k] && j.entries[k].status) || 'REVOKED'; });
      state.crl = set;
    } catch (e) { state.crl = null; }
    try { shBg('sh ' + q(DBG_SH) + ' log crl ' + q(state.crl ? ('ok entries=' + Object.keys(state.crl).length) : 'unavailable') + ' >/dev/null 2>&1; true'); } catch (e) { /* best effort */ }
    return state.crl;
  }
  // true = a serial is revoked, false = none are (the CRL was read), null = CRL unavailable so revocation is unknown.
  function kbRevoked(info, crl) {
    if (!crl || !info || !info.serials || !info.serials.length) return null;
    return info.serials.some((s) => crl[normSerial(s)] === 'REVOKED');
  }
  // The community repo (kowx712) is the primary revocation source: it only lists keyboxes that are currently valid, and
  // drops revoked ones, so a keybox found in a cached repo list is not revoked - no Google lookup needed. It has no cert
  // serial, so we match on what it carries: soonest expiry, the RKP flag and the certificate count.
  function repoEntryMatches(entry, info) {
    if (!entry || !info) return false;
    if (!info.until || String(entry.nearest_expiry || '').slice(0, 10) !== new Date(info.until).toISOString().slice(0, 10)) return false;
    if (!!entry.is_rkp !== !!info.rkp) return false;
    if (entry.cert_count != null && Number(entry.cert_count) !== (info.keys || []).reduce((s, k) => s + (k.certs || 0), 0)) return false;
    return true;
  }
  function repoHasValid(info) {
    const rk = state.repoKb;
    if (!rk || !info) return false;
    return Object.keys(rk).some((k) => Array.isArray(rk[k]) && rk[k].some((e) => repoEntryMatches(e, info)));
  }

  // StrongBox keybox notice (Keybox tab, right above the StrongBox section). Only on a phone that has StrongBox.
  // Red until "I understand." is ticked and Dismiss is pressed (remembered in a file); after that it stays as a shorter
  // yellow reminder that keeps the tick. In both states the StrongBox file picker and link import stay greyed out
  // until the tick is ticked (every time the tab is opened); onGate(bool) tells the section whether it may be used.
  function sbWarnCard(onGate) {
    const box = h('div');
    let ticked = false;
    onGate(false);
    sh('sb=0; case "$(pm has-feature android.hardware.strongbox_keystore 2>/dev/null || cmd package has-feature android.hardware.strongbox_keystore 2>/dev/null)" in *true*) sb=1;; esac; ' +
      '[ "$sb" = 0 ] && ls /vendor/etc/permissions /system/etc/permissions /odm/etc/permissions 2>/dev/null | grep -qi strongbox && sb=1; ' +
      'ack=0; [ -f ' + q(SB_ACK) + ' ] && ack=1; echo "SB=$sb ACK=$ack"').then((r) => {
      if (!/SB=1/.test(r.out)) { onGate(true); return; }   // no StrongBox on this phone: nothing to confirm
      const draw = (acked) => {
        box.textContent = '';
        const cb = h('input', { type: 'checkbox', id: 'sbwAck' });
        cb.checked = ticked;
        const btn = acked ? null : h('button', { class: 'btn', id: 'sbwDismiss', onclick: async () => {
          if (!cb.checked) return;
          const w = await shSaved('mkdir -p ' + q(HOME) + ' && touch ' + q(SB_ACK), 'strongbox_ack', '[ -f ' + q(SB_ACK) + ' ]');
          if (w.ok) draw(true); else toastErr('CFG-01', t('toast.writeFailed', { err: w.err }));
        } }, t('sbw.dismiss'));
        if (btn) btn.disabled = !ticked;
        cb.addEventListener('change', () => { ticked = cb.checked; if (btn) btn.disabled = !ticked; onGate(ticked); });
        const ackRow = h('div', {}, h('label', { class: 'sb-warn-ack' }, cb, h('span', {}, t('sbw.ack'))), h('p', { class: 'dim small-label' }, t('sbw.gate')));
        if (acked) {
          box.appendChild(h('div', { class: 'card sb-warn warn', role: 'note' },
            h('div', { class: 'sb-warn-title' }, t('sbw.doneTitle')),
            h('p', { class: 'note' }, t('sbw.done')), ackRow));
        } else {
          box.appendChild(h('div', { class: 'card sb-warn bad', role: 'alert' },
            h('div', { class: 'sb-warn-title' }, t('sbw.title')),
            h('p', { class: 'note' }, t('sbw.body')), ackRow,
            h('div', { class: 'actions' }, btn)));
        }
        onGate(ticked);
      };
      draw(/ACK=1/.test(r.out));
    });
    return box;
  }

  // ---------- file picker ----------
  // Our own picker for a keybox file, in place of Android's. Android's picker goes by the type the phone stored for a
  // file, so a keybox.xml saved by Telegram or a browser as a generic binary is greyed out there (and with no filter it
  // offers every file on the phone). This one lists the shared storage itself (filepick.sh): folders and .xml files,
  // real keyboxes marked by their content, with sorting, search, the usual places and a search for keyboxes. It opens
  // in the folder used last time, the first time in Download. Only files a file manager shows without root.
  const FILEPICK = '/data/adb/modules/omk_control/filepick.sh';
  const KEEPKEYS = '/data/adb/modules/omk_control/keepkeys.sh';
  const RETIRE = 'retire_stale_keybox_bound_keys';
  const FP_SHOWN = 300;   // rows drawn at once: a folder with thousands of files stays quick on an older phone
  const fpSize = (n) => (n < 1024 ? n + ' B' : n < 1048576 ? (n / 1024).toFixed(n < 10240 ? 1 : 0) + ' KB' : (n / 1048576).toFixed(1) + ' MB');
  const fpDate = (sec) => {
    const d = new Date(sec * 1000), p = (x) => String(x).padStart(2, '0');
    return d.getFullYear() + '-' + p(d.getMonth() + 1) + '-' + p(d.getDate()) + ' ' + p(d.getHours()) + ':' + p(d.getMinutes());
  };
  // The bytes of a file (base64 from the shell) as text: UTF-8, or UTF-16 when the file starts with that byte mark.
  function fpText(b64text) {
    const bin = atob(String(b64text).replace(/\s+/g, ''));
    const bytes = new Uint8Array(bin.length);
    for (let i = 0; i < bin.length; i++) bytes[i] = bin.charCodeAt(i);
    let enc = 'utf-8';
    if (bytes.length > 1 && bytes[0] === 0xFF && bytes[1] === 0xFE) enc = 'utf-16le';
    else if (bytes.length > 1 && bytes[0] === 0xFE && bytes[1] === 0xFF) enc = 'utf-16be';
    return new TextDecoder(enc).decode(bytes);
  }
  // filepick.sh lines: E|<type>|<size>|<time>|<path> for an entry, K|<path> for a file that holds a keybox
  function fpParse(out) {
    const items = [], kb = new Set();
    String(out || '').split('\n').forEach((l) => {
      if (l.startsWith('K|')) { kb.add(l.slice(2)); return; }
      const m = /^E\|(directory|regular[^|]*)\|(\d+)\|(\d+)\|(.+)$/.exec(l);
      if (m) items.push({ dir: m[1] === 'directory', size: +m[2], time: +m[3], path: m[4], name: m[4].replace(/^.*\//, '') });
    });
    items.forEach((it) => { it.kb = kb.has(it.path); });
    return items;
  }
  // opts.onPick(text, name): resolves false when the file was not taken (the picker then stays open);
  // opts.fallback(): opens Android's own picker
  async function openFilePicker(opts) {
    const st = { base: '', dir: '', places: [], items: [], sel: null, all: false, key: 'date', desc: true, found: false, busy: false, shown: FP_SHOWN, q: '' };
    const run = (args) => sh('sh ' + q(FILEPICK) + ' ' + args);
    const kv = (out, k) => { const m = new RegExp('^' + k + '=(.*)$', 'm').exec(String(out || '')); return m ? m[1] : ''; };

    const places = h('div', { class: 'fp-places' });
    const crumbs = h('div', { class: 'fp-crumbs' });
    const search = h('input', { type: 'search', class: 'fp-search', placeholder: t('fp.search'), autocapitalize: 'off', spellcheck: 'false' });
    const sortSel = h('select', { 'aria-label': t('fp.sort.label') });
    ['date', 'name', 'size'].forEach((k) => sortSel.appendChild(h('option', { value: k }, t('fp.sort.' + k))));
    const dirBtn = h('button', { type: 'button', class: 'sort-dir-btn' });
    const allBtn = h('button', { type: 'button', class: 'btn small fp-all' });
    const list = h('div', { class: 'fp-list' });
    const picked = h('div', { class: 'fp-picked dim' });
    const go = h('button', { type: 'button', class: 'btn primary', disabled: 'disabled' }, t('fp.import'));
    const sysBtn = h('button', { type: 'button', class: 'btn' }, t('fp.system'));
    const closeBtn = h('button', { type: 'button', class: 'btn small', 'aria-label': t('btn.close') }, '✕');
    const overlay = h('div', { class: 'fp-overlay', role: 'dialog', 'aria-modal': 'true' },
      h('div', { class: 'fp-head' }, h('div', { class: 'card-title' }, t('fp.title')), closeBtn),
      places, crumbs,
      h('div', { class: 'fp-tools' }, search, h('div', { class: 'sort-row' }, sortSel, dirBtn, allBtn)),
      list,
      h('div', { class: 'fp-foot' }, picked, h('div', { class: 'actions' }, go, sysBtn)));

    const dim = (on) => document.querySelectorAll('body > .top, body > .container').forEach((el) => {
      el.classList.toggle('upd-dim', on);
      if (on) el.setAttribute('inert', ''); else el.removeAttribute('inert');
    });
    const onKey = (e) => { if (e.key === 'Escape') close(); };
    const remember = () => { if (st.dir) run('save ' + q(st.dir) + ' ' + q(st.key + '-' + (st.desc ? 'desc' : 'asc'))); };
    function close() {
      document.removeEventListener('keydown', onKey);
      overlay.remove(); dim(false);
      remember();
    }
    const fullPath = (it) => (st.found ? it.path : st.dir + '/' + it.name);
    const note = (text) => { list.textContent = ''; list.appendChild(h('p', { class: 'dim fp-note' }, text)); };

    function drawFoot() {
      go.disabled = !st.sel || st.busy;
      picked.textContent = st.sel ? st.sel.name : t('fp.pick');
      picked.classList.toggle('dim', !st.sel);
    }
    function drawCrumbs() {
      crumbs.textContent = '';
      if (st.found) { crumbs.appendChild(h('span', { class: 'fp-crumb on' }, t('fp.found'))); return; }
      const rel = st.dir.slice(st.base.length).split('/').filter(Boolean);
      const seg = (label, path, last) => h('button', { type: 'button', class: 'fp-crumb' + (last ? ' on' : ''), onclick: () => { if (!last) load(path); } }, label);
      crumbs.appendChild(seg(t('fp.storage'), st.base, !rel.length));
      rel.forEach((name, i) => {
        crumbs.appendChild(h('span', { class: 'fp-sep' }, '›'));
        crumbs.appendChild(seg(name, st.base + '/' + rel.slice(0, i + 1).join('/'), i === rel.length - 1));
      });
      crumbs.scrollLeft = crumbs.scrollWidth;
    }
    function drawPlaces() {
      places.textContent = '';
      st.places.forEach((p) => places.appendChild(h('button', { type: 'button', class: 'btn small' + (!st.found && st.dir === p.path ? ' primary' : ''), onclick: () => load(p.path) }, t('fp.place.' + p.id))));
      places.appendChild(h('button', { type: 'button', class: 'btn small' + (st.found ? ' primary' : ''), onclick: findAll }, '🔍 ' + t('fp.found')));
    }
    function visible() {
      const needle = st.q.trim().toLowerCase();
      const inAndroid = !st.found && st.dir === st.base + '/Android';
      const cmpName = (a, b) => a.name.localeCompare(b.name, undefined, { numeric: true, sensitivity: 'base' });
      return st.items.filter((it) => {
        if (!st.all && it.name.startsWith('.')) return false;                        // hidden files only with "All files"
        if (inAndroid && it.dir && (it.name === 'data' || it.name === 'obb')) return false;   // the apps' private folders
        return !needle || it.name.toLowerCase().includes(needle);
      }).sort((a, b) => {
        if (a.dir !== b.dir) return a.dir ? -1 : 1;                                    // folders first
        if (st.key === 'size' && a.dir) return cmpName(a, b);                          // a folder has no size to sort by
        const v = st.key === 'name' ? cmpName(a, b) : st.key === 'size' ? a.size - b.size : a.time - b.time;
        return (st.desc ? -v : v) || cmpName(a, b);
      });
    }
    function drawList() {
      list.textContent = '';
      if (!st.found && st.dir !== st.base) {
        const up = st.dir.slice(0, st.dir.lastIndexOf('/')) || st.base;
        list.appendChild(h('button', { type: 'button', class: 'fp-row fp-up', onclick: () => load(up) }, h('span', { class: 'fp-ic' }, '↩'), h('span', { class: 'fp-name' }, t('fp.up'))));
      }
      const rows = visible();
      if (!rows.length) {
        list.appendChild(h('p', { class: 'dim fp-note' }, st.q.trim() ? t('fp.noMatch') : st.found ? t('fp.noFound') : st.all ? t('fp.emptyAll') : t('fp.empty')));
        return;
      }
      const dayAgo = Date.now() / 1000 - 86400;
      rows.slice(0, st.shown).forEach((it) => {
        const sub = it.dir ? fpDate(it.time) : fpSize(it.size) + ' · ' + fpDate(it.time);
        const where = st.found ? it.path.slice(st.base.length + 1, it.path.length - it.name.length - 1) : '';
        const row = h('button', { type: 'button', class: 'fp-row' + (st.sel === it ? ' on' : '') + (it.dir || it.kb ? '' : ' fp-plain') },
          h('span', { class: 'fp-ic' }, it.dir ? '📁' : it.kb ? '🔑' : '📄'),
          h('span', { class: 'fp-text' },
            h('span', { class: 'fp-name' }, it.name),
            h('small', { class: 'dim' }, sub + (where ? ' · ' + where : ''))),
          it.kb ? h('span', { class: 'pill ok' }, t('fp.badge')) : null,
          !it.dir && it.time > dayAgo ? h('span', { class: 'pill info' }, t('fp.new')) : null);
        row.addEventListener('click', () => {
          if (st.busy) return;
          if (it.dir) { load(fullPath(it)); return; }
          st.sel = st.sel === it ? null : it;
          drawList(); drawFoot();
        });
        list.appendChild(row);
      });
      if (rows.length > st.shown) {
        list.appendChild(h('button', { type: 'button', class: 'btn small fp-more', onclick: () => { st.shown += FP_SHOWN; drawList(); } }, t('fp.more', { n: rows.length - st.shown })));
      }
    }
    function draw() {
      dirBtn.textContent = st.desc ? '↓' : '↑';
      sortSel.value = st.key;
      allBtn.textContent = st.all ? t('fp.allFiles') : t('fp.xmlOnly');
      drawPlaces(); drawCrumbs(); drawList(); drawFoot();
    }
    async function load(dir) {
      if (st.busy) return;
      st.busy = true; st.found = false; st.sel = null; st.shown = FP_SHOWN; st.q = ''; search.value = '';
      note(t('fp.loading')); drawFoot();
      const r = await run('list ' + q(dir) + (st.all ? ' all' : ''));
      st.busy = false;
      const shown = kv(r.out, 'DIR');
      if (!shown || !/^LIST=ok$/m.test(r.out || '')) { st.items = []; draw(); note(t('fp.failed')); return; }
      st.dir = shown; st.items = fpParse(r.out);
      draw();
    }
    async function findAll() {
      if (st.busy) return;
      st.busy = true; st.found = true; st.sel = null; st.shown = FP_SHOWN; st.q = ''; search.value = '';
      drawPlaces(); drawCrumbs(); note(t('fp.searching')); drawFoot();
      const r = await shBg('sh ' + q(FILEPICK) + ' find');
      st.busy = false;
      st.items = fpParse(r.out).filter((it) => !it.dir);
      st.items.forEach((it) => { it.kb = true; });
      draw();
    }
    go.addEventListener('click', async () => {
      const it = st.sel;
      if (!it || st.busy) return;
      st.busy = true; drawFoot();
      const r = await run('read ' + q(fullPath(it)));
      const res = kv(r.out, 'READ');
      let text = null;
      if (res === 'ok') { try { text = fpText(String(r.out).split('@@DATA@@\n')[1] || ''); } catch (e) { text = null; } }
      if (text === null) {
        st.busy = false; drawFoot();
        toastErr('KBX-02', res === 'toobig' ? t('fp.tooBig') : t('fp.readFailed'));
        return;
      }
      if (st.found) st.dir = it.path.slice(0, it.path.length - it.name.length - 1);   // next time: the folder it came from
      let taken;
      try { taken = await opts.onPick(text, it.name); } catch (e) { taken = false; toastErr('KBX-02', t('keybox.badXml')); }
      st.busy = false;
      if (taken === false) { st.sel = null; drawList(); drawFoot(); return; }   // not a keybox: the message says so, pick another
      close();
    });
    closeBtn.addEventListener('click', close);
    sysBtn.addEventListener('click', () => { close(); opts.fallback(); });
    search.addEventListener('input', () => { st.q = search.value; st.shown = FP_SHOWN; drawList(); });
    sortSel.addEventListener('change', () => { st.key = sortSel.value; st.desc = st.key !== 'name'; draw(); });
    dirBtn.addEventListener('click', () => { st.desc = !st.desc; draw(); });
    allBtn.addEventListener('click', () => { if (st.busy) return; st.all = !st.all; if (st.found) findAll(); else load(st.dir); });

    document.body.appendChild(overlay); dim(true);
    document.addEventListener('keydown', onKey);
    note(t('fp.loading')); drawFoot();
    const w = await run('where');
    st.base = kv(w.out, 'BASE');
    if (!st.base) {
      // the storage cannot be listed from here: say so and leave Android's picker as the way in
      places.textContent = ''; crumbs.textContent = ''; note(t('fp.noStorage'));
      go.style.display = 'none'; sysBtn.classList.add('primary');
      return;
    }
    String(w.out).split('\n').forEach((l) => { const m = /^PLACE=([a-z]+)\|(.+)$/.exec(l); if (m) st.places.push({ id: m[1], path: m[2] }); });
    const sm = /^(date|name|size)-(asc|desc)$/.exec(kv(w.out, 'SORT'));
    if (sm) { st.key = sm[1]; st.desc = sm[2] === 'desc'; }
    await load(kv(w.out, 'START') || st.base);
  }

  // "Valid until 2027-01-31 · 56 days left", "Expires tomorrow", "Expires today", "Expired 2026-12-01"
  function verdictText(info) {
    if (info.verdict === 'expired') return t('keybox.v.expired', { date: fmtDayLocal(info.until) });
    if (info.verdict !== 'valid') return t('keybox.v.' + info.verdict);
    const left = kbLeft(info, Date.now());
    if (left.days <= 0) return t('keybox.v.today');
    if (left.days === 1) return t('keybox.v.tomorrow');
    return t('keybox.v.valid', { date: fmtDayLocal(info.until), n: left.days });
  }
  function verdictPill(info) {
    // green, or yellow / red as the end comes near (kbLeft); red once expired
    const kind = info.verdict === 'valid' ? ({ bad: 'bad', warn: 'warn' }[kbLeft(info, Date.now()).level] || 'ok') : info.verdict === 'expired' ? 'bad' : 'warn';
    return h('span', { class: 'pill ' + kind }, verdictText(info));
  }
  // The keybox in use on the Main tab's status card: one line for the TEE keybox, one more when StrongBox has its
  // own. Read in the background after the card is drawn (state.kbUse: undefined = not read yet, null = being read),
  // and again after every keybox change. Nothing is shown when there is no keybox file: Health says that.
  function heroKbFill(el) {
    if (!el) return;
    el.textContent = '';
    const u = state.kbUse;
    if (!u) return;
    const crl = (state.crl && typeof state.crl === 'object') ? state.crl : null;   // the ready set, or null when unavailable / not yet fetched
    let needCrl = false, critical = false;
    [['tee', 'hero.kb'], ['sb', 'hero.kbSb']].forEach(([id, key]) => {
      const info = u[id]; if (!info) return;
      // Revocation - repo first (everything it lists is valid, so no Google lookup needed), Google's CRL only as a
      // fallback when the repo cannot confirm the keybox.
      let rev = null;
      if (info.verdict === 'valid') {
        if (repoHasValid(info)) rev = 'valid';
        else {
          const c = kbRevoked(info, crl);
          rev = c === true ? 'revoked' : (c === false ? 'valid' : null);
          if (state.crl === undefined) needCrl = true;
        }
      }
      // One joined status line: validity + days left (verdictText) and the revocation note, coloured by urgency - green,
      // yellow as the expiry nears (kbLeft), red once expired, revoked or nearly out of days.
      const cls = (info.verdict !== 'valid' || rev === 'revoked') ? 'bad' : ({ bad: 'bad', warn: 'warn' }[kbLeft(info, Date.now()).level] || 'ok');
      const txt = rev === 'revoked' ? t('keybox.heroRevoked') : (verdictText(info) + (rev === 'valid' ? ' · ' + t('keybox.heroNotRevoked') : ''));
      if (cls === 'bad') critical = true;
      el.appendChild(h('div', { class: 'hero-kb-line' }, h('span', { class: 'hero-kb-lbl' }, t(key)),
        info.rkp ? h('span', { class: 'pill info' }, 'RKP') : null));
      el.appendChild(h('div', { class: 'hero-kb-stat ' + cls }, txt));
    });
    // At a critical time (expired, revoked or nearly out of days) offer a one-tap jump to the Keybox tab to replace it.
    if (critical) el.appendChild(h('button', { class: 'btn small primary hero-kb-go', onclick: () => { active = 'keybox'; render(); } }, t('keybox.heroGoKeybox')));
    // Fallback only: fetch Google's revocation list when the repo could not confirm a valid keybox, then repaint.
    if (needCrl && state.crl === undefined) kbCrl().then(() => heroKbFill(document.getElementById('heroKb')));
  }
  async function loadKbUse() {
    state.kbUse = null;
    const r = await sh('cat ' + q(KB_TEE) + ' 2>/dev/null; echo; echo "@@KB-SB@@"; cat ' + q(KB_SB) + ' 2>/dev/null; true');
    const parts = String(r.out || '').split('@@KB-SB@@');
    // trimmed: an XML declaration must be the very first thing in the text, or the file reads as broken
    const read = (x) => { if (!x || !x.trim()) return null; try { return kbInspect(x.trim()); } catch (e) { return null; } };
    state.kbUse = { tee: read(parts[0]), sb: read(parts[1]) };
    heroKbFill(document.getElementById('heroKb'));
  }
  function tabKeybox() {
    const wrap = h('div');
    const teeBox = h('div');
    const sbBox = h('div');
    const inUse = h('div');
    const lib = { tee: [], sb: [], teeHash: '', sbHash: '' };
    // Reuse the library read earlier this session so a background rebuild (a status repaint rebuilds the whole tab)
    // paints the Active card and the saved / in-use ticks at once, instead of waiting for a fresh read and flashing.
    if (state.libCache) { lib.tee = state.libCache.tee; lib.sb = state.libCache.sb; lib.teeHash = state.libCache.teeHash; lib.sbHash = state.libCache.sbHash; }
    // Resolves once the library has been read, so the repo list can repaint its saved / in-use ticks without a manual
    // refresh. When the cache above is present the data is already known, so resolve it right away.
    let libLoaded = !!state.libCache, libReadyRes = null; const libReady = new Promise((res) => { libReadyRes = res; });
    if (libLoaded) { libReadyRes(); libReadyRes = null; }
    const kset = { auto: true, limit: 5, expired: true };
    let fresh = null;   // the keybox that was just added: never cleaned up in the same run
    const DIR = { tee: KB_LIB, sb: KB_LIB_SB };
    const SLOT = { tee: KB_SLOTS[0], sb: KB_SLOTS[1] };

    const loadLib = async (skipTidy) => {
      const r = await sh('mkdir -p ' + q(KB_LIB) + ' ' + q(KB_LIB_SB) + ' && chmod 700 ' + q(HOME) + ' ' + q(KB_LIB) + ' ' + q(KB_LIB_SB) + '; ' +
        // StrongBox files saved by an earlier version sit in the TEE library: move them to the StrongBox one
        'for f in ' + q(KB_LIB) + '/strongbox-*.xml ' + q(KB_LIB) + '/sb-current.xml; do [ -f "$f" ] && [ ! -e ' + q(KB_LIB_SB) + '/"$(basename "$f")" ] && mv "$f" ' + q(KB_LIB_SB) + '/; done; ' +
        'for k in tee sb; do d=' + q(KB_LIB) + '; [ $k = sb ] && d=' + q(KB_LIB_SB) + '; ' +
        'for f in "$d"/*.xml; do [ -f "$f" ] || continue; echo "@@F|$k|$(basename "$f")|$(sha256sum "$f" | cut -d" " -f1)|$(stat -c %Y "$f" 2>/dev/null)"; cat "$f"; echo; done; done; ' +
        'echo "@@S|$(tr -d "\\n" < ' + q(KB_SET) + ' 2>/dev/null)"; ' +
        'echo "@@A|$(sha256sum ' + q(KB_TEE) + ' 2>/dev/null | cut -d" " -f1)|$(sha256sum ' + q(KB_SB) + ' 2>/dev/null | cut -d" " -f1)"');
      lib.tee = []; lib.sb = []; lib.teeHash = ''; lib.sbHash = '';
      let curItem = null;
      r.out.split('\n').forEach((line) => {
        if (line.startsWith('@@F|')) { const p = line.split('|'); curItem = { slot: p[1] === 'sb' ? 'sb' : 'tee', name: p[2], hash: p[3], mtime: (parseInt(p[4], 10) || 0) * 1000, xml: '' }; lib[curItem.slot].push(curItem); }
        else if (line.startsWith('@@S|')) {
          curItem = null;
          try { const j = JSON.parse(line.slice(4)); if (typeof j.auto === 'boolean') kset.auto = j.auto; if (Number.isInteger(j.limit) && j.limit >= 1 && j.limit <= 50) kset.limit = j.limit; if (typeof j.expired === 'boolean') kset.expired = j.expired; } catch (e) { /* no settings yet: defaults */ }
        }
        else if (line.startsWith('@@A|')) { const p = line.split('|'); lib.teeHash = p[1] || ''; lib.sbHash = p[2] || ''; curItem = null; }
        else if (curItem) curItem.xml += line + '\n';
      });
      lib.tee.concat(lib.sb).forEach((it) => { it.info = kbInspect(it.xml); it.size = it.xml.length; });
      if (!skipTidy && await tidy()) return;
      state.libCache = { tee: lib.tee, sb: lib.sb, teeHash: lib.teeHash, sbHash: lib.sbHash };   // reused on the next rebuild
      drawInUse(); drawLib(teeBox, 'tee'); drawLib(sbBox, 'sb'); syncSettings();
      libLoaded = true; if (libReadyRes) { libReadyRes(); libReadyRes = null; }
    };

    // ---- clean-up: runs when this tab loads (there is no background job). Never touches the keybox in use or the one just added.
    // 1) removes keyboxes not applied for more than 30 days, 2) then removes the oldest ones beyond the limit.
    // Only keyboxes downloaded from the repo ("repo-..."): a keybox you imported or saved yourself (your own RKP keybox) is
    // never removed automatically, only with Delete. Earlier versions also removed those: a working keybox that was
    // replaced once could disappear from the library (it is then still in Tools > Backups, for a while).
    // 3) "Remove expired keyboxes" (its own switch): a saved keybox that has expired is removed KB_EXPIRED_KEEP_DAYS days
    // after it expired, your own ones too. Never while it is in use: the days only count while it is unused, from the
    // day it expired or the day it was last in use, whichever is later (kbRemoveAt). Used again, it starts over.
    const kbInUse = (it) => !!(it.hash && (it.hash === lib.teeHash || it.hash === lib.sbHash));
    // a file date that cannot be right (before 2023 or in the future) is not used
    const saneTime = (ms, now) => (ms > 1700000000000 && ms <= now + KB_DAY ? ms : 0);
    const kbRemoveAt = (it, now) => Math.max(it.info.until, saneTime(it.mtime, now)) + KB_EXPIRED_KEEP_DAYS * KB_DAY;
    async function tidy() {
      const now = Date.now();
      const inUse = (it) => kbInUse(it) || (fresh && fresh.slot === it.slot && fresh.name === it.name);
      const fromRepo = (it) => /^repo-/.test(it.name);
      const doomed = [], gone = [];
      // a clock that is off must not wipe the library: with a date before 2023 nothing counts as expired here
      if (kset.expired && now > 1700000000000) {
        const seen = [];
        ['tee', 'sb'].forEach((slot) => lib[slot].forEach((it) => {
          if (it.info.verdict !== 'expired') return;
          // in use: stamp it (at most once a day), so its days start counting when it was last seen in use,
          // also when the keybox is later replaced from outside this tab
          if (inUse(it)) { if (kbInUse(it) && now - saneTime(it.mtime, now) > KB_DAY) seen.push(it); return; }
          if (now >= kbRemoveAt(it, now)) gone.push(it);
        }));
        if (seen.length) await sh('touch ' + seen.map((it) => q(DIR[it.slot] + '/' + it.name)).join(' '));
      }
      if (kset.auto) ['tee', 'sb'].forEach((slot) => {
        // a clock that is off (before 2023 or in the future) must not wipe the library: such files are skipped for the age rule
        const old = (it) => it.mtime > 1700000000000 && it.mtime <= now + KB_DAY && now - it.mtime > KB_MAX_AGE_DAYS * KB_DAY;
        let keep = lib[slot].filter((it) => { if (gone.includes(it)) return false; if (!inUse(it) && fromRepo(it) && old(it)) { doomed.push(it); return false; } return true; });
        if (keep.filter(fromRepo).length > kset.limit) {
          // a file with an unreadable date counts as new, so it is the last to go
          const when = (it) => (it.mtime > 1700000000000 && it.mtime <= now + KB_DAY ? it.mtime : now);
          const evict = keep.filter((it) => !inUse(it) && fromRepo(it)).sort((a, b) => when(a) - when(b)).slice(0, keep.filter(fromRepo).length - kset.limit);
          evict.forEach((it) => doomed.push(it));
        }
      });
      const all = gone.concat(doomed);
      if (!all.length) return false;
      const r = await sh('rm -f ' + all.map((it) => q((it.slot === 'sb' ? KB_LIB_SB : KB_LIB) + '/' + it.name)).join(' '));
      if (!r.ok) return false;
      if (gone.length) toast(t('keybox.tidiedExp', { n: gone.length }));
      if (doomed.length) toast(t('keybox.tidied', { n: doomed.length }));
      await loadLib(true);
      return true;
    }
    async function saveSettings() {
      const json = JSON.stringify({ auto: kset.auto, limit: kset.limit, expired: kset.expired });
      const r = await confirmed(await sh('mkdir -p ' + q(HOME) + ' && chmod 700 ' + q(HOME) + '; echo ' + q(b64(json)) + ' | base64 -d > ' + q(KB_SET)),
        'keybox settings', () => fileIs(KB_SET, json));
      if (!r.ok) { toastErr('CFG-01', t('toast.writeFailed', { err: r.err })); }
      await loadLib();
    }
    // The library sits in a collapsed dropdown; the clean-up switch and the limit are inside it (one setting for both libraries).
    const setUIs = [];
    const sums = {};
    function syncSettings() {
      setUIs.forEach((u) => {
        u.cb.checked = kset.auto; u.exp.checked = kset.expired; u.num.value = String(kset.limit);
        u.num.style.width = (String(kset.limit).length + 1.2) + 'ch'; // just wide enough for the number
        u.num.disabled = !kset.auto; u.minus.disabled = !kset.auto || kset.limit <= 1; u.plus.disabled = !kset.auto || kset.limit >= 50;
        u.wrap.classList.toggle('disabled', !kset.auto);
      });
    }
    function settingsBlock() {
      const cb = h('input', { type: 'checkbox' });
      const exp = h('input', { type: 'checkbox' });
      exp.addEventListener('change', () => { kset.expired = exp.checked; syncSettings(); saveSettings(); });
      // - [ 5 ] +  : themed stepper, only as wide as its number
      const num = h('input', { type: 'text', class: 'step-val', inputmode: 'numeric', pattern: '[0-9]*', maxlength: '2', 'aria-label': t('keybox.limitTitle') });
      const minus = h('button', { type: 'button', class: 'step-btn', 'aria-label': '-' }, '\u2212');
      const plus = h('button', { type: 'button', class: 'step-btn', 'aria-label': '+' }, '+');
      const wrap = h('div', { class: 'stepper' }, minus, num, plus);
      const setLimit = (v) => {
        const n = Math.round(Number(v));
        kset.limit = Number.isFinite(n) ? Math.min(50, Math.max(1, n)) : kset.limit;
        syncSettings(); saveSettings();
      };
      cb.addEventListener('change', () => { kset.auto = cb.checked; syncSettings(); saveSettings(); });
      num.addEventListener('change', () => setLimit(num.value));
      minus.addEventListener('click', () => setLimit(kset.limit - 1));
      plus.addEventListener('click', () => setLimit(kset.limit + 1));
      setUIs.push({ cb, exp, num, minus, plus, wrap });
      return h('div', { class: 'lib-settings' },
        h('div', { class: 'setting-row' },
          h('div', { class: 'text' }, h('span', { class: 'lbl' }, t('keybox.cleanTitle')), h('small', {}, t('keybox.cleanDesc', { days: KB_MAX_AGE_DAYS }))),
          h('label', { class: 'switch' }, cb, h('span', { class: 'slider' }))),
        h('div', { class: 'setting-row' },
          h('div', { class: 'text' }, h('span', { class: 'lbl' }, t('keybox.limitTitle')), h('small', {}, t('keybox.limitDesc'))),
          wrap),
        h('div', { class: 'setting-row' },
          h('div', { class: 'text' }, h('span', { class: 'lbl' }, t('keybox.expTitle')), h('small', {}, t('keybox.expDesc', { days: KB_EXPIRED_KEEP_DAYS }))),
          h('label', { class: 'switch' }, exp, h('span', { class: 'slider' }))));
    }
    function libDetails(slotId, box) {
      const sum = h('summary', {}, t('keybox.libShort', { n: 0, max: kset.limit }));
      sums[slotId] = sum;
      return h('details', { class: 'grp lib-card' }, sum, settingsBlock(), box);
    }

    async function storeKeybox(slot, name, xml) {
      const dest = DIR[slot] + '/' + name;
      const r = await sh('mkdir -p ' + q(DIR[slot]) + ' && chmod 700 ' + q(HOME) + ' ' + q(DIR[slot]) + '; echo ' + q(b64(xml)) + ' | base64 -d > ' + q(dest + '.tmp') +
        ' && chmod 600 ' + q(dest + '.tmp') + ' && mv -f ' + q(dest + '.tmp') + ' ' + q(dest));
      return confirmed(r, 'keybox library', () => fileIs(dest, xml));
    }
    // Decode, validate and keep a copy in that slot's library. The same name replaces the older copy (so a new download
    // from the same place does not pile up), and a keybox that is already in the library under another name is not stored twice.
    async function addToLibrary(rawText, suggested, slot) {
      let xml;
      try { xml = kbNormalize(kbAutoDecode(rawText)); } catch (e) { toastErr('KBX-02', (e && e.message) || t('keybox.badXml')); return null; }
      const name = kbSafeName(suggested) || 'keybox.xml';
      fresh = { slot, name };
      const r = await storeKeybox(slot, name, xml);
      if (!r.ok) { toastErr('KBX-01', t('keybox.installFailed', { err: errOf(r, 'library') })); return null; }
      await loadLib();
      let item = lib[slot].find((x) => x.name === name);
      const dup = item && lib[slot].find((x) => x !== item && x.hash === item.hash);
      // Same keybox already saved: keep the existing file (and its age). But when the new name pins a repository
      // number (repo-<id>.xml) and the old one does not, move the old file onto the pinned name so it stays matched.
      const PIN = /^repo-\d+\.xml$/;
      if (dup && PIN.test(name) && !PIN.test(dup.name)) { await sh('mv -f ' + q(DIR[slot] + '/' + dup.name) + ' ' + q(DIR[slot] + '/' + name)); await loadLib(); item = lib[slot].find((x) => x.name === name); }
      else if (dup) { await sh('rm -f ' + q(DIR[slot] + '/' + name)); await loadLib(); item = lib[slot].find((x) => x.name === dup.name); }
      return item || null;
    }
    // Copy a library file over the keybox OMK reads (TEE or StrongBox).
    async function useFor(item, doneMsg) {
      // The age of a keybox counts from when it was last in use: stamp the one being replaced and the one being applied.
      const curHash = item.slot === 'tee' ? lib.teeHash : lib.sbHash;
      const stamp1 = lib[item.slot].filter((x) => x.hash === curHash || x === item).map((x) => q(DIR[item.slot] + '/' + x.name));
      if (stamp1.length) await sh('touch ' + stamp1.join(' '));
      fresh = { slot: item.slot, name: item.name };
      const dest = SLOT[item.slot].path;
      const r = await atomicReplace(dest, 'cat ' + q(DIR[item.slot] + '/' + item.name));
      if (!r.ok) {
        // The shell can report a failure although the new file is already in place (seen on a phone: an error with no
        // text, while the keybox had changed). What counts is the file: when it is the chosen keybox, it worked.
        const chk = await sh('sha256sum ' + q(dest) + ' 2>/dev/null | cut -d" " -f1');
        if ((chk.out || '').trim() === item.hash) noteErr('KBX-01 ignored: ' + errOf(r) + ' (out: ' + String(r.out || '').trim().slice(0, 200) + '), but ' + dest + ' is the chosen keybox');
        else { toastErr('KBX-01', t('keybox.installFailed', { err: errOf(r, item.slot === 'sb' ? 'StrongBox' : 'TEE') })); await loadLib(); return; }
      }
      toast(doneMsg || t('keybox.installed'));
      await loadLib();
      afterKeyboxChange();
    }
    // The keybox in use is about to expire or has expired: say so in words, under its line.
    const useWarn = (info) => {
      if (info.verdict === 'expired') return h('p', { class: 'note warn kb-warn' }, t('keybox.warn.expired'));
      if (info.verdict !== 'valid') return h('p', { class: 'note warn kb-warn' }, t('keybox.inUseInvalid'));
      const d = kbLeft(info, Date.now()).days;
      return d <= 1 ? h('p', { class: 'note warn kb-warn' }, t(d <= 0 ? 'keybox.warn.today' : 'keybox.warn.tomorrow')) : null;
    };
    const rkpPill = (info) => (info.rkp ? h('span', { class: 'pill info' }, 'RKP') : null);
    // The keybox's RKP boot state (map[8]) and, while RKP-Mfr-Auto-Match's kernel patch is loaded, what Duck Detector and
    // the apps picked for it read instead. Not green: a button opens that module's kernel patch card.
    const vbRow = (info) => {
      if (!info || !info.vb) return null;
      const green = info.vb === 'green', rv = state.rkpvb;
      const bits = [h('span', { class: 'pill ' + (green ? 'ok' : 'warn') }, t('keybox.vb', { state: info.vb }))];
      if (!green && rv && rv.have) {
        if (/^loaded/.test(rv.st.STATE || '')) {
          const n = parseInt(rv.st.APPS || '0', 10) || 0;
          bits.push(h('span', { class: 'pill ok' }, t(n ? 'keybox.vbSeenApps' : 'keybox.vbSeen', { seen: info.vb === 'red' ? t('keybox.vbHidden') : 'green', n: String(n) })));
        }
        bits.push(h('button', { class: 'btn small', onclick: () => openRkpAt('lkm') }, t('keybox.vbOpen')));
      }
      return h('div', { class: 'badges vb-row' }, ...bits);
    };
    // Every import goes here: it replaces the keybox in use (TEE, or StrongBox in its own section) right away.
    // One that is expired, incomplete or unreadable is only saved in the library; the Use button can still apply it.
    async function importTo(slot, rawText, suggested) {
      const it = await addToLibrary(rawText, suggested, slot);
      if (!it) return false;
      if (it.info.verdict !== 'valid') { toastErr('KBX-05', t('keybox.notApplied', { name: it.name, why: verdictText(it.info) })); return true; }
      if (it.hash === (slot === 'tee' ? lib.teeHash : lib.sbHash)) { toast(t('keybox.alreadyInUse', { name: it.name })); return true; }
      await useFor(it, t(slot === 'tee' ? 'keybox.importedTee' : 'keybox.importedSb', { name: it.name }));
      return true;
    }

    // Quick-switch: pick any other saved keybox for this slot and apply it from the Active card, without scrolling
    // down to the Library. Only appears when the slot holds a saved keybox that is not the one in use.
    function kbSwitcher(slot) {
      const curHash = slot.id === 'sb' ? lib.sbHash : lib.teeHash;
      const others = (lib[slot.id] || []).filter((it) => !(it.hash && it.hash === curHash));
      if (!others.length) return null;
      const panel = h('div', { class: 'kb-switch', style: 'display:none' });
      others.forEach((it) => {
        panel.appendChild(h('button', { class: 'btn kb-switch-item', onclick: () => useFor(it) },
          h('span', { class: 'kb-switch-name' }, it.name), verdictPill(it.info), rkpPill(it.info)));
      });
      const toggle = h('button', { class: 'btn small', onclick: () => { panel.style.display = panel.style.display === 'none' ? '' : 'none'; } }, t('keybox.switch'));
      return h('div', { class: 'kb-switch-wrap' }, toggle, panel);
    }

    // ---- what is in use right now
    function drawInUse() {
      inUse.textContent = '';
      KB_SLOTS.forEach((slot) => {
        const hash = slot.id === 'tee' ? lib.teeHash : lib.sbHash;
        const match = hash ? (slot.id === 'sb' ? lib.sb.concat(lib.tee) : lib.tee.concat(lib.sb)).find((x) => x.hash === hash) : null;
        const line = h('div', { class: 'in-use' }, h('div', { class: 'lbl' }, t(slot.titleKey)));
        const where = h('small', { class: 'dim mono path' }, slot.path);
        if (!hash) line.appendChild(h('small', { class: 'dim' }, t(slot.id === 'sb' ? 'keybox.sbNone' : 'keybox.teeNone')));
        else if (match) {
          line.appendChild(h('small', {}, t('keybox.inUse', { name: match.name })));
          line.appendChild(h('span', { class: 'badges' }, verdictPill(match.info), rkpPill(match.info)));
          const vr = vbRow(match.info);
          if (vr) line.appendChild(vr);
          const w = useWarn(match.info);
          if (w) line.appendChild(w);
        } else {
          line.appendChild(h('small', {}, t('keybox.inUseCustom')));
          // not in the library: read the file in use and show its validity too
          const holder = h('span', { class: 'badges' });
          line.appendChild(holder);
          sh('cat ' + q(slot.path)).then((r) => {
            if (!r.ok) return;
            try {
              const info = kbInspect(r.out);
              holder.appendChild(verdictPill(info));
              const rk = rkpPill(info); if (rk) holder.appendChild(rk);
              const vr = vbRow(info); if (vr) holder.parentNode.insertBefore(vr, holder.nextSibling);
              const w = useWarn(info); if (w) holder.parentNode.insertBefore(w, holder.nextSibling);
            } catch (e) { /* no pill when it cannot be read */ }
          });
          line.appendChild(h('button', { class: 'btn small', onclick: async () => {
            const r = await sh('cat ' + q(slot.path));
            if (r.ok && await addToLibrary(r.out, slot.id + '-current', slot.id)) toast(t('keybox.added', { name: slot.id + '-current.xml' }));
          } }, t('keybox.saveCurrent')));
        }
        if (slot.id === 'sb' && hash) {
          line.appendChild(confirmBtn(t('keybox.remove'), 'btn small', async () => {
            const r = await shSaved('mkdir -p ' + q(BK) + ' && chmod 700 ' + q(HOME) + ' ' + q(BK) + '; if [ -f ' + q(KB_SB) + ' ]; then cp ' + q(KB_SB) + ' ' + q(BK + '/keybox_strongbox.xml.' + stamp()) + ' && rm -f ' + q(KB_SB) + '; fi',
              'keybox_strongbox.xml', '[ ! -f ' + q(KB_SB) + ' ]');
            if (!r.ok) { toastErr('KBX-04', t('keybox.removeFailed') + ' (' + r.err + ')'); return; }
            toast(t('keybox.removed'));
            loadLib();
            afterKeyboxChange();
          }));
        }
        const sw = kbSwitcher(slot);
        if (sw) line.appendChild(sw);
        line.appendChild(where);
        inUse.appendChild(line);
      });
    }

    // ---- the library
    // An expired keybox in the library: when it goes. Nothing is said (and nothing counts) while it is in use.
    function removalNote(it) {
      if (!kset.expired || it.info.verdict !== 'expired' || kbInUse(it)) return null;
      const now = Date.now();
      if (!(now > 1700000000000)) return null;
      const n = Math.ceil((kbRemoveAt(it, now) - now) / KB_DAY);
      return h('small', { class: 'kb-gone' }, n <= 0 ? t('keybox.gone.next') : n === 1 ? t('keybox.gone.day') : t('keybox.gone.days', { n }));
    }
    function inspectBody(info) {
      const rows = [h('div', { class: 'kv' }, h('span', { class: 'dim' }, t('keybox.i.device')), h('span', { class: 'mono' }, info.deviceId || '-'))];
      info.keys.forEach((k, i) => {
        rows.push(h('div', { class: 'kv' }, h('span', { class: 'dim' }, t('keybox.i.key', { n: i + 1 })),
          h('span', {}, k.algorithm + ', ' + t('keybox.i.certs', { n: k.certs }) + ', ' + (k.hasPriv ? t('keybox.i.private') : t('keybox.i.noPrivate')))));
        if (k.leaf) rows.push(h('div', { class: 'kv' }, h('span', { class: 'dim' }, t('keybox.i.serial')),
          h('span', { class: 'mono' }, k.leaf.serial.slice(-12) + ' (' + t('keybox.i.until', { date: fmtDay(k.leaf.notAfter) }) + ')')));
      });
      return h('div', { class: 'inspect' }, ...rows);
    }
    function drawLib(box, slotId) {
      box.textContent = '';
      const items = lib[slotId];
      if (sums[slotId]) sums[slotId].textContent = t('keybox.libShort', { n: items.length, max: kset.limit });
      if (!items.length) { box.appendChild(h('p', { class: 'note' }, t(slotId === 'sb' ? 'keybox.sbLibEmpty' : 'keybox.libEmpty'))); return; }
      items.forEach((it) => {
        const badges = h('span', { class: 'badges' });
        if (it.hash === (slotId === 'sb' ? lib.sbHash : lib.teeHash)) badges.appendChild(h('span', { class: 'pill info' }, t('keybox.inUseBadge')));
        const detail = h('div', {});
        const renameRow = h('div', { class: 'addrow', style: 'display:none' });
        const nameIn = h('input', { type: 'text', autocapitalize: 'off', spellcheck: 'false' });
        nameIn.value = it.name;
        renameRow.appendChild(nameIn);
        renameRow.appendChild(h('button', { class: 'btn', onclick: async () => {
          const nn = kbSafeName(nameIn.value);
          if (!nn) { toast(t('keybox.nameInvalid'), true); return; }
          if (nn === it.name) { renameRow.style.display = 'none'; return; }
          if (items.some((x) => x.name === nn)) { toast(t('keybox.nameExists'), true); return; }
          const r = await shSaved('mv ' + q(DIR[slotId] + '/' + it.name) + ' ' + q(DIR[slotId] + '/' + nn), 'keybox rename',
            '[ -f ' + q(DIR[slotId] + '/' + nn) + ' ] && [ ! -f ' + q(DIR[slotId] + '/' + it.name) + ' ]');
          if (!r.ok) { toastErr('KBX-04', t('keybox.renameFailed', { err: r.err })); return; }
          loadLib();
        } }, t('btn.save')));
        box.appendChild(h('div', { class: 'kb-item' },
          h('div', { class: 'kb-head' }, h('span', { class: 'app-pkg' }, it.name), badges),
          h('div', { class: 'kb-meta' }, verdictPill(it.info), rkpPill(it.info), h('small', { class: 'dim' }, (it.info.deviceId ? it.info.deviceId + ' · ' : '') + it.size + ' B')),
          removalNote(it),
          h('div', { class: 'presets' },
            confirmBtn(t(slotId === 'sb' ? 'keybox.useSb' : 'keybox.useTee'), 'btn small primary', () => useFor(it)),
            h('button', { class: 'btn small', onclick: () => { detail.textContent = ''; if (!detail.dataset.open) { detail.appendChild(inspectBody(it.info)); detail.dataset.open = '1'; } else delete detail.dataset.open; } }, t('keybox.inspect')),
            h('button', { class: 'btn small', onclick: () => { renameRow.style.display = renameRow.style.display === 'none' ? '' : 'none'; } }, t('keybox.rename')),
            confirmBtn(t('keybox.delete'), 'btn small', async () => {
              const r = await shSaved('rm -f ' + q(DIR[slotId] + '/' + it.name), 'keybox delete', '[ ! -f ' + q(DIR[slotId] + '/' + it.name) + ' ]');
              if (!r.ok) { toastErr('KBX-04', t('keybox.deleteFailed', { err: r.err })); return; }
              loadLib();
            })),
          renameRow, detail));
      });
    }

    // ---- import
    const urlIn = h('input', { type: 'url', placeholder: t('keybox.urlPlaceholder'), autocapitalize: 'off', spellcheck: 'false' });
    // "From File" opens our own picker (openFilePicker). This input is Android's picker, kept as the way in when the
    // storage cannot be listed, and offered inside ours as "System picker". No accept filter on it: Android greys out a
    // keybox whose stored type is not XML (a download saved as a generic binary, even when it is named keybox.xml).
    // importTo checks the content anyway, so a file that is not a keybox is refused and nothing is stored.
    const fileIn = h('input', { type: 'file', style: 'display:none' });
    fileIn.addEventListener('change', async () => {
      const f = fileIn.files && fileIn.files[0];
      if (!f) return;
      // any file can be picked now, so do not read a huge one into memory: a keybox is a few KB
      if (f.size > 1048576) { toastErr('KBX-02', t('keybox.badXml')); fileIn.value = ''; return; }
      try { await importTo('tee', await f.text(), f.name); } catch (e) { toastErr('KBX-02', t('keybox.badXml')); }
      fileIn.value = '';
    });
    // ---- sources: saved links that return a keybox (like Tricky Addon's custom source). Tap one to add its keybox to the library.
    let customSrc = [];
    const srcList = h('div', { class: 'src-list' });
    const srcEditor = h('div', { class: 'src-editor' });
    async function loadSources() {
      const r = await sh('cat ' + q(KB_SRC_FILE));
      customSrc = [];
      if (r.ok) {
        try {
          const a = JSON.parse(r.out);
          if (Array.isArray(a)) customSrc = a.filter((x) => x && typeof x.name === 'string' && /^https:\/\//i.test(x.url || '')).slice(0, 20).map((x) => ({ name: x.name.slice(0, 30), url: x.url }));
        } catch (e) { customSrc = []; }
      }
      drawSources();
    }
    async function saveSources() {
      const json = JSON.stringify(customSrc);
      const r = await confirmed(await sh('mkdir -p ' + q(HOME) + ' && chmod 700 ' + q(HOME) + '; echo ' + q(b64(json)) + ' | base64 -d > ' + q(KB_SRC_FILE + '.tmp') +
        ' && chmod 600 ' + q(KB_SRC_FILE + '.tmp') + ' && mv -f ' + q(KB_SRC_FILE + '.tmp') + ' ' + q(KB_SRC_FILE)), 'keybox sources', () => fileIs(KB_SRC_FILE, json));
      if (!r.ok) toastErr('KBX-01', t('keybox.installFailed', { err: errOf(r) }));
      return r.ok;
    }
    async function fetchSource(src) {
      toast(t('keybox.fetching'));
      try { await importTo('tee', await kbFetch(src.url), src.name); } catch (e) { toastErr('KBX-06', String((e && e.message) || e)); }
    }
    function drawSources() {
      srcList.textContent = '';
      srcList.appendChild(h('span', { class: 'src-item' }, h('button', { class: 'btn small', onclick: () => fetchSource({ name: 'addon', url: ADDON_KB_URL }) }, t('keybox.urlAddon'))));
      customSrc.forEach((src, i) => {
        srcList.appendChild(h('span', { class: 'src-item' },
          h('button', { class: 'btn small', onclick: () => fetchSource(src) }, src.name),
          h('button', { class: 'btn small', 'aria-label': t('keybox.srcEdit'), onclick: () => openSrcEditor(i) }, '\u270E')));
      });
      if (customSrc.length < 20) srcList.appendChild(h('button', { class: 'btn small', onclick: () => openSrcEditor(null) }, '+ ' + t('keybox.srcAdd')));
    }
    function openSrcEditor(i) {
      srcEditor.textContent = '';
      const cur = i === null ? { name: '', url: '' } : customSrc[i];
      const nameIn = h('input', { type: 'text', placeholder: t('keybox.srcName'), maxlength: '30', autocapitalize: 'off', spellcheck: 'false' });
      const urlIn2 = h('input', { type: 'url', placeholder: t('keybox.urlPlaceholder'), autocapitalize: 'off', spellcheck: 'false' });
      nameIn.value = cur.name; urlIn2.value = cur.url;
      const close = () => { srcEditor.textContent = ''; };
      const actions = h('div', { class: 'actions' },
        h('button', { class: 'btn primary', onclick: async () => {
          const name = nameIn.value.trim(), url = urlIn2.value.trim();
          if (!name || !/^https:\/\/[^\s']+$/i.test(url)) { toast(t('keybox.srcBad'), true); return; }
          if (customSrc.some((x, j) => j !== i && x.url === url) || url === ADDON_KB_URL) { toast(t('keybox.srcDup'), true); return; }
          const prev = customSrc.slice();
          if (i === null) customSrc.push({ name, url }); else customSrc[i] = { name, url };
          if (!(await saveSources())) { customSrc = prev; return; }
          close(); drawSources(); toast(t('keybox.srcSaved'));
        } }, t('btn.save')),
        i === null ? null : confirmBtn(t('keybox.delete'), 'btn', async () => {
          const prev = customSrc.slice();
          customSrc.splice(i, 1);
          if (!(await saveSources())) { customSrc = prev; return; }
          close(); drawSources();
        }),
        h('button', { class: 'btn', onclick: close }, t('btn.cancel')));
      srcEditor.appendChild(nameIn); srcEditor.appendChild(urlIn2); srcEditor.appendChild(actions);
    }

    // StrongBox has its own library and its own import (file or link); an import replaces the StrongBox keybox, TEE is not touched.
    const sbFileIn = h('input', { type: 'file', class: 'sb-file', style: 'display:none' });   // no accept filter, see fileIn
    sbFileIn.addEventListener('change', async () => {
      const f = sbFileIn.files && sbFileIn.files[0];
      if (!f) return;
      // any file can be picked now, so do not read a huge one into memory: a keybox is a few KB
      if (f.size > 1048576) { toastErr('KBX-02', t('keybox.badXml')); sbFileIn.value = ''; return; }
      try { await importTo('sb', await f.text(), f.name); } catch (e) { toastErr('KBX-02', t('keybox.badXml')); }
      sbFileIn.value = '';
    });
    const sbUrlIn = h('input', { type: 'url', placeholder: t('keybox.urlPlaceholder'), autocapitalize: 'off', spellcheck: 'false' });
    async function sbImportUrl() {
      const url = sbUrlIn.value.trim();
      if (!url) return;
      toast(t('keybox.fetching'));
      try {
        const txt = await kbFetch(url);
        const seg = url.split('?')[0].split('/').pop().replace(/^\./, '');
        if (await importTo('sb', txt, (seg || 'download') + (/\.xml$/i.test(seg) ? '' : '-url'))) sbUrlIn.value = '';
      } catch (e) { toastErr('KBX-06', String((e && e.message) || e)); }
    }
    // Import buttons: stacked top to bottom, each with an icon (own drawings; static strings only).
    const IMP_ICON = {
      repo: '<svg viewBox="0 0 24 24"><path d="M7 18a4 4 0 0 1-.6-7.96A5.5 5.5 0 0 1 17 8.5a4.5 4.5 0 0 1 .5 9.5H7z"/><path d="M12 11v6m0 0l-2.5-2.5M12 17l2.5-2.5"/></svg>',
      file: '<svg viewBox="0 0 24 24"><path d="M14 3H7a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2V8z"/><path d="M14 3v5h5"/></svg>',
      aosp: '<svg viewBox="0 0 24 24"><rect x="6" y="6" width="12" height="12" rx="2"/><path d="M9 2v4M15 2v4M9 18v4M15 18v4M2 9h4M2 15h4M18 9h4M18 15h4"/></svg>',
    };
    // One row: a compact button, and (when given) a short note to the right of it, outside the button.
    function impBtn(icon, label, onclick, note) {
      const ic = h('span', { class: 'imp-ic', 'aria-hidden': 'true' });
      ic.innerHTML = IMP_ICON[icon];
      return h('div', { class: 'import-row' },
        h('button', { class: 'btn small import-btn', onclick }, ic, h('span', {}, label)),
        note ? h('span', { class: 'imp-note' }, note) : null);
    }
    // The phone's true manufacturer, for the repo match. RKP-Mfr-Auto-Match saves it (captured at boot, before any
    // spoofing) in its real_mfr file, so that is the source of truth and comes first — it stays correct even if RKP
    // later spoofs the vendor/odm/system props that are still untouched today. Without RKP, fall back to those
    // partitions (which it does not spoof now), then the base prop.
    async function realMfr() {
      // Trust RKP's saved real maker only when the companion advertises the capability level that guarantees it is the
      // clean pre-spoof value (its .abi file >= RKP_MIN_ABI). Otherwise - RKP absent, or older than that - fall back to
      // the phone's own vendor/odm/system props, which RKP never spoofs. The base prop is the last resort either way.
      const r = await sh('v=""; abi=$(head -n 1 ' + q(RKP_ABI_FILE) + ' 2>/dev/null | tr -dc 0-9); ' +
        'if [ -n "$abi" ] && [ "$abi" -ge ' + RKP_MIN_ABI + ' ] 2>/dev/null; then v=$(head -n 1 /data/adb/' + RKP.id + '.real_mfr 2>/dev/null | tr -d "\\r"); fi; ' +
        '[ -n "$v" ] || v=$(getprop ro.product.vendor.manufacturer 2>/dev/null); ' +
        '[ -n "$v" ] || v=$(getprop ro.product.odm.manufacturer 2>/dev/null); ' +
        '[ -n "$v" ] || v=$(getprop ro.product.system.manufacturer 2>/dev/null); ' +
        '[ -n "$v" ] || v=$(getprop ro.product.manufacturer 2>/dev/null); printf %s "$v"');
      return ((r && r.out) || '').trim();
    }
    // "From Repo": pick the manufacturer to match (defaults to this phone's, changeable), then pick one of the matching
    // keyboxes the repository lists for it and import it in place. Keybox-first: a keybox that matches the phone needs no
    // spoofing; pick "All manufacturers" for the full list and let RKP spoof the one you take (the fallback). Matched
    // keyboxes come from kowx712's repo (?search=<mfr>) over the root shell (no CORS) and are cached per manufacturer.
    const KB_MFRS = ['Samsung', 'Google', 'Xiaomi', 'Redmi', 'POCO', 'OnePlus', 'Oppo', 'realme', 'vivo', 'Motorola', 'Nothing', 'HONOR', 'HUAWEI', 'Sony', 'ASUS', 'Lenovo', 'Nokia'];
    const REPO_API = REPO_KB_URL + '/api/keyboxes';
    // A keybox worth offering: valid (not revoked/expired) and RKP-provisioned — the repo's strong/device ones.
    const kbUsable = (it) => !!(it && it.status === 'valid' && it.is_rkp);
    // Fetch a keybox-list URL via the page's own fetch, then the root shell (the API sends no CORS headers, so in-page
    // fetch usually fails and the shell curl carries it).
    async function kbRepoFetch(url) {
      let txt = '';
      try { txt = await kbFetch(url); } catch (e) { txt = ''; }   // the page first, then the module's own downloader
      let data; try { data = JSON.parse(txt); } catch (e) { throw new Error(t('keybox.repoListErr')); }
      return (data && Array.isArray(data.keyboxes)) ? data.keyboxes : [];
    }
    // The per-keybox RKP records. /api/keyboxes/<id>/rkp decodes that keybox's provisioning-information extension
    // (OID 1.3.6.1.4.1.11129.2.1.30), filled in by Google's provisioning server: the manufacturer the certificate
    // names, the APPROVED / NOT_APPROVED verdict on the key, how many certificates it was issued in 30 days, and the
    // verified-boot state. Fetched by the page itself, in parallel: the repository's API allows cross-origin reads
    // (the keybox list arrives the same way), and stock Android has no curl, so a shell fetch here came back empty
    // on every phone without one - every row lost its maker and the tab said no keybox matched.
    async function kbRepoRkp(ids) {
      const out = {};
      await Promise.all((ids || []).map(async (id) => {
        let d = null;
        try {
          const r = await fetch(REPO_API + '/' + encodeURIComponent(id) + '/rkp', { cache: 'no-store' });
          if (r.ok) d = await r.json();
        } catch (e) { d = null; }
        if (!d || typeof d !== 'object') return;
        const cb = d.cbor || {}, pi = d.provisioning_info || {}, five = cb['5'] || {};
        const certs = Number(pi.certs_issued != null ? pi.certs_issued : cb['1']);
        out[String(id)] = {
          brand: String(d.manufacturer || cb['3'] || '').trim(),
          approval: String(five['1'] || ''),
          certs: isNaN(certs) ? null : certs,
          vb: String(pi.vb_state || cb['8'] || '')
        };
      }));
      return out;
    }
    // Every usable keybox the repository lists, each tagged with the manufacturer its own certificate names.
    // Two round trips (the list, then the RKP records) rather than one search per brand. If the RKP endpoint
    // returns nothing usable — reshaped, or gone — fall back to the per-brand search underneath.
    async function kbRepoAll() {
      const list = (await kbRepoFetch(REPO_API + '?limit=100&status=valid'))
        .filter(kbUsable).sort((a, b) => Number(b.id) - Number(a.id));
      // An empty list means the list endpoint itself changed shape - that is when the per-brand search
      // is worth falling back to. A failed RKP lookup is not: the keyboxes are still perfectly usable
      // without a maker label, so they are listed untagged rather than hidden.
      if (!list.length) return kbRepoAllBySearch();
      let info = {};
      try { info = await kbRepoRkp(list.map((it) => it.id)); } catch (e) { info = {}; }
      list.forEach((it) => {
        const d = info[String(it.id)]; if (!d) return;
        if (d.brand) it._brand = d.brand;
        it._approval = d.approval; it._certs = d.certs; it._vb = d.vb;
      });
      return list;
    }
    // Which keyboxes in an already-tagged list belong to one manufacturer. A pure filter: the list is fetched
    // once per load, so asking "does anything match this phone?" costs no extra request.
    function kbMatchIn(list, mfr) {
      const want = String(mfr || '').trim().toLowerCase();
      if (!want) return [];
      const exact = (list || []).filter((it) => String(it._brand || '').toLowerCase() === want);
      if (exact.length) return exact;
      // The certificate may spell the maker longer than the phone does ("Samsung" against "Samsung Electronics"),
      // so accept either name containing the other. A Redmi or POCO phone already reports Xiaomi here, since this
      // reads ro.product.manufacturer and not ro.product.brand.
      return (list || []).filter((it) => {
        const b = String(it._brand || '').toLowerCase();
        return !!b && (b.indexOf(want) >= 0 || want.indexOf(b) >= 0);
      });
    }
    // Take a keybox straight from the repository: POST /api/keyboxes/<id>/download issues a one-time link
    // ({ token, url, expires_at }), and a GET on that link returns the XML. Sent by the page itself, the way the list is
    // read. Whatever the repository answers instead of a link is thrown as it came - an HTTP status with its error text,
    // or the title of an HTML page such as a challenge - so a refusal is visible rather than guessed at. The link has to
    // point back at the repository, so a reshaped answer cannot send the fetch anywhere else.
    async function kbRepoDirect(id) {
      let r;
      try {
        r = await fetch(REPO_API + '/' + encodeURIComponent(id) + '/download', { method: 'POST', cache: 'no-store' });
      } catch (e) {
        // fetch() throws when there is no readable answer at all: no connection, or a cross-origin answer to a POST
        // that the repository does not let a page read (the list is read cross-origin fine, so likelier the latter).
        throw new Error('no readable answer to the download request (' + String((e && e.message) || e) + ')');
      }
      const body = await r.text().catch(() => '');
      let d = null; try { d = JSON.parse(body); } catch (e) { d = null; }
      if (!r.ok || !d || typeof d.url !== 'string' || !d.url.trim()) {
        const title = (body.match(/<title[^>]*>([^<]{1,80})<\/title>/i) || [])[1];
        const why = (d && (d.error || d.message)) ? String(d.error || d.message)
          : (title || body.replace(/\s+/g, ' ').trim().slice(0, 120));
        throw new Error('HTTP ' + r.status + (why ? ': ' + why : ''));
      }
      let url = d.url.trim();
      if (url.charAt(0) === '/') url = REPO_KB_URL + url;
      if (url.indexOf(REPO_KB_URL + '/') !== 0) throw new Error('the download link points off the repository');
      const txt = await kbFetch(url);   // the page first, then the module's own downloader
      if (!/<AndroidAttestation/i.test(txt)) throw new Error('the download link did not return a keybox');
      return txt;
    }
    // Fallback for an API change: tag each keybox with the brand whose search returned it, one search per brand.
    // Through the page's fetch, like the list - a shell curl here would not run on stock Android.
    async function kbRepoAllBySearch() {
      const byId = {};
      await Promise.all(KB_MFRS.map(async (brand) => {
        let list = [];
        try { list = await kbRepoFetch(REPO_API + '?limit=50&status=valid&search=' + encodeURIComponent(brand)); } catch (e) { list = []; }
        list.forEach((it) => { if (kbUsable(it) && !byId[it.id]) { it._brand = brand; byId[it.id] = it; } });
      }));
      return Object.keys(byId).map((k) => byId[k]).sort((a, b) => Number(b.id) - Number(a.id));
    }
    // RKP already decides whether the keybox in use fits this phone (no spoofing) or is being spoofed to look like a
    // keybox from another maker. Read its live, read-only status; returns null when RKP is absent or gives no answer.
    async function rkpVerdict() {
      const p = '/data/adb/modules/' + RKP.id + '/post-fs-data.sh';
      const r = await shBg('[ -f ' + q(p) + ' ] && sh ' + q(p) + ' --status 2>/dev/null; true');
      const out = (r && r.out) || '';
      if (!/^IS_RKP=/m.test(out)) return null;
      const g = (k) => ((out.match(new RegExp('^' + k + '=(.*)$', 'm')) || [])[1] || '').trim();
      const kb = g('RKP_MFR'), real = g('REAL_MFR');
      const abi = parseInt(g('RKP_ABI'), 10) || 0;   // capability level RKP advertises; 0 when it is too old to report one
      return { isRkp: g('IS_RKP') === '1', kbMfr: kb, realMfr: real, abi: abi, compat: abi >= RKP_MIN_ABI, matched: !!(kb && real && kb.toLowerCase() === real.toLowerCase()) };
    }
    // The repo picker: a reference list of keyboxes that match the chosen manufacturer. Tap one you already have to
    // re-apply it from the library (no round trip); tap one you don't to open the repo page and grab it there (the repo
    // only releases a file through its own page). A status line underneath reads RKP's verdict on the keybox in use.
    function repoList(slot, go) {
      const refreshBtn = h('button', { class: 'btn small', 'aria-label': t('keybox.repoRefresh'), onclick: () => load(true) }, '↻');
      const headEl = h('div', { class: 'kb-repo-list-lbl dim small-label' });
      const noteEl = h('p', { class: 'note', hidden: 'hidden' });
      const listEl = h('div', { class: 'kb-repo-list' });
      const statusEl = h('p', { class: 'note kb-repo-status', hidden: 'hidden' });
      // Shown only when RKP is installed but older than the newer features need (paired use): nudge to update it.
      const compatEl = h('p', { class: 'note warn kb-repo-compat', hidden: 'hidden' });
      compatEl.appendChild(document.createTextNode(t('keybox.repoRkpOld') + ' '));
      compatEl.appendChild(h('a', { href: RKP.repo + '/releases', onclick: (e) => { e.preventDefault(); openExternal(RKP.repo + '/releases'); } }, t('keybox.repoUpdateRkp') + ' ↗'));
      state.repoKb = state.repoKb || {};
      state.repoView = state.repoView || {};
      let items = null, loading = true, expanded = false, detMfr = '', noMatch = false;
      const SHOWN = 5;
      const rkpOn = () => !!(state.omk && state.omk.mfr === 'installed');   // the companion is present and enabled
      // Show the expiry as a local calendar day. nearest_expiry is a UTC instant, so slicing its ISO text can read a day
      // early for anyone east of UTC; the repository page shows the local day, so convert the same way and they agree.
      const localDay = (x) => { const d = new Date(x); return isNaN(d.getTime()) ? String(x || '').slice(0, 10) : (d.getFullYear() + '-' + String(d.getMonth() + 1).padStart(2, '0') + '-' + String(d.getDate()).padStart(2, '0')); };
      const rowText = (it) => 'TAKR ' + it.id + ' · ' + String(it.key_format || '').toUpperCase() +
        (it.nearest_expiry ? ' · ' + t('keybox.repoExp', { date: localDay(it.nearest_expiry) }) : '') +
        (it._brand ? ' (' + it._brand + ')' : '');
      const inUseHash = () => (slot === 'tee' ? lib.teeHash : lib.sbHash);
      // Which single repo row is the one in use. A repo-<id> filename pins it exactly; otherwise the only clue is the
      // content fingerprint (expiry + RKP flag + cert count), and twin keyboxes share that. So when two or more rows
      // match on the fingerprint and none is pinned by name, mark none in use rather than lighting up every twin.
      let usedId = null;
      const computeUsedId = () => {
        if (!items || !items.length) return null;
        const u = (lib[slot] || []).find((x) => x.hash && x.hash === inUseHash());
        if (u) { const m = /^repo-(\d+)(?:\.xml)?$/.exec(u.name || ''); if (m) return items.some((it) => String(it.id) === m[1]) ? m[1] : null; }
        const uInfo = u ? u.info : ((state.kbUse && state.kbUse[slot]) || null);
        if (uInfo) { const hits = pickFor(uInfo); if (hits.length === 1) return String(hits[0].id); }
        return null;
      };
      const renderHead = () => {
        headEl.textContent = '';
        if (!detMfr) { headEl.textContent = t('keybox.repoListLabelAny'); return; }
        // Highlight just the detected manufacturer (the key part) wherever it sits in the label, per language.
        const SENT = '';
        const parts = t('keybox.repoListLabel', { mfr: SENT }).split(SENT);
        headEl.appendChild(document.createTextNode(parts[0] || ''));
        headEl.appendChild(h('span', { class: 'kb-repo-mfr' }, detMfr));
        if (parts.length > 1) headEl.appendChild(document.createTextNode(parts.slice(1).join(SENT)));
      };
      // Match a repo-listed keybox to one in the library so a row can show "saved" / "in use". The repo list carries no
      // serial, so beyond an exact repo-<id> name we fingerprint on what it does expose - soonest expiry (info.until),
      // the RKP flag and the certificate count. That also catches a repo keybox the user downloaded in a browser and
      // added by the file picker (named whatever the file was). A keybox matching none of this - a genuinely hand-made
      // one - is left alone, never ticked.
      const sameKbInfo = (it, info) => {
        if (!info) return false;
        if (!info.until || String(it.nearest_expiry || '').slice(0, 10) !== new Date(info.until).toISOString().slice(0, 10)) return false;
        if (!!it.is_rkp !== !!info.rkp) return false;
        if (it.cert_count != null && Number(it.cert_count) !== (info.keys || []).reduce((s, k) => s + (k.certs || 0), 0)) return false;
        return true;
      };
      // Same expiry to the second (within 2 s). The list's nearest_expiry is a full instant and a keybox's earliest
      // notAfter is read to the second, so this splits twins that share the day, cert count and RKP flag.
      const nearKb = (it, info) => { const a = Date.parse(it.nearest_expiry || ''); return !!info && info.until != null && !isNaN(a) && Math.abs(a - Number(info.until)) <= 2000; };
      // The rows that best match a keybox: the fingerprint, narrowed by the exact expiry second when it leaves twins.
      // If the second does not split them either (or the list carries only a day), all the fingerprint matches remain.
      const pickFor = (info) => {
        const loose = (items || []).filter((it) => sameKbInfo(it, info));
        if (loose.length < 2) return loose;
        const exact = loose.filter((it) => nearKb(it, info));
        return exact.length ? exact : loose;
      };
      // Does repo row `it` correspond to library item `x`? A repo-<id> name is decisive (and only matches that id);
      // otherwise fall back to the content fingerprint, narrowed as above.
      const matchKb = (it, x) => {
        const m = /^repo-(\d+)(?:\.xml)?$/.exec(x.name || '');
        if (m) return String(it.id) === m[1];
        return pickFor(x.info).indexOf(it) >= 0;
      };
      // Developer log (only while the debug switch is on): one line per load saying why each row did or did not get a
      // tick, so edge cases - twins that share an expiry, a keybox applied from outside, a file-picker import - are
      // visible in the exported log.
      const dbgRepo = (msg) => { try { shBg('sh ' + q(DBG_SH) + ' log keybox-match ' + q(String(msg)) + ' >/dev/null 2>&1; true'); } catch (e) { /* best effort */ } };
      const fpOf = (info) => info ? (new Date(info.until).toISOString().slice(0, 10) + '/c' + (info.keys || []).reduce((s, k) => s + (k.certs || 0), 0) + (info.rkp ? '/rkp' : '')) : 'none';
      const logMatch = () => {
        if (!items || !items.length) return;
        const u = (lib[slot] || []).find((x) => x.hash && x.hash === inUseHash());
        const kbu = (state.kbUse && state.kbUse[slot]) || null;
        usedId = computeUsedId();
        const rows = items.slice(0, 12).map((it) => {
          const used = usedId != null && String(it.id) === usedId;
          const saved = !used && (lib[slot] || []).some((x) => matchKb(it, x));
          return it.id + '(' + String(it.nearest_expiry || '').slice(0, 10) + '/c' + (it.cert_count == null ? '?' : it.cert_count) + (it.is_rkp ? '/rkp' : '') + ')' + (used ? ':used' : (saved ? ':saved' : ''));
        }).join(' ');
        const libLine = (lib[slot] || []).map((x) => (x.name || '?') + '#' + String(x.hash || '').slice(0, 6) + '/' + fpOf(x.info)).join(' ');
        dbgRepo(slot + ' inUseHash=' + String(inUseHash() || '').slice(0, 6) + ' inUse=' + (u ? u.name + '#' + String(u.hash).slice(0, 6) : (kbu ? 'extFile/' + fpOf(kbu) : 'none')) + ' | rows: ' + rows + ' | lib: ' + libLine);
      };
      // A row shows the keybox and its state (in use / saved). Tapping a saved one switches to it; a not-downloaded one
      // says to get it first, the one in use says so. Downloading still goes through the repository button below.
      // Tapping a row takes that keybox straight from the repository. There is deliberately no fallback to the
      // repository page: if the repository refuses, the error (KBX-07) says what it answered, which is the point.
      // From Repo still opens the page by hand. Every step goes to the developer log as keybox-repo.
      async function takeFromRepo(it) {
        toast(t('keybox.fetching'));
        dbgPage('direct: request for ' + it.id);
        try {
          const txt = await kbRepoDirect(it.id);
          dbgPage('direct: got ' + txt.length + ' bytes via ' + kbFetchVia);
          const ok = await importTo(slot, txt, 'repo-' + it.id);
          dbgPage('direct: import ' + (ok === false ? 'refused' : 'ok') + ' as repo-' + it.id);
          if (ok !== false) { renderRows(); refreshStatus(); }
        } catch (e) {
          const msg = String((e && e.message) || e);
          dbgPage('direct: failed for ' + it.id + ': ' + msg.slice(0, 200));
          toastErr('KBX-07', msg);
        }
      }
      const rowEl = (it) => {
        // "in use" is the single row computeUsedId settled on (null when nothing matches, or when twins make it
        // ambiguous, so at most one row is ever ticked). "saved" marks any other repo keybox we also hold in the library.
        const used = usedId != null && String(it.id) === usedId;
        const saved = !used && (lib[slot] || []).some((x) => matchKb(it, x));
        const right = used ? h('span', { class: 'kb-repo-used' }, '✓ ' + t('keybox.repoUsedLabel'))
          : (saved ? h('span', { class: 'kb-repo-saved dim' }, '✓ ' + t('keybox.repoSaved')) : null);
        // Tap a saved keybox to switch to it; a not-downloaded one says to get it first; the one in use says so.
        // Downloading stays deliberate (the repository button below).
        const onTap = () => {
          if (used) { toast(t('keybox.repoRowUsed', { id: it.id })); return; }
          if (saved) { const li = (lib[slot] || []).find((x) => matchKb(it, x)); if (li) { useFor(li); return; } }
          bg(takeFromRepo(it));
        };
        return h('button', { type: 'button', class: 'kb-repo-item' + (used ? ' used' : (saved ? ' saved' : '')), onclick: onTap,
          'aria-label': rowText(it) + (used ? ' — ' + t('keybox.repoUsedLabel') : (saved ? ' — ' + t('keybox.repoSaved') : '')) },
          h('span', { class: 'kb-repo-dot', 'aria-hidden': 'true' }, '🟢'),
          h('span', { class: 'kb-repo-item-tx' }, rowText(it)),
          right);
      };
      const renderRows = () => {
        listEl.textContent = '';
        if (loading) {
          refreshBtn.disabled = true;
          // Calm loading state: a greyed-out placeholder the same shape as the rows, with a "Fetching… for <brand>"
          // line whose dots cycle 1-2-3, instead of the list popping in (which read as a blink).
          listEl.appendChild(h('p', { class: 'note dim kb-repo-fetching' },
            (detMfr ? t('keybox.repoFetching', { mfr: detMfr }) : t('keybox.repoFetchingAny')),
            h('span', { class: 'load-dots', 'aria-hidden': 'true' })));
          const skel = h('div', { class: 'kb-repo-skel-wrap', 'aria-hidden': 'true' });
          for (let i = 0; i < 4; i++) skel.appendChild(h('div', { class: 'kb-repo-skel' }));
          listEl.appendChild(skel);
          return;
        }
        refreshBtn.disabled = false;
        if (!items || !items.length) { listEl.appendChild(h('p', { class: 'note dim' }, t('keybox.repoNone'))); return; }
        usedId = computeUsedId();
        (expanded ? items : items.slice(0, SHOWN)).forEach((it) => listEl.appendChild(rowEl(it)));
        if (items.length > SHOWN) listEl.appendChild(h('button', { class: 'btn small kb-repo-more', type: 'button',
          onclick: () => { expanded = !expanded; renderRows(); } },
          expanded ? t('keybox.repoShowLess') : t('keybox.repoShowMore', { n: items.length - SHOWN })));
      };
      // Nothing matches the detected maker: with RKP installed, any keybox is fine (it spoofs the maker to match);
      // without RKP, a keybox from another maker will not match on its own, so point them to RKP.
      // The note *is* the no-match state — it is the only thing on screen there — so tearing it down and building it
      // again on every pass reads as a blink. Keep a signature of what it would say and leave the DOM alone until
      // that changes, which makes a background refresh a no-op instead of a flicker.
      let noteSig = null;
      const renderNote = () => {
        const sig = (loading || !noMatch) ? 'off' : (rkpOn() ? 'rkp' : 'norkp') + ':' + (detMfr || '?');
        if (sig === noteSig) return;
        noteSig = sig;
        if (sig === 'off') { noteEl.hidden = true; return; }
        noteEl.textContent = ''; noteEl.hidden = false;
        if (rkpOn()) { noteEl.classList.remove('warn'); noteEl.textContent = t('keybox.repoNoMatchRkp', { mfr: detMfr || '?' }); return; }
        noteEl.classList.add('warn');
        noteEl.appendChild(document.createTextNode(t('keybox.repoNoMatchNoRkp', { mfr: detMfr || '?' }) + ' '));
        noteEl.appendChild(h('a', { href: RKP.repo, onclick: (e) => { e.preventDefault(); openExternal(RKP.repo); } }, t('keybox.repoGetRkp') + ' ↗'));
      };
      async function refreshStatus() {
        let v = null; try { v = await rkpVerdict(); } catch (e) { v = null; }
        // RKP installed (paired) but too old for the newer checks: nudge to update it. Nothing shown when RKP is absent.
        compatEl.hidden = !(rkpOn() && v && !v.compat);
        if (!v || !v.isRkp) { statusEl.hidden = true; return; }
        // The device's true maker is the vendor-partition value (detMfr), which RKP never spoofs. RKP's own REAL_MFR can
        // read a still-spoofed prop right after a keybox switch, which flipped this line, so match the keybox against detMfr.
        const dev = detMfr || v.realMfr || '?';
        const matched = !!(v.kbMfr && dev !== '?' && v.kbMfr.toLowerCase() === dev.toLowerCase());
        statusEl.hidden = false;
        statusEl.classList.toggle('ok', matched);
        statusEl.classList.toggle('warn', !matched);
        statusEl.textContent = matched ? t('keybox.repoInUseMatch', { mfr: dev })
          : t('keybox.repoInUseSpoof', { kb: v.kbMfr || '?', mfr: dev });
      }
      async function load(force) {
        // Show the loading placeholder only when there is nothing to show yet (or on a manual refresh). A background
        // refresh keeps the current list on screen, so the tab being rebuilt by a status repaint does not flash it.
        if (force || !items || !items.length) { loading = true; renderRows(); renderNote(); }
        try {
          // One tagged fetch per load, with the match as a filter over it. The no-match case used to run a
          // per-brand search on top of the list it had already fetched, and that second wait is what left the
          // note blinking out and back: it is the only thing on screen in that state.
          const all = (!force && state.repoKb.__all) ? state.repoKb.__all : await kbRepoAll();
          state.repoKb.__all = all;
          const matches = kbMatchIn(all, detMfr);
          if (detMfr) state.repoKb['m:' + detMfr.toLowerCase()] = matches;
          if (matches.length) { items = matches; noMatch = false; }
          else { items = all; noMatch = true; }
        } catch (e) { items = []; noMatch = false; toastErr('KBX-06', (e && e.message) || t('keybox.repoListErr')); }
        state.repoView[detMfr || ''] = { items, noMatch };   // reused on the next rebuild so it paints at once
        loading = false; renderRows(); renderNote(); refreshStatus();
        libReady.then(() => { renderRows(); logMatch(); });   // repaint the saved / in-use ticks once the library is known (no manual refresh)
      }
      // Reuse the maker and resolved list from earlier this session, so a background rebuild paints the list at once
      // instead of flashing the loading state again; the refresh below still runs underneath to catch any change.
      detMfr = state.repoDet || '';
      const cv = state.repoView[detMfr || ''];
      if (cv && cv.items && cv.items.length) { items = cv.items; noMatch = cv.noMatch; loading = false; }
      renderHead(); renderRows(); renderNote();   // paint the note with the list, not a beat after it
      realMfr().then((m) => { detMfr = (m || '').trim(); state.repoDet = detMfr; renderHead(); load(false); });
      const credit = h('p', { class: 'kb-repo-credit dim' }, t('keybox.repoCredit'));   // plain attribution, not a link
      // The "From Repo" row is the button that opens the repository (like From File / From AOSP), keeping its Recommended
      // tag. It is returned on its own so importStack can place it right above From File; the list above is reference only.
      // Which TAKR entry a repository-page download was. The page only hands over a one-time link, never the number, so
      // work it out: the content fingerprint first; twins (same expiry day, cert count and RKP flag) by the exact expiry
      // second; twins that still tie by whose download count went up while the page was open. The answer becomes the
      // file name (repo-<id>.xml), which then pins the in-use and saved ticks to the right row for good. null = unknown,
      // and the file keeps a time-stamped name as before.
      const countsOf = (list) => { const m = {}; (list || []).forEach((it) => { m[it.id] = Number(it.download_count) || 0; }); return m; };
      // The resolver only compares download counts, so it needs one list request and nothing more. Running the RKP
      // batch here as well held every import back until those lookups finished. Makers come from the tagged list
      // load() already holds.
      const fetchPool = () => kbRepoFetch(REPO_API + '?limit=100&status=valid').then((l) => {
        const tag = {}; (state.repoKb.__all || []).forEach((it) => { tag[it.id] = it._brand; });
        const all = l.filter(kbUsable).map((it) => { if (tag[it.id]) it._brand = tag[it.id]; return it; });
        return noMatch ? all : kbMatchIn(all, detMfr);
      });
      const makeResolver = () => {
        let before = countsOf(items), picked = false;
        fetchPool().then((l) => { if (!picked) before = countsOf(l); }).catch(() => { /* keep the list's own counts */ });
        return async (txt) => {
          picked = true;
          let info = null;
          try { info = kbInspect(kbNormalize(kbAutoDecode(txt))); } catch (e) { return null; }
          const loose = (items || []).filter((it) => sameKbInfo(it, info));
          let id = null, how = 'none';
          if (loose.length === 1) { id = String(loose[0].id); how = 'fingerprint'; }
          else if (loose.length > 1) {
            const exact = loose.filter((it) => nearKb(it, info));
            if (exact.length === 1) { id = String(exact[0].id); how = 'expiry-second'; }
            else {
              try {
                const after = countsOf(await fetchPool());
                const up = loose.filter((it) => after[it.id] != null && after[it.id] > (before[it.id] || 0));
                if (up.length === 1) { id = String(up[0].id); how = 'download-count'; }
              } catch (e) { /* best effort */ }
            }
          }
          dbgRepo(slot + ' repo-pick: candidates=' + (loose.map((it) => it.id).join(',') || '-') + ' -> ' + (id || 'unknown') + ' (' + how + ')');
          return id;
        };
      };
      const repoBtn = impBtn('repo', t('keybox.impRepo'), go(() => { toast(t('keybox.repoViaPage')); openRepo(slot, noMatch ? '' : detMfr, () => { renderRows(); refreshStatus(); }, makeResolver()); }), t('keybox.impRecommended'));
      return {
        list: h('div', { class: 'kb-repo' },
          h('div', { class: 'kb-repo-row kb-repo-head-row' }, headEl, refreshBtn),
          noteEl, listEl, statusEl, compatEl,
          credit),
        button: repoBtn,
      };
    }
    // Ways to bring in a keybox, for one slot. TEE: Repo (recommended), File, AOSP. StrongBox: File only (plus the link
    // field below it); the repository page and the AOSP test key are TEE keyboxes, not StrongBox ones.
    function importStack(slot, guard, fileInput) {
      const go = (fn) => () => { if (guard && !guard()) return; fn(); };
      const pick = () => openFilePicker({ onPick: (text, name) => importTo(slot, text, name), fallback: () => fileInput.click() });
      if (slot === 'sb') return h('div', { class: 'import-stack' }, impBtn('file', t('keybox.impFile'), go(pick)), fileInput);
      const repo = repoList(slot, go);
      return h('div', { class: 'import-stack' },
        repo.list,
        repo.button,
        impBtn('file', t('keybox.impFile'), go(pick)),
        impBtn('aosp', t('keybox.impAosp'), go(async () => {
          let text = '';
          try { text = atob(window.OMK_AOSP_B64 || ''); } catch (e) { text = ''; }
          if (!text) { toastErr('KBX-02', t('keybox.badXml')); return; }
          await importTo(slot, text, 'aosp');
        })),
        fileInput);
    }
    // Locked controls are greyed but still tappable (a disabled element gets no tap), so a tap can say why nothing happens.
    let sbLocked = true;
    const sbNeedTick = () => { toast(t('sbw.needTick'), true); };
    const sbStack = importStack('sb', () => { if (sbLocked) { sbNeedTick(); return false; } return true; }, sbFileIn);
    const sbUrlGo = h('button', { class: 'btn', onclick: () => { if (sbLocked) sbNeedTick(); else sbImportUrl(); } }, t('keybox.urlGo'));
    sbUrlIn.addEventListener('focus', () => { if (sbLocked) { sbUrlIn.blur(); sbNeedTick(); } });
    sbUrlIn.addEventListener('click', () => { if (sbLocked) sbNeedTick(); });
    const sbGate = (ok) => {
      sbLocked = !ok;
      [...sbStack.querySelectorAll('.import-btn'), sbUrlGo, sbUrlIn].forEach((el) => { el.classList.toggle('sb-locked', sbLocked); el.setAttribute('aria-disabled', sbLocked ? 'true' : 'false'); });
      sbUrlIn.readOnly = sbLocked;
    };
    const sbCard = h('div', { class: 'card sb-import' },
      h('div', { class: 'card-title' }, t('keybox.sbTitle')),
      h('p', { class: 'note' }, t('keybox.sbNote')),
      libDetails('sb', sbBox),
      h('div', { class: 'dim small-label' }, t('keybox.sbImportTitle')),
      h('div', { class: 'dim small-label' }, t('keybox.importLabel')),
      sbStack,
      h('div', { class: 'addrow' }, sbUrlIn, sbUrlGo));
    const pasteName = h('input', { type: 'text', placeholder: t('keybox.pasteName'), autocapitalize: 'off', spellcheck: 'false' });
    const pasteXml = h('textarea', { rows: '4', placeholder: t('keybox.paste'), spellcheck: 'false', autocapitalize: 'off', class: 'mono' });

    async function importUrl() {
      const url = urlIn.value.trim();
      toast(t('keybox.fetching'));
      try {
        const txt = await kbFetch(url);
        const seg = url.split('?')[0].split('/').pop().replace(/^\./, '');
        if (await importTo('tee', txt, (seg || 'download') + (/\.xml$/i.test(seg) ? '' : '-url'))) urlIn.value = '';
      } catch (e) { toastErr('KBX-06', String((e && e.message) || e)); }
    }
    // Public repository page by kowx712 (same handshake protocol as Tricky Addon). The keybox lands in the library.
    // mfr (optional): prefill the page's manufacturer search so matches for this device come up first (keybox-first, no
    // spoofing when a match exists). Best-effort — the query is dropped harmlessly if the site ignores it (a standard
    // filter is being requested upstream). The origin is unchanged, so the handshake still matches REPO_KB_URL.
    // Developer log for the repository page (only while the debug switch is on): each step of the handshake and of the
    // download, so a page that opens but never hands a keybox back shows exactly where it stopped. One-time download
    // tokens are masked to their length.
    const dbgPage = (msg) => { try { shBg('sh ' + q(DBG_SH) + ' log keybox-repo ' + q(String(msg)) + ' >/dev/null 2>&1; true'); } catch (e) { /* best effort */ } };
    const maskUrl = (u) => String(u || '').replace(/[A-Za-z0-9_-]{16,}/g, (x) => '<' + x.length + '>').slice(0, 160);
    function openRepo(slot, mfr, onDone, resolveId) {
      const overlay = h('div', { class: 'repo-overlay' });
      // Loaded on the language path, the way the repository author's own Tricky Addon and Duck-ToolBox load it
      // (`/${lang}`): that is the route the site's embed handshake is used on. The maker filter rides along as ?q=.
      const lang = I.getLang() === 'zh' ? 'zh-CN' : 'en';
      const src = REPO_KB_URL + '/' + lang + (mfr ? '?q=' + encodeURIComponent(mfr) : '');
      const iframe = h('iframe', { class: 'repo-frame', src: src, allow: 'clipboard-read *; clipboard-write *' });
      let timer = null, pings = 0, loads = 0, acked = false, done = false;
      const t0 = Date.now();
      const secs = () => ((Date.now() - t0) / 1000).toFixed(1) + 's';
      const foreign = {};
      dbgPage('open ' + maskUrl(src));
      // Back out of the repo should leave the WebUI, not drop onto the keybox tab behind it. A history sentinel is
      // pushed while the overlay is open; once any in-repo navigation is unwound, the next Back pops it here and exits.
      const onPop = () => { stop(true); try { if (window.ksu && typeof window.ksu.exit === 'function') window.ksu.exit(); else window.close(); } catch (e) { /* ignore */ } };
      const stop = (fromPop) => {
        if (!done) dbgPage('closed after ' + secs() + ' with no download: loads=' + loads + ' pings=' + pings + ' acked=' + acked + (fromPop ? ' (back)' : ''));
        if (timer) { clearInterval(timer); timer = null; }
        window.removeEventListener('message', onMsg);
        window.removeEventListener('popstate', onPop);
        overlay.remove();
        if (!fromPop) { try { if (history.state && history.state.omkRepo) history.back(); } catch (e) { /* ignore */ } }
      };
      const ping = () => { try { iframe.contentWindow.postMessage({ type: 'handshake' }, REPO_KB_URL); pings++; } catch (e) { /* not loaded yet */ } };
      function onMsg(ev) {
        if (ev.origin !== REPO_KB_URL) {
          // Something else is talking (a challenge page, another frame). Noted once per origin: it explains a silent page.
          if (!foreign[ev.origin]) { foreign[ev.origin] = 1; dbgPage('message from another origin ' + ev.origin); }
          return;
        }
        if (ev.source !== iframe.contentWindow) { dbgPage('message from the repository origin but not this frame'); return; }
        const d = ev.data;
        if (!d || typeof d !== 'object') { dbgPage('non-object message: ' + typeof d + ' ' + String(d).slice(0, 60)); return; }
        if (d.type === 'handshake_ack') {
          if (!acked) dbgPage('handshake acknowledged after ' + pings + ' ping(s), ' + secs());
          acked = true;
          if (timer) { clearInterval(timer); timer = null; }
          return;
        }
        if (d.type === 'error') {
          done = true;
          dbgPage('page reported error=' + String(d.error || '') + ' identity=' + String(d.identity || ''));
          stop(); toastErr('KBX-03', t('keybox.repoError'));
          return;
        }
        if (d.type === 'download' && typeof d.url === 'string') {
          done = true;
          dbgPage('download link received ' + maskUrl(d.url) + ' after ' + secs());
          stop();
          toast(t('keybox.fetching'));
          const stamp = 'repo-' + new Date().toISOString().slice(0, 16).replace(/[-:]/g, '').replace('T', '-');
          kbFetch(d.url)
            .then((txt) => {
              dbgPage('fetched ' + txt.length + ' bytes via ' + kbFetchVia + (/<AndroidAttestation/i.test(txt) ? '' : ' - not a keybox'));
              return (resolveId ? resolveId(txt).catch(() => null) : Promise.resolve(null))
                .then((id) => { dbgPage('resolved id=' + (id || 'unknown')); return importTo(slot || 'tee', txt, id ? 'repo-' + id : stamp); });
            })
            .then((ok) => { dbgPage('import ' + (ok === false ? 'refused' : 'ok')); if (onDone) onDone(); })
            .catch((e) => { dbgPage('failed: ' + String((e && e.message) || e).slice(0, 160)); toastErr('KBX-06', String((e && e.message) || e)); });
          return;
        }
        // The protocol changed under us: say what arrived instead, so it can be followed.
        dbgPage('unrecognised message type=' + String(d.type).slice(0, 40) + ' keys=' + Object.keys(d).join(',').slice(0, 80));
      }
      try { history.pushState({ omkRepo: 1 }, ''); } catch (e) { /* ignore */ }
      window.addEventListener('popstate', onPop);
      window.addEventListener('message', onMsg);
      iframe.addEventListener('load', () => { loads++; dbgPage('frame load #' + loads + ' at ' + secs()); ping(); if (!timer) timer = setInterval(ping, 500); });
      overlay.appendChild(h('button', { class: 'repo-close', 'aria-label': t('btn.close'), onclick: () => stop() }, '✕'));
      overlay.appendChild(iframe);
      document.body.appendChild(overlay);
    }

    wrap.appendChild(h('div', { class: 'card' }, h('p', { class: 'note' }, t('keybox.note')),
      T.getBool(state.cfg, 'main', RETIRE) === true ? h('p', { class: 'note warn' }, t('retire.onNote')) : null));
    const importCard = h('div', { class: 'card' }, h('div', { class: 'card-title' }, t('keybox.importTitle')),
      h('div', { class: 'dim small-label' }, t('keybox.importLabel')),
      importStack('tee', null, fileIn),
      h('div', { class: 'dim small-label' }, t('keybox.srcTitle')),
      h('small', { class: 'dim' }, t('keybox.srcNote')),
      srcList, srcEditor,
      h('div', { class: 'dim small-label' }, t('keybox.impUrl')),
      h('div', { class: 'addrow' }, urlIn, h('button', { class: 'btn', onclick: importUrl }, t('keybox.urlGo'))),
      h('details', { class: 'grp' }, h('summary', {}, t('keybox.pasteTitle')), pasteName, pasteXml,
        h('div', { class: 'actions' }, h('button', { class: 'btn primary', onclick: async () => {
          if (await importTo('tee', pasteXml.value, pasteName.value || 'pasted')) { pasteXml.value = ''; pasteName.value = ''; }
        } }, t('keybox.pasteGo')))),
      h('p', { class: 'note warn' }, t('keybox.srcWarn')));
    wrap.appendChild(importCard);
    wrap.appendChild(h('div', { class: 'card' }, h('div', { class: 'card-title' }, t('keybox.activeTitle')), inUse));
    wrap.appendChild(h('div', { class: 'card' }, h('div', { class: 'card-title' }, t('keybox.libTitle')), h('p', { class: 'note' }, t('keybox.libNote')), libDetails('tee', teeBox)));
    wrap.appendChild(sbWarnCard(sbGate));
    wrap.appendChild(sbCard);

    // Already-known library (a rebuild): paint the Active card and library from it at once; loadLib refreshes underneath.
    if (state.libCache) { drawInUse(); drawLib(teeBox, 'tee'); drawLib(sbBox, 'sb'); }
    bg(loadLib());
    bg(loadSources());
    return wrap;
  }

  function tabRaw() {
    const wrap = h('div', { class: 'card' });
    wrap.appendChild(h('p', { class: 'note warn' }, t('raw.warn')));
    const sel = h('select', {}, h('option', { value: 'cfg' }, 'config.toml'), h('option', { value: 'inj' }, 'injector.toml'));
    const ta = h('textarea', { rows: '18', class: 'mono', spellcheck: 'false', autocapitalize: 'off' });
    // the file as it is now (OMK or another tab may have changed it since the WebUI opened)
    const load = async () => {
      const k = sel.value;
      ta.value = state[k];
      const f = await readFile(k === 'cfg' ? CFG : INJ);
      if (f.ok && f.text.trim() && sel.value === k) { state[k] = f.text; ta.value = f.text; }
    };
    sel.addEventListener('change', load); load();
    const save = confirmBtn(t('btn.saveFile'), 'btn primary', async () => {
      const k = sel.value, path = k === 'cfg' ? CFG : INJ;
      const text = ta.value.replace(/\r\n/g, '\n');
      if (k === 'inj' && state.omk && state.omk.variant === 'ok') {
        const bad = injUnknown(text);
        if (bad.length) { toastErr('CFG-03', t('raw.injRejected', { v: bad.join(', ') })); return; }
      }
      const r = await writeFile(path, text);
      if (!r.ok) { toastErr('CFG-01', t('toast.writeFailed', { err: errOf(r) })); return; }
      state[k] = text;
      if (k === 'cfg' && await restart('keymint', true)) toast(t('toast.savedRestarted', { n: 1 }));
      else toast(t('toast.saveFileDone'));
    });
    wrap.appendChild(sel); wrap.appendChild(h('div', { style: 'height:8px' })); wrap.appendChild(ta);
    wrap.appendChild(h('div', { class: 'actions' }, save));
    return wrap;
  }

  function tabTools() {
    const wrap = h('div');

    // Backups, newest first: what file, when, how big. Restore (tap twice) puts it back; the file it replaces is backed
    // up first, so a restore can be undone the same way.
    const list = h('div', { class: 'results' });
    wrap.appendChild(h('div', { class: 'card' }, h('div', { class: 'card-title' }, t('tools.backups')), list,
      h('p', { class: 'note', style: 'margin-top:10px' }, t('tools.backupNote', { dir: BK, n: BK_KEEP }))));
    const BK_FILES = [['keybox_strongbox.xml', KB_SB, 'tools.bk.sb'], ['keybox.xml', KB_TEE, 'tools.bk.tee'],
      ['config.toml', CFG, 'tools.bk.cfg'], ['injector.toml', INJ, 'tools.bk.inj']];
    const fmtTime = (sec) => { const d = new Date(sec * 1000); return isNaN(d) ? '?' : d.toLocaleString(undefined, { year: 'numeric', month: 'short', day: 'numeric', hour: '2-digit', minute: '2-digit', second: '2-digit' }); };
    const fmtSize = (b) => (b >= 1024 ? (b / 1024).toFixed(1) + ' KB' : b + ' B');
    const loadBackups = async () => {
      const r = await sh('cd ' + q(BK) + ' 2>/dev/null && ls -1t | head -80 | while read -r f; do [ -f "$f" ] && echo "$f|$(stat -c %Y "$f")|$(wc -c < "$f")"; done');
      list.textContent = '';
      const rows = r.out.split('\n').map((l) => l.trim().split('|')).filter((x) => x.length === 3 && x[0]);
      if (!rows.length) { list.appendChild(h('span', { class: 'dim' }, t('tools.noBackups'))); return; }
      rows.forEach(([f, ts, size]) => {
        const kind = BK_FILES.find(([base]) => f.startsWith(base + '.'));
        const auto = kind && f.startsWith(kind[0] + '.auto.');
        const info = h('div', { class: 'bk-info' },
          h('div', { class: 'bk-name' }, kind ? t(kind[2]) : f, auto ? h('span', { class: 'pill info', style: 'margin-left:6px' }, t('tools.bk.auto')) : null),
          h('div', { class: 'dim bk-meta' }, fmtTime(+ts) + ' \u00B7 ' + fmtSize(+size) + (kind ? ' \u00B7 ' + f : '')));
        const row = h('div', { class: 'brow' }, info);
        if (kind && +size > 0) row.appendChild(confirmBtn(t('btn.restore'), 'btn small', async () => {
          const src = q(BK + '/' + f);
          const rr = await atomicReplace(kind[1], '[ -s ' + src + ' ] && cat ' + src, BK + '/' + f);
          if (!rr.ok) { toastErr('CFG-02', t('toast.restoreFailed', { err: errOf(rr) })); return; }
          await loadAll();
          toast(t(kind[0] === 'injector.toml' ? 'toast.restoredLive' : 'toast.restoredRestart', { name: t(kind[2]) }), false, 9000);
          if (/^keybox/.test(kind[0])) afterKeyboxChange();
          render();
        }));
        list.appendChild(row);
      });
    };
    list.appendChild(h('span', { class: 'dim' }, '\u2026'));
    loadBackups();
    return wrap;
  }

  // ---------- settings: language, theme, links ----------
  function applyTheme(theme) {
    const valid = ['system', 'light', 'dark', 'amoled'];
    const chosen = valid.includes(theme) ? theme : 'system';
    document.documentElement.setAttribute('data-theme', chosen);
    try { localStorage.setItem(THEME_KEY, chosen); } catch (e) { /* ignore */ }
    return chosen;
  }

  const lsSet = (k, v) => { try { localStorage.setItem(k, v); } catch (e) { /* storage can be unavailable */ } };
  // Write all five choices to PREFS (checked by reading it back); a failure only costs the choice on the next opening.
  async function savePrefs() {
    const p = { lang: I.getMode(), theme: document.documentElement.getAttribute('data-theme') || 'system', channel: updChannel(), pifchannel: pifChannel(), omkchannel: omkChannel() };
    Object.keys(FLAG_DEF).forEach((k) => { p[k] = flagOn(k) ? '1' : '0'; });
    p.datefmt = dateOrder(); p.datesep = dateSep();
    state.prefs = p;
    const body = 'lang=' + p.lang + '\ntheme=' + p.theme + '\nchannel=' + p.channel + '\npifchannel=' + p.pifchannel + '\nomkchannel=' + p.omkchannel +
      '\ndatefmt=' + p.datefmt + '\ndatesep=' + p.datesep +
      Object.keys(FLAG_DEF).map((k) => '\n' + k + '=' + p[k]).join('');
    const r = await confirmed(await sh('mkdir -p ' + q(HOME) + ' && chmod 700 ' + q(HOME) + "; printf '%s\\n' " + body.split('\n').map(q).join(' ') + ' > ' + q(PREFS)),
      'webui_prefs', () => fileIs(PREFS, body));
    if (!r.ok) noteErr('webui_prefs: not saved (' + r.err + '): the choice may be lost when the WebUI is opened again');
  }
  // Per-updater choices, kept in webui_prefs: "Show updates on Main" (selfmain, omkmain, pifmain) and "Check for updates
  // when the WebUI opens" (omkauto, pifauto; this WebUI's own one is the auto_check file). OMK and the providers show on
  // Main only when switched on.
  const FLAG_DEF = { selfmain: '1', omkmain: '0', omkauto: '1', pifmain: '0', pifauto: '0' };
  function flagOn(k) { const v = (state.prefs || {})[k]; return (v === '1' || v === '0' ? v : FLAG_DEF[k]) === '1'; }
  async function setFlag(k, on) { state.prefs = Object.assign({}, state.prefs || {}, { [k]: on ? '1' : '0' }); render(); await savePrefs(); }
  // the two switches of an updater card (auto: the check-at-open key, or null where the card has its own)
  function updOpts(auto, main) {
    const sw = (k, title, desc) => {
      const cb = h('input', { type: 'checkbox' });
      cb.checked = flagOn(k);
      cb.addEventListener('change', () => {
        setFlag(k, cb.checked);
        if (k === 'omkauto' && cb.checked && !state.latest) checkUpdate(true);
        if (k === 'pifauto' && cb.checked) pifAutoCheck();
      });
      return h('div', { class: 'setting-row', style: 'margin-top:10px' },
        h('div', { class: 'text' }, h('span', { class: 'lbl' }, t(title)), h('small', {}, t(desc))),
        h('label', { class: 'switch' }, cb, h('span', { class: 'slider' })));
    };
    return h('div', {}, auto ? sw(auto, 'upd.auto.title', 'opt.autoDesc') : null, sw(main, 'opt.main', 'opt.mainDesc'));
  }
  // check every installed provider at once (both channels each), quietly
  function pifAutoCheck() {
    const mods = ((state.pif || {}).mods || []).filter((m) => PIF_REPO[m.variant]);
    if (mods.some((m) => !(state.pifUpd[m.variant] || {}).release)) bg(checkPifAll(true));
  }
  // At start, after the first data: the file wins over the browser storage (which may have been wiped). A file that does
  // not exist yet is written from what the browser storage holds, so nothing chosen before is lost.
  function syncPrefs() {
    const f = state.prefs || {};
    if (!f.lang && !f.theme && !f.channel) { bg(savePrefs()); return; }
    let changed = false;
    if (f.lang && f.lang !== I.getMode()) { I.setMode(f.lang); changed = true; }
    if (f.theme && f.theme !== (document.documentElement.getAttribute('data-theme') || 'system')) applyTheme(f.theme);
    if (f.channel && UPD_CHANNELS.includes(f.channel) && f.channel !== updChannel()) lsSet(UPD_KEY, f.channel);
    if (f.pifchannel && PIF_CHANNELS.includes(f.pifchannel) && f.pifchannel !== pifChannel()) lsSet(PIF_CH_KEY, f.pifchannel);
    if (f.omkchannel && PIF_CHANNELS.includes(f.omkchannel) && f.omkchannel !== omkChannel()) lsSet(OMK_CH_KEY, f.omkchannel);
    if (changed) applyStaticI18n();
    // a file from before the Play Integrity / OMK channels: add those lines (after the file's own choices were applied)
    if (!f.pifchannel || !f.omkchannel) bg(savePrefs());
  }

  // ---- patch-date display format (Settings > Date format) ----
  // Patch dates are stored as plain YYYY-MM-DD (OMK's own format). Only how they are shown and typed on the Trust tab
  // changes here: the order (year/month/day arrangement) and the separator, both kept in webui_prefs. The phone's own
  // date picker can't be told which format to display, which is why the Trust field is a typed box with a calendar
  // button rather than a bare native date input.
  const DATE_ORDERS = ['ymd', 'dmy', 'mdy'];
  const isIso = (s) => /^\d{4}-\d{2}-\d{2}$/.test(String(s));
  function dateOrder() { const o = (state.prefs || {}).datefmt; return DATE_ORDERS.indexOf(o) >= 0 ? o : 'ymd'; }
  function dateSep() { const s = (state.prefs || {}).datesep; return (typeof s === 'string' && s.length) ? s : '-'; }
  const sanitizeSep = (s) => String(s == null ? '' : s).replace(/[=\r\n\t]/g, '').slice(0, 2);
  function fmtDate(iso) {
    if (!isIso(iso)) return '';
    const p = String(iso).split('-'), y = p[0], m = p[1], d = p[2], sep = dateSep(), o = dateOrder();
    return (o === 'dmy' ? [d, m, y] : o === 'mdy' ? [m, d, y] : [y, m, d]).join(sep);
  }
  // Read a typed date back to YYYY-MM-DD. Forgiving about the separator; a lone 4-digit group is taken as the year
  // wherever it sits (so pasting an ISO date into a day-first field still works), otherwise the order setting decides.
  function parseDate(str, order) {
    order = order || dateOrder();
    const nums = String(str).match(/\d+/g) || [];
    if (nums.length !== 3) return '';
    const mk = (y, m, d) => { const mm = +m, dd = +d; if (String(y).length !== 4 || !(mm >= 1 && mm <= 12) || !(dd >= 1 && dd <= 31)) return ''; const p2 = (n) => (n < 10 ? '0' + n : '' + n); return y + '-' + p2(mm) + '-' + p2(dd); };
    const four = nums.filter((n) => n.length === 4);
    if (four.length === 1) {
      const yi = nums.indexOf(four[0]);
      if (yi === 0) return mk(nums[0], nums[1], nums[2]);
      const rest = nums.filter((_, i) => i !== yi);
      return order === 'dmy' ? mk(four[0], rest[1], rest[0]) : mk(four[0], rest[0], rest[1]);
    }
    return order === 'dmy' ? mk(nums[2], nums[1], nums[0]) : order === 'mdy' ? mk(nums[2], nums[0], nums[1]) : mk(nums[0], nums[1], nums[2]);
  }
  function setDateFmt(order, sep) {
    const p = Object.assign({}, state.prefs || {});
    if (order !== undefined) p.datefmt = DATE_ORDERS.indexOf(order) >= 0 ? order : 'ymd';
    if (sep !== undefined) p.datesep = sanitizeSep(sep);
    state.prefs = p;
    bg(savePrefs());
  }

  function applyStaticI18n() {
    document.title = t('app.title');
    document.querySelectorAll('[data-i18n]').forEach((n) => { n.textContent = t(n.getAttribute('data-i18n')); });
  }

  function tabSettings() {
    const wrap = h('div');

    const langOpts = [['system', 'swatch swatch-system'], ['en'], ['zh']];
    const langGrid = h('div', { class: 'theme-grid' });
    langOpts.forEach(([code, swatch]) => {
      const b = h('button', { type: 'button', class: 'theme-opt' + (I.getMode() === code ? ' active' : '') },
        swatch ? h('span', { class: swatch }) : null, h('span', {}, t('lang.' + code)));
      b.addEventListener('click', () => {
        I.setMode(code);
        applyStaticI18n();
        render();
        toast(t('toast.langUpdated'));
        bg(savePrefs());
      });
      langGrid.appendChild(b);
    });
    wrap.appendChild(h('div', { class: 'card' }, h('div', { class: 'card-title' }, t('settings.langCard')),
      h('div', { class: 'setting-desc' }, t('settings.langDesc')), langGrid));

    const current = document.documentElement.getAttribute('data-theme') || 'system';
    const themeGrid = h('div', { class: 'theme-grid' });
    ['system', 'light', 'dark', 'amoled'].forEach((code) => {
      const b = h('button', { type: 'button', class: 'theme-opt' + (current === code ? ' active' : '') },
        h('span', { class: 'swatch swatch-' + code }), h('span', {}, t('theme.' + code)));
      b.addEventListener('click', () => {
        applyTheme(code);
        themeGrid.querySelectorAll('.theme-opt').forEach((x) => x.classList.remove('active'));
        b.classList.add('active');
        toast(t('toast.themeUpdated'));
        bg(savePrefs());
      });
      themeGrid.appendChild(b);
    });
    wrap.appendChild(h('div', { class: 'card' }, h('div', { class: 'card-title' }, t('settings.themeCard')),
      h('div', { class: 'setting-desc' }, t('settings.themeDesc')), themeGrid));

    // Date format: how patch dates are shown and typed on the Trust tab (order + separator). The stored value stays ISO.
    const dfOrders = [['ymd', 'datefmt.ymd'], ['dmy', 'datefmt.dmy'], ['mdy', 'datefmt.mdy']];
    const dfGrid = h('div', { class: 'theme-grid' });
    const dfPrev = h('span', { class: 'df-preview' }, fmtDate('2026-01-05'));
    const dfSep = h('input', { type: 'text', class: 'sep-input', maxlength: '2', autocomplete: 'off', autocapitalize: 'off', spellcheck: 'false', 'aria-label': t('datefmt.sep') });
    dfSep.value = dateSep();
    const dfRefresh = () => { dfGrid.querySelectorAll('.theme-opt').forEach((b, i) => b.classList.toggle('active', dfOrders[i][0] === dateOrder())); dfPrev.textContent = fmtDate('2026-01-05'); };
    dfOrders.forEach(([code, k]) => {
      const b = h('button', { type: 'button', class: 'theme-opt' + (dateOrder() === code ? ' active' : '') }, h('span', {}, t(k)));
      b.addEventListener('click', () => { setDateFmt(code, undefined); dfRefresh(); toast(t('toast.dateFmtUpdated')); });
      dfGrid.appendChild(b);
    });
    dfSep.addEventListener('input', () => { setDateFmt(undefined, dfSep.value); dfPrev.textContent = fmtDate('2026-01-05'); });
    dfSep.addEventListener('change', () => { dfSep.value = dateSep(); dfPrev.textContent = fmtDate('2026-01-05'); });
    wrap.appendChild(h('div', { class: 'card' }, h('div', { class: 'card-title' }, t('settings.dateFmtCard')),
      h('div', { class: 'setting-desc' }, t('settings.dateFmtDesc')), dfGrid,
      h('div', { class: 'df-sep-row' },
        h('label', { class: 'df-sep-field' }, h('span', { class: 'lbl' }, t('datefmt.sep')), dfSep),
        h('span', { class: 'df-prev' }, t('datefmt.preview'), ' ', dfPrev))));

    wrap.appendChild(updateCard());
    wrap.appendChild(debugCard());

    wrap.appendChild(h('div', { class: 'card' }, h('div', { class: 'card-title' }, t('settings.linksCard')),
      h('div', { class: 'setting-desc' }, t('settings.linksDesc')),
      h('div', { class: 'actions', style: 'margin-top:0' },
        h('button', { class: 'btn primary', onclick: () => openExternal(REPO_URL) }, t('link.repo')),
        h('button', { class: 'btn', onclick: () => openExternal(helpUrl('').replace(/#$/, '')) }, t('err.docs')),
        h('button', { class: 'btn', onclick: () => openExternal(UPSTREAM_URL) }, t('link.upstream')),
        h('button', { class: 'btn', onclick: () => openExternal(USER_URL) }, t('link.profile')))));
    const retire = retireCard();
    if (retire) wrap.appendChild(retire);
    return wrap;
  }

  // Play Integrity tab: what runs now (and what a reboot would change), a check of the result, then the providers.
  function tabIntegrity() {
    if (state.loading.pif) return h('div', { class: 'keep-active' }, h('div', { class: 'page-title' }, t('tab.integrity')), h('div', { class: 'card' }, checkingRow()));
    return h('div', {}, piHero(), integrityCheckCard(), piProviders(), state.pif ? piOptions() : null);
  }

  // ---------- shell ----------
  const TABS = [
    ['main', tabMain], ['omk', tabOmk], ['health', tabHealth], ['keybox', tabKeybox], ['integrity', tabIntegrity], ['targets', tabTargets], ['trust', tabTrust], ['device', tabDevice],
    ['filter', tabFilter], ['raw', tabRaw], ['tools', tabTools], ['settings', tabSettings],
  ];
  let active = 'main';

  const isLocked = () => !!state.omk && (state.omk.status === 'restart' || state.omk.status === 'missing');
  function greyOut(el) { el.classList.add('greyed'); el.setAttribute('inert', ''); el.setAttribute('aria-disabled', 'true'); }

  function render() {
    const nav = document.getElementById('nav');
    const main = document.getElementById('main');
    const keepX = nav.scrollLeft;
    nav.textContent = '';
    const hsum = hcSummary();
    const tabName = (id) => t('tab.' + id) + (id === 'health' && !hcs.running && hsum.trouble ? ' ' + (hsum.n.bad ? '❌' + hsum.n.bad : '⚠️' + hsum.n.warn) : '');
    TABS.forEach(([id]) => nav.appendChild(h('button', { class: id === active ? 'on' : '', onclick: () => { active = id; render(); } }, tabName(id))));
    nav.scrollLeft = keepX;
    // OMK status at the right of the title: one short pill, only when something needs attention (nothing while it is active)
    const hs = document.getElementById('hstat');
    hs.textContent = '';
    if (state.omk && state.omk.status !== 'active') {
      const st = state.omk.status;
      const kind = { active: 'ok', restart: 'info', inactive: 'info', missing: 'warn', error: 'bad' }[st] || 'info';
      hs.appendChild(h('span', { class: 'pill ' + kind }, (OMK_EMOJI[st] || OMK_EMOJI.error) + ' ' + t('omk.st.' + st)));
    }
    main.textContent = '';
    const banner = document.getElementById('banner');
    banner.textContent = '';
    banner.className = '';
    if (!state.cfgOk || !state.injOk) {
      const files = (!state.cfgOk ? 'config.toml ' : '') + (!state.injOk ? 'injector.toml' : '');
      banner.appendChild(h('div', {}, t('banner.cannotRead', { files: files.trim(), dir: OMK })));
      banner.className = 'show';
    }
    if (state.needReboot) {
      banner.appendChild(h('div', { class: 'actions' }, h('span', {}, t('banner.reboot')),
        confirmBtn(t('btn.rebootNow'), 'btn small', () => { sh('reboot'); })));
      banner.className = 'show';
    }
    const content = TABS.find((x) => x[0] === active)[1]();
    // Locked until OMK has started once (just installed, reboot pending) or while it is not installed:
    // everything that edits OMK is greyed out and inert. The status cards and Settings stay usable.
    const lockedByConflict = !isLocked() && conflictLocked();
    if ((isLocked() || lockedByConflict) && active !== 'settings' && active !== 'integrity' && active !== 'health' && active !== 'omk') {
      if (content.classList.contains('card')) greyOut(content);
      else Array.from(content.children).forEach((ch) => { if (!ch.classList.contains('keep-active')) greyOut(ch); });
      if (active !== 'main' && lockedByConflict) {
        main.appendChild(h('div', { class: 'card lock-note conflict-lock' }, h('p', { class: 'note' }, t('lock.conflict')),
          h('div', { class: 'actions' }, h('button', { class: 'btn primary', onclick: () => goTab('health') }, t('conflict.toHealth')))));
      } else if (active !== 'main') {
        main.appendChild(h('div', { class: 'card lock-note' }, h('p', { class: 'note' }, t(state.omk.status === 'restart' ? 'lock.restart' : 'lock.missing')),
          state.omk.status === 'restart' ? h('div', { class: 'actions' }, confirmBtn(t('btn.rebootNow'), 'btn primary', () => { sh('reboot'); })) : null));
      }
    }
    main.appendChild(content);
    maybeExpPopup();
    const on = nav.querySelector('.on');
    if (on && on.scrollIntoView) { try { on.scrollIntoView({ block: 'nearest', inline: 'center' }); } catch (e) { /* ignore */ } }
  }

  (async function init() {
    I.init();
    let theme = 'system';
    try { theme = localStorage.getItem(THEME_KEY) || 'system'; } catch (e) { /* ignore */ }
    applyTheme(theme);
    applyStaticI18n();
    perfMark('WebUI script started', performance.now());
    try { await timed('first data (1 root shell: config, version, OMK, link, props)', loadCore()); } finally {
      // The page opens with a "Loading…" notice (index.html); it goes away as soon as the first data is in, or if loading fails.
      const boot = document.getElementById('boot');
      if (boot && boot.parentNode) boot.parentNode.removeChild(boot);
    }
    syncPrefs();
    render();
    perfMark('first screen drawn', performance.now());
    // The rest loads while the page is already open (spinner at the bottom right), then the page is redrawn once.
    // The manager's module description is refreshed last, it is not needed on screen.
    bg(loadSlow().then(() => { softRender(); perfMark('everything loaded', performance.now()); }).then(() => statusSoon())
      .then(() => { if (flagOn('pifauto')) pifAutoCheck(); }));
    // OMK's own update link (raw file, not the GitHub API): an OMK update the module manager shows also shows here.
    if (state.omk && state.omk.status !== 'missing' && flagOn('omkauto')) bg(timed('background: OMK update link', checkUpdate(true)));
    bg(timed('background: companion module', loadCross()));
    bg(timed('background: RKP boot-state patch', loadRkpVb().then(() => softRender())));
    bg(timed('background: kept versions for Revert', loadPrev().then(() => softRender())));
    bg(timed('background: health check', runHealth()));
    // this WebUI's own updates, only when switched on: the last answer while it is fresh, else GitHub
    if (state.autoCheck) {
      const c = state.updCache;
      if (c && c.latest && c.v === state.selfVersion && Date.now() - (c.t || 0) < AUTO_GAP) { state.selfLatest = c.latest; softRender(); }
      else bg(timed('background: update check', checkSelfUpdate(true)));
    }
  })();
})();
