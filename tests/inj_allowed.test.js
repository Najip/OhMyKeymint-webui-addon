// The Raw tab's injector.toml check (injUnknown in app.js) and omk_guard.sh must name the same unknown settings,
// or the WebUI would save a file the guard then changes (or refuse one it accepts).
const fs = require('fs');
const os = require('os');
const path = require('path');
const assert = require('assert');
const { execFileSync } = require('child_process');
const root = path.join(__dirname, '..');
const app = fs.readFileSync(path.join(root, 'module', 'webroot', 'app.js'), 'utf8');
const start = app.indexOf('  const INJ_ALLOWED = {');
const end = app.indexOf('\n  }\n', app.indexOf('  function injUnknown(text) {')) + 4;
assert.ok(start > 0 && end > start, 'INJ_ALLOWED / injUnknown not found in app.js');
const injUnknown = new Function(app.slice(start, end) + '\nreturn injUnknown;')();

const cases = {
  clean: `version = 1
scoop = [
  "io.github.vvb2060.keyattestation",
  "com.example.app",
]

[main]
enabled = true
log_level = "info"

[filter]
enabled = false
deny_packages = []

[intercept]
get_key_entry = true
`,
  fork: `version = 1
scoop = ["com.example.app"]
extra_top = 1

[main]
enabled = true
attestation_generation_delay_ms = 0

[filter]
deny_packages = [
  "com.example.a",
  "com.example.b",
]
spoof_mode = "x"

[fork_only]
a = 1
b = [
  1,
]

[intercept]
grant = true
`,
  inline_close: `version = 1
scoop = [
  "com.example.a", # ] not a close
  "com.example.b"]

[main]
enabled = true
attestation_generation_delay_ms = 0
`,
};
const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'inj-'));
for (const [name, text] of Object.entries(cases)) {
  const f = path.join(tmp, name + '.toml');
  fs.writeFileSync(f, text);
  const sh = execFileSync('sh', [path.join(root, 'module', 'omk_guard.sh'), 'scan', f, path.join(tmp, name + '.out')], { encoding: 'utf8' })
    .split('\n').map((x) => x.trim()).filter(Boolean).sort();
  const js = injUnknown(text).sort();
  assert.deepStrictEqual(js, sh, name + ': app.js and omk_guard.sh disagree');
  if (name === 'clean') assert.deepStrictEqual(js, [], 'clean file flagged');
  else if (name === 'inline_close') assert.deepStrictEqual(js, ['main.attestation_generation_delay_ms']);
  else assert.deepStrictEqual(js, ['[fork_only]', 'extra_top', 'filter.spoof_mode', 'main.attestation_generation_delay_ms'].sort());
}
fs.rmSync(tmp, { recursive: true, force: true });
console.log('inj_allowed: ok');
