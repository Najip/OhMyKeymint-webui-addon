// Fixture test for module/autotarget.sh (the monitor that adds newly installed apps to the scoop list).
const fs = require('fs');
const os = require('os');
const path = require('path');
const assert = require('assert');
const vm = require('vm');
const { execFileSync, spawnSync } = require('child_process');
const root = path.join(__dirname, '..');
const T = require(path.join(root, 'module', 'webroot', 'toml.js'));
const SCRIPT = path.join(root, 'module', 'autotarget.sh');

// exclude.list must stay in sync with the list the WebUI uses
const ctx = { window: {} };
vm.runInNewContext(fs.readFileSync(path.join(root, 'module', 'webroot', 'data.js'), 'utf8'), ctx);
const want = Array.from(new Set(ctx.window.OMK_EXCLUDE)).sort();
const got = fs.readFileSync(path.join(root, 'module', 'exclude.list'), 'utf8').split('\n').filter(Boolean).sort();
assert.deepStrictEqual(got, want, 'module/exclude.list differs from window.OMK_EXCLUDE in data.js');

const TEMPLATE = `# header comment
version = 1

scoop = [
  "io.github.vvb2060.keyattestation",
  "com.google.android.gms",
]

[main]
enabled = true

[scoop.com.google.android.gms]
note = "kept"

[filter]
deny_packages = []
`;

function fixture(injText, pm) {
  const d = fs.mkdtempSync(path.join(os.tmpdir(), 'autotarget-'));
  const f = {
    d, adb: path.join(d, 'adb'), cfg: path.join(d, 'cfg'), pm: path.join(d, 'pm.txt'),
    xp: path.join(d, 'xposed.txt'), pl: path.join(d, 'packages.list'),
  };
  fs.mkdirSync(path.join(f.adb, 'omk_control'), { recursive: true });
  fs.mkdirSync(f.cfg, { recursive: true });
  f.inj = path.join(f.cfg, 'injector.toml');
  if (injText !== null) fs.writeFileSync(f.inj, injText);
  fs.writeFileSync(f.pm, pm.map((p) => 'package:' + p).join('\n') + '\n');
  fs.writeFileSync(f.xp, '');
  fs.writeFileSync(f.pl, 'x\n');
  f.env = Object.assign({}, process.env, {
    OMK_TEST_ADB: f.adb, OMK_TEST_CFG: f.cfg, OMK_TEST_PM: f.pm, OMK_TEST_XPOSED: f.xp,
    OMK_TEST_PKGLIST: f.pl, OMK_TEST_INTERVAL: '1',
  });
  f.sh = (cmd) => execFileSync('sh', [SCRIPT, cmd], { env: f.env, encoding: 'utf8' });
  f.scoop = () => T.getArray(fs.readFileSync(f.inj, 'utf8'), '', 'scoop');
  f.setPm = (pkgs) => fs.writeFileSync(f.pm, pkgs.map((p) => 'package:' + p).join('\n') + '\n');
  f.log = () => { try { return fs.readFileSync(path.join(f.adb, 'omk_control', 'auto_target.log'), 'utf8'); } catch (e) { return ''; } };
  return f;
}
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
let n = 0;
const ok = (m) => { n++; console.log('ok   ' + m); };

(async () => {
  // 1. first look only records the apps that exist, nothing is added
  let f = fixture(TEMPLATE, ['app.one', 'app.two']);
  f.sh('scan');
  assert.deepStrictEqual(f.scoop(), ['io.github.vvb2060.keyattestation', 'com.google.android.gms']);
  assert(fs.existsSync(path.join(f.adb, 'omk_control', 'auto_known.list')));
  ok('first run records the installed apps and adds nothing');

  // 2. a new app is added, everything else in the file is unchanged, backup made, log written
  f.setPm(['app.one', 'app.two', 'app.three']);
  f.sh('scan');
  assert.deepStrictEqual(f.scoop(), ['io.github.vvb2060.keyattestation', 'com.google.android.gms', 'app.three']);
  const after = fs.readFileSync(f.inj, 'utf8');
  assert.strictEqual(after.replace(/scoop = \[[^\]]*\]/, 'SCOOP'), TEMPLATE.replace(/scoop = \[[^\]]*\]/, 'SCOOP'), 'rest of the file must be unchanged');
  assert(/^  "app.three",$/m.test(after), 'multi-line format');
  assert.strictEqual(T.get(after, 'scoop.com.google.android.gms', 'note'), 'kept');
  assert(fs.readdirSync(path.join(f.adb, 'omk_control', 'backup')).some((x) => x.startsWith('injector.toml.auto.')), 'backup');
  assert(/ app\.three\n/.test(f.log()));
  assert(!fs.existsSync(f.inj + '.incoming.tmp'));
  ok('new app added in the same format, other tables and keys untouched, backup and log written');

  // 3. nothing new = file untouched (same mtime)
  const m1 = fs.statSync(f.inj).mtimeMs;
  f.sh('scan');
  assert.strictEqual(fs.statSync(f.inj).mtimeMs, m1);
  ok('no change when nothing is new');

  // 4. switch off: apps installed meanwhile are skipped for good, even after switching on
  fs.writeFileSync(path.join(f.adb, 'omk_control', 'auto_target'), '0\n');
  f.setPm(['app.one', 'app.two', 'app.three', 'app.off']);
  f.sh('scan');
  assert(!f.scoop().includes('app.off'));
  fs.writeFileSync(path.join(f.adb, 'omk_control', 'auto_target'), '1\n');
  f.sh('scan');
  assert(!f.scoop().includes('app.off'), 'must not add apps that were installed while off');
  f.setPm(['app.one', 'app.two', 'app.three', 'app.off', 'app.on']);
  f.sh('scan');
  assert(f.scoop().includes('app.on'));
  ok('switch off skips apps for good, switch on adds only later installs');

  // 5. excluded, Xposed, duplicates, odd names
  fs.writeFileSync(f.xp, 'app.xposed\n');
  f.setPm(['app.one', 'app.two', 'app.three', 'app.off', 'app.on', 'bin.mt.plus', 'app.xposed', 'com.google.android.gms', 'app.ok']);
  f.sh('scan');
  const s5 = f.scoop();
  assert(s5.includes('app.ok'));
  assert(!s5.includes('bin.mt.plus') && !s5.includes('app.xposed'));
  assert.strictEqual(s5.filter((x) => x === 'com.google.android.gms').length, 1);
  ok('excluded apps, Xposed modules and duplicates are not added');

  // 5b. an app the user switched off (auto_skip.list, written by the WebUI) stays off when it is reinstalled
  fs.writeFileSync(path.join(f.adb, 'omk_control', 'auto_skip.list'), 'app.again\n');
  f.setPm(['app.one', 'app.two', 'app.three', 'app.off', 'app.on', 'bin.mt.plus', 'app.xposed', 'com.google.android.gms', 'app.ok', 'app.again']);
  f.sh('scan');
  assert(!f.scoop().includes('app.again'), 'switched off by the user: must not come back on reinstall');
  fs.unlinkSync(path.join(f.adb, 'omk_control', 'auto_skip.list'));
  ok('apps the user switched off are not added again on reinstall');

  // 6. pm returns nothing (not ready): baseline kept, so the next real list does not look like a mass install
  f.setPm([]);
  f.sh('scan');
  f.setPm(['app.one', 'app.two', 'app.three', 'app.off', 'app.on', 'bin.mt.plus', 'app.xposed', 'com.google.android.gms', 'app.ok', 'app.late']);
  f.sh('scan');
  const s6 = f.scoop();
  assert(s6.includes('app.late') && !s6.includes('app.one') && !s6.includes('app.two'));
  ok('an empty package list is ignored');

  // 7. other scoop layouts
  for (const [name, text] of [
    ['single line', 'version = 1\nscoop = ["a.b", \'c.d\']\n[main]\nenabled = true\n'],
    ['empty array', 'version = 1\nscoop = []\n[main]\nenabled = true\n'],
    ['no scoop key', 'version = 1\n\n[main]\nenabled = true\n'],
    ['closing bracket with comment', 'version = 1\nscoop = [\n  "a.b", # x ] y\n  "c.d"\n] # end\n[main]\nenabled = true\n'],
    ['CRLF-free minimal', 'scoop = ["a.b"]\n'],
  ]) {
    const g = fixture(text, ['x.y']);
    g.sh('scan');
    g.setPm(['x.y', 'new.app']);
    g.sh('scan');
    const out = fs.readFileSync(g.inj, 'utf8');
    const l = T.getArray(out, '', 'scoop');
    assert(l.includes('new.app'), name + ': new app missing\n' + out);
    for (const e of ['a.b', 'c.d'].filter((x) => text.includes(x))) assert(l.includes(e), name + ': lost ' + e);
    if (text.includes('[main]')) assert.strictEqual(T.getBool(out, 'main', 'enabled'), true, name);
    assert.strictEqual(T.get(out, '', 'version'), text.includes('version') ? '1' : null, name);
  }
  ok('single-line, empty, missing and commented scoop arrays');

  // 8. no injector.toml yet (OMK never started): nothing written, apps are not queued up
  f = fixture(null, ['a.a']);
  f.sh('scan');
  f.setPm(['a.a', 'b.b']);
  f.sh('scan');
  assert(!fs.existsSync(f.inj));
  fs.writeFileSync(f.inj, TEMPLATE);
  f.sh('scan');
  assert(!f.scoop().includes('b.b'));
  ok('does nothing before OMK created injector.toml');

  // 9. broken file (unterminated array) is left alone
  const bad = 'scoop = [\n  "a.b",\n[main]\n';
  f = fixture(bad, ['a.a']);
  f.sh('scan'); f.setPm(['a.a', 'b.b']); f.sh('scan');
  assert.strictEqual(fs.readFileSync(f.inj, 'utf8'), bad);
  ok('an unreadable scoop array is never rewritten');

  // 10. the loop: start, pick up a new install, stop
  f = fixture(TEMPLATE, ['app.one']);
  f.sh('start');
  await sleep(1800);
  assert.strictEqual(f.sh('status').trim(), 'running');
  f.sh('start'); // second start must not spawn a second one
  f.setPm(['app.one', 'app.loop']);
  const t0 = new Date(Date.now() + 5000); fs.utimesSync(f.pl, t0, t0);
  await sleep(3200);
  assert(f.scoop().includes('app.loop'), 'monitor should have added app.loop');
  const pid = fs.readFileSync(path.join(f.adb, 'omk_control', 'autotarget.pid'), 'utf8').trim();
  f.sh('stop');
  await sleep(300);
  assert.strictEqual(f.sh('status').trim(), 'stopped');
  assert(!fs.existsSync(path.join(f.adb, 'omk_control', 'autotarget.pid')));
  let alive = true;
  try { process.kill(Number(pid), 0); } catch (e) { alive = false; }
  if (alive) { // a zombie nobody reaped still answers kill -0
    let st = ''; try { st = fs.readFileSync('/proc/' + pid + '/status', 'utf8'); } catch (e) { st = 'State: Z'; }
    assert(/State:\s+Z/.test(st), 'process should be gone');
  }
  ok('monitor starts once, adds an app after the package list changes, stops cleanly');

  // 11. disabling the module stops the loop
  f = fixture(TEMPLATE, ['app.one']);
  const mod = fs.mkdtempSync(path.join(os.tmpdir(), 'autotarget-mod-'));
  fs.copyFileSync(SCRIPT, path.join(mod, 'autotarget.sh'));
  const env = Object.assign({}, f.env);
  execFileSync('sh', [path.join(mod, 'autotarget.sh'), 'start'], { env });
  await sleep(1500);
  fs.writeFileSync(path.join(mod, 'disable'), '');
  await sleep(2500);
  const st = execFileSync('sh', [path.join(mod, 'autotarget.sh'), 'status'], { env, encoding: 'utf8' }).trim();
  assert.strictEqual(st, 'stopped');
  ok('monitor exits when the module is disabled');

  console.log('autotarget ok (' + n + ' checks)');
})().catch((e) => { console.error('FAIL', e.message || e); process.exit(1); });
