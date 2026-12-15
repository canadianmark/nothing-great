# ShopBot CNC Designer skill

A Claude skill that turns a described or photographed project into flat CNC parts with joinery, nests
them on your sheet and work area, and writes ShopBot inch `.sbp` files, SVG previews and a cut list.

```
skills/shopbot-cnc-designer/
  SKILL.md                    workflow Claude follows
  scripts/cnc_engine.py       spec JSON -> nesting, toolpaths, .sbp, .svg, cutlist.md (stdlib Python)
  scripts/verify_sbp.py       independent check of any .sbp: bounds, depth, jogs in material, run time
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
```

Always preview a new file in ShopBot's software and air-cut above the material before the first real cut.
