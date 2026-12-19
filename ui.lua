-- Unflow UI (based on the Vantix layout, rebranded)
-- Usage:
--   local Unflow = loadstring(game:HttpGet("https://raw.githubusercontent.com/UnflowArawad/Ui/refs/heads/main/ui.lua"))()
--   local win = Unflow:CreateWindow({ Title = "Unflow", Theme = "Unflow" })
--   local tab = win:AddTab("Main", "home")
--   tab:AddToggle({ Title = "Example", Default = false, Callback = function(v) end })

local Players      = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local RunService   = game:GetService("RunService")
local UIS          = game:GetService("UserInputService")
local CoreGui      = game:GetService("CoreGui")
local HttpService  = game:GetService("HttpService")
local TextService  = game:GetService("TextService")

if not game:IsLoaded() then game.Loaded:Wait() end
local player = Players.LocalPlayer
while not player do
	Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
	player = Players.LocalPlayer
end
local camera = workspace.CurrentCamera
while not camera do
	workspace:GetPropertyChangedSignal("CurrentCamera"):Wait()
	camera = workspace.CurrentCamera
end

-- No custom icon pack; fall through to Footagesus lucide icons.
local PACK_URL = ""
local CACHE = "UnflowUI/assets1"
local canCustom = typeof(getcustomasset) == "function" and typeof(writefile) == "function"
	and typeof(readfile) == "function" and typeof(isfile) == "function"
	and typeof(isfolder) == "function" and typeof(makefolder) == "function"

local b64decode = (crypt and (crypt.base64decode or crypt.base64_decode)) or base64_decode
if typeof(b64decode) ~= "function" then
	local map = {}
	local chars = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
	for i = 1, 64 do map[chars:byte(i)] = i - 1 end
	b64decode = function(s)
		local out, n, bits, count = {}, 0, 0, 0
		for i = 1, #s do
			local v = map[s:byte(i)]
			if v then
				bits = bits * 64 + v
				count += 6
				if count >= 8 then
					count -= 8
					n += 1
					out[n] = string.char(math.floor(bits / 2 ^ count) % 256)
					bits = bits % 2 ^ count
				end
			end
		end
		return table.concat(out)
	end
end

local packData
local function packEntry(key)
	if packData == nil then
		packData = false
		local ok, raw = pcall(readfile, CACHE .. "/pack.json")
		if ok and type(raw) == "string" then
			local ok2, t = pcall(HttpService.JSONDecode, HttpService, raw)
			if ok2 and type(t) == "table" then packData = t end
		end
	end
	return packData and packData[key]
end

local imgCache = {}
local function customImage(key)
	local hit = imgCache[key]
	if hit ~= nil then return hit or nil end
	imgCache[key] = false
	if not key:match("^[%w_%-]+$") then return nil end
	local path = CACHE .. "/" .. key .. ".png"
	if not isfile(path) then
		local b64 = packEntry(key)
		if type(b64) ~= "string" then return nil end
		if not pcall(writefile, path, b64decode(b64)) then return nil end
	end
	local ok, asset = pcall(getcustomasset, path)
	if ok and type(asset) == "string" and asset ~= "" then
		imgCache[key] = asset
		return asset
	end
	return nil
end

local lucide, iconIndex = false, nil
pcall(function()
	iconIndex = loadstring(game:HttpGetAsync("https://raw.githubusercontent.com/Footagesus/Icons/refs/heads/main/lucide/dist/Icons.lua"))()
end)
if type(iconIndex) ~= "table" then iconIndex = nil end
lucide = iconIndex ~= nil

local function getLucide(iconName, size)
	if not lucide or type(iconName) ~= "string" then return "" end
	if iconIndex then return iconIndex[iconName] or "" end
	return customImage(iconName) or ""
end

local function isMobile()
	local vp = camera.ViewportSize
	return UIS.TouchEnabled and not UIS.MouseEnabled or vp.X < 600
end

-- Set your uploaded Roblox asset id here (or pass `Logo = "123..."` to CreateWindow).
local LOGO_ASSET = "0"
local function assetImage(id)
	id = tostring(id)
	if id == "0" or id == "" then return "" end
	return "rbxassetid://"..id
end

local CORNER = 10
local RISKY  = Color3.fromRGB(235, 80, 80)
local BETA   = Color3.fromRGB(235, 190, 60)
local ROW_PAD = 14

local THEMES = {
	Unflow = {
		black    = Color3.fromRGB(0,   8,   16 ),
		bg       = Color3.fromRGB(10,  22,  38 ),
		surface  = Color3.fromRGB(14,  30,  50 ),
		raised   = Color3.fromRGB(20,  44,  70 ),
		border   = Color3.fromRGB(32,  70,  110),
		borderHi = Color3.fromRGB(60,  120, 180),
		muted    = Color3.fromRGB(110, 160, 200),
		sub      = Color3.fromRGB(150, 200, 230),
		text     = Color3.fromRGB(230, 245, 255),
		white    = Color3.fromRGB(80,  180, 255),
		logoTop  = Color3.fromRGB(150, 220, 255),
		logoMid  = Color3.fromRGB(60,  160, 240),
		logoBot  = Color3.fromRGB(20,  80,  160),
	},

	DeepUnflow = {
		black    = Color3.fromRGB(0,   5,   15 ),
		bg       = Color3.fromRGB(8,   18,  38 ),
		surface  = Color3.fromRGB(12,  26,  52 ),
		raised   = Color3.fromRGB(18,  38,  72 ),
		border   = Color3.fromRGB(30,  60,  110),
		borderHi = Color3.fromRGB(50,  90,  150),
		muted    = Color3.fromRGB(80,  130, 180),
		sub      = Color3.fromRGB(120, 170, 220),
		text     = Color3.fromRGB(220, 240, 255),
		white    = Color3.fromRGB(150, 210, 255),
		logoTop  = Color3.fromRGB(100, 200, 255),
		logoMid  = Color3.fromRGB(60,  140, 220),
		logoBot  = Color3.fromRGB(20,  70,  150),
	},

	Dark = {
		black    = Color3.fromRGB(0,   0,   0  ),
		bg       = Color3.fromRGB(18,  18,  18 ),
		surface  = Color3.fromRGB(24,  24,  24 ),
		raised   = Color3.fromRGB(30,  30,  30 ),
		border   = Color3.fromRGB(48,  48,  48 ),
		borderHi = Color3.fromRGB(60,  60,  60 ),
		muted    = Color3.fromRGB(120, 120, 120),
		sub      = Color3.fromRGB(160, 160, 160),
		text     = Color3.fromRGB(250, 250, 250),
		white    = Color3.fromRGB(255, 255, 255),
		logoTop  = Color3.fromRGB(210, 210, 210),
		logoMid  = Color3.fromRGB(155, 155, 155),
		logoBot  = Color3.fromRGB(90,  90,  90 ),
	},

	Blood = {
		black    = Color3.fromRGB(0,   0,   0  ),
		bg       = Color3.fromRGB(14,  4,   4  ),
		surface  = Color3.fromRGB(22,  6,   6  ),
		raised   = Color3.fromRGB(50,  8,   8  ),
		border   = Color3.fromRGB(100, 10,  10 ),
		borderHi = Color3.fromRGB(160, 20,  20 ),
		muted    = Color3.fromRGB(160, 80,  80 ),
		sub      = Color3.fromRGB(200, 110, 110),
		text     = Color3.fromRGB(255, 220, 220),
		white    = Color3.fromRGB(230, 30,  30 ),
		logoTop  = Color3.fromRGB(220, 20,  20 ),
		logoMid  = Color3.fromRGB(140, 10,  10 ),
		logoBot  = Color3.fromRGB(60,  0,   0  ),
	},

	Neon = {
		black    = Color3.fromRGB(0,   0,   0  ),
		bg       = Color3.fromRGB(8,   6,   18 ),
		surface  = Color3.fromRGB(12,  10,  28 ),
		raised   = Color3.fromRGB(22,  16,  46 ),
		border   = Color3.fromRGB(80,  0,   160),
		borderHi = Color3.fromRGB(140, 0,   255),
		muted    = Color3.fromRGB(160, 80,  200),
		sub      = Color3.fromRGB(200, 120, 240),
		text     = Color3.fromRGB(240, 220, 255),
		white    = Color3.fromRGB(255, 0,   200),
		logoTop  = Color3.fromRGB(200, 0,   255),
		logoMid  = Color3.fromRGB(120, 0,   200),
		logoBot  = Color3.fromRGB(60,  0,   120),
	},

	Light = {
		black    = Color3.fromRGB(220, 220, 220),
		bg       = Color3.fromRGB(245, 245, 248),
		surface  = Color3.fromRGB(235, 235, 240),
		raised   = Color3.fromRGB(210, 212, 220),
		border   = Color3.fromRGB(180, 182, 192),
		borderHi = Color3.fromRGB(140, 142, 155),
		muted    = Color3.fromRGB(110, 112, 125),
		sub      = Color3.fromRGB(70,  72,  85 ),
		text     = Color3.fromRGB(20,  20,  30 ),
		white    = Color3.fromRGB(50,  100, 220),
		logoTop  = Color3.fromRGB(60,  80,  200),
		logoMid  = Color3.fromRGB(100, 120, 210),
		logoBot  = Color3.fromRGB(160, 175, 230),
	},
}

local activeThemeName = "Unflow"
local K = {}
for k, v in pairs(THEMES.Unflow) do
	K[k] = v
end

-- ========================================================================
-- theme broadcasting
-- ========================================================================
local themeBuckets = {}
local themeCustom = {}

local function registerThemeProp(instObj, prop, colorKey)
	local bucket = themeBuckets[colorKey]
	if not bucket then bucket = {}; themeBuckets[colorKey] = bucket end
	bucket[#bucket + 1] = { inst = instObj, prop = prop }
end

local function registerThemeUpdater(cb, target, skipInitial, keys)
	themeCustom[#themeCustom + 1] = { cb = cb, target = target }
	if not skipInitial then pcall(cb) end
end

local function refreshThemeUpdaters()
	for key, bucket in pairs(themeBuckets) do
		local col = K[key]
		local n = 0
		for i = 1, #bucket do
			local item = bucket[i]
			if item.inst and item.inst.Parent then
				n += 1; bucket[n] = item
				pcall(function() item.inst[item.prop] = col end)
			end
		end
		for i = n + 1, #bucket do bucket[i] = nil end
	end
	local n = 0
	for i = 1, #themeCustom do
		local item = themeCustom[i]
		if not item.target or item.target.Parent then
			n += 1; themeCustom[n] = item
			pcall(item.cb)
		end
	end
	for i = n + 1, #themeCustom do themeCustom[i] = nil end
end

local function setTheme(name)
	if not THEMES[name] then return end
	activeThemeName = name
	for k, v in pairs(THEMES[name]) do K[k] = v end
	refreshThemeUpdaters()
end

local function shade(color, factor)
	local h, s, v = color:ToHSV()
	v = math.clamp(v * factor, 0, 1)
	if factor < 1 then s = math.clamp(s * 1.05, 0, 1) end
	return Color3.fromHSV(h, s, v)
end

local function setAccentColor(color)
	if typeof(color) ~= "Color3" then return end
	K.white   = color
	K.logoTop = shade(color, 1.35)
	K.logoMid = color
	K.logoBot = shade(color, 0.55)
	refreshThemeUpdaters()
end

-- ========================================================================
-- shared helpers
-- ========================================================================
local function randomName()
	local chars = {}
	for i = 1, math.random(10, 16) do
		local r = math.random(1, 52)
		chars[i] = string.char(r <= 26 and 64 + r or 70 + r)
	end
	return table.concat(chars)
end

local function inst(cls, props, parent)
	local o = Instance.new(cls)
	for k, v in pairs(props or {}) do o[k] = v end
	if parent then o.Parent = parent end
	return o
end

local function tw(obj, goals, t, style, dir)
	return TweenService:Create(obj,
		TweenInfo.new(t or 0.15, style or Enum.EasingStyle.Quint, dir or Enum.EasingDirection.Out),
		goals)
end

local MOUSE1 = Enum.UserInputType.MouseButton1
local MOUSE_MOVE = Enum.UserInputType.MouseMovement
local TOUCH = Enum.UserInputType.Touch

local function trackDrag(onMove, onEnd)
	local moveConn, endConn
	local function stop()
		if not moveConn then return end
		moveConn:Disconnect(); endConn:Disconnect()
		moveConn, endConn = nil, nil
		if onEnd then onEnd() end
	end
	moveConn = UIS.InputChanged:Connect(function(i)
		if i.UserInputType == MOUSE_MOVE or i.UserInputType == TOUCH then onMove(i) end
	end)
	endConn = UIS.InputEnded:Connect(function(i)
		if i.UserInputType == MOUSE1 or i.UserInputType == TOUCH then stop() end
	end)
	return stop
end

local function rnd(p, r) return inst("UICorner", { CornerRadius = UDim.new(0, r or CORNER) }, p) end
local function pad(p, l, r, t, b)
	return inst("UIPadding", {
		PaddingLeft = UDim.new(0, l or 0), PaddingRight = UDim.new(0, r or 0),
		PaddingTop = UDim.new(0, t or 0), PaddingBottom = UDim.new(0, b or 0),
	}, p)
end
local function brd(p, col, thick)
	local colorKey, color = "border", col
	if typeof(col) == "string" then colorKey, color = col, nil end
	local stroke = inst("UIStroke", {
		Color = color or K[colorKey] or K.border,
		Thickness = thick or 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, p)
	if not color then registerThemeProp(stroke, "Color", colorKey) end
	return stroke
end

local function frame(parent, p)
	local colorKey, color = p.colorKey, p.color
	if typeof(color) == "string" then colorKey, color = color, nil end
	if not color and not colorKey and p.trans ~= 1 then colorKey = "surface" end
	local f = inst(p.class or "Frame", {
		BackgroundColor3 = color or (colorKey and K[colorKey]) or K.surface,
		BackgroundTransparency = p.trans or 0,
		BorderSizePixel = 0,
		Size = p.size or UDim2.fromScale(1, 1),
		Position = p.pos or UDim2.fromScale(0, 0),
		AnchorPoint = p.anchor or Vector2.zero,
		Name = p.name or "Frame",
		ZIndex = p.z or 1,
		ClipsDescendants = p.clip or false,
	}, parent)
	if colorKey then registerThemeProp(f, "BackgroundColor3", colorKey) end
	return f
end

local function lbl(parent, p)
	local colorKey, color = p.colorKey, p.color
	if typeof(color) == "string" then colorKey, color = color, nil end
	if not color and not colorKey then colorKey = "text" end
	local l = inst("TextLabel", {
		BackgroundTransparency = 1, AutoLocalize = false,
		Font = p.font or Enum.Font.GothamMedium,
		Text = p.text or "",
		TextColor3 = color or K[colorKey] or K.text,
		TextSize = p.size or 14,
		TextXAlignment = p.xa or Enum.TextXAlignment.Left,
		TextYAlignment = p.ya or Enum.TextYAlignment.Center,
		TextTransparency = p.trans or 0,
		TextWrapped = p.wrap or false,
		Size = p.sz or UDim2.fromScale(1, 1),
		Position = p.pos or UDim2.fromScale(0, 0),
		AnchorPoint = p.anchor or Vector2.zero,
		Name = p.name or "Lbl",
		ZIndex = p.z or 2,
	}, parent)
	if colorKey then registerThemeProp(l, "TextColor3", colorKey) end
	return l
end

local function btn(parent, p)
	local colorKey, color = p.colorKey, p.color
	if typeof(color) == "string" then colorKey, color = color, nil end
	local tcKey, tc = p.tcKey, p.tc
	if typeof(tc) == "string" then tcKey, tc = tc, nil end
	if not color and not colorKey then colorKey = "raised" end
	if not tc and not tcKey then tcKey = "text" end
	local b = inst("TextButton", {
		BackgroundColor3 = color or K[colorKey] or K.raised,
		BackgroundTransparency = p.trans or 0,
		BorderSizePixel = 0, AutoLocalize = false,
		Font = p.font or Enum.Font.GothamMedium,
		Text = p.text or "",
		TextColor3 = tc or K[tcKey] or K.text,
		TextSize = p.size or 14,
		TextXAlignment = p.xa or Enum.TextXAlignment.Center,
		AutoButtonColor = false,
		Size = p.sz or UDim2.new(0, 80, 0, 34),
		Position = p.pos or UDim2.fromScale(0, 0),
		AnchorPoint = p.anchor or Vector2.zero,
		Name = p.name or "Btn",
		ZIndex = p.z or 3,
	}, parent)
	if colorKey then registerThemeProp(b, "BackgroundColor3", colorKey) end
	if tcKey then registerThemeProp(b, "TextColor3", tcKey) end
	return b
end

local function img(parent, p)
	local colorKey, color = p.colorKey, p.color
	if typeof(color) == "string" then colorKey, color = color, nil end
	if not color and not colorKey then colorKey = "text" end
	local i = inst("ImageLabel", {
		BackgroundTransparency = 1,
		Image = p.img or "",
		ImageColor3 = color or K[colorKey] or K.text,
		Size = p.sz or UDim2.fromScale(1, 1),
		Position = p.pos or UDim2.fromScale(0, 0),
		AnchorPoint = p.anchor or Vector2.zero,
		Name = p.name or "Img",
		ZIndex = p.z or 2,
		ScaleType = Enum.ScaleType.Fit,
	}, parent)
	if colorKey then registerThemeProp(i, "ImageColor3", colorKey) end
	return i
end

-- ========================================================================
-- widget primitives
-- ========================================================================
local function makeToggle(parent, initialState)
	local state = initialState or false
	local W, H, KN = 40, 22, 16
	local track = frame(parent, {
		name = "Track", color = state and K.white or K.raised,
		size = UDim2.new(0, W, 0, H), z = 5,
	})
	rnd(track, 99); brd(track, "border", 1)
	local knob = frame(track, {
		name = "Knob", color = state and K.black or K.white,
		size = UDim2.new(0, KN, 0, KN),
		pos = UDim2.new(0, state and W - KN - 3 or 3, 0.5, 0),
		anchor = Vector2.new(0, 0.5), z = 6,
	})
	rnd(knob, 99)
	local changedEvent = Instance.new("BindableEvent"); changedEvent.Parent = track

	local function update(s, animate)
		state = s
		local tx = s and W - KN - 3 or 3
		local tc = s and K.white or K.raised
		local kc = s and K.black or K.white
		if animate then
			tw(knob, { Position = UDim2.new(0, tx, 0.5, 0), BackgroundColor3 = kc }, 0.18):Play()
			tw(track, { BackgroundColor3 = tc }, 0.18):Play()
		else
			knob.Position = UDim2.new(0, tx, 0.5, 0)
			track.BackgroundColor3 = tc; knob.BackgroundColor3 = kc
		end
	end
	registerThemeUpdater(function() update(state, false) end, track, true)

	local hit = inst("TextButton", {
		BackgroundTransparency = 1, Text = "",
		Size = UDim2.fromScale(1, 1), ZIndex = 7, AutoButtonColor = false,
	}, track)
	hit.MouseButton1Click:Connect(function()
		update(not state, true); changedEvent:Fire(state)
	end)
	return {
		frame = track,
		set = function(_, v) update(v and true or false, true); changedEvent:Fire(state) end,
		get = function() return state end,
		changed = changedEvent.Event,
	}
end

local function makeSlider(parent, minV, maxV, defaultV, decimals)
	decimals = decimals or 0
	local val = math.clamp(defaultV or minV, minV, maxV)
	local TRACK_H, KNOB_S = 5, 14
	local changedEvent = Instance.new("BindableEvent")
	local wrap = frame(parent, {
		name = "SliderWrap", trans = 1,
		size = UDim2.new(1, 0, 0, KNOB_S + 10), z = 5,
	})
	changedEvent.Parent = wrap
	local track = frame(wrap, {
		name = "Track", colorKey = "border",
		size = UDim2.new(1, -KNOB_S, 0, TRACK_H),
		pos = UDim2.new(0, KNOB_S / 2, 0.5, 0), anchor = Vector2.new(0, 0.5), z = 5,
	})
	rnd(track, 99)
	local fill = frame(track, { name = "Fill", colorKey = "white", size = UDim2.new(0, 0, 1, 0), z = 6 })
	rnd(fill, 99)
	local knob = frame(track, {
		name = "Knob", colorKey = "white",
		size = UDim2.new(0, KNOB_S, 0, KNOB_S),
		pos = UDim2.new(0, 0, 0.5, 0), anchor = Vector2.new(0.5, 0.5), z = 7,
	})
	rnd(knob, 99)

	local function setValue(v, silent)
		local nv = math.clamp(v, minV, maxV)
		local mult = 10 ^ decimals
		nv = math.floor(nv * mult + 0.5) / mult
		val = nv
		local pct = (val - minV) / (maxV - minV)
		fill.Size = UDim2.new(pct, 0, 1, 0)
		knob.Position = UDim2.new(pct, 0, 0.5, 0)
		if not silent then changedEvent:Fire(val) end
	end

	local hit = inst("TextButton", {
		BackgroundTransparency = 1, Text = "",
		Size = UDim2.fromScale(1, 1), ZIndex = 8, AutoButtonColor = false,
	}, wrap)
	local dragging, stopDrag = false, nil
	local function onInput(input)
		local abs = track.AbsolutePosition.X
		local sz = track.AbsoluteSize.X
		local pct = math.clamp((input.Position.X - abs) / sz, 0, 1)
		setValue(minV + pct * (maxV - minV))
	end
	hit.InputBegan:Connect(function(inp)
		if inp.UserInputType == MOUSE1 or inp.UserInputType == TOUCH then
			dragging = true; onInput(inp)
			if stopDrag then stopDrag() end
			stopDrag = trackDrag(function(i) if dragging then onInput(i) end end, function() dragging = false end)
		end
	end)
	wrap.Destroying:Connect(function() if stopDrag then stopDrag() end end)
	setValue(val, true)

	return {
		frame = wrap,
		setValue = setValue,
		getValue = function() return val end,
		changed = changedEvent.Event,
	}
end

local function makeDropdown(parent, options, default, onOpen)
	local selected = type(default) == "string" and default or (options[default or 1] or options[1] or "")
	local open = false
	local changedEvent = Instance.new("BindableEvent")
	local W, H = 150, 28

	local wrap = frame(parent, { name = "DDWrap", trans = 1, size = UDim2.new(0, W, 0, H), z = 10 })
	changedEvent.Parent = wrap
	local header = btn(wrap, {
		name = "DHead", text = "  " .. selected, size = 13, colorKey = "bg", tcKey = "text",
		sz = UDim2.new(1, 0, 1, 0), z = 11, xa = Enum.TextXAlignment.Left,
	})
	header.TextTruncate = Enum.TextTruncate.AtEnd
	rnd(header, 6); brd(header, "border", 1)
	local arrow = lbl(header, {
		text = "v", font = Enum.Font.GothamBold, size = 12, colorKey = "sub",
		sz = UDim2.new(0, 20, 1, 0), pos = UDim2.new(1, -24, 0, 0), z = 12,
		xa = Enum.TextXAlignment.Center,
	})
	local list = inst("ScrollingFrame", {
		Name = "List", BackgroundColor3 = K.raised, BorderSizePixel = 0,
		Size = UDim2.new(0, W, 0, 0), Position = UDim2.new(0, 0, 0, H + 2),
		ClipsDescendants = true, ZIndex = 150, Visible = false,
		ScrollBarThickness = 3, ScrollBarImageColor3 = K.border,
		CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
	}, wrap)
	registerThemeProp(list, "BackgroundColor3", "raised")
	rnd(list, 6); brd(list, "border", 1)
	inst("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }, list)

	local function closeIt()
		open = false
		tw(list, { Size = UDim2.new(0, W, 0, 0) }, 0.12):Play()
		task.delay(0.13, function() if not open then list.Visible = false end end)
	end
	local function populate()
		for _, c in ipairs(list:GetChildren()) do if c:IsA("TextButton") then c:Destroy() end end
		for i, opt in ipairs(options) do
			local isSel = opt == selected
			local ob = btn(list, {
				text = "  " .. opt, size = 12, colorKey = "raised",
				tcKey = isSel and "white" or "sub",
				sz = UDim2.new(1, 0, 0, 26), z = 151, xa = Enum.TextXAlignment.Left,
			})
			ob.LayoutOrder = i
			ob.MouseEnter:Connect(function() tw(ob, { BackgroundColor3 = K.border }, 0.08):Play() end)
			ob.MouseLeave:Connect(function() tw(ob, { BackgroundColor3 = K.raised }, 0.08):Play() end)
			ob.MouseButton1Click:Connect(function()
				selected = opt
				header.Text = "  " .. selected
				closeIt(); changedEvent:Fire(selected); populate()
			end)
		end
	end
	populate()

	header.MouseButton1Click:Connect(function()
		if onOpen and not open then pcall(onOpen) end
		open = not open
		if open then
			list.Visible = true
			tw(list, { Size = UDim2.new(0, W, 0, math.min(180, #options * 26)) }, 0.16):Play()
			tw(arrow, { Rotation = 180 }, 0.15):Play()
		else
			closeIt(); tw(arrow, { Rotation = 0 }, 0.15):Play()
		end
	end)

	return {
		frame = wrap,
		getValue = function() return selected end,
		setValue = function(_, v)
			if type(v) == "number" then selected = options[v] or selected else selected = v end
			header.Text = "  " .. selected
			populate(); changedEvent:Fire(selected)
		end,
		setOptions = function(_, newOpts)
			options = newOpts
			local found = false
			for _, o in ipairs(options) do if o == selected then found = true break end end
			if not found then selected = options[1] or ""; header.Text = "  " .. selected end
			populate()
		end,
		changed = changedEvent.Event,
		close = closeIt,
	}
end

local function makeTextBox(parent, placeholder, defaultText)
	local changedEvent = Instance.new("BindableEvent")
	local box = inst("TextBox", {
		Name = "Input", AutoLocalize = false,
		BackgroundColor3 = K.bg, BorderSizePixel = 0,
		Font = Enum.Font.GothamMedium, Text = defaultText or "",
		PlaceholderText = placeholder or "...",
		PlaceholderColor3 = K.muted, TextColor3 = K.text,
		TextSize = 13, TextXAlignment = Enum.TextXAlignment.Left,
		ClearTextOnFocus = false, TextTruncate = Enum.TextTruncate.AtEnd,
		Size = UDim2.new(0, 150, 0, 28), ZIndex = 10,
	}, parent)
	changedEvent.Parent = box
	rnd(box, 6); brd(box, "border", 1); pad(box, 8, 8, 0, 0)
	registerThemeProp(box, "BackgroundColor3", "bg")
	registerThemeProp(box, "PlaceholderColor3", "muted")
	registerThemeProp(box, "TextColor3", "text")
	box.FocusLost:Connect(function(enterPressed) changedEvent:Fire(box.Text, enterPressed) end)
	return {
		frame = box,
		getText = function() return box.Text end,
		setText = function(_, t) box.Text = tostring(t); changedEvent:Fire(box.Text, false) end,
		changed = changedEvent.Event,
	}
end

local function makeColorPicker(parent, defaultColor, onOpen)
	local col = defaultColor or Color3.new(1, 1, 1)
	local h, s, v = col:ToHSV()
	local changedEvent = Instance.new("BindableEvent")
	local open = false
	local PH = 26

	local wrap = frame(parent, { name = "CPWrap", trans = 1, size = UDim2.new(0, 48, 0, PH), z = 10 })
	changedEvent.Parent = wrap
	local sw = btn(wrap, {
		name = "Sw", text = "", color = col,
		sz = UDim2.new(1, 0, 1, 0), z = 11,
	})
	rnd(sw, 6); brd(sw, "border", 1)

	local PANEL_W, PANEL_H = 180, 170
	local panel = frame(wrap, {
		name = "Panel", colorKey = "raised",
		size = UDim2.new(0, PANEL_W, 0, PANEL_H),
		pos = UDim2.new(0, -130, 0, PH + 4), z = 150, clip = true,
	})
	panel.Visible = false
	rnd(panel, 8); brd(panel, "border", 1); pad(panel, 8, 8, 8, 8)

	local svMap = inst("TextButton", {
		Name = "SV", BackgroundColor3 = Color3.fromHSV(h, 1, 1),
		Text = "", Size = UDim2.new(1, 0, 0, 100),
		ZIndex = 151, AutoButtonColor = false,
	}, panel)
	rnd(svMap, 6)
	local wg = frame(svMap, { size = UDim2.fromScale(1, 1), color = Color3.new(1, 1, 1), z = 152 })
	rnd(wg, 6)
	inst("UIGradient", {
		Color = ColorSequence.new(Color3.new(1, 1, 1)),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(1, 1),
		}),
	}, wg)
	local bg = frame(svMap, { size = UDim2.fromScale(1, 1), color = Color3.new(0, 0, 0), z = 153 })
	rnd(bg, 6)
	inst("UIGradient", {
		Rotation = 90,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(1, 0),
		}),
	}, bg)
	local svCur = frame(bg, {
		size = UDim2.new(0, 10, 0, 10), trans = 1, anchor = Vector2.new(0.5, 0.5),
		pos = UDim2.new(s, 0, 1 - v, 0), z = 155,
	})
	rnd(svCur, 99); brd(svCur, Color3.new(1, 1, 1), 2)

	local hueTrack = inst("TextButton", {
		Name = "Hue", BackgroundColor3 = Color3.new(1, 1, 1), Text = "",
		Size = UDim2.new(1, 0, 0, 12), Position = UDim2.new(0, 0, 0, 108),
		ZIndex = 151, AutoButtonColor = false,
	}, panel)
	rnd(hueTrack, 6)
	inst("UIGradient", {
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 0, 0)),
			ColorSequenceKeypoint.new(0.17, Color3.fromRGB(255, 255, 0)),
			ColorSequenceKeypoint.new(0.33, Color3.fromRGB(0, 255, 0)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(0, 255, 255)),
			ColorSequenceKeypoint.new(0.67, Color3.fromRGB(0, 0, 255)),
			ColorSequenceKeypoint.new(0.83, Color3.fromRGB(255, 0, 255)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 0, 0)),
		}),
	}, hueTrack)
	local hCur = frame(hueTrack, {
		size = UDim2.new(0, 4, 1, 4), pos = UDim2.new(h, 0, 0.5, 0),
		anchor = Vector2.new(0.5, 0.5), color = Color3.new(1, 1, 1), z = 155,
	})
	rnd(hCur, 2); brd(hCur, Color3.new(0, 0, 0), 1)

	local hexLbl = lbl(panel, {
		text = "", font = Enum.Font.Code, size = 12, colorKey = "text",
		sz = UDim2.new(1, 0, 0, 16), pos = UDim2.new(0, 0, 0, 130), z = 151,
		xa = Enum.TextXAlignment.Center,
	})

	local function refresh(silent)
		col = Color3.fromHSV(h, s, v)
		sw.BackgroundColor3 = col
		svMap.BackgroundColor3 = Color3.fromHSV(h, 1, 1)
		svCur.Position = UDim2.new(s, 0, 1 - v, 0)
		hCur.Position = UDim2.new(h, 0, 0.5, 0)
		hexLbl.Text = string.format("#%02X%02X%02X",
			math.floor(col.R * 255 + 0.5), math.floor(col.G * 255 + 0.5), math.floor(col.B * 255 + 0.5))
		if not silent then changedEvent:Fire(col) end
	end

	local dragSV, dragH, stopDrag = false, false, nil
	local function updateSV(inp)
		local w, hh = svMap.AbsoluteSize.X, svMap.AbsoluteSize.Y
		if w <= 0 or hh <= 0 then return end
		local px = math.clamp(inp.Position.X - svMap.AbsolutePosition.X, 0, w)
		local py = math.clamp(inp.Position.Y - svMap.AbsolutePosition.Y, 0, hh)
		s = px / w; v = 1 - py / hh; refresh()
	end
	local function updateH(inp)
		local w = hueTrack.AbsoluteSize.X
		if w <= 0 then return end
		local px = math.clamp(inp.Position.X - hueTrack.AbsolutePosition.X, 0, w)
		h = px / w; refresh()
	end

	svMap.InputBegan:Connect(function(inp)
		if inp.UserInputType == MOUSE1 or inp.UserInputType == TOUCH then
			dragSV = true; updateSV(inp)
			if stopDrag then stopDrag() end
			stopDrag = trackDrag(function(i)
				if dragSV then updateSV(i) elseif dragH then updateH(i) end
			end, function() dragSV, dragH = false, false end)
		end
	end)
	hueTrack.InputBegan:Connect(function(inp)
		if inp.UserInputType == MOUSE1 or inp.UserInputType == TOUCH then
			dragH = true; updateH(inp)
			if stopDrag then stopDrag() end
			stopDrag = trackDrag(function(i)
				if dragSV then updateSV(i) elseif dragH then updateH(i) end
			end, function() dragSV, dragH = false, false end)
		end
	end)
	wrap.Destroying:Connect(function() if stopDrag then stopDrag() end end)

	local function closeIt() open = false; panel.Visible = false end
	sw.MouseButton1Click:Connect(function()
		if not open and onOpen then pcall(onOpen) end
		open = not open; panel.Visible = open
	end)

	refresh(true)
	return {
		frame = wrap,
		getValue = function() return col end,
		setValue = function(_, c) col = c; h, s, v = c:ToHSV(); refresh() end,
		changed = changedEvent.Event,
		close = closeIt,
	}
end

-- ========================================================================
-- UnflowUI module
-- ========================================================================
local UnflowUI = {}
UnflowUI.Debug = false
UnflowUI.Themes = THEMES
UnflowUI.Version = "0.2.0"

local function safeCall(fn, ...)
	local ok, err = pcall(fn, ...)
	if not ok and UnflowUI.Debug then warn("[UnflowUI] " .. tostring(err)) end
end

local UnflowPanels = {}
local function closeUnflowPanels()
	for _, p in ipairs(UnflowPanels) do pcall(function() p:Destroy() end) end
	table.clear(UnflowPanels)
end

function UnflowUI:SetTheme(name) setTheme(name) end
function UnflowUI:GetTheme() return activeThemeName end
function UnflowUI:SetAccentColor(c) setAccentColor(c) end
function UnflowUI:GetAccentColor() return K.white end
function UnflowUI:RegisterTheme(name, palette)
	assert(type(name) == "string" and type(palette) == "table", "RegisterTheme(name, palette)")
	THEMES[name] = palette
end

function UnflowUI:CreateWindow(config)
	config = config or {}
	if config.Theme and THEMES[config.Theme] then setTheme(config.Theme) end
	if config.AccentColor then setAccentColor(config.AccentColor) end

	local allClosers = {}
	local MOBILE = isMobile()
	local vp = camera.ViewportSize
	local WIN_W = config.Size and math.clamp(config.Size[1], 200, vp.X - 20) or math.min(vp.X - 20, 680)
	local WIN_H = config.Size and math.clamp(config.Size[2], 200, vp.Y - 40) or math.min(vp.Y - 40, 420)
	local SIDE_W = math.clamp(math.floor(WIN_W * 0.25), 90, 170)
	local TITLE = config.Title or "Unflow"
	local LOGO = (config.Logo or config.LogoID) and tostring(config.Logo or config.LogoID) or LOGO_ASSET

	local guiParent = CoreGui
	pcall(function()
		if typeof(gethui) == "function" then guiParent = gethui()
		elseif typeof(cloneref) == "function" then guiParent = cloneref(CoreGui) end
	end)

	local existing = getgenv().UnflowUIGui
	if typeof(existing) == "Instance" and existing.Parent then existing:Destroy() end
	closeUnflowPanels()

	local sg = inst("ScreenGui", {
		Name = randomName(), ResetOnSpawn = false,
		IgnoreGuiInset = true, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 999,
	}, guiParent)
	getgenv().UnflowUIGui = sg

	local liveConns = {}
	local function bind(signal, fn)
		local c = signal:Connect(fn); table.insert(liveConns, c); return c
	end

	local tornDown = false
	local function teardown()
		if tornDown then return end
		tornDown = true
		closeUnflowPanels()
		for _, c in ipairs(liveConns) do pcall(function() c:Disconnect() end) end
		table.clear(liveConns)
	end
	sg.Destroying:Connect(teardown)

	-- ============== window frame ==============
	local win = frame(sg, {
		name = "Win", colorKey = "bg",
		size = UDim2.new(0, WIN_W, 0, WIN_H),
		pos = UDim2.new(0.5, 0, 0.5, 0), anchor = Vector2.new(0.5, 0.5),
		z = 2,
	})
	win.Active = true
	brd(win, "border", 1); rnd(win, 10)

	local outerGlow = frame(win, {
		name = "Glow", colorKey = "white", trans = 0.93,
		size = UDim2.new(1, 10, 1, 10), pos = UDim2.new(0, -5, 0, -5), z = 1,
	})
	rnd(outerGlow, 14)

	-- titlebar
	local titlebar = frame(win, {
		name = "Titlebar", colorKey = "bg", size = UDim2.new(1, 0, 0, 38), z = 5,
	})
	rnd(titlebar, 10)
	frame(titlebar, { name = "Div", colorKey = "border", size = UDim2.new(1, 0, 0, 1), pos = UDim2.new(0, 0, 1, -1), z = 6 })

	local titleLbl = lbl(titlebar, {
		text = TITLE, font = Enum.Font.GothamBold, size = 16, colorKey = "white",
		sz = UDim2.new(0, 200, 1, 0), pos = UDim2.new(0, 16, 0, 0), z = 6,
	})
	if config.Subtitle then
		lbl(titlebar, {
			text = config.Subtitle, font = Enum.Font.Gotham, size = 12, colorKey = "muted",
			sz = UDim2.new(0, 120, 1, 0), pos = UDim2.new(0, 16 + (#TITLE * 9) + 10, 0, 0), z = 6,
		})
	end

	-- controls right
	local ctrlFrame = frame(titlebar, {
		name = "Ctrls", colorKey = "bg", trans = 1,
		size = UDim2.new(0, 80, 0, 30),
		pos = UDim2.new(1, -8, 0.5, 0), anchor = Vector2.new(1, 0.5), z = 6,
	})
	inst("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Right,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6),
	}, ctrlFrame)

	local function makeCtrlBtn(iconName, name, isClose)
		local b = btn(ctrlFrame, {
			name = name, colorKey = "raised", trans = 1,
			sz = UDim2.new(0, 28, 0, 28), z = 7,
		})
		rnd(b, 6)
		local ic
		if lucide and getLucide(iconName, 16) ~= "" then
			ic = img(b, {
				img = getLucide(iconName, 16), colorKey = "sub",
				sz = UDim2.new(0, 16, 0, 16), pos = UDim2.new(0.5, 0, 0.5, 0),
				anchor = Vector2.new(0.5, 0.5), z = 8,
			})
		else
			ic = lbl(b, {
				text = isClose and "X" or (iconName == "minus" and "-" or "?"),
				font = Enum.Font.GothamBold, size = 14, colorKey = "sub",
				sz = UDim2.fromScale(1, 1), xa = Enum.TextXAlignment.Center, z = 8,
			})
		end
		local fadeProp = ic:IsA("ImageLabel") and "ImageColor3" or "TextColor3"
		b.MouseEnter:Connect(function()
			tw(b, { BackgroundTransparency = 0, BackgroundColor3 = isClose and Color3.fromRGB(220, 60, 60) or K.border }, 0.1):Play()
			tw(ic, { [fadeProp] = K.white }, 0.1):Play()
		end)
		b.MouseLeave:Connect(function()
			tw(b, { BackgroundTransparency = 1, BackgroundColor3 = K.raised }, 0.1):Play()
			tw(ic, { [fadeProp] = K.sub }, 0.1):Play()
		end)
		return b
	end

	local minBtn = makeCtrlBtn("minus", "Min", false); minBtn.LayoutOrder = 1
	local closeBtn = makeCtrlBtn("x", "Close", true); closeBtn.LayoutOrder = 2

	-- drag title
	local dragging, ds, ws
	titlebar.InputBegan:Connect(function(inp)
		if inp.UserInputType == MOUSE1 or inp.UserInputType == TOUCH then
			if dragging then return end
			dragging = true; ds = inp.Position; ws = win.Position
			trackDrag(function(m)
				local d = m.Position - ds
				win.Position = UDim2.new(ws.X.Scale, ws.X.Offset + d.X, ws.Y.Scale, ws.Y.Offset + d.Y)
			end, function() dragging = false end)
		end
	end)

	-- body
	local body = frame(win, {
		name = "Body", colorKey = "bg",
		size = UDim2.new(1, 0, 1, -38), pos = UDim2.new(0, 0, 0, 38), z = 4, clip = true,
	})
	rnd(body, 10)

	-- sidebar
	local sidebar = frame(body, {
		name = "Sidebar", colorKey = "surface",
		size = UDim2.new(0, SIDE_W, 1, -8), pos = UDim2.new(0, 4, 0, 4), z = 5,
	})
	rnd(sidebar, 8)
	local sidebarScroll = inst("ScrollingFrame", {
		Name = "SideScroll", Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, BorderSizePixel = 0,
		ScrollBarThickness = 0, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ZIndex = 6,
	}, sidebar)
	inst("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 4) }, sidebarScroll)
	pad(sidebarScroll, 6, 6, 8, 8)

	-- content area
	local contentX = SIDE_W + 12
	local contentArea = frame(body, {
		name = "Content", colorKey = "surface",
		size = UDim2.new(1, -contentX - 4, 1, -8), pos = UDim2.new(0, contentX, 0, 4), z = 5, clip = true,
	})
	rnd(contentArea, 8)

	-- close logic
	closeBtn.MouseButton1Click:Connect(function()
		teardown()
		local s = Instance.new("UIScale"); s.Scale = 1; s.Parent = win
		tw(s, { Scale = 0 }, 0.25, Enum.EasingStyle.Back, Enum.EasingDirection.In):Play()
		tw(outerGlow, { BackgroundTransparency = 1 }, 0.15):Play()
		task.delay(0.3, function() sg:Destroy() end)
	end)

	-- minimize
	local minimized = false
	local winRestoreSize, winRestorePos = win.Size, win.Position
	local function doMinimize()
		if minimized then return end
		minimized = true
		winRestoreSize = win.Size; winRestorePos = win.Position
		body.Visible = false
		tw(win, { Size = UDim2.new(0, WIN_W, 0, 38) }, 0.2):Play()
	end
	local function doRestore()
		if not minimized then return end
		minimized = false
		tw(win, { Size = winRestoreSize }, 0.2):Play()
		task.delay(0.2, function() body.Visible = true end)
	end
	minBtn.MouseButton1Click:Connect(function()
		if minimized then doRestore() else doMinimize() end
	end)

	-- toggle key
	local toggleKey = config.ToggleKey or Enum.KeyCode.RightShift
	if getgenv().UnflowUIToggleConn then pcall(function() getgenv().UnflowUIToggleConn:Disconnect() end) end
	getgenv().UnflowUIToggleConn = bind(UIS.InputBegan, function(inp)
		if toggleKey and inp.KeyCode == toggleKey and not UIS:GetFocusedTextBox() then
			if minimized then doRestore() else doMinimize() end
		end
	end)

	-- ============== tabs ==============
	local navBtns, tabs = {}, {}
	local activePage
	local function setNav(name)
		activePage = name
		for _, closer in ipairs(allClosers) do pcall(closer) end
		for n, nb in pairs(navBtns) do
			local active = n == name
			nb.lbl.Font = active and Enum.Font.GothamBold or Enum.Font.GothamMedium
			tw(nb.lbl, { TextColor3 = active and K.white or K.sub }, 0.15):Play()
			if nb.icon then tw(nb.icon, { ImageColor3 = active and K.white or K.sub }, 0.15):Play() end
			tw(nb.bg, { BackgroundTransparency = active and 0.92 or 1 }, 0.15):Play()
			tw(nb.accent, { BackgroundTransparency = active and 0 or 1 }, 0.15):Play()
		end
		for n, t in pairs(tabs) do t.content.Visible = (n == name) end
	end

	local Window = { Gui = sg, _tabs = tabs }
	local tabCount = 0

	function Window:AddTab(tabName, iconName)
		tabCount = tabCount + 1
		local tabKey = tabName

		local tabContent = frame(contentArea, {
			name = "Tab_" .. tabName, trans = 1, size = UDim2.fromScale(1, 1), z = 5,
		})
		tabContent.Visible = false

		lbl(tabContent, {
			text = tabName, font = Enum.Font.GothamBold, size = 15, colorKey = "white",
			sz = UDim2.new(1, -24, 0, 20), pos = UDim2.new(0, 14, 0, 10), z = 6,
		})
		frame(tabContent, { name = "HDiv", colorKey = "border", size = UDim2.new(1, -20, 0, 1), pos = UDim2.new(0, 10, 0, 36), z = 6 })

		local scroll = inst("ScrollingFrame", {
			Name = "Scroll", Size = UDim2.new(1, 0, 1, -42), Position = UDim2.new(0, 0, 0, 42),
			BackgroundTransparency = 1, BorderSizePixel = 0,
			ScrollBarThickness = 2, ScrollBarImageColor3 = K.border,
			CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ZIndex = 6,
		}, tabContent)
		registerThemeProp(scroll, "ScrollBarImageColor3", "border")
		pad(scroll, 14, 14, 8, 14)
		inst("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 4) }, scroll)

		-- sidebar nav button
		local nb = frame(sidebarScroll, { name = "NB_" .. tabName, colorKey = "white", trans = 1, size = UDim2.new(1, 0, 0, 34), z = 6 })
		nb.LayoutOrder = tabCount
		rnd(nb, 6)
		local accent = frame(nb, {
			colorKey = "white", trans = 1,
			size = UDim2.new(0, 3, 0, 16), pos = UDim2.new(0, 0, 0.5, 0), anchor = Vector2.new(0, 0.5), z = 8,
		})
		rnd(accent, 99)
		local nIcon
		local textPad = 12
		if iconName and lucide and getLucide(iconName, 16) ~= "" then
			nIcon = img(nb, {
				img = getLucide(iconName, 16), colorKey = "sub",
				sz = UDim2.new(0, 16, 0, 16), pos = UDim2.new(0, 10, 0.5, 0), anchor = Vector2.new(0, 0.5), z = 7,
			})
			textPad = 32
		end
		local nLbl = lbl(nb, {
			text = tabName, font = Enum.Font.GothamMedium, size = 13, colorKey = "sub",
			sz = UDim2.new(1, -textPad - 6, 1, 0), pos = UDim2.new(0, textPad, 0, 0), z = 7,
		})
		nLbl.TextTruncate = Enum.TextTruncate.AtEnd
		local tbb = inst("TextButton", {
			BackgroundTransparency = 1, Text = "",
			Size = UDim2.fromScale(1, 1), ZIndex = 9, AutoButtonColor = false,
		}, nb)
		tbb.MouseButton1Click:Connect(function() setNav(tabKey) end)
		navBtns[tabKey] = { bg = nb, accent = accent, lbl = nLbl, icon = nIcon }
		tabs[tabKey] = { content = tabContent, scroll = scroll }
		if tabCount == 1 then task.defer(function() setNav(tabKey) end) end

		local Tab = {}
		local rowCounter = 0

		local function makeRow(title, subtitle, iconName, risky, beta)
			rowCounter = rowCounter + 1
			local accentColor = risky and RISKY or beta and BETA or nil
			local rowH = subtitle and 50 or 36
			local r = frame(scroll, {
				name = "Row_" .. title, colorKey = "raised", size = UDim2.new(1, 0, 0, rowH), z = 7,
			})
			r.LayoutOrder = rowCounter
			rnd(r, 6)
			local textX = ROW_PAD
			if iconName and lucide and getLucide(iconName, 18) ~= "" then
				img(r, {
					img = getLucide(iconName, 18),
					color = accentColor, colorKey = not accentColor and "text" or nil,
					sz = UDim2.new(0, 18, 0, 18), pos = UDim2.new(0, ROW_PAD, 0.5, 0), anchor = Vector2.new(0, 0.5), z = 8,
				})
				textX = ROW_PAD + 26
			end
			lbl(r, {
				name = "Title", text = title, font = Enum.Font.GothamMedium, size = 13,
				color = accentColor, colorKey = not accentColor and "text" or nil,
				sz = UDim2.new(0.6, 0, 0, 18),
				pos = UDim2.new(0, textX, 0, subtitle and 8 or 9), z = 8,
			}).TextTruncate = Enum.TextTruncate.AtEnd
			if subtitle then
				lbl(r, {
					name = "Sub", text = subtitle, font = Enum.Font.Gotham, size = 11, colorKey = "muted",
					sz = UDim2.new(0.6, 0, 0, 14), pos = UDim2.new(0, textX, 0, 26), z = 8,
				})
			end
			r:SetAttribute("TextX", textX)
			return r
		end

		function Tab:AddToggle(opts)
			opts = opts or {}
			local r = makeRow(opts.Title or "Toggle", opts.Subtitle, opts.Icon, opts.Risky, opts.Beta)
			local tog = makeToggle(r, opts.Default == true)
			tog.frame.Position = UDim2.new(1, -ROW_PAD, 0.5, 0)
			tog.frame.AnchorPoint = Vector2.new(1, 0.5)
			tog.frame.ZIndex = 9
			if opts.Callback then tog.changed:Connect(function(v) safeCall(opts.Callback, v) end) end
			if opts.Default then safeCall(opts.Callback, true) end
			return {
				Set = function(_, v) tog:set(v) end,
				Get = function() return tog:get() end,
				Changed = tog.changed,
			}
		end

		function Tab:AddSlider(opts)
			opts = opts or {}
			local r = frame(scroll, {
				name = "SlRow", colorKey = "raised", size = UDim2.new(1, 0, 0, 56), z = 7,
			})
			rowCounter = rowCounter + 1; r.LayoutOrder = rowCounter
			rnd(r, 6)
			local textX = ROW_PAD
			if opts.Icon and lucide and getLucide(opts.Icon, 18) ~= "" then
				img(r, {
					img = getLucide(opts.Icon, 18), colorKey = "text",
					sz = UDim2.new(0, 18, 0, 18), pos = UDim2.new(0, ROW_PAD, 0, 10), z = 8,
				})
				textX = ROW_PAD + 26
			end
			lbl(r, {
				text = opts.Title or "Slider", font = Enum.Font.GothamMedium, size = 13, colorKey = "text",
				sz = UDim2.new(1, -textX - 70, 0, 18), pos = UDim2.new(0, textX, 0, 8), z = 8,
			}).TextTruncate = Enum.TextTruncate.AtEnd
			local valLbl = lbl(r, {
				text = tostring(opts.Default or opts.Min or 0), font = Enum.Font.GothamBold, size = 12, colorKey = "white",
				sz = UDim2.new(0, 60, 0, 18), pos = UDim2.new(1, -ROW_PAD, 0, 8), anchor = Vector2.new(1, 0),
				xa = Enum.TextXAlignment.Right, z = 9,
			})
			local sl = makeSlider(r, opts.Min or 0, opts.Max or 100, opts.Default or 0, opts.Decimals or 0)
			sl.frame.Position = UDim2.new(0, ROW_PAD, 0, 30)
			sl.frame.Size = UDim2.new(1, -ROW_PAD * 2, 0, sl.frame.Size.Y.Offset)
			sl.frame.ZIndex = 8
			local suffix = opts.Suffix or ""
			sl.changed:Connect(function(v) valLbl.Text = tostring(v) .. suffix end)
			if opts.Callback then sl.changed:Connect(function(v) safeCall(opts.Callback, v) end) end
			return {
				Set = function(_, v) sl.setValue(v) end,
				Get = function() return sl.getValue() end,
				Changed = sl.changed,
			}
		end

		function Tab:AddDropdown(opts)
			opts = opts or {}
			local r = makeRow(opts.Title or "Dropdown", opts.Subtitle, opts.Icon, opts.Risky, opts.Beta)
			local dd = makeDropdown(r, opts.Options or opts.List or { "Option 1" }, opts.Default or 1, function()
				for _, closer in ipairs(allClosers) do pcall(closer) end
			end)
			dd.frame.Position = UDim2.new(1, -ROW_PAD, 0.5, 0)
			dd.frame.AnchorPoint = Vector2.new(1, 0.5)
			dd.frame.ZIndex = 10
			table.insert(allClosers, dd.close)
			if opts.Callback then dd.changed:Connect(function(v) safeCall(opts.Callback, v) end) end
			return {
				Set = function(_, v) dd.setValue(nil, v) end,
				Get = function() return dd.getValue() end,
				SetOptions = function(_, o) dd.setOptions(nil, o) end,
				Changed = dd.changed,
			}
		end

		function Tab:AddButton(opts)
			opts = opts or {}
			local r = makeRow(opts.Title or "Button", opts.Subtitle, opts.Icon, opts.Risky, opts.Beta)
			local text = opts.Text or opts.ButtonText or "Run"
			local bW = math.max(70, #text * 7 + 24)
			local ab = btn(r, {
				text = text, font = Enum.Font.GothamMedium, size = 12,
				colorKey = "bg", tcKey = "white",
				sz = UDim2.new(0, bW, 0, 26),
				pos = UDim2.new(1, -ROW_PAD, 0.5, 0), anchor = Vector2.new(1, 0.5), z = 9,
			})
			rnd(ab, 6); brd(ab, "border", 1)
			ab.MouseEnter:Connect(function() tw(ab, { BackgroundColor3 = K.border }, 0.1):Play() end)
			ab.MouseLeave:Connect(function() tw(ab, { BackgroundColor3 = K.bg }, 0.1):Play() end)
			ab.MouseButton1Click:Connect(function()
				if opts.Callback then safeCall(opts.Callback) end
				tw(ab, { BackgroundColor3 = K.white, TextColor3 = K.black }, 0.08):Play()
				task.delay(0.16, function() tw(ab, { BackgroundColor3 = K.bg, TextColor3 = K.white }, 0.12):Play() end)
			end)
			return ab
		end

		function Tab:AddTextBox(opts)
			opts = opts or {}
			local r = makeRow(opts.Title or "Input", opts.Subtitle, opts.Icon)
			local tb = makeTextBox(r, opts.Placeholder, opts.Default)
			tb.frame.Position = UDim2.new(1, -ROW_PAD, 0.5, 0)
			tb.frame.AnchorPoint = Vector2.new(1, 0.5)
			tb.frame.ZIndex = 10
			if opts.Callback then tb.changed:Connect(function(t, enter) safeCall(opts.Callback, t, enter) end) end
			return {
				Set = function(_, t) tb.setText(nil, t) end,
				Get = function() return tb.getText() end,
				Changed = tb.changed,
			}
		end

		function Tab:AddColorPicker(opts)
			opts = opts or {}
			local r = makeRow(opts.Title or "Color", opts.Subtitle, opts.Icon)
			local cp = makeColorPicker(r, opts.Default or Color3.new(1, 1, 1), function()
				for _, closer in ipairs(allClosers) do pcall(closer) end
			end)
			cp.frame.Position = UDim2.new(1, -ROW_PAD, 0.5, 0)
			cp.frame.AnchorPoint = Vector2.new(1, 0.5)
			cp.frame.ZIndex = 10
			table.insert(allClosers, cp.close)
			if opts.Callback then cp.changed:Connect(function(c) safeCall(opts.Callback, c) end) end
			return {
				Set = function(_, c) cp.setValue(nil, c) end,
				Get = function() return cp.getValue() end,
				Changed = cp.changed,
			}
		end

		function Tab:AddKeybind(opts)
			opts = opts or {}
			local currentKey = opts.Default or Enum.KeyCode.Unknown
			local r = makeRow(opts.Title or "Keybind", opts.Subtitle, opts.Icon)
			local changedEvent = Instance.new("BindableEvent")
			local function keyLabel(k)
				if k == Enum.KeyCode.Unknown then return "None" end
				if k == Enum.UserInputType.MouseButton3 then return "Mouse3" end
				return k.Name
			end
			local keyBtn = btn(r, {
				text = keyLabel(currentKey), font = Enum.Font.GothamMedium, size = 12,
				colorKey = "bg", tcKey = "sub",
				sz = UDim2.new(0, 90, 0, 26),
				pos = UDim2.new(1, -ROW_PAD, 0.5, 0), anchor = Vector2.new(1, 0.5), z = 10,
			})
			changedEvent.Parent = keyBtn
			rnd(keyBtn, 6); brd(keyBtn, "border", 1)
			local listening = false
			keyBtn.MouseButton1Click:Connect(function()
				listening = true; keyBtn.Text = "..."
				tw(keyBtn, { BackgroundColor3 = K.border }, 0.1):Play()
			end)
			bind(UIS.InputBegan, function(inp)
				if listening then
					local middle = inp.UserInputType == Enum.UserInputType.MouseButton3
					if inp.KeyCode ~= Enum.KeyCode.Unknown or middle then
						if inp.KeyCode == Enum.KeyCode.Escape then currentKey = Enum.KeyCode.Unknown
						elseif middle then currentKey = Enum.UserInputType.MouseButton3
						else currentKey = inp.KeyCode end
						keyBtn.Text = keyLabel(currentKey)
						listening = false
						tw(keyBtn, { BackgroundColor3 = K.bg }, 0.1):Play()
						changedEvent:Fire(currentKey)
					end
				elseif inp.KeyCode == currentKey and currentKey ~= Enum.KeyCode.Unknown and not UIS:GetFocusedTextBox() then
					if opts.Callback then safeCall(opts.Callback) end
				end
			end)
			return {
				Set = function(_, k) currentKey = k; keyBtn.Text = keyLabel(k); changedEvent:Fire(k) end,
				Get = function() return currentKey end,
				Changed = changedEvent.Event,
			}
		end

		function Tab:AddLabel(text, iconName)
			rowCounter = rowCounter + 1
			local r = frame(scroll, { name = "LblRow", colorKey = "raised", size = UDim2.new(1, 0, 0, 30), z = 7 })
			r.LayoutOrder = rowCounter; rnd(r, 6)
			local textX = ROW_PAD
			if iconName and lucide and getLucide(iconName, 16) ~= "" then
				img(r, { img = getLucide(iconName, 16), colorKey = "sub",
					sz = UDim2.new(0, 16, 0, 16), pos = UDim2.new(0, ROW_PAD, 0.5, 0), anchor = Vector2.new(0, 0.5), z = 8 })
				textX = ROW_PAD + 24
			end
			local l = lbl(r, {
				text = text or "", font = Enum.Font.Gotham, size = 12, colorKey = "sub",
				sz = UDim2.new(1, -textX - ROW_PAD, 1, 0), pos = UDim2.new(0, textX, 0, 0), z = 8,
			})
			return {
				Set = function(_, t) l.Text = t end,
				Get = function() return l.Text end,
			}
		end

		function Tab:AddSeparator()
			rowCounter = rowCounter + 1
			local r = frame(scroll, { name = "Sep", trans = 1, size = UDim2.new(1, 0, 0, 10), z = 7 })
			r.LayoutOrder = rowCounter
		end

		return Tab
	end

	-- ============== notifications ==============
	local notifContainer = frame(sg, {
		name = "Notifs", trans = 1,
		size = UDim2.new(0, 280, 1, 0), pos = UDim2.new(1, -296, 0, 0), z = 50,
	})
	inst("UIListLayout", {
		FillDirection = Enum.FillDirection.Vertical,
		HorizontalAlignment = Enum.HorizontalAlignment.Right,
		VerticalAlignment = Enum.VerticalAlignment.Top,
		SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8),
	}, notifContainer)
	pad(notifContainer, 0, 0, 24, 0)
	local notifCount = 0

	function Window:Notify(opts)
		opts = opts or {}
		local duration = opts.Duration or 3
		local hasTitle = opts.Title and opts.Title ~= ""
		local hasText = opts.Text and opts.Text ~= ""
		if not hasTitle and not hasText then return end
		local NOTIF_H = (hasTitle and hasText) and 64 or 44
		notifCount = notifCount + 1

		local nf = inst("Frame", {
			Name = "NF_" .. notifCount, BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 0), ZIndex = 51, LayoutOrder = notifCount,
		}, notifContainer)

		local card = frame(nf, {
			name = "Card", colorKey = "bg",
			size = UDim2.new(1, 0, 0, NOTIF_H), z = 52, clip = true,
		})
		rnd(card, 10); brd(card, "borderHi", 1)
		frame(card, { name = "Accent", colorKey = "white", size = UDim2.new(0, 3, 1, 0), z = 54 })

		local txtX = 14
		if opts.Icon and lucide and getLucide(opts.Icon, 18) ~= "" then
			local iconBox = frame(card, {
				colorKey = "raised", size = UDim2.new(0, 30, 0, 30),
				pos = UDim2.new(0, 12, 0.5, 0), anchor = Vector2.new(0, 0.5), z = 54,
			})
			rnd(iconBox, 7)
			img(iconBox, {
				img = getLucide(opts.Icon, 18), colorKey = "white",
				sz = UDim2.new(0, 16, 0, 16), pos = UDim2.new(0.5, 0, 0.5, 0), anchor = Vector2.new(0.5, 0.5), z = 55,
			})
			txtX = 52
		end

		if hasTitle and hasText then
			lbl(card, {
				text = opts.Title, font = Enum.Font.GothamBold, size = 13, colorKey = "text",
				sz = UDim2.new(1, -txtX - 30, 0, 18), pos = UDim2.new(0, txtX, 0, 8), z = 53,
			})
			lbl(card, {
				text = opts.Text, font = Enum.Font.GothamMedium, size = 11, colorKey = "muted",
				sz = UDim2.new(1, -txtX - 30, 0, 28), pos = UDim2.new(0, txtX, 0, 28), z = 53, wrap = true,
				ya = Enum.TextYAlignment.Top,
			})
		else
			lbl(card, {
				text = hasTitle and opts.Title or opts.Text, font = Enum.Font.GothamBold, size = 13, colorKey = "text",
				sz = UDim2.new(1, -txtX - 30, 1, 0), pos = UDim2.new(0, txtX, 0, 0), z = 53, ya = Enum.TextYAlignment.Center,
			})
		end

		local xBtn = btn(card, {
			text = "x", font = Enum.Font.GothamBold, size = 14,
			colorKey = "bg", tcKey = "sub", trans = 1,
			sz = UDim2.new(0, 22, 0, 22), pos = UDim2.new(1, -26, 0, 4), z = 55,
		})
		xBtn.MouseEnter:Connect(function() tw(xBtn, { TextColor3 = K.text }, 0.08):Play() end)
		xBtn.MouseLeave:Connect(function() tw(xBtn, { TextColor3 = K.sub }, 0.08):Play() end)

		tw(nf, { Size = UDim2.new(1, 0, 0, NOTIF_H) }, 0.22):Play()
		local dismissed = false
		local function dismiss()
			if dismissed then return end
			dismissed = true
			tw(nf, { Size = UDim2.new(1, 0, 0, 0) }, 0.18):Play()
			task.delay(0.2, function() nf:Destroy() end)
		end
		xBtn.MouseButton1Click:Connect(dismiss)
		task.delay(duration, dismiss)
	end

	function Window:SetTheme(name) setTheme(name) end
	function Window:GetTheme() return activeThemeName end
	function Window:SetAccentColor(c) setAccentColor(c) end
	function Window:Minimize() doMinimize() end
	function Window:Restore() doRestore() end
	function Window:Toggle() if minimized then doRestore() else doMinimize() end end
	function Window:IsMinimized() return minimized end
	function Window:SetToggleKey(k) toggleKey = k end
	function Window:GetToggleKey() return toggleKey end
	function Window:Destroy()
		teardown()
		local s = Instance.new("UIScale"); s.Scale = 1; s.Parent = win
		tw(s, { Scale = 0 }, 0.25, Enum.EasingStyle.Back, Enum.EasingDirection.In):Play()
		task.delay(0.3, function() sg:Destroy() end)
	end

	return Window
end

return UnflowUI
