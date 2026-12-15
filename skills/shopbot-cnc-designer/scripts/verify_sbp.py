#!/usr/bin/env python3
"""
verify_sbp.py - independent sanity check of a ShopBot .sbp file.

Usage:
    python3 verify_sbp.py FILE.sbp --sheet-x 96 --sheet-y 48 --thickness 0.75
                          [--z-zero material|table] [--max-overcut 0.05] [--svg out.svg]

It parses the file the way the machine will read it (SA, MS, JZ, J2, J3, M2, M3, MZ, C6, C7, TR, END)
and fails if:
    * any XY position leaves the sheet,
    * any cut goes deeper than thickness + max overcut (into the spoilboard too far),
    * any jog (J2/J3) happens with the tool below the material surface,
    * the spindle is not on while cutting below the surface,
    * absolute mode (SA) or a move speed (MS) is missing before the first move.
It prints extents, cut/jog distance and an estimated run time, and can render the toolpath as SVG.
"""
import argparse
import math
import sys


def parse(path):
    moves, errors, info = [], [], {"sa": False, "ms": None, "spindle": False, "end": False}
    x = y = 0.0
    z = None
    with open(path) as fh:
        for n, raw in enumerate(fh, 1):
            line = raw.split("'")[0].strip()
            if not line or line.startswith("&") or line.endswith(":") or line.upper().startswith("IF "):
                continue
            parts = [p.strip() for p in line.replace("\t", " ").split(",")]
            cmd = parts[0].split()[0].upper()
            args = [float(p) for p in parts[1:] if p]
            if info["end"]:
                continue  # code after END is only reachable via GOTO (unit error handler)
            if cmd == "SA":
                info["sa"] = True
            elif cmd == "MS":
                info["ms"] = (args[0], args[1] if len(args) > 1 else args[0])
            elif cmd == "C6":
                info["spindle"] = True
            elif cmd == "C7":
                info["spindle"] = False
            elif cmd == "END":
                info["end"] = True
            elif cmd in ("J2", "J3", "M2", "M3", "JZ", "MZ", "JX", "JY", "MX", "MY"):
                if not info["sa"]:
                    errors.append(f"line {n}: move before SA (absolute mode)")
                if cmd[0] == "M" and info["ms"] is None:
                    errors.append(f"line {n}: cutting move before any MS speed")
                nx, ny, nz = x, y, z
                if cmd in ("J2", "M2"):
                    nx, ny = args[0], args[1]
                elif cmd in ("J3", "M3"):
                    nx, ny, nz = args[0], args[1], args[2]
                elif cmd in ("JZ", "MZ"):
                    nz = args[0]
                elif cmd in ("JX", "MX"):
                    nx = args[0]
                elif cmd in ("JY", "MY"):
                    ny = args[0]
                moves.append({"line": n, "type": "jog" if cmd[0] == "J" else "cut",
                              "from": (x, y, z), "to": (nx, ny, nz), "spindle": info["spindle"]})
                x, y, z = nx, ny, nz
    return moves, errors, info


def check(moves, errors, info, a):
    surface = 0.0 if a.z_zero == "material" else a.thickness
    floor = surface - a.thickness - a.max_overcut
    tol = 1e-4
    for m in moves:
        tx, ty, tz = m["to"]
        if tx < -tol or ty < -tol or tx > a.sheet_x + tol or ty > a.sheet_y + tol:
            if not (m["type"] == "jog" and tz is not None and tz > surface):
                errors.append(f"line {m['line']}: XY ({tx:.3f},{ty:.3f}) is outside the {a.sheet_x}x{a.sheet_y} sheet")
        if tz is None:
            if m["type"] == "cut" or (tx, ty) != m["from"][:2]:
                errors.append(f"line {m['line']}: XY move before Z is known; jog Z to safe height first")
            continue
        if tz < floor - tol:
            errors.append(f"line {m['line']}: Z {tz:.4f} is deeper than allowed floor {floor:.4f}")
        fz = m["from"][2]
        if m["type"] == "jog" and min(tz, fz if fz is not None else tz) < surface - tol and (tx, ty) != m["from"][:2]:
            errors.append(f"line {m['line']}: jog in XY with the tool below the material surface")
        if m["type"] == "cut" and tz < surface - tol and not m["spindle"]:
            errors.append(f"line {m['line']}: cutting below the surface with the spindle off")
    if not info["end"]:
        errors.append("file has no END")
    return errors


def stats(moves, info):
    feed, plunge = info["ms"] or (1.0, 1.0)
    jog_speed = 6.0  # rough ShopBot XY jog in/s; for the estimate only
    cut_len = jog_len = t = 0.0
    xs, ys, zs = [], [], []
    for m in moves:
        (x0, y0, z0), (x1, y1, z1) = m["from"], m["to"]
        z0 = z1 if z0 is None else z0
        if z1 is None:
            continue
        dxy, dz = math.hypot(x1 - x0, y1 - y0), abs(z1 - z0)
        if m["type"] == "cut":
            cut_len += math.hypot(dxy, dz)
            t += max(dxy / feed if dxy else 0, dz / plunge if dz else 0)
            xs.append(x1), ys.append(y1), zs.append(z1)
        else:
            jog_len += math.hypot(dxy, dz)
            t += math.hypot(dxy, dz) / jog_speed
    return {"cut_in": cut_len, "jog_in": jog_len, "minutes": t / 60,
            "x": (min(xs), max(xs)) if xs else None, "y": (min(ys), max(ys)) if ys else None,
            "z": (min(zs), max(zs)) if zs else None}


def svg(moves, a, path):
    s = 10.0
    W, H = a.sheet_x * s + 20, a.sheet_y * s + 20
    surface = 0.0 if a.z_zero == "material" else a.thickness
    out = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{W:.0f}" height="{H:.0f}">',
           '<rect width="100%" height="100%" fill="#fff"/>',
           f'<rect x="10" y="10" width="{a.sheet_x * s}" height="{a.sheet_y * s}" fill="#f6f0e2" stroke="#999"/>']
    for m in moves:
        (x0, y0, z0), (x1, y1, z1) = m["from"], m["to"]
        if z1 is None or (x0, y0) == (x1, y1):
            continue
        X0, Y0, X1, Y1 = 10 + x0 * s, 10 + (a.sheet_y - y0) * s, 10 + x1 * s, 10 + (a.sheet_y - y1) * s
        if m["type"] == "jog":
            out.append(f'<line x1="{X0:.1f}" y1="{Y0:.1f}" x2="{X1:.1f}" y2="{Y1:.1f}" stroke="#2ecc71" '
                       'stroke-width="0.6" stroke-dasharray="3 3"/>')
        else:
            depth = max(0.0, min(1.0, (surface - min(z0, z1)) / a.thickness))
            r, g, b = int(240 - 200 * depth), int(170 - 140 * depth), int(60 + 120 * depth)
            out.append(f'<line x1="{X0:.1f}" y1="{Y0:.1f}" x2="{X1:.1f}" y2="{Y1:.1f}" '
                       f'stroke="rgb({r},{g},{b})" stroke-width="1.2"/>')
    out.append("</svg>")
    with open(path, "w") as fh:
        fh.write("\n".join(out))


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("sbp")
    ap.add_argument("--sheet-x", type=float, required=True)
    ap.add_argument("--sheet-y", type=float, required=True)
    ap.add_argument("--thickness", type=float, required=True)
    ap.add_argument("--z-zero", choices=["material", "table"], default="material")
    ap.add_argument("--max-overcut", type=float, default=0.05)
    ap.add_argument("--svg")
    a = ap.parse_args()
    moves, errors, info = parse(a.sbp)
    errors = check(moves, errors, info, a)
    st = stats(moves, info)
    print(f"file: {a.sbp}")
    if st["x"]:
        print(f"cut extents  X {st['x'][0]:.3f}..{st['x'][1]:.3f}  Y {st['y'][0]:.3f}..{st['y'][1]:.3f}  "
              f"Z {st['z'][0]:.4f}..{st['z'][1]:.4f}")
    print(f"cutting {st['cut_in']:.0f} in, jogging {st['jog_in']:.0f} in, est. run time {st['minutes']:.1f} min")
    if a.svg:
        svg(moves, a, a.svg)
        print(f"toolpath preview: {a.svg}")
    if errors:
        print(f"FAIL: {len(errors)} problem(s)")
        for e in errors[:50]:
            print("  " + e)
        sys.exit(1)
    print("PASS")


if __name__ == "__main__":
    main()
