-- =====================================================================
-- VAVILON - HOOD CUSTOMS FEATURE LAYER
-- =====================================================================
-- This file is loaded ONLY after "Hood Customs" is picked in the
-- game-select menu (main.lua fetches and runs it). Da Hood never
-- downloads or runs this file, and the Da Hood paths in main.lua are
-- untouched - this is the "two scripts, one menu" split.
--
-- Confirmed Hood Customs internals used here:
--   * silent aim  - HC clients report the aim point through a separate
--                   MainEvent:FireServer("GetMousePos", pos) packet; the
--                   hook below chains ON TOP of the hook main.lua already
--                   installed, so both stay alive
--   * downed/K.O  - HC keeps K.O state in the character like Da Hood
--                   ("K.O" value / BodyEffects), with humanoid fallback
--   * ping-based auto prediction for the HC silent
-- Everything is defensive: pcall-wrapped, logs only when
-- getgenv().VAVILON_DEBUG is on.
-- =====================================================================

local okEnv, genv = pcall(function() return getgenv() end)
if not okEnv or type(genv) ~= "table" then return end
local BR = genv.VAVILON_BRIDGE
if type(BR) ~= "table" or type(BR.state) ~= "table" or type(BR.services) ~= "table" or type(BR.settings) ~= "table" then
    pcall(function() print("[Vavilon HC] bridge missing - layer not loaded") end)
    return
end

local state = BR.state
local services = BR.services
local settings = BR.settings
local players = services.Players
local lp = players.LocalPlayer
local camera = workspace.CurrentCamera

local function dbg(...)
    if getgenv().VAVILON_DEBUG then
        pcall(function() print("[Vavilon HC]", ...) end)
    end
end

dbg("layer loading (place " .. tostring(game.PlaceId) .. ")")

-- ---------------------------------------------------------------------
-- ping
-- ---------------------------------------------------------------------
local function getPing()
    local ok, v = pcall(function()
        local stats = game:GetService("Stats")
        local net = stats:FindFirstChild("Network")
        local item = net and net:FindFirstChild("ServerStatsItem")
        local ping = item and item:FindFirstChild("Data Ping")
        if ping then return math.max(ping:GetValue(), 0) end
        return 60
    end)
    if ok and type(v) == "number" then return v end
    return 60
end

-- ---------------------------------------------------------------------
-- downed / alive checks (defensive: HC may use either structure)
-- ---------------------------------------------------------------------
local function isDowned(char)
    if not char then return true end
    local ok, res = pcall(function()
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
    if ok then return res end
    return true
end

local function aimPartOf(char)
    local ok, part = pcall(function()
        local want = (settings.Silent and settings.Silent.AimPart) or "Head"
        return char:FindFirstChild(want) or char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Head")
    end)
    if ok and part then return part end
    return nil
end

-- ---------------------------------------------------------------------
-- HC silent target pick - same contract as the Da Hood silent:
-- closest to the cursor inside the FOV circle, optional wall/knock
-- checks, manual or ping-based prediction
-- ---------------------------------------------------------------------
local function getHcAimPos()
    local s = settings.Silent
    if not s or not s.Enabled then return nil end
    if s.Mode == "Hold" and not s.Active then return nil end
    local okM, mouse = pcall(function() return lp:GetMouse() end)
    if not okM or not mouse then return nil end
    local inset = 36
    pcall(function() inset = services.GuiService:GetGuiInset().Y end)
    local mx, my = mouse.X, mouse.Y + inset
    local fov = (s.FOV or 1000)
    local cam = workspace.CurrentCamera
    if not cam then return nil end

    local bestPart, bestDist
    for _, plr in ipairs(players:GetPlayers()) do
        if plr ~= lp then
            local okT = pcall(function()
                local c = plr.Character
                if not (c and c.Parent) then return end
                local hum = c:FindFirstChildOfClass("Humanoid")
                if not hum or hum.Health <= 0 then return end
                if s.Knock and isDowned(c) then return end
                local part = aimPartOf(c)
                if not part then return end
                local sp, onScreen = cam:WorldToViewportPoint(part.Position)
                if not onScreen then return end
                local d = math.sqrt((sp.X - mx) ^ 2 + (sp.Y - my) ^ 2)
                if d > fov then return end
                if s.Wall then
                    local rParams = RaycastParams.new()
                    rParams.FilterType = Enum.RaycastFilterType.Exclude
                    local mine = lp.Character
                    local filter = { camera }
                    if mine then table.insert(filter, mine) end
                    rParams.FilterDescendantsInstances = filter
                    local hit = workspace:Raycast(cam.CFrame.Position, part.Position - cam.CFrame.Position, rParams)
                    if hit and not hit.Instance:IsDescendantOf(c) then return end
                end
                if not bestDist or d < bestDist then
                    bestDist = d
                    bestPart = part
                end
            end)
            if not okT then dbg("target scan error") end
        end
    end
    if not bestPart then return nil end

    local pred = s.Prediction or 0
    if s.AutoPrediction then
        pred = math.clamp(getPing() / 1000, 0, 0.35)
    end
    local pos = bestPart.Position
    if pred and pred > 0 then
        pcall(function()
            local vel = bestPart.AssemblyLinearVelocity or bestPart.Velocity
            if vel then pos = pos + (vel * pred) end
        end)
    end
    return pos
end

-- ---------------------------------------------------------------------
-- namecall hook - CHAINS on top of main.lua's hook (its function is what
-- currently sits in the metatable, so capturing it preserves the chain)
-- ---------------------------------------------------------------------
if not state._hcSilentHooked then
    pcall(function()
        local mt = getrawmetatable(game)
        local old = mt.__namecall
        setreadonly(mt, false)
        mt.__namecall = function(self, ...)
            local okC, method = pcall(getnamecallmethod)
            if okC and method == "FireServer" and typeof(self) == "Instance" and self.Name == "MainEvent" then
                local args = { ... }
                if args[1] == "GetMousePos" then
                    local okA, pos = pcall(getHcAimPos)
                    if okA and pos then
                        args[2] = pos
                    end
                end
                return old(self, unpack(args))
            end
            return old(self, ...)
        end
        setreadonly(mt, true)
        state._hcSilentHooked = true
        getgenv().VAVILON_HC_UNHOOK = function()
            pcall(function()
                setreadonly(mt, false)
                mt.__namecall = old
                setreadonly(mt, true)
            end)
            state._hcSilentHooked = false
        end
        dbg("GetMousePos hook installed (chained)")
    end)
    if not state._hcSilentHooked then
        dbg("namecall hook FAILED - executor without metatable access?")
    end
end

-- ---------------------------------------------------------------------
-- keep the camera reference fresh (respawn-safe)
-- ---------------------------------------------------------------------
task.spawn(function()
    while state._hcLayerLoaded do
        pcall(function()
            if not camera.Parent then camera = workspace.CurrentCamera end
        end)
        task.wait(2)
    end
end)

state.HcLayer = true
dbg("Hood Customs layer loaded")
if state._toast then
    pcall(function() state._toast("Hood Customs layer loaded") end)
end
