# Dart Board Case - cut list and setup sheet

Wall-hung dart board case, MDF test build. 24 x 24 in clear interior, 4 in clear interior depth, 3/4 in material at 0.750 in true thickness. Sides run full height with end rabbets that capture the top and bottom; all four carcass parts carry a back rabbet so the back sits flush. One full-overlay solid square door (25.50 x 25.50 in) with two 35 mm Blum cup-hinge bores. All parts on one 96 x 48 sheet, XY zero at the sheet's lower-left corner, 1/4 in between toolpaths, onionskin hold-down.

## Parts

| Part | Qty | Length (in) | Width (in) | Material | Features (machined face up) |
|---|---|---|---|---|---|
| Side | 2 | 25.500 | 4.750 | 3/4 in MDF (0.750) | rabbet x_min 0.75w x 0.375d; rabbet x_max 0.75w x 0.375d; rabbet y_max 0.75w x 0.375d |
| Top/Bottom | 2 | 24.750 | 4.750 | 3/4 in MDF (0.750) | rabbet y_max 0.75w x 0.375d |
| Back | 1 | 24.750 | 24.750 | 3/4 in MDF (0.750) | - |
| Door | 1 | 25.500 | 25.500 | 3/4 in MDF (0.750) | hole d1.378 at (0.886,3.5) 0.5; hole d1.378 at (0.886,22.0) 0.5 |

## Sheets

- `dart_board_case_mdf34_sheet1.sbp` (3/4 in MDF (0.750)): Door, Side 1/2, Side 2/2, Back, Top/Bottom 1/2, Top/Bottom 2/2

## Machine setup

- Tool: Mortise Compression End Mill (0.25 inch)  Amana, 0.25 in diameter, 0.125 in per pass, feed 2.783333333333333 in/s (167 ipm), plunge 0.8 in/s, 18000 RPM.
- XY zero: lower-left corner of the sheet. Z zero: top of the material.
- Through cuts go 0.01 in into the spoilboard. Hold-down: onionskin, 0.02 in left on the rough passes, final passes run last.
- Material thickness used: 3/4 in MDF (0.750) = 0.75 in. Measure the actual sheet with calipers; if it differs, update the spec and regenerate, because rabbet and dado sizes follow it.
- Order in each file: pockets/rabbets/dados first, then inside cutouts, then outside profiles, then all onionskin final passes.
- Onionskin final passes on small parts (narrowest side 6 in or less) and on holes and cutouts run at 98 in/min to keep them from moving.
- Vectric: each sheet also has a .dxf with one layer per toolpath and the job settings on its JOB_INFO layer. Run the ShopBot CNC Designer gadget and pick the .dxf; see vectric_setup.md.

## Assembly

1. Machined faces are the INSIDE faces. Sides: rabbets at both ends and along the back edge. Top/Bottom: rabbet along the back edge. Door: two 35 mm hinge cup bores on the inside face.
2. Dry fit: Top and Bottom drop into the end rabbets of the Sides, back rabbets aligned to the rear. Outside of the carcass should measure 25.50 x 25.50 x 4.75 in; inside 24 x 24 x 4 in.
3. Glue and screw the Sides to the Top and Bottom through the side faces (2 screws per joint, pre-drilled; in MDF use confirmat or coarse-thread screws and keep them 3/4 in from the ends).
4. Check the carcass for square by measuring diagonals, then glue/screw the Back into the back rabbet.
5. Mount the dart board on the Back at the interior centre: 12.375 in from each edge of the back panel.
6. Hinges: press two Blum full-overlay 110 deg Clip Top hinges (e.g. 71B3550) into the cup bores. Cup centres are 22.5 mm (0.886 in) from the hinge edge = 5 mm boring distance, 3.5 in from the top and bottom edges. Rotate the door 180 deg to hang it left or right.
7. Fit 0 mm Blum Clip mounting plates on the inside face of the hinge-side Side, 37 mm from its front edge, level with the cup centres (3.5 in from the outside top and bottom of the case). Adjust the hinge screws so the door edges line up with the outside of the carcass.
8. Add a magnetic catch and knob, then hang the case so the bullseye is 68 in from the floor.
