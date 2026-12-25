local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local _workspace = workspace
local _v2New = Vector2.new
local _color3FromRGB = Color3.fromRGB
local _color3New = Color3.new
local _udim2New = UDim2.new
local _udim2FromOffset = UDim2.fromOffset
local _udim2FromScale = UDim2.fromScale
local _instanceNew = Instance.new
local _mathFloor = math.floor
local _mathMax = math.max
local _mathMin = math.min
local _mathAbs = math.abs
local _mathSqrt = math.sqrt
local _tableInsert = table.insert
local _tableRemove = table.remove
local _tweenInfoNew = TweenInfo.new
local _osClock = os.clock
local _pairs = pairs
local _ipairs = ipairs
local _pcall = pcall
local _type = type
local _typeof = typeof
local _tostring = tostring

local Nova = {}
local Window = {}
local Tab = {}
local Card = {}

Window.__index = Window
Tab.__index = Tab
Card.__index = Card

local DESIGN_WIDTH = 820
local DESIGN_HEIGHT = 600
local HEADER_HEIGHT = 66
local EDGE = 16
local DOCK_TOP = HEADER_HEIGHT
local DOCK_HEIGHT = 44
local DOCK_GAP = 4
local PAGE_TOP = DOCK_TOP + DOCK_HEIGHT + 10
local PAGE_WIDTH = DESIGN_WIDTH - EDGE * 2
local PAGE_HEIGHT = DESIGN_HEIGHT - PAGE_TOP - 12
local CONTENT_WIDTH = PAGE_WIDTH - 12
local COLUMN_GAP = 14
local COLUMN_WIDTH = math.floor((CONTENT_WIDTH - COLUMN_GAP) / 2)
local CARD_PADDING_X = 18
local CARD_PADDING_Y = 16
local CARD_SPACING = 10
local CARD_TITLE_HEIGHT = 17
local REAPER_MARGIN = 150
local ANIMATION_SPEED = 1

local C = {
	bg = _color3FromRGB(12, 13, 18),
	sidebar = _color3FromRGB(16, 17, 25),
	card = _color3FromRGB(22, 24, 38),
	frame = _color3FromRGB(28, 30, 46),
	track = _color3FromRGB(42, 45, 66),
	border = _color3FromRGB(37, 40, 58),
	text = _color3FromRGB(233, 235, 245),
	dim = _color3FromRGB(141, 146, 174),
	white = _color3New(1, 1, 1),
	red = _color3FromRGB(244, 63, 94),
	green = _color3FromRGB(52, 211, 153),
	popup = _color3FromRGB(20, 21, 31),
	frameHover = _color3FromRGB(35, 38, 56),
	frameActive = _color3FromRGB(42, 45, 67),
	buttonHover = _color3FromRGB(41, 44, 66),
	scrollHover = _color3FromRGB(58, 62, 90),
	toast = _color3FromRGB(26, 28, 43),
	dangerFill = _color3FromRGB(36, 21, 28),
	dangerFillHover = _color3FromRGB(58, 24, 35),
	dangerBorder = _color3FromRGB(74, 34, 48),
	dangerText = _color3FromRGB(245, 154, 170),
	dangerTextHover = _color3FromRGB(255, 180, 193),
	knobOff = _color3FromRGB(185, 189, 211),
}

local ACCENTS = {
	Violet = _color3FromRGB(124, 92, 255),
	Ocean = _color3FromRGB(56, 189, 248),
	Mint = _color3FromRGB(52, 211, 153),
	Sakura = _color3FromRGB(244, 114, 182),
	Amber = _color3FromRGB(251, 191, 36),
	Coral = _color3FromRGB(251, 113, 133),
	Lime = _color3FromRGB(163, 230, 53),
	Cyber = _color3FromRGB(34, 211, 238),
}

local ACCENT_ORDER = { "Violet", "Ocean", "Mint", "Sakura", "Amber", "Coral", "Lime", "Cyber" }
local TAB_ICON_KINDS = {
	Home = "home",
	["Silent Aim"] = "aim",
	["Bullet Spread"] = "spread",
	Spread = "spread",
	Aim = "aim",
	Combat = "combat",
	Rage = "rage",
	Trigger = "trigger",
	Shop = "shop",
	Visuals = "visuals",
	ESP = "esp",
	SkyBox = "skybox",
	Misc = "misc",
	Whitelist = "whitelist",
	["Skin Changer"] = "skin",
	Animations = "animations",
	Theme = "theme",
	Settings = "settings",
	Configs = "configs",
	Session = "session",
	Hitbox = "hitbox",
	Movement = "movement",
}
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
	if a == b then
		return true
	end
	if _typeof(a) ~= "Color3" or _typeof(b) ~= "Color3" then
		return false
	end
	return _mathAbs(a.R - b.R) < 0.001 and _mathAbs(a.G - b.G) < 0.001 and _mathAbs(a.B - b.B) < 0.001
end

local DARK_TEXT = _color3FromRGB(12, 13, 18)

local function luminance(color)
	return color.R * 0.2126 + color.G * 0.7152 + color.B * 0.0722
end

local function contrastText(color, lightColor)
	if luminance(color) >= 0.55 then
		return DARK_TEXT
	end
	return lightColor or C.white
end

local THEME_ROOTS = {}
local ACCENT_LISTENERS = {}
local THEME_LISTENERS = {}
local PALETTE_KEYS = {
	"bg", "sidebar", "card", "frame", "track", "border", "text", "dim",
	"popup", "frameHover", "frameActive", "buttonHover", "scrollHover", "toast",
	"dangerFill", "dangerFillHover", "dangerBorder", "dangerText", "dangerTextHover", "knobOff",
}
local PALETTE_LOOKUP = {}
for _, key in _ipairs(PALETTE_KEYS) do
	PALETTE_LOOKUP[key] = true
end

local function normalizeThemeKey(key)
	if key == "Accent" or key == "accent" then
		return "Accent"
	end
	if PALETTE_LOOKUP[key] then
		return key
	end
	if _type(key) == "string" and key:sub(1, 1) == "c" then
		local shortKey = key:sub(2)
		if shortKey ~= "" then
			shortKey = shortKey:sub(1, 1):lower() .. shortKey:sub(2)
			if PALETTE_LOOKUP[shortKey] then
				return shortKey
			end
		end
	end
	return key
end

local function normalizeTheme(palette)
	local normalized = {}
	if _type(palette) ~= "table" then
		return normalized
	end
	for key, value in _pairs(palette) do
		local normalizedKey = normalizeThemeKey(key)
		if normalizedKey == "Accent" or PALETTE_LOOKUP[normalizedKey] then
			normalized[normalizedKey] = value
		end
	end
	return normalized
end

local function paletteSnapshot()
	local palette = {}
	for _, key in _ipairs(PALETTE_KEYS) do
		palette[key] = C[key]
	end
	return palette
end

local function recolorValue(value, map)
	for _, entry in _ipairs(map) do
		if colorEquals(value, entry.from) then
			return entry.to
		end
	end
	return value
end

local function recolorObject(object, map)
	if not object then
		return
	end
	_pcall(function()
		-- NovaFixedColor: образцы палитры и зелёные индикаторы не должны перекрашиваться в акцент
		if object:GetAttribute("NovaFixedColor") then
			return
		end
		if object:IsA("GuiObject") then
			object.BackgroundColor3 = recolorValue(object.BackgroundColor3, map)
			object.BorderColor3 = recolorValue(object.BorderColor3, map)
			if object:IsA("TextLabel") or object:IsA("TextButton") or object:IsA("TextBox") then
				if not object:GetAttribute("NovaFixedTextColor") then
					object.TextColor3 = recolorValue(object.TextColor3, map)
				end
			end
			if object:IsA("ImageLabel") then
				object.ImageColor3 = recolorValue(object.ImageColor3, map)
			end
			if object:IsA("ScrollingFrame") then
				object.ScrollBarImageColor3 = recolorValue(object.ScrollBarImageColor3, map)
			end
		elseif object:IsA("UIStroke") then
			object.Color = recolorValue(object.Color, map)
		end
	end)
	for _, child in _ipairs(object:GetChildren()) do
		recolorObject(child, map)
	end
end

local function applyColorMapToRoots(map)
	for index = #THEME_ROOTS, 1, -1 do
		local root = THEME_ROOTS[index]
		local alive = root ~= nil
		if alive then
			local ok, hasParent = _pcall(function() return root.Parent ~= nil end)
			alive = ok and hasParent
		end
		if not alive then
			_tableRemove(THEME_ROOTS, index)
		else
			recolorObject(root, map)
		end
	end
end

local function makeThemeMap(oldPalette, newPalette, oldAccent, newAccent)
	local map = {}
	for _, key in _ipairs(PALETTE_KEYS) do
		if oldPalette[key] and newPalette[key] and not colorEquals(oldPalette[key], newPalette[key]) then
			_tableInsert(map, { from = oldPalette[key], to = newPalette[key] })
		end
	end
	if oldAccent and newAccent and not colorEquals(oldAccent, newAccent) then
		_tableInsert(map, { from = oldAccent, to = newAccent })
	end
	return map
end

function Nova:RegisterThemeRoot(root)
	if not root then
		return root
	end
	for _, existing in _ipairs(THEME_ROOTS) do
		if existing == root then
			return root
		end
	end
	_tableInsert(THEME_ROOTS, root)
	return root
end

function Nova:UnregisterThemeRoot(root)
	for index = #THEME_ROOTS, 1, -1 do
		if THEME_ROOTS[index] == root then
			_tableRemove(THEME_ROOTS, index)
		end
	end
end

function Nova:_registerAccentListener(callback)
	_tableInsert(ACCENT_LISTENERS, callback)
	return {
		Disconnect = function()
			for index = #ACCENT_LISTENERS, 1, -1 do
				if ACCENT_LISTENERS[index] == callback then
					_tableRemove(ACCENT_LISTENERS, index)
				end
			end
		end,
	}
end

function Nova:_registerThemeListener(callback)
	_tableInsert(THEME_LISTENERS, callback)
	return {
		Disconnect = function()
			for index = #THEME_LISTENERS, 1, -1 do
				if THEME_LISTENERS[index] == callback then
					_tableRemove(THEME_LISTENERS, index)
				end
			end
		end,
	}
end

local function resolveAccent(value)
	if _typeof(value) == "Color3" then
		return value
	end
	if _type(value) == "string" then
		if ACCENTS[value] then
			return ACCENTS[value]
		end
		for name, color in _pairs(ACCENTS) do
			if string.lower(name) == string.lower(value) then
				return color
			end
		end
	end
	error("Nova: invalid accent color", 2)
end

local function addCorner(parent, radius)
	local corner = _instanceNew("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = parent
	return corner
end

local function addCircleCorner(parent)
	local corner = _instanceNew("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = parent
	return corner
end

local function addStroke(parent, color, thickness, transparency)
	local stroke = _instanceNew("UIStroke")
	stroke.Color = color
	stroke.Thickness = thickness or 1
	stroke.Transparency = transparency or 0
	stroke.Parent = parent
	return stroke
end

local function addInputPadding(object)
	if not object then
		return nil
	end
	local existing = object:FindFirstChildOfClass("UIPadding")
	if existing then
		existing.PaddingLeft = UDim.new(0, 12)
		return existing
	end
	local padding = _instanceNew("UIPadding")
	padding.PaddingLeft = UDim.new(0, 12)
	padding.PaddingRight = UDim.new(0, 8)
	padding.Parent = object
	return padding
end

local function makeFrame(parent, name, size, position, color, transparency, radius, borderColor, borderThickness)
	local object = _instanceNew("Frame")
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
	local object = _instanceNew("TextLabel")
	object.Name = name
	object.Text = text or ""
	object.Size = size
	object.Position = position
	object.BackgroundTransparency = 1
	object.BorderSizePixel = 0
	object.TextColor3 = color or C.text
	object.TextTransparency = 0
	object.TextSize = textSize or 14
	object.Font = font or FONT_REGULAR
	object.TextXAlignment = xAlignment or Enum.TextXAlignment.Left
	object.TextYAlignment = Enum.TextYAlignment.Center
	object.TextWrapped = false
	object.Active = false
	object.Parent = parent
	return object
end

local function makeTextButton(parent, name, size, position, text)
	local object = _instanceNew("TextButton")
	object.Name = name
	object.Text = text or ""
	object.Size = size
	object.Position = position
	object.BackgroundColor3 = C.white
	object.BackgroundTransparency = 1
	object.BorderSizePixel = 0
	object.TextColor3 = C.text
	object.TextTransparency = 0
	object.TextSize = 14
	object.Font = FONT_REGULAR
	object.TextXAlignment = Enum.TextXAlignment.Center
	object.TextYAlignment = Enum.TextYAlignment.Center
	object.AutoButtonColor = false
	object.Active = true
	object.Parent = parent
	return object
end

local ACTIVE_TWEENS = setmetatable({}, { __mode = "k" })

local function tweenTo(object, goals, duration)
	local tween = TweenService:Create(
		object,
		_tweenInfoNew((duration or 0.2) / ANIMATION_SPEED, Enum.EasingStyle.Cubic, Enum.EasingDirection.Out),
		goals
	)
	ACTIVE_TWEENS[tween] = true
	tween.Completed:Connect(function()
		ACTIVE_TWEENS[tween] = nil
	end)
	return tween
end

local function cancelTween(tween)
	if tween then
		ACTIVE_TWEENS[tween] = nil
		_pcall(function()
			tween:Cancel()
		end)
	end
end

local function cancelAllTweens()
	local tweens = {}
	for tween in _pairs(ACTIVE_TWEENS) do
		_tableInsert(tweens, tween)
	end
	ACTIVE_TWEENS = setmetatable({}, { __mode = "k" })
	for _, tween in _ipairs(tweens) do
		_pcall(function()
			tween:Cancel()
		end)
	end
end

local function formatValue(value, format)
	if _type(format) == "function" then
		return _tostring(format(value))
	end
	if _type(format) == "string" then
		local ok, result = _pcall(string.format, format, value)
		if ok then
			return result
		end
	end
	return _tostring(_mathFloor(value + 0.5))
end

local function rgbToHsv(color)
	local r, g, b = color.R, color.G, color.B
	local maximum = _mathMax(r, g, b)
	local minimum = _mathMin(r, g, b)
	local delta = maximum - minimum
	local hue = 0
	if delta > 0 then
		if maximum == r then
			hue = ((g - b) / delta) % 6
		elseif maximum == g then
			hue = (b - r) / delta + 2
		else
			hue = (r - g) / delta + 4
		end
		hue = hue / 6
		if hue < 0 then
			hue = hue + 1
		end
	end
	local saturation = maximum == 0 and 0 or delta / maximum
	return hue, saturation, maximum
end

local function hsvToRgb(hue, saturation, value)
	hue = (hue % 1 + 1) % 1
	saturation = clamp(saturation, 0, 1)
	value = clamp(value, 0, 1)
	if saturation == 0 then
		return _color3New(value, value, value)
	end
	local sector = _mathFloor(hue * 6)
	local fraction = hue * 6 - sector
	local p = value * (1 - saturation)
	local q = value * (1 - saturation * fraction)
	local t = value * (1 - saturation * (1 - fraction))
	sector = sector % 6
	if sector == 0 then
		return _color3New(value, t, p)
	elseif sector == 1 then
		return _color3New(q, value, p)
	elseif sector == 2 then
		return _color3New(p, value, t)
	elseif sector == 3 then
		return _color3New(p, q, value)
	elseif sector == 4 then
		return _color3New(t, p, value)
	end
	return _color3New(value, p, q)
end

local function colorToHex(color)
	return string.format(
		"#%02X%02X%02X",
		_mathFloor(color.R * 255 + 0.5),
		_mathFloor(color.G * 255 + 0.5),
		_mathFloor(color.B * 255 + 0.5)
	)
end

local function parseHexColor(value)
	if _typeof(value) == "Color3" then
		return value
	end
	if _type(value) ~= "string" then
		return nil
	end
	local hex = value:match("^#?(%x%x%x%x%x%x)$")
	if not hex then
		return nil
	end
	return _color3FromRGB(tonumber(hex:sub(1, 2), 16), tonumber(hex:sub(3, 4), 16), tonumber(hex:sub(5, 6), 16))
end

local function keyName(key)
	if key == nil then
		return "None"
	end
	if _type(key) == "string" then
		return key
	end
	local name = _tostring(key)
	local shortName = name:match("([^.]+)$") or name
	if shortName == "MouseLeftButton" or shortName == "LeftMouseButton" or shortName == "MouseButton1" then
		return "Mouse 1"
	elseif shortName == "MouseRightButton" or shortName == "RightMouseButton" or shortName == "MouseButton2" then
		return "Mouse 2"
	elseif shortName == "MouseMiddleButton" or shortName == "MiddleMouseButton" or shortName == "MouseButton3" then
		return "Mouse 3"
	end
	return shortName
end

local function positionLine(object, x1, y1, x2, y2, thickness)
	local dx = x2 - x1
	local dy = y2 - y1
	local length = _mathSqrt(dx * dx + dy * dy)
	local angle = 90
	if dx ~= 0 then
		angle = math.deg(math.atan(dy / dx))
	end
	object.Size = _udim2FromOffset(length, thickness)
	object.Position = _udim2FromOffset((x1 + x2) / 2 - length / 2, (y1 + y2) / 2 - thickness / 2)
	object.Rotation = angle
end

local function makeLineFrame(parent, x1, y1, x2, y2, color, thickness)
	local line = _instanceNew("Frame")
	line.Name = "VectorLine"
	line.BackgroundColor3 = color
	line.BackgroundTransparency = 0
	line.BorderSizePixel = 0
	line.Active = false
	line.Parent = parent
	positionLine(line, x1, y1, x2, y2, thickness)
	addCorner(line, thickness / 2)
	return line
end

local function setDescendantZIndex(object, value)
	if object:IsA("GuiObject") and (object.ZIndex or 1) < value then
		object.ZIndex = value
	end
	for _, child in _ipairs(object:GetChildren()) do
		setDescendantZIndex(child, value)
	end
end

local function makeVectorIcon(parent, kind, position, color)
	local container = makeFrame(parent, "VectorIcon", _udim2FromOffset(18, 18), position, C.white, 1)
	container.Active = false
	local parts = {}

	local function addPart(object, partKind)
		_tableInsert(parts, { Object = object, Kind = partKind })
		return object
	end

	local function line(x1, y1, x2, y2, thickness)
		local dx = x2 - x1
		local dy = y2 - y1
		local length = _mathSqrt(dx * dx + dy * dy)
		local angle = 90
		if dx ~= 0 then
			angle = math.deg(math.atan(dy / dx))
		end
		local object = _instanceNew("Frame")
		object.Name = "IconLine"
		object.Size = _udim2FromOffset(length, thickness)
		object.Position = _udim2FromOffset((x1 + x2) / 2 - length / 2, (y1 + y2) / 2 - thickness / 2)
		object.Rotation = angle
		object.BackgroundColor3 = color
		object.BackgroundTransparency = 0
		object.BorderSizePixel = 0
		object.Active = false
		object.Parent = container
		addCorner(object, thickness / 2)
		return addPart(object, "fill")
	end

	local function box(x, y, width, height, thickness, filled)
		local object = makeFrame(container, "IconBox", _udim2FromOffset(width, height), _udim2FromOffset(x, y), color, filled and 0 or 1)
		addCorner(object, 2)
		local stroke = addStroke(object, color, thickness, 0)
		if filled then
			addPart(object, "fill")
		end
		addPart(stroke, "stroke")
		return object
	end

	local function circle(x, y, diameter, thickness, filled)
		local object = makeFrame(container, "IconCircle", _udim2FromOffset(diameter, diameter), _udim2FromOffset(x, y), color, filled and 0 or 1)
		addCircleCorner(object)
		local stroke = addStroke(object, color, thickness, 0)
		if filled then
			addPart(object, "fill")
		end
		addPart(stroke, "stroke")
		return object
	end

	local function dot(x, y, diameter)
		local object = makeFrame(container, "IconDot", _udim2FromOffset(diameter, diameter), _udim2FromOffset(x, y), color, 0)
		addCircleCorner(object)
		return addPart(object, "fill")
	end

	if kind == "home" then
		line(3, 9, 9, 3, 1.5)
		line(9, 3, 15, 9, 1.5)
		box(5, 8, 8, 7, 1.5, false)
	elseif kind == "aim" then
		circle(3, 3, 12, 1.4, false)
		line(9, 1, 9, 5, 1.2)
		line(9, 13, 9, 17, 1.2)
		line(1, 9, 5, 9, 1.2)
		line(13, 9, 17, 9, 1.2)
		dot(8, 8, 2)
	elseif kind == "spread" then
		circle(2, 2, 14, 1.2, false)
		dot(8, 8, 2)
		dot(5, 5, 2)
		dot(11, 11, 2)
		dot(11, 4, 2)
		dot(4, 11, 2)
	elseif kind == "trigger" or kind == "bolt" then
		line(10, 2, 5, 10, 1.5)
		line(5, 10, 10, 10, 1.5)
		line(10, 10, 7, 16, 1.5)
		line(7, 16, 14, 7, 1.5)
		line(14, 7, 9, 7, 1.5)
	elseif kind == "hitbox" then
		box(3, 7, 8, 8, 1.3, false)
		box(7, 2, 8, 8, 1.3, false)
		line(3, 7, 7, 2, 1.2)
		line(11, 7, 15, 2, 1.2)
		line(3, 15, 7, 10, 1.2)
		line(11, 15, 15, 10, 1.2)
	elseif kind == "movement" then
		line(2, 9, 16, 9, 1.3)
		line(9, 2, 9, 16, 1.3)
		line(2, 9, 5, 6, 1.2)
		line(2, 9, 5, 12, 1.2)
		line(16, 9, 13, 6, 1.2)
		line(16, 9, 13, 12, 1.2)
		line(9, 2, 6, 5, 1.2)
		line(9, 2, 12, 5, 1.2)
		line(9, 16, 6, 13, 1.2)
		line(9, 16, 12, 13, 1.2)
	elseif kind == "combat" then
		line(3, 14, 14, 3, 1.5)
		line(5, 3, 15, 13, 1.5)
		box(11, 2, 5, 3, 1.2, true)
		dot(3, 13, 2)
	elseif kind == "rage" then
		line(10, 1, 5, 9, 1.6)
		line(5, 9, 10, 9, 1.6)
		line(10, 9, 7, 16, 1.6)
		line(7, 16, 15, 6, 1.6)
		line(15, 6, 10, 6, 1.6)
	elseif kind == "shop" then
		box(3, 6, 12, 9, 1.4, false)
		line(6, 6, 6, 3, 1.3)
		line(6, 3, 12, 3, 1.3)
		line(12, 3, 12, 6, 1.3)
		dot(6, 16, 2)
		dot(12, 16, 2)
	elseif kind == "visuals" then
		line(2, 9, 6, 5, 1.3)
		line(6, 5, 12, 5, 1.3)
		line(12, 5, 16, 9, 1.3)
		line(16, 9, 12, 13, 1.3)
		line(12, 13, 6, 13, 1.3)
		line(6, 13, 2, 9, 1.3)
		circle(6, 6, 6, 1.2, false)
		dot(8, 8, 2)
	elseif kind == "esp" then
		box(2, 2, 14, 14, 1.2, false)
		circle(7, 4, 4, 1.1, false)
		line(9, 8, 9, 12, 1.2)
		line(9, 12, 6, 15, 1.2)
		line(9, 12, 12, 15, 1.2)
	elseif kind == "skybox" then
		circle(11, 2, 5, 1.2, false)
		line(2, 12, 5, 9, 1.3)
		line(5, 9, 9, 9, 1.3)
		line(9, 9, 12, 12, 1.3)
		line(12, 12, 16, 12, 1.3)
		line(2, 12, 2, 15, 1.3)
		line(2, 15, 16, 15, 1.3)
		line(16, 12, 16, 15, 1.3)
	elseif kind == "misc" then
		box(3, 5, 9, 9, 1.3, false)
		line(3, 5, 6, 2, 1.2)
		line(6, 2, 15, 2, 1.2)
		line(15, 2, 12, 5, 1.2)
		line(12, 5, 12, 14, 1.2)
		line(12, 14, 3, 14, 1.2)
		dot(14, 7, 2)
		line(14, 11, 17, 11, 1.2)
	elseif kind == "whitelist" then
		line(9, 2, 15, 5, 1.4)
		line(15, 5, 14, 12, 1.4)
		line(14, 12, 9, 16, 1.4)
		line(9, 16, 4, 12, 1.4)
		line(4, 12, 3, 5, 1.4)
		line(3, 5, 9, 2, 1.4)
		line(6, 9, 8, 11, 1.3)
		line(8, 11, 12, 6, 1.3)
	elseif kind == "skin" then
		circle(2, 3, 12, 1.3, false)
		dot(5, 6, 2)
		dot(9, 4, 2)
		dot(11, 8, 2)
		line(12, 14, 16, 5, 1.5)
		line(14, 15, 17, 13, 1.2)
	elseif kind == "animations" then
		dot(8, 2, 3)
		line(9, 5, 7, 10, 1.4)
		line(7, 10, 3, 14, 1.4)
		line(7, 10, 12, 13, 1.4)
		line(9, 5, 14, 8, 1.4)
		line(9, 5, 13, 3, 1.4)
		line(2, 5, 4, 5, 1.2)
		line(1, 8, 4, 8, 1.2)
	elseif kind == "configs" then
		box(2, 5, 14, 10, 1.3, false)
		line(2, 5, 5, 2, 1.2)
		line(5, 2, 9, 2, 1.2)
		line(9, 2, 11, 5, 1.2)
		line(5, 9, 13, 9, 1.2)
		line(5, 12, 11, 12, 1.2)
	elseif kind == "session" then
		circle(2, 2, 14, 1.3, false)
		line(9, 4, 9, 9, 1.3)
		line(9, 9, 13, 11, 1.3)
		line(3, 16, 6, 13, 1.2)
		line(6, 13, 10, 15, 1.2)
		line(10, 15, 15, 10, 1.2)
	elseif kind == "theme" then
		circle(3, 3, 12, 1.4, false)
		dot(5, 5, 2)
		dot(10, 4, 2)
		dot(12, 9, 2)
		line(6, 12, 11, 12, 1.2)
	elseif kind == "settings" then
		circle(5, 5, 8, 1.3, false)
		for i = 0, 7 do
			local angle = i * math.pi / 4
			line(9 + math.cos(angle) * 6, 9 + math.sin(angle) * 6, 9 + math.cos(angle) * 8, 9 + math.sin(angle) * 8, 1.2)
		end
		dot(8, 8, 2)
	elseif kind == "sliders" then
		for i = 0, 2 do
			local y = 4 + i * 5
			line(2, y, 16, y, 1.2)
			dot(4 + i * 4, y - 1.5, 3)
		end
	else
		circle(3, 3, 12, 1.4, false)
		dot(8, 5, 2)
		line(9, 8, 9, 13, 1.4)
	end

	local icon = { Frame = container, Parts = parts, Kind = kind }
	function icon:SetColor(newColor)
		for _, part in _ipairs(self.Parts) do
			if part.Kind == "stroke" then
				part.Object.Color = newColor
			else
				part.Object.BackgroundColor3 = newColor
			end
		end
	end
	setDescendantZIndex(container, 6)
	return icon
end

local function buildStatTile(parent, window, x, width, value, label, icon, owner)
	local tile = makeFrame(
		parent,
		"StatTile",
		_udim2FromOffset(width, 56),
		_udim2FromOffset(x, 0),
		C.frame,
		0,
		10,
		C.border,
		1
	)
	local iconBackground = makeFrame(
		tile,
		"IconBackground",
		_udim2FromOffset(34, 34),
		_udim2FromOffset(11, 11),
		C.frame:Lerp(window.Accent, 0.15),
		0
	)
	addCircleCorner(iconBackground)
	addStroke(iconBackground, C.border, 1, 0)
	local iconObject = makeVectorIcon(tile, icon or "info", _udim2FromOffset(19, 19), window.Accent)
	local valueLabel = makeLabel(tile, "Value", _tostring(value or ""), _udim2FromOffset(_mathMax(1, width - 66), 24), _udim2FromOffset(56, 7), 18, C.text, FONT_BOLD)
	makeLabel(tile, "Label", _tostring(label or ""), _udim2FromOffset(_mathMax(1, width - 66), 16), _udim2FromOffset(56, 31), 11, C.dim)
	window:_registerAccent(function(accent)
		iconBackground.BackgroundColor3 = C.frame:Lerp(accent, 0.15)
		iconObject:SetColor(accent)
	end, owner)
	setDescendantZIndex(tile, 3)
	return {
		Frame = tile,
		ValueLabel = valueLabel,
		SetValue = function(self, newValue)
			self.ValueLabel.Text = _tostring(newValue)
		end,
	}
end

local function removeOwnedEntries(entries, owners, owned)
	local writeIndex = 1
	for readIndex = 1, #entries do
		if not owned[owners[readIndex]] then
			entries[writeIndex] = entries[readIndex]
			owners[writeIndex] = owners[readIndex]
			writeIndex = writeIndex + 1
		end
	end
	for index = writeIndex, #entries do
		entries[index] = nil
		owners[index] = nil
	end
end

function Window:_own(connection, owner)
	owner = owner or false
	_tableInsert(self._connections, connection)
	_tableInsert(self._connectionOwners, owner)
	return connection
end

function Window:_playClick()
	if _type(self.OnClick) == "function" then
		_pcall(self.OnClick)
	end
end

function Window:_watchClickTarget(object)
	if not object then
		return
	end
	self._clickConnected = self._clickConnected or setmetatable({}, { __mode = "k" })
	if self._clickConnected[object] then
		return
	end
	if object:IsA("TextButton") then
		self._clickConnected[object] = true
		object.Activated:Connect(function()
			self:_playClick()
		end)
	elseif object:IsA("TextBox") then
		self._clickConnected[object] = true
		object.Focused:Connect(function()
			self:_playClick()
		end)
	elseif object:IsA("GuiObject") and object.Active then
		self._clickConnected[object] = true
		object.InputBegan:Connect(function(input)
			if object.Active and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
				self:_playClick()
			end
		end)
	end
end

function Window:_installClickSounds()
	self._clickConnected = self._clickConnected or setmetatable({}, { __mode = "k" })
	if self.ScreenGui.DescendantAdded then
		self:_own(self.ScreenGui.DescendantAdded:Connect(function(object)
			self:_watchClickTarget(object)
		end))
	end
	if self.ScreenGui.GetDescendants then
		for _, object in _ipairs(self.ScreenGui:GetDescendants()) do
			self:_watchClickTarget(object)
		end
	end
end

function Window:_removeListeners(owned)
	owned = owned or {}
	removeOwnedEntries(self._accentListeners, self._accentOwners, owned)
	removeOwnedEntries(self._resetCallbacks, self._resetOwners, owned)
	removeOwnedEntries(self._visibilityCallbacks, self._visibilityOwners, owned)
	removeOwnedEntries(self._fpsCallbacks, self._fpsOwners, owned)
	removeOwnedEntries(self._tabCallbacks, self._tabOwners, owned)
	removeOwnedEntries(self._sessionCallbacks, self._sessionOwners, owned)
	removeOwnedEntries(self._moduleCallbacks, self._moduleOwners, owned)
	removeOwnedEntries(self._animators, self._animatorOwners, owned)
	for index = #self._connections, 1, -1 do
		if owned[self._connectionOwners[index]] then
			local connection = self._connections[index]
			_pcall(function() connection:Disconnect() end)
			_tableRemove(self._connections, index)
			_tableRemove(self._connectionOwners, index)
		end
	end
end

function Window:_registerAccent(callback, owner)
	owner = owner or false
	if self._suspendListeners then
		return
	end
	_tableInsert(self._accentListeners, callback)
	_tableInsert(self._accentOwners, owner)
	callback(self.Accent)
end

function Window:IsVisible()
	return not self._closed
		and not self._minimized
		and self.Frame ~= nil
		and self.Frame.Visible == true
		and (self.ScreenGui == nil or self.ScreenGui.Enabled ~= false)
end

function Window:_registerVisibilityCallback(callback, owner)
	owner = owner or false
	_tableInsert(self._visibilityCallbacks, callback)
	_tableInsert(self._visibilityOwners, owner)
	_pcall(callback, self:IsVisible())
end

function Window:_notifyVisibilityChanged()
	for _, callback in _ipairs(self._visibilityCallbacks) do
		_pcall(callback, self:IsVisible())
	end
end

function Window:_registerFPSCallback(callback, owner)
	owner = owner or false
	_tableInsert(self._fpsCallbacks, callback)
	_tableInsert(self._fpsOwners, owner)
end

function Window:_updateFPS()
	local frames = self._fpsFrames
	local elapsed = self._fpsElapsed
	self._fpsFrames = 0
	self._fpsElapsed = 0
	if self._closed or not self:IsVisible() or frames == 0 or elapsed <= 0 then
		return
	end
	local measuredFPS = frames / elapsed
	local frameMs = elapsed * 1000 / frames
	self._fpsValue = measuredFPS
	self.FPSLabel.Text = _tostring(_mathFloor(measuredFPS + 0.5)) .. " FPS"
	for _, callback in _ipairs(self._fpsCallbacks) do
		callback(measuredFPS, frameMs)
	end
end

function Window:_scheduleFPSUpdate()
	if self._closed or self._fpsUpdateScheduled then
		return
	end
	self._fpsUpdateScheduled = true
	task.delay(0.25, function()
		self._fpsUpdateScheduled = false
		if self._closed or not self:IsVisible() then
			return
		end
		self:_updateFPS()
		self:_scheduleFPSUpdate()
	end)
end

function Window:_registerTabCallback(callback, owner)
	owner = owner or false
	_tableInsert(self._tabCallbacks, callback)
	_tableInsert(self._tabOwners, owner)
	callback(self.CurrentTab)
end

function Window:_notifyTabChanged()
	for _, callback in _ipairs(self._tabCallbacks) do
		callback(self.CurrentTab)
	end
end

function Window:GetSessionTime()
	local elapsed = _mathMax(0, _osClock() - self._sessionStartedAt)
	local totalSeconds = _mathFloor(elapsed)
	return string.format("%02d:%02d", _mathFloor(totalSeconds / 60), totalSeconds % 60)
end

function Window:_registerSessionCallback(callback, owner)
	owner = owner or false
	_tableInsert(self._sessionCallbacks, callback)
	_tableInsert(self._sessionOwners, owner)
	callback(self:GetSessionTime())
end

function Window:_activeModuleCount()
	local count = 0
	for _, tab in _ipairs(self.Tabs) do
		if tab.ModuleEnabled then
			count = count + 1
		end
	end
	return count
end

function Window:_notifyModuleChanged()
	local count = self:_activeModuleCount()
	for _, callback in _ipairs(self._moduleCallbacks) do
		callback(count)
	end
end

function Window:_registerModuleCallback(callback, owner)
	owner = owner or false
	_tableInsert(self._moduleCallbacks, callback)
	_tableInsert(self._moduleOwners, owner)
	callback(self:_activeModuleCount())
end

function Window:_registerResetCallback(callback, owner)
	owner = owner or false
	if self._suspendListeners then
		return
	end
	_tableInsert(self._resetCallbacks, callback)
	_tableInsert(self._resetOwners, owner)
end

function Window:ResetSettings()
	self:SetAccent(ACCENTS.Violet)
	for _, callback in _ipairs(self._resetCallbacks) do
		callback()
	end
end

function Window:_refreshAccentListeners()
	for _, callback in _ipairs(self._accentListeners) do
		_pcall(callback, self.Accent)
	end
	for _, callback in _ipairs(ACCENT_LISTENERS) do
		_pcall(callback, self.Accent)
	end
end

function Window:_notifyAccent(color)
	color = resolveAccent(color)
	local previous = self._accentNotificationColor
	if previous and colorEquals(previous, color) then
		return
	end
	self._accentNotificationColor = color
	self.Accent = color
	if previous and not colorEquals(previous, color) then
		applyColorMapToRoots({ { from = previous, to = color } })
	end
	self:_refreshAccentListeners()
end

function Window:SetAccent(accent, silent)
	local color = resolveAccent(accent)
	if self._accentDriver then
		self._accentDriver.BackgroundColor3 = color
	end
	self:_notifyAccent(color)
	if not silent and _type(self.OnAccentChanged) == "function" then
		_pcall(self.OnAccentChanged, color)
	end
	return color
end

function Window:SetTheme(palette)
	palette = normalizeTheme(palette)
	local oldPalette = paletteSnapshot()
	local oldAccent = self.Accent
	local newAccent = oldAccent
	if palette.Accent ~= nil then
		local color = parseHexColor(palette.Accent)
		if color then
			newAccent = color
		else
			local ok, resolved = _pcall(resolveAccent, palette.Accent)
			if ok then
				newAccent = resolved
			end
		end
	end
	for key, value in _pairs(palette) do
		local color = parseHexColor(value)
		if key ~= "Accent" and color then
			C[key] = color
			palette[key] = color
		end
	end
	palette.Accent = newAccent
	local accentMapHandled = self._accentNotificationColor ~= nil and not colorEquals(self._accentNotificationColor, newAccent)
	applyColorMapToRoots(makeThemeMap(oldPalette, paletteSnapshot(), nil, nil))
	self:SetAccent(newAccent, true)
	if not accentMapHandled and not colorEquals(oldAccent, newAccent) then
		applyColorMapToRoots({ { from = oldAccent, to = newAccent } })
	end
	if self.Frame then
		self.Frame.BackgroundColor3 = C.bg
	end
	if self.Sidebar then
		self.Sidebar.BackgroundColor3 = C.sidebar
	end
	if self.TabScroll then
		self.TabScroll.ScrollBarImageColor3 = C.track
	end
	if self.HeaderTitle then
		self.HeaderTitle.TextColor3 = C.text
	end
	if self.HeaderSubtitle then
		self.HeaderSubtitle.TextColor3 = C.dim
	end
	if self.FPSLabel then
		self.FPSLabel.TextColor3 = C.dim
	end
	for _, tab in _ipairs(self.Tabs) do
		if tab.Page then
			tab.Page.ScrollBarImageColor3 = C.track
		end
		tab:Refresh()
		for _, card in _ipairs(tab.Cards) do
			if card.Frame then
				card.Frame.BackgroundColor3 = C.card
				for _, child in _ipairs(card.Frame:GetChildren()) do
					if child:IsA("UIStroke") then
						child.Color = C.border
					end
				end
			end
		end
	end
	for _, callback in _ipairs(THEME_LISTENERS) do
		_pcall(callback, palette)
	end
	if colorEquals(oldAccent, newAccent) then
		self:_refreshAccentListeners()
	end
	return self
end

function Window:SetBackground(name, customPath)
	if not self.Frame then
		return self
	end
	if not self._backgroundFrame then
		self._backgroundFrame = makeFrame(self.Frame, "Background", _udim2FromScale(1, 1), _udim2FromOffset(0, 0), C.bg, 0, 16)
		self._backgroundFrame.ClipsDescendants = true
		self._backgroundFrame.ZIndex = 0
		self._backgroundImage = _instanceNew("ImageLabel")
		self._backgroundImage.Name = "BackgroundImage"
		self._backgroundImage.Size = _udim2FromScale(1, 1)
		self._backgroundImage.BackgroundTransparency = 1
		self._backgroundImage.ImageTransparency = 0
		self._backgroundImage.ScaleType = Enum.ScaleType.Crop
		self._backgroundImage.Parent = self._backgroundFrame
		self._backgroundImage.ZIndex = 0
		self._backgroundGradient = _instanceNew("UIGradient")
		self._backgroundGradient.Parent = self._backgroundFrame
		self._backgroundShade = makeFrame(self._backgroundFrame, "BackgroundShade", _udim2FromScale(1, 1), _udim2FromOffset(0, 0), _color3FromRGB(12, 13, 18), 0.45)
		self._backgroundShade.ZIndex = 1
		self._backgroundShade.Visible = false
	end
	cancelTween(self._backgroundTween)
	self._backgroundTween = nil
	self._backgroundFrame.Visible = false
	self._backgroundImage.Visible = false
	self._backgroundShade.Visible = false
	if not name or name == "None" then
		self.Frame.BackgroundTransparency = 0
		if self.Sidebar then self.Sidebar.BackgroundTransparency = 0 end
		return self
	end
	local presets = {
		Galaxy = { colors = { _color3FromRGB(8, 6, 24), _color3FromRGB(48, 24, 96), _color3FromRGB(14, 10, 40) }, spin = true },
		Nebula = { colors = { _color3FromRGB(30, 8, 48), _color3FromRGB(96, 24, 120), _color3FromRGB(16, 10, 32) }, spin = true },
		Aurora = { colors = { _color3FromRGB(6, 26, 30), _color3FromRGB(20, 96, 84), _color3FromRGB(10, 20, 46) }, spin = true },
		Sunset = { colors = { _color3FromRGB(40, 16, 60), _color3FromRGB(200, 80, 60), _color3FromRGB(255, 150, 90) }, spin = false },
		Samurai = { colors = { _color3FromRGB(16, 8, 8), _color3FromRGB(96, 16, 16), _color3FromRGB(40, 10, 10) }, spin = false },
		Candy = { colors = { _color3FromRGB(60, 16, 56), _color3FromRGB(220, 90, 170), _color3FromRGB(120, 70, 200) }, spin = true },
	}
	local image
	if name == "Custom" then
		local rawPath = _tostring(customPath or "")
		local text = rawPath:gsub("\\", "/")
		local id = text:match("rbxassetid://(%d+)") or text:match("^%s*(%d+)%s*$")
		if id then
			image = "rbxassetid://" .. id
		else
			local getAsset = getcustomasset or getsynasset
			if getAsset and text ~= "" then
				local relative = text:gsub("^%./", ""):gsub("^/+", ""):gsub("^workspace/", "")
				local candidates = { relative }
				if relative ~= text then _tableInsert(candidates, text) end
				if rawPath ~= text then _tableInsert(candidates, rawPath) end
				if not relative:match("^vavilon_bg/") then
					_tableInsert(candidates, "vavilon_bg/" .. relative)
				end
				local tried = {}
				for _, candidate in _ipairs(candidates) do
					if candidate ~= "" and not tried[candidate] then
						tried[candidate] = true
						local ok, content = _pcall(getAsset, candidate)
						if ok and _type(content) == "string" and content ~= "" then
							image = content
							break
						end
					end
				end
			end
		end
	else
		local preset = presets[name]
		if not preset then return self end
		local keys = {}
		for index, color in _ipairs(preset.colors) do
			_tableInsert(keys, ColorSequenceKeypoint.new((index - 1) / _mathMax(#preset.colors - 1, 1), color))
		end
		self._backgroundGradient.Color = ColorSequence.new(keys)
		self._backgroundGradient.Rotation = 90
		self._backgroundFrame.Visible = true
		if preset.spin then
			self._backgroundTween = TweenService:Create(self._backgroundGradient, _tweenInfoNew(26, Enum.EasingStyle.Linear, Enum.EasingDirection.Out, -1, false, 0), { Rotation = 360 })
			self._backgroundTween:Play()
			if not self:IsVisible() then
				_pcall(function() self._backgroundTween:Pause() end)
			end
		end
	end
	if image then
		self._backgroundImage.Image = image
		self._backgroundImage.ImageTransparency = 0
		self._backgroundImage.Visible = true
		self._backgroundShade.BackgroundTransparency = 0.45
		self._backgroundShade.Visible = true
		self._backgroundFrame.Visible = true
	end
	if self._backgroundFrame.Visible then
		self.Frame.BackgroundTransparency = 0.25
		if self.Sidebar then self.Sidebar.BackgroundTransparency = 0.45 end
	end
	return self
end

function Window:GetAccent()
	return self.Accent
end

-------------------------------------------------------------------------------
-- Док вкладок: ширины кнопок известны заранее, поэтому позиция плашки точная
-------------------------------------------------------------------------------
function Window:_dockWidth()
	local width = 0
	for index, tab in _ipairs(self.Tabs) do
		width = width + tab._width + (index > 1 and DOCK_GAP or 0)
	end
	return width
end

function Window:_tabOffset(target)
	local x = 0
	for _, tab in _ipairs(self.Tabs) do
		if tab == target then
			return x
		end
		x = x + tab._width + DOCK_GAP
	end
	return x
end

function Window:_layoutDock()
	if not self.TabScroll then
		return
	end
	local total = self:_dockWidth()
	self.TabList.Size = _udim2FromOffset(total, DOCK_HEIGHT)
	self.TabHolder.Size = _udim2FromOffset(total, DOCK_HEIGHT)
	self.TabHolder.Position = _udim2FromOffset(_mathMax(0, _mathFloor((self._dockViewport - total) / 2)), 0)
	self.TabScroll.CanvasSize = _udim2FromOffset(total, 0)
	self:_positionActiveTabMarker(true)
end

function Window:_positionActiveTabMarker(instant)
	if not self.ActivePill or not self.ActiveStripe or not self.CurrentTab or not self.TabScroll then
		return
	end
	if not self:IsVisible() then
		instant = true
	end
	local tab = self.CurrentTab
	local x = self:_tabOffset(tab)
	local pillPosition = _udim2FromOffset(x, (DOCK_HEIGHT - 34) / 2)
	local pillSize = _udim2FromOffset(tab._width, 34)
	local stripePosition = _udim2FromOffset(x + tab._width / 2 - 11, DOCK_HEIGHT - 6)
	cancelTween(self._pillTween)
	cancelTween(self._stripeTween)
	if instant then
		self.ActivePill.Position = pillPosition
		self.ActivePill.Size = pillSize
		self.ActiveStripe.Position = stripePosition
	else
		self._pillTween = tweenTo(self.ActivePill, { Position = pillPosition, Size = pillSize }, 0.26)
		self._stripeTween = tweenTo(self.ActiveStripe, { Position = stripePosition }, 0.32)
		self._pillTween:Play()
		self._stripeTween:Play()
	end
end

function Window:_revealTab(tab)
	if not self.TabScroll or not tab then
		return
	end
	local viewport = self._dockViewport
	local x = self:_tabOffset(tab) + self.TabHolder.Position.X.Offset
	local current = self.TabScroll.CanvasPosition.X
	local target = current
	if x < current + 24 then
		target = x - 24
	elseif x + tab._width > current + viewport - 24 then
		target = x + tab._width - viewport + 24
	end
	target = clamp(target, 0, _mathMax(0, self:_dockWidth() - viewport))
	cancelTween(self._dockTween)
	if self:IsVisible() then
		self._dockTween = tweenTo(self.TabScroll, { CanvasPosition = _v2New(target, 0) }, 0.28)
		self._dockTween:Play()
	else
		self.TabScroll.CanvasPosition = _v2New(target, 0)
	end
end

function Window:SelectTab(tab, instant)
	if _type(tab) == "number" then
		tab = self.Tabs[tab]
	end
	if not tab then
		return
	end
	local changed = self.CurrentTab ~= tab
	self:_closePopup()
	self.CurrentTab = tab
	self:_revealTab(tab)
	for _, item in _ipairs(self.Tabs) do
		item.Selected = item == tab
		item.Page.Visible = item.Selected
		item:Refresh()
	end
	self.HeaderTitle.Text = tab.Title or tab.Name
	self.HeaderSubtitle.Text = tab.Subtitle or ""
	self:_positionActiveTabMarker(instant)
	self:_notifyTabChanged()
	if changed and not instant and self:IsVisible() then
		self:_animateTab(tab)
	end
end

function Window:SetVisible(visible)
	if self._closed then
		return
	end
	local nextVisible = not not visible
	if not nextVisible then
		self:_closePopup()
	end
	self.Frame.Visible = nextVisible
	if not nextVisible then
		self._fpsFrames = 0
		self._fpsElapsed = 0
		cancelAllTweens()
		if self._backgroundTween then
			_pcall(function() self._backgroundTween:Pause() end)
		end
	elseif self._backgroundTween then
		_pcall(function() self._backgroundTween:Play() end)
	end
	self:_notifyVisibilityChanged()
end

function Window:ToggleVisible()
	self:SetVisible(not self.Frame.Visible)
end

function Window:ToggleMinimize()
	if self._closed then
		return
	end
	self._minimized = not self._minimized
	self:_closePopup()
	self.Sidebar.Visible = not self._minimized
	self.Workspace.Visible = not self._minimized
	self._dockShadow.Visible = not self._minimized
	self.MinimizeButton.Text = ""
	self:_notifyVisibilityChanged()
	local height = self._minimized and HEADER_HEIGHT or DESIGN_HEIGHT
	if not self:IsVisible() then
		self.Frame.Size = _udim2FromOffset(DESIGN_WIDTH, height)
		return
	end
	local tween = tweenTo(self.Frame, { Size = _udim2FromOffset(DESIGN_WIDTH, height) }, 0.22)
	tween:Play()
end

function Window:PlayTestSound()
	if self._closed then
		return
	end
	local sound
	local ok = _pcall(function()
		sound = _instanceNew("Sound")
		sound.Name = "VavilonTestSound"
		sound.SoundId = "rbxassetid://1841867652"
		sound.Volume = 0.35
		sound.Parent = workspace
		sound:Play()
	end)
	if not ok then
		if sound then
			_pcall(function()
				sound:Destroy()
			end)
		end
		self:Toast("Audio unavailable", C.dim)
		return
	end
	if sound.Ended then
		sound.Ended:Connect(function()
			sound:Destroy()
		end)
	end
	task.delay(2, function()
		if sound.Parent then
			sound:Destroy()
		end
	end)
	self:Toast("Test sound played", C.green)
end

function Window:Toast(text, color)
	if self._closed or not self:IsVisible() then
		return
	end
	color = color and resolveAccent(color) or self.Accent
	local width = 300
	local finalPosition = _udim2New(1, -width - 18, 1, -62)
	local hiddenPosition = _udim2New(1, -18, 1, -62)
	local toast = makeFrame(
		self.Root,
		"Toast",
		_udim2FromOffset(width, 44),
		hiddenPosition,
		C.toast,
		0,
		12,
		C.border,
		1
	)
	toast.ZIndex = 1000
	local icon = makeFrame(toast, "Icon", _udim2FromOffset(20, 20), _udim2FromOffset(12, 12), color, 0)
	addCircleCorner(icon)
	icon.ZIndex = 1001
	local toastText = makeLabel(toast, "Text", _tostring(text), _udim2FromOffset(width - 58, 44), _udim2FromOffset(42, 0), 14, C.text)
	toastText.ZIndex = 1002
	toastText.TextTransparency = 0
	toastText.TextColor3 = C.text
	local enter = tweenTo(toast, { Position = finalPosition }, 0.35)
	enter:Play()
	task.delay(3.2, function()
		if not toast.Parent then
			return
		end
		if not self:IsVisible() then
			toast:Destroy()
			return
		end
		local exit = tweenTo(toast, { Position = hiddenPosition }, 0.35)
		exit:Play()
		task.delay(0.35, function()
			toast:Destroy()
		end)
	end)
end

-------------------------------------------------------------------------------
-- Новое API: масштаб, аниматоры превью, частицы, скорость анимаций, Жнец
-------------------------------------------------------------------------------
function Window:_computeScale(viewport)
	local width, height = DESIGN_WIDTH, DESIGN_HEIGHT
	if self._reaperEnabled then
		width, height = width + REAPER_MARGIN * 2, height + 110
	end
	local scale = _mathMin(1, viewport.X / width, viewport.Y / height)
	if scale <= 0 then
		scale = 1
	end
	return scale
end

function Window:_addAnimator(callback, tab, owner)
	_tableInsert(self._animators, { Callback = callback, Tab = tab })
	_tableInsert(self._animatorOwners, owner or false)
end

function Window:_animate(deltaTime)
	local now = _osClock()
	for _, animator in _ipairs(self._animators) do
		if not animator.Tab or animator.Tab == self.CurrentTab then
			local ok, err = _pcall(animator.Callback, deltaTime, now)
			if not ok and not animator.Warned then
				animator.Warned = true
				warn("Nova animator:", err)
			end
		end
	end
end

function Window:SetParticles(enabled)
	self._particlesEnabled = not not enabled
	if self._particleLayer then
		self._particleLayer.Visible = self._particlesEnabled
	end
	return self
end

function Window:SetAnimationSpeed(speed)
	ANIMATION_SPEED = clamp(tonumber(speed) or 1, 0.25, 3)
	return self
end

function Window:SetReaper(enabled)
	self._reaperEnabled = not not enabled
	if self._reaper then
		if self._reaperEnabled and self:IsVisible() then
			self._reaper:Show()
		else
			self._reaper:Hide()
		end
	end
	return self
end

-- Превью узнают значения контролов по их названиям, поэтому main.lua менять не нужно.
function Window:_feed(tab, kind, label, value, minimum, maximum)
	local key = _tostring(label or "")
	local lower = string.lower(key)
	if kind == "toggle" and (lower:find("particle", 1, true) or key:find("астиц", 1, true)) then
		self:SetParticles(value)
	elseif kind == "slider" and (lower:find("animation speed", 1, true) or key:find("корость анимац", 1, true)) then
		self:SetAnimationSpeed(value)
	end
	if not tab then
		return
	end
	local id = kind .. ":" .. lower
	if not tab._values[id] then
		_tableInsert(tab._valueKeys, id)
	end
	tab._values[id] = { kind, lower, value, minimum, maximum }
	for _, preview in _ipairs(tab._previews) do
		_pcall(preview.Feed, preview, kind, lower, value, minimum, maximum)
	end
end

function Window:_stopVisualLoops()
	for _, connection in _ipairs(self._visualConnections) do
		_pcall(function()
			connection:Disconnect()
		end)
	end
	self._visualConnections = {}
	self._fpsFrames = 0
	self._fpsElapsed = 0
end

function Window:_startVisualLoops()
	if self._closed or not self:IsVisible() or #self._visualConnections > 0 then
		return
	end
	_tableInsert(self._visualConnections, RunService.RenderStepped:Connect(function(deltaTime)
		if self._closed or not self:IsVisible() or deltaTime <= 0 then
			return
		end
		self._fpsFrames = self._fpsFrames + 1
		self._fpsElapsed = self._fpsElapsed + deltaTime
		self:_animate(deltaTime)
	end))
	_tableInsert(self._visualConnections, RunService.Heartbeat:Connect(function()
		if self._closed or not self:IsVisible() then
			return
		end
		local second = _mathFloor(_mathMax(0, _osClock() - self._sessionStartedAt))
		if second ~= self._lastSessionSecond then
			self._lastSessionSecond = second
			local sessionTime = self:GetSessionTime()
			for _, callback in _ipairs(self._sessionCallbacks) do
				callback(sessionTime)
			end
		end
		local currentCamera = _workspace.CurrentCamera
		local currentViewport = currentCamera and currentCamera.ViewportSize
		if currentViewport and currentViewport ~= self._viewport and not self._dragging then
			self._viewport = currentViewport
			local nextScale = self:_computeScale(currentViewport)
			self._scale = nextScale
			self.UIScale.Scale = nextScale
			self.Frame.AnchorPoint = _v2New(0.5, 0.5)
			self.Frame.Position = _udim2FromScale(0.5, 0.5)
		end
	end))
	self:_scheduleFPSUpdate()
end

function Window:Destroy()
	if self._closed then
		return
	end
	self:_closePopup()
	if self._reaper then
		self._reaper:Stop()
	end
	self._closed = true
	self:_stopVisualLoops()
	cancelAllTweens()
	cancelTween(self._backgroundTween)
	self._backgroundTween = nil
	for _, tab in _ipairs(self.Tabs) do
		for _, card in _ipairs(tab.Cards) do
			for _, keybind in _ipairs(card._keybinds or {}) do
				_pcall(function()
					keybind:StopListening()
				end)
			end
		end
	end
	for _, connection in _ipairs(self._connections) do
		_pcall(function()
			connection:Disconnect()
		end)
	end
	if self.ScreenGui then
		Nova:UnregisterThemeRoot(self.ScreenGui)
		self.ScreenGui:Destroy()
	end
end

-------------------------------------------------------------------------------
-- Вспомогательное
-------------------------------------------------------------------------------
local TextService = game:GetService("TextService")

local function measureText(text, size)
	local ok, bounds = _pcall(function()
		return TextService:GetTextSize(text, size, FONT_REGULAR, _v2New(1000, 100))
	end)
	if ok and bounds and bounds.X > 0 then
		return math.ceil(bounds.X)
	end
	local length = (utf8 and utf8.len(text)) or #text
	return math.ceil(length * size * 0.56)
end

local function has(text, ...)
	for index = 1, select("#", ...) do
		if string.find(text, (select(index, ...)), 1, true) then
			return true
		end
	end
	return false
end

-------------------------------------------------------------------------------
-- Всплывающие списки живут в отдельном слое над окном: карточки, прокрутка и
-- ClipsDescendants их не обрезают, и они всегда поверх остальных элементов.
-------------------------------------------------------------------------------
local function adoptPopup(window, popup, anchor)
	popup.Parent = window.PopupLayer
	popup.Visible = false
	popup.ZIndex = 10
	local scale = _instanceNew("UIScale")
	scale.Name = "PopupScale"
	scale.Parent = popup
	anchor.Destroying:Connect(function()
		popup:Destroy()
	end)
	return popup
end

local function pointInside(object, point)
	local position, size = object.AbsolutePosition, object.AbsoluteSize
	return point.X >= position.X and point.X <= position.X + size.X
		and point.Y >= position.Y and point.Y <= position.Y + size.Y
end

function Window:_closePopup()
	local info = self._popupInfo
	self._popupInfo = nil
	if info then
		info.Popup.Visible = false
	end
end

function Window:_openPopup(popup, anchor, alignRight)
	self:_closePopup()
	local scale = self.UIScale.Scale
	local popupScale = popup:FindFirstChild("PopupScale")
	if popupScale then
		popupScale.Scale = scale
	end
	local origin = self.PopupLayer.AbsolutePosition
	local view = self.PopupLayer.AbsoluteSize
	local width, height = popup.Size.X.Offset * scale, popup.Size.Y.Offset * scale
	local left = anchor.AbsolutePosition.X - origin.X
	local top = anchor.AbsolutePosition.Y - origin.Y
	local x = alignRight and (left + anchor.AbsoluteSize.X - width) or left
	local y = top + anchor.AbsoluteSize.Y + 6 * scale
	if y + height > view.Y - 8 and top - height - 6 * scale >= 8 then
		y = top - height - 6 * scale
	end
	x = clamp(x, 8, _mathMax(8, view.X - width - 8))
	popup.Position = _udim2FromOffset(x, y)
	popup.Visible = true
	self._popupInfo = { Popup = popup, Anchor = anchor }
end

function Window:_togglePopup(popup, anchor, alignRight)
	if popup.Visible then
		self:_closePopup()
		popup.Visible = false
	else
		self:_openPopup(popup, anchor, alignRight)
	end
end

-------------------------------------------------------------------------------
-- Карточки: мягкий градиент, подсветка границы при наведении, появление
-------------------------------------------------------------------------------
local function attachCardEffects(window, frame)
	local stroke = frame:FindFirstChildOfClass("UIStroke")
	local gradient = _instanceNew("UIGradient")
	gradient.Rotation = 90
	gradient.Color = ColorSequence.new(_color3New(1, 1, 1), _color3FromRGB(212, 212, 230))
	gradient.Parent = frame
	local hoverTween
	local function glow(on)
		cancelTween(hoverTween)
		hoverTween = tweenTo(stroke, { Color = on and C.border:Lerp(window.Accent, 0.7) or C.border }, 0.22)
		hoverTween:Play()
	end
	frame.MouseEnter:Connect(function()
		glow(true)
	end)
	frame.MouseLeave:Connect(function()
		glow(false)
	end)
end

-- Выезд на 10px снизу + растворение шторки цвета фона (fade-in), по очереди.
function Window:_animateTab(tab)
	for index, card in _ipairs(tab.Cards) do
		local frame = card.Frame
		if frame and frame.Parent then
			local old = frame:FindFirstChild("Veil")
			if old then
				old:Destroy()
			end
			local veil = makeFrame(frame, "Veil", _udim2FromScale(1, 1), _udim2FromOffset(0, 0), C.bg, 0, 12)
			veil.ZIndex = 40
			local delayTime = (index - 1) * 0.05 / ANIMATION_SPEED
			local info = _tweenInfoNew(0.38 / ANIMATION_SPEED, Enum.EasingStyle.Quint, Enum.EasingDirection.Out, 0, false, delayTime)
			frame.Position = _udim2FromOffset(0, 10)
			TweenService:Create(frame, info, { Position = _udim2FromOffset(0, 0) }):Play()
			local stroke = frame:FindFirstChildOfClass("UIStroke")
			if stroke then
				stroke.Transparency = 1
				TweenService:Create(stroke, info, { Transparency = 0 }):Play()
			end
			local fade = TweenService:Create(veil, info, { BackgroundTransparency = 1 })
			fade.Completed:Connect(function()
				veil:Destroy()
			end)
			fade:Play()
		end
	end
end

-------------------------------------------------------------------------------
-- Фоновые частицы
-------------------------------------------------------------------------------
local function createParticles(window)
	local layer = makeFrame(window.Frame, "Particles", _udim2FromScale(1, 1), _udim2FromOffset(0, 0), C.white, 1)
	layer.ZIndex = 1
	local rng = Random.new(11)
	local dots, links = {}, {}
	for index = 1, 34 do
		local view = makeFrame(layer, "Particle", _udim2FromOffset(3, 3), _udim2FromOffset(0, 0), window.Accent, 0.45)
		addCircleCorner(view)
		local angle, speed = rng:NextNumber(0, math.pi * 2), rng:NextNumber(7, 19)
		dots[index] = {
			View = view,
			X = rng:NextNumber(0, DESIGN_WIDTH),
			Y = rng:NextNumber(0, DESIGN_HEIGHT),
			VX = math.cos(angle) * speed,
			VY = math.sin(angle) * speed,
		}
		view.Position = _udim2FromOffset(dots[index].X, dots[index].Y)
	end
	for index = 1, 40 do
		local link = makeLineFrame(layer, 0, 0, 1, 0, window.Accent, 1)
		link.Name = "ParticleLink"
		link.Visible = false
		links[index] = link
	end
	window:_registerAccent(function(accent)
		for _, dot in _ipairs(dots) do
			dot.View.BackgroundColor3 = accent
		end
		for _, link in _ipairs(links) do
			link.BackgroundColor3 = accent
		end
	end)
	window:_addAnimator(function(deltaTime)
		if not layer.Visible then
			return
		end
		local step = _mathMin(deltaTime, 0.05)
		for _, dot in _ipairs(dots) do
			dot.X = (dot.X + dot.VX * step) % DESIGN_WIDTH
			dot.Y = (dot.Y + dot.VY * step) % DESIGN_HEIGHT
			dot.View.Position = _udim2FromOffset(dot.X - 1.5, dot.Y - 1.5)
		end
		local used = 0
		for i = 1, #dots do
			local a = dots[i]
			for j = i + 1, #dots do
				if used >= #links then
					break
				end
				local b = dots[j]
				local dx, dy = b.X - a.X, b.Y - a.Y
				local distance = _mathSqrt(dx * dx + dy * dy)
				if distance < 96 then
					used = used + 1
					local link = links[used]
					positionLine(link, a.X, a.Y, b.X, b.Y, 1)
					link.BackgroundTransparency = 0.8 + 0.2 * distance / 96
					link.Visible = true
				end
			end
		end
		for i = used + 1, #links do
			links[i].Visible = false
		end
	end)
	return layer
end

-------------------------------------------------------------------------------
local REAPER_COLORS = {
	ink0 = _color3FromRGB(10, 10, 14),
	ink1 = _color3FromRGB(20, 20, 24),
	ink2 = _color3FromRGB(34, 35, 42),
	ink3 = _color3FromRGB(52, 54, 66),
	hatchDim = _color3FromRGB(168, 172, 184),
	hatchBright = _color3FromRGB(210, 213, 224),
	bone = _color3FromRGB(196, 190, 176),
	boneMid = _color3FromRGB(158, 152, 138),
	boneDark = _color3FromRGB(104, 98, 86),
	boneShadow = _color3FromRGB(52, 48, 42),
	void = _color3FromRGB(2, 2, 4),
	wood = _color3FromRGB(35, 25, 22),
	woodLight = _color3FromRGB(62, 46, 36),
	rope = _color3FromRGB(120, 104, 78),
	metal = _color3FromRGB(75, 80, 95),
	metalBright = _color3FromRGB(146, 154, 172),
}

local function buildReaper(window, root)
	local LAYER_W = 360
	local LAYER_H = DESIGN_HEIGHT + 110

	local function makeLayer(name, zindex)
		local f = _instanceNew("Frame")
		f.Name = name
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Size = _udim2FromOffset(LAYER_W, LAYER_H)
		f.Position = _udim2FromOffset(0, 0)
		f.BackgroundColor3 = C.white
		f.BackgroundTransparency = 1
		f.BorderSizePixel = 0
		f.ZIndex = zindex
		f.Parent = root
		return f
	end

	local backLayer = makeLayer("ReaperBack", 1)
	local frontLayer = makeLayer("ReaperFront", 4)

	local backScale = _instanceNew("UIScale")
	backScale.Scale = 1
	backScale.Parent = backLayer
	local frontScale = _instanceNew("UIScale")
	frontScale.Scale = 1
	frontScale.Parent = frontLayer

	local function group(parent, name, ax, ay, x, y, w, h)
		local f = _instanceNew("Frame")
		f.Name = name
		f.AnchorPoint = Vector2.new(ax, ay)
		f.Size = _udim2FromOffset(w, h)
		f.Position = _udim2FromOffset(x, y)
		f.BackgroundColor3 = C.white
		f.BackgroundTransparency = 1
		f.BorderSizePixel = 0
		f.Parent = parent
		return f
	end

	local bodyGroup = group(backLayer, "BodyGroup", 0, 0, 0, 0, LAYER_W, LAYER_H)
	local scytheGroup = group(backLayer, "ScytheGroup", 0, 0, 0, 0, LAYER_W, LAYER_H)
	scytheGroup.ZIndex = 0
	local headGroup = group(bodyGroup, "HeadGroup", 0.5, 1, 240, 276, 216, 232)
	headGroup.ZIndex = 5
	local skullGroup = group(headGroup, "SkullGroup", 0, 0, 44, 56, 128, 140)
	skullGroup.ZIndex = 4
	local skullBasePos = Vector2.new(44, 56)
	local handGroup = group(frontLayer, "HandGroup", 0, 0, 0, 0, LAYER_W, LAYER_H)

	local function box(parent, name, x, y, w, h, color, transparency, zindex, radius)
		local f = _instanceNew("Frame")
		f.Name = name
		f.Size = _udim2FromOffset(w, h)
		f.Position = _udim2FromOffset(x, y)
		f.BackgroundColor3 = color
		f.BackgroundTransparency = transparency or 0
		f.BorderSizePixel = 0
		if zindex then
			f.ZIndex = zindex
		end
		f.Parent = parent
		if radius then
			local corner = _instanceNew("UICorner")
			corner.CornerRadius = UDim.new(0, radius)
			corner.Parent = f
		end
		return f
	end

	local function hatch(parent, cx, cy, length, angle, color, thickness, zindex)
		local f = _instanceNew("Frame")
		f.Name = "Hatch"
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Size = _udim2FromOffset(length, thickness or 1.5)
		f.Position = _udim2FromOffset(cx, cy)
		f.BackgroundColor3 = color
		f.BackgroundTransparency = 0
		f.BorderSizePixel = 0
		f.Rotation = angle
		if zindex then
			f.ZIndex = zindex
		end
		f.Parent = parent
		return f
	end

	local function boneLine(parent, x1, y1, x2, y2, thickness, color, zindex)
		local dx, dy = x2 - x1, y2 - y1
		local length = _mathSqrt(dx * dx + dy * dy)
		if length < 0.5 then
			return nil
		end
		local f = _instanceNew("Frame")
		f.Name = "Bone"
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Size = _udim2FromOffset(length, thickness)
		f.Position = _udim2FromOffset((x1 + x2) * 0.5, (y1 + y2) * 0.5)
		f.BackgroundColor3 = color
		f.BackgroundTransparency = 0
		f.BorderSizePixel = 0
		f.Rotation = math.deg(math.atan2(dy, dx))
		if zindex then
			f.ZIndex = zindex
		end
		f.Parent = parent
		return f
	end

	local function dot(parent, cx, cy, d, color, zindex)
		return box(parent, "Dot", cx - d * 0.5, cy - d * 0.5, d, d, color, 0, zindex, d * 0.5)
	end

	-------------------------------------------------------------------------------
	-- Коса: древко с обмотками и кованое лезвие со штриховкой
	-------------------------------------------------------------------------------
	box(scytheGroup, "Shaft", 330, 62, 10, 630, REAPER_COLORS.wood)
	box(scytheGroup, "ShaftLight", 332, 62, 3, 630, REAPER_COLORS.woodLight)
	for i = 1, 12 do
	 local y = 150 + i * 44
		hatch(scytheGroup, 335, y, 30, 88, REAPER_COLORS.woodLight, 1, 1)
	end
	for i = 0, 5 do
	 local y = 70 + i * 13
	 box(scytheGroup, "RopeWrap", 324, y, 22, 7, REAPER_COLORS.rope, 0, 2, 3)
	 hatch(scytheGroup, 335, y + 3, 20, 8, REAPER_COLORS.boneShadow, 1, 3)
	end
	box(scytheGroup, "ShaftCap", 326, 54, 18, 12, REAPER_COLORS.metal, 0, 2, 4)

	local bladePts = {
		Vector2.new(335, 62),
		Vector2.new(322, 34),
		Vector2.new(294, 16),
		Vector2.new(254, 10),
		Vector2.new(214, 16),
		Vector2.new(182, 34),
	}
	for i = 1, #bladePts - 1 do
		local a = bladePts[i]
		local b = bladePts[i + 1]
		local t = (i - 1) / (#bladePts - 2)
		local thick = 10 - t * 6
		boneLine(scytheGroup, a.X, a.Y, b.X, b.Y, thick, REAPER_COLORS.metal, 2)
		boneLine(scytheGroup, a.X + 1, a.Y + thick * 0.5, b.X + 1, b.Y + thick * 0.5, 2, REAPER_COLORS.metalBright, 3)
		local mx, my = (a.X + b.X) * 0.5, (a.Y + b.Y) * 0.5
		hatch(scytheGroup, mx, my - 2, thick * 1.4, 32, REAPER_COLORS.ink0, 1, 3)
	end
	dot(scytheGroup, 182, 34, 5, REAPER_COLORS.metalBright, 3)

	-------------------------------------------------------------------------------
	-- Плащ: многослойные тёмные тона, гравюрная штриховка, оборванный подол
	-------------------------------------------------------------------------------
	box(bodyGroup, "CloakBase", 168, 262, 158, 424, REAPER_COLORS.ink1, 0, 1, 10)
	box(bodyGroup, "CloakFoldLeft", 158, 300, 52, 372, REAPER_COLORS.ink0, 0, 1)
	box(bodyGroup, "CloakFoldRight", 272, 288, 54, 392, REAPER_COLORS.ink2, 0, 1)
	box(bodyGroup, "CloakFoldMid", 214, 276, 44, 404, REAPER_COLORS.ink0, 0, 1)
	box(bodyGroup, "CloakShoulder", 176, 250, 142, 40, REAPER_COLORS.ink2, 0, 1, 14)

	for i = 0, 9 do
		local x = 176 + i * 15
		hatch(bodyGroup, x, 340 + (i % 3) * 26, 120 + (i % 4) * 30, 84 + (i % 2) * 6, REAPER_COLORS.hatchDim, 1.4, 2)
		hatch(bodyGroup, x + 6, 470 + (i % 3) * 30, 90 + (i % 3) * 24, 92 - (i % 2) * 8, REAPER_COLORS.hatchDim, 1.2, 2)
	end
	for i = 0, 5 do
		hatch(bodyGroup, 190 + i * 24, 300, 60, 70 + i * 4, REAPER_COLORS.hatchBright, 1, 2)
	end

	for i = 0, 7 do
		local x = 172 + i * 20
		local h = 26 + (i % 3) * 16
		box(bodyGroup, "CloakTatter", x, 668 - (i % 2) * 10, 16, h, i % 2 == 0 and REAPER_COLORS.ink0 or REAPER_COLORS.ink1, 0, 1)
		hatch(bodyGroup, x + 8, 668 - (i % 2) * 10 + h * 0.5, h * 0.8, 90, REAPER_COLORS.hatchDim, 1, 2)
	end

	-------------------------------------------------------------------------------
	-- Грудной проём: тёмная пустота, грудина и изогнутые пары рёбер
	-------------------------------------------------------------------------------
	box(bodyGroup, "ChestVoid", 196, 300, 92, 158, REAPER_COLORS.void, 0, 2, 30)
	box(bodyGroup, "Sternum", 238, 312, 9, 132, REAPER_COLORS.bone, 0, 3, 4)
	hatch(bodyGroup, 242, 340, 110, 90, REAPER_COLORS.boneShadow, 1, 4)
	hatch(bodyGroup, 242, 400, 110, 90, REAPER_COLORS.boneShadow, 1, 4)

	boneLine(bodyGroup, 242, 306, 206, 296, 5, REAPER_COLORS.boneMid, 3)
	boneLine(bodyGroup, 242, 306, 278, 296, 5, REAPER_COLORS.boneMid, 3)

	for i = 0, 3 do
		local y = 322 + i * 30
		local drop = 12 + i * 4
		boneLine(bodyGroup, 240, y, 214, y + 4, 6, REAPER_COLORS.bone, 3)
		boneLine(bodyGroup, 214, y + 4, 200, y + drop, 5, REAPER_COLORS.bone, 3)
		dot(bodyGroup, 200, y + drop, 7, REAPER_COLORS.boneMid, 3)
		boneLine(bodyGroup, 246, y, 272, y + 4, 6, REAPER_COLORS.bone, 3)
		boneLine(bodyGroup, 272, y + 4, 286, y + drop, 5, REAPER_COLORS.bone, 3)
		dot(bodyGroup, 286, y + drop, 7, REAPER_COLORS.boneMid, 3)
		hatch(bodyGroup, 226, y + 10, 22, 24, REAPER_COLORS.void, 2, 4)
		hatch(bodyGroup, 260, y + 10, 22, -24, REAPER_COLORS.void, 2, 4)
	end

	-------------------------------------------------------------------------------
	-- Тяжёлые отвороты плаща по бокам грудного проёма
	-------------------------------------------------------------------------------
	box(bodyGroup, "LapelLeft", 172, 288, 34, 182, REAPER_COLORS.ink2, 0, 3)
	box(bodyGroup, "LapelLeftEdge", 172, 288, 6, 182, REAPER_COLORS.ink3, 0, 4)
	for i = 0, 5 do
		hatch(bodyGroup, 188, 308 + i * 28, 46, 78, REAPER_COLORS.hatchDim, 1.3, 4)
	end
	box(bodyGroup, "LapelRight", 280, 288, 40, 190, REAPER_COLORS.ink2, 0, 3)
	box(bodyGroup, "LapelRightEdge", 314, 288, 6, 190, REAPER_COLORS.ink3, 0, 4)
	for i = 0, 5 do
		hatch(bodyGroup, 300, 308 + i * 28, 48, 102, REAPER_COLORS.hatchDim, 1.3, 4)
	end

	-------------------------------------------------------------------------------
	-- Капюшон: объёмный, неровный, со складками и свисающими краями
	-------------------------------------------------------------------------------
	box(headGroup, "HoodBack", 8, 6, 200, 200, REAPER_COLORS.ink1, 0, 1, 60)
	box(headGroup, "HoodPeak", 44, 0, 128, 66, REAPER_COLORS.ink2, 0, 1, 40)
	box(headGroup, "HoodFoldLeft", 0, 40, 44, 150, REAPER_COLORS.ink0, 0, 2, 20)
	box(headGroup, "HoodFoldRight", 172, 40, 44, 150, REAPER_COLORS.ink0, 0, 2, 20)
	box(headGroup, "HoodRimLeft", 18, 96, 16, 104, REAPER_COLORS.ink3, 0, 5, 6)
	box(headGroup, "HoodRimRight", 182, 96, 16, 104, REAPER_COLORS.ink3, 0, 5, 6)
	box(headGroup, "HoodRimTop", 40, 84, 136, 14, REAPER_COLORS.ink3, 0, 5, 6)

	for i = 0, 7 do
		hatch(headGroup, 24 + i * 24, 30 + (i % 2) * 12, 54, 66 + (i % 3) * 10, REAPER_COLORS.hatchDim, 1.4, 2)
		hatch(headGroup, 30 + i * 22, 130 + (i % 3) * 16, 60, 96 - (i % 2) * 12, REAPER_COLORS.hatchDim, 1.2, 2)
	end
	hatch(headGroup, 108, 20, 90, 90, REAPER_COLORS.hatchBright, 1.2, 2)

	for i = 0, 6 do
		local x = 12 + i * 30
		local h = 20 + (i % 3) * 14
		box(headGroup, "HoodTatter", x, 196 - (i % 2) * 8, 20, h, i % 2 == 0 and REAPER_COLORS.ink0 or REAPER_COLORS.ink2, 0, 2)
		hatch(headGroup, x + 10, 196 - (i % 2) * 8 + h * 0.5, h * 0.8, 90, REAPER_COLORS.hatchDim, 1, 3)
	end

	-------------------------------------------------------------------------------
	-- Череп в глубокой тени капюшона (2.5D-параллакс внутри HeadGroup)
	-------------------------------------------------------------------------------
	box(skullGroup, "SkullShade", 0, 0, 128, 140, REAPER_COLORS.void, 0, 1, 50)
	box(skullGroup, "SkullBase", 14, 16, 100, 92, REAPER_COLORS.boneDark, 0, 2, 44)
	box(skullGroup, "SkullForehead", 22, 10, 84, 40, REAPER_COLORS.boneMid, 0, 3, 30)
	box(skullGroup, "CheekLeft", 10, 66, 26, 34, REAPER_COLORS.bone, 0, 3, 12)
	box(skullGroup, "CheekRight", 92, 66, 26, 34, REAPER_COLORS.bone, 0, 3, 12)

	box(skullGroup, "EyeSocketLeft", 24, 44, 30, 24, REAPER_COLORS.void, 0, 4, 12)
	box(skullGroup, "EyeSocketRight", 74, 44, 30, 24, REAPER_COLORS.void, 0, 4, 12)
	local initialAccent = window.Accent or _color3FromRGB(124, 92, 255)
	local eyeLeft = box(skullGroup, "EyeLeft", 30, 50, 18, 8, initialAccent, 0, 5, 4)
	local eyeRight = box(skullGroup, "EyeRight", 80, 50, 18, 8, initialAccent, 0, 5, 4)
	box(skullGroup, "EyeGlintLeft", 32, 51, 6, 3, REAPER_COLORS.hatchBright, 0, 6, 1)
	box(skullGroup, "EyeGlintRight", 82, 51, 6, 3, REAPER_COLORS.hatchBright, 0, 6, 1)

	box(skullGroup, "NoseCavity", 56, 74, 16, 22, REAPER_COLORS.void, 0, 4, 8)
	box(skullGroup, "NoseRidge", 60, 66, 8, 10, REAPER_COLORS.boneShadow, 0, 4, 3)

	box(skullGroup, "Jaw", 24, 100, 80, 26, REAPER_COLORS.boneDark, 0, 3, 10)
	for i = 0, 5 do
		box(skullGroup, "Tooth", 30 + i * 12, 98, 8, 14, REAPER_COLORS.bone, 0, 4, 2)
		hatch(skullGroup, 34 + i * 12, 104, 10, 90, REAPER_COLORS.boneShadow, 1, 5)
	end
	hatch(skullGroup, 64, 34, 60, 90, REAPER_COLORS.boneShadow, 1, 4)
	hatch(skullGroup, 40, 84, 26, 40, REAPER_COLORS.boneShadow, 1, 4)
	hatch(skullGroup, 88, 84, 26, -40, REAPER_COLORS.boneShadow, 1, 4)
	hatch(skullGroup, 26, 30, 30, 60, REAPER_COLORS.hatchDim, 1, 4)
	hatch(skullGroup, 102, 30, 30, -60, REAPER_COLORS.hatchDim, 1, 4)

	-------------------------------------------------------------------------------
	-- Рука в оборванном рукаве: 4 костяных пальца цепляются за правый край окна
	-------------------------------------------------------------------------------
	box(handGroup, "SleeveCuff", 206, 386, 62, 84, REAPER_COLORS.ink1, 0, 1, 10)
	box(handGroup, "SleeveFold", 214, 394, 46, 60, REAPER_COLORS.ink2, 0, 2, 8)
	for i = 0, 4 do
		hatch(handGroup, 220 + i * 10, 420, 40, 80 + i * 6, REAPER_COLORS.hatchDim, 1.2, 3)
	end
	for i = 0, 4 do
		local x = 208 + i * 14
		local h = 14 + (i % 2) * 10
		box(handGroup, "SleeveTatter", x, 462, 12, h, i % 2 == 0 and REAPER_COLORS.ink0 or REAPER_COLORS.ink1, 0, 2)
	end

	box(handGroup, "Palm", 172, 414, 48, 52, REAPER_COLORS.bone, 0, 3, 18)
	box(handGroup, "PalmShade", 178, 448, 36, 14, REAPER_COLORS.boneDark, 0, 4, 6)
	hatch(handGroup, 196, 430, 30, 70, REAPER_COLORS.boneShadow, 1, 5)
	hatch(handGroup, 196, 444, 30, 70, REAPER_COLORS.boneShadow, 1, 5)

	local fingers = {
		{ 176, 462, 158, 476, 148, 494, 146, 514, 142, 528 },
		{ 190, 466, 176, 486, 170, 506, 170, 528, 168, 544 },
		{ 204, 466, 198, 488, 196, 510, 198, 532, 198, 548 },
		{ 216, 460, 216, 480, 218, 500, 222, 518, 226, 532 },
	}
	for _, f in _ipairs(fingers) do
		local x0, y0, x1, y1, x2, y2, x3, y3, x4, y4 = f[1], f[2], f[3], f[4], f[5], f[6], f[7], f[8], f[9], f[10]
		dot(handGroup, x0, y0, 13, REAPER_COLORS.boneMid, 4)
		boneLine(handGroup, x0, y0, x1, y1, 10, REAPER_COLORS.bone, 4)
		dot(handGroup, x1, y1, 11, REAPER_COLORS.boneDark, 5)
		boneLine(handGroup, x1, y1, x2, y2, 8, REAPER_COLORS.bone, 4)
		dot(handGroup, x2, y2, 9, REAPER_COLORS.boneDark, 5)
		boneLine(handGroup, x2, y2, x3, y3, 7, REAPER_COLORS.boneMid, 4)
		dot(handGroup, x3, y3, 8, REAPER_COLORS.boneDark, 5)
		boneLine(handGroup, x3, y3, x4, y4, 5, REAPER_COLORS.void, 4)
		hatch(handGroup, (x1 + x2) * 0.5, (y1 + y2) * 0.5, 12, 80, REAPER_COLORS.boneShadow, 1, 5)
	end

	-------------------------------------------------------------------------------
	-- Подсветка и accent-связь
	-------------------------------------------------------------------------------
	window:_registerAccent(function(accent)
		eyeLeft.BackgroundColor3 = accent
		eyeRight.BackgroundColor3 = accent
	end)

	-------------------------------------------------------------------------------
	-- Позиционирование, анимация выезда, дыхание и следование за курсором
	-------------------------------------------------------------------------------
	local basePos = Vector2.new(0, 0)
	local slideOffset = LAYER_W
	local shown = false
	local entrance = 0
	local headYaw = 0
	local headLift = 0
	local skullOffset = Vector2.new(0, 0)

	local function applyLayerPosition()
		local pos = _udim2FromOffset(basePos.X + slideOffset, basePos.Y)
		backLayer.Position = pos
		frontLayer.Position = pos
	end

	local function sync()
		if not backLayer.Parent then
			return
		end
		local frame = window.Frame
		local frameAbs = frame.AbsolutePosition
		local frameSize = frame.AbsoluteSize
		local rootAbs = root.AbsolutePosition
		local scale = window.UIScale.Scale or 1
		if scale <= 0 then
			scale = 1
		end
		basePos = Vector2.new(
			frameAbs.X + frameSize.X - rootAbs.X,
			frameAbs.Y + frameSize.Y * 0.5 - rootAbs.Y
		)
		backScale.Scale = scale
		frontScale.Scale = scale
		applyLayerPosition()
	end

	window:_addAnimator(function(deltaTime, now)
		if not shown or not backLayer.Parent or deltaTime <= 0 then
			return
		end
		deltaTime = math.min(deltaTime, 0.05)
		entrance = math.min(1, entrance + deltaTime * 1.4 * ANIMATION_SPEED)
		local eased = 1 - (1 - entrance) ^ 3
		slideOffset = (1 - eased) * LAYER_W
		applyLayerPosition()

		local mouse = UserInputService:GetMouseLocation()
		local frameAbs = window.Frame.AbsolutePosition
		local frameSize = window.Frame.AbsoluteSize
		local nx = clamp((mouse.X - (frameAbs.X + frameSize.X)) / math.max(frameSize.X * 0.5, 1), -1, 1)
		local ny = clamp((mouse.Y - (frameAbs.Y + frameSize.Y * 0.5)) / math.max(frameSize.Y * 0.5, 1), -1, 1)
		local smooth = math.min(1, deltaTime * 5)
		headYaw = headYaw + (nx * 12 - headYaw) * smooth
		headLift = headLift + (ny * 6 - headLift) * smooth
		headGroup.Rotation = headYaw
		headGroup.Position = _udim2FromOffset(240, 276 - headLift * 0.4)
		skullOffset = Vector2.new(nx * 7, ny * 5)
		skullGroup.Position = _udim2FromOffset(skullBasePos.X + skullOffset.X, skullBasePos.Y + skullOffset.Y)

		local breath = math.sin(now * 1.6) * 3 * entrance
		bodyGroup.Position = _udim2FromOffset(0, breath)
	end)

	local controller = { Back = backLayer, Front = frontLayer }

	function controller:Sync()
		sync()
	end

	function controller:Stop()
		shown = false
		backLayer.Visible = false
		frontLayer.Visible = false
	end

	function controller:Show()
		if shown then
			return
		end
		shown = true
		entrance = 0
		headYaw = 0
		headLift = 0
		skullOffset = Vector2.new(0, 0)
		sync()
		backLayer.Visible = true
		frontLayer.Visible = true
	end

	function controller:Hide()
		self:Stop()
	end

	controller:Sync()
	backLayer.Visible = false
	frontLayer.Visible = false
	window:_own(window.Frame:GetPropertyChangedSignal("Position"):Connect(sync))
	window:_own(window.Frame:GetPropertyChangedSignal("AnchorPoint"):Connect(sync))
	window:_own(window.UIScale:GetPropertyChangedSignal("Scale"):Connect(sync))
	window:_own(window.Frame:GetPropertyChangedSignal("Visible"):Connect(function()
		if window.Frame.Visible and window:IsVisible() and window._reaperEnabled then
			controller:Show()
		else
			controller:Hide()
		end
	end))
	window:_registerVisibilityCallback(function(visible)
		if visible and window._reaperEnabled then
			controller:Show()
		else
			controller:Hide()
		end
	end)
	return controller
end

-------------------------------------------------------------------------------
-- Интерактивные превью: тёмный холст с сеткой, живая реакция на контролы
-------------------------------------------------------------------------------
local CANVAS_COLOR = _color3FromRGB(9, 10, 17)
local GRID_COLOR = _color3FromRGB(86, 92, 140)
local RING_COLOR = _color3FromRGB(68, 74, 116)

local function previewCanvas(card, height)
	local width = card.Width - CARD_PADDING_X * 2
	local canvas = makeFrame(card.Frame, "Preview", _udim2FromOffset(width, height), _udim2FromOffset(0, 0), CANVAS_COLOR, 0, 10, C.border, 1)
	canvas.ClipsDescendants = true
	for x = 20, width - 1, 20 do
		makeFrame(canvas, "GridX", _udim2FromOffset(1, height), _udim2FromOffset(x, 0), GRID_COLOR, 0.88).ZIndex = 4
	end
	for y = 20, height - 1, 20 do
		makeFrame(canvas, "GridY", _udim2FromOffset(width, 1), _udim2FromOffset(0, y), GRID_COLOR, 0.88).ZIndex = 4
	end
	local glow = makeFrame(canvas, "Glow", _udim2FromScale(1, 1), _udim2FromOffset(0, 0), card.Window.Accent, 0, 10)
	glow.ZIndex = 4
	local fade = _instanceNew("UIGradient")
	fade.Rotation = 40
	fade.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.86), NumberSequenceKeypoint.new(0.5, 1), NumberSequenceKeypoint.new(1, 1),
	})
	fade.Parent = glow
	card.Window:_registerAccent(function(accent)
		glow.BackgroundColor3 = accent
	end, card)
	return canvas, width
end

local function previewDot(parent, diameter, color, transparency, zindex)
	local dot = makeFrame(parent, "Dot", _udim2FromOffset(diameter, diameter), _udim2FromOffset(-30, -30), color, transparency or 0)
	dot.AnchorPoint = _v2New(0.5, 0.5)
	dot.ZIndex = zindex or 6
	addCircleCorner(dot)
	return dot
end

local function previewRing(parent, diameter, color, thickness, zindex)
	local ring = previewDot(parent, diameter, color, 1, zindex)
	local stroke = addStroke(ring, color, thickness, 0)
	return ring, stroke
end

local function previewBar(parent, x, y, width, height, color, zindex)
	local bar = makeFrame(parent, "Bar", _udim2FromOffset(width, height), _udim2FromOffset(x, y), color, 0, 2)
	bar.ZIndex = zindex or 5
	return bar
end

local function previewText(parent, text, x, y, width, color, alignment)
	local label = makeLabel(parent, "PreviewText", text, _udim2FromOffset(width, 16), _udim2FromOffset(x, y), 11, color or C.dim, FONT_BOLD, alignment)
	label.ZIndex = 9
	return label
end

local function asPercent(value, maximum)
	value = tonumber(value) or 0
	if maximum and maximum <= 1 then
		return value * 100
	end
	if maximum and maximum > 100 then
		return value / maximum * 100
	end
	return value
end

local function finishPreview(card, preview, height)
	card:_addControl(preview.Frame, height)
	card.Window:_addAnimator(function(deltaTime, now)
		preview:Update(_mathMin(deltaTime, 0.05), now)
	end, card.Tab, card)
	preview:Update(0, _osClock())
	return preview
end

local PREVIEW = {}

-- Silent Aim: силуэт цели, круг захвата, траектории пуль, Head/Torso, Hit Chance
PREVIEW.SilentAim = function(card)
	local window = card.Window
	local height = 232
	local canvas, width = previewCanvas(card, height)
	local tx = _mathFloor(width * 0.66)
	local head, torso = _v2New(tx, 60), _v2New(tx, 112)
	local body, edge = _color3FromRGB(46, 50, 82), _color3FromRGB(112, 120, 180)
	for _, l in _ipairs({
		{ tx, 60, 28, 28, 14 }, { tx, 112, 42, 66, 9 }, { tx - 29, 110, 11, 58, 5 }, { tx + 29, 110, 11, 58, 5 },
		{ tx - 11, 178, 17, 60, 6 }, { tx + 11, 178, 17, 60, 6 },
	}) do
		local part = makeFrame(canvas, "Silhouette", _udim2FromOffset(l[3], l[4]), _udim2FromOffset(l[1] - l[3] / 2, l[2] - l[4] / 2), body, 0.12, l[5], edge, 1)
		part.ZIndex = 5
	end
	local muzzle = _v2New(48, height - 31)
	previewBar(canvas, 14, height - 36, 36, 10, edge, 6)
	previewBar(canvas, 18, height - 28, 10, 18, edge, 6)

	local fov, fovStroke = previewRing(canvas, 80, window.Accent, 1.4, 6)
	local ticks = {}
	for index, t in _ipairs({ { -9, 0, 6, 1 }, { 9, 0, 6, 1 }, { 0, -9, 1, 6 }, { 0, 9, 1, 6 } }) do
		local tick = previewBar(canvas, 0, 0, t[3], t[4], C.text, 8)
		tick.AnchorPoint = _v2New(0.5, 0.5)
		ticks[index] = { tick, t[1], t[2] }
	end
	local anchor = previewDot(canvas, 9, window.Accent, 0, 8)
	local anchorRing, anchorStroke = previewRing(canvas, 16, window.Accent, 1, 8)
	local bullet = previewDot(canvas, 6, _color3New(1, 1, 1), 0, 9)
	local trail = {}
	for i = 1, 8 do
		trail[i] = previewDot(canvas, 5.5 - i * 0.4, window.Accent, 0.1 + i * 0.1, 8)
	end
	local impacts = {}
	for i = 1, 6 do
		local ring, stroke = previewRing(canvas, 10, window.Accent, 2, 9)
		impacts[i] = { ring = ring, stroke = stroke, age = 9, pos = head, hit = true }
		ring.Visible = false
	end
	previewText(canvas, "SILENT AIM", 10, 6, 120, C.dim)
	local status = previewText(canvas, "", width - 140, 6, 130, C.dim, Enum.TextXAlignment.Right)
	local info = previewText(canvas, "", width - 240, height - 21, 230, C.text, Enum.TextXAlignment.Right)

	local preview = {
		Frame = canvas, Type = "SilentAim",
		Radius = 140, HitChance = 75, TargetPart = "Head", Enabled = true, ShowCircle = true,
	}
	local shot, cooldown, cursor, hits, total, radius = nil, 0.3, 0, 0, 0, 50

	function preview:SetRadius(value)
		self.Radius = tonumber(value) or self.Radius
	end
	function preview:SetHitChance(value)
		self.HitChance = clamp(tonumber(value) or self.HitChance, 0, 100)
	end
	function preview:SetTarget(part)
		local text = string.lower(_tostring(part))
		if has(text, "head", "олова") then
			self.TargetPart = "Head"
		elseif has(text, "torso", "body", "chest", "орс", "ело", "руд") then
			self.TargetPart = "Torso"
		end
	end
	function preview:SetEnabled(value)
		self.Enabled = not not value
	end
	function preview:SetCircleVisible(value)
		self.ShowCircle = not not value
	end
	function preview:Feed(kind, key, value, _, maximum)
		if kind == "slider" then
			if has(key, "chance", "анс") then
				self:SetHitChance(asPercent(value, maximum))
			elseif has(key, "fov", "radius", "фов", "адиус") then
				self:SetRadius(value)
			end
		elseif kind == "dropdown" then
			self:SetTarget(value)
		elseif kind == "toggle" then
			if has(key, "circle", "show", "круг") then
				self:SetCircleVisible(value)
			elseif key == "enabled" or has(key, "silent", "ключ") then
				self:SetEnabled(value)
			end
		end
	end

	function preview:Update(dt, t)
		local accent = window.Accent
		local aim = self.TargetPart == "Head" and head or torso
		local cx = tx - 40 + math.sin(t * 0.9) * 46
		local cy = 96 + math.cos(t * 1.3) * 40
		local goal = clamp(_mathSqrt(clamp(self.Radius, 0, 1000) / 400) * 90, 8, 140)
		radius = dt == 0 and goal or radius + (goal - radius) * _mathMin(1, dt * 10)
		local locked = self.Enabled and (aim - _v2New(cx, cy)).Magnitude <= radius

		fov.Size = _udim2FromOffset(radius * 2, radius * 2)
		fov.Position = _udim2FromOffset(cx, cy)
		fov.BackgroundColor3 = accent
		fov.BackgroundTransparency = locked and 0.88 or 0.95
		fov.Visible = self.ShowCircle
		fovStroke.Color = accent
		fovStroke.Transparency = locked and 0 or 0.4
		for _, tick in _ipairs(ticks) do
			tick[1].Position = _udim2FromOffset(cx + tick[2], cy + tick[3])
		end
		local pulse = 0.5 + 0.5 * math.sin(t * 6)
		anchor.Position = _udim2FromOffset(aim.X, aim.Y)
		anchorRing.Position = anchor.Position
		anchorRing.Size = _udim2FromOffset(14 + 6 * pulse, 14 + 6 * pulse)
		anchor.BackgroundColor3 = accent
		anchorStroke.Color = accent
		anchor.Visible, anchorRing.Visible = self.Enabled, self.Enabled

		cooldown = cooldown - dt
		if not shot and cooldown <= 0 then
			local hit = locked and math.random() * 100 < self.HitChance
			local destination = _v2New(cx, cy)
			if hit then
				destination = aim + _v2New(math.random(-3, 3), math.random(-3, 3))
			elseif locked then
				local side = math.random() < 0.5 and -1 or 1
				destination = aim + _v2New(side * math.random(32, 48), math.random(-18, 18))
			end
			shot = { to = destination, progress = 0, hit = hit, locked = locked }
			cooldown = 0.5
		end
		if shot then
			shot.progress = shot.progress + dt / 0.24
			local p = _mathMin(shot.progress, 1)
			local path = shot.to - muzzle
			local position = muzzle + path * p
			bullet.Position = _udim2FromOffset(position.X, position.Y)
			bullet.Visible = true
			for i, segment in _ipairs(trail) do
				local q = p - i * 0.045
				segment.Visible = q > 0
				local point = muzzle + path * _mathMax(0, q)
				segment.Position = _udim2FromOffset(point.X, point.Y)
				segment.BackgroundColor3 = accent
			end
			if shot.progress >= 1 then
				cursor = cursor % #impacts + 1
				local impact = impacts[cursor]
				impact.age, impact.pos, impact.hit = 0, shot.to, shot.hit
				if shot.locked then
					total = total + 1
					hits = hits + (shot.hit and 1 or 0)
					if total > 40 then
						hits, total = _mathFloor(hits / 2), _mathFloor(total / 2)
					end
				end
				shot = nil
			end
		else
			bullet.Visible = false
			for _, segment in _ipairs(trail) do
				segment.Visible = false
			end
		end
		for _, impact in _ipairs(impacts) do
			impact.age = impact.age + dt
			local life = impact.age / 1.1
			impact.ring.Visible = life < 1
			if life < 1 then
				local size = 8 + 12 * _mathMin(1, impact.age * 4)
				impact.ring.Size = _udim2FromOffset(size, size)
				impact.ring.Position = _udim2FromOffset(impact.pos.X, impact.pos.Y)
				impact.stroke.Color = impact.hit and accent or C.red
				impact.stroke.Transparency = life
			end
		end
		info.Text = string.format("%s  ·  HIT %d%%  ·  FOV %d", string.upper(self.TargetPart), _mathFloor(self.HitChance + 0.5), _mathFloor(self.Radius + 0.5))
		status.Text = not self.Enabled and "OFF" or (locked and string.format("LOCKED  %d/%d", hits, total) or "SEARCHING")
		status.TextColor3 = locked and accent or C.dim
	end

	return finishPreview(card, preview, height)
end

-- Bullet Spread: мишень, конус разброса, отдача и следы пуль
PREVIEW.BulletSpread = function(card)
	local window = card.Window
	local height = 232
	local canvas, width = previewCanvas(card, height)
	local center = _v2New(_mathFloor(width / 2), 134)
	for _, size in _ipairs({ 170, 118, 66, 14 }) do
		local ring = previewRing(canvas, size, RING_COLOR, 1, 5)
		ring.Position = _udim2FromOffset(center.X, center.Y)
	end
	previewBar(canvas, center.X - 94, center.Y, 188, 1, RING_COLOR, 5)
	previewBar(canvas, center.X, center.Y - 94, 1, 188, RING_COLOR, 5)
	local cone, coneStroke = previewRing(canvas, 60, window.Accent, 1.6, 6)
	cone.BackgroundTransparency = 0.9
	local impacts = {}
	for i = 1, 28 do
		local dot = previewDot(canvas, 6, window.Accent, 0, 8)
		dot.Visible = false
		impacts[i] = { dot = dot, age = 9 }
	end
	previewText(canvas, "BULLET SPREAD", 10, 6, 140, C.dim)
	local mode = previewText(canvas, "", width - 130, 6, 120, C.dim, Enum.TextXAlignment.Right)
	local info = previewText(canvas, "", width - 240, height - 21, 230, C.text, Enum.TextXAlignment.Right)

	local preview = { Frame = canvas, Type = "BulletSpread", Spread = 35, Recoil = 25, NoSpread = false, NoRecoil = false, Auto = false }
	local shots, timer, kick, cursor, coneRadius = 0, 0.4, 0, 0, 33

	function preview:SetSpread(value)
		self.Spread = tonumber(value) or self.Spread
	end
	function preview:SetRecoil(value)
		self.Recoil = tonumber(value) or self.Recoil
	end
	function preview:Feed(kind, key, value, _, maximum)
		if kind == "slider" then
			if has(key, "spread", "азброс") then
				self:SetSpread(asPercent(value, maximum))
			elseif has(key, "recoil", "тдач") then
				self:SetRecoil(asPercent(value, maximum))
			end
		elseif kind == "toggle" then
			if has(key, "no spread", "ез разброс") then
				self.NoSpread = not not value
			elseif has(key, "no recoil", "ез отдач") then
				self.NoRecoil = not not value
			end
		elseif kind == "dropdown" then
			local text = string.lower(_tostring(value))
			if has(text, "auto", "вто") then
				self.Auto = true
			elseif has(text, "burst", "semi", "черед") then
				self.Auto = false
			end
		end
	end

	function preview:Update(dt)
		local accent = window.Accent
		local spread = self.NoSpread and 0 or clamp(self.Spread, 0, 100) / 100
		local recoil = self.NoRecoil and 0 or clamp(self.Recoil, 0, 100) / 100
		local goal = 5 + spread * 80
		coneRadius = dt == 0 and goal or coneRadius + (goal - coneRadius) * _mathMin(1, dt * 9)
		timer = timer - dt
		if timer <= 0 then
			shots = shots + 1
			local r = coneRadius * _mathSqrt(math.random())
			local a = math.random() * math.pi * 2
			kick = _mathMin(66, kick + recoil * 9)
			cursor = cursor % #impacts + 1
			local impact = impacts[cursor]
			impact.age = 0
			impact.dot.Position = _udim2FromOffset(center.X + math.cos(a) * r, center.Y - kick + math.sin(a) * r)
			if not self.Auto and shots >= 8 then
				shots, timer = 0, 0.8
			else
				timer = 0.085
			end
		elseif timer > 0.2 then
			kick = kick * math.exp(-dt * 6)
		end
		if self.Auto then
			kick = kick * math.exp(-dt * 0.9)
		end
		cone.Size = _udim2FromOffset(coneRadius * 2, coneRadius * 2)
		cone.Position = _udim2FromOffset(center.X, center.Y - kick)
		cone.BackgroundColor3 = accent
		coneStroke.Color = accent
		for _, impact in _ipairs(impacts) do
			impact.age = impact.age + dt
			local life = impact.age / 1.6
			impact.dot.Visible = life < 1
			if life < 1 then
				impact.dot.BackgroundColor3 = accent
				impact.dot.BackgroundTransparency = life * life
			end
		end
		mode.Text = self.Auto and "AUTO" or "BURST"
		info.Text = string.format("SPREAD %d%%  ·  RECOIL %d%%", _mathFloor(spread * 100 + 0.5), _mathFloor(recoil * 100 + 0.5))
	end

	return finishPreview(card, preview, height)
end

-- Trigger: радар с прицелом; задержка меняет темп пульса и срабатывания
PREVIEW.Trigger = function(card)
	local window = card.Window
	local height = 232
	local canvas, width = previewCanvas(card, height)
	local center = _v2New(_mathFloor(width / 2), 110)
	for _, size in _ipairs({ 176, 118, 60 }) do
		local ring = previewRing(canvas, size, RING_COLOR, 1, 5)
		ring.Position = _udim2FromOffset(center.X, center.Y)
	end
	previewBar(canvas, center.X - 92, center.Y, 184, 1, RING_COLOR, 5)
	previewBar(canvas, center.X, center.Y - 92, 1, 184, RING_COLOR, 5)
	local sweep = {}
	for trail = 0, 3 do
		for i = 1, 14 do
			sweep[#sweep + 1] = { previewDot(canvas, 3.5, window.Accent, 0.15 + trail * 0.22, 6), i * 6.2, trail * 0.14 }
		end
	end
	local blip = previewDot(canvas, 10, C.red, 0, 8)
	local pulses = {}
	for i = 1, 8 do
		local ring, stroke = previewRing(canvas, 10, window.Accent, 2, 8)
		ring.Visible = false
		pulses[i] = { ring = ring, stroke = stroke, age = 9, strong = false }
	end
	for _, t in _ipairs({ { -12, 0, 8, 2 }, { 12, 0, 8, 2 }, { 0, -12, 2, 8 }, { 0, 12, 2, 8 } }) do
		local tick = previewBar(canvas, center.X + t[1], center.Y + t[2], t[3], t[4], C.text, 9)
		tick.AnchorPoint = _v2New(0.5, 0.5)
	end
	previewBar(canvas, 12, height - 30, width - 24, 4, C.track, 5)
	local bar = previewBar(canvas, 12, height - 30, 0, 4, window.Accent, 6)
	previewText(canvas, "TRIGGER RADAR", 10, 6, 140, C.dim)
	local status = previewText(canvas, "", width - 130, 6, 120, C.dim, Enum.TextXAlignment.Right)
	local info = previewText(canvas, "", width - 240, height - 21, 230, C.text, Enum.TextXAlignment.Right)

	local preview = { Frame = canvas, Type = "Trigger", Delay = 45, Burst = 1, Enabled = true }
	local inside, countdown, burstLeft, burstTimer, cursor, beat, fired = false, nil, 0, 0, 0, 0, 0

	local function pulse(strong)
		cursor = cursor % #pulses + 1
		pulses[cursor].age = 0
		pulses[cursor].strong = strong
	end

	function preview:SetDelay(value)
		self.Delay = tonumber(value) or self.Delay
	end
	function preview:Feed(kind, key, value, _, maximum)
		if kind == "slider" then
			if has(key, "delay", "адерж") then
				self:SetDelay((maximum and maximum <= 5) and value * 1000 or value)
			elseif has(key, "burst", "черед") then
				self.Burst = _mathMax(1, _mathFloor(value + 0.5))
			end
		elseif kind == "toggle" and (key == "enabled" or has(key, "trigger", "ключ")) then
			self.Enabled = not not value
		end
	end

	function preview:Update(dt, t)
		local accent = window.Accent
		local angle = t * 2.4
		for _, s in _ipairs(sweep) do
			local a = angle - s[3]
			s[1].Position = _udim2FromOffset(center.X + math.cos(a) * s[2], center.Y + math.sin(a) * s[2])
			s[1].BackgroundColor3 = accent
		end
		local bx = center.X + math.sin(t * 1.1) * 84
		local by = center.Y + math.sin(t * 0.73) * 26
		blip.Position = _udim2FromOffset(bx, by)
		local now = math.abs(bx - center.X) < 16 and math.abs(by - center.Y) < 16
		if now and not inside and self.Enabled then
			countdown = self.Delay / 1000
		end
		inside = now
		local progress = 0
		if countdown then
			countdown = countdown - dt
			progress = self.Delay > 0 and clamp(1 - countdown / (self.Delay / 1000), 0, 1) or 1
			if countdown <= 0 then
				countdown, burstLeft, burstTimer = nil, self.Burst, 0
			end
		end
		if burstLeft > 0 then
			burstTimer = burstTimer - dt
			if burstTimer <= 0 then
				burstLeft, burstTimer, fired = burstLeft - 1, 0.09, 0.35
				pulse(true)
			end
		end
		fired = fired - dt
		beat = beat + dt
		if beat >= 0.4 + self.Delay / 220 then
			beat = 0
			pulse(false)
		end
		for _, p in _ipairs(pulses) do
			p.age = p.age + dt
			local life = p.age / (p.strong and 0.55 or 1.0)
			p.ring.Visible = life < 1
			if life < 1 then
				local size = (p.strong and 24 or 12) + life * (p.strong and 150 or 80)
				p.ring.Size = _udim2FromOffset(size, size)
				p.ring.Position = _udim2FromOffset(center.X, center.Y)
				p.stroke.Color = accent
				p.stroke.Transparency = p.strong and life or 0.55 + 0.45 * life
			end
		end
		bar.Size = _udim2FromOffset((width - 24) * (fired > 0 and 1 or progress), 4)
		bar.BackgroundColor3 = accent
		status.Text = not self.Enabled and "OFF" or (fired > 0 and "FIRE" or (countdown and "ARMING" or "READY"))
		status.TextColor3 = fired > 0 and accent or C.dim
		info.Text = string.format("DELAY %d ms  ·  BURST %d", _mathFloor(self.Delay + 0.5), self.Burst)
	end

	return finishPreview(card, preview, height)
end

-- Movement: траектория на сетке, скорость и высота от слайдеров, режим Fly
PREVIEW.Movement = function(card)
	local window = card.Window
	local height = 232
	local canvas, width = previewCanvas(card, height)
	local ground = height - 36
	local floor = previewBar(canvas, 0, ground + 8, width, 2, window.Accent, 5)
	floor.BackgroundTransparency = 0.45
	for x = 0, width, 16 do
		previewBar(canvas, x, ground + 14, 8, 2, RING_COLOR, 5)
	end
	local trail = {}
	for i = 1, 30 do
		trail[i] = previewDot(canvas, 9 - i * 0.2, window.Accent, 0.15 + i / 36, 7)
	end
	local ring, ringStroke = previewRing(canvas, 24, window.Accent, 2, 8)
	local runner = previewDot(canvas, 12, _color3New(1, 1, 1), 0, 9)
	previewText(canvas, "MOVEMENT PATH", 10, 6, 140, C.dim)
	local status = previewText(canvas, "", width - 130, 6, 120, C.dim, Enum.TextXAlignment.Right)
	local info = previewText(canvas, "", width - 240, height - 19, 230, C.text, Enum.TextXAlignment.Right)

	local preview = { Frame = canvas, Type = "Movement", Speed = 16, Jump = 50, FlySpeed = 60, Fly = false }
	local x, phase, sample, history = 30, 0, 0, {}

	function preview:SetSpeed(value)
		self.Speed = tonumber(value) or self.Speed
	end
	function preview:SetJump(value)
		self.Jump = tonumber(value) or self.Jump
	end
	function preview:Feed(kind, key, value)
		if kind == "slider" then
			if has(key, "fly", "олет", "олёт") then
				self.FlySpeed = tonumber(value) or self.FlySpeed
			elseif has(key, "speed", "корост") then
				self:SetSpeed(value)
			elseif has(key, "jump", "power", "рыж") then
				self:SetJump(value)
			end
		elseif kind == "toggle" and has(key, "fly", "олет", "олёт") then
			self.Fly = not not value
		end
	end

	function preview:Update(dt, t)
		local accent = window.Accent
		local speed = self.Fly and self.FlySpeed or self.Speed
		local previousX = x
		x = (x + (26 + speed * 1.7) * dt) % (width - 24)
		phase = (phase + dt / 1.05) % 1
		local y
		if self.Fly then
			y = ground - 96 + math.sin(t * 3) * 22
		else
			local amplitude = clamp(self.Jump, 0, 300) / 200 * 140
			y = ground - amplitude * 4 * phase * (1 - phase)
		end
		local px = 12 + x
		runner.Position = _udim2FromOffset(px, y)
		ring.Position = runner.Position
		ringStroke.Color = accent
		floor.BackgroundColor3 = accent
		if x < previousX then
			history = {}
		end
		sample = sample + dt
		if sample >= 0.03 then
			sample = 0
			_tableInsert(history, 1, _v2New(px, y))
			history[#trail + 1] = nil
		end
		for i, dot in _ipairs(trail) do
			local point = history[i]
			dot.Visible = point ~= nil
			if point then
				dot.Position = _udim2FromOffset(point.X, point.Y)
				dot.BackgroundColor3 = accent
			end
		end
		status.Text = self.Fly and "FLY" or "RUN"
		status.TextColor3 = accent
		if self.Fly then
			info.Text = string.format("FLY SPEED %d", _mathFloor(self.FlySpeed + 0.5))
		else
			info.Text = string.format("SPEED %d  ·  JUMP %d", _mathFloor(self.Speed + 0.5), _mathFloor(self.Jump + 0.5))
		end
	end

	return finishPreview(card, preview, height)
end

-- Settings: клавиша активации и плавность анимаций
PREVIEW.Keybind = function(card)
	local window = card.Window
	local height = 176
	local canvas, width = previewCanvas(card, height)
	local shadow = makeFrame(canvas, "KeyShadow", _udim2FromOffset(106, 72), _udim2FromOffset(18, 44), _color3New(0, 0, 0), 0.45, 14)
	shadow.ZIndex = 5
	local cap = makeFrame(canvas, "KeyCap", _udim2FromOffset(106, 72), _udim2FromOffset(18, 36), C.frame, 0, 14, window.Accent, 1.5)
	cap.ZIndex = 6
	local capStroke = cap:FindFirstChildOfClass("UIStroke")
	local capLabel = makeLabel(cap, "Key", "RightShift", _udim2FromScale(1, 1), _udim2FromOffset(0, 0), 17, C.text, FONT_BOLD, Enum.TextXAlignment.Center)
	capLabel.ZIndex = 7
	previewText(canvas, "PRESS TO TEST", 18, 122, 106, C.dim, Enum.TextXAlignment.Center)

	local left, top, plotW, plotH = 146, 34, width - 164, 90
	for i = 0, 30 do
		local p = i / 30
		local e = 1 - (1 - p) ^ 5
		local point = previewDot(canvas, 3, RING_COLOR, 0, 5)
		point.Position = _udim2FromOffset(left + p * plotW, top + plotH - e * plotH)
	end
	local marker = previewDot(canvas, 11, window.Accent, 0, 8)
	previewBar(canvas, 18, height - 22, width - 36, 4, C.track, 5)
	local slider = previewDot(canvas, 13, window.Accent, 0, 8)
	previewText(canvas, "KEYBIND & MOTION", 10, 6, 160, C.dim)
	local info = previewText(canvas, "", width - 130, 6, 120, C.text, Enum.TextXAlignment.Right)

	local preview = { Frame = canvas, Type = "Keybind", Key = "RightShift", Speed = 1 }
	local pressed, auto, phase = 0, 2.2, 0

	function preview:SetKey(key)
		self.Key = keyName(key)
	end
	function preview:Feed(kind, key, value)
		if kind == "keybind" then
			self.Key = _tostring(value)
		elseif kind == "slider" and has(key, "animation", "нимац") then
			self.Speed = tonumber(value) or self.Speed
		end
	end

	window:_own(UserInputService.InputBegan:Connect(function(input)
		local name
		if input.UserInputType == Enum.UserInputType.Keyboard then
			name = keyName(input.KeyCode)
		else
			name = keyName(input.UserInputType)
		end
		if name == preview.Key then
			pressed = 0.18
		end
	end), card)

	function preview:Update(dt)
		local accent = window.Accent
		auto = auto - dt
		if auto <= 0 then
			auto, pressed = 2.4, 0.18
		end
		pressed = _mathMax(0, pressed - dt)
		cap.Position = _udim2FromOffset(18, pressed > 0 and 42 or 36)
		capStroke.Color = accent
		capLabel.Text = self.Key
		capLabel.TextColor3 = pressed > 0 and accent or C.text
		phase = (phase + dt * self.Speed / 1.3) % 1.35
		local p = _mathMin(phase, 1)
		local e = 1 - (1 - p) ^ 5
		marker.Position = _udim2FromOffset(left + p * plotW, top + plotH - e * plotH)
		marker.BackgroundColor3 = accent
		slider.Position = _udim2FromOffset(18 + e * (width - 36), height - 20)
		slider.BackgroundColor3 = accent
		info.Text = string.format("SPEED x%.1f", self.Speed)
	end

	return finishPreview(card, preview, height)
end

local PREVIEW_ALIASES = {
	silentaim = "SilentAim", silent = "SilentAim", aim = "SilentAim",
	bulletspread = "BulletSpread", spread = "BulletSpread", recoil = "BulletSpread",
	trigger = "Trigger", triggerbot = "Trigger",
	movement = "Movement", speed = "Movement", fly = "Movement", jump = "Movement",
	keybind = "Keybind", settings = "Keybind",
	hitbox = "Hitbox", fov = "Fov",
}

-- Вкладки с такими названиями получают превью сами, даже если main.lua о них не знает.
local function autoPreviewFor(name)
	local text = string.lower(name)
	if has(text, "silent") then
		return "SilentAim"
	elseif has(text, "spread", "recoil") then
		return "BulletSpread"
	elseif has(text, "trigger") then
		return "Trigger"
	elseif has(text, "movement", "speed", "fly") then
		return "Movement"
	elseif has(text, "setting") or has(name, "астройк") then
		return "Keybind"
	end
	return nil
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
		OnClick = options.OnClick,
		Tabs = {},
		AccentPresets = ACCENTS,
		_currentTab = nil,
		_accentListeners = {},
		_accentOwners = {},
		_fpsCallbacks = {},
		_fpsOwners = {},
		_tabCallbacks = {},
		_tabOwners = {},
		_sessionCallbacks = {},
		_sessionOwners = {},
		_moduleCallbacks = {},
		_moduleOwners = {},
		_resetCallbacks = {},
		_resetOwners = {},
		_visibilityCallbacks = {},
		_visibilityOwners = {},
		_visualConnections = {},
		_animators = {},
		_animatorOwners = {},
		_fpsUpdateScheduled = false,
		_sessionStartedAt = _osClock(),
		_lastSessionSecond = -1,
		_fpsValue = 60,
		_fpsFrames = 0,
		_fpsElapsed = 0,
		_connections = {},
		_connectionOwners = {},
		_minimized = false,
		_closed = false,
		_reaperEnabled = options.Reaper ~= false,
		_particlesEnabled = options.Particles ~= false,
		_autoPreviews = options.AutoPreviews ~= false,
		_dockViewport = DESIGN_WIDTH - EDGE * 2 - 12,
	}, Window)

	self.ScreenGui = _instanceNew("ScreenGui")
	self.ScreenGui.Name = "VavilonUI"
	self.ScreenGui.ResetOnSpawn = false
	self.ScreenGui.IgnoreGuiInset = true
	self.ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	self.ScreenGui.Parent = player:WaitForChild("PlayerGui")
	Nova:RegisterThemeRoot(self.ScreenGui)

	-- Root не обрезает детей: Жнец выходит за пределы окна
	self.Root = makeFrame(self.ScreenGui, "Root", _udim2FromScale(1, 1), _udim2FromOffset(0, 0), C.white, 1)
	self.Root.ClipsDescendants = false
	self.UIScale = _instanceNew("UIScale")
	self.UIScale.Scale = 1

	self.Frame = makeFrame(
		self.Root,
		"Window",
		_udim2FromOffset(DESIGN_WIDTH, DESIGN_HEIGHT),
		_udim2FromScale(0.5, 0.5),
		C.bg,
		0,
		16,
		C.border,
		1
	)
	self.Frame.Active = true
	self.Frame.ClipsDescendants = true
	self.Frame.AnchorPoint = _v2New(0.5, 0.5)
	self.Frame.ZIndex = 2
	self.UIScale.Parent = self.Frame

	self._accentDriver = makeFrame(self.Frame, "AccentDriver", _udim2FromOffset(1, 1), _udim2FromOffset(-10, -10), initialAccent, 1)
	self._accentDriver.Visible = false
	self._accentDriver:GetPropertyChangedSignal("BackgroundColor3"):Connect(function()
		if self._closed then
			return
		end
		self:_notifyAccent(self._accentDriver.BackgroundColor3)
	end)

	self._particleLayer = createParticles(self)
	self._particleLayer.Visible = self._particlesEnabled

	---------------------------------------------------------------- шапка
	self.Logo = makeLabel(self.Frame, "Logo", _tostring(options.Title or "VAVILON"), _udim2FromOffset(112, 30), _udim2FromOffset(18, 17), 18, initialAccent, FONT_BOLD)
	self.Logo.ZIndex = 5
	self:_registerAccent(function(accent)
		self.Logo.TextColor3 = accent
	end)
	makeFrame(self.Frame, "LogoDivider", _udim2FromOffset(1, 30), _udim2FromOffset(132, 18), C.border, 0).ZIndex = 5

	self.HeaderTitle = makeLabel(self.Frame, "HeaderTitle", "Dashboard", _udim2FromOffset(420, 24), _udim2FromOffset(146, 13), 18, C.text, FONT_BOLD)
	self.HeaderTitle.ZIndex = 5
	self.HeaderSubtitle = makeLabel(self.Frame, "HeaderSubtitle", "Overview and quick actions", _udim2FromOffset(420, 16), _udim2FromOffset(146, 37), 12, C.dim)
	self.HeaderSubtitle.ZIndex = 5

	local dragArea = makeFrame(self.Frame, "DragArea", _udim2FromOffset(DESIGN_WIDTH - 244, HEADER_HEIGHT - 2), _udim2FromOffset(0, 0), C.white, 1)
	dragArea.Active = true
	dragArea.ZIndex = 6
	dragArea.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			self:_closePopup()
			local absolutePosition = self.Frame.AbsolutePosition
			local rootPosition = self.Root.AbsolutePosition
			self.Frame.AnchorPoint = _v2New(0, 0)
			self.Frame.Position = _udim2FromOffset(absolutePosition.X - rootPosition.X, absolutePosition.Y - rootPosition.Y)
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
		self.Frame.Position = _udim2FromOffset(position.X.Offset + delta.X, position.Y.Offset + delta.Y)
		self._lastDragPosition = input.Position
	end))
	self:_own(UserInputService.InputEnded:Connect(function(input)
		if self._dragging and (input == self._dragInput or input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
			self._dragging = false
			self._dragInput = nil
		end
	end))

	local actions = makeFrame(self.Frame, "HeaderActions", _udim2FromOffset(220, 32), _udim2New(1, -236, 0, 17), C.white, 1)
	actions.ZIndex = 7
	local actionsLayout = _instanceNew("UIListLayout")
	actionsLayout.FillDirection = Enum.FillDirection.Horizontal
	actionsLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	actionsLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	actionsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	actionsLayout.Padding = UDim.new(0, 8)
	actionsLayout.Parent = actions

	local status = makeFrame(actions, "StatusCard", _udim2FromOffset(132, 30), _udim2FromOffset(0, 0), C.card, 0, 15, C.border, 1)
	status.LayoutOrder = 1
	local statusGlow = makeFrame(status, "StatusGlow", _udim2FromOffset(12, 12), _udim2FromOffset(10, 9), C.green, 0.7)
	addCircleCorner(statusGlow)
	statusGlow:SetAttribute("NovaFixedColor", true)
	local statusDot = makeFrame(status, "StatusDot", _udim2FromOffset(6, 6), _udim2FromOffset(13, 12), C.green, 0)
	addCircleCorner(statusDot)
	statusDot:SetAttribute("NovaFixedColor", true)
	makeLabel(status, "Ready", "Ready", _udim2FromOffset(44, 30), _udim2FromOffset(28, 0), 12, C.text)
	self.FPSLabel = makeLabel(status, "FPS", "60 FPS", _udim2FromOffset(52, 30), _udim2FromOffset(70, 0), 11, C.dim, FONT_BOLD, Enum.TextXAlignment.Right)
	setDescendantZIndex(status, 8)

	self.MinimizeButton = makeTextButton(actions, "MinimizeButton", _udim2FromOffset(32, 32), _udim2FromOffset(0, 0), "")
	self.MinimizeButton.LayoutOrder = 2
	self.MinimizeButton.ZIndex = 8
	self.MinimizeButton.TextSize = 18
	addCorner(self.MinimizeButton, 8)
	local minimizeIcon = makeLineFrame(self.MinimizeButton, 8, 16, 24, 16, C.text, 1.6)
	minimizeIcon.ZIndex = 9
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

	self.CloseButton = makeTextButton(actions, "CloseButton", _udim2FromOffset(32, 32), _udim2FromOffset(0, 0), "")
	self.CloseButton.LayoutOrder = 3
	self.CloseButton.ZIndex = 8
	self.CloseButton.TextSize = 18
	addCorner(self.CloseButton, 8)
	local closeIconA = makeLineFrame(self.CloseButton, 10, 10, 22, 22, C.text, 1.6)
	local closeIconB = makeLineFrame(self.CloseButton, 22, 10, 10, 22, C.text, 1.6)
	closeIconA.ZIndex = 9
	closeIconB.ZIndex = 9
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
		if _type(self.OnClose) == "function" then
			self.OnClose()
		else
			self:Destroy()
		end
	end)
	self:_watchClickTarget(self.MinimizeButton)
	self:_watchClickTarget(self.CloseButton)

	---------------------------------------------------------------- плавающий док вкладок
	local dockWidth = DESIGN_WIDTH - EDGE * 2
	self._dockShadow = makeFrame(self.Frame, "DockShadow", _udim2FromOffset(dockWidth, DOCK_HEIGHT), _udim2FromOffset(EDGE, DOCK_TOP + 5), _color3New(0, 0, 0), 0.65, 22)
	self._dockShadow.ZIndex = 3
	self.Sidebar = makeFrame(self.Frame, "Dock", _udim2FromOffset(dockWidth, DOCK_HEIGHT), _udim2FromOffset(EDGE, DOCK_TOP), C.sidebar, 0, 22, C.border, 1)
	self.Sidebar.ZIndex = 4
	self.Sidebar.ClipsDescendants = true
	local dockGradient = _instanceNew("UIGradient")
	dockGradient.Rotation = 90
	dockGradient.Color = ColorSequence.new(_color3New(1, 1, 1), _color3FromRGB(206, 206, 228))
	dockGradient.Parent = self.Sidebar

	self.TabScroll = _instanceNew("ScrollingFrame")
	self.TabScroll.Name = "TabScroll"
	self.TabScroll.Size = _udim2New(1, -12, 1, 0)
	self.TabScroll.Position = _udim2FromOffset(6, 0)
	self.TabScroll.BackgroundTransparency = 1
	self.TabScroll.BorderSizePixel = 0
	self.TabScroll.ClipsDescendants = true
	self.TabScroll.ScrollBarThickness = 0
	self.TabScroll.ScrollBarImageColor3 = C.track
	self.TabScroll.ScrollBarImageTransparency = 1
	self.TabScroll.ScrollingDirection = Enum.ScrollingDirection.X
	self.TabScroll.CanvasSize = _udim2FromOffset(0, 0)
	self.TabScroll.Active = true
	self.TabScroll.Parent = self.Sidebar

	self.TabHolder = makeFrame(self.TabScroll, "TabHolder", _udim2FromOffset(0, DOCK_HEIGHT), _udim2FromOffset(0, 0), C.white, 1)

	self.ActivePill = makeFrame(self.TabHolder, "ActivePill", _udim2FromOffset(80, 34), _udim2FromOffset(0, 5), initialAccent, 0.84, 17, initialAccent, 1)
	self.ActivePill.ZIndex = 1
	local pillStroke = self.ActivePill:FindFirstChildOfClass("UIStroke")
	if pillStroke then
		pillStroke.Transparency = 0.6
	end

	self.TabList = makeFrame(self.TabHolder, "TabList", _udim2FromOffset(0, DOCK_HEIGHT), _udim2FromOffset(0, 0), C.white, 1)
	self.TabList.ZIndex = 2
	local tabLayout = _instanceNew("UIListLayout")
	tabLayout.FillDirection = Enum.FillDirection.Horizontal
	tabLayout.SortOrder = Enum.SortOrder.LayoutOrder
	tabLayout.Padding = UDim.new(0, DOCK_GAP)
	tabLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
	tabLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	tabLayout.Parent = self.TabList
	self.TabLayout = tabLayout

	self.ActiveStripe = makeFrame(self.TabHolder, "ActiveStripe", _udim2FromOffset(22, 3), _udim2FromOffset(0, DOCK_HEIGHT - 6), initialAccent, 0, 2)
	self.ActiveStripe.ZIndex = 3
	self:_registerAccent(function(accent)
		self.ActivePill.BackgroundColor3 = accent
		self.ActivePill.BackgroundTransparency = 0.84
		if pillStroke then
			pillStroke.Color = accent
			pillStroke.Transparency = 0.6
		end
		self.ActiveStripe.BackgroundColor3 = accent
	end)

	self:_own(UserInputService.InputChanged:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.MouseWheel or not self:IsVisible() then
			return
		end
		if not pointInside(self.TabScroll, input.Position) then
			return
		end
		local limit = _mathMax(0, self:_dockWidth() - self._dockViewport)
		cancelTween(self._dockTween)
		self.TabScroll.CanvasPosition = _v2New(clamp(self.TabScroll.CanvasPosition.X - input.Position.Z * 80, 0, limit), 0)
	end))

	---------------------------------------------------------------- рабочая область и слой попапов
	-- CanvasGroup обрезает даже повёрнутые линии (ClipsDescendants их не режет)
	self.Workspace = _instanceNew("CanvasGroup")
	self.Workspace.Name = "Workspace"
	self.Workspace.Size = _udim2FromOffset(PAGE_WIDTH, PAGE_HEIGHT)
	self.Workspace.Position = _udim2FromOffset(EDGE, PAGE_TOP)
	self.Workspace.BackgroundTransparency = 1
	self.Workspace.BorderSizePixel = 0
	self.Workspace.ZIndex = 3
	self.Workspace.Parent = self.Frame

	self.PopupLayer = makeFrame(self.Root, "Popups", _udim2FromScale(1, 1), _udim2FromOffset(0, 0), C.white, 1)
	self.PopupLayer.ZIndex = 50
	self:_own(UserInputService.InputBegan:Connect(function(input)
		local info = self._popupInfo
		if not info then
			return
		end
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		if not pointInside(info.Popup, input.Position) and not pointInside(info.Anchor, input.Position) then
			self:_closePopup()
		end
	end))

	local viewport = _workspace.CurrentCamera and _workspace.CurrentCamera.ViewportSize or _v2New(DESIGN_WIDTH, DESIGN_HEIGHT)
	self._viewport = viewport
	local scale = self:_computeScale(viewport)
	self._scale = scale
	self.UIScale.Scale = scale
	self.Frame.AnchorPoint = _v2New(0.5, 0.5)
	self.Frame.Position = _udim2FromScale(0.5, 0.5)

	self:_registerVisibilityCallback(function(visible)
		if visible then
			self:_startVisualLoops()
		else
			self:_stopVisualLoops()
		end
	end)

	self._reaper = buildReaper(self, self.Root)

	self:_installClickSounds()
	return self
end

function Window:AddTab(name, subtitle, title)
	local index = #self.Tabs + 1
	local tab = setmetatable({
		Window = self,
		Index = index,
		Name = _tostring(name or "Tab" .. index),
		Subtitle = _tostring(subtitle or ""),
		Title = _tostring(title or name or ("Tab " .. index)),
		Cards = {},
		Selected = false,
		ModuleEnabled = false,
		_hovered = false,
		_previews = {},
		_previewByType = {},
		_values = {},
		_valueKeys = {},
		_order = 0,
	}, Tab)
	local textWidth = measureText(tab.Name, 13)
	tab._width = textWidth + 62
	tab.Button = makeTextButton(self.TabList, "Tab" .. index, _udim2FromOffset(tab._width, 34), _udim2FromOffset(0, 0), "")
	tab.Button.LayoutOrder = index
	tab.Button.Visible = true
	tab.Button.ZIndex = 4
	addCorner(tab.Button, 17)
	tab.Icon = makeVectorIcon(tab.Button, TAB_ICON_KINDS[tab.Name] or "info", _udim2FromOffset(12, 8), C.dim)
	tab.Icon.Frame.Visible = true
	tab.Icon.Frame.ZIndex = 5
	tab.Label = makeLabel(tab.Button, "Label", tab.Name, _udim2FromOffset(textWidth + 4, 34), _udim2FromOffset(36, 0), 13, C.dim)
	tab.Label.Visible = true
	tab.Label.ZIndex = 5
	local indicator = makeFrame(tab.Button, "ModuleIndicator", _udim2FromOffset(10, 10), _udim2FromOffset(textWidth + 44, 12), C.green, 0)
	addCircleCorner(indicator)
	indicator:SetAttribute("NovaFixedColor", true)
	indicator.ZIndex = 5
	local dot = makeFrame(indicator, "Dot", _udim2FromOffset(4, 4), _udim2FromOffset(3, 3), C.white, 0)
	addCircleCorner(dot)
	indicator.Visible = false
	tab.ModuleIndicator = indicator

	tab.Page = _instanceNew("ScrollingFrame")
	tab.Page.Name = "Page" .. index
	tab.Page.Size = _udim2FromScale(1, 1)
	tab.Page.Position = _udim2FromOffset(0, 0)
	tab.Page.BackgroundTransparency = 1
	tab.Page.BorderSizePixel = 0
	tab.Page.CanvasSize = _udim2FromOffset(0, 0)
	tab.Page.AutomaticCanvasSize = Enum.AutomaticSize.Y
	tab.Page.ScrollingDirection = Enum.ScrollingDirection.Y
	tab.Page.ScrollBarThickness = 4
	tab.Page.ScrollBarImageColor3 = C.track
	tab.Page.ScrollBarImageTransparency = 0
	tab.Page.Active = true
	tab.Page.Visible = false
	local pageLayout = _instanceNew("UIListLayout")
	pageLayout.SortOrder = Enum.SortOrder.LayoutOrder
	pageLayout.Padding = UDim.new(0, COLUMN_GAP)
	pageLayout.Parent = tab.Page
	local pagePadding = _instanceNew("UIPadding")
	pagePadding.PaddingTop = UDim.new(0, 2)
	pagePadding.PaddingLeft = UDim.new(0, 1)
	pagePadding.PaddingRight = UDim.new(0, 11)
	pagePadding.PaddingBottom = UDim.new(0, 10)
	pagePadding.Parent = tab.Page
	tab.Page.Parent = self.Workspace
	tab.Page:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
		self:_closePopup()
	end)

	_tableInsert(self.Tabs, tab)
	self:_layoutDock()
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
	self:_watchClickTarget(tab.Button)
	self:_registerAccent(function()
		tab:Refresh()
	end, tab)
	if #self.Tabs == 1 then
		self:SelectTab(tab, true)
	end
	if self._autoPreviews then
		local kind = autoPreviewFor(tab.Name)
		if kind then
			task.defer(function()
				if not self._closed and tab.Button.Parent then
					tab:AddPreview(kind)
				end
			end)
		end
	end
	return tab
end

function Tab:Refresh()
	if not self.Button then
		return
	end
	local hovered = self._hovered and true or false
	local textColor = self.Selected and C.text or C.dim:Lerp(C.text, hovered and 1 or 0)
	self.Label.TextColor3 = textColor
	self.Label.TextTransparency = 0
	self.Icon:SetColor(self.Selected and self.Window.Accent:Lerp(C.white, 0.25) or textColor)
	self.Button.BackgroundColor3 = hovered and not self.Selected and C.frame or C.white
	self.Button.BackgroundTransparency = hovered and not self.Selected and 0 or 1
end

function Tab:SetModuleEnabled(enabled)
	local nextValue = not not enabled
	if self.ModuleEnabled == nextValue then
		return
	end
	self.ModuleEnabled = nextValue
	if self.ModuleIndicator then
		self.ModuleIndicator.Visible = self.ModuleEnabled
	end
	self.Window:_notifyModuleChanged()
end

function Tab:_reflow()
	-- Раскладкой занимаются UIListLayout и AutomaticSize; метод оставлен для совместимости.
end

-- Ряд из двух колонок; карточка "full" закрывает ряд, и следующие начинаются под ней.
function Tab:_columnsRow()
	if self._columns then
		return self._columns
	end
	self._order = self._order + 1
	local row = makeFrame(self.Page, "Row", _udim2New(1, 0, 0, 0), _udim2FromOffset(0, 0), C.white, 1)
	row.AutomaticSize = Enum.AutomaticSize.Y
	row.LayoutOrder = self._order
	local columns = { Row = row }
	for index = 1, 2 do
		local column = makeFrame(row, "Column" .. index, _udim2New(0.5, -COLUMN_GAP / 2, 0, 0),
			_udim2New((index - 1) * 0.5, (index - 1) * COLUMN_GAP / 2, 0, 0), C.white, 1)
		column.AutomaticSize = Enum.AutomaticSize.Y
		local layout = _instanceNew("UIListLayout")
		layout.SortOrder = Enum.SortOrder.LayoutOrder
		layout.Padding = UDim.new(0, COLUMN_GAP)
		layout.Parent = column
		columns[index] = column
	end
	self._columns = columns
	return columns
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
		_order = 0,
	}, Card)
	local parent
	if column == "full" then
		parent = self.Page
		self._columns = nil
	else
		parent = self:_columnsRow()[column + 1]
	end
	self._order = self._order + 1
	local slot = makeFrame(parent, "CardSlot", _udim2New(1, 0, 0, 0), _udim2FromOffset(0, 0), C.white, 1)
	slot.AutomaticSize = Enum.AutomaticSize.Y
	slot.LayoutOrder = self._order
	card.Slot = slot
	card.Frame = makeFrame(slot, "Card", _udim2New(1, 0, 0, 0), _udim2FromOffset(0, 0), C.card, 0, 12, C.border, 1)
	card.Frame.AutomaticSize = Enum.AutomaticSize.Y
	card.Frame.ZIndex = 2
	attachCardEffects(self.Window, card.Frame)
	card.Content = makeFrame(card.Frame, "Content", _udim2New(1, 0, 0, 0), _udim2FromOffset(0, 0), C.white, 1)
	card.Content.AutomaticSize = Enum.AutomaticSize.Y
	card.Content.ZIndex = 3
	local padding = _instanceNew("UIPadding")
	padding.PaddingTop = UDim.new(0, CARD_PADDING_Y)
	padding.PaddingBottom = UDim.new(0, CARD_PADDING_Y)
	padding.PaddingLeft = UDim.new(0, CARD_PADDING_X)
	padding.PaddingRight = UDim.new(0, CARD_PADDING_X)
	padding.Parent = card.Content
	local list = _instanceNew("UIListLayout")
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Padding = UDim.new(0, CARD_SPACING)
	list.Parent = card.Content
	_tableInsert(self.Cards, card)
	if title and title ~= "" then
		local header = makeFrame(card.Content, "TitleRow", _udim2New(1, 0, 0, CARD_TITLE_HEIGHT), _udim2FromOffset(0, 0), C.white, 1)
		header.LayoutOrder = 0
		local dot = makeFrame(header, "TitleDot", _udim2FromOffset(6, 6), _udim2FromOffset(3, 5), self.Window.Accent, 0)
		addCircleCorner(dot)
		local titleLabel = makeLabel(header, "Title", _tostring(title), _udim2FromOffset(_mathMax(1, width - 50), CARD_TITLE_HEIGHT), _udim2FromOffset(14, 0), 11, C.dim)
		titleLabel.TextTransparency = 0
		setDescendantZIndex(header, 3)
		self.Window:_registerAccent(function(accent)
			dot.BackgroundColor3 = accent
		end, card)
		card._contentBottom = CARD_PADDING_Y + CARD_TITLE_HEIGHT
		card._contentY = card._contentBottom + CARD_SPACING
	end
	card:_refreshHeight()
	return card
end

function Tab:ClearCards()
	local owners = {}
	for _, card in _ipairs(self.Cards) do
		owners[card] = true
		for _, keybind in _ipairs(card._keybinds or {}) do
			_pcall(function()
				keybind:StopListening()
			end)
		end
	end
	if self.Window and self.Window._removeListeners then
		self.Window:_removeListeners(owners)
		self.Window:_closePopup()
	end
	for _, card in _ipairs(self.Cards) do
		if card.Slot then
			card.Slot:Destroy()
		end
	end
	for _, child in _ipairs(self.Page:GetChildren()) do
		if child.Name == "Row" then
			child:Destroy()
		end
	end
	self._columns = nil
	self.Cards = {}
	self._previews = {}
	self._previewByType = {}
	self._values = {}
	self._valueKeys = {}
end

-- Tab:AddPreview("SilentAim" | "BulletSpread" | "Trigger" | "Movement" | "Keybind" | "Hitbox" | "Fov", column, title)
function Tab:AddPreview(kind, column, title)
	local key = string.gsub(string.lower(_tostring(kind or "")), "[%s_%-]", "")
	local name = PREVIEW_ALIASES[key]
	if not name then
		warn("Nova: unknown preview type " .. _tostring(kind))
		return nil
	end
	local existing = self._previewByType[name]
	if existing and existing.Frame and existing.Frame.Parent then
		return existing
	end
	local card = self:AddCard(title or "PREVIEW", column == nil and 1 or column)
	local preview
	if name == "Hitbox" then
		preview = card:AddHitboxPreview()
	elseif name == "Fov" then
		preview = card:AddFovPreview()
	else
		preview = PREVIEW[name](card)
	end
	preview.Card = card
	self._previewByType[name] = preview
	if preview.Feed then
		_tableInsert(self._previews, preview)
		for _, id in _ipairs(self._valueKeys) do
			local entry = self._values[id]
			_pcall(preview.Feed, preview, entry[1], entry[2], entry[3], entry[4], entry[5])
		end
		preview:Update(0, _osClock())
	end
	return preview
end

function Card:_refreshHeight()
	self.Height = _mathMax(32, self._contentBottom + CARD_PADDING_Y)
	self.Tab:_reflow()
end

function Card:_addControl(control, height)
	self._order = self._order + 1
	control.LayoutOrder = self._order
	control.Position = _udim2FromOffset(0, 0)
	control.Size = _udim2FromOffset(_mathMax(1, self.Width - CARD_PADDING_X * 2), height)
	control.Parent = self.Content
	setDescendantZIndex(control, 3)
	self._contentBottom = self._contentY + height
	self._contentY = self._contentBottom + CARD_SPACING
	self:_refreshHeight()
	return control
end

function Card:AddLabel(text, textSize, color, parent)
	textSize = textSize or 14
	local label = makeLabel(
		parent or self.Frame,
		"Label",
		_tostring(text or ""),
		_udim2FromOffset(_mathMax(1, self.Width - CARD_PADDING_X * 2), textSize + 8),
		_udim2FromOffset(0, 0),
		textSize,
		color or C.text,
		textSize >= 20 and FONT_BOLD or FONT_REGULAR
	)
	if not parent then
		self:_addControl(label, textSize + 8)
	end
	return label
end

function Card:AddFixedLabel(text, textSize, color, parent)
	local label = self:AddLabel(text, textSize, color, parent)
	label:SetAttribute("NovaFixedTextColor", true)
	return label
end

function Card:AddFPSGraph()
	local width = self.Width - CARD_PADDING_X * 2
	local height = 75
	local container = makeFrame(self.Frame, "FPSGraph", _udim2FromOffset(width, height), _udim2FromOffset(0, 0), C.frame, 0, 8, C.border, 1)
	container.ClipsDescendants = true
	local plotX = 6
	local plotY = 6
	local plotWidth = _mathMax(1, width - 12)
	local plotHeight = _mathMax(1, height - 12)
	local baseY = plotY + plotHeight
	local pointCount = 32
	local segmentWidth = plotWidth / (pointCount - 1)
	local gridLines = {}
	for i = 1, 2 do
		local y = plotY + plotHeight * i / 3
		local line = makeLineFrame(container, plotX, y, plotX + plotWidth, y, C.border, 1)
		line.Name = "FPSGrid"
		line.BackgroundTransparency = 0.4
		line.ZIndex = 1
		_tableInsert(gridLines, line)
	end
	for i = 1, 4 do
		local x = plotX + plotWidth * i / 5
		local line = makeLineFrame(container, x, plotY, x, baseY, C.border, 1)
		line.Name = "FPSGrid"
		line.BackgroundTransparency = 0.4
		line.ZIndex = 1
		_tableInsert(gridLines, line)
	end

	local fillSegments = {}
	for _ = 1, pointCount - 1 do
		local fill = makeFrame(container, "FPSFill", _udim2FromOffset(segmentWidth + 0.5, 1), _udim2FromOffset(plotX, baseY), self.Window.Accent, 0.88)
		fill.ZIndex = 2
		fill.Visible = false
		_tableInsert(fillSegments, fill)
	end
	local lines = {}
	for _ = 1, pointCount - 1 do
		local line = makeLineFrame(container, plotX, baseY, plotX + segmentWidth, baseY, self.Window.Accent, 2)
		line.Name = "FPSLine"
		line.ZIndex = 3
		line.Visible = false
		_tableInsert(lines, line)
	end

	local graph = {
		Frame = container,
		Window = self.Window,
		Tab = self.Tab,
		History = {},
		Points = {},
		MsHistory = {},
		GridLines = gridLines,
		FillSegments = fillSegments,
		Lines = lines,
		PlotX = plotX,
		PlotY = plotY,
		PlotWidth = plotWidth,
		PlotHeight = plotHeight,
		BaseY = baseY,
		PointCount = pointCount,
		SegmentWidth = segmentWidth,
		MaxFPS = 144,
	}
	for i = 1, pointCount do
		graph.Points[i] = { X = 0, Y = 0, Valid = false }
	end

	function graph:_render()
		if not self.Window:IsVisible() or self.Window.CurrentTab ~= self.Tab then
			return
		end
		local points = self.Points
		local offset = self.PointCount - #self.History
		for i = 1, self.PointCount do
			local point = points[i]
			point.Valid = false
			local historyIndex = i - offset
			if historyIndex >= 1 then
				local value = self.History[historyIndex] or 0
				local ratio = clamp(value / self.MaxFPS, 0, 1)
				point.X = self.PlotX + (i - 1) * self.SegmentWidth
				point.Y = self.BaseY - self.PlotHeight * ratio
				point.Valid = true
			end
		end
		for i = 1, self.PointCount - 1 do
			local left = points[i]
			local right = points[i + 1]
			local fill = self.FillSegments[i]
			local line = self.Lines[i]
			if left.Valid and right.Valid then
				local fillHeight = _mathMax(0, self.BaseY - _mathMin(left.Y, right.Y))
				fill.Size = _udim2FromOffset(self.SegmentWidth + 0.5, fillHeight)
				fill.Position = _udim2FromOffset(left.X, self.BaseY - fillHeight)
				fill.BackgroundColor3 = self.Window.Accent
				fill.BackgroundTransparency = 0.88
				fill.Visible = fillHeight > 0
				positionLine(line, left.X, left.Y, right.X, right.Y, 2)
				line.BackgroundColor3 = self.Window.Accent
				line.Visible = true
			else
				fill.Visible = false
				line.Visible = false
			end
		end
	end

	function graph:_updateStats()
		if #self.MsHistory == 0 then
			return
		end
		local sum = 0
		local peak = 0
		for _, value in _ipairs(self.MsHistory) do
			sum = sum + value
			peak = _mathMax(peak, value)
		end
		if self.AverageRow then
			self.AverageRow:SetValue(string.format("%.1f ms", sum / #self.MsHistory))
		end
		if self.PeakRow then
			self.PeakRow:SetValue(string.format("%.1f ms", peak))
		end
	end

	function graph:SetInfoRows(averageRow, peakRow)
		self.AverageRow = averageRow
		self.PeakRow = peakRow
		self:_updateStats()
	end

	function graph:Push(fps, frameMs)
		if not self.Window:IsVisible() then
			return
		end
		_tableInsert(self.History, fps)
		_tableInsert(self.MsHistory, frameMs)
		if #self.History > self.PointCount then
			_tableRemove(self.History, 1)
		end
		if #self.MsHistory > self.PointCount then
			_tableRemove(self.MsHistory, 1)
		end
		if self.Window.CurrentTab == self.Tab then
			self:_render()
			self:_updateStats()
		end
	end

	self:_addControl(container, height)
	for _, gridLine in _ipairs(gridLines) do
		gridLine.ZIndex = 3
	end
	for _, fill in _ipairs(fillSegments) do
		fill.ZIndex = 4
	end
	for _, line in _ipairs(lines) do
		line.ZIndex = 5
	end
	graph:_render()
	self.Window:_registerAccent(function(accent)
		for _, fill in _ipairs(fillSegments) do
			fill.BackgroundColor3 = accent
		end
		for _, line in _ipairs(lines) do
			line.BackgroundColor3 = accent
		end
	end, self)
	self.Window:_registerTabCallback(function(currentTab)
		if currentTab == self.Tab then
			graph:_render()
			graph:_updateStats()
		end
	end, self)
	self.Window:_registerFPSCallback(function(fps, frameMs)
		graph:Push(fps, frameMs)
	end, self)
	self.Window:_registerVisibilityCallback(function(visible)
		if visible and self.Window.CurrentTab == self.Tab then
			graph:_render()
			graph:_updateStats()
		end
	end, self)
	return graph
end

function Card:AddInfoRow(key, value)
	local width = self.Width - CARD_PADDING_X * 2
	local container = makeFrame(self.Frame, "InfoRow", _udim2FromOffset(width, 28), _udim2FromOffset(0, 0), C.white, 1)
	makeLabel(container, "Key", _tostring(key or ""), _udim2FromOffset(_mathFloor(width / 2), 20), _udim2FromOffset(0, 0), 13, C.dim)
	local valueLabel = makeLabel(container, "Value", _tostring(value or ""), _udim2FromOffset(_mathFloor(width / 2), 20), _udim2FromOffset(_mathFloor(width / 2), 0), 13, C.text, FONT_REGULAR, Enum.TextXAlignment.Right)
	makeFrame(container, "Line", _udim2FromOffset(width, 1), _udim2FromOffset(0, 22), C.border, 0)
	self:_addControl(container, 28)
	return {
		Frame = container,
		ValueLabel = valueLabel,
		SetValue = function(self, newValue)
			self.ValueLabel.Text = _tostring(newValue)
		end,
	}
end

function Card:AddStatTile(value, label, icon)
	local width = self.Width - CARD_PADDING_X * 2
	local container = makeFrame(self.Frame, "StatTileContainer", _udim2FromOffset(width, 56), _udim2FromOffset(0, 0), C.white, 1)
	local tile = buildStatTile(container, self.Window, 0, width, value, label, icon, self)
	self:_addControl(container, 56)
	return tile
end

function Card:AddStatRow(tiles)
	tiles = tiles or {}
	local count = _mathMax(1, #tiles)
	local width = self.Width - CARD_PADDING_X * 2
	local gap = 10
	local tileWidth = _mathFloor((width - gap * (count - 1)) / count)
	local container = makeFrame(self.Frame, "StatRow", _udim2FromOffset(width, 56), _udim2FromOffset(0, 0), C.white, 1)
	local rowLayout = _instanceNew("UIListLayout")
	rowLayout.FillDirection = Enum.FillDirection.Horizontal
	rowLayout.SortOrder = Enum.SortOrder.LayoutOrder
	rowLayout.Padding = UDim.new(0, gap)
	rowLayout.Parent = container
	local tileObjects = {}
	for index = 1, count do
		local data = tiles[index] or {}
		local tile = buildStatTile(
			container,
			self.Window,
			(index - 1) * (tileWidth + gap),
			tileWidth,
			data.Value or data[1],
			data.Label or data[2],
			data.Icon or data[3],
			self
		)
		tile.Frame.LayoutOrder = index
		_tableInsert(tileObjects, tile)
	end
	self:_addControl(container, 56)
	return container, tileObjects
end

function Card:AddButton(text, style, callback, parent)
	if _type(style) == "function" then
		callback = style
		style = "Secondary"
	end
	style = string.lower(_tostring(style or "Secondary"))
	local width = self.Width - CARD_PADDING_X * 2
	local button = makeTextButton(parent or self.Frame, "Button", _udim2FromOffset(width, 36), _udim2FromOffset(0, 0), _tostring(text or ""))
	if not parent then
		self:_addControl(button, 36)
	end
	button.BackgroundColor3 = C.frame
	button.BackgroundTransparency = 0
	button.TextTransparency = 0
	addCorner(button, 8)
	local stroke = addStroke(button, C.border, 1, 0)
	local glowStroke = addStroke(button, self.Window.Accent, 3, 0.75)
	local buttonState = {
		Hovered = false,
		Style = style,
	}

	local function apply(animated)
		local fill = C.frame
		local border = C.border
		local textColor = C.text
		if buttonState.Style == "primary" then
			fill = buttonState.Hovered and self.Window.Accent:Lerp(C.white, 0.1) or self.Window.Accent
			border = self.Window.Accent
			textColor = contrastText(fill, C.white)
		elseif buttonState.Style == "danger" or buttonState.Style == "dangersolid" then
			if buttonState.Style == "danger" then
				fill = buttonState.Hovered and C.dangerFillHover or C.dangerFill
				border = buttonState.Hovered and C.dangerBorder:Lerp(C.red, 0.7) or C.dangerBorder
				textColor = buttonState.Hovered and C.dangerTextHover or C.dangerText
			else
				fill = buttonState.Hovered and C.red:Lerp(C.white, 0.08) or C.red
				border = C.red
				textColor = contrastText(fill, C.white)
			end
		else
			fill = buttonState.Hovered and C.buttonHover or C.frame
			border = buttonState.Hovered and C.border:Lerp(self.Window.Accent, 0.55) or C.border
		end
		glowStroke.Color = self.Window.Accent
		glowStroke.Transparency = buttonState.Style == "primary" and 0.75 or 1
		if animated then
			cancelTween(buttonState.FillTween)
			cancelTween(buttonState.StrokeTween)
			buttonState.FillTween = tweenTo(button, {
				BackgroundColor3 = fill,
				BackgroundTransparency = 0,
				TextColor3 = textColor,
				TextTransparency = 0,
			}, 0.16)
			buttonState.StrokeTween = tweenTo(stroke, { Color = border, Transparency = 0 }, 0.16)
			buttonState.FillTween:Play()
			buttonState.StrokeTween:Play()
		else
			button.BackgroundColor3 = fill
			button.BackgroundTransparency = 0
			button.TextColor3 = textColor
			button.TextTransparency = 0
			stroke.Color = border
			stroke.Transparency = 0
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
		if _type(callback) == "function" then
			callback(button)
		end
	end)
	self.Window:_watchClickTarget(button)
	self.Window:_registerAccent(function()
		apply(false)
	end, self)
	apply(false)
	return button
end

local function makeChannelSlider(parent, window, label, x, y, width, minimum, maximum, value, onChange, owner)
	local container = makeFrame(parent, "Channel", _udim2FromOffset(width, 24), _udim2FromOffset(x, y), C.white, 1)
	container.Active = true
	window:_watchClickTarget(container)
	makeLabel(container, "Label", label, _udim2FromOffset(34, 24), _udim2FromOffset(0, 0), 11, C.dim)
	local valueLabel = makeLabel(container, "Value", "", _udim2FromOffset(36, 24), _udim2FromOffset(width - 36, 0), 11, C.text)
	valueLabel.TextXAlignment = Enum.TextXAlignment.Right
	local trackX = 38
	local trackWidth = _mathMax(40, width - 82)
	local track = makeFrame(container, "Track", _udim2FromOffset(trackWidth, 4), _udim2FromOffset(trackX, 10), C.track, 0, 2)
	local fill = makeFrame(track, "Fill", _udim2FromScale(0, 1), _udim2FromOffset(0, 0), ACCENTS.Violet, 0, 2)
	local thumb = makeFrame(container, "Thumb", _udim2FromOffset(10, 10), _udim2FromOffset(trackX - 5, 7), C.white, 0, 5)
	addStroke(thumb, C.border, 1, 0)
	local slider = { Value = value, Minimum = minimum, Maximum = maximum }

	function slider:SetValue(nextValue, silent)
		self.Value = clamp(tonumber(nextValue) or self.Value, self.Minimum, self.Maximum)
		local ratio = (self.Value - self.Minimum) / _mathMax(0.0001, self.Maximum - self.Minimum)
		fill.Size = _udim2FromScale(ratio, 1)
		thumb.Position = _udim2FromOffset(trackX + ratio * trackWidth - 5, 7)
		valueLabel.Text = string.format("%.0f", self.Value)
		if not silent and _type(onChange) == "function" then
			onChange(self.Value)
		end
	end

	local dragging = false
	local function updateFromInput(input)
		local scale = container.AbsoluteSize.X > 0 and container.AbsoluteSize.X / width or 1
		local localX = (input.Position.X - container.AbsolutePosition.X) / scale
		local ratio = clamp((localX - trackX) / trackWidth, 0, 1)
		slider:SetValue(minimum + (maximum - minimum) * ratio)
	end
	container.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			dragging = true
			updateFromInput(input)
		end
	end)
	window:_own(UserInputService.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			updateFromInput(input)
		end
	end), owner)
	window:_own(UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			dragging = false
		end
	end), owner)
	slider:SetValue(value, true)
	return slider
end

local function addToggleModeMenu(toggle, container, modes, initialMode, onMode, owner)
	if _type(modes) ~= "table" or #modes == 0 then
		return
	end
	toggle.Modes = modes
	toggle.DefaultMode = initialMode or modes[1]
	toggle.Mode = toggle.DefaultMode
	local popup = makeFrame(container, "ModePopup", _udim2FromOffset(120, #modes * 30 + 8), _udim2FromOffset(0, 0), C.popup, 0, 8, C.border, 1)
	local buttons = {}
	local function render()
		for index, mode in _ipairs(modes) do
			local selected = buttons[index] and toggle.Mode == mode
			if buttons[index] then
				buttons[index].BackgroundColor3 = selected and toggle.Window.Accent or C.frame
				buttons[index].TextColor3 = selected and contrastText(toggle.Window.Accent, C.white) or C.dim
				buttons[index].TextTransparency = 0
			end
		end
	end
	for index, mode in _ipairs(modes) do
		local button = makeTextButton(popup, "Mode" .. index, _udim2FromOffset(112, 28), _udim2FromOffset(4, 4 + (index - 1) * 30), mode)
		button.BackgroundTransparency = 0
		button.TextTransparency = 0
		button.TextSize = 12
		addCorner(button, 6)
		buttons[index] = button
		button.Activated:Connect(function()
			toggle:SetMode(mode)
			toggle.Window:_closePopup()
		end)
		toggle.Window:_watchClickTarget(button)
	end
	for _, child in _ipairs(popup:GetChildren()) do
		setDescendantZIndex(child, 1001)
	end
	adoptPopup(toggle.Window, popup, container)
	function toggle:SetMode(mode, silent)
		local valid = false
		for _, candidate in _ipairs(self.Modes) do
			valid = valid or candidate == mode
		end
		if not valid then
			return self.Mode
		end
		self.Mode = mode
		render()
		if self.ModePopup then
			self.ModePopup.Visible = false
		end
		if not silent then
			if _type(onMode) == "function" then
				onMode(mode, self)
			elseif _type(self.Callback) == "function" then
				self.Callback(self.Value, mode)
			end
		end
		return self.Mode
	end
	function toggle:GetMode()
		return self.Mode
	end
	toggle.ModePopup = popup
	container.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton2 then
			toggle.Window:_togglePopup(popup, container, true)
		end
	end)
	toggle.Window:_registerAccent(render, owner)
	render()
	return toggle
end

function Card:AddToggle(label, initialValue, callback, description, modes, initialMode, onMode)
	if _type(description) == "table" then
		modes = description
		description = nil
	end
	if _type(modes) == "table" and modes.Modes then
		local options = modes
		modes = options.Modes
		initialMode = options.Mode or options.InitialMode
		onMode = options.OnMode or options.Callback
	end
	if _type(initialValue) == "string" then
		local oldDescription = initialValue
		initialValue = callback
		callback = description
		description = oldDescription
	elseif _type(callback) == "string" then
		local oldDescription = callback
		callback = description
		description = oldDescription
	end
	local width = self.Width - CARD_PADDING_X * 2
	local height = description and 44 or 32
	local container = makeTextButton(self.Frame, "Toggle", _udim2FromOffset(width, height), _udim2FromOffset(0, 0), "")
	local hoverBackground = makeFrame(container, "Hover", _udim2FromOffset(width + 16, height + 4), _udim2FromOffset(-8, -2), C.white, 1, 8)
	hoverBackground.ZIndex = 1
	local labelObject = makeLabel(container, "Label", _tostring(label or ""), _udim2FromOffset(_mathMax(1, width - 60), 20), _udim2FromOffset(0, description and 3 or 6), 14, C.text)
	labelObject.ZIndex = 2
	labelObject.TextTruncate = Enum.TextTruncate.AtEnd
	if description then
		makeLabel(container, "Description", _tostring(description), _udim2FromOffset(_mathMax(1, width - 60), 16), _udim2FromOffset(0, 22), 11, C.dim).ZIndex = 2
	end
	local trackX = width - 42
	local trackY = (height - 22) / 2
	local track = makeFrame(container, "Track", _udim2FromOffset(42, 22), _udim2FromOffset(trackX, trackY), C.track, 0, 11)
	track.ZIndex = 2
	local glow = addStroke(track, self.Window.Accent, 3, 1)
	local knob = makeFrame(container, "Knob", _udim2FromOffset(16, 16), _udim2FromOffset(trackX + 3, trackY + 3), C.knobOff, 0)
	addCircleCorner(knob)
	knob.ZIndex = 3

	local window, tab = self.Window, self.Tab
	local toggle = {
		Frame = container,
		Window = window,
		Value = not not initialValue,
		DefaultValue = not not initialValue,
		Callback = callback,
	}
	function toggle:_render(animated)
		local on = self.Value
		local trackColor = C.track:Lerp(self.Window.Accent, on and 1 or 0)
		local knobColor = C.knobOff:Lerp(C.white, on and 1 or 0)
		local knobX = trackX + (on and 23 or 3)
		glow.Color = self.Window.Accent
		glow.Transparency = on and 0.75 or 1
		if animated then
			cancelTween(self._trackTween)
			cancelTween(self._knobTween)
			cancelTween(self._knobColorTween)
			self._trackTween = tweenTo(track, { BackgroundColor3 = trackColor }, 0.18)
			self._knobTween = tweenTo(knob, { Position = _udim2FromOffset(knobX, trackY + 3) }, 0.18)
			self._knobColorTween = tweenTo(knob, { BackgroundColor3 = knobColor }, 0.18)
			self._trackTween:Play()
			self._knobTween:Play()
			self._knobColorTween:Play()
		else
			track.BackgroundColor3 = trackColor
			knob.Position = _udim2FromOffset(knobX, trackY + 3)
			knob.BackgroundColor3 = knobColor
		end
	end
	function toggle:SetValue(value, silent)
		self.Value = not not value
		self:_render(true)
		window:_feed(tab, "toggle", label, self.Value)
		if not silent and _type(self.Callback) == "function" then
			self.Callback(self.Value)
		end
		return self.Value
	end
	function toggle:GetValue()
		return self.Value
	end
	container.Activated:Connect(function()
		if toggle.ModePopup then
			toggle.ModePopup.Visible = false
		end
		toggle:SetValue(not toggle.Value)
	end)
	self.Window:_watchClickTarget(container)
	container.MouseEnter:Connect(function()
		hoverBackground.BackgroundColor3 = C.frame
		hoverBackground.BackgroundTransparency = 0
		labelObject.TextColor3 = C.text:Lerp(C.white, 0.4)
	end)
	container.MouseLeave:Connect(function()
		hoverBackground.BackgroundTransparency = 1
		labelObject.TextColor3 = C.text
	end)
	self.Window:_registerAccent(function()
		toggle:_render(false)
	end, self)
	toggle:_render(false)
	addToggleModeMenu(toggle, container, modes, initialMode, onMode, self)
	self:_addControl(container, height)
	window:_feed(tab, "toggle", label, toggle.Value)
	self.Window:_registerResetCallback(function()
		if toggle.SetMode then
			toggle:SetMode(toggle.DefaultMode, true)
		end
		toggle:SetValue(toggle.DefaultValue)
	end, self)
	return toggle
end

function Card:AddSlider(label, minimum, maximum, initialValue, callback, format, step)
	if _type(callback) == "string" and format == nil then
		format = callback
		callback = nil
	end
	minimum = tonumber(minimum) or 0
	maximum = tonumber(maximum) or 100
	if maximum == minimum then
		maximum = minimum + 1
	end
	step = tonumber(step) or nil
	if step and step <= 0 then step = nil end
	local function normalize(value)
		value = clamp(tonumber(value) or minimum, minimum, maximum)
		if step then
			value = minimum + math.round((value - minimum) / step) * step
			value = tonumber(string.format("%.10f", clamp(value, minimum, maximum)))
		end
		return value
	end
	local width = self.Width - CARD_PADDING_X * 2
	local container = makeFrame(self.Frame, "Slider", _udim2FromOffset(width, 44), _udim2FromOffset(0, 0), C.white, 1)
	container.Active = true
	self.Window:_watchClickTarget(container)
	makeLabel(container, "Label", _tostring(label or ""), _udim2FromOffset(width, 20), _udim2FromOffset(0, 1), 14, C.text)
	local valueLabel = makeLabel(container, "Value", "", _udim2FromOffset(110, 20), _udim2FromOffset(width - 110, 1), 13, C.dim, FONT_REGULAR, Enum.TextXAlignment.Right)
	local trackWidth = _mathMax(1, width - 16)
	local track = makeFrame(container, "Track", _udim2FromOffset(trackWidth, 6), _udim2FromOffset(8, 31), C.track, 0, 3)
	local fill = makeFrame(container, "Fill", _udim2FromOffset(0, 6), _udim2FromOffset(8, 31), self.Window.Accent, 0, 3)
	local halo = makeFrame(container, "Halo", _udim2FromOffset(26, 26), _udim2FromOffset(0, 21), self.Window.Accent, 0.78)
	addCircleCorner(halo)
	halo.Visible = false
	local thumb = makeFrame(container, "Thumb", _udim2FromOffset(14, 14), _udim2FromOffset(0, 27), C.white, 0)
	addCircleCorner(thumb)
	local inner = makeFrame(container, "Inner", _udim2FromOffset(6, 6), _udim2FromOffset(0, 31), self.Window.Accent, 0)
	addCircleCorner(inner)

	local window, tab = self.Window, self.Tab
	local slider = {
		Frame = container,
		Window = window,
		Min = minimum,
		Max = maximum,
		Value = normalize(initialValue),
		Callback = callback,
		Format = format,
		Step = step,
		Width = width,
		_hovered = false,
		_dragging = false,
	}
	slider.DefaultValue = slider.Value

	function slider:_render(animated)
		local ratio = clamp((self.Value - self.Min) / (self.Max - self.Min), 0, 1)
		local fillWidth = trackWidth * ratio
		local centerX = 8 + fillWidth
		local centerY = 34
		local fillSize = _udim2FromOffset(fillWidth, 6)
		local thumbPosition = _udim2FromOffset(centerX - 7, centerY - 7)
		local haloPosition = _udim2FromOffset(centerX - 13, centerY - 13)
		local innerPosition = _udim2FromOffset(centerX - 3, centerY - 3)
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
		local valueFormat = self.Format
		if not valueFormat and self.Step then
			local stepText = string.format("%.10f", self.Step):gsub("0+$", ""):gsub("%.$", "")
			local decimalPart = stepText:match("%.(%d+)")
			valueFormat = "%." .. (decimalPart and #decimalPart or 0) .. "f"
		end
		valueLabel.Text = formatValue(self.Value, valueFormat or "%.2f")
		valueLabel.TextColor3 = C.dim:Lerp(self.Window.Accent, self._hovered and 1 or 0)
		fill.BackgroundColor3 = self.Window.Accent
		inner.BackgroundColor3 = self.Window.Accent
		halo.BackgroundColor3 = self.Window.Accent
	end

	function slider:SetValue(value, silent, instant)
		self.Value = normalize(value)
		self:_render(not instant)
		window:_feed(tab, "slider", label, self.Value, self.Min, self.Max)
		if not silent and _type(self.Callback) == "function" then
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
	end), self)
	self.Window:_own(UserInputService.InputEnded:Connect(function(input)
		if slider._dragging and (input == slider._input or input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
			slider._dragging = false
			slider._input = nil
		end
	end), self)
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
	end, self)
	slider:_render(false)
	self:_addControl(container, 44)
	window:_feed(tab, "slider", label, slider.Value, slider.Min, slider.Max)
	self.Window:_registerResetCallback(function()
		slider:SetValue(slider.DefaultValue)
	end, self)
	return slider
end

local function makePopupList(popup, itemCount, itemHeight)
	local layout = _instanceNew("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = popup
	local padding = _instanceNew("UIPadding")
	padding.PaddingTop = UDim.new(0, 4)
	padding.PaddingLeft = UDim.new(0, 4)
	padding.Parent = popup
	popup.Size = _udim2FromOffset(popup.Size.X.Offset, _mathMax(itemHeight + 4, itemCount * itemHeight + 8))
end

function Card:AddDropdown(label, items, selectedIndex, callback)
	local list = {}
	for _, item in _ipairs(items or {}) do
		_tableInsert(list, _tostring(item))
	end
	local width = self.Width - CARD_PADDING_X * 2
	local container = makeFrame(self.Frame, "Dropdown", _udim2FromOffset(width, 58), _udim2FromOffset(0, 0), C.white, 1)
	makeLabel(container, "Label", _tostring(label or ""), _udim2FromOffset(width, 16), _udim2FromOffset(0, 0), 14, C.text)
	local button = makeTextButton(container, "Button", _udim2FromOffset(width, 34), _udim2FromOffset(0, 22), "")
	button.BackgroundColor3 = C.frame
	button.BackgroundTransparency = 0
	addCorner(button, 8)
	addStroke(button, C.border, 1, 0)
	local currentLabel = makeLabel(button, "Current", "", _udim2FromOffset(_mathMax(1, width - 36), 34), _udim2FromOffset(12, 0), 14, C.text)
	makeLabel(button, "Arrow", "▾", _udim2FromOffset(20, 34), _udim2FromOffset(width - 26, 0), 14, C.dim, FONT_REGULAR, Enum.TextXAlignment.Center)
	local popup = makeFrame(container, "Popup", _udim2FromOffset(width, 36), _udim2FromOffset(0, 0), C.popup, 0, 10, C.border, 1)
	makePopupList(popup, #list, 32)
	local itemButtons = {}
	local dropdown
	for index, item in _ipairs(list) do
		local itemButton = makeTextButton(popup, "Item" .. index, _udim2FromOffset(width - 8, 32), _udim2FromOffset(0, 0), item)
		itemButton.LayoutOrder = index
		itemButton.BackgroundColor3 = C.frame
		itemButton.BackgroundTransparency = 0
		itemButton.TextTransparency = 0
		itemButton.TextXAlignment = Enum.TextXAlignment.Left
		addCorner(itemButton, 6)
		addInputPadding(itemButton)
		itemButton.MouseEnter:Connect(function()
			if index ~= dropdown.Index then
				itemButton.BackgroundColor3 = C.frameHover
				itemButton.BackgroundTransparency = 0
			end
		end)
		itemButton.MouseLeave:Connect(function()
			itemButton.BackgroundColor3 = index == dropdown.Index and self.Window.Accent or C.frame
			itemButton.BackgroundTransparency = 0
			itemButton.TextColor3 = index == dropdown.Index and contrastText(self.Window.Accent, C.white) or C.text
		end)
		itemButton.Activated:Connect(function()
			dropdown:SetIndex(index)
			self.Window:_closePopup()
			popup.Visible = false
		end)
		self.Window:_watchClickTarget(itemButton)
		_tableInsert(itemButtons, itemButton)
	end
	for _, child in _ipairs(popup:GetChildren()) do
		setDescendantZIndex(child, 1001)
	end
	adoptPopup(self.Window, popup, button)

	local window, tab = self.Window, self.Tab
	dropdown = {
		Frame = container,
		Window = window,
		Button = button,
		Popup = popup,
		Items = list,
		Index = #list > 0 and clamp(_mathFloor(selectedIndex or 1), 1, #list) or 1,
		Callback = callback,
	}
	dropdown.DefaultIndex = dropdown.Index
	function dropdown:_render()
		currentLabel.Text = self.Items[self.Index] or ""
		for index, itemButton in _ipairs(itemButtons) do
			local selected = index == self.Index
			itemButton.BackgroundColor3 = selected and self.Window.Accent or C.frame
			itemButton.BackgroundTransparency = 0
			itemButton.TextTransparency = 0
			itemButton.TextColor3 = selected and contrastText(self.Window.Accent, C.white) or C.text
		end
	end
	function dropdown:SetIndex(index, silent)
		if #self.Items == 0 then
			return self.Index
		end
		self.Index = clamp(_mathFloor(tonumber(index) or 1), 1, #self.Items)
		self:_render()
		window:_feed(tab, "dropdown", label, self.Items[self.Index])
		if not silent and _type(self.Callback) == "function" then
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
		self.Window:_togglePopup(popup, button)
	end)
	self.Window:_watchClickTarget(button)
	button.MouseEnter:Connect(function()
		button.BackgroundColor3 = C.frameHover
	end)
	button.MouseLeave:Connect(function()
		button.BackgroundColor3 = C.frame
	end)
	self.Window:_registerAccent(function()
		dropdown:_render()
	end, self)
	dropdown:_render()
	self:_addControl(container, 58)
	window:_feed(tab, "dropdown", label, dropdown:GetValue())
	self.Window:_registerResetCallback(function()
		dropdown:SetIndex(dropdown.DefaultIndex)
	end, self)
	return dropdown
end

function Card:AddScrollingList(height)
	local width = self.Width - CARD_PADDING_X * 2
	local scroll = _instanceNew("ScrollingFrame")
	scroll.Name = "PlayerList"
	scroll.Size = _udim2FromOffset(width, height or 180)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.Active = true
	scroll.ClipsDescendants = true
	scroll.ScrollBarThickness = 4
	scroll.ScrollBarImageColor3 = C.track
	scroll.ScrollBarImageTransparency = 0
	scroll.CanvasSize = _udim2FromOffset(0, 0)
	scroll.Parent = self.Frame
	self:_addControl(scroll, height or 180)
	return scroll
end

function Card:AddPlayerRow(playerName, items, selectedIndex, onSelect, onTag, player, parent)
	local list = {}
	for _, item in _ipairs(items or {}) do
		_tableInsert(list, _tostring(item))
	end
	local width = self.Width - CARD_PADDING_X * 2
	local rowHeight = 36
	local tagWidth = 120
	local gap = 8
	local rowInset = 8
	local tagX = width - tagWidth - rowInset
	local container = makeFrame(parent or self.Frame, "PlayerRow", _udim2FromOffset(width, rowHeight), _udim2FromOffset(0, 0), C.frame, 0, 8, C.border, 1)
	local nameButton = makeTextButton(container, "Player", _udim2FromOffset(_mathMax(1, width - tagWidth - gap - rowInset), rowHeight), _udim2FromOffset(0, 0), _tostring(playerName or ""))
	nameButton.BackgroundTransparency = 1
	nameButton.TextColor3 = C.text
	nameButton.TextTransparency = 0
	nameButton.TextSize = 13
	nameButton.Font = FONT_BOLD
	nameButton.TextXAlignment = Enum.TextXAlignment.Left
	nameButton.TextWrapped = false
	nameButton.ZIndex = 4
	if player then
		local avatar = _instanceNew("ImageLabel")
		avatar.Name = "Avatar"
		avatar.Size = _udim2FromOffset(28, 28)
		avatar.Position = _udim2FromOffset(6, 4)
		avatar.BackgroundTransparency = 1
		avatar.Image = "rbxthumb://type=AvatarHeadShot&id=" .. _tostring(player.UserId) .. "&w=100&h=100"
		avatar.ImageTransparency = 0
		avatar.ScaleType = Enum.ScaleType.Fit
		avatar.Visible = true
		avatar.ZIndex = 5
		avatar.Parent = container
		addCircleCorner(avatar)
		nameButton.Position = _udim2FromOffset(40, 0)
		nameButton.Size = _udim2FromOffset(_mathMax(1, width - tagWidth - gap - rowInset - 40), rowHeight)
		task.spawn(function()
			if not avatar.Parent then return end
			local ok, url = _pcall(function()
				return Players:GetUserThumbnailAsync(player.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100)
			end)
			if ok and url and avatar.Parent then
				avatar.Image = url
			end
		end)
	end

	local tagButton = makeTextButton(container, "Tag", _udim2FromOffset(tagWidth, 28), _udim2FromOffset(tagX, 4), "")
	tagButton.BackgroundColor3 = C.card
	tagButton.BackgroundTransparency = 0
	tagButton.TextTransparency = 0
	tagButton.ZIndex = 4
	addCorner(tagButton, 6)
	addStroke(tagButton, C.border, 1, 0)
	local currentLabel = makeLabel(tagButton, "Current", "", _udim2FromOffset(tagWidth - 28, 28), _udim2FromOffset(8, 0), 12, C.text)
	currentLabel.ZIndex = 5
	currentLabel.TextTransparency = 0
	local arrow = makeLabel(tagButton, "Arrow", "▾", _udim2FromOffset(20, 28), _udim2FromOffset(tagWidth - 24, 0), 12, C.dim, FONT_REGULAR, Enum.TextXAlignment.Center)
	arrow.ZIndex = 5

	local popup = makeFrame(container, "Popup", _udim2FromOffset(tagWidth, 36), _udim2FromOffset(0, 0), C.popup, 0, 8, C.border, 1)
	makePopupList(popup, #list, 28)
	local itemButtons = {}
	local row
	for index, item in _ipairs(list) do
		local itemButton = makeTextButton(popup, "Item" .. index, _udim2FromOffset(tagWidth - 8, 28), _udim2FromOffset(0, 0), item)
		itemButton.LayoutOrder = index
		itemButton.BackgroundColor3 = C.frame
		itemButton.BackgroundTransparency = 0
		itemButton.TextTransparency = 0
		itemButton.TextSize = 12
		itemButton.TextXAlignment = Enum.TextXAlignment.Left
		itemButton.ZIndex = 1001
		addInputPadding(itemButton)
		itemButton.MouseEnter:Connect(function()
			if index ~= row.Index then
				itemButton.BackgroundColor3 = C.frameHover
			end
		end)
		itemButton.MouseLeave:Connect(function()
			itemButton.BackgroundColor3 = index == row.Index and self.Window.Accent or C.frame
		end)
		itemButton.Activated:Connect(function()
			self.Window:_closePopup()
			popup.Visible = false
			row:SetIndex(index)
		end)
		self.Window:_watchClickTarget(itemButton)
		_tableInsert(itemButtons, itemButton)
	end
	for _, child in _ipairs(popup:GetChildren()) do
		setDescendantZIndex(child, 1001)
	end
	adoptPopup(self.Window, popup, container)

	row = {
		Frame = container,
		Window = self.Window,
		NameButton = nameButton,
		TagButton = tagButton,
		Popup = popup,
		ItemButtons = itemButtons,
		Items = list,
		Index = #list > 0 and clamp(_mathFloor(selectedIndex or 1), 1, #list) or 1,
	}
	function row:_render()
		currentLabel.Text = self.Items[self.Index] or ""
		currentLabel.TextColor3 = C.text
		currentLabel.TextTransparency = 0
		for index, itemButton in _ipairs(itemButtons) do
			local selected = index == self.Index
			itemButton.BackgroundColor3 = selected and self.Window.Accent or C.frame
			itemButton.BackgroundTransparency = 0
			itemButton.TextTransparency = 0
			itemButton.TextColor3 = selected and contrastText(self.Window.Accent, C.white) or C.text
		end
	end
	function row:SetIndex(index, silent)
		if #self.Items == 0 then
			return self.Index
		end
		self.Index = clamp(_mathFloor(tonumber(index) or 1), 1, #self.Items)
		self:_render()
		if not silent and _type(onTag) == "function" then
			onTag(self.Index, self.Items[self.Index])
		end
		return self.Index
	end
	function row:GetIndex()
		return self.Index
	end
	function row:GetValue()
		return self.Items[self.Index]
	end
	nameButton.Activated:Connect(function()
		popup.Visible = false
		if _type(onSelect) == "function" then
			onSelect()
		end
	end)
	self.Window:_watchClickTarget(nameButton)
	tagButton.Activated:Connect(function()
		self.Window:_togglePopup(popup, tagButton, true)
	end)
	self.Window:_watchClickTarget(tagButton)
	self.Window:_registerAccent(function()
		row:_render()
	end, self)
	row:_render()
	if parent then
		container.ZIndex = 4
	else
		self:_addControl(container, rowHeight)
	end
	return row
end

function Card:AddPriorityPicker(getTag, setTag)
	local list = self:AddScrollingList(180)
	local listLayout = _instanceNew("UIListLayout")
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Padding = UDim.new(0, 4)
	listLayout.Parent = list
	local rebuild
	local search = self:AddTextBox("Search players", "", nil)
	search:GetPropertyChangedSignal("Text"):Connect(function()
		if rebuild then rebuild() end
	end)
	rebuild = function()
		if not list.Parent then return end
		for _, child in _ipairs(list:GetChildren()) do
			if child:IsA("GuiObject") then child:Destroy() end
		end
		local filter = string.lower(search.Text or "")
		local players = {}
		for _, player in _ipairs(Players:GetPlayers()) do
			if player ~= Players.LocalPlayer and (filter == "" or string.find(string.lower(player.Name), filter, 1, true) or string.find(string.lower(player.DisplayName), filter, 1, true)) then
				_tableInsert(players, player)
			end
		end
		table.sort(players, function(a, b) return a.Name:lower() < b.Name:lower() end)
		for index, player in _ipairs(players) do
			local current = getTag and getTag(player) or nil
			local row = self:AddPlayerRow(player.Name, { "None", "Priority" }, current == "priority" and 2 or 1, function()
				if setTag then setTag(player, current == "priority" and nil or "priority") end
				rebuild()
			end, function(_, mode)
				if setTag then setTag(player, mode == "Priority" and "priority" or nil) end
				rebuild()
			end, player, list)
			row.Frame.LayoutOrder = index
		end
		list.CanvasSize = _udim2FromOffset(0, #players * 40)
	end
	rebuild()
	return list
end

function Card:AddKeybind(label, initialKey, callback)
	if _type(initialKey) == "function" then
		callback = initialKey
		initialKey = nil
	end
	local width = self.Width - CARD_PADDING_X * 2
	local container = makeFrame(self.Frame, "Keybind", _udim2FromOffset(width, 34), _udim2FromOffset(0, 0), C.white, 1)
	makeLabel(container, "Label", _tostring(label or ""), _udim2FromOffset(_mathMax(1, width - 140), 34), _udim2FromOffset(0, 0), 14, C.text)
	local button = makeTextButton(container, "Button", _udim2FromOffset(128, 28), _udim2FromOffset(width - 128, 3), "")
	button.BackgroundColor3 = C.frame
	button.BackgroundTransparency = 0
	addCorner(button, 8)
	local stroke = addStroke(button, C.border, 1, 0)
	local window, tab = self.Window, self.Tab
	local keybind = {
		Frame = container,
		Window = window,
		Button = button,
		Value = initialKey,
		Callback = callback,
		Listening = false,
		_hovered = false,
	}
	keybind.DefaultKey = initialKey
	function keybind:_render(animated)
		local fill = self._hovered and C.buttonHover or C.frame
		local border = self._hovered and C.border:Lerp(self.Window.Accent, 0.5) or C.border
		local textColor = C.text
		if self.Listening then
			fill = C.frame:Lerp(self.Window.Accent, 0.25)
			border = self.Window.Accent
			textColor = contrastText(fill, C.white)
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
		window:_feed(tab, "keybind", label, keyName(key))
		if not silent and _type(self.Callback) == "function" then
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
			_pcall(function()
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
			local inputType = input.UserInputType
			local key
			if inputType == Enum.UserInputType.Keyboard then
				key = input.KeyCode
			elseif _type(inputType.Name) == "string" and inputType.Name:match("^MouseButton") then
				key = inputType
			else
				return
			end
			if key == Enum.KeyCode.Escape then
				self:StopListening()
			elseif key == Enum.KeyCode.Backspace or key == Enum.KeyCode.Delete then
				self:SetKey(nil)
				self:StopListening()
			else
				self:SetKey(key)
				self:StopListening()
			end
		end), self)
	end
	button.Activated:Connect(function()
		keybind:StartListening()
	end)
	self.Window:_watchClickTarget(button)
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
	end, self)
	keybind:_render(false)
	self:_addControl(container, 34)
	window:_feed(tab, "keybind", label, keyName(keybind.Value))
	self.Window:_registerResetCallback(function()
		keybind:StopListening()
		keybind:SetKey(keybind.DefaultKey)
	end, self)
	self._keybinds = self._keybinds or {}
	_tableInsert(self._keybinds, keybind)
	return keybind
end

function Card:AddColorPicker(label, initialColor, callback)
	local width = self.Width - CARD_PADDING_X * 2
	local container = makeFrame(self.Frame, "ColorPicker", _udim2FromOffset(width, 44), _udim2FromOffset(0, 0), C.white, 1)
	makeLabel(container, "Label", _tostring(label or ""), _udim2FromOffset(_mathMax(1, width - 48), 20), _udim2FromOffset(0, 12), 14, C.text)
	local swatch = makeTextButton(container, "Swatch", _udim2FromOffset(28, 28), _udim2FromOffset(width - 34, 8), "")
	swatch.BackgroundTransparency = 0
	swatch:SetAttribute("NovaFixedColor", true)
	addCircleCorner(swatch)
	addStroke(swatch, C.border, 1, 0)
	local popup = makeFrame(container, "ColorPopup", _udim2FromOffset(width, 270), _udim2FromOffset(0, 48), C.popup, 0, 10, C.border, 1)
	popup.Active = true
	makeLabel(popup, "Title", "COLOR", _udim2FromOffset(width - 24, 14), _udim2FromOffset(12, 8), 11, C.dim, FONT_BOLD)
	local picker = {
		Frame = container,
		Popup = popup,
		Swatch = swatch,
		Value = parseHexColor(initialColor) or ACCENTS.Violet,
		DefaultValue = parseHexColor(initialColor) or ACCENTS.Violet,
		Callback = callback,
		_updating = false,
	}
	picker.RGB = {}
	picker.HSV = {}
	local hexBox

	function picker:_notify()
		if _type(self.Callback) == "function" then
			self.Callback(self.Value)
		end
	end

	function picker:_render()
		self._updating = true
		swatch.BackgroundColor3 = self.Value
		hexBox.Text = colorToHex(self.Value)
		local hue, saturation, value = rgbToHsv(self.Value)
		if self.RGB[1] then
			self.RGB[1]:SetValue(self.Value.R * 255, true)
			self.RGB[2]:SetValue(self.Value.G * 255, true)
			self.RGB[3]:SetValue(self.Value.B * 255, true)
		end
		if self.HSV[1] then
			self.HSV[1]:SetValue(hue * 360, true)
			self.HSV[2]:SetValue(saturation * 100, true)
			self.HSV[3]:SetValue(value * 100, true)
		end
		self._updating = false
	end

	function picker:SetColor(value, silent)
		local color = parseHexColor(value)
		if not color then
			hexBox.Text = colorToHex(self.Value)
			return self.Value
		end
		self.Value = color
		self:_render()
		if not silent then
			self:_notify()
		end
		return self.Value
	end

	function picker:GetColor()
		return self.Value
	end

	for index, name in _ipairs(ACCENT_ORDER) do
		local button = makeTextButton(popup, "Palette" .. name, _udim2FromOffset(22, 22), _udim2FromOffset(12 + (index - 1) * 29, 34), "")
		button.BackgroundColor3 = ACCENTS[name]
		button.BackgroundTransparency = 0
		button:SetAttribute("NovaFixedColor", true)
		addCircleCorner(button)
		addStroke(button, C.border, 1, 0)
		button.Activated:Connect(function()
			picker:SetColor(ACCENTS[name])
		end)
		self.Window:_watchClickTarget(button)
	end

	makeLabel(popup, "HexLabel", "HEX", _udim2FromOffset(34, 28), _udim2FromOffset(12, 228), 11, C.dim)
	hexBox = _instanceNew("TextBox")
	hexBox.Name = "HexBox"
	hexBox.Size = _udim2FromOffset(width - 56, 28)
	hexBox.Position = _udim2FromOffset(44, 228)
	hexBox.BackgroundColor3 = C.frame
	hexBox.BackgroundTransparency = 0
	hexBox.TextColor3 = C.text
	hexBox.TextTransparency = 0
	hexBox.TextStrokeTransparency = 1
	hexBox.TextSize = 12
	hexBox.Font = FONT_REGULAR
	hexBox.Text = colorToHex(picker.Value)
	hexBox.ClearTextOnFocus = false
	hexBox.Parent = popup
	addInputPadding(hexBox)
	picker.HexBox = hexBox
	addCorner(hexBox, 6)
	addStroke(hexBox, C.border, 1, 0)
	hexBox.Focused:Connect(function()
		hexBox.TextStrokeTransparency = 1
	end)
	hexBox.FocusLost:Connect(function()
		hexBox.TextStrokeTransparency = 1
		picker:SetColor(hexBox.Text)
	end)
	self.Window:_watchClickTarget(hexBox)

	local function rgbChanged()
		if picker._updating or not picker.RGB[1] then
			return
		end
		picker.Value = _color3New(picker.RGB[1].Value / 255, picker.RGB[2].Value / 255, picker.RGB[3].Value / 255)
		picker:_render()
		picker:_notify()
	end
	for index, channel in _ipairs({ "R", "G", "B" }) do
		picker.RGB[index] = makeChannelSlider(popup, self.Window, channel, 12, 68 + (index - 1) * 26, width - 24, 0, 255, picker.Value[channel] * 255, rgbChanged, self)
	end

	local function hsvChanged()
		if picker._updating or not picker.HSV[1] then
			return
		end
		picker.Value = hsvToRgb(picker.HSV[1].Value / 360, picker.HSV[2].Value / 100, picker.HSV[3].Value / 100)
		picker:_render()
		picker:_notify()
	end
	local initialHue, initialSaturation, initialValue = rgbToHsv(picker.Value)
	local hsvValues = { initialHue * 360, initialSaturation * 100, initialValue * 100 }
	for index, channel in _ipairs({ "H", "S", "V" }) do
		picker.HSV[index] = makeChannelSlider(popup, self.Window, channel, 12, 146 + (index - 1) * 26, width - 24, 0, index == 1 and 360 or 100, hsvValues[index], hsvChanged, self)
	end

	for _, child in _ipairs(popup:GetChildren()) do
		setDescendantZIndex(child, 1001)
	end
	adoptPopup(self.Window, popup, swatch)
	swatch.Activated:Connect(function()
		self.Window:_togglePopup(popup, swatch, true)
	end)
	self.Window:_watchClickTarget(swatch)
	self:_addControl(container, 44)
	self.Window:_registerResetCallback(function()
		picker:SetColor(picker.DefaultValue)
	end, self)
	picker:SetColor(picker.Value, true)
	return picker
end

function Card:AddTextBox(label, initialText, callback)
	local width = self.Width - CARD_PADDING_X * 2
	local container = makeFrame(self.Frame, "TextBoxContainer", _udim2FromOffset(width, 58), _udim2FromOffset(0, 0), C.white, 1)
	makeLabel(container, "Label", _tostring(label or ""), _udim2FromOffset(width, 16), _udim2FromOffset(0, 0), 14, C.text)
	local defaultText = _tostring(initialText or "")
	local box = _instanceNew("TextBox")
	box.Name = "Input"
	box.Text = defaultText
	box.PlaceholderText = "Enter text"
	box.Size = _udim2FromOffset(width, 34)
	box.Position = _udim2FromOffset(0, 22)
	box.BackgroundColor3 = C.frame
	box.BackgroundTransparency = 0
	box.BorderSizePixel = 0
	box.TextColor3 = C.text
	box.TextTransparency = 0
	box.TextStrokeTransparency = 1
	box.TextSize = 14
	box.Font = FONT_REGULAR
	box.TextXAlignment = Enum.TextXAlignment.Left
	box.TextYAlignment = Enum.TextYAlignment.Center
	box.ClearTextOnFocus = false
	box.Parent = container
	addInputPadding(box)
	addCorner(box, 8)
	local stroke = addStroke(box, C.border, 1, 0)
	box.Focused:Connect(function()
		box.TextStrokeTransparency = 1
		stroke.Color = self.Window.Accent
	end)
	box.FocusLost:Connect(function(enterPressed, text)
		box.TextStrokeTransparency = 1
		stroke.Color = C.border
		if _type(callback) == "function" then
			callback(text, enterPressed)
		end
	end)
	self.Window:_watchClickTarget(box)
	self.Window:_registerAccent(function(accent)
		if box:IsFocused() then
			stroke.Color = accent
		end
	end, self)
	self:_addControl(container, 58)
	self.Window:_registerResetCallback(function()
		box.Text = defaultText
		stroke.Color = C.border
	end, self)
	return box
end

function Card:AddHitboxPreview()
	local width = self.Width - CARD_PADDING_X * 2
	local height = 250
	local container = makeFrame(self.Frame, "HitboxPreview", _udim2FromOffset(width, height), _udim2FromOffset(0, 0), C.frame, 0, 10, C.border, 1)
	container.ClipsDescendants = true
	for i = 0, 6 do
		local y = 25 + i * 50
		if y < height - 15 then
			makeLineFrame(container, 10, y, width - 10, y, C.border, 1)
		end
		local x = 20 + i * 50
		if x < width - 15 then
			makeLineFrame(container, x, 15, x, height - 15, C.border, 1)
		end
	end

	local cubeLines = {}
	local centerX = width / 2
	local centerY = height / 2
	local boxWidth = _mathMin(100, width * 0.42)
	local boxHeight = 100
	local offset = 24
	local front = {
		{ centerX - boxWidth / 2, centerY - boxHeight / 2 + 20 },
		{ centerX + boxWidth / 2, centerY - boxHeight / 2 + 20 },
		{ centerX + boxWidth / 2, centerY + boxHeight / 2 + 20 },
		{ centerX - boxWidth / 2, centerY + boxHeight / 2 + 20 },
	}
	local back = {}
	for index, point in _ipairs(front) do
		back[index] = { point[1] + offset, point[2] - offset }
	end
	local function edge(a, b, color, thickness)
		local line = makeLineFrame(container, a[1], a[2], b[1], b[2], color, thickness)
		line.Name = "HitboxCubeLine"
		_tableInsert(cubeLines, line)
	end
	for index = 1, 4 do
		local nextIndex = index % 4 + 1
		edge(front[index], front[nextIndex], self.Window.Accent, 1.5)
		edge(back[index], back[nextIndex], self.Window.Accent, 1.5)
		edge(front[index], back[index], self.Window.Accent, 1.2)
	end
	local bodyScale = 20
	local bodyCenterX = centerX + offset / 2
	local bodyCenterY = centerY + 20 - offset / 2
	local bodyCorners = {
		{ -1, -1, -1 }, { 1, -1, -1 }, { 1, 1, -1 }, { -1, 1, -1 },
		{ -1, -1, 1 }, { 1, -1, 1 }, { 1, 1, 1 }, { -1, 1, 1 },
	}
	local bodyEdges = {
		{ 1, 2 }, { 2, 3 }, { 3, 4 }, { 4, 1 },
		{ 5, 6 }, { 6, 7 }, { 7, 8 }, { 8, 5 },
		{ 1, 5 }, { 2, 6 }, { 3, 7 }, { 4, 8 },
	}
	local bodyBoxes = {}
	local function setBodyVertex(vertex, x, y, z)
		vertex.X = bodyCenterX + x * bodyScale + z * bodyScale * 0.24
		vertex.Y = bodyCenterY - y * bodyScale - z * bodyScale * 0.24
	end
	local function renderBodyBox(box)
		for index, corner in _ipairs(bodyCorners) do
			setBodyVertex(
				box.Vertices[index],
				box.X + corner[1] * box.SX / 2,
				box.Y + corner[2] * box.SY / 2,
				box.Z + corner[3] * box.SZ / 2
			)
		end
		for index, edge in _ipairs(bodyEdges) do
			local a = box.Vertices[edge[1]]
			local b = box.Vertices[edge[2]]
			positionLine(box.Lines[index], a.X, a.Y, b.X, b.Y, 1.2)
		end
	end
	local function makeBodyBox(name, x, y, z, sx, sy, sz)
		local box = { X = x, Y = y, Z = z, SX = sx, SY = sy, SZ = sz, Vertices = {}, Lines = {} }
		for index = 1, 8 do
			box.Vertices[index] = { X = 0, Y = 0 }
		end
		for _ = 1, 12 do
			local line = makeLineFrame(container, 0, 0, 1, 0, C.dim, 1.2)
			line.Name = name .. "Line"
			line.ZIndex = 4
			_tableInsert(box.Lines, line)
		end
		_tableInsert(bodyBoxes, box)
		return box
	end
	makeBodyBox("R6Head", 0, 2, 0, 1, 1, 1)
	makeBodyBox("R6Torso", 0, 0.5, 0, 2, 2, 1)
	makeBodyBox("R6LeftArm", -1.5, 0.5, 0, 1, 2, 1)
	makeBodyBox("R6RightArm", 1.5, 0.5, 0, 1, 2, 1)
	makeBodyBox("R6LeftLeg", -0.5, -1.5, 0, 1, 2, 1)
	makeBodyBox("R6RightLeg", 0.5, -1.5, 0, 1, 2, 1)
	local function renderBody()
		for _, box in _ipairs(bodyBoxes) do
			renderBodyBox(box)
		end
	end
	renderBody()
	local frontFace = makeFrame(container, "HitboxCubeFace", _udim2FromOffset(1, 1), _udim2FromOffset(0, 0), self.Window.Accent, 0.94)
	local backFace = makeFrame(container, "HitboxCubeFace", _udim2FromOffset(1, 1), _udim2FromOffset(0, 0), self.Window.Accent, 0.94)
	frontFace.ZIndex = 3
	backFace.ZIndex = 3
	frontFace.Position = _udim2FromOffset(front[1][1], front[1][2])
	frontFace.Size = _udim2FromOffset(boxWidth, boxHeight)
	backFace.Position = _udim2FromOffset(back[1][1], back[1][2])
	backFace.Size = _udim2FromOffset(boxWidth, boxHeight)
	local cubeFaces = { frontFace, backFace }

	local preview = {
		Frame = container,
		Window = self.Window,
		Tab = self.Tab,
		CubeLines = cubeLines,
		CubeFaces = cubeFaces,
		SizeX = 5,
		SizeY = 5,
		SizeZ = 5,
		Opacity = 45,
		ShowBox = true,
	}
	function preview:_render()
		if not self.Window:IsVisible() or self.Window.CurrentTab ~= self.Tab then
			return
		end
		local minSize = 1
		local maxSize = 30
		local growthX = (clamp(self.SizeX, minSize, maxSize) - minSize) / (maxSize - minSize)
		local growthY = (clamp(self.SizeY, minSize, maxSize) - minSize) / (maxSize - minSize)
		local growthZ = (clamp(self.SizeZ, minSize, maxSize) - minSize) / (maxSize - minSize)
		bodyScale = _mathMin(22, (height - 70) / 5)
		local minCubeWidth = bodyScale * 4.8
		local minCubeHeight = bodyScale * 5.6
		local maxDepth = bodyScale * 2.5
		local maxCubeWidth = _mathMax(minCubeWidth, width - maxDepth - 16)
		local maxCubeHeight = _mathMax(minCubeHeight, height - maxDepth - 16)
		boxWidth = minCubeWidth + (maxCubeWidth - minCubeWidth) * growthX
		boxHeight = minCubeHeight + (maxCubeHeight - minCubeHeight) * growthY
		offset = bodyScale * 0.6 + (maxDepth * 0.5 - bodyScale * 0.6) * growthZ
		bodyCenterX = centerX
		bodyCenterY = centerY
		renderBody()
		if not self.ShowBox or self.Opacity <= 0 then
			for _, line in _ipairs(cubeLines) do
				line.Visible = false
			end
			for _, face in _ipairs(cubeFaces) do
				face.Visible = false
			end
			return
		end
		local frontCenterX = centerX - offset * 0.5
		local frontCenterY = centerY + offset * 0.5
		front[1][1] = frontCenterX - boxWidth / 2
		front[1][2] = frontCenterY - boxHeight / 2
		front[2][1] = frontCenterX + boxWidth / 2
		front[2][2] = front[1][2]
		front[3][1] = front[2][1]
		front[3][2] = frontCenterY + boxHeight / 2
		front[4][1] = front[1][1]
		front[4][2] = front[3][2]
		for index = 1, 4 do
			back[index][1] = front[index][1] + offset
			back[index][2] = front[index][2] - offset
		end
		local lineIndex = 1
		for index = 1, 4 do
			local nextIndex = index % 4 + 1
			positionLine(cubeLines[lineIndex], front[index][1], front[index][2], front[nextIndex][1], front[nextIndex][2], 1.5)
			lineIndex = lineIndex + 1
			positionLine(cubeLines[lineIndex], back[index][1], back[index][2], back[nextIndex][1], back[nextIndex][2], 1.5)
			lineIndex = lineIndex + 1
			positionLine(cubeLines[lineIndex], front[index][1], front[index][2], back[index][1], back[index][2], 1.2)
			lineIndex = lineIndex + 1
		end
		local opacity = clamp(self.Opacity / 100, 0, 1)
		local transparency = 1 - opacity * 0.85
		local faceTransparency = 0.82 - opacity * 0.55
		frontFace.Position = _udim2FromOffset(front[1][1], front[1][2])
		frontFace.Size = _udim2FromOffset(boxWidth, boxHeight)
		backFace.Position = _udim2FromOffset(back[1][1], back[1][2])
		backFace.Size = _udim2FromOffset(boxWidth, boxHeight)
		for _, face in _ipairs(cubeFaces) do
			face.BackgroundColor3 = self.Window.Accent
			face.BackgroundTransparency = faceTransparency
			face.Visible = true
		end
		for _, line in _ipairs(cubeLines) do
			line.BackgroundColor3 = self.Window.Accent
			line.BackgroundTransparency = transparency
			line.Visible = true
		end
	end
	function preview:SetDimensions(x, y, z, opacity, showBox)
		self.SizeX = clamp(tonumber(x) or self.SizeX, 1, 30)
		self.SizeY = clamp(tonumber(y) or self.SizeY, 1, 30)
		self.SizeZ = clamp(tonumber(z) or self.SizeZ, 1, 30)
		if opacity ~= nil then
			self.Opacity = clamp(tonumber(opacity) or self.Opacity, 0, 100)
		end
		if showBox ~= nil then
			self.ShowBox = not not showBox
		end
		self:_render()
	end
	self.Window:_registerAccent(function()
		preview:_render()
	end, self)
	self.Window:_registerTabCallback(function(currentTab)
		if currentTab == self.Tab then
			preview:_render()
		end
	end, self)
	preview:_render()
	self:_addControl(container, height)
	for _, line in _ipairs(cubeLines) do
		line.ZIndex = 5
	end

	preview.Enabled = true
	preview.Color = self.Window.Accent
	preview.UseAccent = true
	local render2d = preview._render
	function preview:_render()
		render2d(self)
		if not self.Window:IsVisible() or self.Window.CurrentTab ~= self.Tab then
			return
		end
		local color = self.UseAccent and self.Window.Accent or self.Color
		for _, line in _ipairs(cubeLines) do
			line.BackgroundColor3 = color
			if not self.Enabled then line.Visible = false end
		end
		for _, face in _ipairs(cubeFaces) do
			face.BackgroundColor3 = color
			if not self.Enabled then face.Visible = false end
		end
	end
	function preview:SetColor(value)
		self.Color = resolveAccent(value)
		self.UseAccent = false
		self:_render()
	end
	function preview:SetAccent()
		self.UseAccent = true
		self:_render()
	end
	function preview:SetEnabled(value)
		self.Enabled = not not value
		self:_render()
	end
	preview:_render()
	self.Window:_registerVisibilityCallback(function(visible)
		if visible then
			preview:_render()
		end
	end, self)
	return preview
end

function Card:AddFovPreview(radius, circleVisible)
	local width = self.Width - CARD_PADDING_X * 2
	local height = _mathMin(240, _mathMax(160, width))
	local container = makeFrame(self.Frame, "FovPreview", _udim2FromOffset(width, height), _udim2FromOffset(0, 0), C.frame, 0, 10, C.border, 1)
	container.ClipsDescendants = true
	for x = 20, width - 1, 20 do
		makeFrame(container, "GridX", _udim2FromOffset(1, height), _udim2FromOffset(x, 0), C.border, 0.35)
	end
	for y = 20, height - 1, 20 do
		makeFrame(container, "GridY", _udim2FromOffset(width, 1), _udim2FromOffset(0, y), C.border, 0.35)
	end
	local circle = makeFrame(container, "Circle", _udim2FromOffset(1, 1), _udim2FromOffset(0, 0), self.Window.Accent, 0.82)
	addCircleCorner(circle)
	local circleStroke = addStroke(circle, self.Window.Accent, 1.6, 0)
	local centerX = width / 2
	local centerY = height / 2
	makeFrame(container, "CrossLeft", _udim2FromOffset(6, 1), _udim2FromOffset(centerX - 9, centerY), C.text, 0).ZIndex = 4
	makeFrame(container, "CrossRight", _udim2FromOffset(6, 1), _udim2FromOffset(centerX + 3, centerY), C.text, 0).ZIndex = 4
	makeFrame(container, "CrossTop", _udim2FromOffset(1, 6), _udim2FromOffset(centerX, centerY - 9), C.text, 0).ZIndex = 4
	makeFrame(container, "CrossBottom", _udim2FromOffset(1, 6), _udim2FromOffset(centerX, centerY + 3), C.text, 0).ZIndex = 4
	local preview = {
		Frame = container,
		Window = self.Window,
		Tab = self.Tab,
		Circle = circle,
		Radius = clamp(tonumber(radius) or 140, 0, 1000),
		CircleVisible = circleVisible ~= false,
		Width = width,
		Height = height,
		Color = self.Window.Accent,
		UseAccent = true,
	}
	function preview:_render(animated)
		if not self.Window:IsVisible() or self.Window.CurrentTab ~= self.Tab then
			return
		end
		local diameter = 2 * _mathSqrt(clamp(self.Radius / 1000, 0, 1)) * (self.Height / 2 - 5)
		local size = _udim2FromOffset(diameter, diameter)
		local position = _udim2FromOffset((self.Width - diameter) / 2, (self.Height - diameter) / 2)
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
		local color = self.UseAccent and self.Window.Accent or self.Color
		circle.Visible = self.CircleVisible
		circle.BackgroundColor3 = color
		circleStroke.Color = color
	end
	function preview:SetRadius(value)
		self.Radius = clamp(tonumber(value) or self.Radius, 0, 1000)
		self:_render(true)
	end
	function preview:SetCircleVisible(value)
		self.CircleVisible = not not value
		self:_render(true)
	end
	function preview:SetCircle(value)
		if _typeof(value) == "Color3" then
			self:SetColor(value)
		else
			self:SetCircleVisible(value)
		end
	end
	function preview:SetColor(value)
		self.Color = resolveAccent(value)
		self.UseAccent = false
		self:_render(true)
	end
	function preview:SetAccent()
		self.UseAccent = true
		self:_render(false)
	end
	self.Window:_registerAccent(function()
		preview:_render(false)
	end, self)
	self.Window:_registerTabCallback(function(currentTab)
		if currentTab == self.Tab then
			preview:_render(false)
		end
	end, self)
	preview:_render(false)
	self:_addControl(container, height)
	self.Window:_registerVisibilityCallback(function(visible)
		if visible then
			preview:_render(false)
		end
	end, self)
	return preview
end

function Card:AddAccentPresets(onChange)
	local width = self.Width - CARD_PADDING_X * 2
	local container = makeFrame(self.Frame, "AccentPresets", _udim2FromOffset(width, 124), _udim2FromOffset(0, 0), C.white, 1)
	local grid = _instanceNew("UIGridLayout")
	grid.CellSize = _udim2FromOffset(_mathFloor((width - 24) / 4), 58)
	grid.CellPadding = _udim2FromOffset(8, 8)
	grid.FillDirectionMaxCells = 4
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = container
	local swatches = {}
	for index, name in _ipairs(ACCENT_ORDER) do
		local cell = makeFrame(container, "Cell" .. name, _udim2FromOffset(60, 58), _udim2FromOffset(0, 0), C.white, 1)
		cell.LayoutOrder = index
		local swatch = makeTextButton(cell, "Swatch" .. name, _udim2FromOffset(36, 36), _udim2New(0.5, -18, 0, 3), "")
		swatch.BackgroundColor3 = ACCENTS[name]
		swatch.BackgroundTransparency = 0
		swatch:SetAttribute("NovaFixedColor", true)
		addCorner(swatch, 18)
		local stroke = addStroke(swatch, C.white, 2, 1)
		swatch.Activated:Connect(function()
			self.Window:SetAccent(name)
			if _type(onChange) == "function" then
				_pcall(onChange, name)
			end
		end)
		self.Window:_watchClickTarget(swatch)
		makeLabel(cell, "Name" .. name, name, _udim2New(1, 0, 0, 14), _udim2FromOffset(0, 43), 11, C.dim, FONT_REGULAR, Enum.TextXAlignment.Center)
		_tableInsert(swatches, { Name = name, Stroke = stroke })
	end
	self.Window:_registerAccent(function(accent)
		for _, swatch in _ipairs(swatches) do
			swatch.Stroke.Transparency = colorEquals(accent, ACCENTS[swatch.Name]) and 0 or 1
		end
	end, self)
	self:_addControl(container, 124)
	return container
end


return Nova
