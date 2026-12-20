# Hall Tree 40x80x20 - Vectric (Aspire / VCarve) setup

Two ways in. The quick one: run the ShopBot CNC Designer gadget (Gadgets menu) and pick a sheet's
`.dxf`; its form is filled from the DXF's JOB_INFO layer, and it creates the job, imports the vectors
and builds every toolpath below. The manual one: import the `.dxf` and build the toolpaths yourself
from this sheet. Written against Aspire 11.5. In Vectric, Cut Depth is measured from the Start
Depth, not from the surface.

## Sheet 1: `hall_tree_40x80x20_mdf34_sheet1.dxf` (3/4 in MDF (0.752 actual))

### 1. Job setup (manual route)

- File > New. Single sided, inches.
- Job size X 96, Y 48, Z 0.752 (measure the sheet and type the real thickness).
- Z zero: Material surface. XY datum: lower-left corner. Use offset: off.

### 2. Import the vectors (manual route)

- File > Import > Import Vectors, choose `hall_tree_40x80x20_mdf34_sheet1.dxf`. SHEET_BOUNDARY must sit exactly on the job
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
| 2 | PROFILE_INSIDE_THRU | Profile, Inside | 0 | 0.732 | climb, ramp smooth 4 in, no tabs, no leads | Inside rough |
| 3 | PROFILE_OUTSIDE_THRU + PROFILE_OUTSIDE_THRU_SMALL | Profile, Outside | 0 | 0.732 | climb, ramp smooth 4 in, no tabs, no leads | Outside rough |
| 4 | PROFILE_INSIDE_THRU | Profile, Inside | 0.732 | 0.030 | climb, ramp smooth 4 in, no tabs, no leads, feed 98 in/min | Inside onionskin |
| 5 | PROFILE_OUTSIDE_THRU_SMALL | Profile, Outside | 0.732 | 0.030 | climb, ramp smooth 4 in, no tabs, no leads, feed 98 in/min | Onionskin small parts |
| 6 | PROFILE_OUTSIDE_THRU | Profile, Outside | 0.732 | 0.030 | climb, ramp smooth 4 in, no tabs, no leads, feed 167 in/min | Onionskin |

Notes:

- Onionskin: the rough profiles stop 0.02 in above the bottom; the final passes go 0.01 in into the spoilboard and run last. Small parts (narrowest side 6 in or less) and inside cutouts finish at 98 in/min so they stay put without tabs. For the slow passes, edit the tool's feed rate in that toolpath only.
- The 0.25 in bit leaves a 0.125 in radius in inside corners of pockets and cutouts.
- Save Toolpaths: tick them in order, ShopBot (inch) post (ShopBot TC inch with the ATC), Output all visible toolpaths to one file. The run should match `hall_tree_40x80x20_mdf34_sheet1.sbp` closely.
- Save the job (.crv3d) to keep the toolpaths.

## Sheet 2: `hall_tree_40x80x20_mdf34_sheet2.dxf` (3/4 in MDF (0.752 actual))

### 1. Job setup (manual route)

- File > New. Single sided, inches.
- Job size X 96, Y 48, Z 0.752 (measure the sheet and type the real thickness).
- Z zero: Material surface. XY datum: lower-left corner. Use offset: off.

### 2. Import the vectors (manual route)

- File > Import > Import Vectors, choose `hall_tree_40x80x20_mdf34_sheet2.dxf`. SHEET_BOUNDARY must sit exactly on the job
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
| 1 | POCKET_0.125 | Pocket, offset | 0 | 0.125 | climb | Pocket 0.125 |
| 2 | POCKET_0.250 | Pocket, offset | 0 | 0.25 | climb | Pocket 0.25 |
| 3 | POCKET_0.375 | Pocket, offset | 0 | 0.375 | climb | Pocket 0.375 |
| 4 | PROFILE_INSIDE_THRU | Profile, Inside | 0 | 0.732 | climb, ramp smooth 4 in, no tabs, no leads | Inside rough |
| 5 | PROFILE_OUTSIDE_THRU + PROFILE_OUTSIDE_THRU_SMALL | Profile, Outside | 0 | 0.732 | climb, ramp smooth 4 in, no tabs, no leads | Outside rough |
| 6 | PROFILE_INSIDE_THRU | Profile, Inside | 0.732 | 0.030 | climb, ramp smooth 4 in, no tabs, no leads, feed 98 in/min | Inside onionskin |
| 7 | PROFILE_OUTSIDE_THRU_SMALL | Profile, Outside | 0.732 | 0.030 | climb, ramp smooth 4 in, no tabs, no leads, feed 98 in/min | Onionskin small parts |
| 8 | PROFILE_OUTSIDE_THRU | Profile, Outside | 0.732 | 0.030 | climb, ramp smooth 4 in, no tabs, no leads, feed 167 in/min | Onionskin |

Notes:

- Onionskin: the rough profiles stop 0.02 in above the bottom; the final passes go 0.01 in into the spoilboard and run last. Small parts (narrowest side 6 in or less) and inside cutouts finish at 98 in/min so they stay put without tabs. For the slow passes, edit the tool's feed rate in that toolpath only.
- The 0.25 in bit leaves a 0.125 in radius in inside corners of pockets and cutouts.
- Save Toolpaths: tick them in order, ShopBot (inch) post (ShopBot TC inch with the ATC), Output all visible toolpaths to one file. The run should match `hall_tree_40x80x20_mdf34_sheet2.sbp` closely.
- Save the job (.crv3d) to keep the toolpaths.

## Sheet 1: `hall_tree_40x80x20_mdf38_sheet1.dxf` (3/8 in MDF (0.392 actual))

### 1. Job setup (manual route)

- File > New. Single sided, inches.
- Job size X 96, Y 48, Z 0.392 (measure the sheet and type the real thickness).
- Z zero: Material surface. XY datum: lower-left corner. Use offset: off.

### 2. Import the vectors (manual route)

- File > Import > Import Vectors, choose `hall_tree_40x80x20_mdf38_sheet1.dxf`. SHEET_BOUNDARY must sit exactly on the job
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
| 1 | PROFILE_OUTSIDE_THRU + PROFILE_OUTSIDE_THRU_SMALL | Profile, Outside | 0 | 0.372 | climb, ramp smooth 4 in, no tabs, no leads | Outside rough |
| 2 | PROFILE_OUTSIDE_THRU_SMALL | Profile, Outside | 0.372 | 0.030 | climb, ramp smooth 4 in, no tabs, no leads, feed 98 in/min | Onionskin small parts |
| 3 | PROFILE_OUTSIDE_THRU | Profile, Outside | 0.372 | 0.030 | climb, ramp smooth 4 in, no tabs, no leads, feed 167 in/min | Onionskin |

Notes:

- Onionskin: the rough profiles stop 0.02 in above the bottom; the final passes go 0.01 in into the spoilboard and run last. Small parts (narrowest side 6 in or less) and inside cutouts finish at 98 in/min so they stay put without tabs. For the slow passes, edit the tool's feed rate in that toolpath only.
- The 0.25 in bit leaves a 0.125 in radius in inside corners of pockets and cutouts.
- Save Toolpaths: tick them in order, ShopBot (inch) post (ShopBot TC inch with the ATC), Output all visible toolpaths to one file. The run should match `hall_tree_40x80x20_mdf38_sheet1.sbp` closely.
- Save the job (.crv3d) to keep the toolpaths.

## Sheet 1: `hall_tree_40x80x20_ply38_sheet1.dxf` (3/8 in plywood (0.375 assumed - re-measure))

### 1. Job setup (manual route)

- File > New. Single sided, inches.
- Job size X 48, Y 24, Z 0.375 (measure the sheet and type the real thickness).
- Z zero: Material surface. XY datum: lower-left corner. Use offset: off.

### 2. Import the vectors (manual route)

- File > Import > Import Vectors, choose `hall_tree_40x80x20_ply38_sheet1.dxf`. SHEET_BOUNDARY must sit exactly on the job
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
| 1 | PROFILE_OUTSIDE_THRU | Profile, Outside | 0 | 0.355 | climb, ramp smooth 4 in, no tabs, no leads | Outside rough |
| 2 | PROFILE_OUTSIDE_THRU | Profile, Outside | 0.355 | 0.030 | climb, ramp smooth 4 in, no tabs, no leads, feed 167 in/min | Onionskin |

Notes:

- Onionskin: the rough profiles stop 0.02 in above the bottom; the final passes go 0.01 in into the spoilboard and run last. Small parts (narrowest side 6 in or less) and inside cutouts finish at 98 in/min so they stay put without tabs. For the slow passes, edit the tool's feed rate in that toolpath only.
- The 0.25 in bit leaves a 0.125 in radius in inside corners of pockets and cutouts.
- Save Toolpaths: tick them in order, ShopBot (inch) post (ShopBot TC inch with the ATC), Output all visible toolpaths to one file. The run should match `hall_tree_40x80x20_ply38_sheet1.sbp` closely.
- Save the job (.crv3d) to keep the toolpaths.

## Back panel V-grooves (3/8 MDF sheet only)

Layer `VGROOVE_90V_0.125` in `hall_tree_40x80x20_mdf38_sheet1.dxf` holds 10 open lines, the full length of the V-grooved Back (69.613 in),
3.4996 in apart (11 equal boards across the visible 38.496 in). The gadget lists this layer under "No toolpath for";
toolpath it by hand: select the layer, Profile toolpath, Machine vectors ON, 90 degree V-bit, cut depth 0.125 in
(about 1/4 in wide at the surface), one pass. Run it BEFORE the outside profile and save it as a separate .sbp
with its own tool change. The engine's .sbp for this sheet does not contain the V-grooves.

## Assembly notes

Every sheet DXF carries the assembly notes as text on layer `ASSEMBLY_NOTES`, just right of the sheet boundary
(outside the cut area; the gadget lists it under "No toolpath for"). They import with the DXF and stay in the
saved .crv3d. The same text is in `assembly_notes.txt`, ready to paste into Aspire's job notes.
