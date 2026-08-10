# Wirescript Projects

A collection of projects built in [Wirescript](https://wirescript.brickadia.dev/), a
language that compiles to [Brickadia](https://brickadia.com/) logic gates.

Each project is a directory of `.ws` source that compiles to a `.brz` you load in
Brickadia. Compiled artifacts (`*.brz`, `*.brdb`) are gitignored - build them yourself
with the Wirescript compiler.

## Projects

- **[Secret Hitler](secret-hitler/)**: a complete implementation of the social-deduction
  game, driving a physical board for 5–10 players.
- **[Coup](coup/)**: a complete implementation of the bluffing card game, driving a
  physical board for 3–10 players.
- **[Skyjo](skyjo/)**: a complete implementation of the card game, driving a physical
  board for 2–8 players.
- **[Codenames](codenames/)**: a complete implementation of the word game, driving a
  physical 5x5 board for 2–8 players.

## Gamemodes

- **[Capture Point](gamemodes/capture-point/)**: a control-point / King-of-the-Hill
  objective — one microchip captures a zone for the majority team and drives live status
  text plus wireable outputs. Share code `805-c65-b5f`.

## Wirescript

- **Sandbox / SDK** - https://wirescript.brickadia.dev/
- **Source** - https://github.com/Meshiest/wirescript
