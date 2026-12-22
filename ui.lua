local __modules = {}
local __cache = {}
local __loading = {}
local function __import(name)
	local cached = __cache[name]
	if cached ~= nil then
		return cached
	end
	local loader = __modules[name]
	if not loader then
		error("ArawadUI: missing module " .. tostring(name), 2)
	end
	if __loading[name] then
		error("ArawadUI: circular import of " .. tostring(name), 2)
	end
	__loading[name] = true
	local value = loader(__import)
	__loading[name] = nil
	if value == nil then
		value = true
	end
	__cache[name] = value
	return value
end

__modules["Base64"] = function(...)
local import = ...

local Base64 = {}

local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local lookup = {}
for i = 1, #alphabet do
	lookup[string.byte(alphabet, i)] = i - 1
end
lookup[string.byte("-")] = 62
lookup[string.byte("_")] = 63

function Base64.decode(input)
	if type(input) ~= "string" then
		return nil
	end
	local clean = string.gsub(input, "[^%w%+/%-_]", "")
	local out = {}
	local buffer, bits = 0, 0
	local n = 0
	for i = 1, #clean do
		local v = lookup[string.byte(clean, i)]
		if v ~= nil then
			buffer = buffer * 64 + v
			bits = bits + 6
			if bits >= 8 then
				bits = bits - 8
				local p = 2 ^ bits
				local byte = math.floor(buffer / p)
				buffer = buffer - byte * p
				n = n + 1
				out[n] = string.char(byte)
				if n % 4096 == 0 then
					out = { table.concat(out) }
					n = 1
				end
			end
		end
	end
	return table.concat(out)
end

function Base64.decodeFast(input, native)
	if type(native) == "function" then
		local ok, r = pcall(native, input)
		if ok and type(r) == "string" and #r > 0 then
			return r
		end
	end
	return Base64.decode(input)
end

return Base64
end

__modules["Config"] = function(...)
local import = ...
local Env = import("Env")
local State = import("State")
local Util = import("Util")
local Theme = import("Theme")
local KeyInput = import("KeyInput")

local Config = { Folder = "ArawadHub" }

local function configFolder()
	return Config.Folder .. "/configs"
end

local function cleanName(name)
	name = tostring(name or "")
	name = string.gsub(name, "[^%w%-_ ]", "")
	name = string.gsub(name, "^%s+", "")
	name = string.gsub(name, "%s+$", "")
	return name
end

local function memoryNotice()
	if State.WarnedOnce.configMemory then
		return
	end
	State.WarnedOnce.configMemory = true
	local lib = State.Library
	if lib and lib.Notify then
		lib:Notify({
			Title = "Configs",
			Text = "This executor has no file functions. Configs are kept in memory until you leave the game.",
			Type = "warning",
			Duration = 6,
		})
	end
end

function Config.serialize()
	local data = {}
	for flag, obj in pairs(State.FlagObjects) do
		local ok, value = pcall(obj.Serialize or obj.Get, obj)
		if ok and value ~= nil then
			data[flag] = value
		end
	end
	return { flags = data, keybinds = Config.snapshotKeybinds(), theme = Theme.overrides(), version = 1 }
end

function Config.snapshotKeybinds()
	local out = {}
	for flag, obj in pairs(State.FlagObjects) do
		if type(obj.GetKeybind) == "function" then
			local ok, key, mode = pcall(obj.GetKeybind, obj)
			if ok then
				out[flag] = { Key = KeyInput.toString(key), Mode = mode or "Toggle" }
			end
		end
	end
	return out
end

function Config.restoreKeybinds(data)
	if type(data) ~= "table" then
		return
	end
	for flag, entry in pairs(data) do
		local obj = State.FlagObjects[flag]
		if obj and type(obj.SetKeybind) == "function" and type(entry) == "table" then
			local key = KeyInput.fromString(entry.Key)
			local mode = (entry.Mode == "Hold" or entry.Mode == "Toggle") and entry.Mode or nil
			if key == nil and obj.BoundKey ~= nil then
				Util.safe("Config keybind " .. tostring(flag), obj.SetKeybind, obj, nil, mode)
			elseif key ~= nil then
				Util.safe("Config keybind " .. tostring(flag), obj.SetKeybind, obj, key, mode)
			elseif mode then
				Util.safe("Config keybind " .. tostring(flag), obj.SetKeybind, obj, nil, mode)
			end
		end
	end
end

function Config.apply(data)
	if type(data) ~= "table" then
		return false, "config is not a table"
	end
	local flags = type(data.flags) == "table" and data.flags or data
	if type(data.theme) == "table" then
		Theme.reset()
		Theme.set(data.theme)
	end
	if type(data.keybinds) == "table" then
		for flag in pairs(data.keybinds) do
			local obj = State.FlagObjects[flag]
			if obj and type(obj.SetKeybind) == "function" then
				Util.safe("Config keybind", obj.SetKeybind, obj, nil, nil, true)
			end
		end
		Config.restoreKeybinds(data.keybinds)
	end
	for flag, value in pairs(flags) do
		local obj = State.FlagObjects[flag]
		if obj then
			if obj.Deserialize then
				Util.safe("Config " .. tostring(flag), obj.Deserialize, obj, value)
			else
				Util.safe("Config " .. tostring(flag), obj.Set, obj, value)
			end
		end
	end
	return true
end

function Config.save(name)
	name = cleanName(name)
	if name == "" then
		return false, "enter a config name"
	end
	local text, err = Util.json(Config.serialize())
	if not text then
		return false, err
	end
	if not Env.hasFiles then
		memoryNotice()
		State.MemoryConfigs[name] = text
		return true
	end
	local ok, werr = Env.write(configFolder() .. "/" .. name .. ".json", text)
	if not ok then
		return false, werr
	end
	return true
end

function Config.load(name)
	name = cleanName(name)
	if name == "" then
		return false, "enter a config name"
	end
	local text
	if Env.hasFiles then
		text = Env.read(configFolder() .. "/" .. name .. ".json")
	else
		text = State.MemoryConfigs[name]
	end
	if not text then
		return false, "config '" .. name .. "' not found"
	end
	local data = Util.unjson(text)
	if type(data) ~= "table" then
		return false, "config '" .. name .. "' is not valid JSON"
	end
	return Config.apply(data)
end

function Config.delete(name)
	name = cleanName(name)
	if name == "" then
		return false, "enter a config name"
	end
	if not Env.hasFiles then
		State.MemoryConfigs[name] = nil
		return true
	end
	if not Env.delete(configFolder() .. "/" .. name .. ".json") then
		return false, "could not delete '" .. name .. "'"
	end
	if Config.getAutoload() == name then
		Config.setAutoload(nil)
	end
	return true
end

function Config.list()
	local out = {}
	if not Env.hasFiles then
		for name in pairs(State.MemoryConfigs) do
			table.insert(out, name)
		end
	else
		for _, path in ipairs(Env.list(configFolder())) do
			local file = string.match(tostring(path), "([^/\\]+)%.json$")
			if file then
				table.insert(out, file)
			end
		end
	end
	table.sort(out)
	return out
end

function Config.getAutoload()
	if not Env.hasFiles then
		return State.MemoryConfigs.__autoload
	end
	local name = Env.read(Config.Folder .. "/autoload.txt")
	if name then
		name = cleanName(name)
		if name ~= "" then
			return name
		end
	end
	return nil
end

function Config.setAutoload(name)
	if not Env.hasFiles then
		State.MemoryConfigs.__autoload = name
		return true
	end
	if name == nil or name == "" then
		return Env.delete(Config.Folder .. "/autoload.txt")
	end
	return Env.write(Config.Folder .. "/autoload.txt", cleanName(name))
end

function Config.readUi()
	local text = Env.hasFiles and Env.read(Config.Folder .. "/ui.json") or State.MemoryConfigs.__ui
	local data = Util.unjson(text)
	if type(data) == "table" then
		return data
	end
	return {}
end

function Config.writeUi(patch)
	local data = Config.readUi()
	for k, v in pairs(patch) do
		data[k] = v
	end
	local text = Util.json(data)
	if not text then
		return false
	end
	if Env.hasFiles then
		return Env.write(Config.Folder .. "/ui.json", text)
	end
	State.MemoryConfigs.__ui = text
	return true
end

return Config
end

__modules["ConfigTab"] = function(...)
local import = ...
local Theme = import("Theme")
local Util = import("Util")
local Config = import("Config")
local Dialog = import("Dialog")

local ConfigTab = {}

local THEME_TOKENS = {
	{ "app_bg", "App background" },
	{ "sidebar_bg", "Sidebar" },
	{ "panel_bg", "Panels" },
	{ "popup_bg", "Popups" },
	{ "border", "Borders" },
	{ "row_selected", "Selected row" },
	{ "text", "Text" },
	{ "text_secondary", "Secondary text" },
	{ "text_muted", "Muted text" },
	{ "primary_bg", "Primary button" },
	{ "toggle_on", "Toggle on" },
	{ "green", "Green" },
}

function ConfigTab.build(window, opts)
	local lib = window.Library
	local tab = window:AddTab({ Name = opts.Name or "Settings", Icon = opts.Icon, Group = opts.Group })

	local configs = tab:AddSection({ Title = "Configs", Description = "Save every setting with a Flag to " .. Config.Folder .. "/configs.", Icon = opts.ConfigIcon })
	local nameInput = configs:AddInput({ Title = "Config name", Placeholder = "default", Width = 200 })
	local list = configs:AddDropdown({ Title = "Saved configs", Options = Config.list(), AllowNone = true, Placeholder = "None", Width = 200 })
	local function refresh()
		local names = Config.list()
		list:SetOptions(names)
	end
	local function currentName()
		local n = nameInput:Get()
		if n == nil or n == "" then
			n = list:Get()
		end
		return n
	end
	list:OnChanged(function(v)
		if v then
			nameInput:Set(v, true)
		end
	end)
	configs:AddButton({
		Title = "Save",
		Description = "Writes the current values.",
		ButtonText = "Save",
		Style = "Primary",
		Callback = function()
			local ok, err = Config.save(currentName())
			lib:Notify({ Title = "Config", Text = ok and ("Saved " .. tostring(currentName())) or tostring(err), Type = ok and "success" or "error" })
			refresh()
		end,
	})
	configs:AddButton({
		Title = "Load",
		Description = "Applies a saved config.",
		ButtonText = "Load",
		Callback = function()
			local ok, err = Config.load(currentName())
			lib:Notify({ Title = "Config", Text = ok and ("Loaded " .. tostring(currentName())) or tostring(err), Type = ok and "success" or "error" })
		end,
	})
	configs:AddButton({
		Title = "Delete",
		Description = "Removes the config file.",
		ButtonText = "Delete",
		Style = "Danger",
		Callback = function()
			local name = currentName()
			Dialog.show({
				Title = "Delete config",
				Text = "Delete '" .. tostring(name) .. "'? This cannot be undone.",
				Buttons = {
					{ Text = "Cancel" },
					{
						Text = "Delete",
						Style = "Danger",
						Callback = function()
							local ok, err = Config.delete(name)
							lib:Notify({ Title = "Config", Text = ok and ("Deleted " .. tostring(name)) or tostring(err), Type = ok and "success" or "error" })
							refresh()
						end,
					},
				},
			})
		end,
	})
	configs:AddButton({ Title = "Refresh list", ButtonText = "Refresh", Callback = refresh })
	local auto = Config.getAutoload()
	configs:AddToggle({
		Title = "Load on start",
		Description = auto and ("Loads '" .. auto .. "' when the UI opens.") or "Loads the selected config when the UI opens.",
		Default = auto ~= nil,
		Callback = function(v)
			if v then
				local name = currentName()
				if name and name ~= "" then
					Config.setAutoload(name)
					lib:Notify({ Title = "Config", Text = "'" .. name .. "' loads on start", Type = "info" })
				end
			else
				Config.setAutoload(nil)
			end
		end,
	})

	local ui = tab:AddSection({ Title = "Interface", Description = "Window behaviour.", Icon = opts.InterfaceIcon })
	window._ToggleKeybind = ui:AddKeybind({
		Title = "Toggle UI",
		Description = "Hides or shows the whole UI, including the dock.",
		Default = window.ToggleKey and window.ToggleKey.Name or "RightShift",
		ChangedCallback = function(key)
			if key ~= "None" then
				window:SetToggleKey(key)
			end
		end,
	})
	ui:AddToggle({
		Title = "Shadows",
		Description = "Soft shadows under the window, dock, popups and toasts.",
		Default = Theme.Shadow.enabled,
		Callback = function(v)
			window:SetShadows(v)
		end,
	})
	ui:AddToggle({
		Title = "Dock visible when minimized",
		Description = "Shows the stats dock while the window is minimized.",
		Default = window.DockVisible ~= false,
		Callback = function(v)
			window:SetDockVisible(v)
		end,
	})
	ui:AddToggle({
		Title = "Collapsed sidebar",
		Description = "Icons only, 52 px wide.",
		Default = window.Sidebar.Collapsed,
		Callback = function(v)
			window.Sidebar:SetCollapsed(v)
		end,
	})
	ui:AddButton({
		Title = "Search settings",
		Description = "Ctrl+K also opens it.",
		ButtonText = "Open search",
		Callback = function()
			window:EnableSearch(true)
		end,
	})
	ui:AddButton({
		Title = "Unload UI",
		Description = "Destroys the window and stops the Arawad Link.",
		ButtonText = "Unload",
		Style = "Danger",
		Callback = function()
			Dialog.show({
				Title = "Unload UI",
				Text = "The window closes and every connection is removed.",
				Buttons = {
					{ Text = "Cancel" },
					{
						Text = "Unload",
						Style = "Danger",
						Callback = function()
							lib:Destroy()
						end,
					},
				},
			})
		end,
	})

	local theme = tab:AddSection({ Title = "Theme", Description = "Override color tokens. Saved with configs.", Icon = opts.ThemeIcon, Collapsible = true, Collapsed = true })
	local pickers = {}
	for _, entry in ipairs(THEME_TOKENS) do
		local token, label = entry[1], entry[2]
		pickers[token] = theme:AddColorPicker({
			Title = label,
			Description = token,
			Default = Theme.color(token),
			Callback = function(c)
				Theme.set({ [token] = c })
			end,
		})
	end
	theme:AddButton({
		Title = "Reset theme",
		ButtonText = "Reset",
		Callback = function()
			Theme.reset()
			for token, picker in pairs(pickers) do
				picker:Set(Theme.color(token), true)
			end
		end,
	})
	Util.safe("Config tab", opts.OnBuilt, tab)
	return tab
end

return ConfigTab
end

__modules["Dialog"] = function(...)
local import = ...
local State = import("State")
local Util = import("Util")
local Maid = import("Maid")
local PopupWindow = import("PopupWindow")

local Dialog = { Open = {} }

function Dialog.show(opts)
	opts = opts or {}
	if not State.Layers.Popups then
		return nil
	end
	local width = math.min(tonumber(opts.Width) or 420, Util.viewport().X - 32)
	local popup = PopupWindow.new(State.Library, {
		Title = opts.Title or "",
		Size = Vector2.new(width, 0),
		Modal = true,
		Anchor = "Center",
		Closable = opts.Closable ~= false,
		CloseOnEscape = opts.CloseOnEscape ~= false,
		CloseOnOutsideClick = opts.CloseOnOutsideClick ~= false,
		DestroyOnClose = true,
		Draggable = opts.Draggable ~= false,
		Density = "Comfortable",
	})
	if not popup then
		return nil
	end
	local obj = { Popup = popup }
	function obj.Close()
		popup:Close()
	end
	Dialog.Open[obj] = true
	popup:OnClosed(function()
		Dialog.Open[obj] = nil
	end)
	local custom = popup:_CustomContent()
	if opts.Text and tostring(opts.Text) ~= "" then
		Util.text(custom, tostring(opts.Text), "body", "text_secondary", {
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			TextWrapped = true,
			LayoutOrder = 1,
		})
	end
	if type(opts.Build) == "function" then
		local content = Util.frame(custom, { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 2 })
		local buildMaid = Maid.new()
		popup.Maid:Give(buildMaid)
		Util.safe("Dialog", opts.Build, content, buildMaid, popup)
	end
	local buttons = opts.Buttons
	if type(buttons) ~= "table" or #buttons == 0 then
		buttons = { { Text = "OK", Style = "Primary" } }
	end
	local row = {}
	for i, b in ipairs(buttons) do
		row[i] = { Text = b.Text or "OK", Style = b.Style or "Default", Callback = b.Callback, CloseOnClick = b.CloseOnClick ~= false }
	end
	popup:AddButtonRow(row)
	popup:Open()
	return obj
end

function Dialog.closeAll()
	for obj in pairs(Dialog.Open) do
		obj.Close()
	end
	Dialog.Open = {}
end

return Dialog
end

__modules["Dock"] = function(...)
local import = ...
local Theme = import("Theme")
local State = import("State")
local Util = import("Util")
local Maid = import("Maid")
local Perf = import("Perf")
local Tooltip = import("Tooltip")
local Link = import("Link/Core")
local Base = import("Elements/Base")

local Dock = {}
Dock.__index = Dock

local HEIGHT = 34
local LOGO_H = 14
local VALUE_MIN_W = 30

local STATUS_NAMED = { gray = true, grey = true, green = true, blue = true, purple = true, amber = true, red = true, cyan = true, pink = true }

local function fpsColor(v)
	if v == nil then
		return "text_muted"
	end
	if v > 50 then
		return "green_text"
	end
	if v >= 25 then
		return "amber"
	end
	return "red"
end

local function pingColor(v)
	if v == nil then
		return "text_muted"
	end
	if v < 100 then
		return "green_text"
	end
	if v <= 200 then
		return "amber"
	end
	return "red"
end

local BUILTIN = {
	FPS = {
		Label = "FPS",
		Getter = function()
			return Perf.Fps
		end,
		Format = function(v)
			return v and tostring(v) or "--"
		end,
		Color = fpsColor,
	},
	Ping = {
		Label = "PING",
		Getter = function()
			return Perf.Ping
		end,
		Format = function(v)
			return v and (tostring(v) .. " ms") or "--"
		end,
		Color = pingColor,
	},
	Memory = {
		Label = "MEM",
		Getter = function()
			return Perf.Memory
		end,
		Format = function(v)
			return v and (Util.fmt(v) .. " MB") or "--"
		end,
		Color = function()
			return "text"
		end,
	},
	Session = {
		Label = "SESSION",
		Getter = function()
			return Perf.sessionText()
		end,
		Format = function(v)
			return tostring(v)
		end,
		Color = function()
			return "text"
		end,
	},
}

local DEFAULT_ORDER = { "FPS", "Ping", "Memory", "Session", "Status" }

local function capitalize(s)
	s = tostring(s or "")
	return string.upper(string.sub(s, 1, 1)) .. string.sub(s, 2)
end

function Dock.new(window, opts)
	local self = setmetatable({
		Window = window,
		Maid = Maid.new(),
		Visible = false,
		Order = {},
		Custom = {},
		Chips = {},
	}, Dock)
	window.Maid:Give(self)

	local holder = Util.frame(State.Layers.Windows, {
		Name = "Dock",
		Size = UDim2.fromOffset(200, HEIGHT),
		Visible = false,
		ZIndex = 5,
	})
	self.Maid:Give(holder)
	self.Holder = holder
	local panel = Util.new("CanvasGroup", {
		Size = UDim2.fromOffset(0, HEIGHT),
		AutomaticSize = Enum.AutomaticSize.X,
		Theme = { BackgroundColor3 = "panel_bg" },
		Parent = holder,
	})
	Util.corner(panel, Theme.Sizes.radius_panel)
	Util.stroke(panel, "border")
	self.Shadow = Util.Shadow.new(panel, { Radius = Theme.Sizes.radius_panel, Parent = holder })
	Util.pad(panel, 0, 4, 0, 10)
	Util.list(panel, "H", 10, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)
	self.Panel = panel
	self.Maid:Connect(panel:GetPropertyChangedSignal("AbsoluteSize"), function()
		holder.Size = UDim2.fromOffset(panel.AbsoluteSize.X, HEIGHT)
	end)

	self.LogoHolder = Util.frame(panel, { Size = UDim2.fromOffset(0, LOGO_H), AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = 1 })
	self:_Divider(2)
	self.StatsFrame = Util.frame(panel, { Size = UDim2.fromOffset(0, HEIGHT), AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = 3 })
	Util.list(self.StatsFrame, "H", 10, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)
	local linkDot = Util.new("Frame", {
		Size = UDim2.fromOffset(6, 6),
		LayoutOrder = 4,
		Theme = { BackgroundColor3 = "text_faint" },
		Parent = panel,
	})
	Util.corner(linkDot, 3)
	self.LinkDot = linkDot

	local plus = Util.new("TextButton", {
		Name = "Expand",
		Text = "",
		AutoButtonColor = false,
		Size = UDim2.fromOffset(32, 32),
		BackgroundTransparency = 1,
		LayoutOrder = 5,
		Parent = panel,
	})
	local plusFace = Util.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(28, 28),
		BackgroundTransparency = 1,
		Theme = { BackgroundColor3 = "item_hover" },
		Parent = plus,
	})
	Util.corner(plusFace, Theme.Sizes.radius_control)
	local plusGlyph = Util.glyph(plusFace, "plus", 12, "text_secondary")
	plusGlyph.AnchorPoint = Vector2.new(0.5, 0.5)
	plusGlyph.Position = UDim2.fromScale(0.5, 0.5)
	self.Plus = plus
	self.Maid:Connect(plus.MouseEnter, function()
		Util.tween(plusFace, { BackgroundTransparency = 0 }, 0.12)
	end)
	self.Maid:Connect(plus.MouseLeave, function()
		Util.tween(plusFace, { BackgroundTransparency = 1 }, 0.12)
	end)
	self.Maid:Connect(plus.Activated, function()
		window:Restore()
	end)
	Tooltip.attach(plus, "Expand window", self.Maid)
	Tooltip.attach(linkDot, function()
		return "Arawad Link: " .. Link:GetState()
	end, self.Maid)

	self.Maid:Give(Link:OnState(function(state)
		local token = state == "Linked" and "green" or (state == "Connecting" and "amber" or (state == "Error" and "red" or "text_faint"))
		Theme.bind(linkDot, "BackgroundColor3", token)
	end))
	self.Maid:Give(Link:OnStatusChanged(function()
		if self.Visible then
			self:Refresh()
		end
	end))
	self.Maid:Give(Perf.onChanged(function()
		if self.Visible then
			self:Refresh()
		end
	end))

	local dragStart, posStart, moved = nil, nil, false
	Util.drag(panel, self.Maid, {
		onStart = function(input)
			local at = Util.inputPos(input)
			if Util.pointInside(plus, at) or Util.pointInside(self.StatsFrame, at) then
				return
			end
			dragStart = at
			moved = false
			posStart = Util.toLocal(holder.AbsolutePosition)
		end,
		onMove = function(pos)
			if not dragStart then
				return
			end
			local d = pos - dragStart
			if d.Magnitude > 3 then
				moved = true
			end
			self:_Place(posStart.X + d.X, posStart.Y + d.Y)
		end,
		onEnd = function()
			if dragStart and moved then
				window:_SaveUi({ dockPos = { holder.Position.X.Offset, holder.Position.Y.Offset } })
			end
			dragStart = nil
		end,
	})

	local saved = opts.SavedPosition
	if type(saved) == "table" and tonumber(saved[1]) and tonumber(saved[2]) then
		task.defer(function()
			self:_Place(tonumber(saved[1]), tonumber(saved[2]))
		end)
	else
		local pos = typeof(opts.DockPosition) == "UDim2" and opts.DockPosition or UDim2.new(0.5, 0, 0, 12)
		holder.AnchorPoint = Vector2.new(pos.X.Scale == 0.5 and 0.5 or 0, 0)
		holder.Position = pos
	end
	self:SetStats(opts.DockStats)
	self:SetLogo(nil)
	return self
end

function Dock:_Place(x, y)
	local view = Util.viewport()
	local size = self.Holder.AbsoluteSize
	self.Holder.AnchorPoint = Vector2.zero
	self.Holder.Position = UDim2.fromOffset(
		math.floor(math.clamp(x, 0, math.max(0, view.X - size.X)) + 0.5),
		math.floor(math.clamp(y, 0, math.max(0, view.Y - size.Y)) + 0.5)
	)
end

function Dock:_Divider(order, parent)
	local d = Util.new("Frame", {
		Size = UDim2.fromOffset(1, 16),
		LayoutOrder = order,
		Theme = { BackgroundColor3 = "border" },
		Parent = parent or self.Panel,
	})
	return d
end

function Dock:SetLogo(result)
	for _, c in ipairs(self.LogoHolder:GetChildren()) do
		c:Destroy()
	end
	if result and result.Image then
		local w = LOGO_H * 5
		if result.Width and result.Height and result.Height > 0 then
			w = math.floor(LOGO_H * result.Width / result.Height + 0.5)
		end
		self.LogoHolder.AutomaticSize = Enum.AutomaticSize.None
		self.LogoHolder.Size = UDim2.fromOffset(w, LOGO_H)
		Util.new("ImageLabel", {
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			ScaleType = Enum.ScaleType.Fit,
			Image = result.Image,
			Parent = self.LogoHolder,
		})
	else
		self.LogoHolder.AutomaticSize = Enum.AutomaticSize.X
		self.LogoHolder.Size = UDim2.fromOffset(0, LOGO_H)
		local row = Util.frame(self.LogoHolder, { Size = UDim2.fromOffset(0, LOGO_H), AutomaticSize = Enum.AutomaticSize.X })
		Util.list(row, "H", 2, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)
		local text = tostring(self.Window.Options.LogoText or "ARAWAD")
		for i = 1, #text do
			Util.text(row, string.sub(text, i, i), "bold", "text_strong", { LayoutOrder = i, TextSize = 12 })
		end
	end
end

function Dock:_Definition(name)
	if BUILTIN[name] then
		return BUILTIN[name]
	end
	return self.Custom[name]
end

function Dock:_Build()
	for _, c in ipairs(self.StatsFrame:GetChildren()) do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	self.Chips = {}
	local order = 0
	for _, name in ipairs(self.Order) do
		local def = name == "Status" and true or self:_Definition(name)
		if def then
			if order > 0 then
				order = order + 1
				local div = self:_Divider(order, self.StatsFrame)
				div.Name = "Divider"
			end
			order = order + 1
			local chip = Util.frame(self.StatsFrame, { Size = UDim2.fromOffset(0, HEIGHT), AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = order })
			Util.list(chip, "H", 5, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)
			local entry = { name = name, frame = chip }
			if name == "Status" then
				local dot = Util.new("Frame", { Size = UDim2.fromOffset(6, 6), LayoutOrder = 1, Theme = { BackgroundColor3 = "text_faint" }, Parent = chip })
				Util.corner(dot, 3)
				entry.dot = dot
				entry.value = Util.text(chip, "", "semibold", "text", { LayoutOrder = 2, TextSize = 12 })
			else
				Util.text(chip, def.Label or string.upper(name), "label", "text_muted", { LayoutOrder = 1, TextSize = 10 })
				entry.value = Util.text(chip, "--", "mono", "text", { LayoutOrder = 2, TextSize = 12 })
				Util.new("UISizeConstraint", { MinSize = Vector2.new(VALUE_MIN_W, 0), Parent = entry.value })
				entry.def = def
			end
			table.insert(self.Chips, entry)
		end
	end
	self:Refresh()
end

function Dock:Refresh()
	local status = Link:GetStatus()
	local hasStatus = status.State ~= nil and tostring(status.State) ~= ""
	local previous = nil
	for _, entry in ipairs(self.Chips) do
		if entry.name == "Status" then
			entry.frame.Visible = hasStatus
			if hasStatus then
				entry.value.Text = capitalize(status.State)
				local color = status.Color
				if type(color) == "string" and STATUS_NAMED[string.lower(color)] then
					color = string.lower(color) == "green" and "green_text" or (string.lower(color) == "grey" and "gray" or string.lower(color))
				end
				Base.paint(entry.dot, "BackgroundColor3", color, "text_faint")
			end
		else
			local ok, v = pcall(entry.def.Getter)
			if not ok then
				v = nil
			end
			local text = "--"
			if entry.def.Format then
				local fok, t = pcall(entry.def.Format, v)
				text = fok and tostring(t) or "--"
			elseif v ~= nil then
				text = tostring(v)
			end
			entry.value.Text = text
			local token = "text"
			if entry.def.Color then
				local cok, c = pcall(entry.def.Color, v)
				if cok and c ~= nil then
					token = c
				end
			end
			Base.paint(entry.value, "TextColor3", token, "text")
		end
		previous = entry
	end
	local dividers = {}
	for _, c in ipairs(self.StatsFrame:GetChildren()) do
		if c.Name == "Divider" then
			table.insert(dividers, c)
		end
	end
	table.sort(dividers, function(a, b)
		return a.LayoutOrder < b.LayoutOrder
	end)
	for i, d in ipairs(dividers) do
		local after = self.Chips[i + 1]
		d.Visible = after ~= nil and after.frame.Visible
	end
	return previous
end

function Dock:SetStats(list)
	local order = {}
	local source = type(list) == "table" and list or DEFAULT_ORDER
	for _, name in ipairs(source) do
		name = tostring(name)
		if name == "Status" or BUILTIN[name] or self.Custom[name] then
			table.insert(order, name)
		end
	end
	self.Order = order
	self:_Build()
	return self
end

function Dock:AddStat(def)
	if type(def) ~= "table" or type(def.Name) ~= "string" or def.Name == "" then
		return self
	end
	self.Custom[def.Name] = {
		Label = string.upper(def.Label or def.Name),
		Getter = type(def.Getter) == "function" and def.Getter or function()
			return def.Getter
		end,
		Format = def.Format,
		Color = def.Color,
	}
	local present = false
	for _, n in ipairs(self.Order) do
		if n == def.Name then
			present = true
		end
	end
	if not present then
		table.insert(self.Order, def.Name)
	end
	self:_Build()
	return self
end

function Dock:Show(animated, duration)
	duration = duration or 0.18
	self.Visible = true
	self:Refresh()
	self.Holder.Visible = true
	if animated then
		self.Panel.GroupTransparency = 1
		Util.tween(self.Panel, { GroupTransparency = 0 }, duration)
	else
		self.Panel.GroupTransparency = 0
	end
end

function Dock:Hide(animated, duration)
	duration = duration or 0.18
	self.Visible = false
	if not animated then
		self.Holder.Visible = false
		return
	end
	Util.tween(self.Panel, { GroupTransparency = 1 }, duration)
	task.delay(duration + 0.01, function()
		if not self.Visible and self.Holder.Parent then
			self.Holder.Visible = false
		end
	end)
end

function Dock:Destroy()
	self.Maid:Cleanup()
end

return Dock
end

__modules["Elements/Base"] = function(...)
local import = ...
local Theme = import("Theme")
local State = import("State")
local Util = import("Util")
local Maid = import("Maid")
local Tooltip = import("Tooltip")

local Base = {}

local Element = {}
Element.__index = Element

local tagColors = {
	locked = "green",
	beta = "blue",
	new = "purple",
	experimental = "amber",
	premium = "gold",
}

function Base.pill(parent, text, token, order)
	local p = Util.new("Frame", {
		Size = UDim2.fromOffset(0, 18),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 0.86,
		Theme = { BackgroundColor3 = token },
		LayoutOrder = order or 0,
		Parent = parent,
	})
	Util.corner(p, Theme.Sizes.radius_pill)
	local s = Util.stroke(p, token)
	s.Transparency = 0.6
	Util.pad(p, 0, 7, 0, 7)
	local label = Util.text(p, tostring(text), "label", token, {
		Size = UDim2.new(0, 0, 1, 0),
		AutomaticSize = Enum.AutomaticSize.X,
	})
	return p, label
end

function Base.resolveColor(c, fallback)
	if typeof(c) == "Color3" then
		return nil, c
	end
	if type(c) == "string" then
		local lower = string.lower(c)
		if Theme.Defaults[lower] then
			return lower, nil
		end
		local hex = Util.fromHex(c)
		if hex then
			return nil, hex
		end
	end
	return fallback, nil
end

function Base.paint(inst, prop, color, fallback)
	local token, c3 = Base.resolveColor(color, fallback)
	if token then
		Theme.bind(inst, prop, token)
	else
		Theme.unbind(inst, prop)
		inst[prop] = c3
	end
end

local function truthy(v)
	if type(v) == "table" then
		return next(v) ~= nil
	end
	return v ~= nil and v ~= false and v ~= 0 and v ~= ""
end

function Base.create(section, opts, kind, layout)
	opts = opts or {}
	local maid = Maid.new()
	local self = setmetatable({
		Kind = kind,
		Options = opts,
		Maid = maid,
		Value = opts.Default,
		Disabled = opts.Disabled == true,
		ParentDisabled = false,
		Visible = opts.Visible ~= false,
		Changed = Util.signal(),
		Section = section,
		Children = {},
		Flag = opts.Flag,
		Title = tostring(opts.Title or opts.Name or ""),
	}, Element)
	local M = section.Metrics or Theme.metrics("Compact")
	self.Metrics = M
	local showDesc = opts.ShowDescriptions
	if showDesc == nil then
		showDesc = section.ShowDescriptions
	end
	if M.name == "Comfortable" then
		showDesc = showDesc ~= false
	end
	self.ShowDescriptions = showDesc == true
	self._DescText = opts.Description ~= nil and tostring(opts.Description) or ""

	local row = Util.new("CanvasGroup", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Theme = { BackgroundColor3 = "item_hover" },
		Visible = self.Visible,
		LayoutOrder = section:NextOrder(),
		Parent = section.Container,
	})
	maid:Give(row)
	self.Row = row
	self.Hairline = Util.frame(row, {
		Size = UDim2.new(1, 0, 0, 1),
		BackgroundTransparency = 0,
		Theme = { BackgroundColor3 = "border_faint" },
		ZIndex = 2,
	})
	local indent = 0
	if type(opts.Parent) == "table" and opts.Parent.Row then
		indent = M.indent
		local guide = Util.frame(row, {
			Size = UDim2.new(0, 1, 1, -(M.row_pad_y * 2 + 4)),
			Position = UDim2.fromOffset(M.row_pad_x + math.floor(M.indent / 2) - 3, M.row_pad_y + 2),
			BackgroundTransparency = 0,
			Theme = { BackgroundColor3 = "border" },
		})
		guide.Name = "Guide"
	end
	local inner = Util.frame(row, { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y })
	self.Inner = inner
	Util.pad(inner, M.row_pad_y, M.row_pad_x, M.row_pad_y, M.row_pad_x + indent)
	if M.row_min > 0 then
		Util.new("UISizeConstraint", { MinSize = Vector2.new(0, M.row_min - M.row_pad_y * 2), Parent = inner })
	end

	local textBlock = Util.frame(inner, { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 1 })
	Util.list(textBlock, "V", M.name == "Compact" and 1 or 3)
	self.TextBlock = textBlock
	local titleLine = Util.frame(textBlock, { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 1 })
	Util.list(titleLine, "H", 6, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)
	self.TitleLine = titleLine
	self.TitleLabel = Util.text(titleLine, self.Title, M.title_style, "text", {
		LayoutOrder = 1,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	self.TitleLabel.Visible = self.Title ~= ""
	if opts.Tag then
		local tagText = type(opts.Tag) == "table" and (opts.Tag.Text or opts.Tag[1]) or opts.Tag
		local tagColor = type(opts.Tag) == "table" and (opts.Tag.Color or opts.Tag[2]) or tagColors[string.lower(tostring(tagText))] or "blue"
		local token = Base.resolveColor(tagColor, "blue")
		Base.pill(titleLine, tagText, token or "blue", 2)
	end
	self.DescLabel = Util.text(textBlock, tostring(opts.Description or ""), "secondary", "text_muted", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		TextWrapped = true,
		LayoutOrder = 2,
	})
	self.DescLabel.Visible = self.ShowDescriptions and self._DescText ~= ""
	textBlock.Visible = self.TitleLabel.Visible or self.DescLabel.Visible or opts.Tag ~= nil

	if layout == "stack" then
		Util.list(inner, "V", 10)
		self.Body = Util.frame(inner, { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 2 })
	else
		local gap = M.row_gap
		Util.list(inner, "H", gap, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)
		self.Control = Util.frame(inner, { Size = UDim2.fromOffset(0, 0), AutomaticSize = Enum.AutomaticSize.XY, LayoutOrder = 2 })
		Util.list(self.Control, "H", 6, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center)
		local function fit()
			local w = self.Control.AbsoluteSize.X
			textBlock.Size = UDim2.new(1, -(w + gap), 0, 0)
		end
		maid:Connect(self.Control:GetPropertyChangedSignal("AbsoluteSize"), fit)
		task.defer(fit)
	end

	Tooltip.attach(row, function()
		local tip = opts.Tooltip
		if type(tip) == "function" then
			local ok, r = pcall(tip)
			tip = ok and r or nil
		end
		local parts = {}
		if tip ~= nil and tostring(tip) ~= "" then
			table.insert(parts, tostring(tip))
		end
		if not self.ShowDescriptions and self._DescText ~= "" then
			table.insert(parts, self._DescText)
		end
		if #parts == 0 then
			return nil
		end
		return table.concat(parts, "\n")
	end, maid)
	if self.Flag then
		State.Flags[self.Flag] = self.Value
		State.FlagObjects[self.Flag] = self
	end
	if type(opts.Parent) == "table" and opts.Parent.Changed then
		local parent = opts.Parent
		table.insert(parent.Children, self)
		maid:Give(parent.Changed:Connect(function()
			self:_RefreshParent()
		end))
		task.defer(function()
			self:_RefreshParent()
		end)
	end
	local window = section.Tab and section.Tab.Window
	if window and window._IndexElement and not section.Hidden then
		window:_IndexElement(self)
	end
	return self
end

function Element:Enabled()
	return not self.Disabled and not self.ParentDisabled and not State.Destroyed
end

function Element:_RefreshParent()
	local parent = self.Options.Parent
	if type(parent) ~= "table" then
		return
	end
	local active = truthy(parent.Value) and parent:Enabled()
	self.ParentDisabled = not active
	self:_RefreshState()
end

function Element:_RefreshState()
	if not self.Row or not self.Row.Parent then
		return
	end
	local off = self.Disabled or self.ParentDisabled
	Util.tween(self.Row, { GroupTransparency = off and 0.6 or 0 })
	for _, part in pairs({ control = self.Control, body = self.Body }) do
		pcall(function()
			part.Interactable = not off
		end)
	end
	for _, child in ipairs(self.Children) do
		child:_RefreshParent()
	end
end

function Element:Get()
	return self.Value
end

function Element:_Commit(value, silent)
	if self.Destroyed then
		return
	end
	self.Value = value
	if self.Flag then
		State.Flags[self.Flag] = value
	end
	if self.Render then
		Util.safe(self.Title ~= "" and self.Title or self.Kind, self.Render, self, value)
	end
	for _, child in ipairs(self.Children) do
		child:_RefreshParent()
	end
	if not silent then
		if self.Options.Callback then
			Util.safe(self.Title ~= "" and self.Title or self.Kind, self.Options.Callback, value)
		end
		self.Changed:Fire(value)
	end
end

function Element:Set(value, silent)
	if self.Destroyed then
		return self
	end
	if self.Normalize then
		local ok, v = Util.safe(self.Kind, self.Normalize, self, value)
		if not ok then
			return self
		end
		value = v
	end
	self:_Commit(value, silent)
	return self
end

function Element:OnChanged(callback)
	return self.Changed:Connect(callback)
end

function Element:SetDisabled(b)
	self.Disabled = b == true
	self:_RefreshState()
	return self
end

function Element:SetVisible(b)
	self.Visible = b ~= false
	if self.Row then
		self.Row.Visible = self.Visible
	end
	if self.Section and self.Section.Relayout then
		self.Section:Relayout()
	end
	return self
end

function Element:SetTitle(text)
	self.Title = tostring(text or "")
	self.TitleLabel.Text = self.Title
	self.TitleLabel.Visible = self.Title ~= ""
	self.TextBlock.Visible = self.TitleLabel.Visible or self.DescLabel.Visible
	return self
end

function Element:SetDescription(text)
	text = tostring(text or "")
	self._DescText = text
	self.DescLabel.Text = text
	self.DescLabel.Visible = self.ShowDescriptions and text ~= ""
	self.TextBlock.Visible = self.TitleLabel.Visible or self.DescLabel.Visible
	return self
end

function Element:Flash()
	if not self.Row then
		return
	end
	self.Row.BackgroundTransparency = 0
	task.delay(0.35, function()
		if self.Row and self.Row.Parent then
			Util.tween(self.Row, { BackgroundTransparency = 1 }, 0.6)
		end
	end)
end

function Element:Destroy()
	if self.Destroyed then
		return
	end
	self.Destroyed = true
	if self.Flag and State.FlagObjects[self.Flag] == self then
		State.FlagObjects[self.Flag] = nil
		State.Flags[self.Flag] = nil
	end
	local window = self.Section and self.Section.Tab and self.Section.Tab.Window
	if window and window._UnindexElement then
		window:_UnindexElement(self)
	end
	self.Changed:Destroy()
	self.Maid:Cleanup()
	if self.Section and self.Section.Relayout then
		self.Section:Relayout()
	end
end

Base.Element = Element
Base.truthy = truthy

return Base
end

__modules["Elements/Button"] = function(...)
local import = ...
local Util = import("Util")
local Base = import("Elements/Base")

local function new(section, opts)
	opts = opts or {}
	local self = Base.create(section, opts, "Button", "inline")
	local label = opts.ButtonText or opts.Title or "Run"
	if not opts.ButtonText then
		self.TitleLabel.Visible = false
		self.TextBlock.Visible = self.DescLabel.Visible
	end
	local btn = Util.button(self.Control, { Text = label, Style = opts.Style or "Default", Icon = opts.Icon, Height = self.Metrics.control_h, Padding = self.Metrics.button_pad }, self.Maid)
	self.Button = btn
	if self.Flag then
		import("State").FlagObjects[self.Flag] = nil
		import("State").Flags[self.Flag] = nil
		self.Flag = nil
	end
	function self:Normalize(v)
		return v
	end
	function self:SetButtonText(text)
		btn.SetText(text)
	end
	function self:Fire()
		if not self:Enabled() then
			return
		end
		if opts.Callback then
			Util.safe(label, opts.Callback)
		end
		self.Changed:Fire()
	end
	self.Maid:Connect(btn.Instance.Activated, function()
		self:Fire()
	end)
	return self
end

return { new = new }
end

__modules["Elements/ColorPicker"] = function(...)
local import = ...
local Theme = import("Theme")
local Util = import("Util")
local Popup = import("Popup")
local Base = import("Elements/Base")

local PAD, SQ_W, SQ_H, BAR_H = 10, 212, 140, 10

local function new(section, opts)
	opts = opts or {}
	local hasAlpha = opts.Transparency ~= nil
	local self = Base.create(section, opts, "ColorPicker", "inline")
	self.Transparency = math.clamp(tonumber(opts.Transparency) or 0, 0, 1)

	local swatchButton = Util.new("TextButton", {
		Text = "",
		AutoButtonColor = false,
		Size = UDim2.fromOffset(self.Metrics.swatch_w, self.Metrics.swatch_h),
		Theme = { BackgroundColor3 = "button_bg" },
		Parent = self.Control,
	})
	Util.corner(swatchButton, Theme.Sizes.radius_pill)
	Util.stroke(swatchButton, "button_border")
	local swatch = Util.new("Frame", {
		Size = UDim2.new(1, -4, 1, -4),
		Position = UDim2.fromOffset(2, 2),
		BackgroundColor3 = Color3.new(1, 1, 1),
		Parent = swatchButton,
	})
	Util.corner(swatch, 4)

	local listeners = {}

	function self:Normalize(v)
		if typeof(v) == "Color3" then
			return v
		end
		if type(v) == "string" then
			return Util.fromHex(v) or self.Value or Color3.new(1, 1, 1)
		end
		if type(v) == "table" then
			if v.Transparency ~= nil then
				self.Transparency = math.clamp(tonumber(v.Transparency) or 0, 0, 1)
			end
			return Util.fromHex(v.Color or v.Hex or v[1]) or self.Value or Color3.new(1, 1, 1)
		end
		return self.Value or Color3.new(1, 1, 1)
	end
	function self:Render(v)
		swatch.BackgroundColor3 = v
		swatch.BackgroundTransparency = hasAlpha and self.Transparency or 0
		for _, f in ipairs(listeners) do
			f(v)
		end
	end
	function self:SetTransparency(t, silent)
		self.Transparency = math.clamp(tonumber(t) or 0, 0, 1)
		self:Set(self.Value, silent)
		return self
	end
	function self:GetTransparency()
		return self.Transparency
	end
	function self:Serialize()
		if hasAlpha then
			return { Color = Util.hex(self.Value), Transparency = self.Transparency }
		end
		return Util.hex(self.Value)
	end
	function self:Deserialize(v)
		self:Set(v)
	end

	local function open()
		if not self:Enabled() then
			return
		end
		if Popup.Current and Popup.Current.anchor == swatchButton then
			Popup.close()
			return
		end
		local height = PAD + SQ_H + 8 + BAR_H + (hasAlpha and (8 + BAR_H) or 0) + 10 + 28 + PAD
		Popup.open(swatchButton, SQ_W + PAD * 2, height, function(panel, maid)
			local h, s, v = self.Value:ToHSV()
			local square = Util.new("TextButton", {
				Text = "",
				AutoButtonColor = false,
				Size = UDim2.fromOffset(SQ_W, SQ_H),
				Position = UDim2.fromOffset(PAD, PAD),
				BackgroundColor3 = Color3.fromHSV(h, 1, 1),
				Parent = panel,
			})
			Util.corner(square, 6)
			local white = Util.new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1), Parent = square })
			Util.corner(white, 6)
			Util.new("UIGradient", { Transparency = NumberSequence.new(0, 1), Parent = white })
			local black = Util.new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), Parent = square })
			Util.corner(black, 6)
			Util.new("UIGradient", { Rotation = 90, Transparency = NumberSequence.new(1, 0), Parent = black })
			local cursor = Util.new("Frame", {
				Size = UDim2.fromOffset(10, 10),
				AnchorPoint = Vector2.new(0.5, 0.5),
				BackgroundTransparency = 1,
				ZIndex = 3,
				Parent = square,
			})
			Util.corner(cursor, 5)
			local cs = Util.new("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 2, Parent = cursor })
			cs.Name = "Ring"

			local y = PAD + SQ_H + 8
			local hue = Util.new("TextButton", {
				Text = "",
				AutoButtonColor = false,
				Size = UDim2.fromOffset(SQ_W, BAR_H),
				Position = UDim2.fromOffset(PAD, y),
				BackgroundColor3 = Color3.new(1, 1, 1),
				Parent = panel,
			})
			Util.corner(hue, 5)
			local keys = {}
			for i = 0, 6 do
				table.insert(keys, ColorSequenceKeypoint.new(i / 6, Color3.fromHSV((i / 6) % 1, 1, 1)))
			end
			Util.new("UIGradient", { Color = ColorSequence.new(keys), Parent = hue })
			local hueCursor = Util.new("Frame", {
				Size = UDim2.fromOffset(4, BAR_H + 4),
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(h, 0.5),
				BackgroundColor3 = Color3.new(1, 1, 1),
				Parent = hue,
			})
			Util.corner(hueCursor, 2)

			local alphaBar, alphaCursor, alphaGradient
			if hasAlpha then
				y = y + BAR_H + 8
				alphaBar = Util.new("TextButton", {
					Text = "",
					AutoButtonColor = false,
					Size = UDim2.fromOffset(SQ_W, BAR_H),
					Position = UDim2.fromOffset(PAD, y),
					BackgroundColor3 = self.Value,
					Parent = panel,
				})
				Util.corner(alphaBar, 5)
				Util.stroke(alphaBar, "border")
				alphaGradient = Util.new("UIGradient", { Transparency = NumberSequence.new(0, 1), Parent = alphaBar })
				alphaCursor = Util.new("Frame", {
					Size = UDim2.fromOffset(4, BAR_H + 4),
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(self.Transparency, 0.5),
					BackgroundColor3 = Color3.new(1, 1, 1),
					Parent = alphaBar,
				})
				Util.corner(alphaCursor, 2)
			end
			y = y + BAR_H + 10
			local hexBox = Util.new("Frame", {
				Size = UDim2.fromOffset(SQ_W - 40, 28),
				Position = UDim2.fromOffset(PAD, y),
				Theme = { BackgroundColor3 = "button_bg" },
				Parent = panel,
			})
			Util.corner(hexBox, Theme.Sizes.radius_control)
			Util.stroke(hexBox, "button_border")
			local hexInput = Util.new("TextBox", {
				BackgroundTransparency = 1,
				Size = UDim2.new(1, -16, 1, 0),
				Position = UDim2.fromOffset(8, 0),
				ClearTextOnFocus = false,
				Text = Util.hex(self.Value),
				TextXAlignment = Enum.TextXAlignment.Left,
				TextStyle = "mono",
				Theme = { TextColor3 = "text" },
				Parent = hexBox,
			})
			local preview = Util.new("Frame", {
				Size = UDim2.fromOffset(32, 28),
				Position = UDim2.fromOffset(PAD + SQ_W - 32, y),
				BackgroundColor3 = self.Value,
				Parent = panel,
			})
			Util.corner(preview, Theme.Sizes.radius_control)
			Util.stroke(preview, "button_border")

			local function sync(c)
				local hh, ss, vv = c:ToHSV()
				if ss > 0 and vv > 0 then
					h = hh
				end
				s, v = ss, vv
				square.BackgroundColor3 = Color3.fromHSV(h, 1, 1)
				cursor.Position = UDim2.fromScale(s, 1 - v)
				hueCursor.Position = UDim2.fromScale(h, 0.5)
				preview.BackgroundColor3 = c
				if alphaBar then
					alphaBar.BackgroundColor3 = c
					alphaCursor.Position = UDim2.fromScale(self.Transparency, 0.5)
					preview.BackgroundTransparency = self.Transparency
				end
				if not hexInput:IsFocused() then
					hexInput.Text = Util.hex(c)
				end
			end
			table.insert(listeners, sync)
			maid:Give(function()
				for i, f in ipairs(listeners) do
					if f == sync then
						table.remove(listeners, i)
						break
					end
				end
			end)
			sync(self.Value)
			cursor.Position = UDim2.fromScale(s, 1 - v)

			local function apply()
				self:Set(Color3.fromHSV(h, s, v))
			end
			local function rel(gui, pos)
				local p, sz = gui.AbsolutePosition, gui.AbsoluteSize
				return math.clamp((pos.X - p.X) / math.max(sz.X, 1), 0, 1), math.clamp((pos.Y - p.Y) / math.max(sz.Y, 1), 0, 1)
			end
			Util.drag(square, maid, {
				onStart = function(input)
					local rx, ry = rel(square, Util.inputPos(input))
					s, v = rx, 1 - ry
					apply()
				end,
				onMove = function(pos)
					local rx, ry = rel(square, pos)
					s, v = rx, 1 - ry
					apply()
				end,
			})
			Util.drag(hue, maid, {
				onStart = function(input)
					h = rel(hue, Util.inputPos(input))
					apply()
				end,
				onMove = function(pos)
					h = rel(hue, pos)
					apply()
				end,
			})
			if alphaBar then
				Util.drag(alphaBar, maid, {
					onStart = function(input)
						self:SetTransparency((rel(alphaBar, Util.inputPos(input))))
					end,
					onMove = function(pos)
						self:SetTransparency((rel(alphaBar, pos)))
					end,
				})
				alphaGradient.Name = "Alpha"
			end
			maid:Connect(hexInput.FocusLost, function()
				local c = Util.fromHex(hexInput.Text)
				if c then
					self:Set(c)
				else
					hexInput.Text = Util.hex(self.Value)
				end
			end)
		end)
	end
	self.Maid:Connect(swatchButton.Activated, open)

	self.Value = self:Normalize(opts.Default or Color3.new(1, 1, 1))
	self:Render(self.Value)
	if self.Flag then
		self:_Commit(self.Value, true)
	end
	return self
end

return { new = new }
end

__modules["Elements/Display"] = function(...)
local import = ...
local Theme = import("Theme")
local Util = import("Util")
local Icons = import("Icons")
local Base = import("Elements/Base")

local Display = {}

function Display.progress(section, opts)
	opts = opts or {}
	local self = Base.create(section, opts, "Progress", "stack")
	local value = Util.text(self.TitleLine, "0%", "mono_small", "text_secondary", { LayoutOrder = 5 })
	self.TextBlock.Visible = true
	local track = Util.new("Frame", {
		Size = UDim2.new(1, 0, 0, 6),
		Theme = { BackgroundColor3 = "toggle_off" },
		Parent = self.Body,
	})
	Util.corner(track, 3)
	local fill = Util.new("Frame", { Size = UDim2.fromScale(0, 1), Theme = { BackgroundColor3 = "toggle_on" }, Parent = track })
	Util.corner(fill, 3)
	local custom = nil
	function self:Normalize(v)
		return math.clamp(tonumber(v) or 0, 0, 1)
	end
	function self:Render(v)
		Util.tween(fill, { Size = UDim2.fromScale(v, 1) })
		value.Text = custom or (tostring(math.floor(v * 100 + 0.5)) .. "%")
	end
	function self:SetText(text)
		custom = text and tostring(text) or nil
		self:Render(self.Value)
		return self
	end
	function self:SetColor(c)
		Base.paint(fill, "BackgroundColor3", c, "toggle_on")
		return self
	end
	if opts.Color then
		self:SetColor(opts.Color)
	end
	self.Value = self:Normalize(opts.Default or opts.Value)
	self:Render(self.Value)
	return self
end

function Display.statStrip(section, opts)
	opts = opts or {}
	local self = Base.create(section, opts, "StatStrip", "stack")
	local items = opts.Items or {}
	local strip = Util.frame(self.Body, { Size = UDim2.new(1, 0, 0, 38) })
	Util.list(strip, "H", 0)
	local cells = {}
	local function build()
		for _, c in ipairs(cells) do
			c.frame:Destroy()
		end
		cells = {}
		local n = math.max(#items, 1)
		for i, item in ipairs(items) do
			local f = Util.frame(strip, { Size = UDim2.new(1 / n, 0, 1, 0), LayoutOrder = i })
			Util.list(f, "V", 2)
			Util.text(f, tostring(item.Label or item.Name or ""), "label", "text_muted", { LayoutOrder = 1 })
			local v = Util.text(f, "-", "big", "text_strong", {
				Size = UDim2.new(1, -8, 0, 22),
				AutomaticSize = Enum.AutomaticSize.None,
				TextTruncate = Enum.TextTruncate.AtEnd,
				LayoutOrder = 2,
			})
			table.insert(cells, { frame = f, value = v, item = item })
		end
	end
	local function refresh()
		for _, c in ipairs(cells) do
			local item = c.item
			local val = item.Value
			if type(item.Getter) == "function" then
				local ok, r = pcall(item.Getter)
				val = ok and r or "error"
			end
			if type(val) == "number" then
				val = Util.fmt(val)
			end
			c.value.Text = val == nil and "-" or tostring(val)
			if item.Color then
				Base.paint(c.value, "TextColor3", item.Color, "text_strong")
			end
		end
	end
	build()
	refresh()
	self.Maid:Give(task.spawn(function()
		while self.Row and self.Row.Parent do
			task.wait(tonumber(opts.Interval) or 1)
			refresh()
		end
	end))
	function self:SetItems(list)
		items = list or {}
		build()
		refresh()
		return self
	end
	function self:Refresh()
		refresh()
		return self
	end
	self.Value = nil
	return self
end

function Display.pillRow(section, opts)
	opts = opts or {}
	local self = Base.create(section, opts, "PillRow", "stack")
	self.TextBlock.Visible = self.TitleLabel.Visible or self.DescLabel.Visible
	local wrap = Util.frame(self.Body, { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y })
	local layout = Util.list(wrap, "H", 6, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)
	pcall(function()
		layout.Wraps = true
	end)
	function self:Normalize(v)
		return type(v) == "table" and v or {}
	end
	function self:Render(list)
		for _, c in ipairs(wrap:GetChildren()) do
			if c:IsA("Frame") then
				c:Destroy()
			end
		end
		for i, item in ipairs(list) do
			local text = type(item) == "table" and (item.Text or item[1]) or item
			local color = type(item) == "table" and (item.Color or item[2]) or "gray"
			local token, c3 = Base.resolveColor(color, "gray")
			local pill = Base.pill(wrap, tostring(text), token or "gray", i)
			if c3 then
				Base.paint(pill, "BackgroundColor3", c3)
				local s = pill:FindFirstChildOfClass("UIStroke")
				if s then
					Base.paint(s, "Color", c3)
				end
				local l = pill:FindFirstChildOfClass("TextLabel")
				if l then
					Base.paint(l, "TextColor3", c3)
				end
			end
		end
	end
	self.Value = self:Normalize(opts.Items)
	self:Render(self.Value)
	return self
end

function Display.card(section, opts)
	opts = opts or {}
	local self = Base.create(section, { Title = "", Tooltip = opts.Tooltip, Visible = opts.Visible, Parent = opts.Parent }, "Card", "stack")
	self.TextBlock.Visible = false
	local row = Util.frame(self.Body, { Size = UDim2.new(1, 0, 0, 40) })
	local tile = Util.new("Frame", {
		Size = UDim2.fromOffset(40, 40),
		Theme = { BackgroundColor3 = "app_bg" },
		Parent = row,
	})
	Util.corner(tile, Theme.Sizes.radius_pill)
	Util.stroke(tile, "border")
	local image = Util.new("ImageLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -8, 1, -8),
		Position = UDim2.fromOffset(4, 4),
		ScaleType = Enum.ScaleType.Fit,
		Parent = tile,
	})
	local letter = Util.text(tile, "", "section", "text_muted", {
		Size = UDim2.fromScale(1, 1),
		AutomaticSize = Enum.AutomaticSize.None,
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	local textCol = Util.frame(row, { Size = UDim2.new(1, -52, 1, 0), Position = UDim2.fromOffset(52, 0) })
	Util.list(textCol, "V", 2, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)
	local title = Util.text(textCol, "", "bold", "text", { LayoutOrder = 1 })
	local subtitle = Util.text(textCol, "", "secondary", "text_muted", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		TextWrapped = true,
		LayoutOrder = 2,
	})
	function self:Normalize(v)
		local cur = type(self.Value) == "table" and self.Value or {}
		local out = { Title = cur.Title, Subtitle = cur.Subtitle, Image = cur.Image }
		if type(v) == "table" then
			for k, x in pairs(v) do
				out[k] = x
			end
		end
		return out
	end
	function self:Render(v)
		title.Text = tostring(v.Title or "")
		subtitle.Text = tostring(v.Subtitle or "")
		subtitle.Visible = subtitle.Text ~= ""
		local ok = v.Image ~= nil and Icons:Apply(image, v.Image)
		image.Visible = ok == true
		letter.Visible = not image.Visible
		letter.Text = string.upper(string.sub(title.Text, 1, 1))
	end
	self.Value = self:Normalize(opts)
	self:Render(self.Value)
	return self
end

return Display
end

__modules["Elements/Dropdown"] = function(...)
local import = ...
local Theme = import("Theme")
local Util = import("Util")
local Popup = import("Popup")
local Tooltip = import("Tooltip")
local ImageLoader = import("ImageLoader")
local Base = import("Elements/Base")

local MAX_LIST_H = 240
local SEARCH_AFTER = 8
local MAX_STACK = 3

local function normalizeOption(o)
	if type(o) == "table" then
		local text = o.Text or o.Name or o.Title or o.Value
		if text == nil then
			return nil
		end
		local value = o.Value
		if value == nil then
			value = text
		end
		return {
			Text = tostring(text),
			Value = value,
			Key = tostring(value),
			Image = o.Image,
			ImageSize = tonumber(o.ImageSize),
			Description = o.Description and tostring(o.Description) or nil,
			Disabled = o.Disabled == true,
		}
	end
	if o == nil then
		return nil
	end
	return { Text = tostring(o), Value = tostring(o), Key = tostring(o) }
end

local function new(section, opts)
	opts = opts or {}
	local multi = opts.Multi == true or opts.Multiple == true
	local options = {}
	local byKey = {}
	local self = Base.create(section, opts, "Dropdown", "inline")
	local M = self.Metrics
	local width = math.max(tonumber(opts.Width) or M.control_w, M.control_min_w)
	local imagePosition = opts.ImagePosition == "Right" and "Right" or "Left"
	local imageShape = (opts.ImageShape == "Circle" or opts.ImageShape == "Square") and opts.ImageShape or "Rounded"
	local defaultImageSize = tonumber(opts.ImageSize) or 20
	local showImageInButton = opts.ShowImageInButton ~= false
	local warned = false
	local pad = M.name == "Compact" and 8 or 12

	local button = Util.new("TextButton", {
		Text = "",
		AutoButtonColor = false,
		ClipsDescendants = true,
		Size = UDim2.fromOffset(width, M.control_h),
		Theme = { BackgroundColor3 = "button_bg" },
		Parent = self.Control,
	})
	Util.corner(button, Theme.Sizes.radius_control)
	local stroke = Util.stroke(button, "button_border")
	local images = Util.frame(button, {
		Name = "Images",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, pad, 0.5, 0),
		Size = UDim2.fromOffset(0, 0),
	})
	local counter = Util.text(button, "", "mono_tiny", "text_secondary", {
		AnchorPoint = Vector2.new(0, 0.5),
		Visible = false,
	})
	local label = Util.text(button, "", M.name == "Compact" and "row_compact" or "body", "text", {
		Size = UDim2.new(1, -(pad + 24), 1, 0),
		Position = UDim2.fromOffset(pad, 0),
		AutomaticSize = Enum.AutomaticSize.None,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	local chevron = Util.glyph(button, "chevron_down", 10, "text_secondary", nil, true)
	chevron.AnchorPoint = Vector2.new(1, 0.5)
	chevron.Position = UDim2.new(1, -pad, 0.5, 0)
	chevron.Rotation = -90
	local hovering, open = false, false
	local function paintField()
		Util.tint(button, "BackgroundColor3", (hovering or open) and "button_hover" or "button_bg")
		Util.tint(stroke, "Color", open and "primary_border" or (hovering and "button_border_hover" or "button_border"))
		Util.tween(chevron, { Rotation = open and 0 or -90 }, 0.15)
	end
	self.Maid:Connect(button.MouseEnter, function()
		hovering = true
		paintField()
	end)
	self.Maid:Connect(button.MouseLeave, function()
		hovering = false
		paintField()
	end)

	local function clampImage(requested, rowH, basis)
		local limit = math.max(8, math.min(rowH - 6, math.floor(basis * 0.35)))
		if requested > limit then
			if not warned then
				warned = true
				warn("[ArawadUI] Dropdown '" .. self.Title .. "': ImageSize " .. tostring(requested) .. " clamped to " .. tostring(limit))
			end
			return limit
		end
		return math.max(8, requested)
	end

	local function setOptions(list)
		options = {}
		byKey = {}
		for _, raw in ipairs(list or {}) do
			local o = normalizeOption(raw)
			if o and not byKey[o.Key] then
				table.insert(options, o)
				byKey[o.Key] = o
			end
		end
	end
	setOptions(opts.Options or opts.Values)

	function self:Normalize(v)
		if multi then
			local out = {}
			local seen = {}
			local list = type(v) == "table" and v or (v ~= nil and { v } or {})
			for _, x in ipairs(list) do
				local o = byKey[tostring(x)]
				if o and not seen[o.Key] then
					seen[o.Key] = true
					table.insert(out, o.Value)
				end
			end
			return out
		end
		if v == nil then
			return nil
		end
		local o = byKey[tostring(v)]
		return o and o.Value or nil
	end

	local function selectedOptions(v)
		local out = {}
		if multi then
			for _, x in ipairs(v or {}) do
				local o = byKey[tostring(x)]
				if o then
					table.insert(out, o)
				end
			end
		elseif v ~= nil and byKey[tostring(v)] then
			table.insert(out, byKey[tostring(v)])
		end
		return out
	end

	local buttonTiles = {}
	local function renderImages(selected)
		for _, t in ipairs(buttonTiles) do
			t.Frame:Destroy()
		end
		buttonTiles = {}
		counter.Visible = false
		local withImages = {}
		if showImageInButton then
			for _, o in ipairs(selected) do
				if o.Image then
					table.insert(withImages, o)
				end
			end
		end
		if #withImages == 0 then
			images.Size = UDim2.fromOffset(0, 0)
			return 0
		end
		local size = clampImage(M.control_h - 8, M.control_h, width)
		local shown = math.min(#withImages, multi and MAX_STACK or 1)
		local step = math.floor(size * 0.6)
		for i = 1, shown do
			local o = withImages[i]
			local tile = ImageLoader.tile(images, size, imageShape, o.Text)
			tile.Frame.Position = UDim2.fromOffset((i - 1) * step, 0)
			tile.Frame.ZIndex = 10 - i
			Util.stroke(tile.Frame, "panel_bg").Thickness = 1
			tile.Set(o.Image, o.Text)
			table.insert(buttonTiles, tile)
		end
		local w = size + (shown - 1) * step
		images.Size = UDim2.fromOffset(w, size)
		if multi and #selected > MAX_STACK then
			counter.Text = "+" .. tostring(#selected - MAX_STACK)
			counter.Visible = true
			w = w + 4
			local cw = 8 + 7 * #counter.Text
			counter.Size = UDim2.fromOffset(cw, size)
			counter.AutomaticSize = Enum.AutomaticSize.None
			w = w + cw
		end
		return w
	end

	function self:Render(v)
		local selected = selectedOptions(v)
		local imgW = renderImages(selected)
		local left = pad
		local right = pad + 18
		if imgW > 0 then
			if imagePosition == "Left" then
				images.AnchorPoint = Vector2.new(0, 0.5)
				images.Position = UDim2.new(0, pad, 0.5, 0)
				left = pad + imgW + 6
			else
				images.AnchorPoint = Vector2.new(1, 0.5)
				images.Position = UDim2.new(1, -(pad + 18), 0.5, 0)
				right = pad + 18 + imgW + 6
			end
		end
		if counter.Visible then
			local base = images.Position.X.Offset
			if imagePosition == "Left" then
				counter.Position = UDim2.new(0, base + images.Size.X.Offset + 4, 0.5, 0)
			else
				counter.AnchorPoint = Vector2.new(1, 0.5)
				counter.Position = UDim2.new(1, -(pad + 18 + images.Size.X.Offset + 4), 0.5, 0)
			end
		end
		label.Position = UDim2.fromOffset(left, 0)
		label.Size = UDim2.new(1, -(left + right), 1, 0)
		if multi then
			if #selected == 0 then
				label.Text = tostring(opts.Placeholder or "None")
				Theme.bind(label, "TextColor3", "text_muted")
			elseif #selected <= 2 then
				local names = {}
				for _, o in ipairs(selected) do
					table.insert(names, o.Text)
				end
				label.Text = table.concat(names, ", ")
				Theme.bind(label, "TextColor3", "text")
			else
				label.Text = tostring(#selected) .. " selected"
				Theme.bind(label, "TextColor3", "text")
			end
		else
			local o = selected[1]
			label.Text = o and o.Text or tostring(opts.Placeholder or "Select")
			Theme.bind(label, "TextColor3", o and "text" or "text_muted")
		end
	end

	local function isSelected(o)
		if multi then
			for _, x in ipairs(self.Value or {}) do
				if tostring(x) == o.Key then
					return true
				end
			end
			return false
		end
		return self.Value ~= nil and tostring(self.Value) == o.Key
	end

	local function openList()
		if not self:Enabled() then
			return
		end
		if Popup.Current and Popup.Current.anchor == button then
			Popup.close()
			return
		end
		local listW = math.max(width, 180)
		local maxReq = 0
		for _, o in ipairs(options) do
			if o.Image then
				maxReq = math.max(maxReq, o.ImageSize or defaultImageSize)
			end
		end
		local rowH = maxReq > 0 and math.clamp(maxReq + 8, 28, 64) or M.item_h
		local searchable = #options > SEARCH_AFTER or opts.Searchable == true
		local listH = math.min(#options * (rowH + 2) + 8, MAX_LIST_H)
		local totalH = listH + (searchable and 38 or 0)
		open = true
		paintField()
		local handle = Popup.open(button, listW, totalH, function(panel, maid)
			panel.ClipsDescendants = true
			local search
			if searchable then
				local box = Util.new("Frame", {
					Size = UDim2.new(1, -12, 0, 28),
					Position = UDim2.fromOffset(6, 6),
					Theme = { BackgroundColor3 = "button_bg" },
					Parent = panel,
				})
				Util.corner(box, Theme.Sizes.radius_control)
				Util.stroke(box, "button_border")
				search = Util.new("TextBox", {
					BackgroundTransparency = 1,
					Size = UDim2.new(1, -16, 1, 0),
					Position = UDim2.fromOffset(8, 0),
					ClearTextOnFocus = false,
					Text = "",
					PlaceholderText = "Search",
					TextXAlignment = Enum.TextXAlignment.Left,
					TextStyle = "body",
					Theme = { TextColor3 = "text", PlaceholderColor3 = "text_faint" },
					Parent = box,
				})
			end
			local scroll = Util.new("ScrollingFrame", {
				BackgroundTransparency = 1,
				ClipsDescendants = true,
				Size = UDim2.new(1, 0, 0, listH),
				Position = UDim2.fromOffset(0, searchable and 38 or 0),
				CanvasSize = UDim2.new(),
				AutomaticCanvasSize = Enum.AutomaticSize.Y,
				ScrollBarThickness = 4,
				ScrollingDirection = Enum.ScrollingDirection.Y,
				Theme = { ScrollBarImageColor3 = "text_faint" },
				Parent = panel,
			})
			Util.pad(scroll, 4, 6, 4, 4)
			Util.list(scroll, "V", 2)
			local rows = {}
			local function paint()
				for _, r in ipairs(rows) do
					local on = isSelected(r.option)
					r.check.Visible = on
					if r.option.Disabled then
						Theme.bind(r.label, "TextColor3", "text_faint")
						r.button.BackgroundTransparency = 1
					else
						Theme.bind(r.label, "TextColor3", on and "text_strong" or "text_secondary")
						if r.hover then
							Theme.bind(r.button, "BackgroundColor3", "item_hover")
							r.button.BackgroundTransparency = 0
						elseif on then
							Theme.bind(r.button, "BackgroundColor3", "row_selected")
							r.button.BackgroundTransparency = 0
						else
							r.button.BackgroundTransparency = 1
						end
					end
				end
			end
			for i, o in ipairs(options) do
				local item = Util.new("TextButton", {
					Text = "",
					AutoButtonColor = false,
					ClipsDescendants = true,
					Size = UDim2.new(1, 0, 0, rowH),
					BackgroundTransparency = 1,
					Theme = { BackgroundColor3 = "item_hover" },
					LayoutOrder = i,
					Parent = scroll,
				})
				Util.corner(item, Theme.Sizes.radius_pill)
				local textLeft, textRight = 10, 30
				if o.Image then
					local size = clampImage(o.ImageSize or defaultImageSize, rowH, listW)
					local tile = ImageLoader.tile(item, size, imageShape, o.Text)
					tile.Frame.AnchorPoint = Vector2.new(imagePosition == "Left" and 0 or 1, 0.5)
					if imagePosition == "Left" then
						tile.Frame.Position = UDim2.new(0, 8, 0.5, 0)
						textLeft = 8 + size + 8
					else
						tile.Frame.Position = UDim2.new(1, -28, 0.5, 0)
						textRight = 28 + size + 8
					end
					tile.Set(o.Image, o.Text)
				end
				local showDesc = o.Description ~= nil and rowH >= 40
				local itemLabel = Util.text(item, o.Text, "body", "text", {
					Size = UDim2.new(1, -(textLeft + textRight), 0, showDesc and 16 or rowH),
					Position = UDim2.fromOffset(textLeft, showDesc and math.floor(rowH / 2) - 16 or 0),
					AutomaticSize = Enum.AutomaticSize.None,
					TextTruncate = Enum.TextTruncate.AtEnd,
				})
				if showDesc then
					Util.text(item, o.Description, "secondary", "text_muted", {
						Size = UDim2.new(1, -(textLeft + textRight), 0, 14),
						Position = UDim2.fromOffset(textLeft, math.floor(rowH / 2)),
						AutomaticSize = Enum.AutomaticSize.None,
						TextTruncate = Enum.TextTruncate.AtEnd,
					})
				elseif o.Description then
					Tooltip.attach(item, o.Description, maid)
				end
				local check = Util.glyph(item, "check", 12, "green_text")
				check.AnchorPoint = Vector2.new(1, 0.5)
				check.Position = UDim2.new(1, -10, 0.5, 0)
				local row = { button = item, label = itemLabel, check = check, option = o, hover = false }
				table.insert(rows, row)
				maid:Connect(item.MouseEnter, function()
					row.hover = not o.Disabled
					paint()
				end)
				maid:Connect(item.MouseLeave, function()
					row.hover = false
					paint()
				end)
				maid:Connect(item.Activated, function()
					if o.Disabled then
						return
					end
					if multi then
						local picked = {}
						local found = false
						for _, x in ipairs(self.Value or {}) do
							if tostring(x) == o.Key then
								found = true
							else
								table.insert(picked, x)
							end
						end
						if not found then
							table.insert(picked, o.Value)
						end
						self:Set(picked)
						paint()
					else
						self:Set(o.Value)
						Popup.close()
					end
				end)
			end
			paint()
			if search then
				maid:Connect(search:GetPropertyChangedSignal("Text"), function()
					local q = string.lower(search.Text)
					for _, r in ipairs(rows) do
						r.button.Visible = q == "" or string.find(string.lower(r.option.Text), q, 1, true) ~= nil
					end
				end)
				task.defer(function()
					if search.Parent then
						search:CaptureFocus()
					end
				end)
			end
		end, function()
			open = false
			paintField()
		end)
		if not handle then
			open = false
			paintField()
		end
	end

	self.Maid:Connect(button.Activated, openList)

	function self:SetOptions(list)
		setOptions(list)
		if Popup.Current and Popup.Current.anchor == button then
			Popup.close()
		end
		self:Set(self.Value, true)
		self:Render(self.Value)
		return self
	end
	function self:AddOption(option)
		local o = normalizeOption(option)
		if o and not byKey[o.Key] then
			table.insert(options, o)
			byKey[o.Key] = o
			if Popup.Current and Popup.Current.anchor == button then
				Popup.close()
			end
			self:Render(self.Value)
		end
		return self
	end
	function self:RemoveOption(value)
		local key = tostring(value)
		if byKey[key] then
			byKey[key] = nil
			for i, o in ipairs(options) do
				if o.Key == key then
					table.remove(options, i)
					break
				end
			end
			self:Set(self.Value, true)
			self:Render(self.Value)
		end
		return self
	end
	function self:GetOptions()
		local out = {}
		for i, o in ipairs(options) do
			out[i] = { Text = o.Text, Value = o.Value, Image = o.Image, ImageSize = o.ImageSize, Description = o.Description, Disabled = o.Disabled }
		end
		return out
	end
	function self:GetSelectedOption()
		local selected = selectedOptions(self.Value)
		return selected[1]
	end
	function self:Serialize()
		if multi then
			return table.clone(self.Value or {})
		end
		return self.Value
	end

	self.Value = self:Normalize(opts.Default)
	if not multi and self.Value == nil and opts.Default == nil and opts.AllowNone ~= true then
		for _, o in ipairs(options) do
			if not o.Disabled then
				self.Value = o.Value
				break
			end
		end
	end
	self:Render(self.Value)
	if self.Flag then
		self:_Commit(self.Value, true)
	end
	return self
end

return { new = new }
end

__modules["Elements/Input"] = function(...)
local import = ...
local Theme = import("Theme")
local Util = import("Util")
local Base = import("Elements/Base")

local function new(section, opts)
	opts = opts or {}
	local numeric = opts.Numeric == true
	local masked = opts.Masked == true
	local suffix = opts.Suffix and tostring(opts.Suffix) or ""
	local self = Base.create(section, opts, "Input", "inline")
	local M = self.Metrics
	local width = math.max(tonumber(opts.Width) or M.control_w, M.control_min_w)

	local box = Util.new("Frame", {
		Size = UDim2.fromOffset(width, M.control_h),
		Theme = { BackgroundColor3 = "button_bg" },
		Parent = self.Control,
	})
	Util.corner(box, Theme.Sizes.radius_control)
	local stroke = Util.stroke(box, "button_border")
	local suffixW = 0
	if suffix ~= "" then
		local s = Util.text(box, suffix, "mono_small", "text_muted", {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -10, 0.5, 0),
		})
		suffixW = 8 * #suffix + 10
		s.Name = "Suffix"
	end
	local text = Util.new("TextBox", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -(20 + suffixW), 1, 0),
		Position = UDim2.fromOffset(10, 0),
		ClearTextOnFocus = opts.ClearOnFocus == true,
		Text = "",
		PlaceholderText = tostring(opts.Placeholder or ""),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextStyle = numeric and (M.name == "Compact" and "mono_small" or "mono") or (M.name == "Compact" and "row_compact" or "body"),
		Theme = { TextColor3 = "text", PlaceholderColor3 = "text_faint" },
		Parent = box,
	})
	self.TextBox = text

	local function shown(v)
		if v == nil then
			return ""
		end
		local s = tostring(v)
		if masked and not text:IsFocused() and s ~= "" then
			return string.rep("*", math.min(#s, 24))
		end
		return s
	end

	function self:Normalize(v)
		if numeric then
			local n = tonumber(v)
			if not n then
				return tonumber(opts.Default) or tonumber(opts.Min) or 0
			end
			if opts.Min then
				n = math.max(n, tonumber(opts.Min) or n)
			end
			if opts.Max then
				n = math.min(n, tonumber(opts.Max) or n)
			end
			if opts.Integer then
				n = math.floor(n + 0.5)
			end
			return n
		end
		local s = v == nil and "" or tostring(v)
		if opts.MaxLength then
			s = Util.utf8sub(s, tonumber(opts.MaxLength) or #s)
		end
		return s
	end
	function self:Render(v)
		if not text:IsFocused() then
			text.Text = shown(v)
		end
	end

	self.Maid:Connect(text.Focused, function()
		Theme.bind(stroke, "Color", "primary_border")
		if not self:Enabled() then
			text:ReleaseFocus()
			return
		end
		if masked and not (opts.ClearOnFocus == true) then
			text.Text = self.Value == nil and "" or tostring(self.Value)
		end
	end)
	if numeric then
		self.Maid:Connect(text:GetPropertyChangedSignal("Text"), function()
			local cleaned = string.gsub(text.Text, "[^%d%.%-]", "")
			if cleaned ~= text.Text then
				text.Text = cleaned
			end
		end)
	end
	if opts.Live and not numeric then
		self.Maid:Connect(text:GetPropertyChangedSignal("Text"), function()
			if text:IsFocused() and self:Enabled() then
				self:Set(text.Text)
			end
		end)
	end
	self.Maid:Connect(text.FocusLost, function(enter)
		Theme.bind(stroke, "Color", "button_border")
		if self:Enabled() then
			local raw = text.Text
			if not (opts.ClearOnFocus == true and raw == "" and not enter) then
				self:Set(raw)
			end
		end
		text.Text = shown(self.Value)
	end)

	self.Value = self:Normalize(opts.Default)
	self:Render(self.Value)
	if self.Flag then
		self:_Commit(self.Value, true)
	end
	return self
end

return { new = new }
end

__modules["Elements/Keybind"] = function(...)
local import = ...
local Theme = import("Theme")
local Util = import("Util")
local Env = import("Env")
local Base = import("Elements/Base")
local KeyInput = import("KeyInput")
local State = import("State")

local MODES = { Toggle = true, Hold = true, Always = true }

local function keyName(input)
	if input.UserInputType == Enum.UserInputType.Keyboard then
		return input.KeyCode.Name
	end
	if input.UserInputType == Enum.UserInputType.MouseButton2 then
		return "MouseButton2"
	end
	if input.UserInputType == Enum.UserInputType.MouseButton3 then
		return "MouseButton3"
	end
	return nil
end

local function valid(name)
	if name == nil or name == "" or name == "None" then
		return nil
	end
	if name == "MouseButton2" or name == "MouseButton3" then
		return name
	end
	local ok, code = pcall(function()
		return Enum.KeyCode[name]
	end)
	if ok and code and code ~= Enum.KeyCode.Unknown then
		return name
	end
	return nil
end

local function new(section, opts)
	opts = opts or {}
	local self = Base.create(section, opts, "Keybind", "inline")
	self.Mode = MODES[opts.Mode or ""] and opts.Mode or "Toggle"
	self.Active = false
	local listening = false

	local button = Util.new("TextButton", {
		Text = "",
		AutoButtonColor = false,
		Size = UDim2.fromOffset(0, self.Metrics.control_h),
		AutomaticSize = Enum.AutomaticSize.X,
		Theme = { BackgroundColor3 = "button_bg" },
		Parent = self.Control,
	})
	Util.corner(button, Theme.Sizes.radius_control)
	local stroke = Util.stroke(button, "button_border")
	Util.pad(button, 0, 10, 0, 10)
	Util.new("UISizeConstraint", { MinSize = Vector2.new(self.Metrics.control_h < 26 and 56 or 72, self.Metrics.control_h), Parent = button })
	local label = Util.text(button, "None", "mono_small", "text", {
		Size = UDim2.new(0, 0, 1, 0),
		AutomaticSize = Enum.AutomaticSize.X,
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	label.Position = UDim2.fromScale(0, 0)

	function self:Normalize(v)
		if typeof(v) == "EnumItem" then
			v = v.Name
		end
		return valid(v and tostring(v)) or "None"
	end
	function self:Render(v)
		label.Text = listening and "..." or v
	end

	local pressCallback = opts.OnPress or opts.Callback
	local function fire(state)
		self.Active = state
		if pressCallback then
			Util.safe(self.Title ~= "" and self.Title or "Keybind", pressCallback, state)
		end
	end
	local function changed(v, silent)
		self.Value = v
		if self.Flag then
			import("State").Flags[self.Flag] = v
		end
		self:Render(v)
		if not silent then
			if opts.ChangedCallback then
				Util.safe("Keybind", opts.ChangedCallback, v)
			end
			self.Changed:Fire(v)
		end
	end
	function self:Set(v, silent)
		changed(self:Normalize(v), silent)
		return self
	end
	function self:SetMode(mode)
		if MODES[mode] then
			self.Mode = mode
		end
		return self
	end
	function self:IsActive()
		return self.Active
	end

	local marked = false
	local function mark(on)
		if on and not marked then
			marked = true
			State.KeyListening = (State.KeyListening or 0) + 1
		elseif not on and marked then
			marked = false
			State.KeyListening = math.max(0, (State.KeyListening or 1) - 1)
		end
	end
	self.Maid:Give(function()
		mark(false)
	end)
	self.Maid:Connect(button.Activated, function()
		if not self:Enabled() then
			return
		end
		listening = true
		mark(true)
		Theme.bind(stroke, "Color", "primary_border")
		self:Render(self.Value)
	end)

	local function matches(input)
		local name = keyName(input)
		return name ~= nil and name == self.Value
	end

	self.Maid:Connect(Env.UserInputService.InputBegan, function(input, processed)
		if listening then
			local name = keyName(input)
			if input.KeyCode == Enum.KeyCode.Escape then
				listening = false
				task.defer(mark, false)
				Theme.bind(stroke, "Color", "button_border")
				changed("None")
				return
			end
			if name and name ~= "Unknown" then
				listening = false
				task.defer(mark, false)
				Theme.bind(stroke, "Color", "button_border")
				changed(self:Normalize(name))
			end
			return
		end
		if processed or not self:Enabled() or self.Value == "None" or KeyInput.isCapturing() then
			return
		end
		if Env.UserInputService:GetFocusedTextBox() then
			return
		end
		if matches(input) and pressCallback then
			if self.Mode == "Toggle" then
				fire(not self.Active)
			elseif self.Mode == "Hold" then
				fire(true)
			else
				fire(true)
			end
		end
	end)
	self.Maid:Connect(Env.UserInputService.InputEnded, function(input)
		if listening or not self:Enabled() then
			return
		end
		if self.Mode == "Hold" and matches(input) and pressCallback then
			fire(false)
		end
	end)

	self.Value = self:Normalize(opts.Default)
	self:Render(self.Value)
	if self.Flag then
		import("State").Flags[self.Flag] = self.Value
	end
	return self
end

return { new = new }
end

__modules["Elements/Roulette"] = function(...)
local import = ...
local Theme = import("Theme")
local Util = import("Util")
local State = import("State")
local ImageLoader = import("ImageLoader")
local Base = import("Elements/Base")

local GAP = 8
local STRIP_PAD = 8
local MIN_SEQUENCE = 40
local SETTLE_TIME = 0.25

local RARITY = {
	common = "gray",
	uncommon = "green",
	rare = "blue",
	epic = "purple",
	legendary = "gold",
	mythic = "pink",
}

local EASING = {
	Quint = Enum.EasingStyle.Quint,
	Quart = Enum.EasingStyle.Quart,
	Cubic = Enum.EasingStyle.Cubic,
}

local function rarityColor(item)
	if item and item.Color ~= nil then
		return item.Color
	end
	return RARITY[string.lower(tostring(item and item.Rarity or "common"))] or "gray"
end

local function normalizeItem(raw, n)
	if type(raw) ~= "table" then
		raw = { Text = tostring(raw) }
	end
	local text = tostring(raw.Text or raw.Name or raw.Id or ("Item " .. tostring(n)))
	return {
		Id = raw.Id ~= nil and raw.Id or text,
		Text = text,
		Image = raw.Image,
		Rarity = raw.Rarity and tostring(raw.Rarity) or "common",
		Color = raw.Color,
		Weight = math.max(0, tonumber(raw.Weight) or 1),
	}
end

local function seed()
	local t = 0
	if type(tick) == "function" then
		local ok, v = pcall(tick)
		if ok and type(v) == "number" then
			t = v
		end
	end
	return math.floor((os.clock() * 1000003 + t * 1000) % 2147483646) + 1
end

local function new(section, opts)
	opts = opts or {}
	local self = Base.create(section, opts, "Roulette", "stack")
	self.TextBlock.Visible = self.TitleLabel.Visible or self.DescLabel.Visible
	if self.Flag then
		State.FlagObjects[self.Flag] = nil
		State.Flags[self.Flag] = nil
		self.Flag = nil
	end
	local slotSize = typeof(opts.SlotSize) == "Vector2" and opts.SlotSize or Vector2.new(88, 88)
	local slotW, slotH = math.max(32, math.floor(slotSize.X)), math.max(32, math.floor(slotSize.Y))
	local pitch = slotW + GAP
	local sign = opts.Direction == "Right" and -1 or 1
	local duration = math.max(0.2, tonumber(opts.Duration) or 5)
	local easing = EASING[opts.Easing or "Quint"] or Enum.EasingStyle.Quint
	local rng = Random.new(tonumber(opts.Seed) or seed())
	local items = {}
	local totalWeight = 0
	local seq = {}
	local pool = {}
	local visible = 5
	local pos = 0
	local spinning = false
	local lastTick = 0
	local current = nil
	local lastWinner = nil
	local ticked = Util.signal()
	local finished = Util.signal()
	self.Value = nil

	local function setItems(list)
		items = {}
		totalWeight = 0
		for i, raw in ipairs(list or {}) do
			local item = normalizeItem(raw, i)
			table.insert(items, item)
			totalWeight = totalWeight + item.Weight
		end
	end
	setItems(opts.Items)

	local function pick()
		if #items == 0 then
			return nil
		end
		if totalWeight <= 0 then
			return items[rng:NextInteger(1, #items)]
		end
		local r = rng:NextNumber(0, totalWeight)
		local acc = 0
		for _, item in ipairs(items) do
			acc = acc + item.Weight
			if r <= acc then
				return item
			end
		end
		return items[#items]
	end

	local function itemAt(i)
		local item = seq[i]
		if item == nil then
			item = pick()
			seq[i] = item
		end
		return item
	end

	local holder = Util.frame(self.Body, { Size = UDim2.new(1, 0, 0, slotH + STRIP_PAD * 2), LayoutOrder = 1, Name = "RouletteHolder" })
	local strip = Util.new("Frame", {
		Name = "Strip",
		Size = UDim2.fromScale(1, 1),
		ClipsDescendants = true,
		Theme = { BackgroundColor3 = "app_bg" },
		Parent = holder,
	})
	Util.corner(strip, Theme.Sizes.radius_control)
	Util.stroke(strip, "border")
	self.Strip = strip

	local marker = Util.frame(holder, {
		Name = "Marker",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.new(0, 12, 1, 0),
		ZIndex = 5,
	})
	local line = Util.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.new(0, 2, 1, 0),
		Active = false,
		Theme = { BackgroundColor3 = "text_strong" },
		ZIndex = 5,
		Parent = marker,
	})
	local function triangle(top)
		local clip = Util.new("CanvasGroup", {
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, top and 0 or 1),
			Position = UDim2.new(0.5, 0, top and 0 or 1, 0),
			Size = UDim2.fromOffset(12, 6),
			ZIndex = 6,
			Parent = marker,
		})
		Util.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, 0, top and 0 or 1, 0),
			Size = UDim2.fromOffset(8, 8),
			Rotation = 45,
			Theme = { BackgroundColor3 = "text_strong" },
			Parent = clip,
		})
		return clip
	end
	triangle(true)
	triangle(false)
	if opts.ShowMarker == false then
		marker.Visible = false
	end

	local function makeSlot()
		local frame = Util.new("Frame", {
			Name = "Slot",
			Size = UDim2.fromOffset(slotW, slotH),
			Theme = { BackgroundColor3 = "panel_bg" },
			Parent = strip,
		})
		Util.corner(frame, Theme.Sizes.radius_control)
		local stroke = Util.stroke(frame, "border")
		local iconSize = math.floor(math.min(slotW, slotH) * 0.5)
		local tile = ImageLoader.tile(frame, iconSize, "Rounded", "")
		tile.Frame.AnchorPoint = Vector2.new(0.5, 0)
		tile.Frame.Position = UDim2.new(0.5, 0, 0, math.max(6, math.floor(slotH * 0.12)))
		local name = Util.text(frame, "", "small", "text", {
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -8),
			Size = UDim2.new(1, -8, 0, 12),
			AutomaticSize = Enum.AutomaticSize.None,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextTruncate = Enum.TextTruncate.AtEnd,
			TextSize = 10,
		})
		local bar = Util.new("Frame", {
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, 0, 1, 0),
			Size = UDim2.new(1, 0, 0, 3),
			Theme = { BackgroundColor3 = "gray" },
			Parent = frame,
		})
		local slot = { frame = frame, stroke = stroke, tile = tile, name = name, bar = bar, index = nil }
		table.insert(pool, slot)
		return slot
	end

	local function fill(slot, item)
		if slot.item == item then
			return
		end
		slot.item = item
		if not item then
			slot.frame.Visible = false
			return
		end
		slot.frame.Visible = true
		slot.name.Text = item.Text
		slot.tile.Set(item.Image, item.Text)
		Base.paint(slot.bar, "BackgroundColor3", rarityColor(item), "gray")
	end

	local function stripWidth()
		local w = strip.AbsoluteSize.X
		if w <= 0 then
			w = visible * pitch
		end
		return w
	end

	local function computeVisible()
		if opts.VisibleSlots ~= nil and opts.VisibleSlots ~= "auto" then
			return math.max(1, math.floor(tonumber(opts.VisibleSlots) or 5))
		end
		local w = strip.AbsoluteSize.X
		if w <= 0 then
			return 5
		end
		local n = math.max(1, math.floor((w + GAP) / pitch))
		if n % 2 == 0 then
			n = n - 1
		end
		return math.max(1, n)
	end

	local function render()
		local count = visible + 4
		while #pool < count do
			makeSlot()
		end
		while #pool > count do
			local slot = table.remove(pool)
			slot.frame:Destroy()
		end
		local center = stripWidth() / 2
		local base = math.floor(pos / pitch + 0.5) - math.floor(count / 2)
		for k, slot in ipairs(pool) do
			local i = base + (k - 1)
			slot.index = i
			fill(slot, itemAt(i))
			local x = center + sign * (i * pitch - pos) - slotW / 2
			slot.frame.Position = UDim2.fromOffset(math.floor(x + 0.5), STRIP_PAD)
		end
	end

	local resultRow, resultTile, resultName, resultChipHolder
	if opts.ShowResult ~= false then
		resultRow = Util.frame(self.Body, { Size = UDim2.new(1, 0, 0, 28), LayoutOrder = 3, Visible = false, Name = "Result" })
		Util.list(resultRow, "H", 8, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)
		resultTile = ImageLoader.tile(resultRow, 24, "Rounded", "", 1)
		resultName = Util.text(resultRow, "", "semibold", "text_strong", { LayoutOrder = 2 })
		resultChipHolder = Util.frame(resultRow, { Size = UDim2.fromOffset(0, 18), AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = 3 })
	end

	local spinButton
	if opts.ShowButton ~= false then
		local row = Util.frame(self.Body, { Size = UDim2.new(1, 0, 0, self.Metrics.control_h + 2), LayoutOrder = 2 })
		Util.list(row, "H", 8, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)
		spinButton = Util.button(row, { Text = opts.ButtonText or "Spin", Style = "Primary", Height = math.max(self.Metrics.control_h, 26), Padding = self.Metrics.button_pad }, self.Maid)
		self.Maid:Connect(spinButton.Instance.Activated, function()
			if self:Enabled() then
				self:Spin()
			end
		end)
	end

	local offset = Util.new("NumberValue", { Name = "RouletteOffset", Value = 0 })
	self.Maid:Give(offset)

	local pulseAt = 0
	local function pulseMarker()
		if os.clock() - pulseAt < 0.03 then
			return
		end
		pulseAt = os.clock()
		line.Size = UDim2.new(0, 4, 1, 0)
		Util.tween(line, { Size = UDim2.new(0, 2, 1, 0) }, 0.12)
	end

	local function onOffset()
		pos = offset.Value
		render()
		local idx = math.floor(pos / pitch + 0.5)
		if spinning and idx ~= lastTick then
			local step = idx > lastTick and 1 or -1
			local i = lastTick
			while i ~= idx do
				i = i + step
				local item = itemAt(i)
				pulseMarker()
				if opts.OnTick then
					Util.safe("Roulette tick", opts.OnTick, item)
				end
				ticked:Fire(item)
			end
		end
		lastTick = idx
	end
	self.Maid:Connect(offset:GetPropertyChangedSignal("Value"), onOffset)

	local function showResult(item)
		if not resultRow then
			return
		end
		resultRow.Visible = true
		resultTile.Set(item.Image, item.Text)
		resultName.Text = item.Text
		for _, c in ipairs(resultChipHolder:GetChildren()) do
			c:Destroy()
		end
		local token, c3 = Base.resolveColor(rarityColor(item), "gray")
		local pill = Base.pill(resultChipHolder, string.upper(item.Rarity), token or "gray", 1)
		if c3 then
			Base.paint(pill, "BackgroundColor3", c3)
		end
	end

	local function pulseWinner(index, item)
		for _, slot in ipairs(pool) do
			if slot.index == index then
				local stroke = slot.stroke
				Base.paint(stroke, "Color", rarityColor(item), "text_strong")
				stroke.Thickness = 2
				task.delay(0.6, function()
					if stroke.Parent then
						Theme.bind(stroke, "Color", "border")
						stroke.Thickness = 1
					end
				end)
			end
		end
	end

	local function setButton(enabled)
		if spinButton and spinButton.SetDisabled then
			spinButton.SetDisabled(not enabled)
		end
	end

	local function complete()
		local run = current
		if not run then
			return
		end
		current = nil
		spinning = false
		setButton(true)
		lastWinner = run.winner
		self.Value = run.winner.Id
		pulseWinner(run.index, run.winner)
		showResult(run.winner)
		if opts.OnFinished then
			Util.safe("Roulette", opts.OnFinished, run.winner)
		end
		finished:Fire(run.winner)
		if opts.LinkEvent == true then
			local Link = import("Link/Core")
			local token, c3 = Base.resolveColor(rarityColor(run.winner), "gray")
			pcall(function()
				Link:Event("roulette", "Won " .. run.winner.Text, { Color = c3 or token, Data = { id = tostring(run.winner.Id) } })
			end)
		end
	end

	local function stopTween()
		if current and current.tween then
			pcall(function()
				current.tween:Cancel()
			end)
			current.tween = nil
		end
	end

	function self:Spin(spinOpts)
		spinOpts = spinOpts or {}
		if spinning or #items == 0 or self.Destroyed then
			return false
		end
		local winner
		if spinOpts.Winner ~= nil then
			for _, item in ipairs(items) do
				if tostring(item.Id) == tostring(spinOpts.Winner) then
					winner = item
					break
				end
			end
			if not winner then
				warn("[ArawadUI] Roulette: unknown Winner " .. tostring(spinOpts.Winner))
				return false
			end
		else
			winner = pick()
		end
		local count = visible + 4
		local c = math.floor(pos / pitch + 0.5)
		local travel = math.max(MIN_SEQUENCE - count, 30) + rng:NextInteger(0, 6)
		local target = c + travel
		for i = c + math.floor(count / 2) + 1, target + count do
			seq[i] = pick()
		end
		seq[target] = winner
		for i in pairs(seq) do
			if i < c - count - 8 then
				seq[i] = nil
			end
		end
		local maxOffset = math.max(0, slotW / 2 - 8)
		local inside = rng:NextNumber(-maxOffset, maxOffset) * 0.6
		local finalPos = target * pitch + inside
		local settle = math.min(4, maxOffset - math.abs(inside))
		local run = { winner = winner, index = target, final = finalPos }
		current = run
		spinning = true
		lastTick = c
		setButton(false)
		local time = tonumber(spinOpts.Duration) or duration
		run.tween = Util.tween(offset, { Value = finalPos + math.max(0, settle) }, time, easing)
		if not run.tween then
			offset.Value = finalPos
			complete()
			return true
		end
		run.tween.Completed:Once(function(state)
			if current ~= run or state == Enum.PlaybackState.Cancelled then
				return
			end
			run.tween = Util.tween(offset, { Value = finalPos }, SETTLE_TIME, Enum.EasingStyle.Quad)
			if not run.tween then
				complete()
				return
			end
			run.tween.Completed:Once(function(s2)
				if current == run and s2 ~= Enum.PlaybackState.Cancelled then
					offset.Value = finalPos
					complete()
				end
			end)
		end)
		return true
	end

	function self:Skip()
		local run = current
		if not run then
			return self
		end
		stopTween()
		offset.Value = run.final
		complete()
		return self
	end

	function self:Stop()
		if not current then
			return self
		end
		stopTween()
		current = nil
		spinning = false
		setButton(true)
		return self
	end

	function self:IsSpinning()
		return spinning
	end

	function self:SetItems(list)
		setItems(list)
		if not spinning then
			seq = {}
			render()
		end
		return self
	end

	function self:AddItem(item)
		local it = normalizeItem(item, #items + 1)
		table.insert(items, it)
		totalWeight = totalWeight + it.Weight
		return self
	end

	function self:RemoveItem(id)
		for i, it in ipairs(items) do
			if tostring(it.Id) == tostring(id) then
				table.remove(items, i)
				totalWeight = totalWeight - it.Weight
				break
			end
		end
		if not spinning then
			for k, v in pairs(seq) do
				if tostring(v.Id) == tostring(id) then
					seq[k] = nil
				end
			end
			render()
		end
		return self
	end

	function self:SetDuration(seconds)
		duration = math.max(0.2, tonumber(seconds) or duration)
		return self
	end

	function self:OnTick(fn)
		return ticked:Connect(fn)
	end

	function self:OnFinished(fn)
		return finished:Connect(fn)
	end

	function self:GetLastWinner()
		return lastWinner
	end

	function self:GetItems()
		return table.clone(items)
	end

	function self:Set()
		return self
	end

	self.Maid:Connect(strip:GetPropertyChangedSignal("AbsoluteSize"), function()
		local n = computeVisible()
		if n ~= visible then
			visible = n
		end
		render()
	end)
	self.Maid:Give(function()
		stopTween()
		current = nil
		spinning = false
		ticked:Destroy()
		finished:Destroy()
	end)

	visible = computeVisible()
	render()
	return self
end

return { new = new }
end

__modules["Elements/Segmented"] = function(...)
local import = ...
local Theme = import("Theme")
local Util = import("Util")
local Base = import("Elements/Base")

local function build(parent, options, maid, onPick, height)
	height = height or 30
	local bar = Util.new("Frame", {
		Size = UDim2.fromOffset(0, height),
		AutomaticSize = Enum.AutomaticSize.X,
		Theme = { BackgroundColor3 = "button_bg" },
		Parent = parent,
	})
	Util.corner(bar, Theme.Sizes.radius_control)
	Util.stroke(bar, "button_border")
	Util.pad(bar, 2, 2, 2, 2)
	Util.list(bar, "H", 2, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)
	local buttons = {}
	for i, name in ipairs(options) do
		local b = Util.new("TextButton", {
			Text = "",
			AutoButtonColor = false,
			Size = UDim2.fromOffset(0, height - 6),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundTransparency = 1,
			Theme = { BackgroundColor3 = "item_hover" },
			LayoutOrder = i,
			Parent = bar,
		})
		Util.corner(b, Theme.Sizes.radius_pill)
		Util.pad(b, 0, height < 26 and 8 or 10, 0, height < 26 and 8 or 10)
		local label = Util.text(b, tostring(name), height < 26 and "row_compact" or "body", "text_secondary", {
			Size = UDim2.new(0, 0, 1, 0),
			AutomaticSize = Enum.AutomaticSize.X,
		})
		buttons[i] = { button = b, label = label, name = tostring(name) }
		maid:Connect(b.Activated, function()
			onPick(tostring(name), i)
		end)
	end
	local function render(selected)
		for _, e in ipairs(buttons) do
			local on = e.name == selected
			Util.tween(e.button, { BackgroundTransparency = on and 0 or 1 })
			Theme.bind(e.label, "TextColor3", on and "text_strong" or "text_secondary")
		end
	end
	return bar, render
end

local function new(section, opts)
	opts = opts or {}
	local options = {}
	for _, o in ipairs(opts.Options or opts.Values or {}) do
		table.insert(options, tostring(o))
	end
	local self = Base.create(section, opts, "Segmented", "inline")
	local _, render = build(self.Control, options, self.Maid, function(name)
		if self:Enabled() and name ~= self.Value then
			self:Set(name)
		end
	end, self.Metrics.control_h)
	function self:Normalize(v)
		if type(v) == "number" then
			return options[v] or options[1]
		end
		for _, o in ipairs(options) do
			if o == tostring(v) then
				return o
			end
		end
		return options[1]
	end
	function self:Render(v)
		render(v)
	end
	self.Value = self:Normalize(opts.Default or options[1])
	render(self.Value)
	if self.Flag then
		self:_Commit(self.Value, true)
	end
	return self
end

return { new = new, build = build }
end

__modules["Elements/Slider"] = function(...)
local import = ...
local Theme = import("Theme")
local Util = import("Util")
local Base = import("Elements/Base")

local function new(section, opts)
	opts = opts or {}
	local self = Base.create(section, opts, "Slider", "inline")
	local min = tonumber(opts.Min) or 0
	local max = tonumber(opts.Max) or 100
	if max <= min then
		max = min + 1
	end
	local step = tonumber(opts.Step) or 1
	local suffix = opts.Suffix and tostring(opts.Suffix) or ""

	local M = self.Metrics
	local TRACK_W = tonumber(opts.Width) or M.slider_track
	local H = M.control_h
	local BOX_W = M.slider_box
	local holder = Util.frame(self.Control, { Size = UDim2.fromOffset(TRACK_W + 8 + BOX_W, H) })
	local hit = Util.new("TextButton", {
		Text = "",
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(TRACK_W, H),
		Parent = holder,
	})
	local track = Util.new("Frame", {
		Size = UDim2.new(1, 0, 0, 4),
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Theme = { BackgroundColor3 = "toggle_off" },
		Parent = hit,
	})
	Util.corner(track, 2)
	local fill = Util.new("Frame", { Size = UDim2.fromScale(0, 1), Theme = { BackgroundColor3 = "toggle_on" }, Parent = track })
	Util.corner(fill, 2)
	local knob = Util.new("Frame", {
		Size = UDim2.fromOffset(M.knob, M.knob),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Theme = { BackgroundColor3 = "text_strong" },
		Parent = track,
	})
	Util.corner(knob, math.floor(M.knob / 2))

	local box = Util.new("Frame", {
		Size = UDim2.fromOffset(BOX_W, H),
		Position = UDim2.fromOffset(TRACK_W + 8, 0),
		Theme = { BackgroundColor3 = "button_bg" },
		Parent = holder,
	})
	Util.corner(box, Theme.Sizes.radius_control)
	Util.stroke(box, "button_border")
	local input = Util.new("TextBox", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -8, 1, 0),
		Position = UDim2.fromOffset(4, 0),
		ClearTextOnFocus = false,
		Text = "",
		TextXAlignment = Enum.TextXAlignment.Center,
		TextStyle = "mono_small",
		Theme = { TextColor3 = "text" },
		Parent = box,
	})

	local function display(v)
		local s = tostring(v)
		if suffix ~= "" then
			s = s .. (M.name == "Compact" and "" or " ") .. suffix
		end
		return s
	end

	function self:Normalize(v)
		v = tonumber(v) or min
		v = math.clamp(v, min, max)
		return math.clamp(Util.round(v, step), min, max)
	end
	function self:Render(v)
		local a = (v - min) / (max - min)
		fill.Size = UDim2.fromScale(a, 1)
		knob.Position = UDim2.fromScale(a, 0.5)
		if not input:IsFocused() then
			input.Text = display(v)
		end
	end

	local function fromX(x)
		local p, s = track.AbsolutePosition.X, track.AbsoluteSize.X
		if s <= 0 then
			return
		end
		local a = math.clamp((x - p) / s, 0, 1)
		local v = self:Normalize(min + a * (max - min))
		if v ~= self.Value then
			self:Set(v)
		end
	end

	Util.drag(hit, self.Maid, {
		onStart = function(inputObj)
			if self:Enabled() then
				fromX(Util.inputPos(inputObj).X)
			end
		end,
		onMove = function(pos)
			if self:Enabled() then
				fromX(pos.X)
			end
		end,
	})
	self.Maid:Connect(input.FocusLost, function()
		local raw = string.gsub(input.Text, "[^%d%.%-]", "")
		local n = tonumber(raw)
		if n and self:Enabled() then
			self:Set(n)
		end
		input.Text = display(self.Value)
	end)

	self.Value = self:Normalize(opts.Default or min)
	self:Render(self.Value)
	if self.Flag then
		self:_Commit(self.Value, true)
	end
	return self
end

return { new = new }
end

__modules["Elements/Table"] = function(...)
local import = ...
local Theme = import("Theme")
local Util = import("Util")
local Base = import("Elements/Base")

local HEADER_H, ROW_H = 28, 26

local function table_(section, opts)
	opts = opts or {}
	local self = Base.create(section, opts, "Table", "stack")
	self.TextBlock.Visible = self.TitleLabel.Visible or self.DescLabel.Visible
	local columns = opts.Columns or {}
	local rows = {}
	local maxH = tonumber(opts.MaxHeight) or 260

	local frame = Util.new("Frame", {
		Size = UDim2.new(1, 0, 0, HEADER_H),
		Theme = { BackgroundColor3 = "app_bg" },
		ClipsDescendants = true,
		Parent = self.Body,
	})
	Util.corner(frame, Theme.Sizes.radius_control)
	Util.stroke(frame, "border")
	local header = Util.frame(frame, { Size = UDim2.new(1, 0, 0, HEADER_H) })
	Util.new("Frame", {
		Size = UDim2.new(1, 0, 0, 1),
		Position = UDim2.new(0, 0, 1, -1),
		Theme = { BackgroundColor3 = "border" },
		Parent = header,
	})
	local scroll = Util.new("ScrollingFrame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 1, -HEADER_H),
		Position = UDim2.fromOffset(0, HEADER_H),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 3,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		Theme = { ScrollBarImageColor3 = "text_faint" },
		Parent = frame,
	})
	Util.list(scroll, "V", 0)

	local function colSize(c, n)
		local w = tonumber(c.Width)
		if not w then
			return UDim2.new(1 / math.max(n, 1), 0, 1, 0)
		end
		if w <= 1 then
			return UDim2.new(w, 0, 1, 0)
		end
		return UDim2.new(0, w, 1, 0)
	end

	local function cellsInto(parent, values, isHeader)
		Util.list(parent, "H", 0, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)
		Util.pad(parent, 0, 10, 0, 10)
		for i, c in ipairs(columns) do
			local raw = values[i]
			local text, color = raw, nil
			if type(raw) == "table" then
				text, color = raw.Text or raw[1], raw.Color or raw[2]
			end
			local label = Util.text(parent, isHeader and string.upper(tostring(c.Name or c[1] or "")) or tostring(text == nil and "" or text), isHeader and "label" or (c.Mono and "mono_small" or "secondary"), isHeader and "text_faint" or "text", {
				Size = colSize(c, #columns),
				AutomaticSize = Enum.AutomaticSize.None,
				TextTruncate = Enum.TextTruncate.AtEnd,
				LayoutOrder = i,
				TextXAlignment = c.Align == "Right" and Enum.TextXAlignment.Right or Enum.TextXAlignment.Left,
			})
			if color then
				Base.paint(label, "TextColor3", color, "text")
			end
		end
	end
	cellsInto(header, {}, true)

	local function resize()
		local visible = math.min(#rows * ROW_H, maxH)
		frame.Size = UDim2.new(1, 0, 0, HEADER_H + visible)
	end

	local function makeRow(values, index)
		local r = Util.frame(scroll, { Size = UDim2.new(1, 0, 0, ROW_H), LayoutOrder = index })
		if index > 1 then
			Util.new("Frame", { Size = UDim2.new(1, 0, 0, 1), Theme = { BackgroundColor3 = "border_faint" }, Parent = r })
		end
		local cells = Util.frame(r, { Size = UDim2.fromScale(1, 1) })
		cellsInto(cells, values, false)
		return r
	end

	local function rebuild()
		for _, r in ipairs(rows) do
			if r.frame then
				r.frame:Destroy()
			end
		end
		for i, r in ipairs(rows) do
			r.frame = makeRow(r.values, i)
		end
		resize()
	end

	function self:SetRows(list)
		if self.Destroyed then
			return self
		end
		for _, r in ipairs(rows) do
			if r.frame then
				r.frame:Destroy()
			end
		end
		rows = {}
		for i, v in ipairs(list or {}) do
			rows[i] = { values = v }
		end
		rebuild()
		return self
	end
	function self:AddRow(values)
		if self.Destroyed then
			return nil
		end
		local i = #rows + 1
		rows[i] = { values = values or {}, frame = makeRow(values or {}, i) }
		resize()
		return i
	end
	function self:UpdateRow(i, values)
		local r = rows[i]
		if not r or self.Destroyed then
			return false
		end
		if r.frame then
			r.frame:Destroy()
		end
		r.values = values or {}
		r.frame = makeRow(r.values, i)
		return true
	end
	function self:RemoveRow(i)
		local r = rows[i]
		if not r or self.Destroyed then
			return false
		end
		table.remove(rows, i)
		rebuild()
		return true
	end
	function self:Clear()
		return self:SetRows({})
	end
	function self:GetRows()
		local out = {}
		for i, r in ipairs(rows) do
			out[i] = r.values
		end
		return out
	end
	function self:Get()
		return self:GetRows()
	end
	function self:Set(list)
		return self:SetRows(list)
	end
	self:SetRows(opts.Rows)
	return self
end

local function logBox(section, opts)
	opts = opts or {}
	local self = Base.create(section, opts, "LogBox", "stack")
	self.TextBlock.Visible = self.TitleLabel.Visible or self.DescLabel.Visible
	local max = tonumber(opts.Max) or 200
	local lines = {}
	local frame = Util.new("Frame", {
		Size = UDim2.new(1, 0, 0, tonumber(opts.Height) or 160),
		Theme = { BackgroundColor3 = "app_bg" },
		Parent = self.Body,
	})
	Util.corner(frame, Theme.Sizes.radius_control)
	Util.stroke(frame, "border")
	local scroll = Util.new("ScrollingFrame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 3,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		Theme = { ScrollBarImageColor3 = "text_faint" },
		Parent = frame,
	})
	Util.pad(scroll, 6, 8, 6, 8)
	Util.list(scroll, "V", 1)
	local counter = 0
	local function atBottom()
		return scroll.CanvasPosition.Y + scroll.AbsoluteWindowSize.Y >= scroll.AbsoluteCanvasSize.Y - 24
	end
	function self:Append(text, color)
		if self.Destroyed then
			return self
		end
		local follow = atBottom()
		counter = counter + 1
		local stamp = opts.Timestamps == false and "" or (os.date("%H:%M:%S") .. "  ")
		local l = Util.text(scroll, stamp .. tostring(text), "mono_tiny", "text_secondary", {
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			TextWrapped = true,
			LayoutOrder = counter,
		})
		if color then
			Base.paint(l, "TextColor3", color, "text_secondary")
		end
		table.insert(lines, l)
		while #lines > max do
			local old = table.remove(lines, 1)
			old:Destroy()
		end
		if follow then
			task.defer(function()
				if scroll.Parent then
					scroll.CanvasPosition = Vector2.new(0, math.max(0, scroll.AbsoluteCanvasSize.Y - scroll.AbsoluteWindowSize.Y))
				end
			end)
		end
		return self
	end
	function self:Clear()
		if self.Destroyed then
			return self
		end
		for _, l in ipairs(lines) do
			l:Destroy()
		end
		lines = {}
		return self
	end
	function self:Get()
		local out = {}
		for i, l in ipairs(lines) do
			out[i] = l.Text
		end
		return out
	end
	function self:Set(list)
		self:Clear()
		for _, t in ipairs(type(list) == "table" and list or {}) do
			self:Append(t)
		end
		return self
	end
	return self
end

return { table = table_, logBox = logBox }
end

__modules["Elements/Text"] = function(...)
local import = ...
local Util = import("Util")
local Base = import("Elements/Base")

local function label(section, opts)
	if type(opts) ~= "table" then
		opts = { Text = tostring(opts) }
	end
	local text = opts.Text or opts.Title or ""
	local copy = {}
	for k, v in pairs(opts) do
		copy[k] = v
	end
	copy.Title = ""
	copy.Description = nil
	local self = Base.create(section, copy, "Label", "stack")
	self.TextBlock.Visible = opts.Tag ~= nil
	local l = Util.text(self.Body, tostring(text), "body", "text_secondary", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		TextWrapped = true,
		RichText = false,
	})
	if opts.Color then
		Base.paint(l, "TextColor3", opts.Color, "text_secondary")
	end
	self.Label = l
	self.Value = tostring(text)
	function self:Normalize(v)
		return tostring(v or "")
	end
	function self:Render(v)
		l.Text = v
	end
	function self:SetText(v)
		return self:Set(v, true)
	end
	function self:SetColor(c)
		Base.paint(l, "TextColor3", c, "text_secondary")
		return self
	end
	return self
end

local function paragraph(section, opts)
	opts = opts or {}
	local copy = {}
	for k, v in pairs(opts) do
		copy[k] = v
	end
	copy.Description = nil
	local self = Base.create(section, copy, "Paragraph", "stack")
	local body = Util.text(self.Body, tostring(opts.Text or opts.Content or ""), "secondary", "text_secondary", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		TextWrapped = true,
	})
	self.Value = body.Text
	function self:Normalize(v)
		return tostring(v or "")
	end
	function self:Render(v)
		body.Text = v
	end
	function self:SetText(v)
		return self:Set(v, true)
	end
	return self
end

local function banner(section, opts)
	if type(opts) ~= "table" then
		opts = { Text = tostring(opts) }
	end
	local kind = string.lower(tostring(opts.Type or "info"))
	local token = (kind == "warn" or kind == "warning") and "amber" or (kind == "error" and "red" or "text_muted")
	local self = Base.create(section, { Title = "", Tooltip = opts.Tooltip, Visible = opts.Visible, Parent = opts.Parent }, "Banner", "stack")
	self.TextBlock.Visible = false
	local row = Util.frame(self.Body, { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y })
	Util.list(row, "H", 10, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)
	local icon
	local function makeIcon(k, tok)
		if icon then
			icon:Destroy()
		end
		icon = Util.icon(row, opts.Icon, 14, tok, (k == "warn" or k == "warning" or k == "error") and "warn" or "info")
		icon.LayoutOrder = 1
	end
	makeIcon(kind, token)
	local text = Util.text(row, tostring(opts.Text or ""), "body", "text", {
		Size = UDim2.new(1, -24, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		TextWrapped = true,
		LayoutOrder = 2,
	})
	self.Value = text.Text
	function self:Normalize(v)
		return tostring(v or "")
	end
	function self:Render(v)
		text.Text = v
	end
	function self:SetText(v)
		return self:Set(v, true)
	end
	function self:SetType(k)
		k = string.lower(tostring(k or "info"))
		local tok = (k == "warn" or k == "warning") and "amber" or (k == "error" and "red" or (k == "success" and "green" or "text_muted"))
		makeIcon(k, tok)
		Base.paint(text, "TextColor3", (k == "info") and "text" or tok, "text")
		return self
	end
	return self
end

return { label = label, paragraph = paragraph, banner = banner }
end

__modules["Elements/Toggle"] = function(...)
local import = ...
local Theme = import("Theme")
local Util = import("Util")
local Base = import("Elements/Base")
local KeyInput = import("KeyInput")
local KeybindPopup = import("KeybindPopup")
local State = import("State")

local CHIP_MIN, CHIP_MAX = 30, 64

local function build(parent, maid, onToken, onKnobToken, dims)
	local TRACK_W = dims and dims.toggle_w or 34
	local TRACK_H = dims and dims.toggle_h or 18
	local KNOB = dims and dims.knob or 14
	local button = Util.new("TextButton", {
		Text = "",
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(TRACK_W, TRACK_H),
		Parent = parent,
	})
	local track = Util.new("Frame", {
		Size = UDim2.fromScale(1, 1),
		Theme = { BackgroundColor3 = "toggle_off" },
		Parent = button,
	})
	Util.corner(track, TRACK_H / 2)
	local knob = Util.new("Frame", {
		Size = UDim2.fromOffset(KNOB, KNOB),
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 2, 0.5, 0),
		Theme = { BackgroundColor3 = "toggle_off_knob" },
		Parent = track,
	})
	Util.corner(knob, KNOB / 2)
	local function render(on, instant)
		Theme.bind(track, "BackgroundColor3", on and (onToken or "toggle_on") or "toggle_off")
		Theme.bind(knob, "BackgroundColor3", on and (onKnobToken or "toggle_on_knob") or "toggle_off_knob")
		local pos = UDim2.new(0, on and (TRACK_W - KNOB - 2) or 2, 0.5, 0)
		if instant then
			knob.Position = pos
		else
			Util.tween(knob, { Position = pos })
		end
	end
	return button, render
end

local function notifyWarning(text)
	local lib = State.Library
	if lib and lib.Notify then
		lib:Notify({ Title = "Keybind", Text = text, Type = "warning" })
	end
end

local function attachKeybind(self, opts)
	if opts.Keybind ~= nil and not KeyInput.fromString(opts.Keybind) then
		warn("[ArawadUI] Toggle '" .. tostring(opts.Title) .. "': unsupported Keybind ignored")
	end
	local initial = KeyInput.fromString(opts.Keybind)
	if initial and KeyInput.isReserved(initial) then
		initial = nil
	end
	self.BoundKey = initial
	self.KeyMode = opts.KeyMode == "Hold" and "Hold" or "Toggle"
	self.DefaultKey, self.DefaultMode = self.BoundKey, self.KeyMode
	self.Capturing = false
	State.Toggles = State.Toggles or {}
	State.Toggles[self] = true
	self.Maid:Give(function()
		State.Toggles[self] = nil
	end)
	self._bind = {
		key = function()
			if not self:Enabled() or self.Capturing then
				return nil
			end
			return self.BoundKey
		end,
		pressed = function()
			if self.KeyMode == "Hold" then
				self:Set(true)
			else
				self:Set(not self.Value)
			end
		end,
		released = function()
			if self.KeyMode == "Hold" then
				self:Set(false)
			end
		end,
	}
	self.Maid:Give(KeyInput.bind(self._bind))
	self.Maid:Give(function()
		if KeybindPopup.IsOpenFor(self) then
			KeybindPopup.Close()
		end
	end)

	if opts.KeybindMenu == false then
		return
	end
	local chipH = self.Metrics.chip_h
	local dotsSize = self.Metrics.dots
	local chip = Util.new("TextButton", {
		Name = "KeyChip",
		Text = "",
		AutoButtonColor = false,
		Size = UDim2.fromOffset(CHIP_MIN, chipH),
		Visible = false,
		LayoutOrder = 2,
		Theme = { BackgroundColor3 = "button_bg" },
		Parent = self.Control,
	})
	Util.corner(chip, Theme.Sizes.radius_pill)
	local chipStroke = Util.stroke(chip, "button_border")
	local chipLabel = Util.text(chip, "", "mono_tiny", "text_secondary", {
		Size = UDim2.fromScale(1, 1),
		AutomaticSize = Enum.AutomaticSize.None,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	local dots = Util.new("TextButton", {
		Name = "KeybindMenu",
		Text = "",
		AutoButtonColor = false,
		Size = UDim2.fromOffset(dotsSize, dotsSize),
		BackgroundTransparency = 1,
		LayoutOrder = 3,
		Theme = { BackgroundColor3 = "button_hover" },
		Parent = self.Control,
	})
	Util.corner(dots, Theme.Sizes.radius_pill)
	local icon = Util.glyph(dots, "dots", 14, "text_muted")
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Position = UDim2.fromScale(0.5, 0.5)
	self.Dots, self.Chip = dots, chip

	local function paintDots(active)
		Util.tween(dots, { BackgroundTransparency = active and 0 or 1 }, 0.12)
		for _, d in ipairs(icon:GetChildren()) do
			if d:IsA("Frame") then
				Theme.bind(d, "BackgroundColor3", active and "text_strong" or "text_muted")
			end
		end
	end
	self.Maid:Connect(dots.MouseEnter, function()
		paintDots(true)
	end)
	self.Maid:Connect(dots.MouseLeave, function()
		if not self._MenuOpen then
			paintDots(false)
		end
	end)
	self.Maid:Connect(chip.MouseEnter, function()
		Util.tint(chipStroke, "Color", "button_border_hover")
	end)
	self.Maid:Connect(chip.MouseLeave, function()
		Util.tint(chipStroke, "Color", "button_border")
	end)
	local function open()
		if self:Enabled() then
			KeybindPopup.Toggle(self, dots)
		end
	end
	self.Maid:Connect(dots.Activated, open)
	self.Maid:Connect(chip.Activated, open)

	function self:_OnMenuState(isOpen)
		self._MenuOpen = isOpen
		paintDots(isOpen)
	end
	function self:_RenderKeybind()
		local text = KeyInput.text(self.BoundKey)
		chip.Visible = self.BoundKey ~= nil
		chipLabel.Text = text
		chip.Size = UDim2.fromOffset(math.clamp(12 + #text * 7, CHIP_MIN, CHIP_MAX), chipH)
		chip.LayoutOrder = 2
	end
	self:_RenderKeybind()
end

local function new(section, opts)
	opts = opts or {}
	local self = Base.create(section, opts, "Toggle", "inline")
	self.Value = opts.Default == true
	self.Default = self.Value
	local M = self.Metrics
	local button, render = build(self.Control, self.Maid, nil, nil, M)
	button.LayoutOrder = 1
	function self:Normalize(v)
		return v == true
	end
	function self:Render(v)
		render(v)
	end
	self.Maid:Connect(button.Activated, function()
		if self:Enabled() then
			self:Set(not self.Value)
		end
	end)

	function self:SetKeybind(key, mode, silent)
		local parsed = nil
		if key ~= nil then
			parsed = KeyInput.fromString(key)
			if not parsed then
				warn("[ArawadUI] SetKeybind: unsupported key ignored")
				return self
			end
		end
		if mode ~= nil and mode ~= "Toggle" and mode ~= "Hold" then
			warn("[ArawadUI] SetKeybind: mode must be 'Toggle' or 'Hold'")
			return self
		end
		if parsed and KeyInput.isReserved(parsed) then
			notifyWarning("That key shows and hides the window.")
			KeybindPopup.Refresh(self)
			return self
		end
		if parsed and opts.AllowSharedKey ~= true then
			for other in pairs(State.Toggles or {}) do
				if other ~= self and other.BoundKey == parsed then
					notifyWarning(KeyInput.text(parsed) .. " is already used by '" .. tostring(other.Title) .. "'.")
					KeybindPopup.Refresh(self)
					return self
				end
			end
		end
		KeyInput.release(self._bind)
		self.BoundKey = parsed
		if mode then
			self.KeyMode = mode
		end
		if self._RenderKeybind then
			self:_RenderKeybind()
		end
		KeybindPopup.Refresh(self)
		if not silent and opts.OnKeybindChanged then
			Util.safe("OnKeybindChanged", opts.OnKeybindChanged, self.BoundKey, self.KeyMode)
		end
		return self
	end
	function self:GetKeybind()
		return self.BoundKey, self.KeyMode
	end
	function self:Reset()
		self:SetKeybind(self.DefaultKey, self.DefaultMode)
		self:Set(self.Default)
		return self
	end
	local baseSetDisabled = self.SetDisabled
	function self:SetDisabled(b)
		if b and self._bind then
			KeyInput.release(self._bind)
			if KeybindPopup.IsOpenFor(self) then
				KeybindPopup.Close()
			end
		end
		return baseSetDisabled(self, b)
	end

	attachKeybind(self, opts)
	render(self.Value, true)
	if self.Flag then
		self:_Commit(self.Value, true)
	end
	return self
end

return { new = new, build = build }
end

__modules["Env"] = function(...)
local import = ...

local Env = {}

local function fn(v)
	if type(v) == "function" then
		return v
	end
	return nil
end

local function field(t, k)
	if type(t) == "table" then
		return t[k]
	end
	return nil
end

Env.cloneref = fn(cloneref)

function Env.ref(obj)
	if Env.cloneref then
		local ok, r = pcall(Env.cloneref, obj)
		if ok and r then
			return r
		end
	end
	return obj
end

function Env.service(name)
	local ok, s = pcall(function()
		return game:GetService(name)
	end)
	if ok and s then
		return Env.ref(s)
	end
	return nil
end

Env.Players = Env.service("Players")
Env.UserInputService = Env.service("UserInputService")
Env.RunService = Env.service("RunService")
Env.TweenService = Env.service("TweenService")
Env.HttpService = Env.service("HttpService")
Env.CoreGui = Env.service("CoreGui")
Env.Stats = Env.service("Stats")
Env.MarketplaceService = Env.service("MarketplaceService")
Env.TextService = Env.service("TextService")
Env.GuiService = Env.service("GuiService")

Env.request = fn(request) or fn(http_request) or fn(field(syn, "request")) or fn(field(http, "request")) or fn(field(fluxus, "request"))
Env.wsConnect = fn(field(WebSocket, "connect")) or fn(field(field(syn, "websocket"), "connect"))
Env.writefile = fn(writefile)
Env.readfile = fn(readfile)
Env.isfile = fn(isfile)
Env.makefolder = fn(makefolder)
Env.isfolder = fn(isfolder)
Env.listfiles = fn(listfiles)
Env.delfile = fn(delfile)
Env.getcustomasset = fn(getcustomasset) or fn(getsynasset)
Env.gethui = fn(gethui)
Env.protectGui = fn(field(syn, "protect_gui")) or fn(protect_gui)
Env.getgenv = fn(getgenv)
Env.base64decode = fn(field(crypt, "base64decode")) or fn(field(field(crypt, "base64"), "decode")) or fn(base64_decode) or fn(field(field(field(syn, "crypt"), "base64"), "decode"))

Env.hasFiles = Env.writefile ~= nil and Env.readfile ~= nil and Env.isfile ~= nil

function Env.genv()
	if Env.getgenv then
		local ok, g = pcall(Env.getgenv)
		if ok and type(g) == "table" then
			return g
		end
	end
	return _G
end

function Env.localPlayer()
	if Env.Players then
		return Env.Players.LocalPlayer
	end
	return nil
end

function Env.randomName()
	local chars = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
	local out = {}
	for i = 1, 16 do
		local n = math.random(1, #chars)
		out[i] = string.sub(chars, n, n)
	end
	return table.concat(out)
end

function Env.mountGui(gui)
	if Env.gethui then
		pcall(function()
			gui.Parent = Env.gethui()
		end)
	end
	if gui.Parent == nil and Env.protectGui and Env.CoreGui then
		pcall(Env.protectGui, gui)
		pcall(function()
			gui.Parent = Env.CoreGui
		end)
	end
	if gui.Parent == nil and Env.CoreGui then
		pcall(function()
			gui.Parent = Env.CoreGui
		end)
	end
	if gui.Parent == nil then
		local lp = Env.localPlayer()
		if lp then
			local pg = lp:FindFirstChildOfClass("PlayerGui") or lp:WaitForChild("PlayerGui", 10)
			if pg then
				gui.Parent = pg
			end
		end
	end
	return gui.Parent ~= nil
end

function Env.exists(path)
	if not Env.isfile then
		return false
	end
	local ok, r = pcall(Env.isfile, path)
	return ok and r == true
end

function Env.folderExists(path)
	if not Env.isfolder then
		return false
	end
	local ok, r = pcall(Env.isfolder, path)
	return ok and r == true
end

function Env.ensureFolder(path)
	if not Env.makefolder then
		return false
	end
	local built = ""
	for part in string.gmatch(path, "[^/\\]+") do
		built = built == "" and part or (built .. "/" .. part)
		if not Env.folderExists(built) then
			local ok = pcall(Env.makefolder, built)
			if not ok then
				return false
			end
		end
	end
	return true
end

function Env.read(path)
	if not Env.readfile or not Env.exists(path) then
		return nil
	end
	local ok, data = pcall(Env.readfile, path)
	if ok and type(data) == "string" then
		return data
	end
	return nil
end

function Env.write(path, data)
	if not Env.writefile then
		return false, "writefile is not available"
	end
	local folder = string.match(path, "^(.*)[/\\][^/\\]+$")
	if folder and folder ~= "" then
		Env.ensureFolder(folder)
	end
	local ok, err = pcall(Env.writefile, path, data)
	if not ok then
		return false, tostring(err)
	end
	return true
end

function Env.delete(path)
	if not Env.delfile or not Env.exists(path) then
		return false
	end
	local ok = pcall(Env.delfile, path)
	return ok
end

function Env.list(folder)
	if not Env.listfiles or not Env.folderExists(folder) then
		return {}
	end
	local ok, list = pcall(Env.listfiles, folder)
	if ok and type(list) == "table" then
		return list
	end
	return {}
end

function Env.httpRequest(options)
	if not Env.request then
		return nil, "no request function"
	end
	local ok, res = pcall(Env.request, options)
	if not ok then
		return nil, tostring(res)
	end
	if type(res) ~= "table" then
		return nil, "invalid response"
	end
	return res
end

function Env.httpGet(url)
	if Env.request then
		local res, err = Env.httpRequest({ Url = url, Method = "GET" })
		if res then
			local code = tonumber(res.StatusCode) or 0
			if code >= 200 and code < 300 and type(res.Body) == "string" then
				return res.Body
			end
			return nil, "HTTP " .. tostring(res.StatusCode)
		end
		return nil, err
	end
	local ok, body = pcall(function()
		return game:HttpGet(url)
	end)
	if ok and type(body) == "string" then
		return body
	end
	return nil, tostring(body)
end

function Env.now()
	local ok, ms = pcall(function()
		return DateTime.now().UnixTimestampMillis
	end)
	if ok and type(ms) == "number" then
		return ms
	end
	return math.floor(os.time() * 1000)
end

return Env
end

__modules["Icons"] = function(...)
local import = ...
local Env = import("Env")

local Icons = { Registry = {} }

local function normalize(image, offset, size)
	if type(image) == "number" then
		image = "rbxassetid://" .. tostring(image)
	end
	if type(image) ~= "string" or image == "" then
		return nil
	end
	local entry = { Image = image }
	if typeof(offset) == "Vector2" then
		entry.RectOffset = offset
	elseif type(offset) == "table" and tonumber(offset[1]) and tonumber(offset[2]) then
		entry.RectOffset = Vector2.new(tonumber(offset[1]), tonumber(offset[2]))
	end
	if typeof(size) == "Vector2" then
		entry.RectSize = size
	elseif type(size) == "table" and tonumber(size[1]) and tonumber(size[2]) then
		entry.RectSize = Vector2.new(tonumber(size[1]), tonumber(size[2]))
	end
	return entry
end

function Icons:Register(name, image, offset, size)
	if type(name) ~= "string" then
		return false
	end
	if type(image) == "table" then
		local entry = normalize(image.Image or image.image or image[1], image.RectOffset or image.offset, image.RectSize or image.size)
		self.Registry[name] = entry
		return entry ~= nil
	end
	local entry = normalize(image, offset, size)
	self.Registry[name] = entry
	return entry ~= nil
end

function Icons:RegisterMany(map)
	if type(map) ~= "table" then
		return 0
	end
	local n = 0
	for name, v in pairs(map) do
		if self:Register(name, v) then
			n = n + 1
		end
	end
	return n
end

function Icons:Load(url)
	local body, err = Env.httpGet(url)
	if not body then
		return false, err
	end
	local ok, data = pcall(function()
		return Env.HttpService:JSONDecode(body)
	end)
	if not ok or type(data) ~= "table" then
		return false, "icon list is not valid JSON"
	end
	return true, self:RegisterMany(data)
end

function Icons:Get(spec)
	if spec == nil then
		return nil
	end
	if type(spec) == "table" then
		return normalize(spec.Image or spec.image or spec[1], spec.RectOffset or spec.offset, spec.RectSize or spec.size)
	end
	if type(spec) == "number" then
		return normalize(spec)
	end
	if type(spec) == "string" then
		local reg = self.Registry[spec]
		if reg then
			return reg
		end
		if string.find(spec, "^rbxasset") or string.find(spec, "^rbxthumb") then
			return { Image = spec }
		end
	end
	return nil
end

function Icons:Apply(label, spec)
	local entry = self:Get(spec)
	if not entry then
		return false
	end
	label.Image = entry.Image
	if entry.RectSize then
		label.ImageRectOffset = entry.RectOffset or Vector2.zero
		label.ImageRectSize = entry.RectSize
	else
		label.ImageRectOffset = Vector2.zero
		label.ImageRectSize = Vector2.zero
	end
	return true
end

return Icons
end

__modules["ImageLoader"] = function(...)
local import = ...
local Env = import("Env")
local Util = import("Util")
local Config = import("Config")

local ImageLoader = {
	MaxBytes = 2 * 1024 * 1024,
	MaxConcurrent = 3,
	Cache = {},
	Waiting = {},
	Queue = {},
	Active = 0,
}

local PNG = string.char(0x89, 0x50, 0x4E, 0x47)
local JPEG = string.char(0xFF, 0xD8, 0xFF)

local function isImage(data)
	if type(data) ~= "string" or #data < 8 then
		return false
	end
	return string.sub(data, 1, 4) == PNG or string.sub(data, 1, 3) == JPEG
end

local function hash(s)
	local h = 2166136261
	for i = 1, #s do
		h = (h * 16777619) % 4294967296
		h = (h + string.byte(s, i)) % 4294967296
	end
	return string.format("%08x", h)
end

local function direct(src)
	if type(src) == "number" then
		return "rbxassetid://" .. tostring(src)
	end
	if type(src) ~= "string" or src == "" then
		return nil
	end
	if string.find(src, "^rbxassetid://") or string.find(src, "^rbxthumb://") or string.find(src, "^rbxasset://") or string.find(src, "^rbxhttp://") then
		return src
	end
	if string.match(src, "^%d+$") then
		return "rbxassetid://" .. src
	end
	return nil
end

local function customAsset(path)
	if not Env.getcustomasset then
		return nil
	end
	local ok, asset = pcall(Env.getcustomasset, path)
	if ok and type(asset) == "string" and asset ~= "" then
		return asset
	end
	return nil
end

local function finish(src, result)
	ImageLoader.Cache[src] = result or false
	local waiting = ImageLoader.Waiting[src]
	ImageLoader.Waiting[src] = nil
	if waiting then
		for _, cb in ipairs(waiting) do
			Util.safe("Image", cb, result)
		end
	end
end

local function download(src)
	local folder = tostring(Config.Folder or "ArawadHub") .. "/assets"
	local path = folder .. "/" .. hash(src) .. ".png"
	if Env.exists(path) then
		local data = Env.read(path)
		if isImage(data) then
			return customAsset(path)
		end
	end
	if not Env.hasFiles or not Env.getcustomasset then
		return nil
	end
	local body = Env.httpGet(src)
	if not isImage(body) or #body >= ImageLoader.MaxBytes then
		return nil
	end
	local ok = Env.write(path, body)
	if not ok then
		return nil
	end
	return customAsset(path)
end

local function pump()
	while ImageLoader.Active < ImageLoader.MaxConcurrent and #ImageLoader.Queue > 0 do
		local src = table.remove(ImageLoader.Queue, 1)
		ImageLoader.Active = ImageLoader.Active + 1
		task.spawn(function()
			local ok, result = pcall(download, src)
			ImageLoader.Active = ImageLoader.Active - 1
			finish(src, ok and result or nil)
			pump()
		end)
	end
end

function ImageLoader.resolve(src, callback)
	local immediate = direct(src)
	if immediate then
		Util.safe("Image", callback, immediate)
		return
	end
	if type(src) ~= "string" or src == "" then
		Util.safe("Image", callback, nil)
		return
	end
	local cached = ImageLoader.Cache[src]
	if cached ~= nil then
		Util.safe("Image", callback, cached or nil)
		return
	end
	if not string.find(string.lower(src), "^https?://") then
		local asset = Env.exists(src) and customAsset(src) or nil
		ImageLoader.Cache[src] = asset or false
		Util.safe("Image", callback, asset)
		return
	end
	local waiting = ImageLoader.Waiting[src]
	if waiting then
		table.insert(waiting, callback)
		return
	end
	ImageLoader.Waiting[src] = { callback }
	table.insert(ImageLoader.Queue, src)
	pump()
end

local SHAPES = { Rounded = 4, Square = 0 }

function ImageLoader.tile(parent, size, shape, letterSource, order)
	local box = Util.new("Frame", {
		Name = "ImageTile",
		Size = UDim2.fromOffset(size, size),
		ClipsDescendants = true,
		LayoutOrder = order or 0,
		Theme = { BackgroundColor3 = "app_bg" },
		Parent = parent,
	})
	local radius = shape == "Circle" and math.floor(size / 2) or (SHAPES[shape] or SHAPES.Rounded)
	if radius > 0 then
		Util.corner(box, radius)
	end
	local letter = Util.text(box, string.upper(string.sub(tostring(letterSource or ""), 1, 1)), "bold", "text_muted", {
		Size = UDim2.fromScale(1, 1),
		AutomaticSize = Enum.AutomaticSize.None,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextSize = math.max(8, math.floor(size * 0.5)),
	})
	local image = Util.new("ImageLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ScaleType = Enum.ScaleType.Fit,
		Visible = false,
		Parent = box,
	})
	if radius > 0 then
		Util.corner(image, radius)
	end
	local tile = { Frame = box, Image = image, Letter = letter, Source = nil }
	function tile.Set(src, text)
		tile.Source = src
		letter.Text = string.upper(string.sub(tostring(text or ""), 1, 1))
		image.Visible = false
		letter.Visible = true
		if src == nil or src == "" then
			return
		end
		ImageLoader.resolve(src, function(asset)
			if tile.Source ~= src or not box.Parent then
				return
			end
			if asset then
				image.Image = asset
				image.Visible = true
				letter.Visible = false
			end
		end)
	end
	function tile.Resize(s)
		box.Size = UDim2.fromOffset(s, s)
		letter.TextSize = math.max(8, math.floor(s * 0.5))
		if shape == "Circle" then
			local c = box:FindFirstChildOfClass("UICorner")
			if c then
				c.CornerRadius = UDim.new(0, math.floor(s / 2))
			end
		end
	end
	return tile
end

function ImageLoader.reset()
	ImageLoader.Cache = {}
	ImageLoader.Waiting = {}
	ImageLoader.Queue = {}
	ImageLoader.Active = 0
end


return ImageLoader
end

__modules["KeyInput"] = function(...)
local import = ...
local Env = import("Env")
local State = import("State")
local Util = import("Util")

local KeyInput = { Binds = {}, CaptureState = nil, Connections = {}, Swallowing = false }

local MOUSE = {}
MOUSE[Enum.UserInputType.MouseButton2] = true
MOUSE[Enum.UserInputType.MouseButton3] = true

local SHORT = {
	LeftShift = "LShift",
	RightShift = "RShift",
	LeftControl = "LCtrl",
	RightControl = "RCtrl",
	LeftAlt = "LAlt",
	RightAlt = "RAlt",
	Return = "Enter",
	Backquote = "`",
	MouseButton2 = "MB2",
	MouseButton3 = "MB3",
	Zero = "0",
	One = "1",
	Two = "2",
	Three = "3",
	Four = "4",
	Five = "5",
	Six = "6",
	Seven = "7",
	Eight = "8",
	Nine = "9",
}

function KeyInput.keyOf(input)
	if input.UserInputType == Enum.UserInputType.Keyboard then
		return input.KeyCode
	end
	if MOUSE[input.UserInputType] then
		return input.UserInputType
	end
	return nil
end

function KeyInput.valid(key)
	if typeof(key) ~= "EnumItem" then
		return false
	end
	if key.EnumType == Enum.KeyCode then
		return key ~= Enum.KeyCode.Unknown
	end
	return MOUSE[key] == true
end

function KeyInput.fromString(name)
	if typeof(name) == "EnumItem" then
		return KeyInput.valid(name) and name or nil
	end
	if type(name) ~= "string" or name == "" or name == "None" then
		return nil
	end
	if name == "MouseButton2" or name == "MouseButton3" then
		return Enum.UserInputType[name]
	end
	local ok, key = pcall(function()
		return Enum.KeyCode[name]
	end)
	if ok and KeyInput.valid(key) then
		return key
	end
	return nil
end

function KeyInput.toString(key)
	if typeof(key) == "EnumItem" then
		return key.Name
	end
	return ""
end

function KeyInput.text(key)
	if typeof(key) ~= "EnumItem" then
		return "None"
	end
	return SHORT[key.Name] or key.Name
end

function KeyInput.isReserved(key)
	if typeof(key) ~= "EnumItem" then
		return false
	end
	for _, w in ipairs(State.Windows) do
		if w and w.ToggleKey == key then
			return true
		end
	end
	return false
end

function KeyInput.isCapturing()
	return KeyInput.CaptureState ~= nil or KeyInput.Swallowing or (State.KeyListening or 0) > 0
end

local function release(bind)
	if bind.down then
		bind.down = nil
		Util.safe("Keybind", bind.released)
	end
end

function KeyInput.release(bind)
	if bind then
		release(bind)
	end
end

function KeyInput.releaseAll()
	for bind in pairs(KeyInput.Binds) do
		release(bind)
	end
end

local function began(input, processed)
	local key = KeyInput.keyOf(input)
	local capture = KeyInput.CaptureState
	if capture then
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			KeyInput.cancel()
			KeyInput.Swallowing = true
			return
		end
		if not key then
			return
		end
		if Env.UserInputService:GetFocusedTextBox() then
			return
		end
		if key == Enum.KeyCode.Escape then
			KeyInput.CaptureState = nil
			KeyInput.Swallowing = true
			Util.safe("Keybind", capture.done, false)
		elseif key == Enum.KeyCode.Backspace or (MOUSE[key] and not capture.allowMouse) then
			KeyInput.cancel()
		elseif key ~= Enum.KeyCode.Unknown then
			KeyInput.CaptureState = nil
			KeyInput.Swallowing = true
			Util.safe("Keybind", capture.done, key)
		end
		return
	end
	if not key or processed or Env.UserInputService:GetFocusedTextBox() then
		return
	end
	local list = {}
	for bind in pairs(KeyInput.Binds) do
		table.insert(list, bind)
	end
	for _, bind in ipairs(list) do
		if KeyInput.Binds[bind] and not bind.down then
			local ok, bound = pcall(bind.key)
			if ok and bound == key then
				bind.down = key
				Util.safe("Keybind", bind.pressed)
			end
		end
	end
end

local function ended(input)
	local key = KeyInput.keyOf(input)
	if key then
		for bind in pairs(KeyInput.Binds) do
			if bind.down == key then
				release(bind)
			end
		end
	end
	if KeyInput.Swallowing then
		task.delay(0.05, function()
			KeyInput.Swallowing = false
		end)
	end
end

local function start()
	if #KeyInput.Connections > 0 or not Env.UserInputService then
		return
	end
	local uis = Env.UserInputService
	table.insert(KeyInput.Connections, uis.InputBegan:Connect(function(input, processed)
		began(input, processed)
	end))
	table.insert(KeyInput.Connections, uis.InputEnded:Connect(ended))
	table.insert(KeyInput.Connections, uis.WindowFocusReleased:Connect(function()
		KeyInput.cancel()
		KeyInput.releaseAll()
	end))
end

function KeyInput.bind(bind)
	start()
	KeyInput.Binds[bind] = true
	return function()
		release(bind)
		KeyInput.Binds[bind] = nil
	end
end

function KeyInput.capture(owner, allowMouse, done)
	start()
	KeyInput.cancel()
	KeyInput.CaptureState = { owner = owner, allowMouse = allowMouse == true, done = done }
end

function KeyInput.cancel(owner)
	local capture = KeyInput.CaptureState
	if capture and (owner == nil or capture.owner == owner) then
		KeyInput.CaptureState = nil
		Util.safe("Keybind", capture.done, nil)
	end
end

function KeyInput.destroy()
	KeyInput.CaptureState = nil
	KeyInput.releaseAll()
	KeyInput.Binds = {}
	for _, c in ipairs(KeyInput.Connections) do
		c:Disconnect()
	end
	KeyInput.Connections = {}
	KeyInput.Swallowing = false
end

return KeyInput
end

__modules["KeybindPopup"] = function(...)
local import = ...
local Theme = import("Theme")
local Util = import("Util")
local Popup = import("Popup")
local KeyInput = import("KeyInput")
local Segmented = import("Elements/Segmented")

local KeybindPopup = {}

local WIDTH, HEIGHT, PAD = 220, 186, 12

local function isOpenFor(owner)
	local cur = Popup.Current
	return cur ~= nil and cur.keybindOwner == owner
end

function KeybindPopup.IsOpenFor(owner)
	return isOpenFor(owner)
end

function KeybindPopup.Refresh(owner)
	local cur = Popup.Current
	if cur and cur.keybindOwner == owner and cur.refresh then
		cur.refresh()
	end
end

function KeybindPopup.Close()
	local cur = Popup.Current
	if cur and cur.keybindOwner then
		Popup.close()
	end
end

function KeybindPopup.Open(owner, anchor)
	Popup.close()
	local handle
	local extra = owner._Settings and #owner._Settings.Elements > 0 and owner._Settings.Frame or nil
	local startH = HEIGHT + (extra and (#owner._Settings.Elements * 28 + 12) or 0)
	handle = Popup.open(anchor, WIDTH, startH, function(panel, maid, h)
		h.keybindOwner = owner
		Util.text(panel, "Keybind Settings", "bold", "text_strong", {
			Position = UDim2.fromOffset(PAD, 10),
			Size = UDim2.new(1, -PAD * 2, 0, 20),
			AutomaticSize = Enum.AutomaticSize.None,
		})
		Util.text(panel, "Key", "small", "text_muted", {
			Position = UDim2.fromOffset(PAD, 36),
			Size = UDim2.new(1, -PAD * 2, 0, 14),
			AutomaticSize = Enum.AutomaticSize.None,
		})
		local field = Util.new("TextButton", {
			Name = "KeyField",
			Text = "",
			AutoButtonColor = false,
			Position = UDim2.fromOffset(PAD, 52),
			Size = UDim2.new(1, -PAD * 2, 0, 30),
			Theme = { BackgroundColor3 = "button_bg" },
			Parent = panel,
		})
		Util.corner(field, Theme.Sizes.radius_control)
		local fieldStroke = Util.stroke(field, "button_border")
		local fieldLabel = Util.text(field, "", "body", "text", {
			Size = UDim2.fromScale(1, 1),
			AutomaticSize = Enum.AutomaticSize.None,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextTruncate = Enum.TextTruncate.AtEnd,
		})
		maid:Connect(field.MouseEnter, function()
			Util.tint(field, "BackgroundColor3", "button_hover")
		end)
		maid:Connect(field.MouseLeave, function()
			Util.tint(field, "BackgroundColor3", "button_bg")
		end)
		Util.text(panel, "Mode", "small", "text_muted", {
			Position = UDim2.fromOffset(PAD, 92),
			Size = UDim2.new(1, -PAD * 2, 0, 14),
			AutomaticSize = Enum.AutomaticSize.None,
		})
		local modeHolder = Util.frame(panel, { Position = UDim2.fromOffset(PAD, 108), Size = UDim2.new(1, -PAD * 2, 0, 30) })
		local _, renderMode = Segmented.build(modeHolder, { "Toggle", "Hold" }, maid, function(mode)
			owner:SetKeybind(owner.BoundKey, mode)
		end)
		Util.text(panel, "Press ESC to clear the assigned key.", "secondary", "text_muted", {
			Position = UDim2.fromOffset(PAD, 146),
			Size = UDim2.new(1, -PAD * 2, 0, 30),
			AutomaticSize = Enum.AutomaticSize.None,
			TextWrapped = true,
			TextYAlignment = Enum.TextYAlignment.Top,
		})

		local function refresh()
			if owner.Capturing then
				fieldLabel.Text = "Press any key..."
				Theme.bind(fieldLabel, "TextColor3", "text_strong")
				Theme.bind(fieldStroke, "Color", "primary_border")
			else
				local key = owner.BoundKey
				fieldLabel.Text = key and KeyInput.text(key) or "Click to set a key"
				Theme.bind(fieldLabel, "TextColor3", key and "text" or "text_muted")
				Theme.bind(fieldStroke, "Color", "button_border")
			end
			renderMode(owner.KeyMode)
		end
		h.refresh = refresh
		if extra then
			Util.new("Frame", {
				Size = UDim2.new(1, 0, 0, 1),
				Position = UDim2.fromOffset(0, HEIGHT - 4),
				Theme = { BackgroundColor3 = "border" },
				Parent = panel,
			})
			local holder = Util.frame(panel, { Position = UDim2.fromOffset(0, HEIGHT), Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y })
			extra.Parent = holder
			local function fit()
				if extra.Parent == holder and extra.AbsoluteSize.Y > 0 then
					h.Resize(HEIGHT + extra.AbsoluteSize.Y + 8)
				end
			end
			maid:Connect(extra:GetPropertyChangedSignal("AbsoluteSize"), fit)
			task.defer(fit)
			maid:Give(function()
				extra.Parent = nil
			end)
		end

		maid:Connect(field.Activated, function()
			if KeyInput.Swallowing then
				return
			end
			if owner.Capturing then
				KeyInput.cancel(owner)
				return
			end
			owner.Capturing = true
			KeyInput.capture(owner, true, function(result)
				owner.Capturing = false
				if result == false then
					owner:SetKeybind(nil)
				elseif result then
					owner:SetKeybind(result)
				end
				if field.Parent then
					refresh()
				end
			end)
			refresh()
		end)
		refresh()
	end, function()
		KeyInput.cancel(owner)
		owner.Capturing = false
		if owner._OnMenuState then
			owner:_OnMenuState(false)
		end
	end)
	if handle and owner._OnMenuState then
		owner:_OnMenuState(true)
	end
	return handle
end

function KeybindPopup.Toggle(owner, anchor)
	if isOpenFor(owner) then
		KeybindPopup.Close()
	else
		KeybindPopup.Open(owner, anchor)
	end
end

return KeybindPopup
end

__modules["Link/Core"] = function(...)
local import = ...
local Env = import("Env")
local Util = import("Util")
local State = import("State")
local Perf = import("Perf")
local Protocol = import("Link/Protocol")
local Transports = import("Link/Transports")

local Link = {
	Config = {
		Token = "",
		Port = 47890,
		Transports = { "WebSocket", "HTTP", "File" },
		FileFolder = "arawad_link",
		ScriptName = "ArawadUI",
		ScriptVersion = "1.0",
		HeartbeatSec = 15,
	},
	AutoStatus = true,
	RatePerSecond = 20,
	QueueCap = 200,
	FullEverySec = 300,
}

local StateChanged = Util.signal()
local Activity = Util.signal()
local ConfigChanged = Util.signal()
local StatusChanged = Util.signal()

local S = {
	state = "Disconnected",
	transport = nil,
	error = nil,
	running = false,
	session = 0,
	conn = nil,
	heartbeatSec = 15,
	hbDue = 0,
	needHello = false,
	needFull = false,
	needStatus = false,
	needHb = false,
	delta = { upsert = {}, remove = {}, currencies = false, any = false },
	others = {},
	status = { state = "", text = "", color = "", progress = nil },
	fields = {},
	currencies = {},
	categories = {},
	items = {},
	order = {},
	commands = {},
	provider = nil,
	watchThread = nil,
	lastFull = 0,
	tokens = 20,
	refill = os.clock(),
	sentTimes = {},
	lastReply = nil,
	gameName = nil,
	fileDirty = true,
	leaveConn = nil,
}

local function notify(text, kind)
	local lib = State.Library
	if lib and lib.Notify then
		pcall(lib.Notify, lib, { Title = "Arawad Link", Text = text, Type = kind or "warning" })
	end
end

local function setState(state, transport, err)
	local changed = S.state ~= state or S.transport ~= transport or S.error ~= err
	S.state = state
	S.transport = transport
	S.error = err
	if changed then
		StateChanged:Fire(state, err)
		Activity:Fire("state", state .. (transport and (" via " .. transport) or "") .. (err and (": " .. err) or ""), 0)
	end
end

local function userId()
	local lp = Env.localPlayer()
	return lp and lp.UserId or 0
end

local function markResync()
	S.needHello = false
	S.needFull = true
	S.needStatus = true
	S.needHb = true
	S.fileDirty = true
end

local function pushOther(msg)
	table.insert(S.others, msg)
	while #S.others > Link.QueueCap do
		table.remove(S.others, 1)
	end
	S.fileDirty = true
end

local function orderedItems()
	local out = {}
	for _, id in ipairs(S.order) do
		local it = S.items[id]
		if it then
			table.insert(out, it)
		end
	end
	return out
end

local function currencyList()
	local out = {}
	for _, c in ipairs(S.currencies) do
		table.insert(out, c)
	end
	return out
end

local function gameName()
	if S.gameName then
		return S.gameName
	end
	local ok, info = pcall(function()
		return Env.MarketplaceService:GetProductInfo(game.PlaceId)
	end)
	S.gameName = ok and type(info) == "table" and Protocol.str(info.Name, Protocol.MaxName) or ""
	return S.gameName
end

local function helloMsg()
	local lp = Env.localPlayer()
	return Protocol.envelope("hello", {
		token = Link.Config.Token,
		username = Protocol.str(lp and lp.Name or "", Protocol.MaxName),
		displayName = Protocol.str(lp and lp.DisplayName or "", Protocol.MaxName),
		placeId = game.PlaceId,
		jobId = Protocol.str(game.JobId, Protocol.MaxName),
		game = gameName(),
		script = { name = Protocol.str(Link.Config.ScriptName, Protocol.MaxName), version = Protocol.str(Link.Config.ScriptVersion, 40) },
	}, userId())
end

local function statusMsg()
	local fields = {}
	for _, f in ipairs(S.fields) do
		table.insert(fields, f)
	end
	local body = {
		state = Protocol.str(S.status.state, 40),
		text = Protocol.str(S.status.text, Protocol.MaxText),
		color = Protocol.color(S.status.color),
		fields = fields,
	}
	if S.status.progress ~= nil then
		body.progress = math.clamp(Protocol.num(S.status.progress), 0, 1)
	end
	return Protocol.envelope("status", body, userId())
end

local function hbMsg()
	return Protocol.envelope("hb", {
		fps = Perf.fps(),
		memMb = Perf.memory(),
		ping = Perf.ping(),
		state = Protocol.str(S.status.state, 40),
		text = Protocol.str(S.status.text, Protocol.MaxText),
	}, userId())
end

local function fullMsgs()
	return Protocol.splitFull({
		categories = S.categories,
		currencies = currencyList(),
		items = orderedItems(),
	}, userId())
end

local function deltaMsg()
	local d = S.delta
	local upsert, remove = {}, {}
	for id in pairs(d.upsert) do
		if S.items[id] then
			table.insert(upsert, S.items[id])
		end
	end
	for id in pairs(d.remove) do
		table.insert(remove, id)
	end
	local body = { mode = "delta", upsert = upsert, remove = remove }
	if d.currencies then
		body.currencies = currencyList()
	end
	return Protocol.envelope("inventory", body, userId())
end

local function clearDelta()
	S.delta = { upsert = {}, remove = {}, currencies = false, any = false }
end

local function takeTokens()
	local now = os.clock()
	S.tokens = math.min(Link.RatePerSecond, S.tokens + (now - S.refill) * Link.RatePerSecond)
	S.refill = now
	return math.floor(S.tokens)
end

local function spend(n)
	S.tokens = math.max(0, S.tokens - n)
end

local function nextBatch(max)
	local out = {}
	if max <= 0 then
		return out
	end
	if S.needHello then
		table.insert(out, helloMsg())
		S.needHello = false
	end
	if #out < max and S.needFull then
		for _, m in ipairs(fullMsgs()) do
			table.insert(out, m)
		end
		S.needFull = false
		clearDelta()
		S.lastFull = os.clock()
	end
	if #out < max and S.delta.any then
		table.insert(out, deltaMsg())
		clearDelta()
	end
	if #out < max and S.needStatus then
		table.insert(out, statusMsg())
		S.needStatus = false
	end
	while #out < max and #S.others > 0 do
		table.insert(out, table.remove(S.others, 1))
	end
	if #out < max and S.needHb then
		table.insert(out, hbMsg())
		S.needHb = false
	end
	return out
end

local function recordSent(msg, size)
	table.insert(S.sentTimes, os.clock())
	while #S.sentTimes > 0 and os.clock() - S.sentTimes[1] > 60 do
		table.remove(S.sentTimes, 1)
	end
	Activity:Fire("out", msg.type, size)
end

local function ack(id, ok, err)
	pushOther(Protocol.envelope("ack", { id = Protocol.str(id, 40), ok = ok == true, error = err and Protocol.str(err, Protocol.MaxText) or "" }, userId()))
end

local function applyProvider(res)
	if type(res) ~= "table" then
		return false
	end
	local items = Protocol.items(res.Items or res.items or {})
	S.items, S.order = {}, {}
	for _, it in ipairs(items) do
		S.items[it.id] = it
		table.insert(S.order, it.id)
	end
	if res.Categories or res.categories then
		S.categories = Protocol.categories(res.Categories or res.categories)
	end
	if res.Currencies or res.currencies then
		S.currencies = {}
		for _, c in ipairs(res.Currencies or res.currencies) do
			if type(c) == "table" then
				local cur = Protocol.currency(c.id or c.Id, c.name or c.Name, c.amount or c.Amount, c)
				if cur.id ~= "" then
					table.insert(S.currencies, cur)
				end
			end
		end
	end
	return true
end

local function callProvider()
	if not S.provider then
		return nil
	end
	local ok, res = Util.safe("Inventory provider", S.provider)
	if ok then
		return res
	end
	return nil
end

local function handleCommand(cmd)
	local id = cmd.id
	local name = tostring(cmd.name or "")
	Activity:Fire("in", "cmd " .. name, 0)
	if name == "ping" then
		ack(id, true)
	elseif name == "refresh_inventory" then
		local res = callProvider()
		if res then
			applyProvider(res)
		end
		S.needFull = true
		ack(id, true)
	else
		local fn = S.commands[name] or S.commands.custom
		if fn then
			local ok, err = Util.safe("Command " .. name, fn, cmd.args or {}, name)
			ack(id, ok, ok and nil or tostring(err))
		else
			ack(id, false, "no handler for " .. name)
		end
	end
end

local function onServerMessage(data, welcomed)
	if type(data) ~= "table" then
		return
	end
	S.lastReply = os.time()
	if data.type == "welcome" then
		local hb = tonumber(data.heartbeatSec)
		if hb then
			S.heartbeatSec = math.clamp(hb, 5, 120)
		end
		if welcomed then
			welcomed()
		end
	elseif data.type == "cmd" then
		task.spawn(handleCommand, data)
	end
	Activity:Fire("in", tostring(data.type or "?"), 0)
end

local function heartbeatTick()
	if os.clock() >= S.hbDue then
		S.needHb = true
		S.hbDue = os.clock() + S.heartbeatSec
		S.fileDirty = true
	end
	if os.clock() - S.lastFull >= Link.FullEverySec and S.provider then
		local res = callProvider()
		if res then
			applyProvider(res)
		end
		S.needFull = true
	end
end

local function alive(session)
	return S.running and S.session == session and not State.Destroyed
end

local function badToken(port)
	if not Env.request then
		return false
	end
	local code = Transports.post(port, Link.Config.Token, "[]")
	return code == 401
end

local function runWebSocket(session, port)
	local welcomed, closed = false, false
	local closeCode, closeReason = nil, nil
	local conn = Transports.websocket(port, {
		message = function(text)
			onServerMessage(Util.unjson(text), function()
				welcomed = true
			end)
		end,
		close = function(code, reason)
			closed = true
			closeCode = code
			closeReason = reason and tostring(reason) or nil
		end,
	})
	if not conn then
		return "unavailable"
	end
	S.conn = conn
	local hello = Protocol.encode(helloMsg())
	if not hello or not conn.send(hello) then
		conn.close()
		return "unavailable"
	end
	recordSent({ type = "hello" }, #hello)
	local deadline = os.clock() + 5
	while not welcomed and not closed and os.clock() < deadline and alive(session) do
		task.wait(0.05)
	end
	if not welcomed then
		conn.close()
		S.conn = nil
		if closeCode == 4401 or badToken(port) then
			return "stop", "Bad token: copy the token from Arawad, Developer, Script Link"
		end
		if closeCode == 4409 then
			return "stop", "Another client took over this account"
		end
		return "unavailable"
	end
	markResync()
	S.hbDue = 0
	setState("Linked", "WebSocket", nil)
	while alive(session) and not closed and conn.open do
		heartbeatTick()
		local batch = nextBatch(takeTokens())
		for _, msg in ipairs(batch) do
			local text, err = Protocol.encode(msg)
			if text then
				if not conn.send(text) then
					break
				end
				spend(1)
				recordSent(msg, #text)
			else
				Activity:Fire("error", tostring(err), 0)
			end
		end
		task.wait(0.05)
	end
	conn.close()
	S.conn = nil
	if not alive(session) then
		return "stop"
	end
	if closeCode == 4401 then
		return "stop", "Bad token: the token was changed in Arawad"
	end
	if closeCode == 4409 or (closeReason and string.find(string.lower(closeReason), "replaced", 1, true)) then
		return "stop", "Another client took over this account"
	end
	return "reset"
end

local function runHttp(session, port)
	local hello = Protocol.encode({ helloMsg() })
	local code, data = Transports.post(port, Link.Config.Token, hello)
	if code == 401 then
		return "stop", "Bad token: copy the token from Arawad, Developer, Script Link"
	end
	if code ~= 200 then
		return "unavailable"
	end
	recordSent({ type = "hello" }, #hello)
	S.lastReply = os.time()
	if type(data) == "table" and type(data.commands) == "table" then
		for _, cmd in ipairs(data.commands) do
			task.spawn(handleCommand, cmd)
		end
	end
	markResync()
	S.hbDue = 0
	setState("Linked", "HTTP", nil)
	while alive(session) do
		heartbeatTick()
		local batch = nextBatch(takeTokens())
		local bodies, current, currentSize = {}, {}, 2
		for _, msg in ipairs(batch) do
			local text, err = Protocol.encode(msg)
			if not text then
				Activity:Fire("error", tostring(err), 0)
			else
				if #current > 0 and currentSize + #text + 1 > Protocol.SplitBytes then
					table.insert(bodies, { parts = current, size = currentSize })
					current, currentSize = {}, 2
				end
				table.insert(current, { msg = msg, text = text })
				currentSize = currentSize + #text + 1
			end
		end
		if #current > 0 then
			table.insert(bodies, { parts = current, size = currentSize })
		end
		for _, body in ipairs(bodies) do
			local texts = {}
			for i, part in ipairs(body.parts) do
				texts[i] = part.text
			end
			local payload = "[" .. table.concat(texts, ",") .. "]"
			local c, d = Transports.post(port, Link.Config.Token, payload)
			if c == 401 then
				return "stop", "Bad token: the token was changed in Arawad"
			end
			if c ~= 200 then
				return "reset"
			end
			spend(#body.parts)
			S.lastReply = os.time()
			for _, part in ipairs(body.parts) do
				recordSent(part.msg, #part.text)
			end
			if type(d) == "table" and type(d.commands) == "table" then
				for _, cmd in ipairs(d.commands) do
					task.spawn(handleCommand, cmd)
				end
			end
		end
		task.wait(1)
	end
	return "stop"
end

local function preferredBefore(name)
	for _, t in ipairs(Link.Config.Transports) do
		if t == name then
			return false
		end
		if (t == "WebSocket" and Env.wsConnect) or (t == "HTTP" and Env.request) then
			return true
		end
	end
	return false
end

local function runFile(session, port)
	if not Env.writefile then
		return "unavailable"
	end
	markResync()
	S.hbDue = 0
	setState("Linked", "File", nil)
	local lastWrite = 0
	local lastProbe = os.clock()
	while alive(session) do
		heartbeatTick()
		if S.fileDirty and os.clock() - lastWrite >= 2 then
			lastWrite = os.clock()
			S.fileDirty = false
			local messages = { helloMsg(), statusMsg(), hbMsg() }
			for _, m in ipairs(fullMsgs()) do
				table.insert(messages, m)
			end
			S.others = {}
			S.needFull, S.needStatus, S.needHb = false, false, false
			clearDelta()
			local text = Util.json({ messages = messages })
			if text then
				local ok, err = Transports.writeFile(Link.Config.FileFolder, userId(), text)
				if ok then
					recordSent({ type = "file" }, #text)
				else
					Activity:Fire("error", tostring(err), 0)
				end
			end
		end
		if os.clock() - lastProbe > 30 and preferredBefore("File") then
			lastProbe = os.clock()
			if Transports.ping(port) == true then
				return "reset"
			end
		end
		task.wait(0.5)
	end
	return "stop"
end

local function connectOnce(session)
	local port = tonumber(Link.Config.Port) or 47890
	local pingOk, pingErr = Transports.ping(port)
	for _, name in ipairs(Link.Config.Transports) do
		if not alive(session) then
			return "stop"
		end
		local result, reason = "unavailable", nil
		if name == "WebSocket" and Env.wsConnect and pingOk ~= false then
			result, reason = runWebSocket(session, port)
		elseif name == "HTTP" and Env.request and pingOk == true then
			result, reason = runHttp(session, port)
		elseif name == "File" and Env.writefile then
			result, reason = runFile(session, port)
		end
		if result ~= "unavailable" then
			return result, reason
		end
	end
	return "retry", pingErr or "no transport could reach Arawad"
end

local function runner(session)
	local backoff = 1
	while alive(session) do
		setState("Connecting", nil, S.error)
		local result, reason = connectOnce(session)
		if not alive(session) then
			break
		end
		if result == "stop" then
			S.running = false
			setState("Error", nil, reason or "stopped")
			notify(reason or "Link stopped", "error")
			break
		end
		if result == "reset" then
			backoff = 1
		end
		setState("Connecting", nil, reason or "reconnecting")
		local waitUntil = os.clock() + backoff
		while alive(session) and os.clock() < waitUntil do
			task.wait(0.25)
		end
		backoff = math.min(backoff * 2, 30)
	end
end

function Link:Configure(cfg)
	if type(cfg) ~= "table" then
		return self
	end
	local c = self.Config
	if cfg.Token ~= nil then
		c.Token = Protocol.str(cfg.Token, 128)
	end
	if cfg.Port ~= nil then
		local p = tonumber(cfg.Port)
		if p and p >= 1 and p <= 65535 then
			c.Port = math.floor(p)
		end
	end
	if type(cfg.Transports) == "table" then
		local list = {}
		for _, t in ipairs(cfg.Transports) do
			if t == "WebSocket" or t == "HTTP" or t == "File" then
				table.insert(list, t)
			end
		end
		c.Transports = list
	end
	if cfg.FileFolder ~= nil then
		c.FileFolder = tostring(cfg.FileFolder)
	end
	if cfg.ScriptName ~= nil then
		c.ScriptName = tostring(cfg.ScriptName)
	end
	if cfg.ScriptVersion ~= nil then
		c.ScriptVersion = tostring(cfg.ScriptVersion)
	end
	if cfg.HeartbeatSec ~= nil then
		c.HeartbeatSec = math.clamp(tonumber(cfg.HeartbeatSec) or 15, 5, 120)
		S.heartbeatSec = c.HeartbeatSec
	end
	if cfg.AutoStatus ~= nil then
		self.AutoStatus = cfg.AutoStatus == true
	end
	ConfigChanged:Fire(c)
	return self
end

function Link:OnConfigChanged(fn)
	return ConfigChanged:Connect(fn)
end

function Link:Start()
	if S.running then
		return true
	end
	if self.Config.Token == "" then
		setState("Error", nil, "No token set")
		notify("Set the Arawad token first (Developer, Script Link, Copy).", "warning")
		warn("[ArawadUI] Arawad Link: no token set")
		return false
	end
	if #self.Config.Transports == 0 then
		setState("Error", nil, "No transport enabled")
		notify("Enable at least one transport.", "warning")
		return false
	end
	Perf.start()
	S.running = true
	S.session = S.session + 1
	S.heartbeatSec = self.Config.HeartbeatSec
	S.error = nil
	local session = S.session
	if not S.leaveConn and Env.Players then
		local ok, c = pcall(function()
			return Env.Players.PlayerRemoving:Connect(function(p)
				if p == Env.localPlayer() then
					Link:Stop("left")
				end
			end)
		end)
		if ok then
			S.leaveConn = c
		end
	end
	task.spawn(runner, session)
	return true
end

function Link:Stop(reason)
	local wasRunning = S.running
	S.running = false
	S.session = S.session + 1
	local conn = S.conn
	S.conn = nil
	if wasRunning then
		local bye = Protocol.encode(Protocol.envelope("bye", { reason = Protocol.str(reason or "stopped", Protocol.MaxText) }, userId()))
		local transport = S.transport
		local port = self.Config.Port
		local token = self.Config.Token
		task.spawn(function()
			if bye and transport == "WebSocket" and conn and conn.open then
				conn.send(bye)
			elseif bye and transport == "HTTP" then
				Transports.post(port, token, bye)
			end
			if conn then
				conn.close()
			end
		end)
	elseif conn then
		conn.close()
	end
	setState("Disconnected", nil, nil)
	return self
end

function Link:Restart()
	self:Stop("restart")
	return self:Start()
end

function Link:Destroy()
	self:Stop("unload")
	if S.watchThread then
		pcall(task.cancel, S.watchThread)
		S.watchThread = nil
	end
	if S.leaveConn then
		S.leaveConn:Disconnect()
		S.leaveConn = nil
	end
end

function Link:IsConnected()
	return S.state == "Linked"
end

function Link:GetState()
	return S.state
end

function Link:GetError()
	return S.error
end

function Link:GetTransport()
	return S.transport
end

function Link:GetStatus()
	return { State = S.status.state, Text = S.status.text, Color = S.status.color, Progress = S.status.progress }
end

function Link:OnStatusChanged(fn)
	return StatusChanged:Connect(fn)
end

function Link:GetStats()
	return {
		State = S.state,
		Transport = S.transport,
		Error = S.error,
		PerMinute = #S.sentTimes,
		LastReply = S.lastReply,
		Heartbeat = S.heartbeatSec,
	}
end

function Link:OnState(fn)
	local handle = StateChanged:Connect(fn)
	Util.safe("Link state", fn, S.state, S.error)
	return handle
end

function Link:OnActivity(fn)
	return Activity:Connect(fn)
end

function Link:Ping()
	return Transports.ping(tonumber(self.Config.Port) or 47890)
end

function Link:TestConnection()
	local port = tonumber(self.Config.Port) or 47890
	local ok, info = Transports.ping(port)
	if ok ~= true then
		return false, tostring(info)
	end
	if self.Config.Token == "" then
		return false, "Arawad found on port " .. port .. ", but no token is set"
	end
	local text = Protocol.encode({ helloMsg() })
	local code = Transports.post(port, self.Config.Token, text)
	if code == 401 then
		return false, "Arawad rejected the token"
	end
	if code == 404 then
		return true, "Arawad found, HTTP transport is off in Arawad (WebSocket may still work)"
	end
	if code ~= 200 then
		return false, "hello failed with HTTP " .. tostring(code)
	end
	return true, "Arawad found on port " .. port .. " and the token works"
end

function Link:SetStatus(opts)
	if type(opts) ~= "table" then
		return self
	end
	if opts.State ~= nil then
		S.status.state = opts.State
	end
	if opts.Text ~= nil then
		S.status.text = opts.Text
	end
	if opts.Color ~= nil then
		S.status.color = opts.Color
	end
	if opts.Progress ~= nil then
		S.status.progress = opts.Progress
	end
	if opts.Progress == false then
		S.status.progress = nil
	end
	if type(opts.Fields) == "table" then
		S.fields = {}
		for _, f in ipairs(opts.Fields) do
			local clean = Protocol.field(f)
			if clean and #S.fields < 24 then
				table.insert(S.fields, clean)
			end
		end
	end
	S.needStatus = true
	S.fileDirty = true
	StatusChanged:Fire(Link:GetStatus())
	return self
end

function Link:SetField(label, value, color, icon)
	local clean = Protocol.field({ label = label, value = value, color = color, icon = icon })
	for i, f in ipairs(S.fields) do
		if f.label == clean.label then
			S.fields[i] = clean
			S.needStatus = true
			S.fileDirty = true
			return self
		end
	end
	if #S.fields < 24 then
		table.insert(S.fields, clean)
	end
	S.needStatus = true
	S.fileDirty = true
	return self
end

function Link:RemoveField(label)
	local key = Protocol.str(label, Protocol.MaxName)
	for i, f in ipairs(S.fields) do
		if f.label == key then
			table.remove(S.fields, i)
			break
		end
	end
	S.needStatus = true
	S.fileDirty = true
	return self
end

function Link:SetCurrency(id, name, amount, extra)
	local cur = Protocol.currency(id, name, amount, extra)
	if cur.id == "" then
		return self
	end
	for i, c in ipairs(S.currencies) do
		if c.id == cur.id then
			if c.amount == cur.amount and c.name == cur.name then
				return self
			end
			S.currencies[i] = cur
			S.delta.currencies = true
			S.delta.any = true
			S.fileDirty = true
			return self
		end
	end
	table.insert(S.currencies, cur)
	S.delta.currencies = true
	S.delta.any = true
	S.fileDirty = true
	return self
end

function Link:SetInventory(items, opts)
	opts = opts or {}
	applyProvider({ Items = items, Categories = opts.Categories, Currencies = opts.Currencies })
	S.needFull = true
	S.fileDirty = true
	return self
end

function Link:UpsertItems(items)
	for _, it in ipairs(Protocol.items(items)) do
		if not S.items[it.id] then
			table.insert(S.order, it.id)
		end
		S.items[it.id] = it
		S.delta.upsert[it.id] = true
		S.delta.remove[it.id] = nil
		S.delta.any = true
	end
	S.fileDirty = true
	return self
end

function Link:RemoveItems(ids)
	for _, raw in ipairs(type(ids) == "table" and ids or { ids }) do
		local id = Protocol.str(raw, Protocol.MaxName)
		if S.items[id] then
			S.items[id] = nil
			for i, x in ipairs(S.order) do
				if x == id then
					table.remove(S.order, i)
					break
				end
			end
			S.delta.remove[id] = true
			S.delta.upsert[id] = nil
			S.delta.any = true
		end
	end
	S.fileDirty = true
	return self
end

function Link:SetInventoryProvider(fn)
	S.provider = type(fn) == "function" and fn or nil
	return self
end

function Link:RefreshInventory()
	local res = callProvider()
	if res then
		applyProvider(res)
	end
	S.needFull = true
	S.fileDirty = true
	return self
end

local function same(a, b)
	return Util.json(a) == Util.json(b)
end

function Link:WatchInventory(intervalSec)
	if S.watchThread then
		pcall(task.cancel, S.watchThread)
		S.watchThread = nil
	end
	local interval = math.max(tonumber(intervalSec) or 5, 1)
	S.watchThread = task.spawn(function()
		local res = callProvider()
		if res then
			applyProvider(res)
			S.needFull = true
		end
		while not State.Destroyed do
			task.wait(interval)
			local fresh = callProvider()
			if type(fresh) == "table" then
				local items = Protocol.items(fresh.Items or fresh.items or {})
				local seen = {}
				local changed = {}
				for _, it in ipairs(items) do
					seen[it.id] = true
					if not S.items[it.id] or not same(S.items[it.id], it) then
						table.insert(changed, it)
					end
				end
				local removed = {}
				for id in pairs(S.items) do
					if not seen[id] then
						table.insert(removed, id)
					end
				end
				if #changed > 0 then
					Link:UpsertItems(changed)
				end
				if #removed > 0 then
					Link:RemoveItems(removed)
				end
				local cats = fresh.Categories or fresh.categories
				if cats and not same(Protocol.categories(cats), S.categories) then
					S.categories = Protocol.categories(cats)
					S.needFull = true
				end
				for _, c in ipairs(fresh.Currencies or fresh.currencies or {}) do
					if type(c) == "table" then
						Link:SetCurrency(c.id or c.Id, c.name or c.Name, c.amount or c.Amount, c)
					end
				end
				if os.clock() - S.lastFull >= Link.FullEverySec then
					S.needFull = true
				end
			end
		end
	end)
	return self
end

function Link:Event(name, text, opts)
	opts = opts or {}
	local data = {}
	if type(opts.Data) == "table" then
		data = Protocol.meta(opts.Data)
	end
	pushOther(Protocol.envelope("event", {
		name = Protocol.str(name, Protocol.MaxName),
		text = Protocol.str(text, Protocol.MaxText),
		color = Protocol.color(opts.Color),
		notify = opts.Notify == true,
		data = data,
	}, userId()))
	return self
end

function Link:Log(level, text)
	pushOther(Protocol.envelope("log", { level = Protocol.str(level or "info", 10), text = Protocol.str(text, Protocol.MaxText) }, userId()))
	return self
end

function Link:OnCommand(name, fn)
	if type(name) == "string" and type(fn) == "function" then
		S.commands[name] = fn
	end
	return self
end

function Link:SetHeartbeatInterval(sec)
	S.heartbeatSec = math.clamp(tonumber(sec) or 15, 5, 120)
	self.Config.HeartbeatSec = S.heartbeatSec
	return self
end

return Link
end

__modules["Link/Protocol"] = function(...)
local import = ...
local Env = import("Env")
local Util = import("Util")

local Protocol = {
	Version = 1,
	MaxName = 100,
	MaxText = 300,
	MaxBytes = 1024 * 1024,
	SplitBytes = 900 * 1024,
}

local NAMED = { gray = true, grey = true, green = true, blue = true, purple = true, amber = true, red = true, cyan = true, pink = true }

function Protocol.str(v, max)
	if v == nil then
		return ""
	end
	local s = tostring(v)
	s = string.gsub(s, "%c", "")
	s = string.gsub(s, "^%s+", "")
	s = string.gsub(s, "%s+$", "")
	return Util.utf8sub(s, max or Protocol.MaxText)
end

function Protocol.num(v)
	local n = tonumber(v)
	if n == nil or n ~= n or n == math.huge or n == -math.huge then
		return 0
	end
	return n
end

function Protocol.int(v, default)
	local n = tonumber(v)
	if n == nil or n ~= n or n == math.huge or n == -math.huge then
		return default or 0
	end
	return math.floor(n + 0.5)
end

function Protocol.color(c)
	if typeof(c) == "Color3" then
		return "#" .. string.upper(c:ToHex())
	end
	if type(c) ~= "string" then
		return ""
	end
	local lower = string.lower(c)
	if NAMED[lower] then
		return lower
	end
	if string.match(c, "^#%x%x%x%x%x%x$") then
		return string.upper(c)
	end
	return ""
end

function Protocol.meta(m)
	local out = {}
	if type(m) ~= "table" then
		return out
	end
	local n = 0
	for k, v in pairs(m) do
		if n >= 32 then
			break
		end
		local key = Protocol.str(k, Protocol.MaxName)
		if key ~= "" then
			if type(v) == "number" then
				out[key] = Protocol.num(v)
				n = n + 1
			elseif type(v) == "string" or type(v) == "boolean" then
				out[key] = Protocol.str(v, Protocol.MaxText)
				n = n + 1
			end
		end
	end
	return out
end

function Protocol.item(it)
	if type(it) ~= "table" then
		return nil
	end
	local id = Protocol.str(it.id or it.Id or it.ID, Protocol.MaxName)
	if id == "" then
		return nil
	end
	local out = {
		id = id,
		name = Protocol.str(it.name or it.Name or id, Protocol.MaxName),
		count = Protocol.int(it.count or it.Count, 1),
	}
	local category = it.category or it.Category
	if category ~= nil then
		out.category = Protocol.str(category, Protocol.MaxName)
	end
	local rarity = it.rarity or it.Rarity
	if rarity ~= nil then
		out.rarity = Protocol.str(rarity, 40)
	end
	local asset = it.assetId or it.AssetId
	if tonumber(asset) and tonumber(asset) > 0 then
		out.assetId = Protocol.int(asset)
	end
	local icon = it.iconUrl or it.IconUrl
	if type(icon) == "string" and string.find(string.lower(icon), "^https://") then
		out.iconUrl = Protocol.str(icon, Protocol.MaxText)
	end
	local color = it.color or it.Color
	if color ~= nil then
		local c = Protocol.color(color)
		if c ~= "" then
			out.color = c
		end
	end
	local meta = it.meta or it.Meta
	if type(meta) == "table" then
		out.meta = Protocol.meta(meta)
	end
	return out
end

function Protocol.items(list)
	local out = {}
	local seen = {}
	if type(list) ~= "table" then
		return out
	end
	for _, it in ipairs(list) do
		local clean = Protocol.item(it)
		if clean and not seen[clean.id] then
			seen[clean.id] = true
			table.insert(out, clean)
		end
	end
	return out
end

function Protocol.currency(id, name, amount, extra)
	local out = {
		id = Protocol.str(id, Protocol.MaxName),
		name = Protocol.str(name or id, Protocol.MaxName),
		amount = Protocol.num(amount),
	}
	if type(extra) == "table" then
		local asset = tonumber(extra.assetId or extra.AssetId)
		if asset and asset > 0 then
			out.assetId = Protocol.int(asset)
		end
		local icon = extra.iconUrl or extra.IconUrl
		if type(icon) == "string" and string.find(string.lower(icon), "^https://") then
			out.iconUrl = Protocol.str(icon, Protocol.MaxText)
		end
	end
	return out
end

function Protocol.category(c)
	if type(c) == "string" then
		return { id = Protocol.str(c, Protocol.MaxName), name = Protocol.str(c, Protocol.MaxName) }
	end
	if type(c) ~= "table" then
		return nil
	end
	local id = Protocol.str(c.id or c.Id, Protocol.MaxName)
	if id == "" then
		return nil
	end
	return { id = id, name = Protocol.str(c.name or c.Name or id, Protocol.MaxName) }
end

function Protocol.categories(list)
	local out = {}
	for _, c in ipairs(type(list) == "table" and list or {}) do
		local clean = Protocol.category(c)
		if clean then
			table.insert(out, clean)
		end
	end
	return out
end

function Protocol.field(f)
	if type(f) ~= "table" then
		return nil
	end
	return {
		label = Protocol.str(f.label or f.Label, Protocol.MaxName),
		value = Protocol.str(f.value or f.Value, Protocol.MaxName),
		color = Protocol.color(f.color or f.Color),
		icon = Protocol.str(f.icon or f.Icon, 40),
	}
end

function Protocol.envelope(kind, fields, userId)
	local msg = {
		v = Protocol.Version,
		type = kind,
		userId = userId,
		t = Env.now(),
	}
	if type(fields) == "table" then
		for k, v in pairs(fields) do
			msg[k] = v
		end
	end
	return msg
end

function Protocol.encode(msg)
	local text, err = Util.json(msg)
	if not text then
		return nil, "JSON encode failed: " .. tostring(err)
	end
	if #text > Protocol.MaxBytes then
		return nil, "message larger than 1 MB"
	end
	return text
end

function Protocol.splitFull(fields, userId)
	local items = fields.items or {}
	local base = {}
	for k, v in pairs(fields) do
		if k ~= "items" then
			base[k] = v
		end
	end
	base.mode = "full"
	base.items = items
	local whole = Util.json(Protocol.envelope("inventory", base, userId))
	if whole and #whole <= Protocol.SplitBytes then
		return { Protocol.envelope("inventory", base, userId) }
	end
	local out = {}
	local chunk, size = {}, 0
	local first = true
	local function flush()
		if #chunk == 0 and not first then
			return
		end
		if first then
			local f = {}
			for k, v in pairs(base) do
				f[k] = v
			end
			f.items = chunk
			table.insert(out, Protocol.envelope("inventory", f, userId))
			first = false
		else
			table.insert(out, Protocol.envelope("inventory", { mode = "delta", upsert = chunk }, userId))
		end
		chunk, size = {}, 0
	end
	for _, it in ipairs(items) do
		local s = Util.json(it)
		local n = s and #s or 0
		if size + n > Protocol.SplitBytes - 4096 and #chunk > 0 then
			flush()
		end
		table.insert(chunk, it)
		size = size + n + 1
	end
	flush()
	return out
end

return Protocol
end

__modules["Link/Transports"] = function(...)
local import = ...
local Env = import("Env")
local Util = import("Util")

local Transports = {}

function Transports.ping(port)
	if not Env.request then
		return nil, "no request function"
	end
	local res, err = Env.httpRequest({ Url = "http://127.0.0.1:" .. tostring(port) .. "/api/ping", Method = "GET" })
	if not res then
		return false, err
	end
	if tonumber(res.StatusCode) ~= 200 then
		return false, "ping returned HTTP " .. tostring(res.StatusCode)
	end
	local data = Util.unjson(res.Body)
	if type(data) == "table" and data.ok == true and data.app == "arawad" then
		return true, data
	end
	return false, "port " .. tostring(port) .. " is not Arawad"
end

function Transports.post(port, token, body)
	if not Env.request then
		return nil, "no request function"
	end
	local res, err = Env.httpRequest({
		Url = "http://127.0.0.1:" .. tostring(port) .. "/api/message",
		Method = "POST",
		Headers = { ["Content-Type"] = "application/json", ["X-Arawad-Token"] = token },
		Body = body,
	})
	if not res then
		return nil, err
	end
	local code = tonumber(res.StatusCode) or 0
	return code, Util.unjson(res.Body)
end

function Transports.websocket(port, handlers)
	if not Env.wsConnect then
		return nil, "WebSocket is not available"
	end
	local ok, ws = pcall(Env.wsConnect, "ws://127.0.0.1:" .. tostring(port) .. "/ws")
	if not ok or not ws then
		return nil, "WebSocket connect failed: " .. tostring(ws)
	end
	local conn = { socket = ws, open = true, connections = {} }
	local function hook(signalName, fn)
		local signal = ws[signalName]
		if signal == nil then
			return
		end
		local hooked, c = pcall(function()
			return signal:Connect(fn)
		end)
		if hooked and c then
			table.insert(conn.connections, c)
		end
	end
	hook("OnMessage", function(msg)
		Util.safe("Link", handlers.message, tostring(msg))
	end)
	hook("OnClose", function(code, reason)
		if conn.open then
			conn.open = false
			Util.safe("Link", handlers.close, tonumber(code), reason)
		end
	end)
	function conn.send(text)
		if not conn.open then
			return false
		end
		local sent, err = pcall(function()
			ws:Send(text)
		end)
		if not sent then
			conn.open = false
			Util.safe("Link", handlers.close, nil, tostring(err))
		end
		return sent
	end
	function conn.close()
		conn.open = false
		for _, c in ipairs(conn.connections) do
			pcall(function()
				c:Disconnect()
			end)
		end
		pcall(function()
			ws:Close()
		end)
	end
	return conn
end

function Transports.writeFile(folder, userId, text)
	if not Env.writefile then
		return false, "writefile is not available"
	end
	return Env.write(tostring(folder) .. "/" .. tostring(userId) .. ".json", text)
end

return Transports
end

__modules["LinkTab"] = function(...)
local import = ...
local Util = import("Util")
local Config = import("Config")
local Link = import("Link/Core")

local LinkTab = {}

local ORDER = { "WebSocket", "HTTP", "File" }

function LinkTab.build(window, opts)
	local saved = Config.readUi()
	if type(saved.link) == "table" then
		Link:Configure({
			Token = saved.link.token,
			Port = saved.link.port,
			Transports = saved.link.transports,
			HeartbeatSec = saved.link.heartbeat,
		})
	end
	local cfg = Link.Config
	local tab = window:AddTab({
		Name = opts.Name or "Arawad Link",
		Icon = opts.Icon,
		Group = opts.Group,
	})

	local function persist()
		Config.writeUi({
			link = {
				token = cfg.Token,
				port = cfg.Port,
				transports = cfg.Transports,
				heartbeat = cfg.HeartbeatSec,
			},
		})
	end

	local statusSection = tab:AddSection({
		Title = "Status",
		Description = "Connection to the Arawad Launcher running on this PC.",
		Icon = opts.StatusIcon,
	})
	local banner = statusSection:AddBanner({ Text = "Disconnected", Type = "info" })
	statusSection:AddStatStrip({
		Items = {
			{ Label = "State", Getter = function()
				return Link:GetState()
			end },
			{ Label = "Transport", Getter = function()
				return Link:GetTransport() or "-"
			end },
			{ Label = "Sent per minute", Getter = function()
				return Link:GetStats().PerMinute
			end },
			{ Label = "Last reply", Getter = function()
				local t = Link:GetStats().LastReply
				if not t then
					return "never"
				end
				local ago = os.time() - t
				if ago < 60 then
					return tostring(ago) .. "s ago"
				end
				return tostring(math.floor(ago / 60)) .. "m ago"
			end },
		},
	})

	local settings = tab:AddSection({
		Title = "Connection",
		Description = "Copy the token from Arawad: Developer, Script Link, Token.",
		Icon = opts.SettingsIcon,
	})
	local tokenInput = settings:AddInput({
		Title = "Token",
		Description = "Kept on this PC only. Paste it here.",
		Masked = true,
		Width = 220,
		Placeholder = "Paste token",
		Default = cfg.Token,
		Flag = "ArawadLink_Token",
		Callback = function(v)
			Link:Configure({ Token = v })
			persist()
		end,
	})
	local portInput = settings:AddInput({
		Title = "Port",
		Description = "Default 47890. Arawad shows the port it uses.",
		Numeric = true,
		Integer = true,
		Min = 1,
		Max = 65535,
		Width = 110,
		Default = cfg.Port,
		Flag = "ArawadLink_Port",
		Callback = function(v)
			Link:Configure({ Port = v })
			persist()
		end,
	})
	local enabled = {}
	for _, t in ipairs(ORDER) do
		enabled[t] = table.find(cfg.Transports, t) ~= nil
	end
	local function applyTransports()
		local list = {}
		for _, t in ipairs(ORDER) do
			if enabled[t] then
				table.insert(list, t)
			end
		end
		Link:Configure({ Transports = list })
		persist()
	end
	local descriptions = {
		WebSocket = "Fastest, receives commands such as Refresh right away.",
		HTTP = "Works when the executor has no WebSocket.",
		File = "Writes arawad_link/<userId>.json for Arawad watched folders.",
	}
	for _, t in ipairs(ORDER) do
		settings:AddToggle({
			Title = t,
			Description = descriptions[t],
			Default = enabled[t],
			Flag = "ArawadLink_" .. t,
			Callback = function(v)
				enabled[t] = v
				applyTransports()
			end,
		})
	end
	settings:AddSlider({
		Title = "Heartbeat interval",
		Description = "Arawad's welcome message can change this.",
		Min = 5,
		Max = 120,
		Step = 1,
		Suffix = "s",
		Default = cfg.HeartbeatSec,
		Flag = "ArawadLink_Heartbeat",
		Callback = function(v)
			Link:SetHeartbeatInterval(v)
			persist()
		end,
	})
	tab.Maid:Give(Link:OnConfigChanged(function(c)
		if tokenInput and tokenInput:Get() ~= c.Token then
			tokenInput:Set(c.Token, true)
		end
		if portInput and portInput:Get() ~= c.Port then
			portInput:Set(c.Port, true)
		end
	end))
	local log
	settings:AddButton({
		Title = "Test Connection",
		Description = "Pings Arawad and checks the token.",
		ButtonText = "Test Connection",
		Callback = function()
			task.spawn(function()
				local ok, text = Link:TestConnection()
				window:Notify({ Title = "Arawad Link", Text = text, Type = ok and "success" or "error" })
				if log then
					log:Append("test: " .. text, ok and "green" or "red")
				end
			end)
		end,
	})
	settings:AddButton({
		Title = "Reconnect",
		Description = "Starts the link, or restarts it with the settings above.",
		ButtonText = "Reconnect",
		Style = "Primary",
		Callback = function()
			Link:Restart()
		end,
	})
	settings:AddButton({
		Title = "Disconnect",
		Description = "Sends bye and stops sending.",
		ButtonText = "Disconnect",
		Style = "Danger",
		Callback = function()
			Link:Stop("stopped by user")
		end,
	})

	local activity = tab:AddSection({ Title = "Activity", Description = "Recent messages. The token is never shown.", Icon = opts.ActivityIcon })
	log = activity:AddLogBox({ Max = 200, Height = 180 })

	tab.Maid:Give(Link:OnState(function(state, err)
		local kind = state == "Linked" and "success" or (state == "Connecting" and "warning" or (state == "Error" and "error" or "info"))
		local text = state
		if state == "Linked" then
			text = "Linked via " .. tostring(Link:GetTransport())
		elseif err then
			text = state .. ": " .. tostring(err)
		end
		banner:SetType(kind)
		banner:SetText(text)
	end))
	tab.Maid:Give(Link:OnActivity(function(direction, kind, size)
		if not log then
			return
		end
		if direction == "out" then
			log:Append("out  " .. tostring(kind) .. "  " .. tostring(size) .. " B", "text_secondary")
		elseif direction == "in" then
			log:Append("in   " .. tostring(kind), "blue")
		elseif direction == "error" then
			log:Append("error " .. tostring(kind), "red")
		else
			log:Append(tostring(kind), "amber")
		end
	end))
	if opts.AutoStart ~= false and cfg.Token ~= "" then
		Link:Start()
	end
	Util.safe("Link tab", opts.OnBuilt, tab)
	return tab
end

return LinkTab
end

__modules["Logo"] = function(...)
local import = ...
local Env = import("Env")
local State = import("State")
local Base64 = import("Base64")

local Logo = {
	MaxBytes = 2 * 1024 * 1024,
	MaxSourceBytes = 4 * 1024 * 1024,
	DefaultLuaUrl = "https://raw.githubusercontent.com/UnflowArawad/Ui/refs/heads/main/logo.lua",
}

function Logo.parseLuaString(source)
	if type(source) ~= "string" or #source > Logo.MaxSourceBytes then
		return nil
	end
	local body = string.match(source, '^%s*return%s*"([%w%+/=%s]*)"%s*;?%s*$')
		or string.match(source, "^%s*return%s*'([%w%+/=%s]*)'%s*;?%s*$")
	if not body then
		local eq, long = string.match(source, "^%s*return%s*%[(=*)%[(.-)%]%1%]%s*;?%s*$")
		if eq and long and string.match(long, "^[%w%+/=%s]*$") then
			body = long
		end
	end
	if not body or body == "" then
		return nil
	end
	return body
end

local PNG_SIGNATURE = string.char(0x89, 0x50, 0x4E, 0x47)

function Logo.isPng(data)
	return type(data) == "string" and #data > 24 and string.sub(data, 1, 4) == PNG_SIGNATURE
end

function Logo.size(data)
	if not Logo.isPng(data) then
		return nil
	end
	local function u32(i)
		local a, b, c, d = string.byte(data, i, i + 3)
		return ((a * 256 + b) * 256 + c) * 256 + d
	end
	local w, h = u32(17), u32(21)
	if w <= 0 or h <= 0 then
		return nil
	end
	return w, h
end

local function display(path, data)
	if not Env.getcustomasset then
		return nil, "getcustomasset is not available"
	end
	local ok, asset = pcall(Env.getcustomasset, path)
	if not ok or type(asset) ~= "string" or asset == "" then
		return nil, "getcustomasset failed: " .. tostring(asset)
	end
	local w, h = Logo.size(data or Env.read(path) or "")
	return { Image = asset, Width = w, Height = h }
end

local function store(path, versionPath, version, data)
	if not Env.hasFiles then
		return false, "file functions are not available"
	end
	local ok, err = Env.write(path, data)
	if not ok then
		return false, err
	end
	Env.write(versionPath, version)
	return true
end

local function asAsset(v)
	if type(v) == "number" then
		return "rbxassetid://" .. tostring(v)
	end
	if type(v) == "string" and (string.find(v, "^rbxassetid://") or string.find(v, "^rbxasset://")) then
		return v
	end
	if type(v) == "string" and string.match(v, "^%d+$") then
		return "rbxassetid://" .. v
	end
	return nil
end

function Logo.resolve(opts)
	opts = opts or {}
	local folder = tostring(opts.Folder or "ArawadHub")
	local path = folder .. "/assets/logo.png"
	local versionPath = folder .. "/assets/logo.version"
	local reasons = {}
	local luaUrl = opts.LuaUrl
	if luaUrl == nil and not opts.Url and not opts.Base64 then
		luaUrl = Logo.DefaultLuaUrl
	end
	if luaUrl == false then
		luaUrl = nil
	end
	local source = opts.Url or luaUrl or (opts.Base64 and ("base64:" .. tostring(#opts.Base64))) or "none"
	local version = tostring(opts.Version or "1") .. "|" .. tostring(source)

	local asset = asAsset(opts.AssetId) or asAsset(opts.Logo)
	if asset then
		return { Image = asset }
	end

	local url = opts.Url
	local logo = opts.Logo
	if type(logo) == "string" and string.find(logo, "^https?://") and not url then
		url = logo
	elseif type(logo) == "string" and logo ~= "" and Env.exists(logo) then
		local data = Env.read(logo)
		local r, err = display(logo, data)
		if r then
			return r
		end
		table.insert(reasons, tostring(err))
	end

	if Env.exists(path) and Env.read(versionPath) == version then
		local data = Env.read(path)
		if Logo.isPng(data) then
			local r, err = display(path, data)
			if r then
				return r
			end
			table.insert(reasons, tostring(err))
		end
	end

	if type(url) == "string" and url ~= "" then
		local body, err = Env.httpGet(url)
		if not body then
			table.insert(reasons, "LogoUrl: " .. tostring(err))
		elseif not Logo.isPng(body) then
			table.insert(reasons, "LogoUrl did not return a PNG")
		elseif #body >= Logo.MaxBytes then
			table.insert(reasons, "LogoUrl image is larger than 2 MB")
		else
			local ok, werr = store(path, versionPath, version, body)
			if ok then
				local r, derr = display(path, body)
				if r then
					return r
				end
				table.insert(reasons, tostring(derr))
			else
				table.insert(reasons, tostring(werr))
			end
		end
	end

	if type(luaUrl) == "string" and luaUrl ~= "" then
		local body, err = Env.httpGet(luaUrl)
		local encoded = body and Logo.parseLuaString(body)
		if not body then
			table.insert(reasons, "logo.lua: " .. tostring(err))
		elseif not encoded then
			table.insert(reasons, "logo.lua does not return a base64 string")
		else
			local data = Base64.decodeFast(encoded, Env.base64decode)
			if not Logo.isPng(data) then
				table.insert(reasons, "logo.lua is not a PNG")
			elseif #data >= Logo.MaxBytes then
				table.insert(reasons, "logo.lua image is larger than 2 MB")
			else
				local ok, werr = store(path, versionPath, version, data)
				if ok then
					local r, derr = display(path, data)
					if r then
						return r
					end
					table.insert(reasons, tostring(derr))
				else
					table.insert(reasons, tostring(werr))
				end
			end
		end
	end

	if type(opts.Base64) == "string" and opts.Base64 ~= "" then
		local data = Base64.decodeFast(opts.Base64, Env.base64decode)
		if not Logo.isPng(data) then
			table.insert(reasons, "LogoBase64 is not a PNG")
		elseif #data >= Logo.MaxBytes then
			table.insert(reasons, "LogoBase64 image is larger than 2 MB")
		else
			local ok, werr = store(path, versionPath, version, data)
			if ok then
				local r, derr = display(path, data)
				if r then
					return r
				end
				table.insert(reasons, tostring(derr))
			else
				table.insert(reasons, tostring(werr))
			end
		end
	end

	if #reasons > 0 then
		State.warnOnce("logo", "logo not loaded, using the text title (" .. table.concat(reasons, "; ") .. ")")
	end
	return nil
end

return Logo
end

__modules["LogoData"] = function(...)
local import = ...

return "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"
end

__modules["Maid"] = function(...)
local import = ...

local Maid = {}
Maid.__index = Maid

function Maid.new()
	return setmetatable({ _tasks = {} }, Maid)
end

function Maid:Give(item)
	if item ~= nil then
		table.insert(self._tasks, item)
	end
	return item
end

function Maid:Connect(signal, callback)
	local conn = signal:Connect(callback)
	table.insert(self._tasks, conn)
	return conn
end

local function clean(item)
	local kind = typeof(item)
	if kind == "RBXScriptConnection" then
		if item.Connected then
			item:Disconnect()
		end
	elseif kind == "Instance" then
		if item:IsA("Tween") then
			pcall(function()
				item:Cancel()
			end)
		end
		pcall(function()
			item:Destroy()
		end)
	elseif kind == "function" then
		pcall(item)
	elseif kind == "thread" then
		pcall(task.cancel, item)
	elseif kind == "table" then
		if type(item.Destroy) == "function" then
			pcall(item.Destroy, item)
		elseif type(item.Disconnect) == "function" then
			pcall(item.Disconnect, item)
		elseif type(item.Cleanup) == "function" then
			pcall(item.Cleanup, item)
		end
	end
end

function Maid:Cleanup()
	local tasks = self._tasks
	self._tasks = {}
	for i = #tasks, 1, -1 do
		clean(tasks[i])
	end
end

Maid.Destroy = Maid.Cleanup

return Maid
end

__modules["Notify"] = function(...)
local import = ...
local Theme = import("Theme")
local State = import("State")
local Util = import("Util")
local Maid = import("Maid")

local Notify = { Active = {}, Max = 3, Width = 300, Counter = 0 }

local typeTokens = {
	success = "green",
	info = "blue",
	warning = "amber",
	warn = "amber",
	error = "red",
}

local function dismiss(entry)
	if entry.closing then
		return
	end
	entry.closing = true
	for i, e in ipairs(Notify.Active) do
		if e == entry then
			table.remove(Notify.Active, i)
			break
		end
	end
	Util.tween(entry.card, { GroupTransparency = 1, Position = UDim2.fromOffset(40, 0) }, 0.18)
	task.delay(0.2, function()
		entry.maid:Cleanup()
	end)
end

function Notify.show(opts)
	opts = type(opts) == "table" and opts or { Text = tostring(opts) }
	local layer = State.Layers.Notify
	if not layer then
		warn("[ArawadUI] " .. tostring(opts.Title or "") .. " " .. tostring(opts.Text or ""))
		return nil
	end
	if State.UIHidden and State.NotifyWhenHidden == false then
		return nil
	end
	while #Notify.Active >= Notify.Max do
		dismiss(Notify.Active[1])
	end
	local maid = Maid.new()
	Notify.Counter = Notify.Counter + 1
	local token = typeTokens[string.lower(tostring(opts.Type or "info"))] or "blue"
	local holder = maid:Give(Util.frame(layer, {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = Notify.Counter,
	}))
	local card = Util.new("CanvasGroup", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Position = UDim2.fromOffset(40, 0),
		GroupTransparency = 1,
		Theme = { BackgroundColor3 = "panel_bg" },
		Parent = holder,
	})
	Util.corner(card, Theme.Sizes.radius_panel)
	Util.Shadow.new(card, { Radius = Theme.Sizes.radius_panel, Cap = 4, Parent = holder })
	Util.stroke(card, "border")
	Util.pad(card, 12, 12, 12, 12)
	local row = Util.frame(card, { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y })
	Util.list(row, "H", 10, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Top)
	local dotHolder = Util.frame(row, { Size = UDim2.fromOffset(8, 16), LayoutOrder = 1 })
	local dot = Util.new("Frame", {
		Size = UDim2.fromOffset(8, 8),
		Position = UDim2.fromOffset(0, 4),
		Theme = { BackgroundColor3 = token },
		Parent = dotHolder,
	})
	Util.corner(dot, 4)
	local body = Util.frame(row, { Size = UDim2.new(1, -44, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 2 })
	Util.list(body, "V", 2)
	if opts.Title and tostring(opts.Title) ~= "" then
		Util.text(body, tostring(opts.Title), "bold", "text", {
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			TextWrapped = true,
			LayoutOrder = 1,
		})
	end
	Util.text(body, tostring(opts.Text or opts.Content or ""), "secondary", "text_secondary", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		TextWrapped = true,
		LayoutOrder = 2,
	})
	local close = Util.new("TextButton", {
		Text = "",
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(16, 16),
		LayoutOrder = 3,
		Parent = row,
	})
	local glyph = Util.glyph(close, "close", 9, "text_muted")
	glyph.Position = UDim2.fromOffset(3, 3)
	local entry = { maid = maid, card = card, closing = false }
	maid:Connect(close.Activated, function()
		dismiss(entry)
	end)
	table.insert(Notify.Active, entry)
	Util.tween(card, { GroupTransparency = 0, Position = UDim2.fromOffset(0, 0) }, 0.18)
	local duration = tonumber(opts.Duration) or 4
	if duration > 0 then
		maid:Give(task.delay(duration, function()
			dismiss(entry)
		end))
	end
	return {
		Close = function()
			dismiss(entry)
		end,
	}
end

function Notify.clear()
	for i = #Notify.Active, 1, -1 do
		Notify.Active[i].maid:Cleanup()
	end
	Notify.Active = {}
end

return Notify
end

__modules["Perf"] = function(...)
local import = ...
local Env = import("Env")
local Util = import("Util")

local Perf = {
	Fps = nil,
	Ping = nil,
	Memory = nil,
	Frames = 0,
	Started = false,
	SessionStart = nil,
	Connection = nil,
	Thread = nil,
	Samples = 0,
	Changed = Util.signal(),
}

local function readPing()
	local ok, v = pcall(function()
		return Env.Stats.Network.ServerStatsItem["Data Ping"]:GetValue()
	end)
	if ok and type(v) == "number" and v == v and v >= 0 then
		return math.floor(v + 0.5)
	end
	return nil
end

local function readMemory()
	local ok, v = pcall(function()
		return Env.Stats:GetTotalMemoryUsageMb()
	end)
	if ok and type(v) == "number" and v == v and v >= 0 then
		return math.floor(v + 0.5)
	end
	return nil
end

local function sample(elapsed)
	if elapsed > 0 then
		Perf.Fps = math.floor(Perf.Frames / elapsed + 0.5)
	end
	Perf.Frames = 0
	Perf.Ping = readPing()
	Perf.Memory = readMemory()
	Perf.Samples = Perf.Samples + 1
	Perf.Changed:Fire(Perf)
end

function Perf.start()
	if Perf.Started then
		return
	end
	Perf.Started = true
	Perf.SessionStart = Perf.SessionStart or os.clock()
	Perf.Frames = 0
	if Env.RunService then
		local ok, conn = pcall(function()
			return Env.RunService.RenderStepped:Connect(function()
				Perf.Frames = Perf.Frames + 1
			end)
		end)
		if ok then
			Perf.Connection = conn
		end
	end
	Perf.Ping = readPing()
	Perf.Memory = readMemory()
	Perf.Thread = task.spawn(function()
		local last = os.clock()
		while Perf.Started do
			task.wait(1)
			if not Perf.Started then
				break
			end
			local now = os.clock()
			sample(now - last)
			last = now
		end
	end)
end

function Perf.stop()
	Perf.Started = false
	if Perf.Connection then
		Perf.Connection:Disconnect()
		Perf.Connection = nil
	end
	if Perf.Thread then
		pcall(task.cancel, Perf.Thread)
		Perf.Thread = nil
	end
	Perf.SessionStart = nil
	Perf.Fps, Perf.Ping, Perf.Memory = nil, nil, nil
	Perf.Changed:Destroy()
	Perf.Changed = Util.signal()
end

function Perf.fps()
	Perf.start()
	return Perf.Fps
end

function Perf.ping()
	Perf.start()
	return Perf.Ping
end

function Perf.memory()
	Perf.start()
	return Perf.Memory
end

function Perf.session()
	Perf.start()
	return os.clock() - (Perf.SessionStart or os.clock())
end

function Perf.sessionText()
	local secs = math.max(0, math.floor(Perf.session()))
	return string.format("%d:%02d:%02d", math.floor(secs / 3600), math.floor(secs / 60) % 60, secs % 60)
end

function Perf.onChanged(fn)
	Perf.start()
	return Perf.Changed:Connect(fn)
end

return Perf
end

__modules["Popup"] = function(...)
local import = ...
local State = import("State")
local Util = import("Util")
local Maid = import("Maid")
local Env = import("Env")
local KeyInput = import("KeyInput")

local Popup = { Current = nil }
local GAP = 6

function Popup.close()
	local cur = Popup.Current
	if cur then
		Popup.Current = nil
		Popup.LastClosed = os.clock()
		cur.maid:Cleanup()
		if cur.onClose then
			Util.safe("Popup", cur.onClose)
		end
	end
end

function Popup.open(anchor, width, height, build, onClose)
	Popup.close()
	local layer = State.Layers.Overlay
	if not layer or not anchor then
		return nil
	end
	local maid = Maid.new()
	local holder, panel = Util.popupPanel(layer, UDim2.fromOffset(width, height), "popup_bg")
	maid:Give(holder)
	local handle = { maid = maid, holder = holder, panel = panel, onClose = onClose, anchor = anchor }
	function handle.Close()
		if Popup.Current == handle then
			Popup.close()
		end
	end
	function handle.Resize(h)
		holder.Size = UDim2.fromOffset(width, h)
		handle.Reposition()
	end
	function handle.Reposition()
		if not anchor.Parent then
			handle.Close()
			return
		end
		local vp = Util.viewport()
		local ap, as = Util.toLocal(anchor.AbsolutePosition), anchor.AbsoluteSize
		local size = holder.AbsoluteSize
		local x = ap.X
		if x + size.X > vp.X - 6 then
			x = ap.X + as.X - size.X
		end
		x = math.clamp(x, 6, math.max(6, vp.X - size.X - 6))
		local y = ap.Y + as.Y + GAP
		if y + size.Y > vp.Y - 6 and ap.Y - size.Y - GAP >= 6 then
			y = ap.Y - size.Y - GAP
			handle.Above = true
		else
			handle.Above = false
		end
		holder.Position = UDim2.fromOffset(math.floor(x + 0.5), math.floor(y + 0.5))
	end
	Popup.Current = handle
	Util.safe("Popup", build, panel, maid, handle)
	task.defer(handle.Reposition)
	maid:Connect(anchor:GetPropertyChangedSignal("AbsolutePosition"), handle.Reposition)
	maid:Connect(Env.UserInputService.InputBegan, function(input)
		if input.KeyCode == Enum.KeyCode.Escape then
			if not KeyInput.isCapturing() then
				handle.Close()
			end
			return
		end
		if Util.isPress(input) then
			local p = Util.inputPos(input)
			if not Util.pointInside(holder, p) and not Util.pointInside(anchor, p) then
				handle.Close()
			end
		end
	end)
	return handle
end

return Popup
end

__modules["PopupWindow"] = function(...)
local import = ...
local Theme = import("Theme")
local State = import("State")
local Util = import("Util")
local Maid = import("Maid")
local Env = import("Env")
local Config = import("Config")
local Logo = import("Logo")
local Base64 = import("Base64")
local LogoData = import("LogoData")
local Popup = import("Popup")
local Tooltip = import("Tooltip")
local KeyInput = import("KeyInput")
local Section = import("Section")

local PopupWindow = { OpenList = {}, AllList = {}, Counter = 10, Connections = {} }
PopupWindow.__index = PopupWindow

local TITLE_H = 30
local FOOTER_H = 44
local PAD = 10
local LOGO_H = 14
local ANIM = 0.15
local VERIFY_EVERY = 2

local builtin = { checked = false, asset = nil, width = nil }

local function builtinLogo()
	if builtin.checked then
		return builtin.asset, builtin.width
	end
	builtin.checked = true
	local ok, data = pcall(Base64.decodeFast, LogoData, Env.base64decode)
	if not ok or not Logo.isPng(data) then
		return nil, nil
	end
	local w, h = Logo.size(data)
	if w and h and h > 0 then
		builtin.width = math.floor(LOGO_H * w / h + 0.5)
	end
	if not Env.hasFiles or not Env.getcustomasset then
		return nil, builtin.width
	end
	local path = tostring(Config.Folder or "ArawadHub") .. "/assets/builtin_logo.png"
	if Env.read(path) ~= data then
		Env.write(path, data)
	end
	local aok, asset = pcall(Env.getcustomasset, path)
	if aok and type(asset) == "string" and asset ~= "" then
		builtin.asset = asset
	end
	return builtin.asset, builtin.width
end

local function mountLogo(slot, maid)
	local asset, width = builtinLogo()
	local alive = true
	local connections = {}
	local inst = nil
	local expected
	if asset then
		width = width or LOGO_H * 5
		expected = {
			Visible = true,
			Image = asset,
			ImageTransparency = 0,
			BackgroundTransparency = 1,
			ScaleType = Enum.ScaleType.Fit,
			Size = UDim2.fromOffset(width, LOGO_H),
			Position = UDim2.new(0, 0, 0.5, 0),
			AnchorPoint = Vector2.new(0, 0.5),
		}
	else
		width = 64
		expected = {
			Visible = true,
			Text = "ARAWAD",
			TextTransparency = 0,
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(width, LOGO_H),
			Position = UDim2.new(0, 0, 0.5, 0),
			AnchorPoint = Vector2.new(0, 0.5),
		}
	end
	slot.Size = UDim2.fromOffset(width, LOGO_H)
	local slotSize = slot.Size
	local function disconnect()
		for _, c in ipairs(connections) do
			c:Disconnect()
		end
		connections = {}
	end
	local build
	local function restore()
		if not alive then
			return
		end
		if not inst then
			build()
			return
		end
		local parented = pcall(function()
			if inst.Parent ~= slot then
				inst.Parent = slot
			end
		end)
		if not parented then
			build()
			return
		end
		for prop, value in pairs(expected) do
			pcall(function()
				if inst[prop] ~= value then
					inst[prop] = value
				end
			end)
		end
		if slot.Size ~= slotSize then
			slot.Size = slotSize
		end
		if not slot.Visible then
			slot.Visible = true
		end
	end
	build = function()
		if not alive or not slot.Parent then
			return
		end
		disconnect()
		local old = inst
		inst = nil
		if old then
			pcall(function()
				old:Destroy()
			end)
		end
		local created
		if asset then
			created = Instance.new("ImageLabel")
			Theme.bind(created, "ImageColor3", "text_strong")
		else
			created = Instance.new("TextLabel")
			Theme.bindFont(created, "bold")
			Theme.bind(created, "TextColor3", "text_strong")
			created.TextXAlignment = Enum.TextXAlignment.Left
		end
		created.Name = "ArawadLogo"
		created.BorderSizePixel = 0
		created.Active = false
		for prop, value in pairs(expected) do
			created[prop] = value
		end
		created.Parent = slot
		inst = created
		local watched = asset and { "Visible", "Image", "ImageTransparency", "Size", "Position", "Parent" } or { "Visible", "Text", "TextTransparency", "Size", "Position", "Parent" }
		for _, prop in ipairs(watched) do
			table.insert(connections, created:GetPropertyChangedSignal(prop):Connect(function()
				if alive and inst == created then
					if prop == "Parent" then
						task.defer(restore)
					else
						restore()
					end
				end
			end))
		end
		table.insert(connections, created.AncestryChanged:Connect(function()
			if alive and inst == created then
				task.defer(restore)
			end
		end))
		table.insert(connections, created.Destroying:Connect(function()
			if alive and inst == created then
				inst = nil
				task.defer(build)
			end
		end))
	end
	local slotGuard = slot:GetPropertyChangedSignal("Visible"):Connect(function()
		if alive and not slot.Visible then
			slot.Visible = true
		end
	end)
	build()
	local loop = task.spawn(function()
		while alive do
			task.wait(VERIFY_EVERY)
			restore()
		end
	end)
	maid:Give(function()
		alive = false
		disconnect()
		pcall(task.cancel, loop)
		if slotGuard.Connected then
			slotGuard:Disconnect()
		end
	end)
	return width
end

local function topmost(filter)
	local best = nil
	for _, p in ipairs(PopupWindow.OpenList) do
		if filter(p) and (not best or p.Holder.ZIndex > best.Holder.ZIndex) then
			best = p
		end
	end
	return best
end

local function ensureInput()
	if #PopupWindow.Connections > 0 or not Env.UserInputService then
		return
	end
	table.insert(PopupWindow.Connections, Env.UserInputService.InputBegan:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.Escape then
			if Env.UserInputService:GetFocusedTextBox() or KeyInput.isCapturing() then
				return
			end
			if Popup.Current or os.clock() - (Popup.LastClosed or 0) < 0.05 then
				return
			end
			local target = topmost(function(p)
				return p.Opts.Closable ~= false and p.Opts.CloseOnEscape ~= false
			end)
			if target then
				target:Close()
			end
			return
		end
		if Util.isPress(input) then
			local at = Util.inputPos(input)
			if Popup.Current and Popup.Current.holder and Util.pointInside(Popup.Current.holder, at) then
				return
			end
			local front = nil
			for _, p in ipairs(PopupWindow.OpenList) do
				if Util.pointInside(p.Holder, at) and (not front or p.Holder.ZIndex > front.Holder.ZIndex) then
					front = p
				end
			end
			if front then
				front:BringToFront()
			end
			local list = table.clone(PopupWindow.OpenList)
			for _, p in ipairs(list) do
				if p ~= front and p.Opts.CloseOnOutsideClick == true and not p.Opts.Modal and p.Opts.Closable ~= false then
					p:Close()
				end
			end
		end
	end))
end

function PopupWindow.new(library, opts)
	opts = opts or {}
	local layer = State.Layers.Popups
	if not layer then
		return nil
	end
	ensureInput()
	local size = typeof(opts.Size) == "Vector2" and opts.Size or Vector2.new(320, 0)
	local self = setmetatable({
		Library = library,
		Opts = opts,
		Maid = Maid.new(),
		Sections = {},
		Order = 0,
		Width = math.max(160, math.floor(size.X)),
		FixedHeight = (opts.AutoSize == false and size.Y > 0) and math.floor(size.Y) or nil,
		MaxAutoHeight = size.Y > 0 and math.floor(size.Y) or nil,
		Density = (opts.Density == "Comfortable" or opts.Density == "Compact") and opts.Density or "Compact",
		ShowDescriptions = opts.ShowDescriptions,
		Opened = Util.signal(),
		Closed = Util.signal(),
		OpenFlag = false,
		Moved = false,
		Columns = {},
		FooterVisible = false,
	}, PopupWindow)
	table.insert(PopupWindow.AllList, self)

	local holder = Util.frame(layer, {
		Name = "PopupWindow",
		Size = UDim2.fromOffset(self.Width, TITLE_H + 60),
		Visible = false,
		ZIndex = PopupWindow.Counter,
	})
	self.Maid:Give(holder)
	self.Holder = holder
	self.Scale = Util.new("UIScale", { Scale = 1, Parent = holder })

	local panel = Util.new("CanvasGroup", {
		Name = "Panel",
		Size = UDim2.fromScale(1, 1),
		GroupTransparency = 1,
		Theme = { BackgroundColor3 = "panel_bg" },
		Parent = holder,
	})
	Util.corner(panel, Theme.Sizes.radius_panel)
	Util.stroke(panel, "border")
	Util.Shadow.new(panel, { Radius = Theme.Sizes.radius_panel, Parent = holder })
	self.Panel = panel

	local titlebar = Util.frame(panel, { Name = "Titlebar", Size = UDim2.new(1, 0, 0, TITLE_H) })
	Util.new("Frame", { Size = UDim2.new(1, 0, 0, 1), Position = UDim2.new(0, 0, 1, -1), Theme = { BackgroundColor3 = "border" }, Parent = titlebar })
	self.Titlebar = titlebar
	local logoSlot = Util.frame(titlebar, {
		Name = "LogoSlot",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, PAD, 0.5, 0),
		Size = UDim2.fromOffset(LOGO_H * 5, LOGO_H),
	})
	local logoW = mountLogo(logoSlot, self.Maid)
	local titleLeft = PAD + logoW + 8
	local closable = opts.Closable ~= false
	self.TitleLabel = Util.text(titlebar, tostring(opts.Title or ""), "semibold", "text_strong", {
		Position = UDim2.fromOffset(titleLeft, 0),
		Size = UDim2.new(1, -(titleLeft + (closable and 36 or PAD)), 1, 0),
		AutomaticSize = Enum.AutomaticSize.None,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	if closable then
		local close = Util.new("TextButton", {
			Name = "Close",
			Text = "",
			AutoButtonColor = false,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -6, 0.5, 0),
			Size = UDim2.fromOffset(24, 24),
			BackgroundTransparency = 1,
			Theme = { BackgroundColor3 = "button_hover" },
			Parent = titlebar,
		})
		Util.corner(close, Theme.Sizes.radius_pill)
		local g = Util.glyph(close, "close", 10, "text_secondary")
		g.AnchorPoint = Vector2.new(0.5, 0.5)
		g.Position = UDim2.fromScale(0.5, 0.5)
		self.Maid:Connect(close.MouseEnter, function()
			close.BackgroundTransparency = 0
		end)
		self.Maid:Connect(close.MouseLeave, function()
			close.BackgroundTransparency = 1
		end)
		self.Maid:Connect(close.Activated, function()
			self:Close()
		end)
		Tooltip.attach(close, "Close", self.Maid)
		self.CloseButton = close
	end

	local body = Util.new("ScrollingFrame", {
		Name = "Body",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, TITLE_H),
		Size = UDim2.new(1, 0, 1, -TITLE_H),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 3,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar,
		Theme = { ScrollBarImageColor3 = "text_faint" },
		Parent = panel,
	})
	self.Body = body
	local content = Util.frame(body, { Name = "Content", Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y })
	Util.pad(content, PAD, PAD, PAD, PAD)
	Util.list(content, "V", 8)
	self.Content = content
	local columns = Util.frame(content, { Name = "Columns", Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 2 })
	Util.list(columns, "H", PAD, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Top)
	self.ColumnsFrame = columns
	self.Custom = Util.frame(content, { Name = "Custom", Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 1 })
	Util.list(self.Custom, "V", 8)

	local footer = Util.frame(panel, {
		Name = "Footer",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, FOOTER_H),
		Visible = false,
	})
	Util.new("Frame", { Size = UDim2.new(1, 0, 0, 1), Theme = { BackgroundColor3 = "border" }, Parent = footer })
	local footerRow = Util.frame(footer, { Size = UDim2.new(1, -PAD * 2, 1, 0), Position = UDim2.fromOffset(PAD, 0) })
	Util.list(footerRow, "H", 8, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center)
	self.Footer = footer
	self.FooterRow = footerRow

	self.Maid:Connect(content:GetPropertyChangedSignal("AbsoluteSize"), function()
		self:_Fit()
	end)
	self.Maid:Connect(panel.InputBegan, function(input)
		if Util.isPress(input) then
			self:BringToFront()
		end
	end)

	local dragStart, posStart
	Util.drag(titlebar, self.Maid, {
		onStart = function(input)
			if opts.Draggable == false then
				return
			end
			local at = Util.inputPos(input)
			if self.CloseButton and Util.pointInside(self.CloseButton, at) then
				return
			end
			self:BringToFront()
			dragStart = at
			posStart = Util.toLocal(holder.AbsolutePosition)
			holder.AnchorPoint = Vector2.zero
		end,
		onMove = function(pos)
			if not dragStart then
				return
			end
			self.Moved = true
			self:_Place(posStart + (pos - dragStart))
		end,
		onEnd = function()
			dragStart = nil
		end,
	})

	local parent = opts.Parent
	if type(parent) == "table" and parent.Maid then
		self.ParentWindow = parent
		parent.Maid:Give(self)
	end
	return self
end

function PopupWindow:_Place(p)
	local vp = Util.viewport()
	local size = self.Holder.AbsoluteSize
	local w = size.X > 0 and size.X or self.Width
	local h = size.Y > 0 and size.Y or TITLE_H
	local x = math.clamp(p.X, 0, math.max(0, vp.X - w))
	local y = math.clamp(p.Y, 0, math.max(0, vp.Y - h))
	self.Holder.AnchorPoint = Vector2.zero
	self.Holder.Position = UDim2.fromOffset(math.floor(x + 0.5), math.floor(y + 0.5))
end

function PopupWindow:_Height()
	local footerH = self.FooterVisible and FOOTER_H or 0
	if self.FixedHeight then
		return self.FixedHeight
	end
	local vp = Util.viewport()
	local maxTotal = math.floor(vp.Y * 0.7)
	if self.MaxAutoHeight then
		maxTotal = math.min(maxTotal, self.MaxAutoHeight)
	end
	local contentH = self.Content.AbsoluteSize.Y
	local bodyH = math.clamp(contentH, 40, math.max(40, maxTotal - TITLE_H - footerH))
	return TITLE_H + bodyH + footerH
end

function PopupWindow:_Fit()
	if self.Destroyed then
		return
	end
	local footerH = self.FooterVisible and FOOTER_H or 0
	local h = self:_Height()
	self.Holder.Size = UDim2.fromOffset(self.Width, h)
	self.Body.Size = UDim2.new(1, 0, 1, -(TITLE_H + footerH))
	if self.OpenFlag and self.Moved then
		self:_Place(Util.toLocal(self.Holder.AbsolutePosition))
	end
end

function PopupWindow:_InitialPosition()
	local opts = self.Opts
	local vp = Util.viewport()
	local w, h = self.Width, self:_Height()
	if typeof(opts.Position) == "UDim2" then
		self.Holder.AnchorPoint = Vector2.zero
		local p = opts.Position
		self:_Place(Vector2.new(p.X.Scale * vp.X + p.X.Offset, p.Y.Scale * vp.Y + p.Y.Offset))
		return
	end
	local anchor = opts.Anchor or "Center"
	if anchor == "Cursor" then
		local m = Util.mousePos()
		self:_Place(Vector2.new(m.X + 12, m.Y + 12))
		return
	end
	if anchor == "Window" and self.ParentWindow and self.ParentWindow.Main then
		local main = self.ParentWindow.Main
		local mp = Util.toLocal(main.AbsolutePosition)
		local ms = main.AbsoluteSize
		self:_Place(Vector2.new(mp.X + (ms.X - w) / 2, mp.Y + (ms.Y - h) / 2))
		return
	end
	self:_Place(Vector2.new((vp.X - w) / 2, (vp.Y - h) / 2))
end

function PopupWindow:BringToFront()
	if self.Destroyed then
		return self
	end
	PopupWindow.Counter = PopupWindow.Counter + 2
	self.Holder.ZIndex = PopupWindow.Counter
	if self.Backdrop then
		self.Backdrop.ZIndex = PopupWindow.Counter - 1
	end
	return self
end

function PopupWindow:Open()
	if self.Destroyed or self.OpenFlag then
		return self
	end
	self.OpenFlag = true
	table.insert(PopupWindow.OpenList, self)
	self:BringToFront()
	if self.Opts.Modal then
		if not self.Backdrop then
			local backdrop = Util.new("TextButton", {
				Name = "PopupBackdrop",
				Text = "",
				AutoButtonColor = false,
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
				Theme = { BackgroundColor3 = "backdrop" },
				Parent = State.Layers.Popups,
			})
			self.Maid:Give(backdrop)
			self.Maid:Connect(backdrop.Activated, function()
				if self.Opts.CloseOnOutsideClick == true and self.Opts.Closable ~= false then
					self:Close()
				end
			end)
			self.Backdrop = backdrop
		end
		self.Backdrop.ZIndex = self.Holder.ZIndex - 1
		self.Backdrop.Visible = true
		Util.tween(self.Backdrop, { BackgroundTransparency = 0.5 }, ANIM)
	end
	self:_Fit()
	if not self.Moved or not self.Placed then
		self:_InitialPosition()
		self.Placed = true
	end
	self.Holder.Visible = true
	self.Panel.GroupTransparency = 1
	self.Scale.Scale = 0.96
	Util.tween(self.Panel, { GroupTransparency = 0 }, ANIM)
	Util.tween(self.Scale, { Scale = 1 }, ANIM)
	task.defer(function()
		if self.OpenFlag and not self.Destroyed then
			self:_Fit()
		end
	end)
	self.Opened:Fire(self)
	return self
end

function PopupWindow:Close()
	if self.Destroyed or not self.OpenFlag then
		return self
	end
	self.OpenFlag = false
	for i, p in ipairs(PopupWindow.OpenList) do
		if p == self then
			table.remove(PopupWindow.OpenList, i)
			break
		end
	end
	if Popup.Current and Popup.Current.anchor and Popup.Current.anchor:IsDescendantOf(self.Holder) then
		Popup.close()
	end
	Tooltip.hide()
	Util.tween(self.Panel, { GroupTransparency = 1 }, ANIM)
	Util.tween(self.Scale, { Scale = 0.96 }, ANIM)
	if self.Backdrop then
		Util.tween(self.Backdrop, { BackgroundTransparency = 1 }, ANIM)
	end
	local token = {}
	self._CloseToken = token
	self.Maid:Give(task.delay(ANIM + 0.01, function()
		if self._CloseToken ~= token or self.Destroyed or self.OpenFlag then
			return
		end
		self.Holder.Visible = false
		if self.Backdrop then
			self.Backdrop.Visible = false
		end
		if self.Opts.DestroyOnClose then
			self:Destroy()
		end
	end))
	self.Closed:Fire(self)
	return self
end

function PopupWindow:Toggle()
	if self.OpenFlag then
		return self:Close()
	end
	return self:Open()
end

function PopupWindow:IsOpen()
	return self.OpenFlag
end

function PopupWindow:SetTitle(text)
	self.TitleLabel.Text = tostring(text or "")
	return self
end

function PopupWindow:SetSize(size)
	if typeof(size) ~= "Vector2" then
		return self
	end
	self.Width = math.max(160, math.floor(size.X))
	if size.Y > 0 then
		if self.Opts.AutoSize == false then
			self.FixedHeight = math.floor(size.Y)
		else
			self.MaxAutoHeight = math.floor(size.Y)
		end
	end
	self:_Fit()
	return self
end

function PopupWindow:SetPosition(position)
	if typeof(position) == "UDim2" then
		self.Opts.Position = position
		self.Moved = true
		self.Placed = true
		local vp = Util.viewport()
		self:_Place(Vector2.new(position.X.Scale * vp.X + position.X.Offset, position.Y.Scale * vp.Y + position.Y.Offset))
	end
	return self
end

function PopupWindow:OnOpened(fn)
	return self.Opened:Connect(fn)
end

function PopupWindow:OnClosed(fn)
	return self.Closed:Connect(fn)
end

function PopupWindow:NextOrder()
	self.Order = self.Order + 1
	return self.Order
end

function PopupWindow:_Column(index)
	index = math.clamp(math.floor(tonumber(index) or 1), 1, 2)
	while #self.Columns < index do
		local col = Util.frame(self.ColumnsFrame, {
			Name = "Column" .. (#self.Columns + 1),
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = #self.Columns + 1,
		})
		Util.list(col, "V", 8)
		table.insert(self.Columns, col)
	end
	local n = #self.Columns
	for _, col in ipairs(self.Columns) do
		col.Size = n == 1 and UDim2.new(1, 0, 0, 0) or UDim2.new(1 / n, -math.floor(PAD * (n - 1) / n), 0, 0)
	end
	return self.Columns[index]
end

function PopupWindow:PlaceSection(section)
	section._Order = self:NextOrder()
	section.Frame.LayoutOrder = section._Order
	section.Frame.Parent = self:_Column(section.Column or 1)
end

function PopupWindow:_NoteGrowth() end

function PopupWindow:ForgetSection(section)
	for i, s in ipairs(self.Sections) do
		if s == section then
			table.remove(self.Sections, i)
			break
		end
	end
end

function PopupWindow:AddSection(opts)
	if type(opts) == "string" then
		opts = { Title = opts }
	end
	local ok, s = Util.safe("AddSection", Section.new, self, opts or {})
	if not ok then
		return nil
	end
	table.insert(self.Sections, s)
	return s
end

function PopupWindow:_DefaultSection()
	local last = self.Sections[#self.Sections]
	if last and last._Default and last._Order == self.Order then
		return last
	end
	local s = self:AddSection({})
	if s then
		s._Default = true
	end
	return s
end

for name in pairs(Section.Constructors) do
	PopupWindow["Add" .. name] = function(self, opts)
		local s = self:_DefaultSection()
		if not s then
			return nil
		end
		return s["Add" .. name](s, opts)
	end
end

function PopupWindow:AddButtonRow(list)
	for _, c in ipairs(self.FooterRow:GetChildren()) do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	local buttons = {}
	for i, def in ipairs(type(list) == "table" and list or {}) do
		local btn = Util.button(self.FooterRow, { Text = tostring(def.Text or "OK"), Style = def.Style or "Default", Height = 28 }, self.Maid)
		btn.Instance.LayoutOrder = i
		self.Maid:Connect(btn.Instance.Activated, function()
			if def.CloseOnClick ~= false then
				self:Close()
			end
			Util.safe(tostring(def.Text or "Button"), def.Callback, self)
		end)
		buttons[i] = btn
	end
	self.FooterVisible = #buttons > 0
	self.Footer.Visible = self.FooterVisible
	self:_Fit()
	return buttons
end

function PopupWindow:_CustomContent()
	return self.Custom
end

function PopupWindow:Destroy()
	if self.Destroyed then
		return
	end
	self.OpenFlag = false
	for i, p in ipairs(PopupWindow.OpenList) do
		if p == self then
			table.remove(PopupWindow.OpenList, i)
			break
		end
	end
	for i, p in ipairs(PopupWindow.AllList) do
		if p == self then
			table.remove(PopupWindow.AllList, i)
			break
		end
	end
	if Popup.Current and Popup.Current.anchor and self.Holder and Popup.Current.anchor:IsDescendantOf(self.Holder) then
		Popup.close()
	end
	self.Destroyed = true
	local list = table.clone(self.Sections)
	for _, s in ipairs(list) do
		s:Destroy()
	end
	self.Sections = {}
	self.Opened:Destroy()
	self.Closed:Destroy()
	self.Maid:Cleanup()
end

function PopupWindow.destroyAll()
	local list = table.clone(PopupWindow.AllList)
	for _, p in ipairs(list) do
		p:Destroy()
	end
	PopupWindow.AllList = {}
	PopupWindow.OpenList = {}
	for _, c in ipairs(PopupWindow.Connections) do
		c:Disconnect()
	end
	PopupWindow.Connections = {}
	builtin.checked = false
	builtin.asset = nil
end

return PopupWindow
end

__modules["Search"] = function(...)
local import = ...
local Theme = import("Theme")
local State = import("State")
local Util = import("Util")
local Maid = import("Maid")
local Env = import("Env")

local Search = { Current = nil }

function Search.close()
	if Search.Current then
		Search.Current:Cleanup()
		Search.Current = nil
	end
end

local function reveal(window, entry)
	local tab, element = entry.tab, entry.element
	window:SelectTab(tab)
	task.delay(0.12, function()
		if not element.Row or not element.Row.Parent or not tab.Scroll.Parent then
			return
		end
		if element.Section and element.Section.Collapsed then
			element.Section:SetCollapsed(false)
		end
		local scroll = tab.Scroll
		local y = element.Row.AbsolutePosition.Y - scroll.AbsolutePosition.Y + scroll.CanvasPosition.Y - 60
		scroll.CanvasPosition = Vector2.new(0, math.max(0, y))
		element:Flash()
	end)
end

function Search.open(window)
	Search.close()
	local layer = State.Layers.Dialog
	if not layer then
		return
	end
	local maid = Maid.new()
	Search.Current = maid
	local backdrop = maid:Give(Util.new("TextButton", {
		Text = "",
		AutoButtonColor = false,
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 0.55,
		Theme = { BackgroundColor3 = "backdrop" },
		Parent = layer,
	}))
	maid:Connect(backdrop.Activated, Search.close)
	local width = math.min(460, Util.viewport().X - 32)
	local holder, panel = Util.popupPanel(layer, UDim2.fromOffset(width, 340), "popup_bg")
	maid:Give(holder)
	holder.AnchorPoint = Vector2.new(0.5, 0)
	holder.Position = UDim2.new(0.5, 0, 0, 90)
	local bar = Util.frame(panel, { Size = UDim2.new(1, 0, 0, 40) })
	local icon = Util.glyph(bar, "search", 14, "text_muted")
	icon.AnchorPoint = Vector2.new(0, 0.5)
	icon.Position = UDim2.new(0, 14, 0.5, 0)
	local box = Util.new("TextBox", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -48, 1, 0),
		Position = UDim2.fromOffset(38, 0),
		ClearTextOnFocus = false,
		Text = "",
		PlaceholderText = "Search settings",
		TextXAlignment = Enum.TextXAlignment.Left,
		TextStyle = "body",
		Theme = { TextColor3 = "text", PlaceholderColor3 = "text_faint" },
		Parent = bar,
	})
	Util.new("Frame", { Size = UDim2.new(1, 0, 0, 1), Position = UDim2.new(0, 0, 1, -1), Theme = { BackgroundColor3 = "border" }, Parent = bar })
	local list = Util.new("ScrollingFrame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 1, -40),
		Position = UDim2.fromOffset(0, 40),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 3,
		Theme = { ScrollBarImageColor3 = "text_faint" },
		Parent = panel,
	})
	Util.pad(list, 6, 6, 6, 6)
	Util.list(list, "V", 2)
	local results = {}
	local function render()
		for _, c in ipairs(list:GetChildren()) do
			if c:IsA("TextButton") or c:IsA("TextLabel") then
				c:Destroy()
			end
		end
		results = {}
		local q = string.lower(box.Text)
		for _, entry in ipairs(window.Index) do
			local title = entry.element.Title or ""
			if title ~= "" and not entry.element.Destroyed and entry.tab.Visible and (q == "" or string.find(string.lower(title), q, 1, true) or string.find(string.lower(entry.tab.Name), q, 1, true)) then
				table.insert(results, entry)
			end
		end
		for i, entry in ipairs(results) do
			if i > 60 then
				break
			end
			local item = Util.new("TextButton", {
				Text = "",
				AutoButtonColor = false,
				Size = UDim2.new(1, 0, 0, 30),
				BackgroundTransparency = i == 1 and 0 or 1,
				Theme = { BackgroundColor3 = "item_hover" },
				LayoutOrder = i,
				Parent = list,
			})
			Util.corner(item, Theme.Sizes.radius_pill)
			Util.text(item, entry.element.Title, "body", "text", {
				Position = UDim2.fromOffset(10, 0),
				Size = UDim2.new(0.62, -10, 1, 0),
				AutomaticSize = Enum.AutomaticSize.None,
				TextTruncate = Enum.TextTruncate.AtEnd,
			})
			Util.text(item, entry.tab.Name, "secondary", "text_muted", {
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, -10, 0, 0),
				Size = UDim2.new(0.38, -10, 1, 0),
				AutomaticSize = Enum.AutomaticSize.None,
				TextXAlignment = Enum.TextXAlignment.Right,
				TextTruncate = Enum.TextTruncate.AtEnd,
			})
			maid:Connect(item.MouseEnter, function()
				item.BackgroundTransparency = 0
			end)
			maid:Connect(item.MouseLeave, function()
				if i ~= 1 then
					item.BackgroundTransparency = 1
				end
			end)
			maid:Connect(item.Activated, function()
				Search.close()
				reveal(window, entry)
			end)
		end
		if #results == 0 then
			Util.text(list, "No matching settings", "secondary", "text_muted", { Position = UDim2.fromOffset(10, 0) })
		end
	end
	maid:Connect(box:GetPropertyChangedSignal("Text"), render)
	maid:Connect(box.FocusLost, function(enter)
		if enter and results[1] then
			local first = results[1]
			Search.close()
			reveal(window, first)
		end
	end)
	maid:Connect(Env.UserInputService.InputBegan, function(input)
		if input.KeyCode == Enum.KeyCode.Escape then
			Search.close()
		end
	end)
	render()
	task.defer(function()
		if box.Parent then
			box:CaptureFocus()
		end
	end)
end

return Search
end

__modules["Section"] = function(...)
local import = ...
local Theme = import("Theme")
local Util = import("Util")
local Maid = import("Maid")
local Toggle = import("Elements/Toggle")
local Button = import("Elements/Button")
local Slider = import("Elements/Slider")
local Segmented = import("Elements/Segmented")
local Dropdown = import("Elements/Dropdown")
local Input = import("Elements/Input")
local Keybind = import("Elements/Keybind")
local ColorPicker = import("Elements/ColorPicker")
local Text = import("Elements/Text")
local Display = import("Elements/Display")
local Tbl = import("Elements/Table")
local Roulette = import("Elements/Roulette")
local Base = import("Elements/Base")

local Section = {}
Section.__index = Section

Section.Constructors = {
	Toggle = Toggle.new,
	Button = Button.new,
	Slider = Slider.new,
	Segmented = Segmented.new,
	Dropdown = Dropdown.new,
	Input = Input.new,
	Keybind = Keybind.new,
	ColorPicker = ColorPicker.new,
	Label = Text.label,
	Paragraph = Text.paragraph,
	Banner = Text.banner,
	Progress = Display.progress,
	StatStrip = Display.statStrip,
	PillRow = Display.pillRow,
	Card = Display.card,
	Table = Tbl.table,
	LogBox = Tbl.logBox,
	Roulette = Roulette.new,
}

for name, ctor in pairs(Section.Constructors) do
	Section["Add" .. name] = function(self, opts)
		local ok, obj = Util.safe("Add" .. name, ctor, self, opts)
		if not ok or not obj then
			return nil
		end
		table.insert(self.Elements, obj)
		self:Relayout()
		if self.Tab and self.Tab._NoteGrowth then
			self.Tab:_NoteGrowth(self)
		end
		return obj
	end
end

local function spacedLabel(parent, text, order)
	local row = Util.frame(parent, { Size = UDim2.fromOffset(0, 14), AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = order })
	Util.list(row, "H", 1, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)
	local upper = string.upper(text)
	local i = 0
	for _, code in utf8.codes(upper) do
		i = i + 1
		local ch = utf8.char(code)
		Util.text(row, ch == " " and "  " or ch, "header_compact", "text_muted", { LayoutOrder = i })
	end
	return row
end

function Section.new(tab, opts)
	opts = opts or {}
	local density = opts.Density or tab.Density or "Compact"
	local self = setmetatable({
		Tab = tab,
		Options = opts,
		Elements = {},
		Maid = Maid.new(),
		Order = 0,
		Collapsed = false,
		Title = tostring(opts.Title or ""),
		Metrics = Theme.metrics(density),
		ShowDescriptions = tab.ShowDescriptions,
		Column = tonumber(opts.Column),
		Span = opts.Span == "Full" and "Full" or nil,
	}, Section)
	local M = self.Metrics
	local compact = M.name == "Compact"
	local frame = Util.frame(nil, {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
	})
	self.Maid:Give(frame)
	self.Frame = frame
	Util.list(frame, "V", M.section_gap)

	local hasHeader = self.Title ~= "" or (not compact and opts.Description ~= nil)
	if hasHeader and compact then
		local header = Util.frame(frame, { Size = UDim2.new(1, 0, 0, M.header_h), LayoutOrder = 1 })
		local label = spacedLabel(header, self.Title, 1)
		label.Position = UDim2.fromOffset(2, 2)
		self.TitleLabel = label
		if opts.Description and tostring(opts.Description) ~= "" then
			local Tooltip = import("Tooltip")
			Tooltip.attach(label, tostring(opts.Description), self.Maid)
		end
		self.Header = header
	elseif hasHeader then
		local header = Util.frame(frame, { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 1 })
		Util.list(header, "H", 10, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)
		local tile = Util.new("Frame", {
			Size = UDim2.fromOffset(28, 28),
			Theme = { BackgroundColor3 = "panel_bg" },
			LayoutOrder = 1,
			Parent = header,
		})
		Util.corner(tile, Theme.Sizes.radius_pill)
		Util.stroke(tile, "border")
		local icon = Util.icon(tile, opts.Icon, 14, "text_muted", string.sub(self.Title, 1, 1))
		icon.AnchorPoint = Vector2.new(0.5, 0.5)
		icon.Position = UDim2.fromScale(0.5, 0.5)
		local col = Util.frame(header, {
			Size = UDim2.new(1, -(38 + (opts.Collapsible and 30 or 0)), 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = 2,
		})
		Util.list(col, "V", 1)
		self.TitleLabel = Util.text(col, self.Title, "section", "text_strong", { LayoutOrder = 1 })
		self.DescLabel = Util.text(col, tostring(opts.Description or ""), "secondary", "text_muted", {
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			TextWrapped = true,
			LayoutOrder = 2,
		})
		self.DescLabel.Visible = opts.Description ~= nil and tostring(opts.Description) ~= ""
		self.Header = header
	end
	if hasHeader and opts.Collapsible then
		local size = compact and 18 or 24
		local btn = Util.new("TextButton", {
			Text = "",
			AutoButtonColor = false,
			Size = UDim2.fromOffset(size, size),
			BackgroundTransparency = 1,
			Theme = { BackgroundColor3 = "row_hover" },
			LayoutOrder = 3,
			Parent = self.Header,
		})
		if compact then
			btn.AnchorPoint = Vector2.new(1, 0)
			btn.Position = UDim2.new(1, 0, 0, 0)
		end
		Util.corner(btn, Theme.Sizes.radius_pill)
		local chev = Util.glyph(btn, "chevron_down", compact and 8 or 10, "text_muted", nil, true)
		chev.AnchorPoint = Vector2.new(0.5, 0.5)
		chev.Position = UDim2.fromScale(0.5, 0.5)
		self.Chevron = chev
		self.Maid:Connect(btn.Activated, function()
			self:SetCollapsed(not self.Collapsed)
		end)
		self.Maid:Connect(btn.MouseEnter, function()
			btn.BackgroundTransparency = 0
		end)
		self.Maid:Connect(btn.MouseLeave, function()
			btn.BackgroundTransparency = 1
		end)
	end

	local panel = Util.new("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Theme = { BackgroundColor3 = "panel_bg" },
		LayoutOrder = 2,
		Parent = frame,
	})
	Util.corner(panel, Theme.Sizes.radius_panel)
	Util.stroke(panel, "border")
	Util.list(panel, "V", 0)
	self.Panel = panel
	self.Container = panel
	if tab.PlaceSection then
		tab:PlaceSection(self)
	end
	if opts.Collapsed then
		self:SetCollapsed(true)
	end
	return self
end

function Section:EstimateHeight()
	local measured = self.Frame.AbsoluteSize.Y
	if measured > 0 and self.Frame.Parent and #self.Elements > 0 then
		local rows = 0
		for _, e in ipairs(self.Elements) do
			if e.Row and e.Row.AbsoluteSize.Y > 0 then
				rows = rows + 1
			end
		end
		if rows == #self.Elements then
			return measured
		end
	end
	local M = self.Metrics
	local h = self.Header and (M.header_h + M.section_gap) or 0
	for _, e in ipairs(self.Elements) do
		if e.Visible ~= false then
			local kind = e.Kind
			if kind == "Table" or kind == "LogBox" then
				h = h + 200
			elseif kind == "StatStrip" or kind == "Paragraph" or kind == "Card" then
				h = h + 70
			else
				h = h + math.max(M.row_min, 40)
			end
		end
	end
	return h
end

local SettingsSection = {}

function SettingsSection.new(element)
	local content = Util.new("Frame", {
		Name = "Settings",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
	})
	Util.list(content, "V", 0)
	local section = setmetatable({
		Tab = nil,
		Hidden = true,
		Options = {},
		Elements = {},
		Maid = Maid.new(),
		Order = 0,
		Collapsed = false,
		Title = "",
		Metrics = Theme.metrics("Compact"),
		ShowDescriptions = false,
		Frame = content,
		Panel = content,
		Container = content,
	}, Section)
	section.Maid:Give(content)
	return section
end

Base.Element.AddSettings = function(self, builder)
	if type(builder) ~= "function" then
		return self
	end
	if not self._Settings then
		local section = SettingsSection.new(self)
		self.Maid:Give(section)
		self._Settings = section
	end
	Util.safe("AddSettings", builder, self._Settings)
	self._Settings.Panel.Visible = true
	if self.Kind == "Toggle" and self.Dots then
		return self
	end
	if self._SettingsButton or not self.Control then
		return self
	end
	local size = self.Metrics.dots
	local dots = Util.new("TextButton", {
		Name = "Settings",
		Text = "",
		AutoButtonColor = false,
		Size = UDim2.fromOffset(size, size),
		BackgroundTransparency = 1,
		LayoutOrder = 99,
		Theme = { BackgroundColor3 = "button_hover" },
		Parent = self.Control,
	})
	Util.corner(dots, Theme.Sizes.radius_pill)
	local icon = Util.glyph(dots, "dots", 14, "text_muted")
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Position = UDim2.fromScale(0.5, 0.5)
	self._SettingsButton = dots
	self.Maid:Connect(dots.MouseEnter, function()
		Util.tween(dots, { BackgroundTransparency = 0 }, 0.12)
	end)
	self.Maid:Connect(dots.MouseLeave, function()
		Util.tween(dots, { BackgroundTransparency = 1 }, 0.12)
	end)
	self.Maid:Connect(dots.Activated, function()
		if not self:Enabled() then
			return
		end
		local Popup = import("Popup")
		if Popup.Current and Popup.Current.anchor == dots then
			Popup.close()
			return
		end
		local content = self._Settings.Frame
		local estimate = math.max(40, #self._Settings.Elements * 28 + 12)
		Popup.open(dots, 240, estimate, function(panel, maid, handle)
			Util.pad(panel, 6, 0, 6, 0)
			content.Parent = panel
			maid:Connect(content:GetPropertyChangedSignal("AbsoluteSize"), function()
				handle.Resize(content.AbsoluteSize.Y + 12)
			end)
			task.defer(function()
				if content.Parent == panel and content.AbsoluteSize.Y > 0 then
					handle.Resize(content.AbsoluteSize.Y + 12)
				end
			end)
		end, function()
			if content.Parent then
				content.Parent = nil
			end
		end)
	end)
	return self
end

Section.SettingsSection = SettingsSection

function Section:NextOrder()
	self.Order = self.Order + 1
	return self.Order
end

function Section:Relayout()
	local alive = {}
	for _, e in ipairs(self.Elements) do
		if not e.Destroyed then
			table.insert(alive, e)
		end
	end
	self.Elements = alive
	table.sort(alive, function(a, b)
		return (a.Row and a.Row.LayoutOrder or 0) < (b.Row and b.Row.LayoutOrder or 0)
	end)
	local first = true
	for _, e in ipairs(alive) do
		if e.Hairline then
			e.Hairline.Visible = not first
		end
		if e.Visible then
			first = false
		end
	end
	self.Panel.Visible = not self.Collapsed and #alive > 0
end

function Section:SetCollapsed(b)
	self.Collapsed = b == true
	if self.Chevron then
		Util.tween(self.Chevron, { Rotation = self.Collapsed and -90 or 0 })
	end
	self:Relayout()
	return self
end

function Section:SetVisible(b)
	self.Frame.Visible = b ~= false
	return self
end

function Section:SetTitle(text)
	if self.TitleLabel then
		self.TitleLabel.Text = tostring(text or "")
	end
	return self
end

function Section:SetDescription(text)
	if self.DescLabel then
		self.DescLabel.Text = tostring(text or "")
		self.DescLabel.Visible = self.DescLabel.Text ~= ""
	end
	return self
end

function Section:Destroy()
	if self.Destroyed then
		return
	end
	self.Destroyed = true
	for _, e in ipairs(self.Elements) do
		e:Destroy()
	end
	self.Elements = {}
	if self.Tab and self.Tab.ForgetSection then
		self.Tab:ForgetSection(self)
	end
	self.Maid:Cleanup()
end

return Section
end

__modules["Sidebar"] = function(...)
local import = ...
local Theme = import("Theme")
local Util = import("Util")
local Tooltip = import("Tooltip")
local Perf = import("Perf")
local Toggle = import("Elements/Toggle")

local Sidebar = {}
Sidebar.__index = Sidebar

local COLLAPSED_W = 52

function Sidebar.new(window, parent, opts)
	local self = setmetatable({
		Window = window,
		Maid = window.Maid,
		Groups = {},
		Items = {},
		Collapsed = false,
		Width = tonumber(opts.SidebarWidth) or 190,
		FooterStats = {},
		FooterMax = { FPS = 240, Ping = 300, Memory = 4096 },
	}, Sidebar)
	if type(opts.FooterMax) == "table" then
		for k, v in pairs(opts.FooterMax) do
			self.FooterMax[k] = tonumber(v) or self.FooterMax[k]
		end
	end

	local frame = Util.new("Frame", {
		Size = UDim2.new(0, self.Width, 1, 0),
		Theme = { BackgroundColor3 = "sidebar_bg" },
		Parent = parent,
	})
	Util.corner(frame, Theme.Sizes.radius_panel)
	Util.new("Frame", { Size = UDim2.new(1, 0, 0, 12), Theme = { BackgroundColor3 = "sidebar_bg" }, Parent = frame })
	Util.new("Frame", { Size = UDim2.new(0, 12, 1, 0), Position = UDim2.new(1, -12, 0, 0), Theme = { BackgroundColor3 = "sidebar_bg" }, Parent = frame })
	Util.new("Frame", { Size = UDim2.new(0, 1, 1, 0), Position = UDim2.new(1, -1, 0, 0), Theme = { BackgroundColor3 = "border" }, ZIndex = 3, Parent = frame })
	self.Frame = frame

	local headerSlot = Util.frame(frame, { Size = UDim2.new(1, -1, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, ZIndex = 2 })
	Util.pad(headerSlot, 10, 8, 0, 8)
	self.HeaderSlot = headerSlot

	local nav = Util.new("ScrollingFrame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -1, 1, 0),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 2,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		Theme = { ScrollBarImageColor3 = "text_faint" },
		ZIndex = 2,
		Parent = frame,
	})
	Util.pad(nav, 8, 8, 8, 8)
	Util.list(nav, "V", 1)
	self.Nav = nav

	self.ToolRow = Util.frame(nav, { Size = UDim2.new(1, 0, 0, 22), LayoutOrder = 0, Visible = false })
	self.ToolButton = self:_CollapseButton(self.ToolRow)

	local footer = Util.frame(frame, {
		Size = UDim2.new(1, -1, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Visible = opts.ShowFooter ~= false,
		ZIndex = 2,
	})
	Util.new("Frame", { Size = UDim2.new(1, -16, 0, 1), Position = UDim2.fromOffset(8, 0), Theme = { BackgroundColor3 = "border" }, Parent = footer })
	local footerBody = Util.frame(footer, { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y })
	Util.pad(footerBody, 10, 12, 12, 12)
	Util.list(footerBody, "V", 6)
	self.Footer = footer
	self.FooterBody = footerBody
	self.FooterEnabled = opts.ShowFooter ~= false
	self:_BuildFooter()

	local function layout()
		local top = headerSlot.AbsoluteSize.Y
		local bottom = footer.Visible and footer.AbsoluteSize.Y or 0
		nav.Position = UDim2.fromOffset(0, top)
		nav.Size = UDim2.new(1, -1, 1, -(top + bottom))
	end
	self.Maid:Connect(headerSlot:GetPropertyChangedSignal("AbsoluteSize"), layout)
	self.Maid:Connect(footer:GetPropertyChangedSignal("AbsoluteSize"), layout)
	self.Maid:Connect(footer:GetPropertyChangedSignal("Visible"), layout)
	self.Maid:Connect(frame:GetPropertyChangedSignal("AbsoluteSize"), layout)
	task.defer(layout)
	self._Layout = layout
	return self
end

function Sidebar:_CollapseButton(parent)
	local btn = Util.new("TextButton", {
		Text = "",
		AutoButtonColor = false,
		Size = UDim2.fromOffset(20, 20),
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0.5, 0),
		BackgroundTransparency = 1,
		Theme = { BackgroundColor3 = "row_hover" },
		Parent = parent,
	})
	Util.corner(btn, Theme.Sizes.radius_pill)
	local g = Util.glyph(btn, "chevron_left", 10, "text_faint", nil, true)
	g.AnchorPoint = Vector2.new(0.5, 0.5)
	g.Position = UDim2.fromScale(0.5, 0.5)
	btn:SetAttribute("Glyph", true)
	self.Maid:Connect(btn.MouseEnter, function()
		btn.BackgroundTransparency = 0
	end)
	self.Maid:Connect(btn.MouseLeave, function()
		btn.BackgroundTransparency = 1
	end)
	self.Maid:Connect(btn.Activated, function()
		self:SetCollapsed(not self.Collapsed)
	end)
	Tooltip.attach(btn, function()
		return self.Collapsed and "Expand sidebar" or "Collapse sidebar"
	end, self.Maid)
	return btn
end

function Sidebar:_FirstNamedGroup()
	for _, g in ipairs(self.Groups) do
		if g.Name and g.Frame.Visible then
			return g
		end
	end
	return nil
end

function Sidebar:_RefreshCollapseButton()
	local first = self:_FirstNamedGroup()
	for _, g in ipairs(self.Groups) do
		if g.CollapseButton then
			g.CollapseButton.Visible = (g == first) and not self.Collapsed
		end
	end
	self.ToolRow.Visible = self.Collapsed or first == nil
	self.ToolButton.AnchorPoint = self.Collapsed and Vector2.new(0.5, 0.5) or Vector2.new(1, 0.5)
	self.ToolButton.Position = self.Collapsed and UDim2.fromScale(0.5, 0.5) or UDim2.new(1, 0, 0.5, 0)
	local g = self.ToolButton:FindFirstChild("Glyph")
	if g then
		g.Rotation = self.Collapsed and 180 or 0
	end
end

function Sidebar:AddGroup(name, opts)
	opts = opts or {}
	local group = {
		Name = name and tostring(name) or nil,
		Collapsible = opts.Collapsible == true,
		Folded = opts.Folded == true,
		Items = {},
	}
	local frame = Util.frame(self.Nav, { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = #self.Groups + 1 })
	Util.list(frame, "V", 1)
	group.Frame = frame
	local sep = Util.frame(frame, { Size = UDim2.new(1, 0, 0, 13), LayoutOrder = 0, Visible = false })
	Util.new("Frame", { Size = UDim2.new(1, -12, 0, 1), Position = UDim2.fromOffset(6, 6), Theme = { BackgroundColor3 = "border" }, Parent = sep })
	group.Separator = sep
	if group.Name then
		local labelRow = Util.new("TextButton", {
			Text = "",
			AutoButtonColor = false,
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 24),
			LayoutOrder = 1,
			Parent = frame,
		})
		local label = Util.text(labelRow, group.Name, "label", "text_faint", {
			Position = UDim2.fromOffset(6, 0),
			Size = UDim2.new(1, -40, 1, 0),
			AutomaticSize = Enum.AutomaticSize.None,
		})
		group.Label = labelRow
		if group.Collapsible then
			local chev = Util.glyph(labelRow, "chevron_down", 8, "text_faint", nil, true)
			chev.AnchorPoint = Vector2.new(0, 0.5)
			chev.Position = UDim2.new(0, 10 + #group.Name * 6, 0.5, 0)
			group.Chevron = chev
			self.Maid:Connect(labelRow.Activated, function()
				group.Folded = not group.Folded
				self:_RefreshGroup(group)
			end)
		end
		group.CollapseButton = self:_CollapseButton(labelRow)
		label.Name = "Label"
	end
	local items = Util.frame(frame, { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 2 })
	Util.list(items, "V", 1)
	group.Container = items
	table.insert(self.Groups, group)
	self:_RefreshGroup(group)
	self:_RefreshCollapseButton()
	return group
end

function Sidebar:_RefreshGroup(group)
	local index = table.find(self.Groups, group) or 1
	group.Separator.Visible = self.Collapsed and index > 1
	if group.Label then
		group.Label.Visible = not self.Collapsed
		group.Label.Size = UDim2.new(1, 0, 0, index > 1 and 30 or 24)
	end
	if group.Chevron then
		group.Chevron.Rotation = group.Folded and -90 or 0
	end
	group.Container.Visible = self.Collapsed or not group.Folded
end

function Sidebar:GetGroup(name)
	for _, g in ipairs(self.Groups) do
		if g.Name == name then
			return g
		end
	end
	return nil
end

function Sidebar:AddTab(tab)
	local group
	if tab.GroupName then
		group = self:GetGroup(tab.GroupName) or self:AddGroup(tab.GroupName)
	else
		local last = self.Groups[#self.Groups]
		if last and last.Name == nil then
			group = last
		else
			group = self:AddGroup(nil)
		end
	end
	local item = Util.new("TextButton", {
		Text = "",
		AutoButtonColor = false,
		Size = UDim2.new(1, 0, 0, Theme.Sizes.tab_item),
		BackgroundTransparency = 1,
		Theme = { BackgroundColor3 = "row_hover" },
		LayoutOrder = #group.Items + 1,
		Visible = tab.Visible,
		Parent = group.Container,
	})
	Util.corner(item, Theme.Sizes.radius_pill)
	local icon = Util.icon(item, tab.Icon, 14, "text_secondary", string.sub(tab.Name, 1, 1))
	icon.AnchorPoint = Vector2.new(0, 0.5)
	icon.Position = UDim2.new(0, 9, 0.5, 0)
	local label = Util.text(item, tab.Name, "body", "text_secondary", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 31, 0.5, 0),
		Size = UDim2.new(1, -72, 1, 0),
		AutomaticSize = Enum.AutomaticSize.None,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	local badge = Util.new("Frame", {
		Size = UDim2.fromOffset(0, 18),
		AutomaticSize = Enum.AutomaticSize.X,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -6, 0.5, 0),
		Theme = { BackgroundColor3 = "panel_bg" },
		Visible = false,
		Parent = item,
	})
	Util.corner(badge, Theme.Sizes.radius_pill)
	Util.stroke(badge, "border")
	Util.pad(badge, 0, 6, 0, 6)
	local badgeLabel = Util.text(badge, "", "mono_tiny", "text_secondary", { Size = UDim2.new(0, 0, 1, 0), AutomaticSize = Enum.AutomaticSize.X })
	local entry = { Tab = tab, Button = item, Icon = icon, Label = label, Badge = badge, BadgeLabel = badgeLabel, Group = group, Hover = false }
	self.Items[tab] = entry
	table.insert(group.Items, entry)
	self.Maid:Connect(item.MouseEnter, function()
		entry.Hover = true
		self:_Paint(entry)
	end)
	self.Maid:Connect(item.MouseLeave, function()
		entry.Hover = false
		self:_Paint(entry)
	end)
	self.Maid:Connect(item.Activated, function()
		self.Window:SelectTab(tab)
	end)
	Tooltip.attach(item, function()
		return self.Collapsed and tab.Name or nil
	end, self.Maid)
	self:SetBadge(tab, tab.Badge)
	self:_ApplyItemMode(entry)
	self:_Paint(entry)
	self:_RefreshCollapseButton()
	return entry
end

function Sidebar:_ApplyItemMode(entry)
	local c = self.Collapsed
	entry.Label.Visible = not c
	entry.Icon.AnchorPoint = c and Vector2.new(0.5, 0.5) or Vector2.new(0, 0.5)
	entry.Icon.Position = c and UDim2.fromScale(0.5, 0.5) or UDim2.new(0, 9, 0.5, 0)
	entry.Badge.Visible = not c and entry.Tab.Badge ~= nil and tostring(entry.Tab.Badge) ~= ""
end

function Sidebar:_Paint(entry)
	local selected = self.Window.Selected == entry.Tab
	Theme.bind(entry.Button, "BackgroundColor3", selected and "row_selected" or "row_hover")
	entry.Button.BackgroundTransparency = (selected or entry.Hover) and 0 or 1
	local token = selected and "text_strong" or "text_secondary"
	Theme.bind(entry.Label, "TextColor3", token)
	if entry.Icon:IsA("ImageLabel") then
		Theme.bind(entry.Icon, "ImageColor3", token)
	elseif entry.Icon:IsA("TextLabel") then
		Theme.bind(entry.Icon, "TextColor3", token)
	end
end

function Sidebar:Refresh()
	for _, entry in pairs(self.Items) do
		self:_Paint(entry)
	end
end

function Sidebar:SetBadge(tab, n)
	local entry = self.Items[tab]
	if not entry then
		return
	end
	tab.Badge = n
	entry.BadgeLabel.Text = n == nil and "" or tostring(n)
	self:_ApplyItemMode(entry)
end

function Sidebar:SetTabVisible(tab, visible)
	local entry = self.Items[tab]
	if entry then
		entry.Button.Visible = visible
	end
end

function Sidebar:SetTabTitle(tab, title)
	local entry = self.Items[tab]
	if entry then
		entry.Label.Text = title
	end
end

function Sidebar:RemoveTab(tab)
	local entry = self.Items[tab]
	if not entry then
		return
	end
	self.Items[tab] = nil
	local list = entry.Group.Items
	for i, e in ipairs(list) do
		if e == entry then
			table.remove(list, i)
			break
		end
	end
	entry.Button:Destroy()
end

function Sidebar:SetCollapsed(b)
	self.Collapsed = b == true
	local w = self.Collapsed and COLLAPSED_W or self.Width
	Util.tween(self.Frame, { Size = UDim2.new(0, w, 1, 0) })
	self.Window:_OnSidebarWidth(w)
	for _, g in ipairs(self.Groups) do
		self:_RefreshGroup(g)
	end
	for _, entry in pairs(self.Items) do
		self:_ApplyItemMode(entry)
	end
	if self.HeaderCard then
		self.HeaderCard:SetCompact(self.Collapsed)
	end
	self.Footer.Visible = self.FooterEnabled and not self.Collapsed
	self:_RefreshCollapseButton()
	self.Window:_SaveUi({ sidebarCollapsed = self.Collapsed })
end

function Sidebar:SetHeader(opts)
	if self.HeaderCard then
		self.HeaderCard:Destroy()
		self.HeaderCard = nil
	end
	if not opts then
		return nil
	end
	local window = self.Window
	local maid = self.Maid
	local card = Util.new("Frame", {
		Size = UDim2.new(1, 0, 0, 48),
		Theme = { BackgroundColor3 = "panel_bg" },
		Parent = self.HeaderSlot,
	})
	Util.corner(card, Theme.Sizes.radius_panel)
	Util.stroke(card, "border")
	local tile = Util.new("TextButton", {
		Text = "",
		AutoButtonColor = false,
		Size = UDim2.fromOffset(30, 30),
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 8, 0.5, 0),
		Theme = { BackgroundColor3 = "app_bg" },
		Parent = card,
	})
	Util.corner(tile, Theme.Sizes.radius_pill)
	Util.stroke(tile, "border")
	local iconHolder = Util.frame(tile, { Size = UDim2.fromScale(1, 1) })
	local textCol = Util.frame(card, { Size = UDim2.new(1, -96, 1, 0), Position = UDim2.fromOffset(46, 0) })
	Util.list(textCol, "V", 0, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)
	local title = Util.text(textCol, tostring(opts.Title or ""), "bold", "text_strong", { LayoutOrder = 1 })
	local subtitle = Util.text(textCol, tostring(opts.Subtitle or ""), "secondary", "text_muted", { LayoutOrder = 2 })
	local toggleHolder = Util.frame(card, { Size = UDim2.fromOffset(34, 18), AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0) })
	local header = { Value = false }
	local icon
	local function paintIcon(on)
		if icon then
			icon:Destroy()
		end
		local token = on and "green" or "text_secondary"
		if opts.Icon then
			icon = Util.icon(iconHolder, opts.Icon, 14, token, "power")
		else
			icon = Util.glyph(iconHolder, "power", 14, token, "app_bg")
		end
		icon.AnchorPoint = Vector2.new(0.5, 0.5)
		icon.Position = UDim2.fromScale(0.5, 0.5)
	end
	local toggleBtn, renderToggle
	if opts.Toggle then
		toggleBtn, renderToggle = Toggle.build(toggleHolder, maid, "green", "text_strong")
	else
		toggleHolder.Visible = false
		textCol.Size = UDim2.new(1, -56, 1, 0)
	end
	function header:SetSubtitle(text, color)
		subtitle.Text = tostring(text or "")
		local token = color or opts.SubtitleColor
		if token then
			local Base = import("Elements/Base")
			Base.paint(subtitle, "TextColor3", token, "text_muted")
		end
		return header
	end
	function header:SetTitle(text)
		title.Text = tostring(text or "")
		return header
	end
	function header:Get()
		return header.Value
	end
	function header:Set(on, silent)
		header.Value = on == true
		if renderToggle then
			renderToggle(header.Value)
		end
		paintIcon(header.Value)
		if opts.Toggle and opts.Toggle.Subtitles ~= false then
			local onText = opts.Toggle.OnText or "Active"
			local offText = opts.Toggle.OffText or "Paused"
			header:SetSubtitle(header.Value and onText or offText, header.Value and "green_text" or "text_muted")
		end
		if not silent and opts.Toggle and opts.Toggle.Callback then
			Util.safe("Header toggle", opts.Toggle.Callback, header.Value)
		end
		if not silent then
			window:_OnHeaderToggle(header.Value, subtitle.Text)
		end
		return header
	end
	function header:SetCompact(compact)
		textCol.Visible = not compact
		toggleHolder.Visible = not compact and opts.Toggle ~= nil
		card.BackgroundTransparency = compact and 1 or 0
		local s = card:FindFirstChildOfClass("UIStroke")
		if s then
			s.Enabled = not compact
		end
		tile.AnchorPoint = compact and Vector2.new(0.5, 0.5) or Vector2.new(0, 0.5)
		tile.Position = compact and UDim2.fromScale(0.5, 0.5) or UDim2.new(0, 8, 0.5, 0)
	end
	function header:Destroy()
		card:Destroy()
	end
	if toggleBtn then
		maid:Connect(toggleBtn.Activated, function()
			header:Set(not header.Value)
		end)
	end
	maid:Connect(tile.Activated, function()
		if opts.Toggle then
			header:Set(not header.Value)
		end
	end)
	Tooltip.attach(tile, function()
		if not self.Collapsed then
			return nil
		end
		return tostring(opts.Title or "") .. (opts.Toggle and (header.Value and " (on)" or " (off)") or "")
	end, maid)
	if opts.SubtitleColor then
		header:SetSubtitle(opts.Subtitle, opts.SubtitleColor)
	end
	local default = opts.Toggle and opts.Toggle.Default == true
	header:Set(default, true)
	if not opts.Toggle then
		paintIcon(false)
		header:SetSubtitle(opts.Subtitle, opts.SubtitleColor)
	end
	self.HeaderCard = header
	header:SetCompact(self.Collapsed)
	return header
end

function Sidebar:_UsageRow(name, order)
	local row = Util.frame(self.FooterBody, { Size = UDim2.new(1, 0, 0, 16), LayoutOrder = order })
	Util.text(row, name, "small", "text_muted", { Size = UDim2.new(0, 52, 1, 0), AutomaticSize = Enum.AutomaticSize.None })
	local track = Util.new("Frame", {
		Size = UDim2.new(1, -112, 0, 3),
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 54, 0.5, 0),
		Theme = { BackgroundColor3 = "toggle_off" },
		Parent = row,
	})
	Util.corner(track, 2)
	local fill = Util.new("Frame", { Size = UDim2.fromScale(0, 1), Theme = { BackgroundColor3 = "text_secondary" }, Parent = track })
	Util.corner(fill, 2)
	local value = Util.text(row, "-", "mono_tiny", "text_secondary", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.new(0, 54, 1, 0),
		AutomaticSize = Enum.AutomaticSize.None,
		TextXAlignment = Enum.TextXAlignment.Right,
	})
	return { fill = fill, value = value }
end

function Sidebar:_BuildFooter()
	local rows = {
		{ key = "FPS", row = self:_UsageRow("FPS", 1), get = Perf.fps, unit = "" },
		{ key = "Ping", row = self:_UsageRow("Ping", 2), get = Perf.ping, unit = " ms" },
		{ key = "Memory", row = self:_UsageRow("Memory", 3), get = Perf.memory, unit = " MB" },
	}
	local session = Util.frame(self.FooterBody, { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 4 })
	Util.list(session, "V", 2)
	local top = Util.frame(session, { Size = UDim2.new(1, 0, 0, 16), LayoutOrder = 1 })
	Util.text(top, "Session", "small", "text_muted", { Size = UDim2.new(0.5, 0, 1, 0), AutomaticSize = Enum.AutomaticSize.None })
	local elapsed = Util.text(top, "0:00:00", "mono_tiny", "text_secondary", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.new(0.5, 0, 1, 0),
		AutomaticSize = Enum.AutomaticSize.None,
		TextXAlignment = Enum.TextXAlignment.Right,
	})
	self.StatsHolder = Util.frame(session, { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 2 })
	Util.list(self.StatsHolder, "V", 2)
	local function update()
		for _, r in ipairs(rows) do
			local ok, v = pcall(r.get)
			v = ok and tonumber(v) or nil
			local max = self.FooterMax[r.key] or 100
			local a = v and math.clamp(v / math.max(max, 1), 0, 1) or 0
			r.row.fill.Size = UDim2.fromScale(a, 1)
			local token = a > 0.92 and "red" or (a > 0.8 and "amber" or "text_secondary")
			Theme.bind(r.row.fill, "BackgroundColor3", token)
			Theme.bind(r.row.value, "TextColor3", token)
			r.row.value.Text = v and (Util.fmt(v) .. r.unit) or "--"
		end
		elapsed.Text = Perf.sessionText()
		for _, s in ipairs(self.FooterStats) do
			local ok, v = pcall(s.getter)
			s.value.Text = ok and tostring(v == nil and "-" or v) or "error"
		end
	end
	self.Maid:Give(Perf.onChanged(function()
		if self.Footer.Visible and self.Frame.Parent then
			update()
		end
	end))
	task.defer(update)
end

function Sidebar:AddFooterStat(name, getter)
	local line = Util.frame(self.StatsHolder, { Size = UDim2.new(1, 0, 0, 24), LayoutOrder = #self.FooterStats + 1 })
	Util.list(line, "H", 6, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Bottom)
	local value = Util.text(line, "-", "big", "text_strong", { LayoutOrder = 1 })
	Util.text(line, tostring(name or ""), "secondary", "text_muted", { LayoutOrder = 2 })
	local stat = { value = value, getter = type(getter) == "function" and getter or function()
		return getter
	end, line = line }
	table.insert(self.FooterStats, stat)
	return {
		Destroy = function()
			for i, s in ipairs(self.FooterStats) do
				if s == stat then
					table.remove(self.FooterStats, i)
					break
				end
			end
			line:Destroy()
		end,
	}
end

return Sidebar
end

__modules["State"] = function(...)
local import = ...

local State = {
	Library = nil,
	Gui = nil,
	Layers = {},
	Flags = {},
	FlagObjects = {},
	Windows = {},
	Tweens = {},
	Destroyed = false,
	MemoryConfigs = {},
	WarnedOnce = {},
}

function State.warnOnce(key, text)
	if State.WarnedOnce[key] then
		return
	end
	State.WarnedOnce[key] = true
	warn("[ArawadUI] " .. text)
end

return State
end

__modules["Tab"] = function(...)
local import = ...
local Theme = import("Theme")
local Util = import("Util")
local Maid = import("Maid")
local Section = import("Section")
local State = import("State")
local Popup = import("Popup")

local GAP = 12
local PAD = 12
local AUTO_COLUMN_W = 300
local SINGLE_BELOW = 600

local Tab = {}
Tab.__index = Tab

function Tab.new(window, opts)
	opts = opts or {}
	local self = setmetatable({
		Window = window,
		Name = tostring(opts.Name or opts.Title or "Tab"),
		Icon = opts.Icon,
		GroupName = opts.Group,
		Badge = opts.Badge,
		Visible = opts.Visible ~= false,
		Sections = {},
		Maid = Maid.new(),
		Order = 0,
		Bands = {},
		ColumnsOption = opts.Columns or "auto",
		ColumnCount = 0,
		Density = (opts.Density == "Comfortable" or opts.Density == "Compact") and opts.Density or window.Density or "Compact",
		ShowDescriptions = opts.ShowDescriptions,
	}, Tab)
	if self.ShowDescriptions == nil then
		self.ShowDescriptions = window.ShowDescriptions
	end

	local page = Util.frame(window.Content, { Size = UDim2.fromScale(1, 1), Visible = false, Name = "Page" })
	self.Maid:Give(page)
	self.Page = page

	local header = Util.frame(page, { Size = UDim2.new(1, 0, 0, Theme.Sizes.header) })
	Util.new("Frame", {
		Size = UDim2.new(1, 0, 0, 1),
		Position = UDim2.new(0, 0, 1, -1),
		Theme = { BackgroundColor3 = "border" },
		Parent = header,
	})
	local left = Util.frame(header, { Size = UDim2.new(1, -16, 1, 0), Position = UDim2.fromOffset(16, 0) })
	Util.list(left, "H", 8, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)
	local icon = Util.icon(left, opts.Icon, 14, "text_muted", nil)
	icon.LayoutOrder = 1
	icon.Visible = opts.Icon ~= nil
	self.TitleLabel = Util.text(left, self.Name, "title", "text_strong", { LayoutOrder = 2 })
	local chip = Util.new("Frame", {
		Size = UDim2.fromOffset(0, 20),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		Visible = false,
		LayoutOrder = 3,
		Parent = left,
	})
	Util.corner(chip, Theme.Sizes.radius_pill)
	Util.stroke(chip, "border")
	Util.pad(chip, 0, 8, 0, 8)
	self.ChipLabel = Util.text(chip, "", "secondary", "text_secondary", { Size = UDim2.new(0, 0, 1, 0), AutomaticSize = Enum.AutomaticSize.X })
	self.Chip = chip
	local right = Util.frame(header, { Size = UDim2.new(1, -16, 1, 0) })
	Util.list(right, "H", 8, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center)
	self.HeaderRight = right

	local scroll = Util.new("ScrollingFrame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 1, -Theme.Sizes.header),
		Position = UDim2.fromOffset(0, Theme.Sizes.header),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 3,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar,
		Theme = { ScrollBarImageColor3 = "text_faint" },
		Parent = page,
	})
	Util.pad(scroll, PAD, PAD, PAD, PAD)
	Util.list(scroll, "V", GAP)
	self.Scroll = scroll
	self.ColumnCount = self:_WantedColumns()
	self._ReflowToken = 0
	self.Maid:Connect(scroll:GetPropertyChangedSignal("AbsoluteSize"), function()
		self:_ScheduleReflow()
	end)

	if opts.Chip then
		self:SetChip(opts.Chip)
	end
	window.Sidebar:AddTab(self)
	return self
end

function Tab:NextOrder()
	self.Order = self.Order + 1
	return self.Order
end

function Tab:_PageWidth()
	local w = self.Scroll.AbsoluteWindowSize.X
	if w <= 0 then
		w = self.Scroll.AbsoluteSize.X
	end
	return math.max(0, w - PAD * 2)
end

function Tab:_WantedColumns()
	local width = self:_PageWidth()
	if width <= 0 then
		local main = self.Window.Main
		local mainW = main and main.Size.X.Offset or 860
		if main and main.Size.X.Scale > 0 then
			mainW = Util.viewport().X - 16
		end
		local side = self.Window.Sidebar and self.Window.Sidebar.Frame and self.Window.Sidebar.Frame.Size.X.Offset or 190
		width = math.max(0, mainW - side - PAD * 2)
	end
	if width < SINGLE_BELOW then
		return 1
	end
	local opt = self.ColumnsOption
	if type(opt) == "number" then
		return math.clamp(math.floor(opt), 1, 3)
	end
	return math.clamp(math.floor(width / AUTO_COLUMN_W), 1, 3)
end

function Tab:_ColumnWidth(n)
	local width = self:_PageWidth()
	if width <= 0 then
		return nil
	end
	return math.max(1, math.floor((width - GAP * (n - 1)) / n))
end

function Tab:_NewBand(kind)
	local band = { kind = kind, sections = {}, columns = {} }
	band.frame = Util.frame(self.Scroll, {
		Name = kind == "full" and "FullBand" or "ColumnBand",
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = self:NextOrder(),
	})
	if kind == "columns" then
		Util.list(band.frame, "H", GAP, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Top)
		self:_BuildColumns(band, self.ColumnCount)
	else
		Util.list(band.frame, "V", GAP)
	end
	table.insert(self.Bands, band)
	return band
end

function Tab:_BuildColumns(band, n)
	for _, c in ipairs(band.columns) do
		c.frame.Parent = nil
	end
	local old = band.columns
	band.columns = {}
	local w = self:_ColumnWidth(n)
	for i = 1, n do
		local frame = Util.frame(band.frame, {
			Name = "Column" .. i,
			Size = w and UDim2.fromOffset(w, 0) or UDim2.new(1 / n, -math.floor(GAP * (n - 1) / n), 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = i,
		})
		Util.list(frame, "V", GAP)
		band.columns[i] = { frame = frame, load = 0 }
	end
	for _, c in ipairs(old) do
		c.frame:Destroy()
	end
end

function Tab:_Assign(band, section)
	local n = #band.columns
	local target
	if section.Column then
		target = band.columns[math.clamp(math.floor(section.Column), 1, n)]
	else
		target = band.columns[1]
		for _, c in ipairs(band.columns) do
			if c.load < target.load then
				target = c
			end
		end
	end
	section.Frame.LayoutOrder = section._Order
	section.Frame.Parent = target.frame
	target.load = target.load + section:EstimateHeight() + GAP
	section._ColumnLoad = target
end

function Tab:PlaceSection(section)
	section._Order = self:NextOrder()
	if section.Span == "Full" then
		local band = self:_NewBand("full")
		table.insert(band.sections, section)
		section.Frame.LayoutOrder = section._Order
		section.Frame.Parent = band.frame
		self._CurrentBand = nil
		section._Band = band
		return
	end
	local band = self._CurrentBand
	if not band then
		band = self:_NewBand("columns")
		self._CurrentBand = band
	end
	table.insert(band.sections, section)
	section._Band = band
	self:_Assign(band, section)
end

function Tab:_NoteGrowth(section)
	local slot = section._ColumnLoad
	if slot then
		slot.load = slot.load + math.max(section.Metrics.row_min, 40)
	end
end

function Tab:ForgetSection(section)
	local band = section._Band
	if band then
		for i, s in ipairs(band.sections) do
			if s == section then
				table.remove(band.sections, i)
				break
			end
		end
	end
	for i, s in ipairs(self.Sections) do
		if s == section then
			table.remove(self.Sections, i)
			break
		end
	end
end

function Tab:_Busy()
	return Popup.Current ~= nil or (State.Interacting or 0) > 0
end

function Tab:_ScheduleReflow()
	self._ReflowToken = self._ReflowToken + 1
	local token = self._ReflowToken
	self.Maid:Give(task.delay(0.1, function()
		if token == self._ReflowToken and not self.Destroyed then
			self:Reflow()
		end
	end))
end

function Tab:Reflow(force)
	if self.Destroyed then
		return
	end
	if self:_Busy() and not force then
		self.Maid:Give(task.delay(0.25, function()
			if not self.Destroyed then
				self:Reflow()
			end
		end))
		return
	end
	local n = self:_WantedColumns()
	if n ~= self.ColumnCount or force then
		self.ColumnCount = n
		for _, band in ipairs(self.Bands) do
			if band.kind == "columns" then
				local sections = band.sections
				for _, sec in ipairs(sections) do
					sec.Frame.Parent = nil
				end
				self:_BuildColumns(band, n)
				for _, sec in ipairs(sections) do
					self:_Assign(band, sec)
				end
			end
		end
	end
	local w = self:_ColumnWidth(self.ColumnCount)
	if w then
		for _, band in ipairs(self.Bands) do
			for _, c in ipairs(band.columns) do
				c.frame.Size = UDim2.fromOffset(w, 0)
			end
		end
	end
end

function Tab:SetColumns(n)
	if n == "auto" or n == nil then
		self.ColumnsOption = "auto"
	else
		self.ColumnsOption = math.clamp(math.floor(tonumber(n) or 1), 1, 3)
	end
	self:Reflow(true)
	return self
end

function Tab:GetColumns()
	return self.ColumnCount
end

function Tab:AddSection(opts)
	if type(opts) == "string" then
		opts = { Title = opts }
	end
	local ok, s = Util.safe("AddSection", Section.new, self, opts or {})
	if not ok then
		return nil
	end
	table.insert(self.Sections, s)
	return s
end

function Tab:_DefaultSection()
	local last = self.Sections[#self.Sections]
	if last and last._Default and last._Order == self.Order then
		return last
	end
	local s = self:AddSection({})
	s._Default = true
	return s
end

for name in pairs(Section.Constructors) do
	Tab["Add" .. name] = function(self, opts)
		local s = self:_DefaultSection()
		return s["Add" .. name](s, opts)
	end
end

function Tab:AddDivider()
	local d = Util.frame(self.Scroll, { Size = UDim2.new(1, 0, 0, 1), LayoutOrder = self:NextOrder() })
	d.BackgroundTransparency = 0
	Theme.bind(d, "BackgroundColor3", "border")
	self._CurrentBand = nil
	return d
end

function Tab:AddSpacer(px)
	self._CurrentBand = nil
	return Util.frame(self.Scroll, { Size = UDim2.new(1, 0, 0, tonumber(px) or 8), LayoutOrder = self:NextOrder() })
end

function Tab:SetChip(text)
	if text == nil or tostring(text) == "" then
		self.Chip.Visible = false
	else
		self.ChipLabel.Text = tostring(text)
		self.Chip.Visible = true
	end
	return self
end

function Tab:AddHeaderButton(opts)
	opts = opts or {}
	local btn = Util.button(self.HeaderRight, {
		Text = opts.Text or "",
		Icon = opts.Icon,
		Style = opts.Primary and "Primary" or (opts.Style or "Default"),
	}, self.Maid)
	btn.Instance.LayoutOrder = -#self.HeaderRight:GetChildren()
	self.Maid:Connect(btn.Instance.Activated, function()
		Util.safe(opts.Text or "Header button", opts.Callback)
	end)
	return btn
end

function Tab:Select()
	self.Window:SelectTab(self)
	return self
end

function Tab:SetBadge(n)
	self.Badge = n
	self.Window.Sidebar:SetBadge(self, n)
	return self
end

function Tab:SetVisible(b)
	self.Visible = b ~= false
	self.Window.Sidebar:SetTabVisible(self, self.Visible)
	if not self.Visible and self.Window.Selected == self then
		self.Window:SelectFirst()
	end
	return self
end

function Tab:SetTitle(text)
	self.Name = tostring(text or self.Name)
	self.TitleLabel.Text = self.Name
	self.Window.Sidebar:SetTabTitle(self, self.Name)
	return self
end

function Tab:Destroy()
	if self.Destroyed then
		return
	end
	self.Destroyed = true
	local list = table.clone(self.Sections)
	for _, s in ipairs(list) do
		s:Destroy()
	end
	self.Sections = {}
	self.Window:_ForgetTab(self)
	self.Maid:Cleanup()
end

return Tab
end

__modules["Theme"] = function(...)
local import = ...
local Env = import("Env")

local Theme = {}

Theme.Defaults = {
	app_bg = "#0A0A0B",
	titlebar_bg = "#09090A",
	sidebar_bg = "#0D0D0F",
	panel_bg = "#111113",
	popup_bg = "#141417",
	border = "#1D1D21",
	border_faint = "#16161A",
	row_hover = "#131316",
	row_selected = "#1A1B1F",
	item_hover = "#2A2A2E",
	text = "#E6E6E9",
	text_strong = "#FFFFFF",
	text_secondary = "#B9B9C2",
	text_muted = "#8F8F99",
	text_faint = "#6C6C76",
	button_bg = "#131315",
	button_border = "#26262B",
	button_hover = "#1C1C20",
	button_press = "#0E0E10",
	button_border_hover = "#3A3A41",
	primary_bg = "#2D2D32",
	primary_border = "#3F3F46",
	primary_hover = "#38383E",
	green = "#22C55E",
	green_text = "#4ADE80",
	amber = "#F59E0B",
	red = "#EF4444",
	blue = "#60A5FA",
	purple = "#C084FC",
	cyan = "#22D3EE",
	pink = "#F472B6",
	gold = "#FBBF24",
	gray = "#A1A1AA",
	toggle_off = "#27272A",
	toggle_off_knob = "#71717A",
	toggle_on = "#C7C7CC",
	toggle_on_knob = "#1A1A1D",
	backdrop = "#000000",
	shadow = "#000000",
}

Theme.Sizes = {
	body = 12,
	secondary = 11,
	small = 10,
	title = 16,
	section = 13,
	radius_control = 8,
	radius_panel = 10,
	radius_pill = 6,
	radius_modal = 12,
	titlebar = 34,
	header = 40,
	tab_item = 31,
	row_pad_y = 12,
	row_pad_x = 16,
	indent = 24,
	tween = 0.15,
}

Theme.ShadowDefaults = { spread = 6, alpha = 0.9 }
Theme.Shadow = { spread = 6, alpha = 0.9, enabled = true }
Theme.ShadowListeners = {}

function Theme.onShadowChanged(fn)
	table.insert(Theme.ShadowListeners, fn)
end

local function shadowChanged()
	for _, fn in ipairs(Theme.ShadowListeners) do
		pcall(fn)
	end
end

Theme.Density = {
	Compact = {
		name = "Compact",
		row_pad_y = 3,
		row_pad_x = 10,
		row_min = 28,
		row_gap = 8,
		indent = 16,
		control_h = 22,
		control_w = 130,
		control_min_w = 110,
		toggle_w = 30,
		toggle_h = 16,
		knob = 12,
		slider_track = 96,
		slider_box = 40,
		swatch_w = 22,
		swatch_h = 16,
		button_pad = 10,
		chip_h = 18,
		dots = 22,
		item_h = 26,
		title_style = "row_compact",
		header_h = 18,
		section_gap = 6,
	},
	Comfortable = {
		name = "Comfortable",
		row_pad_y = 12,
		row_pad_x = 16,
		row_min = 0,
		row_gap = 12,
		indent = 24,
		control_h = 30,
		control_w = 180,
		control_min_w = 140,
		toggle_w = 34,
		toggle_h = 18,
		knob = 14,
		slider_track = 140,
		slider_box = 64,
		swatch_w = 40,
		swatch_h = 22,
		button_pad = 12,
		chip_h = 22,
		dots = 24,
		item_h = 30,
		title_style = "semibold",
		header_h = 40,
		section_gap = 10,
	},
}

function Theme.metrics(name)
	return Theme.Density[name] or Theme.Density.Compact
end

Theme.FontFamily = "rbxasset://fonts/families/BuilderSans.json"
Theme.Tokens = {}
Theme.Bindings = {}
Theme.FontBindings = {}
Theme.UseFallbackFont = false

local function toColor(v)
	if typeof(v) == "Color3" then
		return v
	end
	if type(v) == "string" then
		local ok, c = pcall(Color3.fromHex, v)
		if ok and c then
			return c
		end
	end
	return nil
end

for k, v in pairs(Theme.Defaults) do
	Theme.Tokens[k] = toColor(v)
end

function Theme.color(token)
	return Theme.Tokens[token] or Theme.Tokens.text
end

local function track(inst)
	pcall(function()
		inst.Destroying:Connect(function()
			Theme.Bindings[inst] = nil
			Theme.FontBindings[inst] = nil
		end)
	end)
end

function Theme.clear()
	Theme.Bindings = {}
	Theme.FontBindings = {}
end

function Theme.bind(inst, prop, token, skipApply)
	local list = Theme.Bindings[inst]
	if not list then
		list = {}
		Theme.Bindings[inst] = list
		if Theme.FontBindings[inst] == nil then
			track(inst)
		end
	end
	list[prop] = token
	if skipApply then
		return
	end
	pcall(function()
		inst[prop] = Theme.color(token)
	end)
end

function Theme.unbind(inst, prop)
	local list = Theme.Bindings[inst]
	if list then
		list[prop] = nil
	end
end

local styles = {
	body = { size = 13, weight = "Medium" },
	secondary = { size = 12, weight = "Regular" },
	small = { size = 11, weight = "Medium" },
	label = { size = 11, weight = "Bold" },
	title = { size = 16, weight = "Bold" },
	section = { size = 14, weight = "Bold" },
	bold = { size = 13, weight = "Bold" },
	semibold = { size = 13, weight = "SemiBold" },
	mono = { size = 12, mono = true },
	mono_small = { size = 11, mono = true },
	mono_tiny = { size = 11, mono = true },
	big = { size = 18, weight = "Bold" },
	row_compact = { size = 12, weight = "Medium" },
	header_compact = { size = 10, weight = "Bold" },
}

function Theme.font(style)
	local s = styles[style] or styles.body
	if s.mono then
		local ok, f = pcall(Font.fromEnum, Enum.Font.RobotoMono)
		if ok then
			return f, s.size
		end
		return Font.fromEnum(Enum.Font.Code), s.size
	end
	local weight = Enum.FontWeight[s.weight] or Enum.FontWeight.Medium
	if not Theme.UseFallbackFont then
		local ok, f = pcall(Font.new, Theme.FontFamily, weight)
		if ok and f then
			return f, s.size
		end
	end
	local bold = weight == Enum.FontWeight.Bold or weight == Enum.FontWeight.SemiBold
	return Font.fromEnum(bold and Enum.Font.GothamBold or Enum.Font.GothamMedium), s.size
end

function Theme.bindFont(inst, style)
	if Theme.FontBindings[inst] == nil and Theme.Bindings[inst] == nil then
		track(inst)
	end
	Theme.FontBindings[inst] = style
	local f, size = Theme.font(style)
	pcall(function()
		inst.FontFace = f
		inst.TextSize = size
	end)
end

function Theme.reapply()
	for inst, props in pairs(Theme.Bindings) do
		for prop, token in pairs(props) do
			pcall(function()
				inst[prop] = Theme.color(token)
			end)
		end
	end
end

function Theme.reapplyFonts()
	for inst, style in pairs(Theme.FontBindings) do
		local f = Theme.font(style)
		pcall(function()
			inst.FontFace = f
		end)
	end
end

function Theme.set(overrides)
	if type(overrides) ~= "table" then
		return
	end
	local shadowTouched = false
	for k, v in pairs(overrides) do
		if Theme.Defaults[k] ~= nil then
			local c = toColor(v)
			if c then
				Theme.Tokens[k] = c
			end
		elseif k == "shadow_spread" and tonumber(v) then
			Theme.Shadow.spread = math.clamp(math.floor(tonumber(v)), 0, 12)
			shadowTouched = true
		elseif k == "shadow_alpha" and tonumber(v) then
			Theme.Shadow.alpha = math.clamp(tonumber(v), 0.5, 0.99)
			shadowTouched = true
		end
	end
	Theme.reapply()
	if shadowTouched then
		shadowChanged()
	end
end

function Theme.setShadowEnabled(b)
	Theme.Shadow.enabled = b ~= false
	shadowChanged()
end

function Theme.reset()
	for k, v in pairs(Theme.Defaults) do
		Theme.Tokens[k] = toColor(v)
	end
	Theme.Shadow.spread = Theme.ShadowDefaults.spread
	Theme.Shadow.alpha = Theme.ShadowDefaults.alpha
	Theme.reapply()
	shadowChanged()
end

function Theme.overrides()
	local out = {}
	for k, v in pairs(Theme.Tokens) do
		local def = toColor(Theme.Defaults[k])
		if def and v ~= def then
			out[k] = "#" .. v:ToHex():upper()
		end
	end
	if Theme.Shadow.spread ~= Theme.ShadowDefaults.spread then
		out.shadow_spread = Theme.Shadow.spread
	end
	if Theme.Shadow.alpha ~= Theme.ShadowDefaults.alpha then
		out.shadow_alpha = Theme.Shadow.alpha
	end
	return out
end

function Theme.detectFont()
	task.spawn(function()
		local ok, width = pcall(function()
			local params = Instance.new("GetTextBoundsParams")
			params.Text = "Arawad"
			params.Size = 12
			params.Font = Font.new(Theme.FontFamily, Enum.FontWeight.Medium)
			params.Width = 1000
			local bounds = Env.TextService:GetTextBoundsAsync(params)
			return bounds.X
		end)
		if not ok or type(width) ~= "number" or width <= 0 then
			Theme.UseFallbackFont = true
			Theme.reapplyFonts()
		end
	end)
end

return Theme
end

__modules["Tooltip"] = function(...)
local import = ...
local Theme = import("Theme")
local State = import("State")
local Util = import("Util")

local Tooltip = { Frame = nil, Label = nil, Owner = nil, Token = 0, Delay = 0.4 }

local function ensure()
	local layer = State.Layers.Tooltip
	if not layer then
		return false
	end
	if Tooltip.Frame and Tooltip.Frame.Parent then
		return true
	end
	local f = Util.new("Frame", {
		Visible = false,
		AutomaticSize = Enum.AutomaticSize.XY,
		Size = UDim2.fromOffset(0, 0),
		Theme = { BackgroundColor3 = "popup_bg" },
		Parent = layer,
	})
	Util.corner(f, Theme.Sizes.radius_pill)
	Util.stroke(f, "border")
	Util.pad(f, 5, 8, 5, 8)
	Tooltip.Label = Util.text(f, "", "secondary", "text")
	Tooltip.Label.TextWrapped = false
	Tooltip.Frame = f
	return true
end

local function place()
	if not Tooltip.Frame then
		return
	end
	local m = Util.mousePos()
	local vp = Util.viewport()
	local size = Tooltip.Frame.AbsoluteSize
	local x = math.min(m.X + 12, vp.X - size.X - 6)
	local y = m.Y + 16
	if y + size.Y > vp.Y - 6 then
		y = m.Y - size.Y - 8
	end
	Tooltip.Frame.Position = UDim2.fromOffset(math.floor(x), math.floor(y))
end

function Tooltip.hide(owner)
	if owner and Tooltip.Owner ~= owner then
		return
	end
	Tooltip.Token = Tooltip.Token + 1
	Tooltip.Owner = nil
	if Tooltip.Frame then
		Tooltip.Frame.Visible = false
	end
end

function Tooltip.attach(gui, content, maid)
	if content == nil or not gui then
		return
	end
	maid:Connect(gui.MouseEnter, function()
		Tooltip.Token = Tooltip.Token + 1
		local my = Tooltip.Token
		Tooltip.Owner = gui
		task.delay(Tooltip.Delay, function()
			if Tooltip.Token ~= my or Tooltip.Owner ~= gui or not gui.Parent or State.Destroyed then
				return
			end
			local text = content
			if type(content) == "function" then
				local ok, r = Util.safe("Tooltip", content)
				text = ok and r or nil
			end
			if text == nil or tostring(text) == "" or not ensure() then
				return
			end
			Tooltip.Label.Text = tostring(text)
			Tooltip.Frame.Visible = true
			place()
		end)
	end)
	maid:Connect(gui.MouseMoved, function()
		if Tooltip.Owner == gui and Tooltip.Frame and Tooltip.Frame.Visible then
			place()
		end
	end)
	maid:Connect(gui.MouseLeave, function()
		Tooltip.hide(gui)
	end)
	maid:Give(function()
		Tooltip.hide(gui)
	end)
end

function Tooltip.reset()
	Tooltip.Token = Tooltip.Token + 1
	Tooltip.Owner = nil
	Tooltip.Frame = nil
	Tooltip.Label = nil
end

return Tooltip
end

__modules["Util"] = function(...)
local import = ...
local Env = import("Env")
local Theme = import("Theme")
local State = import("State")
local Icons = import("Icons")

local Util = {}

local TweenInfoDefault = TweenInfo.new(Theme.Sizes.tween, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

function Util.new(class, props, children)
	local inst = Instance.new(class)
	local parent = nil
	if props then
		if props.TextStyle then
			Theme.bindFont(inst, props.TextStyle)
		end
		if props.Theme then
			for prop, token in pairs(props.Theme) do
				Theme.bind(inst, prop, token)
			end
		end
		for k, v in pairs(props) do
			if k == "Parent" then
				parent = v
			elseif k ~= "Theme" and k ~= "TextStyle" then
				inst[k] = v
			end
		end
	end
	if children then
		for _, c in ipairs(children) do
			c.Parent = inst
		end
	end
	if inst:IsA("GuiObject") and props and props.BorderSizePixel == nil then
		inst.BorderSizePixel = 0
	end
	if parent then
		inst.Parent = parent
	end
	return inst
end

function Util.frame(parent, props)
	props = props or {}
	props.Parent = parent
	if props.BackgroundTransparency == nil and props.Theme == nil and props.BackgroundColor3 == nil then
		props.BackgroundTransparency = 1
	end
	return Util.new("Frame", props)
end

function Util.text(parent, text, style, token, props)
	props = props or {}
	props.Parent = parent
	props.Text = text or ""
	props.BackgroundTransparency = 1
	props.TextStyle = style or "body"
	props.Theme = props.Theme or { TextColor3 = token or "text" }
	if props.TextXAlignment == nil then
		props.TextXAlignment = Enum.TextXAlignment.Left
	end
	if props.Size == nil and props.AutomaticSize == nil then
		props.AutomaticSize = Enum.AutomaticSize.XY
		props.Size = UDim2.new(0, 0, 0, 0)
	end
	return Util.new("TextLabel", props)
end

function Util.corner(inst, radius)
	return Util.new("UICorner", { CornerRadius = UDim.new(0, radius or Theme.Sizes.radius_control), Parent = inst })
end

function Util.stroke(inst, token, thickness)
	return Util.new("UIStroke", {
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Thickness = thickness or 1,
		Theme = { Color = token or "border" },
		Parent = inst,
	})
end

function Util.pad(inst, top, right, bottom, left)
	return Util.new("UIPadding", {
		PaddingTop = UDim.new(0, top or 0),
		PaddingRight = UDim.new(0, right or top or 0),
		PaddingBottom = UDim.new(0, bottom or top or 0),
		PaddingLeft = UDim.new(0, left or right or top or 0),
		Parent = inst,
	})
end

function Util.list(inst, dir, padding, halign, valign)
	return Util.new("UIListLayout", {
		FillDirection = dir == "H" and Enum.FillDirection.Horizontal or Enum.FillDirection.Vertical,
		Padding = UDim.new(0, padding or 0),
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = halign or Enum.HorizontalAlignment.Left,
		VerticalAlignment = valign or Enum.VerticalAlignment.Top,
		Parent = inst,
	})
end

function Util.tween(inst, props, duration, style)
	if State.Destroyed then
		return nil
	end
	local info = TweenInfoDefault
	if duration or style then
		info = TweenInfo.new(duration or Theme.Sizes.tween, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	end
	local ok, tw = pcall(function()
		return Env.TweenService:Create(inst, info, props)
	end)
	if not ok or not tw then
		for k, v in pairs(props) do
			pcall(function()
				inst[k] = v
			end)
		end
		return nil
	end
	State.Tweens[tw] = true
	tw.Completed:Once(function()
		State.Tweens[tw] = nil
		tw:Destroy()
	end)
	tw:Play()
	return tw
end

function Util.tint(inst, prop, token, duration)
	Theme.bind(inst, prop, token, true)
	return Util.tween(inst, { [prop] = Theme.color(token) }, duration or 0.12)
end

function Util.cancelTweens()
	for tw in pairs(State.Tweens) do
		pcall(function()
			tw:Cancel()
			tw:Destroy()
		end)
	end
	State.Tweens = {}
end

local lastErrorToast = 0

function Util.report(where, err)
	local text = tostring(err)
	warn("[ArawadUI] " .. tostring(where) .. ": " .. text)
	local lib = State.Library
	if lib and lib.Notify and not State.Destroyed and os.clock() - lastErrorToast > 1 then
		lastErrorToast = os.clock()
		pcall(lib.Notify, lib, { Title = tostring(where), Text = text, Type = "error" })
	end
end

function Util.safe(where, callback, ...)
	if type(callback) ~= "function" then
		return true
	end
	local result = table.pack(pcall(callback, ...))
	if not result[1] then
		Util.report(where, result[2])
		return false, result[2]
	end
	return true, table.unpack(result, 2, result.n)
end

function Util.signal()
	local sig = { _handlers = {} }
	function sig:Connect(callback)
		local handle = { Connected = true }
		self._handlers[handle] = callback
		function handle.Disconnect()
			handle.Connected = false
			sig._handlers[handle] = nil
		end
		return handle
	end
	function sig:Fire(...)
		for _, callback in pairs(self._handlers) do
			Util.safe("Callback", callback, ...)
		end
	end
	function sig:Destroy()
		self._handlers = {}
	end
	return sig
end

function Util.isPress(input)
	return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
end

function Util.isMove(input)
	return input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch
end

function Util.origin()
	local layer = State.Layers.Windows
	if layer and layer.Parent then
		return layer.AbsolutePosition
	end
	return Vector2.zero
end

function Util.toLocal(absolute)
	return absolute - Util.origin()
end

function Util.inputPos(input)
	local p = Vector2.new(input.Position.X, input.Position.Y)
	local ok, inset = pcall(function()
		return Env.GuiService:GetGuiInset()
	end)
	if ok and typeof(inset) == "Vector2" then
		p = p + inset
	end
	return p + Util.origin()
end

function Util.mousePos()
	local ok, p = pcall(function()
		return Env.UserInputService:GetMouseLocation()
	end)
	if ok and typeof(p) == "Vector2" then
		return p
	end
	return Vector2.zero
end

function Util.drag(target, maid, handlers)
	local active = nil
	local startPos = nil
	maid:Give(function()
		if active then
			active = nil
			State.Interacting = math.max(0, (State.Interacting or 1) - 1)
		end
	end)
	maid:Connect(target.InputBegan, function(input)
		if active or not Util.isPress(input) then
			return
		end
		active = input
		startPos = Util.inputPos(input)
		State.Interacting = (State.Interacting or 0) + 1
		if handlers.onStart then
			Util.safe("Drag", handlers.onStart, input)
		end
	end)
	maid:Connect(Env.UserInputService.InputChanged, function(input)
		if not active then
			return
		end
		local touchMatch = input.UserInputType == Enum.UserInputType.Touch and active.UserInputType == Enum.UserInputType.Touch
		local mouseMatch = input.UserInputType == Enum.UserInputType.MouseMovement and active.UserInputType == Enum.UserInputType.MouseButton1
		if touchMatch or mouseMatch then
			local pos = Util.inputPos(input)
			if handlers.onMove then
				Util.safe("Drag", handlers.onMove, pos, pos - startPos)
			end
		end
	end)
	maid:Connect(Env.UserInputService.InputEnded, function(input)
		if not active then
			return
		end
		if input == active or input.UserInputType == active.UserInputType then
			local pos = Util.inputPos(input)
			active = nil
			State.Interacting = math.max(0, (State.Interacting or 1) - 1)
			if handlers.onEnd then
				Util.safe("Drag", handlers.onEnd, pos, pos - startPos)
			end
		end
	end)
end

function Util.hex(c)
	if typeof(c) ~= "Color3" then
		return "#FFFFFF"
	end
	return "#" .. string.upper(c:ToHex())
end

function Util.fromHex(s)
	if type(s) ~= "string" then
		return nil
	end
	local h = string.gsub(s, "^#", "")
	if not string.match(h, "^%x%x%x%x%x%x$") then
		return nil
	end
	local ok, c = pcall(Color3.fromHex, h)
	if ok then
		return c
	end
	return nil
end

function Util.round(v, step)
	step = step or 1
	if step <= 0 then
		return v
	end
	local r = math.floor(v / step + 0.5) * step
	local decimals = 0
	local s = tostring(step)
	local dot = string.find(s, "%.")
	if dot then
		decimals = #s - dot
	end
	if decimals > 0 then
		local m = 10 ^ decimals
		r = math.floor(r * m + 0.5) / m
	end
	return r
end

function Util.fmt(n)
	n = tonumber(n) or 0
	local negative = n < 0
	n = math.abs(n)
	local whole = math.floor(n)
	local frac = n - whole
	local s = tostring(whole)
	local out = string.reverse(string.gsub(string.reverse(s), "(%d%d%d)", "%1,"))
	out = string.gsub(out, "^,", "")
	if frac > 0.005 then
		out = out .. string.sub(string.format("%.2f", frac), 2)
	end
	if negative then
		out = "-" .. out
	end
	return out
end

function Util.utf8sub(s, maxChars)
	s = tostring(s or "")
	local ok, len = pcall(utf8.len, s)
	if not ok or not len then
		return string.sub(s, 1, maxChars)
	end
	if len <= maxChars then
		return s
	end
	local cut = utf8.offset(s, maxChars + 1)
	if cut then
		return string.sub(s, 1, cut - 1)
	end
	return s
end

function Util.json(value)
	local ok, s = pcall(function()
		return Env.HttpService:JSONEncode(value)
	end)
	if ok then
		return s
	end
	return nil, tostring(s)
end

function Util.unjson(s)
	if type(s) ~= "string" then
		return nil
	end
	local ok, v = pcall(function()
		return Env.HttpService:JSONDecode(s)
	end)
	if ok then
		return v
	end
	return nil
end

function Util.glyph(parent, kind, size, token, bgToken, rotatable)
	size = size or 12
	local holder
	if rotatable then
		holder = Util.new("CanvasGroup", { Size = UDim2.fromOffset(size, size), BackgroundTransparency = 1, Name = "Glyph", Parent = parent })
	else
		holder = Util.frame(parent, { Size = UDim2.fromOffset(size, size), Name = "Glyph" })
	end
	local thick = math.max(1, math.floor(size / 8 + 0.5))
	local function bar(w, h, x, y, rot)
		local f = Util.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(w, h),
			Position = UDim2.new(x, 0, y, 0),
			Rotation = rot or 0,
			Theme = { BackgroundColor3 = token or "text" },
			Parent = holder,
		})
		Util.corner(f, math.floor(h / 2))
		return f
	end
	if kind == "close" then
		bar(size, thick, 0.5, 0.5, 45)
		bar(size, thick, 0.5, 0.5, -45)
	elseif kind == "minus" then
		bar(size * 0.8, thick, 0.5, 0.5, 0)
	elseif kind == "plus" then
		bar(size * 0.8, thick, 0.5, 0.5, 0)
		bar(thick, size * 0.8, 0.5, 0.5, 0)
	elseif kind == "check" then
		bar(size * 0.38, thick, 0.32, 0.6, 45)
		bar(size * 0.72, thick, 0.6, 0.48, -50)
	elseif kind == "chevron_down" then
		bar(size * 0.5, thick, 0.36, 0.5, 40)
		bar(size * 0.5, thick, 0.64, 0.5, -40)
	elseif kind == "chevron_right" then
		bar(size * 0.5, thick, 0.5, 0.36, 50)
		bar(size * 0.5, thick, 0.5, 0.64, -50)
	elseif kind == "chevron_left" then
		bar(size * 0.5, thick, 0.5, 0.36, -50)
		bar(size * 0.5, thick, 0.5, 0.64, 50)
	elseif kind == "square" then
		local f = Util.frame(holder, { Size = UDim2.new(0.78, 0, 0.78, 0), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5) })
		Util.corner(f, 2)
		Util.stroke(f, token or "text", thick)
	elseif kind == "power" then
		local ring = Util.frame(holder, { Size = UDim2.new(0.8, 0, 0.8, 0), Position = UDim2.fromScale(0.5, 0.56), AnchorPoint = Vector2.new(0.5, 0.5) })
		Util.corner(ring, size)
		Util.stroke(ring, token or "text", thick)
		local gap = Util.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0),
			Size = UDim2.fromOffset(math.max(thick * 3, size * 0.32), size * 0.32),
			Position = UDim2.new(0.5, 0, 0, 0),
			Theme = { BackgroundColor3 = bgToken or "panel_bg" },
			Parent = holder,
		})
		gap.Name = "Gap"
		bar(thick, size * 0.5, 0.5, 0.25, 0)
	elseif kind == "info" or kind == "warn" then
		local ring = Util.frame(holder, { Size = UDim2.fromScale(1, 1) })
		Util.corner(ring, size)
		Util.stroke(ring, token or "text", thick)
		Util.text(holder, kind == "info" and "i" or "!", "bold", token or "text", {
			Size = UDim2.fromScale(1, 1),
			AutomaticSize = Enum.AutomaticSize.None,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextSize = math.max(8, size - 4),
		})
	elseif kind == "dot" then
		local d = Util.frame(holder, { Size = UDim2.new(0.6, 0, 0.6, 0), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), Theme = { BackgroundColor3 = token or "text" } })
		d.BackgroundTransparency = 0
		Util.corner(d, size)
	elseif kind == "dots" then
		local d = math.max(2, math.floor(size / 5))
		for i = -1, 1 do
			local dot = Util.new("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Size = UDim2.fromOffset(d, d),
				Position = UDim2.new(0.5, i * (d + 2), 0.5, 0),
				Theme = { BackgroundColor3 = token or "text" },
				Parent = holder,
			})
			Util.corner(dot, d)
		end
	elseif kind == "search" then
		local ring = Util.frame(holder, { Size = UDim2.new(0.62, 0, 0.62, 0), Position = UDim2.fromScale(0.42, 0.42), AnchorPoint = Vector2.new(0.5, 0.5) })
		Util.corner(ring, size)
		Util.stroke(ring, token or "text", thick)
		bar(size * 0.32, thick, 0.78, 0.78, 45)
	end
	return holder
end

function Util.icon(parent, spec, size, token, fallback)
	local entry = Icons:Get(spec)
	if entry then
		local img = Util.new("ImageLabel", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(size, size),
			ScaleType = Enum.ScaleType.Fit,
			Theme = { ImageColor3 = token or "text" },
			Parent = parent,
		})
		Icons:Apply(img, entry)
		return img
	end
	if type(fallback) == "string" and #fallback <= 3 then
		return Util.text(parent, string.upper(fallback), "bold", token or "text", {
			Size = UDim2.fromOffset(size, size),
			AutomaticSize = Enum.AutomaticSize.None,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextSize = math.max(8, size - 2),
		})
	end
	if type(fallback) == "string" then
		return Util.glyph(parent, fallback, size, token)
	end
	return Util.frame(parent, { Size = UDim2.fromOffset(size, size) })
end

local buttonStyles = {
	Default = { bg = "button_bg", border = "button_border", hover = "button_hover", hoverBorder = "button_border_hover", press = "button_press", text = "text" },
	Primary = { bg = "primary_bg", border = "primary_border", hover = "primary_hover", hoverBorder = "text_faint", press = "button_hover", text = "text_strong" },
	Danger = { bg = "button_bg", border = "red", hover = "button_hover", hoverBorder = "red", press = "button_press", text = "red" },
	Ghost = { bg = "button_bg", border = "button_bg", hover = "button_hover", hoverBorder = "button_border", press = "button_press", text = "text_secondary" },
}

function Util.button(parent, opts, maid)
	opts = opts or {}
	local style = buttonStyles[opts.Style or "Default"] or buttonStyles.Default
	local height = opts.Height or 30
	local btn = Util.new("TextButton", {
		AutoButtonColor = false,
		Text = "",
		Size = UDim2.fromOffset(opts.Width or 0, height),
		AutomaticSize = opts.Width and Enum.AutomaticSize.None or Enum.AutomaticSize.X,
		Theme = { BackgroundColor3 = style.bg },
		Parent = parent,
	})
	Util.corner(btn, Theme.Sizes.radius_control)
	local stroke = Util.stroke(btn, style.border)
	local restStroke = opts.Style == "Danger" and 0.6 or 0
	stroke.Transparency = restStroke
	local padX = opts.Padding or 12
	Util.pad(btn, 0, padX, 0, padX)
	Util.list(btn, "H", 6, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Center)
	Util.new("UISizeConstraint", { MinSize = Vector2.new(height + 8, height), Parent = btn })
	if opts.Icon then
		Util.icon(btn, opts.Icon, 13, style.text, opts.IconFallback)
	end
	local label = Util.text(btn, opts.Text or "", height < 26 and "row_compact" or "semibold", style.text, {
		Size = UDim2.new(0, 0, 1, 0),
		AutomaticSize = Enum.AutomaticSize.X,
	})
	label.LayoutOrder = 2
	local state = { hover = false, down = false, disabled = false }
	local function paint()
		local bg = style.bg
		if not state.disabled and state.down then
			bg = style.press
		elseif not state.disabled and state.hover then
			bg = style.hover
		end
		Util.tint(btn, "BackgroundColor3", bg)
		Util.tint(stroke, "Color", (state.hover and not state.disabled) and style.hoverBorder or style.border)
		Util.tween(stroke, { Transparency = (state.hover and not state.disabled) and 0 or restStroke }, 0.12)
		Util.tween(btn, { BackgroundTransparency = state.disabled and 0.5 or 0 }, 0.12)
		Util.tween(label, { TextTransparency = state.disabled and 0.5 or 0 }, 0.12)
	end
	if maid then
		maid:Connect(btn.MouseEnter, function()
			state.hover = true
			paint()
		end)
		maid:Connect(btn.MouseLeave, function()
			state.hover = false
			state.down = false
			paint()
		end)
		maid:Connect(btn.InputBegan, function(input)
			if Util.isPress(input) then
				state.down = true
				paint()
			end
		end)
		maid:Connect(btn.InputEnded, function(input)
			if Util.isPress(input) then
				state.down = false
				paint()
			end
		end)
	end
	local obj = { Instance = btn, Label = label }
	function obj.SetText(text)
		label.Text = tostring(text)
	end
	function obj.SetDisabled(b)
		state.disabled = b == true
		btn.Active = not state.disabled
		paint()
	end
	return obj
end

local Shadow = {}
Shadow.__index = Shadow
Util.Shadow = Shadow
Util.Shadows = {}

local SHADOW_OFFSET = 2
local SHADOW_OUTER_ALPHA = 0.98

function Shadow.new(target, opts)
	opts = opts or {}
	local parent = opts.Parent or target.Parent
	if not parent then
		return nil
	end
	local self = setmetatable({
		Target = target,
		Radius = opts.Radius or Theme.Sizes.radius_panel,
		Cap = opts.Cap,
		Fade = 0,
		Layers = {},
		Connections = {},
	}, Shadow)
	local container = Util.new("Frame", {
		Name = "Shadow",
		BackgroundTransparency = 1,
		Active = false,
		Interactable = false,
		Size = UDim2.fromScale(1, 1),
		Parent = parent,
	})
	self.Container = container
	Util.new("UIScale", { Scale = 1, Parent = container }).Name = "ShadowScale"
	self.Scale = container:FindFirstChildOfClass("UIScale")
	Util.Shadows[self] = true
	local function watch(signal, fn)
		local c = signal:Connect(fn)
		table.insert(self.Connections, c)
	end
	local function sync()
		self:Sync()
	end
	for _, prop in ipairs({ "Position", "Size", "AnchorPoint", "AbsoluteSize", "AutomaticSize", "Visible", "ZIndex" }) do
		watch(target:GetPropertyChangedSignal(prop), sync)
	end
	if target:IsA("CanvasGroup") then
		watch(target:GetPropertyChangedSignal("GroupTransparency"), function()
			self:SetFade(target.GroupTransparency)
		end)
		self.Fade = tonumber(target.GroupTransparency) or 0
	end
	watch(target.Destroying, function()
		self:Destroy()
	end)
	self:Rebuild()
	self:Sync()
	return self
end

function Shadow:Spread()
	local spread = Theme.Shadow.spread
	if self.Cap then
		spread = math.min(spread, self.Cap)
	end
	return math.max(0, spread)
end

function Shadow:Extent()
	local spread = self:Spread()
	if spread == 0 or not Theme.Shadow.enabled then
		return 0
	end
	local offset = math.min(SHADOW_OFFSET, math.max(0, spread - 1))
	return (spread - offset) + offset
end

function Shadow:_ApplyAlpha()
	local n = #self.Layers
	local alpha = Theme.Shadow.alpha
	for i, layer in ipairs(self.Layers) do
		local t = n > 1 and (i - 1) / (n - 1) or 0
		local base = alpha + (SHADOW_OUTER_ALPHA - alpha) * t
		layer.BackgroundTransparency = 1 - (1 - base) * (1 - self.Fade)
	end
end

function Shadow:Rebuild()
	for _, layer in ipairs(self.Layers) do
		layer:Destroy()
	end
	self.Layers = {}
	local spread = self:Spread()
	if spread == 0 then
		return
	end
	local offset = math.min(SHADOW_OFFSET, math.max(0, spread - 1))
	local n = spread - offset
	for i = n, 1, -1 do
		local layer = Util.new("Frame", {
			Name = "ShadowLayer",
			Active = false,
			Interactable = false,
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 2 * i, 1, 2 * i),
			Position = UDim2.fromOffset(-i, -i + offset),
			LayoutOrder = i,
			Theme = { BackgroundColor3 = "shadow" },
			Parent = self.Container,
		})
		Util.corner(layer, self.Radius + i)
		self.Layers[i] = layer
	end
	self:_ApplyAlpha()
end

function Shadow:SetRadius(radius)
	self.Radius = radius
	self:Rebuild()
end

function Shadow:SetFade(fade)
	self.Fade = math.clamp(tonumber(fade) or 0, 0, 1)
	self:_ApplyAlpha()
end

function Shadow:Sync()
	local container, target = self.Container, self.Target
	if not container or not container.Parent or not target.Parent then
		return
	end
	container.AnchorPoint = target.AnchorPoint
	container.Position = target.Position
	local auto = target.AutomaticSize
	if auto ~= nil and auto ~= Enum.AutomaticSize.None then
		local a = target.AbsoluteSize
		container.Size = UDim2.fromOffset(a.X, a.Y)
	else
		container.Size = target.Size
	end
	container.ZIndex = target.ZIndex - 1
	container.Visible = Theme.Shadow.enabled and target.Visible and self:Spread() > 0
end

function Shadow:AnimateTo(fade, scale, duration)
	if not self.Container or not self.Container.Parent then
		return
	end
	if not self.Proxy then
		local proxy = Util.new("Frame", { Name = "ShadowProxy", Visible = false, BackgroundTransparency = self.Fade, Parent = self.Container })
		self.Proxy = proxy
		table.insert(self.Connections, proxy:GetPropertyChangedSignal("BackgroundTransparency"):Connect(function()
			self:SetFade(proxy.BackgroundTransparency)
		end))
	end
	Util.tween(self.Proxy, { BackgroundTransparency = fade }, duration)
	if scale then
		Util.tween(self.Scale, { Scale = scale }, duration)
	end
end

function Shadow:Reset()
	if self.Proxy then
		self.Proxy.BackgroundTransparency = 0
	end
	self.Scale.Scale = 1
	self:SetFade(0)
end

function Shadow:Destroy()
	if self.Destroyed then
		return
	end
	self.Destroyed = true
	Util.Shadows[self] = nil
	for _, c in ipairs(self.Connections) do
		c:Disconnect()
	end
	self.Connections = {}
	if self.Container then
		self.Container:Destroy()
	end
end

function Util.refreshShadows()
	for shadow in pairs(Util.Shadows) do
		shadow:Rebuild()
		shadow:Sync()
	end
end

Theme.onShadowChanged(function()
	Util.refreshShadows()
end)

function Util.popupPanel(parent, size, token, cap)
	local holder = Util.frame(parent, { Size = size, Name = "Popup" })
	local panel = Util.new("Frame", {
		Size = UDim2.fromScale(1, 1),
		Theme = { BackgroundColor3 = token or "popup_bg" },
		Parent = holder,
	})
	Util.corner(panel, Theme.Sizes.radius_panel)
	Util.stroke(panel, "border")
	local shadow = Shadow.new(panel, { Radius = Theme.Sizes.radius_panel, Cap = cap or 4, Parent = holder })
	return holder, panel, shadow
end

function Util.viewport()
	local layer = State.Layers.Windows
	if layer and layer.Parent and layer.AbsoluteSize.X > 0 then
		return layer.AbsoluteSize
	end
	local cam = workspace.CurrentCamera
	if cam then
		return cam.ViewportSize
	end
	return Vector2.new(1280, 720)
end

function Util.pointInside(gui, point)
	if not gui or not gui.Parent then
		return false
	end
	local p, s = gui.AbsolutePosition, gui.AbsoluteSize
	return point.X >= p.X and point.X <= p.X + s.X and point.Y >= p.Y and point.Y <= p.Y + s.Y
end

return Util
end

__modules["Window"] = function(...)
local import = ...
local Theme = import("Theme")
local State = import("State")
local Util = import("Util")
local Maid = import("Maid")
local Env = import("Env")
local Icons = import("Icons")
local Logo = import("Logo")
local Config = import("Config")
local Dialog = import("Dialog")
local Tooltip = import("Tooltip")
local Popup = import("Popup")
local Sidebar = import("Sidebar")
local Tab = import("Tab")
local Search = import("Search")
local Link = import("Link/Core")
local KeyInput = import("KeyInput")
local Dock = import("Dock")
local Perf = import("Perf")

local Window = {}
Window.__index = Window

local QUICK = 0.12

local function toVector(v, fallback)
	if typeof(v) == "Vector2" then
		return v
	end
	if typeof(v) == "UDim2" then
		return Vector2.new(v.X.Offset, v.Y.Offset)
	end
	if type(v) == "table" then
		local x = tonumber(v.X or v[1])
		local y = tonumber(v.Y or v[2])
		if x and y then
			return Vector2.new(x, y)
		end
	end
	return fallback
end

local function keyFrom(v, fallback)
	if typeof(v) == "EnumItem" then
		return v
	end
	if type(v) == "string" then
		local ok, k = pcall(function()
			return Enum.KeyCode[v]
		end)
		if ok and k then
			return k
		end
	end
	return fallback
end

function Window.new(library, opts)
	opts = opts or {}
	local self = setmetatable({
		Library = library,
		Options = opts,
		Maid = Maid.new(),
		Tabs = {},
		Index = {},
		Selected = nil,
		Visible = true,
		Minimized = false,
		Maximized = false,
		SearchEnabled = opts.Search == true,
		MinimizeMode = opts.MinimizeMode == "Hide" and "Hide" or "Dock",
		Density = opts.Density == "Comfortable" and "Comfortable" or "Compact",
		ShowDescriptions = opts.ShowDescriptions == true,
	}, Window)
	Config.Folder = tostring(opts.ConfigFolder or "ArawadHub")
	local ui = Config.readUi()
	self.ToggleKey = keyFrom(ui.toggleKey, nil) or keyFrom(opts.ToggleKey, Enum.KeyCode.RightShift)

	local vp = Util.viewport()
	local minSize = toVector(opts.MinSize, Vector2.new(640, 420))
	minSize = Vector2.new(math.min(minSize.X, vp.X - 20), math.min(minSize.Y, vp.Y - 20))
	local size = toVector(opts.Size, Vector2.new(860, 560))
	size = Vector2.new(math.clamp(size.X, minSize.X, math.max(minSize.X, vp.X - 20)), math.clamp(size.Y, minSize.Y, math.max(minSize.Y, vp.Y - 20)))
	self.MinSize = minSize

	size = Vector2.new(math.floor(size.X), math.floor(size.Y))
	local main = Util.new("Frame", {
		Name = "Window",
		Position = UDim2.fromOffset(math.floor((vp.X - size.X) / 2), math.floor((vp.Y - size.Y) / 2)),
		Size = UDim2.fromOffset(size.X, size.Y),
		Active = true,
		Theme = { BackgroundColor3 = "app_bg" },
		Parent = State.Layers.Windows,
	})
	Util.corner(main, Theme.Sizes.radius_panel)
	Util.stroke(main, "border")
	self.Maid:Give(main)
	self.Main = main
	local shadowsOn = opts.Shadow ~= "None"
	if type(ui.shadows) == "boolean" then
		shadowsOn = ui.shadows
	end
	Theme.setShadowEnabled(shadowsOn)
	self.Shadow = Util.Shadow.new(main, { Radius = Theme.Sizes.radius_panel })

	local titlebar = Util.new("Frame", {
		Size = UDim2.new(1, 0, 0, Theme.Sizes.titlebar),
		Active = true,
		Theme = { BackgroundColor3 = "titlebar_bg" },
		Parent = main,
	})
	Util.corner(titlebar, Theme.Sizes.radius_panel)
	Util.new("Frame", { Size = UDim2.new(1, 0, 0, 12), Position = UDim2.new(0, 0, 1, -12), Theme = { BackgroundColor3 = "titlebar_bg" }, Parent = titlebar })
	Util.new("Frame", { Size = UDim2.new(1, 0, 0, 1), Position = UDim2.new(0, 0, 1, -1), Theme = { BackgroundColor3 = "border" }, ZIndex = 2, Parent = titlebar })
	self.Titlebar = titlebar

	local logoRight = tostring(opts.LogoPosition or "Left") == "Right"
	local brand = Util.frame(titlebar, {
		Size = UDim2.new(0.6, 0, 1, 0),
		AnchorPoint = Vector2.new(logoRight and 1 or 0, 0),
		Position = logoRight and UDim2.new(1, -12, 0, 0) or UDim2.fromOffset(12, 0),
		ZIndex = 2,
	})
	Util.list(brand, "H", 8, logoRight and Enum.HorizontalAlignment.Right or Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)
	self.LogoHolder = Util.frame(brand, { Size = UDim2.fromOffset(0, 18), AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = logoRight and 3 or 1 })
	self.VersionLabel = Util.text(brand, tostring(opts.Version or ""), "mono_tiny", "text_muted", { LayoutOrder = 2 })
	self.VersionLabel.Visible = opts.Version ~= nil
	local dot = Util.new("Frame", {
		Size = UDim2.fromOffset(6, 6),
		Theme = { BackgroundColor3 = "text_faint" },
		LayoutOrder = logoRight and 1 or 3,
		Parent = brand,
	})
	Util.corner(dot, 3)
	self.StatusDot = dot
	Tooltip.attach(dot, function()
		local st = Link:GetState()
		local reason = Link:GetError()
		return "Arawad Link: " .. st .. (reason and (" (" .. reason .. ")") or "")
	end, self.Maid)

	local buttons = Util.frame(titlebar, {
		Size = UDim2.new(0, 3 * 28 + 2 * 6, 0, 28),
		AnchorPoint = Vector2.new(logoRight and 0 or 1, 0.5),
		Position = logoRight and UDim2.new(0, 8, 0.5, 0) or UDim2.new(1, -8, 0.5, 0),
		ZIndex = 2,
	})
	Util.list(buttons, "H", 6, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)
	self.WindowButtons = buttons
	local function winButton(kind, order, tip, hoverToken)
		local b = Util.new("TextButton", {
			Text = "",
			AutoButtonColor = false,
			Size = UDim2.fromOffset(28, 28),
			BackgroundTransparency = 1,
			Theme = { BackgroundColor3 = "button_hover" },
			LayoutOrder = order,
			Parent = buttons,
		})
		Util.corner(b, Theme.Sizes.radius_control)
		local s = Util.stroke(b, "border_faint")
		s.Transparency = 0.2
		local g = Util.glyph(b, kind, kind == "square" and 10 or 11, "text_secondary")
		g.AnchorPoint = Vector2.new(0.5, 0.5)
		g.Position = UDim2.fromScale(0.5, 0.5)
		self.Maid:Connect(b.MouseEnter, function()
			b.BackgroundTransparency = 0
			if hoverToken then
				Theme.bind(b, "BackgroundColor3", hoverToken)
			end
		end)
		self.Maid:Connect(b.MouseLeave, function()
			b.BackgroundTransparency = 1
			Theme.bind(b, "BackgroundColor3", "button_hover")
		end)
		Tooltip.attach(b, tip, self.Maid)
		return b
	end
	local minBtn = winButton("minus", 1, "Minimize")
	local maxBtn = winButton("square", 2, "Maximize")
	local closeBtn = winButton("close", 3, "Close", "button_hover")
	self.Maid:Connect(minBtn.Activated, function()
		self:Minimize()
	end)
	self.Maid:Connect(maxBtn.Activated, function()
		self:ToggleMaximize()
	end)
	self.Maid:Connect(closeBtn.Activated, function()
		Dialog.show({
			Title = "Close " .. tostring(opts.Title or "window"),
			Text = "This unloads the UI and stops the Arawad Link. Continue?",
			Buttons = {
				{ Text = "Cancel" },
				{
					Text = "Close",
					Style = "Danger",
					Callback = function()
						self.Library:Destroy()
					end,
				},
			},
		})
	end)

	local dragStart, posStart
	Util.drag(titlebar, self.Maid, {
		onStart = function(input)
			local at = Util.inputPos(input)
			if self.Maximized or Util.pointInside(self.WindowButtons, at) then
				return
			end
			dragStart = at
			posStart = Util.toLocal(main.AbsolutePosition)
		end,
		onMove = function(pos)
			if not dragStart or self.Maximized then
				return
			end
			local target = posStart + (pos - dragStart)
			local view = Util.viewport()
			local w = main.AbsoluteSize.X
			local x = math.clamp(target.X, 80 - w, view.X - 80)
			local y = math.clamp(target.Y, 0, view.Y - Theme.Sizes.titlebar)
			main.Position = UDim2.fromOffset(math.floor(x + 0.5), math.floor(y + 0.5))
		end,
		onEnd = function()
			dragStart = nil
		end,
	})

	local body = Util.frame(main, { Size = UDim2.new(1, 0, 1, -Theme.Sizes.titlebar), Position = UDim2.fromOffset(0, Theme.Sizes.titlebar) })
	self.Body = body
	self.Sidebar = Sidebar.new(self, body, opts)
	local content = Util.frame(body, {
		Size = UDim2.new(1, -self.Sidebar.Width, 1, 0),
		Position = UDim2.fromOffset(self.Sidebar.Width, 0),
		ClipsDescendants = true,
	})
	self.Content = content

	if opts.Resizable ~= false then
		local grip = Util.new("TextButton", {
			Text = "",
			AutoButtonColor = false,
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(16, 16),
			AnchorPoint = Vector2.new(1, 1),
			Position = UDim2.new(1, -2, 1, -2),
			ZIndex = 20,
			Parent = main,
		})
		for i = 1, 2 do
			local line = Util.new("Frame", {
				Size = UDim2.fromOffset(i == 1 and 10 or 5, 1),
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromOffset(i == 1 and 9 or 12, i == 1 and 9 or 12),
				Rotation = -45,
				Theme = { BackgroundColor3 = "text_faint" },
				Parent = grip,
			})
			line.Name = "Line"
		end
		local sizeStart, gripStart, centerStart
		Util.drag(grip, self.Maid, {
			onStart = function(input)
				if self.Maximized then
					return
				end
				gripStart = Util.inputPos(input)
				sizeStart = main.AbsoluteSize
				centerStart = Util.toLocal(main.AbsolutePosition)
			end,
			onMove = function(pos)
				if not gripStart or self.Maximized then
					return
				end
				local view = Util.viewport()
				local d = pos - gripStart
				local w = math.floor(math.clamp(sizeStart.X + d.X, self.MinSize.X, math.max(self.MinSize.X, view.X - centerStart.X - 4)) + 0.5)
				local h = math.floor(math.clamp(sizeStart.Y + d.Y, self.MinSize.Y, math.max(self.MinSize.Y, view.Y - centerStart.Y - 4)) + 0.5)
				main.Size = UDim2.fromOffset(w, h)
			end,
			onEnd = function()
				gripStart = nil
			end,
		})
	end

	self.DockVisible = ui.dockVisible ~= false
	if opts.DockVisible == false then
		self.DockVisible = false
	end
	self.Dock = Dock.new(self, { DockStats = opts.DockStats, DockPosition = opts.DockPosition, SavedPosition = ui.dockPos })

	self.Maid:Connect(Env.UserInputService.InputBegan, function(input, processed)
		if Env.UserInputService:GetFocusedTextBox() or KeyInput.isCapturing() then
			return
		end
		if input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode == self.ToggleKey then
			self:SetVisible(not self.Visible)
		elseif not processed and input.KeyCode == Enum.KeyCode.K and self.SearchEnabled then
			local uis = Env.UserInputService
			if uis:IsKeyDown(Enum.KeyCode.LeftControl) or uis:IsKeyDown(Enum.KeyCode.RightControl) then
				Search.open(self)
			end
		end
	end)

	self:_SetTextLogo()
	Perf.start()
	State.NotifyWhenHidden = opts.NotifyWhenHidden ~= false
	if ui.minimized == true and self.DockVisible and self.MinimizeMode == "Dock" then
		self:Minimize(true)
	end
	if opts.StartHidden == true then
		self:SetVisible(false, true)
	end
	if ui.sidebarCollapsed then
		self.Sidebar:SetCollapsed(true)
	end
	self.Maid:Give(Link:OnState(function(state)
		local token = state == "Linked" and "green" or (state == "Connecting" and "amber" or (state == "Error" and "red" or "text_faint"))
		Theme.bind(dot, "BackgroundColor3", token)
	end))
	if opts.Logo ~= false then
		self:SetLogo({
			Logo = opts.Logo,
			Url = opts.LogoUrl,
			LuaUrl = opts.LogoLuaUrl,
			Base64 = opts.LogoBase64,
			AssetId = opts.LogoAssetId,
			Version = opts.LogoVersion,
		})
	end
	if opts.AutoLoadConfig ~= false then
		self.Maid:Give(task.delay(tonumber(opts.AutoLoadDelay) or 1, function()
			self:LoadAutoload()
		end))
	end
	return self
end

function Window:_SetTextLogo()
	for _, c in ipairs(self.LogoHolder:GetChildren()) do
		c:Destroy()
	end
	self.LogoHolder.Size = UDim2.fromOffset(0, 18)
	self.LogoHolder.AutomaticSize = Enum.AutomaticSize.X
	local row = Util.frame(self.LogoHolder, { Size = UDim2.fromOffset(0, 18), AutomaticSize = Enum.AutomaticSize.X })
	Util.list(row, "H", 2, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)
	local text = tostring(self.Options.LogoText or "ARAWAD")
	for i = 1, #text do
		Util.text(row, string.sub(text, i, i), "bold", "text_strong", { LayoutOrder = i, TextSize = 13 })
	end
	self.LogoImage = nil
end

function Window:_SetImageLogo(result)
	for _, c in ipairs(self.LogoHolder:GetChildren()) do
		c:Destroy()
	end
	local h = tonumber(self.Options.LogoHeight) or 16
	local w
	if result.Width and result.Height and result.Height > 0 then
		w = math.floor(h * result.Width / result.Height + 0.5)
	else
		w = tonumber(self.Options.LogoWidth) or h * 5
	end
	self.LogoHolder.AutomaticSize = Enum.AutomaticSize.None
	self.LogoHolder.Size = UDim2.fromOffset(w, h)
	self.LogoImage = Util.new("ImageLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ScaleType = Enum.ScaleType.Fit,
		Image = result.Image,
		Parent = self.LogoHolder,
	})
	self.LogoResult = result
	if self.Dock then
		self.Dock:SetLogo(result)
	end
end

function Window:SetLogo(source)
	local opts = {}
	if type(source) == "table" then
		opts = {
			Logo = source.Logo,
			Url = source.Url,
			LuaUrl = source.LuaUrl,
			Base64 = source.Base64,
			AssetId = source.AssetId,
			Version = source.Version or self.Options.LogoVersion,
		}
	else
		opts = { Logo = source, Version = self.Options.LogoVersion }
	end
	opts.Folder = self.Options.ConfigFolder or "ArawadHub"
	self.Maid:Give(task.spawn(function()
		local ok, result = Util.safe("Logo", Logo.resolve, opts)
		if State.Destroyed or not self.LogoHolder.Parent then
			return
		end
		if ok and result then
			self:_SetImageLogo(result)
		else
			self:_SetTextLogo()
		end
	end))
	return self
end

function Window:_OnSidebarWidth(w)
	Util.tween(self.Content, { Position = UDim2.fromOffset(w, 0), Size = UDim2.new(1, -w, 1, 0) })
end

function Window:_SaveUi(patch)
	Config.writeUi(patch)
end

function Window:_OnHeaderToggle(on, subtitle)
	if Link.AutoStatus then
		Link:SetStatus({ State = on and "farming" or "idle", Text = subtitle, Color = on and "green" or "gray" })
	end
end

function Window:_IndexElement(element)
	local tab = element.Section and element.Section.Tab
	if tab then
		table.insert(self.Index, { element = element, tab = tab })
	end
end

function Window:_UnindexElement(element)
	for i = #self.Index, 1, -1 do
		if self.Index[i].element == element then
			table.remove(self.Index, i)
		end
	end
end

function Window:AddGroup(name, opts)
	self.Sidebar:AddGroup(name, opts)
	return self
end

function Window:AddTab(opts)
	if type(opts) == "string" then
		opts = { Name = opts }
	end
	local ok, tab = Util.safe("AddTab", Tab.new, self, opts or {})
	if not ok then
		return nil
	end
	table.insert(self.Tabs, tab)
	if not self.Selected and tab.Visible then
		self:SelectTab(tab)
	end
	return tab
end

function Window:GetTab(name)
	for _, t in ipairs(self.Tabs) do
		if t.Name == name then
			return t
		end
	end
	return nil
end

function Window:SelectTab(target)
	local tab = target
	if type(target) == "string" then
		tab = self:GetTab(target)
	end
	if type(tab) ~= "table" or tab.Destroyed then
		return self
	end
	Popup.close()
	if self.Selected and self.Selected ~= tab and self.Selected.Page then
		self.Selected.Page.Visible = false
	end
	self.Selected = tab
	tab.Page.Visible = true
	if tab.Reflow then
		task.defer(function()
			if not tab.Destroyed then
				tab:Reflow()
			end
		end)
	end
	tab.Page.Position = UDim2.fromOffset(0, 8)
	Util.tween(tab.Page, { Position = UDim2.fromOffset(0, 0) })
	self.Sidebar:Refresh()
	return self
end

function Window:SelectFirst()
	for _, t in ipairs(self.Tabs) do
		if t.Visible and not t.Destroyed then
			self:SelectTab(t)
			return
		end
	end
	self.Selected = nil
end

function Window:RemoveTab(name)
	local tab = type(name) == "table" and name or self:GetTab(name)
	if tab then
		tab:Destroy()
	end
	return self
end

function Window:_ForgetTab(tab)
	for i, t in ipairs(self.Tabs) do
		if t == tab then
			table.remove(self.Tabs, i)
			break
		end
	end
	for i = #self.Index, 1, -1 do
		if self.Index[i].tab == tab then
			table.remove(self.Index, i)
		end
	end
	self.Sidebar:RemoveTab(tab)
	if self.Selected == tab then
		self.Selected = nil
		self:SelectFirst()
	end
end

function Window:SetSidebarHeader(opts)
	return self.Sidebar:SetHeader(opts)
end

function Window:AddFooterStat(name, getter)
	return self.Sidebar:AddFooterStat(name, getter)
end

function Window:EnableSearch(open)
	self.SearchEnabled = true
	if open then
		Search.open(self)
	end
	return self
end

function Window:SetToggleKey(key)
	local k = keyFrom(key, nil)
	if k then
		self.ToggleKey = k
		Config.writeUi({ toggleKey = k.Name })
		local element = self._ToggleKeybind
		if element and not element.Destroyed and element:Get() ~= k.Name then
			element:Set(k.Name, true)
		end
	end
	return self
end

function Window:_DockAvailable()
	return self.MinimizeMode == "Dock" and self.DockVisible
end

function Window:_ApplyVisibility()
	local showDock = self.Visible and self.Minimized and self:_DockAvailable()
	if showDock and not self.Dock.Visible then
		self.Dock:Show(false)
	elseif not showDock and self.Dock.Visible then
		self.Dock:Hide(false)
	end
	if not self._Animating then
		self.Main.Visible = self.Visible and not self.Minimized
	end
end

function Window:_Transition(show, instant)
	if self.Minimized then
		if not self:_DockAvailable() then
			return
		end
		if show then
			self.Dock:Show(not instant, QUICK)
		else
			self.Dock:Hide(not instant, QUICK)
		end
		return
	end
	if instant then
		self:_FinishAnimation()
		self.Main.Visible = show
	else
		self:_AnimateMain(show, true)
	end
end

function Window:SetVisible(b, instant)
	b = b ~= false
	if self.Destroyed or b == self.Visible then
		return self
	end
	self.Visible = b
	State.UIHidden = not b
	if not b then
		Popup.close()
		Tooltip.hide()
		KeyInput.cancel()
	end
	self:_Transition(b, instant)
	return self
end

function Window:Hide()
	return self:SetVisible(false)
end

function Window:Show()
	return self:SetVisible(true)
end

function Window:Toggle()
	return self:SetVisible(not self.Visible)
end

function Window:IsMinimized()
	return self.Minimized
end

function Window:IsHidden()
	return not self.Visible
end

function Window:_FinishAnimation()
	local anim = self._Anim
	if not anim then
		return
	end
	self._Anim = nil
	self._Animating = false
	if self.Main.Parent == anim.group then
		self.Main.Parent = State.Layers.Windows
	end
	anim.group:Destroy()
	if self.Scale then
		self.Scale.Scale = 1
	end
	if self.Shadow then
		self.Shadow:Reset()
	end
	self.Main.Visible = self.Visible and not self.Minimized
end

function Window:_AnimateMain(show, quick)
	self:_FinishAnimation()
	if not self.Visible or not State.Layers.Windows then
		self.Main.Visible = self.Visible and show
		return
	end
	local duration = quick and QUICK or 0.18
	local from = quick and 1 or 0.94
	if not self.Scale then
		self.Scale = Util.new("UIScale", { Scale = 1, Parent = self.Main })
	end
	local group = Util.new("CanvasGroup", {
		Name = "WindowFade",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		GroupTransparency = show and 1 or 0,
		Parent = State.Layers.Windows,
	})
	local anim = { group = group }
	self._Anim = anim
	self._Animating = true
	self.Main.Visible = true
	self.Main.Parent = group
	self.Scale.Scale = (show and not quick) and from or 1
	if self.Shadow then
		self.Shadow:SetFade(show and 1 or 0)
		self.Shadow:AnimateTo(show and 0 or 1, quick and 1 or (show and 1 or from), duration)
	end
	Util.tween(group, { GroupTransparency = show and 0 or 1 }, duration)
	if not quick then
		Util.tween(self.Scale, { Scale = show and 1 or from }, duration)
	end
	task.delay(duration + 0.01, function()
		if self._Anim == anim then
			self:_FinishAnimation()
		end
	end)
end

function Window:Minimize(instant)
	if self.Minimized or self.Destroyed then
		return self
	end
	if not self:_DockAvailable() then
		return self:SetVisible(false, instant)
	end
	self.Minimized = true
	self:_SaveUi({ minimized = true })
	if not self.Visible then
		return self
	end
	Popup.close()
	Tooltip.hide()
	KeyInput.cancel()
	if instant then
		self:_FinishAnimation()
		self.Main.Visible = false
	else
		self:_AnimateMain(false)
	end
	self.Dock:Show(not instant)
	return self
end

function Window:Restore()
	if not self.Minimized or self.Destroyed then
		return self
	end
	self.Minimized = false
	self:_SaveUi({ minimized = false })
	if not self.Visible then
		return self
	end
	if self.Dock.Visible then
		self.Dock:Hide(true)
	end
	self:_AnimateMain(true)
	return self
end

function Window:SetDockStats(list)
	self.Dock:SetStats(list)
	return self
end

function Window:AddDockStat(def)
	self.Dock:AddStat(def)
	return self
end

function Window:SetDockVisible(b)
	self.DockVisible = b ~= false
	self:_SaveUi({ dockVisible = self.DockVisible })
	if not self:_DockAvailable() and self.Minimized then
		self:Restore()
	end
	self:_ApplyVisibility()
	return self
end

function Window:SetMinimizeMode(mode)
	self.MinimizeMode = mode == "Hide" and "Hide" or "Dock"
	if not self:_DockAvailable() and self.Minimized then
		self:Restore()
	end
	self:_ApplyVisibility()
	return self
end

function Window:SetShadows(b)
	b = b ~= false
	Theme.setShadowEnabled(b)
	self:_SaveUi({ shadows = b })
	return self
end

function Window:ToggleMaximize()
	if self.Maximized then
		self.Maximized = false
		self.Main.Size = self._PrevSize or self.Main.Size
		self.Main.Position = self._PrevPos or UDim2.fromOffset(8, 8)
	else
		self.Maximized = true
		self._PrevSize = self.Main.Size
		self._PrevPos = self.Main.Position
		self.Main.Position = UDim2.fromOffset(8, 8)
		self.Main.Size = UDim2.new(1, -16, 1, -16)
	end
	return self
end

function Window:LoadAutoload()
	local name = Config.getAutoload()
	if not name then
		return false
	end
	local ok, err = Config.load(name)
	if ok then
		self.Library:Notify({ Title = "Config", Text = "Loaded " .. name, Type = "success", Duration = 3 })
	else
		self.Library:Notify({ Title = "Config", Text = tostring(err), Type = "warning" })
	end
	return ok
end

function Window:AddConfigTab(opts)
	return import("ConfigTab").build(self, opts or {})
end

function Window:AddLinkTab(opts)
	return import("LinkTab").build(self, opts or {})
end

function Window:GetKeybinds()
	return Config.snapshotKeybinds()
end

function Window:SetKeybinds(data)
	Config.restoreKeybinds(data)
	return self
end

function Window:CreatePopup(opts)
	local copy = {}
	for k, v in pairs(opts or {}) do
		copy[k] = v
	end
	copy.Parent = self
	if copy.Anchor == nil and copy.Position == nil then
		copy.Anchor = "Window"
	end
	return self.Library:CreatePopup(copy)
end

function Window:Notify(opts)
	return self.Library:Notify(opts)
end

function Window:Dialog(opts)
	return self.Library:Dialog(opts)
end

function Window:Destroy()
	if self.Destroyed then
		return
	end
	self.Destroyed = true
	self:_FinishAnimation()
	for i = #self.Tabs, 1, -1 do
		self.Tabs[i]:Destroy()
	end
	self.Maid:Cleanup()
	for i = #State.Windows, 1, -1 do
		if State.Windows[i] == self then
			table.remove(State.Windows, i)
		end
	end
	local others = false
	for _, w in ipairs(State.Windows) do
		if w ~= self and not w.Destroyed then
			others = true
		end
	end
	if not others then
		Perf.stop()
	end
end

return Window
end

__modules["init"] = function(...)
local import = ...
local Env = import("Env")
local State = import("State")
local Theme = import("Theme")
local Util = import("Util")
local Icons = import("Icons")
local Notify = import("Notify")
local Dialog = import("Dialog")
local Tooltip = import("Tooltip")
local Popup = import("Popup")
local Config = import("Config")
local Perf = import("Perf")
local Link = import("Link/Core")
local KeyInput = import("KeyInput")
local Window = import("Window")
local PopupWindow = import("PopupWindow")
local ImageLoader = import("ImageLoader")

local ArawadUI = {
	Version = "1.0.0",
	Flags = State.Flags,
	Theme = Theme,
	Icons = Icons,
	Link = Link,
	Windows = State.Windows,
}

do
	local genv = Env.genv()
	local previous = rawget(genv, "ArawadUI")
	if type(previous) == "table" and type(previous.Destroy) == "function" and previous ~= ArawadUI then
		pcall(previous.Destroy, previous)
	end
	genv.ArawadUI = ArawadUI
end

State.Library = ArawadUI

local function layer(name, z)
	return Util.new("Frame", {
		Name = name,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = z,
		Parent = State.Gui,
	})
end

function ArawadUI:_EnsureGui()
	if State.Gui and State.Gui.Parent then
		return State.Gui
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = Env.randomName()
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 2147483000
	pcall(function()
		gui.ScreenInsets = Enum.ScreenInsets.None
	end)
	State.Gui = gui
	State.Layers.Windows = layer("Windows", 1)
	State.Layers.Popups = layer("Popups", 20)
	State.Layers.Overlay = layer("Overlay", 50)
	State.Layers.Dialog = layer("Dialog", 100)
	local notify = layer("Notify", 200)
	notify.AnchorPoint = Vector2.new(1, 1)
	notify.Position = UDim2.new(1, -16, 1, -16)
	notify.Size = UDim2.new(0, 300, 1, -32)
	Util.list(notify, "V", 8, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Bottom)
	State.Layers.Notify = notify
	State.Layers.Tooltip = layer("Tooltip", 300)
	if not Env.mountGui(gui) then
		warn("[ArawadUI] could not parent the interface")
	end
	Theme.detectFont()
	Perf.start()
	return gui
end

function ArawadUI:CreateWindow(opts)
	State.Destroyed = false
	self:_EnsureGui()
	local ok, window = Util.safe("CreateWindow", Window.new, self, opts or {})
	if not ok then
		return nil
	end
	table.insert(State.Windows, window)
	return window
end

function ArawadUI:Notify(opts)
	if State.Destroyed then
		return nil
	end
	if not State.Gui then
		self:_EnsureGui()
	end
	return Notify.show(opts)
end

function ArawadUI:Dialog(opts)
	if State.Destroyed then
		return nil
	end
	if not State.Gui then
		self:_EnsureGui()
	end
	return Dialog.show(opts)
end

function ArawadUI:CreatePopup(opts)
	if State.Destroyed then
		State.Destroyed = false
	end
	self:_EnsureGui()
	local ok, popup = Util.safe("CreatePopup", PopupWindow.new, self, opts or {})
	if ok then
		return popup
	end
	return nil
end

function ArawadUI:CreateRoulette(opts)
	opts = opts or {}
	local target = opts.Parent
	if type(target) ~= "table" or type(target.AddRoulette) ~= "function" then
		warn("[ArawadUI] CreateRoulette needs Parent = a popup, tab or section")
		return nil
	end
	local copy = {}
	for k, v in pairs(opts) do
		if k ~= "Parent" then
			copy[k] = v
		end
	end
	return target:AddRoulette(copy)
end

function ArawadUI:SetTheme(tokens)
	Theme.set(tokens)
	return self
end

function ArawadUI:ResetTheme()
	Theme.reset()
	return self
end

function ArawadUI:RegisterIcon(name, image, offset, size)
	return Icons:Register(name, image, offset, size)
end

function ArawadUI:SaveConfig(name)
	return Config.save(name)
end

function ArawadUI:LoadConfig(name)
	return Config.load(name)
end

function ArawadUI:DeleteConfig(name)
	return Config.delete(name)
end

function ArawadUI:ListConfigs()
	return Config.list()
end

function ArawadUI:SetConfigFolder(folder)
	Config.Folder = tostring(folder or "ArawadHub")
	return self
end

function ArawadUI:Destroy()
	if State.Destroyed then
		return
	end
	State.Destroyed = true
	pcall(function()
		Link:Destroy()
	end)
	Popup.close()
	Dialog.closeAll()
	PopupWindow.destroyAll()
	ImageLoader.reset()
	Notify.clear()
	for i = #State.Windows, 1, -1 do
		pcall(State.Windows[i].Destroy, State.Windows[i])
		State.Windows[i] = nil
	end
	KeyInput.destroy()
	State.UIHidden = false
	State.KeyListening = 0
	State.Toggles = {}
	Util.cancelTweens()
	Perf.stop()
	Tooltip.reset()
	Theme.clear()
	for k in pairs(State.FlagObjects) do
		State.FlagObjects[k] = nil
	end
	if State.Gui then
		pcall(function()
			State.Gui:Destroy()
		end)
	end
	State.Gui = nil
	State.Layers = {}
	local genv = Env.genv()
	if rawget(genv, "ArawadUI") == self then
		genv.ArawadUI = nil
	end
end

ArawadUI.Unload = ArawadUI.Destroy

return ArawadUI
end

return __import("init")
