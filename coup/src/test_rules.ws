// Characterization tests for the game rules in game.ws: the deal, action
// legality and costs, turn rotation and win detection. Each `@test mod` runs
// alone in the simulator (`$W test`) from a fresh program, so module state
// starts at its declared values.

import "game"
import { CARD_DUKE, CARD_ASSASSIN, CARD_AMBASSADOR, CARD_CAPTAIN, CARD_CONTESSA } from "cards"
import { packSeat } from "hand"
import { ACT_INCOME, ACT_FOREIGN_AID, ACT_COUP, ACT_TAX, ACT_ASSASSINATE, ACT_EXCHANGE, ACT_STEAL } from "actions"

// Seats 0..n-1 occupied, then a dealt game.
mod table(n: int) {
  seatHere = (1 << n) - 1
  seatCount = n
  startGame()
}

// Fixed hands, so an outcome never depends on the shuffle.
mod setHand(i: int, a: int, b: int) {
  handA[i] = a
  handB[i] = b
}

mod countIn(arr: int[], role: int) -> int {
  var n: int = 0
  for c in arr {
    if c == role { n += 1 }
  }
  return n
}

@test mod deal_four_players() {
  table(4)
  testing.assertEq(phase, PH_TURN)
  testing.assertEq(playingMask, 15)
  testing.assertEq(turnSeat, 0)
  testing.assertEq(deck.length(), 7, "15 cards less 8 dealt")
  testing.assertEq(nDuke + nAssassin + nAmbassador + nCaptain + nContessa, 7)
  testing.assertEq(coins[0], 2)
  testing.assertEq(coins[3], 2)
  testing.assertEq(coins[4], 0)
  testing.expect(handA[0]).toBeGreaterThan(0)
  testing.expect(handB[3]).toBeLessThan(6)
  testing.assertEq(handA[4], 0, "an empty seat is not dealt")
  testing.assertEq(activityLog[7], "Game start with 4 players")
}

@test mod deal_counts_match_deck() {
  table(5)
  testing.assertEq(countIn(deck, CARD_DUKE), nDuke)
  testing.assertEq(countIn(deck, CARD_ASSASSIN), nAssassin)
  testing.assertEq(countIn(deck, CARD_AMBASSADOR), nAmbassador)
  testing.assertEq(countIn(deck, CARD_CAPTAIN), nCaptain)
  testing.assertEq(countIn(deck, CARD_CONTESSA), nContessa)
  // Every role has 3 copies across the deck and the five hands.
  testing.assertEq(nDuke + countIn(handA, CARD_DUKE) + countIn(handB, CARD_DUKE), 3)
  testing.assertEq(nContessa + countIn(handA, CARD_CONTESSA) + countIn(handB, CARD_CONTESSA), 3)
}

@test mod deal_seven_players_uses_four_copies() {
  table(7)
  testing.assertEq(deck.length(), 6, "20 cards less 14 dealt")
  testing.assertEq(playingMask, 127)
}

@test mod start_needs_three_seated() {
  seatHere = 3
  seatCount = 2
  startGame()
  testing.assertEq(phase, PH_LOBBY)
  testing.assertEq(playingMask, 0)
}

@test mod ready_up_starts_the_game() {
  seatHere = 7
  seatCount = 3
  tapKey(0, KEY_W)
  tapKey(1, KEY_W)
  testing.assertEq(readyMask, 3)
  maybeStart()
  testing.assertEq(phase, PH_LOBBY, "two of three ready")
  tapKey(2, KEY_W)
  maybeStart()
  testing.assertEq(phase, PH_TURN)
  testing.assertEq(readyMask, 0, "startGame clears ready")
}

@test mod board_publishes_seats() {
  table(3)
  setHand(1, CARD_DUKE, CARD_CAPTAIN)
  lostAMask = 2
  coins[1] = 5
  refreshBoard()
  testing.assertEq(vP1, packSeat(CARD_DUKE, 0, 5), "lost card shows its role, live one face-down")
  testing.assertEq(vP0, packSeat(0, 0, 2))
  testing.assertEq(vP5, packSeat(15, 15, 0), "a seat not in the game")
  testing.assertEq(vTurn, 1)
  testing.assertEq(vPlaying, 7)
  testing.assertEq(vDeckCount, 9)
  testing.assertEq(vBlock, 0)
}

@test mod action_costs_and_coup_rule() {
  testing.assert(canAffordAction(ACT_INCOME, 0, true))
  testing.assert(!canAffordAction(ACT_COUP, 6, true))
  testing.assert(canAffordAction(ACT_COUP, 7, true))
  testing.assert(!canAffordAction(ACT_ASSASSINATE, 2, true))
  testing.assert(canAffordAction(ACT_ASSASSINATE, 3, true))
  testing.assert(!canAffordAction(ACT_STEAL, 2, false), "targeted with no target")
  testing.assert(!canAffordAction(ACT_INCOME, 10, true), "10+ coins forces Coup")
  testing.assert(canAffordAction(ACT_COUP, 10, true))
  testing.assert(canAffordAction(ACT_INCOME, 10, false), "forced coup lapses with no target")
}

@test mod step_action_skips_unaffordable() {
  table(3)
  testing.assertEq(stepAction(ACT_INCOME, 1, 0), ACT_FOREIGN_AID)
  testing.assertEq(stepAction(ACT_FOREIGN_AID, 1, 0), ACT_TAX, "Coup costs 7")
  testing.assertEq(stepAction(ACT_TAX, 1, 0), ACT_EXCHANGE, "Assassinate costs 3")
  testing.assertEq(stepAction(ACT_INCOME, -1, 0), ACT_STEAL, "wraps backwards")
  coins[0] = 10
  testing.assertEq(stepAction(ACT_COUP, 1, 0), ACT_COUP, "forced coup stays put")
}

@test mod targets_skip_self_dead_and_away() {
  table(4)
  testing.assertEq(nextTargetSeat(1, 0), 1)
  testing.assertEq(nextTargetSeat(0, 0), 1, "never the actor")
  lostAMask = 2
  lostBMask = 2
  testing.assertEq(nextTargetSeat(1, 0), 2, "seat 1 is out")
  seatHere = 9
  testing.assertEq(nextTargetSeat(1, 0), 3, "seat 2 is away")
  testing.assertEq(stepTargetSeat(3, 1, 0), 3, "the only target stays put")
  testing.assert(hasLegalTarget(0))
  seatHere = 1
  testing.assert(!hasLegalTarget(0))
}

@test mod income_foreign_aid_tax_pay_out() {
  table(3)
  applyAction(0, ACT_INCOME, -1)
  testing.assertEq(coins[0], 3)
  applyAction(1, ACT_FOREIGN_AID, -1)
  testing.assertEq(coins[1], 4)
  applyAction(2, ACT_TAX, -1)
  testing.assertEq(coins[2], 5)
  testing.assertEq(lastTake, 3)
}

@test mod steal_takes_at_most_two() {
  table(3)
  coins[1] = 1
  applyAction(0, ACT_STEAL, 1)
  testing.assertEq(coins[0], 3)
  testing.assertEq(coins[1], 0)
  testing.assertEq(lastTake, 1)
}

@test mod commit_income_advances_turn() {
  table(3)
  selAction = ACT_INCOME
  tapKey(0, KEY_W)
  testing.assertEq(coins[0], 2, "first W only arms")
  tapKey(0, KEY_W)
  testing.assertEq(coins[0], 3)
  testing.assert(turnPending)
  testing.assertEq(activityLog[7], "<b>Seat 0</> takes Income (+1 coin)")
  turnPending = false
  nextTurn()
  testing.assertEq(turnSeat, 1)
}

@test mod commit_coup_needs_a_target_then_costs_seven() {
  table(3)
  coins[0] = 7
  selAction = ACT_COUP
  commitSelection(0)
  testing.assertEq(selStage, 1, "picks a target first")
  testing.assertEq(selTarget, 1)
  testing.assertEq(coins[0], 7)
  commitSelection(0)
  testing.assertEq(coins[0], 0)
  testing.assertEq(phase, PH_LOSE, "two influence: the target chooses")
  testing.assertEq(loseSeat, 1)
  testing.assertEq(selectingMask, 2)
  testing.assertEq(discardingMask, 2)
}

@test mod turn_rotation_skips_eliminated() {
  table(4)
  lostAMask = 2
  lostBMask = 2
  nextTurn()
  testing.assertEq(turnSeat, 2)
  nextTurn()
  testing.assertEq(turnSeat, 3)
  nextTurn()
  testing.assertEq(turnSeat, 0, "wraps past the end")
  nextTurn()
  testing.assertEq(turnSeat, 2)
}

@test mod turn_rotation_away_seat_banks_a_coin() {
  table(4)
  seatHere = 13
  nextTurn()
  testing.assertEq(turnSeat, 1, "away seats still take their turn")
  testing.assertEq(coins[1], 3)
  testing.assert(turnPending)
  testing.assertEq(activityLog[7], "<b>Seat 1</> is away - turn skipped")
}

@test mod turn_cursor_starts_on_forced_coup() {
  table(3)
  coins[1] = 10
  nextTurn()
  testing.assertEq(selAction, ACT_COUP)
  nextTurn()
  testing.assertEq(selAction, ACT_INCOME)
}

@test mod influence_loss_one_card_eliminates() {
  table(3)
  lostAMask = 4
  coins[2] = 4
  loseInfluence(2)
  testing.assertEq(lostBMask, 4)
  testing.assertEq(coins[2], 0, "an eliminated seat's coins go back")
  testing.assertEq(phase, PH_TURN)
  testing.assertEq(activityLog[7], "<b>Seat 2</> is out")
}

@test mod influence_loss_choice_prompt() {
  table(3)
  loseInfluence(1)
  testing.assertEq(phase, PH_LOSE)
  testing.assertEq(losePrevPhase, PH_TURN)
  tapKey(1, KEY_D)
  testing.assertEq(loseHi, 1, "D moves to the second card")
  tapKey(1, KEY_W)
  tapKey(1, KEY_W)
  testing.assertEq(lostBMask, 2)
  testing.assertEq(lostAMask, 0)
  testing.assertEq(phase, PH_TURN)
  testing.assertEq(selectingMask, 0)
  testing.assertEq(loseSeat, -1)
}

@test mod win_detection_names_the_survivor() {
  table(3)
  lostAMask = 3
  lostBMask = 1
  loseInfluence(1)
  testing.assertEq(phase, PH_GAMEOVER)
  testing.assertEq(winnerSeat, 2)
  testing.assertEq(readyMask, 0)
  testing.assertEq(activityLog[7], "Seat 2 wins!")
}

@test mod win_detection_table_wipe() {
  table(3)
  // Seats 0 and 1 are out and seat 2 holds one card; losing two at once
  // leaves nobody.
  lostAMask = 7
  lostBMask = 3
  loseTwoInfluence(2, "bluffed the block and is out")
  testing.assertEq(phase, PH_GAMEOVER)
  testing.assertEq(winnerSeat, -1)
  testing.assertEq(activityLog[7], "No survivors - table wipe")
}

@test mod lone_player_resets_the_table() {
  table(3)
  seatHere = 1
  seatCount = 1
  tapKey(0, KEY_W)
  testing.assert(resetPending)
}
