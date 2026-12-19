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
                pcall(function() print("[Vavilon HC]", unpack(args)) end)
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
            local m = lp:GetMouse()
            if not m then return nil end
            local mx, my = m.X, m.Y + (hcState._hcInsetY or 36)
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
            if not s or not s.Enabled then
                local _nowI = os.clock()
                if _nowI - (hcState._hcInertDbgAt or 0) > 5 then
                    hcState._hcInertDbgAt = _nowI
                    dbg("silent inert: Enabled=" .. tostring(s and s.Enabled) .. " (toggle is OFF in the Silent tab)")
                end
                return nil
            end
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
                        if _apart and (not s.Wall or _hcWallClear(_apart, _achar)) then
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
                                        local _mP = lp:GetMouse()
                                        local _dP = _mP and math.sqrt((_spP.X - _mP.X) ^ 2 + (_spP.Y - (_mP.Y + (hcState._hcInsetY or 36))) ^ 2) or 0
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
                local c = _lastTarget and _lastTarget.Character
                local part = c and c.Parent and aimPartOf(c) or nil
                if part then
                    local okV, sp = pcall(function()
                        local cam = workspace.CurrentCamera
                        return cam and cam:WorldToViewportPoint(part.Position) or nil
                    end)
                    if okV and sp and sp.Z > 0 then
                        local m0 = lp:GetMouse()
                        local d0 = m0 and math.sqrt((sp.X - m0.X) ^ 2 + (sp.Y - (m0.Y + (hcState._hcInsetY or 36))) ^ 2) or 0
                        local fov0 = s.FOV or 1000
                        if d0 <= fov0 and ((s.MaxDist or 0) <= 0 or (part.Position - cam.CFrame.Position).Magnitude <= s.MaxDist) and (not s.Wall or _hcWallClear(part, c)) then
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
            local okM, mouse = pcall(function() return lp:GetMouse() end)
            if not okM or not mouse then
                dbg("full scan exit: GetMouse pcall failed")
                return nil
            end
            local mx, my = mouse.X, mouse.Y + (hcState._hcInsetY or 36)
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
                        if not onScreen then return end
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
                        local _md = s.MaxDist or 0
                        if _md > 0 and _wd > _md then return end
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
                                    print("[Vavilon HC] K.O flow packet: " .. cmd .. " [" .. method .. "]" .. (#_parts > 0 and " " .. table.concat(_parts, ", ") or ""))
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
            hcState._hcInsetY = 36
            while hcState._hcLayerGen == _camGen and not hcState._killed do
                pcall(function()
                    if not camera.Parent then camera = workspace.CurrentCamera end
                    local _ix = hcServices.GuiService:GetGuiInset()
                    hcState._hcInsetY = (_ix and _ix.Y) or 36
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

