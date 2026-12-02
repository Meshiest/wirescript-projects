// Characterization tests for the deck and the Ambassador exchange in game.ws:
// draws, redraws, the countdown, the keep fan and its teardowns. Each
// `@test mod` runs alone in the simulator (`$W test`).

import "game"
import { CARD_DUKE, CARD_ASSASSIN, CARD_AMBASSADOR, CARD_CAPTAIN, CARD_CONTESSA } from "cards"
import { ACT_EXCHANGE } from "actions"

mod table(n: int) {
  seatHere = (1 << n) - 1
  seatCount = n
  startGame()
}

mod setHand(i: int, a: int, b: int) {
  handA[i] = a
  handB[i] = b
}

mod press2(i: int, key: int) {
  tapKey(i, key)
  tapKey(i, key)
}

mod counted() -> int {
  return nDuke + nAssassin + nAmbassador + nCaptain + nContessa
}

// Seat 0 claims Exchange and the countdown runs out unchallenged.
mod exchangeDealt() {
  selAction = ACT_EXCHANGE
  press2(0, KEY_W)
  for k in 0..EXCHANGE_TICKS {
    exchangeTick()
  }
}

@test mod exchange_countdown_then_fan() {
  table(3)
  setHand(0, CARD_DUKE, CARD_CAPTAIN)
  selAction = ACT_EXCHANGE
  press2(0, KEY_W)
  testing.assertEq(phase, PH_EXCHANGE)
  testing.assertEq(exchangeLeft, EXCHANGE_TICKS)
  testing.assertEq(pendCard, CARD_AMBASSADOR)
  testing.assertEq(activityLog[7], "<b>Seat 0</> exchanges cards with the deck")
  for k in 0..EXCHANGE_TICKS - 1 {
    exchangeTick()
  }
  testing.assertEq(exCount, 0, "still the challenge window")
  exchangeTick()
  testing.assertEq(exCount, 4)
  testing.assertEq(exHandCount, 2)
  testing.assertEq(exCards[0], CARD_DUKE)
  testing.assertEq(exCards[1], CARD_CAPTAIN)
  testing.assertEq(deck.length(), 7)
  testing.assertEq(counted(), 7)
  testing.assertEq(pendKind, 0, "the claim settled")
  testing.assertEq(selectingMask, 1)
}

@test mod exchange_keeps_two_returns_two() {
  table(3)
  setHand(0, CARD_DUKE, CARD_CAPTAIN)
  exchangeDealt()
  let c2 = exCards[2]
  let c3 = exCards[3]
  tapKey(0, KEY_D)
  testing.assertEq(exHi, 1, "D moves without arming")
  tapKey(0, KEY_D)
  testing.assertEq(exHi, 2)
  press2(0, KEY_W)
  testing.assertEq(exKeptMask, 4)
  tapKey(0, KEY_D)
  press2(0, KEY_W)
  testing.assertEq(handA[0], c2)
  testing.assertEq(handB[0], c3)
  testing.assertEq(deck.length(), 9)
  testing.assertEq(counted(), 9)
  testing.assertEq(deck.find(CARD_DUKE).Found, true)
  testing.assertEq(phase, PH_TURN)
  testing.assert(turnPending)
  testing.assertEq(selectingMask, 0)
  testing.assertEq(exchangeSeat, -1)
  testing.assertEq(activityLog[7], "<b>Seat 0</> finishes the exchange")
}

@test mod exchange_keep_toggles_off() {
  table(3)
  exchangeDealt()
  press2(0, KEY_W)
  testing.assertEq(exKeptMask, 1)
  press2(0, KEY_W)
  testing.assertEq(exKeptMask, 0)
  testing.assertEq(phase, PH_EXCHANGE)
}

@test mod exchange_with_one_influence_keeps_one() {
  table(3)
  setHand(0, CARD_DUKE, CARD_CAPTAIN)
  lostAMask = 1
  exchangeDealt()
  testing.assertEq(exCount, 3)
  testing.assertEq(exHandCount, 1)
  testing.assertEq(exCards[0], CARD_CAPTAIN)
  tapKey(0, KEY_A)
  testing.assertEq(exHi, 2, "A wraps to the last card")
  let kept = exCards[2]
  press2(0, KEY_W)
  testing.assertEq(handA[0], CARD_DUKE, "the revealed card stays")
  testing.assertEq(handB[0], kept)
  testing.assertEq(deck.length(), 9)
  testing.assertEq(phase, PH_TURN)
}

@test mod exchange_bluff_called_in_countdown() {
  table(3)
  setHand(0, CARD_DUKE, CARD_DUKE)
  selAction = ACT_EXCHANGE
  press2(0, KEY_W)
  exchangeTick()
  press2(1, KEY_SPACE)
  testing.assertEq(exchangeSeat, -1)
  testing.assertEq(exchangeLeft, 0)
  testing.assertEq(deck.length(), 9, "nothing was drawn")
  testing.assertEq(phase, PH_LOSE)
  testing.assertEq(loseSeat, 0)
  testing.assertEq(losePrevPhase, PH_TURN)
}

@test mod exchange_challenge_fails_and_redraws() {
  table(3)
  setHand(0, CARD_CAPTAIN, CARD_AMBASSADOR)
  selAction = ACT_EXCHANGE
  press2(0, KEY_W)
  press2(2, KEY_SPACE)
  testing.assertEq(phase, PH_LOSE)
  testing.assertEq(loseSeat, 2)
  testing.assertEq(losePrevPhase, PH_EXCHANGE, "the exchange resumes after")
  testing.assertEq(exchangeSeat, 0)
  testing.assertEq(handA[0], CARD_CAPTAIN)
  testing.assertEq(deck.length(), 9)
  testing.assertEq(counted(), 9)
}

@test mod exchange_watchdog_returns_drawn_cards() {
  table(3)
  setHand(0, CARD_DUKE, CARD_CAPTAIN)
  exchangeDealt()
  seatHere = 6
  for k in 0..WATCHDOG_ABSENT_TICKS {
    phaseWatchdog()
  }
  testing.assertEq(deck.length(), 9, "the two drawn cards go back")
  testing.assertEq(counted(), 9)
  testing.assertEq(handA[0], CARD_DUKE, "the hand is untouched")
  testing.assertEq(handB[0], CARD_CAPTAIN)
  testing.assertEq(selectingMask, 0)
  testing.assertEq(phase, PH_TURN)
  testing.assertEq(activityLog[7], "<b>Seat 0</> disconnected - exchange cancelled")
}

@test mod exchange_eliminated_seat_torn_down_at_once() {
  table(3)
  exchangeDealt()
  lostAMask = 1
  lostBMask = 1
  phaseWatchdog()
  testing.assertEq(deck.length(), 9)
  testing.assertEq(phase, PH_TURN)
}

@test mod draw_from_empty_deck_keeps_hand() {
  table(3)
  setHand(1, CARD_DUKE, CARD_CONTESSA)
  deck.clear()
  drawInto(1, false)
  testing.assertEq(handA[1], CARD_DUKE)
}

@test mod reveal_and_redraw_keeps_counts() {
  table(3)
  setHand(1, CARD_DUKE, CARD_CONTESSA)
  lostAMask = 2
  revealAndRedraw(1, CARD_CONTESSA)
  testing.assertEq(handA[1], CARD_DUKE, "the lost slot is never redrawn")
  testing.assertEq(deck.length(), 9)
  testing.assertEq(counted(), 9)
}

@test mod reset_clears_the_table() {
  table(4)
  coins[2] = 9
  logLine("x")
  resetState()
  testing.assertEq(phase, PH_LOBBY)
  testing.assertEq(deck.length(), 0)
  testing.assertEq(counted(), 0)
  testing.assertEq(coins[2], 0)
  testing.assertEq(activityLog.length(), 8)
  testing.assertEq(activityLog[7], "")
  testing.assertEq(playingMask, 0)
}

@test mod log_keeps_last_eight() {
  for k in 0..10 {
    logLine("line ${k}")
  }
  testing.assertEq(activityLog.length(), 8)
  testing.assertEq(activityLog[0], "line 2")
  testing.assertEq(activityLog[7], "line 9")
}
