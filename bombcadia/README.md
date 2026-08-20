# Bombcadia

**Play it**: [453-h3p-x98](https://brickadia.com/gallery/453-h3p-x98) (text-decal
board) or [v61-w3q-m33](https://brickadia.com/gallery/v61-w3q-m33) (physical brick
board)

<img src="https://user-content.brickadia.com/94485591-30b8-499b-9b42-50fc56e39a7c" height="200"> <img src="https://user-content.brickadia.com/221bba3f-c369-446a-b425-1abc13fea3e5" height="200"> <img src="./screenshots/ascii.png" height="200"> <img src="./screenshots/physical.png" height="200">

A four-player round-based Bomberman written in
[Wirescript](https://wirescript.brickadia.dev/) for
[Brickadia](https://brickadia.com/). Two chips share one game: one renders to a
wall of layered text decals, the other drives real bricks and slider-mounted
player tokens.

## What it does

- **Ready-up lobby** - Sit down and the banner names your seat. Press **space** to
  ready up; the round starts only when every occupied seat is ready, so nobody
  gets locked out of a game that began while they were sitting down.
- **Eight levels** - The board is a 15x13 arena that rebuilds on the next level in
  the rotation each round: a classic lattice, an open arena, a corridor cross, a
  dense cage, a diamond, sparse pillars, tight corridors, and a walled fortress.
  Soft blocks are seeded fresh every round.
- **Bombs and chains** - **Space** drops a bomb with a 2.5 second fuse. Blasts
  travel until they hit a wall, and destroy the first soft block in each
  direction. A bomb caught in a blast detonates on the next tick, so a chain
  cascades rather than resolving instantly.
- **Power-ups** - Destroyed soft blocks reveal bomb-up (more simultaneous bombs),
  fire-up (longer blast) and speed-up (faster movement).
- **Sudden death** - After 90 seconds the arena walls itself in from the outside,
  spiralling inward one cell at a time and crushing whatever is standing there.
  Two survivors cannot stalemate.
- **Round scoring** - Last player standing wins the round; a blast that kills
  everyone left is a draw and scores nobody. Wins tally across the session.

## Two builds, one game

| | `src/main.ws` | `src/main_physical.ws` |
|---|---|---|
| Renders to | ten layered text decals | real bricks |
| Board output | one string per colour layer | `grid` / `upgrades` / `bombs` arrays |
| Players | glyphs spliced into the layer strings | X / Y / yaw per seat, for sliders and servos |
| Refresh | continuous, via the decal `Text` ports | a `tick` exec pulse to drain on |

Both compile from the same `src/lib.ws` and play identically. Pick whichever
matches what you want to build.

### Text-decal build

<img src="./screenshots/ascii.png" height="220">

Ten `Component_TextDisplay` decals projecting onto one canvas rect, on
`GraffitiLayer` 0 through 9, plus an eleventh below for the banner. The grid is
15x13 characters, so use `TextFit(width, height, 15.0, 13.0)` for `LineHeight`
and `Kerning`. The banner decal renders **two lines** in the lobby, so give it
vertical room or the ready prompt clips.

| Layer | Content | Colour |
|---|---|---|
| 0 | floor field | very dark slate |
| 1 | hard blocks, including sudden-death blocks | light grey |
| 2 | soft blocks | warm brown |
| 3 | loose power-ups | bright cyan |
| 4 | bombs | white |
| 5 | flames | bright orange |
| 6-9 | players | red / yellow / green / blue |

Bombs are white rather than the traditional black because black on a dark floor
is invisible. Colour carries the contrast throughout: floor, hard blocks and
flames all use the same full block and are told apart only by their layer colour.

### Physical brick build

<img src="./screenshots/physical.png" height="220">

Publishes the board as arrays instead of strings. All of them index the same
15x13 grid, `c = y*15 + x`, wall ring included.

| Output | Type | Meaning |
|---|---|---|
| `grid` | `int[]` | 0 floor, 1 wall, 2 soft block, 3 on fire |
| `upgrades` | `int[]` | 0 none, 1 bomb-up, 2 fire-up, 3 speed-up |
| `bombs` | `bool[]` | a live bomb sits on this cell |
| `banner` | `string` | the status line |
| `plNX`, `plNY` | `float` | token position in cells, same grid coordinates |
| `plNYaw` | `float` | degrees, for a servo |
| `plNMoveTicks` | `int` | ticks to cross one cell, so **higher is slower** |
| `plNShown`, `plNDead` | `bool` | alive on the board / killed with a body left |
| `tick` | `exec` | fires once per tick, after everything above has settled |

Drain on `tick` rather than polling: it fires last in the tick, so reading the
arrays on that pulse cannot catch the board mid-update. One cell is 1.0, with no
world scaling baked in - multiply by your own brick spacing.

## Controls

**W / A / S / D** to walk. Held keys keep walking, and a quick tap still
registers. **Space** drops a bomb, and doubles as the ready toggle in the lobby.

You can walk off a bomb you just dropped, but not back onto it.

## Wiring

Nine inputs on both builds: `sit0`-`sit3` from each seat's `bIsOccupied`,
`pl0`-`pl3` from each seat's `SittingCharacter`, and an optional `reset` exec.

Eight exec pulses on the top edge for sound: `placed`, `boom`, `broke`, `pickup`,
`died`, `roundStart`, `roundWin`, `sudden`. Each fires once per occurrence, so a
blast that destroys four soft blocks pulses `broke` four times and a chain pulses
`boom` once per link. Any of them can be left unwired.

## Building

```bash
just check  src/main.ws          # or main_physical.ws
just compile src/main.ws
```

`src/test_lib.ws` is a self-checking harness: compile it, paste it into a grid,
and it prints a pass count to chat. It asserts the index math, the glyph widths,
and that every level template is well formed.

`scripts/check_levels.mjs` validates the level templates on the host - dimensions,
a sealed wall ring, clear spawn pockets, and that every spawn can reach every
other. Run it after editing a level.

## Adding a level

A level is a const string in `src/lib.ws`, one character per cell, laid out as
thirteen row literals so the template is a picture of the level:

```
const LVL_CLASSIC = "███████████████\n"
  .. "█  ▓▓▓▓▓▓▓▓▓  █\n"
  .. "█ █▓█▓█▓█▓█▓█ █\n"
```

`█` is hard block, `▓` a soft-block candidate, and a space is always-floor. Copy
an existing template, edit the picture, bump `LEVEL_COUNT`, add a branch to
`levelAt`, and run `node scripts/check_levels.mjs`. The validator catches a
walled-off pocket, which is invisible by eye and leaves part of the map
unreachable.

## Tuning

Everything is a single constant at the top of `src/lib.ws`: tick rate, move
speed, fuse length, blast range, soft-block density, sudden-death timing, and
`MIN_PLAYERS` (set to 1 for solo practice, 2 for real play).
