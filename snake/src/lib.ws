// Constants and pure math for the snake circuit.

// Board geometry
// Cells are indexed c = y*W + x. Layer strings index the SAME cell at
// y*ROWLEN + x, because every row carries a trailing newline.
let W = 32
let H = 32
let CELLS = 1024
let ROWLEN = 33
let STRLEN = 1056

// Directions
// Row 0 is the top of the display, so y grows downward and UP is dy = -1.
let DIR_UP = 0
let DIR_RIGHT = 1
let DIR_DOWN = 2
let DIR_LEFT = 3

// Seat states
let EMPTY = 0
let FADING = 1
let ALIVE = 2
let DISSOLVING = 3

// Cell ownership encoding
// 0 empty | 1..4 snake body of seat 0..3 (SOLID) | 5 fruit |
// 6..9 spawn reservation for seat 0..3 (NOT solid - a marker is a
// warning, not an obstacle)
let CELL_FRUIT = 5
let CELL_SPAWN0 = 6

// paint() layer ids: 0..3 are the seat colours, 4 is the fruit layer
let LAYER_FRUIT = 4

// Tuning
let TICK = 0.15
let FADE_SUBTICKS = 3
let FADE_PHASES = 4

// Glyphs
let G_EMPTY = " "
let G_BODY = "▓"
let G_HEAD = "█"
let G_FRUIT = "◆"

// Folded canvases
// 1056 chars each, built by doubling so nobody types them out. BLANK is
// the starting value of every wired layer string - a splice needs the
// full-size canvas to already exist.
const SP1  = " "
const SP2  = SP1 .. SP1
const SP4  = SP2 .. SP2
const SP8  = SP4 .. SP4
const SP16 = SP8 .. SP8
const SP32 = SP16 .. SP16
const SPROW = SP32 .. "\n"
const SR2  = SPROW .. SPROW
const SR4  = SR2 .. SR2
const SR8  = SR4 .. SR4
const SR16 = SR8 .. SR8
const BLANK = SR16 .. SR16

// A solid field, so every row renders the same width - that keeps the play
// area's bounds readable on a board whose edges wrap, and gives the decals a
// uniform field to align against. Sits on GraffitiLayer 0, under everything.
const BGC1  = "█"
const BGC2  = BGC1 .. BGC1
const BGC4  = BGC2 .. BGC2
const BGC8  = BGC4 .. BGC4
const BGC16 = BGC8 .. BGC8
const BGC32 = BGC16 .. BGC16
const BGROW = BGC32 .. "\n"
const BR2  = BGROW .. BGROW
const BR4  = BR2 .. BR2
const BR8  = BR4 .. BR4
const BR16 = BR8 .. BR8
const BG_GRID = BR16 .. BR16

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

/// Step one cell in direction d, wrapping at every edge. There are no
/// walls, so this never fails.
mod stepCell(c: int, d: int) -> int {
  let x = (c % W + dxOf(d) + W) % W
  let y = (c / W + dyOf(d) + H) % H
  return y * W + x
}

/// True when b points straight back down a's heading.
mod isReverse(a: int, b: int) -> bool {
  return b == (a + 2) % 4
}

/// Spawn-marker density ramp. The final shade IS the body glyph on
/// purpose, so materialising only brightens the head to the head glyph
/// instead of popping a whole snake into existence.
mod fadeGlyph(phase: int) -> string {
  return if phase <= 0 then "·"
         else if phase == 1 then "░"
         else if phase == 2 then "▒"
         else "▓"
}
