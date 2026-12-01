/* OhMyKeymint-webui-addon - WebUI for Oh My Keymint (config.toml / injector.toml) */
(function () {
  'use strict';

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

  const THEME_KEY = 'omk_control_theme';
  const REPO_URL = 'https://github.com/Najip/OhMyKeymint-webui-addon';
  const UPSTREAM_URL = 'https://github.com/qwq233/OhMyKeymint';
  const USER_URL = 'https://github.com/Najip';

  const state = { cfg: '', inj: '', cfgOk: false, injOk: false, needReboot: false, omk: null, props: {} };
  const CHECK = '/data/adb/modules/omk_control/omk_check.sh';

  // ---------- shell bridge ----------
  function sh(cmd) {
    return new Promise((resolve) => {
      if (typeof ksu === 'undefined' || !ksu.exec) {
        resolve({ ok: false, out: '', err: t('err.noBridge') });
        return;
      }
      const cb = 'cb_' + Date.now() + '_' + Math.random().toString(36).slice(2);
      window[cb] = (errno, stdout, stderr) => {
        delete window[cb];
        resolve({ ok: Number(errno) === 0, out: stdout || '', err: stderr || '' });
      };
      try { ksu.exec(cmd, '{}', cb); } catch (e) { delete window[cb]; resolve({ ok: false, out: '', err: String(e) }); }
    });
  }

  const b64 = (s) => btoa(unescape(encodeURIComponent(s)));
  const q = (p) => "'" + String(p).replace(/'/g, "'\\''") + "'";
  const stamp = () => new Date().toISOString().replace(/[:.]/g, '-');

  async function readFile(path) {
    const r = await sh('cat ' + q(path));
    return r.ok ? { ok: true, text: r.out } : { ok: false, text: '', err: r.err };
  }

  async function writeFile(path, text) {
    // OMK generates its secrets when it first creates these files; never create them from here.
    if ((path === CFG && !state.cfgOk) || (path === INJ && !state.injOk)) return { ok: false, out: '', err: t('err.waitFirstStart') };
    const base = path.split('/').pop();
    return sh(
      'mkdir -p ' + q(BK) + ' && chmod 700 ' + q(HOME) + ' ' + q(BK) + '; ' +
      '[ -f ' + q(path) + ' ] && cp ' + q(path) + ' ' + q(BK + '/' + base + '.' + stamp()) + '; ' +
      "echo '" + b64(text) + "' | base64 -d > " + q(path + '.new') + ' && ' +
      'cat ' + q(path + '.new') + ' > ' + q(path) + '; rc=$?; rm -f ' + q(path + '.new') + '; exit $rc');
  }

  // Atomic replace in the same folder (temp name, then one rename), as OMK's FAQ recommends
  // for keyboxes. Keeps owner/SELinux label of the old file and backs it up first.
  function atomicReplace(dest, fillCmd) {
    const name = dest.split('/').pop();
    return sh(
      'T=' + q(dest + '.incoming.tmp') + '; D=' + q(dest) + '; mkdir -p ' + q(BK) + ' && chmod 700 ' + q(HOME) + ' ' + q(BK) + '; ' +
      '( ' + fillCmd + ' ) > "$T" && chmod 600 "$T" && { ' +
      'if [ -f "$D" ]; then cp "$D" ' + q(BK + '/' + name + '.' + stamp()) + '; chown $(stat -c %u:%g "$D") "$T"; chcon --reference="$D" "$T" 2>/dev/null; fi; ' +
      'mv -f "$T" "$D" && { restorecon "$D" 2>/dev/null; true; }; }; rc=$?; rm -f "$T"; exit $rc');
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

  let toastTimer;
  function toast(msg, bad) {
    const el = document.getElementById('toast');
    el.textContent = msg;
    el.className = 'show' + (bad ? ' bad' : '');
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => { el.className = ''; }, 3200);
  }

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
  const PROPS_CMD = 'for k in ' + PROP_NAMES.join(' ') + '; do printf "%s=%s\\n" "$k" "$(getprop $k)"; done';

  async function loadAll() {
    const [c, i, o, pr] = await Promise.all([readFile(CFG), readFile(INJ), sh('sh ' + q(CHECK)), sh(PROPS_CMD)]);
    state.props = {};
    if (pr.out) pr.out.split('\n').forEach((l) => { const k = l.indexOf('='); if (k > 0) state.props[l.slice(0, k)] = l.slice(k + 1).trim(); });
    state.cfg = c.text; state.cfgOk = c.ok;
    state.inj = i.text; state.injOk = i.ok;
    state.omk = null;
    if (o.ok && /^OMK_STATE=/m.test(o.out)) {
      const m = {};
      o.out.split('\n').forEach((l) => { const k = l.indexOf('='); if (k > 0) m[l.slice(0, k)] = l.slice(k + 1).trim(); });
      state.omk = { state: m.OMK_STATE, source: m.OMK_SOURCE, version: m.OMK_VERSION || '?', author: m.OMK_AUTHOR || '?',
        disabled: m.OMK_DISABLED === '1', running: m.OMK_RUNNING === '1' };
    }
  }

  async function restart(which) {
    const r = await sh('resetprop persist.sys.omk.restart.' + which + ' 1 || touch /data/adb/omk/restart.' + which);
    toast(r.ok ? t('toast.restartRequested', { which }) : t('toast.restartFailed', { err: r.err }), !r.ok);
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
      let cur, ctrl, getVal, cueEl = null, wrapper = 'label';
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
      } else {
        cur = T.get(text, d.section, d.key);
        ctrl = h('input', { type: 'text', autocomplete: 'off', autocapitalize: 'off', spellcheck: 'false' });
        ctrl.value = cur === null ? '' : cur;
        if (d.prop !== undefined) {
          // Empty means "use the system value": show it as the placeholder and as a small Default line.
          const pv = d.prop ? (state.props[d.prop] || '') : '';
          ctrl.placeholder = pv;
          cueEl = h('small', { class: 'cue' }, d.prop ? t('cue.default', { v: pv || t('cue.unknown') }) : t('cue.defaultEmpty'));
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
      ctrls.push({ d, ctrl, cur, missing, label, getVal });
    });

    const save = h('button', { class: 'btn primary' }, t('btn.save'));
    save.addEventListener('click', async () => {
      let cfg = state.cfg, inj = state.inj, changed = 0, needReboot = false;
      for (const c of ctrls) {
        let v = c.getVal();
        // Device identity: empty means "use the system property value". OMK needs these keys present, so write the value.
        if (c.d.prop && v === '') { v = state.props[c.d.prop] || ''; if (v === '') continue; }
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
        if (c.d.file === 'cfg') cfg = T.set(cfg, c.d.section, c.d.key, lit);
        else inj = T.set(inj, c.d.section, c.d.key, lit);
        changed++;
      }
      if (!changed) { toast(t('toast.nothingChanged')); return; }
      const jobs = [];
      if (cfg !== state.cfg) jobs.push(['cfg', CFG, cfg]);
      if (inj !== state.inj) jobs.push(['inj', INJ, inj]);
      for (const j of jobs) {
        const r = await writeFile(j[1], j[2]);
        if (!r.ok) { toast(t('toast.writeFailed', { err: r.err }), true); return; }
        state[j[0]] = j[2];
      }
      if (needReboot) state.needReboot = true;
      toast(t(needReboot ? 'toast.savedReboot' : 'toast.saved', { n: changed }));
      render();
    });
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
    cfgDef('main', 'retire_stale_keybox_bound_keys', { type: 'bool', defaultVal: true, hintKey: 'hint.retire', labelKey: 'field.retire' }),
    cfgDef('main', 'force_skip_system_biometric_hat_verification', { type: 'bool', defaultVal: false, hintKey: 'hint.biometric', labelKey: 'field.biometric' }),
  ];

  // Trust, grouped like TEESimulator's profile editor: pick a preset or type a custom value, with the default shown below.
  const TRUST = [
    { heading: 'trust.grp.version' },
    cfgDef('trust', 'os_version', { type: 'pick', picks: ['auto'], numeric: true, defaultVal: 'auto', placeholder: '15', labelKey: 'field.osVersion', hintKey: 'hint.osVersion',
      validate: osOk, cues: { auto: { key: 'cue.osAuto', fn: osMajor } } }),
    cfgDef('trust', 'security_patch', { type: 'pick', picks: ['auto', 'latest'], defaultVal: 'auto', placeholder: 'YYYY-MM-DD', labelKey: 'field.securityPatch', hintKey: 'hint.securityPatch',
      validate: patchOk, cues: patchCues({ key: 'cue.spAuto', prop: 'ro.build.version.security_patch' }) }),
    { heading: 'trust.grp.levels', fold: true },
    cfgDef('trust', 'os_patchlevel', { type: 'pick', picks: ['auto', 'latest'], defaultVal: 'auto', placeholder: 'YYYY-MM-DD', labelKey: 'field.osPatch', validate: patchOk,
      cues: patchCues({ key: 'cue.osPatchAuto' }) }),
    cfgDef('trust', 'vendor_patchlevel', { type: 'pick', picks: ['auto', 'latest'], defaultVal: 'auto', placeholder: 'YYYY-MM-DD', labelKey: 'field.vendorPatch', validate: patchOk,
      cues: patchCues({ key: 'cue.vendorAuto', prop: 'ro.vendor.build.security_patch' }) }),
    cfgDef('trust', 'boot_patchlevel', { type: 'pick', picks: ['auto', 'latest'], defaultVal: 'auto', placeholder: 'YYYY-MM-DD', labelKey: 'field.bootPatch', validate: bootPatchOk,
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

  let appCache = null; // null = not loaded, [] = loaded (maybe empty)
  async function loadApps() {
    if (appCache) return appCache;
    const r = await sh(APPS_CMD);
    if (!r.ok && !r.out) return null;
    appCache = r.out.split('\n').filter(Boolean).map((line) => {
      const p = line.split('|');
      return { pkg: p[0], type: p[1] || 'user', installTs: parseInt(p[2] || '0', 10) || 0, usedTs: parseInt(p[3] || '0', 10) || 0 };
    }).filter((a) => a.pkg);
    return appCache;
  }

  const appUi = { search: '', showSystem: false, sortKey: 'selected', asc: true };

  // ---------- tabs ----------
  function tabTargets() {
    const wrap = h('div');
    const stored = T.getArray(state.inj, '', 'scoop');
    const list = (stored || []).slice();
    let baseline = JSON.stringify(list);

    const unsaved = h('span', { class: 'unsaved' });
    const refreshDirty = () => { unsaved.textContent = JSON.stringify(list) === baseline ? '' : t('targets.unsaved'); };

    const input = h('input', { type: 'text', placeholder: 'com.example.app', autocapitalize: 'off', spellcheck: 'false' });
    const countEl = h('span', {}, t('targets.loading'));
    const container = h('div', { class: 'app-list' });

    const add = (p) => {
      p = p.trim();
      if (!T.PKG_RE.test(p)) { toast(t('toast.invalidPkg'), true); return; }
      if (list.includes(p)) { toast(t('toast.alreadyInList')); return; }
      list.push(p); refreshDirty(); draw();
    };

    let shown = [];
    const draw = () => {
      if (appCache === null) { container.textContent = ''; return; }
      const map = new Map();
      appCache.forEach((a) => { if (appUi.showSystem || a.type === 'user' || list.includes(a.pkg)) map.set(a.pkg, a); });
      list.forEach((p) => { if (!map.has(p)) map.set(p, { pkg: p, type: 'user', installTs: 0, usedTs: 0, missing: true }); });
      const s = appUi.search.trim().toLowerCase();
      const dir = appUi.asc ? 1 : -1;
      const items = Array.from(map.values()).filter((a) => !s || a.pkg.toLowerCase().includes(s)).sort((a, b) => {
        if (appUi.sortKey === 'selected') {
          const x = list.includes(a.pkg), y = list.includes(b.pkg);
          if (x !== y) return (x ? -1 : 1) * dir;
        } else if (appUi.sortKey === 'install' && a.installTs !== b.installTs) return (a.installTs - b.installTs) * dir;
        else if (appUi.sortKey === 'used' && a.usedTs !== b.usedTs) return (a.usedTs - b.usedTs) * dir;
        else if (appUi.sortKey === 'name') return a.pkg.localeCompare(b.pkg) * dir;
        return a.pkg.localeCompare(b.pkg);
      });
      shown = items;
      countEl.textContent = t('targets.count', { n: items.length, e: list.length });
      container.textContent = '';
      if (!items.length) { container.appendChild(h('div', { class: 'setting-desc' }, t('targets.noMatch'))); return; }
      items.forEach((a) => {
        const cb = h('input', { type: 'checkbox' });
        cb.checked = list.includes(a.pkg);
        cb.addEventListener('change', () => {
          const i = list.indexOf(a.pkg);
          if (cb.checked && i < 0) list.push(a.pkg);
          if (!cb.checked && i >= 0) list.splice(i, 1);
          refreshDirty();
          countEl.textContent = t('targets.count', { n: items.length, e: list.length });
        });
        const badges = [];
        if (a.type === 'sys') badges.push(h('span', { class: 'pill info' }, t('targets.system')));
        if (a.missing) badges.push(h('span', { class: 'pill warn' }, t('targets.notInstalled')));
        container.appendChild(h('div', { class: 'app-item' },
          h('div', { class: 'info' }, h('div', { class: 'app-pkg' }, a.pkg), badges.length ? h('div', { class: 'badges' }, ...badges) : null),
          h('label', { class: 'switch' }, cb, h('span', { class: 'slider' }))));
      });
    };

    // card 1: note, manual add, quick add, actions
    const save = h('button', { class: 'btn primary', onclick: async () => {
      const next = T.set(state.inj, '', 'scoop', T.arrayLiteral(list, true));
      const r = await writeFile(INJ, next);
      if (!r.ok) { toast(t('toast.writeFailed', { err: r.err }), true); return; }
      state.inj = next;
      baseline = JSON.stringify(list);
      refreshDirty();
      toast(t('toast.targetsSaved'));
    } }, t('targets.save'));

    wrap.appendChild(h('div', { class: 'card' },
      h('p', { class: 'note' }, t('targets.note') + (stored === null ? ' ' + t('targets.noList') : '')),
      h('div', { class: 'card-title' }, t('targets.manual')),
      h('div', { class: 'addrow' }, input, h('button', { class: 'btn', onclick: () => { add(input.value); input.value = ''; } }, t('btn.add'))),
      h('div', { class: 'presets' }, h('span', { class: 'dim' }, t('targets.quick')),
        ...['com.google.android.gms', 'com.google.android.gsf', 'com.android.vending', 'io.github.vvb2060.keyattestation']
          .map((p) => h('button', { class: 'btn small', onclick: () => add(p) }, p.split('.').pop()))),
      h('div', { class: 'actions' }, save, restartInjectorBtn(), unsaved)));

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
    const selectAll = () => {
      let n = 0;
      shown.forEach((a) => { if (!a.missing && !list.includes(a.pkg)) { list.push(a.pkg); n++; } });
      refreshDirty(); draw();
      toast(t('targets.selectedN', { n }));
    };
    const deselectUnnecessary = async (btn) => {
      if (!list.length) { toast(t('targets.nothingToDeselect')); return; }
      btn.disabled = true;
      const names = list.filter((p) => T.PKG_RE.test(p));
      // Xposed/LSPosed modules: the APK ships xposed_init or xposed/module.prop (same check as Tricky Addon).
      const r = await sh('for p in ' + names.join(' ') + '; do a=$(pm path "$p" 2>/dev/null | head -n 1 | cut -d: -f2); ' +
        '[ -n "$a" ] && unzip -l "$a" 2>/dev/null | grep -qE "xposed_init|xposed/module.prop" && echo "$p"; done');
      const drop = new Set((window.OMK_EXCLUDE || []).concat(r.out.split('\n').map((x) => x.trim()).filter(Boolean)));
      const before = list.length;
      for (let i = list.length - 1; i >= 0; i--) if (drop.has(list[i])) list.splice(i, 1);
      btn.disabled = false;
      refreshDirty(); draw();
      toast(t('targets.deselectedN', { n: before - list.length }));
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

    wrap.appendChild(h('div', { class: 'card' },
      h('div', { class: 'card-title' }, t('targets.listTitle')),
      h('div', { class: 'presets list-actions' }, bSel, bUnn, bRef),
      search,
      h('div', { class: 'filter-row' }, countEl, h('label', {}, h('span', {}, t('targets.showSystem')), sys)),
      h('div', { class: 'sort-row' }, sortSel, dirBtn),
      container));

    loadApps().then((apps) => {
      if (apps === null) { countEl.textContent = t('targets.couldNotList'); appCache = null; return; }
      draw();
    });
    return wrap;
  }

  function tabMain() {
    return h('div', { class: 'card' }, h('p', { class: 'note' }, t('main.note')), buildForm(MAIN, restartKeymintBtn()));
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
  // OMK reads keybox.xml (TEE) and the optional keybox_strongbox.xml; StrongBox follows TEE while that file is absent.
  // Sources, as in Tricky Addon: AOSP, a public keybox repository (embedded page), custom URL sources, a local file.
  const KB_SLOTS = [
    { id: 'tee', path: KB_TEE, titleKey: 'keybox.tee' },
    { id: 'sb', path: KB_SB, titleKey: 'keybox.sb' },
  ];
  const REPO_KB_URL = 'https://keybox.kowx712.cc';
  const KB_SRC_KEY = 'omk_control_kb_sources';
  const KB_DEFAULT_SOURCES = [{ name: 'Addon', url: 'https://raw.githubusercontent.com/KOWX712/Tricky-Addon-Update-Target-List/keybox/.extra', decode: 'hexb64' }];
  const kbUi = { target: 'tee' }; // tee | sb | both

  function kbSources() {
    try {
      const v = JSON.parse(localStorage.getItem(KB_SRC_KEY) || 'null');
      if (Array.isArray(v)) return v.filter((e) => e && e.name && /^https:\/\//i.test(e.url || ''));
    } catch (e) { /* use defaults */ }
    return KB_DEFAULT_SOURCES.slice();
  }
  function kbSaveSources(list) { try { localStorage.setItem(KB_SRC_KEY, JSON.stringify(list)); } catch (e) { /* ignore */ } }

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

  async function kbFetch(url) {
    if (!/^https:\/\//i.test(url)) throw new Error(t('keybox.httpsOnly'));
    try {
      const r = await fetch(url, { cache: 'no-store' });
      if (!r.ok) throw new Error('HTTP ' + r.status);
      return await r.text();
    } catch (e) {
      const r = await sh('curl -fsSL --connect-timeout 10 ' + q(url));
      if (r.ok && r.out.trim()) return r.out;
      throw new Error(t('keybox.fetchFailed', { err: String(e && e.message || e) }));
    }
  }

  function tabKeybox() {
    const wrap = h('div');
    const statusEls = {};
    const refreshStatus = () => KB_SLOTS.forEach(async (slot) => {
      const r = await sh('stat -c "%s bytes, modified %y" ' + q(slot.path));
      statusEls[slot.id].textContent = r.ok
        ? t('keybox.present', { info: r.out.trim().split('.')[0] })
        : t(slot.id === 'sb' ? 'keybox.sbNone' : 'keybox.teeNone');
    });
    const targets = () => (kbUi.target === 'both' ? KB_SLOTS : KB_SLOTS.filter((x) => x.id === kbUi.target));

    // Writes the normalized keybox to the chosen slot(s).
    async function applyKeybox(rawText, slots) {
      let xml;
      try { xml = kbNormalize(rawText); } catch (e) { toast(e.message || t('keybox.badXml'), true); return false; }
      for (const slot of slots) {
        const r = await atomicReplace(slot.path, "echo '" + b64(xml) + "' | base64 -d");
        if (!r.ok) { toast(t('keybox.installFailed', { err: r.err }), true); return false; }
      }
      toast(t('keybox.installed'));
      refreshStatus();
      return true;
    }
    async function applyFromUrl(url, decode) {
      toast(t('keybox.fetching'));
      try { await applyKeybox(kbDecode(await kbFetch(url), decode || 'none'), targets()); }
      catch (e) { toast(t('keybox.fetchFailed', { err: String(e && e.message || e) }), true); }
    }

    // ---- intro
    wrap.appendChild(h('div', { class: 'card' }, h('p', { class: 'note' }, t('keybox.note')),
      h('p', { class: 'note warn' }, T.getBool(state.cfg, 'main', 'retire_stale_keybox_bound_keys') === false ? t('keybox.retireOff') : t('keybox.retireOn'))));

    // ---- choose where to apply
    const segBtns = {};
    const seg = h('div', { class: 'presets seg' });
    [['tee', 'keybox.applyTee'], ['sb', 'keybox.applySb'], ['both', 'keybox.applyBoth']].forEach((o) => {
      segBtns[o[0]] = h('button', { class: 'btn small' + (kbUi.target === o[0] ? ' primary' : ''), onclick: () => {
        kbUi.target = o[0];
        Object.keys(segBtns).forEach((k) => { segBtns[k].className = 'btn small' + (k === kbUi.target ? ' primary' : ''); });
      } }, t(o[1]));
      seg.appendChild(segBtns[o[0]]);
    });

    // ---- sources
    const srcBox = h('div', { class: 'src-list' });
    const editor = h('div', { class: 'src-editor' });
    const drawSources = () => {
      srcBox.textContent = '';
      srcBox.appendChild(h('button', { class: 'btn', onclick: async () => {
        let text;
        try { text = atob(window.OMK_AOSP_B64 || ''); } catch (e) { text = ''; }
        if (!text) { toast(t('keybox.badXml'), true); return; }
        if (await applyKeybox(text, targets())) toast(t('keybox.aospSet'));
      } }, t('keybox.srcAosp')));
      srcBox.appendChild(h('button', { class: 'btn', onclick: () => openRepo() }, t('keybox.srcRepo')));
      kbSources().forEach((e, i) => srcBox.appendChild(h('span', { class: 'src-item' },
        h('button', { class: 'btn', onclick: () => applyFromUrl(e.url, e.decode) }, e.name),
        h('button', { class: 'btn small', 'aria-label': t('keybox.srcEdit'), onclick: () => openEditor(i) }, '✎'))));
      const file = h('input', { type: 'file', accept: '.xml,text/xml,application/xml', style: 'display:none' });
      file.addEventListener('change', async () => {
        const f = file.files && file.files[0];
        if (!f) return;
        try { await applyKeybox(await f.text(), targets()); } catch (e) { toast(t('keybox.badXml'), true); }
        file.value = '';
      });
      srcBox.appendChild(h('button', { class: 'btn', onclick: () => file.click() }, t('keybox.srcFile')));
      srcBox.appendChild(file);
      srcBox.appendChild(h('button', { class: 'btn', onclick: () => openEditor(-1) }, t('keybox.srcAdd')));
    };
    function openEditor(idx) {
      const all = kbSources();
      const cur = idx >= 0 ? all[idx] : { name: '', url: '', decode: 'none' };
      const name = h('input', { type: 'text', placeholder: t('keybox.srcName'), autocapitalize: 'off', spellcheck: 'false' });
      const url = h('input', { type: 'url', placeholder: 'https://raw.githubusercontent.com/...', autocapitalize: 'off', spellcheck: 'false' });
      const dec = h('select', {}, h('option', { value: 'none' }, t('keybox.decNone')), h('option', { value: 'base64' }, 'base64'), h('option', { value: 'hexb64' }, t('keybox.decHexB64')));
      name.value = cur.name; url.value = cur.url; dec.value = cur.decode || 'none';
      editor.textContent = '';
      const close = () => { editor.textContent = ''; };
      editor.appendChild(h('div', { class: 'card-title' }, t(idx >= 0 ? 'keybox.srcEdit' : 'keybox.srcAdd')));
      editor.appendChild(h('div', { class: 'field' }, name, url, dec));
      const actions = h('div', { class: 'actions' },
        h('button', { class: 'btn primary', onclick: () => {
          const nm = name.value.trim(), u = url.value.trim();
          if (!nm || !/^https:\/\//i.test(u)) { toast(t('keybox.srcInvalid'), true); return; }
          const next = all.slice();
          const e = { name: nm, url: u, decode: dec.value };
          if (idx >= 0) next[idx] = e; else next.push(e);
          kbSaveSources(next); close(); drawSources();
        } }, t('btn.save')),
        h('button', { class: 'btn', onclick: close }, t('btn.cancel')));
      if (idx >= 0) actions.appendChild(h('button', { class: 'btn', onclick: () => { kbSaveSources(all.filter((_, j) => j !== idx)); close(); drawSources(); } }, t('keybox.srcRemove')));
      editor.appendChild(actions);
    }

    // ---- public repository page (embedded, same handshake protocol as Tricky Addon)
    function openRepo() {
      const chosen = targets();
      const overlay = h('div', { class: 'repo-overlay' });
      const iframe = h('iframe', { class: 'repo-frame', src: REPO_KB_URL, allow: 'clipboard-read *; clipboard-write *' });
      let timer = null;
      const stop = () => { if (timer) { clearInterval(timer); timer = null; } window.removeEventListener('message', onMsg); overlay.remove(); };
      const ping = () => { try { iframe.contentWindow.postMessage({ type: 'handshake' }, REPO_KB_URL); } catch (e) { /* not loaded yet */ } };
      function onMsg(ev) {
        if (ev.origin !== REPO_KB_URL || ev.source !== iframe.contentWindow || !ev.data) return;
        if (ev.data.type === 'handshake_ack') { if (timer) { clearInterval(timer); timer = null; } return; }
        if (ev.data.type === 'error') { stop(); toast(t('keybox.repoError'), true); return; }
        if (ev.data.type === 'download' && typeof ev.data.url === 'string') {
          stop();
          toast(t('keybox.fetching'));
          kbFetch(ev.data.url).then((txt) => applyKeybox(txt, chosen)).catch((e) => toast(String(e && e.message || e), true));
        }
      }
      window.addEventListener('message', onMsg);
      iframe.addEventListener('load', () => { ping(); if (!timer) timer = setInterval(ping, 500); });
      overlay.appendChild(h('button', { class: 'repo-close', 'aria-label': t('btn.close'), onclick: stop }, '✕'));
      overlay.appendChild(iframe);
      document.body.appendChild(overlay);
    }

    wrap.appendChild(h('div', { class: 'card' },
      h('div', { class: 'card-title' }, t('keybox.chooseTitle')),
      h('p', { class: 'note' }, t('keybox.chooseNote')),
      h('div', { class: 'dim small-label' }, t('keybox.applyTo')), seg,
      h('div', { class: 'dim small-label' }, t('keybox.sources')), srcBox, editor,
      h('p', { class: 'note warn' }, t('keybox.srcWarn'))));
    drawSources();

    // ---- the two slots: status, paste, remove
    KB_SLOTS.forEach((slot) => {
      const status = h('small', { class: 'dim' }, t('keybox.checking'));
      statusEls[slot.id] = status;
      const xml = h('textarea', { rows: '4', placeholder: t('keybox.paste'), spellcheck: 'false', autocapitalize: 'off', class: 'mono' });
      const install = confirmBtn(t('btn.install'), 'btn primary', async () => {
        if (await applyKeybox(xml.value, [slot])) xml.value = '';
      });
      const actions = h('div', { class: 'actions' }, install);
      if (slot.id === 'sb') {
        actions.appendChild(confirmBtn(t('keybox.remove'), 'btn', async () => {
          const r = await sh('mkdir -p ' + q(BK) + ' && chmod 700 ' + q(HOME) + ' ' + q(BK) + '; [ -f ' + q(KB_SB) + ' ] || exit 3; cp ' + q(KB_SB) + ' ' + q(BK + '/keybox_strongbox.xml.' + stamp()) + ' && rm -f ' + q(KB_SB));
          if (!r.ok) { toast(t('keybox.removeFailed'), true); return; }
          toast(t('keybox.removed'));
          refreshStatus();
        }));
      }
      wrap.appendChild(h('div', { class: 'card' }, h('div', { class: 'card-title' }, t(slot.titleKey)), h('div', { class: 'mono dim' }, slot.path), status,
        h('details', { class: 'grp' }, h('summary', {}, t('keybox.pasteTitle')), xml, actions)));
    });
    refreshStatus();
    return wrap;
  }

  function tabRaw() {
    const wrap = h('div', { class: 'card' });
    wrap.appendChild(h('p', { class: 'note warn' }, t('raw.warn')));
    const sel = h('select', {}, h('option', { value: 'cfg' }, 'config.toml'), h('option', { value: 'inj' }, 'injector.toml'));
    const ta = h('textarea', { rows: '18', class: 'mono', spellcheck: 'false', autocapitalize: 'off' });
    const load = () => { ta.value = sel.value === 'cfg' ? state.cfg : state.inj; };
    sel.addEventListener('change', load); load();
    const save = confirmBtn(t('btn.saveFile'), 'btn primary', async () => {
      const k = sel.value, path = k === 'cfg' ? CFG : INJ;
      const r = await writeFile(path, ta.value.replace(/\r\n/g, '\n'));
      if (!r.ok) { toast(t('toast.writeFailed', { err: r.err }), true); return; }
      state[k] = ta.value; toast(t('toast.saveFileDone'));
    });
    wrap.appendChild(sel); wrap.appendChild(h('div', { style: 'height:8px' })); wrap.appendChild(ta);
    wrap.appendChild(h('div', { class: 'actions' }, save));
    return wrap;
  }

  function tabTools() {
    const wrap = h('div');
    wrap.appendChild(h('div', { class: 'card' },
      h('div', { class: 'card-title' }, t('tools.restart')),
      h('div', { class: 'actions', style: 'margin-top:0' },
        h('button', { class: 'btn', onclick: () => restart('keymint') }, t('btn.keymint')),
        h('button', { class: 'btn', onclick: () => restart('injector') }, t('btn.injector')),
        h('button', { class: 'btn', onclick: () => restart('all') }, t('btn.both'))),
      h('p', { class: 'note', style: 'margin-top:10px' }, t('tools.rebootNote')),
      h('div', { class: 'actions', style: 'margin-top:0' }, confirmBtn(t('btn.rebootDevice'), 'btn', () => { sh('reboot'); }))));

    const list = h('div', { class: 'results' });
    wrap.appendChild(h('div', { class: 'card' }, h('div', { class: 'card-title' }, t('tools.backups')), list,
      h('p', { class: 'note', style: 'margin-top:10px' }, t('tools.backupNote', { dir: BK }))));
    (async () => {
      const r = await sh('ls -1t ' + q(BK) + ' 2>/dev/null | head -40');
      const files = r.out.split('\n').map((s) => s.trim()).filter(Boolean);
      if (!files.length) { list.appendChild(h('span', { class: 'dim' }, t('tools.noBackups'))); return; }
      files.forEach((f) => {
        const base = f.replace(/\.\d{4}-.*$/, '');
        const target = { 'config.toml': CFG, 'injector.toml': INJ, 'keybox.xml': KB_TEE, 'keybox_strongbox.xml': KB_SB }[base] || null;
        const row = h('div', { class: 'brow' }, h('span', { class: 'mono' }, f));
        if (target) row.appendChild(confirmBtn(t('btn.restore'), 'btn small', async () => {
          const rr = await atomicReplace(target, 'cat ' + q(BK + '/' + f));
          if (!rr.ok) { toast(t('toast.restoreFailed', { err: rr.err }), true); return; }
          await loadAll(); toast(t('toast.restored', { name: base })); render();
        }));
        list.appendChild(row);
      });
    })();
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

  function applyStaticI18n() {
    document.title = t('app.title');
    document.querySelectorAll('[data-i18n]').forEach((n) => { n.textContent = t(n.getAttribute('data-i18n')); });
  }

  function tabSettings() {
    const wrap = h('div');

    const langOpts = [['system', 'swatch swatch-system'], ['en'], ['zh'], ['id']];
    const langGrid = h('div', { class: 'theme-grid' });
    langOpts.forEach(([code, swatch]) => {
      const b = h('button', { type: 'button', class: 'theme-opt' + (I.getMode() === code ? ' active' : '') },
        swatch ? h('span', { class: swatch }) : null, h('span', {}, t('lang.' + code)));
      b.addEventListener('click', () => {
        I.setMode(code);
        applyStaticI18n();
        render();
        toast(t('toast.langUpdated'));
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
      });
      themeGrid.appendChild(b);
    });
    wrap.appendChild(h('div', { class: 'card' }, h('div', { class: 'card-title' }, t('settings.themeCard')),
      h('div', { class: 'setting-desc' }, t('settings.themeDesc')), themeGrid));

    wrap.appendChild(h('div', { class: 'card' }, h('div', { class: 'card-title' }, t('settings.linksCard')),
      h('div', { class: 'setting-desc' }, t('settings.linksDesc')),
      h('div', { class: 'actions', style: 'margin-top:0' },
        h('button', { class: 'btn primary', onclick: () => openExternal(REPO_URL) }, t('link.repo')),
        h('button', { class: 'btn', onclick: () => openExternal(UPSTREAM_URL) }, t('link.upstream')),
        h('button', { class: 'btn', onclick: () => openExternal(USER_URL) }, t('link.profile')))));
    return wrap;
  }

  // ---------- shell ----------
  const TABS = [
    ['targets', tabTargets], ['main', tabMain], ['trust', tabTrust], ['device', tabDevice],
    ['filter', tabFilter], ['keybox', tabKeybox], ['raw', tabRaw], ['tools', tabTools], ['settings', tabSettings],
  ];
  let active = 'targets';

  function renderOmk() {
    const box = document.getElementById('omk');
    box.textContent = '';
    const o = state.omk;
    if (!o) return;
    let kind = 'warn', text;
    if (o.state === 'ok') {
      kind = o.source === 'pending' ? 'info' : 'ok';
      text = t('omk.ok', { version: o.version }) + ' ' + (o.source === 'pending' ? t('omk.pending') : t(o.running ? 'omk.running' : 'omk.notRunning'));
      if (o.disabled) text += ' ' + t('omk.disabled');
    } else if (o.state === 'fork') text = t('omk.fork', { author: o.author });
    else if (o.state === 'unverified') text = t('omk.unverified');
    else text = t('omk.missing');
    box.appendChild(h('div', { class: 'status ' + kind }, text));
  }

  function render() {
    const nav = document.getElementById('nav');
    const main = document.getElementById('main');
    nav.textContent = '';
    TABS.forEach(([id]) => nav.appendChild(h('button', { class: id === active ? 'on' : '', onclick: () => { active = id; render(); } }, t('tab.' + id))));
    main.textContent = '';
    renderOmk();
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
    main.appendChild(TABS.find((x) => x[0] === active)[1]());
    const on = nav.querySelector('.on');
    if (on && on.scrollIntoView) { try { on.scrollIntoView({ block: 'nearest', inline: 'center' }); } catch (e) { /* ignore */ } }
  }

  (async function init() {
    I.init();
    let theme = 'system';
    try { theme = localStorage.getItem(THEME_KEY) || 'system'; } catch (e) { /* ignore */ }
    applyTheme(theme);
    applyStaticI18n();
    await loadAll();
    render();
  })();
})();
