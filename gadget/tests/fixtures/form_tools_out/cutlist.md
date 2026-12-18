# Gadget form-tool test - cut list and setup sheet

Test fixture for the gadget: a door with a 3/8 roundover on its outside edge, a shelf with a chamfer, a panel with a through hole, a cutout and a rabbet. Not a real project.

## Parts

| Part | Qty | Length (in) | Width (in) | Material | Features (machined face up) |
|---|---|---|---|---|---|
| Door | 1 | 20.000 | 16.000 | 3/4 in MDF (0.750) | edge profile roundover 3/8 outside 0.375d (form tool, Vectric only); hole d1.378 at (0.886,3) 0.5 |
| Shelf | 1 | 18.000 | 5.000 | 3/4 in MDF (0.750) | edge profile chamfer outside 0.125d (form tool, Vectric only) |
| Panel | 1 | 20.000 | 12.000 | 3/4 in MDF (0.750) | hole d1.0 at (4,6) through; cutout 6x5 at (10,3); rabbet y_max 0.75w x 0.375d |

## Sheets

- `gadget_form_tool_test_mdf34_sheet1.sbp` (3/4 in MDF (0.750)): Door (rotated 90), Panel (rotated 90), Shelf

## Machine setup

- Tool: Mortise Compression End Mill (0.25 inch)  Amana, 0.25 in diameter, 0.125 in per pass, feed 2.783333333333333 in/s (167 ipm), plunge 0.8 in/s, 18000 RPM.
- XY zero: lower-left corner of the sheet. Z zero: top of the material.
- Through cuts go 0.01 in into the spoilboard. Hold-down: onionskin, 0.02 in left on the rough passes, final passes run last.
- Material thickness used: 3/4 in MDF (0.750) = 0.75 in. Measure the actual sheet with calipers; if it differs, update the spec and regenerate, because rabbet and dado sizes follow it.
- Order in each file: pockets/rabbets/dados first, then inside cutouts, then outside profiles, then all onionskin final passes.
- Onionskin final passes on small parts (narrowest side 6 in or less) and on holes and cutouts run at 98 in/min to keep them from moving.
- Vectric: each sheet also has a .dxf with one layer per toolpath and the job settings on its JOB_INFO layer. Run the ShopBot CNC Designer gadget and pick the .dxf; see vectric_setup.md.

## Warnings

- Door: edge profile 'roundover 3/8' is not in the .sbp; cut it from Vectric with the gadget's form-tool picker
- Shelf: edge profile 'chamfer' is not in the .sbp; cut it from Vectric with the gadget's form-tool picker
