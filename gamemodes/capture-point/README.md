# Capture Point

**Play it**: [805-c65-b5f](https://brickadia.com/gallery/805-c65-b5f)

<img src="https://user-content.brickadia.com/9c20ddc3-8399-4b57-9ad7-6e3b513b29c4" height="200">

A control-point / King-of-the-Hill objective circuit written in
[Wirescript](https://wirescript.brickadia.dev/) for [Brickadia](https://brickadia.com/).
A single microchip watches a zone, tallies the **red** vs **blue** players standing on it,
and captures the point for whichever team holds the majority - driving live status text
and a set of outputs you can wire into your own gamemode.

## What it does

- **Contested capture** - every 0.25s the majority team gains capture progress
  proportional to its lead; an even split makes no progress, and an empty point decays
  back toward neutral. A point already held only flips once the other team out-captures it.
- **Live display** - emits a ready-to-show `status` string of three rich-text bars: the
  point name in the holder's colour, the capture-progress bar, and a red/blue occupancy
  bar (`<icon>` + `<color>` markup).
- **Wireable outputs** - `captured`, `pointTeam` / `pointColor`, `capturing`,
  `captureProgress`, `pointProgress`, and `numOnRed` / `numOnBlue` for scoring, doors,
  effects, or a round timer.
- **Round reset** - clears the held team and capture amount on `RoundStart`.

## Ports

| Direction | Port | Purpose |
|-----------|------|---------|
| in (`@left`) | `pointZone: zone` | the capture zone (a Zone brick) |
| in (`@left`) | `pointName: string` | label shown above the bars |
| out (`@right`) | `status: string` | rendered point / capture / occupancy display text |
| out (`@right`) | `captured: bool` | is the point currently held |
| out (`@right`) | `pointTeam` / `pointColor` | holding team name / hex colour |
| out (`@right`) | `capturing: bool`, `captureProgress` | mid-capture state (0-1) |
| out (`@right`) | `pointProgress` | red share of players on point (0-1) |
| out (`@right`) | `numOnRed` / `numOnBlue` | live occupancy counts |

Teams are counted by the `"red"` / `"blue"` zone tags, so tag your team players
accordingly.

## Building

Compile `src/capture_point.ws` with the
[Wirescript compiler](https://github.com/Meshiest/wirescript) and load the resulting
`.brz` in Brickadia - or load the share code above directly.
