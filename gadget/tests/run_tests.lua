--[[ Run with:  lua5.2 gadget/tests/run_tests.lua <sheet .dxf from cnc_engine.py>
Loads the gadget against the mock Vectric API and checks what it builds. A
DXF with FORM_ layers also exercises the form-tool rows. ]]

local here = (arg[0]:match("^(.*)[/\\]") or ".")
package.path = here .. "/?.lua;" .. package.path
local M = require("mock_vectric")
M.install()
dofile(here .. "/../ShopBot_CNC_Designer/ShopBot_CNC_Designer.lua")

local dxf = assert(arg[1], "pass a sheet .dxf to test against")
local failures, checks = 0, 0
local function eq(what, got, want)
   checks = checks + 1
   local ok = (type(want) == "number" and type(got) == "number") and math.abs(got - want) < 1e-6 or got == want
   if not ok then
      failures = failures + 1
      print(string.format("FAIL %s: got %s, want %s", what, tostring(got), tostring(want)))
   end
end
local function truthy(what, v) eq(what, not not v, true) end
local function run(opts)
   M.reset(opts)
   local ok, res = pcall(main, ".")
   if not ok then
      failures = failures + 1
      print("FAIL main raised: " .. tostring(res))
      return nil
   end
   return res
end

local info = ReadDxf(dxf)
local j = info.job
truthy("DXF has JOB_INFO", info.job_found)
local T, SX, SY = tonumber(j.T), tonumber(j.X), tonumber(j.Y)
local FEED, SKIN, OVER = tonumber(j.FEED), tonumber(j.SKIN), tonumber(j.OVER)
local SLOW = math.min(tonumber(j.SMALLFEED), FEED)
local forms = info.forms
local picked = {}
for i, f in ipairs(forms) do picked["FormToolButton" .. i] = M.new_tool("Form bit " .. i, "FORM_TOOL") end

-- 1. fresh run: no job open, form accepted as filled from JOB_INFO
truthy("main returns true", run{ file = dxf, picked = picked })
truthy("job created", M.new_job)
eq("job width", M.new_job.bounds.trc.x, SX)
eq("job height", M.new_job.bounds.trc.y, SY)
eq("job origin x", M.new_job.bounds.blc.x, 0)
eq("job thickness", M.new_job.thickness, T)
eq("job inches", M.new_job.in_mm, false)
eq("job z zero on surface", M.new_job.on_surface, j.Z0 ~= "table")
eq("DXF imported once", #M.imports, 1)
eq("imported the picked file", M.imports[1], dxf)
eq("JOB_INFO layer hidden", M.layers.JOB_INFO and M.layers.JOB_INFO.Visible, false)
eq("one dialog", #M.dialogs, 1)
local dlg = M.dialogs[1]
eq("dialog html is inline", dlg.local_html, true)
eq("form thickness", dlg.fields.Thickness, T)
eq("form tool name", dlg.fields.ToolName, j.TOOL)
eq("form feed", dlg.fields.FeedRate, FEED)
eq("form stepover %", dlg.fields.StepoverPct, tonumber(j.STEP) * 100)
eq("form hold radio", dlg.fields.HoldMode, j.HOLD == "tabs" and 2 or 1)
truthy("db tool picker", dlg.pickers.DbToolButton)
eq("form rows", #forms > 0 and dlg.pickers.FormToolButton1 ~= nil or #forms == 0, true)
eq("registry saved", M.registry.SAVED, "1")
eq("registry feed", M.registry.FEED, FEED)

local d = BuildData(MergeSettings({}, info), info, (function()
   local t = {}
   for i, f in ipairs(forms) do t[i] = { use = true, depth = f.depth, tool = picked["FormToolButton" .. i] } end
   return t
end)())
local plan = BuildPlan(d)
eq("toolpath count", #M.toolpaths, #plan)
local by = {}
for i, tp in ipairs(M.toolpaths) do
   by[tp.name] = tp
   eq(tp.name .. " order", tp.name, plan[i].name)
   eq(tp.name .. " safe z", tp.pos.SafeZGap, tonumber(j.SAFE))
   eq(tp.name .. " climb", tp.data.CutDirection, j.CLIMB == "1" and "CLIMB" or "CONV")
   if plan[i].op ~= "form" then
      eq(tp.name .. " tool name", tp.tool.Name, j.TOOL)
      eq(tp.name .. " tool dia", tp.tool.ToolDia, tonumber(j.DIA))
      eq(tp.name .. " stepdown", tp.tool.Stepdown, tonumber(j.PASS))
      eq(tp.name .. " stepover", tp.tool.Stepover, tonumber(j.DIA) * tonumber(j.STEP))
      eq(tp.name .. " plunge", tp.tool.PlungeRate, tonumber(j.PLUNGE))
      eq(tp.name .. " rate units", tp.tool.RateUnits, "INCHES_MIN")
      eq(tp.name .. " rpm", tp.tool.SpindleSpeed, tonumber(j.RPM))
      eq(tp.name .. " tool number", tp.tool.ToolNumber, tonumber(j.TNUM))
      eq(tp.name .. " tool inches", tp.tool.InMM, false)
   end
   if tp.kind == "profile" and plan[i].op ~= "form" then
      eq(tp.name .. " ramp on", tp.ramp.DoRamping, tonumber(j.RAMP) > 0)
      eq(tp.name .. " ramp type", tp.ramp.RampType, "LINEAR")
      eq(tp.name .. " ramp distance", tp.ramp.RampDistance, tonumber(j.RAMP))
      eq(tp.name .. " no lead in", tp.leads.DoLeadIn, false)
   end
end

-- pockets: one per pocket layer, full depth from the surface
for _, l in ipairs(info.toolpath_layers) do
   if l.kind == "pocket" then
      local hit
      for _, tp in ipairs(M.toolpaths) do
         if tp.kind == "pocket" and tp.layers[1] == l.name then hit = tp end
      end
      truthy("pocket for " .. l.name, hit)
      if hit then
         eq(l.name .. " start", hit.data.StartDepth, 0)
         eq(l.name .. " depth", hit.data.CutDepth, l.depth)
         eq(l.name .. " offset clearance", hit.data.DoRasterClearance, false)
         eq(l.name .. " feed", hit.tool.FeedRate, FEED)
      end
   end
end

-- form tools: picked tool, own feeds, layer side and depth, before any through cut
for i, f in ipairs(forms) do
   local hit, at
   for k, tp in ipairs(M.toolpaths) do
      if tp.layers[1] == f.name then hit, at = tp, k end
   end
   truthy("form toolpath for " .. f.name, hit)
   if hit then
      eq(f.name .. " uses picked tool", hit.tool, picked["FormToolButton" .. i])
      eq(f.name .. " side", hit.data.ProfileSide, string.upper(f.side))
      eq(f.name .. " depth", hit.data.CutDepth, f.depth)
      eq(f.name .. " no tabs", hit.data.UseTabs, false)
      eq(f.name .. " single pass", hit.tool.Stepdown >= f.depth, true)
      for k, tp in ipairs(M.toolpaths) do
         if tp.name:find("rough") or tp.name:find("nionskin") or tp.name == "Outside" or tp.name == "Inside" then
            truthy(f.name .. " before " .. tp.name, at < k)
         end
      end
   end
   truthy(f.name .. " tool remembered", M.tooldb_saved["form_" .. f.name:gsub("[^%w]", "_")])
end

-- profiles and onionskin: final Z = thickness + overcut, cut depth relative to start
if j.HOLD == "onionskin" then
   local rough = by["Outside rough"]
   truthy("outside rough exists", rough)
   eq("rough start", rough.data.StartDepth, 0)
   eq("rough depth", rough.data.CutDepth, T - SKIN)
   eq("rough side", rough.data.ProfileSide, "OUTSIDE")
   eq("rough no tabs", rough.data.UseTabs, false)
   for _, tp in ipairs(M.toolpaths) do
      if tp.name:find("nionskin") then
         eq(tp.name .. " start", tp.data.StartDepth, T - SKIN)
         eq(tp.name .. " final Z", tp.data.StartDepth + tp.data.CutDepth, T + OVER)
         local small = tp.layers[1] == "PROFILE_OUTSIDE_THRU_SMALL" or tp.layers[1] == "PROFILE_INSIDE_THRU"
         eq(tp.name .. " feed", tp.tool.FeedRate, small and SLOW or FEED)
         eq(tp.name .. " one layer", #tp.layers, 1)
      end
   end
   eq("last toolpath is an onionskin pass", M.toolpaths[#M.toolpaths].name:find("nionskin") ~= nil, true)
end
truthy("report shown", M.messages[1] and M.messages[1]:find("toolpaths created"))
eq("report has no problems", M.messages[1]:find("Problems") == nil, true)
truthy("selection cleared before toolpaths", M.cleared > 0)

-- 2. form edits are used and remembered; tabs mode
local function edit_form(fields)
   fields.Thickness = T - 0.03
   fields.FeedRate = 150
   fields.HoldMode = 2
   fields.TabWidth, fields.TabHeight = 0.4, 0.15
end
truthy("edited run ok", run{ file = dxf, picked = picked, form_edit = edit_form })
eq("edited thickness used", M.new_job.thickness, T - 0.03)
local tabbed = 0
for _, tp in ipairs(M.toolpaths) do
   if tp.kind == "profile" and not tp.name:find("Form bit") and tp.tool.Name == j.TOOL then
      eq(tp.name .. " edited feed", tp.tool.FeedRate, 150)
      eq(tp.name .. " full depth with tabs", tp.data.CutDepth, T - 0.03 + OVER)
      eq(tp.name .. " tabs on", tp.data.UseTabs, true)
      eq(tp.name .. " tab length", tp.data.TabLength, 0.4)
      tabbed = tabbed + 1
   end
   eq(tp.name .. " not onionskin", tp.name:find("nionskin"), nil)
end
truthy("tabbed profiles made", tabbed > 0)
eq("edited feed remembered", M.registry.FEED, 150)
eq("hold mode remembered", M.registry.HOLD, "tabs")

-- 3. a DXF without JOB_INFO falls back to remembered values and the sheet boundary
local src = io.open(dxf):read("*a")
local tmp = os.tmpname()
local stripped = src:gsub("SBCNC|", "NOTINFO|")
io.open(tmp, "w"):write(stripped):close()
local reg = { SAVED = "1", T = 0.72, FEED = 140, HOLD = "onionskin", TOOL = "Saved tool", Z0 = "material" }
truthy("no-JOB_INFO run ok", run{ file = tmp, picked = picked, registry = reg })
eq("remembered thickness", M.new_job.thickness, 0.72)
eq("sheet from boundary", M.new_job.bounds.trc.x, SX)
truthy("form says no JOB_INFO", M.dialogs[1].html:find("no JOB_INFO layer"))
eq("remembered tool", M.toolpaths[#M.toolpaths].tool.Name, "Saved tool")
os.remove(tmp)

-- 4. job already open with the DXF imported: no second import
local pre = {}
for _, l in ipairs(info.toolpath_layers) do pre[l.name] = 3 end
for _, f in ipairs(forms) do pre[f.name] = 1 end
truthy("existing-job run ok", run{ file = dxf, job_exists = true, prefilled = pre, thickness = T, picked = picked })
eq("no new job", M.new_job, nil)
eq("no import", #M.imports, 0)
eq("toolpaths in existing job", #M.toolpaths, #plan)
truthy("report says not imported again", M.messages[1]:find("not imported again"))

-- 5. thickness mismatch warns
run{ file = dxf, job_exists = true, prefilled = pre, thickness = T + 0.06, picked = picked }
truthy("thickness warning", M.messages[1]:find("WARNING: the open job"))

-- 6. bad form values: the form comes back with the problem listed
local function bad_then_good(fields, n)
   if n == 1 then fields.StepoverPct = 0 elseif n == 2 then fields.StepoverPct = 40 end
   if n > 3 then return false end  -- give up rather than loop if the gadget keeps refusing
end
truthy("re-shown form run ok", run{ file = dxf, picked = picked, form_edit = bad_then_good })
eq("form shown twice", #M.dialogs, 2)
truthy("problem listed", M.dialogs[2].html:find("stepover must be"))

-- 7. cancels do nothing
eq("file cancel returns false", run{ file = nil }, false)
eq("file cancel shows nothing", #M.messages, 0)
eq("form cancel returns false", run{ file = dxf, form_cancel = true }, false)
eq("form cancel makes no job", M.new_job, nil)
eq("form cancel imports nothing", #M.imports, 0)

-- 8. failures explain how to proceed
eq("failed job returns false", run{ file = dxf, fail_new_job = true }, false)
truthy("failed job message", M.messages[1]:find("Create it by hand"))
eq("failed import returns false", run{ file = dxf, import_fails = true }, false)
truthy("failed import message", M.messages[1]:find("Import Vectors"))

-- 9. form tools left unpicked or unticked are reported, not fatal
if #forms > 0 then
   truthy("unpicked run ok", run{ file = dxf })
   truthy("unpicked reported", M.messages[1]:find("no form tool picked"))
   eq("unpicked: one fewer toolpath per form", #M.toolpaths, #plan - #forms)
   run{ file = dxf, picked = picked, form_edit = function(f) for i = 1, #forms do f["FormUse" .. i] = false end end }
   truthy("unticked reported", M.messages[1]:find("skipped"))
   eq("unticked: no form toolpaths", #M.toolpaths, #plan - #forms)
end

-- 10. tool database pick fills the fields, in inches
local fake = { fields = {}, kinds = {} }
for _, k in ipairs({ "ToolName" }) do fake.kinds[k] = "text" end
for _, k in ipairs({ "ToolDia", "PassDepth", "StepoverPct", "FeedRate", "PlungeRate" }) do fake.kinds[k] = "double" end
for _, k in ipairs({ "ToolNumber", "SpindleRpm" }) do fake.kinds[k] = "integer" end
function fake:GetTool() return { Name = "6mm end mill", InMM = true, ToolDia = 6.35, Stepdown = 3.175,
   Stepover = 2.54, FeedRate = 120, PlungeRate = 30, SpindleSpeed = 16000, ToolNumber = 3,
   ConvertRateUnitsTo = function() end } end
function fake:UpdateTextField(k, v) self.fields[k] = v end
fake.UpdateDoubleField, fake.UpdateIntegerField = fake.UpdateTextField, fake.UpdateTextField
eq("picker callback returns true", OnToolPicker_DbToolButton(fake), true)
eq("picked dia in inches", fake.fields.ToolDia, 0.25)
eq("picked pass in inches", fake.fields.PassDepth, 0.125)
eq("picked stepover %", fake.fields.StepoverPct, 40)
eq("picked name", fake.fields.ToolName, "6mm end mill")

-- 11. unreadable files are refused with a reason
local bad = os.tmpname()
io.open(bad, "w"):write("0\nSECTION\n2\nENTITIES\nnot a code\nX\n"):close()
local okp, err = pcall(ReadDxf, bad)
eq("garbage refused", okp, false)
truthy("garbage message names line", tostring(err):find("line %d+"))
io.open(bad, "w"):write("0\nSECTION\n2\nHEADER\n0\nENDSEC\n0\nEOF\n"):close()
okp, err = pcall(ReadDxf, bad)
eq("empty DXF refused", okp, false)
os.remove(bad)

-- 12. layer names
eq("pocket layer", ClassifyLayer("POCKET_0.375").depth, 0.375)
eq("form layer side", ClassifyLayer("FORM_OUTSIDE_0.250_ROUNDOVER_3_8").side, "outside")
eq("form layer label", ClassifyLayer("FORM_ON_0.125_CHAMFER").label, "chamfer")
eq("reference layer", ClassifyLayer("PART_LABELS"), nil)

print(string.format("%d checks, %d failures", checks, failures))
print(failures == 0 and "PASS" or "FAIL")
os.exit(failures == 0 and 0 or 1)
