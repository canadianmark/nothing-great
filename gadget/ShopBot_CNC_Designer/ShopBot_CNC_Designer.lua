-- VECTRIC LUA SCRIPT
--[[--------------------------------------------------------------------------
| ShopBot_CNC_Designer.lua - turn a shopbot-cnc-designer DXF into a toolpathed
| Aspire / VCarve job.
|
| What it does, in order:
|   1. Asks for a sheet's .dxf (written by cnc_engine.py next to the .sbp).
|   2. Reads the DXF's layer names and its JOB_INFO records (material, sheet,
|      machine, tool and hold-down settings), and shows a form filled with
|      them. Anything can be changed there; the main tool can also be taken
|      from the tool database. Each FORM_ layer (roundover, ogee, chamfer...)
|      gets a row with a tool picker for its form tool.
|   3. If no job is open, creates one: sheet size, thickness, inches, Z zero on
|      the material surface (or the table), XY datum at the lower-left corner.
|   4. Imports the DXF with Aspire's own importer (unless the toolpath layers
|      already hold vectors) and hides the JOB_INFO layer.
|   5. Creates the toolpaths by layer, in cut order:
|        Pocket <depth>                POCKET_<depth>, offset, climb
|        <form profile>                FORM_<side>_<depth>_<NAME>, picked form tool
|        Inside rough / Outside rough  profiles down to thickness - skin,
|                                      smooth ramp, no tabs, no leads
|        Inside onionskin              final pass, small-part feed
|        Onionskin small parts         final pass on small parts, slow feed
|        Onionskin                     final pass on the other parts
|      (with tabs instead of onionskin: full-depth profiles with tabs)
|   6. Shows a report. Post with File > Save Toolpaths as usual.
|
| Vectric's Cut Depth is measured from the Start Depth: the onionskin passes
| start at (thickness - skin) and cut (skin + overcut) below that.
|
| Written for Aspire 11.5 (Lua 5.2) and checked against the Vectric Gadget SDK
| V12 reference and samples. Every Vectric call is wrapped so that a call this
| version does not support is reported by name instead of stopping the gadget
| with a bare Lua error. The form values are remembered between runs.
----------------------------------------------------------------------------]]

g_version = "2.0.0"
g_title   = "ShopBot CNC Designer"
local REG = "ShopBotCNCDesigner"

-- This shop's proven Aspire settings; JOB_INFO in the DXF overrides them.
DEFAULTS = {
   PROJECT = "ShopBot CNC Designer", SHEET = "1/1", MAT = "",
   T = 0.75, X = 96, Y = 48, Z0 = "material", SAFE = 0.25, HOME_X = 0, HOME_Y = 0, HOME_Z = 3,
   TOOL = "Mortise Compression End Mill (0.25 inch)  Amana", TNUM = 1, DIA = 0.25, PASS = 0.125,
   STEP = 0.4, FEED = 167, PLUNGE = 48, RPM = 18000,
   HOLD = "onionskin", SKIN = 0.02, OVER = 0.01, SMALLFEED = 98, TABW = 0.5, TABH = 0.125,
   CLIMB = 1, RAMP = 4,
}
local NUM_KEYS = { "T", "X", "Y", "SAFE", "HOME_X", "HOME_Y", "HOME_Z", "TNUM", "DIA", "PASS", "STEP", "FEED",
                   "PLUNGE", "RPM", "SKIN", "OVER", "SMALLFEED", "TABW", "TABH", "CLIMB", "RAMP" }
local STR_KEYS = { "Z0", "TOOL", "HOLD" }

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

local function fmt(v)
   local s = string.format("%.3f", v)
   s = string.gsub(s, "0+$", "")
   return (string.gsub(s, "%.$", ""))
end

local function copy(t)
   local c = {}
   for k, v in pairs(t) do c[k] = v end
   return c
end

local function html_escape(s)
   s = string.gsub(tostring(s), "&", "&amp;")
   s = string.gsub(s, "<", "&lt;")
   return (string.gsub(s, ">", "&gt;"))
end

--- What a layer is for, from its name. nil = no toolpath (reference or unknown).
function ClassifyLayer(name)
   if name == "PROFILE_INSIDE_THRU" then return { name = name, kind = "inside" } end
   if name == "PROFILE_OUTSIDE_THRU" or name == "PROFILE_OUTSIDE_THRU_SMALL" then
      return { name = name, kind = "outside" }
   end
   local depth, rest = string.match(name, "^POCKET_(%d*%.?%d+)(.*)$")
   if depth then
      return { name = name, kind = "pocket", depth = tonumber(depth),
               note = trim((string.gsub(rest, "_", " "))) }
   end
   local side, fdepth, label = string.match(name, "^FORM_(%u+)_(%d*%.?%d+)_?(.*)$")
   if side and (side == "OUTSIDE" or side == "INSIDE" or side == "ON") then
      label = trim((string.gsub(label or "", "_", " ")))
      if label == "" then label = "form profile" end
      return { name = name, kind = "form", side = string.lower(side), depth = tonumber(fdepth),
               label = string.lower(label) }
   end
   return nil
end

local REFERENCE_LAYERS = { PART_LABELS = true, SHEET_BOUNDARY = true, JOB_INFO = true, ["0"] = true }

--- Read what the gadget needs from an ASCII DXF: layer names in use, JOB_INFO
--- records, the sheet boundary and the drawing extents. Errors name the line.
function ReadDxf(path)
   local fh, err = io.open(path, "r")
   if fh == nil then error("cannot open " .. tostring(path) .. ": " .. tostring(err), 0) end
   local lines = {}
   for raw in fh:lines() do lines[#lines + 1] = (string.gsub(raw, "\r", "")) end
   fh:close()
   if #lines < 2 then error(path .. " is empty", 0) end
   if string.sub(lines[1], 1, 22) == "AutoCAD Binary DXF" then
      error(path .. " is a binary DXF; save it as ASCII DXF", 0)
   end

   local info = { path = path, layers = {}, has = {}, job = {}, job_found = false, entities = 0,
                  skipped = {} }
   local section, ent = nil, nil
   local minx, miny, maxx, maxy
   local function point(x, y)
      if x == nil or y == nil then return end
      minx = minx and math.min(minx, x) or x; maxx = maxx and math.max(maxx, x) or x
      miny = miny and math.min(miny, y) or y; maxy = maxy and math.max(maxy, y) or y
   end
   local function finish()
      if ent == nil then return end
      local layer = ent.layer or "0"
      if not info.has[layer] then
         info.has[layer] = true
         info.layers[#info.layers + 1] = layer
      end
      if layer == "JOB_INFO" and ent.text and string.sub(ent.text, 1, 6) == "SBCNC|" then
         info.job_found = true
         for _, item in ipairs(split(string.sub(ent.text, 7), "|")) do
            local k, v = string.match(item, "^([%u_]+)=(.*)$")
            if k then info.job[k] = v end
         end
      end
      if layer == "SHEET_BOUNDARY" and #ent.xs > 0 then
         local sx, sy = 0, 0
         for i = 1, #ent.xs do sx = math.max(sx, ent.xs[i]); sy = math.max(sy, ent.ys[i]) end
         info.sheet = { x = sx, y = sy }
      end
      ent = nil
   end

   local i = 1
   while i < #lines do
      local code = tonumber(trim(lines[i]))
      local value = trim(lines[i + 1] or "")
      if code == nil then error(string.format("%s line %d: expected a group code, got '%s'", path, i, lines[i]), 0) end
      if code == 0 then
         if value == "SECTION" then
            finish()
            section = trim(lines[i + 3] or "")
            i = i + 2
         elseif value == "ENDSEC" or value == "EOF" then
            finish()
            section = nil
         elseif section == "ENTITIES" or section == "BLOCKS" then
            if value == "VERTEX" and ent and ent.type == "POLYLINE" then
               ent.in_vertex = true
            elseif value == "SEQEND" then
               finish()
            else
               finish()
               if section == "ENTITIES" then
                  ent = { type = value, xs = {}, ys = {} }
                  info.entities = info.entities + 1
               end
            end
         end
      elseif ent then
         if code == 8 and not ent.in_vertex then ent.layer = value end
         if code == 1 then ent.text = value end
         if code == 10 then ent.px = tonumber(value) end
         if code == 20 and ent.px then
            local y = tonumber(value)
            if not (ent.type == "POLYLINE" and not ent.in_vertex) then
               ent.xs[#ent.xs + 1] = ent.px; ent.ys[#ent.ys + 1] = y
               point(ent.px, y)
            end
            ent.px = nil
         end
         if code == 40 and ent.type == "CIRCLE" and #ent.xs > 0 then
            local r = tonumber(value) or 0
            point(ent.xs[1] - r, ent.ys[1] - r); point(ent.xs[1] + r, ent.ys[1] + r)
         end
      end
      i = i + 2
   end
   finish()
   if info.entities == 0 then error(path .. " has no ENTITIES (is it an ASCII DXF?)", 0) end
   if minx then info.extents = { minx = minx, miny = miny, maxx = maxx, maxy = maxy } end

   info.toolpath_layers, info.forms, info.ignored = {}, {}, {}
   for _, name in ipairs(info.layers) do
      local c = ClassifyLayer(name)
      if c and c.kind == "form" then
         info.forms[#info.forms + 1] = c
      elseif c then
         info.toolpath_layers[#info.toolpath_layers + 1] = c
      elseif not REFERENCE_LAYERS[name] then
         info.ignored[#info.ignored + 1] = name
      end
   end
   table.sort(info.toolpath_layers, function(a, b)
      local order = { pocket = 1, inside = 2, outside = 3 }
      if order[a.kind] ~= order[b.kind] then return order[a.kind] < order[b.kind] end
      if a.kind == "pocket" and a.depth ~= b.depth then return a.depth < b.depth end
      return a.name < b.name
   end)
   return info
end

--- Settings: defaults, then values remembered from the last run, then JOB_INFO.
function MergeSettings(saved, info)
   local s = copy(DEFAULTS)
   for k, v in pairs(saved or {}) do s[k] = v end
   local j = info.job or {}
   for k, v in pairs(j) do
      if k == "HOME" then
         local p = split(v, ",")
         s.HOME_X, s.HOME_Y, s.HOME_Z = tonumber(p[1]) or s.HOME_X, tonumber(p[2]) or s.HOME_Y,
                                        tonumber(p[3]) or s.HOME_Z
      elseif DEFAULTS[k] ~= nil and type(DEFAULTS[k]) == "number" then
         s[k] = tonumber(v) or s[k]
      elseif k ~= "HOME" then
         s[k] = v
      end
   end
   if not info.job_found then
      -- A DXF from elsewhere: take the sheet from the boundary or the drawing extents.
      if info.sheet then
         s.X, s.Y = info.sheet.x, info.sheet.y
      elseif info.extents then
         s.X, s.Y = math.max(s.X, info.extents.maxx), math.max(s.Y, info.extents.maxy)
      end
   end
   return s
end

--- Problems with the settings, as text; empty when they are usable.
function CheckSettings(s)
   local p = {}
   local function need(ok, msg) if not ok then p[#p + 1] = msg end end
   need(s.T > 0 and s.T < 6, "material thickness must be between 0 and 6 in")
   need(s.X > 0 and s.Y > 0, "sheet size must be positive")
   need(s.DIA > 0 and s.DIA < 2, "tool diameter must be between 0 and 2 in")
   need(s.PASS > 0, "pass depth must be positive")
   need(s.STEP > 0 and s.STEP <= 0.9, "stepover must be between 1 and 90 %")
   need(s.FEED > 0 and s.PLUNGE > 0, "feed and plunge rates must be positive")
   need(s.SAFE > 0, "safe Z must be positive")
   need(s.OVER >= 0 and s.OVER < 0.25, "overcut must be between 0 and 0.25 in")
   if s.HOLD == "onionskin" then
      need(s.SKIN > 0 and s.SKIN < s.T, "onionskin must be more than 0 and less than the thickness")
      need(s.SMALLFEED > 0, "small-part feed must be positive")
   else
      need(s.TABW > 0 and s.TABH > 0 and s.TABH < s.T, "tab width and height must be positive, height under the thickness")
   end
   need(s.RAMP >= 0, "ramp distance cannot be negative")
   return p
end

--- The job data the planner uses, from settings and the DXF's layers.
function BuildData(s, info, form_tools)
   local sheet, total = string.match(s.SHEET or "1/1", "^(%d+)/(%d+)$")
   local d = {
      project = s.PROJECT, sheet = tonumber(sheet) or 1, sheet_total = tonumber(total) or 1,
      material = { name = s.MAT, x = s.X, y = s.Y, thickness = s.T },
      machine = { z_zero = s.Z0, safe_z = s.SAFE, home_x = s.HOME_X, home_y = s.HOME_Y, home_z = s.HOME_Z },
      tool = { name = s.TOOL, number = math.floor(s.TNUM + 0.5), diameter = s.DIA, pass_depth = s.PASS,
               stepover = s.STEP, feed = s.FEED, plunge = s.PLUNGE, rpm = math.floor(s.RPM + 0.5) },
      hold = { mode = s.HOLD, skin = s.SKIN, overcut = s.OVER, small_feed = s.SMALLFEED, tab_width = s.TABW,
               tab_height = s.TABH, climb = s.CLIMB ~= 0 },
      ramp = s.RAMP, layers = {}, forms = {},
   }
   for _, l in ipairs(info.toolpath_layers) do d.layers[#d.layers + 1] = copy(l) end
   for i, f in ipairs(info.forms) do
      local c = copy(f)
      local ft = form_tools and form_tools[i] or nil
      if ft then c.tool, c.depth, c.use = ft.tool, ft.depth or c.depth, ft.use end
      d.forms[#d.forms + 1] = c
   end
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
         add{ op = "pocket", name = prefix .. "Pocket " .. fmt(l.depth) .. ((l.note or "") ~= "" and (" " .. l.note) or ""),
              layers = { l.name }, start = 0, depth = l.depth, feed = tool.feed }
      end
   end
   for _, f in ipairs(d.forms or {}) do
      if f.use ~= false then
         local label = string.upper(string.sub(f.label, 1, 1)) .. string.sub(f.label, 2)
         add{ op = "form", side = f.side, name = prefix .. label .. " " .. fmt(f.depth), layers = { f.name },
              start = 0, depth = f.depth, tool = f.tool, feed = nil }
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
-- the form
---------------------------------------------------------------------------

local function row(label, field, unit)
   return string.format('<tr><td class="l">%s</td><td>%s</td><td class="u">%s</td></tr>\n', label, field, unit or "")
end
local function box(id, size)
   return string.format('<input type="text" size="%d" maxlength="80" id="%s">', size or 8, id)
end

--- The dialog's HTML. One row per FORM_ layer, with a tool picker.
function BuildHtml(info, s, problems)
   local h = {}
   local function add(x) h[#h + 1] = x end
   add([[<!DOCTYPE HTML PUBLIC "-//W3C//DTD HTML 4.01 Transitional//EN" "http://www.w3.org/TR/html4/loose.dtd">
<html><head><meta http-equiv="Content-Type" content="text/html; charset=iso-8859-1">
<title>ShopBot CNC Designer</title>
<style type="text/css">
body { background-color: #f0f0f0; font-family: Arial, Helvetica, sans-serif; font-size: 12px; margin: 8px; }
h2 { font-size: 13px; margin: 10px 0 4px 0; border-bottom: 1px solid #999; }
td.l { width: 190px; } td.u { color: #555; } .err { color: #b00000; font-weight: bold; }
.small { color: #555; font-size: 11px; }
</style></head><body>
]])
   if problems and #problems > 0 then
      add('<p class="err">Fix these and press OK again:<br>' .. html_escape(table.concat(problems, "; ")) .. '</p>\n')
   end
   add('<p><b>DXF:</b> <span id="DxfName"></span></p>\n')
   add('<p class="small">' .. (info.job_found and "Settings below came from the DXF's JOB_INFO layer."
       or "This DXF has no JOB_INFO layer; settings are your last-used values. Check the thickness and sheet.")
       .. '</p>\n')
   add('<h2>Material and job</h2><table>\n')
   add(row("Material thickness", box("Thickness"), "in (measure the sheet)"))
   add(row("Sheet / job size X", box("SheetX"), "in"))
   add(row("Sheet / job size Y", box("SheetY"), "in"))
   add('<tr><td class="l">Z zero</td><td colspan="2"><input type="radio" name="ZZero" id="ZZero1"> Material surface'
       .. ' &nbsp; <input type="radio" name="ZZero" id="ZZero2"> Table</td></tr>\n')
   add(row("Safe Z", box("SafeZ"), "in"))
   add(row("Home Z", box("HomeZ"), "in"))
   add('</table>\n<h2>Cutting tool (pockets and profiles)</h2><table>\n')
   add('<tr><td class="l">From tool database</td><td colspan="2"><input type="button" class="ToolPicker" '
       .. 'id="DbToolButton" value="Choose tool..."> <span id="DbToolLabel"></span></td></tr>\n')
   add(row("Tool name", box("ToolName", 46)))
   add(row("Tool number", box("ToolNumber", 4)))
   add(row("Diameter", box("ToolDia"), "in"))
   add(row("Pass depth", box("PassDepth"), "in"))
   add(row("Stepover", box("StepoverPct"), "% of diameter"))
   add(row("Feed rate", box("FeedRate"), "in/min"))
   add(row("Plunge rate", box("PlungeRate"), "in/min"))
   add(row("Spindle speed", box("SpindleRpm"), "RPM"))
   add('</table>\n<h2>Hold-down</h2><table>\n')
   add('<tr><td class="l">Method</td><td colspan="2"><input type="radio" name="HoldMode" id="HoldMode1"> Onionskin'
       .. ' &nbsp; <input type="radio" name="HoldMode" id="HoldMode2"> Tabs</td></tr>\n')
   add(row("Onionskin left on rough passes", box("Skin"), "in"))
   add(row("Overcut into spoilboard", box("Overcut"), "in"))
   add(row("Small-part onionskin feed", box("SmallFeed"), "in/min"))
   add(row("Profile ramp distance", box("Ramp"), "in (0 = plunge)"))
   add(row("Tab width", box("TabWidth"), "in"))
   add(row("Tab height", box("TabHeight"), "in"))
   add('<tr><td class="l">Cut direction</td><td colspan="2"><input type="checkbox" id="Climb"> Climb</td></tr>\n')
   add('</table>\n')
   if #info.forms > 0 then
      add('<h2>Form tools (edge profiles)</h2>\n<p class="small">Pick the bit for each edge profile. '
          .. 'It cuts with its own feeds from the tool database, before the parts are cut free.</p><table>\n')
      for i, f in ipairs(info.forms) do
         add(string.format('<tr><td colspan="3"><input type="checkbox" id="FormUse%d"> <b>%s</b> (%s, layer %s)</td></tr>\n',
             i, html_escape(f.label), f.side, html_escape(f.name)))
         add(string.format('<tr><td class="l">&nbsp;&nbsp;Form tool</td><td colspan="2"><input type="button" '
             .. 'class="ToolPicker" id="FormToolButton%d" value="Choose tool..."> <span id="FormToolLabel%d"></span>'
             .. '</td></tr>\n', i, i))
         add(row("&nbsp;&nbsp;Depth from top", box("FormDepth" .. i), "in"))
      end
      add('</table>\n')
   end
   local layer_names = {}
   for _, l in ipairs(info.toolpath_layers) do layer_names[#layer_names + 1] = l.name end
   add('<p class="small">Toolpath layers found: ' .. html_escape(table.concat(layer_names, ", ")) .. '</p>\n')
   if #info.ignored > 0 then
      add('<p class="small">No toolpath for: ' .. html_escape(table.concat(info.ignored, ", ")) .. '</p>\n')
   end
   add([[<p align="right"><input type="button" class="FormButton" id="ButtonOK" value="OK">
<input type="button" class="FormButton" id="ButtonCancel" value="Cancel"></p>
</body></html>
]])
   return table.concat(h)
end

local function to_inches(v, in_mm) return in_mm and v / 25.4 or v end

--- Tool database pick: copy the tool's numbers into the fields.
function OnToolPicker_DbToolButton(dialog)
   local tool = dialog:GetTool("DbToolButton")
   if tool == nil then return true end
   pcall(function() tool:ConvertRateUnitsTo(Tool.INCHES_MIN) end)
   local mm = tool.InMM and true or false
   pcall(function() dialog:UpdateTextField("ToolName", tool.Name) end)
   pcall(function() dialog:UpdateIntegerField("ToolNumber", tool.ToolNumber) end)
   pcall(function() dialog:UpdateDoubleField("ToolDia", to_inches(tool.ToolDia, mm)) end)
   pcall(function() dialog:UpdateDoubleField("PassDepth", to_inches(tool.Stepdown, mm)) end)
   pcall(function() dialog:UpdateDoubleField("StepoverPct", 100 * tool.Stepover / tool.ToolDia) end)
   pcall(function() dialog:UpdateDoubleField("FeedRate", tool.FeedRate) end)
   pcall(function() dialog:UpdateDoubleField("PlungeRate", tool.PlungeRate) end)
   pcall(function() dialog:UpdateIntegerField("SpindleRpm", tool.SpindleSpeed) end)
   return true
end

local function reg_key(name) return "form_" .. string.gsub(name, "[^%w]", "_") end

local function add_picker_types(dialog, id, types)
   for _, t in ipairs(types) do
      pcall(function() if Tool[t] ~= nil then dialog:AddToolPickerValidToolType(id, Tool[t]) end end)
   end
end

--- Show the form. Returns settings and form-tool choices, or nil if cancelled.
function ShowForm(info, s, problems)
   local html = BuildHtml(info, s, problems)
   local height = math.min(980, 840 + 100 * #info.forms + (problems and #problems > 0 and 40 or 0))
   local dialog = HTML_Dialog(true, html, 620, height, g_title .. " v" .. g_version)
   dialog:AddLabelField("DxfName", html_escape(info.path))
   dialog:AddDoubleField("Thickness", s.T)
   dialog:AddDoubleField("SheetX", s.X)
   dialog:AddDoubleField("SheetY", s.Y)
   dialog:AddRadioGroup("ZZero", s.Z0 == "table" and 2 or 1)
   dialog:AddDoubleField("SafeZ", s.SAFE)
   dialog:AddDoubleField("HomeZ", s.HOME_Z)
   dialog:AddLabelField("DbToolLabel", "")
   pcall(function()
      dialog:AddToolPicker("DbToolButton", "DbToolLabel", ToolDBId())
      add_picker_types(dialog, "DbToolButton", { "END_MILL" })
   end)
   dialog:AddTextField("ToolName", s.TOOL)
   dialog:AddIntegerField("ToolNumber", math.floor(s.TNUM + 0.5))
   dialog:AddDoubleField("ToolDia", s.DIA)
   dialog:AddDoubleField("PassDepth", s.PASS)
   dialog:AddDoubleField("StepoverPct", s.STEP * 100)
   dialog:AddDoubleField("FeedRate", s.FEED)
   dialog:AddDoubleField("PlungeRate", s.PLUNGE)
   dialog:AddIntegerField("SpindleRpm", math.floor(s.RPM + 0.5))
   dialog:AddRadioGroup("HoldMode", s.HOLD == "tabs" and 2 or 1)
   dialog:AddDoubleField("Skin", s.SKIN)
   dialog:AddDoubleField("Overcut", s.OVER)
   dialog:AddDoubleField("SmallFeed", s.SMALLFEED)
   dialog:AddDoubleField("Ramp", s.RAMP)
   dialog:AddDoubleField("TabWidth", s.TABW)
   dialog:AddDoubleField("TabHeight", s.TABH)
   dialog:AddCheckBox("Climb", s.CLIMB ~= 0)
   for i, f in ipairs(info.forms) do
      dialog:AddCheckBox("FormUse" .. i, true)
      dialog:AddLabelField("FormToolLabel" .. i, "")
      local id = ToolDBId()
      pcall(function() id:LoadDefaults(REG, reg_key(f.name)) end)
      pcall(function()
         dialog:AddToolPicker("FormToolButton" .. i, "FormToolLabel" .. i, id)
         add_picker_types(dialog, "FormToolButton" .. i,
                          { "FORM_TOOL", "VBIT", "BALL_NOSE", "RADIUSED_END_MILL", "END_MILL" })
      end)
      dialog:AddDoubleField("FormDepth" .. i, f.depth)
   end

   if not dialog:ShowDialog() then return nil end

   local n = copy(s)
   n.T = dialog:GetDoubleField("Thickness")
   n.X = dialog:GetDoubleField("SheetX")
   n.Y = dialog:GetDoubleField("SheetY")
   n.Z0 = (dialog:GetRadioIndex("ZZero") == 2) and "table" or "material"
   n.SAFE = dialog:GetDoubleField("SafeZ")
   n.HOME_Z = dialog:GetDoubleField("HomeZ")
   n.TOOL = trim(dialog:GetTextField("ToolName"))
   n.TNUM = dialog:GetIntegerField("ToolNumber")
   n.DIA = dialog:GetDoubleField("ToolDia")
   n.PASS = dialog:GetDoubleField("PassDepth")
   n.STEP = dialog:GetDoubleField("StepoverPct") / 100
   n.FEED = dialog:GetDoubleField("FeedRate")
   n.PLUNGE = dialog:GetDoubleField("PlungeRate")
   n.RPM = dialog:GetIntegerField("SpindleRpm")
   n.HOLD = (dialog:GetRadioIndex("HoldMode") == 2) and "tabs" or "onionskin"
   n.SKIN = dialog:GetDoubleField("Skin")
   n.OVER = dialog:GetDoubleField("Overcut")
   n.SMALLFEED = dialog:GetDoubleField("SmallFeed")
   n.RAMP = dialog:GetDoubleField("Ramp")
   n.TABW = dialog:GetDoubleField("TabWidth")
   n.TABH = dialog:GetDoubleField("TabHeight")
   n.CLIMB = dialog:GetCheckBox("Climb") and 1 or 0
   local forms = {}
   for i, f in ipairs(info.forms) do
      local tool
      pcall(function() tool = dialog:GetTool("FormToolButton" .. i) end)
      forms[i] = { use = dialog:GetCheckBox("FormUse" .. i), depth = dialog:GetDoubleField("FormDepth" .. i),
                   tool = tool }
   end
   return n, forms
end

---------------------------------------------------------------------------
-- remembered settings
---------------------------------------------------------------------------

function LoadSaved()
   local saved = {}
   pcall(function()
      local r = Registry(REG)
      if r:GetString("SAVED", "") ~= "1" then return end
      for _, k in ipairs(NUM_KEYS) do saved[k] = r:GetDouble(k, DEFAULTS[k]) end
      for _, k in ipairs(STR_KEYS) do saved[k] = r:GetString(k, DEFAULTS[k]) end
   end)
   return saved
end

function SaveSettings(s, info, forms)
   pcall(function()
      local r = Registry(REG)
      for _, k in ipairs(NUM_KEYS) do r:SetDouble(k, s[k]) end
      for _, k in ipairs(STR_KEYS) do r:SetString(k, s[k]) end
      r:SetString("SAVED", "1")
   end)
   for i, f in ipairs(info.forms) do
      local t = forms and forms[i] and forms[i].tool
      if t then pcall(function() t.ToolDBId:SaveDefaults(REG, reg_key(f.name)) end) end
   end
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

local function layer_has_vectors(job, name)
   local found = false
   pcall(function()
      local layer = job.LayerManager:FindLayerWithName(name)
      found = (layer ~= nil and layer:GetHeadPosition() ~= nil)
   end)
   return found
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

local SIDES = { inside = "PROFILE_INSIDE", outside = "PROFILE_OUTSIDE", on = "PROFILE_ON" }

local function profile_data(d, step)
   local profile = ProfileParameterData()
   profile.StartDepth = step.start
   profile.CutDepth = step.depth          -- measured from StartDepth
   profile.ProfileSide = ProfileParameterData[SIDES[step.side]]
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
   return profile
end

local function no_leads()
   local leads = LeadInOutData()
   leads.DoLeadIn = false
   leads.DoLeadOut = false
   return leads
end

local function create_profile(d, step)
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
   local tool = make_tool(d, step.feed)
   return ToolpathManager():CreateProfilingToolpath(step.name, tool, profile_data(d, step), ramping, no_leads(),
                                                    make_pos(d), make_selector(step.layers), true, true)
end

local function create_form(d, step)
   -- The form tool cuts with its own database settings, in one pass to the depth asked.
   local ramping = RampingData()
   ramping.DoRamping = false
   pcall(function() if step.depth > step.tool.Stepdown then step.tool.Stepdown = step.depth end end)
   return ToolpathManager():CreateProfilingToolpath(step.name, step.tool, profile_data(d, step), ramping,
                                                    no_leads(), make_pos(d), make_selector(step.layers), true, true)
end

---------------------------------------------------------------------------
-- main
---------------------------------------------------------------------------

local function pick_file()
   local fd = FileDialog()
   local ok = fd:FileOpen("dxf", "*.dxf", "DXF files (*.dxf)|*.dxf||")
   if not ok then return nil end
   return fd.PathName
end

local function box_msg(s) DisplayMessageBox(g_title .. "\r\n\r\n" .. s) end

function main(script_path)
   g_errors, g_notes = {}, {}

   -- 1. DXF
   local path = try("FileDialog", pick_file)
   if path == nil then
      if #g_errors > 0 then box_msg("Could not open the file dialog:\r\n" .. g_errors[1]) end
      return false
   end
   local ok, info = pcall(ReadDxf, path)
   if not ok then
      box_msg("Could not read the DXF:\r\n" .. tostring(info))
      return false
   end
   if #info.toolpath_layers == 0 and #info.forms == 0 then
      box_msg("No toolpath layers in " .. path .. ".\r\n\r\nThe gadget toolpaths these layers: POCKET_<depth>, "
         .. "PROFILE_INSIDE_THRU, PROFILE_OUTSIDE_THRU, PROFILE_OUTSIDE_THRU_SMALL and FORM_<side>_<depth>_<name>. "
         .. "Layers found: " .. table.concat(info.layers, ", "))
      return false
   end

   -- 2. Form
   local s = MergeSettings(LoadSaved(), info)
   local forms, problems
   while true do
      local shown, n, f = pcall(ShowForm, info, s, problems)
      if not shown then
         box_msg("Could not show the settings form:\r\n" .. tostring(n))
         return false
      end
      if n == nil then return false end
      s, forms = n, f
      problems = CheckSettings(s)
      if #problems == 0 then break end
   end
   SaveSettings(s, info, forms)
   local d = BuildData(s, info, forms)
   local T = d.material.thickness

   -- 3. Job
   local job = VectricJob()
   if not job.Exists then
      local made = try("CreateNewJob", function()
         return CreateNewJob(d.project or "ShopBot CNC Designer",
                             Box2D(Point2D(0, 0), Point2D(d.material.x, d.material.y)),
                             T, false, d.machine.z_zero ~= "table")
      end)
      job = VectricJob()
      if not made and not job.Exists then
         box_msg("Could not create the job:\r\n" .. table.concat(g_errors, "\r\n")
            .. "\r\n\r\nCreate it by hand (" .. fmt(d.material.x) .. " x " .. fmt(d.material.y) .. " x "
            .. fmt(T) .. " in, lower-left datum, Z zero on the material surface) and run the gadget again.")
         return false
      end
      note(string.format("Created a %s x %s x %s in job.", fmt(d.material.x), fmt(d.material.y), fmt(T)))
   else
      local mb = try("MaterialBlock", function() return MaterialBlock() end)
      if mb ~= nil and math.abs((mb.Thickness or T) - T) > 0.001 then
         note(string.format("WARNING: the open job is %s in thick but the form says %s in. Depths follow the "
            .. "form; fix the job size if the form is right.", fmt(mb.Thickness), fmt(T)))
      end
   end

   -- 4. Vectors: Aspire's own DXF import keeps the layers.
   local all_layers = {}
   for _, l in ipairs(d.layers) do all_layers[#all_layers + 1] = l.name end
   for _, f in ipairs(d.forms) do all_layers[#all_layers + 1] = f.name end
   local existing = false
   for _, name in ipairs(all_layers) do
      if layer_has_vectors(job, name) then existing = true end
   end
   if existing then
      note("The toolpath layers already hold vectors, so the DXF was not imported again.")
   else
      local imported = try("ImportDxfDwg", function() return job:ImportDxfDwg(path) end)
      if not imported then
         box_msg("Aspire could not import " .. path .. ".\r\n" .. table.concat(g_errors, "\r\n")
            .. "\r\n\r\nImport it with File > Import > Import Vectors, then run the gadget again; "
            .. "it will use the imported layers.")
         return false
      end
      note("Imported the DXF.")
   end
   pcall(function() job.LayerManager:FindLayerWithName("JOB_INFO").Visible = false end)
   for _, name in ipairs(all_layers) do
      if not layer_has_vectors(job, name) then
         g_errors[#g_errors + 1] = "layer " .. name .. " has no vectors after the import"
      end
   end
   pcall(function() job:Refresh2DView() end)

   -- 5. Toolpaths. Clear the 2D selection so only the layer filters pick vectors.
   pcall(function() job.Selection:Clear() end)
   local plan = BuildPlan(d)
   local created, lines = 0, {}
   for _, f in ipairs(d.forms) do
      if f.use == false then lines[#lines + 1] = "  --  " .. f.label .. "  skipped (unticked)" end
   end
   for _, step in ipairs(plan) do
      local id
      if step.op == "form" and step.tool == nil then
         lines[#lines + 1] = "  --  " .. step.name .. "  NOT CREATED: no form tool picked"
      else
         id = try("toolpath '" .. step.name .. "'", function()
            if step.op == "pocket" then return create_pocket(d, step) end
            if step.op == "form" then return create_form(d, step) end
            return create_profile(d, step)
         end)
         if id ~= nil then
            created = created + 1
            local feed = step.op == "form" and ("tool " .. tostring(step.tool.Name)) or (fmt(step.feed) .. " in/min")
            lines[#lines + 1] = string.format("  OK  %s  (start %s, cut %s, %s)", step.name, fmt(step.start),
                                              fmt(step.depth), feed)
         else
            lines[#lines + 1] = "  --  " .. step.name .. "  NOT CREATED"
         end
      end
   end
   pcall(function() job:Refresh2DView() end)

   -- 6. Report
   local msg = string.format("%s v%s\r\n%s, sheet %s of %s\r\n\r\n%s\r\n\r\n%d of %d toolpaths created:\r\n%s",
      g_title, g_version, d.project or "", tostring(d.sheet or 1), tostring(d.sheet_total or 1),
      table.concat(g_notes, "\r\n"), created, #plan, table.concat(lines, "\r\n"))
   if #info.ignored > 0 then
      msg = msg .. "\r\n\r\nNo toolpath rule for layer(s): " .. table.concat(info.ignored, ", ")
   end
   if #g_errors > 0 then
      msg = msg .. "\r\n\r\nProblems (send these back so the gadget can be fixed):\r\n" .. table.concat(g_errors, "\r\n")
   end
   msg = msg .. "\r\n\r\nCheck the preview, then File > Save Toolpaths with your ShopBot post."
   DisplayMessageBox(msg)
   return #g_errors == 0
end
