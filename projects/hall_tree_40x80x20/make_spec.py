"""Builds design.json for the 40 x 80 x 20 MDF hall tree. All numbers derive from the constants below."""
import json
T = 0.752            # 3/4 MDF measured
TB = 0.392           # 3/8 MDF back measured
FIT = 0.012          # dado allowance: 0.007 and 0.009 tested tight; confirmats do the clamping
FIT_RB = 0.007       # back rabbet allowance
D = T + FIT          # dado width 0.764
DD = 0.25           # dado / groove / pocket depth (confirmats clamp; leaves 0.502 behind each dado)
DR = 0.375           # back rabbet depth
STOP = 0.5           # blind dado stop from front edge
CONF_D = 0.2756       # 7 mm confirmat clearance hole
REL = 0.125          # tool-radius relief where a square panel corner meets a pocket end
NOTCH_L = DD; NOTCH_W = STOP + 0.125     # shelf front notch clears stop + 1/8 tool-radius end
PHI = 1.6180339887
W = 40.0; H = 80.0; DEPTH = 20.0
CAP_OH = 0.5
HS = H - T                          # side height under the cap 79.248
IW = W - 2 * T                      # interior width 38.496
PW = IW + 2 * DD                    # captured panel length 39.246
RB = TB + FIT_RB                       # back rabbet width 0.399
DIN = DEPTH - RB                    # depth to back panel front face 19.601
D_CUB = DEPTH / PHI                 # 12.361 cubby depth
D_UP = D_CUB / PHI                  # 7.639 upright depth
Y_UP = DEPTH - D_UP                 # upright front edge 12.361
Y_CUB = DEPTH - D_CUB               # cubby front edge 7.639
R1 = Y_UP                           # bench cove radius 12.361
R2 = Y_UP - Y_CUB                   # cubby cove radius 4.721
BOX_TOP = 17.0                      # 1 in oak seat -> 18 in
PLINTH = BOX_TOP / (1 + PHI**2)     # 4.697 plinth : front = 1 : phi^2
LIP = 19.0                          # side front corner, 1 in above seat
CLEAR = 8.5                         # cubby clear height for 8 in baskets
TOP_DADO = HS - D                   # 78.489
SHELF_TOP = TOP_DADO - CLEAR        # top face of cubby shelf
XS = SHELF_TOP - T                  # shelf dado bottom edge 69.237
SHELF_DADO = XS
COVE2_END = XS - 1.0                # 1 in lip under the shelf
COVE2_START = COVE2_END - R2
COVE1_END = LIP + R1
FG_Y = TB                           # front panel groove: inset by back-MDF thickness (spacer behind plinth)
r = lambda v: round(v, 4)

def side_features(mirror):
    def fx(x, w=0.0):  # mirror height axis for the opposite hand
        return r(HS - x - w) if mirror else r(x)
    f = []
    f.append({"type": "rabbet", "label": "back rabbet 3/8 back", "edge": "y_max", "width": r(RB), "depth": DR})
    f.append({"type": "pocket", "label": "front panel groove", "x": fx(0, BOX_TOP + REL), "y": r(FG_Y), "w": BOX_TOP + REL, "h": r(D), "depth": DD})
    fl = PLINTH - D
    f.append({"type": "pocket", "label": "bench floor blind dado", "x": fx(fl, D), "y": r(FG_Y + D), "w": r(D), "h": r(DEPTH - FG_Y - D), "depth": DD})
    hs = BOX_TOP - D
    f.append({"type": "pocket", "label": "seat hinge strip blind dado", "x": fx(hs, D), "y": r(DIN - 4.0 - REL), "w": r(D), "h": r(DEPTH - DIN + 4.0 + REL), "depth": DD})
    f.append({"type": "pocket", "label": "lower nailer pocket", "x": fx(hs - 4.0 - REL, 4.0 + 2 * REL), "y": r(DIN - D), "w": 4.0 + 2 * REL, "h": r(DEPTH - DIN + D), "depth": DD})
    f.append({"type": "pocket", "label": "cubby shelf blind dado", "x": fx(XS, D), "y": r(Y_CUB + STOP), "w": r(D), "h": r(DEPTH - Y_CUB - STOP), "depth": DD})
    f.append({"type": "pocket", "label": "cubby top blind dado", "x": fx(TOP_DADO, D), "y": r(Y_CUB + STOP), "w": r(D), "h": r(DEPTH - Y_CUB - STOP), "depth": DD})
    # Confirmat 7 x 50 mm clearance holes, centred in each dado, through the side (screwed from the outside face)
    def cf(x, y, lab):
        f.append({"type": "hole", "label": "confirmat " + lab, "x": fx(x), "y": r(y), "diameter": CONF_D, "depth": "through"})
    xc = PLINTH - D / 2
    fl_front = FG_Y + T + REL
    for y in (fl_front + 1.5, (fl_front + DIN) / 2, DIN - 1.5): cf(xc, y, "floor")
    xc = FG_Y + D / 2
    for x in (2.35, 9.0, 15.5): cf(x, xc, "bench front")
    xc = BOX_TOP - D / 2
    for y in (DIN - 3.0, DIN - 1.0): cf(xc, y, "hinge strip")
    nb = hs - 4.0 - REL
    for x in (nb + 1.0, nb + 3.0): cf(x, DIN - T / 2, "lower nailer")
    for xc, lab in ((XS + D / 2, "cubby shelf"), (TOP_DADO + D / 2, "cubby top")):
        for y in (Y_CUB + 1.5, (Y_CUB + DIN) / 2, DIN - 1.5): cf(xc, y, lab)
    return f

def side_outline(mirror):
    if not mirror:
        return [[0, 0], [LIP, 0], {"arc": [r(COVE1_END), 0, r(R1), 180, 90]}, [r(COVE1_END), r(Y_UP)],
                [r(COVE2_START), r(Y_UP)], {"arc": [r(COVE2_START), r(Y_CUB), r(R2), 90, 0]}, [r(COVE2_END), r(Y_CUB)],
                [r(HS), r(Y_CUB)], [r(HS), DEPTH], [0, DEPTH]]
    m = lambda x: r(HS - x)
    return [[0, r(Y_CUB)], [m(COVE2_END), r(Y_CUB)], {"arc": [m(COVE2_START), r(Y_CUB), r(R2), 180, 90]},
            [m(COVE2_START), r(Y_UP)], [m(COVE1_END), r(Y_UP)], {"arc": [m(COVE1_END), 0, r(R1), 90, 0]},
            [m(LIP), 0], [r(HS), 0], [r(HS), DEPTH], [0, DEPTH]]

def notched(L, Wd, both_ends=True):
    return [[NOTCH_L, 0], [r(L - NOTCH_L), 0], [r(L - NOTCH_L), NOTCH_W], [r(L), NOTCH_W], [r(L), r(Wd)],
            [0, r(Wd)], [0, NOTCH_W], [NOTCH_L, NOTCH_W]]

SEAM = XS + T / 2                   # back split hidden behind the middle of the cubby shelf
SHELF_D = DIN - Y_CUB               # 11.962
DIV_H = CLEAR + 2 * DD - 0.007      # divider between shelf and top
FLOOR_D = DIN - (FG_Y + T) - REL   # 1/8 gap at the front clears the groove/dado tool-radius fillet
OPEN_W = (IW - T) / 2               # cubby opening / fake drawer width
BORDER = 1.75
REC_W = OPEN_W - 2 * BORDER
VIS_H = BOX_TOP - PLINTH
REC_H = VIS_H - 2 * BORDER
BR_D, BR_H = R2, D_UP               # bracket 4.721 deep x 7.639 tall
cx, cy, rr = BR_D, BR_H - 1.0 - (BR_D - 1.0), BR_D - 1.0
bracket = [[0, 0], [1.0, 0], [1.0, r(cy)], {"arc": [r(cx), r(cy), r(rr), 180, 90]}, [r(BR_D), r(BR_H - 1.0)],
           [r(BR_D), r(BR_H)], [0, r(BR_H)]]

parts = [
    {"name": "Side L", "qty": 1, "outline": side_outline(False), "material": "mdf34", "grain": "any", "features": side_features(False)},
    {"name": "Side R", "qty": 1, "outline": side_outline(True), "material": "mdf34", "grain": "any", "features": side_features(True)},
    {"name": "Bench Front (fake drawers)", "qty": 1, "length": r(PW), "width": BOX_TOP, "material": "mdf34", "grain": "any", "features": [
        {"type": "pocket", "label": "drawer recess L", "x": r(DD + BORDER), "y": r(PLINTH + BORDER), "w": r(REC_W), "h": r(REC_H), "depth": 0.25},
        {"type": "pocket", "label": "drawer recess R", "x": r(DD + OPEN_W + T + BORDER), "y": r(PLINTH + BORDER), "w": r(REC_W), "h": r(REC_H), "depth": 0.25},
        {"type": "pocket", "label": "centre groove", "x": r(DD + OPEN_W + T / 2 - 0.125), "y": r(PLINTH), "w": 0.25, "h": r(VIS_H), "depth": 0.125}]},
    {"name": "Bench Floor", "qty": 1, "length": r(PW), "width": r(FLOOR_D), "material": "mdf34", "grain": "any"},
    {"name": "Seat Hinge Strip", "qty": 1, "length": r(PW), "width": 4.0, "material": "mdf34", "grain": "any"},
    {"name": "Lower Nailer", "qty": 1, "length": r(PW), "width": 4.0, "material": "mdf34", "grain": "any"},
    {"name": "Cubby Shelf / Top", "qty": 2, "outline": notched(PW, SHELF_D), "material": "mdf34", "grain": "any", "features": [
        {"type": "pocket", "label": "divider blind dado", "x": r(PW / 2 - D / 2), "y": STOP, "w": r(D), "h": r(SHELF_D - STOP), "depth": DD},
        {"type": "hole", "label": "confirmat divider", "x": r(PW / 2), "y": 2.5, "diameter": CONF_D, "depth": "through"},
        {"type": "hole", "label": "confirmat divider", "x": r(PW / 2), "y": r(SHELF_D - 2.5), "diameter": CONF_D, "depth": "through"}]},
    {"name": "Cubby Divider", "qty": 1, "outline": notched(DIV_H, SHELF_D), "material": "mdf34", "grain": "any"},
    {"name": "Cap", "qty": 1, "length": r(W + 2 * CAP_OH), "width": r(D_CUB + CAP_OH), "material": "mdf34", "grain": "any"},
    {"name": "Bracket", "qty": 2, "outline": bracket, "material": "mdf34", "grain": "any"},
    {"name": "Baseboard Front", "qty": 1, "length": r(W + 2 * T), "width": r(PLINTH), "material": "mdf34", "grain": "any"},
    {"name": "Baseboard Return", "qty": 2, "length": r(DEPTH + T), "width": r(PLINTH), "material": "mdf34", "grain": "any"},
    {"name": "Back (V-grooved)", "qty": 1, "length": r(SEAM), "width": r(IW + 2 * DR - 0.006), "material": "mdf38", "grain": "any"},
    {"name": "Cubby Back (plywood)", "qty": 1, "length": r(HS - SEAM), "width": r(IW + 2 * DR - 0.006), "material": "ply38", "grain": "length"},
    {"name": "Plinth Spacer", "qty": 1, "length": r(IW), "width": r(PLINTH), "material": "mdf38", "grain": "any"},
]
dims = dict(HS=HS, IW=IW, PW=PW, D_CUB=D_CUB, D_UP=D_UP, R1=R1, R2=R2, PLINTH=PLINTH, XS=XS, SHELF_TOP=SHELF_TOP,
            COVE1_END=COVE1_END, COVE2_START=COVE2_START, COVE2_END=COVE2_END, SHELF_D=SHELF_D, DIV_H=DIV_H,
            FLOOR_D=FLOOR_D, OPEN_W=OPEN_W, REC_W=REC_W, REC_H=REC_H, CLEAR=TOP_DADO - (XS + T))
ASSEMBLY = [
  "Dados are 0.764 in wide (0.752 MDF + 0.012): an easy slip fit, because the confirmat screws pull each joint tight. Parts should seat by hand without sanding.",
  "Machined face of each Side is its INSIDE face. Side L and Side R are mirror images; the back rabbet runs along the straight back edge, the coves face the front.",
  "Dry fit everything first. Into Side L: Bench Front (fake-drawer face toward the front, groove at the bottom/plinth end), Bench Floor (top face 4.70 in above the floor, 1/8 in gap behind the Bench Front is intended), Seat Hinge Strip, Lower Nailer (under the hinge strip), Cubby Shelf, Cubby Top with the Cubby Divider captured between them. Then Side R.",
  "Confirmat screws (7 x 50 mm, one-step MDF type) at every dado: the CNC drills the 7 mm holes through the sides, centred on each joint (3 per shelf, top and floor, 3 per bench-front groove, 2 per hinge strip and lower nailer) and through the Cubby Shelf / Top for the divider (2 each). With the part seated, run a confirmat stepped drill through each hole into the mating edge (5 mm pilot, the bit's countersink stops at the outside face). Drill and drive one joint at a time.",
  "Glue up with a thin, even glue line (slow-set PVA); let the confirmats pull each joint home rather than hammering parts in. Check the diagonals.",
  "Fill the confirmat heads on the outside faces before priming; the bench-floor and lower-nailer screws sit behind the baseboard returns.",
  "All horizontal parts end 0.399 in short of the back edge so the Back drops into the rabbet and lands on them.",
  "Back is two pieces in the same rabbet, split behind the middle of the Cubby Shelf. V-grooved MDF Back (floor to seam), grooved face forward: glue and pin to the side rabbets and the back edges of the floor, hinge strip, Lower Nailer and Cubby Shelf. Cubby Back (3/8 plywood, seam to top): glue and pin to the rabbets, Cubby Shelf and Cubby Top. If the ply is thinner than 0.392 its rear face sits slightly inside the side back edges; shim behind it at the screw points so anchoring does not pull the cabinet out of square.",
  "Brackets: glue under the Cubby Shelf, back edge on the Back, centred at 12.83 in and 25.66 in from the inside face of Side L (the interior third points).",
  "Plinth Spacer (3/8 MDF) glues to the lower 4.70 in of the Bench Front between the sides, bringing it flush with the side front edges. Baseboard Front (41.504 in long point to long point) and the two Baseboard Returns (20.752 in long point at the front, square at the back) wrap the base with 45 degree miters; profile the top edge on the router table before installing.",
  "Cap: back edge flush with the back, 1/2 in overhang front and both sides; glue and screw up through the Cubby Top.",
  "Oak seat (by the maker): 38.37 in wide x 15.54 in deep x 1 in, flush with the side fronts, resting on the Bench Front and the hinge strip. A matching 1 in oak strip can cap the 4 in hinge strip. Use lid-stay hinges so the seat cannot drop.",
  "Hooks: 3/8 MDF holds screws poorly under coat weight; set threaded metal inserts in epoxy and fasten the hooks with machine screws.",
  "Anchor to wall studs through the Cubby Back plywood (inside the basket cubby, above the baskets) and through the Lower Nailer inside the bench box. An 80 in unit must be anchored.",
  "Roundovers by hand after assembly: 1/8 in on exposed edges and corners.",
]
spec = {
  "project": "Hall Tree 40x80x20",
  "description": "Hall tree with bench, coat-hook back and two basket cubbies. 3/4 MDF at 0.752 in, back 3/8 MDF at 0.392 in. Blind dados 0.764 x 0.25, stopped 0.5 in from the front edge; captured panels carry a 0.25 x 0.625 front-corner notch. Back sits in a full-length 0.399 x 0.375 rabbet. Depths follow the golden ratio (20 / 12.36 / 7.64). Machined face of each side is its INSIDE face. Roundovers done by hand after cutting; oak seat by the maker.",
  "machine": {"work_x": 96, "work_y": 48, "safe_z": 0.25, "home_z": 3.0, "spindle_rpm": 18000, "z_zero": "material", "atc": True},
  "tool": {"name": "Mortise Compression End Mill (0.25 inch)  Amana", "number": 1, "diameter": 0.25,
           "pass_depth": 0.125, "feed_ips": 2.783333, "plunge_ips": 0.8, "stepover": 0.4},
  "cut": {"hold": "onionskin", "skin": 0.02, "overcut": 0.01, "sheet_margin": 0.5, "part_gap": 0.25, "allow_rotation": True},
  "materials": {
    "mdf34": {"name": "3/4 in MDF (0.752 actual)", "thickness": T, "sheet_x": 96, "sheet_y": 48, "grain": "none"},
    "mdf38": {"name": "3/8 in MDF (0.392 actual)", "thickness": TB, "sheet_x": 96, "sheet_y": 48, "grain": "none"},
    "ply38": {"name": "3/8 in plywood (0.375 assumed - re-measure)", "thickness": 0.375, "sheet_x": 48, "sheet_y": 24, "grain": "x"}},
  "parts": parts,
  "assembly": ASSEMBLY
}
json.dump(dims, open("dims.json", "w"), indent=1)
json.dump(spec, open("design.json", "w"), indent=1)
print(json.dumps({k: round(v, 3) for k, v in dims.items()}, indent=0))
