// Self-checking harness for lib.ws. Compile and paste; results land in chat.
import { W, H, CELLS, ROWLEN, STRLEN, BLANK, BG_GRID, G_BODY,
         DIR_UP, DIR_RIGHT, DIR_DOWN, DIR_LEFT,
         sidx, stepCell, isReverse, dxOf, dyOf, fadeGlyph } from "lib"

var pass: int = 0
var total: int = 0
var fails: string = ""

mod check(ok: bool, label: string) {
  total = total + 1
  if ok { pass = pass + 1 } else { fails = fails .. label .. " " }
}

let start = ReadBrickGrid()

on start {
  pass = 0
  total = 0
  fails = ""

  // geometry constants agree with each other
  check(CELLS == W * H, "CELLS")
  check(ROWLEN == W + 1, "ROWLEN")
  check(STRLEN == H * ROWLEN, "STRLEN")

  // sidx: cell index -> string index
  check(sidx(0) == 0, "sidx0")
  check(sidx(31) == 31, "sidx31")
  check(sidx(32) == 33, "sidx32")
  check(sidx(1023) == 1054, "sidx1023")

  // direction deltas
  check(dxOf(DIR_RIGHT) == 1, "dxR")
  check(dxOf(DIR_LEFT) == -1, "dxL")
  check(dxOf(DIR_UP) == 0, "dxU")
  check(dyOf(DIR_DOWN) == 1, "dyD")
  check(dyOf(DIR_UP) == -1, "dyU")
  check(dyOf(DIR_RIGHT) == 0, "dyR")

  // stepCell in open space
  check(stepCell(33, DIR_RIGHT) == 34, "stepR")
  check(stepCell(33, DIR_LEFT) == 32, "stepL")
  check(stepCell(33, DIR_DOWN) == 65, "stepD")
  check(stepCell(33, DIR_UP) == 1, "stepU")

  // stepCell wrapping at all four edges
  check(stepCell(0, DIR_LEFT) == 31, "wrapL")
  check(stepCell(31, DIR_RIGHT) == 0, "wrapR")
  check(stepCell(0, DIR_UP) == 992, "wrapU")
  check(stepCell(992, DIR_DOWN) == 0, "wrapD")

  // reverse detection
  check(isReverse(DIR_UP, DIR_DOWN), "revUD")
  check(isReverse(DIR_LEFT, DIR_RIGHT), "revLR")
  check(!isReverse(DIR_UP, DIR_LEFT), "revUL")
  check(!isReverse(DIR_UP, DIR_UP), "revUU")

  // the folded canvases are exactly the right shape
  check(BLANK.Length() == STRLEN, "blankLen")
  check(BG_GRID.Length() == STRLEN, "bgLen")
  check(BLANK.Substring(32, 1) == "\n", "blankNL0")
  check(BLANK.Substring(65, 1) == "\n", "blankNL1")
  check(BLANK.Substring(1055, 1) == "\n", "blankNLlast")
  check(G_BODY.Length() == 1, "glyphWidth")
  check(BG_GRID.Substring(32, 1) == "\n", "bgNL0")
  check(BG_GRID.Substring(0, 1) == "█", "bgFill")

  // fade ramp
  check(fadeGlyph(0) == "·", "fade0")
  check(fadeGlyph(3) == "▓", "fade3")

  if fails != "" { BroadcastChatMessage("snake_lib FAIL: ${fails}") }
  BroadcastChatMessage("snake_lib: ${pass}/${total}")
}
