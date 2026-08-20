# Snake

**Play it**: [n5m-h27-d9h](https://brickadia.com/gallery/n5m-h27-d9h)

<img src="https://user-content.brickadia.com/f9d54ff3-2fc7-4d81-8cf4-2a463de54901" height="200"> <img src="./screenshots/solo.png" height="200"> <img src="./screenshots/3player.png" height="200">

Four-player drop-in Snake written in
[Wirescript](https://wirescript.brickadia.dev/) for
[Brickadia](https://brickadia.com/). The compiled microchip drives a wall of
layered text decals and runs the whole game for **1-4 players**.

## What it does

- **Drop in, drop out** - Sit down and a spawn marker fades in over about two
  seconds before your snake materialises. Stand up and it dissolves tail-first.
  No lobby, no ready state, no waiting for a round.
- **Wrap-around board** - 32x32 with no walls. Every edge wraps, so the only way
  to die is driving a head into a snake body, yours or anyone else's.
- **Head-on collisions** - Two snakes moving into the same cell in the same tick
  both die. No seat wins by virtue of being resolved first.
- **Fruit that scales** - Exactly one fruit per non-empty seat, and any snake can
  eat any fruit.
- **Kill tracking** - A kill counts only for driving into *another* snake's body.
  Running into your own is a suicide, a head-on scores nobody, and you get no
  credit for a kill you did not survive.
- **Automatic respawn** - Dying resets that seat's score and starts the spawn fade
  again, using the same path as first joining.

## Controls

**W / A / S / D** steer in board space - up always moves toward the top of the
display, regardless of which way the seat faces. Steering is absolute, not
relative to the snake's heading, and reversing into your own neck is ignored.

A **held** key keeps steering. Only the newest press is re-asserted, so holding D
and tapping W sends you up and leaves you there rather than snapping back.

The snake turns **at most once per tick**. Presses queue two deep and drain one
per tick, so a fast double-tap resolves as two turns on consecutive ticks. Heading
right and tapping W then A gives you up, then left - not an instant 180 into your
own neck.

## Physical build

A flat brick canvas with a 1:1 aspect, and six `Component_TextDisplay` decals
projecting onto that same rect - one per colour layer. The decal bricks must not
overlap each other: overlapping bricks are silently dropped at load, which shows
up as orphaned components and dangling wires rather than as an error. A seventh
decal below the board carries the scoreboard, which needs room for **three
lines**.

| GraffitiLayer | Content | Colour | Output |
|---|---|---|---|
| 0 | background field | dim grey | `bg` |
| 1 | red snake | red | `red` |
| 2 | yellow snake | yellow | `yellow` |
| 3 | green snake | green | `green` |
| 4 | blue snake | blue | `blue` |
| 5 | fruit | white | `fruit` |
| - | scoreboard, below the board | white | `scores` |

Shared decal settings: `Font` `$BrickFontDescriptor/IosevkaTerm`, `Billboard` on,
`Anchor` `(0, 0)`, `bOverrideColor` true, and `LineHeight` / `Kerning` from
`TextFit(width, height, 32.0, 32.0)`.

For a square canvas the formula reduces to `lineHeight = cell` and
`kerning = 0.5 * cell`. A 320x320 canvas gives `LineHeight` 10.0 and `Kerning`
5.0.

## Wiring

Nine inputs: `sit0`-`sit3` from each seat's `bIsOccupied`, `pl0`-`pl3` from each
seat's `SittingCharacter`, and an optional `reset` exec.

Seven string outputs for the decals, plus four exec pulses on the bottom edge for
sound: `entered` (a player took a seat, once per sit rather than per respawn),
`spawned` (a snake became playable), `killed` (a collision death, not a player
leaving) and `ate`. Each fires once per occurrence, so two snakes dying on the
same tick pulse `killed` twice.

## Glyphs

| Glyph | Meaning |
|---|---|
| `█` background | empty cell, the background showing through |
| `▓` | snake body |
| `█` | snake head |
| `◆` | fruit |
| `·` `░` `▒` `▓` | spawn-marker fade ramp, in the seat's own colour |

## Building

```bash
just check  src/main.ws
just compile src/main.ws
```

`src/test_lib.ws` is a self-checking harness: compile it, paste it into a grid,
and it prints a pass count to chat.

`src/probe_layers.ws` is a throwaway alignment aid. Every layer draws the same
border frame plus its own band of rows, so misaligned decals show up as colour
fringing along an edge and a missing layer shows up as a missing row. Use it to
calibrate the wall before loading the game, then delete it.

## Idling

An empty board costs nothing. The Clock's `enabled` input is wired to a running
"is there anything left to do" flag, so once the last seat empties the tick keeps
going only until the last snake has dissolved and its fruit has been dropped -
then it stops pulsing entirely. It re-arms the moment anyone sits down.
