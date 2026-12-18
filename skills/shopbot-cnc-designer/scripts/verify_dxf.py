#!/usr/bin/env python3
"""
verify_dxf.py - independent check of a sheet DXF written for Vectric import.

Usage:
    python3 verify_dxf.py SHEET.dxf [--layout layout.json] [--tool 0.25]

Checks: the file parses as R12 ASCII DXF; every polyline is closed with 3+ vertices; every entity
lies on the sheet; only known layers are used; each PROFILE_OUTSIDE_THRU outline matches a part in
layout.json (size and position); every pocket or inside-profile vector lies inside a part outline
(pockets may run past the edge by tool radius + 0.05 in); FORM_ outlines match a part; the
JOB_INFO records parse, carry every key the gadget needs and agree with the sheet size. Prints a summary and PASS or FAIL.
Standard library only.
"""
import argparse
import json
import os
import re
import sys

EPS = 1e-4


def parse(path):
    with open(path) as fh:
        lines = [l.rstrip("\r\n") for l in fh]
    if len(lines) % 2:
        raise ValueError("odd number of lines: not a valid ASCII DXF")
    pairs = [(int(lines[i].strip()), lines[i + 1].strip()) for i in range(0, len(lines), 2)]
    header, ents, layers_tab = {}, [], {}
    i, section = 0, None
    cur = None
    while i < len(pairs):
        c, v = pairs[i]
        if c == 0 and v == "SECTION":
            section = pairs[i + 1][1]
            i += 2
            continue
        if c == 0 and v == "ENDSEC":
            section = None
        if section == "HEADER" and c == 9:
            header[v] = pairs[i + 1][1]
        if section == "TABLES" and c == 0 and v == "LAYER":
            j = i + 1
            while pairs[j][0] != 0:
                if pairs[j][0] == 2:
                    layers_tab[pairs[j][1]] = True
                j += 1
        if section == "ENTITIES" and c == 0:
            if v in ("POLYLINE", "CIRCLE", "TEXT", "LINE", "ARC", "LWPOLYLINE"):
                cur = {"type": v, "verts": [], "codes": {}}
                ents.append(cur)
            elif v == "VERTEX":
                ents[-1]["verts"].append({})
                cur = ents[-1]["verts"][-1]
            elif v == "SEQEND":
                cur = {"codes": {}}
            else:
                cur = None
        elif section == "ENTITIES" and cur is not None:
            (cur["codes"] if "codes" in cur else cur).setdefault(c, v)
        i += 1
    return header, layers_tab, ents


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("dxf")
    ap.add_argument("--layout", help="layout.json from cnc_engine.py (default: next to the DXF)")
    ap.add_argument("--tool", type=float, default=0.25)
    a = ap.parse_args()
    errs, warns = [], []
    header, layer_tab, ents = parse(a.dxf)
    if header.get("$ACADVER") != "AC1009":
        warns.append(f"$ACADVER is {header.get('$ACADVER')}, expected AC1009 (R12)")
    known = re.compile(r"^(POCKET_\d+\.\d{3}|PROFILE_INSIDE_THRU|PROFILE_OUTSIDE_THRU|PROFILE_OUTSIDE_THRU_SMALL|PART_LABELS|SHEET_BOUNDARY|JOB_INFO|FORM_(OUTSIDE|INSIDE|ON)_\d+\.\d{3}_[A-Z0-9_]+)$")
    polys, circles, texts = [], [], []
    for e in ents:
        layer = e["codes"].get(8, "0")
        if layer not in layer_tab:
            errs.append(f"layer {layer} used but not in the LAYER table")
        if not known.match(layer):
            errs.append(f"unknown layer {layer}")
        if e["type"] == "POLYLINE":
            pts = [(float(v[10]), float(v[20])) for v in e["verts"]]
            if int(e["codes"].get(70, 0)) & 1 == 0:
                errs.append(f"open polyline on {layer}")
            if len(pts) < 3:
                errs.append(f"polyline with {len(pts)} vertices on {layer}")
            polys.append((layer, pts))
        elif e["type"] == "CIRCLE":
            circles.append((layer, float(e["codes"][10]), float(e["codes"][20]), float(e["codes"][40])))
        elif e["type"] == "TEXT":
            texts.append((layer, e["codes"].get(1, "")))
        else:
            errs.append(f"unexpected entity {e['type']} on {layer}")
    sheet = [p for l, p in polys if l == "SHEET_BOUNDARY"]
    if len(sheet) != 1:
        errs.append(f"expected 1 SHEET_BOUNDARY, found {len(sheet)}")
        sx = sy = 1e9
    else:
        sx, sy = max(x for x, _ in sheet[0]), max(y for _, y in sheet[0])
    for l, pts in polys:
        for x, y in pts:
            if x < -EPS or y < -EPS or x > sx + EPS or y > sy + EPS:
                errs.append(f"{l} vertex ({x:.3f},{y:.3f}) is off the {sx:g} x {sy:g} sheet")
                break
    outlines = [p for l, p in polys if l in ("PROFILE_OUTSIDE_THRU", "PROFILE_OUTSIDE_THRU_SMALL")]
    bbox = lambda pts: (min(x for x, _ in pts), min(y for _, y in pts), max(x for x, _ in pts), max(y for _, y in pts))
    obox = [bbox(p) for p in outlines]
    layout_path = a.layout or os.path.join(os.path.dirname(os.path.abspath(a.dxf)), "layout.json")
    if os.path.exists(layout_path):
        with open(layout_path) as fh:
            lay = json.load(fh)
        sheet_rec = next((s for s in lay["sheets"] if os.path.splitext(s["file"])[0] ==
                          os.path.splitext(os.path.basename(a.dxf))[0]), None)
        if sheet_rec is None:
            warns.append("sheet not found in layout.json; part check skipped")
        else:
            if len(sheet_rec["parts"]) != len(outlines):
                errs.append(f"layout.json has {len(sheet_rec['parts'])} parts, DXF has {len(outlines)} outlines")
            for p in sheet_rec["parts"]:
                w, h = (p["length"], p["width"]) if p["rotation"] == 0 else (p["width"], p["length"])
                want = (p["x"], p["y"], p["x"] + w, p["y"] + h)
                if not any(all(abs(b[i] - want[i]) < 1e-3 for i in range(4)) for b in obox):
                    errs.append(f"no outline matches {p['label']} at ({p['x']},{p['y']}) {w:.3f} x {h:.3f}")
    else:
        warns.append("layout.json not found; part check skipped")
    ext = a.tool / 2 + 0.05 + EPS
    inside = lambda b, o, m: b[0] >= o[0] - m and b[1] >= o[1] - m and b[2] <= o[2] + m and b[3] <= o[3] + m
    for l, pts in polys:
        if l.startswith("POCKET_") or l == "PROFILE_INSIDE_THRU":
            m = ext if l.startswith("POCKET_") else EPS
            if not any(inside(bbox(pts), o, m) for o in obox):
                errs.append(f"{l} vector at {bbox(pts)} is not inside any part")
    for l, cx, cy, r in circles:
        if not any(inside((cx - r, cy - r, cx + r, cy + r), o, EPS) for o in obox):
            errs.append(f"{l} circle at ({cx:.3f},{cy:.3f}) is not inside any part")
    for l, pts in polys:
        if l.startswith("FORM_") and bbox(pts) not in obox and \
                not any(all(abs(bbox(pts)[i] - o[i]) < 1e-3 for i in range(4)) for o in obox):
            errs.append(f"{l} outline at {bbox(pts)} does not match a part outline")
    info = {}
    for l, t in texts:
        if l == "JOB_INFO":
            if not t.startswith("SBCNC|"):
                errs.append(f"JOB_INFO text does not start with SBCNC|: {t[:40]}")
                continue
            if len(t) > 250:
                errs.append(f"JOB_INFO text is {len(t)} characters (keep under 250)")
            for item in t.split("|")[1:]:
                if "=" not in item:
                    errs.append(f"JOB_INFO item without '=': {item}")
                    continue
                k, v = item.split("=", 1)
                info[k] = v
    need = ["T", "X", "Y", "Z0", "SAFE", "HOME", "TOOL", "TNUM", "DIA", "PASS", "STEP", "FEED", "PLUNGE", "RPM",
            "HOLD", "SKIN", "OVER", "SMALLFEED", "TABW", "TABH", "CLIMB", "RAMP"]
    if not info:
        errs.append("no JOB_INFO records (the gadget needs them to fill its form)")
    else:
        miss = [k for k in need if k not in info]
        if miss:
            errs.append("JOB_INFO is missing " + ", ".join(miss))
        else:
            try:
                for k in ("T", "X", "Y", "SAFE", "DIA", "PASS", "STEP", "FEED", "PLUNGE", "SKIN", "OVER", "SMALLFEED",
                          "TABW", "TABH", "RAMP"):
                    float(info[k])
                if abs(float(info["X"]) - sx) > 1e-3 or abs(float(info["Y"]) - sy) > 1e-3:
                    errs.append(f"JOB_INFO sheet {info['X']} x {info['Y']} does not match SHEET_BOUNDARY {sx:g} x {sy:g}")
                if info["Z0"] not in ("material", "table") or info["HOLD"] not in ("onionskin", "tabs"):
                    errs.append(f"JOB_INFO Z0={info['Z0']} HOLD={info['HOLD']} not recognised")
            except ValueError as ex:
                errs.append(f"JOB_INFO has a bad number: {ex}")
    counts = {}
    for l, *_ in polys + circles + texts:
        counts[l] = counts.get(l, 0) + 1
    print(f"file: {a.dxf}")
    print(f"sheet {sx:g} x {sy:g}, {len(outlines)} parts, {len(texts)} texts" +
          (f", JOB_INFO T={info.get('T')} tool '{info.get('TOOL')}' feed {info.get('FEED')}" if info else ""))
    for l in sorted(counts):
        print(f"  {l}: {counts[l]} entities")
    for w in warns:
        print(f"WARNING: {w}")
    for e in errs:
        print(f"ERROR: {e}")
    print("FAIL" if errs else "PASS")
    sys.exit(1 if errs else 0)


if __name__ == "__main__":
    main()
