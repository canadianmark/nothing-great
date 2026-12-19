# Hall Tree 40x80x20 - cut list and setup sheet

Hall tree with bench, coat-hook back and two basket cubbies. 3/4 MDF at 0.752 in, back 3/8 MDF at 0.392 in. Blind dados 0.759 x 0.375, stopped 0.5 in from the front edge; captured panels carry a 0.375 x 0.625 front-corner notch. Back sits in a full-length 0.399 x 0.375 rabbet. Depths follow the golden ratio (20 / 12.36 / 7.64). Machined face of each side is its INSIDE face. Roundovers done by hand after cutting; oak seat by the maker.

## Parts

| Part | Qty | Length (in) | Width (in) | Material | Features (machined face up) |
|---|---|---|---|---|---|
| Side L | 1 | 79.248 | 20.000 | 3/4 in MDF (0.752 actual) | rabbet y_max 0.399w x 0.375d; pocket 17.125x0.759 at (0,0.392) 0.375d; pocket 0.759x18.849 at (3.9397,1.151) 0.375d; pocket 0.759x4.524 at (16.241,15.476) 0.375d; pocket 4.25x1.158 at (12.116,18.842) 0.375d; pocket 0.759x11.8607 at (69.237,8.1393) 0.375d; pocket 0.759x11.8607 at (78.489,8.1393) 0.375d |
| Side R | 1 | 79.248 | 20.000 | 3/4 in MDF (0.752 actual) | rabbet y_max 0.399w x 0.375d; pocket 17.125x0.759 at (62.123,0.392) 0.375d; pocket 0.759x18.849 at (74.5493,1.151) 0.375d; pocket 0.759x4.524 at (62.248,15.476) 0.375d; pocket 4.25x1.158 at (62.882,18.842) 0.375d; pocket 0.759x11.8607 at (9.252,8.1393) 0.375d; pocket 0.759x11.8607 at (0.0,8.1393) 0.375d |
| Bench Front (fake drawers) | 1 | 39.246 | 17.000 | 3/4 in MDF (0.752 actual) | pocket 15.372x8.8013 at (2.125,6.4487) 0.25d; pocket 15.372x8.8013 at (21.749,6.4487) 0.25d; pocket 0.25x12.3013 at (19.498,4.6987) 0.125d |
| Bench Floor | 1 | 39.246 | 18.332 | 3/4 in MDF (0.752 actual) | - |
| Seat Hinge Strip | 1 | 39.246 | 4.000 | 3/4 in MDF (0.752 actual) | - |
| Lower Nailer | 1 | 39.246 | 4.000 | 3/4 in MDF (0.752 actual) | - |
| Cubby Shelf / Top | 2 | 39.246 | 11.962 | 3/4 in MDF (0.752 actual) | pocket 0.759x11.4617 at (19.2435,0.5) 0.375d |
| Cubby Divider | 1 | 9.243 | 11.962 | 3/4 in MDF (0.752 actual) | - |
| Cap | 1 | 41.000 | 12.861 | 3/4 in MDF (0.752 actual) | - |
| Bracket | 2 | 4.721 | 7.639 | 3/4 in MDF (0.752 actual) | - |
| Baseboard Front | 1 | 41.504 | 4.699 | 3/4 in MDF (0.752 actual) | - |
| Baseboard Return | 2 | 20.752 | 4.699 | 3/4 in MDF (0.752 actual) | - |
| Back (V-grooved) | 1 | 69.613 | 39.240 | 3/8 in MDF (0.392 actual) | - |
| Cubby Back (plywood) | 1 | 9.635 | 39.240 | 3/8 in plywood (0.375 assumed - re-measure) | - |
| Plinth Spacer | 1 | 38.496 | 4.699 | 3/8 in MDF (0.392 actual) | - |

## Sheets

- `hall_tree_40x80x20_mdf34_sheet1.sbp` (3/4 in MDF (0.752 actual)): Side L, Side R, Baseboard Front, Cap (rotated 90), Seat Hinge Strip, Bracket 1/2 (rotated 90)
- `hall_tree_40x80x20_mdf34_sheet2.sbp` (3/4 in MDF (0.752 actual)): Bench Floor (rotated 90), Bench Front (fake drawers) (rotated 90), Cubby Shelf / Top 1/2 (rotated 90), Cubby Shelf / Top 2/2, Lower Nailer (rotated 90), Baseboard Return 1/2, Baseboard Return 2/2, Cubby Divider, Bracket 2/2 (rotated 90)
- `hall_tree_40x80x20_mdf38_sheet1.sbp` (3/8 in MDF (0.392 actual)): Back (V-grooved), Plinth Spacer
- `hall_tree_40x80x20_ply38_sheet1.sbp` (3/8 in plywood (0.375 assumed - re-measure)): Cubby Back (plywood) (rotated 90)

## Machine setup

- Tool: Mortise Compression End Mill (0.25 inch)  Amana, 0.25 in diameter, 0.125 in per pass, feed 2.783333 in/s (167 ipm), plunge 0.8 in/s, 18000 RPM.
- XY zero: lower-left corner of the sheet. Z zero: top of the material.
- Through cuts go 0.01 in into the spoilboard. Hold-down: onionskin, 0.02 in left on the rough passes, final passes run last.
- Material thickness used: 3/4 in MDF (0.752 actual) = 0.752 in, 3/8 in MDF (0.392 actual) = 0.392 in, 3/8 in plywood (0.375 assumed - re-measure) = 0.375 in. Measure the actual sheet with calipers; if it differs, update the spec and regenerate, because rabbet and dado sizes follow it.
- Order in each file: pockets/rabbets/dados first, then inside cutouts, then outside profiles, then all onionskin final passes.
- Onionskin final passes on small parts (narrowest side 6 in or less) and on holes and cutouts run at 98 in/min to keep them from moving.
- Vectric: each sheet also has a .dxf with one layer per toolpath and the job settings on its JOB_INFO layer. Run the ShopBot CNC Designer gadget and pick the .dxf; see vectric_setup.md.

## Assembly

1. Cut the dado fit test (dado_test/) first and confirm the 0.007 allowance before cutting these sheets.
2. Machined face of each Side is its INSIDE face. Side L and Side R are mirror images; the back rabbet runs along the straight back edge, the coves face the front.
3. Dry fit everything first. Into Side L: Bench Front (fake-drawer face toward the front, groove at the bottom/plinth end), Bench Floor (top face 4.70 in above the floor, 1/8 in gap behind the Bench Front is intended), Seat Hinge Strip, Lower Nailer (under the hinge strip), Cubby Shelf, Cubby Top with the Cubby Divider captured between them. Then Side R.
4. Glue up, clamp and check the diagonals. All horizontal parts end 0.399 in short of the back edge so the Back drops into the rabbet and lands on them.
5. Back is two pieces in the same rabbet, split behind the middle of the Cubby Shelf. V-grooved MDF Back (floor to seam), grooved face forward: glue and pin to the side rabbets and the back edges of the floor, hinge strip, Lower Nailer and Cubby Shelf. Cubby Back (3/8 plywood, seam to top): glue and pin to the rabbets, Cubby Shelf and Cubby Top. If the ply is thinner than 0.392 its rear face sits slightly inside the side back edges; shim behind it at the screw points so anchoring does not pull the cabinet out of square.
6. Brackets: glue under the Cubby Shelf, back edge on the Back, centred at 12.83 in and 25.66 in from the inside face of Side L (the interior third points).
7. Plinth Spacer (3/8 MDF) glues to the lower 4.70 in of the Bench Front between the sides, bringing it flush with the side front edges. Baseboard Front (41.504 in long point to long point) and the two Baseboard Returns (20.752 in long point at the front, square at the back) wrap the base with 45 degree miters; profile the top edge on the router table before installing.
8. Cap: back edge flush with the back, 1/2 in overhang front and both sides; glue and screw up through the Cubby Top.
9. Oak seat (by the maker): 38.37 in wide x 15.54 in deep x 1 in, flush with the side fronts, resting on the Bench Front and the hinge strip. A matching 1 in oak strip can cap the 4 in hinge strip. Use lid-stay hinges so the seat cannot drop.
10. Hooks: 3/8 MDF holds screws poorly under coat weight; set threaded metal inserts in epoxy and fasten the hooks with machine screws.
11. Anchor to wall studs through the Cubby Back plywood (inside the basket cubby, above the baskets) and through the Lower Nailer inside the bench box. An 80 in unit must be anchored.
12. Roundovers by hand after assembly: 1/8 in on exposed edges and corners.
