// Secret Hitler - eligibility, rotation, election tracker. Pure logic over seat
// bitmasks (bit i = seat i). Tested by test_gov.ws, test_tracker.ws and
// test_logic.ws.

// -- Target-picker modes --
let TGT_NOMINEE = 0     // chancellor nomination (term limits apply)
let TGT_INVESTIGATE = 1 // investigate loyalty (once per player per game)
let TGT_ANY = 2         // special election / execution (any other living player)

// Playing and not dead.
mod isAlive(seat: int, playing: int, dead: int) -> bool {
  let bit = 1 << seat
  return (playing & bit) && (dead & bit) == 0
}

// Is `seat` a legal pick for `mode`? Common bars: empty seat, dead, the sitting
// president (self). Term limits (TGT_NOMINEE): the last ELECTED chancellor is
// always barred; the last elected president is barred only while >5 are alive.
mod allowedTarget(seat: int, mode: int, presSeat: int, playing: int, dead: int, investigated: int, lastPres: int, lastChanc: int, aliveCount: int) -> bool {
  let alive = isAlive(seat, playing, dead)
  let notSelf = seat != presSeat
  let termOk = mode != TGT_NOMINEE || (seat != lastChanc && (aliveCount <= 5 || seat != lastPres))
  let notInvestigated = mode != TGT_INVESTIGATE || (investigated & (1 << seat)) == 0
  return alive && notSelf && termOk && notInvestigated
}

// First seat not in `barred` (bit i = seat i), probing start+dir,
// start+2*dir, ... and `start` itself last, wrapping at 10. -1 if every seat
// is barred. Pure parameters, so it is safe in a spawned prefab too.
fn firstOpenSeat(start: int, dir: int, barred: int) -> int {
  var pick: int = -1
  for k in 1..11 {
    let s = (start + dir * k + 10 * k) % 10
    if (barred & (1 << s)) == 0 {
      pick = s
      break
    }
  }
  return pick
}

// Next playing, living seat clockwise (ascending index, wrap at 10); returns
// `start` if no other living seat exists.
mod nextAlive(start: int, playing: int, dead: int) -> int {
  let next = firstOpenSeat(start, 1, ~playing | dead)
  return if next < 0 then start else next
}

// The seats allowedTarget rejects for `mode`, as a mask (bit i = seat i).
mod barredSeats(mode: int, presSeat: int, playing: int, dead: int, investigated: int, lastPres: int, lastChanc: int, aliveCount: int) -> int {
  let selfBit = if presSeat >= 0 then 1 << presSeat else 0
  let chanc = if lastChanc >= 0 then 1 << lastChanc else 0
  let pres = if lastPres >= 0 && aliveCount > 5 then 1 << lastPres else 0
  let term = if mode == TGT_NOMINEE then chanc | pres else 0
  let inv = if mode == TGT_INVESTIGATE then investigated else 0
  return ~playing | dead | selfBit | term | inv
}

// Next allowed seat from `start` in direction `dir` (+1 or -1), wrapping; -1 if
// no seat is allowed. `start` itself is probed last so a lone valid pick stays
// reachable.
mod nextTarget(start: int, dir: int, mode: int, presSeat: int, playing: int, dead: int, investigated: int, lastPres: int, lastChanc: int, aliveCount: int) -> int {
  return firstOpenSeat(start, dir, barredSeats(mode, presSeat, playing, dead, investigated, lastPres, lastChanc, aliveCount))
}

// -- Election tracker --
// Advances on every failed election (majority nein or tie) and every agreed
// veto. At 3 the country is thrown into chaos: enact the top policy, ignore
// its power, reset the tracker, forget term limits (main.ws owns those effects).
mod trackerNext(t: int) -> int {
  return t + 1
}

mod isChaos(t: int) -> bool {
  return t >= 3
}
