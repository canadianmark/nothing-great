-- VECTRIC LUA SCRIPT
--[[--------------------------------------------------------------------------
| ShopBot_CNC_Designer.lua - build a toolpathed Aspire / VCarve job from the
| shopbot-cnc-designer skill's <project>_sheet<N>_vectric.txt file.
|
| What it does, in order:
|   1. Asks for a sheet's _vectric.txt file (written by cnc_engine.py next to
|      the .sbp, .dxf and cut list).
|   2. If no job is open, creates one: sheet size, thickness, inches, Z zero
|      on the material surface (or the table, if the design says so), XY datum
|      at the lower-left corner.
|   3. Draws every vector onto its toolpath layer (POCKET_<depth>,
|      PROFILE_INSIDE_THRU, PROFILE_OUTSIDE_THRU, PROFILE_OUTSIDE_THRU_SMALL).
|      If those layers already hold vectors (you imported the .dxf), it uses
|      them as they are and draws nothing.
|   4. Creates the toolpaths in cut order, all with the tool from the file:
|        Pocket <depth>                one per pocket layer, offset, climb
|        Inside rough / Outside rough  profiles down to thickness - skin,
|                                      smooth ramp, no tabs, no leads
|        Inside onionskin              final pass, small-part feed
|        Onionskin small parts         final pass on small parts, slow feed
|        Onionskin                     final pass on the other parts
|   5. Shows a report. Post with File > Save Toolpaths as usual.
|
| Vectric's Cut Depth is measured from the Start Depth: the onionskin passes
| start at (thickness - skin) and cut (skin + overcut) below that.
|
| Written for Aspire 11.5 (Lua 5.2) and checked against the Vectric Gadget
| SDK V12 reference and samples. Every Vectric call is wrapped so that a call
| this version does not support is reported by name instead of stopping the
| gadget with a bare Lua error.
|
| Install: copy the ShopBot_CNC_Designer folder into the Gadgets folder
| (Gadgets > Browse Gadget Files in Aspire), then restart Aspire or use
| Gadgets > Refresh. Run it from the Gadgets menu.
----------------------------------------------------------------------------]]

g_version = "1.0.0"
g_title   = "ShopBot CNC Designer"

local EPS = 1e-6

---------------------------------------------------------------------------
-- small helpers (plain Lua, testable outside Vectric)
---------------------------------------------------------------------------

local function split(s, sep)
   local out, start = {}, 1
   while true do
      local i = string.find(s, sep, start, true)
      if not i then
         out[#out + 1] = string.sub(s, start)
         return out
      end
      out[#out + 1] = string.sub(s, start, i - 1)
      start = i + #sep
   end
end

local function trim(s)
   return (string.gsub(s, "^%s*(.-)%s*$", "%1"))
end

local function num(s, what)
   local v = tonumber(s)
   if v == nil then error("bad number for " .. what .. ": '" .. tostring(s) .. "'", 0) end
   return v
end

local function fmt(v)
   local s = string.format("%.3f", v)
   s = string.gsub(s, "0+$", "")
   return (string.gsub(s, "%.$", ""))
end

--- Parse a _vectric.txt file into a table. Errors carry the line number.
function ReadData(path)
   local fh, err = io.open(path, "r")
   if fh == nil then error("cannot open " .. tostring(path) .. ": " .. tostring(err), 0) end
   local d = { layers = {}, polys = {}, circles = {}, labels = {}, path = path }
   local n = 0
   for raw in fh:lines() do
      n = n + 1
      local line = trim(string.gsub(raw, "\r", ""))
      if line ~= "" and string.sub(line, 1, 1) ~= "#" then
         local f = split(line, "|")
         local rec = f[1]
         local ok, perr = pcall(function()
            if rec == "FORMAT" then
               d.format = num(f[2], "FORMAT")
            elseif rec == "PROJECT" then
               d.project = f[2]
            elseif rec == "SHEET" then
               d.sheet, d.sheet_total, d.base = num(f[2], "sheet"), num(f[3], "sheet total"), f[4]
            elseif rec == "MATERIAL" then
               d.material = { name = f[2], x = num(f[3], "sheet x"), y = num(f[4], "sheet y"),
                              thickness = num(f[5], "thickness") }
            elseif rec == "MACHINE" then
               d.machine = { z_zero = f[2], safe_z = num(f[3], "safe z"), home_x = num(f[4], "home x"),
                             home_y = num(f[5], "home y"), home_z = num(f[6], "home z") }
            elseif rec == "TOOL" then
               d.tool = { name = f[2], number = num(f[3], "tool number"), diameter = num(f[4], "diameter"),
                          pass_depth = num(f[5], "pass depth"), stepover = num(f[6], "stepover"),
                          feed = num(f[7], "feed"), plunge = num(f[8], "plunge"), rpm = num(f[9], "rpm") }
            elseif rec == "HOLD" then
               d.hold = { mode = f[2], skin = num(f[3], "skin"), overcut = num(f[4], "overcut"),
                          small_feed = num(f[5], "small feed"), tab_width = num(f[6], "tab width"),
                          tab_height = num(f[7], "tab height"), climb = (f[8] ~= "conventional") }
            elseif rec == "RAMP" then
               d.ramp = num(f[2], "ramp")
            elseif rec == "LAYER" then
               d.layers[#d.layers + 1] = { name = f[2], kind = f[3],
                                           depth = (f[3] == "pocket") and num(f[4], "pocket depth") or nil,
                                           note = f[5] or "" }
            elseif rec == "POLY" then
               local pts = {}
               for _, xy in ipairs(split(f[3], ";")) do
                  local p = split(xy, ",")
                  pts[#pts + 1] = { num(p[1], "x"), num(p[2], "y") }
               end
               if #pts < 3 then error("polyline with fewer than 3 points", 0) end
               d.polys[#d.polys + 1] = { layer = f[2], pts = pts }
            elseif rec == "CIRCLE" then
               d.circles[#d.circles + 1] = { layer = f[2], x = num(f[3], "x"), y = num(f[4], "y"),
                                             r = num(f[5], "radius") }
            elseif rec == "LABEL" then
               d.labels[#d.labels + 1] = { x = num(f[2], "x"), y = num(f[3], "y"), text = f[5] }
            elseif rec == "END" then
               d.complete = true
            end
         end)
         if not ok then
            fh:close()
            error(string.format("%s line %d: %s", path, n, tostring(perr)), 0)
         end
      end
   end
   fh:close()
   if d.format ~= 1 then error("unsupported or missing FORMAT (expected 1) in " .. path, 0) end
   for _, k in ipairs({ "material", "machine", "tool", "hold" }) do
      if d[k] == nil then error("missing " .. string.upper(k) .. " record in " .. path, 0) end
   end
   if not d.complete then error(path .. " is truncated (no END record)", 0) end
   d.ramp = d.ramp or 0
   return d
end

--- The toolpath plan: a list of steps, in cut order. Pure data, no Vectric calls.
function BuildPlan(d)
   local T, h, tool = d.material.thickness, d.hold, d.tool
   local through = T + h.overcut
   local onion = (h.mode == "onionskin")
   local rough = onion and (T - h.skin) or through
   local slow = math.min(h.small_feed, tool.feed)
   local prefix = (d.sheet_total or 1) > 1 and string.format("S%d ", d.sheet) or ""
   local has, outs = {}, {}
   for _, l in ipairs(d.layers) do has[l.name] = l end
   for _, n in ipairs({ "PROFILE_OUTSIDE_THRU", "PROFILE_OUTSIDE_THRU_SMALL" }) do
      if has[n] then outs[#outs + 1] = n end
   end
   local plan = {}
   local function add(step) plan[#plan + 1] = step end

   for _, l in ipairs(d.layers) do
      if l.kind == "pocket" then
         add{ op = "pocket", name = prefix .. "Pocket " .. fmt(l.depth) .. (l.note ~= "" and (" " .. l.note) or ""),
              layers = { l.name }, start = 0, depth = l.depth, feed = tool.feed }
      end
   end
   if has.PROFILE_INSIDE_THRU then
      add{ op = "profile", side = "inside", name = prefix .. (onion and "Inside rough" or "Inside"),
           layers = { "PROFILE_INSIDE_THRU" }, start = 0, depth = rough, feed = tool.feed, tabs = not onion }
   end
   if #outs > 0 then
      add{ op = "profile", side = "outside", name = prefix .. (onion and "Outside rough" or "Outside"),
           layers = outs, start = 0, depth = rough, feed = tool.feed, tabs = not onion }
   end
   if onion then
      local final = through - rough
      if has.PROFILE_INSIDE_THRU then
         add{ op = "profile", side = "inside", name = prefix .. "Inside onionskin " .. fmt(slow),
              layers = { "PROFILE_INSIDE_THRU" }, start = rough, depth = final, feed = slow }
      end
      if has.PROFILE_OUTSIDE_THRU_SMALL then
         add{ op = "profile", side = "outside", name = prefix .. "Onionskin small parts " .. fmt(slow),
              layers = { "PROFILE_OUTSIDE_THRU_SMALL" }, start = rough, depth = final, feed = slow }
      end
      if has.PROFILE_OUTSIDE_THRU then
         add{ op = "profile", side = "outside", name = prefix .. "Onionskin " .. fmt(tool.feed),
              layers = { "PROFILE_OUTSIDE_THRU" }, start = rough, depth = final, feed = tool.feed }
      end
   end
   return plan
end

---------------------------------------------------------------------------
-- Vectric calls, each wrapped so failures are reported by name
---------------------------------------------------------------------------

local g_errors, g_notes = {}, {}

local function try(what, fn)
   local ok, a, b = pcall(fn)
   if not ok then
      g_errors[#g_errors + 1] = what .. ": " .. tostring(a)
      return nil
   end
   return a, b
end

local function note(s) g_notes[#g_notes + 1] = s end

--- AppendPoint / LineTo take Point2D in some builds and x, y in others.
local function contour_call(contour, method, x, y)
   local ok = pcall(function() contour[method](contour, Point2D(x, y)) end)
   if not ok then contour[method](contour, x, y) end
end

local function poly_contour(pts)
   local c = Contour(0.0)
   contour_call(c, "AppendPoint", pts[1][1], pts[1][2])
   for i = 2, #pts do contour_call(c, "LineTo", pts[i][1], pts[i][2]) end
   contour_call(c, "LineTo", pts[1][1], pts[1][2])
   return c
end

local function circle_contour(cx, cy, r)
   local ok, c = pcall(function() return CreateCircle(cx, cy, r, 0.0, 0.0) end)
   if ok and c ~= nil then return c end
   -- Fallback: two half-circle arcs (bulge 1 = 180 degrees, counter-clockwise).
   c = Contour(0.0)
   contour_call(c, "AppendPoint", cx + r, cy)
   c:ArcTo(Point2D(cx - r, cy), 1.0)
   c:ArcTo(Point2D(cx + r, cy), 1.0)
   return c
end

-- SDK: CadLayer:SetColour takes red, green, blue in the range 0.0 - 1.0.
local LAYER_RGB = {
   PROFILE_OUTSIDE_THRU = { 0.0, 0.0, 1.0 }, PROFILE_OUTSIDE_THRU_SMALL = { 0.0, 0.6, 1.0 },
   PROFILE_INSIDE_THRU = { 0.0, 0.6, 0.0 },
}

local function layer_has_vectors(job, name)
   local found = false
   pcall(function()
      local layer = job.LayerManager:FindLayerWithName(name)
      found = (layer ~= nil and layer:GetHeadPosition() ~= nil)
   end)
   return found
end

function DrawVectors(job, d)
   local made, layers = 0, {}
   local function layer(name)
      if layers[name] == nil then
         layers[name] = job.LayerManager:GetLayerWithName(name)
         local rgb = LAYER_RGB[name] or { 0.8, 0.0, 0.0 }
         pcall(function() layers[name]:SetColour(rgb[1], rgb[2], rgb[3]) end)
      end
      return layers[name]
   end
   for i, p in ipairs(d.polys) do
      try("draw " .. p.layer .. " vector " .. i, function()
         layer(p.layer):AddObject(CreateCadContour(poly_contour(p.pts)), true)
         made = made + 1
      end)
   end
   for i, c in ipairs(d.circles) do
      try("draw " .. c.layer .. " circle " .. i, function()
         layer(c.layer):AddObject(CreateCadContour(circle_contour(c.x, c.y, c.r)), true)
         made = made + 1
      end)
   end
   return made
end

local function make_tool(d, feed)
   local t = d.tool
   local tool = Tool(t.name, Tool.END_MILL)
   tool.InMM          = false
   tool.ToolDia       = t.diameter
   tool.Stepdown      = t.pass_depth
   tool.Stepover      = t.diameter * t.stepover
   pcall(function() tool.ClearStepover = t.diameter * t.stepover end)
   tool.RateUnits     = Tool.INCHES_MIN
   tool.FeedRate      = feed
   tool.PlungeRate    = t.plunge
   tool.SpindleSpeed  = t.rpm
   tool.ToolNumber    = t.number
   pcall(function() tool.Notes = "Set by the ShopBot CNC Designer gadget" end)
   return tool
end

local function make_pos(d)
   local m = d.machine
   local pos = ToolpathPosData()
   -- Home Z is absolute; with Z zero on the table it sits above the material top.
   local top = (m.z_zero == "table") and d.material.thickness or 0
   pos:SetHomePosition(m.home_x, m.home_y, m.home_z + top)
   pos.SafeZGap = m.safe_z
   return pos
end

local function make_selector(layers)
   local sel = GeometrySelector()
   sel.GeometryFilterUsed = true
   sel.OnlyOnLayers = true
   for _, name in ipairs(layers) do sel:AddLayerName(name) end
   sel.MixedGroupsOk = true
   sel.SelectClosed = true
   sel.SelectOpen = false
   sel:ApplySelector()
   return sel
end

local function cut_direction(d)
   return d.hold.climb and ProfileParameterData.CLIMB_DIRECTION or ProfileParameterData.CONVENTIONAL_DIRECTION
end

local function create_pocket(d, step)
   local pocket = PocketParameterData()
   pocket.StartDepth = step.start
   pocket.CutDepth = step.depth
   pocket.CutDirection = cut_direction(d)
   pocket.Allowance = 0.0
   pocket.DoRasterClearance = false        -- offset clearance, as in the reference job
   pocket.DoRamping = false
   pocket.UseAreaClearTool = false
   pcall(function() pocket.ProjectToolpath = false end)
   local tool = make_tool(d, step.feed)
   return ToolpathManager():CreatePocketingToolpath(step.name, tool, nil, pocket, make_pos(d),
                                                    make_selector(step.layers), true, true)
end

local function create_profile(d, step)
   local profile = ProfileParameterData()
   profile.StartDepth = step.start
   profile.CutDepth = step.depth          -- measured from StartDepth
   profile.ProfileSide = (step.side == "inside") and ProfileParameterData.PROFILE_INSIDE
                                                  or ProfileParameterData.PROFILE_OUTSIDE
   profile.CutDirection = cut_direction(d)
   profile.Allowance = 0.0
   profile.KeepStartPoints = false
   profile.CreateSquareCorners = false
   profile.CornerSharpen = false
   profile.UseTabs = step.tabs and true or false
   if profile.UseTabs then
      profile.TabLength = d.hold.tab_width
      profile.TabThickness = d.hold.tab_height
      profile.Use3dTabs = true
   end
   pcall(function() profile.ProjectToolpath = false end)

   local ramping = RampingData()
   ramping.DoRamping = (d.ramp or 0) > 0
   if ramping.DoRamping then
      -- SDK ramp types are RAMP_LINEAR, RAMP_ZIG_ZAG and RAMP_SPIRAL; LINEAR is the
      -- one-direction ramp along the path that Aspire's dialog calls Smooth.
      ramping.RampType = RampingData.RAMP_LINEAR
      ramping.RampConstraint = RampingData.CONSTRAIN_DISTANCE
      ramping.RampDistance = d.ramp
      ramping.RampOnLeadIn = false
   end

   local leads = LeadInOutData()
   leads.DoLeadIn = false
   leads.DoLeadOut = false

   local tool = make_tool(d, step.feed)
   return ToolpathManager():CreateProfilingToolpath(step.name, tool, profile, ramping, leads, make_pos(d),
                                                    make_selector(step.layers), true, true)
end

---------------------------------------------------------------------------
-- main
---------------------------------------------------------------------------

local function pick_file()
   local fd = FileDialog()
   local ok = fd:FileOpen("txt", "*_vectric.txt",
                          "ShopBot CNC Designer data (*_vectric.txt)|*_vectric.txt|Text files (*.txt)|*.txt||")
   if not ok then return nil end
   return fd.PathName
end

function main(script_path)
   g_errors, g_notes = {}, {}

   local path = try("FileDialog", pick_file)
   if path == nil then
      if #g_errors > 0 then
         DisplayMessageBox(g_title .. "\r\n\r\nCould not open the file dialog:\r\n" .. g_errors[1])
      end
      return false
   end

   local ok, d = pcall(ReadData, path)
   if not ok then
      DisplayMessageBox(g_title .. "\r\n\r\nCould not read the data file:\r\n" .. tostring(d))
      return false
   end
   local T = d.material.thickness

   -- 1. Job
   local job = VectricJob()
   if not job.Exists then
      local made = try("CreateNewJob", function()
         return CreateNewJob(d.project or "ShopBot CNC Designer",
                             Box2D(Point2D(0, 0), Point2D(d.material.x, d.material.y)),
                             T, false, d.machine.z_zero ~= "table")
      end)
      job = VectricJob()
      if not made and not job.Exists then
         DisplayMessageBox(g_title .. "\r\n\r\nCould not create the job:\r\n" .. table.concat(g_errors, "\r\n")
            .. "\r\n\r\nCreate it by hand (" .. fmt(d.material.x) .. " x " .. fmt(d.material.y) .. " x "
            .. fmt(T) .. " in, lower-left datum, Z zero on the material surface) and run the gadget again.")
         return false
      end
      note(string.format("Created a %s x %s x %s in job.", fmt(d.material.x), fmt(d.material.y), fmt(T)))
   else
      local mb = try("MaterialBlock", function() return MaterialBlock() end)
      if mb ~= nil and math.abs((mb.Thickness or T) - T) > 0.001 then
         note(string.format("WARNING: the open job is %s in thick but the design is %s in. Depths come from "
            .. "the design; fix the job size or regenerate the design.", fmt(mb.Thickness), fmt(T)))
      end
   end

   -- 2. Vectors
   local existing = false
   for _, l in ipairs(d.layers) do
      if layer_has_vectors(job, l.name) then existing = true end
   end
   if existing then
      note("Toolpath layers already hold vectors (imported DXF?); used them as they are.")
   else
      local made = DrawVectors(job, d)
      note(string.format("Drew %d vectors on %d layers.", made, #d.layers))
   end
   pcall(function() job:Refresh2DView() end)

   -- 3. Toolpaths. Clear the 2D selection so only the layer filters pick vectors.
   pcall(function() job.Selection:Clear() end)
   local plan = BuildPlan(d)
   local created, lines = 0, {}
   for _, step in ipairs(plan) do
      local id = try("toolpath '" .. step.name .. "'", function()
         if step.op == "pocket" then return create_pocket(d, step) end
         return create_profile(d, step)
      end)
      if id ~= nil then
         created = created + 1
         lines[#lines + 1] = string.format("  OK  %s  (start %s, cut %s, %s in/min)", step.name,
                                           fmt(step.start), fmt(step.depth), fmt(step.feed))
      else
         lines[#lines + 1] = "  --  " .. step.name .. "  NOT CREATED"
      end
   end
   pcall(function() job:Refresh2DView() end)

   -- 4. Report
   local msg = string.format("%s v%s\r\n%s, sheet %s of %s\r\n\r\n%s\r\n\r\n%d of %d toolpaths created:\r\n%s",
      g_title, g_version, d.project or "", tostring(d.sheet or 1), tostring(d.sheet_total or 1),
      table.concat(g_notes, "\r\n"), created, #plan, table.concat(lines, "\r\n"))
   if #g_errors > 0 then
      msg = msg .. "\r\n\r\nProblems (send these back so the gadget can be fixed):\r\n" .. table.concat(g_errors, "\r\n")
   end
   msg = msg .. "\r\n\r\nCheck the preview, then File > Save Toolpaths with your ShopBot post."
   DisplayMessageBox(msg)
   return #g_errors == 0
end
