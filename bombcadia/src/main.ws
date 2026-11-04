// Four-player round-based Bomberman. All board state lives here; var, arrays
// and ports are not importable, and the board, the tables and the layer
// strings are one tightly-coupled unit.
@layout("cube") @fold

import { CELLS, STRLEN, BLANK, FLOOR_FIELD, W, H,
  DIR_UP, DIR_DOWN, DIR_RIGHT, DIR_LEFT,
  SEAT_EMPTY, SEAT_WAITING, SEAT_ALIVE, SEAT_DEAD,
  R_LOBBY, R_BUILD, R_PLAY, R_WIN,
  T_FLOOR, T_HARD, T_ITEM_BOMB, T_ITEM_FIRE, T_ITEM_SPEED,
  L_HARD, L_SOFT, L_ITEM, L_BOMB, L_FLAME, L_P0,
  TICK, BOMB_CAP, EXP_CAP, FUSE_TICKS, FLAME_TICKS,
  START_BOMBS, START_RANGE, MOVE_TICKS, MIN_MOVE_TICKS,
  MAX_BOMBS, MAX_RANGE, MAX_SPEED, MIN_PLAYERS,
  SD_ARM_TICKS, SD_PERIOD, WIN_TICKS, LEVEL_COUNT,
  G_HARD, G_SOFT, SOFT_FILL, G_EMPTY, G_BOMB, G_FLAME, G_DEAD,
  G_FIG, G_FIG_BOMB, G_FIG_L, G_FIG_R,
  sidx, levelAt, softVariant, spawnCell, stepCell, isSoft, isItem,
  softDrop, itemGlyph,} from "lib"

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

// Sound pulses
// Declared up here rather than with the value outputs at the bottom, because
// the mods that emit them are defined above that point and declaration-before-
// use is enforced.
//
// Each fires once per OCCURRENCE, not once per tick: a blast that destroys four
// soft blocks pulses `broke` four times in the same tick. That is deliberate -
// it is what makes a big explosion sound bigger than a small one - but it means
// the audio emitter on the other end has to tolerate repeats. `boom` is the
// exception: it fires once per tick that set anything off, however long the
// chain.
//
// A `fn` cannot fire an output, so the functions that cause these report back
// (a returned flag, or the pendBoom/pendBroke counts) and the caller fires the
// pulse.
@top out placed: exec // a bomb was dropped
@top out boom: exec // a bomb detonated
@top out broke: exec // a soft block was destroyed
@top out pickup: exec // a power-up was collected
@top out died: exec // a player died, by blast or by sudden-death block
@top out roundStart: exec // the board began building
@top out roundWin: exec // the round ended with a winner or a draw
@top out sudden: exec // the arena began closing in

// Input
// Declared up here rather than with the handlers at the bottom, because the
// per-tick seat sample reads these axes and declaration-before-use is enforced.
let i0 = pl0.InputReader()
let i1 = pl1.InputReader()
let i2 = pl2.InputReader()
let i3 = pl3.InputReader()

// Rich-text tags for the banner. Single-quoted, so the tags' own double quotes
// need no escaping.
const DIM_OPEN = '<color="888">' // empty seat, or out of the round
const RDY_OPEN = '<color="8f8">' // seated and ready
const TAG_CLOSE = '</>'
const SEAT_NAMES = ["RED", "YELLOW", "GREEN", "BLUE"]

// Layer strings
// 208 chars each, patched in place, never rebuilt. The floor is a constant
// output and has no var: nothing ever patches it.
var layHard: string = BLANK
var laySoft: string = BLANK
var layItem: string = BLANK
var layBomb: string = BLANK
var layFlame: string = BLANK
var layP0: string = BLANK
var layP1: string = BLANK
var layP2: string = BLANK
var layP3: string = BLANK
var bannerStr: string = ""
// The nine layers above, indexed by lib's L_* ids: lays[L_P0 + s] is seat s's
// figure layer. Filled by initBoard; the outputs still read the vars.
var lays: (*string)[]

// Board arrays, length CELLS
var tile: int[]
var flame: int[] // how many live explosions cover this cell, not a flag
var bombAt: int[] // bomb-table slot plus one, or 0

// Bomb table, length BOMB_CAP. Seat s owns slots s*MAX_BOMBS .. +MAX_BOMBS-1,
// so allocating probes four slots instead of scanning sixteen.
var bCell: int[] // -1 when free
var bFuse: int[]
var bOwner: int[]
var bRange: int[]

// Explosion table, length EXP_CAP
var eCell: int[] // -1 when free
var eLeft: int[]
// Arm lengths measured at ignition, four per explosion at k*4 + direction, so
// expiry clears exactly what ignition lit. Re-deriving them would overshoot,
// because the blast destroyed soft blocks on the way out.
var eArm: int[]

// Bombs the current detonation pass set off. A pass that sets off none ends
// the chain.
var detFired: int = 0
// Bombs and soft blocks this tick's blasts destroyed, pulsed out as `boom` and
// `broke` once the detonations finish.
var pendBoom: int = 0
var pendBroke: int = 0

// Per-seat, length 4
var state: int[]
var pos: int[]
var moveCd: int[]
var speed: int[]
var maxBombs: int[]
var liveBombs: int[]
var range: int[]
var wins: int[]
var lastPress: int[] // most recently PRESSED direction, -1 = none
var pendDir: int[] // a tap recorded but not yet acted on, -1 = none
var facing: int[] // the way the token is turned, which is NOT lastPress once a
// player walks into a wall. Only the brick renderer's yaw reads it.
var joinReq: bool[]
var leaveReq: bool[]
var ready: bool[] // per seat, cleared when a round starts or a seat empties
// The seat ports, sampled at the top of every tick. A `fn` body cannot read a
// port, so everything inside one reads these instead.
var seated: bool[]
var fwdAxis: float[]
var rgtAxis: float[]

// Round scalars
var roundState: int = 0
var roundTimer: int = 0
var levelIdx: int = 0
var lvl: string = ""
var sdArmed: bool = false
var sdX: int = 1
var sdY: int = 1
var sdLeft: int = 1
var sdRight: int = 1
var sdTop: int = 1
var sdBot: int = 1
var sdDir: int = 1
var sdWait: int = 0
var winTimer: int = 0
var winner: int = -1
var startedCount: int = 0 // seats that took the field this round
var inited: bool = false
var resetReq: bool = false
// A seat edge fired and the tick has not serviced it yet. Without this the
// Clock can switch off on the very tick the last player stands up: awake is
// busy || sitN, and in the lobby busy is false, so every sitN going false
// stops the Clock BEFORE it can redraw. The banner then freezes showing that
// player as still seated. Cleared by settle once the tick has run.
var presenceDirty: bool = false
// Derived, not state: settle() recomputes it at the end of every tick, so
// initBoard deliberately does not reset it.
var busy: bool = true

/// The Clock's `enabled` input. Every wake source must be readable while the
/// tick is stopped, which rules out joinReq/leaveReq: a pure array read is
/// WS007. The seat booleans stand in for them, and the `on sit` chain still
/// fires while the clock is idle, so the request is waiting when the tick wakes.
let awake = !inited || busy || resetReq || presenceDirty || sit0 || sit1 || sit2 || sit3

// Render primitive
/// The single funnel every cell mutation goes through: one character spliced
/// into one layer string.
///
/// This chip is the TEXT renderer, so the funnel only splices layer strings.
/// The physical-brick chip is a separate file with its own `mark` that sets
/// visibility flags instead - which is the whole reason every mutation routes
/// through one function.
fn mark(layer: int, c: int, ch: string) {
  let i = sidx(c)
  let h = lays[layer]
  let cur = *h
  *h = Fmt("{0}{1}{2}", cur.Substring(0, i), ch, cur.Substring(i + 1, STRLEN - i - 1))
}

/// Blank a cell on one layer. The only place that names G_EMPTY: a named
/// string used more than once is one shared gate, and a `fn` body cannot reach
/// a gate outside its plane (WS113).
fn erase(layer: int, c: int) {
  mark(layer, c, G_EMPTY)
}

fn seatedCount() -> int {
  var n: int = 0
  for o in seated { if o { n += 1 } }
  return n
}

/// Refresh the seat snapshots. Runs first thing every tick, so the whole tick
/// sees one consistent sample.
mod sampleSeats() {
  seated = [sit0, sit1, sit2, sit3]
  fwdAxis = [i0.Forward, i1.Forward, i2.Forward, i3.Forward]
  rgtAxis = [i0.Right, i1.Right, i2.Right, i3.Right]
}

// Input
/// What the direction handlers call. A handler fires on the rising edge of
/// `axis > 0.5`, once per physical press, so an edge landing while the seat is
/// not playable is gone, and a key the player never released cannot produce
/// another. Recording the press here is what lets stillHeld find it later.
fn pressDir(s: int, d: int) {
  lastPress[s] = d
  // A tap shorter than one tick would otherwise vanish: stillHeld only reports
  // a direction while the key is still down. Recording it here lets tryMove
  // consume it at its next move opportunity, so a quick tap still steps.
  pendDir[s] = d
}

/// The seat's most recent press, if that key is STILL down, otherwise -1.
/// Deliberately not "whichever direction is currently held": a player holding D
/// who taps W wants up, and re-asserting the held D would snap them back.
mod stillHeld(s: int) -> int {
  let d = lastPress[s]
  if d < 0 { return -1 }
  if d == DIR_UP { if fwdAxis[s] > 0.5 { return DIR_UP } return -1 }
  if d == DIR_DOWN { if fwdAxis[s] < -0.5 { return DIR_DOWN } return -1 }
  if d == DIR_RIGHT { if rgtAxis[s] > 0.5 { return DIR_RIGHT } return -1 }
  if rgtAxis[s] < -0.5 { return DIR_LEFT }
  return -1
}

/// The direction to move this tick: a pending tap first, then whatever is held.
mod nextDir(s: int) -> int {
  if pendDir[s] >= 0 { return pendDir[s] }
  return stillHeld(s)
}

// Lobby readout
/// Every occupied seat has readied. False when nobody is seated, so an empty
/// board cannot satisfy the start condition by vacuous truth.
fn allReady() -> bool {
  if seatedCount() <= 0 { return false }
  var all: bool = true
  for s in 0..4 { if seated[s] && !ready[s] { all = false } }
  return all
}

fn readyCount() -> int {
  var n: int = 0
  for s in 0..4 { if seated[s] && ready[s] { n += 1 } }
  return n
}

/// Three states, three treatments: grey for an empty seat, the decal's own
/// colour for seated-but-waiting, green for ready.
fn seatTag(s: int) -> string {
  let name = SEAT_NAMES[s]
  if !seated[s] { return Fmt("{0}{1}{2}", DIM_OPEN, name, TAG_CLOSE) }
  if ready[s] { return Fmt("{0}{1}{2}", RDY_OPEN, name, TAG_CLOSE) }
  return name
}

/// The lobby readout: who the chip currently sees, how many more it needs, and
/// - once enough are seated - who has readied up. This is deliberately driven by
/// `seated` (this tick's sample of the live ports) rather than by `state[]`, so
/// a seat that is wired but not yet serviced still lights up. That makes it a
/// wiring diagnostic as well as a readout.
/// Two lines: the seat row, then the prompt. The decal needs vertical room for
/// both - a one-line decal clips the second silently, which reads as the prompt
/// being missing rather than as a sizing problem.
fn buildLobbyBanner() {
  let have = seatedCount()
  let tail = if have < MIN_PLAYERS then Fmt("NEED {0} MORE", MIN_PLAYERS - have)
    else if !allReady() then Fmt("{0}/{1} READY - PRESS SPACE", readyCount(), have)
    else "STARTING"
  bannerStr = Fmt("{0}  {1}  {2}  {3}\n{4}", seatTag(0), seatTag(1), seatTag(2), seatTag(3), tail)
}

// Init
/// Single owner of board and table state: sizes and zeroes tile/flame/bombAt,
/// all four bomb-table arrays, the explosion table, the detonation queue, and
/// the nine layer strings. initBoard delegates to this instead of duplicating
/// the list, and startBuild calls it directly for a mid-session rebuild. A
/// later task adding a board or table array adds it here, once.
fn clearBoard() {
  tile.clear() tile.resize(CELLS, T_FLOOR)
  flame.clear() flame.resize(CELLS, 0)
  bombAt.clear() bombAt.resize(CELLS, 0)

  bCell.clear() bCell.resize(BOMB_CAP, -1)
  bFuse.clear() bFuse.resize(BOMB_CAP, 0)
  bOwner.clear() bOwner.resize(BOMB_CAP, -1)
  bRange.clear() bRange.resize(BOMB_CAP, 1)

  eCell.clear() eCell.resize(EXP_CAP, -1)
  eLeft.clear() eLeft.resize(EXP_CAP, 0)
  eArm.clear() eArm.resize(EXP_CAP * 4, 0)

  pendBoom = 0
  pendBroke = 0

  for l in 0..lays.length() { *lays[l] = BLANK }
}

/// The seat count fell below MIN_PLAYERS. Drop straight back to the lobby from
/// whatever state we were in. Deliberately NOT part of the win machinery: an
/// abandoned round has no winner and nothing to score, and waiting for the win
/// path to notice would leave a dead board on the wall until somebody sits down
/// again.
///
/// Does not reset pendDir/lastPress/moveCd/facing: that is safe only because
/// placeSeat() resets all four at the next round's build, before anything reads
/// them. If placeSeat ever stops resetting one of these, add it here too.
fn abandonRound() {
  clearBoard()
  state.fill(SEAT_EMPTY)
  ready.fill(false)
  roundState = R_LOBBY
  startedCount = 0
  winner = -1
  // No buildLobbyBanner() here: roundState is now R_LOBBY, so the Clock's own
  // R_LOBBY branch calls it this same tick. Calling it here too would just be
  // the same string built twice.
}

fn initBoard() {
  lays = [&layHard, &laySoft, &layItem, &layBomb, &layFlame, &layP0, &layP1, &layP2, &layP3]
  clearBoard()

  state.clear() state.resize(4, SEAT_EMPTY)
  pos.clear() pos.resize(4, -1)
  moveCd.clear() moveCd.resize(4, 0)
  speed.clear() speed.resize(4, 0)
  maxBombs.clear() maxBombs.resize(4, START_BOMBS)
  liveBombs.clear() liveBombs.resize(4, 0)
  range.clear() range.resize(4, START_RANGE)
  wins.clear() wins.resize(4, 0)
  lastPress.clear() lastPress.resize(4, -1)
  pendDir.clear() pendDir.resize(4, -1)
  facing.clear() facing.resize(4, DIR_RIGHT)
  leaveReq.clear() leaveReq.resize(4, false)
  ready.clear() ready.resize(4, false)
  // rising edges never fired for anyone already sitting at load
  joinReq.copyFrom(seated)

  roundState = R_LOBBY
  roundTimer = 0
  levelIdx = 0
  sdArmed = false
  winTimer = 0
  winner = -1
  buildLobbyBanner()
  inited = true
}

// Presence
// Sitting down only marks the seat WAITING. Entering the board happens at the
// next BUILDING, so nobody materialises into a live blast.
fn presenceSeat(s: int) {
  if leaveReq[s] {
    leaveReq[s] = false
    // Standing up kills your player immediately, which can end the round. Take
    // their figure off the board: without this the glyph stays painted at their
    // last cell, and only a SEAT_ALIVE seat has a valid pos[] to splice at -
    // WAITING/EMPTY carry pos = -1, and painting there would corrupt an
    // unrelated cell via sidx(-1).
    if state[s] == SEAT_ALIVE { erase(L_P0 + s, pos[s]) }
    state[s] = SEAT_EMPTY
    ready[s] = false
  }
  if joinReq[s] {
    joinReq[s] = false
    if seated[s] && state[s] == SEAT_EMPTY { state[s] = SEAT_WAITING }
  }
}

// Board build
/// One cell of the level template. `if` statements throughout: this mutates.
/// A `mod` rather than a `fn` because it names G_HARD and G_SOFT, which sudden
/// death names too (see erase).
mod buildCell(c: int) {
  let ch = lvl.Substring(sidx(c), 1)
  if ch == G_HARD {
    tile[c] = T_HARD
    mark(L_HARD, c, G_HARD)
    return
  }
  tile[c] = T_FLOOR
  if ch != G_SOFT { return }
  if Random(0, 99) >= SOFT_FILL { return }
  tile[c] = softVariant(Random(0, 99))
  mark(L_SOFT, c, G_SOFT)
}

mod startBuild() {
  clearBoard()
  ready.fill(false)
  lvl = levelAt(levelIdx)
  sdArmed = false
  roundState = R_BUILD
  bannerStr = "GET READY"
  emit roundStart
}

/// Which figure to draw for seat s right now. Facing picks the lean; standing
/// on your own live bomb raises the arms, which is the only visual cue that you
/// are currently inside your own blast radius.
fn figOf(s: int) -> string {
  if bombAt[pos[s]] > 0 { return G_FIG_BOMB }
  if facing[s] == DIR_LEFT { return G_FIG_L }
  if facing[s] == DIR_RIGHT { return G_FIG_R }
  return G_FIG
}

fn aliveCount() -> int {
  var n: int = 0
  for st in state { if st == SEAT_ALIVE { n += 1 } }
  return n
}

// Players
/// Put a waiting seat on the board at its corner. Called once per seat by the
/// build, so nobody materialises into a live blast.
fn placeSeat(s: int) {
  if !seated[s] { state[s] = SEAT_EMPTY return }
  state[s] = SEAT_ALIVE
  pos[s] = spawnCell(s)
  moveCd[s] = 0
  speed[s] = 0
  maxBombs[s] = START_BOMBS
  liveBombs[s] = 0
  range[s] = START_RANGE
  lastPress[s] = -1
  pendDir[s] = -1
  facing[s] = if s == 1 || s == 3 then DIR_LEFT else DIR_RIGHT
  mark(L_P0 + s, pos[s], figOf(s))
}

mod takeItem(s: int, c: int) {
  let t = tile[c]
  if t == T_ITEM_BOMB { maxBombs[s] = min(MAX_BOMBS, maxBombs[s] + 1) }
  if t == T_ITEM_FIRE { range[s] = min(MAX_RANGE, range[s] + 1) }
  if t == T_ITEM_SPEED { speed[s] = min(MAX_SPEED, speed[s] + 1) }
  tile[c] = T_FLOOR
  erase(L_ITEM, c)
}

/// Returns whether the step collected a power-up, for the caller to pulse
/// `pickup`.
fn tryMove(s: int) -> bool {
  if state[s] != SEAT_ALIVE { return false }
  if moveCd[s] > 0 { moveCd[s] -= 1 return false }
  let d = nextDir(s)
  // Consumed whether or not the move succeeds, so a tap into a wall does not
  // retry forever. It survives a cooldown because this line sits AFTER the
  // cooldown guard's early return.
  pendDir[s] = -1
  if d < 0 { return false }
  // Turned before the move is tested, so a player pinned against a wall can
  // still turn on the spot. Only the brick renderer's servo reads this.
  facing[s] = d
  mark(L_P0 + s, pos[s], figOf(s))
  let fromCell = pos[s]
  let n = stepCell(fromCell, d)
  if tile[n] == T_HARD { return false }
  if isSoft(tile[n]) { return false }
  // Blocking on ANY bomb is what gives the classic "walk off your own bomb but
  // not back onto it" behaviour, with no special case for the one you laid.
  if bombAt[n] > 0 { return false }
  erase(L_P0 + s, fromCell)
  pos[s] = n
  mark(L_P0 + s, n, figOf(s))
  let took = isItem(tile[n])
  if took { takeItem(s, n) }
  // Minus one because the guard at the top of this function spends a tick
  // returning before the move fires: setting N here yields a period of N+1 ticks.
  moveCd[s] = max(MIN_MOVE_TICKS, MOVE_TICKS - speed[s]) - 1
  return took
}

/// Seat s owns bomb slots s*MAX_BOMBS .. s*MAX_BOMBS + MAX_BOMBS - 1, so this
/// probes four slots rather than scanning all sixteen. Returns -1 when full.
mod allocBomb(s: int, c: int) -> int {
  var slot: int = -1
  for b in count(MAX_BOMBS, from = s * MAX_BOMBS) {
    if bCell[b] < 0 {
      bCell[b] = c
      bFuse[b] = FUSE_TICKS
      bOwner[b] = s
      bRange[b] = range[s]
      slot = b
      break
    }
  }
  return slot
}

/// Returns whether a bomb went down, for the caller to pulse `placed`.
fn placeBomb(s: int) -> bool {
  if state[s] != SEAT_ALIVE { return false }
  if liveBombs[s] >= maxBombs[s] { return false }
  let c = pos[s]
  if bombAt[c] > 0 { return false }
  if tile[c] != T_FLOOR { return false }
  let slot = allocBomb(s, c)
  if slot < 0 { return false }
  bombAt[c] = slot + 1
  liveBombs[s] += 1
  mark(L_BOMB, c, G_BOMB)
  mark(L_P0 + s, c, figOf(s))
  return true
}

/// Space does two jobs. In the lobby it toggles ready; in a live round it
/// places a bomb. Routing here rather than in the handlers keeps the four
/// seats' handlers identical and the mode decision in one place. `sit` is the
/// live port rather than this tick's sample, so a player who sits and readies
/// within one tick is not missed.
mod spaceDown(s: int, sit: bool) {
  if roundState == R_LOBBY {
    if sit { ready[s] = !ready[s] }
    return
  }
  if placeBomb(s) { emit placed }
}

/// Release a slot and its cell. Detonation and sudden death both funnel here so
/// the owner's live count can never drift.
fn freeBomb(i: int) {
  // Guard first: this is the shared funnel for releasing a slot, and detonation
  // and sudden death can both reach the same bomb on the same tick. Without it,
  // a second call reads bCell as -1 and writes bombAt[-1], or - if the slot was
  // reallocated in between - tears down whichever bomb now owns it.
  if bCell[i] < 0 { return }
  let c = bCell[i]
  let o = bOwner[i]
  bCell[i] = -1
  bOwner[i] = -1
  bombAt[c] = 0
  erase(L_BOMB, c)
  if o >= 0 { liveBombs[o] = max(0, liveBombs[o] - 1) }
}

// Explosions
/// Flame is a COUNT, not a flag. Two blasts crossing one cell each add one, so
/// the first to expire cannot extinguish the second's fire.
fn litCell(c: int) {
  flame[c] += 1
  if flame[c] == 1 { mark(L_FLAME, c, G_FLAME) }
}

fn unlitCell(c: int) {
  flame[c] -= 1
  if flame[c] > 0 { return }
  flame[c] = 0
  erase(L_FLAME, c)
}

/// A blast reaching a bomb zeroes its fuse, so the next detonation pass, still
/// this tick, sets it off.
mod chainBomb(i: int) {
  if bCell[i] < 0 { return }
  bFuse[i] = 0
}

/// Walk one arm out from the centre, up to r cells, and return how far it
/// actually reached, which expiry replays. Soft blocks it destroys are counted
/// into pendBroke.
fn igniteArm(center: int, d: int, r: int) -> int {
  var cur: int = center
  var len: int = 0
  for step in count(r, from = 1) {
    let n = stepCell(cur, d)
    let t = tile[n]
    if t == T_HARD { break }
    if isSoft(t) {
      tile[n] = softDrop(t)
      erase(L_SOFT, n)
      if isItem(tile[n]) { mark(L_ITEM, n, itemGlyph(tile[n])) }
      litCell(n)
      pendBroke += 1
      len = step
      break
    }
    if isItem(t) { tile[n] = T_FLOOR erase(L_ITEM, n) }
    if bombAt[n] > 0 { chainBomb(bombAt[n] - 1) }
    litCell(n)
    len = step
    cur = n
  }
  return len
}

/// Returns whether the bomb went off, for the caller to pulse `boom`.
fn detonate(i: int) -> bool {
  let c = bCell[i]
  let r = bRange[i]
  // Reserve BEFORE lighting anything. If the table is full the blast simply
  // does not happen yet: the bomb keeps its zero fuse, so a later pass picks it
  // up again and it detonates as soon as a slot frees. Lighting
  // first and then discovering there is nowhere to record it is what leaves
  // permanently lit, ungoverned tiles.
  let k = eCell.find(-1)
  if k < 0 { return false }
  eCell[k] = c
  eLeft[k] = FLAME_TICKS
  freeBomb(i)
  litCell(c)
  for d in 0..4 { eArm[k * 4 + d] = igniteArm(c, d, r) }
  return true
}

/// Replays exactly the arm length ignition measured. Re-deriving it from the
/// stop rules would overshoot: the blast turned soft blocks into floor on its
/// way out, so the walk would continue past where it originally stopped and
/// clear flames it never lit.
fn clearArm(center: int, d: int, n: int) {
  var cur: int = center
  for step in 0..n {
    cur = stepCell(cur, d)
    unlitCell(cur)
  }
}

fn expireExp(k: int) {
  if eCell[k] < 0 { return }
  if eLeft[k] > 0 { eLeft[k] -= 1 return }
  let c = eCell[k]
  unlitCell(c)
  for d in 0..4 { clearArm(c, d, eArm[k * 4 + d]) }
  eCell[k] = -1
}

// Sudden death
/// Convert one cell to hard block, clearing whatever was there. A cell that is
/// already hard - a level's permanent interior pillar, or one the walk already
/// crushed - is left alone: re-crushing it would repaint every layer for
/// nothing and could false-positive a death check on a cell nobody can stand
/// in. Whoever stands in the cell dies.
mod sdDrop(c: int) {
  if tile[c] == T_HARD { return }
  if bombAt[c] > 0 { freeBomb(bombAt[c] - 1) }
  if flame[c] > 0 { flame[c] = 0 erase(L_FLAME, c) }
  erase(L_SOFT, c)
  erase(L_ITEM, c)
  tile[c] = T_HARD
  mark(L_HARD, c, G_HARD)
  for s in 0..4 {
    if state[s] == SEAT_ALIVE && pos[s] == c {
      state[s] = SEAT_DEAD
      mark(L_P0 + s, c, G_DEAD)
      emit died
    }
  }
}

mod startSudden() {
  sdLeft = 1
  sdRight = W - 2
  sdTop = 1
  sdBot = H - 2
  sdX = 1
  sdY = 1
  sdDir = DIR_RIGHT
  sdWait = 0
  bannerStr = "SUDDEN DEATH"
  emit sudden
  sdDrop(sdY * W + sdX)
}

/// True once the walk has covered the interior: the bounds have crossed.
mod sdDone() -> bool {
  return sdLeft > sdRight || sdTop > sdBot
}

/// Advance one cell. Bounds-driven, NOT obstacle-driven: it walks the rectangle
/// by geometry and tightens the bound behind it at each corner, so permanent
/// interior pillars are simply cells it passes over.
///
/// Do NOT rewrite this to turn when the next cell is blocked. That is the
/// standard spiral fill and it only works on a rectangle with no interior
/// obstacles; every level here is a lattice of permanent pillars, and it
/// deadlocks after the outer ring with most of the arena untouched.
mod sdAdvance() {
  if sdDir == DIR_RIGHT {
    if sdX < sdRight { sdX = sdX + 1 return }
    sdTop = sdTop + 1
    sdDir = DIR_DOWN
    sdY = sdY + 1
    return
  }
  if sdDir == DIR_DOWN {
    if sdY < sdBot { sdY = sdY + 1 return }
    sdRight = sdRight - 1
    sdDir = DIR_LEFT
    sdX = sdX - 1
    return
  }
  if sdDir == DIR_LEFT {
    if sdX > sdLeft { sdX = sdX - 1 return }
    sdBot = sdBot - 1
    sdDir = DIR_UP
    sdY = sdY - 1
    return
  }
  if sdY > sdTop { sdY = sdY - 1 return }
  sdLeft = sdLeft + 1
  sdDir = DIR_RIGHT
  sdX = sdX + 1
}

/// One block every SD_PERIOD ticks, walking the interior corner to corner.
mod sdStep() {
  if sdWait > 0 { sdWait = sdWait - 1 return }
  if sdDone() { return }
  sdWait = SD_PERIOD
  sdAdvance()
  if sdDone() { return }
  sdDrop(sdY * W + sdX)
}

/// The last seat standing, or -1 when zero or several are alive.
fn soleSurvivor() -> int {
  if aliveCount() != 1 { return -1 }
  return state.find(SEAT_ALIVE)
}

/// Is the round over? With two or more starters, the last one standing wins.
/// With a single starter - solo practice - there is nobody to outlive, so the
/// round runs until they die. Without this split, a solo round ends on the tick
/// it begins, because one alive player already satisfies "only one left".
fn roundOver() -> bool {
  let n = aliveCount()
  if n == 0 { return true }
  if n == 1 && startedCount >= 2 { return true }
  return false
}

// Round machine
/// One FormatText gate, not seven concats: interpolation and `Fmt` lower to the
/// same gate, and this form reads better with four values interleaved.
fn buildScoreLine() {
  bannerStr = "RED ${wins[0]}   YELLOW ${wins[1]}   GREEN ${wins[2]}   BLUE ${wins[3]}"
}

/// A seat's name during a round: lit while alive, dimmed once dead or empty.
fn aliveTag(s: int) -> string {
  let name = SEAT_NAMES[s]
  if state[s] == SEAT_ALIVE { return name }
  return Fmt("{0}{1}{2}", DIM_OPEN, name, TAG_CLOSE)
}

/// Live status during a round. Without it the banner is blank mid-game and a
/// player cannot tell who is still alive, how long until sudden death, or
/// whether it has already started. Rebuilt every tick: the string only actually
/// changes once a second, when the countdown ticks over, so a decal re-render
/// costs nothing on the ticks in between.
fn buildPlayBanner() {
  let left = SD_ARM_TICKS - roundTimer
  let tail = if !sdArmed then Fmt("SUDDEN DEATH IN {0}s", left / 10)
    else if sdDone() then "ARENA SEALED"
    else "SUDDEN DEATH - CLOSING IN"
  bannerStr = Fmt("{0}  {1}  {2}  {3}\n{4}", aliveTag(0), aliveTag(1), aliveTag(2), aliveTag(3), tail)
}

/// Every bomb with a spent fuse goes off this tick, and so does every bomb those
/// blasts reach: a whole chain resolves in one tick. Each pass sets off the
/// ready bombs; a blast zeroes the fuses it reaches, and the next pass catches
/// them. Every pass that continues the chain uses up a bomb, so BOMB_CAP passes
/// always finish it.
///
/// `boom` fires once, after the passes and outside every loop: emitted from
/// inside the loops it never reached the output.
mod runDets() {
  for pass in 0..BOMB_CAP {
    detFired = 0
    for i in 0..BOMB_CAP {
      if bCell[i] >= 0 && bFuse[i] <= 0 {
        if detonate(i) { detFired += 1 }
      }
    }
    pendBoom += detFired
    if detFired == 0 { break }
  }
  if pendBoom > 0 { emit boom }
  pendBoom = 0
  for n in 0..pendBroke { emit broke }
  pendBroke = 0
}

mod playTick() {
  for s in 0..4 { if tryMove(s) { emit pickup } }
  for i in 0..BOMB_CAP { if bCell[i] >= 0 && bFuse[i] > 0 { bFuse[i] -= 1 } }
  runDets()
  for k in 0..EXP_CAP { expireExp(k) }
  for s in 0..4 {
    if state[s] == SEAT_ALIVE {
      if flame[pos[s]] > 0 {
        state[s] = SEAT_DEAD
        // A body is left on the board rather than the cell being blanked: it
        // shows survivors where the kill happened, and it clears on the next
        // rebuild.
        mark(L_P0 + s, pos[s], G_DEAD)
        emit died
      }
    }
  }
  roundTimer = roundTimer + 1
  if roundTimer == SD_ARM_TICKS { sdArmed = true startSudden() }
  if sdArmed { sdStep() }
  buildPlayBanner()
  if !roundOver() { return }
  // One survivor scores; zero means a blast took everyone left at once, or a
  // solo player blew themselves up.
  winner = soleSurvivor()
  if winner >= 0 {
    wins[winner] += 1
    bannerStr = "${SEAT_NAMES[winner]} WINS"
  } else {
    bannerStr = "DRAW"
  }
  winTimer = WIN_TICKS
  roundState = R_WIN
  emit roundWin
}

/// Note there is no seat-count check here. An emptied round is handled by
/// `abandonRound`, which the Clock runs before any state dispatch, so by the
/// time this returns to BUILDING the seats are known to be populated. Checking
/// again here would be a second, subtly different definition of "enough
/// players" - the kind that drifts.
mod winTick() {
  if winTimer > 0 { winTimer = winTimer - 1 return }
  buildScoreLine()
  levelIdx = (levelIdx + 1) % LEVEL_COUNT
  startBuild()
}

/// The whole board in one tick.
mod buildTick() {
  for c in 0..CELLS { buildCell(c) }
  for s in 0..4 { placeSeat(s) }
  // Someone sitting down mid-round never touches this: only the build writes
  // startedCount, and the build completes once per round.
  startedCount = aliveCount()
  roundState = R_PLAY
  roundTimer = 0
  bannerStr = ""
}

// Idle
/// Anything left to do? An empty lobby with nobody seated costs nothing.
mod settle() {
  busy = roundState != R_LOBBY
  // Cleared at the END of the tick, so the tick that woke on a seat edge has
  // already serviced it and rebuilt the banner before the Clock is allowed to
  // idle again.
  presenceDirty = false
}

// Handlers
/// One seat's edge handlers: four direction presses, space, and sitting down
/// or standing up. Handlers fire on port edges, so each seat needs its own set.
mod watchSeat(s: int, sit: bool, fwd: float, rgt: float, up: float) {
  on fwd > 0.5 { pressDir(s, DIR_UP) }
  on fwd < -0.5 { pressDir(s, DIR_DOWN) }
  on rgt > 0.5 { pressDir(s, DIR_RIGHT) }
  on rgt < -0.5 { pressDir(s, DIR_LEFT) }
  on up > 0.5 { spaceDown(s, sit) }
  on sit { if inited { joinReq[s] = true presenceDirty = true } }
  on !sit { if inited { leaveReq[s] = true presenceDirty = true } }
}

watchSeat(0, sit0, i0.Forward, i0.Right, i0.Up)
watchSeat(1, sit1, i1.Forward, i1.Right, i1.Up)
watchSeat(2, sit2, i2.Forward, i2.Right, i2.Up)
watchSeat(3, sit3, i3.Forward, i3.Right, i3.Up)

on reset { resetReq = true }

on Clock(interval = TICK, enabled = awake) {
  sampleSeats()
  if !inited { initBoard() }
  if resetReq { resetReq = false initBoard() }
  for s in 0..4 { presenceSeat(s) }
  if roundState != R_LOBBY && seatedCount() < MIN_PLAYERS { abandonRound() }
  if roundState == R_LOBBY { buildLobbyBanner() if seatedCount() >= MIN_PLAYERS && allReady() { startBuild() } }
  if roundState == R_BUILD { buildTick() }
  if roundState == R_PLAY { playTick() }
  if roundState == R_WIN { winTick() }
  settle()
}

// Outputs
@right out floor: string = FLOOR_FIELD
@right out hard: string = layHard
@right out soft: string = laySoft
@right out item: string = layItem
@right out bomb: string = layBomb
@right out flame: string = layFlame
@right out p0: string = layP0
@right out p1: string = layP1
@right out p2: string = layP2
@right out p3: string = layP3
@right out banner: string = bannerStr
