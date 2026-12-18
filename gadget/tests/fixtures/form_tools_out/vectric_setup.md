# Gadget form-tool test - Vectric (Aspire / VCarve) setup

Two ways in. The quick one: run the ShopBot CNC Designer gadget (Gadgets menu) and pick a sheet's
`.dxf`; its form is filled from the DXF's JOB_INFO layer, and it creates the job, imports the vectors
and builds every toolpath below. The manual one: import the `.dxf` and build the toolpaths yourself
from this sheet. Written against Aspire 11.5. In Vectric, Cut Depth is measured from the Start
Depth, not from the surface.

## Sheet 1: `gadget_form_tool_test_mdf34_sheet1.dxf` (3/4 in MDF (0.750))

### 1. Job setup (manual route)

- File > New. Single sided, inches.
- Job size X 96, Y 48, Z 0.75 (measure the sheet and type the real thickness).
- Z zero: Material surface. XY datum: lower-left corner. Use offset: off.

### 2. Import the vectors (manual route)

- File > Import > Import Vectors, choose `gadget_form_tool_test_mdf34_sheet1.dxf`. SHEET_BOUNDARY must sit exactly on the job
  outline; if it does not, the job size or datum is wrong.
- Do not join, weld or move vectors. Rabbet and dado vectors run 0.175 in past the part edge on purpose,
  so the bit clears the corners.
- Hide or delete PART_LABELS, SHEET_BOUNDARY and JOB_INFO before toolpathing.

### 3. Tool

- Mortise Compression End Mill (0.25 inch)  Amana, tool 1: diameter 0.25 in, pass depth 0.125 in, stepover 40 %, 18000 RPM, feed 167 in/min, plunge 48 in/min. Safe Z 0.25 in, home Z 3.0 in.

### 4. Toolpaths, in this order

Select a layer's vectors with right-click on the layer > Select All Vectors on Layer.

| # | Layers | Toolpath | Start depth | Cut depth (from start) | Other | Name |
|---|---|---|---|---|---|---|
| 1 | POCKET_0.375 | Pocket, offset | 0 | 0.375 | climb | Pocket 0.375 |
| 2 | POCKET_0.500 | Pocket, offset | 0 | 0.5 | climb | Pocket 0.5 |
| 3 | FORM_OUTSIDE_0.375_ROUNDOVER_3_8 | Profile, Outside, form tool | 0 | 0.375 | your roundover 3 8 bit's own feeds, not in the .sbp | Roundover 3 8 |
| 4 | FORM_OUTSIDE_0.125_CHAMFER | Profile, Outside, form tool | 0 | 0.125 | your chamfer bit's own feeds, not in the .sbp | Chamfer |
| 5 | PROFILE_INSIDE_THRU | Profile, Inside | 0 | 0.730 | climb, ramp smooth 4 in, no tabs, no leads | Inside rough |
| 6 | PROFILE_OUTSIDE_THRU + PROFILE_OUTSIDE_THRU_SMALL | Profile, Outside | 0 | 0.730 | climb, ramp smooth 4 in, no tabs, no leads | Outside rough |
| 7 | PROFILE_INSIDE_THRU | Profile, Inside | 0.730 | 0.030 | climb, ramp smooth 4 in, no tabs, no leads, feed 98 in/min | Inside onionskin |
| 8 | PROFILE_OUTSIDE_THRU_SMALL | Profile, Outside | 0.730 | 0.030 | climb, ramp smooth 4 in, no tabs, no leads, feed 98 in/min | Onionskin small parts |
| 9 | PROFILE_OUTSIDE_THRU | Profile, Outside | 0.730 | 0.030 | climb, ramp smooth 4 in, no tabs, no leads, feed 167 in/min | Onionskin |

Notes:

- Onionskin: the rough profiles stop 0.02 in above the bottom; the final passes go 0.01 in into the spoilboard and run last. Small parts (narrowest side 6 in or less) and inside cutouts finish at 98 in/min so they stay put without tabs. For the slow passes, edit the tool's feed rate in that toolpath only.
- The 0.25 in bit leaves a 0.125 in radius in inside corners of pockets and cutouts.
- Save Toolpaths: tick them in order, ShopBot (inch) post (ShopBot TC inch with the ATC), Output all visible toolpaths to one file. The run should match `gadget_form_tool_test_mdf34_sheet1.sbp` closely.
- Save the job (.crv3d) to keep the toolpaths.

