// Characterization tests for claims in game.ws: challenges, blocks and the
// PH_RESPOND wait. Each `@test mod` runs alone in the simulator (`$W test`).

import "game"
import { CARD_DUKE, CARD_ASSASSIN, CARD_AMBASSADOR, CARD_CAPTAIN, CARD_CONTESSA } from "cards"
import { ACT_INCOME, ACT_FOREIGN_AID, ACT_TAX, ACT_ASSASSINATE, ACT_STEAL } from "actions"

mod table(n: int) {
  seatHere = (1 << n) - 1
  seatCount = n
  startGame()
}

mod setHand(i: int, a: int, b: int) {
  handA[i] = a
  handB[i] = b
}

// Two presses of one key: arm, then confirm.
mod press2(i: int, key: int) {
  tapKey(i, key)
  tapKey(i, key)
}

// Seat 0 assassinates seat 1.
mod assassinate() {
  coins[0] = 3
  selAction = ACT_ASSASSINATE
  press2(0, KEY_W)
  press2(0, KEY_W)
}

// Seat 0 steals from seat 1.
mod steal() {
  selAction = ACT_STEAL
  press2(0, KEY_W)
  press2(0, KEY_W)
}

@test mod tax_challenge_fails_when_duke_held() {
  table(3)
  setHand(0, CARD_DUKE, CARD_CAPTAIN)
  selAction = ACT_TAX
  press2(0, KEY_W)
  testing.assertEq(coins[0], 5)
  testing.assertEq(pendKind, ACT_TAX)
  testing.assertEq(pendCard, CARD_DUKE)
  let deckBefore = deck.length()
  press2(1, KEY_SPACE)
  testing.assertEq(deck.length(), deckBefore, "the Duke goes back and a card is drawn")
  testing.assertEq(coins[0], 5, "the tax stands")
  testing.assertEq(pendKind, 0)
  testing.assertEq(phase, PH_LOSE, "the challenger chooses a card to lose")
  testing.assertEq(loseSeat, 1)
  testing.assertEq(handB[0], CARD_CAPTAIN)
  testing.expect(activityLog[7]).toContain("reveals")
  testing.expect(activityLog[7]).toContain("<b>Seat 1</> loses an influence")
}

@test mod tax_bluff_called() {
  table(3)
  setHand(0, CARD_CAPTAIN, CARD_CAPTAIN)
  selAction = ACT_TAX
  press2(0, KEY_W)
  press2(2, KEY_SPACE)
  testing.assertEq(coins[0], 2, "the tax is taken back")
  testing.assertEq(phase, PH_LOSE)
  testing.assertEq(loseSeat, 0)
  testing.assertEq(activityLog[7], "<b>Seat 0</> was bluffing - <b>Seat 2</> called it correctly")
}

@test mod claimant_cannot_challenge_itself() {
  table(3)
  selAction = ACT_TAX
  press2(0, KEY_W)
  press2(0, KEY_SPACE)
  testing.assertEq(pendKind, ACT_TAX)
  testing.assertEq(spaceArmMask, 0)
  testing.assert(!canDeclareChallenge(0))
  testing.assert(canDeclareChallenge(1))
}

@test mod income_cannot_be_challenged() {
  table(3)
  selAction = ACT_INCOME
  press2(0, KEY_W)
  testing.assert(!canDeclareChallenge(1))
}

@test mod assassinate_waits_for_target() {
  table(3)
  assassinate()
  testing.assertEq(coins[0], 0)
  testing.assertEq(phase, PH_RESPOND)
  testing.assertEq(pendTarget, 1)
  testing.assertEq(respondWaitSeat(), 1)
  testing.assertEq(activityLog[7], "<b>Seat 0</> assassinates <b>Seat 1</>")
}

@test mod assassinate_allowed_costs_target_a_card() {
  table(3)
  assassinate()
  press2(1, KEY_W)
  testing.assertEq(phase, PH_LOSE)
  testing.assertEq(loseSeat, 1)
  testing.assertEq(losePrevPhase, PH_TURN)
  testing.assert(turnPending)
  testing.assertEq(pendKind, 0)
}

@test mod contessa_block_accepted() {
  table(3)
  assassinate()
  press2(1, KEY_S)
  testing.assertEq(blockSeat, 1)
  testing.assertEq(pendCard, CARD_CONTESSA)
  testing.assertEq(phase, PH_RESPOND)
  testing.assertEq(respondWaitSeat(), 0, "the actor answers the block")
  press2(0, KEY_W)
  testing.assertEq(phase, PH_TURN)
  testing.assertEq(blockSeat, -1)
  testing.assertEq(lostAMask | lostBMask, 0, "nobody loses a card")
  testing.assertEq(coins[0], 0, "the assassination fee is spent")
  testing.assertEq(activityLog[7], "<b>Seat 0</> accepts the block")
}

@test mod contessa_block_bluffed_eliminates_blocker() {
  table(3)
  setHand(1, CARD_DUKE, CARD_CAPTAIN)
  assassinate()
  press2(1, KEY_S)
  press2(0, KEY_SPACE)
  testing.assertEq(lostAMask, 2)
  testing.assertEq(lostBMask, 2)
  testing.assertEq(phase, PH_TURN)
  testing.assertEq(activityLog[7], "<b>Seat 1</> bluffed the block and is out")
}

@test mod assassin_challenge_by_bystander_fails() {
  table(3)
  setHand(0, CARD_ASSASSIN, CARD_DUKE)
  assassinate()
  press2(2, KEY_SPACE)
  testing.assertEq(phase, PH_LOSE, "the bystander loses a card")
  testing.assertEq(loseSeat, 2)
  testing.assertEq(losePrevPhase, PH_RESPOND, "then the target still answers")
  testing.assertEq(pendKind, ACT_ASSASSINATE)
  testing.assertEq(pendCard, 0, "the proven claim cannot be challenged again")
}

@test mod assassin_challenge_by_target_fails_twice() {
  table(3)
  setHand(0, CARD_ASSASSIN, CARD_DUKE)
  assassinate()
  press2(1, KEY_SPACE)
  testing.assertEq(lostAMask, 2)
  testing.assertEq(lostBMask, 2)
  testing.assertEq(phase, PH_TURN)
  testing.assertEq(activityLog[7], "<b>Seat 1</> failed the challenge and is out")
}

@test mod assassin_bluff_called_refunds_nothing() {
  table(3)
  setHand(0, CARD_DUKE, CARD_DUKE)
  assassinate()
  press2(2, KEY_SPACE)
  testing.assertEq(phase, PH_LOSE)
  testing.assertEq(loseSeat, 0)
  testing.assertEq(losePrevPhase, PH_TURN)
  testing.assertEq(coins[0], 0)
}

@test mod steal_block_refunds() {
  table(3)
  steal()
  testing.assertEq(coins[0], 4)
  testing.assertEq(coins[1], 0)
  testing.assertEq(phase, PH_RESPOND)
  testing.assertEq(activityLog[7], "<b>Seat 0</> steals 2 coins from <b>Seat 1</>")
  press2(1, KEY_S)
  testing.assertEq(coins[0], 2)
  testing.assertEq(coins[1], 2)
  testing.assertEq(activityLog[7], "<b>Seat 1</> blocks the steal (claims Captain or Ambassador)")
}

@test mod steal_block_with_ambassador_survives_challenge() {
  table(3)
  setHand(1, CARD_AMBASSADOR, CARD_DUKE)
  steal()
  press2(1, KEY_S)
  press2(0, KEY_SPACE)
  testing.assertEq(coins[0], 2, "the block stands")
  testing.assertEq(coins[1], 2)
  testing.assertEq(phase, PH_LOSE)
  testing.assertEq(loseSeat, 0)
  testing.assertEq(losePrevPhase, PH_TURN)
  testing.expect(activityLog[7]).toContain("Ambassador")
}

@test mod steal_block_bluff_restores_steal() {
  table(3)
  setHand(1, CARD_DUKE, CARD_DUKE)
  steal()
  press2(1, KEY_S)
  press2(0, KEY_SPACE)
  testing.assertEq(coins[0], 4, "the steal goes through after all")
  testing.assertEq(coins[1], 0)
  testing.assertEq(phase, PH_LOSE)
  testing.assertEq(loseSeat, 1)
}

@test mod steal_allowed() {
  table(3)
  steal()
  press2(1, KEY_W)
  testing.assertEq(phase, PH_TURN)
  testing.assertEq(coins[0], 4)
  testing.assertEq(activityLog[7], "<b>Seat 1</> allows the steal")
}

// A Foreign Aid block resolves during the next player's turn, and accepting it
// advances the turn again: seat 1, whose turn it was, is passed over.
@test mod foreign_aid_block_accepted() {
  table(3)
  selAction = ACT_FOREIGN_AID
  press2(0, KEY_W)
  testing.assertEq(coins[0], 4)
  turnPending = false
  nextTurn()
  testing.assertEq(turnSeat, 1)
  testing.assert(canDeclareBlock(2))
  testing.assert(!canDeclareBlock(0), "not on your own claim")
  press2(2, KEY_S)
  testing.assertEq(coins[0], 2)
  testing.assertEq(blockSeat, 2)
  testing.assertEq(pendCard, CARD_DUKE)
  testing.assertEq(phase, PH_RESPOND)
  testing.assertEq(respondWaitSeat(), 0)
  press2(0, KEY_W)
  testing.assertEq(phase, PH_TURN)
  testing.assert(turnPending)
  turnPending = false
  nextTurn()
  testing.assertEq(turnSeat, 2)
}

@test mod foreign_aid_block_bluff_called() {
  table(3)
  setHand(2, CARD_CAPTAIN, CARD_CAPTAIN)
  selAction = ACT_FOREIGN_AID
  press2(0, KEY_W)
  press2(2, KEY_S)
  press2(0, KEY_SPACE)
  testing.assertEq(coins[0], 4, "the aid is paid again")
  testing.assertEq(phase, PH_LOSE)
  testing.assertEq(loseSeat, 2)
}

@test mod respond_watchdog_settles_after_absence() {
  table(3)
  assassinate()
  seatHere = 5
  for k in 0..179 {
    phaseWatchdog()
  }
  testing.assertEq(phase, PH_RESPOND, "a short absence is tolerated")
  phaseWatchdog()
  testing.assertEq(phase, PH_TURN)
  testing.assertEq(pendKind, 0)
  testing.assertEq(activityLog[7], "<b>Seat 1</> can't answer - claim stands unchallenged")
}

@test mod lose_watchdog_forces_first_card() {
  table(3)
  setHand(1, CARD_CAPTAIN, CARD_DUKE)
  loseInfluence(1)
  seatHere = 5
  for k in 0..180 {
    phaseWatchdog()
  }
  testing.assertEq(lostAMask, 2)
  testing.assertEq(lostBMask, 0)
  testing.assertEq(phase, PH_TURN)
  testing.expect(activityLog[7]).toContain("Captain")
}
