// 粗略静态检查：去掉字符串与注释后，检查括号是否配对。
const fs = require('fs');
const path = require('path');

function strip(s) {
  let out = '';
  let i = 0;
  const n = s.length;
  while (i < n) {
    const c = s[i];
    if (c === '"') {
      i++;
      while (i < n) {
        if (s[i] === '\\') { i += 2; continue; }
        if (s[i] === '"') { i++; break; }
        i++;
      }
      out += '""';
      continue;
    }
    if (c === '/' && s[i + 1] === '/') {
      while (i < n && s[i] !== '\n') i++;
      continue;
    }
    if (c === '/' && s[i + 1] === '*') {
      i += 2;
      while (i < n && !(s[i] === '*' && s[i + 1] === '/')) i++;
      i += 2;
      continue;
    }
    out += c;
    i++;
  }
  return out;
}

const dir = process.argv[2] || 'Sources';
const pairs = { '{': '}', '(': ')', '[': ']' };
const opens = new Set(Object.keys(pairs));
const closes = new Set(Object.values(pairs));
let bad = 0;

for (const f of fs.readdirSync(dir).filter((x) => x.endsWith('.swift'))) {
  const raw = fs.readFileSync(path.join(dir, f), 'utf8');
  const s = strip(raw);
  const stack = [];
  let line = 1;
  let ok = true;
  for (const ch of s) {
    if (ch === '\n') line++;
    if (opens.has(ch)) stack.push([ch, line]);
    else if (closes.has(ch)) {
      const top = stack.pop();
      if (!top || pairs[top[0]] !== ch) {
        console.log(f, '不平衡 @ line', line, '遇到', ch);
        ok = false;
        break;
      }
    }
  }
  if (ok && stack.length) {
    console.log(f, '未闭合', JSON.stringify(stack.slice(-3)));
    ok = false;
  }
  if (!ok) bad++;
  else console.log('OK  ', f.padEnd(24), raw.split('\n').length, '行');
}
process.exit(bad ? 1 : 0);
