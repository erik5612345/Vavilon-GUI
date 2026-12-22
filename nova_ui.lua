local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local Nova = {}
local Window = {}
local Tab = {}
local Card = {}

Window.__index = Window
Tab.__index = Tab
Card.__index = Card

local DESIGN_WIDTH = 820
local DESIGN_HEIGHT = 600
local SIDEBAR_WIDTH = 196
local HEADER_HEIGHT = 66
local PAGE_WIDTH = 590
local PAGE_HEIGHT = 512
local CONTENT_WIDTH = 580
local COLUMN_WIDTH = 283
local COLUMN_GAP = 14
local CARD_PADDING_X = 18
local CARD_PADDING_Y = 16
local CARD_SPACING = 10
local CARD_TITLE_HEIGHT = 17

local C = {
	bg = Color3.fromRGB(12, 13, 18),
	sidebar = Color3.fromRGB(16, 17, 25),
	card = Color3.fromRGB(22, 24, 38),
	frame = Color3.fromRGB(28, 30, 46),
	track = Color3.fromRGB(42, 45, 66),
	border = Color3.fromRGB(37, 40, 58),
	text = Color3.fromRGB(233, 235, 245),
	dim = Color3.fromRGB(141, 146, 174),
	white = Color3.new(1, 1, 1),
	red = Color3.fromRGB(244, 63, 94),
	green = Color3.fromRGB(52, 211, 153),
	popup = Color3.fromRGB(20, 21, 31),
	frameHover = Color3.fromRGB(35, 38, 56),
	frameActive = Color3.fromRGB(42, 45, 67),
	buttonHover = Color3.fromRGB(41, 44, 66),
	scrollHover = Color3.fromRGB(58, 62, 90),
	toast = Color3.fromRGB(26, 28, 43),
	dangerFill = Color3.fromRGB(36, 21, 28),
	dangerFillHover = Color3.fromRGB(58, 24, 35),
	dangerBorder = Color3.fromRGB(74, 34, 48),
	dangerText = Color3.fromRGB(245, 154, 170),
	dangerTextHover = Color3.fromRGB(255, 180, 193),
	knobOff = Color3.fromRGB(185, 189, 211),
}

local ACCENTS = {
	Violet = Color3.fromRGB(124, 92, 255),
	Ocean = Color3.fromRGB(56, 189, 248),
	Mint = Color3.fromRGB(52, 211, 153),
	Sakura = Color3.fromRGB(244, 114, 182),
	Amber = Color3.fromRGB(251, 191, 36),
	Coral = Color3.fromRGB(251, 113, 133),
	Lime = Color3.fromRGB(163, 230, 53),
	Cyber = Color3.fromRGB(34, 211, 238),
}

local ACCENT_ORDER = { "Violet", "Ocean", "Mint", "Sakura", "Amber", "Coral", "Lime", "Cyber" }
local FONT_REGULAR = Enum.Font.Gotham
local FONT_BOLD = Enum.Font.GothamBold

local function clamp(value, minimum, maximum)
	if value < minimum then
		return minimum
	elseif value > maximum then
		return maximum
	end
	return value
end

local function colorEquals(a, b)
	return math.abs(a.R - b.R) < 0.001 and math.abs(a.G - b.G) < 0.001 and math.abs(a.B - b.B) < 0.001
end

local function resolveAccent(value)
	if typeof(value) == "Color3" then
		return value
	end
	if type(value) == "string" then
		if ACCENTS[value] then
			return ACCENTS[value]
		end
		for name, color in pairs(ACCENTS) do
			if string.lower(name) == string.lower(value) then
				return color
			end
		end
	end
	error("Nova: invalid accent color", 2)
end

local function addCorner(parent, radius)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = parent
	return corner
end

local function addCircleCorner(parent)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = parent
	return corner
end

local function addStroke(parent, color, thickness, transparency)
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = thickness or 1
	stroke.Transparency = transparency or 0
	stroke.Parent = parent
	return stroke
end

local function makeFrame(parent, name, size, position, color, transparency, radius, borderColor, borderThickness)
	local object = Instance.new("Frame")
	object.Name = name
	object.Size = size
	object.Position = position
	object.BackgroundColor3 = color or C.white
	object.BackgroundTransparency = transparency or 0
	object.BorderSizePixel = 0
	object.Parent = parent
	if radius then
		addCorner(object, radius)
	end
	if borderColor then
		addStroke(object, borderColor, borderThickness or 1, 0)
	end
	return object
end

local function makeLabel(parent, name, text, size, position, textSize, color, font, xAlignment)
	local object = Instance.new("TextLabel")
	object.Name = name
	object.Text = text or ""
	object.Size = size
	object.Position = position
	object.BackgroundTransparency = 1
	object.BorderSizePixel = 0
	object.TextColor3 = color or C.text
	object.TextTransparency = 0
	object.TextSize = textSize or 16
	object.Font = font or FONT_REGULAR
	object.TextXAlignment = xAlignment or Enum.TextXAlignment.Left
	object.TextYAlignment = Enum.TextYAlignment.Center
	object.TextWrapped = false
	object.Active = false
	object.Parent = parent
	return object
end

local function makeTextButton(parent, name, size, position, text)
	local object = Instance.new("TextButton")
	object.Name = name
	object.Text = text or ""
	object.Size = size
	object.Position = position
	object.BackgroundColor3 = C.white
	object.BackgroundTransparency = 1
	object.BorderSizePixel = 0
	object.TextColor3 = C.text
	object.TextTransparency = 0
	object.TextSize = 16
	object.Font = FONT_REGULAR
	object.TextXAlignment = Enum.TextXAlignment.Center
	object.TextYAlignment = Enum.TextYAlignment.Center
	object.AutoButtonColor = false
	object.Active = true
	object.Parent = parent
	return object
end

local function tweenTo(object, goals, duration)
	return TweenService:Create(
		object,
		TweenInfo.new(duration or 0.2, Enum.EasingStyle.Cubic, Enum.EasingDirection.Out),
		goals
	)
end

local function cancelTween(tween)
	if tween then
		pcall(function()
			tween:Cancel()
		end)
	end
end

local function formatValue(value, format)
	if type(format) == "function" then
		return tostring(format(value))
	end
	if type(format) == "string" then
		local ok, result = pcall(string.format, format, value)
		if ok then
			return result
		end
	end
	return tostring(math.floor(value + 0.5))
end

local function keyName(key)
	if key == nil then
		return "None"
	end
	if type(key) == "string" then
		return key
	end
	local name = tostring(key)
	local shortName = name:match("([^.]+)$") or name
	if shortName == "MouseLeftButton" or shortName == "LeftMouseButton" then
		return "Mouse 1"
	elseif shortName == "MouseRightButton" or shortName == "RightMouseButton" then
		return "Mouse 2"
	elseif shortName == "MouseMiddleButton" or shortName == "MiddleMouseButton" then
		return "Mouse 3"
	end
	return shortName
end

local function buildStatTile(parent, window, x, width, value, label, icon)
	local tile = makeFrame(
		parent,
		"StatTile",
		UDim2.fromOffset(width, 56),
		UDim2.fromOffset(x, 0),
		C.frame,
		0.15,
		10,
		C.border,
		1
	)
	local iconBackground = makeFrame(
		tile,
		"IconBackground",
		UDim2.fromOffset(34, 34),
		UDim2.fromOffset(11, 11),
		window.Accent,
		0.84
	)
	addCircleCorner(iconBackground)
	local iconLabel = makeLabel(tile, "Icon", icon or "•", UDim2.fromOffset(34, 34), UDim2.fromOffset(11, 11), 14, window.Accent, FONT_BOLD, Enum.TextXAlignment.Center)
	local valueLabel = makeLabel(tile, "Value", tostring(value or ""), UDim2.fromOffset(math.max(1, width - 66), 24), UDim2.fromOffset(56, 7), 20, C.text, FONT_BOLD)
	makeLabel(tile, "Label", tostring(label or ""), UDim2.fromOffset(math.max(1, width - 66), 16), UDim2.fromOffset(56, 31), 13, C.dim)
	window:_registerAccent(function(accent)
		iconBackground.BackgroundColor3 = accent
		iconLabel.TextColor3 = accent
	end)
	return {
		Frame = tile,
		ValueLabel = valueLabel,
		SetValue = function(self, newValue)
			self.ValueLabel.Text = tostring(newValue)
		end,
	}
end

function Window:_own(connection)
	table.insert(self._connections, connection)
	return connection
end

function Window:_registerAccent(callback)
	table.insert(self._accentListeners, callback)
	callback(self.Accent)
end

function Window:SetAccent(accent)
	local color = resolveAccent(accent)
	cancelTween(self._accentTween)
	self._accentTween = tweenTo(self._accentDriver, { BackgroundColor3 = color }, 0.25)
	self._accentTween:Play()
	return color
end

function Window:GetAccent()
	return self.Accent
end

function Window:SelectTab(tab, instant)
	if type(tab) == "number" then
		tab = self.Tabs[tab]
	end
	if not tab then
		return
	end
	self.CurrentTab = tab
	local y = 96 + (tab.Index - 1) * 46
	for _, item in ipairs(self.Tabs) do
		item.Selected = item == tab
		item.Page.Visible = item.Selected
		item:Refresh()
	end
	self.HeaderTitle.Text = tab.Title or tab.Name
	self.HeaderSubtitle.Text = tab.Subtitle or ""
	cancelTween(self._pillTween)
	cancelTween(self._stripeTween)
	if instant then
		self.ActivePill.Position = UDim2.fromOffset(12, y)
		self.ActiveStripe.Position = UDim2.fromOffset(12, y + 11)
	else
		self._pillTween = tweenTo(self.ActivePill, { Position = UDim2.fromOffset(12, y) }, 0.22)
		self._stripeTween = tweenTo(self.ActiveStripe, { Position = UDim2.fromOffset(12, y + 11) }, 0.22)
		self._pillTween:Play()
		self._stripeTween:Play()
	end
end

function Window:ToggleMinimize()
	if self._closed then
		return
	end
	self._minimized = not self._minimized
	self.Sidebar.Visible = not self._minimized
	self.Workspace.Visible = not self._minimized
	self.MinimizeButton.Text = self._minimized and "□" or "−"
	local height = self._minimized and HEADER_HEIGHT or DESIGN_HEIGHT
	local tween = tweenTo(self.Frame, { Size = UDim2.fromOffset(DESIGN_WIDTH, height) }, 0.22)
	tween:Play()
end

function Window:Toast(text, color)
	if self._closed then
		return
	end
	color = color and resolveAccent(color) or self.Accent
	local width = 300
	local finalX = DESIGN_WIDTH - 18 - width
	local toast = makeFrame(
		self.Frame,
		"Toast",
		UDim2.fromOffset(width, 44),
		UDim2.fromOffset(finalX + 330, DESIGN_HEIGHT - 62),
		C.toast,
		0.03,
		12,
		C.border,
		1
	)
	toast.ZIndex = 1000
	local icon = makeFrame(toast, "Icon", UDim2.fromOffset(20, 20), UDim2.fromOffset(12, 12), color, 0.78)
	addCircleCorner(icon)
	makeLabel(toast, "Text", tostring(text), UDim2.fromOffset(width - 58, 44), UDim2.fromOffset(42, 0), 16, C.text)
	local enter = tweenTo(toast, { Position = UDim2.fromOffset(finalX, DESIGN_HEIGHT - 62) }, 0.35)
	enter:Play()
	task.delay(3.2, function()
		if not toast.Parent then
			return
		end
		local exit = tweenTo(toast, { Position = UDim2.fromOffset(finalX + 330, DESIGN_HEIGHT - 62) }, 0.35)
		exit:Play()
		task.delay(0.35, function()
			toast:Destroy()
		end)
	end)
end

function Window:Destroy()
	if self._closed then
		return
	end
	self._closed = true
	for _, connection in ipairs(self._connections) do
		pcall(function()
			connection:Disconnect()
		end)
	end
	if self.ScreenGui then
		self.ScreenGui:Destroy()
	end
	if _G.NovaWindow == self then
		_G.NovaWindow = nil
	end
end

function Nova:CreateWindow(options)
	options = options or {}
	local player = Players.LocalPlayer
	if not player then
		error("Nova: CreateWindow must be used from a LocalScript", 2)
	end
	local initialAccent = resolveAccent(options.Accent or ACCENTS.Violet)
	local self = setmetatable({
		Accent = initialAccent,
		Tabs = {},
		AccentPresets = ACCENTS,
		_currentTab = nil,
		_accentListeners = {},
		_connections = {},
		_minimized = false,
		_closed = false,
	}, Window)

	self.ScreenGui = Instance.new("ScreenGui")
	self.ScreenGui.Name = "NovaUI"
	self.ScreenGui.ResetOnSpawn = false
	self.ScreenGui.IgnoreGuiInset = true
	self.ScreenGui.Parent = player:WaitForChild("PlayerGui")

	self.Root = makeFrame(self.ScreenGui, "Root", UDim2.fromScale(1, 1), UDim2.fromOffset(0, 0), C.white, 1)
	self.UIScale = Instance.new("UIScale")
	self.UIScale.Scale = 1

	self.Frame = makeFrame(
		self.Root,
		"Window",
		UDim2.fromOffset(DESIGN_WIDTH, DESIGN_HEIGHT),
		UDim2.fromScale(0.5, 0.5),
		C.bg,
		0,
		16,
		C.border,
		1
	)
	self.Frame.Active = true
	self.Frame.AnchorPoint = Vector2.new(0.5, 0.5)
	self.UIScale.Parent = self.Frame

	self._accentDriver = makeFrame(
		self.Frame,
		"AccentDriver",
		UDim2.fromOffset(1, 1),
		UDim2.fromOffset(-10, -10),
		initialAccent,
		1
	)
	self._accentDriver.Visible = false
	self._accentDriver:GetPropertyChangedSignal("BackgroundColor3"):Connect(function()
		if self._closed then
			return
		end
		self.Accent = self._accentDriver.BackgroundColor3
		for _, callback in ipairs(self._accentListeners) do
			callback(self.Accent)
		end
	end)

	for i = 0, 5 do
		local diameter = 220 + i * 72
		local glow = makeFrame(
			self.Frame,
			"BackgroundGlow",
			UDim2.fromOffset(diameter, diameter),
			UDim2.fromOffset(DESIGN_WIDTH - 40 - diameter / 2, -30 - diameter / 2),
			initialAccent,
			0.983
		)
		addCircleCorner(glow)
		glow.ZIndex = 0
		self:_registerAccent(function(accent)
			glow.BackgroundColor3 = accent
		end)
	end

	self.Sidebar = makeFrame(
		self.Frame,
		"Sidebar",
		UDim2.fromOffset(SIDEBAR_WIDTH, DESIGN_HEIGHT),
		UDim2.fromOffset(0, 0),
		C.sidebar,
		0
	)
	self.Sidebar.ZIndex = 1
	makeFrame(self.Frame, "SidebarBorder", UDim2.fromOffset(1, DESIGN_HEIGHT), UDim2.fromOffset(SIDEBAR_WIDTH, 0), C.border, 0).ZIndex = 2

	local logoGlow = makeFrame(self.Sidebar, "LogoGlow", UDim2.fromOffset(54, 54), UDim2.fromOffset(13, 13), initialAccent, 0.9)
	addCircleCorner(logoGlow)
	local logo = makeFrame(self.Sidebar, "Logo", UDim2.fromOffset(34, 34), UDim2.fromOffset(23, 23), initialAccent, 0)
	addCircleCorner(logo)
	addStroke(logo, C.white, 1, 0.7)
	makeLabel(logo, "Letter", "N", UDim2.fromOffset(34, 34), UDim2.fromOffset(0, 0), 18, C.white, FONT_BOLD, Enum.TextXAlignment.Center)
	makeLabel(self.Sidebar, "AppName", "NOVA", UDim2.fromOffset(110, 24), UDim2.fromOffset(68, 26), 20, C.text, FONT_BOLD)
	makeLabel(self.Sidebar, "Version", "v1.0.0", UDim2.fromOffset(110, 16), UDim2.fromOffset(68, 46), 13, C.dim)
	self:_registerAccent(function(accent)
		logoGlow.BackgroundColor3 = accent
		logo.BackgroundColor3 = accent
	end)

	self.ActivePill = makeFrame(
		self.Sidebar,
		"ActivePill",
		UDim2.fromOffset(172, 40),
		UDim2.fromOffset(12, 96),
		initialAccent,
		0.85,
		10,
		initialAccent,
		1
	)
	self.ActivePill.ZIndex = 2
	local pillStroke = self.ActivePill:FindFirstChildOfClass("UIStroke")
	if pillStroke then
		pillStroke.Transparency = 0.7
	end
	self.ActiveStripe = makeFrame(
		self.Sidebar,
		"ActiveStripe",
		UDim2.fromOffset(3.5, 18),
		UDim2.fromOffset(12, 107),
		initialAccent,
		0,
		2
	)
	self.ActiveStripe.ZIndex = 3
	self:_registerAccent(function(accent)
		self.ActivePill.BackgroundColor3 = accent
		if pillStroke then
			pillStroke.Color = accent
		end
		self.ActiveStripe.BackgroundColor3 = accent
	end)

	local status = makeFrame(
		self.Sidebar,
		"StatusCard",
		UDim2.fromOffset(172, 46),
		UDim2.fromOffset(12, DESIGN_HEIGHT - 60),
		C.card,
		0.1,
		10,
		C.border,
		1
	)
	status.ZIndex = 2
	local statusGlow = makeFrame(status, "StatusGlow", UDim2.fromOffset(14, 14), UDim2.fromOffset(13, 16), C.green, 0.76)
	addCircleCorner(statusGlow)
	local statusDot = makeFrame(status, "StatusDot", UDim2.fromOffset(7.2, 7.2), UDim2.fromOffset(16.4, 19.4), C.green, 0)
	addCircleCorner(statusDot)
	makeLabel(status, "Ready", "Ready", UDim2.fromOffset(110, 20), UDim2.fromOffset(38, 6), 16, C.text)
	self.FPSLabel = makeLabel(status, "FPS", "60 FPS", UDim2.fromOffset(110, 16), UDim2.fromOffset(38, 26), 13, C.dim)

	self.Workspace = makeFrame(
		self.Frame,
		"Workspace",
		UDim2.fromOffset(PAGE_WIDTH, PAGE_HEIGHT),
		UDim2.fromOffset(SIDEBAR_WIDTH + 20, HEADER_HEIGHT + 10),
		C.white,
		1
	)
	self.Workspace.ZIndex = 1

	local dragArea = makeFrame(
		self.Frame,
		"DragArea",
		UDim2.fromOffset(DESIGN_WIDTH - SIDEBAR_WIDTH, HEADER_HEIGHT),
		UDim2.fromOffset(SIDEBAR_WIDTH, 0),
		C.white,
		1
	)
	dragArea.Active = true
	dragArea.ZIndex = 2
	dragArea.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			local absolutePosition = self.Frame.AbsolutePosition
			local rootPosition = self.Root.AbsolutePosition
			self.Frame.AnchorPoint = Vector2.new(0, 0)
			self.Frame.Position = UDim2.fromOffset(absolutePosition.X - rootPosition.X, absolutePosition.Y - rootPosition.Y)
			self._dragging = true
			self._dragInput = input
			self._lastDragPosition = input.Position
		end
	end)
	self:_own(UserInputService.InputChanged:Connect(function(input)
		if not self._dragging then
			return
		end
		if input.UserInputType ~= Enum.UserInputType.MouseMovement and input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		local delta = input.Position - self._lastDragPosition
		local position = self.Frame.Position
		self.Frame.Position = UDim2.fromOffset(position.X.Offset + delta.X, position.Y.Offset + delta.Y)
		self._lastDragPosition = input.Position
	end))
	self:_own(UserInputService.InputEnded:Connect(function(input)
		if self._dragging and (input == self._dragInput or input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
			self._dragging = false
			self._dragInput = nil
		end
	end))

	self.HeaderTitle = makeLabel(
		self.Frame,
		"HeaderTitle",
		"Dashboard",
		UDim2.fromOffset(480, 24),
		UDim2.fromOffset(SIDEBAR_WIDTH + 24, 14),
		20,
		C.text,
		FONT_BOLD
	)
	self.HeaderTitle.ZIndex = 3
	self.HeaderSubtitle = makeLabel(
		self.Frame,
		"HeaderSubtitle",
		"Overview and quick actions",
		UDim2.fromOffset(480, 16),
		UDim2.fromOffset(SIDEBAR_WIDTH + 24, 36),
		13,
		C.dim
	)
	self.HeaderSubtitle.ZIndex = 3
	makeFrame(self.Frame, "HeaderLine", UDim2.fromOffset(DESIGN_WIDTH - SIDEBAR_WIDTH, 1), UDim2.fromOffset(SIDEBAR_WIDTH, HEADER_HEIGHT), C.border, 0.2).ZIndex = 3

	self.MinimizeButton = makeTextButton(
		self.Frame,
		"MinimizeButton",
		UDim2.fromOffset(32, 32),
		UDim2.fromOffset(DESIGN_WIDTH - 92, 17),
		"−"
	)
	self.MinimizeButton.ZIndex = 4
	self.MinimizeButton.TextSize = 18
	addCorner(self.MinimizeButton, 8)
	self.MinimizeButton.MouseEnter:Connect(function()
		self.MinimizeButton.BackgroundColor3 = C.white
		self.MinimizeButton.BackgroundTransparency = 0.92
		self.MinimizeButton.TextColor3 = C.white
	end)
	self.MinimizeButton.MouseLeave:Connect(function()
		self.MinimizeButton.BackgroundTransparency = 1
		self.MinimizeButton.TextColor3 = C.dim
	end)
	self.MinimizeButton.Activated:Connect(function()
		self:ToggleMinimize()
	end)

	self.CloseButton = makeTextButton(
		self.Frame,
		"CloseButton",
		UDim2.fromOffset(32, 32),
		UDim2.fromOffset(DESIGN_WIDTH - 52, 17),
		"×"
	)
	self.CloseButton.ZIndex = 4
	self.CloseButton.TextSize = 18
	addCorner(self.CloseButton, 8)
	self.CloseButton.MouseEnter:Connect(function()
		self.CloseButton.BackgroundColor3 = C.red
		self.CloseButton.BackgroundTransparency = 0.1
		self.CloseButton.TextColor3 = C.white
	end)
	self.CloseButton.MouseLeave:Connect(function()
		self.CloseButton.BackgroundTransparency = 1
		self.CloseButton.TextColor3 = C.dim
	end)
	self.CloseButton.Activated:Connect(function()
		self:Destroy()
	end)

	local viewport = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(DESIGN_WIDTH, DESIGN_HEIGHT)
	self._viewport = viewport
	local scale = math.min(1, viewport.X / DESIGN_WIDTH, viewport.Y / DESIGN_HEIGHT)
	if scale <= 0 then
		scale = 1
	end
	self._scale = scale
	self.UIScale.Scale = scale
	self.Frame.AnchorPoint = Vector2.new(0.5, 0.5)
	self.Frame.Position = UDim2.fromScale(0.5, 0.5)

	local fps = 60
	self:_own(RunService.Heartbeat:Connect(function(deltaTime)
		if self._closed then
			return
		end
		local instantaneous = 1 / math.max(deltaTime, 0.0001)
		fps = fps * 0.95 + instantaneous * 0.05
		self.FPSLabel.Text = tostring(math.floor(fps + 0.5)) .. " FPS"
		local currentViewport = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize
		if currentViewport and currentViewport ~= self._viewport and not self._dragging then
			self._viewport = currentViewport
			local nextScale = math.min(1, currentViewport.X / DESIGN_WIDTH, currentViewport.Y / DESIGN_HEIGHT)
			if nextScale <= 0 then
				nextScale = 1
			end
			self._scale = nextScale
			self.UIScale.Scale = nextScale
			self.Frame.AnchorPoint = Vector2.new(0.5, 0.5)
			self.Frame.Position = UDim2.fromScale(0.5, 0.5)
		end
	end))

	return self
end

function Window:AddTab(name, subtitle, title)
	local index = #self.Tabs + 1
	local tab = setmetatable({
		Window = self,
		Index = index,
		Name = tostring(name or "Tab" .. index),
		Subtitle = tostring(subtitle or ""),
		Title = tostring(title or name or ("Tab " .. index)),
		Cards = {},
		Selected = false,
		ModuleEnabled = false,
		_hovered = false,
	}, Tab)
	local y = 96 + (index - 1) * 46
	tab.Button = makeTextButton(self.Sidebar, "Tab" .. index, UDim2.fromOffset(172, 40), UDim2.fromOffset(12, y), "")
	tab.Button.Visible = true
	tab.Button.ZIndex = 4
	local icons = { "⌂", "◎", "ϟ", "□", "↔", "●", "⚙" }
	tab.Icon = makeLabel(tab.Button, "Icon", icons[index] or "•", UDim2.fromOffset(24, 40), UDim2.fromOffset(14, 0), 16, C.dim, FONT_BOLD, Enum.TextXAlignment.Center)
	tab.Icon.Visible = true
	tab.Icon.ZIndex = 5
	tab.Label = makeLabel(tab.Button, "Label", tab.Name, UDim2.fromOffset(110, 40), UDim2.fromOffset(48, 0), 16, C.dim)
	tab.Label.Visible = true
	tab.Label.ZIndex = 5
	local indicator = makeFrame(tab.Button, "ModuleIndicator", UDim2.fromOffset(12, 12), UDim2.fromOffset(150, 14), C.green, 0.88)
	addCircleCorner(indicator)
	indicator.ZIndex = 5
	local dot = makeFrame(indicator, "Dot", UDim2.fromOffset(6.4, 6.4), UDim2.fromOffset(2.8, 2.8), C.green, 0)
	addCircleCorner(dot)
	indicator.Visible = false
	tab.ModuleIndicator = indicator
	tab.Page = Instance.new("ScrollingFrame")
	tab.Page.Name = "Page" .. index
	tab.Page.Size = UDim2.fromOffset(PAGE_WIDTH, PAGE_HEIGHT)
	tab.Page.Position = UDim2.fromOffset(0, 0)
	tab.Page.BackgroundTransparency = 1
	tab.Page.BorderSizePixel = 0
	tab.Page.CanvasSize = UDim2.fromOffset(0, PAGE_HEIGHT)
	tab.Page.ScrollingDirection = Enum.ScrollingDirection.Y
	tab.Page.ScrollBarThickness = 6
	tab.Page.ScrollBarImageColor3 = C.track
	tab.Page.ScrollBarImageTransparency = 0.35
	tab.Page.Active = true
	tab.Page.Visible = false
	tab.Page.Parent = self.Workspace
	table.insert(self.Tabs, tab)
	tab.Button.MouseEnter:Connect(function()
		tab._hovered = true
		tab:Refresh()
	end)
	tab.Button.MouseLeave:Connect(function()
		tab._hovered = false
		tab:Refresh()
	end)
	tab.Button.Activated:Connect(function()
		self:SelectTab(tab)
	end)
	self:_registerAccent(function()
		tab:Refresh()
	end)
	if #self.Tabs == 1 then
		self:SelectTab(tab, true)
	end
	return tab
end

function Tab:Refresh()
	if not self.Button then
		return
	end
	local hovered = self._hovered and true or false
	local textColor = self.Selected and C.white or C.dim:Lerp(C.text, hovered and 1 or 0)
	self.Label.TextColor3 = textColor
	self.Icon.TextColor3 = self.Selected and self.Window.Accent:Lerp(C.white, 0.25) or textColor
	self.Button.BackgroundTransparency = hovered and not self.Selected and 0.96 or 1
end

function Tab:SetModuleEnabled(enabled)
	self.ModuleEnabled = not not enabled
	if self.ModuleIndicator then
		self.ModuleIndicator.Visible = self.ModuleEnabled
	end
end

function Tab:_reflow()
	local y1 = 2
	local y2 = 2
	for _, card in ipairs(self.Cards) do
		local height = card.Height or 32
		if card.Column == "full" then
			local y = math.max(y1, y2)
			card.Width = CONTENT_WIDTH
			card.Frame.Position = UDim2.fromOffset(0, y)
			card.Frame.Size = UDim2.fromOffset(CONTENT_WIDTH, height)
			y1 = y + height + COLUMN_GAP
			y2 = y1
		else
			local column = card.Column == 1 and 1 or 0
			card.Width = COLUMN_WIDTH
			local x = column * (COLUMN_WIDTH + COLUMN_GAP)
			local y = column == 0 and y1 or y2
			card.Frame.Position = UDim2.fromOffset(x, y)
			card.Frame.Size = UDim2.fromOffset(COLUMN_WIDTH, height)
			if column == 0 then
				y1 = y + height + COLUMN_GAP
			else
				y2 = y + height + COLUMN_GAP
			end
		end
	end
	self.Page.CanvasSize = UDim2.fromOffset(0, math.max(PAGE_HEIGHT, math.max(y1, y2)))
end

function Tab:AddCard(title, column)
	if column == -1 or column == "full" then
		column = "full"
	else
		column = column == 1 and 1 or 0
	end
	local width = column == "full" and CONTENT_WIDTH or COLUMN_WIDTH
	local card = setmetatable({
		Tab = self,
		Window = self.Window,
		Column = column,
		Width = width,
		Height = 32,
		_contentY = 16,
		_contentBottom = 16,
	}, Card)
	card.Frame = makeFrame(
		self.Page,
		"Card",
		UDim2.fromOffset(width, 32),
		UDim2.fromOffset(0, 0),
		C.card,
		0.14,
		12,
		C.border,
		1
	)
	card.Frame.ZIndex = 3
	table.insert(self.Cards, card)
	if title and title ~= "" then
		local dot = makeFrame(card.Frame, "TitleDot", UDim2.fromOffset(6, 6), UDim2.fromOffset(CARD_PADDING_X + 3, CARD_PADDING_Y + 5), self.Window.Accent, 0)
		addCircleCorner(dot)
		makeLabel(card.Frame, "Title", tostring(title), UDim2.fromOffset(math.max(1, width - 50), CARD_TITLE_HEIGHT), UDim2.fromOffset(CARD_PADDING_X + 14, CARD_PADDING_Y), 13, C.dim)
		self.Window:_registerAccent(function(accent)
			dot.BackgroundColor3 = accent
		end)
		card._contentBottom = CARD_PADDING_Y + CARD_TITLE_HEIGHT
		card._contentY = card._contentBottom + CARD_SPACING
	end
	card:_refreshHeight()
	return card
end

function Card:_refreshHeight()
	self.Height = math.max(32, self._contentBottom + CARD_PADDING_Y)
	self.Tab:_reflow()
end

function Card:_addControl(control, height)
	control.Position = UDim2.fromOffset(CARD_PADDING_X, self._contentY)
	control.Size = UDim2.fromOffset(math.max(1, self.Width - CARD_PADDING_X * 2), height)
	self._contentBottom = self._contentY + height
	self._contentY = self._contentBottom + CARD_SPACING
	self:_refreshHeight()
	return control
end

function Card:AddLabel(text, textSize, color)
	textSize = textSize or 16
	local label = makeLabel(
		self.Frame,
		"Label",
		 tostring(text or ""),
		UDim2.fromOffset(math.max(1, self.Width - CARD_PADDING_X * 2), textSize + 8),
		UDim2.fromOffset(0, 0),
		textSize,
		color or C.text,
		textSize >= 20 and FONT_BOLD or FONT_REGULAR
	)
	self:_addControl(label, textSize + 8)
	return label
end

function Card:AddInfoRow(key, value)
	local width = self.Width - CARD_PADDING_X * 2
	local container = makeFrame(self.Frame, "InfoRow", UDim2.fromOffset(width, 28), UDim2.fromOffset(0, 0), C.white, 1)
	makeLabel(container, "Key", tostring(key or ""), UDim2.fromOffset(math.floor(width / 2), 20), UDim2.fromOffset(0, 0), 16, C.dim)
	local valueLabel = makeLabel(container, "Value", tostring(value or ""), UDim2.fromOffset(math.floor(width / 2), 20), UDim2.fromOffset(math.floor(width / 2), 0), 16, C.text, FONT_REGULAR, Enum.TextXAlignment.Right)
	makeFrame(container, "Line", UDim2.fromOffset(width, 1), UDim2.fromOffset(0, 22), C.border, 0.3)
	self:_addControl(container, 28)
	return {
		Frame = container,
		ValueLabel = valueLabel,
		SetValue = function(self, newValue)
			self.ValueLabel.Text = tostring(newValue)
		end,
	}
end

function Card:AddStatTile(value, label, icon)
	local width = self.Width - CARD_PADDING_X * 2
	local container = makeFrame(self.Frame, "StatTileContainer", UDim2.fromOffset(width, 56), UDim2.fromOffset(0, 0), C.white, 1)
	local tile = buildStatTile(container, self.Window, 0, width, value, label, icon)
	self:_addControl(container, 56)
	return tile
end

function Card:AddStatRow(tiles)
	tiles = tiles or {}
	local count = math.max(1, #tiles)
	local width = self.Width - CARD_PADDING_X * 2
	local gap = 10
	local tileWidth = math.floor((width - gap * (count - 1)) / count)
	local container = makeFrame(self.Frame, "StatRow", UDim2.fromOffset(width, 56), UDim2.fromOffset(0, 0), C.white, 1)
	for index = 1, count do
		local data = tiles[index] or {}
		buildStatTile(
			container,
			self.Window,
			(index - 1) * (tileWidth + gap),
			tileWidth,
			data.Value or data[1],
			data.Label or data[2],
			data.Icon or data[3]
		)
	end
	self:_addControl(container, 56)
	return container
end

function Card:AddButton(text, style, callback)
	if type(style) == "function" then
		callback = style
		style = "Secondary"
	end
	style = string.lower(tostring(style or "Secondary"))
	local width = self.Width - CARD_PADDING_X * 2
	local button = makeTextButton(self.Frame, "Button", UDim2.fromOffset(width, 38), UDim2.fromOffset(0, 0), tostring(text or ""))
	self:_addControl(button, 38)
	addCorner(button, 10)
	local stroke = addStroke(button, C.border, 1, 0)
	local buttonState = {
		Hovered = false,
		Style = style,
	}

	local function apply(animated)
		local fill = C.frame
		local border = C.border
		local textColor = C.text
		local borderTransparency = 0
		if buttonState.Style == "primary" then
			fill = buttonState.Hovered and self.Window.Accent:Lerp(C.white, 0.1) or self.Window.Accent
			border = C.white
			borderTransparency = 0.9
			textColor = C.white
		elseif buttonState.Style == "danger" or buttonState.Style == "dangersolid" then
			if buttonState.Style == "danger" then
				fill = buttonState.Hovered and C.dangerFillHover or C.dangerFill
				border = buttonState.Hovered and C.dangerBorder:Lerp(C.red, 0.7) or C.dangerBorder
				textColor = buttonState.Hovered and C.dangerTextHover or C.dangerText
			else
				fill = buttonState.Hovered and C.red:Lerp(C.white, 0.08) or C.red
				border = C.white
				borderTransparency = 0.9
				textColor = C.white
			end
		else
			fill = buttonState.Hovered and C.buttonHover or C.frame
			border = buttonState.Hovered and C.border:Lerp(self.Window.Accent, 0.55) or C.border
		end
		if animated then
			cancelTween(buttonState.FillTween)
			cancelTween(buttonState.StrokeTween)
			buttonState.FillTween = tweenTo(button, { BackgroundColor3 = fill, TextColor3 = textColor }, 0.16)
			buttonState.StrokeTween = tweenTo(stroke, { Color = border, Transparency = borderTransparency }, 0.16)
			buttonState.FillTween:Play()
			buttonState.StrokeTween:Play()
		else
			button.BackgroundColor3 = fill
			button.TextColor3 = textColor
			stroke.Color = border
			stroke.Transparency = borderTransparency
		end
	end
	button.MouseEnter:Connect(function()
		buttonState.Hovered = true
		apply(true)
	end)
	button.MouseLeave:Connect(function()
		buttonState.Hovered = false
		apply(true)
	end)
	button.Activated:Connect(function()
		if type(callback) == "function" then
			callback(button)
		end
	end)
	self.Window:_registerAccent(function()
		apply(false)
	end)
	apply(false)
	return button
end

function Card:AddToggle(label, initialValue, callback, description)
	if type(initialValue) == "string" then
		local oldDescription = initialValue
		initialValue = callback
		callback = description
		description = oldDescription
	elseif type(callback) == "string" then
		local oldDescription = callback
		callback = description
		description = oldDescription
	end
	local width = self.Width - CARD_PADDING_X * 2
	local height = description and 44 or 32
	local container = makeTextButton(self.Frame, "Toggle", UDim2.fromOffset(width, height), UDim2.fromOffset(0, 0), "")
	local hoverBackground = makeFrame(container, "Hover", UDim2.fromOffset(width + 16, height + 4), UDim2.fromOffset(-8, -2), C.white, 1, 8)
	hoverBackground.ZIndex = 1
	local labelObject = makeLabel(container, "Label", tostring(label or ""), UDim2.fromOffset(math.max(1, width - 60), 20), UDim2.fromOffset(0, description and 3 or 6), 16, C.text)
	labelObject.ZIndex = 2
	if description then
		makeLabel(container, "Description", tostring(description), UDim2.fromOffset(math.max(1, width - 60), 16), UDim2.fromOffset(0, 22), 13, C.dim).ZIndex = 2
	end
	local trackX = width - 42
	local trackY = (height - 22) / 2
	local track = makeFrame(container, "Track", UDim2.fromOffset(42, 22), UDim2.fromOffset(trackX, trackY), C.track, 0, 11)
	track.ZIndex = 2
	local glow = addStroke(track, self.Window.Accent, 1.5, 1)
	local knob = makeFrame(container, "Knob", UDim2.fromOffset(16, 16), UDim2.fromOffset(trackX + 3, trackY + 3), C.knobOff, 0)
	addCircleCorner(knob)
	knob.ZIndex = 3

	local toggle = {
		Frame = container,
		Window = self.Window,
		Value = not not initialValue,
		Callback = callback,
	}
	function toggle:_render(animated)
		local on = self.Value
		local trackColor = C.track:Lerp(self.Window.Accent, on and 1 or 0)
		local knobColor = C.knobOff:Lerp(C.white, on and 1 or 0)
		local knobX = trackX + (on and 23 or 3)
		glow.Color = self.Window.Accent
		glow.Transparency = on and 0.84 or 1
		if animated then
			cancelTween(self._trackTween)
			cancelTween(self._knobTween)
			cancelTween(self._knobColorTween)
			self._trackTween = tweenTo(track, { BackgroundColor3 = trackColor }, 0.18)
			self._knobTween = tweenTo(knob, { Position = UDim2.fromOffset(knobX, trackY + 3) }, 0.18)
			self._knobColorTween = tweenTo(knob, { BackgroundColor3 = knobColor }, 0.18)
			self._trackTween:Play()
			self._knobTween:Play()
			self._knobColorTween:Play()
		else
			track.BackgroundColor3 = trackColor
			knob.Position = UDim2.fromOffset(knobX, trackY + 3)
			knob.BackgroundColor3 = knobColor
		end
	end
	function toggle:SetValue(value, silent)
		self.Value = not not value
		self:_render(true)
		if not silent and type(self.Callback) == "function" then
			self.Callback(self.Value)
		end
		return self.Value
	end
	function toggle:GetValue()
		return self.Value
	end
	container.Activated:Connect(function()
		toggle:SetValue(not toggle.Value)
	end)
	container.MouseEnter:Connect(function()
		hoverBackground.BackgroundTransparency = 0.96
		labelObject.TextColor3 = C.text:Lerp(C.white, 0.4)
	end)
	container.MouseLeave:Connect(function()
		hoverBackground.BackgroundTransparency = 1
		labelObject.TextColor3 = C.text
	end)
	self.Window:_registerAccent(function()
		toggle:_render(false)
	end)
	toggle:_render(false)
	self:_addControl(container, height)
	return toggle
end

function Card:AddSlider(label, minimum, maximum, initialValue, callback, format)
	if type(callback) == "string" and format == nil then
		format = callback
		callback = nil
	end
	minimum = tonumber(minimum) or 0
	maximum = tonumber(maximum) or 100
	if maximum == minimum then
		maximum = minimum + 1
	end
	local width = self.Width - CARD_PADDING_X * 2
	local container = makeFrame(self.Frame, "Slider", UDim2.fromOffset(width, 44), UDim2.fromOffset(0, 0), C.white, 1)
	container.Active = true
	makeLabel(container, "Label", tostring(label or ""), UDim2.fromOffset(width, 20), UDim2.fromOffset(0, 1), 16, C.text)
	local valueLabel = makeLabel(container, "Value", "", UDim2.fromOffset(110, 20), UDim2.fromOffset(width - 110, 1), 16, C.dim, FONT_REGULAR, Enum.TextXAlignment.Right)
	local trackWidth = math.max(1, width - 16)
	local track = makeFrame(container, "Track", UDim2.fromOffset(trackWidth, 6), UDim2.fromOffset(8, 31), C.track, 0, 3)
	local fill = makeFrame(container, "Fill", UDim2.fromOffset(0, 6), UDim2.fromOffset(8, 31), self.Window.Accent, 0, 3)
	local halo = makeFrame(container, "Halo", UDim2.fromOffset(26, 26), UDim2.fromOffset(0, 21), self.Window.Accent, 0.8)
	addCircleCorner(halo)
	halo.Visible = false
	local thumb = makeFrame(container, "Thumb", UDim2.fromOffset(14, 14), UDim2.fromOffset(0, 27), C.white, 0)
	addCircleCorner(thumb)
	local inner = makeFrame(container, "Inner", UDim2.fromOffset(6, 6), UDim2.fromOffset(0, 31), self.Window.Accent, 0)
	addCircleCorner(inner)

	local slider = {
		Frame = container,
		Window = self.Window,
		Min = minimum,
		Max = maximum,
		Value = clamp(tonumber(initialValue) or minimum, minimum, maximum),
		Callback = callback,
		Format = format,
		Width = width,
		_hovered = false,
		_dragging = false,
	}

	function slider:_render(animated)
		local ratio = clamp((self.Value - self.Min) / (self.Max - self.Min), 0, 1)
		local fillWidth = trackWidth * ratio
		local centerX = 8 + fillWidth
		local centerY = 34
		local fillSize = UDim2.fromOffset(fillWidth, 6)
		local thumbPosition = UDim2.fromOffset(centerX - 7, centerY - 7)
		local haloPosition = UDim2.fromOffset(centerX - 13, centerY - 13)
		local innerPosition = UDim2.fromOffset(centerX - 3, centerY - 3)
		if animated then
			cancelTween(self._fillTween)
			cancelTween(self._thumbTween)
			cancelTween(self._haloTween)
			cancelTween(self._innerTween)
			self._fillTween = tweenTo(fill, { Size = fillSize }, 0.16)
			self._thumbTween = tweenTo(thumb, { Position = thumbPosition }, 0.16)
			self._haloTween = tweenTo(halo, { Position = haloPosition }, 0.16)
			self._innerTween = tweenTo(inner, { Position = innerPosition }, 0.16)
			self._fillTween:Play()
			self._thumbTween:Play()
			self._haloTween:Play()
			self._innerTween:Play()
		else
			fill.Size = fillSize
			thumb.Position = thumbPosition
			halo.Position = haloPosition
			inner.Position = innerPosition
		end
		fill.Visible = fillWidth > 0
		valueLabel.Text = formatValue(self.Value, self.Format or "%.2f")
		valueLabel.TextColor3 = C.dim:Lerp(self.Window.Accent, self._hovered and 1 or 0)
		fill.BackgroundColor3 = self.Window.Accent
		inner.BackgroundColor3 = self.Window.Accent
		halo.BackgroundColor3 = self.Window.Accent
	end

	function slider:SetValue(value, silent, instant)
		local numeric = tonumber(value) or self.Value
		self.Value = clamp(numeric, self.Min, self.Max)
		self:_render(not instant)
		if not silent and type(self.Callback) == "function" then
			self.Callback(self.Value)
		end
		return self.Value
	end

	function slider:GetValue()
		return self.Value
	end

	local function updateFromInput(input)
		local scale = container.AbsoluteSize.X / width
		if scale <= 0 then
			scale = 1
		end
		local x = (input.Position.X - container.AbsolutePosition.X) / scale
		local ratio = clamp((x - 8) / trackWidth, 0, 1)
		slider:SetValue(minimum + ratio * (maximum - minimum), false, true)
	end

	container.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			slider._dragging = true
			slider._input = input
			updateFromInput(input)
		end
	end)
	self.Window:_own(UserInputService.InputChanged:Connect(function(input)
		if not slider._dragging then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
			updateFromInput(input)
		end
	end))
	self.Window:_own(UserInputService.InputEnded:Connect(function(input)
		if slider._dragging and (input == slider._input or input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
			slider._dragging = false
			slider._input = nil
		end
	end))
	container.MouseEnter:Connect(function()
		slider._hovered = true
		halo.Visible = true
		slider:_render(false)
	end)
	container.MouseLeave:Connect(function()
		slider._hovered = false
		halo.Visible = false
		slider:_render(false)
	end)
	self.Window:_registerAccent(function()
		slider:_render(false)
	end)
	slider:_render(false)
	self:_addControl(container, 44)
	return slider
end

function Card:AddDropdown(label, items, selectedIndex, callback)
	local list = {}
	for _, item in ipairs(items or {}) do
		table.insert(list, tostring(item))
	end
	local width = self.Width - CARD_PADDING_X * 2
	local container = makeFrame(self.Frame, "Dropdown", UDim2.fromOffset(width, 58), UDim2.fromOffset(0, 0), C.white, 1)
	makeLabel(container, "Label", tostring(label or ""), UDim2.fromOffset(width, 16), UDim2.fromOffset(0, 0), 16, C.text)
	local button = makeTextButton(container, "Button", UDim2.fromOffset(width, 34), UDim2.fromOffset(0, 22), "")
	button.BackgroundColor3 = C.frame
	button.BackgroundTransparency = 0
	addCorner(button, 8)
	local stroke = addStroke(button, C.border, 1, 0)
	local currentLabel = makeLabel(button, "Current", "", UDim2.fromOffset(math.max(1, width - 36), 34), UDim2.fromOffset(12, 0), 16, C.text)
	makeLabel(button, "Arrow", "v", UDim2.fromOffset(20, 34), UDim2.fromOffset(width - 24, 0), 14, C.dim, FONT_REGULAR, Enum.TextXAlignment.Center)
	local popupHeight = math.max(36, #list * 32 + 8)
	local popup = makeFrame(container, "Popup", UDim2.fromOffset(width, popupHeight), UDim2.fromOffset(0, 58), C.popup, 0.02, 10, C.border, 1)
	popup.Visible = false
	popup.ZIndex = 1000
	local itemButtons = {}
	local dropdown
	for index, item in ipairs(list) do
		local itemButton = makeTextButton(popup, "Item" .. index, UDim2.fromOffset(width - 8, 32), UDim2.fromOffset(4, 4 + (index - 1) * 32), item)
		itemButton.TextXAlignment = Enum.TextXAlignment.Left
		itemButton.MouseEnter:Connect(function()
			if index ~= dropdown.Index then
				itemButton.BackgroundTransparency = 0.96
			end
		end)
		itemButton.MouseLeave:Connect(function()
			itemButton.BackgroundTransparency = index == dropdown.Index and 0.78 or 1
		end)
		itemButton.Activated:Connect(function()
			dropdown:SetIndex(index)
			popup.Visible = false
		end)
		table.insert(itemButtons, itemButton)
	end

	dropdown = {
		Frame = container,
		Window = self.Window,
		Button = button,
		Popup = popup,
		Items = list,
		Index = #list > 0 and clamp(math.floor(selectedIndex or 1), 1, #list) or 1,
		Callback = callback,
	}
	function dropdown:_render()
		currentLabel.Text = self.Items[self.Index] or ""
		for index, itemButton in ipairs(itemButtons) do
			local selected = index == self.Index
			itemButton.BackgroundColor3 = selected and self.Window.Accent or C.white
			itemButton.BackgroundTransparency = selected and 0.78 or 1
		end
	end
	function dropdown:SetIndex(index, silent)
		if #self.Items == 0 then
			return self.Index
		end
		self.Index = clamp(math.floor(tonumber(index) or 1), 1, #self.Items)
		self:_render()
		if not silent and type(self.Callback) == "function" then
			self.Callback(self.Index, self.Items[self.Index])
		end
		return self.Index
	end
	function dropdown:GetIndex()
		return self.Index
	end
	function dropdown:GetValue()
		return self.Items[self.Index]
	end
	button.Activated:Connect(function()
		popup.Visible = not popup.Visible
	end)
	button.MouseEnter:Connect(function()
		button.BackgroundColor3 = C.frameHover
	end)
	button.MouseLeave:Connect(function()
		button.BackgroundColor3 = C.frame
	end)
	self.Window:_registerAccent(function()
		dropdown:_render()
	end)
	dropdown:_render()
	self:_addControl(container, 58)
	return dropdown
end

function Card:AddKeybind(label, initialKey, callback)
	if type(initialKey) == "function" then
		callback = initialKey
		initialKey = nil
	end
	local width = self.Width - CARD_PADDING_X * 2
	local container = makeFrame(self.Frame, "Keybind", UDim2.fromOffset(width, 34), UDim2.fromOffset(0, 0), C.white, 1)
	makeLabel(container, "Label", tostring(label or ""), UDim2.fromOffset(math.max(1, width - 140), 34), UDim2.fromOffset(0, 0), 16, C.text)
	local button = makeTextButton(container, "Button", UDim2.fromOffset(128, 28), UDim2.fromOffset(width - 128, 3), "")
	button.BackgroundColor3 = C.frame
	button.BackgroundTransparency = 0
	addCorner(button, 8)
	local stroke = addStroke(button, C.border, 1, 0)
	local keybind = {
		Frame = container,
		Window = self.Window,
		Button = button,
		Value = initialKey,
		Callback = callback,
		Listening = false,
		_hovered = false,
	}
	function keybind:_render(animated)
		local fill = self._hovered and C.buttonHover or C.frame
		local border = self._hovered and C.border:Lerp(self.Window.Accent, 0.5) or C.border
		local textColor = C.text
		if self.Listening then
			fill = C.frame:Lerp(self.Window.Accent, 0.25)
			border = self.Window.Accent
			textColor = C.white
		end
		if animated then
			cancelTween(self._fillTween)
			cancelTween(self._strokeTween)
			self._fillTween = tweenTo(button, { BackgroundColor3 = fill, TextColor3 = textColor }, 0.16)
			self._strokeTween = tweenTo(stroke, { Color = border }, 0.16)
			self._fillTween:Play()
			self._strokeTween:Play()
		else
			button.BackgroundColor3 = fill
			button.TextColor3 = textColor
			stroke.Color = border
		end
		button.Text = self.Listening and "Press a key..." or keyName(self.Value)
	end
	function keybind:SetKey(key, silent)
		self.Value = key
		self:_render(true)
		if not silent and type(self.Callback) == "function" then
			self.Callback(key)
		end
		return key
	end
	function keybind:GetKey()
		return self.Value
	end
	function keybind:StopListening()
		self.Listening = false
		if self._inputConnection then
			pcall(function()
				self._inputConnection:Disconnect()
			end)
			self._inputConnection = nil
		end
		self:_render(true)
	end
	function keybind:StartListening()
		if self.Listening then
			self:StopListening()
			return
		end
		self.Listening = true
		self:_render(true)
		self._inputConnection = self.Window:_own(UserInputService.InputBegan:Connect(function(input)
			if input.UserInputType ~= Enum.UserInputType.Keyboard then
				return
			end
			local key = input.KeyCode
			if key == Enum.KeyCode.Escape then
				self:StopListening()
			elseif key == Enum.KeyCode.Backspace or key == Enum.KeyCode.Delete then
				self:SetKey(nil)
				self:StopListening()
			else
				self:SetKey(key)
				self:StopListening()
			end
		end))
	end
	button.Activated:Connect(function()
		keybind:StartListening()
	end)
	button.MouseEnter:Connect(function()
		keybind._hovered = true
		keybind:_render(true)
	end)
	button.MouseLeave:Connect(function()
		keybind._hovered = false
		keybind:_render(true)
	end)
	self.Window:_registerAccent(function()
		keybind:_render(false)
	end)
	keybind:_render(false)
	self:_addControl(container, 34)
	return keybind
end

function Card:AddTextBox(label, initialText, callback)
	local width = self.Width - CARD_PADDING_X * 2
	local container = makeFrame(self.Frame, "TextBoxContainer", UDim2.fromOffset(width, 58), UDim2.fromOffset(0, 0), C.white, 1)
	makeLabel(container, "Label", tostring(label or ""), UDim2.fromOffset(width, 16), UDim2.fromOffset(0, 0), 16, C.text)
	local box = Instance.new("TextBox")
	box.Name = "Input"
	box.Text = tostring(initialText or "")
	box.PlaceholderText = "Enter text"
	box.Size = UDim2.fromOffset(width, 34)
	box.Position = UDim2.fromOffset(0, 22)
	box.BackgroundColor3 = C.frame
	box.BackgroundTransparency = 0
	box.BorderSizePixel = 0
	box.TextColor3 = C.text
	box.TextTransparency = 0
	box.TextSize = 16
	box.Font = FONT_REGULAR
	box.TextXAlignment = Enum.TextXAlignment.Left
	box.TextYAlignment = Enum.TextYAlignment.Center
	box.ClearTextOnFocus = false
	box.Parent = container
	addCorner(box, 8)
	local stroke = addStroke(box, C.border, 1, 0)
	box.Focused:Connect(function()
		stroke.Color = self.Window.Accent
	end)
	box.FocusLost:Connect(function(enterPressed, text)
		stroke.Color = C.border
		if type(callback) == "function" then
			callback(text, enterPressed)
		end
	end)
	self.Window:_registerAccent(function(accent)
		if box:IsFocused() then
			stroke.Color = accent
		end
	end)
	self:_addControl(container, 58)
	return box
end

function Card:AddFovPreview(radius, circleVisible)
	local width = self.Width - CARD_PADDING_X * 2
	local height = 116
	local container = makeFrame(self.Frame, "FovPreview", UDim2.fromOffset(width, height), UDim2.fromOffset(0, 0), C.frame, 0.3, 10, C.border, 1)
	for x = 20, width - 1, 20 do
		makeFrame(container, "GridX", UDim2.fromOffset(1, height), UDim2.fromOffset(x, 0), C.white, 0.965)
	end
	for y = 20, height - 1, 20 do
		makeFrame(container, "GridY", UDim2.fromOffset(width, 1), UDim2.fromOffset(0, y), C.white, 0.965)
	end
	local circle = makeFrame(container, "Circle", UDim2.fromOffset(1, 1), UDim2.fromOffset(0, 0), self.Window.Accent, 0.93)
	addCircleCorner(circle)
	local circleStroke = addStroke(circle, self.Window.Accent, 1.6, 0.1)
	local centerX = width / 2
	local centerY = height / 2
	makeFrame(container, "CrossLeft", UDim2.fromOffset(6, 1), UDim2.fromOffset(centerX - 9, centerY), C.white, 0.2)
	makeFrame(container, "CrossRight", UDim2.fromOffset(6, 1), UDim2.fromOffset(centerX + 3, centerY), C.white, 0.2)
	makeFrame(container, "CrossTop", UDim2.fromOffset(1, 6), UDim2.fromOffset(centerX, centerY - 9), C.white, 0.2)
	makeFrame(container, "CrossBottom", UDim2.fromOffset(1, 6), UDim2.fromOffset(centerX, centerY + 3), C.white, 0.2)
	local preview = {
		Frame = container,
		Window = self.Window,
		Circle = circle,
		Radius = tonumber(radius) or 140,
		CircleVisible = circleVisible ~= false,
		Width = width,
		Height = height,
	}
	function preview:_render(animated)
		local diameter = 2 * math.sqrt(clamp(self.Radius, 0, 400) / 400) * (self.Height / 2 - 5)
		local size = UDim2.fromOffset(diameter, diameter)
		local position = UDim2.fromOffset((self.Width - diameter) / 2, (self.Height - diameter) / 2)
		if animated then
			cancelTween(self._sizeTween)
			cancelTween(self._positionTween)
			self._sizeTween = tweenTo(circle, { Size = size }, 0.18)
			self._positionTween = tweenTo(circle, { Position = position }, 0.18)
			self._sizeTween:Play()
			self._positionTween:Play()
		else
			circle.Size = size
			circle.Position = position
		end
		circle.Visible = self.CircleVisible
		circle.BackgroundColor3 = self.Window.Accent
		circleStroke.Color = self.Window.Accent
	end
	function preview:SetRadius(value)
		self.Radius = clamp(tonumber(value) or self.Radius, 0, 400)
		self:_render(true)
	end
	function preview:SetCircleVisible(value)
		self.CircleVisible = not not value
		self:_render(true)
	end
	function preview:SetCircle(value)
		self:SetCircleVisible(value)
	end
	self.Window:_registerAccent(function()
		preview:_render(false)
	end)
	preview:_render(false)
	self:_addControl(container, height)
	return preview
end

function Card:AddAccentPresets()
	local width = self.Width - CARD_PADDING_X * 2
	local container = makeFrame(self.Frame, "AccentPresets", UDim2.fromOffset(width, 124), UDim2.fromOffset(0, 0), C.white, 1)
	local swatches = {}
	for index, name in ipairs(ACCENT_ORDER) do
		local column = (index - 1) % 4
		local row = math.floor((index - 1) / 4)
		local x = column * 60
		local y = row * 62
		local swatch = makeTextButton(container, "Swatch" .. name, UDim2.fromOffset(40, 40), UDim2.fromOffset(x + 10, y), "")
		swatch.BackgroundColor3 = ACCENTS[name]
		swatch.BackgroundTransparency = 0
		addCorner(swatch, 20)
		local stroke = addStroke(swatch, C.white, 2, 1)
		swatch.Activated:Connect(function()
			self.Window:SetAccent(name)
		end)
		makeLabel(container, "Name" .. name, name, UDim2.fromOffset(60, 14), UDim2.fromOffset(x, y + 42), 10, C.dim, FONT_REGULAR, Enum.TextXAlignment.Center)
		table.insert(swatches, { Name = name, Stroke = stroke })
	end
	self.Window:_registerAccent(function(accent)
		for _, swatch in ipairs(swatches) do
			swatch.Stroke.Transparency = colorEquals(accent, ACCENTS[swatch.Name]) and 0 or 1
		end
	end)
	self:_addControl(container, 124)
	return container
end

function Nova:CreateDemo()
	local window = self:CreateWindow()
	local home = window:AddTab("Home", "Overview and quick actions", "Dashboard")
	local aim = window:AddTab("Aim", "Camera assist and field of view")
	local trigger = window:AddTab("Trigger", "Activation timing and filters")
	local hitbox = window:AddTab("Hitbox", "Bounding box size and live preview")
	local movement = window:AddTab("Movement", "Speed and jump tuning")
	local theme = window:AddTab("Theme", "Accent color and animation")
	local settings = window:AddTab("Settings", "Sound, window and configuration")

	local welcome = home:AddCard(nil, "full")
	welcome:AddLabel("Welcome back", 30, C.text)
	welcome:AddLabel("Pick a module on the left, or tweak the look in Theme.", 16, C.dim)
	welcome:AddStatRow({
		{ Value = "1 / 4", Label = "Active modules", Icon = "⚡" },
		{ Value = "00:00", Label = "Session time", Icon = "○" },
		{ Value = "60 FPS", Label = "Frame rate", Icon = "≡" },
	})
	local performance = home:AddCard("PERFORMANCE", 0)
	performance:AddInfoRow("Average frame", "0.0 ms")
	performance:AddInfoRow("Peak frame", "0.0 ms")
	local quickActions = home:AddCard("QUICK ACTIONS", 1)
	quickActions:AddButton("Play test sound", "Primary", function()
		window:Toast("Test sound played", C.green)
	end)
	quickActions:AddButton("Show notification", "Secondary", function()
		window:Toast("Hello from NOVA", window.Accent)
	end)
	quickActions:AddButton("Reset all settings", "Danger", function()
		window:SetAccent(ACCENTS.Violet)
		window:Toast("Settings reset to defaults", C.green)
	end)
	local activity = home:AddCard("ACTIVITY", "full")
	activity:AddInfoRow("NOVA started", "Ready")
	activity:AddInfoRow("Interface", "Roblox Instance.new")

	local camlock = aim:AddCard("CAMLOCK", 0)
	camlock:AddToggle("Enabled", true, function(value)
		aim:SetModuleEnabled(value)
	end, "Master switch for this module")
	aim:SetModuleEnabled(true)
	camlock:AddDropdown("Activation", { "Hold", "Toggle", "Always on" }, 1)
	camlock:AddKeybind("Key", "Mouse 2")
	camlock:AddDropdown("Target", { "Head", "Torso", "Closest" }, 3)
	camlock:AddSlider("Smoothness", 1, 100, 35, nil, "%.0f%%")
	local fieldOfView = aim:AddCard("FIELD OF VIEW", 1)
	local fovPreview
	fieldOfView:AddToggle("Show circle", true, function(value)
		if fovPreview then
			fovPreview:SetCircleVisible(value)
		end
	end)
	fieldOfView:AddSlider("Radius", 20, 400, 140, function(value)
		if fovPreview then
			fovPreview:SetRadius(value)
		end
	end, "%.0f px")
	fovPreview = fieldOfView:AddFovPreview(140, true)
	local prediction = aim:AddCard("PREDICTION", 1)
	prediction:AddToggle("Enabled", false)
	prediction:AddSlider("Amount", 0, 1, 0.12, nil, "%.2f")

	local triggerCard = trigger:AddCard("TRIGGER", 0)
	triggerCard:AddToggle("Enabled", false, function(value)
		trigger:SetModuleEnabled(value)
	end, "Master switch for this module")
	triggerCard:AddDropdown("Mode", { "Auto", "Hold", "Toggle" }, 1)
	triggerCard:AddKeybind("Key", Enum.KeyCode.F)
	triggerCard:AddSlider("Delay", 0, 300, 45, nil, "%.0f ms")
	triggerCard:AddSlider("Burst", 1, 5, 1, nil, "%.0f")
	local timing = trigger:AddCard("TIMING", 1)
	timing:AddInfoRow("Delay", "45 ms")
	timing:AddInfoRow("Burst", "1")
	local filters = trigger:AddCard("FILTERS", 1)
	filters:AddToggle("Ignore friends", true)
	filters:AddToggle("Ignore downed", true)
	filters:AddToggle("Visibility check", true)

	local hitboxPreview = hitbox:AddCard("PREVIEW", 0)
	hitboxPreview:AddLabel("3D hitbox preview", 16, C.dim)
	hitboxPreview:AddInfoRow("Size", "5 x 5 x 5")
	hitboxPreview:AddInfoRow("Volume", "125 studs^3")
	local dimensions = hitbox:AddCard("DIMENSIONS", 1)
	dimensions:AddToggle("Enabled", false, function(value)
		hitbox:SetModuleEnabled(value)
	end, "Master switch for this module")
	dimensions:AddSlider("Size X", 1, 20, 5, nil, "%.0f studs")
	dimensions:AddSlider("Size Y", 1, 20, 5, nil, "%.0f studs")
	dimensions:AddSlider("Size Z", 1, 20, 5, nil, "%.0f studs")
	dimensions:AddDropdown("Mode", { "Set", "Multiply", "Add" }, 1)
	dimensions:AddToggle("Show box", true)
	dimensions:AddSlider("Box opacity", 0, 100, 45, nil, "%.0f%%")

	local speed = movement:AddCard("SPEED", 0)
	speed:AddToggle("Enabled", false, function(value)
		movement:SetModuleEnabled(value)
	end, "Master switch for this module")
	speed:AddInfoRow("Unit", "studs / s")
	speed:AddSlider("Walk speed", 16, 150, 16, nil, "%.0f")
	local jump = movement:AddCard("JUMP", 1)
	jump:AddToggle("Enabled", false)
	jump:AddSlider("Power", 50, 200, 50, nil, "%.0f")

	local accentCard = theme:AddCard("ACCENT COLOR", 0)
	accentCard:AddAccentPresets()
	accentCard:AddButton("Custom color...", "Secondary", function()
		local currentIndex = 1
		for index, name in ipairs(ACCENT_ORDER) do
			if colorEquals(window.Accent, ACCENTS[name]) then
				currentIndex = index
				break
			end
		end
		window:SetAccent(ACCENT_ORDER[currentIndex % #ACCENT_ORDER + 1])
	end)
	local appearance = theme:AddCard("APPEARANCE", 1)
	appearance:AddSlider("Animation speed", 0.5, 2, 1, nil, "%.1fx")
	appearance:AddToggle("Background particles", true)
	appearance:AddSlider("Window opacity", 40, 100, 100, function(value)
		window.Frame.BackgroundTransparency = 1 - value / 100
	end, "%.0f%%")
	local livePreview = theme:AddCard("LIVE PREVIEW", 1)
	livePreview:AddToggle("Sample toggle", true)
	livePreview:AddSlider("Sample slider", 0, 100, 60, nil, "%.0f")
	livePreview:AddButton("Primary button", "Primary", function()
		window:Toast("Hello from NOVA", window.Accent)
	end)

	local sound = settings:AddCard("SOUND", 0)
	sound:AddToggle("Interface sounds", true)
	sound:AddToggle("Hover ticks", true)
	sound:AddSlider("Volume", 0, 100, 60, nil, "%.0f%%")
	local windowCard = settings:AddCard("WINDOW", 0)
	windowCard:AddToggle("Always on top", false)
	windowCard:AddToggle("Auto-save on exit", false)
	windowCard:AddTextBox("Profile name", "Default")
	local configuration = settings:AddCard("CONFIGURATION", 1)
	configuration:AddButton("Save config", "Primary", function()
		window:Toast("Config saved (demo)", C.green)
	end)
	configuration:AddButton("Load config", "Secondary", function()
		window:Toast("No config file yet", C.dim)
	end)
	configuration:AddButton("Reset to defaults", "Danger", function()
		window:SetAccent(ACCENTS.Violet)
		window:Toast("Settings reset to defaults", C.green)
	end)
	local about = settings:AddCard("ABOUT", 1)
	about:AddInfoRow("Version", "1.0.0")
	about:AddInfoRow("Renderer", "Roblox")
	about:AddInfoRow("Window", "820 x 600")
	about:AddInfoRow("Config file", "nova_ui.lua")

	return window
end

Nova.Colors = C
Nova.Accents = ACCENTS
Nova.AccentOrder = ACCENT_ORDER

_G.Nova = Nova
if _G.NovaWindow and type(_G.NovaWindow) == "table" and _G.NovaWindow.Destroy then
	pcall(function()
		_G.NovaWindow:Destroy()
	end)
end
_G.NovaWindow = Nova:CreateDemo()
return _G.NovaWindow
