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
| `PROFILE_OUTSIDE_THRU_SMALL` | outlines of parts whose narrowest side is at most `cut.small_part_width` | Profile, Outside; onionskin pass at `cut.small_skin_feed_ipm` |
| `FORM_<side>_<d>_<NAME>` | outlines of parts with an `edge_profile` feature; side `OUTSIDE`, `INSIDE` or `ON` | Profile with the form tool picked in the gadget, depth `d`; not in the `.sbp` |
| `PART_LABELS` | part names (text) | none |
| `SHEET_BOUNDARY` | sheet outline | none |
| `JOB_INFO` | small text records `SBCNC|KEY=value|...` with the material, sheet, machine, tool and hold-down settings | none; the gadget reads them to fill its form |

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

Vectric's Cut Depth is measured from the Start Depth (SDK: "final cutting depth below start
depth"). Onionskin is two toolpaths per profile layer: a rough pass from Start 0, Cut `T - skin`,
then a final pass from Start `T - skin`, Cut `skin + overcut`. The final passes go last. Small parts
and inside cutouts finish at the slower `cut.small_skin_feed_ipm` (98 in/min in this shop) so they
stay put without tabs; the `.sbp` does the same with an `MS` change before those passes.

The shop's proven Aspire 11.5 settings for 3/4 in MDF (reference job in `gadget/reference/`): Amana
1/4 in mortise compression bit, 0.125 in per pass, 40 % stepover, 167 in/min feed, 48 in/min plunge,
18000 RPM, safe Z 0.25, skin 0.02, overcut 0.01, offset pockets, profiles with a 4 in linear
(Aspire "Smooth") ramp, no leads. That job ran in 42:26 on the ShopBot; the engine estimates 42.8 min
for the same settings.

## Checking

`scripts/verify_dxf.py` parses the DXF independently and checks closed polylines, sheet bounds, known
layers, outlines against `layout.json`, and that every pocket and inside vector lies within a part.

## Gadget

`gadget/ShopBot_CNC_Designer/` in the repository is a Lua gadget, installed from
`dist/ShopBot_CNC_Designer.vgadget` with Gadgets > Install Gadget. The user picks a sheet's `.dxf`; the
gadget fills a form from `JOB_INFO` (tool, speeds, thickness, hold-down, plus a form-tool picker per
`FORM_` layer), creates the job, imports the DXF with Aspire's importer and builds all the toolpaths
above by layer. `gadget/tests/run_tests.lua` checks it against a mock of the Vectric API:

```bash
lua5.2 gadget/tests/run_tests.lua <sheet>.dxf
```

When a design needs an edge profile (roundover on a door, chamfer on a shelf), add an `edge_profile`
feature: the DXF gets a `FORM_` layer and the gadget asks for the bit. The `.sbp` leaves it out and
the cut list warns, so for those parts post from Vectric.
