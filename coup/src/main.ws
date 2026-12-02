@fold

// The Coup board program: the seats wired to player0..player9, the outputs the
// board props read, and the per-tick host loop. The rules, state and HUD live
// in game.ws.
import "game"

// ---- Inputs (all @right per board layout) ----
// No start/reset ports: the game is driven entirely from the seats. On the
// six-seat board, player6..player9 are simply left unwired; an unwired
// character port reads 0, so those seats never enter hereMask.
@right in player0: character
@right in player1: character
@right in player2: character
@right in player3: character
@right in player4: character
@right in player5: character
@right in player6: character
@right in player7: character
@right in player8: character
@right in player9: character

// ---- Live occupancy (pure, never cached) ----
let seatedNow = player0 + player1 + player2 + player3 + player4
  + player5 + player6 + player7 + player8 + player9
let hereMask = player0 + player1 * 2 + player2 * 4 + player3 * 8
  + player4 * 16 + player5 * 32 + player6 * 64 + player7 * 128
  + player8 * 256 + player9 * 512

@left out p0: int = vP0.Value
@left out p1: int = vP1.Value
@left out p2: int = vP2.Value
@left out p3: int = vP3.Value
@left out p4: int = vP4.Value
@left out p5: int = vP5.Value
@left out p6: int = vP6.Value
@left out p7: int = vP7.Value
@left out p8: int = vP8.Value
@left out p9: int = vP9.Value
@left out turn: int = vTurn.Value
@left out aim: int = vAim.Value
@left out ready: int = vReady.Value
@left out selecting: int = vSelecting.Value
@left out discarding: int = vDiscarding.Value
@left out playing: int = vPlaying.Value
@left out block: int = vBlock.Value
@left out deckCount: int = vDeckCount.Value
@left out deckDukes: int = nDuke.Value
@left out deckAssassins: int = nAssassin.Value
@left out deckAmbassadors: int = nAmbassador.Value
@left out deckCaptains: int = nCaptain.Value
@left out deckContessas: int = nContessa.Value
// Not redundant with vSelecting/selectingMask: this is a distinct interface
// for the board prop, not a duplicate of the per-seat mask. The deck prop
// should visually look shorter whenever any cards are away from the deck in
// someone's selection fan (PH_LOSE, PH_EXCHANGE) -- a single bool driving a
// physical prop, separate from the int mask that drives per-seat displays.
@left out shortDeck: bool = selectingMask != 0

// ---- Per-seat input readers and last tick's values, for edge detection ----
let inp0 = InputReader(player0)
let inp1 = InputReader(player1)
let inp2 = InputReader(player2)
let inp3 = InputReader(player3)
let inp4 = InputReader(player4)
let inp5 = InputReader(player5)
let inp6 = InputReader(player6)
let inp7 = InputReader(player7)
let inp8 = InputReader(player8)
let inp9 = InputReader(player9)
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
buffer f4p: float = inp4.Forward
buffer r4p: float = inp4.Right
buffer j4p: bool = inp4.Up > 0
buffer f5p: float = inp5.Forward
buffer r5p: float = inp5.Right
buffer j5p: bool = inp5.Up > 0
buffer f6p: float = inp6.Forward
buffer r6p: float = inp6.Right
buffer j6p: bool = inp6.Up > 0
buffer f7p: float = inp7.Forward
buffer r7p: float = inp7.Right
buffer j7p: bool = inp7.Up > 0
buffer f8p: float = inp8.Forward
buffer r8p: float = inp8.Right
buffer j8p: bool = inp8.Up > 0
buffer f9p: float = inp9.Forward
buffer r9p: float = inp9.Right
buffer j9p: bool = inp9.Up > 0

buffer tick: int = tick + (seatedNow > 0)

on tick {
  // Sample the seats once, ahead of everything this tick runs.
  seatHere = hereMask
  seatCount = seatedNow
  // One-time grow to 10 slots (the fill value is irrelevant -- every slot is
  // overwritten unconditionally below on this same pass, so even on the very
  // first tick no index is read before it holds a live port value).
  if players.length() < 10 { players.resize(10, player0) }
  // Refresh straight from the live ports every tick -- never cached off an
  // enter/leave event, so a seated player is never left without a HUD.
  players[0] = player0
  players[1] = player1
  players[2] = player2
  players[3] = player3
  players[4] = player4
  players[5] = player5
  players[6] = player6
  players[7] = player7
  players[8] = player8
  players[9] = player9

  // Queue this tick's key edges, seat by seat.
  keyFwd = [inp0.Forward, inp1.Forward, inp2.Forward, inp3.Forward, inp4.Forward, inp5.Forward, inp6.Forward, inp7.Forward, inp8.Forward, inp9.Forward]
  keyRgt = [inp0.Right, inp1.Right, inp2.Right, inp3.Right, inp4.Right, inp5.Right, inp6.Right, inp7.Right, inp8.Right, inp9.Right]
  keyJmp = [inp0.Up > 0, inp1.Up > 0, inp2.Up > 0, inp3.Up > 0, inp4.Up > 0, inp5.Up > 0, inp6.Up > 0, inp7.Up > 0, inp8.Up > 0, inp9.Up > 0]
  prevFwd = [f0p, f1p, f2p, f3p, f4p, f5p, f6p, f7p, f8p, f9p]
  prevRgt = [r0p, r1p, r2p, r3p, r4p, r5p, r6p, r7p, r8p, r9p]
  prevJmp = [j0p, j1p, j2p, j3p, j4p, j5p, j6p, j7p, j8p, j9p]
  queueSeatKeys()

  // One seat's HUD is redrawn per tick, so each seat refreshes every 10 ticks.
  gameTick(tick % 10)
}
