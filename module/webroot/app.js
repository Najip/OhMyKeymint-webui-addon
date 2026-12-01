/* OMK Control - WebUI for Oh My Keymint (config.toml / injector.toml) */
(function () {
  'use strict';

  const OMK = '/data/misc/keystore/omk';
  const CFG = OMK + '/config.toml';
  const INJ = OMK + '/injector.toml';
  const HOME = '/data/adb/omk_control';
  const BK = HOME + '/backup';
  const KB_TEE = OMK + '/keybox.xml';
  const KB_SB = OMK + '/keybox_strongbox.xml';
  const T = window.Toml;

  const state = { cfg: '', inj: '', cfgOk: false, injOk: false };

  // ---------- shell bridge ----------
  function sh(cmd) {
    return new Promise((resolve) => {
      if (typeof ksu === 'undefined' || !ksu.exec) {
        resolve({ ok: false, out: '', err: 'No KernelSU WebUI bridge (open from KernelSU / WebUI X)' });
        return;
      }
      const cb = 'cb_' + Date.now() + '_' + Math.random().toString(36).slice(2);
      window[cb] = (errno, stdout, stderr) => {
        delete window[cb];
        resolve({ ok: errno === 0, out: stdout || '', err: stderr || '' });
      };
      try { ksu.exec(cmd, '{}', cb); } catch (e) { delete window[cb]; resolve({ ok: false, out: '', err: String(e) }); }
    });
  }

  const b64 = (s) => btoa(unescape(encodeURIComponent(s)));
  const q = (p) => "'" + String(p).replace(/'/g, "'\\''") + "'";

  async function readFile(path) {
    const r = await sh('cat ' + q(path));
    return r.ok ? { ok: true, text: r.out } : { ok: false, text: '', err: r.err };
  }

  async function writeFile(path, text, opts) {
    opts = opts || {};
    const base = path.split('/').pop();
    const ts = new Date().toISOString().replace(/[:.]/g, '-');
    const cmd =
      'mkdir -p ' + q(BK) + ' && chmod 700 ' + q(HOME) + ' ' + q(BK) + '; ' +
      '[ -f ' + q(path) + ' ] && cp ' + q(path) + ' ' + q(BK + '/' + base + '.' + ts) + '; ' +
      "echo '" + b64(text) + "' | base64 -d > " + q(path + '.new') + ' && ' +
      'cat ' + q(path + '.new') + ' > ' + q(path) + '; rc=$?; rm -f ' + q(path + '.new') + '; ' +
      (opts.mode ? 'chmod ' + opts.mode + ' ' + q(path) + '; ' : '') + 'exit $rc';
    return sh(cmd);
  }

  // Atomic replace in the same folder (temp name, then one rename), as OMK's FAQ recommends
  // for keyboxes. Keeps owner/SELinux label of the old file and backs it up first.
  function atomicReplace(dest, fillCmd) {
    const tmp = dest + '.incoming.tmp';
    const name = dest.split('/').pop();
    const ts = new Date().toISOString().replace(/[:.]/g, '-');
    return sh(
      'T=' + q(tmp) + '; D=' + q(dest) + '; mkdir -p ' + q(BK) + ' && chmod 700 ' + q(HOME) + ' ' + q(BK) + '; ' +
      '( ' + fillCmd + ' ) > "$T" && chmod 600 "$T" && { ' +
      'if [ -f "$D" ]; then cp "$D" ' + q(BK + '/' + name + '.' + ts) + '; chown $(stat -c %u:%g "$D") "$T"; chcon --reference="$D" "$T" 2>/dev/null; fi; ' +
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
      if (c === null || c === undefined) continue;
      el.appendChild(typeof c === 'string' ? document.createTextNode(c) : c);
    }
    return el;
  }

  let toastTimer;
  function toast(msg, bad) {
    const t = document.getElementById('toast');
    t.textContent = msg;
    t.className = 'show' + (bad ? ' bad' : '');
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => { t.className = ''; }, 3200);
  }

  // Button that needs a second tap within 3s.
  function confirmBtn(label, cls, action) {
    let armed = false, timer;
    const b = h('button', { class: cls || 'btn' }, label);
    b.addEventListener('click', () => {
      if (!armed) {
        armed = true; b.textContent = 'Tap again to confirm';
        timer = setTimeout(() => { armed = false; b.textContent = label; }, 3000);
        return;
      }
      clearTimeout(timer); armed = false; b.textContent = label; action();
    });
    return b;
  }

  async function loadAll() {
    const [c, i] = await Promise.all([readFile(CFG), readFile(INJ)]);
    state.cfg = c.text; state.cfgOk = c.ok;
    state.inj = i.text; state.injOk = i.ok;
  }

  // ---------- form engine ----------
  // def: {file:'cfg'|'inj', section, key, label, type:'str'|'raw'|'bool'|'list', hint, options, validate}
  function buildForm(defs, extraFooter) {
    const box = h('div', { class: 'form' });
    const ctrls = [];
    defs.forEach((d) => {
      const text = d.file === 'cfg' ? state.cfg : state.inj;
      let cur, ctrl;
      if (d.type === 'bool') {
        cur = T.getBool(text, d.section, d.key);
        ctrl = h('input', { type: 'checkbox' });
        ctrl.checked = cur === null ? !!d.defaultVal : cur;
      } else if (d.type === 'list') {
        cur = T.getArray(text, d.section, d.key);
        ctrl = h('textarea', { rows: '3', placeholder: 'one package per line' });
        ctrl.value = (cur || []).join('\n');
      } else {
        cur = T.get(text, d.section, d.key);
        ctrl = h('input', { type: 'text', autocomplete: 'off', autocapitalize: 'off', spellcheck: 'false' });
        ctrl.value = cur === null ? '' : cur;
        if (d.options) {
          const id = 'dl_' + d.section + '_' + d.key;
          ctrl.setAttribute('list', id);
          box.appendChild(h('datalist', { id }, ...d.options.map((o) => h('option', { value: o }))));
        }
      }
      const missing = cur === null;
      const row = h('label', { class: 'row' + (d.type === 'bool' ? ' inline' : '') },
        h('span', { class: 'lbl' }, d.label || d.key, missing ? h('em', { class: 'dim' }, d.defaultVal !== undefined ? ' (not in file, default ' + d.defaultVal + ')' : ' (not in file)') : null),
        ctrl,
        d.hint ? h('small', {}, d.hint) : null);
      box.appendChild(row);
      ctrls.push({ d, ctrl, cur, missing });
    });

    function value(c) {
      if (c.d.type === 'bool') return c.ctrl.checked;
      if (c.d.type === 'list') return c.ctrl.value.split('\n').map((s) => s.trim()).filter(Boolean);
      return c.ctrl.value.trim();
    }

    const save = h('button', { class: 'btn primary' }, 'Save');
    save.addEventListener('click', async () => {
      let cfg = state.cfg, inj = state.inj, changed = 0, needReboot = false;
      for (const c of ctrls) {
        const v = value(c);
        // OMK: leaving "random" for another value only takes effect after a reboot.
        if ((c.d.key === 'vb_key' || c.d.key === 'vb_hash') && c.cur === 'random' && v !== 'random') needReboot = true;
        const same = c.d.type === 'bool' ? (c.missing ? v === !!c.d.defaultVal : v === c.cur)
          : c.d.type === 'list' ? JSON.stringify(v) === JSON.stringify(c.cur || [])
          : (c.missing ? v === '' : v === c.cur);
        if (same) continue;
        if (c.d.type !== 'bool' && c.d.type !== 'list' && v === '' ) {
          if (c.missing) continue;
        }
        if (c.d.validate) {
          const err = c.d.validate(v);
          if (err) { toast((c.d.label || c.d.key) + ': ' + err, true); return; }
        }
        let lit;
        if (c.d.type === 'bool') lit = v ? 'true' : 'false';
        else if (c.d.type === 'list') {
          for (const p of v) if (!T.PKG_RE.test(p)) { toast('Invalid package name: ' + p, true); return; }
          lit = T.arrayLiteral(v, false);
        } else if (c.d.type === 'raw') lit = /^-?\d+$|^(true|false)$/.test(v) ? v : T.quote(v);
        else lit = T.quote(v);
        if (c.d.file === 'cfg') cfg = T.set(cfg, c.d.section, c.d.key, lit);
        else inj = T.set(inj, c.d.section, c.d.key, lit);
        changed++;
      }
      if (!changed) { toast('Nothing changed'); return; }
      const jobs = [];
      if (cfg !== state.cfg) jobs.push(['cfg', CFG, cfg]);
      if (inj !== state.inj) jobs.push(['inj', INJ, inj]);
      for (const j of jobs) {
        const r = await writeFile(j[1], j[2]);
        if (!r.ok) { toast('Write failed: ' + r.err, true); return; }
        state[j[0]] = j[2];
      }
      if (needReboot) state.needReboot = true;
      toast('Saved ' + changed + ' change(s). Backup kept.' + (needReboot ? ' Reboot required.' : ''));
      render();
    });
    box.appendChild(h('div', { class: 'actions' }, save, extraFooter || null));
    return box;
  }

  // ---------- field definitions ----------
  const MAIN = [
    { file: 'cfg', section: 'main', key: 'log_level', type: 'str', label: 'log_level', options: ['off', 'error', 'warn', 'info', 'debug', 'trace'],
      hint: 'keymint log verbosity. debug is the default and best for bug reports. Needs a keymint restart.',
      validate: (v) => ['off', 'error', 'warn', 'info', 'debug', 'trace'].includes(v) ? '' : 'use off, error, warn, info, debug or trace' },
    { file: 'cfg', section: 'main', key: 'retire_stale_keybox_bound_keys', type: 'bool', defaultVal: true, label: 'retire_stale_keybox_bound_keys',
      hint: 'On: changing the effective TEE or StrongBox keybox deletes client keys attested under the old identity (apps may need to re-register). Off: keep those keys. Applies on the next keybox reload.' },
    { file: 'cfg', section: 'main', key: 'force_skip_system_biometric_hat_verification', type: 'bool', defaultVal: false, label: 'force_skip_system_biometric_hat_verification',
      hint: 'Insecure compatibility switch. Keep off unless diagnosing a confirmed device-specific biometric problem. Applies without a restart.' },
  ];

  const TRUST = [
    { file: 'cfg', section: 'trust', key: 'os_version', type: 'raw', label: 'os_version' },
    { file: 'cfg', section: 'trust', key: 'security_patch', type: 'str', label: 'security_patch',
      options: ['auto', 'latest'], hint: 'auto = keep build.prop, latest = 5th of this month, or YYYY-MM-DD. Hot-applied, no restart.',
      validate: (v) => /^(auto|latest|\d{4}-\d{2}-\d{2})$/.test(v) ? '' : 'use auto, latest or YYYY-MM-DD' },
    { file: 'cfg', section: 'trust', key: 'vb_key', type: 'str', label: 'vb_key', options: ['auto', 'random'],
      hint: 'auto, random or 64 hex chars. Going random -> auto needs a reboot.',
      validate: (v) => /^(auto|random|[0-9a-fA-F]{64})$/.test(v) ? '' : 'use auto, random or 64 hex chars' },
    { file: 'cfg', section: 'trust', key: 'vb_hash', type: 'str', label: 'vb_hash', options: ['auto', 'random'],
      hint: 'auto, random or 64 hex chars. Going random -> auto needs a reboot.',
      validate: (v) => /^(auto|random|[0-9a-fA-F]{64})$/.test(v) ? '' : 'use auto, random or 64 hex chars' },
    { file: 'cfg', section: 'trust', key: 'verified_boot_state', type: 'bool', label: 'verified_boot_state' },
    { file: 'cfg', section: 'trust', key: 'device_locked', type: 'bool', label: 'device_locked' },
  ];

  const DEVICE = ['brand', 'device', 'product', 'manufacturer', 'model', 'serial'].map((k) =>
    ({ file: 'cfg', section: 'device', key: k, type: 'str', label: k }))
    .concat([{ file: 'cfg', section: 'device', key: 'overrideTelephonyProperties', type: 'bool', label: 'overrideTelephonyProperties' }])
    .concat(['meid', 'imei', 'imei2'].map((k) => ({ file: 'cfg', section: 'device', key: k, type: 'str', label: k })));

  const FILTER = [
    { file: 'inj', section: 'main', key: 'enabled', type: 'bool', label: 'Injector enabled' },
    { file: 'inj', section: 'main', key: 'log_level', type: 'str', label: 'log_level', options: ['error', 'warn', 'info', 'debug', 'trace'] },
    { file: 'inj', section: 'filter', key: 'enabled', type: 'bool', label: 'Filter enabled' },
    { file: 'inj', section: 'filter', key: 'deny_packages', type: 'list', label: 'deny_packages' },
    { file: 'inj', section: 'filter', key: 'block_android_package', type: 'bool', label: 'block_android_package' },
    { file: 'inj', section: 'filter', key: 'allow_unknown_package', type: 'bool', label: 'allow_unknown_package',
      hint: 'Let callers whose package cannot be resolved pass the filter.' },
  ];

  const INTERCEPT = ['get_security_level', 'get_key_entry', 'update_subcomponent', 'list_entries', 'delete_key',
    'grant', 'ungrant', 'get_number_of_entries', 'list_entries_batched', 'get_supplementary_attestation_info']
    .map((k) => ({ file: 'inj', section: 'intercept', key: k, type: 'bool', label: k }));

  // ---------- tabs ----------
  let appCache = null;
  async function loadApps() {
    if (appCache) return appCache;
    const [all, user] = await Promise.all([sh('pm list packages'), sh('pm list packages -3')]);
    const parse = (s) => s.split('\n').map((l) => l.replace(/^package:/, '').trim()).filter(Boolean);
    const u = new Set(parse(user.out));
    appCache = parse(all.out).sort().map((p) => ({ pkg: p, user: u.has(p) }));
    return appCache;
  }

  function tabTargets() {
    const wrap = h('div');
    let list = T.getArray(state.inj, '', 'scoop');
    const missing = list === null;
    list = (list || []).slice();
    wrap.appendChild(h('p', { class: 'note' }, 'Only packages in this list are intercepted by OMK (the "scoop" list in injector.toml). Per-package [scoop.*] tables are left untouched.' +
      (missing ? ' No scoop list found yet; saving will create one.' : '')));

    const chips = h('div', { class: 'chips' });
    function drawChips() {
      chips.textContent = '';
      if (!list.length) chips.appendChild(h('span', { class: 'dim' }, 'No packages'));
      list.forEach((p, i) => chips.appendChild(h('span', { class: 'chip' }, p,
        h('button', { class: 'x', 'aria-label': 'remove', onclick: () => { list.splice(i, 1); drawChips(); } }, '×'))));
    }
    drawChips();
    wrap.appendChild(chips);

    const input = h('input', { type: 'text', placeholder: 'com.example.app', autocapitalize: 'off', spellcheck: 'false' });
    const add = (p) => {
      p = p.trim();
      if (!T.PKG_RE.test(p)) { toast('Invalid package name', true); return; }
      if (list.includes(p)) { toast('Already in list'); return; }
      list.push(p); drawChips();
    };
    wrap.appendChild(h('div', { class: 'addrow' }, input, h('button', { class: 'btn', onclick: () => { add(input.value); input.value = ''; } }, 'Add')));

    wrap.appendChild(h('div', { class: 'presets' }, h('span', { class: 'dim' }, 'Quick add: '),
      ...['com.google.android.gms', 'com.google.android.gsf', 'com.android.vending', 'io.github.vvb2060.keyattestation']
        .map((p) => h('button', { class: 'btn small', onclick: () => add(p) }, p.split('.').pop()))));

    // installed apps picker
    const pick = h('div', { class: 'picker' });
    const search = h('input', { type: 'text', placeholder: 'Search installed apps…', autocapitalize: 'off' });
    const userOnly = h('input', { type: 'checkbox' });
    userOnly.checked = true;
    const results = h('div', { class: 'results' });
    async function draw() {
      const apps = await loadApps();
      const s = search.value.trim().toLowerCase();
      results.textContent = '';
      apps.filter((a) => (!userOnly.checked || a.user) && (!s || a.pkg.toLowerCase().includes(s))).slice(0, 80)
        .forEach((a) => results.appendChild(h('button', { class: 'item' + (list.includes(a.pkg) ? ' on' : ''),
          onclick: () => { add(a.pkg); draw(); } }, a.pkg)));
      if (!results.children.length) results.appendChild(h('span', { class: 'dim' }, 'No match'));
    }
    search.addEventListener('input', draw);
    userOnly.addEventListener('change', draw);
    pick.appendChild(search);
    pick.appendChild(h('label', { class: 'inline small' }, userOnly, ' User apps only'));
    pick.appendChild(results);
    wrap.appendChild(h('details', { ontoggle: (e) => { if (e.target.open) draw(); } }, h('summary', {}, 'Pick from installed apps'), pick));

    const save = h('button', { class: 'btn primary', onclick: async () => {
      const next = T.set(state.inj, '', 'scoop', T.arrayLiteral(list, true));
      const r = await writeFile(INJ, next);
      if (!r.ok) { toast('Write failed: ' + r.err, true); return; }
      state.inj = next; toast('Saved. Restart injector to apply.'); }}, 'Save target list');
    wrap.appendChild(h('div', { class: 'actions' }, save, h('button', { class: 'btn', onclick: () => restart('injector') }, 'Restart injector')));
    return wrap;
  }

  function tabMain() {
    return h('div', {}, h('p', { class: 'note' }, 'config.toml [main].'),
      buildForm(MAIN, h('button', { class: 'btn', onclick: () => restart('keymint') }, 'Restart keymint')));
  }
  function tabTrust() {
    return h('div', {}, h('p', { class: 'note' }, 'config.toml [trust]. crypto seeds are intentionally not editable here; use Raw if you really must.'),
      buildForm(TRUST, h('button', { class: 'btn', onclick: () => restart('keymint') }, 'Restart keymint')));
  }
  function tabDevice() {
    return h('div', {}, h('p', { class: 'note' }, 'config.toml [device] identity values.'),
      buildForm(DEVICE, h('button', { class: 'btn', onclick: () => restart('keymint') }, 'Restart keymint')));
  }
  function tabFilter() {
    const adv = h('details', {}, h('summary', {}, 'Intercepted calls (advanced)'),
      h('p', { class: 'note warn' }, 'Leave these on unless you know what each does.'), buildForm(INTERCEPT));
    return h('div', {}, h('p', { class: 'note' }, 'injector.toml [main], [filter] and [intercept].'),
      buildForm(FILTER, h('button', { class: 'btn', onclick: () => restart('injector') }, 'Restart injector')), adv);
  }

  // Keybox: OMK reads /data/misc/keystore/omk/keybox.xml (TEE) and the optional
  // keybox_strongbox.xml. StrongBox follows the TEE keybox while that file is absent.
  function tabKeybox() {
    const wrap = h('div');
    wrap.appendChild(h('p', { class: 'note' }, 'TEE uses keybox.xml. StrongBox can have its own keybox_strongbox.xml; without it StrongBox follows the TEE keybox. ' +
      'OMK watches both files and reloads on change, no restart needed. Files are replaced in one step and the old one is backed up. Keybox content is never shown back.'));
    const retire = T.getBool(state.cfg, 'main', 'retire_stale_keybox_bound_keys');
    wrap.appendChild(h('p', { class: 'note warn' }, retire === false
      ? 'Key retirement is off: existing keys stay usable after a keybox change.'
      : 'Key retirement is on (default): changing a keybox deletes keys attested under the old identity, so apps may need to re-register. Change it in the Main tab.'));
    const body = h('div');
    wrap.appendChild(body);

    const slots = [
      { id: 'tee', title: 'TEE keybox', path: KB_TEE },
      { id: 'sb', title: 'StrongBox keybox (optional)', path: KB_SB },
    ];
    slots.forEach((slot) => {
      const status = h('small', { class: 'dim' }, 'Checking…');
      const xml = h('textarea', { rows: '5', placeholder: 'Paste keybox.xml here', spellcheck: 'false', autocapitalize: 'off' });
      const refresh = async () => {
        const r = await sh('stat -c "%s bytes, modified %y" ' + q(slot.path));
        status.textContent = r.ok
          ? 'Present: ' + r.out.trim().split('.')[0]
          : (slot.id === 'sb' ? 'Not set: StrongBox follows the TEE keybox' : 'No file yet (OMK seeds a bundled template on start)');
      };
      const install = confirmBtn('Install', 'btn primary', async () => {
        const x = xml.value.trim();
        if (!/<AndroidAttestation[\s>]/.test(x) || !/<Keybox[\s>]/.test(x)) { toast('That does not look like a keybox.xml', true); return; }
        const r = await atomicReplace(slot.path, "echo '" + b64(x + '\n') + "' | base64 -d");
        if (!r.ok) { toast('Install failed: ' + r.err, true); return; }
        xml.value = '';
        toast('Installed. OMK reloads it automatically.');
        refresh();
      });
      const actions = h('div', { class: 'actions' }, install);
      if (slot.id === 'sb') {
        actions.appendChild(confirmBtn('Remove (follow TEE)', 'btn', async () => {
          const name = 'keybox_strongbox.xml';
          const ts = new Date().toISOString().replace(/[:.]/g, '-');
          const r = await sh('mkdir -p ' + q(BK) + ' && chmod 700 ' + q(HOME) + ' ' + q(BK) + '; [ -f ' + q(KB_SB) + ' ] || exit 3; cp ' + q(KB_SB) + ' ' + q(BK + '/' + name + '.' + ts) + ' && rm -f ' + q(KB_SB));
          if (!r.ok) { toast('Nothing to remove or failed', true); return; }
          toast('StrongBox keybox removed, now follows TEE.');
          refresh();
        }));
      }
      body.appendChild(h('div', { class: 'card' }, h('h3', {}, slot.title), h('small', { class: 'mono' }, slot.path), h('br'), status, xml, actions));
      refresh();
    });
    return wrap;
  }

  function tabRaw() {
    const wrap = h('div');
    wrap.appendChild(h('p', { class: 'note warn' }, 'Edit the files directly. An invalid config.toml makes OMK reset it to defaults (the broken file is kept as .bak). A backup is made on every save.'));
    const sel = h('select', {}, h('option', { value: 'cfg' }, 'config.toml'), h('option', { value: 'inj' }, 'injector.toml'));
    const ta = h('textarea', { rows: '18', class: 'mono', spellcheck: 'false', autocapitalize: 'off' });
    const load = () => { ta.value = sel.value === 'cfg' ? state.cfg : state.inj; };
    sel.addEventListener('change', load); load();
    const save = confirmBtn('Save file', 'btn primary', async () => {
      const k = sel.value, path = k === 'cfg' ? CFG : INJ;
      const r = await writeFile(path, ta.value.replace(/\r\n/g, '\n'));
      if (!r.ok) { toast('Write failed: ' + r.err, true); return; }
      state[k] = ta.value; toast('Saved');
    });
    wrap.appendChild(sel); wrap.appendChild(ta);
    wrap.appendChild(h('div', { class: 'actions' }, save));
    return wrap;
  }

  function tabTools() {
    const wrap = h('div');
    wrap.appendChild(h('h3', {}, 'Restart'));
    wrap.appendChild(h('div', { class: 'actions' },
      h('button', { class: 'btn', onclick: () => restart('keymint') }, 'keymint'),
      h('button', { class: 'btn', onclick: () => restart('injector') }, 'injector'),
      h('button', { class: 'btn', onclick: () => restart('all') }, 'both')));
    wrap.appendChild(h('p', { class: 'note' }, 'Most changes only need a restart. A reboot is only needed after switching vb_key / vb_hash away from "random".'));
    wrap.appendChild(h('div', { class: 'actions' }, confirmBtn('Reboot device', 'btn', () => { sh('reboot'); })));
    wrap.appendChild(h('h3', {}, 'Backups'));
    const list = h('div', { class: 'results' });
    wrap.appendChild(list);
    (async () => {
      const r = await sh('ls -1t ' + q(BK) + ' 2>/dev/null | head -40');
      const files = r.out.split('\n').map((s) => s.trim()).filter(Boolean);
      if (!files.length) { list.appendChild(h('span', { class: 'dim' }, 'No backups yet')); return; }
      files.forEach((f) => {
        const base = f.replace(/\.\d{4}-.*$/, '');
        const target = { 'config.toml': CFG, 'injector.toml': INJ, 'keybox.xml': KB_TEE, 'keybox_strongbox.xml': KB_SB }[base] || null;
        const row = h('div', { class: 'brow' }, h('span', { class: 'mono small' }, f));
        if (target) row.appendChild(confirmBtn('Restore', 'btn small', async () => {
          const rr = await atomicReplace(target, 'cat ' + q(BK + '/' + f));
          if (!rr.ok) { toast('Restore failed: ' + rr.err, true); return; }
          await loadAll(); toast('Restored ' + base); render();
        }));
        list.appendChild(row);
      });
    })();
    wrap.appendChild(h('p', { class: 'note' }, 'Backups live in ' + BK + ' (mode 700 folder). Keybox backups are stored there too and contain private keys, treat them like a password.'));
    return wrap;
  }

  async function restart(which) {
    const r = await sh('resetprop persist.sys.omk.restart.' + which + ' 1 || touch /data/adb/omk/restart.' + which);
    toast(r.ok ? 'Restart requested: ' + which : 'Failed: ' + r.err, !r.ok);
  }

  // ---------- shell ----------
  const TABS = [
    ['targets', 'Targets', tabTargets], ['main', 'Main', tabMain], ['trust', 'Trust', tabTrust], ['device', 'Device', tabDevice],
    ['filter', 'Filter', tabFilter], ['keybox', 'Keybox', tabKeybox], ['raw', 'Raw', tabRaw], ['tools', 'Tools', tabTools],
  ];
  let active = 'targets';

  function render() {
    const nav = document.getElementById('nav');
    const main = document.getElementById('main');
    nav.textContent = '';
    TABS.forEach(([id, label]) => nav.appendChild(h('button', { class: id === active ? 'on' : '', onclick: () => { active = id; render(); } }, label)));
    main.textContent = '';
    const banner = document.getElementById('banner');
    banner.textContent = '';
    banner.className = '';
    if (!state.cfgOk || !state.injOk) {
      banner.appendChild(h('div', {}, 'Cannot read ' + (!state.cfgOk ? 'config.toml ' : '') + (!state.injOk ? 'injector.toml ' : '') +
        'in ' + OMK + '. Is Oh My Keymint installed and booted once? Missing files are created on save.'));
      banner.className = 'show';
    }
    if (state.needReboot) {
      banner.appendChild(h('div', { class: 'actions' }, h('span', {}, 'A reboot is needed for your last change to fully apply.'),
        confirmBtn('Reboot now', 'btn small', () => { sh('reboot'); })));
      banner.className = 'show';
    }
    main.appendChild(TABS.find((t) => t[0] === active)[2]());
  }

  (async function init() {
    await loadAll();
    render();
  })();
})();
