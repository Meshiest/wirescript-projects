// Whether ender stays strictly lowest against seat i: true unless i is a
// different participating seat whose score is <= the ender's.
mod keepsLowest(rs: int[], ender: int, i: int, base: int, mask: int) -> bool {
  if i == ender { return true }
  if ((mask >> i) & 1) == 0 { return true }
  return rs[i] > base
}

mod enderScore(roundScore: int[], enderSeat: int, playingMask: int) -> int {
  let base = roundScore[enderSeat]
  var strictlyLowest = true
  for i in 0..8 {
    if !keepsLowest(roundScore, enderSeat, i, base, playingMask) { strictlyLowest = false }
  }
  return if strictlyLowest then base else base * 2
}

mod maxOne(t: int[], i: int, mask: int, acc: int) -> int {
  if ((mask >> i) & 1) == 0 { return acc }
  return if t[i] > acc then t[i] else acc
}

mod maxTotal(scoreTotal: int[], playingMask: int) -> int {
  var m: int = -2147483648
  for i in 0..8 { m = maxOne(scoreTotal, i, playingMask, m) }
  return m
}

// statement-if (NOT expression-if): an expression-if Select would evaluate the
// t[seat] arm even when seat<0, an out-of-bounds read.
mod valOr(t: int[], seat: int, fallback: int) -> int {
  if seat < 0 { return fallback }
  return t[seat]
}
mod lowStep(t: int[], i: int, mask: int, bestSeat: int, bestVal: int) -> int {
  if ((mask >> i) & 1) == 0 { return bestSeat }
  if bestSeat < 0 { return i }
  if t[i] < bestVal { return i }
  return bestSeat
}

// Best (lowest total) participating seat; ties resolve to the lowest index
// because a strictly-less test only replaces on a smaller value. bv trails bs:
// after each step it re-reads the current best seat's value (or stays at the
// sentinel while no seat has been seen).
mod lowestSeat(scoreTotal: int[], playingMask: int) -> int {
  var bs: int = -1
  var bv: int = 2147483647
  for i in 0..8 {
    bs = lowStep(scoreTotal, i, playingMask, bs, bv)
    bv = valOr(scoreTotal, bs, bv)
  }
  return bs
}
