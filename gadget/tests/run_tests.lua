--[[ Run with:  lua5.2 gadget/tests/run_tests.lua <path to a _vectric.txt>
Loads the gadget against the mock Vectric API and checks what it builds. ]]

local here = (arg[0]:match("^(.*)[/\\]") or ".")
package.path = here .. "/?.lua;" .. package.path
local M = require("mock_vectric")
M.install()
dofile(here .. "/../ShopBot_CNC_Designer/ShopBot_CNC_Designer.lua")

local data_file = assert(arg[1], "pass the _vectric.txt file to test against")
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

local d = ReadData(data_file)
local T = d.material.thickness

-- 1. fresh run: no job open
M.reset{ file = data_file }
local ok = main(".")
truthy("main returns true", ok)
truthy("job created", M.new_job)
eq("job width", M.new_job.bounds.trc.x, d.material.x)
eq("job height", M.new_job.bounds.trc.y, d.material.y)
eq("job origin x", M.new_job.bounds.blc.x, 0)
eq("job thickness", M.new_job.thickness, T)
eq("job inches", M.new_job.in_mm, false)
eq("job z zero on surface", M.new_job.on_surface, d.machine.z_zero ~= "table")
local drawn = 0
for _, l in pairs(M.layers) do drawn = drawn + l.objects end
eq("vectors drawn", drawn, #d.polys + #d.circles)
eq("no labels drawn", M.layers.PART_LABELS, nil)

local plan = BuildPlan(d)
eq("toolpath count", #M.toolpaths, #plan)
local by = {}
for i, tp in ipairs(M.toolpaths) do
   by[tp.name] = tp
   eq(tp.name .. " order", tp.name, plan[i].name)
   eq(tp.name .. " tool dia", tp.tool.ToolDia, d.tool.diameter)
   eq(tp.name .. " stepdown", tp.tool.Stepdown, d.tool.pass_depth)
   eq(tp.name .. " stepover", tp.tool.Stepover, d.tool.diameter * d.tool.stepover)
   eq(tp.name .. " plunge", tp.tool.PlungeRate, d.tool.plunge)
   eq(tp.name .. " rate units", tp.tool.RateUnits, "INCHES_MIN")
   eq(tp.name .. " rpm", tp.tool.SpindleSpeed, d.tool.rpm)
   eq(tp.name .. " tool number", tp.tool.ToolNumber, d.tool.number)
   eq(tp.name .. " tool inches", tp.tool.InMM, false)
   eq(tp.name .. " safe z", tp.pos.SafeZGap, d.machine.safe_z)
   eq(tp.name .. " home z", tp.pos.home[3], d.machine.home_z)
   eq(tp.name .. " climb", tp.data.CutDirection, d.hold.climb and "CLIMB" or "CONV")
   if tp.kind == "profile" then
      eq(tp.name .. " ramp on", tp.ramp.DoRamping, d.ramp > 0)
      eq(tp.name .. " ramp type", tp.ramp.RampType, "LINEAR")
      eq(tp.name .. " ramp distance", tp.ramp.RampDistance, d.ramp)
      eq(tp.name .. " no lead in", tp.leads.DoLeadIn, false)
   end
end

-- pockets: one per pocket layer, full depth from the surface
for _, l in ipairs(d.layers) do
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
         eq(l.name .. " feed", hit.tool.FeedRate, d.tool.feed)
      end
   end
end

-- profiles and onionskin: final Z = thickness + overcut, cut depth relative to start
if d.hold.mode == "onionskin" then
   local rough = by["Outside rough"]
   truthy("outside rough exists", rough)
   eq("rough start", rough.data.StartDepth, 0)
   eq("rough depth", rough.data.CutDepth, T - d.hold.skin)
   eq("rough side", rough.data.ProfileSide, "OUTSIDE")
   eq("rough no tabs", rough.data.UseTabs, false)
   eq("rough covers both outside layers", #rough.layers, (M.layers.PROFILE_OUTSIDE_THRU and 1 or 0)
      + (M.layers.PROFILE_OUTSIDE_THRU_SMALL and 1 or 0))
   for _, tp in ipairs(M.toolpaths) do
      if tp.name:find("nionskin") then
         eq(tp.name .. " start", tp.data.StartDepth, T - d.hold.skin)
         eq(tp.name .. " final Z", tp.data.StartDepth + tp.data.CutDepth, T + d.hold.overcut)
         local small = tp.layers[1] == "PROFILE_OUTSIDE_THRU_SMALL" or tp.layers[1] == "PROFILE_INSIDE_THRU"
         eq(tp.name .. " feed", tp.tool.FeedRate, small and math.min(d.hold.small_feed, d.tool.feed) or d.tool.feed)
         eq(tp.name .. " one layer", #tp.layers, 1)
      end
   end
   eq("last toolpath is an onionskin pass", M.toolpaths[#M.toolpaths].name:find("nionskin") ~= nil, true)
end
truthy("report shown", M.messages[1] and M.messages[1]:find("toolpaths created"))
truthy("selection cleared before toolpaths", M.cleared)
truthy("layer colours set", M.layers.PROFILE_OUTSIDE_THRU == nil or M.layers.PROFILE_OUTSIDE_THRU.colour)

-- 2. job already open with the DXF imported: use its vectors, draw nothing
local pre = {}
for _, l in ipairs(d.layers) do pre[l.name] = 3 end
M.reset{ file = data_file, job_exists = true, prefilled = pre, thickness = T }
truthy("existing-job run ok", main("."))
eq("no new job", M.new_job, nil)
local after = 0
for _, l in pairs(M.layers) do after = after + l.objects end
eq("nothing drawn over the DXF", after, 3 * #d.layers)
eq("toolpaths in existing job", #M.toolpaths, #plan)
truthy("report says vectors reused", M.messages[1]:find("used them as they are"))

-- 3. thickness mismatch warns
M.reset{ file = data_file, job_exists = true, prefilled = pre, thickness = T + 0.06 }
main(".")
truthy("thickness warning", M.messages[1]:find("WARNING: the open job"))

-- 4. API shape fallbacks: x,y points and no CreateCircle
M.reset{ file = data_file, reject_point2d = true, no_circle = true }
truthy("fallback run ok", main("."))
drawn = 0
for _, l in pairs(M.layers) do drawn = drawn + l.objects end
eq("vectors drawn with x,y points", drawn, #d.polys + #d.circles)

-- 5. cancelled file dialog does nothing
M.reset{ file = nil }
eq("cancel returns false", main("."), false)
eq("cancel shows nothing", #M.messages, 0)
eq("cancel makes no job", M.new_job, nil)

-- 6. CreateNewJob failure explains how to proceed
M.reset{ file = data_file, fail_new_job = true }
eq("failed job returns false", main("."), false)
truthy("failed job message", M.messages[1]:find("Create it by hand"))

-- 7. truncated and malformed files are refused with the line number
local tmp = os.tmpname()
local src = io.open(data_file):read("*a")
io.open(tmp, "w"):write((src:gsub("END%s*$", ""))):close()
local okp, err = pcall(ReadData, tmp)
eq("truncated refused", okp, false)
truthy("truncated message", tostring(err):find("truncated"))
io.open(tmp, "w"):write((src:gsub("TOOL|([^|]*)|1|", "TOOL|%1|one|", 1))):close()
okp, err = pcall(ReadData, tmp)
eq("bad number refused", okp, false)
truthy("bad number message names line", tostring(err):find("line %d+"))
os.remove(tmp)

print(string.format("%d checks, %d failures", checks, failures))
print(failures == 0 and "PASS" or "FAIL")
os.exit(failures == 0 and 0 or 1)
