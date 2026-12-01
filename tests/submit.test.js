// Pre-submission checks for the KernelSU Modules Repo and the KernelSU Next modules list.
// Run: node tests/submit.test.js        (problems that block a submission are warnings)
//      SUBMIT=1 node tests/submit.test.js   (warnings fail the run)
const fs = require('fs');
const path = require('path');
const root = path.join(__dirname, '..');
const read = (f) => fs.readFileSync(path.join(root, f), 'utf8');
const errors = [], warns = [];
const err = (m) => errors.push(m);
const warn = (m) => warns.push(m);

const prop = {};
read('module/module.prop').split('\n').forEach((l) => { const i = l.indexOf('='); if (i > 0) prop[l.slice(0, i)] = l.slice(i + 1).trim(); });
for (const k of ['id', 'name', 'version', 'versionCode', 'author', 'description']) if (!prop[k]) err('module.prop: missing ' + k);
if (prop.id && !/^[a-zA-Z][a-zA-Z0-9._-]+$/.test(prop.id)) err('module.prop: id has characters a module id must not have');
if (prop.versionCode && !/^\d+$/.test(prop.versionCode)) err('module.prop: versionCode must be an integer');
if (prop.updateJson && !/^https:\/\//.test(prop.updateJson)) err('module.prop: updateJson must be https');

// KernelSU Modules Repo: module.json at the repo root
let mj = null;
try { mj = JSON.parse(read('module.json')); } catch (e) { err('module.json: ' + e.message); }
if (mj) {
  if (typeof mj.metamodule !== 'boolean') err('module.json: "metamodule" is required (true or false)');
  if (mj.summary !== undefined && typeof mj.summary !== 'string') err('module.json: summary must be text');
  if (mj.sourceUrl !== undefined && !/^https:\/\//.test(mj.sourceUrl)) err('module.json: sourceUrl must be https');
  if (mj.additionalAuthors !== undefined) {
    if (!Array.isArray(mj.additionalAuthors)) err('module.json: additionalAuthors must be a list');
    else mj.additionalAuthors.forEach((a, i) => { if (!['add', 'remove'].includes(a.type) || !a.name) err('module.json: additionalAuthors[' + i + '] needs type add/remove and a name'); });
  }
}

// module.yaml and module.prop must describe the same module
const yml = read('module.yaml');
const yid = (/^id:\s*(\S+)/m.exec(yml) || [])[1];
if (yid !== prop.id) err('module.yaml id (' + yid + ') differs from module.prop id (' + prop.id + ')');

// update.json shape the manager expects
try {
  const u = JSON.parse(read('update.json'));
  for (const k of ['version', 'versionCode', 'zipUrl', 'changelog']) if (!(k in u)) err('update.json: missing ' + k);
  if (u.version && u.version.includes('-')) err('update.json points at a pre-release (' + u.version + '); it must only ever name full releases');
} catch (e) { err('update.json: ' + e.message); }

// README is shown as the module description in the official list
if (!fs.existsSync(path.join(root, 'README.md'))) err('README.md is missing');

// Things only the maintainer can settle (warnings)
if (!fs.readdirSync(root).some((f) => /^(LICENSE|COPYING)(\.|$)/i.test(f))) warn('no LICENSE file: both lists want a license (KernelSU Next lists it per module)');
if (!/^license:/m.test(yml)) warn('module.yaml has no license field');
if (!/^v\d+\.\d+\.\d+$/.test(prop.version || '')) warn('module.prop version is "' + prop.version + '": only a full release (vX.Y.Z) should be submitted');

// A built zip, if there is one, must have module.prop at its root
const zips = fs.readdirSync(root).filter((f) => /^OhMyKeymint-webui-addon-.*\.zip$/.test(f));
if (zips.length) {
  const { execFileSync } = require('child_process');
  const list = execFileSync('unzip', ['-Z1', path.join(root, zips[0])]).toString().split('\n');
  for (const f of ['module.prop', 'customize.sh', 'META-INF/com/google/android/update-binary']) if (!list.includes(f)) err(zips[0] + ': ' + f + ' is not at the zip root');
}

errors.forEach((m) => console.log('FAIL ' + m));
warns.forEach((m) => console.log('warn ' + m));
if (!errors.length) console.log('submit checks ok' + (warns.length ? ' (' + warns.length + ' warning' + (warns.length > 1 ? 's' : '') + ')' : ''));
process.exit(errors.length || (process.env.SUBMIT && warns.length) ? 1 : 0);
