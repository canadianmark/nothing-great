# ShopBot CNC Designer gadget (Vectric Aspire / VCarve)

Turns a sheet from the shopbot-cnc-designer skill into a toolpathed Vectric job in one run: job
setup, vectors on toolpath layers, and every pocket, profile and onionskin toolpath in cut order.
Written for Aspire 11.5 (Lua 5.2) and checked against the Vectric Gadget SDK V12 reference.

## Install

1. Download `dist/ShopBot_CNC_Designer.vgadget`.
2. In Aspire choose Gadgets > Install Gadget (Install New Gadget in later versions) and pick the file.
3. Restart Aspire if the menu doesn't show it straight away.

It then appears as Gadgets > ShopBot_CNC_Designer.

The .vgadget is a zip laid out like Vectric's own SDK package: one `ShopBot_CNC_Designer/` folder
holding the `.lua` and a one-line `.txt` description. If the installer can't open it (a browser can
mangle zip downloads), rename it to `.zip`, extract it, and copy the `ShopBot_CNC_Designer` folder into
Gadgets > Browse Gadget Files, then restart Aspire.

Rebuild it after changing the Lua (from the `gadget` folder):

```bash
zip -D -X ../dist/ShopBot_CNC_Designer.vgadget ShopBot_CNC_Designer/ShopBot_CNC_Designer.lua ShopBot_CNC_Designer/ShopBot_CNC_Designer.txt
```

## Use

1. Generate the design with the skill. Each sheet gets `<project>_<material>_sheet<N>_vectric.txt`
   next to its `.sbp`, `.dxf` and the cut list.
2. In Aspire, close any open job (or open the job you imported the sheet's DXF into).
3. Run the gadget and pick the sheet's `_vectric.txt`.
4. Read the report, check the toolpath preview, then File > Save Toolpaths with your ShopBot post.

With no job open, it creates one: sheet size and thickness from the file, inches, XY datum at the
lower-left corner, Z zero on the material surface. If the toolpath layers already hold vectors (you
imported the DXF), it uses them and draws nothing.

## Toolpaths it builds

Matching the job hand-built in Aspire for the MDF dartboard case (`reference/`):

| Toolpath | Layers | Depth | Feed |
|---|---|---|---|
| Pocket `<depth>` `<features>` | `POCKET_<depth>` | 0 to depth, offset, climb | tool feed |
| Inside rough | `PROFILE_INSIDE_THRU` | 0 to thickness - skin | tool feed |
| Outside rough | `PROFILE_OUTSIDE_THRU` + `_SMALL` | 0 to thickness - skin | tool feed |
| Inside onionskin | `PROFILE_INSIDE_THRU` | thickness - skin, cut skin + overcut | small-part feed |
| Onionskin small parts | `PROFILE_OUTSIDE_THRU_SMALL` | as above | small-part feed (98 in/min) |
| Onionskin | `PROFILE_OUTSIDE_THRU` | as above | tool feed (167 in/min) |

Profiles ramp linearly over the design's ramp distance (4 in by default, Aspire's "Smooth"), with
no leads and no tabs. In tabs mode the profiles go to full depth with tabs switched on, and you
place the tabs in Aspire. Tool, pass depth, stepover, feeds, plunge, RPM, safe Z and home come from
the design's `tool` and `machine` sections; "small" means the narrowest side is at most
`cut.small_part_width` (6 in by default).

Vectric's Cut Depth is measured from the Start Depth, so an onionskin pass on 0.75 in stock with a
0.02 in skin and 0.01 in overcut is Start 0.73, Cut 0.03, and it finishes at Z -0.76.

## When something fails

Every Vectric call is wrapped. The report lists each toolpath as OK or NOT CREATED, then a
"Problems" section naming the exact call that failed. Send that text back and the gadget can be
fixed. Nothing is deleted or changed in an existing job; the gadget only adds layers, vectors and
toolpaths.

## Tests

`tests/` runs the gadget in plain Lua 5.2 against a mock of the Vectric API that records every
call, then checks the job, vectors and each toolpath's parameters against the data file:

```bash
lua5.2 gadget/tests/run_tests.lua projects/dartboard_case_24x24x4/cnc/dart_board_case_mdf34_sheet1_vectric.txt
```

The mock follows the SDK reference, but it is not Aspire: the first real run in Aspire is the test
that counts.

## Data file

`_vectric.txt` is plain text, one record per line, fields separated by `|`, all inches, sheet
coordinates. Records: `FORMAT`, `PROJECT`, `SHEET`, `MATERIAL`, `MACHINE`, `TOOL`, `HOLD`, `RAMP`,
`LAYER`, `POLY`, `CIRCLE`, `LABEL`, `END`. It is written by
`skills/shopbot-cnc-designer/scripts/vectric_export.py` (`write_gadget_data`), which documents the
field order.
