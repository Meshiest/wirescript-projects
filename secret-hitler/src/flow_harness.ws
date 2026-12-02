// Simulator harness for the whole-game flow programs (test_flow*.ws, each
// driven by its .script and checked against its .expected). The board's
// character ports cannot be fed by the simulator, so this harness stands in
// for the seats and the per-seat InputReaders: `/sit N` seats the caller's
// character through cacheSeat, the key commands feed main's readSeatInput a
// press on that axis, and every tick runs main's stepGame with the harness's
// occupancy. Everything past the InputReaders (edge checks, input queue,
// phase machine, deck, votes, powers, board refresh, HUD text) is main.ws
// itself.
//
// Commands: /sit N, /stand, /w, /a, /d (forward, left, right), /hud (draw the
// caller's HUD), /check (state summary), /rig (fixed roles), /deck (fixed
// draw pile), /fasc N (set the fascist track), /pres N (make seat N
// president and restart the nomination).

import "main"

var here: int = 0

mod seatOf(ctrl: controller) -> int {
  let uid = ctrl.GetUserId()
  var found: int = -1
  for i in 0..10 {
    if found < 0 && (here & (1 << i)) && ids[i] == uid { found = i }
  }
  return found
}

// One key press as main sees it: this tick's axes against a released last tick.
mod press(ctrl: controller, fwd: float, rgt: float) {
  let i = seatOf(ctrl)
  if i >= 0 { readSeatInput(i, fwd, rgt, 0.0, 0.0, here) }
}

on ChatCommand("sit") -> (ctrl, args) {
  let i = ParseInt(args)
  here = here | (1 << i)
  cacheSeat(i, ctrl.CharacterOf())
}

on ChatCommand("stand") -> (ctrl) {
  let i = seatOf(ctrl)
  if i >= 0 {
    here = here & ~(1 << i)
    ids[i] = ""
    names[i] = ""
  }
}

on ChatCommand("w") -> (ctrl) { press(ctrl, 1.0, 0.0) }
on ChatCommand("a") -> (ctrl) { press(ctrl, 0.0, -1.0) }
on ChatCommand("d") -> (ctrl) { press(ctrl, 0.0, 1.0) }

on ChatCommand("hud") -> (ctrl) {
  let i = seatOf(ctrl)
  if i >= 0 { drawSeatHud(i, ctrl.CharacterOf(), BitCount(here)) }
}

// Roles by seat (Hitler in seat 3, fascists in 2 and 6) and a known deck.
var rigRoles: int[] = [0, 0, 1, 2, 0, 0, 1, 0, 0, 0]
var rigDeck: int[] = [1, 1, 0, 1, 1, 0, 1, 1, 1, 0, 1, 1, 0, 1, 0, 1, 0]

on ChatCommand("rig") {
  for i in 0..10 {
    seatRole[i] = if (playingMask & (1 << i)) then rigRoles[i] else 0
  }
  buildIntel()
}

on ChatCommand("deck") {
  drawPile.clear()
  drawPile.append(rigDeck)
  boardDirty = true
}

on ChatCommand("fasc") -> (ctrl, args) {
  fascEnacted = ParseInt(args)
  boardDirty = true
}

// Also blanks the activity log, which holds the randomly drawn first
// president's line.
on ChatCommand("pres") -> (ctrl, args) {
  activityLog.fill("")
  presidentSeat = ParseInt(args)
  rotationSeat = presidentSeat
  beginNominate()
}

on ChatCommand("check") {
  BroadcastChatMessage("phase=${phase} n=${vPlayerCount} pres=${presidentSeat} chanc=${chancellorSeat} nom=${nomineeSeat} sel=${selTarget} hi=${selHi} arm=${wArm} lib=${libEnacted} fasc=${fascEnacted} tracker=${tracker} left=${votesLeft} voted=${votedMask} yes=${votedYesMask} ready=${readyMask} play=${playingMask} dead=${deadMask} inv=${investigatedMask} power=${execPower} picked=${execPicked} special=${specialNext} veto=${vetoBlocked} win=${winner} draw=${drawPile.length()} discard=${discardPile.length()} hand=${hand.join(",")} rolesum=${seatRole.sum()}")
  BroadcastChatMessage("board pres=${vIsPres} chanc=${vIsChanc} sel=${vIsSelecting} yes=${vVoteYes} no=${vVoteNo} ready=${vIsReady} aim=${vIsAim} hitler=${vIsHitler} libs=${vIsLiberal} fascs=${vIsFascist} dead=${vIsDead} play=${vIsPlaying} drawN=${vDraw} discardN=${vDiscard} tracker=${vTracker}")
  BroadcastChatMessage("log ${activityLog.join(" | ")}")
}

buffer ht: int = ht + 1
on ht {
  stepGame(BitCount(here), here)
}
