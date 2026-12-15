# ShopBot .sbp output (inch)

The engine writes the same structure as Vectric's "ShopBot (inch)" post-processor, so the files behave
like the ones the user already runs:

```
'SHOPBOT ROUTER FILE IN INCHES          comment header: extents, material size, home, safe Z
IF %(25)=1 THEN GOTO UNIT_ERROR         abort if ShopBot software is set to metric
SA                                      absolute coordinates
CN, 90                                  ShopBot's standard pre-file custom cut
&PWSafeZ / &PWZorigin / &PWMaterial     variables ShopBot's previewer reads
&Tool = 1                               (C9 follows when "atc": true)
TR,18000                                spindle RPM (ignored on routers without speed control)
C6                                      spindle/router ON
PAUSE 2
MS,3.000,1.000                          move speeds in INCHES PER SECOND: XY, Z
JZ,0.2 / J2,x,y                         jog at safe Z to each start point
M3,x,y,z                                cutting moves
C7                                      spindle OFF
JZ,home_z / J2,home_x,home_y            park
END
UNIT_ERROR:  CN, 91  END                standard unit-error handler
```

Lines end in CRLF because the ShopBot control software runs on Windows.

Z: positive is up. With `"z_zero": "material"` the top of the sheet is Z0 and through cuts end at
`-(T + overcut)`. With `"z_zero": "table"` the spoilboard is Z0 and through cuts end at `-overcut`.

Tabs: on the passes that go deeper than `T - tab_height`, the profile lifts to the tab top over each tab
span (tab width + tool diameter along the path, so the bridge left in the part is about the tab width).

Speeds: ShopBot `MS` is in/s. Typical 1/4 in bit in plywood: 2.5-4.0 in/s with 0.25 in passes at
16,000-18,000 RPM. Divide ipm by 60 when a user gives feeds in ipm.

If the user's machine needs something specific in the header (custom `CN` routines, a different
spindle-start command, a tool change macro), add a key for it to `write_sbp` in `cnc_engine.py`
rather than editing generated files by hand.
