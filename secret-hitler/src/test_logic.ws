// Simulator tests for the library logic (`wirescript test`): deck, tracker,
// eligibility and rotation sweeps, policy enactment wins, power board, HUD text.
// The sweeps compare against reference implementations written here and
// against checksums recorded from the shipped game, so any change in which
// seat a rotation or target picker lands on fails a test.

import {
  FASC_WIN, HITLER_ZONE, LIB_WIN, POL_FASC, POL_LIB, PW_EXECUTE, PW_INVESTIGATE, PW_NONE, PW_PEEK,
  PW_SPECIAL, R_FASC, R_HITLER, R_LIB, VETO_AT, fascistCount, liberalCount, powerAt, powerName,
} from "powers"
import {
  TGT_ANY, TGT_INVESTIGATE, TGT_NOMINEE, allowedTarget, isAlive, isChaos, nextAlive, nextTarget,
  trackerNext,
} from "gov"
import { deckDraw3, deckInit, deckReshuffleIfLow, deckTopCard } from "deck"
import { WIN_FASC, WIN_LIB, WIN_NONE, electionWinner, executionWinner, policyWinner } from "outcome"
import { cardFanText, policyText, roleText, sanitizeName } from "display"

// Seat sets the sweeps cover (bit i = seat i). One sweepTargets call is
// about 50k loop iterations, so each test runs one to stay under the
// per-tick loop invocation limit.
var playMasks: int[] = [1023, 341, 682, 31, 992, 529, 1, 0, 5, 768, 63]
var deadMasks: int[] = [0, 4, 240, 1023, 2, 513]
var invMasks: int[] = [0, 20, 1023]

var mism: int = 0
var sum: int = 0
var got: int = 0
var want: int = 0
var found: bool = false
var seen: int = 0

// Order-sensitive running checksum of the values a sweep produced.
mod mix(v: int) {
  sum = (sum * 31 + v + 7) % 1000000007
}

// -- Rotation --

@test mod next_alive_matches_reference() {
  mism = 0
  sum = 0
  seen = 0
  for p in playMasks {
    for d in deadMasks {
      for s in 0..10 {
        got = nextAlive(s, p, d)
        want = s
        found = false
        for k in 1..10 {
          let c = (s + k) % 10
          if !found && isAlive(c, p, d) {
            want = c
            found = true
          }
        }
        if got != want { mism += 1 }
        mix(got)
        seen += 1
      }
    }
  }
  testing.assertEq(seen, 660, "iterations")
  testing.assertEq(mism, 0, "nextAlive differs from the reference")
  testing.assertEq(sum, 799453459, "nextAlive checksum")
}

// -- Target picker: every mode, both directions, start -1..9 --

mod sweepTargets(mode: int, lastPres: int, lastChanc: int) {
  for p in playMasks {
    for d in deadMasks {
      for inv in invMasks {
        let alive = BitCount(p & ~d)
        let pres = if (p & 4) then 2 else 0
        for s in count(11, from = -1) {
          for dirIdx in 0..2 {
            let dir = dirIdx * 2 - 1
            got = nextTarget(s, dir, mode, pres, p, d, inv, lastPres, lastChanc, alive)
            want = -1
            found = false
            for k in 1..11 {
              let c = (s + dir * k + 10 * k) % 10
              if !found && allowedTarget(c, mode, pres, p, d, inv, lastPres, lastChanc, alive) {
                want = c
                found = true
              }
            }
            if got != want { mism += 1 }
            mix(got)
            seen += 1
          }
        }
      }
    }
  }
}

@test mod next_target_nominee_matches_reference() {
  mism = 0
  sum = 0
  seen = 0
  sweepTargets(TGT_NOMINEE, 4, 6)
  testing.assertEq(seen, 4356, "iterations")
  testing.assertEq(mism, 0, "nextTarget(NOMINEE) differs from the reference")
  testing.assertEq(sum, 337515146, "nextTarget(NOMINEE) checksum")
}

@test mod next_target_nominee_fresh_game_matches_reference() {
  mism = 0
  sum = 0
  seen = 0
  sweepTargets(TGT_NOMINEE, -1, -1)
  testing.assertEq(seen, 4356, "iterations")
  testing.assertEq(mism, 0, "nextTarget(NOMINEE) differs from the reference")
  testing.assertEq(sum, 703889791, "nextTarget(NOMINEE, no term limits) checksum")
}

@test mod next_target_investigate_matches_reference() {
  mism = 0
  sum = 0
  seen = 0
  sweepTargets(TGT_INVESTIGATE, 4, 6)
  testing.assertEq(seen, 4356, "iterations")
  testing.assertEq(mism, 0, "nextTarget(INVESTIGATE) differs from the reference")
  testing.assertEq(sum, 770181890, "nextTarget(INVESTIGATE) checksum")
}

@test mod next_target_any_matches_reference() {
  mism = 0
  sum = 0
  seen = 0
  sweepTargets(TGT_ANY, 0, 1)
  testing.assertEq(seen, 4356, "iterations")
  testing.assertEq(mism, 0, "nextTarget(ANY) differs from the reference")
  testing.assertEq(sum, 703889791, "nextTarget(ANY) checksum")
}

// -- Eligibility rules, spelled out --

@test fn term_limits() {
  let p = 1023 // ten seated
  // More than 5 alive: last president and last chancellor are both barred.
  testing.assert(!allowedTarget(4, TGT_NOMINEE, 0, p, 0, 0, 4, 6, 10), "lastPres barred at 10")
  testing.assert(!allowedTarget(6, TGT_NOMINEE, 0, p, 0, 0, 4, 6, 10), "lastChanc barred at 10")
  testing.assert(allowedTarget(5, TGT_NOMINEE, 0, p, 0, 0, 4, 6, 10), "others allowed")
  // 5 alive: only the last chancellor is barred.
  testing.assert(allowedTarget(4, TGT_NOMINEE, 0, p, 0, 0, 4, 6, 5), "lastPres allowed at 5")
  testing.assert(!allowedTarget(6, TGT_NOMINEE, 0, p, 0, 0, 4, 6, 5), "lastChanc barred at 5")
  // Term limits only bind nominations.
  testing.assert(allowedTarget(6, TGT_ANY, 0, p, 0, 0, 4, 6, 10), "ANY ignores term limits")
  testing.assert(allowedTarget(6, TGT_INVESTIGATE, 0, p, 0, 0, 4, 6, 10), "INVESTIGATE ignores term limits")
  // Nobody to pick: -1.
  testing.assertEq(nextTarget(0, 1, TGT_ANY, 0, 1, 0, 0, -1, -1, 1), -1)
}

// -- Election tracker --

@test fn tracker_counts_to_chaos() {
  testing.assertEq(trackerNext(0), 1)
  testing.assertEq(trackerNext(1), 2)
  testing.assertEq(trackerNext(2), 3)
  testing.assert(!isChaos(0))
  testing.assert(!isChaos(2))
  testing.assert(isChaos(3))
  testing.assert(isChaos(4))
}

// -- Deck --

var draw: int[]
var discard: int[]
var hand: int[]

@test mod deck_init_composition() {
  deckInit(draw, discard)
  testing.assertEq(draw.length(), 17)
  testing.assertEq(draw.sum(), 11, "fascist tiles")
  testing.assertEq(discard.length(), 0)
}

@test mod deck_draws_from_the_end() {
  draw.clear()
  draw.push(POL_LIB) draw.push(POL_FASC) draw.push(POL_FASC) draw.push(POL_LIB) draw.push(POL_FASC)
  deckDraw3(draw, hand)
  testing.assertEq(hand.length(), 3)
  testing.assertEq(hand[0], POL_FASC, "hand[0] is the top tile")
  testing.assertEq(hand[1], POL_LIB)
  testing.assertEq(hand[2], POL_FASC)
  testing.assertEq(draw.length(), 2)
  testing.assertEq(deckTopCard(draw), POL_FASC)
  testing.assertEq(draw.length(), 1)
  testing.assertEq(draw[0], POL_LIB)
}

@test mod deck_reshuffle_threshold() {
  draw.clear()
  discard.clear()
  draw.push(POL_LIB) draw.push(POL_LIB) draw.push(POL_LIB)
  discard.push(POL_FASC) discard.push(POL_FASC)
  deckReshuffleIfLow(draw, discard)
  testing.assertEq(draw.length(), 3, "3 left: no reshuffle")
  testing.assertEq(discard.length(), 2)
  let top = draw.pop()
  testing.assertEq(top, POL_LIB)
  deckReshuffleIfLow(draw, discard)
  testing.assertEq(draw.length(), 4, "2 left: discard merged")
  testing.assertEq(discard.length(), 0)
  testing.assertEq(draw.sum(), 2, "merged fascist tiles")
}

// -- Policy enactment wins --

@test fn win_conditions() {
  testing.assertEq(policyWinner(LIB_WIN - 1, FASC_WIN - 1), WIN_NONE)
  testing.assertEq(policyWinner(LIB_WIN, 0), WIN_LIB)
  testing.assertEq(policyWinner(0, FASC_WIN), WIN_FASC)
  testing.assertEq(policyWinner(LIB_WIN, FASC_WIN), WIN_LIB, "liberal track checked first")
  testing.assertEq(electionWinner(HITLER_ZONE - 1, R_HITLER), WIN_NONE)
  testing.assertEq(electionWinner(HITLER_ZONE, R_HITLER), WIN_FASC)
  testing.assertEq(electionWinner(HITLER_ZONE, R_FASC), WIN_NONE)
  testing.assertEq(executionWinner(R_HITLER), WIN_LIB)
  testing.assertEq(executionWinner(R_LIB), WIN_NONE)
}

// -- Executive powers board --

@test mod power_board_table() {
  sum = 0
  for pc in 5..11 {
    for slot in 1..7 {
      mix(powerAt(pc, slot))
    }
  }
  testing.assertEq(sum, 419707118, "powerAt checksum")
  testing.assertEq(powerAt(5, 3), PW_PEEK)
  testing.assertEq(powerAt(7, 2), PW_INVESTIGATE)
  testing.assertEq(powerAt(9, 1), PW_INVESTIGATE)
  testing.assertEq(powerAt(8, 3), PW_SPECIAL)
  testing.assertEq(powerAt(10, 5), PW_EXECUTE)
  testing.assertEq(VETO_AT, 5)
}

@test fn role_counts() {
  testing.assertEq(fascistCount(5) + liberalCount(5), 4)
  testing.assertEq(fascistCount(10) + liberalCount(10), 9)
  testing.assertEq(fascistCount(8), 2)
}

@test fn power_names() {
  testing.assertEq(powerName(PW_INVESTIGATE), "Investigate Loyalty")
  testing.assertEq(powerName(PW_SPECIAL), "Call Special Election")
  testing.assertEq(powerName(PW_PEEK), "Policy Peek")
  testing.assertEq(powerName(PW_EXECUTE), "Execution")
  testing.assertEq(powerName(PW_NONE), "None")
}

// -- HUD text --

@test fn hud_text() {
  testing.assertEq(sanitizeName("a;b<c"), "a&scl;b&lt;c")
  testing.assertEq(policyText(POL_LIB), '<color="68f"><b>LIBERAL</></>')
  testing.assertEq(policyText(POL_FASC), '<color="f66"><b>FASCIST</></>')
  testing.assertEq(roleText(R_HITLER), '<color="f00"><b>HITLER</></>')
}

@test mod card_fan_text() {
  hand.clear()
  hand.push(POL_FASC) hand.push(POL_LIB) hand.push(POL_FASC)
  let f = policyText(POL_FASC)
  let l = policyText(POL_LIB)
  testing.assertEq(cardFanText(hand, 3, 1), "  ${f}   [ ${l} ]   ${f}  ")
  hand.pop()
  testing.assertEq(cardFanText(hand, 2, -1), "  ${f}     ${l}   ")
}
