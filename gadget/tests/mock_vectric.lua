--[[ Minimal stand-in for the Vectric gadget API, recording every call the
ShopBot CNC Designer gadget makes. It models only what the gadget uses; it
is not a Vectric emulator. Names follow Aspire 11.5 / VCarve 12 bindings. ]]

local M = { log = {} }

function M.reset(opts)
   opts = opts or {}
   M.opts = opts
   M.job_exists = opts.job_exists or false
   M.thickness = opts.thickness
   M.layers = {}
   M.layer_order = {}
   M.toolpaths = {}
   M.new_job = nil
   M.messages = {}
   M.file = opts.file
   for name, count in pairs(opts.prefilled or {}) do
      M.layer(name).objects = count
   end
end

function M.layer(name)
   if M.layers[name] == nil then
      local l = { Name = name, objects = 0, colour = nil }
      function l:AddObject(obj, _) assert(obj.cad, "AddObject needs a CadContour"); self.objects = self.objects + 1 end
      function l:SetColour(r, g, b)
         for _, v in ipairs({ r, g, b }) do assert(v >= 0 and v <= 1, "SetColour takes 0.0 - 1.0") end
         self.colour = { r, g, b }
      end
      function l:GetHeadPosition() return self.objects > 0 and 1 or nil end
      M.layers[name] = l
      M.layer_order[#M.layer_order + 1] = name
   end
   return M.layers[name]
end

function M.install()
   local function record_obj(kind) return setmetatable({}, { __index = function(_, k) return nil end }) end

   Point2D = function(x, y) return { x = x, y = y, is_point = true } end
   Box2D = function(a, b) return { blc = a, trc = b } end

   Contour = function(tol)
      local c = { pts = {}, arcs = 0 }
      local function take(x, y)
         if type(x) == "table" then
            if M.opts.reject_point2d then error("No matching overload found") end
            return x.x, x.y
         end
         if M.opts.reject_xy then error("No matching overload found") end
         return x, y
      end
      function c:AppendPoint(x, y) local a, b = take(x, y); self.pts[#self.pts + 1] = { a, b } end
      function c:LineTo(x, y) local a, b = take(x, y); self.pts[#self.pts + 1] = { a, b } end
      function c:ArcTo(p, bulge) self.pts[#self.pts + 1] = { p.x, p.y }; self.arcs = self.arcs + 1 end
      return c
   end
   CreateCircle = function(x, y, r, tol, z)
      if M.opts.no_circle then error("attempt to call a nil value (CreateCircle)") end
      return { circle = { x, y, r }, pts = {} }
   end
   CreateCadContour = function(c) return { cad = true, contour = c } end

   VectricJob = function()
      local job = { Exists = M.job_exists, Selection = { Clear = function() M.cleared = (M.cleared or 0) + 1 end } }
      job.LayerManager = {
         GetLayerWithName = function(_, name) return M.layer(name) end,
         FindLayerWithName = function(_, name) return M.layers[name] end,
      }
      function job:Refresh2DView() end
      return job
   end
   CreateNewJob = function(name, bounds, thickness, in_mm, on_surface)
      if M.opts.fail_new_job then error("CreateNewJob failed") end
      M.new_job = { name = name, bounds = bounds, thickness = thickness, in_mm = in_mm, on_surface = on_surface }
      M.job_exists = true
      return true
   end
   MaterialBlock = function() return { Thickness = M.thickness or 0.75 } end

   FileDialog = function()
      local fd = {}
      function fd:FileOpen(ext, name, filter)
         if M.file == nil then return false end
         self.PathName = M.file
         return true
      end
      return fd
   end
   DisplayMessageBox = function(s) M.messages[#M.messages + 1] = s end

   Tool = setmetatable({ END_MILL = "END_MILL", INCHES_MIN = "INCHES_MIN" }, {
      __call = function(_, name, ttype) return { Name = name, Type = ttype } end })
   ToolpathPosData = function()
      local p = {}
      function p:SetHomePosition(x, y, z) self.home = { x, y, z } end
      return p
   end
   GeometrySelector = function()
      local s = { names = {} }
      function s:AddLayerName(n) self.names[#self.names + 1] = n end
      function s:ApplySelector() self.applied = true end
      setmetatable(s, { __newindex = function(t, k, v)
         local known = { GeometryFilterUsed = 1, OnlyOnLayers = 1, MixedGroupsOk = 1, SelectClosed = 1,
                         SelectOpen = 1, AllowOpen = 1, SelectCircles = 1, applied = 1 }
         assert(known[k], "unknown GeometrySelector property " .. k)
         rawset(t, k, v)
      end })
      return s
   end
   ProfileParameterData = setmetatable({ CLIMB_DIRECTION = "CLIMB", CONVENTIONAL_DIRECTION = "CONV",
      PROFILE_OUTSIDE = "OUTSIDE", PROFILE_INSIDE = "INSIDE", PROFILE_ON = "ON" },
      { __call = function() return {} end })
   PocketParameterData = setmetatable({ PROFILE_NONE = 0, PROFILE_FIRST = 1, PROFILE_LAST = 2 },
      { __call = function() return {} end })
   RampingData = setmetatable({ RAMP_LINEAR = "LINEAR", RAMP_ZIG_ZAG = "ZIGZAG", RAMP_SPIRAL = "SPIRAL",
      CONSTRAIN_DISTANCE = "DIST", CONSTRAIN_ANGLE = "ANGLE" }, { __call = function() return {} end })
   LeadInOutData = setmetatable({}, { __call = function() return {} end })
   ToolpathManager = function()
      return {
         CreatePocketingToolpath = function(_, name, tool, clear_tool, data, pos, sel, prev, warn)
            assert(sel.applied, "selector not applied")
            M.toolpaths[#M.toolpaths + 1] = { kind = "pocket", name = name, tool = tool, data = data, pos = pos,
                                              layers = sel.names }
            return "id" .. #M.toolpaths
         end,
         CreateProfilingToolpath = function(_, name, tool, data, ramp, leads, pos, sel, prev, warn)
            assert(sel.applied, "selector not applied")
            M.toolpaths[#M.toolpaths + 1] = { kind = "profile", name = name, tool = tool, data = data,
                                              ramp = ramp, leads = leads, pos = pos, layers = sel.names }
            return "id" .. #M.toolpaths
         end,
      }
   end
end

return M
