# Vectric (Aspire / VCarve / Cut2D) output

Vectric cannot open `.sbp` or G-code as editable toolpaths, so the engine hands Vectric the geometry
instead: one DXF per sheet, with every vector on a layer that names the toolpath it needs. The user
imports it, applies the toolpaths by layer (`vectric_setup.md` lists them in order with depths), and
posts with their own ShopBot post. The user's shop runs Aspire 11.5.

## DXF contents

- AutoCAD R12 ASCII (`AC1009`), CRLF line endings, inches, Z = 0. Only `POLYLINE` (closed, flag 70 = 1),
  `CIRCLE` and `TEXT` entities, so every Vectric version since 8 imports it.
- Coordinates are sheet coordinates: origin at the sheet's lower-left corner, the same X0 Y0 as the
  `.sbp`. A `SHEET_BOUNDARY` rectangle lets the user confirm the job size and datum on import.
- Arcs in shaped outlines are written as short polyline segments (0.001 in chord tolerance).

| Layer | Contents | Vectric toolpath |
|---|---|---|
| `POCKET_<d>` | rabbets, dados, grooves, pockets and blind holes `d` inches deep | Pocket, cut depth `d` |
| `PROFILE_INSIDE_THRU` | through holes (circles) and rectangular cutouts | Profile, Inside, through |
| `PROFILE_OUTSIDE_THRU` | finished part outlines | Profile, Outside, through |
| `PART_LABELS` | part names (text) | none |
| `SHEET_BOUNDARY` | sheet outline | none |

Pocket vectors follow the same rules as the `.sbp` pockets:

- A side that lies on a part edge is pushed out by tool radius + 0.05 in, so the bit runs off the edge
  and leaves no radius at the ends of a rabbet or through dado. Parts are 0.5 in apart (tool + part gap),
  so the extension never reaches a neighbouring part.
- All pocket features of one part at one depth are merged into a single outline (a union of
  rectangles), so a Vectric pocket never gets overlapping vectors. Four rabbets around a panel become an
  outer loop with an island, which Vectric pockets correctly.
- Blind holes are circles on the pocket layer for their depth; they are cleared with the end mill, not
  drilled, because the 35 mm cup and similar holes are larger than the bit.

## Onionskin in Vectric

Vectric's Profile toolpath has Start Depth and Cut Depth, so onionskin is two toolpaths per profile
layer: a rough pass from 0 to `T - skin`, then a final pass from `T - skin` to `T + overcut`. All final
passes go last, as in the `.sbp`.

## Checking

`scripts/verify_dxf.py` parses the DXF independently and checks closed polylines, sheet bounds, known
layers, outlines against `layout.json`, and that every pocket and inside vector lies within a part.

## Toward a Gadget

A Vectric Gadget (Lua) could read `layout.json` plus the DXF layer scheme and create the job, import
the vectors and build the toolpaths in one click. Reference material to collect from the user first:
a job they toolpathed by hand from this DXF (`.crv3d`), the `.sbp` Aspire posted from it, and their
tool database (`tools.vtdb`, reached through Help > Open Application Data Folder > ToolDatabase).
