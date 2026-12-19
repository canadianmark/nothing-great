"""Adds the back panel's V-groove centre lines to the 3/8 MDF sheet DXF on layer VGROOVE_90V_0.125.
The engine cannot V-carve, so these are toolpathed in Aspire (Profile ON or Quick Engrave, 90 deg V-bit, 0.125 deep)."""
import json, sys
dxf, layout = sys.argv[1], sys.argv[2]
LAYER = "VGROOVE_90V_0.125"
part = next(p for s in json.load(open(layout))["sheets"] for p in s["parts"] if p["label"].startswith("Back"))
x0, y0, L, W = part["x"], part["y"], part["length"], part["width"]
assert part["rotation"] == 0
edge = 0.372                      # panel width inside each rabbet is hidden
boards = 11
pitch = (W - 2 * edge) / boards
ys = [y0 + edge + k * pitch for k in range(1, boards)]
def pl(xa, ya, xb, yb):
    v = lambda x, y: ["0", "VERTEX", "8", LAYER, "10", f"{x:.6f}", "20", f"{y:.6f}", "30", "0.000000"]
    return ["0", "POLYLINE", "8", LAYER, "66", "1", "10", "0.000000", "20", "0.000000", "30", "0.000000", "70", "0"] + v(xa, ya) + v(xb, yb) + ["0", "SEQEND", "8", LAYER]
lines = open(dxf).read().split("\n")
if any(l == LAYER for l in lines):
    sys.exit("already added")
# layer table entry
i = lines.index("LAYER", lines.index("TABLE"))  # first LAYER after a TABLE header
t = [k for k in range(len(lines) - 1) if lines[k] == "TABLE" and lines[k + 2] == "LAYER"][0]
lines[t + 4] = str(int(lines[t + 4]) + 1)
lines[t + 5:t + 5] = ["0", "LAYER", "2", LAYER, "70", "0", "62", "5", "6", "CONTINUOUS"]
ent = lines.index("ENTITIES")
end = lines.index("ENDSEC", ent)
add = []
for y in ys:
    add += pl(x0, y, x0 + L, y)
lines[end - 1:end - 1] = add
open(dxf, "w").write("\n".join(lines))
print(f"{len(ys)} grooves, pitch {pitch:.4f}, y = " + ", ".join(f"{y - y0:.3f}" for y in ys))
