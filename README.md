# ShopBot CNC Designer skill

A Claude skill that turns a described or photographed project into flat CNC parts with joinery, nests
them on your sheet and work area, and writes ShopBot inch `.sbp` files, SVG previews and a cut list.

```
skills/shopbot-cnc-designer/
  SKILL.md                    workflow Claude follows
  scripts/cnc_engine.py       spec JSON -> nesting, toolpaths, .sbp, .svg, cutlist.md (stdlib Python)
  scripts/verify_sbp.py       independent check of any .sbp: bounds, depth, jogs in material, run time
  scripts/vectric_export.py   per-sheet DXF on toolpath layers + vectric_setup.md for Aspire / VCarve
  scripts/verify_dxf.py       independent check of a sheet DXF against layout.json
  references/                 spec format, joinery formulas, ShopBot file format
  examples/dartboard_case.json + dartboard_output/   worked example
```

## Install

- Claude Code (this repo): copy or symlink `skills/shopbot-cnc-designer` into `.claude/skills/`, or into
  `~/.claude/skills/` to use it in every project.
- Claude.ai / Claude desktop: zip the `shopbot-cnc-designer` folder and upload it under
  Settings > Capabilities > Skills.

## Try it

```
python3 skills/shopbot-cnc-designer/scripts/cnc_engine.py skills/shopbot-cnc-designer/examples/dartboard_case.json --out out
python3 skills/shopbot-cnc-designer/scripts/verify_sbp.py out/dart_board_case_ply34_sheet1.sbp --sheet-x 96 --sheet-y 48 --thickness 0.75
python3 skills/shopbot-cnc-designer/scripts/verify_dxf.py out/dart_board_case_ply34_sheet1.dxf
```

## Vectric Aspire / VCarve

Each sheet also gets a `.dxf` (R12, inches, sheet coordinates) with one layer per toolpath, and
`vectric_setup.md` lists the job setup and the toolpath, depth and order for each layer. See
`skills/shopbot-cnc-designer/references/vectric.md`.

The ShopBot CNC Designer gadget (`gadget/`, install `dist/ShopBot_CNC_Designer.vgadget` with Gadgets >
Install Gadget) takes that `.dxf`: it fills a settings form from the DXF's `JOB_INFO` layer, asks for
a form tool for each edge-profile layer, then creates the job, imports the vectors and builds every
toolpath by layer. `gadget/reference/` holds the hand-built Aspire job it was matched against.

Always preview a new file in ShopBot's software and air-cut above the material before the first real cut.

## Improve Prompt mod

`plugins/improve-prompt/` is a Claude Code mod: an Improve prompt button and `/improve` command that
make Claude ask questions until the goal, measurements and steps are clear before it starts. Install:

```
/plugin install improve-prompt --marketplace canadianmark/nothing-great
```

In cloud sessions opened with this repo, `/improve <your prompt>` also works without installing anything:
it comes from the repo skill in `.claude/skills/improve/`.
