// Self-checking harness for lib.ws. Compile and paste; results land in chat.
import { W, H, CELLS, ROWLEN, STRLEN, BLANK, FLOOR_FIELD, LEVEL_COUNT,
         G_EMPTY, G_HARD, G_SOFT, G_BOMB, G_FLAME,
         G_FIG, G_FIG_BOMB, G_FIG_L, G_FIG_R, G_DEAD,
         G_ITEM_BOMB, G_ITEM_FIRE, G_ITEM_SPEED,
         DIR_UP, DIR_RIGHT, DIR_DOWN, DIR_LEFT,
         T_FLOOR, T_SOFT, T_SOFT_BOMB, T_SOFT_FIRE, T_SOFT_SPEED,
         T_ITEM_BOMB, T_ITEM_FIRE, T_ITEM_SPEED,
         sidx, stepCell, spawnCell, softDrop, isSoft, isItem, levelAt } from "lib"

var pass: int = 0
var total: int = 0
var fails: string = ""

mod check(ok: bool, label: string) {
  total = total + 1
  if ok { pass = pass + 1 } else { fails = fails .. label .. " " }
}

/// Every index in this design assumes one character per cell. A multi-byte
/// glyph the game counted as two would shift every splice after it.
mod checkGlyph(g: string, label: string) {
  check(g.Length() == 1, label)
}

/// The whole outer ring must be hard, or a blast can walk off the board.
mod checkRing(lvl: string, label: string) {
  check(lvl.Substring(sidx(0), 1) == G_HARD, label .. "TL")
  check(lvl.Substring(sidx(W - 1), 1) == G_HARD, label .. "TR")
  check(lvl.Substring(sidx((H - 1) * W), 1) == G_HARD, label .. "BL")
  check(lvl.Substring(sidx(CELLS - 1), 1) == G_HARD, label .. "BR")
  check(lvl.Substring(sidx(W * 5), 1) == G_HARD, label .. "L")
  check(lvl.Substring(sidx(W * 5 + W - 1), 1) == G_HARD, label .. "R")
  check(lvl.Substring(sidx(7), 1) == G_HARD, label .. "T")
  check(lvl.Substring(sidx((H - 1) * W + 7), 1) == G_HARD, label .. "B")
}

/// A spawn pocket walled in strands whoever spawns there.
mod checkSpawns(lvl: string, label: string) {
  check(lvl.Substring(sidx(spawnCell(0)), 1) == G_EMPTY, label .. "s0")
  check(lvl.Substring(sidx(spawnCell(1)), 1) == G_EMPTY, label .. "s1")
  check(lvl.Substring(sidx(spawnCell(2)), 1) == G_EMPTY, label .. "s2")
  check(lvl.Substring(sidx(spawnCell(3)), 1) == G_EMPTY, label .. "s3")
}

mod checkLevel(i: int, label: string) {
  let lvl = levelAt(i)
  check(lvl.Length() == STRLEN, label .. "len")
  checkRing(lvl, label)
  checkSpawns(lvl, label)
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
  check(sidx(W - 1) == W - 1, "sidxTR")
  check(sidx(W) == ROWLEN, "sidxRow1")
  check(sidx(CELLS - 1) == STRLEN - 2, "sidxLast")

  // stepCell does NOT wrap; the ring stops everything before an edge
  check(stepCell(W + 1, DIR_RIGHT) == W + 2, "stepR")
  check(stepCell(W + 1, DIR_LEFT) == W, "stepL")
  check(stepCell(W + 1, DIR_DOWN) == W + W + 1, "stepD")
  check(stepCell(W + 1, DIR_UP) == 1, "stepU")

  // spawn corners
  check(spawnCell(0) == W + 1, "spawn0")
  check(spawnCell(1) == W + W - 2, "spawn1")
  check(spawnCell(2) == (H - 2) * W + 1, "spawn2")
  check(spawnCell(3) == (H - 2) * W + W - 2, "spawn3")

  // every glyph is exactly one character wide
  checkGlyph(G_EMPTY, "gEmpty")
  checkGlyph(G_HARD, "gHard")
  checkGlyph(G_SOFT, "gSoft")
  checkGlyph(G_BOMB, "gBomb")
  checkGlyph(G_FLAME, "gFlame")
  checkGlyph(G_FIG, "gFig")
  checkGlyph(G_FIG_BOMB, "gFigBomb")
  checkGlyph(G_FIG_L, "gFigL")
  checkGlyph(G_FIG_R, "gFigR")
  checkGlyph(G_DEAD, "gDead")
  checkGlyph(G_ITEM_BOMB, "gItemB")
  checkGlyph(G_ITEM_FIRE, "gItemF")
  checkGlyph(G_ITEM_SPEED, "gItemS")

  // folded canvases are exactly the right shape
  check(BLANK.Length() == STRLEN, "blankLen")
  check(FLOOR_FIELD.Length() == STRLEN, "floorLen")
  check(BLANK.Substring(W, 1) == "\n", "blankNL0")
  check(BLANK.Substring(STRLEN - 1, 1) == "\n", "blankNLlast")
  check(FLOOR_FIELD.Substring(0, 1) == G_HARD, "floorFill")

  // soft-to-item remap
  check(softDrop(T_SOFT) == T_FLOOR, "dropPlain")
  check(softDrop(T_SOFT_BOMB) == T_ITEM_BOMB, "dropBomb")
  check(softDrop(T_SOFT_FIRE) == T_ITEM_FIRE, "dropFire")
  check(softDrop(T_SOFT_SPEED) == T_ITEM_SPEED, "dropSpeed")
  check(isSoft(T_SOFT_SPEED), "isSoftHi")
  check(!isSoft(T_ITEM_BOMB), "isSoftNo")
  check(isItem(T_ITEM_SPEED), "isItemHi")
  check(!isItem(T_SOFT), "isItemNo")

  // every level is the right shape, ring-sealed and spawn-safe
  check(LEVEL_COUNT == 4, "lvlCount")
  checkLevel(0, "L0")
  checkLevel(1, "L1")
  checkLevel(2, "L2")
  checkLevel(3, "L3")

  if fails != "" { BroadcastChatMessage("bombcadia_lib FAIL: ${fails}") }
  BroadcastChatMessage("bombcadia_lib: ${pass}/${total}")
}
