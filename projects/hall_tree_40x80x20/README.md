# Hall Tree 40 x 80 x 20 (MDF)

- `dado_test/` - blind dado and back rabbet fit test. Cut this first.
- Back is split behind the cubby shelf: V-grooved 3/8 MDF below, 3/8 plywood behind the cubby (wall anchor). Plywood thickness assumed 0.375; re-measure.
- `make_spec.py` - every dimension, derived from the measured thicknesses and the golden ratio; writes `design.json` and `dims.json`.
- `add_vgrooves.py` - adds the back panel V-groove lines to the 3/8 sheet DXF after the engine runs.
- `cnc/` - .sbp, .dxf and .svg per sheet, `cutlist.md`, `vectric_setup.md`.

Rebuild: `python3 make_spec.py && python3 <skill>/scripts/cnc_engine.py design.json --out cnc && python3 add_vgrooves.py cnc/hall_tree_40x80x20_mdf38_sheet1.dxf cnc/layout.json`, then re-append the V-groove note to `cnc/vectric_setup.md`.
