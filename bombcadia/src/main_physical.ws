// Four-player round-based Bombcadia, PHYSICAL BOARD build.
//
// Same game as main.ws, rendered to real bricks instead of text decals. It
// publishes a visibility flag per brick layer, a colour per cell, and a
// transform per player token, plus a tick exec the build drains to refresh.
// There are no layer strings here at all: no paint, no 208-character canvases,
// no Substring splicing. That is most of what main.ws spends its gates on.
//
// The engine below is currently DUPLICATED from main.ws. See the note at the
// foot of this file.
@layout("cube") @fold @flat

import { CELLS, W, H,
  DIR_UP, DIR_DOWN, DIR_RIGHT, DIR_LEFT,
  SEAT_EMPTY, SEAT_WAITING, SEAT_ALIVE, SEAT_DEAD,
  R_LOBBY, R_BUILD, R_PLAY, R_WIN,
  T_FLOOR, T_HARD, T_SOFT, T_SOFT_BOMB, T_SOFT_FIRE, T_SOFT_SPEED, T_ITEM_BOMB, T_ITEM_FIRE, T_ITEM_SPEED,
  L_HARD, L_SOFT, L_ITEM, L_BOMB, L_FLAME, L_P0,
  TICK, BOMB_CAP, EXP_CAP, DETS_PER_TICK, FUSE_TICKS, FLAME_TICKS,
  START_BOMBS, START_RANGE, MOVE_TICKS, MIN_MOVE_TICKS,
  MAX_BOMBS, MAX_RANGE, MAX_SPEED, MIN_PLAYERS,
  SD_ARM_TICKS, SD_PERIOD, WIN_TICKS, LEVEL_COUNT,
  G_HARD, G_SOFT, SOFT_FILL, G_EMPTY, G_BOMB, G_FLAME, G_DEAD,
  G_FIG, G_FIG_BOMB, G_FIG_L, G_FIG_R,
  G_ITEM_BOMB, G_ITEM_FIRE, G_ITEM_SPEED,
  sidx, levelAt, softVariant, spawnCell, stepCell, isSoft, isItem,
  softDrop, itemGlyph,
  cellX, cellY, yawOf,
  UPG_NONE, UPG_BOMB, UPG_FIRE, UPG_SPEED,
  CELL_FLOOR, CELL_HARD, CELL_SOFT, CELL_FIRE } from "lib"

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
// soft blocks pulses `broke` four times in the same tick, and a chain reaction
// pulses `boom` once per link. That is deliberate - it is what makes a big
// explosion sound bigger than a small one - but it means the audio emitter on
// the other end has to tolerate repeats.
@top out placed: exec // a bomb was dropped
@top out boom: exec // a bomb detonated
@top out broke: exec // a soft block was destroyed
@top out pickup: exec // a power-up was collected
@top out died: exec // a player died, by blast or by sudden-death block
@top out roundStart: exec // the board began building
@top out roundWin: exec // the round ended with a winner or a draw
@top out sudden: exec // the arena began closing in
// Fires at the END of every tick that changed anything, after all state and all
// flag arrays are settled. The physical build drains it to refresh: reading the
// arrays on this pulse cannot catch the board mid-update.
@bottom out tick: exec

// Input
// Declared up here rather than with the handlers at the bottom, because the
// steering mods sample these axes and declaration-before-use is enforced.
let i0 = pl0.InputReader()
let i1 = pl1.InputReader()
let i2 = pl2.InputReader()
let i3 = pl3.InputReader()

// Rich-text tags for the lobby banner. Single-quoted, so the tags' own double
// quotes need no escaping.
let DIM_OPEN = '<color="888">' // empty seat
let RDY_OPEN = '<color="8f8">' // seated and ready
let TAG_CLOSE = '</>'

var bannerStr: string = ""

// Physical-brick renderer
// Only two per-cell arrays are published: the grid, and the loose upgrade on
// each cell. Hard, soft and fire are all readable from the grid - 1, 2 to 5,
// and 9 - so separate flag arrays for them would be three more ports carrying
// nothing the grid does not already say.
// Loose power-up per cell, as an integer rather than three parallel flags: the
// brick build reads one value and picks a brick set. See UPG_* in lib.ws.
//   0 UPG_NONE   nothing here
//   1 UPG_BOMB   bomb-up
//   2 UPG_FIRE   fire-up
//   3 UPG_SPEED  speed-up
var upgrade: int[]
// A bomb sits ON a cell rather than being what the cell is made of, so it is a
// flag beside the grid rather than a grid value.
var visBomb: bool[]
// The grid as published, in the CELL_* display encoding. Maintained
// incrementally inside `mark` rather than by a sweep, because a sweep over 195
// cells cannot happen in a tick.
var gridOut: int[]
// tile value -> display code. A lookup rather than an if-ladder because this
// runs on every cell mutation: an ArrayVar read is one gate, four compares are
// not, and @fold cannot collapse compares against runtime array values.
// Filled once by initBoard; it is constant, so clearBoard leaves it alone.
var tileToCell: int[]

// Token transforms, one set per seat. Plain scalars rather than arrays because
// a scalar out port may not read an array element: `out p0x: float = px[0]` is
// WS007. Sixteen vars is the cost of that rule.
var p0x: float = 0.0
var p0y: float = 0.0
var p0yaw: float = 0.0
var p0shown: bool = false
var p0period: int = 0 // ticks to cross one cell, the slider's travel time
var p0dead: bool = false // killed this round, body still on the board
var p1x: float = 0.0
var p1y: float = 0.0
var p1yaw: float = 0.0
var p1shown: bool = false
var p1period: int = 0 // ticks to cross one cell, the slider's travel time
var p1dead: bool = false // killed this round, body still on the board
var p2x: float = 0.0
var p2y: float = 0.0
var p2yaw: float = 0.0
var p2shown: bool = false
var p2period: int = 0 // ticks to cross one cell, the slider's travel time
var p2dead: bool = false // killed this round, body still on the board
var p3x: float = 0.0
var p3y: float = 0.0
var p3yaw: float = 0.0
var p3shown: bool = false
var p3period: int = 0 // ticks to cross one cell, the slider's travel time
var p3dead: bool = false // killed this round, body still on the board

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
var eN: int[] // arm lengths measured at ignition, so expiry clears exactly
var eE: int[] // what ignition lit. Re-deriving them would overshoot, because
var eS: int[] // the blast destroyed soft blocks on the way out.
var eW: int[]

// Detonation queue, length DETS_PER_TICK. Finding ready bombs is cheap and
// unrolls over all 16 slots; detonating is expensive, so it runs from exactly
// DETS_PER_TICK call sites.
var detQ: int[]
var detN: int = 0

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

// Round scalars
var roundState: int = 0
var roundTimer: int = 0
var levelIdx: int = 0
var buildCursor: int = 0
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
/// WS007. The seat booleans stand in for them, and the `on sit0` chain still
/// fires while the clock is idle, so the request is waiting when the tick wakes.
let awake = !inited || busy || resetReq || presenceDirty || sit0 || sit1 || sit2 || sit3

/// Which loose power-up is on this cell, as an integer the brick build switches
/// on. Values are UPG_* in lib.ws.
mod markItem(c: int, ch: string) {
  if ch == G_ITEM_BOMB { upgrade[c] = UPG_BOMB return }
  if ch == G_ITEM_FIRE { upgrade[c] = UPG_FIRE return }
  if ch == G_ITEM_SPEED { upgrade[c] = UPG_SPEED return }
  upgrade[c] = UPG_NONE
}


/// What a cell is made of right now: floor, wall, soft block, or on fire.
/// Bombs are not part of this - a bomb sits on a cell, it is not what the cell
/// is made of - so they are published separately in `bombs`.
///
/// Reads the engine's own arrays rather than mirroring them into flags, so
/// there is nothing to keep in step.
mod cellCode(c: int) -> int {
  if flame[c] > 0 { return CELL_FIRE }
  return tileToCell[tile[c]]
}

/// The single funnel every cell mutation goes through. In this build it drives
/// the brick arrays; main.ws has the same funnel driving layer strings.
mod mark(layer: int, c: int, ch: string) {
  if layer == L_ITEM { markItem(c, ch) }
  if layer == L_BOMB { visBomb[c] = ch != G_EMPTY }
  // Every board layer recomputes the cell. The engine's arrays are already
  // current by the time mark runs, so this reads rather than mirrors.
  if layer <= L_FLAME { gridOut[c] = cellCode(c) }
}

mod seatOccupied(s: int) -> bool {
  return if s == 0 then sit0 else if s == 1 then sit1 else if s == 2 then sit2 else sit3
}

mod seatedCount() -> int {
  return (if sit0 then 1 else 0) + (if sit1 then 1 else 0)
    + (if sit2 then 1 else 0) + (if sit3 then 1 else 0)
}

// Input
/// The seat's movement axes. Dispatched on `s` for the same reason the layer
/// painters are: there is no array of input readers.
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

/// What the direction handlers call. A handler fires on the rising edge of
/// `axis > 0.5`, once per physical press, so an edge landing while the seat is
/// not playable is gone, and a key the player never released cannot produce
/// another. Recording the press here is what lets stillHeld find it later.
mod pressDir(s: int, d: int) {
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
  if d == DIR_UP { if fwdOf(s) > 0.5 { return DIR_UP } return -1 }
  if d == DIR_DOWN { if fwdOf(s) < -0.5 { return DIR_DOWN } return -1 }
  if d == DIR_RIGHT { if rgtOf(s) > 0.5 { return DIR_RIGHT } return -1 }
  if rgtOf(s) < -0.5 { return DIR_LEFT }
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
mod allReady() -> bool {
  if seatedCount() <= 0 { return false }
  if sit0 && !ready[0] { return false }
  if sit1 && !ready[1] { return false }
  if sit2 && !ready[2] { return false }
  if sit3 && !ready[3] { return false }
  return true
}

mod readyCount() -> int {
  return (if sit0 && ready[0] then 1 else 0) + (if sit1 && ready[1] then 1 else 0)
    + (if sit2 && ready[2] then 1 else 0) + (if sit3 && ready[3] then 1 else 0)
}

/// Three states, three treatments: grey for an empty seat, the decal's own
/// colour for seated-but-waiting, green for ready.
mod seatTag(s: int, label: string) -> string {
  if !seatOccupied(s) { return Fmt("{0}{1}{2}", DIM_OPEN, label, TAG_CLOSE) }
  if ready[s] { return Fmt("{0}{1}{2}", RDY_OPEN, label, TAG_CLOSE) }
  return label
}

/// The lobby readout: who the chip currently sees, how many more it needs, and
/// - once enough are seated - who has readied up. This is deliberately driven by
/// `seatOccupied` (the live port) rather than by `state[]`, so a seat that is
/// wired but not yet serviced still lights up. That makes it a wiring
/// diagnostic as well as a readout.
/// Two lines: the seat row, then the prompt. The decal needs vertical room for
/// both - a one-line decal clips the second silently, which reads as the prompt
/// being missing rather than as a sizing problem.
mod buildLobbyBanner() {
  let have = seatedCount()
  let tail = if have < MIN_PLAYERS then Fmt("NEED {0} MORE", MIN_PLAYERS - have)
    else if !allReady() then Fmt("{0}/{1} READY - PRESS SPACE", readyCount(), have)
    else "STARTING"
  bannerStr = Fmt("{0}  {1}  {2}  {3}\n{4}",
    seatTag(0, "RED"), seatTag(1, "YELLOW"), seatTag(2, "GREEN"), seatTag(3, "BLUE"), tail)
}

// Init
/// Single owner of board and table state: sizes and zeroes tile/flame/bombAt,
/// all four bomb-table arrays, all six explosion-table arrays, the detonation
/// queue, and the nine layer strings. initBoard delegates to this instead of
/// duplicating the list, and startBuild calls it directly for a mid-session
/// rebuild. A later task adding a board or table array adds it here, once.
mod clearBoard() {
  tile.clear() tile.resize(CELLS, T_FLOOR)
  flame.clear() flame.resize(CELLS, 0)
  bombAt.clear() bombAt.resize(CELLS, 0)


  upgrade.clear() upgrade.resize(CELLS, UPG_NONE)
  visBomb.clear() visBomb.resize(CELLS, false)
  gridOut.clear() gridOut.resize(CELLS, CELL_FLOOR)

  bCell.clear() bCell.resize(BOMB_CAP, -1)
  bFuse.clear() bFuse.resize(BOMB_CAP, 0)
  bOwner.clear() bOwner.resize(BOMB_CAP, -1)
  bRange.clear() bRange.resize(BOMB_CAP, 1)

  eCell.clear() eCell.resize(EXP_CAP, -1)
  eLeft.clear() eLeft.resize(EXP_CAP, 0)
  eN.clear() eN.resize(EXP_CAP, 0)
  eE.clear() eE.resize(EXP_CAP, 0)
  eS.clear() eS.resize(EXP_CAP, 0)
  eW.clear() eW.resize(EXP_CAP, 0)

  detQ.clear() detQ.resize(DETS_PER_TICK, -1)
  detN = 0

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
mod abandonRound() {
  clearBoard()
  state[0] = SEAT_EMPTY
  state[1] = SEAT_EMPTY
  state[2] = SEAT_EMPTY
  state[3] = SEAT_EMPTY
  ready[0] = false
  ready[1] = false
  ready[2] = false
  ready[3] = false
  roundState = R_LOBBY
  startedCount = 0
  winner = -1
  // No buildLobbyBanner() here: roundState is now R_LOBBY, so the Clock's own
  // R_LOBBY branch calls it this same tick. Calling it here too would just be
  // the same string built twice.
}

mod initBoard() {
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
  joinReq.clear() joinReq.resize(4, false)
  leaveReq.clear() leaveReq.resize(4, false)
  ready.clear() ready.resize(4, false)

  roundState = R_LOBBY
  roundTimer = 0
  levelIdx = 0
  buildCursor = 0
  sdArmed = false
  winTimer = 0
  winner = -1
  buildLobbyBanner()
  // tile values 2 to 5 are all soft blocks (3 to 5 hide an item, which is
  // invisible); 6 to 8 are loose items lying on floor. Neither distinction
  // matters to something drawing terrain.
  tileToCell.clear() tileToCell.resize(9, CELL_FLOOR)
  tileToCell[T_HARD] = CELL_HARD
  tileToCell[T_SOFT] = CELL_SOFT
  tileToCell[T_SOFT_BOMB] = CELL_SOFT
  tileToCell[T_SOFT_FIRE] = CELL_SOFT
  tileToCell[T_SOFT_SPEED] = CELL_SOFT
  inited = true

  // rising edges never fired for anyone already sitting at load
  if seatOccupied(0) { joinReq[0] = true }
  if seatOccupied(1) { joinReq[1] = true }
  if seatOccupied(2) { joinReq[2] = true }
  if seatOccupied(3) { joinReq[3] = true }
}

// Presence
// Sitting down only marks the seat WAITING. Entering the board happens at the
// next BUILDING, so nobody materialises into a live blast.
mod presenceSeat(s: int) {
  if leaveReq[s] {
    leaveReq[s] = false
    // Standing up kills your player immediately, which can end the round. Take
    // their figure off the board: without this the glyph stays painted at their
    // last cell, and only a SEAT_ALIVE seat has a valid pos[] to splice at -
    // WAITING/EMPTY carry pos = -1, and painting there would corrupt an
    // unrelated cell via sidx(-1).
    if state[s] == SEAT_ALIVE { mark(L_P0 + s, pos[s], G_EMPTY) }
    state[s] = SEAT_EMPTY
    ready[s] = false
  }
  if joinReq[s] {
    joinReq[s] = false
    if seatOccupied(s) && state[s] == SEAT_EMPTY { state[s] = SEAT_WAITING }
  }
}

mod servicePresence() {
  presenceSeat(0) presenceSeat(1) presenceSeat(2) presenceSeat(3)
}

// Board build
/// One cell of the level template. `if` statements throughout: this mutates.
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

mod buildStep() {
  if buildCursor >= CELLS { return }
  buildCell(buildCursor)
  buildCursor = buildCursor + 1
}

/// The eight buildStep() calls below ARE BUILD_PER_TICK (lib.ws) made
/// concrete: a loop would advance more than one iteration per tick, which is
/// exactly what the cursor exists to avoid. The call count and BUILD_PER_TICK
/// are not otherwise connected, so changing one means changing the other by hand.
mod buildBatch() {
  buildStep() buildStep() buildStep() buildStep()
  buildStep() buildStep() buildStep() buildStep()
}

mod startBuild() {
  clearBoard()
  ready[0] = false
  ready[1] = false
  ready[2] = false
  ready[3] = false
  lvl = levelAt(levelIdx)
  buildCursor = 0
  sdArmed = false
  roundState = R_BUILD
  bannerStr = "GET READY"
  emit roundStart
}

/// Which figure to draw for seat s right now. Facing picks the lean; standing
/// on your own live bomb raises the arms, which is the only visual cue that you
/// are currently inside your own blast radius.
mod figOf(s: int) -> string {
  if bombAt[pos[s]] > 0 { return G_FIG_BOMB }
  if facing[s] == DIR_LEFT { return G_FIG_L }
  if facing[s] == DIR_RIGHT { return G_FIG_R }
  return G_FIG
}

// Players
/// Put a waiting seat on the board at its corner. Called once per seat by the
/// build, so nobody materialises into a live blast.
mod placeSeat(s: int) {
  if !seatOccupied(s) { state[s] = SEAT_EMPTY return }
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

mod placeAll() {
  placeSeat(0) placeSeat(1) placeSeat(2) placeSeat(3)
  // aliveCount() doesn't exist yet (it arrives in Task 9), so the count is
  // inlined here: a seat "started" this round iff placeSeat just marked it
  // SEAT_ALIVE, not SEAT_EMPTY. Someone sitting down mid-round never touches
  // this - only placeAll writes startedCount, and placeAll only runs once,
  // at build completion.
  startedCount = 0
  if state[0] == SEAT_ALIVE { startedCount = startedCount + 1 }
  if state[1] == SEAT_ALIVE { startedCount = startedCount + 1 }
  if state[2] == SEAT_ALIVE { startedCount = startedCount + 1 }
  if state[3] == SEAT_ALIVE { startedCount = startedCount + 1 }
}

mod takeItem(s: int, c: int) {
  let t = tile[c]
  if t == T_ITEM_BOMB { maxBombs[s] = min(MAX_BOMBS, maxBombs[s] + 1) }
  if t == T_ITEM_FIRE { range[s] = min(MAX_RANGE, range[s] + 1) }
  if t == T_ITEM_SPEED { speed[s] = min(MAX_SPEED, speed[s] + 1) }
  tile[c] = T_FLOOR
  mark(L_ITEM, c, G_EMPTY)
  emit pickup
}

mod tryMove(s: int) {
  if state[s] != SEAT_ALIVE { return }
  if moveCd[s] > 0 { moveCd[s] = moveCd[s] - 1 return }
  let d = nextDir(s)
  // Consumed whether or not the move succeeds, so a tap into a wall does not
  // retry forever. It survives a cooldown because this line sits AFTER the
  // cooldown guard's early return.
  pendDir[s] = -1
  if d < 0 { return }
  // Turned before the move is tested, so a player pinned against a wall can
  // still turn on the spot. Only the brick renderer's servo reads this.
  facing[s] = d
  mark(L_P0 + s, pos[s], figOf(s))
  let fromCell = pos[s]
  let n = stepCell(fromCell, d)
  if tile[n] == T_HARD { return }
  if isSoft(tile[n]) { return }
  // Blocking on ANY bomb is what gives the classic "walk off your own bomb but
  // not back onto it" behaviour, with no special case for the one you laid.
  if bombAt[n] > 0 { return }
  mark(L_P0 + s, fromCell, G_EMPTY)
  pos[s] = n
  mark(L_P0 + s, n, figOf(s))
  if isItem(tile[n]) { takeItem(s, n) }
  // Minus one because the guard at the top of this mod spends a tick returning
  // before the move fires: setting N here yields a period of N+1 ticks.
  moveCd[s] = max(MIN_MOVE_TICKS, MOVE_TICKS - speed[s]) - 1
}

mod stepPlayers() {
  tryMove(0) tryMove(1) tryMove(2) tryMove(3)
}

/// The slider glides the token toward this target, which is what turns a
/// one-cell hop into smooth motion without the game logic knowing about it.
/// The servo turns it to face `facing`, which is NOT the pressed direction once
/// a player walks into a wall.
/// How many ticks a token has to cross one cell. This is the slider's travel
/// time: set the glide to finish in exactly this many ticks and the token
/// arrives as the next step begins. It already accounts for speed pickups, so a
/// build never needs to know MOVE_TICKS or the cooldown floor.
///
/// Ticks, not seconds, because every other timing value in this circuit is in
/// ticks. Multiply by TICK for seconds.
mod movePeriod(s: int) -> int {
  return max(MIN_MOVE_TICKS, MOVE_TICKS - speed[s])
}

mod pushToken(s: int) {
  let c = max(0, pos[s])
  let shown = state[s] == SEAT_ALIVE
  let x = cellX(c)
  let y = cellY(c)
  let yaw = yawOf(facing[s])
  let period = movePeriod(s)
  let dead = state[s] == SEAT_DEAD
  if s == 0 { p0shown = shown p0x = x p0y = y p0yaw = yaw p0period = period p0dead = dead return }
  if s == 1 { p1shown = shown p1x = x p1y = y p1yaw = yaw p1period = period p1dead = dead return }
  if s == 2 { p2shown = shown p2x = x p2y = y p2yaw = yaw p2period = period p2dead = dead return }
  p3shown = shown p3x = x p3y = y p3yaw = yaw p3period = period p3dead = dead
}

mod pushTokens() {
  pushToken(0) pushToken(1) pushToken(2) pushToken(3)
}

// Bombs
/// Seat s owns bomb slots s*MAX_BOMBS .. s*MAX_BOMBS + MAX_BOMBS - 1, so this
/// probes four slots rather than scanning all sixteen. Returns -1 when full.
mod allocBomb(s: int, c: int) -> int {
  let b = s * MAX_BOMBS
  if bCell[b] < 0 { bCell[b] = c bFuse[b] = FUSE_TICKS bOwner[b] = s bRange[b] = range[s] return b }
  if bCell[b + 1] < 0 { bCell[b + 1] = c bFuse[b + 1] = FUSE_TICKS bOwner[b + 1] = s bRange[b + 1] = range[s] return b + 1 }
  if bCell[b + 2] < 0 { bCell[b + 2] = c bFuse[b + 2] = FUSE_TICKS bOwner[b + 2] = s bRange[b + 2] = range[s] return b + 2 }
  if bCell[b + 3] < 0 { bCell[b + 3] = c bFuse[b + 3] = FUSE_TICKS bOwner[b + 3] = s bRange[b + 3] = range[s] return b + 3 }
  return -1
}

mod placeBomb(s: int) {
  if state[s] != SEAT_ALIVE { return }
  if liveBombs[s] >= maxBombs[s] { return }
  let c = pos[s]
  if bombAt[c] > 0 { return }
  if tile[c] != T_FLOOR { return }
  let slot = allocBomb(s, c)
  if slot < 0 { return }
  bombAt[c] = slot + 1
  liveBombs[s] = liveBombs[s] + 1
  mark(L_BOMB, c, G_BOMB)
  mark(L_P0 + s, c, figOf(s))
  emit placed
}

/// Space does two jobs. In the lobby it toggles ready; in a live round it
/// places a bomb. Routing here rather than in the handlers keeps the four
/// handlers identical and the mode decision in one place.
mod spaceDown(s: int) {
  if roundState == R_LOBBY {
    if seatOccupied(s) { ready[s] = !ready[s] }
    return
  }
  placeBomb(s)
}

/// Release a slot and its cell. Detonation and sudden death both funnel here so
/// the owner's live count can never drift.
mod freeBomb(i: int) {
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
  mark(L_BOMB, c, G_EMPTY)
  if o >= 0 { liveBombs[o] = max(0, liveBombs[o] - 1) }
}

mod tickBomb(i: int) {
  if bCell[i] < 0 || bFuse[i] <= 0 {
    return
  } else {
    bFuse[i] -= 1
  }
}

mod tickBombs() {
  tickBomb(0) tickBomb(1) tickBomb(2) tickBomb(3)
  tickBomb(4) tickBomb(5) tickBomb(6) tickBomb(7)
  tickBomb(8) tickBomb(9) tickBomb(10) tickBomb(11)
  tickBomb(12) tickBomb(13) tickBomb(14) tickBomb(15)
}

// Explosions
/// Flame is a COUNT, not a flag. Two blasts crossing one cell each add one, so
/// the first to expire cannot extinguish the second's fire.
mod litCell(c: int) {
  flame[c] = flame[c] + 1
  if flame[c] == 1 { mark(L_FLAME, c, G_FLAME) }
}

mod unlitCell(c: int) {
  flame[c] = flame[c] - 1
  if flame[c] > 0 { return }
  flame[c] = 0
  mark(L_FLAME, c, G_EMPTY)
}

/// A blast reaching a bomb zeroes its fuse; the NEXT tick detonates it. Mods
/// cannot recurse (WS020), so chains advance one link per tick.
mod chainBomb(i: int) {
  if bCell[i] < 0 { return }
  bFuse[i] = 0
}

/// One unrolled step of one arm. `blocked` latches so later steps no-op, and
/// `len` records how far the arm actually reached, which expiry replays.
mod armStep(cur: *int, blocked: *bool, len: *int, d: int, r: int, step: int) {
  if blocked { return }
  if step > r { blocked = true return }
  let n = stepCell(cur, d)
  let t = tile[n]
  if t == T_HARD { blocked = true return }
  if isSoft(t) {
    tile[n] = softDrop(t)
    mark(L_SOFT, n, G_EMPTY)
    if isItem(tile[n]) { mark(L_ITEM, n, itemGlyph(tile[n])) }
    litCell(n)
    emit broke
    len = step
    blocked = true
    return
  }
  if isItem(t) { tile[n] = T_FLOOR mark(L_ITEM, n, G_EMPTY) }
  if bombAt[n] > 0 { chainBomb(bombAt[n] - 1) }
  litCell(n)
  len = step
  cur = n
}

mod igniteArm(center: int, d: int, r: int) -> int {
  var cur: int = center
  var blocked: bool = false
  var len: int = 0
  armStep(&cur, &blocked, &len, d, r, 1)
  armStep(&cur, &blocked, &len, d, r, 2)
  armStep(&cur, &blocked, &len, d, r, 3)
  armStep(&cur, &blocked, &len, d, r, 4)
  armStep(&cur, &blocked, &len, d, r, 5)
  return len
}

/// Reserve a slot and mark it occupied so nothing else can take it. Returns -1
/// when the table is full.
mod reserveExp(c: int) -> int {
  if eCell[0] < 0 { eCell[0] = c eLeft[0] = FLAME_TICKS return 0 }
  if eCell[1] < 0 { eCell[1] = c eLeft[1] = FLAME_TICKS return 1 }
  if eCell[2] < 0 { eCell[2] = c eLeft[2] = FLAME_TICKS return 2 }
  if eCell[3] < 0 { eCell[3] = c eLeft[3] = FLAME_TICKS return 3 }
  if eCell[4] < 0 { eCell[4] = c eLeft[4] = FLAME_TICKS return 4 }
  if eCell[5] < 0 { eCell[5] = c eLeft[5] = FLAME_TICKS return 5 }
  if eCell[6] < 0 { eCell[6] = c eLeft[6] = FLAME_TICKS return 6 }
  if eCell[7] < 0 { eCell[7] = c eLeft[7] = FLAME_TICKS return 7 }
  if eCell[8] < 0 { eCell[8] = c eLeft[8] = FLAME_TICKS return 8 }
  if eCell[9] < 0 { eCell[9] = c eLeft[9] = FLAME_TICKS return 9 }
  if eCell[10] < 0 { eCell[10] = c eLeft[10] = FLAME_TICKS return 10 }
  if eCell[11] < 0 { eCell[11] = c eLeft[11] = FLAME_TICKS return 11 }
  if eCell[12] < 0 { eCell[12] = c eLeft[12] = FLAME_TICKS return 12 }
  if eCell[13] < 0 { eCell[13] = c eLeft[13] = FLAME_TICKS return 13 }
  if eCell[14] < 0 { eCell[14] = c eLeft[14] = FLAME_TICKS return 14 }
  if eCell[15] < 0 { eCell[15] = c eLeft[15] = FLAME_TICKS return 15 }
  if eCell[16] < 0 { eCell[16] = c eLeft[16] = FLAME_TICKS return 16 }
  if eCell[17] < 0 { eCell[17] = c eLeft[17] = FLAME_TICKS return 17 }
  if eCell[18] < 0 { eCell[18] = c eLeft[18] = FLAME_TICKS return 18 }
  if eCell[19] < 0 { eCell[19] = c eLeft[19] = FLAME_TICKS return 19 }
  return -1
}

/// Record the measured arm lengths once ignition has walked them.
mod setExpArms(k: int, n: int, e: int, s: int, w: int) {
  eN[k] = n eE[k] = e eS[k] = s eW[k] = w
}

mod detonate(i: int) {
  let c = bCell[i]
  let r = bRange[i]
  // Reserve BEFORE lighting anything. If the table is full the blast simply
  // does not happen this tick: the bomb keeps its zero fuse, so queueDets picks
  // it up again next tick and it detonates as soon as a slot frees. Lighting
  // first and then discovering there is nowhere to record it is what leaves
  // permanently lit, ungoverned tiles.
  let k = reserveExp(c)
  if k < 0 { return }
  freeBomb(i)
  litCell(c)
  let n = igniteArm(c, DIR_UP, r)
  let e = igniteArm(c, DIR_RIGHT, r)
  let s = igniteArm(c, DIR_DOWN, r)
  let w = igniteArm(c, DIR_LEFT, r)
  setExpArms(k, n, e, s, w)
  emit boom
}

/// Cheap: unrolls over all sixteen slots to find ready bombs.
mod queueDet(i: int) {
  if detN >= DETS_PER_TICK { return }
  if bCell[i] < 0 { return }
  if bFuse[i] > 0 { return }
  detQ[detN] = i
  detN = detN + 1
}

mod queueDets() {
  queueDet(0) queueDet(1) queueDet(2) queueDet(3)
  queueDet(4) queueDet(5) queueDet(6) queueDet(7)
  queueDet(8) queueDet(9) queueDet(10) queueDet(11)
  queueDet(12) queueDet(13) queueDet(14) queueDet(15)
}

/// Expensive: detonate inlines here and nowhere else, so the cross-walk exists
/// in exactly DETS_PER_TICK copies rather than sixteen.
mod runDets() {
  if detN > 0 { detonate(detQ[0]) }
  if detN > 1 { detonate(detQ[1]) }
  if detN > 2 { detonate(detQ[2]) }
  if detN > 3 { detonate(detQ[3]) }
  detN = 0
}

mod armClear(cur: *int, d: int, n: int, step: int) {
  if step > n { return }
  let c = stepCell(cur, d)
  unlitCell(c)
  cur = c
}

/// Replays exactly the arm length ignition measured. Re-deriving it from the
/// stop rules would overshoot: the blast turned soft blocks into floor on its
/// way out, so the walk would continue past where it originally stopped and
/// clear flames it never lit.
mod clearArm(center: int, d: int, n: int) {
  var cur: int = center
  armClear(&cur, d, n, 1)
  armClear(&cur, d, n, 2)
  armClear(&cur, d, n, 3)
  armClear(&cur, d, n, 4)
  armClear(&cur, d, n, 5)
}

mod expireExp(k: int) {
  if eCell[k] < 0 { return }
  if eLeft[k] > 0 { eLeft[k] = eLeft[k] - 1 return }
  let c = eCell[k]
  unlitCell(c)
  clearArm(c, DIR_UP, eN[k])
  clearArm(c, DIR_RIGHT, eE[k])
  clearArm(c, DIR_DOWN, eS[k])
  clearArm(c, DIR_LEFT, eW[k])
  eCell[k] = -1
}

mod tickExps() {
  expireExp(0) expireExp(1) expireExp(2) expireExp(3)
  expireExp(4) expireExp(5) expireExp(6) expireExp(7)
  expireExp(8) expireExp(9) expireExp(10) expireExp(11)
  expireExp(12) expireExp(13) expireExp(14) expireExp(15)
  expireExp(16) expireExp(17) expireExp(18) expireExp(19)
}

// Deaths
mod checkDeath(s: int) {
  if state[s] != SEAT_ALIVE { return }
  if flame[pos[s]] <= 0 { return }
  state[s] = SEAT_DEAD
  // A body is left on the board rather than the cell being blanked: it shows
  // survivors where the kill happened, and it clears on the next rebuild.
  mark(L_P0 + s, pos[s], G_DEAD)
  emit died
}

mod checkDeaths() {
  checkDeath(0) checkDeath(1) checkDeath(2) checkDeath(3)
}

// Sudden death
/// Convert one cell to hard block, clearing whatever was there. A cell that is
/// already hard - a level's permanent interior pillar, or one the walk already
/// crushed - is left alone: re-crushing it would repaint every layer for
/// nothing and could false-positive a death check on a cell nobody can stand
/// in.
mod sdDrop(c: int) {
  if tile[c] == T_HARD { return }
  if bombAt[c] > 0 { freeBomb(bombAt[c] - 1) }
  if flame[c] > 0 { flame[c] = 0 mark(L_FLAME, c, G_EMPTY) }
  mark(L_SOFT, c, G_EMPTY)
  mark(L_ITEM, c, G_EMPTY)
  tile[c] = T_HARD
  mark(L_HARD, c, G_HARD)
  if state[0] == SEAT_ALIVE && pos[0] == c { state[0] = SEAT_DEAD mark(L_P0, c, G_DEAD) emit died }
  if state[1] == SEAT_ALIVE && pos[1] == c { state[1] = SEAT_DEAD mark(L_P0 + 1, c, G_DEAD) emit died }
  if state[2] == SEAT_ALIVE && pos[2] == c { state[2] = SEAT_DEAD mark(L_P0 + 2, c, G_DEAD) emit died }
  if state[3] == SEAT_ALIVE && pos[3] == c { state[3] = SEAT_DEAD mark(L_P0 + 3, c, G_DEAD) emit died }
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

mod aliveCount() -> int {
  return (if state[0] == SEAT_ALIVE then 1 else 0)
    + (if state[1] == SEAT_ALIVE then 1 else 0)
    + (if state[2] == SEAT_ALIVE then 1 else 0)
    + (if state[3] == SEAT_ALIVE then 1 else 0)
}

/// The last seat standing, or -1 when zero or several are alive.
mod soleSurvivor() -> int {
  if aliveCount() != 1 { return -1 }
  if state[0] == SEAT_ALIVE { return 0 }
  if state[1] == SEAT_ALIVE { return 1 }
  if state[2] == SEAT_ALIVE { return 2 }
  return 3
}

/// Is the round over? With two or more starters, the last one standing wins.
/// With a single starter - solo practice - there is nobody to outlive, so the
/// round runs until they die. Without this split, a solo round ends on the tick
/// it begins, because one alive player already satisfies "only one left".
mod roundOver() -> bool {
  if aliveCount() == 0 { return true }
  if aliveCount() == 1 && startedCount >= 2 { return true }
  return false
}

mod seatLabel(s: int) -> string {
  if s == 0 { return "RED" }
  if s == 1 { return "YELLOW" }
  if s == 2 { return "GREEN" }
  return "BLUE"
}

// Round machine
/// One FormatText gate, not seven concats: interpolation and `Fmt` lower to the
/// same gate, and this form reads better with four values interleaved.
mod buildScoreLine() {
  bannerStr = "RED ${wins[0]}   YELLOW ${wins[1]}   GREEN ${wins[2]}   BLUE ${wins[3]}"
}

/// A seat's name during a round: lit while alive, dimmed once dead or empty.
mod aliveTag(s: int, label: string) -> string {
  if state[s] == SEAT_ALIVE { return label }
  return Fmt("{0}{1}{2}", DIM_OPEN, label, TAG_CLOSE)
}

/// Live status during a round. Without it the banner is blank mid-game and a
/// player cannot tell who is still alive, how long until sudden death, or
/// whether it has already started. Rebuilt every tick: the string only actually
/// changes once a second, when the countdown ticks over, so a decal re-render
/// costs nothing on the ticks in between.
mod buildPlayBanner() {
  let left = SD_ARM_TICKS - roundTimer
  let tail = if !sdArmed then Fmt("SUDDEN DEATH IN {0}s", left / 10)
    else if sdDone() then "ARENA SEALED"
    else "SUDDEN DEATH - CLOSING IN"
  bannerStr = Fmt("{0}  {1}  {2}  {3}\n{4}",
    aliveTag(0, "RED"), aliveTag(1, "YELLOW"), aliveTag(2, "GREEN"), aliveTag(3, "BLUE"), tail)
}

mod playTick() {
  stepPlayers()
  tickBombs()
  queueDets()
  runDets()
  tickExps()
  checkDeaths()
  roundTimer = roundTimer + 1
  if roundTimer == SD_ARM_TICKS { sdArmed = true startSudden() }
  if sdArmed { sdStep() }
  buildPlayBanner()
  if !roundOver() { return }
  // One survivor scores; zero means a blast took everyone left at once, or a
  // solo player blew themselves up.
  winner = soleSurvivor()
  if winner >= 0 { wins[winner] = wins[winner] + 1 }
  bannerStr = if winner >= 0 then "${seatLabel(winner)} WINS" else "DRAW"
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

mod buildTick() {
  buildBatch()
  if buildCursor < CELLS { return }
  placeAll()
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

on i0.Up > 0.5 { spaceDown(0) }
on i1.Up > 0.5 { spaceDown(1) }
on i2.Up > 0.5 { spaceDown(2) }
on i3.Up > 0.5 { spaceDown(3) }

on sit0 { if inited { joinReq[0] = true presenceDirty = true } }
on !sit0 { if inited { leaveReq[0] = true presenceDirty = true } }
on sit1 { if inited { joinReq[1] = true presenceDirty = true } }
on !sit1 { if inited { leaveReq[1] = true presenceDirty = true } }
on sit2 { if inited { joinReq[2] = true presenceDirty = true } }
on !sit2 { if inited { leaveReq[2] = true presenceDirty = true } }
on sit3 { if inited { joinReq[3] = true presenceDirty = true } }
on !sit3 { if inited { leaveReq[3] = true presenceDirty = true } }

on reset { resetReq = true }

on Clock(interval = TICK, enabled = awake) {
  if !inited { initBoard() }
  if resetReq { resetReq = false initBoard() }
  servicePresence()
  if roundState != R_LOBBY && seatedCount() < MIN_PLAYERS { abandonRound() }
  if roundState == R_LOBBY { buildLobbyBanner() if seatedCount() >= MIN_PLAYERS && allReady() { startBuild() } }
  if roundState == R_BUILD { buildTick() }
  if roundState == R_PLAY { playTick() }
  if roundState == R_WIN { winTick() }
  pushTokens()
  settle()
  emit tick
}

// Outputs
@right out banner: string = bannerStr
// What each cell should look like, one value per cell, floor = 0:
//   0 floor   1 wall   2 soft block   3 on fire
//
// What the cell is MADE OF. Bombs are in `bombs` and loose items in
// `upgrades`, because both sit on a cell rather than being the cell.
// Hidden items never appear here: they are invisible by definition.
@right out grid: int[] = gridOut
@right out upgrades: int[] = upgrade
@right out bombs: bool[] = visBomb
// Per seat. X and Y are in CELLS on the same grid the arrays index: x 0..14,
// y 0..12, wall ring included, so the top-left playable cell is (1, 1) and
// grid[y*15 + x] is the cell a token is standing on. Multiply by your own brick
// spacing. Yaw is degrees for a servo.
// MoveTicks is how many ticks the token has to cross one cell - the slider's
// travel time - and it already accounts for speed pickups, so HIGHER IS SLOWER.
// Shown means alive and on the board; Dead means killed with the body still
// lying there until the next rebuild. Both false means the seat is empty.
@right out pl0X: float = p0x
@right out pl0Y: float = p0y
@right out pl0Yaw: float = p0yaw
@right out pl0Shown: bool = p0shown
@right out pl0MoveTicks: int = p0period
@right out pl0Dead: bool = p0dead
@right out pl1X: float = p1x
@right out pl1Y: float = p1y
@right out pl1Yaw: float = p1yaw
@right out pl1Shown: bool = p1shown
@right out pl1MoveTicks: int = p1period
@right out pl1Dead: bool = p1dead
@right out pl2X: float = p2x
@right out pl2Y: float = p2y
@right out pl2Yaw: float = p2yaw
@right out pl2Shown: bool = p2shown
@right out pl2MoveTicks: int = p2period
@right out pl2Dead: bool = p2dead
@right out pl3X: float = p3x
@right out pl3Y: float = p3y
@right out pl3Yaw: float = p3yaw
@right out pl3Shown: bool = p3shown
@right out pl3MoveTicks: int = p3period
@right out pl3Dead: bool = p3dead

// Sharing this engine with main.ws
//
// Everything above `mark` is identical to main.ws and should not be two copies.
// `var` and array declarations ARE importable in Wirescript and share one
// storage gate, so state and logic can live in a shared file - verified, not
// assumed.
//
// The one blocker is that the engine PAINTS as it mutates, and painting is
// exactly what differs between the two builds. Splitting it needs the engine to
// report WHICH cells changed without knowing HOW to draw them, so each chip can
// drain that into its own renderer. Until then a gameplay fix has to land in
// both files.
