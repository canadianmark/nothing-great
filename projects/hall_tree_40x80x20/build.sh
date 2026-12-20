#!/bin/bash
# Rebuild all hall tree outputs. Usage: ./build.sh <shopbot-cnc-designer skill dir>
set -e
cd "$(dirname "$0")"
SKILL="${1:?skill dir}"
python3 make_spec.py >/dev/null
rm -rf cnc
python3 "$SKILL/scripts/cnc_engine.py" design.json --out cnc
for f in cnc/*.dxf; do python3 "$SKILL/scripts/verify_dxf.py" "$f" --tool 0.25 | tail -1; done   # verify before the extra layers
python3 add_vgrooves.py cnc/hall_tree_40x80x20_mdf38_sheet1.dxf cnc/layout.json
python3 add_notes.py
cat vgroove_note.md >> cnc/vectric_setup.md
rm -f hall_tree_40x80x20_plans.zip && zip -qr hall_tree_40x80x20_plans.zip cnc dado_test design.json README.md
