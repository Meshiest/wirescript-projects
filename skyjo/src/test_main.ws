// Simulator tests for main.ws's game logic. `import "main"` brings in the whole
// program; each test drives its mods directly. The seat ports stay unwired
// here, so hereMask is 0: every seat reads as absent.
// Run with `wirescript test projects/skyjo/src`.
import "main"

// Every seat's 12 cells EMPTY, mirror 0, fresh deck/discard/scores.
mod freshTable() {
  grid.clear()
  grid.resize(96, packCell(ST_EMPTY, 0))
  cellVal.clear()
  cellVal.resize(96, 0)
  deck.clear()
  discard.clear()
  scoreTotal.clear() scoreTotal.resize(8, 0)
  roundScore.clear() roundScore.resize(8, 0)
  setupFlips.clear() setupFlips.resize(8, 0)
  dirtyQ.clear()
  inputQueue.clear()
  heldCard = NO_CARD
  heldSource = HELD_NONE
  mustFlip = false
  enderSeat = -1
  finalMask = 0
  readyMask = 0
  turnPending = false
}
mod down(s: int, k: int, v: int) { grid[s*12 + k] = packCell(ST_DOWN, v) }
mod up(s: int, k: int, v: int) {
  grid[s*12 + k] = packCell(ST_UP, v)
  cellVal[s*12 + k] = v
}
// Seat s: all 12 DOWN with value v.
mod downHand(s: int, v: int) {
  for k in 0..12 { down(s, k, v) }
}

@test mod reveals_only_playing_seats() {
  freshTable()
  for s in 0..8 {
    for k in 0..12 { down(s, k, (s + k) % 15 - 2) }
  }
  grid[2*12 + 5] = packCell(ST_EMPTY, 0)
  up(2, 6, 9)
  playingMask = 0b10000101 // seats 0, 2, 7
  revealPlaying()
  for s in 0..8 {
    let playing = s == 0 || s == 2 || s == 7
    for k in 0..12 {
      let p = grid[s*12 + k]
      if s == 2 && k == 5 {
        testing.assertEq(p, packCell(ST_EMPTY, 0), "empty cell kept")
      } else if s == 2 && k == 6 {
        testing.assertEq(p, packCell(ST_UP, 9), "up cell kept")
      } else if playing {
        testing.assertEq(p, packCell(ST_UP, (s + k) % 15 - 2), "revealed", s, k)
        testing.assertEq(cellVal[s*12 + k], (s + k) % 15 - 2, "mirror", s, k)
      } else {
        testing.assertEq(p, packCell(ST_DOWN, (s + k) % 15 - 2), "hidden", s, k)
        testing.assertEq(cellVal[s*12 + k], 0, "mirror hidden", s, k)
      }
    }
  }
}

@test mod flips_a_cell_only_when_face_down() {
  freshTable()
  down(3, 4, 7)
  up(3, 5, 2)
  flipCell(3, 4)
  flipCell(3, 5)
  flipCell(3, 6) // EMPTY
  testing.assertEq(grid[40], packCell(ST_UP, 7))
  testing.assertEq(cellVal[40], 7)
  testing.assertEq(grid[41], packCell(ST_UP, 2))
  testing.assertEq(grid[42], packCell(ST_EMPTY, 0))
}

@test mod auto_flips_the_first_face_down_cell() {
  freshTable()
  downHand(4, 6)
  up(4, 0, 1)
  grid[4*12 + 1] = packCell(ST_EMPTY, 0)
  flipFirstDown(4)
  testing.assertEq(grid[48 + 2], packCell(ST_UP, 6), "first DOWN is cell 2")
  testing.assertEq(cellVal[48 + 2], 6)
  testing.assertEq(grid[48 + 3], packCell(ST_DOWN, 6), "only one flips")
  // Only cell 11 left down.
  for k in 2..11 { up(4, k, 1) }
  flipFirstDown(4)
  testing.assertEq(grid[48 + 11], packCell(ST_UP, 6))
  // Nothing left down: no change anywhere.
  flipFirstDown(4)
  testing.assertEq(grid[48 + 1], packCell(ST_EMPTY, 0))
  testing.assertEq(cellVal.sum(), 1 + 9 + 6)
}

@test mod deals_twelve_hidden_cards_to_each_playing_seat() {
  freshTable()
  deckBuild(deck)
  playingMask = 0b00100101 // seats 0, 2, 5
  dealPlayingSeats()
  testing.assertEq(deck.length(), 150 - 36)
  var dealt: int = 0
  for s in 0..8 {
    let playing = s == 0 || s == 2 || s == 5
    for k in 0..12 {
      let p = grid[s*12 + k]
      if playing {
        testing.assertEq(cellState(p), ST_DOWN, "dealt down", s, k)
        dealt += cellValue(p)
      } else {
        testing.assertEq(p, packCell(ST_EMPTY, 0), "not dealt", s, k)
      }
    }
  }
  testing.assertEq(dealt + deck.sum(), 760, "no card lost")
  testing.assertEq(cellVal.sum(), 0, "hidden cards score nothing yet")
}

@test mod deal_round_with_nobody_seated() {
  freshTable()
  phase = PH_LOBBY
  dealRound()
  testing.assertEq(phase, PH_SETUP)
  testing.assertEq(playingMask, 0)
  testing.assertEq(deck.length(), 149, "one card seeds the discard")
  testing.assertEq(discard.length(), 1)
  testing.assertEq(grid.length(), 96)
  testing.assertEq(heldCard, NO_CARD)
  testing.assertEq(dirtyQ.length(), 8, "every seat marked")
}

@test mod deal_round_resets_totals_after_game_over() {
  freshTable()
  scoreTotal[3] = 120
  phase = PH_LOBBY
  dealRound()
  testing.assertEq(scoreTotal[3], 120, "totals carry between rounds")
  phase = PH_GAMEOVER
  dealRound()
  testing.assertEq(scoreTotal[3], 0, "a new game starts from 0")
}

@test mod counts_setup_flips() {
  freshTable()
  phase = PH_SETUP
  downHand(1, 4)
  setupFlipPress(1, 12) // not a grid cell
  setupFlipPress(1, 3)
  setupFlipPress(1, 3)  // already up
  testing.assertEq(setupFlips[1], 1)
  setupFlipPress(1, 7)
  setupFlipPress(1, 8)  // a third flip is refused
  testing.assertEq(setupFlips[1], 2)
  testing.assertEq(grid[12 + 8], packCell(ST_DOWN, 4))
  testing.assertEq(cellVal.sum(), 8)
}

@test mod setup_finishes_when_seats_are_absent() {
  freshTable()
  phase = PH_SETUP
  playingMask = 3
  // Both playing seats are absent (hereMask 0), so setup counts as done and
  // every starter bid is the sentinel: seat 0 starts.
  testing.assert(setupDone())
  turnSeat = 5
  pickStarter()
  testing.assertEq(turnSeat, 0)
  testing.assertEq(phase, PH_TURN)
}

@test mod draws_and_swaps() {
  freshTable()
  phase = PH_TURN
  turnSeat = 2
  downHand(2, 9)
  deck.push(4)
  discard.push(11)
  turnPress(2, 5)            // nothing held: a cell press is ignored
  testing.assertEq(heldCard, NO_CARD)
  turnPress(2, SLOT_DRAW)
  testing.assertEq(heldCard, 4)
  testing.assertEq(heldSource, SRC_DECK)
  turnPress(2, 5)            // swap with the face-down 9
  testing.assertEq(grid[24 + 5], packCell(ST_UP, 4))
  testing.assertEq(cellVal[24 + 5], 4)
  testing.assertEq(discardTop(discard), 9)
  testing.assertEq(heldCard, NO_CARD)
  testing.assert(turnPending, "a swap ends the turn")
}

@test mod takes_the_discard() {
  freshTable()
  phase = PH_TURN
  downHand(0, 9)
  discard.push(3)
  discard.push(-1)
  turnPress(0, SLOT_TAKE)
  testing.assertEq(heldCard, -1)
  testing.assertEq(heldSource, SRC_DISCARD)
  testing.assertEq(discard.length(), 1)
  turnPress(0, 12)           // cannot re-discard a discard-sourced card
  turnPress(0, SLOT_TAKE)
  testing.assertEq(heldCard, -1)
  grid[0] = packCell(ST_EMPTY, 0)
  turnPress(0, 0)            // a cleared slot takes no card
  testing.assertEq(heldCard, -1)
  testing.assert(!turnPending)
  turnPress(0, 1)
  testing.assertEq(grid[1], packCell(ST_UP, -1))
  testing.assertEq(discardTop(discard), 9)
  testing.assert(turnPending)
}

@test mod declines_undoes_and_flips() {
  freshTable()
  phase = PH_TURN
  downHand(0, 2)
  deck.push(10)
  deck.push(12)
  turnPress(0, SLOT_DRAW)
  turnPress(0, 12)           // decline the drawn 12
  testing.assert(mustFlip)
  testing.assertEq(discardTop(discard), 12)
  testing.assertEq(heldCard, NO_CARD)
  turnPress(0, SLOT_TAKE)    // undo the decline
  testing.assert(!mustFlip)
  testing.assertEq(heldCard, 12)
  testing.assertEq(heldSource, SRC_DECK)
  testing.assertEq(discard.length(), 0)
  turnPress(0, SLOT_TAKE)    // decline through the discard pile
  testing.assert(mustFlip)
  turnPress(0, 12)           // not a grid cell
  testing.assert(mustFlip)
  turnPress(0, 7)
  testing.assert(!mustFlip)
  testing.assertEq(grid[7], packCell(ST_UP, 2))
  testing.assert(turnPending)
  testing.assertEq(deck.length(), 1)
}

@test mod dispatch_only_lets_the_turn_holder_act() {
  freshTable()
  phase = PH_TURN
  turnSeat = 1
  deck.push(6)
  dispatchPress(0, SLOT_DRAW)
  testing.assertEq(heldCard, NO_CARD)
  dispatchPress(1, SLOT_DRAW)
  testing.assertEq(heldCard, 6)
  phase = PH_LOBBY
  heldCard = NO_CARD
  deck.push(6)
  dispatchPress(1, SLOT_DRAW)
  testing.assertEq(heldCard, NO_CARD, "lobby ignores presses")
}

@test mod a_column_clear_and_round_end() {
  freshTable()
  phase = PH_TURN
  for k in 0..12 { up(6, k, k % 4) }
  // Columns hold {0,0,0} {1,1,1} {2,2,2} {3,3,3}: all four clear.
  resolveHand(6)
  testing.assertEq(discard.length(), 12)
  testing.assertEq(discard.sum(), 18)
  testing.assertEq(cellVal.sum(), 0)
  testing.assertEq(enderSeat, 6, "an all-up hand ends the round")
  testing.assertEq(phase, PH_FINAL)
  resolveHand(3)
  testing.assertEq(enderSeat, 6, "the first ender stays")
}

@test mod the_last_hidden_card_starts_the_final_lap() {
  freshTable()
  phase = PH_TURN
  for k in 0..12 { up(1, k, k) }
  down(1, 11, 5)
  deck.push(8)
  turnPress(1, SLOT_DRAW)
  turnPress(1, 0)
  testing.assertEq(phase, PH_TURN, "one card still hidden")
  testing.assertEq(enderSeat, -1)
  heldCard = NO_CARD
  deck.push(8)
  turnPress(1, SLOT_DRAW)
  turnPress(1, 11)
  testing.assertEq(phase, PH_FINAL)
  testing.assertEq(enderSeat, 1)
}

@test mod scores_a_round_with_the_ender_doubled() {
  freshTable()
  playingMask = 0b00001011 // seats 0, 1, 3
  for k in 0..12 { down(0, k, 1) }   // 12
  for k in 0..12 { down(1, k, 0) }   // 0, but the ender is seat 3
  for k in 0..12 { up(3, k, 1) }     // 12, ties seat 0: doubled to 24
  for k in 0..12 { down(5, k, 9) }   // not playing
  enderSeat = 3
  scoreTotal[0] = 10
  scoreTotal[5] = 7
  scoreRound()
  testing.assertEq(phase, PH_SCORE)
  testing.assertEq(roundScore[0], 12)
  testing.assertEq(roundScore[1], 0)
  testing.assertEq(roundScore[3], 24)
  testing.assertEq(roundScore[5], 0)
  testing.assertEq(scoreTotal[0], 22)
  testing.assertEq(scoreTotal[1], 0)
  testing.assertEq(scoreTotal[3], 24)
  testing.assertEq(scoreTotal[5], 7, "a seat out of the round keeps its total")
  testing.assertEq(cellState(grid[5*12]), ST_DOWN)
  // A strictly-lowest ender is not doubled.
  freshTable()
  playingMask = 3
  for k in 0..12 { up(0, k, 2) }
  for k in 0..12 { up(1, k, 1) }
  enderSeat = 1
  scoreRound()
  testing.assertEq(roundScore[1], 12)
  testing.assertEq(roundScore[0], 24)
  // No ender (a round scored without one) doubles nobody.
  freshTable()
  playingMask = 3
  for k in 0..12 { up(0, k, 2) }
  scoreRound()
  testing.assertEq(roundScore[0], 24)
}

@test mod the_game_ends_at_100() {
  freshTable()
  phase = PH_SCORE
  scoreTotal[4] = 99
  finishScore()
  testing.assertEq(phase, PH_LOBBY)
  phase = PH_SCORE
  scoreTotal[4] = 100
  finishScore()
  testing.assertEq(phase, PH_GAMEOVER)
  testing.assertEq(readyMask, 0)
}

@test mod advance_in_the_final_lap_scores() {
  freshTable()
  playingMask = 3
  phase = PH_FINAL
  enderSeat = 0
  turnSeat = 1
  for k in 0..12 { up(0, k, 1) }
  for k in 0..12 { up(1, k, 2) }
  advanceTurn()
  testing.assertEq(phase, PH_SCORE)
  testing.assertEq(finalMask, 2)
  testing.assertEq(roundScore[0], 12)
  testing.assertEq(roundScore[1], 24)
}

@test mod an_abandoned_draw_still_flips() {
  freshTable()
  playingMask = 1
  phase = PH_TURN
  turnSeat = 0
  downHand(0, 3)
  up(0, 0, 5)
  heldCard = 7
  heldSource = SRC_DECK
  advanceTurn()
  testing.assertEq(discardTop(discard), 7)
  testing.assertEq(heldCard, NO_CARD)
  testing.assertEq(grid[1], packCell(ST_UP, 3), "auto-flip")
  testing.assertEq(turnSeat, 0, "nobody present: the turn stays")
  // A discard-sourced card is discarded without a flip.
  heldCard = 4
  heldSource = SRC_DISCARD
  advanceTurn()
  testing.assertEq(discardTop(discard), 4)
  testing.assertEq(grid[2], packCell(ST_DOWN, 3))
  // An owed flip after a decline is still taken.
  mustFlip = true
  advanceTurn()
  testing.assertEq(grid[2], packCell(ST_UP, 3))
  testing.assert(!mustFlip)
}

@test mod next_seat_with_nobody_present() {
  playingMask = 255
  for s in 0..8 {
    testing.assertEq(nextOccupied(s, playingMask & hereMask), s)
  }
}

@test mod next_seat_wraps_and_skips() {
  testing.assertEq(nextOccupied(0, 0b00100101), 2)
  testing.assertEq(nextOccupied(2, 0b00100101), 5)
  testing.assertEq(nextOccupied(5, 0b00100101), 0, "wraps")
  testing.assertEq(nextOccupied(7, 0b10000000), 7, "alone")
  testing.assertEq(nextOccupied(3, 0b10001000), 7)
  testing.assertEq(nextOccupied(7, 0b10001000), 3)
  testing.assertEq(nextOccupied(6, 255), 7)
  testing.assertEq(nextOccupied(4, 0b00010000), 4, "only the current seat")
}

@test mod counts_bits() {
  testing.assertEq(bitCount(0), 0)
  testing.assertEq(bitCount(255), 8)
  testing.assertEq(bitCount(0b10100101), 4)
  testing.assertEq(bitCount(256), 0, "only 8 seats count")
}

@test mod pushes_a_masked_board() {
  freshTable()
  phase = PH_TURN
  turnSeat = 2
  up(2, 0, -2)
  down(2, 1, 12)
  grid[2*12 + 2] = packCell(ST_EMPTY, 0)
  pushSeat(2, boardScratch)
  testing.assertEq(boardScratch.length(), 13)
  testing.assertEq(boardScratch[0], packCell(ST_UP, -2))
  testing.assertEq(boardScratch[1], packCell(ST_DOWN, 0), "a hidden value never leaves")
  testing.assertEq(boardScratch[2], packCell(ST_EMPTY, 0))
  testing.assertEq(boardScratch[12], packCell(ST_EMPTY, 0), "nothing held")
  heldCard = 9
  pushSeat(2, boardScratch)
  testing.assertEq(boardScratch[12], packCell(ST_UP, 9), "the turn holder sees the drawn card")
  pushSeat(3, boardScratch)
  testing.assertEq(boardScratch[12], packCell(ST_EMPTY, 0), "others do not")
  serviceBoardSeat(2)
  testing.assertEq(cardsBuf2.length(), 13)
  testing.assertEq(cardsBuf2[12], packCell(ST_UP, 9))
  testing.assertEq(cardsBuf3.length(), 0)
  serviceBoardSeat(7)
  testing.assertEq(cardsBuf7.length(), 13)
}

@test mod pushes_lobby_backs_for_ready_seats() {
  freshTable()
  phase = PH_LOBBY
  readyMask = 0b100
  pushSeat(2, boardScratch)
  testing.assertEq(boardScratch.length(), 13)
  testing.assertEq(boardScratch[0], packCell(ST_DOWN, 0))
  testing.assertEq(boardScratch[11], packCell(ST_DOWN, 0))
  testing.assertEq(boardScratch[12], packCell(ST_EMPTY, 0))
  pushSeat(1, boardScratch)
  testing.assertEq(boardScratch[0], packCell(ST_EMPTY, 0))
}

@test mod w_press_by_phase() {
  freshTable()
  phase = PH_LOBBY
  handleW(3)
  testing.assertEq(readyMask, 8)
  handleW(3)
  testing.assertEq(readyMask, 0)
  // Score screen: with nobody present the ack completes at once.
  phase = PH_SCORE
  handleW(0)
  testing.assertEq(phase, PH_LOBBY)
  // Mid-game with fewer than two present: back to the lobby.
  phase = PH_TURN
  playingMask = 3
  scoreTotal[1] = 50
  handleW(0)
  testing.assertEq(phase, PH_LOBBY)
  testing.assertEq(playingMask, 0)
  testing.assertEq(scoreTotal[1], 0)
}

@test mod presses_from_absent_seats_are_dropped() {
  freshTable()
  enqueue(0, 3, hereMask)
  readyEdge(1, 1.0, 0.0, hereMask)
  testing.assertEq(inputQueue.length(), 0)
}

@test mod queues_presses_from_present_seats() {
  freshTable()
  phase = PH_TURN
  enqueue(2, 5, 0b100)
  enqueue(3, 5, 0b100) // absent
  testing.assertEq(inputQueue.length(), 1)
  testing.assertEq(inputQueue[0], PH_TURN * 512 + 2 * 16 + 5)
  for i in 0..40 { enqueue(2, SLOT_W, 0b100) }
  testing.assertEq(inputQueue.length(), 32, "the queue holds 32")
}

@test mod queues_a_w_press_on_its_rising_edge() {
  freshTable()
  phase = PH_LOBBY
  readyEdge(1, 1.0, 1.0, 0b10) // held
  readyEdge(1, 0.5, 0.0, 0b10) // not past the threshold
  readyEdge(2, 1.0, 0.0, 0b10) // absent
  testing.assertEq(inputQueue.length(), 0)
  readyEdge(1, 0.6, 0.5, 0b10)
  testing.assertEq(inputQueue.length(), 1)
  testing.assertEq(inputQueue[0], 1 * 16 + SLOT_W)
}

@test mod shows_the_discard_top() {
  freshTable()
  deck.push(1) deck.push(2)
  updateCentral()
  testing.assertEq(vDiscardText, "")
  testing.assertEq(vDeckCount, 2)
  discard.push(0)
  updateCentral()
  testing.assertEq(vDiscardText, "O")
  discard.push(-2)
  updateCentral()
  testing.assertEq(vDiscardText, "-2")
}

@test mod hud_text_by_phase() {
  freshTable()
  playingMask = 7
  scoreTotal[0] = 40 scoreTotal[1] = 30 scoreTotal[2] = 35
  phase = PH_GAMEOVER
  testing.assertEq(bannerText(0, seatName(turnSeat)), '<size="42"><font="orbitron">SKYJO</></><br><color="8f8">Winner: Seat 2</> with 30 points')
  phase = PH_SETUP
  setupFlips[1] = 1
  testing.assertEq(promptFor(1, seatName(turnSeat)), "Flip 2 cards to start (1/2)")
  phase = PH_TURN
  turnSeat = 2
  testing.assertEq(promptFor(0, seatName(turnSeat)), "Waiting for Seat 3")
  testing.assertEq(bannerText(0, seatName(turnSeat)), '<size="28">Seat 3 to play</>')
  testing.assertEq(bannerText(2, seatName(turnSeat)), '<size="34"><color="8f8"><b>YOUR TURN</></></>')
  testing.assertEq(promptFor(2, seatName(turnSeat)), "Draw a card, or take the discard")
  heldCard = 3
  heldSource = SRC_DISCARD
  testing.assertEq(promptFor(2, seatName(turnSeat)), "Press a card to swap it in")
  phase = PH_FINAL
  testing.assertEq(bannerText(1, seatName(turnSeat)), '<size="28"><color="ff8">Final round</> - Seat 3 takes their last turn')
}

// One round end to end through the press dispatcher: deal two seats, flip two
// each in setup, then play draw/swap/decline turns until a hand is all up and
// the final lap scores it.
@test mod plays_a_round() {
  freshTable()
  playingMask = 3
  deckBuild(deck)
  dealPlayingSeats()
  discardPush(discard, deckPop(deck))
  phase = PH_SETUP
  // Fix the hands so the outcome is known: seat 0 holds its row number (0, 1
  // or 2, so no column ever matches), seat 1 holds 5s.
  for k in 0..12 { down(0, k, k / 4) }
  downHand(1, 5)
  dispatchPress(0, 0) dispatchPress(0, 1)
  dispatchPress(1, 0) dispatchPress(1, 1)
  testing.assertEq(setupFlips[0], 2)
  testing.assertEq(setupFlips[1], 2)
  testing.assert(setupDone())
  pickStarter()
  testing.assertEq(phase, PH_TURN)
  testing.assertEq(turnSeat, 0)
  // Seat 0 flips its cards one by one through declined deck draws.
  for k in 2..12 {
    deck.push(12)
    dispatchPress(0, SLOT_DRAW)
    dispatchPress(0, 12)
    dispatchPress(0, k)
    testing.assert(turnPending, "turn", k)
    turnPending = false
  }
  testing.assertEq(phase, PH_FINAL)
  testing.assertEq(enderSeat, 0)
  testing.assertEq(cellVal.sum(), 12 + 10)
  // Seat 1's last turn: swap a 12 in, then the lap closes.
  turnSeat = 1
  deck.push(12)
  dispatchPress(1, SLOT_DRAW)
  dispatchPress(1, 5)
  testing.assert(turnPending)
  turnPending = false
  advanceTurn()
  testing.assertEq(phase, PH_SCORE)
  testing.assertEq(roundScore[0], 12, "seat 0 strictly lowest")
  testing.assertEq(roundScore[1], 11 * 5 + 12)
  testing.assertEq(scoreTotal[1], 67)
  finishScore()
  testing.assertEq(phase, PH_LOBBY)
}
