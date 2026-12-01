/* OMK Control - WebUI for Oh My Keymint (config.toml / injector.toml) */
(function () {
  'use strict';

  const OMK = '/data/misc/keystore/omk';
  const CFG = OMK + '/config.toml';
  const INJ = OMK + '/injector.toml';
  const HOME = '/data/adb/omk_control';
  const BK = HOME + '/backup';
  const KBCONF = HOME + '/keybox_paths.conf';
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
  const SAFE_PATH = /^\/[A-Za-z0-9_.\/-]+$/;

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
        ctrl.checked = !!cur;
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
        h('span', { class: 'lbl' }, d.label || d.key, missing ? h('em', { class: 'dim' }, ' (not in file)') : null),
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
        const same = c.d.type === 'bool' ? (c.missing ? false : v === c.cur)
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

  // Keybox: destination paths are user-defined because they are not part of OMK's documented config.
  function tabKeybox() {
    const wrap = h('div');
    wrap.appendChild(h('p', { class: 'note' }, 'Install keybox XML files to the paths you set for each slot (e.g. a separate StrongBox keybox). ' +
      'Check the OMK README for the exact paths your version reads; this addon does not guess them. Keybox content is never shown back.'));
    const slots = [['default', 'Default / TEE keybox'], ['strongbox', 'StrongBox keybox']];
    const body = h('div');
    wrap.appendChild(body);
    (async () => {
      const conf = (await readFile(KBCONF)).text;
      const paths = {};
      conf.split('\n').forEach((l) => { const m = l.match(/^(\w+)=(.*)$/); if (m) paths[m[1]] = m[2].trim(); });
      for (const [id, title] of slots) {
        const pathIn = h('input', { type: 'text', placeholder: '/data/.../keybox.xml', autocapitalize: 'off', spellcheck: 'false' });
        pathIn.value = paths[id] || '';
        const status = h('small', { class: 'dim' }, '');
        const xml = h('textarea', { rows: '5', placeholder: 'Paste keybox.xml here', spellcheck: 'false' });
        const refresh = async () => {
          const p = pathIn.value.trim();
          if (!SAFE_PATH.test(p) || p.includes('..')) { status.textContent = 'Set a valid absolute path'; return; }
          const r = await sh('stat -c "%s bytes, modified %y" ' + q(p));
          status.textContent = r.ok ? 'Present: ' + r.out.trim().split('.')[0] : 'No file at this path yet';
        };
        const savePath = async () => {
          const p = pathIn.value.trim();
          if (p && (!SAFE_PATH.test(p) || p.includes('..'))) { toast('Invalid path', true); return false; }
          paths[id] = p;
          const text = Object.keys(paths).map((k) => k + '=' + paths[k]).join('\n') + '\n';
          const r = await writeFile(KBCONF, text, { mode: '600' });
          if (!r.ok) { toast('Could not save path: ' + r.err, true); return false; }
          return true;
        };
        const install = h('button', { class: 'btn primary', onclick: async () => {
          const p = pathIn.value.trim();
          if (!SAFE_PATH.test(p) || p.includes('..')) { toast('Set a valid absolute path first', true); return; }
          const x = xml.value.trim();
          if (!/<AndroidAttestation[\s>]/.test(x) || !/<Keybox[\s>]/.test(x)) { toast('That does not look like a keybox.xml', true); return; }
          if (!(await savePath())) return;
          const r = await writeFile(p, x + '\n', { mode: '600' });
          if (!r.ok) { toast('Install failed: ' + r.err, true); return; }
          xml.value = ''; toast('Keybox installed (old one backed up). Restart keymint.'); refresh();
        } }, 'Install');
        body.appendChild(h('div', { class: 'card' }, h('h3', {}, title), h('label', { class: 'row' }, h('span', { class: 'lbl' }, 'Path'), pathIn), status, xml,
          h('div', { class: 'actions' }, install, h('button', { class: 'btn', onclick: async () => { if (await savePath()) { toast('Path saved'); refresh(); } } }, 'Save path only'))));
        refresh();
      }
      body.appendChild(h('div', { class: 'actions' }, h('button', { class: 'btn', onclick: () => restart('keymint') }, 'Restart keymint')));
    })();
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
        const target = base === 'config.toml' ? CFG : base === 'injector.toml' ? INJ : null;
        const row = h('div', { class: 'brow' }, h('span', { class: 'mono small' }, f));
        if (target) row.appendChild(confirmBtn('Restore', 'btn small', async () => {
          const rr = await sh('cp ' + q(target) + ' ' + q(BK + '/' + base + '.pre-restore') + '; cat ' + q(BK + '/' + f) + ' > ' + q(target));
          if (!rr.ok) { toast('Restore failed: ' + rr.err, true); return; }
          await loadAll(); toast('Restored ' + base); render();
        }));
        list.appendChild(row);
      });
    })();
    wrap.appendChild(h('p', { class: 'note' }, 'Backups live in ' + BK + '. Keybox backups are stored there too (mode 700 folder).'));
    return wrap;
  }

  async function restart(which) {
    const r = await sh('resetprop persist.sys.omk.restart.' + which + ' 1 || touch /data/adb/omk/restart.' + which);
    toast(r.ok ? 'Restart requested: ' + which : 'Failed: ' + r.err, !r.ok);
  }

  // ---------- shell ----------
  const TABS = [
    ['targets', 'Targets', tabTargets], ['trust', 'Trust', tabTrust], ['device', 'Device', tabDevice],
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
