# Gadget reference files

The MDF dartboard case as toolpathed by hand in Aspire 11.554 and cut on the shop's ShopBot PRS 96x48
(stepper drive) on 2026-12-16. The gadget reproduces this job.

- `Dart_Board_24x24.crv3d`: the Aspire job, built from the skill's DXF. Toolpaths: Blum Pockets
  (0.5 deep), Rabbits (0.375), Outside profile (0 to 0.73, 6 passes, 4 in ramp), Profile Onionskin
  (start 0.73, cut 0.03). Tool: Amana 1/4 in mortise compression, 0.125 pass, 0.1 stepover, 168/50 ipm.
- `Dart_Board_24x24_aspire.sbp`: the file Aspire posted from it (PartWorks ShopBot post, MS 2.8,0.8).
- `DART_BOARD_24X24.LOG`: ShopBot run log: completed, 42:26 elapsed, Z min -0.76.
- `CNC_tool_database.vtdb`: the shop's Vectric tool database (SQLite).

Shop notes from the same message: 1/4 in bits run at most 167 in/min on this machine; onionskin
passes on small parts drop to 98 in/min so they hold without tabs.
