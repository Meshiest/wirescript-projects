// Test: a whole game flow in the simulator. Four players sit in seats 0-3,
// test_flow.script presses their keys, and the game runs exactly as the board
// runs it: the seats and keys are sampled, key edges are queued, then
// gameTick. Every HUD change prints as `[player text N]`, so
// test_flow.expected is the transcript of lobby, deal, turns, a challenge and
// a coup.

import "game"

@seat in s0
@seat in s1
@seat in s2
@seat in s3

let hereNow = s0.occupied + s1.occupied * 2 + s2.occupied * 4 + s3.occupied * 8
let seatedHere = s0.occupied + s1.occupied + s2.occupied + s3.occupied

let inp0 = InputReader(s0.character)
let inp1 = InputReader(s1.character)
let inp2 = InputReader(s2.character)
let inp3 = InputReader(s3.character)
buffer f0p: float = inp0.Forward
buffer r0p: float = inp0.Right
buffer j0p: bool = inp0.Up > 0
buffer f1p: float = inp1.Forward
buffer r1p: float = inp1.Right
buffer j1p: bool = inp1.Up > 0
buffer f2p: float = inp2.Forward
buffer r2p: float = inp2.Right
buffer j2p: bool = inp2.Up > 0
buffer f3p: float = inp3.Forward
buffer r3p: float = inp3.Right
buffer j3p: bool = inp3.Up > 0

buffer tick: int = tick + (seatedHere > 0)

// The board-facing state, printed whenever the published board changes.
let boardLine = "board turn=${vTurn} playing=${vPlaying} deck=${vDeckCount} p0=${vP0} p1=${vP1} p2=${vP2} p3=${vP3}"

on tick {
  seatHere = hereNow
  seatCount = seatedHere
  if players.length() < 10 { players.resize(10, s0.character) }
  players[0] = s0.character
  players[1] = s1.character
  players[2] = s2.character
  players[3] = s3.character
  keyFwd = [inp0.Forward, inp1.Forward, inp2.Forward, inp3.Forward, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
  keyRgt = [inp0.Right, inp1.Right, inp2.Right, inp3.Right, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
  keyJmp = [inp0.Up > 0, inp1.Up > 0, inp2.Up > 0, inp3.Up > 0, false, false, false, false, false, false]
  prevFwd = [f0p, f1p, f2p, f3p, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
  prevRgt = [r0p, r1p, r2p, r3p, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
  prevJmp = [j0p, j1p, j2p, j3p, false, false, false, false, false, false]
  queueSeatKeys()
  gameTick(tick % 10)
}

on Change(boardLine) {
  BroadcastChatMessage(boardLine)
}
