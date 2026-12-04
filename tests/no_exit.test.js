// Commands the WebUI hands to the manager (ksu.exec) must never call "exit": the manager's root shell learns that a
// command has finished from an end marker printed after it; "exit" closes the shell first, so the command is reported
// as failed (no error text) although it did its work. That was the false "Write failed (CFG-01)" on saves.
// A subshell "(exit $rc)" is fine: it only sets $?. Scripts run as "sh script.sh" are their own process and may exit.
const fs = require('fs');
const path = require('path');

const file = path.join(__dirname, '..', 'module', 'webroot', 'app.js');
const lines = fs.readFileSync(file, 'utf8').split('\n');
const bad = [];
lines.forEach((line, i) => {
  const code = line.replace(/^\s*\/\/.*$/, '');            // whole-line comments
  if (!/\bexit\b/.test(code)) return;
  const noSub = code.replace(/\(exit [^)]*\)/g, '');        // allowed: (exit $rc)
  // exit as a shell command: after ; && || { ( , then nothing, a number or a $variable, then the end of the command
  if (/(^|[;&|{(])\s*exit(\s+(\$\w+|\d+))?\s*(;|'|"|\)|$)/.test(noSub)) bad.push((i + 1) + ': ' + line.trim().slice(0, 140));
});

if (bad.length) {
  console.log('FAIL inline "exit" in commands for ksu.exec (use "(exit $rc)" or a false test instead):');
  bad.forEach((b) => console.log('  ' + b));
  process.exit(1);
}
console.log('no_exit ok (no inline exit in WebUI commands)');
