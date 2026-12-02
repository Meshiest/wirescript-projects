// Test: the HUD text game.ws builds for each seat, printed to chat on load.
// test_hud.expected holds the text the current rules produce, so any change
// to a fan, banner or prompt shows up as a diff.

import "game"
import { CARD_DUKE, CARD_ASSASSIN, CARD_AMBASSADOR, CARD_CAPTAIN, CARD_CONTESSA } from "cards"
import { ACT_TAX, ACT_STEAL, ACT_EXCHANGE } from "actions"

mod show(label: string, text: string) {
  BroadcastChatMessage("${label}: ${text}")
}

on Loaded() {
  seatHere = 15
  seatCount = 4
  startGame()
  handA[0] = CARD_DUKE
  handB[0] = CARD_CAPTAIN
  handA[1] = CARD_CONTESSA
  handB[1] = CARD_ASSASSIN
  handA[2] = CARD_AMBASSADOR
  handB[2] = CARD_DUKE
  handA[3] = CARD_CAPTAIN
  handB[3] = CARD_CONTESSA
  names[1] = "Bob"
  lostAMask = 4
  lostBMask = 4
  coins[0] = 4
  show("banner0", bannerText(0))
  show("banner1", bannerText(1))
  show("prompt0", promptText(0))
  show("prompt1", promptText(1))
  show("prompt2", promptText(2))
  show("hand0", handText(0))
  show("actions", actionFanText(ACT_TAX, true, 4, true))
  show("targets", targetFanText(0, 3, false))
  show("targetsArmed", targetFanText(0, 1, true))

  // Seat 0 steals from Bob: Bob's block/allow prompt, everyone's banner.
  selAction = ACT_STEAL
  commitSelection(0)
  show("targetPrompt", promptText(0))
  commitSelection(0)
  show("respond0", promptText(0))
  show("respond1", promptText(1))
  show("respond3", promptText(3))
  show("respondBanner", bannerText(3))
  tapKey(1, KEY_S)
  show("respond1Armed", promptText(1))
  tapKey(1, KEY_S)
  show("blocked0", promptText(0))
  show("blocked3", promptText(3))
  show("blockedBanner", bannerText(3))
  tapKey(0, KEY_W)
  tapKey(0, KEY_W)

  // Bob's turn: Exchange, with the countdown and then the fan.
  turnPending = false
  nextTurn()
  show("turn", bannerText(3))
  selAction = ACT_EXCHANGE
  commitSelection(1)
  show("exWait1", promptText(1))
  show("exWait3", promptText(3))
  show("exBanner", bannerText(3))
  resolveExchange()
  show("exFan", promptText(1))
  show("exHand", handText(1))
  tapKey(1, KEY_D)
  tapKey(1, KEY_W)
  tapKey(1, KEY_W)
  tapKey(1, KEY_D)
  tapKey(1, KEY_W)
  show("exFanKept", exchangeFanText(1))

  // Seat 3 must give up a card.
  loseInfluence(3)
  show("lose3", promptText(3))
  show("lose0", promptText(0))
  show("log", "${activityLog[4]} | ${activityLog[5]} | ${activityLog[6]} | ${activityLog[7]}")
}
