# Design spec format (JSON)

All dimensions are inches. Every top-level section except `parts` is optional; omitted keys take the
defaults shown.

```json
{
  "project": "Dart Board Case",
  "description": "One paragraph shown at the top of cutlist.md",
  "machine": {
    "work_x": 96, "work_y": 48,        // machinable travel; parts are nested inside min(sheet, work area)
    "safe_z": 0.25,                    // clearance above the material surface for jogs
    "home_z": 3.0, "home_x": 0, "home_y": 0,  // where the file parks at the end
    "spindle_rpm": 18000,
    "z_zero": "material",              // "material" (top of sheet = Z0) or "table" (spoilboard = Z0)
    "atc": true,                       // emits C9 (tool change routine) before the spindle starts
    "spindle_warmup_s": 2
  },
  "tool": {
    "name": "Mortise Compression End Mill (0.25 inch)  Amana", "number": 1,
    "diameter": 0.25,
    "pass_depth": 0.125,               // max depth per pass; passes are split evenly
    "feed_ips": 2.7833,                // ShopBot MS move speed, inches per SECOND (2.7833 = 167 ipm)
    "plunge_ips": 0.8,                 // 48 ipm
    "stepover": 0.4                    // pocket stepover as a fraction of diameter
  },
  "cut": {
    "hold": "onionskin",               // "onionskin" or "tabs"
    "skin": 0.02,                      // onionskin left on the rough passes; final passes run last
    "overcut": 0.01,                   // through cuts go this far below the material
    "sheet_margin": 0.5,               // sheet edge to part edge (0.5 = 1/4 in of stock outside the kerf)
    "part_gap": 0.25,                  // material left between neighbouring toolpaths (kerf to kerf)
    "tab_width": 0.5, "tab_height": 0.125,
    "tabs": "auto",                    // tabs mode only: "auto", a number per part, or "none"
    "climb": true,                     // climb cut (outside CW, inside CCW) with a CW spindle
    "allow_rotation": false,           // let parts rotate 90 degrees against the grain
    "small_part_width": 6.0,           // parts with a narrowest side this size or less count as small
    "small_skin_feed_ipm": 98,         // onionskin final-pass feed for small parts and inside cutouts
    "ramp_distance": 4.0               // Vectric profile ramp length (the .sbp itself plunges straight)
  },
  "materials": {                       // replaces the default list entirely when given
    "ply34": {"name": "3/4 in Plywood", "thickness": 0.69, "sheet_x": 96, "sheet_y": 48, "grain": "x"}
  },
  "parts": [ ... ],
  "assembly": ["Step 1 ...", "Step 2 ..."]   // printed as a numbered list in cutlist.md
}
```

`grain` on a material is the direction of the face grain on the sheet: `"x"` (along the long side when
the sheet is loaded 96 in along X), `"y"`, or `"none"` (MDF, melamine).

## Parts

```json
{
  "name": "Side",
  "qty": 2,
  "length": 25.5,          // part-local X
  "width": 4.75,           // part-local Y
  "material": "ply34",     // optional, defaults to the first material
  "grain": "length",       // grain runs along "length", "width", or "any" (free rotation)
  "tabs": "auto",          // optional per-part override
  "features": [ ... ]
}
```

Part-local coordinates: origin at the lower-left corner of the part as seen from the machined face,
X along `length`, Y along `width`. Edge names: `x_min` (left end), `x_max` (right end), `y_min`
(bottom/front edge), `y_max` (top/back edge). Pick a convention per project and use it consistently,
e.g. "y_max is always the back edge".

Shaped parts use `outline` instead of `length`/`width`: a list of `[x, y]` points and arc entries
`{"arc": [cx, cy, radius, start_deg, end_deg]}` (counter-clockwise when end > start). The outline is
shifted so its bounding box starts at 0,0; length and width are taken from the bounding box. Feature
coordinates refer to that shifted frame.

```json
{"name": "Arch Top", "outline": [[0,0],[20,0],[20,8],{"arc":[10,8,10,0,180]},[0,8]]}
```

## Features (all cut into the up face)

| type | keys | notes |
|---|---|---|
| `rabbet` | `edge`, `width`, `depth` | full-length strip along one edge; `width` is measured across the face from the edge |
| `dado` | `at`, `width`, `depth`, `axis` (default `"y"`), `start`, `end` | slot across the part; `axis:"y"` runs parallel to Y (across the width) with its near edge at X=`at`; `start`/`end` make it stopped |
| `groove` | same as dado, usually `axis:"x"` | slot running with the length (back panel or drawer bottom groove) |
| `pocket` | `x`, `y`, `w`, `h`, `depth` | rectangle; any side that touches the part edge is cut open |
| `hole` | `x`, `y` (centre), `diameter`, `depth` (number or `"through"`, default through) | blind holes are cleared as round pockets; through holes are inside profiles without tabs |
| `cutout` | `x`, `y`, `w`, `h` | rectangular through opening |
| `edge_profile` | `label` (e.g. `"roundover 3/8"`), `depth`, `side` (`outside` default, `inside`, `on`) | form-tool profile along the part outline; goes on a `FORM_` DXF layer and the gadget asks for the bit. Not in the `.sbp` (the cut list warns) |

Every feature accepts an optional `label` that appears in the .sbp comments and cut list.
Pocket-type features must be shallower than the material; use `cutout` or a through `hole` otherwise.
Features may not extend past the part outline.
