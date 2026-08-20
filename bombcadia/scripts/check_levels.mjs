// Validates every level template in src/lib.ws against the authoring rules in
// the spec. Connectivity in particular cannot be checked in game: a flood fill
// is a loop, and a Wirescript loop advances one iteration per tick.
import fs from 'fs';

const HARD = '█', SOFT = '▓', FLOOR = ' ';
const W = 15, H = 13;
const SPAWNS = [[1, 1], [W - 2, 1], [1, H - 2], [W - 2, H - 2]];

const src = fs.readFileSync(new URL('../src/lib.ws', import.meta.url), 'utf8');
const levels = {};
for (const m of src.matchAll(/const (LVL_\w+) = ([\s\S]*?)\n\n/g)) {
  const rows = [...m[2].matchAll(/"([^"]*)\\n"/g)].map((r) => [...r[1]]);
  levels[m[1]] = rows;
}

let failed = false;
for (const [name, g] of Object.entries(levels)) {
  const errs = [];
  if (g.length !== H) errs.push(`row count ${g.length}, want ${H}`);
  g.forEach((r, y) => { if (r.length !== W) errs.push(`row ${y} width ${r.length}`); });
  if (!g[0].every((c) => c === HARD) || !g[H - 1].every((c) => c === HARD)) errs.push('top/bottom ring');
  if (!g.every((r) => r[0] === HARD && r[W - 1] === HARD)) errs.push('side ring');
  if (!g.every((r) => r.every((c) => c === HARD || c === SOFT || c === FLOOR))) errs.push('stray glyph');
  for (const [x, y] of SPAWNS) {
    const dx = x === 1 ? 1 : -1, dy = y === 1 ? 1 : -1;
    if (g[y][x] !== FLOOR || g[y][x + dx] !== FLOOR || g[y + dy][x] !== FLOOR)
      errs.push(`spawn pocket ${x},${y} not clear`);
  }
  const seen = new Set(), stack = [SPAWNS[0]];
  while (stack.length) {
    const [x, y] = stack.pop(), k = `${x},${y}`;
    if (seen.has(k) || g[y]?.[x] === undefined || g[y][x] === HARD) continue;
    seen.add(k);
    stack.push([x + 1, y], [x - 1, y], [x, y + 1], [x, y - 1]);
  }
  for (const [x, y] of SPAWNS) if (!seen.has(`${x},${y}`)) errs.push(`spawn ${x},${y} unreachable`);
  const chars = g.reduce((a, r) => a + r.length + 1, 0);
  console.log(`${name.padEnd(12)} chars=${chars} ${errs.length ? 'FAIL: ' + errs.join(', ') : 'ok'}`);
  if (errs.length) failed = true;
}
const count = Object.keys(levels).length;
if (count === 0) { console.log('FAIL: no templates found'); failed = true; }
console.log(failed ? 'FAILURES PRESENT' : `all ${count} levels valid`);
process.exit(failed ? 1 : 0);
