// Simulator tests for the card, deck, grid and scoring libraries.
// Run with `wirescript test projects/skyjo/src`.
import {
  ST_EMPTY, ST_DOWN, ST_UP, packCell, cellState, cellValue, cellColor, cellText,
} from "cards"
import {
  deckBuild, deckDraw, deckPop, discardPush, discardTop, reshuffleDiscard,
} from "deck"
import { columnClear, handAllUp, handSum } from "grid"
import { enderScore, maxTotal, lowestSeat } from "scoring"

var d: int[]
var disc: int[]
var g: int[]
var gv: int[]
var scr: int[]
var rs: int[]
var tot: int[]
var counts: int[]
var tally: int = 0

// --- cards ---

@test mod packs_every_state_and_value() {
  for st in 0..3 {
    for v in -2..13 {
      let p = packCell(st, v)
      testing.assertEq(cellState(p), st, "state of", st, v)
      testing.assertEq(cellValue(p), v, "value of", st, v)
      testing.assertEq(p, st * 16 + v + 2, "packed", st, v)
    }
  }
}

@test mod renders_cell_text() {
  testing.assertEq(cellText(packCell(ST_EMPTY, 7)), "")
  testing.assertEq(cellText(packCell(ST_DOWN, 7)), "?")
  testing.assertEq(cellText(packCell(ST_UP, 0)), "O")
  testing.assertEq(cellText(packCell(ST_UP, -2)), "-2")
  testing.assertEq(cellText(packCell(ST_UP, -1)), "-1")
  testing.assertEq(cellText(packCell(ST_UP, 1)), "1")
  testing.assertEq(cellText(packCell(ST_UP, 12)), "12")
}

@test mod renders_cell_color_bands() {
  // Band boundaries, compared on the red and blue components.
  testing.expect(cellColor(packCell(ST_EMPTY, 5)).r).toBeCloseTo(0.133, digits = 3)
  testing.expect(cellColor(packCell(ST_DOWN, 5)).r).toBeCloseTo(0.333, digits = 3)
  testing.expect(cellColor(packCell(ST_UP, -2)).b).toBeCloseTo(0.467, digits = 3)
  testing.expect(cellColor(packCell(ST_UP, -1)).b).toBeCloseTo(0.467, digits = 3)
  testing.expect(cellColor(packCell(ST_UP, 1)).g).toBeCloseTo(0.513, digits = 3)
  testing.expect(cellColor(packCell(ST_UP, 4)).g).toBeCloseTo(0.513, digits = 3)
  testing.expect(cellColor(packCell(ST_UP, 5)).r).toBeCloseTo(0.607, digits = 3)
  testing.expect(cellColor(packCell(ST_UP, 8)).r).toBeCloseTo(0.607, digits = 3)
  testing.expect(cellColor(packCell(ST_UP, 9)).r).toBeCloseTo(0.560, digits = 3)
  testing.expect(cellColor(packCell(ST_UP, 12)).g).toBeCloseTo(0.093, digits = 3)
}

// --- deck ---

@test mod builds_the_150_card_deck() {
  deckBuild(d)
  testing.assertEq(d.length(), 150)
  testing.assertEq(d.sum(), 760)
  testing.assertEq(d.min().Value, -2)
  testing.assertEq(d.max().Value, 12)
  counts.clear()
  counts.resize(15, 0)
  for c in d {
    counts[c + 2] = counts[c + 2] + 1
  }
  testing.assertEq(counts[0], 5, "copies of -2")
  testing.assertEq(counts[1], 10, "copies of -1")
  testing.assertEq(counts[2], 15, "copies of 0")
  for i in 3..15 {
    testing.assertEq(counts[i], 10, "copies of", i - 2)
  }
}

@test mod rebuild_replaces_the_deck() {
  deckBuild(d)
  d.pop()
  deckBuild(d)
  testing.assertEq(d.length(), 150)
}

@test mod draws_from_the_top() {
  d.clear()
  d.push(3) d.push(9)
  disc.clear()
  testing.assertEq(deckDraw(d, disc), 9)
  testing.assertEq(deckPop(d), 3)
  testing.assertEq(d.length(), 0)
  testing.assertEq(deckPop(d), 0, "pop of an empty deck")
}

@test mod reshuffles_all_but_the_discard_top() {
  d.clear()
  disc.clear()
  discardPush(disc, 4)
  discardPush(disc, 5)
  discardPush(disc, 6)
  let drawn = deckDraw(d, disc)
  testing.assertEq(disc.length(), 1)
  testing.assertEq(discardTop(disc), 6)
  testing.assertEq(d.length(), 1)
  testing.assertEq(drawn + d[0], 9, "the two moved cards")
}

@test mod reshuffle_keeps_a_lone_top() {
  d.clear()
  disc.clear()
  discardPush(disc, 7)
  reshuffleDiscard(d, disc)
  testing.assertEq(d.length(), 0)
  testing.assertEq(discardTop(disc), 7)
  testing.assertEq(deckDraw(d, disc), 0, "nothing drawable")
  disc.clear()
  testing.assertEq(discardTop(disc), 0, "empty discard top")
  testing.assertEq(deckDraw(d, disc), 0, "both empty")
}

// --- grid ---

// Seat `base` hand: all DOWN with value 0, mirror all 0, other cells EMPTY.
mod freshHands() {
  g.clear()
  g.resize(96, packCell(ST_EMPTY, 0))
  gv.clear()
  gv.resize(96, 0)
  disc.clear()
}
mod setUp(k: int, v: int) {
  g[k] = packCell(ST_UP, v)
  gv[k] = v
}

@test mod clears_each_matching_column() {
  for c in 0..4 {
    freshHands()
    let base = 36
    for k in 0..12 { g[base + k] = packCell(ST_DOWN, 1) }
    setUp(base + c, c + 3)
    setUp(base + c + 4, c + 3)
    setUp(base + c + 8, c + 3)
    columnClear(g, gv, base, disc)
    testing.assertEq(cellState(g[base + c]), ST_EMPTY, "top of column", c)
    testing.assertEq(cellState(g[base + c + 4]), ST_EMPTY, "middle of column", c)
    testing.assertEq(cellState(g[base + c + 8]), ST_EMPTY, "bottom of column", c)
    testing.assertEq(gv[base + c + 4], 0, "mirror cleared", c)
    testing.assertEq(disc.length(), 3, "discarded", c)
    testing.assertEq(disc.sum(), 3 * (c + 3), "discarded values", c)
  }
}

@test mod keeps_unmatched_columns() {
  freshHands()
  for k in 0..12 { g[k] = packCell(ST_DOWN, 1) }
  // Column 0: UP but unequal. Column 1: two UP + one DOWN of the same value.
  // Column 2: two UP + one EMPTY. Column 3: three UP, equal, at -2.
  setUp(0, 3) setUp(4, 4) setUp(8, 3)
  setUp(1, 5) setUp(5, 5) g[9] = packCell(ST_DOWN, 5)
  setUp(2, 6) setUp(6, 6) g[10] = packCell(ST_EMPTY, 6)
  setUp(3, -2) setUp(7, -2) setUp(11, -2)
  columnClear(g, gv, 0, disc)
  testing.assertEq(cellState(g[0]), ST_UP)
  testing.assertEq(cellState(g[1]), ST_UP)
  testing.assertEq(cellState(g[2]), ST_UP)
  testing.assertEq(cellState(g[3]), ST_EMPTY)
  testing.assertEq(disc.length(), 3)
  testing.assertEq(disc.sum(), -6)
}

@test mod clears_two_columns_at_once() {
  freshHands()
  setUp(12 + 0, 0) setUp(12 + 4, 0) setUp(12 + 8, 0)
  setUp(12 + 2, 12) setUp(12 + 6, 12) setUp(12 + 10, 12)
  columnClear(g, gv, 12, disc)
  testing.assertEq(disc.length(), 6)
  testing.assertEq(cellState(g[12]), ST_EMPTY)
  testing.assertEq(cellState(g[14]), ST_EMPTY)
}

@test mod sums_a_hand_from_the_mirror() {
  freshHands()
  setUp(24, 5) setUp(30, -2) setUp(35, 12)
  setUp(23, 100) // seat 1's last cell is not part of seat 2's hand
  setUp(36, 100) // seat 3's first cell is not part of it either
  testing.assertEq(handSum(gv, scr, 24), 15)
  testing.assertEq(handSum(gv, scr, 0), 0)
}

@test mod detects_an_all_up_hand() {
  freshHands()
  testing.assert(handAllUp(g, 0), "EMPTY cells count as resolved")
  for k in 0..12 { setUp(48 + k, 1) }
  testing.assert(handAllUp(g, 48), "all UP")
  for k in 0..12 {
    g[48 + k] = packCell(ST_DOWN, 1)
    testing.assert(!handAllUp(g, 48), "one DOWN at", k)
    setUp(48 + k, 1)
  }
  g[60] = packCell(ST_DOWN, 1)
  testing.assert(handAllUp(g, 48), "the next seat's DOWN cell is outside")
}

// --- scoring ---

mod scoresOf(a: int, b: int, c: int, e: int) {
  rs.clear()
  rs.resize(8, 0)
  rs[0] = a rs[1] = b rs[2] = c rs[5] = e
}

@test mod doubles_an_ender_who_is_not_strictly_lowest() {
  // mask 0b100111: seats 0, 1, 2, 5
  scoresOf(5, 9, 12, 20)
  testing.assertEq(enderScore(rs, 0, 39), 5, "strictly lowest")
  rs[5] = 5
  testing.assertEq(enderScore(rs, 0, 39), 10, "tied with seat 5")
  testing.assertEq(enderScore(rs, 5, 39), 10, "seat 5 tied with seat 0")
  rs[5] = 4
  testing.assertEq(enderScore(rs, 5, 39), 4, "seat 5 strictly lowest")
  testing.assertEq(enderScore(rs, 0, 7), 5, "seat 5 outside the mask")
  scoresOf(-3, -1, 0, 0)
  testing.assertEq(enderScore(rs, 1, 7), -2, "a negative score doubles")
  testing.assertEq(enderScore(rs, 0, 7), -3, "a negative lowest stays")
  rs[7] = -50
  testing.assertEq(enderScore(rs, 0, 7), -3, "seat 7 outside the mask")
  testing.assertEq(enderScore(rs, 0, 135), -6, "seat 7 inside the mask")
}

@test mod finds_the_max_total() {
  tot.clear()
  tot.resize(8, 0)
  tot[0] = 40 tot[1] = 105 tot[2] = 30 tot[6] = 200
  testing.assertEq(maxTotal(tot, 7), 105)
  testing.assertEq(maxTotal(tot, 71), 200)
  tot[1] = -5 tot[0] = -9 tot[2] = -7
  testing.assertEq(maxTotal(tot, 7), -5)
  testing.assertEq(maxTotal(tot, 0), -2147483648, "no seat playing")
}

@test mod finds_the_lowest_seat() {
  tot.clear()
  tot.resize(8, 0)
  tot[0] = 40 tot[1] = 105 tot[2] = 30 tot[7] = 10
  testing.assertEq(lowestSeat(tot, 7), 2)
  testing.assertEq(lowestSeat(tot, 135), 7)
  tot[0] = 30
  testing.assertEq(lowestSeat(tot, 7), 0, "tie goes to the lower seat")
  testing.assertEq(lowestSeat(tot, 6), 2, "seat 0 outside the mask")
  testing.assertEq(lowestSeat(tot, 0), -1, "no seat playing")
  tot[4] = -20
  testing.assertEq(lowestSeat(tot, 255), 4)
}
