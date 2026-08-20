# Wirescript Projects

A collection of projects built in [Wirescript](https://wirescript.brickadia.dev/), a
language that compiles to [Brickadia](https://brickadia.com/) logic gates.

Each project is a directory of `.ws` source that compiles to a `.brz` you load in
Brickadia. Compiled artifacts (`*.brz`, `*.brdb`) are gitignored - build them yourself
with the Wirescript compiler.

## Projects

- **[Secret Hitler](secret-hitler/)**: a complete implementation of the social-deduction
  game, driving a physical board for 5-10 players.
- **[Coup](coup/)**: a complete implementation of the bluffing card game, driving a
  physical board for 3-10 players.
- **[Skyjo](skyjo/)**: a complete implementation of the card game, driving a physical
  board for 2-8 players.
- **[Codenames](codenames/)**: a complete implementation of the word game, driving a
  physical 5x5 board for 2-8 players.
- **[Bombcadia](bombcadia/)**: four-player round-based Bomberman with eight levels,
  power-ups and sudden death. Two builds from one engine - a text-decal board
  ([453-h3p-x98](https://brickadia.com/gallery/453-h3p-x98)) and a physical brick
  board with slider-mounted players
  ([v61-w3q-m33](https://brickadia.com/gallery/v61-w3q-m33)).
- **[Snake](snake/)**: four-player drop-in Snake on a wrap-around 32x32 board,
  rendered to six overlaid text decals.
  [Play it](https://brickadia.com/gallery/n5m-h27-d9h).

## Gamemodes

- **[Capture Point](gamemodes/capture-point/)**: a control-point / King-of-the-Hill
  objective - one microchip captures a zone for the majority team and drives live status
  text plus wireable outputs. [Play it](https://brickadia.com/gallery/805-c65-b5f).

## Wirescript

- **Sandbox / SDK** - https://wirescript.brickadia.dev/
- **Source** - https://github.com/Meshiest/wirescript
