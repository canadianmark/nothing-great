# Dart Board Case - cut list and setup sheet

Wall-hung dart board case. 24 x 24 in clear interior, 4 in clear interior depth, 3/4 in plywood measured at 0.690 in. Sides run full height with end rabbets that capture the top and bottom; all four carcass parts carry a back rabbet so the back sits flush. One full-overlay, square-cornered solid door covers the whole front (25.38 x 25.38 in). All parts on one 96 x 48 sheet, XY zero at the sheet's lower-left corner, 1/4 in of material left between toolpaths, onionskin hold-down.

## Parts

| Part | Qty | Length (in) | Width (in) | Material | Features (machined face up) |
|---|---|---|---|---|---|
| Side | 2 | 25.380 | 4.690 | 3/4 in Plywood (0.690 actual) | rabbet x_min 0.69w x 0.345d; rabbet x_max 0.69w x 0.345d; rabbet y_max 0.69w x 0.345d |
| Top/Bottom | 2 | 24.690 | 4.690 | 3/4 in Plywood (0.690 actual) | rabbet y_max 0.69w x 0.345d |
| Back | 1 | 24.690 | 24.690 | 3/4 in Plywood (0.690 actual) | - |
| Door | 1 | 25.380 | 25.380 | 3/4 in Plywood (0.690 actual) | - |

## Sheets

- `dart_board_case_ply34_sheet1.sbp` (3/4 in Plywood (0.690 actual)): Door, Side 1/2, Side 2/2, Back, Top/Bottom 1/2, Top/Bottom 2/2

## Machine setup

- Tool: Mortise Compression End Mill (0.25 inch)  Amana, 0.25 in diameter, 0.125 in per pass, feed 2.783333 in/s (167 ipm), plunge 0.8 in/s, 18000 RPM.
- XY zero: lower-left corner of the sheet. Z zero: top of the material.
- Through cuts go 0.01 in into the spoilboard. Hold-down: onionskin, 0.02 in left on the rough passes, final passes run last.
- Material thickness used: 3/4 in Plywood (0.690 actual) = 0.69 in. Measure the actual sheet with calipers; if it differs, update the spec and regenerate, because rabbet and dado sizes follow it.
- Order in each file: pockets/rabbets/dados first, then inside cutouts, then outside profiles, then all onionskin final passes.
- Onionskin final passes on small parts (narrowest side 6 in or less) and on holes and cutouts run at 98 in/min to keep them from moving.
- Vectric: each sheet also has a .dxf with one layer per toolpath and the job settings on its JOB_INFO layer. Run the ShopBot CNC Designer gadget and pick the .dxf; see vectric_setup.md.

## Assembly

1. Machined faces are the INSIDE faces. Sides: rabbets at both ends and along the back edge. Top/Bottom: rabbet along the back edge.
2. Dry fit: Top and Bottom drop into the end rabbets of the Sides, back rabbets aligned to the rear. Outside of the carcass should measure 25.38 x 25.38 x 4.69 in; inside 24 x 24 x 4 in.
3. Glue and pin or screw the Sides to the Top and Bottom through the side faces (2 screws per joint, pre-drilled).
4. Check the carcass for square by measuring diagonals, then glue/screw the Back into the back rabbet. The back sits flush with the rear edges and squares the case.
5. Mount the dart board on the Back at the interior centre: 12.345 in from each edge of the back panel.
6. Hang the square Door with a piano hinge or two 3 in butt hinges on one side edge; it is full overlay, so its edges line up with the outside of the carcass.
7. Add a magnetic catch and knob, then hang the case so the bullseye is 68 in from the floor.
