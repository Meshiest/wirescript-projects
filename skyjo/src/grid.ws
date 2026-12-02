import { ST_EMPTY, ST_UP, ST_DOWN, packCell, cellState, cellValue } from "cards"

// A column of three same-value face-up cells is discarded, its cells set EMPTY.
// Cleared cells count as resolved (not DOWN) for handAllUp.
mod clearColIfEqual(g: int[], cv: int[], base: int, c: int, discard: int[]) {
  let a = g[base + c]
  let b = g[base + c + 4]
  let d = g[base + c + 8]
  if cellState(a) == ST_UP && cellState(b) == ST_UP && cellState(d) == ST_UP {
    let va = cellValue(a)
    if cellValue(b) == va && cellValue(d) == va {
      let emptyCell = packCell(ST_EMPTY, 0)
      g[base + c] = emptyCell
      g[base + c + 4] = emptyCell
      g[base + c + 8] = emptyCell
      cv[base + c] = 0          // keep the value mirror in sync: cleared -> 0
      cv[base + c + 4] = 0
      cv[base + c + 8] = 0
      discard.push(va)
      discard.push(va)
      discard.push(va)
    }
  }
}

mod columnClear(g: int[], cv: int[], base: int, discard: int[]) {
  for c in 0..4 { clearColIfEqual(g, cv, base, c, discard) }
}

// Sum a seat's 12-cell hand from the value mirror `vals` (each cell = its face-up
// score: value if UP, 0 if down/empty/cleared -- see main's cellVal). `scratch`
// is a caller-owned throwaway that receives the 12 sliced cells. slice + sum is
// 2 gates, versus ~80 to decode-and-add the packed grid at every call site.
mod handSum(vals: int[], scratch: int[], base: int) -> int {
  scratch.slice(vals, base, 12)
  return scratch.sum()
}

mod handAllUp(g: int[], base: int) -> bool {
  var allUp = true
  for k in 0..12 {
    if cellState(g[base + k]) == ST_DOWN { allUp = false break }
  }
  return allUp
}
