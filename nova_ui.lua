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
local TAB_ICON_KINDS = {
	Home = "home",
	["Silent Aim"] = "aim",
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
	if typeof(a) ~= "Color3" or typeof(b) ~= "Color3" then
		return false
	end
	return math.abs(a.R - b.R) < 0.001 and math.abs(a.G - b.G) < 0.001 and math.abs(a.B - b.B) < 0.001
end

local DARK_TEXT = Color3.fromRGB(12, 13, 18)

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
for _, key in ipairs(PALETTE_KEYS) do
	PALETTE_LOOKUP[key] = true
end

local function normalizeThemeKey(key)
	if key == "Accent" or key == "accent" then
		return "Accent"
	end
	if PALETTE_LOOKUP[key] then
		return key
	end
	if type(key) == "string" and key:sub(1, 1) == "c" then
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
	if type(palette) ~= "table" then
		return normalized
	end
	for key, value in pairs(palette) do
		local normalizedKey = normalizeThemeKey(key)
		if normalizedKey == "Accent" or PALETTE_LOOKUP[normalizedKey] then
			normalized[normalizedKey] = value
		end
	end
	return normalized
end

local function paletteSnapshot()
	local palette = {}
	for _, key in ipairs(PALETTE_KEYS) do
		palette[key] = C[key]
	end
	return palette
end

local function recolorValue(value, map)
	for _, entry in ipairs(map) do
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
	pcall(function()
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
	for _, child in ipairs(object:GetChildren()) do
		recolorObject(child, map)
	end
end

local function applyColorMapToRoots(map)
	for index = #THEME_ROOTS, 1, -1 do
		local root = THEME_ROOTS[index]
		local alive = root ~= nil
		if alive then
			local ok, hasParent = pcall(function() return root.Parent ~= nil end)
			alive = ok and hasParent
		end
		if not alive then
			table.remove(THEME_ROOTS, index)
		else
			recolorObject(root, map)
		end
	end
end

local function makeThemeMap(oldPalette, newPalette, oldAccent, newAccent)
	local map = {}
	for _, key in ipairs(PALETTE_KEYS) do
		if oldPalette[key] and newPalette[key] and not colorEquals(oldPalette[key], newPalette[key]) then
			table.insert(map, { from = oldPalette[key], to = newPalette[key] })
		end
	end
	if oldAccent and newAccent and not colorEquals(oldAccent, newAccent) then
		table.insert(map, { from = oldAccent, to = newAccent })
	end
	return map
end

function Nova:RegisterThemeRoot(root)
	if not root then
		return root
	end
	for _, existing in ipairs(THEME_ROOTS) do
		if existing == root then
			return root
		end
	end
	table.insert(THEME_ROOTS, root)
	return root
end

function Nova:UnregisterThemeRoot(root)
	for index = #THEME_ROOTS, 1, -1 do
		if THEME_ROOTS[index] == root then
			table.remove(THEME_ROOTS, index)
		end
	end
end

function Nova:_registerAccentListener(callback)
	table.insert(ACCENT_LISTENERS, callback)
	return {
		Disconnect = function()
			for index = #ACCENT_LISTENERS, 1, -1 do
				if ACCENT_LISTENERS[index] == callback then
					table.remove(ACCENT_LISTENERS, index)
				end
			end
		end,
	}
end

function Nova:_registerThemeListener(callback)
	table.insert(THEME_LISTENERS, callback)
	return {
		Disconnect = function()
			for index = #THEME_LISTENERS, 1, -1 do
				if THEME_LISTENERS[index] == callback then
					table.remove(THEME_LISTENERS, index)
				end
			end
		end,
	}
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

local function addInputPadding(object)
	if not object then
		return nil
	end
	local existing = object:FindFirstChildOfClass("UIPadding")
	if existing then
		existing.PaddingLeft = UDim.new(0, 12)
		return existing
	end
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 12)
	padding.PaddingRight = UDim.new(0, 8)
	padding.Parent = object
	return padding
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
		TweenInfo.new(duration or 0.2, Enum.EasingStyle.Cubic, Enum.EasingDirection.Out),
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
		pcall(function()
			tween:Cancel()
		end)
	end
end

local function cancelAllTweens()
	local tweens = {}
	for tween in pairs(ACTIVE_TWEENS) do
		table.insert(tweens, tween)
	end
	ACTIVE_TWEENS = setmetatable({}, { __mode = "k" })
	for _, tween in ipairs(tweens) do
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

local function rgbToHsv(color)
	local r, g, b = color.R, color.G, color.B
	local maximum = math.max(r, g, b)
	local minimum = math.min(r, g, b)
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
		return Color3.new(value, value, value)
	end
	local sector = math.floor(hue * 6)
	local fraction = hue * 6 - sector
	local p = value * (1 - saturation)
	local q = value * (1 - saturation * fraction)
	local t = value * (1 - saturation * (1 - fraction))
	sector = sector % 6
	if sector == 0 then
		return Color3.new(value, t, p)
	elseif sector == 1 then
		return Color3.new(q, value, p)
	elseif sector == 2 then
		return Color3.new(p, value, t)
	elseif sector == 3 then
		return Color3.new(p, q, value)
	elseif sector == 4 then
		return Color3.new(t, p, value)
	end
	return Color3.new(value, p, q)
end

local function colorToHex(color)
	return string.format(
		"#%02X%02X%02X",
		math.floor(color.R * 255 + 0.5),
		math.floor(color.G * 255 + 0.5),
		math.floor(color.B * 255 + 0.5)
	)
end

local function parseHexColor(value)
	if typeof(value) == "Color3" then
		return value
	end
	if type(value) ~= "string" then
		return nil
	end
	local hex = value:match("^#?(%x%x%x%x%x%x)$")
	if not hex then
		return nil
	end
	return Color3.fromRGB(tonumber(hex:sub(1, 2), 16), tonumber(hex:sub(3, 4), 16), tonumber(hex:sub(5, 6), 16))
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

local function positionLine(object, x1, y1, x2, y2, thickness)
	local dx = x2 - x1
	local dy = y2 - y1
	local length = math.sqrt(dx * dx + dy * dy)
	local angle = 90
	if dx ~= 0 then
		angle = math.deg(math.atan(dy / dx))
	end
	object.Size = UDim2.fromOffset(length, thickness)
	object.Position = UDim2.fromOffset((x1 + x2) / 2 - length / 2, (y1 + y2) / 2 - thickness / 2)
	object.Rotation = angle
end

local function makeLineFrame(parent, x1, y1, x2, y2, color, thickness)
	local line = Instance.new("Frame")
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
	for _, child in ipairs(object:GetChildren()) do
		setDescendantZIndex(child, value)
	end
end

local function makeVectorIcon(parent, kind, position, color)
	local container = makeFrame(parent, "VectorIcon", UDim2.fromOffset(18, 18), position, C.white, 1)
	container.Active = false
	local parts = {}

	local function addPart(object, partKind)
		table.insert(parts, { Object = object, Kind = partKind })
		return object
	end

	local function line(x1, y1, x2, y2, thickness)
		local dx = x2 - x1
		local dy = y2 - y1
		local length = math.sqrt(dx * dx + dy * dy)
		local angle = 90
		if dx ~= 0 then
			angle = math.deg(math.atan(dy / dx))
		end
		local object = Instance.new("Frame")
		object.Name = "IconLine"
		object.Size = UDim2.fromOffset(length, thickness)
		object.Position = UDim2.fromOffset((x1 + x2) / 2 - length / 2, (y1 + y2) / 2 - thickness / 2)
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
		local object = makeFrame(container, "IconBox", UDim2.fromOffset(width, height), UDim2.fromOffset(x, y), color, filled and 0 or 1)
		addCorner(object, 2)
		local stroke = addStroke(object, color, thickness, 0)
		if filled then
			addPart(object, "fill")
		end
		addPart(stroke, "stroke")
		return object
	end

	local function circle(x, y, diameter, thickness, filled)
		local object = makeFrame(container, "IconCircle", UDim2.fromOffset(diameter, diameter), UDim2.fromOffset(x, y), color, filled and 0 or 1)
		addCircleCorner(object)
		local stroke = addStroke(object, color, thickness, 0)
		if filled then
			addPart(object, "fill")
		end
		addPart(stroke, "stroke")
		return object
	end

	local function dot(x, y, diameter)
		local object = makeFrame(container, "IconDot", UDim2.fromOffset(diameter, diameter), UDim2.fromOffset(x, y), color, 0)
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
		for _, part in ipairs(self.Parts) do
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
		UDim2.fromOffset(width, 56),
		UDim2.fromOffset(x, 0),
		C.frame,
		0,
		10,
		C.border,
		1
	)
	local iconBackground = makeFrame(
		tile,
		"IconBackground",
		UDim2.fromOffset(34, 34),
		UDim2.fromOffset(11, 11),
		C.frame:Lerp(window.Accent, 0.15),
		0
	)
	addCircleCorner(iconBackground)
	addStroke(iconBackground, C.border, 1, 0)
	local iconObject = makeVectorIcon(tile, icon or "info", UDim2.fromOffset(19, 19), window.Accent)
	local valueLabel = makeLabel(tile, "Value", tostring(value or ""), UDim2.fromOffset(math.max(1, width - 66), 24), UDim2.fromOffset(56, 7), 18, C.text, FONT_BOLD)
	makeLabel(tile, "Label", tostring(label or ""), UDim2.fromOffset(math.max(1, width - 66), 16), UDim2.fromOffset(56, 31), 11, C.dim)
	window:_registerAccent(function(accent)
		iconBackground.BackgroundColor3 = C.frame:Lerp(accent, 0.15)
		iconObject:SetColor(accent)
	end, owner)
	setDescendantZIndex(tile, 3)
	return {
		Frame = tile,
		ValueLabel = valueLabel,
		SetValue = function(self, newValue)
			self.ValueLabel.Text = tostring(newValue)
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
	table.insert(self._connections, connection)
	table.insert(self._connectionOwners, owner)
	return connection
end

function Window:_playClick()
	if type(self.OnClick) == "function" then
		pcall(self.OnClick)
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
		for _, object in ipairs(self.ScreenGui:GetDescendants()) do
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
	for index = #self._connections, 1, -1 do
		if owned[self._connectionOwners[index]] then
			local connection = self._connections[index]
			pcall(function() connection:Disconnect() end)
			table.remove(self._connections, index)
			table.remove(self._connectionOwners, index)
		end
	end
end

function Window:_registerAccent(callback, owner)
	owner = owner or false
	if self._suspendListeners then
		return
	end
	table.insert(self._accentListeners, callback)
	table.insert(self._accentOwners, owner)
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
	table.insert(self._visibilityCallbacks, callback)
	table.insert(self._visibilityOwners, owner)
	pcall(callback, self:IsVisible())
end

function Window:_notifyVisibilityChanged()
	for _, callback in ipairs(self._visibilityCallbacks) do
		pcall(callback, self:IsVisible())
	end
end

function Window:_registerFPSCallback(callback, owner)
	owner = owner or false
	table.insert(self._fpsCallbacks, callback)
	table.insert(self._fpsOwners, owner)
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
	self.FPSLabel.Text = tostring(math.floor(measuredFPS + 0.5)) .. " FPS"
	for _, callback in ipairs(self._fpsCallbacks) do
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
	table.insert(self._tabCallbacks, callback)
	table.insert(self._tabOwners, owner)
	callback(self.CurrentTab)
end

function Window:_notifyTabChanged()
	for _, callback in ipairs(self._tabCallbacks) do
		callback(self.CurrentTab)
	end
end

function Window:GetSessionTime()
	local elapsed = math.max(0, os.clock() - self._sessionStartedAt)
	local totalSeconds = math.floor(elapsed)
	return string.format("%02d:%02d", math.floor(totalSeconds / 60), totalSeconds % 60)
end

function Window:_registerSessionCallback(callback, owner)
	owner = owner or false
	table.insert(self._sessionCallbacks, callback)
	table.insert(self._sessionOwners, owner)
	callback(self:GetSessionTime())
end

function Window:_activeModuleCount()
	local count = 0
	for _, tab in ipairs(self.Tabs) do
		if tab.ModuleEnabled then
			count = count + 1
		end
	end
	return count
end

function Window:_notifyModuleChanged()
	local count = self:_activeModuleCount()
	for _, callback in ipairs(self._moduleCallbacks) do
		callback(count)
	end
end

function Window:_registerModuleCallback(callback, owner)
	owner = owner or false
	table.insert(self._moduleCallbacks, callback)
	table.insert(self._moduleOwners, owner)
	callback(self:_activeModuleCount())
end

function Window:_registerResetCallback(callback, owner)
	owner = owner or false
	if self._suspendListeners then
		return
	end
	table.insert(self._resetCallbacks, callback)
	table.insert(self._resetOwners, owner)
end

function Window:ResetSettings()
	self:SetAccent(ACCENTS.Violet)
	for _, callback in ipairs(self._resetCallbacks) do
		callback()
	end
end

function Window:_refreshAccentListeners()
	for _, callback in ipairs(self._accentListeners) do
		pcall(callback, self.Accent)
	end
	for _, callback in ipairs(ACCENT_LISTENERS) do
		pcall(callback, self.Accent)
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
	if not silent and type(self.OnAccentChanged) == "function" then
		pcall(self.OnAccentChanged, color)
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
			local ok, resolved = pcall(resolveAccent, palette.Accent)
			if ok then
				newAccent = resolved
			end
		end
	end
	for key, value in pairs(palette) do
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
	for _, tab in ipairs(self.Tabs) do
		if tab.Page then
			tab.Page.ScrollBarImageColor3 = C.track
		end
		tab:Refresh()
		for _, card in ipairs(tab.Cards) do
			if card.Frame then
				card.Frame.BackgroundColor3 = C.card
				for _, child in ipairs(card.Frame:GetChildren()) do
					if child:IsA("UIStroke") then
						child.Color = C.border
					end
				end
			end
		end
	end
	for _, callback in ipairs(THEME_LISTENERS) do
		pcall(callback, palette)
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
		self._backgroundFrame = makeFrame(self.Frame, "Background", UDim2.fromScale(1, 1), UDim2.fromOffset(0, 0), C.bg, 0, 16)
		self._backgroundFrame.ClipsDescendants = true
		self._backgroundFrame.ZIndex = 0
		self._backgroundImage = Instance.new("ImageLabel")
		self._backgroundImage.Name = "BackgroundImage"
		self._backgroundImage.Size = UDim2.fromScale(1, 1)
		self._backgroundImage.BackgroundTransparency = 1
		self._backgroundImage.ImageTransparency = 0
		self._backgroundImage.ScaleType = Enum.ScaleType.Crop
		self._backgroundImage.Parent = self._backgroundFrame
		self._backgroundImage.ZIndex = 0
		self._backgroundGradient = Instance.new("UIGradient")
		self._backgroundGradient.Parent = self._backgroundFrame
		self._backgroundShade = makeFrame(self._backgroundFrame, "BackgroundShade", UDim2.fromScale(1, 1), UDim2.fromOffset(0, 0), Color3.fromRGB(12, 13, 18), 0.45)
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
		Galaxy = { colors = { Color3.fromRGB(8, 6, 24), Color3.fromRGB(48, 24, 96), Color3.fromRGB(14, 10, 40) }, spin = true },
		Nebula = { colors = { Color3.fromRGB(30, 8, 48), Color3.fromRGB(96, 24, 120), Color3.fromRGB(16, 10, 32) }, spin = true },
		Aurora = { colors = { Color3.fromRGB(6, 26, 30), Color3.fromRGB(20, 96, 84), Color3.fromRGB(10, 20, 46) }, spin = true },
		Sunset = { colors = { Color3.fromRGB(40, 16, 60), Color3.fromRGB(200, 80, 60), Color3.fromRGB(255, 150, 90) }, spin = false },
		Samurai = { colors = { Color3.fromRGB(16, 8, 8), Color3.fromRGB(96, 16, 16), Color3.fromRGB(40, 10, 10) }, spin = false },
		Candy = { colors = { Color3.fromRGB(60, 16, 56), Color3.fromRGB(220, 90, 170), Color3.fromRGB(120, 70, 200) }, spin = true },
	}
	local image
	if name == "Custom" then
		local rawPath = tostring(customPath or "")
		local text = rawPath:gsub("\\", "/")
		local id = text:match("rbxassetid://(%d+)") or text:match("^%s*(%d+)%s*$")
		if id then
			image = "rbxassetid://" .. id
		else
			local getAsset = getcustomasset or getsynasset
			if getAsset and text ~= "" then
				local relative = text:gsub("^%./", ""):gsub("^/+", ""):gsub("^workspace/", "")
				local candidates = { relative }
				if relative ~= text then table.insert(candidates, text) end
				if rawPath ~= text then table.insert(candidates, rawPath) end
				if not relative:match("^vavilon_bg/") then
					table.insert(candidates, "vavilon_bg/" .. relative)
				end
				local tried = {}
				for _, candidate in ipairs(candidates) do
					if candidate ~= "" and not tried[candidate] then
						tried[candidate] = true
						local ok, content = pcall(getAsset, candidate)
						if ok and type(content) == "string" and content ~= "" then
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
		for index, color in ipairs(preset.colors) do
			table.insert(keys, ColorSequenceKeypoint.new((index - 1) / math.max(#preset.colors - 1, 1), color))
		end
		self._backgroundGradient.Color = ColorSequence.new(keys)
		self._backgroundGradient.Rotation = 90
		self._backgroundFrame.Visible = true
		if preset.spin then
			self._backgroundTween = TweenService:Create(self._backgroundGradient, TweenInfo.new(26, Enum.EasingStyle.Linear, Enum.EasingDirection.Out, -1, false, 0), { Rotation = 360 })
			self._backgroundTween:Play()
			if not self:IsVisible() then
				pcall(function() self._backgroundTween:Pause() end)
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

function Window:_positionActiveTabMarker(instant)
	if not self.ActivePill or not self.ActiveStripe or not self.CurrentTab or not self.TabScroll then
		return
	end
	if not self:IsVisible() then
		instant = true
	end
	local y = (self.CurrentTab.Index - 1) * 40
	local pillPosition = UDim2.fromOffset(0, y)
	local stripePosition = UDim2.fromOffset(0, y + 6)
	cancelTween(self._pillTween)
	cancelTween(self._stripeTween)
	if instant then
		self.ActivePill.Position = pillPosition
		self.ActiveStripe.Position = stripePosition
	else
		self._pillTween = tweenTo(self.ActivePill, { Position = pillPosition }, 0.22)
		self._stripeTween = tweenTo(self.ActiveStripe, { Position = stripePosition }, 0.22)
		self._pillTween:Play()
		self._stripeTween:Play()
	end
end

function Window:_revealTab(tab)
	if not self.TabScroll or not tab then
		return
	end
	local viewport = self.TabScroll.Size.Y.Offset
	if viewport <= 0 then
		viewport = DESIGN_HEIGHT - 68 - 88 - 8
	end
	local y = (tab.Index - 1) * 40
	local canvas = self.TabScroll.CanvasPosition
	local current = canvas and canvas.Y or 0
	local target = current
	if y < current then
		target = y
	elseif y + 33 > current + viewport then
		target = y + 33 - viewport
	end
	local contentHeight = #self.Tabs > 0 and (#self.Tabs * 33 + (#self.Tabs - 1) * 7) or 0
	local maximum = math.max(0, contentHeight - viewport)
	target = clamp(target, 0, maximum)
	self.TabScroll.CanvasPosition = Vector2.new(0, target)
end

function Window:SelectTab(tab, instant)
	if type(tab) == "number" then
		tab = self.Tabs[tab]
	end
	if not tab then
		return
	end
	self.CurrentTab = tab
	self:_revealTab(tab)
	for _, item in ipairs(self.Tabs) do
		item.Selected = item == tab
		item.Page.Visible = item.Selected
		item:Refresh()
	end
	self.HeaderTitle.Text = tab.Title or tab.Name
	self.HeaderSubtitle.Text = tab.Subtitle or ""
	self:_positionActiveTabMarker(instant)
	self:_notifyTabChanged()
end

function Window:SetVisible(visible)
	if self._closed then
		return
	end
	local nextVisible = not not visible
	self.Frame.Visible = nextVisible
	if not nextVisible then
		self._fpsFrames = 0
		self._fpsElapsed = 0
		cancelAllTweens()
		if self._backgroundTween then
			pcall(function() self._backgroundTween:Pause() end)
		end
	elseif self._backgroundTween then
		pcall(function() self._backgroundTween:Play() end)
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
	self.Sidebar.Visible = not self._minimized
	self.Workspace.Visible = not self._minimized
	self.MinimizeButton.Text = ""
	self:_notifyVisibilityChanged()
	local height = self._minimized and HEADER_HEIGHT or DESIGN_HEIGHT
	if not self:IsVisible() then
		self.Frame.Size = UDim2.fromOffset(DESIGN_WIDTH, height)
		return
	end
	local tween = tweenTo(self.Frame, { Size = UDim2.fromOffset(DESIGN_WIDTH, height) }, 0.22)
	tween:Play()
end

function Window:PlayTestSound()
	if self._closed then
		return
	end
	local sound
	local ok = pcall(function()
		sound = Instance.new("Sound")
		sound.Name = "VavilonTestSound"
		sound.SoundId = "rbxassetid://1841867652"
		sound.Volume = 0.35
		sound.Parent = workspace
		sound:Play()
	end)
	if not ok then
		if sound then
			pcall(function()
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
	local finalPosition = UDim2.new(1, -width - 18, 1, -62)
	local hiddenPosition = UDim2.new(1, -18, 1, -62)
	local toast = makeFrame(
		self.Root,
		"Toast",
		UDim2.fromOffset(width, 44),
		hiddenPosition,
		C.toast,
		0,
		12,
		C.border,
		1
	)
	toast.ZIndex = 1000
	local icon = makeFrame(toast, "Icon", UDim2.fromOffset(20, 20), UDim2.fromOffset(12, 12), color, 0)
	addCircleCorner(icon)
	icon.ZIndex = 1001
	local toastText = makeLabel(toast, "Text", tostring(text), UDim2.fromOffset(width - 58, 44), UDim2.fromOffset(42, 0), 14, C.text)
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

function Window:_stopVisualLoops()
	for _, connection in ipairs(self._visualConnections) do
		pcall(function()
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
	table.insert(self._visualConnections, RunService.RenderStepped:Connect(function(deltaTime)
		if self._closed or not self:IsVisible() or deltaTime <= 0 then
			return
		end
		self._fpsFrames = self._fpsFrames + 1
		self._fpsElapsed = self._fpsElapsed + deltaTime
	end))
	table.insert(self._visualConnections, RunService.Heartbeat:Connect(function()
		if self._closed or not self:IsVisible() then
			return
		end
		local second = math.floor(math.max(0, os.clock() - self._sessionStartedAt))
		if second ~= self._lastSessionSecond then
			self._lastSessionSecond = second
			local sessionTime = self:GetSessionTime()
			for _, callback in ipairs(self._sessionCallbacks) do
				callback(sessionTime)
			end
		end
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
	self:_scheduleFPSUpdate()
end

function Window:Destroy()
	if self._closed then
		return
	end
	self._closed = true
	self:_stopVisualLoops()
	cancelAllTweens()
	cancelTween(self._backgroundTween)
	self._backgroundTween = nil
	for _, tab in ipairs(self.Tabs) do
		for _, card in ipairs(tab.Cards) do
			for _, keybind in ipairs(card._keybinds or {}) do
				pcall(function()
					keybind:StopListening()
				end)
			end
		end
	end
	for _, connection in ipairs(self._connections) do
		pcall(function()
			connection:Disconnect()
		end)
	end
	if self.ScreenGui then
		Nova:UnregisterThemeRoot(self.ScreenGui)
		self.ScreenGui:Destroy()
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
		_fpsUpdateScheduled = false,
		_sessionStartedAt = os.clock(),
		_lastSessionSecond = -1,
		_fpsValue = 60,
		_fpsFrames = 0,
		_fpsElapsed = 0,
		_connections = {},
		_connectionOwners = {},
		_minimized = false,
		_closed = false,
	}, Window)

	self.ScreenGui = Instance.new("ScreenGui")
	self.ScreenGui.Name = "VavilonUI"
	self.ScreenGui.ResetOnSpawn = false
	self.ScreenGui.IgnoreGuiInset = true
	self.ScreenGui.Parent = player:WaitForChild("PlayerGui")
	Nova:RegisterThemeRoot(self.ScreenGui)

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
	self.Frame.ClipsDescendants = true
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
		self:_notifyAccent(self._accentDriver.BackgroundColor3)
	end)

	self.Sidebar = makeFrame(
		self.Frame,
		"Sidebar",
		UDim2.fromOffset(SIDEBAR_WIDTH, DESIGN_HEIGHT),
		UDim2.fromOffset(0, 0),
		C.sidebar,
		0
	)
	self.Sidebar.ZIndex = 2
	self.Sidebar.ClipsDescendants = true
	makeFrame(self.Frame, "SidebarBorder", UDim2.fromOffset(1, DESIGN_HEIGHT), UDim2.fromOffset(SIDEBAR_WIDTH, 0), C.border, 0).ZIndex = 2

	self.Logo = makeLabel(
		self.Frame,
		"Logo",
		"VAVILON",
		UDim2.fromOffset(170, 30),
		UDim2.fromOffset(13, 18),
		18,
		initialAccent,
		FONT_BOLD,
		Enum.TextXAlignment.Left
	)
	self.Logo.ZIndex = 5
	self.Logo.TextTransparency = 0
	self:_registerAccent(function(accent)
		self.Logo.TextColor3 = accent
	end)

	self.TabScroll = Instance.new("ScrollingFrame")
	self.TabScroll.Name = "TabScroll"
	self.TabScroll.Size = UDim2.fromOffset(172, DESIGN_HEIGHT - 68 - 88 - 8)
	self.TabScroll.Position = UDim2.fromOffset(12, 88)
	self.TabScroll.BackgroundTransparency = 1
	self.TabScroll.BorderSizePixel = 0
	self.TabScroll.ClipsDescendants = true
	self.TabScroll.ScrollBarThickness = 0
	self.TabScroll.ScrollBarImageColor3 = C.track
	self.TabScroll.ScrollBarImageTransparency = 1
	self.TabScroll.ScrollingDirection = Enum.ScrollingDirection.Y
	self.TabScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	self.TabScroll.CanvasSize = UDim2.fromOffset(0, 0)
	self.TabScroll.Active = true
	self.TabScroll.Parent = self.Sidebar
	self.TabScroll.ZIndex = 1

	self.TabList = makeFrame(self.TabScroll, "TabList", UDim2.fromOffset(172, 0), UDim2.fromOffset(0, 0), C.white, 1)
	self.TabList.AutomaticSize = Enum.AutomaticSize.Y
	local tabLayout = Instance.new("UIListLayout")
	tabLayout.FillDirection = Enum.FillDirection.Vertical
	tabLayout.SortOrder = Enum.SortOrder.LayoutOrder
	tabLayout.Padding = UDim.new(0, 7)
	tabLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
	tabLayout.VerticalAlignment = Enum.VerticalAlignment.Top
	tabLayout.Parent = self.TabList
	self.TabLayout = tabLayout

	self.ActivePill = makeFrame(
		self.TabScroll,
		"ActivePill",
		UDim2.fromOffset(172, 33),
		UDim2.fromOffset(0, 0),
		initialAccent,
		0.85,
		10,
		initialAccent,
		1
	)
	self.ActivePill.ZIndex = 2
	local pillStroke = self.ActivePill:FindFirstChildOfClass("UIStroke")
	if pillStroke then
		pillStroke.Transparency = 0.72
	end
	self.ActiveStripe = makeFrame(
		self.TabScroll,
		"ActiveStripe",
		UDim2.fromOffset(3.5, 20),
		UDim2.fromOffset(0, 6),
		initialAccent,
		0,
		2
	)
	self.ActiveStripe.ZIndex = 3
	self:_registerAccent(function(accent)
		self.ActivePill.BackgroundColor3 = accent
		self.ActivePill.BackgroundTransparency = 0.85
		if pillStroke then
			pillStroke.Color = accent
			pillStroke.Transparency = 0.72
		end
		self.ActiveStripe.BackgroundColor3 = accent
	end)
	self.TabScroll:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
		self:_positionActiveTabMarker(true)
	end)

	local status = makeFrame(
		self.Sidebar,
		"StatusCard",
		UDim2.fromOffset(172, 46),
		UDim2.fromOffset(12, DESIGN_HEIGHT - 68),
		C.card,
		0,
		10,
		C.border,
		1
	)
	status.ZIndex = 2
	local statusGlow = makeFrame(status, "StatusGlow", UDim2.fromOffset(14, 14), UDim2.fromOffset(13, 16), C.green, 0)
	addCircleCorner(statusGlow)
	local statusDot = makeFrame(status, "StatusDot", UDim2.fromOffset(7.2, 7.2), UDim2.fromOffset(16.4, 19.4), C.white, 0)
	addCircleCorner(statusDot)
	local readyLabel = makeLabel(status, "Ready", "Ready", UDim2.fromOffset(110, 20), UDim2.fromOffset(38, 6), 14, C.text)
	readyLabel.TextTransparency = 0
	self.FPSLabel = makeLabel(status, "FPS", "60 FPS", UDim2.fromOffset(110, 16), UDim2.fromOffset(38, 26), 11, C.dim)
	self.FPSLabel.TextTransparency = 0
	setDescendantZIndex(status, 3)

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
		18,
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
		12,
		C.dim
	)
	self.HeaderSubtitle.ZIndex = 3
	makeFrame(self.Frame, "HeaderLine", UDim2.fromOffset(DESIGN_WIDTH - SIDEBAR_WIDTH, 1), UDim2.fromOffset(SIDEBAR_WIDTH, HEADER_HEIGHT), C.border, 0.2).ZIndex = 3

	self.MinimizeButton = makeTextButton(
		self.Frame,
		"MinimizeButton",
		UDim2.fromOffset(32, 32),
		UDim2.fromOffset(DESIGN_WIDTH - 92, 17),
		""
	)
	self.MinimizeButton.ZIndex = 4
	self.MinimizeButton.TextSize = 18
	addCorner(self.MinimizeButton, 8)
	local minimizeIcon = makeLineFrame(self.MinimizeButton, 8, 16, 24, 16, C.text, 1.6)
	minimizeIcon.ZIndex = 5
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
		""
	)
	self.CloseButton.ZIndex = 4
	self.CloseButton.TextSize = 18
	addCorner(self.CloseButton, 8)
	local closeIconA = makeLineFrame(self.CloseButton, 10, 10, 22, 22, C.text, 1.6)
	local closeIconB = makeLineFrame(self.CloseButton, 22, 10, 10, 22, C.text, 1.6)
	closeIconA.ZIndex = 5
	closeIconB.ZIndex = 5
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
		if type(self.OnClose) == "function" then
			self.OnClose()
		else
			self:Destroy()
		end
	end)
	self:_watchClickTarget(self.MinimizeButton)
	self:_watchClickTarget(self.CloseButton)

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

	self:_registerVisibilityCallback(function(visible)
		if visible then
			self:_startVisualLoops()
		else
			self:_stopVisualLoops()
		end
	end)

	self:_installClickSounds()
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
	tab.Button = makeTextButton(self.TabList, "Tab" .. index, UDim2.fromOffset(172, 33), UDim2.fromOffset(0, 0), "")
	tab.Button.LayoutOrder = index
	tab.Button.Visible = true
	tab.Button.ZIndex = 4
	tab.Icon = makeVectorIcon(tab.Button, TAB_ICON_KINDS[tab.Name] or "info", UDim2.fromOffset(12, 8), C.dim)
	tab.Icon.Frame.Visible = true
	tab.Icon.Frame.ZIndex = 5
	tab.Label = makeLabel(tab.Button, "Label", tab.Name, UDim2.fromOffset(112, 33), UDim2.fromOffset(42, 0), 13, C.dim)
	tab.Label.Visible = true
	tab.Label.ZIndex = 5
	local indicator = makeFrame(tab.Button, "ModuleIndicator", UDim2.fromOffset(12, 12), UDim2.fromOffset(150, 10), C.green, 0)
	addCircleCorner(indicator)
	indicator.ZIndex = 5
	local dot = makeFrame(indicator, "Dot", UDim2.fromOffset(6.4, 6.4), UDim2.fromOffset(2.8, 2.8), C.white, 0)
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
	tab.Page.ScrollBarImageTransparency = 0
	tab.Page.Active = true
	tab.Page.Visible = false
	tab.Page.Parent = self.Workspace
	table.insert(self.Tabs, tab)
	self.TabScroll.CanvasSize = UDim2.fromOffset(0, math.max(0, #self.Tabs * 40 - 7))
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
		0,
		12,
		C.border,
		1
	)
	card.Frame.ZIndex = 2
	table.insert(self.Cards, card)
	if title and title ~= "" then
		local dot = makeFrame(card.Frame, "TitleDot", UDim2.fromOffset(6, 6), UDim2.fromOffset(CARD_PADDING_X + 3, CARD_PADDING_Y + 5), self.Window.Accent, 0)
		addCircleCorner(dot)
		dot.ZIndex = 3
		local titleLabel = makeLabel(card.Frame, "Title", tostring(title), UDim2.fromOffset(math.max(1, width - 50), CARD_TITLE_HEIGHT), UDim2.fromOffset(CARD_PADDING_X + 14, CARD_PADDING_Y), 11, C.dim)
		titleLabel.ZIndex = 3
		titleLabel.TextTransparency = 0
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
	for _, card in ipairs(self.Cards) do
		owners[card] = true
		for _, keybind in ipairs(card._keybinds or {}) do
			pcall(function()
				keybind:StopListening()
			end)
		end
	end
	if self.Window and self.Window._removeListeners then
		self.Window:_removeListeners(owners)
	end
	for _, card in ipairs(self.Cards) do
		if card.Frame then
			card.Frame:Destroy()
		end
	end
	self.Cards = {}
	self.Page.CanvasSize = UDim2.fromOffset(0, PAGE_HEIGHT)
end

function Card:_refreshHeight()
	self.Height = math.max(32, self._contentBottom + CARD_PADDING_Y)
	self.Tab:_reflow()
end

function Card:_addControl(control, height)
	control.Position = UDim2.fromOffset(CARD_PADDING_X, self._contentY)
	control.Size = UDim2.fromOffset(math.max(1, self.Width - CARD_PADDING_X * 2), height)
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
		 tostring(text or ""),
		UDim2.fromOffset(math.max(1, self.Width - CARD_PADDING_X * 2), textSize + 8),
		UDim2.fromOffset(0, 0),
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
	local container = makeFrame(self.Frame, "FPSGraph", UDim2.fromOffset(width, height), UDim2.fromOffset(0, 0), C.frame, 0, 8, C.border, 1)
	container.ClipsDescendants = true
	local plotX = 6
	local plotY = 6
	local plotWidth = math.max(1, width - 12)
	local plotHeight = math.max(1, height - 12)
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
		table.insert(gridLines, line)
	end
	for i = 1, 4 do
		local x = plotX + plotWidth * i / 5
		local line = makeLineFrame(container, x, plotY, x, baseY, C.border, 1)
		line.Name = "FPSGrid"
		line.BackgroundTransparency = 0.4
		line.ZIndex = 1
		table.insert(gridLines, line)
	end

	local fillSegments = {}
	for _ = 1, pointCount - 1 do
		local fill = makeFrame(container, "FPSFill", UDim2.fromOffset(segmentWidth + 0.5, 1), UDim2.fromOffset(plotX, baseY), self.Window.Accent, 0.88)
		fill.ZIndex = 2
		fill.Visible = false
		table.insert(fillSegments, fill)
	end
	local lines = {}
	for _ = 1, pointCount - 1 do
		local line = makeLineFrame(container, plotX, baseY, plotX + segmentWidth, baseY, self.Window.Accent, 2)
		line.Name = "FPSLine"
		line.ZIndex = 3
		line.Visible = false
		table.insert(lines, line)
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
				local fillHeight = math.max(0, self.BaseY - math.min(left.Y, right.Y))
				fill.Size = UDim2.fromOffset(self.SegmentWidth + 0.5, fillHeight)
				fill.Position = UDim2.fromOffset(left.X, self.BaseY - fillHeight)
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
		for _, value in ipairs(self.MsHistory) do
			sum = sum + value
			peak = math.max(peak, value)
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
		table.insert(self.History, fps)
		table.insert(self.MsHistory, frameMs)
		if #self.History > self.PointCount then
			table.remove(self.History, 1)
		end
		if #self.MsHistory > self.PointCount then
			table.remove(self.MsHistory, 1)
		end
		if self.Window.CurrentTab == self.Tab then
			self:_render()
			self:_updateStats()
		end
	end

	self:_addControl(container, height)
	for _, gridLine in ipairs(gridLines) do
		gridLine.ZIndex = 3
	end
	for _, fill in ipairs(fillSegments) do
		fill.ZIndex = 4
	end
	for _, line in ipairs(lines) do
		line.ZIndex = 5
	end
	graph:_render()
	self.Window:_registerAccent(function(accent)
		for _, fill in ipairs(fillSegments) do
			fill.BackgroundColor3 = accent
		end
		for _, line in ipairs(lines) do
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
	local container = makeFrame(self.Frame, "InfoRow", UDim2.fromOffset(width, 28), UDim2.fromOffset(0, 0), C.white, 1)
	makeLabel(container, "Key", tostring(key or ""), UDim2.fromOffset(math.floor(width / 2), 20), UDim2.fromOffset(0, 0), 13, C.dim)
	local valueLabel = makeLabel(container, "Value", tostring(value or ""), UDim2.fromOffset(math.floor(width / 2), 20), UDim2.fromOffset(math.floor(width / 2), 0), 13, C.text, FONT_REGULAR, Enum.TextXAlignment.Right)
	makeFrame(container, "Line", UDim2.fromOffset(width, 1), UDim2.fromOffset(0, 22), C.border, 0)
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
	local tile = buildStatTile(container, self.Window, 0, width, value, label, icon, self)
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
		table.insert(tileObjects, tile)
	end
	self:_addControl(container, 56)
	return container, tileObjects
end

function Card:AddButton(text, style, callback, parent)
	if type(style) == "function" then
		callback = style
		style = "Secondary"
	end
	style = string.lower(tostring(style or "Secondary"))
	local width = self.Width - CARD_PADDING_X * 2
	local button = makeTextButton(parent or self.Frame, "Button", UDim2.fromOffset(width, 36), UDim2.fromOffset(0, 0), tostring(text or ""))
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
		if type(callback) == "function" then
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
	local container = makeFrame(parent, "Channel", UDim2.fromOffset(width, 24), UDim2.fromOffset(x, y), C.white, 1)
	container.Active = true
	window:_watchClickTarget(container)
	makeLabel(container, "Label", label, UDim2.fromOffset(34, 24), UDim2.fromOffset(0, 0), 11, C.dim)
	local valueLabel = makeLabel(container, "Value", "", UDim2.fromOffset(36, 24), UDim2.fromOffset(width - 36, 0), 11, C.text)
	valueLabel.TextXAlignment = Enum.TextXAlignment.Right
	local trackX = 38
	local trackWidth = math.max(40, width - 82)
	local track = makeFrame(container, "Track", UDim2.fromOffset(trackWidth, 4), UDim2.fromOffset(trackX, 10), C.track, 0, 2)
	local fill = makeFrame(track, "Fill", UDim2.fromScale(0, 1), UDim2.fromOffset(0, 0), ACCENTS.Violet, 0, 2)
	local thumb = makeFrame(container, "Thumb", UDim2.fromOffset(10, 10), UDim2.fromOffset(trackX - 5, 7), C.white, 0, 5)
	addStroke(thumb, C.border, 1, 0)
	local slider = { Value = value, Minimum = minimum, Maximum = maximum }

	function slider:SetValue(nextValue, silent)
		self.Value = clamp(tonumber(nextValue) or self.Value, self.Minimum, self.Maximum)
		local ratio = (self.Value - self.Minimum) / math.max(0.0001, self.Maximum - self.Minimum)
		fill.Size = UDim2.fromScale(ratio, 1)
		thumb.Position = UDim2.fromOffset(trackX + ratio * trackWidth - 5, 7)
		valueLabel.Text = string.format("%.0f", self.Value)
		if not silent and type(onChange) == "function" then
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

local function addToggleModeMenu(toggle, container, modes, initialMode, onMode)
	if type(modes) ~= "table" or #modes == 0 then
		return
	end
	toggle.Modes = modes
	toggle.DefaultMode = initialMode or modes[1]
	toggle.Mode = toggle.DefaultMode
	local popup = makeFrame(
		container,
		"ModePopup",
		UDim2.fromOffset(120, #modes * 30 + 8),
		UDim2.fromOffset(container.Size.X.Offset - 128, container.Size.Y.Offset),
		C.popup,
		0,
		8,
		C.border,
		1
	)
	popup.Visible = false
	popup.ZIndex = 1000
	local buttons = {}
	local function render()
		for index, mode in ipairs(modes) do
			local selected = buttons[index] and toggle.Mode == mode
			if buttons[index] then
				buttons[index].BackgroundColor3 = selected and ACCENTS.Violet or C.frame
				buttons[index].TextColor3 = selected and contrastText(ACCENTS.Violet, C.white) or C.dim
				buttons[index].TextTransparency = 0
			end
		end
	end
	for index, mode in ipairs(modes) do
		local button = makeTextButton(popup, "Mode" .. index, UDim2.fromOffset(112, 28), UDim2.fromOffset(4, 4 + (index - 1) * 30), mode)
		button.BackgroundTransparency = 0
		button.TextTransparency = 0
		button.TextSize = 12
		addCorner(button, 6)
		buttons[index] = button
		button.Activated:Connect(function()
			toggle:SetMode(mode)
		end)
		toggle.Window:_watchClickTarget(button)
	end
	for _, child in ipairs(popup:GetChildren()) do
		setDescendantZIndex(child, 1001)
	end
	function toggle:SetMode(mode, silent)
		local valid = false
		for _, candidate in ipairs(self.Modes) do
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
			if type(onMode) == "function" then
				onMode(mode, self)
			elseif type(self.Callback) == "function" then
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
			popup.Visible = not popup.Visible
		end
	end)
	render()
	return toggle
end

function Card:AddToggle(label, initialValue, callback, description, modes, initialMode, onMode)
	if type(description) == "table" then
		modes = description
		description = nil
	end
	if type(modes) == "table" and modes.Modes then
		local options = modes
		modes = options.Modes
		initialMode = options.Mode or options.InitialMode
		onMode = options.OnMode or options.Callback
	end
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
	local labelObject = makeLabel(container, "Label", tostring(label or ""), UDim2.fromOffset(math.max(1, width - 60), 20), UDim2.fromOffset(0, description and 3 or 6), 14, C.text)
	labelObject.ZIndex = 2
	labelObject.TextTruncate = Enum.TextTruncate.AtEnd
	if description then
		makeLabel(container, "Description", tostring(description), UDim2.fromOffset(math.max(1, width - 60), 16), UDim2.fromOffset(0, 22), 11, C.dim).ZIndex = 2
	end
	local trackX = width - 42
	local trackY = (height - 22) / 2
	local track = makeFrame(container, "Track", UDim2.fromOffset(42, 22), UDim2.fromOffset(trackX, trackY), C.track, 0, 11)
	track.ZIndex = 2
	local glow = addStroke(track, self.Window.Accent, 3, 1)
	local knob = makeFrame(container, "Knob", UDim2.fromOffset(16, 16), UDim2.fromOffset(trackX + 3, trackY + 3), C.knobOff, 0)
	addCircleCorner(knob)
	knob.ZIndex = 3

	local toggle = {
		Frame = container,
		Window = self.Window,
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
	addToggleModeMenu(toggle, container, modes, initialMode, onMode)
	self:_addControl(container, height)
	self.Window:_registerResetCallback(function()
		if toggle.SetMode then
			toggle:SetMode(toggle.DefaultMode, true)
		end
		toggle:SetValue(toggle.DefaultValue)
	end, self)
	return toggle
end

function Card:AddSlider(label, minimum, maximum, initialValue, callback, format, step)
	if type(callback) == "string" and format == nil then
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
	local container = makeFrame(self.Frame, "Slider", UDim2.fromOffset(width, 44), UDim2.fromOffset(0, 0), C.white, 1)
	container.Active = true
	self.Window:_watchClickTarget(container)
	makeLabel(container, "Label", tostring(label or ""), UDim2.fromOffset(width, 20), UDim2.fromOffset(0, 1), 14, C.text)
	local valueLabel = makeLabel(container, "Value", "", UDim2.fromOffset(110, 20), UDim2.fromOffset(width - 110, 1), 13, C.dim, FONT_REGULAR, Enum.TextXAlignment.Right)
	local trackWidth = math.max(1, width - 16)
	local track = makeFrame(container, "Track", UDim2.fromOffset(trackWidth, 6), UDim2.fromOffset(8, 31), C.track, 0, 3)
	local fill = makeFrame(container, "Fill", UDim2.fromOffset(0, 6), UDim2.fromOffset(8, 31), self.Window.Accent, 0, 3)
	local halo = makeFrame(container, "Halo", UDim2.fromOffset(26, 26), UDim2.fromOffset(0, 21), self.Window.Accent, 0)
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
	self.Window:_registerResetCallback(function()
		slider:SetValue(slider.DefaultValue)
	end, self)
	return slider
end

function Card:AddDropdown(label, items, selectedIndex, callback)
	local list = {}
	for _, item in ipairs(items or {}) do
		table.insert(list, tostring(item))
	end
	local width = self.Width - CARD_PADDING_X * 2
	local container = makeFrame(self.Frame, "Dropdown", UDim2.fromOffset(width, 58), UDim2.fromOffset(0, 0), C.white, 1)
	makeLabel(container, "Label", tostring(label or ""), UDim2.fromOffset(width, 16), UDim2.fromOffset(0, 0), 14, C.text)
	local button = makeTextButton(container, "Button", UDim2.fromOffset(width, 34), UDim2.fromOffset(0, 22), "")
	button.BackgroundColor3 = C.frame
	button.BackgroundTransparency = 0
	addCorner(button, 8)
	local stroke = addStroke(button, C.border, 1, 0)
	local currentLabel = makeLabel(button, "Current", "", UDim2.fromOffset(math.max(1, width - 36), 34), UDim2.fromOffset(12, 0), 14, C.text)
	makeLabel(button, "Arrow", "v", UDim2.fromOffset(20, 34), UDim2.fromOffset(width - 24, 0), 12, C.dim, FONT_REGULAR, Enum.TextXAlignment.Center)
	local popupHeight = math.max(36, #list * 32 + 8)
	local popup = makeFrame(container, "Popup", UDim2.fromOffset(width, popupHeight), UDim2.fromOffset(0, 58), C.popup, 0, 10, C.border, 1)
	popup.Visible = false
	popup.ZIndex = 1000
	local itemButtons = {}
	local dropdown
	for index, item in ipairs(list) do
		local itemButton = makeTextButton(popup, "Item" .. index, UDim2.fromOffset(width - 8, 32), UDim2.fromOffset(4, 4 + (index - 1) * 32), item)
		itemButton.BackgroundColor3 = C.frame
		itemButton.BackgroundTransparency = 0
		itemButton.TextTransparency = 0
		itemButton.TextXAlignment = Enum.TextXAlignment.Left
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
			popup.Visible = false
		end)
		self.Window:_watchClickTarget(itemButton)
		table.insert(itemButtons, itemButton)
	end
	for _, child in ipairs(popup:GetChildren()) do
		setDescendantZIndex(child, 1001)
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
	dropdown.DefaultIndex = dropdown.Index
	function dropdown:_render()
		currentLabel.Text = self.Items[self.Index] or ""
		for index, itemButton in ipairs(itemButtons) do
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
		if popup.Visible then
			popup.Visible = false
			return
		end
		local bounds = container.Parent
		while bounds and (not bounds:IsA("GuiObject") or not bounds.ClipsDescendants) and bounds.Parent do
			bounds = bounds.Parent
		end
		if not bounds or not bounds:IsA("GuiObject") then
			bounds = self.Window.Frame
		end
		local scale = self.Window._scale or 1
		if scale <= 0 then
			scale = 1
		end
		local popupHeight = #list * 32 + 8
		local anchorTop = button.AbsolutePosition.Y
		local anchorBottom = anchorTop + button.AbsoluteSize.Y
		local boundsTop = bounds.AbsolutePosition.Y
		local boundsBottom = boundsTop + bounds.AbsoluteSize.Y
		local above = (anchorTop - boundsTop) / scale
		local below = (boundsBottom - anchorBottom) / scale
		if popupHeight > below and above > below then
			popup.Position = UDim2.fromOffset(0, 18 - popupHeight)
		else
			popup.Position = UDim2.fromOffset(0, 58)
		end
		popup.Visible = true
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
	self.Window:_registerResetCallback(function()
		dropdown:SetIndex(dropdown.DefaultIndex)
	end, self)
	return dropdown
end

function Card:AddScrollingList(height)
	local width = self.Width - CARD_PADDING_X * 2
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "PlayerList"
	scroll.Size = UDim2.fromOffset(width, height or 180)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.Active = true
	scroll.ClipsDescendants = true
	scroll.ScrollBarThickness = 4
	scroll.ScrollBarImageColor3 = C.track
	scroll.ScrollBarImageTransparency = 0
	scroll.CanvasSize = UDim2.fromOffset(0, 0)
	scroll.Parent = self.Frame
	self:_addControl(scroll, height or 180)
	return scroll
end

function Card:AddPlayerRow(playerName, items, selectedIndex, onSelect, onTag, player, parent)
	local list = {}
	for _, item in ipairs(items or {}) do
		table.insert(list, tostring(item))
	end
	local width = self.Width - CARD_PADDING_X * 2
	local rowHeight = 36
	local tagWidth = 120
	local gap = 8
	local container = makeFrame(parent or self.Frame, "PlayerRow", UDim2.fromOffset(width, rowHeight), UDim2.fromOffset(0, 0), C.frame, 0, 8, C.border, 1)
	local nameButton = makeTextButton(container, "Player", UDim2.fromOffset(math.max(1, width - tagWidth - gap), rowHeight), UDim2.fromOffset(0, 0), tostring(playerName or ""))
	nameButton.BackgroundTransparency = 1
	nameButton.TextColor3 = C.text
	nameButton.TextTransparency = 0
	nameButton.TextSize = 13
	nameButton.Font = FONT_BOLD
	nameButton.TextXAlignment = Enum.TextXAlignment.Left
	nameButton.TextWrapped = false
	nameButton.ZIndex = 4
	if player then
		local avatar = Instance.new("ImageLabel")
		avatar.Name = "Avatar"
		avatar.Size = UDim2.fromOffset(28, 28)
		avatar.Position = UDim2.fromOffset(6, 4)
		avatar.BackgroundTransparency = 1
		avatar.Image = "rbxthumb://type=AvatarHeadShot&id=" .. tostring(player.UserId) .. "&w=100&h=100"
		avatar.ImageTransparency = 0
		avatar.ScaleType = Enum.ScaleType.Fit
		avatar.Visible = true
		avatar.ZIndex = 5
		avatar.Parent = container
		addCircleCorner(avatar)
		nameButton.Position = UDim2.fromOffset(40, 0)
		nameButton.Size = UDim2.fromOffset(math.max(1, width - tagWidth - gap - 40), rowHeight)
		task.spawn(function()
			if not avatar.Parent then return end
			local ok, url = pcall(function()
				return Players:GetUserThumbnailAsync(player.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100)
			end)
			if ok and url and avatar.Parent then
				avatar.Image = url
			end
		end)
	end

	local tagButton = makeTextButton(container, "Tag", UDim2.fromOffset(tagWidth, 28), UDim2.fromOffset(width - tagWidth, 4), "")
	tagButton.BackgroundColor3 = C.card
	tagButton.BackgroundTransparency = 0
	tagButton.TextTransparency = 0
	tagButton.ZIndex = 4
	addCorner(tagButton, 6)
	addStroke(tagButton, C.border, 1, 0)
	local currentLabel = makeLabel(tagButton, "Current", "", UDim2.fromOffset(tagWidth - 28, 28), UDim2.fromOffset(8, 0), 12, C.text)
	currentLabel.ZIndex = 5
	currentLabel.TextTransparency = 0
	local arrow = makeLabel(tagButton, "Arrow", "v", UDim2.fromOffset(20, 28), UDim2.fromOffset(tagWidth - 24, 0), 12, C.dim, FONT_REGULAR, Enum.TextXAlignment.Center)
	arrow.ZIndex = 5

	local popup = makeFrame(container, "Popup", UDim2.fromOffset(tagWidth, #list * 28 + 8), UDim2.fromOffset(width - tagWidth, rowHeight), C.popup, 0, 8, C.border, 1)
	popup.Visible = false
	popup.ZIndex = 1000
	local itemButtons = {}
	local row
	for index, item in ipairs(list) do
		local itemButton = makeTextButton(popup, "Item" .. index, UDim2.fromOffset(tagWidth - 8, 28), UDim2.fromOffset(4, 4 + (index - 1) * 28), item)
		itemButton.BackgroundColor3 = C.frame
		itemButton.BackgroundTransparency = 0
		itemButton.TextTransparency = 0
		itemButton.TextSize = 12
		itemButton.TextXAlignment = Enum.TextXAlignment.Left
		itemButton.ZIndex = 1001
		itemButton.MouseEnter:Connect(function()
			if index ~= row.Index then
				itemButton.BackgroundColor3 = C.frameHover
			end
		end)
		itemButton.MouseLeave:Connect(function()
			itemButton.BackgroundColor3 = index == row.Index and self.Window.Accent or C.frame
		end)
		itemButton.Activated:Connect(function()
			popup.Visible = false
			row:SetIndex(index)
		end)
		self.Window:_watchClickTarget(itemButton)
		table.insert(itemButtons, itemButton)
	end
	for _, child in ipairs(popup:GetChildren()) do
		setDescendantZIndex(child, 1001)
	end

	row = {
		Frame = container,
		Window = self.Window,
		NameButton = nameButton,
		TagButton = tagButton,
		Popup = popup,
		ItemButtons = itemButtons,
		Items = list,
		Index = #list > 0 and clamp(math.floor(selectedIndex or 1), 1, #list) or 1,
	}
	function row:_render()
		currentLabel.Text = self.Items[self.Index] or ""
		currentLabel.TextColor3 = C.text
		currentLabel.TextTransparency = 0
		for index, itemButton in ipairs(itemButtons) do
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
		self.Index = clamp(math.floor(tonumber(index) or 1), 1, #self.Items)
		self:_render()
		if not silent and type(onTag) == "function" then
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
		if type(onSelect) == "function" then
			onSelect()
		end
	end)
	self.Window:_watchClickTarget(nameButton)
	tagButton.Activated:Connect(function()
		if popup.Visible then
			popup.Visible = false
			return
		end
		local bounds = container.Parent
		while bounds and (not bounds:IsA("GuiObject") or not bounds.ClipsDescendants) and bounds.Parent do
			bounds = bounds.Parent
		end
		if not bounds or not bounds:IsA("GuiObject") then
			bounds = self.Window.Frame
		end
		local scale = self.Window._scale or 1
		if scale <= 0 then
			scale = 1
		end
		local popupHeight = #list * 28 + 8
		local anchorTop = tagButton.AbsolutePosition.Y
		local anchorBottom = anchorTop + tagButton.AbsoluteSize.Y
		local boundsTop = bounds.AbsolutePosition.Y
		local boundsBottom = boundsTop + bounds.AbsoluteSize.Y
		local above = (anchorTop - boundsTop) / scale
		local below = (boundsBottom - anchorBottom) / scale
		if popupHeight > below and above > below then
			popup.Position = UDim2.fromOffset(width - tagWidth, -popupHeight)
		else
			popup.Position = UDim2.fromOffset(width - tagWidth, rowHeight)
		end
		popup.Visible = true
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
	local rebuild
	local search = self:AddTextBox("Search players", "", nil)
	search:GetPropertyChangedSignal("Text"):Connect(function()
		if rebuild then rebuild() end
	end)
	rebuild = function()
		if not list.Parent then return end
		for _, child in ipairs(list:GetChildren()) do child:Destroy() end
		local filter = string.lower(search.Text or "")
		local players = {}
		for _, player in ipairs(Players:GetPlayers()) do
			if player ~= Players.LocalPlayer and (filter == "" or string.find(string.lower(player.Name), filter, 1, true) or string.find(string.lower(player.DisplayName), filter, 1, true)) then
				table.insert(players, player)
			end
		end
		table.sort(players, function(a, b) return a.Name:lower() < b.Name:lower() end)
		for index, player in ipairs(players) do
			local current = getTag and getTag(player) or nil
			local row = self:AddPlayerRow(player.Name, { "None", "Priority" }, current == "priority" and 2 or 1, function()
				if setTag then setTag(player, current == "priority" and nil or "priority") end
				rebuild()
			end, function(_, mode)
				if setTag then setTag(player, mode == "Priority" and "priority" or nil) end
				rebuild()
			end, player, list)
			row.Frame.Position = UDim2.fromOffset(0, (index - 1) * 40)
			list.CanvasSize = UDim2.fromOffset(0, math.max(1, #players) * 40)
		end
	end
	rebuild()
	return list
end

function Card:AddKeybind(label, initialKey, callback)
	if type(initialKey) == "function" then
		callback = initialKey
		initialKey = nil
	end
	local width = self.Width - CARD_PADDING_X * 2
	local container = makeFrame(self.Frame, "Keybind", UDim2.fromOffset(width, 34), UDim2.fromOffset(0, 0), C.white, 1)
	makeLabel(container, "Label", tostring(label or ""), UDim2.fromOffset(math.max(1, width - 140), 34), UDim2.fromOffset(0, 0), 14, C.text)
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
			local inputType = input.UserInputType
			local key
			if inputType == Enum.UserInputType.Keyboard then
				key = input.KeyCode
			elseif type(inputType.Name) == "string" and inputType.Name:match("^MouseButton") then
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
	self.Window:_registerResetCallback(function()
		keybind:StopListening()
		keybind:SetKey(keybind.DefaultKey)
	end, self)
	self._keybinds = self._keybinds or {}
	table.insert(self._keybinds, keybind)
	return keybind
end

function Card:AddColorPicker(label, initialColor, callback)
	local width = self.Width - CARD_PADDING_X * 2
	local container = makeFrame(self.Frame, "ColorPicker", UDim2.fromOffset(width, 44), UDim2.fromOffset(0, 0), C.white, 1)
	makeLabel(container, "Label", tostring(label or ""), UDim2.fromOffset(math.max(1, width - 48), 20), UDim2.fromOffset(0, 12), 14, C.text)
	local swatch = makeTextButton(container, "Swatch", UDim2.fromOffset(28, 28), UDim2.fromOffset(width - 34, 8), "")
	swatch.BackgroundTransparency = 0
	addCircleCorner(swatch)
	addStroke(swatch, C.border, 1, 0)
	local popup = makeFrame(container, "ColorPopup", UDim2.fromOffset(width, 270), UDim2.fromOffset(0, 48), C.popup, 0, 10, C.border, 1)
	popup.Visible = false
	popup.ZIndex = 1000
	makeLabel(popup, "Title", "COLOR", UDim2.fromOffset(width - 24, 14), UDim2.fromOffset(12, 8), 11, C.dim, FONT_BOLD)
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
		if type(self.Callback) == "function" then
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

	for index, name in ipairs(ACCENT_ORDER) do
		local button = makeTextButton(popup, "Palette" .. name, UDim2.fromOffset(22, 22), UDim2.fromOffset(8 + (index - 1) * 29, 34), "")
		button.BackgroundColor3 = ACCENTS[name]
		button.BackgroundTransparency = 0
		addCircleCorner(button)
		addStroke(button, C.border, 1, 0)
		button.Activated:Connect(function()
			picker:SetColor(ACCENTS[name])
		end)
		self.Window:_watchClickTarget(button)
	end

	makeLabel(popup, "HexLabel", "HEX", UDim2.fromOffset(34, 28), UDim2.fromOffset(12, 236), 11, C.dim)
	hexBox = Instance.new("TextBox")
	hexBox.Name = "HexBox"
	hexBox.Size = UDim2.fromOffset(width - 56, 28)
	hexBox.Position = UDim2.fromOffset(44, 228)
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
		picker.Value = Color3.new(picker.RGB[1].Value / 255, picker.RGB[2].Value / 255, picker.RGB[3].Value / 255)
		picker:_render()
		picker:_notify()
	end
	for index, channel in ipairs({ "R", "G", "B" }) do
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
	for index, channel in ipairs({ "H", "S", "V" }) do
		picker.HSV[index] = makeChannelSlider(popup, self.Window, channel, 12, 146 + (index - 1) * 26, width - 24, 0, index == 1 and 360 or 100, hsvValues[index], hsvChanged, self)
	end

	for _, child in ipairs(popup:GetChildren()) do
		setDescendantZIndex(child, 1001)
	end
	swatch.Activated:Connect(function()
		popup.Visible = not popup.Visible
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
	local container = makeFrame(self.Frame, "TextBoxContainer", UDim2.fromOffset(width, 58), UDim2.fromOffset(0, 0), C.white, 1)
	makeLabel(container, "Label", tostring(label or ""), UDim2.fromOffset(width, 16), UDim2.fromOffset(0, 0), 14, C.text)
	local defaultText = tostring(initialText or "")
	local box = Instance.new("TextBox")
	box.Name = "Input"
	box.Text = defaultText
	box.PlaceholderText = "Enter text"
	box.Size = UDim2.fromOffset(width, 34)
	box.Position = UDim2.fromOffset(0, 22)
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
		if type(callback) == "function" then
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
	local container = makeFrame(self.Frame, "HitboxPreview", UDim2.fromOffset(width, height), UDim2.fromOffset(0, 0), C.frame, 0, 10, C.border, 1)
	container.ClipsDescendants = true
	for i = 0, 4 do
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
	local boxWidth = math.min(100, width * 0.42)
	local boxHeight = 100
	local offset = 24
	local front = {
		{ centerX - boxWidth / 2, centerY - boxHeight / 2 + 20 },
		{ centerX + boxWidth / 2, centerY - boxHeight / 2 + 20 },
		{ centerX + boxWidth / 2, centerY + boxHeight / 2 + 20 },
		{ centerX - boxWidth / 2, centerY + boxHeight / 2 + 20 },
	}
	local back = {}
	for index, point in ipairs(front) do
		back[index] = { point[1] + offset, point[2] - offset }
	end
	local function edge(a, b, color, thickness)
		local line = makeLineFrame(container, a[1], a[2], b[1], b[2], color, thickness)
		line.Name = "HitboxCubeLine"
		table.insert(cubeLines, line)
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
		for index, corner in ipairs(bodyCorners) do
			setBodyVertex(
				box.Vertices[index],
				box.X + corner[1] * box.SX / 2,
				box.Y + corner[2] * box.SY / 2,
				box.Z + corner[3] * box.SZ / 2
			)
		end
		for index, edge in ipairs(bodyEdges) do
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
			table.insert(box.Lines, line)
		end
		table.insert(bodyBoxes, box)
		return box
	end
	makeBodyBox("R6Head", 0, 2, 0, 1, 1, 1)
	makeBodyBox("R6Torso", 0, 0.5, 0, 2, 2, 1)
	makeBodyBox("R6LeftArm", -1.5, 0.5, 0, 1, 2, 1)
	makeBodyBox("R6RightArm", 1.5, 0.5, 0, 1, 2, 1)
	makeBodyBox("R6LeftLeg", -0.5, -1.5, 0, 1, 2, 1)
	makeBodyBox("R6RightLeg", 0.5, -1.5, 0, 1, 2, 1)
	local function renderBody()
		for _, box in ipairs(bodyBoxes) do
			renderBodyBox(box)
		end
	end
	renderBody()
	local frontFace = makeFrame(container, "HitboxCubeFace", UDim2.fromOffset(1, 1), UDim2.fromOffset(0, 0), self.Window.Accent, 0.94)
	local backFace = makeFrame(container, "HitboxCubeFace", UDim2.fromOffset(1, 1), UDim2.fromOffset(0, 0), self.Window.Accent, 0.94)
	frontFace.ZIndex = 3
	backFace.ZIndex = 3
	frontFace.Position = UDim2.fromOffset(front[1][1], front[1][2])
	frontFace.Size = UDim2.fromOffset(boxWidth, boxHeight)
	backFace.Position = UDim2.fromOffset(back[1][1], back[1][2])
	backFace.Size = UDim2.fromOffset(boxWidth, boxHeight)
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
		bodyScale = math.min(22, (height - 70) / 5)
		local minCubeWidth = bodyScale * 4.8
		local minCubeHeight = bodyScale * 5.6
		local maxDepth = bodyScale * 2.5
		local maxCubeWidth = math.max(minCubeWidth, width - maxDepth - 16)
		local maxCubeHeight = math.max(minCubeHeight, height - maxDepth - 16)
		boxWidth = minCubeWidth + (maxCubeWidth - minCubeWidth) * growthX
		boxHeight = minCubeHeight + (maxCubeHeight - minCubeHeight) * growthY
		offset = bodyScale * 0.6 + (maxDepth * 0.5 - bodyScale * 0.6) * growthZ
		bodyCenterX = centerX
		bodyCenterY = centerY
		renderBody()
		if not self.ShowBox or self.Opacity <= 0 then
			for _, line in ipairs(cubeLines) do
				line.Visible = false
			end
			for _, face in ipairs(cubeFaces) do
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
		frontFace.Position = UDim2.fromOffset(front[1][1], front[1][2])
		frontFace.Size = UDim2.fromOffset(boxWidth, boxHeight)
		backFace.Position = UDim2.fromOffset(back[1][1], back[1][2])
		backFace.Size = UDim2.fromOffset(boxWidth, boxHeight)
		for _, face in ipairs(cubeFaces) do
			face.BackgroundColor3 = self.Window.Accent
			face.BackgroundTransparency = faceTransparency
			face.Visible = true
		end
		for _, line in ipairs(cubeLines) do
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
	for _, line in ipairs(cubeLines) do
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
		for _, line in ipairs(cubeLines) do
			line.BackgroundColor3 = color
			if not self.Enabled then line.Visible = false end
		end
		for _, face in ipairs(cubeFaces) do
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
	local height = math.min(240, math.max(160, width))
	local container = makeFrame(self.Frame, "FovPreview", UDim2.fromOffset(width, height), UDim2.fromOffset(0, 0), C.frame, 0, 10, C.border, 1)
	container.ClipsDescendants = true
	for x = 20, width - 1, 20 do
		makeFrame(container, "GridX", UDim2.fromOffset(1, height), UDim2.fromOffset(x, 0), C.border, 0.35)
	end
	for y = 20, height - 1, 20 do
		makeFrame(container, "GridY", UDim2.fromOffset(width, 1), UDim2.fromOffset(0, y), C.border, 0.35)
	end
	local circle = makeFrame(container, "Circle", UDim2.fromOffset(1, 1), UDim2.fromOffset(0, 0), self.Window.Accent, 0.82)
	addCircleCorner(circle)
	local circleStroke = addStroke(circle, self.Window.Accent, 1.6, 0)
	local centerX = width / 2
	local centerY = height / 2
	makeFrame(container, "CrossLeft", UDim2.fromOffset(6, 1), UDim2.fromOffset(centerX - 9, centerY), C.text, 0).ZIndex = 4
	makeFrame(container, "CrossRight", UDim2.fromOffset(6, 1), UDim2.fromOffset(centerX + 3, centerY), C.text, 0).ZIndex = 4
	makeFrame(container, "CrossTop", UDim2.fromOffset(1, 6), UDim2.fromOffset(centerX, centerY - 9), C.text, 0).ZIndex = 4
	makeFrame(container, "CrossBottom", UDim2.fromOffset(1, 6), UDim2.fromOffset(centerX, centerY + 3), C.text, 0).ZIndex = 4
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
		local diameter = 2 * math.sqrt(clamp(self.Radius / 1000, 0, 1)) * (self.Height / 2 - 5)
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
		if typeof(value) == "Color3" then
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
			if type(onChange) == "function" then
				pcall(onChange, name)
			end
		end)
		self.Window:_watchClickTarget(swatch)
		makeLabel(container, "Name" .. name, name, UDim2.fromOffset(60, 14), UDim2.fromOffset(x, y + 42), 11, C.dim, FONT_REGULAR, Enum.TextXAlignment.Center)
		table.insert(swatches, { Name = name, Stroke = stroke })
	end
	self.Window:_registerAccent(function(accent)
		for _, swatch in ipairs(swatches) do
			swatch.Stroke.Transparency = colorEquals(accent, ACCENTS[swatch.Name]) and 0 or 1
		end
	end, self)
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
	welcome:AddLabel("Welcome to VAVILON", 20, C.text)
	welcome:AddLabel("Pick a module on the left, or tweak the look in Theme.", 12, C.dim)
	local _, statTiles = welcome:AddStatRow({
		{ Value = "60 FPS", Label = "Frame rate", Icon = "sliders" },
	})
	local frameRateTile = statTiles[1]
	window:_registerFPSCallback(function(fps)
		frameRateTile:SetValue(string.format("%d FPS", math.floor(fps + 0.5)))
	end)
	local performance = home:AddCard("PERFORMANCE", 0)
	local fpsGraph = performance:AddFPSGraph()
	local averageRow = performance:AddInfoRow("Average frame", "0.0 ms")
	local peakRow = performance:AddInfoRow("Peak frame", "0.0 ms")
	fpsGraph:SetInfoRows(averageRow, peakRow)
	local quickActions = home:AddCard("QUICK ACTIONS", 1)
	quickActions:AddButton("Reset all settings", "Danger", function()
		window:ResetSettings()
		window:Toast("Settings reset to defaults", C.green)
	end)
	local activity = home:AddCard("ACTIVITY", "full")
	activity:AddInfoRow("VAVILON started", "Ready")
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
	local hitboxView = hitboxPreview:AddHitboxPreview()
	local hitboxSizeRow = hitboxPreview:AddInfoRow("Size", "5 x 5 x 5")
	local hitboxVolumeRow = hitboxPreview:AddInfoRow("Volume", "125 studs^3")
	local dimensions = hitbox:AddCard("DIMENSIONS", 1)
	dimensions:AddToggle("Enabled", false, function(value)
		hitbox:SetModuleEnabled(value)
	end, "Master switch for this module")
	local sizeXSlider, sizeYSlider, sizeZSlider, showBoxToggle, boxOpacitySlider
	local function refreshHitboxPreview()
		local x = sizeXSlider and sizeXSlider:GetValue() or 5
		local y = sizeYSlider and sizeYSlider:GetValue() or 5
		local z = sizeZSlider and sizeZSlider:GetValue() or 5
		local opacity = boxOpacitySlider and boxOpacitySlider:GetValue() or 45
		local showBox = true
		if showBoxToggle then
			showBox = showBoxToggle:GetValue()
		end
		hitboxView:SetDimensions(x, y, z, opacity, showBox)
		hitboxSizeRow:SetValue(string.format("%.0f x %.0f x %.0f", x, y, z))
		hitboxVolumeRow:SetValue(string.format("%.0f studs^3", x * y * z))
	end
	sizeXSlider = dimensions:AddSlider("Size X", 1, 20, 5, function()
		refreshHitboxPreview()
	end, "%.0f studs")
	sizeYSlider = dimensions:AddSlider("Size Y", 1, 20, 5, function()
		refreshHitboxPreview()
	end, "%.0f studs")
	sizeZSlider = dimensions:AddSlider("Size Z", 1, 20, 5, function()
		refreshHitboxPreview()
	end, "%.0f studs")
	dimensions:AddDropdown("Mode", { "Set", "Multiply", "Add" }, 1)
	showBoxToggle = dimensions:AddToggle("Show box", true, function()
		refreshHitboxPreview()
	end)
	boxOpacitySlider = dimensions:AddSlider("Box opacity", 0, 100, 45, function()
		refreshHitboxPreview()
	end, "%.0f%%")
	window:_registerResetCallback(refreshHitboxPreview)
	refreshHitboxPreview()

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
		window:Toast("Hello from VAVILON", window.Accent)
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
		window:ResetSettings()
		window:Toast("Settings reset to defaults", C.green)
	end)
	local about = settings:AddCard("ABOUT", 1)
	about:AddInfoRow("Version", "1.0.0")
	about:AddInfoRow("Renderer", "Roblox")
	about:AddInfoRow("Window", "820 x 600")
	about:AddInfoRow("Config file", "nova_ui.lua")

	return window
end

local function constructorParent(options, name)
	if options.Parent then
		return options.Parent, nil
	end
	local player = Players.LocalPlayer
	if not player then
		error("VAVILON UI requires a local player or an explicit Parent")
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 200
	gui.Parent = player:WaitForChild("PlayerGui")
	return gui, gui
end

function Nova:CreateModeSelector(options)
	options = options or {}
	local parent, ownedGui = constructorParent(options, "_vavilonModeSelectorGui")
	local accent = resolveAccent(options.Accent or ACCENTS.Violet)
	local sourceCards = options.Cards or {}
	local overlayColor = Color3.fromRGB(8, 9, 14)
	local panelColor = Color3.fromRGB(22, 24, 38)
	local panelBorder = Color3.fromRGB(37, 40, 58)
	local root = makeFrame(parent, "_vavilonModeSelector", UDim2.fromScale(1, 1), UDim2.fromOffset(0, 0), overlayColor, 0.65)
	Nova:RegisterThemeRoot(root)
	root.ZIndex = 200
	local count = math.max(1, #sourceCards)
	local cardWidth = 216
	local cardGap = 20
	local panelPadding = 20
	local panelWidth = count * cardWidth + (count - 1) * cardGap + panelPadding * 2
	local panel = makeFrame(root, "SelectorPanel", UDim2.fromOffset(panelWidth, 262), UDim2.fromScale(0.5, 0.5), panelColor, 0, 12, panelBorder, 1)
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.ZIndex = 201
	local selectorTitle = makeLabel(panel, "Title", tostring(options.Title or "VAVILON"), UDim2.fromOffset(math.max(80, panelWidth - 36), 24), UDim2.fromOffset(18, 17), 20, C.text, FONT_BOLD)
	selectorTitle.ZIndex = 203
	selectorTitle.TextTransparency = 0
	local selectorSubtitle = makeLabel(panel, "Subtitle", tostring(options.Subtitle or "Select your game - the profile adapts the remote setup"), UDim2.fromOffset(math.max(80, panelWidth - 36), 18), UDim2.fromOffset(18, 45), 12, C.dim)
	selectorSubtitle.ZIndex = 203
	selectorSubtitle.TextTransparency = 0

	local selector = {
		Frame = root,
		Panel = panel,
		Cards = {},
		_ownedGui = ownedGui,
		_picked = false,
		_destroyed = false,
	}
	function selector:Destroy()
		if self._destroyed then
			return
		end
		self._destroyed = true
		if self.Frame then
			Nova:UnregisterThemeRoot(self.Frame)
			self.Frame:Destroy()
		end
		if self._ownedGui then
			self._ownedGui:Destroy()
		end
	end
	function selector:Select(card)
		if self._picked or self._destroyed then
			return
		end
		self._picked = true
		self:Destroy()
		if type(options.OnPick) == "function" then
			local ok, err = pcall(options.OnPick, card)
			if not ok then
				error(err)
			end
		end
	end

	for index, source in ipairs(sourceCards) do
		local item = {
			Id = source.Id or source.gid or source.Name or tostring(index),
			Title = tostring(source.Title or source.Name or ("Mode " .. index)),
			Subtitle = tostring(source.Subtitle or ""),
			Icon = source.Icon,
			Copy = not not (source.Copy or source.copy),
			Highlighted = not not source.Highlighted,
		}
		local button = makeTextButton(panel, "ModeCard" .. index, UDim2.fromOffset(cardWidth, 148), UDim2.fromOffset(panelPadding + (index - 1) * (cardWidth + cardGap), 86), "")
		button.BackgroundColor3 = C.frame
		button.BackgroundTransparency = 0
		button.TextTransparency = 0
		button.ZIndex = 202
		addCorner(button, 12)
		local buttonStroke = addStroke(button, item.Highlighted and accent or panelBorder, item.Highlighted and 2 or 1, item.Highlighted and 0.1 or 0.65)
		if item.Icon and item.Icon ~= "" then
			local image = Instance.new("ImageLabel")
			image.Name = "Icon"
			image.Size = UDim2.fromOffset(28, 28)
			image.Position = UDim2.fromOffset(16, 14)
			image.BackgroundTransparency = 1
			image.Image = item.Icon
			image.ImageTransparency = 0
			image.ScaleType = Enum.ScaleType.Fit
			image.Visible = true
			image.ZIndex = 204
			image.Parent = button
		else
			local iconLabel = makeLabel(button, "Icon", item.Title:sub(1, 1), UDim2.fromOffset(28, 28), UDim2.fromOffset(16, 14), 16, accent, FONT_BOLD, Enum.TextXAlignment.Center)
			iconLabel.ZIndex = 204
			iconLabel.TextTransparency = 0
		end
		local titleLabel = makeLabel(button, "Title", item.Title, UDim2.fromOffset(184, 20), UDim2.fromOffset(16, 66), 16, C.text, FONT_BOLD)
		titleLabel.ZIndex = 204
		titleLabel.TextTransparency = 0
		titleLabel.Visible = true
		local subtitle = makeLabel(button, "Subtitle", item.Subtitle, UDim2.fromOffset(184, 44), UDim2.fromOffset(16, 94), 12, C.dim)
		subtitle.TextWrapped = true
		subtitle.ZIndex = 204
		subtitle.TextTransparency = 0
		subtitle.Visible = true
		for _, child in ipairs(button:GetChildren()) do
			setDescendantZIndex(child, 204)
		end
		button.ZIndex = 202
		item.Button = button
		table.insert(selector.Cards, item)
		button.MouseEnter:Connect(function()
			button.BackgroundColor3 = accent:Lerp(C.frame, 0.55)
			if buttonStroke then
				buttonStroke.Color = accent
				buttonStroke.Transparency = 0.1
			end
			if type(options.OnHover) == "function" then
				options.OnHover(item)
			end
		end)
		button.MouseLeave:Connect(function()
			button.BackgroundColor3 = C.frame
			if buttonStroke then
				buttonStroke.Color = item.Highlighted and accent or panelBorder
				buttonStroke.Transparency = item.Highlighted and 0.1 or 0.65
			end
		end)
		button.Activated:Connect(function()
			if type(options.OnClick) == "function" then
				pcall(options.OnClick)
			end
			selector:Select(item)
		end)
	end
	return selector
end

function Nova:CreateKeybindHUD(options)
	options = options or {}
	local parent, ownedGui = constructorParent(options, "_vavilonHudGui")
	local accent = resolveAccent(options.Accent or ACCENTS.Violet)
	local inputService = options.InputService or UserInputService
	local wrap = options.Wrap or function(callback)
		return callback
	end
	local hud = makeFrame(parent, "_vavilonHud", UDim2.fromOffset(0, 0), UDim2.new(0, 8, 1, -95), C.card, 0.25, 10, C.border, 1)
	Nova:RegisterThemeRoot(hud)
	hud.AutomaticSize = Enum.AutomaticSize.XY
	hud.AnchorPoint = Vector2.new(0, 1)
	hud.Active = true
	hud.ZIndex = 40
	local scale = Instance.new("UIScale")
	scale.Name = "Scale"
	scale.Scale = options.Scale or 0.85
	scale.Parent = hud
	local stroke = hud:FindFirstChildOfClass("UIStroke")
	local list = Instance.new("UIListLayout")
	list.Name = "List"
	list.FillDirection = Enum.FillDirection.Horizontal
	list.VerticalAlignment = Enum.VerticalAlignment.Center
	list.Padding = UDim.new(0, 8)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = hud
	local padding = Instance.new("UIPadding")
	padding.Name = "Padding"
	padding.PaddingTop = UDim.new(0, 6)
	padding.PaddingBottom = UDim.new(0, 8)
	padding.PaddingLeft = UDim.new(0, 8)
	padding.PaddingRight = UDim.new(0, 8)
	padding.Parent = hud
	local title = makeLabel(hud, "Title", tostring(options.Title or "KEYBINDS"), UDim2.fromOffset(0, 14), UDim2.fromOffset(0, 0), 10, accent, FONT_BOLD)
	title.AutomaticSize = Enum.AutomaticSize.X
	title.LayoutOrder = 0
	title.ZIndex = 41

	local controller = {
		Frame = hud,
		Scale = scale,
		Stroke = stroke,
		List = list,
		Title = title,
		Rows = {},
		_ownedGui = ownedGui,
		_destroyed = false,
	}
	function controller:AddRow(order, label, bindFn, activeFn, always)
		local row = makeLabel(self.Frame, "BindRow", tostring(label or ""), UDim2.fromOffset(0, 15), UDim2.fromOffset(0, 0), 11, C.dim, FONT_BOLD)
		row.AutomaticSize = Enum.AutomaticSize.X
		row.LayoutOrder = order or (#self.Rows + 1)
		row.ZIndex = 41
		local entry = { Frame = row, Label = label, Bind = bindFn, Active = activeFn, Always = always }
		table.insert(self.Rows, entry)
		local update = function()
			local okBind, bindText = false, nil
			if type(bindFn) == "function" then
				okBind, bindText = pcall(bindFn)
			end
			if not okBind and type(bindFn) == "function" then
				bindText = "?"
			end
			local active = false
			if type(activeFn) == "function" then
				local okActive, value = pcall(activeFn)
				active = okActive and value == true
			end
			local filter = false
			if type(options.OnlyActive) == "function" then
				local okFilter, value = pcall(options.OnlyActive)
				if okFilter then
					filter = value
				end
			end
			if not always then
				row.Visible = filter == false or active
			end
			if not row.Visible then
				return
			end
			bindText = tostring(bindText)
			if bindText == "nil" or bindText == "" then
				bindText = "None"
			end
			row.Text = tostring(label or "") .. "  [" .. bindText .. "]"
			local currentAccent = accent
			if type(options.GetAccent) == "function" then
				local okAccent, value = pcall(options.GetAccent)
				if okAccent and value ~= nil then
					currentAccent = resolveAccent(value)
				end
			end
			row.TextColor3 = active and currentAccent or C.dim
		end
		entry.Update = update
		update()
		return update
	end
	function controller:Refresh()
		for _, entry in ipairs(self.Rows) do
			entry.Update()
		end
	end
	function controller:SetAccent(value)
		accent = resolveAccent(value)
		if self.Title then
			self.Title.TextColor3 = accent
		end
		self:Refresh()
	end
	function controller:SetTheme(theme)
		theme = normalizeTheme(theme)
		if theme.Accent ~= nil then
			local color = parseHexColor(theme.Accent)
			if color then
				accent = color
			else
				local ok, resolved = pcall(resolveAccent, theme.Accent)
				if ok then
					accent = resolved
				end
			end
		end
		local background = parseHexColor(theme.sidebar or C.sidebar) or C.sidebar
		local border = parseHexColor(theme.border or C.border) or C.border
		if typeof(background) == "Color3" then
			self.Frame.BackgroundColor3 = background
		end
		if self.Stroke and typeof(border) == "Color3" then
			self.Stroke.Color = border
		end
		if self.Title then
			self.Title.TextColor3 = accent
		end
		self:Refresh()
	end
	function controller:SetLayout(layout)
		if layout == "Tab" then
			self.List.FillDirection = Enum.FillDirection.Vertical
			self.List.HorizontalAlignment = Enum.HorizontalAlignment.Left
			self.List.VerticalAlignment = Enum.VerticalAlignment.Top
		else
			self.List.FillDirection = Enum.FillDirection.Horizontal
			self.List.VerticalAlignment = Enum.VerticalAlignment.Center
		end
	end
	function controller:Destroy()
		if self._destroyed then
			return
		end
		self._destroyed = true
		if self._moveConnection then
			pcall(function()
				self._moveConnection:Disconnect()
			end)
		end
		if self._endConnection then
			pcall(function()
				self._endConnection:Disconnect()
			end)
		end
		if self._accentConnection then
			pcall(function() self._accentConnection:Disconnect() end)
		end
		if self._themeConnection then
			pcall(function() self._themeConnection:Disconnect() end)
		end
		if self.Frame then
			Nova:UnregisterThemeRoot(self.Frame)
			self.Frame:Destroy()
		end
		if self._ownedGui then
			self._ownedGui:Destroy()
		end
	end

	local dragging, dragStart, dragPosition, moveConnection
	hud.InputBegan:Connect(wrap(function(input)
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		dragging = true
		dragStart = input.Position
		dragPosition = hud.Position
		if moveConnection then
			moveConnection:Disconnect()
		end
		moveConnection = inputService.InputChanged:Connect(function(move)
			if not dragging then
				return
			end
			if move.UserInputType ~= Enum.UserInputType.MouseMovement and move.UserInputType ~= Enum.UserInputType.Touch then
				return
			end
			local delta = move.Position - dragStart
			hud.Position = UDim2.new(dragPosition.X.Scale, dragPosition.X.Offset + delta.X, dragPosition.Y.Scale, dragPosition.Y.Offset + delta.Y)
		end)
		controller._moveConnection = moveConnection
	end))
	local endConnection = inputService.InputEnded:Connect(wrap(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = false
			if moveConnection then
				moveConnection:Disconnect()
				moveConnection = nil
				controller._moveConnection = nil
			end
		end
	end))
	controller._endConnection = endConnection
	controller._accentConnection = Nova:_registerAccentListener(function(color)
		controller:SetAccent(color)
	end)
	controller._themeConnection = Nova:_registerThemeListener(function(theme)
		controller:SetTheme(theme)
	end)
	if options.Connections then
		table.insert(options.Connections, endConnection)
	end
	for _, row in ipairs(options.Rows or {}) do
		controller:AddRow(row.Order or (#controller.Rows + 1), row.Label, row.Bind, row.Active, row.Always)
	end
	return controller
end

Nova.Colors = C
Nova.Accents = ACCENTS
Nova.AccentOrder = ACCENT_ORDER

return Nova
