--!nolint
local __vavilon_ok, __vavilon_err = xpcall(function()
local services = {
    Players = game:GetService("Players"),
    TweenService = game:GetService("TweenService"),
    UIS = game:GetService("UserInputService"),
    RunService = game:GetService("RunService"),
    Lighting = game:GetService("Lighting"),
    CoreGui = game:GetService("CoreGui"),
    StarterGui = game:GetService("StarterGui"),
    ReplicatedStorage = game:GetService("ReplicatedStorage"),
    SoundService = game:GetService("SoundService"),
    ContentProvider = game:GetService("ContentProvider"),
    Debris = game:GetService("Debris"),
    HttpService = game:GetService("HttpService"),
    MarketplaceService = game:GetService("MarketplaceService"),
    Stats = game:GetService("Stats"),
}

local LocalPlayer = services.Players.LocalPlayer

local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")
local mouse = LocalPlayer:GetMouse()
local camera = workspace.CurrentCamera

local DAHOOD_DEFAULT_FOG = {
    FogColor = Color3.fromRGB(194, 194, 194),
    FogStart = 0,
    FogEnd = 1000,
    Atmosphere = {
        Color = Color3.fromRGB(199, 199, 199),
        Density = 0.3,
        Offset = 0,
        Glare = 0,
        Haze = 0,
        Decay = Color3.fromRGB(128, 128, 128),
    }
}

local state = {
    Current = "Dark",
    Values = {},
    Elements = {},
    Pages = {},
    Buttons = {},
    ThemeButtons = {},
    SkinDropdowns = {},
    Connections = {},
    CurrentTab = nil,
    KillBtn = nil,
    ESPPool = {},
    SkinLists = {},
    HitboxCache = setmetatable({}, { __mode = "k" }),
    LastConfig = "",
    PlayerTags = {},
    KorbloxCache = setmetatable({}, { __mode = "k" }),
}

local themes = {
    Dark = { Main = Color3.fromRGB(13, 13, 15), Sidebar = Color3.fromRGB(18, 18, 21), Content = Color3.fromRGB(23, 23, 27), Panel = Color3.fromRGB(31, 31, 37), Accent = Color3.fromRGB(232, 232, 240), AccentLight = Color3.fromRGB(40, 40, 47), Text = Color3.fromRGB(226, 226, 233), Stroke = Color3.fromRGB(45, 45, 53), Outline = Color3.fromRGB(60, 60, 70) },
    ["Dark Blue"] = { Main = Color3.fromRGB(13, 13, 15), Sidebar = Color3.fromRGB(18, 18, 21), Content = Color3.fromRGB(23, 23, 27), Panel = Color3.fromRGB(31, 31, 37), Accent = Color3.fromRGB(88, 155, 255), AccentLight = Color3.fromRGB(40, 40, 47), Text = Color3.fromRGB(226, 226, 233), Stroke = Color3.fromRGB(45, 45, 53), Outline = Color3.fromRGB(60, 60, 70) },
    ["Dark Purple"] = { Main = Color3.fromRGB(13, 13, 15), Sidebar = Color3.fromRGB(18, 18, 21), Content = Color3.fromRGB(23, 23, 27), Panel = Color3.fromRGB(31, 31, 37), Accent = Color3.fromRGB(155, 110, 255), AccentLight = Color3.fromRGB(40, 40, 47), Text = Color3.fromRGB(226, 226, 233), Stroke = Color3.fromRGB(45, 45, 53), Outline = Color3.fromRGB(60, 60, 70) },
    ["Dark Red"] = { Main = Color3.fromRGB(13, 13, 15), Sidebar = Color3.fromRGB(18, 18, 21), Content = Color3.fromRGB(23, 23, 27), Panel = Color3.fromRGB(31, 31, 37), Accent = Color3.fromRGB(255, 95, 95), AccentLight = Color3.fromRGB(40, 40, 47), Text = Color3.fromRGB(226, 226, 233), Stroke = Color3.fromRGB(45, 45, 53), Outline = Color3.fromRGB(60, 60, 70) },
    ["Dark Green"] = { Main = Color3.fromRGB(13, 13, 15), Sidebar = Color3.fromRGB(18, 18, 21), Content = Color3.fromRGB(23, 23, 27), Panel = Color3.fromRGB(31, 31, 37), Accent = Color3.fromRGB(95, 220, 135), AccentLight = Color3.fromRGB(40, 40, 47), Text = Color3.fromRGB(226, 226, 233), Stroke = Color3.fromRGB(45, 45, 53), Outline = Color3.fromRGB(60, 60, 70) },
    ["Dark Orange"] = { Main = Color3.fromRGB(13, 13, 15), Sidebar = Color3.fromRGB(18, 18, 21), Content = Color3.fromRGB(23, 23, 27), Panel = Color3.fromRGB(31, 31, 37), Accent = Color3.fromRGB(255, 160, 80), AccentLight = Color3.fromRGB(40, 40, 47), Text = Color3.fromRGB(226, 226, 233), Stroke = Color3.fromRGB(45, 45, 53), Outline = Color3.fromRGB(60, 60, 70) },
    ["Dark Pink"] = { Main = Color3.fromRGB(13, 13, 15), Sidebar = Color3.fromRGB(18, 18, 21), Content = Color3.fromRGB(23, 23, 27), Panel = Color3.fromRGB(31, 31, 37), Accent = Color3.fromRGB(255, 120, 180), AccentLight = Color3.fromRGB(40, 40, 47), Text = Color3.fromRGB(226, 226, 233), Stroke = Color3.fromRGB(45, 45, 53), Outline = Color3.fromRGB(60, 60, 70) },
    ["Dark Cyan"] = { Main = Color3.fromRGB(13, 13, 15), Sidebar = Color3.fromRGB(18, 18, 21), Content = Color3.fromRGB(23, 23, 27), Panel = Color3.fromRGB(31, 31, 37), Accent = Color3.fromRGB(80, 215, 230), AccentLight = Color3.fromRGB(40, 40, 47), Text = Color3.fromRGB(226, 226, 233), Stroke = Color3.fromRGB(45, 45, 53), Outline = Color3.fromRGB(60, 60, 70) },
}

local function _darken(color, amount)
    return Color3.new(
        math.clamp(color.R * (1 - amount), 0, 1),
        math.clamp(color.G * (1 - amount), 0, 1),
        math.clamp(color.B * (1 - amount), 0, 1)
    )
end

local function _inputColor()
    local t = themes[state.Current]
    return _darken(t.Panel, 0.12)
end

local function _makeStroke(parent)
    return nil
end

local _hoverSound = Instance.new("Sound")
_hoverSound.SoundId = "rbxassetid://9120299506"
_hoverSound.Volume = 0.18
_hoverSound.PlaybackSpeed = 2.0
_hoverSound.Parent = services.SoundService

local _clickSound = Instance.new("Sound")
_clickSound.SoundId = "rbxassetid://113397864512278"
_clickSound.Volume = 0.28
_clickSound.Parent = services.SoundService

task.spawn(function()
    pcall(function() services.ContentProvider:PreloadAsync({_hoverSound, _clickSound}) end)
end)

local function _play(sound, dur)
    if not sound then return end
    sound:Stop()
    sound.TimePosition = 0
    services.SoundService:PlayLocalSound(sound)
    if dur then task.delay(dur, function() if sound.IsPlaying then sound:Stop() end end) end
end
local function _playHover() _play(_hoverSound, 0.12) end
local function _playClick() _play(_clickSound, 0.08) end

local oldGui = services.CoreGui:FindFirstChild("_ui")
if oldGui then oldGui:Destroy() end

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "_ui"
ScreenGui.ResetOnSpawn = false
ScreenGui.Parent = services.CoreGui

local function _defaultSettings()
    return {
    Silent = { Enabled = true, Mode = "Always", Active = false, Bind = "B", FOV = 1000, Spread = 100, Exclude = false, Wall = false, Knock = false, AimPart = "Head", ShowCircle = false, Prediction = 0.13, AutoPrediction = true },
    Camlock = {
        Enabled = false, ToggleKey = "C", Mode = "Toggle", AutoToggle = false,
        HitPart = "HumanoidRootPart", EasingStyle = "Quad", EasingDirection = "Out",
        FOVRadius = 150, ShowCircle = false, ClosestPointMode = "Default", ClosestPointScale = 0,
        Smooth = 0, PullStrengthEnabled = false, PullStrengthBase = 0, PullStrengthMove = 0,
        PredictionEnabled = false, PredictionX = 0, PredictionY = 0, PredictionZ = 0,
        MaxDistance = 0,
        Conditions = { ForceField = false, Visible = false, Carried = false, Knocked = false, SelfKnocked = false },
    },
    Fire = { Enabled = false, Delay = 0.15 },
    Protect = { Enabled = false, Distance = 150, Camlock = true, Shoot = true },
    ESP = { Enabled = false, Bind = "P", Active = false, Box = false, Name = false, Color = Color3.fromRGB(255, 0, 0) },
    Speed = { Enabled = false, Value = 50, Active = false, Bind = "X" },
    Jump = { Enabled = false, Value = 100, Active = false, Bind = "Z" },
    Spider = { Enabled = false, Value = 55, Active = false, Bind = "Space" },
    Hitbox = { HeadSize = 1, Transparency = 0.5, Color = Color3.fromRGB(255, 105, 180), Enabled = false },
    Avatar = { Headless = false, Korblox = false, NoAccessories = false },
    AntiStomp = { Enabled = false },
    Sky = { Preset = "Default", Custom = "" },
    Background = { Preset = "Galaxy", Custom = "" },
    Fog = { Color = DAHOOD_DEFAULT_FOG.FogColor, Intensity = DAHOOD_DEFAULT_FOG.FogEnd, Contrast = 0 },
    FPS = { Unlock = true, Cap = 1000, Show = true, Display = nil },
    MenuKey = "RightShift",
    UIScale = 1,
    }
end

local settings = _defaultSettings()

shared.Saved = {
    ["GunModifiers"] = {
        ["SkinChanger"] = {
            ["Enabled"] = true,
            ["Skins"] = {
                ["[Knife]"] = "Golden",
                ["[Double-Barrel SG]"] = "Default",
                ["[TacticalShotgun]"] = "Default",
                ["[Revolver]"] = "Default",
                ["[Silencer]"] = "Default",
                ["[Glock]"] = "Default",
                ["[AR]"] = "Default",
                ["[AK47]"] = "Default",
                ["[SMG]"] = "Default",
                ["[P90]"] = "Default",
                ["[LMG]"] = "Default",
                ["[DrumGun]"] = "Default",
                ["[AUG]"] = "Default",
                ["[Rifle]"] = "Default",
                ["[SilencerAR]"] = "Default",
                ["[Shotgun]"] = "Default",
                ["[Drum-Shotgun]"] = "Default",
                ["[Deagle]"] = "Default",
                ["[Flintlock]"] = "Default",
            }
        },
    },
}

FLAT_KNIFE_MOUNT_ROTATIONS = {
    arcane = CFrame.new(0, 0, 0, 0, 1, 0, 1, 0, 0, 0, 0, -1), -- tip +1, long Y
    banana = CFrame.new(-0.4247, 0, 0, 0, 1, 0, 0, 0, 1, 1, 0, 0), -- tip +1, long Y
    banhammer = CFrame.new(0, 0, 0, 0, -1, 0, 0, 0, 1, -1, 0, 0), -- tip -1, long Y
    batsharp = CFrame.new(0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1), -- tip +1, long X
    blackmarker = CFrame.new(0, 0, 0, 0, 1, 0, 0, 0, 1, 1, 0, 0), -- tip +1, long Y
    bluemarker = CFrame.new(0, 0, 0, 0, 1, 0, 0, 0, 1, 1, 0, 0), -- tip +1, long Y
    boxcutter = CFrame.new(0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1), -- tip +1, long X
    boy = CFrame.new(0, 0.0096, 0, 0, 1, 0, 1, 0, 0, 0, 0, -1), -- tip +1, long Y
    brownmarker = CFrame.new(0, 0, 0, 0, 1, 0, 0, 0, 1, 1, 0, 0), -- tip +1, long Y
    buster = CFrame.new(0, 0, 0, 0, -1, 0, 0, 0, 1, -1, 0, 0), -- tip -1, long Y
    cartoon = CFrame.new(-0.0551, 0, 0, 0, -1, 0, 1, 0, 0, 0, 0, 1), -- tip -1, long Y
    cat = CFrame.new(0, 0, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0), -- tip +1, long Z
    cyankarambit = CFrame.new(0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1), -- tip +1, long X
    default = CFrame.new(0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1), -- tip +1, long X
    dragon = CFrame.new(0, 0.0192, 0.0037, 0, 1, 0, 1, 0, 0, 0, 0, -1), -- tip +1, long Y
    dualbayonets = CFrame.new(-0.6143, 0, 0, 0, 1, 0, 1, 0, 0, 0, 0, -1), -- tip +1, long Y
    duck = CFrame.new(0, 0, 0, 0, 1, 0, 1, 0, 0, 0, 0, -1), -- tip +1, long Y
    emerald = CFrame.new(0, 0, 0, 0, 1, 0, 1, 0, 0, 0, 0, -1), -- tip +1, long Y
    ["emerald-bayonet"] = CFrame.new(0.4596, -0.0317, 0.0013, 0, 1, 0, 1, 0, 0, 0, 0, -1), -- tip +1, long Y
    etheral = CFrame.new(-0.5006, -0.0136, 0.0063, 1, 0, 0, 0, 1, 0, 0, 0, 1), -- tip +1, long X
    galactic = CFrame.new(0, 0, 0, 0, 1, 0, 0, 0, 1, 1, 0, 0), -- tip +1, long Y
    ["galactic-red"] = CFrame.new(0, 0, 0, 0, 1, 0, 0, 0, 1, 1, 0, 0), -- tip +1, long Y
    girl = CFrame.new(0.1504, -0.1377, 0, 0, 1, 0, 1, 0, 0, 0, 0, -1), -- tip +1, long Y
    golden = CFrame.new(0, 0, 0, 0, 1, 0, 0, 0, 1, 1, 0, 0), -- tip +1, long Y
    gothic = CFrame.new(0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1), -- tip +1, long X
    gpoii = CFrame.new(0.0758, 0, 0, 0, 1, 0, 1, 0, 0, 0, 0, -1), -- tip +1, long Y
    greenmarker = CFrame.new(0, 0, 0, 0, 1, 0, 0, 0, 1, 1, 0, 0), -- tip +1, long Y
    grumpy = CFrame.new(-0.0154, 0.0023, -0.0061, 0, 1, 0, 1, 0, 0, 0, 0, -1), -- tip +1, long Y
    halloween23 = CFrame.new(-0.1677, 0.2552, 0, 0, -1, 0, 1, 0, 0, 0, 0, 1), -- tip -1, long Y
    icedout = CFrame.new(0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1), -- tip +1, long X
    katar = CFrame.new(0, 0, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0), -- tip -1, long Z
    kitchen = CFrame.new(0, 0, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0), -- tip +1, long Z
    kunai = CFrame.new(0, 0, 0, 0, -1, 0, 1, 0, 0, 0, 0, 1), -- tip -1, long Y
    love = CFrame.new(-0.5152, 0.0005, -0.017, 0, 1, 0, 1, 0, 0, 0, 0, -1), -- tip +1, long Y
    metal = CFrame.new(-0.2769, 0.0005, -0.0001, 0, -1, 0, 1, 0, 0, 0, 0, 1), -- tip -1, long Y
    military = CFrame.new(0, 0, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0), -- tip -1, long Z
    music = CFrame.new(0, 0, 0, 0, 1, 0, 1, 0, 0, 0, 0, -1), -- tip +1, long Y
    mystical = CFrame.new(0, 0, 0, 0, 1, 0, 1, 0, 0, 0, 0, -1), -- tip +1, long Y
    nightmare = CFrame.new(0, 0, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0), -- tip -1, long Z
    orangemarker = CFrame.new(0, 0, 0, 0, 1, 0, 0, 0, 1, 1, 0, 0), -- tip +1, long Y
    penguinicecream = CFrame.new(0, 0, 0, 0, -1, 0, 1, 0, 0, 0, 0, 1), -- tip -1, long Y
    pink = CFrame.new(0, 0, 0, 0, 1, 0, 1, 0, 0, 0, 0, -1), -- tip +1, long Y
    pinkmarker = CFrame.new(0, 0, 0, 0, 1, 0, 0, 0, 1, 1, 0, 0), -- tip +1, long Y
    portal = CFrame.new(0.1817, 0.0425, -0.0052, 0, -1, 0, 1, 0, 0, 0, 0, 1), -- tip -1, long Y
    purplemarker = CFrame.new(0, 0, 0, 0, 1, 0, 0, 0, 1, 1, 0, 0), -- tip +1, long Y
    rankedbayonet = CFrame.new(0.4595, -0.0317, 0.0013, 0, 1, 0, 1, 0, 0, 0, 0, -1), -- tip +1, long Y
    raygun = CFrame.new(-0.4638, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1), -- tip +1, long X
    redmarker = CFrame.new(0, 0, 0, 0, 1, 0, 0, 0, 1, 1, 0, 0), -- tip +1, long Y
    redtiger = CFrame.new(0, 0, 0, 0, 1, 0, 1, 0, 0, 0, 0, -1), -- tip +1, long Y
    reporterhammer = CFrame.new(0, 0, 0, 0, -1, 0, 0, 0, 1, -1, 0, 0), -- tip -1, long Y
    reptile = CFrame.new(0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1), -- tip +1, long X
    rgbdualbayonets = CFrame.new(-0.6143, 0, 0, 0, 1, 0, 1, 0, 0, 0, 0, -1), -- tip +1, long Y
    rgbkarambit = CFrame.new(0.0115, 0, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0), -- tip +1, long Z
    rosekarambit = CFrame.new(-0.5066, 0.1647, 0, 0, -1, 0, 1, 0, 0, 0, 0, 1), -- tip -1, long Y
    scissor = CFrame.new(0, 0, 0, -1, 0, 0, 0, 1, 0, 0, 0, -1), -- tip -1, long X
    screwdriver = CFrame.new(0, 0, 0, 0, 1, 0, 0, 0, 1, 1, 0, 0), -- tip +1, long Y
    shader = CFrame.new(0.0038, 0.0011, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1), -- tip +1, long X
    shadow = CFrame.new(0, 0, 0, 0, 1, 0, 1, 0, 0, 0, 0, -1), -- tip +1, long Y
    shark = CFrame.new(-0.1571, 0, 0.0549, 0, 1, 0, 0, 0, 1, 1, 0, 0), -- tip +1, long Y
    shortcake = CFrame.new(0, 0, 0, 0, 1, 0, 0, 0, 1, 1, 0, 0), -- tip +1, long Y
    shrimp = CFrame.new(-0.0862, 0, 0, 0, -1, 0, 1, 0, 0, 0, 0, 1), -- tip -1, long Y
    soulii = CFrame.new(0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1), -- tip +1, long X
    spatula = CFrame.new(0, 0, 0, 0, 1, 0, 0, 0, 1, 1, 0, 0), -- tip +1, long Y
    spooky = CFrame.new(-0.0152, 0.0127, -0.0001, 0, 1, 0, 1, 0, 0, 0, 0, -1), -- tip +1, long Y
    sushi = CFrame.new(0, 0, 0, 0, 1, 0, 1, 0, 0, 0, 0, -1), -- tip +1, long Y
    undead = CFrame.new(0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1), -- tip +1, long X
    vip = CFrame.new(-0.2063, 0, 0, 0, 1, 0, 0, 0, 1, 1, 0, 0), -- tip +1, long Y
    void = CFrame.new(-0.1538, 0.0427, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1), -- tip +1, long X
    wildwest = CFrame.new(-0.0624, 0, -0.0005, 0, 1, 0, 1, 0, 0, 0, 0, -1), -- tip +1, long Y
    wire = CFrame.new(0, 0, 0, 0, 1, 0, 0, 0, 1, 1, 0, 0), -- tip +1, long Y
    beary = CFrame.new(0, 0, 0, 0, 1, 0, 1, 0, 0, 0, 0, -1), -- tip +1, v3-handle
    bit = CFrame.new(0, 0, 0, 0, 1, 0, 0, 0, 1, 1, 0, 0), -- tip +1, v3-handle
    brainrot = CFrame.new(0, 0, 0, 0, 1, 0, 0, 0, 1, 1, 0, 0), -- tip +1, v3-axis
    butterfly = CFrame.new(0, 0, 0, 0, 1, 0, 1, 0, 0, 0, 0, -1), -- tip +1, v3-handle
    candy = CFrame.new(0, 0, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0), -- tip +1, v3-axis
    candyskewer = CFrame.new(0, 0, 0, 0, 1, 0, 1, 0, 0, 0, 0, -1), -- tip +1, v3-axis
    chainscythe = CFrame.new(0, 0, 0, 0, 1, 0, 0, 0, 1, 1, 0, 0), -- tip +1, v3-axis
    crystalkarambit = CFrame.new(0, 0, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0), -- tip +1, v3-axis
    cupid = CFrame.new(0, 0, 0, 0, 1, 0, 1, 0, 0, 0, 0, -1), -- tip +1, v3-handle
    dog = CFrame.new(0, 0, 0, 0, 1, 0, 1, 0, 0, 0, 0, -1), -- tip +1, v3-axis
    dualcryptos = CFrame.new(0, 0, 0, 0, 1, 0, 0, 0, 1, 1, 0, 0), -- tip +1, v3-handle
    emeraldbutterfly = CFrame.new(0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1), -- tip +1, v3-axis
    eternal = CFrame.new(0, 0, 0, 0, 1, 0, 0, 0, 1, 1, 0, 0), -- tip +1, v3-axis
    ether = CFrame.new(0, 0, 0, 0, 1, 0, 0, 0, 1, 1, 0, 0), -- tip +1, v3-handle
    frog = CFrame.new(0, 0, 0, 0, 1, 0, 1, 0, 0, 0, 0, -1), -- tip +1, v3-axis
    galaxykarambit = CFrame.new(0, 0, 0, 0, -1, 0, 1, 0, 0, 0, 0, 1), -- tip -1, v3-handle
    gingerbread = CFrame.new(0, 0, 0, 0, -1, 0, 0, 0, 1, -1, 0, 0), -- tip -1, v3-handle
    halloween26 = CFrame.new(0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1), -- tip +1, v3-verts
    heartbreak = CFrame.new(0, 0, 0, 0, -1, 0, 1, 0, 0, 0, 0, 1), -- tip -1, v3-verts
    hoodmas = CFrame.new(0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1), -- tip +1, v3-handle
    icesword = CFrame.new(0, 0, 0, 0, 1, 0, 0, 0, 1, 1, 0, 0), -- tip +1, v3-axis
    jade = CFrame.new(0, 0, 0, 0, 1, 0, 1, 0, 0, 0, 0, -1), -- tip +1, v3-axis
    jellyfish = CFrame.new(0, 0, 0, 0, 1, 0, 1, 0, 0, 0, 0, -1), -- tip +1, v3-handle
    mon = CFrame.new(0, 0, 0, 0, 1, 0, 0, 0, 1, 1, 0, 0), -- tip +1, v3-handle
    moon = CFrame.new(0.0198, 0.0721, 0, -1, 0, 0, 0, 1, 0, 0, 0, -1), -- tip -1, v3-verts
    pairedclaws = CFrame.new(0, 0.54, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0), -- tip -1, v3-verts
    paper = CFrame.new(0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1), -- tip +1, v3-axis
    popsicle = CFrame.new(0, 0, 0, 0, 1, 0, 0, 0, 1, 1, 0, 0), -- tip +1, v3-axis
    popsicle2 = CFrame.new(0, 0, 0, 0, 1, 0, 0, 0, 1, 1, 0, 0), -- tip +1, v3-axis
    pumpkincat = CFrame.new(0, 0, 0, 0, -1, 0, 1, 0, 0, 0, 0, 1), -- tip -1, v3-handle
    rgbbutterfly = CFrame.new(0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1), -- tip +1, v3-axis
    runic = CFrame.new(0, 0, 0, 0, 1, 0, 1, 0, 0, 0, 0, -1), -- tip +1, v3-verts
    sakura = CFrame.new(1.1232, 0, 0, 0, -1, 0, 1, 0, 0, 0, 0, 1), -- tip -1, v3-verts
    solar = CFrame.new(0, -0.009, 0, 0, 1, 0, 1, 0, 0, 0, 0, -1), -- tip +1, v3-verts
    soul = CFrame.new(0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1), -- tip +1, v3-axis
    stars = CFrame.new(0, 0, 0, 0, 1, 0, 1, 0, 0, 0, 0, -1), -- tip +1, v3-handle
    vampire = CFrame.new(0, 0, 0, 0, -1, 0, 1, 0, 0, 0, 0, 1), -- tip -1, v3-verts
    watermelon = CFrame.new(0, 0, 0, 0, 1, 0, 0, 0, 1, 1, 0, 0), -- tip +1, v3-handle
    whitetanto = CFrame.new(0, 0, 0, 0, 1, 0, 1, 0, 0, 0, 0, -1), -- tip +1, v3-axis
    winterkarambit = CFrame.new(0, 0, 0, 0, 1, 0, 1, 0, 0, 0, 0, -1), -- tip +1, v3-verts
    wither = CFrame.new(0.1136, -0.0537, 0, 0, -1, 0, 1, 0, 0, 0, 0, 1), -- tip -1, v3-verts
    world = CFrame.new(0, 0, 0, 0, -1, 0, 1, 0, 0, 0, 0, 1), -- tip -1, v3-verts
    xmas = CFrame.new(0, 0, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0), -- tip +1, v3-handle
    xmas24 = CFrame.new(0, 0, 0, 0, -1, 0, 0, 0, 1, -1, 0, 0), -- tip -1, v3-handle
    xmas25 = CFrame.new(0, 0, 0, 0, -1, 0, 0, 0, 1, -1, 0, 0), -- tip -1, v3-verts
}

local function _tagOf(plr)
    if not plr then return nil end
    local tag = state.PlayerTags[plr.UserId]
    if tag == "whitelist" or tag == "priority" then return tag end
    return nil
end

local function _charPlayer(inst)
    local model = inst
    while model and model ~= workspace do
        if model:IsA("Model") then
            local plr = services.Players:GetPlayerFromCharacter(model)
            if plr then return plr end
        end
        model = model.Parent
    end
    return nil
end

local function _avoidWhitelist(origin, direction, maxDist)
    local dist = maxDist or 500
    if dist < 10 then dist = 10 end
    if dist > 2000 then dist = 2000 end
    local dir = direction
    local ignore = { camera }
    if LocalPlayer.Character then table.insert(ignore, LocalPlayer.Character) end
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = ignore
    for attempt = 1, 10 do
        local hit = workspace:Raycast(origin, dir * dist, params)
        if not hit then return dir end
        local plr = _charPlayer(hit.Instance)
        if not plr or _tagOf(plr) ~= "whitelist" then return dir end
        local angle = math.rad(6 + attempt * 4)
        local side = Vector3.new(0, 1, 0):Cross(dir)
        if side.Magnitude < 0.001 then side = Vector3.new(1, 0, 0) else side = side.Unit end
        local axis = (attempt % 2 == 0) and Vector3.new(0, 1, 0) or side
        dir = CFrame.fromAxisAngle(axis, angle):VectorToWorldSpace(dir)
    end
    return dir
end

local skinLoaderLoaded = false
local _skinOk, _skinErr = pcall(function()
    local v1 = unpack or table.unpack
    if not LPH_OBFUSCATED or LPH_OBFUSCATED == nil then
        function LPH_JIT_MAX(...) return ... end
        function LPH_NO_VIRTUALIZE(...) return ... end
    end
    local Players = services.Players
    local Workspace = workspace
    local RunService = services.RunService
    local ReplicatedStorage = services.ReplicatedStorage
    local LocalPlayer = Players.LocalPlayer
    local rad = math.rad
    local new = CFrame.new
    local new2 = Vector3.new
    local _pcall = pcall
    local _xpcall = xpcall
    local wait = task.wait
    local function v16(p1)
        warn("[SkinChanger Error]:", (tostring(p1)))
        return p1
    end
    local SkinAssets = ReplicatedStorage:FindFirstChild("SkinAssets")
    local t1, t2, t3 = {}, {}, {}
    local u21
    function t1.Register(p2)
        local v36 = type(p2) ~= "table"
        if not v36 then v36 = type(p2.Name) ~= "string" end
        if v36 then return false end
        table.insert(t2, p2)
        if type(p2.GameIds) == "table" then
            for _, v in ipairs(p2.GameIds) do
                if type(v) == "number" then t3[v] = p2 end
            end
        end
        return true
    end
    function t1.HasFeature(p3, p4)
        if not p4 then p4 = t1.ResolveGameDefinition() end
        local v41 = not p4
        if not v41 then v41 = type(p4.Features) ~= "table" end
        if v41 then return false end
        return p4.Features[p3] == true
    end
    t1.ResolveGameDefinition = function() return u21 end
    local Register = t1.Register
    Register({
        Name = "Da Hood",
        GameIds = { 1008451066 },
        Features = { SkinChanger = true },
        Metadata = { UsesBodyEffects = true, KnockedValueName = "K.O", GrabConstraintName = "GRABBING_CONSTRAINT" },
        Remotes = { MainEvent = { Root = "ReplicatedStorage", Path = { "MainEvent" }, ClassName = "RemoteEvent", Timeout = 12 } },
        ShootGun = { Emulate = true, CleanLocalScripts = true, Remote = "MainEvent", Args = { "Handle", "MuzzlePos", "HitPosition", "HitInstance", "HitNormal" }, ServerTime = "Shotgun" }
    })
    u21 = t3[game.GameId]
    if not u21 then
        for _, v in ipairs(t2) do
            local Match = v.Match
            if Match then Match = type(v.Match) == "function" end
            if Match then
                local v30, v31 = _pcall(v.Match)
                if v30 then v30 = v31 == true end
                if v30 then break end
            end
        end
    end
    if t1.HasFeature("SkinChanger") then
        (function()
            local t13 = {
                value1 = function() return shared.Saved.GunModifiers.SkinChanger end,
                value2 = {}, value3 = {}, value4 = {},
                value5 = SkinAssets,
                value6 = ReplicatedStorage:FindFirstChild("SkinModules"),
                value7 = nil
            }
            local function v43(p5)
                local v77 = p5:lower():gsub(" ", "")
                local v78 = v77 == "goldenagetanto"
                if not v78 then v78 = v77 == "gpo-knife" end
                if not v78 then v78 = v77 == "gpo-knifeprestige" end
                if not v78 then v78 = v77 == "heaven" end
                if not v78 then v78 = v77 == "lovekukri" end
                if not v78 then v78 = v77 == "purpledagger" end
                if not v78 then v78 = v77 == "bluedagger" end
                if not v78 then v78 = v77 == "greendagger" or v77 == "reddagger" end
                return v78
            end
            local function v44(p6, p7)
                local t14 = {}
                local _next = next
                local v84, v85 = p6:GetDescendants()
                while true do
                    local v86
                    v85, v86 = _next(v84, v85)
                    if not v85 then break end
                    if v86:IsA("BasePart") then
                        local v87 = v86.Name == "Handle.R"
                        if not v87 then
                            v87 = p6 == v86.Parent
                            if v87 then v87 = v86.Name == "Handle" end
                        end
                        if not v87 then
                            local _skinclone = v86:GetAttribute("_skinclone")
                            if not _skinclone then
                                _skinclone = p7
                                if p7 then _skinclone = v86 == p7 or v86:IsDescendantOf(p7) end
                            end
                            if not _skinclone then
                                t14[v86] = { Transparency = v86.Transparency, LocalTransparencyModifier = v86.LocalTransparencyModifier }
                                v86.Transparency = 1
                                v86.LocalTransparencyModifier = 1
                            end
                        end
                    end
                end
                return t14
            end
            local function v45(p8)
                if not p8 then return end
                local _next = next
                local v93
                while true do
                    local v94
                    v93, v94 = _next(p8, v93)
                    if not v93 then break end
                    local v95 = v93
                    if v93 then v95 = v93.Parent if v95 then v95 = type(v94) == "table" end end
                    if v95 then
                        v93.Transparency = v94.Transparency
                        v93.LocalTransparencyModifier = v94.LocalTransparencyModifier
                    end
                end
            end
            local function v46(p9, p10)
                local v98 = t13.value3[p9]
                local v99 = p10
                if p10 then v99 = v98 and v98.hiddenParts end
                local v100 = v99 or nil
                if v98 then
                    if v98.track then v98.track:Stop() v98.track:Destroy() v98.track = nil end
                    if v98.welds then
                        local _next = next
                        local welds = v98.welds
                        local v103
                        while true do
                            local v104
                            v103, v104 = _next(welds, v103)
                            if not v103 then break end
                            if v104 then v104:Destroy() end
                        end
                    end
                    if v98.sounds then
                        local _next = next
                        local sounds = v98.sounds
                        local v107
                        while true do
                            local v108
                            v107, v108 = _next(sounds, v107)
                            if not v107 then break end
                            if v108 and v108.Parent then v108:Destroy() end
                        end
                    end
                    if not p10 then v45(v98.hiddenParts) v100 = nil end
                end
                local Default = p9:FindFirstChild("Default")
                if Default then
                    local _next = next
                    local v112, v113 = Default:GetChildren()
                    while true do
                        local v114
                        v113, v114 = _next(v112, v113)
                        if not v113 then break end
                        local v115 = v114.Name == "Handle.R"
                        if not v115 then v115 = v114:GetAttribute("_skinclone") end
                        if v115 then v114:Destroy() end
                    end
                end
                t13.value3[p9] = nil
                return v100
            end
            function t13.value8(p11, p12, p13)
                if not v43(p13) then return end
                if p11 ~= p12.Parent then return end
                local Humanoid = p11:FindFirstChild("Humanoid")
                local RightHand = p11:FindFirstChild("RightHand")
                if not Humanoid or not RightHand then return end
                local v121 = t13.value3[p12]
                local v122 = v121
                if v122 then
                    v122 = v121.welds
                    if v122 then v122 = #v121.welds > 0 end
                end
                if v122 then
                    local Default = p12:FindFirstChild("Default")
                    if Default then Default = p12:FindFirstChild("Default"):FindFirstChild("Handle.R") end
                    if Default and Default.Parent then
                        local Motor6D = Default:FindFirstChildOfClass("Motor6D")
                        if Motor6D then Motor6D.Part0 = RightHand end
                        if not v121.hiddenParts then
                            local v125
                            local _next = next
                            local v127, v128 = p12:FindFirstChild("Default"):GetChildren()
                            local v129
                            repeat
                                v128, v129 = _next(v127, v128)
                            until not v128 or v129:GetAttribute("_skinclone")
                            if v128 then v125 = v129 end
                            v121.hiddenParts = v44(p12, v125)
                        end
                        local Animator = Humanoid:FindFirstChildOfClass("Animator")
                        if Animator then
                            local v132 = p13:lower():gsub(" ", "")
                            local s1, s2
                            if v132 == "goldenagetanto" then s1 = "rbxassetid://13473404819" s2 = "rbxassetid://5917819099" end
                            if v132 == "gpo-knife" or v132 == "gpo-knifeprestige" then s1 = "rbxassetid://14014278925" s2 = "rbxassetid://4604390759" end
                            if v132 == "heaven" then s1 = "rbxassetid://14500266726" s2 = "rbxassetid://14489860007" end
                            if v132 == "purpledagger" then s1 = "rbxassetid://17824999722" s2 = "rbxassetid://17822743153" end
                            if v132 == "bluedagger" then s1 = "rbxassetid://17824995184" s2 = "rbxassetid://17822737046" end
                            if v132 == "greendagger" then s1 = "rbxassetid://17825004320" s2 = "rbxassetid://17822741762" end
                            if v132 == "reddagger" then s1 = "rbxassetid://17825008844" s2 = "rbxassetid://17822952417" end
                            if s1 then
                                if v121.track then v121.track:Stop() v121.track:Destroy() v121.track = nil end
                                local Animation = Instance.new("Animation")
                                Animation.AnimationId = s1
                                local track = Animator:LoadAnimation(Animation)
                                track.Looped = false
                                track:Play()
                                v121.track = track
                                Animation:Destroy()
                                track.Ended:Once(function()
                                    if v121.track == track then v121.track = nil end
                                    track:Destroy()
                                end)
                            end
                            if s2 then
                                local Sound = Instance.new("Sound")
                                Sound.SoundId = s2
                                Sound.Parent = Workspace
                                Sound:Play()
                                table.insert(v121.sounds, Sound)
                                Sound.Ended:Connect(function() Sound:Destroy() end)
                            end
                        end
                        return
                    end
                end
                local v138 = v46(p12, true)
                t13.value3[p12] = { track = nil, welds = {}, sounds = {}, hiddenParts = v138 }
                local v139 = t13.value3[p12]
                local Default = p12:FindFirstChild("Default")
                if not Default then return end
                if not v139.hiddenParts then v139.hiddenParts = v44(p12, nil) end
                local value6 = t13.value6
                if value6 then value6 = t13.value6:FindFirstChild("Knives") end
                if not value6 then return end
                local p13_2 = value6:FindFirstChild(p13)
                if not p13_2 then return end
                local clone = p13_2:Clone()
                clone.Name = p13
                clone:SetAttribute("_skinclone", true)
                local Part = Instance.new("Part")
                Part.Name = "Handle.R"
                Part.Transparency = 1
                Part.CanCollide = false
                Part.Anchored = false
                Part.Size = new2(0.001, 0.001, 0.001)
                Part.Massless = true
                Part.Parent = Default
                local Motor6D = Instance.new("Motor6D")
                Motor6D.Name = "Handle.R"
                Motor6D.Part0 = RightHand
                Motor6D.Part1 = Part
                Motor6D.Parent = Part
                local v147, s3, s4
                local v149 = p13:lower():gsub(" ", "")
                if v149 == "goldenagetanto" then v147 = new(0, -0.2, -1.2) * CFrame.Angles(rad(90), rad(263.7), rad(180)) s3 = "rbxassetid://13473404819" s4 = "rbxassetid://5917819099" end
                if v149 == "gpo-knife" or v149 == "gpo-knifeprestige" then v147 = new(0, -0.32, -1.07) * CFrame.Angles(rad(90), rad(-97.4), rad(90)) s3 = "rbxassetid://14014278925" s4 = "rbxassetid://4604390759" end
                if v149 == "heaven" then v147 = new(-0.02, -0.82, 0.2) * CFrame.Angles(rad(64.42), rad(3.79), rad(0)) s3 = "rbxassetid://14500266726" s4 = "rbxassetid://14489860007" end
                if v149 == "lovekukri" then v147 = new(-0.14, 0.14, -1.62) * CFrame.Angles(rad(-90), rad(180), rad(-4.97)) end
                if v149 == "purpledagger" then v147 = new(-0.13, -0.24, -1.8) * CFrame.Angles(rad(89.05), rad(96.63), rad(180)) s3 = "rbxassetid://17824999722" s4 = "rbxassetid://17822743153" end
                if v149 == "bluedagger" then v147 = new(-0.13, -0.24, -1.8) * CFrame.Angles(rad(89.05), rad(96.63), rad(180)) s3 = "rbxassetid://17824995184" s4 = "rbxassetid://17822737046" end
                if v149 == "greendagger" then v147 = new(-0.13, -0.24, -1.07) * CFrame.Angles(rad(89.05), rad(96.63), rad(180)) s3 = "rbxassetid://17825004320" s4 = "rbxassetid://17822741762" end
                if v149 == "reddagger" then v147 = new(-0.13, -0.24, -1.07) * CFrame.Angles(rad(89.05), rad(96.63), rad(180)) s3 = "rbxassetid://17825008844" s4 = "rbxassetid://17822952417" end
                if not v147 then return end
                if clone:IsA("Model") then
                    if not clone.PrimaryPart then
                        local _next = next
                        local v152, v153 = clone:GetChildren()
                        local v154
                        repeat
                            v153, v154 = _next(v152, v153)
                        until not v153 or v154:IsA("BasePart")
                        if v153 then clone.PrimaryPart = v154 end
                    end
                    if clone.PrimaryPart then
                        local _next = next
                        local v157, v158 = clone:GetDescendants()
                        while true do
                            local v159
                            v158, v159 = _next(v157, v158)
                            if not v158 then break end
                            if v159:IsA("BasePart") then
                                v159.CanCollide = false
                                v159.Massless = true
                                v159.Anchored = false
                                local Weld = Instance.new("Weld")
                                Weld.Part0 = Part
                                Weld.Part1 = v159
                                Weld.C0 = v147
                                Weld.C1 = v159.CFrame:ToObjectSpace(clone.PrimaryPart.CFrame)
                                Weld.Parent = v159
                                table.insert(v139.welds, Weld)
                            end
                        end
                    end
                    clone.Parent = Default
                elseif clone:IsA("BasePart") then
                    clone.CanCollide = false
                    clone.Massless = true
                    clone.Anchored = false
                    clone.Parent = Default
                    local Weld = Instance.new("Weld")
                    Weld.Part0 = Part
                    Weld.Part1 = clone
                    Weld.C0 = v147
                    Weld.Parent = clone
                    table.insert(v139.welds, Weld)
                end
                v139.hiddenParts = v44(p12, clone)
                local Animator = Humanoid:FindFirstChildOfClass("Animator")
                if not Animator then Animator = Instance.new("Animator") Animator.Parent = Humanoid end
                if s3 then
                    local Animation = Instance.new("Animation")
                    Animation.AnimationId = s3
                    local track = Animator:LoadAnimation(Animation)
                    track.Looped = false
                    track:Play()
                    v139.track = track
                    Animation:Destroy()
                    track.Ended:Once(function()
                        if v139.track == track then v139.track = nil end
                        track:Destroy()
                    end)
                end
                if s4 then
                    local Sound = Instance.new("Sound")
                    Sound.SoundId = s4
                    Sound.Parent = Workspace
                    Sound:Play()
                    table.insert(v139.sounds, Sound)
                    Sound.Ended:Connect(function() Sound:Destroy() end)
                end
            end
            t13.value9 = nil
            local function v47()
                if t13.value7 then return t13.value7 end
                local value6 = t13.value6
                if value6 then value6 = t13.value6:IsA("ModuleScript") end
                if value6 then
                    t13.value9 = t13.value6:Clone()
                    local t15, v168 = _xpcall(require, v16, t13.value9)
                    if t15 then
                        t13.value7 = v168
                        shared.VavilonSkinModule = v168
                    end
                end
                return t13.value7
            end
            local function v48(p14, p15)
                local v171 = v47()
                if not v171 then return nil end
                local v172 = v171[p14] or v171["[" .. p14:gsub("%[", ""):gsub("%]", "") .. "]"]
                if not v172 then return nil end
                return v172[p15] or v172[p15:gsub("-", " ")] or v172[p15:gsub("-", "")]
            end
            function t13.value10(p16, _, p18)
                if not t13.value6 then return nil end
                if p18 then
                    local v176 = p16:lower():gsub(" ", "")
                    local Knives = t13.value6:FindFirstChild("Knives")
                    if Knives then
                        local _next = next
                        local v180, v181 = Knives:GetChildren()
                        local v183
                        repeat
                            local g182 = false
                            repeat
                                while true do
                                    v181, v183 = _next(v180, v181)
                                    if not v181 then return nil end
                                    if v183:IsA("MeshPart") then break end
                                    if v183:IsA("Folder") or v183:IsA("Model") then
                                        local v184 = p16 == v183.Name
                                        if not v184 then v184 = v176 == v183.Name:lower():gsub(" ", "") end
                                        if v184 then
                                            local _next2 = next
                                            local v186, v187 = v183:GetChildren()
                                            local v188
                                            repeat
                                                v187, v188 = _next2(v186, v187)
                                            until not v187 or v188:IsA("MeshPart")
                                            if v187 then return v188 end
                                        end
                                    end
                                end
                                local v189 = p16 == v183.Name
                                if not v189 then v189 = v176 == v183.Name:lower():gsub(" ", "") end
                            until v189
                        until not g182
                        return v183
                    end
                    return nil
                end
                local Meshes = t13.value6:FindFirstChild("Meshes")
                if not Meshes then return nil end
                local t16 = { p16, p16:gsub(" ", ""), p16:gsub(" ", "_") }
                local _next = next
                local v193, v200
                repeat
                    local v196
                    repeat
                        local v195
                        v193, v195 = _next(t16, v193)
                        if not v193 then return nil end
                        v196 = Meshes:FindFirstChild(v195)
                    until v196
                    local _next3 = next
                    local v198, v199 = v196:GetChildren()
                    repeat
                        v199, v200 = _next3(v198, v199)
                    until not v199 or v200:IsA("MeshPart")
                until not v199
                return v200
            end
-- Per-skin mount frames for flat (non-special) knife skins, derived
-- from the actual SkinModules mesh geometry: blade long axis -> Default
-- tip direction (+X), blade wide axis -> up, assembly bbox center
-- aligned with the Default knife center. Skins missing here (private
-- meshes) fall back to the bbox heuristic below.
            local cFrame = CFrame.new(-0.00207519531, 0.0318723917, 0.0401077271, 0, 0, -1, 0, 1, 0, 1, 0, 0)
            t13.value11 = { ["[Silencer]:Electric"] = cFrame, ["[Glock]:Electric"] = cFrame }
            function t13.value12(p19, p20, p21)
                local v204 = p21
                if p21 then v204 = p21.CFrame if v204 then v204 = typeof(p21.CFrame) == "CFrame" end end
                if v204 then return p21.CFrame end
                local v205 = t13.value11[p19.Name .. ":" .. p20]
                if not v205 then v205 = CFrame.new() end
                return v205
            end
            local function v51(p22, p23, p24)
                local t17 = {}
                local t18 = { Muzzle = true, Aim = true }
                local _next = next
                local v212, v213 = p22:GetDescendants()
                while true do
                    local v214
                    v213, v214 = _next(v212, v213)
                    if not v213 then break end
                    if v214:IsA("BasePart") then
                        local v215 = p24
                        if p24 then v215 = v214 == p24 or v214:IsDescendantOf(p24) end
                        if not v215 and not t18[v214.Name] and (v214 == p23 or v214:IsDescendantOf(p23)) then
                            t17[v214] = v214.Transparency
                            v214.Transparency = 1
                        end
                    end
                end
                return t17
            end
            function t13.value13(p25, p26, p27)
                local clone = p26:Clone()
                clone.Anchored = false
                clone.CanCollide = false
                clone.Name = "\000"
                clone.CFrame = p25.CFrame
                local Weld = Instance.new("Weld")
                Weld.Part0 = clone
                Weld.Part1 = p25
                Weld.C0 = p27:Inverse()
                Weld.Name = "\000"
                Weld.Parent = clone
                p25.Transparency = 1
                clone.Parent = p25
                return clone
            end
            function t13.value14(p28, p29)
                if not p28 or p28.TextureID == nil then return nil end
                local TextureID = p28.TextureID
                local v224 = typeof(TextureID) == "Instance"
                if v224 then v224 = TextureID:IsA("MeshPart") end
                if v224 then return TextureID end
                if not t13.value6 then return nil end
                local Meshes = t13.value6:FindFirstChild("Meshes")
                if not Meshes then return nil end
                local p29_2 = Meshes:FindFirstChild(p29)
                if not p29_2 then
                    p29_2 = Meshes:FindFirstChild(p29:gsub(" ", ""))
                    if not p29_2 then
                        local t19 = { p29:gsub(" ", "_") }
                        p29_2 = Meshes:FindFirstChild(v1(t19))
                        if not p29_2 then
                            local t20 = { p29:gsub("-", " ") }
                            p29_2 = Meshes:FindFirstChild(v1(t20))
                            if not p29_2 then p29_2 = Meshes:FindFirstChild(p29:gsub("-", "")) end
                        end
                    end
                end
                if not p29_2 then return nil end
                local v229 = type(TextureID) == "string" and TextureID or TextureID.Name
                if v229 and v229 ~= "" then
                    local v230 = p29_2:FindFirstChild(v229)
                    local v231 = v230
                    if v230 then v231 = v230:IsA("MeshPart") end
                    if v231 then return v230 end
                end
                return nil
            end
            function t13.value15(p30, p31)
                if not t13.value5 then return nil end
                local GunShootSounds = t13.value5:FindFirstChild("GunShootSounds")
                if not GunShootSounds then return nil end
                local p30_2 = GunShootSounds:FindFirstChild(p30)
                if not p30_2 then return nil end
                local p31_2 = p30_2:FindFirstChild(p31)
                if not p31_2 then
                    local t21 = { p31:gsub("-", " ") }
                    p31_2 = p30_2:FindFirstChild(v1(t21))
                    if not p31_2 then p31_2 = p30_2:FindFirstChild(p31:gsub("-", "")) end
                end
                local v238 = p31_2
                if p31_2 then v238 = p31_2:IsA("StringValue") end
                if v238 then return p31_2.Value end
                return nil
            end
            local function v52(p32, p33, p34)
                local v242 = not t13.value5
                if not v242 then v242 = not p32 or not p33 end
                if v242 then return end
                local v243 = t13.value2[p32]
                if not v243 then return end
                local GunHandleParticle = t13.value5:FindFirstChild("GunHandleParticle")
                if not GunHandleParticle then return end
                local p34_2 = GunHandleParticle:FindFirstChild(p34)
                if not p34_2 then
                    p34_2 = GunHandleParticle:FindFirstChild(p34:gsub("-", " "))
                    if not p34_2 then p34_2 = GunHandleParticle:FindFirstChild(p34:gsub("-", "")) end
                end
                if not p34_2 then return end
                local ParticleEmitter = p34_2:FindFirstChildOfClass("ParticleEmitter")
                if not ParticleEmitter then return end
                local clone = ParticleEmitter:Clone()
                clone.Parent = p33
                clone.Name = "\000"
                table.insert(v243.ClonedChildren, clone)
            end
            function t13.value16(p35)
                if not p35 or not t13.value2[p35] then return end
                v46(p35)
                local v249 = t13.value2[p35]
                if v249.Connections then
                    local _next = next
                    local Connections = v249.Connections
                    local v252
                    while true do
                        local v253
                        v252, v253 = _next(Connections, v252)
                        if not v252 then break end
                        if v253 and v253.Connected then v253:Disconnect() end
                    end
                end
                local v254
                local _next = next
                local v256 = v249.ClonedChildren or {}
                while true do
                    local v257
                    v254, v257 = _next(v256, v254)
                    if not v254 then break end
                    if v257 and v257.Parent then v257:Destroy() end
                end
                if v249.HiddenParts then
                    local _next4 = next
                    local HiddenParts = v249.HiddenParts
                    local v260
                    while true do
                        local v261
                        v260, v261 = _next4(HiddenParts, v260)
                        if not v260 then break end
                        if v260 and v260.Parent then v260.Transparency = v261 end
                    end
                end
                local Default = v249.Default
                if Default then Default = v249.Default.Parent end
                if Default then
                    local _next5 = next
                    local v264, v265 = v249.Default:GetChildren()
                    while true do
                        local v266
                        v265, v266 = _next5(v264, v265)
                        if not v265 then break end
                        if v266.Name == "\000" then v266:Destroy() end
                    end
                    v249.Default.Transparency = v249.OriginalTransparency or 0
                    v249.Default.LocalTransparencyModifier = v249.OriginalLTM or 0
                    v249.Default.TextureID = v249.OriginalTextureID or ""
                end
                local _next6 = next
                local v268, v269 = p35:GetChildren()
                while true do
                    local v270
                    v269, v270 = _next6(v268, v269)
                    if not v269 then break end
                    if v270.Name == "\000" then v270:Destroy() end
                end
                if v249.OriginalGripCFrame then _pcall(function() p35.GripCFrame = v249.OriginalGripCFrame end) end
                local ShootSound = v249.ShootSound
                if ShootSound then ShootSound = v249.OriginalShootSoundId end
                if ShootSound then v249.ShootSound.SoundId = v249.OriginalShootSoundId end
                local Handle = p35:FindFirstChild("Handle")
                if Handle then
                    Handle:SetAttribute("SkinName", v249.OriginalSkinName or "")
                    local _next7 = next
                    local v275, v276 = Handle:GetChildren()
                    while true do
                        local v277
                        v276, v277 = _next7(v275, v276)
                        if not v276 then break end
                        if v277.Name == "\000" then v277:Destroy() end
                    end
                end
                t13.value2[p35] = nil
            end
            function t13.value17(p36, p37)
                if not p36 then return end
                local v280 = t13.value2[p36]
                local g288, g303, g324
                if v280 then v280 = p37 == t13.value2[p36].SkinName end
                if v280 then return end
                local Handle = p36:FindFirstChild("Handle")
                if not Handle then return end
                local Default = p36:FindFirstChild("Default")
                local v283 = not Default
                if not v283 then v283 = not Default:IsA("MeshPart") end
                if v283 then
                    Default = Handle:FindFirstChildOfClass("MeshPart")
                    if not Default then
                        local _next = next
                        local v285, v286 = p36:GetDescendants()
                        local v287
                        repeat
                            v286, v287 = _next(v285, v286)
                        until not v286 or v287:IsA("MeshPart")
                        if v286 then Default = v287 end
                    end
                end
                if not Default then
                    local v289 = p36.Name:lower():find("knife") ~= nil
                    if not v289 then v289 = p36.Name == "[Knife]" end
                    if v289 then
                        if t13.value2[p36] then t13.value16(p36) end
                        local v290 = v48(p36.Name, p37)
                        local v291, v292 = _pcall(function() return p36.GripCFrame end)
                        local value2 = t13.value2
                        local v294 = Handle:GetAttribute("SkinName") or ""
                        local v295 = v291 and v292
                        if not v295 then v295 = CFrame.new() end
                        value2[p36] = { SkinName = p37, OriginalSkinName = v294, OriginalGripCFrame = v295, ClonedChildren = {}, Connections = {} }
                        Handle:SetAttribute("SkinName", p37)
                        local connection = Handle:GetAttributeChangedSignal("SkinName"):Connect(function()
                            if Handle:GetAttribute("SkinName") ~= p37 then Handle:SetAttribute("SkinName", p37) end
                        end)
                        table.insert(t13.value2[p36].Connections, connection)
                        local v297 = v290
                        if v297 then v297 = v290.CFrame if v297 then v297 = typeof(v290.CFrame) == "CFrame" end end
                        if v297 then _pcall(function() p36.GripCFrame = v290.CFrame end) end
                        return
                    end
                    return
                end
                local v298
                local _next = next
                local v300, v301 = p36:GetDescendants()
                local v302
                repeat
                    v301, v302 = _next(v300, v301)
                until not v301 or v302:IsA("Sound") and (v302.Name == "Shoot" or v302.Name == "ShootSound")
                if v301 then v298 = v302 end
                if t13.value2[p36] then t13.value16(p36) end
                local value2 = t13.value2
                local TextureID = Default.TextureID
                local DefaultTransparency = Default.Transparency
                local v308 = Handle:GetAttribute("SkinName") or ""
                local v309 = Default
                local v310 = v298 and v298.SoundId or nil
                value2[p36] = { SkinName = p37, OriginalTextureID = TextureID, OriginalTransparency = DefaultTransparency, OriginalSkinName = v308, Default = v309, ShootSound = v298, OriginalShootSoundId = v310, ClonedChildren = {}, Connections = {}, HiddenParts = {} }
                Handle:SetAttribute("SkinName", p37)
                local connection = Handle:GetAttributeChangedSignal("SkinName"):Connect(function()
                    if Handle:GetAttribute("SkinName") ~= p37 then Handle:SetAttribute("SkinName", p37) end
                end)
                table.insert(t13.value2[p36].Connections, connection)
                local v312 = p36.Name:lower():find("knife") ~= nil
                if not v312 then v312 = p36.Name == "[Knife]" end
                local v313 = p36.Name:lower():sub(2, -2)
                local v314 = v48(p36.Name, p37)
                local v315
                local v316 = not v312 and t13.value14(v314, p37) or nil
                if v312 then
                    if not v43(p37) then v315 = t13.value10(p37, nil, true) end
                elseif t13.value6 then
                    local Meshes = t13.value6:FindFirstChild("Meshes")
                    if Meshes then
                        local p37_2 = Meshes:FindFirstChild(p37)
                        if not p37_2 then
                            p37_2 = Meshes:FindFirstChild(p37:gsub(" ", ""))
                            if not p37_2 then
                                local t22 = { p37:gsub(" ", "_") }
                                p37_2 = Meshes:FindFirstChild(v1(t22))
                                if not p37_2 then
                                    p37_2 = Meshes:FindFirstChild(p37:gsub("-", " "))
                                    if not p37_2 then p37_2 = Meshes:FindFirstChild(p37:gsub("-", "")) end
                                end
                            end
                        end
                        if p37_2 then v315 = if not p37_2:IsA("MeshPart") then p37_2:GetChildren() else p37_2 end
                    end
                end
                if not v316 and v315 then
                    local v320 = typeof(v315) == "Instance"
                    if v320 then v320 = v315:IsA("MeshPart") end
                    if v320 then
                        v316 = v315
                    elseif type(v315) == "table" then
                        local _next8 = next
                        local v322
                        local v323
                        repeat
                            repeat
                                v322, v323 = _next8(v315, v322)
                                if not v322 then g324 = true end
                                if g324 then break end
                                local v325 = typeof(v323) == "Instance"
                                if v325 then v325 = v323:IsA("MeshPart") end
                            until v325
                            if g324 then break end
                            if v323.Name == p36.Name then v316 = v323 g324 = true end
                            if g324 then break end
                            local v326 = v323.Name:lower()
                            if v326:find("rpg") and v313 == "rpg" then v316 = v323 g324 = true end
                            if g324 then break end
                            if v326:find("aug") and v313 == "aug" then v316 = v323 g324 = true end
                            if g324 then break end
                            if v326:find("tac") and v313 == "tacticalshotgun" then v316 = v323 g324 = true end
                            if g324 then break end
                            if v326:find("rev") and v313 == "revolver" then v316 = v323 g324 = true end
                            if g324 then break end
                            local v327 = v326:find("db")
                            if not v327 then v327 = v326:find("double") end
                            if v327 then v327 = v313 == "double-barrel sg" or v313 == "double-barrelsg" end
                            if v327 then v316 = v323 g324 = true end
                            if g324 then break end
                            if v326:find("knife") and v312 then v316 = v323 g324 = true end
                            if g324 then break end
                            if v326:find("rifle") and v313 == "rifle" then v316 = v323 g324 = true end
                            if g324 then break end
                            if v326:find("flame") and v313 == "flamethrower" then v316 = v323 g324 = true end
                            if g324 then break end
                            if v326:find("drum") and v313 == "drumgun" then v316 = v323 g324 = true end
                            if g324 then break end
                            if v326:find("ak") and v313 == "ak47" then v316 = v323 g324 = true end
                            if g324 then break end
                            if v326:find("smg") and v313 == "smg" then v316 = v323 g324 = true end
                            if g324 then break end
                            if v326:find("lmg") and v313 == "lmg" then v316 = v323 g324 = true end
                            if g324 then break end
                            if v326:find("p90") and v313 == "p90" then v316 = v323 g324 = true end
                            if g324 then break end
                            if v326 == "ar" and v313 == "ar" then v316 = v323 g324 = true end
                            if g324 then break end
                            local v328 = v313 == "silencerar"
                            if v328 then v328 = v326:find("silencerar") or v326:find("silencedar") end
                            if v328 then v316 = v323 g324 = true end
                            if g324 then break end
                            local v329 = v313 == "silencer"
                            if v329 then
                                v329 = v326:find("silencer")
                                if v329 then
                                    v329 = not v326:find("silencerar")
                                    if v329 then v329 = not v326:find("silencedar") end
                                end
                            end
                            if v329 then v316 = v323 g324 = true end
                            if g324 then break end
                            local v330 = v313 == "silencer"
                            if v330 then v330 = v326:find("supp") or v326 == "sil" end
                            if v330 then v316 = v323 g324 = true end
                            if g324 then break end
                            local v331 = v313 == "silencer"
                            if v331 then v331 = v326:find("glock") end
                            if v331 then v316 = v323 g324 = true end
                            if g324 then break end
                            if v326:find("glock") and v313 == "glock" then v316 = v323 g324 = true end
                            if g324 then break end
                        until v326:find("deagle") and v313 == "deagle"
                        if not g324 then v316 = v323 end
                        g324 = false
                        if not v316 then
                            v316 = t13.value10(p37, p36.Name, false)
                            if not v316 then v316 = t13.value10(p37, v313, false) end
                            if not v316 then v316 = t13.value10(p37, "[" .. v313 .. "]", false) end
                        end
                        if not v316 then
                            local v332 = v313:gsub("[^%w]", "")
                            local t23 = {}
                            local _next9 = next
                            local v335
                            while true do
                                local v336
                                v335, v336 = _next9(v315, v335)
                                if not v335 then break end
                                local v337 = typeof(v336) == "Instance"
                                if v337 then v337 = v336:IsA("MeshPart") end
                                if v337 then
                                    local v338 = v336.Name:lower():gsub("[^%w]", "")
                                    if v338 == v332 or v338:find(v332, 1, true) then table.insert(t23, v336) end
                                end
                            end
                            if #t23 > 0 then v316 = t23[1] end
                        end
                    end
                end
                if not v316 and not v312 then
                    v316 = t13.value10(p37, p36.Name, false)
                    if not v316 then v316 = t13.value10(p37, v313, false) end
                    if not v316 then v316 = t13.value10(p37, "[" .. v313 .. "]", false) end
                end
                if v316 then
                    local v339 = t13.value12(p36, p37, v314)
                    if v312 and v339 == CFrame.new() then
                        v339 = FLAT_KNIFE_MOUNT_ROTATIONS[p37:lower():gsub(" ", "")] or FLAT_KNIFE_MOUNT_ROTATIONS[v316.Name:lower():gsub(" ", "")] or v339
                    end
                    local v340 = t13.value13(Default, v316, v339)
                    t13.value2[p36].HiddenParts = v51(p36, Default, v340)
                    table.insert(t13.value2[p36].ClonedChildren, v340)
                else
                    local v341 = v314
                    if v341 then v341 = v314.TextureID end
                    if v341 then
                        local TextureID2 = v314.TextureID
                        local v343 = typeof(TextureID2) == "Instance"
                        if v343 then v343 = TextureID2:IsA("MeshPart") end
                        if v343 then
                            local v344 = t13.value12(p36, p37, v314)
                            local v345 = t13.value13(Default, TextureID2, v344)
                            t13.value2[p36].HiddenParts = v51(p36, Default, v345)
                            table.insert(t13.value2[p36].ClonedChildren, v345)
                        elseif type(TextureID2) == "string" then
                            local v346 = t13.value2[p36]
                            v346.HiddenParts = v51(p36, Default, nil)
                            Default.TextureID = TextureID2
                            Default.Transparency = 0
                        end
                    else
                        if not v312 then t13.value16(p36) return end
                        if v43(p37) then return end
                        t13.value2[p36].OriginalLTM = Default.LocalTransparencyModifier
                        Default.LocalTransparencyModifier = 1
                        local v348 = v314
                        if v348 then v348 = v314.CFrame if v348 then v348 = typeof(v314.CFrame) == "CFrame" end end
                        if v348 then
                            local v349, v350 = _pcall(function() return p36.GripCFrame end)
                            local v351 = t13.value2[p36]
                            local v352 = v349 and v350
                            if not v352 then v352 = CFrame.new() end
                            v351.OriginalGripCFrame = v352
                            _pcall(function() p36.GripCFrame = v314.CFrame end)
                        end
                    end
                end
                v52(p36, Handle, p37)
                local v405 = t13.value15(p36.Name, p37)
                if v405 and t13.value2[p36].ShootSound then
                    t13.value2[p36].ShootSound.SoundId = v405
                end
            end
            local SKIN_ANIM_EQUIP = {
            balloon = "rbxassetid://124182131683316",
            banhammer = "rbxassetid://101734082455033",
            barbie = "rbxassetid://14774469598",
            beary = "rbxassetid://113420665119959",
            block = "rbxassetid://83891936203676",
            blossom = "rbxassetid://124182131683316",
            brainrot = "rbxassetid://99490339241556",
            bubu = "rbxassetid://83790926034622",
            butterfly = "rbxassetid://123655643312020",
            candy = "rbxassetid://14754900279",
            cartoon = "rbxassetid://14228857569",
            cat = "rbxassetid://18770149140",
            crystalkarambit = "rbxassetid://15704885532",
            cupid = "rbxassetid://16288592646",
            cyankarambit = "rbxassetid://89271209718770",
            dragon = "rbxassetid://14217804400",
            dualbayonets = "rbxassetid://16769747881",
            dualcryptos = "rbxassetid://132868184282031",
            emerald = "rbxassetid://78637958125532",
            emeraldbutterfly = "rbxassetid://14918233734",
            etheral = "rbxassetid://15403988048",
            galaxykarambit = "rbxassetid://15715272012",
            gpoii = "rbxassetid://129585735985577",
            halloween26 = "rbxassetid://99764555779962",
            icedout = "rbxassetid://18465353361",
            icesword = "rbxassetid://15151055793",
            jade = "rbxassetid://100861370551954",
            jellyfish = "rbxassetid://112705089692569",
            kawaii = "rbxassetid://134033751260618",
            kingpin = "rbxassetid://71018644852803",
            love = "rbxassetid://16281379714",
            lovely = "rbxassetid://88357511114476",
            metal = "rbxassetid://18465336853",
            military = "rbxassetid://17117447141",
            mochi = "rbxassetid://101065656790507",
            moon = "rbxassetid://101025626362890",
            music = "rbxassetid://96811171427126",
            penguin = "rbxassetid://18152340282",
            petal = "rbxassetid://108789057440441",
            popsicle = "rbxassetid://101863446850286",
            portal = "rbxassetid://16058633881",
            pumpkincat = "rbxassetid://135534851501997",
            purplereddualrev = "rbxassetid://16769747881",
            reporterhammer = "rbxassetid://101734082455033",
            reptile = "rbxassetid://18788955930",
            rgbbubu = "rbxassetid://114901551128354",
            ribbon = "rbxassetid://124102609796063",
            rosekarambit = "rbxassetid://133322604274534",
            ruby = "rbxassetid://17363280469",
            runic = "rbxassetid://86728147479847",
            sakura = "rbxassetid://116077835913890",
            shark = "rbxassetid://121283743397220",
            shortcake = "rbxassetid://105768023775917",
            shrimp = "rbxassetid://132059469725225",
            solar = "rbxassetid://117446264210938",
            soul = "rbxassetid://14918233734",
            soulii = "rbxassetid://127492294952252",
            spiderlily = "rbxassetid://71018644852803",
            spooky = "rbxassetid://15229606419",
            stars = "rbxassetid://14477490491",
            steampunk = "rbxassetid://87959068092843",
            sushi = "rbxassetid://113664070470351",
            undead = "rbxassetid://15171600346",
            unicorn = "rbxassetid://18770826285",
            watermelon = "rbxassetid://121283743397220",
            wildwest = "rbxassetid://16058148839",
            winterkarambit = "rbxassetid://122662874877696",
            wire = "rbxassetid://97840089951430",
            wither = "rbxassetid://109289105982608",
            wraith = "rbxassetid://127687327772559",
            xmas = "rbxassetid://15685400944",
            xmas24 = "rbxassetid://75179196503233",
            xmas25 = "rbxassetid://86045955210187",
            }
            local function playSkinEquip(pchar, pskin)
                local Humanoid = pchar and pchar:FindFirstChild("Humanoid")
                if not Humanoid then return end
                local Animator = Humanoid:FindFirstChildOfClass("Animator")
                if not Animator then return end
                local id = SKIN_ANIM_EQUIP[pskin:lower():gsub(" ", "")]
                if not id then return end
                local Animation = Instance.new("Animation")
                Animation.AnimationId = id
                local track = Animator:LoadAnimation(Animation)
                track.Priority = Enum.AnimationPriority.Action
                track.Looped = false
                track:Play()
                Animation:Destroy()
                track.Ended:Once(function()
                    if track then track:Destroy() end
                end)
            end

            local function v53(p38)
                local v408 = t13.value1()
                if not v408.Enabled then return nil end
                local Skins = v408.Skins
                local v410 = Skins[p38.Name] or Skins["[" .. p38.Name:gsub("%[", ""):gsub("%]", "") .. "]"]
                local v411 = not v410
                if not v411 then
                    v411 = v410 == ""
                    if not v411 then v411 = v410 == "None" or v410 == "Default" end
                end
                if v411 then return nil end
                return v410
            end
            function t13.value18(p39)
                local v413 = v53(p39)
                local v414 = t13.value2[p39]
                if v413 == (v414 and v414.SkinName or nil) then return end
                if v414 then t13.value16(p39) end
                if not v413 then t13.value4[p39] = nil return end
                t13.value4[p39] = v413
                local v415 = p39.Name:lower():find("knife") ~= nil
                if not v415 then v415 = p39.Name == "[Knife]" end
                if v415 and v43(v413) then
                    if t13.value2[p39] then t13.value16(p39) end
                    local Handle = p39:FindFirstChild("Handle")
                    if not Handle then return end
                    local value2 = t13.value2
                    local v418 = Handle:GetAttribute("SkinName") or ""
                    value2[p39] = { SkinName = v413, OriginalSkinName = v418, ClonedChildren = {}, Connections = {} }
                    Handle:SetAttribute("SkinName", v413)
                    local connection = Handle:GetAttributeChangedSignal("SkinName"):Connect(function()
                        if Handle:GetAttribute("SkinName") ~= v413 then Handle:SetAttribute("SkinName", v413) end
                    end)
                    table.insert(t13.value2[p39].Connections, connection)
                    v52(p39, Handle, v413)
                    local v420 = not t13.value3[p39]
                    if not v420 then v420 = not t13.value3[p39].hiddenParts end
                    if v420 then
                        t13.value3[p39] = t13.value3[p39] or {}
                        t13.value3[p39].hiddenParts = v44(p39, nil)
                    end
                    local connection3 = p39.Equipped:Connect(function()
                        if not t13.value2[p39] then return end
                        if p39.Parent ~= LocalPlayer.Character then return end
                        t13.value8(p39.Parent, p39, v413)
                    end)
                    table.insert(t13.value2[p39].Connections, connection3)
                    if p39.Parent == LocalPlayer.Character then t13.value8(LocalPlayer.Character, p39, v413) end
                else
                    t13.value17(p39, v413)
                    if not t13.value2[p39] then return end
                    local connection = p39.Equipped:Connect(function()
                        if not t13.value2[p39] then return end
                        if p39.Parent ~= LocalPlayer.Character then return end
                        t13.value17(p39, v413)
                        playSkinEquip(LocalPlayer.Character, v413)
                    end)
                    if not t13.value2[p39].Connections then t13.value2[p39].Connections = {} end
                    table.insert(t13.value2[p39].Connections, connection)
                    if p39.Parent == LocalPlayer.Character then t13.value17(p39, v413) playSkinEquip(LocalPlayer.Character, v413) end
                end
            end
            function t13.value18p(p39)
                local _sok, _serr = _pcall(t13.value18, p39)
                if not _sok then v16(_serr) end
            end

            local function v54(p40)
                if not p40 then return end
                local _next = next
                local v430, v431 = p40:GetChildren()
                while true do
                    local v432
                    v431, v432 = _next(v430, v431)
                    if not v431 then break end
                    if v432:IsA("Tool") then t13.value18p(v432) end
                end
                p40.ChildAdded:Connect(function(child)
                    if child:IsA("Tool") then wait(0.1) t13.value18p(child) end
                end)
            end
            local function v55(p41)
                if not p41 then return end
                local _next = next
                local v435, v436 = p41:GetChildren()
                while true do
                    local v437
                    v436, v437 = _next(v435, v436)
                    if not v436 then break end
                    if v437:IsA("Tool") then t13.value18p(v437) end
                end
                p41.ChildAdded:Connect(function(child)
                    if child:IsA("Tool") then wait(0.1) t13.value18p(child) end
                end)
            end
            v47()
            local Character = LocalPlayer.Character
            if not Character then Character = LocalPlayer.CharacterAdded:Wait() end
            local Backpack = LocalPlayer:WaitForChild("Backpack", 5)
            v54(Character)
            if Backpack then v55(Backpack) end
            LocalPlayer.CharacterAdded:Connect(function(character)
                wait(0.5)
                v54(character)
                local Backpack2 = LocalPlayer:WaitForChild("Backpack", 5)
                if Backpack2 then v55(Backpack2) end
            end)
            function t13.value19()
                local Character3 = LocalPlayer.Character
                if Character3 then
                    local _next = next
                    local v442, v443 = Character3:GetChildren()
                    while true do
                        local v444
                        v443, v444 = _next(v442, v443)
                        if not v443 then break end
                        if v444:IsA("Tool") then t13.value18p(v444) end
                    end
                end
                local Backpack3 = LocalPlayer:FindFirstChildOfClass("Backpack")
                if Backpack3 then
                    local _next = next
                    local v448, v449 = Backpack3:GetChildren()
                    while true do
                        local v450
                        v449, v450 = _next(v448, v449)
                        if not v449 then break end
                        if v450:IsA("Tool") then t13.value18p(v450) end
                    end
                end
                local v451
                local _next = next
                local value4 = t13.value4
                while true do
                    v451 = _next(value4, v451)
                    if not v451 then break end
                    if not v451.Parent then t13.value4[v451] = nil end
                end
            end
            t13.value20 = ""
            RunService.Heartbeat:Connect(function()
                local v454 = t13.value1()
                local str = tostring(v454.Enabled)
                local Skins = v454.Skins
                if Skins then
                    local _next = next
                    local v458
                    while true do
                        local v459
                        v458, v459 = _next(Skins, v458)
                        if not v458 then break end
                        str ..= v458 .. tostring(v459)
                    end
                end                if str ~= t13.value20 then t13.value19() end
            end)
            shared.VavilonSkinReset = function()
                local _nextR = next
                local t2, v2 = _nextR(t13.value2)
                while t2 do
                    _pcall(t13.value16, t2)
                    t2, v2 = _nextR(t13.value2, t2)
                end
                local t3, v3 = _nextR(t13.value3)
                while t3 do
                    _pcall(v46, t3, false)
                    t3, v3 = _nextR(t13.value3, t3)
                end
            end
        end)()
    end
end)
if _skinOk then
    skinLoaderLoaded = true
else
    warn("[Vavilon] SkinChanger init failed:", _skinErr)
end
task.spawn(function()
    pcall(function()
        local sm = services.ReplicatedStorage:FindFirstChild("SkinModules")
        if sm and services.ContentProvider then
            local toLoad = {}
            for _, d in ipairs(sm:GetDescendants()) do
                if #toLoad >= 500 then break end
                if d:IsA("MeshPart") or d:IsA("Texture") or d:IsA("Decal") then table.insert(toLoad, d) end
            end
            services.ContentProvider:PreloadAsync(toLoad)
        end
    end)
end)

local weaponConfigs = {
    ['[Double-Barrel SG]'] = { name = "Double-Barrel SG", skins = { "Default", "Valentine", "Galaxy", "Luck", "Inferno", "Red Hot", "Christmas Wrap", "Golden Age", "Electric", "Golden", "Shadow", "67", "Aqua", "Arcade", "Arcane", "Balloon", "Barbie", "Beary", "BIT8", "Blaze", "Block", "Blossom", "Brainrot", "Bubu", "Butterfly", "Candy", "CandyCane", "Cartoon", "Cat", "Cupid", "CyanPack", "Dog", "Dragon", "Duck", "Emerald", "ESKETIT", "ETERNAL", "Etheral", "Galactic", "Gift", "Gingerbread", "Gold", "gothic", "GPO", "GPOII", "Grumpy", "Halloween", "Halloween 26", "Heartbreak", "Heaven", "HERO", "Hoodmas", "Ice", "IcedOut", "Jellyfish", "Kawaii", "Kingpin", "Kitty", "Love", "Lovely", "Mc", "Metal", "Military", "Music", "Mystical", "Nightmare", "Ninja", "Numbers", "Paper", "Penguin", "Petal", "Popular", "Portal", "PumpkinCat", "PurpleRedDualRev", "Raygun", "RedSkull", "Reptile", "Ribbon", "Ruby", "Runic", "Sakura", "Samurai", "Shader", "Shark", "Short Cake", "Shrimp", "Skull", "Soul", "SoulII", "Spectre", "SpiderLily", "Spooky", "Stars", "SteamPunk", "Summer", "Sushi", "Tact", "Toy", "Undead", "Unicorn", "VIP", "Void", "Water", "WildWest", "Wire", "World", "Wraith", "Wrapped", "XMAS", "XMAS24", "Xmas25", "Zombie2026" } },
    ['[Revolver]'] = { name = "Revolver", skins = { "Default", "Valentine", "Galaxy", "Luck", "Inferno", "Red Hot", "Christmas Wrap", "Golden Age", "Electric", "Golden", "Shadow", "67", "Aqua", "Arcade", "Arcane", "Balloon", "Barbie", "Beary", "BIT8", "Blaze", "Block", "Blossom", "Brainrot", "Bubu", "Butterfly", "Candy", "CandyCane", "Cartoon", "Cat", "Cupid", "CyanPack", "Dog", "Dragon", "Duck", "Emerald", "ESKETIT", "ETERNAL", "Etheral", "Galactic", "Gift", "Gingerbread", "Gold", "gothic", "GPO", "GPOII", "Grumpy", "Halloween", "Halloween 26", "Heartbreak", "Heaven", "HERO", "Hoodmas", "Ice", "IcedOut", "Jellyfish", "Kawaii", "Kingpin", "Kitty", "Love", "Lovely", "Mc", "Metal", "Military", "Music", "Mystical", "Nightmare", "Ninja", "Numbers", "Paper", "Penguin", "Petal", "Popular", "Portal", "PumpkinCat", "PurpleRedDualRev", "Raygun", "RedSkull", "Reptile", "Ribbon", "Ruby", "Runic", "Sakura", "Samurai", "Shader", "Shark", "Short Cake", "Shrimp", "Skull", "Soul", "SoulII", "Spectre", "SpiderLily", "Spooky", "Stars", "SteamPunk", "Summer", "Sushi", "Tact", "Toy", "Undead", "Unicorn", "VIP", "Void", "Water", "WildWest", "Wire", "World", "Wraith", "Wrapped", "XMAS", "XMAS24", "Xmas25", "Zombie2026" } },
    ['[TacticalShotgun]'] = { name = "TacticalShotgun", skins = { "Default", "Valentine", "Galaxy", "Luck", "Inferno", "Red Hot", "Christmas Wrap", "Golden Age", "Electric", "Golden", "Shadow", "67", "Aqua", "Arcade", "Arcane", "Balloon", "Barbie", "Beary", "BIT8", "Blaze", "Block", "Blossom", "Brainrot", "Bubu", "Butterfly", "Candy", "CandyCane", "Cartoon", "Cat", "Cupid", "CyanPack", "Dog", "Dragon", "Duck", "Emerald", "ESKETIT", "ETERNAL", "Etheral", "Galactic", "Gift", "Gingerbread", "Gold", "gothic", "GPO", "GPOII", "Grumpy", "Halloween", "Halloween 26", "Heartbreak", "Heaven", "HERO", "Hoodmas", "Ice", "IcedOut", "Jellyfish", "Kawaii", "Kingpin", "Kitty", "Love", "Lovely", "Mc", "Metal", "Military", "Music", "Mystical", "Nightmare", "Ninja", "Numbers", "Paper", "Penguin", "Petal", "Popular", "Portal", "PumpkinCat", "PurpleRedDualRev", "Raygun", "RedSkull", "Reptile", "Ribbon", "Ruby", "Runic", "Sakura", "Samurai", "Shader", "Shark", "Short Cake", "Shrimp", "Skull", "Soul", "SoulII", "Spectre", "SpiderLily", "Spooky", "Stars", "SteamPunk", "Summer", "Sushi", "Tact", "Toy", "Undead", "Unicorn", "VIP", "Void", "Water", "WildWest", "Wire", "World", "Wraith", "Wrapped", "XMAS", "XMAS24", "Xmas25", "Zombie2026" } },
    ['[Shotgun]'] = { name = "Shotgun", skins = { "Default", "Valentine", "Galaxy", "Luck", "Inferno", "Red Hot", "Christmas Wrap", "Golden Age", "Electric", "Golden", "Shadow", "67", "Aqua", "Arcade", "Arcane", "Balloon", "Barbie", "Beary", "BIT8", "Blaze", "Block", "Blossom", "Brainrot", "Bubu", "Butterfly", "Candy", "CandyCane", "Cartoon", "Cat", "Cupid", "CyanPack", "Dog", "Dragon", "Duck", "Emerald", "ESKETIT", "ETERNAL", "Etheral", "Galactic", "Gift", "Gingerbread", "Gold", "gothic", "GPO", "GPOII", "Grumpy", "Halloween", "Halloween 26", "Heartbreak", "Heaven", "HERO", "Hoodmas", "Ice", "IcedOut", "Jellyfish", "Kawaii", "Kingpin", "Kitty", "Love", "Lovely", "Mc", "Metal", "Military", "Music", "Mystical", "Nightmare", "Ninja", "Numbers", "Paper", "Penguin", "Petal", "Popular", "Portal", "PumpkinCat", "PurpleRedDualRev", "Raygun", "RedSkull", "Reptile", "Ribbon", "Ruby", "Runic", "Sakura", "Samurai", "Shader", "Shark", "Short Cake", "Shrimp", "Skull", "Soul", "SoulII", "Spectre", "SpiderLily", "Spooky", "Stars", "SteamPunk", "Summer", "Sushi", "Tact", "Toy", "Undead", "Unicorn", "VIP", "Void", "Water", "WildWest", "Wire", "World", "Wraith", "Wrapped", "XMAS", "XMAS24", "Xmas25", "Zombie2026" } },
    ['[SilencerAR]'] = { name = "SilencerAR", skins = { "Default", "Valentine", "Galaxy", "Luck", "Inferno", "Red Hot", "Christmas Wrap", "Golden Age", "Electric", "Golden", "Shadow", "67", "Aqua", "Arcade", "Arcane", "Balloon", "Barbie", "Beary", "BIT8", "Blaze", "Block", "Blossom", "Brainrot", "Bubu", "Butterfly", "Candy", "CandyCane", "Cartoon", "Cat", "Cupid", "CyanPack", "Dog", "Dragon", "Duck", "Emerald", "ESKETIT", "ETERNAL", "Etheral", "Galactic", "Gift", "Gingerbread", "Gold", "gothic", "GPO", "GPOII", "Grumpy", "Halloween", "Halloween 26", "Heartbreak", "Heaven", "HERO", "Hoodmas", "Ice", "IcedOut", "Jellyfish", "Kawaii", "Kingpin", "Kitty", "Love", "Lovely", "Mc", "Metal", "Military", "Music", "Mystical", "Nightmare", "Ninja", "Numbers", "Paper", "Penguin", "Petal", "Popular", "Portal", "PumpkinCat", "PurpleRedDualRev", "Raygun", "RedSkull", "Reptile", "Ribbon", "Ruby", "Runic", "Sakura", "Samurai", "Shader", "Shark", "Short Cake", "Shrimp", "Skull", "Soul", "SoulII", "Spectre", "SpiderLily", "Spooky", "Stars", "SteamPunk", "Summer", "Sushi", "Tact", "Toy", "Undead", "Unicorn", "VIP", "Void", "Water", "WildWest", "Wire", "World", "Wraith", "Wrapped", "XMAS", "XMAS24", "Xmas25", "Zombie2026" } },
    ['[Silencer]'] = { name = "Silencer", skins = { "Default", "Valentine", "Galaxy", "Luck", "Inferno", "Red Hot", "Christmas Wrap", "Golden Age", "Electric", "Golden", "Shadow", "67", "Aqua", "Arcade", "Arcane", "Balloon", "Barbie", "Beary", "BIT8", "Blaze", "Block", "Blossom", "Brainrot", "Bubu", "Butterfly", "Candy", "CandyCane", "Cartoon", "Cat", "Cupid", "CyanPack", "Dog", "Dragon", "Duck", "Emerald", "ESKETIT", "ETERNAL", "Etheral", "Galactic", "Gift", "Gingerbread", "Gold", "gothic", "GPO", "GPOII", "Grumpy", "Halloween", "Halloween 26", "Heartbreak", "Heaven", "HERO", "Hoodmas", "Ice", "IcedOut", "Jellyfish", "Kawaii", "Kingpin", "Kitty", "Love", "Lovely", "Mc", "Metal", "Military", "Music", "Mystical", "Nightmare", "Ninja", "Numbers", "Paper", "Penguin", "Petal", "Popular", "Portal", "PumpkinCat", "PurpleRedDualRev", "Raygun", "RedSkull", "Reptile", "Ribbon", "Ruby", "Runic", "Sakura", "Samurai", "Shader", "Shark", "Short Cake", "Shrimp", "Skull", "Soul", "SoulII", "Spectre", "SpiderLily", "Spooky", "Stars", "SteamPunk", "Summer", "Sushi", "Tact", "Toy", "Undead", "Unicorn", "VIP", "Void", "Water", "WildWest", "Wire", "World", "Wraith", "Wrapped", "XMAS", "XMAS24", "Xmas25", "Zombie2026" } },
    ['[Glock]'] = { name = "Glock", skins = { "Default", "Valentine", "Galaxy", "Luck", "Inferno", "Red Hot", "Christmas Wrap", "Golden Age", "Electric", "Golden", "Shadow", "67", "Aqua", "Arcade", "Arcane", "Balloon", "Barbie", "Beary", "BIT8", "Blaze", "Block", "Blossom", "Brainrot", "Bubu", "Butterfly", "Candy", "CandyCane", "Cartoon", "Cat", "Cupid", "CyanPack", "Dog", "Dragon", "Duck", "Emerald", "ESKETIT", "ETERNAL", "Etheral", "Galactic", "Gift", "Gingerbread", "Gold", "gothic", "GPO", "GPOII", "Grumpy", "Halloween", "Halloween 26", "Heartbreak", "Heaven", "HERO", "Hoodmas", "Ice", "IcedOut", "Jellyfish", "Kawaii", "Kingpin", "Kitty", "Love", "Lovely", "Mc", "Metal", "Military", "Music", "Mystical", "Nightmare", "Ninja", "Numbers", "Paper", "Penguin", "Petal", "Popular", "Portal", "PumpkinCat", "PurpleRedDualRev", "Raygun", "RedSkull", "Reptile", "Ribbon", "Ruby", "Runic", "Sakura", "Samurai", "Shader", "Shark", "Short Cake", "Shrimp", "Skull", "Soul", "SoulII", "Spectre", "SpiderLily", "Spooky", "Stars", "SteamPunk", "Summer", "Sushi", "Tact", "Toy", "Undead", "Unicorn", "VIP", "Void", "Water", "WildWest", "Wire", "World", "Wraith", "Wrapped", "XMAS", "XMAS24", "Xmas25", "Zombie2026" } },
    ['[AR]'] = { name = "AR", skins = { "Default", "Valentine", "Galaxy", "Luck", "Inferno", "Red Hot", "Christmas Wrap", "Golden Age", "Electric", "Golden", "Shadow", "67", "Aqua", "Arcade", "Arcane", "Balloon", "Barbie", "Beary", "BIT8", "Blaze", "Block", "Blossom", "Brainrot", "Bubu", "Butterfly", "Candy", "CandyCane", "Cartoon", "Cat", "Cupid", "CyanPack", "Dog", "Dragon", "Duck", "Emerald", "ESKETIT", "ETERNAL", "Etheral", "Galactic", "Gift", "Gingerbread", "Gold", "gothic", "GPO", "GPOII", "Grumpy", "Halloween", "Halloween 26", "Heartbreak", "Heaven", "HERO", "Hoodmas", "Ice", "IcedOut", "Jellyfish", "Kawaii", "Kingpin", "Kitty", "Love", "Lovely", "Mc", "Metal", "Military", "Music", "Mystical", "Nightmare", "Ninja", "Numbers", "Paper", "Penguin", "Petal", "Popular", "Portal", "PumpkinCat", "PurpleRedDualRev", "Raygun", "RedSkull", "Reptile", "Ribbon", "Ruby", "Runic", "Sakura", "Samurai", "Shader", "Shark", "Short Cake", "Shrimp", "Skull", "Soul", "SoulII", "Spectre", "SpiderLily", "Spooky", "Stars", "SteamPunk", "Summer", "Sushi", "Tact", "Toy", "Undead", "Unicorn", "VIP", "Void", "Water", "WildWest", "Wire", "World", "Wraith", "Wrapped", "XMAS", "XMAS24", "Xmas25", "Zombie2026" } },
    ['[AK47]'] = { name = "AK47", skins = { "Default", "Valentine", "Galaxy", "Luck", "Inferno", "Red Hot", "Christmas Wrap", "Golden Age", "Electric", "Golden", "Shadow", "67", "Aqua", "Arcade", "Arcane", "Balloon", "Barbie", "Beary", "BIT8", "Blaze", "Block", "Blossom", "Brainrot", "Bubu", "Butterfly", "Candy", "CandyCane", "Cartoon", "Cat", "Cupid", "CyanPack", "Dog", "Dragon", "Duck", "Emerald", "ESKETIT", "ETERNAL", "Etheral", "Galactic", "Gift", "Gingerbread", "Gold", "gothic", "GPO", "GPOII", "Grumpy", "Halloween", "Halloween 26", "Heartbreak", "Heaven", "HERO", "Hoodmas", "Ice", "IcedOut", "Jellyfish", "Kawaii", "Kingpin", "Kitty", "Love", "Lovely", "Mc", "Metal", "Military", "Music", "Mystical", "Nightmare", "Ninja", "Numbers", "Paper", "Penguin", "Petal", "Popular", "Portal", "PumpkinCat", "PurpleRedDualRev", "Raygun", "RedSkull", "Reptile", "Ribbon", "Ruby", "Runic", "Sakura", "Samurai", "Shader", "Shark", "Short Cake", "Shrimp", "Skull", "Soul", "SoulII", "Spectre", "SpiderLily", "Spooky", "Stars", "SteamPunk", "Summer", "Sushi", "Tact", "Toy", "Undead", "Unicorn", "VIP", "Void", "Water", "WildWest", "Wire", "World", "Wraith", "Wrapped", "XMAS", "XMAS24", "Xmas25", "Zombie2026" } },
    ['[SMG]'] = { name = "SMG", skins = { "Default", "Valentine", "Galaxy", "Luck", "Inferno", "Red Hot", "Christmas Wrap", "Golden Age", "Electric", "Golden", "Shadow", "67", "Aqua", "Arcade", "Arcane", "Balloon", "Barbie", "Beary", "BIT8", "Blaze", "Block", "Blossom", "Brainrot", "Bubu", "Butterfly", "Candy", "CandyCane", "Cartoon", "Cat", "Cupid", "CyanPack", "Dog", "Dragon", "Duck", "Emerald", "ESKETIT", "ETERNAL", "Etheral", "Galactic", "Gift", "Gingerbread", "Gold", "gothic", "GPO", "GPOII", "Grumpy", "Halloween", "Halloween 26", "Heartbreak", "Heaven", "HERO", "Hoodmas", "Ice", "IcedOut", "Jellyfish", "Kawaii", "Kingpin", "Kitty", "Love", "Lovely", "Mc", "Metal", "Military", "Music", "Mystical", "Nightmare", "Ninja", "Numbers", "Paper", "Penguin", "Petal", "Popular", "Portal", "PumpkinCat", "PurpleRedDualRev", "Raygun", "RedSkull", "Reptile", "Ribbon", "Ruby", "Runic", "Sakura", "Samurai", "Shader", "Shark", "Short Cake", "Shrimp", "Skull", "Soul", "SoulII", "Spectre", "SpiderLily", "Spooky", "Stars", "SteamPunk", "Summer", "Sushi", "Tact", "Toy", "Undead", "Unicorn", "VIP", "Void", "Water", "WildWest", "Wire", "World", "Wraith", "Wrapped", "XMAS", "XMAS24", "Xmas25", "Zombie2026" } },
    ['[P90]'] = { name = "P90", skins = { "Default", "Valentine", "Galaxy", "Luck", "Inferno", "Red Hot", "Christmas Wrap", "Golden Age", "Electric", "Golden", "Shadow", "67", "Aqua", "Arcade", "Arcane", "Balloon", "Barbie", "Beary", "BIT8", "Blaze", "Block", "Blossom", "Brainrot", "Bubu", "Butterfly", "Candy", "CandyCane", "Cartoon", "Cat", "Cupid", "CyanPack", "Dog", "Dragon", "Duck", "Emerald", "ESKETIT", "ETERNAL", "Etheral", "Galactic", "Gift", "Gingerbread", "Gold", "gothic", "GPO", "GPOII", "Grumpy", "Halloween", "Halloween 26", "Heartbreak", "Heaven", "HERO", "Hoodmas", "Ice", "IcedOut", "Jellyfish", "Kawaii", "Kingpin", "Kitty", "Love", "Lovely", "Mc", "Metal", "Military", "Music", "Mystical", "Nightmare", "Ninja", "Numbers", "Paper", "Penguin", "Petal", "Popular", "Portal", "PumpkinCat", "PurpleRedDualRev", "Raygun", "RedSkull", "Reptile", "Ribbon", "Ruby", "Runic", "Sakura", "Samurai", "Shader", "Shark", "Short Cake", "Shrimp", "Skull", "Soul", "SoulII", "Spectre", "SpiderLily", "Spooky", "Stars", "SteamPunk", "Summer", "Sushi", "Tact", "Toy", "Undead", "Unicorn", "VIP", "Void", "Water", "WildWest", "Wire", "World", "Wraith", "Wrapped", "XMAS", "XMAS24", "Xmas25", "Zombie2026" } },
    ['[LMG]'] = { name = "LMG", skins = { "Default", "Valentine", "Galaxy", "Luck", "Inferno", "Red Hot", "Christmas Wrap", "Golden Age", "Electric", "Golden", "Shadow", "67", "Aqua", "Arcade", "Arcane", "Balloon", "Barbie", "Beary", "BIT8", "Blaze", "Block", "Blossom", "Brainrot", "Bubu", "Butterfly", "Candy", "CandyCane", "Cartoon", "Cat", "Cupid", "CyanPack", "Dog", "Dragon", "Duck", "Emerald", "ESKETIT", "ETERNAL", "Etheral", "Galactic", "Gift", "Gingerbread", "Gold", "gothic", "GPO", "GPOII", "Grumpy", "Halloween", "Halloween 26", "Heartbreak", "Heaven", "HERO", "Hoodmas", "Ice", "IcedOut", "Jellyfish", "Kawaii", "Kingpin", "Kitty", "Love", "Lovely", "Mc", "Metal", "Military", "Music", "Mystical", "Nightmare", "Ninja", "Numbers", "Paper", "Penguin", "Petal", "Popular", "Portal", "PumpkinCat", "PurpleRedDualRev", "Raygun", "RedSkull", "Reptile", "Ribbon", "Ruby", "Runic", "Sakura", "Samurai", "Shader", "Shark", "Short Cake", "Shrimp", "Skull", "Soul", "SoulII", "Spectre", "SpiderLily", "Spooky", "Stars", "SteamPunk", "Summer", "Sushi", "Tact", "Toy", "Undead", "Unicorn", "VIP", "Void", "Water", "WildWest", "Wire", "World", "Wraith", "Wrapped", "XMAS", "XMAS24", "Xmas25", "Zombie2026" } },
    ['[DrumGun]'] = { name = "DrumGun", skins = { "Default", "Valentine", "Galaxy", "Luck", "Inferno", "Red Hot", "Christmas Wrap", "Golden Age", "Electric", "Golden", "Shadow", "67", "Aqua", "Arcade", "Arcane", "Balloon", "Barbie", "Beary", "BIT8", "Blaze", "Block", "Blossom", "Brainrot", "Bubu", "Butterfly", "Candy", "CandyCane", "Cartoon", "Cat", "Cupid", "CyanPack", "Dog", "Dragon", "Duck", "Emerald", "ESKETIT", "ETERNAL", "Etheral", "Galactic", "Gift", "Gingerbread", "Gold", "gothic", "GPO", "GPOII", "Grumpy", "Halloween", "Halloween 26", "Heartbreak", "Heaven", "HERO", "Hoodmas", "Ice", "IcedOut", "Jellyfish", "Kawaii", "Kingpin", "Kitty", "Love", "Lovely", "Mc", "Metal", "Military", "Music", "Mystical", "Nightmare", "Ninja", "Numbers", "Paper", "Penguin", "Petal", "Popular", "Portal", "PumpkinCat", "PurpleRedDualRev", "Raygun", "RedSkull", "Reptile", "Ribbon", "Ruby", "Runic", "Sakura", "Samurai", "Shader", "Shark", "Short Cake", "Shrimp", "Skull", "Soul", "SoulII", "Spectre", "SpiderLily", "Spooky", "Stars", "SteamPunk", "Summer", "Sushi", "Tact", "Toy", "Undead", "Unicorn", "VIP", "Void", "Water", "WildWest", "Wire", "World", "Wraith", "Wrapped", "XMAS", "XMAS24", "Xmas25", "Zombie2026" } },
    ['[AUG]'] = { name = "AUG", skins = { "Default", "Valentine", "Galaxy", "Luck", "Inferno", "Red Hot", "Christmas Wrap", "Golden Age", "Electric", "Golden", "Shadow", "67", "Aqua", "Arcade", "Arcane", "Balloon", "Barbie", "Beary", "BIT8", "Blaze", "Block", "Blossom", "Brainrot", "Bubu", "Butterfly", "Candy", "CandyCane", "Cartoon", "Cat", "Cupid", "CyanPack", "Dog", "Dragon", "Duck", "Emerald", "ESKETIT", "ETERNAL", "Etheral", "Galactic", "Gift", "Gingerbread", "Gold", "gothic", "GPO", "GPOII", "Grumpy", "Halloween", "Halloween 26", "Heartbreak", "Heaven", "HERO", "Hoodmas", "Ice", "IcedOut", "Jellyfish", "Kawaii", "Kingpin", "Kitty", "Love", "Lovely", "Mc", "Metal", "Military", "Music", "Mystical", "Nightmare", "Ninja", "Numbers", "Paper", "Penguin", "Petal", "Popular", "Portal", "PumpkinCat", "PurpleRedDualRev", "Raygun", "RedSkull", "Reptile", "Ribbon", "Ruby", "Runic", "Sakura", "Samurai", "Shader", "Shark", "Short Cake", "Shrimp", "Skull", "Soul", "SoulII", "Spectre", "SpiderLily", "Spooky", "Stars", "SteamPunk", "Summer", "Sushi", "Tact", "Toy", "Undead", "Unicorn", "VIP", "Void", "Water", "WildWest", "Wire", "World", "Wraith", "Wrapped", "XMAS", "XMAS24", "Xmas25", "Zombie2026" } },
    ['[Rifle]'] = { name = "Rifle", skins = { "Default", "Valentine", "Galaxy", "Luck", "Inferno", "Red Hot", "Christmas Wrap", "Golden Age", "Electric", "Golden", "Shadow", "67", "Aqua", "Arcade", "Arcane", "Balloon", "Barbie", "Beary", "BIT8", "Blaze", "Block", "Blossom", "Brainrot", "Bubu", "Butterfly", "Candy", "CandyCane", "Cartoon", "Cat", "Cupid", "CyanPack", "Dog", "Dragon", "Duck", "Emerald", "ESKETIT", "ETERNAL", "Etheral", "Galactic", "Gift", "Gingerbread", "Gold", "gothic", "GPO", "GPOII", "Grumpy", "Halloween", "Halloween 26", "Heartbreak", "Heaven", "HERO", "Hoodmas", "Ice", "IcedOut", "Jellyfish", "Kawaii", "Kingpin", "Kitty", "Love", "Lovely", "Mc", "Metal", "Military", "Music", "Mystical", "Nightmare", "Ninja", "Numbers", "Paper", "Penguin", "Petal", "Popular", "Portal", "PumpkinCat", "PurpleRedDualRev", "Raygun", "RedSkull", "Reptile", "Ribbon", "Ruby", "Runic", "Sakura", "Samurai", "Shader", "Shark", "Short Cake", "Shrimp", "Skull", "Soul", "SoulII", "Spectre", "SpiderLily", "Spooky", "Stars", "SteamPunk", "Summer", "Sushi", "Tact", "Toy", "Undead", "Unicorn", "VIP", "Void", "Water", "WildWest", "Wire", "World", "Wraith", "Wrapped", "XMAS", "XMAS24", "Xmas25", "Zombie2026" } },
    ['[Drum-Shotgun]'] = { name = "Drum-Shotgun", skins = { "Default", "Valentine", "Galaxy", "Luck", "Inferno", "Red Hot", "Christmas Wrap", "Golden Age", "Electric", "Golden", "Shadow", "67", "Aqua", "Arcade", "Arcane", "Balloon", "Barbie", "Beary", "BIT8", "Blaze", "Block", "Blossom", "Brainrot", "Bubu", "Butterfly", "Candy", "CandyCane", "Cartoon", "Cat", "Cupid", "CyanPack", "Dog", "Dragon", "Duck", "Emerald", "ESKETIT", "ETERNAL", "Etheral", "Galactic", "Gift", "Gingerbread", "Gold", "gothic", "GPO", "GPOII", "Grumpy", "Halloween", "Halloween 26", "Heartbreak", "Heaven", "HERO", "Hoodmas", "Ice", "IcedOut", "Jellyfish", "Kawaii", "Kingpin", "Kitty", "Love", "Lovely", "Mc", "Metal", "Military", "Music", "Mystical", "Nightmare", "Ninja", "Numbers", "Paper", "Penguin", "Petal", "Popular", "Portal", "PumpkinCat", "PurpleRedDualRev", "Raygun", "RedSkull", "Reptile", "Ribbon", "Ruby", "Runic", "Sakura", "Samurai", "Shader", "Shark", "Short Cake", "Shrimp", "Skull", "Soul", "SoulII", "Spectre", "SpiderLily", "Spooky", "Stars", "SteamPunk", "Summer", "Sushi", "Tact", "Toy", "Undead", "Unicorn", "VIP", "Void", "Water", "WildWest", "Wire", "World", "Wraith", "Wrapped", "XMAS", "XMAS24", "Xmas25", "Zombie2026" } },
    ['[Deagle]'] = { name = "Deagle", skins = { "Default", "Valentine", "Galaxy", "Luck", "Inferno", "Red Hot", "Christmas Wrap", "Golden Age", "Electric", "Golden", "Shadow", "67", "Aqua", "Arcade", "Arcane", "Balloon", "Barbie", "Beary", "BIT8", "Blaze", "Block", "Blossom", "Brainrot", "Bubu", "Butterfly", "Candy", "CandyCane", "Cartoon", "Cat", "Cupid", "CyanPack", "Dog", "Dragon", "Duck", "Emerald", "ESKETIT", "ETERNAL", "Etheral", "Galactic", "Gift", "Gingerbread", "Gold", "gothic", "GPO", "GPOII", "Grumpy", "Halloween", "Halloween 26", "Heartbreak", "Heaven", "HERO", "Hoodmas", "Ice", "IcedOut", "Jellyfish", "Kawaii", "Kingpin", "Kitty", "Love", "Lovely", "Mc", "Metal", "Military", "Music", "Mystical", "Nightmare", "Ninja", "Numbers", "Paper", "Penguin", "Petal", "Popular", "Portal", "PumpkinCat", "PurpleRedDualRev", "Raygun", "RedSkull", "Reptile", "Ribbon", "Ruby", "Runic", "Sakura", "Samurai", "Shader", "Shark", "Short Cake", "Shrimp", "Skull", "Soul", "SoulII", "Spectre", "SpiderLily", "Spooky", "Stars", "SteamPunk", "Summer", "Sushi", "Tact", "Toy", "Undead", "Unicorn", "VIP", "Void", "Water", "WildWest", "Wire", "World", "Wraith", "Wrapped", "XMAS", "XMAS24", "Xmas25", "Zombie2026" } },
    ['[Flintlock]'] = { name = "Flintlock", skins = { "Default", "Valentine", "Galaxy", "Luck", "Inferno", "Red Hot", "Christmas Wrap", "Golden Age", "Electric", "Golden", "Shadow", "67", "Aqua", "Arcade", "Arcane", "Balloon", "Barbie", "Beary", "BIT8", "Blaze", "Block", "Blossom", "Brainrot", "Bubu", "Butterfly", "Candy", "CandyCane", "Cartoon", "Cat", "Cupid", "CyanPack", "Dog", "Dragon", "Duck", "Emerald", "ESKETIT", "ETERNAL", "Etheral", "Galactic", "Gift", "Gingerbread", "Gold", "gothic", "GPO", "GPOII", "Grumpy", "Halloween", "Halloween 26", "Heartbreak", "Heaven", "HERO", "Hoodmas", "Ice", "IcedOut", "Jellyfish", "Kawaii", "Kingpin", "Kitty", "Love", "Lovely", "Mc", "Metal", "Military", "Music", "Mystical", "Nightmare", "Ninja", "Numbers", "Paper", "Penguin", "Petal", "Popular", "Portal", "PumpkinCat", "PurpleRedDualRev", "Raygun", "RedSkull", "Reptile", "Ribbon", "Ruby", "Runic", "Sakura", "Samurai", "Shader", "Shark", "Short Cake", "Shrimp", "Skull", "Soul", "SoulII", "Spectre", "SpiderLily", "Spooky", "Stars", "SteamPunk", "Summer", "Sushi", "Tact", "Toy", "Undead", "Unicorn", "VIP", "Void", "Water", "WildWest", "Wire", "World", "Wraith", "Wrapped", "XMAS", "XMAS24", "Xmas25", "Zombie2026" } },
    ['[Knife]'] = { name = "Knife", skins = { "Default", "Golden", "Golden Age Tanto", "GPO-Knife", "GPO-Knife Prestige", "Heaven", "Love Kukri", "Purple Dagger", "Blue Dagger", "Green Dagger", "Red Dagger", "Aqua", "Arcane", "Balloon", "Ban Hammer", "Banana", "Bat Sharp", "Beary", "Bit", "Black Marker", "Block", "Blossom", "Blue Marker", "Boxcutter", "Boy", "Brainrot", "Broken Sword", "Brown Marker", "Bubu", "Buster", "Butterfly", "Candy", "Candy Skewer", "Cartoon", "Cat", "Chain Scythe", "Crystal Karambit", "Cupid", "CyanKarambit", "Dog", "Dragon", "Dual Bayonets", "DualCryptos", "Duck", "Emerald", "Emerald Butterfly", "Emerald-Bayonet", "ETERNAL", "Ether", "Etheral", "Frog", "Galactic", "Galactic-Red", "Galaxy Karambit", "GingerBread", "Girl", "Gothic", "GPOII", "Green Marker", "Grumpy", "Halloween 26", "Halloween23", "Heartbreak", "Hoodmas", "Ice Sword", "Iced Out", "Jade", "Jellyfish", "Katar", "Kawaii", "Kingpin", "Kitchen", "Kunai", "Love", "Lovely", "Metal", "Military", "Mochi", "Mon", "Moon", "Music", "Mystical", "Nightmare", "Orange Marker", "Paired Claws", "Paper", "Penguin Ice Cream", "Petal", "Pink", "Pink Marker", "Popsicle", "Popsicle2", "Portal", "PumpkinCat", "Purple Marker", "Ranked Bayonet", "Raygun", "Red Marker", "Red Tiger", "Reporter Hammer", "Reptile", "RGB Bubu", "RGB Butterfly", "RGB Dual Bayonets", "RGB Karambit", "Ribbon", "RoseKarambit", "Ruby Fan", "Runic", "Sakura", "Samurai", "Scissor", "Screw Driver", "Shader", "Shadow", "Shark", "Short Cake", "Shrimp", "Skull", "Solar", "Soul", "SoulII", "Spatula", "SpiderLily", "Spooky", "Stars", "SteamPunk", "Sushi", "Undead", "Unicorn", "Vampire", "VIP", "Void", "Watermelon", "White Tanto", "Wild West", "WinterKarambit", "Wire", "Wither", "World", "Wraith", "XMAS", "XMAS24", "Xmas25" } },
}

local _camAllHitPartOptions = {
    "Head", "UpperTorso", "LowerTorso", "HumanoidRootPart",
    "LeftUpperArm", "RightUpperArm", "LeftLowerArm", "RightLowerArm",
    "LeftUpperLeg", "RightUpperLeg", "LeftLowerLeg", "RightLowerLeg",
    "LeftFoot", "RightFoot", "LeftHand", "RightHand",
    "Closest Point", "Closest Part"
}

local function _camGetKeyCode(keyName)
    if typeof(keyName) == "EnumItem" then return keyName end
    local keyMap = {
        A = Enum.KeyCode.A, B = Enum.KeyCode.B, C = Enum.KeyCode.C, D = Enum.KeyCode.D,
        E = Enum.KeyCode.E, F = Enum.KeyCode.F, G = Enum.KeyCode.G, H = Enum.KeyCode.H,
        I = Enum.KeyCode.I, J = Enum.KeyCode.J, K = Enum.KeyCode.K, L = Enum.KeyCode.L,
        M = Enum.KeyCode.M, N = Enum.KeyCode.N, O = Enum.KeyCode.O, P = Enum.KeyCode.P,
        Q = Enum.KeyCode.Q, R = Enum.KeyCode.R, S = Enum.KeyCode.S, T = Enum.KeyCode.T,
        U = Enum.KeyCode.U, V = Enum.KeyCode.V, W = Enum.KeyCode.W, X = Enum.KeyCode.X,
        Y = Enum.KeyCode.Y, Z = Enum.KeyCode.Z,
    }
    return keyMap[keyName] or Enum.KeyCode[keyName] or Enum.KeyCode.C
end

local function _camIsKnocked(character)
    if not character then return false end
    local bodyEffects = character:FindFirstChild("BodyEffects")
    if bodyEffects then
        local ko = bodyEffects:FindFirstChild("K.O")
        return ko and ko.Value == true
    end
    return false
end

local function _camIsGrabbed(plr)
    return plr and plr.Character and plr.Character:FindFirstChild("GRABBING_CONSTRAINT") ~= nil
end

local _camRayParams = RaycastParams.new()
_camRayParams.FilterType = Enum.RaycastFilterType.Blacklist
_camRayParams.IgnoreWater = true

local function _camIsPartVisible(origin, targetPart, ignoreList)
    if not origin or not targetPart then return false end
    local direction = (targetPart.Position - origin).Unit
    local distance = (targetPart.Position - origin).Magnitude
    local filter = {LocalPlayer.Character}
    if ignoreList then
        for _, v in ipairs(ignoreList) do table.insert(filter, v) end
    end
    _camRayParams.FilterDescendantsInstances = filter
    local result = workspace:Raycast(origin, direction * distance, _camRayParams)
    if not result then return true end
    return result.Instance == targetPart or result.Instance:IsDescendantOf(targetPart.Parent)
end

local function _camGetClosestPartToMouse(char)
    local m = services.UIS:GetMouseLocation()
    local nearestPart, nearestDist = nil, math.huge
    local parts = { "Head", "UpperTorso", "LowerTorso", "LeftUpperArm", "LeftLowerArm", "LeftHand", "RightUpperArm", "RightLowerArm", "RightHand", "LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "RightUpperLeg", "RightLowerLeg", "RightFoot", "HumanoidRootPart" }
    for _, name in ipairs(parts) do
        local part = char:FindFirstChild(name)
        if part then
            local screenPos, onScreen = camera:WorldToViewportPoint(part.Position)
            if onScreen then
                local dist = (Vector2.new(screenPos.X, screenPos.Y) - Vector2.new(m.X, m.Y)).Magnitude
                if dist < nearestDist then nearestDist = dist nearestPart = part end
            end
        end
    end
    return nearestPart
end

local function _camGetClosestPointOnPart(Part, Scale)
    local PartCFrame = Part.CFrame
    local PartSize = Part.Size
    local PartSizeTransformed = PartSize * (Scale / 2)
    local MousePosition = services.UIS:GetMouseLocation()
    local CurrentCamera = workspace.CurrentCamera
    local MouseRay = CurrentCamera:ViewportPointToRay(MousePosition.X, MousePosition.Y)
    local Transformed = PartCFrame:PointToObjectSpace(MouseRay.Origin + (MouseRay.Direction * MouseRay.Direction:Dot(PartCFrame.Position - MouseRay.Origin)))
    if mouse.Target == Part then return Vector3.new(mouse.Hit.X, mouse.Hit.Y, mouse.Hit.Z) end
    return PartCFrame * Vector3.new(
        math.clamp(Transformed.X, -PartSizeTransformed.X, PartSizeTransformed.X),
        math.clamp(Transformed.Y, -PartSizeTransformed.Y, PartSizeTransformed.Y),
        math.clamp(Transformed.Z, -PartSizeTransformed.Z, PartSizeTransformed.Z)
    )
end

local function _camGetClosestPointOnPartBasic(Part)
    if Part then
        local MouseRay = mouse.UnitRay
        MouseRay = MouseRay.Origin + (MouseRay.Direction * (Part.Position - MouseRay.Origin).Magnitude)
        local Point = (MouseRay.Y >= (Part.Position - Part.Size / 2).Y and MouseRay.Y <= (Part.Position + Part.Size / 2).Y) and (Part.Position + Vector3.new(0, -Part.Position.Y + MouseRay.Y, 0)) or Part.Position
        local Check = RaycastParams.new()
        Check.FilterType = Enum.RaycastFilterType.Whitelist
        Check.FilterDescendantsInstances = {Part}
        local Ray = workspace:Raycast(MouseRay, (Point - MouseRay), Check)
        if mouse.Target == Part then return mouse.Hit.Position end
        if Ray then return Ray.Position else return mouse.Hit.Position end
    end
end

local function _camGetHitPosition(Target)
    if not Target or not Target.Character then return nil end
    local Character = Target.Character
    local NearestPart = _camGetClosestPartToMouse(Character)
    local HitPosition
    if settings.Camlock.HitPart == "Closest Point" then
        if not NearestPart then NearestPart = Character:FindFirstChild("HumanoidRootPart") end
        if not NearestPart then return nil end
        if settings.Camlock.ClosestPointMode == "Default" then
            HitPosition = _camGetClosestPointOnPart(NearestPart, settings.Camlock.ClosestPointScale)
        else
            HitPosition = _camGetClosestPointOnPartBasic(NearestPart)
        end
    elseif settings.Camlock.HitPart == "Closest Part" then
        if not NearestPart then NearestPart = Character:FindFirstChild("HumanoidRootPart") end
        if not NearestPart then return nil end
        HitPosition = NearestPart.Position
    else
        local part = Character:FindFirstChild(settings.Camlock.HitPart)
        if not part then part = Character:FindFirstChild("HumanoidRootPart") end
        HitPosition = part and part.Position
    end
    if not HitPosition then return nil end
    if settings.Camlock.PredictionEnabled then
        local RootPart = Character:FindFirstChild("HumanoidRootPart")
        if RootPart then
            HitPosition = HitPosition + RootPart.Velocity * Vector3.new(settings.Camlock.PredictionX, settings.Camlock.PredictionY, settings.Camlock.PredictionZ)
        end
    end
    return HitPosition
end

local function _camGetBestTarget()
    local Closest = nil
    local Distance = settings.Camlock.FOVRadius > 0 and settings.Camlock.FOVRadius or math.huge
    local pClosest = nil
    local pDistance = settings.Camlock.FOVRadius > 0 and settings.Camlock.FOVRadius or math.huge
    local MousePosition = services.UIS:GetMouseLocation()
    for _, plr in ipairs(services.Players:GetPlayers()) do
        if plr ~= LocalPlayer and plr.Character and _tagOf(plr) ~= "whitelist" then
            local Character = plr.Character
            local HumanoidRootPart = Character:FindFirstChild("HumanoidRootPart")
            if HumanoidRootPart then
                local Position, OnScreen = camera:WorldToViewportPoint(HumanoidRootPart.Position)
                do
                    local skip = false
                    if settings.Camlock.Conditions.ForceField and Character:FindFirstChild("Forcefield") then skip = true end
                    if not skip and settings.Camlock.Conditions.Visible then
                        local localHead = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("Head")
                        if localHead and not _camIsPartVisible(localHead.Position, HumanoidRootPart, {Character}) then skip = true end
                    end
                    if not skip and settings.Camlock.Conditions.Carried and _camIsGrabbed(plr) then skip = true end
                    if not skip and settings.Camlock.Conditions.Knocked and _camIsKnocked(Character) then skip = true end
                    if not skip and settings.Camlock.Conditions.SelfKnocked and _camIsKnocked(LocalPlayer.Character) then skip = true end
                    if not skip and settings.Camlock.MaxDistance > 0 then
                        local myRoot = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
                        if myRoot and (myRoot.Position - HumanoidRootPart.Position).Magnitude > settings.Camlock.MaxDistance then skip = true end
                    end
                    if not skip then
                        local Magnitude
                        if OnScreen then
                            Magnitude = (Vector2.new(Position.X, Position.Y) - MousePosition).Magnitude
                        else
                            local behindRoot = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
                            Magnitude = behindRoot and (behindRoot.Position - HumanoidRootPart.Position).Magnitude + 100000 or math.huge
                        end
                        local useP = (_tagOf(plr) == "priority")
                        local lim = useP and pDistance or Distance
                        if Magnitude < lim then
                            if useP then pClosest = plr pDistance = Magnitude else Closest = plr Distance = Magnitude end
                        end
                    end
                end
            end
        end
    end
    if pClosest then return pClosest end
    return Closest
end

local function _camIsHoldingGun()
    local char = LocalPlayer.Character
    if not char then return false end
    local tool = char:FindFirstChildOfClass("Tool")
    if not tool then return false end
    if tool:FindFirstChild("Ammo") then return true end
    if tool:FindFirstChild("Magazine") then return true end
    local gunModule = services.ReplicatedStorage:FindFirstChild("Modules")
    if gunModule then
        local gunHandler = gunModule:FindFirstChild("GunHandler")
        if gunHandler then
            local success, module = pcall(function() return require(gunHandler) end)
            if success and module and module.getGun then
                local success2, gun = pcall(function() return module.getGun(tool) end)
                if success2 and gun then return true end
            end
        end
    end
    return false
end

local _Camlock = { Target = nil, Active = false, Connection = nil }

local function _camUpdate()
    if not settings.Camlock.Enabled then
        _Camlock.Active = false
        _Camlock.Target = nil
        return
    end
    if settings.Camlock.Mode == "Always" and not _Camlock.Active then
        local autoTarget = _camGetBestTarget()
        if autoTarget then
            _Camlock.Target = autoTarget
            _Camlock.Active = true
        end
    end
    if not _Camlock.Active then return end
    if not _Camlock.Target or not _Camlock.Target.Character then _Camlock.Active = false return end
    local Character = _Camlock.Target.Character
    if not Character:FindFirstChild("HumanoidRootPart") then _Camlock.Active = false return end
    if settings.Camlock.Conditions.ForceField and Character:FindFirstChild("Forcefield") then return end
    if settings.Camlock.Conditions.Knocked and _camIsKnocked(Character) then return end
    if settings.Camlock.Conditions.SelfKnocked and _camIsKnocked(LocalPlayer.Character) then return end
    if settings.Camlock.Conditions.Carried and _camIsGrabbed(_Camlock.Target) then return end
    local HitPosition = _camGetHitPosition(_Camlock.Target)
    if not HitPosition then return end
    local Smoothing = settings.Camlock.Smooth
    if settings.Camlock.PullStrengthEnabled then
        local RootPart = Character:FindFirstChild("HumanoidRootPart")
        if RootPart then
            if RootPart.Velocity.Magnitude > 15 then
                Smoothing = settings.Camlock.PullStrengthMove
            else
                Smoothing = settings.Camlock.PullStrengthBase
            end
        end
    end
    local EasedSmoothing = services.TweenService:GetValue(Smoothing, Enum.EasingStyle[settings.Camlock.EasingStyle], Enum.EasingDirection[settings.Camlock.EasingDirection])
    camera.CFrame = camera.CFrame:Lerp(CFrame.new(camera.CFrame.Position, HitPosition), EasedSmoothing)
end

local function _camEnable()
    if not settings.Camlock.Enabled then return end
    local target = _camGetBestTarget()
    if target then
        _Camlock.Target = target
        _Camlock.Active = true
        if not _Camlock.Connection then _Camlock.Connection = services.RunService.RenderStepped:Connect(_camUpdate) end
    end
end

local function _camDisable()
    _Camlock.Active = false
    _Camlock.Target = nil
end

if not _Camlock.Connection then
    _Camlock.Connection = services.RunService.RenderStepped:Connect(_camUpdate)
end

local function _checkKnock(char)
    if not settings.Silent.Knock then return false end
    local effects = char:FindFirstChild("Bodyeffects") or char:FindFirstChild("BodyEffects")
    if not effects then return false end
    local ko = effects:FindFirstChild("K.O") or effects:FindFirstChild("KO")
    local dead = effects:FindFirstChild("Dead")
    if ko and ko.Value == true then return true end
    if dead and dead.Value == true then return true end
    return false
end

local function _getPart(char)
    local closest = nil
    local shortest = math.huge
    local mpos = Vector2.new(mouse.X, mouse.Y)
    local parts = {"Head", "HumanoidRootPart", "LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "RightUpperLeg", "RightLowerLeg", "RightFoot", "LeftUpperArm", "LeftLowerArm", "LeftHand", "RightUpperArm", "RightLowerArm", "RightHand"}
    for _, pName in ipairs(parts) do
        local p = char:FindFirstChild(pName)
        if p then
            local pos, on = camera:WorldToScreenPoint(p.Position)
            if on then
                local dist = (Vector2.new(pos.X, pos.Y) - mpos).Magnitude
                if dist < shortest then shortest = dist closest = p end
            end
        end
    end
    return closest or char:FindFirstChild("Head")
end

local function _silentOn()
    if not settings.Silent.Enabled then return false end
    if settings.Silent.Mode == "Always" then return true end
    return settings.Silent.Active == true
end

local function _getTarget(fov)
    local mpos = Vector2.new(mouse.X, mouse.Y)
    local best = nil
    local bestDist = fov or settings.Silent.FOV
    local pBest = nil
    local pBestDist = fov or settings.Silent.FOV
    for _, v in pairs(services.Players:GetPlayers()) do
        local tag = _tagOf(v)
        if tag ~= "whitelist" and v ~= LocalPlayer and v.Character and v.Character:FindFirstChild("Humanoid") and v.Character.Humanoid.Health > 0 then
            if not _checkKnock(v.Character) then
                local part
                if settings.Silent.AimPart == "Closest Part" then
                    part = _getPart(v.Character)
                elseif settings.Silent.AimPart == "Body" then
                    part = v.Character:FindFirstChild("HumanoidRootPart")
                elseif settings.Silent.AimPart == "Left Leg" then
                    part = v.Character:FindFirstChild("LeftUpperLeg") or v.Character:FindFirstChild("LeftLeg")
                elseif settings.Silent.AimPart == "Right Leg" then
                    part = v.Character:FindFirstChild("RightUpperLeg") or v.Character:FindFirstChild("RightLeg")
                elseif settings.Silent.AimPart == "Left Arm" then
                    part = v.Character:FindFirstChild("LeftUpperArm") or v.Character:FindFirstChild("LeftArm")
                elseif settings.Silent.AimPart == "Right Arm" then
                    part = v.Character:FindFirstChild("RightUpperArm") or v.Character:FindFirstChild("RightArm")
                else
                    part = v.Character:FindFirstChild("Head")
                end
                if part then
                    local pos, on = camera:WorldToScreenPoint(part.Position)
                    if on then
                        local vec = Vector2.new(pos.X, pos.Y)
                        local dist = (vec - mpos).Magnitude
                        local useP = (tag == "priority")
                        local lim = useP and pBestDist or bestDist
                        if dist < lim then
                            local good = true
                            if settings.Silent.Wall then
                                local ray = Ray.new(camera.CFrame.Position, (part.Position - camera.CFrame.Position).Unit * 500)
                                local hit = workspace:FindPartOnRayWithIgnoreList(ray, {LocalPlayer.Character, camera})
                                good = hit ~= nil and hit:IsDescendantOf(v.Character)
                            end
                            if good then
                                if useP then pBestDist = dist pBest = part else bestDist = dist best = part end
                            end
                        end
                    end
                end
            end
        end
    end
    if pBest then return pBest end
    return best
end

local _pingTable = {
    { 200, 300, 0.18742 }, { 180, 195, 0.16779 }, { 140, 180, 0.16 }, { 110, 140, 0.15934 },
    { 105, 110, 0.138 }, { 90, 105, 0.136 }, { 80, 90, 0.134 }, { 70, 80, 0.131 },
    { 60, 70, 0.1229 }, { 50, 60, 0.1225 }, { 0, 50, 0.1256 },
}
local function _silentPrediction()
    if settings.Silent.AutoPrediction then
        local ok, ping = pcall(function()
            return services.Stats.Network.ServerStatsItem["Data Ping"]:GetValue()
        end)
        if ok and type(ping) == "number" then
            for _, e in ipairs(_pingTable) do
                if ping >= e[1] and ping < e[2] then return e[3] end
            end
            return 0.1256
        end
        return settings.Silent.Prediction
    end
    return settings.Silent.Prediction
end

local _gh, _old
local _ok, _res = pcall(function()
    return require(services.ReplicatedStorage.Modules.GunHandler)
end)
if _ok then
    _gh = _res
    _old = _gh.getAim
    _gh.getAim = function(origin, maxDist)
        if settings.Silent.Exclude then
            local tool = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Tool")
            if tool and (tool.Name == "[Revolver]" or tool.Name == "Revolver") then return _old(origin, maxDist) end
        end
        if _silentOn() then
            local target = _getTarget()
            if target then
                local aimPos = target.Position
                local pred = _silentPrediction()
                if pred > 0 then
                    aimPos = aimPos + target.Velocity * pred
                end
                local dir = (aimPos - origin).Unit
                dir = _avoidWhitelist(origin, dir, maxDist or 200)
                return dir, math.min((aimPos - origin).Magnitude, maxDist or 200)
            end
        end
        local fdir, fdist = _old(origin, maxDist)
        fdir = _avoidWhitelist(origin, fdir, fdist)
        return fdir, fdist
    end
end

local _spreadLib, _originalRoll
pcall(function()
    local gunHandlerScript = services.ReplicatedStorage:WaitForChild("Modules"):WaitForChild("GunHandler")
    _spreadLib = require(gunHandlerScript:WaitForChild("Spread"))
end)

if _spreadLib and type(_spreadLib.roll) == "function" then
    _originalRoll = _spreadLib.roll
    local function _scaleVec(v)
        if typeof(v) ~= "Vector3" then return v end
        return v * (settings.Silent.Spread / 100)
    end
    _spreadLib.roll = function(...)
        if type(checkcaller) == "function" and checkcaller() then return _originalRoll(...) end
        local result = _originalRoll(...)
        if typeof(result) == "table" then
            local scaled = table.create(#result)
            for i = 1, #result do scaled[i] = _scaleVec(result[i]) end
            return scaled
        end
        return _scaleVec(result)
    end
end

local function _applyContrast(value)
    local atm = services.Lighting:FindFirstChildOfClass("Atmosphere")
    local baseDensity = DAHOOD_DEFAULT_FOG.Atmosphere.Density
    local baseBrightness = 2
    local baseAmbient = services.Lighting.Ambient
    local baseOutdoorAmbient = services.Lighting.OutdoorAmbient
    local baseColorShift = services.Lighting.ColorShift_Top

    if value == 0 then
        if atm then atm.Density = baseDensity end
        services.Lighting.Brightness = baseBrightness
        services.Lighting.Ambient = Color3.fromRGB(70, 70, 70)
        services.Lighting.OutdoorAmbient = Color3.fromRGB(128, 128, 128)
        services.Lighting.ColorShift_Top = Color3.fromRGB(0, 0, 0)
    elseif value > 0 then
        local t = value / 10
        if atm then atm.Density = math.clamp(baseDensity + (t * 0.5), 0, 1) end
        services.Lighting.Brightness = math.clamp(baseBrightness + (t * 1.5), 0, 10)
        services.Lighting.Ambient = Color3.fromRGB(
            math.clamp(70 + (t * 60), 0, 255),
            math.clamp(70 + (t * 60), 0, 255),
            math.clamp(70 + (t * 60), 0, 255)
        )
        services.Lighting.OutdoorAmbient = Color3.fromRGB(
            math.clamp(128 + (t * 80), 0, 255),
            math.clamp(128 + (t * 80), 0, 255),
            math.clamp(128 + (t * 80), 0, 255)
        )
        services.Lighting.ColorShift_Top = Color3.fromRGB(
            math.clamp(t * 40, 0, 255),
            math.clamp(t * 40, 0, 255),
            math.clamp(t * 40, 0, 255)
        )
    else
        local t = math.abs(value) / 20
        if atm then atm.Density = math.clamp(baseDensity - (t * 0.3), 0, 1) end
        services.Lighting.Brightness = math.clamp(baseBrightness - (t * 1.5), 0, 10)
        local targetGray = 128 - (t * 40)
        services.Lighting.Ambient = Color3.fromRGB(
            math.clamp(70 - (t * 40), 0, 255),
            math.clamp(70 - (t * 40), 0, 255),
            math.clamp(70 - (t * 40), 0, 255)
        )
        services.Lighting.OutdoorAmbient = Color3.fromRGB(
            math.clamp(128 - (t * 80), 0, 255),
            math.clamp(128 - (t * 80), 0, 255),
            math.clamp(128 - (t * 80), 0, 255)
        )
        services.Lighting.ColorShift_Top = Color3.fromRGB(
            math.clamp(-t * 30, -255, 0) + 255,
            math.clamp(-t * 30, -255, 0) + 255,
            math.clamp(-t * 30, -255, 0) + 255
        )
    end
end

local _main = Instance.new("Frame")
_main.Name = "_main"
_main.Size = UDim2.fromOffset(980, 520)
_main.Position = UDim2.fromScale(0.5, 0.5)
_main.AnchorPoint = Vector2.new(0.5, 0.5)
_main.BackgroundColor3 = themes["Dark"].Main
_main.BorderSizePixel = 0
_main.Parent = ScreenGui
Instance.new("UICorner", _main).CornerRadius = UDim.new(0, 12)
local _uiScale = Instance.new("UIScale")
_uiScale.Scale = settings.UIScale
_uiScale.Parent = _main

local _BG_PRESETS = {
    None = nil,
    Galaxy = { colors = { Color3.fromRGB(8, 6, 24), Color3.fromRGB(48, 24, 96), Color3.fromRGB(14, 10, 40) }, spin = true },
    Nebula = { colors = { Color3.fromRGB(30, 8, 48), Color3.fromRGB(96, 24, 120), Color3.fromRGB(16, 10, 32) }, spin = true },
    Aurora = { colors = { Color3.fromRGB(6, 26, 30), Color3.fromRGB(20, 96, 84), Color3.fromRGB(10, 20, 46) }, spin = true },
    Sunset = { colors = { Color3.fromRGB(40, 16, 60), Color3.fromRGB(200, 80, 60), Color3.fromRGB(255, 150, 90) }, spin = false },
    Samurai = { colors = { Color3.fromRGB(16, 8, 8), Color3.fromRGB(96, 16, 16), Color3.fromRGB(40, 10, 10) }, spin = false },
    Candy = { colors = { Color3.fromRGB(60, 16, 56), Color3.fromRGB(220, 90, 170), Color3.fromRGB(120, 70, 200) }, spin = true },
}

local _bgFrame = Instance.new("Frame")
_bgFrame.Name = "_bgFrame"
_bgFrame.Size = UDim2.new(1, 0, 1, 0)
_bgFrame.BackgroundColor3 = Color3.new(1, 1, 1)
_bgFrame.BorderSizePixel = 0
_bgFrame.ZIndex = 0
_bgFrame.Visible = false
_bgFrame.Parent = _main
Instance.new("UICorner", _bgFrame).CornerRadius = UDim.new(0, 12)
local _bgGrad = Instance.new("UIGradient")
_bgGrad.Rotation = 90
_bgGrad.Parent = _bgFrame
local _bgImage = Instance.new("ImageLabel")
_bgImage.Name = "_bgImage"
_bgImage.Size = UDim2.new(1, 0, 1, 0)
_bgImage.BackgroundTransparency = 1
_bgImage.Image = ""
_bgImage.ScaleType = Enum.ScaleType.Crop
_bgImage.ZIndex = 0
_bgImage.Visible = false
_bgImage.Parent = _main
Instance.new("UICorner", _bgImage).CornerRadius = UDim.new(0, 12)

local _gripCorner = Instance.new("Frame")
_gripCorner.Size = UDim2.new(0, 18, 0, 18)
_gripCorner.Position = UDim2.new(1, -14, 1, -14)
_gripCorner.BackgroundColor3 = Color3.new(1, 1, 1)
_gripCorner.BackgroundTransparency = 0.75
_gripCorner.Active = true
_gripCorner.ZIndex = 30
_gripCorner.Parent = _main
Instance.new("UICorner", _gripCorner).CornerRadius = UDim.new(0, 4)
local _gripR = Instance.new("Frame")
_gripR.Size = UDim2.new(0, 6, 1, -40)
_gripR.Position = UDim2.new(1, -3, 0, 20)
_gripR.BackgroundColor3 = Color3.new(1, 1, 1)
_gripR.BackgroundTransparency = 0.82
_gripR.Active = true
_gripR.ZIndex = 30
_gripR.Parent = _main
Instance.new("UICorner", _gripR).CornerRadius = UDim.new(1, 0)
local _gripB = Instance.new("Frame")
_gripB.Size = UDim2.new(1, -40, 0, 6)
_gripB.Position = UDim2.new(0, 20, 1, -3)
_gripB.BackgroundColor3 = Color3.new(1, 1, 1)
_gripB.BackgroundTransparency = 0.82
_gripB.Active = true
_gripB.ZIndex = 30
_gripB.Parent = _main
Instance.new("UICorner", _gripB).CornerRadius = UDim.new(1, 0)

local _resizeMode = nil
local _resizeStart = nil
local _startSize = nil
local function _beginResize(mode, input)
    _resizeMode = mode
    _resizeStart = input.Position
    _startSize = _main.Size
end
_gripCorner.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then _beginResize("both", input) end
end)
_gripR.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then _beginResize("w", input) end
end)
_gripB.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then _beginResize("h", input) end
end)
table.insert(state.Connections, services.UIS.InputChanged:Connect(function(input)
    if not _resizeMode then return end
    if input.UserInputType ~= Enum.UserInputType.MouseMovement and input.UserInputType ~= Enum.UserInputType.Touch then return end
    local dx = input.Position.X - _resizeStart.X
    local dy = input.Position.Y - _resizeStart.Y
    local w = math.clamp(_startSize.X.Offset + dx, 640, 1600)
    local h = math.clamp(_startSize.Y.Offset + dy, 380, 900)
    if _resizeMode == "both" then
        _main.Size = UDim2.fromOffset(w, h)
    elseif _resizeMode == "w" then
        _main.Size = UDim2.new(0, w, _startSize.Y.Scale, _startSize.Y.Offset)
    else
        _main.Size = UDim2.new(_startSize.X.Scale, _startSize.X.Offset, 0, h)
    end
end))
table.insert(state.Connections, services.UIS.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        _resizeMode = nil
    end
end))

local _dragBar = Instance.new("Frame")
_dragBar.Size = UDim2.new(1, 0, 0, 46)
_dragBar.BackgroundTransparency = 1
_dragBar.ZIndex = 100
_dragBar.Parent = _main

local _dragging, _dragStart, _startPos, _dragConn
table.insert(state.Connections, _dragBar.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        _dragging = true
        _dragStart = input.Position
        _startPos = _main.Position
        if _dragConn then _dragConn:Disconnect() end
        _dragConn = services.UIS.InputChanged:Connect(function(move)
            if not _dragging then return end
            if move.UserInputType ~= Enum.UserInputType.MouseMovement and move.UserInputType ~= Enum.UserInputType.Touch then return end
            local delta = move.Position - _dragStart
            _main.Position = UDim2.new(_startPos.X.Scale, _startPos.X.Offset + delta.X, _startPos.Y.Scale, _startPos.Y.Offset + delta.Y)
        end)
    end
end))
table.insert(state.Connections, services.UIS.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        _dragging = false
        if _dragConn then _dragConn:Disconnect() _dragConn = nil end
    end
end))

local _sidebar = Instance.new("Frame")
_sidebar.Name = "_sidebar"
_sidebar.Size = UDim2.new(0, 205, 1, 0)
_sidebar.BackgroundColor3 = themes["Dark"].Sidebar
_sidebar.BorderSizePixel = 0
_sidebar.Parent = _main
Instance.new("UICorner", _sidebar).CornerRadius = UDim.new(0, 12)

local _VAVILON_LOGO_B64 = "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"

local _logoAsset = nil
pcall(function()
    if writefile and getcustomasset and services.HttpService then
        writefile("vavilon_logo.png", services.HttpService:Base64Decode(_VAVILON_LOGO_B64))
        _logoAsset = getcustomasset("vavilon_logo.png")
    end
end)

local _logoGlow = Instance.new("Frame")
_logoGlow.Size = UDim2.new(0, 48, 0, 48)
_logoGlow.Position = UDim2.new(0, 8, 0, 3)
_logoGlow.BackgroundColor3 = themes["Dark"].Accent
_logoGlow.BackgroundTransparency = 0.88
_logoGlow.BorderSizePixel = 0
_logoGlow.ZIndex = 4
_logoGlow.Parent = _sidebar
Instance.new("UICorner", _logoGlow).CornerRadius = UDim.new(1, 0)

local _logoGlow2 = Instance.new("Frame")
_logoGlow2.Size = UDim2.new(0, 58, 0, 58)
_logoGlow2.Position = UDim2.new(0, 3, 0, -2)
_logoGlow2.BackgroundColor3 = themes["Dark"].Accent
_logoGlow2.BackgroundTransparency = 0.93
_logoGlow2.BorderSizePixel = 0
_logoGlow2.ZIndex = 3
_logoGlow2.Parent = _sidebar
Instance.new("UICorner", _logoGlow2).CornerRadius = UDim.new(1, 0)
table.insert(state.Elements, { type = "glow", btn = _logoGlow, btn2 = _logoGlow2 })

local _title = Instance.new("TextLabel")
_title.Size = UDim2.new(1, -98, 0, 40)
_title.Position = UDim2.new(0, 58, 0, 8)
_title.BackgroundTransparency = 1
_title.Text = "Vavilon"
_title.TextColor3 = themes["Dark"].Text
_title.TextXAlignment = Enum.TextXAlignment.Left
_title.TextYAlignment = Enum.TextYAlignment.Center
_title.Font = Enum.Font.GothamBold
_title.TextSize = 20
_title.ZIndex = 5
_title.Parent = _sidebar

if _logoAsset then
    local _logo = Instance.new("ImageLabel")
    _logo.Size = UDim2.new(0, 40, 0, 40)
    _logo.Position = UDim2.new(0, 12, 0, 7)
    _logo.BackgroundTransparency = 1
    _logo.Image = _logoAsset
    _logo.ZIndex = 6
    _logo.Parent = _sidebar
    task.spawn(function()
        local big, small = TweenInfo.new(1.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
        while _logoGlow.Parent do
            services.TweenService:Create(_logoGlow, big, { Size = UDim2.new(0, 60, 0, 60), Position = UDim2.new(0, 2, 0, -3), BackgroundTransparency = 0.95 }):Play()
            services.TweenService:Create(_logoGlow2, big, { Size = UDim2.new(0, 72, 0, 72), Position = UDim2.new(0, -4, 0, -9), BackgroundTransparency = 0.97 }):Play()
            task.wait(1.6)
            if not _logoGlow.Parent then break end
            services.TweenService:Create(_logoGlow, small, { Size = UDim2.new(0, 48, 0, 48), Position = UDim2.new(0, 8, 0, 3), BackgroundTransparency = 0.88 }):Play()
            services.TweenService:Create(_logoGlow2, small, { Size = UDim2.new(0, 58, 0, 58), Position = UDim2.new(0, 3, 0, -2), BackgroundTransparency = 0.93 }):Play()
            task.wait(1.6)
        end
    end)
end

local _brandTag = Instance.new("TextLabel")
_brandTag.Size = UDim2.new(1, -98, 0, 14)
_brandTag.Position = UDim2.new(0, 58, 0, 46)
_brandTag.BackgroundTransparency = 1
_brandTag.Text = "MadeByVibeRonix"
_brandTag.TextColor3 = themes["Dark"].Text
_brandTag.Font = Enum.Font.Gotham
_brandTag.TextSize = 11
_brandTag.TextXAlignment = Enum.TextXAlignment.Left
_brandTag.ZIndex = 5
_brandTag.Parent = _sidebar

local _sidebarLine = Instance.new("Frame")
_sidebarLine.Size = UDim2.new(1, -24, 0, 1)
_sidebarLine.Position = UDim2.new(0, 12, 0, 70)
_sidebarLine.BackgroundColor3 = themes["Dark"].Outline
_sidebarLine.BackgroundTransparency = 0.7
_sidebarLine.BorderSizePixel = 0
_sidebarLine.ZIndex = 5
_sidebarLine.Parent = _sidebar

local _tabRow = Instance.new("Frame")
_tabRow.Size = UDim2.new(1, -16, 0, 386)
_tabRow.Position = UDim2.new(0, 8, 0, 78)
_tabRow.BackgroundTransparency = 1
_tabRow.ZIndex = 5
_tabRow.Parent = _sidebar

local _tabLayout = Instance.new("UIListLayout")
_tabLayout.Padding = UDim.new(0, 4)
_tabLayout.FillDirection = Enum.FillDirection.Vertical
_tabLayout.VerticalAlignment = Enum.VerticalAlignment.Top
_tabLayout.SortOrder = Enum.SortOrder.LayoutOrder
_tabLayout.Parent = _tabRow

local _content = Instance.new("Frame")
_content.Size = UDim2.new(1, -229, 1, -60)
_content.Position = UDim2.new(0, 217, 0, 12)
_content.BackgroundColor3 = themes["Dark"].Content
_content.BorderSizePixel = 0
_content.Parent = _main
Instance.new("UICorner", _content).CornerRadius = UDim.new(0, 10)

local _pageHolder = Instance.new("Frame")
_pageHolder.Size = UDim2.new(1, -30, 1, -68)
_pageHolder.Position = UDim2.new(0, 15, 0, 56)
_pageHolder.BackgroundTransparency = 1
_pageHolder.Parent = _content

local _footerAvatar = Instance.new("ImageLabel")
_footerAvatar.Size = UDim2.fromOffset(26, 26)
_footerAvatar.Position = UDim2.new(0, 12, 1, -44)
_footerAvatar.BackgroundTransparency = 1
_footerAvatar.ZIndex = 5
_footerAvatar.Parent = _main
Instance.new("UICorner", _footerAvatar).CornerRadius = UDim.new(1, 0)

local _footerName = Instance.new("TextLabel")
_footerName.Size = UDim2.new(1, -70, 0, 26)
_footerName.Position = UDim2.new(0, 46, 1, -44)
_footerName.BackgroundTransparency = 1
_footerName.Text = LocalPlayer.DisplayName
_footerName.TextColor3 = themes["Dark"].Text
_footerName.Font = Enum.Font.GothamBold
_footerName.TextSize = 12
_footerName.TextXAlignment = Enum.TextXAlignment.Left
_footerName.TextYAlignment = Enum.TextYAlignment.Center
_footerName.TextTruncate = Enum.TextTruncate.AtEnd
_footerName.ZIndex = 5
_footerName.Parent = _main

task.spawn(function()
    local ok, img = pcall(function()
        return services.Players:GetUserThumbnailAsync(LocalPlayer.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100)
    end)
    if ok then _footerAvatar.Image = img end
end)

local _hint = Instance.new("TextLabel")
_hint.Size = UDim2.new(0, 260, 0, 26)
_hint.Position = UDim2.new(1, -12, 1, -32)
_hint.AnchorPoint = Vector2.new(1, 0)
_hint.BackgroundTransparency = 1
_hint.Text = "RightShift to toggle"
_hint.TextColor3 = Color3.fromRGB(130, 130, 140)
_hint.TextSize = 11
_hint.Font = Enum.Font.Gotham
_hint.TextXAlignment = Enum.TextXAlignment.Right
_hint.TextYAlignment = Enum.TextYAlignment.Center
_hint.ZIndex = 5
_hint.Parent = _main

local function _makeToggle(parent, y, text, key, val, cb)
    state.Values[key] = val
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, -20, 0, 34)
    row.Position = UDim2.new(0, 10, 0, y)
    row.BackgroundTransparency = 1
    row.Parent = parent

    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(0.55, 0, 1, 0)
    label.Text = text
    label.TextColor3 = themes[state.Current].Text
    label.TextSize = 13
    label.Font = Enum.Font.GothamBold
    label.BackgroundTransparency = 1
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.Parent = row

    local container = Instance.new("Frame")
    container.Size = UDim2.new(0, 44, 0, 24)
    container.Position = UDim2.new(1, -52, 0.5, -12)
    container.BackgroundColor3 = val and themes[state.Current].Accent or Color3.fromRGB(82, 82, 94)
    container.BackgroundTransparency = val and 0.3 or 0.4
    container.BorderSizePixel = 0
    container.Parent = row
    Instance.new("UICorner", container).CornerRadius = UDim.new(1, 0)

    local thumb = Instance.new("Frame")
    thumb.Size = UDim2.new(0, 18, 0, 18)
    thumb.Position = val and UDim2.new(1, -21, 0.5, -9) or UDim2.new(0, 3, 0.5, -9)
    thumb.BackgroundColor3 = Color3.fromRGB(18, 18, 22)
    thumb.BorderSizePixel = 0
    thumb.Parent = container
    Instance.new("UICorner", thumb).CornerRadius = UDim.new(1, 0)

    local element = { type = "toggle", container = container, label = label, thumb = thumb, isOn = val, key = key }
    table.insert(state.Elements, element)

    local function anim(t)
        services.TweenService:Create(container, TweenInfo.new(0.2), {
            BackgroundColor3 = t and themes[state.Current].Accent or Color3.fromRGB(82, 82, 94),
            BackgroundTransparency = t and 0.3 or 0.4
        }):Play()
        services.TweenService:Create(thumb, TweenInfo.new(0.2), {
            Position = t and UDim2.new(1, -21, 0.5, -9) or UDim2.new(0, 3, 0.5, -9)
        }):Play()
    end

    local function toggle()
        val = not val
        element.isOn = val
        state.Values[key] = val
        _playClick()
        anim(val)
        if cb then cb(val) end
    end

    container.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 then toggle() end
    end)
    thumb.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 then toggle() end
    end)
    return row
end

local _modePopup = nil
local _showPageFn = nil
local function _closeModePopup()
    if _modePopup then _modePopup:Destroy() _modePopup = nil end
end

local function _makeModeMenu(anchorBtn, current, onPick)
    _closeModePopup()
    local pop = Instance.new("Frame")
    pop.Size = UDim2.new(0, 110, 0, 98)
    pop.Position = UDim2.new(0, anchorBtn.AbsolutePosition.X - _main.AbsolutePosition.X + anchorBtn.AbsoluteSize.X - 110, 0, anchorBtn.AbsolutePosition.Y - _main.AbsolutePosition.Y + anchorBtn.AbsoluteSize.Y + 2)
    pop.BackgroundColor3 = themes[state.Current].Panel
    pop.BorderSizePixel = 0
    pop.ZIndex = 60
    pop.Parent = _main
    Instance.new("UICorner", pop).CornerRadius = UDim.new(0, 8)
    _modePopup = pop
    for i, m in ipairs({ "Always", "Toggle", "Hold" }) do
        local b = Instance.new("TextButton")
        b.Size = UDim2.new(1, -8, 0, 28)
        b.Position = UDim2.new(0, 4, 0, 4 + (i - 1) * 30)
        b.BackgroundColor3 = themes[state.Current].Panel
        b.BackgroundTransparency = m == current and 0 or 0.4
        b.Text = m
        b.TextColor3 = m == current and themes[state.Current].Accent or themes[state.Current].Text
        b.TextSize = 12
        b.Font = Enum.Font.Gotham
        b.ZIndex = 61
        b.Parent = pop
        Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
        b.MouseButton1Click:Connect(function()
            _playClick()
            onPick(m)
            _closeModePopup()
            task.defer(function()
                if _showPageFn and state.CurrentTab then _showPageFn(state.CurrentTab) end
            end)
        end)
    end
end

local function _makeCheck(parent, y, text, key, val, mode, cb)
    state.Values[key] = val
    local row = Instance.new("TextButton")
    row.Size = UDim2.new(1, -20, 0, 34)
    row.Position = UDim2.new(0, 10, 0, y)
    row.BackgroundTransparency = 1
    row.Text = ""
    row.Parent = parent

    local box = Instance.new("Frame")
    box.Size = UDim2.new(0, 18, 0, 18)
    box.Position = UDim2.new(0, 2, 0.5, -9)
    box.BackgroundColor3 = val and themes[state.Current].Accent or themes[state.Current].Panel
    box.BackgroundTransparency = 0.2
    box.BorderSizePixel = 0
    box.ZIndex = 3
    box.Parent = row
    Instance.new("UICorner", box).CornerRadius = UDim.new(0, 4)
    local boxStroke = Instance.new("UIStroke")
    boxStroke.Color = themes[state.Current].Outline
    boxStroke.Thickness = 1
    boxStroke.Parent = box

    local mark = Instance.new("TextLabel")
    mark.Size = UDim2.new(1, 0, 1, 0)
    mark.BackgroundTransparency = 1
    mark.Text = val and "✓" or ""
    mark.TextColor3 = Color3.fromRGB(18, 18, 22)
    mark.TextSize = 13
    mark.Font = Enum.Font.GothamBold
    mark.ZIndex = 4
    mark.Parent = box

    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(1, -30, 1, 0)
    label.Position = UDim2.new(0, 26, 0, 0)
    label.Text = text
    label.TextColor3 = themes[state.Current].Text
    label.TextSize = 13
    label.Font = Enum.Font.GothamBold
    label.BackgroundTransparency = 1
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.Parent = row

    local element = { type = "check", label = label, box = box, mark = mark, isOn = val, mode = mode, key = key }
    table.insert(state.Elements, element)

    local function sync()
        box.BackgroundColor3 = element.isOn and themes[state.Current].Accent or themes[state.Current].Panel
        mark.Text = element.isOn and "✓" or ""
    end

    row.MouseButton1Click:Connect(function()
        _playClick()
        element.isOn = not element.isOn
        state.Values[key] = element.isOn
        sync()
        if cb then cb(element.isOn, nil) end
    end)
    row.MouseButton2Click:Connect(function()
        _playClick()
        _makeModeMenu(row, element.mode or "Always", function(m)
            element.mode = m
            if element.isOn and cb then cb(element.isOn, m) end
        end)
    end)
    return row
end

local function _makeSlider(parent, y, text, key, val, min, max, step, cb)
    step = step or 0.001
    local function roundToStep(value)
        value = math.clamp(tonumber(value) or min, min, max)
        local steps = math.round((value - min) / step)
        local rounded = min + (steps * step)
        local stepText = string.format("%.10f", step):gsub("0+$", ""):gsub("%.$", "")
        local decimals = 0
        local decimalPart = stepText:match("%.(%d+)")
        if decimalPart then decimals = #decimalPart end
        if decimals > 0 then
            rounded = tonumber(string.format("%." .. decimals .. "f", rounded))
        else
            rounded = math.round(rounded)
        end
        return math.clamp(rounded, min, max)
    end
    local function formatValue(value)
        value = roundToStep(value)
        local stepText = string.format("%.10f", step):gsub("0+$", ""):gsub("%.$", "")
        local decimalPart = stepText:match("%.(%d+)")
        local decimals = decimalPart and #decimalPart or 0
        if decimals <= 0 then return tostring(math.round(value)) end
        local formatted = string.format("%." .. decimals .. "f", value)
        formatted = formatted:gsub("(%..-)0+$", "%1"):gsub("%.$", "")
        return formatted
    end

    val = roundToStep(val)
    state.Values[key] = val

    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, -20, 0, 34)
    row.Position = UDim2.new(0, 10, 0, y)
    row.BackgroundTransparency = 1
    row.Parent = parent

    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(0.30, 0, 1, 0)
    label.Text = text
    label.TextColor3 = themes[state.Current].Text
    label.TextSize = 13
    label.Font = Enum.Font.GothamBold
    label.BackgroundTransparency = 1
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.Parent = row

    local valBox = Instance.new("TextBox")
    valBox.Size = UDim2.new(0.14, 0, 0, 28)
    valBox.Position = UDim2.new(0.84, 0, 0.5, -14)
    valBox.Text = formatValue(val)
    valBox.TextColor3 = themes[state.Current].Accent
    valBox.TextSize = 13
    valBox.Font = Enum.Font.GothamBold
    valBox.BackgroundColor3 = _inputColor()
    valBox.BackgroundTransparency = 0.35
    valBox.BorderSizePixel = 0
    valBox.ClearTextOnFocus = false
    valBox.TextXAlignment = Enum.TextXAlignment.Center
    valBox.Parent = row
    Instance.new("UICorner", valBox).CornerRadius = UDim.new(0, 6)

    local trackC = Instance.new("Frame")
    trackC.Size = UDim2.new(0.48, 0, 1, 0)
    trackC.Position = UDim2.new(0.34, 0, 0, 0)
    trackC.BackgroundTransparency = 1
    trackC.Parent = row

    local track = Instance.new("Frame")
    track.Size = UDim2.new(1, 0, 0.3, 0)
    track.Position = UDim2.new(0, 0, 0.5, -0.15)
    track.BackgroundColor3 = Color3.fromRGB(82, 82, 94)
    track.BackgroundTransparency = 0.5
    track.BorderSizePixel = 0
    track.Active = true
    track.Parent = trackC
    Instance.new("UICorner", track).CornerRadius = UDim.new(1, 0)

    local p = math.clamp((val - min) / (max - min), 0, 1)

    local fill = Instance.new("Frame")
    fill.Size = UDim2.new(p, 0, 1, 0)
    fill.BackgroundColor3 = themes[state.Current].Accent
    fill.BackgroundTransparency = 0.3
    fill.BorderSizePixel = 0
    fill.Parent = track
    Instance.new("UICorner", fill).CornerRadius = UDim.new(1, 0)

    local thumb = Instance.new("Frame")
    thumb.Size = UDim2.new(0, 16, 0, 16)
    thumb.Position = UDim2.new(p, -8, 0.5, -8)
    thumb.BackgroundColor3 = Color3.fromRGB(18, 18, 22)
    thumb.BorderSizePixel = 0
    thumb.Parent = trackC
    Instance.new("UICorner", thumb).CornerRadius = UDim.new(1, 0)

    table.insert(state.Elements, {
        type = "slider", label = label, valLabel = valBox, valBox = valBox,
        fill = fill, thumb = thumb, track = track, key = key
    })

    local conn
    local dragging = false

    local function setValue(value)
        value = roundToStep(value)
        local np
        if max == min then np = 0 else np = math.clamp((value - min) / (max - min), 0, 1) end
        fill.Size = UDim2.new(np, 0, 1, 0)
        thumb.Position = UDim2.new(np, -8, 0.5, -8)
        valBox.Text = formatValue(value)
        state.Values[key] = value
        if cb then cb(value) end
    end

    local function update(input)
        local tPos = track.AbsolutePosition
        local tSize = track.AbsoluteSize
        if tSize.X <= 0 then return end
        local perc = math.clamp((input.Position.X - tPos.X) / tSize.X, 0, 1)
        local value = min + (perc * (max - min))
        setValue(value)
    end

    local function startDragging(input)
        if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then return end
        _playClick()
        dragging = true
        update(input)
        if conn then conn:Disconnect() end
        conn = services.UIS.InputChanged:Connect(function(move)
            if not dragging then return end
            if move.UserInputType == Enum.UserInputType.MouseMovement or move.UserInputType == Enum.UserInputType.Touch then
                update(move)
            end
        end)
    end

    track.InputBegan:Connect(startDragging)
    thumb.InputBegan:Connect(startDragging)
    services.UIS.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
            if conn then conn:Disconnect() conn = nil end
        end
    end)

    valBox.FocusLost:Connect(function()
        local typed = valBox.Text
        local negative = typed:sub(1, 1) == "-"
        local cleaned = typed:gsub("[^%d%.]", "")
        local firstDot = cleaned:find("%.")
        if firstDot then
            cleaned = cleaned:sub(1, firstDot) .. cleaned:sub(firstDot + 1):gsub("%.", "")
        end
        if negative then cleaned = "-" .. cleaned end
        local entered = tonumber(cleaned)
        if entered ~= nil then setValue(entered) else valBox.Text = formatValue(state.Values[key]) end
    end)
    return row
end

local function _makeDropdown(parent, y, text, items, def, cb)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, -20, 0, 34)
    row.Position = UDim2.new(0, 10, 0, y)
    row.BackgroundTransparency = 1
    row.Parent = parent

    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(0.3, 0, 1, 0)
    label.Text = text
    label.TextColor3 = themes[state.Current].Text
    label.TextSize = 13
    label.Font = Enum.Font.GothamBold
    label.BackgroundTransparency = 1
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.Parent = row

    local main = Instance.new("TextButton")
    main.Size = UDim2.new(0, 160, 0, 30)
    main.Position = UDim2.new(1, -170, 0.5, -15)
    main.BackgroundColor3 = _inputColor()
    main.BackgroundTransparency = 0.4
    main.Text = items[def or 1]
    main.TextColor3 = themes[state.Current].Text
    main.Font = Enum.Font.Gotham
    main.TextSize = 12
    main.ZIndex = 5
    main.Parent = row
    Instance.new("UICorner", main).CornerRadius = UDim.new(0, 6)

    local scroll = Instance.new("ScrollingFrame")
    scroll.Size = UDim2.new(0, 160, 0, math.min(#items * 28, 120))
    scroll.Position = UDim2.new(1, -170, 0, 34)
    scroll.BackgroundColor3 = themes[state.Current].Panel
    scroll.BackgroundTransparency = 0.1
    scroll.BorderSizePixel = 0
    scroll.Visible = false
    scroll.ZIndex = 6
    scroll.CanvasSize = UDim2.new(0, 0, 0, #items * 28)
    scroll.ScrollBarThickness = 2
    scroll.ScrollBarImageColor3 = themes[state.Current].Accent
    scroll.Parent = row
    Instance.new("UICorner", scroll).CornerRadius = UDim.new(0, 6)

    local scrollItems = {}
    for i, item in ipairs(items) do
        local btn = Instance.new("TextButton")
        btn.Size = UDim2.new(1, 0, 0, 26)
        btn.Position = UDim2.new(0, 0, 0, (i - 1) * 28)
        btn.BackgroundColor3 = themes[state.Current].Panel
        btn.BackgroundTransparency = 0.2
        btn.Text = "  " .. item
        btn.TextColor3 = themes[state.Current].Text
        btn.Font = Enum.Font.Gotham
        btn.TextSize = 12
        btn.ZIndex = 7
        btn.Parent = scroll
        Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 4)
        table.insert(scrollItems, btn)
        btn.MouseButton1Click:Connect(function()
            _playClick()
            main.Text = item
            scroll.Visible = false
            if cb then cb(i, item) end
        end)
    end

    table.insert(state.Elements, { type = "dropdown", label = label, main = main, scroll = scroll, items = scrollItems })
    main.MouseButton1Click:Connect(function()
        _playClick()
        scroll.Visible = not scroll.Visible
    end)
    return row
end

local function _makeKeybind(parent, y, text, def, cb)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, -20, 0, 34)
    row.Position = UDim2.new(0, 10, 0, y)
    row.BackgroundTransparency = 1
    row.Parent = parent

    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(0.4, 0, 1, 0)
    label.Text = text
    label.TextColor3 = themes[state.Current].Text
    label.TextSize = 13
    label.Font = Enum.Font.GothamBold
    label.BackgroundTransparency = 1
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.Parent = row

    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(0, 90, 0, 30)
    btn.Position = UDim2.new(1, -100, 0.5, -15)
    btn.BackgroundColor3 = _inputColor()
    btn.BackgroundTransparency = 0.4
    btn.Text = def
    btn.TextColor3 = themes[state.Current].Text
    btn.Font = Enum.Font.GothamBold
    btn.TextSize = 13
    btn.Parent = row
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)

    table.insert(state.Elements, { type = "keybind", label = label, btn = btn })

    local binding = false
    btn.MouseButton1Click:Connect(function()
        binding = true
        btn.BackgroundColor3 = themes[state.Current].Accent
        btn.BackgroundTransparency = 0.2
        btn.Text = "..."
    end)
    services.UIS.InputBegan:Connect(function(input, gpe)
        if gpe then return end
        if binding and input.UserInputType == Enum.UserInputType.Keyboard then
            btn.Text = input.KeyCode.Name
            btn.BackgroundColor3 = _inputColor()
            btn.BackgroundTransparency = 0.4
            binding = false
            if cb then cb(input.KeyCode.Name) end
        end
    end)
    return row
end

local function _makeText(parent, y, text, height)
    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, -20, 0, height or 30)
    lbl.Position = UDim2.new(0, 10, 0, y)
    lbl.BackgroundTransparency = 1
    lbl.Text = text
    lbl.TextColor3 = themes[state.Current].Text
    lbl.TextSize = 13
    lbl.Font = Enum.Font.Gotham
    lbl.TextWrapped = true
    lbl.TextXAlignment = Enum.TextXAlignment.Center
    lbl.Parent = parent
    table.insert(state.Elements, { type = "text", label = lbl })
    return lbl
end

local function _makeHexInput(parent, y, placeholder, defaultValue, cb)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, -20, 0, 34)
    row.Position = UDim2.new(0, 10, 0, y)
    row.BackgroundTransparency = 1
    row.Parent = parent

    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(0.30, 0, 1, 0)
    label.Text = placeholder
    label.TextColor3 = themes[state.Current].Text
    label.TextSize = 13
    label.Font = Enum.Font.GothamBold
    label.BackgroundTransparency = 1
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.Parent = row

    local box = Instance.new("TextBox")
    box.Size = UDim2.new(0.5, 0, 0, 30)
    box.Position = UDim2.new(0.5, 0, 0.5, -15)
    box.BackgroundColor3 = _inputColor()
    box.BackgroundTransparency = 0.35
    box.BorderSizePixel = 0
    box.Text = defaultValue or "#C2C2C2"
    box.TextColor3 = themes[state.Current].Text
    box.Font = Enum.Font.Gotham
    box.TextSize = 12
    box.ClearTextOnFocus = false
    box.TextXAlignment = Enum.TextXAlignment.Center
    box.Parent = row
    Instance.new("UICorner", box).CornerRadius = UDim.new(0, 6)

    table.insert(state.Elements, { type = "textbox", label = label, box = box })

    box.FocusLost:Connect(function(enterPressed)
        if not enterPressed then return end
        local hex = box.Text:gsub("#", "")
        if #hex == 6 and hex:match("^[%x]+$") then
            local r = tonumber(hex:sub(1, 2), 16)
            local g = tonumber(hex:sub(3, 4), 16)
            local b = tonumber(hex:sub(5, 6), 16)
            local color = Color3.fromRGB(r, g, b)
            if cb then cb(color, "#" .. hex:upper()) end
        end
    end)

    return row, box
end

local _colorWheelPopup = nil

local function _makeColorPicker(parent, y, label, defaultColor, cb)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, -20, 0, 34)
    row.Position = UDim2.new(0, 10, 0, y)
    row.BackgroundTransparency = 1
    row.Parent = parent

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(0.30, 0, 1, 0)
    lbl.Text = label
    lbl.TextColor3 = themes[state.Current].Text
    lbl.TextSize = 13
    lbl.Font = Enum.Font.GothamBold
    lbl.BackgroundTransparency = 1
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Parent = row
    table.insert(state.Elements, { type = "text", label = lbl })

    local current = defaultColor or Color3.fromRGB(145, 100, 220)

    local swatch = Instance.new("TextButton")
    swatch.Size = UDim2.new(0.5, 0, 0, 30)
    swatch.Position = UDim2.new(0.5, 0, 0.5, -15)
    swatch.BackgroundColor3 = current
    swatch.BorderSizePixel = 0
    swatch.Text = ""
    swatch.AutoButtonColor = false
    swatch.Parent = row
    Instance.new("UICorner", swatch).CornerRadius = UDim.new(0, 6)

    swatch.MouseButton1Click:Connect(function()
        _playClick()
        if _colorWheelPopup then
            _colorWheelPopup:Destroy()
            _colorWheelPopup = nil
            return
        end

        local h0, s0, v0 = swatch.BackgroundColor3:ToHSV()
        local hue, sat, val = h0, s0, v0

        local pop = Instance.new("Frame")
        pop.Size = UDim2.new(0, 240, 0, 324)
        pop.Position = UDim2.new(0.5, -120, 0.5, -162)
        pop.BackgroundColor3 = Color3.fromRGB(18, 18, 22)
        pop.BorderSizePixel = 0
        pop.ZIndex = 50
        pop.Parent = ScreenGui
        Instance.new("UICorner", pop).CornerRadius = UDim.new(0, 10)
        local popStroke = Instance.new("UIStroke")
        popStroke.Color = Color3.fromRGB(70, 70, 80)
        popStroke.Thickness = 1
        popStroke.Parent = pop
        _colorWheelPopup = pop

        local title = Instance.new("TextLabel")
        title.Size = UDim2.new(1, -44, 0, 26)
        title.Position = UDim2.new(0, 12, 0, 4)
        title.BackgroundTransparency = 1
        title.Text = label
        title.TextColor3 = Color3.fromRGB(235, 235, 240)
        title.TextSize = 13
        title.Font = Enum.Font.GothamBold
        title.TextXAlignment = Enum.TextXAlignment.Left
        title.ZIndex = 51
        title.Parent = pop

        local closeBtn = Instance.new("TextButton")
        closeBtn.Size = UDim2.new(0, 24, 0, 24)
        closeBtn.Position = UDim2.new(1, -30, 0, 5)
        closeBtn.BackgroundTransparency = 1
        closeBtn.Text = "X"
        closeBtn.TextColor3 = Color3.fromRGB(235, 235, 240)
        closeBtn.TextSize = 14
        closeBtn.Font = Enum.Font.GothamBold
        closeBtn.ZIndex = 51
        closeBtn.Parent = pop
        closeBtn.MouseButton1Click:Connect(function()
            _playClick()
            if _colorWheelPopup == pop then _colorWheelPopup = nil end
            pop:Destroy()
        end)

        local wheel = Instance.new("Frame")
        wheel.Size = UDim2.new(0, 200, 0, 200)
        wheel.Position = UDim2.new(0.5, -100, 0, 38)
        wheel.BackgroundTransparency = 1
        wheel.ZIndex = 51
        wheel.Parent = pop

        local SEG = 72
        for i = 1, SEG do
            local h = (i - 1) / SEG
            local spoke = Instance.new("Frame")
            spoke.Size = UDim2.new(0, 9, 0, 100)
            spoke.AnchorPoint = Vector2.new(0.5, 1)
            spoke.Position = UDim2.new(0.5, 0, 0.5, 0)
            spoke.Rotation = 360 * h
            spoke.BackgroundColor3 = Color3.fromHSV(h, 1, 1)
            spoke.BorderSizePixel = 0
            spoke.ZIndex = 51
            spoke.Parent = wheel
            local grad = Instance.new("UIGradient")
            grad.Rotation = 90
            grad.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromHSV(h, 1, 1))
            grad.Parent = spoke
        end

        local cursor = Instance.new("Frame")
        cursor.Size = UDim2.new(0, 14, 0, 14)
        cursor.AnchorPoint = Vector2.new(0.5, 0.5)
        cursor.BackgroundColor3 = Color3.new(1, 1, 1)
        cursor.BorderSizePixel = 0
        cursor.ZIndex = 53
        cursor.Parent = wheel
        Instance.new("UICorner", cursor).CornerRadius = UDim.new(1, 0)
        local cursorStroke = Instance.new("UIStroke")
        cursorStroke.Color = Color3.new(0, 0, 0)
        cursorStroke.Thickness = 2
        cursorStroke.Parent = cursor

        local hexLbl = Instance.new("TextLabel")
        hexLbl.Size = UDim2.new(1, 0, 0, 22)
        hexLbl.Position = UDim2.new(0, 0, 0, 296)
        hexLbl.BackgroundTransparency = 1
        hexLbl.Text = ""
        hexLbl.TextColor3 = Color3.fromRGB(235, 235, 240)
        hexLbl.TextSize = 13
        hexLbl.Font = Enum.Font.Gotham
        hexLbl.ZIndex = 51
        hexLbl.Parent = pop

        local bar = Instance.new("Frame")
        bar.Size = UDim2.new(0, 200, 0, 16)
        bar.Position = UDim2.new(0.5, -100, 0, 268)
        bar.BorderSizePixel = 0
        bar.ZIndex = 51
        bar.Parent = pop
        Instance.new("UICorner", bar).CornerRadius = UDim.new(0, 8)
        local barg = Instance.new("UIGradient")
        barg.Parent = bar

        local barDot = Instance.new("Frame")
        barDot.Size = UDim2.new(0, 10, 0, 22)
        barDot.AnchorPoint = Vector2.new(0.5, 0.5)
        barDot.Position = UDim2.new(val, 0, 0.5, 0)
        barDot.BackgroundColor3 = Color3.new(1, 1, 1)
        barDot.BorderSizePixel = 0
        barDot.ZIndex = 53
        barDot.Parent = bar
        Instance.new("UICorner", barDot).CornerRadius = UDim.new(1, 0)
        local barDotStroke = Instance.new("UIStroke")
        barDotStroke.Color = Color3.new(0, 0, 0)
        barDotStroke.Thickness = 2
        barDotStroke.Parent = barDot

        local function refresh()
            local col = Color3.fromHSV(hue, sat, val)
            current = col
            swatch.BackgroundColor3 = col
            barg.Color = ColorSequence.new(Color3.new(0, 0, 0), Color3.fromHSV(hue, sat, 1))
            hexLbl.Text = string.format("#%02X%02X%02X", math.round(col.R * 255), math.round(col.G * 255), math.round(col.B * 255))
            if cb then pcall(cb, col) end
        end

        local function syncCursor()
            local dist = sat * 100
            local rad = math.rad(hue * 360)
            cursor.Position = UDim2.new(0.5, math.sin(rad) * dist, 0.5, -math.cos(rad) * dist)
            barDot.Position = UDim2.new(val, 0, 0.5, 0)
        end

        local function pickWheel(input)
            if not pop.Parent then return end
            local ap, as = wheel.AbsolutePosition, wheel.AbsoluteSize
            local dx = input.Position.X - (ap.X + as.X / 2)
            local dy = input.Position.Y - (ap.Y + as.Y / 2)
            local half = math.max(as.X / 2, 1)
            sat = math.clamp(math.sqrt(dx * dx + dy * dy) / half, 0, 1)
            local ang = math.deg(math.atan2(dx, -dy))
            if ang < 0 then ang = ang + 360 end
            hue = (ang % 360) / 360
            syncCursor()
            refresh()
        end

        local function pickBar(input)
            if not pop.Parent then return end
            local ap, as = bar.AbsolutePosition, bar.AbsoluteSize
            val = math.clamp((input.Position.X - ap.X) / math.max(as.X, 1), 0, 1)
            syncCursor()
            refresh()
        end

        local draggingWheel, draggingBar = false, false
        wheel.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                draggingWheel = true
                pickWheel(input)
            end
        end)
        bar.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                draggingBar = true
                pickBar(input)
            end
        end)
        local moveConn = services.UIS.InputChanged:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
                if draggingWheel then pickWheel(input) end
                if draggingBar then pickBar(input) end
            end
        end)
        local endConn = services.UIS.InputEnded:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                draggingWheel = false
                draggingBar = false
            end
        end)
        pop.Destroying:Connect(function()
            pcall(function() moveConn:Disconnect() endConn:Disconnect() end)
        end)

        syncCursor()
        refresh()
    end)

    return row, swatch
end

local function _makeButton(parent, y, text, cb)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1, -20, 0, 34)
    btn.Position = UDim2.new(0, 10, 0, y)
    btn.BackgroundColor3 = _inputColor()
    btn.BackgroundTransparency = 0.35
    btn.Text = text
    btn.TextColor3 = themes[state.Current].Text
    btn.Font = Enum.Font.GothamBold
    btn.TextSize = 13
    btn.Parent = parent
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)
    table.insert(state.Elements, { type = "button", btn = btn })
    btn.MouseButton1Click:Connect(function()
        _playClick()
        if cb then cb() end
    end)
    return btn
end

local function _updateUITheme()
    local t = themes[state.Current]
    local inputCol = _inputColor()
    for _, e in pairs(state.Elements) do
        if e.type == "toggle" then
            e.label.TextColor3 = t.Text
            e.container.BackgroundColor3 = e.isOn and t.Accent or Color3.fromRGB(82, 82, 94)
        elseif e.type == "check" then
            e.label.TextColor3 = t.Text
            e.box.BackgroundColor3 = e.isOn and t.Accent or t.Panel
        elseif e.type == "slider" then
            e.label.TextColor3 = t.Text
            e.valLabel.TextColor3 = t.Accent
            e.valLabel.BackgroundColor3 = inputCol
            e.fill.BackgroundColor3 = t.Accent
        elseif e.type == "dropdown" then
            e.label.TextColor3 = t.Text
            e.main.BackgroundColor3 = inputCol
            e.main.TextColor3 = t.Text
            if e.scroll then
                e.scroll.BackgroundColor3 = t.Panel
                e.scroll.ScrollBarImageColor3 = t.Accent
            end
            if e.items then
                for _, item in pairs(e.items) do
                    item.BackgroundColor3 = t.Panel
                    item.TextColor3 = t.Text
                end
            end
        elseif e.type == "keybind" then
            e.label.TextColor3 = t.Text
            e.btn.BackgroundColor3 = inputCol
            e.btn.TextColor3 = t.Text
        elseif e.type == "text" then
            e.label.TextColor3 = t.Text
        elseif e.type == "stroke" then
        elseif e.type == "textbox" then
            e.label.TextColor3 = t.Text
            e.box.BackgroundColor3 = inputCol
            e.box.TextColor3 = t.Text
        elseif e.type == "button" then
            e.btn.BackgroundColor3 = inputCol
            e.btn.TextColor3 = t.Text
        elseif e.type == "glow" then
            e.btn.BackgroundColor3 = t.Accent
            e.btn2.BackgroundColor3 = t.Accent
        end
    end
end

local function _replaceThemeColors(root, oldT, newT)
    local map = {
        [oldT.Main] = newT.Main, [oldT.Sidebar] = newT.Sidebar,
        [oldT.Content] = newT.Content, [oldT.Panel] = newT.Panel,
        [oldT.Accent] = newT.Accent, [oldT.AccentLight] = newT.AccentLight,
        [oldT.Text] = newT.Text, [oldT.Stroke] = newT.Stroke,
        [oldT.Outline] = newT.Outline,
    }
    local function rc(v)
        for o, n in pairs(map) do
            if v == o then return n end
        end
        return v
    end
    local function apply(obj)
        for _, tb in pairs(state.ThemeButtons) do
            if obj == tb or obj:IsDescendantOf(tb) then return end
        end
        if obj:IsA("GuiObject") then
            obj.BackgroundColor3 = rc(obj.BackgroundColor3)
            obj.BorderColor3 = rc(obj.BorderColor3)
            if obj:IsA("TextLabel") or obj:IsA("TextButton") or obj:IsA("TextBox") then
                obj.TextColor3 = rc(obj.TextColor3)
            end
            if obj:IsA("ScrollingFrame") then obj.ScrollBarImageColor3 = rc(obj.ScrollBarImageColor3) end
        elseif obj:IsA("UIStroke") then
            obj.Color = rc(obj.Color)
        end
        for _, c in ipairs(obj:GetChildren()) do apply(c) end
    end
    apply(root)
end

local _applyTheme, _applySky, _customSky, _fovCircle, _camCircle, _updateFovCircle, _skyStash, _applyBackground, _bgGradTween
local _saveConfig, _loadConfig, _configFile, _getConfigPath, _listSavedConfigs, _deleteConfig, _resetToDefaults
local _protectTarget, _protectHealth, _protectNext, _protectUntil = nil, nil, 0, 0

_updateFovCircle = function()
    pcall(function()
        local visible = settings.Silent.Enabled and settings.Silent.ShowCircle and (settings.Silent.Mode == "Always" or settings.Silent.Active)
        if visible then
            if not _fovCircle then
                _fovCircle = Drawing.new("Circle")
                _fovCircle.Thickness = 1.5
                _fovCircle.NumSides = 64
                _fovCircle.Filled = false
                _fovCircle.Transparency = 1
            end
            _fovCircle.Visible = true
            _fovCircle.Radius = settings.Silent.FOV
            _fovCircle.Color = settings.ESP.Color
            local m = services.UIS:GetMouseLocation()
            _fovCircle.Position = Vector2.new(m.X, m.Y)
        elseif _fovCircle then
            _fovCircle.Visible = false
        end
        local camVisible = settings.Camlock.Enabled and settings.Camlock.ShowCircle and settings.Camlock.FOVRadius > 0
        if camVisible then
            if not _camCircle then
                _camCircle = Drawing.new("Circle")
                _camCircle.Thickness = 1.5
                _camCircle.NumSides = 64
                _camCircle.Filled = false
                _camCircle.Transparency = 1
            end
            _camCircle.Visible = true
            _camCircle.Radius = settings.Camlock.FOVRadius
            _camCircle.Color = Color3.fromRGB(255, 170, 80)
            local m2 = services.UIS:GetMouseLocation()
            _camCircle.Position = Vector2.new(m2.X, m2.Y)
        elseif _camCircle then
            _camCircle.Visible = false
        end
    end)
end

local function _killAll()
    pcall(function()
        settings.Silent.Enabled = false
        settings.Silent.FOV = 1000 settings.Silent.Spread = 100
        if _spreadLib and _originalRoll and _spreadLib.roll ~= _originalRoll then
            pcall(function() _spreadLib.roll = _originalRoll end)
        end
        settings.Speed.Enabled = false settings.Speed.Active = false
        settings.Jump.Enabled = false settings.Jump.Active = false
        settings.Spider.Enabled = false settings.Spider.Active = false
        settings.Hitbox.Enabled = false
        settings.ESP.Enabled = false settings.ESP.Active = false
        settings.Fire.Enabled = false
        settings.Protect.Enabled = false
        _protectTarget = nil
        settings.Avatar.Headless = false
        settings.Avatar.Korblox = false
        if LocalPlayer.Character then
            pcall(function()
                local head = LocalPlayer.Character:FindFirstChild("Head")
                local face = LocalPlayer.Character:FindFirstChild("Face")
                if head then head.Transparency = 0 end
                if face then face.Transparency = 0 end
            end)
        end
        _camDisable()
        if _Camlock.Connection then pcall(function() _Camlock.Connection:Disconnect() end) _Camlock.Connection = nil end
        settings.Silent.ShowCircle = false
        if _fovCircle then pcall(function() _fovCircle:Remove() end) _fovCircle = nil end
        if _camCircle then pcall(function() _camCircle:Remove() end) _camCircle = nil end
        pcall(function() if mouse1release then mouse1release() end end)
        if LocalPlayer.Character then
            local h = LocalPlayer.Character:FindFirstChild("Humanoid")
            if h then h.WalkSpeed = 16 h.JumpPower = 50 end
        end
        services.Lighting:SetAttribute("DayTimeValue", nil)
        services.Lighting.FogColor = DAHOOD_DEFAULT_FOG.FogColor
        services.Lighting.FogStart = DAHOOD_DEFAULT_FOG.FogStart
        services.Lighting.FogEnd = DAHOOD_DEFAULT_FOG.FogEnd
        local atm = services.Lighting:FindFirstChildOfClass("Atmosphere")
        if atm then
            atm.Color = DAHOOD_DEFAULT_FOG.Atmosphere.Color
            atm.Density = DAHOOD_DEFAULT_FOG.Atmosphere.Density
            atm.Offset = DAHOOD_DEFAULT_FOG.Atmosphere.Offset
            atm.Glare = DAHOOD_DEFAULT_FOG.Atmosphere.Glare
            atm.Haze = DAHOOD_DEFAULT_FOG.Atmosphere.Haze
            atm.Decay = DAHOOD_DEFAULT_FOG.Atmosphere.Decay
        end
        services.Lighting.Brightness = 2
        pcall(function() if setfpscap then setfpscap(60) end end)
        if shared.Saved and shared.Saved.GunModifiers and shared.Saved.GunModifiers.SkinChanger then
            local _sc = shared.Saved.GunModifiers.SkinChanger
            _sc.Enabled = false
            if type(_sc.Skins) == "table" then
                for k in pairs(_sc.Skins) do _sc.Skins[k] = "Default" end
            end
        end
        if shared.VavilonSkinReset then
            pcall(shared.VavilonSkinReset)
            task.delay(0.25, function() pcall(shared.VavilonSkinReset) end)
        end
        for _, pl in ipairs(services.Players:GetPlayers()) do
            if pl.Character then
                local root = pl.Character:FindFirstChild("HumanoidRootPart")
                if root then
                    root.Size = Vector3.new(2, 2, 1)
                    root.Transparency = 1
                    root.Material = Enum.Material.Plastic
                    root.CanCollide = false
                end
            end
        end
        if LocalPlayer.Character then
            local char = LocalPlayer.Character
            local head = char:FindFirstChild("Head")
            local face = char:FindFirstChild("Face")
            if head then head.Transparency = 0 end
            if face then face.Transparency = 0 end
            for _, pn in ipairs({ "LeftUpperLeg", "LeftLowerLeg", "LeftFoot" }) do
                local part = char:FindFirstChild(pn)
                if part then part.Transparency = 0 end
            end
        end
        if _hoverSound then pcall(function() _hoverSound:Destroy() end) end
        if _clickSound then pcall(function() _clickSound:Destroy() end) end
    end)
    for _, c in ipairs(state.Connections) do
        pcall(function() if c.Connected then c:Disconnect() end end)
    end
    for _, o in pairs(state.ESPPool) do
        pcall(function()
            if o.box then o.box:Destroy() end
            if o.bill then o.bill:Destroy() end
            if o.hl then o.hl:Destroy() end
        end)
    end
    state.ESPPool = {}
    state.HitboxCache = setmetatable({}, { __mode = "k" })
    if _customSky then pcall(function() _customSky:Destroy() end) end
    if _skyStash then
        for _, atm in ipairs(_skyStash) do
            pcall(function() atm.Parent = services.Lighting end)
        end
        _skyStash = nil
    end
    ScreenGui:Destroy()
end

local function _buildPageContent(page, tabName)
        local panel = Instance.new("ScrollingFrame")
        panel.Name = "_panel"
        panel.Size = UDim2.new(1, 0, 1, -66)
        panel.Position = UDim2.new(0, 0, 0, 62)
        panel.BackgroundColor3 = themes["Dark"].Panel
        panel.BorderSizePixel = 0
        panel.ScrollBarThickness = 0
        panel.ScrollBarImageColor3 = themes["Dark"].Accent
        panel.AutomaticCanvasSize = Enum.AutomaticSize.Y
        panel.CanvasSize = UDim2.new(0, 0, 0, 0)
        panel.ScrollingDirection = Enum.ScrollingDirection.Y
        panel.Parent = page
        Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 12)

        local padding = Instance.new("UIPadding")
        padding.PaddingTop = UDim.new(0, 10)
        padding.PaddingBottom = UDim.new(0, 10)
        padding.PaddingLeft = UDim.new(0, 5)
        padding.PaddingRight = UDim.new(0, 5)
        padding.Parent = panel

        local yOff = 0

        if tabName == "Combat" then
            _makeText(panel, yOff, "━━━ Auto Fire ━━━", 24) yOff = yOff + 30
            _makeToggle(panel, yOff, "Auto Fire (hold LMB)", "autofire_enabled", settings.Fire.Enabled, function(v) settings.Fire.Enabled = v end) yOff = yOff + 38
            _makeSlider(panel, yOff, "Shot Delay", "autofire_delay", settings.Fire.Delay, 0.05, 2, 0.05, function(v) settings.Fire.Delay = v end) yOff = yOff + 42

            _makeText(panel, yOff, "━━━ Auto Protect ━━━", 24) yOff = yOff + 30
            _makeToggle(panel, yOff, "Auto Protect", "protect_enabled", settings.Protect.Enabled, function(v)
                settings.Protect.Enabled = v
                if not v then _protectTarget = nil end
            end) yOff = yOff + 38
            _makeSlider(panel, yOff, "Protect Distance", "protect_dist", settings.Protect.Distance, 10, 500, 1, function(v) settings.Protect.Distance = v end) yOff = yOff + 38
            _makeToggle(panel, yOff, "Camlock Attacker", "protect_cam", settings.Protect.Camlock, function(v) settings.Protect.Camlock = v end) yOff = yOff + 38
            _makeToggle(panel, yOff, "Shoot Attacker", "protect_shoot", settings.Protect.Shoot, function(v) settings.Protect.Shoot = v end) yOff = yOff + 42

            _makeText(panel, yOff, "━━━ Silent Aim ━━━", 24) yOff = yOff + 30
            _makeCheck(panel, yOff, "Silent Aim", "silent_enabled", settings.Silent.Enabled, settings.Silent.Mode, function(v, m)
                settings.Silent.Enabled = v
                if m then
                    settings.Silent.Mode = m
                    settings.Silent.Active = false
                end
                if _updateFovCircle then _updateFovCircle() end
            end) yOff = yOff + 38
            if settings.Silent.Mode ~= "Always" then
                _makeKeybind(panel, yOff, "Silent Keybind", settings.Silent.Bind, function(v) settings.Silent.Bind = v end) yOff = yOff + 40
            end
            _makeToggle(panel, yOff, "Exclude Revolver", "silent_exclude", settings.Silent.Exclude, function(v) settings.Silent.Exclude = v end) yOff = yOff + 38
            _makeToggle(panel, yOff, "Wall Check", "silent_wall", settings.Silent.Wall, function(v) settings.Silent.Wall = v end) yOff = yOff + 38
            _makeToggle(panel, yOff, "Knock Check", "silent_knock", settings.Silent.Knock, function(v) settings.Silent.Knock = v end) yOff = yOff + 40
            _makeSlider(panel, yOff, "Silent FOV Radius", "silent_fov", settings.Silent.FOV, 0, 1000, 1, function(v) settings.Silent.FOV = v end) yOff = yOff + 38
            _makeToggle(panel, yOff, "Show FOV Circle", "silent_showcircle", settings.Silent.ShowCircle, function(v)
                settings.Silent.ShowCircle = v
                if _updateFovCircle then _updateFovCircle() end
            end) yOff = yOff + 38
            _makeToggle(panel, yOff, "Auto Prediction (ping)", "silent_autopred", settings.Silent.AutoPrediction, function(v) settings.Silent.AutoPrediction = v end) yOff = yOff + 38
            _makeSlider(panel, yOff, "Silent Prediction", "silent_pred", settings.Silent.Prediction, 0, 0.3, 0.001, function(v) settings.Silent.Prediction = v end) yOff = yOff + 42
            _makeSlider(panel, yOff, "Bullet Spread", "silent_spread", settings.Silent.Spread, 0, 100, 1, function(v) settings.Silent.Spread = v end) yOff = yOff + 40
            _makeDropdown(panel, yOff, "Aim Part", { "Head", "Body", "Left Leg", "Right Leg", "Left Arm", "Right Arm", "Closest Part" }, 1, function(i, v) settings.Silent.AimPart = v end) yOff = yOff + 46

            _makeText(panel, yOff, "━━━ Camlock ━━━", 24) yOff = yOff + 30
            _makeCheck(panel, yOff, "Camlock", "cam_enabled", settings.Camlock.Enabled, settings.Camlock.Mode, function(v, m)
                settings.Camlock.Enabled = v
                if m then
                    settings.Camlock.Mode = m
                end
                if not v or (m and m == "Always") then _camDisable() end
            end) yOff = yOff + 38
            if settings.Camlock.Mode ~= "Always" then
                _makeKeybind(panel, yOff, "Camlock Keybind", settings.Camlock.ToggleKey, function(v) settings.Camlock.ToggleKey = v end) yOff = yOff + 40
            end
            _makeDropdown(panel, yOff, "Hit Part", _camAllHitPartOptions, table.find(_camAllHitPartOptions, settings.Camlock.HitPart) or 4, function(i, v) settings.Camlock.HitPart = v end) yOff = yOff + 40
            _makeSlider(panel, yOff, "Camlock FOV Radius", "cam_fov", settings.Camlock.FOVRadius, 0, 1000, 1, function(v) settings.Camlock.FOVRadius = v end) yOff = yOff + 38
            _makeToggle(panel, yOff, "Show FOV Circle", "cam_showcircle", settings.Camlock.ShowCircle, function(v)
                settings.Camlock.ShowCircle = v
                if _updateFovCircle then _updateFovCircle() end
            end) yOff = yOff + 38
            _makeSlider(panel, yOff, "Max Distance", "cam_max_dist", settings.Camlock.MaxDistance, 0, 100000, 1, function(v) settings.Camlock.MaxDistance = v end) yOff = yOff + 38
            _makeSlider(panel, yOff, "Smoothness", "cam_smooth", settings.Camlock.Smooth, 0, 1, 0.001, function(v) settings.Camlock.Smooth = v end) yOff = yOff + 38
            _makeToggle(panel, yOff, "Prediction", "cam_pred_enabled", settings.Camlock.PredictionEnabled, function(v) settings.Camlock.PredictionEnabled = v end) yOff = yOff + 38
            _makeSlider(panel, yOff, "Prediction Value", "cam_pred_x", settings.Camlock.PredictionX, 0.001, 0.1, 0.001, function(v)
                settings.Camlock.PredictionX = v settings.Camlock.PredictionY = v settings.Camlock.PredictionZ = v
            end) yOff = yOff + 38
            _makeToggle(panel, yOff, "Wall Check", "cam_wall", settings.Camlock.Conditions.Visible, function(v) settings.Camlock.Conditions.Visible = v end) yOff = yOff + 38
            _makeToggle(panel, yOff, "Knock Check", "cam_knock", settings.Camlock.Conditions.Knocked, function(v) settings.Camlock.Conditions.Knocked = v end) yOff = yOff + 46

            _makeText(panel, yOff, "━━━ Hitbox Expander ━━━", 24) yOff = yOff + 30
            _makeToggle(panel, yOff, "Hitbox Expander", "hitbox_enabled", settings.Hitbox.Enabled, function(v) settings.Hitbox.Enabled = v end) yOff = yOff + 38
            _makeSlider(panel, yOff, "Head Size", "hitbox_size", settings.Hitbox.HeadSize, 0.01, 30, 0.01, function(v) settings.Hitbox.HeadSize = v end) yOff = yOff + 38
            _makeSlider(panel, yOff, "Transparency", "hitbox_trans", settings.Hitbox.Transparency, 0, 1, 0.01, function(v) settings.Hitbox.Transparency = v end) yOff = yOff + 46
            _makeColorPicker(panel, yOff, "Hitbox Color", settings.Hitbox.Color, function(color)
                settings.Hitbox.Color = color
            end) yOff = yOff + 44

        elseif tabName == "Atmosphere" then
            _makeText(panel, yOff, "━━━ Fog ━━━", 24) yOff = yOff + 30
            _makeDropdown(panel, yOff, "Fog Color", { "Pink", "Purple", "Yellow", "Green", "Blue", "Orange" }, 1, function(i, n)
                local map = { Pink = Color3.fromRGB(255, 200, 220), Purple = Color3.fromRGB(200, 180, 240), Yellow = Color3.fromRGB(255, 240, 180), Green = Color3.fromRGB(180, 240, 200), Blue = Color3.fromRGB(180, 220, 255), Orange = Color3.fromRGB(255, 210, 180) }
                settings.Fog.Color = map[n] or DAHOOD_DEFAULT_FOG.FogColor
                services.Lighting.FogColor = settings.Fog.Color
                if services.Lighting:FindFirstChild("Atmosphere") then services.Lighting.Atmosphere.FogColor = settings.Fog.Color end
            end)
            yOff = yOff + 40

            local _, fogSw = _makeColorPicker(panel, yOff, "Fog Color", settings.Fog.Color, function(color)
                settings.Fog.Color = color
                services.Lighting.FogColor = color
                if services.Lighting:FindFirstChild("Atmosphere") then services.Lighting.Atmosphere.FogColor = color end
            end)
            yOff = yOff + 44

            _makeSlider(panel, yOff, "Fog Intensity", "fog_intensity", settings.Fog.Intensity, 0, 2000, 1, function(v)
                settings.Fog.Intensity = v
                services.Lighting.FogEnd = v
                services.Lighting.FogStart = 0
            end)
            yOff = yOff + 40

            _makeSlider(panel, yOff, "Contrast", "fog_contrast", settings.Fog.Contrast, -20, 10, 1, function(v)
                settings.Fog.Contrast = v
                _applyContrast(v)
            end)
            yOff = yOff + 40

            _makeButton(panel, yOff, "Reset Fog (Da Hood Default)", function()
                settings.Fog.Color = DAHOOD_DEFAULT_FOG.FogColor
                settings.Fog.Intensity = DAHOOD_DEFAULT_FOG.FogEnd
                settings.Fog.Contrast = 0
                services.Lighting.FogColor = DAHOOD_DEFAULT_FOG.FogColor
                services.Lighting.FogStart = DAHOOD_DEFAULT_FOG.FogStart
                services.Lighting.FogEnd = DAHOOD_DEFAULT_FOG.FogEnd
                local atm = services.Lighting:FindFirstChildOfClass("Atmosphere")
                if atm then
                    atm.Color = DAHOOD_DEFAULT_FOG.Atmosphere.Color
                    atm.Density = DAHOOD_DEFAULT_FOG.Atmosphere.Density
                    atm.Offset = DAHOOD_DEFAULT_FOG.Atmosphere.Offset
                    atm.Glare = DAHOOD_DEFAULT_FOG.Atmosphere.Glare
                    atm.Haze = DAHOOD_DEFAULT_FOG.Atmosphere.Haze
                    atm.Decay = DAHOOD_DEFAULT_FOG.Atmosphere.Decay
                end
                services.Lighting.Brightness = 2
                services.Lighting.Ambient = Color3.fromRGB(70, 70, 70)
                services.Lighting.OutdoorAmbient = Color3.fromRGB(128, 128, 128)
                services.Lighting.ColorShift_Top = Color3.fromRGB(0, 0, 0)
                if fogSw then fogSw.BackgroundColor3 = DAHOOD_DEFAULT_FOG.FogColor end
            end)
            yOff = yOff + 46

            _makeText(panel, yOff, "━━━ Custom Sky ━━━", 24) yOff = yOff + 30
            _makeDropdown(panel, yOff, "Sky Preset", { "Default", "Setting Sun", "Fade Blue", "Classic Blue", "Pink Dusk", "Galaxy", "Deep Space", "Custom" }, table.find({ "Default", "Setting Sun", "Fade Blue", "Classic Blue", "Pink Dusk", "Galaxy", "Deep Space", "Custom" }, settings.Sky.Preset) or 1, function(i, v)
                settings.Sky.Preset = v
                _applySky(v, settings.Sky.Custom)
                if _hint and _hint.Parent then
                    _hint.Text = "Sky: " .. v
                    task.delay(2, function() if _hint and _hint.Parent then _hint.Text = settings.MenuKey .. " to toggle" end end)
                end
            end) yOff = yOff + 46

            local _skyLbl = Instance.new("TextLabel")
            _skyLbl.Size = UDim2.new(0.35, 0, 0, 30)
            _skyLbl.Position = UDim2.new(0, 10, 0, yOff)
            _skyLbl.BackgroundTransparency = 1
            _skyLbl.Text = "Sky ID"
            _skyLbl.TextColor3 = themes[state.Current].Text
            _skyLbl.TextSize = 13
            _skyLbl.Font = Enum.Font.GothamBold
            _skyLbl.TextXAlignment = Enum.TextXAlignment.Left
            _skyLbl.Parent = panel
            table.insert(state.Elements, { type = "text", label = _skyLbl })

            local _skyBox = Instance.new("TextBox")
            _skyBox.Size = UDim2.new(0.45, 0, 0, 30)
            _skyBox.Position = UDim2.new(0.5, 0, 0, yOff)
            _skyBox.BackgroundColor3 = _inputColor()
            _skyBox.BackgroundTransparency = 0.35
            _skyBox.BorderSizePixel = 0
            _skyBox.PlaceholderText = "asset id"
            _skyBox.PlaceholderColor3 = themes[state.Current].Text
            _skyBox.Text = settings.Sky.Custom or ""
            _skyBox.TextColor3 = themes[state.Current].Text
            _skyBox.Font = Enum.Font.Gotham
            _skyBox.TextSize = 12
            _skyBox.ClearTextOnFocus = false
            _skyBox.TextXAlignment = Enum.TextXAlignment.Center
            _skyBox.Parent = panel
            Instance.new("UICorner", _skyBox).CornerRadius = UDim.new(0, 6)
            table.insert(state.Elements, { type = "textbox", label = _skyLbl, box = _skyBox })
            _skyBox.FocusLost:Connect(function(enterPressed)
                if not enterPressed then return end
                settings.Sky.Custom = _skyBox.Text
                settings.Sky.Preset = "Custom"
                _applySky("Custom", _skyBox.Text)
            end)
            yOff = yOff + 40

        elseif tabName == "Misc" then
            _makeText(panel, yOff, "━━━ Movement ━━━", 24) yOff = yOff + 30
            _makeToggle(panel, yOff, "Speed Hack", "speed_enabled", settings.Speed.Enabled, function(v)
                settings.Speed.Enabled = v
                if not v then settings.Speed.Active = false
                    if LocalPlayer.Character then local h = LocalPlayer.Character:FindFirstChild("Humanoid") if h then h.WalkSpeed = 16 end end
                end
            end) yOff = yOff + 38
            _makeSlider(panel, yOff, "Speed Value", "speed_value", settings.Speed.Value, 16, 500, 1, function(v) settings.Speed.Value = v end) yOff = yOff + 38
            _makeKeybind(panel, yOff, "Speed Keybind", settings.Speed.Bind, function(v) settings.Speed.Bind = v end) yOff = yOff + 40
            _makeToggle(panel, yOff, "Jump Boost", "jump_enabled", settings.Jump.Enabled, function(v)
                settings.Jump.Enabled = v
                if not v then settings.Jump.Active = false
                    if LocalPlayer.Character then local h = LocalPlayer.Character:FindFirstChild("Humanoid") if h then h.JumpPower = 50 end end
                end
            end) yOff = yOff + 38
            _makeSlider(panel, yOff, "Jump Value", "jump_value", settings.Jump.Value, 30, 500, 1, function(v) settings.Jump.Value = v end) yOff = yOff + 38
            _makeKeybind(panel, yOff, "Jump Keybind", settings.Jump.Bind, function(v) settings.Jump.Bind = v end) yOff = yOff + 40
            _makeToggle(panel, yOff, "Spider Jump", "spider_enabled", settings.Spider.Enabled, function(v) settings.Spider.Enabled = v end) yOff = yOff + 38
            _makeSlider(panel, yOff, "Spider Power", "spider_power", settings.Spider.Value, 30, 150, 1, function(v) settings.Spider.Value = v end) yOff = yOff + 38
            _makeKeybind(panel, yOff, "Spider Bind", settings.Spider.Bind, function(v) settings.Spider.Bind = v end) yOff = yOff + 46

            _makeText(panel, yOff, "━━━ ESP ━━━", 24) yOff = yOff + 30
            _makeToggle(panel, yOff, "ESP", "esp_enabled", settings.ESP.Enabled, function(v)
                settings.ESP.Enabled = v
                if not v then settings.ESP.Active = false settings.ESP.Box = false settings.ESP.Name = false else settings.ESP.Active = true end
            end) yOff = yOff + 38
            _makeToggle(panel, yOff, "ESP Boxes", "esp_box", settings.ESP.Box, function(v) settings.ESP.Box = v end) yOff = yOff + 38
            _makeToggle(panel, yOff, "ESP Names", "esp_name", settings.ESP.Name, function(v) settings.ESP.Name = v end) yOff = yOff + 46
            _makeColorPicker(panel, yOff, "ESP Color", settings.ESP.Color, function(color)
                settings.ESP.Color = color
            end) yOff = yOff + 44

            _makeText(panel, yOff, "━━━ Anti Stomp ━━━", 24) yOff = yOff + 30
            _makeToggle(panel, yOff, "Anti Stomp", "antistomp_enabled", settings.AntiStomp.Enabled, function(v)
                settings.AntiStomp.Enabled = v
            end) yOff = yOff + 38

        elseif tabName == "Whitelist" then
            _makeText(panel, yOff, "Click a player to cycle: None / Whitelist / Priority", 24) yOff = yOff + 30
            local tagColors = {
                None = Color3.fromRGB(160, 160, 170),
                Whitelist = Color3.fromRGB(90, 220, 130),
                Priority = Color3.fromRGB(255, 200, 90),
            }
            local function tgtTagName(v)
                local cur = state.PlayerTags[v.UserId]
                return cur == "whitelist" and "Whitelist" or cur == "priority" and "Priority" or "None"
            end
            local tgtSearch = Instance.new("TextBox")
            tgtSearch.Size = UDim2.new(1, -20, 0, 30)
            tgtSearch.Position = UDim2.new(0, 10, 0, yOff)
            tgtSearch.BackgroundColor3 = _inputColor()
            tgtSearch.BackgroundTransparency = 0.4
            tgtSearch.PlaceholderText = "Search players..."
            tgtSearch.PlaceholderColor3 = themes[state.Current].Text
            tgtSearch.Text = ""
            tgtSearch.TextColor3 = themes[state.Current].Text
            tgtSearch.TextSize = 13
            tgtSearch.Font = Enum.Font.Gotham
            tgtSearch.TextXAlignment = Enum.TextXAlignment.Left
            tgtSearch.ClearTextOnFocus = false
            tgtSearch.ZIndex = 5
            tgtSearch.Parent = panel
            Instance.new("UICorner", tgtSearch).CornerRadius = UDim.new(0, 6)
            table.insert(state.Elements, { type = "button", btn = tgtSearch })
            yOff = yOff + 38
            local tgtHolder = Instance.new("Frame")
            tgtHolder.Size = UDim2.new(1, 0, 0, math.max(#services.Players:GetPlayers() * 38, 1))
            tgtHolder.Position = UDim2.new(0, 0, 0, yOff)
            tgtHolder.BackgroundTransparency = 1
            tgtHolder.Parent = panel
            local function tgtRebuild()
                for _, ch in ipairs(tgtHolder:GetChildren()) do ch:Destroy() end
                local filter = string.lower(tgtSearch.Text)
                local list = {}
                for _, v in ipairs(services.Players:GetPlayers()) do
                    if v ~= LocalPlayer and (filter == "" or string.find(string.lower(v.Name), filter, 1, true) or string.find(string.lower(v.DisplayName), filter, 1, true)) then
                        table.insert(list, v)
                    end
                end
                table.sort(list, function(a, b) return a.Name:lower() < b.Name:lower() end)
                local ry = 0
                if #list == 0 then
                    local empty = Instance.new("TextLabel")
                    empty.Size = UDim2.new(1, -20, 0, 22)
                    empty.Position = UDim2.new(0, 10, 0, ry)
                    empty.BackgroundTransparency = 1
                    empty.Text = filter ~= "" and "No players match the search." or "No other players in the server."
                    empty.TextColor3 = themes[state.Current].Text
                    empty.TextSize = 12
                    empty.Font = Enum.Font.Gotham
                    empty.ZIndex = 5
                    empty.Parent = tgtHolder
                    ry = ry + 28
                end
                for _, v in ipairs(list) do
                    local tagName = tgtTagName(v)
                    local row = Instance.new("TextButton")
                    row.Size = UDim2.new(1, -20, 0, 32)
                    row.Position = UDim2.new(0, 10, 0, ry)
                    row.BackgroundColor3 = _inputColor()
                    row.BackgroundTransparency = 0.4
                    row.Text = ""
                    row.AutoButtonColor = true
                    row.ZIndex = 5
                    row.Parent = tgtHolder
                    Instance.new("UICorner", row).CornerRadius = UDim.new(0, 6)
                    local av = Instance.new("ImageLabel")
                    av.Size = UDim2.new(0, 26, 0, 26)
                    av.Position = UDim2.new(0, 3, 0.5, -13)
                    av.BackgroundTransparency = 1
                    av.Image = "rbxthumb://type=AvatarHeadShot&id=" .. tostring(v.UserId) .. "&w=48&h=48"
                    av.ZIndex = 6
                    av.Parent = row
                    local nm = Instance.new("TextLabel")
                    nm.Size = UDim2.new(0.6, -36, 1, 0)
                    nm.Position = UDim2.new(0, 32, 0, 0)
                    nm.BackgroundTransparency = 1
                    nm.Text = v.Name
                    nm.TextColor3 = themes[state.Current].Text
                    nm.TextSize = 13
                    nm.Font = Enum.Font.GothamBold
                    nm.TextXAlignment = Enum.TextXAlignment.Left
                    nm.TextTruncate = Enum.TextTruncate.AtEnd
                    nm.ZIndex = 6
                    nm.Parent = row
                    local st = Instance.new("TextLabel")
                    st.Size = UDim2.new(0.4, -8, 1, 0)
                    st.Position = UDim2.new(0.6, 0, 0, 0)
                    st.BackgroundTransparency = 1
                    st.Text = tagName
                    st.TextColor3 = tagColors[tagName]
                    st.TextSize = 12
                    st.Font = Enum.Font.Gotham
                    st.TextXAlignment = Enum.TextXAlignment.Right
                    st.ZIndex = 6
                    st.Parent = row
                    table.insert(state.Elements, { type = "button", btn = row })
                    row.MouseEnter:Connect(function() _playHover() end)
                    row.MouseButton1Click:Connect(function()
                        _playClick()
                        local c2 = state.PlayerTags[v.UserId]
                        if not c2 then
                            state.PlayerTags[v.UserId] = "whitelist"
                        elseif c2 == "whitelist" then
                            state.PlayerTags[v.UserId] = "priority"
                        else
                            state.PlayerTags[v.UserId] = nil
                        end
                        local now = tgtTagName(v)
                        st.Text = now
                        st.TextColor3 = tagColors[now]
                    end)
                    ry = ry + 38
                end
            end
            tgtRebuild()
            tgtSearch:GetPropertyChangedSignal("Text"):Connect(tgtRebuild)
            yOff = yOff + math.max(#services.Players:GetPlayers() * 38, 1) + 6
            _makeText(panel, yOff, "Whitelist: bullets avoid them, silent aim / camlock / hitbox / ESP skip them. Priority: always targeted first when several players overlap.", 50) yOff = yOff + 60

        elseif tabName == "Avatar" then
            _makeToggle(panel, yOff, "Headless", "avatar_headless", settings.Avatar.Headless, function(v)
                settings.Avatar.Headless = v
                if LocalPlayer.Character then
                    local head = LocalPlayer.Character:FindFirstChild("Head")
                    local face = LocalPlayer.Character:FindFirstChild("Face")
                    if head then head.Transparency = v and 1 or 0 end
                    if face then face.Transparency = v and 1 or 0 end
                end
            end) yOff = yOff + 40
            _makeToggle(panel, yOff, "Hide Accessories", "avatar_noacc", settings.Avatar.NoAccessories, function(v)
                settings.Avatar.NoAccessories = v
                if v and LocalPlayer.Character then
                    pcall(function()
                        for _, acc in ipairs(LocalPlayer.Character:GetChildren()) do
                            if acc:IsA("Accessory") then acc:Destroy() end
                        end
                    end)
                end
            end) yOff = yOff + 40
            _makeToggle(panel, yOff, "Korblox (Right Leg)", "avatar_korblox", settings.Avatar.Korblox, function(v) settings.Avatar.Korblox = v end) yOff = yOff + 40

        elseif tabName == "Skin Changer" then
            _makeToggle(panel, yOff, "Enable Skin Changer", "skin_enabled", true, function(v)
                if shared.Saved and shared.Saved.GunModifiers and shared.Saved.GunModifiers.SkinChanger then
                    shared.Saved.GunModifiers.SkinChanger.Enabled = v
                end
            end)
            yOff = yOff + 42

            _makeText(panel, yOff, "Pick a skin for each weapon. Changes apply live.", 32) yOff = yOff + 38

            local weaponOrder = {
                "[Knife]", "[Revolver]", "[Double-Barrel SG]", "[TacticalShotgun]",
                "[Shotgun]", "[Drum-Shotgun]", "[Deagle]", "[Flintlock]",
                "[Glock]", "[Silencer]", "[AR]", "[SilencerAR]",
                "[AK47]", "[SMG]", "[P90]", "[LMG]",
                "[DrumGun]", "[AUG]", "[Rifle]",
            }

            local moduleSkins = (type(shared.VavilonSkinModule) == "table" and shared.VavilonSkinModule) or {}

            local liveSkins = {}
            pcall(function()
                local sm = services.ReplicatedStorage:FindFirstChild("SkinModules")
                if sm then
                    local meshes = sm:FindFirstChild("Meshes")
                    if meshes then
                        for _, f in ipairs(meshes:GetChildren()) do
                            if f.Name ~= "Testing" and f.Name ~= "Crate Skins" then table.insert(liveSkins, f.Name) end
                        end
                    end
                    local knives = sm:FindFirstChild("Knives")
                    if knives then
                        for _, f in ipairs(knives:GetChildren()) do
                            table.insert(liveSkins, f.Name)
                        end
                    end
                end
            end)

            local function _getWeaponSkins(weaponKey, fallback)
                local cached = state.SkinLists[weaponKey]
                if cached then return cached end
                local merged, seen = {}, {}
                local function add(n)
                    if type(n) == "string" and n ~= "" then
                        local k = n:lower():gsub(" ", ""):gsub("_", "")
                        if not seen[k] then
                            seen[k] = true
                            table.insert(merged, n)
                        end
                    end
                end
                local entry = moduleSkins[weaponKey]
                if type(entry) ~= "table" then
                    entry = moduleSkins[weaponKey:gsub("%[", ""):gsub("%]", "")]
                end
                if type(entry) == "table" then
                    local names = {}
                    for n in pairs(entry) do
                        if type(n) == "string" then table.insert(names, n) end
                    end
                    table.sort(names)
                    for _, n in ipairs(names) do add(n) end
                end
                for _, n in ipairs(fallback) do add(n) end
                for _, n in ipairs(liveSkins) do add(n) end
                state.SkinLists[weaponKey] = merged
                return merged
            end

            for _, weaponKey in ipairs(weaponOrder) do
                local config = weaponConfigs[weaponKey]
                if config then
                    local skinsList = _getWeaponSkins(weaponKey, config.skins)
                    local row = Instance.new("Frame")
                    row.Size = UDim2.new(1, -20, 0, 34)
                    row.Position = UDim2.new(0, 10, 0, yOff)
                    row.BackgroundTransparency = 1
                    row.Parent = panel

                    local lbl = Instance.new("TextLabel")
                    lbl.Size = UDim2.new(0.35, 0, 1, 0)
                    lbl.BackgroundTransparency = 1
                    lbl.Text = config.name
                    lbl.TextColor3 = themes[state.Current].Text
                    lbl.TextSize = 13
                    lbl.Font = Enum.Font.GothamBold
                    lbl.TextXAlignment = Enum.TextXAlignment.Left
                    lbl.Parent = row

                    local currentSkin = (shared.Saved.GunModifiers.SkinChanger.Skins[weaponKey]) or "Default"
                    local mainBtn = Instance.new("TextButton")
                    mainBtn.Size = UDim2.new(0, 160, 0, 30)
                    mainBtn.Position = UDim2.new(1, -170, 0.5, -15)
                    mainBtn.BackgroundColor3 = _inputColor()
                    mainBtn.BackgroundTransparency = 0.4
                    mainBtn.Text = currentSkin
                    mainBtn.TextColor3 = themes[state.Current].Text
                    mainBtn.Font = Enum.Font.Gotham
                    mainBtn.TextSize = 12
                    mainBtn.ZIndex = 5
                    mainBtn.Parent = row
                    Instance.new("UICorner", mainBtn).CornerRadius = UDim.new(0, 6)

                    local scroll = Instance.new("ScrollingFrame")
                    scroll.Size = UDim2.new(0, 160, 0, math.min(#skinsList * 28, 220))
                    scroll.Position = UDim2.new(1, -170, 0, 34)
                    scroll.BackgroundColor3 = themes[state.Current].Panel
                    scroll.BackgroundTransparency = 0.1
                    scroll.BorderSizePixel = 0
                    scroll.Visible = false
                    scroll.ZIndex = 10
                    scroll.CanvasSize = UDim2.new(0, 0, 0, #skinsList * 28)
                    scroll.ScrollBarThickness = 2
                    scroll.ScrollBarImageColor3 = themes[state.Current].Accent
                    scroll.Parent = row
                    Instance.new("UICorner", scroll).CornerRadius = UDim.new(0, 6)

                    local element = { type = "dropdown", label = lbl, main = mainBtn, scroll = scroll, items = nil }
                    table.insert(state.Elements, element)

                    mainBtn.MouseButton1Click:Connect(function()
                        _playClick()
                        if not element.items then
                            local optionButtons = {}
                            for i, opt in ipairs(skinsList) do
                                local optBtn = Instance.new("TextButton")
                                optBtn.Size = UDim2.new(1, 0, 0, 26)
                                optBtn.Position = UDim2.new(0, 0, 0, (i - 1) * 28)
                                optBtn.BackgroundColor3 = themes[state.Current].Panel
                                optBtn.BackgroundTransparency = 0.2
                                optBtn.Text = "  " .. opt
                                optBtn.TextColor3 = themes[state.Current].Text
                                optBtn.TextSize = 12
                                optBtn.Font = Enum.Font.Gotham
                                optBtn.TextXAlignment = Enum.TextXAlignment.Left
                                optBtn.ZIndex = 11
                                optBtn.Parent = scroll
                                Instance.new("UICorner", optBtn).CornerRadius = UDim.new(0, 4)
                                table.insert(optionButtons, optBtn)
                                optBtn.MouseButton1Click:Connect(function()
                                    _playClick()
                                    mainBtn.Text = opt
                                    scroll.Visible = false
                                    shared.Saved.GunModifiers.SkinChanger.Skins[weaponKey] = opt
                                end)
                            end
                            element.items = optionButtons
                        end
                        scroll.Visible = not scroll.Visible
                        for _, other in pairs(state.SkinDropdowns) do
                            if other ~= scroll then other.Visible = false end
                        end
                    end)
                    state.SkinDropdowns[weaponKey] = scroll

                    yOff = yOff + 38
                end
            end

            yOff = yOff + 10
            local statusLbl = Instance.new("TextLabel")
            statusLbl.Size = UDim2.new(1, -20, 0, 30)
            statusLbl.Position = UDim2.new(0, 10, 0, yOff)
            statusLbl.BackgroundTransparency = 1
            if skinLoaderLoaded then
                statusLbl.Text = "✅ Skin loader loaded"
                statusLbl.TextColor3 = Color3.fromRGB(80, 255, 180)
            else
                statusLbl.Text = "⚠️ " .. tostring(_skinErr):sub(1, 150)
                statusLbl.TextColor3 = Color3.fromRGB(255, 200, 80)
            end
            statusLbl.TextWrapped = true
            statusLbl.TextSize = 12
            statusLbl.Font = Enum.Font.Gotham
            statusLbl.TextXAlignment = Enum.TextXAlignment.Center
            statusLbl.Parent = panel
            table.insert(state.Elements, { type = "text", label = statusLbl })
            yOff = yOff + 40

        elseif tabName == "FPS" then
            local fpsDisplay = Instance.new("TextLabel")
            fpsDisplay.Size = UDim2.new(1, 0, 0, 50)
            fpsDisplay.Position = UDim2.new(0, 0, 0, yOff)
            fpsDisplay.BackgroundTransparency = 1
            fpsDisplay.Text = "FPS: 60"
            fpsDisplay.TextColor3 = themes["Dark"].Accent
            fpsDisplay.TextSize = 36
            fpsDisplay.Font = Enum.Font.GothamBold
            fpsDisplay.Parent = panel
            settings.FPS.Display = fpsDisplay
            table.insert(state.Elements, { type = "text", label = fpsDisplay })
            yOff = yOff + 55

            _makeToggle(panel, yOff, "Show FPS", "fps_show", settings.FPS.Show, function(v)
                settings.FPS.Show = v
                if fpsDisplay then fpsDisplay.Visible = v end
            end) yOff = yOff + 38
            _makeToggle(panel, yOff, "Unlock FPS", "fps_unlock", settings.FPS.Unlock, function(v)
                settings.FPS.Unlock = v
                pcall(function() if setfpscap then setfpscap(v and settings.FPS.Cap or 60) end end)
            end) yOff = yOff + 38
            _makeSlider(panel, yOff, "FPS Cap", "fps_cap", settings.FPS.Cap, 1, 1000, 1, function(v)
                settings.FPS.Cap = v
                if settings.FPS.Unlock then pcall(function() if setfpscap then setfpscap(v) end end) end
            end) yOff = yOff + 50

        elseif tabName == "Theme" then
            local title = Instance.new("TextLabel")
            title.Size = UDim2.new(1, 0, 0, 35)
            title.BackgroundTransparency = 1
            title.Text = "Choose a background"
            title.TextColor3 = themes["Dark"].Text
            title.Font = Enum.Font.GothamBold
            title.TextSize = 15
            title.TextXAlignment = Enum.TextXAlignment.Left
            title.Parent = panel
            table.insert(state.Elements, { type = "text", label = title })
            yOff = yOff + 40

            local grid = Instance.new("Frame")
            grid.Size = UDim2.new(1, -10, 0, 140)
            grid.Position = UDim2.new(0, 5, 0, yOff)
            grid.BackgroundTransparency = 1
            grid.Parent = panel

            local gridL = Instance.new("UIGridLayout")
            gridL.CellSize = UDim2.new(0.31, 0, 0, 42)
            gridL.CellPadding = UDim2.new(0.02, 0, 0, 8)
            gridL.HorizontalAlignment = Enum.HorizontalAlignment.Center
            gridL.VerticalAlignment = Enum.VerticalAlignment.Top
            gridL.Parent = grid

            local bgNames = { "None", "Galaxy", "Nebula", "Aurora", "Sunset", "Samurai", "Candy" }
            for _, n in ipairs(bgNames) do
                local preset = _BG_PRESETS[n]
                local tBtn = Instance.new("TextButton")
                tBtn.BackgroundColor3 = preset and preset.colors[2] or Color3.fromRGB(40, 40, 48)
                tBtn.BorderSizePixel = 0
                tBtn.Text = n
                tBtn.TextColor3 = Color3.fromRGB(235, 235, 240)
                tBtn.Font = Enum.Font.Gotham
                tBtn.TextSize = 11
                tBtn.Parent = grid
                Instance.new("UICorner", tBtn).CornerRadius = UDim.new(0, 8)
                tBtn.MouseButton1Click:Connect(function()
                    _playClick()
                    settings.Background.Preset = n
                    _applyBackground(n, settings.Background.Custom)
                end)
            end
            yOff = yOff + 150

            _makeText(panel, yOff, "━━━ Custom Pictures ━━━", 24) yOff = yOff + 30
            pcall(function()
                if makefolder and isfolder and not isfolder("vavilon_bg") then makefolder("vavilon_bg") end
            end)
            local bgFiles = {}
            pcall(function()
                if listfiles and isfolder and isfolder("vavilon_bg") then
                    for _, f in ipairs(listfiles("vavilon_bg")) do
                        local ext = tostring(f):lower():match("%.(%w+)$")
                        if ext == "png" or ext == "jpg" or ext == "jpeg" or ext == "webp" or ext == "gif" then table.insert(bgFiles, f) end
                    end
                end
            end)
            if #bgFiles == 0 then
                _makeText(panel, yOff, "Put .png/.jpg pictures into the vavilon_bg folder (executor workspace folder), then reopen this tab.", 40) yOff = yOff + 46
            elseif not getcustomasset then
                _makeText(panel, yOff, "Your executor has no getcustomasset - custom pictures unavailable.", 22) yOff = yOff + 26
            else
                for _, f in ipairs(bgFiles) do
                    local fname = tostring(f):match("[^/\\]+$") or tostring(f)
                    _makeButton(panel, yOff, fname, function()
                        settings.Background.Preset = "Custom"
                        settings.Background.Custom = f
                        _applyBackground("Custom", f)
                    end)
                    yOff = yOff + 38
                end
            end

        elseif tabName == "Configs" then
            _makeText(panel, yOff, "Config name (empty = default)", 24) yOff = yOff + 28
            local _cfgBox = Instance.new("TextBox")
            _cfgBox.Size = UDim2.new(1, -20, 0, 32)
            _cfgBox.Position = UDim2.new(0, 10, 0, yOff)
            _cfgBox.BackgroundColor3 = _inputColor()
            _cfgBox.BackgroundTransparency = 0.35
            _cfgBox.BorderSizePixel = 0
            _cfgBox.PlaceholderText = "my config"
            _cfgBox.PlaceholderColor3 = themes[state.Current].Text
            _cfgBox.Text = state.LastConfig or ""
            _cfgBox.TextColor3 = themes[state.Current].Text
            _cfgBox.Font = Enum.Font.Gotham
            _cfgBox.TextSize = 13
            _cfgBox.ClearTextOnFocus = false
            _cfgBox.TextXAlignment = Enum.TextXAlignment.Left
            _cfgBox.Parent = panel
            Instance.new("UICorner", _cfgBox).CornerRadius = UDim.new(0, 6)
            local _cfgPad = Instance.new("UIPadding")
            _cfgPad.PaddingLeft = UDim.new(0, 8)
            _cfgPad.Parent = _cfgBox
            table.insert(state.Elements, { type = "textbox", label = _cfgBox, box = _cfgBox })
            yOff = yOff + 40

            _makeButton(panel, yOff, "Save Config", function()
                _saveConfig(_cfgBox.Text)
                state.LastConfig = _cfgBox.Text
                _showPageFn("Configs")
            end) yOff = yOff + 40
            _makeButton(panel, yOff, "Load Config", function() _loadConfig(_cfgBox.Text) end) yOff = yOff + 40
            _makeButton(panel, yOff, "Delete Config", function()
                _deleteConfig(_cfgBox.Text)
                _showPageFn("Configs")
            end) yOff = yOff + 46

            _makeText(panel, yOff, "Saved configs (click to select):", 22) yOff = yOff + 26
            local saved = _listSavedConfigs()
            if #saved == 0 then
                _makeText(panel, yOff, "No saved configs yet.", 22) yOff = yOff + 26
            else
                for _, nm in ipairs(saved) do
                    _makeButton(panel, yOff, nm, function()
                        state.LastConfig = nm
                        _cfgBox.Text = nm
                    end)
                    yOff = yOff + 38
                end
            end
            yOff = yOff + 6

            _makeButton(panel, yOff, "Reset Default Config", function()
                _resetToDefaults()
            end) yOff = yOff + 46
            _makeText(panel, yOff, "Default config auto-loads on startup. Named configs are separate files.", 40) yOff = yOff + 50
        elseif tabName == "Settings" then
            _makeKeybind(panel, yOff, "Menu Toggle", settings.MenuKey, function(v) settings.MenuKey = v _hint.Text = v .. " to toggle" end) yOff = yOff + 54

            local kill = Instance.new("TextButton")
            kill.Name = "_kill"
            kill.Size = UDim2.new(0.6, 0, 0, 48)
            kill.Position = UDim2.new(0.2, 0, 0, yOff)
            kill.BackgroundColor3 = themes["Dark"].Accent
            kill.BackgroundTransparency = 0.15
            kill.Text = "Eject"
            kill.TextColor3 = Color3.fromRGB(18, 18, 22)
            kill.Font = Enum.Font.GothamBold
            kill.TextSize = 18
            kill.Parent = panel
            Instance.new("UICorner", kill).CornerRadius = UDim.new(0, 12)
            state.KillBtn = kill

            kill.MouseButton1Click:Connect(function()
                _playClick()
                _killAll()
            end)
            yOff = yOff + 70
        end

        panel.CanvasSize = UDim2.new(0, 0, 0, yOff + 20)
    return panel
end

_applyTheme = function(name)
    local t = themes[name]
    if not t then return end
    local oldT = themes[state.Current]
    state.Current = name
    if oldT then _replaceThemeColors(ScreenGui, oldT, t) end
    _main.BackgroundColor3 = t.Main
    _sidebar.BackgroundColor3 = t.Sidebar
    _sidebarLine.BackgroundColor3 = t.Outline
    _brandTag.TextColor3 = t.Text
    _content.BackgroundColor3 = t.Content
    _title.TextColor3 = t.Text
    _footerName.TextColor3 = t.Text
    for tabName, btn in pairs(state.Buttons) do
        local selected = state.Pages[tabName] and state.Pages[tabName].Visible
        btn.BackgroundColor3 = selected and t.Accent or t.AccentLight
        btn.TextColor3 = selected and t.Main or t.Text
        local lbl = btn:FindFirstChild("_lbl")
        if lbl then lbl.TextColor3 = selected and t.Main or t.Text end
        local icon = btn:FindFirstChildOfClass("ImageLabel")
        if icon then icon.ImageColor3 = selected and t.Main or t.Text end
    end
    for _, page in pairs(state.Pages) do
        local panel = page:FindFirstChild("_panel")
        if panel then
            panel.BackgroundColor3 = t.Panel
            if panel:IsA("ScrollingFrame") then panel.ScrollBarImageColor3 = t.Accent end
        end
        local title = page:FindFirstChild("_pageTitle")
        if title then title.TextColor3 = t.Accent end
    end
    for tn, btn in pairs(state.ThemeButtons) do
        local stroke = btn:FindFirstChild("_selected")
        if stroke then stroke.Enabled = (tn == state.Current) end
    end
    _updateUITheme()
end

local function _showPage(name)
    _closeModePopup()
    for n, page in pairs(state.Pages) do
        if n ~= name then page.Visible = false page.Position = UDim2.new(0, 0, 0, 0) end
    end
    state.CurrentTab = name
    local newPage = state.Pages[name]
    if newPage then
        local oldPanel = newPage:FindFirstChild("_panel")
        if oldPanel then oldPanel:Destroy() end
        for i2 = #state.Elements, 1, -1 do
            local e2 = state.Elements[i2]
            local lbl2 = e2 and e2.label
            if lbl2 and (not lbl2.Parent or not lbl2:IsDescendantOf(_pageHolder)) then table.remove(state.Elements, i2) end
        end
        _buildPageContent(newPage, name)
        newPage.Position = UDim2.new(0, 8, 0, 0)
        newPage.Visible = true
        services.TweenService:Create(newPage, TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = UDim2.new(0, 0, 0, 0) }):Play()
    end
    for n, btn in pairs(state.Buttons) do
        local sel = (n == name)
        services.TweenService:Create(btn, TweenInfo.new(0.2), {
            BackgroundColor3 = sel and themes[state.Current].Accent or themes[state.Current].AccentLight
        }):Play()
        btn.TextColor3 = sel and themes[state.Current].Main or themes[state.Current].Text
        local icon = btn:FindFirstChildOfClass("ImageLabel")
        if icon then icon.ImageColor3 = sel and themes[state.Current].Main or themes[state.Current].Text end
    end
end

_configFile = "vavilon_config.json"

_applySky = function(name, customId)
    pcall(function()
        if _customSky then _customSky:Destroy() _customSky = nil end
        if name == "Default" or not name then
            if _skyStash then
                for _, atm in ipairs(_skyStash) do
                    pcall(function() atm.Parent = services.Lighting end)
                end
                _skyStash = nil
            end
            return
        end
        if not _skyStash then
            _skyStash = {}
            for _, atm in ipairs(services.Lighting:GetChildren()) do
                if atm:IsA("Atmosphere") then
                    atm.Parent = nil
                    table.insert(_skyStash, atm)
                end
            end
        end
        local sets = {
            ["Setting Sun"] = { 626460377, 626460216, 626460513, 626473032, 626458639, 626460625 },
            ["Fade Blue"] = { 153695414, 153695352, 153695452, 153695320, 153695383, 153695471 },
            ["Classic Blue"] = { 92464172, 92464250, 92464217, 92464234, 92464189, 92464157 },
            ["Pink Dusk"] = { 144933338, 144931530, 144933262, 144933244, 144933299, 144931564 },
            ["Galaxy"] = { 158838449, 158838449, 158838449, 158838449, 158838449, 158838449 },
            ["Deep Space"] = { 16174672628, 16174672628, 16174672628, 16174672628, 16174672628, 16174672628 },
        }
        local spaces = { ["Galaxy"] = true, ["Deep Space"] = true }
        local ids
        if name == "Custom" then
            local num = tostring(customId or ""):match("%d+")
            if not num or num == "" then return end
            ids = { num, num, num, num, num, num }
        else
            ids = sets[name]
            if not ids then return end
        end
        local sky = Instance.new("Sky")
        local faces = { "SkyboxBk", "SkyboxDn", "SkyboxFt", "SkyboxLf", "SkyboxRt", "SkyboxUp" }
        for i, f in ipairs(faces) do
            sky[f] = "rbxassetid://" .. ids[i]
        end
        if spaces[name] then
            sky.StarCount = 0
            sky.SunAngularSize = 0
            sky.MoonAngularSize = 0
            sky.SunTextureId = ""
            sky.MoonTextureId = ""
        end
        sky.Parent = services.Lighting
        _customSky = sky
    end)
end

table.insert(state.Connections, services.Lighting.ChildAdded:Connect(function(ch)
    if _customSky and ch:IsA("Atmosphere") then
        task.defer(function()
            if _customSky and ch.Parent == services.Lighting then
                ch.Parent = nil
                if _skyStash then table.insert(_skyStash, ch) end
            end
        end)
    end
end))

_applyBackground = function(name, customPath)
    pcall(function()
        if _bgGradTween then
            pcall(function() _bgGradTween:Cancel() end)
            _bgGradTween = nil
        end
        if _bgImage then _bgImage.Visible = false end
        if _bgFrame then _bgFrame.Visible = false end
        _sidebar.BackgroundTransparency = 0
        _content.BackgroundTransparency = 0
        if not name or name == "None" then return end
        if name == "Custom" then
            if not (getcustomasset and customPath and customPath ~= "") then return end
            local ok, content = pcall(getcustomasset, customPath)
            if ok and type(content) == "string" and content ~= "" then
                _bgImage.Image = content
                _bgImage.Visible = true
                _sidebar.BackgroundTransparency = 0.35
                _content.BackgroundTransparency = 0.35
            end
            return
        end
        local preset = _BG_PRESETS[name]
        if not preset then return end
        _bgFrame.Visible = true
        local grad = _bgFrame:FindFirstChildOfClass("UIGradient")
        if grad then
            local keys = {}
            local n = #preset.colors
            for i, c in ipairs(preset.colors) do
                table.insert(keys, ColorSequenceKeypoint.new((i - 1) / math.max(n - 1, 1), c))
            end
            grad.Color = ColorSequence.new(keys)
            if preset.spin then
                _bgGradTween = services.TweenService:Create(grad, TweenInfo.new(26, Enum.EasingStyle.Linear, Enum.EasingDirection.Out, -1, false, 0), { Rotation = 360 })
                _bgGradTween:Play()
            else
                grad.Rotation = 90
            end
        end
        _sidebar.BackgroundTransparency = 0.35
        _content.BackgroundTransparency = 0.35
    end)
end

_getConfigPath = function(name)
    if name and name ~= "" then
        local safe = name:lower():gsub("[^%w%-_]", "")
        if safe ~= "" then return "vavilon_config_" .. safe .. ".json", safe end
    end
    return _configFile, nil
end

_listSavedConfigs = function()
    local res = {}
    if listfiles then
        local lok, files = pcall(listfiles, "")
        if lok and type(files) == "table" then
            for _, f in ipairs(files) do
                local nm = tostring(f):match("vavilon%_config%_([^/\\]+)%.json$")
                if nm then table.insert(res, nm) end
            end
        end
    end
    table.sort(res)
    return res
end

_deleteConfig = function(name)
    local path, safe = _getConfigPath(name)
    pcall(function()
        if delfile and isfile and isfile(path) then delfile(path) end
    end)
    if _hint and _hint.Parent then
        _hint.Text = "Deleted: " .. (safe or "default")
        task.delay(2, function() if _hint and _hint.Parent then _hint.Text = settings.MenuKey .. " to toggle" end end)
    end
end

_saveConfig = function(name)
    local _cfgPath = _getConfigPath(name)
    local _cfgOk, _cfgErr = pcall(function()
        local function col(c) return { R = math.round(c.R * 255), G = math.round(c.G * 255), B = math.round(c.B * 255) } end
        local targetTags = {}
        for uid, tg in pairs(state.PlayerTags) do targetTags[tostring(uid)] = tg end
        local data = {
            Theme = state.Current,
            MenuKey = settings.MenuKey,
            UIScale = settings.UIScale,
            Silent = { Enabled = settings.Silent.Enabled, FOV = settings.Silent.FOV, Spread = settings.Silent.Spread, Exclude = settings.Silent.Exclude, Wall = settings.Silent.Wall, Knock = settings.Silent.Knock, AimPart = settings.Silent.AimPart, ShowCircle = settings.Silent.ShowCircle, Mode = settings.Silent.Mode, Bind = settings.Silent.Bind, Prediction = settings.Silent.Prediction, AutoPrediction = settings.Silent.AutoPrediction },
            Camlock = {
                Enabled = settings.Camlock.Enabled, ToggleKey = settings.Camlock.ToggleKey, Mode = settings.Camlock.Mode, AutoToggle = settings.Camlock.AutoToggle,
                HitPart = settings.Camlock.HitPart, EasingStyle = settings.Camlock.EasingStyle, EasingDirection = settings.Camlock.EasingDirection,
                FOVRadius = settings.Camlock.FOVRadius, ClosestPointMode = settings.Camlock.ClosestPointMode, ClosestPointScale = settings.Camlock.ClosestPointScale,
                Smooth = settings.Camlock.Smooth, PullStrengthEnabled = settings.Camlock.PullStrengthEnabled,
                PullStrengthBase = settings.Camlock.PullStrengthBase, PullStrengthMove = settings.Camlock.PullStrengthMove,
                PredictionEnabled = settings.Camlock.PredictionEnabled, PredictionX = settings.Camlock.PredictionX, PredictionY = settings.Camlock.PredictionY,
                PredictionZ = settings.Camlock.PredictionZ, MaxDistance = settings.Camlock.MaxDistance,
                Conditions = { ForceField = settings.Camlock.Conditions.ForceField, Visible = settings.Camlock.Conditions.Visible, Carried = settings.Camlock.Conditions.Carried, Knocked = settings.Camlock.Conditions.Knocked, SelfKnocked = settings.Camlock.Conditions.SelfKnocked },
            },
            Fire = { Enabled = settings.Fire.Enabled, Delay = settings.Fire.Delay },
            Protect = { Enabled = settings.Protect.Enabled, Distance = settings.Protect.Distance, Camlock = settings.Protect.Camlock, Shoot = settings.Protect.Shoot },
            Avatar = { Headless = settings.Avatar.Headless, Korblox = settings.Avatar.Korblox, NoAccessories = settings.Avatar.NoAccessories },
            AntiStomp = { Enabled = settings.AntiStomp.Enabled },
            Sky = { Preset = settings.Sky.Preset, Custom = settings.Sky.Custom },
            Background = { Preset = settings.Background.Preset, Custom = settings.Background.Custom },
            TargetTags = targetTags,
            ESP = { Enabled = settings.ESP.Enabled, Bind = settings.ESP.Bind, Box = settings.ESP.Box, Name = settings.ESP.Name, Color = col(settings.ESP.Color) },
            Speed = { Enabled = settings.Speed.Enabled, Value = settings.Speed.Value, Bind = settings.Speed.Bind },
            Jump = { Enabled = settings.Jump.Enabled, Value = settings.Jump.Value, Bind = settings.Jump.Bind },
            Spider = { Enabled = settings.Spider.Enabled, Value = settings.Spider.Value, Bind = settings.Spider.Bind },
            Hitbox = { Enabled = settings.Hitbox.Enabled, HeadSize = settings.Hitbox.HeadSize, Transparency = settings.Hitbox.Transparency, Color = col(settings.Hitbox.Color) },
            Fog = { Color = col(settings.Fog.Color), Intensity = settings.Fog.Intensity, Contrast = settings.Fog.Contrast },
            FPS = { Unlock = settings.FPS.Unlock, Cap = settings.FPS.Cap },
            Skins = (shared.Saved and shared.Saved.GunModifiers and shared.Saved.GunModifiers.SkinChanger and shared.Saved.GunModifiers.SkinChanger.Skins) or {},
        }
        if writefile then writefile(_cfgPath, services.HttpService:JSONEncode(data)) end
    end)
    if _hint and _hint.Parent then
        if _cfgOk then _hint.Text = "Saved: " .. (name and name ~= "" and name or "default")
        else _hint.Text = "Save error: " .. tostring(_cfgErr) end
        task.delay(2, function() if _hint and _hint.Parent then _hint.Text = settings.MenuKey .. " to toggle" end end)
    end
end

_loadConfig = function(name)
    local _cfgPath = _getConfigPath(name)
    local _cfgOk, _cfgErr = pcall(function()
        if not isfile or not readfile then return end
        if not isfile(_cfgPath) then return end
        local data = services.HttpService:JSONDecode(readfile(_cfgPath))
        if type(data) ~= "table" then return end
        local function col2(c, def)
            if type(c) ~= "table" then return def end
            return Color3.fromRGB(c.R or 0, c.G or 0, c.B or 0)
        end
        if type(data.MenuKey) == "string" then
            settings.MenuKey = data.MenuKey
            if _hint and _hint.Parent then _hint.Text = data.MenuKey .. " to toggle" end
        end
        if type(data.UIScale) == "number" then
            settings.UIScale = math.clamp(data.UIScale, 0.7, 2)
            _uiScale.Scale = settings.UIScale
        end
        if type(data.Silent) == "table" then
            if data.Silent.Enabled ~= nil then settings.Silent.Enabled = data.Silent.Enabled end
            if type(data.Silent.FOV) == "number" then settings.Silent.FOV = data.Silent.FOV end
            if type(data.Silent.Spread) == "number" then settings.Silent.Spread = data.Silent.Spread end
            if data.Silent.Exclude ~= nil then settings.Silent.Exclude = data.Silent.Exclude end
            if data.Silent.Wall ~= nil then settings.Silent.Wall = data.Silent.Wall end
            if data.Silent.Knock ~= nil then settings.Silent.Knock = data.Silent.Knock end
            if type(data.Silent.AimPart) == "string" then settings.Silent.AimPart = data.Silent.AimPart end
            if data.Silent.ShowCircle ~= nil then settings.Silent.ShowCircle = data.Silent.ShowCircle end
            if type(data.Silent.Mode) == "string" then settings.Silent.Mode = data.Silent.Mode end
            if type(data.Silent.Bind) == "string" then settings.Silent.Bind = data.Silent.Bind end
            if type(data.Silent.Prediction) == "number" then settings.Silent.Prediction = data.Silent.Prediction end
            if data.Silent.AutoPrediction ~= nil then settings.Silent.AutoPrediction = data.Silent.AutoPrediction end
        end
        if type(data.Camlock) == "table" then
            local c = data.Camlock
            if c.Enabled ~= nil then settings.Camlock.Enabled = c.Enabled end
            if type(c.ToggleKey) == "string" then settings.Camlock.ToggleKey = c.ToggleKey end
            if type(c.Mode) == "string" then settings.Camlock.Mode = c.Mode end
            if c.AutoToggle ~= nil then settings.Camlock.AutoToggle = c.AutoToggle end
            if type(c.HitPart) == "string" then settings.Camlock.HitPart = c.HitPart end
            if type(c.EasingStyle) == "string" then settings.Camlock.EasingStyle = c.EasingStyle end
            if type(c.EasingDirection) == "string" then settings.Camlock.EasingDirection = c.EasingDirection end
            if type(c.FOVRadius) == "number" then settings.Camlock.FOVRadius = c.FOVRadius end
            if type(c.ClosestPointMode) == "string" then settings.Camlock.ClosestPointMode = c.ClosestPointMode end
            if type(c.ClosestPointScale) == "number" then settings.Camlock.ClosestPointScale = c.ClosestPointScale end
            if type(c.Smooth) == "number" then settings.Camlock.Smooth = c.Smooth end
            if c.PullStrengthEnabled ~= nil then settings.Camlock.PullStrengthEnabled = c.PullStrengthEnabled end
            if type(c.PullStrengthBase) == "number" then settings.Camlock.PullStrengthBase = c.PullStrengthBase end
            if type(c.PullStrengthMove) == "number" then settings.Camlock.PullStrengthMove = c.PullStrengthMove end
            if c.PredictionEnabled ~= nil then settings.Camlock.PredictionEnabled = c.PredictionEnabled end
            if type(c.PredictionX) == "number" then settings.Camlock.PredictionX = c.PredictionX end
            if type(c.PredictionY) == "number" then settings.Camlock.PredictionY = c.PredictionY end
            if type(c.PredictionZ) == "number" then settings.Camlock.PredictionZ = c.PredictionZ end
            if type(c.MaxDistance) == "number" then settings.Camlock.MaxDistance = c.MaxDistance end
            if type(c.Conditions) == "table" then
                for k, v in pairs(c.Conditions) do settings.Camlock.Conditions[k] = v end
            end
        end
        if type(data.Fire) == "table" then
            if data.Fire.Enabled ~= nil then settings.Fire.Enabled = data.Fire.Enabled end
            if type(data.Fire.Delay) == "number" then settings.Fire.Delay = math.clamp(data.Fire.Delay, 0.05, 2) end
        end
        if type(data.Protect) == "table" then
            if data.Protect.Enabled ~= nil then settings.Protect.Enabled = data.Protect.Enabled end
            if type(data.Protect.Distance) == "number" then settings.Protect.Distance = data.Protect.Distance end
            if data.Protect.Camlock ~= nil then settings.Protect.Camlock = data.Protect.Camlock end
            if data.Protect.Shoot ~= nil then settings.Protect.Shoot = data.Protect.Shoot end
        end
        if type(data.Avatar) == "table" then
            if data.Avatar.Headless ~= nil then settings.Avatar.Headless = data.Avatar.Headless end
            if data.Avatar.Korblox ~= nil then settings.Avatar.Korblox = data.Avatar.Korblox end
            if data.Avatar.NoAccessories ~= nil then settings.Avatar.NoAccessories = data.Avatar.NoAccessories end
            if LocalPlayer.Character then
                pcall(function()
                    local head = LocalPlayer.Character:FindFirstChild("Head")
                    local face = LocalPlayer.Character:FindFirstChild("Face")
                    if head then head.Transparency = settings.Avatar.Headless and 1 or 0 end
                    if face then face.Transparency = settings.Avatar.Headless and 1 or 0 end
                    if settings.Avatar.NoAccessories then
                        for _, acc in ipairs(LocalPlayer.Character:GetChildren()) do
                            if acc:IsA("Accessory") then acc:Destroy() end
                        end
                    end
                end)
            end
        end
        if type(data.AntiStomp) == "table" then
            if data.AntiStomp.Enabled ~= nil then settings.AntiStomp.Enabled = data.AntiStomp.Enabled end
        end
        if type(data.Sky) == "table" then
            if type(data.Sky.Preset) == "string" then settings.Sky.Preset = data.Sky.Preset end
            if type(data.Sky.Custom) == "string" then settings.Sky.Custom = data.Sky.Custom end
            _applySky(settings.Sky.Preset, settings.Sky.Custom)
        end
        if type(data.Background) == "table" then
            if type(data.Background.Preset) == "string" then settings.Background.Preset = data.Background.Preset end
            if type(data.Background.Custom) == "string" then settings.Background.Custom = data.Background.Custom end
            pcall(function() _applyBackground(settings.Background.Preset, settings.Background.Custom) end)
        end
        if type(data.TargetTags) == "table" then
            for k, tg in pairs(data.TargetTags) do
                local uid = tonumber(k)
                if uid and (tg == "whitelist" or tg == "priority") then state.PlayerTags[uid] = tg end
            end
        end
        if type(data.ESP) == "table" then
            if data.ESP.Enabled ~= nil then settings.ESP.Enabled = data.ESP.Enabled settings.ESP.Active = data.ESP.Enabled end
            if type(data.ESP.Bind) == "string" then settings.ESP.Bind = data.ESP.Bind end
            if data.ESP.Box ~= nil then settings.ESP.Box = data.ESP.Box end
            if data.ESP.Name ~= nil then settings.ESP.Name = data.ESP.Name end
            settings.ESP.Color = col2(data.ESP.Color, settings.ESP.Color)
        end
        if type(data.Speed) == "table" then
            if data.Speed.Enabled ~= nil then settings.Speed.Enabled = data.Speed.Enabled end
            if type(data.Speed.Value) == "number" then settings.Speed.Value = data.Speed.Value end
            if type(data.Speed.Bind) == "string" then settings.Speed.Bind = data.Speed.Bind end
        end
        if type(data.Jump) == "table" then
            if data.Jump.Enabled ~= nil then settings.Jump.Enabled = data.Jump.Enabled end
            if type(data.Jump.Value) == "number" then settings.Jump.Value = data.Jump.Value end
            if type(data.Jump.Bind) == "string" then settings.Jump.Bind = data.Jump.Bind end
        end
        if type(data.Spider) == "table" then
            if data.Spider.Enabled ~= nil then settings.Spider.Enabled = data.Spider.Enabled end
            if type(data.Spider.Value) == "number" then settings.Spider.Value = data.Spider.Value end
            if type(data.Spider.Bind) == "string" then settings.Spider.Bind = data.Spider.Bind end
        end
        if type(data.Hitbox) == "table" then
            if data.Hitbox.Enabled ~= nil then settings.Hitbox.Enabled = data.Hitbox.Enabled end
            if type(data.Hitbox.HeadSize) == "number" then settings.Hitbox.HeadSize = data.Hitbox.HeadSize end
            if type(data.Hitbox.Transparency) == "number" then settings.Hitbox.Transparency = data.Hitbox.Transparency end
            settings.Hitbox.Color = col2(data.Hitbox.Color, settings.Hitbox.Color)
        end
        if type(data.Fog) == "table" then
            settings.Fog.Color = col2(data.Fog.Color, settings.Fog.Color)
            if type(data.Fog.Intensity) == "number" then settings.Fog.Intensity = data.Fog.Intensity end
            if type(data.Fog.Contrast) == "number" then settings.Fog.Contrast = data.Fog.Contrast end
            services.Lighting.FogColor = settings.Fog.Color
            services.Lighting.FogEnd = settings.Fog.Intensity
            services.Lighting.FogStart = 0
            if services.Lighting:FindFirstChild("Atmosphere") then services.Lighting.Atmosphere.FogColor = settings.Fog.Color end
            _applyContrast(settings.Fog.Contrast)
        end
        if type(data.FPS) == "table" then
            if data.FPS.Unlock ~= nil then settings.FPS.Unlock = data.FPS.Unlock end
            if type(data.FPS.Cap) == "number" then settings.FPS.Cap = data.FPS.Cap end
            pcall(function() if setfpscap then setfpscap(settings.FPS.Unlock and settings.FPS.Cap or 60) end end)
        end
        if type(data.Skins) == "table" and shared.Saved and shared.Saved.GunModifiers and shared.Saved.GunModifiers.SkinChanger then
            for k, v in pairs(data.Skins) do
                if type(v) == "string" then shared.Saved.GunModifiers.SkinChanger.Skins[k] = v end
            end
        end
        if type(data.Theme) == "string" and themes[data.Theme] then _applyTheme(data.Theme) end
        if state.CurrentTab then _showPage(state.CurrentTab) end
    end)
    if _hint and _hint.Parent then
        if _cfgOk then _hint.Text = "Loaded: " .. (name and name ~= "" and name or "default")
        else _hint.Text = "Load error: " .. tostring(_cfgErr) end
        task.delay(2, function() if _hint and _hint.Parent then _hint.Text = settings.MenuKey .. " to toggle" end end)
    end
end

_resetToDefaults = function()
    local d = _defaultSettings()
    for k, v in pairs(d) do
        if type(v) == "table" then
            if type(settings[k]) ~= "table" then settings[k] = {} end
            for k2, v2 in pairs(v) do settings[k][k2] = v2 end
        else
            settings[k] = v
        end
    end
    for k in pairs(settings) do
        if d[k] == nil then settings[k] = nil end
    end
    state.PlayerTags = {}
    state.LastConfig = ""
    _deleteConfig("")
    local lighting = services.Lighting
    lighting.FogColor = DAHOOD_DEFAULT_FOG.FogColor
    lighting.FogStart = DAHOOD_DEFAULT_FOG.FogStart
    lighting.FogEnd = DAHOOD_DEFAULT_FOG.FogEnd
    lighting.Brightness = 2
    lighting.Ambient = Color3.fromRGB(70, 70, 70)
    lighting.OutdoorAmbient = Color3.fromRGB(128, 128, 128)
    lighting.ColorShift_Top = Color3.fromRGB(0, 0, 0)
    _applyContrast(0)
    _protectTarget = nil
    if LocalPlayer.Character then
        pcall(function()
            local head = LocalPlayer.Character:FindFirstChild("Head")
            local face = LocalPlayer.Character:FindFirstChild("Face")
            if head then head.Transparency = 0 end
            if face then face.Transparency = 0 end
        end)
    end
    _applySky(settings.Sky.Preset, settings.Sky.Custom)
    pcall(function() _applyBackground(settings.Background.Preset, settings.Background.Custom) end)
    _applyTheme("Dark")
    pcall(function() if setfpscap then setfpscap(settings.FPS.Cap) end end)
    if _updateFovCircle then _updateFovCircle() end
    if state.CurrentTab then _showPage(state.CurrentTab) end
    if _hint and _hint.Parent then
        _hint.Text = "Settings reset to defaults"
        task.delay(2, function() if _hint and _hint.Parent then _hint.Text = settings.MenuKey .. " to toggle" end end)
    end
end

table.insert(state.Connections, services.Players.PlayerRemoving:Connect(function(plr)
    if _Camlock.Target == plr then _camDisable() end
end))

local _tabList = {
    "Combat", "Atmosphere", "Misc", "Whitelist",
    "Avatar", "Skin Changer", "FPS",
    "Theme", "Settings", "Configs"
}

local _tabIcons = {
    Combat = "rbxassetid://10734975692",
    Atmosphere = "rbxassetid://10709805477",
    Misc = "rbxassetid://10723424838",
    Whitelist = "rbxassetid://10734920149",
    Avatar = "rbxassetid://10734920149",
    ["Skin Changer"] = "rbxassetid://10734975486",
    FPS = "rbxassetid://10723395708",
    Theme = "rbxassetid://10734910430",
    Settings = "rbxassetid://10734950309",
    Configs = "rbxassetid://10734941499",
}

task.spawn(function()
    local _preloadIcons = {}
    for _, v in pairs(_tabIcons) do table.insert(_preloadIcons, v) end
    pcall(function() services.ContentProvider:PreloadAsync(_preloadIcons) end)
end)

local _tabDescriptions = {
    Combat = "Silent aim, camlock and hitbox",
    Atmosphere = "Fog, custom sky, contrast and time",
    Misc = "Speed, jump, spider, ESP, anti stomp",
    Whitelist = "Whitelist and priority players",
    Avatar = "Headless and Korblox leg",
    ["Skin Changer"] = "Skins apply live to held weapons",
    FPS = "FPS counter and unlock",
    Theme = "Accent color for the interface",
    Settings = "Menu keybind",
    Configs = "Save and load your setup",
}

_showPageFn = _showPage

for _, tabName in ipairs(_tabList) do
    local btn = Instance.new("TextButton")
    btn.Name = tabName .. "_btn"
    btn.Size = UDim2.new(1, 0, 0, 34)
    btn.BackgroundColor3 = themes["Dark"].AccentLight
    btn.BorderSizePixel = 0
    btn.Text = ""
    btn.TextColor3 = themes["Dark"].Text
    btn.Font = Enum.Font.GothamBold
    btn.TextSize = 12
    btn.Parent = _tabRow
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 8)
    local _btnPad = Instance.new("UIPadding")
    _btnPad.PaddingLeft = UDim.new(0, 12)
    _btnPad.Parent = btn
    local _btnLayout = Instance.new("UIListLayout")
    _btnLayout.FillDirection = Enum.FillDirection.Horizontal
    _btnLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
    _btnLayout.VerticalAlignment = Enum.VerticalAlignment.Center
    _btnLayout.Padding = UDim.new(0, 6)
    _btnLayout.SortOrder = Enum.SortOrder.LayoutOrder
    _btnLayout.Parent = btn
    local _btnIcon = Instance.new("ImageLabel")
    _btnIcon.BackgroundTransparency = 1
    _btnIcon.Size = UDim2.fromOffset(16, 16)
    _btnIcon.Image = _tabIcons[tabName]
    _btnIcon.ImageColor3 = themes["Dark"].Text
    _btnIcon.ZIndex = 6
    _btnIcon.LayoutOrder = 1
    _btnIcon.Parent = btn
    local _btnLbl = Instance.new("TextLabel")
    _btnLbl.Name = "_lbl"
    _btnLbl.BackgroundTransparency = 1
    _btnLbl.Size = UDim2.new(0, 0, 1, 0)
    _btnLbl.AutomaticSize = Enum.AutomaticSize.X
    _btnLbl.Text = tabName
    _btnLbl.TextColor3 = themes["Dark"].Text
    _btnLbl.Font = Enum.Font.GothamBold
    _btnLbl.TextSize = 13
    _btnLbl.ZIndex = 6
    _btnLbl.LayoutOrder = 2
    _btnLbl.Parent = btn
    state.Buttons[tabName] = btn

    local page = Instance.new("Frame")
    page.Name = tabName .. "_page"
    page.Size = UDim2.fromScale(1, 1)
    page.BackgroundTransparency = 1
    page.Visible = false
    page.Parent = _pageHolder
    state.Pages[tabName] = page

    local pTitle = Instance.new("TextLabel")
    pTitle.Name = "_pageTitle"
    pTitle.Size = UDim2.new(1, 0, 0, 38)
    pTitle.BackgroundTransparency = 1
    pTitle.Text = tabName
    pTitle.TextColor3 = themes["Dark"].Text
    pTitle.Font = Enum.Font.GothamBold
    pTitle.TextSize = 20
    pTitle.TextXAlignment = Enum.TextXAlignment.Left
    pTitle.Parent = page

    local pDesc = Instance.new("TextLabel")
    pDesc.Name = "_pageDesc"
    pDesc.Size = UDim2.new(1, 0, 0, 16)
    pDesc.Position = UDim2.new(0, 0, 0, 34)
    pDesc.BackgroundTransparency = 1
    pDesc.Text = _tabDescriptions[tabName] or ""
    pDesc.TextColor3 = Color3.fromRGB(140, 140, 150)
    pDesc.Font = Enum.Font.Gotham
    pDesc.TextSize = 12
    pDesc.TextXAlignment = Enum.TextXAlignment.Left
    pDesc.Parent = page
    table.insert(state.Elements, { type = "text", label = pDesc })

        local panel = _buildPageContent(page, tabName)

    btn.MouseEnter:Connect(function() _playHover() end)
    btn.MouseButton1Click:Connect(function() _playClick() _showPage(tabName) end)
end

local _fpsFrames, _fpsTime = 0, 0
table.insert(state.Connections, services.RunService.RenderStepped:Connect(function(dt)
    if not settings.FPS.Show or not settings.FPS.Display or not settings.FPS.Display.Parent then return end
    _fpsFrames = _fpsFrames + 1
    _fpsTime = _fpsTime + dt
    if _fpsTime >= 0.5 then
        settings.FPS.Display.Text = "FPS: " .. tostring(math.round(_fpsFrames / _fpsTime))
        _fpsFrames = 0
        _fpsTime = 0
    end
end))

table.insert(state.Connections, services.RunService.RenderStepped:Connect(function()
    _updateFovCircle()
end))

table.insert(state.Connections, services.RunService.Heartbeat:Connect(function()
    if settings.AntiStomp.Enabled then
        local _asc = LocalPlayer.Character
        local _ase = _asc and _asc:FindFirstChild("BodyEffects")
        local _ako = _ase and (_ase:FindFirstChild("K.O") or _ase:FindFirstChild("KO"))
        local _ahum = _asc and _asc:FindFirstChildOfClass("Humanoid")
        if _ako and _ako.Value == true and _ahum and _ahum.Health > 0 then
            pcall(function()
                for _, v in ipairs(_asc:GetDescendants()) do
                    if v:IsA("BasePart") then v:Destroy() end
                end
            end)
        end
    end
    if settings.Speed.Enabled and settings.Speed.Active then
        if LocalPlayer.Character then
            local h = LocalPlayer.Character:FindFirstChild("Humanoid")
            if h and h.WalkSpeed ~= settings.Speed.Value then h.WalkSpeed = settings.Speed.Value end
        end
    end
    if settings.Jump.Enabled and settings.Jump.Active then
        if LocalPlayer.Character then
            local h = LocalPlayer.Character:FindFirstChild("Humanoid")
            if h and h.JumpPower ~= settings.Jump.Value then h.JumpPower = settings.Jump.Value end
        end
    end
    if settings.Spider.Enabled and settings.Spider.Active then
        local char = LocalPlayer.Character
        if char then
            local hum = char:FindFirstChildOfClass("Humanoid")
            local hrp = char:FindFirstChild("HumanoidRootPart")
            if hum and hrp then
                if hum:GetState() == Enum.HumanoidStateType.Freefall or hum:GetState() == Enum.HumanoidStateType.Jumping then
                    local rayOrigin = hrp.Position
                    local rayDir = Vector3.new(0, -3.5, 0)
                    local rayParams = RaycastParams.new()
                    rayParams.FilterType = Enum.RaycastFilterType.Blacklist
                    rayParams.FilterDescendantsInstances = {char}
                    local hit = workspace:Raycast(rayOrigin, rayDir, rayParams)
                    if hit and hit.Normal.Y < 0.4 then
                        hum:ChangeState(Enum.HumanoidStateType.Landed)
                    end
                end
                if hum:GetState() == Enum.HumanoidStateType.Freefall and hum.MoveDirection.Magnitude > 0 then
                    local wallOrigin = hrp.Position + hum.MoveDirection.Unit * 2
                    local wallDir = hum.MoveDirection.Unit * 4
                    local rayParams2 = RaycastParams.new()
                    rayParams2.FilterType = Enum.RaycastFilterType.Blacklist
                    rayParams2.FilterDescendantsInstances = {char}
                    local wallHit = workspace:Raycast(wallOrigin, wallDir, rayParams2)
                    if wallHit then
                        hrp.Velocity = Vector3.new(hrp.Velocity.X, settings.Spider.Value, hrp.Velocity.Z)
                        hum:ChangeState(Enum.HumanoidStateType.Jumping)
                    end
                end
            end
        end
    end
end))

table.insert(state.Connections, services.RunService.RenderStepped:Connect(function()
    for _, v in pairs(services.Players:GetPlayers()) do
        if v ~= LocalPlayer and v.Character and _tagOf(v) ~= "whitelist" then
            local root = v.Character:FindFirstChild("HumanoidRootPart")
            if root then
                local c = state.HitboxCache[root]
                if settings.Hitbox.Enabled then
                    if not c then
                        c = { size = nil, trans = nil, color = nil }
                        state.HitboxCache[root] = c
                    end
                    if c.size ~= settings.Hitbox.HeadSize then
                        c.size = settings.Hitbox.HeadSize
                        root.Size = Vector3.new(settings.Hitbox.HeadSize, settings.Hitbox.HeadSize, settings.Hitbox.HeadSize)
                        root.CanCollide = false
                    end
                    if c.trans ~= settings.Hitbox.Transparency then
                        c.trans = settings.Hitbox.Transparency
                        root.Transparency = settings.Hitbox.Transparency
                    end
                    if c.color ~= settings.Hitbox.Color then
                        c.color = settings.Hitbox.Color
                        root.Color = settings.Hitbox.Color
                        root.Material = Enum.Material.Neon
                    end
                elseif c then
                    state.HitboxCache[root] = nil
                    root.Size = Vector3.new(2, 2, 1)
                    root.Transparency = 1
                    root.Material = Enum.Material.Plastic
                    root.CanCollide = false
                end
            end
        end
    end
end))

table.insert(state.Connections, services.RunService.RenderStepped:Connect(function()
    if LocalPlayer.Character then
        local char = LocalPlayer.Character
        for _, pn in ipairs({ "RightUpperLeg", "RightLowerLeg", "RightFoot" }) do
            local p = char:FindFirstChild(pn)
            if p then
                local kc = state.KorbloxCache[p]
                if settings.Avatar.Korblox then
                    if not kc then
                        kc = { mat = p.Material, col = p.Color, tr = p.Transparency }
                        state.KorbloxCache[p] = kc
                    end
                    p.Transparency = 1
                elseif kc then
                    p.Material = kc.mat
                    p.Color = kc.col
                    p.Transparency = kc.tr or 0
                end
            end
        end
    end
end))

local function hum_health(plr)
    local c = plr.Character
    local h = c and c:FindFirstChildOfClass("Humanoid")
    if h then return " " .. tostring(math.round(h.Health)) .. "hp" end
    return ""
end

table.insert(state.Connections, services.RunService.RenderStepped:Connect(function()
    local espOn = settings.ESP.Enabled and settings.ESP.Active
    local espBox = espOn and settings.ESP.Box
    local espName = espOn and settings.ESP.Name
    for _, v in pairs(services.Players:GetPlayers()) do
        if v ~= LocalPlayer and _tagOf(v) ~= "whitelist" then
            local o = state.ESPPool[v.UserId]
            if espOn and v.Character then
                local root = v.Character:FindFirstChild("HumanoidRootPart")
                if root then
                    if not o or o.root ~= root or o.hl.Parent ~= v.Character then
                        if o then
                            if o.box then o.box:Destroy() end
                            if o.bill then o.bill:Destroy() end
                            if o.hl then o.hl:Destroy() end
                        end
                        o = { root = root, lastText = nil, lastColor = nil, nextDist = 0 }
                        o.hl = Instance.new("Highlight")
                        o.hl.FillTransparency = 0.75
                        o.hl.OutlineTransparency = 0
                        o.hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                        o.hl.Enabled = false
                        o.hl.Parent = v.Character
                        o.bill = Instance.new("BillboardGui")
                        o.bill.Size = UDim2.new(0, 200, 0, 24)
                        o.bill.Adornee = root
                        o.bill.AlwaysOnTop = true
                        o.bill.StudsOffset = Vector3.new(0, 3, 0)
                        o.label = Instance.new("TextLabel")
                        o.label.Size = UDim2.new(1, 0, 1, 0)
                        o.label.Text = v.Name
                        o.label.BackgroundTransparency = 1
                        o.label.TextSize = 12
                        o.label.Font = Enum.Font.Gotham
                        o.label.Parent = o.bill
                        o.bill.Enabled = false
                        o.bill.Parent = root
                        state.ESPPool[v.UserId] = o
                    end
                    if o.lastColor ~= settings.ESP.Color then
                        o.lastColor = settings.ESP.Color
                        o.hl.FillColor = settings.ESP.Color
                        o.hl.OutlineColor = settings.ESP.Color
                        o.label.TextColor3 = settings.ESP.Color
                    end
                    if o.hl.Enabled ~= espBox then o.hl.Enabled = espBox end
                    if o.bill.Enabled ~= espName then o.bill.Enabled = espName end
                    if espName then
                        local now = os.clock()
                        if now >= o.nextDist then
                            o.nextDist = now + 0.2
                            local hp = hum_health(v)
                            local dist = ""
                            local myRoot = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
                            if myRoot then
                                dist = " [" .. tostring(math.floor((myRoot.Position - root.Position).Magnitude + 0.5)) .. "m]"
                            end
                            local txt = v.Name .. hp .. dist
                            if o.lastText ~= txt then
                                o.lastText = txt
                                o.label.Text = txt
                            end
                        end
                    end
                end
            elseif o then
                if o.hl and o.hl.Enabled then o.hl.Enabled = false end
                if o.bill and o.bill.Parent and o.bill.Enabled then o.bill.Enabled = false end
            end
        end
    end
end))

table.insert(state.Connections, services.Players.PlayerRemoving:Connect(function(plr)
    local o = state.ESPPool[plr.UserId]
    if o then
        pcall(function()
            if o.box then o.box:Destroy() end
            if o.bill then o.bill:Destroy() end
            if o.hl then o.hl:Destroy() end
        end)
        state.ESPPool[plr.UserId] = nil
    end
end))

local _fireHeld, _fireNext = false, 0
table.insert(state.Connections, mouse.Button1Down:Connect(function()
    _fireHeld = true
end))
table.insert(state.Connections, mouse.Button1Up:Connect(function()
    _fireHeld = false
end))
table.insert(state.Connections, services.RunService.RenderStepped:Connect(function()
    if not settings.Fire.Enabled or not _fireHeld or _main.Visible then return end
    if os.clock() < _fireNext then return end
    local tool = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Tool")
    if tool then
        _fireNext = os.clock() + settings.Fire.Delay
        pcall(function() tool:Activate() end)
    end
end))

local _protectNextShoot = 0
table.insert(state.Connections, services.RunService.RenderStepped:Connect(function()
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not (settings.Protect.Enabled and hum and char) then _protectHealth = nil return end
    local mrp = char:FindFirstChild("HumanoidRootPart")
    if not mrp then return end
    if _protectHealth and hum.Health < _protectHealth - 0.01 and os.clock() >= _protectNext then
        local attacker, best = nil, settings.Protect.Distance
        for _, v in ipairs(services.Players:GetPlayers()) do
            if v ~= LocalPlayer and v.Character and _tagOf(v) ~= "whitelist" then
                local vr = v.Character:FindFirstChild("HumanoidRootPart")
                if vr and v.Character:FindFirstChildOfClass("Tool") then
                    local d = (vr.Position - mrp.Position).Magnitude
                    if d < best then
                        best = d
                        attacker = v
                    end
                end
            end
        end
        if attacker then
            _protectNext = os.clock() + 3
            _protectTarget = attacker
            _protectUntil = os.clock() + 12
            state.PlayerTags[attacker.UserId] = "priority"
            if settings.Protect.Camlock and settings.Camlock.Enabled and settings.Camlock.Mode ~= "Always" then
                _Camlock.Active = true
                _Camlock.Target = attacker
            end
        end
    end
    _protectHealth = hum.Health
    if _protectTarget then
        local tchar = _protectTarget.Character
        local alive = _protectTarget.Parent and tchar and tchar:FindFirstChild("Humanoid") and tchar.Humanoid.Health > 0
        if not alive or os.clock() > _protectUntil then
            _protectTarget = nil
        elseif settings.Protect.Shoot and os.clock() >= _protectNextShoot and not _main.Visible then
            local tool = char:FindFirstChildOfClass("Tool")
            if tool then
                _protectNextShoot = os.clock() + math.max(settings.Fire.Delay, 0.15)
                pcall(function() tool:Activate() end)
            end
        end
    end
end))

table.insert(state.Connections, services.UIS.InputBegan:Connect(function(input, gpe)
    if gpe then return end
    if input.UserInputType == Enum.UserInputType.Keyboard then
        local key = input.KeyCode.Name
        if key == settings.MenuKey then
            _main.Visible = not _main.Visible
            return
        end
        if key == settings.Speed.Bind and settings.Speed.Enabled then settings.Speed.Active = not settings.Speed.Active end
        if key == settings.Jump.Bind and settings.Jump.Enabled then settings.Jump.Active = not settings.Jump.Active end
        if key == settings.Spider.Bind and settings.Spider.Enabled then settings.Spider.Active = not settings.Spider.Active end
        if key == settings.ESP.Bind then
            if settings.ESP.Enabled then
                settings.ESP.Active = not settings.ESP.Active
                if not settings.ESP.Active then settings.ESP.Box = false settings.ESP.Name = false end
            end
        end
        if key == settings.Camlock.ToggleKey and settings.Camlock.Enabled and settings.Camlock.Mode ~= "Always" then
            if settings.Camlock.Mode == "Hold" then
                _camEnable()
            else
                if _Camlock.Active then _camDisable() else _camEnable() end
            end
        end
    end
end))

table.insert(state.Connections, services.UIS.InputEnded:Connect(function(input)
    if settings.Camlock.Enabled and settings.Camlock.Mode == "Hold" then
        if input.KeyCode == _camGetKeyCode(settings.Camlock.ToggleKey) then
            _camDisable()
        end
    end
end))

table.insert(state.Connections, LocalPlayer.CharacterAdded:Connect(function(char)
    task.spawn(function()
        for _ = 1, 40 do
            task.wait(0.25)
            pcall(function()
                local head = char:FindFirstChild("Head")
                local face = char:FindFirstChild("Face")
                if head then head.Transparency = settings.Avatar.Headless and 1 or 0 end
                if face then face.Transparency = settings.Avatar.Headless and 1 or 0 end
                if settings.Avatar.NoAccessories then
                    for _, acc in ipairs(char:GetChildren()) do
                        if acc:IsA("Accessory") then acc:Destroy() end
                    end
                end
            end)
        end
    end)
    if settings.Avatar.NoAccessories then
        pcall(function()
            for _, acc in ipairs(char:GetChildren()) do
                if acc:IsA("Accessory") then acc:Destroy() end
            end
        end)
    end
    _camDisable()
end))

_applyTheme("Dark")
pcall(function() _applyBackground(settings.Background.Preset, settings.Background.Custom) end)
pcall(function() if setfpscap then setfpscap(1000) end end)
_showPage("Combat")
task.spawn(function() pcall(_loadConfig) end)
end, function(e)
	local cg = game:GetService("CoreGui")
	local g = Instance.new("ScreenGui")
	g.Name = "_vavilon_load_error"
	g.ResetOnSpawn = false
	g.Parent = cg
	local f = Instance.new("TextLabel")
	f.Size = UDim2.new(1, -40, 0, 160)
	f.Position = UDim2.new(0, 20, 1, -180)
	f.BackgroundColor3 = Color3.fromRGB(25, 0, 0)
	f.BackgroundTransparency = 0.1
	f.BorderSizePixel = 0
	f.TextColor3 = Color3.fromRGB(255, 130, 130)
	f.TextSize = 14
	f.Font = Enum.Font.Code
	f.TextWrapped = true
	f.TextXAlignment = Enum.TextXAlignment.Left
	f.TextYAlignment = Enum.TextYAlignment.Top
	f.Text = "[Vavilon] Load error: " .. tostring(e)
	f.Parent = g
	warn("[Vavilon] Load error:", e)
end)
if not __vavilon_ok then
	warn("[Vavilon] Load failed:", __vavilon_err)
end
