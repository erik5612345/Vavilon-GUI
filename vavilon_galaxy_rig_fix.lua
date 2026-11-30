--!nolint
-- =============================================================
--  VavilonUI — чистая UI-библиотека для Roblox
--  Окно, вкладки, контролы, темы, звуки, конфиги.
--  Не содержит и не знает ничего о геймплее: что подключать — решаешь ты.
--
--  Использование (см. Example.lua):
--    local UI = loadstring(readfile("VavilonUI.lua"))()
--    local win = UI.CreateWindow({ Title = "My UI", ToggleKey = "RightShift" })
--    local tab = win:AddTab("Main")
--    tab:AddToggle("My Option", false, function(v) print(v) end)
-- =============================================================

local Players          = game:GetService("Players")
local TweenService     = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local SoundService     = game:GetService("SoundService")
local ContentProvider  = game:GetService("ContentProvider")
local HttpService      = game:GetService("HttpService")

local LocalPlayer = Players.LocalPlayer

-- ------------------------------------------------------------
-- Темы
-- ------------------------------------------------------------
local THEMES = {
    ["Baby Blue"]           = { Main = Color3.fromRGB(215, 235, 255), Sidebar = Color3.fromRGB(170, 210, 250), Content = Color3.fromRGB(238, 246, 255), Panel = Color3.fromRGB(200, 225, 250), Accent = Color3.fromRGB(120, 180, 240), AccentLight = Color3.fromRGB(200, 225, 250), Text = Color3.fromRGB(60, 120, 185) },
    ["Baby Pink"]           = { Main = Color3.fromRGB(255, 220, 235), Sidebar = Color3.fromRGB(255, 190, 215), Content = Color3.fromRGB(255, 240, 248), Panel = Color3.fromRGB(255, 210, 230), Accent = Color3.fromRGB(255, 150, 195), AccentLight = Color3.fromRGB(255, 215, 235), Text = Color3.fromRGB(220, 90, 150) },
    ["Pink"]                = { Main = Color3.fromRGB(255, 230, 240), Sidebar = Color3.fromRGB(255, 190, 215), Content = Color3.fromRGB(255, 245, 250), Panel = Color3.fromRGB(255, 235, 245), Accent = Color3.fromRGB(255, 130, 180), AccentLight = Color3.fromRGB(255, 220, 235), Text = Color3.fromRGB(255, 110, 165) },
    ["Purple"]              = { Main = Color3.fromRGB(235, 220, 255), Sidebar = Color3.fromRGB(190, 160, 235), Content = Color3.fromRGB(248, 243, 255), Panel = Color3.fromRGB(230, 215, 250), Accent = Color3.fromRGB(145, 100, 220), AccentLight = Color3.fromRGB(220, 200, 250), Text = Color3.fromRGB(120, 75, 190) },
    ["Yellow"]              = { Main = Color3.fromRGB(255, 245, 190), Sidebar = Color3.fromRGB(255, 220, 120), Content = Color3.fromRGB(255, 252, 230), Panel = Color3.fromRGB(255, 240, 185), Accent = Color3.fromRGB(235, 175, 45),  AccentLight = Color3.fromRGB(255, 235, 160), Text = Color3.fromRGB(190, 130, 20) },
    ["Green"]               = { Main = Color3.fromRGB(220, 250, 225), Sidebar = Color3.fromRGB(150, 220, 170), Content = Color3.fromRGB(240, 255, 242), Panel = Color3.fromRGB(210, 245, 215), Accent = Color3.fromRGB(75, 175, 105),  AccentLight = Color3.fromRGB(185, 235, 195), Text = Color3.fromRGB(50, 135, 75) },
    ["Blue"]                = { Main = Color3.fromRGB(220, 240, 255), Sidebar = Color3.fromRGB(150, 200, 245), Content = Color3.fromRGB(240, 250, 255), Panel = Color3.fromRGB(210, 235, 255), Accent = Color3.fromRGB(70, 145, 220),  AccentLight = Color3.fromRGB(185, 220, 250), Text = Color3.fromRGB(45, 110, 185) },
    ["Orange"]              = { Main = Color3.fromRGB(255, 230, 205), Sidebar = Color3.fromRGB(255, 175, 120), Content = Color3.fromRGB(255, 245, 235), Panel = Color3.fromRGB(255, 220, 190), Accent = Color3.fromRGB(235, 120, 50),  AccentLight = Color3.fromRGB(255, 205, 165), Text = Color3.fromRGB(190, 85, 25) },
    ["Cotton Candy"]        = { Main = Color3.fromRGB(255, 225, 245), Sidebar = Color3.fromRGB(220, 200, 255), Content = Color3.fromRGB(250, 240, 255), Panel = Color3.fromRGB(240, 215, 250), Accent = Color3.fromRGB(255, 155, 220), AccentLight = Color3.fromRGB(245, 220, 255), Text = Color3.fromRGB(190, 90, 200) },
    ["Sunset"]              = { Main = Color3.fromRGB(255, 215, 200), Sidebar = Color3.fromRGB(255, 160, 130), Content = Color3.fromRGB(255, 240, 230), Panel = Color3.fromRGB(255, 200, 175), Accent = Color3.fromRGB(240, 105, 90),  AccentLight = Color3.fromRGB(255, 210, 190), Text = Color3.fromRGB(190, 65, 55) },
    ["Mint Chip"]           = { Main = Color3.fromRGB(215, 245, 235), Sidebar = Color3.fromRGB(150, 220, 200), Content = Color3.fromRGB(235, 252, 245), Panel = Color3.fromRGB(200, 240, 225), Accent = Color3.fromRGB(70, 180, 150),  AccentLight = Color3.fromRGB(190, 235, 220), Text = Color3.fromRGB(45, 130, 105) },
    ["Lavender Haze"]       = { Main = Color3.fromRGB(235, 225, 255), Sidebar = Color3.fromRGB(195, 175, 245), Content = Color3.fromRGB(245, 240, 255), Panel = Color3.fromRGB(225, 210, 250), Accent = Color3.fromRGB(160, 120, 230), AccentLight = Color3.fromRGB(225, 210, 250), Text = Color3.fromRGB(115, 75, 185) },
    ["Strawberry Lemonade"] = { Main = Color3.fromRGB(255, 235, 235), Sidebar = Color3.fromRGB(255, 210, 145), Content = Color3.fromRGB(255, 250, 235), Panel = Color3.fromRGB(255, 225, 200), Accent = Color3.fromRGB(255, 130, 150), AccentLight = Color3.fromRGB(255, 225, 200), Text = Color3.fromRGB(200, 80, 100) },
    ["Ocean Breeze"]        = { Main = Color3.fromRGB(205, 240, 250), Sidebar = Color3.fromRGB(130, 210, 235), Content = Color3.fromRGB(230, 248, 252), Panel = Color3.fromRGB(190, 230, 245), Accent = Color3.fromRGB(50, 165, 210),  AccentLight = Color3.fromRGB(180, 225, 245), Text = Color3.fromRGB(35, 115, 155) },
    ["Peach Fuzz"]          = { Main = Color3.fromRGB(255, 230, 215), Sidebar = Color3.fromRGB(255, 185, 155), Content = Color3.fromRGB(255, 244, 235), Panel = Color3.fromRGB(255, 215, 195), Accent = Color3.fromRGB(245, 145, 115), AccentLight = Color3.fromRGB(255, 220, 205), Text = Color3.fromRGB(200, 95, 70) },
    ["Midnight"]            = { Main = Color3.fromRGB(12, 14, 22), Sidebar = Color3.fromRGB(8, 9, 15), Content = Color3.fromRGB(17, 20, 30), Panel = Color3.fromRGB(28, 32, 44), Accent = Color3.fromRGB(85, 140, 255), AccentLight = Color3.fromRGB(38, 46, 64), Text = Color3.fromRGB(238, 241, 248), Outline = Color3.fromRGB(60, 80, 120) },
}

local VavilonUI = {
    Version = "1.8.0",
    Themes = THEMES,
    CurrentTheme = "Midnight",
    SoundsEnabled = true,
    ConfigFolder = "VavilonConfigs",
    TextOverride = nil,
    AccentOverride = nil,
    StrokeOverride = nil,
}

local themeHooks = {}   -- функции перерисовки при смене темы

-- ------------------------------------------------------------
-- Утилиты
-- ------------------------------------------------------------
local function darken(color, amount)
    return Color3.new(
        math.clamp(color.R * (1 - amount), 0, 1),
        math.clamp(color.G * (1 - amount), 0, 1),
        math.clamp(color.B * (1 - amount), 0, 1)
    )
end

local GOLD_STROKE = Color3.fromRGB(212, 175, 55)

local function withOutline(t)
    if t.Outline and t.TextStroke and t.Muted then return t end
    local copy = {}
    for k, v in pairs(t) do copy[k] = v end
    if not copy.Outline then copy.Outline = darken(t.Text, 0.25) end
    copy.TextStroke = copy.TextStroke or GOLD_STROKE
    copy.Muted = copy.Muted or darken(t.Text, 0.22)
    return copy
end

local function theme()
    local t = withOutline(THEMES[VavilonUI.CurrentTheme] or THEMES["Baby Blue"])
    if VavilonUI.TextOverride or VavilonUI.AccentOverride or VavilonUI.StrokeOverride then
        local copy = {}
        for k, v in pairs(t) do copy[k] = v end
        if VavilonUI.TextOverride then copy.Text = VavilonUI.TextOverride end
        if VavilonUI.AccentOverride then copy.Accent = VavilonUI.AccentOverride end
        if VavilonUI.StrokeOverride then copy.TextStroke = VavilonUI.StrokeOverride end
        copy.Muted = darken(copy.Text, 0.22)
        return copy
    end
    return t
end

local function inputColor()
    return darken(theme().Panel, 0.12)
end

local function addThemeHook(fn)
    table.insert(themeHooks, fn)
end

local function corner(parent, radius)
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, radius or 8)
    c.Parent = parent
    return c
end

local function tween(obj, time, props, style, dir)
    local t = TweenService:Create(obj, TweenInfo.new(time, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props)
    t:Play()
    return t
end

local function addTextStroke(label, thickness)
    local stroke = Instance.new("UIStroke")
    stroke.Thickness = thickness or 1
    stroke.Transparency = 0.45
    stroke.Color = theme().TextStroke
    stroke.Parent = label
    addThemeHook(function(t)
        stroke.Color = t.TextStroke
    end)
    return stroke
end

local function hexToRgb(hex)
    local clean = tostring(hex or ""):gsub("#", "")
    if #clean == 6 and clean:match("^[%x]+$") then
        return tonumber(clean:sub(1, 2), 16) / 255, tonumber(clean:sub(3, 4), 16) / 255, tonumber(clean:sub(5, 6), 16) / 255
    end
    return 1, 1, 1
end

local function rgbToHsv(r, g, b)
    local max, min = math.max(r, g, b), math.min(r, g, b)
    local delta = max - min
    local h = 0
    if delta > 0 then
        if max == r then
            h = ((g - b) / delta) % 6
        elseif max == g then
            h = (b - r) / delta + 2
        else
            h = (r - g) / delta + 4
        end
        h = h / 6
        if h < 0 then h = h + 1 end
    end
    local s = max == 0 and 0 or delta / max
    return h, s, max
end

-- ------------------------------------------------------------
-- Звуки
-- ------------------------------------------------------------
local hoverSound = Instance.new("Sound")
hoverSound.SoundId = "rbxassetid://9120299506"
hoverSound.Volume = 0.15
hoverSound.PlaybackSpeed = 2.0
hoverSound.Parent = SoundService

local clickSound = Instance.new("Sound")
clickSound.SoundId = "rbxassetid://113397864512278"
clickSound.Volume = 0.25
clickSound.Parent = SoundService

task.spawn(function()
    pcall(function() ContentProvider:PreloadAsync({ hoverSound, clickSound }) end)
end)

local function play(sound, dur)
    if not VavilonUI.SoundsEnabled or not sound then return end
    sound:Stop()
    sound.TimePosition = 0
    SoundService:PlayLocalSound(sound)
    if dur then
        task.delay(dur, function()
            if sound.IsPlaying then sound:Stop() end
        end)
    end
end

local function playHover() play(hoverSound, 0.12) end
local function playClick() play(clickSound, 0.08) end

-- ------------------------------------------------------------
-- Безопасные имена / файлы
-- ------------------------------------------------------------
local function safeConfigName(value)
    local name = tostring(value or ""):gsub("^%s+", ""):gsub("%s+$", "")
    name = name:gsub("[^%w_%-]", "_"):gsub("%s+", "_")
    name = name:sub(1, 48)
    if name == "" then name = "default" end
    return name
end

local function configPath(name)
    return VavilonUI.ConfigFolder .. "/" .. safeConfigName(name) .. ".json"
end

local function ensureConfigFolder()
    if type(makefolder) ~= "function" then return false end
    if type(isfolder) == "function" and isfolder(VavilonUI.ConfigFolder) then return true end
    makefolder(VavilonUI.ConfigFolder)
    return true
end

local function listConfigNames()
    local paths = {}
    pcall(function()
        if type(listfiles) == "function" then paths = listfiles(VavilonUI.ConfigFolder) or {} end
    end)
    local names = {}
    for _, path in ipairs(paths) do
        if type(path) == "string" and path:lower():match("%.json$") then
            local fileName = path:gsub("\\", "/"):match("([^/]+)$") or path
            table.insert(names, (fileName:gsub("%.json$", "")))
        end
    end
    table.sort(names, function(a, b) return a:lower() < b:lower() end)
    return names
end

-- ============================================================
-- Создание окна
-- ============================================================
function VavilonUI.CreateWindow(config)
    config = config or {}

    local window = {
        Title = config.Title or "VavilonUI",
        ToggleKey = config.ToggleKey or "RightShift",
        Size = config.Size or Vector2.new(660, 460),
        Tabs = {},
        Elements = {},
        Visible = true,
        Destroyed = false,
        _pages = {},
        _tabButtons = {},
        _meta = {},
    }

    local guiParent
    pcall(function()
        guiParent = (gethui and gethui()) or nil
    end)
    if not guiParent then guiParent = game:GetService("CoreGui") end

    pcall(function()
        local old = guiParent:FindFirstChild("VavilonUI_" .. window.Title)
        if old then old:Destroy() end
    end)

    local screenGui = Instance.new("ScreenGui")
    screenGui.Name = "VavilonUI_" .. window.Title
    screenGui.ResetOnSpawn = false
    screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

    local parented = pcall(function()
        screenGui.Parent = guiParent
    end)
    if not parented or not screenGui.Parent then
        warn("[VavilonUI] CoreGui недоступен, использую PlayerGui")
        screenGui.Parent = LocalPlayer:WaitForChild("PlayerGui")
    end

    -- main
    local main = Instance.new("Frame")
    main.Name = "Main"
    main.Size = UDim2.fromOffset(window.Size.X, window.Size.Y)
    main.Position = UDim2.fromScale(0.5, 0.5)
    main.AnchorPoint = Vector2.new(0.5, 0.5)
    main.BackgroundColor3 = theme().Main
    main.BorderSizePixel = 0
    main.Parent = screenGui
    corner(main, 16)

    local windowScale = Instance.new("UIScale")
    windowScale.Scale = 1
    windowScale.Parent = main

    local mainStroke = Instance.new("UIStroke")
    mainStroke.Thickness = 1.5
    mainStroke.Transparency = 0.3
    mainStroke.Color = theme().Outline
    mainStroke.Parent = main

    local mainGradient = Instance.new("UIGradient")
    mainGradient.Rotation = 90
    mainGradient.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(235, 235, 235))
    mainGradient.Parent = main


    -- top bar (drag)
    local topBar = Instance.new("Frame")
    topBar.Name = "TopBar"
    topBar.Size = UDim2.new(1, 0, 0, 42)
    topBar.BackgroundTransparency = 1
    topBar.ZIndex = 50
    topBar.Parent = main

    local title = Instance.new("TextLabel")
    title.Size = UDim2.new(1, -110, 1, 0)
    title.Position = UDim2.new(0, 16, 0, 0)
    title.BackgroundTransparency = 1
    title.Text = window.Title .. "  v" .. tostring(VavilonUI.Version)
    title.TextColor3 = theme().Text
    title.Font = Enum.Font.FredokaOne
    title.TextSize = 22
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.ZIndex = 51
    title.Parent = topBar
    addTextStroke(title, 1.4)

    local closeBtn = Instance.new("TextButton")
    closeBtn.Name = "CloseButton"
    closeBtn.Size = UDim2.new(0, 30, 0, 30)
    closeBtn.Position = UDim2.new(1, -40, 0, 6)
    closeBtn.BackgroundColor3 = theme().Panel
    closeBtn.BackgroundTransparency = 0.2
    closeBtn.Text = "✕"
    closeBtn.TextColor3 = theme().Text
    closeBtn.Font = Enum.Font.GothamBold
    closeBtn.TextSize = 14
    closeBtn.AutoButtonColor = false
    closeBtn.ZIndex = 51
    closeBtn.Parent = topBar
    corner(closeBtn, 8)
    addTextStroke(closeBtn, 1)
    closeBtn.MouseEnter:Connect(function()
        tween(closeBtn, 0.1, { BackgroundTransparency = 0 })
        playHover()
    end)
    closeBtn.MouseLeave:Connect(function()
        tween(closeBtn, 0.1, { BackgroundTransparency = 0.2 })
    end)
    closeBtn.MouseButton1Click:Connect(function()
        playClick()
        window:SetVisible(false)
    end)

    -- sidebar
    local sidebar = Instance.new("Frame")
    sidebar.Size = UDim2.new(0, 185, 1, -42)
    sidebar.Position = UDim2.new(1, -185, 0, 42)
    sidebar.BackgroundColor3 = theme().Sidebar
    sidebar.BorderSizePixel = 0
    sidebar.Parent = main
    corner(sidebar, 16)

    local sidebarGradient = Instance.new("UIGradient")
    sidebarGradient.Rotation = 90
    sidebarGradient.Transparency = NumberSequence.new(0, 0.25)
    sidebarGradient.Parent = sidebar

    -- profile card
    local profileCard = Instance.new("Frame")
    profileCard.Name = "ProfileCard"
    profileCard.Size = UDim2.new(1, -14, 0, 56)
    profileCard.Position = UDim2.new(0, 7, 0, 8)
    profileCard.BackgroundColor3 = theme().Panel
    profileCard.BackgroundTransparency = 0.25
    profileCard.BorderSizePixel = 0
    profileCard.Parent = sidebar
    corner(profileCard, 10)

    local avatarImg = Instance.new("ImageLabel")
    avatarImg.Size = UDim2.new(0, 40, 0, 40)
    avatarImg.Position = UDim2.new(0, 8, 0.5, -20)
    avatarImg.BackgroundColor3 = theme().AccentLight
    avatarImg.BorderSizePixel = 0
    avatarImg.Parent = profileCard
    corner(avatarImg, 20)
    pcall(function()
        avatarImg.Image = "rbxthumb://type=AvatarHeadShot&id=" .. tostring(LocalPlayer.UserId) .. "&w=150&h=150"
    end)

    local profileName = Instance.new("TextLabel")
    profileName.Size = UDim2.new(1, -58, 0, 18)
    profileName.Position = UDim2.new(0, 54, 0, 9)
    profileName.BackgroundTransparency = 1
    profileName.Text = LocalPlayer.DisplayName
    profileName.TextColor3 = theme().Text
    profileName.Font = Enum.Font.GothamBold
    profileName.TextSize = 13
    profileName.TextXAlignment = Enum.TextXAlignment.Left
    profileName.TextTruncate = Enum.TextTruncate.AtEnd
    profileName.Parent = profileCard
    addTextStroke(profileName, 1)

    local profileSub = Instance.new("TextLabel")
    profileSub.Size = UDim2.new(1, -58, 0, 14)
    profileSub.Position = UDim2.new(0, 54, 0, 27)
    profileSub.BackgroundTransparency = 1
    profileSub.Text = "@" .. LocalPlayer.Name
    profileSub.TextColor3 = theme().Muted
    profileSub.Font = Enum.Font.Gotham
    profileSub.TextSize = 11
    profileSub.TextXAlignment = Enum.TextXAlignment.Left
    profileSub.TextTruncate = Enum.TextTruncate.AtEnd
    profileSub.Parent = profileCard

    addThemeHook(function(t)
        if window.Destroyed then return end
        profileCard.BackgroundColor3 = t.Panel
        avatarImg.BackgroundColor3 = t.AccentLight
        profileName.TextColor3 = t.Text
        profileSub.TextColor3 = t.Muted
    end)

    local tabHolder = Instance.new("ScrollingFrame")
    tabHolder.Size = UDim2.new(1, -14, 1, -80)
    tabHolder.Position = UDim2.new(0, 7, 0, 70)
    tabHolder.BackgroundTransparency = 1
    tabHolder.BorderSizePixel = 0
    tabHolder.ScrollBarThickness = 3
    tabHolder.ScrollBarImageTransparency = 0.4
    tabHolder.AutomaticCanvasSize = Enum.AutomaticSize.Y
    tabHolder.CanvasSize = UDim2.new(0, 0, 0, 0)
    tabHolder.Parent = sidebar

    local tabLayout = Instance.new("UIListLayout")
    tabLayout.Padding = UDim.new(0, 6)
    tabLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
    tabLayout.Parent = tabHolder

    -- content
    local content = Instance.new("Frame")
    content.Size = UDim2.new(1, -215, 1, -58)
    content.Position = UDim2.new(0, 10, 0, 46)
    content.BackgroundColor3 = theme().Content
    content.BorderSizePixel = 0
    content.Parent = main
    corner(content, 14)

    local pageHolder = Instance.new("Frame")
    pageHolder.Size = UDim2.new(1, -26, 1, -58)
    pageHolder.Position = UDim2.new(0, 13, 0, 48)
    pageHolder.BackgroundTransparency = 1
    pageHolder.ClipsDescendants = true
    pageHolder.Parent = content

    window._gui = screenGui
    window._main = main
    window._pageHolder = pageHolder

    -- resize grip (right-bottom corner)
    local resizeGrip = Instance.new("TextButton")
    resizeGrip.Name = "ResizeGrip"
    resizeGrip.Size = UDim2.new(0, 20, 0, 20)
    resizeGrip.Position = UDim2.new(1, -22, 1, -22)
    resizeGrip.BackgroundTransparency = 1
    resizeGrip.Text = "◢"
    resizeGrip.ZIndex = 60
    resizeGrip.Parent = main
    resizeGrip.TextColor3 = theme().Text
    resizeGrip.TextTransparency = 0.45
    resizeGrip.TextSize = 13
    resizeGrip.Font = Enum.Font.GothamBold
    resizeGrip.AutoButtonColor = false

    local resizing, resizeStart, startSize, resizeConn
    resizeGrip.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            resizing = true
            resizeStart = input.Position
            startSize = main.AbsoluteSize
            if resizeConn then resizeConn:Disconnect() end
            resizeConn = UserInputService.InputChanged:Connect(function(move)
                if not resizing then return end
                if move.UserInputType ~= Enum.UserInputType.MouseMovement and move.UserInputType ~= Enum.UserInputType.Touch then return end
                local delta = move.Position - resizeStart
                local w = math.clamp(math.floor(startSize.X + delta.X), 480, 1400)
                local h = math.clamp(math.floor(startSize.Y + delta.Y), 330, 900)
                main.Size = UDim2.fromOffset(w, h)
            end)
        end
    end)

    UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            resizing = false
            if resizeConn then resizeConn:Disconnect() resizeConn = nil end
        end
    end)

    -- drag
    local dragging, dragStart, startPos, dragConn
    topBar.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = input.Position
            startPos = main.Position
            if dragConn then dragConn:Disconnect() end
            dragConn = UserInputService.InputChanged:Connect(function(move)
                if not dragging then return end
                if move.UserInputType ~= Enum.UserInputType.MouseMovement and move.UserInputType ~= Enum.UserInputType.Touch then return end
                local delta = move.Position - dragStart
                main.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
            end)
        end
    end)
    UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
            if dragConn then dragConn:Disconnect() dragConn = nil end
        end
    end)

    -- toggle key
    UserInputService.InputBegan:Connect(function(input, gpe)
        if gpe then return end
        if input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode.Name == window.ToggleKey then
            window:SetVisible(not window.Visible)
        end
    end)

    -- theme hook окна
    addThemeHook(function(t)
        if window.Destroyed then return end
        main.BackgroundColor3 = t.Main
        sidebar.BackgroundColor3 = t.Sidebar
        content.BackgroundColor3 = t.Content
        title.TextColor3 = t.Text
        mainStroke.Color = t.Outline
        closeBtn.BackgroundColor3 = t.Panel
        closeBtn.TextColor3 = t.Text
        tabHolder.ScrollBarImageColor3 = t.Accent
        for name, btn in pairs(window._tabButtons) do
            local page = window._pages[name]
            local selected = page and page.Visible
            btn.BackgroundColor3 = selected and t.Accent or t.AccentLight
            btn.TextColor3 = selected and Color3.fromRGB(255, 255, 255) or t.Text
        end
    end)

    local closePickerRef

    function window:SetVisible(state)
        window.Visible = state and true or false
        main.Visible = window.Visible
        if not window.Visible and closePickerRef then
            pcall(closePickerRef)
        end
        if window.Visible then
            main.BackgroundTransparency = 1
            tween(main, 0.18, { BackgroundTransparency = 0 })
            windowScale.Scale = 0.85
            tween(windowScale, 0.22, { Scale = 1 }, Enum.EasingStyle.Back)
        end
    end

    function window:Toggle()
        window:SetVisible(not window.Visible)
    end

    function window:Destroy()
        window.Destroyed = true
        screenGui:Destroy()
    end

    function window:SetTheme(name)
        if THEMES[name] then VavilonUI.SetTheme(name) end
    end

    function window:ShowTab(name)
        window._activeTab = name
        for n, page in pairs(window._pages) do
            if n ~= name then
                page.Visible = false
                page.Position = UDim2.new(0, 0, 0, 0)
            end
        end
        local newPage = window._pages[name]
        if newPage then
            newPage.Visible = true
            newPage.Position = UDim2.new(0, 26, 0, 0)
            tween(newPage, 0.18, { Position = UDim2.new(0, 0, 0, 0) })
        end
        local t = theme()
        for n, btn in pairs(window._tabButtons) do
            local selected = (n == name)
            tween(btn, 0.15, { BackgroundColor3 = selected and t.Accent or t.AccentLight })
            btn.TextColor3 = selected and Color3.fromRGB(255, 255, 255) or t.Text
        end
    end

    -- --------------------------------------------------------
    -- Регистрация контролов (для конфигов)
    -- --------------------------------------------------------
    local function registerElement(element, configKey, getFn, setFn)
        element.configKey = configKey
        element.Get = getFn
        element.OnSet = nil
        element.Set = function(v)
            setFn(v)
            if element.OnSet then pcall(element.OnSet, getFn()) end
        end
        table.insert(window.Elements, element)
        return element
    end

    -- --------------------------------------------------------
    -- Круглый пикер цвета (окно с кругом/квадратом выбора)
    -- --------------------------------------------------------
    local pickerGui
    local pickerConns = {}

    local function closeColorPicker()
        for _, conn in ipairs(pickerConns) do
            pcall(function() conn:Disconnect() end)
        end
        pickerConns = {}
        if pickerGui then
            pickerGui:Destroy()
            pickerGui = nil
        end
    end
    closePickerRef = closeColorPicker

    local function openColorPicker(startHex, onPick)
        closeColorPicker()

        local holder = Instance.new("Frame")
        holder.Name = "_vavilon_colorpicker"
        holder.Size = UDim2.fromOffset(236, 250)
        holder.Position = UDim2.new(0.5, 0, 0.5, 0)
        holder.AnchorPoint = Vector2.new(0.5, 0.5)
        holder.BackgroundColor3 = theme().Panel
        holder.BorderSizePixel = 0
        holder.ZIndex = 200
        holder.Parent = main
        pickerGui = holder
        corner(holder, 12)

        local holderStroke = Instance.new("UIStroke")
        holderStroke.Thickness = 1.5
        holderStroke.Transparency = 0.3
        holderStroke.Color = theme().Outline
        holderStroke.Parent = holder

        local header = Instance.new("TextLabel")
        header.Size = UDim2.new(1, -46, 0, 28)
        header.Position = UDim2.new(0, 12, 0, 2)
        header.BackgroundTransparency = 1
        header.Text = "Color"
        header.TextColor3 = theme().Text
        header.Font = Enum.Font.GothamBold
        header.TextSize = 13
        header.TextXAlignment = Enum.TextXAlignment.Left
        header.ZIndex = 201
        header.Parent = holder
        addTextStroke(header, 1)

        local closeP = Instance.new("TextButton")
        closeP.Size = UDim2.new(0, 24, 0, 24)
        closeP.Position = UDim2.new(1, -30, 0, 3)
        closeP.BackgroundColor3 = theme().AccentLight
        closeP.Text = "✕"
        closeP.TextColor3 = theme().Text
        closeP.Font = Enum.Font.GothamBold
        closeP.TextSize = 12
        closeP.AutoButtonColor = false
        closeP.ZIndex = 201
        closeP.Parent = holder
        corner(closeP, 8)
        closeP.MouseButton1Click:Connect(function()
            playClick()
            closeColorPicker()
        end)

        local h0, s0, v0 = rgbToHsv(hexToRgb(startHex))
        local hue, sat, val = h0 or 0, s0 or 1, v0 or 1

        local svBack = Instance.new("Frame")
        svBack.Size = UDim2.new(1, -24, 0, 128)
        svBack.Position = UDim2.new(0, 12, 0, 34)
        svBack.BackgroundColor3 = Color3.fromHSV(hue, 1, 1)
        svBack.BorderSizePixel = 0
        svBack.ZIndex = 201
        svBack.Parent = holder
        corner(svBack, 8)

        local whiteGrad = Instance.new("UIGradient")
        whiteGrad.Transparency = NumberSequence.new(0, 1)
        whiteGrad.Parent = svBack

        local blackOverlay = Instance.new("Frame")
        blackOverlay.Size = UDim2.fromScale(1, 1)
        blackOverlay.BackgroundColor3 = Color3.new(0, 0, 0)
        blackOverlay.BorderSizePixel = 0
        blackOverlay.ZIndex = 202
        blackOverlay.Parent = svBack
        corner(blackOverlay, 8)

        local blackGrad = Instance.new("UIGradient")
        blackGrad.Rotation = 90
        blackGrad.Transparency = NumberSequence.new(1, 0)
        blackGrad.Parent = blackOverlay

        local svCursor = Instance.new("Frame")
        svCursor.Size = UDim2.fromOffset(12, 12)
        svCursor.AnchorPoint = Vector2.new(0.5, 0.5)
        svCursor.BackgroundColor3 = Color3.new(1, 1, 1)
        svCursor.BorderSizePixel = 0
        svCursor.ZIndex = 203
        svCursor.Parent = svBack
        corner(svCursor, 6)

        local hueBar = Instance.new("Frame")
        hueBar.Size = UDim2.new(1, -24, 0, 14)
        hueBar.Position = UDim2.new(0, 12, 0, 172)
        hueBar.BorderSizePixel = 0
        hueBar.ZIndex = 201
        hueBar.Parent = holder
        corner(hueBar, 7)

        local hueGrad = Instance.new("UIGradient")
        hueGrad.Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 0, 0)),
            ColorSequenceKeypoint.new(0.17, Color3.fromRGB(255, 255, 0)),
            ColorSequenceKeypoint.new(0.33, Color3.fromRGB(0, 255, 0)),
            ColorSequenceKeypoint.new(0.5, Color3.fromRGB(0, 255, 255)),
            ColorSequenceKeypoint.new(0.67, Color3.fromRGB(0, 0, 255)),
            ColorSequenceKeypoint.new(0.83, Color3.fromRGB(255, 0, 255)),
            ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 0, 0)),
        })
        hueGrad.Parent = hueBar

        local hueCursor = Instance.new("Frame")
        hueCursor.Size = UDim2.new(0, 4, 1, 4)
        hueCursor.AnchorPoint = Vector2.new(0.5, 0.5)
        hueCursor.BackgroundColor3 = Color3.new(1, 1, 1)
        hueCursor.BorderSizePixel = 0
        hueCursor.ZIndex = 203
        hueCursor.Parent = hueBar
        corner(hueCursor, 2)

        local preview = Instance.new("Frame")
        preview.Size = UDim2.new(0, 30, 0, 30)
        preview.Position = UDim2.new(0, 12, 1, -40)
        preview.BorderSizePixel = 0
        preview.ZIndex = 201
        preview.Parent = holder
        corner(preview, 8)

        local previewStroke = Instance.new("UIStroke")
        previewStroke.Thickness = 1.5
        previewStroke.Color = theme().TextStroke
        previewStroke.Parent = preview

        local hexBox = Instance.new("TextBox")
        hexBox.Size = UDim2.new(0, 92, 0, 26)
        hexBox.Position = UDim2.new(0, 52, 1, -37)
        hexBox.BackgroundColor3 = inputColor()
        hexBox.BackgroundTransparency = 0.3
        hexBox.BorderSizePixel = 0
        hexBox.Text = tostring(startHex or "#FFFFFF")
        hexBox.PlaceholderText = "#RRGGBB"
        hexBox.PlaceholderColor3 = theme().Text
        hexBox.TextColor3 = theme().Text
        hexBox.Font = Enum.Font.Gotham
        hexBox.TextSize = 12
        hexBox.ClearTextOnFocus = false
        hexBox.TextXAlignment = Enum.TextXAlignment.Center
        hexBox.ZIndex = 201
        hexBox.Parent = holder
        corner(hexBox, 6)

        local function updateColor()
            local color = Color3.fromHSV(hue, sat, val)
            preview.BackgroundColor3 = color
            svBack.BackgroundColor3 = Color3.fromHSV(hue, 1, 1)
            svCursor.Position = UDim2.new(sat, 0, 1 - val, 0)
            hueCursor.Position = UDim2.new(hue, 0, 0.5, 0)
            local hex = string.format("#%02X%02X%02X",
                math.floor(color.R * 255 + 0.5),
                math.floor(color.G * 255 + 0.5),
                math.floor(color.B * 255 + 0.5))
            hexBox.Text = hex
            if onPick then pcall(onPick, hex) end
        end
        updateColor()

        hexBox.FocusLost:Connect(function(enterPressed)
            if not enterPressed then return end
            local clean = tostring(hexBox.Text):gsub("#", "")
            if #clean == 6 and clean:match("^[%x]+$") then
                hue, sat, val = rgbToHsv(hexToRgb("#" .. clean))
            end
            updateColor()
        end)

        local function track(conn)
            table.insert(pickerConns, conn)
            return conn
        end

        local draggingSv = false
        local function applySv(input)
            local pos = svBack.AbsolutePosition
            local size = svBack.AbsoluteSize
            if size.X <= 0 or size.Y <= 0 then return end
            sat = math.clamp((input.Position.X - pos.X) / size.X, 0, 1)
            val = math.clamp(1 - (input.Position.Y - pos.Y) / size.Y, 0, 1)
            updateColor()
        end
        svBack.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                draggingSv = true
                applySv(input)
            end
        end)
        track(UserInputService.InputChanged:Connect(function(move)
            if draggingSv and (move.UserInputType == Enum.UserInputType.MouseMovement or move.UserInputType == Enum.UserInputType.Touch) then
                applySv(move)
            end
        end))

        local draggingHue = false
        local function applyHue(input)
            local pos = hueBar.AbsolutePosition
            local size = hueBar.AbsoluteSize
            if size.X <= 0 then return end
            hue = math.clamp((input.Position.X - pos.X) / size.X, 0, 1)
            updateColor()
        end
        hueBar.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                draggingHue = true
                applyHue(input)
            end
        end)
        track(UserInputService.InputChanged:Connect(function(move)
            if draggingHue and (move.UserInputType == Enum.UserInputType.MouseMovement or move.UserInputType == Enum.UserInputType.Touch) then
                applyHue(move)
            end
        end))

        track(UserInputService.InputEnded:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                draggingSv = false
                draggingHue = false
            end
        end))

        local draggingWin, winStart, winPos, winConn
        header.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                draggingWin = true
                winStart = input.Position
                winPos = holder.Position
                winConn = UserInputService.InputChanged:Connect(function(move)
                    if not draggingWin then return end
                    if move.UserInputType ~= Enum.UserInputType.MouseMovement and move.UserInputType ~= Enum.UserInputType.Touch then return end
                    local delta = move.Position - winStart
                    holder.Position = UDim2.new(winPos.X.Scale, winPos.X.Offset + delta.X, winPos.Y.Scale, winPos.Y.Offset + delta.Y)
                end)
            end
        end)
        track(UserInputService.InputEnded:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                draggingWin = false
                if winConn then winConn:Disconnect() winConn = nil end
            end
        end))
    end

    -- --------------------------------------------------------
    -- Контролы: фабрика, привязывается к каждой вкладке
    -- --------------------------------------------------------
    local function attachControls(tab, panel)

        function tab:AddSection(text)
            local lbl = Instance.new("TextLabel")
            lbl.Size = UDim2.new(1, -16, 0, 20)
            lbl.BackgroundTransparency = 1
            lbl.Text = text
            lbl.TextColor3 = theme().Accent
            lbl.Font = Enum.Font.GothamBold
            lbl.TextSize = 12
            lbl.TextXAlignment = Enum.TextXAlignment.Left
            lbl.Parent = panel
            addTextStroke(lbl, 1)

            addThemeHook(function(t)
                if window.Destroyed then return end
                lbl.TextColor3 = t.Accent
            end)
            return lbl
        end

        function tab:AddLabel(text, height)
            local lbl = Instance.new("TextLabel")
            lbl.Size = UDim2.new(1, -16, 0, height or 22)
            lbl.BackgroundTransparency = 1
            lbl.Text = text
            lbl.TextColor3 = theme().Text
            lbl.Font = Enum.Font.Gotham
            lbl.TextSize = 13
            lbl.TextWrapped = true
            lbl.TextXAlignment = Enum.TextXAlignment.Left
            lbl.Parent = panel
            addTextStroke(lbl, 1)

            local element = {}
            addThemeHook(function(t)
                if window.Destroyed then return end
                lbl.TextColor3 = t.Text
            end)
            function element.SetText(v) lbl.Text = tostring(v) end
            registerElement(element, nil,
                function() return lbl.Text end,
                function(v) element.SetText(v) end)
            return element
        end

        function tab:AddToggle(text, default, callback, configKey)
            local value = default and true or false

            local row = Instance.new("Frame")
            row.Size = UDim2.new(1, -16, 0, 28)
            row.BackgroundTransparency = 1
            row.Parent = panel

            local label = Instance.new("TextLabel")
            label.Size = UDim2.new(1, -60, 1, 0)
            label.BackgroundTransparency = 1
            label.Text = text
            label.TextColor3 = theme().Text
            label.Font = Enum.Font.Gotham
            label.TextSize = 13
            label.TextXAlignment = Enum.TextXAlignment.Left
            label.Parent = row
            addTextStroke(label, 1)

            local container = Instance.new("TextButton")
            container.Size = UDim2.new(0, 40, 0, 22)
            container.Position = UDim2.new(1, -42, 0.5, -11)
            container.BackgroundColor3 = value and theme().Accent or Color3.fromRGB(200, 200, 210)
            container.BackgroundTransparency = value and 0.3 or 0.4
            container.BorderSizePixel = 0
            container.Text = ""
            container.AutoButtonColor = false
            container.Parent = row
            corner(container, 11)

            local thumb = Instance.new("Frame")
            thumb.Size = UDim2.new(0, 16, 0, 16)
            thumb.Position = value and UDim2.new(1, -19, 0.5, -8) or UDim2.new(0, 3, 0.5, -8)
            thumb.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
            thumb.BorderSizePixel = 0
            thumb.Parent = container
            corner(thumb, 8)

            local thumbScale = Instance.new("UIScale")
            thumbScale.Scale = 1
            thumbScale.Parent = thumb

            local element = { Value = value }

            local function render()
                local t = theme()
                container.BackgroundColor3 = value and t.Accent or Color3.fromRGB(200, 200, 210)
                container.BackgroundTransparency = value and 0.3 or 0.4
                tween(thumb, 0.15, { Position = value and UDim2.new(1, -19, 0.5, -8) or UDim2.new(0, 3, 0.5, -8) })
            end

            addThemeHook(function(t)
                if window.Destroyed then return end
                label.TextColor3 = t.Text
                render()
            end)

            local function set(newValue, silent)
                value = newValue and true or false
                element.Value = value
                render()
                if callback and not silent then callback(value) end
            end

            container.MouseButton1Click:Connect(function()
                playClick()
                thumbScale.Scale = 1.25
                tween(thumbScale, 0.14, { Scale = 1 }, Enum.EasingStyle.Back)
                set(not value)
            end)

            return registerElement(element, configKey or text,
                function() return value end,
                function(v) set(v == true, true) end)
        end

        function tab:AddSlider(text, min, max, step, default, callback, configKey)
            step = step or 1
            min = min or 0
            max = max or 100

            local function roundToStep(v)
                v = math.clamp(tonumber(v) or min, min, max)
                local steps = math.floor((v - min) / step + 0.5)
                return math.clamp(min + steps * step, min, max)
            end

            local function decimalsOf(stepValue)
                local s = string.format("%.10f", stepValue):gsub("0+$", ""):gsub("%.$", "")
                local d = s:match("%.(%d+)")
                return d and #d or 0
            end

            local decimals = decimalsOf(step)

            local function formatValue(v)
                v = roundToStep(v)
                if decimals <= 0 then return tostring(math.floor(v + 0.5)) end
                local formatted = string.format("%." .. decimals .. "f", v)
                return formatted:gsub("(%..-)0+$", "%1"):gsub("%.$", "")
            end

            local value = roundToStep(default)

            local row = Instance.new("Frame")
            row.Size = UDim2.new(1, -16, 0, 46)
            row.BackgroundTransparency = 1
            row.Parent = panel

            local label = Instance.new("TextLabel")
            label.Size = UDim2.new(1, -70, 0, 18)
            label.BackgroundTransparency = 1
            label.Text = text
            label.TextColor3 = theme().Text
            label.Font = Enum.Font.Gotham
            label.TextSize = 13
            label.TextXAlignment = Enum.TextXAlignment.Left
            label.Parent = row
            addTextStroke(label, 1)

            local valBox = Instance.new("TextBox")
            valBox.Size = UDim2.new(0, 62, 0, 24)
            valBox.Position = UDim2.new(1, -64, 0, -2)
            valBox.Text = formatValue(value)
            valBox.TextColor3 = theme().Accent
            valBox.TextSize = 13
            valBox.Font = Enum.Font.GothamBold
            valBox.BackgroundColor3 = inputColor()
            valBox.BackgroundTransparency = 0.35
            valBox.BorderSizePixel = 0
            valBox.ClearTextOnFocus = false
            valBox.TextXAlignment = Enum.TextXAlignment.Center
            valBox.Parent = row
            corner(valBox, 6)

            local track = Instance.new("Frame")
            track.Size = UDim2.new(1, 0, 0, 6)
            track.Position = UDim2.new(0, 0, 0, 32)
            track.BackgroundColor3 = Color3.fromRGB(200, 200, 210)
            track.BackgroundTransparency = 0.5
            track.BorderSizePixel = 0
            track.Parent = row
            corner(track, 3)

            local fill = Instance.new("Frame")
            fill.Size = UDim2.new(math.clamp((value - min) / (max - min), 0, 1), 0, 1, 0)
            fill.BackgroundColor3 = theme().Accent
            fill.BackgroundTransparency = 0.3
            fill.BorderSizePixel = 0
            fill.Parent = track
            corner(fill, 3)

            local element = { Value = value }

            addThemeHook(function(t)
                if window.Destroyed then return end
                valBox.TextColor3 = t.Accent
                valBox.BackgroundColor3 = inputColor()
                label.TextColor3 = t.Text
                fill.BackgroundColor3 = t.Accent
            end)

            local function setValue(newValue, silent)
                value = roundToStep(newValue)
                element.Value = value
                local p = 0
                if max > min then p = math.clamp((value - min) / (max - min), 0, 1) end
                fill.Size = UDim2.new(p, 0, 1, 0)
                valBox.Text = formatValue(value)
                if callback and not silent then callback(value) end
            end

            local dragging = false
            local conn
            local function update(input)
                local tPos = track.AbsolutePosition
                local tSize = track.AbsoluteSize
                if tSize.X <= 0 then return end
                local perc = math.clamp((input.Position.X - tPos.X) / tSize.X, 0, 1)
                setValue(min + perc * (max - min))
            end

            track.InputBegan:Connect(function(input)
                if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                    playClick()
                    dragging = true
                    update(input)
                    if conn then conn:Disconnect() end
                    conn = UserInputService.InputChanged:Connect(function(move)
                        if not dragging then return end
                        if move.UserInputType == Enum.UserInputType.MouseMovement or move.UserInputType == Enum.UserInputType.Touch then
                            update(move)
                        end
                    end)
                end
            end)
            UserInputService.InputEnded:Connect(function(input)
                if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                    dragging = false
                    if conn then conn:Disconnect() conn = nil end
                end
            end)

            valBox.FocusLost:Connect(function()
                local cleaned = valBox.Text:gsub("[^%d%-%.]", "")
                local entered = tonumber(cleaned)
                if entered ~= nil then
                    setValue(entered)
                else
                    valBox.Text = formatValue(value)
                end
            end)

            return registerElement(element, configKey or text,
                function() return value end,
                function(v) setValue(tonumber(v) or value, true) end)
        end

        function tab:AddDropdown(text, items, default, callback, configKey)
            items = items or {}

            local row = Instance.new("Frame")
            row.Size = UDim2.new(1, -16, 0, 36)
            row.BackgroundTransparency = 1
            row.Parent = panel

            local label = Instance.new("TextLabel")
            label.Size = UDim2.new(1, -170, 1, 0)
            label.BackgroundTransparency = 1
            label.Text = text
            label.TextColor3 = theme().Text
            label.Font = Enum.Font.Gotham
            label.TextSize = 13
            label.TextXAlignment = Enum.TextXAlignment.Left
            label.Parent = row
            addTextStroke(label, 1)

            local main = Instance.new("TextButton")
            main.Size = UDim2.new(0, 158, 0, 28)
            main.Position = UDim2.new(1, -160, 0.5, -14)
            main.BackgroundColor3 = inputColor()
            main.BackgroundTransparency = 0.4
            main.Text = default or "..."
            main.TextColor3 = theme().Text
            main.Font = Enum.Font.Gotham
            main.TextSize = 12
            main.AutoButtonColor = false
            main.Parent = row
            corner(main, 6)

            local open = false
            local scroll = Instance.new("ScrollingFrame")
            scroll.Size = UDim2.new(0, 158, 0, math.min(#items * 26, 120))
            scroll.Position = UDim2.new(1, -160, 0, 34)
            scroll.BackgroundColor3 = theme().Panel
            scroll.BackgroundTransparency = 0.05
            scroll.BorderSizePixel = 0
            scroll.Visible = false
            scroll.ZIndex = 20
            scroll.CanvasSize = UDim2.new(0, 0, 0, #items * 26)
            scroll.ScrollBarThickness = 2
            scroll.ScrollBarImageColor3 = theme().Accent
            scroll.Parent = row
            corner(scroll, 6)

            local element = { Value = default or "..." }
            local optionButtons = {}

            local function setOpen(state)
                open = state and true or false
                scroll.Visible = open
                row.ZIndex = open and 30 or 1
                main.BackgroundColor3 = open and theme().Accent or inputColor()
                main.BackgroundTransparency = open and 0.15 or 0.4
            end

            local function select(item, silent)
                element.Value = item
                main.Text = tostring(item)
                setOpen(false)
                if callback and not silent then callback(item) end
            end

            local function fillItems(newItems)
                items = newItems or items
                for _, oldBtn in ipairs(optionButtons) do
                    oldBtn:Destroy()
                end
                optionButtons = {}
                scroll.Size = UDim2.new(0, 158, 0, math.min(#items * 26, 120))
                scroll.CanvasSize = UDim2.new(0, 0, 0, #items * 26)
                for i, item in ipairs(items) do
                    local btn = Instance.new("TextButton")
                    btn.Size = UDim2.new(1, -4, 0, 24)
                    btn.Position = UDim2.new(0, 2, 0, (i - 1) * 26 + 1)
                    btn.BackgroundColor3 = theme().Panel
                    btn.BackgroundTransparency = 1
                    btn.Text = "  " .. tostring(item)
                    btn.TextColor3 = theme().Text
                    btn.Font = Enum.Font.Gotham
                    btn.TextSize = 12
                    btn.TextXAlignment = Enum.TextXAlignment.Left
                    btn.ZIndex = 21
                    btn.AutoButtonColor = false
                    btn.Parent = scroll
                    corner(btn, 4)
                    table.insert(optionButtons, btn)

                    btn.MouseEnter:Connect(function()
                        btn.BackgroundTransparency = 0.25
                        playHover()
                    end)
                    btn.MouseLeave:Connect(function()
                        btn.BackgroundTransparency = 1
                    end)
                    btn.MouseButton1Click:Connect(function()
                        playClick()
                        select(item)
                    end)
                end
            end
            fillItems(items)

            main.MouseButton1Click:Connect(function()
                playClick()
                setOpen(not open)
            end)

            addThemeHook(function(t)
                if window.Destroyed then return end
                label.TextColor3 = t.Text
                main.TextColor3 = t.Text
                main.BackgroundColor3 = open and t.Accent or inputColor()
                scroll.BackgroundColor3 = t.Panel
                scroll.ScrollBarImageColor3 = t.Accent
                for _, btn in ipairs(optionButtons) do
                    btn.TextColor3 = t.Text
                end
            end)

            element.SetItems = fillItems

            return registerElement(element, configKey or text,
                function() return element.Value end,
                function(v) select(tostring(v), true) end)
        end

        function tab:AddKeybind(text, default, callback, configKey)
            local value = default or "None"

            local row = Instance.new("Frame")
            row.Size = UDim2.new(1, -16, 0, 34)
            row.BackgroundTransparency = 1
            row.Parent = panel

            local label = Instance.new("TextLabel")
            label.Size = UDim2.new(1, -104, 1, 0)
            label.BackgroundTransparency = 1
            label.Text = text
            label.TextColor3 = theme().Text
            label.Font = Enum.Font.Gotham
            label.TextSize = 13
            label.TextXAlignment = Enum.TextXAlignment.Left
            label.Parent = row
            addTextStroke(label, 1)

            local btn = Instance.new("TextButton")
            btn.Size = UDim2.new(0, 92, 0, 28)
            btn.Position = UDim2.new(1, -94, 0.5, -14)
            btn.BackgroundColor3 = inputColor()
            btn.BackgroundTransparency = 0.4
            btn.Text = value
            btn.TextColor3 = theme().Text
            btn.Font = Enum.Font.GothamBold
            btn.TextSize = 12
            btn.AutoButtonColor = false
            btn.Parent = row
            corner(btn, 6)

            local element = { Value = value }
            local binding = false

            local function set(newValue, silent)
                value = tostring(newValue)
                element.Value = value
                btn.Text = value
                btn.BackgroundColor3 = inputColor()
                btn.BackgroundTransparency = 0.4
                if callback and not silent then callback(value) end
            end

            btn.MouseButton1Click:Connect(function()
                playClick()
                binding = true
                btn.BackgroundColor3 = theme().Accent
                btn.BackgroundTransparency = 0.15
                btn.Text = "..."
            end)

            UserInputService.InputBegan:Connect(function(input, gpe)
                if not binding then return end
                if input.UserInputType ~= Enum.UserInputType.Keyboard then return end
                binding = false
                set(input.KeyCode.Name)
            end)

            addThemeHook(function(t)
                if window.Destroyed then return end
                label.TextColor3 = t.Text
                btn.TextColor3 = t.Text
                btn.BackgroundColor3 = binding and t.Accent or inputColor()
            end)

            return registerElement(element, configKey or text,
                function() return value end,
                function(v) set(v, true) end)
        end

        function tab:AddButton(text, callback)
            local btn = Instance.new("TextButton")
            btn.Size = UDim2.new(1, -16, 0, 28)
            btn.BackgroundColor3 = inputColor()
            btn.BackgroundTransparency = 0.35
            btn.Text = text
            btn.TextColor3 = theme().Text
            btn.Font = Enum.Font.GothamBold
            btn.TextSize = 13
            btn.AutoButtonColor = false
            btn.Parent = panel
            corner(btn, 8)

            local btnGradient = Instance.new("UIGradient")
            btnGradient.Rotation = 90
            btnGradient.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(200, 200, 200))
            btnGradient.Parent = btn

            local btnStroke = Instance.new("UIStroke")
            btnStroke.Thickness = 1
            btnStroke.Transparency = 0.55
            btnStroke.Color = theme().TextStroke
            btnStroke.Parent = btn

            local btnScale = Instance.new("UIScale")
            btnScale.Scale = 1
            btnScale.Parent = btn

            btn.MouseEnter:Connect(function()
                tween(btn, 0.1, { BackgroundTransparency = 0.15 })
                tween(btnScale, 0.12, { Scale = 1.02 })
                playHover()
            end)
            btn.MouseLeave:Connect(function()
                tween(btn, 0.1, { BackgroundTransparency = 0.35 })
                tween(btnScale, 0.12, { Scale = 1 })
            end)
            btn.MouseButton1Down:Connect(function()
                tween(btn, 0.06, { BackgroundTransparency = 0.05 })
                tween(btnScale, 0.06, { Scale = 0.97 })
            end)
            btn.MouseButton1Up:Connect(function()
                tween(btn, 0.08, { BackgroundTransparency = 0.15 })
                tween(btnScale, 0.1, { Scale = 1.02 })
            end)
            btn.MouseButton1Click:Connect(function()
                playClick()
                if callback then callback() end
            end)

            addThemeHook(function(t)
                if window.Destroyed then return end
                btn.TextColor3 = t.Text
                btn.BackgroundColor3 = inputColor()
                btnStroke.Color = t.TextStroke
            end)
            return btn
        end

        function tab:AddInput(text, placeholder, default, callback, configKey)
            local row = Instance.new("Frame")
            row.Size = UDim2.new(1, -16, 0, 34)
            row.BackgroundTransparency = 1
            row.Parent = panel

            local label = Instance.new("TextLabel")
            label.Size = UDim2.new(0.45, 0, 1, 0)
            label.BackgroundTransparency = 1
            label.Text = text
            label.TextColor3 = theme().Text
            label.Font = Enum.Font.Gotham
            label.TextSize = 13
            label.TextXAlignment = Enum.TextXAlignment.Left
            label.Parent = row
            addTextStroke(label, 1)

            local box = Instance.new("TextBox")
            box.Size = UDim2.new(0.52, 0, 0, 28)
            box.Position = UDim2.new(0.48, 0, 0.5, -14)
            box.BackgroundColor3 = inputColor()
            box.BackgroundTransparency = 0.35
            box.BorderSizePixel = 0
            box.Text = default or ""
            box.PlaceholderText = placeholder or "..."
            box.PlaceholderColor3 = theme().Text
            box.TextColor3 = theme().Text
            box.Font = Enum.Font.Gotham
            box.TextSize = 12
            box.ClearTextOnFocus = false
            box.TextXAlignment = Enum.TextXAlignment.Center
            box.Parent = row
            corner(box, 6)

            local element = { Value = default or "" }

            box.FocusLost:Connect(function(enterPressed)
                element.Value = box.Text
                if enterPressed and callback then callback(box.Text) end
            end)

            addThemeHook(function(t)
                if window.Destroyed then return end
                label.TextColor3 = t.Text
                box.TextColor3 = t.Text
                box.PlaceholderColor3 = t.Text
                box.BackgroundColor3 = inputColor()
            end)

            return registerElement(element, configKey or text,
                function() return element.Value end,
                function(v)
                    element.Value = tostring(v)
                    box.Text = tostring(v)
                end)
        end

        function tab:AddColor(text, defaultHex, callback, configKey)
            local row = Instance.new("Frame")
            row.Size = UDim2.new(1, -16, 0, 34)
            row.BackgroundTransparency = 1
            row.Parent = panel

            local label = Instance.new("TextLabel")
            label.Size = UDim2.new(0.45, 0, 1, 0)
            label.BackgroundTransparency = 1
            label.Text = text
            label.TextColor3 = theme().Text
            label.Font = Enum.Font.Gotham
            label.TextSize = 13
            label.TextXAlignment = Enum.TextXAlignment.Left
            label.Parent = row
            addTextStroke(label, 1)

            local box = Instance.new("TextBox")
            box.Size = UDim2.new(0.38, 0, 0, 28)
            box.Position = UDim2.new(0.48, 0, 0.5, -14)
            box.BackgroundColor3 = inputColor()
            box.BackgroundTransparency = 0.35
            box.BorderSizePixel = 0
            box.Text = defaultHex or "#FFFFFF"
            box.TextColor3 = theme().Text
            box.Font = Enum.Font.Gotham
            box.TextSize = 12
            box.ClearTextOnFocus = false
            box.TextXAlignment = Enum.TextXAlignment.Center
            box.Parent = row
            corner(box, 6)

            local swatch = Instance.new("TextButton")
            swatch.Size = UDim2.new(0, 28, 0, 28)
            swatch.Position = UDim2.new(1, -30, 0.5, -14)
            swatch.BorderSizePixel = 0
            swatch.Text = ""
            swatch.AutoButtonColor = false
            swatch.ZIndex = 5
            swatch.Parent = row
            corner(swatch, 14)

            local swatchStroke = Instance.new("UIStroke")
            swatchStroke.Thickness = 1.5
            swatchStroke.Color = theme().TextStroke
            swatchStroke.Parent = swatch

            local element = { Value = defaultHex or "#FFFFFF" }

            local function applyHex(hex, silent)
                hex = tostring(hex):gsub("#", "")
                if #hex == 6 and hex:match("^[%x]+$") then
                    element.Value = "#" .. hex:upper()
                    box.Text = element.Value
                    swatch.BackgroundColor3 = Color3.fromRGB(
                        tonumber(hex:sub(1, 2), 16),
                        tonumber(hex:sub(3, 4), 16),
                        tonumber(hex:sub(5, 6), 16)
                    )
                    if callback and not silent then callback(element.Value) end
                    return true
                end
                return false
            end

            applyHex(element.Value, true)

            swatch.MouseButton1Click:Connect(function()
                playClick()
                openColorPicker(element.Value, function(hex)
                    applyHex(hex, false)
                end)
            end)

            box.FocusLost:Connect(function(enterPressed)
                if enterPressed and not applyHex(box.Text) then
                    box.Text = element.Value
                end
            end)

            addThemeHook(function(t)
                if window.Destroyed then return end
                label.TextColor3 = t.Text
                box.TextColor3 = t.Text
                box.BackgroundColor3 = inputColor()
                swatchStroke.Color = t.TextStroke
            end)

            return registerElement(element, configKey or text,
                function() return element.Value end,
                function(v) applyHex(v, true) end)
        end
    end

    -- --------------------------------------------------------
    -- Вкладки
    -- --------------------------------------------------------
    function window:AddTab(name)
        if window._meta[name] then return window._meta[name].tab end

        local tab = { Name = name, Window = window }

        local btn = Instance.new("TextButton")
        btn.Name = name .. "_btn"
        btn.Size = UDim2.new(1, 0, 0, 32)
        btn.BackgroundColor3 = theme().AccentLight
        btn.BorderSizePixel = 0
        btn.Text = name
        btn.TextColor3 = theme().Text
        btn.Font = Enum.Font.GothamBold
        btn.TextSize = 12
        btn.AutoButtonColor = false
        btn.Parent = tabHolder
        corner(btn, 9)
        addTextStroke(btn, 1)

        local tabGrad = Instance.new("UIGradient")
        tabGrad.Rotation = 90
        tabGrad.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(205, 205, 205))
        tabGrad.Parent = btn

        local tabScale = Instance.new("UIScale")
        tabScale.Scale = 1
        tabScale.Parent = btn

        window._tabButtons[name] = btn

        local page = Instance.new("Frame")
        page.Name = name .. "_page"
        page.Size = UDim2.fromScale(1, 1)
        page.BackgroundTransparency = 1
        page.Visible = false
        page.Parent = pageHolder

        local pageTitle = Instance.new("TextLabel")
        pageTitle.Size = UDim2.new(1, 0, 0, 36)
        pageTitle.BackgroundTransparency = 1
        pageTitle.Text = name
        pageTitle.TextColor3 = theme().Accent
        pageTitle.Font = Enum.Font.FredokaOne
        pageTitle.TextSize = 22
        pageTitle.TextXAlignment = Enum.TextXAlignment.Left
        pageTitle.Parent = page

        local panel = Instance.new("ScrollingFrame")
        panel.Name = "_panel"
        panel.Size = UDim2.new(1, 0, 1, -46)
        panel.Position = UDim2.new(0, 0, 0, 44)
        panel.BackgroundColor3 = theme().Panel
        panel.BorderSizePixel = 0
        panel.ScrollBarThickness = 3
        panel.ScrollBarImageColor3 = theme().Accent
        panel.AutomaticCanvasSize = Enum.AutomaticSize.Y
        panel.CanvasSize = UDim2.new(0, 0, 0, 0)
        panel.ScrollingDirection = Enum.ScrollingDirection.Y
        panel.Parent = page
        corner(panel, 12)

        local padding = Instance.new("UIPadding")
        padding.PaddingTop = UDim.new(0, 8)
        padding.PaddingBottom = UDim.new(0, 8)
        padding.PaddingLeft = UDim.new(0, 6)
        padding.PaddingRight = UDim.new(0, 6)
        padding.Parent = panel

        local layout = Instance.new("UIListLayout")
        layout.Padding = UDim.new(0, 6)
        layout.SortOrder = Enum.SortOrder.LayoutOrder
        layout.Parent = panel

        local function syncCanvas()
            panel.CanvasSize = UDim2.new(0, 0, 0, layout.AbsoluteContentSize.Y + 16)
        end
        syncCanvas()
        layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(syncCanvas)

        window._meta[name] = { tab = tab, panel = panel, title = pageTitle }
        window._pages[name] = page
        table.insert(window.Tabs, tab)

        attachControls(tab, panel)

        addThemeHook(function(t)
            if window.Destroyed then return end
            pageTitle.TextColor3 = t.Accent
            panel.BackgroundColor3 = t.Panel
            panel.ScrollBarImageColor3 = t.Accent
        end)

        btn.MouseEnter:Connect(function()
            tween(btn, 0.12, { BackgroundColor3 = theme().Accent })
            tween(tabScale, 0.12, { Scale = 1.04 })
            playHover()
        end)
        btn.MouseLeave:Connect(function()
            local t = theme()
            local selected = (window._activeTab == name)
            tween(btn, 0.12, { BackgroundColor3 = selected and t.Accent or t.AccentLight })
            tween(tabScale, 0.12, { Scale = 1 })
        end)
        btn.MouseButton1Click:Connect(function()
            playClick()
            window:ShowTab(name)
        end)

        if not window._activeTab then
            window._activeTab = name
            window:ShowTab(name)
        end
        return tab
    end

    -- --------------------------------------------------------
    -- Встроенная вкладка конфигов
    -- --------------------------------------------------------
    function window:EnableConfigs()
        local cfgTab = window:AddTab("Configs")
        local cfgPanel = window._meta["Configs"].panel

        local statusLabel = cfgTab:AddLabel("Ready", 20)
        local nameInput = cfgTab:AddInput("Config name", "config name...", "default", nil, "__config_name")

        local libraryFrame

        local function refreshLibrary()
            if not libraryFrame then return end
            for _, child in ipairs(libraryFrame:GetChildren()) do
                if not child:IsA("UIListLayout") and not child:IsA("UIPadding") then
                    child:Destroy()
                end
            end
            local names = listConfigNames()
            if #names == 0 then
                local empty = Instance.new("TextLabel")
                empty.Size = UDim2.new(1, -8, 0, 24)
                empty.BackgroundTransparency = 1
                empty.Text = "No configs saved yet"
                empty.TextColor3 = theme().Text
                empty.Font = Enum.Font.Gotham
                empty.TextSize = 12
                empty.TextXAlignment = Enum.TextXAlignment.Left
                empty.Parent = libraryFrame
                return
            end
            for order, name in ipairs(names) do
                local btn = Instance.new("TextButton")
                btn.Size = UDim2.new(1, -8, 0, 26)
                btn.BackgroundColor3 = theme().AccentLight
                btn.BackgroundTransparency = 0.2
                btn.BorderSizePixel = 0
                btn.Text = "  " .. name
                btn.TextColor3 = theme().Text
                btn.Font = Enum.Font.GothamBold
                btn.TextSize = 12
                btn.TextXAlignment = Enum.TextXAlignment.Left
                btn.AutoButtonColor = false
                btn.LayoutOrder = order
                btn.Parent = libraryFrame
                corner(btn, 6)
                btn.MouseButton1Click:Connect(function()
                    playClick()
                    nameInput.Set(name)
                    statusLabel.SetText("Selected: " .. name .. " — use Load / Delete")
                end)
            end
        end

        cfgTab:AddButton("Save Config", function()
            local ok = pcall(function()
                ensureConfigFolder()
                if type(writefile) ~= "function" then error("writefile unavailable") end
                local data = {}
                for _, el in ipairs(window.Elements) do
                    if el.configKey and el.Get then data[el.configKey] = el.Get() end
                end
                writefile(configPath(nameInput.Value), HttpService:JSONEncode({
                    Theme = VavilonUI.CurrentTheme,
                    Values = data,
                }))
            end)
            if ok then
                statusLabel.SetText("Saved: " .. nameInput.Value)
                refreshLibrary()
            else
                statusLabel.SetText("Could not save (writefile unavailable?)")
            end
        end)

        cfgTab:AddButton("Load Config", function()
            local ok, result = pcall(function()
                if type(readfile) ~= "function" then error("readfile unavailable") end
                return HttpService:JSONDecode(readfile(configPath(nameInput.Value)))
            end)
            if ok and type(result) == "table" then
                if result.Theme and THEMES[result.Theme] then VavilonUI.SetTheme(result.Theme) end
                if type(result.Values) == "table" then
                    for _, el in ipairs(window.Elements) do
                        local v = result.Values[el.configKey]
                        if v ~= nil and el.Set then pcall(el.Set, v) end
                    end
                end
                statusLabel.SetText("Loaded: " .. nameInput.Value)
            else
                statusLabel.SetText("Could not load: " .. nameInput.Value)
            end
        end)

        cfgTab:AddButton("Delete Config", function()
            local ok = pcall(function()
                if type(delfile) ~= "function" then error("delfile unavailable") end
                delfile(configPath(nameInput.Value))
            end)
            if ok then
                statusLabel.SetText("Deleted: " .. nameInput.Value)
                refreshLibrary()
            else
                statusLabel.SetText("Could not delete: " .. nameInput.Value)
            end
        end)

        cfgTab:AddSection("Library")

        libraryFrame = Instance.new("Frame")
        libraryFrame.Size = UDim2.new(1, -16, 0, 150)
        libraryFrame.BackgroundColor3 = theme().Panel
        libraryFrame.BackgroundTransparency = 0.45
        libraryFrame.BorderSizePixel = 0
        libraryFrame.Parent = cfgPanel
        corner(libraryFrame, 8)

        local libPadding = Instance.new("UIPadding")
        libPadding.PaddingTop = UDim.new(0, 5)
        libPadding.PaddingBottom = UDim.new(0, 5)
        libPadding.PaddingLeft = UDim.new(0, 5)
        libPadding.PaddingRight = UDim.new(0, 5)
        libPadding.Parent = libraryFrame

        local libLayout = Instance.new("UIListLayout")
        libLayout.Padding = UDim.new(0, 4)
        libLayout.SortOrder = Enum.SortOrder.LayoutOrder
        libLayout.Parent = libraryFrame

        addThemeHook(function(t)
            if window.Destroyed then return end
            libraryFrame.BackgroundColor3 = t.Panel
        end)

        refreshLibrary()
        return cfgTab
    end

    -- стартовое появление
    windowScale.Scale = 0.85
    main.BackgroundTransparency = 1
    tween(main, 0.25, { BackgroundTransparency = 0 })
    tween(windowScale, 0.3, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)

    return window
end

-- ------------------------------------------------------------
-- Глобальная смена темы
-- ------------------------------------------------------------
function VavilonUI.SetTheme(name)
    local t = THEMES[name]
    if not t then return false end
    VavilonUI.CurrentTheme = name
    local resolved = theme()
    for _, hookFn in ipairs(themeHooks) do
        pcall(hookFn, resolved)
    end
    return true
end

function VavilonUI.SetSoundsEnabled(state)
    VavilonUI.SoundsEnabled = state and true or false
end

function VavilonUI:GetThemeList()
    local names = {}
    for name in pairs(THEMES) do table.insert(names, name) end
    table.sort(names)
    return names
end


-- =============================================================
--  ЧАСТЬ 2: ТВОИ НАСТРОЙКИ И ОКНО
--
--  Места для вставки СВОИХ функций помечены строкой:
--      >>> ВСТАВЬ СЮДА <<<
--  Просто найди такие метки (Ctrl+F) и впиши свой код.
-- =============================================================

local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

-- ------------------------------------------------------------
-- 1) ТВОИ НАСТРОЙКИ — добавляй сюда свои переменные
-- ------------------------------------------------------------
local rescanSkinsRef
local unloadRef

-- ------------------------------------------------------------
-- 2) СОЗДАНИЕ ОКНА
-- ------------------------------------------------------------
local win = VavilonUI.CreateWindow({
    Title = "Vavilon",
    ToggleKey = "RightShift",
})

-- ------------------------------------------------------------
-- 3) ВКЛАДКА MAIN — быстрые действия
-- ------------------------------------------------------------
local main = win:AddTab("Main")

main:AddSection("Quick Actions")

main:AddButton("Reapply Skins", function()
    local character = LocalPlayer.Character
    if character then
        for _, tool in ipairs(character:GetChildren()) do
            if tool:IsA("Tool") then
                tool:SetAttribute("_vavilonSkinSig", nil)
            end
        end
        if rescanSkinsRef then pcall(rescanSkinsRef) end
    end
end)

main:AddButton("Unload Vavilon", function()
    if unloadRef then
        pcall(unloadRef)
    else
        win:Destroy()
    end
end)

-- ------------------------------------------------------------
-- 5.5) ВКЛАДКА ATMOSPHERE — туман и время суток (клиент-сайд)
-- ------------------------------------------------------------
local Lighting = game:GetService("Lighting")
local atmTab = win:AddTab("Atmosphere")

local DAHOOD_FOG = {
    FogColor = Color3.fromRGB(194, 194, 194),
    FogStart = 0,
    FogEnd = 1000,
    Density = 0.3,
}

local currentFogColor = DAHOOD_FOG.FogColor
local function applyFog()
    Lighting.FogColor = currentFogColor
    Lighting.FogStart = DAHOOD_FOG.FogStart
    local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
    if atmosphere then atmosphere.Color = currentFogColor end
end

atmTab:AddSection("Fog")

atmTab:AddColor("Fog Color", "#C2C2C2", function(hex)
    currentFogColor = Color3.fromRGB(
        tonumber(hex:sub(2, 3), 16),
        tonumber(hex:sub(4, 5), 16),
        tonumber(hex:sub(6, 7), 16)
    )
    applyFog()
end)

atmTab:AddSlider("Fog Intensity", 0, 2000, 1, DAHOOD_FOG.FogEnd, function(v)
    Lighting.FogEnd = v
    Lighting.FogStart = math.round(v * 0.1)
end)

atmTab:AddButton("Reset Fog (default)", function()
    currentFogColor = DAHOOD_FOG.FogColor
    Lighting.FogStart = DAHOOD_FOG.FogStart
    Lighting.FogEnd = DAHOOD_FOG.FogEnd
    local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
    if atmosphere then
        atmosphere.Color = DAHOOD_FOG.FogColor
        atmosphere.Density = DAHOOD_FOG.Density
    end
end)

atmTab:AddSection("Time of Day")

local timeLock = false
local timeTarget = 12

local function applyTimeAttribute()
    pcall(function()
        if timeLock then
            Lighting:SetAttribute("DayTimeValue", timeTarget)
        else
            Lighting:SetAttribute("DayTimeValue", nil)
        end
    end)
end

atmTab:AddSlider("Time (hours)", 0, 24, 0.1, 12, function(v)
    timeTarget = v
    Lighting.ClockTime = v
    if timeLock then applyTimeAttribute() end
end)

atmTab:AddToggle("Lock Time", false, function(v)
    timeLock = v
    applyTimeAttribute()
end, "atm:timelock").OnSet = function(v)
    timeLock = v
    applyTimeAttribute()
end

RunService.Heartbeat:Connect(function()
    if timeLock and math.abs(Lighting.ClockTime - timeTarget) > 0.01 then
        Lighting.ClockTime = timeTarget
    end
end)

-- ------------------------------------------------------------
-- 5.6) ВКЛАДКА FPS — счётчик и лимит кадров (клиент-сайд)
-- ------------------------------------------------------------
local fpsTab = win:AddTab("FPS")

local fpsShow = true
local fpsUnlock = false
local fpsCap = 60
local frames, elapsed = 0, 0
local fpsLabel = fpsTab:AddLabel("FPS: --", 24)

fpsTab:AddToggle("Show FPS", true, function(v)
    fpsShow = v
    if not v then fpsLabel.SetText("") end
end)

fpsTab:AddToggle("Unlock FPS", false, function(v)
    fpsUnlock = v
    if setfpscap then
        setfpscap(v and fpsCap or 60)
    end
end)

fpsTab:AddSlider("FPS Cap", 1, 1000, 1, fpsCap, function(v)
    fpsCap = v
    if fpsUnlock and setfpscap then
        setfpscap(v)
    end
end)

RunService.RenderStepped:Connect(function(dt)
    if not fpsShow then return end
    frames = frames + 1
    elapsed = elapsed + dt
    if elapsed >= 0.5 then
        fpsLabel.SetText("FPS: " .. tostring(math.round(frames / elapsed)))
        frames = 0
        elapsed = 0
    end
end)

-- ------------------------------------------------------------
-- 5.7) ВКЛАДКА SKINS — скинчейнджер и кастомные звуки выстрелов.
--      ЧИСТАЯ КОСМЕТИКА: меняется только визуал и звук У ТЕБЯ
--      на клиенте. Никаких ремоутов не вызывается — сервер и
--      другие игроки этого не видят. Скины подгружаются из
--      ReplicatedStorage самой игры (SkinModules / SkinAssets).
-- ------------------------------------------------------------
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local skinModules = ReplicatedStorage:FindFirstChild("SkinModules")
local skinAssets = ReplicatedStorage:FindFirstChild("SkinAssets")
local knivesFolder = skinModules and skinModules:FindFirstChild("Knives")
local meshesFolder = skinModules and skinModules:FindFirstChild("Meshes")

local weaponSkinsModule
if skinModules then
    local moduleScript = skinModules:FindFirstChildOfClass("ModuleScript")
    if moduleScript then
        local ok, result = pcall(require, moduleScript:Clone())
        if ok then weaponSkinsModule = result end
    end
end

local KNIFE_SKINS = {
    "Default", "Golden", "Golden Age Tanto", "GPO-Knife", "GPO-Knife Prestige",
    "Heaven", "Love Kukri", "Purple Dagger", "Blue Dagger", "Green Dagger",
    "Red Dagger", "Portal", "Emerald Butterfly", "Boy", "Girl", "Dragon",
    "Void", "Wild West", "Iced Out", "Reptile", "Emerald", "Ribbon",
}

-- the real, full list comes from SkinModules/Knives
if knivesFolder then
    local dynamic = { "Default" }
    local seen = { ["Default"] = true }
    for _, child in ipairs(knivesFolder:GetChildren()) do
        if not seen[child.Name] then
            seen[child.Name] = true
            table.insert(dynamic, child.Name)
        end
    end
    if #dynamic > 1 then
        KNIFE_SKINS = dynamic
    end
end

local GUN_NAMES = {
    "Double-Barrel SG", "Revolver", "TacticalShotgun", "Shotgun",
    "SilencerAR", "Silencer", "Glock", "AR", "AK47", "SMG", "P90",
    "LMG", "DrumGun", "AUG", "Rifle", "Drum-Shotgun", "Deagle", "Flintlock",
}

local SHOOT_SOUND_PRESETS = {
    ["From game (skin sound)"] = "",
    ["Ping"] = "rbxasset://sounds/electronicpingshort.wav",
    ["Snap"] = "rbxasset://sounds/snap.mp3",
    ["Bass"] = "rbxasset://sounds/bass.mp3",
    ["Swoosh"] = "rbxasset://sounds/swoosh.wav",
    ["Splash"] = "rbxasset://sounds/impact_water.mp3",
    ["Uuhhh"] = "rbxasset://sounds/uuhhh.mp3",
    ["Bubble Pop"] = "132948338000932",
    ["Bubble"] = "7322736504",
    ["Cartoon Pop"] = "2375539277",
    ["Custom ID"] = "",
}

local HIT_SOUND_PRESETS = {
    ["Bubble Pop Hitsound"] = "119697580657161",
    ["Cartoon Pop"] = "2375539277",
    ["Ping"] = "rbxasset://sounds/electronicpingshort.wav",
    ["Snap"] = "rbxasset://sounds/snap.mp3",
    ["Splash"] = "rbxasset://sounds/impact_water.mp3",
    ["Swoosh"] = "rbxasset://sounds/swoosh.wav",
    ["Custom ID"] = "",
}

local KNIFE_ANIMS = {
    ["goldenagetanto"] = { Anim = "rbxassetid://13473404819", Sound = "rbxassetid://5917819099" },
    ["gpo-knife"] = { Anim = "rbxassetid://14014278925", Sound = "rbxassetid://4604390759" },
    ["gpo-knifeprestige"] = { Anim = "rbxassetid://14014278925", Sound = "rbxassetid://4604390759" },
    ["heaven"] = { Anim = "rbxassetid://14500266726", Sound = "rbxassetid://14489860007" },
    ["purpledagger"] = { Anim = "rbxassetid://17824999722", Sound = "rbxassetid://17822743153" },
    ["bluedagger"] = { Anim = "rbxassetid://17824995184", Sound = "rbxassetid://17822737046" },
    ["greendagger"] = { Anim = "rbxassetid://17825004320", Sound = "rbxassetid://17822741762" },
    ["reddagger"] = { Anim = "rbxassetid://17825008844", Sound = "rbxassetid://17822952417" },
}

local KNIFE_OFFSETS = {
    ["goldenagetanto"] = CFrame.new(0, -0.2, -1.2) * CFrame.Angles(math.rad(90), math.rad(263.7), math.rad(180)),
    ["gpo-knife"] = CFrame.new(0, -0.32, -1.07) * CFrame.Angles(math.rad(90), math.rad(-97.4), math.rad(90)),
    ["gpo-knifeprestige"] = CFrame.new(0, -0.32, -1.07) * CFrame.Angles(math.rad(90), math.rad(-97.4), math.rad(90)),
    ["heaven"] = CFrame.new(-0.02, -0.82, 0.2) * CFrame.Angles(math.rad(64.42), math.rad(3.79), math.rad(0)),
    ["lovekukri"] = CFrame.new(-0.14, 0.14, -1.62) * CFrame.Angles(math.rad(-90), math.rad(180), math.rad(-4.97)),
    ["purpledagger"] = CFrame.new(-0.13, -0.24, -1.8) * CFrame.Angles(math.rad(89.05), math.rad(96.63), math.rad(180)),
    ["bluedagger"] = CFrame.new(-0.13, -0.24, -1.8) * CFrame.Angles(math.rad(89.05), math.rad(96.63), math.rad(180)),
    ["greendagger"] = CFrame.new(-0.13, -0.24, -1.07) * CFrame.Angles(math.rad(89.05), math.rad(96.63), math.rad(180)),
    ["reddagger"] = CFrame.new(-0.13, -0.24, -1.07) * CFrame.Angles(math.rad(89.05), math.rad(96.63), math.rad(180)),
}

local KNIFE_FINE_OFFSETS = {}
local SKIN_REFERENCE_CFRAMES = {}

-- Game-native hand joint, verified against an in-game native skin (Kingpin):
-- Motor6D Handle.R with P0 = RightHand, C0 = (0, 0, -0.042) rotated -90 deg
-- about X, C1 = identity. Cross-checked: Handle = Hand * RightGripC0 * C1grip^-1
-- and Handle.R = Handle * (0.771, 0.265, 0.028) * GripRot reproduce this exact
-- C0. Skin models in SkinModules/Knives are authored for this frame (blade
-- along +Y = hand forward), so the clone must be anchored here.
local GAME_HAND_JOINT_C0 = CFrame.new(-0.000366, -0.002258, -0.041735)
    * CFrame.Angles(math.rad(-89.8392), 0, 0)
local function ensureCloneAnimator(container)
    if not container then return nil end
    local existing = container:FindFirstChildWhichIsA("Animator", true)
    if existing then return existing end
    local host = container:IsA("Model") and container or (container.Parent and container.Parent:IsA("Model") and container.Parent)
    if not host then return nil end
    local ok, controller = pcall(function()
        local c = Instance.new("AnimationController")
        c.Parent = host
        local a = Instance.new("Animator")
        a.Parent = c
        return a
    end)
    if ok then return controller end
    return nil
end

local ELECTRIC_OFFSET = CFrame.new(-0.00207519531, 0.0318723917, 0.0401077271, 0, 0, -1, 0, 1, 0, 1, 0, 0)
local GUN_OFFSETS = {
    ["[silencer]:electric"] = ELECTRIC_OFFSET,
    ["[glock]:electric"] = ELECTRIC_OFFSET,
}

local SkinState = {
    Enabled = true,
    PlayAnims = true,
    AutoFixPlacement = true,
    KnifePlacement = "Smart Auto (Grip + Module)",
    StorageExtras = "Auto",
    Selection = {},
    CustomSoundEnabled = false,
    CustomSoundId = "",
    CustomPreset = "From game (skin sound)",
    HitSoundEnabled = false,
    HitPreset = "Bubble Pop Hitsound",
    HitCustomId = "",
}

local toolState = {}
local toolConnections = {}

local skinStatusLabel
local function setStatus(text)
    if skinStatusLabel then skinStatusLabel.SetText(text) end
end

local function norm(s)
    return (tostring(s):lower():gsub(" ", ""))
end

-- per-skin grip corrections tuned by the user in the Skins tab
local USER_KNIFE_OFFSETS = {}

local DEFAULT_STANDARD_KNIFE_OFFSET = CFrame.new(0, -0.1, -0.85) * CFrame.Angles(math.rad(-90), 0, 0)

local function userKnifeOffset(skinNorm)
    local e = USER_KNIFE_OFFSETS[skinNorm]
    if not e then return CFrame.new() end
    return CFrame.new(e[1] or 0, e[2] or 0, e[3] or 0)
        * CFrame.Angles(math.rad(e[4] or 0), math.rad(e[5] or 0), math.rad(e[6] or 0))
end

local function saveKnifeGrips()
    pcall(function()
        if type(writefile) ~= "function" then return end
        ensureConfigFolder()
        local data = {}
        for k, e in pairs(USER_KNIFE_OFFSETS) do
            data[k] = { e[1] or 0, e[2] or 0, e[3] or 0, e[4] or 0, e[5] or 0, e[6] or 0 }
        end
        writefile(VavilonUI.ConfigFolder .. "/knife_grips.json", HttpService:JSONEncode(data))
    end)
end

local function loadKnifeGrips()
    pcall(function()
        if type(readfile) ~= "function" or type(isfile) ~= "function" then return end
        local path = VavilonUI.ConfigFolder .. "/knife_grips.json"
        if not isfile(path) then return end
        local data = HttpService:JSONDecode(readfile(path))
        if type(data) ~= "table" then return end
        for k, v in pairs(data) do
            if type(v) == "table" and #v >= 6 then
                USER_KNIFE_OFFSETS[k] = {
                    tonumber(v[1]) or 0, tonumber(v[2]) or 0, tonumber(v[3]) or 0,
                    tonumber(v[4]) or 0, tonumber(v[5]) or 0, tonumber(v[6]) or 0,
                }
            end
        end
    end)
end
loadKnifeGrips()

local function toSoundId(value)
    value = tostring(value)
    if value:find("rbxasset", 1, true) then return value end
    return "rbxassetid://" .. value
end

local function collectShootSounds(tool)
    local list, fallback = {}, nil
    for _, d in ipairs(tool:GetDescendants()) do
        if d:IsA("Sound") then
            local dn = norm(d.Name)
            if dn:find("shoot", 1, true) or dn:find("shot", 1, true) or dn:find("fire", 1, true) then
                table.insert(list, d)
            end
            fallback = fallback or d
        end
    end
    if #list == 0 and fallback then
        table.insert(list, fallback)
    end
    return list
end

local function findShootSound(tool)
    local list = collectShootSounds(tool)
    return list[1]
end

local function findDefaultPart(tool)
    local d = tool:FindFirstChild("Default")
    if d and d:IsA("BasePart") then return d end
    if d then
        for _, p in ipairs(d:GetDescendants()) do
            if p:IsA("BasePart") then return p end
        end
    end
    for _, p in ipairs(tool:GetChildren()) do
        if p:IsA("BasePart") and p.Name ~= "Handle.R" and p:GetAttribute("_skinclone") ~= true then
            return p
        end
    end
    return nil
end

local function hideToolParts(tool, keep)
    local saved = {}
    for _, p in ipairs(tool:GetDescendants()) do
        if p:IsA("BasePart") then
            local skip = p.Name == "Handle.R"
                or (p.Parent == tool and p.Name == "Handle")
                or p.Name == "Muzzle" or p.Name == "Aim"
                or p:GetAttribute("_skinclone") == true
            if keep and (p == keep or p:IsDescendantOf(keep)) then
                skip = true
            end
            if not skip then
                saved[p] = { T = p.Transparency, L = p.LocalTransparencyModifier }
                p.Transparency = 1
                p.LocalTransparencyModifier = 1
            end
        end
    end
    return saved
end

local function restoreParts(hidden)
    for p, saved in pairs(hidden) do
        if p and p.Parent then
            p.Transparency = saved.T
            p.LocalTransparencyModifier = saved.L
        end
    end
end

local function clearTool(tool)
    local st = toolState[tool]
    if st then
        if st.track then
            pcall(function() st.track:Stop() end)
            pcall(function() st.track:Destroy() end)
            st.track = nil
        end
        for _, w in ipairs(st.welds) do
            if w and w.Parent then w:Destroy() end
        end
        for _, s in ipairs(st.sounds) do
            if s and s.Parent then s:Destroy() end
        end
        for _, sc in ipairs(st.scripts or {}) do
            if sc and sc.Parent then sc:Destroy() end
        end
        for _, t in ipairs(st.tracks or {}) do
            pcall(function() t:Stop() end)
            pcall(function() t:Destroy() end)
        end
        for _, c in ipairs(st.clones) do
            if c and c.Parent then c:Destroy() end
        end
        if st.shootSound and st.shootSound.Parent and st.defaultShootId then
            st.shootSound.SoundId = st.defaultShootId
        end
        if st.hidden then restoreParts(st.hidden) end
        toolState[tool] = nil
    end
    for _, d in ipairs(tool:GetDescendants()) do
        if d:GetAttribute("_skinclone") == true or d.Name == "Handle.R" or d.Name == "_vavilonSkinScript" then
            d:Destroy()
        end
    end
end

local function getKnifeModel(skinName)
    if not knivesFolder then return nil end
    local model = knivesFolder:FindFirstChild(skinName)
    if model then return model end
    local n = norm(skinName)
    for _, child in ipairs(knivesFolder:GetChildren()) do
        if norm(child.Name) == n then return child end
    end
    return nil
end

local function findTemplatePart(source)
    if source:IsA("BasePart") then return source end
    for _, p in ipairs(source:GetDescendants()) do
        if p:IsA("MeshPart") then return p end
    end
    for _, p in ipairs(source:GetDescendants()) do
        if p:IsA("BasePart") then return p end
    end
    return nil
end

local function copyAppearance(source, target)
    if not source or not target then return false end
    if source:IsA("MeshPart") and target:IsA("MeshPart") then
        if source.TextureID ~= "" then target.TextureID = source.TextureID end
        target.Color = source.Color
        target.Material = source.Material
        return true
    end
    local targetMesh = target:FindFirstChildOfClass("SpecialMesh")
    if targetMesh and source:IsA("MeshPart") then
        if source.TextureID ~= "" then targetMesh.TextureId = source.TextureID end
        targetMesh.VertexColor = Vector3.new(source.Color.R, source.Color.G, source.Color.B)
        return true
    end
    local sourceMesh = source:IsA("SpecialMesh") and source or source:FindFirstChildWhichIsA("SpecialMesh", true)
    if targetMesh and sourceMesh then
        if sourceMesh.TextureId ~= "" then targetMesh.TextureId = sourceMesh.TextureId end
        targetMesh.VertexColor = sourceMesh.VertexColor
        return true
    end
    return false
end

local GENERIC_SKIN_ANIM = "rbxassetid://8254762807"

local function isMeshAnimName(dn)
    if dn:find("char", 1, true) then return false end
    return dn:find("knife", 1, true) ~= nil
end

local function findStorageAnim(skinName)
    if not skinAssets then return nil, nil end
    local storage = skinAssets:FindFirstChild("SkinScriptsStorage")
    if not storage then return nil, nil end
    local n = norm(skinName)
    for _, c in ipairs(storage:GetChildren()) do
        if c:IsA("Folder") and norm(c.Name) == n then
            local charId, holdId, equipId, attackId, meshId, fallback
            for _, d in ipairs(c:GetDescendants()) do
                if d:IsA("Animation") then
                    local dn = norm(d.Name)
                    if dn:find("char", 1, true) then
                        charId = charId or d.AnimationId
                    elseif dn:find("equip", 1, true) or dn:find("pull", 1, true)
                        or dn:find("load", 1, true) or dn:find("draw", 1, true) then
                        equipId = equipId or d.AnimationId
                    elseif dn:find("slash", 1, true) or dn:find("swing", 1, true)
                        or dn:find("charge", 1, true) or dn:find("attack", 1, true) then
                        attackId = attackId or d.AnimationId
                    elseif isMeshAnimName(dn) then
                        meshId = meshId or d.AnimationId
                        holdId = holdId or d.AnimationId
                    elseif dn:find("idle", 1, true) or dn:find("loop", 1, true) or dn:find("hold", 1, true) then
                        holdId = holdId or d.AnimationId
                    elseif not fallback then
                        fallback = d.AnimationId
                    end
                end
            end
            return charId or holdId or equipId or attackId or fallback, meshId, charId ~= nil or holdId ~= nil
        end
    end
    return nil, nil
end

local function findSkinAnim(skinName)
    if not skinAssets then return nil end
    local root = skinAssets:FindFirstChild("KnifeSkinAnimation")
    local ksaId = nil
    if root then
        local node = root:FindFirstChild(skinName)
        if not node then
            local n = norm(skinName)
            for _, c in ipairs(root:GetChildren()) do
                if norm(c.Name) == n then
                    node = c
                    break
                end
            end
        end
        if node then
            if node:IsA("Animation") then
                ksaId = node.AnimationId
            elseif node:IsA("StringValue") and node.Value ~= "" then
                ksaId = node.Value
            else
                for _, d in ipairs(node:GetDescendants()) do
                    if d:IsA("Animation") then
                        ksaId = d.AnimationId
                        break
                    end
                end
            end
        end
    end
    if ksaId and ksaId ~= GENERIC_SKIN_ANIM then return ksaId, false end
    local storageId, _meshId, storageLoop = findStorageAnim(skinName)
    if storageId then return storageId, storageLoop == true end
    return ksaId, false
end

local function runGameSkinScript(st, skinName, parent)
    if not skinAssets then return false end
    local root = skinAssets:FindFirstChild("SkinScripts")
    if not root then return false end
    local n = norm(skinName)
    local node = nil
    for _, c in ipairs(root:GetChildren()) do
        if norm(c.Name) == n then
            node = c
            break
        end
    end
    if not (node and node:IsA("BaseScript")) then return false end
    local willRun = false
    local ok = pcall(function()
        local copy = node:Clone()
        copy.Name = "_vavilonSkinScript"
        copy.Disabled = true
        copy.Parent = parent
        st.scripts[#st.scripts + 1] = copy
        local rc = nil
        pcall(function() rc = copy.RunContext end)
        willRun = copy:IsA("LocalScript") or rc == Enum.RunContext.Client
        task.defer(function()
            if copy.Parent then copy.Disabled = false end
        end)
    end)
    if ok and willRun then
        print("[Vavilon Skins] game skin script started: " .. tostring(skinName))
    end
    return ok and willRun
end

local GUN_STORAGE_TOKENS = {
    ["double-barrelsg"] = { "db", "doublebarrel" },
    ["shotgun"] = { "db", "shotgun", "doublebarrel" },
    ["drum-shotgun"] = { "drum", "shotgun" },
    ["drumgun"] = { "drum" },
    ["flamethrower"] = { "ft", "flame" },
    ["revolver"] = { "rev", "revolver" },
    ["tacticalshotgun"] = { "tact", "tactical" },
    ["rpg"] = { "rpg", "rocket", "launcher" },
}

local function storageModelAllowed(modelName, toolName, skinName)
    local mode = SkinState.StorageExtras or "Auto"
    if mode ~= "Auto" then return true end
    local t = norm(toolName or "")
    local m = norm(modelName)
    if t:find("knife", 1, true) then
        if m:find("knife", 1, true) or m:find("karambit", 1, true) or m:find("rig", 1, true) then
            return true
        end
        if skinName and m == norm(skinName) then
            return true
        end
        return false
    end
    local tokens = GUN_STORAGE_TOKENS[t]
    if not tokens then return true end
    for _, tok in ipairs(tokens) do
        if m:find(tok, 1, true) then return true end
    end
    return false
end

local function applyStorageExtras(st, skinName, attachPart, toolName)
    if not skinAssets or not attachPart then return end
    local storage = skinAssets:FindFirstChild("SkinScriptsStorage")
    if not storage then return end

    local n = norm(skinName)
    local folder
    for _, c in ipairs(storage:GetChildren()) do
        if c:IsA("Folder") and norm(c.Name) == n then
            folder = c
            break
        end
    end
    if not folder then return end

    local basePart = attachPart
    if basePart:IsA("Model") then
        basePart = basePart.PrimaryPart or basePart:FindFirstChildWhichIsA("BasePart", true)
    end
    if not (basePart and basePart:IsA("BasePart")) then return end

    local baseCF = basePart.CFrame
    local allowed = {}
    for _, model in ipairs(folder:GetChildren()) do
        if model:IsA("Model") and storageModelAllowed(model.Name, toolName, skinName) then
            table.insert(allowed, model)
        end
    end

    if #allowed > 1 then
        local wantRGB = n:find("rgb", 1, true) ~= nil
        local pref = {}
        for _, model in ipairs(allowed) do
            local isRGB = norm(model.Name):find("rgb", 1, true) ~= nil
            if isRGB == wantRGB then table.insert(pref, model) end
        end
        if #pref > 0 then allowed = pref end
    end

    local mainNames, mainSizes = {}, {}
    if attachPart:IsA("BasePart") then
        mainNames[norm(attachPart.Name)] = true
        local s = attachPart.Size
        mainSizes[string.format("%.3f,%.3f,%.3f", s.X, s.Y, s.Z)] = true
    end
    for _, p in ipairs(attachPart:GetDescendants()) do
        if p:IsA("BasePart") then
            mainNames[norm(p.Name)] = true
            local s = p.Size
            mainSizes[string.format("%.3f,%.3f,%.3f", s.X, s.Y, s.Z)] = true
        end
    end

    for _, model in ipairs(allowed) do
        pcall(function()
            local copy = model:Clone()
            copy.Name = "_skinclone"
            copy:SetAttribute("_skinclone", true)

            local rootPart = copy:FindFirstChild("RootPart", true)
            if not (rootPart and rootPart:IsA("BasePart")) then
                rootPart = copy.PrimaryPart or copy:FindFirstChildWhichIsA("BasePart", true)
            end
            if not rootPart then
                copy:Destroy()
                return
            end

            local hasMotorRig = false
            for _, d in ipairs(copy:GetDescendants()) do
                if d:IsA("Motor6D") then
                    hasMotorRig = true
                    break
                end
            end

            copy:PivotTo(baseCF)
            if hasMotorRig then
                -- Rigged knife skins must keep their Motor6D joints. Welding every
                -- animated mesh to the static skin part locks the rig and breaks its animation.
                if attachPart:IsA("BasePart") then
                    attachPart.Transparency = 1
                end

                if copy:IsA("Model") then
                    pcall(function() copy.PrimaryPart = rootPart end)
                end

                for _, d in ipairs(copy:GetDescendants()) do
                    if d:IsA("BasePart") then
                        d.CanCollide = false
                        d.CanQuery = false
                        d.CanTouch = false
                        d.Massless = true
                        d.Anchored = false
                    elseif d:IsA("Motor6D") and (not d.Part0 or not d.Part1) then
                        -- Storage templates ship unconnected joints (Part0/Part1 nil);
                        -- without a weld the loose part falls out of the rig.
                        local loose = d.Part0 or d.Part1
                        if loose and loose:IsA("BasePart") and loose ~= rootPart then
                            local lw = Instance.new("Weld")
                            lw.Part0 = rootPart
                            lw.Part1 = loose
                            lw.C0 = d.C0
                            lw.C1 = d.C1
                            lw.Parent = loose
                            table.insert(st.welds, lw)
                        end
                        d:Destroy()
                    elseif d:IsA("BaseScript") then
                        d.Disabled = true
                    end
                end

                -- Attach only the rig root; internal Motor6D joints remain free to animate.
                local w = Instance.new("Weld")
                w.Name = "_skinclone_RootWeld"
                w.Part0 = basePart
                w.Part1 = rootPart
                w.C0 = baseCF:ToObjectSpace(rootPart.CFrame)
                w.C1 = CFrame.new()
                w.Parent = rootPart
                table.insert(st.welds, w)

                copy.Parent = basePart.Parent or workspace
                table.insert(st.clones, copy)
            else
                -- Non-rigged extras retain the original rigid attachment behavior.
                for _, d in ipairs(copy:GetDescendants()) do
                    if d:IsA("BasePart") then
                        local s = d.Size
                        if mainNames[norm(d.Name)] or mainSizes[string.format("%.3f,%.3f,%.3f", s.X, s.Y, s.Z)] then
                            d:Destroy()
                        end
                    end
                end
                if not copy:FindFirstChildWhichIsA("BasePart", true) then
                    copy:Destroy()
                    return
                end
                for _, d in ipairs(copy:GetDescendants()) do
                    if d:IsA("BasePart") then
                        d.CanCollide = false
                        d.CanQuery = false
                        d.CanTouch = false
                        d.Massless = true
                        d.Anchored = false
                        local w = Instance.new("Weld")
                        w.Part0 = d
                        w.Part1 = basePart
                        w.C0 = CFrame.new()
                        w.C1 = baseCF:ToObjectSpace(d.CFrame)
                        w.Name = "_skinclone"
                        w.Parent = d
                        table.insert(st.welds, w)
                    elseif d:IsA("BaseScript") then
                        d.Disabled = true
                    end
                end
                copy.Parent = basePart.Parent or workspace
                table.insert(st.clones, copy)
            end

            if SkinState.PlayAnims then
                local anims = {}
                for _, a in ipairs(folder:GetDescendants()) do
                    if a:IsA("Animation") and norm(a.Name):find(norm(model.Name), 1, true) then
                        table.insert(anims, a)
                    end
                end
                local an = ensureCloneAnimator(copy)
                if an then
                    for _, a in ipairs(anims) do
                        pcall(function()
                            local t = an:LoadAnimation(a)
                            t.Looped = true
                            t:Play()
                            table.insert(st.tracks, t)
                        end)
                    end
                end
            end
        end)
    end
end

local function playSfxCopy(st, template)
    if not template or not template.SoundId or template.SoundId == "" then return end
    local copy = Instance.new("Sound")
    copy.SoundId = tostring(template.SoundId)
    copy.Volume = tonumber(template.Volume) or 1
    copy.PlaybackSpeed = tonumber(template.PlaybackSpeed) or 1
    copy.TimePosition = 0
    copy.Parent = SoundService
    table.insert(st.sounds, copy)

    local played = false
    local function playOnce()
        if played or not copy.Parent then return end
        played = true
        copy.TimePosition = 0
        copy:Play()
    end

    -- Load before playback; the old code started the sound, preloaded it, and
    -- replayed it if loading had stopped it, creating an audible late/repeated cue.
    task.spawn(function()
        local ok = pcall(function() ContentProvider:PreloadAsync({ copy }) end)
        if copy.Parent then
            playOnce()
        end
    end)
    copy.Ended:Connect(function()
        if copy.Parent then copy:Destroy() end
    end)
    task.delay(12, function()
        if copy.Parent then copy:Destroy() end
    end)
end

local function playStorageSounds(st, skinNorm)
    -- Equip only sounds explicitly named for equip/pullout. Playing every sound
    -- in a storage folder caused attack/loop SFX to fire together on equip.
    if not SkinState.PlayAnims or not skinAssets or not st then return end
    local storage = skinAssets:FindFirstChild("SkinScriptsStorage")
    if not storage then return end
    local folder
    for _, child in ipairs(storage:GetChildren()) do
        if child:IsA("Folder") and norm(child.Name) == skinNorm then
            folder = child
            break
        end
    end
    if not folder then return end

    st.sfxAt = st.sfxAt or {}
    local now = os.clock()
    for _, sound in ipairs(folder:GetDescendants()) do
        if sound:IsA("Sound") and sound.SoundId ~= "" then
            local name = norm(sound.Name)
            local isEquip = name:find("equip", 1, true)
                or name:find("pull", 1, true) or name == "on"
            if isEquip then
                local key = "id:" .. sound.SoundId
                if not (st.sfxAt[key] and now - st.sfxAt[key] < 0.5) then
                    st.sfxAt[key] = now
                    pcall(playSfxCopy, st, sound)
                end
            end
        end
    end
end

local function playSkinScriptSfx(st, skinName, kind)
    if not SkinState.PlayAnims then return end
    if not skinAssets or not st then return end
    local wantEquip = norm(kind or "equip") == "equip"
    local function matchSfx(name)
        local n = norm(name)
        if wantEquip then
            return n:find("equip", 1, true) ~= nil or n:find("pull", 1, true) ~= nil or n == "on"
        end
        return n:find("attack", 1, true) ~= nil or n:find("slash", 1, true) ~= nil
            or n:find("swing", 1, true) ~= nil or n:find("atk", 1, true) ~= nil
            or n:find("hit", 1, true) ~= nil
    end
    local found = {}
    local root = skinAssets:FindFirstChild("SkinScripts")
    if root then
        local n = norm(skinName)
        for _, c in ipairs(root:GetChildren()) do
            if norm(c.Name) == n then
                for _, s in ipairs(c:GetDescendants()) do
                    if s:IsA("Sound") and s.SoundId ~= "" and matchSfx(s.Name) then
                        table.insert(found, s)
                    end
                end
                break
            end
        end
    end
    if #found == 0 and knivesFolder then
        local n = norm(skinName)
        for _, c in ipairs(knivesFolder:GetChildren()) do
            if norm(c.Name) == n then
                for _, s in ipairs(c:GetDescendants()) do
                    if s:IsA("Sound") and s.SoundId ~= "" and matchSfx(s.Name) then
                        table.insert(found, s)
                    end
                end
                break
            end
        end
    end
    if #found == 0 then return end
    local groups = {}
    for _, s in ipairs(found) do
        local base = norm(s.Name):gsub("%d+$", "")
        groups[base] = groups[base] or {}
        table.insert(groups[base], s)
    end
    local picks = {}
    for _, list in pairs(groups) do
        picks[#picks + 1] = list[math.random(#list)]
    end
    st.sfxAt = st.sfxAt or {}
    local now = os.clock()
    for _, s in ipairs(picks) do
        local skey = "id:" .. s.SoundId
        if not (st.sfxAt[skey] and now - st.sfxAt[skey] < 0.5) then
            st.sfxAt[skey] = now
            pcall(playSfxCopy, st, s)
        end
    end
end

local function playCloneMeshAnim(st, skinNorm)
    if not SkinState.PlayAnims then return end
    if not skinAssets or not st then return end
    if st.meshTrack and st.meshTrack.IsPlaying then return end
    local storage = skinAssets:FindFirstChild("SkinScriptsStorage")
    if not storage then return end
    local folder = nil
    for _, c in ipairs(storage:GetChildren()) do
        if c:IsA("Folder") and norm(c.Name) == skinNorm then
            folder = c
            break
        end
    end
    if not folder then return end
    local MESH_ANIM_TOKENS = { "knifeidle", "idle", "knifeloop", "loop", "knife", "animation" }
    local MESH_ANIM_SKIP = {
        "char", "gun", "rev", "rpg", "shotgun", "reload", "drum", "flame",
        "equip", "load", "draw", "slash", "swing", "charge", "attack",
    }
    local meshId, meshRank = nil, math.huge
    for _, d in ipairs(folder:GetDescendants()) do
        if d:IsA("Animation") and d.AnimationId ~= "" then
            local dn = norm(d.Name)
            local skipped = false
            for _, tok in ipairs(MESH_ANIM_SKIP) do
                if dn:find(tok, 1, true) then
                    skipped = true
                    break
                end
            end
            if not skipped then
                for i, tok in ipairs(MESH_ANIM_TOKENS) do
                    if dn:find(tok, 1, true) and i < meshRank then
                        meshId, meshRank = d.AnimationId, i
                        break
                    end
                end
            end
        end
    end
    if not meshId then return end
    if st.meshTrack then
        pcall(function() st.meshTrack:Stop(0.2) end)
        st.meshTrack = nil
    end
    local animator = nil
    for _, clone in ipairs(st.clones or {}) do
        animator = ensureCloneAnimator(clone)
        if animator then break end
    end
    if not animator then return end
    local ok, track = pcall(function()
        local anim = Instance.new("Animation")
        anim.AnimationId = meshId
        local t = animator:LoadAnimation(anim)
        anim:Destroy()
        return t
    end)
    if ok and track then
        track.Looped = true
        track:Play()
        st.meshTrack = track
        table.insert(st.tracks, track)
        track.Ended:Once(function()
            if st.meshTrack == track then st.meshTrack = nil end
            track:Destroy()
        end)
    end
end

local function playSkinAnimAndSound(st, skinNorm, humanoid)
    if not SkinState.PlayAnims then return end
    playStorageSounds(st, skinNorm)
    pcall(playSkinScriptSfx, st, skinNorm, "equip")
    pcall(playCloneMeshAnim, st, skinNorm)
    local data = KNIFE_ANIMS[skinNorm]
    if not data then
        local animId, loop = findSkinAnim(skinNorm)
        if animId then data = { Anim = animId, Loop = loop == true } end
    end
    if not data or not humanoid then return end
    local animator = humanoid:FindFirstChildOfClass("Animator")
    if not animator then
        animator = Instance.new("Animator")
        animator.Parent = humanoid
    end
    if data.Anim then
        if st.track then
            pcall(function() st.track:Stop() end)
            pcall(function() st.track:Destroy() end)
            st.track = nil
        end
        local ok, track = pcall(function()
            local anim = Instance.new("Animation")
            anim.AnimationId = data.Anim
            local t = animator:LoadAnimation(anim)
            anim:Destroy()
            return t
        end)
        if ok and track then
            track.Looped = data.Loop == true
            track.Priority = Enum.AnimationPriority.Action
            track:Play(0.05, 1, 1)
            st.track = track
            track.Ended:Once(function()
                if st.track == track then st.track = nil end
                track:Destroy()
            end)
        end
    end
    if data.Sound then
        st.sfxAt = st.sfxAt or {}
        local now = os.clock()
        local skey = "id:" .. tostring(data.Sound)
        if not (st.sfxAt[skey] and now - st.sfxAt[skey] < 0.5) then
            st.sfxAt[skey] = now
            pcall(playSfxCopy, st, { SoundId = tostring(data.Sound), Volume = 1, PlaybackSpeed = 1 })
        end
    end
end

local NATIVE_BLADE_SLOT = CFrame.new(0, 1.160194, -0.220013)
    * CFrame.Angles(0, math.rad(180), 0)

local function weldSkinToAnchor(st, clone, anchor, offset, useNativeSlot)
    offset = offset or CFrame.new()
    local parts = {}
    if clone:IsA("BasePart") then
        table.insert(parts, clone)
    end
    for _, d in ipairs(clone:GetDescendants()) do
        if d:IsA("BasePart") then
            table.insert(parts, d)
        elseif d:IsA("BaseScript") then
            d.Disabled = true
        end
    end
    if #parts == 0 then return false end

    local byName = {}
    for _, p in ipairs(parts) do
        local n = norm(p.Name)
        byName[n] = byName[n] or p
        p.CanCollide = false
        p.CanQuery = false
        p.CanTouch = false
        p.Massless = true
        p.Anchored = false
    end

    local function partVolume(p)
        local s = p.Size
        return s.X * s.Y * s.Z
    end

    local mount = byName["handle.r"]
    if not mount then
        for _, p in ipairs(parts) do
            if norm(p.Name) == "rootpart" and p.Transparency < 1 then
                mount = p
                break
            end
        end
    end
    if not mount and clone:IsA("BasePart") then
        mount = clone
    end
    if not mount and clone:IsA("Model") and clone.PrimaryPart and clone.PrimaryPart.Transparency < 1 then
        mount = clone.PrimaryPart
    end
    if not mount then
        local vol = nil
        for _, p in ipairs(parts) do
            if p.Transparency < 1 then
                local v = partVolume(p)
                if not vol or v > vol then
                    vol = v
                    mount = p
                end
            end
        end
    end
    if not mount then mount = parts[1] end

    local blade = nil
    local bladeCands = {}
    for _, p in ipairs(parts) do
        if norm(p.Name) == "blade" then table.insert(bladeCands, p) end
    end
    for _, p in ipairs(bladeCands) do
        if p.Transparency < 1 then blade = p break end
    end
    blade = blade or bladeCands[1]
    if not blade and mount.Transparency < 1 then
        blade = mount
    end
    if not blade then
        local vol = nil
        for _, p in ipairs(parts) do
            if p.Transparency < 1 then
                local v = partVolume(p)
                if not vol or v > vol then
                    vol = v
                    blade = p
                end
            end
        end
    end
    blade = blade or mount

    local comp = {}
    local function find(x)
        while comp[x] ~= x do
            comp[x] = comp[comp[x]]
            x = comp[x]
        end
        return x
    end
    for _, p in ipairs(parts) do comp[p] = p end
    for _, d in ipairs(clone:GetDescendants()) do
        if d:IsA("JointInstance") or d:IsA("WeldConstraint") then
            if d.Part0 and d.Part1 and comp[d.Part0] and comp[d.Part1] then
                local ra, rb = find(d.Part0), find(d.Part1)
                if ra ~= rb then comp[ra] = rb end
            end
        end
    end
    local mountRoot = find(mount)
    local weldedComp = {}
    for _, p in ipairs(parts) do
        local r = find(p)
        if r ~= mountRoot and not weldedComp[r] then
            weldedComp[r] = true
            local w = Instance.new("Weld")
            w.Name = "_skinclone_Link"
            w.Part0 = mount
            w.Part1 = p
            w.C0 = mount.CFrame:ToObjectSpace(p.CFrame)
            w.C1 = CFrame.new()
            w.Parent = p
            table.insert(st.welds, w)
        end
    end

    local align
    if useNativeSlot == false then
        local primary = (clone:IsA("Model") and clone.PrimaryPart) or parts[1] or mount
        align = mount.CFrame:ToObjectSpace(primary.CFrame):Inverse()
    else
        align = NATIVE_BLADE_SLOT * bladeRelMount:Inverse()
    end
    local weld = Instance.new("Weld")
    weld.Name = "_skinclone_RootWeld"
    weld.Part0 = anchor
    weld.Part1 = mount
    weld.C0 = offset * align
    weld.C1 = CFrame.new()
    weld.Parent = mount
    table.insert(st.welds, weld)

    clone.Parent = anchor.Parent or workspace
    table.insert(st.clones, clone)
    return true
end
local function weldCloneToPart(st, clone, basePart)
    local function harden(p)
        p.CanCollide = false
        p.CanQuery = false
        p.CanTouch = false
        p.Massless = true
        p.Anchored = false
    end
    if clone:IsA("Model") or clone:IsA("Tool") then
        local rootPart = nil
        for _, d in ipairs(clone:GetDescendants()) do
            if d:IsA("BasePart") and norm(d.Name) == "rootpart" then
                rootPart = d
                break
            end
        end
        if not rootPart and clone:IsA("Model") then rootPart = clone.PrimaryPart end
        rootPart = rootPart or clone:FindFirstChild("Handle") or clone:FindFirstChildWhichIsA("BasePart", true)
        if not rootPart then return false end
        local hasMotorRig = false
        for _, d in ipairs(clone:GetDescendants()) do
            if d:IsA("Motor6D") then
                hasMotorRig = true
                break
            end
        end
        if clone:IsA("Model") then
            pcall(function() clone.PrimaryPart = rootPart end)
        end
        for _, p in ipairs(clone:GetDescendants()) do
            if p:IsA("BasePart") then
                harden(p)
            elseif p:IsA("BaseScript") then
                p.Disabled = true
            end
        end
        if hasMotorRig then
            -- Bind only the rig root so its internal Motor6D animation remains active.
            local relCF = basePart.CFrame:ToObjectSpace(rootPart.CFrame)
            local weld = Instance.new("Weld")
            weld.Name = "_skinclone_RootWeld"
            weld.Part0 = basePart
            weld.Part1 = rootPart
            weld.C0 = relCF
            weld.C1 = CFrame.new()
            weld.Parent = rootPart
            table.insert(st.welds, weld)
        else
            for _, p in ipairs(clone:GetDescendants()) do
                if p:IsA("BasePart") then
                    local weld = Instance.new("Weld")
                    weld.Part0 = basePart
                    weld.Part1 = p
                    weld.C0 = CFrame.new()
                    weld.C1 = p.CFrame:ToObjectSpace(basePart.CFrame)
                    weld.Parent = p
                    table.insert(st.welds, weld)
                end
            end
        end
        clone.Parent = basePart
        table.insert(st.clones, clone)
        return true
    elseif clone:IsA("BasePart") then
        harden(clone)
        local weld = Instance.new("Weld")
        weld.Part0 = basePart
        weld.Part1 = clone
        weld.C0 = CFrame.new()
        weld.C1 = clone.CFrame:ToObjectSpace(basePart.CFrame)
        weld.Parent = clone
        clone.Parent = basePart
        table.insert(st.welds, weld)
        table.insert(st.clones, clone)
        return true
    end
    return false
end

local function findSkinDataDeep(root, skinName)
    local variants = { [skinName] = true }
    variants[skinName:gsub("-", " ")] = true
    variants[skinName:gsub("-", "")] = true
    local function scan(tbl, depth)
        if depth > 3 or type(tbl) ~= "table" then return nil end
        for k, v in pairs(tbl) do
            if type(k) == "string" and variants[k] and type(v) == "table" then
                return v
            end
        end
        for _, v in pairs(tbl) do
            if type(v) == "table" then
                local found = scan(v, depth + 1)
                if found then return found end
            end
        end
        return nil
    end
    return scan(root, 1)
end

local function knifeSkinData(skinName)
    if not weaponSkinsModule then return nil end
    local entry = weaponSkinsModule["[Knife]"] or weaponSkinsModule["Knife"]
    if type(entry) ~= "table" then return nil end
    local data = entry[skinName]
        or entry[skinName:gsub("-", " ")]
        or entry[skinName:gsub("-", "")]
    if type(data) ~= "table" then
        data = findSkinDataDeep(weaponSkinsModule, skinName)
    end
    if type(data) ~= "table" then return nil end
    return data
end

local function folderRelRotation(source)
    local ok, rel = pcall(function()
        if not knivesFolder then return nil end
        local defMesh = knivesFolder:FindFirstChild("Default")
        if not (defMesh and defMesh:IsA("BasePart")) then return nil end
        local srcCF = source:IsA("BasePart") and source.CFrame or source:GetPivot()
        return defMesh.CFrame.Rotation:Inverse() * srcCF.Rotation
    end)
    if ok then return rel end
    return nil
end

local function assemblyAxisSizes(source)
    if not (source and source:IsA("BasePart")) then return nil end
    local srcCF = source.CFrame
    local mins = { math.huge, math.huge, math.huge }
    local maxs = { -math.huge, -math.huge, -math.huge }
    local signs = { { 1, 1, 1 }, { 1, 1, -1 }, { 1, -1, 1 }, { 1, -1, -1 }, { -1, 1, 1 }, { -1, 1, -1 }, { -1, -1, 1 }, { -1, -1, -1 } }
    local function grow(cf, size)
        local rx, ry, rz = size.X / 2, size.Y / 2, size.Z / 2
        for _, s in ipairs(signs) do
            local wp = cf * Vector3.new(s[1] * rx, s[2] * ry, s[3] * rz)
            local lp = srcCF:PointToObjectSpace(wp)
            local vals = { lp.X, lp.Y, lp.Z }
            for j = 1, 3 do
                if vals[j] < mins[j] then mins[j] = vals[j] end
                if vals[j] > maxs[j] then maxs[j] = vals[j] end
            end
        end
    end
    local count = 0
    local ok = pcall(function()
        grow(source.CFrame, source.Size)
        count = count + 1
        for _, d in ipairs(source:GetDescendants()) do
            if d:IsA("BasePart") then
                grow(d.CFrame, d.Size)
                count = count + 1
            end
        end
    end)
    if not ok or count == 0 then return nil end
    return Vector3.new(maxs[1] - mins[1], maxs[2] - mins[2], maxs[3] - mins[3])
end

local function axisAlignRotation(source, defaultPart)
    local ok, rot = pcall(function()
        if not (source:IsA("BasePart") and defaultPart:IsA("BasePart")) then return nil end
        local axes = { Vector3.new(1, 0, 0), Vector3.new(0, 1, 0), Vector3.new(0, 0, 1) }
        local function rank(size)
            local t = { { size.X, 1 }, { size.Y, 2 }, { size.Z, 3 } }
            table.sort(t, function(a, b)
                if a[1] ~= b[1] then return a[1] > b[1] end
                return a[2] < b[2]
            end)
            return { t[1][2], t[2][2], t[3][2] }
        end
        local srcSize = assemblyAxisSizes(source) or source.Size
        local defSize = assemblyAxisSizes(defaultPart) or defaultPart.Size
        local sr, dr = rank(srcSize), rank(defSize)
        local S = { axes[sr[1]], axes[sr[2]], axes[sr[3]] }
        local D = { axes[dr[1]], axes[dr[2]], axes[dr[3]] }
        local function det(c1, c2, c3)
            return c1:Dot(c2:Cross(c3))
        end
        if det(D[1], D[2], D[3]) * det(S[1], S[2], S[3]) < 0 then
            D[3] = -D[3]
        end
        local function comp(v, j)
            if j == 1 then return v.X end
            if j == 2 then return v.Y end
            return v.Z
        end
        local cols = {}
        for j = 1, 3 do
            cols[j] = comp(S[1], j) * D[1] + comp(S[2], j) * D[2] + comp(S[3], j) * D[3]
        end
        return CFrame.fromMatrix(Vector3.new(), cols[1], cols[2], cols[3])
    end)
    if ok then return rot end
    return nil
end

local function placeAssemblyRigid(clone, target)
    if clone:IsA("Model") then
        clone:PivotTo(target)
        return
    end
    if not clone:IsA("BasePart") then return end
    local offs = {}
    for _, d in ipairs(clone:GetDescendants()) do
        if d:IsA("BasePart") and d ~= clone then
            offs[d] = clone.CFrame:ToObjectSpace(d.CFrame)
        end
    end
    clone.CFrame = target
    for d, off in pairs(offs) do
        d.CFrame = target * off
    end
end

local function startCloneTrace(st)
    st.trace = {}
    local function snap(tag)
        local cl = st.clones and st.clones[1]
        if not (cl and cl.Parent) then
            table.insert(st.trace, tag .. " no-clone")
            return
        end
        local cf = cl:IsA("BasePart") and cl.CFrame or cl:GetPivot()
        local tr = cl:IsA("BasePart") and (" transp=" .. tostring(cl.Transparency)) or ""
        local par = cl.Parent
        local bp = (par and par:IsA("BasePart")) and (" base=" .. tostring(par.CFrame.Position)) or ""
        table.insert(st.trace, tag .. " pos=" .. tostring(cf.Position) .. tr .. bp)
    end
    snap("apply")
    for _, dt in ipairs({ 0.1, 0.5, 1.5 }) do
        task.delay(dt, function()
            if st and st.clones then pcall(snap, "+" .. dt .. "s") end
        end)
    end
end

local function captureNativeSkinRef(tool, skinName)
    if not skinName or skinName == "Default" then return end
    local key = norm(skinName)
    if SKIN_REFERENCE_CFRAMES[key] then return end
    local defaultPart = tool:FindFirstChild("Default")
    if not (defaultPart and defaultPart:IsA("BasePart")) then return end
    local function rootOf(inst)
        while inst and inst.Parent ~= tool do
            inst = inst.Parent
        end
        return inst
    end
    local ref = nil
    for _, w in ipairs(tool:GetDescendants()) do
        if w:IsA("Weld") or w:IsA("WeldConstraint") then
            local p0, p1 = w.Part0, w.Part1
            if p0 and p1 then
                local other = nil
                if p0 == defaultPart then other = rootOf(p1) end
                if p1 == defaultPart then other = rootOf(p0) end
                if other and other ~= defaultPart and other.Name ~= "Handle"
                    and other:GetAttribute("_skinclone") ~= true then
                    ref = other
                    break
                end
            end
        end
    end
    if not ref then return end
    local ok, relC = pcall(function()
        local refCF = ref:IsA("BasePart") and ref.CFrame or ref:GetPivot()
        return defaultPart.CFrame:ToObjectSpace(refCF)
    end)
    if ok and relC then
        SKIN_REFERENCE_CFRAMES[key] = relC
        print("[Vavilon Skins] captured game skin reference: " .. tostring(skinName) .. " rel=" .. tostring(relC))
    end
end

local function findGripAttachment(inst)
    if not inst then return nil end
    for _, name in ipairs({ "RightGripAttachment", "GripAttachment", "HandleAttachment", "Grip" }) do
        local att = inst:FindFirstChild(name, true)
        if att and att:IsA("Attachment") then
            return att
        end
    end
    return nil
end

local function resolveSmartKnifeTarget(tool, source, defaultPart, skinData, fine, userOff)
    -- 1. If both source and tool expose a grip Attachment, align their world frames directly.
    local srcAtt = findGripAttachment(source)
    local dstAtt = findGripAttachment(tool)
    if srcAtt and dstAtt and dstAtt.Parent and dstAtt.Parent:IsA("BasePart") then
        local dstWorld = dstAtt.Parent.CFrame * dstAtt.CFrame
        local srcPart = srcAtt.Parent
        if srcPart and srcPart:IsA("BasePart") then
            local srcRootCF = source:IsA("BasePart") and source.CFrame or source:GetPivot()
            local attInRoot = srcRootCF:ToObjectSpace(srcPart.CFrame * srcAtt.CFrame)
            return dstWorld * attInRoot:Inverse() * fine * userOff
        end
    end

    -- 2. Use CFrame from weaponSkinsModule if provided by the game.
    if skinData and typeof(skinData.CFrame) == "CFrame" then
        return defaultPart.CFrame * skinData.CFrame * fine * userOff
    end

    -- 3. Align source Handle / Handle.R to tool Handle if present.
    local ourHandle = tool:FindFirstChild("Handle")
    local srcHandle = source:FindFirstChild("Handle", true) or source:FindFirstChild("Handle.R", true)
    if ourHandle and ourHandle:IsA("BasePart") and srcHandle and srcHandle:IsA("BasePart") then
        local srcRootCF = source:IsA("BasePart") and source.CFrame or source:GetPivot()
        local handleInRoot = srcRootCF:ToObjectSpace(srcHandle.CFrame)
        return ourHandle.CFrame * handleInRoot:Inverse() * fine * userOff
    end

    -- 4. Fallback: captured reference -> axis alignment -> folder rotation.
    local ref = SKIN_REFERENCE_CFRAMES[norm(source.Name)]
    local rel = ref or axisAlignRotation(source, defaultPart) or folderRelRotation(source) or CFrame.new()
    return defaultPart.CFrame * rel * fine * userOff
end

local SPECIAL_KNIFE_SKINS = {
    goldenagetanto = true, ["gpo-knife"] = true, ["gpo-knifeprestige"] = true,
    heaven = true, lovekukri = true, purpledagger = true, bluedagger = true,
    greendagger = true, reddagger = true,
}

local function weldLooseCloneParts(st, root)
    local parts = {}
    for _, d in ipairs(root:GetDescendants()) do
        if d:IsA("BasePart") then
            table.insert(parts, d)
        end
    end
    if #parts == 0 then return end
    local comp = { [root] = root }
    local function find(x)
        while comp[x] ~= x do
            comp[x] = comp[comp[x]]
            x = comp[x]
        end
        return x
    end
    for _, p in ipairs(parts) do comp[p] = p end
    for _, d in ipairs(root:GetDescendants()) do
        if d:IsA("JointInstance") or d:IsA("WeldConstraint") then
            if d.Part0 and d.Part1 and comp[d.Part0] and comp[d.Part1] then
                local ra, rb = find(d.Part0), find(d.Part1)
                if ra ~= rb then comp[ra] = rb end
            end
        end
    end
    local rootKey = find(root)
    for _, p in ipairs(parts) do
        p.CanCollide = false
        p.CanQuery = false
        p.CanTouch = false
        p.Massless = true
        p.Anchored = false
        local r = find(p)
        if r ~= rootKey then
            comp[r] = rootKey
            local w = Instance.new("Weld")
            w.Name = "_skinclone_Link"
            w.Part0 = root
            w.Part1 = p
            w.C0 = root.CFrame:ToObjectSpace(p.CFrame)
            w.C1 = CFrame.new()
            w.Parent = p
            table.insert(st.welds, w)
        end
    end
end

-- Per-skin mount frames for flat (non-special) knife skins, derived
-- from the actual SkinModules mesh geometry: blade long axis -> Default
-- tip direction (+X), blade wide axis -> up, assembly bbox center
-- aligned with the Default knife center. Skins missing here (private
-- meshes) fall back to the bbox heuristic below.
-- Per-skin mount frames for flat (non-special) knife skins, derived
-- from the actual SkinModules mesh geometry: blade long axis -> Default
-- tip direction (+X), blade wide axis -> up, assembly bbox center
-- aligned with the Default knife center. Skins missing here (private
-- meshes) fall back to the bbox heuristic below.
local FLAT_KNIFE_MOUNT_ROTATIONS = {
    arcane = CFrame.new(0, 0, 0, 0, 1, 0, 1, 0, 0, 0, 0, -1, 0, 0, 0), -- tip +1, long Y
    banana = CFrame.new(0, 0, 0, 0, 1, 0, 0, 0, 1, 1, 0, 0, -0.4247, 0, 0), -- tip +1, long Y
    banhammer = CFrame.new(0, 0, 0, 0, -1, 0, 0, 0, 1, -1, 0, 0, 0, 0, 0), -- tip -1, long Y
    batsharp = CFrame.new(0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0), -- tip +1, long X
    blackmarker = CFrame.new(0, 0, 0, 0, 1, 0, 0, 0, 1, 1, 0, 0, 0, 0, 0), -- tip +1, long Y
    bluemarker = CFrame.new(0, 0, 0, 0, 1, 0, 0, 0, 1, 1, 0, 0, 0, 0, 0), -- tip +1, long Y
    boxcutter = CFrame.new(0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0), -- tip +1, long X
    boy = CFrame.new(0, 0, 0, 0, 1, 0, 1, 0, 0, 0, 0, -1, 0, 0.0096, 0), -- tip +1, long Y
    brownmarker = CFrame.new(0, 0, 0, 0, 1, 0, 0, 0, 1, 1, 0, 0, 0, 0, 0), -- tip +1, long Y
    buster = CFrame.new(0, 0, 0, 0, -1, 0, 0, 0, 1, -1, 0, 0, 0, 0, 0), -- tip -1, long Y
    cartoon = CFrame.new(0, 0, 0, 0, -1, 0, 1, 0, 0, 0, 0, 1, -0.0551, 0, 0), -- tip -1, long Y
    cat = CFrame.new(0, 0, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0, 0, 0, 0), -- tip +1, long Z
    cyankarambit = CFrame.new(0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0), -- tip +1, long X
    default = CFrame.new(0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0), -- tip +1, long X
    dragon = CFrame.new(0, 0, 0, 0, 1, 0, 1, 0, 0, 0, 0, -1, 0, 0.0192, 0.0037), -- tip +1, long Y
    dualbayonets = CFrame.new(0, 0, 0, 0, 1, 0, 1, 0, 0, 0, 0, -1, -0.6143, 0, 0), -- tip +1, long Y
    duck = CFrame.new(0, 0, 0, 0, 1, 0, 1, 0, 0, 0, 0, -1, 0, 0, 0), -- tip +1, long Y
    emerald = CFrame.new(0, 0, 0, 0, 1, 0, 1, 0, 0, 0, 0, -1, 0, 0, 0), -- tip +1, long Y
    ["emerald-bayonet"] = CFrame.new(0, 0, 0, 0, 1, 0, 1, 0, 0, 0, 0, -1, 0.4596, -0.0317, 0.0013), -- tip +1, long Y
    etheral = CFrame.new(0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1, -0.5006, -0.0136, 0.0063), -- tip +1, long X
    galactic = CFrame.new(0, 0, 0, 0, 1, 0, 0, 0, 1, 1, 0, 0, 0, 0, 0), -- tip +1, long Y
    ["galactic-red"] = CFrame.new(0, 0, 0, 0, 1, 0, 0, 0, 1, 1, 0, 0, 0, 0, 0), -- tip +1, long Y
    girl = CFrame.new(0, 0, 0, 0, 1, 0, 1, 0, 0, 0, 0, -1, 0.1504, -0.1377, 0), -- tip +1, long Y
    golden = CFrame.new(0, 0, 0, 0, 1, 0, 0, 0, 1, 1, 0, 0, 0, 0, 0), -- tip +1, long Y
    gothic = CFrame.new(0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0), -- tip +1, long X
    gpoii = CFrame.new(0, 0, 0, 0, 1, 0, 1, 0, 0, 0, 0, -1, 0.0758, 0, 0), -- tip +1, long Y
    greenmarker = CFrame.new(0, 0, 0, 0, 1, 0, 0, 0, 1, 1, 0, 0, 0, 0, 0), -- tip +1, long Y
    grumpy = CFrame.new(0, 0, 0, 0, 1, 0, 1, 0, 0, 0, 0, -1, -0.0154, 0.0023, -0.0061), -- tip +1, long Y
    halloween23 = CFrame.new(0, 0, 0, 0, -1, 0, 1, 0, 0, 0, 0, 1, -0.1677, 0.2552, 0), -- tip -1, long Y
    icedout = CFrame.new(0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0), -- tip +1, long X
    katar = CFrame.new(0, 0, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0, 0, 0, 0), -- tip -1, long Z
    kitchen = CFrame.new(0, 0, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0, 0, 0, 0), -- tip +1, long Z
    kunai = CFrame.new(0, 0, 0, 0, -1, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0), -- tip -1, long Y
    love = CFrame.new(0, 0, 0, 0, 1, 0, 1, 0, 0, 0, 0, -1, -0.5152, 0.0005, -0.017), -- tip +1, long Y
    metal = CFrame.new(0, 0, 0, 0, -1, 0, 1, 0, 0, 0, 0, 1, -0.2769, 0.0005, -0.0001), -- tip -1, long Y
    military = CFrame.new(0, 0, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0, 0, 0, 0), -- tip -1, long Z
    music = CFrame.new(0, 0, 0, 0, 1, 0, 1, 0, 0, 0, 0, -1, 0, 0, 0), -- tip +1, long Y
    mystical = CFrame.new(0, 0, 0, 0, 1, 0, 1, 0, 0, 0, 0, -1, 0, 0, 0), -- tip +1, long Y
    nightmare = CFrame.new(0, 0, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0, 0, 0, 0), -- tip -1, long Z
    orangemarker = CFrame.new(0, 0, 0, 0, 1, 0, 0, 0, 1, 1, 0, 0, 0, 0, 0), -- tip +1, long Y
    penguinicecream = CFrame.new(0, 0, 0, 0, -1, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0), -- tip -1, long Y
    pink = CFrame.new(0, 0, 0, 0, 1, 0, 1, 0, 0, 0, 0, -1, 0, 0, 0), -- tip +1, long Y
    pinkmarker = CFrame.new(0, 0, 0, 0, 1, 0, 0, 0, 1, 1, 0, 0, 0, 0, 0), -- tip +1, long Y
    portal = CFrame.new(0, 0, 0, 0, -1, 0, 1, 0, 0, 0, 0, 1, 0.1817, 0.0425, -0.0052), -- tip -1, long Y
    purplemarker = CFrame.new(0, 0, 0, 0, 1, 0, 0, 0, 1, 1, 0, 0, 0, 0, 0), -- tip +1, long Y
    rankedbayonet = CFrame.new(0, 0, 0, 0, 1, 0, 1, 0, 0, 0, 0, -1, 0.4595, -0.0317, 0.0013), -- tip +1, long Y
    raygun = CFrame.new(0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1, -0.4638, 0, 0), -- tip +1, long X
    redmarker = CFrame.new(0, 0, 0, 0, 1, 0, 0, 0, 1, 1, 0, 0, 0, 0, 0), -- tip +1, long Y
    redtiger = CFrame.new(0, 0, 0, 0, 1, 0, 1, 0, 0, 0, 0, -1, 0, 0, 0), -- tip +1, long Y
    reporterhammer = CFrame.new(0, 0, 0, 0, -1, 0, 0, 0, 1, -1, 0, 0, 0, 0, 0), -- tip -1, long Y
    reptile = CFrame.new(0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0), -- tip +1, long X
    rgbdualbayonets = CFrame.new(0, 0, 0, 0, 1, 0, 1, 0, 0, 0, 0, -1, -0.6143, 0, 0), -- tip +1, long Y
    rgbkarambit = CFrame.new(0, 0, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0, 0.0115, 0, 0), -- tip +1, long Z
    rosekarambit = CFrame.new(0, 0, 0, 0, -1, 0, 1, 0, 0, 0, 0, 1, -0.5066, 0.1647, 0), -- tip -1, long Y
    scissor = CFrame.new(0, 0, 0, -1, 0, 0, 0, 1, 0, 0, 0, -1, 0, 0, 0), -- tip -1, long X
    screwdriver = CFrame.new(0, 0, 0, 0, 1, 0, 0, 0, 1, 1, 0, 0, 0, 0, 0), -- tip +1, long Y
    shader = CFrame.new(0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1, 0.0038, 0.0011, 0), -- tip +1, long X
    shadow = CFrame.new(0, 0, 0, 0, 1, 0, 1, 0, 0, 0, 0, -1, 0, 0, 0), -- tip +1, long Y
    shark = CFrame.new(0, 0, 0, 0, 1, 0, 0, 0, 1, 1, 0, 0, -0.1571, 0, 0.0549), -- tip +1, long Y
    shortcake = CFrame.new(0, 0, 0, 0, 1, 0, 0, 0, 1, 1, 0, 0, 0, 0, 0), -- tip +1, long Y
    shrimp = CFrame.new(0, 0, 0, 0, -1, 0, 1, 0, 0, 0, 0, 1, -0.0862, 0, 0), -- tip -1, long Y
    soulii = CFrame.new(0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0), -- tip +1, long X
    spatula = CFrame.new(0, 0, 0, 0, 1, 0, 0, 0, 1, 1, 0, 0, 0, 0, 0), -- tip +1, long Y
    spooky = CFrame.new(0, 0, 0, 0, 1, 0, 1, 0, 0, 0, 0, -1, -0.0152, 0.0127, -0.0001), -- tip +1, long Y
    sushi = CFrame.new(0, 0, 0, 0, 1, 0, 1, 0, 0, 0, 0, -1, 0, 0, 0), -- tip +1, long Y
    undead = CFrame.new(0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0), -- tip +1, long X
    vip = CFrame.new(0, 0, 0, 0, 1, 0, 0, 0, 1, 1, 0, 0, -0.2063, 0, 0), -- tip +1, long Y
    void = CFrame.new(0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1, -0.1538, 0.0427, 0), -- tip +1, long X
    wildwest = CFrame.new(0, 0, 0, 0, 1, 0, 1, 0, 0, 0, 0, -1, -0.0624, 0, -0.0005), -- tip +1, long Y
    wire = CFrame.new(0, 0, 0, 0, 1, 0, 0, 0, 1, 1, 0, 0, 0, 0, 0), -- tip +1, long Y
}

local function flatKnifeMountRotation(source, defaultPart, skinNorm)
    local entry = skinNorm and FLAT_KNIFE_MOUNT_ROTATIONS[skinNorm] or nil
    if not entry then
        local srcNorm = norm(source.Name)
        entry = srcNorm and FLAT_KNIFE_MOUNT_ROTATIONS[srcNorm] or nil
    end
    if entry then return entry end
    local ok, rot = pcall(function()
        if not (source:IsA("BasePart") and defaultPart:IsA("BasePart")) then return nil end
        local axes = { Vector3.new(1, 0, 0), Vector3.new(0, 1, 0), Vector3.new(0, 0, 1) }
        local function rank(size)
            local t = { { size.X, 1 }, { size.Y, 2 }, { size.Z, 3 } }
            table.sort(t, function(a, b)
                if a[1] ~= b[1] then return a[1] > b[1] end
                return a[2] < b[2]
            end)
            return { t[1][2], t[2][2], t[3][2] }
        end
        local srcSize = assemblyAxisSizes(source) or source.Size
        local defSize = assemblyAxisSizes(defaultPart) or defaultPart.Size
        local sr, dr = rank(srcSize), rank(defSize)
        local img = {}
        img[sr[1]] = axes[dr[1]]
        img[sr[3]] = axes[dr[3]]
        img[sr[2]] = axes[dr[2]]
        local det = img[1]:Dot(img[2]:Cross(img[3]))
        if det < 0 then
            img[sr[2]] = -img[sr[2]]
        end
        return CFrame.fromMatrix(Vector3.new(), img[1], img[2], img[3])
    end)
    if ok and rot then return rot end
    return CFrame.new()
end

local function applyFlatKnifeSkin(st, tool, source, skinName, skinNorm)
    local defaultPart = findDefaultPart(tool)
    if not defaultPart then return false end
    local mount = flatKnifeMountRotation(source, defaultPart, skinNorm) * userKnifeOffset(skinNorm)
    local clone = source:Clone()
    clone.Name = skinNorm
    clone:SetAttribute("_skinclone", true)
    for _, s in ipairs(clone:GetDescendants()) do
        if s:IsA("BaseScript") then s.Disabled = true end
    end
    clone.Anchored = false
    clone.CanCollide = false
    clone.CanQuery = false
    clone.CanTouch = false
    clone.Massless = true
    clone.CFrame = defaultPart.CFrame * mount
    weldLooseCloneParts(st, clone)
    local weld = Instance.new("Weld")
    weld.Name = "_skinclone_RootWeld"
    weld.Part0 = defaultPart
    weld.Part1 = clone
    weld.C0 = mount
    weld.C1 = CFrame.new()
    weld.Parent = clone
    table.insert(st.welds, weld)
    clone.Parent = defaultPart
    table.insert(st.clones, clone)
    st.flat = true
    st.hidden = hideToolParts(tool, clone)
    setStatus("KNIFE: " .. skinName .. " applied")
    applyStorageExtras(st, skinName, clone, tool.Name)
    st.lastEquipCueAt = os.clock()
    return true
end

local function applyHandAuthoredKnifeSkin(st, tool, rightHand, source, skinName, skinNorm, humanoid)
    local default = tool:FindFirstChild("Default")
    if not (default and default:IsA("BasePart")) then return false end
    local offset = (KNIFE_OFFSETS[skinNorm] or CFrame.new()) * userKnifeOffset(skinNorm)
    local anchor = Instance.new("Part")
    anchor.Name = "Handle.R"
    anchor.Transparency = 1
    anchor.CanCollide = false
    anchor.CanQuery = false
    anchor.CanTouch = false
    anchor.Anchored = false
    anchor.Massless = true
    anchor.Size = Vector3.new(0.001, 0.001, 0.001)
    anchor.Parent = default

    local motor = Instance.new("Motor6D")
    motor.Name = "Handle.R"
    motor.Part0 = rightHand
    motor.Part1 = anchor
    motor.C0 = CFrame.new()
    motor.C1 = CFrame.new()
    motor.Parent = anchor

    local clone = source:Clone()
    clone.Name = skinNorm
    clone:SetAttribute("_skinclone", true)
    for _, s in ipairs(clone:GetDescendants()) do
        if s:IsA("BaseScript") then s.Disabled = true end
    end

    local parts = {}
    if clone:IsA("BasePart") then table.insert(parts, clone) end
    for _, d in ipairs(clone:GetDescendants()) do
        if d:IsA("BasePart") then table.insert(parts, d) end
    end
    local primary = nil
    if clone:IsA("Model") and clone.PrimaryPart then primary = clone.PrimaryPart end
    if not primary then primary = parts[1] end
    if not primary then
        anchor:Destroy()
        return false
    end
    for _, p in ipairs(parts) do
        p.CanCollide = false
        p.CanQuery = false
        p.CanTouch = false
        p.Massless = true
        p.Anchored = false
    end
    if clone:IsA("BasePart") then
        local weld = Instance.new("Weld")
        weld.Name = "_skinclone_RootWeld"
        weld.Part0 = anchor
        weld.Part1 = clone
        weld.C0 = offset
        weld.C1 = CFrame.new()
        weld.Parent = clone
        table.insert(st.welds, weld)
    else
        for _, p in ipairs(parts) do
            local weld = Instance.new("Weld")
            weld.Name = "_skinclone_PartWeld"
            weld.Part0 = anchor
            weld.Part1 = p
            weld.C0 = offset
            weld.C1 = p.CFrame:ToObjectSpace(primary.CFrame)
            weld.Parent = p
            table.insert(st.welds, weld)
        end
    end
    clone.Parent = default
    table.insert(st.clones, clone)
    st.hidden = hideToolParts(tool, clone)
    setStatus("KNIFE: " .. skinName .. " applied (animated)")
    applyStorageExtras(st, skinName, clone, tool.Name)
    playSkinAnimAndSound(st, skinNorm, humanoid)
    st.lastEquipCueAt = os.clock()
    return true
end

local function applyKnifeSkin(tool, skinName)
    local character = tool.Parent
    if not character then return end
    local humanoid = character:FindFirstChildOfClass("Humanoid")
    if not humanoid then return end

    captureNativeSkinRef(tool, skinName)
    clearTool(tool)
    if skinName == "Default" then return end

    local source = getKnifeModel(skinName)
    if not source then
        local hint = ""
        if knivesFolder then
            local s = norm(skinName)
            local candidates = {}
            for _, child in ipairs(knivesFolder:GetChildren()) do
                local cn = norm(child.Name)
                if cn:find(s, 1, true) or s:find(cn, 1, true) then
                    table.insert(candidates, child.Name)
                end
            end
            if #candidates > 0 then
                hint = " Similar: " .. table.concat(candidates, ", ", 1, math.min(#candidates, 5))
            end
        end
        setStatus("KNIFE: no model \"" .. skinName .. "\" in SkinModules/Knives." .. hint)
        return
    end
    local skinNorm = norm(skinName)
    local skinData = knifeSkinData(skinName)

    local st = { welds = {}, sounds = {}, clones = {}, scripts = {}, tracks = {}, hidden = {} }
    st.skinNorm = skinNorm
    st.skinName = skinName
    toolState[tool] = st

    local rightHand = character:FindFirstChild("RightHand")
    local useGameJoint = rightHand ~= nil
    if not rightHand then
        rightHand = character:FindFirstChild("Right Arm")
    end
    if rightHand then
        if useGameJoint and SPECIAL_KNIFE_SKINS[skinNorm] then
            if applyHandAuthoredKnifeSkin(st, tool, rightHand, source, skinName, skinNorm, humanoid) then
                return
            end
        end
        if useGameJoint and source:IsA("MeshPart") and not SPECIAL_KNIFE_SKINS[skinNorm] then
            if applyFlatKnifeSkin(st, tool, source, skinName, skinNorm) then
                return
            end
        end
        local offset
        if not useGameJoint then
            local animOffset = KNIFE_OFFSETS[skinNorm]
            offset = animOffset and (animOffset * userKnifeOffset(skinNorm)) or userKnifeOffset(skinNorm)
        else
            offset = userKnifeOffset(skinNorm)
        end
        local anchor = Instance.new("Part")
        anchor.Name = "Handle.R"
        anchor.Transparency = 1
        anchor.CanCollide = false
        anchor.CanQuery = false
        anchor.CanTouch = false
        anchor.Anchored = false
        anchor.Massless = true
        anchor.Size = Vector3.new(0.001, 0.001, 0.001)
        local default = tool:FindFirstChild("Default")
        anchor.Parent = default or tool

        local motor = Instance.new("Motor6D")
        motor.Name = "Handle.R"
        motor.Part0 = rightHand
        motor.Part1 = anchor
        if rightHand.Name == "RightHand" then
            -- R15: replicate the game's own Handle.R joint so equip/swing
            -- animation transforms apply in the same frame as natively.
            motor.C0 = GAME_HAND_JOINT_C0
            motor.C1 = CFrame.new()
        else
            local gripJoint = nil
            for _, joint in ipairs(character:GetDescendants()) do
                if (joint:IsA("Motor6D") or joint:IsA("Weld"))
                    and joint.Name == "RightGrip"
                    and joint.Part0 == rightHand
                    and joint.Part1
                    and joint.Part1:IsA("BasePart") then
                    gripJoint = joint
                    break
                end
            end
            if gripJoint then
                motor.C0 = gripJoint.C0
                motor.C1 = gripJoint.C1
            else
                local heldHandle = tool:FindFirstChild("Handle")
                if heldHandle and heldHandle:IsA("BasePart") then
                    motor.C0 = rightHand.CFrame:ToObjectSpace(heldHandle.CFrame)
                else
                    local handGrip = rightHand:FindFirstChild("RightGripAttachment")
                    if handGrip and handGrip:IsA("Attachment") then
                        motor.C0 = handGrip.CFrame
                    end
                end
            end
        end
        motor.Parent = anchor

        local clone = source:Clone()
        clone.Name = skinNorm
        clone:SetAttribute("_skinclone", true)
        for _, s in ipairs(clone:GetDescendants()) do
            if s:IsA("BaseScript") then s.Disabled = true end
        end
        local okAnim = weldSkinToAnchor(st, clone, anchor, offset, useGameJoint)
        if okAnim then
            st.hidden = hideToolParts(tool, clone)
            setStatus("KNIFE: " .. skinName .. " applied (animated)")
        else
            anchor:Destroy()
            warn("[Vavilon Skins] special weld failed: " .. skinNorm)
        end
        applyStorageExtras(st, skinName, clone, tool.Name)
        st.gameSkinScriptStarted = runGameSkinScript(st, skinName, tool)
        playSkinAnimAndSound(st, skinNorm, humanoid)
        st.lastEquipCueAt = os.clock()
        return
    end

    local defaultPart = findDefaultPart(tool)
    if not defaultPart then
        setStatus(tool.Name .. ": no Default part - run Debug")
        return
    end
    local template = findTemplatePart(source)
    local clone = source:Clone()
    clone.Name = skinNorm
    clone:SetAttribute("_skinclone", true)
    for _, s in ipairs(clone:GetDescendants()) do
        if s:IsA("BaseScript") then s.Disabled = true end
    end
    local ok = false
    local dataCF = (skinData and typeof(skinData.CFrame) == "CFrame") and skinData.CFrame or nil
    local mode = norm(SkinState.KnifePlacement or "Default + Folder Rotation")
    local function isMode(name) return mode == norm(name) end
    local fine = KNIFE_FINE_OFFSETS[skinNorm]
    if not fine then
        pcall(function()
            for _, attrName in ipairs({ "CFrame", "Grip", "Offset", "Placement" }) do
                local v = source:GetAttribute(attrName)
                if typeof(v) == "CFrame" then
                    fine = v
                    break
                end
            end
        end)
    end
    fine = fine or CFrame.new()
    local rel = nil
    local target
    if isMode("Smart Auto (Grip + Module)") then
        target = resolveSmartKnifeTarget(tool, source, defaultPart, skinData, fine, userKnifeOffset(skinNorm))
    elseif isMode("Game Data") then
        target = defaultPart.CFrame * (dataCF or DEFAULT_STANDARD_KNIFE_OFFSET) * fine * userKnifeOffset(skinNorm)
    elseif isMode("Game Data Inverse") then
        target = defaultPart.CFrame * ((dataCF and dataCF:Inverse()) or DEFAULT_STANDARD_KNIFE_OFFSET) * fine * userKnifeOffset(skinNorm)
    elseif isMode("Default CFrame") then
        target = defaultPart.CFrame * fine * userKnifeOffset(skinNorm)
    elseif isMode("Default + Grip (-90)") then
        target = defaultPart.CFrame * DEFAULT_STANDARD_KNIFE_OFFSET * fine * userKnifeOffset(skinNorm)
    elseif isMode("Folder Rotation") then
        rel = folderRelRotation(source) or CFrame.new()
        target = defaultPart.CFrame * DEFAULT_STANDARD_KNIFE_OFFSET * rel * fine * userKnifeOffset(skinNorm)
    else
        local ref = SKIN_REFERENCE_CFRAMES[skinNorm]
        if ref then
            rel = ref
        else
            rel = axisAlignRotation(source, defaultPart) or folderRelRotation(source) or CFrame.new()
        end
        target = defaultPart.CFrame * rel * fine * userKnifeOffset(skinNorm)
    end
    st.rel = rel
    st.target = target
    local ourHandle = tool:FindFirstChild("Handle")
    if source:IsA("Tool") and ourHandle and ourHandle:IsA("BasePart") then
        local srcGrip = source.Grip
        if srcGrip then
            target = defaultPart.CFrame
                * ourHandle.CFrame:ToObjectSpace(defaultPart.CFrame):Inverse()
                * tool.Grip
                * srcGrip:Inverse()
                * fine
                * userKnifeOffset(skinNorm)
        end
    end
    if clone:IsA("Model") or clone:IsA("Tool") then
        local cloneHandle = clone:FindFirstChild("Handle")
        local cloneRoot = nil
        if clone:IsA("Model") then
            cloneRoot = clone.PrimaryPart
        end
        cloneRoot = cloneRoot or (cloneHandle and cloneHandle:IsA("BasePart") and cloneHandle)
            or clone:FindFirstChildWhichIsA("BasePart", true)
        if cloneRoot then
            if clone:IsA("Model") then
                pcall(function() clone.PrimaryPart = cloneRoot end)
            end
            local pivot = clone:IsA("Model") and clone:GetPivot() or cloneRoot.CFrame
            local anchorPart = (cloneHandle and cloneHandle:IsA("BasePart")) and cloneHandle or cloneRoot
            local targetPivot = target * anchorPart.CFrame:Inverse() * pivot
            if clone:IsA("Model") then
                clone:PivotTo(targetPivot)
            else
                cloneRoot.CFrame = targetPivot
            end
            ok = weldCloneToPart(st, clone, defaultPart)
        end
    elseif clone:IsA("BasePart") then
        placeAssemblyRigid(clone, target)
        ok = weldCloneToPart(st, clone, defaultPart)
    end
    if ok then
        pcall(function()
            st.pivotRelDefault = defaultPart.CFrame:ToObjectSpace(clone:IsA("BasePart") and clone.CFrame or clone:GetPivot())
        end)
        startCloneTrace(st)
        st.hidden = hideToolParts(tool, clone)
        setStatus("KNIFE: " .. skinName .. " applied")
        applyStorageExtras(st, skinName, clone, tool.Name)
        st.gameSkinScriptStarted = runGameSkinScript(st, skinName, tool)
        playSkinAnimAndSound(st, skinNorm, humanoid)
        st.lastEquipCueAt = os.clock()
    else
        clone:Destroy()
        if copyAppearance(template, defaultPart) then
            setStatus("KNIFE: " .. skinName .. " applied (texture)")
        else
            warn("[Vavilon Skins] failed to apply knife skin: " .. skinNorm)
            setStatus("KNIFE: failed to apply \"" .. skinName .. "\"")
        end
    end
end
local function getMeshName(tool, skinName)
    if not weaponSkinsModule then return nil end
    local baseName = tool.Name:gsub("%[", ""):gsub("%]", "")
    local entry = weaponSkinsModule[tool.Name]
        or weaponSkinsModule[baseName]
        or weaponSkinsModule["[" .. baseName .. "]"]
    if type(entry) ~= "table" then return nil end
    local meshValue = entry[skinName] or entry[skinName:gsub("-", " ")] or entry[skinName:gsub("-", "")]
    if type(meshValue) == "table" then
        meshValue = meshValue.Mesh or meshValue.MeshName or meshValue.Name
    end
    if type(meshValue) == "string" then return meshValue end
    return nil
end

local function meshMatches(meshName, toolName)
    local m = norm(meshName)
    local t = norm(toolName):gsub("%[", ""):gsub("%]", "")
    if t == "silencer" and m:find("silencerar", 1, true) then return false end
    if t == "silencerar" and not m:find("silencerar", 1, true) then return false end
    return m:find(t, 1, true) ~= nil
end

local function gunSkinData(tool, skinName)
    if not weaponSkinsModule then return nil end
    local baseName = tool.Name:gsub("%[", ""):gsub("%]", "")
    local entry = weaponSkinsModule[tool.Name]
        or weaponSkinsModule[baseName]
        or weaponSkinsModule["[" .. baseName .. "]"]
    if type(entry) ~= "table" then return nil end
    local data = entry[skinName]
        or entry[skinName:gsub("-", " ")]
        or entry[skinName:gsub("-", "")]
    if type(data) ~= "table" then
        data = findSkinDataDeep(weaponSkinsModule, skinName)
    end
    if type(data) ~= "table" then return nil end
    return data
end

local function pickPartForTool(container, toolName)
    local parts = {}
    local tn = norm(toolName):gsub("%[", ""):gsub("%]", "")
    for _, d in ipairs(container:GetDescendants()) do
        if d:IsA("BasePart") then
            if meshMatches(d.Name, toolName) then return d end
            table.insert(parts, d)
        end
    end
    if #parts == 1 then
        local p = parts[1]
        for _, g in ipairs(GUN_NAMES) do
            local gn = norm(g)
            if gn ~= tn and meshMatches(p.Name, g) then
                return nil
            end
        end
        return p
    end
    return nil
end

local function getGunMesh(tool, skinName)
    if not skinModules then return nil end
    local meshes = skinModules:FindFirstChild("Meshes")
    if not meshes then return nil end
    local s = norm(skinName)
    for _, child in ipairs(meshes:GetChildren()) do
        if norm(child.Name) == s then
            if child:IsA("BasePart") then
                if meshMatches(child.Name, tool.Name) then return child end
            else
                local matched = pickPartForTool(child, tool.Name)
                if matched then return matched end
            end
        end
    end
    for _, child in ipairs(meshes:GetChildren()) do
        local n = norm(child.Name)
        if n:find(s, 1, true) and n ~= s then
            if child:IsA("BasePart") then
                if meshMatches(child.Name, tool.Name) then return child end
            else
                local matched = pickPartForTool(child, tool.Name)
                if matched then return matched end
            end
        end
    end
    return nil
end

local gunDropdowns = {}

local function computeGunSkinList(gunName)
    local list = { "Default" }
    local seen = { ["Default"] = true }
    local meshes = skinModules and skinModules:FindFirstChild("Meshes")
    if meshes then
        for _, child in ipairs(meshes:GetChildren()) do
            if child:IsA("Folder") and not seen[child.Name] then
                for _, d in ipairs(child:GetDescendants()) do
                    if d:IsA("BasePart") and meshMatches(d.Name, gunName) then
                        seen[child.Name] = true
                        table.insert(list, child.Name)
                        break
                    end
                end
            end
        end
    end
    return list
end

local function getSkinShootId(toolName, skinName)
    if not skinAssets then return nil end
    local root = skinAssets:FindFirstChild("GunShootSounds")
    if not root then return nil end
    local folder = root:FindFirstChild(toolName)
    if not folder then
        for _, child in ipairs(root:GetChildren()) do
            if norm(child.Name) == norm(toolName) then
                folder = child
                break
            end
        end
    end
    if not folder then return nil end
    local sv = folder:FindFirstChild(skinName)
    if not sv then
        for _, child in ipairs(folder:GetChildren()) do
            if norm(child.Name) == norm(skinName) then
                sv = child
                break
            end
        end
    end
    if sv and sv:IsA("StringValue") and sv.Value ~= "" then return sv.Value end
    return nil
end

local function customShootOverrideId(tool)
    if not SkinState.CustomSoundEnabled then return nil end
    if SkinState.CustomPreset == "Custom ID" then
        if SkinState.CustomSoundId ~= "" then return toSoundId(SkinState.CustomSoundId) end
        return nil
    end
    if SkinState.CustomPreset == "From game (skin sound)" then return nil end
    local preset = SHOOT_SOUND_PRESETS[SkinState.CustomPreset]
    if preset and preset ~= "" then return toSoundId(preset) end
    return nil
end

local function wantedShootId(tool)
    local custom = customShootOverrideId(tool)
    if custom then return custom end
    local sel = SkinState.Selection["[" .. tool.Name .. "]"]
    if sel and sel ~= "Default" then
        local id = getSkinShootId(tool.Name, sel)
        if id then return toSoundId(id) end
    end
    return nil
end

local function resolveHitSoundId()
    if SkinState.HitPreset == "Custom ID" then
        if SkinState.HitCustomId ~= "" then return toSoundId(SkinState.HitCustomId) end
        return nil
    end
    local preset = HIT_SOUND_PRESETS[SkinState.HitPreset]
    if preset and preset ~= "" then return toSoundId(preset) end
    return nil
end

local function wantedHitId()
    if not SkinState.HitSoundEnabled then return nil end
    return resolveHitSoundId()
end

local function playHitSound()
    local id = wantedHitId()
    if not id then return end
    local sound = Instance.new("Sound")
    sound.SoundId = id
    sound.Volume = 0.6
    sound.Parent = SoundService
    sound:Play()
    sound.Ended:Connect(function() sound:Destroy() end)
    task.delay(4, function()
        if sound.Parent then sound:Destroy() end
    end)
end

local lastHealth = {}

local function watchHumanoid(character)
    local humanoid = character:FindFirstChildOfClass("Humanoid")
    if not humanoid or lastHealth[humanoid] ~= nil then return end
    lastHealth[humanoid] = humanoid.Health
    humanoid.HealthChanged:Connect(function(health)
        local previous = lastHealth[humanoid]
        lastHealth[humanoid] = health
        if previous == nil or health >= previous or not SkinState.HitSoundEnabled then return end
        local myCharacter = LocalPlayer.Character
        local myRoot = myCharacter and myCharacter:FindFirstChild("HumanoidRootPart")
        local theirRoot = character:FindFirstChild("HumanoidRootPart")
        if myRoot and theirRoot and (theirRoot.Position - myRoot.Position).Magnitude <= 40 then
            playHitSound()
        end
    end)
    humanoid.Destroying:Connect(function()
        lastHealth[humanoid] = nil
    end)
end

local function watchPlayer(player)
    if player == LocalPlayer then return end
    if player.Character then watchHumanoid(player.Character) end
    player.CharacterAdded:Connect(function(character)
        task.wait(0.5)
        watchHumanoid(character)
    end)
end

for _, player in ipairs(Players:GetPlayers()) do
    watchPlayer(player)
end
Players.PlayerAdded:Connect(watchPlayer)

local function refreshShootSound(tool)
    local st = toolState[tool]
    if not st then return end
    local sound = st.shootSound or findShootSound(tool)
    st.shootSound = sound
    st.soundList = collectShootSounds(tool)
    if not sound or not sound.Parent then return end
    if not st.defaultShootId then st.defaultShootId = sound.SoundId end
    if st.defaultVolume == nil then st.defaultVolume = sound.Volume end
    local wanted = wantedShootId(tool)
    if wanted then
        sound.SoundId = wanted
    else
        sound.SoundId = st.defaultShootId or sound.SoundId
    end
    if customShootOverrideId(tool) then
        sound.Volume = 0
    elseif sound.Volume == 0 and st.defaultVolume then
        sound.Volume = st.defaultVolume
    end
end

local function applyGunSkin(tool, skinName)
    clearTool(tool)
    local st = { welds = {}, sounds = {}, clones = {}, scripts = {}, tracks = {}, hidden = {} }
    st.skinNorm = norm(skinName)
    toolState[tool] = st
    if skinName ~= "Default" then
        local source = getGunMesh(tool, skinName)
        local default = findDefaultPart(tool)
        if source and default then
            local offset = GUN_OFFSETS[norm(tool.Name) .. ":" .. norm(skinName)]
            if not offset then
                local data = gunSkinData(tool, skinName)
                if data and typeof(data.CFrame) == "CFrame" then offset = data.CFrame end
            end
            offset = offset or CFrame.new()
            local clone = source:Clone()
            clone.Anchored = false
            clone.CanCollide = false
            clone.CanQuery = false
            clone.CanTouch = false
            clone.Massless = true
            clone.Name = "_skinclone"
            clone:SetAttribute("_skinclone", true)
            for _, s in ipairs(clone:GetDescendants()) do
                if s:IsA("BaseScript") then s.Disabled = true end
            end
            local gunTargetCF = default.CFrame * (axisAlignRotation(source, default) or CFrame.new()) * offset
            local srcAtt = findGripAttachment(clone)
            local dstAtt = findGripAttachment(tool)
            if srcAtt and dstAtt and dstAtt.Parent and dstAtt.Parent:IsA("BasePart") then
                local dstWorld = dstAtt.Parent.CFrame * dstAtt.CFrame
                gunTargetCF = dstWorld * srcAtt.CFrame:Inverse() * offset
            end
            placeAssemblyRigid(clone, gunTargetCF)
            local weld = Instance.new("Weld")
            weld.Part0 = clone
            weld.Part1 = default
            weld.C0 = clone.CFrame:ToObjectSpace(default.CFrame)
            weld.C1 = CFrame.new()
            weld.Name = "_skinclone"
            weld.Parent = clone
            st.rel = axisAlignRotation(source, default)
            st.target = clone.CFrame
            clone.Parent = default
            table.insert(st.clones, clone)
            table.insert(st.welds, weld)
            startCloneTrace(st)
            st.hidden = hideToolParts(tool, clone)
            applyStorageExtras(st, skinName, clone, tool.Name)
            st.gameSkinScriptStarted = runGameSkinScript(st, skinName, tool)
            if not st.gameSkinScriptStarted then
                pcall(playSkinScriptSfx, st, skinName, "equip")
            end
            setStatus(tool.Name .. ": skin " .. skinName .. " applied")
        elseif source and copyAppearance(source, findDefaultPart(tool)) then
            setStatus(tool.Name .. ": skin " .. skinName .. " applied (texture)")
        else
            warn("[Vavilon Skins] меш скина не найден: " .. tool.Name .. " / " .. skinName)
            local hint = ""
            if meshesFolder then
                local s = norm(skinName)
                local candidates = {}
                for _, child in ipairs(meshesFolder:GetChildren()) do
                    if norm(child.Name):find(s, 1, true) then
                        table.insert(candidates, child.Name)
                    end
                end
                if #candidates > 0 then
                    hint = " Similar: " .. table.concat(candidates, ", ", 1, math.min(#candidates, 4))
                end
            end
            setStatus(tool.Name .. ": no mesh \"" .. skinName .. "\"." .. hint)
        end
    else
        setStatus(tool.Name .. ": Default")
    end
    refreshShootSound(tool)
end

local function applyToolSkins(tool, reason)
    if win.Destroyed then return end
    if not SkinState.Enabled then return end
    if not tool:GetAttribute("_vavilonHooked") then
        tool:SetAttribute("_vavilonHooked", true)
        toolConnections[tool] = toolConnections[tool] or {}
        table.insert(toolConnections[tool], tool.Equipped:Connect(function()
            task.defer(function()
                applyToolSkins(tool, "equipped")
            end)
        end))
    end
    local skin = SkinState.Selection["[" .. tool.Name .. "]"]
    if not skin then
        local nt = norm(tool.Name)
        for key, value in pairs(SkinState.Selection) do
            if norm(key) == nt or norm(key) == "[" .. nt .. "]" then
                skin = value
                break
            end
        end
    end
    if not skin then return end
    if not tool:GetAttribute("_vavilonSoundHooked") then
        tool:SetAttribute("_vavilonSoundHooked", true)
        toolConnections[tool] = toolConnections[tool] or {}
        table.insert(toolConnections[tool], tool.Activated:Connect(function()
            local id = customShootOverrideId(tool)
            if not id then return end
            local st = toolState[tool]
            local now = os.clock()
            if st and st.lastCustomShotAt and now - st.lastCustomShotAt < 0.08 then return end
            if st then st.lastCustomShotAt = now end
            local s = Instance.new("Sound")
            s.SoundId = id
            s.Volume = 0.5
            s.Parent = SoundService
            s:Play()
            s.Ended:Connect(function() s:Destroy() end)
            task.delay(4, function() if s.Parent then s:Destroy() end end)
        end))
    end
    if not tool:GetAttribute("_vavilonKnifeSfxHooked") then
        tool:SetAttribute("_vavilonKnifeSfxHooked", true)
        toolConnections[tool] = toolConnections[tool] or {}
        table.insert(toolConnections[tool], tool.Activated:Connect(function()
            local skinSel = SkinState.Selection["[" .. tool.Name .. "]"]
            local st = toolState[tool] or { sounds = {} }
            if st.gameSkinScriptStarted or st.flat then return end
            pcall(playSkinScriptSfx, st, st.skinNorm or skinSel, "attack")
        end))
    end
    local sig = tool.Name .. ":" .. skin
    if tool:GetAttribute("_vavilonSkinSig") == sig then
        local st = toolState[tool]
        -- Reapplying or rescanning the same skin must not replay equip cues.
        -- Only a real Equipped event may play them, with a short duplicate-event guard.
        if reason == "equipped" and st and st.skinNorm and SkinState.PlayAnims
            and not st.gameSkinScriptStarted and not st.flat then
            local character = tool.Parent
            local humanoid = character and character:FindFirstChildOfClass("Humanoid")
            local now = os.clock()
            local isKnife = tool.Name == "[Knife]" or norm(tool.Name) == "knife"
            if isKnife and humanoid and (not st.lastEquipCueAt or now - st.lastEquipCueAt >= 0.75) then
                st.lastEquipCueAt = now
                pcall(playSkinAnimAndSound, st, st.skinNorm, humanoid)
            end
        end
        return
    end
    tool:SetAttribute("_vavilonSkinSig", sig)
    setStatus(tool.Name .. ": applying " .. skin)
    if tool.Name == "[Knife]" or norm(tool.Name) == "knife" then
        applyKnifeSkin(tool, skin)
    else
        applyGunSkin(tool, skin)
    end
end

local function rescanSkins()
    local character = LocalPlayer.Character
    if not character then return end
    for _, tool in ipairs(character:GetChildren()) do
        if tool:IsA("Tool") then
            local ok, err = pcall(applyToolSkins, tool)
            if not ok then
                warn("[Vavilon Skins] ошибка на " .. tool.Name .. ": " .. tostring(err))
            end
        end
    end
end
rescanSkinsRef = rescanSkins

local function clearAllSkins()
    local character = LocalPlayer.Character
    if not character then return end
    for _, tool in ipairs(character:GetChildren()) do
        if tool:IsA("Tool") then
            clearTool(tool)
        end
    end
end

local function refreshAllShootSounds()
    local character = LocalPlayer.Character
    if not character then return end
    for _, tool in ipairs(character:GetChildren()) do
        if tool:IsA("Tool") then
            if not toolState[tool] then
                toolState[tool] = { welds = {}, sounds = {}, clones = {}, hidden = {} }
            end
            refreshShootSound(tool)
        end
    end
end

local function setSkinFor(key, value)
    SkinState.Selection[key] = value
    if not SkinState.Enabled then return end
    local character = LocalPlayer.Character
    local equipped = false
    if character then
        local base = norm(key):gsub("%[", ""):gsub("%]", "")
        for _, tool in ipairs(character:GetChildren()) do
            if tool:IsA("Tool") and norm(tool.Name):gsub("%[", ""):gsub("%]", "") == base then
                equipped = true
                break
            end
        end
    end
    if equipped then
        rescanSkins()
    else
        setStatus("\"" .. value .. "\" saved - equip the tool to see it")
    end
end

local function setSkinsEnabled(v)
    SkinState.Enabled = v
    if v then
        local character = LocalPlayer.Character
        if character then
            for _, tool in ipairs(character:GetChildren()) do
                if tool:IsA("Tool") then
                    tool:SetAttribute("_vavilonSkinSig", nil)
                end
            end
        end
        rescanSkins()
    else
        clearAllSkins()
    end
end

local function setCustomSoundEnabled(v)
    SkinState.CustomSoundEnabled = v
    refreshAllShootSounds()
end

local function setCustomSoundId(v)
    SkinState.CustomSoundId = tostring(v or "")
    refreshAllShootSounds()
end

local function setCustomPreset(v)
    SkinState.CustomPreset = v
    refreshAllShootSounds()
end

local function dumpDebug()
    print("========== VAVILON SKINS DEBUG ==========")
    print("SkinModules:", skinModules ~= nil)
    if skinModules then
        local names = {}
        for _, c in ipairs(skinModules:GetChildren()) do
            table.insert(names, c.ClassName .. ":" .. c.Name)
        end
        print("  дети SkinModules:", table.concat(names, " | "))
    end
    print("Knives:", knivesFolder ~= nil)
    if knivesFolder then
        local names = {}
        for _, c in ipairs(knivesFolder:GetChildren()) do
            table.insert(names, c.ClassName .. ":" .. c.Name)
        end
        print("  дети Knives:", table.concat(names, " | "))
    end
    print("Meshes:", meshesFolder ~= nil)
    if meshesFolder then
        local names = {}
        for _, c in ipairs(meshesFolder:GetChildren()) do
            table.insert(names, c.Name)
        end
        print("  дети Meshes (первые 40):", table.concat(names, " | ", 1, math.min(#names, 40)))
    end
    print("SkinAssets:", skinAssets ~= nil)
    if skinAssets then
        local names = {}
        for _, c in ipairs(skinAssets:GetChildren()) do
            table.insert(names, c.Name)
        end
        print("  дети SkinAssets:", table.concat(names, " | "))
    end
    print("Module(require):", weaponSkinsModule ~= nil)
    if weaponSkinsModule then
        local entry = weaponSkinsModule["[Knife]"] or weaponSkinsModule["Knife"]
        print("  Knife entry type:", type(entry))
        if type(entry) == "table" then
            local sample = entry["Scissor"] or entry["Golden"]
            if type(sample) == "table" then
                local fields = {}
                for k, v in pairs(sample) do
                    table.insert(fields, tostring(k) .. "=" .. typeof(v))
                end
                print("  Knife skin data fields:", table.concat(fields, ", "))
            else
                print("  Knife skin data sample:", typeof(sample), tostring(sample))
            end
        end
        local gunEntry = weaponSkinsModule["[Revolver]"] or weaponSkinsModule["Revolver"]
        print("  Revolver entry type:", type(gunEntry))
        if type(gunEntry) == "table" then
            local sample = gunEntry["Valentine"]
            print("  Revolver Valentine:", typeof(sample), type(sample) == "table" and tostring(sample.Mesh) or tostring(sample))
        end
    end
    local character = LocalPlayer.Character
    if not character then
        print("Персонажа нет")
    else
        for _, child in ipairs(character:GetChildren()) do
            print("Персонаж > [" .. child.ClassName .. "] " .. child.Name)
            if child:IsA("Tool") then
                for _, c2 in ipairs(child:GetChildren()) do
                    print("    - [" .. c2.ClassName .. "] " .. c2.Name)
                end
            end
        end
    end
    print("Выбранные скины:")
    for k, v in pairs(SkinState.Selection) do
        print("  " .. k .. " = " .. tostring(v))
    end
    print("========== КОНЕЦ DEBUG ==========")
end

local skinTab = win:AddTab("Skins")

skinTab:AddSection("Skin Changer (visual, client-side)")

skinTab:AddToggle("Enable Skin Changer", SkinState.Enabled, setSkinsEnabled, "skins:enabled").OnSet = setSkinsEnabled

skinStatusLabel = skinTab:AddLabel("Status: waiting...", 16)

skinTab:AddToggle("Special Knife Animations", SkinState.PlayAnims, function(v)
    SkinState.PlayAnims = v
end, "skins:playanims").OnSet = function(v)
    SkinState.PlayAnims = v
end

skinTab:AddToggle("Auto-Fix Skin Placement", SkinState.AutoFixPlacement, function(v)
    SkinState.AutoFixPlacement = v
end, "skins:autofix").OnSet = function(v)
    SkinState.AutoFixPlacement = v
end

local knifeDropdown = skinTab:AddDropdown("Knife", KNIFE_SKINS, "Default", function(v)
    setSkinFor("[Knife]", v)
end, "skin:[Knife]")
knifeDropdown.OnSet = function(v)
    setSkinFor("[Knife]", v)
end

local PLACEMENT_MODES = { "Smart Auto (Grip + Module)", "Default + Folder Rotation", "Default CFrame", "Default + Grip (-90)", "Folder Rotation", "Game Data", "Game Data Inverse" }

local function setPlacementMode(v)
    SkinState.KnifePlacement = v
    local character = LocalPlayer.Character
    if character then
        for _, tool in ipairs(character:GetChildren()) do
            if tool:IsA("Tool") then
                tool:SetAttribute("_vavilonSkinSig", nil)
            end
        end
    end
    if SkinState.Enabled then
        rescanSkins()
    end
end

skinTab:AddDropdown("Knife Placement", PLACEMENT_MODES, SkinState.KnifePlacement, function(v)
    setPlacementMode(v)
end, "skins:knife_placement").OnSet = function(v)
    setPlacementMode(v)
end

local function setExtrasMode(v)
    SkinState.StorageExtras = v
    local character = LocalPlayer.Character
    if character then
        for _, tool in ipairs(character:GetChildren()) do
            if tool:IsA("Tool") then
                tool:SetAttribute("_vavilonSkinSig", nil)
            end
        end
    end
    if SkinState.Enabled then
        rescanSkins()
    end
end

skinTab:AddDropdown("Storage Extras", { "Auto", "All", "Off" }, SkinState.StorageExtras or "Auto", function(v)
    setExtrasMode(v)
end, "skins:storage_extras").OnSet = function(v)
    setExtrasMode(v)
end

-- if SkinModules appeared later than the script, pick it up and refresh the list
task.spawn(function()
    for _ = 1, 30 do
        task.wait(2)
        if not skinModules then
            local mods = ReplicatedStorage:FindFirstChild("SkinModules")
            if mods then
                skinModules = mods
                knivesFolder = mods:FindFirstChild("Knives")
                meshesFolder = mods:FindFirstChild("Meshes")
                skinAssets = ReplicatedStorage:FindFirstChild("SkinAssets")
                if not weaponSkinsModule then
                    local moduleScript = mods:FindFirstChildOfClass("ModuleScript")
                    if moduleScript then
                        local ok2, result2 = pcall(require, moduleScript:Clone())
                        if ok2 then weaponSkinsModule = result2 end
                    end
                end
            end
        end
        if knivesFolder and #knivesFolder:GetChildren() > 0 then
            local dynamic = { "Default" }
            local seen = { ["Default"] = true }
            for _, child in ipairs(knivesFolder:GetChildren()) do
                if not seen[child.Name] then
                    seen[child.Name] = true
                    table.insert(dynamic, child.Name)
                end
            end
            if #dynamic > #KNIFE_SKINS then
                KNIFE_SKINS = dynamic
                if knifeDropdown.SetItems then knifeDropdown.SetItems(dynamic) end
            end
            for gunName, dd in pairs(gunDropdowns) do
                local list = computeGunSkinList(gunName)
                if #list > 1 and dd.SetItems then dd.SetItems(list) end
            end
            break
        end
    end
end)

skinTab:AddSection("Knife Grip Tuning")

skinTab:AddLabel("Pick a skin above, equip the knife, then tune the sliders (saved automatically).", 30)

local gripPending = false
local function applyGripNow()
    local character = LocalPlayer.Character
    if character then
        for _, tool in ipairs(character:GetChildren()) do
            if tool:IsA("Tool") then
                tool:SetAttribute("_vavilonSkinSig", nil)
            end
        end
    end
    if SkinState.Enabled then
        rescanSkins()
    end
end

local function queueGripApply()
    if gripPending then return end
    gripPending = true
    task.delay(0.15, function()
        gripPending = false
        applyGripNow()
    end)
end

local function currentKnifeSkinNorm()
    return norm(SkinState.Selection["[Knife]"] or "Default")
end

local function setGripComponent(idx, v)
    local key = currentKnifeSkinNorm()
    if key == "default" then return end
    local e = USER_KNIFE_OFFSETS[key]
    if not e then
        e = { 0, 0, 0, 0, 0, 0 }
        USER_KNIFE_OFFSETS[key] = e
    end
    e[idx] = v
    saveKnifeGrips()
    queueGripApply()
end

skinTab:AddSlider("Grip Pos X", -2, 2, 0.05, 0, function(v) setGripComponent(1, v) end)
skinTab:AddSlider("Grip Pos Y", -2, 2, 0.05, 0, function(v) setGripComponent(2, v) end)
skinTab:AddSlider("Grip Pos Z", -2, 2, 0.05, 0, function(v) setGripComponent(3, v) end)
skinTab:AddSlider("Grip Rot X", -180, 180, 5, 0, function(v) setGripComponent(4, v) end)
skinTab:AddSlider("Grip Rot Y", -180, 180, 5, 0, function(v) setGripComponent(5, v) end)
skinTab:AddSlider("Grip Rot Z", -180, 180, 5, 0, function(v) setGripComponent(6, v) end)

skinTab:AddButton("Copy Grip Values (paste in chat)", function()
    local key = currentKnifeSkinNorm()
    local e = USER_KNIFE_OFFSETS[key]
    if not e then
        setStatus("No custom grip for this skin")
        return
    end
    local text = key .. ": " .. table.concat(e, ", ")
    if setclipboard then setclipboard(text) end
    print(text)
    setStatus("Grip values copied - paste in chat")
end)

skinTab:AddButton("Reset Grip For This Skin", function()
    USER_KNIFE_OFFSETS[currentKnifeSkinNorm()] = nil
    saveKnifeGrips()
    applyGripNow()
end)

skinTab:AddButton("Flip Skin 180", function()
    local key = currentKnifeSkinNorm()
    if key == "default" then
        setStatus("Select a skin first")
        return
    end
    local e = USER_KNIFE_OFFSETS[key]
    local cur = e and e[5] or 0
    local nv = cur + 180
    if nv > 180 then nv = nv - 360 end
    setGripComponent(5, nv)
    setStatus("Rot Y set to " .. nv)
end)

for _, gunName in ipairs(GUN_NAMES) do
    local key = "[" .. gunName .. "]"
    local dd = skinTab:AddDropdown(gunName, computeGunSkinList(gunName), "Default", function(v)
        setSkinFor(key, v)
    end, "skin:" .. key)
    gunDropdowns[gunName] = dd
    dd.OnSet = function(v)
        setSkinFor(key, v)
    end
end

local soundTab = win:AddTab("Sound")

soundTab:AddSection("Shoot Sound")
soundTab:AddSection("Custom Shoot Sound")

local presetNames = {}
for name in pairs(SHOOT_SOUND_PRESETS) do
    table.insert(presetNames, name)
end
table.sort(presetNames)

soundTab:AddToggle("Use Custom Shoot Sound", SkinState.CustomSoundEnabled, setCustomSoundEnabled, "skins:custom_sound_enabled").OnSet = setCustomSoundEnabled

soundTab:AddDropdown("Sound", presetNames, SkinState.CustomPreset, function(v)
    setCustomPreset(v)
end, "skins:sound_preset").OnSet = setCustomPreset

soundTab:AddInput("Custom Sound ID (for Custom ID)", "paste sound id", "", setCustomSoundId, "skins:custom_sound_id").OnSet = setCustomSoundId

soundTab:AddSection("Hit Sound")

soundTab:AddToggle("Use Custom Hit Sound", SkinState.HitSoundEnabled, function(v)
    SkinState.HitSoundEnabled = v
end, "skins:hitsound_enabled").OnSet = function(v)
    SkinState.HitSoundEnabled = v
end

local hitPresetNames = {}
for name in pairs(HIT_SOUND_PRESETS) do
    table.insert(hitPresetNames, name)
end
table.sort(hitPresetNames)

soundTab:AddDropdown("Sound", hitPresetNames, SkinState.HitPreset, function(v)
    SkinState.HitPreset = v
end, "skins:hitsound_preset").OnSet = function(v)
    SkinState.HitPreset = v
end

soundTab:AddInput("Custom Hit ID (for Custom ID)", "paste sound id", "", function(v)
    SkinState.HitCustomId = tostring(v or "")
end, "skins:hitsound_custom_id").OnSet = function(v)
    SkinState.HitCustomId = tostring(v or "")
end

soundTab:AddButton("Preview Hit Sound", function()
    local id = resolveHitSoundId()
    if not id then
        setStatus("Pick a hit sound or paste your own ID")
        return
    end
    local s = Instance.new("Sound")
    s.SoundId = id
    s.Parent = SoundService
    s:Play()
    s.Ended:Connect(function() s:Destroy() end)
    task.delay(5, function() if s.Parent then s:Destroy() end end)
    setStatus("Playing " .. id .. " - if silent, this id does not load, pick another")
end)


skinTab:AddSection("If a skin did not apply")

skinTab:AddButton("Reapply Skins", function()
    local character = LocalPlayer.Character
    if character then
        for _, tool in ipairs(character:GetChildren()) do
            if tool:IsA("Tool") then
                tool:SetAttribute("_vavilonSkinSig", nil)
            end
        end
    end
    rescanSkins()
end)

skinTab:AddButton("Debug - dump info to console (F9)", function()
    dumpDebug()
end)

local DUMP_BUILDERS = {}
local function dumpPlacementDiag()
    local lines = {}
    local function add(s) lines[#lines + 1] = tostring(s) end
    local function cfOf(inst)
        if inst == nil then return "nil" end
        local ok, cf = pcall(function()
            if inst:IsA("BasePart") then return inst.CFrame end
            return inst:GetPivot()
        end)
        if ok and cf then return tostring(cf) end
        return "no-cf"
    end
    local function countKeys(t)
        local n = 0
        if type(t) ~= "table" then return -1 end
        for _ in pairs(t) do n = n + 1 end
        return n
    end

    add("Vavilon " .. tostring(VavilonUI.Version) .. " PLACEMENT DIAG")
    add("PlacementMode: " .. tostring(SkinState.KnifePlacement))
    add("StorageExtras: " .. tostring(SkinState.StorageExtras))
    local refCount = 0
    local refNames = {}
    for k in pairs(SKIN_REFERENCE_CFRAMES) do
        refCount = refCount + 1
        refNames[#refNames + 1] = tostring(k)
    end
    add("CapturedRefs(" .. refCount .. "): " .. table.concat(refNames, ", "))
    add("SkinModules=" .. tostring(skinModules ~= nil)
        .. " Knives=" .. tostring(knivesFolder ~= nil)
        .. " Meshes=" .. tostring(meshesFolder ~= nil)
        .. " SkinAssets=" .. tostring(skinAssets ~= nil)
        .. " Module=" .. tostring(weaponSkinsModule ~= nil))
    if skinModules then
        local gm = skinModules:FindFirstChild("GunModels")
        if gm then
            local names = {}
            for _, c in ipairs(gm:GetChildren()) do names[#names + 1] = c.Name end
            add("GunModels(" .. #names .. "): " .. table.concat(names, ", ", 1, math.min(#names, 30)))
        end
        local ms = skinModules:FindFirstChild("Meshes")
        if ms then
            local names = {}
            for _, c in ipairs(ms:GetChildren()) do names[#names + 1] = c.Name end
            add("Meshes(" .. #names .. "): " .. table.concat(names, ", ", 1, math.min(#names, 30)))
        end
    end
    if weaponSkinsModule then
        local keys = {}
        for k, v in pairs(weaponSkinsModule) do
            keys[#keys + 1] = tostring(k) .. "(" .. type(v) .. (type(v) == "table" and ":" .. tostring(countKeys(v)) or "") .. ")"
        end
        table.sort(keys)
        add("Module top keys: " .. table.concat(keys, " | ", 1, math.min(#keys, 40)))
    end

    local character = LocalPlayer.Character
    if not character then
        add("NO CHARACTER")
    else
        for _, tool in ipairs(character:GetChildren()) do
            if tool:IsA("Tool") then
                add("== TOOL [" .. tool.Name .. "] ==")
                pcall(function() add("Grip: " .. tostring(tool.Grip)) end)
                for _, c in ipairs(tool:GetChildren()) do
                    local extra = ""
                    if c:IsA("BasePart") then
                        extra = " size=" .. tostring(c.Size) .. " cf=" .. tostring(c.CFrame) .. " transp=" .. tostring(c.Transparency)
                    end
                    add("  [" .. c.ClassName .. "] " .. c.Name .. extra)
                end
                local sel = SkinState.Selection["[" .. tool.Name .. "]"]
                add("Selected: " .. tostring(sel))
                local isKnife = tool.Name == "[Knife]" or norm(tool.Name) == "knife"
                if isKnife then
                    local skinName = sel or "Default"
                    if skinName ~= "Default" then
                        local source = getKnifeModel(skinName)
                        add("Source: " .. (source and (source.ClassName .. " '" .. source.Name .. "' cf=" .. cfOf(source)) or "NIL"))
                        if source and source:IsA("BasePart") then
                            add("Source size: " .. tostring(source.Size))
                        end
                        local sd = knifeSkinData(skinName)
                        add("SkinData: " .. tostring(sd ~= nil))
                        if type(sd) == "table" then
                            for k, v in pairs(sd) do
                                add("  ." .. tostring(k) .. " (" .. typeof(v) .. ") = " .. tostring(v))
                            end
                        end
                    end
                else
                    if sel and sel ~= "Default" then
                        local meshName = getMeshName(tool, sel)
                        add("getMeshName: " .. tostring(meshName))
                        local mesh = getGunMesh(tool, sel)
                        add("GunMesh: " .. (mesh and (mesh.ClassName .. " '" .. mesh.Name .. "' parent=" .. tostring(mesh.Parent and mesh.Parent.Name) .. " cf=" .. cfOf(mesh)) or "NOT FOUND"))
                        local sd = gunSkinData(tool, sel)
                        add("GunData: " .. tostring(sd ~= nil))
                        if type(sd) == "table" then
                            for k, v in pairs(sd) do
                                add("  ." .. tostring(k) .. " (" .. typeof(v) .. ") = " .. tostring(v))
                            end
                        end
                    end
                end
                local st = toolState[tool]
                if st then
                    local hiddenN = 0
                    if type(st.hidden) == "table" then
                        for _ in pairs(st.hidden) do hiddenN = hiddenN + 1 end
                    end
                    add("toolState: skinNorm=" .. tostring(st.skinNorm)
                        .. " clones=" .. #st.clones .. " welds=" .. #st.welds .. " hidden=" .. hiddenN
                        .. " rel=" .. tostring(st.rel) .. " target=" .. tostring(st.target))
                    if type(st.trace) == "table" then
                        for _, tline in ipairs(st.trace) do
                            add("  cloneTrace " .. tline)
                        end
                    end
                    for _, cl in ipairs(st.clones) do
                        if cl and cl.Parent then
                            add("Clone: " .. cl.Name .. " class=" .. cl.ClassName
                                .. " cf=" .. cfOf(cl)
                                .. " parent=" .. tostring(cl.Parent.Name))
                        end
                    end
                    for _, w in ipairs(st.welds) do
                        if w and w.Parent then
                            add("Weld: P0=" .. (w.Part0 and w.Part0.Name or "nil")
                                .. " P1=" .. (w.Part1 and w.Part1.Name or "nil")
                                .. " C0=" .. tostring(w.C0)
                                .. " C1=" .. tostring(w.C1))
                        end
                    end
                else
                    add("toolState: NIL (skin not applied right now)")
                end
                add("")
            end
        end
    end

    return table.concat(lines, "\n")
end
DUMP_BUILDERS["Skin Diagnostics"] = dumpPlacementDiag
skinTab:AddButton("Copy Skin Diagnostics", function()
    local text = dumpPlacementDiag()
    if setclipboard then setclipboard(text) end
    print(text)
    setStatus("Diagnostics copied - paste it in chat")
end)

local function selectionFor(tool)
    local direct = SkinState.Selection["[" .. tool.Name .. "]"]
    if direct then return direct end
    local nt = norm(tool.Name)
    for key, value in pairs(SkinState.Selection) do
        if norm(key) == nt or norm(key) == "[" .. nt .. "]" then return value end
    end
    return nil
end

local function dumpFullDiag()
    local lines = {}
    local function add(s) lines[#lines + 1] = tostring(s) end
    local function namesOf(inst, limit)
        local out = {}
        if inst then
            for _, c in ipairs(inst:GetChildren()) do
                out[#out + 1] = c.Name .. "[" .. c.ClassName .. "]"
            end
        end
        if limit and #out > limit then
            return table.concat(out, ", ", 1, limit) .. " (+ " .. (#out - limit) .. " more)"
        end
        return table.concat(out, ", ")
    end

    add("===== VAVILON FULL DIAG " .. tostring(VavilonUI.Version) .. " =====")
    add("PlacementMode: " .. tostring(SkinState.KnifePlacement))
    add("StorageExtras: " .. tostring(SkinState.StorageExtras))
    local refCount = 0
    local refNames = {}
    for k in pairs(SKIN_REFERENCE_CFRAMES) do
        refCount = refCount + 1
        refNames[#refNames + 1] = tostring(k)
    end
    add("CapturedRefs(" .. refCount .. "): " .. table.concat(refNames, ", "))
    add("SkinsEnabled=" .. tostring(SkinState.Enabled) .. " PlayAnims=" .. tostring(SkinState.PlayAnims))
    add("CustomSound=" .. tostring(SkinState.CustomSoundEnabled) .. " preset=" .. tostring(SkinState.CustomPreset) .. " id=" .. tostring(SkinState.CustomSoundId))
    add("HitSound=" .. tostring(SkinState.HitSoundEnabled) .. " preset=" .. tostring(SkinState.HitPreset) .. " id=" .. tostring(SkinState.HitCustomId))
    add("Selection:")
    for k, v in pairs(SkinState.Selection) do
        add("  " .. tostring(k) .. " = " .. tostring(v))
    end
    local grips = {}
    for k, e in pairs(USER_KNIFE_OFFSETS) do
        grips[#grips + 1] = tostring(k) .. ": " .. table.concat(e, ", ")
    end
    add("UserGrips(" .. #grips .. "): " .. table.concat(grips, " | "))
    add("")

    local function dumpSkinAssetsDeep(skinName, prefix)
        local n = norm(skinName)
        local meshes = skinModules and skinModules:FindFirstChild("Meshes")
        if meshes then
            for _, child in ipairs(meshes:GetChildren()) do
                if norm(child.Name) == n then
                    add(prefix .. "MESHES/" .. child.Name .. " full contents:")
                    for _, d in ipairs(child:GetDescendants()) do
                        local extra = ""
                        if d:IsA("BasePart") then
                            extra = " size=" .. tostring(d.Size) .. " cf=" .. tostring(d.CFrame)
                        end
                        add(prefix .. "  [" .. d.ClassName .. "] " .. d.Name .. extra)
                    end
                end
            end
        end
        local ss = skinAssets and skinAssets:FindFirstChild("SkinScripts")
        if ss then
            for _, child in ipairs(ss:GetChildren()) do
                if norm(child.Name) == n then
                    add(prefix .. "SKINSCRIPT " .. child.Name .. " class=" .. child.ClassName)
                    pcall(function()
                        add(prefix .. "  RunContext=" .. tostring(child.RunContext) .. " Disabled=" .. tostring(child.Disabled))
                    end)
                    pcall(function()
                        local s = tostring(child.Source or "")
                        add(prefix .. "  SourceLen=" .. #s)
                        add(prefix .. "  Source: " .. s:sub(1, 4000))
                    end)
                end
            end
        end
        local storage = skinAssets and skinAssets:FindFirstChild("SkinScriptsStorage")
        if storage then
            for _, child in ipairs(storage:GetChildren()) do
                if norm(child.Name) == n then
                    add(prefix .. "SKINSCRIPTSTORAGE/" .. child.Name .. ":")
                    for _, d in ipairs(child:GetDescendants()) do
                        add(prefix .. "  [" .. d.ClassName .. "] " .. d.Name)
                    end
                end
            end
        end
    end

    add("--- ReplicatedStorage children ---")
    add(namesOf(ReplicatedStorage, 60))
    add("")

    add("--- SkinModules children ---")
    add(namesOf(skinModules, 60))
    add("")
    local ksa = skinAssets and skinAssets:FindFirstChild("KnifeSkinAnimation")
    if ksa then
        local kids = ksa:GetChildren()
        add("--- KnifeSkinAnimation (" .. #kids .. ") ---")
        local ns = {}
        for _, c in ipairs(kids) do
            local id = ""
            if c:IsA("Animation") then id = " id=" .. c.AnimationId
            elseif c:IsA("StringValue") then id = " value=" .. tostring(c.Value) end
            ns[#ns + 1] = c.Name .. "[" .. c.ClassName .. "]" .. id
        end
        add(table.concat(ns, ", ", 1, math.min(#ns, 80)))
        add("")
    end
    for _, fname in ipairs({ "SkinScripts", "SkinScriptsStorage", "SkinReloadModule" }) do
        local f = skinAssets and skinAssets:FindFirstChild(fname)
        if f then
            add("--- " .. fname .. " (" .. #f:GetChildren() .. ") ---")
            add(namesOf(f, 50))
            add("")
        end
    end

    if knivesFolder then
        local all = knivesFolder:GetChildren()
        add("--- Knives (" .. #all .. ") ---")
        local ns = {}
        for _, c in ipairs(all) do
            ns[#ns + 1] = c.Name .. "[" .. c.ClassName .. "]"
        end
        add(table.concat(ns, ", "))
        add("")
    end
    if meshesFolder then
        local all = meshesFolder:GetChildren()
        add("--- Meshes (" .. #all .. ") ---")
        local ns = {}
        for _, c in ipairs(all) do
            ns[#ns + 1] = c.Name .. "[" .. c.ClassName .. "]"
        end
        add(table.concat(ns, ", "))
        add("")
    end
    local gm = skinModules and skinModules:FindFirstChild("GunModels")
    if gm then
        add("--- GunModels ---")
        local ns = {}
        for _, c in ipairs(gm:GetChildren()) do
            ns[#ns + 1] = c.Name .. "[" .. c.ClassName .. "]"
        end
        add(table.concat(ns, ", "))
        add("")
    end
    if skinAssets then
        add("--- SkinAssets ---")
        add(namesOf(skinAssets, 40))
        local gss = skinAssets:FindFirstChild("GunShootSounds")
        if gss then
            add("--- GunShootSounds ---")
            for _, c in ipairs(gss:GetChildren()) do
                local ids = {}
                for _, s in ipairs(c:GetDescendants()) do
                    if s:IsA("Sound") then ids[#ids + 1] = tostring(s.SoundId) end
                end
                add("  " .. c.Name .. ": " .. table.concat(ids, ", "))
            end
        end
        add("")
    end
    if weaponSkinsModule then
        add("--- weaponSkinsModule (all entries) ---")
        for k, v in pairs(weaponSkinsModule) do
            if type(v) == "table" then
                local sub = {}
                for k2, v2 in pairs(v) do
                    sub[#sub + 1] = tostring(k2) .. "=" .. tostring(v2) .. "(" .. type(v2) .. ")"
                end
                add("  " .. tostring(k) .. ": { " .. table.concat(sub, "; ") .. " }")
            else
                add("  " .. tostring(k) .. " = " .. tostring(v) .. " (" .. type(v) .. ")")
            end
        end
        add("")
    end
    add("--- KNIFE_ANIMS known ---")
    for k, v in pairs(KNIFE_ANIMS) do
        add("  " .. tostring(k) .. " anim=" .. tostring(v.Anim) .. " sound=" .. tostring(v.Sound))
    end
    add("")

    local character = LocalPlayer.Character
    if not character then
        add("NO CHARACTER")
    else
        add("--- CHARACTER " .. character.Name .. " ---")
        for _, c in ipairs(character:GetChildren()) do
            add("  [" .. c.ClassName .. "] " .. c.Name)
        end
        local humanoid = character:FindFirstChildOfClass("Humanoid")
        local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
        if animator then
            add("--- Playing animation tracks ---")
            for _, t in ipairs(animator:GetPlayingAnimationTracks()) do
                add("  " .. t.Name .. " id=" .. t.Animation.AnimationId)
            end
        end
        local animate = character:FindFirstChild("Animate")
        if animate then
            add("--- Animate script anims ---")
            for _, d in ipairs(animate:GetDescendants()) do
                if d:IsA("Animation") then
                    add("  " .. tostring(d.Parent and d.Parent.Name) .. ": " .. d.AnimationId)
                end
            end
        end
        add("")
        for _, tool in ipairs(character:GetChildren()) do
            if tool:IsA("Tool") then
                add("--- TOOL [" .. tool.Name .. "] ---")
                pcall(function() add("Grip: " .. tostring(tool.Grip)) end)
                add("RequiresHandle=" .. tostring(tool.RequiresHandle))
                pcall(function()
                    local attrs = tool:GetAttributes()
                    for k, v in pairs(attrs) do
                        add("  toolattr " .. tostring(k) .. " (" .. typeof(v) .. ") = " .. tostring(v))
                    end
                end)
                local tsel = selectionFor(tool)
                if tsel and tsel ~= "Default" then
                    add("SelectedSkin: " .. tostring(tsel))
                    if tool.Name == "[Knife]" or norm(tool.Name) == "knife" then
                        local srcD = getKnifeModel(tsel)
                        if srcD then
                            add("SkinSource: " .. srcD.ClassName
                                .. " size=" .. (srcD:IsA("BasePart") and tostring(srcD.Size) or "-")
                                .. " cf=" .. (srcD:IsA("BasePart") and tostring(srcD.CFrame) or tostring(srcD:GetPivot())))
                            pcall(function()
                                for k, v in pairs(srcD:GetAttributes()) do
                                    add("  skinattr " .. tostring(k) .. " (" .. typeof(v) .. ") = " .. tostring(v))
                                end
                            end)
                            for _, cc in ipairs(srcD:GetChildren()) do
                                local ex = ""
                                if cc:IsA("BasePart") then
                                    ex = " size=" .. tostring(cc.Size) .. " cf=" .. tostring(cc.CFrame)
                                end
                                add("  skinchild [" .. cc.ClassName .. "] " .. cc.Name .. ex)
                            end
                            add("SkinAnim: " .. tostring(findSkinAnim(tsel)))
                        else
                            add("SkinSource: NIL")
                        end
                    end
                    dumpSkinAssetsDeep(tsel, "  ")
                end
                for _, c in ipairs(tool:GetDescendants()) do
                    local extra = ""
                    if c:IsA("BasePart") then
                        extra = " size=" .. tostring(c.Size) .. " cf=" .. tostring(c.CFrame) .. " transp=" .. tostring(c.Transparency)
                    elseif c:IsA("Sound") then
                        extra = " id=" .. tostring(c.SoundId) .. " vol=" .. tostring(c.Volume)
                    elseif c:IsA("Motor6D") or c:IsA("Weld") then
                        extra = " P0=" .. (c.Part0 and c.Part0.Name or "?") .. " P1=" .. (c.Part1 and c.Part1.Name or "?") .. " C0=" .. tostring(c.C0) .. " C1=" .. tostring(c.C1)
                    end
                    add("  [" .. c.ClassName .. "] " .. c.Name .. extra)
                end
                local st = toolState[tool]
                if st then
                    add("  toolState: skinNorm=" .. tostring(st.skinNorm) .. " clones=" .. #st.clones .. " welds=" .. #st.welds
                        .. " rel=" .. tostring(st.rel) .. " target=" .. tostring(st.target))
                    if type(st.trace) == "table" then
                        for _, tline in ipairs(st.trace) do
                            add("  cloneTrace " .. tline)
                        end
                    end
                end
                add("")
            end
        end

        local backpack = LocalPlayer:FindFirstChild("Backpack")
        if backpack then
            add("--- BACKPACK tools ---")
            for _, t in ipairs(backpack:GetChildren()) do
                if t:IsA("Tool") then
                    add("  [" .. t.Name .. "] sel=" .. tostring(selectionFor(t)))
                end
            end
            add("")
        end
    end

    return table.concat(lines, "\n")
end
DUMP_BUILDERS["FULL Diagnostics"] = dumpFullDiag
skinTab:AddButton("Copy FULL Diagnostics", function()
    local text = dumpFullDiag()
    if setclipboard then setclipboard(text) end
    print(text)
    setStatus("FULL diagnostics copied - paste in chat")
end)

local function dumpAllKnifeAssets()
    local function r3(n) return math.floor(n * 1000 + 0.5) / 1000 end
    local function v3s(v) return r3(v.X) .. "," .. r3(v.Y) .. "," .. r3(v.Z) end
    local function rankStr(size)
        local t = { { size.X, "X" }, { size.Y, "Y" }, { size.Z, "Z" } }
        table.sort(t, function(a, b)
            if a[1] ~= b[1] then return a[1] > b[1] end
            return a[2] < b[2]
        end)
        return t[1][2] .. ">" .. t[2][2] .. ">" .. t[3][2]
    end
    local lines = {}
    local function add(s) lines[#lines + 1] = tostring(s) end
    add("===== VAVILON ALL-KNIFE ASSETS " .. tostring(VavilonUI.Version) .. " =====")
    local storage = skinAssets and skinAssets:FindFirstChild("SkinScriptsStorage")
    local ksa = skinAssets and skinAssets:FindFirstChild("KnifeSkinAnimation")
    if knivesFolder then
        local kids = knivesFolder:GetChildren()
        add("--- KNIVES (" .. #kids .. ") ---")
        for _, src in ipairs(kids) do
            local sizeStr = "-"
            if src:IsA("BasePart") then sizeStr = v3s(src.Size) end
            add("KNIFE " .. src.Name .. " cls=" .. src.ClassName .. " size=" .. sizeStr)
            if src:IsA("BasePart") then
                pcall(function()
                    local eff = assemblyAxisSizes(src)
                    if eff then add("  axes=" .. rankStr(eff)) end
                end)
            end
            for _, d in ipairs(src:GetDescendants()) do
                if d:IsA("BasePart") then
                    pcall(function()
                        local srcCF = src:IsA("BasePart") and src.CFrame or src:GetPivot()
                        local rel = srcCF:ToObjectSpace(d.CFrame)
                        add("  + " .. d.Name .. " cls=" .. d.ClassName .. " size=" .. v3s(d.Size) .. " rel=" .. tostring(rel))
                    end)
                end
            end
            local n = norm(src.Name)
            local stModels, stAnims, stSounds, srcSounds = {}, {}, {}, {}
            for _, d in ipairs(src:GetDescendants()) do
                if d:IsA("Sound") then srcSounds[#srcSounds + 1] = d.Name .. ":" .. d.SoundId end
            end
            if storage then
                for _, f in ipairs(storage:GetChildren()) do
                    if f:IsA("Folder") and norm(f.Name) == n then
                        for _, m in ipairs(f:GetChildren()) do
                            if m:IsA("Model") then stModels[#stModels + 1] = m.Name end
                        end
                        for _, a in ipairs(f:GetDescendants()) do
                            if a:IsA("Animation") then stAnims[#stAnims + 1] = a.Name .. ":" .. a.AnimationId end
                            if a:IsA("Sound") then stSounds[#stSounds + 1] = a.Name .. ":" .. a.SoundId end
                        end
                    end
                end
            end
            local ksaId = "-"
            if ksa then
                local node = ksa:FindFirstChild(src.Name)
                if not node then
                    for _, c in ipairs(ksa:GetChildren()) do
                        if norm(c.Name) == n then
                            node = c
                            break
                        end
                    end
                end
                if node then
                    if node:IsA("Animation") then ksaId = node.AnimationId
                    elseif node:IsA("StringValue") and node.Value ~= "" then ksaId = node.Value
                    else
                        for _, a in ipairs(node:GetDescendants()) do
                            if a:IsA("Animation") then ksaId = a.AnimationId break end
                        end
                    end
                end
            end
            add("  storage=models[" .. table.concat(stModels, ",") .. "] anims[" .. table.concat(stAnims, ",") .. "] sounds[" .. table.concat(stSounds, ",") .. "] srcsounds[" .. table.concat(srcSounds, ",") .. "] ksa=" .. ksaId)
        end
    end
    return table.concat(lines, "\n")
end
DUMP_BUILDERS["ALL Knife Assets"] = dumpAllKnifeAssets
skinTab:AddButton("Copy ALL Knife Assets (one-time)", function()
    local text = dumpAllKnifeAssets()
    if setclipboard then setclipboard(text) end
    print(text)
    setStatus("ALL knife assets copied (" .. #text .. " bytes)")
end)

local function dumpAllGunAssets()
    local function r3(n) return math.floor(n * 1000 + 0.5) / 1000 end
    local function v3s(v) return r3(v.X) .. "," .. r3(v.Y) .. "," .. r3(v.Z) end
    local lines = {}
    local function add(s) lines[#lines + 1] = tostring(s) end
    add("===== VAVILON ALL-GUN ASSETS " .. tostring(VavilonUI.Version) .. " =====")
    if meshesFolder then
        local kids = meshesFolder:GetChildren()
        add("--- GUN MESH FOLDERS (" .. #kids .. ") ---")
        for _, f in ipairs(kids) do
            local parts = {}
            for _, d in ipairs(f:GetDescendants()) do
                if d:IsA("BasePart") then parts[#parts + 1] = d.Name .. "[" .. v3s(d.Size) .. "]" end
            end
            add("GMESH " .. f.Name .. ": " .. table.concat(parts, " | "))
        end
    end
    local storage = skinAssets and skinAssets:FindFirstChild("SkinScriptsStorage")
    if storage then
        local kids = storage:GetChildren()
        add("--- STORAGE FOLDERS (" .. #kids .. ") ---")
        for _, f in ipairs(kids) do
            if f:IsA("Folder") then
                local models, anims, sounds = {}, {}, {}
                for _, m in ipairs(f:GetChildren()) do
                    if m:IsA("Model") then models[#models + 1] = m.Name end
                end
                for _, a in ipairs(f:GetDescendants()) do
                    if a:IsA("Animation") then anims[#anims + 1] = a.Name .. ":" .. a.AnimationId end
                    if a:IsA("Sound") then sounds[#sounds + 1] = a.Name .. ":" .. a.SoundId end
                end
                add("GSTORE " .. f.Name .. ": models[" .. table.concat(models, ",") .. "] anims[" .. table.concat(anims, ",") .. "] sounds[" .. table.concat(sounds, ",") .. "]")
            end
        end
    end
    return table.concat(lines, "\n")
end
local function dumpAllWeaponAssets()
    local lines = {}
    local function add(value) lines[#lines + 1] = tostring(value) end
    local function fullName(inst)
        local ok, value = pcall(function() return inst:GetFullName() end)
        return ok and value or inst.Name
    end
    local function dumpTree(root, label)
        if not root then
            add("--- " .. label .. ": MISSING ---")
            return
        end
        add("--- " .. label .. " ---")
        local nodes = { root }
        for _, inst in ipairs(root:GetDescendants()) do
            nodes[#nodes + 1] = inst
        end
        table.sort(nodes, function(a, b)
            return fullName(a):lower() < fullName(b):lower()
        end)
        for _, inst in ipairs(nodes) do
            local path = fullName(inst)
            if inst:IsA("Sound") then
                add("SOUND " .. path .. " id=" .. tostring(inst.SoundId)
                    .. " volume=" .. tostring(inst.Volume) .. " speed=" .. tostring(inst.PlaybackSpeed))
            elseif inst:IsA("Animation") then
                add("ANIMATION " .. path .. " id=" .. tostring(inst.AnimationId))
            elseif inst:IsA("StringValue") and inst.Value ~= "" then
                add("STRING " .. path .. " value=" .. tostring(inst.Value))
            elseif inst:IsA("MeshPart") then
                add("MESH " .. path .. " mesh=" .. tostring(inst.MeshId)
                    .. " texture=" .. tostring(inst.TextureID) .. " size=" .. tostring(inst.Size))
            elseif inst:IsA("SpecialMesh") then
                add("SPECIALMESH " .. path .. " mesh=" .. tostring(inst.MeshId)
                    .. " texture=" .. tostring(inst.TextureId))
            elseif inst:IsA("SurfaceAppearance") then
                add("SURFACE " .. path .. " color=" .. tostring(inst.ColorMap)
                    .. " normal=" .. tostring(inst.NormalMap)
                    .. " roughness=" .. tostring(inst.RoughnessMap)
                    .. " metalness=" .. tostring(inst.MetalnessMap))
            elseif inst:IsA("Decal") or inst:IsA("Texture") then
                add("TEXTURE " .. path .. " id=" .. tostring(inst.Texture))
            elseif inst:IsA("ParticleEmitter") or inst:IsA("Beam") or inst:IsA("Trail") then
                add("EFFECT " .. path .. " texture=" .. tostring(inst.Texture))
            elseif inst:IsA("Motor6D") then
                add("MOTOR " .. path .. " P0=" .. tostring(inst.Part0 and inst.Part0.Name)
                    .. " P1=" .. tostring(inst.Part1 and inst.Part1.Name)
                    .. " C0=" .. tostring(inst.C0) .. " C1=" .. tostring(inst.C1))
            end
        end
    end

    add("===== VAVILON ALL WEAPON ASSETS " .. tostring(VavilonUI.Version) .. " =====")
    dumpTree(skinModules, "ReplicatedStorage/SkinModules")
    dumpTree(skinAssets, "ReplicatedStorage/SkinAssets")

    local function dumpAssetTable(value, path, depth, visited)
        if depth > 8 or type(value) ~= "table" or visited[value] then return end
        visited[value] = true
        local keys = {}
        for key in pairs(value) do keys[#keys + 1] = key end
        table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
        for _, key in ipairs(keys) do
            local child = value[key]
            local childPath = path .. "/" .. tostring(key)
            if type(child) == "string" then
                if child:find("rbxasset", 1, true) or child:match("^%d+$") then
                    add("MODULE_ASSET " .. childPath .. "=" .. child)
                end
            elseif type(child) == "table" then
                dumpAssetTable(child, childPath, depth + 1, visited)
            end
        end
    end
    if type(weaponSkinsModule) == "table" then
        add("--- SkinModules module asset references ---")
        dumpAssetTable(weaponSkinsModule, "SkinModules", 0, {})
    else
        add("--- SkinModules module table: MISSING ---")
    end
    return table.concat(lines, "\n")
end
DUMP_BUILDERS["ALL Weapon Assets"] = dumpAllWeaponAssets
skinTab:AddButton("Copy ALL Weapon Assets", function()
    local text = dumpAllWeaponAssets()
    if setclipboard then setclipboard(text) end
    print(text)
    setStatus("All weapon asset references copied (" .. #text .. " bytes)")
end)
DUMP_BUILDERS["ALL Gun Assets"] = dumpAllGunAssets
skinTab:AddButton("Copy ALL Gun Assets (one-time)", function()
    local text = dumpAllGunAssets()
    if setclipboard then setclipboard(text) end
    print(text)
    setStatus("ALL gun assets copied (" .. #text .. " bytes)")
end)

local function dumpSkinRefs()
    local lines = {}
    local n = 0
    for k, v in pairs(SKIN_REFERENCE_CFRAMES) do
        n = n + 1
        lines[#lines + 1] = tostring(k) .. " = CFrame.new(" .. tostring(v) .. ")"
    end
    return "VAVILON SKIN REFS " .. tostring(VavilonUI.Version) .. " (" .. n .. ")\n" .. table.concat(lines, "\n"), n
end
DUMP_BUILDERS["Captured Skin References"] = dumpSkinRefs
skinTab:AddButton("Copy Captured Skin References", function()
    local text, n = dumpSkinRefs()
    if setclipboard then setclipboard(text) end
    print(text)
    setStatus("Captured " .. n .. " skin references copied")
end)

local function dumpEngineSource()
    local lines = {}
    local function add(s) lines[#lines + 1] = tostring(s) end
    add("===== VAVILON SKIN ENGINE SOURCE " .. tostring(VavilonUI.Version) .. " =====")
    local targets = {}
    local sf = skinAssets and skinAssets:FindFirstChild("SkinsFunctionality")
    if sf then targets[#targets + 1] = { "SkinAssets/SkinsFunctionality", sf } end
    local reload = skinAssets and skinAssets:FindFirstChild("SkinReloadModule")
    local candy = reload and reload:FindFirstChild("Candy")
    if candy then targets[#targets + 1] = { "SkinAssets/SkinReloadModule/Candy", candy } end
    local sm = ReplicatedStorage and ReplicatedStorage:FindFirstChild("SkinModules")
    if sm then targets[#targets + 1] = { "ReplicatedStorage/SkinModules", sm } end
    if ReplicatedStorage then
        for _, name in ipairs({ "MainModule", "RemoteFunction" }) do
            local m = ReplicatedStorage:FindFirstChild(name)
            if m and m:IsA("ModuleScript") then targets[#targets + 1] = { "ReplicatedStorage/" .. name, m } end
        end
    end
    for _, t in ipairs(targets) do
        local label, node = t[1], t[2]
        local ok, source = pcall(function() return node.Source end)
        local len = ok and source and #source or -1
        add("--- " .. label .. " [" .. node.ClassName .. "] SourceLen=" .. tostring(len) .. " ---")
        if ok and source and #source > 0 then
            add(source)
        else
            add("(source not readable)")
        end
    end
    return table.concat(lines, "\n")
end
DUMP_BUILDERS["Skin Engine Source"] = dumpEngineSource
skinTab:AddButton("Copy Skin Engine Source", function()
    local text = dumpEngineSource()
    if setclipboard then setclipboard(text) end
    print("SKIN ENGINE SOURCE len=" .. #text)
    setStatus("Skin engine source copied (" .. #text .. " bytes)")
end)

local function dumpDeepDiag()
    local character = LocalPlayer.Character
    local function r3(n) return math.floor(n * 1000 + 0.5) / 1000 end
    local function v3s(v) return r3(v.X) .. "," .. r3(v.Y) .. "," .. r3(v.Z) end
    local lines = {}
    local function add(s) lines[#lines + 1] = tostring(s) end
    add("===== VAVILON DEEP DUMP " .. tostring(VavilonUI.Version) .. " =====")
    add("PlacementMode=" .. tostring(SkinState.KnifePlacement) .. " StorageExtras=" .. tostring(SkinState.StorageExtras) .. " SkinsEnabled=" .. tostring(SkinState.Enabled) .. " PlayAnims=" .. tostring(SkinState.PlayAnims))
    local selParts = {}
    for k, v in pairs(SkinState.Selection) do selParts[#selParts + 1] = k .. " = " .. tostring(v) end
    table.sort(selParts)
    add("Selection: " .. table.concat(selParts, " | "))
    local gripParts = {}
    for k, v in pairs(USER_KNIFE_OFFSETS) do gripParts[#gripParts + 1] = k .. ": " .. table.concat(v, ", ") end
    table.sort(gripParts)
    add("UserGrips(" .. #gripParts .. "): " .. table.concat(gripParts, " | "))
    local skinName = SkinState.Selection["[Knife]"] or "Default"
    local skinNorm = norm(skinName)
    add("Skin: " .. skinName .. " (norm=" .. skinNorm .. ")")
    add("KNIFE_ANIMS entry: " .. (KNIFE_ANIMS[skinNorm] and ("anim=" .. tostring(KNIFE_ANIMS[skinNorm].Anim) .. " sound=" .. tostring(KNIFE_ANIMS[skinNorm].Sound)) or "-"))
    pcall(function() add("findSkinAnim: " .. tostring(findSkinAnim(skinNorm))) end)

    local tool = character and character:FindFirstChild("[Knife]")
    if not tool then
        for _, t in ipairs(LocalPlayer.Backpack:GetChildren()) do
            if t:IsA("Tool") and t.Name == "[Knife]" then
                tool = t
                break
            end
        end
    end
    local defaultPart = tool and findDefaultPart(tool)
    if tool then
        add("--- TOOL [" .. tool.Name .. "] every instance (" .. #tool:GetDescendants() + 1 .. ") ---")
        pcall(function() add("  Grip=" .. tostring(tool.Grip) .. " RequiresHandle=" .. tostring(tool.RequiresHandle)) end)
        local function dumpInst(d, depth)
            local pad = string.rep("  ", depth)
            local line = pad .. d.Name .. " [" .. d.ClassName .. "]"
            if d:IsA("BasePart") then
                line = line .. " size=" .. v3s(d.Size) .. " transp=" .. tostring(d.Transparency) .. " color=" .. tostring(d.Color)
                if defaultPart then
                    pcall(function() line = line .. " relDefault=" .. tostring(defaultPart.CFrame:ToObjectSpace(d.CFrame)) end)
                end
            end
            if d:IsA("Sound") then line = line .. " id=" .. tostring(d.SoundId) .. " vol=" .. tostring(d.Volume) .. " pitch=" .. tostring(d.PlaybackSpeed) .. " looped=" .. tostring(d.Looped) .. " playing=" .. tostring(d.IsPlaying) end
            if d:IsA("Animation") then line = line .. " id=" .. tostring(d.AnimationId) end
            if d:IsA("ParticleEmitter") then line = line .. " tex=" .. tostring(d.Texture) .. " rate=" .. tostring(d.Rate) end
            if d:IsA("Weld") or d:IsA("WeldConstraint") or d:IsA("Motor6D") then
                line = line .. " P0=" .. (d.Part0 and d.Part0.Name or "-") .. " P1=" .. (d.Part1 and d.Part1.Name or "-")
                if d:IsA("Weld") or d:IsA("Motor6D") then line = line .. " C0=" .. tostring(d.C0) .. " C1=" .. tostring(d.C1) end
            end
            if d:IsA("Attachment") then line = line .. " pos=" .. v3s(d.Position) end
            add(line)
            pcall(function()
                for an, av in pairs(d:GetAttributes()) do
                    add(pad .. "  attr " .. an .. " (" .. typeof(av) .. ") = " .. tostring(av))
                end
            end)
            for _, c in ipairs(d:GetChildren()) do
                dumpInst(c, depth + 1)
            end
        end
        dumpInst(tool, 1)
        if toolState[tool] then
            local st = toolState[tool]
            add("--- VAVILON STATE for [Knife] ---")
            add("  skinNorm=" .. tostring(st.skinNorm) .. " rel=" .. tostring(st.rel) .. " target=" .. tostring(st.target))
            add("  clones=" .. #st.clones .. " welds=" .. #st.welds .. " tracks=" .. #st.tracks .. " sounds=" .. #st.sounds)
            for _, s in ipairs(st.sounds) do
                pcall(function()
                    local sp = s.Parent
                    add("  sound id=" .. tostring(s.SoundId) .. " parent=" .. (sp and sp:GetFullName() or "nil")
                        .. " playing=" .. tostring(s.IsPlaying) .. " loaded=" .. tostring(s.IsLoaded)
                        .. " len=" .. string.format("%.2f", s.TimeLength))
                end)
            end
            for _, c in ipairs(st.clones) do
                add("  clone " .. c.Name .. " [" .. c.ClassName .. "] parent=" .. (c.Parent and c.Parent.Name or "nil"))
            end
            for _, w in ipairs(st.welds) do
                add("  weld P0=" .. (w.Part0 and w.Part0.Name or "-") .. " P1=" .. (w.Part1 and w.Part1.Name or "-") .. (w:IsA("Weld") and (" C0=" .. tostring(w.C0) .. " C1=" .. tostring(w.C1)) or ""))
            end
            for _, t in ipairs(st.tracks) do
                add("  track " .. t.Name .. " id=" .. (t.Animation and t.Animation.AnimationId or "-") .. " looped=" .. tostring(t.Looped))
            end
        end
    else
        add("--- TOOL: [Knife] not found (neither held nor in backpack) ---")
    end

    if character then
        add("--- CHARACTER arm chain ---")
        for _, nm in ipairs({ "RightHand", "Right Arm", "RightLowerArm", "RightUpperArm" }) do
            local part = character:FindFirstChild(nm)
            if part then
                add("  " .. part.Name .. " [" .. part.ClassName .. "]")
                for _, d in ipairs(part:GetDescendants()) do
                    local line = "    + " .. d.Name .. " [" .. d.ClassName .. "]"
                    if d:IsA("Attachment") then line = line .. " pos=" .. v3s(d.Position) end
                    if d:IsA("Motor6D") or d:IsA("Weld") or d:IsA("WeldConstraint") then
                        line = line .. " P0=" .. (d.Part0 and d.Part0.Name or "-") .. " P1=" .. (d.Part1 and d.Part1.Name or "-")
                        if d:IsA("Motor6D") or d:IsA("Weld") then line = line .. " C0=" .. tostring(d.C0) .. " C1=" .. tostring(d.C1) end
                    end
                    if d:IsA("Sound") then line = line .. " id=" .. tostring(d.SoundId) end
                    add(line)
                end
            end
        end
        local hum = character:FindFirstChildOfClass("Humanoid")
        local animator = hum and hum:FindFirstChildOfClass("Animator")
        if animator then
            for _, t in ipairs(animator:GetPlayingAnimationTracks()) do
                add("  playing " .. t.Name .. " id=" .. t.Animation.AnimationId .. " looped=" .. tostring(t.Looped) .. " speed=" .. r3(t.Speed))
            end
        end
    end

    local srcNode = nil
    if knivesFolder then
        srcNode = knivesFolder:FindFirstChild(skinName)
        if not srcNode then
            for _, c in ipairs(knivesFolder:GetChildren()) do
                if norm(c.Name) == skinNorm then
                    srcNode = c
                    break
                end
            end
        end
    end
    if srcNode then
        add("--- SOURCE: SkinModules/Knives/" .. srcNode.Name .. " every instance (" .. #srcNode:GetDescendants() + 1 .. ") ---")
        local srcCF = srcNode:IsA("BasePart") and srcNode.CFrame or srcNode:GetPivot()
        local function dumpSrc(d, depth)
            local pad = string.rep("  ", depth)
            local line = pad .. d.Name .. " [" .. d.ClassName .. "]"
            if d:IsA("BasePart") then
                line = line .. " size=" .. v3s(d.Size) .. " transp=" .. tostring(d.Transparency) .. " color=" .. tostring(d.Color) .. " rel=" .. tostring(srcCF:ToObjectSpace(d.CFrame))
            end
            if d:IsA("Sound") then line = line .. " id=" .. tostring(d.SoundId) .. " vol=" .. tostring(d.Volume) end
            if d:IsA("Animation") then line = line .. " id=" .. tostring(d.AnimationId) end
            if d:IsA("ParticleEmitter") then line = line .. " tex=" .. tostring(d.Texture) end
            if d:IsA("Weld") or d:IsA("WeldConstraint") or d:IsA("Motor6D") then
                line = line .. " P0=" .. (d.Part0 and d.Part0.Name or "-") .. " P1=" .. (d.Part1 and d.Part1.Name or "-")
                if d:IsA("Weld") or d:IsA("Motor6D") then line = line .. " C0=" .. tostring(d.C0) .. " C1=" .. tostring(d.C1) end
            end
            add(line)
            for _, c in ipairs(d:GetChildren()) do
                dumpSrc(c, depth + 1)
            end
        end
        dumpSrc(srcNode, 1)
    else
        add("--- SOURCE: no model in SkinModules/Knives for " .. skinName)
    end

    local storage = skinAssets and skinAssets:FindFirstChild("SkinScriptsStorage")
    local stF = nil
    if storage then
        for _, c in ipairs(storage:GetChildren()) do
            if c:IsA("Folder") and norm(c.Name) == skinNorm then
                stF = c
                break
            end
        end
    end
    if stF then
        add("--- STORAGE: SkinScriptsStorage/" .. stF.Name .. " every instance (" .. #stF:GetDescendants() .. ") ---")
        local rootModel = stF:FindFirstChildWhichIsA("Model", true)
        local rootCF = nil
        if rootModel then rootCF = rootModel:GetPivot() end
        local function dumpSt(d, depth)
            local pad = string.rep("  ", depth)
            local line = pad .. d.Name .. " [" .. d.ClassName .. "]"
            if d:IsA("BasePart") then
                line = line .. " size=" .. v3s(d.Size) .. " transp=" .. tostring(d.Transparency) .. " color=" .. tostring(d.Color)
                if rootCF then
                    pcall(function() line = line .. " rel=" .. tostring(rootCF:ToObjectSpace(d.CFrame)) end)
                end
            end
            if d:IsA("Animation") then line = line .. " id=" .. tostring(d.AnimationId) end
            if d:IsA("Sound") then line = line .. " id=" .. tostring(d.SoundId) .. " vol=" .. tostring(d.Volume) .. " looped=" .. tostring(d.Looped) end
            if d:IsA("ParticleEmitter") then line = line .. " tex=" .. tostring(d.Texture) end
            if d:IsA("Weld") or d:IsA("WeldConstraint") or d:IsA("Motor6D") then
                line = line .. " P0=" .. (d.Part0 and d.Part0.Name or "-") .. " P1=" .. (d.Part1 and d.Part1.Name or "-")
                if d:IsA("Weld") or d:IsA("Motor6D") then line = line .. " C0=" .. tostring(d.C0) .. " C1=" .. tostring(d.C1) end
            end
            add(line)
            for _, c in ipairs(d:GetChildren()) do
                dumpSt(c, depth + 1)
            end
        end
        for _, c in ipairs(stF:GetChildren()) do
            dumpSt(c, 1)
        end
    else
        add("--- STORAGE: no SkinScriptsStorage folder for " .. skinNorm)
    end

    local ksa = skinAssets and skinAssets:FindFirstChild("KnifeSkinAnimation")
    if ksa then
        local node = ksa:FindFirstChild(skinName)
        if not node then
            for _, c in ipairs(ksa:GetChildren()) do
                if norm(c.Name) == skinNorm then
                    node = c
                    break
                end
            end
        end
        if node then
            local head = "  " .. node.Name .. " [" .. node.ClassName .. "]"
            if node:IsA("Animation") then head = head .. " id=" .. node.AnimationId end
            if node:IsA("StringValue") then head = head .. " value=" .. node.Value end
            add("--- KSA node ---")
            add(head)
            for _, d in ipairs(node:GetDescendants()) do
                if d:IsA("Animation") then add("  + " .. d.Name .. " id=" .. d.AnimationId)
                elseif d:IsA("Sound") then add("  + " .. d.Name .. " sound=" .. d.SoundId) end
            end
        else
            add("--- KSA node: none for " .. skinNorm)
        end
    end

    local ssFolder = skinAssets and skinAssets:FindFirstChild("SkinScripts")
    if ssFolder then
        local sc = ssFolder:FindFirstChild(skinName)
        if not sc then
            for _, c in ipairs(ssFolder:GetChildren()) do
                if norm(c.Name) == skinNorm then
                    sc = c
                    break
                end
            end
        end
        if sc then
            local len = 0
            pcall(function() len = #sc.Source end)
            add("--- SKINSCRIPT " .. sc.Name .. " cls=" .. sc.ClassName .. " Disabled=" .. tostring(sc.Disabled) .. " RunContext=" .. tostring(sc.RunContext) .. " SourceLen=" .. len)
        else
            add("--- SKINSCRIPT: none for " .. skinName)
        end
    end

    local srm = skinAssets and skinAssets:FindFirstChild("SkinReloadModule")
    if srm then
        add("--- SkinReloadModule (" .. #srm:GetChildren() .. " children) ---")
        for _, c in ipairs(srm:GetChildren()) do
            local len = 0
            pcall(function() len = #c.Source end)
            add("  " .. c.Name .. " [" .. c.ClassName .. "] SourceLen=" .. len)
        end
    end

    if skinAssets then
        add("--- SkinAssets ALL Sounds ---")
        for _, s in ipairs(skinAssets:GetDescendants()) do
            if s:IsA("Sound") then
                add("  " .. s.Name .. " [parent=" .. (s.Parent and s.Parent.Name or "?") .. "] id=" .. tostring(s.SoundId) .. " vol=" .. tostring(s.Volume) .. " looped=" .. tostring(s.Looped))
            end
        end
    end

    return table.concat(lines, "\n")
end
DUMP_BUILDERS["DEEP Dump"] = dumpDeepDiag
skinTab:AddButton("Copy DEEP Dump (current skin)", function()
    local text = dumpDeepDiag()
    if setclipboard then setclipboard(text) end
    print(text)
    setStatus("DEEP dump copied (" .. #text .. " bytes)")
end)

local function verifyToolPlacement(tool, force)
    local character = LocalPlayer.Character
    if not character or tool.Parent ~= character then return nil end
    local st = toolState[tool]
    if not (st and st.skinNorm and st.skinName and st.pivotRelDefault and st.clones and st.clones[1] and st.clones[1].Parent) then return nil end
    if not force and st.lastFix and os.clock() - st.lastFix < 3 then return nil end
    local defaultPart = findDefaultPart(tool)
    if not (defaultPart and defaultPart:IsA("BasePart")) then return nil end
    local expected = defaultPart.CFrame * st.pivotRelDefault
    local okA, actual = pcall(function()
        local cl = st.clones[1]
        return cl:IsA("BasePart") and cl.CFrame or cl:GetPivot()
    end)
    if not (okA and actual) then return nil end
    local okD, diff = pcall(function() return expected:ToObjectSpace(actual) end)
    if not (okD and diff) then return nil end
    local posErr = diff.Position.Magnitude
    local rx, ry, rz = diff:ToEulerAnglesXYZ()
    local angErr = math.deg(math.sqrt(rx * rx + ry * ry + rz * rz))
    if posErr > 0.15 or angErr > 5 then
        st.lastFix = os.clock()
        setStatus("VERIFY [Knife]: " .. tostring(st.skinName) .. " drift "
            .. string.format("%.2f stud / %.1f deg", posErr, angErr) .. " - reapplying")
        pcall(applyKnifeSkin, tool, st.skinName)
    end
    return st.skinName, posErr, angErr
end

local function verifyAllPlacements(force)
    local character = LocalPlayer.Character
    if not character then return {} end
    local report = {}
    for _, tool in ipairs(character:GetChildren()) do
        if tool:IsA("Tool") and (tool.Name == "[Knife]" or norm(tool.Name) == "knife") then
            local name, posErr, angErr = verifyToolPlacement(tool, force)
            if name then
                report[#report + 1] = name .. ": " .. string.format("%.2f stud / %.1f deg", posErr, angErr)
            end
        end
    end
    return report
end

task.spawn(function()
    while true do
        task.wait(3)
        if SkinState.Enabled and SkinState.AutoFixPlacement then
            pcall(verifyAllPlacements, false)
        end
    end
end)

local function dumpPlacementMatrix()
    local function r3(n) return math.floor(n * 1000 + 0.5) / 1000 end
    local function v3s(v) return r3(v.X) .. "," .. r3(v.Y) .. "," .. r3(v.Z) end
    local function rankStr(size)
        local t = { { size.X, "X" }, { size.Y, "Y" }, { size.Z, "Z" } }
        table.sort(t, function(a, b)
            if a[1] ~= b[1] then return a[1] > b[1] end
            return a[2] < b[2]
        end)
        return t[1][2] .. ">" .. t[2][2] .. ">" .. t[3][2]
    end
    local lines = {}
    local function add(s) lines[#lines + 1] = tostring(s) end
    add("===== VAVILON PLACEMENT MATRIX " .. tostring(VavilonUI.Version) .. " =====")
    add("PlacementMode: " .. tostring(SkinState.KnifePlacement) .. " StorageExtras: " .. tostring(SkinState.StorageExtras))
    if not knivesFolder then
        add("SkinModules/Knives not found")
        return table.concat(lines, "\n")
    end
    local list = knivesFolder:GetChildren()
    table.sort(list, function(a, b) return a.Name:lower() < b.Name:lower() end)
    add("--- KNIVES (" .. #list .. ") computed placement vs source data ---")
    for _, src in ipairs(list) do
        local n = norm(src.Name)
        local axes = "-"
        pcall(function()
            if src:IsA("BasePart") then axes = rankStr(src.Size) end
        end)
        local fine = KNIFE_FINE_OFFSETS[n]
        local ref = SKIN_REFERENCE_CFRAMES[n]
        local ka = KNIFE_ANIMS[n]
        local sd = knifeSkinData(src.Name)
        local dataCF = (sd and typeof(sd.CFrame) == "CFrame") and v3s(sd.CFrame.Position) or nil
        local srcAttrs = {}
        pcall(function()
            for _, an in ipairs({ "CFrame", "Grip", "Offset", "Placement", "BonusSkinDisplayerCFrame" }) do
                local v = src:GetAttribute(an)
                if v ~= nil then srcAttrs[#srcAttrs + 1] = an .. "=" .. tostring(v) end
            end
        end)
        local parts = {}
        pcall(function()
            if src:IsA("BasePart") then
                parts[#parts + 1] = src.Name .. "[" .. v3s(src.Size) .. "]"
            end
            for _, d in ipairs(src:GetDescendants()) do
                if d:IsA("BasePart") then parts[#parts + 1] = d.Name .. "[" .. v3s(d.Size) .. "]" end
            end
        end)
        local storage = skinAssets and skinAssets:FindFirstChild("SkinScriptsStorage")
        local stModels, stAnims, stSounds = {}, {}, {}
        pcall(function()
            for _, c in ipairs(storage:GetChildren()) do
                if c:IsA("Folder") and norm(c.Name) == n then
                    for _, m in ipairs(c:GetChildren()) do
                        if m:IsA("Model") then stModels[#stModels + 1] = m.Name end
                    end
                    for _, a in ipairs(c:GetDescendants()) do
                        if a:IsA("Animation") then stAnims[#stAnims + 1] = a.Name .. ":" .. a.AnimationId end
                        if a:IsA("Sound") then stSounds[#stSounds + 1] = a.Name .. ":" .. a.SoundId end
                    end
                    break
                end
            end
        end)
        local scriptSfx = {}
        pcall(function()
            local root = skinAssets:FindFirstChild("SkinScripts")
            for _, c in ipairs(root:GetChildren()) do
                if norm(c.Name) == n then
                    for _, s in ipairs(c:GetDescendants()) do
                        if s:IsA("Sound") and s.SoundId ~= "" then scriptSfx[#scriptSfx + 1] = s.Name .. ":" .. s.SoundId end
                    end
                    break
                end
            end
        end)
        local ksaId = "-"
        pcall(function()
            local kroot = skinAssets:FindFirstChild("KnifeSkinAnimation")
            local node = kroot and kroot:FindFirstChild(src.Name)
            if node then
                if node:IsA("Animation") then ksaId = node.AnimationId
                elseif node:IsA("StringValue") and node.Value ~= "" then ksaId = node.Value end
            end
        end)
        add("K " .. src.Name .. " cls=" .. src.ClassName .. " axes=" .. axes
            .. " fine=" .. tostring(fine ~= nil) .. " ref=" .. tostring(ref ~= nil)
            .. " ka=" .. tostring(ka ~= nil) .. " dataCF=" .. tostring(dataCF))
        if #srcAttrs > 0 then add("   attrs: " .. table.concat(srcAttrs, " | ")) end
        add("   parts: " .. table.concat(parts, " | "))
        add("   ksa=" .. ksaId .. " storage=models[" .. table.concat(stModels, ",") .. "] anims[" .. table.concat(stAnims, ",") .. "] sounds[" .. table.concat(stSounds, ",") .. "]")
        add("   scriptsfx[" .. table.concat(scriptSfx, ",") .. "]")
    end
    local character = LocalPlayer.Character
    if character then
        add("--- APPLIED VERIFY (expected vs actual, source of truth = SkinModules/Knives + placement mode) ---")
        for _, tool in ipairs(character:GetChildren()) do
            if tool:IsA("Tool") then
                local st = toolState[tool]
                if st and st.skinNorm then
                    local defaultPart = findDefaultPart(tool)
                    if st.pivotRelDefault and defaultPart and st.clones[1] and st.clones[1].Parent then
                        local okV, diff = pcall(function()
                            local expected = defaultPart.CFrame * st.pivotRelDefault
                            local actual = st.clones[1]:IsA("BasePart") and st.clones[1].CFrame or st.clones[1]:GetPivot()
                            return expected:ToObjectSpace(actual)
                        end)
                        if okV and diff then
                            local rx, ry, rz = diff:ToEulerAnglesXYZ()
                            local ang = math.deg(math.sqrt(rx * rx + ry * ry + rz * rz))
                            add("  " .. tool.Name .. "/" .. tostring(st.skinName or st.skinNorm)
                                .. " posErr=" .. string.format("%.3f", diff.Position.Magnitude)
                                .. " angErr=" .. string.format("%.1f", ang)
                                .. ((diff.Position.Magnitude > 0.15 or ang > 5) and " DRIFT-NEEDS-FIX" or " OK"))
                        else
                            add("  " .. tool.Name .. "/" .. tostring(st.skinName or st.skinNorm) .. " verify failed")
                        end
                    else
                        add("  " .. tool.Name .. "/" .. tostring(st.skinName or st.skinNorm) .. " anchor/motor branch (no weld-verify)")
                    end
                end
            end
        end
    end
    return table.concat(lines, "\n")
end
local function dumpCompleteAssetRegistry()
    local lines = {}
    local function add(s) lines[#lines + 1] = tostring(s) end
    local function cfStr(cf)
        if typeof(cf) ~= "CFrame" then return tostring(cf) end
        local p = cf.Position
        local rx, ry, rz = cf:ToEulerAnglesXYZ()
        return string.format("pos(%.3f, %.3f, %.3f) rotDeg(%.1f, %.1f, %.1f)",
            p.X, p.Y, p.Z, math.deg(rx), math.deg(ry), math.deg(rz))
    end
    local function v3Str(v)
        return string.format("(%.3f, %.3f, %.3f)", v.X, v.Y, v.Z)
    end

    add("=================================================================")
    add("VAVILON COMPLETE ASSET & ANIMATION COLLECTOR v" .. tostring(VavilonUI.Version))
    add("=================================================================\n")

    local char = LocalPlayer.Character
    if char then
        add("--- [1] EQUIPPED TOOLS & HAND RIG ---")
        local rh = char:FindFirstChild("RightHand") or char:FindFirstChild("Right Arm")
        if rh then
            add("RightHand: " .. rh.Name .. " Size=" .. v3Str(rh.Size))
            for _, d in ipairs(rh:GetChildren()) do
                if d:IsA("Attachment") then
                    add("  HandAttachment: " .. d.Name .. " " .. cfStr(d.CFrame))
                elseif d:IsA("Motor6D") or d:IsA("Weld") then
                    add("  HandJoint [" .. d.ClassName .. "]: " .. d.Name
                        .. " P0=" .. tostring(d.Part0 and d.Part0.Name)
                        .. " P1=" .. tostring(d.Part1 and d.Part1.Name)
                        .. " C0=" .. cfStr(d.C0) .. " C1=" .. cfStr(d.C1))
                end
            end
        end
        for _, tool in ipairs(char:GetChildren()) do
            if tool:IsA("Tool") then
                add("TOOL: " .. tool.Name .. " Grip=" .. cfStr(tool.Grip))
                for _, d in ipairs(tool:GetDescendants()) do
                    if d:GetAttribute("_skinclone") ~= true then
                        if d:IsA("BasePart") then
                            add("  Part: " .. d:GetFullName() .. " Size=" .. v3Str(d.Size) .. " CF=" .. cfStr(d.CFrame))
                        elseif d:IsA("Attachment") then
                            add("  Attachment: " .. d:GetFullName() .. " CF=" .. cfStr(d.CFrame))
                        elseif d:IsA("Motor6D") or d:IsA("Weld") then
                            add("  Joint [" .. d.ClassName .. "]: " .. d.Name
                                .. " P0=" .. tostring(d.Part0 and d.Part0.Name)
                                .. " P1=" .. tostring(d.Part1 and d.Part1.Name)
                                .. " C0=" .. cfStr(d.C0) .. " C1=" .. cfStr(d.C1))
                        elseif d:IsA("Animation") then
                            add("  ToolAnim: " .. d.Name .. " -> " .. tostring(d.AnimationId))
                        end
                    end
                end
            end
        end
        add("")
    end

    add("--- [2] WEAPON SKINS MODULE DATA ---")
    if type(weaponSkinsModule) == "table" then
        local function dumpTbl(t, indent, seen)
            if seen[t] then return end
            seen[t] = true
            local keys = {}
            for k in pairs(t) do keys[#keys + 1] = k end
            table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
            for _, k in ipairs(keys) do
                local v = t[k]
                if type(v) == "table" then
                    add(indent .. tostring(k) .. " = {")
                    dumpTbl(v, indent .. "  ", seen)
                    add(indent .. "}")
                elseif typeof(v) == "CFrame" then
                    add(indent .. tostring(k) .. " = CFrame[" .. cfStr(v) .. "] raw=(" .. tostring(v) .. ")")
                else
                    add(indent .. tostring(k) .. " = " .. tostring(v) .. " (" .. typeof(v) .. ")")
                end
            end
        end
        dumpTbl(weaponSkinsModule, "  ", {})
    else
        add("  (weaponSkinsModule is nil)")
    end
    add("")

    add("--- [3] ALL KNIFE MODELS (SkinModules/Knives) ---")
    if knivesFolder then
        local list = knivesFolder:GetChildren()
        table.sort(list, function(a, b) return a.Name:lower() < b.Name:lower() end)
        for _, item in ipairs(list) do
            local rootCF = item:IsA("BasePart") and item.CFrame or (item:IsA("Model") and item:GetPivot() or CFrame.new())
            add("KNIFE_SKIN: " .. item.Name .. " [" .. item.ClassName .. "] RootCF=" .. cfStr(rootCF)
                .. (item:IsA("BasePart") and (" Size=" .. v3Str(item.Size)) or ""))
            for k, v in pairs(item:GetAttributes()) do
                add("  Attr: " .. tostring(k) .. " = " .. tostring(v))
            end
            for _, d in ipairs(item:GetDescendants()) do
                if d:IsA("BasePart") then
                    local rel = rootCF:ToObjectSpace(d.CFrame)
                    add("  Part: " .. d.Name .. " [" .. d.ClassName .. "] Size=" .. v3Str(d.Size) .. " RelCF=" .. cfStr(rel))
                elseif d:IsA("Attachment") then
                    add("  Attachment: " .. d.Name .. " (in " .. tostring(d.Parent and d.Parent.Name) .. ") CF=" .. cfStr(d.CFrame))
                elseif d:IsA("Motor6D") or d:IsA("Weld") then
                    add("  Joint [" .. d.ClassName .. "]: " .. d.Name
                        .. " P0=" .. tostring(d.Part0 and d.Part0.Name)
                        .. " P1=" .. tostring(d.Part1 and d.Part1.Name)
                        .. " C0=" .. cfStr(d.C0) .. " C1=" .. cfStr(d.C1))
                elseif d:IsA("Animation") then
                    add("  Anim: " .. d.Name .. " -> " .. tostring(d.AnimationId))
                elseif d:IsA("Sound") then
                    add("  Sound: " .. d.Name .. " -> " .. tostring(d.SoundId))
                end
            end
        end
    end
    add("")

    add("--- [4] ALL GUN MESHES & MODELS ---")
    for _, folderName in ipairs({ "Meshes", "GunModels" }) do
        local folder = skinModules and skinModules:FindFirstChild(folderName)
        if folder then
            add("Folder: " .. folderName)
            local list = folder:GetChildren()
            table.sort(list, function(a, b) return a.Name:lower() < b.Name:lower() end)
            for _, item in ipairs(list) do
                add("  GUN_SKIN: " .. item.Name .. " [" .. item.ClassName .. "]")
                for _, d in ipairs(item:GetDescendants()) do
                    if d:IsA("BasePart") then
                        add("    Part: " .. d.Name .. " Size=" .. v3Str(d.Size) .. " CF=" .. cfStr(d.CFrame))
                    elseif d:IsA("Attachment") then
                        add("    Attachment: " .. d.Name .. " CF=" .. cfStr(d.CFrame))
                    elseif d:IsA("Motor6D") or d:IsA("Weld") then
                        add("    Joint [" .. d.ClassName .. "]: " .. d.Name
                            .. " P0=" .. tostring(d.Part0 and d.Part0.Name)
                            .. " P1=" .. tostring(d.Part1 and d.Part1.Name)
                            .. " C0=" .. cfStr(d.C0) .. " C1=" .. cfStr(d.C1))
                    end
                end
            end
        end
    end
    add("")

    add("--- [5] ALL ANIMATIONS & RIGS IN SKINASSETS / REPLICATEDSTORAGE ---")
    local scanRoots = {}
    if skinAssets then scanRoots[#scanRoots + 1] = skinAssets end
    if skinModules then scanRoots[#scanRoots + 1] = skinModules end
    for _, root in ipairs(scanRoots) do
        for _, d in ipairs(root:GetDescendants()) do
            if d:IsA("Animation") then
                add("ANIM: " .. d:GetFullName() .. " -> " .. tostring(d.AnimationId))
            elseif d:IsA("StringValue") and (tostring(d.Value):find("rbxassetid", 1, true) or tostring(d.Value):match("^%d+$")) then
                add("STR_ASSET: " .. d:GetFullName() .. " -> " .. tostring(d.Value))
            elseif d:IsA("Motor6D") then
                add("RIG_MOTOR: " .. d:GetFullName()
                    .. " P0=" .. tostring(d.Part0 and d.Part0.Name)
                    .. " P1=" .. tostring(d.Part1 and d.Part1.Name)
                    .. " C0=" .. cfStr(d.C0) .. " C1=" .. cfStr(d.C1))
            elseif d:IsA("Sound") then
                add("SFX: " .. d:GetFullName() .. " -> " .. tostring(d.SoundId) .. " Vol=" .. tostring(d.Volume))
            end
        end
    end

    return table.concat(lines, "\n")
end
DUMP_BUILDERS["Complete Asset & Anim Collector"] = dumpCompleteAssetRegistry

skinTab:AddButton("Copy ALL Assets & Animations (Full Collector)", function()
    local text = dumpCompleteAssetRegistry()
    if setclipboard then setclipboard(text) end
    print("[Vavilon] Collected " .. #text .. " bytes of assets & animations")
    setStatus("All assets & animations copied (" .. #text .. " bytes)")
end)

DUMP_BUILDERS["Placement Matrix"] = dumpPlacementMatrix

skinTab:AddButton("Verify Skin Placement (fix now)", function()
    local report = verifyAllPlacements(true)
    if #report == 0 then
        setStatus("Placement verify: nothing to check (no applied weld-branch knife skins)")
    else
        setStatus("Placement verify: " .. table.concat(report, " | "))
    end
end)

skinTab:AddButton("Copy ALL DUMPS (one file)", function()
    local order = { "Complete Asset & Anim Collector", "Skin Diagnostics", "FULL Diagnostics", "DEEP Dump", "Placement Matrix", "ALL Knife Assets", "ALL Gun Assets", "ALL Weapon Assets", "Captured Skin References", "Skin Engine Source" }
    local parts = {}
    for _, name in ipairs(order) do
        local fn = DUMP_BUILDERS[name]
        if fn then
            local ok, res = pcall(fn)
            parts[#parts + 1] = "########## " .. name .. " ##########\n" .. (ok and res or ("(dump failed: " .. tostring(res) .. ")"))
        end
    end
    local text = "VAVILON ALL DUMPS " .. tostring(VavilonUI.Version) .. "\n\n" .. table.concat(parts, "\n\n")
    if setclipboard then setclipboard(text) end
    setStatus("ALL dumps copied into one file (" .. #text .. " bytes, " .. #parts .. " sections)")
end)

skinTab:AddButton("Preview Selected Sound", function()
    local id
    if SkinState.CustomPreset == "Custom ID" then
        if SkinState.CustomSoundId ~= "" then id = toSoundId(SkinState.CustomSoundId) end
    elseif SHOOT_SOUND_PRESETS[SkinState.CustomPreset] and SHOOT_SOUND_PRESETS[SkinState.CustomPreset] ~= "" then
        id = toSoundId(SHOOT_SOUND_PRESETS[SkinState.CustomPreset])
    end
    if not id then
        setStatus("First pick a sound in the dropdown or paste your own ID")
        return
    end
    local s = Instance.new("Sound")
    s.SoundId = id
    s.Parent = SoundService
    s:Play()
    s.Ended:Connect(function() s:Destroy() end)
    task.delay(5, function() if s.Parent then s:Destroy() end end)
    setStatus("Playing " .. id .. " - if silent, this id does not load, pick another")
end)


if LocalPlayer.Character then
    LocalPlayer.Character.ChildAdded:Connect(function(child)
        if child:IsA("Tool") then
            task.defer(function() applyToolSkins(child) end)
        end
    end)
end

LocalPlayer.CharacterAdded:Connect(function(character)
    task.wait(0.8)
    character.ChildAdded:Connect(function(child)
        if child:IsA("Tool") then
            task.defer(function() applyToolSkins(child) end)
        end
    end)
    if SkinState.Enabled then
        rescanSkins()
    end
end)

task.spawn(function()
    local lastTools = ""
    while true do
        if win.Destroyed then break end
        task.wait(2)
        local character = LocalPlayer.Character
        if character and SkinState.Enabled then
            local names = {}
            for _, tool in ipairs(character:GetChildren()) do
                if tool:IsA("Tool") then
                    table.insert(names, tool.Name)
                end
            end
            local sig = table.concat(names, ",")
            if sig ~= lastTools then
                lastTools = sig
                pcall(rescanSkins)
            end
        end
    end
end)

task.spawn(function()
    while true do
        if win.Destroyed then break end
        task.wait(0.25)
        local character = LocalPlayer.Character
        if character then
            for tool, st in pairs(toolState) do
                if tool.Parent and tool.Parent == character then
                    local wanted = wantedShootId(tool)
                    if wanted then
                        local list = st.soundList
                        if not list or #list == 0 then
                            list = collectShootSounds(tool)
                            st.soundList = list
                        end
                        local muted = customShootOverrideId(tool) ~= nil
                        for _, d in ipairs(list) do
                            if d.Parent then
                                if d.SoundId ~= wanted then
                                    d.SoundId = wanted
                                end
                                if muted and d.Volume ~= 0 then
                                    d.Volume = 0
                                end
                            end
                        end
                    end
                end
            end
        end
    end
end)

-- ------------------------------------------------------------
-- 5.8) ВКЛАДКА AVATAR — headless, korblox, убрать аксессуары.
--      Чистый визуал у тебя на клиенте, ничего не нарушает.
-- ------------------------------------------------------------
local AvatarState = {
    Headless = false,
    Korblox = false,
    NoAccessories = false,
}

local savedParts = {}
local savedDecals = {}

local function applyAvatarVisuals(character)
    if not character then return end
    local head = character:FindFirstChild("Head")
    if head and head:IsA("BasePart") then
        if savedParts[head] == nil then savedParts[head] = head.Transparency end
        head.Transparency = AvatarState.Headless and 1 or savedParts[head]
        for _, d in ipairs(head:GetChildren()) do
            if d:IsA("Decal") then
                if savedDecals[d] == nil then savedDecals[d] = d.Transparency end
                d.Transparency = AvatarState.Headless and 1 or savedDecals[d]
            end
        end
    end
    for _, name in ipairs({ "LeftUpperLeg", "LeftLowerLeg", "LeftFoot" }) do
        local p = character:FindFirstChild(name)
        if p and p:IsA("BasePart") then
            if savedParts[p] == nil then savedParts[p] = p.Transparency end
            p.Transparency = AvatarState.Korblox and 1 or savedParts[p]
        end
    end
    for _, acc in ipairs(character:GetChildren()) do
        if acc:IsA("Accessory") then
            local handle = acc:FindFirstChild("Handle")
            if handle and handle:IsA("BasePart") then
                if savedParts[handle] == nil then savedParts[handle] = handle.Transparency end
                handle.Transparency = AvatarState.NoAccessories and 1 or savedParts[handle]
            end
        end
    end
end

local function hookAvatarCharacter(character)
    if not character or character:GetAttribute("_vavilonAvatarHooked") then return end
    character:SetAttribute("_vavilonAvatarHooked", true)
    character.ChildAdded:Connect(function(child)
        if child:IsA("Accessory") or child.Name == "Head" then
            task.defer(function() applyAvatarVisuals(character) end)
        end
    end)
    local head = character:FindFirstChild("Head")
    if head then
        head.ChildAdded:Connect(function()
            task.defer(function() applyAvatarVisuals(character) end)
        end)
    end
    task.defer(applyAvatarVisuals, character)
end

local function setAvatarOption(key, v)
    AvatarState[key] = v
    applyAvatarVisuals(LocalPlayer.Character)
end

local avatarTab = win:AddTab("Avatar")

avatarTab:AddSection("Avatar (visual, client-side)")

avatarTab:AddToggle("Headless", AvatarState.Headless, function(v)
    setAvatarOption("Headless", v)
end, "avatar:headless").OnSet = function(v)
    setAvatarOption("Headless", v)
end

avatarTab:AddToggle("Korblox", AvatarState.Korblox, function(v)
    setAvatarOption("Korblox", v)
end, "avatar:korblox").OnSet = function(v)
    setAvatarOption("Korblox", v)
end

avatarTab:AddToggle("Hide All Accessories", AvatarState.NoAccessories, function(v)
    setAvatarOption("NoAccessories", v)
end, "avatar:noaccessories").OnSet = function(v)
    setAvatarOption("NoAccessories", v)
end


hookAvatarCharacter(LocalPlayer.Character)
LocalPlayer.CharacterAdded:Connect(function(character)
    task.wait(0.5)
    hookAvatarCharacter(character)
end)

-- ------------------------------------------------------------
-- 5.9) КАСТОМНЫЙ ПРИЦЕЛ — только визуал у тебя на экране.
-- ------------------------------------------------------------
local CrosshairState = {
    Enabled = false,
    HideDefault = false,
    Color = "#00FF88",
    Size = 10,
    Gap = 4,
    Thickness = 2,
    Dot = true,
    ImageId = "",
    ExtraNames = {},
}

local crosshairGui, crosshairFrame, crosshairDot, crosshairImage
local crosshairLines = {}
local crosshairVisibility = {}
local applyCrosshairLook

local function parseHexColor(hex)
    local clean = tostring(hex or ""):gsub("#", "")
    if #clean == 6 and clean:match("^[%x]+$") then
        return Color3.fromRGB(
            tonumber(clean:sub(1, 2), 16),
            tonumber(clean:sub(3, 4), 16),
            tonumber(clean:sub(5, 6), 16)
        )
    end
    return Color3.fromRGB(0, 255, 136)
end

local function guiHolder()
    local ok, holder = pcall(function()
        if gethui then return gethui() end
        return nil
    end)
    if ok and holder then return holder end
    local coreGui = game:GetService("CoreGui")
    local canUse = pcall(function()
        local probe = Instance.new("Folder")
        probe.Parent = coreGui
        probe:Destroy()
    end)
    if canUse then return coreGui end
    return LocalPlayer:WaitForChild("PlayerGui")
end

applyCrosshairLook = function()
    if not crosshairFrame then return end
    local color = parseHexColor(CrosshairState.Color)
    local size = math.clamp(math.floor(tonumber(CrosshairState.Size) or 10), 1, 60)
    local gap = math.clamp(math.floor(tonumber(CrosshairState.Gap) or 4), 0, 60)
    local thickness = math.clamp(math.floor(tonumber(CrosshairState.Thickness) or 2), 1, 20)
    local imageId = tostring(CrosshairState.ImageId or "")
    local hasImage = imageId ~= ""
    if hasImage and not imageId:find("rbxasset", 1, true) then
        imageId = "rbxassetid://" .. imageId
    end
    crosshairImage.Visible = hasImage
    if hasImage then
        crosshairImage.Image = imageId
        crosshairImage.Size = UDim2.fromOffset(size * 4, size * 4)
    end
    crosshairLines[1].Size = UDim2.fromOffset(size, thickness)
    crosshairLines[1].Position = UDim2.new(0.5, gap, 0.5, -thickness / 2)
    crosshairLines[2].Size = UDim2.fromOffset(size, thickness)
    crosshairLines[2].Position = UDim2.new(0.5, -gap - size, 0.5, -thickness / 2)
    crosshairLines[3].Size = UDim2.fromOffset(thickness, size)
    crosshairLines[3].Position = UDim2.new(0.5, -thickness / 2, 0.5, -gap - size)
    crosshairLines[4].Size = UDim2.fromOffset(thickness, size)
    crosshairLines[4].Position = UDim2.new(0.5, -thickness / 2, 0.5, gap)
    for _, line in ipairs(crosshairLines) do
        line.Visible = not hasImage
        line.BackgroundColor3 = color
    end
    crosshairDot.Visible = CrosshairState.Dot and not hasImage
    crosshairDot.Size = UDim2.fromOffset(thickness, thickness)
    crosshairDot.Position = UDim2.new(0.5, -thickness / 2, 0.5, -thickness / 2)
    crosshairDot.BackgroundColor3 = color
end

local function buildCrosshair()
    if crosshairGui then return end
    local ok, gui = pcall(function()
        local g = Instance.new("ScreenGui")
        g.Name = "_vavilon_crosshair"
        g.ResetOnSpawn = false
        g.IgnoreGuiInset = true
        g.DisplayOrder = 999
        g.Parent = guiHolder()
        return g
    end)
    if not ok or not gui then return end
    crosshairGui = gui

    crosshairFrame = Instance.new("Frame")
    crosshairFrame.Size = UDim2.fromOffset(1, 1)
    crosshairFrame.AnchorPoint = Vector2.new(0.5, 0.5)
    crosshairFrame.BackgroundTransparency = 1
    crosshairFrame.Parent = crosshairGui

    crosshairImage = Instance.new("ImageLabel")
    crosshairImage.AnchorPoint = Vector2.new(0.5, 0.5)
    crosshairImage.Position = UDim2.new(0.5, 0, 0.5, 0)
    crosshairImage.BackgroundTransparency = 1
    crosshairImage.Visible = false
    crosshairImage.Parent = crosshairFrame

    for i = 1, 4 do
        local line = Instance.new("Frame")
        line.BorderSizePixel = 0
        line.BackgroundColor3 = parseHexColor(CrosshairState.Color)
        line.Parent = crosshairFrame
        crosshairLines[i] = line
    end

    crosshairDot = Instance.new("Frame")
    crosshairDot.BorderSizePixel = 0
    crosshairDot.BackgroundColor3 = parseHexColor(CrosshairState.Color)
    crosshairDot.Parent = crosshairFrame

    applyCrosshairLook()
end

local function updateCrosshair()
    if not crosshairGui then return end
    crosshairGui.Enabled = CrosshairState.Enabled and true or false
    if not CrosshairState.Enabled then return end
    local mouse = LocalPlayer:GetMouse()
    local inset = game:GetService("GuiService"):GetGuiInset()
    crosshairFrame.Position = UDim2.fromOffset(mouse.X, mouse.Y + inset.Y)
end

local crosshairRenderConn = RunService.RenderStepped:Connect(updateCrosshair)

local function isCrosshairNamed(name)
    local n = norm(name)
    if n:find("crosshair", 1, true) or n:find("reticle", 1, true) then
        return true
    end
    for _, extra in ipairs(CrosshairState.ExtraNames) do
        if extra ~= "" and n:find(norm(extra), 1, true) then
            return true
        end
    end
    return false
end

local function isOurGuiInstance(inst)
    local node = inst
    while node and node ~= game do
        if node == crosshairGui or node == win._gui then return true end
        node = node.Parent
    end
    return false
end

local function sweepDefaultCrosshair(hide)
    local holders = {}
    local ok, coreGui = pcall(function() return game:GetService("CoreGui") end)
    if ok and coreGui then table.insert(holders, coreGui) end
    local playerGui = LocalPlayer:FindFirstChild("PlayerGui")
    if playerGui then table.insert(holders, playerGui) end
    for _, holder in ipairs(holders) do
        local okSweep, descendants = pcall(function() return holder:GetDescendants() end)
        if okSweep then
            for _, d in ipairs(descendants) do
                if d:IsA("GuiObject") and not isOurGuiInstance(d) and isCrosshairNamed(d.Name) then
                    if hide then
                        if crosshairVisibility[d] == nil then
                            crosshairVisibility[d] = d.Visible
                        end
                        d.Visible = false
                    elseif crosshairVisibility[d] ~= nil then
                        d.Visible = crosshairVisibility[d]
                        crosshairVisibility[d] = nil
                    end
                end
            end
        end
    end
end

local function setCrosshairEnabled(v)
    CrosshairState.Enabled = v
    if v and not crosshairGui then
        buildCrosshair()
    end
    if crosshairGui then
        crosshairGui.Enabled = v
        updateCrosshair()
    end
end

local dumpCrosshairCandidates

local savedMouseIcon = nil

local function setHideDefaultCrosshair(v)
    CrosshairState.HideDefault = v
    local mouse = LocalPlayer:GetMouse()
    if v then
        pcall(sweepDefaultCrosshair, true)
        pcall(dumpCrosshairCandidates)
        if savedMouseIcon == nil then savedMouseIcon = mouse.Icon end
        mouse.Icon = ""
    else
        pcall(sweepDefaultCrosshair, false)
        if savedMouseIcon ~= nil then
            mouse.Icon = savedMouseIcon
            savedMouseIcon = nil
        end
    end
end

dumpCrosshairCandidates = function()
    local holders = {}
    local ok, coreGui = pcall(function() return game:GetService("CoreGui") end)
    if ok and coreGui then table.insert(holders, coreGui) end
    local playerGui = LocalPlayer:FindFirstChild("PlayerGui")
    if playerGui then table.insert(holders, playerGui) end
    local keys = { "cross", "aim", "retic", "dot", "scope", "cursor", "hud" }
    for _, holder in ipairs(holders) do
        local okList, descendants = pcall(function() return holder:GetDescendants() end)
        if okList then
            local count = 0
            for _, d in ipairs(descendants) do
                if count >= 40 then break end
                if d:IsA("GuiObject") and not isOurGuiInstance(d) then
                    local n = norm(d.Name)
                    for _, key in ipairs(keys) do
                        if n:find(key, 1, true) then
                            local path = d.Name
                            local parent = d.Parent
                            while parent and parent ~= holder do
                                path = parent.Name .. " > " .. path
                                parent = parent.Parent
                            end
                            print("[Vavilon Crosshair] кандидат: " .. path .. " [" .. d.ClassName .. "]")
                            count = count + 1
                            break
                        end
                    end
                end
            end
        end
    end
    print("[Vavilon Crosshair] пришли этот список, если прицел не убирается")
end

task.spawn(function()
    while true do
        if win.Destroyed then break end
        task.wait(1)
        if CrosshairState.HideDefault then
            pcall(sweepDefaultCrosshair, true)
            pcall(function()
                local mouse = LocalPlayer:GetMouse()
                if mouse.Icon ~= "" then
                    savedMouseIcon = savedMouseIcon or mouse.Icon
                    mouse.Icon = ""
                end
            end)
        end
    end
end)

local crossTab = win:AddTab("Crosshair")

crossTab:AddSection("Custom Crosshair (visual)")

crossTab:AddToggle("Enable Custom Crosshair", CrosshairState.Enabled, function(v)
    setCrosshairEnabled(v)
end, "crosshair:enabled").OnSet = function(v)
    setCrosshairEnabled(v)
end

crossTab:AddToggle("Hide Da Hood Crosshair", CrosshairState.HideDefault, function(v)
    setHideDefaultCrosshair(v)
end, "crosshair:hide_default").OnSet = function(v)
    setHideDefaultCrosshair(v)
end

crossTab:AddColor("Crosshair Color", CrosshairState.Color, function(hex)
    CrosshairState.Color = hex
    applyCrosshairLook()
end, "crosshair:color").OnSet = function(hex)
    CrosshairState.Color = hex
    applyCrosshairLook()
end

crossTab:AddSlider("Line Size", 1, 40, 1, CrosshairState.Size, function(v)
    CrosshairState.Size = v
    applyCrosshairLook()
end, "crosshair:size").OnSet = function(v)
    CrosshairState.Size = v
    applyCrosshairLook()
end

crossTab:AddSlider("Center Gap", 0, 30, 1, CrosshairState.Gap, function(v)
    CrosshairState.Gap = v
    applyCrosshairLook()
end, "crosshair:gap").OnSet = function(v)
    CrosshairState.Gap = v
    applyCrosshairLook()
end

crossTab:AddSlider("Thickness", 1, 10, 1, CrosshairState.Thickness, function(v)
    CrosshairState.Thickness = v
    applyCrosshairLook()
end, "crosshair:thickness").OnSet = function(v)
    CrosshairState.Thickness = v
    applyCrosshairLook()
end

crossTab:AddToggle("Center Dot", CrosshairState.Dot, function(v)
    CrosshairState.Dot = v
    applyCrosshairLook()
end, "crosshair:dot").OnSet = function(v)
    CrosshairState.Dot = v
    applyCrosshairLook()
end

crossTab:AddInput("Crosshair Image ID (optional)", "image id, leave empty to remove", "", function(v)
    CrosshairState.ImageId = tostring(v or "")
    applyCrosshairLook()
end, "crosshair:image").OnSet = function(v)
    CrosshairState.ImageId = tostring(v or "")
    applyCrosshairLook()
end

local function setExtraCrosshairNames(v)
    local list = {}
    for token in tostring(v or ""):gmatch("[^,]+") do
        local trimmed = token:gsub("^%s+", ""):gsub("%s+$", "")
        if trimmed ~= "" then
            table.insert(list, trimmed)
        end
    end
    CrosshairState.ExtraNames = list
    if CrosshairState.HideDefault then
        pcall(sweepDefaultCrosshair, true)
    end
end

crossTab:AddInput("Hide by name (comma separated)", "e.g.: Aim, Hud", "", function(v)
    setExtraCrosshairNames(v)
end, "crosshair:extra_names").OnSet = function(v)
    setExtraCrosshairNames(v)
end


-- ------------------------------------------------------------
-- 6) ВКЛАДКА THEME (15 тем) — готово, менять не нужно
-- ------------------------------------------------------------
local settingsTab = win:AddTab("Settings")

settingsTab:AddSection("Interface")

settingsTab:AddToggle("UI Sounds", VavilonUI.SoundsEnabled, function(v)
    VavilonUI.SoundsEnabled = v
end, "ui:sounds").OnSet = function(v)
    VavilonUI.SoundsEnabled = v
end

settingsTab:AddKeybind("UI Toggle Key", win.ToggleKey, function(v)
    win.ToggleKey = v
end, "ui:toggle_key").OnSet = function(v)
    win.ToggleKey = v
end

settingsTab:AddSection("Choose a Theme")
for _, name in ipairs(VavilonUI:GetThemeList()) do
    settingsTab:AddButton(name, function()
        VavilonUI.SetTheme(name)
    end)
end

settingsTab:AddSection("Custom Colors")

local function themeHexToColor(hex)
    local clean = tostring(hex or ""):gsub("#", "")
    if #clean == 6 and clean:match("^[%x]+$") then
        return Color3.fromRGB(
            tonumber(clean:sub(1, 2), 16),
            tonumber(clean:sub(3, 4), 16),
            tonumber(clean:sub(5, 6), 16)
        )
    end
    return nil
end

local function applyTextOverride(hex)
    VavilonUI.TextOverride = themeHexToColor(hex)
    VavilonUI.SetTheme(VavilonUI.CurrentTheme)
end

local function applyAccentOverride(hex)
    VavilonUI.AccentOverride = themeHexToColor(hex)
    VavilonUI.SetTheme(VavilonUI.CurrentTheme)
end

local function applyStrokeOverride(hex)
    VavilonUI.StrokeOverride = themeHexToColor(hex)
    VavilonUI.SetTheme(VavilonUI.CurrentTheme)
end

settingsTab:AddColor("Text Color", "#FFFFFF", applyTextOverride, "theme:text_color").OnSet = applyTextOverride

settingsTab:AddColor("Accent Color", "#FFFFFF", applyAccentOverride, "theme:accent_color").OnSet = applyAccentOverride

settingsTab:AddColor("Stroke Color", "#D4AF37", applyStrokeOverride, "theme:stroke_color").OnSet = applyStrokeOverride

settingsTab:AddButton("Reset Custom Colors", function()
    VavilonUI.TextOverride = nil
    VavilonUI.AccentOverride = nil
    VavilonUI.StrokeOverride = nil
    VavilonUI.SetTheme(VavilonUI.CurrentTheme)
end)

-- ------------------------------------------------------------
-- 7) ВКЛАДКА CONFIGS — готово: Save/Load запоминает все
--    контролы автоматически
-- ------------------------------------------------------------
-- ------------------------------------------------------------
-- 7.5) FULL UNLOAD: undo everything the script changed, then
--      destroy the window. No leftover clones, welds, hidden
--      parts, attributes, hooks or mouse icon.
-- ------------------------------------------------------------
unloadRef = function()
    win.Destroyed = true

    -- skins: restore hidden parts, destroy clones/welds/anchors
    pcall(clearAllSkins)
    pcall(function()
        for tool, st in pairs(toolState) do
            if st then pcall(restoreParts, st.hidden or {}) end
            pcall(clearTool, tool)
        end
    end)

    -- Disconnect tool listeners so reloading cannot stack sound callbacks.
    for tool, connections in pairs(toolConnections) do
        for _, connection in ipairs(connections) do
            pcall(function() connection:Disconnect() end)
        end
        toolConnections[tool] = nil
    end

    -- attributes so a fresh load starts clean
    pcall(function()
        local character = LocalPlayer.Character
        if not character then return end
        for _, tool in ipairs(character:GetChildren()) do
            if tool:IsA("Tool") then
                tool:SetAttribute("_vavilonSkinSig", nil)
                tool:SetAttribute("_vavilonHooked", nil)
                tool:SetAttribute("_vavilonSoundHooked", nil)
                tool:SetAttribute("_vavilonKnifeSfxHooked", nil)
            end
        end
    end)

    -- avatar: restore saved transparencies
    pcall(function()
        AvatarState.Headless = false
        AvatarState.Korblox = false
        AvatarState.NoAccessories = false
        applyAvatarVisuals(LocalPlayer.Character)
        local character = LocalPlayer.Character
        if character then character:SetAttribute("_vavilonAvatarHooked", nil) end
    end)

    -- crosshair: restore swept GUI visibility, cursor icon, kill our gui
    pcall(sweepDefaultCrosshair, false)
    pcall(function()
        if crosshairRenderConn then
            crosshairRenderConn:Disconnect()
            crosshairRenderConn = nil
        end
    end)
    pcall(function()
        if crosshairGui then
            crosshairGui:Destroy()
            crosshairGui = nil
        end
    end)
    pcall(function()
        local mouse = LocalPlayer:GetMouse()
        if savedMouseIcon ~= nil then
            mouse.Icon = savedMouseIcon
            savedMouseIcon = nil
        end
    end)

    -- ui sounds
    pcall(function() hoverSound:Destroy() end)
    pcall(function() clickSound:Destroy() end)

    win:Destroy()
end

win:EnableConfigs()

-- ------------------------------------------------------------
-- 8) СПРАВКА: если переменная должна обновляться и при
--    загрузке конфига, а не только при клике, используй OnSet:
--
--    local el = main:AddToggle("X", false, nil)
--    el.OnSet = function(v) SomeState.X = v end
-- ------------------------------------------------------------

print("[Vavilon] version " .. tostring(VavilonUI.Version) .. " loaded")
