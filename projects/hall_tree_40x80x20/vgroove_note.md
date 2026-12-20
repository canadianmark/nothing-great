## Back panel V-grooves (3/8 MDF sheet only)

Layer `VGROOVE_90V_0.125` in `hall_tree_40x80x20_mdf38_sheet1.dxf` holds 10 open lines, the full length of the V-grooved Back (69.613 in),
3.4996 in apart (11 equal boards across the visible 38.496 in). The gadget lists this layer under "No toolpath for";
toolpath it by hand: select the layer, Profile toolpath, Machine vectors ON, 90 degree V-bit, cut depth 0.125 in
(about 1/4 in wide at the surface), one pass. Run it BEFORE the outside profile and save it as a separate .sbp
with its own tool change. The engine's .sbp for this sheet does not contain the V-grooves.

## Assembly notes

Every sheet DXF carries the assembly notes as text on layer `ASSEMBLY_NOTES`, just right of the sheet boundary
(outside the cut area; the gadget lists it under "No toolpath for"). They import with the DXF and stay in the
saved .crv3d. The same text is in `assembly_notes.txt`, ready to paste into Aspire's job notes.
