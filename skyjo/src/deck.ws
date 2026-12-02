// The 150-card Skyjo deck: values -2..12, five -2s, fifteen 0s and ten of
// every other value. deckAddCopies uses resize to add `copies` elements at once.
mod deckAddCopies(d: int[], value: int, copies: int) {
  static var pending: int[]
  pending.clear()
  pending.resize(copies, value)
  d.append(pending)
}

mod deckBuild(d: int[]) {
  d.clear()
  for v in -2..13 {
    let copies = if v == -2 then 5 else if v == 0 then 15 else 10
    deckAddCopies(d, v, copies)
  }
  d.shuffle()
}

mod discardPush(discard: int[], value: int) { discard.push(value) }

mod discardTop(discard: int[]) -> int {
  if discard.length() == 0 { return 0 }
  let n = discard.length()
  return discard[n-1]
}

// Move all-but-top of the discard back into the deck and shuffle. Keeps the
// current top face-up on the pile so play continues from it.
mod reshuffleDiscard(d: int[], discard: int[]) {
  if discard.length() <= 1 { return }
  let top = discard.pop()
  d.append(discard)
  discard.clear()
  if !top.IsEmpty { discard.push(top.Value) }
  d.shuffle()
}

// Pop the deck top; refill from the discard first when the deck is empty.
// Returns 0 ("no drawable card") when the deck is empty AND the discard holds at
// most its single visible top (nothing to reshuffle). Unreachable in real play.
mod deckDraw(d: int[], discard: int[]) -> int {
  if d.length() == 0 { reshuffleDiscard(d, discard) }
  let popped = d.pop()
  return if popped.IsEmpty then 0 else popped.Value
}

// Bare pop, no reshuffle — for draws guaranteed non-empty (the initial deal +
// discard seed draw 97 of 150, so the deck can't empty), so the deal carries no
// copy of reshuffleDiscard's append/clear/shuffle block.
mod deckPop(d: int[]) -> int {
  let popped = d.pop()
  return if popped.IsEmpty then 0 else popped.Value
}
