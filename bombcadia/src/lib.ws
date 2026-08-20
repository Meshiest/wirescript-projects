// Constants and pure math for the bombcadia circuit.

// Board geometry
// Cell c = y*W + x. Layer strings index the SAME cell at y*ROWLEN + x,
// because every row carries a trailing newline.
let W = 15
let H = 13
let CELLS = 195
let ROWLEN = 16
let STRLEN = 208

// Directions
// Row 0 is the top of the display, so y grows downward and UP is dy = -1.
let DIR_UP = 0
let DIR_RIGHT = 1
let DIR_DOWN = 2
let DIR_LEFT = 3

// Seat states
// WAITING is someone who sat down mid-round: present, not yet on the board.
let SEAT_EMPTY = 0
let SEAT_WAITING = 1
let SEAT_ALIVE = 2
let SEAT_DEAD = 3

// Round states
let R_LOBBY = 0
let R_BUILD = 1
let R_PLAY = 2
let R_WIN = 3

// tile[] encoding. The three soft variants carry the item they hide, decided
// at build time so destruction is a remap with no random roll on the blast path.
let T_FLOOR = 0
let T_HARD = 1
let T_SOFT = 2
let T_SOFT_BOMB = 3
let T_SOFT_FIRE = 4
let T_SOFT_SPEED = 5
let T_ITEM_BOMB = 6
let T_ITEM_FIRE = 7
let T_ITEM_SPEED = 8

// paint() layer ids. The floor is a constant output, never patched, so it has
// no id here. Seat s paints to L_P0 + s.
let L_HARD = 0
let L_SOFT = 1
let L_ITEM = 2
let L_BOMB = 3
let L_FLAME = 4
let L_P0 = 5

// Glyphs. Colour carries the contrast, so this set is deliberately conservative:
// every glyph is one snake already renders or plain ASCII. Floor, hard blocks
// and flame all use the same full block: they are told apart purely by their
// layer's colour.
let G_EMPTY = " "
let G_HARD = "█"
let G_SOFT = "▓"
let G_BOMB = "◆"
let G_FLAME = "█"
// Player figures. Symbols for Legacy Computing line art: one code point each,
// which the game's Length gate counts as one character (measured in game, not
// assumed - UTF-16 would have made them two). Monochrome, so each takes its
// layer's Color port and stays seat-coloured.
let G_FIG = "🯅" // standing, facing up or down
let G_FIG_BOMB = "🯆" // arms raised: standing on your own live bomb
let G_FIG_L = "🯇" // leaning left
let G_FIG_R = "🯈" // leaning right
let G_DEAD = "𜰄" // killed
let G_ITEM_BOMB = "+"
let G_ITEM_FIRE = "*"
let G_ITEM_SPEED = ">"

// Tuning. Most of these are guesses until someone plays it.
let TICK = 0.1
let MOVE_TICKS = 2
let MIN_MOVE_TICKS = 1
let FUSE_TICKS = 25
let FLAME_TICKS = 5
let MAX_RANGE = 5
let SOFT_FILL = 70
let MAX_BOMBS = 4
let BOMB_CAP = 16
// Simultaneous live explosions is bounded by how many can be created before the
// first expires: DETS_PER_TICK per tick, each living FLAME_TICKS ticks, so
// 4 x 5 = 20. Anything less can drop a record. If you retune either constant,
// retune this to match or detonation starts refusing (which is safe, but slow).
let EXP_CAP = 20
let DETS_PER_TICK = 4
// Higher fills the board faster but inlines buildCell (and paint inside it)
// that many more times. 8 gives a 25-tick, 2.5s materialise.
let BUILD_PER_TICK = 8
let SD_ARM_TICKS = 900
let SD_PERIOD = 3
let WIN_TICKS = 30
let START_BOMBS = 1
let START_RANGE = 2
// Move period is in whole ticks, so at MOVE_TICKS = 2 there are exactly two
// speeds available: 2 ticks (0.2s per cell) and the 1-tick floor (0.1s). One
// pickup reaches the floor, so a second would do nothing and read as broken.
// MOVE_TICKS = 3 would give a third speed and allow MAX_SPEED = 2.
let MAX_SPEED = 1
// Seats needed to start a round. 1 makes solo practice possible, which is the
// only way to test bombs and blast propagation without a second person. Set it
// to 2 for real play. The round-end rule adapts on its own: see roundOver.
let MIN_PLAYERS = 1

// What the physical build's grid array publishes, one value per cell. This is a
// DISPLAY encoding, not the engine's tile values: it answers "what should this
// cell look like", so hidden items do not appear (they are invisible) and loose
// items are left to the upgrade array.
//
// Fire wins over terrain. Bombs are NOT here: a bomb sits ON a cell rather than
// being what the cell is made of, so it has its own flag array.
let CELL_FLOOR = 0
let CELL_HARD = 1
let CELL_SOFT = 2
let CELL_FIRE = 3

// The physical build's upgrade array, one value per cell: the LOOSE item lying
// on the floor there, not a player's collected totals.
let UPG_NONE = 0
let UPG_BOMB = 1 // bomb-up: raises your simultaneous bomb budget, capped at MAX_BOMBS
let UPG_FIRE = 2 // fire-up: extends blast range by one cell, capped at MAX_RANGE
let UPG_SPEED = 3 // speed-up: shortens the move cooldown, capped at MAX_SPEED

let COL_FLOOR = ColorSRGB(28, 32, 38, 255)
let COL_HARD = ColorSRGB(120, 124, 132, 255)
let COL_SOFT = ColorSRGB(150, 96, 52, 255)
let COL_ITEM = ColorSRGB(64, 220, 235, 255)
let COL_BOMB = ColorSRGB(240, 240, 240, 255)
let COL_FLAME = ColorSRGB(255, 138, 32, 255)

// Folded canvases
// 208 chars each, built by doubling so nobody types them out. BLANK is the
// starting value of every patched layer; a splice needs the full-size canvas
// to already exist. FLOOR_FIELD is the static floor output.
const SP1 = " "
const SP2 = SP1 .. SP1
const SP4 = SP2 .. SP2
const SP8 = SP4 .. SP4
const SPROW = SP8 .. SP4 .. SP2 .. SP1 .. "\n"
const SR2 = SPROW .. SPROW
const SR4 = SR2 .. SR2
const SR8 = SR4 .. SR4
const BLANK = SR8 .. SR4 .. SPROW

const BG1 = "█"
const BG2 = BG1 .. BG1
const BG4 = BG2 .. BG2
const BG8 = BG4 .. BG4
const BGROW = BG8 .. BG4 .. BG2 .. BG1 .. "\n"
const BR2 = BGROW .. BGROW
const BR4 = BR2 .. BR2
const BR8 = BR4 .. BR4
const FLOOR_FIELD = BR8 .. BR4 .. BGROW

// Pure math

/// Cell index -> index of that cell's character in a layer string.
mod sidx(c: int) -> int {
  return (c / W) * ROWLEN + (c % W)
}

mod dxOf(d: int) -> int {
  return if d == DIR_RIGHT then 1 else if d == DIR_LEFT then -1 else 0
}

mod dyOf(d: int) -> int {
  return if d == DIR_DOWN then 1 else if d == DIR_UP then -1 else 0
}

/// Step one cell in direction d. Unlike snake there is no wrapping: the arena's
/// outer ring is always hard block, so every walker and every blast stops on
/// the ring before it could run off an edge. Stepping FROM a ring cell would
/// compute a bogus index, and nothing ever does, because nothing stands on one.
mod stepCell(c: int, d: int) -> int {
  return (c / W + dyOf(d)) * W + (c % W + dxOf(d))
}

/// Seat s's spawn corner. Templates must keep these and their L arms blank.
mod spawnCell(s: int) -> int {
  if s == 0 { return W + 1 }
  if s == 1 { return W + W - 2 }
  if s == 2 { return (H - 2) * W + 1 }
  return (H - 2) * W + W - 2
}

/// What a freshly seeded soft block hides, from a 0..99 roll.
mod softVariant(roll: int) -> int {
  if roll < 10 { return T_SOFT_BOMB }
  if roll < 20 { return T_SOFT_FIRE }
  if roll < 26 { return T_SOFT_SPEED }
  return T_SOFT
}

/// What a destroyed soft block leaves behind.
mod softDrop(t: int) -> int {
  if t == T_SOFT_BOMB { return T_ITEM_BOMB }
  if t == T_SOFT_FIRE { return T_ITEM_FIRE }
  if t == T_SOFT_SPEED { return T_ITEM_SPEED }
  return T_FLOOR
}

mod isSoft(t: int) -> bool {
  return t >= T_SOFT && t <= T_SOFT_SPEED
}

mod isItem(t: int) -> bool {
  return t >= T_ITEM_BOMB && t <= T_ITEM_SPEED
}

mod itemGlyph(t: int) -> string {
  if t == T_ITEM_BOMB { return G_ITEM_BOMB }
  if t == T_ITEM_FIRE { return G_ITEM_FIRE }
  return G_ITEM_SPEED
}

/// Cell to grid coordinates, measured in CELLS: one cell is 1.0, origin at the
/// grid's own top-left. x runs 0..W-1 and y runs 0..H-1, wall ring included, so
/// the top-left playable cell publishes as (1, 1).
///
/// Same coordinate space the published arrays index by, so a build reads
/// grid[y*W + x] and positions a token at (x, y) with no conversion between
/// them. No world scaling: a build knows its own brick spacing and multiplies.
mod cellX(c: int) -> float {
  return c % W
}

mod cellY(c: int) -> float {
  return c / W
}

/// Facing to yaw degrees, for the token's servo. UP is 0 because row 0 is the
/// top of the board.
mod yawOf(d: int) -> float {
  if d == DIR_UP { return 0.0 }
  if d == DIR_RIGHT { return 90.0 }
  if d == DIR_DOWN { return 180.0 }
  return 270.0
}

// Levels
// One character per cell: █ hard, ▓ soft-block candidate, space always-floor.
// Open floor is blank, so a template is a picture of its own level.
//
// Authoring rules, all checked by scripts/check_levels.mjs:
//   - exactly H rows of exactly W characters plus a newline
//   - the outer ring is entirely █
//   - the four spawn cells and one cell along each arm of their L are blank
//   - every spawn reaches every other spawn through non-hard cells
let LEVEL_COUNT = 8

const LVL_CLASSIC = "███████████████\n"
  .. "█  ▓▓▓▓▓▓▓▓▓  █\n"
  .. "█ █▓█▓█▓█▓█▓█ █\n"
  .. "█▓▓▓▓▓▓▓▓▓▓▓▓▓█\n"
  .. "█▓█▓█▓█▓█▓█▓█▓█\n"
  .. "█▓▓▓▓▓▓▓▓▓▓▓▓▓█\n"
  .. "█▓█▓█▓█▓█▓█▓█▓█\n"
  .. "█▓▓▓▓▓▓▓▓▓▓▓▓▓█\n"
  .. "█▓█▓█▓█▓█▓█▓█▓█\n"
  .. "█▓▓▓▓▓▓▓▓▓▓▓▓▓█\n"
  .. "█ █▓█▓█▓█▓█▓█ █\n"
  .. "█  ▓▓▓▓▓▓▓▓▓  █\n"
  .. "███████████████\n"

const LVL_ARENA = "███████████████\n"
  .. "█  ▓▓▓▓▓▓▓▓▓  █\n"
  .. "█ ▓▓▓▓▓▓▓▓▓▓▓ █\n"
  .. "█▓▓█▓▓▓▓▓▓▓█▓▓█\n"
  .. "█▓▓▓▓▓▓▓▓▓▓▓▓▓█\n"
  .. "█▓▓▓▓▓█▓█▓▓▓▓▓█\n"
  .. "█▓▓▓▓▓▓▓▓▓▓▓▓▓█\n"
  .. "█▓▓▓▓▓█▓█▓▓▓▓▓█\n"
  .. "█▓▓▓▓▓▓▓▓▓▓▓▓▓█\n"
  .. "█▓▓█▓▓▓▓▓▓▓█▓▓█\n"
  .. "█ ▓▓▓▓▓▓▓▓▓▓▓ █\n"
  .. "█  ▓▓▓▓▓▓▓▓▓  █\n"
  .. "███████████████\n"

const LVL_CROSS = "███████████████\n"
  .. "█  ▓▓▓█▓█▓▓▓  █\n"
  .. "█ █▓█▓▓▓▓▓█▓█ █\n"
  .. "█▓▓▓▓▓█▓█▓▓▓▓▓█\n"
  .. "█▓█▓█▓▓▓▓▓█▓█▓█\n"
  .. "█▓▓▓▓▓▓▓▓▓▓▓▓▓█\n"
  .. "█▓█▓▓▓▓ ▓▓▓▓█▓█\n"
  .. "█▓▓▓▓▓▓▓▓▓▓▓▓▓█\n"
  .. "█▓█▓█▓▓▓▓▓█▓█▓█\n"
  .. "█▓▓▓▓▓█▓█▓▓▓▓▓█\n"
  .. "█ █▓█▓▓▓▓▓█▓█ █\n"
  .. "█  ▓▓▓█▓█▓▓▓  █\n"
  .. "███████████████\n"

const LVL_CAGE = "███████████████\n"
  .. "█  ▓▓▓▓▓▓▓▓▓  █\n"
  .. "█ ███▓███▓███ █\n"
  .. "█▓▓▓▓▓▓▓▓▓▓▓▓▓█\n"
  .. "█▓█▓▓▓█▓█▓▓▓█▓█\n"
  .. "█▓█▓█▓▓▓▓▓█▓█▓█\n"
  .. "█▓▓▓▓▓▓▓▓▓▓▓▓▓█\n"
  .. "█▓█▓█▓▓▓▓▓█▓█▓█\n"
  .. "█▓█▓▓▓█▓█▓▓▓█▓█\n"
  .. "█▓▓▓▓▓▓▓▓▓▓▓▓▓█\n"
  .. "█ ███▓███▓███ █\n"
  .. "█  ▓▓▓▓▓▓▓▓▓  █\n"
  .. "███████████████\n"

const LVL_DIAMOND = "███████████████\n"
  .. "█  ▓▓▓▓▓▓▓▓▓  █\n"
  .. "█ ▓▓▓▓▓█▓▓▓▓▓ █\n"
  .. "█▓▓▓▓▓█▓█▓▓▓▓▓█\n"
  .. "█▓▓▓▓█▓▓▓█▓▓▓▓█\n"
  .. "█▓▓▓█▓▓▓▓▓█▓▓▓█\n"
  .. "█▓▓▓▓▓▓▓▓▓▓▓▓▓█\n"
  .. "█▓▓▓█▓▓▓▓▓█▓▓▓█\n"
  .. "█▓▓▓▓█▓▓▓█▓▓▓▓█\n"
  .. "█▓▓▓▓▓█▓█▓▓▓▓▓█\n"
  .. "█ ▓▓▓▓▓█▓▓▓▓▓ █\n"
  .. "█  ▓▓▓▓▓▓▓▓▓  █\n"
  .. "███████████████\n"

const LVL_PILLARS = "███████████████\n"
  .. "█  ▓▓▓▓▓▓▓▓▓  █\n"
  .. "█ ▓▓▓▓▓▓▓▓▓▓▓ █\n"
  .. "█▓▓█▓▓▓█▓▓▓█▓▓█\n"
  .. "█▓▓▓▓▓▓▓▓▓▓▓▓▓█\n"
  .. "█▓▓▓▓▓▓▓▓▓▓▓▓▓█\n"
  .. "█▓▓█▓▓▓█▓▓▓█▓▓█\n"
  .. "█▓▓▓▓▓▓▓▓▓▓▓▓▓█\n"
  .. "█▓▓▓▓▓▓▓▓▓▓▓▓▓█\n"
  .. "█▓▓█▓▓▓█▓▓▓█▓▓█\n"
  .. "█ ▓▓▓▓▓▓▓▓▓▓▓ █\n"
  .. "█  ▓▓▓▓▓▓▓▓▓  █\n"
  .. "███████████████\n"

const LVL_CORRIDORS = "███████████████\n"
  .. "█  ▓▓▓▓▓▓▓▓▓  █\n"
  .. "█ █▓█▓█ █▓█▓█ █\n"
  .. "█▓█▓█▓█ █▓█▓█▓█\n"
  .. "█▓▓▓▓▓▓▓▓▓▓▓▓▓█\n"
  .. "█▓█▓█▓█ █▓█▓█▓█\n"
  .. "█▓█▓█▓█ █▓█▓█▓█\n"
  .. "█▓█▓█▓█ █▓█▓█▓█\n"
  .. "█▓▓▓▓▓▓▓▓▓▓▓▓▓█\n"
  .. "█▓█▓█▓█ █▓█▓█▓█\n"
  .. "█ █▓█▓█ █▓█▓█ █\n"
  .. "█  ▓▓▓▓▓▓▓▓▓  █\n"
  .. "███████████████\n"

const LVL_FORTRESS = "███████████████\n"
  .. "█  ▓▓▓▓▓▓▓▓▓  █\n"
  .. "█ ▓▓▓▓▓▓▓▓▓▓▓ █\n"
  .. "█▓▓███▓▓▓███▓▓█\n"
  .. "█▓▓█▓▓▓▓▓▓▓█▓▓█\n"
  .. "█▓▓█▓▓█▓█▓▓█▓▓█\n"
  .. "█▓▓▓▓▓█▓█▓▓▓▓▓█\n"
  .. "█▓▓█▓▓█▓█▓▓█▓▓█\n"
  .. "█▓▓█▓▓▓▓▓▓▓█▓▓█\n"
  .. "█▓▓███▓▓▓███▓▓█\n"
  .. "█ ▓▓▓▓▓▓▓▓▓▓▓ █\n"
  .. "█  ▓▓▓▓▓▓▓▓▓  █\n"
  .. "███████████████\n"

/// Levels rotate one per round, so a session sees all of them.
mod levelAt(i: int) -> string {
  if i == 0 { return LVL_CLASSIC }
  if i == 1 { return LVL_ARENA }
  if i == 2 { return LVL_CROSS }
  if i == 3 { return LVL_CAGE }
  if i == 4 { return LVL_DIAMOND }
  if i == 5 { return LVL_PILLARS }
  if i == 6 { return LVL_CORRIDORS }
  return LVL_FORTRESS
}
