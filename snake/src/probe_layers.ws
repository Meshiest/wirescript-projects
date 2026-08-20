// THROWAWAY - proves the graffiti Text Decals composite on one canvas, and
// gives you registration marks to physically align them. Delete once the wall
// is confirmed.
//
// EVERY layer - including the background - draws the SAME 32x32 border frame.
// When the decals are aligned the six frames coincide and you see one crisp
// rectangle; any decal that is mis-sized or mis-offset shows up immediately as
// a coloured fringe along the edges. Tune each decal's LineHeight / Kerning /
// Offset until the fringing disappears.
//
// Inside the frame each layer owns a different band of rows, so you can also
// tell WHICH layer is off, and confirm every layer renders at once:
//
//   rows 2-5    red      rows 14-17  green     row 26      fruit glyph row
//   rows 8-11   yellow   rows 20-23  blue
//
// The background is a SOLID 32x32 block field, so its own edges are the frame -
// it is the reference the other five borders should land exactly on top of.
//
// The borders exist ONLY in this probe. The game draws no border - its board
// wraps at the edges, so a frame would be a lie about where the play area ends.

// character runs
const BL1 = "█"
const BL2 = BL1 .. BL1
const BL4 = BL2 .. BL2
const BL8 = BL4 .. BL4
const BL16 = BL8 .. BL8
const BL32 = BL16 .. BL16

const SP1 = " "
const SP2 = SP1 .. SP1
const SP4 = SP2 .. SP2
const SP8 = SP4 .. SP4
const SP16 = SP8 .. SP8
const SP24 = SP16 .. SP8
const SP30 = SP16 .. SP8 .. SP4 .. SP2

// row kinds (every row is 32 columns + newline = 33 chars)
/// A fully solid row. Serves as the top/bottom border, as each layer's band,
/// and - repeated 32x - as the whole background field.
const EDGE = BL32 .. "\n"
/// Interior row: side borders only.
const EMP = BL1 .. SP30 .. BL1 .. "\n"
/// Interior row exercising every glyph the game uses, framed.
const GLYR = BL1 .. "·░▒▓█◆" .. SP24 .. BL1 .. "\n"

// row-run multiples
const E1 = EMP
const E2 = E1 .. E1
const E4 = E2 .. E2
const E8 = E4 .. E4
const E16 = E8 .. E8
const E7 = E4 .. E2 .. E1
const E13 = E8 .. E4 .. E1
const E19 = E16 .. E2 .. E1
const E25 = E16 .. E8 .. E1

const G2 = EDGE .. EDGE
const G4 = G2 .. G2
const G8 = G4 .. G4
const G16 = G8 .. G8
const G32 = G16 .. G16

// layers (1 + 30 interior + 1 = 32 rows each)
const LAY_RED = EDGE .. E1 .. G4 .. E25 .. EDGE
const LAY_YEL = EDGE .. E7 .. G4 .. E19 .. EDGE
const LAY_GRN = EDGE .. E13 .. G4 .. E13 .. EDGE
const LAY_BLU = EDGE .. E19 .. G4 .. E7 .. EDGE
const LAY_FRT = EDGE .. E25 .. GLYR .. E4 .. EDGE
const BG_GRID = G32

@right out bg: string = BG_GRID
@right out red: string = LAY_RED
@right out yellow: string = LAY_YEL
@right out green: string = LAY_GRN
@right out blue: string = LAY_BLU
@right out fruit: string = LAY_FRT
