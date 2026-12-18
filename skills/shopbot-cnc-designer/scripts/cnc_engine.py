#!/usr/bin/env python3
"""
cnc_engine.py - turn a CNC design spec (JSON) into nested sheets and ShopBot (inch) .sbp files.

Usage:
    python3 cnc_engine.py SPEC.json --out OUTDIR

For every material and sheet it writes:
    <slug>_<material>_sheet<N>.sbp   ShopBot toolpath file (inch, Vectric "ShopBot (inch)" style)
    <slug>_<material>_sheet<N>.svg   nesting layout preview (parts, features, tabs)
    <slug>_<material>_sheet<N>.dxf   vectors on toolpath layers for Vectric Aspire / VCarve, with the job
                                     settings on its JOB_INFO layer for the ShopBot CNC Designer gadget
plus:
    vectric_setup.md                 Vectric job setup and toolpath per layer
    cutlist.md                       parts, sizes, features, sheet assignment, setup notes
    layout.json                      machine-readable placement data

Conventions (all inches):
    * Part-local coordinates: origin at the part's lower-left corner, x along "length",
      y along "width". The face you look at is the face that gets machined (face-up on the table).
    * Sheet coordinates: origin at the sheet's lower-left corner = ShopBot X0 Y0.
    * Z zero at the material surface (default) or table surface; ShopBot Z is positive up.
    * Speeds are ShopBot move speeds in INCHES PER SECOND (MS command), not ipm.

Standard library only, so it runs anywhere Python 3.8+ runs.
"""
import argparse
import copy
import json
import math
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import vectric_export  # noqa: E402

EPS = 1e-6

DEFAULTS = {
    "project": "CNC Project",
    "machine": {
        "work_x": 96.0, "work_y": 48.0,
        "safe_z": 0.25, "home_z": 3.0, "home_x": 0.0, "home_y": 0.0,
        "spindle_rpm": 18000, "z_zero": "material", "atc": True, "spindle_warmup_s": 2,
    },
    "tool": {
        "name": "Mortise Compression End Mill (0.25 inch)  Amana", "number": 1, "diameter": 0.25,
        "pass_depth": 0.125, "feed_ips": 167.0 / 60.0, "plunge_ips": 0.8, "stepover": 0.4,
    },
    "cut": {
        "overcut": 0.01, "sheet_margin": 0.5, "part_gap": 0.25,
        "hold": "onionskin",           # "onionskin" or "tabs"
        "skin": 0.02,                  # onionskin thickness left until the final pass
        "tab_width": 0.5, "tab_height": 0.125, "tabs": "auto",
        "climb": True, "allow_rotation": False,
        "small_part_width": 6.0,       # parts this narrow or narrower count as small
        "small_skin_feed_ipm": 98.0,   # feed for onionskin final passes on small parts and holes
        "ramp_distance": 4.0,          # Vectric profile ramp length (the .sbp plunges straight)
    },
    "materials": {
        "ply": {"name": "3/4 in Plywood", "thickness": 0.69, "sheet_x": 96.0, "sheet_y": 48.0, "grain": "x"},
    },
}


class SpecError(Exception):
    pass


# --------------------------------------------------------------------------- spec handling

def merge(base, over):
    out = copy.deepcopy(base)
    for k, v in over.items():
        if isinstance(v, dict) and isinstance(out.get(k), dict) and k != "materials":
            out[k] = merge(out[k], v)
        else:
            out[k] = copy.deepcopy(v)
    return out


def slugify(s):
    return re.sub(r"[^a-z0-9]+", "_", s.lower()).strip("_") or "part"


def build_outline(p):
    """Return a CCW polygon (list of (x,y)) for a part, shifted so its bbox starts at 0,0."""
    if "outline" not in p:
        L, W = float(p["length"]), float(p["width"])
        return [(0.0, 0.0), (L, 0.0), (L, W), (0.0, W)], True
    pts = []
    for item in p["outline"]:
        if isinstance(item, dict) and "arc" in item:
            cx, cy, r, a0, a1 = [float(v) for v in item["arc"]]
            sweep = math.radians(a1 - a0)
            n = max(4, int(math.ceil(abs(sweep) / arc_step(r))))
            for i in range(n + 1):
                a = math.radians(a0) + sweep * i / n
                pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
        else:
            pts.append((float(item[0]), float(item[1])))
    pts = dedupe(pts)
    if len(pts) < 3:
        raise SpecError(f"part '{p['name']}': outline needs at least 3 points")
    if signed_area(pts) < 0:
        pts.reverse()
    mx, my = min(x for x, _ in pts), min(y for _, y in pts)
    return [(x - mx, y - my) for x, y in pts], False


def expand_parts(spec):
    mats = spec["materials"]
    first_mat = next(iter(mats))
    insts = []
    for p in spec["parts"]:
        if "name" not in p:
            raise SpecError("every part needs a name")
        mat = p.get("material", first_mat)
        if mat not in mats:
            raise SpecError(f"part '{p['name']}' uses unknown material '{mat}'")
        outline, is_rect = build_outline(p)
        L = max(x for x, _ in outline)
        W = max(y for _, y in outline)
        qty = int(p.get("qty", 1))
        for i in range(qty):
            insts.append({
                "name": p["name"],
                "label": f"{p['name']} {i + 1}/{qty}" if qty > 1 else p["name"],
                "L": L, "W": W, "outline": outline, "is_rect": is_rect,
                "features": p.get("features", []),
                "grain": p.get("grain", "length"),
                "material": mat,
                "tabs": p.get("tabs"),
            })
    return insts


# --------------------------------------------------------------------------- geometry helpers

def arc_step(r, tol=0.001):
    if r <= tol:
        return math.pi / 4
    return max(2 * math.acos(max(-1.0, 1 - tol / r)), math.radians(2))


def signed_area(pts):
    a = 0.0
    for i in range(len(pts)):
        x1, y1 = pts[i]
        x2, y2 = pts[(i + 1) % len(pts)]
        a += x1 * y2 - x2 * y1
    return a / 2


def dedupe(pts):
    out = []
    for p in pts:
        if not out or math.hypot(p[0] - out[-1][0], p[1] - out[-1][1]) > 1e-5:
            out.append(p)
    if len(out) > 1 and math.hypot(out[0][0] - out[-1][0], out[0][1] - out[-1][1]) < 1e-5:
        out.pop()
    return out


def offset_polygon(pts, d):
    """Offset a CCW simple polygon outward by d (miter joins, bevel past 4x miter)."""
    n = len(pts)
    lines = []
    for i in range(n):
        x1, y1 = pts[i]
        x2, y2 = pts[(i + 1) % n]
        L = math.hypot(x2 - x1, y2 - y1)
        nx, ny = (y2 - y1) / L, -(x2 - x1) / L  # outward normal for CCW
        lines.append(((x1 + nx * d, y1 + ny * d), (x2 + nx * d, y2 + ny * d)))
    out = []
    for i in range(n):
        (a1, a2), (b1, b2) = lines[i - 1], lines[i]
        dax, day = a2[0] - a1[0], a2[1] - a1[1]
        dbx, dby = b2[0] - b1[0], b2[1] - b1[1]
        den = dax * dby - day * dbx
        if abs(den) < 1e-9:
            out.append(b1)
            continue
        t = ((b1[0] - a1[0]) * dby - (b1[1] - a1[1]) * dbx) / den
        px, py = a1[0] + dax * t, a1[1] + day * t
        vx, vy = pts[i]
        if math.hypot(px - vx, py - vy) > 4 * abs(d):
            out.extend([a2, b1])  # bevel very sharp corners
        else:
            out.append((px, py))
    return dedupe(out)


def circle_pts(cx, cy, r, ccw=True, start_angle=0.0):
    n = max(24, int(math.ceil(2 * math.pi / arc_step(r))))
    s = 1 if ccw else -1
    return [(cx + r * math.cos(start_angle + s * 2 * math.pi * i / n),
             cy + r * math.sin(start_angle + s * 2 * math.pi * i / n)) for i in range(n + 1)]


def through_levels(T, tool, cut):
    """Z levels for a through cut: tabs mode goes straight to full depth; onionskin mode stops
    'skin' above the bottom and then takes one final pass to full depth + overcut."""
    full = -(T + cut["overcut"])
    if cut["hold"] == "onionskin":
        return depth_levels(T - cut["skin"], tool["pass_depth"]) + [full]
    return depth_levels(T + cut["overcut"], tool["pass_depth"])


def depth_levels(total, pass_depth):
    n = max(1, int(math.ceil(total / pass_depth - 1e-9)))
    return [-total * (k + 1) / n for k in range(n)]


# --------------------------------------------------------------------------- toolpaths (part-local)
# A toolpath op is {"kind", "desc", "strokes"}; a stroke is a list of (x, y, z) with z <= 0 measured
# from the material surface. The emitter jogs to the first point at safe Z, plunges, feeds through
# the rest, and stays down if the next stroke starts where the last one ended.

def feature_ops(part, mat, tool, cut):
    T = mat["thickness"]
    r = tool["diameter"] / 2
    L, W = part["L"], part["W"]
    ops = []
    for f in part["features"]:
        ftype = f.get("type")
        label = f.get("label", ftype)
        desc = f"{part['label']} - {label}"
        if ftype == "edge_profile":
            depth = float(f.get("depth", 0))
            if depth <= 0 or depth >= T - EPS:
                raise SpecError(f"{desc}: edge_profile depth must be between 0 and the thickness {T}")
            if str(f.get("side", "outside")).lower() not in ("outside", "inside", "on"):
                raise SpecError(f"{desc}: edge_profile side must be outside, inside or on")
            continue  # cut in Vectric with a form tool; the .sbp has no form-tool moves
        if ftype == "hole":
            hx, hy, hr = float(f["x"]), float(f["y"]), float(f["diameter"]) / 2
            bbox = (hx - hr, hy - hr, hx + hr, hy + hr)
        elif ftype in ("rabbet", "dado", "groove", "pocket", "cutout"):
            bbox = feature_rect(f, L, W)
        else:
            raise SpecError(f"{part['label']}: unknown feature type '{ftype}'")
        if bbox[0] < -EPS or bbox[1] < -EPS or bbox[2] > L + EPS or bbox[3] > W + EPS or \
                bbox[2] <= bbox[0] or bbox[3] <= bbox[1]:
            raise SpecError(f"{desc}: feature extends outside the {L:.3f} x {W:.3f} part (x {bbox[0]:.3f}..{bbox[2]:.3f}, "
                            f"y {bbox[1]:.3f}..{bbox[3]:.3f})")
        if ftype in ("rabbet", "dado", "groove", "pocket"):
            x0, y0, x1, y1 = feature_rect(f, L, W)
            depth = float(f["depth"])
            if depth >= T - EPS:
                raise SpecError(f"{desc}: depth {depth} is not less than material thickness {T}; use a cutout")
            ops.append({"kind": "pocket", "desc": desc,
                        "strokes": pocket_rect(x0, y0, x1, y1, L, W, depth, tool, desc)})
        elif ftype == "hole":
            cx, cy, dia = float(f["x"]), float(f["y"]), float(f["diameter"])
            depth = f.get("depth", "through")
            through = depth == "through" or float(depth) >= T - EPS
            if through:
                ops.append({"kind": "inside", "desc": desc,
                            "strokes": circle_cutout(cx, cy, dia, through_levels(T, tool, cut), tool, cut, desc)})
            else:
                ops.append({"kind": "pocket", "desc": desc,
                            "strokes": circle_pocket(cx, cy, dia, float(depth), tool, desc)})
        elif ftype == "cutout":
            x0, y0, x1, y1 = feature_rect(f, L, W)
            ops.append({"kind": "inside", "desc": desc,
                        "strokes": rect_cutout(x0, y0, x1, y1, through_levels(T, tool, cut), tool, cut, desc)})
        else:
            raise SpecError(f"{part['label']}: unknown feature type '{ftype}'")
    return ops


def feature_rect(f, L, W):
    """Rectangle (x0,y0,x1,y1) in part coords for rabbet/dado/groove/pocket/cutout features."""
    t = f["type"]
    if t == "rabbet":
        w = float(f["width"])
        edge = f["edge"]
        return {"x_min": (0, 0, w, W), "x_max": (L - w, 0, L, W),
                "y_min": (0, 0, L, w), "y_max": (0, W - w, L, W)}[edge]
    if t in ("dado", "groove"):
        w = float(f["width"])
        pos = float(f["at"])  # distance from part origin to the near edge of the slot
        start, end = float(f.get("start", 0)), f.get("end")
        if f.get("axis", "y") == "y":  # slot runs across the width (parallel to y)
            end = W if end is None else float(end)
            return (pos, start, pos + w, end)
        end = L if end is None else float(end)
        return (start, pos, end, pos + w)
    return (float(f["x"]), float(f["y"]), float(f["x"]) + float(f["w"]), float(f["y"]) + float(f["h"]))


def pocket_rect(x0, y0, x1, y1, L, W, depth, tool, desc):
    r = tool["diameter"] / 2
    over = 0.05  # how far the tool centre runs past an open (part-edge) side
    cx0 = x0 - over if x0 <= EPS else x0 + r
    cx1 = x1 + over if x1 >= L - EPS else x1 - r
    cy0 = y0 - over if y0 <= EPS else y0 + r
    cy1 = y1 + over if y1 >= W - EPS else y1 - r
    if cx1 < cx0 - EPS or cy1 < cy0 - EPS:
        raise SpecError(f"{desc}: feature is narrower than the {tool['diameter']} in tool")
    cx1, cy1 = max(cx1, cx0), max(cy1, cy0)
    step = tool["stepover"] * tool["diameter"]
    horiz = (cx1 - cx0) >= (cy1 - cy0)
    a0, a1, b0, b1 = (cx0, cx1, cy0, cy1) if horiz else (cy0, cy1, cx0, cx1)
    nlines = max(1, int(math.ceil((b1 - b0) / step - 1e-9))) + 1 if b1 - b0 > EPS else 1
    zig = []
    for i in range(nlines):
        b = b0 + (b1 - b0) * i / (nlines - 1) if nlines > 1 else b0
        seg = [(a0, b), (a1, b)] if i % 2 == 0 else [(a1, b), (a0, b)]
        zig.extend(seg if horiz else [(q, p) for p, q in seg])
    ex, ey = zig[-1]
    corners = [(cx0, cy0), (cx1, cy0), (cx1, cy1), (cx0, cy1)]
    k = min(range(4), key=lambda i: math.hypot(corners[i][0] - ex, corners[i][1] - ey))
    perim = [corners[(k + i) % 4] for i in range(5)] if (cx1 - cx0 > EPS and cy1 - cy0 > EPS) else []
    path = dedupe_open(zig + perim)
    return [[(x, y, z) for x, y in path] for z in depth_levels(depth, tool["pass_depth"])]


def dedupe_open(pts):
    out = []
    for p in pts:
        if not out or math.hypot(p[0] - out[-1][0], p[1] - out[-1][1]) > 1e-6:
            out.append(p)
    return out


def circle_cutout(cx, cy, dia, levels, tool, cut, desc):
    r = tool["diameter"] / 2
    pr = dia / 2 - r
    if pr < -EPS:
        raise SpecError(f"{desc}: hole diameter {dia} is smaller than the tool")
    if pr <= 0.001:  # drill
        return [[(cx, cy, z)] for z in levels]
    loop = circle_pts(cx, cy, pr, ccw=cut["climb"])
    return [[(x, y, z) for x, y in loop] for z in levels]


def circle_pocket(cx, cy, dia, depth, tool, desc):
    r = tool["diameter"] / 2
    rmax = dia / 2 - r
    if rmax < -EPS:
        raise SpecError(f"{desc}: pocket diameter {dia} is smaller than the tool")
    step = tool["stepover"] * tool["diameter"]
    radii = []
    rr = rmax
    while rr > step * 0.5:
        radii.append(rr)
        rr -= step
    radii.reverse()
    path = [(cx, cy)]
    for rad in radii:
        path.extend(circle_pts(cx, cy, rad, ccw=True))
    return [[(x, y, z) for x, y in path] for z in depth_levels(depth, tool["pass_depth"])]


def rect_cutout(x0, y0, x1, y1, levels, tool, cut, desc):
    r = tool["diameter"] / 2
    a0, b0, a1, b1 = x0 + r, y0 + r, x1 - r, y1 - r
    if a1 <= a0 or b1 <= b0:
        raise SpecError(f"{desc}: cutout is smaller than the tool")
    loop = [(a0, b0), (a1, b0), (a1, b1), (a0, b1), (a0, b0)]  # CCW = climb on an inside cut
    if not cut["climb"]:
        loop.reverse()
    return [[(x, y, z) for x, y in loop] for z in levels]


def outside_profile(part, mat, tool, cut):
    T = mat["thickness"]
    r = tool["diameter"] / 2
    path = offset_polygon(part["outline"], r)  # CCW
    if cut["climb"]:
        path = list(reversed(path))  # CW around the outside = climb with a CW spindle
    # start at the corner nearest the sheet origin side of the part; the plunge is in the kerf,
    # outside the finished part, so starting on a corner leaves no mark and keeps edges whole for tabs
    k = min(range(len(path)), key=lambda i: (path[i][0] + path[i][1]))
    loop = dedupe_open(path[k:] + path[:k] + [path[k]])
    z_tab = -(T - cut["tab_height"])
    tabs = place_tabs(loop, part, tool, cut) if cut["hold"] == "tabs" else []
    strokes = []
    for z in through_levels(T, tool, cut):
        if tabs and z < z_tab - EPS:
            strokes.append(apply_tabs(loop, tabs, z, z_tab))
        else:
            strokes.append([(x, y, z) for x, y in loop])
    return {"kind": "outside", "desc": f"{part['label']} - profile", "strokes": strokes, "tabs": tabs}


def place_tabs(loop, part, tool, cut):
    """Return tab intervals [(d0, d1)] as distances along the closed loop."""
    setting = part["tabs"] if part["tabs"] is not None else cut["tabs"]
    if setting in (False, 0, "none"):
        return []
    seglen = [math.dist(loop[i], loop[i + 1]) for i in range(len(loop) - 1)]
    P = sum(seglen)
    if setting == "auto" or setting is True:
        count = 0 if P < 6 else max(2 if P < 20 else 4, int(round(P / 18)))
    else:
        count = int(setting)
    if count == 0:
        return []
    span = cut["tab_width"] + tool["diameter"]
    starts = [sum(seglen[:i]) for i in range(len(seglen))]
    long_segs = [i for i, s in enumerate(seglen) if s >= span + 1.0]
    centres = []
    if long_segs:
        total = sum(seglen[i] for i in long_segs)
        alloc = {i: count * seglen[i] / total for i in long_segs}
        whole = {i: int(math.floor(v)) for i, v in alloc.items()}
        rem = count - sum(whole.values())
        for i in sorted(long_segs, key=lambda i: alloc[i] - whole[i], reverse=True)[:rem]:
            whole[i] += 1
        for i, k in whole.items():
            for j in range(k):
                centres.append(starts[i] + seglen[i] * (j + 1) / (k + 1))
    else:
        centres = [P * (j + 0.5) / count for j in range(count)]
    ivs = []
    for c in sorted(centres):
        d0, d1 = max(c - span / 2, 0.05), min(c + span / 2, P - 0.05)
        if d1 > d0:
            ivs.append((d0, d1))
    return ivs


def apply_tabs(loop, tabs, z_cut, z_tab):
    out = [(loop[0][0], loop[0][1], z_cut)]
    d = 0.0
    bounds = sorted({b for iv in tabs for b in iv})
    def in_tab(dist):
        return any(a < dist < b for a, b in tabs)
    z = z_cut
    for i in range(len(loop) - 1):
        (x1, y1), (x2, y2) = loop[i], loop[i + 1]
        sl = math.dist(loop[i], loop[i + 1])
        for b in bounds:
            if d < b < d + sl:
                t = (b - d) / sl
                px, py = x1 + (x2 - x1) * t, y1 + (y2 - y1) * t
                out.append((px, py, z))
                z = z_tab if in_tab(b + 1e-7) else z_cut
                out.append((px, py, z))
        d += sl
        out.append((x2, y2, z))
    return out


# --------------------------------------------------------------------------- nesting (MaxRects BSSF)

class Bin:
    def __init__(self, w, h):
        self.w, self.h = w, h
        self.free = [(0.0, 0.0, w, h)]
        self.placed = []

    def find(self, w, h):
        best = None
        for fx, fy, fw, fh in self.free:
            if w <= fw + EPS and h <= fh + EPS:
                score = (min(fw - w, fh - h), max(fw - w, fh - h), fy, fx)
                if best is None or score < best[0]:
                    best = (score, fx, fy)
        return best

    def place(self, x, y, w, h):
        new_free = []
        for fx, fy, fw, fh in self.free:
            if x >= fx + fw - EPS or x + w <= fx + EPS or y >= fy + fh - EPS or y + h <= fy + EPS:
                new_free.append((fx, fy, fw, fh))
                continue
            if x > fx + EPS:
                new_free.append((fx, fy, x - fx, fh))
            if x + w < fx + fw - EPS:
                new_free.append((x + w, fy, fx + fw - x - w, fh))
            if y > fy + EPS:
                new_free.append((fx, fy, fw, y - fy))
            if y + h < fy + fh - EPS:
                new_free.append((fx, y + h, fw, fy + fh - y - h))
        self.free = [r for i, r in enumerate(new_free)
                     if not any(j != i and contains(o, r) and (o != r or j < i) for j, o in enumerate(new_free))]
        self.placed.append((x, y, w, h))


def contains(a, b):
    return (b[0] >= a[0] - EPS and b[1] >= a[1] - EPS and
            b[0] + b[2] <= a[0] + a[2] + EPS and b[1] + b[3] <= a[1] + a[3] + EPS)


def allowed_rotations(part, mat, cut):
    mg, pg = mat.get("grain", "x"), part["grain"]
    if mg in ("none", None) or pg == "any":
        return [0, 90]
    if cut["allow_rotation"]:
        return [0, 90]
    along_x = (pg == "length") == (mg == "x")
    return [0] if along_x else [90]


def nest(parts, mat, machine, tool, cut, warnings):
    ux, uy = min(mat["sheet_x"], machine["work_x"]), min(mat["sheet_y"], machine["work_y"])
    if mat["sheet_x"] > machine["work_x"] + EPS or mat["sheet_y"] > machine["work_y"] + EPS:
        warnings.append(f"{mat['name']}: sheet {mat['sheet_x']}x{mat['sheet_y']} is larger than the work area "
                        f"{machine['work_x']}x{machine['work_y']}; parts are nested inside {ux}x{uy} from X0 Y0. "
                        "Trim the sheet or keep the excess off the machinable area.")
    m, c = cut["sheet_margin"], tool["diameter"] + cut["part_gap"]
    if m < tool["diameter"] + 0.05:
        warnings.append("sheet_margin is less than the tool diameter + 0.05 in; edge cuts may run off the sheet")
    bw, bh, off = ux - 2 * m + c, uy - 2 * m + c, m - c / 2
    order = sorted(parts, key=lambda p: (max(p["L"], p["W"]), p["L"] * p["W"]), reverse=True)
    bins = []
    for p in order:
        rots = allowed_rotations(p, mat, cut)
        placed = False
        for b in bins:
            if try_place(b, p, rots, c, off):
                placed = True
                break
        if not placed:
            b = Bin(bw, bh)
            if not try_place(b, p, rots, c, off):
                raise SpecError(f"'{p['label']}' ({p['L']:.3f} x {p['W']:.3f}) does not fit the usable area "
                                f"{ux - 2 * m:.3f} x {uy - 2 * m:.3f} with the allowed grain orientation")
            bins.append(b)
    return bins


def try_place(b, p, rots, c, off):
    best = None
    for rot in rots:
        w, h = (p["L"], p["W"]) if rot == 0 else (p["W"], p["L"])
        hit = b.find(w + c, h + c)
        if hit and (best is None or hit[0] < best[0]):
            best = (hit[0], hit[1], hit[2], rot, w, h)
    if not best:
        return False
    _, x, y, rot, w, h = best
    b.place(x, y, w + c, h + c)
    p["rot"], p["ox"], p["oy"] = rot, x + c / 2 + off, y + c / 2 + off
    p["sw"], p["sh"] = w, h
    b.placed[-1] = p
    return True


def to_sheet(p, x, y):
    if p["rot"] == 0:
        return p["ox"] + x, p["oy"] + y
    return p["ox"] + (p["W"] - y), p["oy"] + x


# --------------------------------------------------------------------------- ordering and emission

def order_ops(ops):
    """Pockets first, then inside cutouts, then outside profiles (smallest parts first), then, in
    onionskin mode, every final skin pass (holes first, then parts) so the sheet stays one piece
    under the vacuum until the very end."""
    out = []
    pos = (0.0, 0.0)
    for kind in ("pocket", "inside"):
        group = [o for o in ops if o["kind"] == kind]
        while group:
            o = min(group, key=lambda o: math.dist(pos, o["strokes"][0][0][:2]))
            group.remove(o)
            out.append(o)
            pos = o["strokes"][-1][-1][:2]
    outs = sorted([o for o in ops if o["kind"] == "outside"], key=lambda o: o["area"])
    skins = [o for o in ops if o["kind"] == "skin"]
    skins = sorted([o for o in skins if not o["outer"]], key=lambda o: o["area"]) + \
        sorted([o for o in skins if o["outer"]], key=lambda o: o["area"])
    return out + outs + skins


def fmt(v):
    return f"{v:.6f}"


def num(v):
    return f"{v:g}"


def write_sbp(path, spec, mat, sheet_no, sheet_total, ops):
    """Write a .sbp laid out like the ShopBot (inch) post in Vectric VCarve/Aspire/PartWorks."""
    mc, tool, cut = spec["machine"], spec["tool"], spec["cut"]
    T = mat["thickness"]
    zoff = 0.0 if mc["z_zero"] == "material" else T
    safe = mc["safe_z"] + zoff
    home_z = mc["home_z"] + zoff
    xs = [p[0] for o in ops for s in o["strokes"] for p in s]
    ys = [p[1] for o in ops for s in o["strokes"] for p in s]
    zs = [p[2] + zoff for o in ops for s in o["strokes"] for p in s]
    zname = "Material Surface" if mc["z_zero"] == "material" else "Table Surface"
    L = []
    w = L.append
    w("'----------------------------------------------------------------")
    w("'SHOPBOT ROUTER FILE IN INCHES")
    w("'GENERATED BY shopbot-cnc-designer")
    w(f"'Minimum extent in X = {min(xs):.3f} Minimum extent in Y = {min(ys):.3f} Minimum extent in Z = {min(zs):.3f}")
    w(f"'Maximum extent in X = {max(xs):.3f} Maximum extent in Y = {max(ys):.3f} Maximum extent in Z = {max(zs):.3f}")
    w(f"'Length of material in X = {mat['sheet_x']:.3f}")
    w(f"'Length of material in Y = {mat['sheet_y']:.3f}")
    w(f"'Depth of material in Z = {T:.3f}")
    w(f"'Home Position Information = Bottom Left Corner, {zname} ")
    w(f"'Home X = {fmt(mc['home_x'])} Home Y = {fmt(mc['home_y'])} Home Z = {fmt(home_z)}")
    w(f"'Rapid clearance gap or Safe Z = {mc['safe_z']:.3f}")
    w("'UNITS:Inches")
    w(f"'Project = {spec['project']}   Sheet {sheet_no} of {sheet_total}   Material = {mat['name']}")
    w("'")
    w("IF %(25)=1 THEN GOTO UNIT_ERROR\t'check to see software is set to standard")
    w("SA                             \t'Set program to absolute coordinate mode")
    w("CN, 90")
    w("'New Path")
    w(f"'Toolpath Name = {spec['project']} sheet {sheet_no}")
    w(f"'Tool Name   = {tool['name']}")
    w("")
    w(f"&PWSafeZ = {mc['safe_z']:.3f}")
    w(f"&PWZorigin = {zname}")
    w(f"&PWMaterial = {T:.3f}")
    w(f"'&ToolName = \"{tool['name']}\"")
    w(f"&Tool ={tool['number']}           'Tool number to change to")
    if mc["atc"]:
        w("C9                   'Change tool")
    w(f"TR,{int(mc['spindle_rpm'])}               'Set spindle RPM")
    w("C6                   'Spindle on")
    w(f"PAUSE {int(mc['spindle_warmup_s'])}")
    w("'")
    w(f"MS,{num(tool['feed_ips'])},{num(tool['plunge_ips'])}")
    w(f"JZ,{fmt(home_z)}")
    cur = None
    last_desc = None
    slow_ips = cut["small_skin_feed_ipm"] / 60.0
    feed_now = tool["feed_ips"]
    for o in ops:
        want = min(slow_ips, tool["feed_ips"]) if o.get("small") else tool["feed_ips"]
        if abs(want - feed_now) > 1e-9:
            if cur is not None:
                w(f"J3,{fmt(cur[0])},{fmt(cur[1])},{fmt(safe)}")
                cur = None
            w(f"'Feed for {'small-part onionskin passes' if o.get('small') else 'remaining passes'}: "
              f"{want * 60:.0f} in/min")
            w(f"MS,{want:.3f},{num(tool['plunge_ips'])}")
            feed_now = want
        for s in o["strokes"]:
            x, y, z = s[0]
            continuing = cur is not None and math.dist(cur[:2], (x, y)) < 1e-5 and z <= cur[2] + 1e-9
            if not continuing:
                if cur is not None:
                    w(f"J3,{fmt(cur[0])},{fmt(cur[1])},{fmt(safe)}")
                if o["desc"] != last_desc:
                    w(f"'{o['kind'].upper()}: {o['desc']}")
                    last_desc = o["desc"]
                w(f"J3,{fmt(x)},{fmt(y)},{fmt(safe)}")
            w(f"M3,{fmt(x)},{fmt(y)},{fmt(z + zoff)}")
            for x, y, z in s[1:]:
                w(f"M3,{fmt(x)},{fmt(y)},{fmt(z + zoff)}")
            cur = s[-1]
    w(f"J3,{fmt(cur[0])},{fmt(cur[1])},{fmt(safe)}")
    w(f"JZ,{fmt(home_z)}")
    w(f"J3,{fmt(mc['home_x'])},{fmt(mc['home_y'])},{fmt(home_z)}")
    w("'")
    w("'Turning router OFF")
    w("C7")
    w("END")
    w("'")
    w("'")
    w("UNIT_ERROR:")
    w("CN, 91                            'Run file explaining unit error")
    w("END")
    with open(path, "w", newline="\r\n") as fh:  # ShopBot control software is Windows-based
        fh.write("\n".join(L) + "\n")


# --------------------------------------------------------------------------- previews and reports

def write_svg(path, spec, mat, sheet_no, parts, ops):
    sx, sy = mat["sheet_x"], mat["sheet_y"]
    scale = 12.0
    W, H = sx * scale + 40, sy * scale + 60
    def X(x):
        return 20 + x * scale
    def Y(y):
        return 40 + (sy - y) * scale
    o = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{W:.0f}" height="{H:.0f}" '
         f'viewBox="0 0 {W:.0f} {H:.0f}" font-family="Helvetica,Arial,sans-serif">',
         f'<rect width="100%" height="100%" fill="#ffffff"/>',
         f'<text x="20" y="24" font-size="15" fill="#222">{esc(spec["project"])} - {esc(mat["name"])} - '
         f'sheet {sheet_no} ({sx:g} x {sy:g} in, X right, Y up, origin lower-left)</text>',
         f'<rect x="{X(0)}" y="{Y(sy)}" width="{sx * scale}" height="{sy * scale}" fill="#f3ead8" stroke="#8a7a5c"/>']
    ux, uy = min(sx, spec["machine"]["work_x"]), min(sy, spec["machine"]["work_y"])
    if ux < sx or uy < sy:
        o.append(f'<rect x="{X(0)}" y="{Y(uy)}" width="{ux * scale}" height="{uy * scale}" fill="none" '
                 f'stroke="#c0392b" stroke-dasharray="6 4"/>')
    for p in parts:
        pts = " ".join(f"{X(a):.1f},{Y(b):.1f}" for a, b in (to_sheet(p, x, y) for x, y in p["outline"]))
        o.append(f'<polygon points="{pts}" fill="#e2c89a" stroke="#5b4320" stroke-width="1.2"/>')
        if any(f.get("type") == "edge_profile" for f in p["features"]):
            o.append(f'<polygon points="{pts}" fill="none" stroke="#d35400" stroke-width="2.5" '
                     f'stroke-dasharray="5 4"/>')
    for op in ops:
        if op["kind"] in ("outside", "skin"):
            continue
        col = "#7a5230" if op["kind"] == "pocket" else "#ffffff"
        for s in op["strokes"][-1:]:
            pts = " ".join(f"{X(x):.1f},{Y(y):.1f}" for x, y, _ in s)
            o.append(f'<polyline points="{pts}" fill="none" stroke="{col}" stroke-opacity="0.55" '
                     f'stroke-width="{spec["tool"]["diameter"] * scale:.1f}" stroke-linejoin="round" stroke-linecap="round"/>')
    for op in ops:
        if op["kind"] != "outside":
            continue
        s = op["strokes"][0]
        pts = " ".join(f"{X(x):.1f},{Y(y):.1f}" for x, y, _ in s)
        o.append(f'<polyline points="{pts}" fill="none" stroke="#1f6fb2" stroke-width="1"/>')
        for x, y in op.get("tab_pts", []):
            o.append(f'<circle cx="{X(x):.1f}" cy="{Y(y):.1f}" r="4" fill="#e67e22"/>')
    for p in parts:
        cx, cy = to_sheet(p, p["L"] / 2, p["W"] / 2)
        dims = f'{p["L"]:.3f} x {p["W"]:.3f}'
        fs = max(5.0, min(13.0, p["sw"] * scale / max(len(p["label"]), len(dims)) * 1.6, p["sh"] * scale / 3))
        o.append(f'<text x="{X(cx):.1f}" y="{Y(cy) - fs * 0.3:.1f}" font-size="{fs:.1f}" text-anchor="middle" '
                 f'fill="#222">{esc(p["label"])}</text>')
        o.append(f'<text x="{X(cx):.1f}" y="{Y(cy) + fs * 0.9:.1f}" font-size="{fs * 0.85:.1f}" text-anchor="middle" '
                 f'fill="#444">{dims}</text>')
    o.append(f'<text x="20" y="{H - 8:.0f}" font-size="11" fill="#555">Brown = pockets/rabbets/dados on the up face. '
             'Blue = outside profile toolpath. Dashed orange = form-tool edge profile (Vectric only). ' + ('Onionskin hold-down: ' + str(spec["cut"]["skin"]) + ' in skin, final pass last.' if spec["cut"]["hold"] == "onionskin" else 'Orange dots = tabs.') + '</text>')
    o.append("</svg>")
    with open(path, "w") as fh:
        fh.write("\n".join(o))


def esc(s):
    return str(s).replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")


def describe_feature(f):
    t = f["type"]
    if t == "rabbet":
        return f"rabbet {f['edge']} {f['width']}w x {f['depth']}d"
    if t in ("dado", "groove"):
        return f"{t} at {f['at']} ({f.get('axis', 'y')}-axis) {f['width']}w x {f['depth']}d"
    if t == "hole":
        return f"hole d{f['diameter']} at ({f['x']},{f['y']}) {f.get('depth', 'through')}"
    if t == "cutout":
        return f"cutout {f['w']}x{f['h']} at ({f['x']},{f['y']})"
    if t == "edge_profile":
        return f"edge profile {f.get('label', 'form tool')} {f.get('side', 'outside')} {f['depth']}d (form tool, Vectric only)"
    return f"pocket {f['w']}x{f['h']} at ({f['x']},{f['y']}) {f['depth']}d"


# --------------------------------------------------------------------------- main

def run(spec_path, out_dir):
    with open(spec_path) as fh:
        user = json.load(fh)
    spec = merge(DEFAULTS, user)
    for k, m in spec["materials"].items():
        m.setdefault("name", k)
        m.setdefault("grain", "x")
        for req in ("thickness", "sheet_x", "sheet_y"):
            if req not in m:
                raise SpecError(f"material '{k}' is missing '{req}'")
    tool, cut, mc = spec["tool"], spec["cut"], spec["machine"]
    if tool["stepover"] <= 0 or tool["stepover"] > 0.9:
        raise SpecError("tool.stepover must be a fraction between 0 and 0.9")
    os.makedirs(out_dir, exist_ok=True)
    slug = slugify(spec["project"])
    warnings = []
    parts = expand_parts(spec)
    layout = {"project": spec["project"], "sheets": []}
    files = []
    vsheets = []
    for mkey, mat in spec["materials"].items():
        mparts = [p for p in parts if p["material"] == mkey]
        if not mparts:
            continue
        if tool["pass_depth"] > tool["diameter"] * 1.5:
            warnings.append(f"pass depth {tool['pass_depth']} is aggressive for a {tool['diameter']} in tool")
        if cut["tab_height"] >= mat["thickness"]:
            raise SpecError("tab_height must be less than the material thickness")
        bins = nest(mparts, mat, mc, tool, cut, warnings)
        for si, b in enumerate(bins, 1):
            sheet_parts = b.placed
            ops = []
            for p in sheet_parts:
                for f in p["features"]:
                    if f.get("type") == "edge_profile":
                        msg = (f"{p['name']}: edge profile '{f.get('label', 'form tool')}' is not in the .sbp; "
                               "cut it from Vectric with the gadget's form-tool picker")
                        if msg not in warnings:
                            warnings.append(msg)
                p["small"] = min(p["L"], p["W"]) <= cut["small_part_width"] + EPS
                local = feature_ops(p, mat, tool, cut)
                prof = outside_profile(p, mat, tool, cut)
                prof["area"] = p["L"] * p["W"]
                local.append(prof)
                for op in local:
                    op["strokes"] = [[(*to_sheet(p, x, y), z) for x, y, z in s] for s in op["strokes"]]
                    if op["kind"] == "outside":
                        op["tab_pts"] = tab_points(op, p)
                if cut["hold"] == "onionskin":
                    for op in [o for o in local if o["kind"] in ("inside", "outside")]:
                        local.append({"kind": "skin", "desc": op["desc"] + " (final onionskin pass)",
                                      "strokes": [op["strokes"].pop()], "outer": op["kind"] == "outside",
                                      "small": p["small"] or op["kind"] == "inside",
                                      "area": p["L"] * p["W"]})
                ops.extend(local)
            ops = order_ops(ops)
            base = f"{slug}_{slugify(mkey)}_sheet{si}"
            write_sbp(os.path.join(out_dir, base + ".sbp"), spec, mat, si, len(bins), ops)
            write_svg(os.path.join(out_dir, base + ".svg"), spec, mat, si, sheet_parts, ops)
            ents = []
            for p in sheet_parts:
                ents += vectric_export.part_vectors(p, mat, tool, feature_rect, to_sheet)
            vectric_export.write_dxf(os.path.join(out_dir, base + ".dxf"), mat, ents,
                                     vectric_export.job_info_texts(spec, mat, si, len(bins)))
            vsheets.append({"dxf": base + ".dxf", "sbp": base + ".sbp", "sheet": si, "mat": mat, "ents": ents})
            files += [base + ".sbp", base + ".svg", base + ".dxf"]
            layout["sheets"].append({
                "file": base + ".sbp", "material": mkey, "sheet": si,
                "parts": [{"label": p["label"], "length": p["L"], "width": p["W"], "rotation": p["rot"],
                           "x": round(p["ox"], 4), "y": round(p["oy"], 4)} for p in sheet_parts]})
    with open(os.path.join(out_dir, "layout.json"), "w") as fh:
        json.dump(layout, fh, indent=2)
    write_cutlist(os.path.join(out_dir, "cutlist.md"), spec, parts, layout, warnings)
    vectric_export.write_vectric_setup(os.path.join(out_dir, "vectric_setup.md"), spec, vsheets)
    files += ["layout.json", "cutlist.md", "vectric_setup.md"]
    return files, warnings


def tab_points(op, p):
    # mid-point of each tab, read back from the deepest stroke (points at z_tab)
    s = op["strokes"][-1]
    zs = min(z for _, _, z in s)
    pts, run_pts = [], []
    for x, y, z in s:
        if z > zs + 1e-6:
            run_pts.append((x, y))
        elif run_pts:
            pts.append(run_pts[len(run_pts) // 2])
            run_pts = []
    return pts


def write_cutlist(path, spec, parts, layout, warnings):
    tool, cut, mc = spec["tool"], spec["cut"], spec["machine"]
    lines = [f"# {spec['project']} - cut list and setup sheet", ""]
    if spec.get("description"):
        lines += [spec["description"], ""]
    lines += ["## Parts", "", "| Part | Qty | Length (in) | Width (in) | Material | Features (machined face up) |",
              "|---|---|---|---|---|---|"]
    for p in spec["parts"]:
        mat = spec["materials"][p.get("material", next(iter(spec["materials"])))]
        inst = next(i for i in parts if i["name"] == p["name"])
        feats = "; ".join(describe_feature(f) for f in p.get("features", [])) or "-"
        lines.append(f"| {p['name']} | {p.get('qty', 1)} | {inst['L']:.3f} | {inst['W']:.3f} | {mat['name']} | {feats} |")
    lines += ["", "## Sheets", ""]
    for s in layout["sheets"]:
        lines.append(f"- `{s['file']}` ({spec['materials'][s['material']]['name']}): " +
                     ", ".join(f"{p['label']}{' (rotated 90)' if p['rotation'] else ''}" for p in s["parts"]))
    mats = {k: m for k, m in spec["materials"].items()}
    lines += ["", "## Machine setup", "",
              f"- Tool: {tool['name']}, {tool['diameter']} in diameter, {tool['pass_depth']} in per pass, "
              f"feed {tool['feed_ips']} in/s ({tool['feed_ips'] * 60:.0f} ipm), plunge {tool['plunge_ips']} in/s, "
              f"{mc['spindle_rpm']} RPM.",
              f"- XY zero: lower-left corner of the sheet. Z zero: {'top of the material' if mc['z_zero'] == 'material' else 'table / spoilboard surface'}.",
              f"- Through cuts go {cut['overcut']} in into the spoilboard. " +
              (f"Hold-down: onionskin, {cut['skin']} in left on the rough passes, final passes run last."
               if cut["hold"] == "onionskin" else
               f"Tabs: {cut['tab_width']} in wide x {cut['tab_height']} in thick."),
              "- Material thickness used: " + ", ".join(f"{m['name']} = {m['thickness']} in" for m in mats.values()) +
              ". Measure the actual sheet with calipers; if it differs, update the spec and regenerate, because "
              "rabbet and dado sizes follow it.",
              "- Order in each file: pockets/rabbets/dados first, then inside cutouts, then outside profiles" +
              (", then all onionskin final passes." if cut["hold"] == "onionskin" else " with tabs."),
              (f"- Onionskin final passes on small parts (narrowest side {cut['small_part_width']:g} in or less) and "
               f"on holes and cutouts run at {cut['small_skin_feed_ipm']:g} in/min to keep them from moving."
               if cut["hold"] == "onionskin" else "- Tabs hold the parts; add the tabs in your CAM preview if needed."),
              "- Vectric: each sheet also has a .dxf with one layer per toolpath and the job settings on its "
              "JOB_INFO layer. Run the ShopBot CNC Designer gadget and pick the .dxf; see vectric_setup.md."]
    if spec.get("assembly"):
        lines += ["", "## Assembly", ""] + [f"{i}. {s}" for i, s in enumerate(spec["assembly"], 1)]
    if warnings:
        lines += ["", "## Warnings", ""] + [f"- {w}" for w in warnings]
    with open(path, "w") as fh:
        fh.write("\n".join(lines) + "\n")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("spec")
    ap.add_argument("--out", default="cnc_output")
    a = ap.parse_args()
    try:
        files, warnings = run(a.spec, a.out)
    except (SpecError, KeyError, ValueError) as e:
        print(f"ERROR: {e}", file=sys.stderr)
        sys.exit(1)
    for f in files:
        print(os.path.join(a.out, f))
    for w in warnings:
        print(f"WARNING: {w}", file=sys.stderr)


if __name__ == "__main__":
    main()
