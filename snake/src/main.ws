// Four-player drop-in Snake. All board state lives here - var, arrays and
// ports are not importable, and the board, the bodies and the layer strings
// are one tightly-coupled unit.
@layout("cube") @fold @flat

// TICK looks unused but IS read - by the Clock's interval. Removing the import
// silently hard-codes the tick rate.
import { CELLS, STRLEN, BLANK, BG_GRID,
  DIR_UP, DIR_RIGHT, DIR_DOWN, DIR_LEFT,
  EMPTY, FADING, ALIVE, DISSOLVING,
  CELL_FRUIT, CELL_SPAWN0, LAYER_FRUIT,
  TICK, FADE_SUBTICKS, FADE_PHASES,
  G_EMPTY, G_BODY, G_HEAD, G_FRUIT,
  sidx, stepCell, isReverse, fadeGlyph } from "lib"

// Ports
@left in sit0: bool // seat 0 B_Seat.bIsOccupied
@left in pl0: character // seat 0 B_Seat.SittingCharacter
@left in sit1: bool
@left in pl1: character
@left in sit2: bool
@left in pl2: character
@left in sit3: bool
@left in pl3: character
in reset: exec // optional re-init button

// Input
// Declared up here rather than with the handlers at the bottom, because the
// steering mods sample these axes and declaration-before-use is enforced.
let i0 = pl0.InputReader()
let i1 = pl1.InputReader()
let i2 = pl2.InputReader()
let i3 = pl3.InputReader()


// Event pulses (for sound)
// Declared up here rather than with the value outputs at the bottom, because
// the mods that `emit` them are defined above that point and declaration-
// before-use is enforced. Each fires once per occurrence, so two snakes dying
// on the same tick pulse `killed` twice.
@bottom out entered: exec // a player took a seat - fires ONCE per sit, not on respawn
@bottom out spawned: exec // a snake finished fading in and became playable
@bottom out killed: exec // a snake died by collision (NOT fired when a player leaves)
@bottom out ate: exec // a snake ate a fruit

// Board state
// cell[c]: 0 empty | 1..4 snake body of seat 0..3 (SOLID) | 5 fruit |
//          6..9 spawn reservation for seat 0..3 (not solid)
var cell: int[]

// Bodies, index 0 = tail, last = head. Four separate vars because there
// is no array-of-arrays; reached through the b*() dispatch below.
var b0: int[]
var b1: int[]
var b2: int[]
var b3: int[]
var fruits: int[]

// Layer strings - 1056 chars each, patched in place, never rebuilt.
var lay0: string = BLANK // red
var lay1: string = BLANK // yellow
var lay2: string = BLANK // green
var lay3: string = BLANK // blue
var layF: string = BLANK // fruit

// Per-seat scalars, all length 4
var state: int[]
var dir: int[]
var pend: int[] // next queued turn, -1 = empty
var pend2: int[] // the turn after that - holds a same-tick double-tap for one tick
// Raw presses, recorded by the input handlers and drained by the Clock. Two
// slots, so a double-tap inside one tick keeps its order.
var req: int[] // raw press slot 1 per seat, -1 = empty
var req2: int[] // raw press slot 2 per seat, -1 = empty
var phase: int[]
var sub: int[]
var score: int[] // fruit eaten this life
var grow: int[] // cells still owed to the snake, paid out one per tick
var nextC: int[]
var vacate: int[]
var doom: bool[]
var kills: int[] // kills THIS LIFE, zeroed whenever a snake's life ends
var totalKills: int[] // kills across every life this player has had in the seat;
// survives death, zeroed only when the seat is vacated
var killer: int[] // scratch: seat whose body seat s ran into this tick, else -1
var joinReq: bool[]
var leaveReq: bool[]
var justSpawned: bool[]
var lastPress: int[] // the seat's most recently PRESSED direction, -1 = none
var spawnC: int[] // length 12 - seat s's cells are s*3 + 0..2
var scoreStr: string = ""
var scoreDirty: bool = false
var inited: bool = false
var resetReq: bool = false
// Derived, not state: settle() recomputes it from scratch at the end of every
// tick, so initBoard deliberately does not reset it.
var busy: bool = true

/// The Clock's `enabled` input. Every wake source must be readable while the
/// tick is stopped, which rules out `joinReq`/`leaveReq` - a pure array read is
/// WS007 - so the seat booleans stand in for them. The `on sit0` chain still
/// fires while the clock is idle, so the request is waiting when the tick wakes.
let awake = !inited || busy || resetReq || sit0 || sit1 || sit2 || sit3

// Render primitive
// One character splice. `if` STATEMENTS, not expression-if: a Select
// evaluates both arms, which would splice every layer on every call.
mod paint(layer: int, i: int, ch: string) {
  if layer == 0 { lay0 = lay0.Substring(0, i) .. ch .. lay0.Substring(i + 1, STRLEN - i - 1) return }
  if layer == 1 { lay1 = lay1.Substring(0, i) .. ch .. lay1.Substring(i + 1, STRLEN - i - 1) return }
  if layer == 2 { lay2 = lay2.Substring(0, i) .. ch .. lay2.Substring(i + 1, STRLEN - i - 1) return }
  if layer == 3 { lay3 = lay3.Substring(0, i) .. ch .. lay3.Substring(i + 1, STRLEN - i - 1) return }
  layF = layF.Substring(0, i) .. ch .. layF.Substring(i + 1, STRLEN - i - 1)
}

// Body dispatch
// Every mutating one uses `if` statements + early return, for the same
// reason as paint().
mod bLen(s: int) -> int {
  if s == 0 { return b0.length() }
  if s == 1 { return b1.length() }
  if s == 2 { return b2.length() }
  return b3.length()
}

mod bGet(s: int, i: int) -> int {
  if s == 0 { return b0[i] }
  if s == 1 { return b1[i] }
  if s == 2 { return b2[i] }
  return b3[i]
}

mod bPush(s: int, c: int) {
  if s == 0 { b0.push(c) return }
  if s == 1 { b1.push(c) return }
  if s == 2 { b2.push(c) return }
  b3.push(c)
}

/// Remove and return the tail (index 0).
mod bShift(s: int) -> int {
  if s == 0 { let v = b0[0] b0.remove(0) return v }
  if s == 1 { let v = b1[0] b1.remove(0) return v }
  if s == 2 { let v = b2[0] b2.remove(0) return v }
  let v = b3[0] b3.remove(0) return v
}

mod bClear(s: int) {
  if s == 0 { b0.clear() return }
  if s == 1 { b1.clear() return }
  if s == 2 { b2.clear() return }
  b3.clear()
}

mod seatOccupied(s: int) -> bool {
  return if s == 0 then sit0 else if s == 1 then sit1 else if s == 2 then sit2 else sit3
}

// Cell ownership
/// The ONE place a cell changes hands. Clearing whatever was drawn there
/// before lives here so a snake driving over another seat's fading spawn
/// marker cannot leave a ghost glyph on that seat's layer forever.
/// `owner` is the cell encoding (1..4 for seat 0..3); its layer is owner - 1.
mod occupy(c: int, owner: int, ch: string) {
  let prev = cell[c]
  if prev >= CELL_SPAWN0 { paint(prev - CELL_SPAWN0, sidx(c), G_EMPTY) }
  if prev == CELL_FRUIT { paint(LAYER_FRUIT, sidx(c), G_EMPTY) }
  cell[c] = owner
  paint(owner - 1, sidx(c), ch)
}

// Spawn markers
mod paintSpawnCell(s: int, k: int, ch: string) {
  let c = spawnC[s * 3 + k]
  if c < 0 { return }
  // another snake drove over this reservation - it is not ours to paint
  if cell[c] != CELL_SPAWN0 + s { return }
  paint(s, sidx(c), ch)
}

mod paintSpawn(s: int, ch: string) {
  paintSpawnCell(s, 0, ch)
  paintSpawnCell(s, 1, ch)
  paintSpawnCell(s, 2, ch)
}

mod clearSpawnCell(s: int, k: int) {
  let c = spawnC[s * 3 + k]
  if c < 0 { return }
  if cell[c] == CELL_SPAWN0 + s { cell[c] = 0 }
  paint(s, sidx(c), G_EMPTY)
  spawnC[s * 3 + k] = -1
}

mod clearSpawn(s: int) {
  clearSpawnCell(s, 0)
  clearSpawnCell(s, 1)
  clearSpawnCell(s, 2)
}

/// ONE placement attempt. Retried next tick on failure rather than
/// unrolling several attempts here - mods inline per call site, so N
/// attempts is N copies of this body at every caller.
mod trySpawn(s: int) {
  let d = Random(0, 3)
  let head = Random(0, CELLS - 1)
  let back = (d + 2) % 4
  let c1 = stepCell(head, back)
  let c2 = stepCell(c1, back)
  let ahead = stepCell(head, d)
  // the cell ahead must be clear too, so the snake does not materialise
  // one step from an unavoidable collision
  if cell[head] != 0 { return }
  if cell[c1] != 0 { return }
  if cell[c2] != 0 { return }
  if cell[ahead] != 0 { return }
  spawnC[s * 3] = head
  spawnC[s * 3 + 1] = c1
  spawnC[s * 3 + 2] = c2
  cell[head] = CELL_SPAWN0 + s
  cell[c1] = CELL_SPAWN0 + s
  cell[c2] = CELL_SPAWN0 + s
  dir[s] = d
  pend[s] = -1
  pend2[s] = -1
  req[s] = -1
  req2[s] = -1
  phase[s] = 0
  sub[s] = 0
  paintSpawn(s, fadeGlyph(0))
}

mod materialize(s: int) {
  let c0 = spawnC[s * 3]
  let c1 = spawnC[s * 3 + 1]
  let c2 = spawnC[s * 3 + 2]
  let mark = CELL_SPAWN0 + s
  // somebody drove through the reservation - drop it and start over
  // rather than spawning a player inside a body
  if cell[c0] != mark || cell[c1] != mark || cell[c2] != mark {
    clearSpawn(s)
    phase[s] = 0
    sub[s] = 0
    return
  }
  bClear(s)
  // Starting length is three, fixed: trySpawn reserves exactly three cells and
  // this pushes exactly three. Changing the length means changing both.
  bPush(s, c2) // tail first
  bPush(s, c1)
  bPush(s, c0) // head last
  cell[c0] = 0 cell[c1] = 0 cell[c2] = 0
  occupy(c2, s + 1, G_BODY)
  occupy(c1, s + 1, G_BODY)
  occupy(c0, s + 1, G_HEAD)
  spawnC[s * 3] = -1
  spawnC[s * 3 + 1] = -1
  spawnC[s * 3 + 2] = -1
  state[s] = ALIVE
  justSpawned[s] = true
  score[s] = 0
  grow[s] = 0
  scoreDirty = true
  emit spawned
}

mod fadeSeat(s: int) {
  if state[s] != FADING { return }
  // no spot yet - keep hunting; the fade clock does not start until one lands
  if spawnC[s * 3] < 0 { trySpawn(s) return }
  sub[s] = sub[s] + 1
  if sub[s] < FADE_SUBTICKS { return }
  sub[s] = 0
  phase[s] = phase[s] + 1
  if phase[s] >= FADE_PHASES { materialize(s) return }
  paintSpawn(s, fadeGlyph(phase[s]))
}

mod advanceFades() {
  fadeSeat(0) fadeSeat(1) fadeSeat(2) fadeSeat(3)
}

// Presence
mod beginDissolve(s: int) {
  state[s] = DISSOLVING
  justSpawned[s] = false
  // the one funnel for "this life is over" - covers dying AND standing up, so
  // a departing player cannot carry a kill count into their next life
  kills[s] = 0
  scoreDirty = true
}

mod joinSeat(s: int) {
  if state[s] != EMPTY { return }
  state[s] = FADING
  phase[s] = 0
  sub[s] = 0
  score[s] = 0
  grow[s] = 0
  scoreDirty = true
  trySpawn(s)
}

mod leaveSeat(s: int) {
  if state[s] == FADING { clearSpawn(s) state[s] = EMPTY }
  if state[s] == ALIVE { beginDissolve(s) }
  score[s] = 0
  grow[s] = 0
  // totalKills survives death, so it must NOT be zeroed in beginDissolve (which
  // death also runs through). The seat emptying is what ends it, so the next
  // person to sit down does not inherit a stranger's tally.
  totalKills[s] = 0
  scoreDirty = true
}

mod presenceSeat(s: int) {
  if leaveReq[s] { leaveReq[s] = false leaveSeat(s) }
  // The join is gated on CURRENT occupancy, not just the flag. Someone who
  // sits and stands inside one tick sets both flags; without this check the
  // leave would be undone and a ghost snake would materialise for an empty
  // seat. Re-checking makes the pair order-independent.
  if joinReq[s] {
    joinReq[s] = false
    // `entered` must NOT move into joinSeat: its other caller is dissolveSeat's
    // respawn tail, which would then pulse on every death. It fires even when
    // joinSeat early-returns (seat still DISSOLVING from a sit-stand-sit in one
    // tick) - they did enter, and the respawn pulses `spawned` separately.
    if seatOccupied(s) { joinSeat(s) emit entered }
  }
}

mod servicePresence() {
  presenceSeat(0) presenceSeat(1) presenceSeat(2) presenceSeat(3)
}

// Dissolve
mod dissolveStep(s: int) {
  if bLen(s) <= 0 { return }
  let c = bShift(s)
  if cell[c] == s + 1 { cell[c] = 0 }
  paint(s, sidx(c), G_EMPTY)
}

mod dissolveSeat(s: int) {
  if state[s] != DISSOLVING { return }
  // Four cells per tick. Unrolled deliberately: a Wirescript loop advances only
  // one iteration per tick, so a loop here would dissolve one cell per tick.
  // To change the rate, add or remove calls.
  dissolveStep(s)
  dissolveStep(s)
  dissolveStep(s)
  dissolveStep(s)
  if bLen(s) > 0 { return }
  state[s] = EMPTY
  score[s] = 0
  grow[s] = 0
  scoreDirty = true
  // still sitting? straight back into the join path - this is the respawn
  if seatOccupied(s) { joinSeat(s) }
}

mod advanceDissolves() {
  dissolveSeat(0) dissolveSeat(1) dissolveSeat(2) dissolveSeat(3)
}

// Movement
mod movePhaseA(s: int) {
  if state[s] != ALIVE { return }
  // One tick standing at the marker: lets the materialised body actually
  // render, and gives the player a steering window before the first step.
  // nextC/vacate are parked at -1 so isVacating/headOn cannot match this
  // seat against a real cell while it waits.
  if justSpawned[s] {
    nextC[s] = -1
    vacate[s] = -1
    doom[s] = false
    return
  }
  // drain exactly ONE queued turn per tick, shifting the spare forward
  if pend[s] >= 0 { dir[s] = pend[s] pend[s] = pend2[s] pend2[s] = -1 }
  let head = bGet(s, bLen(s) - 1)
  let n = stepCell(head, dir[s])
  nextC[s] = n
  // a snake about to eat grows, so its tail does NOT vacate - and neither does
  // one still being paid out the cells it won by killing somebody
  vacate[s] = if cell[n] == CELL_FRUIT || grow[s] > 0 then -1 else bGet(s, 0)
  doom[s] = false
}

/// True when some live snake frees cell c this tick. A tail being vacated
/// is NOT solid - that is what makes tail-chasing work as it does in
/// classic Snake.
mod isVacating(c: int) -> bool {
  return (state[0] == ALIVE && vacate[0] == c)
    || (state[1] == ALIVE && vacate[1] == c)
    || (state[2] == ALIVE && vacate[2] == c)
    || (state[3] == ALIVE && vacate[3] == c)
}

/// True when a DIFFERENT alive seat is targeting the same cell this tick.
/// Both snakes see this and both die - no seat wins a head-on by virtue
/// of being resolved first.
mod headOn(s: int, c: int) -> bool {
  return (s != 0 && state[0] == ALIVE && nextC[0] == c)
    || (s != 1 && state[1] == ALIVE && nextC[1] == c)
    || (s != 2 && state[2] == ALIVE && nextC[2] == c)
    || (s != 3 && state[3] == ALIVE && nextC[3] == c)
}

mod movePhaseB(s: int) {
  if state[s] != ALIVE { return }
  if justSpawned[s] { return }
  let n = nextC[s]
  let occ = cell[n]
  // spawn reservations (6..9) and fruit (5) are not solid
  let solid = occ >= 1 && occ <= 4 && !isVacating(n)
  let ho = headOn(s, n)
  doom[s] = solid || ho
  // A kill is credited only for running into ANOTHER snake's body. Driving into
  // your own body is a suicide, and a head-on destroys both - neither awards
  // anything to anyone.
  killer[s] = if solid && !ho && occ - 1 != s then occ - 1 else -1
}

mod movePhaseC(s: int) {
  if state[s] != ALIVE { return }
  if justSpawned[s] { justSpawned[s] = false return }
  // `killed` must NOT move into beginDissolve: standing up from a seat runs
  // through there too, and would fire a death sound for simply leaving.
  if doom[s] {
    // Credit the body's owner - but not if they are dying this tick too. You do
    // not get a kill you did not survive, and this also keeps the credit
    // independent of which seat phase C happens to reach first.
    let k = killer[s]
    // The victim's score transfers, and the killer grows by that many cells -
    // score IS length here, so the two are the same number. A victim who never
    // ate anything is worth nothing beyond the kill itself.
    if k >= 0 && state[k] == ALIVE && !doom[k] {
      kills[k] = kills[k] + 1
      totalKills[k] = totalKills[k] + 1
      score[k] = score[k] + score[s]
      grow[k] = grow[k] + score[s]
      scoreDirty = true
    }
    beginDissolve(s) emit killed return
  }
  let n = nextC[s]
  let eating = cell[n] == CELL_FRUIT
  if eating {
    let fi = fruits.find(n)
    if fi >= 0 { fruits.remove(fi) }
    score[s] = score[s] + 1
    scoreDirty = true
    emit ate
  } else if vacate[s] < 0 {
    // Holding the tail for a tick is what growing IS - the same mechanism as
    // eating. The test is phase A's published promise, NOT grow[s]: a kill
    // resolved earlier in THIS phase can raise grow[s] after other snakes have
    // already been told this tail would free, and reneging would leave one of
    // them standing in a cell that never opened. Cells won this tick start
    // paying out next tick instead. Not eating and vacate < 0 means phase A
    // saw grow[s] > 0, and nothing lowers it in between.
    grow[s] = grow[s] - 1
  } else {
    let t = bShift(s)
    if cell[t] == s + 1 { cell[t] = 0 }
    paint(s, sidx(t), G_EMPTY)
  }
  // demote the old head BEFORE pushing the new one, or bLen-1 is the new head
  paint(s, sidx(bGet(s, bLen(s) - 1)), G_BODY)
  bPush(s, n)
  occupy(n, s + 1, G_HEAD)
}

mod moveSnakes() {
  movePhaseA(0) movePhaseA(1) movePhaseA(2) movePhaseA(3)
  movePhaseB(0) movePhaseB(1) movePhaseB(2) movePhaseB(3)
  movePhaseC(0) movePhaseC(1) movePhaseC(2) movePhaseC(3)
}

// Fruit
mod aliveCount() -> int {
  return (if state[0] != EMPTY then 1 else 0)
    + (if state[1] != EMPTY then 1 else 0)
    + (if state[2] != EMPTY then 1 else 0)
    + (if state[3] != EMPTY then 1 else 0)
}

/// ONE placement attempt per tick, retried next tick on a miss. With a few
/// dozen occupied cells out of 1024 a single roll lands ~97% of the time.
/// Unrolling attempts would be worse: mods inline per call site.
mod tryPlaceFruit() {
  let c = Random(0, CELLS - 1)
  if cell[c] != 0 { return }
  cell[c] = CELL_FRUIT
  fruits.push(c)
  paint(LAYER_FRUIT, sidx(c), G_FRUIT)
}

mod dropFruit() {
  if fruits.length() <= 0 { return }
  let c = fruits.pop()
  if cell[c] == CELL_FRUIT { cell[c] = 0 }
  paint(LAYER_FRUIT, sidx(c), G_EMPTY)
}

mod topUpFruit() {
  let want = aliveCount()
  let have = fruits.length()
  if have < want { tryPlaceFruit() return }
  if have > want { dropFruit() }
}

// Score line
// Rich-text tags for an unoccupied seat. Single-quoted, so the tag's own double
// quotes need no escaping.
let DIM_OPEN = '<color="888">'
let TAG_CLOSE = '</>'

/// Stands in for a seat label on rows that don't repeat it. Exactly as wide as
/// RED/YEL/GRN/BLU, so the columns stay under the ones on the row above.
let NO_LABEL = "   "

/// One seat's segment of one row. The value is right-aligned in a two-character
/// field, so a single digit is padded and the columns stay put as it crosses 10.
/// `--` is already two wide, so an empty seat lines up with a playing one.
mod statCell(s: int, label: string, v: int) -> string {
  if state[s] == EMPTY { return DIM_OPEN .. label .. " --" .. TAG_CLOSE }
  if v < 10 { return label .. "  ${v}" }
  return label .. " ${v}"
}

/// Three rows: fruit eaten, kills in the CURRENT life, and kills across every
/// life in this seat. All three row labels are five characters, and only the top
/// row carries the seat names - the rows below substitute blanks of the same
/// width, so their numbers sit directly under the named columns.
mod rebuildScores() {
  let a = "SCORE  "
    .. statCell(0, "RED", score[0])
    .. "   "
    .. statCell(1, "YEL", score[1])
    .. "   "
    .. statCell(2, "GRN", score[2])
    .. "   "
    .. statCell(3, "BLU", score[3])
  let b = "KILLS  "
    .. statCell(0, NO_LABEL, kills[0])
    .. "   "
    .. statCell(1, NO_LABEL, kills[1])
    .. "   "
    .. statCell(2, NO_LABEL, kills[2])
    .. "   "
    .. statCell(3, NO_LABEL, kills[3])
  let c = "TOTAL  "
    .. statCell(0, NO_LABEL, totalKills[0])
    .. "   "
    .. statCell(1, NO_LABEL, totalKills[1])
    .. "   "
    .. statCell(2, NO_LABEL, totalKills[2])
    .. "   "
    .. statCell(3, NO_LABEL, totalKills[3])
  scoreStr = a .. "\n" .. b .. "\n" .. c
  scoreDirty = false
}

// Steering
/// Two-slot turn queue, drained one turn per tick.
///
/// Each queued direction is validated against the one before it in the queue,
/// AND at most one is committed per tick. Both halves are load-bearing: with a
/// single slot, a same-tick W-then-A while heading right composes into a 180
/// into the snake's own neck, because each turn is legal against its immediate
/// predecessor even though the pair is not.
mod queueDir(s: int, d: int) {
  if !inited { return }
  if state[s] != ALIVE { return }
  // the last direction the snake will be facing once the queue drains
  let last = if pend2[s] >= 0 then pend2[s] else if pend[s] >= 0 then pend[s] else dir[s]
  if d == last { return }
  if isReverse(last, d) { return }
  if pend[s] < 0 { pend[s] = d return }
  if pend2[s] < 0 { pend2[s] = d return }
  // both slots full - drop it, so mashing cannot build a queue that keeps
  // turning the snake after the player stops pressing
}

/// The seat's movement axes. Dispatched on `s` for the same reason the body
/// accessors are: there is no array of input readers.
mod fwdOf(s: int) -> float {
  if s == 0 { return i0.Forward }
  if s == 1 { return i1.Forward }
  if s == 2 { return i2.Forward }
  return i3.Forward
}

mod rgtOf(s: int) -> float {
  if s == 0 { return i0.Right }
  if s == 1 { return i1.Right }
  if s == 2 { return i2.Right }
  return i3.Right
}

/// A handler fires on the rising edge of `axis > 0.5`, once per physical press,
/// so a key the player never released cannot produce another.
///
/// Runs on the input chain, so it only RECORDS - the same rule the seat edges
/// follow. Deciding what a press MEANS reads `dir`, which movePhaseA rewrites,
/// and an input chain landing on the same tick as the Clock can read the
/// pre-drain heading: a turn legal against the old direction is a 180 against
/// the new one, and isReverse never sees it. takePress does that half.
mod pressDir(s: int, d: int) {
  if req[s] < 0 { req[s] = d return }
  if req2[s] < 0 { req2[s] = d return }
  // both slots full - the turn queue absorbs at most two per tick anyway
}

/// Drain one recorded press. The Clock's half of pressDir.
///
/// A press made while the seat is not ALIVE - the spawn fade, a dissolve, the
/// moment of joining - is dropped by queueDir. lastPress is recorded either
/// way, which is what lets holdSteer re-assert it once the snake is playable.
mod takePress(s: int) {
  let d = req[s]
  if d < 0 { return }
  lastPress[s] = d
  queueDir(s, d)
  req[s] = req2[s]
  req2[s] = -1
}

/// Both slots per seat, so a double-tap inside one tick reaches the turn queue
/// in the order it was pressed.
mod applyPresses() {
  takePress(0) takePress(0)
  takePress(1) takePress(1)
  takePress(2) takePress(2)
  takePress(3) takePress(3)
}

/// The seat's most recent press, if that key is STILL down - otherwise -1.
///
/// Deliberately not "whichever direction is currently held": a player holding D
/// who taps W wants up, and re-asserting the held D would snap them straight
/// back on the next tick.
mod stillHeld(s: int) -> int {
  let d = lastPress[s]
  if d < 0 { return -1 }
  if d == DIR_UP { if fwdOf(s) > 0.5 { return DIR_UP } return -1 }
  if d == DIR_DOWN { if fwdOf(s) < -0.5 { return DIR_DOWN } return -1 }
  if d == DIR_RIGHT { if rgtOf(s) > 0.5 { return DIR_RIGHT } return -1 }
  if rgtOf(s) < -0.5 { return DIR_LEFT }
  return -1
}

/// Re-assert a held key once per tick. Validity is queueDir's job, not this
/// one's: it refuses reverses and turns the snake is already making.
mod holdSteer(s: int) {
  if state[s] != ALIVE { return }
  if pend[s] >= 0 { return }
  let d = stillHeld(s)
  if d >= 0 { queueDir(s, d) }
}

mod applyHeld() {
  holdSteer(0) holdSteer(1) holdSteer(2) holdSteer(3)
}

// Idle
/// Is there anything left to do? A seat that is not EMPTY covers all three of
/// alive, fading in and dissolving; the fruit and the scoreboard are the two
/// things that outlive the last snake, so an empty board keeps ticking until
/// its last fruit has been dropped and the score line has been rebuilt to match.
///
/// Runs LAST in the tick, after everything that could set it.
mod settle() {
  busy = state[0] != EMPTY || state[1] != EMPTY || state[2] != EMPTY || state[3] != EMPTY
    || fruits.length() > 0 || scoreDirty
}

// Init
mod initBoard() {
  cell.clear() cell.resize(CELLS, 0)
  state.clear() state.resize(4, EMPTY)
  dir.clear() dir.resize(4, DIR_RIGHT)
  pend.clear() pend.resize(4, -1)
  pend2.clear() pend2.resize(4, -1)
  req.clear() req.resize(4, -1)
  req2.clear() req2.resize(4, -1)
  phase.clear() phase.resize(4, 0)
  sub.clear() sub.resize(4, 0)
  score.clear() score.resize(4, 0)
  grow.clear() grow.resize(4, 0)
  nextC.clear() nextC.resize(4, -1)
  vacate.clear() vacate.resize(4, -1)
  doom.clear() doom.resize(4, false)
  kills.clear() kills.resize(4, 0)
  totalKills.clear() totalKills.resize(4, 0)
  killer.clear() killer.resize(4, -1)
  joinReq.clear() joinReq.resize(4, false)
  leaveReq.clear() leaveReq.resize(4, false)
  justSpawned.clear() justSpawned.resize(4, false)
  lastPress.clear() lastPress.resize(4, -1)
  spawnC.clear() spawnC.resize(12, -1)

  b0.clear() b1.clear() b2.clear() b3.clear()
  fruits.clear()

  lay0 = BLANK lay1 = BLANK lay2 = BLANK lay3 = BLANK layF = BLANK
  scoreStr = ""
  scoreDirty = true
  inited = true

  // rising edges never fired for anyone already sitting at load
  if seatOccupied(0) { joinReq[0] = true }
  if seatOccupied(1) { joinReq[1] = true }
  if seatOccupied(2) { joinReq[2] = true }
  if seatOccupied(3) { joinReq[3] = true }
}

// Handlers
on i0.Forward > 0.5 { pressDir(0, DIR_UP) }
on i0.Forward < -0.5 { pressDir(0, DIR_DOWN) }
on i0.Right > 0.5 { pressDir(0, DIR_RIGHT) }
on i0.Right < -0.5 { pressDir(0, DIR_LEFT) }

on i1.Forward > 0.5 { pressDir(1, DIR_UP) }
on i1.Forward < -0.5 { pressDir(1, DIR_DOWN) }
on i1.Right > 0.5 { pressDir(1, DIR_RIGHT) }
on i1.Right < -0.5 { pressDir(1, DIR_LEFT) }

on i2.Forward > 0.5 { pressDir(2, DIR_UP) }
on i2.Forward < -0.5 { pressDir(2, DIR_DOWN) }
on i2.Right > 0.5 { pressDir(2, DIR_RIGHT) }
on i2.Right < -0.5 { pressDir(2, DIR_LEFT) }

on i3.Forward > 0.5 { pressDir(3, DIR_UP) }
on i3.Forward < -0.5 { pressDir(3, DIR_DOWN) }
on i3.Right > 0.5 { pressDir(3, DIR_RIGHT) }
on i3.Right < -0.5 { pressDir(3, DIR_LEFT) }

// Seat edges only RECORD a request. Doing the join inline would mutate
// board state from a second exec chain that can fire part-way through a
// clock tick. The clock is the only writer.
on sit0 { if inited { joinReq[0] = true } }
on !sit0 { if inited { leaveReq[0] = true } }
on sit1 { if inited { joinReq[1] = true } }
on !sit1 { if inited { leaveReq[1] = true } }
on sit2 { if inited { joinReq[2] = true } }
on !sit2 { if inited { leaveReq[2] = true } }
on sit3 { if inited { joinReq[3] = true } }
on !sit3 { if inited { leaveReq[3] = true } }

// Like the seat edges, reset only records a request - servicing it inside the
// Clock keeps that handler the sole writer of board state.
on reset { resetReq = true }

on Clock(interval = TICK, enabled = awake) {
  if !inited { initBoard() }
  if resetReq { resetReq = false initBoard() }
  if scoreDirty { rebuildScores() }
  servicePresence()
  advanceFades()
  advanceDissolves()
  applyPresses()
  applyHeld()
  moveSnakes()
  topUpFruit()
  settle()
}

// Outputs
@right out bg: string = BG_GRID
@right out red: string = lay0
@right out yellow: string = lay1
@right out green: string = lay2
@right out blue: string = lay3
@right out fruit: string = layF
@right out scores: string = scoreStr
