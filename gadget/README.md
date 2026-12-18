# ShopBot CNC Designer gadget (Vectric Aspire / VCarve)

Turns a sheet DXF from the shopbot-cnc-designer skill into a toolpathed Vectric job in one run: you
pick the DXF, check the settings form, and it creates the job, imports the vectors and builds every
pocket, form-tool, profile and onionskin toolpath in cut order, by layer.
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

1. Design the project with Claude (describe it, or upload a photo, diagram or video). The skill
   writes a `.dxf` for each sheet next to its `.sbp` and the cut list.
2. In Aspire, close any open job (or open the job you already imported that DXF into).
3. Gadgets > ShopBot_CNC_Designer, and pick the sheet's `.dxf`.
4. Check the form and press OK. Read the report, check the toolpath preview, then File > Save
   Toolpaths with your ShopBot post.

The form is filled from the DXF's `JOB_INFO` layer, which the skill writes with the design's
material, sheet, tool and hold-down settings:

- Material and job: thickness (measure the sheet), sheet size, Z zero, safe Z, home Z.
- Cutting tool: name, number, diameter, pass depth, stepover, feed, plunge, RPM. "Choose tool..."
  copies those numbers from a tool in your tool database.
- Hold-down: onionskin or tabs, skin, overcut, small-part feed, ramp distance, tab size, climb.
- Form tools: one row per `FORM_` layer (roundover, ogee, chamfer...), with a tool picker for the
  bit, the depth from the top, and a tick box to leave it out. Each layer's bit is remembered.

Everything you change is remembered for the next run. A DXF without `JOB_INFO` (drawn somewhere
else) gets your last-used values, and its sheet size from `SHEET_BOUNDARY` or the drawing extents.
If a value makes no sense (stepover 0, skin thicker than the stock), the form comes back with the
problem listed.

With no job open, the gadget creates one: sheet size and thickness from the form, inches, XY datum
at the lower-left corner, Z zero on the material surface or table. It then imports the DXF with
Aspire's own importer, which keeps the layers, and hides `JOB_INFO`. If the toolpath layers already
hold vectors (you imported the DXF yourself), it does not import again.

## Toolpaths it builds

Matching the job hand-built in Aspire for the MDF dartboard case (`reference/`):

| Toolpath | Layers | Depth | Feed |
|---|---|---|---|
| Pocket `<depth>` | `POCKET_<depth>` | 0 to depth, offset, climb | tool feed |
| `<name>` `<depth>` | `FORM_<side>_<depth>_<NAME>` | 0 to depth, one pass, side from the layer | the form tool's own feeds |
| Inside rough | `PROFILE_INSIDE_THRU` | 0 to thickness - skin | tool feed |
| Outside rough | `PROFILE_OUTSIDE_THRU` + `_SMALL` | 0 to thickness - skin | tool feed |
| Inside onionskin | `PROFILE_INSIDE_THRU` | thickness - skin, cut skin + overcut | small-part feed |
| Onionskin small parts | `PROFILE_OUTSIDE_THRU_SMALL` | as above | small-part feed (98 in/min) |
| Onionskin | `PROFILE_OUTSIDE_THRU` | as above | tool feed (167 in/min) |

Profiles ramp linearly over the design's ramp distance (4 in by default, Aspire's "Smooth"), with
no leads and no tabs. In tabs mode the profiles go to full depth with tabs switched on, and you
place the tabs in Aspire. Form-tool profiles run before the parts are cut free. Layers with other
names get no toolpath and are listed in the report. "Small" parts are the ones the skill put on
`PROFILE_OUTSIDE_THRU_SMALL` (narrowest side at most `cut.small_part_width`, 6 in by default).

Vectric's Cut Depth is measured from the Start Depth, so an onionskin pass on 0.75 in stock with a
0.02 in skin and 0.01 in overcut is Start 0.73, Cut 0.03, and it finishes at Z -0.76.

## When something fails

Every Vectric call is wrapped. The report lists each toolpath as OK or NOT CREATED, then a
"Problems" section naming the exact call that failed. Send that text back and the gadget can be
fixed. Nothing is deleted or changed in an existing job; the gadget only adds layers, vectors and
toolpaths.

## Tests

`tests/` runs the gadget in plain Lua 5.2 against a mock of the Vectric API (dialog, registry, tool
database, DXF import, toolpaths) that records every call, then checks the form, the job, the import
and each toolpath's parameters against the DXF's `JOB_INFO`:

```bash
lua5.2 gadget/tests/run_tests.lua projects/dartboard_case_24x24x4/cnc/dart_board_case_mdf34_sheet1.dxf
lua5.2 gadget/tests/run_tests.lua gadget/tests/fixtures/form_tools_out/gadget_form_tool_test_mdf34_sheet1.dxf
```

The second DXF has two form-tool layers, holes, a cutout and a rabbet. The mock follows the SDK
reference, but it is not Aspire: the first real run in Aspire is the test that counts.

## JOB_INFO

Text entities on the `JOB_INFO` layer, each `SBCNC|KEY=value|KEY=value...` (split so no string passes
200 characters). Keys: `PROJECT`, `SHEET` (n/total), `MAT`, `T`, `X`, `Y`, `Z0` (material or table),
`SAFE`, `HOME` (x,y,z), `TOOL`, `TNUM`, `DIA`, `PASS`, `STEP` (fraction), `FEED` and `PLUNGE` (in/min),
`RPM`, `HOLD` (onionskin or tabs), `SKIN`, `OVER`, `SMALLFEED`, `TABW`, `TABH`, `CLIMB` (1/0), `RAMP`.
Written by `skills/shopbot-cnc-designer/scripts/vectric_export.py` (`job_info_texts`).
