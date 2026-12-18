--[[ Minimal stand-in for the Vectric gadget API, recording every call the
ShopBot CNC Designer gadget makes. It models only what the gadget uses; it
is not a Vectric emulator. Names follow the Vectric Gadget SDK V12 reference
and its samples (Aspire 11.5 / VCarve 12). ]]

local M = {}

function M.reset(opts)
   opts = opts or {}
   M.opts = opts
   M.job_exists = opts.job_exists or false
   M.thickness = opts.thickness
   M.layers = {}
   M.toolpaths = {}
   M.new_job = nil
   M.messages = {}
   M.file = opts.file
   M.imports = {}
   M.dialogs = {}
   M.cleared = 0
   M.registry = opts.registry or {}
   M.tooldb_saved = opts.tooldb_saved or {}
   for name, count in pairs(opts.prefilled or {}) do M.layer(name).objects = count end
end

function M.layer(name)
   if M.layers[name] == nil then
      local l = { Name = name, objects = 0, Visible = true }
      function l:GetHeadPosition() return self.objects > 0 and 1 or nil end
      M.layers[name] = l
   end
   return M.layers[name]
end

-- Layer names of the entities in an ASCII DXF, as Aspire's importer would create them.
local function dxf_layers(path)
   local fh = assert(io.open(path))
   local lines = {}
   for l in fh:lines() do lines[#lines + 1] = (l:gsub("\r", "")):match("^%s*(.-)%s*$") end
   fh:close()
   local out, section, in_ent = {}, nil, false
   for i = 1, #lines - 1, 2 do
      local c, v = lines[i], lines[i + 1]
      if c == "0" then
         in_ent = section == "ENTITIES" and v ~= "SECTION" and v ~= "ENDSEC" and v ~= "VERTEX" and v ~= "SEQEND"
         if v == "ENDSEC" then section = nil end
      elseif c == "2" and lines[i - 1] == "SECTION" then
         section = v
      elseif c == "8" and in_ent then
         out[v] = (out[v] or 0) + 1
      end
   end
   return out
end

local function new_tool(name, ttype)
   local t = { Name = name, ToolType = ttype, Stepdown = 0.25, ToolDia = 0.5 }
   t.ToolDBId = { SaveDefaults = function(_, section, prefix) M.tooldb_saved[prefix] = name end }
   function t:ConvertRateUnitsTo(u) self.RateUnits = u end
   return t
end
M.new_tool = new_tool

local function make_dialog(local_html, html, w, h, title)
   local d = { html = html, local_html = local_html, title = title, fields = {}, kinds = {}, pickers = {},
               picker_types = {}, shown = false }
   M.dialogs[#M.dialogs + 1] = d
   local function has_id(id)
      return html:find('id="' .. id .. '"', 1, true) or html:find('name="' .. id .. '"', 1, true)
   end
   local function add(kind) return function(self, id, v)
      assert(has_id(id), "dialog field " .. id .. " has no element in the HTML")
      self.fields[id], self.kinds[id] = v, kind
   end end
   d.AddLabelField, d.AddTextField, d.AddDoubleField = add("label"), add("text"), add("double")
   d.AddIntegerField, d.AddCheckBox, d.AddRadioGroup = add("integer"), add("check"), add("radio")
   function d:AddToolPicker(id, buddy, tooldb_id)
      assert(html:find('class="ToolPicker" id="' .. id .. '"', 1, true), "tool picker " .. id .. " needs class ToolPicker")
      assert(self.kinds[buddy] == "label", "tool picker buddy must be a label added first")
      assert(tooldb_id ~= nil, "AddToolPicker needs a ToolDBId")
      self.pickers[id] = tooldb_id
   end
   function d:AddToolPickerValidToolType(id, t)
      assert(self.pickers[id], "valid tool type for unknown picker " .. id)
      self.picker_types[id] = self.picker_types[id] or {}
      table.insert(self.picker_types[id], t)
   end
   local function get(kind) return function(self, id)
      assert(self.kinds[id] == kind, "Get of " .. id .. " (" .. tostring(self.kinds[id]) .. ") as " .. kind)
      return self.fields[id]
   end end
   d.GetLabelField, d.GetTextField, d.GetDoubleField = get("label"), get("text"), get("double")
   d.GetIntegerField, d.GetCheckBox, d.GetRadioIndex = get("integer"), get("check"), get("radio")
   function d:GetTool(id)
      assert(self.pickers[id], "GetTool on unknown picker " .. id)
      return (M.opts.picked or {})[id]
   end
   local function upd(kind) return function(self, id, v)
      assert(self.kinds[id] == kind, "Update of " .. id .. " as " .. kind)
      self.fields[id] = v
   end end
   d.UpdateTextField, d.UpdateDoubleField, d.UpdateIntegerField = upd("text"), upd("double"), upd("integer")
   function d:ShowDialog()
      self.shown = true
      for _, id in ipairs({ "ButtonOK", "ButtonCancel" }) do assert(has_id(id), "dialog needs " .. id) end
      local edit = M.opts.form_edit
      if type(edit) == "function" and edit(self.fields, #M.dialogs, self) == false then return false end
      return M.opts.form_cancel ~= true
   end
   return d
end

function M.install()
   Point2D = function(x, y) return { x = x, y = y, is_point = true } end
   Box2D = function(a, b) return { blc = a, trc = b } end

   VectricJob = function()
      local job = { Exists = M.job_exists, Selection = { Clear = function() M.cleared = M.cleared + 1 end } }
      job.LayerManager = {
         GetLayerWithName = function(_, name) return M.layer(name) end,
         FindLayerWithName = function(_, name) return M.layers[name] end,
      }
      function job:Refresh2DView() end
      function job:ImportDxfDwg(path)
         assert(type(path) == "string", "ImportDxfDwg needs a path")
         M.imports[#M.imports + 1] = path
         if M.opts.import_fails then return false end
         for name, n in pairs(dxf_layers(path)) do M.layer(name).objects = M.layer(name).objects + n end
         return true
      end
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
         assert(ext == "dxf", "file dialog should ask for dxf")
         assert(filter:sub(-2) == "||", "filter must end with ||")
         if M.file == nil then return false end
         self.PathName = M.file
         return true
      end
      return fd
   end
   DisplayMessageBox = function(s) M.messages[#M.messages + 1] = s end
   HTML_Dialog = make_dialog

   Registry = function(section)
      assert(section == "ShopBotCNCDesigner", "registry section")
      local r = {}
      function r:GetDouble(k, def) local v = M.registry[k]; if v == nil then return def end; return tonumber(v) end
      function r:GetString(k, def) local v = M.registry[k]; if v == nil then return def end; return tostring(v) end
      function r:SetDouble(k, v) assert(type(v) == "number", "SetDouble " .. k); M.registry[k] = v end
      function r:SetString(k, v) assert(type(v) == "string", "SetString " .. k); M.registry[k] = v end
      return r
   end
   ToolDBId = function()
      local id = {}
      function id:LoadDefaults(section, prefix) self.loaded = prefix end
      function id:SaveDefaults(section, prefix) M.tooldb_saved[prefix] = true end
      return id
   end

   Tool = setmetatable({ END_MILL = "END_MILL", BALL_NOSE = "BALL_NOSE", VBIT = "VBIT", FORM_TOOL = "FORM_TOOL",
                         RADIUSED_END_MILL = "RADIUSED_END_MILL", INCHES_MIN = "INCHES_MIN" }, {
      __call = function(_, name, ttype) return new_tool(name, ttype) end })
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
   PocketParameterData = setmetatable({}, { __call = function() return {} end })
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
            assert(data.ProfileSide ~= nil, "profile side not set")
            M.toolpaths[#M.toolpaths + 1] = { kind = "profile", name = name, tool = tool, data = data,
                                              ramp = ramp, leads = leads, pos = pos, layers = sel.names }
            return "id" .. #M.toolpaths
         end,
      }
   end
end

return M
