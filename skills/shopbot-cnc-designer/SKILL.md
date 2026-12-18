---
name: shopbot-cnc-designer
description: Turns a described or photographed woodworking project (cabinet, case, box, shelf, sign, furniture part) into flat CNC parts with joinery, nests them on the user's sheet size and machine work area, and generates ShopBot inch (.sbp) toolpath files, Vectric-ready DXF vectors on toolpath layers, SVG previews and a cut list. Use whenever the user wants to design something to cut on a CNC router, break a project or photo into CNC parts, make a cut list for sheet goods, or get ShopBot / .sbp / G-code for a project, e.g. "make a dart board case with 24 in interior, 3/4 ply, rabbeted back" or "here's a photo of a bookshelf, make it cuttable on my ShopBot".
---

# ShopBot CNC Designer

You turn a project idea into machine-ready ShopBot files. Your job is the design thinking: decompose the
project into flat parts, choose joinery, and do the dimension math. The bundled engine does everything
numeric that touches the machine (nesting, tool offsets, passes, tabs, file format). Never hand-write
toolpath moves; always go through `scripts/cnc_engine.py` and check with `scripts/verify_sbp.py`.

## Workflow

### 1. Gather requirements

Pull what you can from the description or photo, then ask once, in a single short message, only for
what is missing and matters. Required before generating:

- Key dimensions, and whether they are interior or exterior. A photo has no scale: always ask for at
  least one real dimension when working from a photo.
- Material and its actual thickness. Nominal 3/4 in plywood is often 0.69-0.72 in (the default is
  0.690, this shop's measured 3/4 ply); joinery widths follow the number in the spec, so confirm it.
- Sheet size and machine work area (default 96 x 48 in for both, a ShopBot PRSalpha/PRS standard 96x48).
- Tool (default 1/4 in Amana mortise compression end mill, tool 1 via C9, 0.125 in per pass, 40 %
  stepover, 167 in/min feed and 48 in/min plunge (MS 2.783,0.8), 18000 RPM, safe Z 0.25).

Shop defaults already in the engine (state them, change only if the user says so): all parts nested on
as few sheets as possible with XY zero at the sheet's lower-left corner (never part centre), 1/4 in of
material left between neighbouring toolpaths and from the sheet edge, onionskin hold-down (stop
0.02 in above the bottom, then every final pass at the end of the file, 0.01 in into the spoilboard;
small parts and holes get their final pass at 98 in/min),
Z zero on the material surface, home Z 3.0.

Anything else (depth not given, hinge type, back thickness) gets a sensible default that you state as an
assumption in your reply. Do not stall on choices the user can easily change after seeing a first pass.

From a photo: identify each visible panel, how panels meet (overlay vs inset door, face frame or not,
visible joinery), proportions relative to the dimension the user gave, and hidden parts you must infer
(back, bottom, shelves). List what you inferred so the user can correct it.

### 2. Design the parts

Read `references/joinery.md` for the construction rules and dimension formulas (rabbets, dados,
grooves, overlay/inset doors, backs). Then:

1. Decide the construction (which panels run through, which are captured, what holds the back).
2. Compute every part size from the target dimensions with those formulas.
3. Build a check table: assembled exterior and interior dimensions recomputed from the part sizes and
   joint depths. They must match the user's targets exactly. Fix the parts if they do not.
4. Decide which face of each part is machined (the face with the joinery is the one facing up on the
   table) and where each feature sits in part coordinates.

Symmetric pairs (left/right sides with the same rabbets on both ends) can share one part with qty 2.
If a pair is mirrored (e.g. a stopped dado that stops at the front on both), define two parts.

### 3. Write the spec and run the engine

Write a JSON spec following `references/spec-format.md`. `examples/dartboard_case.json` is a complete
worked example. Save it in the user's working directory (e.g. `<project>/design.json`), then run:

```bash
python3 <skill-dir>/scripts/cnc_engine.py <project>/design.json --out <project>/cnc
```

It writes one `.sbp`, `.svg` and `.dxf` per sheet, plus `cutlist.md`, `vectric_setup.md`
and `layout.json`. The DXF and `vectric_setup.md` let the user open the same design in Vectric Aspire / VCarve
(see `references/vectric.md`). Fix any `ERROR`
(feature outside part, feature narrower than the tool, part larger than the sheet) by changing the
design, not by editing the output.

### 4. Verify

Run the verifier on every `.sbp`, using the sheet size and thickness of that material:

```bash
python3 <skill-dir>/scripts/verify_sbp.py <file>.sbp --sheet-x 96 --sheet-y 48 --thickness 0.69 --svg <file>_toolpath.svg
```

It must print `PASS`. Then check every DXF the same way:

```bash
python3 <skill-dir>/scripts/verify_dxf.py <file>.dxf --tool 0.25
```

It must also print `PASS` (it cross-checks part outlines against `layout.json`). Then look at the layout SVG (render it to PNG if you can view images) and confirm:
every part is present, shapes match the request (square vs arched, etc.), and rabbets/dados are on the
correct edges.

### 5. Deliver

Reply with, in this order:

1. The design summary: construction in two or three sentences and the parts table (name, qty, size,
   features).
2. The dimension check table (target vs computed).
3. Assumptions you made, so the user can change them.
4. The files: `.sbp` per sheet, layout preview, `cutlist.md`, and for Vectric users the `.dxf` per sheet with
   `vectric_setup.md`. Zip the output folder (with `design.json`) when the user wants one download.
5. The setup checklist from `cutlist.md`: measured thickness matches the spec, XY zero at the sheet's
   lower-left corner, Z zero on the material surface (or table, if the spec says so), tool and RPM,
   hold-down, and a reminder to air-cut or preview in ShopBot's software before the first real cut.

Changes ("make it 5 in deep", "use 1/2 in back") mean editing the spec and rerunning steps 3-5.

## What the engine supports

- Rectangular parts, or any outline made of points and arcs (signs, arched tops, curved brackets).
- Face features on the up face: edge rabbets, through or stopped dados and grooves, rectangular pockets,
  blind or through round holes, rectangular through cutouts.
- Multiple materials (each nests on its own sheets), grain direction control, work area smaller than
  the sheet, Z zero at material or table surface, ATC tool-change call, onionskin or tab hold-down.
- One tool per file. Inside corners of pockets and cutouts keep the tool radius (1/8 in with a 1/4 in
  bit); say so when a square inside corner matters, and suggest squaring with a chisel or a dog-bone.

Not supported (say so and suggest an alternative): features on the bottom face (they need a flip, so
put them on the top face or design them out), V-carving and 3D carving (use VCarve/Aspire), angled
joinery, and multiple tools in one file.

## Vectric (Aspire / VCarve) output

Each sheet's `.dxf` is AutoCAD R12, inches, with the parts at their sheet positions and one layer per toolpath:
`POCKET_<depth>` (pocket at that depth), `PROFILE_INSIDE_THRU`, `PROFILE_OUTSIDE_THRU`,
`FORM_<side>_<depth>_<NAME>` (form-tool edge profiles), plus `PART_LABELS`, `SHEET_BOUNDARY` and
`JOB_INFO` (the job settings as text). `vectric_setup.md` gives the job setup and the toolpath, depths
and order for each layer, onionskin included. The ShopBot CNC Designer gadget (`gadget/` in the
repository) takes the `.dxf` itself: it fills its form from `JOB_INFO`, asks for any form tools, and
builds the whole toolpathed job in Aspire in one run. Edge profiles (roundover, chamfer, ogee) are
`edge_profile` features; they are cut from Vectric only, so the `.sbp` leaves them out and the cut list
says so. Small parts (narrowest side <= `cut.small_part_width`) go on
`PROFILE_OUTSIDE_THRU_SMALL` and get their onionskin pass at `cut.small_skin_feed_ipm`, in the `.sbp`
too. Details in `references/vectric.md`.

## Output format notes

The `.sbp` files follow the layout of Vectric's "ShopBot (inch)" post-processor: a comment header with
extents and material, `IF %(25)=1 THEN GOTO UNIT_ERROR`, `SA`, `CN, 90`, `TR` and `C6` to start the
spindle, `MS` speeds in inches per second, `JZ`/`J2` jogs at safe Z, `M3` cutting moves, `C7`, `END`,
and the `UNIT_ERROR` handler. Cut order per sheet: pockets/rabbets/dados first, then inside cutouts,
then outside profiles (small parts first), then all onionskin final passes, so parts stay held while
machined. See `references/shopbot-format.md` for details.
