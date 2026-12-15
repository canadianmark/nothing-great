# Construction rules and dimension formulas

Symbols: `T` = actual material thickness, `Tb` = back thickness, `IW/IH/ID` = interior width, height,
depth, `OW/OH/OD` = exterior. Use the measured thickness, not the nominal one.

## Default choices (state them as assumptions)

- Joint depth into a panel: `T/2` for rabbets and dados in plywood (3/8 in in 3/4 in ply). Never more
  than `T/2`; `T/3` is fine for heavy 3/4 in parts that need strength left in the panel.
- Rabbet or dado width = thickness of the mating part. Add 0.005-0.01 in clearance only if the user
  wants a slip fit for glue; CNC rabbets in plywood usually fit snug at exact width.
- Case backs sit in a rabbet on the back edge of every carcass part, rabbet width `Tb`, depth `T/2`
  (or 3/8 in max). Thin backs (1/4 in) can go in a groove 3/8-1/2 in in from the back edge instead.
- Sides run full height; top and bottom are captured in end rabbets (box/case work) or dados (bookcases
  where the top sits below the side tops).
- Doors: full overlay unless the user says inset. Overlay door = exterior size of the face it covers
  minus reveal (0 for a single door on a small case; 1/8 in gap between pairs of doors). Inset door =
  opening minus 1/16 in per side (1/8 in total).
- Shelves in dados: length = IW + 2 x dado depth. Adjustable shelves: IW - 1/16 in, with 5 mm (0.197 in)
  shelf-pin holes 3/8 in deep on 32 mm (1.26 in) centres, 1.5-2 in in from the front and back edges.

## Case with end rabbets and a rabbeted back (the dart board case pattern)

Sides capture top and bottom in end rabbets `T` wide x `d` deep (d = T/2). All four parts carry a back
rabbet `Tb` wide x `d` deep on their inside face.

| part | qty | length | width | features (inside face up) |
|---|---|---|---|---|
| Side | 2 | `IH + 2T` | `ID + Tb` | rabbet x_min & x_max: `T` x `d`; rabbet y_max: `Tb` x `d` |
| Top/Bottom | 2 | `IW + 2d` | `ID + Tb` | rabbet y_max: `Tb` x `d` |
| Back | 1 | `IW + 2d` | `IH + 2d` | - |
| Overlay door | 1 | `IW + 2T` | `IH + 2T` | - |

Check: OW = (IW + 2d) + 2(T - d) = IW + 2T. OH = IH + 2T. OD = ID + Tb.
Worked example (IW = IH = 24, ID = 4, T = Tb = 0.75, d = 0.375): sides 25.5 x 4.75, top/bottom
24.75 x 4.75, back 24.75 x 24.75, door 25.5 x 25.5. With measured T = Tb = 0.69 (d = 0.345): sides
25.38 x 4.69, top/bottom 24.69 x 4.69, back 24.69 x 24.69, door 25.38 x 25.38.

## Bookcase with dadoed shelves

Sides full height `H`. Top and fixed shelves in dados `T` wide x `d` deep, located by the top edge of the
dado at the shelf's top surface. Shelf length = `OW - 2T + 2d`. Bottom shelf usually sits above a toe
kick or base: put its dado at the kick height. A back in a rabbet as above, or a 1/4 in back in a groove.

## Drawer / box

Front and back between the sides, in rabbets on the side ends (`T` x `T/2`). Bottom 1/4 in in a groove
`0.25` wide x `T/2` deep, 1/2 in up from the bottom edge on all four parts; bottom size = inside length
and width + 2 x groove depth - 1/16 in.

## Grain and nesting

Grain follows the longest visible dimension: vertical on sides and doors, horizontal on tops, shelves and
drawer fronts. Backs and hidden parts can be `"grain": "any"` so they nest freely.

## Hardware notes to include in assembly steps

- Overlay door hinges: piano hinge, butt hinges, or 35 mm cup hinges (cup bore = blind `hole`
  of 1.378 in diameter, 0.5 in deep, centre 0.875 in (22.5 mm) from the door edge; cup bores only make
  sense in 3/4 in doors).
- Screws or pins go through the face of the capturing part into the captured part's edge; pre-drill.
- Square the case by diagonals before fixing the back.
