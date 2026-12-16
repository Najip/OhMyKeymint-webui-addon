const T = require('../module/webroot/toml.js');
const assert = require('assert');
let inj = `# Only packages listed in \`scoop\` are intercepted.
scoop = [
  "io.github.vvb2060.keyattestation", # ka
  "com.google.gms",
]

[scoop."com.google.gms"]
mode = "strict"

[main]
enabled = true
log_level = "debug" # lvl

[filter]
enabled = true
deny_packages = []
allow_unknown_package = false
`;
assert.deepStrictEqual(T.getArray(inj,'','scoop'), ['io.github.vvb2060.keyattestation','com.google.gms']);
assert.strictEqual(T.get(inj,'main','log_level'),'debug');
assert.strictEqual(T.getBool(inj,'filter','allow_unknown_package'),false);
assert.deepStrictEqual(T.getArray(inj,'filter','deny_packages'),[]);
let o = T.set(inj,'','scoop',T.arrayLiteral(['a.b','c.d'],true));
assert.deepStrictEqual(T.getArray(o,'','scoop'),['a.b','c.d']);
assert(o.includes('[scoop."com.google.gms]"'.replace('gms]"','gms"]')) && o.includes('mode = "strict"'));
o = T.set(o,'filter','allow_unknown_package','true'); assert.strictEqual(T.getBool(o,'filter','allow_unknown_package'),true);
o = T.set(o,'filter','deny_packages',T.arrayLiteral(['x.y'],false)); assert.deepStrictEqual(T.getArray(o,'filter','deny_packages'),['x.y']);
o = T.set(o,'intercept','grant','false'); assert.strictEqual(T.getBool(o,'intercept','grant'),false);
o = T.set(o,'main','log_level',T.quote('info')); assert.strictEqual(T.get(o,'main','log_level'),'info');
// empty file / missing scoop
let e = T.set('','','scoop',T.arrayLiteral(['p.q'],true)); assert.deepStrictEqual(T.getArray(e,'','scoop'),['p.q']);
let e2 = T.set('[main]\nenabled = true\n','','scoop',T.arrayLiteral(['p.q'],true));
assert(e2.indexOf('scoop')<e2.indexOf('[main]')); assert.deepStrictEqual(T.getArray(e2,'','scoop'),['p.q']);
// config
let cfg = `[trust]\nos_version = 15\nsecurity_patch = "auto"\nvb_hash = "random"\n[device]\nbrand = "Google"\n`;
assert.strictEqual(T.getRaw(cfg,'trust','os_version'),'15');
let c2 = T.set(cfg,'trust','security_patch',T.quote('latest')); assert.strictEqual(T.get(c2,'trust','security_patch'),'latest');
assert.strictEqual(T.get(c2,'device','brand'),'Google');
// control chars and single-quoted TOML strings
const esc = T.quote('a\nb\rc\td\\e"f');
assert.ok(!/[\r\n\t]/.test(esc), 'quote escapes control chars');
assert.strictEqual(T.unquote(esc), 'a\nb\rc\td\\e"f');
const sq = "[main]\nlog_level = 'warn' # comment\n[filter]\ndeny_packages = ['com.a.one', \"com.b.two\"]\n";
assert.strictEqual(T.get(sq, 'main', 'log_level'), 'warn');
assert.deepStrictEqual(T.getArray(sq, 'filter', 'deny_packages'), ['com.a.one', 'com.b.two']);
console.log('ok'); 
