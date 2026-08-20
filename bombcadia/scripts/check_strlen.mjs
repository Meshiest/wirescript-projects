// Evaluates the const concatenation chain in a .ws file and reports the real
// length of every string const, in characters.
//
// This exists because "compute the expected number in your head and echo it"
// is not a check: it re-derives the intended answer without ever looking at
// the file, so a const chain that disagrees with the intent passes silently.
// Layer strings must be exactly STRLEN characters or every Substring splice
// lands on the wrong cell.
//
//   node check_strlen.mjs <file.ws> <expected> [constPrefix...]
//   node check_strlen.mjs --selftest
//
// Exits non-zero if any matching const is not <expected> characters, OR if a
// matching const could not be evaluated at all. An unevaluatable const is a
// failure, never a silent omission: reporting "all 3 consts are 208 chars"
// while quietly skipping a fourth is the exact failure this script exists to
// prevent.
import fs from 'fs';

// Remove `//` comments while respecting string literals, so a `//` inside a
// quoted glyph run is content rather than the start of a comment.
function stripComments(line) {
  let out = '';
  let quote = null;
  for (let i = 0; i < line.length; i++) {
    const ch = line[i];
    if (quote) {
      out += ch;
      if (ch === '\\') { out += line[++i] ?? ''; continue; }
      if (ch === quote) quote = null;
      continue;
    }
    if (ch === '"' || ch === "'") { quote = ch; out += ch; continue; }
    if (ch === '/' && line[i + 1] === '/') break;
    out += ch;
  }
  return out;
}

// Returns { lengths: Map<name, number>, unresolved: Set<name> }
export function evaluate(src) {
  const code = src.split('\n').map(stripComments).join('\n');
  // Continuation lines start with `..`, so fold them onto the declaration.
  const joined = code.replace(/\n\s*\.\./g, ' ..');
  const lengths = new Map();
  const unresolved = new Set();
  for (const m of joined.matchAll(/^\s*const\s+(\w+)\s*=\s*(.+)$/gm)) {
    const [, name, expr] = m;
    let total = 0;
    let ok = true;
    for (const term of expr.split('..').map((t) => t.trim()).filter(Boolean)) {
      if (/^"(.*)"$/s.test(term)) {
        total += [...term.slice(1, -1).replace(/\\n/g, '\n').replace(/\\t/g, '\t')].length;
      } else if (lengths.has(term)) {
        total += lengths.get(term);
      } else {
        ok = false;
        break;
      }
    }
    if (ok) lengths.set(name, total); else unresolved.add(name);
  }
  return { lengths, unresolved };
}

function run(file, expected, prefixes) {
  const { lengths, unresolved } = evaluate(fs.readFileSync(file, 'utf8'));
  const match = (n) => (prefixes.length ? prefixes.some((p) => n.startsWith(p)) : true);
  const targets = [...lengths.keys()].filter(match);
  const broken = [...unresolved].filter(match);
  let failed = false;

  for (const n of targets) {
    const len = lengths.get(n);
    const bad = len !== expected;
    if (bad) failed = true;
    console.log(`${n.padEnd(14)} ${String(len).padStart(4)} ${bad ? `FAIL (want ${expected})` : 'ok'}`);
  }
  for (const n of broken) {
    failed = true;
    console.log(`${n.padEnd(14)} ${'?'.padStart(4)} FAIL (could not evaluate its const chain)`);
  }
  if (!targets.length && !broken.length) {
    console.log('no matching consts found');
    failed = true;
  }
  console.log(failed ? 'FAILURES PRESENT' : `all ${targets.length} consts are ${expected} chars`);
  return failed ? 1 : 0;
}

// A checker that cannot fail proves nothing. These cases are the ones that
// actually bit: a short const, and a const the parser could not read.
function selftest() {
  const cases = [
    ['detects a short const',
      'const A = "12345678"\nconst B = A .. A\n', 16, ['B'], 0],
    ['detects a short const (negative)',
      'const A = "1234567"\nconst B = A .. A\n', 16, ['B'], 1],
    ['reads a const with a trailing comment',
      'const A = "12345678" // note\nconst B = A .. A\n', 16, ['B'], 0],
    ['fails rather than skipping an unevaluatable const',
      'const A = MYSTERY .. "x"\n', 16, ['A'], 1],
    ['does not treat // inside a literal as a comment',
      'const A = "abc//def"\n', 8, ['A'], 0],
    ['fails when nothing matches',
      'const A = "x"\n', 1, ['ZZZ'], 1],
  ];
  let bad = 0;
  for (const [name, src, expected, prefixes, wantExit] of cases) {
    const tmp = `${process.env.TEMP || '/tmp'}/_cs_selftest.ws`;
    fs.writeFileSync(tmp, src);
    const log = console.log;
    console.log = () => {};
    const got = run(tmp, expected, prefixes);
    console.log = log;
    fs.unlinkSync(tmp);
    const ok = got === wantExit;
    if (!ok) bad++;
    console.log(`${ok ? 'ok  ' : 'FAIL'} ${name} (exit ${got}, want ${wantExit})`);
  }
  console.log(bad ? `${bad} selftest failure(s)` : `all ${cases.length} selftests pass`);
  return bad ? 1 : 0;
}

const args = process.argv.slice(2);
if (args[0] === '--selftest') {
  process.exit(selftest());
}
const [file, expectedRaw, ...prefixes] = args;
if (!file || !expectedRaw) {
  console.error('usage: node check_strlen.mjs <file.ws> <expected> [constPrefix...]');
  console.error('       node check_strlen.mjs --selftest');
  process.exit(2);
}
process.exit(run(file, Number(expectedRaw), prefixes));
