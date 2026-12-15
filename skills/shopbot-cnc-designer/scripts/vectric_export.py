"""
vectric_export.py - DXF vectors and a toolpath setup sheet for Vectric (Aspire / VCarve / Cut2D).

Called by cnc_engine.py for every sheet. Writes:
    <slug>_<material>_sheet<N>.dxf   AutoCAD R12 ASCII DXF, inches, at sheet position (origin = sheet
                                     lower-left), one layer per toolpath, ready to import into a Vectric
                                     job of the same sheet size
    vectric_setup.md                 job setup and the toolpath to apply to each layer, in cut order

Layer scheme (the part after the prefix is the cut depth in inches):
    POCKET_<depth>        closed vectors to clear with a Pocket toolpath at that depth (rabbets, dados,
                          grooves, pockets, blind holes). Vectors touching a part edge are extended past
                          the edge by tool radius + 0.05 in so the bit clears the corners; rabbets that
                          meet on one part are merged into one outline so pockets never overlap.
    PROFILE_INSIDE_THRU   through holes and cutouts: Profile toolpath, Inside
    PROFILE_OUTSIDE_THRU  finished part outlines: Profile toolpath, Outside
    PART_LABELS           part names as text (reference only, no toolpath)
    SHEET_BOUNDARY        the sheet outline (reference only, no toolpath)

Standard library only.
"""
import math

EPS = 1e-6
EDGE_CLEAR = 0.05  # how far past a part edge the tool centre runs, same as the .sbp pockets

LAYER_COLOURS = {"SHEET_BOUNDARY": 8, "PART_LABELS": 7, "PROFILE_OUTSIDE_THRU": 5, "PROFILE_INSIDE_THRU": 3}


def depth_str(d):
    return f"{d:.3f}"


def pocket_layer(depth):
    return f"POCKET_{depth_str(depth)}"


# --------------------------------------------------------------------------- rectangle union

def rect_union_loops(rects):
    """Union of axis-aligned rectangles (x0,y0,x1,y1) as closed loops: outer loops CCW, holes CW."""
    q = lambda v: round(v, 6)
    rects = [tuple(q(v) for v in r) for r in rects]
    xs = sorted({r[0] for r in rects} | {r[2] for r in rects})
    ys = sorted({r[1] for r in rects} | {r[3] for r in rects})
    nx, ny = len(xs) - 1, len(ys) - 1

    def covered(i, j):
        if i < 0 or j < 0 or i >= nx or j >= ny:
            return False
        cx, cy = (xs[i] + xs[i + 1]) / 2, (ys[j] + ys[j + 1]) / 2
        return any(r[0] < cx < r[2] and r[1] < cy < r[3] for r in rects)

    cov = [[covered(i, j) for j in range(ny)] for i in range(nx)]
    c = lambda i, j: 0 <= i < nx and 0 <= j < ny and cov[i][j]
    edges = {}
    for i in range(nx):
        for j in range(ny):
            if not cov[i][j]:
                continue
            a, b, cc, d = (xs[i], ys[j]), (xs[i + 1], ys[j]), (xs[i + 1], ys[j + 1]), (xs[i], ys[j + 1])
            if not c(i, j - 1):
                edges.setdefault(a, []).append(b)
            if not c(i + 1, j):
                edges.setdefault(b, []).append(cc)
            if not c(i, j + 1):
                edges.setdefault(cc, []).append(d)
            if not c(i - 1, j):
                edges.setdefault(d, []).append(a)
    loops = []
    while edges:
        start = next(iter(edges))
        loop, cur = [start], start
        while True:
            nxt = edges[cur].pop()
            if not edges[cur]:
                del edges[cur]
            if nxt == start:
                break
            loop.append(nxt)
            cur = nxt
        loops.append(simplify(loop))
    return loops


def simplify(loop):
    """Drop collinear points from a closed rectilinear loop."""
    out = []
    n = len(loop)
    for k in range(n):
        p0, p1, p2 = loop[k - 1], loop[k], loop[(k + 1) % n]
        cross = (p1[0] - p0[0]) * (p2[1] - p1[1]) - (p1[1] - p0[1]) * (p2[0] - p1[0])
        if abs(cross) > EPS:
            out.append(p1)
    return out


# --------------------------------------------------------------------------- per-part vectors

def part_vectors(part, mat, tool, feature_rect, to_sheet):
    """Return a list of entities for one placed part, in sheet coordinates.
    Entity forms: ("poly", layer, [(x,y)...]) closed polyline, ("circle", layer, (cx,cy), r),
    ("text", layer, (x,y), height, string)."""
    T = mat["thickness"]
    L, W = part["L"], part["W"]
    ext = tool["diameter"] / 2 + EDGE_CLEAR
    sheet = lambda pts: [to_sheet(part, x, y) for x, y in pts]
    ents = []
    by_depth = {}
    for f in part["features"]:
        t = f["type"]
        if t in ("rabbet", "dado", "groove", "pocket"):
            x0, y0, x1, y1 = feature_rect(f, L, W)
            x0 = x0 - ext if x0 <= EPS else x0
            y0 = y0 - ext if y0 <= EPS else y0
            x1 = x1 + ext if x1 >= L - EPS else x1
            y1 = y1 + ext if y1 >= W - EPS else y1
            by_depth.setdefault(round(float(f["depth"]), 4), []).append((x0, y0, x1, y1))
        elif t == "hole":
            cx, cy, r = float(f["x"]), float(f["y"]), float(f["diameter"]) / 2
            depth = f.get("depth", "through")
            through = depth == "through" or float(depth) >= T - EPS
            layer = "PROFILE_INSIDE_THRU" if through else pocket_layer(float(depth))
            ents.append(("circle", layer, to_sheet(part, cx, cy), r))
        elif t == "cutout":
            x0, y0, x1, y1 = feature_rect(f, L, W)
            ents.append(("poly", "PROFILE_INSIDE_THRU", sheet([(x0, y0), (x1, y0), (x1, y1), (x0, y1)])))
    for depth, rects in sorted(by_depth.items()):
        for loop in rect_union_loops(rects):
            ents.append(("poly", pocket_layer(depth), sheet(loop)))
    ents.append(("poly", "PROFILE_OUTSIDE_THRU", sheet(part["outline"])))
    cx, cy = to_sheet(part, L / 2, W / 2)
    h = max(0.2, min(1.0, part["sh"] / 5, part["sw"] / (len(part["label"]) * 0.9)))
    ents.append(("text", "PART_LABELS", (cx, cy), h, part["label"]))
    return ents


# --------------------------------------------------------------------------- DXF R12 writer

def write_dxf(path, mat, ents):
    sx, sy = mat["sheet_x"], mat["sheet_y"]
    ents = [("poly", "SHEET_BOUNDARY", [(0, 0), (sx, 0), (sx, sy), (0, sy)])] + ents
    layers = []
    for e in ents:
        if e[1] not in layers:
            layers.append(e[1])
    out = []
    g = lambda code, val: out.extend([str(code), str(val)])
    n = lambda v: f"{v:.6f}"
    g(0, "SECTION"); g(2, "HEADER")
    g(9, "$ACADVER"); g(1, "AC1009")
    g(9, "$INSUNITS"); g(70, 1)
    g(9, "$MEASUREMENT"); g(70, 0)
    g(9, "$EXTMIN"); g(10, n(0)); g(20, n(0)); g(30, n(0))
    g(9, "$EXTMAX"); g(10, n(sx)); g(20, n(sy)); g(30, n(0))
    g(0, "ENDSEC")
    g(0, "SECTION"); g(2, "TABLES")
    g(0, "TABLE"); g(2, "LTYPE"); g(70, 1)
    g(0, "LTYPE"); g(2, "CONTINUOUS"); g(70, 0); g(3, "Solid line"); g(72, 65); g(73, 0); g(40, n(0))
    g(0, "ENDTAB")
    g(0, "TABLE"); g(2, "LAYER"); g(70, len(layers))
    pocket_cols = [1, 6, 30, 40, 2, 4]
    pi = 0
    for name in layers:
        col = LAYER_COLOURS.get(name)
        if col is None:
            col = pocket_cols[pi % len(pocket_cols)]
            pi += 1
        g(0, "LAYER"); g(2, name); g(70, 0); g(62, col); g(6, "CONTINUOUS")
    g(0, "ENDTAB")
    g(0, "ENDSEC")
    g(0, "SECTION"); g(2, "ENTITIES")
    for e in ents:
        kind, layer = e[0], e[1]
        if kind == "poly":
            g(0, "POLYLINE"); g(8, layer); g(66, 1); g(10, n(0)); g(20, n(0)); g(30, n(0)); g(70, 1)
            for x, y in e[2]:
                g(0, "VERTEX"); g(8, layer); g(10, n(x)); g(20, n(y)); g(30, n(0))
            g(0, "SEQEND"); g(8, layer)
        elif kind == "circle":
            (cx, cy), r = e[2], e[3]
            g(0, "CIRCLE"); g(8, layer); g(10, n(cx)); g(20, n(cy)); g(30, n(0)); g(40, n(r))
        elif kind == "text":
            (x, y), h, s = e[2], e[3], e[4]
            s = s.replace("\n", " ")
            g(0, "TEXT"); g(8, layer); g(10, n(x)); g(20, n(y)); g(30, n(0)); g(40, n(h)); g(1, s)
            g(72, 1); g(11, n(x)); g(21, n(y)); g(31, n(0)); g(73, 2)
    g(0, "ENDSEC")
    g(0, "EOF")
    with open(path, "w", newline="\r\n") as fh:
        fh.write("\n".join(out) + "\n")


# --------------------------------------------------------------------------- setup sheet

def write_vectric_setup(path, spec, sheets):
    """sheets: list of dicts {dxf, sbp, mat, ents}."""
    tool, cut, mc = spec["tool"], spec["cut"], spec["machine"]
    d = tool["diameter"]
    L = [f"# {spec['project']} - Vectric (Aspire / VCarve) setup", "",
         "The DXF files hold the same parts, positions and depths as the .sbp files. Import one into a",
         "Vectric job, apply the toolpaths below by layer, and post with your usual ShopBot post. Written",
         "against Aspire / VCarve 11.5; menu names are the same in 10.x-12.x.", ""]
    for s in sheets:
        mat = s["mat"]
        T = mat["thickness"]
        layers = []
        for e in s["ents"]:
            if e[1] not in layers:
                layers.append(e[1])
        pockets = sorted([l for l in layers if l.startswith("POCKET_")], key=lambda l: float(l.split("_")[1]))
        has_inside = "PROFILE_INSIDE_THRU" in layers
        through = T + cut["overcut"]
        L += [f"## `{s['dxf']}` ({mat['name']})", "",
              "### 1. Job setup", "",
              "- File > New. Job type: Single sided. Units: inches.",
              f"- Job size: X (width) {mat['sheet_x']:g}, Y (height) {mat['sheet_y']:g}, "
              f"Z (thickness) {T:g}. Measure the sheet and type the real thickness.",
              f"- Z zero: {'Material surface' if mc['z_zero'] == 'material' else 'Machine bed'}. "
              "XY datum: lower-left corner. Use offset: off.",
              "", "### 2. Import the vectors", "",
              f"- File > Import > Import Vectors, choose `{s['dxf']}`. The parts land at their sheet",
              "  positions; the SHEET_BOUNDARY rectangle should sit exactly on the job outline. If it does",
              "  not, the job size or datum is wrong: fix it rather than moving the vectors.",
              "- Do not join, weld or move vectors. Rabbet and dado vectors deliberately run "
              f"{d / 2 + EDGE_CLEAR:.3f} in past the part",
              "  edge so the bit clears the corners; welding them to the part outline would undo that.",
              "- Turn off the PART_LABELS and SHEET_BOUNDARY layers (or delete them) before toolpathing.",
              "", "### 3. Tool", "",
              f"- {tool['name']} from your tool database: diameter {d} in, pass depth {tool['pass_depth']} in, "
              f"stepover {tool['stepover'] * 100:.0f} %, spindle {mc['spindle_rpm']} RPM, feed "
              f"{tool['feed_ips'] * 60:.0f} in/min ({tool['feed_ips']} in/s), plunge "
              f"{tool['plunge_ips'] * 60:.0f} in/min ({tool['plunge_ips']} in/s), tool number {tool['number']}.",
              "", "### 4. Toolpaths, in this order", "",
              "To select a layer's vectors: right-click the layer in the Layers panel > Select All Vectors on Layer.",
              "Create each toolpath with only that layer's vectors selected.", "",
              "| # | Layer | Toolpath | Settings | Name it |",
              "|---|---|---|---|---|"]
        k = 1
        for pl in pockets:
            dep = float(pl.split("_")[1])
            L.append(f"| {k} | {pl} | Pocket | Start depth 0, cut depth {dep:g}, Offset or Raster clearance, "
                     f"climb | Pocket {dep:g} |")
            k += 1
        if cut["hold"] == "onionskin":
            rough = T - cut["skin"]
            skin = through - rough
            if has_inside:
                L.append(f"| {k} | PROFILE_INSIDE_THRU | Profile, Inside | Start depth 0, cut depth {rough:.3f}, "
                         "climb, no tabs | Inside rough |")
                k += 1
            L.append(f"| {k} | PROFILE_OUTSIDE_THRU | Profile, Outside | Start depth 0, cut depth {rough:.3f}, "
                     "climb, no tabs | Outside rough |")
            k += 1
            if has_inside:
                L.append(f"| {k} | PROFILE_INSIDE_THRU | Profile, Inside | Start depth {rough:.3f}, cut depth "
                         f"{through:.3f}, one {skin:.3f} in pass, no tabs | Inside onionskin |")
                k += 1
            L.append(f"| {k} | PROFILE_OUTSIDE_THRU | Profile, Outside | Start depth {rough:.3f}, cut depth "
                     f"{through:.3f}, one {skin:.3f} in pass, no tabs | Outside onionskin |")
        else:
            if has_inside:
                L.append(f"| {k} | PROFILE_INSIDE_THRU | Profile, Inside | Start depth 0, cut depth "
                         f"{through:.3f}, climb, tabs {cut['tab_width']} x {cut['tab_height']} in | Inside |")
                k += 1
            L.append(f"| {k} | PROFILE_OUTSIDE_THRU | Profile, Outside | Start depth 0, cut depth {through:.3f}, "
                     f"climb, tabs {cut['tab_width']} x {cut['tab_height']} in | Outside |")
        L += ["", "Notes:", ""]
        if cut["hold"] == "onionskin":
            L.append(f"- Onionskin: the rough profiles leave {cut['skin']} in of material so parts stay held "
                     f"until the final passes, which go {cut['overcut']} in into the spoilboard. Keep the "
                     "onionskin toolpaths last in the list.")
        L += [f"- Cut depth for through cuts is the material thickness + {cut['overcut']} in, typed as an "
              "absolute depth because Z zero is the material surface.",
              f"- The {d} in bit leaves a {d / 2:g} in radius in inside corners of pockets and cutouts, same as "
              "the .sbp file.",
              f"- Save Toolpaths: tick the toolpaths in order, post-processor ShopBot (inch) (or ShopBot TC inch "
              "for the ATC), Output all visible toolpaths to one file. Compare the run time and preview with "
              f"`{s['sbp']}` from this skill: they should match closely.",
              "- File > Save the job as a .crv3d (Aspire) or .crv (VCarve) to keep the toolpaths.", ""]
    with open(path, "w") as fh:
        fh.write("\n".join(L) + "\n")
