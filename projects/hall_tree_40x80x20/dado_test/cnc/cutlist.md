# Hall Tree - Blind Dado Fit Test - cut list and setup sheet

Fit test for the hall tree joinery before cutting full parts. MDF measured 0.752 in. Test Side Block carries one blind dado 0.759 in wide (0.752 + 0.007) x 0.375 in deep, open at the back edge and stopped 0.5 in from the front edge, plus the back rabbet 0.399 in wide (0.392 back + 0.007) x 0.375 in deep. Test Shelf is a 0.752 offcut with the front corner notch (0.375 x 0.625) that clears the dado stop and its 1/8 in tool-radius end. Cut on a 24 x 12 in scrap, XY zero at the scrap's lower-left corner.

## Parts

| Part | Qty | Length (in) | Width (in) | Material | Features (machined face up) |
|---|---|---|---|---|---|
| Test Side Block | 1 | 5.000 | 6.000 | 3/4 in MDF (0.752 actual) - scrap | dado at 2.12 (y-axis) 0.759w x 0.375d; rabbet y_max 0.399w x 0.375d |
| Test Shelf | 1 | 4.000 | 5.601 | 3/4 in MDF (0.752 actual) - scrap | - |

## Sheets

- `hall_tree_blind_dado_fit_test_mdf34_sheet1.sbp` (3/4 in MDF (0.752 actual) - scrap): Test Side Block, Test Shelf (rotated 90)

## Machine setup

- Tool: Mortise Compression End Mill (0.25 inch)  Amana, 0.25 in diameter, 0.125 in per pass, feed 2.783333 in/s (167 ipm), plunge 0.8 in/s, 18000 RPM.
- XY zero: lower-left corner of the sheet. Z zero: top of the material.
- Through cuts go 0.01 in into the spoilboard. Hold-down: onionskin, 0.02 in left on the rough passes, final passes run last.
- Material thickness used: 3/4 in MDF (0.752 actual) - scrap = 0.752 in. Measure the actual sheet with calipers; if it differs, update the spec and regenerate, because rabbet and dado sizes follow it.
- Order in each file: pockets/rabbets/dados first, then inside cutouts, then outside profiles, then all onionskin final passes.
- Onionskin final passes on small parts (narrowest side 6 in or less) and on holes and cutouts run at 98 in/min to keep them from moving.
- Vectric: each sheet also has a .dxf with one layer per toolpath and the job settings on its JOB_INFO layer. Run the ShopBot CNC Designer gadget and pick the .dxf; see vectric_setup.md.

## Assembly

1. Measure the scrap: it must read 0.752 in. If it does not, the test does not represent the real parts.
2. Dado fit: slide the Test Shelf's notched end into the dado from the back edge. It should go in with firm hand pressure or light mallet taps and not fall out when turned over. Too loose or too tight: change the 0.007 allowance before cutting the real parts.
3. Stop check: the shelf's front edge should sit flush with the block's front edge, with the notch wrapping the 0.5 in stop. The 1/8 in gap at the stop is intended and hidden.
4. Depth check: the shelf shoulder should seat tight against the block face (0.375 in engagement).
5. Back check: drop a 0.392 in scrap of the 3/8 MDF into the back rabbet. It should sit flush with the block's back edge and touch the shelf's back edge.
