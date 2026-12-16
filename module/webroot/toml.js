/* Minimal, comment-preserving TOML helpers for OMK's config files.
 * Not a full TOML parser: it reads/writes single keys inside [sections]
 * and keeps everything else in the file untouched. */
(function (root) {
  'use strict';

  function parseHeader(line) {
    const m = line.match(/^\s*\[([^\[\]]+)\]\s*(#.*)?$/);
    return m ? m[1].trim() : null;
  }

  function esc(s) { return s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&'); }

  function stripComment(v) {
    v = v.trim();
    if (v[0] === '"') {
      let i = 1;
      while (i < v.length) {
        if (v[i] === '\\') { i += 2; continue; }
        if (v[i] === '"') break;
        i++;
      }
      return v.slice(0, i + 1);
    }
    if (v[0] === "'") {
      const i = v.indexOf("'", 1);
      return i >= 0 ? v.slice(0, i + 1) : v;
    }
    const h = v.indexOf('#');
    return (h >= 0 ? v.slice(0, h) : v).trim();
  }

  function unescBasic(s) {
    return s.replace(/\\(?:(["\\bfnrt])|u([0-9a-fA-F]{4}))/g, (_, c, u) => {
      if (u) return String.fromCharCode(parseInt(u, 16));
      return c === 'n' ? '\n' : c === 'r' ? '\r' : c === 't' ? '\t' : c === 'b' ? '\b' : c === 'f' ? '\f' : c;
    });
  }

  function unquote(v) {
    if (v.length >= 2 && v[0] === '"' && v[v.length - 1] === '"') return unescBasic(v.slice(1, -1));
    if (v.length >= 2 && v[0] === "'" && v[v.length - 1] === "'") return v.slice(1, -1);
    return v;
  }

  function quote(s) {
    return '"' + String(s).replace(/[\\"\x00-\x1f\x7f]/g, (c) => {
      if (c === '\\') return '\\\\';
      if (c === '"') return '\\"';
      if (c === '\n') return '\\n';
      if (c === '\r') return '\\r';
      if (c === '\t') return '\\t';
      if (c === '\b') return '\\b';
      if (c === '\f') return '\\f';
      return '\\u' + c.charCodeAt(0).toString(16).padStart(4, '0');
    }) + '"';
  }

  // Scan an array value that may span lines, ignoring comments.
  function scanArray(lines, li, ci) {
    let depth = 0, inStr = '', out = '';
    while (li < lines.length) {
      const L = lines[li];
      for (; ci < L.length; ci++) {
        const c = L[ci];
        if (inStr) {
          out += c;
          if (inStr === '"' && c === '\\') { ci++; out += L[ci] || ''; }
          else if (c === inStr) inStr = '';
          continue;
        }
        if (c === '#') break;
        if (c === '"' || c === "'") { inStr = c; out += c; continue; }
        if (c === '[') depth++;
        if (c === ']') depth--;
        out += c;
        if (depth === 0) return { text: out, end: li };
      }
      out += '\n';
      li++; ci = 0;
    }
    return { text: out, end: lines.length - 1 };
  }

  function findKey(lines, section, key) {
    const re = new RegExp('^\\s*' + esc(key) + '\\s*=\\s*');
    let cur = '';
    for (let i = 0; i < lines.length; i++) {
      const h = parseHeader(lines[i]);
      if (h !== null) { cur = h; continue; }
      if (cur !== section) continue;
      const m = lines[i].match(re);
      if (!m) continue;
      const col = m[0].length;
      const rest = lines[i].slice(col);
      if (rest.trim()[0] === '[') {
        const r = scanArray(lines, i, col + (rest.length - rest.trimStart().length));
        return { start: i, end: r.end, raw: r.text.trim() };
      }
      return { start: i, end: i, raw: stripComment(rest) };
    }
    return null;
  }

  function getRaw(text, section, key) {
    const f = findKey(text.split('\n'), section, key);
    return f ? f.raw : null;
  }

  function get(text, section, key) {
    const r = getRaw(text, section, key);
    return r === null ? null : unquote(r);
  }

  function getBool(text, section, key) {
    const r = getRaw(text, section, key);
    return r === null ? null : r === 'true';
  }

  function getArray(text, section, key) {
    const r = getRaw(text, section, key);
    if (r === null) return null;
    const out = [];
    const re = /"((?:[^"\\]|\\.)*)"|'([^']*)'/g;
    let m;
    while ((m = re.exec(r))) out.push(m[1] !== undefined ? unescBasic(m[1]) : m[2]);
    return out;
  }

  function arrayLiteral(items, multiline) {
    if (!items.length) return '[]';
    if (!multiline) return '[' + items.map(quote).join(', ') + ']';
    return '[\n' + items.map((s) => '  ' + quote(s) + ',').join('\n') + '\n]';
  }

  // Set key = literal inside [section] ('' = top level). Creates what is missing.
  function set(text, section, key, literal) {
    const lines = text.split('\n');
    const f = findKey(lines, section, key);
    const line = key + ' = ' + literal;
    if (f) {
      lines.splice(f.start, f.end - f.start + 1, line);
      return lines.join('\n');
    }
    if (section === '') {
      let first = lines.findIndex((l) => parseHeader(l) !== null);
      if (first < 0) {
        while (lines.length && lines[lines.length - 1].trim() === '') lines.pop();
        lines.push(line, '');
      } else {
        lines.splice(first, 0, line, '');
      }
      return lines.join('\n');
    }
    let cur = '', last = -1, exists = false;
    for (let i = 0; i < lines.length; i++) {
      const h = parseHeader(lines[i]);
      if (h !== null) { cur = h; if (cur === section) { exists = true; last = i; } continue; }
      if (cur === section && lines[i].trim() !== '') last = i;
    }
    if (exists) {
      lines.splice(last + 1, 0, line);
    } else {
      while (lines.length && lines[lines.length - 1].trim() === '') lines.pop();
      lines.push('', '[' + section + ']', line, '');
    }
    return lines.join('\n');
  }

  const PKG_RE = /^[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z0-9_]+)+$/;

  const api = { get, getRaw, getBool, getArray, set, quote, unquote, arrayLiteral, PKG_RE };
  if (typeof module !== 'undefined' && module.exports) module.exports = api;
  else root.Toml = api;
})(typeof window !== 'undefined' ? window : globalThis);
