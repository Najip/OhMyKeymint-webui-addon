// shSpawn in app.js: KernelSU's ksu.spawn calls back as <name>.stdout.emit('data', line), <name>.stderr.emit(...),
// <name>.emit('exit', code) and then, for code != 0, <name>.emit('error', err) (WebViewInterface.kt). Checked with a fake
// manager that calls back the same way, later (as the real one does, from the UI thread).
const fs = require('fs');
const path = require('path');
const assert = require('assert');
const app = fs.readFileSync(path.join(__dirname, '..', 'module', 'webroot', 'app.js'), 'utf8');
const start = app.indexOf('  const hasSpawn = ');
const end = app.indexOf('\n  }\n', app.indexOf('  function shSpawn(')) + 4;
assert.ok(start > 0 && end > start, 'shSpawn not found in app.js');
global.window = global;
const make = new Function(app.slice(start, end) + '\nreturn { hasSpawn, shSpawn };');

(async () => {
  global.ksu = { exec() {} };
  let { shSpawn } = make();
  assert.strictEqual(await shSpawn('true'), null, 'no ksu.spawn: null (the caller falls back)');

  const calls = [];
  global.ksu = { spawn(cmd, args, opts, name) {
    calls.push([cmd, args, opts]);
    const cb = global[name];
    setTimeout(() => {
      if (cmd === 'quiet') return;   // never answers
      cb.stdout.emit('data', 'line 1'); cb.stderr.emit('data', 'warn'); cb.stdout.emit('data', '');
      cb.stdout.emit('data', 'line 3');
      const code = cmd === 'fail' ? 2 : 0;
      cb.emit('exit', code);
      if (code) cb.emit('error', Object.assign(new Error('warn'), { exitCode: code }));
    }, 5);
  } };
  ({ shSpawn } = make());
  const seen = [];
  const r = await shSpawn("echo 'a b'", (w, l) => seen.push(w + ':' + l));
  assert.deepStrictEqual(calls[0], ["echo 'a b'", '[]', '{}'], 'the whole command, no args (they would be joined unquoted)');
  assert.deepStrictEqual(r, { ok: true, code: 0, out: 'line 1\n\nline 3', err: 'warn' });
  assert.deepStrictEqual(seen, ['out:line 1', 'err:warn', 'out:', 'out:line 3'], 'every line as it comes');
  assert.ok(!Object.keys(global).some((k) => k.startsWith('sp_')), 'the callback object is removed');
  const f = await shSpawn('fail');
  assert.strictEqual(f.ok, false); assert.strictEqual(f.code, 2);
  const qd = await shSpawn('quiet', null, 50);
  assert.strictEqual(qd.ok, false); assert.ok(/no answer/.test(qd.err), 'quietMs: gives up');
  global.ksu = { spawn() { throw new Error('refused'); } };
  ({ shSpawn } = make());
  assert.strictEqual(await shSpawn('x'), null, 'spawn throws: null (fallback)');
  console.log('spawn: ok');
})().catch((e) => { console.error(e); process.exit(1); });
