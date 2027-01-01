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
            if _ch.Name == "_ui" or _ch.Name == "VavilonHUD" or _ch.Name == "VavilonUI" or _ch.Name == "_vavilon_load_error" then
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
    Current = "Dark Purple",
    Values = {},
    Connections = {},
    CurrentTab = nil,
    KillBtn = nil,
    ESPPool = {},
    HitboxCache = setmetatable({}, { __mode = "k" }),
    LastConfig = "",
    PlayerTags = {},
    PriorityTags = {},
    AutoTargetTags = {},
    AccT = setmetatable({}, { __mode = "k" }),
}

state._mouseViewportPosition = _mouseViewportPosition
state._mouseGuiPosition = function()
    return Vector2.new(mouse.X, mouse.Y)
end

state._setAvatarTarget = function(nameOrId, userId)
    local nickname = tostring(nameOrId)
    local numericId = tonumber(userId)
    if not numericId and (type(nameOrId) == "number" or type(nameOrId) == "string") then
        numericId = tonumber(nameOrId)
    end
    state._avatarAppliedNickname = nickname
    state.activeAvatarTarget = {
        nickname = nickname,
        userId = numericId,
        targetUserId = numericId,
        source = nameOrId,
    }
end

state._clearAvatarTarget = function()
    state._avatarAppliedNickname = nil
    state.activeAvatarTarget = nil
end

local function _tagUserId(playerOrId)
    if type(playerOrId) == "number" then return playerOrId end
    if type(playerOrId) == "table" or typeof(playerOrId) == "Instance" then
        local userId = playerOrId.UserId
        if type(userId) == "number" then return userId end
    end
    return nil
end

state._isWhitelisted = function(playerOrId)
    local userId = _tagUserId(playerOrId)
    return userId ~= nil and state.PlayerTags[userId] == "whitelist"
end

state._isPriority = function(playerOrId)
    local userId = _tagUserId(playerOrId)
    if userId == nil or state.PlayerTags[userId] == "whitelist" then return false end
    return state.PriorityTags[userId] == true or state.PlayerTags[userId] == "priority"
end

state._isAutoTarget = function(playerOrId)
    local userId = _tagUserId(playerOrId)
    if userId == nil or state.PlayerTags[userId] == "whitelist" then return false end
    return state.AutoTargetTags[userId] == true or state.PlayerTags[userId] == "autotarget"
end

state._syncLegacyPlayerTag = function(userId)
    if userId == nil or state.PlayerTags[userId] == "whitelist" then return end
    if state.PriorityTags[userId] then
        state.PlayerTags[userId] = "priority"
    elseif state.AutoTargetTags[userId] then
        state.PlayerTags[userId] = "autotarget"
    else
        state.PlayerTags[userId] = nil
    end
end

state._clearPlayerTags = function(playerOrId)
    local userId = _tagUserId(playerOrId)
    if userId == nil then return end
    state.PlayerTags[userId] = nil
    state.PriorityTags[userId] = nil
    state.AutoTargetTags[userId] = nil
end

state._setPlayerTag = function(playerOrId, mode)
    local userId = _tagUserId(playerOrId)
    if userId == nil then return end
    mode = type(mode) == "string" and string.lower(mode) or nil
    if mode == "whitelist" then
        state._clearPlayerTags(userId)
        state.PlayerTags[userId] = "whitelist"
        return
    end
    if state.PlayerTags[userId] == "whitelist" and (mode == "priority" or mode == "autotarget" or mode == "auto target") then return end
    if mode == "priority" then
        state.PlayerTags[userId] = nil
        state.PriorityTags[userId] = true
        state._syncLegacyPlayerTag(userId)
        return
    end
    if mode == "autotarget" or mode == "auto target" then
        state.PlayerTags[userId] = nil
        state.AutoTargetTags[userId] = true
        state._syncLegacyPlayerTag(userId)
        return
    end
    state._clearPlayerTags(userId)
end

state._setPlayerPriority = function(playerOrId, enabled)
    local userId = _tagUserId(playerOrId)
    if userId == nil then return end
    if enabled and state.PlayerTags[userId] == "whitelist" then return end
    if enabled then
        state.PlayerTags[userId] = nil
        state.PriorityTags[userId] = true
    else
        state.PriorityTags[userId] = nil
        if state.PlayerTags[userId] == "priority" then state.PlayerTags[userId] = nil end
    end
    state._syncLegacyPlayerTag(userId)
end

state._setPlayerAutoTarget = function(playerOrId, enabled)
    local userId = _tagUserId(playerOrId)
    if userId == nil then return end
    if enabled and state.PlayerTags[userId] == "whitelist" then return end
    if enabled then
        state.PlayerTags[userId] = nil
        state.AutoTargetTags[userId] = true
    else
        state.AutoTargetTags[userId] = nil
        if state.PlayerTags[userId] == "autotarget" then state.PlayerTags[userId] = nil end
    end
    state._syncLegacyPlayerTag(userId)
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

local _vavilonTheme = {
    Main = Color3.fromRGB(5, 5, 7), Sidebar = Color3.fromRGB(5, 5, 7), Content = Color3.fromRGB(5, 5, 7),
    Panel = Color3.fromRGB(10, 11, 15), Accent = Color3.fromRGB(158, 176, 204), AccentLight = Color3.fromRGB(20, 24, 36),
    Select = Color3.fromRGB(22, 27, 38), Text = Color3.fromRGB(203, 213, 230),
    Stroke = Color3.fromRGB(31, 33, 43), Outline = Color3.fromRGB(31, 33, 43),
}
local themes = {
    Dark = _vavilonTheme,
    ["Dark Blue"] = _vavilonTheme,
    ["Dark Purple"] = _vavilonTheme,
    ["Dark Red"] = _vavilonTheme,
    ["Dark Green"] = _vavilonTheme,
    ["Dark Orange"] = _vavilonTheme,
    ["Dark Pink"] = _vavilonTheme,
    ["Dark Cyan"] = _vavilonTheme,
    Default = _vavilonTheme,
}
local _tabSelectColor = Color3.fromRGB(58, 70, 94)

local _UI_CLICK_SOUNDS = {
    ["Default"] = "rbxassetid://6895079853",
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
_clickSound.PlaybackSpeed = 0.85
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
local _lastClickSoundAt = -1
local function _playClick()
    local _nowClick = os.clock()
    if _nowClick - _lastClickSoundAt < 0.03 then return end
    _lastClickSoundAt = _nowClick
    pcall(function()
        if type(settings) == "table" and settings.UISound then
            if settings.UISound.Enabled == false then return end
            local preset = settings.UISound.Preset or "Default"
            local targetId = _UI_CLICK_SOUNDS[preset] or _UI_CLICK_SOUNDS["Default"]
            if _clickSound.SoundId ~= targetId then
                _clickSound.SoundId = targetId
            end
            _clickSound.Volume = settings.UISound.Volume or 0.35
            _clickSound.PlaybackSpeed = preset == "Default" and 0.85 or 1
        end
        local dur = (_clickSound.SoundId:sub(1, 10) == "rbxasset://") and 0.25 or 0.12
        _play(_clickSound, dur)
    end)
    if state._novaWindow and state._novaWindow.EmitReaperFlame then
        pcall(function() state._novaWindow:EmitReaperFlame() end)
    end
end

local _initialGameSeen = type(getgenv) == "function" and getgenv().VAVILON_GAME_SEEN
local _initialGameStorm = __ctnEnv.CTN_STORM_GET()
state._gameSelectOpen = _initialGameSeen ~= true and not (_initialGameStorm and os.clock() < (_initialGameStorm.t or 0))

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "VavilonHUD"
ScreenGui.DisplayOrder = 100
ScreenGui.ResetOnSpawn = false
ScreenGui.Parent = services.CoreGui
ScreenGui.Enabled = not state._gameSelectOpen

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
                        if hcState._isWhitelisted(_wplr) then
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
            local lead = pred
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
                    if _ahum and _ahum.Health > 0 and not hcState._isWhitelisted(_atPlr) and not isDowned(_achar) then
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
                local _stagPriority = hcState._isPriority(_lastTarget)
                local _stagAutoTarget = hcState._isAutoTarget(_lastTarget)
                if s.PriorityOnly or not (_stagPriority or _stagAutoTarget) then
                    local _priIn = false
                    for _, _pp in ipairs(players:GetPlayers()) do
                        if _pp ~= lp then
                            local _ptagPriority = hcState._isPriority(_pp)
                            local _ptagAutoTarget = hcState._isAutoTarget(_pp)
                            if _ptagPriority or _ptagAutoTarget then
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
                local c = _lastTarget and not hcState._isWhitelisted(_lastTarget) and _lastTarget.Character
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
                        local _ptagWhitelisted = hcState._isWhitelisted(plr)
                        local _ptagPriority = hcState._isPriority(plr)
                        local _ptagAutoTarget = hcState._isAutoTarget(plr)
                        if _ptagWhitelisted then return end
                        if s.PriorityOnly and not _ptagPriority and not _ptagAutoTarget then return end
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
                        if _ptagPriority or _ptagAutoTarget then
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
        pcall(function() if state._toast then state._toast("Hood Customs layer error", Color3.fromRGB(201, 74, 90)) end end)
    end
end

local function _defaultSettings()
    return {
    Silent = { Enabled = false, Mode = "Always", Active = false, Bind = "B", FOV = 1000, MaxDist = 500, Spread = 100, HorizontalSpread = 100, VerticalSpread = 100, HitChance = 100, Wall = false, Knock = false, Live = true, AimPart = "Head", ShowCircle = false, Prediction = 0, PredictionEnabled = true, PredictionX = 1, PredictionY = 1, PredictionZ = 1, AutoPrediction = false, PriorityOnly = false, FastLead = false, VoidTarget = false, Hookless = state._isCopy, AutoShoot = false },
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
    ESP = { Enabled = false, Bind = "P", Active = false, Box = false, Name = false, Health = false, Armor = false, Distance = false, Tracer = false, Look = false, Skeleton = false, HeadDot = false, RenderDist = 500, ForceFrames = false, DmgNumbers = true, DmgColor = Color3.fromRGB(201, 74, 90), Color = Color3.fromRGB(201, 74, 90), ModColor = Color3.fromRGB(201, 74, 90) },
    Speed = { Enabled = false, Value = 50, Active = false, Bind = "X" },
    Jump = { Enabled = false, Value = 100, Active = false, Bind = "Z" },
    Spider = { Enabled = false, Value = 55, Active = false, Bind = "Space" },
    Fly = { Enabled = false, Active = false, Speed = 60, Bind = "F" },
    Hitbox = { HeadSize = 5, Width = 5, Height = 5, Depth = 5, Transparency = 0.5, Color = Color3.fromRGB(255, 105, 180), Enabled = false, Targets = "" },
    Godmode = { Enabled = false, Ghost = false },
    AutoArmor = { Enabled = false },
    AutoTarget = { Enabled = false, Range = 1000, Retaliate = true, VoidHold = true, AutoReload = true, Gun = "" },
    SpamStomp = { Enabled = false },
    Shop = { Auto = {}, AmmoCount = 2 },
    Avatar = { Headless = false, Korblox = false, NoAccessories = false },
    AntiStomp = { Enabled = false },
    ModDetect = { Enabled = true, AutoLeave = false },
    Sticky = { Enabled = false },
    Misc = { InfJump = false, ClickTP = false,
 ClickTPBind = "T", NoClip = false, NoClipBind = "N", NoClipActive = false, ReturnDeath = false, KeybindsHUD = true, KeybindsHUDActive = true, KeybindsHUDTransparency = 0, KeybindsHUDScale = 0.85, KeybindsHUDLayout = "Row", TabsLayout = "Side", DamageFeed = true },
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
-- v539: copies - camlock must not lock downed bodies by default; the
-- universal knock check (works even when the copy renames the K.O flag)
-- is ON here. A loaded config can still change it deliberately.
if state._isCopy then
    settings.Camlock.Conditions.Knocked = true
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
        if not plr or not state._isWhitelisted(plr) then return dir end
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
    if not keyName then return Enum.KeyCode.C end
    if typeof(keyName) == "EnumItem" then return keyName end
    if type(keyName) ~= "string" then return Enum.KeyCode.C end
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

local function _camResolvePart(Character, partName)
    if not Character or not partName then return nil end
    local aliases = {
        UpperTorso = { "UpperTorso", "Torso", "HumanoidRootPart", "LowerTorso" },
        LowerTorso = { "LowerTorso", "Torso", "HumanoidRootPart", "UpperTorso" },
        LeftUpperArm = { "LeftUpperArm", "LeftArm" },
        RightUpperArm = { "RightUpperArm", "RightArm" },
        LeftUpperLeg = { "LeftUpperLeg", "LeftLeg" },
        RightUpperLeg = { "RightUpperLeg", "RightLeg" },
    }
    for _, name in ipairs(aliases[partName] or { partName }) do
        local part = Character:FindFirstChild(name)
        if part then return part end
    end
    return Character:FindFirstChild("HumanoidRootPart")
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
        local part = _camResolvePart(Character, settings.Camlock.HitPart)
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
    local currentCamera = workspace.CurrentCamera
    if not currentCamera then return nil end
    local fovRadius = tonumber(settings.Camlock.FOVRadius) or 0
    local maxDistance = tonumber(settings.Camlock.MaxDistance) or 250
    local Closest = nil
    local Distance = math.huge
    local pClosest = nil
    local pDistance = math.huge
    local MousePosition = _mouseViewportPosition()
    -- v575: my root was re-resolved twice per candidate; it is loop-invariant
    local _myChar = LocalPlayer.Character
    local _myRoot = _myChar and _myChar:FindFirstChild("HumanoidRootPart") or nil
    local allowAirborne = settings.Hitbox.Enabled and not settings.Camlock.Conditions.Knocked
    for _, plr in services._ipairs(services._players:GetPlayers()) do
        if plr ~= LocalPlayer and plr ~= excludePlayer and plr.Character and not state._isWhitelisted(plr) then
            local Character = plr.Character
            local HumanoidRootPart = Character:FindFirstChild("HumanoidRootPart")
            if HumanoidRootPart and aliveOnly then
                local hum = Character:FindFirstChildOfClass("Humanoid")
                if not hum or hum.Health <= 0 or _camIsKnocked(Character, allowAirborne) then HumanoidRootPart = nil end
            end
            if HumanoidRootPart then
                local Position, OnScreen = currentCamera:WorldToViewportPoint(HumanoidRootPart.Position)
                local skip = not OnScreen or not Position or Position.Z <= 0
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
                local screenDistance = 0
                if not skip then
                    screenDistance = (services._vector2New(Position.X, Position.Y) - MousePosition).Magnitude
                    if fovRadius > 0 and screenDistance > fovRadius then skip = true end
                end
                if not skip then
                    local score = screenDistance * 1000 + worldDistance
                    local useP = state._isPriority(plr)
                    if useP then
                        if score < pDistance then pClosest = plr pDistance = score end
                    elseif score < Distance then
                        Closest = plr Distance = score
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

local function _camTargetValid(target)
    return target and target.Parent and target.Character
        and target.Character:FindFirstChild("HumanoidRootPart") ~= nil
        and not state._isWhitelisted(target)
end

local function _camResetTarget()
    _Camlock.Active = false
    _Camlock.Target = nil
    _Camlock.AutoTarget = false
    if settings.Camlock then settings.Camlock.Active = false end
    state._camlockActive = false
end

_Camlock.PauseForSilent = function()
    if _camlockHasPriority() then return false end
    return _Camlock.SilentOn and _Camlock.SilentOn() == true
end

local _camUpdate = CTN_NO_VIRTUALIZE(function(deltaTime)
    local dt = math.clamp(tonumber(deltaTime) or (1 / 60), 0.001, 0.25)
    state._camlockActive = _Camlock.Active
    if not settings.Camlock.Enabled then
        _camResetTarget()
        return
    end
    local autoCamActive = false
    if settings.AutoTarget.Enabled then
        local autoCamTarget = state._atActivePlr or state._atCamPlr or state._hcAutoTarget
        if _camTargetValid(autoCamTarget) and (_Camlock.Active or settings.Camlock.Mode == "Always") then
            _Camlock.Target = autoCamTarget
            _Camlock.Active = true
            _Camlock.AutoTarget = true
            autoCamActive = true
        end
    end
    if not autoCamActive and _Camlock.AutoTarget then
        _camResetTarget()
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
    settings.Camlock.Active = _Camlock.Active
    state._camlockActive = _Camlock.Active
    if not _Camlock.Active then return end
    if not _camTargetValid(_Camlock.Target) then _camResetTarget() return end
    local Character = _Camlock.Target.Character
    do
        local tHum = Character:FindFirstChildOfClass("Humanoid")
        local tDead = (not tHum) or tHum.Health <= 0
        local tKnocked = _camIsKnocked(Character)
        if tDead or (tKnocked and settings.Camlock.Conditions.Knocked) then
            local nextTarget = _camGetBestTarget(_Camlock.Target, true)
            if nextTarget and nextTarget.Character and nextTarget.Character:FindFirstChild("HumanoidRootPart") then
                _Camlock.Target = nextTarget
                Character = nextTarget.Character
            else
                _camResetTarget()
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
            if not HitPosition or not HitPart then _camResetTarget() return end
        else
            _camResetTarget()
            return
        end
    end
    local Smoothness = math.clamp(tonumber(settings.Camlock.Smooth) or 0, 0, 1)
    local currentCamera = workspace.CurrentCamera
    if not currentCamera then return end
    local goalCFrame = currentCamera.CFrame
    if (HitPosition - currentCamera.CFrame.Position).Magnitude > 0.001 then
        goalCFrame = CFrame.lookAt(currentCamera.CFrame.Position, HitPosition)
    end
    if Smoothness <= 0 then
        currentCamera.CFrame = goalCFrame
        return
    end
    local alpha
    if settings.Camlock.PullStrengthEnabled then
        local Smoothing = 1 - Smoothness
        local RootPart = Character:FindFirstChild("HumanoidRootPart")
        if RootPart then
            local velocity = RootPart.Velocity or RootPart.AssemblyLinearVelocity
            if velocity and velocity.Magnitude > 15 then
                Smoothing = tonumber(settings.Camlock.PullStrengthMove) or Smoothing
            else
                Smoothing = tonumber(settings.Camlock.PullStrengthBase) or Smoothing
            end
        end
        Smoothing = math.clamp(Smoothing, 0, 1)
        local ec = state._camEase
        if not ec then ec = { s = {}, d = {} } state._camEase = ec end
        local esName = settings.Camlock.EasingStyle or "Quad"
        local edName = settings.Camlock.EasingDirection or "Out"
        local es = ec.s[esName]
        if not es then
            local okEs, resolvedEs = pcall(function() return Enum.EasingStyle[esName] end)
            es = (okEs and resolvedEs) or Enum.EasingStyle.Quad
            ec.s[esName] = es
        end
        local ed = ec.d[edName]
        if not ed then
            local okEd, resolvedEd = pcall(function() return Enum.EasingDirection[edName] end)
            ed = (okEd and resolvedEd) or Enum.EasingDirection.Out
            ec.d[edName] = ed
        end
        alpha = math.clamp(services.TweenService:GetValue(Smoothing, es, ed), 0.05, 1)
    else
        local t = Smoothness
        alpha = 1 - math.pow(0.02 + t * 0.96, dt * 60)
    end
    alpha = math.clamp(alpha, 0.0001, 1)
    currentCamera.CFrame = currentCamera.CFrame:Lerp(goalCFrame, alpha)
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
    if not settings.Camlock.Enabled then _camResetTarget() return end
    if _Camlock.Active and _camTargetValid(_Camlock.Target) then
        settings.Camlock.Active = true
        state._camlockActive = true
        _Camlock.bind()
        return
    end
    local target = _camGetBestTarget()
    if settings.AutoTarget.Enabled then
        local autoTarget = state._atActivePlr or state._atCamPlr or state._hcAutoTarget
        if _camTargetValid(autoTarget) then target = autoTarget end
    end
    if not _camTargetValid(target) then _camResetTarget() return end
    _Camlock.Target = target
    _Camlock.Active = true
    _Camlock.AutoTarget = false
    settings.Camlock.Active = true
    state._camlockActive = true
    _Camlock.bind()
end

local function _camDisable()
    _camResetTarget()
end

local function _camSetMode(mode)
    if mode ~= "Toggle" and mode ~= "Hold" and mode ~= "Always" then return end
    settings.Camlock.Mode = mode
    if mode == "Always" and settings.Camlock.Enabled then
        settings.Camlock.Active = true
        pcall(_camEnable)
    else
        _camDisable()
    end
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
            and not state._isWhitelisted(_strafeTarget) then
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
        if _lp and _lp.Parent and not state._isWhitelisted(_lp) then
            if not priOnly or state._isPriority(_lp) then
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
        local allowed = v ~= LocalPlayer and v.Character and not state._isWhitelisted(v)
        if priOnly then allowed = allowed and state._isPriority(v) end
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
        if v ~= LocalPlayer and not state._isWhitelisted(v) and v.Character then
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
    if not settings.Silent.AutoPrediction then return settings.Silent.Prediction end
    local ok, ping = services._pcall(function()
        return services.Stats.Network.ServerStatsItem["Data Ping"]:GetValue()
    end)
    if not ok or type(ping) ~= "number" then return settings.Silent.Prediction end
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
    local automatic = state._atAimOn
        or ((settings.Strafe.Enabled or settings.AutoTarget.Enabled) and _strafeTarget ~= nil)
    local _cacheValid = state._aimCacheAutomatic == automatic
        and state._aimCacheWall == settings.Silent.Wall
        and (now - _aimCacheTime) < 0.025 and (not _aimPartCache or _aimPartCache.Parent)
        and state._aimCacheMouse and (_mouseNow - state._aimCacheMouse).Magnitude < 1
    if _cacheValid and _aimPartCache and state._aimCachePos then
        local _okMove, _move = pcall(function() return (_aimPartCache.Position - state._aimCachePos).Magnitude end)
        if not _okMove or _move >= 1 then _cacheValid = false end
    end
    if _cacheValid then
        if not _aimPartCache or not settings.Silent.Wall or _silentWallClear(_aimPartCache) then
            return _aimCache, _aimPartCache
        end
        _cacheValid = false
    end
    local pos, tgtPart = nil, nil
    services._pcall(function()
        local target
        if automatic then
            target = _getTarget()
        else
            local best, bestPlr = nil, nil
            local bestDist = math.huge
            local fov = tonumber(settings.Silent.FOV) or 1000
            local maxDist = tonumber(settings.Silent.MaxDist) or 500
            if maxDist <= 0 then maxDist = 500 end
            local myChar = LocalPlayer.Character
            local myRoot = myChar and myChar:FindFirstChild("HumanoidRootPart")
            local origin = myRoot and myRoot.Position or camera.CFrame.Position
            for _, player in services._ipairs(services._players:GetPlayers()) do
                local character = player.Character
                if player ~= LocalPlayer and character and not state._isWhitelisted(player)
                    and (not settings.Silent.PriorityOnly or state._isPriority(player)) then
                    local humanoid = character:FindFirstChildOfClass("Humanoid")
                    if humanoid and (not settings.Silent.Live or (humanoid.Health > 0 and not _checkKnock(character))) then
                        local part = _aimPartOf(character)
                        if part and part.Parent and (part.Position - origin).Magnitude <= maxDist then
                            local screen, onScreen = camera:WorldToViewportPoint(part.Position)
                            if screen and onScreen and screen.Z > 0 then
                                local dist = (Vector2.new(screen.X, screen.Y) - _mouseNow).Magnitude
                                if dist <= fov and dist < bestDist then
                                    if not settings.Silent.Wall or _silentWallClear(part) then
                                        bestDist = dist
                                        best = part
                                        bestPlr = player
                                    end
                                end
                            end
                        end
                    end
                end
            end
            target = best
            state._lastSilentPlr = bestPlr
        end
        if automatic and target and settings.Silent.Wall and not _silentWallClear(target) then
            target = nil
        end
        if not target or not target.Parent then return end
        tgtPart = target
        local pred = tonumber(_silentPrediction()) or 0
        local tchar = target.Parent
        local troot = (tchar and tchar:FindFirstChild("HumanoidRootPart")) or target
        local humanoid = tchar and tchar:FindFirstChildOfClass("Humanoid")
        local humState = humanoid and humanoid:GetState()
        local airborne = humanoid and (
            humanoid.PlatformStand
            or humState == Enum.HumanoidStateType.Jumping
            or humState == Enum.HumanoidStateType.Freefall
            or humState == Enum.HumanoidStateType.FallingDown
            or humState == Enum.HumanoidStateType.Physics
        )
        local airPart = airborne and tchar and tchar:FindFirstChild("AirPart") or nil
        local trackPart = airPart and airPart:IsA("BasePart") and airPart or troot
        if trackPart ~= _trackRoot then _silentTrackReset(trackPart) end
        _silentTrack()
        local vel = _trackVel
        local currentVel = trackPart.Velocity or trackPart.AssemblyLinearVelocity
        if currentVel then vel = currentVel end
        if vel.X ~= vel.X or vel.Y ~= vel.Y or vel.Z ~= vel.Z then vel = services._vector3New() end
        if vel.Magnitude > 600 then vel = vel.Unit * 600 end
        local basePos = target.Position
        if settings.Resolver.Enabled then
            _silentTrack()
            local rootDelta, resolveOk = state._resolveRootDelta(troot)
            if resolveOk and rootDelta then basePos = basePos + rootDelta end
        end
        if vel.Magnitude > 24 then
            services._pcall(function()
                local bpl = services._players:GetPlayerFromCharacter(target.Parent)
                if bpl then
                    local btp = services._mathClamp(bpl:GetNetworkPing(), 0, 0.35)
                    local pingVel = airborne and vel or services._vector3New(vel.X, 0, vel.Z)
                    basePos = basePos - pingVel * btp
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
    state._aimCacheAutomatic = automatic
    state._aimCacheWall = settings.Silent.Wall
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

state._silentGunWallClear = function(origin, part, targetPosition)
    if not settings.Silent.Wall then return true, nil end
    if typeof(origin) ~= "Vector3" or not part or not part.Parent then return false, nil end
    local player = _charPlayer(part)
    if not player or not player.Character then return false, nil end
    local destination = targetPosition or part.Position
    if typeof(destination) ~= "Vector3" then return false, nil end
    local offset = destination - origin
    local distance = offset.Magnitude
    if distance <= 0.001 or distance ~= distance then return false, nil end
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
    local ok, hit = pcall(function() return workspace:Raycast(origin, offset, params) end)
    if not ok then return false, nil end
    return hit == nil, hit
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
        local silentPart, silentAllowed, silentAimPos, silentLimit
        local silentActive = _silentOn() and typeof(_origin) == "Vector3"
        local automatic = state._atAimOn
            or ((settings.Strafe.Enabled or settings.AutoTarget.Enabled) and _strafeTarget ~= nil)
        local silentBlocked = false
        if silentActive then
            local okAim, sdir, sdist = pcall(function()
                local aimPos, aimPart = _silentAimPos()
                silentPart = aimPart
                silentAimPos = aimPos
                if not aimPart or not aimPart.Parent or not aimPart:IsA("BasePart") or typeof(aimPos) ~= "Vector3" then return nil end
                local player = _charPlayer(aimPart)
                if not player or player == LocalPlayer or state._isWhitelisted(player) then return nil end
                local character = player.Character
                local humanoid = character and character:FindFirstChildOfClass("Humanoid")
                if not humanoid then return nil end
                if settings.Silent.Live and (humanoid.Health <= 0 or _checkKnock(character)) then return nil end
                local tool = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Tool")
                if tool and not automatic and not state._isGunTool(tool) then return nil end
                local ammo = tool and state._gunAmmoOf and state._gunAmmoOf(tool)
                if type(ammo) == "number" and ammo <= 0 then return nil end
                local targetDistance = (aimPart.Position - _origin).Magnitude
                local limit = tonumber(settings.Silent.MaxDist) or 500
                if limit <= 0 then limit = 500 end
                if type(_maxDist) == "number" and _maxDist > 0 then limit = math.min(limit, _maxDist) end
                if tool and state._triggerToolRange then
                    local toolRange = state._triggerToolRange(tool)
                    if toolRange > 0 then limit = math.min(limit, toolRange) end
                end
                silentLimit = limit
                if targetDistance <= 0.0001 or targetDistance ~= targetDistance or targetDistance > limit + 0.5 then return nil end
                if not automatic then
                    local screen, onScreen = camera:WorldToViewportPoint(aimPart.Position)
                    local fov = tonumber(settings.Silent.FOV) or 1000
                    if not screen or not onScreen or screen.Z <= 0 or fov <= 0 then return nil end
                    local mouse = _mouseViewportPosition()
                    if (Vector2.new(screen.X, screen.Y) - mouse).Magnitude > fov then return nil end
                end
                local predictedOffset = aimPos - _origin
                local predictedDistance = predictedOffset.Magnitude
                if predictedDistance ~= predictedDistance then return nil end
                if predictedDistance > limit then
                    if predictedDistance <= 0.0001 then return nil end
                    aimPos = _origin + predictedOffset.Unit * limit
                    silentAimPos = aimPos
                end
                local wallClear, wallHit = state._silentGunWallClear(_origin, aimPart, aimPos)
                if not wallClear then
                    local hitPlayer = wallHit and _charPlayer(wallHit.Instance) or nil
                    if wallHit and wallHit.Position and not hitPlayer then
                        local wallOffset = wallHit.Position - _origin
                        local wallDistance = wallOffset.Magnitude
                        if wallDistance > 0.001 and wallDistance == wallDistance then
                            return wallOffset.Unit, wallDistance
                        end
                    end
                    silentBlocked = true
                    return nil
                end
                silentAllowed = true
                return _aimDirection(_origin, aimPos, limit)
            end)
            if okAim and typeof(sdir) == "Vector3" and typeof(sdist) == "number"
                and sdir.X == sdir.X and sdir.Y == sdir.Y and sdir.Z == sdir.Z
                and sdist == sdist and sdist > 0 then return sdir, sdist end
            if settings.Hitbox.Enabled and silentAllowed and silentPart and silentPart.Parent and typeof(silentAimPos) == "Vector3" then
                local okFallback, fallbackDir, fallbackDist = pcall(_aimDirection, _origin, silentAimPos, silentLimit or _maxDist)
                if okFallback and typeof(fallbackDir) == "Vector3" and typeof(fallbackDist) == "number"
                    and fallbackDir.X == fallbackDir.X and fallbackDir.Y == fallbackDir.Y and fallbackDir.Z == fallbackDir.Z
                    and fallbackDist == fallbackDist and fallbackDist > 0 then
                    return fallbackDir, fallbackDist
                end
            end
        end
        if silentBlocked then
            return Vector3.new(0, 1, 0), 0.001
        end
        local _results = state._vavilonGunPack(_old(origin, maxDist, ...))
        local fdir, fdist = _results[1], _results[2]
        if settings.Hitbox.Enabled and typeof(_origin) == "Vector3"
            and typeof(fdir) == "Vector3" and typeof(fdist) == "number" then
            local aimPos = _origin + fdir * fdist
            local fallbackPart = silentAllowed and silentPart or nil
            local clamped = silentAimPos and aimPos or __ctnEnv.HB_CLAMP(aimPos, fallbackPart, _origin)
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
            if _mth == "FireServer" and args[1] == "Shoot" and _silentOn() and settings.Silent.Wall then
                local wallOrigin = camera and camera.CFrame.Position
                local wallPos, wallPart = _silentAimPos()
                if wallPart and (typeof(wallPos) ~= "Vector3"
                    or not state._silentGunWallClear(wallOrigin, wallPart, wallPos)) then
                    return
                end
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
                    if npos and npart and (not settings.Silent.Wall or state._silentGunWallClear(camera and camera.CFrame.Position, npart, npos)) then args[2] = npos end
                elseif state.GameProfile == "HoodCustoms" and args[1] == "GetMousePos" then
                    -- v305: Hood Customs path - its client reports the aim point
                    -- through a separate GetMousePos packet; Da Hood never sends
                    -- this command, so the Da Hood branch above is untouched
                    local npos, npart = _silentAimPos()
                    if npos and npart and (not settings.Silent.Wall or state._silentGunWallClear(camera and camera.CFrame.Position, npart, npos)) then args[2] = npos end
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
                    if part and part.Parent and typeof(pos) == "Vector3" then
                        local origin = camera and camera.CFrame.Position
                        if not settings.Silent.Wall or state._silentGunWallClear(origin, part, pos) then
                            if k == "Target" then return part end
                            if pos.X == pos.X and pos.Y == pos.Y and pos.Z == pos.Z then return CFrame.new(pos) end
                        end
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

state._spreadScaleVector = function(v)
    local tv = typeof(v)
    local horizontal = math.clamp(tonumber(settings.Silent.HorizontalSpread) or tonumber(settings.Silent.Spread) or 100, 0, 100) / 100
    local vertical = math.clamp(tonumber(settings.Silent.VerticalSpread) or tonumber(settings.Silent.Spread) or 100, 0, 100) / 100
    if tv == "Vector3" then
        return Vector3.new(v.X * horizontal, v.Y * vertical, v.Z * ((horizontal + vertical) / 2))
    elseif tv == "number" then
        return v * ((horizontal + vertical) / 2)
    end
    return v
end

if _spreadLib and type(_spreadLib.roll) == "function" then
    _originalRoll = _spreadLib.roll
    local function _scaleVec(v)
        return state._spreadScaleVector(v)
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
                    return state._spreadScaleVector(v)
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
                            return state._spreadScaleVector(v)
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

local _showPageFn = nil
local _keybindCapture = false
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
    if name == "XButton1" or name == "MB4" or name == "MouseButton4" then return "XButton1" end
    if name == "XButton2" or name == "MB5" or name == "MouseButton5" then return "XButton2" end
    local mouseNumber = name:match("^MouseButton([1-3])$") or name:match("^MB([1-3])$")
    if mouseNumber then return "MouseButton" .. tonumber(mouseNumber) end
    return name
end

local function _inputMatchesBind(input, bind)
    if not input or bind == nil then return false end
    local inputName = _mouseBtnNameOf(input.UserInputType) or (input.KeyCode and input.KeyCode.Name)
    if typeof(bind) == "EnumItem" then
        return _canonicalBindName(inputName) == _canonicalBindName(bind.Name)
    end
    if type(bind) == "table" then
        if bind.kind == "Key" then
            if type(bind.code) == "string" then
                return _canonicalBindName(inputName) == _canonicalBindName(bind.code)
            end
            return input.KeyCode == bind.code
        end
        if bind.kind == "Mouse" then
            if type(bind.code) == "string" then
                return _canonicalBindName(inputName) == _canonicalBindName(bind.code)
            end
            return input.UserInputType == bind.code
        end
        if bind.kind == "VK" or bind.kind == "Wheel" then
            local label = bind.label
            if not label and bind.kind == "VK" and bind.code == 0x05 then label = "MB4" end
            if not label and bind.kind == "VK" and bind.code == 0x06 then label = "MB5" end
            if not label then return false end
            return _canonicalBindName(inputName) == _canonicalBindName(label)
        end
        return false
    end
    return _canonicalBindName(inputName) == _canonicalBindName(bind)
end
state._toast = function(text, accent)
    if state._gameSelectOpen then return end
    state._toastSeq = (state._toastSeq or 0) + 1
    state._toastLog = state._toastLog or {}
    table.insert(state._toastLog, { t = os.clock(), text = tostring(text) })
    if #state._toastLog > 40 then table.remove(state._toastLog, 1) end
    if state._novaWindow then
        pcall(function() state._novaWindow:Toast(tostring(text), accent or themes[state.Current].Accent) end)
    end
end
state._modSeen = state._modSeen or {}
state._modActive = state._modActive or {}
state._modRoles = state._modRoles or {}
state._modTestUntil = state._modTestUntil or 0
local MOD_KEYWORDS = { "mod", "admin", "staff", "owner", "dev", "creator", "helper", "trial", "support" }
local ROBLOX_ADMIN_GROUP_ID = 1200769
local function moderatorReason(plr)
    local groupId
    local creatorOk, rankOk, roleOk, memberOk = true, true, true, true
    local okCreator, creatorType = pcall(function() return game.CreatorType end)
    if not okCreator then
        creatorOk = false
    elseif creatorType == Enum.CreatorType.Group then
        local okId, id = pcall(function() return game.CreatorId end)
        if okId and type(id) == "number" then
            groupId = id
        else
            creatorOk = false
        end
    end
    if groupId then
        local okRank, rank = pcall(function() return plr:GetRankInGroup(groupId) end)
        if not okRank then
            rankOk = false
        elseif type(rank) == "number" and rank > 1 then
            return "game group rank " .. tostring(rank), true
        end
        local okRole, role = pcall(function() return plr:GetRoleInGroup(groupId) end)
        if not okRole then
            roleOk = false
        elseif type(role) == "string" and role ~= "" and role ~= "Guest" then
            local lowerRole = string.lower(role)
            for _, keyword in ipairs(MOD_KEYWORDS) do
                if string.find(lowerRole, keyword, 1, true) then return role, true end
            end
        end
    end
    local okMember, member = pcall(function() return plr:IsInGroup(ROBLOX_ADMIN_GROUP_ID) end)
    if not okMember then
        memberOk = false
    elseif member then
        return "Roblox admin group", true
    end
    return nil, creatorOk and rankOk and roleOk and memberOk
end
state._modAlarmActive = function()
    if os.clock() < (state._modTestUntil or 0) then return true end
    for _, active in pairs(state._modActive) do
        if active then return true end
    end
    return false
end
local function refreshModeratorEyes()
    if state._novaWindow and state._novaWindow.SetReaperAlarm then
        pcall(function() state._novaWindow:SetReaperAlarm(state._modAlarmActive()) end)
    end
end
local function announceModerator(plr, reason)
    state._modSeen[plr.UserId] = true
    local text = "MOD DETECTED: " .. plr.Name .. " [" .. reason .. "]"
    VAVILON_LOG("[Vavilon] " .. text)
    pcall(function() state._toast(text, Color3.fromRGB(201, 74, 90)) end)
    if settings.ModDetect.AutoLeave then
        pcall(function() LocalPlayer:Kick("Vavilon: moderator detected - " .. plr.Name) end)
    end
end
local function clearModeratorPlayer(userId)
    state._modActive[userId] = nil
    state._modRoles[userId] = nil
end
local function checkModeratorPlayer(plr)
    if not plr or plr == LocalPlayer or plr.Parent ~= services.Players then return end
    local userId = plr.UserId
    if not settings.ModDetect.Enabled then
        if state._modActive[userId] then
            clearModeratorPlayer(userId)
            refreshModeratorEyes()
        end
        return
    end
    local reason, scanOk = moderatorReason(plr)
    if reason then
        local wasActive = state._modActive[userId] == true
        local previousRole = state._modRoles[userId]
        state._modActive[userId] = true
        state._modRoles[userId] = reason
        if not wasActive or previousRole ~= reason then announceModerator(plr, reason) end
        refreshModeratorEyes()
    elseif scanOk and state._modActive[userId] then
        clearModeratorPlayer(userId)
        refreshModeratorEyes()
    end
end
local function scanModerators()
    if not settings.ModDetect.Enabled then
        for userId in pairs(state._modActive) do clearModeratorPlayer(userId) end
        refreshModeratorEyes()
        return
    end
    local present = {}
    for _, plr in ipairs(services.Players:GetPlayers()) do
        present[plr.UserId] = true
        task.spawn(function()
            local ok, err = pcall(checkModeratorPlayer, plr)
            if not ok then VAVILON_LOG("[Vavilon] mod scan skipped " .. plr.Name .. ": " .. tostring(err)) end
            refreshModeratorEyes()
        end)
    end
    for userId in pairs(state._modActive) do
        if not present[userId] then clearModeratorPlayer(userId) end
    end
    refreshModeratorEyes()
end
table.insert(state.Connections, services.Players.PlayerAdded:Connect(function(plr)
    task.spawn(function()
        task.wait(1)
        local ok, err = pcall(checkModeratorPlayer, plr)
        if not ok then VAVILON_LOG("[Vavilon] mod check skipped " .. plr.Name .. ": " .. tostring(err)) end
        refreshModeratorEyes()
    end)
end))
table.insert(state.Connections, services.Players.PlayerRemoving:Connect(function(plr)
    if not plr then return end
    clearModeratorPlayer(plr.UserId)
    refreshModeratorEyes()
end))
state._testModAlert = function()
    state._modTestUntil = os.clock() + 4
    local text = "MOD DETECTED: Test Player [Test Role]"
    VAVILON_LOG("[Vavilon] " .. text)
    pcall(function() state._toast(text, Color3.fromRGB(201, 74, 90)) end)
    refreshModeratorEyes()
    task.delay(4, function()
        if os.clock() >= (state._modTestUntil or 0) then refreshModeratorEyes() end
    end)
end
task.spawn(function()
    while not state._killed do
        local ok, err = pcall(scanModerators)
        if not ok then VAVILON_LOG("[Vavilon] mod scan error: " .. tostring(err)) end
        task.wait(2)
    end
end)
state._dmgFeedRows = {}
state._dmgFeedAdd = function(text)
    table.insert(state._dmgFeedRows, 1, { text = tostring(text), at = os.clock() })
    if #state._dmgFeedRows > 6 then table.remove(state._dmgFeedRows) end
    if state._toast then
        local plain = tostring(text):gsub("<[^>]+>", "")
        state._toast(plain, Color3.fromRGB(201, 74, 90))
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

local function _novaRequestRefresh()
    if state._novaRequestRefresh then state._novaRequestRefresh() end
end
local function _novaPreviewChanged()
    if state._novaLivePreviewRefresh then pcall(state._novaLivePreviewRefresh) end
end

local function _makeNovaTheme(t, accent)
    local panel = Color3.fromRGB(10, 11, 15)
    local hover = Color3.fromRGB(20, 24, 36)
    return {
        cBg = Color3.fromRGB(5, 5, 7),
        cSidebar = Color3.fromRGB(5, 5, 7),
        cCard = panel,
        cFrame = Color3.fromRGB(31, 33, 43),
        cBorder = Color3.fromRGB(31, 33, 43),
        cText = Color3.fromRGB(203, 213, 230),
        cDim = Color3.fromRGB(110, 120, 140),
        cTrack = Color3.fromRGB(31, 33, 43),
        Accent = accent or Color3.fromRGB(158, 176, 204),
        popup = panel,
        frameHover = hover,
        frameActive = Color3.fromRGB(22, 27, 38),
        buttonHover = hover,
        scrollHover = hover,
        toast = panel,
    }
end

local _applyTheme, _applySky, _customSky, _fovCircle, _camCircle, _triggerCircle, _updateFovCircle, _skyStash, _applyBackground, _vis
local _saveConfig, _loadConfig, _configFile, _getConfigPath, _listSavedConfigs, _deleteConfig, _resetToDefaults

local function _makeFrameCircle(styleName)
    local root = Instance.new("Frame")
    root.AnchorPoint = Vector2.new(0.5, 0.5)
    root.BackgroundTransparency = 1
    root.BorderSizePixel = 0
    root.ZIndex = 50
    root.Size = UDim2.fromOffset(0, 0)
    root.Parent = ScreenGui

    local ICE = Color3.fromRGB(158, 176, 204)
    local GLINT = Color3.fromRGB(214, 228, 255)
    local CYAN = Color3.fromRGB(92, 225, 230)
    local VOID = Color3.fromRGB(5, 5, 7)
    local TAU = math.pi * 2
    local items, rings = {}, {}

    local function new(class, parent, props)
        local object = Instance.new(class)
        for key, value in pairs(props or {}) do object[key] = value end
        object.Parent = parent
        return object
    end

    local function block(width, height, color, alpha, z, tinted)
        local frame = new("Frame", root, {
            AnchorPoint = Vector2.new(0.5, 0.5), BorderSizePixel = 0,
            BackgroundColor3 = color, Size = UDim2.fromOffset(width, height), ZIndex = z or 3,
        })
        table.insert(items, {
            o = frame, prop = "BackgroundTransparency", colorProp = "BackgroundColor3",
            alpha = alpha, tinted = color ~= VOID, baseColor = color,
        })
        return frame
    end

    local function ring(color, alpha, thickness, z, sheen, tinted)
        local frame = new("Frame", root, {
            AnchorPoint = Vector2.new(0.5, 0.5), BackgroundTransparency = 1, ZIndex = z,
        })
        new("UICorner", frame, { CornerRadius = UDim.new(1, 0) })
        local stroke = new("UIStroke", frame, { Color = color, Thickness = thickness })
        table.insert(items, {
            o = stroke, prop = "Transparency", colorProp = "Color",
            alpha = alpha, tinted = color ~= VOID, baseColor = color,
        })
        local gradient
        if sheen then
            gradient = new("UIGradient", stroke, {
                Transparency = NumberSequence.new({
                    NumberSequenceKeypoint.new(0, 0),
                    NumberSequenceKeypoint.new(0.5, 0.75),
                    NumberSequenceKeypoint.new(1, 0),
                }),
            })
        end
        local api = { stroke = stroke, gradient = gradient, baseThickness = thickness }
        function api.setRadius(radius)
            local size = math.max(radius * 2, 0)
            frame.Size = UDim2.fromOffset(size, size)
        end
        table.insert(rings, api)
        return api
    end

    local function orbit(frame, angle, radius, turn)
        frame.Position = UDim2.fromOffset(math.cos(angle) * radius, math.sin(angle) * radius)
        frame.Rotation = math.deg(angle) + 90 + (turn or 0)
    end

    local function many(count, make)
        local result = {}
        for index = 1, count do result[index] = make(index) end
        return result
    end

    local layout, animate
    if styleName == "Camlock" then
        local shadow = ring(VOID, 0.65, 4, 1, false, false)
        local thin = ring(CYAN, 0.25, 1, 2, false, true)
        local dashes = many(24, function() return block(10, 2, CYAN, 0.95, 3, true) end)
        local dots = many(36, function() return block(2, 2, GLINT, 0.6, 3, false) end)
        local brackets = many(4, function()
            return {
                block(16, 3, GLINT, 1, 5, true),
                block(3, 8, GLINT, 1, 5, true),
                block(3, 8, GLINT, 1, 5, true),
            }
        end)
        layout = function(radius)
            shadow.setRadius(radius)
            thin.setRadius(radius)
            local length = math.clamp(TAU * radius / 24 * 0.55, 3, 18)
            for _, dash in ipairs(dashes) do dash.Size = UDim2.fromOffset(length, 2) end
        end
        animate = function(time, radius, active)
            for index, dash in ipairs(dashes) do
                orbit(dash, index / #dashes * TAU + time * 0.45, radius)
            end
            for index, dot in ipairs(dots) do
                dot.Visible = radius > 34
                orbit(dot, index / #dots * TAU - time * 0.3, radius - 7)
            end
            local reach = radius + (active and 4 or 8 + math.sin(time * 3) * 2)
            local spread = math.min(9 / math.max(radius, 1), 0.5)
            for index, bracket in ipairs(brackets) do
                local angle = (index - 0.5) / 4 * TAU
                orbit(bracket[1], angle, reach)
                orbit(bracket[2], angle - spread, reach - 3)
                orbit(bracket[3], angle + spread, reach - 3)
            end
        end
    elseif styleName == "Trigger" then
        local shadow = ring(VOID, 0.6, 3, 1, false, false)
        local outer = ring(ICE, 0.7, 1, 2, false, true)
        local pulse = ring(CYAN, 0.45, 1, 2, false, false)
        local ticks = many(4, function()
            return {
                block(4, 10, VOID, 0.9, 3, false),
                block(2, 8, GLINT, 1, 4, true),
            }
        end)
        local gems = many(4, function() return block(4, 4, CYAN, 1, 5, true) end)
        local core = block(2, 2, GLINT, 1, 6, false)
        layout = function(radius)
            shadow.setRadius(radius)
            outer.setRadius(radius)
            pulse.setRadius(radius)
            core.Position = UDim2.fromOffset(0, 0)
        end
        animate = function(time, radius, active)
            local phase = (time * (active and 2.4 or 0.9)) % 1
            pulse.setRadius(radius * (0.35 + phase * 0.65))
            for index, tick in ipairs(ticks) do
                local angle = index / 4 * TAU
                orbit(tick[1], angle, radius)
                orbit(tick[2], angle, radius)
            end
            for index, gem in ipairs(gems) do
                orbit(gem, (index - 0.5) / 4 * TAU + time * 0.8, radius, 45)
            end
        end
    else
        local shadow = ring(VOID, 0.6, 4, 1, false, false)
        local outer = ring(GLINT, 1, 1.5, 2, true, true)
        local inner = ring(ICE, 0.35, 1, 2, false, false)
        local runes = many(32, function(index)
            return block(1.5, index % 4 == 0 and 7 or 3, ICE, index % 4 == 0 and 0.8 or 0.45, 3, index % 4 == 0)
        end)
        local spikes = many(4, function()
            return {
                block(9, 9, VOID, 0.9, 4, false),
                block(6, 6, GLINT, 1, 5, true),
                block(2, 2, CYAN, 1, 6, false),
                block(2, 10, ICE, 0.9, 3, true),
            }
        end)
        layout = function(radius)
            shadow.setRadius(radius)
            outer.setRadius(radius)
            inner.setRadius(math.max(radius - 7, 2))
        end
        animate = function(time, radius)
            if outer.gradient then outer.gradient.Rotation = (time * 70) % 360 end
            for index, rune in ipairs(runes) do
                rune.Visible = radius > 30
                orbit(rune, index / #runes * TAU - time * 0.12, radius - 3.5, 0)
            end
            for index, spike in ipairs(spikes) do
                local angle = index / 4 * TAU + time * 0.25
                for part = 1, 3 do orbit(spike[part], angle, radius, 45) end
                orbit(spike[4], angle, radius + 9, 0)
            end
        end
    end

    local self = {
        _radius = styleName == "Trigger" and 36 or 120, _opacity = 1, _speed = 1, _thickness = 1.5,
        _active = false, _dirty = true, _removed = false, _animate = animate, _time = 0, _lastClock = nil,
    }
    local function repaint()
        local strength = self._opacity * (self._active and 1 or 0.72)
        for _, item in ipairs(items) do
            item.o[item.prop] = 1 - item.alpha * strength
            item.o[item.colorProp] = item.tinted and self._color or item.baseColor
        end
    end
    function self:Update()
        if self._removed or not root.Visible then return end
        if self._dirty then
            self._dirty = false
            layout(self._radius)
            repaint()
        end
        local now = os.clock()
        local dt = self._lastClock and math.min(now - self._lastClock, 0.05) or 0
        rawset(self, "_lastClock", now)
        self._time = self._time + dt * self._speed * (self._active and 2.2 or 1)
        self._animate(self._time, self._radius, self._active)
    end
    function self:Remove()
        self._removed = true
        root:Destroy()
    end
    return setmetatable(self, {
        __index = function(_, key)
            if key == "Visible" then return root.Visible end
            if key == "Radius" then return self._radius end
            if key == "Color" then return self._color end
            if key == "Active" then return self._active end
            if key == "Opacity" then return self._opacity end
            if key == "Speed" then return self._speed end
            if key == "Thickness" then return self._thickness end
            if key == "Position" then return root.Position end
            return nil
        end,
        __newindex = function(_, key, value)
            if key == "Visible" then
                root.Visible = value
                self._dirty = true
            elseif key == "Radius" then
                self._radius = math.max(0, tonumber(value) or 0)
                self._dirty = true
            elseif key == "Color" then
                rawset(self, "_color", value)
                self._dirty = true
            elseif key == "Position" then
                root.Position = UDim2.fromOffset(value.X, value.Y)
            elseif key == "Active" then
                self._active = value == true
                self._dirty = true
            elseif key == "Opacity" then
                self._opacity = math.clamp(tonumber(value) or 1, 0, 1)
                self._dirty = true
            elseif key == "Speed" then
                self._speed = tonumber(value) or 1
            elseif key == "Thickness" then
                self._thickness = tonumber(value) or 1.5
                for _, api in ipairs(rings) do
                    api.stroke.Thickness = api.baseThickness * (self._thickness / 1.5)
                end
            end
        end,
    })
end


local _camCircleColor = Color3.fromRGB(158, 176, 204)
local _triggerCircleColor = Color3.fromRGB(107, 163, 139)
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
            if not _fovCircle then _fovCircle = _makeFrameCircle("Silent") _fcR = nil _fcC = nil end
            if not _fovCircle.Visible then _fovCircle.Visible = true end
            local r = math.max(0, settings.Silent.FOV or 0)
            if _fcR ~= r then _fcR = r _fovCircle.Radius = r end
            local col = settings.ESP.Color
            if _fcC ~= col then _fcC = col _fovCircle.Color = col end
            local m = state._mouseGuiPosition()
            _fovCircle.Position = m
            _fovCircle.Active = _silentOn()
        elseif _fovCircle and _fovCircle.Visible then
            _fovCircle.Visible = false
        end
        if camVisible then
            if not _camCircle then _camCircle = _makeFrameCircle("Camlock") _ccR = nil _ccC = nil end
            if not _camCircle.Visible then _camCircle.Visible = true end
            local r2 = math.max(0, settings.Camlock.FOVRadius or 0)
            if _ccR ~= r2 then _ccR = r2 _camCircle.Radius = r2 end
            local col2 = _camCircleColor
            if _ccC ~= col2 then _ccC = col2 _camCircle.Color = col2 end
            local m2 = state._mouseGuiPosition()
            _camCircle.Position = m2
            _camCircle.Active = _Camlock.Active
        elseif _camCircle and _camCircle.Visible then
            _camCircle.Visible = false
        end
        if triggerVisible then
            if not _triggerCircle then _triggerCircle = _makeFrameCircle("Trigger") _trR = nil _trC = nil end
            if not _triggerCircle.Visible then _triggerCircle.Visible = true end
            local r3 = math.max(0, settings.TriggerBot.FOV or 0)
            if _trR ~= r3 then _trR = r3 _triggerCircle.Radius = r3 end
            local col3 = _triggerCircleColor
            if _trC ~= col3 then _trC = col3 _triggerCircle.Color = col3 end
            _triggerCircle.Position = state._mouseGuiPosition()
            _triggerCircle.Active = settings.TriggerBot.Active or settings.TriggerBot.Mode == "Always"
        elseif _triggerCircle and _triggerCircle.Visible then
            _triggerCircle.Visible = false
        end
        if _fovCircle and _fovCircle.Visible then _fovCircle:Update() end
        if _camCircle and _camCircle.Visible then _camCircle:Update() end
        if _triggerCircle and _triggerCircle.Visible then _triggerCircle:Update() end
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
        if _nm == "_ui" or _nm == "VavilonHUD" or _nm == "_vavilon_load_error" or _nm:sub(1, 8) == "_vavilon" then
            pcall(function() _ch:Destroy() end)
            _n = _n + 1
        end
    end
    if _n > 0 then VAVILON_LOG("[Vavilon] Eject: CoreGui sweep removed " .. _n .. " leftover gui(s) (" .. tostring(tag) .. ")") end
end
local function _killAll()
    state._killed = true
    local extraLoop = state.NovaUI and state.NovaUI.Extra
    if extraLoop and type(extraLoop.StopSourceLoop) == "function" then
        pcall(extraLoop.StopSourceLoop)
    end
    local _avatarHadCustom = state.activeAvatarTarget ~= nil or state._avatarAppliedNickname ~= nil
        or state._avatarPreviewModel ~= nil
        or (state._avatarOriginalAppearance and next(state._avatarOriginalAppearance) ~= nil)
    state._clearAvatarTarget()
    state._gameSelectOpen = false
    _keybindCapture = false
    if type(getgenv) == "function" then getgenv().VAVILON_DEAD = true end
    for _, connection in ipairs(state.Connections) do
        pcall(function() connection:Disconnect() end)
    end
    state.Connections = {}
    if state._sessionConn then
        pcall(function() state._sessionConn:Disconnect() end)
        state._sessionConn = nil
    end
    if state._kbHudController then
        pcall(function() state._kbHudController:Destroy() end)
        state._kbHudController = nil
    end
    state._kbHud = nil
    if state._novaWindow then
        pcall(function() state._novaWindow:Destroy() end)
    end
    pcall(function() ScreenGui:Destroy() end)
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
        settings.Silent.FOV = 1000 settings.Silent.Spread = 100 settings.Silent.HorizontalSpread = 100 settings.Silent.VerticalSpread = 100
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
        _Camlock.unbind()
        settings.Silent.ShowCircle = false
        if _fovCircle then pcall(function() _fovCircle:Remove() end) _fovCircle = nil end
        if _camCircle then pcall(function() _camCircle:Remove() end) _camCircle = nil end
        if _triggerCircle then pcall(function() _triggerCircle:Remove() end) _triggerCircle = nil end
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
            pcall(state._avatarCleanup, { restoreAppearance = true, hadTarget = _avatarHadCustom })
        elseif LocalPlayer.Character then
            local char = LocalPlayer.Character
            state._setHeadless(char, false)
            state._accSetHidden(char, false)
            local extra = state.NovaUI and state.NovaUI.Extra
            if extra and type(extra.StopEmote) == "function" then pcall(extra.StopEmote, char) end
            if extra and type(extra.SetKorblox) == "function" then pcall(extra.SetKorblox, char, false) end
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
    _keybindCapture = false
    pcall(function() ScreenGui:Destroy() end)
    pcall(function() if state._novaWindow then state._novaWindow:Destroy() end end)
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
    _restoreSky()
    if _vis and _vis.cleanupAll then pcall(_vis.cleanupAll) end
    pcall(function()
        local playerGui = LocalPlayer:WaitForChild("PlayerGui")
        for _, child in ipairs(playerGui:GetChildren()) do
            if child:IsA("ScreenGui") and (child.Name == "VavilonUI" or child.Name == "VavilonHUD" or child.Name == "_ui" or tostring(child.Name):sub(1, 8) == "_vavilon") then
                pcall(function() child:Destroy() end)
            end
        end
    end)
    if type(getgenv) == "function" then
        getgenv().VAVILON_GAME_SEEN = nil
        getgenv().VAVILON_UNLOAD = nil
        getgenv().VAVILON_DRAWINGS = {}
        getgenv().VAVILON_HOOKS = {}
        getgenv().VAVILON_STORM = nil
        getgenv().VAVILON_DEAD = true
    end
    local _extra = state.NovaUI and state.NovaUI.Extra
    if _extra and type(_extra.Unload) == "function" then pcall(_extra.Unload) end
    if LocalPlayer.Character then
        pcall(state._restoreCharacterVisibility, LocalPlayer.Character)
    end
    state._novaWindow = nil
    state._kbHud = nil
    state._kbHudController = nil
    state._modeSelector = nil
    VAVILON_LOG("[Vavilon] Eject: metamethod hooks restore attempted (index/namecall/spread)")
    state._killed = true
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
                                    hl.OutlineColor = Color3.fromRGB(214, 228, 255)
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

-- Sections remain expanded; Nova cards own their layout.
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

do
    local function avatarExtra()
        return state.NovaUI and state.NovaUI.Extra
    end

    state._applyAvatarVisualState = function(char)
        if not char then return end
        local extra = avatarExtra()
        if extra and type(extra.SetVisualState) == "function" then
            pcall(extra.SetVisualState, char, {
                Headless = settings.Avatar.Headless,
                NoAccessories = settings.Avatar.NoAccessories,
            })
        else
            if state._setHeadless then pcall(state._setHeadless, char, settings.Avatar.Headless) end
            if state._accSetHidden then pcall(state._accSetHidden, char, settings.Avatar.NoAccessories) end
        end
    end

    local function applyCurrentAvatarState(char, skipKorblox)
        local extra = avatarExtra()
        state._applyAvatarVisualState(char)
        if not skipKorblox and extra and type(extra.SetKorblox) == "function" then
            pcall(extra.SetKorblox, char, settings.Avatar.Korblox)
        end
    end

    state._avatarRefreshVisuals = function(char)
        char = char or LocalPlayer.Character
        if not char then return end
        state._applyAvatarVisualState(char)
        local extra = avatarExtra()
        local preview = state._novaAvatarPreview
        local function refreshPreview()
            if not preview then return end
            if type(preview.SetState) == "function" then
                pcall(preview.SetState, preview, {
                    Headless = settings.Avatar.Headless == true,
                    NoAccessories = settings.Avatar.NoAccessories == true,
                    Korblox = settings.Avatar.Korblox == true,
                })
            end
            if type(preview.Refresh) == "function" then pcall(preview.Refresh, preview) end
            if preview.VP and type(preview.VP.SetKorblox) == "function" then
                pcall(function() preview.VP.SetKorblox(settings.Avatar.Korblox == true) end)
            end
        end
        refreshPreview()
        if extra and type(extra.SetKorblox) == "function" then
            pcall(extra.SetKorblox, char, settings.Avatar.Korblox == true)
        elseif state._applyKorblox then
            pcall(state._applyKorblox, char, settings.Avatar.Korblox == true)
            refreshPreview()
        end
    end

    state._avatarExtraApply = function(nameOrId, options, callback)
        options = options or {}
        local extra = avatarExtra()
        if not extra or type(extra.ApplyAppearance) ~= "function" then
            return false, "extra unavailable"
        end
        local char = LocalPlayer.Character
        if not char then return false, "no character" end
        local callOk, accepted, callError = pcall(extra.ApplyAppearance, char, nameOrId, function(ok, err, appliedUserId)
            if not ok then
                if callback then callback(false, err, appliedUserId) end
                return
            end
            if not options.silent then state._setAvatarTarget(nameOrId, appliedUserId) end
            applyCurrentAvatarState(char, true)
            if state._avatarPreviewModel then
                pcall(function() state._avatarPreviewModel:Destroy() end)
                state._avatarPreviewModel = nil
            end
            local preview = state._novaAvatarPreview
            if preview then
                if type(preview.SetCharacter) == "function" then
                    pcall(function() preview:SetCharacter(char) end)
                elseif not options.silent and type(preview.LoadUser) == "function" then
                    pcall(function() preview:LoadUser(appliedUserId or nameOrId) end)
                elseif not options.silent and preview.VP and type(preview.VP.LoadUser) == "function" then
                    pcall(function() preview.VP.LoadUser(appliedUserId or nameOrId) end)
                end
                if preview.Viewport and type(extra.UpdatePreview) == "function" then
                    task.delay(0.1, function()
                        if LocalPlayer.Character == char and char.Parent then
                            pcall(extra.UpdatePreview, char, preview.Viewport)
                        end
                    end)
                end
            end
            if state._avatarRefreshEmotes then pcall(state._avatarRefreshEmotes) end
            if callback then callback(true, nil, appliedUserId) end
        end)
        if not callOk then return false, tostring(accepted or callError) end
        if not accepted then return false, "apply failed" end
        return true
    end

    state._avatarExtraReset = function(callback)
        local extra = avatarExtra()
        if not extra or type(extra.ResetAppearance) ~= "function" then
            return false, "extra unavailable"
        end
        local char = LocalPlayer.Character
        if not char then return false, "no character" end
        if type(extra.StopEmote) == "function" then pcall(extra.StopEmote, char) end
        local callOk, accepted, callError = pcall(extra.ResetAppearance, char, function(ok, err, userId)
            if ok then
                state._clearAvatarTarget()
                if state._avatarPreviewModel then
                    pcall(function() state._avatarPreviewModel:Destroy() end)
                    state._avatarPreviewModel = nil
                end
                local preview = state._novaAvatarPreview
                if preview then
                    if type(preview.Reset) == "function" then
                        pcall(function() preview:Reset() end)
                    elseif preview.VP and type(preview.VP.Reset) == "function" then
                        pcall(function() preview.VP.Reset() end)
                    end
                    if preview.Viewport and type(extra.UpdatePreview) == "function" then
                        task.delay(0.1, function()
                            if LocalPlayer.Character == char and char.Parent then
                                pcall(extra.UpdatePreview, nil, preview.Viewport)
                            end
                        end)
                    end
                end
                extra.CurrentEmotes = {}
                if state._avatarRefreshEmotes then pcall(state._avatarRefreshEmotes) end
            end
            if callback then callback(ok, err, userId) end
        end)
        if not callOk then return false, tostring(accepted or callError) end
        if not accepted then return false, "reset failed" end
        return true
    end

    state._avatarCreateEmoteGrid = function(panel)
        local emoteRow, emotePanel = panel:_legacyRow("auto")
        emoteRow.Name = "CopiedEmotesSection"
        local label = emotePanel:AddLabel("Copied Emotes", 11)
        label.LayoutOrder = 1
        local grid = Instance.new("Frame")
        grid.Name = "CopiedEmotes"
        grid.BackgroundColor3 = Color3.fromRGB(14, 16, 22)
        grid.BorderSizePixel = 0
        grid.ClipsDescendants = true
        grid.AutomaticSize = Enum.AutomaticSize.Y
        grid.Size = UDim2.new(1, 0, 0, 0)
        grid.LayoutOrder = 3
        grid.Parent = emoteRow
        local stroke = Instance.new("UIStroke")
        stroke.Color = Color3.fromRGB(31, 33, 43)
        stroke.Thickness = 1
        stroke.Parent = grid
        local layout = Instance.new("UIGridLayout")
        layout.CellSize = UDim2.fromOffset(76, 28)
        layout.CellPadding = UDim2.fromOffset(4, 4)
        layout.SortOrder = Enum.SortOrder.LayoutOrder
        layout.Parent = grid
        local padding = Instance.new("UIPadding")
        padding.PaddingLeft = UDim.new(0, 4)
        padding.PaddingRight = UDim.new(0, 4)
        padding.PaddingTop = UDim.new(0, 4)
        padding.PaddingBottom = UDim.new(0, 4)
        padding.Parent = grid
        label.Visible = false
        grid.Visible = false
        emoteRow.Visible = false

        local copyButton = emotePanel:AddButton({
            Name = "Copy Emotes",
            Callback = function()
                local current = avatarExtra()
                local character = LocalPlayer.Character
                if not current or type(current.CopyEmotes) ~= "function" then
                    state._toast("Avatar: emotes unavailable")
                    return
                end
                local callOk, ok, err = pcall(current.CopyEmotes, character)
                if not callOk then
                    state._toast("Avatar: " .. tostring(ok))
                elseif not ok then
                    state._toast("Avatar: " .. tostring(err or "copy failed"))
                else
                    state._toast("Avatar: emotes copied")
                end
            end,
        })

        local stopButton = Instance.new("TextButton")
        stopButton.Name = "StopEmote"
        stopButton.Text = "Stop"
        stopButton.Font = Enum.Font.Code
        stopButton.TextSize = 11
        stopButton.TextColor3 = Color3.fromRGB(158, 176, 204)
        stopButton.BackgroundColor3 = Color3.fromRGB(14, 16, 22)
        stopButton.BorderSizePixel = 0
        stopButton.AutoButtonColor = false
        stopButton.LayoutOrder = 999
        stopButton.Parent = grid
        local stopStroke = Instance.new("UIStroke")
        stopStroke.Color = Color3.fromRGB(31, 33, 43)
        stopStroke.Thickness = 1
        stopStroke.Parent = stopButton
        stopButton.MouseEnter:Connect(function()
            stopButton.TextColor3 = Color3.fromRGB(201, 74, 90)
        end)
        stopButton.MouseLeave:Connect(function()
            stopButton.TextColor3 = Color3.fromRGB(158, 176, 204)
        end)
        stopButton.Activated:Connect(function()
            local current = avatarExtra()
            local character = LocalPlayer.Character
            if not current or not character or type(current.StopEmote) ~= "function" then return end
            local ok, result = pcall(current.StopEmote, character)
            if not ok then state._toast("Avatar: " .. tostring(result)) end
        end)

        local function refresh()
            for _, child in ipairs(grid:GetChildren()) do
                if child:IsA("TextButton") and child.Name ~= "StopEmote" then child:Destroy() end
            end
            local extra = avatarExtra()
            local emotes = {}
            if extra and type(extra.CurrentEmotes) == "table" then
                local function addEmote(key, value)
                    if #emotes >= 8 then return end
                    local name, id
                    if type(value) == "string" or type(value) == "number" then
                        id = tostring(value)
                        name = type(key) == "string" and key or id
                    elseif type(value) == "table" then
                        id = value.id or value.AnimationId or value.animationId or value[1]
                        name = value.name or value.Name or (type(key) == "string" and key or nil) or id
                    end
                    if id == nil and name ~= nil then id = name end
                    if id == nil or name == nil or tostring(name) == "" then return end
                    table.insert(emotes, { name = tostring(name), id = tostring(id) })
                end
                for key, value in pairs(extra.CurrentEmotes) do addEmote(key, value) end
            end
            local visible = #emotes > 0
            label.Visible = visible
            grid.Visible = visible
            emoteRow.Visible = visible
            local copyInstance = copyButton.Instance or copyButton
            if copyInstance then
                copyInstance.Visible = visible
                copyInstance.LayoutOrder = 2
            end
            stopButton.LayoutOrder = #emotes + 1
            for index, emote in ipairs(emotes) do
                local button = Instance.new("TextButton")
                button.Name = "Emote"
                button.Text = emote.name
                button.Font = Enum.Font.Code
                button.TextSize = 11
                button.TextColor3 = Color3.fromRGB(158, 176, 204)
                button.BackgroundColor3 = Color3.fromRGB(14, 16, 22)
                button.BorderSizePixel = 0
                button.AutoButtonColor = false
                button.TextTruncate = Enum.TextTruncate.AtEnd
                button.LayoutOrder = index
                button.Parent = grid
                local buttonStroke = Instance.new("UIStroke")
                buttonStroke.Color = Color3.fromRGB(31, 33, 43)
                buttonStroke.Thickness = 1
                buttonStroke.Parent = button
                button.Activated:Connect(function()
                    local current = avatarExtra()
                    local character = LocalPlayer.Character
                    if not current or not character then
                        state._toast("Avatar: no character")
                        return
                    end
                    local ok, result, err = pcall(current.PlayEmote, character, emote.id)
                    if not ok then
                        state._toast("Avatar: " .. tostring(result))
                    elseif result == nil then
                        state._toast("Avatar: " .. tostring(err or "emote failed"))
                    end
                end)
            end
        end

        state._avatarRefreshEmotes = refresh
        state._avatarEmoteGrid = grid
        if panel.Tab and panel.Tab._registerDemoCleanup then
            panel.Tab:_registerDemoCleanup(function()
                if state._avatarRefreshEmotes == refresh then state._avatarRefreshEmotes = nil end
                if state._avatarEmoteGrid == grid then state._avatarEmoteGrid = nil end
            end)
        end
        refresh()
        return grid
    end

    local emoteStopConnections = setmetatable({}, { __mode = "k" })

    local function stopAvatarEmote(char)
        local extra = avatarExtra()
        if extra and type(extra.StopEmote) == "function" then
            pcall(extra.StopEmote, char)
        end
    end

    local function clearEmoteStopConnections(char)
        local connections = emoteStopConnections[char]
        if not connections then return end
        emoteStopConnections[char] = nil
        for _, connection in ipairs(connections) do
            pcall(function() connection:Disconnect() end)
        end
    end

    local function watchEmoteStop(char)
        if not char then return end
        clearEmoteStopConnections(char)
        local connections = {}
        emoteStopConnections[char] = connections
        local watchedHumanoids, watchedKO = {}, {}

        local function connectHumanoid(humanoid)
            if not humanoid or watchedHumanoids[humanoid] then return end
            watchedHumanoids[humanoid] = true
            table.insert(connections, humanoid.Died:Connect(function()
                stopAvatarEmote(char)
            end))
        end

        local function connectKO(value)
            if not value or not value:IsA("BoolValue") or watchedKO[value] then return end
            watchedKO[value] = true
            if value.Value == true then stopAvatarEmote(char) end
            table.insert(connections, value:GetPropertyChangedSignal("Value"):Connect(function()
                if value.Value == true then stopAvatarEmote(char) end
            end))
        end

        connectHumanoid(char:FindFirstChildOfClass("Humanoid"))
        connectKO(char:FindFirstChild("K.O", true))
        table.insert(connections, char.DescendantAdded:Connect(function(object)
            if object:IsA("Humanoid") then
                connectHumanoid(object)
            elseif object.Name == "K.O" and object:IsA("BoolValue") then
                connectKO(object)
            end
        end))
        table.insert(connections, char.AncestryChanged:Connect(function(_, parent)
            if not parent then clearEmoteStopConnections(char) end
        end))
    end

    if not state._avatarExtraRespawnConnected then
        state._avatarExtraRespawnConnected = true
        table.insert(state.Connections, LocalPlayer.CharacterRemoving:Connect(function(char)
            stopAvatarEmote(char)
            clearEmoteStopConnections(char)
        end))
        table.insert(state.Connections, LocalPlayer.CharacterAdded:Connect(function(char)
            watchEmoteStop(char)
            task.spawn(function()
                stopAvatarEmote(char)
                local extra = avatarExtra()
                local extraHandlesRespawn = extra
                    and type(extra.ApplyAppearance) == "function"
                    and type(extra.SetKorblox) == "function"
                if not extraHandlesRespawn then
                    local target = state.activeAvatarTarget
                    local appliedNickname = state._avatarAppliedNickname
                    local applied = false
                    if target and appliedNickname and state.activeAvatarTarget == target then
                        task.wait(0.6)
                        if state._killed or LocalPlayer.Character ~= char or not char.Parent
                            or state.activeAvatarTarget ~= target
                            or state._avatarAppliedNickname ~= appliedNickname then
                            return
                        end
                        local source = target.userId or target.nickname or target.source or appliedNickname
                        if extra and type(extra.ApplyAppearance) == "function" and source then
                            local callOk, result = pcall(state._avatarExtraApply, source, { silent = true }, function(ok) if not ok then applyCurrentAvatarState(char) end end)
                            applied = callOk and result == true
                        elseif not extra and state._avatarApply and target.userId then
                            local callOk, result = pcall(state._avatarApply, target.userId, target.nickname)
                            applied = callOk and result == true
                        end
                    end
                    if not applied then applyCurrentAvatarState(char) end
                else
                    applyCurrentAvatarState(char, true)
                end
                local preview = state._novaAvatarPreview
                if preview and type(preview.SetState) == "function" then
                    pcall(function()
                        preview:SetState({
                            Headless = settings.Avatar.Headless,
                            NoAccessories = settings.Avatar.NoAccessories,
                            Korblox = settings.Avatar.Korblox,
                        })
                    end)
                end
            end)
        end))
        if LocalPlayer.Character then watchEmoteStop(LocalPlayer.Character) end
    end
end

-- v307: external-style groupbox - a titled strip above each content panel
local function _buildPageContent(page, tabName)
    local requestedTabName = tabName
    if tabName == "Camlock" then
        tabName = "Combat"
    elseif tabName == "Hitbox" then
        tabName = "Rage"
    end
    if tabName == "Skin Changer" then
        local initialSkin = shared.Saved and shared.Saved.GunModifiers and shared.Saved.GunModifiers.SkinChanger
            and shared.Saved.GunModifiers.SkinChanger.Skins and shared.Saved.GunModifiers.SkinChanger.Skins["[Revolver]"]
        page.Page:SetAttribute("VavilonSkin", initialSkin or "Default")
        page.Page:SetAttribute("VavilonWeapon", "Revolver")
    end
    if state.NovaUI and state.NovaUI.BuildTabScene then
        local sceneOk, sceneErr = pcall(function()
            state.NovaUI:BuildTabScene(page, requestedTabName, {
                Settings = settings,
                SceneTab = requestedTabName,
                IsCamlockActive = function() return _Camlock.Active == true end,
                IsCamlockEnabled = function() return settings.Camlock.Enabled == true end,
                OnShot = function() _playClick() end,
                GetTargetPart = function()
                    if requestedTabName == "Camlock" then return settings.Camlock.HitPart end
                    return settings.Silent.AimPart
                end,
                OnTargetPart = function(silentPart, camPart)
                    if requestedTabName == "Camlock" then
                        settings.Camlock.HitPart = camPart
                        if settings.Camlock.Enabled then pcall(_camEnable) end
                    else
                        settings.Silent.AimPart = silentPart
                    end
                    if _updateFovCircle then _updateFovCircle() end
                    _novaPreviewChanged()
                end,
            })
        end)
        if not sceneOk then VAVILON_LOG("[Vavilon] scene build:", sceneErr) end
    end
    if requestedTabName == "Orbit" then
        local panel = page:AddCard("ORBIT & MISC", "full")
        panel:AddToggle("Orbit", settings.Strafe.Enabled, function(value)
            settings.Strafe.Enabled = value
            if not value then _strafeTarget = nil end
            _playClick()
            _novaPreviewChanged()
            if _novaRequestRefresh then _novaRequestRefresh() end
        end)
        if settings.Strafe.Enabled then
            local bind = panel:AddKeybind("Orbit Select Bind", settings.Strafe.Bind, function(key)
                settings.Strafe.Bind = key
                _playClick()
                _novaPreviewChanged()
            end)
            local startListening = bind.StartListening
            local stopListening = bind.StopListening
            bind.StartListening = function(self)
                _keybindCapture = true
                startListening(self)
            end
            bind.StopListening = function(self)
                _keybindCapture = false
                stopListening(self)
            end
            panel:AddSlider("Orbit Select Distance", 50, 5000, settings.Strafe.SelectRadius, function(value)
                settings.Strafe.SelectRadius = value
                _novaPreviewChanged()
            end, nil, 1)
            panel:AddSlider("Orbit Radius", 5, 100, settings.Strafe.Radius, function(value)
                settings.Strafe.Radius = value
                _novaPreviewChanged()
            end, nil, 1)
            panel:AddSlider("Orbit Speed", 1, 500, settings.Strafe.Speed, function(value)
                settings.Strafe.Speed = value
                _novaPreviewChanged()
            end, nil, 1)
            panel:AddSlider("Orbit Height", 0, 200, settings.Strafe.Height, function(value)
                settings.Strafe.Height = value
                _novaPreviewChanged()
            end, nil, 1)
        end
        if state.GameProfile ~= "HoodCustoms" and not (state._isCopy and state._siStatic and not state._copyHas.armor) then
            panel:AddToggle("Auto Armor", settings.AutoArmor.Enabled, function(value)
                settings.AutoArmor.Enabled = value
                _playClick()
                _novaPreviewChanged()
            end)
        end
        panel:AddToggle("Return After Death", settings.Misc.ReturnDeath, function(value)
            settings.Misc.ReturnDeath = value
            _playClick()
            _novaPreviewChanged()
        end)
        return panel
    elseif requestedTabName == "Resolver" then
        local panel = page:AddCard("RESOLVER", "full")
        panel:AddToggle("Resolver", settings.Resolver.Enabled, function(value)
            settings.Resolver.Enabled = value
            _playClick()
            _novaPreviewChanged()
            if _novaRequestRefresh then _novaRequestRefresh() end
        end)
        if settings.Resolver.Enabled then
            panel:AddSlider("Forgiveness", 0, 20, settings.Resolver.Forgiveness, function(value)
                settings.Resolver.Forgiveness = value
                _novaPreviewChanged()
            end, nil, 0.1)
            panel:AddSlider("Refresh Time (s)", 0.1, 10, settings.Resolver.Refresh, function(value)
                settings.Resolver.Refresh = value
                _novaPreviewChanged()
            end, nil, 0.1)
        end
        return panel
    end
    local twoCol = (tabName == "Silent Aim" or tabName == "Combat" or tabName == "Shop" or tabName == "Visuals" or tabName == "ESP" or tabName == "Misc" or tabName == "Skin Changer" or tabName == "avatar")
    local panelTitle = "Options"
    if tabName == "Combat" then
        panelTitle = "CAMLOCK"
    elseif tabName == "Rage" then
        panelTitle = "HITBOX EXPANDER"
    end
    local panel = page:AddCard(panelTitle, twoCol and 0 or "full")
    local panelR = nil
    if twoCol and tabName ~= "Rage" then
        local rightTitle = tabName == "Combat" and "CAMLOCK PREDICTION" or "Extra"
        if tabName == "Silent Aim" then rightTitle = "PREDICTION" end
        if tabName == "Skin Changer" then rightTitle = "SKIN LAB" end
        if tabName == "avatar" then rightTitle = "LIVE AVATAR" end
        panelR = page:AddCard(rightTitle, 1)
    end
    local triggerPanel
    if tabName == "Combat" then
        triggerPanel = page:AddCard("TRIGGER BOT", 0)
    end
    local leftPanel = panel
    local leftYOff = 0
    local yOff = 0
    state._novaSilentPreview = nil
    state._novaHitboxPreview = nil
    state._novaAvatarPreview = nil
    state._novaWeaponPreview = nil
        if tabName == "Silent Aim" then
            do
    (function()
    local value = tostring("━━━ Silent Aim ━━━")
    if value:find("━━━", 1, true) == 1 then
        value = string.upper(value:gsub("━", ""):gsub("^%s+", ""):gsub("%s+$", ""))
    end
    return (panel):AddLabel(value, 13)
end)()
end
 yOff = yOff + 27
            if state._isCopy and state._siUnsupported then
                do
    (function()
    local value = tostring("Silent: Unsupported in this game")
    if value:find("━━━", 1, true) == 1 then
        value = string.upper(value:gsub("━", ""):gsub("^%s+", ""):gsub("%s+$", ""))
    end
    return (panel):AddLabel(value, 13)
end)()
end
 yOff = yOff + 24
                do
    (function()
    local value = tostring("Bullets read from the camera here - use Camlock")
    if value:find("━━━", 1, true) == 1 then
        value = string.upper(value:gsub("━", ""):gsub("^%s+", ""):gsub("%s+$", ""))
    end
    return (panel):AddLabel(value, 13)
end)()
end
 yOff = yOff + 22
            else
            do
    (function()
    local control
    local callback = function(v, m)
                if m then
                    settings.Silent.Mode = m
                    settings.Silent.Active = m == "Always" and settings.Silent.Enabled == true
                    if _updateFovCircle then _updateFovCircle() end
                else
                    settings.Silent.Enabled = v
                    if _updateFovCircle then _updateFovCircle() end
                end
            end
    local onMode = nil
    control = (panel):AddToggle("Silent Aim", settings.Silent.Enabled, function(nextValue)
        state.Values["silent_enabled"] = control.Value
        _playClick()
        if callback then callback(nextValue, nil) end
        _novaPreviewChanged()
        if true then _novaRequestRefresh() end
    end, nil, { "Always", "Toggle", "Hold" }, settings.Silent.Mode, function(value)
        if callback then callback(control.Value, value) end
        _novaPreviewChanged()
        if true then _novaRequestRefresh() end
    end)
    return control
end)()
end
 yOff = yOff + 35
            end
            if settings.Silent.Enabled and not (state._isCopy and state._siUnsupported) then
            if settings.Silent.Mode ~= "Always" then
                do
    (function()
    local callback = function(v) settings.Silent.Bind = v end
    local control = (panel):AddKeybind("Silent Keybind", settings.Silent.Bind, function(key)
        _playClick()
        if callback then callback(key) end
        _novaPreviewChanged()
    end, { "Always", "Toggle", "Hold" }, settings.Silent.Mode, function(mode)
        settings.Silent.Mode = mode
        settings.Silent.Active = mode == "Always" and settings.Silent.Enabled == true
        if _updateFovCircle then _updateFovCircle() end
        _novaPreviewChanged()
        if _novaRequestRefresh then _novaRequestRefresh() end
    end)
    local startListening = control.StartListening
    local stopListening = control.StopListening
    control.StartListening = function(self)
        _keybindCapture = true
        startListening(self)
    end
    control.StopListening = function(self)
        _keybindCapture = false
        stopListening(self)
    end
    return control
end)()
end
 yOff = yOff + 37
            end
            do
    (function()
    local control
    local callback = function(v) settings.Silent.AutoShoot = v end
    local onMode = nil
    control = (panel):AddToggle("Auto Shoot", settings.Silent.AutoShoot, function(nextValue)
        state.Values["silent_autoshoot"] = control.Value
        _playClick()
        if callback then callback(control.Value, control.Mode) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end, nil, nil, nil, function(value)
        if onMode then onMode(value) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end)
    return control
end)()
end
 yOff = yOff + 35
            do
    (function()
    local control
    local callback = function(v) settings.Silent.Wall = v end
    local onMode = nil
    control = (panel):AddToggle("Wall Check", settings.Silent.Wall, function(nextValue)
        state.Values["silent_wall"] = control.Value
        _playClick()
        if callback then callback(control.Value, control.Mode) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end, nil, nil, nil, function(value)
        if onMode then onMode(value) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end)
    return control
end)()
end
 yOff = yOff + 35
            -- v558: visible Live Check toggle - the downed/dead filter was
            -- unconditional since v489, now it can be seen and turned off
            do
    (function()
    local control
    local callback = function(v) settings.Silent.Live = v end
    local onMode = nil
    control = (panel):AddToggle("Live Check", settings.Silent.Live, function(nextValue)
        state.Values["silent_live"] = control.Value
        _playClick()
        if callback then callback(control.Value, control.Mode) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end, nil, nil, nil, function(value)
        if onMode then onMode(value) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end)
    return control
end)()
end
 yOff = yOff + 35
            do
    (function()
    local callback = function(v) settings.Silent.FOV = v end
    return (panel):AddSlider("FOV Radius", 0, 1000, settings.Silent.FOV, function(value)
        state.Values["silent_fov"] = value
        if callback then callback(value) end
        _novaPreviewChanged()
    end, nil, 1)
end)()
end
 yOff = yOff + 35
            do
    (function()
    return (panel):AddSlider("Hit Chance", 0, 100, settings.Silent.HitChance or 100, function(value)
        settings.Silent.HitChance = math.clamp(value, 0, 100)
        state.Values["silent_hit_chance"] = value
        _novaPreviewChanged()
    end, nil, 1)
end)()
end
 yOff = yOff + 35
            do
    (function()
    local callback = function(v) settings.Silent.MaxDist = v end
    return (panel):AddSlider("Silent Max Distance", 1, 5000, settings.Silent.MaxDist, function(value)
        state.Values["silent_max_dist"] = value
        if callback then callback(value) end
        _novaPreviewChanged()
    end, nil, 1)
end)()
end
 yOff = yOff + 35
            do
    (function()
    local control
    local callback = function(v)
                settings.Silent.ShowCircle = v
                if _updateFovCircle then _updateFovCircle() end
            end
    local onMode = nil
    control = (panel):AddToggle("Show FOV Circle", settings.Silent.ShowCircle, function(nextValue)
        state.Values["silent_showcircle"] = control.Value
        _playClick()
        if callback then callback(control.Value, control.Mode) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end, nil, nil, nil, function(value)
        if onMode then onMode(value) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end)
    return control
end)()
end
 yOff = yOff + 35
            end
            do
    (function()
    local control
    local callback = function(v) settings.Silent.AutoPrediction = v end
    local onMode = nil
    control = (panelR or panel):AddToggle("Auto Prediction (ping)", settings.Silent.AutoPrediction, function(nextValue)
        state.Values["silent_autopred"] = control.Value
        _playClick()
        if callback then callback(control.Value, control.Mode) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end, nil, nil, nil, function(value)
        if onMode then onMode(value) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end)
    return control
end)()
end
 yOff = yOff + 35
            do
    (function()
    local control
    local callback = function(v) settings.Silent.FastLead = v end
    local onMode = nil
    control = (panelR or panel):AddToggle("Auto Lead (adapts to target speed)", settings.Silent.FastLead, function(nextValue)
        state.Values["silent_fastlead"] = control.Value
        _playClick()
        if callback then callback(control.Value, control.Mode) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end, nil, nil, nil, function(value)
        if onMode then onMode(value) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end)
    return control
end)()
end
 yOff = yOff + 35
            do
    (function()
    local control
    local callback = function(v) settings.Silent.VoidTarget = v end
    local onMode = nil
    control = (panel):AddToggle("Void Targeting (adaptive - hidden targets)", settings.Silent.VoidTarget, function(nextValue)
        state.Values["silent_void"] = control.Value
        _playClick()
        if callback then callback(control.Value, control.Mode) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end, nil, nil, nil, function(value)
        if onMode then onMode(value) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end)
    return control
end)()
end
 yOff = yOff + 35
            do
    (function()
    local callback = function(v) settings.Silent.Prediction = v end
    return (panelR or panel):AddSlider("Silent Prediction", 0, 0.3, settings.Silent.Prediction, function(value)
        state.Values["silent_pred"] = value
        if callback then callback(value) end
        _novaPreviewChanged()
    end, nil, 0.001)
end)()
end
 yOff = yOff + 38
            -- v386: no Spread module exists in Hood Customs - the hook never
            -- found one, so the slider is Da Hood only
            if state.GameProfile ~= "HoodCustoms" then
            end
            do
                (panelR or panel):AddToggle("Prediction", settings.Silent.PredictionEnabled ~= false, function(value)
                    settings.Silent.PredictionEnabled = value
                    _novaPreviewChanged()
                end)
            end
            yOff = yOff + 35
            do
                (panelR or panel):AddSlider("Prediction X", 0, 3, settings.Silent.PredictionX or 1, function(value)
                    settings.Silent.PredictionX = value
                    _novaPreviewChanged()
                end, nil, 0.05)
            end
            yOff = yOff + 35
            do
                (panelR or panel):AddSlider("Prediction Y", 0, 3, settings.Silent.PredictionY or 1, function(value)
                    settings.Silent.PredictionY = value
                    _novaPreviewChanged()
                end, nil, 0.05)
            end
            yOff = yOff + 35
            do
                (panelR or panel):AddSlider("Prediction Z", 0, 3, settings.Silent.PredictionZ or 1, function(value)
                    settings.Silent.PredictionZ = value
                    _novaPreviewChanged()
                end, nil, 0.05)
            end
 yOff = yOff + 38
            if not (state._isCopy and state._siUnsupported) then
            do
    (function()
    local control
    local callback = function(v) settings.Silent.PriorityOnly = v end
    local onMode = nil
    control = (panel):AddToggle("Only Priority Targets", settings.Silent.PriorityOnly, function(nextValue)
        state.Values["silent_prionly"] = control.Value
        _playClick()
        if callback then callback(control.Value, control.Mode) end
        _novaPreviewChanged()
        if true then _novaRequestRefresh() end
    end, nil, nil, nil, function(value)
        if onMode then onMode(value) end
        _novaPreviewChanged()
        if true then _novaRequestRefresh() end
    end)
    return control
end)()
end
 yOff = yOff + 35
            if settings.Silent.PriorityOnly then
                do
    (function()
    local value = tostring("Priority: silent aims ONLY at these players")
    if value:find("━━━", 1, true) == 1 then
        value = string.upper(value:gsub("━", ""):gsub("^%s+", ""):gsub("%s+$", ""))
    end
    return (panel):AddLabel(value, 13)
end)()
end
 yOff = yOff + 22
                panel:AddPriorityPicker(function(player) return state._isPriority(player) and "priority" or nil end, function(player, tag)
                    state._setPlayerPriority(player, tag == "priority")
                end)
            end
            end
            panel:AddToggle("Rapid Fire", settings.RapidFire.Enabled, function(value)
                settings.RapidFire.Enabled = value
                state.Values["rapid_enabled"] = value
                _playClick()
                if _rfRearm then _rfRearm(value) end
                _novaPreviewChanged()
            end)
            panel:AddSlider("Fire Rate Floor (s)", 0, 0.2, settings.RapidFire.Floor, function(value)
                settings.RapidFire.Floor = value
                state.Values["rapid_floor"] = value
                _novaPreviewChanged()
            end, nil, 0.01)
            if panelR then
                leftYOff = yOff
                panel = panelR
                yOff = 0
            end
        elseif tabName == "Bullet Spread" then
            panel:AddLabel("HORIZONTAL / VERTICAL SPREAD", 13)
            panel:AddSlider("Horizontal Spread (X)", 0, 100, settings.Silent.HorizontalSpread or settings.Silent.Spread, function(value)
                settings.Silent.HorizontalSpread = math.clamp(value, 0, 100)
                settings.Silent.Spread = ((settings.Silent.HorizontalSpread or 100) + (settings.Silent.VerticalSpread or 100)) / 2
                state.Values["silent_spread_x"] = value
                _novaPreviewChanged()
            end, nil, 1)
            panel:AddSlider("Vertical Spread (Y)", 0, 100, settings.Silent.VerticalSpread or settings.Silent.Spread, function(value)
                settings.Silent.VerticalSpread = math.clamp(value, 0, 100)
                settings.Silent.Spread = ((settings.Silent.HorizontalSpread or 100) + (settings.Silent.VerticalSpread or 100)) / 2
                state.Values["silent_spread_y"] = value
                _novaPreviewChanged()
            end, nil, 1)
            panel:AddButton({
                Name = "Center Both (0 / 0)",
                Callback = function()
                    settings.Silent.HorizontalSpread = 0
                    settings.Silent.VerticalSpread = 0
                    settings.Silent.Spread = 0
                    _novaPreviewChanged()
                    if _novaRequestRefresh then _novaRequestRefresh() end
                end,
            })
            panel:AddButton({
                Name = "Reset 100 / 100",
                Primary = true,
                Callback = function()
                    settings.Silent.HorizontalSpread = 100
                    settings.Silent.VerticalSpread = 100
                    settings.Silent.Spread = 100
                    _novaPreviewChanged()
                    if _novaRequestRefresh then _novaRequestRefresh() end
                end,
            })
        elseif tabName == "Combat" then
            do
    (function()
    local control
    local callback = function(v, m)
                if m then
                    _camSetMode(m)
                else
                    settings.Camlock.Enabled = v
                    if not v then
                        _camDisable()
                    else
                        pcall(_camEnable)
                    end
                end
            end
    local onMode = nil
    control = (panel):AddToggle("Camlock", settings.Camlock.Enabled, function(nextValue)
        state.Values["cam_enabled"] = control.Value
        _playClick()
        if callback then callback(nextValue, nil) end
        _novaPreviewChanged()
        if true then _novaRequestRefresh() end
    end, nil, { "Always", "Toggle", "Hold" }, settings.Camlock.Mode, function(value)
        if callback then callback(control.Value, value) end
        _novaPreviewChanged()
        if true then _novaRequestRefresh() end
    end)
    return control
end)()
end
 yOff = yOff + 35
            if settings.Camlock.Enabled then
            if settings.Camlock.Mode ~= "Always" then
                do
    (function()
    local callback = function(v) settings.Camlock.ToggleKey = v end
    local control = (panel):AddKeybind("Camlock Keybind", settings.Camlock.ToggleKey, function(key)
        _playClick()
        if callback then callback(key) end
        _novaPreviewChanged()
    end, { "Always", "Toggle", "Hold" }, settings.Camlock.Mode, function(mode)
        _camSetMode(mode)
        _novaPreviewChanged()
        if _novaRequestRefresh then _novaRequestRefresh() end
    end)
    local startListening = control.StartListening
    local stopListening = control.StopListening
    control.StartListening = function(self)
        _keybindCapture = true
        startListening(self)
    end
    control.StopListening = function(self)
        _keybindCapture = false
        stopListening(self)
    end
    return control
end)()
end
 yOff = yOff + 37
            end
            do
    (function()
    local callback = function(v) settings.Camlock.FOVRadius = v end
    return (panel):AddSlider("Camlock FOV Radius", 0, 1000, settings.Camlock.FOVRadius, function(value)
        state.Values["cam_fov"] = value
        if callback then callback(value) end
        _novaPreviewChanged()
    end, nil, 1)
end)()
end
 yOff = yOff + 35
            do
    (function()
    local control
    local callback = function(v)
                settings.Camlock.ShowCircle = v
                if _updateFovCircle then _updateFovCircle() end
            end
    local onMode = nil
    control = (panel):AddToggle("Show FOV Circle", settings.Camlock.ShowCircle, function(nextValue)
        state.Values["cam_showcircle"] = control.Value
        _playClick()
        if callback then callback(control.Value, control.Mode) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end, nil, nil, nil, function(value)
        if onMode then onMode(value) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end)
    return control
end)()
end
 yOff = yOff + 35
            do
    (function()
    local callback = function(v) settings.Camlock.MaxDistance = v end
    return (panel):AddSlider("Max Distance", 0, 1000, settings.Camlock.MaxDistance or 250, function(value)
        state.Values["cam_max_dist"] = value
        if callback then callback(value) end
        _novaPreviewChanged()
    end, nil, 1)
end)()
end
 yOff = yOff + 35
            do
    (function()
    local callback = function(v) settings.Camlock.Smooth = v end
    return (panel):AddSlider("Smoothness", 0, 1, settings.Camlock.Smooth or 0, function(value)
        state.Values["cam_smooth"] = value
        if callback then callback(value) end
        _novaPreviewChanged()
    end, nil, 0.01)
end)()
end
 yOff = yOff + 35
            do
    (function()
    local control
    local callback = function(v) settings.Camlock.Conditions.Visible = v end
    local onMode = nil
    control = (panel):AddToggle("Wall Check", settings.Camlock.Conditions.Visible, function(nextValue)
        state.Values["cam_wall"] = control.Value
        _playClick()
        if callback then callback(control.Value, control.Mode) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end, nil, nil, nil, function(value)
        if onMode then onMode(value) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end)
    return control
end)()
end
 yOff = yOff + 35
            do
    (function()
    local control
    local callback = function(v) settings.Camlock.Conditions.Knocked = v end
    local onMode = nil
    control = (panel):AddToggle("Knock Check", settings.Camlock.Conditions.Knocked, function(nextValue)
        state.Values["cam_knock"] = control.Value
        _playClick()
        if callback then callback(control.Value, control.Mode) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end, nil, nil, nil, function(value)
        if onMode then onMode(value) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end)
    return control
end)()
end
 yOff = yOff + 35
            do
    (function()
    local control
    local callback = function(v) settings.Sticky.Enabled = v end
    local onMode = nil
    control = (panel):AddToggle("Sticky Aim", settings.Sticky.Enabled, function(nextValue)
        state.Values["sticky_enabled"] = control.Value
        _playClick()
        if callback then callback(control.Value, control.Mode) end
        _novaPreviewChanged()
        if true then _novaRequestRefresh() end
    end, nil, nil, nil, function(value)
        if onMode then onMode(value) end
        _novaPreviewChanged()
        if true then _novaRequestRefresh() end
    end)
    return control
end)()
end
 yOff = yOff + 35
            end

            do
    (function()
    local control
    local callback = function(v) settings.Camlock.PredictionEnabled = v end
    local onMode = nil
    control = (panelR):AddToggle("Prediction", settings.Camlock.PredictionEnabled, function(nextValue)
        state.Values["cam_pred_enabled"] = control.Value
        _playClick()
        if callback then callback(control.Value, control.Mode) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end, nil, nil, nil, function(value)
        if onMode then onMode(value) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end)
    return control
end)()
end
 yOff = yOff + 35
            do
    (function()
    local function predictionSlider(label, key)
        return (panelR):AddSlider(label, -1, 1, settings.Camlock[key] or 0, function(value)
            settings.Camlock[key] = value
            if _updateFovCircle then _updateFovCircle() end
            _novaPreviewChanged()
        end, nil, 0.001)
    end
    predictionSlider("Prediction X", "PredictionX")
    predictionSlider("Prediction Y", "PredictionY")
    predictionSlider("Prediction Z", "PredictionZ")
end)()
end
            -- v456: same check-circle + Always/Toggle/Hold control as Silent Aim and Camlock
            do
    (function()
    local control
    local callback = function(v, m)
                if m then
                    settings.TriggerBot.Mode = m
                    settings.TriggerBot.Active = m == "Always" and settings.TriggerBot.Enabled == true
                else
                    settings.TriggerBot.Enabled = v
                end
            end
    local onMode = nil
    control = (triggerPanel):AddToggle("Trigger Bot", settings.TriggerBot.Enabled, function(nextValue)
        state.Values["trigger_enabled"] = control.Value
        _playClick()
        if callback then callback(nextValue, nil) end
        _novaPreviewChanged()
        if true then _novaRequestRefresh() end
    end, nil, { "Always", "Toggle", "Hold" }, settings.TriggerBot.Mode, function(value)
        if callback then callback(control.Value, value) end
        _novaPreviewChanged()
        if true then _novaRequestRefresh() end
    end)
    return control
end)()
end
 yOff = yOff + 35
            if settings.TriggerBot.Enabled then
            if settings.TriggerBot.Mode ~= "Always" then
            do
    (function()
    local callback = function(v) settings.TriggerBot.Bind = v end
    local control = (triggerPanel):AddKeybind("Trigger Keybind", settings.TriggerBot.Bind, function(key)
        _playClick()
        if callback then callback(key) end
        _novaPreviewChanged()
    end, { "Always", "Toggle", "Hold" }, settings.TriggerBot.Mode, function(mode)
        settings.TriggerBot.Mode = mode
        settings.TriggerBot.Active = mode == "Always" and settings.TriggerBot.Enabled == true
        _novaPreviewChanged()
        if _novaRequestRefresh then _novaRequestRefresh() end
    end)
    local startListening = control.StartListening
    local stopListening = control.StopListening
    control.StartListening = function(self)
        _keybindCapture = true
        startListening(self)
    end
    control.StopListening = function(self)
        _keybindCapture = false
        stopListening(self)
    end
    return control
end)()
end
 yOff = yOff + 37
            end
            do
    (function()
    local callback = function(v) settings.TriggerBot.FOV = v end
    return (triggerPanel):AddSlider("Trigger FOV", 10, 500, settings.TriggerBot.FOV, function(value)
        state.Values["trigger_fov"] = value
        if callback then callback(value) end
        _novaPreviewChanged()
    end, nil, 1)
end)()
end
 yOff = yOff + 35
            do
    (function()
    local control
    local callback = function(v)
                settings.TriggerBot.ShowCircle = v
                if _updateFovCircle then _updateFovCircle() end
            end
    local onMode = nil
    control = (triggerPanel):AddToggle("Show FOV Circle", settings.TriggerBot.ShowCircle, function(nextValue)
        state.Values["trigger_showcircle"] = control.Value
        _playClick()
        if callback then callback(control.Value, control.Mode) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end, nil, nil, nil, function(value)
        if onMode then onMode(value) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end)
    return control
end)()
end
 yOff = yOff + 35
            do
    (function()
    local callback = function(v) settings.TriggerBot.MaxDistance = v end
    return (triggerPanel):AddSlider("Trigger Max Distance", 0, 5000, settings.TriggerBot.MaxDistance or 500, function(value)
        state.Values["trigger_max_distance"] = value
        if callback then callback(value) end
        _novaPreviewChanged()
    end, nil, 1)
end)()
end
 yOff = yOff + 35
            do
    (function()
    local callback = function(v) settings.TriggerBot.Delay = v end
    return (triggerPanel):AddSlider("Trigger Delay", 0.05, 1, settings.TriggerBot.Delay, function(value)
        state.Values["trigger_delay"] = value
        if callback then callback(value) end
        _novaPreviewChanged()
    end, nil, 0.05)
end)()
end
 yOff = yOff + 38
            end

        elseif tabName == "Rage" then
            local function rageChanged()
                _novaPreviewChanged()
                _novaRequestRefresh()
            end
            local function rageToggle(card, label, initial, key, onChange)
                local control
                control = card:AddToggle(label, initial, function(value)
                    state.Values[key] = value
                    _playClick()
                    if onChange then onChange(value) end
                    rageChanged()
                end)
                return control
            end
            local function rageSlider(card, label, minimum, maximum, initial, key, step, onChange)
                return card:AddSlider(label, minimum, maximum, initial, function(value)
                    state.Values[key] = value
                    if onChange then onChange(value) end
                    _novaPreviewChanged()
                end, nil, step)
            end

            rageToggle(panel, "Hitbox Expander", settings.Hitbox.Enabled, "hitbox_enabled", function(value)
                settings.Hitbox.Enabled = value
            end)
            rageSlider(panel, "Size X", 1, 30, settings.Hitbox.Width or settings.Hitbox.HeadSize, "hitbox_width", 0.1, function(value)
                settings.Hitbox.Width = math.clamp(value, 1, 30)
                settings.Hitbox.HeadSize = ((settings.Hitbox.Width or 5) + (settings.Hitbox.Height or 5) + (settings.Hitbox.Depth or 5)) / 3
            end)
            rageSlider(panel, "Size Y", 1, 30, settings.Hitbox.Height or settings.Hitbox.HeadSize, "hitbox_height", 0.1, function(value)
                settings.Hitbox.Height = math.clamp(value, 1, 30)
                settings.Hitbox.HeadSize = ((settings.Hitbox.Width or 5) + (settings.Hitbox.Height or 5) + (settings.Hitbox.Depth or 5)) / 3
            end)
            rageSlider(panel, "Size Z", 1, 30, settings.Hitbox.Depth or settings.Hitbox.HeadSize, "hitbox_depth", 0.1, function(value)
                settings.Hitbox.Depth = math.clamp(value, 1, 30)
                settings.Hitbox.HeadSize = ((settings.Hitbox.Width or 5) + (settings.Hitbox.Height or 5) + (settings.Hitbox.Depth or 5)) / 3
            end)
            rageSlider(panel, "Transparency", 0, 1, settings.Hitbox.Transparency, "hitbox_trans", 0.01, function(value)
                settings.Hitbox.Transparency = value
            end)
            panel:AddColorPicker("Hitbox Color", settings.Hitbox.Color, function(color)
                _playClick()
                settings.Hitbox.Color = color
                _novaPreviewChanged()
            end)
            panel:AddTextBox("Only these players (empty = all)", settings.Hitbox.Targets or "", function(text)
                settings.Hitbox.Targets = text
                _novaPreviewChanged()
            end)

        elseif tabName == "Skin Changer" then
            local _scTab = shared.Saved and shared.Saved.GunModifiers and shared.Saved.GunModifiers.SkinChanger
            if _scTab and type(_scTab.Skins) ~= "table" then _scTab.Skins = {} end
            if state.GameProfile == "HoodCustoms" then
                panel:AddLabel("AVATAR CONTROLS", 13)
                panel:AddLabel("Headless, accessories and Korblox live in the avatar tab.", 13)
                panel:AddButton({
                    Name = "Open Avatar",
                    Primary = true,
                    Callback = function() if _showPageFn then _showPageFn("avatar") end end,
                })
                panelR:AddLabel("SKIN CHANGER", 13)
                panelR:AddLabel("Weapon skins are available in Da Hood.", 13)
            else
                panel:AddLabel("WEAPON SKINS", 13)
                panel:AddLabel("Choose a skin below. The stand updates live.", 13)
                panel:AddToggle({
                    Name = "Enable Skin Changer",
                    Default = _scTab and _scTab.Enabled == true or false,
                    Callback = function(value)
                        if shared.Saved and shared.Saved.GunModifiers and shared.Saved.GunModifiers.SkinChanger then
                            shared.Saved.GunModifiers.SkinChanger.Enabled = value
                        end
                        _novaPreviewChanged()
                        if _novaRequestRefresh then _novaRequestRefresh() end
                    end,
                })
                panel:AddButton({
                    Name = "Reset All Skins",
                    Callback = function()
                        if _scTab and _scTab.Skins then
                            for key in pairs(_scTab.Skins) do _scTab.Skins[key] = "Default" end
                        end
                        if _novaRequestRefresh then _novaRequestRefresh() end
                    end,
                })
                local _wcfg = state.SkinWeaponConfigs or {}
                local _scGroups = {
                    { "Pistols", { "[Revolver]", "[Glock]", "[Silencer]", "[Deagle]", "[Flintlock]" } },
                    { "SMG & Rifles", { "[SMG]", "[AK47]", "[AR]", "[SilencerAR]", "[AUG]", "[P90]", "[LMG]", "[DrumGun]", "[Rifle]" } },
                    { "Shotguns", { "[Shotgun]", "[TacticalShotgun]", "[Double-Barrel SG]", "[Drum-Shotgun]" } },
                    { "Knife", { "[Knife]" } },
                }
                local function currentSkin(key)
                    return (_scTab and _scTab.Skins and _scTab.Skins[key]) or "Default"
                end
                local weaponPreview = nil
                state._novaWeaponPreview = nil
                for _, group in ipairs(_scGroups) do
                    panelR:AddLabel(group[1], 13)
                    for _, key in ipairs(group[2]) do
                        local definition = _wcfg[key]
                        if definition then
                            local weaponKey = key
                            local weaponDefinition = definition
                            panelR:AddDropdown({
                                Name = weaponDefinition.name,
                                Options = weaponDefinition.skins,
                                Default = currentSkin(weaponKey),
                                Callback = function(value)
                                    if _scTab then _scTab.Skins[weaponKey] = value end
                                    page.Page:SetAttribute("VavilonSkin", value)
                                    page.Page:SetAttribute("VavilonWeapon", weaponDefinition.name)
                                    if page.Scene and page.Scene.SetWeapon then
                                        page.Scene:SetWeapon(weaponDefinition.name, value)
                                    elseif page.Scene and page.Scene.SetSkin then
                                        page.Scene:SetSkin(value)
                                    end
                                    if weaponPreview and weaponPreview.SetWeapon then weaponPreview:SetWeapon(weaponDefinition.name, value) end
                                    _novaPreviewChanged()
                                end,
                            })
                        end
                    end
                end
            end
        elseif tabName == "avatar" then
            local preview = panelR:AddAvatarPreview({
                Headless = settings.Avatar.Headless,
                NoAccessories = settings.Avatar.NoAccessories,
                Korblox = settings.Avatar.Korblox,
                GetCharacter = function() return state._avatarPreviewModel or LocalPlayer.Character end,
                GetAvatarName = function()
                    return state._avatarAppliedNickname or (state._avatarPreviewModel and state._avatarPreviewModel.Name) or LocalPlayer.Name
                end,
                LoadAvatar = function(userId) return state._avatarLoadModel(userId) end,
            })
            state._novaAvatarPreview = preview
            local nickValue, nickTouched = "", false
            panel:AddLabel("AVATAR LOOK", 13)
            local nickBox = panel:AddInput({
                Name = "Nickname",
                Placeholder = "Roblox username",
                Default = "",
                Typing = function(text) nickValue, nickTouched = text, true end,
                Callback = function(text) nickValue, nickTouched = text, true end,
            })
            local function applyFromBox()
                local source = nickTouched and nickValue or (nickBox:Get() or "")
                local nick = source:match("%S+")
                if not nick then
                    state._toast("Avatar: enter a nickname")
                    return
                end
                if state._avatarExtraApply then
                    local accepted, applyError = state._avatarExtraApply(nick, nil, function(ok, err)
                        if not ok then
                            if err ~= "cancelled" then
                                state._toast("Avatar: " .. tostring(err or "apply failed"))
                            end
                        else
                            state._toast("Avatar: applied")
                        end
                    end)
                    if not accepted then
                        state._toast("Avatar: " .. tostring(applyError or "apply failed"))
                    end
                    return
                end
                task.spawn(function()
                    local userId = tonumber(nick)
                    if not userId then
                        local okUser, resolvedId = pcall(function() return Players:GetUserIdFromNameAsync(nick) end)
                        if okUser then userId = tonumber(resolvedId) end
                    end
                    if not userId then
                        state._toast("Avatar: user not found or banned")
                        return
                    end
                    if not state._avatarApply then
                        state._toast("Avatar: engine not initialized")
                        return
                    end
                    local callOk, ok, err = pcall(state._avatarApply, userId, nick)
                    if not callOk then
                        state._toast("Avatar: " .. tostring(ok))
                        return
                    elseif not ok then
                        state._toast("Avatar: " .. tostring(err or "apply failed"))
                        return
                    end
                    pcall(function() preview:SetCharacter(state._avatarPreviewModel or LocalPlayer.Character) end)
                    state._toast("Avatar: applied")
                end)
            end
            panel:AddButton({ Name = "Apply avatar", Primary = true, Callback = applyFromBox })
            panel:AddButton({ Name = "Reset", Callback = function()
                if state._avatarExtraReset then
                    local accepted, resetError = state._avatarExtraReset(function(ok, err)
                        if not ok then
                            state._toast("Avatar: " .. tostring(err or "reset failed"))
                        else
                            state._toast("Avatar: reset")
                        end
                    end)
                    if not accepted then
                        state._toast("Avatar: " .. tostring(resetError or "reset failed"))
                    end
                else
                    state._clearAvatarTarget()
                    if state._avatarPreviewModel then
                        pcall(function() state._avatarPreviewModel:Destroy() end)
                        state._avatarPreviewModel = nil
                    end
                    local extra = state.NovaUI and state.NovaUI.Extra
                    if LocalPlayer.Character and extra and type(extra.SetKorblox) == "function" then
                        pcall(extra.SetKorblox, LocalPlayer.Character, false)
                    end
                    pcall(function() preview:SetCharacter(LocalPlayer.Character) end)
                    state._toast("Avatar: reset")
                end
            end })
            if state._avatarCreateEmoteGrid then state._avatarCreateEmoteGrid(panel) end
            local function syncPreview()
                if state._applyAvatarVisualState then
                    state._applyAvatarVisualState(LocalPlayer.Character)
                end
                preview:SetState({
                    Headless = settings.Avatar.Headless,
                    NoAccessories = settings.Avatar.NoAccessories,
                    Korblox = settings.Avatar.Korblox,
                })
            end
            panel:AddToggle({
                Name = "Headless",
                Default = settings.Avatar.Headless,
                Callback = function(value)
                    settings.Avatar.Headless = value
                    syncPreview()
                    _novaPreviewChanged()
                end,
            })
            panel:AddToggle({
                Name = "Hide Accessories",
                Default = settings.Avatar.NoAccessories,
                Callback = function(value)
                    settings.Avatar.NoAccessories = value
                    syncPreview()
                    _novaPreviewChanged()
                end,
            })
            panel:AddToggle({
                Name = "Korblox Bone (Right Leg)",
                Default = settings.Avatar.Korblox,
                Callback = function(value)
                    settings.Avatar.Korblox = value
                    local extra = state.NovaUI and state.NovaUI.Extra
                    if LocalPlayer.Character and extra and type(extra.SetKorblox) == "function" then
                        local callOk, accepted, setError = pcall(extra.SetKorblox, LocalPlayer.Character, value, function(ok, err)
                            if not ok then state._toast("Avatar: " .. tostring(err or "Korblox failed")) end
                            syncPreview()
                            _novaPreviewChanged()
                        end)
                        if not callOk or not accepted then
                            state._toast("Avatar: " .. tostring(setError or accepted or "Korblox failed"))
                            syncPreview()
                            _novaPreviewChanged()
                        end
                    else
                        syncPreview()
                        _novaPreviewChanged()
                    end
                    if preview.VP and type(preview.VP.SetKorblox) == "function" then
                        pcall(function() preview.VP.SetKorblox(value) end)
                    end
                end,
            })
            syncPreview()
            preview:SetCharacter(state._avatarPreviewModel or LocalPlayer.Character)
        elseif tabName == "Shop" then
            do
    (function()
    local value = tostring("━━━ Buy Now ━━━")
    if value:find("━━━", 1, true) == 1 then
        value = string.upper(value:gsub("━", ""):gsub("^%s+", ""):gsub("%s+$", ""))
    end
    return (panel):AddLabel(value, 13)
end)()
end
 yOff = yOff + 27
            for _, gun in ipairs(state.ShopGuns) do
                do
    (function()
    local callback = function()
                    task.spawn(function()
                        if state._shopBuy and state._shopBuy(gun) then
                            VAVILON_LOG("[Vavilon] Shop: purchased [" .. gun .. "]")
                        else
                            VAVILON_LOG("[Vavilon] Shop: [" .. gun .. "] not found in Ignored.Shop")
                        end
                    end)
                end
    return (panel):AddButton("Buy [" .. gun .. "]", "Secondary", function()
        _playClick()
        if callback then callback() end
        _novaPreviewChanged()
    end)
end)()
end
 yOff = yOff + 37
            end
            do
                do
    (function()
    local callback = function()
                    task.spawn(function()
                        if state._shopBuyAmmo and state._shopBuyAmmo(settings.Shop.AmmoCount) then
                            VAVILON_LOG("[Vavilon] Shop: ammo bought x" .. tostring(settings.Shop.AmmoCount or 2))
                        else
                            VAVILON_LOG("[Vavilon] Shop: no ammo stands found for owned guns")
                        end
                    end)
                end
    return (panel):AddButton("Buy [Ammo] x " .. tostring(settings.Shop.AmmoCount or 2), "Secondary", function()
        _playClick()
        if callback then callback() end
        _novaPreviewChanged()
    end)
end)()
end
 yOff = yOff + 37
            end

            leftYOff = yOff
            panel = panelR
            yOff = 0

            do
    (function()
    local value = tostring("━━━ Auto Buy (restocks after death) ━━━")
    if value:find("━━━", 1, true) == 1 then
        value = string.upper(value:gsub("━", ""):gsub("^%s+", ""):gsub("%s+$", ""))
    end
    return (panel):AddLabel(value, 13)
end)()
end
 yOff = yOff + 27
            do
    (function()
    local callback = function(v)
                settings.Shop.AmmoCount = v
            end
    return (panel):AddSlider("Ammo Buy Count (0 = off)", 0, 10, settings.Shop.AmmoCount, function(value)
        state.Values["shop_ammo_count"] = value
        if callback then callback(value) end
        _novaPreviewChanged()
    end, nil, 1)
end)()
end
 yOff = yOff + 35
            for _, gun in ipairs(state.ShopGuns) do
                do
    (function()
    local control
    local callback = function(v)
                    if v then
                        settings.Shop.Auto[gun] = true
                    else
                        settings.Shop.Auto[gun] = nil
                    end
                end
    local onMode = nil
    control = (panel):AddToggle(gun, settings.Shop.Auto[gun] or false, function(nextValue)
        state.Values["shopauto_" .. gun] = control.Value
        _playClick()
        if callback then callback(control.Value, control.Mode) end
        _novaPreviewChanged()
        if true then _novaRequestRefresh() end
    end, nil, nil, nil, function(value)
        if onMode then onMode(value) end
        _novaPreviewChanged()
        if true then _novaRequestRefresh() end
    end)
    return control
end)()
end
 yOff = yOff + 35
            end
            yOff = yOff + 4
        elseif tabName == "Visuals" then
            do
    (function()
    local value = tostring("━━━ Hit Sounds ━━━")
    if value:find("━━━", 1, true) == 1 then
        value = string.upper(value:gsub("━", ""):gsub("^%s+", ""):gsub("%s+$", ""))
    end
    return (panel):AddLabel(value, 13)
end)()
end
 yOff = yOff + 27
            do
    (function()
    local control
    local callback = function(v) settings.HitSounds.Enabled = v end
    local onMode = nil
    control = (panel):AddToggle("Hit Sounds", settings.HitSounds.Enabled, function(nextValue)
        state.Values["hitsounds_enabled"] = control.Value
        _playClick()
        if callback then callback(control.Value, control.Mode) end
        _novaPreviewChanged()
        if true then _novaRequestRefresh() end
    end, nil, nil, nil, function(value)
        if onMode then onMode(value) end
        _novaPreviewChanged()
        if true then _novaRequestRefresh() end
    end)
    return control
end)()
end
 yOff = yOff + 35
            do
                local _defIdx = 1
                for i, n in ipairs(_hitSoundNames) do
                    if n == settings.HitSounds.Sound then _defIdx = i end
                end
                do
    (function()
    local callback = function(i, v)
                    settings.HitSounds.Sound = v
                end
    return (panel):AddDropdown("Hit Sound", _hitSoundNames, _defIdx, function(index, value)
        _playClick()
        if callback then callback(index, value) end
        _novaPreviewChanged()
    end)
end)()
end
 yOff = yOff + 42
            end
            do
    (function()
    local callback = function(v) settings.HitSounds.Volume = v end
    return (panel):AddSlider("Hit Sound Volume", 0, 10, settings.HitSounds.Volume, function(value)
        state.Values["hitsounds_volume"] = value
        if callback then callback(value) end
        _novaPreviewChanged()
    end, nil, 0.1)
end)()
end
 yOff = yOff + 38

            do
    (function()
    local value = tostring("━━━ Hit Effect ━━━")
    if value:find("━━━", 1, true) == 1 then
        value = string.upper(value:gsub("━", ""):gsub("^%s+", ""):gsub("%s+$", ""))
    end
    return (panel):AddLabel(value, 13)
end)()
end
 yOff = yOff + 27
            do
    (function()
    local control
    local callback = function(v) settings.HitEffect.Enabled = v end
    local onMode = nil
    control = (panel):AddToggle("Hit Effect (highlight)", settings.HitEffect.Enabled, function(nextValue)
        state.Values["hiteffect_enabled"] = control.Value
        _playClick()
        if callback then callback(control.Value, control.Mode) end
        _novaPreviewChanged()
        if true then _novaRequestRefresh() end
    end, nil, nil, nil, function(value)
        if onMode then onMode(value) end
        _novaPreviewChanged()
        if true then _novaRequestRefresh() end
    end)
    return control
end)()
end
 yOff = yOff + 35
            do
    (function()
    local callback = function(v) settings.HitEffect.Time = v end
    return (panel):AddSlider("Hit Effect Time", 0.1, 2, settings.HitEffect.Time, function(value)
        state.Values["hiteffect_time"] = value
        if callback then callback(value) end
        _novaPreviewChanged()
    end, nil, 0.1)
end)()
end
 yOff = yOff + 44
            do
    (function()
    local callback = function(color)
                settings.HitEffect.Color = color
            end
    local control = (panel):AddColorPicker("Hit Effect Color", settings.HitEffect.Color, function(color)
        _playClick()
        if callback then callback(color) end
        _novaPreviewChanged()
    end)
    return control, control.Swatch
end)()
end
 yOff = yOff + 44

            leftYOff = yOff
            panel = panelR
            yOff = 0

            do
    (function()
    local value = tostring("━━━ World Visuals ━━━")
    if value:find("━━━", 1, true) == 1 then
        value = string.upper(value:gsub("━", ""):gsub("^%s+", ""):gsub("%s+$", ""))
    end
    return (panel):AddLabel(value, 13)
end)()
end
 yOff = yOff + 27
            do
    (function()
    local control
    local callback = function(v)
                settings.WorldVisuals.Fullbright = v
                _vis.applyWorldVisuals()
            end
    local onMode = nil
    control = (panel):AddToggle("Fullbright", settings.WorldVisuals.Fullbright, function(nextValue)
        state.Values["world_fb"] = control.Value
        _playClick()
        if callback then callback(control.Value, control.Mode) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end, nil, nil, nil, function(value)
        if onMode then onMode(value) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end)
    return control
end)()
end
 yOff = yOff + 35
            do
    (function()
    local control
    local callback = function(v)
                settings.WorldVisuals.NoShadows = v
                _vis.applyWorldVisuals()
            end
    local onMode = nil
    control = (panel):AddToggle("Disable Shadows (FPS+)", settings.WorldVisuals.NoShadows, function(nextValue)
        state.Values["world_noshadows"] = control.Value
        _playClick()
        if callback then callback(control.Value, control.Mode) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end, nil, nil, nil, function(value)
        if onMode then onMode(value) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end)
    return control
end)()
end
 yOff = yOff + 35
            do
    (function()
    local control
    local callback = function(v)
                settings.WorldVisuals.AmbientEnabled = v
                _vis.applyWorldVisuals()
            end
    local onMode = nil
    control = (panel):AddToggle("Custom Ambient", settings.WorldVisuals.AmbientEnabled, function(nextValue)
        state.Values["world_amb_on"] = control.Value
        _playClick()
        if callback then callback(control.Value, control.Mode) end
        _novaPreviewChanged()
        if true then _novaRequestRefresh() end
    end, nil, nil, nil, function(value)
        if onMode then onMode(value) end
        _novaPreviewChanged()
        if true then _novaRequestRefresh() end
    end)
    return control
end)()
end
 yOff = yOff + 35
            if settings.WorldVisuals.AmbientEnabled then
                do
    (function()
    local callback = function(color)
                    settings.WorldVisuals.AmbientColor = color
                    _vis.applyWorldVisuals()
                end
    local control = (panel):AddColorPicker("Ambient Color", settings.WorldVisuals.AmbientColor, function(color)
        _playClick()
        if callback then callback(color) end
        _novaPreviewChanged()
    end)
    return control, control.Swatch
end)()
end
 yOff = yOff + 44
            end
        elseif tabName == "Misc" then
            do
    (function()
    local value = tostring("━━━ Movement ━━━")
    if value:find("━━━", 1, true) == 1 then
        value = string.upper(value:gsub("━", ""):gsub("^%s+", ""):gsub("%s+$", ""))
    end
    return (panel):AddLabel(value, 13)
end)()
end
 yOff = yOff + 27
            do
    (function()
    local control
    local callback = function(v)
                settings.Speed.Enabled = v
                settings.Speed.Active = v
                if not v then
                    if LocalPlayer.Character then local h = LocalPlayer.Character:FindFirstChild("Humanoid") if h then h.WalkSpeed = 16 end end
                end
            end
    local onMode = nil
    control = (panel):AddToggle("Speed Hack", settings.Speed.Enabled, function(nextValue)
        state.Values["speed_enabled"] = control.Value
        _playClick()
        if callback then callback(control.Value, control.Mode) end
        _novaPreviewChanged()
        if true then _novaRequestRefresh() end
    end, nil, nil, nil, function(value)
        if onMode then onMode(value) end
        _novaPreviewChanged()
        if true then _novaRequestRefresh() end
    end)
    return control
end)()
end
 yOff = yOff + 35
            if settings.Speed.Enabled then
            do
    (function()
    local callback = function(v) settings.Speed.Value = v end
    return (panel):AddSlider("Speed Value", 16, 500, settings.Speed.Value, function(value)
        state.Values["speed_value"] = value
        if callback then callback(value) end
        _novaPreviewChanged()
    end, nil, 1)
end)()
end
 yOff = yOff + 35
            do
    (function()
    local callback = function(v) settings.Speed.Bind = v end
    local control = (panel):AddKeybind("Speed Keybind", settings.Speed.Bind, function(key)
        _playClick()
        if callback then callback(key) end
        _novaPreviewChanged()
    end)
    local startListening = control.StartListening
    local stopListening = control.StopListening
    control.StartListening = function(self)
        _keybindCapture = true
        startListening(self)
    end
    control.StopListening = function(self)
        _keybindCapture = false
        stopListening(self)
    end
    return control
end)()
end
 yOff = yOff + 37
            end
            do
    (function()
    local control
    local callback = function(v)
                settings.Jump.Enabled = v
                settings.Jump.Active = v
                if not v then
                    if LocalPlayer.Character then local h = LocalPlayer.Character:FindFirstChild("Humanoid") if h then h.JumpPower = 50 end end
                end
            end
    local onMode = nil
    control = (panel):AddToggle("Jump Boost", settings.Jump.Enabled, function(nextValue)
        state.Values["jump_enabled"] = control.Value
        _playClick()
        if callback then callback(control.Value, control.Mode) end
        _novaPreviewChanged()
        if true then _novaRequestRefresh() end
    end, nil, nil, nil, function(value)
        if onMode then onMode(value) end
        _novaPreviewChanged()
        if true then _novaRequestRefresh() end
    end)
    return control
end)()
end
 yOff = yOff + 35
            if settings.Jump.Enabled then
            do
    (function()
    local callback = function(v) settings.Jump.Value = v end
    return (panel):AddSlider("Jump Value", 30, 500, settings.Jump.Value, function(value)
        state.Values["jump_value"] = value
        if callback then callback(value) end
        _novaPreviewChanged()
    end, nil, 1)
end)()
end
 yOff = yOff + 35
            do
    (function()
    local callback = function(v) settings.Jump.Bind = v end
    local control = (panel):AddKeybind("Jump Keybind", settings.Jump.Bind, function(key)
        _playClick()
        if callback then callback(key) end
        _novaPreviewChanged()
    end)
    local startListening = control.StartListening
    local stopListening = control.StopListening
    control.StartListening = function(self)
        _keybindCapture = true
        startListening(self)
    end
    control.StopListening = function(self)
        _keybindCapture = false
        stopListening(self)
    end
    return control
end)()
end
 yOff = yOff + 37
            end
            do
    (function()
    local control
    local callback = function(v) settings.Spider.Enabled = v end
    local onMode = nil
    control = (panel):AddToggle("Spider Jump", settings.Spider.Enabled, function(nextValue)
        state.Values["spider_enabled"] = control.Value
        _playClick()
        if callback then callback(control.Value, control.Mode) end
        _novaPreviewChanged()
        if true then _novaRequestRefresh() end
    end, nil, nil, nil, function(value)
        if onMode then onMode(value) end
        _novaPreviewChanged()
        if true then _novaRequestRefresh() end
    end)
    return control
end)()
end
 yOff = yOff + 35
            if settings.Spider.Enabled then
            do
    (function()
    local callback = function(v) settings.Spider.Value = v end
    return (panel):AddSlider("Spider Power", 30, 150, settings.Spider.Value, function(value)
        state.Values["spider_power"] = value
        if callback then callback(value) end
        _novaPreviewChanged()
    end, nil, 1)
end)()
end
 yOff = yOff + 35
            do
    (function()
    local callback = function(v) settings.Spider.Bind = v end
    local control = (panel):AddKeybind("Spider Bind", settings.Spider.Bind, function(key)
        _playClick()
        if callback then callback(key) end
        _novaPreviewChanged()
    end)
    local startListening = control.StartListening
    local stopListening = control.StopListening
    control.StartListening = function(self)
        _keybindCapture = true
        startListening(self)
    end
    control.StopListening = function(self)
        _keybindCapture = false
        stopListening(self)
    end
    return control
end)()
end
 yOff = yOff + 42
            end
            do
    (function()
    local control
    local callback = function(v)
                settings.Fly.Enabled = v
                if not v then settings.Fly.Active = false end
            end
    local onMode = nil
    control = (panel):AddToggle("Fly", settings.Fly.Enabled, function(nextValue)
        state.Values["fly_enabled"] = control.Value
        _playClick()
        if callback then callback(control.Value, control.Mode) end
        _novaPreviewChanged()
        if true then _novaRequestRefresh() end
    end, nil, nil, nil, function(value)
        if onMode then onMode(value) end
        _novaPreviewChanged()
        if true then _novaRequestRefresh() end
    end)
    return control
end)()
end
 yOff = yOff + 35
            if settings.Fly.Enabled then
            do
    (function()
    local callback = function(v) settings.Fly.Speed = v end
    return (panel):AddSlider("Fly Speed", 10, 300, settings.Fly.Speed, function(value)
        state.Values["fly_speed"] = value
        if callback then callback(value) end
        _novaPreviewChanged()
    end, nil, 1)
end)()
end
 yOff = yOff + 35
            do
    (function()
    local callback = function(v) settings.Fly.Bind = v end
    local control = (panel):AddKeybind("Fly Keybind", settings.Fly.Bind, function(key)
        _playClick()
        if callback then callback(key) end
        _novaPreviewChanged()
    end)
    local startListening = control.StartListening
    local stopListening = control.StopListening
    control.StartListening = function(self)
        _keybindCapture = true
        startListening(self)
    end
    control.StopListening = function(self)
        _keybindCapture = false
        stopListening(self)
    end
    return control
end)()
end
 yOff = yOff + 42
            end

            leftYOff = yOff
            panel = panelR
            yOff = 0

            -- v495: Anti Stomp is hidden in HC - HC ignores the reset
            -- packets, it only works in Da Hood
            if state.GameProfile ~= "HoodCustoms" and not (state._isCopy and state._siStatic and not state._copyHas.stomp) then
            do
    (function()
    local value = tostring("━━━ Anti Stomp ━━━")
    if value:find("━━━", 1, true) == 1 then
        value = string.upper(value:gsub("━", ""):gsub("^%s+", ""):gsub("%s+$", ""))
    end
    return (panel):AddLabel(value, 13)
end)()
end
 yOff = yOff + 27
            do
    (function()
    local control
    local callback = function(v)
                settings.AntiStomp.Enabled = v
            end
    local onMode = nil
    control = (panel):AddToggle("Anti Stomp", settings.AntiStomp.Enabled, function(nextValue)
        state.Values["antistomp_enabled"] = control.Value
        _playClick()
        if callback then callback(control.Value, control.Mode) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end, nil, nil, nil, function(value)
        if onMode then onMode(value) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end)
    return control
end)()
end
 yOff = yOff + 35
            end

            do
    (function()
    local value = tostring("━━━ Extra ━━━")
    if value:find("━━━", 1, true) == 1 then
        value = string.upper(value:gsub("━", ""):gsub("^%s+", ""):gsub("%s+$", ""))
    end
    return (panel):AddLabel(value, 13)
end)()
end
 yOff = yOff + 27
            do
    (function()
    local control
    local callback = function(v) settings.Misc.InfJump = v end
    local onMode = nil
    control = (panel):AddToggle("Infinite Jump", settings.Misc.InfJump, function(nextValue)
        state.Values["misc_infjump"] = control.Value
        _playClick()
        if callback then callback(control.Value, control.Mode) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end, nil, nil, nil, function(value)
        if onMode then onMode(value) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end)
    return control
end)()
end
 yOff = yOff + 35

            do
    (function()
    local value = tostring("━━━ Utilities ━━━")
    if value:find("━━━", 1, true) == 1 then
        value = string.upper(value:gsub("━", ""):gsub("^%s+", ""):gsub("%s+$", ""))
    end
    return (panel):AddLabel(value, 13)
end)()
end
 yOff = yOff + 27
            do
    (function()
    local control
    local callback = function(v) settings.Misc.ClickTP = v end
    local onMode = nil
    control = (panel):AddToggle("Click TP (teleport to aim point)", settings.Misc.ClickTP, function(nextValue)
        state.Values["misc_clicktp"] = control.Value
        _playClick()
        if callback then callback(control.Value, control.Mode) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end, nil, nil, nil, function(value)
        if onMode then onMode(value) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end)
    return control
end)()
end
 yOff = yOff + 35
            do
    (function()
    local callback = function(v) settings.Misc.ClickTPBind = v end
    local control = (panel):AddKeybind("Click TP Keybind", settings.Misc.ClickTPBind, function(key)
        _playClick()
        if callback then callback(key) end
        _novaPreviewChanged()
    end)
    local startListening = control.StartListening
    local stopListening = control.StopListening
    control.StartListening = function(self)
        _keybindCapture = true
        startListening(self)
    end
    control.StopListening = function(self)
        _keybindCapture = false
        stopListening(self)
    end
    return control
end)()
end
 yOff = yOff + 37
            do
    (function()
    local control
    local callback = function(v) settings.Misc.NoClip = v settings.Misc.NoClipActive = v end
    local onMode = nil
    control = (panel):AddToggle("No Clip", settings.Misc.NoClip, function(nextValue)
        state.Values["misc_noclip"] = control.Value
        _playClick()
        if callback then callback(control.Value, control.Mode) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end, nil, nil, nil, function(value)
        if onMode then onMode(value) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end)
    return control
end)()
end
 yOff = yOff + 35
            do
    (function()
    local callback = function(v) settings.Misc.NoClipBind = v end
    local control = (panel):AddKeybind("No Clip Keybind", settings.Misc.NoClipBind, function(key)
        _playClick()
        if callback then callback(key) end
        _novaPreviewChanged()
    end)
    local startListening = control.StartListening
    local stopListening = control.StopListening
    control.StartListening = function(self)
        _keybindCapture = true
        startListening(self)
    end
    control.StopListening = function(self)
        _keybindCapture = false
        stopListening(self)
    end
    return control
end)()
end
 yOff = yOff + 37
            -- v203: keybinds HUD (compact overlay while the menu is hidden)
            do
    (function()
    local control
    local callback = function(v) settings.Misc.KeybindsHUD = v end
    local onMode = nil
    control = (panel):AddToggle("Keybinds HUD", settings.Misc.KeybindsHUD ~= false, function(nextValue)
        state.Values["misc_keybindshud"] = control.Value
        _playClick()
        if callback then callback(control.Value, control.Mode) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end, nil, nil, nil, function(value)
        if onMode then onMode(value) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end)
    return control
end)()
end
 yOff = yOff + 35

        elseif tabName == "ESP" then
            -- v458: the whole on-screen visual-aid pack lives here now -
            -- ESP (moved out of Misc) + the damage indicator system
            do
    (function()
    local value = tostring("━━━ ESP ━━━")
    if value:find("━━━", 1, true) == 1 then
        value = string.upper(value:gsub("━", ""):gsub("^%s+", ""):gsub("%s+$", ""))
    end
    return (panel):AddLabel(value, 13)
end)()
end
 yOff = yOff + 27
            do
    (function()
    local control
    local callback = function(v)
                settings.ESP.Enabled = v
                settings.ESP.Active = v
                if state._espSyncRender then state._espSyncRender() end
            end
    local onMode = nil
    control = (panel):AddToggle("ESP", settings.ESP.Enabled, function(nextValue)
        state.Values["esp_enabled"] = control.Value
        _playClick()
        if callback then callback(control.Value, control.Mode) end
        _novaPreviewChanged()
        if true then _novaRequestRefresh() end
    end, nil, nil, nil, function(value)
        if onMode then onMode(value) end
        _novaPreviewChanged()
        if true then _novaRequestRefresh() end
    end)
    return control
end)()
end
 yOff = yOff + 35
            if settings.ESP.Enabled then
            do
    (function()
    local control
    local callback = function(v) settings.ESP.Box = v end
    local onMode = nil
    control = (panel):AddToggle("ESP Boxes", settings.ESP.Box, function(nextValue)
        state.Values["esp_box"] = control.Value
        _playClick()
        if callback then callback(control.Value, control.Mode) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end, nil, nil, nil, function(value)
        if onMode then onMode(value) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end)
    return control
end)()
end
 yOff = yOff + 35
            do
    (function()
    local control
    local callback = function(v) settings.ESP.Name = v end
    local onMode = nil
    control = (panel):AddToggle("ESP Names", settings.ESP.Name, function(nextValue)
        state.Values["esp_name"] = control.Value
        _playClick()
        if callback then callback(control.Value, control.Mode) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end, nil, nil, nil, function(value)
        if onMode then onMode(value) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end)
    return control
end)()
end
 yOff = yOff + 35
            do
    (function()
    local control
    local callback = function(v) settings.ESP.Health = v end
    local onMode = nil
    control = (panel):AddToggle("ESP Health", settings.ESP.Health, function(nextValue)
        state.Values["esp_health"] = control.Value
        _playClick()
        if callback then callback(control.Value, control.Mode) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end, nil, nil, nil, function(value)
        if onMode then onMode(value) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end)
    return control
end)()
end
 yOff = yOff + 35
            if state.GameProfile ~= "HoodCustoms" then do
    (function()
    local control
    local callback = function(v) settings.ESP.Armor = v end
    local onMode = nil
    control = (panel):AddToggle("ESP Armor", settings.ESP.Armor, function(nextValue)
        state.Values["esp_armor"] = control.Value
        _playClick()
        if callback then callback(control.Value, control.Mode) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end, nil, nil, nil, function(value)
        if onMode then onMode(value) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end)
    return control
end)()
end
 yOff = yOff + 35 end
            do
    (function()
    local control
    local callback = function(v) settings.ESP.Distance = v end
    local onMode = nil
    control = (panel):AddToggle("ESP Distance", settings.ESP.Distance, function(nextValue)
        state.Values["esp_distance"] = control.Value
        _playClick()
        if callback then callback(control.Value, control.Mode) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end, nil, nil, nil, function(value)
        if onMode then onMode(value) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end)
    return control
end)()
end
 yOff = yOff + 35
            do
    (function()
    local control
    local callback = function(v) settings.ESP.Tracer = v end
    local onMode = nil
    control = (panel):AddToggle("ESP Tracers", settings.ESP.Tracer, function(nextValue)
        state.Values["esp_tracer"] = control.Value
        _playClick()
        if callback then callback(control.Value, control.Mode) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end, nil, nil, nil, function(value)
        if onMode then onMode(value) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end)
    return control
end)()
end
 yOff = yOff + 35
            do
    (function()
    local control
    local callback = function(v) settings.ESP.Look = v end
    local onMode = nil
    control = (panel):AddToggle("ESP Look Line", settings.ESP.Look, function(nextValue)
        state.Values["esp_look"] = control.Value
        _playClick()
        if callback then callback(control.Value, control.Mode) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end, nil, nil, nil, function(value)
        if onMode then onMode(value) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end)
    return control
end)()
end
 yOff = yOff + 35
            do
    (function()
    local control
    local callback = function(v) settings.ESP.Skeleton = v state.EspForceRebuild = true end
    local onMode = nil
    control = (panel):AddToggle("ESP Skeleton (stickman)", settings.ESP.Skeleton, function(nextValue)
        state.Values["esp_skeleton"] = control.Value
        _playClick()
        if callback then callback(control.Value, control.Mode) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end, nil, nil, nil, function(value)
        if onMode then onMode(value) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end)
    return control
end)()
end
 yOff = yOff + 35
            do
    (function()
    local control
    local callback = function(v) settings.ESP.HeadDot = v end
    local onMode = nil
    control = (panel):AddToggle("ESP Head Dot", settings.ESP.HeadDot, function(nextValue)
        state.Values["esp_headdot"] = control.Value
        _playClick()
        if callback then callback(control.Value, control.Mode) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end, nil, nil, nil, function(value)
        if onMode then onMode(value) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end)
    return control
end)()
end
 yOff = yOff + 38
            do
    (function()
    local control
    local callback = function(v)
                settings.ESP.ForceFrames = v
                state.ESPDrawApi = nil
                state.EspForceRebuild = true
            end
    local onMode = nil
    control = (panel):AddToggle("Force Frame ESP (use if nothing renders)", settings.ESP.ForceFrames, function(nextValue)
        state.Values["esp_forceframes"] = control.Value
        _playClick()
        if callback then callback(control.Value, control.Mode) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end, nil, nil, nil, function(value)
        if onMode then onMode(value) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end)
    return control
end)()
end
 yOff = yOff + 38
            do
    (function()
    local callback = function(v)
                settings.ESP.RenderDist = v
            end
    return (panel):AddSlider("ESP Render Distance", 25, 100000, settings.ESP.RenderDist, function(value)
        state.Values["esp_rendist"] = value
        if callback then callback(value) end
        _novaPreviewChanged()
    end, nil, 5)
end)()
end
 yOff = yOff + 42
            do
    (function()
    local callback = function(color)
                settings.ESP.Color = color
            end
    local control = (panel):AddColorPicker("ESP Color", settings.ESP.Color, function(color)
        _playClick()
        if callback then callback(color) end
        _novaPreviewChanged()
    end)
    return control, control.Swatch
end)()
end
 yOff = yOff + 44
            do
    (function()
    local callback = function(color)
                settings.ESP.ModColor = color
            end
    local control = (panel):AddColorPicker("Mod ESP Color", settings.ESP.ModColor, function(color)
        _playClick()
        if callback then callback(color) end
        _novaPreviewChanged()
    end)
    return control, control.Swatch
end)()
end
 yOff = yOff + 44
            end

            leftYOff = yOff
            panel = panelR
            yOff = 0

            do
    (function()
    local value = tostring("━━━ Damage Indicator ━━━")
    if value:find("━━━", 1, true) == 1 then
        value = string.upper(value:gsub("━", ""):gsub("^%s+", ""):gsub("%s+$", ""))
    end
    return (panel):AddLabel(value, 13)
end)()
end
 yOff = yOff + 27
            do
    (function()
    local control
    local callback = function(v) settings.ESP.DmgNumbers = v end
    local onMode = nil
    control = (panel):AddToggle("Damage Numbers (on enemies)", settings.ESP.DmgNumbers, function(nextValue)
        state.Values["esp_dmgnum"] = control.Value
        _playClick()
        if callback then callback(control.Value, control.Mode) end
        _novaPreviewChanged()
        if true then _novaRequestRefresh() end
    end, nil, nil, nil, function(value)
        if onMode then onMode(value) end
        _novaPreviewChanged()
        if true then _novaRequestRefresh() end
    end)
    return control
end)()
end
 yOff = yOff + 35
            do
    (function()
    local callback = function(color)
                settings.ESP.DmgColor = color
            end
    local control = (panel):AddColorPicker("Damage Number Color", settings.ESP.DmgColor, function(color)
        _playClick()
        if callback then callback(color) end
        _novaPreviewChanged()
    end)
    return control, control.Swatch
end)()
end
 yOff = yOff + 44
            do
    (function()
    local value = tostring("Incoming damage feed (damage taken by you):")
    if value:find("━━━", 1, true) == 1 then
        value = string.upper(value:gsub("━", ""):gsub("^%s+", ""):gsub("%s+$", ""))
    end
    return (panel):AddLabel(value, 13)
end)()
end
 yOff = yOff + 22
            do
    (function()
    local control
    local callback = function(v) settings.Misc.DamageFeed = v end
    local onMode = nil
    control = (panel):AddToggle("Damage Indicator", settings.Misc.DamageFeed ~= false, function(nextValue)
        state.Values["misc_damagefeed"] = control.Value
        _playClick()
        if callback then callback(control.Value, control.Mode) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end, nil, nil, nil, function(value)
        if onMode then onMode(value) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end)
    return control
end)()
end
 yOff = yOff + 35

        elseif tabName == "Whitelist" then
            panel:AddLabel("Moderators are detected automatically. Reaper eyes turn red while staff is present.", 12)
            local function tgtTagName(v)
                if state._isWhitelisted(v) then return "Whitelist" end
                local priority = state._isPriority(v)
                local autoTarget = state._isAutoTarget(v)
                if priority and autoTarget then return "Priority + Auto" end
                if priority then return "Priority" end
                if autoTarget then return "Auto Target" end
                return "None"
            end
            local function tgtSelectedIndex(v)
                if state._isWhitelisted(v) then return 2 end
                if state._isPriority(v) then return 3 end
                if state._isAutoTarget(v) then return 4 end
                return 1
            end
            local tgtRebuild
            local tgtSearch = panel:AddTextBox("Search players", "", nil)
            local tgtHolder = panel:AddScrollingList(240)
            tgtRebuild = function()
                if not tgtHolder.Parent then return end
                local selectedPlayerId = panel._selectedPlayerId
                if not (selectedPlayerId and state._tgtSel and state._tgtSel[selectedPlayerId]) then
                    selectedPlayerId = nil
                    for userId in pairs(state._tgtSel or {}) do
                        selectedPlayerId = userId
                        break
                    end
                end
                state._tgtSel = state._tgtSel or {}
                panel._selectedPlayerId = selectedPlayerId
                for _, child in ipairs(tgtHolder:GetChildren()) do child:Destroy() end
                local filter = string.lower(tgtSearch.Text or "")
                local players = {}
                for _, player in ipairs(services.Players:GetPlayers()) do
                    if player ~= LocalPlayer and (filter == "" or string.find(string.lower(player.Name), filter, 1, true) or string.find(string.lower(player.DisplayName), filter, 1, true)) then
                        table.insert(players, player)
                    end
                end
                table.sort(players, function(a, b) return a.Name:lower() < b.Name:lower() end)
                if #players == 0 then
                    panel:AddLabel(filter ~= "" and "No players match the search." or "No other players in the server.", 12, nil, tgtHolder)
                end
                for index, player in ipairs(players) do
                    local tagName = tgtTagName(player)
                    local row = panel:AddPlayerRow(player.Name, { "None", "Whitelist", "Priority", "Auto Target" }, tgtSelectedIndex(player), function()
                        _playClick()
                        state._tgtSel = state._tgtSel or {}
                        if state._tgtSel[player.UserId] then
                            state._tgtSel[player.UserId] = nil
                            if panel._selectedPlayerId == player.UserId then
                                panel._selectedPlayerId = nil
                            end
                        else
                            state._tgtSel[player.UserId] = true
                            panel._selectedPlayerId = player.UserId
                        end
                        tgtRebuild()
                    end, function(_, mode)
                        if mode == "Whitelist" then
                            if state._isWhitelisted(player) then
                                state._setPlayerTag(player, "None")
                            else
                                state._setPlayerTag(player, "Whitelist")
                            end
                        elseif mode == "Priority" then
                            if state._isPriority(player) then
                                state._setPlayerPriority(player, false)
                            else
                                state._setPlayerTag(player, "Priority")
                            end
                        elseif mode == "Auto Target" then
                            if state._isAutoTarget(player) then
                                state._setPlayerAutoTarget(player, false)
                            else
                                state._setPlayerTag(player, "Auto Target")
                            end
                        else
                            state._setPlayerTag(player, "None")
                        end
                        _clearAutoTargetPlayer(player)
                        if state._isAutoTarget(player) then
                            state._atTagAt = state._atTagAt or {}
                            state._atTagAt[player.UserId] = os.clock()
                        end
                        tgtRebuild()
                    end, player, tgtHolder)
                    row.MultiSelect = true
                    row.Frame.Position = UDim2.fromOffset(0, (index - 1) * 36)
                    local activeModes = {}
                    if state._isWhitelisted(player) then activeModes.Whitelist = true end
                    if state._isPriority(player) then activeModes.Priority = true end
                    if state._isAutoTarget(player) then activeModes["Auto Target"] = true end
                    row:SetStatusText(tagName)
                    row:SetActiveModes(activeModes)
                    row:SetBaseBackground(Color3.fromRGB(14, 16, 22))
                    if row.TagButton then
                        local statusColor = Color3.fromRGB(110, 120, 140)
                        if state._isWhitelisted(player) then
                            statusColor = Color3.fromRGB(107, 163, 139)
                        elseif state._isPriority(player) then
                            statusColor = Color3.fromRGB(158, 176, 204)
                        elseif state._isAutoTarget(player) then
                            statusColor = Color3.fromRGB(201, 74, 90)
                        end
                        row.TagButton.TextColor3 = statusColor
                    end
                    if state._tgtSel[player.UserId] then row:SetSelected(true) end
                    tgtHolder.CanvasSize = UDim2.fromOffset(0, math.max(1, #players) * 36 + 12)
                end
            end
            tgtSearch:GetPropertyChangedSignal("Text"):Connect(function()
                if tgtRebuild then tgtRebuild() end
            end)
            tgtRebuild()
            if state._tgtListConns then
                for _, connection in ipairs(state._tgtListConns) do pcall(function() connection:Disconnect() end) end
            end
            local function refreshPlayers()
                if tgtHolder.Parent then tgtRebuild() end
            end
            state._tgtListConns = {
                services.Players.PlayerAdded:Connect(function() task.defer(refreshPlayers) end),
                services.Players.PlayerRemoving:Connect(function() task.defer(refreshPlayers) end),
            }

            local dockCard = page:AddCard("AUTO TARGET", "full")
            local function syncDock()
                if not state._atDockBtns then return end
                for _, entry in ipairs(state._atDockBtns) do
                    if entry.btn and entry.btn.Parent and entry.getTxt then entry.btn.Text = entry.getTxt() end
                end
            end
            local function selectedPlayers()
                local result = {}
                for _, player in ipairs(services.Players:GetPlayers()) do
                    if state._tgtSel and state._tgtSel[player.UserId] then table.insert(result, player) end
                end
                return result
            end
            local function dockButton(text, callback)
                return dockCard:AddButton(text, "Secondary", function()
                    _playClick()
                    callback()
                    syncDock()
                end)
            end
            local spectateButton = dockButton("Spectate", function()
                if _spectate.player then
                    _spectateStop()
                else
                    local selected = selectedPlayers()
                    if #selected > 0 then _spectateStart(selected[1]) end
                end
            end)
            state._spectateBtn = spectateButton
            state._atDockBtns = {}
            local autoTargetButton = dockButton("Auto Target", function()
                settings.AutoTarget.Enabled = not settings.AutoTarget.Enabled
                if settings.AutoTarget.Enabled then
                    for _, player in ipairs(selectedPlayers()) do
                        if not state._isWhitelisted(player) then
                            state._setPlayerTag(player, "Auto Target")
                            state._atTagAt = state._atTagAt or {}
                            state._atTagAt[player.UserId] = os.clock()
                        end
                    end
                else
                    _strafeTarget = nil
                    state._atActivePlr = nil
                    state._atCamPlr = nil
                    state._hcAutoTarget = nil
                    state._triggerPart = nil
                    state._triggerScanAt = 0
                    state._atStomp = false
                    state._atAimOn = false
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
            table.insert(state._atDockBtns, {
                btn = autoTargetButton,
                getTxt = function() return "Auto Target: " .. (settings.AutoTarget.Enabled and "ON" or "OFF") end,
            })
            local function atButton(getText, callback)
                local button = dockButton(getText(), callback)
                table.insert(state._atDockBtns, { btn = button, getTxt = getText })
                return button
            end
            atButton(function()
                return "Kill Shooters: " .. (settings.AutoTarget.Retaliate ~= false and "ON" or "OFF")
            end, function()
                settings.AutoTarget.Retaliate = not (settings.AutoTarget.Retaliate ~= false)
            end)
            atButton(function()
                return "Wait Respawn: " .. (settings.AutoTarget.VoidHold ~= false and "ON" or "OFF")
            end, function()
                settings.AutoTarget.VoidHold = not (settings.AutoTarget.VoidHold ~= false)
            end)
            local gunList = {}
            local function rebuildGuns()
                gunList = {}
                local seen = {}
                local backpack = LocalPlayer:FindFirstChildOfClass("Backpack")
                local character = LocalPlayer.Character
                local function addGun(tool)
                    if tool:IsA("Tool") and not seen[tool.Name] and state._isGunTool(tool) then
                        seen[tool.Name] = true
                        table.insert(gunList, tool.Name)
                    end
                end
                if backpack then for _, tool in ipairs(backpack:GetChildren()) do addGun(tool) end end
                if character then for _, tool in ipairs(character:GetChildren()) do addGun(tool) end end
            end
            rebuildGuns()
            atButton(function()
                return "Gun: " .. (settings.AutoTarget.Gun ~= "" and settings.AutoTarget.Gun or "Select")
            end, function()
                rebuildGuns()
                if #gunList == 0 then
                    settings.AutoTarget.Gun = ""
                    return
                end
                if settings.AutoTarget.Gun == "" or not table.find(gunList, settings.AutoTarget.Gun) then
                    settings.AutoTarget.Gun = gunList[1]
                    return
                end
                local current = table.find(gunList, settings.AutoTarget.Gun) or 0
                settings.AutoTarget.Gun = gunList[(current % #gunList) + 1]
            end)
            atButton(function()
                return "Auto Reload: " .. (settings.AutoTarget.AutoReload ~= false and "ON" or "OFF")
            end, function()
                settings.AutoTarget.AutoReload = not (settings.AutoTarget.AutoReload ~= false)
            end)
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
            do
    (function()
    local value = tostring("━━━ Dance ━━━")
    if value:find("━━━", 1, true) == 1 then
        value = string.upper(value:gsub("━", ""):gsub("^%s+", ""):gsub("%s+$", ""))
    end
    return (panel):AddLabel(value, 13)
end)()
end
 yOff = yOff + 27
            _anStatus = panel:AddLabel("", 12)
            yOff = yOff + 36
            -- v451: cysense layout - ONE Play checkbox, no Play button: with
            -- Play ON a click on any dance in the list plays / switches it
            -- instantly, unchecking stops the dance. Stop stays as a button
            do
    (function()
    local control
    local callback = function(v)
                settings.Animations = settings.Animations or {}
                settings.Animations.InstantPlay = v
                if not v then _anStop() end
            end
    local onMode = nil
    control = (panel):AddToggle("Play", (settings.Animations and settings.Animations.InstantPlay) or false, function(nextValue)
        state.Values["anims_instant"] = control.Value
        _playClick()
        if callback then callback(control.Value, control.Mode) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end, nil, nil, nil, function(value)
        if onMode then onMode(value) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end)
    return control
end)()
end
 yOff = yOff + 35
            do
    (function()
    local callback = function() _anStop() end
    return (panel):AddButton("Stop", "Secondary", function()
        _playClick()
        if callback then callback() end
        _novaPreviewChanged()
    end)
end)()
end

            yOff = yOff + 36
            -- v405: Dance Speed - 0.25 slows the dance 4x, 2 speeds it up
            do
    (function()
    local callback = function(v)
                settings.Animations = settings.Animations or {}
                settings.Animations.Speed = v
                if state._animTrack then
                    pcall(function() state._animTrack:AdjustSpeed(v) end)
                    pcall(function() state._animTrack.PlaybackSpeed = v end)
                end            end
    return (panel):AddSlider("Dance Speed", 0.25, 2, (settings.Animations and settings.Animations.Speed) or 1, function(value)
        state.Values["anims_speed"] = value
        if callback then callback(value) end
        _novaPreviewChanged()
    end, nil, 0.05)
end)()
end
 yOff = yOff + 38
            do
    (function()
    local value = tostring("━━━ Dances ━━━")
    if value:find("━━━", 1, true) == 1 then
        value = string.upper(value:gsub("━", ""):gsub("^%s+", ""):gsub("%s+$", ""))
    end
    return (panel):AddLabel(value, 13)
end)()
end
 yOff = yOff + 27
            -- v410: search box + fixed-height scrollable list - the old
            -- absolute rows grew the page by 40px per dance
            local _anRebuild
            local _anSearch = panel:AddTextBox("Search dances", "", nil)
            _anSearch:GetPropertyChangedSignal("Text"):Connect(function()
                if _anRebuild then _anRebuild() end
            end)
            yOff = yOff + 37
            local _anHolder = panel:AddScrollingList(260)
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
                    { "Vavilon 1", 10921258489 },
                    { "Vavilon 2", 10921259953 },
                    { "Vavilon 3", 127750948928504 },
                    { "Vavilon 4", 15609995579 },
                    { "Vavilon 5", 129470135909814 },
                    { "Vavilon 6", 14618196485 },
                    { "Vavilon 7", 10370362157 },
                    { "Vavilon 8", 10713983178 },
                    { "Vavilon 9", 114872820353992 },
                    { "Vavilon 10", 139771007418981 },
                    { "Vavilon 11", 122884053950359 },
                    { "Vavilon 12", 82293338535013 },
                    { "Vavilon 13", 101944868952743 },
                    { "Vavilon 14", 128160283445749 },
                    { "Vavilon 15", 77840765435893 },
                    { "Vavilon 16", 122933004953259 },
                    { "Vavilon 17", 86357978981014 },
                    { "Vavilon 18", 79757971761739 },
                    { "Vavilon 19", 109873544976020 },
                    { "Vavilon 20", 78927657777256 },
                    { "Vavilon 21", 73130892183726 },
                    { "Vavilon 22", 121966805049108 },
                    { "Vavilon 23", 10714340543 },
                    { "Vavilon 24", 139658061151500 },
                    { "Vavilon 25", 85916053135662 },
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
                        local rb
                        state._novaRawCallback = function()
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
                        end
                        rb = panel:AddButton((state._animSelId == d[2] and "●  " or "▶  ") .. d[1], "Secondary", state._novaRawCallback, _anHolder)
                        rb.ZIndex = 10
                        rb.TextTransparency = 0
                        rb.BackgroundTransparency = 0
                        rb.Size = UDim2.new(1, -12, 0, 30)
                        rb.Position = UDim2.new(0, 6, 0, ry)
                        _anRows[#_anRows + 1] = { aid = d[2], name = d[1], btn = rb }
                        ry = ry + 33
                    end
                    end
                end
                if #_anRows == 0 then
                    local emptyLabel = panel:AddLabel((_anList and #_anList == 0) and "Catalog failed to load - save your own ID below." or "No dances match the search.", 12, nil, _anHolder)
                    if emptyLabel then emptyLabel.ZIndex = 10 end
                    ry = ry + 30
                end
                _anHolder.CanvasSize = UDim2.new(0, 0, 0, ry + 12)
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
                    if tostring(d[1]):match("^Vavilon %d+$") and not state._anDeadIds[aid] then
                        local okI, info = pcall(function() return ms:GetProductInfo(d[2]) end)
                        if okI and type(info) == "table" and type(info.Name) == "string" and info.Name ~= "" then
                            d[1] = info.Name
                        end
                        task.wait(0.1)
                    end
                end
                pcall(function() if _anHolder.Parent then _anRebuild() end end)
                if _anStatus then _anStatus.Text = "Vavilon dances renamed to real asset names" end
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
            do
    (function()
    local value = tostring("━━━ My Dances (folder " .. _anDir .. ") ━━━")
    if value:find("━━━", 1, true) == 1 then
        value = string.upper(value:gsub("━", ""):gsub("^%s+", ""):gsub("%s+$", ""))
    end
    return (panel):AddLabel(value, 13)
end)()
end
 yOff = yOff + 27
            if writefile and readfile and makefolder and isfolder then
                -- v451: compact add window - Name and ID share one row
                local nmBox = panel:AddTextBox("Dance name", "", nil)
                local idBox = panel:AddTextBox("Animation ID", "", nil)
                yOff = yOff + 37
                do
                    -- v451: Play ID removed (the Play checkbox covers it);
                    -- Save moved left, a real Clear all saved on the right -
                    -- the old per-row x buttons deleted the WRONG path (root
                    -- folder instead of the game subfolder saves go to), so
                    -- saved names never disappeared
                    local sbid
                    state._novaRawCallback = function()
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
                    end
                    sbid = panel:AddButton("Add", "Secondary", state._novaRawCallback)
                    -- v452: Delete MODE instead of clear-all - press Delete,
                    -- then click dances in the list to remove them one by one
                    local dbid
                    state._novaRawCallback = function()
                        _playClick()
                        state._anDelMode = not state._anDelMode
                        dbid.Text = state._anDelMode and "Delete: ON - click dances in the list" or "Delete"
                        dbid.TextColor3 = state._anDelMode and Color3.fromRGB(201, 74, 90) or themes[state.Current].Text
                        if _anStatus then
                            _anStatus.Text = state._anDelMode and "Delete mode ON - click dances in the list to remove them" or "Delete mode off"
                        end
                    end
                    dbid = panel:AddButton("Delete", "Secondary", state._novaRawCallback)
                end yOff = yOff + 37
            else
                do
    (function()
    local value = tostring("Custom dances need writefile/readfile support in the executor.")
    if value:find("━━━", 1, true) == 1 then
        value = string.upper(value:gsub("━", ""):gsub("^%s+", ""):gsub("%s+$", ""))
    end
    return (panel):AddLabel(value, 13)
end)()
end
 yOff = yOff + 26
            end

        elseif tabName == "Theme" then
            local accentCard = page:AddCard("ACCENT COLOR", 0)
            accentCard:AddAccentPresets(function(name)
                local color = state.NovaUI.Accents[name]
                local themeForAccent = {
                    Violet = "Dark Purple", Ocean = "Dark Blue", Mint = "Dark Green", Sakura = "Dark Pink",
                    Amber = "Dark Orange", Coral = "Dark Red", Lime = "Dark Green", Cyber = "Dark Cyan",
                }
                local themeName = themeForAccent[name]
                if themeName and themes[themeName] then pcall(_applyTheme, themeName) end
                if color then
                    state._novaAccentOverride = color
                    state._novaWindow:SetTheme(_makeNovaTheme(themes[state.Current], color))
                end
            end)
            accentCard:AddColorPicker("Custom Accent Color", (state._novaWindow and state._novaWindow.Accent) or state._novaAccentOverride or themes[state.Current].Accent, function(color)
                state._novaAccentOverride = color
                if state._novaWindow then
                    state._novaWindow:SetTheme(_makeNovaTheme(themes[state.Current], color))
                end
            end)
            panel:AddLabel("Choose a background", 15)
            local backgroundNames = { "None", "Galaxy", "Nebula", "Aurora", "Sunset", "Samurai", "Candy" }
            for _, name in ipairs(backgroundNames) do
                panel:AddButton(name, "Secondary", function()
                    _playClick()
                    settings.Background.Preset = name
                    _applyBackground(name, settings.Background.Custom)
                end)
            end
            do
    (function()
    local value = tostring("━━━ Custom Pictures ━━━")
    if value:find("━━━", 1, true) == 1 then
        value = string.upper(value:gsub("━", ""):gsub("^%s+", ""):gsub("%s+$", ""))
    end
    return (panel):AddLabel(value, 13)
end)()
end

            yOff = yOff + 27
            pcall(function()
                if makefolder and isfolder and not isfolder("vavilon_bg") then makefolder("vavilon_bg") end
            end)
            local backgroundFiles, seenBackground = {}, {}
            local function scanBackgroundDirectory(directory)
                if not listfiles then return end
                local ok, files = pcall(listfiles, directory)
                if not ok or type(files) ~= "table" then return end
                for _, file in ipairs(files) do
                    local normalized = tostring(file):gsub("\\", "/")
                    local extension = normalized:lower():match("%.([%w]+)$")
                    if (extension == "png" or extension == "jpg" or extension == "jpeg" or extension == "webp") and not seenBackground[normalized] then
                        seenBackground[normalized] = true
                        table.insert(backgroundFiles, normalized)
                    end
                end
            end
            scanBackgroundDirectory("vavilon_bg")
            scanBackgroundDirectory("")
            scanBackgroundDirectory("workspace/vavilon_bg")
            scanBackgroundDirectory("workspace")
            local getAsset = getcustomasset or getsynasset
            if #backgroundFiles == 0 then
                do
    (function()
    local value = tostring("Put .png/.jpg pictures into workspace or workspace/vavilon_bg, then reopen this tab.")
    if value:find("━━━", 1, true) == 1 then
        value = string.upper(value:gsub("━", ""):gsub("^%s+", ""):gsub("%s+$", ""))
    end
    return (panel):AddLabel(value, 13)
end)()
end

            elseif not getAsset then
                do
    (function()
    local value = tostring("Your executor has no getcustomasset - custom pictures unavailable.")
    if value:find("━━━", 1, true) == 1 then
        value = string.upper(value:gsub("━", ""):gsub("^%s+", ""):gsub("%s+$", ""))
    end
    return (panel):AddLabel(value, 13)
end)()
end

            else
                for _, file in ipairs(backgroundFiles) do
                    local fileName = tostring(file):match("[^/\\]+$") or tostring(file)
                    do
    (function()
    local callback = function()
                        settings.Background.Preset = "Custom"
                        settings.Background.Custom = file
                        _applyBackground("Custom", file)
                    end
    return (panel):AddButton(fileName, "Secondary", function()
        _playClick()
        if callback then callback() end
        _novaPreviewChanged()
    end)
end)()
end

                    yOff = yOff + 35
                end
            end
        elseif tabName == "Configs" then
            local configBox = panel:AddInput({
                Name = "Config name",
                Default = state.LastConfig or "",
                Placeholder = "Config name",
                MaxLength = 64,
            })
            local function currentName()
                return (configBox:Get() or ""):match("^%s*(.-)%s*$")
            end
            local configRows = {}
            local function refreshConfigSelection()
                for name, row in pairs(configRows) do
                    local selected = name == state.LastConfig
                    row.BackgroundColor3 = selected and Color3.fromRGB(22, 27, 38) or Color3.fromRGB(14, 16, 22)
                    local stroke = row:FindFirstChild("ConfigStroke")
                    if stroke then
                        stroke.Color = selected and Color3.fromRGB(158, 176, 204) or panel.Window.Theme:Color("Edge")
                        stroke.Thickness = 1
                    end
                    local indicator = row:FindFirstChild("ConfigIndicator")
                    if indicator then
                        indicator.BackgroundColor3 = selected and Color3.fromRGB(158, 176, 204) or Color3.fromRGB(31, 33, 43)
                    end
                    local label = row:FindFirstChild("ConfigLabel")
                    if label then
                        label.TextColor3 = selected and Color3.fromRGB(214, 228, 255) or Color3.fromRGB(110, 120, 140)
                        label.TextStrokeTransparency = 1
                        label.TextSize = 12
                        label.TextScaled = false
                        label.TextTruncate = Enum.TextTruncate.AtEnd
                        label.ZIndex = 3
                    end
                end
            end
            panel:AddButton({
                Name = "Save Config",
                Primary = true,
                Callback = function()
                    local name = currentName()
                    if name == "" then
                        state._toast("Configs: enter a name")
                        return
                    end
                    _saveConfig(name)
                    state.LastConfig = name
                    configBox:Set(name, true)
                    refreshConfigSelection()
                    if state._novaRequestRefresh then state._novaRequestRefresh() end
                end,
            })
            panel:AddButton({
                Name = "Load Config",
                Callback = function()
                    local name = currentName()
                    if name ~= "" then
                        state.LastConfig = name
                        configBox:Set(name, true)
                        _loadConfig(name)
                    end
                end,
            })
            panel:AddButton({
                Name = "Delete Config",
                Callback = function()
                    local name = currentName()
                    if name == "" then return end
                    _deleteConfig(name)
                    if state.LastConfig == name then state.LastConfig = "" end
                    configBox:Set("", true)
                    refreshConfigSelection()
                    if state._novaRequestRefresh then state._novaRequestRefresh() end
                end,
            })
            panel:AddLabel("Saved configs (click to select):", 13)
            local saved = _listSavedConfigs()
            if #saved == 0 then
                panel:AddLabel("No saved configs yet.", 13)
            else
                local list = panel:AddScrollingList(220)
                for index, name in ipairs(saved) do
                    local row = panel:AddButton("", "Secondary", function()
                        state.LastConfig = name
                        configBox:Set(name, true)
                        refreshConfigSelection()
                    end, list)
                    configRows[name] = row
                    row.Position = UDim2.fromOffset(0, (index - 1) * 36)
                    row.Size = UDim2.new(1, 0, 0, 30)
                    row.Text = ""
                    row.TextTransparency = 1
                    row.BackgroundTransparency = 0
                    row.ClipsDescendants = true
                    local stroke = row:FindFirstChildOfClass("UIStroke")
                    if stroke then
                        stroke.Name = "ConfigStroke"
                        stroke.Color = panel.Window.Theme:Color("Edge")
                        stroke.Thickness = 1
                    end
                    local indicator = Instance.new("Frame")
                    indicator.Name = "ConfigIndicator"
                    indicator.BackgroundColor3 = Color3.fromRGB(31, 33, 43)
                    indicator.BorderSizePixel = 0
                    indicator.Position = UDim2.fromOffset(0, 0)
                    indicator.Size = UDim2.new(0, 2, 1, 0)
                    indicator.ZIndex = 2
                    indicator.Parent = row
                    local label = Instance.new("TextLabel")
                    label.Name = "ConfigLabel"
                    label.Text = name
                    label.TextSize = 12
                    label.Font = Enum.Font.Code
                    label.TextColor3 = Color3.fromRGB(110, 120, 140)
                    label.TextStrokeTransparency = 1
                    label.TextScaled = false
                    label.TextTruncate = Enum.TextTruncate.AtEnd
                    label.BackgroundTransparency = 1
                    label.TextXAlignment = Enum.TextXAlignment.Left
                    label.Position = UDim2.fromOffset(10, 0)
                    label.Size = UDim2.new(1, -12, 1, 0)
                    label.ZIndex = 3
                    label.Parent = row
                end
                refreshConfigSelection()
                list.CanvasSize = UDim2.fromOffset(0, #saved * 36 + 12)
            end
            panel:AddButton({
                Name = "Reset Default Config",
                Callback = function()
                    configBox:Set("", true)
                    _resetToDefaults()
                end,
            })
            panel:AddLabel("Use Load Config to apply a saved config.", 13)

        elseif tabName == "Settings" then
            panel:AddLabel("MODERATOR DETECTION", 13)
            panel:AddToggle("Mod Detector", settings.ModDetect.Enabled ~= false, function(value)
                settings.ModDetect.Enabled = value == true
                state.Values["set_moddetect"] = settings.ModDetect.Enabled
                _playClick()
                if not settings.ModDetect.Enabled then
                    for userId in pairs(state._modActive) do
                        state._modActive[userId] = nil
                        state._modRoles[userId] = nil
                    end
                    refreshModeratorEyes()
                else
                    task.spawn(function() pcall(scanModerators) end)
                end
            end)
            panel:AddButton("Test Mod Alert", "Secondary", function()
                _playClick()
                if state._testModAlert then state._testModAlert() end
            end)
            -- v207: keybinds HUD controls (previously Misc-only toggle)
            do
    (function()
    local value = tostring("━━━ Keybinds HUD ━━━")
    if value:find("━━━", 1, true) == 1 then
        value = string.upper(value:gsub("━", ""):gsub("^%s+", ""):gsub("%s+$", ""))
    end
    return (panel):AddLabel(value, 13)
end)()
end
 yOff = yOff + 27
            do
    (function()
    local control
    local callback = function(v) settings.Misc.KeybindsHUD = v end
    local onMode = nil
    control = (panel):AddToggle("Show Keybinds HUD", settings.Misc.KeybindsHUD ~= false, function(nextValue)
        state.Values["set_kbhud"] = control.Value
        _playClick()
        if callback then callback(control.Value, control.Mode) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end, nil, nil, nil, function(value)
        if onMode then onMode(value) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end)
    return control
end)()
end
 yOff = yOff + 35
            do
    (function()
    local control
    local callback = function(v) settings.Misc.KeybindsHUDActive = v end
    local onMode = nil
    control = (panel):AddToggle("Only Active Binds", settings.Misc.KeybindsHUDActive ~= false, function(nextValue)
        state.Values["set_kbhudactive"] = control.Value
        _playClick()
        if callback then callback(control.Value, control.Mode) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end, nil, nil, nil, function(value)
        if onMode then onMode(value) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end)
    return control
end)()
end
 yOff = yOff + 35
            do
    (function()
    local callback = function(v)
        settings.Misc.KeybindsHUDTransparency = v
        if state._kbHudController then state._kbHudController:SetTransparency(v) end
    end
    return (panel):AddSlider("HUD Transparency", 0, 0.9, settings.Misc.KeybindsHUDTransparency or 0, function(value)
        state.Values["set_kbhudtr"] = value
        if callback then callback(value) end
        _novaPreviewChanged()
    end, nil, 0.05)
end)()
end
 yOff = yOff + 42
            -- v281: HUD size slider - same live-apply pattern as transparency
            do
    (function()
    local callback = function(v) settings.Misc.KeybindsHUDScale = v end
    return (panel):AddSlider("HUD Size", 0.7, 2, settings.Misc.KeybindsHUDScale or 0.85, function(value)
        state.Values["set_kbhudsize"] = value
        if callback then callback(value) end
        _novaPreviewChanged()
    end, nil, 0.05)
end)()
end
 yOff = yOff + 42
            -- v300: HUD layout - Row = horizontal line, Tab = vertical top-down list
            do
    (function()
    local callback = function(i, v)
                settings.Misc.KeybindsHUDLayout = v
            end
    return (panel):AddDropdown("HUD Layout", { "Row", "Tab" }, (settings.Misc.KeybindsHUDLayout == "Tab") and 2 or 1, function(index, value)
        _playClick()
        if callback then callback(index, value) end
        _novaPreviewChanged()
    end)
end)()
end
 yOff = yOff + 38
            -- v521: game info. Copies are detected and analyzed automatically.
            do
    (function()
    local value = tostring("Place " .. tostring(game.PlaceId) .. (state._isCopy and "  - Da Hood COPY" or ""))
    if value:find("━━━", 1, true) == 1 then
        value = string.upper(value:gsub("━", ""):gsub("^%s+", ""):gsub("%s+$", ""))
    end
    return (panel):AddLabel(value, 13)
end)()
end

            if state._isCopy then
                do
    (function()
    local callback = function()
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
                end
    return (panel):AddButton("Scan Copy Commands (5s)", "Secondary", function()
        _playClick()
        if callback then callback() end
        _novaPreviewChanged()
    end)
end)()
end
 yOff = yOff + 37
            end

            do
    (function()
    local value = tostring("━━━ UI Click Sounds ━━━")
    if value:find("━━━", 1, true) == 1 then
        value = string.upper(value:gsub("━", ""):gsub("^%s+", ""):gsub("%s+$", ""))
    end
    return (panel):AddLabel(value, 13)
end)()
end
 yOff = yOff + 27
            do
    (function()
    local control
    local callback = function(v)
                settings.UISound.Enabled = v
            end
    local onMode = nil
    control = (panel):AddToggle("Click Sounds", settings.UISound.Enabled, function(nextValue)
        state.Values["uisound_enabled"] = control.Value
        _playClick()
        if callback then callback(control.Value, control.Mode) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end, nil, nil, nil, function(value)
        if onMode then onMode(value) end
        _novaPreviewChanged()
        if nil then _novaRequestRefresh() end
    end)
    return control
end)()
end
 yOff = yOff + 35
            do
    (function()
    local callback = function(i, v)
                settings.UISound.Preset = v
                _playClick()
            end
    return (panel):AddDropdown("Click Sound", _UI_CLICK_SOUND_NAMES, table.find(_UI_CLICK_SOUND_NAMES, settings.UISound.Preset) or 1, function(index, value)
        _playClick()
        if callback then callback(index, value) end
        _novaPreviewChanged()
    end)
end)()
end
 yOff = yOff + 38
            do
    (function()
    local callback = function(v)
                settings.UISound.Volume = v
            end
    return (panel):AddSlider("Click Volume", 0, 1, settings.UISound.Volume, function(value)
        state.Values["uisound_vol"] = value
        if callback then callback(value) end
        _novaPreviewChanged()
    end, nil, 0.05)
end)()
end
 yOff = yOff + 42


            do
    (function()
    local callback = function()
                task.spawn(function()
                    -- v493: Teleport without the player argument errors on most
                    -- executors - pass LocalPlayer and report failures in F9
                    local okR, errR = pcall(function()
                        game:GetService("TeleportService"):Teleport(game.PlaceId, LocalPlayer)
                    end)
                    if not okR then VAVILON_LOG("[Vavilon] Rejoin failed: " .. tostring(errR)) end
                end)
            end
    return (panel):AddButton("Rejoin Server", "Secondary", function()
        _playClick()
        if callback then callback() end
        _novaPreviewChanged()
    end)
end)()
end
 yOff = yOff + 37
            do
    (function()
    local callback = function()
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
            end
    return (panel):AddButton("Server Hop", "Secondary", function()
        _playClick()
        if callback then callback() end
        _novaPreviewChanged()
    end)
end)()
end
 yOff = yOff + 42

            local kill = panel:AddButton("Eject", "Danger", function()
                _playClick()
                _killAll()
            end)
            state.KillBtn = kill
            yOff = yOff + 70
        end

    return panel
end

_applyTheme = function(name)
    local t = themes[name]
    if not t then return end
    state.Current = name
    state._novaAccentOverride = nil
    if state._novaWindow then
        state._novaWindow:SetTheme(_makeNovaTheme(t, t.Accent))
        state._novaWindow.UIScale.Scale = settings.UIScale
    end
    if state._novaWindowRefresh then pcall(state._novaWindowRefresh) end
end

local function _showPage(name)
    if name == "Combat" then name = "Camlock" elseif name == "Rage" then name = "Hitbox" end
    local tab = state._novaTabs and state._novaTabs[name]
    if not tab then return end
    state.CurrentTab = name
    if state._novaWindow then state._novaWindow:SelectTab(tab) end
    if state._novaBuildTab and not (state._novaBuilt and state._novaBuilt[name]) then
        state._novaBuildTab(name)
    end
end
_showPageFn = _showPage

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
    if state._novaWindow then
        pcall(function() state._novaWindow:SetBackground(name, customPath) end)
    end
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
    if state._toast then state._toast("Deleted: " .. (safe or "default"), themes[state.Current].Accent) end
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
        local priorityTags = {}
        local autoTargetTags = {}
        for uid, tg in pairs(state.PlayerTags) do targetTags[tostring(uid)] = tg end
        for uid, enabled in pairs(state.PriorityTags) do
            if enabled then priorityTags[tostring(uid)] = true end
        end
        for uid, enabled in pairs(state.AutoTargetTags) do
            if enabled then autoTargetTags[tostring(uid)] = true end
        end
        local data = {
            Theme = state.Current,
            Accent = col(state._novaWindow and state._novaWindow.Accent or state._novaAccentOverride or themes[state.Current].Accent),
            MenuKey = settings.MenuKey,
            UIScale = settings.UIScale,
            Silent = { Enabled = settings.Silent.Enabled, AutoShoot = settings.Silent.AutoShoot, FOV = settings.Silent.FOV, MaxDist = settings.Silent.MaxDist or 500, Spread = settings.Silent.Spread, HorizontalSpread = settings.Silent.HorizontalSpread, VerticalSpread = settings.Silent.VerticalSpread, HitChance = settings.Silent.HitChance, Wall = settings.Silent.Wall, Knock = settings.Silent.Knock, Live = settings.Silent.Live, AimPart = settings.Silent.AimPart, ShowCircle = settings.Silent.ShowCircle, Mode = settings.Silent.Mode, Active = settings.Silent.Active, Bind = settings.Silent.Bind, Prediction = settings.Silent.Prediction, PredictionEnabled = settings.Silent.PredictionEnabled ~= false, PredictionX = settings.Silent.PredictionX or 1, PredictionY = settings.Silent.PredictionY or 1, PredictionZ = settings.Silent.PredictionZ or 1, AutoPrediction = settings.Silent.AutoPrediction, PriorityOnly = settings.Silent.PriorityOnly, FastLead = settings.Silent.FastLead, VoidTarget = settings.Silent.VoidTarget, Hookless = settings.Silent.Hookless },
            Camlock = {
                Enabled = settings.Camlock.Enabled, Active = settings.Camlock.Active == true, ToggleKey = settings.Camlock.ToggleKey, Mode = settings.Camlock.Mode, AutoToggle = settings.Camlock.AutoToggle,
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
            ModDetect = { Enabled = settings.ModDetect.Enabled, AutoLeave = settings.ModDetect.AutoLeave },
            Sticky = { Enabled = settings.Sticky.Enabled },
            Misc = { InfJump = settings.Misc.InfJump, ClickTP = settings.Misc.ClickTP,
 ClickTPBind = settings.Misc.ClickTPBind, NoClip = settings.Misc.NoClip, NoClipBind = settings.Misc.NoClipBind, ReturnDeath = settings.Misc.ReturnDeath, KeybindsHUD = settings.Misc.KeybindsHUD ~= false, KeybindsHUDActive = settings.Misc.KeybindsHUDActive ~= false, KeybindsHUDTransparency = settings.Misc.KeybindsHUDTransparency, KeybindsHUDScale = settings.Misc.KeybindsHUDScale, KeybindsHUDLayout = settings.Misc.KeybindsHUDLayout or "Row", TabsLayout = settings.Misc.TabsLayout, DamageFeed = settings.Misc.DamageFeed ~= false },
            Sky = { Preset = settings.Sky.Preset, Custom = settings.Sky.Custom },
            Background = { Preset = settings.Background.Preset, Custom = settings.Background.Custom },
            UISound = { Enabled = settings.UISound.Enabled, Preset = settings.UISound.Preset, Volume = settings.UISound.Volume },
            CustomAvatar = { Enabled = settings.CustomAvatar.Enabled, Image = settings.CustomAvatar.Image, Name = settings.CustomAvatar.Name },
            TargetTags = targetTags,
            PriorityTags = priorityTags,
            AutoTargetTags = autoTargetTags,
            ESP = { Enabled = settings.ESP.Enabled, Bind = settings.ESP.Bind, Box = settings.ESP.Box, Name = settings.ESP.Name, Health = settings.ESP.Health, Armor = settings.ESP.Armor, Tracer = settings.ESP.Tracer, Distance = settings.ESP.Distance, Look = settings.ESP.Look, Skeleton = settings.ESP.Skeleton, HeadDot = settings.ESP.HeadDot, RenderDist = settings.ESP.RenderDist, ForceFrames = settings.ESP.ForceFrames, DmgNumbers = settings.ESP.DmgNumbers ~= false, DmgColor = col(settings.ESP.DmgColor), Color = col(settings.ESP.Color) },
            Speed = { Enabled = settings.Speed.Enabled, Value = settings.Speed.Value, Bind = settings.Speed.Bind },
            Jump = { Enabled = settings.Jump.Enabled, Value = settings.Jump.Value, Bind = settings.Jump.Bind },
            Spider = { Enabled = settings.Spider.Enabled, Value = settings.Spider.Value, Bind = settings.Spider.Bind },
            Fly = { Enabled = settings.Fly.Enabled, Speed = settings.Fly.Speed, Bind = settings.Fly.Bind },
            Hitbox = { Enabled = settings.Hitbox.Enabled, HeadSize = settings.Hitbox.HeadSize, Width = settings.Hitbox.Width, Height = settings.Hitbox.Height, Depth = settings.Hitbox.Depth, Transparency = settings.Hitbox.Transparency, Color = col(settings.Hitbox.Color), Targets = settings.Hitbox.Targets or "" },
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
    if state._toast then
        state._toast((_cfgOk and ("Saved: " .. (name and name ~= "" and name or "default")) or ("Save error: " .. tostring(_cfgErr))), themes[state.Current].Accent)
    end
end

_loadConfig = function(name)
    local _cfgPath = _getConfigPath(name)
    local _cfgOk, _cfgErr = pcall(function()
        state._configLoading = true
        state._novaAccentOverride = nil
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
            local normalized
            if typeof(value) == "EnumItem" then
                normalized = value.Name
            elseif type(value) == "string" then
                normalized = value
            elseif type(value) == "number" then
                if value == 0x05 then normalized = "MB4" elseif value == 0x06 then normalized = "MB5" end
            elseif type(value) == "table" then
                if value.kind == "VK" and tonumber(value.code) == 0x05 then
                    normalized = "MB4"
                elseif value.kind == "VK" and tonumber(value.code) == 0x06 then
                    normalized = "MB5"
                else
                    normalized = value.label or value.name
                    if type(normalized) ~= "string" and type(value.code) == "string" then normalized = value.code end
                    if type(normalized) ~= "string" and typeof(value.code) == "EnumItem" then normalized = value.code.Name end
                end
            end
            if type(normalized) == "string" and normalized ~= "" then
                normalized = normalized:match("^Enum%.KeyCode%.(.+)$") or normalized:match("^KeyCode%.(.+)$")
                    or normalized:match("^Enum%.UserInputType%.(.+)$") or normalized:match("^UserInputType%.(.+)$") or normalized
                local loaded = normalized
                if asKeyCode then
                    local ok, keyCode = pcall(function() return Enum.KeyCode[normalized] end)
                    if ok and typeof(keyCode) == "EnumItem" and keyCode.Name == normalized then loaded = keyCode end
                end
                target[key] = loaded
            end
        end
        if data.MenuKey ~= nil then
            loadBind(settings, "MenuKey", data.MenuKey)
            if state._novaWindow then
                state._novaWindow:SetToggleKey(_camGetKeyCode(settings.MenuKey))
            end
        end
        if type(data.UIScale) == "number" then
            settings.UIScale = math.clamp(data.UIScale, 0.8, 2)
            if state._novaWindow then state._novaWindow.UIScale.Scale = settings.UIScale end
        end
        if type(data.Silent) == "table" then
            if data.Silent.AutoShoot ~= nil then settings.Silent.AutoShoot = data.Silent.AutoShoot == true end
            if type(data.Silent.PriorityOnly) == "boolean" then settings.Silent.PriorityOnly = data.Silent.PriorityOnly end
            if type(data.Silent.FOV) == "number" then settings.Silent.FOV = data.Silent.FOV end
            if type(data.Silent.MaxDist) == "number" then settings.Silent.MaxDist = data.Silent.MaxDist > 0 and data.Silent.MaxDist or 500 end
            if type(data.Silent.Spread) == "number" then settings.Silent.Spread = data.Silent.Spread end
            settings.Silent.HorizontalSpread = type(data.Silent.HorizontalSpread) == "number" and data.Silent.HorizontalSpread or settings.Silent.Spread
            settings.Silent.VerticalSpread = type(data.Silent.VerticalSpread) == "number" and data.Silent.VerticalSpread or settings.Silent.Spread
            settings.Silent.HitChance = type(data.Silent.HitChance) == "number" and math.clamp(data.Silent.HitChance, 0, 100) or 100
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
        end
        if type(data.Camlock) == "table" then
            local c = data.Camlock
            if c.Enabled ~= nil then settings.Camlock.Enabled = c.Enabled end
            if c.ToggleKey ~= nil then loadBind(settings.Camlock, "ToggleKey", c.ToggleKey, true) end
            if type(c.Mode) == "string" then settings.Camlock.Mode = c.Mode end
            if c.Active ~= nil then
                settings.Camlock.Active = c.Active == true and settings.Camlock.Enabled == true
            else
                settings.Camlock.Active = settings.Camlock.Enabled == true and settings.Camlock.Mode == "Always" or false
            end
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
            if state._avatarRefreshVisuals then
                pcall(state._avatarRefreshVisuals, LocalPlayer.Character)
            elseif LocalPlayer.Character then
                pcall(function()
                    state._setHeadless(LocalPlayer.Character, settings.Avatar.Headless)
                    state._accSetHidden(LocalPlayer.Character, settings.Avatar.NoAccessories)
                    if state._applyKorblox then state._applyKorblox(LocalPlayer.Character, settings.Avatar.Korblox) end
                end)
            end
        end
        if type(data.AntiStomp) == "table" then
            if data.AntiStomp.Enabled ~= nil then settings.AntiStomp.Enabled = data.AntiStomp.Enabled end
        end
        if type(data.ModDetect) == "table" then
            if data.ModDetect.Enabled ~= nil then settings.ModDetect.Enabled = data.ModDetect.Enabled and true or false end
            if data.ModDetect.AutoLeave ~= nil then settings.ModDetect.AutoLeave = data.ModDetect.AutoLeave and true or false end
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
        end
        if type(data.TargetTags) == "table" or type(data.PriorityTags) == "table" or type(data.AutoTargetTags) == "table" then
            state.PlayerTags = {}
            state.PriorityTags = {}
            state.AutoTargetTags = {}
            if type(data.TargetTags) == "table" then
                for k, tg in pairs(data.TargetTags) do
                    local uid = tonumber(k)
                    if uid then
                        if tg == "whitelist" then
                            state.PlayerTags[uid] = "whitelist"
                        elseif tg == "priority" then
                            state.PriorityTags[uid] = true
                        elseif tg == "autotarget" then
                            state.AutoTargetTags[uid] = true
                        end
                    end
                end
            end
            if type(data.PriorityTags) == "table" then
                for k, enabled in pairs(data.PriorityTags) do
                    local uid = tonumber(k)
                    if uid and enabled then state.PriorityTags[uid] = true end
                end
            end
            if type(data.AutoTargetTags) == "table" then
                for k, enabled in pairs(data.AutoTargetTags) do
                    local uid = tonumber(k)
                    if uid and enabled then state.AutoTargetTags[uid] = true end
                end
            end
            for uid in pairs(state.PlayerTags) do
                if state.PlayerTags[uid] == "whitelist" then
                    state.PriorityTags[uid] = nil
                    state.AutoTargetTags[uid] = nil
                end
            end
            for uid in pairs(state.PriorityTags) do state._syncLegacyPlayerTag(uid) end
            for uid in pairs(state.AutoTargetTags) do state._syncLegacyPlayerTag(uid) end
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
            settings.Hitbox.Width = type(data.Hitbox.Width) == "number" and math.clamp(data.Hitbox.Width, 1, 30) or settings.Hitbox.HeadSize
            settings.Hitbox.Height = type(data.Hitbox.Height) == "number" and math.clamp(data.Hitbox.Height, 1, 30) or settings.Hitbox.HeadSize
            settings.Hitbox.Depth = type(data.Hitbox.Depth) == "number" and math.clamp(data.Hitbox.Depth, 1, 30) or settings.Hitbox.HeadSize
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
        if _Camlock then
            local camlockActive = settings.Camlock.Active == true
            if not settings.Camlock.Enabled or (not camlockActive and settings.Camlock.Mode ~= "Always") then
                _camDisable()
            elseif _Camlock.Active and _camTargetValid(_Camlock.Target) then
                settings.Camlock.Active = true
                state._camlockActive = true
                _Camlock.bind()
            else
                pcall(_camEnable)
            end
        end
        if state._novaWindow then
            local accentColor = themes[state.Current].Accent
            if type(data.Accent) == "table" then
                accentColor = Color3.new(
                    (tonumber(data.Accent.R) or 0) / 255,
                    (tonumber(data.Accent.G) or 0) / 255,
                    (tonumber(data.Accent.B) or 0) / 255
                )
            end
            state._novaAccentOverride = accentColor
            pcall(function()
                state._novaWindow:SetTheme(_makeNovaTheme(themes[state.Current], accentColor))
            end)
        end
    end)
    state._configLoading = false
    -- v472: page rebuild runs OUTSIDE the settings pcall - if the UI fails
    -- here the settings are still applied, and the error is logged instead
    -- of silently making the config look broken
    pcall(function()
        if state._novaRefreshRegistry then
            state._novaRefreshRegistry()
        elseif state.CurrentTab then
            _showPage(state.CurrentTab)
        end
    end)
    if state._novaWindowRefresh then
        pcall(state._novaWindowRefresh, true)
    end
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
    if state._toast then
        state._toast((_cfgOk and ("Loaded: " .. (name and name ~= "" and name or "default")) or ("Load error: " .. tostring(_cfgErr))), themes[state.Current].Accent)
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
    state.PriorityTags = {}
    state.AutoTargetTags = {}
    _clearAllAutoTargetState()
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
            if state._applyKorblox then state._applyKorblox(LocalPlayer.Character, false) end
        end)
    end
    if LocalPlayer.Character then
        pcall(state._restoreCharacterVisibility, LocalPlayer.Character)
    end
    _applySky(settings.Sky.Preset, settings.Sky.Custom)
    pcall(function() _applyBackground(settings.Background.Preset, settings.Background.Custom) end)
    state._novaAccentOverride = nil
    _applyTheme("Dark Purple")
    if _Camlock then _camDisable() end
    pcall(function() if setfpscap then setfpscap(settings.FPS.Cap) end end)
    if _updateFovCircle then _updateFovCircle() end
    if state._novaRefreshRegistry then
        pcall(state._novaRefreshRegistry)
    elseif state.CurrentTab then
        _showPage(state.CurrentTab)
    end
    if state._toast then state._toast("Settings reset to defaults", themes[state.Current].Accent) end
end

table.insert(state.Connections, services.Players.PlayerRemoving:Connect(function(plr)
    if _Camlock.Target == plr then _camDisable() end
end))

state.ShopGuns = { "Glock", "Silencer", "SMG", "Shotgun", "Tactical Shotgun", "Double-Barrel SG", "Rifle", "AK47", "Drum Gun", "Revolver", "Flamethrower" }

local _demoTabList = { "Overview", "Camera", "World", "Interface" }
local _demoTabNames = {}
for _, tabName in ipairs(_demoTabList) do _demoTabNames[tabName] = true end

local _tabList = {
    "Silent Aim", "Bullet Spread", "Camlock", "Hitbox", "Orbit", "Resolver", "Shop", "Visuals", "ESP", "Misc", "Whitelist",
    "Skin Changer", "avatar", "Animations",
    "Settings", "Configs"
}
-- v326: Hood Customs has no Da Hood shops or resolvers - those tabs
-- disappear from the menu when the HC profile is active
-- v394: Skin Changer STAYS in HC - the gun-skin column is Da Hood
-- only, but the Avatar toggles (Headless / Hide Accessories /
-- Korblox) are pure client-side and work in every game
if state.GameProfile == "HoodCustoms" then
    local _hcList = {}
    local _hcHide = { Shop = true, Resolver = true }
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

local _tabDescriptions = {
    Overview = "Session, Reaper and interface overview",
    Camera = "Field of view and zoom",
    World = "Lighting, time and atmosphere",
    Interface = "Menu keybind and motion",
    ["Silent Aim"] = "Silent aim, FOV, prediction and targeting",
    ["Bullet Spread"] = "Horizontal and vertical spread with a live grave preview",
    Camlock = "Camlock target selection, smoothing and prediction",
    Hitbox = "Hitbox expander with live dimensions",
    Orbit = "Orbit movement and automatic armor",
    Resolver = "Resolver forgiveness and refresh timing",
    Shop = "Buy guns and auto buy after death",
    Visuals = "Hit sounds, hit effect color, world visuals",
    ESP = "ESP boxes and damage indicators",
    Misc = "Speed, jump, spider, anti stomp",
    Whitelist = "Whitelist and priority players",
    ["Skin Changer"] = "Headless, Korblox, hide accessories and per-weapon skins",
    avatar = "Apply a public avatar visually by nickname with preview",
    Theme = "Accent color for the interface",
    Settings = "Keybinds HUD and interface options",
    Configs = "Save and load your setup",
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
    local function _charGet(url)
        local req = request or http_request or (syn and syn.request) or (http and http.request)
        if req then
            local ok, res = pcall(req, { Url = url, Method = "GET" })
            if ok and res and res.StatusCode == 200 and type(res.Body) == "string" then return res.Body end
        end
        local okHttp, body = pcall(function() return game:HttpGet(url) end)
        if okHttp and type(body) == "string" then return body end
        local okAsync, response = pcall(function()
            return game:GetService("HttpService"):GetAsync(url)
        end)
        if okAsync and type(response) == "string" then return response end
        return nil
    end
    local function _charSet(object, property, value)
        return pcall(function() object[property] = value end)
    end
    local function _charColor(id, fallback)
        local ok, color = pcall(function()
            local brick = BrickColor.palette(tonumber(id) or 0)
            return brick and brick.Color or nil
        end)
        if ok and color then return color end
        return fallback
    end
    local function _charDescription(avatar)
        local desc = Instance.new("HumanoidDescription")
        local scales = type(avatar.scales) == "table" and avatar.scales or {}
        _charSet(desc, "HeightScale", tonumber(scales.height) or 1)
        _charSet(desc, "WidthScale", tonumber(scales.width) or 1)
        _charSet(desc, "DepthScale", tonumber(scales.depth) or 1)
        _charSet(desc, "HeadScale", tonumber(scales.head) or 1)
        _charSet(desc, "ProportionsScale", tonumber(scales.proportion) or 0)
        local colors = type(avatar.bodyColors) == "table" and avatar.bodyColors or {}
        local skin = Color3.fromRGB(220, 170, 140)
        local cloth = Color3.fromRGB(150, 150, 160)
        local trousers = Color3.fromRGB(75, 75, 85)
        local headColor = _charColor(colors.headColorId, skin)
        local torsoColor = _charColor(colors.torsoColorId, cloth)
        local legColor = _charColor(colors.leftLegColorId, trousers)
        _charSet(desc, "HeadColor", headColor)
        _charSet(desc, "TorsoColor", torsoColor)
        _charSet(desc, "LeftArmColor", _charColor(colors.leftArmColorId, skin))
        _charSet(desc, "RightArmColor", _charColor(colors.rightArmColorId, skin))
        _charSet(desc, "LeftLegColor", legColor)
        _charSet(desc, "RightLegColor", _charColor(colors.rightLegColorId, trousers))
        _charSet(desc, "DefaultShirtColor", torsoColor)
        _charSet(desc, "DefaultPantsColor", legColor)
        local direct = {
            Hair = "Hair", Face = "Face", Head = "Head", DynamicHead = "Head",
            Torso = "Torso", LeftArm = "LeftArm", RightArm = "RightArm",
            LeftLeg = "LeftLeg", RightLeg = "RightLeg", Shirt = "Shirt",
            Pants = "Pants", Backpack = "Backpack", Hat = "Hat",
        }
        local accessories = {
            HairAccessory = "HairAccessory", FaceAccessory = "FaceAccessory",
            NeckAccessory = "NeckAccessory", ShoulderAccessory = "ShoulderAccessory",
            WaistAccessory = "WaistAccessory", FrontAccessory = "FrontAccessory",
            BackAccessory = "BackAccessory", ClimbingAccessory = "ClimbingAccessory",
            MovementAccessory = "MovementAccessory",
        }
        local animations = {
            ClimbAnimation = "ClimbAnimation", FallAnimation = "FallAnimation",
            IdleAnimation = "IdleAnimation", JumpAnimation = "JumpAnimation",
            RunAnimation = "RunAnimation", SwimAnimation = "SwimAnimation",
            WalkAnimation = "WalkAnimation", MoodAnimation = "MoodAnimation",
        }
        for _, asset in ipairs(type(avatar.assets) == "table" and avatar.assets or {}) do
            if type(asset) == "table" then
                local id = tonumber(asset.id)
                local kind = type(asset.assetType) == "table" and tostring(asset.assetType.name or ""):gsub(" ", "") or nil
                if id and kind then
                    if direct[kind] then
                        _charSet(desc, direct[kind], id)
                    elseif accessories[kind] then
                        if desc.AddAccessory then
                            pcall(function() desc:AddAccessory(id) end)
                        else
                            _charSet(desc, accessories[kind], id)
                        end
                    elseif animations[kind] then
                        _charSet(desc, animations[kind], id)
                    end
                end
            end
        end
        if type(avatar.emotes) == "table" and desc.AddEmote then
            for _, emote in ipairs(avatar.emotes) do
                local id = type(emote) == "table" and tonumber(emote.assetId) or nil
                if id then
                    pcall(function() desc:AddEmote(tostring(emote.assetName or "Emote"), id) end)
                end
            end
        end
        return desc
    end
    local function _charFirstPart(model)
        if not model then return nil end
        for _, object in ipairs(model:GetDescendants()) do
            if object:IsA("BasePart") then return object end
        end
        return nil
    end
    local function _charCopyBodyColors(source, target)
        local sourceColors = source:FindFirstChildOfClass("BodyColors")
        if not sourceColors then
            for _, object in ipairs(source:GetDescendants()) do
                if object:IsA("BodyColors") then sourceColors = object break end
            end
        end
        if not sourceColors then return end
        local colors = Instance.new("BodyColors")
        for _, property in ipairs({ "HeadColor", "TorsoColor", "LeftArmColor", "RightArmColor", "LeftLegColor", "RightLegColor" }) do
            local ok, value = pcall(function() return sourceColors[property] end)
            if ok and value ~= nil then pcall(function() colors[property] = value end) end
        end
        colors.Parent = target
    end
    local function _charCopyClothing(source, target, className)
        local clothing = {}
        for _, child in ipairs(source:GetChildren()) do
            if child:IsA(className) then table.insert(clothing, child) end
        end
        if #clothing == 0 then
            for _, object in ipairs(source:GetDescendants()) do
                if object:IsA(className) then table.insert(clothing, object) end
            end
        end
        for _, item in ipairs(clothing) do
            local ok, cloned = pcall(function() return item:Clone() end)
            if ok and cloned then pcall(function() cloned.Parent = target end) end
        end
    end
    local function _charCopyBodyAppearance(source, target)
        local names = {
            "Head", "HumanoidRootPart", "UpperTorso", "LowerTorso", "Torso",
            "LeftUpperArm", "LeftLowerArm", "LeftHand", "RightUpperArm", "RightLowerArm", "RightHand",
            "LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "RightUpperLeg", "RightLowerLeg", "RightFoot",
            "Left Arm", "Right Arm", "Left Leg", "Right Leg",
        }
        for _, name in ipairs(names) do
            local sourcePart = source:FindFirstChild(name, true)
            local targetPart = target:FindFirstChild(name, true)
            if sourcePart and targetPart and sourcePart:IsA("BasePart") and targetPart:IsA("BasePart") then
                pcall(function() targetPart.Color = sourcePart.Color end)
                pcall(function() targetPart.Material = sourcePart.Material end)
            end
        end
    end
    local function _charAccessoryHandle(accessory)
        local handle = accessory:FindFirstChild("Handle")
        if handle and handle:IsA("BasePart") then return handle end
        return _charFirstPart(accessory)
    end
    local R15_ATTACHMENT_NAMES = { "HatAttachment", "HairAttachment", "BodyBackAttachment", "NeckAttachment", "FaceFrontAttachment" }
    local function _charFindR15BodyAttachment(target, accClone, attachmentName)
        for _, partName in ipairs({ "Head", "UpperTorso", "LowerTorso", "HumanoidRootPart", "LeftUpperArm", "RightUpperArm", "LeftUpperLeg", "RightUpperLeg" }) do
            local part = target:FindFirstChild(partName)
            if part then
                local attachment = part:FindFirstChild(attachmentName, true)
                if attachment and attachment:IsA("Attachment") and not accClone:IsAncestorOf(attachment) then
                    return attachment
                end
            end
        end
        return nil
    end
    local function _charWeldR15Accessory(target, accClone, handle)
        if not handle then return false end
        local accAtt
        for _, name in ipairs(R15_ATTACHMENT_NAMES) do
            accAtt = handle:FindFirstChild(name, true)
            if accAtt then break end
        end
        if not accAtt then
            for _, object in ipairs(handle:GetDescendants()) do
                if object:IsA("Attachment") then accAtt = object break end
            end
        end
        if not accAtt then return false end
        local bodyAtt = _charFindR15BodyAttachment(target, accClone, accAtt.Name)
        if not bodyAtt then return false end
        for _, joint in ipairs(accClone:GetDescendants()) do
            if joint:IsA("Weld") or joint:IsA("WeldConstraint") then pcall(function() joint:Destroy() end) end
        end
        local bodyPart = bodyAtt.Parent
        handle.CFrame = bodyPart.CFrame * bodyAtt.CFrame * accAtt.CFrame:Inverse()
        local weld = Instance.new("Weld")
        weld.Part0 = bodyPart
        weld.Part1 = handle
        weld.C0 = bodyAtt.CFrame
        weld.C1 = accAtt.CFrame
        weld.Parent = handle
        return true
    end
    local function _charAttachAccessory(target, accClone)
        if not target or not accClone then return false end
        accClone.Parent = target
        local humanoid = target:FindFirstChildOfClass("Humanoid")
        local handle = _charAccessoryHandle(accClone)
        if humanoid and humanoid.RigType == Enum.HumanoidRigType.R15 and _charWeldR15Accessory(target, accClone, handle) then
            return true
        end
        if humanoid and humanoid.AddAccessory then
            local okAdded = pcall(function() humanoid:AddAccessory(accClone) end)
            if okAdded then return true end
        end
        for _, joint in ipairs(accClone:GetDescendants()) do
            if joint:IsA("Weld") or joint:IsA("WeldConstraint") then pcall(function() joint:Destroy() end) end
        end
        if not handle then pcall(function() accClone:Destroy() end) return false end
        local accAtt
        for _, object in ipairs(handle:GetDescendants()) do
            if object:IsA("Attachment") then accAtt = object break end
        end
        if not accAtt then pcall(function() accClone:Destroy() end) return false end
        local bodyAtt
        for _, object in ipairs(target:GetDescendants()) do
            if object:IsA("Attachment") and object.Name == accAtt.Name and not accClone:IsAncestorOf(object) then
                bodyAtt = object
                break
            end
        end
        if not bodyAtt or not bodyAtt.Parent or not bodyAtt.Parent:IsA("BasePart") then
            pcall(function() accClone:Destroy() end) return false
        end
        local bodyPart = bodyAtt.Parent
        handle.CFrame = bodyPart.CFrame * bodyAtt.CFrame * accAtt.CFrame:Inverse()
        local weld = Instance.new("Weld")
        weld.Part0 = bodyPart
        weld.Part1 = handle
        weld.C0 = bodyAtt.CFrame
        weld.C1 = accAtt.CFrame
        weld.Parent = handle
        return true
    end
    local function _charTransferAccessories(source, target)
        local accessories = {}
        for _, child in ipairs(source:GetChildren()) do
            if child:IsA("Accessory") then table.insert(accessories, child) end
        end
        if #accessories == 0 then
            for _, object in ipairs(source:GetDescendants()) do
                if object:IsA("Accessory") then table.insert(accessories, object) end
            end
        end
        for _, accessory in ipairs(accessories) do
            local okClone, cloned = pcall(function() return accessory:Clone() end)
            if okClone and cloned then
                local okTransfer, transferError = pcall(function() return _charAttachAccessory(target, cloned) end)
                if not okTransfer then VAVILON_LOG("[Vavilon] avatar accessory: " .. tostring(transferError)) end
            end
        end
    end
    local function _charClearAppearance(model)
        if not model then return end
        local doomed = {}
        for _, object in ipairs(model:GetDescendants()) do
            if object:IsA("Accessory") or object:IsA("Shirt") or object:IsA("Pants") or object:IsA("ShirtGraphic") then
                table.insert(doomed, object)
            end
        end
        for _, object in ipairs(doomed) do
            if object.Parent then pcall(function() object:Destroy() end) end
        end
        for _, object in ipairs(model:GetDescendants()) do
            if object:IsA("BasePart") and object.Name == "Head" then
                local face = object:FindFirstChild("Face") or object:FindFirstChild("face")
                if face then pcall(function() face.Texture = "" end) end
            end
        end
    end
    local function _charApplyFaceAsset(source, objects)
        if type(objects) ~= "table" then return false end
        local head = source:FindFirstChild("Head", true)
        if not head then return false end
        local found = false
        for _, object in ipairs(objects) do
            local decals = {}
            if object:IsA("Decal") then table.insert(decals, object) end
            for _, descendant in ipairs(object:GetDescendants()) do
                if descendant:IsA("Decal") then table.insert(decals, descendant) end
            end
            for _, decal in ipairs(decals) do
                local old = head:FindFirstChild("Face")
                if old then pcall(function() old:Destroy() end) end
                local okClone, cloned = pcall(function() return decal:Clone() end)
                if okClone and cloned then
                    cloned.Name = "Face"
                    cloned.Parent = head
                    found = true
                end
            end
        end
        return found
    end
    local function _charApplyAnimations(target, avatar)
        if not target or type(avatar) ~= "table" then return end
        local humanoid = target:FindFirstChildOfClass("Humanoid")
        local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
        if not humanoid or not animator then return end
        if state._avatarAnimationController then
            pcall(function() state._avatarAnimationController:Disconnect() end)
            state._avatarAnimationController = nil
        end
        local tracks, emotes = {}, {}
        local animIds = {}
        local animationNames = {
            idleanimation = "Idle", walkanimation = "Walk", runanimation = "Run",
            jumpanimation = "Jump", fallanimation = "Fall", climbanimation = "Climb", swimanimation = "Swim",
        }
        for _, asset in ipairs(type(avatar.assets) == "table" and avatar.assets or {}) do
            if type(asset) == "table" then
                local id = tonumber(asset.id)
                local kind = type(asset.assetType) == "table" and tostring(asset.assetType.name or ""):gsub("%s+", ""):gsub("_", ""):lower() or ""
                if id and animationNames[kind] and animator.LoadAnimation then
                    animIds[kind] = id
                    local animationId = "rbxassetid://" .. id
                    local okObjects, objects = pcall(function()
                        if type(game.GetObjects) ~= "function" then return nil end
                        return game:GetObjects("rbxassetid://" .. tostring(id))
                    end)
                    if okObjects and type(objects) == "table" then
                        for _, object in ipairs(objects) do
                            if object:IsA("Animation") and object.AnimationId ~= "" then animationId = object.AnimationId break end
                            for _, descendant in ipairs(object:GetDescendants()) do
                                if descendant:IsA("Animation") and descendant.AnimationId ~= "" then animationId = descendant.AnimationId break end
                            end
                        end
                    end
                    local animation = Instance.new("Animation")
                    animation.Name = animationNames[kind]
                    animation.AnimationId = animationId
                    local ok, track = pcall(function() return animator:LoadAnimation(animation) end)
                    if ok and track then tracks[kind] = track end
                end
            end
        end
        if next(animIds) then
            local animate = target:FindFirstChild("Animate", true)
            if animate then
                local animateValues = {
                    idleanimation = { "Animation1", "Animation2" },
                    walkanimation = { "WalkAnim" },
                    runanimation = { "RunAnim" },
                    jumpanimation = { "JumpAnim" },
                    fallanimation = { "FallAnim" },
                    climbanimation = { "ClimbAnim" },
                    swimanimation = { "SwimAnim" },
                }
                for kind, id in pairs(animIds) do
                    for _, valueName in ipairs(animateValues[kind] or {}) do
                        local value = animate:FindFirstChild(valueName, true)
                        if value and value:IsA("StringValue") then
                            pcall(function() value.Value = "rbxassetid://" .. id end)
                        end
                    end
                end
            end
            pcall(function() humanoid:ChangeState(Enum.HumanoidStateType.Landed) end)
        end
        for _, emote in ipairs(type(avatar.emotes) == "table" and avatar.emotes or {}) do
            local id = type(emote) == "table" and tonumber(emote.assetId) or nil
            if id and animator.LoadAnimation then
                local animation = Instance.new("Animation")
                animation.Name = tostring(emote.assetName or "Emote")
                animation.AnimationId = "rbxassetid://" .. id
                local ok, track = pcall(function() return animator:LoadAnimation(animation) end)
                if ok and track then emotes[animation.Name] = track end
            end
        end
        state._avatarEmotes = emotes
        local function play(name)
            for key, track in pairs(tracks) do
                if key ~= name then pcall(function() track:Stop() end) end
            end
            if tracks[name] then pcall(function() tracks[name]:Play() end) end
        end
        play("idleanimation")
        local connections = {}
        connections[#connections + 1] = humanoid.Running:Connect(function(speed)
            play(speed > 0.1 and "runanimation" or "idleanimation")
        end)
        connections[#connections + 1] = humanoid.StateChanged:Connect(function(_, newState)
            if newState == Enum.HumanoidStateType.Jumping then play("jumpanimation")
            elseif newState == Enum.HumanoidStateType.FallingDown then play("fallanimation")
            elseif newState == Enum.HumanoidStateType.Climbing then play("climbanimation")
            elseif newState == Enum.HumanoidStateType.Swimming then play("swimanimation") end
        end)
        state._avatarAnimationController = {
            Disconnect = function()
                for _, connection in ipairs(connections) do pcall(function() connection:Disconnect() end) end
                for _, track in pairs(tracks) do pcall(function() track:Stop() end) end
            end,
        }
    end
    local function _charTransferModel(source, target)
        if not source or not target then return false, "model unavailable" end
        _charClearAppearance(target)
        _charCopyBodyAppearance(source, target)
        _charCopyBodyColors(source, target)
        _charCopyClothing(source, target, "Shirt")
        _charCopyClothing(source, target, "Pants")
        _charCopyClothing(source, target, "ShirtGraphic")
        _charTransferAccessories(source, target)
        return true
    end
    state._avatarResolveUserId = function(nick)
        if tonumber(nick) then return tonumber(nick) end
        local okId, resolvedId = pcall(function() return Players:GetUserIdFromNameAsync(nick) end)
        if okId and tonumber(resolvedId) then return tonumber(resolvedId) end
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
    local function _charObjects(id)
        local ok, objects = pcall(function()
            if type(game.GetObjects) ~= "function" then return nil end
            return game:GetObjects("rbxassetid://" .. tostring(id))
        end)
        if ok and type(objects) == "table" then return objects end
        return nil
    end
    local function _charFindPart(objects)
        if type(objects) ~= "table" then return nil end
        for _, object in ipairs(objects) do
            local ok, part = pcall(function()
                if object:IsA("BasePart") then return object end
                for _, descendant in ipairs(object:GetDescendants()) do
                    if descendant:IsA("BasePart") then return descendant end
                end
                return nil
            end)
            if ok and part then return part end
        end
        return nil
    end
    local function _charFetchAvatar(userId)
        local endpoints = {
            "https://avatar.roblox.com/v1/users/" .. tostring(userId) .. "/avatar",
            "https://www.roblox.com/users/" .. tostring(userId) .. "/avatar",
            "https://roblox.com/users/" .. tostring(userId) .. "/avatar",
        }
        for _, url in ipairs(endpoints) do
            local raw = _charGet(url)
            local data = type(raw) == "string" and _charJsonDecode(raw) or nil
            if type(data) == "table" and type(data.assets) == "table" then return data end
        end
        return nil
    end
    local function _charSetAvatarColors(source, avatar)
        local colors = source:FindFirstChildOfClass("BodyColors")
        if not colors then colors = Instance.new("BodyColors") colors.Parent = source end
        local values = type(avatar.bodyColors) == "table" and avatar.bodyColors or {}
        local defaults = {
            headColorId = Color3.fromRGB(220, 170, 140),
            torsoColorId = Color3.fromRGB(150, 150, 160),
            leftArmColorId = Color3.fromRGB(220, 170, 140),
            rightArmColorId = Color3.fromRGB(220, 170, 140),
            leftLegColorId = Color3.fromRGB(75, 75, 85),
            rightLegColorId = Color3.fromRGB(75, 75, 85),
        }
        local properties = {
            headColorId = "HeadColor", torsoColorId = "TorsoColor",
            leftArmColorId = "LeftArmColor", rightArmColorId = "RightArmColor",
            leftLegColorId = "LeftLegColor", rightLegColorId = "RightLegColor",
        }
        for key, property in pairs(properties) do
            pcall(function() colors[property] = _charColor(values[key], defaults[key]) end)
        end
        local scales = type(avatar.scales) == "table" and avatar.scales or {}
        local humanoid = source:FindFirstChildOfClass("Humanoid")
        if humanoid then
            pcall(function() humanoid.HeadScale = tonumber(scales.head) or 1 end)
            pcall(function() humanoid.BodyWidthScale = tonumber(scales.width) or 1 end)
            pcall(function() humanoid.BodyHeightScale = tonumber(scales.height) or 1 end)
            pcall(function() humanoid.BodyDepthScale = tonumber(scales.depth) or 1 end)
            pcall(function() humanoid.ProportionsScale = tonumber(scales.proportion) or 0 end)
        end
    end
    local function _charBodyPartName(kind, part)
        local normalized = tostring(kind or part and part.Name or ""):gsub("%s+", ""):gsub("_", ""):lower()
        local names = {
            head = "Head", dynamichead = "Head", torso = "UpperTorso",
            leftarm = "LeftUpperArm", rightarm = "RightUpperArm",
            leftleg = "LeftUpperLeg", rightleg = "RightUpperLeg",
            leftlowerarm = "LeftLowerArm", rightlowerarm = "RightLowerArm",
            leftlowerleg = "LeftLowerLeg", rightlowerleg = "RightLowerLeg",
            lefthand = "LeftHand", righthand = "RightHand",
            leftfoot = "LeftFoot", rightfoot = "RightFoot",
        }
        if names[normalized] then return names[normalized] end
        if part and names[tostring(part.Name):gsub("%s+", ""):lower()] then
            return names[tostring(part.Name):gsub("%s+", ""):lower()]
        end
        return nil
    end
    local function _charApplyMeshAsset(source, kind, objects)
        local loadedPart = _charFindPart(objects)
        if not loadedPart then return false end
        local partName = _charBodyPartName(kind, loadedPart)
        local target = partName and source:FindFirstChild(partName, true) or nil
        if not target and loadedPart then target = source:FindFirstChild(loadedPart.Name, true) end
        if not target and partName == "UpperTorso" then
            target = source:FindFirstChild("Torso", true) or source:FindFirstChild("HumanoidRootPart", true)
        end
        if not target then return false end
        if target:IsA("MeshPart") then return false end
        local loadedMesh = loadedPart:FindFirstChildOfClass("SpecialMesh")
        local targetMesh = target:FindFirstChildOfClass("SpecialMesh")
        if not targetMesh and not target:IsA("MeshPart") and (loadedMesh or loadedPart:IsA("MeshPart")) then
            targetMesh = Instance.new("SpecialMesh")
            targetMesh.MeshType = Enum.MeshType.FileMesh
            targetMesh.Parent = target
        end
        for _, property in ipairs({ "MeshId", "TextureId", "Scale", "VertexColor", "WrapTexture", "Color" }) do
            local ok, value = pcall(function()
                if loadedMesh and loadedMesh[property] ~= nil then return loadedMesh[property] end
                return loadedPart[property]
            end)
            if ok and value ~= nil then pcall(function() target[property] = value end) end
            if targetMesh then pcall(function() targetMesh[property] = value end) end
        end
        return true
    end
    local function _charApplyClothingAsset(source, className, objects)
        local found = false
        if type(objects) ~= "table" then return false end
        for _, object in ipairs(objects) do
            local items = {}
            if object:IsA(className) then table.insert(items, object) end
            for _, descendant in ipairs(object:GetDescendants()) do
                if descendant:IsA(className) then table.insert(items, descendant) end
            end
            for _, item in ipairs(items) do
                for _, old in ipairs(source:GetChildren()) do
                    if old:IsA(className) then pcall(function() old:Destroy() end) end
                end
                local ok, cloned = pcall(function() return item:Clone() end)
                if ok and cloned then pcall(function() cloned.Parent = source end) found = true end
            end
        end
        return found
    end
    local function _charApplyAccessoryAsset(source, kind, objects)
        local found = false
        if type(objects) ~= "table" then return false end
        for _, object in ipairs(objects) do
            local accessories = {}
            if object:IsA("Accessory") then table.insert(accessories, object) end
            for _, descendant in ipairs(object:GetDescendants()) do
                if descendant:IsA("Accessory") then table.insert(accessories, descendant) end
            end
            if #accessories == 0 then
                for _, descendant in ipairs(object:GetDescendants()) do
                    if descendant:IsA("BasePart") and descendant.Name == "Handle" then
                        local wrapper = Instance.new("Accessory")
                        wrapper.Name = tostring(object.Name)
                        local handleClone = descendant:Clone()
                        handleClone.Parent = wrapper
                        table.insert(accessories, wrapper)
                        break
                    end
                end
            end
            for _, item in ipairs(accessories) do
                local ok, cloned = pcall(function() return item:Clone() end)
                if ok and cloned then
                    if _charAttachAccessory(source, cloned) then found = true end
                end
            end
        end
        return found
    end
    state._avatarLoadModel = function(userId)
        userId = tonumber(userId)
        if not userId then return nil, "invalid user id" end
        local char = LocalPlayer.Character
        if not char then return nil, "no character" end
        local avatar = _charFetchAvatar(userId)
        if not avatar then return nil, "avatar data unavailable" end
        local oldArchivable = char.Archivable
        pcall(function() char.Archivable = true end)
        local okClone, source = pcall(function() return char:Clone() end)
        pcall(function() char.Archivable = false end)
        pcall(function() char.Archivable = oldArchivable end)
        if not okClone or not source then return nil, "avatar clone unavailable" end
        source.Parent = nil
        for _, object in ipairs(source:GetDescendants()) do
            if object:IsA("Script") or object:IsA("LocalScript") or object:IsA("ModuleScript") then
                pcall(function() object:Destroy() end)
            end
        end
        _charClearAppearance(source)
        _charSetAvatarColors(source, avatar)
        state._avatarLastAvatar = avatar
        local loaded = 0
        for _, asset in ipairs(avatar.assets) do
            if type(asset) == "table" then
                local id = tonumber(asset.id)
                local kind = type(asset.assetType) == "table" and tostring(asset.assetType.name or "") or ""
                if id and kind ~= "" then
                    local normalized = kind:gsub("%s+", ""):gsub("_", ""):lower()
                    local objects = _charObjects(id)
                    if not objects and (normalized == "shirt" or normalized == "pants" or normalized == "shirtgraphic") then
                        local className = normalized == "pants" and "Pants" or normalized == "shirtgraphic" and "ShirtGraphic" or "Shirt"
                        local okFallback, fallback = pcall(function()
                            local item = Instance.new(className)
                            if className == "Pants" then item.PantsTemplate = "rbxassetid://" .. id
                            else item.ShirtTemplate = "rbxassetid://" .. id end
                            return { item }
                        end)
                        if okFallback then objects = fallback end
                    end
                    if objects then
                        if normalized == "face" then
                            if _charApplyFaceAsset(source, objects) then loaded = loaded + 1 end
                        elseif normalized == "shirt" or normalized == "pants" or normalized == "shirtgraphic" then
                            local className = normalized == "pants" and "Pants" or normalized == "shirtgraphic" and "ShirtGraphic" or "Shirt"
                            if _charApplyClothingAsset(source, className, objects) then loaded = loaded + 1 end
                        elseif normalized:find("accessory") then
                            if _charApplyAccessoryAsset(source, kind, objects) then loaded = loaded + 1 end
                        else
                            if _charApplyMeshAsset(source, kind, objects) then loaded = loaded + 1 end
                        end
                    end
                end
            end
        end
        if loaded == 0 and #avatar.assets > 0 then
            VAVILON_LOG("[Vavilon] avatar: no loadable visual assets; applying body colors and animations")
        end
        return source
    end
    local R15_ANIMATION_FOLDERS = { idle = true, walk = true, run = true, jump = true, fall = true, climb = true, swim = true, emote = true }
    local function _charR15AnimationFolder(name)
        local lowered = string.lower(tostring(name or ""))
        for kind in pairs(R15_ANIMATION_FOLDERS) do
            if lowered == kind or lowered == kind .. "animation" or lowered == kind .. "s" then return kind end
        end
        return nil
    end
    local function _charCopyR15BodyColors(source, target)
        local sourceColors = source:FindFirstChildOfClass("BodyColors")
        if not sourceColors then return end
        local targetColors = target:FindFirstChildOfClass("BodyColors")
        if not targetColors then
            targetColors = Instance.new("BodyColors")
            targetColors.Parent = target
        end
        for _, property in ipairs({ "HeadColor", "TorsoColor", "LeftArmColor", "RightArmColor", "LeftLegColor", "RightLegColor" }) do
            local ok, value = pcall(function() return sourceColors[property] end)
            if ok and value ~= nil then pcall(function() targetColors[property] = value end) end
        end
    end
    local function _charCopyR15Clothing(source, target, className)
        local sourceClothing = source:FindFirstChildOfClass(className)
        if not sourceClothing then return end
        local ok, cloned = pcall(function() return sourceClothing:Clone() end)
        if ok and cloned then cloned.Parent = target end
    end
    local function _charCopyR15Face(source, target)
        local sourceHead = source:FindFirstChild("Head", true)
        local targetHead = target:FindFirstChild("Head", true)
        if not sourceHead or not targetHead then return end
        local sourceFace = sourceHead:FindFirstChild("Face") or sourceHead:FindFirstChild("face")
        if not sourceFace or not sourceFace:IsA("Decal") then return end
        local targetFace = targetHead:FindFirstChild("Face") or targetHead:FindFirstChild("face")
        if targetFace then
            pcall(function() targetFace.Texture = sourceFace.Texture end)
        else
            local ok, cloned = pcall(function() return sourceFace:Clone() end)
            if ok and cloned then
                cloned.Name = "Face"
                cloned.Parent = targetHead
            end
        end
    end
    local function _charCopyAnimateConfig(sourceParent, targetParent)
        for _, object in ipairs(sourceParent:GetChildren()) do
            if object:IsA("StringValue") then
                local targetObject = targetParent:FindFirstChild(object.Name)
                if not targetObject then
                    targetObject = Instance.new("StringValue")
                    targetObject.Name = object.Name
                    targetObject.Parent = targetParent
                end
                if targetObject:IsA("StringValue") then pcall(function() targetObject.Value = object.Value end) end
            elseif object:IsA("Animation") then
                local targetObject = targetParent:FindFirstChild(object.Name)
                if not targetObject then
                    targetObject = Instance.new("Animation")
                    targetObject.Name = object.Name
                    targetObject.Parent = targetParent
                end
                if targetObject:IsA("Animation") then pcall(function() targetObject.AnimationId = object.AnimationId end) end
            elseif object:IsA("Folder") then
                local targetFolder = targetParent:FindFirstChild(object.Name)
                if not targetFolder then
                    targetFolder = Instance.new("Folder")
                    targetFolder.Name = object.Name
                    targetFolder.Parent = targetParent
                end
                _charCopyAnimateConfig(object, targetFolder)
            end
        end
    end
    local R15_ANIMATION_SLOTS = {
        idle = { "Animation1", "Animation2" },
        walk = { "WalkAnim" },
        run = { "RunAnim" },
        jump = { "JumpAnim" },
        fall = { "FallAnim" },
        climb = { "ClimbAnim" },
        swim = { "SwimAnim" },
    }
    local function _charSetR15AnimationSlot(targetAnimate, folderName, slotName, animationId)
        local folder = targetAnimate:FindFirstChild(folderName)
        if not folder then
            folder = Instance.new("Folder")
            folder.Name = folderName
            folder.Parent = targetAnimate
        end
        local value = folder:FindFirstChild(slotName)
        if not value then
            value = Instance.new("StringValue")
            value.Name = slotName
            value.Parent = folder
        end
        if value:IsA("StringValue") then pcall(function() value.Value = animationId end) end
    end
    local function _charCopyR15Animations(source, targetAnimate)
        if not targetAnimate then return end
        local animationsByFolder, emotionAnimations = {}, {}
        local sourceAnimate = source:FindFirstChild("Animate", true)
        if sourceAnimate then _charCopyAnimateConfig(sourceAnimate, targetAnimate) end
        for _, object in ipairs(source:GetDescendants()) do
            if object:IsA("Folder") then
                local folderName = _charR15AnimationFolder(object.Name)
                if folderName then
                    local targetFolder = targetAnimate:FindFirstChild(folderName)
                    if not targetFolder then
                        targetFolder = Instance.new("Folder")
                        targetFolder.Name = folderName
                        targetFolder.Parent = targetAnimate
                    end
                    _charCopyAnimateConfig(object, targetFolder)
                end
            elseif object:IsA("Animation") and object.AnimationId ~= "" then
                local folderName = "emote"
                local parent = object.Parent
                while parent and parent ~= source do
                    local kind = _charR15AnimationFolder(parent.Name)
                    if kind then folderName = kind break end
                    parent = parent.Parent
                end
                local targetFolder = targetAnimate:FindFirstChild(folderName)
                if not targetFolder then
                    targetFolder = Instance.new("Folder")
                    targetFolder.Name = folderName
                    targetFolder.Parent = targetAnimate
                end
                local targetAnimation = targetFolder:FindFirstChild(object.Name)
                if not targetAnimation then
                    targetAnimation = Instance.new("Animation")
                    targetAnimation.Name = object.Name
                    targetAnimation.Parent = targetFolder
                end
                if targetAnimation:IsA("Animation") then pcall(function() targetAnimation.AnimationId = object.AnimationId end) end
                if folderName == "emote" then
                    table.insert(emotionAnimations, object)
                elseif R15_ANIMATION_SLOTS[folderName] then
                    animationsByFolder[folderName] = animationsByFolder[folderName] or {}
                    table.insert(animationsByFolder[folderName], object.AnimationId)
                end
            elseif object:IsA("StringValue") and string.lower(object.Name):match("^emote") then
                local targetObject = targetAnimate:FindFirstChild(object.Name, true)
                if targetObject and targetObject:IsA("StringValue") then pcall(function() targetObject.Value = object.Value end) end
            end
        end
        for folderName, animationIds in pairs(animationsByFolder) do
            local slots = R15_ANIMATION_SLOTS[folderName]
            for index, animationId in ipairs(animationIds) do
                local slotName = slots[index] or slots[#slots]
                if slotName then _charSetR15AnimationSlot(targetAnimate, folderName, slotName, animationId) end
            end
        end
        for index, animation in ipairs(emotionAnimations) do
            local targetValue = targetAnimate:FindFirstChild("Emote" .. index, true)
            if targetValue and targetValue:IsA("StringValue") then pcall(function() targetValue.Value = animation.AnimationId end) end
            local namedAnimation = targetAnimate:FindFirstChild(animation.Name, true)
            if namedAnimation and namedAnimation:IsA("Animation") then pcall(function() namedAnimation.AnimationId = animation.AnimationId end) end
        end
        local emoteFolder = targetAnimate:FindFirstChild("emote")
        if emoteFolder then
            local animationIndex = 0
            for _, child in ipairs(emoteFolder:GetChildren()) do
                if child:IsA("Animation") then
                    animationIndex = animationIndex + 1
                    local sourceAnimation = emotionAnimations[animationIndex]
                    if sourceAnimation then pcall(function() child.AnimationId = sourceAnimation.AnimationId end) end
                end
            end
        end
    end
    local function _charApplyR15Appearance(target, appearance)
        if not target or not appearance then return false, "invalid appearance" end
        local humanoid = target:FindFirstChildOfClass("Humanoid")
        if not humanoid or humanoid.RigType ~= Enum.HumanoidRigType.R15 then return false, "R15 character required" end
        _charClearAppearance(target)
        _charCopyR15BodyColors(appearance, target)
        _charCopyR15Clothing(appearance, target, "Shirt")
        _charCopyR15Clothing(appearance, target, "Pants")
        _charCopyR15Clothing(appearance, target, "ShirtGraphic")
        _charCopyR15Face(appearance, target)
        for _, object in ipairs(appearance:GetDescendants()) do
            if object:IsA("Accessory") then
                local ok, cloned = pcall(function() return object:Clone() end)
                if ok and cloned then _charAttachAccessory(target, cloned) end
            end
        end
        pcall(function() _charCopyR15Animations(appearance, target:FindFirstChild("Animate", true)) end)
        pcall(function() humanoid:ChangeState(Enum.HumanoidStateType.Landed) end)
        return true
    end
    state._avatarOriginalAppearance = state._avatarOriginalAppearance or setmetatable({}, { __mode = "k" })

    local function avatarSnapshotCharacter(char)
        if not char then return nil end
        local snapshots = state._avatarOriginalAppearance
        if snapshots[char] then return snapshots[char] end
        local oldArchivable = char.Archivable
        pcall(function() char.Archivable = true end)
        local ok, snapshot = pcall(function() return char:Clone() end)
        pcall(function() char.Archivable = oldArchivable end)
        if not ok or not snapshot then return nil end
        snapshot.Parent = nil
        for _, object in ipairs(snapshot:GetDescendants()) do
            if object:IsA("Script") or object:IsA("LocalScript") or object:IsA("ModuleScript") or object:IsA("LuaSourceContainer") then
                pcall(function() object:Destroy() end)
            end
        end
        snapshots[char] = snapshot
        return snapshot
    end

    state._restoreAvatarAppearance = function(char)
        local snapshots = state._avatarOriginalAppearance
        local snapshot = char and snapshots[char]
        if not snapshot then return false end
        local ok, applied = pcall(_charApplyR15Appearance, char, snapshot)
        if ok and applied then
            snapshots[char] = nil
            pcall(function() snapshot:Destroy() end)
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
        local snapshots = state._avatarOriginalAppearance
        local hadSnapshot = char and snapshots[char] ~= nil
        local hadTarget = options.hadTarget == true or state.activeAvatarTarget ~= nil
            or state._avatarAppliedNickname ~= nil or state._avatarPreviewModel ~= nil or hadSnapshot
        state._clearAvatarTarget()
        settings.Avatar.Headless = false
        settings.Avatar.Korblox = false
        settings.Avatar.NoAccessories = false
        settings.CustomAvatar.Enabled = false
        settings.CustomAvatar.Image = ""
        settings.CustomAvatar.Name = ""
        if state._avatarPreviewModel then
            pcall(function() state._avatarPreviewModel:Destroy() end)
            state._avatarPreviewModel = nil
        end
        local extra = state.NovaUI and state.NovaUI.Extra
        if extra then
            if options.unload and type(extra.Unload) == "function" then
                pcall(extra.Unload)
            else
                if type(extra.StopEmote) == "function" then pcall(extra.StopEmote, char) end
                if type(extra.ResetAppearance) == "function" then pcall(extra.ResetAppearance, char) end
                if type(extra.SetKorblox) == "function" then pcall(extra.SetKorblox, char, false) end
                if type(extra.SetVisualState) == "function" then
                    pcall(extra.SetVisualState, char, { Headless = false, NoAccessories = false })
                end
            end
        end
        if extra and type(extra.CurrentEmotes) == "table" then table.clear(extra.CurrentEmotes) end
        if extra and type(extra.CurrentEmoteSlots) == "table" then table.clear(extra.CurrentEmoteSlots) end
        if state._avatarRefreshEmotes then pcall(state._avatarRefreshEmotes) end
        if char then
            pcall(function() state._setHeadless(char, false) end)
            pcall(function() state._accSetHidden(char, false) end)
            if state._applyKorblox then pcall(state._applyKorblox, char, false) end
            if options.restoreAppearance and hadTarget then pcall(state._restoreAvatarAppearance, char) end
        end
        local preview = state._novaAvatarPreview
        if preview then
            if type(preview.Reset) == "function" then
                pcall(preview.Reset, preview)
            elseif type(preview.SetCharacter) == "function" then
                pcall(preview.SetCharacter, preview, char)
            end
            if type(preview.SetState) == "function" then
                pcall(preview.SetState, preview, { Headless = false, NoAccessories = false, Korblox = false })
            end
        end
        if LocalPlayer.Character then
            pcall(state._restoreCharacterVisibility, LocalPlayer.Character)
        end
        if state._applyFooterAvatar then pcall(state._applyFooterAvatar) end
        return hadTarget
    end

    state._avatarApply = function(userId, nickname)
        userId = tonumber(userId)
        if not userId then return false, "invalid user id" end
        local char = LocalPlayer.Character
        if not char then
            local okWait, waited = pcall(function() return LocalPlayer:WaitForChild("Character", 5) end)
            char = okWait and waited or nil
        end
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if not hum then return false, "no character" end
        if hum.RigType ~= Enum.HumanoidRigType.R15 then return false, "R15 character required" end
        state._avatarAppearanceCache = state._avatarAppearanceCache or {}
        local appearance = state._avatarAppearanceCache[userId]
        if not appearance then
            local okAppearance = pcall(function() appearance = Players:GetCharacterAppearanceAsync(userId) end)
            if not okAppearance or not appearance then return false, "avatar data unavailable" end
            state._avatarAppearanceCache[userId] = appearance
        end
        avatarSnapshotCharacter(char)
        local okApply, applyOk, applyError = pcall(_charApplyR15Appearance, char, appearance)
        if not okApply then return false, tostring(applyOk) end
        if not applyOk then return false, tostring(applyError or "apply failed") end
        state._setAvatarTarget(nickname or userId, userId)
        if state._applyAvatarVisualState then
            state._applyAvatarVisualState(char)
        else
            state._setHeadless(char, settings.Avatar.Headless)
            state._accSetHidden(char, settings.Avatar.NoAccessories)
        end
        local extra = state.NovaUI and state.NovaUI.Extra
        if extra and type(extra.SetKorblox) == "function" then
            pcall(extra.SetKorblox, char, settings.Avatar.Korblox)
        end
        if state._avatarPreviewModel then
            pcall(function() state._avatarPreviewModel:Destroy() end)
            state._avatarPreviewModel = nil
        end
        local okPreview, previewModel = pcall(function()
            if not hum.GetAppliedDescription then return nil end
            local description = hum:GetAppliedDescription()
            if not description then return nil end
            if Players.CreateHumanoidModelFromDescriptionAsync then
                return Players:CreateHumanoidModelFromDescriptionAsync(description, Enum.HumanoidRigType.R15)
            end
            return Players:CreateHumanoidModelFromDescription(description, Enum.HumanoidRigType.R15)
        end)
        if okPreview and previewModel then
            previewModel.Parent = nil
            for _, object in ipairs(previewModel:GetDescendants()) do
                if object:IsA("Script") or object:IsA("LocalScript") or object:IsA("ModuleScript")
                    or object:IsA("Animator") or object:IsA("Animation") then
                    pcall(function() object:Destroy() end)
                end
            end
            state._avatarPreviewModel = previewModel
        end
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
            if state._avatarExtraApply and state.NovaUI and state.NovaUI.Extra then
                local accepted, applyError = state._avatarExtraApply(nick, nil, function(ok, err)
                    if not ok then
                        if err ~= "cancelled" then _charLog("failed: " .. tostring(err)) end
                    else
                        _charLog("applied visual avatar for " .. nick)
                    end
                end)
                if not accepted then _charLog("failed: " .. tostring(applyError or "apply failed")) end
                return
            end
            local userId = state._avatarResolveUserId(nick)
            if not userId then
                _charLog("user not found: " .. nick)
                return
            end
            local callOk, ok, err = pcall(state._avatarApply, userId, nick)
            if not callOk then
                _charLog("failed: " .. tostring(ok))
            elseif ok then
                if state._novaAvatarPreview then
                    pcall(function() state._novaAvatarPreview:SetCharacter(state._avatarPreviewModel or LocalPlayer.Character) end)
                end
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
do
    -- ---------------- keybinds HUD
    local uiSource = game:HttpGet("https://raw.githubusercontent.com/erik5612345/Vavilon-GUI/main/vavilon_ui.lua?t=" .. os.time())
    state.NovaUI = assert(loadstring(uiSource))(), "VAVILON UI module failed to load"
    local _hudController = state.NovaUI:CreateKeybindHUD({
        Parent = ScreenGui,
        Connections = state.Connections,
        InputService = services.UIS,
        Wrap = state._sfy,
        Accent = themes[state.Current].Accent,
        OnlyActive = function() return settings.Misc.KeybindsHUDActive end,
        GetAccent = function()
            if state._novaWindow then return state._novaWindow.Accent end
            return state._novaAccentOverride or themes[state.Current].Accent
        end,
    })
    local hud = _hudController.Frame
    hud.Visible = not state._gameSelectOpen and settings.Misc.KeybindsHUD ~= false
    state._kbHud = hud
    state._kbHudController = _hudController
    local hudScale = _hudController.Scale
    local hudList = _hudController.List
    hudScale.Scale = math.clamp(tonumber(settings.Misc.KeybindsHUDScale) or 0.85, 0.7, 2)

    local hudRows = {}
    local function _hudRow(order, label, bindFn, activeFn, always)
        table.insert(hudRows, _hudController:AddRow(order, label, bindFn, activeFn, always))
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
    local _hudFrames = 0
    local _hudFpsLast = services._osClock()
    table.insert(state.Connections, services.RunService.Heartbeat:Connect(CTN_NO_VIRTUALIZE(function()
        _hudFrames = _hudFrames + 1
        local nowH = services._osClock()
        if nowH - _hudFpsLast >= 0.5 then
            state._fpsVal = services._tostring(services._mathFloor(_hudFrames / (nowH - _hudFpsLast) + 0.5))
            _hudFrames = 0
            _hudFpsLast = nowH
        end
        if nowH < _hudNext then return end
        _hudNext = nowH + 0.25
        pcall(function()
            hud.Visible = settings.Misc.KeybindsHUD ~= false and not state._gameSelectOpen
            if hud.Visible then
                local _tr = tonumber(settings.Misc.KeybindsHUDTransparency)
                if _tr and _hudController.SetTransparency then
                    _hudController:SetTransparency(_tr)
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
                if _hudController.Fit then _hudController:Fit() end
            end
        end)
    end)))
end

do
    assert(state.NovaUI, "VAVILON UI module is not loaded")
    local window = state.NovaUI:CreateWindow({
        Accent = themes[state.Current].Accent,
        OnClick = _playClick,
        Visible = not state._gameSelectOpen,
    })
    window.ScreenGui.DisplayOrder = 2000
    state._novaWindow = window
    if state._gameSelectOpen and window.ScreenGui then
        window.ScreenGui.Enabled = false
    end
    local function setMenuVisible(visible)
        window:setMenuVisible(visible == true, true, true)
    end
    state.setMenuVisible = setMenuVisible
    if window.SetReaperAlarm then
        pcall(function() window:SetReaperAlarm(state._modAlarmActive and state._modAlarmActive() or false) end)
    end
    window:_registerFPSCallback(function(fps)
        state._fpsVal = tostring(math.floor(fps + 0.5))
    end)
    do
        local _lastPing = 0
        table.insert(state.Connections, services.RunService.Heartbeat:Connect(CTN_NO_VIRTUALIZE(function()
            local _now = services._osClock()
            if _now - _lastPing < 0.5 then return end
            _lastPing = _now
            local _ping = "--"
            pcall(function()
                _ping = services._tostring(services._mathFloor(LocalPlayer:GetNetworkPing() * 1000 + 0.5)) .. "ms"
            end)
            state._pingVal = _ping
        end)))
    end
    state._novaTabs = {}
    state._novaBuilt = {}
    window.OnClose = function() setMenuVisible(false) end
    window.OnAccentChanged = function(accent) state._novaAccentOverride = accent end
    window.OnMenuKeyChanged = function(key)
        if key then
            settings.MenuKey = type(key) == "string" and key or key.Name
            if state._kbHudController then state._kbHudController:Refresh() end
        end
    end
    window:SetToggleKey(_camGetKeyCode(settings.MenuKey))

    local building = false
    local refreshQueued = false
    local function buildTab(name)
        local tab = state._novaTabs[name]
        if not tab or building then return end
        if _demoTabNames[name] and state._novaBuilt[name] and not tab._controlsDestroyed then return end
        building = true
        tab:ClearCards()
        local ok, err = pcall(function()
            if _demoTabNames[name] then
                state.NovaUI:BuildDemoTab(name, window, tab)
            else
                _buildPageContent(tab, name)
            end
        end)
        building = false
        state._novaBuilt[name] = ok
        tab._controlsDestroyed = nil
        if not ok then VAVILON_LOG("[Vavilon] Nova page build:", err) end
    end
    state._novaBuildTab = buildTab
    state._novaLivePreviewRefresh = function()
        if state._novaSilentPreview then pcall(state._novaSilentPreview.Refresh) end
        if state._novaHitboxPreview then pcall(state._novaHitboxPreview.Refresh) end
        if state._novaAvatarPreview then
            pcall(function()
                state._novaAvatarPreview:SetState({
                    Headless = settings.Avatar.Headless,
                    NoAccessories = settings.Avatar.NoAccessories,
                    Korblox = settings.Avatar.Korblox,
                })
            end)
        end
        if state._novaWeaponPreview and state._novaWeaponPreview.Refresh then pcall(state._novaWeaponPreview.Refresh) end
    end
    state._novaRequestRefresh = function()
        if building or refreshQueued then return end
        refreshQueued = true
        task.defer(function()
            refreshQueued = false
            if building then return end
            if state._novaLivePreviewRefresh then pcall(state._novaLivePreviewRefresh) end
            if state.CurrentTab then buildTab(state.CurrentTab) end
        end)
    end
    state._novaRefreshRegistry = function()
        for name, tab in pairs(state._novaTabs) do
            state._novaBuilt[name] = false
            tab._controlsDestroyed = true
        end
        if state.CurrentTab then buildTab(state.CurrentTab) end
    end
    state._novaWindowRefresh = function(skipRebuild)
        local t = themes[state.Current]
        window:SetTheme(_makeNovaTheme(t, state._novaAccentOverride or t.Accent))
        if settings.UIScale then window.UIScale.Scale = settings.UIScale end
        if not skipRebuild and state.CurrentTab then buildTab(state.CurrentTab) end
    end
    state._applyTabLayout = function() end
    window:_registerTabCallback(function(currentTab)
        if not currentTab then return end
        state.CurrentTab = currentTab.Name
        if not state._novaBuilt[currentTab.Name] or currentTab._controlsDestroyed then buildTab(currentTab.Name) end
    end)

    for _, tabName in ipairs(_demoTabList) do
        state._novaTabs[tabName] = window:AddTab(tabName, _tabDescriptions[tabName] or "", tabName)
    end
    for _, tabName in ipairs(_tabList) do
        state._novaTabs[tabName] = window:AddTab(tabName, _tabDescriptions[tabName] or "", tabName)
    end
    state.CurrentTab = "Overview"
    buildTab("Overview")
    window:SelectTab(state._novaTabs.Overview, true)
    if state._gameSelectOpen then setMenuVisible(false) end
end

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
    if state._gameSelectOpen then
        state._gameSelectOpen = true
        pcall(function()
            if state.setMenuVisible then state.setMenuVisible(false) elseif state._novaWindow then state._novaWindow:SetVisible(false) end
            if state._kbHud then state._kbHud.Visible = false end
        end)
        local _gameIcons = {
            DaHood = "rbxassetid://7743872758",
            HoodCustoms = "rbxassetid://7734056411",
        }
        task.spawn(function()
            pcall(function() services.ContentProvider:PreloadAsync({ _gameIcons.DaHood, _gameIcons.HoodCustoms, "rbxassetid://7743876054" }) end)
        end)
        local _cards = { { gid = "DaHood" }, { gid = "HoodCustoms" } }
        if state._isCopy then
            table.insert(_cards, 1, { gid = "DaHood", copy = true })
        end
        for _, _cd in ipairs(_cards) do
            local gid = _cd.gid
            local gdef = state.GameProfiles[gid]
            local _hl = _cd.copy or (state.GameProfile == gid and not state._isCopy)
            _cd.Id = gid
            _cd.Title = _cd.copy and "Da Hood COPY" or gdef.name
            _cd.Icon = _cd.copy and "rbxassetid://7743876054" or _gameIcons[gid]
            _cd.Copy = _cd.copy
            _cd.Highlighted = _hl
            if _cd.copy then
                _cd.Subtitle = "Copy - place " .. tostring(game.PlaceId)
            elseif _hl then
                _cd.Subtitle = "Detected (place " .. tostring(game.PlaceId) .. ")"
            else
                _cd.Subtitle = "Place " .. tostring(gdef.place)
            end
        end
        local _picked = false
        assert(state.NovaUI, "VAVILON UI module is not loaded")
        state._modeSelector = state.NovaUI:CreateModeSelector({
            Parent = PlayerGui,
            Cards = _cards,
            OnHover = _playHover,
            OnClick = _playClick,
            OnPick = function(card)
                if _picked then return end
                _picked = true
                _playClick()
                state._applyGameProfile(card.Id)
                pcall(function() state._loadHcLayer() end)
                state._gameSelectOpen = false
                pcall(function()
                    ScreenGui.Enabled = true
                    if state._novaWindow and state._novaWindow.ScreenGui then
                        state._novaWindow.ScreenGui.Enabled = true
                    end
                    if state.setMenuVisible then state.setMenuVisible(true) elseif state._novaWindow then state._novaWindow:SetVisible(true) end
                    if state._kbHud then state._kbHud.Visible = settings.Misc.KeybindsHUD ~= false end
                end)
                pcall(function()
                    if type(getgenv) == "function" then getgenv().VAVILON_GAME_SEEN = true end
                end)
            end,
        })
    else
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
                    pcall(function() if state._toast then state._toast("Anti Stomp is OFF - enable it in Misc", Color3.fromRGB(201, 74, 90)) end end)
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
    local _hbWidth = services._mathClamp(services._tonumber(settings.Hitbox.Width) or _hbBig, 1, 30)
    local _hbHeight = services._mathClamp(services._tonumber(settings.Hitbox.Height) or _hbBig, 1, 30)
    local _hbDepth = services._mathClamp(services._tonumber(settings.Hitbox.Depth) or _hbBig, 1, 30)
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
                if not grabbed and _hbEnabled and _hbMatch and not state._isWhitelisted(v) then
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
                        local big = { x = _hbWidth, y = _hbHeight, z = _hbDepth }
                        local hbTransparency = _hbTransparency
                        local hbColor = _hbColor or root.Color
                        if not c.part or not c.part.Parent or type(c.size) ~= "table" or c.size.x ~= big.x or c.size.y ~= big.y or c.size.z ~= big.z then
                            state._hbDestroyVisual(c)
                            local hbPart = services._instanceNew(services._strPart)
                            hbPart.Name = services._strHitbox
                            hbPart.Size = services._vector3New(big.x, big.y, big.z)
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

local function _espText(v, tag, hum, showHp, showDist, myRoot, root)
    local txt = v.Name
    if showHp and hum then
        txt = txt .. " " .. tostring(math.round(hum.Health)) .. "hp"
    end
    if showDist and myRoot then
        txt = txt .. " [" .. tostring(services._mathFloor((myRoot.Position - root.Position).Magnitude + 0.5)) .. "m]"
    end
    if state._isPriority(v) then
        txt = "[PRI] " .. txt
    elseif state._isWhitelisted(v) then
        txt = "[WL] " .. txt
    elseif state._isAutoTarget(v) then
        txt = "[AT] " .. txt
    end
    return txt
end

local _espBlack = services._color3FromRGB(0, 0, 0)
local _espWasOn = false
local _espInsetY = 0

services._esp = services._esp or {}
services._esp.frameLines = services._esp.frameLines or {}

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
    t.Font = Enum.Font.Code
    t.TextSize = 12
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
            for i = 1, 8 do services._esp.remove(d.c[i]) end
        end
        services._esp.remove(d.hb)
        services._esp.remove(d.hf)
        services._esp.remove(d.ab)
        services._esp.remove(d.af)
        services._esp.remove(d.tr)
        services._esp.remove(d.ll)
        services._esp.remove(d.tx)
        services._esp.remove(d.ix)
        if d.dmgPool then
            for _, e in services._ipairs(d.dmgPool) do services._esp.remove(e.tx) end
        elseif d.dmg then
            for _, e in services._ipairs(d.dmg) do services._esp.remove(e.tx) end
        end
        d.dmg = nil
        if d.sk then
            for _, line in services._ipairs(d.sk) do services._esp.remove(line) end
        end
        services._esp.remove(d.hd)
        services._esp.remove(d.hdG)
        o.d = nil
    end
    if o.highlight then services._esp.remove(o.highlight) o.highlight = nil end
    if o.billboard then services._esp.remove(o.billboard) o.billboard = nil end
    if o.billboardGui then services._esp.remove(o.billboardGui) o.billboardGui = nil end
    if o.gui then services._esp.remove(o.gui) o.gui = nil end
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
        if o.d then _espDestroy(o) end
        o.char = nil
        o.partsRefreshAt = 0
        o.bonesChar = nil
        o.beChar = nil
        o._espHidden = true
        o.root = root
        o.lastText = nil
        o.lastInfo = nil
        o.lastColor = nil
        o.skColor = nil
        o.nextText = 0
        o.nextInfo = 0
        o.lastHpKey = -1
        o.lastHpRaw = nil
        o.skChar = nil
        o.bones = nil
        local d = { c = {}, dmg = {}, sk = {} }
        d.dmgPool = {}
        for i = 1, 4 do
            local tx = _espNewText()
            services._esp.setTextSize(tx, 12)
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
        services._esp.setTextSize(entry.tx, 12)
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
    local _mathFloor = services._mathFloor
    local _mathClamp = services._mathClamp
    local _mathSqrt = services._mathSqrt
    local _mathTan = services._mathTan
    local _mathRad = services._mathRad
    local _mathMax = services._mathMax
    local _mathRound = services._mathRound
    local _mathRandom = services._mathRandom
    local _vector2New = services._vector2New
    local _color3FromRGB = services._color3FromRGB
    local _osClock = services._osClock
    local _pairs = services._pairs
    local _ipairs = services._ipairs
    local _pcall = services._pcall
    local _workspace = services._workspace
    local _players = services._players
    local _espSetLineFrom = services._esp.setLineFrom
    local _espSetLineTo = services._esp.setLineTo
    local _espSetThickness = services._esp.setThickness
    local _espSetColor = services._esp.setColor
    local _espSetPosition = services._esp.setPosition
    local _espSetSize = services._esp.setSize
    local _espSetTextSize = services._esp.setTextSize
    local _espSetTransparency = services._esp.setTransparency
    local _espSetTextTransparency = services._esp.setTextTransparency
    local _espRemove = services._esp.remove
    local espOn = settings.ESP.Enabled and settings.ESP.Active
    if not espOn then
        if state._espStopRender then state._espStopRender() end
        return
    end
    _espWasOn = true
    if state.EspForceRebuild then
        state.EspForceRebuild = nil
        state.EspPoolRebuild = 0
        for uid, o in _pairs(state.ESPPool) do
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
    local espMenuOpen = false
    if state._novaWindow and state._novaWindow.IsVisible then
        local okMenu, menuVisible = pcall(function() return state._novaWindow:IsVisible() end)
        espMenuOpen = okMenu and menuVisible == true
    end
    local espLook = settings.ESP.Look
    local espSkel = settings.ESP.Skeleton
    local espHeadDot = settings.ESP.HeadDot
    local cam = _workspace.CurrentCamera
    if not cam then return end
    local camPos = cam.CFrame.Position
    local vp = cam.ViewportSize
    local fovTan = _mathTan(_mathRad(cam.FieldOfView / 2))
    do
        local gi = services.GuiService:GetGuiInset()
        _espInsetY = gi.Y
    end
    if state._espMyChar ~= LocalPlayer.Character or (state._espMyRoot and state._espMyRoot.Parent ~= LocalPlayer.Character) then
        state._espMyChar = LocalPlayer.Character
        state._espMyRoot = state._espMyChar and state._espMyChar:FindFirstChild(services._strHRP)
    end
    local myRoot = state._espMyRoot
    local _nowPL = _osClock()
    for _, v in _pairs(state._espPl or {}) do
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
                    local espColor = settings.ESP.Color
                    if state._modSeen and state._modSeen[v.UserId] then
                        espColor = settings.ESP.ModColor
                    elseif state._isPriority(v) then
                        espColor = _color3FromRGB(255, 200, 90)
                    elseif state._isWhitelisted(v) then
                        espColor = _color3FromRGB(80, 255, 180)
                    elseif state._isAutoTarget(v) then
                        espColor = _color3FromRGB(255, 90, 90)
                    end
                    if not o or not o.d or previousRoot ~= root then
                        if o then _espHideDraw(o) end
                        state._espCreatePlayer(v, char, root, o)
                        o = state.ESPPool[v.UserId]
                        if o then services._esp.cacheParts(o, char, _nowPL) end
                    end
                    if o and o.d then
                    local hum = o.hum
                    local alive = not hum or hum.Health > 0
                    local pos2d, onScr = cam:WorldToViewportPoint(root.Position)
                    local pdOk = not myRoot or (myRoot.Position - root.Position).Magnitude <= settings.ESP.RenderDist
                    if not alive or not onScr or not pdOk then
                        _espHideDraw(o)
                    else
                        local d = o.d
                        if o.lastColor ~= espColor then
                            o.lastColor = espColor
                            _espSetColor(d.tx, espColor)
                            _espSetColor(d.ix, espColor)
                        end
                        o._espHidden = false
                        local distV = (camPos - root.Position).Magnitude
                        local boxH = _mathClamp(6.5 * (vp.Y / 2) / (fovTan * distV), 10, 900)
                        local boxW = boxH * 0.7
                        local x0 = pos2d.X - boxW / 2
                        local y0 = pos2d.Y - boxH / 2
                        local x1 = x0 + boxW
                        local y1 = y0 + boxH
                        local cl = _mathClamp(boxH / 3.2, 8, 90)
                        -- v458: cysense-style damage numbers - every health
                        -- drop on this player pops a "-N" above the box that
                        -- rises and fades out over ~1.1s
                        if settings.ESP.DmgNumbers then
                            local _nowD = _osClock()
                            local _hpN = (o.hvN and o.hvN.Value) or (hum and hum.Health or 0)
                            if o.hcN and o.hcN.Value < _hpN then _hpN = o.hcN.Value end
                            if o.lastHpRaw == nil then o.lastHpRaw = _hpN end
                            if _hpN < o.lastHpRaw - 0.5 and alive then
                                state._espSpawnDamage(o, d, _mathFloor(o.lastHpRaw - _hpN + 0.5), _nowD, pos2d.X, y0 - 6)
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
                                    _espSetPosition(e.tx, _vector2New(pos2d.X + e.dx, y0 - 6 - age * 42))
                                    _espSetTextTransparency(e.tx, _mathClamp(age / 1.1, 0, 1))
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
                            _espSetLineFrom(c[1], _vector2New(x0, y0)) _espSetLineTo(c[1], _vector2New(x0 + cl, y0))
                            _espSetLineFrom(c[2], _vector2New(x0, y0)) _espSetLineTo(c[2], _vector2New(x0, y0 + cl))
                            _espSetLineFrom(c[3], _vector2New(x1, y0)) _espSetLineTo(c[3], _vector2New(x1 - cl, y0))
                            _espSetLineFrom(c[4], _vector2New(x1, y0)) _espSetLineTo(c[4], _vector2New(x1, y0 + cl))
                            _espSetLineFrom(c[5], _vector2New(x0, y1)) _espSetLineTo(c[5], _vector2New(x0 + cl, y1))
                            _espSetLineFrom(c[6], _vector2New(x0, y1)) _espSetLineTo(c[6], _vector2New(x0, y1 - cl))
                            _espSetLineFrom(c[7], _vector2New(x1, y1)) _espSetLineTo(c[7], _vector2New(x1 - cl, y1))
                            _espSetLineFrom(c[8], _vector2New(x1, y1)) _espSetLineTo(c[8], _vector2New(x1, y1 - cl))
                            for i = 1, 8 do
                                _espSetColor(c[i], espColor)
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
                            local frac = _mathClamp(_hpV / _mathMax(_hpMax, 1), 0, 1)
                            local hpKey = _mathFloor(frac * 20 + 0.5)
                            if o.lastHpKey ~= hpKey then
                                o.lastHpKey = hpKey
                                _espSetColor(d.hf, _color3FromRGB(_mathFloor(255 * (1 - frac) + 0.5), _mathFloor(255 * frac + 0.5), 0))
                            end
                            _espSetPosition(d.hb, _vector2New(x0 - 8, y0))
                            _espSetSize(d.hb, _vector2New(4, boxH))
                            d.hb.Visible = true
                            if frac > 0 then
                                _espSetPosition(d.hf, _vector2New(x0 - 7, y0 + boxH * (1 - frac)))
                                _espSetSize(d.hf, _vector2New(2, boxH * frac))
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
                                local frac = _mathClamp(ar.Value / 100, 0, 1)
                                _espSetPosition(d.ab, _vector2New(x1 + 4, y0))
                                _espSetSize(d.ab, _vector2New(4, boxH))
                                d.ab.Visible = true
                                if frac > 0 then
                                    _espSetPosition(d.af, _vector2New(x1 + 5, y0 + boxH * (1 - frac)))
                                    _espSetSize(d.af, _vector2New(2, boxH * frac))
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
                                for _, sl in _ipairs(d.sk) do
                                    _espSetColor(sl, espColor)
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
                                            _espSetLineFrom(sl, _vector2New(pa.X, pa.Y))
                                            _espSetLineTo(sl, _vector2New(pb.X, pb.Y))
                                            show = true
                                        end
                                    end
                                    if sl and sl.Visible ~= show then sl.Visible = show end
                                end
                                for si = #bn + 1, #d.sk do
                                    if d.sk[si] and d.sk[si].Visible then d.sk[si].Visible = false end
                                end
                            else
                                for _, l in _ipairs(d.sk) do
                                    l.Visible = false
                                end
                            end
                        elseif #d.sk > 0 then
                            for _, l in _ipairs(d.sk) do
                                l.Visible = false
                            end
                        end
                        if espHeadDot then
                            local headHd = o.head
                            if headHd then
                                local ph, okh = cam:WorldToViewportPoint(headHd.Position)
                                if okh then
                                    _espSetPosition(d.hdG, _vector2New(ph.X - 6, ph.Y - 6))
                                    _espSetSize(d.hdG, _vector2New(12, 12))
                                    _espSetColor(d.hdG, espColor)
                                    d.hdG.Visible = true
                                    _espSetPosition(d.hd, _vector2New(ph.X - 2, ph.Y - 2))
                                    _espSetSize(d.hd, _vector2New(4, 4))
                                    _espSetColor(d.hd, espColor)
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
                        if espTracer and not espMenuOpen then
                            _espSetLineFrom(d.tr, _vector2New(pos2d.X, vp.Y))
                            _espSetLineTo(d.tr, _vector2New(pos2d.X, y1))
                            _espSetColor(d.tr, espColor)
                            d.tr.Visible = true
                        elseif d.tr.Visible then
                            d.tr.Visible = false
                        end
                        if espLook then
                            local head = o.head
                            if head then
                                local lookLen = _mathClamp(distV * 0.4, 1.5, 6)
                                local p1, ok1 = cam:WorldToViewportPoint(head.Position)
                                local p2, ok2 = cam:WorldToViewportPoint(head.Position + root.CFrame.LookVector * lookLen)
                                local okLen = (_vector2New(p2.X, p2.Y) - _vector2New(p1.X, p1.Y)).Magnitude <= _mathMax(vp.X, vp.Y) * 0.3
                                if ok1 and ok2 and okLen then
                                    _espSetLineFrom(d.ll, _vector2New(p1.X, p1.Y))
                                    _espSetLineTo(d.ll, _vector2New(p2.X, p2.Y))
                                    _espSetColor(d.ll, espColor)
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
                            local now = _osClock()
                            if now >= o.nextText then
                                o.nextText = now + 0.2
                                local nm = v.Name
                                if state._isPriority(v) then
                                    nm = services._tagPRI .. nm
                                elseif state._isWhitelisted(v) then
                                    nm = services._tagWL .. nm
                                elseif state._isAutoTarget(v) then
                                    nm = "[AT] " .. nm
                                end
                                if o.lastText ~= nm then
                                    o.lastText = nm
                                    d.tx.Text = nm
                                end
                            end
                            _espSetPosition(d.tx, _vector2New(pos2d.X, y0 - 18))
                            _espSetColor(d.tx, espColor)
                            d.tx.Visible = true
                        elseif d.tx.Visible then
                            d.tx.Visible = false
                        end
                        if espHealth or espArmor or espDist then
                            local now = _osClock()
                            if now >= o.nextInfo then
                                o.nextInfo = now + 0.2
                                local info = _espText(v, tag, hum, espHealth, espArmor, espDist, myRoot, root, o)
                                if o.lastInfo ~= info then
                                    o.lastInfo = info
                                    d.ix.Text = info
                                end
                            end
                            _espSetPosition(d.ix, _vector2New(pos2d.X, y1 + 4))
                            _espSetColor(d.ix, espColor)
                            d.ix.Visible = true
                        elseif d.ix.Visible then
                            d.ix.Visible = false
                        end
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
        local _nowS = _osClock()
        if _nowS - (state.EspStatLast or 0) >= 10 then
            state.EspStatLast = _nowS
            local _tracked, _drawn = 0, 0
            for _, o in _pairs(state.ESPPool) do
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
                    if plr ~= LocalPlayer and not state._isWhitelisted(plr) then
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
        if plr ~= LocalPlayer and not state._isWhitelisted(plr) and plr.Character then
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
    if state._novaWindow and state._novaWindow:IsVisible() then return end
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
    if not player or player == LocalPlayer or state._isWhitelisted(player) then return end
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
    if not state._silentGunWallClear(origin, aimPart, aimPos) then return end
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
    if not settings.TriggerBot.Enabled or (state._novaWindow and state._novaWindow:IsVisible()) then return end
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
    local ready = tplr and tplr ~= LocalPlayer and not state._isWhitelisted(tplr) and hum and hum.Health > 0 and tpart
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
        ready = tplr and tplr ~= LocalPlayer and not state._isWhitelisted(tplr) and hum and hum.Health > 0 and tpart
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
    state._setPlayerAutoTarget(uidL, false)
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
    if not player or not player.Parent or player == LocalPlayer or state._isWhitelisted(player) then return nil end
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
    if not best or state._isWhitelisted(best) then return end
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
        if state._isWhitelisted(plr) then return false end
        if state._isAutoTarget(plr) then return true end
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
local function _legacyInputBegan(input, gpe)
    if gpe then return end
    do
        -- v205: pause input handling while a C stack overflow storm is active
        local _stE = __ctnEnv.CTN_STORM_GET()
        if _stE and os.clock() < (_stE.t or 0) then return end
    end
    -- v305: the game-select overlay must be answered first
    if state._gameSelectOpen then return end
    local _keybindMenuOpen = state._novaWindow and state._novaWindow._keybindMenuOpen
    if _keybindCapture or _keybindMenuOpen then return end
    -- v441: mouse buttons dispatch binds exactly like keys
    -- v442: resolved through the safe enum map
    local _mouseBtnName = _mouseBtnNameOf(input.UserInputType)
    if input.UserInputType == Enum.UserInputType.Keyboard or _mouseBtnName then
        if _inputMatchesBind(input, settings.MenuKey) then return end
        if _inputMatchesBind(input, settings.Silent.Bind) and settings.Silent.Enabled and settings.Silent.Mode ~= "Always" then
            if settings.Silent.Mode == "Hold" then
                settings.Silent.Active = true
            else
                settings.Silent.Active = not settings.Silent.Active
            end
            if _updateFovCircle then _updateFovCircle() end
        end
        -- v201: hotkey presses mirror their state as toasts
        if _inputMatchesBind(input, settings.Speed.Bind) and settings.Speed.Enabled then
            settings.Speed.Active = not settings.Speed.Active
            if not settings.Speed.Active and LocalPlayer.Character then
                local h = LocalPlayer.Character:FindFirstChild("Humanoid")
                if h then h.WalkSpeed = 16 end
            end
            pcall(function() if state._toast then state._toast("Speed:  " .. (settings.Speed.Active and "ON" or "OFF"), settings.Speed.Active and themes[state.Current].Accent or Color3.fromRGB(110, 120, 140)) end end)
        end
        if _inputMatchesBind(input, settings.Jump.Bind) and settings.Jump.Enabled then
            settings.Jump.Active = not settings.Jump.Active
            if not settings.Jump.Active and LocalPlayer.Character then
                local h = LocalPlayer.Character:FindFirstChild("Humanoid")
                if h then h.JumpPower = 50 end
            end
            pcall(function() if state._toast then state._toast("Jump:  " .. (settings.Jump.Active and "ON" or "OFF"), settings.Jump.Active and themes[state.Current].Accent or Color3.fromRGB(110, 120, 140)) end end)
        end
        if _inputMatchesBind(input, settings.Spider.Bind) and settings.Spider.Enabled then
            settings.Spider.Active = not settings.Spider.Active
            pcall(function() if state._toast then state._toast("Spider:  " .. (settings.Spider.Active and "ON" or "OFF"), settings.Spider.Active and themes[state.Current].Accent or Color3.fromRGB(110, 120, 140)) end end)
        end
        if settings.Fly and _inputMatchesBind(input, settings.Fly.Bind) and settings.Fly.Enabled then
            settings.Fly.Active = not settings.Fly.Active
            pcall(function() if state._toast then state._toast("Fly:  " .. (settings.Fly.Active and "ON" or "OFF"), settings.Fly.Active and themes[state.Current].Accent or Color3.fromRGB(110, 120, 140)) end end)
        end
        if _inputMatchesBind(input, settings.Misc.ClickTPBind) and settings.Misc.ClickTP then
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
        if _inputMatchesBind(input, settings.Misc.NoClipBind) and settings.Misc.NoClip then
            settings.Misc.NoClipActive = not settings.Misc.NoClipActive
            -- v201: toast on noclip toggle
            pcall(function() if state._toast then state._toast("NoClip:  " .. (settings.Misc.NoClipActive and "ON" or "OFF"), settings.Misc.NoClipActive and themes[state.Current].Accent or Color3.fromRGB(110, 120, 140)) end end)
        end
        if _inputMatchesBind(input, settings.TriggerBot.Bind) and settings.TriggerBot.Enabled and settings.TriggerBot.Mode ~= "Always" then
            -- v456: the bind arms the trigger like Silent Aim - it no longer
            -- switches the checkbox on and off
            if settings.TriggerBot.Mode == "Hold" then
                settings.TriggerBot.Active = true
            else
                settings.TriggerBot.Active = not settings.TriggerBot.Active
            end
        end
        if _inputMatchesBind(input, settings.Strafe.Bind) then
            if settings.Strafe.Enabled then
                if _strafeTarget then
                    _strafeTarget = nil
                else
                    _strafeTarget = _strafePick()
                end
                if state.CurrentTab == "Hitbox" then
                    task.defer(function() if _showPageFn then _showPageFn("Hitbox") end end)
                end
            end
        end
        if _inputMatchesBind(input, settings.ESP.Bind) then
            if settings.ESP.Enabled then
                settings.ESP.Active = not settings.ESP.Active
                if state._espSyncRender then state._espSyncRender() end
            end
        end
        local _camToggleKey = settings.Camlock.ToggleKey
        if _inputMatchesBind(input, _camToggleKey) then
            if not settings.Camlock.Enabled then
                settings.Camlock.Enabled = true
                state.Values = state.Values or {}
                state.Values["cam_enabled"] = true
                if state._novaRequestRefresh then task.defer(state._novaRequestRefresh) end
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
table.insert(state.Connections, services.UIS.InputBegan:Connect(_legacyInputBegan))

local function _legacyInputEnded(input)
    -- v441: Hold binds release on mouse buttons too
    -- v442: resolved through the safe enum map
    if settings.Silent.Enabled and settings.Silent.Mode == "Hold" and _inputMatchesBind(input, settings.Silent.Bind) then
        settings.Silent.Active = false
        if _updateFovCircle then _updateFovCircle() end
    end
    -- v456: trigger bot Hold releases like Silent Aim
    if settings.TriggerBot.Enabled and settings.TriggerBot.Mode == "Hold" and _inputMatchesBind(input, settings.TriggerBot.Bind) then
        settings.TriggerBot.Active = false
    end
    if settings.Camlock.Enabled and settings.Camlock.Mode == "Hold" then
        if _inputMatchesBind(input, settings.Camlock.ToggleKey) then _camDisable() end
    end
end
table.insert(state.Connections, services.UIS.InputEnded:Connect(_legacyInputEnded))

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
    if state._applyAvatarVisualState then
        state._applyAvatarVisualState(char)
    else
        state._setHeadless(char, settings.Avatar.Headless)
        state._accSetHidden(char, settings.Avatar.NoAccessories)
    end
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

_applyTheme("Dark Purple")
pcall(function() _applyBackground(settings.Background.Preset, settings.Background.Custom) end)
pcall(function() if setfpscap then setfpscap(1000) end end)
_showPage("Overview")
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
        _keybindCapture = false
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
        pcall(function() if state._novaWindow then state._novaWindow:Destroy() end end)
        pcall(function() getgenv().VAVILON_UNLOAD = nil end)
        VAVILON_LOG("[Vavilon] Watchdog: cleaned up leftover visuals/threads")
    end)))
end
if type(getgenv) == "function" then
    getgenv().VAVILON_UNLOAD = function()
        _keybindCapture = false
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
            local _unloadHadCustom = state.activeAvatarTarget ~= nil or state._avatarAppliedNickname ~= nil
                or state._avatarPreviewModel ~= nil
                or (state._avatarOriginalAppearance and next(state._avatarOriginalAppearance) ~= nil)
            if state._avatarCleanup then
                pcall(state._avatarCleanup, { restoreAppearance = true, hadTarget = _unloadHadCustom })
            else
                state._clearAvatarTarget()
            end
            if not state._avatarCleanup and _lch then
                pcall(function()
                    state._setHeadless(_lch, false)
                end)
                pcall(function() state._accSetHidden(_lch, false) end)
                local extra = state.NovaUI and state.NovaUI.Extra
                if extra and type(extra.StopEmote) == "function" then pcall(extra.StopEmote, _lch) end
                if extra and type(extra.SetKorblox) == "function" then
                    pcall(extra.SetKorblox, _lch, false)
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
        pcall(function() if state._novaWindow then state._novaWindow:Destroy() end end)
        local _extra = state.NovaUI and state.NovaUI.Extra
        if _extra and type(_extra.Unload) == "function" then pcall(_extra.Unload) end
        getgenv().VAVILON_GAME_SEEN = nil
        getgenv().VAVILON_DRAWINGS = {}
        getgenv().VAVILON_HOOKS = {}
        getgenv().VAVILON_UNLOAD = nil
    end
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
	f.BackgroundColor3 = Color3.fromRGB(11, 12, 16)
	f.BackgroundTransparency = 0.1
	f.BorderSizePixel = 0
	f.TextColor3 = Color3.fromRGB(201, 74, 90)
	f.TextSize = 12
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
