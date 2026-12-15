# Dart Board Case - Vectric (Aspire / VCarve) setup

The DXF files hold the same parts, positions and depths as the .sbp files. Import one into a
Vectric job, apply the toolpaths below by layer, and post with your usual ShopBot post. Written
against Aspire / VCarve 11.5; menu names are the same in 10.x-12.x.

## `dart_board_case_mdf34_sheet1.dxf` (3/4 in MDF (0.750))

### 1. Job setup

- File > New. Job type: Single sided. Units: inches.
- Job size: X (width) 96, Y (height) 48, Z (thickness) 0.75. Measure the sheet and type the real thickness.
- Z zero: Material surface. XY datum: lower-left corner. Use offset: off.

### 2. Import the vectors

- File > Import > Import Vectors, choose `dart_board_case_mdf34_sheet1.dxf`. The parts land at their sheet
  positions; the SHEET_BOUNDARY rectangle should sit exactly on the job outline. If it does
  not, the job size or datum is wrong: fix it rather than moving the vectors.
- Do not join, weld or move vectors. Rabbet and dado vectors deliberately run 0.175 in past the part
  edge so the bit clears the corners; welding them to the part outline would undo that.
- Turn off the PART_LABELS and SHEET_BOUNDARY layers (or delete them) before toolpathing.

### 3. Tool

- End Mill (0.25 inch) Downcut Carbide from your tool database: diameter 0.25 in, pass depth 0.25 in, stepover 40 %, spindle 18000 RPM, feed 168 in/min (2.8 in/s), plunge 30 in/min (0.5 in/s), tool number 1.

### 4. Toolpaths, in this order

To select a layer's vectors: right-click the layer in the Layers panel > Select All Vectors on Layer.
Create each toolpath with only that layer's vectors selected.

| # | Layer | Toolpath | Settings | Name it |
|---|---|---|---|---|
| 1 | POCKET_0.375 | Pocket | Start depth 0, cut depth 0.375, Offset or Raster clearance, climb | Pocket 0.375 |
| 2 | POCKET_0.500 | Pocket | Start depth 0, cut depth 0.5, Offset or Raster clearance, climb | Pocket 0.5 |
| 3 | PROFILE_OUTSIDE_THRU | Profile, Outside | Start depth 0, cut depth 0.670, climb, no tabs | Outside rough |
| 4 | PROFILE_OUTSIDE_THRU | Profile, Outside | Start depth 0.670, cut depth 0.780, one 0.110 in pass, no tabs | Outside onionskin |

Notes:

- Onionskin: the rough profiles leave 0.08 in of material so parts stay held until the final passes, which go 0.03 in into the spoilboard. Keep the onionskin toolpaths last in the list.
- Cut depth for through cuts is the material thickness + 0.03 in, typed as an absolute depth because Z zero is the material surface.
- The 0.25 in bit leaves a 0.125 in radius in inside corners of pockets and cutouts, same as the .sbp file.
- Save Toolpaths: tick the toolpaths in order, post-processor ShopBot (inch) (or ShopBot TC inch for the ATC), Output all visible toolpaths to one file. Compare the run time and preview with `dart_board_case_mdf34_sheet1.sbp` from this skill: they should match closely.
- File > Save the job as a .crv3d (Aspire) or .crv (VCarve) to keep the toolpaths.

