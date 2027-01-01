--!nolint
-- v518: xpcall with no message handler turns any unprintable error
-- (broken __tostring, stack overflow during unwinding) into a bare
-- "error in error handling" - the real load cause stays hidden. The
-- handler below captures a traceback safely.
local __vavilon_hnd = function(e)
    local _tb = nil
    pcall(function() _tb = debug.traceback(tostring(e), 2) end)
    if not _tb then
        local _ty = "?"
        pcall(function() _ty = typeof(e) end)
        _tb = "unprintable load error: " .. _ty
    end
    return _tb
end
local __vavilon_ok, __vavilon_err = xpcall(function()
if not LPH_OBFUSCATED or LPH_OBFUSCATED == nil then
    function LPH_JIT_MAX(...) return ... end
    function LPH_NO_VIRTUALIZE(...) return ... end
end
if type(CTN_NO_VIRTUALIZE) ~= "function" then
    CTN_NO_VIRTUALIZE = function(fn) return fn end
end
local __ctnEnv = _G
if type(getfenv) == "function" then
    local __okCtn, __envCtn = pcall(getfenv)
    if __okCtn and type(__envCtn) == "table" then __ctnEnv = __envCtn end
end
do
    -- v198: C stack overflow storm breaker. On a "real" injector the hook
    -- pass-throughs can saturate the C stack; while it is saturated every
    -- loop callback errors and F9 floods hundreds of lines per second.
    -- Every CTN-wrapped callback now runs under a pcall: on "stack overflow"
    -- all wrapped loops pause for 5s (pure-Lua early return, no C calls),
    -- then retry automatically. Other errors are re-raised unchanged.
    local _stormEnv = { t = 0, n = 0 }
    -- v206: hook drop/restore registry (filled by the hook setups below)
    if type(getgenv) == "function" and type(getgenv().VAVILON_HOOKS) ~= "table" then getgenv().VAVILON_HOOKS = {} end
    if type(getgenv) == "function" then
        local _prevS = getgenv().VAVILON_STORM
        if type(_prevS) == "table" then _stormEnv = _prevS else getgenv().VAVILON_STORM = _stormEnv end
        -- v239: fresh load resets the SHARED storm state. The env lives in
        -- getgenv() and is inherited by the next instance, so a re-inject used
        -- to start with the old session's hit counter (immediate 30-90s
        -- pauses) and a possibly stuck hooksOff flag. A new injection starts
        -- calm; if the stack is genuinely saturated the first new overflow
        -- hit re-arms the backoff from 5s. A pending old restore task is
        -- neutralized automatically: its token check compares against the old
        -- t value, which no longer matches t=0.
        _stormEnv.n = 0
        _stormEnv.calm = 0
        _stormEnv.t = 0
        _stormEnv.hooksOff = false
    end
    __ctnEnv["CTN_" .. "NO_VIRTUALIZE"] = function(_fn)
        return function(...)
            if os.clock() < _stormEnv.t then return end
            local _okS, _r1, _r2, _r3, _r4 = pcall(_fn, ...)
            if not _okS then
                if type(_r1) == "string" and _r1:find("stack overflow", 1, true) then
                    -- v205: exponential backoff 5s -> 10s -> 20s -> 40s while the
                    -- injector keeps saturating; counter resets after 60s of calm
                    if os.clock() > (_stormEnv.calm or 0) then _stormEnv.n = 0 end
                    _stormEnv.n = _stormEnv.n + 1
                    _stormEnv.calm = os.clock() + 60
                    -- v227: deeper backoff - the short 5/10/20s windows kept
                    -- re-arming the storm every time they expired (waves of
                    -- overflow errors every ~5s froze the client)
                    local _pause = 5 * (2 ^ math.min(_stormEnv.n - 1, 3))
                    if _stormEnv.n >= 2 then _pause = math.max(_pause, 30) end
                    if _stormEnv.n >= 3 then _pause = math.max(_pause, 90) end
                    _stormEnv.t = os.clock() + _pause
                    if _stormEnv.n <= 5 then
                        pcall(VAVILON_LOG, "[Vavilon] C stack overflow storm - loops paused " .. tostring(math.floor(_pause)) .. "s (hit " .. tostring(_stormEnv.n) .. ")")
                    end
                    -- v206: on the first hit drop our metamethod hooks for the
                    -- pause window - a saturated hook pass-through chain keeps
                    -- re-saturating the C stack on every new callback entry,
                    -- so backoff alone cannot stop the F9 flood
                    -- v227: re-drop hooks on EVERY hit while they are back in -
                    -- the old first-hit-only rule left them installed after the
                    -- first restore, so hit 2+ kept running on a saturated chain
                    if not _stormEnv.hooksOff then
                        _stormEnv.hooksOff = true
                        pcall(function()
                            local _hk = type(getgenv) == "function" and getgenv().VAVILON_HOOKS or nil
                            if _hk then
                                if _hk.unhookIndex then pcall(_hk.unhookIndex) end
                                if _hk.unhookNamecall then pcall(_hk.unhookNamecall) end
                                if _hk.unhookSpread then pcall(_hk.unhookSpread) end
                            end
                        end)
                        pcall(VAVILON_LOG, "[Vavilon] storm: hooks temporarily removed (index/namecall/spread)")
                    end
                    -- v301: re-arm on EVERY hit - the old first-hit-only rule left
                    -- the hooks off forever when a second storm hit during the pause
                    -- (its token check cancelled the first restore and no new one
                    -- was ever scheduled - silent aim/AT stayed dead until re-inject)
                    do
                        local _expectT = _stormEnv.t
                        task.delay(_pause + 5, function()
                            if _stormEnv.t ~= _expectT then return end
                            pcall(function()
                                local _hk2 = type(getgenv) == "function" and getgenv().VAVILON_HOOKS or nil
                                if _hk2 then
                                    if _hk2.rehookIndex then pcall(_hk2.rehookIndex) end
                                    if _hk2.rehookNamecall then pcall(_hk2.rehookNamecall) end
                                    if _hk2.rehookSpread then pcall(_hk2.rehookSpread) end
                                end
                            end)
                            _stormEnv.hooksOff = false
                            pcall(VAVILON_LOG, "[Vavilon] storm: hooks restored")
                        end)
                    end
                    return
                end
                error(_r1, 0)
            end
            return _r1, _r2, _r3, _r4
        end
    end
end
do
    -- v239: remove the PREVIOUS session's metamethod hook layer BEFORE
    -- re-hooking. VAVILON_UNLOAD never unhooked index/namecall/spread (only
    -- eject did), and this shared VAVILON_HOOKS registry then got overwritten
    -- by the new instance, so the old dead layer was stuck in the hook chain
    -- forever. After one eject + re-inject every game call traversed two
    -- pcall-wrapped closure layers instead of one, and the executor's C stack
    -- overflowed in storms exactly in the eject -> re-inject scenario.
    -- Unhooking through the old registry restores the original metamethod, so
    -- the new session hooks a clean single-layer chain.
    pcall(function()
        local _oldHk = type(getgenv) == "function" and getgenv().VAVILON_HOOKS or nil
        if _oldHk then
            local _didU = false
            if _oldHk.unhookIndex then pcall(_oldHk.unhookIndex); _didU = true end
            if _oldHk.unhookNamecall then pcall(_oldHk.unhookNamecall); _didU = true end
            if _oldHk.unhookSpread then pcall(_oldHk.unhookSpread); _didU = true end
            if _didU then pcall(VAVILON_LOG, "[Vavilon] Re-inject: previous hook layer removed before re-hook (anti-stack)") end
        end
        -- v299: restore the game's true getAim before re-hooking - a dead wrapper
        -- left chained here was the second layer-stacking path in one session
        pcall(function()
            local _gmod = type(getgenv) == "function" and getgenv().VAVILON_GUN_MOD or nil
            local _gorig = type(getgenv) == "function" and getgenv().VAVILON_GUN_ORIG or nil
            if _gmod and _gorig and _gmod.getAim ~= _gorig then _gmod.getAim = _gorig end
        end)
        if type(getgenv) == "function" then getgenv().VAVILON_HOOKS = {} end
    end)
    local _preD = type(getgenv) == "function" and getgenv().VAVILON_DRAWINGS or nil
    if type(getgenv) == "function" and type(getgenv().VAVILON_UNLOAD) == "function" then
        pcall(getgenv().VAVILON_UNLOAD)
    end
    -- v156: fresh injection revives hook layers (every layer self-checks this flag)
    if type(getgenv) == "function" then getgenv().VAVILON_DEAD = nil end
    local _postD = type(getgenv) == "function" and getgenv().VAVILON_DRAWINGS or nil
    local function _killDw(_dw)
        -- v198: Remove() itself is the replication-drop trigger - hide only
        pcall(function() _dw.Visible = false end)
    end
    if type(_preD) == "table" then
        for _, _dw in pairs(_preD) do _killDw(_dw) end
    end
    if type(_postD) == "table" and _postD ~= _preD then
        for _, _dw in pairs(_postD) do _killDw(_dw) end
    end
    if type(getgenv) == "function" then getgenv().VAVILON_DRAWINGS = {} end
    pcall(function()
        for _, _ch in ipairs(game:GetService("CoreGui"):GetChildren()) do
            if _ch.Name == "_ui" or _ch.Name == "_vavilon_load_error" then
                pcall(function() _ch:Destroy() end)
            end
        end
    end)
end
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
    GuiService = game:GetService("GuiService"),
}

services._osClock = os.clock
services._mathSqrt = math.sqrt
services._mathFloor = math.floor
services._mathClamp = math.clamp
services._mathRad = math.rad
services._mathTan = math.tan
services._vector2New = Vector2.new
services._vector3New = Vector3.new
services._cframeNew = CFrame.new
services._color3FromRGB = Color3.fromRGB
services._pairs = pairs
services._ipairs = ipairs
services._pcall = pcall
services._workspace = workspace
services._players = services.Players
services._uis = services.UIS
services._mathMax = math.max
services._mathMin = math.min
services._mathAbs = math.abs
services._mathRandom = math.random
services._tableInsert = table.insert
services._tableRemove = table.remove
services._instanceNew = Instance.new
services._udim2New = UDim2.new
services._udim2FromOffset = UDim2.fromOffset
services._udim2FromScale = UDim2.fromScale
services._runService = services.RunService
services._strHRP = "HumanoidRootPart"
services._strHead = "Head"
services._strHumanoid = "Humanoid"
services._strBodyEffects = "BodyEffects"
services._strHealth = "Health"
services._strHealthClient = "Health_CLIENT"
services._strMaxHealth = "MaxHealth"
services._strArmor = "Armor"
services._strKO = "K.O"
services._strKOAlt = "KO"
services._strPart = "Part"
services._strHitbox = "_vavilonHitbox"
services._strTorso = "Torso"
services._strUpperTorso = "UpperTorso"
services._strLowerTorso = "LowerTorso"
services._strLeftArm = "Left Arm"
services._strRightArm = "Right Arm"
services._strLeftLeg = "Left Leg"
services._strRightLeg = "Right Leg"
services._strLeftUpperArm = "LeftUpperArm"
services._strRightUpperArm = "RightUpperArm"
services._strLeftLowerArm = "LeftLowerArm"
services._strRightLowerArm = "RightLowerArm"
services._strLeftHand = "LeftHand"
services._strRightHand = "RightHand"
services._strLeftUpperLeg = "LeftUpperLeg"
services._strRightUpperLeg = "RightUpperLeg"
services._strLeftLowerLeg = "LeftLowerLeg"
services._strRightLowerLeg = "RightLowerLeg"
services._strLeftFoot = "LeftFoot"
services._strRightFoot = "RightFoot"
services._txtHP = "hp"
services._txtArmor = "ar"
services._txtDist = "st"
services._tagPRI = "[PRI] "
services._tagWL = "[WL] "
services._tagPriority = "priority"
services._tagWhitelist = "whitelist"
services._tagAutoTarget = "autotarget"
services._profileHoodCustoms = "HoodCustoms"
services._mathRound = math.round
services._type = type
services._typeof = typeof
services._tostring = tostring
services._next = next
services._tonumber = tonumber

local LocalPlayer = services.Players.LocalPlayer

local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")
local mouse = LocalPlayer:GetMouse()
local camera = workspace.CurrentCamera
local function _mouseViewportPosition()
    local ok, position = pcall(function() return services.UIS:GetMouseLocation() end)
    if ok and position then return Vector2.new(position.X, position.Y) end
    local gi = services.GuiService:GetGuiInset()
    return Vector2.new(mouse.X - gi.X, mouse.Y - gi.Y)
end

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
    Current = "Default",
    Values = {},
    Elements = {},
    Pages = {},
    Buttons = {},
    ThemeButtons = {},
    Connections = {},
    CurrentTab = nil,
    KillBtn = nil,
    ESPPool = {},
    HitboxCache = setmetatable({}, { __mode = "k" }),
    LastConfig = "",
    PlayerTags = {},
    KorbloxCache = setmetatable({}, { __mode = "k" }),
    AccT = setmetatable({}, { __mode = "k" }),
}

state._mouseViewportPosition = _mouseViewportPosition
state._mouseGuiPosition = function()
    return Vector2.new(mouse.X, mouse.Y)
end

state._hbDestroyVisual = function(c)
    if not c then return end
    if c.part then
        pcall(function() c.part:Destroy() end)
        c.part = nil
    end
    if c.ol and c.ol ~= true then
        pcall(function() c.ol:Destroy() end)
    end
    c.ol = nil
    c.size = nil
end

state._hbPurgeVisuals = function()
    for _, pl in services._ipairs(services._players:GetPlayers()) do
        local char = pl.Character
        if char then
            local old = char:FindFirstChild(services._strHitbox)
            if old then pcall(function() old:Destroy() end) end
            local root = char:FindFirstChild(services._strHRP)
            local outline = (root and root:FindFirstChild("_vavilonOutline")) or char:FindFirstChild("_vavilonOutline")
            if outline then pcall(function() outline:Destroy() end) end
        end
    end
end
state._hbPurgeVisuals()

state._hbRestoreRoot = function(root, c)
    if not (root and c) then return end
    if c.ors then root.Size = c.ors end
    if c.occ ~= nil then root.CanCollide = c.occ end
    if c.oml ~= nil then root.Massless = c.oml end
    if c.oq ~= nil then root.CanQuery = c.oq end
    if c.otr ~= nil then root.Transparency = c.otr end
    if c.omat then root.Material = c.omat end
    if c.ocol then root.Color = c.ocol end
end

state._hbScheduleRestore = function(root, c)
    task.spawn(function()
        local function finish()
            if root.Parent then pcall(function() state._hbRestoreRoot(root, c) end) end
            if state.HitboxCache[root] == c then state.HitboxCache[root] = nil end
            state._hbDestroyVisual(c)
        end
        for _ = 1, 6 do
            task.wait(2)
            if not root.Parent then finish() return end
            local pl = services._players:GetPlayerFromCharacter(root.Parent)
            if not (pl and state._hbStable and not state._hbStable(pl, root)) then
                finish()
                return
            end
        end
        finish()
    end)
end

state._hbCleanupCache = function()
    for root, c in services._pairs(state.HitboxCache) do
        local pl = root.Parent and services._players:GetPlayerFromCharacter(root.Parent)
        if pl and state._hbStable and not state._hbStable(pl, root) then
            state._hbScheduleRestore(root, c)
        else
            pcall(function() state._hbRestoreRoot(root, c) end)
        end
        state._hbDestroyVisual(c)
    end
    state._hbPurgeVisuals()
    state.HitboxCache = setmetatable({}, { __mode = "k" })
end

-- v225: C stack overflow storm guard for UI/event callbacks. The v205/v206
-- storm gate covered the game-loop features only - the raw "C stack overflow"
-- v484 (LuaProtect): getgenv() is a slow C call there - the storm env table
-- reference is stable across re-injects (v239), so cache it once instead of
-- calling getgenv() on every hover / click / frame
-- v484 (LuaProtect): same for the VAVILON_DEAD kill flag on hot paths -
-- cached and refreshed at most every 2s, so eject still works
-- (helpers live on __ctnEnv: the main chunk sits at the 200-local cap)
__ctnEnv.CTN_STORM_GET = (function()
    local _c = nil
    return function()
        if _c == nil and type(getgenv) == "function" then
            _c = getgenv().VAVILON_STORM
        end
        return _c
    end
end)()
__ctnEnv.CTN_DEAD = (function()
    local _f, _at = false, 0
    return function()
        local _now = os.clock()
        if _now - _at > 2 then
            _at = _now
            _f = (type(getgenv) == "function" and getgenv().VAVILON_DEAD == true) or false
        end
        return _f
    end
end)()

-- flood in F9 (traces at the resize/drag InputEnded, spectate CharacterAdded,
-- checkbox/slider factories) came from callbacks that sat OUTSIDE the gate.
-- state._sfy routes any callback through the same backoff: pause, drop the
-- metamethod hooks on the first hit, count hits. state._sfyStorm applies the
-- backoff for an already-caught error message.
do
    local function _stormHit()
        local _stE = __ctnEnv.CTN_STORM_GET()
        if not _stE then return end
        if os.clock() > (_stE.calm or 0) then _stE.n = 0 end
        _stE.n = (_stE.n or 0) + 1
        _stE.calm = os.clock() + 60
        -- v227: same escalation as the CTN gate (see above)
        local _pause = 5 * (2 ^ math.min(_stE.n - 1, 3))
        if _stE.n >= 2 then _pause = math.max(_pause, 30) end
        if _stE.n >= 3 then _pause = math.max(_pause, 90) end
        _stE.t = os.clock() + _pause
        if _stE.n <= 5 then
            pcall(VAVILON_LOG, "[Vavilon] C stack overflow storm (UI/event callback) - loops paused " .. tostring(math.floor(_pause)) .. "s (hit " .. tostring(_stE.n) .. ")")
        end
        -- v227: drop hooks on every hit while installed (see CTN note)
        if not _stE.hooksOff then
            _stE.hooksOff = true
            pcall(function()
                local _hk = type(getgenv) == "function" and getgenv().VAVILON_HOOKS or nil
                if _hk then
                    if _hk.unhookIndex then pcall(_hk.unhookIndex) end
                    if _hk.unhookNamecall then pcall(_hk.unhookNamecall) end
                    if _hk.unhookSpread then pcall(_hk.unhookSpread) end
                end
            end)
        end
    end
    function state._sfyStorm(errMsg)
        if type(errMsg) == "string" and errMsg:find("stack overflow", 1, true) then _stormHit() end
    end
    local _sfyWarnAt = 0
    function state._sfy(fn)
        return function(a, b, c, d)
            -- v227: pure-Lua early return during an active storm pause
            local _stE = __ctnEnv.CTN_STORM_GET()
            if _stE and os.clock() < (_stE.t or 0) then return end
            local _okS, _e1 = pcall(fn, a, b, c, d)
            if _okS then return end
            local _scMsg = tostring(_e1)
            if _scMsg:find("stack overflow", 1, true) then
                _stormHit()
                return
            end
            -- v227: warn anti-spam - one bad callback used to print a line per
            -- event and helped freeze the client together with the storm
            if os.clock() > _sfyWarnAt then
                _sfyWarnAt = os.clock() + 2
                VAVILON_LOG("[Vavilon] callback error:", _scMsg)
            end
        end
    end
end

-- v186: make the running build identifiable in F9 - several "it does not
-- work" reports were actually stale/cached builds. This line MUST appear
-- right after injection.
state.Version = "v577"
state._bootClock = os.clock()
-- v282: QUIET TERMINAL - the script no longer writes anything to F9 by
-- default. Every log line (version banner, probes, shop/armor/ammo lines,
-- eject diagnostics, storm reports) is routed through VAVILON_LOG and prints
-- ONLY when getgenv().VAVILON_DEBUG = true was set BEFORE injecting.
__ctnEnv.VAVILON_LOG = function(...)
    -- v555: quiet normal build - diagnostics print ONLY in the bug-report
    -- build (vavilon-bug.lua sets VAVILON_DEBUG before loading main.lua)
    if type(getgenv) == "function" and getgenv().VAVILON_DEBUG == true then print(...) end
end
VAVILON_LOG("[Vavilon] " .. state.Version .. " loaded - V556: Matcha ports - ESP Skeleton (stickman over the rig bones, R6 and R15) and ESP Head Dot with glow as separate toggles, pool-safe lazy drawing, plus the AT camera aimer in copies now honors the camlock Prediction slider so the lock leads moving targets instead of trailing them")
-- mangled the user's own model (Framework "Humanoid is not a valid member"
-- on our own character = stuck, no heal, no respawn).
state._gen = (type(getgenv) == "function" and getgenv().VAVILON_GEN or 0) + 1
if type(getgenv) == "function" then getgenv().VAVILON_GEN = state._gen end

-- v152: accessories used to be DESTROYED (irreversible - hair/hats never came back
-- after Eject). Now they are hidden via transparency with the original value cached,
-- so toggling off or ejecting fully restores the pre-inject look.
state._accSetHidden = function(char, hide)
    if not char then return end
    pcall(function()
        for _, acc in ipairs(char:GetChildren()) do
            if acc:IsA("Accessory") then
                for _, p in ipairs(acc:GetDescendants()) do
                    if p:IsA("BasePart") then
                        if hide then
                            if state.AccT[p] == nil then state.AccT[p] = p.Transparency end
                            p.Transparency = 1
                        elseif state.AccT[p] ~= nil then
                            p.Transparency = state.AccT[p]
                            state.AccT[p] = nil
                        end
                    end
                end
            end
        end
    end)
end

local themes = {

    Dark = { Main = Color3.fromRGB(13, 13, 15), Sidebar = Color3.fromRGB(18, 18, 21), Content = Color3.fromRGB(23, 23, 27), Panel = Color3.fromRGB(31, 31, 37), Accent = Color3.fromRGB(232, 232, 240), AccentLight = Color3.fromRGB(40, 40, 47), Select = Color3.fromRGB(118, 128, 242), Text = Color3.fromRGB(226, 226, 233), Stroke = Color3.fromRGB(45, 45, 53), Outline = Color3.fromRGB(60, 60, 70) },

    ["Dark Blue"] = { Main = Color3.fromRGB(13, 13, 15), Sidebar = Color3.fromRGB(18, 18, 21), Content = Color3.fromRGB(23, 23, 27), Panel = Color3.fromRGB(31, 31, 37), Accent = Color3.fromRGB(88, 155, 255), AccentLight = Color3.fromRGB(40, 40, 47), Text = Color3.fromRGB(226, 226, 233), Stroke = Color3.fromRGB(45, 45, 53), Outline = Color3.fromRGB(60, 60, 70) },

    ["Dark Purple"] = { Main = Color3.fromRGB(13, 13, 15), Sidebar = Color3.fromRGB(18, 18, 21), Content = Color3.fromRGB(23, 23, 27), Panel = Color3.fromRGB(31, 31, 37), Accent = Color3.fromRGB(155, 110, 255), AccentLight = Color3.fromRGB(40, 40, 47), Text = Color3.fromRGB(226, 226, 233), Stroke = Color3.fromRGB(45, 45, 53), Outline = Color3.fromRGB(60, 60, 70) },

    ["Dark Red"] = { Main = Color3.fromRGB(13, 13, 15), Sidebar = Color3.fromRGB(18, 18, 21), Content = Color3.fromRGB(23, 23, 27), Panel = Color3.fromRGB(31, 31, 37), Accent = Color3.fromRGB(255, 95, 95), AccentLight = Color3.fromRGB(40, 40, 47), Text = Color3.fromRGB(226, 226, 233), Stroke = Color3.fromRGB(45, 45, 53), Outline = Color3.fromRGB(60, 60, 70) },

    ["Dark Green"] = { Main = Color3.fromRGB(13, 13, 15), Sidebar = Color3.fromRGB(18, 18, 21), Content = Color3.fromRGB(23, 23, 27), Panel = Color3.fromRGB(31, 31, 37), Accent = Color3.fromRGB(95, 220, 135), AccentLight = Color3.fromRGB(40, 40, 47), Text = Color3.fromRGB(226, 226, 233), Stroke = Color3.fromRGB(45, 45, 53), Outline = Color3.fromRGB(60, 60, 70) },

    ["Dark Orange"] = { Main = Color3.fromRGB(13, 13, 15), Sidebar = Color3.fromRGB(18, 18, 21), Content = Color3.fromRGB(23, 23, 27), Panel = Color3.fromRGB(31, 31, 37), Accent = Color3.fromRGB(255, 160, 80), AccentLight = Color3.fromRGB(40, 40, 47), Text = Color3.fromRGB(226, 226, 233), Stroke = Color3.fromRGB(45, 45, 53), Outline = Color3.fromRGB(60, 60, 70) },

    ["Dark Pink"] = { Main = Color3.fromRGB(13, 13, 15), Sidebar = Color3.fromRGB(18, 18, 21), Content = Color3.fromRGB(23, 23, 27), Panel = Color3.fromRGB(31, 31, 37), Accent = Color3.fromRGB(255, 120, 180), AccentLight = Color3.fromRGB(40, 40, 47), Text = Color3.fromRGB(226, 226, 233), Stroke = Color3.fromRGB(45, 45, 53), Outline = Color3.fromRGB(60, 60, 70) },

    ["Dark Cyan"] = { Main = Color3.fromRGB(13, 13, 15), Sidebar = Color3.fromRGB(18, 18, 21), Content = Color3.fromRGB(23, 23, 27), Panel = Color3.fromRGB(31, 31, 37), Accent = Color3.fromRGB(80, 215, 230), AccentLight = Color3.fromRGB(40, 40, 47), Text = Color3.fromRGB(226, 226, 233), Stroke = Color3.fromRGB(45, 45, 53), Outline = Color3.fromRGB(60, 60, 70) },

    -- v311: default palette (deep navy surfaces, blue-violet accent)
    Default = { Main = Color3.fromRGB(12, 12, 14), Sidebar = Color3.fromRGB(16, 16, 18), Content = Color3.fromRGB(19, 19, 22), Panel = Color3.fromRGB(26, 26, 30), Accent = Color3.fromRGB(150, 154, 164), AccentLight = Color3.fromRGB(38, 38, 44), Select = Color3.fromRGB(104, 106, 116), Text = Color3.fromRGB(228, 230, 242), Stroke = Color3.fromRGB(42, 42, 48), Outline = Color3.fromRGB(58, 58, 66) },

}


-- v379: shared neutral-gray highlight (selected tab + toggle ON track)
local _tabSelectColor = Color3.fromRGB(72, 72, 80)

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

local _UI_CLICK_SOUNDS = {
    ["Default"] = "rbxassetid://113397864512278",
    ["Roblox Click"] = "rbxasset://sounds/clickfast.wav",
    ["Switch"] = "rbxasset://sounds/switch.wav",
    ["Button"] = "rbxasset://sounds/button.wav",
    ["Pop"] = "rbxasset://sounds/pop.wav",
    ["Snap"] = "rbxasset://sounds/snap.wav",
    ["Electronic Ping"] = "rbxasset://sounds/electronicpingshort.wav",
    ["Page Turn"] = "rbxasset://sounds/pageturn.wav",
    ["Soft Tick"] = "rbxassetid://9120299506",
}
local _UI_CLICK_SOUND_NAMES = {
    "Default", "Roblox Click", "Switch", "Button", "Pop", "Snap", "Electronic Ping", "Page Turn", "Soft Tick"
}

local _hoverSound = Instance.new("Sound")
_hoverSound.SoundId = "rbxassetid://9120299506"
_hoverSound.Volume = 0.18
_hoverSound.PlaybackSpeed = 2.0
_hoverSound.Parent = services.SoundService

local _clickSound = Instance.new("Sound")
_clickSound.SoundId = _UI_CLICK_SOUNDS["Default"]
_clickSound.Volume = 0.35
_clickSound.Parent = services.SoundService

task.spawn(function()
    pcall(function() services.ContentProvider:PreloadAsync({_hoverSound, _clickSound}) end)
end)

local function _play(sound, dur)
    if not sound then return end
    -- v227: UI sounds are storm-gated - hover fires on every mouse move and
    -- PlayLocalSound goes through the hooked namecall, so during a C stack
    -- storm every hover meant one more overflow + one more F9 line
    local _stP = __ctnEnv.CTN_STORM_GET()
    if _stP and os.clock() < (_stP.t or 0) then return end
    sound:Stop()
    sound.TimePosition = 0
    services.SoundService:PlayLocalSound(sound)
    if dur then task.delay(dur, function()
        local _stD = __ctnEnv.CTN_STORM_GET()
        if _stD and os.clock() < (_stD.t or 0) then return end
        if sound.IsPlaying then sound:Stop() end
    end) end
end
local settings

local function _playHover()
    pcall(function()
        if type(settings) == "table" and settings.UISound and settings.UISound.Enabled == false then return end
        _play(_hoverSound, 0.12)
    end)
end
local function _playClick()
    pcall(function()
        if type(settings) == "table" and settings.UISound then
            if settings.UISound.Enabled == false then return end
            local preset = settings.UISound.Preset or "Default"
            local targetId = _UI_CLICK_SOUNDS[preset] or _UI_CLICK_SOUNDS["Default"]
            if _clickSound.SoundId ~= targetId then
                _clickSound.SoundId = targetId
            end
            _clickSound.Volume = settings.UISound.Volume or 0.35
        end
        local dur = (_clickSound.SoundId:sub(1, 10) == "rbxasset://") and 0.25 or 0.12
        _play(_clickSound, dur)
    end)
end

local oldGui = services.CoreGui:FindFirstChild("_ui")
if oldGui then oldGui:Destroy() end

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "_ui"
ScreenGui.ResetOnSpawn = false
ScreenGui.Parent = services.CoreGui

-- =====================================================================
-- v303: game profiles - Da Hood and Hood Customs. Both drive the same
-- MainEvent remote ("Shoot" / "Stomp"), so the resolver only needs a
-- fallback if the remote is renamed or nested. The first-inject picker
-- (below, after the UI is built) sets the profile; the Settings tab
-- can switch it live.
-- =====================================================================
state.GameProfiles = {
    DaHood = { name = "Da Hood", place = 2788229376, places = { 2788229376 } },
    HoodCustoms = { name = "Hood Customs", place = 9825515356, places = { 9825515356, 107141830880006, 138995385694035 }, gameId = 3634139746 },
}
state.GameProfile = nil
-- v390: auto-detect only - no manual picking anywhere
local _gameDetected = false
for _gid, _gdef in pairs(state.GameProfiles) do
    local _pid = tonumber(game.PlaceId)
    local _match = _pid ~= nil and _pid == _gdef.place
    if not _match and _gdef.places then
        for __, _p in ipairs(_gdef.places) do
            if _pid == _p then _match = true break end
        end
    end
    if not _match and _gdef.gameId and tonumber(game.GameId) == _gdef.gameId then _match = true end
    if _match then state.GameProfile = _gid _gameDetected = true end
end
state._detectedProfile = state.GameProfile
if not _gameDetected then
    -- v488: Da Hood copies (Das Hood / Der Hood / the rest) ship their own
    -- place ids but reuse the same MainEvent remote - any place with one
    -- loads the Da Hood compatibility profile instead of refusing to start
    -- v513: copies rename or relocate that remote, so look wider - exact
    -- MainEvent first (recursively), then any RemoteEvent with "main" in
    -- the name, retrying for up to 12s while slow copies finish loading.
    -- The result (or the refusal) always prints so it is visible in F9
    -- without debug mode.
    local _rem = nil
    for _try = 1, 12 do
        _rem = services.ReplicatedStorage:FindFirstChild("MainEvent", true)
        if not (_rem and _rem:IsA("RemoteEvent")) then
            for _, c in ipairs(services.ReplicatedStorage:GetDescendants()) do
                if c:IsA("RemoteEvent") and c.Name:lower():find("main", 1, true) then
                    _rem = c
                    break
                end
            end
        end
        if _rem and _rem:IsA("RemoteEvent") then break end
        task.wait(1)
    end
    if _rem and _rem:IsA("RemoteEvent") then
        state.GameProfile = "DaHood"
        state._detectedProfile = "DaHood"
        state._copyRemote = _rem
        state._isCopy = true
        _gameDetected = true
        VAVILON_LOG("[Vavilon] unknown place " .. tostring(game.PlaceId) .. " - copy remote '" .. _rem:GetFullName() .. "', Da Hood copy profile loaded, copy probe running")
        do
            -- v540: copy feature probe - the copy is read at load and the
            -- menu only shows the systems it actually has
            local _has = { skins = false, shop = false, armor = false, dances = false }
            local _stack = { services.Workspace, services.ReplicatedFirst, services.StarterGui, services.StarterPack, services.ReplicatedStorage }
            local _seen = 0
            local _deadline = os.clock() + 0.4
            while #_stack > 0 and _seen < 1500 and os.clock() < _deadline do
                local _cur = table.remove(_stack)
                _seen = _seen + 1
                local _nl = string.lower(tostring(_cur.Name))
                if not _has.skins and string.find(_nl, "skin", 1, true) then _has.skins = true end
                if not _has.shop and string.find(_nl, "shop", 1, true) then _has.shop = true end
                if not _has.armor and string.find(_nl, "armor", 1, true) then _has.armor = true end
                if not _has.dances and (string.find(_nl, "dance", 1, true) or string.find(_nl, "emote", 1, true)) then _has.dances = true end
                local _okKids, _kids = pcall(_cur.GetChildren, _cur)
                if _okKids and _kids then
                    for _, _ch in ipairs(_kids) do table.insert(_stack, _ch) end
                end
            end
            state._copyHas = _has
            pcall(function() VAVILON_LOG("[Vavilon] copy probe: skins=" .. tostring(_has.skins) .. " shop=" .. tostring(_has.shop) .. " armor=" .. tostring(_has.armor) .. " dances=" .. tostring(_has.dances) .. " (" .. _seen .. " nodes)") end)
            -- v542: silent mechanism probe - reads the copy's script sources
            -- at load, before the game-select menu. Captures the real MousePos
            -- command name, checks for mouse.Hit based aiming, and when
            -- neither mechanism is found silent is Unsupported right away.
            local _siReadN = 0
            local _siBcN = 0
            local _siCmd = nil
            local _siMouse = false
            local _siStomp = false
            local _siLoc = false
            local _siReload = nil
            local _siStack = { services.Workspace, services.ReplicatedFirst, services.StarterGui, services.StarterPack, services.ReplicatedStorage }
            local _siDeadline = os.clock() + 0.5
            while #_siStack > 0 and _siReadN < 300 and os.clock() < _siDeadline do
                local _sc = table.remove(_siStack)
                if _sc:IsA("LocalScript") or _sc:IsA("ModuleScript") then
                    local _okSrc, _src = pcall(function() return _sc.Source end)
                    local _txt = nil
                    if _okSrc and type(_src) == "string" and #_src > 0 then
                        _txt = _src
                    elseif type(getscriptbytecode) == "function" then
                        local _okBc, _bc = pcall(getscriptbytecode, _sc)
                        if _okBc and type(_bc) == "string" and #_bc > 0 then
                            _txt = _bc
                            _siBcN = _siBcN + 1
                        end
                    end
                    if _txt then
                        _siReadN = _siReadN + 1
                        local _low = string.lower(_txt)
                        if not _siCmd then
                            local _m = string.match(_txt, "[Uu]pdate[Mm]ouse[Pp]os[Uu]n[Ss]coped") or string.match(_txt, "[Uu]pdate[Mm]ouse[Pp]os") or string.match(_txt, "[Gg]et[Mm]ouse[Pp]os")
                            if _m then _siCmd = _m end
                        end
                        if string.find(_low, "mouse.hit", 1, true) or string.find(_low, "mousehit", 1, true) then _siMouse = true end
                        if string.find(_low, "stomp", 1, true) then _siStomp = true end
                        if string.find(_low, "getmouselocation", 1, true) then _siLoc = true end
                        if not _siReload then
                            local _r = string.match(_txt, "[Rr]eload")
                            if _r then _siReload = _r end
                        end
                    end
                end
                local _okKids2, _kids2 = pcall(_sc.GetChildren, _sc)
                if _okKids2 and _kids2 then
                    for _, _ch2 in ipairs(_kids2) do table.insert(_siStack, _ch2) end
                end
            end
            state._siStatic = _siReadN > 0
            state._siHasPackets = _siCmd ~= nil
            state._siHasMouse = _siMouse
            state._siHasLoc = _siLoc
            state._copyHas.stomp = _siStomp
            if _siCmd then state._hooklessCmd = _siCmd end
            if _siReload then state._reloadCmd = _siReload end
            if _siReadN > 0 and not _siCmd and not _siMouse then
                state._siUnsupported = true
            end
            if _siReadN > 0 then
                pcall(function() VAVILON_LOG("[Vavilon] silent probe: cmd=" .. tostring(_siCmd or "none") .. " mousehit=" .. tostring(_siMouse) .. " mouseloc=" .. tostring(_siLoc) .. " stomp=" .. tostring(_siStomp) .. " (read " .. _siReadN .. " scripts, " .. _siBcN .. " bytecode)" .. (state._siUnsupported and " - silent Unsupported" or "")) end)
            else
                pcall(function() VAVILON_LOG("[Vavilon] silent probe: script sources unreadable - silent detect will test live") end)
            end
        end
    else
        VAVILON_LOG("[Vavilon] unknown game (place " .. tostring(game.PlaceId) .. ") - no MainEvent-like remote found, nothing loaded")
        return
    end
end
state._mainRemoteOf = function()
    local rs = services.ReplicatedStorage
    local rem = rs:FindFirstChild("MainEvent", true)
    if rem then return rem end
    for _, c in ipairs(rs:GetDescendants()) do
        if c:IsA("RemoteEvent") and c.Name:lower():find("main", 1, true) then return c end
    end
    -- v514: copies may name the remote something else entirely; the v513
    -- detection already resolved it - reuse that instead of returning nil
    return state._copyRemote or nil
end
state._applyGameProfile = function(gid, silent)
    local gdef = state.GameProfiles[gid]
    if not gdef then return end
    state.GameProfile = gid
    state.GameRemote = state._mainRemoteOf()
    if not silent and state._toast then
        state._toast("Game: " .. gdef.name, themes[state.Current].Accent)
    end
    VAVILON_LOG("[Vavilon] game profile:", gdef.name, "(place " .. tostring(game.PlaceId) .. ")")
    return gdef
end
pcall(function() state._applyGameProfile(state.GameProfile, true) end)

-- v491: Hood Customs flags instant CFrame jumps ("invalid movement") and
-- locks weapons after a flag - every Vavilon teleport there moves in small
-- per-tick chunks that look like fast running instead. Da Hood is untouched.
state._safeTP = function(target, opts)
    local char = services.Players.LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if not (hrp and target and target.Position) then return false end
    if state.GameProfile ~= "HoodCustoms" then
        hrp.CFrame = target
        return true
    end
    local from = hrp.Position
    local to = target.Position
    local dist = (to - from).Magnitude
    if dist <= 14 or dist ~= dist then
        hrp.CFrame = target
        pcall(function() hrp.AssemblyLinearVelocity = Vector3.zero end)
        return true
    end
    if os.clock() >= (state._safeTPLogAt or 0) then
        state._safeTPLogAt = os.clock() + 5
        VAVILON_LOG("[Vavilon] safe TP: walking " .. string.format("%.0f", dist) .. " studs in chunks (HC movement check)")
    end
    local step = (opts and opts.step) or 6
    local dt = (opts and opts.dt) or 0.06
    local dir = (to - from) / dist
    local moved = 0
    while moved < dist do
        if state._killed or not hrp.Parent then return false end
        moved = moved + math.min(step, dist - moved)
        hrp.CFrame = CFrame.new(from + dir * moved)
        pcall(function() hrp.AssemblyLinearVelocity = Vector3.zero end)
        if moved < dist then task.wait(dt) end
    end
    return true
end

-- v326: the Hood Customs FEATURE LAYER is INLINED below - nothing is
-- fetched from GitHub anymore, so obfuscated builds keep working. It
-- runs ONLY after Hood Customs is picked (game-select card or the
-- Settings dropdown); Da Hood never runs it. It chains its own
-- silent-aim hook for the HC "GetMousePos" packet on top of the hook
-- installed below.
state._loadHcLayer = function()
    if state._hcLayerLoaded or state._hcLayerLoading then return end
    if state.GameProfile ~= "HoodCustoms" then return end
    state._hcLayerLoading = true
    local ok, err = pcall(function()
        getgenv().VAVILON_BRIDGE = { state = state, services = services, settings = settings }

        local okEnv, genv = pcall(function() return getgenv() end)
        if not okEnv or type(genv) ~= "table" then return end
        local BR = genv.VAVILON_BRIDGE
        if type(BR) ~= "table" or type(BR.state) ~= "table" or type(BR.services) ~= "table" or type(BR.settings) ~= "table" then
            dbg("bridge missing - layer not loaded")
            return
        end

        local hcState = BR.state
        local hcServices = BR.services
        local hcSettings = BR.settings
        local players = hcServices.Players
        local lp = players.LocalPlayer
        local camera = workspace.CurrentCamera

        local function dbg(...)
            if getgenv().VAVILON_DEBUG then
                local args = { ... }
                pcall(function() VAVILON_LOG("[Vavilon HC]", unpack(args)) end)
            end
        end

        dbg("layer loading (place " .. tostring(game.PlaceId) .. ")")

        local _lastTarget = nil

        local function getPing()
            local okP, v = pcall(function()
                local stats = game:GetService("Stats")
                local net = stats:FindFirstChild("Network")
                local item = net and net:FindFirstChild("ServerStatsItem")
                local ping = item and item:FindFirstChild("Data Ping")
                if ping then return math.max(ping:GetValue(), 0) end
                return 60
            end)
            if okP and type(v) == "number" then return v end
            return 60
        end

        local function isDowned(char)
            if not char then return true end
            local okD, res = pcall(function()
                local ko = char:FindFirstChild("K.O")
                if ko and ko:IsA("BoolValue") then return ko.Value end
                local be = char:FindFirstChild("BodyEffects")
                if be then
                    local k2 = be:FindFirstChild("K.O")
                    if k2 and k2:IsA("BoolValue") then return k2.Value end
                    local d = be:FindFirstChild("Dead")
                    if d and d:IsA("BoolValue") then return d.Value end
                end
                local hum = char:FindFirstChildOfClass("Humanoid")
                if hum then return hum.Health <= 0 end
                return true
            end)
            if okD then return res end
            return true
        end

        local function _hcClosestPart(char)
            local m = hcState._mouseViewportPosition()
            if not m then return nil end
            local mx, my = m.X, m.Y
            local cam = workspace.CurrentCamera
            if not cam then return nil end
            local closest, shortest = nil, math.huge
            for _, pName in ipairs({ "Head", "HumanoidRootPart", "UpperTorso", "Torso", "LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "RightUpperLeg", "RightLowerLeg", "RightFoot", "LeftUpperArm", "LeftLowerArm", "LeftHand", "RightUpperArm", "RightLowerArm", "RightHand" }) do
                local p = char:FindFirstChild(pName)
                if p then
                    local okV, vp = pcall(function() return cam:WorldToViewportPoint(p.Position) end)
                    if okV and vp and vp.Z > 0 then
                        local d = math.sqrt((vp.X - mx) ^ 2 + (vp.Y - my) ^ 2)
                        if d < shortest then shortest = d closest = p end
                    end
                end
            end
            return closest
        end

        local function aimPartOf(char)
            local okA, part = pcall(function()
                local want = (hcSettings.Silent and hcSettings.Silent.AimPart) or "Head"
                if want == "Closest Part" then
                    return _hcClosestPart(char) or char:FindFirstChild("Head") or char:FindFirstChild("HumanoidRootPart")
                elseif want == "Body" then
                    return char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso")
                elseif want == "Left Leg" then
                    return char:FindFirstChild("LeftUpperLeg") or char:FindFirstChild("LeftLeg")
                elseif want == "Right Leg" then
                    return char:FindFirstChild("RightUpperLeg") or char:FindFirstChild("RightLeg")
                elseif want == "Left Arm" then
                    return char:FindFirstChild("LeftUpperArm") or char:FindFirstChild("LeftArm")
                elseif want == "Right Arm" then
                    return char:FindFirstChild("RightUpperArm") or char:FindFirstChild("RightArm")
                end
                return char:FindFirstChild(want) or char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Head")
            end)
            if okA and part then return part end
            return nil
        end

        -- v407: the old form built a fresh RaycastParams and cast up to 6 rays
        -- for EVERY player on screen EVERY scan tick - with a wide FOV that
        -- meant hundreds of casts a second. Params are shared now (rebuilt
        -- only when own char / spectate changes) and every character result
        -- is cached: visible 0.08s, behind a wall 0.25s (v411: a stale "visible"
        -- for a target that ran behind cover meant silent aimed into the wall) - a blocked player
        -- costs one pass per 0.3s and is skipped before any target math.
        local _wallFilter = {}
        local _wallParams = nil
        local _wpMine, _wpSpec = nil, nil
        local _wallCache = {}
        -- v412: hot path (per player per scan tick) - a CTN_NO_VIRTUALIZE
        -- function literal runs native under LuaProtect/Centurion instead of
        -- as VM instructions, and gets the storm pcall wrapper in source mode
        local _hcWallClear; _hcWallClear = CTN_NO_VIRTUALIZE(function(part, c)
            local nowW = os.clock()
            local ent = _wallCache[c]
            if ent and nowW - ent[1] < (ent[2] and 0.08 or 0.25) then return ent[2] end
            if nowW - (hcState._hcWallCacheWipe or 0) > 10 then
                hcState._hcWallCacheWipe = nowW
                _wallCache = {}
                -- v411: drop the grown transparent-part exclude list too - it
                -- only ever grew (every transparent part hit was appended
                -- forever), and a huge FilterDescendantsInstances makes every
                -- raycast slower over time
                _wallFilter = {}
                _wallParams = nil
                _wpMine, _wpSpec = nil, nil
            end
            local okW, res = pcall(function()
                local cam = workspace.CurrentCamera
                if not cam then return false end
                local mine = lp.Character
                local _specPlr = hcState._hcSpectating
                local _specChar = _specPlr and _specPlr.Character
                if not _wallParams or _wpMine ~= mine or _wpSpec ~= _specChar then
                    _wpMine, _wpSpec = mine, _specChar
                    _wallFilter = { cam }
                    if mine then _wallFilter[#_wallFilter + 1] = mine end
                    -- v396: while spectating, the camera sits inside the
                    -- spectated player head - without filtering their
                    -- character out the wall ray hit THEIR body first and
                    -- every target flunked as behind a wall (silent was
                    -- inert the whole time Spectate was on)
                    if _specChar then _wallFilter[#_wallFilter + 1] = _specChar end
                    _wallParams = RaycastParams.new()
                    _wallParams.FilterType = Enum.RaycastFilterType.Exclude
                    _wallParams.FilterDescendantsInstances = _wallFilter
                end
                local rParams = _wallParams
                local filter = _wallFilter
                -- v370: skip fully transparent parts - Hood Customs streets the
                -- map with invisible barrier/decoration parts (Transparency 1),
                -- and the old single-ray form treated them as solid walls: far
                -- VISIBLE targets were flunked as behind a wall and the scan
                -- silently dropped them. Re-cast past every transparent part.
                local dir = part.Position - cam.CFrame.Position
                for _i = 1, 6 do
                    local hit = workspace:Raycast(cam.CFrame.Position, dir, rParams)
                    if not hit then return true end
                    if hit.Instance:IsDescendantOf(c) then return true end
                    local _wp = hit.Instance
                    local _wplr = nil
                    for _j = 1, 4 do
                        if not _wp then break end
                        _wplr = players:GetPlayerFromCharacter(_wp)
                        if _wplr then break end
                        _wp = _wp.Parent
                    end
                    if _wplr then
                        if hcState.PlayerTags and hcState.PlayerTags[_wplr.UserId] == "whitelist" then
                            return false
                        end
                        return false
                    end
                    local _blk = hit.Instance
                    if (_blk.Transparency or 0) >= 1 then
                        filter[#filter + 1] = _blk
                        rParams.FilterDescendantsInstances = filter
                    else
                        hcState._hcLastBlock = _blk.Name
                        return false
                    end
                end
                return false
            end)
            local _okW = okW and res or false
            _wallCache[c] = { nowW, _okW }
            return _okW
        end)

        local _hcPingTable = {
            { 200, 300, 0.18742 }, { 180, 195, 0.16779 }, { 140, 180, 0.16 }, { 110, 140, 0.15934 },
            { 105, 110, 0.138 }, { 90, 105, 0.136 }, { 80, 90, 0.134 }, { 70, 80, 0.131 },
            { 60, 70, 0.1229 }, { 50, 60, 0.1225 }, { 0, 50, 0.1256 },
        }
        local function _hcPrediction(s)
            if not s.AutoPrediction then return s.Prediction or 0 end
            local okP, ping = pcall(function()
                return game:GetService("Stats").Network.ServerStatsItem["Data Ping"]:GetValue()
            end)
            if not okP or type(ping) ~= "number" then return s.Prediction or 0 end
            for _, e in ipairs(_hcPingTable) do
                if ping >= e[1] and ping < e[2] then return e[3] end
            end
            return 0.1256
        end
        local _hcTrackRoot, _hcTrackPos, _hcTrackTime, _hcTrackVel = nil, nil, 0, Vector3.new()
        local function _hcTrackUpdate(root)
            if root ~= _hcTrackRoot or not root or not root.Parent then
                if root and root.Parent then
                    _hcTrackRoot = root
                    _hcTrackPos = root.Position
                    _hcTrackTime = os.clock()
                    _hcTrackVel = root.Velocity or Vector3.new()
                    if _hcTrackVel.Magnitude > 600 then _hcTrackVel = _hcTrackVel.Unit * 600 end
                    if _hcTrackVel.X ~= _hcTrackVel.X then _hcTrackVel = Vector3.new() end
                else
                    _hcTrackRoot = nil
                    _hcTrackVel = Vector3.new()
                end
                return _hcTrackVel
            end
            local now = os.clock()
            local dt = now - _hcTrackTime
            if dt >= 0.05 then
                local mv = (root.Position - _hcTrackPos) / dt
                if mv.Magnitude > 600 then mv = mv.Unit * 600 end
                if mv.X ~= mv.X then mv = Vector3.new() end
                -- v393: movement under the standstill floor is a stop or
                -- 1-2 tap jitter - zero the sample so the smoothed
                -- velocity never keeps ghost motion (it kept pointing
                -- where the target WAS after every stop/direction flip)
                if mv.Magnitude < 4 then mv = Vector3.new() end
                _hcTrackVel = _hcTrackVel + (mv - _hcTrackVel) * math.clamp(dt * 12, 0.4, 1)
                _hcTrackPos = root.Position
                _hcTrackTime = now
            end
            return _hcTrackVel
        end
        local _hcLeadPos; _hcLeadPos = CTN_NO_VIRTUALIZE(function(part, s)
            local pred = _hcPrediction(s)
            local root = (part.Parent and part.Parent:FindFirstChild("HumanoidRootPart")) or part
            local vel = _hcTrackUpdate(root)
            if vel.X ~= vel.X or vel.Y ~= vel.Y or vel.Z ~= vel.Z then vel = Vector3.new() end
            -- v393: a standing target (or one jittering under the
            -- standstill floor) gets NO lead at all - ping prediction
            -- only ever applies to real measured motion
            local _spd = vel.Magnitude
            if _spd < 4 then return part.Position end
            if not pred or pred == 0 then return part.Position end
            local scale = s.LeadScale or 1
            local lead = pred * scale
            if not s.AutoPrediction and s.FastLead then
                lead = lead * (1 + math.min(_spd, 600) / 200)
            end
            -- v421: slow walkers get proportionally less lead (same rule as
            -- the Da Hood path) - small steps are read in real time
            if _spd < 20 then lead = lead * math.max(_spd / 20, 0.25) end
            -- v393: never predict further ahead than 0.25s of motion
            if lead > 0.25 then lead = 0.25 end
            local yDamp = (math.abs(vel.Y) < 5) and 0 or 0.15
            local leadVel = Vector3.new(vel.X, vel.Y * yDamp, vel.Z)
            -- v421: hard 5-stud cap on the lead offset - real-time reading
            -- instead of guessing a fast runner's whole second ahead
            local _offH = leadVel * lead
            if _offH.Magnitude > 5 then _offH = _offH.Unit * 5 end
            return part.Position + _offH
        end)

        local _hcScanAt = 0
        local getHcAimPos; getHcAimPos = CTN_NO_VIRTUALIZE(function()
            local s = hcSettings.Silent
            local _camPriority = hcSettings.Camlock and hcSettings.Camlock.Enabled
                and (hcSettings.Camlock.Mode == "Always" or hcSettings.Camlock.Active == true or hcState._camlockActive == true)
            if _camPriority then return nil end
            if not s or not s.Enabled then
                local _nowI = os.clock()
                if _nowI - (hcState._hcInertDbgAt or 0) > 5 then
                    hcState._hcInertDbgAt = _nowI
                    dbg("silent inert: Enabled=" .. tostring(s and s.Enabled) .. " (toggle is OFF in the Silent tab)")
                end
                return nil
            end
            local _md = s.MaxDist or 0
            if _md <= 0 then _md = 500 end
            local _camHC = workspace.CurrentCamera
            local _originHC = _camHC and _camHC.CFrame.Position
            if s.Mode == "Hold" and not s.Active then
                local _nowI = os.clock()
                if _nowI - (hcState._hcInertDbgAt or 0) > 5 then
                    hcState._hcInertDbgAt = _nowI
                    dbg("silent inert: Mode=Hold and the bind (" .. tostring(s.Bind) .. ") is not held")
                end
                return nil
            end
            -- v396: Auto Target / Strafe - silent is forced onto the AT
            -- target, the cursor position is irrelevant (the same rule
            -- the Da Hood picker already used). The target arrives via
            -- state._hcAutoTarget (mirrored from _strafeTarget).
            do
                local _atPlr = hcState._hcAutoTarget
                if _atPlr and _atPlr ~= lp and _atPlr.Parent then
                    local _achar = _atPlr.Character
                    local _ahum = _achar and _achar:FindFirstChildOfClass("Humanoid")
                    local _atag = hcState.PlayerTags and hcState.PlayerTags[_atPlr.UserId] or nil
                    if _ahum and _ahum.Health > 0 and _atag ~= "whitelist" and not isDowned(_achar) then
                        local _apart = aimPartOf(_achar)
                        if _apart and _originHC and (_apart.Position - _originHC).Magnitude <= _md and (not s.Wall or _hcWallClear(_apart, _achar)) then
                            _lastTarget = _atPlr
                            local _apos = _hcLeadPos(_apart, s)
                            if _apos.X ~= _apos.X or _apos.Y ~= _apos.Y or _apos.Z ~= _apos.Z then _lastTarget = nil return nil end
                            if math.abs(_apos.X) + math.abs(_apos.Y) + math.abs(_apos.Z) > 1e7 then _lastTarget = nil return nil end
                            return _apos
                        end
                    end
                end
            end
            local nowG = os.clock()
            if not (nowG - _hcScanAt > 0.15 or not (_lastTarget and _lastTarget.Parent)) then
                -- v488: a sticky NON-priority target must not survive a
                -- priority/autotarget player entering the FOV - shots kept
                -- going at a "none" standing right next to the priority one
                local _stag = (hcState.PlayerTags and _lastTarget.UserId) and hcState.PlayerTags[_lastTarget.UserId] or nil
                if s.PriorityOnly or not (_stag == "priority" or _stag == "autotarget") then
                    local _priIn = false
                    for _, _pp in ipairs(players:GetPlayers()) do
                        if _pp ~= lp then
                            local _ptag = hcState.PlayerTags and hcState.PlayerTags[_pp.UserId] or nil
                            if _ptag == "priority" or _ptag == "autotarget" then
                                local _pc = _pp.Character
                                local _ppart = _pc and _pc.Parent and aimPartOf(_pc) or nil
                                if _ppart then
                                    local _okP, _spP = pcall(function()
                                        local _camP = workspace.CurrentCamera
                                        return _camP and _camP:WorldToViewportPoint(_ppart.Position) or nil
                                    end)
                                    if _okP and _spP and _spP.Z > 0 then
                                        local _mP = hcState._mouseViewportPosition()
                                        local _dP = _mP and math.sqrt((_spP.X - _mP.X) ^ 2 + (_spP.Y - _mP.Y) ^ 2) or 0
                                        if _dP <= (s.FOV or 1000) then _priIn = true break end
                                    end
                                end
                            end
                        end
                    end
                    if _priIn then
                        _lastTarget = nil
                        _hcScanAt = 0
                    end
                end
                local c = _lastTarget and _tagOf(_lastTarget) ~= "whitelist" and _lastTarget.Character
                local part = c and c.Parent and aimPartOf(c) or nil
                if part then
                    local okV, sp = pcall(function()
                        local cam = workspace.CurrentCamera
                        return cam and cam:WorldToViewportPoint(part.Position) or nil
                    end)
                    if okV and sp and sp.Z > 0 then
                        local m0 = hcState._mouseViewportPosition()
                        local d0 = m0 and math.sqrt((sp.X - m0.X) ^ 2 + (sp.Y - m0.Y) ^ 2) or 0
                        local fov0 = s.FOV or 1000
                        if d0 <= fov0 and (part.Position - cam.CFrame.Position).Magnitude <= _md and (not s.Wall or _hcWallClear(part, c)) then
                            local pos = _hcLeadPos(part, s)
                            if pos.X ~= pos.X or pos.Y ~= pos.Y or pos.Z ~= pos.Z then _lastTarget = nil return nil end
                            if math.abs(pos.X) + math.abs(pos.Y) + math.abs(pos.Z) > 1e7 then _lastTarget = nil return nil end
                            return pos
                        end
                    end
                end
                _lastTarget = nil
                _hcScanAt = 0
            end
            _hcScanAt = nowG
            do
                local _nowE = os.clock()
                if _nowE - (hcState._hcEntryDbgAt or 0) > 5 then
                    hcState._hcEntryDbgAt = _nowE
                    dbg("full scan entry: players=" .. #players:GetPlayers())
                end
            end
            local okM, mouse = pcall(function() return hcState._mouseViewportPosition() end)
            if not okM or not mouse then
                dbg("full scan exit: GetMouse pcall failed")
                return nil
            end
            local mx, my = mouse.X, mouse.Y
            local fov = (s.FOV or 1000)
            local cam = workspace.CurrentCamera
            if not cam then return nil end

            local bestPart, bestDist, bestPlr
            -- v395: priority/autotarget targets live in their own bucket
            -- and always win over non-priority ones (same rule the Da
            -- Hood picker already uses) - before, with PriorityOnly off,
            -- selection was pure nearest-to-crosshair and a priority
            -- player inside the FOV was ignored
            local bestPriPart, bestPriDist, bestPriPlr
            for _, plr in ipairs(players:GetPlayers()) do
                if plr ~= lp then
                    local okT = pcall(function()
                        local c = plr.Character
                        if not (c and c.Parent) then return end
                        local hum = c:FindFirstChildOfClass("Humanoid")
                        if not hum or hum.Health <= 0 then return end
                        local _ptag = hcState.PlayerTags and hcState.PlayerTags[plr.UserId] or nil
                        if _ptag == "whitelist" then return end
                        if s.PriorityOnly and _ptag ~= "priority" and _ptag ~= "autotarget" then return end
                        if isDowned(c) then return end
                        local part = aimPartOf(c)
                        if not part then return end
                        local sp, onScreen = cam:WorldToViewportPoint(part.Position)
                        if not onScreen or sp.Z <= 0 then return end
                        local d = math.sqrt((sp.X - mx) ^ 2 + (sp.Y - my) ^ 2)
                        if d > fov then return end
                        local _wd = (part.Position - cam.CFrame.Position).Magnitude
                        -- v398: dead/removed characters can report astronomically
                        -- far positions (the dist=1400000000 lines in F9) - they
                        -- passed the screen-space FOV test and got picked, then
                        -- flunked the lead sanity check. Reject them here so a
                        -- real target can win the scan instead.
                        if _wd > 5000 then
                            local _nowF = os.clock()
                            if _nowF - (hcState._hcFarDbgAt or 0) > 1 then
                                hcState._hcFarDbgAt = _nowF
                                dbg("silent target rejected (broken pos): " .. plr.Name .. " world dist=" .. string.format("%.0f", _wd))
                            end
                            return
                        end
                        if _wd > _md then return end
                        if s.Wall and not _hcWallClear(part, c) then
                            local _nowW = os.clock()
                            if _nowW - (hcState._hcWallDbgAt or 0) > 3 then
                                hcState._hcWallDbgAt = _nowW
                                dbg("wall check blocked " .. plr.Name .. " on part " .. tostring(hcState._hcLastBlock))
                            end
                            return
                        end
                        if _ptag == "priority" or _ptag == "autotarget" then
                            if not bestPriDist or d < bestPriDist then
                                bestPriDist = d
                                bestPriPart = part
                                bestPriPlr = plr
                            end
                        elseif not bestDist or d < bestDist then
                            bestDist = d
                            bestPart = part
                            bestPlr = plr
                        end
                    end)
                    if not okT then dbg("target scan error") end
                end
            end
            if bestPriPart then
                bestDist, bestPart, bestPlr = bestPriDist, bestPriPart, bestPriPlr
            end
            if not bestPart then
                local _nowN = os.clock()
                if _nowN - (hcState._hcNoneDbgAt or 0) > 2 then
                    hcState._hcNoneDbgAt = _nowN
                    dbg("silent scan: no target - FOV=" .. tostring(fov) .. " maxDist=" .. tostring(s.MaxDist or 0) .. " wall=" .. tostring(s.Wall) .. " knock=" .. tostring(s.Knock) .. " prioOnly=" .. tostring(s.PriorityOnly))
                end
                _lastTarget = nil return nil
            end
            _lastTarget = bestPlr
            do
                local _nowP = os.clock()
                if _nowP - (hcState._hcPickDbgAt or 0) > 3 then
                    hcState._hcPickDbgAt = _nowP
                    dbg("silent target: " .. bestPlr.Name .. " dist=" .. string.format("%.0f", (bestPart.Position - cam.CFrame.Position).Magnitude) .. " fovPx=" .. string.format("%.0f", bestDist) .. " FOV=" .. tostring(fov) .. " maxDist=" .. tostring(s.MaxDist or 0))
                end
            end

            local pos = _hcLeadPos(bestPart, s)
            if pos.X ~= pos.X or pos.Y ~= pos.Y or pos.Z ~= pos.Z then _lastTarget = nil return nil end
            if math.abs(pos.X) + math.abs(pos.Y) + math.abs(pos.Z) > 1e7 then _lastTarget = nil return nil end
            return pos
        end)

        local function _writeOwnMousePos(pos)
            if not pos then return end
            pcall(function()
                local c = lp.Character
                local be = c and c:FindFirstChild("BodyEffects")
                local mp = be and be:FindFirstChild("MousePos")
                if mp and mp:IsA("Vector3Value") then mp.Value = pos end
            end)
        end

        local _cmdSeen = {}
        local _shootDumps = 0
        -- v404: hooks are PER-INSTANCE now - the genv flag survived
        -- re-injects, so every re-execution skipped the hook install AND
        -- the scan loop with it (the whole silent engine never started;
        -- the previous instance hooks stay chained but are passive)
        local _hooksFresh = true

        if _hooksFresh and not hcState._hcSilentHooked then
            pcall(function()
                local mt = getrawmetatable(game)
                local old = mt.__namecall
                setreadonly(mt, false)
                -- v414: plain closure again - v412 wrapped it in CTN and
                -- moved _restore inside the MainEvent branch, but the hook has
                -- a SECOND return path after the branch: on every non-MainEvent
                -- namecall _restore() was a nil call and the game flooded
                -- "attempt to call a nil value" (the v413 freeze)
                mt.__namecall = function(self, ...)
                    local okC, method = pcall(getnamecallmethod)
                    local _restore = function()
                        if okC and type(setnamecallmethod) == "function" then pcall(setnamecallmethod, method) end
                    end
                    local _isMain = okC and (method == "FireServer" or method == "InvokeServer") and typeof(self) == "Instance" and self.Name == "MainEvent"
                    if _isMain then
                        local args = { ... }
                        local cmd = args[1]
                        if type(cmd) == "string" then
                            if cmd == "ResetNewChar" and (hcState._rnDumps or 0) < 6 then
                                hcState._rnDumps = (hcState._rnDumps or 0) + 1
                                pcall(function()
                                    local _parts = {}
                                    for _ai = 1, math.min(#args, 6) do
                                        _parts[_ai] = typeof(args[_ai]) .. "(" .. tostring(args[_ai]) .. ")"
                                    end
                                    dbg("ResetNewChar packet [" .. method .. "]: " .. table.concat(_parts, ", "))
                                end)
                            end
                            if not _cmdSeen[cmd] then
                                _cmdSeen[cmd] = true
                                dbg("cmd:", cmd, "(" .. tostring(typeof(args[2])) .. ")")
                            end
                            -- v400: K.O flow dump - while OUR character is knocked, log
                            -- every distinct MainEvent command the GAME sends (our own
                            -- anti-stomp fires are tagged and skipped). The reset
                            -- packets we fire are ignored, so the real respawn must go
                            -- through some other packet - this finds it.
                            if state._koFlowSeen and os.clock() < (state._koFlowUntil or 0)
                                and not state._koFlowSeen[cmd]
                                and os.clock() - (state._selfFireAt or 0) > 0.25 then
                                state._koFlowSeen[cmd] = true
                                pcall(function()
                                    local _parts = {}
                                    for _ai = 2, math.min(#args, 5) do
                                        local _vA = args[_ai]
                                        local _tA = typeof(_vA)
                                        if _tA == "Instance" then _parts[#_parts + 1] = "Instance(" .. _vA.Name .. ")"
                                        elseif _tA == "table" then _parts[#_parts + 1] = "table"
                                        elseif _tA == "Vector3" then _parts[#_parts + 1] = "Vector3"
                                        else _parts[#_parts + 1] = _tA .. "(" .. tostring(_vA) .. ")" end
                                    end
                                    -- v405: ALWAYS printed - this dump is the only way to find the real respawn packet, a few lines per knock
                                    VAVILON_LOG("[Vavilon HC] K.O flow packet: " .. cmd .. " [" .. method .. "]" .. (#_parts > 0 and " " .. table.concat(_parts, ", ") or ""))
                                end)
                            end
                        end
                        if cmd == "Shoot" and _shootDumps < 3 then
                            _shootDumps = _shootDumps + 1
                            local _nD = select("#", ...)
                            pcall(function()
                                local function _one(v)
                                    local t = typeof(v)
                                    if t == "Vector3" then
                                        return "Vector3(" .. string.format("%.1f,%.1f,%.1f", v.X, v.Y, v.Z) .. ")"
                                    elseif t == "CFrame" then
                                        local p2 = v.Position
                                        return "CFrame(" .. string.format("%.1f,%.1f,%.1f", p2.X, p2.Y, p2.Z) .. ")"
                                    elseif t == "Instance" then
                                        return "Instance(" .. v.Name .. ")"
                                    elseif t == "EnumItem" then
                                        return "Enum(" .. tostring(v) .. ")"
                                    elseif t == "table" then
                                        return "table"
                                    else
                                        return t .. "(" .. tostring(v) .. ")"
                                    end
                                end
                                local parts = {}
                                for i = 1, _nD do
                                    parts[#parts + 1] = "arg" .. i .. "=" .. _one(args[i])
                                end
                                dbg("Shoot packet dump #" .. _shootDumps .. ": " .. table.concat(parts, ", "))
                                local function _dumpTbl(t, path, depth)
                                    if depth > 3 then return end
                                    local entries = {}
                                    for k, v in pairs(t) do
                                        entries[#entries + 1] = tostring(k) .. "=" .. _one(v)
                                    end
                                    dbg("Shoot " .. path .. " table [" .. (#entries > 0 and table.concat(entries, ", ") or "empty") .. "]")
                                    if depth < 3 then
                                        for k, v in pairs(t) do
                                            if typeof(v) == "table" then
                                                _dumpTbl(v, path .. "." .. tostring(k), depth + 1)
                                            end
                                        end
                                    end
                                end
                                for i = 1, _nD do
                                    if typeof(args[i]) == "table" then
                                        _dumpTbl(args[i], "arg" .. i, 1)
                                    end
                                end
                            end)
                        end
                        if cmd == "Stomp" and (hcState._stompDumps or 0) < 2 then
                            hcState._stompDumps = (hcState._stompDumps or 0) + 1
                            local _nS = select("#", ...)
                            local _stompArgs = { ... }
                            pcall(function()
                                local _parts = {}
                                for i = 1, _nS do
                                    local v = _stompArgs[i]
                                    local t = typeof(v)
                                    if t == "Vector3" then _parts[#_parts + 1] = "arg" .. i .. "=Vector3(" .. string.format("%.1f,%.1f,%.1f", v.X, v.Y, v.Z) .. ")"
                                    elseif t == "Instance" then _parts[#_parts + 1] = "arg" .. i .. "=Instance(" .. v.Name .. ")"
                                    elseif t == "table" then
                                        local _f = {}
                                        for k2, v2 in pairs(v) do _f[#_f + 1] = tostring(k2) .. "=" .. tostring(v2) end
                                        _parts[#_parts + 1] = "arg" .. i .. "=table[" .. table.concat(_f, ", ") .. "]"
                                    else _parts[#_parts + 1] = "arg" .. i .. "=" .. t .. "(" .. tostring(v) .. ")" end
                                end
                                dbg("Stomp packet dump: " .. table.concat(_parts, ", "))
                            end)
                        end
                        if cmd == "Shoot" and typeof(args[2]) == "table" then
                            pcall(function()
                                local pkt = args[2]
                                local okA, pos = pcall(getHcAimPos)
                                local _curPart, _curPos
                                if _lastTarget and _lastTarget.Character then
                                    local _cp = aimPartOf(_lastTarget.Character)
                                    if _cp then _curPart = _cp _curPos = _cp.Position end
                                end
                                if false and type(pkt.HITS) == "table" then
                                    if next(pkt.HITS) ~= nil then
                                        if not hcState._hcHitsSample then
                                            local function _copy(t)
                                                local c = {}
                                                for k, v in pairs(t) do
                                                    if typeof(v) == "table" then c[k] = _copy(v) else c[k] = v end
                                                end
                                                return c
                                            end
                                            hcState._hcHitsSample = _copy(pkt.HITS)
                                            pcall(function()
                                                local _s1 = pkt.HITS[1]
                                                if typeof(_s1) == "table" then
                                                    local _partKey, _partPos
                                                    for k, v in pairs(_s1) do
                                                        if typeof(v) == "Instance" and v:IsA("BasePart") then _partKey = k _partPos = v.Position end
                                                    end
                                                    if _partKey then
                                                        local _posKeys = {}
                                                        for k, v in pairs(_s1) do
                                                            if typeof(v) == "Vector3" and (v - _partPos).Magnitude < 4 then _posKeys[#_posKeys + 1] = k end
                                                        end
                                                        hcState._hcHitsPartKey = _partKey
                                                        hcState._hcHitsPosKeys = _posKeys
                                                    end
                                                end
                                                local _fmt1 = function(v)
                                                    local t = typeof(v)
                                                    if t == "Vector3" then return string.format("Vector3(%.1f,%.1f,%.1f)", v.X, v.Y, v.Z)
                                                    elseif t == "Instance" then return "Instance(" .. v.Name .. ")"
                                                    elseif t == "table" then return "table"
                                                    else return t .. "(" .. tostring(v) .. ")" end
                                                end
                                                if typeof(_s1) == "table" then
                                                    local _fields = {}
                                                    for k, v in pairs(_s1) do _fields[#_fields + 1] = tostring(k) .. "=" .. _fmt1(v) end
                                                    dbg("HITS entry: [" .. (#_fields > 0 and table.concat(_fields, ", ") or "empty") .. "]")
                                                end
                                                dbg("HITS sample captured (part=" .. tostring(hcState._hcHitsPartKey) .. ", posKeys=" .. tostring(hcState._hcHitsPosKeys and #hcState._hcHitsPosKeys or 0) .. ")")
                                            end)
                                        end
                                    elseif okA and pos and _curPart and _curPos then
                                        local _srcS = hcState._hcHitsSample
                                        if _srcS then
                                            local function _isPosKey(k)
                                                local _pk = hcState._hcHitsPosKeys
                                                if not _pk then return false end
                                                for _, _n in ipairs(_pk) do if _n == k then return true end end
                                                return false
                                            end
                                            local function _fill(t)
                                                local c = {}
                                                for k, v in pairs(t) do
                                                    if typeof(v) == "table" then c[k] = _fill(v)
                                                    elseif typeof(v) == "Instance" and v:IsA("BasePart") then c[k] = _curPart
                                                    elseif typeof(v) == "Instance" and v:IsA("Model") then c[k] = _lastTarget.Character
                                                    elseif typeof(v) == "Vector3" and _isPosKey(k) then c[k] = _curPos
                                                    elseif type(v) == "string" and players:FindFirstChild(v) then c[k] = _lastTarget.Name
                                                    else c[k] = v end
                                                end
                                                return c
                                            end
                                            pkt.HITS[1] = _fill(_srcS)
                                            hcState._hcFillPrints = (hcState._hcFillPrints or 0) + 1
                                            if hcState._hcFillPrints <= 3 then
                                                pcall(function()
                                                    local _f2 = {}
                                                    for k2, v2 in pairs(_srcS) do
                                                        if typeof(v2) == "table" then
                                                            local _f3 = {}
                                                            for k3, v3 in pairs(v2) do _f3[#_f3 + 1] = tostring(k3) .. "=" .. tostring(v3) end
                                                            _f2[#_f2 + 1] = tostring(k2) .. "=table[" .. table.concat(_f3, ", ") .. "]"
                                                        else
                                                            _f2[#_f2 + 1] = tostring(k2) .. "=" .. tostring(v2)
                                                        end
                                                    end
                                                    dbg("HITS sample structure: [" .. table.concat(_f2, ", ") .. "]")
                                                end)
                                            end
                                        else
                                            pkt.HITS[1] = { PART = _curPart, POSITION = _curPos, MODEL = _lastTarget.Character, PELLET = 1 }
                                            if _shootDumps <= 5 then
                                                dbg("HITS filled (guessed structure) for " .. _lastTarget.Name)
                                            end
                                        end
                                    end
                                end
                                local _tgtPos = _curPos or (okA and pos) or nil
                                if false and _tgtPos and pkt.AIM then
                                    if _shootDumps <= 3 then
                                        pcall(function()
                                            dbg("Shoot AIM rewrite: " .. string.format("%.1f,%.1f,%.1f", pkt.AIM.X, pkt.AIM.Y, pkt.AIM.Z) .. " -> " .. string.format("%.1f,%.1f,%.1f", _tgtPos.X, _tgtPos.Y, _tgtPos.Z))
                                        end)
                                    end
                                    pkt.AIM = _tgtPos
                                    _writeOwnMousePos(_tgtPos)
                                    if _shootDumps <= 5 then
                                        pcall(function()
                                            local rp = RaycastParams.new()
                                            rp.FilterType = Enum.RaycastFilterType.Exclude
                                            local mine = lp.Character
                                            if mine then rp.FilterDescendantsInstances = { mine } end
                                            local dir = pkt.AIM - pkt.ORIGIN
                                            local hit = workspace:Raycast(pkt.ORIGIN, dir, rp)
                                            local wplr = nil
                                            if hit then
                                                local wp = hit.Instance
                                                for _i = 1, 5 do
                                                    if not wp then break end
                                                    wplr = players:GetPlayerFromCharacter(wp)
                                                    if wplr then break end
                                                    wp = wp.Parent
                                                end
                                            end
                                            local hitsEmpty = "n/a"
                                            if type(pkt.HITS) == "table" then
                                                hitsEmpty = (next(pkt.HITS) == nil) and "EMPTY" or "filled"
                                            end
                                            dbg("Shoot ray check: " .. (hit and ("would hit " .. hit.Instance.Name .. " plr=" .. (wplr and wplr.Name or "none")) or "MISS") .. " | HITS=" .. hitsEmpty .. " | silentTarget=" .. (_lastTarget and _lastTarget.Name or "none"))
                                        end)
                                    end
                                end
                            end)
                        end
                        _restore()
                        return old(self, ...)
                    end
                    _restore()
                    return old(self, ...)
                end
                setreadonly(mt, true)
                hcState._hcSilentHooked = true
                getgenv().VAVILON_HC_UNHOOK = function()
                    pcall(function()
                        setreadonly(mt, false)
                        mt.__namecall = old
                        setreadonly(mt, true)
                    end)
                    hcState._hcSilentHooked = false
                end
                dbg("GetMousePos hook installed (chained)")
            end)
            if not hcState._hcSilentHooked then
                dbg("namecall hook FAILED - executor without metatable access?")
            end
        end

        hcState.HcLayer = true
        local _camGen = (hcState._hcLayerGen or 0) + 1
        hcState._hcLayerGen = _camGen
        task.spawn(function()
            while hcState._hcLayerGen == _camGen and not hcState._killed do
                pcall(function()
                    if not camera.Parent then camera = workspace.CurrentCamera end
                end)
                task.wait(2)
            end
        end)

        -- Mouse.Hit spoof: the proven Hood Customs silent method - the
        -- game reads Mouse.Hit client-side and builds its own packet, so
        -- spoofing the read covers every packet name (GetMousePos,
        -- UpdateMousePos, anything else).
        if _hooksFresh and not hcState._hcMouseHooked and type(hookmetamethod) == "function" then
            pcall(function()
                local hcMouse = lp:GetMouse()
                local _scanPos, _scanAt, _scanGoodAt = nil, 0, 0
                local _scanScreenX, _scanScreenY = nil, nil
                local _scanInset = 36
                pcall(function()
                    local _gi = hcServices.GuiService:GetGuiInset()
                    _scanInset = (_gi and _gi.Y) or 36
                end)
                local _inRefresh = false
                local function _refreshPos()
                    if _inRefresh then return end
                    _inRefresh = true
                    pcall(function()
                        _scanAt = os.clock()
                        local okP, pos = pcall(getHcAimPos)
                        -- v413: a failed scan tick (target 1 tick behind a
                        -- wall, mid-respawn, off screen for a frame) used to
                        -- nil the aim instantly and the shot went from the
                        -- real mouse - hold the last good position for the
                        -- same 0.5s window the Hit hook already tolerates
                        if okP and pos then
                            _scanPos = pos
                            _scanGoodAt = _scanAt
                        elseif not _scanPos or _scanAt - _scanGoodAt > 0.5 then
                            _scanPos = nil
                        end
                        local _nowR = os.clock()
                        if _nowR - (hcState._hcRefDbgAt or 0) > 5 then
                            hcState._hcRefDbgAt = _nowR
                            dbg("refresh: ok=" .. tostring(okP) .. " posSet=" .. tostring(pos ~= nil) .. " err=" .. (okP and "-" or tostring(pos):sub(1, 120)))
                        end
                        if false then _writeOwnMousePos(_scanPos) end
                        hcState._hcHitTarget = (_scanPos and _lastTarget) and { plr = _lastTarget, t = os.clock() } or nil
                        _scanScreenX, _scanScreenY = nil, nil
                    end)
                    _inRefresh = false
                end
                task.spawn(function()
                    local _loopDbgAt = 0
                    while hcState._hcLayerGen == _camGen and not hcState._killed do
                        task.wait(0.05)
                        pcall(_refreshPos)
                        local _nowL = os.clock()
                        if _nowL - _loopDbgAt > 5 then
                            _loopDbgAt = _nowL
                            local _sL = hcSettings.Silent
                            dbg("scan loop alive: enabled=" .. tostring(_sL and _sL.Enabled) .. " mode=" .. tostring(_sL and _sL.Mode) .. " active=" .. tostring(_sL and _sL.Active) .. " aimCaptured=" .. tostring(_scanPos ~= nil))
                        end
                    end
                end)
                local oldIndex
                local _idxImpl = function(self, idx)
                    -- v384: a single clock read per hook call (this hook runs
                    -- for every property read on any instance)
                    local _nowIdx
                    if self == hcMouse then
                        _nowIdx = os.clock()
                        if _nowIdx - _scanAt > 0.05 then pcall(_refreshPos) end
                    end
                    if self == hcMouse and _scanPos and (_nowIdx or os.clock()) - _scanAt < 0.5 then
                        if idx == "Hit" then
                            local _hp = _lastTarget and _lastTarget.Character and aimPartOf(_lastTarget.Character) or nil
                            if _hp then return _hp.CFrame.Rotation + _scanPos end
                            return CFrame.new(_scanPos)
                        -- v381/v393: Mouse.X/Y are NOT spoofed - that dragged
                        -- the crosshair onto the target (visible aimbot).
                        -- The shot itself is covered by the Hit/UnitRay spoof
                        -- below; accuracy comes from the velocity-aware lead
                        -- in _hcLeadPos instead.
                        elseif idx == "UnitRay" then
                            local cam = workspace.CurrentCamera
                            if cam then
                                local origin = cam.CFrame.Position
                                local dir = _scanPos - origin
                                local m = dir.Magnitude
                                if m > 0.001 then
                                    return Ray.new(origin, dir / m)
                                end
                            end
                        end
                    end
                    return oldIndex(self, idx)
                end
                local _okNC2, _idxHook = pcall(newcclosure, _idxImpl)
                _idxHook = (_okNC2 and _idxHook) or _idxImpl
                oldIndex = hookmetamethod(game, "__index", _idxHook)
                hcState._hcMouseHooked = true
                local _prevUnhook = getgenv().VAVILON_HC_UNHOOK
                getgenv().VAVILON_HC_UNHOOK = function()
                    pcall(function() hookmetamethod(game, "__index", oldIndex) end)
                    hcState._hcMouseHooked = false
                    if _prevUnhook then pcall(_prevUnhook) end
                end
                dbg("Mouse.Hit hook installed")
            end)
            if not hcState._hcMouseHooked then
                dbg("Mouse.Hit hook FAILED")
            end
        end
        if _hooksFresh and (hcState._hcSilentHooked or hcState._hcMouseHooked) then
            genv.VAVILON_HC_HOOKS_DONE = true
        end

        dbg("Hood Customs layer loaded")
        dbg("layer loaded (place " .. tostring(game.PlaceId) .. ") - diagnostics ON")
        hcState._hcDiagSelfDump = function()
            pcall(function()
                local c = lp.Character
                if not c then return end
                local be = c:FindFirstChild("BodyEffects")
                local names = {}
                if be then
                    for _, v in ipairs(be:GetChildren()) do
                        table.insert(names, v.Name .. (v:IsA("BoolValue") and ("=" .. tostring(v.Value)) or ""))
                    end
                end
                dbg("self dump: BodyEffects " .. (be and ("[" .. table.concat(names, ", ") .. "]") or "MISSING"))
            end)
            pcall(function()
                local re = {}
                for _, v in ipairs(game:GetService("ReplicatedStorage"):GetDescendants()) do
                    if v:IsA("RemoteEvent") and #re < 30 then table.insert(re, v:GetFullName()) end
                end
                dbg("remotes: " .. (#re > 0 and table.concat(re, " | ") or "none"))
            end)
        end
        task.delay(10, function()
            pcall(function() if hcState._hcDiagSelfDump then hcState._hcDiagSelfDump() end end)
        end)
        if hcState._toast then
            pcall(function() hcState._toast("Hood Customs layer loaded") end)
        end
    end)
    state._hcLayerLoading = false
    if ok then
        state._hcLayerLoaded = true
    else
        VAVILON_LOG("[Vavilon] HC layer error:", tostring(err):sub(1, 140))
        pcall(function() if state._toast then state._toast("Hood Customs layer error", Color3.fromRGB(255, 80, 80)) end end)
    end
end

local function _defaultSettings()
    return {
    Silent = { Enabled = false, Mode = "Always", Active = false, Bind = "B", FOV = 1000, MaxDist = 500, Spread = 100, Wall = false, Knock = false, Live = true, AimPart = "Head", ShowCircle = false, Prediction = 0, PredictionEnabled = true, PredictionX = 1, PredictionY = 1, PredictionZ = 1, AutoPrediction = false, PriorityOnly = false, FastLead = false, VoidTarget = false, Hookless = state._isCopy, LeadScale = 1, AutoShoot = false },
    Camlock = {
        Enabled = false, ToggleKey = "C", Mode = "Toggle", AutoToggle = false,
        HitPart = "HumanoidRootPart", EasingStyle = "Quad", EasingDirection = "Out",
        FOVRadius = 150, ShowCircle = false, ClosestPointMode = "Default", ClosestPointScale = 0,
        Smooth = 0, PullStrengthEnabled = false, PullStrengthBase = 0, PullStrengthMove = 0,
        PredictionEnabled = false, PredictionX = 0, PredictionY = 0, PredictionZ = 0,
        MaxDistance = 250,
        Conditions = { ForceField = false, Visible = false, Carried = false, Knocked = false, SelfKnocked = false },
    },
    TriggerBot = { Enabled = false, Mode = "Always", Active = false, FOV = 60, ShowCircle = false, Delay = 0.25, MaxDistance = 500, Bind = "V" },
    RapidFire = { Enabled = false, Floor = 0.05 },
    Resolver = { Enabled = true, Forgiveness = 10, Refresh = 1.5 },
    Strafe = { Enabled = false, Bind = "G", Radius = 45, Height = 10, Speed = 40, SelectRadius = 400, Random = false, RandBind = "H", RandSelect = 3000, RandRadius = 45, RandSpeed = 60 },
    HitSounds = { Enabled = false, Sound = "Bubble", Volume = 5 },
    HitEffect = { Enabled = false, Time = 0.5, Color = Color3.fromRGB(255, 60, 60) },
    WorldVisuals = { Fullbright = false, NoShadows = false, AmbientEnabled = false, AmbientColor = Color3.fromRGB(140, 110, 255), Saturation = 0 },
    ESP = { Enabled = false, Bind = "P", Active = false, Box = false, Name = false, Health = false, Armor = false, Distance = false, Tracer = false, Look = false, Skeleton = false, HeadDot = false, RenderDist = 500, ForceFrames = false, DmgNumbers = true, DmgColor = Color3.fromRGB(255, 80, 80), Color = Color3.fromRGB(255, 0, 0), ModColor = Color3.fromRGB(255, 0, 230) },
    Speed = { Enabled = false, Value = 50, Active = false, Bind = "X" },
    Jump = { Enabled = false, Value = 100, Active = false, Bind = "Z" },
    Spider = { Enabled = false, Value = 55, Active = false, Bind = "Space" },
    Fly = { Enabled = false, Active = false, Speed = 60, Bind = "F" },
    Hitbox = { HeadSize = 5, Transparency = 0.5, Color = Color3.fromRGB(255, 105, 180), Enabled = false, Targets = "" },
    Godmode = { Enabled = false, Ghost = false },
    AutoArmor = { Enabled = false },
    AutoTarget = { Enabled = false, Range = 1000, Retaliate = true, VoidHold = true, AutoReload = true, Gun = "" },
    SpamStomp = { Enabled = false },
    Shop = { Auto = {}, AmmoCount = 2 },
    Avatar = { Headless = false, Korblox = false, NoAccessories = false },
    AntiStomp = { Enabled = false },
    ModDetect = { Enabled = true, AutoLeave = false, Names = "" },
    Sticky = { Enabled = false },
    Misc = { InfJump = false, ClickTP = false,
 ClickTPBind = "T", NoClip = false, NoClipBind = "N", NoClipActive = false, ReturnDeath = false, KeybindsHUD = true, KeybindsHUDActive = true, KeybindsHUDTransparency = 0.25, KeybindsHUDScale = 0.85, KeybindsHUDLayout = "Row", TabsLayout = "Side", DamageFeed = true },
    Sky = { Preset = "Default", Custom = "" },
    Background = { Preset = "Galaxy", Custom = "" },
    Fog = { Color = DAHOOD_DEFAULT_FOG.FogColor, Intensity = DAHOOD_DEFAULT_FOG.FogEnd, Contrast = 0 },
    FPS = { Unlock = true, Cap = 1000 },
    MenuKey = "F6",
    UIScale = 1,
    UISound = { Enabled = true, Preset = "Default", Volume = 0.35 },
    CustomAvatar = { Enabled = false, Image = "", Name = "" },
    }
end

settings = _defaultSettings()

do
    local meshCache = setmetatable({}, { __mode = "k" })
    local capturedChars = setmetatable({}, { __mode = "k" })
    local meshProperties = { "MeshId", "TextureId", "Scale", "VertexColor", "WrapTexture", "Color" }

    local function readMesh(object)
        local values = {}
        for _, property in ipairs(meshProperties) do
            local ok, value = pcall(function() return object[property] end)
            if ok and value ~= nil then values[property] = value end
        end
        return values
    end

    local function captureMesh(object)
        if not object or meshCache[object] then return end
        local children = {}
        for _, child in ipairs(object:GetChildren()) do
            if child:IsA("SpecialMesh") then
                table.insert(children, { object = child, values = readMesh(child) })
            end
        end
        meshCache[object] = { values = readMesh(object), children = children }
    end

    local function eachHeadObject(char, callback)
        for _, name in ipairs({ "Head", "Face" }) do
            local object = char:FindFirstChild(name, true)
            if object then
                callback(object)
                for _, descendant in ipairs(object:GetDescendants()) do callback(descendant) end
            end
        end
        for _, accessory in ipairs(char:GetDescendants()) do
            if accessory:IsA("Accessory") then
                local handle = accessory:FindFirstChild("Handle", true)
                if handle then
                    callback(handle)
                    for _, descendant in ipairs(handle:GetDescendants()) do callback(descendant) end
                end
            end
        end
    end

    local function captureHead(char)
        if not char or capturedChars[char] then return end
        capturedChars[char] = true
        eachHeadObject(char, captureMesh)
    end

    local function restoreMesh(object)
        local cached = meshCache[object]
        if not cached then return end
        for property, value in pairs(cached.values) do
            pcall(function() object[property] = value end)
        end
        for _, child in ipairs(cached.children) do
            if child.object and child.object.Parent then
                for property, value in pairs(child.values) do
                    pcall(function() child.object[property] = value end)
                end
            end
        end
        meshCache[object] = nil
    end

    local function restoreHead(char)
        if not char then return end
        eachHeadObject(char, restoreMesh)
        capturedChars[char] = nil
    end

    state._restoreCharacterVisibility = function(char)
        if not char then return end
        local extra = state.NovaUI and state.NovaUI.Extra
        if extra and type(extra.RestoreCharacterVisibility) == "function" then
            pcall(extra.RestoreCharacterVisibility, char)
        end
        restoreHead(char)
        for _, object in ipairs(char:GetDescendants()) do
            if state.AccT then state.AccT[object] = nil end
            if object:IsA("BasePart") or object:IsA("Decal") then
                local root = object:IsA("BasePart") and object.Name == "HumanoidRootPart"
                pcall(function()
                    object.Transparency = root and 1 or 0
                    object.LocalTransparencyModifier = 0
                end)
            end
        end
        for _, accessory in ipairs(char:GetDescendants()) do
            if accessory:IsA("Accessory") then
                local handle = accessory:FindFirstChild("Handle", true)
                if handle then
                    pcall(function()
                        handle.Transparency = 0
                        handle.LocalTransparencyModifier = 0
                    end)
                end
            end
        end
    end

    state._setHeadless = function(char, enabled)
        if not char then return end
        if enabled then captureHead(char) end
        local head = char:FindFirstChild("Head")
        local face = char:FindFirstChild("Face")
        if head then
            head.Transparency = enabled and 1 or 0
            head.LocalTransparencyModifier = enabled and 1 or 0
        end
        if face then
            face.Transparency = enabled and 1 or 0
            if face:IsA("BasePart") then
                face.LocalTransparencyModifier = enabled and 1 or 0
            end
        end
        if not enabled then restoreHead(char) end
    end
end

state._applyKorblox = function(char, enabled)
    if not char then return end
    for _, partName in ipairs({ "RightUpperLeg", "RightLowerLeg", "RightFoot", "RightLeg" }) do
        local part = char:FindFirstChild(partName)
        if part then
            local cached = state.KorbloxCache[part]
            if enabled then
                if not cached then
                    cached = { mat = part.Material, col = part.Color, tr = part.Transparency }
                    state.KorbloxCache[part] = cached
                end
                pcall(function() part.Transparency = 1 end)
            elseif cached then
                pcall(function()
                    part.Material = cached.mat
                    part.Color = cached.col
                    part.Transparency = cached.tr or 0
                end)
                state.KorbloxCache[part] = nil
            end
        end
    end
end

state._applyAvatarVisualState = function(char)
    if not char then return end
    state._setHeadless(char, settings.Avatar.Headless)
    state._accSetHidden(char, settings.Avatar.NoAccessories)
    state._applyKorblox(char, settings.Avatar.Korblox)
end
-- v539: copies - camlock must not lock downed bodies by default; the
-- universal knock check (works even when the copy renames the K.O flag)
-- is ON here. A loaded config can still change it deliberately.
if state._isCopy then
    settings.Camlock.Conditions.Knocked = true
end


local _tagOf = CTN_NO_VIRTUALIZE(function(plr)
    if not plr then return nil end
    local tag = state.PlayerTags[plr.UserId]
    -- v145: "autotarget" must pass through or the Auto Target engine never sees tagged players
    if tag == "whitelist" or tag == "priority" or tag == "autotarget" then return tag end
    return nil
end)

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

local _wlParams = RaycastParams.new()
_wlParams.FilterType = Enum.RaycastFilterType.Exclude
local function _avoidWhitelist(origin, direction, maxDist)
    local hasWL = false
    for _, tag in pairs(state.PlayerTags) do
        if tag == "whitelist" then hasWL = true break end
    end
    if not hasWL then return direction end
    local dist = maxDist or 500
    if dist < 10 then dist = 10 end
    if dist > 2000 then dist = 2000 end
    local dir = direction
    local ignore = { camera }
    if LocalPlayer.Character then table.insert(ignore, LocalPlayer.Character) end
    _wlParams.FilterDescendantsInstances = ignore
    for attempt = 1, 10 do
        local hit = workspace:Raycast(origin, dir * dist, _wlParams)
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
local weaponConfigs = {
    ['[Double-Barrel SG]'] = { name = "Double-Barrel SG", mag = 2 },
    ['[Revolver]'] = { name = "Revolver", mag = 8 },
    ['[TacticalShotgun]'] = { name = "TacticalShotgun", mag = 15 },
    ['[Shotgun]'] = { name = "Shotgun", mag = 5 },
    ['[SilencerAR]'] = { name = "SilencerAR", mag = 30 },
    ['[Silencer]'] = { name = "Silencer", mag = 12 },
    ['[Glock]'] = { name = "Glock", mag = 12 },
    ['[AR]'] = { name = "AR", mag = 30 },
    ['[AK47]'] = { name = "AK47", mag = 30 },
    ['[SMG]'] = { name = "SMG", mag = 30 },
    ['[P90]'] = { name = "P90", mag = 50 },
    ['[LMG]'] = { name = "LMG", mag = 100 },
    ['[DrumGun]'] = { name = "DrumGun", mag = 50 },
    ['[AUG]'] = { name = "AUG", mag = 30 },
    ['[Rifle]'] = { name = "Rifle", mag = 5 },
    ['[Drum-Shotgun]'] = { name = "Drum-Shotgun", mag = 8 },
    ['[Deagle]'] = { name = "Deagle", mag = 7 },
    ['[Flintlock]'] = { name = "Flintlock", mag = 1 },
    ['[RPG]'] = { name = "RPG", mag = 1 },
    ['[Flamethrower]'] = { name = "Flamethrower", mag = 100 },
    ['[Knife]'] = { name = "Knife" },
}

-- v419: gun detection is no longer an exact-name table hit. Da Hood / HC ship
-- renamed and reskinned guns ("Double Barrage", bracketless names, different
-- case) that the old weaponConfigs[t.Name] check dropped from the Auto Target
-- gun picker and the arm/fire passes. A tool counts as a gun when its name
-- matches a known config (brackets/case/spaces normalized, partial match too)
-- OR it reports a readable numeric Ammo - melee/phone/printer report nil.
state._gunCfgOf = function(toolName)
    if weaponConfigs[toolName] then return weaponConfigs[toolName] end
    local norm = tostring(toolName):gsub("%[", ""):gsub("%]", ""):gsub("%s+", " ")
    norm = norm:match("^%s*(.-)%s*$"):lower()
    if norm == "" then return nil end
    if norm == "knife" then return nil end
    for k, v in pairs(weaponConfigs) do
        local kn = k:gsub("%[", ""):gsub("%]", ""):gsub("%s+", " "):match("^%s*(.-)%s*$"):lower()
        if kn == norm then return v end
    end
    for k, v in pairs(weaponConfigs) do
        local kn = k:gsub("%[", ""):gsub("%]", ""):gsub("%s+", " "):match("^%s*(.-)%s*$"):lower()
        if #kn > 3 and (norm:find(kn, 1, true) or kn:find(norm, 1, true)) then return v end
    end
    return nil
end
state._isGunTool = function(t)
    if not (t and t:IsA("Tool")) then return false end
    local nm = tostring(t.Name):lower()
    if nm:find("knife") or nm:find("sword") or nm:find("katana") or nm:find("bat") or nm:find("phone") or nm:find("wallet") or nm:find("lockpick") or nm:find("bag") or nm:find("mask") or nm:find("flashlight") then return false end
    if state._gunCfgOf(t.Name) then return true end
    local okAm, am = pcall(state._gunAmmoOf, t)
    if okAm and type(am) == "number" then return true end
    -- v422: keyword fallback - HC and renamed guns can carry NO readable
    -- Ammo value at all, so the ammo check misses them (DB never showed up
    -- in the Whitelist-dock Gun picker). Melee/utility names are excluded
    -- first, then any gun-like keyword matches.
    for _, kw in ipairs({ "gun", "rifle", "shotgun", "pistol", "smg", "revolver", "deagle", "sniper", "launcher", "flame", "uzi", "glock", "scar", "famas", "mp5", "vector", "ak47", "aug", "p90", "lmg", "drum", "barrel", "barrage", "flint", "sawed", "silencer", "tactical", "double", "db" }) do
        if nm:find(kw, 1, true) then return true end
    end
    return false
end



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

local function _camIsKnocked(character, allowAirborne)
    if not character then return false end
    local bodyEffects = character:FindFirstChild("BodyEffects")
    if bodyEffects then
        local ko = bodyEffects:FindFirstChild("K.O")
        if ko and ko.Value == true then return true end
    end
    -- v539: copies rename or omit the K.O flag - fall back to universal
    -- down signals: a dead humanoid or a ragdolled body (how downed
    -- Da Hood players lie until they get up)
    local humC = character:FindFirstChildOfClass("Humanoid")
    if humC then
        if humC.Health <= 0 then return true end
        local humState = humC:GetState()
        local seated = humC.Seated or humState == Enum.HumanoidStateType.Seated
        if not allowAirborne and not seated and (humC.PlatformStand or humState == Enum.HumanoidStateType.Physics) then return true end
    end
    return false
end

local function _camIsGrabbed(plr)
    return plr and plr.Character and plr.Character:FindFirstChild("GRABBING_CONSTRAINT") ~= nil
end

-- v159: properly RELEASE a carried player before restoring anything. While the
-- grab constraint exists, our client owns the victim's physics - rewriting their
-- HRP mid-grab collapses the whole assembly and both bodies fall apart as
-- "plasticine". Fires the game's own drop remote, then removes the constraint.
state._releaseGrabs = function()
    local me = LocalPlayer.Character
    for _, plr in services._ipairs(services._players:GetPlayers()) do
        if plr ~= LocalPlayer then
            local c = plr.Character
            local g = c and c:FindFirstChild("GRABBING_CONSTRAINT")
            if g and me then
                local mine = false
                services._pcall(function()
                    if g:IsA("Constraint") and g.Attachment1 then
                        mine = g.Attachment1:IsDescendantOf(me)
                    elseif g:IsA("Weld") or g:IsA("WeldConstraint") then
                        local p = g.Part1 or g.Part0
                        mine = p ~= nil and p:IsDescendantOf(me)
                    end
                end)
                if mine then
                    -- v162: remote ONLY. Destroying the server-owned constraint on our
                    -- client desynced the carried assembly (it split locally and kept
                    -- fighting replication = "plasticine"). The server must break it.
                    services._pcall(function()
                        local m = state._mainRemoteOf()
                        if m then m:FireServer("Grabbing", false) end
                    end)
                end
            end
        end
    end
end

local _camRayParams = RaycastParams.new()
_camRayParams.FilterType = Enum.RaycastFilterType.Blacklist
_camRayParams.IgnoreWater = true
_camRayParams.RespectCanCollide = true

local function _camIsPartVisible(origin, targetPart, ignoreList, targetPosition)
    if not origin or not targetPart or not targetPart.Parent then return false end
    local destination = targetPosition or targetPart.Position
    if typeof(destination) ~= "Vector3" then return false end
    local offset = destination - origin
    if offset.Magnitude <= 0.001 then return true end
    local cache = state._camVisibleCache
    if not cache then cache = setmetatable({}, { __mode = "k" }) state._camVisibleCache = cache end
    local now = services._osClock()
    local cached = cache[targetPart]
    if not targetPosition and cached and cached.at and cached.origin and cached.target and now - cached.at < 0.1 and (cached.origin - origin).Magnitude < 1 and (cached.target - destination).Magnitude < 1 then
        return cached.visible
    end
    local filter = {}
    if LocalPlayer.Character then table.insert(filter, LocalPlayer.Character) end
    table.insert(filter, targetPart.Parent)
    for _, plr in services._ipairs(services._players:GetPlayers()) do
        if plr.Character then table.insert(filter, plr.Character) end
    end
    if ignoreList then
        for _, v in services._ipairs(ignoreList) do table.insert(filter, v) end
    end
    _camRayParams.FilterDescendantsInstances = filter
    local result = workspace:Raycast(origin, offset, _camRayParams)
    local visible = result == nil
    if not targetPosition then
        cache[targetPart] = { at = now, origin = origin, target = destination, visible = visible }
    end
    return visible
end

state._camTargetVisible = function(Character, targetPosition, targetPart)
    if not Character then return false end
    local part = targetPart
    if not part then
        local partName = settings.Camlock.HitPart
        part = partName and Character:FindFirstChild(partName)
        if not part or partName == "Closest Point" or partName == "Closest Part" then
            part = Character:FindFirstChild("HumanoidRootPart")
        end
    end
    return part and _camIsPartVisible(camera.CFrame.Position, part, nil, targetPosition) or false
end

state._camWallCheckEnabled = function()
    return settings.Silent.Wall == true or settings.Camlock.Conditions.Visible == true
end

local function _camGetClosestPartToMouse(char)
    local m = _mouseViewportPosition()
    local nearestPart, nearestDist = nil, math.huge
    local parts = { "Head", "UpperTorso", "LowerTorso", "LeftUpperArm", "LeftLowerArm", "LeftHand", "RightUpperArm", "RightLowerArm", "RightHand", "LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "RightUpperLeg", "RightLowerLeg", "RightFoot", "HumanoidRootPart" }
    for _, name in services._ipairs(parts) do
        local part = char:FindFirstChild(name)
        if part then
            local screenPos, onScreen = camera:WorldToViewportPoint(part.Position)
            if onScreen and screenPos.Z > 0 then
                local dist = (services._vector2New(screenPos.X, screenPos.Y) - services._vector2New(m.X, m.Y)).Magnitude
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
    local MousePosition = _mouseViewportPosition()
    local CurrentCamera = services._workspace.CurrentCamera
    local MouseRay = CurrentCamera:ViewportPointToRay(MousePosition.X, MousePosition.Y)
    local Transformed = PartCFrame:PointToObjectSpace(MouseRay.Origin + (MouseRay.Direction * MouseRay.Direction:Dot(PartCFrame.Position - MouseRay.Origin)))
    if mouse.Target == Part then return services._vector3New(mouse.Hit.X, mouse.Hit.Y, mouse.Hit.Z) end
    return PartCFrame * services._vector3New(
        services._mathClamp(Transformed.X, -PartSizeTransformed.X, PartSizeTransformed.X),
        services._mathClamp(Transformed.Y, -PartSizeTransformed.Y, PartSizeTransformed.Y),
        services._mathClamp(Transformed.Z, -PartSizeTransformed.Z, PartSizeTransformed.Z)
    )
end

local function _camGetClosestPointOnPartBasic(Part)
    if Part then
        local MouseRay = mouse.UnitRay
        MouseRay = MouseRay.Origin + (MouseRay.Direction * (Part.Position - MouseRay.Origin).Magnitude)
        local Point = (MouseRay.Y >= (Part.Position - Part.Size / 2).Y and MouseRay.Y <= (Part.Position + Part.Size / 2).Y) and (Part.Position + services._vector3New(0, -Part.Position.Y + MouseRay.Y, 0)) or Part.Position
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
    local NearestPart
    if settings.Camlock.HitPart == "Closest Point" or settings.Camlock.HitPart == "Closest Part" then
        NearestPart = _camGetClosestPartToMouse(Character)
    end
    local HitPosition, HitPart
    if settings.Camlock.HitPart == "Closest Point" then
        if not NearestPart then NearestPart = Character:FindFirstChild("HumanoidRootPart") end
        if not NearestPart then return nil end
        HitPart = NearestPart
        if settings.Camlock.ClosestPointMode == "Default" then
            HitPosition = _camGetClosestPointOnPart(NearestPart, settings.Camlock.ClosestPointScale)
        else
            HitPosition = _camGetClosestPointOnPartBasic(NearestPart)
        end
    elseif settings.Camlock.HitPart == "Closest Part" then
        if not NearestPart then NearestPart = Character:FindFirstChild("HumanoidRootPart") end
        if not NearestPart then return nil end
        HitPart = NearestPart
        HitPosition = NearestPart.Position
    else
        local part = Character:FindFirstChild(settings.Camlock.HitPart)
        if not part then part = Character:FindFirstChild("HumanoidRootPart") end
        HitPart = part
        HitPosition = part and part.Position
    end
    if not HitPosition or not HitPart then return nil end
    if settings.Camlock.PredictionEnabled and not (settings.Sticky and settings.Sticky.Enabled) then
        local RootPart = Character:FindFirstChild("HumanoidRootPart")
        local velocity = RootPart and (RootPart.Velocity or RootPart.AssemblyLinearVelocity)
        if velocity then
            local predictionX = tonumber(settings.Camlock.PredictionX) or 0
            local predictionY = tonumber(settings.Camlock.PredictionY) or 0
            local predictionZ = tonumber(settings.Camlock.PredictionZ) or 0
            HitPosition = HitPosition + services._vector3New(velocity.X * predictionX, velocity.Y * predictionY, velocity.Z * predictionZ)
        end
    end
    return HitPosition, HitPart
end

state._camGetVisibleHitPosition = function(Target)
    local HitPosition, HitPart = _camGetHitPosition(Target)
    if not HitPosition or not HitPart then return nil end
    if state._camWallCheckEnabled() and not state._camTargetVisible(Target.Character, HitPosition, HitPart) then return nil end
    return HitPosition, HitPart
end

local function _camGetBestTarget(excludePlayer, aliveOnly)
    local Closest = nil
    local Distance = settings.Camlock.FOVRadius > 0 and settings.Camlock.FOVRadius or math.huge
    local pClosest = nil
    local pDistance = settings.Camlock.FOVRadius > 0 and settings.Camlock.FOVRadius or math.huge
    local MousePosition = _mouseViewportPosition()
    local maxDistance = tonumber(settings.Camlock.MaxDistance) or 250
    -- v575: my root was re-resolved twice per candidate; it is loop-invariant
    local _myChar = LocalPlayer.Character
    local _myRoot = _myChar and _myChar:FindFirstChild("HumanoidRootPart") or nil
    local allowAirborne = settings.Hitbox.Enabled and not settings.Camlock.Conditions.Knocked
    for _, plr in services._ipairs(services._players:GetPlayers()) do
        if plr ~= LocalPlayer and plr ~= excludePlayer and plr.Character and _tagOf(plr) ~= "whitelist" then
            local Character = plr.Character
            local HumanoidRootPart = Character:FindFirstChild("HumanoidRootPart")
            if HumanoidRootPart and aliveOnly then
                local hum = Character:FindFirstChildOfClass("Humanoid")
                if not hum or hum.Health <= 0 or _camIsKnocked(Character, allowAirborne) then HumanoidRootPart = nil end
            end
            if HumanoidRootPart then
                local Position, OnScreen = camera:WorldToViewportPoint(HumanoidRootPart.Position)
                do
                    local skip = false
                    if not Position or Position.Z <= 0 then skip = true end
                    if settings.Camlock.Conditions.ForceField and Character:FindFirstChild("Forcefield") then skip = true end
                    if not skip and settings.Camlock.Conditions.Carried and _camIsGrabbed(plr) then skip = true end
                    if not skip and settings.Camlock.Conditions.Knocked and _camIsKnocked(Character) then skip = true end
                    if not skip and settings.Camlock.Conditions.SelfKnocked and _camIsKnocked(LocalPlayer.Character) then skip = true end
                    local worldDistance = _myRoot and (_myRoot.Position - HumanoidRootPart.Position).Magnitude or math.huge
                    if not skip and worldDistance > maxDistance then skip = true end
                    if not skip and state._camWallCheckEnabled() then
                        local camAimPosition = state._camGetVisibleHitPosition(plr)
                        if not camAimPosition then skip = true end
                    end
                    if not skip then
                        local Magnitude
                        if OnScreen then
                            Magnitude = (services._vector2New(Position.X, Position.Y) - MousePosition).Magnitude
                        else
                            Magnitude = worldDistance + 100000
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

local _Camlock = { Target = nil, Active = false, Connection = nil, AutoTarget = false }
local function _camlockHasPriority()
    return settings.Camlock.Enabled and (settings.Camlock.Mode == "Always" or _Camlock.Active == true)
end
_Camlock.PauseForSilent = function()
    if _camlockHasPriority() then return false end
    return _Camlock.SilentOn and _Camlock.SilentOn() == true
end

local _camUpdate = CTN_NO_VIRTUALIZE(function()
    state._camlockActive = _Camlock.Active
    if not settings.Camlock.Enabled then
        _Camlock.Active = false
        _Camlock.Target = nil
        _Camlock.AutoTarget = false
        if settings.Camlock then settings.Camlock.Active = false end
        state._camlockActive = false
        return
    end
    local autoCamActive = false
    if settings.AutoTarget.Enabled then
        local autoCamTarget = state._atActivePlr or state._atCamPlr or state._hcAutoTarget
        if autoCamTarget and autoCamTarget.Parent and autoCamTarget.Character and _tagOf(autoCamTarget) ~= "whitelist" and (_Camlock.Active or settings.Camlock.Mode == "Always") then
            _Camlock.Target = autoCamTarget
            _Camlock.Active = true
            _Camlock.AutoTarget = true
            autoCamActive = true
        end
    end
    if not autoCamActive and _Camlock.AutoTarget then
        _Camlock.Active = false
        _Camlock.Target = nil
        _Camlock.AutoTarget = false
    end
    local silentPaused = _Camlock.PauseForSilent()
    if silentPaused and not autoCamActive then return end
    if settings.Camlock.Mode == "Always" and not _Camlock.Active then
        local autoTarget = _camGetBestTarget()
        if autoTarget then
            _Camlock.Target = autoTarget
            _Camlock.Active = true
            _Camlock.AutoTarget = false
        end
    end
    if not _Camlock.Active then return end
    if not _Camlock.Target or not _Camlock.Target.Character or _tagOf(_Camlock.Target) == "whitelist" then
        _Camlock.Active = false
        _Camlock.Target = nil
        _Camlock.AutoTarget = false
        if settings.Camlock then settings.Camlock.Active = false end
        state._camlockActive = false
        return
    end
    local Character = _Camlock.Target.Character
    if not Character:FindFirstChild("HumanoidRootPart") then _Camlock.Active = false return end
    do
        local tHum = Character:FindFirstChildOfClass("Humanoid")
        local tDead = (not tHum) or tHum.Health <= 0
        local tKnocked = _camIsKnocked(Character)
        local tHidden = state._camWallCheckEnabled() and not state._camTargetVisible(Character)
        if tDead or (tKnocked and settings.Camlock.Conditions.Knocked) or tHidden then
            local nextTarget = _camGetBestTarget(_Camlock.Target, true)
            if nextTarget and nextTarget.Character and nextTarget.Character:FindFirstChild("HumanoidRootPart") then
                _Camlock.Target = nextTarget
                Character = nextTarget.Character
            else
                _Camlock.Active = false
                _Camlock.Target = nil
                return
            end
        end
    end
    if settings.Camlock.Conditions.ForceField and Character:FindFirstChild("Forcefield") then return end
    if settings.Camlock.Conditions.Knocked and _camIsKnocked(Character) then return end
    if settings.Camlock.Conditions.SelfKnocked and _camIsKnocked(LocalPlayer.Character) then return end
    if settings.Camlock.Conditions.Carried and _camIsGrabbed(_Camlock.Target) then return end
    local HitPosition, HitPart = _camGetHitPosition(_Camlock.Target)
    if not HitPosition or not HitPart then return end
    if state._camWallCheckEnabled() and not state._camTargetVisible(Character, HitPosition, HitPart) then
        local nextTarget = _camGetBestTarget(_Camlock.Target, true)
        if nextTarget and nextTarget.Character and nextTarget.Character:FindFirstChild("HumanoidRootPart") then
            _Camlock.Target = nextTarget
            Character = nextTarget.Character
            HitPosition, HitPart = state._camGetVisibleHitPosition(nextTarget)
            if not HitPosition or not HitPart then
                _Camlock.Active = false
                _Camlock.Target = nil
                _Camlock.AutoTarget = false
                if settings.Camlock then settings.Camlock.Active = false end
                state._camlockActive = false
                return
            end
        else
            _Camlock.Active = false
            _Camlock.Target = nil
            _Camlock.AutoTarget = false
            if settings.Camlock then settings.Camlock.Active = false end
            state._camlockActive = false
            return
        end
    end
    local Smoothness = math.clamp(settings.Camlock.Smooth or 0, 0, 1)
    local Smoothing = 1 - Smoothness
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
    local EasedSmoothing
    do
        -- v575: Enum.EasingStyle[..] does a key search per frame; memoize it
        local ec = state._camEase
        if not ec then ec = { s = {}, d = {} } state._camEase = ec end
        local es = ec.s[settings.Camlock.EasingStyle]
        if not es then es = Enum.EasingStyle[settings.Camlock.EasingStyle] ec.s[settings.Camlock.EasingStyle] = es end
        local ed = ec.d[settings.Camlock.EasingDirection]
        if not ed then ed = Enum.EasingDirection[settings.Camlock.EasingDirection] ec.d[settings.Camlock.EasingDirection] = ed end
        EasedSmoothing = math.clamp(services.TweenService:GetValue(Smoothing, es, ed), 0.05, 1)
        if not settings.Camlock.PullStrengthEnabled then
            if Smoothness <= 0 then
                EasedSmoothing = 1
            elseif Smoothness >= 1 then
                EasedSmoothing = 0.05
            end
        end
    end
    camera.CFrame = camera.CFrame:Lerp(services._cframeNew(camera.CFrame.Position, HitPosition), EasedSmoothing)
end)

_Camlock.StepName = "VavilonCamlock_" .. tostring(state)
_Camlock.Bound = false
_Camlock.bind = function()
    if _Camlock.Bound or _Camlock.Connection then return end
    local ok = pcall(function()
        services._runService:BindToRenderStep(_Camlock.StepName, Enum.RenderPriority.Camera.Value, _camUpdate)
    end)
    _Camlock.Bound = ok
    if not ok then
        _Camlock.Connection = services._runService.RenderStepped:Connect(_camUpdate)
    end
end
_Camlock.unbind = function()
    if _Camlock.Bound then
        pcall(function() services._runService:UnbindFromRenderStep(_Camlock.StepName) end)
        _Camlock.Bound = false
    end
    if _Camlock.Connection then
        pcall(function() _Camlock.Connection:Disconnect() end)
        _Camlock.Connection = nil
    end
end

local function _camEnable()
    if not settings.Camlock.Enabled then return end
    local target = _camGetBestTarget()
    if settings.AutoTarget.Enabled then
        local autoTarget = state._atActivePlr or state._atCamPlr or state._hcAutoTarget
        if autoTarget and autoTarget.Parent and autoTarget.Character and _tagOf(autoTarget) ~= "whitelist" then target = autoTarget end
    end
    if target then
        _Camlock.Target = target
        _Camlock.Active = true
        _Camlock.AutoTarget = false
        _Camlock.bind()
    end
end

local function _camDisable()
    _Camlock.Active = false
    _Camlock.Target = nil
    _Camlock.AutoTarget = false
    if settings.Camlock then settings.Camlock.Active = false end
    state._camlockActive = false
end

_Camlock.bind()

-- v492 (LuaProtect): BodyEffects + K.O/Dead refs are cached per character
-- (weak, parent-validated) - the old body did 2-4 FindFirstChild calls per
-- candidate per scan tick. Missing K.O/Dead refs are re-probed at 1Hz so a
-- late-added K.O value object is still seen.
local _checkKnock = CTN_NO_VIRTUALIZE(function(char)
    -- v489: downed/dead bodies are never targeted - the toggle gate let
    -- silent shoot corpses whenever Knock Check was off
    if not char then return false end
    local cache = state._knockBE
    if not cache then cache = setmetatable({}, { __mode = "k" }) state._knockBE = cache end
    local nowK = services._osClock()
    local rec = cache[char]
    if not (rec and rec.be and rec.be.Parent == char) then
        local effects = char:FindFirstChild("Bodyeffects") or char:FindFirstChild("BodyEffects")
        if not effects then
            rec = { be = nil, at = nowK }
        else
            rec = { be = effects, ko = effects:FindFirstChild("K.O") or effects:FindFirstChild("KO"), dead = effects:FindFirstChild("Dead"), at = nowK }
        end
        cache[char] = rec
    elseif rec.ko == nil and rec.dead == nil and nowK - (rec.at or 0) > 1 then
        rec.at = nowK
        rec.ko = rec.be:FindFirstChild("K.O") or rec.be:FindFirstChild("KO")
        rec.dead = rec.be:FindFirstChild("Dead")
    end
    if rec.ko and rec.ko.Value == true then return true end
    if rec.dead and rec.dead.Value == true then return true end
    -- v538: copies rename or omit the K.O/Dead flags, which let the picker
    -- lock downed bodies again. Universal "this body is down" signals: a
    -- dead humanoid, or a ragdolled one - Da Hood downed bodies sit in
    -- Physics/PlatformStand until they get up.
    local allowAirborne = settings.Hitbox.Enabled and not settings.Silent.Knock
    local humK = char:FindFirstChildOfClass("Humanoid")
    if humK then
        if humK.Health <= 0 then return true end
        local humState = humK:GetState()
        local seated = humK.Seated or humState == Enum.HumanoidStateType.Seated
        if not allowAirborne and not seated and (humK.PlatformStand or humState == Enum.HumanoidStateType.Physics) then return true end
    end
    return false
end)

local function _getPart(char)
    local closest = nil
    local shortest = math.huge
    local mpos = _mouseViewportPosition()
    local parts = {"Head", "HumanoidRootPart", "LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "RightUpperLeg", "RightLowerLeg", "RightFoot", "LeftUpperArm", "LeftLowerArm", "LeftHand", "RightUpperArm", "RightLowerArm", "RightHand"}
    for _, pName in services._ipairs(parts) do
        local p = char:FindFirstChild(pName)
        if p then
            local pos, on = camera:WorldToViewportPoint(p.Position)
            if on and pos.Z > 0 then
                local dist = (services._vector2New(pos.X, pos.Y) - mpos).Magnitude
                if dist < shortest then shortest = dist closest = p end
            end
        end
    end
    return closest or char:FindFirstChild("Head")
end

local function _silentOn()
    if _camlockHasPriority() then return false end
    -- v157: Auto Target forces silent aim live while it hunts a selected player,
    -- regardless of Hold/Toggle mode or the bind - without this AT fired raw cursor
    -- shots that missed every orbit pass ("AT does nothing" bug)
    if state._atAimOn then return true end
    if not settings.Silent.Enabled then return false end
    if settings.Silent.Mode == "Always" then return true end
    return settings.Silent.Active == true
end
_Camlock.SilentOn = _silentOn

local _aimPartOf = CTN_NO_VIRTUALIZE(function(char)
    if settings.Silent.AimPart == "Closest Part" then
        return _getPart(char)
    elseif settings.Silent.AimPart == "Body" then
        return char:FindFirstChild("HumanoidRootPart")
    elseif settings.Silent.AimPart == "Left Leg" then
        return char:FindFirstChild("LeftUpperLeg") or char:FindFirstChild("LeftLeg")
    elseif settings.Silent.AimPart == "Right Leg" then
        return char:FindFirstChild("RightUpperLeg") or char:FindFirstChild("RightLeg")
    elseif settings.Silent.AimPart == "Left Arm" then
        return char:FindFirstChild("LeftUpperArm") or char:FindFirstChild("LeftArm")
    elseif settings.Silent.AimPart == "Right Arm" then
        return char:FindFirstChild("RightUpperArm") or char:FindFirstChild("RightArm")
    end
    return char:FindFirstChild("Head")
end)

-- v492 (LuaProtect): the ignore list was rebuilt (GetPlayers walk + table
-- + FilterDescendantsInstances copy) on EVERY wall raycast - cached now,
-- refreshed at 4Hz or when our own character respawns
local _silentWallClear = CTN_NO_VIRTUALIZE(function(part)
    if not part or not part.Parent then return false end
    local origin = camera.CFrame.Position
    local nowW = services._osClock()
    local cache = state._silentWallCache
    if not cache then cache = setmetatable({}, { __mode = "k" }) state._silentWallCache = cache end
    local cached = cache[part]
    local ttl = cached and cached.visible and 0.08 or 0.25
    if cached and cached.at and cached.origin and cached.target and nowW - cached.at < ttl
        and (cached.origin - origin).Magnitude < 1 and (cached.target - part.Position).Magnitude < 1 then
        return cached.visible
    end
    local mine = LocalPlayer.Character
    local params = state._dhWallParams
    if not params or nowW - (state._dhWallAt or 0) > 0.25 or state._dhWallMine ~= mine then
        state._dhWallAt = nowW
        state._dhWallMine = mine
        local ignore = {}
        if mine then ignore[#ignore + 1] = mine end
        for _, pl in services._ipairs(services._players:GetPlayers()) do
            if pl.Character then ignore[#ignore + 1] = pl.Character end
        end
        params = RaycastParams.new()
        params.FilterType = Enum.RaycastFilterType.Exclude
        params.RespectCanCollide = true
        params.FilterDescendantsInstances = ignore
        state._dhWallParams = params
    end
    local ok, result = pcall(function()
        return workspace:Raycast(origin, part.Position - origin, params)
    end)
    local visible = ok and result == nil
    cache[part] = { at = nowW, origin = origin, target = part.Position, visible = visible }
    return visible
end)

-- v300 resolver: two techniques combined (the classic public Da Hood methods).
-- 1) CLUSTER - the old spot-clustering: a desyncer jiggling around one point
--    gets hit at the point the cluster keeps returning to (best vs stationary AA).
-- 2) PING BACKTRACK - the server sees the target ~one-way ping in the past
--    (GetNetworkPing), so against a MOVER we aim at the history sample that
--    existed one ping ago instead of the rendered position (best vs runners).
-- Auto pick: cluster while the target barely moves, backtrack while it runs,
-- cluster as the fallback when no clean backtrack sample exists.
state._resolvePos = CTN_NO_VIRTUALIZE(function(root, fallback)
    if not root or not root.Parent then return fallback end
    local h = state.ResolverHist
    if not h then h = setmetatable({}, { __mode = "k" }) state.ResolverHist = h end
    local rec = h[root]
    if not rec then rec = { entries = {}, times = {}, refresh = 0, scan = 0, pattern = nil } h[root] = rec end
    local nowT = services._osClock()
    -- v301: Refresh 0 (user-set) cleared the history EVERY call - the resolver
    -- never had 10 samples and silently did nothing. Clamp to a 0.1s minimum.
    local _refr = math.max(tonumber(settings.Resolver.Refresh) or 1.5, 0.1)
    local entries = rec.entries
    local times = rec.times
    if nowT - rec.refresh >= _refr then
        -- v516: trim instead of clearing - the global sampler keeps the
        -- history warm, a hard clear wiped it on the first aim call and the
        -- resolver silently did nothing for the next 10 frames
        while #times > 0 and nowT - times[1] > _refr do
            table.remove(times, 1)
            table.remove(entries, 1)
        end
        rec.refresh = nowT
        rec.pattern = nil
    end
    local cur = root.Position
    -- v516: the global sampler may have just recorded this root - do not
    -- double-push the same instant
    if not times[#times] or nowT - times[#times] >= 0.012 then
        entries[#entries + 1] = cur
        times[#times + 1] = nowT
    end
    if #entries > 80 then table.remove(entries, 1) table.remove(times, 1) end
    if #entries < 10 then return fallback, false end
    local tol = settings.Resolver.Forgiveness
    local voidDist = math.abs(cur.X) + math.abs(cur.Z)
    if voidDist < 8955 then tol = tol + 5 end
    local myChar = LocalPlayer.Character
    local myRoot = myChar and myChar:FindFirstChild("HumanoidRootPart")
    if myRoot then
        local pen = ((cur - myRoot.Position).Magnitude / 100) * 2
        tol = services._mathClamp(tol - pen, 1, 100)
    end
    if nowT - rec.scan >= 0.1 then
        rec.scan = nowT
        local n0 = #entries
        local wStart = math.max(1, n0 - 25)
        local bestIdx, bestN = nil, 0
        for i = n0, wStart, -1 do
            local base = entries[i]
            local n = 0
            for j = 1, n0 do
                if (base - entries[j]).Magnitude <= tol then n = n + 1 end
            end
            if n > bestN then bestN = n bestIdx = i end
        end
        if bestN >= 4 and bestIdx then
            local cand = entries[bestIdx]
            if (cand - cur).Magnitude <= 25 then rec.pattern = cand end
        end
    end
    -- rendered speed of the target - the Auto pick signal
    local vel = 0
    do
        local v1 = entries[#entries - 1]
        local dt = nowT - (times[#times - 1] or nowT)
        if dt > 0.001 and v1 then vel = (cur - v1).Magnitude / dt end
    end
    if rec.pattern and vel < 16 then return rec.pattern, true end
    local _ping = 0
    services._pcall(function()
        local plr = services._players:GetPlayerFromCharacter(root.Parent)
        if plr then _ping = services._mathClamp(plr:GetNetworkPing(), 0, 0.35) end
    end)
    if _ping > 0.01 then
        local want = nowT - _ping
        local bestI, bestD = nil, math.huge
        for i = #times, 1, -1 do
            local d = math.abs(times[i] - want)
            if d < bestD then bestD = d bestI = i end
        end
        if bestI and bestD <= 0.05 and entries[bestI] then return entries[bestI], true end
        -- v488: no clean sample at the ping point - interpolate between the
        -- two history samples that bracket it instead of dropping the whole
        -- backtrack (a runner at 150ms ping had no exact 50ms-spaced sample
        -- half the time, so the resolver silently fell back to the raw pos)
        for i = 2, #times do
            local t1, t2 = times[i - 1], times[i]
            if t1 <= want and want <= t2 then
                local p1, p2 = entries[i - 1], entries[i]
                if p1 and p2 then
                    return p1:Lerp(p2, (want - t1) / math.max(t2 - t1, 1e-6)), true
                end
            end
        end
    end
    return rec.pattern or fallback, rec.pattern ~= nil
end)
-- v516: global position sampler - the resolver history used to start empty
-- for every new target (the first 10 calls silently did nothing), and a
-- CFrame flier whose physics velocity is zero was only sampled while aimed
-- at. Every player's root is sampled every frame so the ping-backtrack has
-- real history (all three axes) from the very first shot.
do
    table.insert(state.Connections, services.RunService.Heartbeat:Connect(CTN_NO_VIRTUALIZE(function()
        local nowS = services._osClock()
        for _, pl in services._ipairs(services._players:GetPlayers()) do
            local c = pl.Character
            local r = c and c:FindFirstChild("HumanoidRootPart")
            if r then
                local h = state.ResolverHist
                if not h then h = setmetatable({}, { __mode = "k" }) state.ResolverHist = h end
                local rec = h[r]
                if not rec then rec = { entries = {}, times = {}, refresh = nowS, scan = 0, pattern = nil } h[r] = rec end
                local times = rec.times
                if not times[#times] or nowS - times[#times] >= 0.012 then
                    rec.entries[#rec.entries + 1] = r.Position
                    times[#times + 1] = nowS
                    if #rec.entries > 80 then table.remove(rec.entries, 1) table.remove(times, 1) end
                end
            end
        end
    end)))
end

local _strafeTarget = nil

local function _clearAutoTargetPlayer(player)
    if not player then return end
    local userId = player.UserId
    if state._atActivePlr == player then state._atActivePlr = nil end
    if state._atCamPlr == player then state._atCamPlr = nil end
    if _strafeTarget == player then _strafeTarget = nil end
    if state._hcAutoTarget == player then state._hcAutoTarget = nil end
    if state._lastSilentPlr == player then state._lastSilentPlr = nil end
    state._atAimOn = false
    if state._triggerPart then
        local triggerPlayer = _charPlayer(state._triggerPart)
        if triggerPlayer == player then state._triggerPart = nil end
    end
    if state.PlayerTags[userId] == "whitelist" and _Camlock.Target == player then
        _camDisable()
    end
    if state._atTagAt then state._atTagAt[userId] = nil end
    if state._atRetaliate then state._atRetaliate[userId] = nil end
    if state._atLastFinished == player then state._atLastFinished = nil end
    if state._atDead then state._atDead[userId] = nil end
    if state._atDowned then state._atDowned[userId] = nil end
    if state._atHoldFor then
        state._atHoldFor[userId] = nil
        if next(state._atHoldFor) == nil then state._atHoldUntil = nil end
    end
    state._atSwitchPending = nil
    if state._atStompCount then state._atStompCount[userId] = nil end
    if state._stompGlueUntil then state._stompGlueUntil[userId] = nil end
    if state._stompGlueRetry then state._stompGlueRetry[userId] = nil end
    if state._stompTrySince then state._stompTrySince[userId] = nil end
    if state._atLastPos then state._atLastPos[userId] = nil end
end

local function _clearAllAutoTargetState()
    state._atActivePlr = nil
    state._atCamPlr = nil
    _strafeTarget = nil
    state._hcAutoTarget = nil
    state._lastSilentPlr = nil
    state._triggerPart = nil
    state._triggerScanAt = 0
    state._atAimOn = false
    state._atTagAt = {}
    state._atRetaliate = {}
    state._atLastFinished = nil
    state._atDead = {}
    state._atDowned = {}
    state._tgtSel = {}
    state._atHoldFor = nil
    state._atHoldUntil = nil
    state._atSwitchPending = nil
    state._atStompCount = {}
    state._stompGlueUntil = {}
    state._stompGlueRetry = {}
    state._stompTrySince = {}
    state._atLastPos = {}
    if _Camlock.Target and state.PlayerTags[_Camlock.Target.UserId] == "whitelist" then
        _camDisable()
    end
end

local function _voidLike(part)
    -- v131: adaptive hidden detection - off-screen, behind camera, or far outside the normal Y band
    local okP, sp = services._pcall(function() return camera:WorldToViewportPoint(part.Position) end)
    if not okP or not sp then return true end
    if not sp.Z or sp.Z <= 0 then return true end
    return part.Position.Y < -50 or part.Position.Y > 400
end

local function _getTarget(fov, forceScan)
    local mpos = _mouseViewportPosition()
    local _myChar = LocalPlayer.Character
    local _myRoot = _myChar and _myChar:FindFirstChild("HumanoidRootPart")
    local _origin = _myRoot and _myRoot.Position or camera.CFrame.Position
    local _maxDist = settings.Silent.MaxDist or 500
    if _maxDist <= 0 then _maxDist = 500 end
    if (settings.Strafe.Enabled or settings.AutoTarget.Enabled) and not forceScan and _strafeTarget then
        local schar = _strafeTarget and _strafeTarget.Character
        local shum = schar and schar:FindFirstChildOfClass("Humanoid")
        if shum and (not settings.Silent.Live or (shum.Health > 0 and not _checkKnock(schar)))
            and _tagOf(_strafeTarget) ~= "whitelist" then
            local spart = _aimPartOf(schar)
            if spart and (spart.Position - _origin).Magnitude <= _maxDist and ((not settings.Silent.Wall or _silentWallClear(spart)) or (settings.Silent.VoidTarget and _voidLike(spart))) then
                state._lastSilentPlr = _strafeTarget
                return spart
            end
        end
    end
    local best, bestPlr = nil, nil
    local bestDist = fov or settings.Silent.FOV
    local priOnly = settings.Silent.PriorityOnly
    do
        local _lp = state._lastSilentPlr
        if _lp and _lp.Parent and _tagOf(_lp) ~= "whitelist" then
            if not priOnly or _tagOf(_lp) == "priority" then
                local _lc = _lp.Character
                local _lh = _lc and _lc:FindFirstChildOfClass("Humanoid")
                if _lh and (not settings.Silent.Live or (_lh.Health > 0 and not _checkKnock(_lc))) then
                    local _lpart = _aimPartOf(_lc)
                    if _lpart and (_lpart.Position - _origin).Magnitude <= _maxDist then
                        local _lpos, _lon = camera:WorldToViewportPoint(_lpart.Position)
                        if _lon and _lpos.Z > 0 then
                            local _ld = (services._vector2New(_lpos.X, _lpos.Y) - mpos).Magnitude
                            if _ld <= bestDist and (not settings.Silent.Wall or _silentWallClear(_lpart)) then
                                bestDist = _ld
                                best = _lpart
                                bestPlr = _lp
                            end
                        end
                    end
                end
            end
        end
    end
    for _, v in services._ipairs(services._players:GetPlayers()) do
        local allowed = v ~= LocalPlayer and v.Character and _tagOf(v) ~= "whitelist"
        if priOnly then allowed = allowed and _tagOf(v) == "priority" end
        if allowed then
            local hum = v.Character:FindFirstChildOfClass("Humanoid")
            if hum and (not settings.Silent.Live or (hum.Health > 0 and not _checkKnock(v.Character))) then
                local part = _aimPartOf(v.Character)
                if part and (part.Position - _origin).Magnitude <= _maxDist then
                    local pos, on = camera:WorldToViewportPoint(part.Position)
                    if pos then
                        local dist = (services._vector2New(pos.X, pos.Y) - mpos).Magnitude
                        local visible = on and pos.Z > 0
                        local voidTarget = settings.Silent.VoidTarget and _voidLike(part)
                        if (visible or voidTarget) and dist <= bestDist then
                            local clear = visible and (not settings.Silent.Wall or _silentWallClear(part))
                            if clear or (voidTarget and not visible) then
                                bestDist = dist
                                best = part
                                bestPlr = v
                            end
                        end
                    end
                end
            end
        end
    end
    state._lastSilentPlr = bestPlr
    return best
end

local function _strafePick(selRadius)
    local mpos = _mouseViewportPosition()
    local best, bestDist = nil, selRadius or settings.Strafe.SelectRadius
    for _, v in services._ipairs(services._players:GetPlayers()) do
        if v ~= LocalPlayer and _tagOf(v) ~= "whitelist" and v.Character then
            local ch = v.Character
            local hum = ch:FindFirstChildOfClass("Humanoid")
            local hrp = ch:FindFirstChild("HumanoidRootPart")
            if hum and hum.Health > 0 and hrp and not _checkKnock(ch) then
                local spos, on = camera:WorldToViewportPoint(hrp.Position)
                if on and spos.Z > 0 then
                    local d = (services._vector2New(spos.X, spos.Y) - mpos).Magnitude
                    if d < bestDist then best = v bestDist = d end
                end
            end
        end
    end
    return best
end

local _trackRoot, _trackPos, _trackTime, _trackVel = nil, nil, 0, services._vector3New()
local function _silentTrackReset(root)
    _trackRoot = root
    _trackPos = root.Position
    _trackTime = services._osClock()
    _trackVel = root.Velocity or root.AssemblyLinearVelocity or services._vector3New()
    if _trackVel.Magnitude > 600 then _trackVel = _trackVel.Unit * 600 end
    if _trackVel.X ~= _trackVel.X then _trackVel = services._vector3New() end
end
local _silentTrack = CTN_NO_VIRTUALIZE(function()
    local root = _trackRoot
    if not root or not root.Parent then _trackRoot = nil return end
    local now = services._osClock()
    local dt = now - _trackTime
    if dt >= 0.05 then
        local mv = (root.Position - _trackPos) / dt
        if mv.Magnitude > 600 then mv = mv.Unit * 600 end
        if mv.Magnitude < 4 then mv = services._vector3New() end
        _trackVel = _trackVel + (mv - _trackVel) * services._mathClamp(dt * 8, 0.2, 1)
        _trackPos = root.Position
        _trackTime = now
    end
    if settings.Resolver.Enabled then
        services._pcall(state._resolvePos, root, root.Position)
    end
end)

local _pingTable = {
    { 200, 300, 0.18742 }, { 180, 195, 0.16779 }, { 140, 180, 0.16 }, { 110, 140, 0.15934 },
    { 105, 110, 0.138 }, { 90, 105, 0.136 }, { 80, 90, 0.134 }, { 70, 80, 0.131 },
    { 60, 70, 0.1229 }, { 50, 60, 0.1225 }, { 0, 50, 0.1256 },
}
local function _silentPrediction()
    if settings.Silent.PredictionEnabled == false then return 0 end
    local manual = tonumber(settings.Silent.Prediction) or 0
    if not settings.Silent.AutoPrediction then return manual end
    local ok, ping = services._pcall(function()
        return services.Stats.Network.ServerStatsItem["Data Ping"]:GetValue()
    end)
    if not ok or type(ping) ~= "number" then return manual end
    for _, e in services._ipairs(_pingTable) do
        if ping >= e[1] and ping < e[2] then return e[3] end
    end
    return 0.1256
end

state._silentLeadOffset = CTN_NO_VIRTUALIZE(function(vel, pred, vertical)
    pred = tonumber(pred) or 0
    local lead = pred
    if not settings.Silent.AutoPrediction then
        if settings.Silent.FastLead then
            lead = pred * (1 + math.min(vel.Magnitude, 600) / 200)
        elseif vel.Magnitude > 90 then
            lead = pred * math.min(1 + (vel.Magnitude - 90) / 150, 1.6)
        end
    end
    if vel.Magnitude < 0.5 then return services._vector3New() end
    local predictionX = tonumber(settings.Silent.PredictionX) or 1
    local predictionY = tonumber(settings.Silent.PredictionY) or 1
    local predictionZ = tonumber(settings.Silent.PredictionZ) or 1
    local leadVel = services._vector3New(vel.X * predictionX, vel.Y * (vertical and predictionY or 0), vel.Z * predictionZ)
    local offset = leadVel * lead
    if offset.Magnitude > 5 then offset = offset.Unit * 5 end
    return offset
end)

state._silentPredictionPos = CTN_NO_VIRTUALIZE(function(target, vel, pred)
    return target.Position + state._silentLeadOffset(vel, pred, true)
end)

state._resolveRootDelta = CTN_NO_VIRTUALIZE(function(root)
    if not root then return nil, true end
    local ok, resolved, wasResolved = services._pcall(state._resolvePos, root, root.Position)
    if not ok or not resolved then return nil, false end
    if wasResolved then return resolved - root.Position, true end
    return nil, true
end)

state._silentResolverPos = CTN_NO_VIRTUALIZE(function(target, troot, vel, pred, basePos)
    local rootDelta, ok = state._resolveRootDelta(troot)
    if not ok then return nil end
    local base = basePos or target.Position
    if rootDelta then return base + rootDelta end
    if basePos ~= nil then return base end
    return target.Position + state._silentLeadOffset(vel, pred, false)
end)

local _aimCache, _aimPartCache, _aimCacheTime = nil, nil, 0
local _silentAimData; _silentAimData = CTN_NO_VIRTUALIZE(function()
    local now = services._osClock()
    local _mouseNow = _mouseViewportPosition()
    local _cacheValid = (now - _aimCacheTime) < 0.025 and (not _aimPartCache or _aimPartCache.Parent)
        and state._aimCacheMouse and (_mouseNow - state._aimCacheMouse).Magnitude < 1
    if _cacheValid and _aimPartCache and state._aimCachePos then
        local _okMove, _move = pcall(function() return (_aimPartCache.Position - state._aimCachePos).Magnitude end)
        if not _okMove or _move >= 1 then _cacheValid = false end
    end
    if _cacheValid then
        return _aimCache, _aimPartCache
    end
    local pos, tgtPart = nil, nil
    services._pcall(function()
        local target = _getTarget()
        if not target or not target.Parent then return end
        tgtPart = target
        local pred = _silentPrediction()
        local tchar = target.Parent
        local troot = (tchar and tchar:FindFirstChild("HumanoidRootPart")) or target
        if troot ~= _trackRoot then _silentTrackReset(troot) end
        _silentTrack()
        local vel = _trackVel
        if vel.X ~= vel.X or vel.Y ~= vel.Y or vel.Z ~= vel.Z then vel = services._vector3New() end
        local basePos = target.Position
        if settings.Resolver.Enabled then
            _silentTrack()
            local rootDelta, resolveOk = state._resolveRootDelta(troot)
            if resolveOk and rootDelta then basePos = basePos + rootDelta end
        end
        if math.abs(vel.X) + math.abs(vel.Z) > 24 then
            services._pcall(function()
                local bpl = services._players:GetPlayerFromCharacter(target.Parent)
                if bpl then
                    local btp = services._mathClamp(bpl:GetNetworkPing(), 0, 0.35)
                    basePos = basePos - services._vector3New(vel.X, 0, vel.Z) * btp
                end
            end)
        end
        pos = basePos + state._silentLeadOffset(vel, pred, true)
    end)
    if pos and (pos.X ~= pos.X or pos.Y ~= pos.Y or pos.Z ~= pos.Z) then pos = nil tgtPart = nil end
    _aimCache = pos
    _aimPartCache = tgtPart
    state._aimCacheMouse = _mouseNow
    state._aimCachePos = tgtPart and tgtPart.Position or nil
    _aimCacheTime = now
    return pos, tgtPart
end)
local function _silentAimPos()
    return _silentAimData()
end

__ctnEnv.HB_PARTS = { "Head", "HumanoidRootPart", "UpperTorso", "Torso", "LowerTorso", "LeftArm", "LeftUpperArm", "LeftLowerArm", "LeftHand", "RightArm", "RightUpperArm", "RightLowerArm", "RightHand", "LeftLeg", "LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "RightLeg", "RightUpperLeg", "RightLowerLeg", "RightFoot" }
local function _hbSlab(start, finish, half, tMin, tMax)
    local d = finish - start
    if math.abs(d) < 0.000001 then
        if start < -half or start > half then return nil end
        return tMin, tMax
    end
    local a = (-half - start) / d
    local b = (half - start) / d
    if a > b then a, b = b, a end
    if a > tMin then tMin = a end
    if b < tMax then tMax = b end
    if tMin > tMax then return nil end
    return tMin, tMax
end

local function _hbSegmentIntersectsBox(origin, target, hbPart)
    if not (origin and target and hbPart and hbPart.Parent) then return false end
    local cf = hbPart.CFrame
    local o = cf:PointToObjectSpace(origin)
    local t = cf:PointToObjectSpace(target)
    local tMin, tMax = 0, 1
    tMin, tMax = _hbSlab(o.X, t.X, hbPart.Size.X * 0.5 + 0.5, tMin, tMax)
    if not tMin then return false end
    tMin, tMax = _hbSlab(o.Y, t.Y, hbPart.Size.Y * 0.5 + 0.5, tMin, tMax)
    if not tMin then return false end
    tMin, tMax = _hbSlab(o.Z, t.Z, hbPart.Size.Z * 0.5 + 0.5, tMin, tMax)
    return tMin ~= nil
end

local function _aimDirection(origin, pos, maxDist)
    if typeof(origin) ~= "Vector3" or typeof(pos) ~= "Vector3" then return nil end
    local off = pos - origin
    local mag = off.Magnitude
    if mag <= 0.0001 or mag ~= mag then return nil end
    local dir = off.Unit
    if dir.X ~= dir.X or dir.Y ~= dir.Y or dir.Z ~= dir.Z then return nil end
    local dist = (maxDist and maxDist > 0) and math.min(mag, maxDist) or mag
    return _avoidWhitelist(origin, dir, dist), dist
end

__ctnEnv.HB_CLAMP = CTN_NO_VIRTUALIZE(function(pos, preferredPart, origin)
    if typeof(pos) ~= "Vector3" or pos.X ~= pos.X or not settings.Hitbox.Enabled then return pos end
    if typeof(origin) ~= "Vector3" then origin = camera.CFrame.Position end
    if preferredPart and preferredPart.Parent then
        local char = preferredPart.Parent
        local root = char:FindFirstChild("HumanoidRootPart")
        local c = root and state.HitboxCache[root]
        local hum = char:FindFirstChildOfClass("Humanoid")
        local humState = hum and hum:GetState()
        local airborne = hum and (hum.PlatformStand or humState == Enum.HumanoidStateType.Physics or humState == Enum.HumanoidStateType.Ragdoll or humState == Enum.HumanoidStateType.FallingDown or humState == Enum.HumanoidStateType.GettingUp)
        if not c or not c.part or not c.part.Parent or airborne then return preferredPart.Position end
        if _hbSegmentIntersectsBox(origin, pos, c.part) then return preferredPart.Position end
        return pos
    end
    local bestRoot, bestD = nil, nil
    for root, c in services._pairs(state.HitboxCache) do
        if root.Parent and c and _hbSegmentIntersectsBox(origin, pos, c.part) then
            local d = (root.Position - pos).Magnitude
            if not bestD or d < bestD then bestRoot, bestD = root, d end
        end
    end
    if bestRoot then
        local char = bestRoot.Parent
        local best, bestPartD = nil, nil
        for _, nm in services._ipairs(__ctnEnv.HB_PARTS) do
            local p = char:FindFirstChild(nm)
            if p then
                local d = (p.Position - pos).Magnitude
                if not bestPartD or d < bestPartD then best, bestPartD = p, d end
            end
        end
        if best then return best.Position end
    end
    return pos
end)

state._silentGunWallClear = function(origin, part)
    if not settings.Silent.Wall then return true end
    if typeof(origin) ~= "Vector3" or not part or not part.Parent then return false end
    local player = _charPlayer(part)
    if not player or not player.Character then return false end
    local offset = part.Position - origin
    local distance = offset.Magnitude
    if distance <= 0.001 or distance ~= distance then return false end
    local params = state._silentGunWallParams
    if not params then
        params = RaycastParams.new()
        params.FilterType = Enum.RaycastFilterType.Exclude
        params.RespectCanCollide = true
        state._silentGunWallParams = params
    end
    local ignore = {}
    if LocalPlayer.Character then table.insert(ignore, LocalPlayer.Character) end
    table.insert(ignore, player.Character)
    params.FilterDescendantsInstances = ignore
    return workspace:Raycast(origin, offset, params) == nil
end

state._vavilonGunPack = table.pack or function(...)
    return { n = select("#", ...), ... }
end
state._vavilonGunUnpack = unpack or table.unpack

local _gh, _old
-- v522: copy lite - a hostile GunHandler module could kill the whole load
local _ok, _res = false, nil
if not state._isCopy then
_ok, _res = pcall(function()
    return require(services.ReplicatedStorage.Modules.GunHandler)
end)
end
if _ok and type(_res) == "table" and type(_res.getAim) == "function" then
    _gh = _res
    _old = _gh.getAim
    -- v299: with repeated injects in ONE session a dead getAim wrapper stayed
    -- chained (the old instance never restored it), so every new inject wrapped
    -- the previous wrapper and the C stack overflowed. The registry keeps the
    -- TRUE original per module - a re-inject always wraps the original, never a layer.
    if type(getgenv) == "function" then
        if rawequal(getgenv().VAVILON_GUN_MOD, _gh) and type(getgenv().VAVILON_GUN_ORIG) == "function" then
            _old = getgenv().VAVILON_GUN_ORIG
        else
            getgenv().VAVILON_GUN_MOD = _gh
            getgenv().VAVILON_GUN_ORIG = _old
        end
    end
    _gh.getAim = CTN_NO_VIRTUALIZE(function(origin, maxDist, ...)
        local _origin, _maxDist = origin, maxDist
        if origin == _gh then
            _origin = maxDist
            _maxDist = ...
        end
        -- v156: pass through untouched after eject - a stale hook layer broke all shooting
        if state._killed or __ctnEnv.CTN_DEAD() then return _old(origin, maxDist, ...) end
        local silentPart, silentAllowed
        if _silentOn() and typeof(_origin) == "Vector3" then
            local okAim, sdir, sdist = pcall(function()
                local aimPos, aimPart = _silentAimPos()
                silentPart = aimPart
                if not aimPart or not aimPart.Parent or not aimPart:IsA("BasePart") or typeof(aimPos) ~= "Vector3" then return nil end
                local player = _charPlayer(aimPart)
                if not player or player == LocalPlayer or _tagOf(player) == "whitelist" then return nil end
                local character = player.Character
                local humanoid = character and character:FindFirstChildOfClass("Humanoid")
                if not humanoid then return nil end
                if settings.Silent.Live and (humanoid.Health <= 0 or _checkKnock(character)) then return nil end
                local automatic = state._atAimOn
                    or ((settings.Strafe.Enabled or settings.AutoTarget.Enabled) and _strafeTarget ~= nil)
                local tool = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Tool")
                if tool and not automatic and not state._isGunTool(tool) then return nil end
                local ammo = tool and state._gunAmmoOf and state._gunAmmoOf(tool)
                if type(ammo) == "number" and ammo <= 0 then return nil end
                local offset = aimPos - _origin
                local distance = offset.Magnitude
                local limit = tonumber(settings.Silent.MaxDist) or 500
                if limit <= 0 then limit = 500 end
                if type(_maxDist) == "number" and _maxDist > 0 then limit = math.min(limit, _maxDist) end
                if tool and state._triggerToolRange then
                    local toolRange = state._triggerToolRange(tool)
                    if toolRange > 0 then limit = math.min(limit, toolRange) end
                end
                if distance <= 0.0001 or distance ~= distance or distance > limit + 0.5 then return nil end
                if not automatic and not settings.Silent.VoidTarget then
                    local screen, onScreen = camera:WorldToViewportPoint(aimPart.Position)
                    local fov = tonumber(settings.Silent.FOV) or 1000
                    if not screen or not onScreen or screen.Z <= 0 or fov <= 0 then return nil end
                    local mouse = _mouseViewportPosition()
                    if (Vector2.new(screen.X, screen.Y) - mouse).Magnitude > fov * 1.25 then return nil end
                end
                if not state._silentGunWallClear(_origin, aimPart) then return nil end
                silentAllowed = true
                return _aimDirection(_origin, aimPos, limit)
            end)
            if okAim and typeof(sdir) == "Vector3" and typeof(sdist) == "number"
                and sdir.X == sdir.X and sdir.Y == sdir.Y and sdir.Z == sdir.Z
                and sdist == sdist and sdist > 0 then return sdir, sdist end
            if settings.Hitbox.Enabled and silentAllowed and silentPart and silentPart.Parent then
                local okFallback, fallbackDir, fallbackDist = pcall(_aimDirection, _origin, silentPart.Position, _maxDist)
                if okFallback and typeof(fallbackDir) == "Vector3" and typeof(fallbackDist) == "number"
                    and fallbackDir.X == fallbackDir.X and fallbackDir.Y == fallbackDir.Y and fallbackDir.Z == fallbackDir.Z
                    and fallbackDist == fallbackDist and fallbackDist > 0 then
                    return fallbackDir, fallbackDist
                end
            end
        end
        local _results = state._vavilonGunPack(_old(origin, maxDist, ...))
        local fdir, fdist = _results[1], _results[2]
        if settings.Hitbox.Enabled and typeof(_origin) == "Vector3"
            and typeof(fdir) == "Vector3" and typeof(fdist) == "number" then
            local aimPos = _origin + fdir * fdist
            local fallbackPart = silentAllowed and silentPart or nil
            local clamped = __ctnEnv.HB_CLAMP(aimPos, fallbackPart, _origin)
            if clamped ~= aimPos then
                local off = clamped - _origin
                local mag = off.Magnitude
                if mag > 0.0001 and mag == mag then
                    fdir = off.Unit
                    fdist = (_maxDist and _maxDist > 0) and math.min(mag, _maxDist) or mag
                end
            end
        end
        if fdir and typeof(fdir) == "Vector3" and typeof(_origin) == "Vector3" then
            fdir = _avoidWhitelist(_origin, fdir, fdist)
        end
        _results[1], _results[2] = fdir, fdist
        return state._vavilonGunUnpack(_results, 1, _results.n)
    end)
end

local _namecallOk = false
state._installShotHook = CTN_NO_VIRTUALIZE(function()
    -- v514: copies rename the remote - use whatever detection resolved,
    -- only fall back to the exact MainEvent lookup for the real game
    local _mainEvent = state.GameRemote or state._mainRemoteOf()
        or services.ReplicatedStorage:WaitForChild("MainEvent", 15)
    if state._isCopy and (state._hookInstN or 0) < 4 then
        state._hookInstN = (state._hookInstN or 0) + 1
        pcall(function() VAVILON_LOG("[Vavilon] hookdiag: installing shot hook, remote=" .. tostring(_mainEvent and _mainEvent:GetFullName() or "nil")) end)
    end
    if not (_mainEvent and type(hookmetamethod) == "function" and type(newcclosure) == "function") then
        if state._isCopy then pcall(function() VAVILON_LOG("[Vavilon] hookdiag: shot hook NOT installed - no hookmetamethod/newcclosure in this executor") end) end
        return
    end
    local _unpack = unpack or table.unpack
    local _namecall
    local _ncWrap = newcclosure(function(self, ...)
        local _mth = getnamecallmethod()
        -- v517: the MAINEVENT copy fired shots with NO FireServer through
        -- the detected remote at all - shots leave through some other
        -- remote/function. Log every remote call (capped) so the real shot
        -- path shows up in F9.
        if state._isCopy and _mth == "FireServer" and typeof(self) == "Instance" and self:IsA("RemoteEvent") then
            -- v527: remember every command the copy fires so Copy Scan can
            -- point hookless at the aim command this copy actually uses
            local _a0 = (...)
            if type(_a0) == "string" then
                if not state._copyCmdArgs then state._copyCmdArgs = {} end
                state._copyCmdArgs[_a0] = true
            end
        end
        if state._isCopy and (state._copyCmdN or 0) < 12 and typeof(self) == "Instance" and (self:IsA("RemoteEvent") or self:IsA("RemoteFunction")) then
            if not state._copyCmds then state._copyCmds = {} end
            local _sig = _mth .. "|" .. self:GetFullName()
            if not state._copyCmds[_sig] then
                state._copyCmds[_sig] = true
                state._copyCmdN = (state._copyCmdN or 0) + 1
                local _a1, _an = (...), select("#", ...)
                pcall(function() VAVILON_LOG("[Vavilon] copydiag: " .. self:GetFullName() .. " " .. _mth .. " arg1=" .. tostring(_a1) .. " args=" .. tostring(_an)) end)
            end
        end
        if self == _mainEvent then
            -- v207 (LuaProtect): the MainEvent branch keeps its checks; the
            -- common path (any non-MainEvent namecall) is one method compare
            -- plus the v249 watch guard below
            if _mth ~= "FireServer" or state._killed or __ctnEnv.CTN_DEAD() then return _namecall(self, ...) end
            local _n = select("#", ...)
            local args = { ... }
            if _mth == "FireServer" and args[1] == "Shoot" and not _silentOn()
                and _Camlock.Active and _Camlock.Target and state._camWallCheckEnabled() then
                local camWallPos, camWallPart = state._camGetVisibleHitPosition(_Camlock.Target)
                if not camWallPos or not camWallPart then return end
            end
            -- v416: first 3 shots always print the silent state - this is the
            -- only way to see whether silent picked a target and where it
            -- pointed, without asking the user to pre-set VAVILON_DEBUG
            if type(args[1]) == "string" and (args[1] == "Shoot" or args[1] == "UpdateMousePos" or args[1] == "GetMousePos") and (state._shotDiagN or 0) < 3 then
                state._shotDiagN = (state._shotDiagN or 0) + 1
                local _diagOk, _diagPos = pcall(_silentAimPos)
                pcall(function()
                    local _dp = _diagOk and _diagPos or nil
                    VAVILON_LOG("[Vavilon] shot diag #" .. tostring(state._shotDiagN) .. ": cmd=" .. tostring(args[1]) .. " silentOn=" .. tostring(_silentOn()) .. " aimPos=" .. (_dp and string.format("%.1f,%.1f,%.1f", _dp.X, _dp.Y, _dp.Z) or "nil") .. " arg2=" .. typeof(args[2]) .. " profile=" .. tostring(state.GameProfile))
                end)
            end
            -- v506 (rewritten v512): remember OUR shot times - hit
            -- visuals/sounds must only fire for damage caused by our own
            -- shots, never by other players fighting the same person
            if not state._shotTgt then
                state._shotTgt = function()
                    if _silentOn() and state._lastSilentPlr then return state._lastSilentPlr end
                    if not _silentOn() and _Camlock.Active and _Camlock.Target then return _Camlock.Target end
                    local _hct = state._hcHitTarget
                    if _hct and _hct.plr and _hct.plr.Parent and os.clock() - (_hct.t or 0) <= 3 then return _hct.plr end
                    return nil
                end
            end
            if args[1] == "Shoot" then
                state._myShotAt = os.clock()
                state._myShotTgt = state._shotTgt()
                if (state._shotSeenN or 0) < 5 then
                    state._shotSeenN = (state._shotSeenN or 0) + 1
                    pcall(function() VAVILON_LOG("[Vavilon] hitdiag: shot packet cmd=Shoot tgt=" .. tostring(state._myShotTgt and state._myShotTgt.Name or "none")) end)
                end
            end
            if _silentOn() and (not (_gh and _old and not state._isCopy and state.GameProfile == "DaHood") or settings.Hitbox.Enabled) then
                if args[1] == "UpdateMousePos" or args[1] == "UpdateMousePosUnscoped" then
                    -- Da Hood path (unchanged since v156)
                    local npos, npart = _silentAimPos()
                    if npos then args[2] = npos end
                elseif state.GameProfile == "HoodCustoms" and args[1] == "GetMousePos" then
                    -- v305: Hood Customs path - its client reports the aim point
                    -- through a separate GetMousePos packet; Da Hood never sends
                    -- this command, so the Da Hood branch above is untouched
                    local npos, npart = _silentAimPos()
                    if npos then args[2] = npos end
                end
            end
            if settings.Hitbox.Enabled and not _silentOn() and (args[1] == "UpdateMousePos" or args[1] == "UpdateMousePosUnscoped" or args[1] == "GetMousePos") and typeof(args[2]) == "Vector3" then
                args[2] = __ctnEnv.HB_CLAMP(args[2])
            end
            if settings.Hitbox.Enabled and args[1] == "Shoot" then
                local shotPart
                if _silentOn() then
                    local _, currentPart = _silentAimPos()
                    shotPart = currentPart
                end
                if not (_silentOn() and shotPart) then
                    if type(args[2]) == "table" and typeof(args[2].AIM) == "Vector3" then
                        local shotOrigin = typeof(args[2].ORIGIN) == "Vector3" and args[2].ORIGIN or nil
                        args[2].AIM = __ctnEnv.HB_CLAMP(args[2].AIM, shotPart, shotOrigin)
                    elseif typeof(args[2]) == "Vector3" then
                        args[2] = __ctnEnv.HB_CLAMP(args[2], shotPart)
                    end
                end
            end
            return _namecall(self, _unpack(args, 1, _n))
        end
        return _namecall(self, ...)
    end)
    _namecall = hookmetamethod(game, "__namecall", _ncWrap)
    state._unhookNamecall = function()
        pcall(function() hookmetamethod(game, "__namecall", _namecall) end)
    end
    -- v206: storm breaker can drop/restore this hook without a reload
    pcall(function()
        local _hkN = type(getgenv) == "function" and getgenv().VAVILON_HOOKS or nil
        if _hkN then
            _hkN.unhookNamecall = state._unhookNamecall
            _hkN.rehookNamecall = function()
                pcall(function() hookmetamethod(game, "__namecall", _ncWrap) end)
            end
        end
    end)
    _namecallOk = true
    if state._isCopy then pcall(function() VAVILON_LOG("[Vavilon] hookdiag: shot hook installed") end) end
end)
-- v522: copies with a namecall detector (their kick cites namecallInstance)
-- crash the load while the hook is installed. In copies the hook goes in
-- ONLY when silent or camlock is first enabled; the real game keeps the
-- old install-on-load behavior.
if state._isCopy then
    -- v533: copies never auto-install the namecall hook - their detectors
    -- flag exactly that and kill the session. Silent inside a copy runs on
    -- the mouse index hook alone (Hookless OFF) or on packets (Hookless ON);
    -- the namecall hook only ever goes up through the manual Copy Scan.
    state._shotHookPending = false
else
    task.spawn(state._installShotHook)
end

local _mouseHitOk = false
-- v523: copies - same deferred install as the namecall hook. A copy's
-- detector that flags hookmetamethod'd indexes must not see this on load;
-- it goes in only when silent is first enabled. The real game keeps the
-- install-on-load behavior.
state._installIndexHook = CTN_NO_VIRTUALIZE(function()
    if type(hookmetamethod) ~= "function" or type(newcclosure) ~= "function" then return end
    local okH = pcall(function()
        local _oldIndex
        local _idxWrap
        _idxWrap = newcclosure(function(t, k)
            -- v207 (LuaProtect): the overwhelming majority of property reads
            -- never touch the silent-aim path - compare the cheap userdata
            -- identity FIRST so the common path is one comparison + direct
            -- passthrough (no getgenv() call per property read)
            if t == mouse and (k == "Hit" or k == "Target") then
                -- v156: a dead layer (after eject) must pass through instantly
                if state._killed or __ctnEnv.CTN_DEAD() then return _oldIndex(t, k) end
                if settings.Silent.Enabled and _silentOn() and not (_gh and _old and not state._isCopy and state.GameProfile == "DaHood") then
                    local pos, part = _silentAimData()
                    if part and part.Parent then
                        if k == "Target" then return part end
                        local clampedPos = __ctnEnv.HB_CLAMP(pos, part)
                        if clampedPos and clampedPos.X == clampedPos.X then return CFrame.new(clampedPos) end
                    end
                end
            end
            return _oldIndex(t, k)
        end)
        _oldIndex = hookmetamethod(game, "__index", _idxWrap)
        state._unhookIndex = function()
            pcall(function() hookmetamethod(game, "__index", _oldIndex) end)
        end
        -- v206: storm breaker can drop/restore this hook without a reload
        pcall(function()
            local _hkI = type(getgenv) == "function" and getgenv().VAVILON_HOOKS or nil
            if _hkI then
                _hkI.unhookIndex = state._unhookIndex
                _hkI.rehookIndex = function()
                    pcall(function() hookmetamethod(game, "__index", _idxWrap) end)
                end
            end
        end)
    end)
    if okH then
        _mouseHitOk = true
        if state._isCopy then pcall(function() VAVILON_LOG("[Vavilon] hookdiag: mouse index hook installed") end) end
    end
end)
if state._isCopy then
    state._indexHookPending = true
    table.insert(state.Connections, services.RunService.Heartbeat:Connect(function()
        if state._indexHookPending and settings.Silent.Enabled and not settings.Silent.Hookless then
            state._indexHookPending = false
            task.spawn(state._installIndexHook)
        end
    end))
else
    if not (_gh and _old and not state._isCopy and state.GameProfile == "DaHood") then task.spawn(state._installIndexHook) end
end

local _spreadLib, _originalRoll
-- v386: Hood Customs has no Spread module at all - the v305 name search never
-- found one in months of logs, so the hook attempts are Da Hood only now
if state.GameProfile ~= "HoodCustoms" then
    -- v519: copies kept the load hostage here - a missing Modules folder
    -- stalled the whole load for 15s, and a hostile Spread module could
    -- crash it fatally (a stack overflow is unprintable: it surfaces as
    -- "error in error handling"). The spread hook is optional and the 5s
    -- keep-alive below re-applies it anyway - try it detached, never
    -- block or kill the main load.
    task.spawn(function()
        pcall(function()
            -- v520: copy lite - do not touch the copy's modules at all
            if state._isCopy then return end
            local rs = services.ReplicatedStorage
            local mods = rs:FindFirstChild("Modules") or rs:WaitForChild("Modules", 10)
            if not mods then return end
            local gs = mods:FindFirstChild("GunHandler") or mods:WaitForChild("GunHandler", 10)
            if not gs then return end
            local sl = gs:FindFirstChild("Spread") or gs:WaitForChild("Spread", 10)
            if not sl then return end
            _spreadLib = require(sl)
        end)
    end)
end
state._unhookSpread = function()
    pcall(function()
        if _spreadLib and _originalRoll and _spreadLib.roll == state._spreadHook then
            _spreadLib.roll = _originalRoll
        end
    end)
end
-- v206: storm breaker can drop/restore the spread hook too
pcall(function()
    local _hkS = type(getgenv) == "function" and getgenv().VAVILON_HOOKS or nil
    if _hkS then
        _hkS.unhookSpread = state._unhookSpread
        _hkS.rehookSpread = function()
            pcall(function()
                if _spreadLib and state._spreadHook then _spreadLib.roll = state._spreadHook end
            end)
        end
    end
end)

if _spreadLib and type(_spreadLib.roll) == "function" then
    _originalRoll = _spreadLib.roll
    local function _scaleVec(v)
        local tv = typeof(v)
        if tv == "Vector3" or tv == "number" then
            return v * (settings.Silent.Spread / 100)
        end
        return v
    end
    state._spreadHook = CTN_NO_VIRTUALIZE(function(...)
        if type(checkcaller) == "function" and checkcaller() then return _originalRoll(...) end
        local result = _originalRoll(...)
        if typeof(result) == "table" then
            local scaled = table.create(#result)
            for i = 1, #result do scaled[i] = _scaleVec(result[i]) end
            return scaled
        end
        return _scaleVec(result)
    end)
    _spreadLib.roll = state._spreadHook
end
-- v144: keep the spread hook alive - if the game reloads the Spread module the hook
-- silently drops and vanilla spread comes back "momentarily"
table.insert(state.Connections, services.RunService.Heartbeat:Connect(function()
    if state.GameProfile == "HoodCustoms" then return end
    if os.clock() < (state._spreadNext or 0) then return end
    state._spreadNext = os.clock() + 5
    if state._spreadHook then
        if _spreadLib and _spreadLib.roll ~= state._spreadHook then
            _originalRoll = _spreadLib.roll
            _spreadLib.roll = state._spreadHook
        end
        return
    end
    pcall(function()
        local gs = services.ReplicatedStorage:FindFirstChild("Modules")
        gs = gs and gs:FindFirstChild("GunHandler")
        local sl = gs and gs:FindFirstChild("Spread")
        if sl then
            local lib = require(sl)
            if type(lib) == "table" and type(lib.roll) == "function" then
                _spreadLib = lib
                _originalRoll = lib.roll
                local function _scaleVec2(v)
                    local tv = typeof(v)
                    if tv == "Vector3" or tv == "number" then
                        return v * (settings.Silent.Spread / 100)
                    end
                    return v
                end
                state._spreadHook = CTN_NO_VIRTUALIZE(function(...)
                    if type(checkcaller) == "function" and checkcaller() then return _originalRoll(...) end
                    local result = _originalRoll(...)
                    if typeof(result) == "table" then
                        local scaled = table.create(#result)
                        for i = 1, #result do scaled[i] = _scaleVec2(result[i]) end
                        return scaled
                    end
                    return _scaleVec2(result)
                end)
                lib.roll = state._spreadHook
            end
        end
    end)
    if not state._spreadHook then
        pcall(function()
            for _, d in ipairs(services.ReplicatedStorage:GetDescendants()) do
                if d:IsA("ModuleScript") and d.Name:lower():find("spread", 1, true) then
                    local lib = require(d)
                    if type(lib) == "table" and type(lib.roll) == "function" then
                        _spreadLib = lib
                        _originalRoll = lib.roll
                        local function _scaleVec2(v)
                            local tv = typeof(v)
                            if tv == "Vector3" or tv == "number" then
                                return v * (settings.Silent.Spread / 100)
                            end
                            return v
                        end
                        state._spreadHook = CTN_NO_VIRTUALIZE(function(...)
                            if type(checkcaller) == "function" and checkcaller() then return _originalRoll(...) end
                            local result = _originalRoll(...)
                            if typeof(result) == "table" then
                                local scaled = table.create(#result)
                                for i = 1, #result do scaled[i] = _scaleVec2(result[i]) end
                                return scaled
                            end
                            return _scaleVec2(result)
                        end)
                        lib.roll = state._spreadHook
                    end
                    break
                end
            end
        end)
    end
end))

-- v386: the Spread/gun-module diagnostics are gone - no Spread module exists in HC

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
_main.Size = UDim2.fromOffset(980, 640)
_main.Position = UDim2.fromScale(0.5, 0.5)
_main.AnchorPoint = Vector2.new(0.5, 0.5)
_main.BackgroundColor3 = themes["Dark"].Main
_main.BorderSizePixel = 0
_main.Parent = ScreenGui
Instance.new("UICorner", _main).CornerRadius = UDim.new(0, 10)
local _uiScale = Instance.new("UIScale")
_uiScale.Scale = settings.UIScale
_uiScale.Parent = _main


-- v562: Terminal theme font walker - swaps the Gotham family for the
-- monospace Code font on light themes and restores the exact original font
-- per instance when switching back (weak-key map, no leaks)
do
    local fontMap = {
        [Enum.Font.Gotham] = Enum.Font.Code,
        [Enum.Font.GothamBold] = Enum.Font.Code,
        [Enum.Font.GothamMedium] = Enum.Font.Code,
        [Enum.Font.GothamBlack] = Enum.Font.Code,
        [Enum.Font.GothamSemibold] = Enum.Font.Code,
    }
    state._fontOrig = setmetatable({}, { __mode = "k" })
    state._applyThemeFont = function(root)
        root = root or ScreenGui
        local want = state.Current == "Terminal"
        local function walk(o)
            if o:IsA("TextLabel") or o:IsA("TextButton") or o:IsA("TextBox") then
                if want then
                    local m = fontMap[o.Font]
                    if m then
                        if state._fontOrig[o] == nil then state._fontOrig[o] = o.Font end
                        o.Font = m
                    end
                else
                    local orig = state._fontOrig[o]
                    if orig then
                        o.Font = orig
                        state._fontOrig[o] = nil
                    end
                end
            end
            for _, c in ipairs(o:GetChildren()) do walk(c) end
        end
        walk(root)
    end
end

-- =====================================================================
-- v201 UI FX LAYER - toasts, ripples, window polish, open animation
-- Additive only: helper signatures, config keys, state.Elements and the
-- _replaceThemeColors contract are untouched. New instances use theme
-- colors from the map so automatic retheming keeps working.
-- =====================================================================

-- v208: the soft black drop shadow frame was removed by request (the crisp
-- theme stroke below still gives the window its outline)
do
-- crisp outer stroke (UIStroke color = theme Stroke -> auto-retheme)
local _mainStroke = Instance.new("UIStroke")
_mainStroke.Color = themes["Dark"].Stroke
_mainStroke.Thickness = 1
_mainStroke.Transparency = 0.35
_mainStroke.Parent = _main

-- thin breathing accent strip along the top edge
local _accentBar = Instance.new("Frame")
_accentBar.Name = "_vavilonAccentBar"
_accentBar.Size = UDim2.new(1, -24, 0, 2)
_accentBar.Position = UDim2.new(0, 12, 0, 0)
_accentBar.BackgroundColor3 = themes["Dark"].Accent
_accentBar.BackgroundTransparency = 0.25
_accentBar.BorderSizePixel = 0
_accentBar.ZIndex = 6
_accentBar.Parent = _main
Instance.new("UICorner", _accentBar).CornerRadius = UDim.new(1, 0)
do
    local _accentGrad = Instance.new("UIGradient")
    _accentGrad.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, themes["Dark"].Accent),
        ColorSequenceKeypoint.new(0.5, Color3.new(1, 1, 1)),
        ColorSequenceKeypoint.new(1, themes["Dark"].Accent),
    })
    _accentGrad.Parent = _accentBar
end
pcall(function()
    services.TweenService:Create(_accentBar, TweenInfo.new(2.2, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { BackgroundTransparency = 0.6 }):Play()
end)
end

-- bottom-right toast stack (toggle feedback, status notes)
-- (kept on state so the main chunk stays under the 200-local limit)
do
    local _toastHolder = Instance.new("Frame")
    _toastHolder.Name = "_vavilonToasts"
    _toastHolder.AnchorPoint = Vector2.new(1, 1)
    _toastHolder.Position = UDim2.new(1, -14, 1, -16)
    _toastHolder.Size = UDim2.new(0, 250, 0, 420)
    _toastHolder.BackgroundTransparency = 1
    _toastHolder.ZIndex = 90
    _toastHolder.Parent = _main
    local tl = Instance.new("UIListLayout")
    tl.FillDirection = Enum.FillDirection.Vertical
    tl.HorizontalAlignment = Enum.HorizontalAlignment.Right
    tl.VerticalAlignment = Enum.VerticalAlignment.Bottom
    tl.Padding = UDim.new(0, 6)
    tl.SortOrder = Enum.SortOrder.LayoutOrder
    tl.Parent = _toastHolder
    state._toastHolderRef = _toastHolder
end

state._modSeen = state._modSeen or {}
task.spawn(function()
    while not state._killed do
        pcall(function()
            do
                local _names = string.lower(settings.ModDetect.Names or "")
                local _hc = (state.GameProfile == "HoodCustoms")
                for _, plr in ipairs(services.Players:GetPlayers()) do
                    if plr ~= LocalPlayer and not state._modSeen[plr.UserId] then
                        local _why = nil
                        local _ln = string.lower(plr.Name)
                        local _ld = string.lower(plr.DisplayName or plr.Name)
                        for _rawTok in string.gmatch(_names, "[^,;]+") do
                            local _tok = _rawTok:gsub("^%s+", ""):gsub("%s+$", "")
                            if _tok ~= "" and (_ln == _tok or _ld == _tok or _ln:find(_tok, 1, true) or _ld:find(_tok, 1, true)) then
                                _why = "name list"
                                break
                            end
                        end
                        if not _why then
                            local _gid = _hc and 15018995 or 10604500
                            local _minRank = _hc and 250 or 1
                            local okR, rank = pcall(function() return plr:GetRankInGroup(_gid) end)
                            if okR and type(rank) == "number" and rank >= _minRank then
                                _why = "staff group rank " .. rank
                            end
                        end
                        if _why then
                            state._modSeen[plr.UserId] = true
                            VAVILON_LOG("[Vavilon] MOD DETECTED: " .. plr.Name .. " (" .. _why .. ")")
                            pcall(function() state._toast("MOD: " .. plr.Name .. " - " .. _why, Color3.fromRGB(255, 80, 80)) end)
                            if settings.ModDetect.AutoLeave then
                                pcall(function() LocalPlayer:Kick("Vavilon: moderator detected - " .. plr.Name) end)
                            end
                        end
                    end
                end
            end
        end)
        task.wait(10)
    end
end)
state._toast = function(text, accent)
    pcall(function()
        state._toastSeq = (state._toastSeq or 0) + 1
        -- v202: keep a history for the notification center
        state._toastLog = state._toastLog or {}
        table.insert(state._toastLog, { t = os.clock(), text = tostring(text) })
        if #state._toastLog > 40 then table.remove(state._toastLog, 1) end
        accent = accent or themes[state.Current].Accent
        local holder = state._toastHolderRef
        if not holder or not holder.Parent then return end
        local t = Instance.new("Frame")
        t.Name = "_toast" .. tostring(state._toastSeq)
        t.LayoutOrder = state._toastSeq
        t.Size = UDim2.new(1, 0, 0, 30)
        t.BackgroundColor3 = Color3.fromRGB(22, 22, 30)
        t.BackgroundTransparency = 1
        t.BorderSizePixel = 0
        t.ZIndex = 91
        t.Parent = holder
        Instance.new("UICorner", t).CornerRadius = UDim.new(0, 8)
        local st = Instance.new("UIStroke")
        st.Color = accent
        st.Thickness = 1
        st.Transparency = 1
        st.ZIndex = 92
        st.Parent = t
        local bar = Instance.new("Frame")
        bar.Size = UDim2.new(0, 3, 1, -8)
        bar.Position = UDim2.new(0, 6, 0.5, -4)
        bar.BackgroundColor3 = accent
        bar.BackgroundTransparency = 1
        bar.BorderSizePixel = 0
        bar.ZIndex = 92
        bar.Parent = t
        Instance.new("UICorner", bar).CornerRadius = UDim.new(1, 0)
        local lbl = Instance.new("TextLabel")
        lbl.Size = UDim2.new(1, -26, 1, 0)
        lbl.Position = UDim2.new(0, 16, 0, 0)
        lbl.BackgroundTransparency = 1
        lbl.Text = tostring(text)
        lbl.TextColor3 = themes[state.Current].Text
        lbl.TextTransparency = 1
        lbl.TextSize = 12
        lbl.Font = Enum.Font.GothamBold
        lbl.TextXAlignment = Enum.TextXAlignment.Left
        lbl.TextTruncate = Enum.TextTruncate.AtEnd
        lbl.ZIndex = 92
        lbl.Parent = t
        -- keep the stack short: drop the oldest toast past 4
        local n = 0
        for _, c in ipairs(holder:GetChildren()) do
            if c:IsA("Frame") then n = n + 1 end
        end
        if n > 4 then
            for _, c in ipairs(holder:GetChildren()) do
                if c:IsA("Frame") and c ~= t then c:Destroy() break end
            end
        end
        services.TweenService:Create(t, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 0.12 }):Play()
        services.TweenService:Create(st, TweenInfo.new(0.2), { Transparency = 0.45 }):Play()
        services.TweenService:Create(bar, TweenInfo.new(0.2), { BackgroundTransparency = 0.1 }):Play()
        services.TweenService:Create(lbl, TweenInfo.new(0.2), { TextTransparency = 0 }):Play()
        task.delay(2.2, function()
            pcall(function()
                services.TweenService:Create(t, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { BackgroundTransparency = 1 }):Play()
                services.TweenService:Create(st, TweenInfo.new(0.25), { Transparency = 1 }):Play()
                services.TweenService:Create(bar, TweenInfo.new(0.25), { BackgroundTransparency = 1 }):Play()
                services.TweenService:Create(lbl, TweenInfo.new(0.25), { TextTransparency = 1 }):Play()
            end)
            task.delay(0.3, function() pcall(function() t:Destroy() end) end)
        end)
    end)
end

-- expanding click ripple (clipped inside the button)
state._ripple = function(btn)
    pcall(function()
        if not btn or not btn.Parent then return end
        btn.ClipsDescendants = true
        local sz = btn.AbsoluteSize
        local m = services.UIS:GetMouseLocation()
        local bp = btn.AbsolutePosition
        local r = Instance.new("Frame")
        r.AnchorPoint = Vector2.new(0.5, 0.5)
        r.BackgroundColor3 = Color3.new(1, 1, 1)
        r.BackgroundTransparency = 0.82
        r.BorderSizePixel = 0
        r.Size = UDim2.new(0, 6, 0, 6)
        r.Position = UDim2.new(0, m.X - bp.X, 0, m.Y - bp.Y)
        r.ZIndex = (btn.ZIndex or 1) + 2
        r.Parent = btn
        Instance.new("UICorner", r).CornerRadius = UDim.new(1, 0)
        local dd = math.max(sz.X, sz.Y) * 2.4
        services.TweenService:Create(r, TweenInfo.new(0.38, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = UDim2.new(0, dd, 0, dd), BackgroundTransparency = 1 }):Play()
        task.delay(0.45, function() pcall(function() r:Destroy() end) end)
    end)
end

-- window pop animation (open / menu-key show)
state._uiPop = function()
    pcall(function()
        _uiScale.Scale = settings.UIScale * 0.9
        services.TweenService:Create(_uiScale, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = settings.UIScale }):Play()
    end)
end
task.delay(0.1, function() state._uiPop() end)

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
Instance.new("UICorner", _bgFrame).CornerRadius = UDim.new(0, 14)
local _bgGrad = Instance.new("UIGradient")
_bgGrad.Rotation = 90
_bgGrad.Parent = _bgFrame
local _bgImage = Instance.new("ImageLabel")
_bgImage.Name = "_bgImage"
_bgImage.Size = UDim2.new(1, 0, 1, 0)
_bgImage.BackgroundTransparency = 1
_bgImage.Image = ""
_bgImage.ImageTransparency = 0
_bgImage.ScaleType = Enum.ScaleType.Crop
_bgImage.ZIndex = 1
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
    -- v458: the window cannot be squashed below this - smaller sizes
    -- collapsed rows and hid icons
    local w = math.clamp(_startSize.X.Offset + dx, 760, 1600)
    local h = math.clamp(_startSize.Y.Offset + dy, 500, 900)
    if _resizeMode == "both" then
        _main.Size = UDim2.fromOffset(w, h)
    elseif _resizeMode == "w" then
        _main.Size = UDim2.new(0, w, _startSize.Y.Scale, _startSize.Y.Offset)
    else
        _main.Size = UDim2.new(_startSize.X.Scale, _startSize.X.Offset, 0, h)
    end
end))
table.insert(state.Connections, services.UIS.InputEnded:Connect(state._sfy(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        _resizeMode = nil
    end
end)))

local _dragBar = Instance.new("Frame")
_dragBar.Size = UDim2.new(1, 0, 0, 46)
_dragBar.BackgroundTransparency = 1
_dragBar.ZIndex = 100
_dragBar.Parent = _main

local _dragging, _dragStart, _startPos, _dragConn
table.insert(state.Connections, _dragBar.InputBegan:Connect(state._sfy(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        _dragging = true
        _dragStart = input.Position
        _startPos = _main.Position
        if _dragConn then _dragConn:Disconnect() end
        _dragConn = services.UIS.InputChanged:Connect(state._sfy(function(move)
            if not _dragging then return end
            if move.UserInputType ~= Enum.UserInputType.MouseMovement and move.UserInputType ~= Enum.UserInputType.Touch then return end
            local delta = move.Position - _dragStart
            _main.Position = UDim2.new(_startPos.X.Scale, _startPos.X.Offset + delta.X, _startPos.Y.Scale, _startPos.Y.Offset + delta.Y)
        end))
    end
end)))
table.insert(state.Connections, services.UIS.InputEnded:Connect(state._sfy(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        _dragging = false
        if _dragConn then _dragConn:Disconnect() _dragConn = nil end
    end
end)))

-- =====================================================================
-- v307: EXTERNAL-STYLE TOP BAR - accent logo mark, wordmark, version tag
-- and a hide button. The sidebar underneath becomes a pure tab list.
-- =====================================================================
do
    local tb = Instance.new("Frame")
    tb.Name = "_topbar"
    tb.Size = UDim2.new(1, 0, 0, 42)
    tb.BackgroundColor3 = themes["Dark"].Panel
    tb.BorderSizePixel = 0
    tb.ZIndex = 8
    tb.Parent = _main
    table.insert(state.Elements, { type = "panelbg", label = tb })
    Instance.new("UICorner", tb).CornerRadius = UDim.new(0, 10)
    do
        local sq = Instance.new("Frame")
        sq.Size = UDim2.new(1, 0, 0, 16)
        sq.Position = UDim2.new(0, 0, 1, -16)
        sq.BackgroundColor3 = themes["Dark"].Panel
        sq.BorderSizePixel = 0
        sq.ZIndex = 8
        sq.Parent = tb
        table.insert(state.Elements, { type = "panelbg", label = sq })
    end
    local tsep = Instance.new("Frame")
    tsep.Name = "_topbarSep"
    tsep.Size = UDim2.new(1, -24, 0, 1)
    tsep.Position = UDim2.new(0, 12, 1, -1)
    tsep.BackgroundColor3 = themes["Dark"].Outline
    tsep.BackgroundTransparency = 0.6
    tsep.BorderSizePixel = 0
    tsep.ZIndex = 9
    tsep.Parent = tb
    table.insert(state.Elements, { type = "line", label = tsep })
    local mark = Instance.new("Frame")
    mark.Size = UDim2.fromOffset(24, 24)
    mark.Position = UDim2.new(0, 12, 0.5, -12)
    mark.BackgroundColor3 = themes["Dark"].Accent
    mark.BorderSizePixel = 0
    mark.ZIndex = 9
    mark.Parent = tb
    Instance.new("UICorner", mark).CornerRadius = UDim.new(0, 7)
    table.insert(state.Elements, { type = "accentline", label = mark })
    local markTxt = Instance.new("TextLabel")
    markTxt.Size = UDim2.new(1, 0, 1, 0)
    markTxt.BackgroundTransparency = 1
    markTxt.Text = "V"
    markTxt.TextColor3 = Color3.fromRGB(15, 15, 18)
    markTxt.Font = Enum.Font.GothamBold
    markTxt.TextSize = 15
    markTxt.ZIndex = 10
    markTxt.Parent = mark
    local verTag = Instance.new("TextLabel")
    verTag.Size = UDim2.new(0, 120, 0, 16)
    verTag.Position = UDim2.new(0, 44, 0, 26)
    verTag.BackgroundTransparency = 1
    verTag.Text = tostring(state.Version or "")
    verTag.TextColor3 = themes["Dark"].Text
    verTag.TextTransparency = 0.45
    verTag.Font = Enum.Font.Gotham
    verTag.TextSize = 10
    verTag.TextXAlignment = Enum.TextXAlignment.Left
    verTag.ZIndex = 10
    -- v316: the version stays in the F9 banner only, not on screen
    verTag.Visible = false
    verTag.Parent = tb
    table.insert(state.Elements, { type = "text", label = verTag })
    local hideBtn = Instance.new("TextButton")
    hideBtn.Name = "_hideBtn"
    hideBtn.Size = UDim2.fromOffset(26, 26)
    hideBtn.Position = UDim2.new(1, -66, 0.5, -13)
    hideBtn.BackgroundTransparency = 1
    hideBtn.Text = "–"
    hideBtn.TextColor3 = themes["Dark"].Text
    hideBtn.TextSize = 18
    hideBtn.Font = Enum.Font.GothamBold
    hideBtn.ZIndex = 10
    hideBtn.Parent = tb
    table.insert(state.Elements, { type = "text", label = hideBtn })
    hideBtn.MouseEnter:Connect(function()
        _playHover()
        pcall(function() services.TweenService:Create(hideBtn, TweenInfo.new(0.12), { TextColor3 = Color3.fromRGB(255, 255, 255) }):Play() end)
    end)
    hideBtn.MouseLeave:Connect(function()
        pcall(function() services.TweenService:Create(hideBtn, TweenInfo.new(0.12), { TextColor3 = themes[state.Current].Text }):Play() end)
    end)
    hideBtn.MouseButton1Click:Connect(function()
        _playClick()
        pcall(function() _main.Visible = false end)
    end)
    state._topbar = tb
end

local _sidebar = Instance.new("Frame")
_sidebar.Name = "_sidebar"
_sidebar.Size = UDim2.new(0, 205, 1, 0)
_sidebar.BackgroundColor3 = themes["Dark"].Sidebar
_sidebar.BorderSizePixel = 0
_sidebar.Parent = _main
Instance.new("UICorner", _sidebar).CornerRadius = UDim.new(0, 12)
do
    local _sbStroke = Instance.new("UIStroke")
    _sbStroke.Color = themes["Dark"].Outline
    _sbStroke.Thickness = 1
    _sbStroke.Transparency = 0.5
    _sbStroke.Parent = _sidebar
    table.insert(state.Elements, { type = "stroke", label = _sbStroke })
end

local _logoGlow = Instance.new("Frame")
_logoGlow.Size = UDim2.new(0, 210, 0, 210)
_logoGlow.Position = UDim2.new(1, -230, 0, 10)
_logoGlow.BackgroundColor3 = themes["Dark"].Accent
_logoGlow.BackgroundTransparency = 0.94
_logoGlow.BorderSizePixel = 0
_logoGlow.ZIndex = 2
_logoGlow.Parent = _main
Instance.new("UICorner", _logoGlow).CornerRadius = UDim.new(1, 0)

local _logoGlow2 = Instance.new("Frame")
_logoGlow2.Size = UDim2.new(0, 170, 0, 170)
_logoGlow2.Position = UDim2.new(0, 40, 1, -200)
_logoGlow2.BackgroundColor3 = themes["Dark"].Accent
_logoGlow2.BackgroundTransparency = 0.95
_logoGlow2.BorderSizePixel = 0
_logoGlow2.ZIndex = 2
_logoGlow2.Parent = _main
Instance.new("UICorner", _logoGlow2).CornerRadius = UDim.new(1, 0)

local _logoGlow3 = Instance.new("Frame")
_logoGlow3.Size = UDim2.new(0, 120, 0, 120)
_logoGlow3.Position = UDim2.new(0.55, 0, 0.45, 0)
_logoGlow3.BackgroundColor3 = themes["Dark"].Accent
_logoGlow3.BackgroundTransparency = 0.965
_logoGlow3.BorderSizePixel = 0
_logoGlow3.ZIndex = 2
_logoGlow3.Parent = _main
Instance.new("UICorner", _logoGlow3).CornerRadius = UDim.new(1, 0)
table.insert(state.Elements, { type = "glow", btn = _logoGlow, btn2 = _logoGlow2, btn3 = _logoGlow3 })
_logoGlow.Visible = false
_logoGlow2.Visible = false
_logoGlow3.Visible = false

-- v201: slow breathing pulse on the logo glows (staggered periods)
pcall(function()
    services.TweenService:Create(_logoGlow, TweenInfo.new(2.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { BackgroundTransparency = 0.9 }):Play()
    services.TweenService:Create(_logoGlow2, TweenInfo.new(3.4, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { BackgroundTransparency = 0.9 }):Play()
    services.TweenService:Create(_logoGlow3, TweenInfo.new(4.2, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { BackgroundTransparency = 0.94 }):Play()
end)

local _title = Instance.new("TextLabel")
_title.Size = UDim2.new(0, 240, 1, 0)
_title.Position = UDim2.new(0, 44, 0, 0)
_title.BackgroundTransparency = 1
_title.Text = "Vavilon"
_title.TextColor3 = themes["Dark"].Text
_title.TextXAlignment = Enum.TextXAlignment.Left
_title.TextYAlignment = Enum.TextYAlignment.Center
_title.Font = Enum.Font.GothamBold
_title.TextSize = 18
_title.ZIndex = 10
_title.Parent = state._topbar or _sidebar

task.spawn(function()
    -- v239: this cosmetic loop is not CTN-wrapped, so while the C stack was
    -- saturated it died loudly with "loadstring:4221: C stack overflow" in F9.
    -- It was only the messenger, not the cause - pcall keeps it silent and
    -- stops it from adding an error line to every storm report.
    pcall(function()
    local info = TweenInfo.new(3.2, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
    while _logoGlow.Parent do
        services.TweenService:Create(_logoGlow, info, { Size = UDim2.new(0, 240, 0, 240), Position = UDim2.new(1, -240, 0, 20), BackgroundTransparency = 0.96 }):Play()
        services.TweenService:Create(_logoGlow2, info, { Size = UDim2.new(0, 190, 0, 190), Position = UDim2.new(0, 50, 1, -190), BackgroundTransparency = 0.97 }):Play()
        services.TweenService:Create(_logoGlow3, info, { Size = UDim2.new(0, 140, 0, 140), Position = UDim2.new(0.52, 0, 0.5, 0), BackgroundTransparency = 0.975 }):Play()
        task.wait(3.2)
        if not _logoGlow.Parent then break end
        services.TweenService:Create(_logoGlow, info, { Size = UDim2.new(0, 210, 0, 210), Position = UDim2.new(1, -230, 0, 10), BackgroundTransparency = 0.94 }):Play()
        services.TweenService:Create(_logoGlow2, info, { Size = UDim2.new(0, 170, 0, 170), Position = UDim2.new(0, 40, 1, -200), BackgroundTransparency = 0.95 }):Play()
        services.TweenService:Create(_logoGlow3, info, { Size = UDim2.new(0, 120, 0, 120), Position = UDim2.new(0.55, 0, 0.45, 0), BackgroundTransparency = 0.965 }):Play()
        task.wait(3.2)
    end
    end)
end)
local _brandTag = Instance.new("TextLabel")
_brandTag.Size = UDim2.new(0, 180, 1, 0)
_brandTag.Position = UDim2.new(0, 128, 0, 0)
_brandTag.TextYAlignment = Enum.TextYAlignment.Center
_brandTag.BackgroundTransparency = 1
_brandTag.Text = "MadeByVibeRonix"
_brandTag.TextColor3 = themes["Dark"].Text
_brandTag.TextTransparency = 0.35
_brandTag.Font = Enum.Font.Gotham
_brandTag.TextSize = 10
_brandTag.TextXAlignment = Enum.TextXAlignment.Left
_brandTag.ZIndex = 10
_brandTag.Parent = state._topbar or _sidebar

local _sidebarLine = Instance.new("Frame")
_sidebarLine.Size = UDim2.new(1, -24, 0, 1)
_sidebarLine.Position = UDim2.new(0, 12, 0, 70)
_sidebarLine.BackgroundColor3 = themes["Dark"].Outline
_sidebarLine.BackgroundTransparency = 0.7
_sidebarLine.BorderSizePixel = 0
_sidebarLine.ZIndex = 5
_sidebarLine.Parent = _sidebar

local _tabRow = Instance.new("ScrollingFrame")
_tabRow.Size = UDim2.new(1, -16, 1, -148)
_tabRow.Position = UDim2.new(0, 8, 0, 78)
_tabRow.BackgroundTransparency = 1
_tabRow.BorderSizePixel = 0
_tabRow.ScrollBarThickness = 2
_tabRow.ScrollBarImageColor3 = themes["Dark"].Accent
_tabRow.ScrollBarImageTransparency = 0.4
_tabRow.AutomaticCanvasSize = Enum.AutomaticSize.Y
_tabRow.CanvasSize = UDim2.new(0, 0, 0, 0)
_tabRow.ScrollingDirection = Enum.ScrollingDirection.Y
_tabRow.ClipsDescendants = true
_tabRow.ZIndex = 5
_tabRow.Parent = _sidebar
local _tabRowPad = Instance.new("UIPadding")
_tabRowPad.PaddingBottom = UDim.new(0, 6)
_tabRowPad.Parent = _tabRow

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
-- v403: was y=56 with nothing living above the title - a dead band in
-- EVERY tab (the empty area over WHITELIST / COMBAT / etc)
_pageHolder.Size = UDim2.new(1, -30, 1, -24)
_pageHolder.Position = UDim2.new(0, 15, 0, 12)
_pageHolder.BackgroundTransparency = 1
_pageHolder.Parent = _content

local _toggleAvatarPopup, _refreshAvatarFiles
local _avatarPopup

local _footerAvatar = Instance.new("ImageButton")
_footerAvatar.Size = UDim2.fromOffset(44, 44)
_footerAvatar.Position = UDim2.new(0, 12, 1, -58)
_footerAvatar.BackgroundTransparency = 1
_footerAvatar.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
_footerAvatar.AutoButtonColor = false
_footerAvatar.ZIndex = 5
_footerAvatar.Parent = _main
Instance.new("UICorner", _footerAvatar).CornerRadius = UDim.new(1, 0)

local _footerName = Instance.new("TextLabel")
_footerName.Size = UDim2.new(1, -92, 0, 44)
_footerName.Position = UDim2.new(0, 64, 1, -58)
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

-- v201: live session stats (FPS + ping) under the player name
do
local _statsLine = Instance.new("TextLabel")
_statsLine.Name = "_vavilonStats"
_statsLine.Size = UDim2.new(0, 220, 0, 12)
_statsLine.Position = UDim2.new(0, 64, 1, -16)
_statsLine.BackgroundTransparency = 1
_statsLine.Text = "FPS --   PING --"
_statsLine.TextColor3 = Color3.fromRGB(140, 140, 150)
_statsLine.TextSize = 10
_statsLine.Font = Enum.Font.Gotham
_statsLine.TextXAlignment = Enum.TextXAlignment.Left
_statsLine.ZIndex = 5
_statsLine.Visible = false
_statsLine.Parent = _main
table.insert(state.Elements, { type = "text", label = _statsLine })
state._statsLineRef = _statsLine
do
    local _stFrames, _stLast = 0, services._osClock()
    table.insert(state.Connections, services.RunService.Heartbeat:Connect(CTN_NO_VIRTUALIZE(function()
        _stFrames = _stFrames + 1
        local nowS = services._osClock()
        if nowS - _stLast >= 0.5 then
            local fps = services._mathFloor(_stFrames / (nowS - _stLast) + 0.5)
            _stFrames = 0
            _stLast = nowS
            local pingTxt = "--"
            services._pcall(function()
                local ms = LocalPlayer:GetNetworkPing() * 1000
                pingTxt = tostring(math.floor(ms + 0.5)) .. "ms"
            end)
            -- v278: values now shown in the Keybinds HUD; the footer line stays hidden
            state._fpsVal = services._tostring(fps)
            state._pingVal = pingTxt
            services._pcall(function() _statsLine.Text = "FPS " .. services._tostring(fps) .. "   PING " .. pingTxt end)
        end
    end)))
end
end

local function _footerHeadshot()
    pcall(function()
        _footerAvatar.Image = services.Players:GetUserThumbnailAsync(LocalPlayer.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100)
    end)
end
local function _applyFooterAvatar()
    do
        -- v205: skip while a C stack overflow storm is active
        local _stE = __ctnEnv.CTN_STORM_GET()
        if _stE and os.clock() < (_stE.t or 0) then return false end
    end
    if state._avatarBusy then return false end
    state._avatarBusy = true
    local okAV, resAV = pcall(function()
    local ca = settings.CustomAvatar
    local v = (ca and ca.Enabled and type(ca.Image) == "string") and ca.Image or ""
    local applied = false
    if v:sub(1, 5) == "file:" and getcustomasset then
        local path = v:sub(6)
        local okSet, asset = pcall(getcustomasset, path)
        if okSet and asset then
            applied = pcall(function() _footerAvatar.Image = asset end)
        end
        if not applied then
            local ok, content = pcall(readfile, path)
            if ok and type(content) == "string" and #content > 0 then
                local ext = path:lower():match("%.(%w+)$") or "png"
                local fname = "vavilon_avatar_custom." .. ext
                if pcall(writefile, fname, content) then
                    local ok2, asset2 = pcall(getcustomasset, fname)
                    if ok2 and asset2 then
                        applied = pcall(function() _footerAvatar.Image = asset2 end)
                    end
                end
            end
        end
    end
    if not applied then _footerHeadshot() end
    _footerName.Text = (ca and type(ca.Name) == "string" and ca.Name ~= "") and ca.Name or LocalPlayer.DisplayName
    return applied
    end)
    state._avatarBusy = false
    if okAV then return resAV end
    return false
end
state._applyFooterAvatar = _applyFooterAvatar

task.spawn(_applyFooterAvatar)

_footerAvatar.MouseEnter:Connect(function()
    _footerAvatar.BackgroundTransparency = 0.8
end)
_footerAvatar.MouseLeave:Connect(function()
    _footerAvatar.BackgroundTransparency = 1
end)
_footerAvatar.MouseButton1Click:Connect(function()
    if _toggleAvatarPopup then _toggleAvatarPopup() end
end)

local _hint = Instance.new("TextLabel")
_hint.Size = UDim2.new(0, 260, 0, 26)
_hint.Position = UDim2.new(1, -12, 1, -32)
_hint.AnchorPoint = Vector2.new(1, 0)
_hint.BackgroundTransparency = 1
_hint.Text = "F6 to toggle"
_hint.TextColor3 = Color3.fromRGB(130, 130, 140)
_hint.TextSize = 11
_hint.Font = Enum.Font.Gotham
_hint.TextXAlignment = Enum.TextXAlignment.Right
_hint.TextYAlignment = Enum.TextYAlignment.Center
_hint.ZIndex = 5
_hint.Parent = _main

local _showPageFn = nil
local _makeModeMenu = nil

-- =====================================================================
-- v302 UI REDESIGN: hover layer. Control descriptions no longer sit
-- permanently under every function - they live in a tooltip that only
-- appears while the cursor is over the control, together with a soft
-- row highlight. Everything hangs off state (no new chunk locals).
-- =====================================================================
state.Tips = {
    ["Wall Check"] = "Skips targets behind walls - locks only through visible surfaces.",
    ["Live Check"] = "Skips downed and dead bodies - silent only aims at living players.",
    ["Knock Check"] = "Never locks onto knocked (downed) players.",
    ["Silent FOV Radius"] = "Lock-on radius in studs. 1000 covers the whole screen.",
    ["Silent Max Distance"] = "Maximum Silent target distance in studs.",

    ["Show FOV Circle"] = "Draws the working radius as an on-screen circle.",
    ["Auto Prediction (ping)"] = "Predicts lead from your live ping instead of a fixed value.",
    ["Lead Scale (HC)"] = "Multiplies the lead offset. Bullets land behind a moving target - raise it; land in front of them - lower it.",
    ["Auto Lead (adapts to target speed)"] = "Leads moving targets by their real velocity.",
    ["Void Targeting (adaptive - hidden targets)"] = "Keeps working on targets below the map or in the void.",
    ["Silent Prediction"] = "Manual prediction offset applied to every shot.",
    ["Bullet Spread"] = "Random deviation around the locked part. 0 = laser.",
    ["Aim Part"] = "Body part the bullets snap to.",
    ["Only Priority Targets"] = "Locks only on priority players.",
    ["Trigger Bot"] = "Fires automatically when the crosshair is over a target. Right-click the row for Always / Toggle / Hold.",
    ["Trigger FOV"] = "Activation radius of the trigger bot.",
    ["Trigger Delay"] = "Reaction delay before the shot fires.",
    ["Rapid Fire"] = "Removes the fire-rate cap on guns.",
    ["Fire Rate Floor (s)"] = "Minimum delay between shots. Lower = faster.",
    ["Camlock FOV Radius"] = "Camera lock activation radius in studs.",
    ["Max Distance"] = "Targets farther than this are ignored. 0 = no targets.",
    ["Smoothness"] = "Camera easing. 0 = instant snap, higher = smoother follow.",
    ["Prediction"] = "Enables camlock prediction offsets.",
    ["Prediction Value"] = "Prediction strength of the camlock.",
    ["Sticky Aim"] = "Camlock keeps its target until it dies, even outside the FOV.",
    ["Orbit"] = "Flies your character around the selected target. Right-click the row for Always / Toggle / Hold.",
    ["Orbit Select Distance"] = "Maximum distance to grab an orbit target.",
    ["Orbit Radius"] = "Circle radius around the target.",
    ["Orbit Speed"] = "Orbiting speed in studs per second.",
    ["Orbit Height"] = "Height of the orbit above the target.",
    ["Resolver"] = "Corrects desynced (fake-lag) targets before aiming. Works vs desyncers and runners.",
    ["Forgiveness"] = "How far a target may teleport before it counts as desync.",
    ["Refresh Time (s)"] = "How often the position history re-samples. Minimum 0.1.",
    ["Auto Target"] = "Attacks and stomps Auto Target players; whitelisted players are ignored.",
    ["Auto Armor"] = "Buys armor automatically when it breaks or is missing.",
    ["ESP"] = "Draws boxes, names, health and tracers through walls.",
    ["No Clip"] = "Walk through walls. Use the bind to toggle while moving.",
    ["Anti Stomp"] = "Force-resets you the moment you are knocked so nobody can stomp you.",
    ["Hit Sounds"] = "Plays a sound on every hit you land.",
    ["Hit Effect"] = "Flash effect and color on hit.",
    ["Custom Cursor"] = "Clean arrow cursor plus a drawn pointer while the menu is open.",
    ["HUD Layout"] = "Row = one horizontal line, Tab = vertical list.",
    ["Menu Toggle"] = "Key that shows and hides the menu. Ctrl+F opens the settings search while the menu is open.",
}

state._tipHide = function()
    pcall(function()
        local tip = state._tipRef
        if tip and tip.Visible then tip.Visible = false end
    end)
end

state._tipShow = function(anchor, title, body)
    pcall(function()
        if not (anchor and anchor.Parent and body and body ~= "") then return end
        local tip = state._tipRef
        if not tip or not tip.Parent then
            tip = Instance.new("Frame")
            tip.Name = "_vavilonTip"
            tip.BorderSizePixel = 0
            tip.Visible = false
            tip.ZIndex = 95
            tip.Parent = _main
            Instance.new("UICorner", tip).CornerRadius = UDim.new(0, 8)
            local tst = Instance.new("UIStroke")
            tst.Name = "_tst"
            tst.Thickness = 1
            tst.Transparency = 0.65
            tst.ZIndex = 95
            tst.Parent = tip
            local ttl = Instance.new("TextLabel")
            ttl.Name = "_ttl"
            ttl.Size = UDim2.new(1, -16, 0, 15)
            ttl.Position = UDim2.new(0, 8, 0, 5)
            ttl.BackgroundTransparency = 1
            ttl.Font = Enum.Font.GothamBold
            ttl.TextSize = 12
            ttl.TextXAlignment = Enum.TextXAlignment.Left
            ttl.TextTruncate = Enum.TextTruncate.AtEnd
            ttl.ZIndex = 96
            ttl.Parent = tip
            local tbody = Instance.new("TextLabel")
            tbody.Name = "_tbody"
            tbody.Size = UDim2.new(1, -16, 1, -22)
            tbody.Position = UDim2.new(0, 8, 0, 20)
            tbody.BackgroundTransparency = 1
            tbody.Font = Enum.Font.Gotham
            tbody.TextSize = 11
            tbody.TextXAlignment = Enum.TextXAlignment.Left
            tbody.TextYAlignment = Enum.TextYAlignment.Top
            tbody.TextWrapped = true
            tbody.ZIndex = 96
            tbody.Parent = tip
            state._tipRef = tip
        end
        local th = themes[state.Current]
        tip.BackgroundColor3 = th.Panel
        tip.BackgroundTransparency = 0.05
        local tst2 = tip:FindFirstChild("_tst")
        if tst2 then tst2.Color = th.Accent end
        local ttl = tip:FindFirstChild("_ttl")
        local tbody = tip:FindFirstChild("_tbody")
        if not (ttl and tbody) then return end
        ttl.TextColor3 = th.Accent
        tbody.TextColor3 = th.Text
        ttl.Text = tostring(title or "")
        tbody.Text = tostring(body)
        local mw = _main.AbsoluteSize.X
        local mh = _main.AbsoluteSize.Y
        local h = math.clamp(26 + math.ceil(#tostring(body) / 34) * 14, 44, 96)
        tip.Size = UDim2.new(0, 236, 0, h)
        local ax = anchor.AbsolutePosition.X - _main.AbsolutePosition.X
        local ay = anchor.AbsolutePosition.Y - _main.AbsolutePosition.Y
        local px = math.clamp(ax + 6, 4, math.max(4, mw - 242))
        local py = ay + anchor.AbsoluteSize.Y + 4
        if py + h > mh - 4 then py = math.max(4, ay - h - 4) end
        tip.Position = UDim2.fromOffset(px, py)
        if not tip.Visible then
            tip.Visible = true
            tip.BackgroundTransparency = 0.35
            services.TweenService:Create(tip, TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 0.05 }):Play()
        end
    end)
end

state._rowFx = function(row, title, body)
    pcall(function()
        if not row then return end
        -- v308: no card behind controls - rows are transparent and only get
        -- a soft highlight while hovered (v305's dark card read as a black
        -- box around every function inside the groupbox panels)
        row.BackgroundColor3 = themes[state.Current].Main
        row.BackgroundTransparency = 1
        Instance.new("UICorner", row).CornerRadius = UDim.new(0, 10)
        -- v466: inset the row content so labels keep a small gap from the
        -- hover outline instead of touching it
        local _hpad = Instance.new("UIPadding")
        _hpad.PaddingLeft = UDim.new(0, 8)
        _hpad.PaddingRight = UDim.new(0, 4)
        _hpad.Parent = row
        -- v457: cysense-style hover - an accent outline fades in around the
        -- row and the fill brightens, so the button "gains volume"
        local _hst = Instance.new("UIStroke")
        _hst.Color = themes[state.Current].Accent
        _hst.Thickness = 1
        _hst.Transparency = 1
        _hst.Parent = row
        table.insert(state.Elements, { type = "stroke", label = _hst })
        row.MouseEnter:Connect(function()
            _playHover()
            pcall(function()
                services.TweenService:Create(row, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 0.68 }):Play()
                services.TweenService:Create(_hst, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Transparency = 0.25 }):Play()
            end)
            if body then state._tipShow(row, title, body) end
        end)
        row.MouseLeave:Connect(function()
            pcall(function()
                services.TweenService:Create(row, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 1 }):Play()
                services.TweenService:Create(_hst, TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Transparency = 1 }):Play()
            end)
            state._tipHide()
        end)
    end)
end

local function _makeToggle(parent, y, text, key, val, cb, refresh, modes, mode, onMode)
    state.Values[key] = val
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, -20, 0, 34)
    row.Position = UDim2.new(0, 10, 0, y)
    row.BackgroundTransparency = 1
    row.Parent = parent

    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(0.55, 0, 1, 0)
    label.Text = text
    label.TextTruncate = Enum.TextTruncate.AtEnd
    label.TextColor3 = themes[state.Current].Text
    label.TextSize = 13
    label.Font = Enum.Font.GothamBold
    label.BackgroundTransparency = 1
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.Parent = row

    local container = Instance.new("Frame")
    container.Size = UDim2.new(0, 44, 0, 24)
    container.Position = UDim2.new(1, -52, 0.5, -12)
        container.BackgroundColor3 = val and _tabSelectColor or Color3.fromRGB(82, 82, 94)
    container.BackgroundTransparency = val and 0 or 0.35
    container.BorderSizePixel = 0
    container.Parent = row
    Instance.new("UICorner", container).CornerRadius = UDim.new(1, 0)
    -- v201: accent ring around the switch (bright when ON, faint when OFF)
    local cstroke = Instance.new("UIStroke")
    cstroke.Color = _tabSelectColor
    cstroke.Thickness = 1
    cstroke.Transparency = val and 0.2 or 0.8
    cstroke.Parent = container

    local thumb = Instance.new("Frame")
    thumb.Size = UDim2.new(0, 18, 0, 18)
    thumb.Position = val and UDim2.new(1, -21, 0.5, -9) or UDim2.new(0, 3, 0.5, -9)
    thumb.BackgroundColor3 = val and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(18, 18, 22)
    thumb.BorderSizePixel = 0
    thumb.Parent = container
    Instance.new("UICorner", thumb).CornerRadius = UDim.new(1, 0)

    local element = { type = "toggle", container = container, label = label, thumb = thumb, isOn = val, key = key }
    table.insert(state.Elements, element)
    local containerTween, thumbTween, strokeTween, thumbSizeTween
    local thumbTweenVersion = 0

    local function anim(t)
        if containerTween then containerTween:Cancel() end
        if thumbTween then thumbTween:Cancel() end
        if strokeTween then strokeTween:Cancel() end
        containerTween = services.TweenService:Create(container, TweenInfo.new(0.2), {
            BackgroundColor3 = t and _tabSelectColor or Color3.fromRGB(82, 82, 94),
            BackgroundTransparency = t and 0 or 0.35
        })
        containerTween:Play()
        thumbTween = services.TweenService:Create(thumb, TweenInfo.new(0.2), {
            Position = t and UDim2.new(1, -21, 0.5, -9) or UDim2.new(0, 3, 0.5, -9),
            BackgroundColor3 = t and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(18, 18, 22)
        })
        thumbTween:Play()
        pcall(function()
            strokeTween = services.TweenService:Create(cstroke, TweenInfo.new(0.2), { Transparency = t and 0.2 or 0.8 })
            strokeTween:Play()
        end)
    end

    local function toggle()
        val = not val
        element.isOn = val
        state.Values[key] = val
        _playClick()
        anim(val)
        -- v201: thumb pop + toast feedback
        thumbTweenVersion = thumbTweenVersion + 1
        local tweenVersion = thumbTweenVersion
        if thumbSizeTween then thumbSizeTween:Cancel() end
        pcall(function()
            thumbSizeTween = services.TweenService:Create(thumb, TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = UDim2.new(0, 21, 0, 21) })
            thumbSizeTween:Play()
            task.delay(0.08, function()
                if tweenVersion ~= thumbTweenVersion or not thumb.Parent then return end
                pcall(function()
                    thumbSizeTween = services.TweenService:Create(thumb, TweenInfo.new(0.16, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = UDim2.new(0, 18, 0, 18) })
                    thumbSizeTween:Play()
                end)
            end)
        end)
        pcall(function()
            if state._toast then
                state._toast(text .. ":  " .. (val and "ON" or "OFF"), val and themes[state.Current].Accent or Color3.fromRGB(150, 150, 162))
            end
        end)
        if cb then cb(val) end
        if refresh and _showPageFn and state.CurrentTab then
            task.defer(function() _showPageFn(state.CurrentTab) end)
        end
    end

    container.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 then toggle() end
    end)

    if modes then
        element.mode = mode
        row.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton2 then
                _playClick()
                _makeModeMenu(row, element.mode or mode, function(m)
                    element.mode = m
                    if onMode then onMode(m) end
                    task.defer(function() if _showPageFn and state.CurrentTab then _showPageFn(state.CurrentTab) end end)
                end, modes)
            end
        end)
    end
    state._rowFx(row, text, state.Tips[text])
    return row
end

local _modePopup = nil
local _modePopupAnchor = nil
local function _closeModePopup()
    if _modePopup then _modePopup:Destroy() _modePopup = nil end
    _modePopupAnchor = nil
end

_makeModeMenu = function(anchorBtn, current, onPick, options)
    if _modePopup and _modePopupAnchor == anchorBtn then
        _closeModePopup()
        return
    end
    _closeModePopup()
    _modePopupAnchor = anchorBtn
    local opts = options or { "Always", "Toggle", "Hold" }
    local pop = Instance.new("Frame")
    pop.Size = UDim2.new(0, 110, 0, 8 + #opts * 30)
    -- v456: the menu opens UNDER the check circle (left-aligned with it), not off to the side
    local _popHeight = 8 + #opts * 30
    local _anchorTop = anchorBtn.AbsolutePosition.Y
    local _anchorBottom = _anchorTop + anchorBtn.AbsoluteSize.Y
    local _bounds = anchorBtn.Parent
    while _bounds and (not _bounds:IsA("GuiObject") or not _bounds.ClipsDescendants) and _bounds.Parent do
        _bounds = _bounds.Parent
    end
    if not _bounds or not _bounds:IsA("GuiObject") then
        _bounds = _main
    end
    local _scale = _uiScale and _uiScale.Scale or 1
    if _scale <= 0 then _scale = 1 end
    local _mainTop = _main.AbsolutePosition.Y
    local _boundsTop = _bounds.AbsolutePosition.Y
    local _boundsBottom = _boundsTop + _bounds.AbsoluteSize.Y
    local _above = (_anchorTop - _boundsTop) / _scale
    local _below = (_boundsBottom - _anchorBottom) / _scale
    local _popY = (_anchorBottom - _mainTop) / _scale + 4
    if _popHeight > _below and _above > _below then
        _popY = (_anchorTop - _mainTop) / _scale - _popHeight - 4
    end
    pop.Position = UDim2.new(0, (anchorBtn.AbsolutePosition.X - _main.AbsolutePosition.X) / _scale + 4, 0, _popY)
    pop.BackgroundColor3 = themes[state.Current].Panel
    pop.BorderSizePixel = 0
    pop.ZIndex = 60
    pop.Parent = _main
    Instance.new("UICorner", pop).CornerRadius = UDim.new(0, 8)
    _modePopup = pop
    for i, m in ipairs(opts) do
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
        b.MouseButton1Click:Connect(state._sfy(function()
            _playClick()
            onPick(m)
            _closeModePopup()
            task.defer(function()
                if _showPageFn and state.CurrentTab then _showPageFn(state.CurrentTab) end
            end)
        end))
    end
    -- v201: menu fades in with a staggered item reveal
    -- v206: skipped while a C-stack storm is active (tweens = C calls)
    local _stMm = __ctnEnv.CTN_STORM_GET()
    if not (_stMm and os.clock() < (_stMm.t or 0)) then
        local lbls = {}
        for _, c in ipairs(pop:GetChildren()) do
            if c:IsA("TextButton") then table.insert(lbls, c) end
        end
        -- v456: the whole popup fades in and slides up smoothly; items
        -- fade their text AND background with the same stagger
        local _popY = pop.Position
        pop.BackgroundTransparency = 1
        pop.Position = UDim2.new(_popY.X.Scale, _popY.X.Offset, _popY.Y.Scale, _popY.Y.Offset + 8)
        services.TweenService:Create(pop, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 0, Position = _popY }):Play()
        for i, b in ipairs(lbls) do
            local _bgT = b.BackgroundTransparency
            b.TextTransparency = 1
            b.BackgroundTransparency = 1
            services.TweenService:Create(b, TweenInfo.new(0.14 + i * 0.02, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { TextTransparency = 0, BackgroundTransparency = _bgT }):Play()
        end
    end
end


-- =====================================================================
-- v202 UI: notification center + settings search (sidebar top buttons)
-- Both are self-contained popups parented to _main; they close on page
-- switches via state._closeTopPopups and never touch config contracts.
-- Everything lives in one do-block so the main chunk stays under the
-- 200-local compiler limit.
-- =====================================================================
do
-- v208: notification center removed by request (toasts stay as toggle
-- feedback; the Session tab keeps its live event log)
local function _closeSearchPanel()
    if state._searchPanel then pcall(function() state._searchPanel:Destroy() end) state._searchPanel = nil end
end
state._closeTopPopups = function()
    _closeSearchPanel()
    state._tipHide()
end

local function _fmtSessionTime()
    local dt = math.max(0, os.clock() - (state._bootClock or os.clock()))
    return string.format("%d:%02d", math.floor(dt / 60), math.floor(dt % 60))
end

-- v208: notification center panel removed by request

-- ---------------------------- settings search
local _SEARCH_INDEX = {
    { label = "Silent Aim", tab = "Combat", words = "silent aim fov spread prediction knock wall aimbot aim lock" },
    { label = "Camlock", tab = "Combat", words = "camlock camera smooth pull prediction hitpart" },
    { label = "TriggerBot", tab = "Combat", words = "trigger bot auto shoot delay" },
    { label = "Hitbox", tab = "Combat", words = "hitbox head size transparency color" },
    { label = "Orbit / Strafe", tab = "Rage", words = "orbit strafe radius height speed random" },
    { label = "Auto Target", tab = "Rage", words = "auto target stomp kill range" },
    { label = "Rapid Fire", tab = "Rage", words = "rapid fire fire rate" },
    { label = "Resolver", tab = "Rage", words = "resolver forgiveness desync" },
    { label = "Auto Armor", tab = "Shop", words = "auto armor buy shop" },
    { label = "Auto Buy (after death)", tab = "Shop", words = "auto buy guns ammo shop after death" },
    { label = "ESP", tab = "ESP", words = "esp box name health armor distance tracer drawing wallhack chams" },
    { label = "Damage Indicator", tab = "ESP", words = "damage indicator numbers feed hit marker cysense" },
    { label = "Speed / Jump / Spider", tab = "Misc", words = "speed jump spider walkspeed jumppower speedhack hack" },
    { label = "No Clip", tab = "Misc", words = "noclip no clip through walls noclipping" },
    { label = "Anti Stomp", tab = "Misc", words = "anti stomp protect reset" },
    { label = "Hit Sounds", tab = "Visuals", words = "hit sound bubble volume" },
    { label = "Hit Effect", tab = "Visuals", words = "hit effect color time" },
    { label = "World Visuals", tab = "Visuals", words = "fullbright no shadows ambient saturation" },
    { label = "Sky / Fog", tab = "SkyBox", words = "sky fog contrast atmosphere" },
    { label = "Whitelist / Priority", tab = "Whitelist", words = "whitelist priority players ignore" },
    { label = "Headless / Korblox (Avatar)", tab = "Skin Changer", words = "headless korblox avatar leg accessories" },
    { label = "Skin Changer", tab = "Skin Changer", words = "skin changer texture weapon skins galaxy inferno matrix reddeath goldglory" },
    { label = "Theme", tab = "Theme", words = "theme accent color interface background" },
    { label = "Menu Keybind", tab = "Settings", words = "menu keybind key ui sound" },
    { label = "Configs", tab = "Configs", words = "config save load delete setup" },
    { label = "Session Dashboard", tab = "Session", words = "session stats fps ping uptime stomps log" },
    { label = "Click TP", tab = "Misc", words = "click tp teleport point" },
    { label = "Infinite Jump", tab = "Misc", words = "inf jump infinite jump fly" },
    { label = "Save Character (Reset)", tab = "Misc", words = "save reset character respawn" },
    { label = "Fog", tab = "SkyBox", words = "fog color intensity distance remove" },
    { label = "Hitbox Expander", tab = "Combat", words = "hitbox head expand size rage" },
    { label = "Auto Stomp", tab = "Rage", words = "auto stomp spam stomp knock" },
    { label = "Keybinds HUD", tab = "Settings", words = "keybinds hud overlay binds list" },
    { label = "UI Scale", tab = "Settings", words = "ui scale size interface zoom" },
    { label = "UI Sounds", tab = "Settings", words = "ui sound click hover volume preset" },
    { label = "Background", tab = "Theme", words = "background galaxy nebula aurora gradient" },
}

local function _openSearchPanel()
    if state._searchPanel then _closeSearchPanel() return end
    local sb = state._searchBtn
    if not sb or not sb.Parent then return end
    local pop = Instance.new("Frame")
    pop.Name = "_searchPanel"
    pop.Size = UDim2.new(0, 250, 0, 330)
    -- v208: bell is gone - anchor to the search button, open to its left
    pop.Position = UDim2.new(0, sb.AbsolutePosition.X - _main.AbsolutePosition.X - 260, 0, sb.AbsolutePosition.Y - _main.AbsolutePosition.Y + sb.AbsoluteSize.Y + 6)
    pop.BackgroundColor3 = themes[state.Current].Panel
    pop.BorderSizePixel = 0
    pop.ZIndex = 60
    pop.Parent = _main
    Instance.new("UICorner", pop).CornerRadius = UDim.new(0, 10)
    local pst = Instance.new("UIStroke")
    pst.Color = themes[state.Current].Stroke
    pst.Transparency = 0.5
    pst.ZIndex = 61
    pst.Parent = pop
    local box = Instance.new("TextBox")
    box.Size = UDim2.new(1, -20, 0, 28)
    box.Position = UDim2.new(0, 10, 0, 8)
    box.BackgroundColor3 = themes[state.Current].Main
    box.BackgroundTransparency = 0.3
    box.Text = ""
    box.PlaceholderText = "Search settings..."
    box.PlaceholderColor3 = Color3.fromRGB(120, 120, 132)
    box.TextColor3 = themes[state.Current].Text
    box.TextSize = 12
    box.Font = Enum.Font.Gotham
    box.ClearTextOnFocus = false
    box.ZIndex = 61
    -- v489: text sits centered with a left inset like every other input
    box.TextYAlignment = Enum.TextYAlignment.Center
    box.Parent = pop
    Instance.new("UICorner", box).CornerRadius = UDim.new(0, 8)
    do
        local _padS = Instance.new("UIPadding")
        _padS.PaddingLeft = UDim.new(0, 8)
        _padS.Parent = box
    end
    local sf = Instance.new("ScrollingFrame")
    sf.Size = UDim2.new(1, -12, 1, -48)
    sf.Position = UDim2.new(0, 6, 0, 42)
    sf.BackgroundTransparency = 1
    sf.BorderSizePixel = 0
    sf.ScrollBarThickness = 2
    sf.ScrollBarImageColor3 = themes[state.Current].Accent
    sf.ZIndex = 61
    sf.Parent = pop
    local function _render(q)
        -- v206: rebuilding result rows during a C-stack storm just feeds the
        -- saturated hook chain - skip until the pause window is over
        local _stR = __ctnEnv.CTN_STORM_GET()
        if _stR and os.clock() < (_stR.t or 0) then return end
        for _, c in ipairs(sf:GetChildren()) do
            if c:IsA("TextButton") or c:IsA("TextLabel") then c:Destroy() end
        end
        q = string.lower(tostring(q or ""))
        -- v302: scored matching - exact prefix of the label first, then
        -- substring, then keywords, then a fuzzy subsequence pass so even
        -- "slent" finds "Silent Aim". Enter opens the first (best) result.
        local hits = {}
        if q ~= "" then
            for _, e in ipairs(_SEARCH_INDEX) do
                local hay = string.lower(e.label .. " " .. e.tab .. " " .. (e.words or ""))
                local score
                local lpos = string.find(string.lower(e.label), q, 1, true)
                if lpos == 1 then score = 0
                elseif lpos then score = 1
                elseif string.find(hay, q, 1, true) then score = 2
                else
                    local pi, okF = 1, true
                    for ci = 1, #q do
                        local fp = string.find(hay, q:sub(ci, ci), pi, true)
                        if not fp then okF = false break end
                        pi = fp + 1
                    end
                    if okF then score = 3 end
                end
                if score then table.insert(hits, { e = e, s = score }) end
            end
            table.sort(hits, function(a, b)
                if a.s ~= b.s then return a.s < b.s end
                return a.e.label < b.e.label
            end)
        else
            for _, e in ipairs(_SEARCH_INDEX) do table.insert(hits, { e = e, s = 0 }) end
        end
        local n = 0
        state._searchFirst = nil
        for _, h in ipairs(hits) do
            local e = h.e
            -- v326: entries for tabs hidden by the game profile are skipped
            if state.Pages[e.tab] then
            local b = Instance.new("TextButton")
            b.Size = UDim2.new(1, -6, 0, 30)
            b.Position = UDim2.new(0, 3, 0, n * 32)
            b.BackgroundColor3 = themes[state.Current].Main
            b.BackgroundTransparency = 0.4
            b.Text = "  " .. e.label .. "   ->  " .. e.tab
            b.TextColor3 = themes[state.Current].Text
            b.TextSize = 11
            b.Font = Enum.Font.Gotham
            b.TextXAlignment = Enum.TextXAlignment.Left
            b.ZIndex = 62
            b.Parent = sf
            Instance.new("UICorner", b).CornerRadius = UDim.new(0, 8)
            b.MouseEnter:Connect(function() _playHover() end)
            b.MouseButton1Click:Connect(function()
                _playClick()
                _closeSearchPanel()
                if _showPageFn then pcall(_showPageFn, e.tab) end
                pcall(function() if state._toast then state._toast("Opened: " .. e.label, themes[state.Current].Accent) end end)
            end)
            if not state._searchFirst then state._searchFirst = e end
            n = n + 1
            if n >= 30 then break end
            end
        end
        if n == 0 then
            local nf = Instance.new("TextLabel")
            nf.Size = UDim2.new(1, -12, 0, 30)
            nf.Position = UDim2.new(0, 6, 0, 6)
            nf.BackgroundTransparency = 1
            nf.Text = "Nothing found"
            nf.TextColor3 = Color3.fromRGB(140, 140, 150)
            nf.TextSize = 12
            nf.Font = Enum.Font.Gotham
            nf.ZIndex = 62
            nf.Parent = sf
            n = 1
        end
        sf.CanvasSize = UDim2.new(0, 0, 0, n * 32 + 6)
    end
    box:GetPropertyChangedSignal("Text"):Connect(function() pcall(_render, box.Text) end)
    box.FocusLost:Connect(function(enter)
        if enter and state._searchFirst then
            _playClick()
            _closeSearchPanel()
            if _showPageFn then pcall(_showPageFn, state._searchFirst.tab) end
        end
    end)
    state._searchPanel = pop
    pcall(_render, "")
    pcall(function() box:CaptureFocus() end)
    -- v201-style fade-in
    pcall(function()
        pop.BackgroundTransparency = 1
        services.TweenService:Create(pop, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 0 }):Play()
        services.TweenService:Create(pst, TweenInfo.new(0.16), { Transparency = 0.5 }):Play()
    end)
end
state._openSearch = _openSearchPanel

-- ---------------------------- sidebar top buttons
do
    local sb = Instance.new("ImageButton")
    sb.Name = "_searchBtn"
    sb.Size = UDim2.new(0, 26, 0, 26)
    sb.Position = UDim2.new(1, -34, 0, 8)
    sb.BackgroundTransparency = 1
    sb.Image = "rbxassetid://7734052925"
    sb.ImageColor3 = themes["Dark"].Text
    sb.AutoButtonColor = true
    sb.ZIndex = 10
    sb.Parent = state._topbar or _sidebar
    state._searchBtn = sb
    sb.MouseEnter:Connect(function() _playHover() end)
    sb.MouseButton1Click:Connect(function() _playClick() pcall(_openSearchPanel) end)
    -- v208: bell button removed together with the notification center
end
end


-- =====================================================================
-- v203 UI: keybinds HUD (compact overlay, works while menu is hidden)
-- plus a sidebar quick-bar with 4 instant feature chips.
-- All in one do-block (200-local limit); toggle in Misc tab.
-- =====================================================================
do
    -- ---------------- keybinds HUD
    local hud = Instance.new("Frame")
    hud.Name = "_vavilonHud"
    hud.AutomaticSize = Enum.AutomaticSize.XY
    hud.Size = UDim2.new(0, 0, 0, 0)
    -- v283: default sits bottom-left, just above Da Hood's own HUD (mic/cash)
    hud.AnchorPoint = Vector2.new(0, 1)
    -- v300: a bit lower, closer to the bottom key area
    hud.Position = UDim2.new(0, 8, 1, -95)
    hud.BackgroundColor3 = Color3.fromRGB(18, 18, 24)
    hud.BackgroundTransparency = 0.25
    hud.BorderSizePixel = 0
    hud.ZIndex = 40
    hud.Parent = ScreenGui
    state._kbHud = hud
    Instance.new("UICorner", hud).CornerRadius = UDim.new(0, 10)
    -- v281: live-resizable HUD (Settings > HUD Size)
    local hudScale = Instance.new("UIScale")
    hudScale.Scale = math.clamp(tonumber(settings.Misc.KeybindsHUDScale) or 0.85, 0.7, 2)
    hudScale.Parent = hud
    local hudSt = Instance.new("UIStroke")
    hudSt.Color = themes["Dark"].Stroke
    hudSt.Transparency = 0.5
    hudSt.Parent = hud
    local hudList = Instance.new("UIListLayout")
    -- v278: horizontal HUD by request
    hudList.FillDirection = Enum.FillDirection.Horizontal
    hudList.VerticalAlignment = Enum.VerticalAlignment.Center
    hudList.Padding = UDim.new(0, 8)
    hudList.SortOrder = Enum.SortOrder.LayoutOrder
    hudList.Parent = hud
    local hudPad = Instance.new("UIPadding")
    hudPad.PaddingTop = UDim.new(0, 6)
    hudPad.PaddingBottom = UDim.new(0, 8)
    hudPad.PaddingLeft = UDim.new(0, 8)
    hudPad.PaddingRight = UDim.new(0, 8)
    hudPad.Parent = hud
    local hudTitle = Instance.new("TextLabel")
    -- v279: scale-1 width inside an AutomaticSize parent stretched the HUD across
    -- the whole screen - the title sizes to its own text now
    hudTitle.AutomaticSize = Enum.AutomaticSize.X
    hudTitle.Size = UDim2.new(0, 0, 0, 14)
    hudTitle.BackgroundTransparency = 1
    hudTitle.Text = "KEYBINDS"
    hudTitle.TextColor3 = themes["Dark"].Accent
    hudTitle.TextSize = 10
    hudTitle.Font = Enum.Font.GothamBold
    hudTitle.TextXAlignment = Enum.TextXAlignment.Left
    hudTitle.ZIndex = 41
    hudTitle.LayoutOrder = 0
    hudTitle.Parent = hud

    -- v207: HUD is draggable - hold anywhere on it and move
    do
        local _hDrag, _hStart, _hPos, _hConn
        hud.InputBegan:Connect(state._sfy(function(input)
            if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then return end
            _hDrag = true
            _hStart = input.Position
            _hPos = hud.Position
            if _hConn then _hConn:Disconnect() end
            _hConn = services.UIS.InputChanged:Connect(function(move)
                if not _hDrag then return end
                if move.UserInputType ~= Enum.UserInputType.MouseMovement and move.UserInputType ~= Enum.UserInputType.Touch then return end
                local delta = move.Position - _hStart
                hud.Position = UDim2.new(_hPos.X.Scale, _hPos.X.Offset + delta.X, _hPos.Y.Scale, _hPos.Y.Offset + delta.Y)
            end)
        end))
        table.insert(state.Connections, services.UIS.InputEnded:Connect(state._sfy(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                _hDrag = false
                if _hConn then _hConn:Disconnect() _hConn = nil end
            end
        end)))
    end

    local hudRows = {}
    local function _hudRow(order, label, bindFn, activeFn, always)
        local r = Instance.new("TextLabel")
        -- v278: horizontal HUD rows size to their text
        r.AutomaticSize = Enum.AutomaticSize.X
        r.Size = UDim2.new(0, 0, 0, 15)
        r.BackgroundTransparency = 1
        r.Text = label
        r.TextSize = 11
        r.Font = Enum.Font.GothamBold
        r.TextXAlignment = Enum.TextXAlignment.Left
        r.ZIndex = 41
        r.LayoutOrder = order
        r.Parent = hud
        hudRows[#hudRows + 1] = function()
            local okB, btxt = pcall(bindFn)
            if not okB then btxt = "?" end
            local act = false
            if activeFn then
                local okA, a = pcall(activeFn)
                act = okA and a == true
            end
            -- v207: "only active binds" mode hides rows whose feature is off
            r.Visible = always or (settings.Misc.KeybindsHUDActive == false) or act
            if not r.Visible then return end
            btxt = tostring(btxt)
            if btxt == "nil" or btxt == "" then btxt = "None" end
            r.Text = label .. "  [" .. btxt .. "]"
            r.TextColor3 = act and themes[state.Current].Accent or Color3.fromRGB(158, 158, 168)
        end
    end
    _hudRow(1, "Silent", function() return settings.Silent.Bind end, function() return settings.Silent.Enabled end)
    _hudRow(2, "Speed", function() return settings.Speed.Bind end, function() return settings.Speed.Enabled and settings.Speed.Active end)
    _hudRow(3, "Jump", function() return settings.Jump.Bind end, function() return settings.Jump.Enabled and settings.Jump.Active end)
    _hudRow(4, "Spider", function() return settings.Spider.Bind end, function() return settings.Spider.Enabled and settings.Spider.Active end)
    _hudRow(5, "NoClip", function() return settings.Misc.NoClipBind end, function() return settings.Misc.NoClip and settings.Misc.NoClipActive end)
    -- v279: every selected bind is shown now, not just the first five
    _hudRow(6, "ClickTP", function() return settings.Misc.ClickTPBind end, function() return settings.Misc.ClickTP end)
    _hudRow(7, "TriggerBot", function() return settings.TriggerBot.Bind end, function() return settings.TriggerBot.Enabled and (settings.TriggerBot.Mode == "Always" or settings.TriggerBot.Active) end)
    _hudRow(8, "Strafe", function() return settings.Strafe.Bind end, function() return settings.Strafe.Enabled end)
    _hudRow(9, "ESP", function() return settings.ESP.Bind end, function() return settings.ESP.Enabled and settings.ESP.Active end)
    _hudRow(10, "Menu", function() return settings.MenuKey end, nil, true)
    -- v279: PC clock (HH:MM), FPS and ping live in the HUD now
    _hudRow(11, "TIME", function() return os.date("%H:%M") end, nil, true)
    _hudRow(12, "FPS", function() return state._fpsVal or "--" end, nil, true)
    _hudRow(13, "PING", function() return state._pingVal or "--" end, nil, true)
    _hudRow(14, "Fly", function() return settings.Fly.Bind end, function() return settings.Fly.Enabled and settings.Fly.Active end)

    -- v205: sidebar quick-bar chips removed by request (toggle via tabs / keybinds only)

    -- shared 4Hz refresher for HUD rows + visibility
    local _hudNext = 0
    table.insert(state.Connections, services.RunService.Heartbeat:Connect(CTN_NO_VIRTUALIZE(function()
        local nowH = services._osClock()
        if nowH < _hudNext then return end
        _hudNext = nowH + 0.25
        pcall(function()
            hud.Visible = settings.Misc.KeybindsHUD ~= false and not state._gameSelectOpen
            if hud.Visible then
                -- v207: configurable panel opacity (0 = solid, 0.9 = almost invisible)
                local _tr = tonumber(settings.Misc.KeybindsHUDTransparency)
                if _tr then
                    _tr = math.clamp(_tr, 0, 0.9)
                    hud.BackgroundTransparency = _tr
                    pcall(function() hudSt.Transparency = math.clamp(0.5 + _tr, 0, 1) end)
                end
                -- v281: live HUD size
                local _hsc = tonumber(settings.Misc.KeybindsHUDScale)
                if _hsc then hudScale.Scale = math.clamp(_hsc, 0.7, 2) end
                -- v300: HUD layout - "Row" = one horizontal line, "Tab" = vertical list
                if settings.Misc.KeybindsHUDLayout == "Tab" then
                    hudList.FillDirection = Enum.FillDirection.Vertical
                    hudList.HorizontalAlignment = Enum.HorizontalAlignment.Left
                    hudList.VerticalAlignment = Enum.VerticalAlignment.Top
                else
                    hudList.FillDirection = Enum.FillDirection.Horizontal
                    hudList.VerticalAlignment = Enum.VerticalAlignment.Center
                end
                for _, fn in ipairs(hudRows) do pcall(fn) end
            end
        end)
    end)))
end

-- =====================================================================
-- v419: damage feed HUD - the one-shot toast was too easy to miss, the
-- feed is a persistent panel sitting right ABOVE the keybinds HUD
-- (same bottom-left anchor, same style). Every entry is a
-- "u got damaged from <Name>" line that fades out over ~6 seconds,
-- newest on top. Toggle: Misc > Damage Feed (existing).
-- =====================================================================
do
    local _dfGui = Instance.new("ScreenGui")
    _dfGui.Name = "_vavilonDmgFeed"
    _dfGui.IgnoreGuiInset = true
    _dfGui.ResetOnSpawn = false
    _dfGui.DisplayOrder = 995
    _dfGui.Parent = (function()
        if type(gethui) == "function" then
            local okH, hui = pcall(gethui)
            if okH and hui then return hui end
        end
        return services.CoreGui
    end)()
    state._dmgFeedGui = _dfGui
    local _dfFrame = Instance.new("Frame")
    _dfFrame.Name = "_dmgFeed"
    _dfFrame.AutomaticSize = Enum.AutomaticSize.XY
    _dfFrame.Size = UDim2.new(0, 0, 0, 0)
    _dfFrame.AnchorPoint = Vector2.new(0, 1)
    -- v463: same panel style as the keybinds HUD - neutral dark + the
    -- theme stroke, only the DAMAGE title stays red
    _dfFrame.BackgroundColor3 = Color3.fromRGB(18, 18, 24)
    _dfFrame.BackgroundTransparency = 0.25
    _dfFrame.BorderSizePixel = 0
    _dfFrame.ZIndex = 40
    _dfFrame.Visible = false
    _dfFrame.Parent = _dfGui
    Instance.new("UICorner", _dfFrame).CornerRadius = UDim.new(0, 10)
    local _dfSt = Instance.new("UIStroke")
    _dfSt.Color = themes["Dark"].Stroke
    _dfSt.Transparency = 0.5
    _dfSt.Parent = _dfFrame
    -- v464: the panel lives in the theme system now - switching the theme
    -- recolors it exactly like every other panel
    table.insert(state.Elements, { type = "panelbg", label = _dfFrame })
    table.insert(state.Elements, { type = "stroke", label = _dfSt })
    local _dfList = Instance.new("UIListLayout")
    _dfList.Padding = UDim.new(0, 2)
    _dfList.SortOrder = Enum.SortOrder.LayoutOrder
    _dfList.Parent = _dfFrame
    local _dfPad = Instance.new("UIPadding")
    _dfPad.PaddingTop = UDim.new(0, 5)
    _dfPad.PaddingBottom = UDim.new(0, 6)
    _dfPad.PaddingLeft = UDim.new(0, 8)
    _dfPad.PaddingRight = UDim.new(0, 8)
    _dfPad.Parent = _dfFrame
    local _dfTitle = Instance.new("TextLabel")
    _dfTitle.AutomaticSize = Enum.AutomaticSize.X
    _dfTitle.Size = UDim2.new(0, 0, 0, 13)
    _dfTitle.BackgroundTransparency = 1
    _dfTitle.Text = "DAMAGE"
    _dfTitle.TextColor3 = Color3.fromRGB(255, 120, 120)
    _dfTitle.TextSize = 10
    _dfTitle.Font = Enum.Font.GothamBold
    _dfTitle.TextXAlignment = Enum.TextXAlignment.Left
    _dfTitle.ZIndex = 41
    _dfTitle.LayoutOrder = 0
    _dfTitle.Parent = _dfFrame
    state._dmgFeedRows = {}
    -- newest first, max 6 entries, each lives 6s
    state._dmgFeedAdd = function(text)
        table.insert(state._dmgFeedRows, 1, { text = tostring(text), at = os.clock() })
        if #state._dmgFeedRows > 6 then table.remove(state._dmgFeedRows) end
    end
    local _dfLabels = {}
    table.insert(state.Connections, services.RunService.Heartbeat:Connect(CTN_NO_VIRTUALIZE(function()
        local nowF = os.clock()
        while #state._dmgFeedRows > 0 and (nowF - state._dmgFeedRows[#state._dmgFeedRows].at) > 6 do
            table.remove(state._dmgFeedRows)
        end
        local _want = settings.Misc.DamageFeed ~= false and #state._dmgFeedRows > 0
        _dfFrame.Visible = _want
        if not _want then return end
        -- sit directly above the keybinds HUD (which may be resized/scaled live)
        local kbH = state._kbHud and state._kbHud.AbsoluteSize.Y or 0
        _dfFrame.Position = UDim2.new(0, 8, 1, -95 - kbH - 6)
        for i = 1, 6 do
            local row = state._dmgFeedRows[i]
            local lb = _dfLabels[i]
            if not lb then
                lb = Instance.new("TextLabel")
                lb.AutomaticSize = Enum.AutomaticSize.X
                lb.Size = UDim2.new(0, 0, 0, 14)
                lb.BackgroundTransparency = 1
                lb.RichText = true
                lb.TextSize = 12
                lb.Font = Enum.Font.GothamBold
                lb.TextXAlignment = Enum.TextXAlignment.Left
                lb.ZIndex = 41
                lb.LayoutOrder = i
                lb.Parent = _dfFrame
                _dfLabels[i] = lb
            end
            if row then
                local age = nowF - row.at
                lb.Text = row.text
                -- v464: fresh entry glows red, then fades to the exact
                -- gray of inactive keybind rows
                lb.TextColor3 = (age < 1.5) and Color3.fromRGB(255, 120, 120) or Color3.fromRGB(158, 158, 168)
                lb.TextTransparency = math.clamp(age / 6, 0, 0.85)
                lb.Visible = true
            else
                lb.Visible = false
            end
        end
    end)))
end

-- =====================================================================
-- v500: the custom menu cursor is gone for good - it was buggy and
-- outlived the eject (on some executors the arrow gui and the game
-- cursor guis it hid stayed behind after kill). The Roblox cursor is
-- never hidden or replaced anymore. This cleanup removes what older
-- versions left behind: the arrow gui, the forced MouseIcon and the
-- game cursor guis they hid.
-- =====================================================================
do
    pcall(function() services.UIS.MouseIcon = "" end)
    pcall(function() mouse.Icon = "" end)
    local _roots = {}
    pcall(function() _roots[#_roots + 1] = services.CoreGui end)
    pcall(function()
        local _pg = LocalPlayer:FindFirstChildOfClass("PlayerGui")
        if _pg then _roots[#_roots + 1] = _pg end
    end)
    pcall(function()
        if type(gethui) == "function" then
            local _h = gethui()
            if _h then _roots[#_roots + 1] = _h end
        end
    end)
    for _, _root in ipairs(_roots) do
        pcall(function()
            for _, _sg in ipairs(_root:GetChildren()) do
                if _sg:IsA("ScreenGui") and _sg.Name ~= "_vavilonCursor" then
                    local _nm = string.lower(_sg.Name)
                    if _nm:find("cursor", 1, true) or _nm:find("crosshair", 1, true) or _nm:find("reticle", 1, true) then
                        for _, _d in ipairs(_sg:GetDescendants()) do
                            if _d:IsA("ImageLabel") or _d:IsA("ImageButton") then _d.Visible = true end
                        end
                    end
                end
            end
        end)
        pcall(function()
            for _, _d in ipairs(_root:GetDescendants()) do
                if _d.Name == "_vavilonCursor" then _d:Destroy() end
            end
        end)
    end
end

local _spectate = { player = nil, conn = nil, apply = nil }

local function _spectateStop()
    if _spectate.conn then pcall(function() _spectate.conn:Disconnect() end) _spectate.conn = nil end
    _spectate.player = nil
    _spectate.apply = nil
    state._hcSpectating = nil
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if hum and workspace.CurrentCamera then workspace.CurrentCamera.CameraSubject = hum end
    pcall(function() if state._spectateBtn then state._spectateBtn.Text = "Spectate" end end)
end

local function _spectateStart(plr)
    _spectateStop()
    if not plr or plr == LocalPlayer then return end
    _spectate.player = plr
    state._hcSpectating = plr
    _spectate.apply = function()
        if _spectate.player ~= plr then return end
        local c = plr.Character
        local h = c and c:FindFirstChildOfClass("Humanoid")
        if h and workspace.CurrentCamera then workspace.CurrentCamera.CameraSubject = h end
    end
    _spectate.apply()
    pcall(function() if state._spectateBtn then state._spectateBtn.Text = "Spectate: " .. tostring(plr.Name) end end)
    _spectate.conn = plr.CharacterAdded:Connect(state._sfy(function()
        -- v143: re-apply several times - Da Hood resets the camera on respawn
        for _ = 1, 8 do
            task.wait(0.25)
            if _spectate.player ~= plr then return end
            _spectate.apply()
        end
    end))
    table.insert(state.Connections, _spectate.conn)
end

table.insert(state.Connections, LocalPlayer.CharacterAdded:Connect(state._sfy(function()
    task.delay(0.5, function()
        if _spectate.player and _spectate.apply then _spectate.apply() end
    end)
end)))

table.insert(state.Connections, services.Players.PlayerRemoving:Connect(function(plr)
    if _spectate.player == plr then _spectateStop() end
end))
-- v143: keep spectate locked on the player (survives humanoid swaps and camera resets)
table.insert(state.Connections, services.RunService.Heartbeat:Connect(state._sfy(function()
    if not _spectate.player then return end
    if os.clock() < (state._specNext or 0) then return end
    state._specNext = os.clock() + 0.5
    if _spectate.apply then _spectate.apply() end
end)))

local function _makeCheck(parent, y, text, key, val, mode, cb, refresh)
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
    Instance.new("UICorner", box).CornerRadius = UDim.new(0, 10)
    local boxStroke = Instance.new("UIStroke")
    boxStroke.Color = themes[state.Current].Outline
    boxStroke.Thickness = 1
    boxStroke.Parent = box

    local mark = Instance.new("Frame")
    mark.Size = UDim2.new(1, 0, 1, 0)
    mark.BackgroundTransparency = 1
    mark.Visible = val
    mark.ZIndex = 4
    mark.Parent = box
    -- v456: the checkmark is built from two rotated frames - crisp at any
    -- size/theme, the old glyph could render thin and off-center
    local _mkA = Instance.new("Frame")
    _mkA.Size = UDim2.new(0, 2, 0, 5)
    _mkA.AnchorPoint = Vector2.new(0.5, 0.5)
    _mkA.Position = UDim2.new(0, 6.5, 0, 10.5)
    _mkA.Rotation = -45
    _mkA.BackgroundColor3 = Color3.fromRGB(15, 15, 18)
    _mkA.BorderSizePixel = 0
    _mkA.ZIndex = 4
    _mkA.Parent = mark
    local _mkB = Instance.new("Frame")
    _mkB.Size = UDim2.new(0, 2, 0, 9)
    _mkB.AnchorPoint = Vector2.new(0.5, 0.5)
    _mkB.Position = UDim2.new(0, 11, 0, 9)
    _mkB.Rotation = 45
    _mkB.BackgroundColor3 = Color3.fromRGB(15, 15, 18)
    _mkB.BorderSizePixel = 0
    _mkB.ZIndex = 4
    _mkB.Parent = mark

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
        mark.Visible = element.isOn
    end

    row.MouseButton1Click:Connect(state._sfy(function()
        _playClick()
        element.isOn = not element.isOn
        state.Values[key] = element.isOn
        sync()
        pcall(function()
            services.TweenService:Create(box, TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = UDim2.new(0, 21, 0, 21) }):Play()
            task.delay(0.08, function()
                pcall(function() services.TweenService:Create(box, TweenInfo.new(0.16, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = UDim2.new(0, 18, 0, 18) }):Play() end)
            end)
        end)
        if cb then cb(element.isOn, nil) end
        if refresh and _showPageFn and state.CurrentTab then
            task.defer(function() _showPageFn(state.CurrentTab) end)
        end
    end))
    row.MouseButton2Click:Connect(state._sfy(function()
        _playClick()
        _makeModeMenu(row, element.mode or "Always", function(m)
            element.mode = m
            if cb then cb(element.isOn, m) end
        end)
    end))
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
    label.TextTruncate = Enum.TextTruncate.AtEnd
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
    track.BackgroundTransparency = 0.65
    track.BorderSizePixel = 0
    track.Active = true
    track.Parent = trackC
    Instance.new("UICorner", track).CornerRadius = UDim.new(1, 0)

    local p = math.clamp((val - min) / (max - min), 0, 1)

    local fill = Instance.new("Frame")
    fill.Size = UDim2.new(p, 0, 1, 0)
    fill.BackgroundColor3 = themes[state.Current].Accent
    fill.BackgroundTransparency = 0
    fill.BorderSizePixel = 0
    fill.Parent = track
    Instance.new("UICorner", fill).CornerRadius = UDim.new(1, 0)

    local thumb = Instance.new("Frame")
    thumb.Size = UDim2.new(0, 16, 0, 16)
    thumb.Position = UDim2.new(p, -8, 0.5, -8)
    -- v201: accent knob with a dark ring
    thumb.BackgroundColor3 = themes[state.Current].Accent
    thumb.BorderSizePixel = 0
    thumb.Parent = trackC
    Instance.new("UICorner", thumb).CornerRadius = UDim.new(1, 0)
    do
        local tst = Instance.new("UIStroke")
        tst.Color = Color3.fromRGB(18, 18, 22)
        tst.Thickness = 2
        tst.Parent = thumb
    end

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
        -- v201: smooth fill/knob slide instead of instant snap
        pcall(function()
            services.TweenService:Create(fill, TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = UDim2.new(np, 0, 1, 0) }):Play()
            services.TweenService:Create(thumb, TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = UDim2.new(np, -8, 0.5, -8) }):Play()
        end)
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
        -- v201: knob grows while dragging
        pcall(function()
            services.TweenService:Create(thumb, TweenInfo.new(0.12, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = UDim2.new(0, 19, 0, 19) }):Play()
        end)
        update(input)
        if conn then conn:Disconnect() end
        conn = services.UIS.InputChanged:Connect(state._sfy(function(move)
            if not dragging then return end
            if move.UserInputType == Enum.UserInputType.MouseMovement or move.UserInputType == Enum.UserInputType.Touch then
                update(move)
            end
        end))
    end

    track.InputBegan:Connect(state._sfy(startDragging))
    services.UIS.InputEnded:Connect(state._sfy(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
            -- v201: knob settles back
            pcall(function()
                services.TweenService:Create(thumb, TweenInfo.new(0.12, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = UDim2.new(0, 16, 0, 16) }):Play()
            end)
            if conn then conn:Disconnect() conn = nil end
        end
    end))

    valBox.FocusLost:Connect(state._sfy(function()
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
    end))
    state._rowFx(row, text, state.Tips[text])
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
    -- v311: chevron on the dropdown value chip
    local chev = Instance.new("TextLabel")
    chev.Size = UDim2.new(0, 14, 1, 0)
    chev.Position = UDim2.new(1, -18, 0, 0)
    chev.BackgroundTransparency = 1
    chev.Text = ">"
    chev.TextColor3 = themes[state.Current].Text
    chev.TextTransparency = 0.4
    chev.Font = Enum.Font.GothamBold
    chev.TextSize = 12
    chev.Rotation = 90
    chev.ZIndex = 6
    chev.Parent = main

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
        state._ripple(main)
        scroll.Visible = not scroll.Visible
        -- v503: the list always opened downward and was clipped by the
        -- panel window when the row sat near the menu bottom (the knife
        -- skin list showed 1-2 rows and the panel would not stretch).
        -- Open upward when there is more room above and size the list to
        -- whatever space the panel actually has.
        if scroll.Visible and row.Parent and row.Parent.AbsoluteSize.Y > 0 then
            pcall(function()
                local _want = math.min(#items * 28, 240)
                local _par = row.Parent
                local _rowY = row.AbsolutePosition.Y - _par.AbsolutePosition.Y
                local _below = _par.AbsoluteSize.Y - (_rowY + 34)
                local _above = _rowY
                local _h
                if _below < _want and _above > _below then
                    _h = math.max(math.min(_want, _above), 60)
                    scroll.Position = UDim2.new(1, -170, 0, -(_h + 4))
                else
                    _h = math.max(math.min(_want, _below), 60)
                    scroll.Position = UDim2.new(1, -170, 0, 34)
                end
                scroll.Size = UDim2.new(0, 160, 0, _h)
            end)
        end
        -- v201: staggered fade-in of dropdown items
        if scroll.Visible then
            pcall(function()
                for i, b in ipairs(scrollItems) do
                    b.TextTransparency = 1
                    services.TweenService:Create(b, TweenInfo.new(0.16 + i * 0.02, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { TextTransparency = 0 }):Play()
                end
            end)
        end
    end)
    state._rowFx(row, text, state.Tips[text])
    return row
end

local _keybindCapture = false

-- v442: mouse-button input types resolved SAFELY. Roblox does NOT have
-- MouseButton4/5 in Enum.UserInputType (only MouseButton1/2/3) - direct
-- indexing threw "MouseButton4 is not a valid member of Enum.UserInputType"
-- and killed the whole bind handler on the first click. Enum items are
-- enumerated once; only members that actually exist are ever touched.
do
local _mouseBtnMap = {}
do
    local _okItems, _items = pcall(function() return Enum.UserInputType:GetEnumItems() end)
    if _okItems and type(_items) == "table" then
        for _, _it in ipairs(_items) do
            local _num = tostring(_it):match("MouseButton(%d+)")
            if _num and tonumber(_num) >= 3 then
                _mouseBtnMap["MouseButton" .. _num] = _it
            end
        end
    end
end
local _mouseBtnNameOf = function(uin)
    if not uin or not uin.Name then return nil end
    if _mouseBtnMap[uin.Name] then return uin.Name end
    return nil
end
local function _canonicalBindName(name)
    if type(name) ~= "string" then return name end
    name = name:match("^Enum%.KeyCode%.(.+)$") or name:match("^KeyCode%.(.+)$")
        or name:match("^Enum%.UserInputType%.(.+)$") or name:match("^UserInputType%.(.+)$") or name
    if name == "XButton1" or name == "MB4" or name == "MouseButton4" or name == "VK 0x05" then return "XButton1" end
    if name == "XButton2" or name == "MB5" or name == "MouseButton5" or name == "VK 0x06" then return "XButton2" end
    local mouseNumber = name:match("^MouseButton([1-5])$") or name:match("^MB([1-5])$")
    if mouseNumber then
        local number = tonumber(mouseNumber)
        if number <= 3 then return "MouseButton" .. number end
        return "MB" .. number
    end
    return name
end
local function _bindLabel(bind)
    if bind == nil then return "None" end
    local name
    if typeof(bind) == "EnumItem" then
        local ok, value = pcall(function() return bind.Name end)
        if ok then name = value end
    elseif type(bind) == "string" then
        name = bind
    elseif type(bind) == "number" then
        if bind == 0x05 then return "MB4" end
        if bind == 0x06 then return "MB5" end
        return string.format("VK 0x%02X", bind)
    elseif type(bind) == "table" then
        if bind.kind == "VK" then
            local code = tonumber(bind.code)
            if code == 0x05 then return "MB4" end
            if code == 0x06 then return "MB5" end
        end
        if type(bind.label) == "string" then
            name = bind.label
        elseif type(bind.name) == "string" then
            name = bind.name
        elseif typeof(bind.code) == "EnumItem" then
            local ok, value = pcall(function() return bind.code.Name end)
            if ok then name = value end
        elseif type(bind.code) == "string" then
            name = bind.code
        elseif type(bind.code) == "number" then
            name = tostring(bind.code)
        end
    end
    if type(name) ~= "string" or name == "" then return nil end
    name = name:match("^Enum%.KeyCode%.(.+)$") or name:match("^KeyCode%.(.+)$")
        or name:match("^Enum%.UserInputType%.(.+)$") or name:match("^UserInputType%.(.+)$") or name
    if name == "XButton1" or name == "MouseButton4" or name == "MB4" or name == "VK 0x05" then return "MB4" end
    if name == "XButton2" or name == "MouseButton5" or name == "MB5" or name == "VK 0x06" then return "MB5" end
    local mouseNumber = name:match("^MouseButton([1-5])$") or name:match("^MB([1-5])$")
    if mouseNumber then return "MB" .. tonumber(mouseNumber) end
    return name
end
local function _bindFromInput(input)
    if not input or not input.UserInputType then return nil end
    if input.UserInputType == Enum.UserInputType.Keyboard then
        if not input.KeyCode or input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.Unknown then return nil end
        return input.KeyCode.Name
    end
    local mouseName = _mouseBtnNameOf(input.UserInputType)
    if mouseName == "MB4" then return "XButton1" end
    if mouseName == "MB5" then return "XButton2" end
    if mouseName then return input.UserInputType.Name end
    if input.UserInputType == Enum.UserInputType.MouseWheel and input.Position then
        if input.Position.Z > 0 then return "WheelUp" end
        if input.Position.Z < 0 then return "WheelDown" end
    end
    return nil
end
local function _inputMatchesBind(input, bind)
    if not input or bind == nil then return false end
    local inputName
    if input.UserInputType == Enum.UserInputType.MouseWheel and input.Position then
        if input.Position.Z > 0 then inputName = "WheelUp" elseif input.Position.Z < 0 then inputName = "WheelDown" else return false end
    else
        inputName = _mouseBtnNameOf(input.UserInputType) or (input.KeyCode and input.KeyCode.Name)
    end
    if not inputName then return false end
    if typeof(bind) == "EnumItem" then
        return _canonicalBindName(inputName) == _canonicalBindName(bind.Name)
    end
    if type(bind) == "table" then
        if bind.kind == "Key" then
            if type(bind.code) == "string" then
                return _canonicalBindName(inputName) == _canonicalBindName(bind.code)
            end
            return input.KeyCode == bind.code or input.UserInputType == bind.code
        elseif bind.kind == "Mouse" then
            if type(bind.code) == "string" then
                return _canonicalBindName(inputName) == _canonicalBindName(bind.code)
            end
            return input.UserInputType == bind.code
        elseif bind.kind == "VK" or bind.kind == "Wheel" then
            local label = bind.label or bind.name or (type(bind.code) == "string" and bind.code)
            if not label and bind.kind == "VK" and tonumber(bind.code) == 0x05 then label = "MB4" end
            if not label and bind.kind == "VK" and tonumber(bind.code) == 0x06 then label = "MB5" end
            if not label then return false end
            return _canonicalBindName(inputName) == _canonicalBindName(label)
        end
        return false
    end
    if type(bind) == "number" then
        if bind == 0x05 then return _canonicalBindName(inputName) == "XButton1" end
        if bind == 0x06 then return _canonicalBindName(inputName) == "XButton2" end
        return false
    end
    return _canonicalBindName(inputName) == _canonicalBindName(bind)
end
local function _inputVKCode(input)
    if not input then return nil end
    local keyName = input.KeyCode and input.KeyCode.Name
    if keyName == "XButton1" then return 0x05 end
    if keyName == "XButton2" then return 0x06 end
    local mouseName = _mouseBtnNameOf(input.UserInputType)
    if mouseName == "MB4" then return 0x05 end
    if mouseName == "MB5" then return 0x06 end
    return nil
end
local _legacyVKDown = { [0x05] = false, [0x06] = false }
    state._mouseBtnNameOf = _mouseBtnNameOf
    state._canonicalBindName = _canonicalBindName
    state._bindLabel = _bindLabel
    state._bindFromInput = _bindFromInput
    state._inputMatchesBind = _inputMatchesBind
    state._inputVKCode = _inputVKCode
    state._legacyVKDown = _legacyVKDown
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
    label.TextTruncate = Enum.TextTruncate.AtEnd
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
    btn.Text = state._bindLabel(def) or "None"
    btn.TextColor3 = themes[state.Current].Text
    btn.Font = Enum.Font.GothamBold
    btn.TextSize = 13
    btn.Parent = row
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)
    do
        local kst = Instance.new("UIStroke")
        kst.Color = themes[state.Current].Outline
        kst.Thickness = 1
        kst.Transparency = 0.5
        kst.Parent = btn
    end

    table.insert(state.Elements, { type = "keybind", label = label, btn = btn })

    local binding = false
    local function _stopBinding()
        binding = false
        _keybindCapture = false
        btn.BackgroundColor3 = _inputColor()
        btn.BackgroundTransparency = 0.4
    end
    btn.MouseButton1Click:Connect(function()
        binding = true
        _keybindCapture = true
        btn.BackgroundColor3 = themes[state.Current].Accent
        btn.BackgroundTransparency = 0.2
        btn.Text = "..."
    end)
    services.UIS.InputBegan:Connect(function(input, gpe)
        if not binding then return end
        local _isKey = input.UserInputType == Enum.UserInputType.Keyboard
        local _isMouse = state._mouseBtnNameOf(input.UserInputType) ~= nil
        if not _isKey and not _isMouse then return end
        if _isKey and input.KeyCode == Enum.KeyCode.Escape then
            _stopBinding()
            btn.Text = state._bindLabel(def) or "None"
        elseif not gpe then
            btn.Text = _isKey and input.KeyCode.Name or input.UserInputType.Name
            _stopBinding()
            if cb then cb(btn.Text) end
        end
    end)
    state._rowFx(row, text, state.Tips[text])
    return row
end

local function _makeText(parent, y, text, height)
    if text:find("━━━", 1, true) == 1 then
        local clean = text:gsub("━", ""):gsub("^%s+", ""):gsub("%s+$", "")
        local bar = Instance.new("Frame")
        bar.Name = "_vSecBar"
        bar.Size = UDim2.new(0, 3, 0, 16)
        bar.Position = UDim2.new(0, 10, 0, y + 2)
        bar.BackgroundColor3 = themes[state.Current].Accent
        bar.BackgroundTransparency = 0.15
        bar.BorderSizePixel = 0
        bar.Parent = parent
        Instance.new("UICorner", bar).CornerRadius = UDim.new(1, 0)
        table.insert(state.Elements, { type = "accentline", label = bar })
        local hdr = Instance.new("TextLabel")
        hdr.Name = "_vSecHdr"
        hdr.Size = UDim2.new(1, -40, 0, 20)
        hdr.Position = UDim2.new(0, 20, 0, y)
        hdr.BackgroundTransparency = 1
        hdr.Text = string.upper(clean)
        hdr.TextColor3 = themes[state.Current].Text
        hdr.TextSize = 13
        hdr.Font = Enum.Font.GothamBold
        hdr.TextXAlignment = Enum.TextXAlignment.Left
        hdr.Parent = parent
        table.insert(state.Elements, { type = "text", label = hdr })
        local line = Instance.new("Frame")
        line.Name = "_vSecLine"
        line.Size = UDim2.new(1, -40, 0, 1)
        line.Position = UDim2.new(0, 20, 0, y + 24)
        line.BackgroundColor3 = themes[state.Current].Outline
        line.BackgroundTransparency = 0.45
        line.BorderSizePixel = 0
        line.Parent = parent
        table.insert(state.Elements, { type = "line", label = line })
        return hdr
    end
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

local function _makeTextInput(parent, y, placeholder, defaultValue, cb, applyOnBlur)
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
        if not enterPressed and not applyOnBlur then return end
        if cb then cb(box.Text) end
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

local function _makePriorityPicker(parent, y)
    local box = Instance.new("TextBox")
    box.Size = UDim2.new(1, -20, 0, 30)
    box.Position = UDim2.new(0, 10, 0, y)
    box.BackgroundColor3 = _inputColor()
    box.BackgroundTransparency = 0.35
    box.BorderSizePixel = 0
    box.PlaceholderText = "Search player..."
    box.Text = ""
    box.TextColor3 = themes[state.Current].Text
    box.PlaceholderColor3 = themes[state.Current].Text
    box.TextTransparency = 0.15
    box.Font = Enum.Font.Gotham
    box.TextSize = 13
    box.ClearTextOnFocus = false
    box.TextYAlignment = Enum.TextYAlignment.Center
    box.Parent = parent
    table.insert(state.Elements, { type = "text", label = box })
    Instance.new("UICorner", box).CornerRadius = UDim.new(0, 8)
    do
        local _padP = Instance.new("UIPadding")
        _padP.PaddingLeft = UDim.new(0, 8)
        _padP.Parent = box
    end
    local list = Instance.new("Frame")
    list.Size = UDim2.new(1, -20, 0, 0)
    list.Position = UDim2.new(0, 10, 0, y + 34)
    list.BackgroundTransparency = 1
    list.BorderSizePixel = 0
    list.Parent = parent
    local ll = Instance.new("UIListLayout")
    ll.Padding = UDim.new(0, 4)
    ll.SortOrder = Enum.SortOrder.LayoutOrder
    ll.Parent = list
    local function rebuild()
        for _, ch in ipairs(list:GetChildren()) do
            if ch:IsA("TextButton") then ch:Destroy() end
        end
        local q = string.lower(box.Text)
        local matches = {}
        for _, v in ipairs(services.Players:GetPlayers()) do
            if v ~= LocalPlayer then
                local nm = string.lower(v.Name)
                local dn = string.lower(v.DisplayName)
                if q == "" or nm:find(q, 1, true) or dn:find(q, 1, true) then table.insert(matches, v) end
            end
        end
        local count = 0
        for _, v in ipairs(matches) do
            if count >= 5 then break end
            count = count + 1
            local isPri = (state.PlayerTags[v.UserId] == "priority")
            local b = Instance.new("TextButton")
            b.Size = UDim2.new(1, 0, 0, 26)
            b.BackgroundColor3 = _inputColor()
            b.BackgroundTransparency = isPri and 0.05 or 0.55
            b.BorderSizePixel = 0
            b.Text = (isPri and "\226\152\133 " or "") .. v.DisplayName .. " (@" .. v.Name .. ")"
            b.TextColor3 = isPri and Color3.fromRGB(255, 200, 90) or themes[state.Current].Text
            b.Font = Enum.Font.Gotham
            b.TextSize = 12
            b.Parent = list
            Instance.new("UICorner", b).CornerRadius = UDim.new(0, 8)
            b.MouseButton1Click:Connect(function()
                _playClick()
                if state.PlayerTags[v.UserId] == "priority" then
                    state.PlayerTags[v.UserId] = nil
                elseif state.PlayerTags[v.UserId] ~= "whitelist" then
                    state.PlayerTags[v.UserId] = "priority"
                end
                _clearAutoTargetPlayer(v)
                rebuild()
            end)
        end
        list.Size = UDim2.new(1, -20, 0, count > 0 and count * 30 - 4 or 0)
    end
    box:GetPropertyChangedSignal("Text"):Connect(rebuild)
    rebuild()
    return 34 + 146 + 20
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
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 8)
    do
        local bst = Instance.new("UIStroke")
        bst.Color = themes[state.Current].Outline
        bst.Thickness = 1
        bst.Transparency = 0.55
        bst.Parent = btn
    end
    table.insert(state.Elements, { type = "button", btn = btn })
    btn.MouseButton1Click:Connect(function()
        _playClick()
        if cb then cb() end
    end)
    btn.MouseEnter:Connect(function()
        _playHover()
        pcall(function()
            services.TweenService:Create(btn, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 0.1 }):Play()
        end)
        if state.Tips[text] then state._tipShow(btn, text, state.Tips[text]) end
    end)
    btn.MouseLeave:Connect(function()
        pcall(function()
            services.TweenService:Create(btn, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 0.35 }):Play()
        end)
        state._tipHide()
    end)
    return btn
end

do
    local pop = Instance.new("Frame")
    pop.Name = "AvatarPopup"
    pop.Size = UDim2.fromOffset(240, 292)
    pop.Position = UDim2.new(0, 8, 1, -70)
    pop.AnchorPoint = Vector2.new(0, 1)
    pop.BackgroundColor3 = themes[state.Current].Panel
    pop.BorderSizePixel = 0
    pop.Visible = false
    pop.ZIndex = 30
    pop.Parent = _main
    Instance.new("UICorner", pop).CornerRadius = UDim.new(0, 8)
    _avatarPopup = pop

    local function _close()
        pop.Visible = false
    end

    local title = Instance.new("TextLabel")
    title.Size = UDim2.new(1, -76, 0, 22)
    title.Position = UDim2.new(0, 10, 0, 4)
    title.BackgroundTransparency = 1
    title.Text = "Change Avatar"
    title.TextColor3 = themes[state.Current].Text
    title.Font = Enum.Font.GothamBold
    title.TextSize = 13
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.ZIndex = 31
    title.Parent = pop
    table.insert(state.Elements, { type = "text", label = title })

    local resetBtn = Instance.new("TextButton")
    resetBtn.Size = UDim2.fromOffset(42, 20)
    resetBtn.Position = UDim2.new(1, -68, 0, 5)
    resetBtn.BackgroundTransparency = 1
    resetBtn.Text = "Reset"
    resetBtn.TextColor3 = themes[state.Current].Text
    resetBtn.Font = Enum.Font.GothamBold
    resetBtn.TextSize = 11
    resetBtn.ZIndex = 31
    resetBtn.Parent = pop
    table.insert(state.Elements, { type = "button", btn = resetBtn })
    resetBtn.MouseButton1Click:Connect(function()
        settings.CustomAvatar.Enabled = false
        settings.CustomAvatar.Image = ""
        _applyFooterAvatar()
        _close()
    end)

    local closeBtn = Instance.new("TextButton")
    closeBtn.Size = UDim2.fromOffset(20, 20)
    closeBtn.Position = UDim2.new(1, -26, 0, 5)
    closeBtn.BackgroundTransparency = 1
    closeBtn.Text = "X"
    closeBtn.TextColor3 = themes[state.Current].Text
    closeBtn.Font = Enum.Font.GothamBold
    closeBtn.TextSize = 13
    closeBtn.ZIndex = 31
    closeBtn.Parent = pop
    table.insert(state.Elements, { type = "button", btn = closeBtn })
    closeBtn.MouseButton1Click:Connect(_close)

    local chooseBtn = Instance.new("TextButton")
    chooseBtn.Size = UDim2.new(1, -20, 0, 26)
    chooseBtn.Position = UDim2.new(0, 10, 0, 28)
    chooseBtn.BackgroundColor3 = _inputColor()
    chooseBtn.BackgroundTransparency = 0.35
    chooseBtn.BorderSizePixel = 0
    chooseBtn.Text = "Choose custom avatar"
    chooseBtn.TextColor3 = themes[state.Current].Text
    chooseBtn.Font = Enum.Font.GothamBold
    chooseBtn.TextSize = 12
    chooseBtn.ZIndex = 31
    chooseBtn.Parent = pop
    Instance.new("UICorner", chooseBtn).CornerRadius = UDim.new(0, 6)
    table.insert(state.Elements, { type = "button", btn = chooseBtn })

    local nameBox = Instance.new("TextBox")
    nameBox.Size = UDim2.new(1, -20, 0, 24)
    nameBox.Position = UDim2.new(0, 10, 0, 58)
    nameBox.BackgroundColor3 = _inputColor()
    nameBox.BackgroundTransparency = 0.35
    nameBox.BorderSizePixel = 0
    nameBox.PlaceholderText = "name (empty = default)"
    nameBox.PlaceholderColor3 = themes[state.Current].Text
    nameBox.Text = settings.CustomAvatar.Name or ""
    nameBox.TextColor3 = themes[state.Current].Text
    nameBox.Font = Enum.Font.Gotham
    nameBox.TextSize = 12
    nameBox.ClearTextOnFocus = false
    nameBox.TextXAlignment = Enum.TextXAlignment.Left
    nameBox.TextYAlignment = Enum.TextYAlignment.Center
    nameBox.ZIndex = 31
    nameBox.Parent = pop
    Instance.new("UICorner", nameBox).CornerRadius = UDim.new(0, 6)
    do
        local _padNa = Instance.new("UIPadding")
        _padNa.PaddingLeft = UDim.new(0, 8)
        _padNa.Parent = nameBox
    end
    table.insert(state.Elements, { type = "textbox", label = title, box = nameBox })

    local applyBtn = Instance.new("TextButton")
    applyBtn.Size = UDim2.new(1, -20, 0, 24)
    applyBtn.Position = UDim2.new(0, 10, 0, 86)
    applyBtn.BackgroundColor3 = _inputColor()
    applyBtn.BackgroundTransparency = 0.35
    applyBtn.BorderSizePixel = 0
    applyBtn.Text = "Apply"
    applyBtn.TextColor3 = themes[state.Current].Text
    applyBtn.Font = Enum.Font.GothamBold
    applyBtn.TextSize = 12
    applyBtn.ZIndex = 31
    applyBtn.Parent = pop
    Instance.new("UICorner", applyBtn).CornerRadius = UDim.new(0, 6)
    table.insert(state.Elements, { type = "button", btn = applyBtn })

    local statusLbl = Instance.new("TextLabel")
    statusLbl.Size = UDim2.new(1, -20, 0, 14)
    statusLbl.Position = UDim2.new(0, 10, 0, 114)
    statusLbl.BackgroundTransparency = 1
    statusLbl.Text = ""
    statusLbl.TextColor3 = themes[state.Current].Text
    statusLbl.TextTransparency = 0.35
    statusLbl.Font = Enum.Font.Gotham
    statusLbl.TextSize = 10
    statusLbl.TextXAlignment = Enum.TextXAlignment.Left
    statusLbl.ZIndex = 31
    statusLbl.Parent = pop
    table.insert(state.Elements, { type = "text", label = statusLbl })

    local manualBox = Instance.new("TextBox")
    manualBox.Size = UDim2.new(1, -20, 0, 24)
    manualBox.Position = UDim2.new(0, 10, 0, 130)
    manualBox.BackgroundColor3 = _inputColor()
    manualBox.BackgroundTransparency = 0.35
    manualBox.BorderSizePixel = 0
    manualBox.PlaceholderText = "or file name in executor workspace"
    manualBox.PlaceholderColor3 = themes[state.Current].Text
    manualBox.Text = ""
    manualBox.TextColor3 = themes[state.Current].Text
    manualBox.Font = Enum.Font.Gotham
    manualBox.TextSize = 12
    manualBox.ClearTextOnFocus = false
    manualBox.TextXAlignment = Enum.TextXAlignment.Left
    manualBox.TextYAlignment = Enum.TextYAlignment.Center
    manualBox.ZIndex = 31
    manualBox.Parent = pop
    Instance.new("UICorner", manualBox).CornerRadius = UDim.new(0, 6)
    do
        local _padMa = Instance.new("UIPadding")
        _padMa.PaddingLeft = UDim.new(0, 8)
        _padMa.Parent = manualBox
    end
    table.insert(state.Elements, { type = "textbox", label = title, box = manualBox })

    local scroll = Instance.new("ScrollingFrame")
    scroll.Size = UDim2.new(1, -20, 1, -164)
    scroll.Position = UDim2.new(0, 10, 0, 158)
    scroll.BackgroundTransparency = 1
    scroll.BorderSizePixel = 0
    scroll.ScrollBarThickness = 2
    scroll.ScrollBarImageColor3 = themes[state.Current].Accent
    scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
    scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
    scroll.ClipsDescendants = true
    scroll.ZIndex = 31
    scroll.Parent = pop

    local list = Instance.new("UIListLayout")
    list.Padding = UDim.new(0, 3)
    list.SortOrder = Enum.SortOrder.LayoutOrder
    list.Parent = scroll

    local pendingFile, pendingRow = nil, nil
    local function _isImg(p)
        if type(p) ~= "string" then return false end
        local ext = p:lower():match("%.(%w+)$")
        return ext == "png" or ext == "jpg" or ext == "jpeg" or ext == "gif" or ext == "webp"
    end

    local _scan
    _scan = function()
        for _, c in ipairs(scroll:GetChildren()) do
            if c:IsA("TextButton") or c:IsA("TextLabel") then c:Destroy() end
        end
        pendingFile, pendingRow = nil, nil
        if type(listfiles) ~= "function" then
            statusLbl.Text = "listfiles: not supported by executor"
            return
        end
        local files = {}
        local function _tryList(p)
            local ok, res = pcall(listfiles, p)
            if ok and type(res) == "table" then return res end
            return nil
        end
        statusLbl.Text = "scan: workspace..."
        local dirs = {}
        for _, base in ipairs({ "", "./", "workspace", "./workspace" }) do
            local res = _tryList(base)
            if res then
                for _, p in ipairs(res) do
                    if _isImg(p) then table.insert(files, p) end
                    local nm = p:match("[/\\]([^/\\]+)$") or p
                    if not nm:find("%.") then table.insert(dirs, p) end
                end
            end
            if #files > 0 then break end
        end
        -- v215: the same folder is often listed under several path spellings
        -- ("workspace", "./workspace", ...) - dedupe by folder name so files
        -- are not scanned (and listed) twice
        do
            local seenDir, dirs2 = {}, {}
            for _, dpath in ipairs(dirs) do
                local dbase = (dpath:match("[/\\]([^/\\]+)$") or dpath):lower()
                if not seenDir[dbase] then
                    seenDir[dbase] = true
                    table.insert(dirs2, dpath)
                end
            end
            dirs = dirs2
        end
        statusLbl.Text = "scan: workspace folders..."
        for _, d in ipairs(dirs) do
            if #files >= 300 then break end
            task.wait()
            local fl = _tryList(d)
            if fl then
                for _, p in ipairs(fl) do
                    if _isImg(p) and #files < 300 then table.insert(files, p) end
                end
            end
        end
        statusLbl.Text = "scan: user folders..."
        local wUsers = _tryList("C:\\Users")
        if wUsers then
            for _, u in ipairs(wUsers) do
                if type(u) == "string" then
                    for _, sub in ipairs({ "Downloads", "Desktop", "Pictures", "Documents" }) do
                        task.wait()
                        local fl = _tryList(u .. "\\" .. sub)
                        if fl then
                            for _, p in ipairs(fl) do
                                if _isImg(p) and #files < 300 then table.insert(files, p) end
                            end
                        end
                    end
                end
            end
        end
        local mUsers = _tryList("/Users")
        if mUsers then
            for _, u in ipairs(mUsers) do
                if type(u) == "string" then
                    for _, sub in ipairs({ "Downloads", "Desktop", "Pictures", "Documents" }) do
                        task.wait()
                        local fl = _tryList(u .. "/" .. sub)
                        if fl then
                            for _, p in ipairs(fl) do
                                if _isImg(p) and #files < 300 then table.insert(files, p) end
                            end
                        end
                    end
                end
            end
        end
        if #files == 0 then
            statusLbl.Text = "no images found — type file name below"
            local hint = Instance.new("TextLabel")
            hint.Size = UDim2.new(1, -8, 0, 44)
            hint.BackgroundTransparency = 1
            hint.Text = "Executor may block folder listing. Put a png/jpg into its workspace folder and type the file name in the field below, then Apply."
            hint.TextColor3 = themes[state.Current].Text
            hint.TextTransparency = 0.35
            hint.Font = Enum.Font.Gotham
            hint.TextSize = 10
            hint.TextWrapped = true
            hint.ZIndex = 31
            hint.Parent = scroll
            return
        end
        -- v215: dedupe by file name - the same image can be reached through
        -- duplicate base paths, which used to show every file twice
        do
            local seenBase, files2 = {}, {}
            for _, fpath in ipairs(files) do
                local fbase = (fpath:match("[/\\]([^/\\]+)$") or fpath):lower()
                if not seenBase[fbase] then
                    seenBase[fbase] = true
                    table.insert(files2, fpath)
                end
            end
            files = files2
        end
        statusLbl.Text = "found: " .. #files .. " — click file, then Apply"
        for i, p in ipairs(files) do
            local row = Instance.new("TextButton")
            row.Size = UDim2.new(1, -4, 0, 22)
            row.BackgroundColor3 = _inputColor()
            row.BackgroundTransparency = 0.35
            row.BorderSizePixel = 0
            row.Text = p:match("[/\\]([^/\\]+)$") or p
            row.TextColor3 = themes[state.Current].Text
            row.Font = Enum.Font.Gotham
            row.TextSize = 11
            row.TextTruncate = Enum.TextTruncate.AtEnd
            row.ZIndex = 31
            row.Parent = scroll
            Instance.new("UICorner", row).CornerRadius = UDim.new(0, 6)
            row.MouseButton1Click:Connect(function()
                if pendingRow and pendingRow ~= row then
                    pendingRow.BackgroundTransparency = 0.35
                end
                pendingRow = row
                pendingFile = p
                row.BackgroundTransparency = 0
                statusLbl.Text = "selected: " .. (p:match("[/\\]([^/\\]+)$") or p)
            end)
        end
    end

    local function _runScan()
        statusLbl.Text = "scanning..."
        task.delay(0.1, function()
            local okS, errS = pcall(_scan)
            if not okS then
                statusLbl.Text = "error: " .. tostring(errS):sub(1, 70)
            end
        end)
    end
    chooseBtn.MouseButton1Click:Connect(_runScan)
    _refreshAvatarFiles = _runScan

    applyBtn.MouseButton1Click:Connect(function()
        settings.CustomAvatar.Name = nameBox.Text:match("^%s*(.-)%s*$") or ""
        local nm = manualBox.Text:match("^%s*(.-)%s*$") or ""
        local applied = false
        if pendingFile then
            settings.CustomAvatar.Image = "file:" .. pendingFile
            settings.CustomAvatar.Enabled = true
            applied = _applyFooterAvatar()
        elseif nm ~= "" then
            settings.CustomAvatar.Image = "file:" .. nm
            settings.CustomAvatar.Enabled = true
            applied = _applyFooterAvatar()
        else
            _applyFooterAvatar()
            applied = true
        end
        if applied then
            statusLbl.Text = "applied"
        else
            statusLbl.Text = "failed: file not readable — move it to executor workspace"
        end
    end)
end

_toggleAvatarPopup = function()
    if not _avatarPopup then return end
    _avatarPopup.Visible = not _avatarPopup.Visible
    if _avatarPopup.Visible and _refreshAvatarFiles then
        _refreshAvatarFiles()
    end
end

local function _updateUITheme()
    local t = themes[state.Current]
    local inputCol = _inputColor()
    for _, e in pairs(state.Elements) do
        if e.type == "toggle" then
            e.label.TextColor3 = t.Text
            local ltT = t.Light == true
            e.container.BackgroundColor3 = e.isOn and (ltT and t.Accent or _tabSelectColor) or (ltT and Color3.fromRGB(172, 170, 146) or Color3.fromRGB(82, 82, 94))
            e.container.BackgroundTransparency = e.isOn and 0 or (ltT and 0 or 0.35)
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
                    if type(item) == "table" and item.btn then item = item.btn end
                    if typeof(item) == "Instance" then
                        item.BackgroundColor3 = t.Panel
                        item.TextColor3 = t.Text
                    end
                end
            end
        elseif e.type == "keybind" then
            e.label.TextColor3 = t.Text
            e.btn.BackgroundColor3 = inputCol
            e.btn.TextColor3 = t.Text
        elseif e.type == "text" then
            e.label.TextColor3 = t.Text
        elseif e.type == "line" then
            e.label.BackgroundColor3 = t.Outline
        elseif e.type == "accentline" then
            e.label.BackgroundColor3 = t.Accent
        elseif e.type == "panelbg" then
            e.label.BackgroundColor3 = t.Panel
        elseif e.type == "stroke" then
            pcall(function() e.label.Color = t.Outline end)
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
            if e.btn3 then e.btn3.BackgroundColor3 = t.Accent end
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

local _applyTheme, _applySky, _customSky, _fovCircle, _camCircle, _triggerCircle, _updateFovCircle, _skyStash, _applyBackground, _bgGradTween, _vis
local _saveConfig, _loadConfig, _configFile, _getConfigPath, _listSavedConfigs, _deleteConfig, _resetToDefaults

local function _makeFrameCircle()
    local f = Instance.new("Frame")
    f.AnchorPoint = Vector2.new(0.5, 0.5)
    f.BackgroundTransparency = 1
    f.BorderSizePixel = 0
    f.ZIndex = 50
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(1, 0)
    corner.Parent = f
    local stroke = Instance.new("UIStroke")
    stroke.Thickness = 1.5
    stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    stroke.Parent = f
    f.Parent = ScreenGui
    return setmetatable({}, {
        __index = function(_, k)
            if k == "Remove" then return function() f:Destroy() end end
            if k == "Visible" then return f.Visible end
            if k == "Radius" then return f.Size.X.Offset / 2 end
            if k == "Color" then return stroke.Color end
            if k == "Thickness" then return stroke.Thickness end
            return nil
        end,
        __newindex = function(_, k, v)
            if k == "Visible" then f.Visible = v
            elseif k == "Radius" then f.Size = UDim2.new(0, v * 2, 0, v * 2)
            elseif k == "Color" then stroke.Color = v
            elseif k == "Position" then f.Position = UDim2.new(0, v.X, 0, v.Y)
            elseif k == "Thickness" then stroke.Thickness = v
            end
        end,
    })
end


local _camCircleColor = Color3.fromRGB(255, 170, 80)
local _triggerCircleColor = Color3.fromRGB(80, 255, 140)
local _fcR, _fcC, _ccR, _ccC, _trR, _trC
_updateFovCircle = CTN_NO_VIRTUALIZE(function()
    local visible = settings.Silent.Enabled and settings.Silent.ShowCircle and (settings.Silent.Mode == "Always" or settings.Silent.Active)
    local camVisible = settings.Camlock.Enabled and settings.Camlock.ShowCircle and settings.Camlock.FOVRadius > 0
    local triggerVisible = settings.TriggerBot.Enabled and settings.TriggerBot.ShowCircle and (settings.TriggerBot.Mode == "Always" or settings.TriggerBot.Active) and (settings.TriggerBot.FOV or 0) > 0
    if not visible and not camVisible and not triggerVisible and not (_fovCircle and _fovCircle.Visible) and not (_camCircle and _camCircle.Visible) and not (_triggerCircle and _triggerCircle.Visible) then
        return
    end
    pcall(function()
        if visible then
            if not _fovCircle then _fovCircle = _makeFrameCircle() _fcR = nil _fcC = nil end
            if not _fovCircle.Visible then _fovCircle.Visible = true end
            local r = math.max(0, settings.Silent.FOV or 0)
            if _fcR ~= r then _fcR = r _fovCircle.Radius = r end
            local col = settings.ESP.Color
            if _fcC ~= col then _fcC = col _fovCircle.Color = col end
            local m = state._mouseGuiPosition()
            _fovCircle.Position = m
        elseif _fovCircle and _fovCircle.Visible then
            _fovCircle.Visible = false
        end
        if camVisible then
            if not _camCircle then _camCircle = _makeFrameCircle() _ccR = nil _ccC = nil end
            if not _camCircle.Visible then _camCircle.Visible = true end
            local r2 = math.max(0, settings.Camlock.FOVRadius or 0)
            if _ccR ~= r2 then _ccR = r2 _camCircle.Radius = r2 end
            local col2 = _camCircleColor
            if _ccC ~= col2 then _ccC = col2 _camCircle.Color = col2 end
            local m2 = state._mouseGuiPosition()
            _camCircle.Position = m2
        elseif _camCircle and _camCircle.Visible then
            _camCircle.Visible = false
        end
        if triggerVisible then
            if not _triggerCircle then _triggerCircle = _makeFrameCircle() _trR = nil _trC = nil end
            if not _triggerCircle.Visible then _triggerCircle.Visible = true end
            local r3 = math.max(0, settings.TriggerBot.FOV or 0)
            if _trR ~= r3 then _trR = r3 _triggerCircle.Radius = r3 end
            local col3 = _triggerCircleColor
            if _trC ~= col3 then _trC = col3 _triggerCircle.Color = col3 end
            _triggerCircle.Position = state._mouseGuiPosition()
        elseif _triggerCircle and _triggerCircle.Visible then
            _triggerCircle.Visible = false
        end
    end)
end)

-- v177: eject-time probe. The manual console probe ran MINUTES after the break
-- and showed healthy structure (every Character present, real local body) -
-- which means we need the state AT the break moment: model positions
-- (frozen? sky-parked? transparent?) and the FIRST non-Bike error of the
-- storm. Runs at eject, +3s, and on unload; ~1 F9 line per player.
state._diagProbe = function(label, brief)
    -- v189: probe v2. hrp=0 alone cannot tell a knocked player (Da Hood removes
    -- only the HRP server-side while knocked - normal) from the broken/plasticine
    -- state (model present, HRP AND Humanoid gone). BodyEffects["K.O"] is the
    -- discriminator, so every line now carries ko= and the header carries a
    -- summary: alive (HRP present), knocked (no HRP, K.O readable true),
    -- stripped (no HRP and no K.O readable = broken/desync/dead body).
    local lines = {}
    local alive, knocked, stripped = 0, 0, 0
    for _, pl in ipairs(services.Players:GetPlayers()) do
        local ch = pl.Character
        local rt = ch and ch:FindFirstChild("HumanoidRootPart")
        local hu = ch and ch:FindFirstChildOfClass("Humanoid")
        local be = ch and ch:FindFirstChild("BodyEffects")
        local ko = be and (be:FindFirstChild("K.O") or be:FindFirstChild("KO"))
        local kov = ko and ko.Value or nil
        local pos = rt and rt.Position
        if rt then
            alive = alive + 1
        elseif kov == true then
            knocked = knocked + 1
        elseif ch then
            stripped = stripped + 1
        end
        lines[#lines + 1] = pl.Name
            .. " char=" .. (ch and "1" or "0")
            .. " hrp=" .. (rt and "1" or "0")
            .. " ko=" .. (kov == nil and "-" or tostring(kov))
            .. " pos=" .. (pos and (math.floor(pos.X) .. "," .. math.floor(pos.Y) .. "," .. math.floor(pos.Z)) or "-")
            .. " tr=" .. (rt and rt.Transparency or "-")
            .. " hp=" .. (hu and math.floor(hu.Health) or "-")
    end
    VAVILON_LOG("[Vavilon] Probe " .. label .. ": " .. #lines .. " players (alive=" .. alive .. " knocked=" .. knocked .. " stripped=" .. stripped .. ")")
    -- v194: brief mode - bisect probes inside eject; header only, no 18 lines
    if not brief then
        for _, l in ipairs(lines) do VAVILON_LOG("[Vavilon] P " .. l) end
    end
    pcall(function()
        local hist = game:GetService("LogService"):GetLogHistory()
        local shown = 0
        for i = #hist, 1, -1 do
            local e = hist[i]
            if e.messageType == Enum.MessageType.Error
                and not e.message:find("Bike", 1, true)
                and not e.message:find("Car", 1, true)
                and not e.message:find("Vavilon", 1, true) then
                VAVILON_LOG("[Vavilon] LogErr: " .. e.message:sub(1, 200))
                shown = shown + 1
                if shown >= 10 then break end
            end
        end
    end)
end

-- v178: desync watchdog. The position probe proved the break state: OTHER
-- players keep their Character models but their HumanoidRootPart is GONE
-- locally (their characters stopped streaming to us), while our own shooting
-- stops registering server-side. Da Hood only removes HRP for knocked players,
-- so MANY alive-looking players without HRP at once = the desync state.
-- Detect it automatically and capture the moment with the v177 probe.
state._desyncHits = 0
table.insert(state.Connections, services.RunService.Heartbeat:Connect(function()
    -- v522: copy lite - copies stream characters differently and the
    -- probe kept firing there (recurring stack overflow reports)
    if state._isCopy then return end
    do
        -- v198: stay silent while a C stack overflow storm is active
        local _stE = __ctnEnv.CTN_STORM_GET()
        if _stE and os.clock() < (_stE.t or 0) then return end
    end
    if os.clock() < (state._desyncNext or 0) then return end
    state._desyncNext = os.clock() + 1
    local others, missing = 0, 0
    for _, pl in ipairs(services.Players:GetPlayers()) do
        if pl ~= LocalPlayer and pl.Character then
            others = others + 1
            if not pl.Character:FindFirstChild("HumanoidRootPart") then
                missing = missing + 1
            end
        end
    end
    if others >= 4 and missing >= math.max(4, math.floor(others * 0.6)) then
        state._desyncHits = state._desyncHits + 1
        if state._desyncHits == 3 then
            VAVILON_LOG("[Vavilon] DESYNC: " .. missing .. "/" .. others .. " players lost their HumanoidRootPart locally - their characters stopped streaming. Shots may not register; only a rejoin restores it.")
            pcall(function() state._diagProbe("desync") end)
        end
    else
        state._desyncHits = 0
    end
end))

-- v193: eject must leave ZERO vavilon GUI in CoreGui. The main "_ui"
-- ScreenGui was always destroyed, but "_vavilon_load_error" (created by
-- the xpcall handler of any failed load in this session) and any other
-- "_vavilon*" instances survived eject - that was the "menu partially
-- remains" report. Sweep immediately and once more 1s later (deferred
-- code can re-parent/clone stragglers).
state._coreGuiSweep = function(tag)
    local _cg = services.CoreGui
    local _n = 0
    for _, _ch in ipairs(_cg:GetChildren()) do
        local _nm = tostring(_ch.Name)
        if _nm == "_ui" or _nm == "_vavilon_load_error" or _nm:sub(1, 8) == "_vavilon" then
            pcall(function() _ch:Destroy() end)
            _n = _n + 1
        end
    end
    if _n > 0 then VAVILON_LOG("[Vavilon] Eject: CoreGui sweep removed " .. _n .. " leftover gui(s) (" .. tostring(tag) .. ")") end
end
local function _killAll()
    local extraLoop = state.NovaUI and state.NovaUI.Extra
    if extraLoop and type(extraLoop.StopSourceLoop) == "function" then
        pcall(extraLoop.StopSourceLoop)
    end
    local _okEj, _errEj = pcall(function()
        -- v167: report the TRUE pre-eject feature state first (the old diag line
        -- printed AFTER the resets, so silent/speed/esp always showed false)
        VAVILON_LOG("[Vavilon] Eject: state silent=" .. tostring(settings.Silent.Enabled) .. "/" .. tostring(settings.Silent.Active) .. " speed=" .. tostring(settings.Speed.Enabled) .. " esp=" .. tostring(settings.ESP.Enabled) .. " camlock=" .. tostring(_Camlock.Target ~= nil) .. " antistomp=" .. tostring(settings.AntiStomp.Enabled) .. " autoTarget=" .. tostring(settings.AutoTarget.Enabled) .. " stompsFired=" .. tostring(state._stompFires or 0) .. " shopTps=" .. tostring(state._shopTps or 0))
        -- v175: the old cleanup destroyed the fake char WITHOUT restoring
        -- LocalPlayer.Character - the pointer stayed on the destroyed model, so
        -- every script reading LocalPlayer.Character kept erroring after eject
        -- (the same Framework error-storm chain documented in v162/v169: nearby
        -- ragdolls mangle into "plasticine" while fresh joiners load normally
        -- ). Repoint to the real body first.
        local _fk = nil
        pcall(function() _fk = game:GetService("CorePackages"):FindFirstChild("_vavilon_fakechar") end)
        if _fk then
            pcall(function()
                local cur = LocalPlayer.Character
                if cur == _fk or cur == nil or cur.Parent == nil then
                    local real = state._asRealChar
                    if not (real and real.Parent) then
                        local wp = workspace:FindFirstChild("Players")
                        real = wp and wp:FindFirstChild(LocalPlayer.Name) or nil
                        if not (real and real.Parent) then real = workspace:FindFirstChild(LocalPlayer.Name) end
                    end
                    if real and real.Parent then
                        LocalPlayer.Character = real
                        pcall(function()
                            local rh = real:FindFirstChildOfClass("Humanoid")
                            workspace.CurrentCamera.CameraSubject = rh or real
                        end)
                        VAVILON_LOG("[Vavilon] Eject: fake char cleared, character repointed")
                    else
                        VAVILON_LOG("[Vavilon] Eject: fake char cleared, real body not found")
                    end
                end
            end)
            pcall(function() _fk:Destroy() end)
        end
        state._asRealChar = nil
        state._asEngaged = nil
        settings.Silent.Enabled = false settings.Silent.Active = false
        settings.Silent.FOV = 1000 settings.Silent.Spread = 100
        if _spreadLib and _originalRoll and _spreadLib.roll ~= _originalRoll then
            pcall(function() _spreadLib.roll = _originalRoll end)
        end
        settings.Speed.Enabled = false settings.Speed.Active = false
        settings.Jump.Enabled = false settings.Jump.Active = false
        settings.Spider.Enabled = false settings.Spider.Active = false
        settings.Hitbox.Enabled = false
        settings.AntiStomp.Enabled = false
        settings.RapidFire.Enabled = false
        pcall(function() if _rfRearm then _rfRearm(false) end end)
        settings.ESP.Enabled = false settings.ESP.Active = false
        if state._espStopRender then state._espStopRender() end
        settings.Avatar.Headless = false
        settings.Avatar.Korblox = false
        settings.Avatar.NoAccessories = false
        if LocalPlayer.Character then
            pcall(function()
                state._setHeadless(LocalPlayer.Character, false)
            end)
            -- v152: bring hidden accessories (hair/hats) back on eject
            state._accSetHidden(LocalPlayer.Character, false)
        end
        _camDisable()
        -- v419: eject must undo EVERYTHING still visible/active - the dance
        -- track looped on the Animator forever, spectate kept the camera
        -- locked on the other player (its CharacterAdded conn is NOT in
        -- state.Connections so it survived eject), godmode kept the state
        -- block on, and the damage feed HUD gui lived outside the sweep
        pcall(function() if state._animTrack then state._animTrack:Stop(0.1) end end)
        state._animTrack = nil
        state._animId = nil
        state._animSelId = nil
        pcall(function() _spectateStop() end)
        pcall(function() if state._godStop then state._godStop() end end)
        state._dmgFeedRows = {}
        pcall(function() if state._dmgFeedGui then state._dmgFeedGui:Destroy() end end)
        _Camlock.unbind()
        settings.Silent.ShowCircle = false
        if _fovCircle then pcall(function() _fovCircle.Visible = false end) _fovCircle = nil end
        if _camCircle then pcall(function() _camCircle.Visible = false end) _camCircle = nil end
        if _triggerCircle then pcall(function() _triggerCircle.Visible = false end) _triggerCircle = nil end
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
        -- v318: eject must not lower the FPS cap - restore the user's cap
        pcall(function() if setfpscap and settings.FPS.Unlock then setfpscap(settings.FPS.Cap) end end)
        -- v148/v159/v174: restore ONLY players we actually modified, and ONLY when
        -- the body is STABLE (state._hbStable). The old eject path Size-wrote every
        -- cached body at once - including ones mid-ragdoll (just thrown/knocked,
        -- K.O not replicated yet) - which mangled the ragdoll into "plasticine".
        -- Stable bodies restore immediately; unstable ones get their outline
        -- removed now and a re-checked delayed restore through the shared cleanup.
        pcall(function() state._releaseGrabs() end)
        local _hbRestored, _hbSkipped, _hbDeferred = 0, 0, 0
        local function _ejRestore(root2, c2)
            state._hbRestoreRoot(root2, c2)
            state._hbDestroyVisual(c2)
            local ol = root2:FindFirstChild("_vavilonOutline")
            if ol then ol:Destroy() end
        end
        for _, pl in ipairs(services.Players:GetPlayers()) do
            if pl.Character then
                pcall(function()
                    local root = pl.Character:FindFirstChild("HumanoidRootPart")
                    local c = root and state.HitboxCache[root]
                    if root and c then
                        state.HitboxCache[root] = nil
                        if state._hbStable and state._hbStable(pl, root) then
                            _hbRestored = _hbRestored + 1
                            pcall(function() _ejRestore(root, c) end)
                        else
                            _hbDeferred = _hbDeferred + 1
                            state._hbDestroyVisual(c)
                            pcall(function()
                                local ol = root:FindFirstChild("_vavilonOutline")
                                if ol then ol:Destroy() end
                            end)
                            state._hbScheduleRestore(root, c)
                        end
                    end
                end)
            end
        end
        VAVILON_LOG("[Vavilon] Eject: hitbox restored " .. _hbRestored .. ", knocked skipped " .. _hbSkipped .. ", deferred " .. _hbDeferred)
        -- v177: capture the break moment - positions + first storm errors
        pcall(function() state._diagProbe("eject") end)
        task.delay(3, function() pcall(function() state._diagProbe("eject+3s") end) end)

        -- v166: one-time eject diagnostics for the plasticine hunt
        VAVILON_LOG("[Vavilon] Eject: diag silent=" .. tostring(settings.Silent.Enabled) .. "/" .. tostring(settings.Silent.Active) .. " namecallHook=" .. tostring(_namecallOk) .. " mouseIndexHook=" .. tostring(_mouseHitOk) .. " spreadHook=" .. tostring(_spreadLib ~= nil and _originalRoll ~= nil))
        if state._avatarCleanup then
            pcall(state._avatarCleanup, { restoreAppearance = true })
        elseif LocalPlayer.Character then
            local char = LocalPlayer.Character
            state._setHeadless(char, false)
            state._accSetHidden(char, false)
            state._applyKorblox(char, false)
        end
        state._diagProbe("eject+b1", true)
        if _hoverSound then pcall(function() _hoverSound:Destroy() end) end
        if _clickSound then pcall(function() _clickSound:Destroy() end) end
        if _vis and _vis.cleanupAll then pcall(_vis.cleanupAll) end
        state._diagProbe("eject+b2", true)
    end)
    -- v174: the old silent pcall could swallow an error BEFORE the hitbox
    -- restore, leaving every body expanded after eject - report it instead
    if not _okEj then VAVILON_LOG("[Vavilon] Eject: cleanup error: " .. tostring(_errEj)) end
    for _, c in ipairs(state.Connections) do
        pcall(function() if c.Connected then c:Disconnect() end end)
    end
    state._diagProbe("eject+b3", true)
    -- v195/v198: Drawing-like objects are collected and HIDDEN only. The
    -- v197 drain probes pinned the husk wave to Drawing:Remove() itself
    -- (drop within the first 10 drain frames, sky restore still 3s away),
    -- so v198 never removes them - hidden objects are orphaned for
    -- executor GC. Only Drawing-like objects (Remove method) are touched;
    -- game instances are never Destroyed here.
    local _killList, _killSeen = {}, {}
    local function _collectDeep(_obj, _depth)
        local _t = type(_obj)
        if _t == "userdata" then
            local _isDraw = false
            pcall(function() if _obj.Remove then _isDraw = true end end)
            if _isDraw and not _killSeen[_obj] then
                _killSeen[_obj] = true
                _killList[#_killList + 1] = _obj
                pcall(function() _obj.Visible = false end)
            end
        elseif _t == "table" and _depth < 3 then
            local _isDraw = false
            pcall(function() if type(_obj.Remove) == "function" then _isDraw = true end end)
            if _isDraw and not _killSeen[_obj] then
                _killSeen[_obj] = true
                _killList[#_killList + 1] = _obj
                pcall(function() _obj.Visible = false end)
            else
                for _, _v in pairs(_obj) do _collectDeep(_v, _depth + 1) end
            end
        end
    end
    for _, o in pairs(state.ESPPool) do
        pcall(function() _collectDeep(o, 0) end)
    end
    state.ESPPool = {}
    do
        local _reg = type(getgenv) == "function" and getgenv().VAVILON_DRAWINGS or nil
        if type(_reg) == "table" then
            for _, _dw in pairs(_reg) do pcall(function() _collectDeep(_dw, 0) end) end
        end
        if type(getgenv) == "function" then getgenv().VAVILON_DRAWINGS = {} end
    end
    state._hbCleanupCache()
    if _customSky then pcall(function() _customSky:Destroy() end) end
    _customSky = nil
    state._diagProbe("eject+b4", true)
    ScreenGui:Destroy()
    state._diagProbe("eject+b5", true)
    local _restoreSky = function()
        if _skyStash then
            for _, atm in ipairs(_skyStash) do
                pcall(function() atm.Parent = services.Lighting end)
            end
            _skyStash = nil
        end
    end
    if #_killList > 0 then
        -- v202: remember for the Session dashboard
        state._lastHiddenDrawings = #_killList
        VAVILON_LOG("[Vavilon] Eject: drawings hidden " .. tostring(#_killList) .. " (no Remove - replication safe)")
        pcall(function() state._diagProbe("eject+b6", true) end)
        task.delay(3, function()
            _restoreSky()
            pcall(function() state._diagProbe("eject+b7", true) end)
        end)
    else
        _restoreSky()
    end
    pcall(function() state._coreGuiSweep("eject") end)
    task.delay(1, function() pcall(function() state._coreGuiSweep("eject+1s") end) end)
    do
        local _uf = type(getgenv) == "function" and getgenv().VAVILON_UNLOAD or nil
        if type(_uf) == "function" then pcall(_uf) end
    end
    -- v198: restore hooked metamethods - eject must return Roblox to the
    -- exact pre-inject state, hooks included
    pcall(function() if state._unhookIndex then state._unhookIndex() end end)
    pcall(function() if state._unhookNamecall then state._unhookNamecall() end end)
    pcall(function() if state._unhookSpread then state._unhookSpread() end end)
    VAVILON_LOG("[Vavilon] Eject: metamethod hooks restore attempted (index/namecall/spread)")
    state._killed = true
    if LocalPlayer.Character then
        pcall(state._restoreCharacterVisibility, LocalPlayer.Character)
    end
    VAVILON_LOG("[Vavilon] Ejected - all visuals removed")
end

local _hitSoundIds = {
    ["Bubble"] = "rbxassetid://6534947588",
    ["Lazer"] = "rbxassetid://130791043",
    ["Pick"] = "rbxassetid://1347140027",
    ["Pop"] = "rbxassetid://198598793",
    ["Rust"] = "rbxassetid://1255040462",
    ["Sans"] = "rbxassetid://3188795283",
    ["Fart"] = "rbxassetid://130833677",
    ["Big"] = "rbxassetid://5332005053",
    ["Vine"] = "rbxassetid://5332680810",
    ["UwU"] = "rbxassetid://8679659744",
    ["Bruh"] = "rbxassetid://4578740568",
    ["Skeet"] = "rbxassetid://5633695679",
    ["Neverlose"] = "rbxassetid://6534948092",
    ["Fatality"] = "rbxassetid://6534947869",
    ["Bonk"] = "rbxassetid://5766898159",
    ["Minecraft"] = "rbxassetid://5869422451",
    ["Gamesense"] = "rbxassetid://4817809188",
    ["RIFK7"] = "rbxassetid://9102080552",
    ["Bamboo"] = "rbxassetid://3769434519",
    ["Crowbar"] = "rbxassetid://546410481",
    ["Weeb"] = "rbxassetid://6442965016",
    ["Beep"] = "rbxassetid://8177256015",
    ["Bambi"] = "rbxassetid://8437203821",
    ["Stone"] = "rbxassetid://3581383408",
    ["Old Fatality"] = "rbxassetid://6607142036",
    ["Click"] = "rbxassetid://8053704437",
    ["Ding"] = "rbxassetid://7149516994",
    ["Snow"] = "rbxassetid://6455527632",
    ["Laser"] = "rbxassetid://7837461331",
    ["Mario"] = "rbxassetid://2815207981",
    ["Steve"] = "rbxassetid://4965083997",
    ["Call of Duty"] = "rbxassetid://5952120301",
    ["Bat"] = "rbxassetid://3333907347",
    ["TF2 Critical"] = "rbxassetid://296102734",
    ["Saber"] = "rbxassetid://8415678813",
    ["Baimware"] = "rbxassetid://3124331820",
    ["Osu"] = "rbxassetid://7149255551",
    ["TF2"] = "rbxassetid://2868331684",
    ["Slime"] = "rbxassetid://6916371803",
    ["Among Us"] = "rbxassetid://5700183626",
    ["One"] = "rbxassetid://7380502345",
}
local _hitSoundNames = { "Bubble", "Lazer", "Pick", "Pop", "Rust", "Sans", "Fart", "Big", "Vine", "UwU", "Bruh", "Skeet", "Neverlose", "Fatality", "Bonk", "Minecraft", "Gamesense", "RIFK7", "Bamboo", "Crowbar", "Weeb", "Beep", "Bambi", "Stone", "Old Fatality", "Click", "Ding", "Snow", "Laser", "Mario", "Steve", "Call of Duty", "Bat", "TF2 Critical", "Saber", "Baimware", "Osu", "TF2", "Slime", "Among Us", "One" }
local _hitSoundsFolder = workspace:FindFirstChild("VavilonHitSounds")
if not _hitSoundsFolder then
    _hitSoundsFolder = Instance.new("Folder")
    _hitSoundsFolder.Name = "VavilonHitSounds"
    _hitSoundsFolder.Parent = workspace
end
for _, n in ipairs(_hitSoundNames) do
    local _hsOld = _hitSoundsFolder:FindFirstChild(n)
    if _hsOld then _hsOld:Destroy() end
    local _hs = Instance.new("Sound")
    _hs.Name = n
    _hs.SoundId = _hitSoundIds[n]
    _hs.Volume = settings.HitSounds.Volume
    _hs.Parent = _hitSoundsFolder
end
local function _playHitSound()
    if not settings.HitSounds.Enabled then return end
    local src = _hitSoundsFolder:FindFirstChild(settings.HitSounds.Sound)
    if not src then return end
    pcall(function()
        local char = LocalPlayer.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        if not hrp then return end
        local clone = src:Clone()
        clone.Volume = settings.HitSounds.Volume
        clone.Parent = hrp
        clone:Play()
        task.delay(4, function() pcall(function() clone:Destroy() end) end)
    end)
end
local _hitNext = 0
-- v326: per-character health baselines - the old single-target snapshot
-- missed hits whenever the aim target switched or the character respawned
local _hitBase = setmetatable({}, { __mode = "k" })
local _hitRecent = {}
-- v512: record our own shots straight from the tool itself. The Shoot
-- packet watcher above only starts the timer when the shot leaves through
-- MainEvent with that exact command name; if the game fires through a
-- different remote or command, the timer never starts and hit visuals/
-- sounds stay dead without camlock. Activated on our own tools covers
-- every path (guns and melee alike).
do
    local _toolConns = {}
    local function _hookTool(t)
        if t:IsA("Tool") then
            _toolConns[#_toolConns + 1] = t.Activated:Connect(function()
                state._myShotAt = os.clock()
                state._myShotTgt = state._shotTgt and state._shotTgt() or nil
                if state._isCopy and state._hooklessBurst then pcall(state._hooklessBurst) end
                if state._isCopy and state._siPhase then pcall(state._siShot) end
                if (state._toolShotN or 0) < 5 then
                    state._toolShotN = (state._toolShotN or 0) + 1
                    pcall(function() VAVILON_LOG("[Vavilon] hitdiag: tool Activated tgt=" .. tostring(state._myShotTgt and state._myShotTgt.Name or "none")) end)
                end
            end)
        end
    end
    local function _watchChar(char)
        for _, _c in ipairs(_toolConns) do pcall(function() _c:Disconnect() end) end
        _toolConns = {}
        if not char then return end
        for _, t in ipairs(char:GetChildren()) do _hookTool(t) end
        _toolConns[#_toolConns + 1] = char.ChildAdded:Connect(function(t) _hookTool(t) end)
    end
    table.insert(state.Connections, LocalPlayer.CharacterAdded:Connect(function(c) task.spawn(_watchChar, c) end))
    if LocalPlayer.Character then task.spawn(_watchChar, LocalPlayer.Character) end
end
-- v559: hot-path globals hoisted as upvalues - obfuscated builds pay for
-- every global lookup and this loop runs 10x a second over all players
do
    local _hsClock = os.clock
    local _hsPlayers = services.Players
    local _hsFloor = math.floor
    table.insert(state.Connections, services.RunService.Heartbeat:Connect(CTN_NO_VIRTUALIZE(function()
    if not settings.HitSounds.Enabled and not settings.HitEffect.Enabled then return end
    local nowHS = _hsClock()
    if nowHS < _hitNext then return end
    _hitNext = nowHS + 0.1
    pcall(function()
        local tgt
        if not _silentOn() and _Camlock.Active and _Camlock.Target and _Camlock.Target.Character then tgt = _Camlock.Target end
        if not tgt and _strafeTarget then tgt = _strafeTarget end
        -- v383: the HC layer's own silent target must win over the DH-style
        -- _silentAimData - in Hood Customs the DH picker resolves from the
        -- REAL crosshair and returns nil/wrong player, which silenced the
        -- hit sounds whenever camlock was off (damage still landed).
        if not tgt then
            local hct = state._hcHitTarget
            if hct and hct.plr and hct.plr.Parent and nowHS - (hct.t or 0) <= 3 then tgt = hct.plr end
        end
        if not tgt and settings.Silent.Enabled then
            local _, stp = _silentAimData()
            if stp and stp.Parent then tgt = stp.Parent end
        end
        if tgt and tgt.Parent then _hitRecent[tgt.UserId] = nowHS state._hitTgtFreshUntil = nowHS + 2.5 end
    end)
    -- v559: raw shots with no camlock/silent/AT target must still register -
    -- this gate killed the whole HP loop whenever no target was fresh, so
    -- hit visuals/sounds only ever fired with camlock on
    if nowHS > (state._hitTgtFreshUntil or 0)
        and not (state._myShotAt and nowHS - state._myShotAt <= 0.6) then return end
    local hsCache = state._hsRefCache
    if not hsCache then hsCache = setmetatable({}, { __mode = "k" }) state._hsRefCache = hsCache end
    for _, plr in ipairs(_hsPlayers:GetPlayers()) do
        if plr ~= LocalPlayer then
            local c = plr.Character
            if c and c.Parent then
                local curr
                local ce = hsCache[c]
                if not ce or nowHS - ce.at > 2 then
                    local _be = c:FindFirstChild("BodyEffects")
                    local _beH = _be and _be:FindFirstChild("Health")
                    local _hum = c:FindFirstChildOfClass("Humanoid")
                    ce = {
                        h = (_beH and (_beH:IsA("NumberValue") or _beH:IsA("IntValue"))) and _beH or false,
                        u = _hum or false,
                        at = nowHS
                    }
                    hsCache[c] = ce
                end
                local _key = ce.u or c
                if ce.h then
                    curr = _hsFloor(ce.h.Value + 0.5)
                else
                    curr = ce.u and _hsFloor(ce.u.Health + 0.5) or nil
                end
                local prev = _hitBase[_key]
                _hitBase[_key] = curr
                if curr ~= nil and prev ~= nil and curr ~= prev and tgt == plr then
                    pcall(function() VAVILON_LOG("[Vavilon HC] locked target HP: " .. tostring(prev) .. " -> " .. tostring(curr)) end)
                end
                -- v506: hit visuals/sounds only for OUR OWN shots. The old
                -- aim mark (2s window) fired for anyone else damaging the
                -- player we looked at, and with no camlock/silent target at
                -- all nothing ever showed. A drop now counts only when it
                -- happens within 0.6s of our own Shoot packet and (when we
                -- know who we were shooting at) only for that player. With
                -- no known target, any drop right after our shot counts.
                if curr ~= nil and prev ~= nil and curr < prev then
                    local _aimMatch = nowHS - (_hitRecent[plr.UserId] or -1e9) <= 2
                    -- v514: sticky hit like external cheats - while silent is
                    -- ON and this player IS the current silent target, any HP
                    -- drop counts as our hit. They only read health locally,
                    -- no shot packet needed, so this works in every game and
                    -- copy where health replicates.
                    local _sticky = _silentOn() and state._lastSilentPlr == plr
                    local _locked = _sticky or (not _silentOn() and _Camlock.Active and _Camlock.Target == plr)
                    local _myHit
                    if state._myShotAt then
                        local _shotWindow = state._myShotTgt == plr and 1.5 or 0.6
                        _myHit = ((nowHS - state._myShotAt) <= _shotWindow
                            and (state._myShotTgt == nil or state._myShotTgt == plr))
                            or (_aimMatch and _locked)
                    else
                        _myHit = _aimMatch or _sticky
                    end
                    if (state._dropDiagN or 0) < 8 then
                        state._dropDiagN = (state._dropDiagN or 0) + 1
                        pcall(function() VAVILON_LOG("[Vavilon] hitdiag: HP drop " .. plr.Name .. " " .. tostring(prev) .. "->" .. tostring(curr) .. " shotAge=" .. (state._myShotAt and string.format("%.2f", nowHS - state._myShotAt) or "none") .. " shotTgt=" .. tostring(state._myShotTgt and state._myShotTgt.Name or "any") .. " aimMatch=" .. tostring(_aimMatch) .. " hit=" .. tostring(_myHit)) end)
                    end
                    if _myHit then
                        if state._siHit then pcall(state._siHit, plr, nowHS) end
                        _playHitSound()
                        if settings.HitEffect.Enabled then
                            pcall(function()
                                if not c:FindFirstChild("_vavilonHitFx") then
                                    local hl = Instance.new("Highlight")
                                    hl.Name = "_vavilonHitFx"
                                    hl.FillColor = settings.HitEffect.Color
                                    hl.OutlineColor = Color3.fromRGB(255, 255, 255)
                                    hl.FillTransparency = 0.35
                                    hl.OutlineTransparency = 0.1
                                    hl.Parent = c
                                    local tw = services.TweenService:Create(hl, TweenInfo.new(settings.HitEffect.Time, Enum.EasingStyle.Sine, Enum.EasingDirection.In), { FillTransparency = 1, OutlineTransparency = 1 })
                                    tw:Play()
                                    tw.Completed:Connect(function() pcall(function() hl:Destroy() end) end)
                                    task.delay(settings.HitEffect.Time + 0.5, function() pcall(function() hl:Destroy() end) end)
                                end
                            end)
                        end
                    end
                end
            end
        end
    end
end)))
end

local _vis = {
    cc = nil,
    origLighting = nil,
}

function _vis.applyWorldVisuals()
    local cfg = settings.WorldVisuals
    local l = services.Lighting
    if not _vis.origLighting then
        _vis.origLighting = {
            Brightness = l.Brightness,
            ClockTime = l.ClockTime,
            GlobalShadows = l.GlobalShadows,
            Ambient = l.Ambient,
            OutdoorAmbient = l.OutdoorAmbient,
        }
    end
    local anyLighting = cfg.Fullbright or cfg.NoShadows or cfg.AmbientEnabled
    if cfg.NoShadows then
        l.GlobalShadows = false
    else
        l.GlobalShadows = _vis.origLighting.GlobalShadows
    end
    if cfg.Fullbright then
        l.Brightness = 3
        l.ClockTime = 14
        l.Ambient = cfg.AmbientEnabled and cfg.AmbientColor or Color3.fromRGB(178, 178, 178)
        l.OutdoorAmbient = cfg.AmbientEnabled and cfg.AmbientColor or Color3.fromRGB(178, 178, 178)
    elseif cfg.AmbientEnabled then
        l.Ambient = cfg.AmbientColor
        l.OutdoorAmbient = cfg.AmbientColor
    elseif not anyLighting then
        l.Brightness = _vis.origLighting.Brightness
        l.ClockTime = _vis.origLighting.ClockTime
        l.Ambient = _vis.origLighting.Ambient
        l.OutdoorAmbient = _vis.origLighting.OutdoorAmbient
    end
    if cfg.Saturation ~= 0 then
        if not (_vis.cc and _vis.cc.Parent == l) then
            local old = l:FindFirstChild("_vavilonColorFX")
            if old then old:Destroy() end
            local cc = Instance.new("ColorCorrectionEffect")
            cc.Name = "_vavilonColorFX"
            cc.Parent = l
            _vis.cc = cc
        end
        _vis.cc.Enabled = true
        _vis.cc.Saturation = cfg.Saturation
    elseif _vis.cc then
        _vis.cc.Enabled = false
    end
end

function _vis.cleanupAll()
    settings.WorldVisuals.Fullbright = false
    settings.WorldVisuals.NoShadows = false
    settings.WorldVisuals.AmbientEnabled = false
    settings.WorldVisuals.Saturation = 0
    _vis.applyWorldVisuals()
    if _vis.cc then pcall(function() _vis.cc:Destroy() end) _vis.cc = nil end
end

-- =====================================================================
-- v204 UI: collapsible sections. After a page is built, every section
-- header (created by _makeText from a header-prefixed title) becomes
-- clickable: a click folds/unfolds everything below it up to the next
-- header. Chevron icon + canvas size recalc included. Stored on state
-- (200-local limit safe).
-- =====================================================================
-- v278: collapsible sections removed by request - every section stays
-- expanded, no chevrons, no click-to-fold anywhere in the UI
state._applyCollapse = function(panel) end

-- v276: Skin Changer ported from the proven changer script (SkinModules/SkinAssets based,
-- per-weapon skins, special knife mounts + animations). Ribbon knife removed (does not load).
state.SkinLoaderLoaded = false
shared.Saved = shared.Saved or {}
shared.Saved.GunModifiers = shared.Saved.GunModifiers or {}
if type(shared.Saved.GunModifiers.SkinChanger) ~= "table" then
    shared.Saved.GunModifiers.SkinChanger = { Enabled = false, Skins = {} }
end
-- v520: copy lite - copies hand out every skin for free and their
-- protection flags heavy loads (their kick cites namecallInstance); the
-- engine also requires the game's SkinModules on load. Skip it entirely.
if not state._isCopy or (state._copyHas and state._copyHas.skins) then
pcall(function()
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
        VAVILON_LOG("[SkinChanger Error]:", (tostring(p1)))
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
            -- v576: normalized Da Hood knife lookup + original grips recovered
            -- from the game's SkinModules data (kept as fallback for broken skins).
            local function knifeKey(s)
                return tostring(s or ""):lower():gsub(" ", ""):gsub("-", ""):gsub("_", ""):gsub("%[", ""):gsub("%]", "")
            end
            local function knifeCFrame(v)
                if typeof(v) == "CFrame" then return v end
                if type(v) == "table" then
                    local ok, cf = pcall(function() return v.CFrame end)
                    if ok and typeof(cf) == "CFrame" then return cf end
                elseif typeof(v) == "Instance" and v:IsA("BasePart") then
                    return v.CFrame
                end
                return nil
            end
            local function findKnifeSkin(name)
                local Knives = t13.value6 and t13.value6:FindFirstChild("Knives")
                if not Knives then return nil end
                local exact = Knives:FindFirstChild(name)
                if exact then return exact end
                local wanted = knifeKey(name)
                for _, skin in ipairs(Knives:GetChildren()) do
                    if knifeKey(skin.Name) == wanted then return skin end
                end
                return nil
            end
            local KNIFE_GRIP_FALLBACK = {
                katar = CFrame.new(-0.555824697, -0.533429861, 0.0668983459, 0, 1, 0, 0, 0, 1, 1, 0, 0),
                kunai = CFrame.new(0.0728008747, 0.0431479923, 0.0373959541, 0, -1, 0, -0.99999994, 0, 0, 0, 0, -1),
                pink = CFrame.new(-0.200906992, -0.0210727006, -0.00665473938, 0, 1, 0, -0.99999994, 0, 0, 0, 0, 1),
                screwdriver = CFrame.new(0.109568655, -0.0280584544, 0.000621795654, 0, 1, 0, 0, 0, -0.99999994, -1, 0, 0),
                kitchen = CFrame.new(0.0464496613, -0.208359778, -0.0175123215, 0, 0, -1, 0, 1, 0, 1, 0, 0),
                buster = CFrame.new(0.284334183, -0.00799623132, 0.0138845444, 0, 1, 0, 0, 0, 1, 1, 0, 0),
                scissor = CFrame.new(0.0672817826, 0.0748512968, -0.0330171585, -1, 0, 0, 0, -0.99999994, 0, 0, 0, 1),
                boxcutter = CFrame.new(0.133508801, -0.0368869603, 0.0361539125, 1, 0, 0, 0, -1, 0, 0, 0, -1),
                batsharp = CFrame.new(0.0205659866, 0.0712812394, -0.0301570892, 1, 0, 0, 0, -0.99999994, 0, 0, 0, -1),
                redtiger = CFrame.new(0.176477551, 0.0276881456, 0.0265624225, 0, 1, 0, -1, 0, 0, 0, 0, 1),
                golden = CFrame.new(0.269160748, 0.00606650487, -0.00481987, 0, 1, 0, 0, 0, -1, -1, 0, 0),
                emerald = CFrame.new(0.154518723, 0.116676092, 0.000304222107, 0, 1, 0, -1, 0, 0, 0, 0, 1),
                goldenagetanto = CFrame.new(0.395452857, -0.00876617432, -0.0173950195, 4.89857682e-16, 1, 1.62920671e-7, 1, -2.70329972e-14, 1.62920628e-7, 1.62920628e-7, 1.62920671e-7, -1),
                whitetanto = CFrame.new(0.395452857, -0.00876617432, -0.0173950195, 4.89857682e-16, 1, 1.62920671e-7, 1, -2.70329972e-14, 1.62920628e-7, 1.62920628e-7, 1.62920671e-7, -1),
                galacticred = CFrame.new(-0.261539459, 0.0143127441, 0.0307006836, 0, 1, 0, 0, 0, 1, 1, 0, 0),
                dragon = CFrame.new(0.171493769, -0.0721282959, -0.0171813965, 8.15480348e-7, 0.99999994, 4.55676854e-7, -1.00000203, 6.4963109e-7, 2.51534473e-8, 2.88709696e-8, -4.56442649e-7, 1.00000012),
                heaven = CFrame.new(0.147634387, 0.286956787, -0.00314331055, 8.88577406e-14, 0.798631966, 0.601811886, 1.75618051e-14, -0.601811886, 0.798631966, 1, 6.03960173e-14, 6.75013837e-14),
                void = CFrame.new(0.0116134882, 0.0246582031, 0.00231933594, 1, 0, 0, 0, 1, 0, 0, 0, 1),
                raygun = CFrame.new(-0.406901479, 0.0661621094, 0.0101928711, 1, 0, 0, 0, -1, 0, 0, 0, -1),
                rgbbutterfly = CFrame.new(0.129888415, 0.0243530273, -0.0148620605, 1, 0, 0, 0, -1, 0, 0, 0, -1),
                emeraldbutterfly = CFrame.new(0.129888415, 0.0243530273, -0.0148620605, 1, 0, 0, 0, -1, 0, 0, 0, -1),
                lovekukri = CFrame.new(0.650018692, 0.419342041, -0.0283660889, 0, 1, 0, 0, 0, -1, -1, 0, 0),
                shadow = CFrame.new(1.1250186, 0.0000305175781, 0.000396728516, 0, 1, 0, 1, 0, -4.37113883e-8, -4.37113883e-8, 0, -1),
                frog = CFrame.new(0.763793707, 0.0409240723, -0.0497436523, 0.37460658, 0.927183867, 1.51057435e-7, -0.927183867, 0.37460658, 6.10311588e-8, -1.99520325e-23, -1.62920685e-7, 1),
                cartoon = CFrame.new(0.009542346, 0.0122070312, 0.00538635254, 2.38220323e-8, 1.00000095, -7.88475063e-10, -1.00000298, -2.35862601e-8, 1.92318112e-7, -1.9185245e-7, -7.88077159e-10, 1.00000429),
                stars = CFrame.new(0.983487725, 0.0367431641, -0.00146484375, 0, 1, 0, -1, 0, 0, 0, 0, 1),
                cyankarambit = CFrame.new(-0.0699813366, -0.0199928284, 0.151672363, 6.21539241e-22, 1, 0, 1, 6.21539241e-22, -3.57623663e-17, 3.57623663e-17, 0, -1),
                mystical = CFrame.new(0.146238923, 0.0104064941, -0.0165710449, -3.94430029e-31, 1, 0, 1.00000429, 0, 0, 0, 0, -1.00000429),
                rgbkarambit = CFrame.new(0.147634387, 0.286956787, -0.00314331055, 8.88577406e-14, 0.798631966, 0.601811886, 1.75618051e-14, -0.601811886, 0.798631966, 1, 6.03960173e-14, 6.75013837e-14),
                gpoknife = CFrame.new(0.693048477, -0.0903320312, -0.00289916992, -1, 2.44929371e-16, 1.99520294e-23, 2.44929371e-16, 1, 1.62920685e-7, 1.99520325e-23, 1.62920685e-7, -1),
                gpoknifeprestige = CFrame.new(0.693048477, -0.0903320312, -0.00289916992, -1, 2.44929371e-16, 1.99520294e-23, 2.44929371e-16, 1, 1.62920685e-7, 1.99520325e-23, 1.62920685e-7, -1),
                candy = CFrame.new(0.844940186, 0.132034421, -0.0134277344, -2.27373675e-13, 3.69608081e-26, -1, -4.33481159e-13, 0.999999523, -3.69608266e-26, 1, -4.33480942e-13, 2.27373675e-13),
                blackmarker = CFrame.new(0.0356717706, 0.0152872801, 0.023607254, 0, 1, 0, 0, 0, 1, 1, 0, 0),
                redmarker = CFrame.new(0.0356717706, 0.0152872801, 0.023607254, 0, 1, 0, 0, 0, 1, 1, 0, 0),
                purplemarker = CFrame.new(0.0356717706, 0.0152872801, 0.023607254, 0, 1, 0, 0, 0, 1, 1, 0, 0),
                pinkmarker = CFrame.new(0.0356717706, 0.0152872801, 0.023607254, 0, 1, 0, 0, 0, 1, 1, 0, 0),
                orangemarker = CFrame.new(0.0356717706, 0.0152872801, 0.023607254, 0, 1, 0, 0, 0, 1, 1, 0, 0),
                greenmarker = CFrame.new(0.0356717706, 0.0152872801, 0.023607254, 0, 1, 0, 0, 0, 1, 1, 0, 0),
                brownmarker = CFrame.new(0.0356717706, 0.0152872801, 0.023607254, 0, 1, 0, 0, 0, 1, 1, 0, 0),
                bluemarker = CFrame.new(0.0356717706, 0.0152872801, 0.023607254, 0, 1, 0, 0, 0, 1, 1, 0, 0),
            }
            local function knifeGripFallback(name)
                return KNIFE_GRIP_FALLBACK[knifeKey(name)] or KNIFE_GRIP_FALLBACK[name]
            end
            local function v43(p5)
                local v77 = knifeKey(p5)
                local v78 = v77 == "goldenagetanto"
                if not v78 then v78 = v77 == "gpoknife" end
                if not v78 then v78 = v77 == "gpoknifeprestige" end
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
                            local v132 = knifeKey(p13)
                            local s1, s2
                            if v132 == "goldenagetanto" then s1 = "rbxassetid://13473404819" s2 = "rbxassetid://5917819099" end
                            if v132 == "gpoknife" or v132 == "gpoknifeprestige" then s1 = "rbxassetid://14014278925" s2 = "rbxassetid://4604390759" end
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
                local p13_2 = findKnifeSkin(p13)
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
                local v149 = knifeKey(p13)
                if v149 == "goldenagetanto" then v147 = new(0, -0.2, -1.2) * CFrame.Angles(rad(90), rad(263.7), rad(180)) s3 = "rbxassetid://13473404819" s4 = "rbxassetid://5917819099" end
                if v149 == "gpoknife" or v149 == "gpoknifeprestige" then v147 = new(0, -0.32, -1.07) * CFrame.Angles(rad(90), rad(-97.4), rad(90)) s3 = "rbxassetid://14014278925" s4 = "rbxassetid://4604390759" end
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
                    if t15 then t13.value7 = v168 end
                end
                return t13.value7
            end
            local function v48(p14, p15)
                local v171 = v47()
                if not v171 then return nil end
                local v172 = v171[p14] or v171["[" .. p14:gsub("%[", ""):gsub("%]", "") .. "]"]
                if not v172 then
                    local wantedWeapon = knifeKey(p14)
                    for k, v in pairs(v171) do
                        if knifeKey(k) == wantedWeapon or knifeKey(k) == knifeKey("[" .. p14 .. "]") then
                            v172 = v
                            break
                        end
                    end
                end
                if not v172 then return nil end
                local exact = v172[p15] or v172[p15:gsub("-", " ")] or v172[p15:gsub("-", "")]
                if exact then return exact end
                local wantedSkin = knifeKey(p15)
                for k, v in pairs(v172) do
                    if knifeKey(k) == wantedSkin then return v end
                end
                return nil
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
            local cFrame = CFrame.new(-0.00207519531, 0.0318723917, 0.0401077271, 0, 0, -1, 0, 1, 0, 1, 0, 0)
            t13.value11 = { ["[Silencer]:Electric"] = cFrame, ["[Glock]:Electric"] = cFrame }
            function t13.value12(p19, p20, p21)
                local v204 = knifeCFrame(p21)
                if v204 then return v204 end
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
            state._sc2Restore = function()
                for _sct in pairs(t13.value2) do pcall(t13.value16, _sct) end
                for _sct in pairs(t13.value3) do pcall(v46, _sct) end
                t13.value2 = {}
                t13.value3 = {}
                t13.value4 = {}
            end
            -- v576: fallback for knife skins that the generic path could not
            -- attach. Working skins keep their existing path and offsets.
            t13.knifeFallback = function(tool, skinName, skinData)
                if not tool or not skinName then return false end
                local skin = findKnifeSkin(skinName)
                if not skin then return false end
                local handle = tool:FindFirstChild("Handle")
                local DefaultPart = tool:FindFirstChild("Default")
                if not DefaultPart or not DefaultPart:IsA("BasePart") then
                    DefaultPart = handle and handle:IsA("BasePart") and handle or nil
                end
                if not DefaultPart then return false end
                local grip = knifeCFrame(skinData) or knifeGripFallback(skinName)
                if not grip then
                    local gripOk, gripCf = pcall(function() return tool.GripCFrame end)
                    if gripOk and typeof(gripCf) == "CFrame" then grip = gripCf end
                end
                if not grip then return false end
                local cloneOk, clone = pcall(function() return skin:Clone() end)
                if not cloneOk then return false end
                clone.Name = "\000"
                clone:SetAttribute("_skinclone", true)
                local parts = {}
                if clone:IsA("BasePart") then
                    parts[1] = clone
                else
                    for _, part in ipairs(clone:GetDescendants()) do
                        if part:IsA("BasePart") then table.insert(parts, part) end
                    end
                end
                if #parts == 0 then
                    clone:Destroy()
                    return false
                end
                local primary = nil
                if clone:IsA("Model") then primary = clone.PrimaryPart end
                if not primary then
                    for _, part in ipairs(parts) do
                        if part.Name == "Handle" or part.Name == "Handle.R" then
                            primary = part
                            break
                        end
                    end
                end
                primary = primary or parts[1]
                if clone:IsA("Model") and not clone.PrimaryPart then clone.PrimaryPart = primary end
                if t13.value2[tool] then t13.value16(tool) end
                local rec = {
                    SkinName = skinName,
                    Fallback = true,
                    OriginalSkinName = handle and handle:GetAttribute("SkinName") or "",
                    OriginalTextureID = DefaultPart.TextureID,
                    OriginalTransparency = DefaultPart.Transparency,
                    OriginalLTM = DefaultPart.LocalTransparencyModifier,
                    Default = DefaultPart,
                    ClonedChildren = { clone },
                    Connections = {},
                    HiddenParts = {},
                }
                t13.value2[tool] = rec
                if handle then handle:SetAttribute("SkinName", skinName) end
                local commitOk, commitErr = pcall(function()
                    rec.HiddenParts = v51(tool, DefaultPart, clone)
                    DefaultPart.LocalTransparencyModifier = 1
                    local anchor = Instance.new("Part")
                    anchor.Name = "\000"
                    anchor.Size = Vector3.new(0.001, 0.001, 0.001)
                    anchor.Transparency = 1
                    anchor.CanCollide = false
                    anchor.Anchored = false
                    anchor.Massless = true
                    anchor.Parent = DefaultPart
                    table.insert(rec.ClonedChildren, anchor)
                    local mount = Instance.new("Weld")
                    mount.Part0 = DefaultPart
                    mount.Part1 = anchor
                    mount.C0 = CFrame.new()
                    mount.C1 = CFrame.new()
                    mount.Parent = anchor
                    for _, part in ipairs(parts) do
                        part.CanCollide = false
                        part.Massless = true
                        part.Anchored = false
                        local weld = Instance.new("Weld")
                        weld.Part0 = anchor
                        weld.Part1 = part
                        weld.C0 = grip
                        weld.C1 = part.CFrame:ToObjectSpace(primary.CFrame)
                        weld.Parent = part
                    end
                    clone.Parent = DefaultPart
                end)
                if not commitOk then
                    t13.value16(tool)
                    VAVILON_LOG("[SkinChanger] knife fallback failed: " .. tostring(commitErr))
                end
                return true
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
                        local v297 = knifeCFrame(v290) or knifeGripFallback(p37)
                        if v297 then _pcall(function() p36.GripCFrame = v297 end) end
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
                local knifeGrip = nil
                if v312 then
                    knifeGrip = knifeCFrame(v314) or knifeGripFallback(p37)
                end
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
                        if p37_2 then
                            if p37_2:IsA("MeshPart") then v315 = p37_2 else v315 = p37_2:GetChildren() end
                        end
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
                    local v339 = t13.value12(p36, p37, knifeGrip and { CFrame = knifeGrip } or v314)
                    local v340 = t13.value13(Default, v316, v339)
                    t13.value2[p36].HiddenParts = v51(p36, Default, v340)
                    table.insert(t13.value2[p36].ClonedChildren, v340)
                else
                    if v312 and not v43(p37) and t13.knifeFallback(p36, p37, v314) then return end
                    local v341 = v314
                    if v341 then v341 = v314.TextureID end
                    if v341 then
                        local TextureID2 = v314.TextureID
                        local v343 = typeof(TextureID2) == "Instance"
                        if v343 then v343 = TextureID2:IsA("MeshPart") end
                        if v343 then
                            local v344 = t13.value12(p36, p37, knifeGrip and { CFrame = knifeGrip } or v314)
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
                        local v348 = knifeGrip or knifeCFrame(v314)
                        if v348 then
                            local v349, v350 = _pcall(function() return p36.GripCFrame end)
                            local v351 = t13.value2[p36]
                            local v352 = v349 and v350
                            if not v352 then v352 = CFrame.new() end
                            v351.OriginalGripCFrame = v352
                            _pcall(function() p36.GripCFrame = v348 end)
                        end
                    end
                end
                v52(p36, Handle, p37)
                local v405 = t13.value15(p36.Name, p37)
                if v405 and t13.value2[p36].ShootSound then
                    t13.value2[p36].ShootSound.SoundId = v405
                end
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
            -- v507: native equip animation + equip sound per skin, from the
            -- game's own skin assets. The whitelist skins play theirs inside
            -- value8 (s3/s4) - this table covers every other skin on the
            -- list, played through the generic apply path below.
            __ctnEnv.SKIN_TRACKS = setmetatable({}, { __mode = "k" })
            __ctnEnv.SKIN_ANIM = {
        ["aqua"] = { a = "rbxassetid://120409512712051", s = "rbxassetid://84642692518580" },
        ["arcane"] = { a = "rbxassetid://139028207371910", s = "rbxassetid://129087599712749" },
        ["balloon"] = { a = "rbxassetid://124182131683316", s = "rbxassetid://89720981671799", sl = "rbxassetid://81203597796654", ss = "rbxassetid://129057305501000" },
        ["banhammer"] = { a = "rbxassetid://101734082455033", s = "rbxassetid://14924247275", sl = "rbxassetid://100888647843485", ss = "rbxassetid://6093463160" },
        ["banana"] = { a = "rbxassetid://14774469598", s = "rbxassetid://14756552407" },
        ["beary"] = { a = "rbxassetid://120803452531045", s = "rbxassetid://136847939714595", sl = "rbxassetid://113420665119959" },
        ["block"] = { a = "rbxassetid://83891936203676", s = "rbxassetid://82635010858802", sl = "rbxassetid://128758550654441", ss = "rbxassetid://73974031043598" },
        ["blossom"] = { a = "rbxassetid://124182131683316", s = "rbxassetid://133518539411339", sl = "rbxassetid://79279285781384", ss = "rbxassetid://73974031043598" },
        ["brainrot"] = { a = "rbxassetid://129707517947267", s = "rbxassetid://106928243252891", sl = "rbxassetid://99490339241556" },
        ["bubu"] = { a = "rbxassetid://83790926034622", s = "rbxassetid://81061122386713", sl = "rbxassetid://126963929322066", ss = "rbxassetid://73974031043598" },
        ["butterfly"] = { a = "rbxassetid://116059594221183", s = "rbxassetid://83384611555981", sl = "rbxassetid://123655643312020" },
        ["candy"] = { a = "rbxassetid://14778518400", s = "rbxassetid://14723246098" },
        ["cartoon"] = { a = "rbxassetid://14228857569", s = "rbxassetid://14220989455" },
        ["cat"] = { a = "rbxassetid://18770149140", s = "rbxassetid://18699907799" },
        ["cupid"] = { a = "rbxassetid://16288600723", s = "rbxassetid://16288435360", sl = "rbxassetid://16288592646" },
        ["cyankarambit"] = { a = "rbxassetid://78743267434817", s = "rbxassetid://109954118300727", ss = "rbxassetid://82576270048267" },
        ["dragon"] = { a = "rbxassetid://14217771789", s = "rbxassetid://14217789230" },
        ["duck"] = { a = "rbxassetid://89973862506703", s = "rbxassetid://133518539411339", sl = "rbxassetid://86919094724358", ss = "rbxassetid://9068554227" },
        ["emerald"] = { a = "rbxassetid://78637958125532" },
        ["emeraldbutterfly"] = { a = "rbxassetid://14918231706", s = "rbxassetid://14931902491", sl = "rbxassetid://14918233734" },
        ["etheral"] = { a = "rbxassetid://15403988048", s = "rbxassetid://15399804817", sl = "rbxassetid://15403995174" },
        ["frog"] = { a = "rbxassetid://14217315548", s = "rbxassetid://4681191260" },
        ["gpoii"] = { a = "rbxassetid://129585735985577", s = "rbxassetid://979751563" },
        ["gothic"] = { a = "rbxassetid://17602480739", s = "rbxassetid://17602203736", sl = "rbxassetid://17602483730" },
        ["grumpy"] = { a = "rbxassetid://107525512952804", s = "rbxassetid://137420515715273" },
        ["halloween26"] = { a = "rbxassetid://80700389781565", s = "rbxassetid://128959641920203", sl = "rbxassetid://99764555779962" },
        ["halloween23"] = { a = "rbxassetid://14930305410", s = "rbxassetid://14924263955" },
        ["heartbreak"] = { a = "rbxassetid://79834660360848", s = "rbxassetid://84435455000333" },
        ["jade"] = { a = "rbxassetid://100861370551954", s = "rbxassetid://81147423322987", sl = "rbxassetid://98792787785936", ss = "rbxassetid://129851800356242" },
        ["jellyfish"] = { a = "rbxassetid://91806134647495", s = "rbxassetid://88153824421159", sl = "rbxassetid://112705089692569" },
        ["kawaii"] = { a = "rbxassetid://134033751260618", s = "rbxassetid://95111689516664" },
        ["kingpin"] = { a = "rbxassetid://71018644852803", s = "rbxassetid://82635010858802" },
        ["love"] = { a = "rbxassetid://16281379714", s = "rbxassetid://16261771972" },
        ["lovely"] = { a = "rbxassetid://88357511114476", s = "rbxassetid://130610978995866", sl = "rbxassetid://79279285781384", ss = "rbxassetid://123145222797464" },
        ["metal"] = { a = "rbxassetid://18465336853", s = "rbxassetid://18451942073" },
        ["military"] = { a = "rbxassetid://17117447141", s = "rbxassetid://17112866105" },
        ["mochi"] = { a = "rbxassetid://101065656790507", s = "rbxassetid://93204169514315", sl = "rbxassetid://110533976862550", ss = "rbxassetid://86590852937001" },
        ["moon"] = { a = "rbxassetid://101025626362890", s = "rbxassetid://136245511381616", ss = "rbxassetid://129851800356242" },
        ["music"] = { a = "rbxassetid://96811171427126", s = "rbxassetid://103809694877149" },
        ["mystical"] = { a = "rbxassetid://14496531574", s = "rbxassetid://14489874349" },
        ["nightmare"] = { a = "rbxassetid://95569234021307", s = "rbxassetid://130582129621111" },
        ["penguinicecream"] = { a = "rbxassetid://18152340282" },
        ["petal"] = { a = "rbxassetid://108789057440441", s = "rbxassetid://130610978995866", sl = "rbxassetid://79279285781384", ss = "rbxassetid://123145222797464" },
        ["popsicle"] = { a = "rbxassetid://101863446850286", s = "rbxassetid://136258335960004", sl = "rbxassetid://105907752085550", ss = "rbxassetid://139251956308350" },
        ["portal"] = { a = "rbxassetid://16058633881", s = "rbxassetid://16058846352" },
        ["pumpkincat"] = { a = "rbxassetid://72618941551182", s = "rbxassetid://129701521260350", sl = "rbxassetid://135534851501997" },
        ["rgbbubu"] = { a = "rbxassetid://114901551128354", s = "rbxassetid://87617514527461", sl = "rbxassetid://126963929322066", ss = "rbxassetid://73974031043598" },
        ["rgbbutterfly"] = { a = "rbxassetid://14918231706", s = "rbxassetid://14931902491", sl = "rbxassetid://14918233734" },
        ["rgbkarambit"] = { a = "rbxassetid://14500266726", s = "rbxassetid://14489860007", sl = "rbxassetid://95567610639078" },
        ["raygun"] = { a = "rbxassetid://14929791273", s = "rbxassetid://14924247275" },
        ["reporterhammer"] = { a = "rbxassetid://101734082455033", s = "rbxassetid://14924247275", sl = "rbxassetid://100888647843485", ss = "rbxassetid://6093463160" },
        ["reptile"] = { a = "rbxassetid://18788955930", s = "rbxassetid://18765103349", sl = "rbxassetid://18822034603" },
        ["ribbon"] = { a = "rbxassetid://124102609796063", s = "rbxassetid://130974579277249" },
        ["rosekarambit"] = { a = "rbxassetid://133322604274534", s = "rbxassetid://81838819797562" },
        ["rubyfan"] = { a = "rbxassetid://17363280469" },
        ["runic"] = { a = "rbxassetid://86728147479847", s = "rbxassetid://87254803631266", sl = "rbxassetid://122368020117982", ss = "rbxassetid://129851800356242" },
        ["sakura"] = { a = "rbxassetid://116077835913890", s = "rbxassetid://76858401337065" },
        ["samurai"] = { a = "rbxassetid://109805119286520", s = "rbxassetid://82524013545306" },
        ["shader"] = { a = "rbxassetid://16768096443", s = "rbxassetid://16770028947" },
        ["shark"] = { a = "rbxassetid://121283743397220", s = "rbxassetid://113757347399390", sl = "rbxassetid://138687336154461", ss = "rbxassetid://117950049921876" },
        ["shrimp"] = { a = "rbxassetid://132059469725225", s = "rbxassetid://82225573122590" },
        ["skull"] = { a = "rbxassetid://79609108940071", s = "rbxassetid://104460452838262", ss = "rbxassetid://133657983575161" },
        ["solar"] = { a = "rbxassetid://117446264210938", s = "rbxassetid://104377064398169", ss = "rbxassetid://129851800356242" },
        ["soul"] = { a = "rbxassetid://14918231706", s = "rbxassetid://14931902491", sl = "rbxassetid://14918233734" },
        ["soulii"] = { a = "rbxassetid://127492294952252", s = "rbxassetid://126391275001105" },
        ["spiderlily"] = { a = "rbxassetid://71018644852803", s = "rbxassetid://119025749151226" },
        ["spooky"] = { a = "rbxassetid://15229606419", s = "rbxassetid://15213880640" },
        ["stars"] = { a = "rbxassetid://14477490491", s = "rbxassetid://14438969202", sl = "rbxassetid://14477472666" },
        ["sushi"] = { a = "rbxassetid://14217315548", s = "rbxassetid://4681191260", sl = "rbxassetid://113664070470351" },
        ["undead"] = { a = "rbxassetid://15171600346", s = "rbxassetid://15171624196" },
        ["unicorn"] = { a = "rbxassetid://18770826285", s = "rbxassetid://18765082435" },
        ["vip"] = { a = "rbxassetid://136532305587329", s = "rbxassetid://97689352670659" },
        ["void"] = { a = "rbxassetid://14774699952", s = "rbxassetid://14756591763" },
        ["watermelon"] = { a = "rbxassetid://121283743397220", s = "rbxassetid://122059108971910", sl = "rbxassetid://138687336154461", ss = "rbxassetid://117950049921876" },
        ["winterkarambit"] = { a = "rbxassetid://122662874877696", s = "rbxassetid://137722413196772" },
        ["wire"] = { a = "rbxassetid://97840089951430", s = "rbxassetid://77910843149107" },
        ["wither"] = { a = "rbxassetid://109289105982608", s = "rbxassetid://115131121381778" },
        ["world"] = { a = "rbxassetid://138066022584623", s = "rbxassetid://104512314148286" },
        ["wraith"] = { a = "rbxassetid://127687327772559", s = "rbxassetid://110342039294472", sl = "rbxassetid://109398639510369", ss = "rbxassetid://109363678069091" },
        ["xmas"] = { a = "rbxassetid://15685400944", s = "rbxassetid://15687289998", sl = "rbxassetid://15675788741" },
        ["xmas24"] = { a = "rbxassetid://75179196503233", s = "rbxassetid://113206651631988" },
        ["xmas25"] = { a = "rbxassetid://86045955210187", s = "rbxassetid://71064131717700" },
        ["whitetanto"] = { a = "rbxassetid://13473404819", s = "rbxassetid://5917819099", sl = "rbxassetid://95567610639078" },
            }
            __ctnEnv.SKIN_PLAY = function(tool, name)
                local dat = __ctnEnv.SKIN_ANIM[name:lower():gsub(" ", "")]
                if not dat then return end
                local char = tool.Parent
                local hum = char and char:FindFirstChildOfClass("Humanoid")
                local an = hum and hum:FindFirstChildOfClass("Animator")
                if an and dat.a then
                    pcall(function()
                        local old = __ctnEnv.SKIN_TRACKS[tool]
                        if old then pcall(function() old:Stop() old:Destroy() end) __ctnEnv.SKIN_TRACKS[tool] = nil end
                        local ani = Instance.new("Animation")
                        ani.AnimationId = dat.a
                        local tr = an:LoadAnimation(ani)
                        tr.Looped = false
                        tr:Play()
                        ani:Destroy()
                        tr.Ended:Once(function() pcall(function() tr:Destroy() end) end)
                        __ctnEnv.SKIN_TRACKS[tool] = tr
                    end)
                end
                if dat.s then
                    pcall(function()
                        local sd = Instance.new("Sound")
                        sd.SoundId = dat.s
                        sd.Parent = Workspace
                        sd:Play()
                        sd.Ended:Connect(function() pcall(function() sd:Destroy() end) end)
                        task.delay(8, function() pcall(function() sd:Destroy() end) end)
                    end)
                end
            end
            __ctnEnv.SKIN_SLASH_TRACKS = setmetatable({}, { __mode = "k" })
            __ctnEnv.SKIN_SLASH = function(tool, name)
                local dat = __ctnEnv.SKIN_ANIM[name:lower():gsub(" ", "")]
                if not dat then return end
                local char = tool.Parent
                local hum = char and char:FindFirstChildOfClass("Humanoid")
                local an = hum and hum:FindFirstChildOfClass("Animator")
                if an and dat.sl then
                    pcall(function()
                        local old = __ctnEnv.SKIN_SLASH_TRACKS[tool]
                        if old then pcall(function() old:Stop() old:Destroy() end) __ctnEnv.SKIN_SLASH_TRACKS[tool] = nil end
                        local ani = Instance.new("Animation")
                        ani.AnimationId = dat.sl
                        local tr = an:LoadAnimation(ani)
                        tr.Looped = false
                        tr:Play()
                        ani:Destroy()
                        tr.Ended:Once(function() pcall(function() tr:Destroy() end) end)
                        __ctnEnv.SKIN_SLASH_TRACKS[tool] = tr
                    end)
                end
                if dat.ss then
                    pcall(function()
                        local sd = Instance.new("Sound")
                        sd.SoundId = dat.ss
                        sd.Parent = Workspace
                        sd:Play()
                        sd.Ended:Connect(function() pcall(function() sd:Destroy() end) end)
                        task.delay(8, function() pcall(function() sd:Destroy() end) end)
                    end)
                end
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
                    if v415 and not t13.value2[p39].Fallback then
                        local _sk = __ctnEnv.SKIN_ANIM[v413:lower():gsub(" ", "")]
                        if _sk then
                            local connectionSk = p39.Equipped:Connect(function()
                                if not t13.value2[p39] then return end
                                if p39.Parent ~= LocalPlayer.Character then return end
                                __ctnEnv.SKIN_PLAY(p39, v413)
                            end)
                            if t13.value2[p39].Connections then table.insert(t13.value2[p39].Connections, connectionSk) end
                            if p39.Parent == LocalPlayer.Character then __ctnEnv.SKIN_PLAY(p39, v413) end
                            if _sk.sl or _sk.ss then
                                local connectionSl = p39.Activated:Connect(function()
                                    if not t13.value2[p39] then return end
                                    if p39.Parent ~= LocalPlayer.Character then return end
                                    __ctnEnv.SKIN_SLASH(p39, v413)
                                end)
                                if t13.value2[p39].Connections then table.insert(t13.value2[p39].Connections, connectionSl) end
                            end
                        end
                    end
                    if not t13.value2[p39] then return end
                    local connection = p39.Equipped:Connect(function()
                        if not t13.value2[p39] then return end
                        if p39.Parent ~= LocalPlayer.Character then return end
                        t13.value17(p39, v413)
                    end)
                    if not t13.value2[p39].Connections then t13.value2[p39].Connections = {} end
                    table.insert(t13.value2[p39].Connections, connection)
                    if p39.Parent == LocalPlayer.Character then t13.value17(p39, v413) end
                end
            end
            -- v509: a skinned weapon kept CanCollide=true on its parts - the
            -- skin grip carries it forward, so walking into a wall the WEAPON
            -- hit it first and stopped the player.
            -- v510: this covers GUNS too - revolvers were the worst case, the
            -- long barrel pokes far ahead of the player. Every part of any
            -- skinned tool is forced non-collidable + massless (covers parts
            -- the game's own applier creates after the SkinName change).
            task.spawn(function()
                while not state._killed do
                    pcall(function()
                        for tool, tbl in pairs(t13.value2) do
                            if tbl and tbl.SkinName and tool.Parent then
                                for _, pp in ipairs(tool:GetDescendants()) do
                                    if pp:IsA("BasePart") then
                                        if pp.CanCollide then pp.CanCollide = false end
                                        if not pp.Massless then pp.Massless = true end
                                    end
                                end
                                local hd = tool:FindFirstChild("Handle")
                                if hd and hd:IsA("BasePart") then
                                    if hd.CanCollide then hd.CanCollide = false end
                                    if not hd.Massless then hd.Massless = true end
                                end
                            end
                        end
                    end)
                    task.wait(0.25)
                end
            end)
            local function v54(p40)
                if not p40 then return end
                local _next = next
                local v430, v431 = p40:GetChildren()
                while true do
                    local v432
                    v431, v432 = _next(v430, v431)
                    if not v431 then break end
                    if v432:IsA("Tool") then t13.value18(v432) end
                end
                table.insert(state.Connections, p40.ChildAdded:Connect(function(child)
                    if child:IsA("Tool") then wait(0.1) t13.value18(child) end
                end))
            end
            local function v55(p41)
                if not p41 then return end
                local _next = next
                local v435, v436 = p41:GetChildren()
                while true do
                    local v437
                    v436, v437 = _next(v435, v436)
                    if not v436 then break end
                    if v437:IsA("Tool") then t13.value18(v437) end
                end
                table.insert(state.Connections, p41.ChildAdded:Connect(function(child)
                    if child:IsA("Tool") then wait(0.1) t13.value18(child) end
                end))
            end
            v47()
            local Character = LocalPlayer.Character
            if not Character then Character = LocalPlayer.CharacterAdded:Wait() end
            local Backpack = LocalPlayer:WaitForChild("Backpack", 5)
            v54(Character)
            if Backpack then v55(Backpack) end
            table.insert(state.Connections, LocalPlayer.CharacterAdded:Connect(function(character)
                wait(0.5)
                v54(character)
                local Backpack2 = LocalPlayer:WaitForChild("Backpack", 5)
                if Backpack2 then v55(Backpack2) end
            end))
            function t13.value19()
                local Character3 = LocalPlayer.Character
                if Character3 then
                    local _next = next
                    local v442, v443 = Character3:GetChildren()
                    while true do
                        local v444
                        v443, v444 = _next(v442, v443)
                        if not v443 then break end
                        if v444:IsA("Tool") then t13.value18(v444) end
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
                        if v450:IsA("Tool") then t13.value18(v450) end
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
            table.insert(state.Connections, RunService.Heartbeat:Connect(function()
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
                        str = str .. v458 .. tostring(v459)
                    end
                end                if str ~= t13.value20 then t13.value19() end
            end))
        end)()
    end
    state.SkinLoaderLoaded = true
    -- v455: dump the game's own skin catalog - SkinModules holds the REAL
    -- skin packages (correct textures, positions, animations); the log line
    -- shows every skin name the game ships, so the hardcoded per-weapon
    -- lists in state.SkinWeaponConfigs can be extended to exactly match it
    task.spawn(function()
        local _sm = ReplicatedStorage:FindFirstChild("SkinModules")
        if not _sm then return end
        local _names = {}
        for _, _c in ipairs(_sm:GetDescendants()) do
            if _c:IsA("ModuleScript") and #_names < 200 then _names[#_names + 1] = _c.Name end
        end
        VAVILON_LOG("[Vavilon] skin catalog: " .. #_names .. " modules in SkinModules")
    end)
end)
end

state.SkinWeaponConfigs = {
    ['[Double-Barrel SG]'] = { name = "Double-Barrel SG", skins = { "Default", "Valentine", "Galaxy", "Luck", "Inferno", "Red Hot", "Christmas Wrap", "Golden Age", "Electric", "Golden", "Shadow" } },
    ['[Revolver]'] = { name = "Revolver", skins = { "Default", "Valentine", "Galaxy", "Luck", "Inferno", "Red Hot", "Christmas Wrap", "Golden Age", "Electric", "Golden", "Shadow" } },
    ['[TacticalShotgun]'] = { name = "TacticalShotgun", skins = { "Default", "Valentine", "Galaxy", "Luck", "Inferno", "Red Hot", "Christmas Wrap", "Electric", "Golden", "Shadow" } },
    ['[Shotgun]'] = { name = "Shotgun", skins = { "Default", "Valentine", "Galaxy", "Luck", "Inferno", "Red Hot", "Christmas Wrap", "Electric", "Golden", "Shadow" } },
    ['[SilencerAR]'] = { name = "SilencerAR", skins = { "Default", "Valentine", "Galaxy", "Luck", "Inferno", "Red Hot", "Christmas Wrap", "Electric", "Golden", "Shadow" } },
    ['[Silencer]'] = { name = "Silencer", skins = { "Default", "Valentine", "Galaxy", "Luck", "Inferno", "Red Hot", "Christmas Wrap", "Electric", "Golden", "Shadow" } },
    ['[Glock]'] = { name = "Glock", skins = { "Default", "Valentine", "Galaxy", "Luck", "Inferno", "Red Hot", "Christmas Wrap", "Electric", "Golden", "Shadow" } },
    ['[AR]'] = { name = "AR", skins = { "Default", "Valentine", "Galaxy", "Luck", "Inferno", "Red Hot", "Christmas Wrap", "Electric", "Golden", "Shadow" } },
    ['[AK47]'] = { name = "AK47", skins = { "Default", "Valentine", "Galaxy", "Luck", "Inferno", "Red Hot", "Christmas Wrap", "Electric", "Golden", "Shadow" } },
    ['[SMG]'] = { name = "SMG", skins = { "Default", "Valentine", "Galaxy", "Luck", "Inferno", "Red Hot", "Christmas Wrap", "Electric", "Golden", "Shadow" } },
    ['[P90]'] = { name = "P90", skins = { "Default", "Valentine", "Galaxy", "Luck", "Inferno", "Red Hot", "Christmas Wrap", "Electric", "Golden", "Shadow" } },
    ['[LMG]'] = { name = "LMG", skins = { "Default", "Valentine", "Galaxy", "Luck", "Inferno", "Red Hot", "Christmas Wrap", "Electric", "Golden", "Shadow" } },
    ['[DrumGun]'] = { name = "DrumGun", skins = { "Default", "Valentine", "Galaxy", "Luck", "Inferno", "Red Hot", "Christmas Wrap", "Electric", "Golden", "Shadow" } },
    ['[AUG]'] = { name = "AUG", skins = { "Default", "Valentine", "Galaxy", "Luck", "Inferno", "Red Hot", "Christmas Wrap", "Electric", "Golden", "Shadow" } },
    ['[Rifle]'] = { name = "Rifle", skins = { "Default", "Valentine", "Galaxy", "Luck", "Inferno", "Red Hot", "Christmas Wrap", "Electric", "Golden", "Shadow" } },
    ['[Drum-Shotgun]'] = { name = "Drum-Shotgun", skins = { "Default", "Valentine", "Galaxy", "Luck", "Inferno", "Red Hot", "Christmas Wrap", "Electric", "Golden", "Shadow" } },
    ['[Deagle]'] = { name = "Deagle", skins = { "Default", "Valentine", "Galaxy", "Luck", "Inferno", "Red Hot", "Christmas Wrap", "Electric", "Golden", "Shadow" } },
    ['[Flintlock]'] = { name = "Flintlock", skins = { "Default", "Valentine", "Galaxy", "Luck", "Inferno", "Red Hot", "Christmas Wrap", "Electric", "Golden", "Shadow" } },
    ['[Knife]'] = { name = "Knife", skins = { "Default", "Aqua", "Arcane", "Balloon", "Ban Hammer", "Banana", "Beary", "Block", "Blossom", "Blue Dagger", "Brainrot", "Bubu", "Butterfly", "Candy", "Cartoon", "Cat", "Cupid", "CyanKarambit", "Dragon", "Duck", "Emerald", "Emerald Butterfly", "Etheral", "Frog", "GPO-Knife", "GPO-Knife Prestige", "GPOII", "Gothic", "Green Dagger", "Grumpy", "Halloween 26", "Halloween23", "Heartbreak", "Heaven", "Jade", "Jellyfish", "Kawaii", "Kingpin", "Love", "Lovely", "Metal", "Military", "Mochi", "Moon", "Music", "Mystical", "Nightmare", "Penguin Ice Cream", "Petal", "Popsicle", "Portal", "PumpkinCat", "Purple Dagger", "RGB Bubu", "RGB Butterfly", "RGB Karambit", "Raygun", "Red Dagger", "Reporter Hammer", "Reptile", "Ribbon", "RoseKarambit", "Ruby Fan", "Runic", "Sakura", "Samurai", "Shader", "Shark", "Shrimp", "Skull", "Solar", "Soul", "SoulII", "SpiderLily", "Spooky", "Stars", "Sushi", "Undead", "Unicorn", "VIP", "Void", "Watermelon", "WinterKarambit", "Wire", "Wither", "World", "Wraith", "XMAS", "XMAS24", "Xmas25", "White Tanto" } },
}

-- v576: merge the game's actual knife catalog with the existing list.
do
    local _sm = services.ReplicatedStorage:WaitForChild("SkinModules", 5)
    local _knives = _sm and _sm:WaitForChild("Knives", 5)
    local _cfg = state.SkinWeaponConfigs['[Knife]']
    if _knives and _cfg then
        local _names = {}
        local _seen = {}
        local function _key(s)
            return tostring(s or ""):lower():gsub(" ", ""):gsub("-", ""):gsub("_", ""):gsub("%[", ""):gsub("%]", "")
        end
        local function _add(n)
            local k = _key(n)
            if k ~= "" and not _seen[k] then
                _seen[k] = true
                table.insert(_names, n)
            end
        end
        _add("Default")
        for _, n in ipairs(_cfg.skins or {}) do _add(n) end
        for _, skin in ipairs(_knives:GetChildren()) do
            if skin:IsA("Model") or skin:IsA("BasePart") or skin:IsA("Folder") then _add(skin.Name) end
        end
        table.sort(_names, function(a, b)
            if a == "Default" then return b ~= "Default" end
            if b == "Default" then return false end
            return a < b
        end)
        _cfg.skins = _names
    end
end

-- v307: external-style groupbox - a titled strip above each content panel
local function _groupbox(parent, title, pos, size)
    local box = Instance.new("Frame")
    box.Name = "_groupbox"
    box.Position = pos
    box.Size = size
    box.BackgroundTransparency = 1
    box.BorderSizePixel = 0
    box.Parent = parent
    return box
end

local function _buildPageContent(page, tabName)
        -- v309: sweep stale empty groupbox wrappers left by earlier builds
        pcall(function()
            for _, c in ipairs(page:GetChildren()) do
                if c.Name == "_groupbox" and not c:FindFirstChild("_panel") and not c:FindFirstChild("_panelR")
                    and not c:FindFirstChild("_panelOld") and not c:FindFirstChild("_panelROld") then
                    c:Destroy()
                end
            end
        end)
        local twoCol = (tabName == "Combat" or tabName == "Rage" or tabName == "Shop" or tabName == "Visuals" or tabName == "ESP" or tabName == "Misc" or tabName == "SkyBox" or tabName == "Skin Changer")
        local _gbL = _groupbox(page, twoCol and "Main" or "Options", UDim2.new(0, 0, 0, 54), twoCol and UDim2.new(0.5, -8, 1, -58) or UDim2.new(1, 0, 1, -58))
        local panel = Instance.new("ScrollingFrame")
        panel.Name = "_panel"
        panel.Size = UDim2.new(1, 0, 1, -8)
        panel.Position = UDim2.new(0, 0, 0, 4)
        panel.BackgroundColor3 = themes["Dark"].Panel
        panel.BorderSizePixel = 0
        panel.ScrollBarThickness = 3
        panel.ScrollBarImageColor3 = themes["Dark"].Accent
        panel.CanvasSize = UDim2.new(0, 0, 0, 0)
        panel.ScrollingDirection = Enum.ScrollingDirection.Y
        panel.Parent = _gbL
        Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 8)
        do
            local pst = Instance.new("UIStroke")
            pst.Color = themes["Dark"].Outline
            pst.Thickness = 1
            pst.Transparency = 0.8
            pst.Parent = panel
            table.insert(state.Elements, { type = "stroke", label = pst })
        end

        local panelR = nil
        if twoCol then
            local _gbR = _groupbox(page, "Extra", UDim2.new(0.5, 8, 0, 54), UDim2.new(0.5, -8, 1, -58))
            panelR = Instance.new("ScrollingFrame")
            panelR.Name = "_panelR"
            panelR.Size = UDim2.new(1, 0, 1, -8)
            panelR.Position = UDim2.new(0, 0, 0, 4)
            panelR.BackgroundColor3 = themes["Dark"].Panel
            panelR.BorderSizePixel = 0
            panelR.ScrollBarThickness = 3
            panelR.ScrollBarImageColor3 = themes["Dark"].Accent
            panelR.CanvasSize = UDim2.new(0, 0, 0, 0)
            panelR.ScrollingDirection = Enum.ScrollingDirection.Y
            panelR.Parent = _gbR
            Instance.new("UICorner", panelR).CornerRadius = UDim.new(0, 8)
            do
                local pstR = Instance.new("UIStroke")
                pstR.Color = themes["Dark"].Outline
                pstR.Thickness = 1
                pstR.Transparency = 0.8
                pstR.Parent = panelR
                table.insert(state.Elements, { type = "stroke", label = pstR })
            end
            local paddingR = Instance.new("UIPadding")
            paddingR.PaddingTop = UDim.new(0, 6)
            paddingR.PaddingBottom = UDim.new(0, 10)
            paddingR.PaddingLeft = UDim.new(0, 5)
            paddingR.PaddingRight = UDim.new(0, 5)
            paddingR.Parent = panelR
        end

        local padding = Instance.new("UIPadding")
        padding.PaddingTop = UDim.new(0, 6)
        padding.PaddingBottom = UDim.new(0, 10)
        padding.PaddingLeft = UDim.new(0, 5)
        padding.PaddingRight = UDim.new(0, 5)
        padding.Parent = panel

        local leftPanel = panel
        local leftYOff = 0
        local yOff = 0

        if tabName == "Combat" then
            _makeText(panel, yOff, "━━━ Silent Aim ━━━", 24) yOff = yOff + 27
            if state._isCopy and state._siUnsupported then
                _makeText(panel, yOff, "Silent: Unsupported in this game", 20) yOff = yOff + 24
                _makeText(panel, yOff, "Bullets read from the camera here - use Camlock", 18) yOff = yOff + 22
            else
            _makeCheck(panel, yOff, "Silent Aim", "silent_enabled", settings.Silent.Enabled, settings.Silent.Mode, function(v, m)
                if m then
                    settings.Silent.Mode = m
                    settings.Silent.Active = false
                    if _updateFovCircle then _updateFovCircle() end
                else
                    settings.Silent.Enabled = v
                    if _updateFovCircle then _updateFovCircle() end
                end
            end, true) yOff = yOff + 35
            end
            if settings.Silent.Enabled and not (state._isCopy and state._siUnsupported) then
            if settings.Silent.Mode ~= "Always" then
                _makeKeybind(panel, yOff, "Silent Keybind", settings.Silent.Bind, function(v) settings.Silent.Bind = v end) yOff = yOff + 37
            end
            _makeToggle(panel, yOff, "Auto Shoot", "silent_autoshoot", settings.Silent.AutoShoot, function(v) settings.Silent.AutoShoot = v end) yOff = yOff + 35
            _makeToggle(panel, yOff, "Wall Check", "silent_wall", settings.Silent.Wall, function(v) settings.Silent.Wall = v end) yOff = yOff + 35
            -- v558: visible Live Check toggle - the downed/dead filter was
            -- unconditional since v489, now it can be seen and turned off
            _makeToggle(panel, yOff, "Live Check", "silent_live", settings.Silent.Live, function(v) settings.Silent.Live = v end) yOff = yOff + 35
            _makeSlider(panel, yOff, "Silent FOV Radius", "silent_fov", settings.Silent.FOV, 0, 1000, 1, function(v) settings.Silent.FOV = v end) yOff = yOff + 35
            _makeSlider(panel, yOff, "Silent Max Distance", "silent_max_dist", settings.Silent.MaxDist, 1, 5000, 1, function(v) settings.Silent.MaxDist = v end) yOff = yOff + 35
            _makeToggle(panel, yOff, "Show FOV Circle", "silent_showcircle", settings.Silent.ShowCircle, function(v)
                settings.Silent.ShowCircle = v
                if _updateFovCircle then _updateFovCircle() end
            end) yOff = yOff + 35
            -- v386: no Spread module exists in Hood Customs - the hook never
            -- found one, so the slider is Da Hood only
            if state.GameProfile ~= "HoodCustoms" then
            _makeSlider(panel, yOff, "Bullet Spread", "silent_spread", settings.Silent.Spread, 0, 100, 1, function(v) settings.Silent.Spread = v end) yOff = yOff + 37
            end
            _makeSlider(panel, yOff, "Lead Scale (HC)", "silent_leadscale", settings.Silent.LeadScale or 1, 0, 2, 0.05, function(v) settings.Silent.LeadScale = v end) yOff = yOff + 38
            do
                local _apOpts = { "Head", "Body", "Left Leg", "Right Leg", "Left Arm", "Right Arm", "Closest Part" }
                _makeDropdown(panel, yOff, "Aim Part", _apOpts, table.find(_apOpts, settings.Silent.AimPart) or 1, function(i, v) settings.Silent.AimPart = v end) yOff = yOff + 42
            end
            end
            _makeToggle(panel, yOff, "Auto Prediction (ping)", "silent_autopred", settings.Silent.AutoPrediction, function(v) settings.Silent.AutoPrediction = v end) yOff = yOff + 35
            _makeToggle(panel, yOff, "Auto Lead (adapts to target speed)", "silent_fastlead", settings.Silent.FastLead, function(v) settings.Silent.FastLead = v end) yOff = yOff + 35
            _makeToggle(panel, yOff, "Void Targeting (adaptive - hidden targets)", "silent_void", settings.Silent.VoidTarget, function(v) settings.Silent.VoidTarget = v end) yOff = yOff + 35
            _makeSlider(panel, yOff, "Silent Prediction", "silent_pred", settings.Silent.Prediction, 0, 0.3, 0.001, function(v) settings.Silent.Prediction = v end) yOff = yOff + 38
            if not (state._isCopy and state._siUnsupported) then
            _makeToggle(panel, yOff, "Only Priority Targets", "silent_prionly", settings.Silent.PriorityOnly, function(v) settings.Silent.PriorityOnly = v end, true) yOff = yOff + 35
            if settings.Silent.PriorityOnly then
                _makeText(panel, yOff, "Priority: silent aims ONLY at these players", 18) yOff = yOff + 22
                yOff = yOff + _makePriorityPicker(panel, yOff)
            end
            end
            _makeText(panel, yOff, "━━━ Trigger Bot ━━━", 24) yOff = yOff + 27
            -- v456: same check-circle + Always/Toggle/Hold control as Silent Aim and Camlock
            _makeCheck(panel, yOff, "Trigger Bot", "trigger_enabled", settings.TriggerBot.Enabled, settings.TriggerBot.Mode, function(v, m)
                if m then
                    settings.TriggerBot.Mode = m
                    settings.TriggerBot.Active = false
                else
                    settings.TriggerBot.Enabled = v
                end
            end, true) yOff = yOff + 35
            if settings.TriggerBot.Enabled then
            if settings.TriggerBot.Mode ~= "Always" then
            _makeKeybind(panel, yOff, "Trigger Keybind", settings.TriggerBot.Bind, function(v) settings.TriggerBot.Bind = v end) yOff = yOff + 37
            end
            _makeSlider(panel, yOff, "Trigger FOV", "trigger_fov", settings.TriggerBot.FOV, 10, 500, 1, function(v) settings.TriggerBot.FOV = v end) yOff = yOff + 35
            _makeToggle(panel, yOff, "Show FOV Circle", "trigger_showcircle", settings.TriggerBot.ShowCircle, function(v)
                settings.TriggerBot.ShowCircle = v
                if _updateFovCircle then _updateFovCircle() end
            end) yOff = yOff + 35
            _makeSlider(panel, yOff, "Trigger Max Distance", "trigger_max_distance", settings.TriggerBot.MaxDistance or 500, 0, 5000, 1, function(v) settings.TriggerBot.MaxDistance = v end) yOff = yOff + 35
            _makeSlider(panel, yOff, "Trigger Delay", "trigger_delay", settings.TriggerBot.Delay, 0.05, 1, 0.05, function(v) settings.TriggerBot.Delay = v end) yOff = yOff + 38
            end

            _makeText(panel, yOff, "━━━ Rapid Fire ━━━", 24) yOff = yOff + 27
            _makeToggle(panel, yOff, "Rapid Fire", "rapid_enabled", settings.RapidFire.Enabled, function(v)
                settings.RapidFire.Enabled = v
                if _rfRearm then _rfRearm(v) end
            end, true) yOff = yOff + 35
            _makeSlider(panel, yOff, "Fire Rate Floor (s)", "rapid_floor", settings.RapidFire.Floor, 0, 0.2, 0.01, function(v)
                settings.RapidFire.Floor = v
            end) yOff = yOff + 38


            leftYOff = yOff
            panel = panelR
            yOff = 0

            _makeText(panel, yOff, "━━━ Camlock ━━━", 24) yOff = yOff + 27
            _makeCheck(panel, yOff, "Camlock", "cam_enabled", settings.Camlock.Enabled, settings.Camlock.Mode, function(v, m)
                if m then
                    settings.Camlock.Mode = m
                    if m == "Always" then _camDisable() end
                else
                    settings.Camlock.Enabled = v
                    if not v then _camDisable() elseif v then pcall(_camEnable) end
                end
            end, true) yOff = yOff + 35
            if settings.Camlock.Enabled then
            if settings.Camlock.Mode ~= "Always" then
                _makeKeybind(panel, yOff, "Camlock Keybind", settings.Camlock.ToggleKey, function(v) settings.Camlock.ToggleKey = v end) yOff = yOff + 37
            end
            _makeDropdown(panel, yOff, "Hit Part", _camAllHitPartOptions, table.find(_camAllHitPartOptions, settings.Camlock.HitPart) or 4, function(i, v) settings.Camlock.HitPart = v end) yOff = yOff + 37
            _makeSlider(panel, yOff, "Camlock FOV Radius", "cam_fov", settings.Camlock.FOVRadius, 0, 1000, 1, function(v) settings.Camlock.FOVRadius = v end) yOff = yOff + 35
            _makeToggle(panel, yOff, "Show FOV Circle", "cam_showcircle", settings.Camlock.ShowCircle, function(v)
                settings.Camlock.ShowCircle = v
                if _updateFovCircle then _updateFovCircle() end
            end) yOff = yOff + 35
            _makeSlider(panel, yOff, "Max Distance", "cam_max_dist", settings.Camlock.MaxDistance or 250, 0, 1000, 1, function(v) settings.Camlock.MaxDistance = v end) yOff = yOff + 35
            _makeSlider(panel, yOff, "Smoothness", "cam_smooth", settings.Camlock.Smooth, 0, 1, 0.001, function(v) settings.Camlock.Smooth = v end) yOff = yOff + 35
            _makeToggle(panel, yOff, "Prediction", "cam_pred_enabled", settings.Camlock.PredictionEnabled, function(v) settings.Camlock.PredictionEnabled = v end) yOff = yOff + 35
            _makeSlider(panel, yOff, "Prediction Value", "cam_pred_x", settings.Camlock.PredictionX, 0.001, 0.1, 0.001, function(v)
                settings.Camlock.PredictionX = v settings.Camlock.PredictionY = v settings.Camlock.PredictionZ = v
            end) yOff = yOff + 35
            _makeToggle(panel, yOff, "Wall Check", "cam_wall", settings.Camlock.Conditions.Visible, function(v) settings.Camlock.Conditions.Visible = v end) yOff = yOff + 35
            _makeToggle(panel, yOff, "Knock Check", "cam_knock", settings.Camlock.Conditions.Knocked, function(v) settings.Camlock.Conditions.Knocked = v end) yOff = yOff + 35
            _makeToggle(panel, yOff, "Sticky Aim", "sticky_enabled", settings.Sticky.Enabled, function(v) settings.Sticky.Enabled = v end, true) yOff = yOff + 35
            end

        elseif tabName == "Rage" then
            do
                local bl = Instance.new("TextLabel")
                bl.Size = UDim2.new(1, -20, 0, 22)
                bl.Position = UDim2.new(0, 10, 0, yOff)
                bl.BackgroundTransparency = 1
                bl.Text = "Bannable"
                bl.TextColor3 = Color3.fromRGB(255, 70, 70)
                bl.TextSize = 15
                bl.Font = Enum.Font.GothamBold
                bl.TextXAlignment = Enum.TextXAlignment.Center
                bl.ZIndex = 5
                bl.Parent = panel
                table.insert(state.Elements, { type = "text", label = bl })
            end
            yOff = yOff + 28
            _makeText(panel, yOff, "━━━ Orbit ━━━", 24) yOff = yOff + 27
            _makeToggle(panel, yOff, "Orbit", "strafe_enabled", settings.Strafe.Enabled, function(v)
                settings.Strafe.Enabled = v
                if not v then _strafeTarget = nil end
            end, true) yOff = yOff + 35
            -- v132: sections collapse when their toggle is off
            if settings.Strafe.Enabled then
                _makeKeybind(panel, yOff, "Orbit Select Bind", settings.Strafe.Bind, function(v) settings.Strafe.Bind = v end) yOff = yOff + 37
                _makeSlider(panel, yOff, "Orbit Select Distance", "strafe_select", settings.Strafe.SelectRadius, 50, 5000, 1, function(v) settings.Strafe.SelectRadius = v end) yOff = yOff + 35
                _makeSlider(panel, yOff, "Orbit Radius", "strafe_radius", settings.Strafe.Radius, 5, 100, 1, function(v) settings.Strafe.Radius = v end) yOff = yOff + 35
                _makeSlider(panel, yOff, "Orbit Speed", "strafe_speed", settings.Strafe.Speed, 1, 500, 1, function(v) settings.Strafe.Speed = v end) yOff = yOff + 35
                _makeSlider(panel, yOff, "Orbit Height", "strafe_height", settings.Strafe.Height, 0, 200, 1, function(v) settings.Strafe.Height = v end) yOff = yOff + 38
            end
            _makeText(panel, yOff, "━━━ Resolver ━━━", 24) yOff = yOff + 27
            _makeToggle(panel, yOff, "Resolver", "resolver_enabled", settings.Resolver.Enabled, function(v) settings.Resolver.Enabled = v end, true) yOff = yOff + 35
            if settings.Resolver.Enabled then
            _makeSlider(panel, yOff, "Forgiveness", "resolver_forg", settings.Resolver.Forgiveness, 0, 20, 0.1, function(v) settings.Resolver.Forgiveness = v end) yOff = yOff + 35
            _makeSlider(panel, yOff, "Refresh Time (s)", "resolver_refr", settings.Resolver.Refresh, 0.1, 10, 0.1, function(v) settings.Resolver.Refresh = v end) yOff = yOff + 38
            end

            leftYOff = yOff
            panel = panelR
            yOff = 0

            _makeText(panel, yOff, "━━━ Hitbox Expander ━━━", 24) yOff = yOff + 27
            _makeToggle(panel, yOff, "Hitbox Expander", "hitbox_enabled", settings.Hitbox.Enabled, function(v) settings.Hitbox.Enabled = v end, true) yOff = yOff + 35
            if settings.Hitbox.Enabled then
            _makeSlider(panel, yOff, "Hitbox Size", "hitbox_size", settings.Hitbox.HeadSize, 1, 30, 0.1, function(v) settings.Hitbox.HeadSize = math.clamp(v, 1, 30) end) yOff = yOff + 35
            _makeSlider(panel, yOff, "Transparency", "hitbox_trans", settings.Hitbox.Transparency, 0, 1, 0.01, function(v) settings.Hitbox.Transparency = v end) yOff = yOff + 42
            _makeColorPicker(panel, yOff, "Hitbox Color", settings.Hitbox.Color, function(color)
                settings.Hitbox.Color = color
            end) yOff = yOff + 44
            _makeTextInput(panel, yOff, "Only these players (empty = all)", settings.Hitbox.Targets or "", function(text)
                settings.Hitbox.Targets = text
            end, true) yOff = yOff + 35
            end

            if state.GameProfile ~= "HoodCustoms" and not (state._isCopy and state._siStatic and not state._copyHas.armor) then
            _makeText(panel, yOff, "━━━ Auto Armor ━━━", 24) yOff = yOff + 27
            _makeToggle(panel, yOff, "Auto Armor", "autoarmor_enabled", settings.AutoArmor.Enabled, function(v)
                settings.AutoArmor.Enabled = v
            end, true) yOff = yOff + 35
            if settings.AutoArmor.Enabled then
            _makeText(panel, yOff, "Buys armor when it drops to 20%", 40) yOff = yOff + 42
            end
            _makeText(panel, yOff, "━━━ Death ━━━", 24) yOff = yOff + 27
            _makeToggle(panel, yOff, "Return After Death", "returndeath", settings.Misc.ReturnDeath, function(v)
                settings.Misc.ReturnDeath = v
            end, true) yOff = yOff + 35
            end
        elseif tabName == "Skin Changer" then
            -- v314: the Avatar tab merged in - avatar toggles sit in the left
            -- column so they are visible immediately, skins stay on the right
            _makeText(panel, yOff, "━━━ Avatar ━━━", 24) yOff = yOff + 27
            _makeToggle(panel, yOff, "Headless", "avatar_headless", settings.Avatar.Headless, function(v)
                settings.Avatar.Headless = v
                if LocalPlayer.Character then state._applyAvatarVisualState(LocalPlayer.Character) end
            end) yOff = yOff + 37
            _makeToggle(panel, yOff, "Hide Accessories", "avatar_noacc", settings.Avatar.NoAccessories, function(v)
                settings.Avatar.NoAccessories = v
                -- v152: reversible hide (transparency), Eject can fully restore it
                if LocalPlayer.Character then state._applyAvatarVisualState(LocalPlayer.Character) end
            end) yOff = yOff + 37
            _makeToggle(panel, yOff, "Korblox (Right Leg)", "avatar_korblox", settings.Avatar.Korblox, function(v)
                settings.Avatar.Korblox = v
                if LocalPlayer.Character then state._applyAvatarVisualState(LocalPlayer.Character) end
            end) yOff = yOff + 37
            -- v394: the gun-skin loader hooks Da Hood skin modules that
            -- do not exist in Hood Customs - the whole skins column is
            -- Da Hood only; HC gets just the Avatar toggles above
            leftYOff = yOff
            if state.GameProfile ~= "HoodCustoms" then
            local _scTab = shared.Saved and shared.Saved.GunModifiers and shared.Saved.GunModifiers.SkinChanger
            panel = panelR
            yOff = 0
            _makeToggle(panel, yOff, "Enable Skin Changer", "skin_enabled", _scTab and _scTab.Enabled or false, function(v)
                if shared.Saved and shared.Saved.GunModifiers and shared.Saved.GunModifiers.SkinChanger then
                    shared.Saved.GunModifiers.SkinChanger.Enabled = v
                end
            end, true) yOff = yOff + 35
            _makeText(panel, yOff, "Pick a skin for each weapon - changes apply live.", 24) yOff = yOff + 27
            local _wcfg = state.SkinWeaponConfigs or {}
            local function _normSkin(s)
                return tostring(s or ""):lower():gsub(" ", ""):gsub("-", ""):gsub("_", ""):gsub("%[", ""):gsub("%]", "")
            end
            local _scGroups = {
                { "Pistols", { "[Revolver]", "[Glock]", "[Silencer]", "[Deagle]", "[Flintlock]" } },
                { "SMG & Rifles", { "[SMG]", "[AK47]", "[AR]", "[SilencerAR]", "[AUG]", "[P90]", "[LMG]", "[DrumGun]", "[Rifle]" } },
                { "Shotguns", { "[Shotgun]", "[TacticalShotgun]", "[Double-Barrel SG]", "[Drum-Shotgun]" } },
                { "Knife", { "[Knife]" } },
            }
            for _, _scg in ipairs(_scGroups) do
                _makeText(panel, yOff, "━━━ " .. _scg[1] .. " ━━━", 24) yOff = yOff + 27
                for _, _wkey in ipairs(_scg[2]) do
                    local _wdef = _wcfg[_wkey]
                    if _wdef then
                        local _cur = (_scTab and _scTab.Skins and _scTab.Skins[_wkey]) or "Default"
                        local _curIdx = 1
                        for _i, _n in ipairs(_wdef.skins) do
                            if _normSkin(_n) == _normSkin(_cur) then _curIdx = _i break end
                        end
                        _makeDropdown(panel, yOff, _wdef.name, _wdef.skins, _curIdx, function(i, v)
                            if _scTab then _scTab.Skins[_wkey] = v end
                        end) yOff = yOff + 42
                    end
                end
            end
            _makeButton(panel, yOff, "Reset All Skins", function()
                if _scTab and _scTab.Skins then
                    for _wkey in pairs(_scTab.Skins) do _scTab.Skins[_wkey] = "Default" end
                end
            end) yOff = yOff + 37
            end
        elseif tabName == "avatar" then
            local preview, nickBox
            local function setPreview(userId)
                if not preview then return end
                local okT, url = pcall(function()
                    return Players:GetUserThumbnailAsync(userId, Enum.ThumbnailType.AvatarThumbnail, Enum.ThumbnailSize.Size150x150)
                end)
                if not okT or not url then
                    okT, url = pcall(function()
                        return Players:GetUserThumbnailAsync(userId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size150x150)
                    end)
                end
                if okT and url then
                    preview.Image = url
                else
                    preview.Image = "rbxthumb://type=AvatarThumbnail&id=" .. tostring(userId) .. "&w=150&h=150"
                end
            end
            local function applyFromBox()
                local nick = nickBox and nickBox.Text:match("%S+")
                if not nick then return end
                task.spawn(function()
                    local userId = state._avatarResolveUserId and state._avatarResolveUserId(nick)
                    if not userId then return end
                    local ok = state._avatarApply and state._avatarApply(userId, nick)
                    if ok then
                        state._avatarAppliedNickname = nick
                        setPreview(userId)
                    end
                end)
            end
            local row
            row, nickBox = _makeTextInput(panel, yOff, "Nickname", "")
            yOff = yOff + 44
            _makeButton(panel, yOff, "Apply avatar", applyFromBox)
            yOff = yOff + 44
            preview = Instance.new("ImageLabel")
            preview.Name = "AvatarPreview"
            preview.Size = UDim2.new(0, 150, 0, 150)
            preview.Position = UDim2.new(0, 10, 0, yOff)
            preview.BackgroundColor3 = Color3.fromRGB(20, 20, 26)
            preview.BorderSizePixel = 1
            preview.BorderColor3 = Color3.fromRGB(50, 50, 60)
            preview.ImageTransparency = 0
            preview.ScaleType = Enum.ScaleType.Fit
            preview.Parent = panel
            local corner = Instance.new("UICorner")
            corner.CornerRadius = UDim.new(0, 8)
            corner.Parent = preview
            local stroke = Instance.new("UIStroke")
            stroke.Color = Color3.fromRGB(50, 50, 60)
            stroke.Thickness = 1
            stroke.Parent = preview
            yOff = yOff + 160
        elseif tabName == "Shop" then
            _makeText(panel, yOff, "━━━ Buy Now ━━━", 24) yOff = yOff + 27
            for _, gun in ipairs(state.ShopGuns) do
                _makeButton(panel, yOff, "Buy [" .. gun .. "]", function()
                    task.spawn(function()
                        if state._shopBuy and state._shopBuy(gun) then
                            VAVILON_LOG("[Vavilon] Shop: purchased [" .. gun .. "]")
                        else
                            VAVILON_LOG("[Vavilon] Shop: [" .. gun .. "] not found in Ignored.Shop")
                        end
                    end)
                end) yOff = yOff + 37
            end
            do
                _makeButton(panel, yOff, "Buy [Ammo] x " .. tostring(settings.Shop.AmmoCount or 2), function()
                    task.spawn(function()
                        if state._shopBuyAmmo and state._shopBuyAmmo(settings.Shop.AmmoCount) then
                            VAVILON_LOG("[Vavilon] Shop: ammo bought x" .. tostring(settings.Shop.AmmoCount or 2))
                        else
                            VAVILON_LOG("[Vavilon] Shop: no ammo stands found for owned guns")
                        end
                    end)
                end) yOff = yOff + 37
            end

            leftYOff = yOff
            panel = panelR
            yOff = 0

            _makeText(panel, yOff, "━━━ Auto Buy (restocks after death) ━━━", 24) yOff = yOff + 27
            _makeSlider(panel, yOff, "Ammo Buy Count (0 = off)", "shop_ammo_count", settings.Shop.AmmoCount, 0, 10, 1, function(v)
                settings.Shop.AmmoCount = v
            end) yOff = yOff + 35
            for _, gun in ipairs(state.ShopGuns) do
                _makeToggle(panel, yOff, gun, "shopauto_" .. gun, settings.Shop.Auto[gun] or false, function(v)
                    if v then
                        settings.Shop.Auto[gun] = true
                    else
                        settings.Shop.Auto[gun] = nil
                    end
                end, true) yOff = yOff + 35
            end
            yOff = yOff + 4
        elseif tabName == "Visuals" then
            _makeText(panel, yOff, "━━━ Hit Sounds ━━━", 24) yOff = yOff + 27
            _makeToggle(panel, yOff, "Hit Sounds", "hitsounds_enabled", settings.HitSounds.Enabled, function(v) settings.HitSounds.Enabled = v end, true) yOff = yOff + 35
            do
                local _defIdx = 1
                for i, n in ipairs(_hitSoundNames) do
                    if n == settings.HitSounds.Sound then _defIdx = i end
                end
                _makeDropdown(panel, yOff, "Hit Sound", _hitSoundNames, _defIdx, function(i, v)
                    settings.HitSounds.Sound = v
                end) yOff = yOff + 42
            end
            _makeSlider(panel, yOff, "Hit Sound Volume", "hitsounds_volume", settings.HitSounds.Volume, 0, 10, 0.1, function(v) settings.HitSounds.Volume = v end) yOff = yOff + 38

            _makeText(panel, yOff, "━━━ Hit Effect ━━━", 24) yOff = yOff + 27
            _makeToggle(panel, yOff, "Hit Effect (highlight)", "hiteffect_enabled", settings.HitEffect.Enabled, function(v) settings.HitEffect.Enabled = v end, true) yOff = yOff + 35
            _makeSlider(panel, yOff, "Hit Effect Time", "hiteffect_time", settings.HitEffect.Time, 0.1, 2, 0.1, function(v) settings.HitEffect.Time = v end) yOff = yOff + 44
            _makeColorPicker(panel, yOff, "Hit Effect Color", settings.HitEffect.Color, function(color)
                settings.HitEffect.Color = color
            end) yOff = yOff + 44

            leftYOff = yOff
            panel = panelR
            yOff = 0

            _makeText(panel, yOff, "━━━ World Visuals ━━━", 24) yOff = yOff + 27
            _makeToggle(panel, yOff, "Fullbright", "world_fb", settings.WorldVisuals.Fullbright, function(v)
                settings.WorldVisuals.Fullbright = v
                _vis.applyWorldVisuals()
            end) yOff = yOff + 35
            _makeToggle(panel, yOff, "Disable Shadows (FPS+)", "world_noshadows", settings.WorldVisuals.NoShadows, function(v)
                settings.WorldVisuals.NoShadows = v
                _vis.applyWorldVisuals()
            end) yOff = yOff + 35
            _makeToggle(panel, yOff, "Custom Ambient", "world_amb_on", settings.WorldVisuals.AmbientEnabled, function(v)
                settings.WorldVisuals.AmbientEnabled = v
                _vis.applyWorldVisuals()
            end, true) yOff = yOff + 35
            if settings.WorldVisuals.AmbientEnabled then
                _makeColorPicker(panel, yOff, "Ambient Color", settings.WorldVisuals.AmbientColor, function(color)
                    settings.WorldVisuals.AmbientColor = color
                    _vis.applyWorldVisuals()
                end) yOff = yOff + 44
            end
            _makeSlider(panel, yOff, "Saturation", "world_sat", settings.WorldVisuals.Saturation, -1, 2, 0.05, function(v)
                settings.WorldVisuals.Saturation = v
                _vis.applyWorldVisuals()
            end) yOff = yOff + 38

        elseif tabName == "SkyBox" then
            _makeText(panel, yOff, "━━━ Fog ━━━", 24) yOff = yOff + 27
            _makeDropdown(panel, yOff, "Fog Color", { "Pink", "Purple", "Yellow", "Green", "Blue", "Orange" }, 1, function(i, n)
                local map = { Pink = Color3.fromRGB(255, 200, 220), Purple = Color3.fromRGB(200, 180, 240), Yellow = Color3.fromRGB(255, 240, 180), Green = Color3.fromRGB(180, 240, 200), Blue = Color3.fromRGB(180, 220, 255), Orange = Color3.fromRGB(255, 210, 180) }
                settings.Fog.Color = map[n] or DAHOOD_DEFAULT_FOG.FogColor
                services.Lighting.FogColor = settings.Fog.Color
                if services.Lighting:FindFirstChild("Atmosphere") then services.Lighting.Atmosphere.FogColor = settings.Fog.Color end
            end)
            yOff = yOff + 37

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
            yOff = yOff + 37

            _makeSlider(panel, yOff, "Contrast", "fog_contrast", settings.Fog.Contrast, -20, 10, 1, function(v)
                settings.Fog.Contrast = v
                _applyContrast(v)
            end)
            yOff = yOff + 37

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
            yOff = yOff + 42

            leftYOff = yOff
            panel = panelR
            yOff = 0

            _makeText(panel, yOff, "━━━ Custom Sky ━━━", 24) yOff = yOff + 27
            _makeDropdown(panel, yOff, "Sky Preset", { "Default", "Setting Sun", "Fade Blue", "Classic Blue", "Pink Dusk", "Galaxy", "Deep Space", "Da Hood Sky", "Deep Night", "Crimson", "Custom" }, table.find({ "Default", "Setting Sun", "Fade Blue", "Classic Blue", "Pink Dusk", "Galaxy", "Deep Space", "Da Hood Sky", "Deep Night", "Crimson", "Custom" }, settings.Sky.Preset) or 1, function(i, v)
                settings.Sky.Preset = v
                _applySky(v, settings.Sky.Custom)
                if _hint and _hint.Parent then
                    _hint.Text = "Sky: " .. v
                    task.delay(2, function() if _hint and _hint.Parent then _hint.Text = settings.MenuKey .. " to toggle" end end)
                end
            end) yOff = yOff + 42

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
            yOff = yOff + 37

        elseif tabName == "Misc" then
            _makeText(panel, yOff, "━━━ Movement ━━━", 24) yOff = yOff + 27
            _makeToggle(panel, yOff, "Speed Hack", "speed_enabled", settings.Speed.Enabled, function(v)
                settings.Speed.Enabled = v
                if not v then settings.Speed.Active = false
                    if LocalPlayer.Character then local h = LocalPlayer.Character:FindFirstChild("Humanoid") if h then h.WalkSpeed = 16 end end
                end
            end, true) yOff = yOff + 35
            if settings.Speed.Enabled then
            _makeSlider(panel, yOff, "Speed Value", "speed_value", settings.Speed.Value, 16, 500, 1, function(v) settings.Speed.Value = v end) yOff = yOff + 35
            _makeKeybind(panel, yOff, "Speed Keybind", settings.Speed.Bind, function(v) settings.Speed.Bind = v end) yOff = yOff + 37
            end
            _makeToggle(panel, yOff, "Jump Boost", "jump_enabled", settings.Jump.Enabled, function(v)
                settings.Jump.Enabled = v
                if not v then settings.Jump.Active = false
                    if LocalPlayer.Character then local h = LocalPlayer.Character:FindFirstChild("Humanoid") if h then h.JumpPower = 50 end end
                end
            end, true) yOff = yOff + 35
            if settings.Jump.Enabled then
            _makeSlider(panel, yOff, "Jump Value", "jump_value", settings.Jump.Value, 30, 500, 1, function(v) settings.Jump.Value = v end) yOff = yOff + 35
            _makeKeybind(panel, yOff, "Jump Keybind", settings.Jump.Bind, function(v) settings.Jump.Bind = v end) yOff = yOff + 37
            end
            _makeToggle(panel, yOff, "Spider Jump", "spider_enabled", settings.Spider.Enabled, function(v) settings.Spider.Enabled = v end, true) yOff = yOff + 35
            if settings.Spider.Enabled then
            _makeSlider(panel, yOff, "Spider Power", "spider_power", settings.Spider.Value, 30, 150, 1, function(v) settings.Spider.Value = v end) yOff = yOff + 35
            _makeKeybind(panel, yOff, "Spider Bind", settings.Spider.Bind, function(v) settings.Spider.Bind = v end) yOff = yOff + 42
            end
            _makeToggle(panel, yOff, "Fly", "fly_enabled", settings.Fly.Enabled, function(v)
                settings.Fly.Enabled = v
                if not v then settings.Fly.Active = false end
            end, true) yOff = yOff + 35
            if settings.Fly.Enabled then
            _makeSlider(panel, yOff, "Fly Speed", "fly_speed", settings.Fly.Speed, 10, 300, 1, function(v) settings.Fly.Speed = v end) yOff = yOff + 35
            _makeKeybind(panel, yOff, "Fly Keybind", settings.Fly.Bind, function(v) settings.Fly.Bind = v end) yOff = yOff + 42
            end

            leftYOff = yOff
            panel = panelR
            yOff = 0

            -- v495: Anti Stomp is hidden in HC - HC ignores the reset
            -- packets, it only works in Da Hood
            if state.GameProfile ~= "HoodCustoms" and not (state._isCopy and state._siStatic and not state._copyHas.stomp) then
            _makeText(panel, yOff, "━━━ Anti Stomp ━━━", 24) yOff = yOff + 27
            _makeToggle(panel, yOff, "Anti Stomp", "antistomp_enabled", settings.AntiStomp.Enabled, function(v)
                settings.AntiStomp.Enabled = v
            end) yOff = yOff + 35
            end

            _makeText(panel, yOff, "━━━ Extra ━━━", 24) yOff = yOff + 27
            _makeToggle(panel, yOff, "Infinite Jump", "misc_infjump", settings.Misc.InfJump, function(v) settings.Misc.InfJump = v end) yOff = yOff + 35

            _makeText(panel, yOff, "━━━ Utilities ━━━", 24) yOff = yOff + 27
            _makeToggle(panel, yOff, "Click TP (teleport to aim point)", "misc_clicktp", settings.Misc.ClickTP, function(v) settings.Misc.ClickTP = v end) yOff = yOff + 35
            _makeKeybind(panel, yOff, "Click TP Keybind", settings.Misc.ClickTPBind, function(v) settings.Misc.ClickTPBind = v end) yOff = yOff + 37
            _makeToggle(panel, yOff, "No Clip", "misc_noclip", settings.Misc.NoClip, function(v) settings.Misc.NoClip = v settings.Misc.NoClipActive = v end) yOff = yOff + 35
            _makeKeybind(panel, yOff, "No Clip Keybind", settings.Misc.NoClipBind, function(v) settings.Misc.NoClipBind = v end) yOff = yOff + 37
            -- v203: keybinds HUD (compact overlay while the menu is hidden)
            _makeToggle(panel, yOff, "Keybinds HUD", "misc_keybindshud", settings.Misc.KeybindsHUD ~= false, function(v) settings.Misc.KeybindsHUD = v end) yOff = yOff + 35

        elseif tabName == "ESP" then
            -- v458: the whole on-screen visual-aid pack lives here now -
            -- ESP (moved out of Misc) + the damage indicator system
            _makeText(panel, yOff, "━━━ ESP ━━━", 24) yOff = yOff + 27
            _makeToggle(panel, yOff, "ESP", "esp_enabled", settings.ESP.Enabled, function(v)
                settings.ESP.Enabled = v
                settings.ESP.Active = v
                if state._espSyncRender then state._espSyncRender() end
            end, true) yOff = yOff + 35
            if settings.ESP.Enabled then
            _makeToggle(panel, yOff, "ESP Boxes", "esp_box", settings.ESP.Box, function(v) settings.ESP.Box = v end) yOff = yOff + 35
            _makeToggle(panel, yOff, "ESP Names", "esp_name", settings.ESP.Name, function(v) settings.ESP.Name = v end) yOff = yOff + 35
            _makeToggle(panel, yOff, "ESP Health", "esp_health", settings.ESP.Health, function(v) settings.ESP.Health = v end) yOff = yOff + 35
            if state.GameProfile ~= "HoodCustoms" then _makeToggle(panel, yOff, "ESP Armor", "esp_armor", settings.ESP.Armor, function(v) settings.ESP.Armor = v end) yOff = yOff + 35 end
            _makeToggle(panel, yOff, "ESP Distance", "esp_distance", settings.ESP.Distance, function(v) settings.ESP.Distance = v end) yOff = yOff + 35
            _makeToggle(panel, yOff, "ESP Tracers", "esp_tracer", settings.ESP.Tracer, function(v) settings.ESP.Tracer = v end) yOff = yOff + 35
            _makeToggle(panel, yOff, "ESP Look Line", "esp_look", settings.ESP.Look, function(v) settings.ESP.Look = v end) yOff = yOff + 35
            _makeToggle(panel, yOff, "ESP Skeleton (stickman)", "esp_skeleton", settings.ESP.Skeleton, function(v) settings.ESP.Skeleton = v state.EspForceRebuild = true end) yOff = yOff + 35
            _makeToggle(panel, yOff, "ESP Head Dot", "esp_headdot", settings.ESP.HeadDot, function(v) settings.ESP.HeadDot = v end) yOff = yOff + 38
            _makeToggle(panel, yOff, "Force Frame ESP (use if nothing renders)", "esp_forceframes", settings.ESP.ForceFrames, function(v)
                settings.ESP.ForceFrames = v
                state.ESPDrawApi = nil
                state.EspForceRebuild = true
            end) yOff = yOff + 38
            _makeSlider(panel, yOff, "ESP Render Distance", "esp_rendist", settings.ESP.RenderDist, 25, 100000, 5, function(v)
                settings.ESP.RenderDist = v
            end) yOff = yOff + 42
            _makeColorPicker(panel, yOff, "ESP Color", settings.ESP.Color, function(color)
                settings.ESP.Color = color
            end) yOff = yOff + 44
            _makeColorPicker(panel, yOff, "Mod ESP Color", settings.ESP.ModColor, function(color)
                settings.ESP.ModColor = color
            end) yOff = yOff + 44
            end

            leftYOff = yOff
            panel = panelR
            yOff = 0

            _makeText(panel, yOff, "━━━ Damage Indicator ━━━", 24) yOff = yOff + 27
            _makeToggle(panel, yOff, "Damage Numbers (on enemies)", "esp_dmgnum", settings.ESP.DmgNumbers, function(v) settings.ESP.DmgNumbers = v end, true) yOff = yOff + 35
            _makeColorPicker(panel, yOff, "Damage Number Color", settings.ESP.DmgColor, function(color)
                settings.ESP.DmgColor = color
            end) yOff = yOff + 44
            _makeText(panel, yOff, "Incoming damage feed (damage taken by you):", 18) yOff = yOff + 22
            _makeToggle(panel, yOff, "Damage Indicator", "misc_damagefeed", settings.Misc.DamageFeed ~= false, function(v) settings.Misc.DamageFeed = v end) yOff = yOff + 35

        elseif tabName == "Whitelist" then
            -- v149: shrink the list panel so the action dock can sit pinned BELOW it
            -- v400: -104 instead of -156 - the dock is 84px tall pinned at -94,
            -- the old 62px extra gap ate a whole row of the player list
            panel.Size = UDim2.new(1, 0, 1, -104)
            -- v210: the gray English guide is now the page header itself -
            -- it sits at the very top, above everything else
            pcall(function()
                local pd = page:FindFirstChild("_pageDesc")
                if pd then
                    pd.Text = "LMB - select players  |  RMB - set tags  |  Spectate button below the list"
                    pd.TextSize = 11
                end
            end)
            local tagColors = {
                None = Color3.fromRGB(160, 160, 170),
                Whitelist = Color3.fromRGB(90, 220, 130),
                Priority = Color3.fromRGB(255, 200, 90),
                ["Auto Target"] = Color3.fromRGB(255, 210, 60),
            }
            local function tgtTagName(v)
                local cur = state.PlayerTags[v.UserId]
                return cur == "whitelist" and "Whitelist" or cur == "priority" and "Priority" or cur == "autotarget" and "Auto Target" or "None"
            end
            local tgtSearch = Instance.new("TextBox")
            tgtSearch.Size = UDim2.new(1, -20, 0, 40)
            tgtSearch.Position = UDim2.new(0, 10, 0, yOff)
            tgtSearch.BackgroundColor3 = _inputColor()
            tgtSearch.BackgroundTransparency = 0.4
            tgtSearch.PlaceholderText = "Search players..."
            tgtSearch.PlaceholderColor3 = themes[state.Current].Text
            tgtSearch.Text = ""
            tgtSearch.TextColor3 = themes[state.Current].Text
            tgtSearch.TextSize = 15
            tgtSearch.Font = Enum.Font.Gotham
            tgtSearch.TextXAlignment = Enum.TextXAlignment.Left
            tgtSearch.TextYAlignment = Enum.TextYAlignment.Center
            tgtSearch.ClearTextOnFocus = false
            tgtSearch.ZIndex = 5
            tgtSearch.Parent = panel
            Instance.new("UICorner", tgtSearch).CornerRadius = UDim.new(0, 6)
            do
                local _padT = Instance.new("UIPadding")
                _padT.PaddingLeft = UDim.new(0, 10)
                _padT.Parent = tgtSearch
            end
            table.insert(state.Elements, { type = "button", btn = tgtSearch })
            yOff = yOff + 48
            -- v281: the list is its own fixed-height ScrollingFrame below the search -
            -- rows can never overlap the toggles under it (the old absolute-position
            -- holder grew with the player count and slid under the panel content)
            local tgtHolder = Instance.new("ScrollingFrame")
            -- v400: the list FILLS the space between the search box and the
            -- dock (scale-based height) - the fixed 240px only showed ~1 row
            -- on short windows and the rest was unreachable without resizing
            -- the whole menu
            tgtHolder.Size = UDim2.new(1, -20, 1, -58)
            tgtHolder.Position = UDim2.new(0, 10, 0, yOff)
            tgtHolder.BackgroundTransparency = 1
            tgtHolder.BorderSizePixel = 0
            tgtHolder.ScrollBarThickness = 4
            tgtHolder.CanvasSize = UDim2.new(0, 0, 0, 0)
            tgtHolder.ZIndex = 5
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
                    row.Size = UDim2.new(1, -20, 0, 44)
                    row.Position = UDim2.new(0, 10, 0, ry)
                    row.BackgroundColor3 = _inputColor()
                    row.BackgroundTransparency = 0.4
                    row.Text = ""
                    row.AutoButtonColor = true
                    row.ZIndex = 5
                    row.Parent = tgtHolder
                    Instance.new("UICorner", row).CornerRadius = UDim.new(0, 6)
                    local av = Instance.new("ImageLabel")
                    av.Size = UDim2.new(0, 38, 0, 38)
                    av.Position = UDim2.new(0, 3, 0.5, -19)
                    av.BackgroundTransparency = 1
                    av.Image = "rbxthumb://type=AvatarHeadShot&id=" .. tostring(v.UserId) .. "&w=150&h=150"
                    av.ZIndex = 6
                    av.Parent = row
                    local nm = Instance.new("TextLabel")
                    nm.Size = UDim2.new(0.6, -36, 1, 0)
                    nm.Position = UDim2.new(0, 46, 0, 0)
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
                    -- v158: Auto Target = yellow row + demonic icon instead of a text tag
                    if tagName == "Auto Target" then
                        row.BackgroundColor3 = Color3.fromRGB(52, 44, 12)
                        local stroke = Instance.new("UIStroke")
                        stroke.Color = Color3.fromRGB(255, 210, 60)
                        stroke.Thickness = 1.5
                        stroke.ZIndex = 6
                        stroke.Parent = row
                        st.Text = ""
                        local demon = Instance.new("ImageLabel")
                        demon.Size = UDim2.new(0, 22, 0, 22)
                        demon.Position = UDim2.new(1, -30, 0.5, -11)
                        demon.BackgroundTransparency = 1
                        demon.Image = "rbxassetid://10723396107"
                        demon.ImageColor3 = Color3.fromRGB(255, 210, 60)
                        demon.ZIndex = 7
                        demon.Parent = row
                    end
                    if state._tgtSel and state._tgtSel[v.UserId] then
                        local sel = Instance.new("UIStroke")
                        sel.Color = Color3.fromRGB(120, 170, 255)
                        sel.Thickness = 1.5
                        sel.ZIndex = 7
                        sel.Parent = row
                    end
                    table.insert(state.Elements, { type = "button", btn = row })
                    row.MouseEnter:Connect(function() _playHover() end)
                    row.MouseButton1Click:Connect(function()
                        _playClick()
                        state._tgtSel = state._tgtSel or {}
                        if state._tgtSel[v.UserId] then
                            state._tgtSel[v.UserId] = nil
                        else
                            state._tgtSel[v.UserId] = true
                        end
                        tgtRebuild()
                    end)
                    row.MouseButton2Click:Connect(function()
                        _playClick()
                        -- v150: Spectate removed from the popup - it lives in the dock below the list
                        _makeModeMenu(row, tgtTagName(v), function(m)
                            if m == "Whitelist" then
                                state.PlayerTags[v.UserId] = "whitelist"
                            elseif m == "Priority" then
                                if state.PlayerTags[v.UserId] ~= "whitelist" then
                                    state.PlayerTags[v.UserId] = "priority"
                                end
                            elseif m == "Auto Target" then
                                if state.PlayerTags[v.UserId] ~= "whitelist" then
                                    state.PlayerTags[v.UserId] = "autotarget"
                                end
                            else
                                state.PlayerTags[v.UserId] = nil
                            end
                            _clearAutoTargetPlayer(v)
                            if state.PlayerTags[v.UserId] == "autotarget" then
                                state._atTagAt = state._atTagAt or {}
                                state._atTagAt[v.UserId] = os.clock()
                            end
                            tgtRebuild()
                        end, { "Priority", "Auto Target", "None", "Whitelist" })
                    end)
                    ry = ry + 50
                end
                -- v281: keep the canvas exactly as tall as the rendered rows
                tgtHolder.CanvasSize = UDim2.new(0, 0, 0, ry)
            end
            tgtRebuild()
            tgtSearch:GetPropertyChangedSignal("Text"):Connect(tgtRebuild)
            -- v415: live refresh - players joining/leaving update the list
            -- without reopening the tab
            if state._tgtListConns then
                for _, cn in ipairs(state._tgtListConns) do pcall(function() cn:Disconnect() end) end
            end
            state._tgtListConns = {
                services.Players.PlayerAdded:Connect(function() task.defer(tgtRebuild) end),
                services.Players.PlayerRemoving:Connect(function() task.defer(tgtRebuild) end),
            }
            yOff = yOff + 240 + 10
            -- v146: small action dock at the list boundary - Spectate / Stop / Auto Target
            do
                -- v149: dock is fully separate - pinned under the list panel, same color as list rows
                local dock = Instance.new("Frame")
                -- v288: 2-row dock - AT toggles live right here next to Auto Target
                dock.Size = UDim2.new(1, 0, 0, 84)
                dock.Position = UDim2.new(0, 0, 1, -94)
                dock.BackgroundColor3 = _inputColor()
                dock.BackgroundTransparency = 0.4
                dock.BorderSizePixel = 0
                dock.ZIndex = 4
                dock.Parent = page
                Instance.new("UICorner", dock).CornerRadius = UDim.new(0, 8)
                local function dockBtn(x, w, txt, cb)
                    local b = Instance.new("TextButton")
                    b.Size = UDim2.new(0, w, 0, 32)
                    b.Position = UDim2.new(0, x, 0, 6)
                    b.BackgroundColor3 = Color3.fromRGB(40, 40, 50)
                    b.Text = txt
                    b.TextColor3 = Color3.fromRGB(235, 235, 245)
                    b.TextSize = 12
                    b.Font = Enum.Font.GothamBold
                    b.ZIndex = 5
                    b.Parent = dock
                    Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
                    b.MouseButton1Click:Connect(function()
                        _playClick()
                        cb()
                        -- v288: keep the AT toggle dock buttons' texts in sync
                        if state._atDockBtns then
                            for _, e in ipairs(state._atDockBtns) do
                                if e.btn.Parent and e.getTxt then e.btn.Text = e.getTxt() end
                            end
                        end
                    end)
                    return b
                end
                local function selList()
                    local out = {}
                    for _, pl in ipairs(services.Players:GetPlayers()) do
                        if state._tgtSel and state._tgtSel[pl.UserId] then out[#out + 1] = pl end
                    end
                    return out
                end
                -- v151: Spectate stops on a second press, the Stop button is gone
                local spb = dockBtn(6, 84, "Spectate", function()
                    if _spectate.player then
                        _spectateStop()
                    else
                        local sel = selList()
                        if #sel > 0 then
                            _spectateStart(sel[1])
                        end
                    end
                end)
                -- v209: text is kept in sync by _spectateStart/_spectateStop
                state._spectateBtn = spb
                -- v288: fresh button list on every dock rebuild
                state._atDockBtns = {}

                local atb = dockBtn(96, 160, "Auto Target", function()
                    settings.AutoTarget.Enabled = not settings.AutoTarget.Enabled
                    if settings.AutoTarget.Enabled then
                        for _, pl in ipairs(selList()) do
                            -- v423: whitelist / priority tags are protected - re-arming
                            -- Auto Target can never overwrite them with "autotarget"
                            local _curTag = _tagOf(pl)
                            if _curTag ~= "whitelist" and _curTag ~= "priority" then
                                state.PlayerTags[pl.UserId] = "autotarget"
                                state._atTagAt = state._atTagAt or {}
                                state._atTagAt[pl.UserId] = os.clock()
                            end
                        end
                    else
                        -- v153: OFF = stop everything immediately, no jumping to another player
                        _strafeTarget = nil
                        state._atActivePlr = nil
                        state._atCamPlr = nil
                        state._hcAutoTarget = nil
                        state._triggerPart = nil
                        state._triggerScanAt = 0
                        state._atStomp = false
                        state._atAimOn = false
                        -- v277: clear retaliation marks, the orbit hold too
                        state._atRetaliate = nil
                        state._atHoldFor = nil
                        state._atHoldUntil = nil
                        state._atLastFinished = nil
                        state._atDead = nil
                        state._atDowned = nil
                        state._atSwitchPending = nil
                    end
                    tgtRebuild()
                end)
                -- v288: AT toggles as compact dock buttons (were buried under the list)
                local function atBtn(x, w, getTxt, cb)
                    local b = dockBtn(x, w, getTxt(), cb)
                    -- v290: row 2 sits below row 1 (dockBtn pins y=6)
                    b.Position = UDim2.new(0, x, 0, 46)
                    b.TextSize = 11
                    table.insert(state._atDockBtns, { btn = b, getTxt = getTxt })
                    return b
                end
                atBtn(6, 126, function()
                    return "Kill Shooters: " .. (settings.AutoTarget.Retaliate ~= false and "ON" or "OFF")
                end, function()
                    settings.AutoTarget.Retaliate = not (settings.AutoTarget.Retaliate ~= false)
                end)
                atBtn(138, 126, function()
                    return "Wait Respawn: " .. (settings.AutoTarget.VoidHold ~= false and "ON" or "OFF")
                end, function()
                    settings.AutoTarget.VoidHold = not (settings.AutoTarget.VoidHold ~= false)
                end)
                -- v288: gun picker - click cycles only detected guns
                local _gunList = {}
                local function _gunListRebuild()
                    _gunList = {}
                    local _seenG = {}
                    local _bpG = LocalPlayer:FindFirstChildOfClass("Backpack")
                    local _chG = LocalPlayer.Character
                    local function _addGun(t)
                        if t:IsA("Tool") and not _seenG[t.Name] and state._isGunTool(t) then
                            _seenG[t.Name] = true
                            _gunList[#_gunList + 1] = t.Name
                        end
                    end
                    if _bpG then for _, t in ipairs(_bpG:GetChildren()) do _addGun(t) end end
                    if _chG then for _, t in ipairs(_chG:GetChildren()) do _addGun(t) end end
                end
                _gunListRebuild()
                atBtn(270, 126, function()
                    return "Gun: " .. (settings.AutoTarget.Gun ~= "" and settings.AutoTarget.Gun or "Select")
                end, function()
                    _gunListRebuild()
                    if #_gunList == 0 then
                        settings.AutoTarget.Gun = ""
                        return
                    end
                    if settings.AutoTarget.Gun == "" or not table.find(_gunList, settings.AutoTarget.Gun) then
                        settings.AutoTarget.Gun = _gunList[1]
                        return
                    end
                    local cur = table.find(_gunList, settings.AutoTarget.Gun) or 0
                    settings.AutoTarget.Gun = _gunList[(cur % #_gunList) + 1]
                end)
                -- v400: auto reload during Auto Target - toggleable
                atBtn(402, 126, function()
                    return "Auto Reload: " .. (settings.AutoTarget.AutoReload ~= false and "ON" or "OFF")
                end, function()
                    settings.AutoTarget.AutoReload = not (settings.AutoTarget.AutoReload ~= false)
                end)
            end
        elseif tabName == "Animations" then
            -- v400: CySense-style dance tab - preset emote animations plus
            -- custom ones added BY ID. Each animation plays on the own
            -- Animator (client-simulated, replicates with the character), and
            -- custom dances live in their OWN folder (Vavilon.Dances), one
            -- <name>.json file per dance holding the animation id.
            local _anDir = "Vavilon.Dances"
            local _anStatus = nil
            local function _anStop()
                local tr = state._animTrack
                state._animTrack = nil
                state._animId = nil
                if tr then pcall(function() tr:Stop(0.1) end) end
            end
            -- v473: local asset bypass - downloads the animation file and
            -- loads it as a locally-owned asset, so ids the account does not
            -- own still play (the trick cysense uses)
            local function _anBypass(aid, an)
                local gca = getcustomasset or getsynasset
                if not (gca and writefile and isfile) then
                    -- v486: silent nil left the user blind - say WHY it can't work
                    if not state._anBypNoApi then
                        state._anBypNoApi = true
                        local _msg = "no getcustomasset/writefile on this executor - custom ids cannot be bypassed"
                        if _anStatus then _anStatus.Text = _msg end
                        VAVILON_LOG("[Vavilon] dance: " .. _msg)
                    end
                    return nil
                end
                -- v486: one-line-per-step F9 trace, once per id per session
                local function _bLog(t, once)
                    if once then
                        state._anBypLog = state._anBypLog or {}
                        if state._anBypLog[tostring(aid) .. "|" .. t] then return end
                        state._anBypLog[tostring(aid) .. "|" .. t] = true
                    end
                    if _anStatus then _anStatus.Text = t end
                    VAVILON_LOG("[Vavilon] dance: " .. t)
                end
                local dir = "vavilon_anims"
                if isfolder and not isfolder(dir) then pcall(makefolder, dir) end
                if not isfolder(dir) then return nil end
                local path = dir .. "/" .. tostring(aid) .. ".anim"
                if not isfile(path) then
                    local okD, content = pcall(function() return game:HttpGet("https://assetdelivery.roblox.com/v1/asset/?id=" .. tostring(aid)) end)
                    if not (okD and type(content) == "string" and #content >= 24) then
                        -- v486: request fallback also tries syn.request / http_request
                        local _req = (type(request) == "function" and request)
                            or (type(syn) == "table" and type(syn.request) == "function" and syn.request)
                            or (type(http) == "table" and type(http.request) == "function" and http.request)
                            or (type(http_request) == "function" and http_request)
                        if _req then
                            pcall(function()
                                local r = _req({ Url = "https://assetdelivery.roblox.com/v1/asset/?id=" .. tostring(aid), Method = "GET" })
                                if r and type(r.Body) == "string" then okD = true content = r.Body end
                            end)
                        end
                    end
                    if not (okD and type(content) == "string" and #content >= 24) then
                        _bLog("id " .. tostring(aid) .. ": asset download BLOCKED by the executor", true)
                        return nil
                    end
                    if not (content:find("Animation", 1, true) or content:find("KeyframeSequence", 1, true)) then
                        _bLog("id " .. tostring(aid) .. " is not an animation (UGC emote / model) - cannot play", true)
                        return nil
                    end
                    pcall(writefile, path, content)
                    if not isfile(path) then
                        _bLog("id " .. tostring(aid) .. ": writefile failed", true)
                        return nil
                    end
                end
                local okR2, content2 = pcall(readfile, path)
                if okR2 and type(content2) == "string" and not (content2:find("Animation", 1, true) or content2:find("KeyframeSequence", 1, true)) then
                    pcall(delfile, path)
                    _bLog("id " .. tostring(aid) .. " is not an animation (UGC emote / model) - cannot play", true)
                    return nil
                end
                local okC, cid = pcall(gca, path)
                if not okC or type(cid) ~= "string" or cid == "" then
                    _bLog("id " .. tostring(aid) .. ": getcustomasset FAILED - local bypass unavailable", true)
                    return nil
                end
                -- v483: patch the inner AnimationId so the engine follows the
                -- local file instead of the blocked rbxassetid (synapse docs
                -- trick) - without this the unowned id silently never plays
                pcall(function()
                    if content2 and content2:find(tostring(aid), 1, true) then
                        local patched = content2:gsub(tostring(aid), function() return cid end, 1)
                        pcall(writefile, path, patched)
                    end
                end)
                local okC2, cid2 = pcall(gca, path)
                if okC2 and type(cid2) == "string" and cid2 ~= "" then cid = cid2 end
                local a = Instance.new("Animation")
                a.AnimationId = cid
                local okL, tr = pcall(function() return an:LoadAnimation(a) end)
                if okL and tr then return tr end
                _bLog("id " .. tostring(aid) .. ": LoadAnimation of the local file FAILED - " .. tostring(tr), true)
                return nil
            end
            local function _anPlay(aid)
                _anStop()
                local function _anStat(t)
                    if _anStatus then _anStatus.Text = t end
                    -- v418: always printed - dance reports need the F9 line
                    VAVILON_LOG("[Vavilon] dance: " .. t)
                end
                local ok, err = pcall(function()
                    local ch = LocalPlayer.Character
                    local hum = ch and ch:FindFirstChildOfClass("Humanoid")
                    local an = hum and hum:FindFirstChildOfClass("Animator")
                    if not an and hum then an = Instance.new("Animator") an.Parent = hum end
                    if not an then error("no character / Animator") end
                    local rig = hum.RigType == Enum.HumanoidRigType.R15 and "R15" or "R6"
                    local a = Instance.new("Animation")
                    a.AnimationId = "rbxassetid://" .. tostring(aid)
                    local tr
                    -- v483: user-added custom ids are never owned by the
                    -- account, so the local-asset bypass runs FIRST for them
                    -- (no 12s wait); preset dances keep the normal path
                    state._anCustomIds = state._anCustomIds or {}
                    if state._anCustomIds[tostring(aid)] then
                        tr = _anBypass(aid, an)
                    end
                    if not tr then
                        local _okL, _trL = pcall(function() return an:LoadAnimation(a) end)
                        if _okL and _trL then
                            tr = _trL
                        else
                            tr = _anBypass(aid, an)
                            if not tr then error("LoadAnimation failed and no bypass available: " .. tostring(_trL)) end
                        end
                    end
                    tr.Looped = true
                    tr.Priority = Enum.AnimationPriority.Action
                    local _spD = (settings.Animations and settings.Animations.Speed) or 1
                    -- v413: speed as the Play() argument itself - the most
                    -- reliable path; AdjustSpeed is silently ignored on some
                    -- executors
                    tr:Play(0.1, 1, _spD)
                    -- v406: speed AFTER Play - v405 set it before and the
                    -- assignment itself errored on some executors (PlaybackSpeed
                    -- not a valid member), the pcall died before Play ever ran
                    -- and NO dance played; own pcall + one retry in the check
                    -- v410/v413: AdjustSpeed as the backup for the slider -
                    -- the PlaybackSpeed property write went through pcall
                    -- without erroring but had no effect
                    local _spOkD = pcall(function() tr:AdjustSpeed(_spD) end)
                    if not _spOkD then _spOkD = pcall(function() tr.PlaybackSpeed = _spD end) end                    state._animTrack = tr
                    state._animId = aid
                    _anStat("Playing id " .. tostring(aid) .. " (rig " .. rig .. ")")
                    task.delay(0.8, function()
                        if state._animTrack ~= tr then return end
                        if not _spOkD and _spD ~= 1 then
                            pcall(function() tr:AdjustSpeed(_spD) end)
                            pcall(function() tr.PlaybackSpeed = _spD end)
                        end
                        if not tr.IsPlaying then
                            local _okR2 = pcall(function()
                                local tr2 = an:LoadAnimation(a)
                                tr2.Looped = true
                                tr2.Priority = Enum.AnimationPriority.Action
                                tr2:Play(0.1, 1, _spD)
                                if state._animTrack == tr then state._animTrack = tr2 end
                                task.delay(0.8, function()
                                    if state._animTrack ~= tr2 then return end
                                    if not tr2.IsPlaying then
                                        _anStat("Loaded but NOT playing (rig " .. rig .. ") - animation does not match the rig")
                                    end
                                end)
                            end)
                            if not _okR2 then
                                _anStat("Loaded but NOT playing (rig " .. rig .. ") - animation does not match the rig")
                            end
                        elseif (tr.Length or 0) == 0 then
                            -- v447: UGC emotes and big new-format assets load
                            -- SLOWLY - Length stays 0 for seconds while the
                            -- keyframes download, and cysense just plays and
                            -- waits. v426 gave up at 0.8s and killed the id:
                            -- v457: the window is wider now - poll for 12s,
                            -- then retry with a FRESH Animation instance up to
                            -- 5 times (each retry re-triggers the asset
                            -- download), and only mark the id dead when every
                            -- retry stays silent
                            local _anPoll = 0
                            local function _anWait()
                                if state._animTrack ~= tr then return end
                                if (tr.Length or 0) > 0 then
                                    _anStat("Playing id " .. tostring(aid) .. " - loaded (Length=" .. string.format("%.1f", tr.Length) .. ")")
                                    return
                                end
                                _anPoll = _anPoll + 1
                                if _anPoll < 24 then task.delay(0.5, _anWait) return end
                                local trB = _anBypass(aid, an)
                                if trB then
                                    trB.Looped = true
                                    trB.Priority = Enum.AnimationPriority.Action
                                    trB:Play(0.1, 1, _spD)
                                    if state._animTrack == tr then state._animTrack = trB end
                                    _anStat("Playing id " .. tostring(aid) .. " - local asset bypass (getcustomasset)")
                                    task.delay(1, function()
                                        if state._animTrack == trB and not trB.IsPlaying then
                                            _anStat("Bypass loaded but NOT playing (rig " .. rig .. ") - animation does not match the rig")
                                        end
                                    end)
                                    return
                                end
                                local _anTry = 0
                                local function _anRetry()
                                    if state._animTrack ~= tr then return end
                                    _anTry = _anTry + 1
                                    if _anTry > 5 then
                                        state._anDeadIds[tostring(aid)] = true
                                        _anStat("NOT PLAYABLE (rig " .. rig .. "): still silent after 12s + 5 retries - your account does not own this animation. Removed from the list this session")
                                        pcall(function() if _anHolder.Parent then _anRebuild() end end)
                                        return
                                    end
                                    _anStat("retry " .. _anTry .. "/5: reloading id " .. tostring(aid) .. " - asset may still be downloading")
                                    local _okR3 = pcall(function()
                                        local a3 = Instance.new("Animation")
                                        a3.AnimationId = "rbxassetid://" .. tostring(aid)
                                        local tr3 = an:LoadAnimation(a3)
                                        tr3.Looped = true
                                        tr3.Priority = Enum.AnimationPriority.Action
                                        tr3:Play(0.1, 1, _spD)
                                        if state._animTrack == tr then state._animTrack = tr3 end
                                    end)
                                    if not _okR3 then
                                        task.delay(1.5, _anRetry)
                                        return
                                    end
                                    task.delay(2, function()
                                        local cur = state._animTrack
                                        if cur ~= tr3 then return end
                                        if (tr3.Length or 0) > 0 then
                                            _anStat("Playing id " .. tostring(aid) .. " - retry " .. _anTry .. " worked, animation is live")
                                        else
                                            _anRetry()
                                        end
                                    end)
                                end
                                task.delay(0.5, _anRetry)
                            end
                            task.delay(0.5, _anWait)
                        end
                    end)
                end)
                if not ok then _anStat("Load FAILED: " .. tostring(err)) end
            end
            -- v457: system/junk names that must never appear in the dance
            -- list (idle, idlealt, default, EmptyDefaultMood...) no matter
            -- which source they leak from - catalog, saved files, fallback
            local _anNameJunk = { ["idle"] = true, ["idle1"] = true, ["idle2"] = true, ["idlealt"] = true, ["idlealt1"] = true, ["idlealt2"] = true, ["default"] = true, ["emptydefaultmood"] = true, ["mood"] = true, ["none"] = true, ["toolnone"] = true, ["dances"] = true, ["emote"] = true, ["animation"] = true, ["animation1"] = true, ["animation2"] = true }
            -- v463: exact names were not enough - "IdleAlt2", "DEFAULT", junk
            -- with different casing slipped through. Single-word names that
            -- START with a system word are junk too ("Default Dance" with a
            -- space still passes)
            local _anIsJunkName = function(nm)
                local n = string.lower(tostring(nm))
                if _anNameJunk[n] then return true end
                if string.find(n, " ", 1, true) then return false end
                return n:match("^idle") ~= nil or n:match("^default") ~= nil or n:match("^mood") ~= nil
                    or n:match("^none") ~= nil or n:match("^toolnone") ~= nil or n:match("^emote") ~= nil
                    or n:match("^animation") ~= nil or n:match("^dances") ~= nil
                    -- v486: Locomotion_Rthro_idle / Locomotion_Rthro_altidle
                    -- (system walk-idle rigs) leaked from the catalog/pack
                    or n:match("^locomotion") ~= nil
            end
            -- v458: warm the animation cache in the background so the
            -- FIRST click plays instantly - no waiting for the asset download
            local function _anPreload(list)
                task.spawn(function()
                    local okCP, CP = pcall(function() return game:GetService("ContentProvider") end)
                    if not okCP or type(CP) ~= "table" and type(CP) ~= "userdata" then return end
                    local uris, seen = {}, {}
                    for _, d in ipairs(list or {}) do
                        local aid = tostring(d[2] or ""):match("%d+")
                        if aid and not seen[aid] and #uris < 120 then
                            seen[aid] = true
                            uris[#uris + 1] = "rbxassetid://" .. aid
                        end
                    end
                    if #uris > 0 then pcall(function() CP:PreloadAsync(uris) end) end
                end)
            end
            local function _anSaved()
                local out = {}
                local _seenN = {}
                state._anCustomIds = {}
                -- v431: saved dances are GAME-SCOPED - the root folder is
                -- universal, the per-game subfolder is only read while you are
                -- in that game (Vavilon.Dances/HoodCustoms in HC,
                -- Vavilon.Dances/DaHood in DH), so packs never mix
                local _gkey = state.GameProfile or "Universal"
                local dirs = { _anDir, _anDir .. "/" .. _gkey }
                for _, dir in ipairs(dirs) do
                    if listfiles and isfolder and isfolder(dir) then
                        local okF, files = pcall(listfiles, dir)
                        if okF and files then
                            for _, f in ipairs(files) do
                                local nm = tostring(f):match("([^/\\]+)%.json$") or tostring(f):match("([^/\\]+)$")
                                local okR, raw = pcall(readfile, f)
                                local aid = okR and tostring(raw):match("%d+") or nil
                                -- v457: junk names are skipped at load time
                                if nm and aid and not _anIsJunkName(nm) and not _seenN[nm] then
                                    _seenN[nm] = true
                                    out[#out + 1] = { nm, aid }
                                    state._anCustomIds[tostring(aid)] = true
                                end
                            end
                        end
                    end
                end
                return out
            end
            _makeText(panel, yOff, "━━━ Dance ━━━", 24) yOff = yOff + 27
            do
                local lbl = Instance.new("TextLabel")
                lbl.Size = UDim2.new(1, -20, 0, 32)
                lbl.Position = UDim2.new(0, 10, 0, yOff)
                lbl.BackgroundTransparency = 1
                lbl.Text = ""
                lbl.TextColor3 = themes[state.Current].Accent
                lbl.TextSize = 12
                lbl.Font = Enum.Font.Gotham
                lbl.TextWrapped = true
                lbl.TextXAlignment = Enum.TextXAlignment.Left
                lbl.ZIndex = 5
                lbl.Parent = panel
                table.insert(state.Elements, { type = "text", label = lbl })
                _anStatus = lbl
            end
            yOff = yOff + 36
            -- v451: cysense layout - ONE Play checkbox, no Play button: with
            -- Play ON a click on any dance in the list plays / switches it
            -- instantly, unchecking stops the dance. Stop stays as a button
            _makeToggle(panel, yOff, "Play", "anims_instant", (settings.Animations and settings.Animations.InstantPlay) or false, function(v)
                settings.Animations = settings.Animations or {}
                settings.Animations.InstantPlay = v
                if not v then _anStop() end
            end) yOff = yOff + 35
            do
                local sbt = Instance.new("TextButton")
                sbt.Size = UDim2.new(1, -20, 0, 32)
                sbt.Position = UDim2.new(0, 10, 0, yOff)
                sbt.BackgroundColor3 = _inputColor()
                sbt.BackgroundTransparency = 0.35
                sbt.Text = "Stop"
                sbt.TextColor3 = themes[state.Current].Text
                sbt.Font = Enum.Font.GothamBold
                sbt.TextSize = 13
                sbt.Parent = panel
                Instance.new("UICorner", sbt).CornerRadius = UDim.new(0, 8)
                table.insert(state.Elements, { type = "button", btn = sbt })
                sbt.MouseButton1Click:Connect(function()
                    _playClick()
                    _anStop()
                end)
            end
            yOff = yOff + 36
            -- v405: Dance Speed - 0.25 slows the dance 4x, 2 speeds it up
            _makeSlider(panel, yOff, "Dance Speed", "anims_speed", (settings.Animations and settings.Animations.Speed) or 1, 0.25, 2, 0.05, function(v)
                settings.Animations = settings.Animations or {}
                settings.Animations.Speed = v
                if state._animTrack then
                    pcall(function() state._animTrack:AdjustSpeed(v) end)
                    pcall(function() state._animTrack.PlaybackSpeed = v end)
                end            end) yOff = yOff + 38
            _makeText(panel, yOff, "━━━ Dances ━━━", 24) yOff = yOff + 27
            -- v410: search box + fixed-height scrollable list - the old
            -- absolute rows grew the page by 40px per dance
            local _anSearch = Instance.new("TextBox")
            _anSearch.Size = UDim2.new(1, -20, 0, 32)
            _anSearch.Position = UDim2.new(0, 10, 0, yOff)
            _anSearch.BackgroundColor3 = _inputColor()
            _anSearch.BackgroundTransparency = 0.4
            _anSearch.PlaceholderText = "Search dances..."
            _anSearch.PlaceholderColor3 = themes[state.Current].Text
            _anSearch.Text = ""
            _anSearch.TextColor3 = themes[state.Current].Text
            _anSearch.TextSize = 13
            _anSearch.Font = Enum.Font.Gotham
            _anSearch.TextXAlignment = Enum.TextXAlignment.Left
            _anSearch.TextYAlignment = Enum.TextYAlignment.Center
            _anSearch.ClearTextOnFocus = false
            _anSearch.ZIndex = 5
            _anSearch.Parent = panel
            Instance.new("UICorner", _anSearch).CornerRadius = UDim.new(0, 6)
            do
                local _padA = Instance.new("UIPadding")
                _padA.PaddingLeft = UDim.new(0, 10)
                _padA.Parent = _anSearch
            end
            table.insert(state.Elements, { type = "button", btn = _anSearch })
            yOff = yOff + 37
            local _anHolder = Instance.new("ScrollingFrame")
            _anHolder.Size = UDim2.new(1, -20, 0, 260)
            _anHolder.Position = UDim2.new(0, 10, 0, yOff)
            _anHolder.BackgroundColor3 = themes["Dark"].Content
            _anHolder.BackgroundTransparency = 0.5
            _anHolder.BorderSizePixel = 0
            _anHolder.ScrollBarThickness = 4
            _anHolder.ScrollBarImageColor3 = themes["Dark"].Accent
            _anHolder.CanvasSize = UDim2.new(0, 0, 0, 0)
            _anHolder.ScrollingDirection = Enum.ScrollingDirection.Y
            _anHolder.ZIndex = 5
            _anHolder.Parent = panel
            Instance.new("UICorner", _anHolder).CornerRadius = UDim.new(0, 8)
            yOff = yOff + 268
            -- v410: names+ids come straight from the Roblox catalog at
            -- runtime (Keyword=dance/emote search) - real names, real ids.
            -- The old hardcoded list mixed R6-only assets and stale ids; the
            -- five default /e emotes are gone by request. The fallback trio
            -- below only shows if the catalog request fails.
            -- v420: fallback is the classic DA HOOD ANIMATION PACK set - the
            -- same emotes every script (cysense etc.) ships. NO default /e
            -- emotes (wave/point/cheer/laugh/salute/tilt/applaud AND
            -- dance1/dance2 - those are just /e dance and /e dance2).
            -- v426: the fallback is now ONLY Roblox-owned animations - they are
            -- the only ids Roblox delivers in EVERY game (the v420 Da Hood pack
            -- ids are place-locked to Da Hood and die with "Failed to load
            -- animation" in Hood Customs; ids from Rolimon's item pages are
            -- not owned by the account at all). Own catalog emotes load on top
            -- when the executor lets catalog requests through.
            -- v427: in Da Hood the DH pack animations belong to the PLACE
            -- OWNER, so they load for ANY account inside Da Hood (that is why
            -- Cysense dances work on zero accounts) - they are added back, but
            -- ONLY when we are actually in Da Hood; Hood Customs gets its own
            -- place-owned animations via the game scan below
            -- v432: the fallback is now ONLY the DEFAULT Roblox emote pack -
            -- these 7 ids are granted to EVERY account and are the only
            -- Roblox-made animations that load without catalog ownership.
            -- Marketplace emotes, even Roblox-made ones (Monkey, Floss Dance,
            -- Celebrate, the whole paid catalog), fail with "not owned" on
            -- accounts that never claimed them - confirmed in F9 logs. The
            -- cool dances come from the game scan below: place-owned
            -- animations load for anyone inside that game (the Cysense
            -- mechanic), plus your own saved / catalog-owned emotes
            -- v454: the 7 Roblox base emotes (Wave/Point/Cheer/Laugh/Dance
            -- 1-3) are REMOVED from the list - they are the /e command emotes
            -- everyone already has; the fallback now holds only the Cysense
            -- pack
            local _anFallback = {}
            -- v451: the Cysense pack shows in EVERY game (was Da Hood only)
            do
                -- v449: the DH place-owned pack (Lean/Lay/Dance1/Griddy...)
                -- is GONE from the list - with the add-by-ID box the user
                -- adds exactly the dances they want, the auto list stays clean
                -- v446: Cysense pack - the 25 dance ids SNIFFED off the running
                -- cysense script in Da Hood (sniffer v444). They are played
                -- through the same Animator and replicate to other players;
                -- names are in click order - rename favorites freely
                local _cyPack = {
                    { "Cysense 1", 10921258489 },
                    { "Cysense 2", 10921259953 },
                    { "Cysense 3", 127750948928504 },
                    { "Cysense 4", 15609995579 },
                    { "Cysense 5", 129470135909814 },
                    { "Cysense 6", 14618196485 },
                    { "Cysense 7", 10370362157 },
                    { "Cysense 8", 10713983178 },
                    { "Cysense 9", 114872820353992 },
                    { "Cysense 10", 139771007418981 },
                    { "Cysense 11", 122884053950359 },
                    { "Cysense 12", 82293338535013 },
                    { "Cysense 13", 101944868952743 },
                    { "Cysense 14", 128160283445749 },
                    { "Cysense 15", 77840765435893 },
                    { "Cysense 16", 122933004953259 },
                    { "Cysense 17", 86357978981014 },
                    { "Cysense 18", 79757971761739 },
                    { "Cysense 19", 109873544976020 },
                    { "Cysense 20", 78927657777256 },
                    { "Cysense 21", 73130892183726 },
                    { "Cysense 22", 121966805049108 },
                    { "Cysense 23", 10714340543 },
                    { "Cysense 24", 139658061151500 },
                    { "Cysense 25", 85916053135662 },
                }
                for _, d in ipairs(_cyPack) do table.insert(_anFallback, d) end
            end
            state._anDeadIds = state._anDeadIds or {}
            local _anList = state._anCatalogCache or {}
            local _anHasCatalog = state._anCatalogCache ~= nil and #state._anCatalogCache > 0
            local _initialSeen = {}
            for _, d in ipairs(_anList) do _initialSeen[tostring(d[2])] = true end
            for _, d in ipairs(_anFallback) do
                local _key = tostring(d[2])
                if not _initialSeen[_key] then
                    _initialSeen[_key] = true
                    table.insert(_anList, d)
                end
            end
            for _, d in ipairs(_anSaved()) do
                local _key = tostring(d[2])
                if not _initialSeen[_key] then
                    _initialSeen[_key] = true
                    table.insert(_anList, d)
                end
            end
            local _anRows = {}
            local function _anSyncSel()
                for _, r in ipairs(_anRows) do
                    pcall(function()
                        r.btn.Text = (state._animSelId == r.aid and "●  " or "▶  ") .. r.name
                    end)
                end
            end
            local _anRebuild
            _anRebuild = function()
                for _, ch in ipairs(_anHolder:GetChildren()) do
                    if ch:IsA("TextButton") or ch:IsA("TextLabel") then ch:Destroy() end
                end
                _anRows = {}
                local filter = string.lower(_anSearch.Text or "")
                local ry = 0
                for _, d in ipairs(_anList or {}) do
                    -- v426: ids that failed to load this session are hidden -
                    -- the list only shows dances that actually play here
                    -- v431: game-tagged dances (found by the game scan) show
                    -- ONLY in the game they belong to
                    if not state._anDeadIds[tostring(d[2])] and not _anIsJunkName(d[1]) and (d[3] == nil or d[3] == (state.GameProfile or "Universal")) then
                    if filter == "" or string.find(string.lower(d[1]), filter, 1, true) then
                        local rb = Instance.new("TextButton")
                        rb.Size = UDim2.new(1, -12, 0, 30)
                        rb.Position = UDim2.new(0, 6, 0, ry)
                        rb.BackgroundColor3 = _inputColor()
                        rb.BackgroundTransparency = 0.35
                        rb.Text = "▶  " .. d[1]
                        rb.TextColor3 = themes[state.Current].Text
                        rb.Font = Enum.Font.GothamBold
                        rb.TextSize = 13
                        rb.TextXAlignment = Enum.TextXAlignment.Left
                        rb.ZIndex = 6
                        rb.Parent = _anHolder
                        Instance.new("UICorner", rb).CornerRadius = UDim.new(0, 8)
                        -- v457: cysense-style hover glow on dance rows too
                        do
                            local _rst = Instance.new("UIStroke")
                            _rst.Color = themes[state.Current].Accent
                            _rst.Thickness = 1
                            _rst.Transparency = 1
                            _rst.Parent = rb
                            rb.MouseEnter:Connect(function()
                                pcall(function()
                                    services.TweenService:Create(rb, TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 0.15 }):Play()
                                    services.TweenService:Create(_rst, TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Transparency = 0.25 }):Play()
                                end)
                            end)
                            rb.MouseLeave:Connect(function()
                                pcall(function()
                                    services.TweenService:Create(rb, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 0.35 }):Play()
                                    services.TweenService:Create(_rst, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Transparency = 1 }):Play()
                                end)
                            end)
                        end
                        rb.MouseButton1Click:Connect(function()
                            _playClick()
                            -- v452: Delete mode - a click removes the entry
                            -- (saved file deleted in BOTH folders, hardcoded
                            -- pack entries hidden for this session)
                            if state._anDelMode then
                                local _gdir = _anDir .. "/" .. (state.GameProfile or "Universal")
                                if delfile then
                                    pcall(delfile, _gdir .. "/" .. d[1] .. ".json")
                                    pcall(delfile, _anDir .. "/" .. d[1] .. ".json")
                                end
                                state._anDeadIds[tostring(d[2])] = true
                                if _anStatus then _anStatus.Text = "Deleted from the list: " .. d[1] end
                                pcall(function() if _anHolder.Parent then _anRebuild() end end)
                                return
                            end
                            state._animSelId = d[2]
                            state._animSelName = d[1]
                            _anSyncSel()
                            -- v450: instant play - the checkbox turns list
                            -- clicks into cysense-style dance switching
                            if settings.Animations and settings.Animations.InstantPlay then
                                _anPlay(d[2])
                                if _anStatus then _anStatus.Text = "Playing: " .. d[1] .. " (instant mode - click another to switch)" end
                            else
                                if _anStatus then _anStatus.Text = "Selected: " .. d[1] .. " - press Play" end
                            end
                        end)
                        _anRows[#_anRows + 1] = { aid = d[2], name = d[1], btn = rb }
                        ry = ry + 33
                    end
                    end
                end
                if #_anRows == 0 then
                    local empty = Instance.new("TextLabel")
                    empty.Size = UDim2.new(1, -12, 0, 26)
                    empty.Position = UDim2.new(0, 6, 0, ry)
                    empty.BackgroundTransparency = 1
                    empty.Text = (_anList and #_anList == 0) and "Catalog failed to load - save your own ID below." or "No dances match the search."
                    empty.TextColor3 = themes[state.Current].Text
                    empty.TextSize = 12
                    empty.Font = Enum.Font.Gotham
                    empty.TextXAlignment = Enum.TextXAlignment.Left
                    empty.ZIndex = 6
                    empty.Parent = _anHolder
                    ry = ry + 30
                end
                _anHolder.CanvasSize = UDim2.new(0, 0, 0, ry)
            end
            _anSearch:GetPropertyChangedSignal("Text"):Connect(_anRebuild)
            _anRebuild()
            -- v449: real names for the Cysense pack - the sniffer only saw
            -- the Animation instance name ("Animation", "Animation1"...), so
            -- the entries were numbered. MarketplaceService runs INSIDE the
            -- client (no HTTP, executor cannot block it) and returns the real
            -- asset name for every id; the list rebuilds as names arrive
            task.spawn(function()
                local okMS, ms = pcall(function() return game:GetService("MarketplaceService") end)
                if not okMS or not ms then return end
                for _, d in ipairs(_anFallback) do
                    local aid = tostring(d[2])
                    if tostring(d[1]):match("^Cysense %d+$") and not state._anDeadIds[aid] then
                        local okI, info = pcall(function() return ms:GetProductInfo(d[2]) end)
                        if okI and type(info) == "table" and type(info.Name) == "string" and info.Name ~= "" then
                            d[1] = info.Name
                        end
                        task.wait(0.1)
                    end
                end
                pcall(function() if _anHolder.Parent then _anRebuild() end end)
                if _anStatus then _anStatus.Text = "Cysense dances renamed to real asset names" end
            end)
            -- v420: scroll lock - scrolling the dance list also scrolled the
            -- whole menu page (wheel chained from the inner frame to the
            -- outer one). While the cursor is over the dance list the page
            -- scroller is disabled, so ONLY the list scrolls; leaving the
            -- list restores the page scroll.
            do
                local _anPageScroll
                do
                    local p = _anHolder.Parent
                    while p and not p:IsA("ScrollingFrame") do p = p.Parent end
                    _anPageScroll = p
                end
                if _anPageScroll then
                    _anHolder.MouseEnter:Connect(function()
                        pcall(function() _anPageScroll.ScrollingEnabled = false end)
                    end)
                    _anHolder.MouseLeave:Connect(function()
                        pcall(function() _anPageScroll.ScrollingEnabled = true end)
                    end)
                end
            end
            if not _anHasCatalog then
                task.spawn(function()
                    local got = {}
                    local seen = {}
                    -- v520: copy lite - skip the catalog HTTP fetch in copies
                    for _, kw in ipairs((state._isCopy and not (state._copyHas and state._copyHas.dances)) and {} or { "dance", "emote" }) do
                        pcall(function()
                            -- v413: Category=12 is the Emotes catalog
                            -- section - without it the search returned random
                            -- assets (models, R6-only animations, mismatched
                            -- names/ids) and most dances did not play
                            -- v419: legacy search.roblox.com JSON is tried as
                            -- a second endpoint - some executors block
                            -- catalog.roblox.com but let search through
                            local res = game:HttpGet("https://catalog.roblox.com/v1/search/items/details?Category=12&Keyword=" .. kw .. "&Limit=30")
                            local data = services.HttpService:JSONDecode(res)
                            for _, e in ipairs(data.data or {}) do
                                if e.id and e.name and e.itemType == "Asset" and not seen[e.id] and #got < 50 then
                                    seen[e.id] = true
                                    got[#got + 1] = { e.name, e.id }
                                end
                            end
                        end)
                        if #got == 0 then
                            pcall(function()
                                local res2 = game:HttpGet("https://search.roblox.com/catalog/json?Keyword=" .. kw .. "&Category=12&ResultsPerPage=30")
                                local data2 = services.HttpService:JSONDecode(res2)
                                for _, e in ipairs(data2 or {}) do
                                    local eid = tonumber(e.AssetId) or tonumber(e.assetId)
                                    local enm = e.Name or e.name
                                    if eid and enm and not seen[eid] and #got < 50 then
                                        seen[eid] = true
                                        got[#got + 1] = { enm, eid }
                                    end
                                end
                            end)
                        end
                    end
                    if #got == 0 then got = _anFallback end
                    if #got > 0 and got == _anFallback then
                        VAVILON_LOG("[Vavilon] dance catalog: request FAILED - executor likely blocks catalog.roblox.com, showing the " .. #got .. "-dance Roblox-owned fallback")
                    else
                        VAVILON_LOG("[Vavilon] dance catalog: " .. #got .. " emotes loaded")
                    end
                    for _, sd in ipairs(_anSaved()) do
                        local _dup = false
                        for _, gd in ipairs(got) do
                            if gd[1] == sd[1] and tostring(gd[2]) == tostring(sd[2]) then _dup = true break end
                        end
                        if not _dup then got[#got + 1] = sd end
                    end
                    -- v431: the Roblox-owned pack is in the list ALWAYS, even
                    -- when the catalog request succeeded (before, it only
                    -- appeared on a failed request) - Roblox-owned ids load
                    -- for any account in any game
                    do
                        local _seenF = {}
                        for _, gd in ipairs(got) do _seenF[tostring(gd[2])] = true end
                        for _, fd in ipairs(_anFallback) do
                            if not _seenF[tostring(fd[2])] then
                                _seenF[tostring(fd[2])] = true
                                got[#got + 1] = fd
                            end
                        end
                    end
                    state._anCatalogCache = got
                    _anList = got
                    _anPreload(got)
                    pcall(function()
                        if _anHolder.Parent then _anRebuild() end
                    end)
                end)
            end
            -- v427: game-owned animation collector - every Animation instance
            -- inside the game's own content belongs to the PLACE OWNER, so it
            -- loads for ANY account in THIS game (the Cysense trick, working
            -- in both Da Hood and Hood Customs). Scanned once per session and
            -- merged into the list, deduped against the fallback, the catalog
            -- results, the saved dances and dead ids.
            -- v430: Da Hood and Hood Customs keep most of their dances inside
            -- script sources (rbxassetid:// references), not as Animation
            -- instances - the scan now also mines ModuleScript/Script sources
            -- and the cap is 150, so the full pack of BOTH games is picked up
            -- in the game it belongs to
            -- v520: copy lite - the source scan feeds the skin changer
            if not state._anGameScanDone and (not state._isCopy or (state._copyHas and state._copyHas.skins)) then
                state._anGameScanDone = true
                task.spawn(function()
                    local found = {}
                    -- v443: weapon/tool animations (equip, fire, reload...) are
                    -- the combat-filtered ones - they are collected SEPARATELY
                    -- for the Skin Changer weapon-animation system, and logged
                    -- so the session shows what guns/knives of this game have
                    local _wfound = {}
                    local _seenW = {}
                    local _anWeaponWords = { "equip", "fire", "shoot", "reload", "holster", "inspect", "muzzle", "draw", "knife", "melee", "swing", "rev", "rpg", "shotgun", "pistol", "smg", "ar" }
                    local seenG = {}
                    -- v435: combat/system animations (Stomp, Punch, Shoot...)
                    -- are game-owned too but they are NOT dances - they never
                    -- enter the list
                    -- v439: extended with GAME MECHANIC animations (Eat, Drink,
                    -- Smoke, Spray, Phone, Mask...) - they are named Animation
                    -- instances in HC/DH but they are tools of the game, not
                    -- emotes; source-mining (unnamed "Game anim" ids) removed
                    -- entirely - the list only holds named dance/pose animations
                    -- v440: also Aim, Dash, PickUp, MakeSnowball, Interact,
                    -- Piggyback, Sit* and every Face animation - the HC scan
                    -- log showed them slipping through v439
                    -- v442: DH log showed weapon/tool animations passing the
                    -- filter (Rev1/Rev2/Revolver, RPG, DB, Wings, Golden Age
                    -- Tanto, Dual Bayonets, Chain Scythe, GPOII, TwizzAnim,
                    -- Dribble, Cross, BTB, SlideAnim, Roll, Bicycling,
                    -- CartRide, PackAnim, Laugh) - added to the words; the
                    -- 150 cap was truncating real dances behind that junk -
                    -- raised to 500
                    local _anCombatWords = { "stomp", "punch", "shoot", "reload", "block", "carry", "grab", "hit", "attack", "gun", "knock", "stun", "land", "jump", "fall", "run", "walk", "idle", "equip", "mug", "slam", "throw", "dodge", "crawl", "ragdoll", "dead", "death", "hurt", "damage", "ko", "eat", "drink", "food", "smoke", "cigar", "spray", "phone", "mask", "bag", "cash", "money", "lockpick", "drill", "atm", "heal", "bandage", "medic", "drug", "weed", "fuel", "gas", "vault", "door", "hose", "arrest", "cuff", "taze", "taser", "bat", "knife", "shank", "melee", "swing", "crouch", "sprint", "climb", "swim", "sitdown", "getup", "turn", "aim", "dash", "pickup", "pick", "snowball", "snow", "interact", "piggy", "face", "sit", "animation", "carri", "anim", "rev", "rpg", "db", "wings", "tanto", "bayonet", "scythe", "chain", "gpo", "twizz", "dribble", "cross", "btb", "slide", "roll", "bicycl", "cartride", "ride", "pack", "laugh", "slash", "karambit", "sword", "fire", "charge", "drum", "ornament", "banana", "peel", "crown", "pixel", "mummy", "tact", "rgb", "bear", "draw", "shadow", "ft", "pedal", "passeng", "idlin", "toss", "victim", "vict", "kick", "hover", "point", "transform", "spider", "pull", "rifle", "galact", "canter", "clos" }
                    local okS = pcall(function()
                        -- v436: scan ALL client-visible containers -
                        -- ReplicatedStorage, PlayerScripts and StarterGui - so
                        -- every place-owned animation of the game (DH emotes
                        -- like Orbit / GangStyle included) is found, whatever
                        -- folder the game keeps it in
                        local _containers = { services.ReplicatedStorage }
                        do
                            local _ps = LocalPlayer:FindFirstChild("PlayerScripts")
                            if _ps then _containers[#_containers + 1] = _ps end
                            if services.StarterGui then _containers[#_containers + 1] = services.StarterGui end
                        end
                        for _, _cont in ipairs(_containers) do
                        for _, inst in ipairs(_cont:GetDescendants()) do
                            if inst:IsA("Animation") and inst.AnimationId then
                                local aid2 = tostring(inst.AnimationId):match("%d+")
                                local _nm = string.lower(tostring(inst.Name))
                                local _combat = false
                                -- v448: short/ambiguous names that a substring
                                -- filter cannot touch without eating real
                                -- dances ("car" would kill Cartwheel)
                                local _anExactJunk = { ["car"] = true, ["ak"] = true, ["tac"] = true, ["char"] = true, ["boy"] = true, ["girl"] = true, ["blue"] = true, ["red"] = true, ["green"] = true, ["purple"] = true, ["close"] = true, ["fly"] = true, ["point"] = true, ["galactic"] = true, ["canter"] = true, ["toss"] = true, ["victim"] = true, ["hover"] = true, ["transform"] = true, ["transformation"] = true, ["idling"] = true, ["pedaling"] = true, ["passenger"] = true, ["bicycling"] = true, ["spiderpullout"] = true, ["pull"] = true, ["rifle"] = true, ["lightkick"] = true }
                                if _anExactJunk[_nm] then _combat = true end
                                for _, w in ipairs(_anCombatWords) do
                                    if string.find(_nm, w, 1, true) then _combat = true break end
                                end
                                local _junkNum = #_nm <= 3 and _nm:match("^%d+$") ~= nil
                                if aid2 and aid2 ~= "" and not _junkNum and not seenG[aid2] and not state._anDeadIds[aid2] and #found < 500 then
                                    if _combat then
                                        if not _seenW[aid2] and #_wfound < 200 then
                                            for _, w in ipairs(_anWeaponWords) do
                                                if string.find(_nm, w, 1, true) then
                                                    _seenW[aid2] = true
                                                    _wfound[#_wfound + 1] = { tostring(inst.Name), aid2 }
                                                    break
                                                end
                                            end
                                        end
                                    else
                                        seenG[aid2] = true
                                        found[#found + 1] = { tostring(inst.Name), aid2 }
                                    end
                                end
                            end
                        end
                        end
                    end)
                    -- v443: weapon animations are the Skin Changer feed -
                    -- logged with names so the guns/knives of this game and
                    -- their anim ids are visible in the session log
                    if okS and #_wfound > 0 then
                        state._anWeaponList = _wfound
                    end
                    -- v449: game-scan dances are NO LONGER added to the list -
                    -- the scan picked up weapon/vehicle/movement junk no filter
                    -- could fully clean; the user adds dances by ID instead.
                    -- The scan itself stays: it still feeds the Skin Changer
                    -- weapon-anim list above
                    -- v444: DH populates ClientAnimations LATE - the first scan
                    -- (03:24 log) can run before the emotes exist; re-arm the
                    -- scan so the next Animations tab open rescans and merges
                    task.delay(20, function()
                        state._anGameScanDone = false
                        pcall(function()
                            if _anHolder and _anHolder.Parent then _anRebuild() end
                        end)
                    end)
                end)
            end
            -- v407: the dance survives death - after respawn the same
            -- animation is replayed on the new character Animator
            if state._danceReconn then pcall(function() state._danceReconn:Disconnect() end) end
            state._danceReconn = LocalPlayer.CharacterAdded:Connect(function()
                task.delay(1.0, function()
                    if state._animId then _anPlay(state._animId) end
                    -- v437: re-apply the walk/run override on the new character
                    local _anCh = LocalPlayer.Character
                    local _anAnim = _anCh and _anCh:FindFirstChild("Animate")
                    if _anAnim and state._anMoveOverride then
                        for _mk, _mid in pairs(state._anMoveOverride) do
                            pcall(function()
                                local _node = _anAnim:FindFirstChild(_mk)
                                local _mo = _node and (_node:FindFirstChild(_mk .. "Anim") or _node:FindFirstChildOfClass("Animation"))
                                if _mo then _mo.AnimationId = "rbxassetid://" .. tostring(_mid) end
                            end)
                        end
                    end
                end)
            end)
            -- v451: Walk / Run (Animate override) section REMOVED from the
            -- tab; any ids it replaced this session are restored here
            do
                local _ch = LocalPlayer.Character
                local _an = _ch and _ch:FindFirstChild("Animate")
                local _sv = state._anWalkSaved
                if _an and _sv then
                    for _mk, _mid in pairs(_sv) do
                        pcall(function()
                            local _node = _an:FindFirstChild(_mk)
                            local _mo = _node and (_node:FindFirstChild(_mk .. "Anim") or _node:FindFirstChildOfClass("Animation"))
                            if _mo then _mo.AnimationId = _mid end
                        end)
                    end
                end
                state._anMoveOverride = nil
            end
            table.insert(state.Connections, state._danceReconn)
            _makeText(panel, yOff, "━━━ My Dances (folder " .. _anDir .. ") ━━━", 24) yOff = yOff + 27
            if writefile and readfile and makefolder and isfolder then
                -- v451: compact add window - Name and ID share one row
                local nmBox = Instance.new("TextBox")
                nmBox.Size = UDim2.new(0.5, -14, 0, 34)
                nmBox.Position = UDim2.new(0, 10, 0, yOff)
                nmBox.BackgroundColor3 = _inputColor()
                nmBox.BackgroundTransparency = 0.4
                nmBox.PlaceholderText = "Dance name"
                nmBox.PlaceholderColor3 = themes[state.Current].Text
                nmBox.Text = ""
                nmBox.TextColor3 = themes[state.Current].Text
                nmBox.TextSize = 13
                nmBox.Font = Enum.Font.Gotham
                nmBox.TextXAlignment = Enum.TextXAlignment.Left
                -- v488: placeholder/text sat on the top edge of the box
                nmBox.TextYAlignment = Enum.TextYAlignment.Center
                nmBox.ClearTextOnFocus = false
                nmBox.ZIndex = 5
                nmBox.Parent = panel
                Instance.new("UICorner", nmBox).CornerRadius = UDim.new(0, 6)
                do
                    local _padN = Instance.new("UIPadding")
                    _padN.PaddingLeft = UDim.new(0, 10)
                    _padN.Parent = nmBox
                end
                table.insert(state.Elements, { type = "button", btn = nmBox })
                local idBox = Instance.new("TextBox")
                idBox.Size = UDim2.new(0.5, -14, 0, 34)
                idBox.Position = UDim2.new(0.5, 4, 0, yOff)
                idBox.BackgroundColor3 = _inputColor()
                idBox.BackgroundTransparency = 0.4
                idBox.PlaceholderText = "Animation ID"
                idBox.PlaceholderColor3 = themes[state.Current].Text
                idBox.Text = ""
                idBox.TextColor3 = themes[state.Current].Text
                idBox.TextSize = 13
                idBox.Font = Enum.Font.Gotham
                idBox.TextXAlignment = Enum.TextXAlignment.Left
                idBox.TextYAlignment = Enum.TextYAlignment.Center
                idBox.ClearTextOnFocus = false
                idBox.ZIndex = 5
                idBox.Parent = panel
                Instance.new("UICorner", idBox).CornerRadius = UDim.new(0, 6)
                do
                    local _padI = Instance.new("UIPadding")
                    _padI.PaddingLeft = UDim.new(0, 10)
                    _padI.Parent = idBox
                end
                table.insert(state.Elements, { type = "button", btn = idBox })
                yOff = yOff + 37
                do
                    -- v451: Play ID removed (the Play checkbox covers it);
                    -- Save moved left, a real Clear all saved on the right -
                    -- the old per-row x buttons deleted the WRONG path (root
                    -- folder instead of the game subfolder saves go to), so
                    -- saved names never disappeared
                    local sbid = Instance.new("TextButton")
                    sbid.Size = UDim2.new(0.5, -14, 0, 34)
                    sbid.Position = UDim2.new(0, 10, 0, yOff)
                    sbid.BackgroundColor3 = _inputColor()
                    sbid.BackgroundTransparency = 0.35
                    sbid.Text = "Add"
                    sbid.TextColor3 = themes[state.Current].Text
                    sbid.Font = Enum.Font.GothamBold
                    sbid.TextSize = 13
                    sbid.Parent = panel
                    Instance.new("UICorner", sbid).CornerRadius = UDim.new(0, 8)
                    table.insert(state.Elements, { type = "button", btn = sbid })
                    sbid.MouseButton1Click:Connect(function()
                        _playClick()
                        local aid = string.match(idBox.Text or "", "%d+")
                        if not aid then
                            if _anStatus then _anStatus.Text = "Paste an animation ID first" end
                            return
                        end
                        local nm = string.match(nmBox.Text or "", "%S+") or ("Custom " .. aid)
                        nm = string.gsub(nm, '[/\\:%*%?"<>|]', "_")
                        local okW, errW = pcall(function()
                            -- v431: saved into the CURRENT game's subfolder -
                            -- the pack stays in its game and never leaks into
                            -- the other one
                            local _gdir = _anDir .. "/" .. (state.GameProfile or "Universal")
                            if not isfolder(_anDir) then makefolder(_anDir) end
                            if not isfolder(_gdir) then makefolder(_gdir) end
                            writefile(_gdir .. "/" .. nm .. ".json", aid)
                        end)
                        local _already = false
                        for _, ld in ipairs(_anList or {}) do
                            if ld[1] == nm and tostring(ld[2]) == aid then _already = true break end
                        end
                        if not _already then
                            _anList = _anList or {}
                            _anList[#_anList + 1] = { nm, aid }
                            state._anCatalogCache = _anList
                        end
                        _anPreload({ { nm, aid } })
                        pcall(_anRebuild)
                        idBox.Text = ""
                        if okW then
                            nmBox.Text = ""
                            if _anStatus then _anStatus.Text = "Saved: " .. nm .. " - added to the list" end
                            if state._toast then state._toast("Dance saved: " .. nm, themes[state.Current].Accent) end
                        else
                            if _anStatus then _anStatus.Text = "Added to the list, but the file save FAILED: " .. tostring(errW) end
                            VAVILON_LOG("[Vavilon] dance save failed: " .. tostring(errW))
                        end
                    end)
                    -- v452: Delete MODE instead of clear-all - press Delete,
                    -- then click dances in the list to remove them one by one
                    local dbid = Instance.new("TextButton")
                    dbid.Size = UDim2.new(0.5, -14, 0, 34)
                    dbid.Position = UDim2.new(0.5, 4, 0, yOff)
                    dbid.BackgroundColor3 = _inputColor()
                    dbid.BackgroundTransparency = 0.35
                    dbid.Text = "Delete"
                    dbid.TextColor3 = state._anDelMode and Color3.fromRGB(255, 120, 120) or themes[state.Current].Text
                    dbid.Font = Enum.Font.GothamBold
                    dbid.TextSize = 13
                    dbid.Parent = panel
                    Instance.new("UICorner", dbid).CornerRadius = UDim.new(0, 8)
                    table.insert(state.Elements, { type = "button", btn = dbid })
                    dbid.MouseButton1Click:Connect(function()
                        _playClick()
                        state._anDelMode = not state._anDelMode
                        dbid.Text = state._anDelMode and "Delete: ON - click dances in the list" or "Delete"
                        dbid.TextColor3 = state._anDelMode and Color3.fromRGB(255, 120, 120) or themes[state.Current].Text
                        if _anStatus then
                            _anStatus.Text = state._anDelMode and "Delete mode ON - click dances in the list to remove them" or "Delete mode off"
                        end
                    end)
                end yOff = yOff + 37
            else
                _makeText(panel, yOff, "Custom dances need writefile/readfile support in the executor.", 20) yOff = yOff + 26
            end

        elseif tabName == "Session" then
            -- v202: live session dashboard (stats cards + event log)
            state._sessionCards = {}
            local function _card(y, title, height)
                local card = Instance.new("Frame")
                card.Size = UDim2.new(1, -10, 0, height or 56)
                card.Position = UDim2.new(0, 5, 0, y)
                card.BackgroundColor3 = themes["Dark"].Panel
                card.BackgroundTransparency = 0.35
                card.BorderSizePixel = 0
                card.Parent = panel
                Instance.new("UICorner", card).CornerRadius = UDim.new(0, 10)
                local cst = Instance.new("UIStroke")
                cst.Color = themes["Dark"].Stroke
                cst.Transparency = 0.6
                cst.Parent = card
                local ttl = Instance.new("TextLabel")
                ttl.Size = UDim2.new(1, -20, 0, 12)
                ttl.Position = UDim2.new(0, 10, 0, 6)
                ttl.BackgroundTransparency = 1
                ttl.Text = string.upper(title)
                ttl.TextColor3 = Color3.fromRGB(140, 140, 150)
                ttl.TextSize = 10
                ttl.Font = Enum.Font.GothamBold
                ttl.TextXAlignment = Enum.TextXAlignment.Left
                ttl.Parent = card
                local val = Instance.new("TextLabel")
                val.Size = UDim2.new(1, -20, 0, 22)
                val.Position = UDim2.new(0, 10, 0, 18)
                val.BackgroundTransparency = 1
                val.Text = "--"
                val.TextColor3 = themes["Dark"].Text
                val.TextSize = 18
                val.Font = Enum.Font.GothamBold
                val.TextXAlignment = Enum.TextXAlignment.Left
                val.Parent = card
                return { card = card, val = val, ttl = ttl, bar = nil }
            end
            local function _bar(c, ratioFn)
                local tr = Instance.new("Frame")
                tr.Size = UDim2.new(1, -20, 0, 4)
                tr.Position = UDim2.new(0, 10, 1, -10)
                tr.BackgroundColor3 = Color3.fromRGB(82, 82, 94)
                tr.BackgroundTransparency = 0.5
                tr.BorderSizePixel = 0
                tr.Parent = c.card
                Instance.new("UICorner", tr).CornerRadius = UDim.new(1, 0)
                local fl = Instance.new("Frame")
                fl.Size = UDim2.new(0, 0, 1, 0)
                fl.BackgroundColor3 = themes["Dark"].Accent
                fl.BorderSizePixel = 0
                fl.Parent = tr
                Instance.new("UICorner", fl).CornerRadius = UDim.new(1, 0)
                c.bar = fl
                c.ratio = ratioFn
                return fl
            end

            local upT = _card(0, "Session uptime", 50)
            local fpsC = _card(58, "FPS", 50)
            _bar(fpsC, function(fps) return math.clamp((fps or 0) / 120, 0, 1) end)
            local pingC = _card(116, "Ping", 50)
            local stmC = _card(174, "Stomps fired", 50)
            _bar(stmC, function(n) return math.clamp((n or 0) / 60, 0, 1) end)
            local shpC = _card(232, "Shop teleports", 50)
            _bar(shpC, function(n) return math.clamp((n or 0) / 20, 0, 1) end)
            local stwC = _card(290, "Storm breaker hits", 50)
            local drwC = _card(348, "Drawings hidden (last eject)", 50)
            local plyC = _card(406, "Players in server", 50)

            state._sessionCards = {
                uptime = upT, fps = fpsC, ping = pingC, stomps = stmC,
                shop = shpC, storm = stwC, drawings = drwC, players = plyC,
            }

            -- session log: last toast events (refresh by reopening the tab)
            yOff = 464
            _makeText(panel, yOff, "\u{2501}\u{2501}\u{2501} Session log \u{2501}\u{2501}\u{2501}", 30) yOff = yOff + 34
            local logE = state._toastLog or {}
            if #logE == 0 then
                _makeText(panel, yOff, "No events yet - toasts will appear here", 30) yOff = yOff + 26
            else
                local startI = math.max(1, #logE - 7)
                for i = #logE, startI, -1 do
                    local e = logE[i]
                    local dt = math.max(0, (e.t or 0) - (state._bootClock or 0))
                    _makeText(panel, yOff, string.format("[%d:%02d]  %s", math.floor(dt / 60), math.floor(dt % 60), tostring(e.text)), 30)
                    yOff = yOff + 24
                end
            end

            -- single live updater (created once, survives page rebuilds)
            if not state._sessionConn or not state._sessionConn.Connected then
                local _sfFrames, _sfLast = 0, os.clock()
                state._sessionConn = services.RunService.Heartbeat:Connect(CTN_NO_VIRTUALIZE(function()
                    pcall(function()
                        local sc = state._sessionCards
                        if not sc then return end
                        _sfFrames = _sfFrames + 1
                        local nowS = os.clock()
                        local dtU = nowS - (state._bootClock or nowS)
                        if sc.uptime and sc.uptime.val.Parent then
                            sc.uptime.val.Text = string.format("%d:%02d", math.floor(dtU / 60), math.floor(dtU % 60))
                        end
                        if nowS - _sfLast >= 0.5 then
                            local fps = math.floor(_sfFrames / (nowS - _sfLast) + 0.5)
                            _sfFrames = 0
                            _sfLast = nowS
                            local pingTxt = "--"
                            pcall(function()
                                local ms = LocalPlayer:GetNetworkPing() * 1000
                                pingTxt = tostring(math.floor(ms + 0.5)) .. "ms"
                            end)
                            if sc.fps and sc.fps.val.Parent then
                                sc.fps.val.Text = tostring(fps)
                                if sc.fps.bar then
                                    services.TweenService:Create(sc.fps.bar, TweenInfo.new(0.3), { Size = UDim2.new(math.clamp(fps / 120, 0, 1), 0, 1, 0) }):Play()
                                end
                            end
                            if sc.ping and sc.ping.val.Parent then sc.ping.val.Text = pingTxt end
                            local stm = state._stompFires or 0
                            if sc.stomps and sc.stomps.val.Parent then
                                sc.stomps.val.Text = tostring(stm)
                                if sc.stomps.bar then
                                    services.TweenService:Create(sc.stomps.bar, TweenInfo.new(0.3), { Size = UDim2.new(math.clamp(stm / 60, 0, 1), 0, 1, 0) }):Play()
                                end
                            end
                            local shp = state._shopTps or 0
                            if sc.shop and sc.shop.val.Parent then
                                sc.shop.val.Text = tostring(shp)
                                if sc.shop.bar then
                                    services.TweenService:Create(sc.shop.bar, TweenInfo.new(0.3), { Size = UDim2.new(math.clamp(shp / 20, 0, 1), 0, 1, 0) }):Play()
                                end
                            end
                            local stormN = 0
                            pcall(function()
                                local senv = getgenv and getgenv().VAVILON_STORM
                                if senv then stormN = senv.n or 0 end
                            end)
                            if sc.storm and sc.storm.val.Parent then sc.storm.val.Text = tostring(stormN) end
                            if sc.drawings and sc.drawings.val.Parent then
                                sc.drawings.val.Text = tostring(state._lastHiddenDrawings or 0)
                            end
                            pcall(function()
                                if sc.players and sc.players.val.Parent then
                                    sc.players.val.Text = tostring(#services.Players:GetPlayers())
                                end
                            end)
                        end
                    end)
                end))
            end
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
            yOff = yOff + 37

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

            _makeText(panel, yOff, "━━━ Custom Pictures ━━━", 24) yOff = yOff + 27
            pcall(function()
                if makefolder and isfolder and not isfolder("vavilon_bg") then makefolder("vavilon_bg") end
            end)
            local bgFiles, seenBg = {}, {}
            local function _scanBgDir(dir)
                if not listfiles then return end
                local ok, list = pcall(listfiles, dir)
                if not ok or type(list) ~= "table" then return end
                for _, f in ipairs(list) do
                    local norm = tostring(f):gsub("\\", "/")
                    local ext = norm:lower():match("%.([%w]+)$")
                    if (ext == "png" or ext == "jpg" or ext == "jpeg" or ext == "webp" or ext == "gif") and not seenBg[norm] then
                        seenBg[norm] = true
                        table.insert(bgFiles, norm)
                    end
                end
            end
            _scanBgDir("vavilon_bg")
            _scanBgDir("")
            local _getAssetFn = getcustomasset or getsynasset
            if #bgFiles == 0 then
                _makeText(panel, yOff, "Put .png/.jpg pictures into workspace or workspace/vavilon_bg, then reopen this tab.", 40) yOff = yOff + 42
            elseif not _getAssetFn then
                _makeText(panel, yOff, "Your executor has no getcustomasset - custom pictures unavailable.", 22) yOff = yOff + 26
            else
                for _, f in ipairs(bgFiles) do
                    local fname = tostring(f):match("[^/\\]+$") or tostring(f)
                    _makeButton(panel, yOff, fname, function()
                        settings.Background.Preset = "Custom"
                        settings.Background.Custom = f
                        _applyBackground("Custom", f)
                    end)
                    yOff = yOff + 35
                end
            end

            _makeText(panel, yOff, "━━━ Picture ID ━━━", 24) yOff = yOff + 27
            local _bgIdBox = Instance.new("TextBox")
            _bgIdBox.Size = UDim2.new(1, -20, 0, 30)
            _bgIdBox.Position = UDim2.new(0, 10, 0, yOff)
            _bgIdBox.BackgroundColor3 = _inputColor()
            _bgIdBox.BackgroundTransparency = 0.35
            _bgIdBox.BorderSizePixel = 0
            _bgIdBox.PlaceholderText = "asset id"
            _bgIdBox.PlaceholderColor3 = themes[state.Current].Text
            _bgIdBox.Text = ""
            _bgIdBox.TextColor3 = themes[state.Current].Text
            _bgIdBox.Font = Enum.Font.Gotham
            _bgIdBox.TextSize = 12
            _bgIdBox.ClearTextOnFocus = false
            _bgIdBox.TextXAlignment = Enum.TextXAlignment.Center
            _bgIdBox.Parent = panel
            Instance.new("UICorner", _bgIdBox).CornerRadius = UDim.new(0, 6)
            yOff = yOff + 35
            _makeButton(panel, yOff, "Apply Picture ID", function()
                settings.Background.Preset = "Custom"
                settings.Background.Custom = _bgIdBox.Text
                _applyBackground("Custom", _bgIdBox.Text)
            end)
            yOff = yOff + 35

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
            _cfgBox.TextYAlignment = Enum.TextYAlignment.Center
            _cfgBox.Parent = panel
            Instance.new("UICorner", _cfgBox).CornerRadius = UDim.new(0, 6)
            local _cfgPad = Instance.new("UIPadding")
            _cfgPad.PaddingLeft = UDim.new(0, 8)
            _cfgPad.Parent = _cfgBox
            table.insert(state.Elements, { type = "textbox", label = _cfgBox, box = _cfgBox })
            yOff = yOff + 37

            _makeButton(panel, yOff, "Save Config", function()
                _saveConfig(_cfgBox.Text)
                state.LastConfig = _cfgBox.Text
                _showPageFn("Configs")
            end) yOff = yOff + 37
            _makeButton(panel, yOff, "Load Config", function() _loadConfig(_cfgBox.Text) end) yOff = yOff + 37
            _makeButton(panel, yOff, "Delete Config", function()
                _deleteConfig(_cfgBox.Text)
                _showPageFn("Configs")
            end) yOff = yOff + 42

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
                    yOff = yOff + 35
                end
            end
            yOff = yOff + 6

            _makeButton(panel, yOff, "Reset Default Config", function()
                _resetToDefaults()
            end) yOff = yOff + 42
            _makeText(panel, yOff, "Use Load Config to apply a saved config.", 40) yOff = yOff + 50
        elseif tabName == "Settings" then
            -- v561: interface theme picker (the themes table existed but was
            -- never selectable from the UI) + Terminal scanlines toggle
            _makeText(panel, yOff, "━━━ Interface ━━━", 24) yOff = yOff + 27
            do
                local _tNames = {}
                for _tn in pairs(themes) do _tNames[#_tNames + 1] = _tn end
                table.sort(_tNames)
                local _tIdx = 1
                for _ti, _tn in ipairs(_tNames) do
                    if _tn == state.Current then _tIdx = _ti break end
                end
                _makeDropdown(panel, yOff, "Interface Theme", _tNames, _tIdx, function(_i, _v)
                    pcall(_applyTheme, _v)
                end) yOff = yOff + 38
            end
            _makeKeybind(panel, yOff, "Menu Toggle", settings.MenuKey, function(v) settings.MenuKey = v _hint.Text = v .. " to toggle" end) yOff = yOff + 44

            -- v207: keybinds HUD controls (previously Misc-only toggle)
            _makeText(panel, yOff, "━━━ Keybinds HUD ━━━", 24) yOff = yOff + 27
            _makeToggle(panel, yOff, "Show Keybinds HUD", "set_kbhud", settings.Misc.KeybindsHUD ~= false, function(v) settings.Misc.KeybindsHUD = v end) yOff = yOff + 35
            _makeToggle(panel, yOff, "Only Active Binds", "set_kbhudactive", settings.Misc.KeybindsHUDActive ~= false, function(v) settings.Misc.KeybindsHUDActive = v end) yOff = yOff + 35
            _makeSlider(panel, yOff, "HUD Transparency", "set_kbhudtr", settings.Misc.KeybindsHUDTransparency or 0.25, 0, 0.9, 0.05, function(v) settings.Misc.KeybindsHUDTransparency = v end) yOff = yOff + 42
            -- v281: HUD size slider - same live-apply pattern as transparency
            _makeSlider(panel, yOff, "HUD Size", "set_kbhudsize", settings.Misc.KeybindsHUDScale or 0.85, 0.7, 2, 0.05, function(v) settings.Misc.KeybindsHUDScale = v end) yOff = yOff + 42
            -- v300: HUD layout - Row = horizontal line, Tab = vertical top-down list
            _makeDropdown(panel, yOff, "HUD Layout", { "Row", "Tab" }, (settings.Misc.KeybindsHUDLayout == "Tab") and 2 or 1, function(i, v)
                settings.Misc.KeybindsHUDLayout = v
            end) yOff = yOff + 38
            -- v521: game info + profile picker. Copies are detected and
            -- analyzed automatically; the picker re-maps a copy to another
            -- profile when its commands match better. The icon block shows
            -- what is running under which id.
            pcall(function()
                local _gi = Instance.new("Frame")
                _gi.Size = UDim2.new(0, 44, 0, 44)
                _gi.Position = UDim2.new(0, 10, 0, yOff)
                _gi.BackgroundColor3 = themes[state.Current].Accent
                _gi.Parent = panel
                Instance.new("UICorner", _gi).CornerRadius = UDim.new(0, 8)
                local _gil = Instance.new("TextLabel")
                _gil.Size = UDim2.new(1, 0, 1, 0)
                _gil.BackgroundTransparency = 1
                _gil.Text = state._isCopy and "CPY" or (state.GameProfile == "HoodCustoms" and "HC" or "DH")
                _gil.TextColor3 = Color3.fromRGB(255, 255, 255)
                _gil.Font = Enum.Font.GothamBold
                _gil.TextSize = 13
                _gil.Parent = _gi
                table.insert(state.Elements, { type = "misc", label = _gi })
                local _gin = Instance.new("TextLabel")
                _gin.Size = UDim2.new(1, -70, 0, 44)
                _gin.Position = UDim2.new(0, 62, 0, yOff)
                _gin.BackgroundTransparency = 1
                _gin.Text = "Place " .. tostring(game.PlaceId) .. (state._isCopy and "  - Da Hood COPY" or "") .. "\n" .. (state.GameRemote and state.GameRemote:GetFullName() or "MainEvent")
                _gin.TextColor3 = themes[state.Current].Text
                _gin.TextTransparency = 0.25
                _gin.Font = Enum.Font.Gotham
                _gin.TextSize = 11
                _gin.TextXAlignment = Enum.TextXAlignment.Left
                _gin.TextYAlignment = Enum.TextYAlignment.Center
                _gin.TextTruncate = Enum.TextTruncate.AtEnd
                _gin.Parent = panel
                table.insert(state.Elements, { type = "misc", label = _gin })
            end)
            if not state._gamePanelOk then
                state._gamePanelOk = true
                pcall(function() VAVILON_LOG("[Vavilon] game panel built: place " .. tostring(game.PlaceId) .. " copy=" .. tostring(state._isCopy)) end)
            end
            yOff = yOff + 52
            if state._isCopy then
            end
            _makeDropdown(panel, yOff, "Game Profile", { "Auto", "Da Hood", "Hood Customs" }, state._profilePick or 1, function(i, v)
                state._profilePick = i
                if v == "Da Hood" then
                    pcall(function() state._applyGameProfile("DaHood") end)
                elseif v == "Hood Customs" then
                    pcall(function() state._applyGameProfile("HoodCustoms") end)
                else
                    pcall(function() state._applyGameProfile(state._detectedProfile or state.GameProfile) end)
                end
                if state._toast then state._toast("Game profile: " .. v, themes[state.Current].Accent) end
            end) yOff = yOff + 38
            if state._isCopy then
                _makeButton(panel, yOff, "Scan Copy Commands (5s)", function()
                    if state._copyScanning then return end
                    state._copyScanning = true
                    local _hadHook = _namecallOk
                    state._copyCmdN = 0
                    if state._copyCmds then
                        for _ck in pairs(state._copyCmds) do state._copyCmds[_ck] = nil end
                    end
                    if not _hadHook and state._installShotHook then task.spawn(state._installShotHook) end
                    if state._toast then state._toast("Scanning for 5s - MOVE AND SHOOT NOW so the commands show up", themes[state.Current].Accent) end
                    pcall(function() VAVILON_LOG("[Vavilon] copy scan started - move and shoot during the next 5 seconds") end)
                    task.delay(5, function()
                        pcall(function()
                            local _aimCmd = nil
                            for _ca in pairs(state._copyCmdArgs or {}) do
                                if _ca == "UpdateMousePos" or _ca == "UpdateMousePosUnscoped" or _ca == "GetMousePos" then _aimCmd = _ca break end
                            end
                            if not _aimCmd then
                                for _ca in pairs(state._copyCmdArgs or {}) do
                                    if type(_ca) == "string" and _ca:find("MousePos") then _aimCmd = _ca break end
                                end
                            end
                            if _aimCmd then
                                state._hooklessCmd = _aimCmd
                                pcall(function() VAVILON_LOG("[Vavilon] copy scan: hookless aim command = '" .. _aimCmd .. "'") end)
                            else
                                pcall(function() VAVILON_LOG("[Vavilon] copy scan: no MousePos-like command seen - hookless keeps 'UpdateMousePos'") end)
                            end
                        end)
                        pcall(function()
                            if not _hadHook and state._unhookNamecall then state._unhookNamecall() end
                        end)
                        state._copyScanning = false
                        pcall(function() VAVILON_LOG("[Vavilon] copy scan done - copydiag lines above list the commands this copy fires") end)
                    end)
                end) yOff = yOff + 37
            end

            -- v207: where the tab bar lives
            _makeText(panel, yOff, "━━━ Tabs Layout ━━━", 24) yOff = yOff + 27
            _makeDropdown(panel, yOff, "Tab Bar Position", { "Side", "Top" }, (settings.Misc.TabsLayout == "Top") and 2 or 1, function(i, v)
                settings.Misc.TabsLayout = v
                pcall(function() if state._applyTabLayout then state._applyTabLayout(v) end end)
            end) yOff = yOff + 38

            _makeText(panel, yOff, "━━━ UI Click Sounds ━━━", 24) yOff = yOff + 27
            _makeToggle(panel, yOff, "Click Sounds", "uisound_enabled", settings.UISound.Enabled, function(v)
                settings.UISound.Enabled = v
            end) yOff = yOff + 35
            _makeDropdown(panel, yOff, "Click Sound", _UI_CLICK_SOUND_NAMES, table.find(_UI_CLICK_SOUND_NAMES, settings.UISound.Preset) or 1, function(i, v)
                settings.UISound.Preset = v
                _playClick()
            end) yOff = yOff + 38
            _makeSlider(panel, yOff, "Click Volume", "uisound_vol", settings.UISound.Volume, 0, 1, 0.05, function(v)
                settings.UISound.Volume = v
            end) yOff = yOff + 42


            _makeButton(panel, yOff, "Rejoin Server", function()
                task.spawn(function()
                    -- v493: Teleport without the player argument errors on most
                    -- executors - pass LocalPlayer and report failures in F9
                    local okR, errR = pcall(function()
                        game:GetService("TeleportService"):Teleport(game.PlaceId, LocalPlayer)
                    end)
                    if not okR then VAVILON_LOG("[Vavilon] Rejoin failed: " .. tostring(errR)) end
                end)
            end) yOff = yOff + 37
            _makeButton(panel, yOff, "Server Hop", function()
                task.spawn(function()
                    pcall(function()
                        local res = game:HttpGet("https://games.roblox.com/v1/games/" .. tostring(game.PlaceId) .. "/servers/Public?sortOrder=Asc&limit=100")
                        local data = services.HttpService:JSONDecode(res)
                        local ids = {}
                        for _, s in ipairs(data.data or {}) do
                            if s.id and s.id ~= game.JobId and (s.maxPlayers == nil or s.playing == nil or s.playing < s.maxPlayers) then
                                table.insert(ids, s.id)
                            end
                        end
                        if #ids > 0 then
                            game:GetService("TeleportService"):TeleportToPlaceInstance(game.PlaceId, ids[math.random(1, #ids)], LocalPlayer)
                        end
                    end)
                end)
            end) yOff = yOff + 42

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
        if twoCol and panelR then
            leftPanel.CanvasSize = UDim2.new(0, 0, 0, leftYOff + 20)
            return leftPanel
        end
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
    local lightT = t.Light == true
    local selBg = lightT and t.Accent or Color3.fromRGB(115, 115, 125)
    local selTxt = lightT and Color3.fromRGB(232, 234, 214) or Color3.fromRGB(198, 200, 206)
    for tabName, btn in pairs(state.Buttons) do
        local selected = state.Pages[tabName] and state.Pages[tabName].Visible
        btn.BackgroundColor3 = selected and selBg or (lightT and t.Panel or Color3.fromRGB(38, 38, 46))
        btn.BackgroundTransparency = selected and 0 or (lightT and 0 or 0.25)
        btn.TextColor3 = selected and selTxt or t.Text
        local lbl = btn:FindFirstChild("_lbl")
        if lbl then lbl.TextColor3 = selected and selTxt or t.Text end
        local icon = btn:FindFirstChildOfClass("ImageLabel")
        if icon then icon.ImageColor3 = selected and selTxt or t.Text end
        local tbar = btn:FindFirstChild("_tabbar")
        if tbar then tbar.BackgroundColor3 = t.Accent end
        local stb = btn:FindFirstChildOfClass("UIStroke")
        if stb then stb.Color = Color3.fromRGB(12, 12, 14) end
    end
    for _, page in pairs(state.Pages) do
        for _, pname in ipairs({ "_panel", "_panelR" }) do
            local panel = page:FindFirstChild(pname, true)
            if panel then
                panel.BackgroundColor3 = t.Panel
                if panel:IsA("ScrollingFrame") then panel.ScrollBarImageColor3 = t.Accent end
            end
        end
        local title = page:FindFirstChild("_pageTitle")
        if title then title.TextColor3 = t.Accent end
    end
    for tn, btn in pairs(state.ThemeButtons) do
        local stroke = btn:FindFirstChild("_selected")
        if stroke then stroke.Enabled = (tn == state.Current) end
    end
    _updateUITheme()
    -- v562: Terminal console panels - dark-green top bar and footer with
    -- bright green mono text, like the retro terminal shells
    do
        local isTerm = (name == "Terminal")
        local conBg = isTerm and Color3.fromRGB(24, 44, 26) or t.Panel
        local conTxt = isTerm and Color3.fromRGB(126, 214, 122) or nil
        local tb2 = state._topbar
        if tb2 then
            tb2.BackgroundColor3 = conBg
            for _, c in ipairs(tb2:GetChildren()) do
                if c:IsA("Frame") and c.Name == "" and c.Size == UDim2.new(1, 0, 0, 16) then
                    c.BackgroundColor3 = conBg
                end
            end
        end
        -- v563: mascot block (right side of the top bar) - decal rendered
        -- through rbxthumb, which resolves the asset client-side, so no
        -- image-id conversion and no executor HTTP is needed
        if isTerm then
            if not state._mascot then
                local mg = Instance.new("ImageLabel")
                mg.Name = "_mascot"
                mg.Size = UDim2.fromOffset(30, 30)
                mg.AnchorPoint = Vector2.new(1, 0.5)
                mg.Position = UDim2.new(1, -120, 0.5, 0)
                mg.BackgroundTransparency = 1
                mg.Image = "rbxthumb://type=Asset&id=5190496611&w=150&h=150"
                mg.ZIndex = 10
                mg.Parent = tb2
                state._mascot = mg
                local mt = Instance.new("TextLabel")
                mt.Name = "_mascotTxt"
                mt.Size = UDim2.fromOffset(170, 30)
                mt.AnchorPoint = Vector2.new(1, 0.5)
                mt.Position = UDim2.new(1, -156, 0.5, 0)
                mt.BackgroundTransparency = 1
                mt.Text = "VAVILON SYSTEM\nCONTROL PANEL"
                mt.TextColor3 = Color3.fromRGB(126, 214, 122)
                mt.Font = Enum.Font.Code
                mt.TextSize = 9
                mt.TextXAlignment = Enum.TextXAlignment.Right
                mt.TextYAlignment = Enum.TextYAlignment.Center
                mt.TextTransparency = 0.2
                mt.ZIndex = 10
                mt.Parent = tb2
                state._mascotTxt = mt
            end
            state._mascot.Visible = true
            state._mascotTxt.Visible = true
        elseif state._mascot then
            state._mascot.Visible = false
            state._mascotTxt.Visible = false
        end
        _title.TextColor3 = conTxt or t.Accent
        _footerName.TextColor3 = conTxt or t.Text
        _brandTag.TextColor3 = conTxt or t.Text
        if state._applyThemeFont then pcall(state._applyThemeFont) end
    end
end

local function _showPage(name)
    _closeModePopup()
    pcall(function() if state._closeTopPopups then state._closeTopPopups() end end)
    for n, page in pairs(state.Pages) do
        if n ~= name then page.Visible = false page.Position = UDim2.new(0, 0, 0, 0) end
    end
    state.CurrentTab = name
    local newPage = state.Pages[name]
    -- v206: while a C-stack storm is active do NOT rebuild the page - a
    -- rebuild issues hundreds of property C-calls into the saturated hook
    -- chain (that is exactly the 4127/4128 flood). Keep the existing panel.
    do
        local _stPg = __ctnEnv.CTN_STORM_GET()
        if _stPg and newPage and os.clock() < (_stPg.t or 0) and newPage:FindFirstChild("_panel", true) then
            newPage.Visible = true
            return
        end
    end
    if newPage then
        local oldPanel = newPage:FindFirstChild("_panel", true)
        local savedScroll = oldPanel and oldPanel.CanvasPosition or Vector2.new()
        local savedScrollR = Vector2.new()
        -- v214: keep the old panel VISIBLE while the new one builds - the tab
        -- used to sit empty for a couple of seconds on heavy pages
        if oldPanel then oldPanel.Name = "_panelOld" end
        local oldPanelR = newPage:FindFirstChild("_panelR", true)
        if oldPanelR then savedScrollR = oldPanelR.CanvasPosition oldPanelR.Name = "_panelROld" end
        for i2 = #state.Elements, 1, -1 do
            local e2 = state.Elements[i2]
            local lbl2 = e2 and e2.label
            if lbl2 and (not lbl2.Parent or not lbl2:IsDescendantOf(_pageHolder)) then table.remove(state.Elements, i2) end
        end
        local okBP, builtPanel = pcall(_buildPageContent, newPage, name)
        pcall(function() if state._applyThemeFont then state._applyThemeFont(newPage) end end)
        local _oldP = newPage:FindFirstChild("_panelOld", true)
        local _oldPR = newPage:FindFirstChild("_panelROld", true)
        if okBP then
            -- v309: the old panels live inside v307 groupbox wrappers - if
            -- only the panel was destroyed the wrapper (and its header strip)
            -- stacked on every rebuild, which looked like the tab doubling
            if _oldP then
                local gp = _oldP.Parent
                if gp and gp.Name == "_groupbox" then gp:Destroy() else _oldP:Destroy() end
            end
            if _oldPR then
                local gpR = _oldPR.Parent
                if gpR and gpR.Name == "_groupbox" then gpR:Destroy() else _oldPR:Destroy() end
            end
        else
            -- v205: a failed build must not leave the page half-broken silently
            -- v214: restore the old panels, drop the broken partial build
            VAVILON_LOG("[Vavilon] page build error: " .. tostring(builtPanel):sub(1, 120))
            local _badP = newPage:FindFirstChild("_panel", true)
            if _badP then
                local bgp = _badP.Parent
                _badP:Destroy()
                pcall(function() if bgp and bgp.Name == "_groupbox" then bgp:Destroy() end end)
            end
            local _badPR = newPage:FindFirstChild("_panelR", true)
            if _badPR then
                local bgpR = _badPR.Parent
                _badPR:Destroy()
                pcall(function() if bgpR and bgpR.Name == "_groupbox" then bgpR:Destroy() end end)
            end
            if _oldP then _oldP.Name = "_panel" builtPanel = _oldP end
            if _oldPR then _oldPR.Name = "_panelR" end
        end
        for i2 = #state.Elements, 1, -1 do
            local e2 = state.Elements[i2]
            local lbl2 = e2 and e2.label
            if lbl2 and (not lbl2.Parent or not lbl2:IsDescendantOf(_pageHolder)) then table.remove(state.Elements, i2) end
        end
        local rightPanel = newPage:FindFirstChild("_panelR", true)
        pcall(function() if state._applyCollapse and builtPanel then state._applyCollapse(builtPanel) end end)
        pcall(function() if state._applyCollapse and rightPanel then state._applyCollapse(rightPanel) end end)
        if builtPanel then builtPanel.CanvasPosition = savedScroll end
        if rightPanel then rightPanel.CanvasPosition = savedScrollR end
        local _hasBg = (_bgImage and _bgImage.Visible) or (_bgFrame and _bgFrame.Visible)
        if builtPanel then builtPanel.BackgroundTransparency = _hasBg and 0.35 or 0 end
        if rightPanel then rightPanel.BackgroundTransparency = _hasBg and 0.35 or 0 end
        -- v215: NO slide animation at all - the page appears instantly at its
        -- final position, so nothing can fly sideways and no tween can leave
        -- the tab looking empty or offset
        newPage.Position = UDim2.new(0, 0, 0, 0)
        newPage.Visible = true
    end
    for n, btn in pairs(state.Buttons) do
        local sel = (n == name)
        services.TweenService:Create(btn, TweenInfo.new(0.2), {
            BackgroundColor3 = sel and Color3.fromRGB(115, 115, 125) or Color3.fromRGB(38, 38, 46),
            BackgroundTransparency = sel and 0 or 0.25
        }):Play()
        btn.TextColor3 = sel and Color3.fromRGB(198, 200, 206) or themes[state.Current].Text
        local icon = btn:FindFirstChildOfClass("ImageLabel")
        if icon then icon.ImageColor3 = sel and Color3.fromRGB(198, 200, 206) or themes[state.Current].Text end
        local tbar = btn:FindFirstChild("_tabbar")
        if tbar then services.TweenService:Create(tbar, TweenInfo.new(0.2), { BackgroundTransparency = sel and 0.1 or 1 }):Play() end
        local stb = btn:FindFirstChildOfClass("UIStroke")
        if stb then services.TweenService:Create(stb, TweenInfo.new(0.2), { Thickness = sel and 2 or 1, Color = Color3.fromRGB(12, 12, 14) }):Play() end
    end
    pcall(function() if state._railTabSync then state._railTabSync() end end)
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
        if not _skyStash then _skyStash = {} end
        for _, ch in ipairs(services.Lighting:GetChildren()) do
            if (ch:IsA("Atmosphere") or ch:IsA("Sky")) and not table.find(_skyStash, ch) then
                ch.Parent = nil
                table.insert(_skyStash, ch)
            end
        end
        pcall(function()
            if type(setfflag) == "function" then setfflag("FFlagDebugSkyGray", "False") end
        end)
        local sets = {
            ["Setting Sun"] = { 626460377, 626460216, 626460513, 626473032, 626458639, 626460625 },
            ["Fade Blue"] = { 153695414, 153695352, 153695452, 153695320, 153695383, 153695471 },
            ["Classic Blue"] = { 92464172, 92464250, 92464217, 92464234, 92464189, 92464157 },
            ["Pink Dusk"] = { 144933338, 144931530, 144933262, 144933244, 144933299, 144931564 },
            ["Galaxy"] = { 149397692, 149397686, 149397697, 149397684, 149397688, 149397702 },
            ["Deep Space"] = { 16174672628, 16174672628, 16174672628, 16174672628, 16174672628, 16174672628 },
            -- v473: presets built from sky assets actually loaded by the
            -- game itself (found in the memory scan) - proven to exist
            ["Da Hood Sky"] = { 600832720, 600831635, 600833862, 600886090, 600830446, 600835177 },
            ["Deep Night"] = { 12216109489, 12216109875, 12216110471, 12216110170, 12216109205, 12216108877 },
            ["Crimson"] = { 323480314, 323481190, 323480131, 323480786, 323479840, 323478865 },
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
        sky.Name = "VavilonSky"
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
    if _customSky and ch ~= _customSky and (ch:IsA("Atmosphere") or ch:IsA("Sky")) then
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
        _main.BackgroundTransparency = 0
        _sidebar.BackgroundTransparency = 0
        _content.BackgroundTransparency = 0
        -- v404: the Side tab dock has no panel at all
        if state._railMode then _sidebar.BackgroundTransparency = 1 end
        for _, pg in pairs(state.Pages) do
            for _, pn in ipairs({ "_panel", "_panelR" }) do
                local pnl = pg:FindFirstChild(pn)
                if pnl then pnl.BackgroundTransparency = 0 end
            end
        end
        if not name or name == "None" then return end

        local function _enableTransparentPanels()
            _main.BackgroundTransparency = 0.25
            _sidebar.BackgroundTransparency = 0.45
            _content.BackgroundTransparency = 0.45
            if state._railMode then _sidebar.BackgroundTransparency = 1 end
            for _, pg in pairs(state.Pages) do
                for _, pn in ipairs({ "_panel", "_panelR" }) do
                    local pnl = pg:FindFirstChild(pn)
                    if pnl then pnl.BackgroundTransparency = 0.35 end
                end
            end
        end

        if name == "Custom" then
            local txt = tostring(customPath or "")
            local num = txt:match("rbxassetid://(%d+)") or txt:match("^%s*(%d+)%s*$")
            if num then
                _bgImage.Image = "rbxassetid://" .. num
                _bgImage.Visible = true
                _enableTransparentPanels()
                return
            end
            local _getAssetFn = getcustomasset or getsynasset
            local ok, content = false, nil
            if _getAssetFn and customPath and customPath ~= "" then
                local cleanPath = tostring(customPath):gsub("\\", "/")
                ok, content = pcall(_getAssetFn, cleanPath)
                if (not ok or type(content) ~= "string" or content == "") and not cleanPath:find("/") then
                    ok, content = pcall(_getAssetFn, "vavilon_bg/" .. cleanPath)
                end
            end
            if ok and type(content) == "string" and content ~= "" then
                _bgImage.Image = content
                _bgImage.Visible = true
                _enableTransparentPanels()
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
        _enableTransparentPanels()
    end)
end

_getConfigPath = function(name)
    if name and name ~= "" then
        local safe = name:lower():gsub("[^%w%-_]", "")
        if safe ~= "" then return "Vavilon.cfg/" .. safe .. ".json", safe end
    end
    return "Vavilon.cfg/default.json", nil
end

_listSavedConfigs = function()
    local res, seen = {}, {}
    local function add(name)
        if not name or name == "" or name:lower() == "default" then return end
        local key = name:lower()
        if not seen[key] then
            seen[key] = true
            table.insert(res, name)
        end
    end
    local function scan(path, legacy)
        if not listfiles then return end
        local ok, files
        if path == nil then ok, files = pcall(listfiles) else ok, files = pcall(listfiles, path) end
        if not ok or type(files) ~= "table" then return end
        for _, f in ipairs(files) do
            local text = tostring(f)
            if legacy then
                local nm = text:lower():match("vavilon%_config%_([^/\\]+)%.json$")
                if nm then add(nm) end
            else
                local nm = text:match("([^/\\]+)%.json$") or text:match("([^/\\]+)%.cfg$")
                if nm then add(nm) end
            end
        end
    end
    scan("Vavilon.cfg", false)
    scan("", true)
    scan(".", true)
    scan(nil, true)
    table.sort(res)
    return res
end

_deleteConfig = function(name)
    local path, safe = _getConfigPath(name)
    local legacyJson = safe and ("vavilon_config_" .. safe .. ".json") or "vavilon_config.json"
    local legacyCfg = safe and ("Vavilon.cfg/" .. safe .. ".cfg") or "Vavilon.cfg/default.cfg"
    local function deleteIfExists(file)
        if delfile and isfile and isfile(file) then pcall(delfile, file) end
    end
    deleteIfExists(path)
    deleteIfExists(legacyCfg)
    deleteIfExists(legacyJson)
    if _hint and _hint.Parent then
        _hint.Text = "Deleted: " .. (safe or "default")
        task.delay(2, function() if _hint and _hint.Parent then _hint.Text = settings.MenuKey .. " to toggle" end end)
    end
end

_saveConfig = function(name)
    local _cfgPath, _safeCfg = _getConfigPath(name)
    local _cfgOk, _cfgErr = pcall(function()
        local function col(c) return { R = math.round(c.R * 255), G = math.round(c.G * 255), B = math.round(c.B * 255) } end
        local function jsonSafe(value)
            if typeof(value) == "EnumItem" then
                local ok, name = pcall(function() return value.Name end)
                if ok then return name end
            end
            if type(value) == "table" then
                local result = {}
                for key, item in pairs(value) do result[key] = jsonSafe(item) end
                return result
            end
            return value
        end
        local targetTags = {}
        for uid, tg in pairs(state.PlayerTags) do targetTags[tostring(uid)] = tg end
        local data = {
            Theme = state.Current,
            MenuKey = settings.MenuKey,
            UIScale = settings.UIScale,
            Silent = { Enabled = settings.Silent.Enabled, AutoShoot = settings.Silent.AutoShoot, FOV = settings.Silent.FOV, MaxDist = settings.Silent.MaxDist or 500, Spread = settings.Silent.Spread, Wall = settings.Silent.Wall, Knock = settings.Silent.Knock, Live = settings.Silent.Live, AimPart = settings.Silent.AimPart, ShowCircle = settings.Silent.ShowCircle, Mode = settings.Silent.Mode, Active = settings.Silent.Active, Bind = settings.Silent.Bind, Prediction = settings.Silent.Prediction, PredictionEnabled = settings.Silent.PredictionEnabled ~= false, PredictionX = settings.Silent.PredictionX or 1, PredictionY = settings.Silent.PredictionY or 1, PredictionZ = settings.Silent.PredictionZ or 1, AutoPrediction = settings.Silent.AutoPrediction, PriorityOnly = settings.Silent.PriorityOnly, FastLead = settings.Silent.FastLead, VoidTarget = settings.Silent.VoidTarget, LeadScale = settings.Silent.LeadScale, Hookless = settings.Silent.Hookless },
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
            TriggerBot = { Enabled = settings.TriggerBot.Enabled, Mode = settings.TriggerBot.Mode, Active = settings.TriggerBot.Active, FOV = settings.TriggerBot.FOV, ShowCircle = settings.TriggerBot.ShowCircle, Delay = settings.TriggerBot.Delay, MaxDistance = settings.TriggerBot.MaxDistance, Bind = settings.TriggerBot.Bind },
            RapidFire = { Enabled = settings.RapidFire.Enabled, Floor = settings.RapidFire.Floor },
            Resolver = { Enabled = settings.Resolver.Enabled, Forgiveness = settings.Resolver.Forgiveness, Refresh = settings.Resolver.Refresh },
            Strafe = { Enabled = settings.Strafe.Enabled, Bind = settings.Strafe.Bind, Radius = settings.Strafe.Radius, Height = settings.Strafe.Height, Speed = settings.Strafe.Speed, SelectRadius = settings.Strafe.SelectRadius },
            HitSounds = { Enabled = settings.HitSounds.Enabled, Sound = settings.HitSounds.Sound, Volume = settings.HitSounds.Volume },
            HitEffect = { Enabled = settings.HitEffect.Enabled, Time = settings.HitEffect.Time, Color = col(settings.HitEffect.Color) },
            WorldVisuals = { Fullbright = settings.WorldVisuals.Fullbright, NoShadows = settings.WorldVisuals.NoShadows, AmbientEnabled = settings.WorldVisuals.AmbientEnabled, AmbientColor = col(settings.WorldVisuals.AmbientColor), Saturation = settings.WorldVisuals.Saturation },
            Avatar = { Headless = settings.Avatar.Headless, Korblox = settings.Avatar.Korblox, NoAccessories = settings.Avatar.NoAccessories },
            SkinChanger = (function()
                if shared.Saved and shared.Saved.GunModifiers and shared.Saved.GunModifiers.SkinChanger then
                    return { Enabled = shared.Saved.GunModifiers.SkinChanger.Enabled == true, Skins = shared.Saved.GunModifiers.SkinChanger.Skins }
                end
                return nil
            end)(),
            AntiStomp = { Enabled = settings.AntiStomp.Enabled },
            ModDetect = { Enabled = settings.ModDetect.Enabled, AutoLeave = settings.ModDetect.AutoLeave, Names = settings.ModDetect.Names or "" },
            Sticky = { Enabled = settings.Sticky.Enabled },
            Misc = { InfJump = settings.Misc.InfJump, ClickTP = settings.Misc.ClickTP,
 ClickTPBind = settings.Misc.ClickTPBind, NoClip = settings.Misc.NoClip, NoClipBind = settings.Misc.NoClipBind, ReturnDeath = settings.Misc.ReturnDeath, KeybindsHUD = settings.Misc.KeybindsHUD ~= false, KeybindsHUDActive = settings.Misc.KeybindsHUDActive ~= false, KeybindsHUDTransparency = settings.Misc.KeybindsHUDTransparency, KeybindsHUDScale = settings.Misc.KeybindsHUDScale, KeybindsHUDLayout = settings.Misc.KeybindsHUDLayout or "Row", TabsLayout = settings.Misc.TabsLayout, DamageFeed = settings.Misc.DamageFeed ~= false },
            Sky = { Preset = settings.Sky.Preset, Custom = settings.Sky.Custom },
            Background = { Preset = settings.Background.Preset, Custom = settings.Background.Custom },
            UISound = { Enabled = settings.UISound.Enabled, Preset = settings.UISound.Preset, Volume = settings.UISound.Volume },
            CustomAvatar = { Enabled = settings.CustomAvatar.Enabled, Image = settings.CustomAvatar.Image, Name = settings.CustomAvatar.Name },
            TargetTags = targetTags,
            ESP = { Enabled = settings.ESP.Enabled, Bind = settings.ESP.Bind, Box = settings.ESP.Box, Name = settings.ESP.Name, Health = settings.ESP.Health, Armor = settings.ESP.Armor, Tracer = settings.ESP.Tracer, Distance = settings.ESP.Distance, Look = settings.ESP.Look, Skeleton = settings.ESP.Skeleton, HeadDot = settings.ESP.HeadDot, RenderDist = settings.ESP.RenderDist, ForceFrames = settings.ESP.ForceFrames, DmgNumbers = settings.ESP.DmgNumbers ~= false, DmgColor = col(settings.ESP.DmgColor), Color = col(settings.ESP.Color) },
            Speed = { Enabled = settings.Speed.Enabled, Value = settings.Speed.Value, Bind = settings.Speed.Bind },
            Jump = { Enabled = settings.Jump.Enabled, Value = settings.Jump.Value, Bind = settings.Jump.Bind },
            Spider = { Enabled = settings.Spider.Enabled, Value = settings.Spider.Value, Bind = settings.Spider.Bind },
            Fly = { Enabled = settings.Fly.Enabled, Speed = settings.Fly.Speed, Bind = settings.Fly.Bind },
            Hitbox = { Enabled = settings.Hitbox.Enabled, HeadSize = settings.Hitbox.HeadSize, Transparency = settings.Hitbox.Transparency, Color = col(settings.Hitbox.Color), Targets = settings.Hitbox.Targets or "" },
            Godmode = { Enabled = settings.Godmode.Enabled, Ghost = settings.Godmode.Ghost == true },
            AutoArmor = { Enabled = settings.AutoArmor.Enabled },
            AutoTarget = { Enabled = settings.AutoTarget.Enabled, Range = settings.AutoTarget.Range, Retaliate = settings.AutoTarget.Retaliate ~= false, VoidHold = settings.AutoTarget.VoidHold ~= false, AutoReload = settings.AutoTarget.AutoReload ~= false, Gun = settings.AutoTarget.Gun or "" },
            SpamStomp = { Enabled = settings.SpamStomp.Enabled },
            Shop = { Auto = settings.Shop.Auto, AmmoCount = settings.Shop.AmmoCount },
            Fog = { Color = col(settings.Fog.Color), Intensity = settings.Fog.Intensity, Contrast = settings.Fog.Contrast },
        }
        if writefile then
            if makefolder and isfolder and not isfolder("Vavilon.cfg") then pcall(makefolder, "Vavilon.cfg") end
            writefile(_cfgPath, services.HttpService:JSONEncode(jsonSafe(data)))
            -- v488: a legacy root json with the same name stayed behind after
            -- the save - the list then showed the config twice; save replaces it
            local _legacyJson = _safeCfg and ("vavilon_config_" .. _safeCfg .. ".json") or "vavilon_config.json"
            local _legacyCfg = _safeCfg and ("Vavilon.cfg/" .. _safeCfg .. ".cfg") or "Vavilon.cfg/default.cfg"
            if delfile and isfile then
                if isfile(_legacyJson) then pcall(delfile, _legacyJson) end
                if isfile(_legacyCfg) then pcall(delfile, _legacyCfg) end
            end
        end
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
        if not isfile(_cfgPath) then
            local _safe = select(2, _getConfigPath(name))
            local _legacyCfg = _safe and ("Vavilon.cfg/" .. _safe .. ".cfg") or "Vavilon.cfg/default.cfg"
            local _legacyJson = _safe and ("vavilon_config_" .. _safe .. ".json") or "vavilon_config.json"
            if isfile(_legacyCfg) then _cfgPath = _legacyCfg
            elseif isfile(_legacyJson) then _cfgPath = _legacyJson
            else return end
        end
        local data = services.HttpService:JSONDecode(readfile(_cfgPath))
        if type(data) ~= "table" then return end
        local function col2(c, def)
            if type(c) ~= "table" then return def end
            return Color3.fromRGB(c.R or 0, c.G or 0, c.B or 0)
        end
        local function loadBind(target, key, value, asKeyCode)
            local normalized = state._bindLabel(value)
            if not normalized then return end
            if asKeyCode then
                local ok, keyCode = pcall(function() return Enum.KeyCode[normalized] end)
                if ok and typeof(keyCode) == "EnumItem" and keyCode.Name == normalized then
                    target[key] = keyCode
                    return
                end
            end
            target[key] = normalized
        end
        local menuBind = nil
        if data.MenuKey ~= nil then menuBind = state._bindLabel(data.MenuKey) end
        if menuBind then
            settings.MenuKey = menuBind
            if _hint and _hint.Parent then _hint.Text = menuBind .. " to toggle" end
        end
        if type(data.UIScale) == "number" then
            settings.UIScale = math.clamp(data.UIScale, 0.8, 2)
            _uiScale.Scale = settings.UIScale
        end
        if type(data.Silent) == "table" then
            if data.Silent.AutoShoot ~= nil then settings.Silent.AutoShoot = data.Silent.AutoShoot == true end
            if type(data.Silent.PriorityOnly) == "boolean" then settings.Silent.PriorityOnly = data.Silent.PriorityOnly end
            if type(data.Silent.FOV) == "number" then settings.Silent.FOV = data.Silent.FOV end
            if type(data.Silent.MaxDist) == "number" then settings.Silent.MaxDist = data.Silent.MaxDist > 0 and data.Silent.MaxDist or 500 end
            if type(data.Silent.Spread) == "number" then settings.Silent.Spread = data.Silent.Spread end
            if data.Silent.Wall ~= nil then settings.Silent.Wall = data.Silent.Wall end
            if data.Silent.Knock ~= nil then settings.Silent.Knock = data.Silent.Knock end
            if data.Silent.Live ~= nil then settings.Silent.Live = data.Silent.Live end
            if type(data.Silent.AimPart) == "string" then settings.Silent.AimPart = data.Silent.AimPart end
            if data.Silent.ShowCircle ~= nil then settings.Silent.ShowCircle = data.Silent.ShowCircle end
            if type(data.Silent.Mode) == "string" then settings.Silent.Mode = data.Silent.Mode end
            if data.Silent.Enabled ~= nil then
                -- v525: copies - a shared config must not arm the shot hooks
                -- on load; the copy's namecall detector kicks on hooks. The
                -- user can still enable silent manually inside the copy.
                if state._isCopy and data.Silent.Enabled then
                    -- v527/v534: silent from a config is safe in copies; only
                    -- default Hookless ON when the user has not chosen the
                    -- index-hook mode themselves this session
                    settings.Silent.Enabled = true
                    if state._hooklessTouched then
                        pcall(function() VAVILON_LOG("[Vavilon] copy: silent from config - Hookless " .. (settings.Silent.Hookless and "ON" or "OFF, user choice kept")) end)
                    else
                        settings.Silent.Hookless = true
                        pcall(function() VAVILON_LOG("[Vavilon] copy: silent from config - Hookless ON (no hooks installed)") end)
                    end
                else
                    settings.Silent.Enabled = data.Silent.Enabled
                end
            end
            -- v526/v529: hookless silent flag - copies only, real games
            -- never let a config flip it (their hooks install on load)
            if state._isCopy and data.Silent.Hookless ~= nil then settings.Silent.Hookless = data.Silent.Hookless == true end
            -- v157: Active is now saved/loaded; old configs without it keep the legacy derive
            if data.Silent.Active ~= nil then settings.Silent.Active = data.Silent.Active == true and settings.Silent.Enabled == true else settings.Silent.Active = settings.Silent.Enabled == true and settings.Silent.Mode == "Always" or false end
            if data.Silent.Bind ~= nil then loadBind(settings.Silent, "Bind", data.Silent.Bind) end
            if type(data.Silent.Prediction) == "number" then settings.Silent.Prediction = data.Silent.Prediction end
            if data.Silent.PredictionEnabled ~= nil then settings.Silent.PredictionEnabled = data.Silent.PredictionEnabled == true end
            if type(data.Silent.PredictionX) == "number" then settings.Silent.PredictionX = data.Silent.PredictionX end
            if type(data.Silent.PredictionY) == "number" then settings.Silent.PredictionY = data.Silent.PredictionY end
            if type(data.Silent.PredictionZ) == "number" then settings.Silent.PredictionZ = data.Silent.PredictionZ end
            if data.Silent.AutoPrediction ~= nil then settings.Silent.AutoPrediction = data.Silent.AutoPrediction end
            if data.Silent.FastLead ~= nil then settings.Silent.FastLead = data.Silent.FastLead and true or false end
            if data.Silent.VoidTarget ~= nil then settings.Silent.VoidTarget = data.Silent.VoidTarget and true or false end
            if data.Silent.LeadScale ~= nil then settings.Silent.LeadScale = tonumber(data.Silent.LeadScale) or 1 end
        end
        if type(data.Camlock) == "table" then
            local c = data.Camlock
            if c.Enabled ~= nil then settings.Camlock.Enabled = c.Enabled end
            if c.ToggleKey ~= nil then loadBind(settings.Camlock, "ToggleKey", c.ToggleKey, true) end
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
            if type(c.MaxDistance) == "number" then settings.Camlock.MaxDistance = c.MaxDistance else settings.Camlock.MaxDistance = 250 end
            if type(c.Conditions) == "table" then
                for k, v in pairs(c.Conditions) do settings.Camlock.Conditions[k] = v end
                -- v539: copies - old configs without the Knocked flag keep
                -- the default-ON knock filter
                if state._isCopy and c.Conditions.Knocked == nil then
                    settings.Camlock.Conditions.Knocked = true
                end
            end
        end
        if type(data.Avatar) == "table" then
            local avatarConfig = data.Avatar
            local noAccessories = avatarConfig.NoAccessories
            if noAccessories == nil then noAccessories = avatarConfig.HideAccessories end
            if noAccessories == nil then noAccessories = avatarConfig["Hide Accessories"] end
            if avatarConfig.Headless ~= nil then settings.Avatar.Headless = avatarConfig.Headless == true end
            if avatarConfig.Korblox ~= nil then settings.Avatar.Korblox = avatarConfig.Korblox == true end
            if noAccessories ~= nil then settings.Avatar.NoAccessories = noAccessories == true end
            if LocalPlayer.Character then
                pcall(function() state._applyAvatarVisualState(LocalPlayer.Character) end)
                if state._applyKorblox then
                    pcall(state._applyKorblox, LocalPlayer.Character, settings.Avatar.Korblox == true)
                end
            end
        end
        if type(data.AntiStomp) == "table" then
            if data.AntiStomp.Enabled ~= nil then settings.AntiStomp.Enabled = data.AntiStomp.Enabled end
            if type(data.ModDetect) == "table" then
                if data.ModDetect.Enabled ~= nil then settings.ModDetect.Enabled = data.ModDetect.Enabled and true or false end
                if data.ModDetect.AutoLeave ~= nil then settings.ModDetect.AutoLeave = data.ModDetect.AutoLeave and true or false end
                if data.ModDetect.Names ~= nil then settings.ModDetect.Names = tostring(data.ModDetect.Names) end
            end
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
        if type(data.UISound) == "table" then
            if data.UISound.Enabled ~= nil then settings.UISound.Enabled = data.UISound.Enabled end
            if type(data.UISound.Preset) == "string" and _UI_CLICK_SOUNDS[data.UISound.Preset] then settings.UISound.Preset = data.UISound.Preset end
            if type(data.UISound.Volume) == "number" then settings.UISound.Volume = math.clamp(data.UISound.Volume, 0, 1) end
        end
        if type(data.CustomAvatar) == "table" then
            if data.CustomAvatar.Enabled ~= nil then settings.CustomAvatar.Enabled = data.CustomAvatar.Enabled end
            if type(data.CustomAvatar.Image) == "string" then settings.CustomAvatar.Image = data.CustomAvatar.Image end
            if type(data.CustomAvatar.Name) == "string" then settings.CustomAvatar.Name = data.CustomAvatar.Name end
            if _applyFooterAvatar then _applyFooterAvatar() end
        end
        if type(data.TargetTags) == "table" or type(data.PriorityTags) == "table" or type(data.AutoTargetTags) == "table" then
            state.PlayerTags = {}
            if type(data.TargetTags) == "table" then
                for k, tg in pairs(data.TargetTags) do
                    local uid = tonumber(k)
                    if uid and (tg == "whitelist" or tg == "priority" or tg == "autotarget") then
                        state.PlayerTags[uid] = tg
                    end
                end
            end
            if type(data.PriorityTags) == "table" then
                for k, enabled in pairs(data.PriorityTags) do
                    local uid = tonumber(k)
                    if uid and enabled and state.PlayerTags[uid] ~= "whitelist" then
                        state.PlayerTags[uid] = "priority"
                    end
                end
            end
            if type(data.AutoTargetTags) == "table" then
                for k, enabled in pairs(data.AutoTargetTags) do
                    local uid = tonumber(k)
                    if uid and enabled and state.PlayerTags[uid] ~= "whitelist" and state.PlayerTags[uid] ~= "priority" then
                        state.PlayerTags[uid] = "autotarget"
                    end
                end
            end
            _clearAllAutoTargetState()
        end
        if type(data.ESP) == "table" then
            if data.ESP.Enabled ~= nil then settings.ESP.Enabled = data.ESP.Enabled settings.ESP.Active = data.ESP.Enabled end
            if data.ESP.Bind ~= nil then loadBind(settings.ESP, "Bind", data.ESP.Bind) end
            if data.ESP.ForceFrames ~= nil then settings.ESP.ForceFrames = data.ESP.ForceFrames and true or false end
            -- v458: damage indicator settings persist
            if data.ESP.DmgNumbers ~= nil then settings.ESP.DmgNumbers = data.ESP.DmgNumbers and true or false end
            if data.ESP.Box ~= nil then settings.ESP.Box = data.ESP.Box end
            if data.ESP.Name ~= nil then settings.ESP.Name = data.ESP.Name end
            if data.ESP.Health ~= nil then settings.ESP.Health = data.ESP.Health end
            if data.ESP.Armor ~= nil then settings.ESP.Armor = data.ESP.Armor end
            if data.ESP.Tracer ~= nil then settings.ESP.Tracer = data.ESP.Tracer end
            if data.ESP.Distance ~= nil then settings.ESP.Distance = data.ESP.Distance end
            if data.ESP.Look ~= nil then settings.ESP.Look = data.ESP.Look end
            if data.ESP.Skeleton ~= nil then settings.ESP.Skeleton = data.ESP.Skeleton end
            if data.ESP.HeadDot ~= nil then settings.ESP.HeadDot = data.ESP.HeadDot end
            if type(data.ESP.RenderDist) == "number" then settings.ESP.RenderDist = data.ESP.RenderDist end
            settings.ESP.Color = col2(data.ESP.Color, settings.ESP.Color)
            settings.ESP.DmgColor = col2(data.ESP.DmgColor, settings.ESP.DmgColor)
        end
        if type(data.ESP) == "table" then state.EspForceRebuild = true end
        if type(data.Speed) == "table" then
            if data.Speed.Enabled ~= nil then settings.Speed.Enabled = data.Speed.Enabled settings.Speed.Active = data.Speed.Enabled end
            if type(data.Speed.Value) == "number" then settings.Speed.Value = data.Speed.Value end
            if data.Speed.Bind ~= nil then loadBind(settings.Speed, "Bind", data.Speed.Bind) end
        end
        if type(data.Jump) == "table" then
            if data.Jump.Enabled ~= nil then settings.Jump.Enabled = data.Jump.Enabled settings.Jump.Active = data.Jump.Enabled end
            if type(data.Jump.Value) == "number" then settings.Jump.Value = data.Jump.Value end
            if data.Jump.Bind ~= nil then loadBind(settings.Jump, "Bind", data.Jump.Bind) end
        end
        if type(data.Spider) == "table" then
            if data.Spider.Enabled ~= nil then settings.Spider.Enabled = data.Spider.Enabled settings.Spider.Active = data.Spider.Enabled end
            if type(data.Spider.Value) == "number" then settings.Spider.Value = data.Spider.Value end
            if data.Spider.Bind ~= nil then loadBind(settings.Spider, "Bind", data.Spider.Bind) end
        end
        if type(data.Fly) == "table" then
            if data.Fly.Enabled ~= nil then settings.Fly.Enabled = data.Fly.Enabled settings.Fly.Active = false end
            if type(data.Fly.Speed) == "number" then settings.Fly.Speed = math.clamp(data.Fly.Speed, 10, 300) end
            if data.Fly.Bind ~= nil then loadBind(settings.Fly, "Bind", data.Fly.Bind) end
        end
        if type(data.Hitbox) == "table" then
            if data.Hitbox.Enabled ~= nil then settings.Hitbox.Enabled = data.Hitbox.Enabled end
            if data.Hitbox.Targets ~= nil then settings.Hitbox.Targets = tostring(data.Hitbox.Targets) end
            if type(data.Hitbox.HeadSize) == "number" then settings.Hitbox.HeadSize = math.clamp(data.Hitbox.HeadSize, 1, 30) end
            if type(data.Hitbox.Transparency) == "number" then settings.Hitbox.Transparency = data.Hitbox.Transparency end
            settings.Hitbox.Color = col2(data.Hitbox.Color, settings.Hitbox.Color)
        end
        if type(data.Godmode) == "table" then
            if data.Godmode.Enabled ~= nil then settings.Godmode.Enabled = data.Godmode.Enabled end
            if data.Godmode.Ghost ~= nil then settings.Godmode.Ghost = data.Godmode.Ghost end
        end
        if type(data.AutoArmor) == "table" then
            if data.AutoArmor.Enabled ~= nil then settings.AutoArmor.Enabled = data.AutoArmor.Enabled end
        end
        if type(data.AutoTarget) == "table" then
            if data.AutoTarget.Enabled ~= nil then settings.AutoTarget.Enabled = data.AutoTarget.Enabled end
            if type(data.AutoTarget.Range) == "number" then settings.AutoTarget.Range = data.AutoTarget.Range end
            if data.AutoTarget.Retaliate ~= nil then settings.AutoTarget.Retaliate = data.AutoTarget.Retaliate end
            if data.AutoTarget.VoidHold ~= nil then settings.AutoTarget.VoidHold = data.AutoTarget.VoidHold end
            if data.AutoTarget.AutoReload ~= nil then settings.AutoTarget.AutoReload = data.AutoTarget.AutoReload end
            if data.AutoTarget.Gun ~= nil then settings.AutoTarget.Gun = tostring(data.AutoTarget.Gun) end
        end
        if type(data.SpamStomp) == "table" then
            if data.SpamStomp.Enabled ~= nil then settings.SpamStomp.Enabled = data.SpamStomp.Enabled end
        end
        if type(data.Shop) == "table" then
            if type(data.Shop.AmmoAmount) == "number" then settings.Shop.AmmoAmount = data.Shop.AmmoAmount end
            if type(data.Shop.AmmoCount) == "number" then settings.Shop.AmmoCount = math.clamp(math.floor(data.Shop.AmmoCount), 0, 10) end
            if type(data.Shop.Auto) == "table" then
                settings.Shop.Auto = {}
                for _sk, _sv in pairs(data.Shop.Auto) do
                    if _sv then settings.Shop.Auto[_sk] = true end
                end
            end
        end
        if type(data.RapidFire) == "table" then
            if data.RapidFire.Enabled ~= nil then settings.RapidFire.Enabled = data.RapidFire.Enabled end
            if type(data.RapidFire.Floor) == "number" then settings.RapidFire.Floor = data.RapidFire.Floor end
        end
        if type(data.Resolver) == "table" then
            if data.Resolver.Enabled ~= nil then settings.Resolver.Enabled = data.Resolver.Enabled end
            if type(data.Resolver.Forgiveness) == "number" then settings.Resolver.Forgiveness = data.Resolver.Forgiveness end
            if type(data.Resolver.Refresh) == "number" then settings.Resolver.Refresh = data.Resolver.Refresh end
        end
        if type(data.Sticky) == "table" then
            if data.Sticky.Enabled ~= nil then settings.Sticky.Enabled = data.Sticky.Enabled end
        end
        if type(data.Misc) == "table" then
            if data.Misc.InfJump ~= nil then settings.Misc.InfJump = data.Misc.InfJump end
            if data.Misc.ClickTP ~= nil then settings.Misc.ClickTP = data.Misc.ClickTP end
            -- v203: keybinds HUD visibility
            if data.Misc.KeybindsHUD ~= nil then settings.Misc.KeybindsHUD = data.Misc.KeybindsHUD end
            if data.Misc.KeybindsHUDActive ~= nil then settings.Misc.KeybindsHUDActive = data.Misc.KeybindsHUDActive end
            if data.Misc.KeybindsHUDLayout ~= nil then settings.Misc.KeybindsHUDLayout = tostring(data.Misc.KeybindsHUDLayout) end
            if data.Misc.DamageFeed ~= nil then settings.Misc.DamageFeed = data.Misc.DamageFeed end
            if data.Misc.KeybindsHUDTransparency ~= nil then settings.Misc.KeybindsHUDTransparency = data.Misc.KeybindsHUDTransparency end
            if data.Misc.KeybindsHUDScale ~= nil then settings.Misc.KeybindsHUDScale = math.clamp(tonumber(data.Misc.KeybindsHUDScale) or 1, 0.7, 2) end
            if data.Misc.TabsLayout ~= nil then
                settings.Misc.TabsLayout = data.Misc.TabsLayout
                pcall(function() if state._applyTabLayout then state._applyTabLayout(settings.Misc.TabsLayout) end end)
            end
            if data.Misc.ClickTPBind ~= nil then loadBind(settings.Misc, "ClickTPBind", data.Misc.ClickTPBind) end
            if data.Misc.NoClip ~= nil then settings.Misc.NoClip = data.Misc.NoClip settings.Misc.NoClipActive = data.Misc.NoClip end
            if data.Misc.ReturnDeath ~= nil then settings.Misc.ReturnDeath = data.Misc.ReturnDeath and true or false end
            if data.Misc.NoClipBind ~= nil then loadBind(settings.Misc, "NoClipBind", data.Misc.NoClipBind) end
        end
        -- v561: the Theme name was saved since v379 but never applied back
        if type(data.Theme) == "string" then
            if data.Theme == "Allusive" then data.Theme = "Default" end
            if themes[data.Theme] then pcall(_applyTheme, data.Theme) end
        end
        if type(data.Strafe) == "table" then
            if data.Strafe.Bind ~= nil then loadBind(settings.Strafe, "Bind", data.Strafe.Bind) end
            if type(data.Strafe.Radius) == "number" then settings.Strafe.Radius = data.Strafe.Radius end
            if type(data.Strafe.Height) == "number" then settings.Strafe.Height = data.Strafe.Height end
            if type(data.Strafe.Speed) == "number" then settings.Strafe.Speed = data.Strafe.Speed end
            if type(data.Strafe.SelectRadius) == "number" then settings.Strafe.SelectRadius = data.Strafe.SelectRadius end
            if data.Strafe.Enabled ~= nil then settings.Strafe.Enabled = data.Strafe.Enabled end
        end
        if type(data.HitSounds) == "table" then
            if data.HitSounds.Enabled ~= nil then settings.HitSounds.Enabled = data.HitSounds.Enabled end
            if type(data.HitSounds.Sound) == "string" and _hitSoundIds[data.HitSounds.Sound] then settings.HitSounds.Sound = data.HitSounds.Sound end
            if type(data.HitSounds.Volume) == "number" then settings.HitSounds.Volume = data.HitSounds.Volume end
        end
        if type(data.HitEffect) == "table" then
            if data.HitEffect.Enabled ~= nil then settings.HitEffect.Enabled = data.HitEffect.Enabled end
            if type(data.HitEffect.Time) == "number" then settings.HitEffect.Time = data.HitEffect.Time end
            settings.HitEffect.Color = col2(data.HitEffect.Color, settings.HitEffect.Color)
        end
        if type(data.WorldVisuals) == "table" then
            if data.WorldVisuals.Fullbright ~= nil then settings.WorldVisuals.Fullbright = data.WorldVisuals.Fullbright end
            if data.WorldVisuals.NoShadows ~= nil then settings.WorldVisuals.NoShadows = data.WorldVisuals.NoShadows end
            if data.WorldVisuals.AmbientEnabled ~= nil then settings.WorldVisuals.AmbientEnabled = data.WorldVisuals.AmbientEnabled end
            if type(data.WorldVisuals.Saturation) == "number" then settings.WorldVisuals.Saturation = data.WorldVisuals.Saturation end
            settings.WorldVisuals.AmbientColor = col2(data.WorldVisuals.AmbientColor, settings.WorldVisuals.AmbientColor)
            pcall(_vis.applyWorldVisuals)
        end
        if type(data.TriggerBot) == "table" then
            if type(data.TriggerBot.FOV) == "number" then settings.TriggerBot.FOV = data.TriggerBot.FOV end
            if type(data.TriggerBot.ShowCircle) == "boolean" then settings.TriggerBot.ShowCircle = data.TriggerBot.ShowCircle end
            if type(data.TriggerBot.MaxDistance) == "number" then settings.TriggerBot.MaxDistance = data.TriggerBot.MaxDistance end
            if type(data.TriggerBot.Delay) == "number" then settings.TriggerBot.Delay = data.TriggerBot.Delay end
            if data.TriggerBot.Bind ~= nil then loadBind(settings.TriggerBot, "Bind", data.TriggerBot.Bind) end
            -- v456: mode and hold/toggle state persist too
            if type(data.TriggerBot.Mode) == "string" then settings.TriggerBot.Mode = data.TriggerBot.Mode end
            if type(data.TriggerBot.Active) == "boolean" then settings.TriggerBot.Active = data.TriggerBot.Active end
            if data.TriggerBot.Enabled ~= nil then settings.TriggerBot.Enabled = data.TriggerBot.Enabled end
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
        if type(data.SkinChanger) == "table" then
            pcall(function()
                shared.Saved = shared.Saved or {}
                shared.Saved.GunModifiers = shared.Saved.GunModifiers or {}
                local _scL = shared.Saved.GunModifiers.SkinChanger
                if type(_scL) ~= "table" then
                    _scL = { Enabled = false, Skins = {} }
                    shared.Saved.GunModifiers.SkinChanger = _scL
                end
                if type(_scL.Skins) ~= "table" then _scL.Skins = {} end
                if type(data.SkinChanger.Skins) == "table" then
                    for _wk, _sn in pairs(data.SkinChanger.Skins) do
                        if type(_sn) == "string" then _scL.Skins[_wk] = _sn end
                    end
                end
                if data.SkinChanger.Enabled ~= nil then _scL.Enabled = data.SkinChanger.Enabled == true end
            end)
        end
    end)
    -- v472: page rebuild runs OUTSIDE the settings pcall - if the UI fails
    -- here the settings are still applied, and the error is logged instead
    -- of silently making the config look broken
    pcall(function()
        if state.CurrentTab then _showPage(state.CurrentTab) end
    end)
    if _cfgOk then
        VAVILON_LOG("[Vavilon] config loaded: " .. tostring(name and name ~= "" and name or "default"))
    else
        VAVILON_LOG("[Vavilon] config load FAILED: " .. tostring(_cfgErr))
    end
    if state.GameProfile == "HoodCustoms" then
        task.spawn(function()
            pcall(function()
                VAVILON_LOG("[Vavilon HC] config loaded - running diagnostics")
                if state._hcDiagSelfDump then state._hcDiagSelfDump() end
            end)
        end)
    end
    if _hint and _hint.Parent then
        if _cfgOk then _hint.Text = "Loaded: " .. (name and name ~= "" and name or "default")
        else _hint.Text = "Load error: " .. tostring(_cfgErr) end
        task.delay(2, function() if _hint and _hint.Parent then _hint.Text = settings.MenuKey .. " to toggle" end end)
    end
end

_resetToDefaults = function()
    local extraLoop = state.NovaUI and state.NovaUI.Extra
    if extraLoop and type(extraLoop.StopSourceLoop) == "function" then
        pcall(extraLoop.StopSourceLoop)
    end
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
    _clearAllAutoTargetState()
    _camDisable()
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
    if _vis then
        pcall(_vis.applyWorldVisuals)
    end
    if state._avatarCleanup then
        pcall(state._avatarCleanup, { restoreAppearance = true })
    elseif LocalPlayer.Character then
        pcall(function()
            state._setHeadless(LocalPlayer.Character, false)
            state._accSetHidden(LocalPlayer.Character, false)
            state._applyKorblox(LocalPlayer.Character, false)
        end)
    end
    if LocalPlayer.Character then
        pcall(state._restoreCharacterVisibility, LocalPlayer.Character)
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

state.ShopGuns = { "Glock", "Silencer", "SMG", "Shotgun", "Tactical Shotgun", "Double-Barrel SG", "Rifle", "AK47", "Drum Gun", "Revolver", "Flamethrower" }

local _tabList = {
    "Combat", "Rage", "Shop", "Visuals", "ESP", "SkyBox", "Misc", "Whitelist",
    "Skin Changer", "avatar", "Animations",
    "Settings", "Configs", "Session"
}
-- v326: Hood Customs has no Da Hood shops or resolvers - those tabs
-- disappear from the menu when the HC profile is active
-- v394: Skin Changer STAYS in HC - the gun-skin column is Da Hood
-- only, but the Avatar toggles (Headless / Hide Accessories /
-- Korblox) are pure client-side and work in every game
if state.GameProfile == "HoodCustoms" then
    local _hcList = {}
    local _hcHide = { Shop = true }
    for _, tn in ipairs(_tabList) do
        if not _hcHide[tn] then table.insert(_hcList, tn) end
    end
    _tabList = _hcList
end
-- v525: copy lite - skins and the shop are free in copies; the tabs would
-- only expose dead features (the engine itself is skipped above)
if state._isCopy then
    local _cpList = {}
    local _has = state._copyHas or {}
    local _cpHide = { Shop = not _has.shop, ["Skin Changer"] = not _has.skins }
    for _, tn in ipairs(_tabList) do
        if not _cpHide[tn] then table.insert(_cpList, tn) end
    end
    _tabList = _cpList
end

local _tabIcons = {
    -- v312: one consistent Lucide icon set (the widely-used standalone
    -- decals), a fitting icon per tab:
    --   Combat crosshair / Shop cart / Rage flame / Visuals eye /
    --   SkyBox cloud-sun / Misc grid / Whitelist users / Avatar user /
    --   Skin Changer shirt / Theme palette / Settings gear /
    --   Configs folder / Session activity / Animations music
    Combat = "rbxassetid://7733765307",
    Shop = "rbxassetid://7734056813",
    Rage = "rbxassetid://7733798747",
    Visuals = "rbxassetid://7733774602",
    -- v479: real Lucide pack asset ("scan"); the old 7733718695 guess is
    -- not in the pack at all and rendered blank
    ESP = "rbxassetid://8997386861",
    SkyBox = "rbxassetid://7733746880",
    Misc = "rbxassetid://7733970390",
    Whitelist = "rbxassetid://7743876054",
    ["Skin Changer"] = "rbxassetid://7734056672",
    avatar = "rbxassetid://7743876054",
    Theme = "rbxassetid://7734021595",
    Settings = "rbxassetid://7734053495",
    Configs = "rbxassetid://7733799185",
    Session = "rbxassetid://7733655755",
    Animations = "rbxassetid://7734020554",
}

-- v403: candidate icons for the Animations tab - the previous single ids
-- do not exist on the marketplace (404), so try a list and keep the first
-- that actually loads; last entry is a proven-good asset
task.spawn(function()
    -- v305: if a catalog icon fails to load, the tab falls back to its
    -- first letter instead of showing an empty gap
    local _idToTab = {}
    for tn2, b2 in pairs(state.Buttons) do
        local ic2 = b2:FindFirstChildOfClass("ImageLabel")
        if ic2 then _idToTab[ic2.Image] = tn2 end
    end
    pcall(function()
        services.ContentProvider:PreloadAsync(_tabIcons, function(contentId, status)
            local tn3 = _idToTab[contentId]
            if tn3 and status ~= Enum.AssetFetchStatus.Success then
                local b3 = state.Buttons[tn3]
                local ic3 = b3 and b3:FindFirstChildOfClass("ImageLabel")
                if ic3 then
                    local fb = Instance.new("TextLabel")
                    fb.Name = "_icon"
                    fb.Size = UDim2.fromOffset(18, 18)
                    fb.BackgroundTransparency = 1
                    -- v403: Animations falls back to a music note, not "A"
                    fb.Text = (tn3 == "Animations") and "♫" or string.sub(tn3, 1, 1)
                    fb.TextSize = 14
                    fb.Font = Enum.Font.GothamBold
                    fb.TextColor3 = themes[state.Current].Text
                    fb.LayoutOrder = 1
                    fb.Parent = b3
                    -- v399: no black letter stroke here either - same
                    -- outline the image icons had
                    ic3.Visible = false
                end
            end
        end)
    end)
    -- v403: Animations icon second pass - if the main id 404ed (the
    -- letter fallback hid the icon), walk the candidates and take the
    -- first one that loads; if all fail the music note stays
    pcall(function()
        local b3 = state.Buttons.Animations
        local ic3 = b3 and b3:FindFirstChildOfClass("ImageLabel")
        if not (b3 and ic3) or ic3.Visible then return end
        for _, cand in ipairs({ "rbxassetid://7733989004", "rbxassetid://7733969647", "rbxassetid://7733655755" }) do
            local st2 = nil
            pcall(function()
                services.ContentProvider:PreloadAsync({ cand }, function(_, s2) st2 = s2 end)
            end)
            if st2 == Enum.AssetFetchStatus.Success then
                ic3.Image = cand
                ic3.Visible = true
                local fbL = b3:FindFirstChild("_icon")
                if fbL then fbL:Destroy() end
                break
            end
        end
    end)
end)

-- v479: ESP icon resolver - runs in its OWN task.spawn now (the v403 block
-- above can stall inside PreloadAsync on some executors, which starved the
-- old nested resolver) and every engine call is pcall-guarded. Candidates
-- are real Lucide pack assets: scan / view / eye
task.spawn(function()
    local ok0, b3 = pcall(function() return state.Buttons.ESP end)
    if not ok0 or not b3 then return end
    local ic3 = b3:FindFirstChildOfClass("ImageLabel")
    if not ic3 then return end
    for _, cand in ipairs({ "rbxassetid://8997386861", "rbxassetid://7743876754", "rbxassetid://7733774602" }) do
        local okS = pcall(function()
            ic3.Image = cand
            ic3.Visible = true
        end)
        if okS then
            local t0 = os.clock()
            while os.clock() - t0 < 6 do
                local okL, loaded = pcall(function() return ic3.IsLoaded end)
                if okL and loaded then
                    local fbL = b3:FindFirstChild("_icon")
                    if fbL then fbL:Destroy() end
                    return
                end
                task.wait(0.25)
            end
        end
    end
    pcall(function()
        ic3.Visible = false
        if not b3:FindFirstChild("_icon") then
            local fb = Instance.new("TextLabel")
            fb.Name = "_icon"
            fb.Size = UDim2.fromOffset(18, 18)
            fb.BackgroundTransparency = 1
            fb.Text = "E"
            fb.TextSize = 14
            fb.Font = Enum.Font.GothamBold
            fb.TextColor3 = themes[state.Current].Text
            fb.LayoutOrder = 1
            fb.Parent = b3
        end
    end)
end)

local _tabDescriptions = {
    Combat = "Silent aim, camlock and hitbox",
    Rage = "Orbit, Resolver, Wall Bang, hitbox expander",
    Shop = "Buy guns and auto buy after death",
    Visuals = "Hit sounds, hit effect color, world visuals",
    ESP = "ESP boxes and damage indicators",
    SkyBox = "Fog, custom sky, contrast",
    Misc = "Speed, jump, spider, anti stomp",
    Whitelist = "Whitelist and priority players",
    ["Skin Changer"] = "Headless, Korblox, hide accessories and per-weapon skins",
    avatar = "Apply a public avatar visually by nickname with preview",
    Theme = "Accent color for the interface",
    Settings = "Menu keybind",
    Configs = "Save and load your setup",
    Session = "Live stats, protections and event log",
    Animations = "Dance emotes and your own animation IDs",
}

-- v225: page render goes through the storm guard too - the checkbox/slider
-- factories showed up in the C stack overflow traces while a render was
-- running under a saturated C stack
do
    local _showPageImpl = _showPage
    _showPageFn = function(tab)
        local _stE = __ctnEnv.CTN_STORM_GET()
        if _stE and os.clock() < (_stE.t or 0) then return end
        local _okP, _errP = pcall(_showPageImpl, tab)
        if not _okP then
            local _scMsg = tostring(_errP)
            if _scMsg:find("stack overflow", 1, true) then
                state._sfyStorm(_scMsg)
            else
                VAVILON_LOG("[Vavilon] page render error:", _scMsg)
            end
        end
    end
end

local _tabLblW = function(name)
    local okW, wW = pcall(function()
        return game:GetService("TextService"):GetTextSize(string.upper(name), 12, Enum.Font.GothamBold, Vector2.new(500, 20)).X
    end)
    return okW and wW or (string.len(string.upper(name)) * 9)
end
for _tabIdx, tabName in ipairs(_tabList) do
    local btn = Instance.new("TextButton")
    btn.Name = tabName .. "_btn"
    btn.LayoutOrder = _tabIdx
    btn.Size = UDim2.new(1, 0, 0, 34)
    -- v417: chips got a REAL fill so the black outline reads on the dark
    -- content - v416 used a fill almost identical to the background and the
    -- stroke disappeared into it
    btn.BackgroundColor3 = Color3.fromRGB(38, 38, 46)
    btn.BackgroundTransparency = 0.25
    btn.BorderSizePixel = 0
    btn.Text = ""
    btn.TextColor3 = themes["Dark"].Text
    btn.Font = Enum.Font.GothamBold
    btn.TextSize = 12
    btn.Parent = _tabRow
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 8)
    do
        local _btnStroke = Instance.new("UIStroke")
        -- v410: thin black outline on every tab chip - the theme-styled
        -- Outline color was too dark to see on the sidebar. NOT in
        -- state.Elements, so a theme switch keeps it gray. UIStroke rides
        -- the button frame, so it stretches with the hover slide-out
        -- automatically; hover brightens it below.
        _btnStroke.Color = Color3.fromRGB(12, 12, 14)
        _btnStroke.Thickness = 1
        _btnStroke.Transparency = 0
        _btnStroke.Parent = btn
    end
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
    _btnIcon.Size = UDim2.fromOffset(14, 14)
    -- v472: fallback icon - a missing entry here used to kill the whole
    -- script with "ContentId expected, got nil"
    _btnIcon.Image = _tabIcons[tabName] or "rbxassetid://7733774602"
    _btnIcon.ImageColor3 = themes["Dark"].Text
    _btnIcon.ZIndex = 6
    _btnIcon.LayoutOrder = 1
    _btnIcon.Parent = btn
    -- v399: no UIStroke on tab icons - it traced a black ring around the
    -- glyph (clearly visible on the selected tab chip)
    local _btnLbl = Instance.new("TextLabel")
    _btnLbl.Name = "_lbl"    _btnLbl.BackgroundTransparency = 1
    _btnLbl.Size = UDim2.new(0, 0, 1, 0)
    _btnLbl.AutomaticSize = Enum.AutomaticSize.X
    _btnLbl.Text = string.upper(tabName)
    _btnLbl.TextColor3 = themes["Dark"].Text
    _btnLbl.Font = Enum.Font.GothamBold
    _btnLbl.TextSize = 12
    _btnLbl.ZIndex = 6
    _btnLbl.LayoutOrder = 2
    _btnLbl.Parent = btn
    -- v302: accent indicator on the active tab
    local _btnBar = Instance.new("Frame")
    _btnBar.Name = "_tabbar"
    _btnBar.Size = UDim2.new(0, 3, 1, 0)
    _btnBar.Position = UDim2.new(0, 0, 0, 0)
    _btnBar.BackgroundColor3 = themes["Dark"].Accent
    _btnBar.BackgroundTransparency = 1
    _btnBar.BorderSizePixel = 0
    _btnBar.ZIndex = 6
    -- v320: the strip on tabs is gone
    _btnBar.Visible = false
    _btnBar.Parent = btn
    Instance.new("UICorner", _btnBar).CornerRadius = UDim.new(1, 0)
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
    pTitle.Size = UDim2.new(1, 0, 0, 32)
    pTitle.BackgroundTransparency = 1
    pTitle.Text = string.upper(tabName)
    pTitle.TextColor3 = themes["Dark"].Text
    pTitle.Font = Enum.Font.GothamBold
    pTitle.TextSize = 22
    pTitle.TextXAlignment = Enum.TextXAlignment.Left
    pTitle.Parent = page

    local pDesc = Instance.new("TextLabel")
    pDesc.Name = "_pageDesc"
    pDesc.Size = UDim2.new(1, 0, 0, 16)
    pDesc.Position = UDim2.new(0, 0, 0, 30)
    pDesc.BackgroundTransparency = 1
    pDesc.Text = _tabDescriptions[tabName] or ""
    pDesc.TextColor3 = Color3.fromRGB(140, 140, 150)
    pDesc.Font = Enum.Font.Gotham
    pDesc.TextSize = 12
    pDesc.TextXAlignment = Enum.TextXAlignment.Left
    pDesc.Parent = page
    do
        local pUnd = Instance.new("Frame")
        pUnd.Name = "_pageUnder"
        pUnd.Size = UDim2.new(0, 46, 0, 2)
        pUnd.Position = UDim2.new(0, 0, 0, 48)
        pUnd.BackgroundColor3 = themes["Dark"].Accent
        pUnd.BackgroundTransparency = 0.2
        pUnd.BorderSizePixel = 0
        pUnd.Parent = page
        Instance.new("UICorner", pUnd).CornerRadius = UDim.new(1, 0)
        table.insert(state.Elements, { type = "accentline", label = pUnd })
    end
    table.insert(state.Elements, { type = "text", label = pDesc })

        local panel = _buildPageContent(page, tabName)

    -- v201: hover glow + click ripple on tab buttons
    btn.MouseEnter:Connect(function()
        _playHover()
        pcall(function()
            if state.CurrentTab == tabName then return end
            services.TweenService:Create(btn, TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 0.15, BackgroundColor3 = Color3.fromRGB(70, 70, 80) }):Play()
            services.TweenService:Create(_btnLbl, TweenInfo.new(0.15), { TextColor3 = Color3.fromRGB(255, 255, 255) }):Play()
            services.TweenService:Create(_btnIcon, TweenInfo.new(0.15), { ImageColor3 = Color3.fromRGB(255, 255, 255) }):Play()
            services.TweenService:Create(_btnStroke, TweenInfo.new(0.15), { Color = Color3.fromRGB(12, 12, 14), Thickness = state.CurrentTab == tabName and 1.5 or 1.3 }):Play()
        end)
        -- v319: slide THIS tab's name out on hover (selected tab stays out)
        pcall(function()
            if state._railMode then
                services.TweenService:Create(btn, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = UDim2.new(0, 40 + (state._tabIconSz or 16) + _tabLblW(tabName), 0, 40) }):Play()
                local _hlbl = btn:FindFirstChild("_lbl")
                if _hlbl then _hlbl.Visible = true end
            end
        end)
    end)
    btn.MouseLeave:Connect(function()
        pcall(function()
            if state.CurrentTab == tabName then return end
            services.TweenService:Create(btn, TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 0.25, BackgroundColor3 = Color3.fromRGB(38, 38, 46) }):Play()
            services.TweenService:Create(_btnLbl, TweenInfo.new(0.15), { TextColor3 = themes[state.Current].Text }):Play()
            services.TweenService:Create(_btnIcon, TweenInfo.new(0.15), { ImageColor3 = themes[state.Current].Text }):Play()
            services.TweenService:Create(_btnStroke, TweenInfo.new(0.15), { Color = Color3.fromRGB(12, 12, 14), Thickness = 1 }):Play()
        end)
        pcall(function()
            -- v574: the selected tab keeps its slide-out on mouse leave
            if state._railMode and state.CurrentTab ~= tabName then
                services.TweenService:Create(btn, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = UDim2.new(0, 24 + (state._tabIconSz or 16), 0, 40) }):Play()
                local _hlbl = btn:FindFirstChild("_lbl")
                if _hlbl then _hlbl.Visible = false end
            end
        end)
    end)
    btn.MouseButton1Click:Connect(function()
        if state.CurrentTab == tabName then return end
        _playClick()
        -- v317: no ripple on tabs - it clipped the button and covered the label
        _showPage(tabName)
    end)
end

-- v207: tabs layout switcher - Side (classic left sidebar) or Top (horizontal bar)
state._applyTabLayout = function(mode)
    local top = (mode == "Top")
    if top then
        -- v419: Top mode now renders the SAME 40x40 icon chips with hover
        -- slide-out names as the Side dock - the old top bar sized every
        -- button from its label length, so long names wrapped ("SESSI/TINGS")
        -- and the row overflowed. Only the dock position differs (top).
        state._railMode = true
        _sidebar.Position = UDim2.new(0, 10, 0, 42)
        _sidebar.Size = UDim2.new(1, -20, 0, 56)
        _sidebar.BackgroundTransparency = 1
        local _sbSt = _sidebar:FindFirstChildOfClass("UIStroke")
        if _sbSt then _sbSt.Transparency = 1 end
        _sidebarLine.Visible = false
        _tabRow.Position = UDim2.new(0, 6, 0, 6)
        _tabRow.Size = UDim2.new(1, -12, 0, 44)
        _tabRow.ScrollBarThickness = 0
        _tabRow.AutomaticCanvasSize = Enum.AutomaticSize.X
        _tabRow.CanvasSize = UDim2.new(0, 0, 0, 0)
        _tabRow.ScrollingDirection = Enum.ScrollingDirection.X
        _tabLayout.FillDirection = Enum.FillDirection.Horizontal
        _tabLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
        _tabLayout.VerticalAlignment = Enum.VerticalAlignment.Center
        _tabRowPad.PaddingBottom = UDim.new(0, 0)
        _content.Size = UDim2.new(1, -24, 1, -128)
        _content.Position = UDim2.new(0, 12, 0, 106)
        _title.Text = "VAVILON"
        _title.TextSize = 18
        _brandTag.Visible = true
        pcall(function() state._searchBtn.Position = UDim2.new(1, -34, 0, 8) end)
    else
        -- v305: Side mode is a compact ICON RAIL - 60px icon strip that
        -- smoothly expands to 176px on hover, sliding the tab names out;
        -- the selected tab keeps its name in a chip while collapsed
        -- v322: icon-only dock - the name slides out on hover again,
        -- the selected tab keeps its name out (rail sync)
        state._railMode = true
        _sidebar.Position = UDim2.new(0, 10, 1, -66)
        _sidebar.Size = UDim2.new(1, -20, 0, 56)
        -- v404: the dock panel is GONE - tabs float as icon chips with
        -- their own outline, names still slide out on hover
        _sidebar.BackgroundTransparency = 1
        local _sbSt = _sidebar:FindFirstChildOfClass("UIStroke")
        if _sbSt then _sbSt.Transparency = 1 end
        _sidebarLine.Visible = false
        _title.Text = "VAVILON"
        _title.TextSize = 18
        _brandTag.Visible = true
        pcall(function() state._searchBtn.Position = UDim2.new(1, -34, 0, 8) end)
        _tabRow.Position = UDim2.new(0, 6, 0, 6)
        _tabRow.Size = UDim2.new(1, -12, 0, 44)
        _tabRow.ScrollBarThickness = 0
        _tabRow.AutomaticCanvasSize = Enum.AutomaticSize.X
        _tabRow.CanvasSize = UDim2.new(0, 0, 0, 0)
        _tabRow.ScrollingDirection = Enum.ScrollingDirection.X
        _tabLayout.FillDirection = Enum.FillDirection.Horizontal
        _tabLayout.Padding = UDim.new(0, 6)
        _tabLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
        _tabLayout.VerticalAlignment = Enum.VerticalAlignment.Center
        _tabRowPad.PaddingBottom = UDim.new(0, 0)
        _content.Size = UDim2.new(1, -24, 1, -128)
        _content.Position = UDim2.new(0, 12, 0, 50)
    end
    pcall(function()
        -- v314: the sidebar became a bottom dock, so the avatar and the
        -- nickname moved into the topbar next to the hide button
        _footerAvatar.Size = UDim2.fromOffset(30, 30)
        _footerAvatar.Position = UDim2.new(1, -124, 0, 6)
        _footerAvatar.Parent = state._topbar or _main
        _footerAvatar.ZIndex = 10
        _footerAvatar.Visible = true
        _footerName.Size = UDim2.new(0, 110, 1, 0)
        _footerName.Position = UDim2.new(1, -240, 0, 0)
        _footerName.TextXAlignment = Enum.TextXAlignment.Right
        _footerName.Parent = state._topbar or _main
        _footerName.ZIndex = 10
        _footerName.Visible = true
        if state._statsLineRef then state._statsLineRef.Visible = false end
    end)
    _tabLayout.Padding = top and UDim.new(0, 8) or UDim.new(0, 6)
    for _atli, _atlName in ipairs(_tabList) do
        local btn = state.Buttons[_atlName]
        if btn then
            -- v419: one chip style for BOTH layouts (Side dock and Top bar)
            -- v322: 40x40 icon square - the label slides out on hover
            -- (selected tab stays expanded via rail sync)
            btn.AutomaticSize = Enum.AutomaticSize.None
            btn.Size = UDim2.new(0, 40, 0, 40)
            btn.ClipsDescendants = true
            -- v467: labels are HIDDEN, not clipped - Visible=false means
            -- nothing can ever peek out of a collapsed chip
            local lbl = btn:FindFirstChild("_lbl")
            if lbl then lbl.Visible = false end
            btn.Size = UDim2.new(0, 24 + (state._tabIconSz or 16), 0, 40)
            local ic = btn:FindFirstChildOfClass("ImageLabel")
            if ic then ic.Size = UDim2.fromOffset(16, 16) end
            local lay = btn:FindFirstChildWhichIsA("UIListLayout")
            if lay then
                lay.HorizontalAlignment = Enum.HorizontalAlignment.Left
                -- v463: the label starts AFTER the collapsed chip edge - the
                -- old x=40 layout let 1-2px of letters peek at some window
                -- heights once the icon scale kicked in
                lay.Padding = UDim.new(0, 16)
            end
            local pad = btn:FindFirstChildWhichIsA("UIPadding")
            if pad then pad.PaddingLeft = UDim.new(0, 12) end
        end
    end
    if state.CurrentTab then pcall(_showPage, state.CurrentTab) end
    if state._syncTabIconScale then pcall(state._syncTabIconScale) end
end

-- v378: tab icons scale with the window so stretching the menu keeps them in proportion
state._syncTabIconScale = function()
    pcall(function()
        local h = _main.AbsoluteSize.Y
        local s = math.clamp(h / 640, 0.85, 1.6)
        local sz = math.floor(16 * s + 0.5)
        state._tabIconSz = sz
        for _, b in pairs(state.Buttons) do
            if b and b.Parent then
                local ic = b:FindFirstChildOfClass("ImageLabel")
                if ic then ic.Size = UDim2.fromOffset(sz, sz) end
                local fb = b:FindFirstChild("_icon")
                if fb and fb:IsA("TextLabel") then
                    fb.Size = UDim2.fromOffset(sz, sz)
                    fb.TextSize = math.floor(14 * s + 0.5)
                end
            end
        end
        pcall(function() if state._railTabSync then state._railTabSync() end end)
    end)
end
table.insert(state.Connections, _main:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
    pcall(function() state._syncTabIconScale() end)
end))
pcall(function() state._applyTabLayout(settings.Misc.TabsLayout == "Top" and "Top" or "Side") end)

-- =====================================================================
-- v305: EXPANDABLE RAIL - collapsed 60px icon strip; hovering the rail
-- smoothly slides it out to 176px revealing the tab names. The selected
-- tab keeps its name visible in a floating chip even while collapsed;
-- the chip moves to the new tab on every switch and disappears only
-- when the rail is expanded or the Top layout is used.
-- =====================================================================
do
    -- v306: per-tab slide-out sync - the SELECTED tab keeps its name out,
    -- every other tab collapses back to its icon
    state._railTabSync = function()
        pcall(function()
            if not state._railMode then return end
            for tn, b in pairs(state.Buttons) do
                if b and b.Parent then
                    -- v574: the selected tab stays slid out with its name
                    -- visible; every other tab collapses back to its icon
                    local iconW = (state._tabIconSz or 16)
                    local sel = (tn == state.CurrentTab)
                    local w = sel and (40 + iconW + _tabLblW(tn)) or (24 + iconW)
                    local lbl = b:FindFirstChild("_lbl")
                    if lbl then lbl.Visible = sel end
                    if math.abs(b.Size.X.Offset - w) > 1 then
                        services.TweenService:Create(b, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = UDim2.new(0, w, 0, 40) }):Play()
                    end
                end
            end
        end)
    end
    pcall(function() if state._railTabSync then state._railTabSync() end end)
end
pcall(function()
    for tn, tb in pairs(state.Buttons) do
        local tbar = tb:FindFirstChild("_tabbar")
        if tbar then tbar.BackgroundTransparency = (tn == state.CurrentTab) and 0.1 or 1 end
    end
end)

-- v201: welcome feedback once the whole UI is up
pcall(function()
    if state._toast then
        state._toast("Vavilon " .. tostring(state.Version) .. " loaded", themes[state.Current].Accent)
        task.delay(0.4, function()
            pcall(function() if state._toast then state._toast("Menu key: " .. tostring(settings.MenuKey), themes[state.Current].AccentLight) end end)
        end)
    end
end)

-- =====================================================================
-- v391: GAME SELECT RESTORED - the start popup stays. The profile is
-- still auto-detected from the place id first; an unknown game never
-- reaches this point (the script exits above and loads nothing). The
-- card pick applies the profile and loads the HC layer, exactly like
-- before v390. The Settings dropdown stays removed.
-- =====================================================================
-- =====================================================================
-- v303: FIRST-INJECT GAME SELECT - Da Hood / Hood Customs. Shown once
-- per executor session (VAVILON_GAME_SEEN); re-injects skip it. The
-- card of the detected place is pre-highlighted; picking a card applies
-- the game profile live. (v390: the Settings dropdown is gone - the profile is auto-detected and cannot be mis-picked mid-game.)
-- =====================================================================
do
    local _seen = type(getgenv) == "function" and getgenv().VAVILON_GAME_SEEN
    local _stGS = __ctnEnv.CTN_STORM_GET()
    if (_seen ~= true) and not (_stGS and os.clock() < (_stGS.t or 0)) then
        -- v305: the main menu stays hidden until a game is picked
        state._gameSelectOpen = true
        pcall(function() _main.Visible = false end)
        local _gs = Instance.new("Frame")
        _gs.Name = "_gameSelect"
        _gs.Size = UDim2.fromScale(1, 1)
        _gs.BackgroundColor3 = Color3.fromRGB(8, 8, 10)
        _gs.BackgroundTransparency = 1
        _gs.BorderSizePixel = 0
        _gs.ZIndex = 200
        _gs.Parent = ScreenGui
        local _gcard = Instance.new("Frame")
        _gcard.Size = UDim2.fromOffset(504, 262)
        _gcard.Position = UDim2.fromScale(0.5, 0.5)
        _gcard.AnchorPoint = Vector2.new(0.5, 0.5)
        _gcard.BackgroundColor3 = themes[state.Current].Main
        _gcard.BorderSizePixel = 0
        _gcard.ZIndex = 201
        _gcard.Parent = _gs
        Instance.new("UICorner", _gcard).CornerRadius = UDim.new(0, 12)
        local _gst = Instance.new("UIStroke")
        _gst.Color = themes[state.Current].Accent
        _gst.Thickness = 1
        _gst.Transparency = 0.55
        _gst.ZIndex = 201
        _gst.Parent = _gcard
        -- v552: a V mark instead of the VAVILON title - no version text on
        -- the game select card. v554: wider ornament badge. v557: the white
        -- accent square behind the V is back inside the ornament pill
        -- (children reuse _gttl - 200-local cap)
        _gst = Instance.new("Frame")
        _gst.Size = UDim2.fromOffset(132, 30)
        _gst.Position = UDim2.new(0, 18, 0, 12)
        _gst.BackgroundColor3 = themes[state.Current].Panel
        _gst.BorderSizePixel = 0
        _gst.ZIndex = 202
        _gst.Parent = _gcard
        Instance.new("UICorner", _gst).CornerRadius = UDim.new(0, 8)
        _gttl = Instance.new("UIStroke")
        _gttl.Color = themes[state.Current].Accent
        _gttl.Thickness = 1
        _gttl.Transparency = 0.35
        _gttl.ZIndex = 202
        _gttl.Parent = _gst
        _gttl = Instance.new("Frame")
        _gttl.Size = UDim2.fromOffset(24, 1)
        _gttl.AnchorPoint = Vector2.new(0, 0.5)
        _gttl.Position = UDim2.new(0, 12, 0.5, 0)
        _gttl.BackgroundColor3 = themes[state.Current].Accent
        _gttl.BackgroundTransparency = 0.5
        _gttl.BorderSizePixel = 0
        _gttl.ZIndex = 203
        _gttl.Parent = _gst
        _gttl = Instance.new("Frame")
        _gttl.Size = UDim2.fromOffset(5, 5)
        _gttl.AnchorPoint = Vector2.new(0.5, 0.5)
        _gttl.Position = UDim2.new(0, 40, 0.5, 0)
        _gttl.Rotation = 45
        _gttl.BackgroundColor3 = themes[state.Current].Accent
        _gttl.BackgroundTransparency = 0.25
        _gttl.BorderSizePixel = 0
        _gttl.ZIndex = 203
        _gttl.Parent = _gst
        _gttl = Instance.new("Frame")
        _gttl.Size = UDim2.fromOffset(5, 5)
        _gttl.AnchorPoint = Vector2.new(0.5, 0.5)
        _gttl.Position = UDim2.new(1, -40, 0.5, 0)
        _gttl.Rotation = 45
        _gttl.BackgroundColor3 = themes[state.Current].Accent
        _gttl.BackgroundTransparency = 0.25
        _gttl.BorderSizePixel = 0
        _gttl.ZIndex = 203
        _gttl.Parent = _gst
        _gttl = Instance.new("Frame")
        _gttl.Size = UDim2.fromOffset(24, 1)
        _gttl.AnchorPoint = Vector2.new(1, 0.5)
        _gttl.Position = UDim2.new(1, -12, 0.5, 0)
        _gttl.BackgroundColor3 = themes[state.Current].Accent
        _gttl.BackgroundTransparency = 0.5
        _gttl.BorderSizePixel = 0
        _gttl.ZIndex = 203
        _gttl.Parent = _gst
        -- v557: the white square behind the V is back (v552 style) inside
        -- the ornament badge - accent square with a dark V on it
        _gttl = Instance.new("Frame")
        _gttl.Size = UDim2.fromOffset(24, 24)
        _gttl.AnchorPoint = Vector2.new(0.5, 0.5)
        _gttl.Position = UDim2.new(0.5, 0, 0.5, 0)
        _gttl.BackgroundColor3 = themes[state.Current].Accent
        _gttl.BorderSizePixel = 0
        _gttl.ZIndex = 203
        _gttl.Parent = _gst
        Instance.new("UICorner", _gttl).CornerRadius = UDim.new(0, 6)
        _gttl = Instance.new("TextLabel")
        _gttl.Size = UDim2.new(1, 0, 1, 0)
        _gttl.BackgroundTransparency = 1
        _gttl.Text = "V"
        _gttl.TextColor3 = Color3.fromRGB(15, 15, 18)
        _gttl.Font = Enum.Font.GothamBold
        _gttl.TextSize = 15
        _gttl.ZIndex = 204
        _gttl.Parent = _gst
        local _gsub = Instance.new("TextLabel")
        _gsub.Size = UDim2.new(1, -28, 0, 16)
        _gsub.Position = UDim2.new(0, 18, 0, 50)
        _gsub.BackgroundTransparency = 1
        _gsub.Text = "Select your game - the profile adapts the remote setup"
        _gsub.TextColor3 = themes[state.Current].Text
        _gsub.Font = Enum.Font.Gotham
        _gsub.TextSize = 12
        _gsub.TextXAlignment = Enum.TextXAlignment.Left
        _gsub.ZIndex = 202
        _gsub.Parent = _gcard
        -- v552: semi-transparent credit in the bottom-right corner, under
        -- the game cards, styled like the menu's version tag (_gst reused)
        _gst = Instance.new("TextLabel")
        _gst.Size = UDim2.fromOffset(180, 14)
        _gst.AnchorPoint = Vector2.new(1, 1)
        _gst.Position = UDim2.new(1, -18, 1, -12)
        _gst.BackgroundTransparency = 1
        _gst.Text = "MadeByVibeRonix"
        _gst.TextColor3 = themes[state.Current].Text
        _gst.TextTransparency = 0.45
        _gst.Font = Enum.Font.Gotham
        _gst.TextSize = 10
        _gst.TextXAlignment = Enum.TextXAlignment.Right
        _gst.ZIndex = 202
        _gst.Parent = _gcard
        local _picked = false
        -- v304: real assets only - ids from the proven old tab icon set
        local _gameIcons = {
            -- v312: target = Da Hood, shield = Hood Customs
            DaHood = "rbxassetid://7743872758",
            HoodCustoms = "rbxassetid://7734056411",
        }
        task.spawn(function()
            pcall(function() services.ContentProvider:PreloadAsync({ _gameIcons.DaHood, _gameIcons.HoodCustoms, "rbxassetid://7743876054" }) end)
        end)
        -- v524: a Da Hood copy gets its OWN card first - "Da Hood COPY"
        -- with its own icon and the copy's place id, pre-highlighted
        local _cards = { { gid = "DaHood" }, { gid = "HoodCustoms" } }
        if state._isCopy then
            table.insert(_cards, 1, { gid = "DaHood", copy = true })
        end
        _gcard.Size = UDim2.fromOffset(504 + (#_cards - 2) * 236, 262)
        for ci, _cd in ipairs(_cards) do
            local gid = _cd.gid
            local gdef = state.GameProfiles[gid]
            local _hl = _cd.copy or (state.GameProfile == gid and not state._isCopy)
            local card = Instance.new("TextButton")
            card.Size = UDim2.fromOffset(216, 148)
            card.Position = UDim2.new(0, 26 + (ci - 1) * 236, 0, 80)
            card.BackgroundColor3 = themes[state.Current].Panel
            card.BorderSizePixel = 0
            card.Text = ""
            card.AutoButtonColor = false
            card.ZIndex = 202
            card.Parent = _gcard
            Instance.new("UICorner", card).CornerRadius = UDim.new(0, 12)
            local cst = Instance.new("UIStroke")
            cst.Color = themes[state.Current].Accent
            cst.Thickness = _hl and 2 or 1
            cst.Transparency = _hl and 0.05 or 0.8
            cst.ZIndex = 203
            cst.Parent = card
            local gIco = Instance.new("ImageLabel")
            gIco.Size = UDim2.fromOffset(44, 44)
            gIco.Position = UDim2.new(0.5, -22, 0, 18)
            gIco.BackgroundTransparency = 1
            gIco.Image = _cd.copy and "rbxassetid://7743876054" or _gameIcons[gid]
            gIco.ImageColor3 = themes[state.Current].Text
            gIco.ZIndex = 203
            gIco.Parent = card
            local gName = Instance.new("TextLabel")
            gName.Size = UDim2.new(1, -16, 0, 20)
            gName.Position = UDim2.new(0, 8, 0, 68)
            gName.BackgroundTransparency = 1
            gName.Text = _cd.copy and "Da Hood COPY" or gdef.name
            gName.TextColor3 = themes[state.Current].Text
            gName.Font = Enum.Font.GothamBold
            gName.TextSize = 16
            gName.ZIndex = 203
            gName.Parent = card
            local gSub = Instance.new("TextLabel")
            gSub.Size = UDim2.new(1, -16, 0, 16)
            gSub.Position = UDim2.new(0, 8, 0, 90)
            gSub.BackgroundTransparency = 1
            if _cd.copy then
                gSub.Text = "Copy - place " .. tostring(game.PlaceId)
            else
                gSub.Text = _hl and ("Detected (place " .. tostring(game.PlaceId) .. ")") or "Place " .. tostring(gdef.place)
            end
            gSub.TextColor3 = _hl and themes[state.Current].Accent or Color3.fromRGB(140, 140, 150)
            gSub.Font = Enum.Font.Gotham
            gSub.TextSize = 11
            gSub.ZIndex = 203
            gSub.Parent = card
            card.MouseEnter:Connect(function()
                _playHover()
                pcall(function()
                    services.TweenService:Create(card, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundColor3 = themes[state.Current].AccentLight }):Play()
                end)
            end)
            card.MouseLeave:Connect(function()
                pcall(function()
                    services.TweenService:Create(card, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundColor3 = themes[state.Current].Panel }):Play()
                end)
            end)
            card.MouseButton1Click:Connect(function()
                if _picked then return end
                _picked = true
                _playClick()
                state._applyGameProfile(gid)
                pcall(function() state._loadHcLayer() end)
                state._gameSelectOpen = false
                pcall(function() _main.Visible = true end)
                pcall(function() if state._uiPop then state._uiPop() end end)
                pcall(function()
                    if type(getgenv) == "function" then getgenv().VAVILON_GAME_SEEN = true end
                end)
                pcall(function()
                    services.TweenService:Create(_gs, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 1 }):Play()
                    services.TweenService:Create(_gcard, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 1 }):Play()
                end)
                task.delay(0.22, function() pcall(function() _gs:Destroy() end) end)
            end)
        end
    else
        -- v403: a re-inject skips this popup (VAVILON_GAME_SEEN) - the card
        -- click was the ONLY place that loaded the HC layer, so every
        -- re-inject ran with no layer and a dead silent aim
        pcall(function() state._loadHcLayer() end)
    end
end

table.insert(state.Connections, services.RunService.RenderStepped:Connect(CTN_NO_VIRTUALIZE(function()
    if settings.Silent.Enabled then services._pcall(_silentTrack) end
    _updateFovCircle()
end)))

-- v526: copies-only hookless silent. The namecall hook is exactly what the
-- copy's protection detects, so with Hookless on the script sends its own
-- UpdateMousePos packets at the silent target: the server registers the shot
-- at the last aim point it received and no hookmetamethod is ever installed.
-- Da Hood and Hood Customs never run this loop.
if state._isCopy then
    -- v541: silent auto-detect. One run per enable: the engine measures
    -- off-aim hits for packets (hookless) first, then for the mouse index
    -- hook. A mechanism landing >=50% of off-aim shots is locked in; if none
    -- steers bullets the silent section becomes Unsupported - camlock is the
    -- way to aim in this copy. Da Hood and Hood Customs never run this.
    state._siStart = function()
        if state._unhookIndex then pcall(state._unhookIndex) end
        state._indexHookActive = false
        if state._siStatic and not state._siHasPackets and state._siHasMouse then
            settings.Silent.Hookless = false
            state._indexHookPending = true
            state._siPhase = "index"
        elseif state._siStatic and not state._siHasPackets and not state._siHasMouse and state._siHasLoc then
            settings.Silent.Hookless = false
            if state._locInstall and state._locInstall() then
                state._siPhase = "location"
            else
                state._siPhase = nil
                state._siFail("install")
                return
            end
        else
            settings.Silent.Hookless = true
            state._siPhase = "packets"
        end
        state._siShots, state._siHits, state._siShotAt = 0, 0, nil
        state._siTotalShots = 0
        state._siPhaseStart = os.clock()
        pcall(function() VAVILON_LOG("[Vavilon] silent detect: testing " .. tostring(state._siPhase) .. " - shoot at players while AIMING AWAY, silent must be active") end)
    end
    state._siFail = function(_why)
        state._siPhase = nil
        settings.Silent.Enabled = false
        settings.Silent.Hookless = false
        pcall(function() if state._unhookIndex then state._unhookIndex() end end)
        pcall(state._locUninstall)
        -- v553: 0 measured shots = the test never ran, not a verdict. Only a
        -- run with real off-aim shots that never land proves Unsupported.
        if _why ~= "install" and (state._siTotalShots or 0) == 0 then
            state._siUnsupported = false
            pcall(function() VAVILON_LOG("[Vavilon] silent detect: inconclusive - 0 testable shots this run (tgt=none means no silent target in FOV). Toggle Silent again, stand NEAR players and shoot while AIMING AWAY") end)
            if state._toast then state._toast("Silent detect inconclusive - shoot near players while aiming away, then toggle Silent again", themes[state.Current].Accent) end
            return
        end
        state._siUnsupported = true
        pcall(function() VAVILON_LOG("[Vavilon] silent detect: no mechanism steers bullets here - silent Unsupported, use camlock") end)
        if state._toast then state._toast("Silent unsupported in this game - use camlock", themes[state.Current].Accent) end
        task.defer(function() if _showPageFn and state.CurrentTab then pcall(_showPageFn, state.CurrentTab) end end)
    end
    state._siNext = function(_curSI)
        if state._siPhase ~= _curSI then return end
        local _nxt = nil
        if _curSI == "packets" then
            if state._siStatic and not state._siHasMouse and state._siHasLoc then _nxt = "location"
            elseif not (state._siStatic and not state._siHasMouse) then _nxt = "index" end
        elseif _curSI == "index" then
            _nxt = "location"
        end
        if _nxt == "index" then
            settings.Silent.Hookless = false
            state._indexHookPending = true
            state._siPhase = "index"
            state._siShots, state._siHits, state._siShotAt = 0, 0, nil
            state._siPhaseStart = os.clock()
            pcall(function() VAVILON_LOG("[Vavilon] silent detect: packets failed, testing mouse index hook") end)
        elseif _nxt == "location" then
            if _curSI == "packets" then settings.Silent.Hookless = false end
            local _okL = state._locInstall and state._locInstall() or false
            if _okL then
                state._siPhase = "location"
                state._siShots, state._siHits, state._siShotAt = 0, 0, nil
                state._siPhaseStart = os.clock()
                pcall(function() VAVILON_LOG("[Vavilon] silent detect: '" .. tostring(_curSI) .. "' failed, testing GetMouseLocation hook") end)
            else
                state._siFail("install")
            end
        else
            state._siFail()
        end
    end
    state._siLock = function(_nameSI)
        state._siPhase = nil
        state._siUnsupported = false
        if _nameSI == "packets" then settings.Silent.Hookless = true end
        pcall(function() VAVILON_LOG("[Vavilon] silent detect: '" .. _nameSI .. "' works - silent locked to " .. _nameSI) end)
        if state._toast then state._toast("Silent works via " .. _nameSI, themes[state.Current].Accent) end
    end
    state._siShot = function()
        if not _silentOn() then return end
        local okSI, posSI = pcall(_silentAimData)
        if not okSI or not posSI or posSI.X ~= posSI.X then return end
        if not state._myShotTgt then return end
        local camSI = workspace.CurrentCamera
        if not camSI then return end
        local _dSI = posSI - camSI.CFrame.Position
        if _dSI.Magnitude < 1 then return end
        if _dSI.Unit:Dot(camSI.CFrame.LookVector) < 0.978 then
            state._siShots = (state._siShots or 0) + 1
            state._siTotalShots = (state._siTotalShots or 0) + 1
            state._siShotAt = os.clock()
        end
    end
    state._siHit = function(plrSI, nowSI)
        if not state._siPhase then return end
        if not state._siShotAt or (nowSI - state._siShotAt) > 1.0 then return end
        if not state._myShotTgt or state._myShotTgt ~= plrSI then return end
        state._siHits = (state._siHits or 0) + 1
        state._siShotAt = nil
    end
    -- v547: third mechanism - GetMouseLocation hook. Some copies compute the
    -- shot from screen-space mouse coordinates; hookfunction replaces the
    -- engine call so it reports the silent aim point projected on screen.
    state._locOrig = nil
    state._locHooked = false
    state._locInstall = function()
        if type(hookfunction) ~= "function" then return false end
        local uisL = services.UIS
        if not uisL or not uisL.GetMouseLocation then return false end
        if state._locHooked then return true end
        local _okL, _resL = pcall(hookfunction, uisL.GetMouseLocation, function(self, ...)
            if state._siPhase == "location" and _silentOn() then
                local _ok2, _pos2 = pcall(_silentAimData)
                local _cam2 = workspace.CurrentCamera
                if _ok2 and _pos2 and _pos2.X == _pos2.X and _cam2 then
                    local _ok3, _sp = pcall(function() return _cam2:WorldToViewportPoint(_pos2) end)
                    if _ok3 and _sp then
                        local _gi = services.GuiService:GetGuiInset()
                        return Vector2.new(_sp.X + _gi.X, _sp.Y + _gi.Y)
                    end
                end
            end
            return (state._locOrig or self.GetMouseLocation)(self, ...)
        end)
        if _okL and _resL then state._locOrig = state._locOrig or _resL end
        state._locHooked = _okL
        return _okL
    end
    state._locUninstall = function()
        if state._locHooked and state._locOrig then
            pcall(hookfunction, services.UIS.GetMouseLocation, state._locOrig)
        end
        state._locHooked = false
    end
    table.insert(state.Connections, services.RunService.Heartbeat:Connect(CTN_NO_VIRTUALIZE(function()
        if not state._isCopy then return end
        if state._siPhase then
            local nowSI = os.clock()
            local _elSI = nowSI - (state._siPhaseStart or nowSI)
            local _nSI = state._siShots or 0
            local _hSI = state._siHits or 0
            if _nSI >= 4 or _elSI > 20 then
                local _phSI = state._siPhase
                if _nSI >= 3 and _hSI / _nSI >= 0.5 then
                    state._siLock(_phSI)
                else
                    pcall(function() VAVILON_LOG("[Vavilon] silent detect: '" .. tostring(_phSI) .. "' failed (" .. _hSI .. "/" .. _nSI .. ")") end)
                    state._siNext(_phSI)
                end
            end
            return
        end
        if settings.Silent.Enabled and not state._siWasEnabled then
            state._siWasEnabled = true
            if state._siStatic and not state._siHasPackets and not state._siHasMouse and not state._siHasLoc then
                state._siUnsupported = true
                settings.Silent.Enabled = false
                if state._toast then state._toast("Silent unsupported in this game - use camlock", themes[state.Current].Accent) end
                task.defer(function() if _showPageFn and state.CurrentTab then pcall(_showPageFn, state.CurrentTab) end end)
            else
                state._siUnsupported = false
                state._siStart()
            end
        elseif not settings.Silent.Enabled then
            state._siWasEnabled = false
        end
    end)))
    state._hooklessNext = 0
    state._hooklessN = 0
    table.insert(state.Connections, services.RunService.Heartbeat:Connect(CTN_NO_VIRTUALIZE(function()
        if state._siUnsupported then return end
        if not settings.Silent.Hookless then return end
        if not state.GameRemote then return end
        local nowHL = os.clock()
        if nowHL < state._hooklessNext then return end
        state._hooklessNext = nowHL + 0.016
        local posHL, partHL = nil, nil
        local camlockHL = false
        if _silentOn() then
            local okHL, pHL
            okHL, pHL, partHL = pcall(_silentAimData)
            if okHL and pHL and pHL.X == pHL.X then posHL = pHL end
        elseif _Camlock.Active and _Camlock.Target then
            -- v527: camlock without hooks - feed the server the camlock aim
            -- point with the same packets, the camera path stays untouched
            local okHL, pHL, camPartHL = pcall(state._camGetVisibleHitPosition, _Camlock.Target)
            if okHL and pHL and camPartHL then
                posHL, partHL = pHL, camPartHL
                camlockHL = true
            end
        end
        if posHL then
            local _cmdHL = state._hooklessCmd or "UpdateMousePos"
            local _clHL = camlockHL and posHL or __ctnEnv.HB_CLAMP(posHL, partHL)
            pcall(function() state.GameRemote:FireServer(_cmdHL, _clHL) end)
            if (state._hooklessN or 0) < 3 then
                state._hooklessN = state._hooklessN + 1
                pcall(function() VAVILON_LOG("[Vavilon] hookless: " .. _cmdHL .. " sent " .. tostring(_clHL)) end)
            end
        end
    end)))
    -- v530: at the exact shot moment send a short 3-packet burst so our
    -- aim point is the last one the server reads when the shot registers
    state._hooklessBurst = function()
        if state._siUnsupported then return end
        if not state.GameRemote then return end
        for _bi = 0, 2 do
            task.delay(_bi * 0.02, function()
                local okB, pB, partB
                local camlockB = false
                if _silentOn() then
                    okB, pB, partB = pcall(_silentAimData)
                elseif _Camlock.Active and _Camlock.Target then
                    okB, pB, partB = pcall(state._camGetVisibleHitPosition, _Camlock.Target)
                    camlockB = true
                else
                    return
                end
                if okB and pB and pB.X == pB.X then
                    local aimB = camlockB and pB or __ctnEnv.HB_CLAMP(pB, partB)
                    pcall(function() state.GameRemote:FireServer(state._hooklessCmd or "UpdateMousePos", aimB) end)
                end
            end)
        end
    end
end

do
    local function _speedHookChar(char)
        local h = char:WaitForChild("Humanoid", 10)
        if not h then return end
        table.insert(state.Connections, h:GetPropertyChangedSignal("WalkSpeed"):Connect(CTN_NO_VIRTUALIZE(function()
            if settings.Speed.Enabled and settings.Speed.Active and h.WalkSpeed ~= settings.Speed.Value then
                h.WalkSpeed = settings.Speed.Value
            end
        end)))
        table.insert(state.Connections, h:GetPropertyChangedSignal("JumpPower"):Connect(CTN_NO_VIRTUALIZE(function()
            if settings.Jump.Enabled and settings.Jump.Active and h.JumpPower ~= settings.Jump.Value then
                h.JumpPower = settings.Jump.Value
            end
        end)))
        if settings.Speed.Enabled and settings.Speed.Active then h.WalkSpeed = settings.Speed.Value end
        if settings.Jump.Enabled and settings.Jump.Active then h.JumpPower = settings.Jump.Value end
    end
    if LocalPlayer.Character then task.spawn(_speedHookChar, LocalPlayer.Character) end
    table.insert(state.Connections, LocalPlayer.CharacterAdded:Connect(function(char) task.spawn(_speedHookChar, char) end))
end
-- v188: dual-path K.O trigger + FORCE RESET engage. The v187 test proved a
-- client-side char:Destroy() does NOT deny a stomp: F9 showed "engaged"
-- and the stomp still landed, because the server keeps its own copy of the
-- body and validates the stomp against it (SWAGMODE's leaked Destroy
-- approach is client-side only - placebo). The community-proven anti-stomp
-- is the force reset ("anti stomp (force reset)"): the instant
-- BodyEffects["K.O"] flips true we kill our own humanoid for real - for
-- our own character the humanoid state is client-simulated and replicates
-- (same as the Roblox menu reset), so the server body is dead and there is
-- nothing left to stomp. No client-side part/constraint destruction: that
-- only desynced assemblies (invisible carriers) and caused the
-- Bike/Car "HumanoidRootPart is not a valid member" error spam in F9.
-- Only ever touches the local player's own character.
        -- v409: godmode - the HRP ghost-clone trick from the leaked larptic
        -- FFA source: an invisible clone of the HumanoidRootPart becomes the
        -- PrimaryPart, the real root goes non-collidable, and a frozen core
        -- animation locks the pose. Client-side trick - same as the public
        -- FFA scripts run.
        state._godStart = function()
            -- v493: HC patched the godmode tricks - the engine never starts
            do return end
            if state._godOn then return end
            -- v413: generation token - OFF clicked during the 0.1s wait used
            -- to be swallowed (stop ran while _godOn was still false) and the
            -- start finished afterwards, leaving godmode stuck on
            state._godGen = (state._godGen or 0) + 1
            local _genG = state._godGen
            local ch = LocalPlayer.Character
            local hum = ch and ch:FindFirstChildOfClass("Humanoid")
            if not (ch and hum) or hum.Health <= 0 then return end
            -- v419: the ghost-root trick is now opt-in and OFF by default.
            -- Da Hood strips the cloned root from the character about once a
            -- second, which left PrimaryPart dangling on a destroyed part -
            -- that was the broken pose, the registration-error flood and the
            -- F9 spam. Godmode now defaults to the non-destructive state
            -- block (ragdoll / falling / physics disabled = no knockdowns).
            local _wantGhost = settings.Godmode.Ghost == true
            -- v424: the freeze anim is now the CORE of godmode (it used to be
            -- opt-in inside Ghost) and it is REWRITTEN from the working leaked
            -- ditsy HC godmode source: the old version played the track at
            -- speed 0 from the start (hence the "Length=0" F9 warning flood)
            -- and pinned the position once - the leaked source plays at NORMAL
            -- speed, then pins TimePosition = 0.1265 with AdjustSpeed(0) on
            -- EVERY Heartbeat and reloads the track whenever another animation
            -- (walk / shoot / knockdown) takes over
            state._godReloadAnim = function()
                if not state._godOn then return end
                local chA = LocalPlayer.Character
                local humA = chA and chA:FindFirstChildOfClass("Humanoid")
                if not humA then return end
                -- v425: REUSE the existing track - the v424 loop loaded a NEW
                -- track on every game animation and blew the 64-track limit
                local tr = state._godTrack
                if not (tr and tr.Parent) then
                    -- v425: a failed asset must not be retried every 0.25s -
                    -- back off 10s after an engine load failure
                    if os.clock() < (state._godAssetNext or 0) then return end
                    -- v432: the leaked ditsy freeze id 70883871260184 belongs
                    -- to ANOTHER place owner - in Hood Customs the engine
                    -- prints "Failed to load animation" on every retry. The
                    -- freeze anim is now the DEFAULT Roblox emote Dance 1
                    -- (507771019) - the only Roblox-made animations that load
                    -- without catalog ownership are the default /e pack
                    local aA = Instance.new("Animation")
                    aA.AnimationId = "rbxassetid://507771019"
                    local okA, trN = pcall(function()
                        local anA = humA:FindFirstChildOfClass("Animator") or Instance.new("Animator", humA)
                        return anA:LoadAnimation(aA)
                    end)
                    aA:Destroy()
                    if not okA or not trN then
                        state._godAssetNext = os.clock() + 10
                        -- v425: the ASSET itself can fail to load (engine
                        -- "Failed to load animation") - godmode falls back to
                        -- the state block only, the error prints ONCE per
                        -- session, no reload storm
                        if state._godAssetWarned ~= state._godGen then
                            state._godAssetWarned = state._godGen
                            VAVILON_LOG("[Vavilon] Godmode: freeze anim asset failed to load - running on state block only (send this line from F9)")
                        end
                        return
                    end
                    trN.Priority = Enum.AnimationPriority.Action4
                    state._godTrack = trN
                    tr = trN
                    -- v432: engine asset failures are ASYNC - LoadAnimation
                    -- returns a dead track and the real "Failed to load
                    -- animation" error only appears in the console afterwards
                    -- (the pcall above never fires). Detect it via Length == 0
                    -- shortly after the first Play: drop the dead track and
                    -- stay on the state block for the rest of the session
                    task.delay(0.5, function()
                        if state._godTrack == trN and trN.Length == 0 then
                            pcall(function() trN:Stop() end)
                            if state._godTrack == trN then state._godTrack = nil end
                            state._godAssetNext = os.clock() + 3600
                            VAVILON_LOG("[Vavilon] Godmode: freeze anim asset dead (engine async load failure) - running on state block only (send this line from F9)")
                        end
                    end)
                end
                pcall(function()
                    tr:Play(0, 1, 1)
                    tr.TimePosition = 0.1265
                    tr:AdjustSpeed(0)
                end)
            end
            state._godPinConn = services.RunService.Heartbeat:Connect(function()
                if state._godOn and state._godTrack then
                    pcall(function()
                        state._godTrack.TimePosition = 0.1265
                        state._godTrack:AdjustSpeed(0)
                    end)
                end
            end)
            state._godAnimConn = hum.AnimationPlayed:Connect(function(newtrack)
                if state._godOn and newtrack ~= state._godTrack then
                    -- v425: debounced re-pin - at most ONE queued at a time,
                    -- never more often than every 0.25s (the v424 reload
                    -- loop re-triggered itself and flooded the Animator)
                    if not state._godReloadQueued then
                        state._godReloadQueued = true
                        task.delay(0.05, function()
                            state._godReloadQueued = false
                            if state._godOn and os.clock() >= (state._godReloadAt or 0) then
                                state._godReloadAt = os.clock() + 0.25
                                state._godReloadAnim()
                            end
                        end)
                    end
                end
            end)
            -- v416: block ragdoll / falling-down states - the knockdown is what
            -- turns damage into a free stomp; a failed animation no longer leaves
            -- godmode with no protection at all
            pcall(function()
                hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
                hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
                hum:SetStateEnabled(Enum.HumanoidStateType.Physics, false)
            end)
            task.wait(0.1)
            if _genG ~= state._godGen or not settings.Godmode.Enabled then
                if state._godTrack then pcall(function() state._godTrack:Stop() end) state._godTrack = nil end
                return
            end
            -- v424: ghost root is now an OPTIONAL layer on top of the freeze
            -- anim - the freeze anim + state block combo is the leaked working
            -- core and runs always
            if _wantGhost then
                local root = ch:FindFirstChild("HumanoidRootPart")
                if root then
                    state._godHip = hum.HipHeight
                    pcall(function()
                        local _og = ch:FindFirstChild("r")
                        if _og then _og:Destroy() end
                    end)
                    local ghost = root:Clone()
                    ghost.Name = "r"
                    ghost.Parent = ch
                    ghost.CFrame = root.CFrame
                    ghost.Transparency = 1
                    ghost.CanCollide = false
                    ghost.Anchored = false
                    ghost.CastShadow = false
                    ghost.Massless = true
                    state._godGhost = ghost
                    root.Transparency = 1
                    root.CanCollide = false
                    root.CastShadow = false
                    ch.PrimaryPart = ghost
                else
                    VAVILON_LOG("[Vavilon] Godmode: no HumanoidRootPart - ghost root skipped, freeze anim + state block still ON")
                end
            end
            state._godOn = true
            state._godReloadAnim()
            VAVILON_LOG("[Vavilon] Godmode: ON (freeze anim + state block" .. (_wantGhost and " + ghost root" or "") .. ")")
        end
        state._godStop = function()
            state._godGen = (state._godGen or 0) + 1
            if not state._godOn then return end
            state._godOn = false
            -- v424: the freeze-anim pin / reload connections die with godmode
            if state._godPinConn then pcall(function() state._godPinConn:Disconnect() end) state._godPinConn = nil end
            if state._godAnimConn then pcall(function() state._godAnimConn:Disconnect() end) state._godAnimConn = nil end
            pcall(function()
                if state._godTrack then state._godTrack:Stop() end
            end)
            state._godTrack = nil
            pcall(function()
                local ch = LocalPlayer.Character
                local hum = ch and ch:FindFirstChildOfClass("Humanoid")
                local root = ch and ch:FindFirstChild("HumanoidRootPart")
                if state._godGhost then
                    state._godGhost:Destroy()
                    state._godGhost = nil
                end
                if root and ch then
                    root.Transparency = 0
                    root.CanCollide = true
                    root.CastShadow = true
                    ch.PrimaryPart = root
                end
                if hum then
                    pcall(function()
                        hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, true)
                        hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, true)
                        hum:SetStateEnabled(Enum.HumanoidStateType.Physics, true)
                    end)
                    hum.HipHeight = state._godHip or hum.HipHeight
                    hum:ChangeState(Enum.HumanoidStateType.Running)
                end
            end)
            state._godHip = nil
            VAVILON_LOG("[Vavilon] Godmode: OFF")
        end
        if not state._godReconn then
            state._godReconn = LocalPlayer.CharacterAdded:Connect(function()
                task.delay(0.6, function()
                    if settings.Godmode.Enabled and not state._godOn then state._godStart() end
                end)
            end)
            table.insert(state.Connections, state._godReconn)
        end
        if not state._godRemoveConn then
            state._godRemoveConn = LocalPlayer.CharacterRemoving:Connect(function()
                state._godOn = false
                state._godGhost = nil
                state._godTrack = nil
                if state._godPinConn then pcall(function() state._godPinConn:Disconnect() end) state._godPinConn = nil end
                if state._godAnimConn then pcall(function() state._godAnimConn:Disconnect() end) state._godAnimConn = nil end
            end)
            table.insert(state.Connections, state._godRemoveConn)
        end
        -- v415/v418: godmode watcher - the game keeps resetting PrimaryPart back
        -- to the real root, so the old full-restart path re-applied everything
        -- and reloaded the dead freeze animation every second (the F9 spam);
        -- now a lost PrimaryPart is cheaply re-pinned, a full restart only
        -- happens when the game actually removes the ghost part
        if not state._godWatchConn then
            state._godWatchConn = services.RunService.Heartbeat:Connect(CTN_NO_VIRTUALIZE(function()
                if not settings.Godmode.Enabled or not state._godOn then return end
                if os.clock() < (state._godWatchNext or 0) then return end
                state._godWatchNext = os.clock() + 0.25
                -- v419: with ghost OFF the state block never loses anything -
                -- without this guard the watcher restarted godmode every 0.25s
                if not state._godGhost then return end
                local ch = LocalPlayer.Character
                local gh = state._godGhost
                if not ch then return end
                if gh and gh.Parent == ch then
                    if ch.PrimaryPart ~= gh then ch.PrimaryPart = gh end
                    return
                end
                state._godOn = false
                state._godGen = (state._godGen or 0) + 1
                VAVILON_LOG("[Vavilon] Godmode: ghost root lost - re-applying")
                task.delay(0.2, function()
                    if settings.Godmode.Enabled and not state._godOn then state._godStart() end
                end)
            end))
            table.insert(state.Connections, state._godWatchConn)
        end
state._asEngage = function(char, via)
    if not (char and settings.AntiStomp.Enabled) then return end
    if state._asEngaged then return end
    if type(getgenv) == "function" and getgenv().VAVILON_GEN ~= state._gen then
        VAVILON_LOG("[Vavilon] Anti Stomp: stale instance blocked (gen " .. tostring(state._gen) .. ")")
        return
    end
    local _ase = char:FindFirstChild("BodyEffects")
    local _ako = _ase and (_ase:FindFirstChild("K.O") or _ase:FindFirstChild("KO"))
    local _ahum = char:FindFirstChildOfClass("Humanoid")
    -- v191: trigger widened per the internal-cheat antistomp source - it fires
    -- on K.O == true OR health == 0 (a plain death must not leave a stompable
    -- corpse either).
    if not ((_ako and _ako.Value == true) or (_ahum and _ahum.Health <= 0)) then return end
    state._asEngaged = true
    VAVILON_LOG("[Vavilon] Anti Stomp: engaged (force reset, via " .. tostring(via) .. ")")
    if state.GameProfile == "HoodCustoms" then
        -- v424: the leaked anti-stomp trick (Azure 176KB source and the osiris
        -- deadcell DH source - identical in both): a body is only STOMPABLE
        -- while its parts exist. The instant K.O lands we kill the character
        -- CLIENT-side (Dead / K.O flags, Health 0, Dead state, then destroy
        -- every BasePart) - the local death/respawn flow takes over and the
        -- enemy has no body left to stomp. The v408 respawn packet set below
        -- stays as backup.
        pcall(function()
            if _ahum then
                _ahum.Health = 0
                _ahum:ChangeState(Enum.HumanoidStateType.Dead)
            end
            if _ase then
                local _dead24 = _ase:FindFirstChild("Dead")
                if _dead24 then _dead24.Value = true end
                if _ako then _ako.Value = true end
            end
            for _, p24 in ipairs(char:GetDescendants()) do
                if p24:IsA("BasePart") then
                    pcall(function() p24:Destroy() end)
                end
            end
        end)
        VAVILON_LOG("[Vavilon] Anti Stomp: character dropped client-side (leaked Azure/osiris trick) - no stompable body left")
        -- v400: the y=-500 sink is GONE. The user report + F9 logs proved it
        -- client-side only: the player sees themself under the map while the
        -- enemy still stomps/grabs the body - HC keeps the knocked body
        -- server-side and ignores client position changes (and it spammed
        -- the void guard ResetCharacter every 3s for the whole knock). The
        -- server also ignores our reset packets while CAN_RESPAWN=false,
        -- so they stay as a harmless instant attempt only. The real fix
        -- needs the packet the GAME itself sends when a knock ends - the
        -- K.O flow dump (namecall hook) now captures every MainEvent
        -- command while K.O holds; the next F9 log tells us what to fire.
        pcall(function()
            state._selfFireAt = os.clock()
            -- v408: full packet set from the leaked HC stand-bot source (decompiled
            -- game client) - its force-respawn fires RespawnCharacter / ResetCharacter /
            -- GiveUp / RequestKOUpdate on MainEvent plus UnreliableMainEvent and
            -- MainFunction:InvokeServer variants; we only ever sent 3 of the 8
            local _rs8 = services.ReplicatedStorage
            for _, _cmd8 in ipairs({ "RespawnCharacter", "ResetNewChar", "ResetCharacter", "GiveUp", "RequestKOUpdate" }) do
                local _ev8 = _rs8:FindFirstChild("MainEvent")
                if _ev8 then pcall(function() _ev8:FireServer(_cmd8) end) end
                local _ue8 = _rs8:FindFirstChild("UnreliableMainEvent")
                if _ue8 then pcall(function() _ue8:FireServer(_cmd8) end) end
                local _mf8 = _rs8:FindFirstChild("MainFunction")
                if _mf8 then pcall(function() _mf8:InvokeServer(_cmd8) end) end
            end
        end)
        -- v405: the sink experiment is GONE - more knock episodes proved it
        -- dead: no restore line ever fired and the enemy stomped anyway;
        -- the ragdoll body is server-owned, MoveTo only moved the local view
        VAVILON_LOG("[Vavilon] Anti Stomp: full respawn packet set fired (RespawnCharacter / GiveUp added from the leaked HC source)")
        VAVILON_LOG("[Vavilon] Anti Stomp: still getting stomped? send every 'K.O flow packet' line from F9 - that dump finds what the game itself sends")
        task.spawn(function()
            for _i = 1, 12 do
                task.wait(0.5)
                pcall(function()
                    if char.Parent == nil or LocalPlayer.Character ~= char then return end
                    -- v408: same full packet set as the initial burst
                    local _rs8 = services.ReplicatedStorage
                    for _, _cmd8 in ipairs({ "RespawnCharacter", "ResetNewChar", "ResetCharacter", "GiveUp", "RequestKOUpdate" }) do
                        local _ev8 = _rs8:FindFirstChild("MainEvent")
                        if _ev8 then pcall(function() _ev8:FireServer(_cmd8) end) end
                        local _ue8 = _rs8:FindFirstChild("UnreliableMainEvent")
                        if _ue8 then pcall(function() _ue8:FireServer(_cmd8) end) end
                        local _mf8 = _rs8:FindFirstChild("MainFunction")
                        if _mf8 then pcall(function() _mf8:InvokeServer(_cmd8) end) end
                    end
                end)
            end
        end)
        return
    end
    pcall(function()
        if _ahum then
            _ahum:UnequipTools()
            _ahum.Health = 0
            _ahum:ChangeState(Enum.HumanoidStateType.Dead)
        end
        -- v191: Da Hood drives death/respawn from BodyEffects flags. The
        -- internal-cheat antistomp writes exactly these values client-side
        -- (Dead=true, SDeath=false, K.O=true, Health=0); the Da Hood Framework
        -- on our client then performs the real server-side death. Health alone
        -- was not enough (the stuck no-respawn report).
        if _ase then
            local _dead = _ase:FindFirstChild("Dead")
            if _dead then _dead.Value = true end
            local _sd = _ase:FindFirstChild("SDeath")
            if _sd then _sd.Value = false end
            if _ako then _ako.Value = true end
        end
        -- v192: sink phase, ported from the deobfuscated SwagMode v3.61
        -- source (fn11 / proto 479): at K.O it MoveTo's the own knocked
        -- body to y = -487 - far below the map, out of every stomp range
        -- check - so even a server-side stomp has nothing in reach. The
        -- respawn puts us back at the spawn point, self-only.
        local _hrp = char:FindFirstChild("HumanoidRootPart")
        if _hrp then
            char:MoveTo(Vector3.new(_hrp.Position.X, -487, _hrp.Position.Z))
        end
    end)
end
state._asPoll = function(char)
    if type(getgenv) == "function" and getgenv().VAVILON_GEN ~= state._gen then return end
    if not (char and settings.AntiStomp.Enabled) then return end
    local _ase = char:FindFirstChild("BodyEffects")
    local _ako = _ase and (_ase:FindFirstChild("K.O") or _ase:FindFirstChild("KO"))
    if _ako and _ako.Value == true then
        state._asEngage(char, "poll")
    elseif _ako and _ako.Value == false then
        state._asEngaged = nil
    end
    if not _ako then
        local _alt
        pcall(function()
            local function _scanKnock(container)
                if not container then return nil end
                for _, v in ipairs(container:GetChildren()) do
                    if v:IsA("BoolValue") then
                        local n = v.Name:lower()
                        if n:find("ko") or n:find("knock") or n:find("down") then return v end
                    end
                end
                return nil
            end
            _alt = _scanKnock(_ase) or _scanKnock(char)
        end)
        if _alt then
            if _alt.Value == true then
                state._asEngage(char, "poll-alt")
            else
                state._asEngaged = nil
            end
        else
            local _ahum = char:FindFirstChildOfClass("Humanoid")
            if _ahum then
                if _ahum.Health <= 0 then
                    state._asEngage(char, "poll-death")
                else
                    state._asEngaged = nil
                end
            end
        end
    end
    -- v400: the HC sink enforcement is gone with the sink itself
    -- v191: enforcement, same as the C++ source re-writing every 20ms -
    -- while the body is in K.O keep the death flags asserted every Heartbeat
    -- so nothing (regen, Framework races) un-kills it before respawn.
    if state._asEngaged and state.GameProfile ~= "HoodCustoms" and _ako and _ako.Value == true and _ase then
        pcall(function()
            local _dead = _ase:FindFirstChild("Dead")
            if _dead and _dead.Value ~= true then _dead.Value = true end
            local _sd = _ase:FindFirstChild("SDeath")
            if _sd and _sd.Value ~= false then _sd.Value = false end
            local _ahum = char:FindFirstChildOfClass("Humanoid")
            if _ahum and _ahum.Health > 0 then _ahum.Health = 0 end
            -- v192: SwagMode second phase - while K.O holds, strip
            -- CanCollide from the body parts so the corpse falls through
            -- the floor instead of staying stompable.
            for _, _p in ipairs(char:GetChildren()) do
                if _p:IsA("BasePart") and _p.CanCollide then _p.CanCollide = false end
            end
        end)
    end
end
state._asWatch = function(char)
    task.spawn(function()
        local be = char:WaitForChild("BodyEffects", 30)
        local ko = be and (be:FindFirstChild("K.O") or be:FindFirstChild("KO"))
        if not ko then return end
        -- v400: CAN_RESPAWN transitions - shows WHEN the server allows a
        -- respawn (real death / stomp) vs a plain knock (it stays false the
        -- whole knock, which is why our reset packets do nothing)
        local _crW = be:FindFirstChild("CAN_RESPAWN")
        if _crW then
            local _crConn
            _crConn = _crW:GetPropertyChangedSignal("Value"):Connect(function()
                if type(getgenv) == "function" and getgenv().VAVILON_GEN ~= state._gen then
                    pcall(function() _crConn:Disconnect() end)
                    return
                end
                pcall(function()
                    local _dW = be:FindFirstChild("Dead")
                    VAVILON_LOG("[Vavilon HC] CAN_RESPAWN -> " .. tostring(_crW.Value) .. " (Dead=" .. tostring(_dW and _dW.Value) .. ")")
                end)
            end)
            table.insert(state.Connections, _crConn)
        end
        local _koConn
        _koConn = ko:GetPropertyChangedSignal("Value"):Connect(function()
            if type(getgenv) == "function" and getgenv().VAVILON_GEN ~= state._gen then
                pcall(function() _koConn:Disconnect() end)
                return
            end
            if state.GameProfile == "HoodCustoms" then
                pcall(function()
                    local _be2 = char:FindFirstChild("BodyEffects")
                    local _d2 = _be2 and _be2:FindFirstChild("Dead")
                    local _cr2 = _be2 and _be2:FindFirstChild("CAN_RESPAWN")
                    local _h2 = char:FindFirstChildOfClass("Humanoid")
                    VAVILON_LOG("[Vavilon HC] K.O -> " .. tostring(ko.Value) .. " (Dead=" .. tostring(_d2 and _d2.Value) .. ", CAN_RESPAWN=" .. tostring(_cr2 and _cr2.Value) .. ", hum=" .. tostring(_h2 and math.floor(_h2.Health + 0.5)) .. ", AntiStomp=" .. tostring(settings.AntiStomp.Enabled) .. ")")
                end)
            end
            if ko.Value == true then
                -- v400: fresh K.O flow dump window per knock episode
                state._koFlowSeen = {}
                state._koFlowUntil = os.clock() + 10
                if settings.AntiStomp.Enabled then
                    state._asEngage(char, "event")
                elseif state.GameProfile ~= "HoodCustoms" and not state._asKoWarned then
                    state._asKoWarned = true
                    VAVILON_LOG("[Vavilon HC] Anti Stomp: K.O detected but the Anti Stomp toggle is OFF - turn it on in Misc")
                    pcall(function() if state._toast then state._toast("Anti Stomp is OFF - enable it in Misc", Color3.fromRGB(255, 120, 120)) end end)
                end
            else
                state._asEngaged = nil
                -- v400: keep the flow window open briefly after the knock
                if state._koFlowSeen then state._koFlowUntil = os.clock() + 5 end
            end
        end)
        -- v190: this connection was never registered, so it survived UNLOAD
        -- and re-inject - the stale v187 watch fired its Destroy engage
        -- alongside the fresh instance (both "engaged" lines in one F9).
        table.insert(state.Connections, _koConn)
    end)
end
-- v187: these referenced the bare _asWatch after it became state._asWatch -
-- the script died at load ("attempt to call a nil value") right after the
-- GUI was built, so EVERYTHING below (anti-stomp, ESP, hitbox...) never ran
table.insert(state.Connections, LocalPlayer.CharacterAdded:Connect(state._asWatch))
if LocalPlayer.Character then state._asWatch(LocalPlayer.Character) end

local _spiderParams = RaycastParams.new()
_spiderParams.FilterType = Enum.RaycastFilterType.Blacklist
table.insert(state.Connections, services.RunService.Heartbeat:Connect(CTN_NO_VIRTUALIZE(function()
    if settings.AntiStomp.Enabled then
        -- v186: the poll is only a fallback now - the real trigger is the
        -- event hook below (BodyEffects["K.O"].GetPropertyChangedSignal).
        state._asPoll(LocalPlayer.Character)
        -- v405: sink restore block removed with the experiment
        -- v349: void guard - a body far below the map (the old CanCollide sink
        -- or a fall) never dies on its own in this clone, reset it
        local _vc = LocalPlayer.Character
        local _vhrp = _vc and _vc:FindFirstChild("HumanoidRootPart")
        if _vhrp and _vhrp.Position.Y < -300 then
            state._asVoidT = (state._asVoidT or 0) + 0.033
            if state._asVoidT > 3 then
                state._asVoidT = 0
                pcall(function()
                    local _ev = services.ReplicatedStorage:FindFirstChild("MainEvent")
                    if _ev then _ev:FireServer("ResetCharacter") end
                    VAVILON_LOG("[Vavilon HC] void guard: body below y -300 for 3s - ResetCharacter sent")
                end)
            end
        else
            state._asVoidT = 0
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
                _spiderParams.FilterDescendantsInstances = {char}
                if hum:GetState() == Enum.HumanoidStateType.Freefall or hum:GetState() == Enum.HumanoidStateType.Jumping then
                    local hit = workspace:Raycast(hrp.Position, Vector3.new(0, -3.5, 0), _spiderParams)
                    if hit and hit.Normal.Y < 0.4 then
                        hum:ChangeState(Enum.HumanoidStateType.Landed)
                    end
                end
                if hum:GetState() == Enum.HumanoidStateType.Freefall and hum.MoveDirection.Magnitude > 0 then
                    local wallHit = workspace:Raycast(hrp.Position + hum.MoveDirection.Unit * 2, hum.MoveDirection.Unit * 4, _spiderParams)
                    if wallHit then
                        hrp.Velocity = Vector3.new(hrp.Velocity.X, settings.Spider.Value, hrp.Velocity.Z)
                        hum:ChangeState(Enum.HumanoidStateType.Jumping)
                    end
                end
            end
        end
    end
    -- v473: Fly - camera-relative flight, Space up / LeftControl down,
    -- toggled by its keybind from the Movement section
    if settings.Fly and settings.Fly.Enabled and settings.Fly.Active then
        local char = LocalPlayer.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if hum and hrp then
            local gyro = hrp:FindFirstChild("_vavFlyGyro")
            local vel = hrp:FindFirstChild("_vavFlyVel")
            if not gyro then
                gyro = Instance.new("BodyGyro")
                gyro.Name = "_vavFlyGyro"
                gyro.P = 9e4
                gyro.MaxTorque = Vector3.new(9e9, 9e9, 9e9)
                gyro.D = 500
                gyro.Parent = hrp
            end
            if not vel then
                vel = Instance.new("BodyVelocity")
                vel.Name = "_vavFlyVel"
                vel.MaxForce = Vector3.new(9e9, 9e9, 9e9)
                vel.Velocity = Vector3.new(0, 0, 0)
                vel.Parent = hrp
            end
            local cam = workspace.CurrentCamera
            gyro.CFrame = cam.CFrame
            local spd = settings.Fly.Speed or 60
            local v = Vector3.new(0, 0, 0)
            local md = hum.MoveDirection
            if md.Magnitude > 0 then v = md.Unit * spd end
            if services.UIS:IsKeyDown(Enum.KeyCode.Space) then v = v + Vector3.new(0, spd, 0) end
            if services.UIS:IsKeyDown(Enum.KeyCode.LeftControl) then v = v - Vector3.new(0, spd, 0) end
            vel.Velocity = v
        end
    else
        local char = LocalPlayer.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        if hrp then
            local gyro = hrp:FindFirstChild("_vavFlyGyro")
            if gyro then gyro:Destroy() end
            local vel = hrp:FindFirstChild("_vavFlyVel")
            if vel then vel:Destroy() end
        end
    end
end)))

local _hbFrame = 0
-- v173: kept on state (not a local) - the main function was already at the 200-local limit
state._hbRestore = function(root, c, name)
    if root and c and c.ors then
        local pl = root.Parent and services._players:GetPlayerFromCharacter(root.Parent)
        if pl and _camIsGrabbed(pl) then return end
        pcall(function() state._hbRestoreRoot(root, c) end)
    end
    state.HitboxCache[root] = nil
    state._hbDestroyVisual(c)
    if name and services._osClock() - (state._hbLastLog or 0) >= 5 then
        state._hbLastLog = services._osClock()
        VAVILON_LOG("[Vavilon] Hitbox: restored " .. name)
    end
end
-- v174: grabbed bodies are left untouched. Cached bodies are restored when
-- they leave the eligible set; eject/unload use the shared delayed cleanup.
state._hbStable = function(pl, root)
    local char = pl and pl.Character
    if not (char and root and root.Parent == char) then return false end
    if _camIsGrabbed(pl) then return false end
    local be = char:FindFirstChild(services._strBodyEffects)
    local ko = be and (be:FindFirstChild(services._strKO) or be:FindFirstChild(services._strKOAlt))
    if ko and ko.Value then return false end
    local hum = char:FindFirstChildOfClass(services._strHumanoid)
    if not (hum and hum.Health > 0) then return false end
    if hum.PlatformStand then return false end
    local st = hum:GetState()
    if st == Enum.HumanoidStateType.Ragdoll or st == Enum.HumanoidStateType.FallingDown or st == Enum.HumanoidStateType.Physics or st == Enum.HumanoidStateType.GettingUp then return false end
    return true
end
state._hbPl = services._players:GetPlayers()
services._tableInsert(state.Connections, services._players.PlayerAdded:Connect(function()
    state._hbPl = services._players:GetPlayers()
end))
services._tableInsert(state.Connections, services._players.PlayerRemoving:Connect(function()
    state._hbPl = services._players:GetPlayers()
end))
services._tableInsert(state.Connections, services._runService.RenderStepped:Connect(CTN_NO_VIRTUALIZE(function()
    if not settings.Hitbox.Enabled and not services._next(state.HitboxCache) then return end
    _hbFrame = _hbFrame + 1
    if _hbFrame % 2 ~= 0 then return end
    -- v575: tokenize the filter only when the setting changes (identical
    -- result, the list was rebuilt every frame before)
    local _hbToks = nil
    do
        local _hbT = settings.Hitbox.Targets
        local _raw = _hbT or ""
        if _raw ~= (state._hbToksRaw or "") then
            state._hbToksRaw = _raw
            local _list = nil
            if _hbT and _hbT ~= "" then
                _list = {}
                for _rawTok in string.gmatch(string.lower(_hbT), "[^,;]+") do
                    local _tok = _rawTok:gsub("^%s+", ""):gsub("%s+$", "")
                    if _tok ~= "" then _list[#_list + 1] = _tok end
                end
            end
            state._hbToks = _list
        end
        _hbToks = state._hbToks
    end
    local _hbEnabled = settings.Hitbox.Enabled
    local _hbBig = services._mathClamp(services._tonumber(settings.Hitbox.HeadSize) or 5, 1, 30)
    local _hbTransparency = services._mathClamp(services._tonumber(settings.Hitbox.Transparency) or 0.5, 0, 1)
    local _hbColor = settings.Hitbox.Color
    for _, v in services._pairs(state._hbPl or {}) do
        if v ~= LocalPlayer and v.Character then
            local root = v.Character:FindFirstChild(services._strHRP)
            if root then
                local c = state.HitboxCache[root]
                -- v173: the grab check now gates the WHOLE loop body, not just the
                -- expand branch. The old code protected grabbed players from being
                -- EXPANDED (v148) but the restore branch below still rewrote their
                -- HRP mid-grab - the exact grab-assembly collapse documented in v159,
                -- and the prime remaining "plasticine" trigger when nearby players
                -- get grabbed and thrown.
                local grabbed = _camIsGrabbed(v)
                local _hbMatch = true
                if _hbToks then
                    _hbMatch = false
                    local _lname = string.lower(v.Name)
                    local _ldisp = string.lower(v.DisplayName or v.Name)
                    for _ti = 1, #_hbToks do
                        local _tok = _hbToks[_ti]
                        if _lname == _tok or _ldisp == _tok then
                            _hbMatch = true
                            break
                        end
                    end
                end
                if not grabbed and _hbEnabled and _hbMatch and _tagOf(v) ~= services._tagWhitelist then
                    local hum = v.Character:FindFirstChildOfClass(services._strHumanoid)
                    local hbe = v.Character:FindFirstChild(services._strBodyEffects)
                    local hko = hbe and (hbe:FindFirstChild(services._strKO) or hbe:FindFirstChild(services._strKOAlt))
                    local hdead = hbe and hbe:FindFirstChild("Dead")
                    local canExpand = hum and hum.Health > 0 and not (hko and hko.Value) and not (hdead and hdead.Value)
                    if canExpand then
                        if not c then
                            c = { color = nil, ol = false, part = nil, size = nil }
                            state.HitboxCache[root] = c
                        end
                        local big = _hbBig
                        local hbTransparency = _hbTransparency
                        local hbColor = _hbColor or root.Color
                        if not c.part or not c.part.Parent or c.size ~= big then
                            state._hbDestroyVisual(c)
                            local hbPart = services._instanceNew(services._strPart)
                            hbPart.Name = services._strHitbox
                            hbPart.Size = services._vector3New(big, big, big)
                            hbPart.CFrame = root.CFrame
                            hbPart.Anchored = true
                            hbPart.CanCollide = false
                            hbPart.CanQuery = false
                            hbPart.CanTouch = false
                            hbPart.Massless = true
                            hbPart.Transparency = hbTransparency
                            hbPart.Color = hbColor
                            hbPart.Material = Enum.Material.Neon
                            hbPart.Parent = root.Parent or root
                            c.part = hbPart
                            c.size = big
                            local outline = services._instanceNew("SelectionBox")
                            outline.Name = "_vavilonOutline"
                            outline.Adornee = hbPart
                            outline.LineThickness = 0.05
                            outline.Color3 = services._color3FromRGB(0, 0, 0)
                            outline.Parent = hbPart
                            c.ol = outline
                        end
                        local hbPart = c.part
                        hbPart.CFrame = root.CFrame
                        if hbPart.Transparency ~= hbTransparency then
                            hbPart.Transparency = hbTransparency
                        end
                        if c.color ~= hbColor or hbPart.Color ~= hbColor then
                            c.color = hbColor
                            hbPart.Color = hbColor
                            hbPart.Material = Enum.Material.Neon
                        end
                        local outline = c.ol
                        if outline then
                            if outline.Adornee ~= hbPart then outline.Adornee = hbPart end
                            if outline.Transparency ~= hbTransparency then
                                services._pcall(function() outline.Transparency = hbTransparency end)
                            end
                            local outlineVisible = hbTransparency < 1
                            if outline.Visible ~= outlineVisible then outline.Visible = outlineVisible end
                        end
                    else
                        if c then state._hbRestore(root, c, v.Name) end
                    end
                elseif c then
                    if not grabbed then state._hbRestore(root, c, v.Name) end
                end
            end
        end
    end
end)))

local _infJumpLast = 0
table.insert(state.Connections, services.UIS.JumpRequest:Connect(function()
    if not settings.Misc.InfJump then return end
    local _t0 = os.clock()
    if _t0 - _infJumpLast < 0.12 then return end
    _infJumpLast = _t0
    local char = LocalPlayer.Character
    local h = char and char:FindFirstChildOfClass("Humanoid")
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if h and hrp and h.Health > 0 then
        local st = h:GetState()
        if st ~= Enum.HumanoidStateType.Climbing and st ~= Enum.HumanoidStateType.Seated and st ~= Enum.HumanoidStateType.Dead then
            hrp.Velocity = Vector3.new(hrp.Velocity.X, math.max(h.JumpPower, 50), hrp.Velocity.Z)
            task.defer(function()
                pcall(function() h:ChangeState(Enum.HumanoidStateType.Jumping) end)
            end)
        end
    end
end))

;(function()
    local _timer = { Connected = true }
    function _timer:Disconnect()
        self.Connected = false
    end
    table.insert(state.Connections, _timer)
    local _tick = CTN_NO_VIRTUALIZE(function()
        if not settings.Avatar.Korblox and not next(state.KorbloxCache) then return end
        if LocalPlayer.Character then
            local char = LocalPlayer.Character
            for _, pn in services._ipairs({ "RightUpperLeg", "RightLowerLeg", "RightFoot" }) do
                local p = char:FindFirstChild(pn)
                if p then
                    local kc = state.KorbloxCache[p]
                    if settings.Avatar.Korblox then
                        if not kc then
                            kc = { mat = p.Material, col = p.Color, tr = p.Transparency }
                            state.KorbloxCache[p] = kc
                        end
                        if p.Transparency ~= 1 then p.Transparency = 1 end
                    elseif kc then
                        p.Material = kc.mat
                        p.Color = kc.col
                        p.Transparency = kc.tr or 0
                        state.KorbloxCache[p] = nil
                    end
                end
            end
            state._applyAvatarVisualState(char)
        end
    end)
    task.spawn(function()
        while _timer.Connected and not state._killed do
            task.wait(0.25)
            if not _timer.Connected or state._killed then break end
            _tick()
        end
    end)
end)()

local function _espText(v, tag, hum, showHp, showDist, myRoot, root)
    local txt = v.Name
    if showHp and hum then
        txt = txt .. " " .. tostring(math.round(hum.Health)) .. "hp"
    end
    if showDist and myRoot then
        txt = txt .. " [" .. tostring(services._mathFloor((myRoot.Position - root.Position).Magnitude + 0.5)) .. "m]"
    end
    if tag == "priority" then
        txt = "[PRI] " .. txt
    elseif tag == "whitelist" then
        txt = "[WL] " .. txt
    end
    return txt
end

local _espBlack = services._color3FromRGB(0, 0, 0)
local _espWasOn = false
local _espInsetY = 0

services._esp = services._esp or {}
services._esp.frameLines = services._esp.frameLines or {}

function services._esp.cacheParts(o, char, now)
    now = now or services._osClock()
    local charChanged = o.char ~= char
    if charChanged or now >= (o.partsRefreshAt or 0) then
        o.char = char
        o.root = char:FindFirstChild(services._strHRP)
        o.head = char:FindFirstChild(services._strHead)
        o.hum = char:FindFirstChildOfClass(services._strHumanoid)
        o.be = char:FindFirstChild(services._strBodyEffects)
        if o.be then
            o.hvN = o.be:FindFirstChild(services._strHealth)
            o.hcN = o.be:FindFirstChild(services._strHealthClient)
            o.mvN = o.be:FindFirstChild(services._strMaxHealth)
            o.arN = o.be:FindFirstChild(services._strArmor)
        else
            o.hvN, o.hcN, o.mvN, o.arN = nil, nil, nil, nil
        end
        o.partsRefreshAt = now + 1
        if charChanged then
            o.skChar = nil
            o.bones = nil
            o.bonesRefreshAt = 0
        end
        return
    end
    if o.root and o.root.Parent ~= char then
        o.root = char:FindFirstChild(services._strHRP)
        o.skChar = nil
        o.bones = nil
        o.bonesRefreshAt = 0
    end
    if o.head and o.head.Parent ~= char then
        o.head = char:FindFirstChild(services._strHead)
        o.skChar = nil
        o.bones = nil
        o.bonesRefreshAt = 0
    end
    if o.hum and o.hum.Parent ~= char then
        o.hum = char:FindFirstChildOfClass(services._strHumanoid)
    end
    if o.be and o.be.Parent ~= char then
        o.be = char:FindFirstChild(services._strBodyEffects)
        o.hvN, o.hcN, o.mvN, o.arN = nil, nil, nil, nil
    end
    if o.be then
        if o.hvN and o.hvN.Parent ~= o.be then o.hvN = o.be:FindFirstChild(services._strHealth) end
        if o.hcN and o.hcN.Parent ~= o.be then o.hcN = o.be:FindFirstChild(services._strHealthClient) end
        if o.mvN and o.mvN.Parent ~= o.be then o.mvN = o.be:FindFirstChild(services._strMaxHealth) end
        if o.arN and o.arN.Parent ~= o.be then o.arN = o.be:FindFirstChild(services._strArmor) end
    end
end

function services._esp.cacheBones(o, char, now)
    now = now or services._osClock()
    if o.bonesChar ~= char then
        o.bonesChar = char
        o.bonesRefreshAt = 0
        o.skChar = nil
        o.bones = nil
    end
    if now < (o.bonesRefreshAt or 0) then return end
    o.bonesRefreshAt = now + 1
    o.head = char:FindFirstChild(services._strHead)
    local bn = {}
    local r6 = char:FindFirstChild(services._strTorso)
    local ut = char:FindFirstChild(services._strUpperTorso)
    if r6 then
        local leftArm = char:FindFirstChild(services._strLeftArm)
        local rightArm = char:FindFirstChild(services._strRightArm)
        local leftLeg = char:FindFirstChild(services._strLeftLeg)
        local rightLeg = char:FindFirstChild(services._strRightLeg)
        if o.head then bn[#bn + 1] = { o.head, r6 } end
        if leftArm then bn[#bn + 1] = { r6, leftArm } end
        if rightArm then bn[#bn + 1] = { r6, rightArm } end
        if leftLeg then bn[#bn + 1] = { r6, leftLeg } end
        if rightLeg then bn[#bn + 1] = { r6, rightLeg } end
    elseif ut then
        local lt = char:FindFirstChild(services._strLowerTorso)
        if o.head then bn[#bn + 1] = { o.head, ut } end
        if lt then bn[#bn + 1] = { ut, lt } end
        for si = 1, 2 do
            local ua = char:FindFirstChild(si == 1 and services._strLeftUpperArm or services._strRightUpperArm)
            local la2 = char:FindFirstChild(si == 1 and services._strLeftLowerArm or services._strRightLowerArm)
            local hd2 = char:FindFirstChild(si == 1 and services._strLeftHand or services._strRightHand)
            local ul = char:FindFirstChild(si == 1 and services._strLeftUpperLeg or services._strRightUpperLeg)
            local ll2 = char:FindFirstChild(si == 1 and services._strLeftLowerLeg or services._strRightLowerLeg)
            local ft = char:FindFirstChild(si == 1 and services._strLeftFoot or services._strRightFoot)
            if ua then bn[#bn + 1] = { ut, ua } end
            if ua and la2 then bn[#bn + 1] = { ua, la2 } end
            if la2 and hd2 then bn[#bn + 1] = { la2, hd2 } end
            if lt and ul then bn[#bn + 1] = { lt, ul } end
            if ul and ll2 then bn[#bn + 1] = { ul, ll2 } end
            if ll2 and ft then bn[#bn + 1] = { ll2, ft } end
        end
    end
    if #bn > 0 then
        o.skChar = char
        o.bones = bn
    elseif not o.bones then
        o.skChar = nil
    end
end

function services._esp.ensureDrawApi()
    if state.ESPDrawApi == nil then
        local ok = false
        if not settings.ESP.ForceFrames and services._type(Drawing) ~= "nil" then
            services._pcall(function()
                local t = Drawing.new("Line")
                t.Visible = false
                ok = true
                t:Remove()
            end)
        end
        state.ESPDrawApi = ok
        VAVILON_LOG("[Vavilon] ESP render: " .. (state.ESPDrawApi and "Drawing API" or "frame fallback (Drawing.new unavailable)"))
    end
    return state.ESPDrawApi
end

function services._esp.applyFrameLine(line)
    local data = services._esp.frameLines[line]
    if not data or not data.from or not data.to then return end
    local fr, to = data.from, data.to
    local dx, dy = to.X - fr.X, to.Y - fr.Y
    local len = services._mathSqrt(dx * dx + dy * dy)
    local th = services._mathMax(data.thickness or 2, 1)
    if len < 1 then len = 1 end
    if len < th then th = len end
    line.AnchorPoint = services._vector2New(0, 0.5)
    line.Rotation = math.deg(math.atan2(dy, dx))
    line.Position = services._udim2New(0, fr.X, 0, fr.Y - _espInsetY)
    line.Size = services._udim2New(0, len, 0, th)
end

function services._esp.setLineFrom(line, value)
    if state.ESPDrawApi then
        line.From = value
        return
    end
    local data = services._esp.frameLines[line]
    if not data then
        data = { thickness = 2 }
        services._esp.frameLines[line] = data
    end
    data.from = value
    services._esp.applyFrameLine(line)
end

function services._esp.setLineTo(line, value)
    if state.ESPDrawApi then
        line.To = value
        return
    end
    local data = services._esp.frameLines[line]
    if not data then
        data = { thickness = 2 }
        services._esp.frameLines[line] = data
    end
    data.to = value
    services._esp.applyFrameLine(line)
end

function services._esp.setThickness(line, value)
    if state.ESPDrawApi then
        line.Thickness = value
        return
    end
    local data = services._esp.frameLines[line]
    if not data then
        data = {}
        services._esp.frameLines[line] = data
    end
    data.thickness = value
    services._esp.applyFrameLine(line)
end

function services._esp.setColor(object, value)
    if state.ESPDrawApi then
        object.Color = value
    elseif object:IsA("TextLabel") then
        object.TextColor3 = value
    else
        object.BackgroundColor3 = value
    end
end

function services._esp.setPosition(object, value)
    if state.ESPDrawApi then
        object.Position = value
    elseif object:IsA("TextLabel") then
        object.Position = services._udim2New(0, value.X - 80, 0, value.Y - _espInsetY)
    else
        object.Position = services._udim2New(0, value.X, 0, value.Y - _espInsetY)
    end
end

function services._esp.setSize(object, value)
    if state.ESPDrawApi then
        object.Size = value
    elseif object:IsA("TextLabel") then
        object.TextSize = value
    else
        object.Size = services._udim2New(0, services._mathMax(value.X, 1), 0, services._mathMax(value.Y, 1))
    end
end

function services._esp.setTextSize(object, value)
    if state.ESPDrawApi then
        services._pcall(function() object.Size = value end)
    else
        object.TextSize = value
    end
end

function services._esp.setTransparency(object, value)
    if state.ESPDrawApi then
        object.Transparency = value
    elseif object:IsA("TextLabel") then
        object.TextTransparency = value
    else
        object.BackgroundTransparency = value
    end
end

function services._esp.setTextTransparency(object, value)
    if state.ESPDrawApi then
        services._pcall(function() object.Transparency = value end)
    else
        object.TextTransparency = value
    end
end

function services._esp.remove(object)
    if not object then return end
    services._pcall(function()
        if services._type(object.Remove) == "function" then
            object:Remove()
        elseif services._type(object.Destroy) == "function" then
            object:Destroy()
        end
    end)
    services._esp.frameLines[object] = nil
    if services._type(getgenv) == "function" then
        local reg = getgenv().VAVILON_DRAWINGS
        if services._type(reg) == "table" then
            for i = #reg, 1, -1 do
                if reg[i] == object then services._tableRemove(reg, i) end
            end
        end
    end
end

local function _frameLine()
    local f = services._instanceNew("Frame")
    f.BorderSizePixel = 0
    f.BackgroundColor3 = services._color3FromRGB(255, 0, 0)
    f.Visible = false
    f.ZIndex = 50
    f.Parent = ScreenGui
    services._esp.frameLines[f] = { thickness = 2 }
    return f
end

local function _frameSquare(transp)
    local f = services._instanceNew("Frame")
    f.BorderSizePixel = 0
    f.BackgroundColor3 = services._color3FromRGB(255, 0, 0)
    f.BackgroundTransparency = transp
    f.Visible = false
    f.ZIndex = 50
    f.Parent = ScreenGui
    return f
end

local function _espNewLine()
    if not services._esp.ensureDrawApi() then
        return _frameLine()
    end
    local _drawingNew = Drawing.new
    local d = _drawingNew("Line")
    local _reg = services._type(getgenv) == "function" and getgenv().VAVILON_DRAWINGS
    if services._type(_reg) == "table" then _reg[#_reg + 1] = d end
    d.Thickness = 2
    d.Visible = false
    return d
end

services._esp.ensureSkeletonLines = function(d)
    if #d.sk >= 14 then return end
    for i = 1, 14 do
        if not d.sk[i] then
            local line = _espNewLine()
            services._esp.setThickness(line, 2)
            d.sk[i] = line
        end
    end
end

local function _espNewSquare(filled, transp)
    if not services._esp.ensureDrawApi() then
        return _frameSquare(transp)
    end
    local _drawingNew = Drawing.new
    local d = _drawingNew("Square")
    local _reg = services._type(getgenv) == "function" and getgenv().VAVILON_DRAWINGS
    if services._type(_reg) == "table" then _reg[#_reg + 1] = d end
    d.Filled = filled and true or false
    d.Thickness = 1
    d.Transparency = transp or 1
    d.Visible = false
    return d
end

local function _espNewText()
    if services._esp.ensureDrawApi() then
        local _drawingNew = Drawing.new
        local d = _drawingNew("Text")
        local _reg = services._type(getgenv) == "function" and getgenv().VAVILON_DRAWINGS
        if services._type(_reg) == "table" then _reg[#_reg + 1] = d end
        d.Size = 14
        d.Center = true
        d.Outline = true
        d.Visible = false
        services._pcall(function() d.Font = 2 end)
        return d
    end
    local t = services._instanceNew("TextLabel")
    t.BackgroundTransparency = 1
    t.BorderSizePixel = 0
    t.Font = Enum.Font.GothamBold
    t.TextSize = 14
    t.TextStrokeTransparency = 0.35
    t.TextXAlignment = Enum.TextXAlignment.Center
    t.Size = services._udim2New(0, 160, 0, 14)
    t.Visible = false
    t.ZIndex = 51
    t.Parent = ScreenGui
    return t
end

local _espHideDraw; _espHideDraw = CTN_NO_VIRTUALIZE(function(o)
    if not o or o._espHidden then return end
    local d = o.d
    if not d then
        o._espHidden = true
        return
    end
    local c = d.c
    for i = 1, 8 do
        c[i].Visible = false
    end
    d.hb.Visible = false
    d.hf.Visible = false
    d.ab.Visible = false
    d.af.Visible = false
    d.tr.Visible = false
    d.ll.Visible = false
    d.tx.Visible = false
    d.ix.Visible = false
    if d.dmg then
        for _, e in services._ipairs(d.dmg) do e.tx.Visible = false end
    end
    if d.sk then
        for _, l in services._ipairs(d.sk) do
            l.Visible = false
        end
    end
    if d.hd then d.hd.Visible = false end
    if d.hdG then d.hdG.Visible = false end
    o._espHidden = true
end)

state._espRemoveObject = services._esp.remove

local function _espDestroy(o)
    if not o then return end
    if o._connections then
        for _, connection in services._ipairs(o._connections) do
            services._pcall(function() connection:Disconnect() end)
        end
        o._connections = nil
    end
    local d = o.d
    if d then
        if d.c then
            for i = 1, 8 do state._espRemoveObject(d.c[i]) end
        end
        state._espRemoveObject(d.hb)
        state._espRemoveObject(d.hf)
        state._espRemoveObject(d.ab)
        state._espRemoveObject(d.af)
        state._espRemoveObject(d.tr)
        state._espRemoveObject(d.ll)
        state._espRemoveObject(d.tx)
        state._espRemoveObject(d.ix)
        if d.dmgPool then
            for _, e in services._ipairs(d.dmgPool) do state._espRemoveObject(e.tx) end
        elseif d.dmg then
            for _, e in services._ipairs(d.dmg) do state._espRemoveObject(e.tx) end
        end
        d.dmg = nil
        if d.sk then
            for _, line in services._ipairs(d.sk) do state._espRemoveObject(line) end
        end
        state._espRemoveObject(d.hd)
        state._espRemoveObject(d.hdG)
        o.d = nil
    end
    if o.highlight then state._espRemoveObject(o.highlight) o.highlight = nil end
    if o.billboard then state._espRemoveObject(o.billboard) o.billboard = nil end
    if o.billboardGui then state._espRemoveObject(o.billboardGui) o.billboardGui = nil end
    if o.gui then state._espRemoveObject(o.gui) o.gui = nil end
    o.root = nil
    o.char = nil
    o.head = nil
    o.hum = nil
    o.be = nil
    o.hvN = nil
    o.hcN = nil
    o.mvN = nil
    o.arN = nil
    o.bones = nil
    o.skChar = nil
    o._espHidden = true
end

local _espText; _espText = CTN_NO_VIRTUALIZE(function(v, tag, hum, showHp, showArmor, showDist, myRoot, root, o)
    local txt = ""
    if showHp then
        local hv5 = o and o.hvN
        local hc5 = o and o.hcN
        local _hpT = (hv5 and hv5.Value) or (hum and hum.Health or 0)
        if hc5 and hc5.Value < _hpT then _hpT = hc5.Value end
        txt = services._tostring(services._mathRound(_hpT)) .. services._txtHP
    end
    if showArmor and state.GameProfile ~= services._profileHoodCustoms then
        local ar = o and o.arN
        if ar then
            if txt ~= "" then txt = txt .. " | " end
            txt = txt .. services._tostring(services._mathRound(ar.Value)) .. services._txtArmor
        end
    end
    if showDist and myRoot then
        if txt ~= "" then txt = txt .. " | " end
        txt = txt .. services._tostring(services._mathFloor((myRoot.Position - root.Position).Magnitude + 0.5)) .. services._txtDist
    end
    return txt
end)

;(function()
    state.ESPPlayerConnections = state.ESPPlayerConnections or {}
    state.ESPDeadCharacters = state.ESPDeadCharacters or {}
    local _espBindCharacter
    local _espWatchPlayer

    local function _espDisconnectDeath(uid)
        local entry = state.ESPPlayerConnections[uid]
        if entry and entry.Died then
            services._pcall(function() entry.Died:Disconnect() end)
            entry.Died = nil
        end
    end

    _espBindCharacter = function(plr, char)
        local uid = plr.UserId
        local entry = state.ESPPlayerConnections[uid]
        if not entry then
            _espWatchPlayer(plr)
            return
        end
        if entry.Character == char then return end
        _espDisconnectDeath(uid)
        entry.Character = char
        state.ESPDeadCharacters[uid] = nil
        local old = state.ESPPool[uid]
        if old then
            _espDestroy(old)
            state.ESPPool[uid] = nil
        end
        local hum = char and char:FindFirstChildOfClass(services._strHumanoid)
        if hum and hum.Health > 0 then
            entry.Died = hum.Died:Connect(function()
                if entry.Character ~= char then return end
                state.ESPDeadCharacters[uid] = char
                _espDisconnectDeath(uid)
                local current = state.ESPPool[uid]
                if current then
                    _espDestroy(current)
                    state.ESPPool[uid] = nil
                end
            end)
        elseif hum then
            state.ESPDeadCharacters[uid] = char
        end
        state._espPlAt = 0
    end

    _espWatchPlayer = function(plr)
        if plr == LocalPlayer then return end
        local uid = plr.UserId
        local existing = state.ESPPlayerConnections[uid]
        if existing then
            if plr.Character and existing.Character ~= plr.Character then
                _espBindCharacter(plr, plr.Character)
            end
            return
        end
        local entry = {}
        state.ESPPlayerConnections[uid] = entry
        entry.CharacterAdded = plr.CharacterAdded:Connect(function(char)
            _espBindCharacter(plr, char)
        end)
        if plr.Character then _espBindCharacter(plr, plr.Character) end
    end

    state._espWatchPlayer = _espWatchPlayer

    state._espCreatePlayer = function(v, char, root, o)
        o = o or {}
        if o then _espDestroy(o) end
        o = { root = root, lastText = nil, lastInfo = nil, lastColor = nil, nextText = 0, nextInfo = 0, lastHpKey = -1 }
        o.skColor = nil
        local d = { c = {}, dmg = {}, sk = {} }
        d.dmgPool = {}
        for i = 1, 4 do
            local tx = _espNewText()
            services._esp.setTextSize(tx, 16)
            tx.Visible = false
            d.dmgPool[i] = { tx = tx, active = false, t0 = 0, val = 0, dx = 0 }
        end
        d.hdG = _espNewSquare(true, 0.35)
        d.hd = _espNewSquare(true, 1)
        if settings.ESP.Skeleton then
            for i = 1, 14 do
                d.sk[i] = _espNewLine()
                services._esp.setThickness(d.sk[i], 2)
            end
        end
        for i = 1, 8 do d.c[i] = _espNewLine() end
        for i = 1, 8 do services._esp.setThickness(d.c[i], 3) end
        for i = 1, 8 do services._esp.setLineFrom(d.c[i], services._vector2New(-50, -50)) services._esp.setLineTo(d.c[i], services._vector2New(-50, -50)) end
        d.hb = _espNewSquare(true, 0.6)
        services._esp.setColor(d.hb, _espBlack)
        d.hf = _espNewSquare(true, 1)
        d.ab = _espNewSquare(true, 0.6)
        services._esp.setColor(d.ab, _espBlack)
        d.af = _espNewSquare(true, 1)
        services._esp.setColor(d.af, services._color3FromRGB(52, 131, 235))
        d.tr = _espNewLine()
        services._esp.setThickness(d.tr, 1)
        services._esp.setTransparency(d.tr, 0.25)
        d.ll = _espNewLine()
        services._esp.setThickness(d.ll, 1)
        services._esp.setLineFrom(d.tr, services._vector2New(-50, -50))
        services._esp.setLineTo(d.tr, services._vector2New(-50, -50))
        services._esp.setLineFrom(d.ll, services._vector2New(-50, -50))
        services._esp.setLineTo(d.ll, services._vector2New(-50, -50))
        d.tx = _espNewText()
        d.ix = _espNewText()
        services._esp.setPosition(d.tx, services._vector2New(-50, -50))
        services._esp.setPosition(d.ix, services._vector2New(-50, -50))
        o.d = d
        state.ESPPool[v.UserId] = o
    end

    state._espSpawnDamage = function(o, d, amount, now, x, y)
        if not d.dmgPool then return end
        local entry
        if #d.dmg >= #d.dmgPool then
            entry = services._tableRemove(d.dmg, 1)
        else
            for i = 1, #d.dmgPool do
                if not d.dmgPool[i].active then
                    entry = d.dmgPool[i]
                    break
                end
            end
        end
        if not entry then return end
        entry.active = true
        entry.t0 = now
        entry.val = amount
        entry.dx = (services._mathRandom() * 2 - 1) * 18
        entry.tx.Text = "-" .. services._tostring(amount)
        services._esp.setColor(entry.tx, settings.ESP.DmgColor or services._color3FromRGB(255, 80, 80))
        services._esp.setTextSize(entry.tx, 16)
        services._esp.setTextTransparency(entry.tx, 0)
        services._esp.setPosition(entry.tx, services._vector2New(x + entry.dx, y))
        d.dmg[#d.dmg + 1] = entry
    end

    local function _espRemovePlayer(plr)
        local uid = plr.UserId
        local entry = state.ESPPlayerConnections[uid]
        if entry then
            if entry.CharacterAdded then services._pcall(function() entry.CharacterAdded:Disconnect() end) end
            if entry.Died then services._pcall(function() entry.Died:Disconnect() end) end
            state.ESPPlayerConnections[uid] = nil
        end
        state.ESPDeadCharacters[uid] = nil
        local o = state.ESPPool[uid]
        if o then
            _espDestroy(o)
            state.ESPPool[uid] = nil
        end
    end

    state._espRefreshPlayers = function()
        state._espPl = services._players:GetPlayers()
    end

    state._espResetCharacters = function()
        for uid, entry in services._pairs(state.ESPPlayerConnections) do
            if entry.CharacterAdded then services._pcall(function() entry.CharacterAdded:Disconnect() end) end
            if entry.Died then services._pcall(function() entry.Died:Disconnect() end) end
        end
        state.ESPPlayerConnections = {}
        state.ESPDeadCharacters = {}
    end

    for _, plr in services._ipairs(services._players:GetPlayers()) do
        _espWatchPlayer(plr)
    end
    state._espRefreshPlayers()
    services._tableInsert(state.Connections, services.Players.PlayerAdded:Connect(function(plr)
        _espWatchPlayer(plr)
        state._espRefreshPlayers()
    end))
    services._tableInsert(state.Connections, services.Players.PlayerRemoving:Connect(function(plr)
        _espRemovePlayer(plr)
        state._espRefreshPlayers()
    end))
end)()

state._espRender = CTN_NO_VIRTUALIZE(function()
    local okESP, espErr = services._pcall(function()
    local espOn = settings.ESP.Enabled and settings.ESP.Active
    if not espOn then
        if state._espStopRender then state._espStopRender() end
        return
    end
    _espWasOn = true
    if state.EspForceRebuild then
        state.EspForceRebuild = nil
        state.EspPoolRebuild = 0
        for uid, o in services._pairs(state.ESPPool) do
            _espDestroy(o)
            state.ESPPool[uid] = nil
        end
    end
    if not state.EspWasOnMirror then
        state.EspWasOnMirror = true
        state.EspPoolRebuild = 0
    end
    local espBox = settings.ESP.Box
    local espName = settings.ESP.Name
    local espHealth = settings.ESP.Health
    -- v386: Hood Customs has no armor - the armor bar/text is Da Hood only
    local espArmor = settings.ESP.Armor and state.GameProfile ~= services._profileHoodCustoms
    local espDist = settings.ESP.Distance
    local espTracer = settings.ESP.Tracer
    local espLook = settings.ESP.Look
    local espSkel = settings.ESP.Skeleton
    local espHeadDot = settings.ESP.HeadDot
    local cam = services._workspace.CurrentCamera
    if not cam then return end
    local camPos = cam.CFrame.Position
    local vp = cam.ViewportSize
    local fovTan = services._mathTan(services._mathRad(cam.FieldOfView / 2))
    do
        local gi = services.GuiService:GetGuiInset()
        _espInsetY = gi.Y
    end
    if state._espMyChar ~= LocalPlayer.Character or (state._espMyRoot and state._espMyRoot.Parent ~= LocalPlayer.Character) then
        state._espMyChar = LocalPlayer.Character
        state._espMyRoot = state._espMyChar and state._espMyChar:FindFirstChild(services._strHRP)
    end
    local myRoot = state._espMyRoot
    local _nowPL = services._osClock()
    for _, v in services._pairs(state._espPl or {}) do
        if v ~= LocalPlayer then
            local o = state.ESPPool[v.UserId]
            if v.Character and state.ESPDeadCharacters[v.UserId] == v.Character then
                if o then _espHideDraw(o) end
            elseif v.Character then
                local char = v.Character
                local previousRoot = o and o.root
                if o then services._esp.cacheParts(o, char, _nowPL) end
                local root = (o and o.root) or char:FindFirstChild(services._strHRP)
                if root then
                    local tag = _tagOf(v)
                    local espColor = settings.ESP.Color
                    if state._modSeen and state._modSeen[v.UserId] then
                        espColor = settings.ESP.ModColor
                    elseif tag == services._tagPriority then
                        espColor = services._color3FromRGB(255, 200, 90)
                    elseif tag == services._tagWhitelist then
                        espColor = services._color3FromRGB(80, 255, 180)
                    elseif tag == services._tagAutoTarget then
                        espColor = services._color3FromRGB(255, 90, 90)
                    end
                    if not o or not o.d or previousRoot ~= root then
                        if o then _espHideDraw(o) end
                        state._espCreatePlayer(v, char, root, o)
                        o = state.ESPPool[v.UserId]
                        if o then services._esp.cacheParts(o, char, _nowPL) end
                    end
                    if o and o.d then
                    o.root = root
                    local hum = o.hum
                    if o.lastColor ~= espColor then
                        o.lastColor = espColor
                        services._esp.setColor(o.d.tx, espColor)
                        services._esp.setColor(o.d.ix, espColor)
                    end
                    local d = o.d
                    local alive = not hum or hum.Health > 0
                    local pos2d, onScr = cam:WorldToViewportPoint(root.Position)
                    local pdOk = not myRoot or (myRoot.Position - root.Position).Magnitude <= settings.ESP.RenderDist
                    if alive and onScr and pdOk then
                        o._espHidden = false
                        local distV = (camPos - root.Position).Magnitude
                        local boxH = services._mathClamp(6.5 * (vp.Y / 2) / (fovTan * distV), 10, 900)
                        local boxW = boxH * 0.7
                        local x0 = pos2d.X - boxW / 2
                        local y0 = pos2d.Y - boxH / 2
                        local x1 = x0 + boxW
                        local y1 = y0 + boxH
                        local cl = services._mathClamp(boxH / 3.2, 8, 90)
                        -- v458: cysense-style damage numbers - every health
                        -- drop on this player pops a "-N" above the box that
                        -- rises and fades out over ~1.1s
                        if settings.ESP.DmgNumbers then
                            local _nowD = services._osClock()
                            local _hpN = (o.hvN and o.hvN.Value) or (hum and hum.Health or 0)
                            if o.hcN and o.hcN.Value < _hpN then _hpN = o.hcN.Value end
                            if o.lastHpRaw == nil then o.lastHpRaw = _hpN end
                            if _hpN < o.lastHpRaw - 0.5 and alive then
                                state._espSpawnDamage(o, d, services._mathFloor(o.lastHpRaw - _hpN + 0.5), _nowD, pos2d.X, y0 - 6)
                            end
                            o.lastHpRaw = _hpN
                            for i = #d.dmg, 1, -1 do
                                local e = d.dmg[i]
                                local age = _nowD - e.t0
                                if age > 1.1 then
                                    e.active = false
                                    e.tx.Visible = false
                                    services._tableRemove(d.dmg, i)
                                else
                                    services._esp.setPosition(e.tx, services._vector2New(pos2d.X + e.dx, y0 - 6 - age * 42))
                                    services._esp.setTextTransparency(e.tx, services._mathClamp(age / 1.1, 0, 1))
                                    e.tx.Visible = true
                                end
                            end
                        elseif #d.dmg > 0 then
                            for i = #d.dmg, 1, -1 do
                                d.dmg[i].active = false
                                d.dmg[i].tx.Visible = false
                                services._tableRemove(d.dmg, i)
                            end
                        end
                        if espBox then
                            local c = d.c
                            services._esp.setLineFrom(c[1], services._vector2New(x0, y0))                             services._esp.setLineTo(c[1], services._vector2New(x0 + cl, y0))
                            services._esp.setLineFrom(c[2], services._vector2New(x0, y0))                             services._esp.setLineTo(c[2], services._vector2New(x0, y0 + cl))
                            services._esp.setLineFrom(c[3], services._vector2New(x1, y0))                             services._esp.setLineTo(c[3], services._vector2New(x1 - cl, y0))
                            services._esp.setLineFrom(c[4], services._vector2New(x1, y0))                             services._esp.setLineTo(c[4], services._vector2New(x1, y0 + cl))
                            services._esp.setLineFrom(c[5], services._vector2New(x0, y1))                             services._esp.setLineTo(c[5], services._vector2New(x0 + cl, y1))
                            services._esp.setLineFrom(c[6], services._vector2New(x0, y1))                             services._esp.setLineTo(c[6], services._vector2New(x0, y1 - cl))
                            services._esp.setLineFrom(c[7], services._vector2New(x1, y1))                             services._esp.setLineTo(c[7], services._vector2New(x1 - cl, y1))
                            services._esp.setLineFrom(c[8], services._vector2New(x1, y1))                             services._esp.setLineTo(c[8], services._vector2New(x1, y1 - cl))
                            for i = 1, 8 do
                                services._esp.setColor(c[i], espColor)
                                c[i].Visible = true
                            end
                        elseif d.c[1].Visible then
                            for i = 1, 8 do d.c[i].Visible = false end
                        end
                        if espHealth then
                            -- v411: BodyEffects.Health sits at 100 for OTHER
                            -- players in Hood Customs - the value that drops on
                            -- your screen is Health_CLIENT, so take the lower
                            -- of the two. Direct reads only: the old form built
                            -- 2 closures per player per frame via pcall.
                            local _hpV = (o.hvN and o.hvN.Value) or (hum and hum.Health or 0)
                            if o.hcN and o.hcN.Value < _hpV then _hpV = o.hcN.Value end
                            local _hpMax = (o.mvN and o.mvN.Value and o.mvN.Value > 0) and o.mvN.Value or (hum and hum.MaxHealth or 100)
                            local frac = services._mathClamp(_hpV / services._mathMax(_hpMax, 1), 0, 1)
                            local hpKey = services._mathFloor(frac * 20 + 0.5)
                            if o.lastHpKey ~= hpKey then
                                o.lastHpKey = hpKey
                                services._esp.setColor(d.hf, services._color3FromRGB(services._mathFloor(255 * (1 - frac) + 0.5), services._mathFloor(255 * frac + 0.5), 0))
                            end
                            services._esp.setPosition(d.hb, services._vector2New(x0 - 8, y0))
                            services._esp.setSize(d.hb, services._vector2New(4, boxH))
                            d.hb.Visible = true
                            if frac > 0 then
                                services._esp.setPosition(d.hf, services._vector2New(x0 - 7, y0 + boxH * (1 - frac)))
                                services._esp.setSize(d.hf, services._vector2New(2, boxH * frac))
                                d.hf.Visible = true
                            else
                                d.hf.Visible = false
                            end
                        elseif d.hb.Visible then
                            d.hb.Visible = false
                            d.hf.Visible = false
                        end
                        if espArmor then
                            local ar = o.arN
                            if ar then
                                local frac = services._mathClamp(ar.Value / 100, 0, 1)
                                services._esp.setPosition(d.ab, services._vector2New(x1 + 4, y0))
                                services._esp.setSize(d.ab, services._vector2New(4, boxH))
                                d.ab.Visible = true
                                if frac > 0 then
                                    services._esp.setPosition(d.af, services._vector2New(x1 + 5, y0 + boxH * (1 - frac)))
                                    services._esp.setSize(d.af, services._vector2New(2, boxH * frac))
                                    d.af.Visible = true
                                else
                                    d.af.Visible = false
                                end
                            elseif d.ab.Visible then
                                d.ab.Visible = false
                                d.af.Visible = false
                            end
                        elseif d.ab.Visible then
                            d.ab.Visible = false
                            d.af.Visible = false
                        end
                        if espSkel then
                            services._esp.ensureSkeletonLines(d)
                            if o.skColor ~= espColor then
                                o.skColor = espColor
                                for _, sl in services._ipairs(d.sk) do
                                    services._esp.setColor(sl, espColor)
                                end
                            end
                            -- v556: Matcha-style skeleton ESP - Drawing lines
                            -- between the rig bones, resolved once per character
                            services._esp.cacheBones(o, char, _nowPL)
                            local bn = o.bones
                            if bn then
                                for bi = 1, #bn do
                                    local sl = d.sk[bi]
                                    local bp = bn[bi]
                                    local show = false
                                    if sl and bp and bp[1] and bp[2] then
                                        local pa, oka = cam:WorldToViewportPoint(bp[1].Position)
                                        local pb, okb = cam:WorldToViewportPoint(bp[2].Position)
                                        if oka and okb then
                                            services._esp.setLineFrom(sl, services._vector2New(pa.X, pa.Y))
                                            services._esp.setLineTo(sl, services._vector2New(pb.X, pb.Y))
                                            show = true
                                        end
                                    end
                                    if sl and sl.Visible ~= show then sl.Visible = show end
                                end
                                for si = #bn + 1, #d.sk do
                                    if d.sk[si] and d.sk[si].Visible then d.sk[si].Visible = false end
                                end
                            else
                                for _, l in services._ipairs(d.sk) do
                                    l.Visible = false
                                end
                            end
                        elseif #d.sk > 0 then
                            for _, l in services._ipairs(d.sk) do
                                l.Visible = false
                            end
                        end
                        if espHeadDot then
                            local headHd = o.head
                            if headHd then
                                local ph, okh = cam:WorldToViewportPoint(headHd.Position)
                                if okh then
                                    services._esp.setPosition(d.hdG, services._vector2New(ph.X - 6, ph.Y - 6))
                                    services._esp.setSize(d.hdG, services._vector2New(12, 12))
                                    services._esp.setColor(d.hdG, espColor)
                                    d.hdG.Visible = true
                                    services._esp.setPosition(d.hd, services._vector2New(ph.X - 2, ph.Y - 2))
                                    services._esp.setSize(d.hd, services._vector2New(4, 4))
                                    services._esp.setColor(d.hd, espColor)
                                    d.hd.Visible = true
                                elseif d.hd and d.hd.Visible then
                                    d.hd.Visible = false
                                    d.hdG.Visible = false
                                end
                            elseif d.hd and d.hd.Visible then
                                d.hd.Visible = false
                                d.hdG.Visible = false
                            end
                        elseif d.hd and d.hd.Visible then
                            d.hd.Visible = false
                            d.hdG.Visible = false
                        end
                        if espTracer then
                            services._esp.setLineFrom(d.tr, services._vector2New(pos2d.X, vp.Y))
                            services._esp.setLineTo(d.tr, services._vector2New(pos2d.X, y1))
                            services._esp.setColor(d.tr, espColor)
                            d.tr.Visible = true
                        elseif d.tr.Visible then
                            d.tr.Visible = false
                        end
                        if espLook then
                            local head = o.head
                            if head then
                                local lookLen = services._mathClamp(distV * 0.4, 1.5, 6)
                                local p1, ok1 = cam:WorldToViewportPoint(head.Position)
                                local p2, ok2 = cam:WorldToViewportPoint(head.Position + root.CFrame.LookVector * lookLen)
                                local okLen = (services._vector2New(p2.X, p2.Y) - services._vector2New(p1.X, p1.Y)).Magnitude <= services._mathMax(vp.X, vp.Y) * 0.3
                                if ok1 and ok2 and okLen then
                                    services._esp.setLineFrom(d.ll, services._vector2New(p1.X, p1.Y))
                                    services._esp.setLineTo(d.ll, services._vector2New(p2.X, p2.Y))
                                    services._esp.setColor(d.ll, espColor)
                                    d.ll.Visible = true
                                elseif d.ll.Visible then
                                    d.ll.Visible = false
                                end
                            elseif d.ll.Visible then
                                d.ll.Visible = false
                            end
                        elseif d.ll.Visible then
                            d.ll.Visible = false
                        end
                        if espName then
                            local now = services._osClock()
                            if now >= o.nextText then
                                o.nextText = now + 0.2
                                local nm = v.Name
                                if tag == services._tagPriority then
                                    nm = services._tagPRI .. nm
                                elseif tag == services._tagWhitelist then
                                    nm = services._tagWL .. nm
                                end
                                if o.lastText ~= nm then
                                    o.lastText = nm
                                    d.tx.Text = nm
                                end
                            end
                            services._esp.setPosition(d.tx, services._vector2New(pos2d.X, y0 - 18))
                            services._esp.setColor(d.tx, espColor)
                            d.tx.Visible = true
                        elseif d.tx.Visible then
                            d.tx.Visible = false
                        end
                        if espHealth or espArmor or espDist then
                            local now = services._osClock()
                            if now >= o.nextInfo then
                                o.nextInfo = now + 0.2
                                local info = _espText(v, tag, hum, espHealth, espArmor, espDist, myRoot, root, o)
                                if o.lastInfo ~= info then
                                    o.lastInfo = info
                                    d.ix.Text = info
                                end
                            end
                            services._esp.setPosition(d.ix, services._vector2New(pos2d.X, y1 + 4))
                            services._esp.setColor(d.ix, espColor)
                            d.ix.Visible = true
                        elseif d.ix.Visible then
                            d.ix.Visible = false
                        end
                    else
                        _espHideDraw(o)
                    end
                    end
                elseif o then
                    _espHideDraw(o)
                end
            elseif o then
                _espHideDraw(o)
            end
        end
    end
    do
        local _nowS = services._osClock()
        if _nowS - (state.EspStatLast or 0) >= 10 then
            state.EspStatLast = _nowS
            local _tracked, _drawn = 0, 0
            for _, o in services._pairs(state.ESPPool) do
                _tracked = _tracked + 1
                if o.d and o.d.c and o.d.c[1].Visible then _drawn = _drawn + 1 end
            end
            VAVILON_LOG("[Vavilon] ESP stats: " .. _drawn .. "/" .. _tracked .. " players drawn, mode=" .. (state.ESPDrawApi == false and "frames" or (state.ESPDrawApi and "Drawing" or "unset")))
        end
    end
    end)
    if not okESP then
        for _, o in services._pairs(state.ESPPool) do _espHideDraw(o) end
        if services._osClock() - (state.EspErrLast or 0) >= 5 then
            state.EspErrLast = services._osClock()
            VAVILON_LOG("[Vavilon] ESP error: " .. services._tostring(espErr))
        end
    end
end)

;(function()
    local _espRenderStepName = "VavilonESP_" .. tostring(state)
    local function _espStopRender()
        if state._espRenderConnection then
            services._pcall(function() state._espRenderConnection:Disconnect() end)
            state._espRenderConnection = nil
        end
        if state._espRenderBound then
            services._pcall(function() services._runService:UnbindFromRenderStep(_espRenderStepName) end)
            state._espRenderBound = false
        end
        _espWasOn = false
        state.EspWasOnMirror = false
        for _, o in services._pairs(state.ESPPool) do
            _espDestroy(o)
        end
        state.ESPPool = {}
        if state._espResetCharacters then state._espResetCharacters() end
        state._espStopped = true
    end

    local function _espSyncRender()
        local enabled = not state._killed and settings.ESP.Enabled and settings.ESP.Active
        if not enabled then
            if not state._espStopped or state._espRenderConnection or state._espRenderBound or services._next(state.ESPPool) then
                _espStopRender()
            end
            return
        end
        state._espStopped = false
        if state._espRenderBound then return end
        if state._espRenderConnection and state._espRenderConnection.Connected ~= false then return end
        if state._espRefreshPlayers then state._espRefreshPlayers() end
        if state._espWatchPlayer then
            for _, plr in services._ipairs(state._espPl or {}) do state._espWatchPlayer(plr) end
        end
        local bound = services._pcall(function()
            services._runService:BindToRenderStep(_espRenderStepName, Enum.RenderPriority.Camera.Value + 1, state._espRender)
        end)
        if bound then
            state._espRenderBound = true
        else
            state._espRenderConnection = services._runService.RenderStepped:Connect(state._espRender)
        end
    end

    state._espStopRender = _espStopRender
    state._espSyncRender = _espSyncRender
    services._tableInsert(state.Connections, services._runService.Heartbeat:Connect(function()
        _espSyncRender()
    end))
    _espSyncRender()
end)()

table.insert(state.Connections, services.RunService.Heartbeat:Connect(CTN_NO_VIRTUALIZE(function()
    if not settings.AutoArmor.Enabled then return end
    -- v373: Hood Customs has no armor at all (empty shop, no Armor value) -
    -- every tick was a pointless scan plus F9 spam
    if state.GameProfile == "HoodCustoms" then return end
    -- v540: copy probe - auto-armor only when the copy really has armor
    if state._isCopy and not (state._copyHas and state._copyHas.armor) then return end
    -- v211: stand down during a C stack overflow storm - shop teleports plus
    -- hooks were feeding the saturation (storms clustered around armor spam)
    do
        local _stAA = __ctnEnv.CTN_STORM_GET()
        if _stAA and os.clock() < (_stAA.t or 0) then return end
    end
    if state._shopBusy then return end
    local now = os.clock()
    if now < (state.AutoArmorNext or 0) then return end
    state.AutoArmorNext = now + 0.5
    local char = LocalPlayer.Character
    local be = char and char:FindFirstChild("BodyEffects")
    local armor = be and be:FindFirstChild("Armor")
    if not armor then return end
    -- v211: MaxArmorSeen must be a value we actually OBSERVED in this session
    -- (a real purchase / real armor). The old default 200 made the trigger
    -- threshold 40, so the buyer fired at armor=40/30/20 and bought armor we
    -- did not need. Unknown max = only buy when armor is basically empty.
    if armor.Value > (state.MaxArmorSeen or 0) then state.MaxArmorSeen = armor.Value end
    local _armMax = state.MaxArmorSeen
    if _armMax and _armMax > 0 then
        if armor.Value > _armMax * 0.2 then return end
    else
        if armor.Value > 5 then return end
    end
    do
        local ko = be and be:FindFirstChild("K.O")
        if ko and ko.Value then return end
    end
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if not (hum and root and hum.Health > 0) then return end
    if now - (state.AutoArmorLastTick or 0) >= 10 then
        state.AutoArmorLastTick = now
        VAVILON_LOG("[Vavilon] Auto Armor: tick (armor=" .. tostring(armor.Value) .. ")")
    end
    pcall(function()
        local shop = workspace:FindFirstChild("Ignored")
        shop = shop and shop:FindFirstChild("Shop")
        if not shop then
            VAVILON_LOG("[Vavilon] Auto Armor: Ignored.Shop not found (not Da Hood?)")
            return
        end
        -- v163: collect ALL armor stands and prefer the exact [Full Armor] stand -
        -- the first generic "armor" match could be another armor tier whose
        -- purchase path silently fails while we keep teleporting to it
        local cands = {}
        for _, item in ipairs(shop:GetChildren()) do
            if item.Name:lower():find("armor") then cands[#cands + 1] = item end
        end
        table.sort(cands, function(a, b)
            local af = a.Name:lower():find("full armor") and 0 or 1
            local bf = b.Name:lower():find("full armor") and 0 or 1
            return af < bf
        end)
        local found = false
        for _, item in ipairs(cands) do
            local lname = item.Name:lower()
            if lname:find("armor") then
                local head = item:FindFirstChild("Head") or item:FindFirstChildWhichIsA("BasePart")
                local cd = item:FindFirstChildOfClass("ClickDetector")
                local prompts = {}
                for _, d in ipairs(item:GetDescendants()) do
                    if d:IsA("ProximityPrompt") then prompts[#prompts + 1] = d end
                    if not cd and d:IsA("ClickDetector") then cd = d end
                end
                if head and (cd or #prompts > 0) then
                    found = true
                    -- v181: remember the armor value we came in with - the old
                    -- success check (armor.Value > 0) was always true (armor is
                    -- 20 here), every attempt "succeeded", the fail counter
                    -- reset and the loop teleported us to the shop and back
                    -- every ~2s forever. That nonstop CFrame teleporting is
                    -- exactly what the v168 bisect flagged as the replication-
                    -- break trigger, and the 06:15 log shows it firing nonstop.
                    local _pre = armor.Value
                    -- v195: broke = never teleport. The v194 log showed 4 shop
                    -- teleports in 6s on a failed purchase right before the husk
                    -- wave; a cash check stops the ping-pong at the source.
                    local _price = tonumber(item.Name:match("%$(%d+)"))
                    local _cash = nil
                    pcall(function() _cash = LocalPlayer.DataFolder.Currency.Value end)
                    if _price and _cash and _cash < _price then
                        state.AutoArmorFails = (state.AutoArmorFails or 0) + 1
                        if state.AutoArmorFails >= 2 then
                            state.AutoArmorFails = 0
                            state.AutoArmorBackoff = math.max(state.AutoArmorBackoff or 60, 60)
                            state.AutoArmorNext = os.clock() + state.AutoArmorBackoff
                            VAVILON_LOG("[Vavilon] Auto Armor: cash " .. tostring(_cash) .. " < price " .. tostring(_price) .. " - no shop teleport (replication safety), retrying in " .. tostring(state.AutoArmorBackoff) .. "s")
                        else
                            VAVILON_LOG("[Vavilon] Auto Armor: cash " .. tostring(_cash) .. " < price " .. tostring(_price) .. " - no shop teleport (replication safety)")
                        end
                        break
                    end
                    VAVILON_LOG("[Vavilon] Auto Armor: attempting purchase of '" .. item.Name .. "' (armor=" .. tostring(armor.Value) .. ")")
                    state._shopTps = (state._shopTps or 0) + 1
                    -- v194: log every shop teleport - v168 bisect flagged this
                    -- CFrame ping-pong as the replication-break trigger, and
                    -- the husk wave right after eject must be correlatable
                    -- against these lines in F9.
                    VAVILON_LOG("[Vavilon] Auto Armor: shop teleport #" .. tostring(state._shopTps))
                    local old = root.CFrame
                    state._shopBusy = true
                    state.AutoArmorLastTp = os.clock()
                    pcall(function() hum:UnequipTools() end)
                    -- v196 SwagMode port: stand ClickDetectors only activate when
                    -- we stand BELOW the stand head (-5), not hovering above it -
                    -- the +3 offset is why clicks silently never registered
                    state._safeTP(CFrame.new(head.Position - Vector3.new(0, 5, 0)))
                    pcall(function() root.AssemblyLinearVelocity = Vector3.zero end)
                    -- v196: click every frame until the armor value actually rises
                    -- (SwagMode pattern), abort the instant cash runs out
                    -- v283: back to the old pacing (30 frames, no added waits) - the
                    -- v281 4s loop held the player at the shop and felt broken
                    local _abortedKo = false
                    for _ = 1, 30 do
                        if armor.Value > _pre then break end
                        if state._shopKilled(char) then _abortedKo = true break end
                        local _c2 = nil
                        pcall(function() _c2 = LocalPlayer.DataFolder.Currency.Value end)
                        if _price and _c2 and _c2 < _price then
                            VAVILON_LOG("[Vavilon] Auto Armor: cash ran out mid-purchase - aborting (replication safety)")
                            break
                        end
                        for _, prompt in ipairs(prompts) do
                            pcall(function() prompt.HoldDuration = 0 end)
                            pcall(fireproximityprompt, prompt)
                        end
                        if cd then
                            pcall(fireclickdetector, cd)
                        end
                        task.wait()
                    end
                    state._safeTP(old)
                    state._shopBusy = nil
                    local _cashAfter = nil
                    pcall(function() _cashAfter = LocalPlayer.DataFolder.Currency.Value end)
                    if armor.Value > _pre then
                        -- v199: success was silent before - F9 could not tell a
                        -- real purchase from a silent no-op
                        state.AutoArmorFails = 0
                        state.AutoArmorBackoff = nil
                        VAVILON_LOG("[Vavilon] Auto Armor: PURCHASED (armor=" .. tostring(armor.Value) .. (type(_cashAfter) == "number" and (", cash left $" .. tostring(_cashAfter)) or "") .. ")")
                    elseif _abortedKo then
                        -- v199: getting knocked mid-purchase is combat, not a
                        -- broken buyer - do not feed the fail counter, but avoid
                        -- an instant re-teleport ping-pong under fire
                        state._armorKoAborts = (state._armorKoAborts or 0) + 1
                        VAVILON_LOG("[Vavilon] Auto Armor: aborted - knocked/died mid-purchase (" .. tostring(state._armorKoAborts) .. ")")
                        if state._armorKoAborts >= 4 then
                            state._armorKoAborts = 0
                            state.AutoArmorNext = os.clock() + 10
                            VAVILON_LOG("[Vavilon] Auto Armor: too many knock aborts - cooling down 10s")
                        end
                    else
                        state.AutoArmorFails = (state.AutoArmorFails or 0) + 1
                        if state.AutoArmorFails >= 4 then
                            state.AutoArmorFails = 0
                            state.AutoArmorBackoff = math.min((state.AutoArmorBackoff or 30) * 2, 300)
                            state.AutoArmorNext = os.clock() + state.AutoArmorBackoff
                            if type(_cashAfter) == "number" and _price and _cashAfter < _price then
                                VAVILON_LOG("[Vavilon] Auto Armor: CASH EMPTY (have $" .. tostring(_cashAfter) .. ", need $" .. tostring(_price) .. ") - waiting " .. tostring(state.AutoArmorBackoff) .. "s")
                            else
                                VAVILON_LOG("[Vavilon] Auto Armor: purchase not registering (armor stayed " .. tostring(armor.Value) .. ", cash=" .. tostring(_cashAfter) .. "), retrying in " .. tostring(state.AutoArmorBackoff) .. "s")
                            end
                        end
                    end
                    break
                else
                    if os.clock() - (state.AutoArmorLastPartial or 0) >= 60 then
                        state.AutoArmorLastPartial = os.clock()
                        local kids = {}
                        for _, ch in ipairs(item:GetChildren()) do
                            kids[#kids + 1] = ch.Name .. "(" .. ch.ClassName .. ")"
                        end
                        VAVILON_LOG("[Vavilon] Auto Armor: matched '" .. item.Name .. "' but no usable trigger (head=" .. tostring(head ~= nil) .. " detector=" .. tostring(cd ~= nil) .. " prompts=" .. tostring(#prompts) .. "): " .. table.concat(kids, ", "))
                    end
                end
            end
        end
        if not found and os.clock() - (state.AutoArmorLastDump or 0) >= 60 then
            state.AutoArmorLastDump = os.clock()
            local names = {}
            for i, item in ipairs(shop:GetChildren()) do
                if i > 15 then break end
                names[#names + 1] = item.Name
            end
            VAVILON_LOG("[Vavilon] Auto Armor: no usable shop item (" .. tostring(#shop:GetChildren()) .. " children): " .. table.concat(names, ", "))
        end
    end)
    -- v185: this used to unconditionally overwrite the backoff that may have
    -- just been set inside the pcall (30s..300s) back down to +1.5s, so the
    -- "retrying in 240s" message was followed by attempts 2 seconds later
    -- (seen in the 06:27 F9 log). Only bump the cadence if no longer backoff
    -- is already scheduled.
    -- v211: minimum 10s between shop teleports - the old 1.5s cadence
    -- ping-ponged us to the shop every 2s (teleports #1..#27 in the F9 log).
    -- A longer backoff scheduled by the fail counters is never overwritten.
    if state.AutoArmorLastTp and os.clock() - state.AutoArmorLastTp < 60 then
        if (state.AutoArmorNext or 0) < state.AutoArmorLastTp + 10 then
            state.AutoArmorNext = state.AutoArmorLastTp + 10
        end
    elseif (state.AutoArmorNext or 0) < os.clock() + 1.5 then
        state.AutoArmorNext = os.clock() + 1.5
    end
end)))

state._hasTool = function(itemName)
    local target = itemName:lower():gsub("%s+", ""):gsub("%[", ""):gsub("%]", "")
    local function scan(container)
        if not container then return false end
        for _, t in ipairs(container:GetChildren()) do
            if t:IsA("Tool") then
                local tn = t.Name:lower():gsub("%s+", ""):gsub("%[", ""):gsub("%]", "")
                if tn == target then return true end
            end
        end
        return false
    end
    return scan(LocalPlayer.Character) or scan(LocalPlayer:FindFirstChildOfClass("Backpack"))
end

state._gunAmmoOf = function(tool)
    if not tool then return nil end
    state.AmmoMaxSeen = state.AmmoMaxSeen or setmetatable({}, { __mode = "k" })
    local _vA = nil
    do
        local okA, attrA = pcall(function() return tool:GetAttribute("Ammo") end)
        if okA and type(attrA) == "number" then _vA = attrA end
    end
    if not _vA then
        local v = tool:FindFirstChild("Ammo")
        if v and (v:IsA("IntValue") or v:IsA("NumberValue")) then _vA = v.Value end
    end
    if not _vA then
        for _, c in ipairs(tool:GetChildren()) do
            if (c:IsA("IntValue") or c:IsA("NumberValue")) and c.Name:lower():find("ammo") then _vA = c.Value break end
        end
    end
    if _vA then
        -- v140: remember each gun's own max - the shop must not chase a target above it
        local ms = state.AmmoMaxSeen[tool]
        if not ms or _vA > ms then state.AmmoMaxSeen[tool] = _vA end
    end
    return _vA
end

-- v281: the tool "Ammo" value is the MAGAZINE (0/40 = mag 0, reserve 40) - the
-- RESERVE lives in DataFolder.Inventory[gun name]. The restock trigger must
-- read it: buy only when BOTH are empty, reload while the reserve holds.
state._gunReserveOf = function(tool)
    if not tool then return nil end
    local okR, r = pcall(function()
        local inv = LocalPlayer:FindFirstChild("DataFolder") and LocalPlayer.DataFolder:FindFirstChild("Inventory")
        local slot = inv and inv:FindFirstChild(tool.Name)
        return slot and tonumber(slot.Value) or nil
    end)
    if okR then return r end
    return nil
end

state._shopKilled = function(char)
    if not char then return true end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if not hum or hum.Health <= 0 then return true end
    local be = char:FindFirstChild("BodyEffects")
    local ko = be and be:FindFirstChild("K.O")
    return (ko and ko.Value) == true
end

-- v199: is this still an UNFINISHED, stompable body? The old passes fired
-- a blind 5-stomp burst every tick, so after the killing stomp they kept
-- unloading 4-5 extra stomps into an already-stomped target. Now every
-- stomp re-checks: body gone / K.O cleared / humanoid dead -> stop.
state._stompable = function(c)
    if not c or not c.Parent then return false end
    local be = c:FindFirstChild("BodyEffects")
    local ko = be and be:FindFirstChild("K.O")
    if ko then
        if not ko.Value then return false end
    else
        -- v548: copies rename K.O - universal down check (dead humanoid /
        -- ragdoll state), same fallback camlock has used since v539
        -- v550: a launched or falling ALIVE player is also in the Physics
        -- state for a moment - require the body to be nearly still before
        -- we glue and stomp it
        if not _camIsKnocked(c) then return false end
        local h550 = c:FindFirstChildOfClass("Humanoid")
        local r550 = c:FindFirstChild("HumanoidRootPart")
        if h550 and h550.Health > 0 and r550 and r550.AssemblyLinearVelocity.Magnitude > 12 then return false end
    end
    local h = c:FindFirstChildOfClass("Humanoid")
    if h and h.Health <= 0 then return false end
    return true
end

-- v142: count-based ammo buy - click each matching [X Ammo] stand exactly N times.
-- No ammo-value chasing at all (chasing caused the endless-TP bug: wallet/clipboard/phone
-- in the tool list never report ammo, so the old needAny check was always true).
state._shopBuyAmmo = function(count)
    local n = math.clamp(math.floor(tonumber(count) or 0), 0, 10)
    if n <= 0 then return true end
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if not (hum and root and hum.Health > 0) then return false end
    local shop = workspace:FindFirstChild("Ignored")
    shop = shop and shop:FindFirstChild("Shop")
    if not shop then return false end
    local owned = {}
    local function scan2(container)
        if not container then return end
        for _, t in ipairs(container:GetChildren()) do
            if t:IsA("Tool") then
                local tn = t.Name:lower():gsub("%s+", ""):gsub("%[", ""):gsub("%]", "")
                owned[tn] = true
            end
        end
    end
    scan2(char)
    scan2(LocalPlayer:FindFirstChildOfClass("Backpack"))
    -- pass 1: collect [X Ammo] stands for owned guns only - no CFrame touched unless a match exists
    local stands = {}
    for _, item in ipairs(shop:GetChildren()) do
        local bn = item.Name:match("%[([^%]]+)%]")
        if bn then
            local nb = bn:lower():gsub("%s+", "")
            if nb:sub(-4) == "ammo" and owned[nb:sub(1, -5)] then
                stands[#stands + 1] = item
            end
        end
    end
    if #stands == 0 then return true end
    -- v195: broke = never teleport (same replication safety as Auto Armor)
    local _cashAA = nil
    pcall(function() _cashAA = LocalPlayer.DataFolder.Currency.Value end)
    local _priceAA = nil
    for _, item in ipairs(stands) do
        local _p = tonumber(item.Name:match("%$(%d+)"))
        if _p and (_priceAA == nil or _p > _priceAA) then _priceAA = _p end
    end
    if _cashAA ~= nil and _priceAA and _cashAA < _priceAA then
        VAVILON_LOG("[Vavilon] Shop: cash " .. tostring(_cashAA) .. " < ammo price " .. tostring(_priceAA) .. " - no shop teleport (replication safety)")
        state.ShopCooldown.Ammo = os.clock() + 30
        return false
    end
    local old = root.CFrame
    state._shopBusy = true
    pcall(function() hum:UnequipTools() end)
    local ok = true
    for _, item in ipairs(stands) do
        if state._shopKilled(char) then ok = false break end
        local part = item:FindFirstChild("Head") or item:FindFirstChildWhichIsA("BasePart")
        local cds, prompts = {}, {}
        for _, d in ipairs(item:GetDescendants()) do
            if d:IsA("ClickDetector") then cds[#cds + 1] = d end
            if d:IsA("ProximityPrompt") then prompts[#prompts + 1] = d end
        end
        if #cds > 0 or #prompts > 0 then
            if part then
                state._safeTP(CFrame.new(part.Position - Vector3.new(0, 3, 0)))
                pcall(function() root.AssemblyLinearVelocity = Vector3.zero end)
            end
            task.wait(0.03)
            for _ = 1, n do
                if state._shopKilled(char) then ok = false break end
                local _cAA = nil
                pcall(function() _cAA = LocalPlayer.DataFolder.Currency.Value end)
                if _priceAA and _cAA and _cAA < _priceAA then
                    VAVILON_LOG("[Vavilon] Shop: cash ran out mid ammo-buy - aborting (replication safety)")
                    ok = false
                    break
                end
                -- v143: 0-delay prompts + spaced double-click so BOTH purchases register
                for _, prompt in ipairs(prompts) do
                    pcall(function() prompt.HoldDuration = 0 end)
                    pcall(fireproximityprompt, prompt)
                end
                for _, cd in ipairs(cds) do pcall(fireclickdetector, cd) end
                task.wait(0.03)
                for _, cd in ipairs(cds) do pcall(fireclickdetector, cd) end
                if part and (root.CFrame.Position - (part.Position - Vector3.new(0, 3, 0))).Magnitude > 8 then
                    state._safeTP(CFrame.new(part.Position - Vector3.new(0, 3, 0)))
                    pcall(function() root.AssemblyLinearVelocity = Vector3.zero end)
                end
                task.wait(0.08)
            end
            if not ok then break end
        end
    end
    state._safeTP(old)
    state._shopBusy = nil
    return ok
end

state._shopBuyTimes = function(itemName, count)
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if not (hum and root and hum.Health > 0) then return false end
    local shop = workspace:FindFirstChild("Ignored")
    shop = shop and shop:FindFirstChild("Shop")
    if not shop then return false end
    local lname = itemName:lower():gsub("%s+", "")
    for _, item in ipairs(shop:GetChildren()) do
        local bn = item.Name:match("%[([^%]]+)%]")
        if bn and bn:lower():gsub("%s+", "") == lname then
            local part = item:FindFirstChild("Head") or item:FindFirstChildWhichIsA("BasePart")
            local cds, prompts = {}, {}
            for _, d in ipairs(item:GetDescendants()) do
                if d:IsA("ClickDetector") then cds[#cds + 1] = d end
                if d:IsA("ProximityPrompt") then prompts[#prompts + 1] = d end
            end
            if (part and #cds > 0) or #prompts > 0 then
                local old = root.CFrame
                state._shopBusy = true
                pcall(function() hum:UnequipTools() end)
                if part then
                    state._safeTP(CFrame.new(part.Position - Vector3.new(0, 3, 0)))
                    pcall(function() root.AssemblyLinearVelocity = Vector3.zero end)
                end
                task.wait(0.03)
                for _ = 1, count do
                    for _, prompt in ipairs(prompts) do
                        pcall(function() prompt.HoldDuration = 0 end)
                        pcall(fireproximityprompt, prompt)
                    end
                    for _, cd in ipairs(cds) do pcall(fireclickdetector, cd) end
                    if state._shopKilled(char) then state._safeTP(old) state._shopBusy = nil return false end
                    if part and (root.CFrame.Position - (part.Position - Vector3.new(0, 3, 0))).Magnitude > 8 then
                        state._safeTP(CFrame.new(part.Position - Vector3.new(0, 3, 0)))
                        pcall(function() root.AssemblyLinearVelocity = Vector3.zero end)
                    end
                    task.wait(0.08)
                end
                state._safeTP(old)
                state._shopBusy = nil
                return true
            end
            return false
        end
    end
    do
        if os.clock() - (state.ShopAmmoDumpLast or 0) >= 60 then
            state.ShopAmmoDumpLast = os.clock()
            local names = {}
            for _, item in ipairs(shop:GetChildren()) do
                names[#names + 1] = item.Name
            end
            VAVILON_LOG("[Vavilon] Shop: item not found. Shop item names: " .. table.concat(names, " | "))
        end
    end
    return false
end

state._shopBuy = function(itemName)
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if not (hum and root and hum.Health > 0) then return false end
    local shop = workspace:FindFirstChild("Ignored")
    shop = shop and shop:FindFirstChild("Shop")
    if not shop then return false end
    -- v137: already own it - do not touch CFrame at all
    if state._hasTool(itemName) then state._shopBuyFound = true return true end
    local lname = itemName:lower():gsub("%s+", "")
    state._shopBuyFound = false
    for _, item in ipairs(shop:GetChildren()) do
        local bn = item.Name:match("%[([^%]]+)%]")
        if bn and bn:lower():gsub("%s+", "") == lname then
            state._shopBuyFound = true
            local _priceB = tonumber(item.Name:match("%$(%d+)"))
            local part = item:FindFirstChild("Head") or item:FindFirstChildWhichIsA("BasePart")
            local cds, prompts = {}, {}
            for _, d in ipairs(item:GetDescendants()) do
                if d:IsA("ClickDetector") then cds[#cds + 1] = d end
                if d:IsA("ProximityPrompt") then prompts[#prompts + 1] = d end
            end
            if (part and #cds > 0) or #prompts > 0 then
                local old = root.CFrame
                state._shopBusy = true
                pcall(function() hum:UnequipTools() end)
                -- v168: NO distance-override clicks. The v127/v141 "buy from range"
                -- bursts fired fireclickdetector with a 5000-stud distance override -
                -- a prime Da Hood anti-cheat flag candidate. The user's one-feature
                -- bisect proved Auto Buy is the trigger for the post-eject replication
                -- break (plasticine + Bike error storm), and this override was the one
                -- thing Auto Buy did differently from every other purchase path.
                -- Always teleport to the stand and click normally instead.
                if part then
                    state._safeTP(CFrame.new(part.Position - Vector3.new(0, 3, 0)))
                    pcall(function() root.AssemblyLinearVelocity = Vector3.zero end)
                end
                task.wait(0.03)
                -- v141: double-fire per tick, half the wall time
                for _ = 1, 10 do
                    if state._shopKilled(char) then state._safeTP(old) state._shopBusy = nil return false end
                    local _cB = nil
                    pcall(function() _cB = LocalPlayer.DataFolder.Currency.Value end)
                    if _priceB and _cB and _cB < _priceB then
                        VAVILON_LOG("[Vavilon] Shop: cash ran out mid-buy - aborting (replication safety)")
                        state._safeTP(old)
                        state._shopBusy = nil
                        return false
                    end
                    if state._hasTool(itemName) then break end
                    for _, prompt in ipairs(prompts) do
                        pcall(function() prompt.HoldDuration = 0 end)
                        pcall(fireproximityprompt, prompt)
                    end
                    for _, cd in ipairs(cds) do pcall(fireclickdetector, cd) end
                    task.wait(0.03)
                    for _, cd in ipairs(cds) do pcall(fireclickdetector, cd) end
                    if state._shopKilled(char) then state._safeTP(old) state._shopBusy = nil return false end
                    if part and (root.CFrame.Position - (part.Position - Vector3.new(0, 3, 0))).Magnitude > 8 then
                        state._safeTP(CFrame.new(part.Position - Vector3.new(0, 3, 0)))
                        pcall(function() root.AssemblyLinearVelocity = Vector3.zero end)
                    end
                    task.wait(0.08)
                end
                state._safeTP(old)
                state._shopBusy = nil
                local got = state._hasTool(itemName)
                if not got and os.clock() - (state.ShopStructLast or 0) >= 60 then
                    state.ShopStructLast = os.clock()
                    local kinds = {}
                    for _, d in ipairs(item:GetDescendants()) do
                        kinds[#kinds + 1] = d.ClassName
                    end
                    VAVILON_LOG("[Vavilon] Shop: purchase of [" .. itemName .. "] did not register. Item contains: " .. table.concat(kinds, ", "))
                end
                return got
            end
            return false
        end
    end
    if os.clock() - (state.ShopDumpLast or 0) >= 60 then
        state.ShopDumpLast = os.clock()
        local first = itemName:lower():match("^%S+") or ""
        local names = {}
        for _, item in ipairs(shop:GetChildren()) do
            local bn = item.Name:match("^%[(.+)%]")
            if bn and bn:lower():find(first, 1, true) and #names < 10 then names[#names + 1] = bn end
        end
        if #names == 0 then
            for _, item in ipairs(shop:GetChildren()) do
                local bn = item.Name:match("^%[(.+)%]")
                if bn and #names < 30 then names[#names + 1] = bn end
            end
        end
        VAVILON_LOG("[Vavilon] Shop: '" .. itemName .. "' not found in Ignored.Shop. Shop item names: " .. table.concat(names, " | "))
    end
    return false
end

table.insert(state.Connections, services.RunService.Heartbeat:Connect(CTN_NO_VIRTUALIZE(function()
    -- v211: stand down during a C stack overflow storm (same reason as Auto Armor)
    do
        local _stSC = __ctnEnv.CTN_STORM_GET()
        if _stSC and os.clock() < (_stSC.t or 0) then return end
    end
    state.ShopCooldown = state.ShopCooldown or {}
    local now = os.clock()
    if now < (state.ShopNext or 0) then return end
    state.ShopNext = now + 0.1
    local hasAny = false
    for _, on in pairs(settings.Shop.Auto) do
        if on then hasAny = true break end
    end
    if not hasAny and (settings.Shop.AmmoCount or 0) <= 0 then return end
    if state._shopBusy then return end
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not (hum and hum.Health > 0 and char and char:FindFirstChild("HumanoidRootPart")) then return end
    do
        local beAB = char:FindFirstChild("BodyEffects")
        local koAB = beAB and beAB:FindFirstChild("K.O")
        if koAB and koAB.Value then return end
    end
    for itemName, on in pairs(settings.Shop.Auto) do
        if on and now >= (state.ShopCooldown[itemName] or 0) then
            local need = not state._hasTool(itemName)
            if need then
                local ok, existed = false, true
                ok = state._shopBuy(itemName)
                existed = state._shopBuyFound
                if ok then
                    state.ShopCooldown[itemName] = nil
                elseif existed then
                    state.ShopCooldown[itemName] = os.clock() + 5
                else
                    state.ShopCooldown[itemName] = os.clock() + 30
                end
                break
            end
        end
        -- v142: count-based ammo - pending is armed on spawn / button only, so it buys
        -- exactly once per cycle and can never chase values in a loop
        if (settings.Shop.AmmoCount or 0) > 0 and state.ShopAmmoPending and now >= (state.ShopCooldown.Ammo or 0) then
            local gunsDone = true
            for gname, on in pairs(settings.Shop.Auto) do
                if on and not state._hasTool(gname) then gunsDone = false break end
            end
            if gunsDone then
                -- v211: never buy above the configured amount - the AT restock
                -- trigger could stack with the respawn restock and pile up
                -- hundreds of spare ammo
                -- v281: count the DataFolder.Inventory RESERVE too - a gun parked
                -- in the backpack with a full magazine and a full reserve must
                -- cancel the pending buy, the mag-only sum could not see it
                local _ammoTotal = 0
                local _resNames = {}
                -- v293: with the AT Gun picker set, count ONLY that gun - the old
                -- sum over every gun cancelled the buy while the chosen gun was dry
                local _gunSel = settings.AutoTarget.Gun or ""
                local _cc = LocalPlayer.Character
                for _, _cont in ipairs({ _cc, LocalPlayer:FindFirstChildOfClass("Backpack") }) do
                    if _cont then
                        for _, t in ipairs(_cont:GetChildren()) do
                            if t:IsA("Tool") and t.Name == _gunSel then
                                _ammoTotal = _ammoTotal + (state._gunAmmoOf(t) or 0)
                                if not _resNames[t.Name] then
                                    _resNames[t.Name] = true
                                    _ammoTotal = _ammoTotal + (state._gunReserveOf(t) or 0)
                                end
                            end
                        end
                    end
                end
                if _ammoTotal >= (settings.Shop.AmmoCount or 0) then
                    state.ShopAmmoPending = nil
                    state.ShopCooldown.Ammo = nil
                elseif state._shopBuyAmmo(settings.Shop.AmmoCount) then
                    state.ShopAmmoPending = nil
                    state.ShopCooldown.Ammo = nil
                else
                    state.ShopCooldown.Ammo = os.clock() + 5
                end
            end
        end
    end
end)))

table.insert(state.Connections, LocalPlayer.CharacterAdded:Connect(function()
    if (settings.Shop.AmmoCount or 0) > 0 then state.ShopAmmoPending = true end
end))

-- v169: one shared reload action - a REAL R keypress (VirtualInputManager, Velocity
-- supports it) plus the legacy Reload remote as fallback. The bare remote never
-- restores client ammo, which is why Auto Reload looked dead even though the F9
-- line proved it fired.
state._pressReload = function()
    pcall(function()
        local vim = state._vim
        if not vim then
            vim = game:GetService("VirtualInputManager")
            state._vim = vim
        end
        vim:SendKeyEvent(true, Enum.KeyCode.R, false, game)
        task.delay(0.05, function()
            pcall(function() vim:SendKeyEvent(false, Enum.KeyCode.R, false, game) end)
        end)
    end)
    pcall(function()
        local mainAR = state._mainRemoteOf()
        if mainAR then mainAR:FireServer(state._reloadCmd or "Reload") end
    end)
end

-- v545: copies rename the Stomp remote - a real E keypress uses the game's
-- own stomp bind and works no matter what the remote command is called
state._pressStomp = function()
    pcall(function()
        local vim = state._vim
        if not vim then
            vim = game:GetService("VirtualInputManager")
            state._vim = vim
        end
        vim:SendKeyEvent(true, Enum.KeyCode.E, false, game)
        task.delay(0.05, function()
            pcall(function() vim:SendKeyEvent(false, Enum.KeyCode.E, false, game) end)
        end)
    end)
end

-- v423: unreadable-ammo reload fallback - HC guns report nil ammo ("Auto
-- Reload: ammo of [Revolver] unreadable (nil)"), and BOTH reload triggers
-- need ammo <= 0, so with nil they never fired at all. We count Activations
-- per gun and reload once the gun's mag size is spent (config mag, default 12).
state._arMagOf = function(tool)
    if not tool then return 12 end
    local cfg = state._gunCfgOf(tool.Name)
    return (cfg and cfg.mag) or 12
end
state._arCountShot = function(tool)
    -- v463: auto reload is an Auto Target sub-feature - with Auto Target off
    -- it must never touch the gun (that was the phantom reloads in Da Hood)
    if not settings.AutoTarget.Enabled or settings.AutoTarget.AutoReload == false then return end
    if not tool then return end
    -- v441: while a reload is settling, STOP counting shots - without this
    -- the counter refilled during the reload animation and the log spammed
    -- "mag spent - reloading" every second
    if os.clock() < (state._arNilHold or 0) then return end
    state._arShots = state._arShots or setmetatable({}, { __mode = "k" })
    state._arShots[tool] = (state._arShots[tool] or 0) + 1
    if state._arShots[tool] >= state._arMagOf(tool) then
        state._arShots[tool] = 0
        if os.clock() >= (state._arNilCd or 0) then
            state._arNilCd = os.clock() + 1
            state._arNilHold = os.clock() + 2.5
            state._pressReload()
            VAVILON_LOG("[Vavilon] Auto Reload: " .. tostring(tool.Name) .. " mag spent (ammo unreadable) - reloading")
        end
    end
end

-- v422: shop lock watchdog - a death DURING a shop purchase (auto armor /
-- ammo run right after respawn) destroys the character mid-yield, the
-- `state._safeTP(old)` restore throws OUTSIDE its pcall and state._shopBusy
-- stays true FOREVER. _shopBusy gates the whole Auto Target tick, the orbit
-- and auto reload - that was the "AT dies after a few deaths" report. A
-- purchase never takes more than ~2s, so a lock older than 8s is a leak.
table.insert(state.Connections, services.RunService.Heartbeat:Connect(CTN_NO_VIRTUALIZE(function()
    if state._shopBusy then
        local _t0 = state._shopBusyAt
        if not _t0 then
            state._shopBusyAt = os.clock()
        elseif os.clock() - _t0 > 8 then
            state._shopBusy = nil
            state._shopBusyAt = nil
            VAVILON_LOG("[Vavilon] Shop: busy lock stuck over 8s - force-released (it was blocking Auto Target)")
        end
    elseif state._shopBusyAt then
        state._shopBusyAt = nil
    end
end)))

-- v415: standalone auto reload watcher - the Auto Target pass only reloads
-- while Auto Target is actively hunting; this one covers plain shooting too
table.insert(state.Connections, services.RunService.Heartbeat:Connect(CTN_NO_VIRTUALIZE(function()
    -- v463: gated by Auto Target being ON - the watcher fired even when the
    -- whole feature was disabled (no toggle visible in the menu, reloads
    -- happening anyway)
    if not settings.AutoTarget.Enabled or settings.AutoTarget.AutoReload == false then return end
    if os.clock() < (state._arNext or 0) then return end
    state._arNext = os.clock() + 0.5
    local ch = LocalPlayer.Character
    local hum = ch and ch:FindFirstChildOfClass("Humanoid")
    if not hum or hum.Health <= 0 then return end
    local t = ch:FindFirstChildOfClass("Tool")
    if not t then return end
    local ammo = state._gunAmmoOf(t)
    if ammo == nil or ammo > 0 then return end
    local okRes, res = pcall(state._gunReserveOf, t)
    if okRes and res ~= nil and res <= 0 then return end
    if os.clock() < (state._arCd or 0) then return end
    state._arCd = os.clock() + 2.5
    state._pressReload()
    VAVILON_LOG("[Vavilon] Auto Reload: " .. tostring(t.Name) .. " empty - reloading")
end)))

-- v415: damage feed - on a health drop, guess the shooter (nearest player with
-- a clear head ray to our root, tool holder preferred, whitelist excluded) and
-- toast "u got damaged from <Name>" (it lands in the session log too)
do
    local _dmgHp, _dmgNext = nil, 0
    table.insert(state.Connections, services.RunService.Heartbeat:Connect(CTN_NO_VIRTUALIZE(function()
        if settings.Misc.DamageFeed == false then _dmgHp = nil return end
        local ch = LocalPlayer.Character
        local hum = ch and ch:FindFirstChildOfClass("Humanoid")
        if not hum or hum.Health <= 0 then _dmgHp = nil return end
        if _dmgHp == nil then _dmgHp = hum.Health return end
        if hum.Health < _dmgHp - 0.5 and os.clock() >= _dmgNext then
            _dmgNext = os.clock() + 0.75
            local root = ch:FindFirstChild("HumanoidRootPart")
            local bt, btD, ba, baD = nil, nil, nil, nil
            if root then
                for _, plr in ipairs(services.Players:GetPlayers()) do
                    if plr ~= LocalPlayer and _tagOf(plr) ~= "whitelist" then
                        local c = plr.Character
                        local h2 = c and c:FindFirstChildOfClass("Humanoid")
                        local hd = c and (c:FindFirstChild("Head") or c:FindFirstChild("HumanoidRootPart"))
                        if h2 and h2.Health > 0 and hd then
                            local okD, d = pcall(function() return (hd.Position - root.Position).Magnitude end)
                            if okD and d <= 250 then
                                local okC, clear = pcall(function()
                                    local rp = RaycastParams.new()
                                    rp.FilterType = Enum.RaycastFilterType.Exclude
                                    rp.FilterDescendantsInstances = { ch, c }
                                    return workspace:Raycast(hd.Position, root.Position - hd.Position, rp) == nil
                                end)
                                if okC and clear then
                                    if c:FindFirstChildOfClass("Tool") then
                                        if not btD or d < btD then bt = plr btD = d end
                                    else
                                        if not baD or d < baD then ba = plr baD = d end
                                    end
                                end
                            end
                        end
                    end
                end
            end
            local best = bt or ba
            if best then
                -- v465: the nick is the message - plain dim "attacked by",
                -- BOLD escaped nick, so the attacker reads at a glance
                local _esc = tostring(best.Name):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;")
                pcall(function() if state._dmgFeedAdd then state._dmgFeedAdd("attacked by <b>" .. _esc .. "</b>") end end)
                if state._toast then state._toast("attacked by " .. tostring(best.Name), Color3.fromRGB(255, 120, 120)) end
                VAVILON_LOG("[Vavilon] attacked by " .. tostring(best.Name))
            end
        end
        _dmgHp = hum.Health
    end)))
end



-- v138: track last alive position (Da Hood may never fire Humanoid.Died on stomp)
table.insert(state.Connections, services.RunService.Heartbeat:Connect(CTN_NO_VIRTUALIZE(function()
    local ch = LocalPlayer.Character
    local hum = ch and ch:FindFirstChildOfClass("Humanoid")
    local rt = ch and ch:FindFirstChild("HumanoidRootPart")
    if hum and rt and hum.Health > 0 and os.clock() >= (state._lastAliveNext or 0) then
        state._lastAliveNext = os.clock() + 0.5
        state._lastAliveCFrame = rt.CFrame
    end
end)))

table.insert(state.Connections, LocalPlayer.CharacterAdded:Connect(function(c)
    task.spawn(function()
        local h = c:WaitForChild("Humanoid", 5)
        if h then
            h.Died:Connect(function()
                local r = c:FindFirstChild("HumanoidRootPart")
                if r then state.LastDeathCFrame = r.CFrame end
            end)
        end
    end)
    -- v422: respawn wipes every lock a death could have left behind - a
    -- shop purchase / AT tick interrupted by dying used to wedge the whole
    -- whitelist Auto Target until re-inject
    pcall(function()
        state._shopBusy = nil
        state._shopBusyAt = nil
        state._atBusy = nil
        state._atStomp = false
        state._atHoldFor = nil
        state._atHoldUntil = nil
        state._atReloadCd = nil
        state._atAimOn = false
        state._asEngaged = nil
    end)
end))

table.insert(state.Connections, LocalPlayer.CharacterAdded:Connect(function()
    if not settings.Misc.ReturnDeath then return end
    -- v138: prefer the last-alive tracker (Died may never fire in Da Hood)
    local dcf = state._lastAliveCFrame or state.LastDeathCFrame
    if not dcf then return end
    state._lastAliveCFrame = nil
    state.LastDeathCFrame = nil
    task.spawn(function()
        task.wait(2)
        local t0 = os.clock()
        while os.clock() - t0 < 20 do
            task.wait(0.5)
            local busyAB = state._shopBusy == true
            if not busyAB and settings.Shop.Auto then
                for gname, on in pairs(settings.Shop.Auto) do
                    if on and not state._hasTool(gname) then busyAB = true break end
                end
            end
            if not busyAB and (settings.Shop.AmmoCount or 0) > 0 and state.ShopAmmoPending then busyAB = true end
            if not busyAB then break end
        end
        -- TP once, then re-TP only while the game keeps moving us (up to ~6s to beat spawn placement)
        local placed = false
        for _ = 1, 12 do
            local ch = LocalPlayer.Character
            local hr = ch and ch:FindFirstChild("HumanoidRootPart")
            local hh = ch and ch:FindFirstChildOfClass("Humanoid")
            if hr and hh and hh.Health > 0 then
                local dOk, dist = pcall(function() return (hr.Position - dcf.Position).Magnitude end)
                if not placed or (dOk and dist > 15) then
                    pcall(function() state._safeTP(dcf + Vector3.new(0, 3, 0)) end)
                    pcall(function() hr.AssemblyLinearVelocity = Vector3.zero end)
                    placed = true
                else
                    break
                end
            end
            task.wait(0.5)
        end
        if placed then VAVILON_LOG("[Vavilon] Returned to death location") end
    end)
end))

state._triggerToolRange = function(tool)
    if not tool then return 0 end
    local names = { "Range", "MaxDistance", "ShootDistance", "FireDistance" }
    for _, name in services._ipairs(names) do
        local ok, value = pcall(function() return tool:GetAttribute(name) end)
        if ok and type(value) == "number" and value > 0 then return value end
        local child = tool:FindFirstChild(name)
        if child then
            local okValue, childValue = pcall(function() return child.Value end)
            if okValue and type(childValue) == "number" and childValue > 0 then return childValue end
        end
    end
    return 0
end

state._triggerCanFire = function(part, tool)
    if not part or not part.Parent then return false end
    local tb = settings.TriggerBot
    local char = LocalPlayer.Character
    local root = char and char:FindFirstChild(services._strHRP)
    local origin = root and root.Position or camera.CFrame.Position
    local maxDistance = tb.MaxDistance or 0
    if maxDistance <= 0 then maxDistance = state._triggerToolRange(tool) end
    if maxDistance > 0 and (part.Position - origin).Magnitude > maxDistance then return false end
    return _silentWallClear(part)
end

state._triggerFindTarget = function(tool)
    local now = os.clock()
    if now < (state._triggerScanAt or 0) then return state._triggerPart end
    state._triggerScanAt = now + 0.05
    state._triggerPart = nil
    local tb = settings.TriggerBot
    local mousePos = _mouseViewportPosition()
    local bestDist = tb.FOV
    for _, plr in services._ipairs(services._players:GetPlayers()) do
        if plr ~= LocalPlayer and _tagOf(plr) ~= "whitelist" and plr.Character then
            local c = plr.Character
            local hum = c:FindFirstChildOfClass("Humanoid")
            local part = c:FindFirstChild("HumanoidRootPart") or c:FindFirstChild("Head")
            if hum and hum.Health > 0 and part then
                local pos, on = camera:WorldToViewportPoint(part.Position)
                if on then
                    local d = (services._vector2New(pos.X, pos.Y) - mousePos).Magnitude
                    if d <= bestDist and state._triggerCanFire(part, tool) then
                        bestDist = d
                        state._triggerPart = part
                    end
                end
            end
        end
    end
    return state._triggerPart
end

table.insert(state.Connections, services.RunService.RenderStepped:Connect(CTN_NO_VIRTUALIZE(function()
    if not settings.Silent.Enabled or not settings.Silent.AutoShoot or not _silentOn() then return end
    if _main.Visible then return end
    local now = os.clock()
    if now < (state._silentAutoShootNext or 0) then return end
    local char = LocalPlayer.Character
    local tool = char and char:FindFirstChildOfClass("Tool")
    if not (tool and (tool:FindFirstChild("Ammo") or tool:FindFirstChild("Magazine") or state._isGunTool(tool))) then return end
    local ammo = state._gunAmmoOf and state._gunAmmoOf(tool)
    if type(ammo) == "number" and ammo <= 0 then return end
    local aimPos, aimPart = _silentAimPos()
    if typeof(aimPos) ~= "Vector3" or not aimPart or not aimPart.Parent or not aimPart:IsA("BasePart") then return end
    local player = _charPlayer(aimPart)
    if not player or player == LocalPlayer or _tagOf(player) == "whitelist" then return end
    local character = player.Character
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    if not humanoid or (settings.Silent.Live and (humanoid.Health <= 0 or _checkKnock(character))) then return end
    local cam = workspace.CurrentCamera
    if not cam then return end
    local screen, onScreen = cam:WorldToViewportPoint(aimPart.Position)
    local fov = tonumber(settings.Silent.FOV) or 1000
    if not screen or not onScreen or screen.Z <= 0 or fov <= 0 then return end
    if (Vector2.new(screen.X, screen.Y) - _mouseViewportPosition()).Magnitude > fov then return end
    local origin = cam.CFrame.Position
    if not state._silentGunWallClear(origin, aimPart) then return end
    local limit = tonumber(settings.Silent.MaxDist) or 500
    if limit <= 0 then limit = 500 end
    local toolRange = state._triggerToolRange and state._triggerToolRange(tool) or 0
    if toolRange > 0 then limit = math.min(limit, toolRange) end
    if (aimPos - origin).Magnitude > limit + 0.5 then return end
    state._silentAutoShootNext = now + 0.05
    pcall(function() tool:Activate() end)
end)))

local _triggerNext, _noClipOn = 0, false
table.insert(state.Connections, services.RunService.RenderStepped:Connect(CTN_NO_VIRTUALIZE(function()
    -- v456: Always fires by itself; Toggle/Hold need the bind to arm it
    if not settings.TriggerBot.Enabled or _main.Visible then return end
    local tb = settings.TriggerBot
    if tb.Mode ~= "Always" and not tb.Active then return end
    if os.clock() < _triggerNext then return end
    local char = LocalPlayer.Character
    local tool = char and char:FindFirstChildOfClass("Tool")
    -- v488: HC guns carry no Ammo/Magazine children - the v419 gun detector
    -- (config names + keyword fallback) recognizes them instead
    if not (tool and (tool:FindFirstChild("Ammo") or tool:FindFirstChild("Magazine") or state._isGunTool(tool))) then return end
    local tpart = mouse.Target
    local tmodel = tpart and tpart:FindFirstAncestorOfClass("Model")
    local tplr = tmodel and services.Players:GetPlayerFromCharacter(tmodel)
    local hum = tmodel and tmodel:FindFirstChildOfClass("Humanoid")
    local ready = tplr and tplr ~= LocalPlayer and _tagOf(tplr) ~= "whitelist" and hum and hum.Health > 0 and tpart
    if ready then
        local pos, on = camera:WorldToViewportPoint(tpart.Position)
        if on then
            local d = (Vector2.new(pos.X, pos.Y) - _mouseViewportPosition()).Magnitude
            ready = d <= tb.FOV and _silentWallClear(tpart)
        else
            ready = false
        end
    end
    if not ready then
        tpart = state._triggerFindTarget(tool)
        tmodel = tpart and tpart.Parent
        tplr = tmodel and services.Players:GetPlayerFromCharacter(tmodel)
        hum = tmodel and tmodel:FindFirstChildOfClass("Humanoid")
        ready = tplr and tplr ~= LocalPlayer and _tagOf(tplr) ~= "whitelist" and hum and hum.Health > 0 and tpart
    end
    if ready and state._triggerCanFire(tpart, tool) then
        _triggerNext = os.clock() + math.max(tb.Delay, 0.05)
        pcall(function() tool:Activate() end)
    end
end)))

-- v143: Auto Target (TP + auto-shoot + stomp + respawn-protection wait) and Spam Stomp
state._atCooldown = state._atCooldown or {}
-- v283: post-kill spot. Stay (default) = hang in the air where the kill
-- happened (no under-map fall, no geometry clip). Bank = street-level point
-- outside the bank (the earlier vault-side point pulled the player into
-- geometry and they fell through the map).
state._bankPos = Vector3.new(-406.16, 21.75, -285.84)
state._atStomp = false
state._atStompCount = {}
-- v160: last REAL ground position per tagged player. Da Hood parks knocked
-- character models high in the sky; gluing/orbiting their parts teleports us
-- into the sky and stomps never land near the visible body on the ground.
state._atLastPos = {}
-- v150: downed bodies are ragdolled - their visible parts fly away from HumanoidRootPart,
-- so stomp TPs must land on the real body (torso), not the stale root/ESP position
state._atBodyPos = function(c, tr)
    local t = c:FindFirstChild("Torso") or c:FindFirstChild("UpperTorso") or c:FindFirstChild("LowerTorso")
    if t and t:IsA("BasePart") then return t end
    local sum, n = Vector3.zero, 0
    for _, p in ipairs(c:GetChildren()) do
        if p:IsA("BasePart") and p ~= tr then
            sum = sum + p.Position
            n = n + 1
            if n >= 5 then break end
        end
    end
    if n > 0 then return CFrame.new(sum / n) end
    return tr
end
-- v423: a player who leaves must not stay tagged as a live target - every
-- targeting side-state is wiped in real time on leave. Whitelist / priority
-- tags are kept, so a rejoining player is restored automatically.
table.insert(state.Connections, services.Players.PlayerRemoving:Connect(function(plr)
    local uidL = plr and plr.UserId
    if not uidL then return end
    if state.PlayerTags[uidL] == "autotarget" then state.PlayerTags[uidL] = nil end
    _clearAutoTargetPlayer(plr)
    if state._tgtSel then state._tgtSel[uidL] = nil end
end))
do
local function _retalPlayerOf(object)
    if not object then return nil end
    local okPlayer, isPlayer = pcall(function() return object:IsA("Player") end)
    if okPlayer and isPlayer then return object end
    local okCharacter, player = pcall(function() return services.Players:GetPlayerFromCharacter(object) end)
    if okCharacter and player then return player end
    local model = object.FindFirstAncestorOfClass and object:FindFirstAncestorOfClass("Model")
    if model then
        local okModel, modelPlayer = pcall(function() return services.Players:GetPlayerFromCharacter(model) end)
        if okModel and modelPlayer then return modelPlayer end
    end
    return nil
end

local function _retalAttributePlayer(object)
    if not object or not object.GetAttribute then return nil end
    for _, key in ipairs({ "Shooter", "Owner", "Player" }) do
        local ok, value = pcall(function() return object:GetAttribute(key) end)
        if ok and value ~= nil then
            if typeof(value) == "Instance" then
                local player = _retalPlayerOf(value)
                if player then return player end
            else
                local userId = type(value) == "number" and value or tonumber(value)
                if userId then
                    local okUser, player = pcall(function() return services.Players:GetPlayerByUserId(userId) end)
                    if okUser and player then return player end
                end
            end
        end
    end
    return nil
end

local function _retalRecord(player)
    if not settings.AutoTarget.Enabled or settings.AutoTarget.Retaliate == false then return end
    if not player or player == LocalPlayer or not player.Parent then return end
    state._retalDamageSource = { player = player, at = os.clock() }
end

local function _retalEventPlayer(args)
    local command = type(args[1]) == "string" and args[1]:lower() or ""
    if not (command:find("damage") or command:find("hit") or command:find("attack") or command:find("shoot")) then return nil end
    local selfSeen = false
    local found, foundCount = nil, 0
    for _, arg in ipairs(args) do
        local player
        if typeof(arg) == "Instance" then
            player = _retalPlayerOf(arg)
        elseif type(arg) == "number" then
            if arg == LocalPlayer.UserId then selfSeen = true end
            local okUser, candidate = pcall(function() return services.Players:GetPlayerByUserId(arg) end)
            if okUser and candidate then player = candidate end
        end
        if player == LocalPlayer then
            selfSeen = true
        elseif player and player.Parent then
            if not found then
                found = player
                foundCount = 1
            elseif found ~= player then
                foundCount += 1
            end
        end
    end
    if selfSeen and foundCount == 1 then return found end
    return nil
end

local function _retalClearCache()
    state._retalDamageSource = nil
    state._retalHp = nil
    state._retalDead = nil
end

do
    local function watchRemote(remote)
        if not remote or not remote:IsA("RemoteEvent") then return end
        pcall(function()
            local connection = remote.OnClientEvent:Connect(function(...)
                local player = _retalEventPlayer({ ... })
                if player then _retalRecord(player) end
            end)
            table.insert(state.Connections, connection)
        end)
    end
    for _, object in ipairs(services.ReplicatedStorage:GetDescendants()) do watchRemote(object) end
    table.insert(state.Connections, services.ReplicatedStorage.DescendantAdded:Connect(watchRemote))
end

table.insert(state.Connections, workspace.DescendantAdded:Connect(function(object)
    if not object:IsA("BasePart") then return end
    local objectName = object.Name:lower()
    if not (objectName:find("bullet") or objectName:find("projectile")) then return end
    pcall(function()
        local connection = object.Touched:Connect(function(hit)
            local character = LocalPlayer.Character
            if not character or not hit or not hit:IsDescendantOf(character) then return end
            local player = _retalPlayerOf(object) or _retalAttributePlayer(object)
            if player then _retalRecord(player) end
        end)
        table.insert(state.Connections, connection)
    end)
end))

table.insert(state.Connections, LocalPlayer.CharacterRemoving:Connect(_retalClearCache))
table.insert(state.Connections, LocalPlayer.CharacterAdded:Connect(function(character)
    _retalClearCache()
    task.spawn(function()
        local humanoid = character:WaitForChild("Humanoid", 5)
        if not humanoid then return end
        local connection = humanoid.Died:Connect(function()
            task.delay(2, function()
                if LocalPlayer.Character == character then _retalClearCache() end
            end)
        end)
        table.insert(state.Connections, connection)
    end)
end))
table.insert(state.Connections, services.Players.PlayerRemoving:Connect(function(player)
    local source = state._retalDamageSource
    if source and source.player == player then state._retalDamageSource = nil end
end))

local function _retalVerifiedShooter()
    local source = state._retalDamageSource
    if not source or os.clock() - source.at > 1.5 then return nil end
    local player = source.player
    if not player or not player.Parent or player == LocalPlayer or _tagOf(player) == "whitelist" then return nil end
    local character = player.Character
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    if not character or not humanoid or humanoid.Health <= 0 then return nil end
    return player
end

table.insert(state.Connections, services.RunService.Heartbeat:Connect(CTN_NO_VIRTUALIZE(function()
    if not settings.AutoTarget.Enabled or settings.AutoTarget.Retaliate == false then
        _retalClearCache()
        return
    end
    local nowR = os.clock()
    if nowR < (state._retalNext or 0) then return end
    state._retalNext = nowR + 0.05
    local charR = LocalPlayer.Character
    local humR = charR and charR:FindFirstChildOfClass("Humanoid")
    local rootR = charR and charR:FindFirstChild("HumanoidRootPart")
    if not (humR and rootR) then
        _retalClearCache()
        return
    end
    local beR = charR:FindFirstChild("BodyEffects")
    local koR = beR and beR:FindFirstChild("K.O")
    local deadR = (koR and koR.Value) or humR.Health <= 0
    local prevHp = state._retalHp
    state._retalHp = humR.Health
    local dropped = prevHp ~= nil and humR.Health < prevHp - 0.5
    local lethal = deadR and not state._retalDead
    state._retalDead = deadR
    if not dropped and not lethal then return end
    local best = _retalVerifiedShooter()
    if not best or _tagOf(best) == "whitelist" then return end
    state._atRetaliate = state._atRetaliate or {}
    state._atRetaliate[best.UserId] = nowR + (lethal and 60 or 15)
    state._atActivePlr = best
    _strafeTarget = best
    state._atCamPlr = best
    state._atHoldFor = nil
    state._atHoldUntil = nil
    state._retalDamageSource = nil
    pcall(function() if state._toast then state._toast("Retaliating: " .. best.Name, themes[state.Current].Accent) end end)
end)))
end

table.insert(state.Connections, services.RunService.Heartbeat:Connect(function()
    if not (settings.AutoTarget.Enabled or settings.SpamStomp.Enabled) then return end
    -- v211: during a C stack overflow storm this tick is the biggest metamethod
    -- hook consumer (20 FindFirstChild calls/sec) - stand down until the
    -- breaker restores the hooks
    do
        local _stAT = __ctnEnv.CTN_STORM_GET()
        if _stAT and os.clock() < (_stAT.t or 0) then return end
    end
    -- v300: a shop purchase (Auto Armor / ammo restock) is teleporting us right
    -- now - the AT pin/hold must not drag us away mid-purchase ("buys sometimes")
    if state._shopBusy then return end
    if state._atBusy then return end
    local nowAT = os.clock()
    if nowAT < (state._atNext or 0) then return end
    -- v300: 20Hz -> 33Hz - lock and fire react one third faster
    state._atNext = nowAT + 0.03
    -- v277: target check = user-tagged Auto Target players PLUS retaliation
    -- marks (players who shot me while AT was armed, 15s TTL)
    local _atRetal = state._atRetaliate
    local function _atIsRetaliation(plr)
        local rt = _atRetal and _atRetal[plr.UserId]
        return rt ~= nil and rt > nowAT
    end
    local function _atIsTarget(plr)
        if _tagOf(plr) == "whitelist" then return false end
        if _tagOf(plr) == "autotarget" then return true end
        return settings.AutoTarget.Enabled and _atIsRetaliation(plr)
    end
    if not settings.AutoTarget.Enabled then
        state._atLastFinished = nil
        state._atDead = nil
        state._atDowned = nil
    end
    state._atDead = state._atDead or {}
    state._atDowned = state._atDowned or {}
    local activeTarget, activePriority, activeTagAt, activeDist
    local selfChar = LocalPlayer.Character
    local selfRoot = selfChar and selfChar:FindFirstChild("HumanoidRootPart")
    for _, plr in ipairs(services.Players:GetPlayers()) do
        if plr ~= LocalPlayer and _atIsTarget(plr) then
            local c = plr.Character
            local h = c and c:FindFirstChildOfClass("Humanoid")
            local be = c and c:FindFirstChild("BodyEffects")
            local ko = be and (be:FindFirstChild("K.O") or be:FindFirstChild("KO"))
            local dead = not c or (h and h.Health <= 0) or false
            local downed = dead or (ko and ko.Value) or (c and _camIsKnocked(c)) or false
            if (dead and not state._atDead[plr.UserId])
                or (state._atDowned[plr.UserId] and not downed) then
                state._atLastFinished = plr
            end
            state._atDead[plr.UserId] = dead or nil
            state._atDowned[plr.UserId] = downed or nil
            if c and not dead then
                local tr = c:FindFirstChild("HumanoidRootPart")
                local priority
                if _atIsRetaliation(plr) then
                    priority = 3
                elseif downed then
                    priority = 2
                elseif plr == state._atLastFinished then
                    priority = 0
                else
                    priority = 1
                end
                local tagAt = (state._atTagAt and state._atTagAt[plr.UserId]) or 0
                local dist = (tr and selfRoot) and (tr.Position - selfRoot.Position).Magnitude or 0
                if not activeTarget
                    or priority > activePriority
                    or (priority == activePriority and tagAt > activeTagAt)
                    or (priority == activePriority and tagAt == activeTagAt and dist < activeDist) then
                    activeTarget, activePriority, activeTagAt, activeDist = plr, priority, tagAt, dist
                end
            end
        end
    end
    state._atActivePlr = settings.AutoTarget.Enabled and activeTarget or nil
    if settings.AutoTarget.Enabled and _strafeTarget ~= activeTarget then
        _strafeTarget = activeTarget
        state._atCamPlr = activeTarget
    end
    local function _atIsActiveTarget(plr)
        return plr == activeTarget
    end
    -- v277: orbit hold - after a body is finished, keep flying around the map
    -- (~60 speed) until EVERY finished target respawns (or a new body needs a
    -- stomp, or the 30s cap runs out)
    do
        local _hf = state._atHoldFor
        if _hf and next(_hf) and settings.AutoTarget.Enabled and settings.AutoTarget.VoidHold ~= false and nowAT < (state._atHoldUntil or 0) then
            local _allBack = true
            local _newStanding = false
            for _, plr in ipairs(services.Players:GetPlayers()) do
                if plr ~= LocalPlayer and _atIsTarget(plr) then
                    local c = plr.Character
                    local be = c and c:FindFirstChild("BodyEffects")
                    local ko = be and be:FindFirstChild("K.O")
                    local h = c and c:FindFirstChildOfClass("Humanoid")
                    local _stand = c and h and h.Health > 0 and not (ko and ko.Value) and not _camIsKnocked(c) and c:FindFirstChild("HumanoidRootPart") and true or false
                    if ko and ko.Value then
                        _allBack = false
                    end
                    if _hf[plr.UserId] and not _stand then
                        _allBack = false
                    end
                    if _stand and not _hf[plr.UserId] then
                        _newStanding = true
                    end
                end
            end
            if _allBack or _newStanding then
                state._atHoldFor = nil
                state._atHoldUntil = nil
            else
                return
            end
        elseif _hf then
            state._atHoldFor = nil
            state._atHoldUntil = nil
        end
    end
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if not (hum and root and hum.Health > 0) then return end
    local beSelf = char:FindFirstChild("BodyEffects")
    local koSelf = beSelf and beSelf:FindFirstChild("K.O")
    if koSelf and koSelf.Value then return end
    if state._shopBusy then return end
    local main = state._mainRemoteOf()
    if not main then return end
    local _atStompedThisTick = false
    -- Spam Stomp: finish any downed body right next to us (no teleport)
    if settings.AutoTarget.Enabled then
        -- v301: NEWEST selection first - a freshly tagged knocked body is
        -- stomped before older ones instead of waiting for join order
        local _stompOrder = {}
        for _, plr in ipairs(services.Players:GetPlayers()) do
            if plr ~= LocalPlayer and _atIsActiveTarget(plr) then _stompOrder[#_stompOrder + 1] = plr end
        end
        table.sort(_stompOrder, function(a, b)
            local ta = (state._atTagAt and state._atTagAt[a.UserId]) or 0
            local tb = (state._atTagAt and state._atTagAt[b.UserId]) or 0
            if ta ~= tb then return ta > tb end
            return tostring(a.UserId) < tostring(b.UserId)
        end)
        for _, plr in ipairs(_stompOrder) do
            -- v176: stomp only the single active target; whitelist stays excluded
            if plr ~= LocalPlayer and _atIsActiveTarget(plr) then
                local c = plr.Character
                local be = c and c:FindFirstChild("BodyEffects")
                local ko = be and be:FindFirstChild("K.O")
                if not ko then
                    state._atStompCount[plr.UserId] = nil
                    -- v201: fresh body - clear the glue budget too
                    if state._stompGlueUntil then state._stompGlueUntil[plr.UserId] = nil end
                    if state._stompGlueRetry then state._stompGlueRetry[plr.UserId] = nil end
                    if state._stompTrySince then state._stompTrySince[plr.UserId] = nil end
                end
                if ko and not ko.Value then
                    state._atStompCount[plr.UserId] = nil
                    -- v201: body finished - reset the glue budget for the next knock
                    if state._stompGlueUntil then state._stompGlueUntil[plr.UserId] = nil end
                    if state._stompGlueRetry then state._stompGlueRetry[plr.UserId] = nil end
                    if state._stompTrySince then state._stompTrySince[plr.UserId] = nil end
                end
                -- v201: glue-time budget - if the server is slow to clear K.O
                -- we break away instead of staying pinned over the body 2-3s
                local _glueOk = true
                do
                    -- v292: verification-driven stomping - no time budget. The body
                    -- is stomped tick after tick (pin + 4 remotes) until the CHECK
                    -- (_stompable: K.O cleared or humanoid dead) says it is done.
                    -- Safety cap only: 4s of failed attempts -> 2s cooldown, retry.
                    local _t0 = state._stompTrySince
                    if not _t0 then _t0 = {} state._stompTrySince = _t0 end
                    if _t0[plr.UserId] == nil then
                        _t0[plr.UserId] = os.clock()
                    end
                    local _retry = state._stompGlueRetry
                    if _retry and _retry[plr.UserId] then
                        if os.clock() < _retry[plr.UserId] then
                            _glueOk = false
                        else
                            _retry[plr.UserId] = nil
                            _t0[plr.UserId] = os.clock()
                        end
                    end
                    if os.clock() - _t0[plr.UserId] > 4 then
                        state._stompGlueRetry = state._stompGlueRetry or {}
                        state._stompGlueRetry[plr.UserId] = os.clock() + 2
                        state._atStompCount[plr.UserId] = nil
                        _glueOk = false
                    end
                end
                if not _atStompedThisTick and (not ko or ko.Value) and _glueOk and state._stompable(c) and (state._atStompCount[plr.UserId] or 0) < 6 then
                    -- v164: compute the body WITHOUT requiring HumanoidRootPart - the
                    -- game removes HRP from knocked characters, which made Spam Stomp
                    -- silently skip almost every downed body
                    local tr = c:FindFirstChild("HumanoidRootPart")
                    local body = state._atBodyPos(c, tr)
                    -- v160: same sky-park guard as the AT stomp pass
                    local spos = body and body.Position or nil
                    local slast = state._atLastPos[plr.UserId]
                    if spos and slast and (spos - slast).Magnitude > 40 then spos = slast end
                    -- v165: fall back to the cached ground position even when the body
                    -- has NO usable parts at all - otherwise Spam Stomp silently skipped
                    if not spos then spos = slast end
                    if spos and (spos - root.Position).Magnitude <= 12 then
                        -- v165: throttled F9 diagnostic - proves the burst fired and why
                        if os.clock() - (state._atSpamLog or 0) >= 5 then
                            state._atSpamLog = os.clock()
                            VAVILON_LOG("[Vavilon] Spam Stomp: " .. plr.Name .. " (dist=" .. tostring(math.floor((spos - root.Position).Magnitude + 0.5)) .. ")")
                        end
                        -- v199: verify before EVERY stomp - stop the instant the
                        -- body is finished instead of blindly unloading 5
                        local _firedS = 0
                        -- v287: ONE re-pin + 4 Stomp remotes per tick - the exact
                        -- old v196 shape (non-stop stomping at 20Hz). The 8x re-pin
                        -- burst hammered the metamethod hooks every tick and caused
                        -- the C stack overflow storm (script death + Roblox freeze).
                        if state._stompable(c) then
                            -- re-pin on the LIVE body position before the burst
                            -- (drifting off the body makes stomps not land)
                            local tr2 = c:FindFirstChild("HumanoidRootPart")
                            local body2 = state._atBodyPos(c, tr2)
                            if body2 and body2.Position then
                                -- a body in the void must never drag us under the map
                                if body2.Position.Y < -50 or body2.Position.Y >= 400 then
                                    break
                                end
                                state._safeTP(CFrame.new(body2.Position + Vector3.new(0, 2, 0)))
                                pcall(function() root.AssemblyLinearVelocity = Vector3.zero end)
                            end
                            -- pure SPAM, the old way - flat remote burst, no E
                            -- keypress, no stomp animation
                            -- v299: remotes fire OUTSIDE the Heartbeat tick - each
                            -- FireServer crosses the namecall hook, and firing inside
                            -- the deep tick stack fed the C stack overflow storm
                            -- (whole game scripts crashed at once). Same frame, same
                            -- 4-remote burst, no animation.
                            for _sf = 1, 4 do
                                _firedS = _firedS + 1
                            end
                            task.defer(function()
                                for _sf = 1, 4 do
                                    pcall(function() main:FireServer("Stomp") end)
                                end
                            end)
                        end
                        if _firedS > 0 then _atStompedThisTick = true end
                        state._stompFires = (state._stompFires or 0) + _firedS
                        state._atStompCount[plr.UserId] = (state._atStompCount[plr.UserId] or 0) + _firedS
                        -- v164: recycle the budget on cap instead of abandoning the body -
                        -- 6 stomps at 3/tick fired in 0.2s and then the body was skipped forever
                        if state._atStompCount[plr.UserId] >= 6 then
                            state._atStompCount[plr.UserId] = 0
                        end
                        break
                    end
                end
            end
        end
    end
    if not settings.AutoTarget.Enabled then return end
    -- v147: pcall-guarded so a runtime error can never leave _atBusy stuck (that killed the feature)
    state._atBusy = true
    state._atJustEquipped = false
    local okAT, errAT = pcall(function()
        -- targets = one active target; retaliation shooters take priority;
        -- v151: whitelisted players are never targeted, fired at or stomped
        local list = {}
        for _, plr in ipairs(services.Players:GetPlayers()) do
            if not _atStompedThisTick and plr ~= LocalPlayer and _atIsActiveTarget(plr) then
                local c = plr.Character
                if c then
                    -- v158: downed (K.O) bodies are handled ONLY by the stomp pass -
                    -- AT must never waste bullets (or shoot toward stale positions)
                    -- on a body that only needs a stomp
                    local beKO2 = c:FindFirstChild("BodyEffects")
                    local koT = beKO2 and (beKO2:FindFirstChild("K.O") or beKO2:FindFirstChild("KO"))
                    local tr = c:FindFirstChild("HumanoidRootPart")
                    local h = c:FindFirstChildOfClass("Humanoid")
                    if tr and h and h.Health > 0 and not (koT and koT.Value) and not _camIsKnocked(c) then
                        local okD, dist = pcall(function() return (tr.Position - root.Position).Magnitude end)
                        if okD and dist <= (settings.AutoTarget.Range or 1000) then
                            list[#list + 1] = { plr = plr, tr = tr, dist = dist }
                        end
                    end
                end
            end
        end
        -- v158: no early return here! Knocked targets are excluded from `list`
        -- (Health 0 / HRP removed by the game), so this early-return used to run
        -- BEFORE the stomp pass and AT never stomped. Pass 1 below must always run;
        -- pass 2 iterating an empty list is a harmless no-op.
        if #list == 0 then state._atAimOn = false end
        -- v301: the NEWEST selection attacks first, distance is the tiebreak -
        -- retargeting to a freshly tagged player no longer waits for the old one
        table.sort(list, function(a, b)
            local ra = _atIsRetaliation(a.plr) and 1 or 0
            local rb = _atIsRetaliation(b.plr) and 1 or 0
            if ra ~= rb then return ra > rb end
            local ta = (state._atTagAt and state._atTagAt[a.plr.UserId]) or 0
            local tb = (state._atTagAt and state._atTagAt[b.plr.UserId]) or 0
            if ta ~= tb then return ta > tb end
            return a.dist < b.dist
        end)
        -- v402: auto reload runs BEFORE the stomp pass in its own pcall - a pass-1
        -- error or glue return can no longer skip it. Ammo unreadable (nil) guns
        -- report themselves in F9 instead of failing the gate silently.
        do
            local chR = LocalPlayer.Character
            local tR = chR and chR:FindFirstChildOfClass("Tool")
            local ammoR = tR and state._gunAmmoOf(tR)
            -- v400: Auto Reload is a whitelist dock toggle (default ON)
            if settings.AutoTarget.AutoReload ~= false and os.clock() >= (state._atReloadCd or 0) then
                if ammoR ~= nil and ammoR <= 0 then
                    state._atReloadCd = os.clock() + 0.4
                    state._pressReload()
                    VAVILON_LOG("[Vavilon] Auto Reload: " .. tostring(tR and tR.Name) .. " empty (ammo " .. tostring(ammoR) .. ") - reloading")
                elseif ammoR == nil and os.clock() >= (state._atReloadDbgAt or 0) then
                    state._atReloadDbgAt = os.clock() + 3
                    VAVILON_LOG("[Vavilon] Auto Reload: ammo of " .. tostring(tR and tR.Name) .. " unreadable (nil) - report this line")
                end
            end
        end
        -- v153 pass 1 (Cysense/MoonStand style): finish downed tagged bodies FIRST.
        -- Glue above the real torso every tick and Stomp until the body is finished.
        -- No Health/HRP requirement: the game often removes HumanoidRootPart from knocked
        -- characters, which is exactly why the old version never stomped them.
        -- v155: hover 2.5 studs ABOVE the body instead of teleporting INSIDE it -
        -- repeated TPs into an overlapping physics assembly kicked the ragdoll around
        -- the map, leaving mangled "plasticine" remains. Also capped at 6 stomps per
        -- body (K.O can stay true on a corpse until respawn).
        for _, plr in ipairs(services.Players:GetPlayers()) do
            if plr ~= LocalPlayer and _atIsActiveTarget(plr) then
                local c = plr.Character
                local be = c and c:FindFirstChild("BodyEffects")
                local ko = be and (be:FindFirstChild("K.O") or be:FindFirstChild("KO"))
                if not ko then
                    state._atStompCount[plr.UserId] = nil
                    -- v201: fresh body - clear the glue budget too
                    if state._stompGlueUntil then state._stompGlueUntil[plr.UserId] = nil end
                    if state._stompGlueRetry then state._stompGlueRetry[plr.UserId] = nil end
                    if state._stompTrySince then state._stompTrySince[plr.UserId] = nil end
                end
                if ko and not ko.Value then
                    -- v325: post-kill removed entirely - after a finished body
                    -- only the orbit hold (Wait Respawn) can keep us flying
                    -- v423: fast switch - when ANOTHER tagged target is standing,
                    -- skip the orbit hold entirely and mark a switch, so pass 2
                    -- snaps straight onto him this same tick; the hold arms only
                    -- when nobody else is up (true Wait Respawn)
                    if (state._atStompCount[plr.UserId] or 0) > 0 then
                        local _nextUp = false
                        for _, p2 in ipairs(services.Players:GetPlayers()) do
                            if p2 ~= LocalPlayer and p2 ~= plr and _atIsTarget(p2) then
                                local c2 = p2.Character
                                local h2 = c2 and c2:FindFirstChildOfClass("Humanoid")
                                local be2 = c2 and c2:FindFirstChild("BodyEffects")
                                local ko2 = be2 and be2:FindFirstChild("K.O")
                                local tr2 = c2 and c2:FindFirstChild("HumanoidRootPart")
                                if h2 and h2.Health > 0 and tr2 and not (ko2 and ko2.Value) and not _camIsKnocked(c2) then
                                    _nextUp = true
                                    break
                                end
                            end
                        end
                        if _nextUp then
                            state._atSwitchPending = os.clock()
                        elseif settings.AutoTarget.VoidHold ~= false then
                            state._atHoldFor = state._atHoldFor or {}
                            state._atHoldFor[plr.UserId] = true
                            state._atHoldUntil = nowAT + 30
                        end
                    end
                    state._atStompCount[plr.UserId] = nil
                    -- v201: body finished - reset the glue budget for the next knock
                    if state._stompGlueUntil then state._stompGlueUntil[plr.UserId] = nil end
                    if state._stompGlueRetry then state._stompGlueRetry[plr.UserId] = nil end
                    if state._stompTrySince then state._stompTrySince[plr.UserId] = nil end
                end
                -- v211: a tagged player without a character (dead/respawning)
                -- must not kill the whole stomp pass - skip him instead
                local trP = c and c:FindFirstChild("HumanoidRootPart")
                if (not ko or not ko.Value) and trP and trP.Position.Y < 500 then
                    state._atLastPos[plr.UserId] = trP.Position
                end
                -- v201: glue-time budget - if the server is slow to clear K.O
                -- we break away instead of staying pinned over the body 2-3s
                local _glueOk = true
                do
                    -- v292: verification-driven stomping - no time budget. The body
                    -- is stomped tick after tick (pin + 4 remotes) until the CHECK
                    -- (_stompable: K.O cleared or humanoid dead) says it is done.
                    -- Safety cap only: 4s of failed attempts -> 2s cooldown, retry.
                    local _t0 = state._stompTrySince
                    if not _t0 then _t0 = {} state._stompTrySince = _t0 end
                    if _t0[plr.UserId] == nil then
                        _t0[plr.UserId] = os.clock()
                    end
                    local _retry = state._stompGlueRetry
                    if _retry and _retry[plr.UserId] then
                        if os.clock() < _retry[plr.UserId] then
                            _glueOk = false
                        else
                            _retry[plr.UserId] = nil
                            _t0[plr.UserId] = os.clock()
                        end
                    end
                    if os.clock() - _t0[plr.UserId] > 4 then
                        state._stompGlueRetry = state._stompGlueRetry or {}
                        state._stompGlueRetry[plr.UserId] = os.clock() + 2
                        state._atStompCount[plr.UserId] = nil
                        _glueOk = false
                    end
                end
                if not _atStompedThisTick and (not ko or ko.Value) and _glueOk and state._stompable(c) and (state._atStompCount[plr.UserId] or 0) < 6 then
                    -- v160: glue to the LAST GROUND position - the game parks knocked
                    -- character models high in the sky, so gluing to their parts
                    -- teleported us into the sky and stomps never landed on the body
                    local tr = c:FindFirstChild("HumanoidRootPart")
                    local body = state._atBodyPos(c, tr)
                    local tpos = body and body.Position or nil
                    local lastPos = state._atLastPos[plr.UserId]
                    -- v164: prefer the REAL torso whenever it is on the ground (Y < 400) -
                    -- only fall back to the cached ground position when the body is
                    -- sky-parked. The old >40-studs check abandoned ground torsos that
                    -- legitimately flew away from the cached spot after the kill,
                    -- which is exactly why AT stopped gluing to the torso.
                    if tpos and (tpos.Y >= 400 or tpos.Y < -50) then tpos = lastPos end
                    if not tpos then tpos = lastPos end
                    if tpos then
                        state._atStomp = true
                        state._safeTP(CFrame.new(tpos + Vector3.new(0, 2, 0)))
                        pcall(function() root.AssemblyLinearVelocity = Vector3.zero end)
                        -- v199: verify before EVERY stomp - stop the instant the
                        -- body is finished instead of blindly unloading 5
                        local _firedS = 0
                        -- v287: ONE re-pin + 4 Stomp remotes per tick - the exact
                        -- old v196 shape (non-stop stomping at 20Hz). The 8x re-pin
                        -- burst hammered the metamethod hooks every tick and caused
                        -- the C stack overflow storm (script death + Roblox freeze).
                        if state._stompable(c) then
                            -- re-pin on the LIVE body position before the burst
                            -- (drifting off the body makes stomps not land)
                            local tr2 = c:FindFirstChild("HumanoidRootPart")
                            local body2 = state._atBodyPos(c, tr2)
                            if body2 and body2.Position then
                                -- a body in the void must never drag us under the map
                                if body2.Position.Y < -50 or body2.Position.Y >= 400 then
                                    break
                                end
                                state._safeTP(CFrame.new(body2.Position + Vector3.new(0, 2, 0)))
                                pcall(function() root.AssemblyLinearVelocity = Vector3.zero end)
                            end
                            -- pure SPAM, the old way - flat remote burst, no E
                            -- keypress, no stomp animation
                            -- v299: remotes fire OUTSIDE the Heartbeat tick - each
                            -- FireServer crosses the namecall hook, and firing inside
                            -- the deep tick stack fed the C stack overflow storm
                            -- (whole game scripts crashed at once). Same frame, same
                            -- 4-remote burst, no animation.
                            for _sf = 1, 4 do
                                _firedS = _firedS + 1
                            end
                            task.defer(function()
                                for _sf = 1, 4 do
                                    -- v545/v546: E keypress in Auto Target only -
                                    -- Spam Stomp keeps the direct Stomp remote
                                    if state._isCopy then
                                        task.delay(_sf * 0.1, function() state._pressStomp() end)
                                    else
                                        pcall(function() main:FireServer("Stomp") end)
                                    end
                                end
                            end)
                        end
                        if _firedS > 0 then _atStompedThisTick = true end
                        state._stompFires = (state._stompFires or 0) + _firedS
                        state._atStompCount[plr.UserId] = (state._atStompCount[plr.UserId] or 0) + _firedS
                        -- v165: recycle the budget INSTANTLY - stomping must never be
                        -- delayed; the only 3s wait is the post-kill under-map hide
                        -- (set when K.O clears below)
                        if state._atStompCount[plr.UserId] >= 6 then
                            state._atStompCount[plr.UserId] = 0
                        end
                        return -- stay glued to this body on the next tick until finished or capped
                    end
                end
            end
        end
        -- v402: the v199 reload block moved ABOVE pass 1 - its old spot sat after
        -- the pass-1 glue, whose `return` skipped it during every stomp, so an
        -- empty gun never reloaded while (and right after) finishing a body
        -- pass 2: attack the active target (retaliation first; orbit keeps its flight)
        for _, e in ipairs(list) do
            if _atStompedThisTick then break end
            do
                -- v150: fly around the target with the orbit engine; silent aim is forced
                -- onto this player via _strafeTarget, so the cursor position is irrelevant
                if _strafeTarget ~= e.plr then
                    _strafeTarget = e.plr
                    -- v423: fast glue - right after a finished body, snap straight
                    -- onto the next tagged target (4 studs off his root) instead of
                    -- orbit-flying the whole arc across the map
                    if state._atSwitchPending and os.clock() - state._atSwitchPending < 1 then
                        state._atSwitchPending = nil
                        if e.tr and e.tr.Parent then
                            local _okSnap, _snapPos = pcall(function()
                                return e.tr.Position + (root.Position - e.tr.Position).Unit * 4
                            end)
                            if _okSnap and _snapPos and _snapPos.Y > -50 and _snapPos.Y < 400 then
                                state._safeTP(CFrame.new(_snapPos))
                                pcall(function() root.AssemblyLinearVelocity = Vector3.zero end)
                            end
                        end
                    end
                end
                state._atAimOn = true
                -- v551: remember the locked player for the camera layer -
                -- the orbit loop clears _strafeTarget the moment the target
                -- is knocked / respawning, which dropped the AT camera lock
                state._atCamPlr = e.plr
                -- v157: seated in a vehicle - EquipTool silently fails, stand up first
                if hum.Sit then pcall(function() hum.Jump = true end) end
                local tool = char:FindFirstChildOfClass("Tool")
                -- v157: _gunAmmoOf checks attribute AND value ammo; the old
                -- FindFirstChild check missed attribute-ammo guns so AT re-equipped
                -- the same gun every tick and never fired a single shot
                -- v211: stand style - EVERY gun goes into the hands at once via
                -- direct parenting (Humanoid:EquipTool unequips the previous
                -- tool, so only one gun ever stayed in hand). Guns whose ammo
                -- is unreadable (Da Hood backpack guns can report nil) are
                -- armed too - the old ammo>0 check left them all in the
                -- backpack. Restock only fires on a REAL zero on the held gun
                -- (nil = unknown - never spam the shop for it).
                do
                    local bp = LocalPlayer:FindFirstChildOfClass("Backpack")
                    local _armed = false
                    if bp then
                        for _, t in ipairs(bp:GetChildren()) do
                            if t:IsA("Tool") then
                                -- v221: arm GUNS only - melee/phone/printer tools
                                -- report nil ammo as well and must never land in
                                -- the hands ("holding a sword, cannot shoot" bug)
                                -- v419: gun check is normalized now (see _isGunTool)
                                if state._isGunTool(t) and (t.Name == settings.AutoTarget.Gun) then
                                    local am = state._gunAmmoOf(t)
                                    -- v298: an empty gun must STAY armed - reload
                                    -- happens in the hands; the old am>0 check
                                    -- dropped the gun at 0 ammo and AT stood gunless
                                    local _resA = state._gunReserveOf(t)
                                    if am == nil or am > 0 or _resA == nil or _resA > 0 then
                                        pcall(function() t.Parent = char end)
                                        if t.Parent ~= char then
                                            pcall(function() hum:EquipTool(t) end)
                                        end
                                        -- v300: per-tool just-equipped clock - the fire pass
                                        -- used to wait a whole tick after arming any gun
                                        state._armedAt = state._armedAt or setmetatable({}, { __mode = "k" })
                                        state._armedAt[t] = os.clock()
                                        -- v423: fresh equip - restart the nil-ammo shot counter
                                        if state._arShots then state._arShots[t] = nil end
                                        _armed = true
                                    end
                                end
                            end
                        end
                    end
                    if _armed then
                        -- v157: never Activate in the same tick as EquipTool -
                        -- the gun script needs one frame to bind Activated
                        state._atJustEquipped = true
                    else
                        -- v211: restock only when the held gun is REALLY at 0
                        -- v281: mag 0 alone is NOT enough - 0/40 just needs a reload.
                        -- Buy ammo only when the DataFolder.Inventory reserve is empty too.
                        local _tHeld = char:FindFirstChildOfClass("Tool")
                        -- v293: with the Gun picker set, the trigger reads THAT gun
                        -- (the held tool can be a melee while AT re-arms the gun)
                        local _gunSel3 = settings.AutoTarget.Gun or ""
                        local _tGun = _gunSel3 ~= "" and _tHeld or nil
                        if _gunSel3 ~= "" and (not _tHeld or _tHeld.Name ~= _gunSel3) then
                            local _bp3 = LocalPlayer:FindFirstChildOfClass("Backpack")
                            _tGun = _bp3 and _bp3:FindFirstChild(_gunSel3)
                        end
                        local _amH = _tGun and state._gunAmmoOf(_tGun)
                        local _resH = _tGun and state._gunReserveOf(_tGun)
                        -- v298: buy ONLY when the gun is REALLY dry. Confirmed 0/0
                        -- buys at once; an unreadable reserve must stay at mag 0 for
                        -- 3s straight (a 0/40 reload keeps resetting the clock) - the
                        -- old nil fallback bought mid-fight on the first empty mag
                        local _esMap = state._atEmptySince
                        if not _esMap then _esMap = {} state._atEmptySince = _esMap end
                        local _esKey = _tGun and _tGun.Name or "?"
                        local _emptyOk = false
                        if _amH == 0 and _resH == 0 then
                            _emptyOk = true
                            _esMap[_esKey] = nil
                        elseif _amH == 0 and _resH == nil then
                            if _esMap[_esKey] == nil then _esMap[_esKey] = os.clock() end
                            _emptyOk = (os.clock() - _esMap[_esKey]) >= 3
                        else
                            _esMap[_esKey] = nil
                        end
                        if _emptyOk and (settings.Shop.AmmoCount or 0) > 0 and os.clock() >= (state._atAmmoNext or 0) then
                            state._atAmmoNext = os.clock() + 15
                            state.ShopAmmoPending = true
                        end
                    end
                end
                -- v222: fire with EVERY armed gun - the old
                -- FindFirstChildOfClass("Tool") returned only the FIRST tool
                -- in Children order, so Auto Target always shot with the gun
                -- that was grabbed first and ignored all the others. Loop over
                -- every gun tool in the character and Activate each one.
                -- v299: Activate runs OUTSIDE the Heartbeat tick - every Activate
                -- walks the executor hook chain (getAim + namecall + index) and
                -- firing them inside the deep tick stack is what overflowed the
                -- C stack (loadstring:10105). Deferred = same frame, shallow stack.
                local _fireQ = {}
                for _, tool2 in ipairs(char:GetChildren()) do
                    if tool2:IsA("Tool") then
                        -- v419: gun check is normalized now (see _isGunTool)
                        -- v284: gun picker - fire only the chosen gun (empty = no gun)
                        if state._isGunTool(tool2) and (tool2.Name == settings.AutoTarget.Gun) then
                            local _am2 = state._gunAmmoOf(tool2)
                            -- v196/v199: empty gun (0/40) = reload inside Auto
                            -- Target - retries every 0.4s; one shared reload key
                            -- press per pass covers every empty gun in hand
                            local _armT2 = state._armedAt and state._armedAt[tool2] or nil
                            if _am2 and _am2 <= 0 then
                                if os.clock() >= (state._atReloadCd or 0) then
                                    state._atReloadCd = os.clock() + 0.4
                                    state._pressReload()
                                end
                            elseif not (_armT2 and (os.clock() - _armT2) < 0.12) then
                                -- nil ammo = unknown (Da Hood backpack guns can
                                -- report nil) - fire anyway, the old truthy check
                                -- silently skipped those guns entirely
                                -- v300: only a freshly armed tool waits ~2 ticks for
                                -- its Activated binding; every other gun fires at once
                                table.insert(_fireQ, tool2)
                                -- v423: nil-ammo guns reload via the shot counter -
                                -- each Activation counts, a full mag triggers reload
                                if _am2 == nil then
                                    state._arCountShot(tool2)
                                elseif _am2 > 0 and state._arShots then
                                    state._arShots[tool2] = nil
                                end
                            end
                        end
                    end
                end
                if #_fireQ > 0 and not (e.plr.Character and e.plr.Character:FindFirstChildOfClass("ForceField")) then
                    local _fireTarget = e.plr
                    task.defer(function()
                        if state._atActivePlr ~= _fireTarget then return end
                        for _, _fq in ipairs(_fireQ) do
                            if _fq and _fq.Parent then pcall(function() _fq:Activate() end) end
                        end
                    end)
                end
                break
            end
        end
    end)
    state._atBusy = false
    state._atStomp = false
    if not settings.AutoTarget.Enabled then state._atAimOn = false end
    if not okAT and os.clock() >= (state._atErrNext or 0) then
        state._atErrNext = os.clock() + 10
        VAVILON_LOG("[Vavilon] Auto Target error: " .. tostring(errAT))
    end
end))
-- v548: AT camera aim must run in RenderStepped - the old Heartbeat set was
-- clobbered by the camera script the same frame, so the view never actually
-- pointed at the target. Same layer the real camlock uses. In copies where
-- silent is Unsupported, Auto Target locks the camera on its current target
-- (Head first) while it attacks - manual camlock still wins when armed.
table.insert(state.Connections, services.RunService.RenderStepped:Connect(CTN_NO_VIRTUALIZE(function()
    if settings.Camlock.Enabled then return end
    if not settings.AutoTarget.Enabled then state._atCamPlr = nil return end
    -- v551: the lock survives the user's death and the target's respawn -
    -- _strafeTarget is volatile, _atCamPlr holds until AT disarms or the
    -- player leaves. Manual camlock on a DIFFERENT player still wins.
    local tgtAT = state._atActivePlr or state._atCamPlr or _strafeTarget
    if not tgtAT then return end
    if not tgtAT.Parent then state._atCamPlr = nil return end
    local cAT = tgtAT.Character
    if not cAT then return end
    local headAT = cAT:FindFirstChild("Head")
    local trAT = cAT:FindFirstChild("HumanoidRootPart")
    local aimAT = headAT and headAT.Position or (trAT and trAT.Position)
    if not aimAT then return end
    -- v556: Matcha-style velocity prediction - the AT camera lock leads
    -- moving targets by the camlock Prediction slider instead of trailing
    local refAT = trAT or headAT
    if settings.Camlock.PredictionEnabled and refAT then
        local pvAT = refAT.AssemblyLinearVelocity
        local kAT = settings.Camlock.PredictionX or 0
        if kAT > 0 and pvAT.Magnitude > 0.5 then
            aimAT = aimAT + Vector3.new(pvAT.X * kAT, pvAT.Y * kAT, pvAT.Z * kAT)
        end
    end
    local camAT = workspace.CurrentCamera
    if not camAT then return end
    local _camP = camAT.CFrame.Position
    if (aimAT - _camP).Magnitude > 1 then
        local smoothnessAT = math.clamp(settings.Camlock.Smooth or 0, 0, 1)
        local alphaAT = 1 - smoothnessAT
        if smoothnessAT <= 0 then
            alphaAT = 1
        elseif smoothnessAT >= 1 then
            alphaAT = 0.05
        end
        alphaAT = math.clamp(alphaAT, 0.05, 1)
        camAT.CFrame = camAT.CFrame:Lerp(CFrame.new(_camP, aimAT), alphaAT)
    end
end)))
-- v301: CTN-wrapped so a C stack overflow here feeds the storm breaker
-- (the plain connection kept erroring at loadstring:10234 without pausing anything)
table.insert(state.Connections, services.RunService.Stepped:Connect(CTN_NO_VIRTUALIZE(function()
    do
        -- v198: stay silent while a C stack overflow storm is active
        local _stE = __ctnEnv.CTN_STORM_GET()
        if _stE and os.clock() < (_stE.t or 0) then return end
    end
    local char = LocalPlayer.Character
    if not char then return end
    -- v297: the orbit flies THROUGH walls - while a flight is active the own
    -- character collision is stripped exactly like noclip (the orbit only sets
    -- CFrame, without this physics pushed the character back out of walls)
    -- v301: the part list is cached (refreshed 2x/s or on respawn) - the old
    -- GetDescendants ran EVERY Stepped (60Hz) and was a major metamethod-hook
    -- consumer deepening the C stack (the 10234 storm)
    local nowN = os.clock()
    if char ~= state._ncChar or nowN >= (state._ncNext or 0) then
        local _parts = {}
        for _, p in ipairs(char:GetDescendants()) do
            if p:IsA("BasePart") then _parts[#_parts + 1] = p end
        end
        state._ncParts = _parts
        state._ncChar = char
        state._ncNext = nowN + 0.5
    end
    local _partsN = state._ncParts or {}
    local _collisionWanted = (settings.Misc.NoClip and settings.Misc.NoClipActive)
        or ((settings.Strafe.Enabled or settings.AutoTarget.Enabled) and (_strafeTarget or state._atOrbit))
    if _collisionWanted then
        local _collision = state._ncCollision
        if not _collision then _collision = {} state._ncCollision = _collision end
        for _, p in ipairs(_partsN) do
            if p.Name ~= services._strHitbox then
                if _collision[p] == nil then _collision[p] = p.CanCollide end
                if p.CanCollide then p.CanCollide = false end
            end
        end
        _noClipOn = true
    elseif _noClipOn then
        local _collision = state._ncCollision
        if _collision then
            for p, original in pairs(_collision) do
                if p.Parent then p.CanCollide = original end
            end
        end
        state._ncCollision = {}
        _noClipOn = false
    end
end)))

table.insert(state.Connections, services.RunService.Heartbeat:Connect(CTN_NO_VIRTUALIZE(function()
    -- v396: mirror the AT/strafe target for the HC silent layer - the
    -- layer runs in its own closure and cannot see _strafeTarget directly
    state._hcAutoTarget = _strafeTarget
    -- v150: Auto Target reuses the orbit flight, so keep the loop alive while it is armed
    if not settings.Strafe.Enabled and not settings.AutoTarget.Enabled then _strafeTarget = nil state._hcAutoTarget = nil return end
    if settings.AutoTarget.Enabled and state._atStomp then return end
    if state._shopBusy then return end
    local tgt = _strafeTarget
    if not _silentOn() and not settings.AutoTarget.Enabled and _Camlock.Active and _Camlock.Target and _Camlock.Target.Character then
        tgt = _Camlock.Target
    end
    if not tgt then return end
    if not tgt.Parent then _strafeTarget = nil return end
    local schar = tgt.Character
    local shum = schar and schar:FindFirstChildOfClass("Humanoid")
    if not (schar and shum and shum.Health > 0) then
        if not settings.AutoTarget.Enabled then _strafeTarget = nil end
        return
    end
    do
        -- v160: knocked target - the game parks their real model high in the sky;
        -- orbiting it teleports US into the sky. Drop it; the AT stomp pass
        -- handles the body from its last ground position.
        local sbe = schar:FindFirstChild("BodyEffects")
        local sko = sbe and (sbe:FindFirstChild("K.O") or sbe:FindFirstChild("KO"))
        if sko and sko.Value then
            if not settings.AutoTarget.Enabled then _strafeTarget = nil end
            return
        end
    end
    local sroot = schar:FindFirstChild("HumanoidRootPart")
    if not sroot then return end
    local lchar = LocalPlayer.Character
    local lroot = lchar and lchar:FindFirstChild("HumanoidRootPart")
    local lhum = lchar and lchar:FindFirstChildOfClass("Humanoid")
    if not (lroot and lhum and lhum.Health > 0) then return end
    do
        local nowS = tick()
        local angle = nowS * settings.Strafe.Speed
        -- v127: built-in 3D motion - vertical bob + gentle radius pulse (no extra settings)
        local bob = math.sin(nowS * 1.6) * 3
        local rad = settings.Strafe.Radius * (1 + 0.15 * math.sin(nowS * 0.9))
        -- v200/v367: ground-adaptive height. The v200 form took math.min(target Y,
        -- ground hit Y) with NO distance limit: when the target was airborne
        -- (jump pad, fling, another flyer) the ray found the street far below and
        -- the orbit followed the target's XZ while glued to the ground Y - the
        -- own character was driven into/through the terrain. Now the ray hit is
        -- only trusted when it is the floor directly under the target (<= 15
        -- studs); otherwise the orbit keeps the target's own Y. The final Y is
        -- additionally clamped never below the ground + 2.
        local baseY = sroot.Position.Y
        do
            local rp = state._orbitParams
            if not rp then
                rp = RaycastParams.new()
                rp.FilterType = Enum.RaycastFilterType.Blacklist
                state._orbitParams = rp
            end
            rp.FilterDescendantsInstances = { lroot, sroot, lchar, schar }
            local okH, hit = pcall(function()
                return workspace:Raycast(Vector3.new(sroot.Position.X, sroot.Position.Y + 50, sroot.Position.Z), Vector3.new(0, -1200, 0), rp)
            end)
            if okH and hit and hit.Position then
                local dy = sroot.Position.Y - hit.Position.Y
                if dy >= 0 and dy <= 15 then baseY = hit.Position.Y end
            end
        end
        local posY = baseY + settings.Strafe.Height + bob
        if baseY ~= sroot.Position.Y and posY < baseY + 2 then posY = baseY + 2 end
        local pos = Vector3.new(sroot.Position.X + math.cos(angle) * rad, posY, sroot.Position.Z + math.sin(angle) * rad)
        lroot.CFrame = CFrame.new(pos, sroot.Position)
    end
end)))

local _rfState = {
    cached = setmetatable({}, { __mode = "k" }),
    hooked = setmetatable({}, { __mode = "k" }),
    queued = setmetatable({}, { __mode = "k" }),
    lastShot = setmetatable({}, { __mode = "k" }),
    conns = setmetatable({}, { __mode = "k" }),
    nextScan = 0,
    nextMaint = 0,
}
_rfRearm = function(on)
    if _rfState.restoreList then
        for _, list in pairs(_rfState.cached) do
            _rfState.restoreList(list)
        end
    end
    for _, c in pairs(_rfState.conns) do pcall(function() c:Disconnect() end) end
    table.clear(_rfState.conns)
    table.clear(_rfState.hooked)
    table.clear(_rfState.queued)
    table.clear(_rfState.lastShot)
    table.clear(_rfState.cached)
    if on then
        _rfState.nextScan = 0
        _rfState.nextMaint = 0
    end
end

_rfState.isCooldownName = function(name)
    local n = tostring(name or ""):lower()
    return n:find("cool", 1, true) ~= nil
        or n:find("delay", 1, true) ~= nil
        or n == "rate"
        or n == "firerate"
        or n == "fire_rate"
        or n == "cd"
        or (n:find("next", 1, true) ~= nil and n:find("shot", 1, true) ~= nil)
        or (n:find("last", 1, true) ~= nil and n:find("shot", 1, true) ~= nil)
end

local function _rfZeroList(list)
    local floor = math.max(settings.RapidFire.Floor or 0, 0.05)
    for _, item in ipairs(list) do
        for _, i in ipairs(item.idx) do
            local ok, name, value = pcall(debug.getupvalue, item.fn, i)
            if ok and _rfState.isCooldownName(name) and type(value) == "number" and value > floor and value <= 3 then
                if item.original[i] == nil then item.original[i] = value end
                pcall(debug.setupvalue, item.fn, i, floor)
            end
        end
    end
end

_rfState.restoreList = function(list)
    for _, item in ipairs(list) do
        for i, original in pairs(item.original) do
            pcall(debug.setupvalue, item.fn, i, original)
        end
    end
end

local function _rfScanTool(tool)
    local list = {}
    pcall(function()
        for _, v in ipairs(getconnections(tool.Activated)) do
            local fn = v.Function
            if type(fn) == "function" then
                local idxs, original = {}, {}
                local ok, info = pcall(debug.getinfo, fn)
                if ok and type(info) == "table" and info.nups then
                    for i = 1, info.nups do
                        local ok2, name, value = pcall(debug.getupvalue, fn, i)
                        if ok2 and _rfState.isCooldownName(name) and type(value) == "number" and value > 0 and value <= 3 then
                            table.insert(idxs, i)
                            original[i] = value
                        end
                    end
                elseif type(getupvalues) == "function" then
                    local ok3, ups = pcall(getupvalues, fn)
                    if ok3 and type(ups) == "table" then
                        for key, value in pairs(ups) do
                            local index = type(key) == "number" and key or nil
                            local name = type(key) == "string" and key or nil
                            if not index then
                                local n = 1
                                while true do
                                    local okName, upname = pcall(debug.getupvalue, fn, n)
                                    if not okName or upname == nil then break end
                                    if upname == key then index, name = n, upname break end
                                    n = n + 1
                                end
                            elseif not name then
                                local okName, upname = pcall(debug.getupvalue, fn, index)
                                if okName then name = upname end
                            end
                            if index and _rfState.isCooldownName(name) and type(value) == "number" and value > 0 and value <= 3 then
                                table.insert(idxs, index)
                                original[index] = value
                            end
                        end
                    end
                end
                if #idxs > 0 then
                    table.insert(list, { fn = fn, idx = idxs, original = original })
                end
            end
        end
    end)
    return list
end
table.insert(state.Connections, services.RunService.Heartbeat:Connect(CTN_NO_VIRTUALIZE(function()
    if not settings.RapidFire.Enabled then return end
    local nowRF0 = os.clock()
    local floorRF = math.max(settings.RapidFire.Floor or 0, 0.05)
    for toolRF, listRF in pairs(_rfState.cached) do
        local lastRF = _rfState.lastShot[toolRF]
        if lastRF and nowRF0 - lastRF >= floorRF then
            _rfZeroList(listRF)
            _rfState.lastShot[toolRF] = nil
        end
    end
    if type(getconnections) ~= "function" then return end
    -- v197: 10Hz cap - the v196 log hit "C stack overflow" inside this
    -- Heartbeat; hammering the injector signal internals at 60Hz is the
    -- prime suspect
    if nowRF0 < (state._rfNext or 0) then return end
    state._rfNext = nowRF0 + 0.1
    local char2 = LocalPlayer.Character
    local tool = char2 and char2:FindFirstChildOfClass("Tool")
    -- v515: copies nest/rename the gun script (their remote sat in
    -- ReplicatedStuff.p1eb5ecd233a) - accept GunScript anywhere in the
    -- tool or any LocalScript with "gun" in its name
    local _isGun = false
    if tool then
        if tool:FindFirstChild("GunScript", true) then
            _isGun = true
        else
            for _, d in ipairs(tool:GetDescendants()) do
                if d:IsA("LocalScript") and d.Name:lower():find("gun", 1, true) then
                    _isGun = true
                    break
                end
            end
        end
    end
    if not _isGun then return end
    local nowRF = os.clock()
    local cached = _rfState.cached[tool]
    if not cached or nowRF >= _rfState.nextScan then
        _rfState.nextScan = nowRF + 1.0
        cached = _rfScanTool(tool)
        _rfState.cached[tool] = cached
    end
    if not _rfState.hooked[tool] then
        local okH, conn = pcall(function()
            return tool.Activated:Connect(function()
                if not settings.RapidFire.Enabled then return end
                _rfState.lastShot[tool] = os.clock()
                if _rfState.queued[tool] then return end
                local c = _rfState.cached[tool]
                if c and #c > 0 then
                    _rfState.queued[tool] = true
                    task.defer(function()
                        _rfState.queued[tool] = nil
                        if not settings.RapidFire.Enabled or _rfState.cached[tool] ~= c then return end
                        _rfZeroList(c)
                    end)
                end
            end)
        end)
        if okH and conn then
            _rfState.hooked[tool] = true
            _rfState.conns[tool] = conn
        end
    end
    if cached and #cached > 0 and nowRF >= _rfState.nextMaint then
        _rfState.nextMaint = nowRF + 0.2
        _rfZeroList(cached)
    end
end)))
state._legacyInputBegan = function(input, gpe)
    if gpe then return end
    do
        -- v205: pause input handling while a C stack overflow storm is active
        local _stE = __ctnEnv.CTN_STORM_GET()
        if _stE and os.clock() < (_stE.t or 0) then return end
    end
    -- v305: the game-select overlay must be answered first
    if state._gameSelectOpen then return end
    if _keybindCapture then return end
    local _mouseBtnName = state._mouseBtnNameOf(input.UserInputType)
    if input.UserInputType == Enum.UserInputType.Keyboard or _mouseBtnName then
        local key = _mouseBtnName or (input.KeyCode and input.KeyCode.Name)
        -- v302: Ctrl+F opens the settings search while the menu is open
        if _main.Visible and key == "F" and (services.UIS:IsKeyDown(Enum.KeyCode.LeftControl) or services.UIS:IsKeyDown(Enum.KeyCode.RightControl)) then
            pcall(function() if state._openSearch then state._openSearch() end end)
            return
        end
        if state._inputMatchesBind(input, settings.MenuKey) then
            if _main.Visible then
                -- v302: closing shrinks the window instead of vanishing it
                pcall(function()
                    services.TweenService:Create(_uiScale, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Scale = settings.UIScale * 0.88 }):Play()
                end)
                task.delay(0.12, function() pcall(function() _main.Visible = false end) end)
            else
                _main.Visible = true
                -- v210: after several deaths the window could stop coming back
                -- (ScreenGui disabled/re-parented underneath us) - force
                -- recover the container state every time the menu is shown
                pcall(function()
                    if not ScreenGui.Parent then ScreenGui.Parent = game:GetService("CoreGui") end
                    ScreenGui.Enabled = true
                    ScreenGui.DisplayOrder = 999
                end)
                if state._uiPop then pcall(state._uiPop) end
            end
            return
        end
        if state._inputMatchesBind(input, settings.Silent.Bind) and settings.Silent.Enabled and settings.Silent.Mode ~= "Always" then
            if settings.Silent.Mode == "Hold" then
                settings.Silent.Active = true
            else
                settings.Silent.Active = not settings.Silent.Active
            end
            if _updateFovCircle then _updateFovCircle() end
        end
        -- v201: hotkey presses mirror their state as toasts
        if state._inputMatchesBind(input, settings.Speed.Bind) and settings.Speed.Enabled then
            settings.Speed.Active = not settings.Speed.Active
            pcall(function() if state._toast then state._toast("Speed:  " .. (settings.Speed.Active and "ON" or "OFF"), settings.Speed.Active and themes[state.Current].Accent or Color3.fromRGB(150, 150, 162)) end end)
        end
        if state._inputMatchesBind(input, settings.Jump.Bind) and settings.Jump.Enabled then
            settings.Jump.Active = not settings.Jump.Active
            pcall(function() if state._toast then state._toast("Jump:  " .. (settings.Jump.Active and "ON" or "OFF"), settings.Jump.Active and themes[state.Current].Accent or Color3.fromRGB(150, 150, 162)) end end)
        end
        if state._inputMatchesBind(input, settings.Spider.Bind) and settings.Spider.Enabled then
            settings.Spider.Active = not settings.Spider.Active
            pcall(function() if state._toast then state._toast("Spider:  " .. (settings.Spider.Active and "ON" or "OFF"), settings.Spider.Active and themes[state.Current].Accent or Color3.fromRGB(150, 150, 162)) end end)
        end
        if settings.Fly and state._inputMatchesBind(input, settings.Fly.Bind) and settings.Fly.Enabled then
            settings.Fly.Active = not settings.Fly.Active
            pcall(function() if state._toast then state._toast("Fly:  " .. (settings.Fly.Active and "ON" or "OFF"), settings.Fly.Active and themes[state.Current].Accent or Color3.fromRGB(150, 150, 162)) end end)
        end
        if state._inputMatchesBind(input, settings.Misc.ClickTPBind) and settings.Misc.ClickTP then
            local c = LocalPlayer.Character
            local hrp = c and c:FindFirstChild("HumanoidRootPart")
            if hrp then
                pcall(function()
                    local cam = workspace.CurrentCamera
                    local mloc = _mouseViewportPosition()
                    local ray = cam:ViewportPointToRay(mloc.X, mloc.Y)
                    local params = RaycastParams.new()
                    params.FilterType = Enum.RaycastFilterType.Exclude
                    params.FilterDescendantsInstances = { c }
                    local res = workspace:Raycast(ray.Origin, ray.Direction * 5000, params)
                    if res and res.Position then
                        -- v491: chunked in HC - the movement check rubberbands
                        -- instant jumps and locks weapons after a flag
                        task.spawn(function()
                            state._safeTP(CFrame.new(res.Position + Vector3.new(0, 3, 0)))
                        end)
                    end
                end)
            end
        end
        if state._inputMatchesBind(input, settings.Misc.NoClipBind) and settings.Misc.NoClip then
            settings.Misc.NoClipActive = not settings.Misc.NoClipActive
            -- v201: toast on noclip toggle
            pcall(function() if state._toast then state._toast("NoClip:  " .. (settings.Misc.NoClipActive and "ON" or "OFF"), settings.Misc.NoClipActive and themes[state.Current].Accent or Color3.fromRGB(150, 150, 162)) end end)
        end
        if state._inputMatchesBind(input, settings.TriggerBot.Bind) and settings.TriggerBot.Enabled and settings.TriggerBot.Mode ~= "Always" then
            -- v456: the bind arms the trigger like Silent Aim - it no longer
            -- switches the checkbox on and off
            if settings.TriggerBot.Mode == "Hold" then
                settings.TriggerBot.Active = true
            else
                settings.TriggerBot.Active = not settings.TriggerBot.Active
            end
        end
        if state._inputMatchesBind(input, settings.Strafe.Bind) then
            if settings.Strafe.Enabled then
                if _strafeTarget then
                    _strafeTarget = nil
                else
                    _strafeTarget = _strafePick()
                end
                if state.CurrentTab == "Rage" then
                    task.defer(function() if _showPageFn then _showPageFn("Rage") end end)
                end
            end
        end
        if state._inputMatchesBind(input, settings.ESP.Bind) then
            if settings.ESP.Enabled then
                settings.ESP.Active = not settings.ESP.Active
                if state._espSyncRender then state._espSyncRender() end
            end
        end
        if state._inputMatchesBind(input, settings.Camlock.ToggleKey) then
            if not settings.Camlock.Enabled then
                settings.Camlock.Enabled = true
                state.Values = state.Values or {}
                state.Values["cam_enabled"] = true
            end
            if settings.Camlock.Mode == "Always" or settings.Camlock.Mode == "Hold" then
                _camEnable()
            elseif _Camlock.Active then
                _camDisable()
            else
                _camEnable()
            end
        end
    end
end

state._legacyInputEnded = function(input)
    if settings.Silent.Enabled and settings.Silent.Mode == "Hold" and state._inputMatchesBind(input, settings.Silent.Bind) then
        settings.Silent.Active = false
        if _updateFovCircle then _updateFovCircle() end
    end
    if settings.TriggerBot.Enabled and settings.TriggerBot.Mode == "Hold" and state._inputMatchesBind(input, settings.TriggerBot.Bind) then
        settings.TriggerBot.Active = false
    end
    if settings.Camlock.Enabled and settings.Camlock.Mode == "Hold" and state._inputMatchesBind(input, settings.Camlock.ToggleKey) then
        _camDisable()
    end
end
table.insert(state.Connections, services.UIS.InputBegan:Connect(state._legacyInputBegan))
table.insert(state.Connections, services.UIS.InputEnded:Connect(state._legacyInputEnded))

-- v444: animation sniffer - EVERY animation played on the local character by
-- ANY script (cysense, juju, the game itself) is logged ONCE with its id. The
-- cysense dance ids are hardcoded in its obfuscated source and exist nowhere
-- else - playing them with the sniffer on is the only way to capture them.
-- Click each cysense dance, then send the "sniff:" lines from F9.
state._anSniffed = {}
state._anSniffChar = function(char)
    task.spawn(function()
        local hum = char:WaitForChild("Humanoid", 10)
        if not hum then return end
        hum.AnimationPlayed:Connect(function(track)
            local _sa = track and track.Animation
            local _sid = _sa and tostring(_sa.AnimationId):match("%d+")
            if _sid and not state._anSniffed[_sid] then
                state._anSniffed[_sid] = true
                -- v448: the Animate script fires WalkAnim/RunAnim/JumpAnim/
                -- FallAnim/IdleAnim on every spawn and step - they are
                -- movement, not dances, and only flooded F9; exact-name
                -- filter, so real dances with those words inside still log
                local _snJunk = { walkanim = true, runanim = true, jumpanim = true, fallanim = true, idleanim = true, idle = true, idle1 = true, idle2 = true, climb = true, climbanim = true, swim = true, sit = true, sitanim = true, sit2 = true, toolnone = true, toolnoneanim = true, none = true, jump = true, fall = true, walk = true, run = true }
                if not _snJunk[string.lower(tostring(_sa.Name))] then
                    if type(getgenv) == "function" and getgenv().VAVILON_DEBUG == true then
                        VAVILON_LOG("[Vavilon] sniff: animation id " .. _sid .. " played (" .. tostring(_sa.Name) .. ")")
                    end
                end
            end
        end)
    end)
end
if LocalPlayer.Character then state._anSniffChar(LocalPlayer.Character) end
table.insert(state.Connections, LocalPlayer.CharacterAdded:Connect(function(char) state._anSniffChar(char) end))

table.insert(state.Connections, LocalPlayer.CharacterAdded:Connect(function(char)
    task.spawn(function()
        if state._killed then return end
        for _ = 1, 240 do
            task.wait(0.25)
            if state._killed then return end
            pcall(function()
                state._setHeadless(char, settings.Avatar.Headless)
                state._accSetHidden(char, settings.Avatar.NoAccessories)
            end)
        end
    end)
    state._setHeadless(char, settings.Avatar.Headless)
    state._accSetHidden(char, settings.Avatar.NoAccessories)
    _camDisable()
end))

-- v415: headless persistence - the game (or a knock/revive without a new
-- CharacterAdded) re-shows the head after a couple of deaths; re-apply every
-- second while the toggle is on
;(function()
    local _timer = { Connected = true }
    function _timer:Disconnect()
        self.Connected = false
    end
    table.insert(state.Connections, _timer)
    local _tick = CTN_NO_VIRTUALIZE(function()
        if not settings.Avatar.Headless then return end
        state._setHeadless(LocalPlayer.Character, true)
    end)
    task.spawn(function()
        while _timer.Connected and not state._killed do
            task.wait(0.25)
            if not _timer.Connected or state._killed then break end
            _tick()
        end
    end)
end)()

_applyTheme("Dark")
pcall(function() _applyBackground(settings.Background.Preset, settings.Background.Custom) end)
pcall(function() if setfpscap then setfpscap(1000) end end)
_showPage("Combat")
-- v135: dead-man's-switch - after eject, surviving connections/threads finish the cleanup themselves
do
    local _wdKill
    _wdKill = function(_obj, _depth)
        local _t = type(_obj)
        if _t == "userdata" then
            pcall(function() if _obj.Remove then
                pcall(function() _obj.Visible = false end)
            end end)
        elseif _t == "table" and _depth < 2 then
            for _, _v in pairs(_obj) do _wdKill(_v, _depth + 1) end
        end
    end
    table.insert(state.Connections, services.RunService.Heartbeat:Connect(CTN_NO_VIRTUALIZE(function()
        if not state._killed or state._wdDone then return end
        state._wdDone = true
        for _, c in ipairs(state.Connections) do pcall(function() c:Disconnect() end) end
        state.Connections = {}
        for _, o in pairs(state.ESPPool) do pcall(function() _wdKill(o, 0) end) end
        state.ESPPool = {}
        do
            local reg = type(getgenv) == "function" and getgenv().VAVILON_DRAWINGS or nil
            if type(reg) == "table" then
                for _, dw in pairs(reg) do pcall(function() _wdKill(dw, 0) end) end
            end
            if type(getgenv) == "function" then getgenv().VAVILON_DRAWINGS = {} end
        end
        pcall(function() ScreenGui:Destroy() end)
        pcall(function() getgenv().VAVILON_UNLOAD = nil end)
        VAVILON_LOG("[Vavilon] Watchdog: cleaned up leftover visuals/threads")
    end)))
end
if type(getgenv) == "function" then
    getgenv().VAVILON_UNLOAD = function()
        state._killed = true
        if _Camlock.unbind then _Camlock.unbind() end
        if state._espStopRender then state._espStopRender() end
        -- v156: kill every v156+ hook layer (namecall/index/getAim all check this flag)
        if type(getgenv) == "function" then getgenv().VAVILON_DEAD = true end
        -- v239: UNLOAD never removed the metamethod hooks (only eject did),
        -- so a re-inject stacked a second dead layer on top of them. Remove
        -- them here as well; the fresh instance re-hooks a clean chain.
        pcall(function() if state._unhookIndex then state._unhookIndex() end end)
        pcall(function() if state._unhookNamecall then state._unhookNamecall() end end)
        pcall(function() if state._unhookSpread then state._unhookSpread() end end)
        -- v156: give the game its own getAim back - the stale hook broke all shooting
        -- v299: prefer the TRUE original from the registry (a re-executed instance
        -- captured _old while a dead layer was still chained)
        pcall(function()
            local _gorig = type(getgenv) == "function" and getgenv().VAVILON_GUN_ORIG or nil
            local _gmod = type(getgenv) == "function" and getgenv().VAVILON_GUN_MOD or nil
            if _gmod and _gorig and rawequal(_gmod, _gh) then _gh.getAim = _gorig
            elseif _gh and _old then _gh.getAim = _old end
        end)
        -- v175: same fake-char cleanup as eject - UNLOAD never touched it, so a
        -- re-inject kept LocalPlayer.Character on the fake/destroyed model and the
        -- Framework kept error-storming (plasticine for everyone)
        do
            local _fkU = nil
            pcall(function() _fkU = game:GetService("CorePackages"):FindFirstChild("_vavilon_fakechar") end)
            if _fkU then
                pcall(function()
                    local cur = LocalPlayer.Character
                    if cur == _fkU or cur == nil or cur.Parent == nil then
                        local real = state._asRealChar
                        if not (real and real.Parent) then
                            local wp = workspace:FindFirstChild("Players")
                            real = wp and wp:FindFirstChild(LocalPlayer.Name) or nil
                            if not (real and real.Parent) then real = workspace:FindFirstChild(LocalPlayer.Name) end
                        end
                        if real and real.Parent then
                            LocalPlayer.Character = real
                            pcall(function()
                                local rh = real:FindFirstChildOfClass("Humanoid")
                                workspace.CurrentCamera.CameraSubject = rh or real
                            end)
                            VAVILON_LOG("[Vavilon] Unload: fake char cleared, character repointed")
                        else
                            VAVILON_LOG("[Vavilon] Unload: fake char cleared, real body not found")
                        end
                    end
                end)
                pcall(function() _fkU:Destroy() end)
            end
            state._asRealChar = nil
        end
        -- v139: restore game visuals (executor eject never did - other players stayed glitched)
        do
            local _lch = LocalPlayer.Character
            local _unloadHadCustom = state._avatarAppliedTarget ~= nil or state._avatarAppliedNickname ~= nil
                or (state._avatarOriginalDescriptions and next(state._avatarOriginalDescriptions) ~= nil)
            if state._avatarCleanup then
                pcall(state._avatarCleanup, { restoreAppearance = true, hadTarget = _unloadHadCustom })
            end
            if not state._avatarCleanup and _lch then
                pcall(function()
                    state._setHeadless(_lch, false)
                end)
                pcall(function() state._accSetHidden(_lch, false) end)
                for _, _pn in ipairs({ "RightUpperLeg", "RightLowerLeg", "RightFoot" }) do
                    pcall(function()
                        local _p = _lch:FindFirstChild(_pn)
                        local _kc = _p and state.KorbloxCache[_p]
                        if _p and _kc then
                            _p.Material = _kc.mat
                            _p.Color = _kc.col
                            _p.Transparency = _kc.tr or 0
                            state.KorbloxCache[_p] = nil
                        end
                    end)
                end
            end
            pcall(function() state._releaseGrabs() end)
            -- v174: same stability gate as the eject path - UNLOAD used to
            -- Size-write any cached body that was not knocked/grabbed, including
            -- ones mid-ragdoll (just thrown, K.O not replicated yet), mangling
            -- them into plasticine. Stable bodies restore immediately; unstable
            -- ones get the outline removed now and a re-checked delayed restore
            -- through the shared cleanup.
            local _unRestored, _unDeferred = 0, 0
            local function _unRestore(root2, c2)
                state._hbRestoreRoot(root2, c2)
                state._hbDestroyVisual(c2)
                local ol = root2:FindFirstChild("_vavilonOutline")
                if ol then ol:Destroy() end
            end
            for _, _pl in ipairs(services.Players:GetPlayers()) do
                if _pl.Character then
                    pcall(function()
                        local _rt = _pl.Character:FindFirstChild("HumanoidRootPart")
                        local _c = _rt and state.HitboxCache[_rt]
                        if _rt and _c then
                            state.HitboxCache[_rt] = nil
                            if state._hbStable and state._hbStable(_pl, _rt) then
                                _unRestored = _unRestored + 1
                                pcall(function() _unRestore(_rt, _c) end)
                            else
                                _unDeferred = _unDeferred + 1
                                state._hbDestroyVisual(_c)
                                pcall(function()
                                    local _ol = _rt:FindFirstChild("_vavilonOutline")
                                    if _ol then _ol:Destroy() end
                                end)
                                state._hbScheduleRestore(_rt, _c)
                            end
                        end
                    end)
                end
            end
            VAVILON_LOG("[Vavilon] Unload: hitbox restored " .. _unRestored .. ", deferred " .. _unDeferred)
            pcall(function() state._diagProbe("unload") end)
            state._hbCleanupCache()
        end
        pcall(function() if state._sc2Restore then state._sc2Restore() end end)
        pcall(function()
            if shared.Saved and shared.Saved.GunModifiers and shared.Saved.GunModifiers.SkinChanger then
                shared.Saved.GunModifiers.SkinChanger.Enabled = false
            end
        end)
        for _, _uc in ipairs(state.Connections) do
            pcall(function() _uc:Disconnect() end)
        end
        state.Connections = {}
        for _, _uo in pairs(state.ESPPool) do pcall(_espDestroy, _uo) end
        state.ESPPool = {}
        if type(getgenv) == "function" then getgenv().VAVILON_DRAWINGS = {} end
        pcall(function() ScreenGui:Destroy() end)
        getgenv().VAVILON_UNLOAD = nil
    end
end
do
    local _charLastText, _charLastAt = nil, 0
    local function _charLog(msg)
        VAVILON_LOG("[Vavilon] /avatar: " .. tostring(msg))
    end
    local function _charJsonDecode(text)
        local ok, result = pcall(function()
            return game:GetService("HttpService"):JSONDecode(text)
        end)
        if ok then return result end
        return nil
    end
    local function _charPostJson(url, body)
        local req = request or http_request or (syn and syn.request) or (http and http.request)
        if req then
            local ok, res = pcall(req, {
                Url = url,
                Method = "POST",
                Headers = { ["Content-Type"] = "application/json" },
                Body = body,
            })
            if ok and res and res.StatusCode == 200 then return res.Body end
        end
        local okS, resS = pcall(function()
            return game:GetService("HttpService"):PostAsync(url, body, Enum.HttpContentType.ApplicationJson)
        end)
        if okS then return resS end
        return nil
    end
    state._avatarResolveUserId = function(nick)
        local okP, plr = pcall(function() return Players:GetPlayerByName(nick) end)
        if okP and plr then return plr.UserId end
        local body = '{"usernames":["' .. nick .. '"],"excludeBannedUsers":false}'
        local okR, raw = pcall(_charPostJson, "https://users.roblox.com/v1/usernames/users", body)
        if not okR or type(raw) ~= "string" then return nil end
        local data = _charJsonDecode(raw)
        if type(data) == "table" and type(data.data) == "table" and data.data[1] and data.data[1].id then
            return data.data[1].id
        end
        return nil
    end
    state._avatarOriginalDescriptions = state._avatarOriginalDescriptions or setmetatable({}, { __mode = "k" })

    local function avatarRememberOriginal(char, humanoid)
        if not char or not humanoid or state._avatarOriginalDescriptions[char] then return end
        local original
        if humanoid.GetAppliedDescription then
            local ok, description = pcall(function() return humanoid:GetAppliedDescription() end)
            if ok then original = description end
        end
        if not original then
            local ok, description = pcall(function()
                return Players:GetHumanoidDescriptionFromUserIdAsync(LocalPlayer.UserId)
            end)
            if ok then original = description end
        end
        if original then state._avatarOriginalDescriptions[char] = original end
    end

    state._restoreAvatarAppearance = function(char)
        local original = char and state._avatarOriginalDescriptions[char]
        if not original then return false end
        local humanoid = char:FindFirstChildOfClass("Humanoid")
        if not humanoid then return false end
        local ok = pcall(function()
            if humanoid.ApplyDescription then
                humanoid:ApplyDescription(original)
            else
                humanoid:ApplyDescriptionAsync(original)
            end
        end)
        if ok then
            state._avatarOriginalDescriptions[char] = nil
            return true
        end
        return false
    end

    state._avatarCleanup = function(options)
        options = options or {}
        local extraLoop = state.NovaUI and state.NovaUI.Extra
        if extraLoop and type(extraLoop.StopSourceLoop) == "function" then
            pcall(extraLoop.StopSourceLoop)
        end
        local char = LocalPlayer.Character
        local hadOriginal = char and state._avatarOriginalDescriptions[char] ~= nil
        local hadTarget = options.hadTarget == true or state._avatarAppliedTarget ~= nil
            or state._avatarAppliedNickname ~= nil or hadOriginal
        state._avatarAppliedTarget = nil
        state._avatarAppliedNickname = nil
        settings.Avatar.Headless = false
        settings.Avatar.Korblox = false
        settings.Avatar.NoAccessories = false
        settings.CustomAvatar.Enabled = false
        settings.CustomAvatar.Image = ""
        settings.CustomAvatar.Name = ""
        if char then
            pcall(function() state._setHeadless(char, false) end)
            pcall(function() state._accSetHidden(char, false) end)
            pcall(function() state._applyKorblox(char, false) end)
            if options.restoreAppearance and hadTarget then pcall(state._restoreAvatarAppearance, char) end
        end
        if LocalPlayer.Character then
            pcall(state._restoreCharacterVisibility, LocalPlayer.Character)
        end
        if state._applyFooterAvatar then pcall(state._applyFooterAvatar) end
        return hadTarget
    end

    state._avatarApply = function(userId)
        local okAvatar, avatarText = pcall(function()
            return game:HttpGet("https://avatar.roblox.com/v1/users/" .. tostring(userId) .. "/avatar")
        end)
        local avatar = okAvatar and _charJsonDecode(avatarText) or nil
        local okDesc, desc = pcall(function()
            return Players:GetHumanoidDescriptionFromUserIdAsync(userId)
        end)
        if not okDesc or not desc then return false, "description API unavailable" end
        if type(avatar) == "table" and type(avatar.emotes) == "table" and desc.AddEmote then
            for _, e in ipairs(avatar.emotes) do
                if type(e) == "table" and e.assetId then
                    pcall(function() desc:AddEmote(e.assetName or "Emote", e.assetId) end)
                end
            end
        end
        local char = LocalPlayer.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if not hum then return false, "no character" end
        avatarRememberOriginal(char, hum)
        local function applyDesc()
            if hum.ApplyDescription then hum:ApplyDescription(desc)
            else hum:ApplyDescriptionAsync(desc) end
        end
        local okApply, errApply = pcall(applyDesc)
        if not okApply then
            if desc.SetEmotes then pcall(function() desc:SetEmotes({}) end) end
            local ok2, err2 = pcall(applyDesc)
            if not ok2 then return false, tostring(err2 or errApply) end
        end
        state._avatarAppliedTarget = userId
        return true
    end
    local function _charHandle(text)
        if type(text) ~= "string" then return end
        if text:match("^/avatar%s*$") then
            _charLog("usage: /avatar <nickname>")
            return
        end
        local nick = text:match("^/avatar%s+(%S+)")
        if not nick then return end
        local now = os.clock()
        if text == _charLastText and now - _charLastAt < 1 then return end
        _charLastText, _charLastAt = text, now
        task.spawn(function()
            local userId = state._avatarResolveUserId(nick)
            if not userId then
                _charLog("user not found: " .. nick)
                return
            end
            local ok, err = state._avatarApply(userId)
            if ok then
                _charLog("applied visual avatar for " .. nick)
            else
                _charLog("failed: " .. tostring(err))
            end
        end)
    end
    local okHook, errHook = pcall(function()
        local tcs = game:GetService("TextChatService")
        if tcs and tcs.OnIncomingMessage then
            tcs.OnIncomingMessage:Connect(function(message)
                if not message or not message.TextSource then return end
                if message.TextSource.UserId ~= LocalPlayer.UserId then return end
                _charHandle(message.Text)
            end)
        else
            local chat = game:GetService("Chat")
            chat.MessageReceived:Connect(function(message, speakerName, speakerUserId)
                if speakerUserId ~= LocalPlayer.UserId then return end
                _charHandle(message)
            end)
        end
    end)
    if not okHook then _charLog("chat hook failed: " .. tostring(errHook)) end
end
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
end, __vavilon_hnd)
if not __vavilon_ok then
	warn("[Vavilon] Load failed:", __vavilon_err)
end
