import { CARD_DUKE, ROLE_COUNT } from "cards"

// Copies of each role, scaled to the table so a three-player game is not
// drawing from a diluted deck. 3/4/5 copies gives a 15/20/25 card deck.
mod deckCopies(playerCount: int) -> int {
  return 3 + (playerCount > 6) + (playerCount > 8)
}

// Appends `copies` cards of one role.
mod deckAddRole(d: int[], role: int, copies: int) {
  static var pending: int[]
  pending.clear()
  pending.resize(copies, role)
  d.append(pending)
}

mod deckBuild(d: int[], copies: int) {
  // Role ids run Duke (1) through Contessa (5), in that order.
  for role in count(ROLE_COUNT, from = CARD_DUKE) {
    deckAddRole(d, role, copies)
  }
  d.shuffle()
}

// Returns 0 on an empty deck; callers treat 0 as "no card".
mod deckDraw(d: int[]) -> int {
  let popped = d.pop()
  return if popped.IsEmpty then 0 else popped.Value
}

mod deckReturn(d: int[], card: int) {
  d.push(card)
  d.shuffle()
}
