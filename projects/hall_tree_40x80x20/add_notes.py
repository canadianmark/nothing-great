"""Adds the assembly notes from design.json to every sheet DXF as TEXT on layer ASSEMBLY_NOTES,
placed just right of the sheet boundary (outside the cut area, no toolpath), and writes cnc/assembly_notes.txt."""
import glob, json, textwrap, sys
LAYER, H, GAP, WRAP = "ASSEMBLY_NOTES", 0.3, 0.45, 64
spec = json.load(open("design.json"))
notes = [f"{spec['project'].upper()} - ASSEMBLY NOTES (reference only, no toolpath)", ""]
for i, a in enumerate(spec["assembly"], 1):
    w = textwrap.wrap(a, WRAP)
    notes += [f"{i:2d}. {w[0]}"] + [f"    {x}" for x in w[1:]]
open("cnc/assembly_notes.txt", "w").write("\r\n".join(notes) + "\r\n")
assert all(ord(c) < 128 for c in "".join(notes)), "non-ASCII text"
for dxf in sorted(glob.glob("cnc/*_sheet*.dxf")):
    lines = open(dxf).read().split("\n")
    if LAYER in lines:
        continue
    t = [k for k in range(len(lines) - 2) if lines[k] == "TABLE" and lines[k + 2] == "LAYER"][0]
    lines[t + 4] = str(int(lines[t + 4]) + 1)
    lines[t + 5:t + 5] = ["0", "LAYER", "2", LAYER, "70", "0", "62", "3", "6", "CONTINUOUS"]
    sx = 48.0 if "_ply38_" in dxf else 96.0
    sy = 24.0 if "_ply38_" in dxf else 48.0
    x, y = sx + 2.0, sy - H
    ent = []
    for n in notes:
        if n:
            ent += ["0", "TEXT", "8", LAYER, "10", f"{x:.6f}", "20", f"{y:.6f}", "30", "0.000000", "40", f"{H:.6f}", "1", n]
        y -= GAP
    end = lines.index("ENDSEC", lines.index("ENTITIES"))
    lines[end - 1:end - 1] = ent
    open(dxf, "w").write("\n".join(lines))
    print(dxf, len([n for n in notes if n]), "text lines")
