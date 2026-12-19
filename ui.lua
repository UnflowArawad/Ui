-- UILib: multi-skin Roblox UI library
-- Usage:
--   local UILib = loadstring(game:HttpGet("https://raw.githubusercontent.com/<user>/<repo>/main/UILib.lua"))()
--   local win = UILib:CreateWindow({ Title = "Exora", Subtitle = "internal" })
--   local tab = win:CreateTab({ Name = "Aimbot" })
--   local sub = tab:CreateSubTab({ Name = "General" })
--   local sec = sub:CreateSection({ Name = "Target acquisition" })
--   sec:AddToggle({ Name = "Target prediction", Default = false, Callback = function(v) end })
--   sec:AddSlider({ Name = "FOV", Min=0, Max=180, Default=72, Suffix=" deg", Callback=function(v) end })
--   sec:AddDropdown({ Name = "Priority", Options={"Low","High"}, Default="Low", Callback=function(v) end })
--   sec:AddColorPicker({ Name = "Color", Default = Color3.new(1,1,1), Callback=function(c) end })

local UILib = {}
UILib.Skins = {}
UILib.Version = "0.1.0"

function UILib:RegisterSkin(name, impl)
	assert(type(name) == "string" and type(impl) == "table", "RegisterSkin(name, impl)")
	assert(type(impl.CreateWindow) == "function", "skin must implement CreateWindow")
	self.Skins[name] = impl
end

function UILib:CreateWindow(opts)
	opts = opts or {}
	local skinName = opts.Skin or "Default"
	local skin = self.Skins[skinName]
	assert(skin, "UILib: unknown skin '" .. tostring(skinName) .. "'")
	return skin.CreateWindow(opts)
end

-- =====================================================================
-- shared helpers
-- =====================================================================
local UIS = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")

local function create(class, props)
	local o = Instance.new(class)
	if props then
		for k, v in pairs(props) do
			if k ~= "Parent" then o[k] = v end
		end
		if props.Parent then o.Parent = props.Parent end
	end
	return o
end

local function tween(obj, t, info)
	TweenService:Create(obj, TweenInfo.new(t, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), info):Play()
end

local function makeDraggable(root, handle)
	local dragging, startPos, startInput
	handle.InputBegan:Connect(function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			startPos = root.Position
			startInput = i.Position
			i.Changed:Connect(function()
				if i.UserInputState == Enum.UserInputState.End then dragging = false end
			end)
		end
	end)
	UIS.InputChanged:Connect(function(i)
		if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
			local d = i.Position - startInput
			root.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
		end
	end)
end

local function mountGui()
	local parent
	local ok = pcall(function()
		if gethui then parent = gethui() end
	end)
	if not parent then
		parent = game:GetService("CoreGui")
		if not parent then parent = game.Players.LocalPlayer:WaitForChild("PlayerGui") end
	end
	return parent
end

-- =====================================================================
-- DEFAULT skin (Exora-like dark)
-- =====================================================================
local Default = {}

function Default.CreateWindow(opts)
	local title    = opts.Title or "Window"
	local subtitle = opts.Subtitle or ""
	local accent   = opts.Accent or Color3.fromRGB(230, 90, 90)
	local size     = opts.Size or Vector2.new(720, 480)

	local bgDeep   = Color3.fromRGB(16, 16, 18)
	local bgPanel  = Color3.fromRGB(22, 22, 26)
	local bgRaised = Color3.fromRGB(28, 28, 33)
	local bgInput  = Color3.fromRGB(38, 38, 44)
	local txMain   = Color3.fromRGB(230, 230, 230)
	local txDim    = Color3.fromRGB(150, 150, 155)

	local gui = create("ScreenGui", {
		Name = "UILib_" .. title,
		Parent = mountGui(),
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		IgnoreGuiInset = true,
	})

	local root = create("Frame", {
		Parent = gui,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(size.X, size.Y),
		BackgroundColor3 = bgDeep,
		BorderSizePixel = 0,
	})
	create("UICorner", { Parent = root, CornerRadius = UDim.new(0, 10) })
	create("UIStroke", { Parent = root, Color = Color3.fromRGB(40, 40, 46), Thickness = 1, Transparency = 0.4 })

	-- title bar
	local bar = create("Frame", {
		Parent = root,
		Size = UDim2.new(1, 0, 0, 36),
		BackgroundTransparency = 1,
	})
	makeDraggable(root, bar)

	create("TextLabel", {
		Parent = bar,
		Position = UDim2.fromOffset(16, 0),
		Size = UDim2.new(0, 160, 1, 0),
		BackgroundTransparency = 1,
		Text = title,
		TextColor3 = txMain,
		Font = Enum.Font.GothamBold,
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	create("TextLabel", {
		Parent = bar,
		Position = UDim2.fromOffset(16 + (#title * 8) + 12, 0),
		Size = UDim2.new(0, 120, 1, 0),
		BackgroundTransparency = 1,
		Text = subtitle,
		TextColor3 = txDim,
		Font = Enum.Font.Gotham,
		TextSize = 11,
		TextXAlignment = Enum.TextXAlignment.Left,
	})

	-- close button
	local closeBtn = create("TextButton", {
		Parent = bar,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0.5, 0),
		Size = UDim2.fromOffset(18, 18),
		BackgroundColor3 = Color3.fromRGB(220, 70, 70),
		BorderSizePixel = 0,
		Text = "",
		AutoButtonColor = false,
	})
	create("UICorner", { Parent = closeBtn, CornerRadius = UDim.new(1, 0) })
	closeBtn.MouseButton1Click:Connect(function() gui:Destroy() end)

	-- left sidebar
	local sidebar = create("Frame", {
		Parent = root,
		Position = UDim2.fromOffset(8, 44),
		Size = UDim2.new(0, 100, 1, -52),
		BackgroundColor3 = bgPanel,
		BorderSizePixel = 0,
	})
	create("UICorner", { Parent = sidebar, CornerRadius = UDim.new(0, 8) })
	create("UIPadding", { Parent = sidebar, PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8) })
	create("UIListLayout", {
		Parent = sidebar,
		Padding = UDim.new(0, 4),
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
	})

	-- content area (holds pages)
	local content = create("Frame", {
		Parent = root,
		Position = UDim2.fromOffset(116, 44),
		Size = UDim2.new(1, -124, 1, -52),
		BackgroundColor3 = bgPanel,
		BorderSizePixel = 0,
	})
	create("UICorner", { Parent = content, CornerRadius = UDim.new(0, 8) })

	local win = {
		_gui = gui,
		_root = root,
		_sidebar = sidebar,
		_content = content,
		_tabs = {},
		_accent = accent,
	}

	local function setActiveTab(tab)
		for _, t in ipairs(win._tabs) do
			t._page.Visible = (t == tab)
			tween(t._button, 0.15, { BackgroundColor3 = (t == tab) and bgRaised or bgPanel })
			t._accentBar.Visible = (t == tab)
		end
	end

	function win:CreateTab(topts)
		topts = topts or {}
		local name = topts.Name or "Tab"
		local icon = topts.Icon

		local btn = create("TextButton", {
			Parent = sidebar,
			Size = UDim2.new(1, -12, 0, 50),
			BackgroundColor3 = bgPanel,
			BorderSizePixel = 0,
			Text = "",
			AutoButtonColor = false,
		})
		create("UICorner", { Parent = btn, CornerRadius = UDim.new(0, 6) })

		local accentBar = create("Frame", {
			Parent = btn,
			Size = UDim2.new(0, 2, 0, 18),
			Position = UDim2.new(0, 2, 0.5, -9),
			BackgroundColor3 = accent,
			BorderSizePixel = 0,
			Visible = false,
		})
		create("UICorner", { Parent = accentBar, CornerRadius = UDim.new(1, 0) })

		if icon then
			create("ImageLabel", {
				Parent = btn,
				Size = UDim2.fromOffset(20, 20),
				Position = UDim2.new(0.5, -10, 0, 8),
				BackgroundTransparency = 1,
				Image = icon,
				ImageColor3 = txMain,
			})
		end

		create("TextLabel", {
			Parent = btn,
			Size = UDim2.new(1, 0, 0, 14),
			Position = UDim2.new(0, 0, 1, -18),
			BackgroundTransparency = 1,
			Text = name,
			TextColor3 = txMain,
			Font = Enum.Font.Gotham,
			TextSize = 11,
		})

		local page = create("Frame", {
			Parent = content,
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Visible = false,
		})

		-- right sub-tab strip
		local subStrip = create("Frame", {
			Parent = page,
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -4, 0, 4),
			Size = UDim2.new(0, 80, 1, -8),
			BackgroundTransparency = 1,
			Visible = false,
		})
		create("UIListLayout", {
			Parent = subStrip,
			Padding = UDim.new(0, 6),
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
		})

		-- sub-tab pages container (fills area left of strip)
		local subPages = create("Frame", {
			Parent = page,
			Position = UDim2.fromOffset(4, 4),
			Size = UDim2.new(1, -8, 1, -8),
			BackgroundTransparency = 1,
		})

		local tab = {
			_page = page,
			_button = btn,
			_accentBar = accentBar,
			_subs = {},
			_subStrip = subStrip,
			_subPages = subPages,
		}

		local function setActiveSub(sub)
			for _, s in ipairs(tab._subs) do
				s._frame.Visible = (s == sub)
				if s._tabButton then
					tween(s._tabButton, 0.15, { BackgroundColor3 = (s == sub) and bgRaised or bgPanel })
				end
			end
		end

		function tab:CreateSubTab(sopts)
			sopts = sopts or {}
			local subName = sopts.Name or "Section"

			local frame = create("Frame", {
				Parent = subPages,
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
				Visible = false,
			})

			-- two scrolling columns inside sub-page
			local function col(xScale, xOff)
				local c = create("ScrollingFrame", {
					Parent = frame,
					Position = UDim2.new(xScale, xOff, 0, 0),
					Size = UDim2.new(0.5, -6, 1, 0),
					BackgroundTransparency = 1,
					BorderSizePixel = 0,
					ScrollBarThickness = 2,
					ScrollBarImageColor3 = accent,
					CanvasSize = UDim2.new(),
					AutomaticCanvasSize = Enum.AutomaticSize.Y,
					ScrollingDirection = Enum.ScrollingDirection.Y,
				})
				create("UIListLayout", { Parent = c, Padding = UDim.new(0, 10) })
				create("UIPadding", { Parent = c, PaddingRight = UDim.new(0, 6) })
				return c
			end
			local leftCol  = col(0, 0)
			local rightCol = col(0.5, 6)

			local sub = {
				_frame = frame,
				_leftCol = leftCol,
				_rightCol = rightCol,
				_colFlip = 0,
			}

			-- tab button on right strip
			local subBtn = create("TextButton", {
				Parent = subStrip,
				Size = UDim2.new(1, 0, 0, 36),
				BackgroundColor3 = bgPanel,
				BorderSizePixel = 0,
				Text = subName,
				TextColor3 = txMain,
				Font = Enum.Font.Gotham,
				TextSize = 11,
				AutoButtonColor = false,
			})
			create("UICorner", { Parent = subBtn, CornerRadius = UDim.new(0, 6) })
			create("Frame", {
				Parent = subBtn,
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.new(0.5, 0, 1, -6),
				Size = UDim2.fromOffset(16, 2),
				BackgroundColor3 = accent,
				BorderSizePixel = 0,
			})
			sub._tabButton = subBtn
			subBtn.MouseButton1Click:Connect(function() setActiveSub(sub) end)

			function sub:CreateSection(secOpts)
				secOpts = secOpts or {}
				local secName = secOpts.Name or "Section"
				local parentCol
				if secOpts.Column == "left" then parentCol = leftCol
				elseif secOpts.Column == "right" then parentCol = rightCol
				else
					parentCol = (sub._colFlip % 2 == 0) and leftCol or rightCol
					sub._colFlip = sub._colFlip + 1
				end

				local sec = create("Frame", {
					Parent = parentCol,
					Size = UDim2.new(1, 0, 0, 0),
					AutomaticSize = Enum.AutomaticSize.Y,
					BackgroundColor3 = bgRaised,
					BorderSizePixel = 0,
				})
				create("UICorner", { Parent = sec, CornerRadius = UDim.new(0, 8) })
				create("UIPadding", {
					Parent = sec,
					PaddingTop = UDim.new(0, 10),
					PaddingBottom = UDim.new(0, 12),
					PaddingLeft = UDim.new(0, 12),
					PaddingRight = UDim.new(0, 12),
				})
				create("UIListLayout", { Parent = sec, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder })

				create("TextLabel", {
					Parent = sec,
					Size = UDim2.new(1, 0, 0, 16),
					BackgroundTransparency = 1,
					Text = secName,
					TextColor3 = txMain,
					Font = Enum.Font.GothamBold,
					TextSize = 12,
					TextXAlignment = Enum.TextXAlignment.Left,
				})

				local section = { _frame = sec }

				function section:AddToggle(o)
					o = o or {}
					local nm = o.Name or "Toggle"
					local state = o.Default == true
					local cb = o.Callback or function() end

					local row = create("Frame", {
						Parent = sec,
						Size = UDim2.new(1, 0, 0, 22),
						BackgroundTransparency = 1,
					})
					local box = create("TextButton", {
						Parent = row,
						Size = UDim2.fromOffset(16, 16),
						Position = UDim2.new(0, 0, 0.5, -8),
						BackgroundColor3 = bgInput,
						BorderSizePixel = 0,
						Text = "",
						AutoButtonColor = false,
					})
					create("UICorner", { Parent = box, CornerRadius = UDim.new(0, 4) })
					create("TextLabel", {
						Parent = row,
						Position = UDim2.fromOffset(26, 0),
						Size = UDim2.new(1, -26, 1, 0),
						BackgroundTransparency = 1,
						Text = nm,
						TextColor3 = txMain,
						Font = Enum.Font.Gotham,
						TextSize = 12,
						TextXAlignment = Enum.TextXAlignment.Left,
					})

					local function render()
						tween(box, 0.12, { BackgroundColor3 = state and accent or bgInput })
					end
					box.MouseButton1Click:Connect(function()
						state = not state
						render()
						cb(state)
					end)
					render()
					if state then cb(true) end

					return {
						Set = function(_, v) state = v and true or false; render(); cb(state) end,
						Get = function() return state end,
					}
				end

				function section:AddSlider(o)
					o = o or {}
					local nm = o.Name or "Slider"
					local min = o.Min or 0
					local max = o.Max or 100
					local default = math.clamp(o.Default or min, min, max)
					local suffix = o.Suffix or ""
					local decimals = o.Decimals or 0
					local cb = o.Callback or function() end

					local row = create("Frame", {
						Parent = sec,
						Size = UDim2.new(1, 0, 0, 34),
						BackgroundTransparency = 1,
					})
					local lbl = create("TextLabel", {
						Parent = row,
						Size = UDim2.new(1, -80, 0, 14),
						BackgroundTransparency = 1,
						Text = nm,
						TextColor3 = txMain,
						Font = Enum.Font.Gotham,
						TextSize = 12,
						TextXAlignment = Enum.TextXAlignment.Left,
					})
					local val = create("TextLabel", {
						Parent = row,
						AnchorPoint = Vector2.new(1, 0),
						Position = UDim2.new(1, 0, 0, 0),
						Size = UDim2.new(0, 80, 0, 14),
						BackgroundTransparency = 1,
						Text = tostring(default) .. suffix,
						TextColor3 = txDim,
						Font = Enum.Font.Gotham,
						TextSize = 12,
						TextXAlignment = Enum.TextXAlignment.Right,
					})
					local track = create("Frame", {
						Parent = row,
						Position = UDim2.new(0, 0, 0, 22),
						Size = UDim2.new(1, 0, 0, 4),
						BackgroundColor3 = bgInput,
						BorderSizePixel = 0,
					})
					create("UICorner", { Parent = track, CornerRadius = UDim.new(1, 0) })
					local fill = create("Frame", {
						Parent = track,
						Size = UDim2.fromScale((default - min) / (max - min), 1),
						BackgroundColor3 = accent,
						BorderSizePixel = 0,
					})
					create("UICorner", { Parent = fill, CornerRadius = UDim.new(1, 0) })
					local knob = create("Frame", {
						Parent = track,
						AnchorPoint = Vector2.new(0.5, 0.5),
						Position = UDim2.new((default - min) / (max - min), 0, 0.5, 0),
						Size = UDim2.fromOffset(12, 12),
						BackgroundColor3 = Color3.fromRGB(255, 255, 255),
						BorderSizePixel = 0,
					})
					create("UICorner", { Parent = knob, CornerRadius = UDim.new(1, 0) })

					local dragging = false
					local function update(x)
						local rel = math.clamp((x - track.AbsolutePosition.X) / track.AbsoluteSize.X, 0, 1)
						local raw = min + (max - min) * rel
						local mult = 10 ^ decimals
						local v = math.floor(raw * mult + 0.5) / mult
						fill.Size = UDim2.fromScale(rel, 1)
						knob.Position = UDim2.new(rel, 0, 0.5, 0)
						val.Text = tostring(v) .. suffix
						cb(v)
					end
					track.InputBegan:Connect(function(i)
						if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
							dragging = true
							update(i.Position.X)
						end
					end)
					UIS.InputChanged:Connect(function(i)
						if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
							update(i.Position.X)
						end
					end)
					UIS.InputEnded:Connect(function(i)
						if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
							dragging = false
						end
					end)
				end

				function section:AddDropdown(o)
					o = o or {}
					local nm = o.Name or "Dropdown"
					local options = o.Options or {}
					local current = o.Default or options[1] or ""
					local cb = o.Callback or function() end

					local wrap = create("Frame", {
						Parent = sec,
						Size = UDim2.new(1, 0, 0, 44),
						BackgroundTransparency = 1,
					})
					create("TextLabel", {
						Parent = wrap,
						Size = UDim2.new(1, 0, 0, 14),
						BackgroundTransparency = 1,
						Text = nm,
						TextColor3 = txMain,
						Font = Enum.Font.Gotham,
						TextSize = 12,
						TextXAlignment = Enum.TextXAlignment.Left,
					})
					local btn = create("TextButton", {
						Parent = wrap,
						Position = UDim2.fromOffset(0, 18),
						Size = UDim2.new(1, 0, 0, 24),
						BackgroundColor3 = bgInput,
						BorderSizePixel = 0,
						Text = "  " .. current,
						TextColor3 = txMain,
						Font = Enum.Font.Gotham,
						TextSize = 12,
						TextXAlignment = Enum.TextXAlignment.Left,
						AutoButtonColor = false,
					})
					create("UICorner", { Parent = btn, CornerRadius = UDim.new(0, 6) })
					create("TextLabel", {
						Parent = btn,
						AnchorPoint = Vector2.new(1, 0.5),
						Position = UDim2.new(1, -8, 0.5, 0),
						Size = UDim2.fromOffset(12, 12),
						BackgroundTransparency = 1,
						Text = "v",
						TextColor3 = txDim,
						Font = Enum.Font.GothamBold,
						TextSize = 11,
					})

					local popup = create("Frame", {
						Parent = gui,
						BackgroundColor3 = bgRaised,
						BorderSizePixel = 0,
						Visible = false,
						ZIndex = 50,
					})
					create("UICorner", { Parent = popup, CornerRadius = UDim.new(0, 6) })
					create("UIStroke", { Parent = popup, Color = Color3.fromRGB(50, 50, 56), Transparency = 0.4 })
					local popList = create("UIListLayout", { Parent = popup })

					local function rebuild()
						for _, c in ipairs(popup:GetChildren()) do
							if c:IsA("TextButton") then c:Destroy() end
						end
						for _, opt in ipairs(options) do
							local optBtn = create("TextButton", {
								Parent = popup,
								Size = UDim2.new(1, 0, 0, 24),
								BackgroundColor3 = bgRaised,
								BorderSizePixel = 0,
								Text = "  " .. opt,
								TextColor3 = txMain,
								Font = Enum.Font.Gotham,
								TextSize = 12,
								TextXAlignment = Enum.TextXAlignment.Left,
								ZIndex = 51,
								AutoButtonColor = false,
							})
							optBtn.MouseEnter:Connect(function() optBtn.BackgroundColor3 = bgInput end)
							optBtn.MouseLeave:Connect(function() optBtn.BackgroundColor3 = bgRaised end)
							optBtn.MouseButton1Click:Connect(function()
								current = opt
								btn.Text = "  " .. current
								popup.Visible = false
								cb(current)
							end)
						end
						popup.Size = UDim2.fromOffset(0, #options * 24)
					end
					rebuild()

					btn.MouseButton1Click:Connect(function()
						popup.Visible = not popup.Visible
						if popup.Visible then
							local ap = btn.AbsolutePosition
							local sz = btn.AbsoluteSize
							popup.Size = UDim2.fromOffset(sz.X, #options * 24)
							popup.Position = UDim2.fromOffset(ap.X, ap.Y + sz.Y + 2)
						end
					end)

					return {
						Set = function(_, v) current = v; btn.Text = "  " .. v; cb(v) end,
						Get = function() return current end,
						SetOptions = function(_, newOpts) options = newOpts; rebuild() end,
					}
				end

				function section:AddColorPicker(o)
					o = o or {}
					local nm = o.Name or "Color"
					local color = o.Default or Color3.fromRGB(255, 255, 255)
					local cb = o.Callback or function() end

					local row = create("Frame", {
						Parent = sec,
						Size = UDim2.new(1, 0, 0, 22),
						BackgroundTransparency = 1,
					})
					local swatch = create("TextButton", {
						Parent = row,
						Size = UDim2.fromOffset(16, 16),
						Position = UDim2.new(0, 0, 0.5, -8),
						BackgroundColor3 = color,
						BorderSizePixel = 0,
						Text = "",
						AutoButtonColor = false,
					})
					create("UICorner", { Parent = swatch, CornerRadius = UDim.new(0, 4) })
					create("TextLabel", {
						Parent = row,
						Position = UDim2.fromOffset(26, 0),
						Size = UDim2.new(1, -26, 1, 0),
						BackgroundTransparency = 1,
						Text = nm,
						TextColor3 = txMain,
						Font = Enum.Font.Gotham,
						TextSize = 12,
						TextXAlignment = Enum.TextXAlignment.Left,
					})

					-- popup: hue bar + sat/val square + hex label
					local pop = create("Frame", {
						Parent = gui,
						Size = UDim2.fromOffset(180, 200),
						BackgroundColor3 = bgRaised,
						BorderSizePixel = 0,
						Visible = false,
						ZIndex = 50,
					})
					create("UICorner", { Parent = pop, CornerRadius = UDim.new(0, 8) })
					create("UIStroke", { Parent = pop, Color = Color3.fromRGB(50, 50, 56), Transparency = 0.4 })
					create("UIPadding", {
						Parent = pop,
						PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8),
						PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8),
					})

					local h, s, v = Color3.toHSV(color)

					local svBox = create("ImageLabel", {
						Parent = pop,
						Size = UDim2.new(1, 0, 0, 120),
						BackgroundColor3 = Color3.fromHSV(h, 1, 1),
						BorderSizePixel = 0,
						Image = "rbxassetid://4155801252", -- sat/val gradient (white->black overlay via UIGradient)
						ZIndex = 51,
					})
					-- fallback gradient via two overlays if image missing
					local satOverlay = create("Frame", {
						Parent = svBox,
						Size = UDim2.fromScale(1, 1),
						BackgroundColor3 = Color3.new(1, 1, 1),
						BorderSizePixel = 0,
						ZIndex = 52,
					})
					create("UIGradient", {
						Parent = satOverlay,
						Color = ColorSequence.new({
							ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
							ColorSequenceKeypoint.new(1, Color3.new(1, 1, 1)),
						}),
						Transparency = NumberSequence.new({
							NumberSequenceKeypoint.new(0, 0),
							NumberSequenceKeypoint.new(1, 1),
						}),
					})
					local valOverlay = create("Frame", {
						Parent = svBox,
						Size = UDim2.fromScale(1, 1),
						BackgroundColor3 = Color3.new(0, 0, 0),
						BorderSizePixel = 0,
						ZIndex = 53,
					})
					create("UIGradient", {
						Parent = valOverlay,
						Rotation = 90,
						Transparency = NumberSequence.new({
							NumberSequenceKeypoint.new(0, 1),
							NumberSequenceKeypoint.new(1, 0),
						}),
					})
					local svCursor = create("Frame", {
						Parent = svBox,
						Size = UDim2.fromOffset(8, 8),
						AnchorPoint = Vector2.new(0.5, 0.5),
						Position = UDim2.fromScale(s, 1 - v),
						BackgroundTransparency = 1,
						BorderSizePixel = 0,
						ZIndex = 54,
					})
					create("UIStroke", { Parent = svCursor, Color = Color3.new(1, 1, 1), Thickness = 2 })
					create("UICorner", { Parent = svCursor, CornerRadius = UDim.new(1, 0) })

					local hueBar = create("Frame", {
						Parent = pop,
						Position = UDim2.new(0, 0, 0, 128),
						Size = UDim2.new(1, 0, 0, 12),
						BorderSizePixel = 0,
						BackgroundColor3 = Color3.new(1, 1, 1),
						ZIndex = 51,
					})
					create("UICorner", { Parent = hueBar, CornerRadius = UDim.new(1, 0) })
					create("UIGradient", {
						Parent = hueBar,
						Color = ColorSequence.new({
							ColorSequenceKeypoint.new(0, Color3.fromHSV(0, 1, 1)),
							ColorSequenceKeypoint.new(0.17, Color3.fromHSV(0.17, 1, 1)),
							ColorSequenceKeypoint.new(0.33, Color3.fromHSV(0.33, 1, 1)),
							ColorSequenceKeypoint.new(0.5, Color3.fromHSV(0.5, 1, 1)),
							ColorSequenceKeypoint.new(0.67, Color3.fromHSV(0.67, 1, 1)),
							ColorSequenceKeypoint.new(0.83, Color3.fromHSV(0.83, 1, 1)),
							ColorSequenceKeypoint.new(1, Color3.fromHSV(1, 1, 1)),
						}),
					})
					local hueCursor = create("Frame", {
						Parent = hueBar,
						Size = UDim2.fromOffset(4, 16),
						AnchorPoint = Vector2.new(0.5, 0.5),
						Position = UDim2.fromScale(h, 0.5),
						BackgroundColor3 = Color3.new(1, 1, 1),
						BorderSizePixel = 0,
						ZIndex = 52,
					})
					create("UICorner", { Parent = hueCursor, CornerRadius = UDim.new(0, 2) })

					local hexLbl = create("TextLabel", {
						Parent = pop,
						Position = UDim2.new(0, 0, 1, -24),
						Size = UDim2.new(1, 0, 0, 20),
						BackgroundTransparency = 1,
						Text = string.format("%02X%02X%02X", math.floor(color.R * 255), math.floor(color.G * 255), math.floor(color.B * 255)),
						TextColor3 = txMain,
						Font = Enum.Font.Code,
						TextSize = 12,
						ZIndex = 51,
					})

					local function refresh()
						local c = Color3.fromHSV(h, s, v)
						color = c
						swatch.BackgroundColor3 = c
						svBox.BackgroundColor3 = Color3.fromHSV(h, 1, 1)
						svCursor.Position = UDim2.fromScale(s, 1 - v)
						hueCursor.Position = UDim2.fromScale(h, 0.5)
						hexLbl.Text = string.format("%02X%02X%02X", math.floor(c.R * 255), math.floor(c.G * 255), math.floor(c.B * 255))
						cb(c)
					end

					local svDrag, hueDrag = false, false
					svBox.InputBegan:Connect(function(i)
						if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
							svDrag = true
						end
					end)
					hueBar.InputBegan:Connect(function(i)
						if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
							hueDrag = true
						end
					end)
					UIS.InputEnded:Connect(function(i)
						if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
							svDrag, hueDrag = false, false
						end
					end)
					UIS.InputChanged:Connect(function(i)
						if i.UserInputType ~= Enum.UserInputType.MouseMovement and i.UserInputType ~= Enum.UserInputType.Touch then return end
						if svDrag then
							local ap, sz = svBox.AbsolutePosition, svBox.AbsoluteSize
							s = math.clamp((i.Position.X - ap.X) / sz.X, 0, 1)
							v = 1 - math.clamp((i.Position.Y - ap.Y) / sz.Y, 0, 1)
							refresh()
						elseif hueDrag then
							local ap, sz = hueBar.AbsolutePosition, hueBar.AbsoluteSize
							h = math.clamp((i.Position.X - ap.X) / sz.X, 0, 1)
							refresh()
						end
					end)

					swatch.MouseButton1Click:Connect(function()
						pop.Visible = not pop.Visible
						if pop.Visible then
							local ap, sz = swatch.AbsolutePosition, swatch.AbsoluteSize
							pop.Position = UDim2.fromOffset(ap.X + sz.X + 6, ap.Y - 8)
						end
					end)

					return {
						Set = function(_, c) color = c; h, s, v = Color3.toHSV(c); refresh() end,
						Get = function() return color end,
					}
				end

				function section:AddButton(o)
					o = o or {}
					local nm = o.Name or "Button"
					local cb = o.Callback or function() end
					local btn = create("TextButton", {
						Parent = sec,
						Size = UDim2.new(1, 0, 0, 26),
						BackgroundColor3 = bgInput,
						BorderSizePixel = 0,
						Text = nm,
						TextColor3 = txMain,
						Font = Enum.Font.Gotham,
						TextSize = 12,
						AutoButtonColor = false,
					})
					create("UICorner", { Parent = btn, CornerRadius = UDim.new(0, 6) })
					btn.MouseEnter:Connect(function() tween(btn, 0.1, { BackgroundColor3 = bgRaised }) end)
					btn.MouseLeave:Connect(function() tween(btn, 0.1, { BackgroundColor3 = bgInput }) end)
					btn.MouseButton1Click:Connect(cb)
				end

				function section:AddLabel(text)
					create("TextLabel", {
						Parent = sec,
						Size = UDim2.new(1, 0, 0, 16),
						BackgroundTransparency = 1,
						Text = text or "",
						TextColor3 = txDim,
						Font = Enum.Font.Gotham,
						TextSize = 11,
						TextXAlignment = Enum.TextXAlignment.Left,
						TextWrapped = true,
					})
				end

				return section
			end

			table.insert(tab._subs, sub)
			subStrip.Visible = (#tab._subs > 1)
			if #tab._subs > 1 then
				subPages.Size = UDim2.new(1, -96, 1, -8)
			end
			if #tab._subs == 1 then setActiveSub(sub) end
			return sub
		end

		btn.MouseButton1Click:Connect(function() setActiveTab(tab) end)
		table.insert(win._tabs, tab)
		if #win._tabs == 1 then setActiveTab(tab) end
		return tab
	end

	function win:SetAccent(c)
		win._accent = c
		-- (individual control recolor left as an exercise; accent is captured by closures)
	end

	function win:Destroy() gui:Destroy() end

	return win
end

UILib:RegisterSkin("Default", Default)

return UILib
