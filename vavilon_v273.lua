--!nolint
local __vavilon_ok, __vavilon_err = xpcall(function()
if not LPH_OBFUSCATED or LPH_OBFUSCATED == nil then
    function LPH_JIT_MAX(...) return ... end
    function LPH_NO_VIRTUALIZE(...) return ... end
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
                        pcall(print, "[Vavilon] C stack overflow storm - loops paused " .. tostring(math.floor(_pause)) .. "s (hit " .. tostring(_stormEnv.n) .. ")")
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
                        pcall(print, "[Vavilon] storm: hooks temporarily removed (index/namecall/spread)")
                        -- v227: re-arm hooks only if no NEW storm hit moved the
                        -- pause forward while they were out (token check)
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
                            pcall(print, "[Vavilon] storm: hooks restored")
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
            if _didU then pcall(print, "[Vavilon] Re-inject: previous hook layer removed before re-hook (anti-stack)") end
        end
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
    AccT = setmetatable({}, { __mode = "k" }),
}

-- v225: C stack overflow storm guard for UI/event callbacks. The v205/v206
-- storm gate covered the game-loop features only - the raw "C stack overflow"
-- flood in F9 (traces at the resize/drag InputEnded, spectate CharacterAdded,
-- checkbox/slider factories) came from callbacks that sat OUTSIDE the gate.
-- state._sfy routes any callback through the same backoff: pause, drop the
-- metamethod hooks on the first hit, count hits. state._sfyStorm applies the
-- backoff for an already-caught error message.
do
    local function _stormHit()
        local _stE = type(getgenv) == "function" and getgenv().VAVILON_STORM or nil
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
            pcall(print, "[Vavilon] C stack overflow storm (UI/event callback) - loops paused " .. tostring(math.floor(_pause)) .. "s (hit " .. tostring(_stE.n) .. ")")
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
            local _stE = type(getgenv) == "function" and getgenv().VAVILON_STORM or nil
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
                warn("[Vavilon] callback error:", _scMsg)
            end
        end
    end
end

-- v186: make the running build identifiable in F9 - several "it does not
-- work" reports were actually stale/cached builds. This line MUST appear
-- right after injection.
state.Version = "v273"
state._bootClock = os.clock()
print("[Vavilon] " .. state.Version .. " loaded - V273 GEO-MOUNT: long gun skins whose catalog CFrame is missing or wrong no longer hold 90/180 deg off (the pink candy DB pointed backwards at the hand, the christmas DB pointed straight up beside it) - the mount is now derived from the skin mesh own geometry: the clone bbox long axis maps onto the weapon barrel axis (Muzzle/Aim part when present, else the Default part own long axis) and the mesh authored up maps onto the weapon grip side read from the Handle, then the bbox step gives every long skin its own size-based centering; baked changer frames and learned real game mounts always win over the geometry fallback, knives keep their tuned tables, new GeoMount line in F9. RE-INJECT GUARD: a re-inject on a live client now removes the previous session's metamethod hook layer BEFORE installing the new hooks (eject + re-inject used to stack a dead hook layer into the chain, and every game call then burned double C stack - that is where the post-eject storms came from), the shared storm counter resets on every fresh load (no inherited 30-90s pauses and no stuck hooks-off flag), the logo glow tween loop is pcall-wrapped (no more loadstring:4221 stack-overflow lines in F9), eject stamps the time and a fresh re-inject gives the skin engine a short grace period. MOUNTPOS diag executor-proof: the rotation-deviation check no longer reads CFrame m-components (this executor rejects rel.m00 - that is what the MountPos diag FAILED: m00 is not a valid member of CFrame line in the v239 log was); the angle now comes from ToAxisAngle with a look-vector fallback, and a failed angle no longer kills the whole MountPos line (rel=/c0= always print now, only the ROT~ suffix is skipped), diag names fall back to the cloned folder entry instead of ?. LEARNED GAME MOUNTS: the script now learns the real mount offsets the game itself uses - while you play with game skins equipped (or in Backpack), a passive scan records the skin root offset vs the tool part for every game-mounted skin (printed as MountLearn lines in F9), and every later apply of the same skin replays that real game offset instead of the identity guess - the compare-with-original fix: identity mounting is replaced by the game own numbers wherever the game has shown them once (the learner watches EVERY player in the server - a skin you do not own still gets its real game mount learned when someone else holds it; the whole-rig root is now picked topologically, the part no internal weld points into, instead of the first part - that alone fixes many crooked whole-rig skins; the learned table survives eject and re-inject). MOUNTPOS SELF-DIAG: the MountPos report prints its own failure reason now (it never appeared in any log even after the clamp fix - now a failed or broken step says so in F9 instead of dying silently). FREEZE GUARDS: MountPos prints once per skin+tool pair (a print on every apply during Random-Skin spam could lock the client), skin clones are Massless and stripped of particles/trails/beams/lights, whole-rig mounts capped at 100 parts. BASELINE GAME-STYLE MOUNTING: the skin folder entry is now cloned WHOLE (a Model rig comes with all its parts and the welds between them - the same way the game itself mounts skins, which is why game skins always hold straight), the rig root is welded to the tool part with identity like the game, plain Part/Union skins are cloned too (Zombie2026-style folders no longer path=NONE or hidden), CFrame printing fixed for executors where GetComponents silently fails (POS/rel/c0/c1 were coming back empty; now via tostring), MOUNT SCAN reads Weld/Motor6D C0/C1 (real game mount offsets, even from Backpack), MountPos apply lines carry c0=, MountPos report on every skin apply, dump now delivered via clipboard + vavilon_dump.txt + on-screen box (works even when the executor swallows print), MountPos lines buffered in shared.VavilonMountLog + getgenv().VAVILON_MOUNTLOG(), skin engine retries init after a load-time storm, dump: original POS position + anim + sound collected for EVERY mesh skin incl. knives, MountPos report on every skin apply, storm freeze fix: hooks re-dropped on every overflow hit + guarded restore, longer pauses (30-90s), UI sounds + drag gated, warn anti-spam, MountCheck crooked-hold reports, mesh-less skins hidden, MOUNT position copy (vskin), gun resolver: Flint/Uzi/SG/Drum-Shotgun/FT/Launcher part names, eject fully strips skins, AT fires with every armed gun, SkinModules module engine disabled (freeze fix). UNLOCK SCAN: one-time client scan (8s after load) for where the game stores skin ownership - the case/crate UI screens in PlayerGui and every data value mentioning skin/case/crate or a known skin name; the UnlockScan lines in F9 show the exact paths the next unlock step will patch. VALUE19 WATCHER GUARD: the Heartbeat skin watcher now runs one pass at a time - re-entrant passes during Random-Skin spam used to stack up and blow the C stack (loadstring:2559 - function value19), the pass body is pcall-wrapped, a pass is skipped while storm hooks are off, and a failed pass backs the watcher off 5s instead of escalating the storm to 30s and 90s pauses. SKIN UNLOCK PASS 1: the scan found the ownership storage DataFolder.Skins - the script now writes every skin name it can collect from the shop and case UI into that value client-side so the case UI treats all skins as owned and the game mounts them itself with the real offsets, every server-side reset of the value is printed with its full content and the unlock is re-applied up to 5 times, getgenv dot VAVILON_SKINS_ORIG restores the original value. SKIN UNLOCK PASS 2: the plain array write did not move the case UI - the value is now written immediately at load and rewritten every time the WeaponSkins GUI opens, and beside the plain skin names it now offers composite variants (Weapon colon Skin, bracketed Weapon Skin, glued WeaponSkin) derived from the entry frames, since the UI may expect the weapon and the skin in one id. SKIN UNLOCK PASS 3 RECON: the locks stayed even with the writes accepted and normalized by the game - so the lock state lives elsewhere - this pass dumps the full DataFolder, scans ReplicatedStorage for skin case crate equip remotes, and on the first UI open prints the attributes and child tree of two real skin entries with visibility flags - that is where the lock element or owned flag will show. SKIN UNLOCK PASS 4: the recon found the lock - it is the LockImageLabel plus the Cover overlay on each entry, no Owned attribute exists - so the script now hides both on every entry while the WeaponSkins UI is open, locked entries then look and click like owned ones, click a locked skin and try to equip, and the Inventory folder is dumped too in case ownership lives there. SKIN UNLOCK PASS 5: clicking a locked skin with the lock hidden still does not equip so the click is validated either by a server remote call or by client-side logic - the script now watches every FireServer and InvokeServer call through the ONE existing hook layer (no second hook layer - storm lesson) and prints the remote path plus the first arguments, rate limited, deduped per remote and hard capped, MainEvent calls are logged too because the equip may ride the MainEvent remote, getgenv dot VAVILON_SKINWATCH true re-arms the watch after the cap, every weapon value in DataFolder Inventory now has a change watcher so an equip that flips a value shows as inv-changed - click a locked skin once, then click an owned skin once for comparison, and send every SkinRemote and inv-changed line from F9. SKIN UNLOCK PASS 6: the watch caught no remote calls on clicks so the equip is decided purely client-side and the owned set lives in a client table fed at join - this pass dumps every other DataFolder folder including Information and require-scans the ReplicatedStorage ModuleScripts for tables that mention known skin names to locate the skin catalog and the owned flag, also rejoin the game fresh with this version so the join-time remote that delivers the owned skins shows up as a SkinRemote line. SKIN UNLOCK PASS 7: the fresh join proved the owned skins arrive by DataFolder replication with no remote and the UI caches them once at its start - this pass deep-dumps the SkinModules catalog (weapon keys, one full skin entry with every field, and every function inside it in case an equip function can be called directly), requires and walks the ModuleScripts inside PlayerGui where the skin UI logic lives, and arms click loggers on the entry Buttons so every press on a skin prints a click line - also click the Buy or Purchase button on a locked skin once while this runs, the watch will show the exact remote and arguments the purchase path uses. SKIN UNLOCK PASS 8: buying a case cracked the format open - the purchase wrote DataFolder Skins as a dictionary keyed by bracketed weapon name with a table of skin names set to 1, like bracket Rifle bracket holding Battleworn Purple at 1, so every plain array write could never match what the UI reads - the writer now builds the full dictionary from the SkinModules catalog (every weapon key, every skin name inside it), merges whatever the server wrote before, and writes that dictionary on load and on every UI open, and the click loggers now print the real skin entry name read from the SkinName label instead of the container name. SKIN UNLOCK PASS 9: the dict write was accepted and the server kept it, but the game normalizer wrapped our bracketed weapon keys a second time into double brackets like bracket bracket AK47 bracket bracket - it adds the brackets itself, so the writer now keys every weapon by its bare name straight from SkinModules and adds a bracketed alias next to it, merged keys from the server are stripped of all brackets first so the catalog and the server copy collapse into one clean entry, and after any server reset that leaves the value empty or non dictionary the writer re-applies the dict after 3 seconds - rejoin a fresh server with this version so the skin UI reads the dict at its own start. SKIN UNLOCK PASS 10: the UI now treats every skin as owned and the sell dialog opens, but the equip click still does nothing, so this pass dumps the game handlers connected to each skin entry Button through getconnections with their script, function info, string constants and table upvalues - the equip owned check and its key format live in there, also hold the weapon in your hands when you click a skin, and once try to equip the really owned Battleworn Purple on the Rifle and once a locked one like Electric on the Double Barrel SG, and send every clicon clisc clicst and cliuv line from F9. SKIN UNLOCK PASS 11: the handler dump only caught our own logger because the budget burned on it, so now every connection whose constants mention UnlockSkins is skipped, four button events are dumped (click down up activated), each unique handler is dumped once with its script, constants and the keys of its table upvalues which is where the cached owned set and its key format will show, budget raised to 600 lines. SKIN UNLOCK PASS 12: the pass-11 dump finally caught the real handler - it sits on Activated inside PlayerGui Framework and its constants show it calls EquipWeaponSkins FireServer, but no SkinRemote line ever appeared so the owned check inside returns before the remote fires - this pass prints every handler upvalue with its NAME and raw value because the weapon and skin names and the owned check data live in strings and numbers there, it also searches the game tree for a dedicated EquipWeaponSkins remote and prints its path, and 12 seconds after load it fires three probes: the control with the really owned Battleworn Purple on Rifle through MainEvent, then locked Electric on Double-Barrel SG through MainEvent, then the dedicated remote if one was found - hold the weapon in your hands while loading so a success shows as the skin mounting, send every cliun cliuk equipr and equiptry line. SKIN UNLOCK PASS 13: two fixes from the v256 log - first, this executor returns the upvalue VALUE instead of the NAME from debug.getupvalue, so the cliun name= lines actually printed the values with nil beside them - the dump now reads the real values straight from getupvalues and every table upvalue dumps its full CONTENTS as cliuq lines with the actual string and number values like Rarity equals Common, not just key names; second, SkinModules and Inventory key the weapons WITH brackets like bracket Rifle bracket while DataFolder Skins stores bare names, so the probe weapon format may be wrong - the probes now fire four combos two seconds apart: control Battleworn Purple on Rifle bare then bracketed, then locked Electric on Double-Barrel SG bare then bracketed, each probe prints sent ok or the exact error right after firing, and the SkinRemote dedupe cap is raised so every probe call shows its own SkinRemote line; the key question stays the same: did the control probe visually mount Battleworn Purple on the Rifle you were holding - that one answer decides whether the server accepts MainEvent equips at all, send every cliun cliuq equipr equiptry and SkinRemote line. SKIN UNLOCK PASS 14: the v257 probes all fired while no weapon was in the hands (the log shows the Rifle was bought only after the probes), so the server may have silently ignored them - the probes now repeat every 30 seconds for 8 rounds, every round first re-arms the skin remote watch and prints its state as an equipwatch line, then reads the weapon actually held in the hands (the Tool in the character) and fires EquipWeaponSkins for Battleworn Purple and Electric in both the held name and the bare stripped name, each with its own sent ok or exact error line - hold the Rifle or the Double-Barrel SG in your hands for a couple of minutes and the rounds keep probing, the key answer stays the same: did Battleworn Purple visually mount on the Rifle in your hands - send every equipwatch equiptry and SkinRemote line. SKIN UNLOCK PASS 15: the v258 log revealed the real equipped-skin storage - DataFolder Information EquipSkins is a dictionary like bracket Rifle bracket to Battleworn Purple and it contained exactly the one skin that actually equips, so the game mounts from THIS value when the weapon is drawn - this pass prints the value as an equipskins line, watches every change to it, and writes it client-side for every weapon in SkinModules using a real skin name from each weapon own catalog merged with whatever the server keeps, plus the probe bare-name strip is now a plain find and sub because the old bracket pattern never produced a bare name in the v258 log and the bare probes never fired, and a small pause now separates the two probe calls so the watch rate limit stops eating the second SkinRemote line - the key question: does a client-side EquipSkins write make the game mount the skin on a weapon you do not own. SKIN UNLOCK PASS 16: the pass-15 EquipSkins writer stayed silent - the current line printed but no write line ever appeared, so the merge died somewhere inside a silently swallowed pcall - this pass reports every step of the merge as its own equipskins line (decoded key count, catalog weapon count, how many weapons were added, the exact encode error if any, the write itself, or an explicit no-change skip), any crash prints its exact error, the whole merge is re-runnable from the console with getgenv dot VAVILON_EQSKINS, and it retries every 10 seconds up to 5 times until the value holds more than one weapon - the moment a WROTE line appears in F9, draw the Double-Barrel SG: if the game mounts from EquipSkins the skin goes on without server approval SKIN UNLOCK PASS 17: the v260 writer worked but set nothing - EquipSkins already held the Rifle key and SkinModules only holds the 11 inventory weapons, so every run ended in a no-change skip - the writer now SETS a skin for every weapon whose EquipSkins slot is nil or false instead of only adding missing keys, legit server-written skin names are kept, and the changed watcher now auto re-writes the whole set a moment after the server resets or trims the value - the moment a WROTE line appears, draw the Double-Barrel SG: if the game mounts from EquipSkins the skin goes on even when you do not own it SKIN UNLOCK PASS 18: the v261 log proved the writer never matched a single weapon - set 0 kept 0 means the SkinModules folder children are NOT named with brackets like bracket Rifle bracket, the bracketed names in the module probe lines come from inside the required table, so the bracket check matched nothing and nothing was ever set - the writer now strips brackets from every child name and writes the EquipSkins key as bracket bare name bracket, so a child named Rifle becomes bracket Rifle bracket no matter how the folder names it, and a sample line prints the first three child to key mappings so the next log proves the mapping - watch for WROTE then draw the Double-Barrel SG. SKIN UNLOCK PASS 19: the v262 log is a breakthrough - the writer finally WROTE and the server ACCEPTED AND KEPT the client-side EquipSkins value (the 12 junk keys stayed in the value for minutes with no server reset) - but the weapons were taken from the SkinModules FOLDER CHILDREN and those turned out to be CATEGORIES like Icon Crate2 Knives Meshes GunModels Wallets Masks Houses Bats Stomps, so the written keys were junk with no real weapon keys like [Rifle] or [Double-Barrel SG] and there was nothing for the game to mount - the writer now requires the SkinModules ModuleScript ITSELF which returns the real catalog of 27 bracketed weapon keys ([Rifle] [Shotgun] [Double-Barrel SG] [TacticalShotgun] and the rest), picks a real skin name from each weapon own catalog table, sets every nil or false slot, and DROPS the junk keys the v262 run wrote - watch for the sample line showing [Rifle]=> and WROTE with 27 weapon keys, then draw the Double-Barrel SG. SKIN UNLOCK PASS 20: the auto-assign is REMOVED - the user wants to equip skins by hand, not receive random ones - now clicking a skin in the case UI writes THAT skin into the equip cell for THAT weapon (a click-equip line appears in F9 right after the click), then draw that weapon and the skin should mount, no skin is ever assigned by itself anymore - also the v263 log caught two script sessions fighting each other (the old session re-added the junk keys the new session dropped, WROTE alternated between 27 and 37 keys - that only happens when the script was re-injected into the same server without a rejoin, a FRESH REJOIN fixes it, one session only. SKIN UNLOCK PASS 21: the v264 log proved the last missing piece - a click-equip line appeared for every clicked skin and the server KEPT the EquipSkins value, but nothing mounted on draw - the game checks skin OWNERSHIP at the draw itself, not in the EquipSkins cell, so a client write can never make the game mount a skin the player does not own - therefore the script now mounts the clicked skin VISUALLY itself: clicking a skin in the case UI still writes EquipSkins (kept for compatibility) and now also hands THAT weapon and THAT skin to the script own proven skin engine - the same engine that already holds Golden straight on the Knife - texture skins are painted by TextureID, mesh skins are cloned whole and welded with the learned game mount offsets (MountLearn), and the skin watcher keeps the skin on every later draw even when the weapon was not in the hands at the click moment - new F9 lines: skin-apply shows the result of every click apply - a click also enables the skin engine when it was off - eject still strips every skin. SKIN UNLOCK PASS 22: the v265 log exposed WHY the click-applied skins hold crooked - the MountLearn learner was eating its own tail: the clones the skin engine welds into the tools were recorded by the learner as GAME mounts (the learned rel numbers match our own apply lines, not the game own welds), so every later apply of the same skin replayed the script own crooked guess back at itself and the crookedness got locked in - from now on every part of a script-made skin clone carries a VavilonClone marker and the learner refuses to record any mount whose root wears that marker, only REAL game welds get learned (own tools with real game skins and every other player in the server) - the poisoned learned table is abandoned too: this version reads a fresh table, so the crooked numbers the old session memorized are gone and real game mounts re-learn within seconds of play - if a skin still holds crooked, its true game offset simply has not been seen yet: the moment that skin is held the way the game mounts it (by you or by anyone in the server), the offset is learned once and every later apply replays it. NATIVE EQUIP PATH: the unlock was always meant to make the GAME mount the skin itself (straight holds, real animations, no mixing between skins) - the server already keeps our full skin catalog in DataFolder.Skins, so v266 fires the REAL equip remote directly on every click (EquipWeaponSkins weapon skin - exactly the call the game own handler makes), and the old hard-coded probes now re-fire the USER chosen skin instead of fighting it with Battleworn Purple and Electric - the crooked clone fallback is OFF by default (no more crooked clones and no mixed skins by default), if the native mount does not go through set getgenv dot VAVILON_CLONE_FALLBACK = true and click the skin again to bring the visual clone engine back - new F9 line: skin-native shows the native equip send of every click. SKIN UNLOCK PASS 23: the v266 log showed the native remote firing and the server keeping every choice while the ammo counters dropped (the weapons WERE in the hands) - but the game mounts a skin only at the DRAW itself: holding a weapon while clicking changes nothing until the weapon is put away and drawn again - this pass closes the loop: every draw of a weapon re-fires the native equip for THAT weapon from its EquipSkins slot (skin-draw line in F9) and 2 seconds later prints a native-check verdict: GAME MOUNTED means the game puts the chosen skin on unowned weapons itself and the unlock works, no game mount means the draw check refuses unowned skins and the next pass moves to the server-side ownership route - draw the weapon you clicked a skin for and send the skin-draw and native-check lines. SKIN UNLOCK PASS 24: the v267 log gave the verdict - the weapon WAS drawn, the native equip re-fired true/true and still no game mount, so the draw check refuses unowned skins and the server silently ignores the equip of a skin the player does not own - the mount itself is CLIENT side (the skin models live in ReplicatedStorage SkinModules and get welded at draw), so this pass scans the Lua heap with getgc for every function whose constants mention EquipSkins or EquipWeaponSkins, each unique hit prints its source and dumps its table upvalues where the owned set lives, re-runnable with getgenv dot VAVILON_FUNSCAN - send every funscan line. SKIN UNLOCK PASS 25: the v268 scan compared constants exactly and caught only 4 functions - two were our own helpers and only EquippedCustomStomp on Framework line 376 and OpenWeaponSkinsGUI on Framework line 4765 are real game code, so the draw-mount code reads EquipSkins another way - this pass widens the hunt: constants are matched by SUBSTRING (EquipSkins, EquipWeaponSkins, WeaponSkins, SkinModules, DataFolder), Framework functions whose constants carry Skin plus Clone plus Weld or Handle get tagged as mount candidates, every hit now also prints its string constants so the mounting code is recognized by what it references, upvalue tables dump 16 values and one level deeper, our own loadstring code is skipped, budget raised to 400 lines - rejoin fresh with this version, let the auto scan fire, click a skin, draw the weapon, then send every funscan line including every cst line. SKIN UNLOCK PASS 26 IN THE SAME BUILD - AUTO UNLOCK ATTEMPT: this is no longer scan only - during the same scan every found function whose table upvalue holds a weapon-keyed map (keys in brackets, boolean values, at least one false) gets that map PATCHED to full ownership from the DataFolder Skins catalog right on the spot, each patch prints an ownpatch line in F9 - if the equip gate or the draw check reads one of those tables the unlock goes through immediately and the skin mounts NATIVELY by the game itself (straight hands, real animations, no mixing) without any clone - so just rejoin fresh with this version, click a skin, draw the weapon: either it mounts or the log shows exactly which table the game reads instead. SKIN UNLOCK PASS 27 - THE WORKING ROUTE, PROVEN: a full source of another working Da Hood skin changer was analyzed and it settles the question - it has NO native unlock either: its GiveAllSkins is the same DataFolder Skins full-catalog write we already do, its click handler bypasses the game handler entirely and mounts the skin VISUALLY itself, welding the skin mesh to the weapon Default part with Weld C0 taken straight from the SkinModules catalog entry (the game own mount numbers), plus the SkinName handle attribute and custom shoot sounds read from SkinAssets GunShootSounds - the same recipe our engine already uses (catalog CFrame, learned game offsets, SkinName attribute) - so the proven route is now the DEFAULT: the visual skin engine turns ON automatically with no getgenv needed (set getgenv dot VAVILON_CLONE_FALLBACK = false to turn it off), the native equip still fires alongside for when the game ever allows it, and skin shoot sounds now also come from SkinAssets GunShootSounds when the baked table has none - fresh rejoin, click a skin, hold or draw the weapon: the skin mounts straight with the game own numbers - SKIN UNLOCK PASS 28 - KNIFE MOUNTS FROM THE PROVEN CHANGER: the v270 log had zero skin clicks so nothing could apply, but the engine auto-applied the saved Ban Hammer knife which proves the default-on route works - it held crooked at 90 degrees, so this pass bakes the full KnifeCFrameData table from the proven third-party changer (exact CFrame per knife skin, the same weld semantics Part0=Default Part1=mesh C0=mount) into the engine mount overrides - every listed knife skin now holds straight, learned game offsets still win when the real mount was seen - AND IMPORTANT: click a skin in the skin menu, the log had zero click lines, the skin applies only after a click - SKIN UNLOCK PASS 29 - EXACT CHANGER MOUNTS: the v271 log is a breakthrough - clicks finally fired (click-equip, skin-apply, native send all present) but the baked changer frames still held crooked because the engine was distorting them: the bbox centering step recomputed the clone POSITION and threw away the changer hand-tuned offsets, and the learned-mount replay could override the frame - so a frame that holds straight in the proven changer held crooked inside Vavilon - fix: a mount frame coming from the baked changer table now applies EXACTLY as written, no bbox repositioning, no learned replay on top, and an unusual rotation like GPOII 180 deg is part of the proven frame so the crooked warning is replaced by an exact-mount note - ALSO the engine off switch is now central: with VAVILON_CLONE_FALLBACK = false every clone apply is blocked inside the apply function itself with a visible skin engine OFF line, so disabling really stops all skin mounting - do NOT press Sell")

-- v243: SKIN UNLOCK SCAN - locate the game's skin-ownership storage.
-- The plan: if we can flip ownership client-side, the game's own SkinScript
-- mounts ANY case skin with the REAL game offsets (straight holds for free),
-- and the v241/v242 MountLearn table records those mounts as a bonus. This
-- pass only REPORTS what it finds; the unlock itself lands in the next
-- version once the real paths are visible in a user log.
do
    task.delay(8, function()
        pcall(function()
            local _lpU = services.Players.LocalPlayer
            if not _lpU then return end
            local _knownU = { ninja = true, matrix = true, galactic = true, lovely = true, blaster = true, zombie = true }
            local _seenU = 0
            local function _valU(d)
                local okV, sV = pcall(function() return tostring(d.Value) end)
                if okV then return sV end
                return nil
            end
            local function _scanU(root, tag)
                if not root then return end
                local okD, descs = pcall(function() return root:GetDescendants() end)
                if not okD or not descs then return end
                for _, d in ipairs(descs) do
                    if _seenU >= 60 then return end
                    local nm = string.lower(d.Name)
                    local hit = nm:find("skin", 1, true) or nm:find("case", 1, true) or nm:find("crate", 1, true)
                    local vs = nil
                    if d:IsA("ValueBase") then
                        vs = _valU(d)
                        if vs and #vs > 0 and #vs < 4096 then
                            local lv = string.lower(vs)
                            for sk in pairs(_knownU) do
                                if lv:find(sk, 1, true) then hit = true break end
                            end
                        end
                    end
                    if hit then
                        _seenU = _seenU + 1
                        pcall(print, "[Vavilon] UnlockScan [" .. tag .. "] " .. d:GetFullName() .. " (" .. d.ClassName .. ")" .. (vs and (" = " .. string.sub(vs, 1, 160)) or ""))
                    end
                end
            end
            local _pgU = _lpU:FindFirstChild("PlayerGui")
            if _pgU then
                for _, sg in ipairs(_pgU:GetChildren()) do
                    if sg:IsA("ScreenGui") then
                        local sn = string.lower(sg.Name)
                        if sn:find("skin", 1, true) or sn:find("case", 1, true) or sn:find("crate", 1, true) or sn:find("inv", 1, true) then
                            pcall(print, "[Vavilon] UnlockScan [ui] ScreenGui: " .. sg.Name)
                        end
                    end
                end
            end
            _scanU(_lpU, "player")
            for _, ch in ipairs(_lpU:GetChildren()) do
                local cn = ch.ClassName
                if cn == "Folder" or cn == "Configuration" then
                    _scanU(ch, "player:" .. ch.Name)
                end
            end
            pcall(print, "[Vavilon] UnlockScan done - " .. tostring(_seenU) .. " hit(s); send these lines back for the unlock step")
        end)
    end)
end
-- v256: SKIN UNLOCK PASS 12 - the pass-11 dump found the equip handler on
-- Activated inside PlayerGui Framework, and its constants show the call
-- EquipWeaponSkins FireServer, but no SkinRemote line ever appeared, so the
-- owned check inside returns BEFORE the remote fires. Two moves:
-- (a) the handler upvalue dump now prints every upvalue NAME and raw value,
-- (b) this block finds a dedicated EquipWeaponSkins remote in the game tree,
--     prints its path, and probes the equip call itself: the CONTROL with the
--     really owned Battleworn Purple on Rifle through MainEvent, then locked
--     Electric on Double-Barrel SG through MainEvent, then the dedicated
--     remote if one was found (the server validates ownership anyway, a
--     rejected probe is just ignored)
do
    task.delay(10, function()
        pcall(function()
            local _lpE = services.Players.LocalPlayer
            if not _lpE then return end
            local _eq = nil
            local _rootsE = { services.ReplicatedStorage, game:GetService("ReplicatedFirst"), workspace, game:GetService("StarterGui") }
            for _, rt in ipairs(_rootsE) do
                if _eq then break end
                local okD, descs = pcall(function() return rt:GetDescendants() end)
                if okD and descs then
                    for _, d in ipairs(descs) do
                        local nm = tostring(d.Name)
                        if nm == "EquipWeaponSkins" or nm:find("EquipWeapon", 1, true) or nm:find("EquipSkin", 1, true) then
                            local cls = d.ClassName
                            if cls == "RemoteEvent" or cls == "RemoteFunction" or cls == "UnreliableRemoteEvent" then
                                _eq = d
                                pcall(print, "[Vavilon] UnlockSkins [equipr] " .. d:GetFullName() .. " (" .. cls .. ")")
                                break
                            end
                        end
                    end
                end
            end
            if not _eq then
                pcall(print, "[Vavilon] UnlockSkins [equipr] no dedicated EquipWeapon remote found - equip likely rides MainEvent")
            end
            local _me = services.ReplicatedStorage:FindFirstChild("MainEvent")
            -- v258: repeating equip probes - the v257 one-shot probes fired
            -- while NO weapon was in the hands (the log shows the Rifle was
            -- bought only AFTER the probes), so the server may have silently
            -- ignored them. Now the probes repeat every 30 seconds for 8
            -- rounds, and every round targets the weapon actually HELD in
            -- the hands (the Tool in the character), in both the held name
            -- and the bare stripped name, for Battleworn Purple and Electric
            task.spawn(function()
                for round = 1, 8 do
                    task.wait(round == 1 and 15 or 30)
                    pcall(function()
                        if not _me then
                            pcall(print, "[Vavilon] UnlockSkins [equiptry] round " .. tostring(round) .. " skipped - MainEvent not found")
                            return
                        end
                        -- v258: re-arm the skin remote watch before every round
                        local onW, cntW
                        if type(getgenv) == "function" and type(getgenv().VAVILON_SKINWATCH) == "function" then
                            pcall(getgenv().VAVILON_SKINWATCH, true)
                        end
                        if type(getgenv) == "function" and type(getgenv().VAVILON_SKINWATCH_STATE) == "function" then
                            onW, cntW = getgenv().VAVILON_SKINWATCH_STATE()
                        end
                        pcall(print, "[Vavilon] UnlockSkins [equipwatch] round " .. tostring(round) .. " watch on=" .. tostring(onW) .. " logged=" .. tostring(cntW))
                        local plr = game:GetService("Players").LocalPlayer
                        local char = plr and plr.Character
                        local tool = char and char:FindFirstChildOfClass("Tool")
                        if not tool then
                            pcall(print, "[Vavilon] UnlockSkins [equiptry] round " .. tostring(round) .. " skipped - no weapon in hands (hold Rifle or Double-Barrel SG)")
                            return
                        end
                        local tname = tostring(tool.Name)
                        -- v259: manual bracket strip - the %b[] pattern never
                        -- produced a bare name in the v258 log (the bare probe
                        -- lines never printed), a plain find and sub cannot fail
                        local bare = tname
                        if string.sub(bare, 1, 1) == "[" then
                            local e = string.find(bare, "]", 1, true)
                            if e then bare = string.sub(bare, 2, e - 1) end
                        end
                        pcall(print, "[Vavilon] UnlockSkins [equiptry] round " .. tostring(round) .. " tool=" .. tname .. " bare=" .. bare)
                        -- v266: probe the USER chosen skin instead of the
                        -- hard-coded ones - read the EquipSkins slot of the
                        -- held weapon and re-fire it natively so the server
                        -- keeps the users choice (the old hard-coded probes
                        -- fought the choice and mixed skins)
                        local skinsToTry = {}
                        do
                            local dfE = plr and plr:FindFirstChild("DataFolder")
                            local inE = dfE and dfE:FindFirstChild("Information")
                            local esE = inE and inE:FindFirstChild("EquipSkins")
                            local vsE = (esE and esE:IsA("StringValue")) and tostring(esE.Value) or ""
                            if vsE ~= "" then
                                local okJE, tabE = pcall(function() return services.HttpService:JSONDecode(vsE) end)
                                if okJE and type(tabE) == "table" then
                                    local v1E = tabE[tname]
                                    local v2E = tabE["[" .. bare .. "]"]
                                    if type(v1E) == "string" and v1E ~= "" then skinsToTry[#skinsToTry + 1] = v1E end
                                    if type(v2E) == "string" and v2E ~= "" and v2E ~= v1E then skinsToTry[#skinsToTry + 1] = v2E end
                                end
                            end
                        end
                        if #skinsToTry == 0 then
                            pcall(print, "[Vavilon] UnlockSkins [equiptry] round " .. tostring(round) .. " skipped - no user skin chosen for " .. tname .. " (click one in the skin menu)")
                            return
                        end
                        for _, sk in ipairs(skinsToTry) do
                            local okA, errA = pcall(function() _me:FireServer("EquipWeaponSkins", tname, sk) end)
                            pcall(print, "[Vavilon] UnlockSkins [equiptry] round " .. tostring(round) .. " held " .. tname .. " skin " .. sk .. " - " .. (okA and "sent ok" or ("ERROR " .. tostring(errA))))
                            if bare ~= "" and bare ~= tname then
                                task.wait(0.2)
                                local okB, errB = pcall(function() _me:FireServer("EquipWeaponSkins", bare, sk) end)
                                pcall(print, "[Vavilon] UnlockSkins [equiptry] round " .. tostring(round) .. " held " .. bare .. " skin " .. sk .. " - " .. (okB and "sent ok" or ("ERROR " .. tostring(errB))))
                            end
                            task.wait(1)
                        end
                    end)
                end
            end)
        end)
    end)
end
-- v267: SKIN UNLOCK PASS 23 - DRAW REASSERT + NATIVE CHECK. The v266 log
-- showed the native remote firing and the server keeping the choice while
-- the ammo counters dropped (the weapon WAS in the hands), but nothing
-- mounted - and that matches how the game behaves: it mounts a skin only
-- at the DRAW itself, so holding the weapon while clicking changes nothing
-- until it is put away and drawn again. This pass closes the loop: the
-- moment a tool is drawn the script re-fires the native equip for THAT tool
-- from its EquipSkins slot (skin-draw line), then 2 seconds later scans the
-- tool for a REAL game skin mount (a welded root that does not wear the
-- VavilonClone marker) and prints a native-check verdict - GAME MOUNTED
-- proves the game puts unowned skins on itself, no game mount proves the
-- draw check refuses them and the next pass needs the ownership route
do
    local function _eqSkinOf23(wk23)
        local lp23 = services.Players.LocalPlayer
        local df23 = lp23 and lp23:FindFirstChild("DataFolder")
        local in23 = df23 and df23:FindFirstChild("Information")
        local es23 = in23 and in23:FindFirstChild("EquipSkins")
        if not (es23 and es23:IsA("StringValue")) then return nil end
        local ok23, tab23 = pcall(function() return services.HttpService:JSONDecode(tostring(es23.Value)) end)
        if not ok23 or type(tab23) ~= "table" then return nil end
        local sk23 = tab23[wk23]
        if type(sk23) ~= "string" or sk23 == "" then
            local bare23 = wk23:gsub("%[", ""):gsub("%]", "")
            sk23 = tab23[bare23]
        end
        if type(sk23) == "string" and sk23 ~= "" then return sk23 end
        return nil
    end
    local function _nativeCheck23(tool23)
        local h23 = tool23:FindFirstChild("Handle")
        if not (h23 and h23:IsA("BasePart")) then return false end
        local okJ23, jts23 = pcall(function() return tool23:GetDescendants() end)
        if not okJ23 or not jts23 then return false end
        for _, j23 in ipairs(jts23) do
            if j23:IsA("JointInstance") then
                local r23 = nil
                if j23.Part0 == h23 and j23.Part1 and j23.Part1 ~= h23 and j23.Part1:IsDescendantOf(tool23) then r23 = j23.Part1 end
                if not r23 and j23.Part1 == h23 and j23.Part0 and j23.Part0 ~= h23 and j23.Part0:IsDescendantOf(tool23) then r23 = j23.Part0 end
                if r23 then
                    local echo23 = false
                    pcall(function()
                        local a23 = r23
                        while a23 and a23 ~= tool23 do
                            if a23:GetAttribute("VavilonClone") then echo23 = true break end
                            a23 = a23.Parent
                        end
                    end)
                    if not echo23 then return true end
                end
            end
        end
        return false
    end
    local function _onDraw23(tool23)
        task.spawn(function()
            if not tool23:IsA("Tool") then return end
            local wk23 = tostring(tool23.Name)
            task.wait(0.3)
            local lp23 = services.Players.LocalPlayer
            if not (lp23 and tool23.Parent == lp23.Character) then return end
            local sk23 = _eqSkinOf23(wk23)
            if sk23 then
                local me23 = services.ReplicatedStorage:FindFirstChild("MainEvent")
                if me23 then
                    local okD1 = pcall(function() me23:FireServer("EquipWeaponSkins", wk23, sk23) end)
                    task.wait(0.2)
                    local bare23 = wk23:gsub("%[", ""):gsub("%]", "")
                    local okD2 = pcall(function() me23:FireServer("EquipWeaponSkins", bare23, sk23) end)
                    pcall(print, "[Vavilon] [skin-draw] EquipWeaponSkins " .. wk23 .. " = " .. sk23 .. " re-sent on draw (" .. tostring(okD1) .. "/" .. tostring(okD2) .. ")")
                end
            end
            task.wait(2)
            lp23 = services.Players.LocalPlayer
            if not (lp23 and tool23.Parent == lp23.Character) then return end
            local has23 = _nativeCheck23(tool23)
            if has23 then
                pcall(print, "[Vavilon] [native-check] GAME MOUNTED a skin on " .. wk23 .. " natively - the native path works")
            else
                pcall(print, "[Vavilon] [native-check] no game mount on " .. wk23 .. " 2s after draw" .. (sk23 and (" (chosen skin " .. sk23 .. ")") or " (no skin chosen for this weapon)") .. " - the game draw check refuses unowned skins")
            end
        end)
    end
    local lpW23 = services.Players.LocalPlayer
    task.spawn(function()
        while not state._killed do
            pcall(function()
                local ch23 = lpW23.Character
                if ch23 and not ch23:FindFirstChild("VavilonDrawWatch23") then
                    local tag23 = Instance.new("BoolValue")
                    tag23.Name = "VavilonDrawWatch23"
                    tag23.Parent = ch23
                    ch23.ChildAdded:Connect(function(c23) _onDraw23(c23) end)
                    for _, c23 in ipairs(ch23:GetChildren()) do
                        if c23:IsA("Tool") then _onDraw23(c23) end
                    end
                end
            end)
            task.wait(2)
        end
    end)
end
-- v269: SKIN UNLOCK PASS 25 - MOUNT FUNCTION HUNT, WIDER SCAN. The v268
-- scan compared constants EXACTLY and caught only 4 functions, so the real
-- draw-mount code never mentions the plain strings - it reads EquipSkins
-- another way. This pass widens the net: substring matches (EquipSkins,
-- EquipWeaponSkins, WeaponSkins, SkinModules, DataFolder), a mount
-- candidate tag for Framework functions whose constants carry Skin plus
-- Clone plus Weld/Handle, a dump of every short string constant of each
-- hit (the fastest way to recognize the mounting code), a deeper upvalue
-- dump (16 values, one nested level) and our own loadstring code is
-- skipped. Guarded: wall clock 10s max, yields every 2000 objects, print
-- budget 400 lines. Re-runnable with getgenv().VAVILON_FUNSCAN()
do
    local _fsBusy = false
    local function _fsType23(f)
        local dbg = (type(debug) == "table") and debug or nil
        local gi = dbg and dbg.getinfo or (type(getinfo) == "function" and getinfo or nil)
        if not gi then return nil end
        local okI, inf = pcall(gi, f)
        if not okI or type(inf) ~= "table" then return nil end
        return inf
    end
    local function _fsConsts23(f)
        local dbg = (type(debug) == "table") and debug or nil
        local gc = dbg and dbg.getconstants or (type(getconstants) == "function" and getconstants or nil)
        if not gc then return nil end
        local okC, cts = pcall(gc, f)
        if not okC or type(cts) ~= "table" then return nil end
        return cts
    end
    local function _fsUps23(f)
        local dbg = (type(debug) == "table") and debug or nil
        local gu = dbg and dbg.getupvalues or (type(getupvalues) == "function" and getupvalues or nil)
        if not gu then return nil end
        local okU, ups = pcall(gu, f)
        if not okU or type(ups) ~= "table" then return nil end
        return ups
    end
    local _fsCat23Cache = nil
    local function _fsCat23()
        if _fsCat23Cache then return _fsCat23Cache end
        _fsCat23Cache = {}
        local okD, dec = pcall(function()
            local pl = game:GetService("Players").LocalPlayer
            local sv = pl.DataFolder:FindFirstChild("Skins")
            if not sv then return nil end
            return game:GetService("HttpService"):JSONDecode(sv.Value)
        end)
        if okD and type(dec) == "table" then
            for wk in pairs(dec) do
                if type(wk) == "string" then
                    _fsCat23Cache[wk] = true
                    local bare = string.gsub(wk, "%[", "")
                    bare = string.gsub(bare, "%]", "")
                    if #bare > 0 then
                        _fsCat23Cache[bare] = true
                        _fsCat23Cache["[" .. bare .. "]"] = true
                    end
                end
            end
        end
        return _fsCat23Cache
    end
    local function _fsTag23(srcS, cts)
        local tags = nil
        local function add(t)
            tags = (tags and (tags .. ",") or "") .. t
        end
        local hasEq, hasEqW, hasWS, hasSM, hasDF = false, false, false, false, false
        local hasSkin, hasClone, hasWeld, hasHandle = false, false, false, false
        for _, c in ipairs(cts) do
            if type(c) == "string" then
                if string.find(c, "EquipSkins", 1, true) then hasEq = true end
                if string.find(c, "EquipWeaponSkins", 1, true) then hasEqW = true end
                if string.find(c, "WeaponSkins", 1, true) then hasWS = true end
                if string.find(c, "SkinModules", 1, true) then hasSM = true end
                if string.find(c, "DataFolder", 1, true) then hasDF = true end
                if string.find(c, "Skin", 1, true) then hasSkin = true end
                if c == "Clone" then hasClone = true end
                if c == "Weld" or c == "Motor6D" then hasWeld = true end
                if c == "Handle" then hasHandle = true end
            end
        end
        if hasEq then add("EquipSkins") end
        if hasEqW and not hasEq then add("EquipWeaponSkins") end
        if hasWS then add("WeaponSkins") end
        if hasSM then add("SkinModules") end
        if hasDF then add("DataFolder") end
        if string.find(srcS, "Framework", 1, true) and hasSkin and hasClone and (hasWeld or hasHandle) then
            add("mount-candidate")
        end
        return tags
    end
    local function _funscan24(reason)
        if _fsBusy then
            pcall(print, "[Vavilon] [funscan] already running")
            return
        end
        _fsBusy = true
        task.spawn(function()
            local okAll, errAll = pcall(function()
                local ggc = (type(getgc) == "function") and getgc or nil
                if not ggc then
                    pcall(print, "[Vavilon] [funscan] getgc is not available in this executor - send this line back, the next pass uses another route")
                    return
                end
                local okG, heapG = pcall(function() return ggc(false) end)
                if not okG or type(heapG) ~= "table" then
                    okG, heapG = pcall(function() return ggc(true) end)
                end
                if not okG or type(heapG) ~= "table" then
                    pcall(print, "[Vavilon] [funscan] getgc failed - " .. tostring(heapG))
                    return
                end
                pcall(print, "[Vavilon] [funscan] scanning " .. tostring(#heapG) .. " gc object(s) (" .. tostring(reason) .. ")")
                local seen = {}
                local budget = 400
                local found = 0
                local t0 = os.clock()
                for i = 1, #heapG do
                    if budget <= 0 or os.clock() - t0 > 10 then break end
                    if i % 2000 == 0 then task.wait() end
                    local f = heapG[i]
                    if type(f) == "function" then
                        local inf = _fsType23(f)
                        if inf and inf.what == "Lua" then
                            local srcS = tostring(inf.short_src or inf.source or "")
                            if not string.find(srcS, "loadstring:", 1, true) then
                                local cts = _fsConsts23(f)
                                if cts then
                                    local tags = _fsTag23(srcS, cts)
                                    if tags then
                                        local key = srcS .. ":" .. tostring(inf.linedefined)
                                        if not seen[key] then
                                            seen[key] = true
                                            found = found + 1
                                            budget = budget - 1
                                            pcall(print, "[Vavilon] [funscan] fn#" .. found .. " " .. key .. " name=" .. tostring(inf.name) .. " tag=" .. tags)
                                            local shownC = 0
                                            for _, c in ipairs(cts) do
                                                if budget <= 0 or shownC >= 24 then break end
                                                if type(c) == "string" and #c > 0 and #c < 80 then
                                                    shownC = shownC + 1
                                                    budget = budget - 1
                                                    pcall(print, "[Vavilon] [funscan] fn#" .. found .. " cst" .. shownC .. " = " .. c)
                                                end
                                            end
                                            local deep = (string.find(tags, "DataFolder", 1, true) and not string.find(tags, "EquipSkins", 1, true) and not string.find(tags, "WeaponSkins", 1, true) and not string.find(tags, "mount-candidate", 1, true))
                                            if not deep then
                                                local ups = _fsUps23(f)
                                                if ups then
                                                    for k, v in pairs(ups) do
                                                        if budget <= 0 then break end
                                                        local tv = type(v)
                                                        if tv == "table" then
                                                            local okP = pcall(function()
                                                                local bk, bt, hasFalse = 0, 0, false
                                                                for kk3, vv3 in pairs(v) do
                                                                    bt = bt + 1
                                                                    if type(kk3) == "string" and string.sub(kk3, 1, 1) == "[" then bk = bk + 1 end
                                                                    if type(vv3) == "boolean" and vv3 == false then hasFalse = true end
                                                                end
                                                                if bt > 0 and bk == bt and hasFalse then
                                                                    local added = 0
                                                                    for wname in pairs(_fsCat23()) do
                                                                        if v[wname] ~= true then
                                                                            v[wname] = true
                                                                            added = added + 1
                                                                        end
                                                                    end
                                                                    if added > 0 then
                                                                        budget = budget - 1
                                                                        pcall(print, "[Vavilon] [ownpatch] fn#" .. found .. " up" .. tostring(k) .. " weapon map patched - added " .. tostring(added) .. " owned key(s)")
                                                                    end
                                                                end
                                                            end)
                                                            if not okP then
                                                                budget = budget - 1
                                                                pcall(print, "[Vavilon] [ownpatch] fn#" .. found .. " up" .. tostring(k) .. " patch attempt errored (skipped)")
                                                            end
                                                            local cnt = 0
                                                            for _ in pairs(v) do cnt = cnt + 1 end
                                                            if cnt > 0 then
                                                                budget = budget - 1
                                                                pcall(print, "[Vavilon] [funscan] fn#" .. found .. " up" .. tostring(k) .. " table n=" .. tostring(cnt))
                                                                local shown = 0
                                                                for kk, vv in pairs(v) do
                                                                    if budget <= 0 or shown >= 16 then break end
                                                                    local tvv = type(vv)
                                                                    if tvv ~= "table" and tvv ~= "userdata" and tvv ~= "function" then
                                                                        shown = shown + 1
                                                                        budget = budget - 1
                                                                        pcall(print, "[Vavilon] [funscan] fn#" .. found .. " up" .. tostring(k) .. " " .. tostring(kk) .. " = " .. tostring(vv))
                                                                    elseif tvv == "table" then
                                                                        local c2 = 0
                                                                        for _ in pairs(vv) do c2 = c2 + 1 end
                                                                        shown = shown + 1
                                                                        budget = budget - 1
                                                                        pcall(print, "[Vavilon] [funscan] fn#" .. found .. " up" .. tostring(k) .. " " .. tostring(kk) .. " (table n=" .. tostring(c2) .. ")")
                                                                        local shown2 = 0
                                                                        for kk2, vv2 in pairs(vv) do
                                                                            if budget <= 0 or shown2 >= 6 then break end
                                                                            local tvv2 = type(vv2)
                                                                            if tvv2 ~= "table" and tvv2 ~= "userdata" and tvv2 ~= "function" then
                                                                                shown2 = shown2 + 1
                                                                                budget = budget - 1
                                                                                pcall(print, "[Vavilon] [funscan] fn#" .. found .. " up" .. tostring(k) .. " " .. tostring(kk) .. "." .. tostring(kk2) .. " = " .. tostring(vv2))
                                                                            end
                                                                        end
                                                                    end
                                                                end
                                                            end
                                                        elseif tv == "string" and #v > 0 and #v < 120 then
                                                            budget = budget - 1
                                                            pcall(print, "[Vavilon] [funscan] fn#" .. found .. " up" .. tostring(k) .. " = " .. tostring(v))
                                                        end
                                                    end
                                                end
                                            end
                                        end
                                    end
                                end
                            end
                        end
                    end
                end
                pcall(print, "[Vavilon] [funscan] done - " .. tostring(found) .. " function(s), budget left " .. tostring(budget) .. ", time " .. string.format("%.1f", os.clock() - t0) .. "s")
            end)
            if not okAll then
                pcall(print, "[Vavilon] [funscan] scan crashed - " .. tostring(errAll))
            end
            _fsBusy = false
        end)
    end
    if type(getgenv) == "function" then
        getgenv().VAVILON_FUNSCAN = function() _funscan24("manual") end
    end
    task.delay(20, function() _funscan24("auto 20s") end)
end
-- v260: SKIN UNLOCK PASS 16 - EQUIP SKINS WRITER, INSTRUMENTED. Pass 15
-- stayed silent: the current line printed but no write line ever appeared,
-- so the merge died inside a silently swallowed pcall. This pass reports
-- every step as its own equipskins line, prints the exact error on any
-- crash, can be re-run from the console with getgenv().VAVILON_EQSKINS(),
-- and retries every 10 seconds up to 5 times until the value holds more
-- than one weapon
-- v261: SKIN UNLOCK PASS 17 - the writer now SETS a skin for every weapon
-- whose EquipSkins slot is nil or false instead of only adding missing keys
-- (the v260 log showed EquipSkins already held the Rifle key so added was
-- always 0 and every run skipped), legit server-written skin names are kept,
-- and the changed watcher now auto re-writes the whole set 1.5s after the
-- server resets or trims the value, so the equip storage stays filled
-- v262: SKIN UNLOCK PASS 18 - the v261 log showed set 0 kept 0: the SkinModules
-- folder children are bare-named, the bracketed names in the module probe come
-- from the required table keys, so the bracket check matched nothing - the writer
-- now strips brackets from every child name and keys EquipSkins as [bare name],
-- plus a sample line prints the first three child to key mappings
-- v263: SKIN UNLOCK PASS 19 - the v262 log showed the writer finally wrote and
-- the SERVER KEPT the client value, but the keys were junk: the SkinModules
-- folder children are category modules (Icon, Crate2, Knives, Meshes...), NOT
-- weapons. The real catalog is the SkinModules ModuleScript itself - require
-- returns 27 bracketed weapon keys, each holding a table of skin names. The
-- writer now requires the module, sets a real skin for every nil/false slot,
-- and drops the junk keys so EquipSkins holds only real weapon keys
-- v264: SKIN UNLOCK PASS 20 - the user wants to equip skins BY HAND, so the
-- auto-assign is removed entirely: the writer no longer sets any skin by
-- itself, it only drops junk keys and reports the catalog. Equipping now
-- happens from the case UI: clicking a skin entry writes THAT skin into the
-- EquipSkins slot of THAT weapon (click-equip line in F9), then drawing the
-- weapon mounts it
do
    local _esWrites = 0
    local _esLastWrote = nil
    local _esLastAuto = 0
    local function _esCount(t)
        local n = 0
        for _ in pairs(t) do n = n + 1 end
        return n
    end
    local function _esFind()
        local lp = services.Players.LocalPlayer
        local df = lp and lp:FindFirstChild("DataFolder")
        local info = df and df:FindFirstChild("Information")
        local es = info and info:FindFirstChild("EquipSkins")
        if es and es:IsA("StringValue") then return es end
        return nil
    end
    local function _esRun()
        local es = _esFind()
        if not es then
            pcall(print, "[Vavilon] [equipskins] EquipSkins value not found in DataFolder.Information")
            return
        end
        local cur = {}
        local okJ, dec = pcall(function()
            local vs = tostring(es.Value)
            if vs == "" then vs = "{}" end
            return services.HttpService:JSONDecode(vs)
        end)
        if okJ and type(dec) == "table" then
            cur = dec
            pcall(print, "[Vavilon] [equipskins] decoded " .. tostring(_esCount(cur)) .. " existing key(s)")
        else
            pcall(print, "[Vavilon] [equipskins] decode failed: " .. tostring(dec))
        end
        local sm = services.ReplicatedStorage:FindFirstChild("SkinModules")
        if not sm then
            pcall(print, "[Vavilon] [equipskins] SkinModules not found")
            return
        end
        -- v263: the main catalog is the SkinModules ModuleScript itself -
        -- require returns the real weapon table with 27 bracketed weapon keys
        local okW, smT = pcall(require, sm)
        if not okW or type(smT) ~= "table" then
            pcall(print, "[Vavilon] [equipskins] SkinModules require failed: " .. tostring(smT))
            return
        end
        -- v264: NO auto-assign - the user equips by hand. The catalog is
        -- only used to drop junk keys and to report the weapon count
        local setn = 0
        local keepn = 0
        local dropn = 0
        local weapn = 0
        local sampleN = {}
        for wk, wv in pairs(smT) do
            if type(wk) == "string" and type(wv) == "table" then
                weapn = weapn + 1
                local cv = cur[wk]
                if type(cv) == "string" and cv ~= "" then
                    keepn = keepn + 1
                    if #sampleN < 3 then sampleN[#sampleN + 1] = wk .. "=>" .. cv end
                end
            end
        end
        for ck in pairs(cur) do
            if type(ck) ~= "string" or smT[ck] == nil then
                cur[ck] = nil
                dropn = dropn + 1
            end
        end
        pcall(print, "[Vavilon] [equipskins] sample: " .. table.concat(sampleN, " | "))
        pcall(print, "[Vavilon] [equipskins] catalog " .. tostring(weapn) .. " weapon(s), set " .. tostring(setn) .. ", kept " .. tostring(keepn) .. ", dropped " .. tostring(dropn) .. " - click a skin in the UI to equip it")
        if setn == 0 and dropn == 0 then
            pcall(print, "[Vavilon] [equipskins] nothing to set - skip")
            return
        end
        local okE, enc = pcall(function() return services.HttpService:JSONEncode(cur) end)
        if not okE or type(enc) ~= "string" then
            pcall(print, "[Vavilon] [equipskins] encode failed: " .. tostring(enc))
            return
        end
        if enc == tostring(es.Value) then
            pcall(print, "[Vavilon] [equipskins] value identical - skip")
            return
        end
        local okS, errS = pcall(function() es.Value = enc end)
        if okS then
            _esWrites = _esWrites + 1
            _esLastWrote = enc
            pcall(print, "[Vavilon] [equipskins] WROTE " .. tostring(_esWrites) .. " key(s)=" .. tostring(_esCount(cur)) .. " - " .. string.sub(enc, 1, 100) .. "...")
        else
            pcall(print, "[Vavilon] [equipskins] write failed: " .. tostring(errS))
        end
    end
    local function _esRunSafe()
        local okR, errR = pcall(_esRun)
        if not okR then pcall(print, "[Vavilon] [equipskins] run error: " .. tostring(errR)) end
    end
    pcall(function()
        local es0 = _esFind()
        if es0 then
            es0.Changed:Connect(function(nv)
                pcall(print, "[Vavilon] [equipskins] changed -> " .. tostring(nv))
                local sNV = tostring(nv)
                if _esLastWrote and sNV == _esLastWrote then return end
                local nowT = (os and os.clock) and os.clock() or 0
                if nowT - _esLastAuto < 3 then return end
                _esLastAuto = nowT
                task.delay(1.5, function() _esRunSafe() end)
            end)
        end
    end)
    task.delay(12, function()
        _esRunSafe()
        for _ = 1, 5 do
            task.wait(10)
            local es = _esFind()
            local nKeys = 0
            if es then
                local okJ, dec = pcall(function()
                    local vs = tostring(es.Value)
                    if vs == "" then vs = "{}" end
                    return services.HttpService:JSONDecode(vs)
                end)
                if okJ and type(dec) == "table" then nKeys = _esCount(dec) end
            end
            if _esLastWrote and es and tostring(es.Value) == _esLastWrote then break end
            _esRunSafe()
        end
    end)
    if type(getgenv) == "function" then
        getgenv().VAVILON_EQSKINS = function()
            _esRunSafe()
        end
    end
end
-- v246: SKIN UNLOCK PASS 2 - the v245 plain-array write did not unlock the
-- case UI (locks still shown, and no server reset came back, so the client
-- write survived). Likely causes: the UI rebuilds its list only when opened,
-- or expects composite ids. This pass:
-- 1) writes IMMEDIATELY after load instead of 10s,
-- 2) adds composite variants per skin (Weapon:Skin, [Weapon]Skin, WeaponSkin)
--    derived from the entry frames like [Double-Barrel SG]Jungle Blaster,
-- 3) rewrites the value every time WeaponSkinsGUI opens (collected names
--    refreshed too, since entries are built lazily; capped at 25 writes),
-- 4) keeps the changed-capture (a server reset prints the true format),
-- 5) getgenv().VAVILON_SKINS_ORIG() restores the original value.
do
    task.delay(0.5, function()
        pcall(function()
            local _lpK = services.Players.LocalPlayer
            if not _lpK then return end
            local _dfK = _lpK:WaitForChild("DataFolder", 30)
            if not _dfK then
                pcall(print, "[Vavilon] UnlockSkins: DataFolder not found - nothing to patch")
                return
            end
            local _svK = _dfK:WaitForChild("Skins", 30)
            if not _svK or not _svK:IsA("ValueBase") then
                pcall(print, "[Vavilon] UnlockSkins: DataFolder.Skins not found - storage layout changed, send the UnlockScan lines")
                return
            end
            local _origK = tostring(_svK.Value)
            pcall(print, "[Vavilon] UnlockSkins: DataFolder.Skins = " .. string.sub(_origK, 1, 300))
            local _namesK = {}
            local _pgK = _lpK:WaitForChild("PlayerGui", 30)
            local function _collectK()
                if not _pgK then return end
                local okL, labels = pcall(function() return _pgK:GetDescendants() end)
                if not okL or not labels then return end
                for _, lb in ipairs(labels) do
                    if lb:IsA("TextLabel") and lb.Name == "SkinName" then
                        local okT, txt = pcall(function() return tostring(lb.Text) end)
                        if okT and txt and #txt > 0 and #txt < 64 and txt ~= "SkinName" then
                            _namesK[txt] = true
                            local okP, entry = pcall(function() return lb.Parent.Parent.Parent end)
                            if okP and entry and type(entry.Name) == "string" then
                                local en = entry.Name
                                if en:sub(1, 1) == "[" then
                                    local pos = en:find("]", 1, true)
                                    if pos and pos > 2 then
                                        local weapon = en:sub(2, pos - 1)
                                        _namesK[weapon .. ":" .. txt] = true
                                        _namesK["[" .. weapon .. "]" .. txt] = true
                                        _namesK[weapon .. txt] = true
                                    end
                                end
                            end
                        end
                    end
                end
            end
            _collectK()
            local _cntU = 0
            for _ in pairs(_namesK) do _cntU = _cntU + 1 end
            if _cntU == 0 then
                local _knownK = { "Ninja", "Matrix", "Galactic", "Lovely", "Blaster", "Zombie" }
                for _, k in ipairs(_knownK) do _namesK[k] = true end
                pcall(print, "[Vavilon] UnlockSkins: no SkinName labels found (shop UI closed?) - using known-name fallback")
            else
                pcall(print, "[Vavilon] UnlockSkins: collected " .. tostring(_cntU) .. " name variant(s) from the shop/case UI")
            end
            local _appliedK = 0
            local _lastW = nil
            local function _writeK(why)
                if _appliedK >= 25 then return end
                -- v252: the case purchase revealed the real ownership
                -- format - a dictionary keyed by bracketed weapon name,
                -- values are tables of skin name -> 1; build the full
                -- dict from the SkinModules catalog and merge whatever
                -- the server wrote before, fall back to the array only
                -- when the catalog is unavailable
                local byW = {}
                local nSkin = 0
                local okSM, smT = pcall(function()
                    local smI = services.ReplicatedStorage:FindFirstChild("SkinModules")
                    if not smI then return nil end
                    return require(smI)
                end)
                if okSM and type(smT) == "table" then
                    for wk, wv in pairs(smT) do
                        if type(wv) == "table" and type(wk) == "string" then
                            -- v253: the normalizer wraps weapon names in
                            -- brackets itself, so key by the bare name
                            local key = wk
                            local dst = byW[key]
                            if not dst then
                                dst = {}
                                byW[key] = dst
                            end
                            for sk in pairs(wv) do
                                if type(sk) == "string" and dst[sk] ~= 1 then
                                    dst[sk] = 1
                                    nSkin = nSkin + 1
                                end
                            end
                        end
                    end
                end
                local cur = tostring(_svK.Value)
                if cur:sub(1, 1) == "{" then
                    local okJ, dec = pcall(function() return services.HttpService:JSONDecode(cur) end)
                    if okJ and type(dec) == "table" then
                        for wk, wv in pairs(dec) do
                            -- v253: strip every bracket from server keys so
                            -- the normalized copy collapses into the bare one
                            local key2 = (tostring(wk):gsub("[%[%]]", ""))
                            local dst = byW[key2]
                            if not dst then
                                dst = {}
                                byW[key2] = dst
                            end
                            if type(wv) == "table" then
                                for sk in pairs(wv) do
                                    if type(sk) == "string" and dst[sk] ~= 1 then
                                        dst[sk] = 1
                                        nSkin = nSkin + 1
                                    end
                                end
                            end
                        end
                    end
                end
                local nW = 0
                for _ in pairs(byW) do nW = nW + 1 end
                -- v254: bracketed aliases only while the value is not a
                -- dict yet; once the server normalized to bare keys keep
                -- the payload bare so the server has nothing to strip
                if cur:sub(1, 1) ~= "{" then
                    for wk, wv in pairs(byW) do
                        local bk = "[" .. wk .. "]"
                        if not byW[bk] then byW[bk] = wv end
                    end
                end
                local payload
                if nW > 0 then
                    local parts = {}
                    for wk, wv in pairs(byW) do
                        local inner = {}
                        for sk in pairs(wv) do
                            table.insert(inner, '"' .. sk .. '":1')
                        end
                        table.sort(inner)
                        table.insert(parts, '"' .. wk .. '":{' .. table.concat(inner, ",") .. '}')
                    end
                    table.sort(parts)
                    payload = "{" .. table.concat(parts, ",") .. "}"
                else
                    local list = {}
                    for n in pairs(_namesK) do table.insert(list, n) end
                    table.sort(list)
                    if #list == 0 then return end
                    payload = '["' .. table.concat(list, '","') .. '"]'
                end
                if payload == cur then
                    pcall(print, "[Vavilon] UnlockSkins: dict already in place - write skipped")
                    return
                end
                _appliedK = _appliedK + 1
                _lastW = payload
                local okW = pcall(function() _svK.Value = payload end)
                if okW then
                    if nW > 0 then
                        pcall(print, "[Vavilon] UnlockSkins: wrote dict format " .. tostring(nW) .. " weapon(s) / " .. tostring(nSkin) .. " skin(s) into DataFolder.Skins (try " .. tostring(_appliedK) .. "/25, " .. tostring(why or "load") .. ")")
                    else
                        pcall(print, "[Vavilon] UnlockSkins: wrote " .. tostring(#_namesK) .. " name variant(s) into DataFolder.Skins (try " .. tostring(_appliedK) .. "/25, " .. tostring(why or "load") .. ")")
                    end
                else
                    pcall(print, "[Vavilon] UnlockSkins: write failed (try " .. tostring(_appliedK) .. "/25, " .. tostring(why or "load") .. ") - value is server-locked, format capture still runs")
                end
            end
            -- v248: pass 4 cosmetic unlock - the lock lives in the entry UI
            -- itself (LockImageLabel + the Cover overlay that blocks clicks),
            -- the entries carry no Owned attribute, so hide both on every
            -- entry while the UI is open - locked entries then look and click
            -- like owned ones; if the game mounts skins client-side the equip
            -- goes straight through with the real game offsets
            local function _cosmK()
                local _wsgC = _pgK and _pgK:FindFirstChild("MainScreenGui")
                _wsgC = _wsgC and _wsgC:FindFirstChild("WeaponSkinsGUI")
                if not _wsgC then return end
                local _nC = 0
                local okC, descsC = pcall(function() return _wsgC:GetDescendants() end)
                if okC and descsC then
                    for _, d in ipairs(descsC) do
                        pcall(function()
                            if d.Name == "LockImageLabel" and d:IsA("GuiObject") and d.Visible then
                                d.Visible = false
                                _nC = _nC + 1
                            elseif d.Name == "Cover" and d:IsA("Frame") and d.Visible then
                                d.Visible = false
                                _nC = _nC + 1
                            end
                        end)
                    end
                end
                if _nC > 0 then
                    pcall(print, "[Vavilon] UnlockSkins [cosmetic] hid " .. tostring(_nC) .. " lock element(s) - click a locked skin and try to equip")
                end
            end
            -- v251: click loggers on the entry Buttons (Cover is hidden now,
            -- so presses reach them) - confirms the handler path per skin
            local _btnSeen = setmetatable({}, { __mode = "k" })
            -- v255: click handler recon pass 2 - the pass-1 dump caught
            -- only our own logger because the line budget burned on it and
            -- only MouseButton1Click was watched; now our own connections
            -- are skipped by their constants, four button events are dumped
            -- (click, down, up, activated), and each unique handler is
            -- dumped once with its script, constants and the keys of its
            -- table upvalues (the cached owned set and its key format live
            -- in there)
            local _fnDumped = setmetatable({}, { __mode = "k" })
            local _clicLeft = 600
            local function _dumpBtn(d)
                if _clicLeft <= 0 then return end
                pcall(function()
                    if type(getconnections) ~= "function" then
                        pcall(print, "[Vavilon] UnlockSkins [clicon] getconnections not available in this executor")
                        return
                    end
                    local skin = tostring(d.Parent.Name)
                    pcall(function()
                        local sn = d.Parent:FindFirstChild("SkinInfo")
                        sn = sn and sn:FindFirstChild("Container")
                        sn = sn and sn:FindFirstChild("SkinName")
                        if sn then skin = tostring(sn.Text) end
                    end)
                    for _, ev in ipairs({ "MouseButton1Click", "MouseButton1Down", "MouseButton1Up", "Activated" }) do
                        if _clicLeft <= 0 then break end
                        local okS, sig = pcall(function() return d[ev] end)
                        if okS and sig then
                            local okGC, conns = pcall(getconnections, sig)
                            if okGC and type(conns) == "table" then
                                local _nC = 0
                                for _, cn in ipairs(conns) do
                                    if _nC >= 8 or _clicLeft <= 0 then break end
                                    _nC = _nC + 1
                                    local fn
                                    pcall(function() fn = cn.Function end)
                                    if type(fn) == "function" and not _fnDumped[fn] then
                                        local ours = false
                                        pcall(function()
                                            local okK0, consts0 = pcall(getconstants, fn)
                                            if okK0 and type(consts0) == "table" then
                                                for _, cv0 in pairs(consts0) do
                                                    if type(cv0) == "string" and string.find(cv0, "UnlockSkins", 1, true) then
                                                        ours = true
                                                        break
                                                    end
                                                end
                                            end
                                        end)
                                        if not ours then
                                            _fnDumped[fn] = true
                                            _clicLeft = _clicLeft - 1
                                            local srcN, fnN, what = "?", "?", "?"
                                            pcall(function()
                                                local gi = debug.getinfo(fn)
                                                if gi then
                                                    srcN = tostring(gi.short_src or gi.source or "?")
                                                    fnN = tostring(gi.name or "?")
                                                    what = tostring(gi.what or "?")
                                                end
                                            end)
                                            pcall(print, "[Vavilon] UnlockSkins [cliev] " .. ev .. " " .. skin .. " #" .. tostring(_nC) .. " src=" .. string.sub(srcN, 1, 70) .. " fn=" .. fnN .. " what=" .. what)
                                            pcall(function()
                                                local okCS, cs = pcall(getcallingscript, fn)
                                                if okCS and cs then
                                                    pcall(print, "[Vavilon] UnlockSkins [clisc] " .. ev .. " " .. skin .. " #" .. tostring(_nC) .. " " .. cs:GetFullName())
                                                else
                                                    pcall(print, "[Vavilon] UnlockSkins [clisc] " .. ev .. " " .. skin .. " #" .. tostring(_nC) .. " no-script")
                                                end
                                            end)
                                            local okK, consts = pcall(getconstants, fn)
                                            if okK and type(consts) == "table" then
                                                local shown = 0
                                                for ci, cv in pairs(consts) do
                                                    if shown >= 24 or _clicLeft <= 0 then break end
                                                    if type(cv) == "string" then
                                                        shown = shown + 1
                                                        _clicLeft = _clicLeft - 1
                                                        pcall(print, "[Vavilon] UnlockSkins [clicst] " .. ev .. " " .. skin .. " #" .. tostring(_nC) .. " c" .. tostring(ci) .. "=" .. string.sub(cv, 1, 70))
                                                    end
                                                end
                                            end
                                            local okU, uvs = pcall(getupvalues, fn)
                                            if okU and type(uvs) == "table" then
                                                -- v256: dump EVERY upvalue with its
                                                -- NAME (debug.getupvalue) and raw
                                                -- value - the weapon and skin names
                                                -- and the owned-check data live in
                                                -- string/number upvalues that pass 11
                                                -- skipped (only tables were printed)
                                                for ui2 = 1, 8 do
                                                    if _clicLeft <= 0 then break end
                                                    -- v257: this executor returns the
                                                    -- upvalue VALUE from debug.getupvalue
                                                    -- (the v256 log showed name=<value>
                                                    -- with nil beside it) - read the real
                                                    -- values straight from getupvalues
                                                    local uv = uvs[ui2]
                                                    if uv == nil then break end
                                                    local tv = type(uv)
                                                    _clicLeft = _clicLeft - 1
                                                    if tv == "string" then
                                                        pcall(print, "[Vavilon] UnlockSkins [cliun] " .. ev .. " " .. skin .. " #" .. tostring(_nC) .. " up" .. tostring(ui2) .. " (" .. tv .. ") = " .. string.sub(uv, 1, 80))
                                                    elseif tv == "number" or tv == "boolean" then
                                                        pcall(print, "[Vavilon] UnlockSkins [cliun] " .. ev .. " " .. skin .. " #" .. tostring(_nC) .. " up" .. tostring(ui2) .. " (" .. tv .. ") = " .. tostring(uv))
                                                    elseif tv == "Instance" then
                                                        pcall(print, "[Vavilon] UnlockSkins [cliun] " .. ev .. " " .. skin .. " #" .. tostring(_nC) .. " up" .. tostring(ui2) .. " (" .. tv .. ") = " .. tostring(uv.Name) .. " (" .. uv.ClassName .. ")")
                                                    else
                                                        pcall(print, "[Vavilon] UnlockSkins [cliun] " .. ev .. " " .. skin .. " #" .. tostring(_nC) .. " up" .. tostring(ui2) .. " (" .. tv .. ")")
                                                    end
                                                    if tv == "table" then
                                                        if _clicLeft <= 0 then break end
                                                        _clicLeft = _clicLeft - 1
                                                        pcall(print, "[Vavilon] UnlockSkins [cliu v] " .. ev .. " " .. skin .. " #" .. tostring(_nC) .. " up" .. tostring(ui2) .. "=table n=" .. tostring(#uv))
                                                        -- v257: full contents - the real
                                                        -- values, not only key names (the
                                                        -- equip check data lives in them)
                                                        local shownK = 0
                                                        for kk, vv in pairs(uv) do
                                                            if shownK >= 12 or _clicLeft <= 0 then break end
                                                            shownK = shownK + 1
                                                            _clicLeft = _clicLeft - 1
                                                            local tvv = type(vv)
                                                            if tvv == "string" then
                                                                pcall(print, "[Vavilon] UnlockSkins [cliuq] " .. ev .. " " .. skin .. " #" .. tostring(_nC) .. " up" .. tostring(ui2) .. "." .. tostring(kk) .. " = " .. string.sub(vv, 1, 80))
                                                            elseif tvv == "number" or tvv == "boolean" then
                                                                pcall(print, "[Vavilon] UnlockSkins [cliuq] " .. ev .. " " .. skin .. " #" .. tostring(_nC) .. " up" .. tostring(ui2) .. "." .. tostring(kk) .. " = " .. tostring(vv))
                                                            elseif tvv == "Instance" then
                                                                pcall(print, "[Vavilon] UnlockSkins [cliuq] " .. ev .. " " .. skin .. " #" .. tostring(_nC) .. " up" .. tostring(ui2) .. "." .. tostring(kk) .. " = " .. tostring(vv.Name) .. " (" .. vv.ClassName .. ")")
                                                            else
                                                                pcall(print, "[Vavilon] UnlockSkins [cliuq] " .. ev .. " " .. skin .. " #" .. tostring(_nC) .. " up" .. tostring(ui2) .. "." .. tostring(kk) .. " (" .. tvv .. ")")
                                                            end
                                                        end
                                                    end
                                                end
                                            end
                                        end
                                    end
                                end
                            end
                        end
                    end
                end)
            end
            local function _armBtns()
                local _wsgB = _pgK and _pgK:FindFirstChild("MainScreenGui")
                _wsgB = _wsgB and _wsgB:FindFirstChild("WeaponSkinsGUI")
                if not _wsgB then return end
                local okB, descsB = pcall(function() return _wsgB:GetDescendants() end)
                if not (okB and descsB) then return end
                for _, d in ipairs(descsB) do
                    if (d:IsA("TextButton") or d:IsA("ImageButton")) and not _btnSeen[d] then
                        _btnSeen[d] = true
                        if d.Parent and d.Parent:FindFirstChild("SkinInfo") then
                            pcall(_dumpBtn, d)
                        end
                        pcall(function()
                            d.MouseButton1Click:Connect(function()
                                local nm = "?"
                                pcall(function()
                                    local p = d.Parent
                                    if p then
                                        local okSN, sn = pcall(function()
                                            for _, c in ipairs(p:GetDescendants()) do
                                                if c.Name == "SkinName" and c:IsA("TextLabel") then
                                                    return tostring(c.Text)
                                                end
                                            end
                                            return nil
                                        end)
                                        if okSN and sn and #sn > 0 then
                                            nm = sn
                                        elseif p.Name ~= "Entries" and p.Name ~= "Contents" and p.Name ~= "Cases" then
                                            nm = tostring(p.Name)
                                        elseif p.Parent then
                                            nm = tostring(p.Parent.Name)
                                        else
                                            nm = tostring(p.Name)
                                        end
                                    else
                                        nm = tostring(d.Name)
                                    end
                                end)
                                -- v264: SKIN UNLOCK PASS 20 - click-to-equip:
                                -- a click on a skin entry writes THAT skin into
                                -- the EquipSkins slot of THAT weapon, no auto
                                -- assign anywhere - the user equips by hand
                                pcall(function()
                                    local p2 = d.Parent
                                    if not p2 then return end
                                    local en = tostring(p2.Name)
                                    if string.sub(en, 1, 1) ~= "[" then return end
                                    local closeI = string.find(en, "]", 1, true)
                                    if not closeI or closeI >= #en then return end
                                    local wk = string.sub(en, 1, closeI)
                                    local sk = string.sub(en, closeI + 1)
                                    if #sk == 0 then sk = tostring(nm) end
                                    if #sk == 0 or sk == "?" then return end
                                    local lp2 = services.Players.LocalPlayer
                                    local df2 = lp2 and lp2:FindFirstChild("DataFolder")
                                    local in2 = df2 and df2:FindFirstChild("Information")
                                    local es2 = in2 and in2:FindFirstChild("EquipSkins")
                                    if not (es2 and es2:IsA("StringValue")) then return end
                                    local vs2 = tostring(es2.Value)
                                    if vs2 == "" then vs2 = "{}" end
                                    local okD2, curT = pcall(function() return services.HttpService:JSONDecode(vs2) end)
                                    if not okD2 or type(curT) ~= "table" then curT = {} end
                                    curT[wk] = sk
                                    local okE2, enc2 = pcall(function() return services.HttpService:JSONEncode(curT) end)
                                    if not okE2 or type(enc2) ~= "string" then return end
                                    -- v266: SKIN UNLOCK PASS 22 - NATIVE
                                    -- EQUIP: the unlock was always meant to
                                    -- make the GAME mount the skin itself
                                    -- (straight holds, real animations, no
                                    -- mixing) - the server keeps our full
                                    -- skin catalog in DataFolder.Skins, so
                                    -- the REAL equip remote is fired directly
                                    -- with the clicked weapon and skin, the
                                    -- exact call the game own handler makes
                                    do
                                        local _me2 = services.ReplicatedStorage:FindFirstChild("MainEvent")
                                        if _me2 then
                                            task.spawn(function()
                                                local okN1 = pcall(function() _me2:FireServer("EquipWeaponSkins", wk, sk) end)
                                                task.wait(0.2)
                                                local bare2 = wk:gsub("%[", ""):gsub("%]", "")
                                                local okN2 = pcall(function() _me2:FireServer("EquipWeaponSkins", bare2, sk) end)
                                                pcall(print, "[Vavilon] [skin-native] EquipWeaponSkins " .. wk .. " = " .. sk .. " sent (" .. tostring(okN1) .. "/" .. tostring(okN2) .. ") - draw the weapon: if the game mounts it itself the skin works natively")
                                            end)
                                        end
                                    end
                                    -- v270: the proven visual route (the
                                    -- third-party changer recipe) is ON
                                    -- by default - disable with:
                                    -- getgenv().VAVILON_CLONE_FALLBACK = false
                                    if not (type(getgenv) == "function" and getgenv().VAVILON_CLONE_FALLBACK == false) then
                                        local _apF = type(getgenv) == "function" and getgenv().VAVILON_APPLY_SKIN or nil
                                        if type(_apF) == "function" then
                                            task.spawn(function()
                                                local okA, msgA = _apF(wk, sk)
                                                if okA then
                                                    pcall(print, "[Vavilon] [skin-apply] " .. sk .. " on " .. wk .. " - " .. tostring(msgA) .. " - draw the weapon to see it")
                                                else
                                                    pcall(print, "[Vavilon] [skin-apply] FAILED " .. sk .. " on " .. wk .. " - " .. tostring(msgA))
                                                end
                                            end)
                                        else
                                            pcall(print, "[Vavilon] [skin-apply] engine not ready yet - the skin is remembered and applies on the next draw")
                                        end
                                    end
                                    if enc2 == tostring(es2.Value) then return end
                                    es2.Value = enc2
                                    pcall(print, "[Vavilon] [equipskins] click-equip " .. wk .. " = " .. sk .. " - draw the weapon to see it")
                                end)
                                pcall(print, "[Vavilon] UnlockSkins [click] " .. tostring(nm))
                            end)
                        end)
                    end
                end
            end
            pcall(function()
                _svK.Changed:Connect(function(nv)
                    local s = tostring(nv)
                    if s == _lastW then return end
                    pcall(print, "[Vavilon] UnlockSkins: Skins changed -> " .. string.sub(s, 1, 300))
                    -- v253: re-apply after any server reset that leaves
                    -- the value empty or non dictionary; a dict echo of
                    -- our own normalized write stays untouched (no loops)
                    if #s <= 2 or s:sub(1, 1) ~= "{" then
                        task.delay(3, function() _writeK("server-reset") end)
                    end
                end)
            end)
            task.spawn(function()
                local _wsg = _pgK and _pgK:FindFirstChild("MainScreenGui")
                _wsg = _wsg and _wsg:FindFirstChild("WeaponSkinsGUI")
                if not _wsg then return end
                local _wasV = false
                while true do
                    task.wait(1)
                    if type(getgenv) == "function" and getgenv().VAVILON_DEAD then break end
                    local okV, vis = pcall(function() return _wsg.Visible end)
                    if okV and vis then
                        if not _wasV then
                            task.delay(0.5, function() _writeK("ui-open") end)
                            task.delay(3, function() _collectK() _writeK("ui-open-late") end)
                        end
                        -- v248: entries are built lazily - hide locks every
                        -- second while the UI is open (new entries included)
                        pcall(_cosmK)
                        -- v251: arm click loggers on new Buttons too
                        pcall(_armBtns)
                    end
                    _wasV = (okV and vis) or false
                end
            end)
            -- v247: pass 3 recon - the writes are accepted and the game even
            -- normalizes them, yet the locks stay - so the lock state lives
            -- somewhere else (entry attributes or a remote at join). Recon:
            -- (a) full DataFolder dump, (b) remote scan by skin/case/crate/equip,
            -- (c) on the first UI open dump 2 real entries: attributes + children
            -- tree with Visible flags (that is where a lock element will show).
            task.spawn(function()
                task.delay(12, function()
                    pcall(function()
                        for _, ch in ipairs(_dfK:GetChildren()) do
                            local vs = nil
                            if ch:IsA("ValueBase") then
                                local okV2, v2 = pcall(function() return tostring(ch.Value) end)
                                vs = okV2 and v2 or nil
                            end
                            pcall(print, "[Vavilon] UnlockSkins [df] " .. ch.Name .. " (" .. ch.ClassName .. ")" .. (vs and (" = " .. string.sub(vs, 1, 120)) or ""))
                        end
                    end)
                    pcall(function()
                        local _inv = _dfK:FindFirstChild("Inventory")
                        if _inv then
                            local _nI = 0
                            for _, c in ipairs(_inv:GetDescendants()) do
                                if _nI >= 30 then break end
                                _nI = _nI + 1
                                local vs = nil
                                if c:IsA("ValueBase") then
                                    local okV4, v4 = pcall(function() return tostring(c.Value) end)
                                    vs = okV4 and v4 or nil
                                end
                                pcall(print, "[Vavilon] UnlockSkins [inv] " .. c:GetFullName() .. " (" .. c.ClassName .. ")" .. (vs and (" = " .. string.sub(vs, 1, 80)) or ""))
                            end
                            pcall(print, "[Vavilon] UnlockSkins [inv] dumped " .. tostring(_nI) .. " node(s)")
                        else
                            pcall(print, "[Vavilon] UnlockSkins [inv] Inventory folder not found")
                        end
                    end)
                    -- v249: arm change watchers on every weapon value - if an
                    -- equip flips one of these the flip shows up in F9
                    pcall(function()
                        local _invW = _dfK:FindFirstChild("Inventory")
                        if _invW then
                            local _nW = 0
                            for _, c in ipairs(_invW:GetChildren()) do
                                if c:IsA("ValueBase") then
                                    _nW = _nW + 1
                                    pcall(function()
                                        c.Changed:Connect(function(nv)
                                            pcall(print, "[Vavilon] UnlockSkins [inv-changed] " .. c.Name .. " -> " .. tostring(nv))
                                        end)
                                    end)
                                end
                            end
                            pcall(print, "[Vavilon] UnlockSkins [inv] change watchers armed on " .. tostring(_nW) .. " weapon value(s) - equip anything and watch for inv-changed")
                        end
                    end)
                    pcall(function()
                        local _seenR = 0
                        local _roots = { game:GetService("ReplicatedStorage"), game:GetService("ReplicatedFirst"), workspace }
                        for _, rt in ipairs(_roots) do
                            if _seenR >= 40 then break end
                            local okD2, descs2 = pcall(function() return rt:GetDescendants() end)
                            if okD2 and descs2 then
                                for _, d in ipairs(descs2) do
                                    if _seenR >= 40 then break end
                                    local cls = d.ClassName
                                    if cls == "RemoteEvent" or cls == "RemoteFunction" or cls == "UnreliableRemoteEvent" then
                                        local nm = string.lower(d.Name)
                                        if nm:find("skin", 1, true) or nm:find("case", 1, true) or nm:find("crate", 1, true) or nm:find("equip", 1, true) then
                                            _seenR = _seenR + 1
                                            pcall(print, "[Vavilon] UnlockSkins [remote] " .. d:GetFullName() .. " (" .. cls .. ")")
                                        end
                                    end
                                end
                            end
                        end
                        pcall(print, "[Vavilon] UnlockSkins [remote] scan done - " .. tostring(_seenR) .. " hit(s)")
                    end)
                    -- v250: pass 6 recon - the equip is decided client-side and
                    -- no remote fires on a click, so locate the owned-set:
                    -- (a) dump the OTHER DataFolder folders (Information etc.),
                    -- (b) require-scan ModuleScripts for tables that mention
                    -- known skin names (the skin catalog with price/crate data)
                    pcall(function()
                        for _, sub in ipairs(_dfK:GetChildren()) do
                            if sub:IsA("Folder") and sub.Name ~= "Inventory" and sub.Name ~= "Reporters" and sub.Name ~= "AuthorisedReporters" then
                                local _nF = 0
                                for _, c in ipairs(sub:GetDescendants()) do
                                    if _nF >= 40 then break end
                                    _nF = _nF + 1
                                    local vs = nil
                                    if c:IsA("ValueBase") then
                                        local okV5, v5 = pcall(function() return tostring(c.Value) end)
                                        vs = okV5 and v5 or nil
                                    end
                                    pcall(print, "[Vavilon] UnlockSkins [folder:" .. sub.Name .. "] " .. c.Name .. " (" .. c.ClassName .. ")" .. (vs and (" = " .. string.sub(vs, 1, 120)) or ""))
                                end
                                pcall(print, "[Vavilon] UnlockSkins [folder:" .. sub.Name .. "] dumped " .. tostring(_nF) .. " node(s)")
                            end
                        end
                    end)
                    pcall(function()
                        local _probeK = { "Jungle Blaster", "Sushi", "Portal", "Snow Wrap" }
                        local _mods = {}
                        local _rootsM = { services.ReplicatedStorage }
                        local okM, modsF = pcall(function() return services.ReplicatedStorage:FindFirstChild("Modules") end)
                        if okM and modsF then table.insert(_rootsM, modsF) end
                        for _, rt in ipairs(_rootsM) do
                            local okD3, descs3 = pcall(function() return rt:GetDescendants() end)
                            if okD3 and descs3 then
                                for _, d in ipairs(descs3) do
                                    if d:IsA("ModuleScript") and #_mods < 25 then table.insert(_mods, d) end
                                end
                            end
                        end
                        local _hits = 0
                        for _, m in ipairs(_mods) do
                            if _hits >= 8 then break end
                            local okR, res = pcall(require, m)
                            if okR and type(res) == "table" then
                                pcall(function()
                                    local function _walk(t, path, depth)
                        if depth > 4 or _hits >= 8 then return end
                        for k, v in pairs(t) do
                            local ks = tostring(k)
                            local hit = false
                            for _, pk in ipairs(_probeK) do
                                if ks:find(pk, 1, true) then hit = true end
                                if type(v) == "string" and v:find(pk, 1, true) then hit = true end
                            end
                            if hit then
                                _hits = _hits + 1
                                local vs = tostring(v)
                                if type(v) == "table" then vs = "{...}" end
                                pcall(print, "[Vavilon] UnlockSkins [module] " .. m:GetFullName() .. " @ " .. path .. "." .. ks .. " -> " .. string.sub(vs, 1, 100))
                                if _hits >= 8 then return end
                            end
                            if type(v) == "table" and depth < 4 then
                                _walk(v, path .. "." .. ks, depth + 1)
                                if _hits >= 8 then return end
                            end
                        end
                                    end
                                    _walk(res, "root", 1)
                                end)
                            end
                        end
                        pcall(print, "[Vavilon] UnlockSkins [module] probe done - " .. tostring(_hits) .. " hit(s) across " .. tostring(#_mods) .. " module(s)")
                    end)
                    -- v251: pass 7 deep recon
                    -- (a) SkinModules deep dump: weapon keys, one full skin
                    -- entry with all fields, every function inside (a direct
                    -- equip call would bypass the lock check)
                    pcall(function()
                        local smI = services.ReplicatedStorage:FindFirstChild("SkinModules")
                        if not smI then return end
                        local okSI, smT = pcall(require, smI)
                        if not okSI or type(smT) ~= "table" then
                            pcall(print, "[Vavilon] UnlockSkins [sm] require failed - " .. tostring(smT))
                            return
                        end
                        local _nT = 0
                        for wk, wv in pairs(smT) do
                            _nT = _nT + 1
                            if _nT <= 24 then
                                local extra = ""
                                if type(wv) == "table" then
                                    local cnt = 0
                                    for _ in pairs(wv) do cnt = cnt + 1 end
                                    extra = " n=" .. tostring(cnt)
                                end
                                pcall(print, "[Vavilon] UnlockSkins [sm] " .. tostring(wk) .. " (" .. type(wv) .. ")" .. extra)
                            end
                        end
                        pcall(print, "[Vavilon] UnlockSkins [sm] " .. tostring(_nT) .. " top key(s)")
                        local _dumpedOne = false
                        for wk, wv in pairs(smT) do
                            if type(wv) == "table" and not _dumpedOne then
                                for sk, sv in pairs(wv) do
                                    if type(sv) == "table" and not _dumpedOne then
                                        _dumpedOne = true
                                        for fk, fv in pairs(sv) do
                                            local fvs = tostring(fv)
                                            if type(fv) == "table" then
                                                fvs = "{...}"
                                                local cnt2 = 0
                                                for _ in pairs(fv) do cnt2 = cnt2 + 1 end
                                                fvs = fvs .. " n=" .. tostring(cnt2)
                                            end
                                            pcall(print, "[Vavilon] UnlockSkins [sm-field] " .. tostring(wk) .. "." .. tostring(sk) .. "." .. tostring(fk) .. " = " .. string.sub(fvs, 1, 90))
                                        end
                                    end
                                end
                            end
                        end
                        local _nFn = 0
                        local function _fnWalk(t, path, depth)
                            if depth > 3 or _nFn >= 20 then return end
                            for k, v in pairs(t) do
                                if type(v) == "function" then
                                    _nFn = _nFn + 1
                                    pcall(print, "[Vavilon] UnlockSkins [sm-fn] " .. path .. "." .. tostring(k))
                                    if _nFn >= 20 then return end
                                elseif type(v) == "table" and depth < 3 then
                                    _fnWalk(v, path .. "." .. tostring(k), depth + 1)
                                    if _nFn >= 20 then return end
                                end
                            end
                        end
                        _fnWalk(smT, "SM", 1)
                        pcall(print, "[Vavilon] UnlockSkins [sm] deep dump done - " .. tostring(_nFn) .. " function(s)")
                    end)
                    -- (b) ModuleScripts inside PlayerGui - the skin UI logic
                    -- lives there and its cached owned table may be reachable
                    pcall(function()
                        if not _pgK then return end
                        local _list2 = {}
                        local okD4, descs4 = pcall(function() return _pgK:GetDescendants() end)
                        if okD4 and descs4 then
                            for _, d in ipairs(descs4) do
                                if d:IsA("ModuleScript") and #_list2 < 15 then table.insert(_list2, d) end
                            end
                        end
                        local _hits2 = 0
                        for _, m2 in ipairs(_list2) do
                            if _hits2 >= 10 then break end
                            local okR2, res2 = pcall(require, m2)
                            if okR2 and type(res2) == "table" then
                                pcall(function()
                                    local function _walk2(t, path, depth)
                                        if depth > 3 or _hits2 >= 10 then return end
                                        for k, v in pairs(t) do
                                            local ks = tostring(k)
                                            local lk = string.lower(ks)
                                            local hit = lk:find("owned", 1, true) or lk:find("lock", 1, true) or lk:find("skin", 1, true)
                                            if not hit and type(v) == "string" then
                                                local lv = string.lower(v)
                                                hit = lv:find("jungle blaster", 1, true) or lv:find("snow wrap", 1, true)
                                            end
                                            if hit then
                                                _hits2 = _hits2 + 1
                                                local vs = tostring(v)
                                                if type(v) == "table" then vs = "{...}" end
                                                pcall(print, "[Vavilon] UnlockSkins [pgmod] " .. m2:GetFullName() .. " @ " .. path .. "." .. ks .. " -> " .. string.sub(vs, 1, 100))
                                                if _hits2 >= 10 then return end
                                            end
                                            if type(v) == "table" and depth < 3 then
                                                _walk2(v, path .. "." .. ks, depth + 1)
                                                if _hits2 >= 10 then return end
                                            end
                                        end
                                    end
                                    _walk2(res2, "root", 1)
                                end)
                            else
                                pcall(print, "[Vavilon] UnlockSkins [pgmod] " .. m2:GetFullName() .. " - require failed or not a table")
                            end
                        end
                        pcall(print, "[Vavilon] UnlockSkins [pgmod] probe done - " .. tostring(#_list2) .. " module(s), " .. tostring(_hits2) .. " hit(s)")
                    end)
                end)
                local _wsg3 = _pgK and _pgK:FindFirstChild("MainScreenGui")
                _wsg3 = _wsg3 and _wsg3:FindFirstChild("WeaponSkinsGUI")
                local _dumpedE = 0
                local _dumpAt = 0
                while true do
                    task.wait(1)
                    if type(getgenv) == "function" and getgenv().VAVILON_DEAD then break end
                    local okV3, vis3 = pcall(function() return _wsg3 and _wsg3.Visible end)
                    -- v249: the first dump can hit an empty Entries list (built lazily) - retry up to 3 times
                    if okV3 and vis3 and _dumpedE < 3 and os.clock() - _dumpAt >= 4 then
                        _dumpAt = os.clock()
                        _dumpedE = _dumpedE + 1
                        task.delay(3, function()
                            pcall(function()
                                local _e3 = _pgK and _pgK:FindFirstChild("MainScreenGui")
                                _e3 = _e3 and _e3:FindFirstChild("WeaponSkinsGUI")
                                _e3 = _e3 and _e3:FindFirstChild("Body")
                                _e3 = _e3 and _e3:FindFirstChild("Wrapper")
                                _e3 = _e3 and _e3:FindFirstChild("SkinView")
                                _e3 = _e3 and _e3:FindFirstChild("Frame")
                                _e3 = _e3 and _e3:FindFirstChild("Skins")
                                _e3 = _e3 and _e3:FindFirstChild("Contents")
                                _e3 = _e3 and _e3:FindFirstChild("Entries")
                                if not _e3 then
                                    pcall(print, "[Vavilon] UnlockSkins [entry] Entries not found - send the UnlockScan lines")
                                    return
                                end
                                local _nE = 0
                                for _, e in ipairs(_e3:GetChildren()) do
                                    if _nE >= 2 then break end
                                    if e.Name ~= "SkinEntryTemplate" and e:IsA("GuiObject") then
                                        _nE = _nE + 1
                                        pcall(function()
                                            local s = ""
                                            for k, v in pairs(e:GetAttributes()) do s = s .. k .. "=" .. tostring(v) .. " " end
                                            pcall(print, "[Vavilon] UnlockSkins [entry] " .. e.Name .. " attrs: " .. (s ~= "" and s or "(none)"))
                                        end)
                                        local _cE = 0
                                        for _, c1 in ipairs(e:GetDescendants()) do
                                            if _cE >= 25 then break end
                                            _cE = _cE + 1
                                            local extra = ""
                                            pcall(function()
                                                if c1:IsA("GuiObject") then extra = " vis=" .. tostring(c1.Visible) end
                                            end)
                                            pcall(print, "[Vavilon] UnlockSkins [entry]   " .. c1.Name .. " (" .. c1.ClassName .. ")" .. extra)
                                        end
                                    end
                                end
                                pcall(print, "[Vavilon] UnlockSkins [entry] dumped " .. tostring(_nE) .. " entry(ies)")
                            end)
                        end)
                    end
                end
            end)
            getgenv().VAVILON_SKINS_ORIG = function()
                pcall(function() _svK.Value = _origK end)
                pcall(print, "[Vavilon] UnlockSkins: original value restored")
            end
            _writeK("load")
        end)
    end)
end
-- v190: instance generation. Every load bumps a shared counter; anti-stomp
-- actions only run in the freshest instance. A stale instance that survived
-- eject/re-inject can never fire its engage again - this killed the v189
-- test: the old v187 instance was still alive and its Destroy engage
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
    local _stP = type(getgenv) == "function" and getgenv().VAVILON_STORM or nil
    if _stP and os.clock() < (_stP.t or 0) then return end
    sound:Stop()
    sound.TimePosition = 0
    services.SoundService:PlayLocalSound(sound)
    if dur then task.delay(dur, function()
        local _stD = type(getgenv) == "function" and getgenv().VAVILON_STORM or nil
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

local function _defaultSettings()
    return {
    Silent = { Enabled = false, Mode = "Always", Active = false, Bind = "B", FOV = 1000, Spread = 100, Wall = false, Knock = false, AimPart = "Head", ShowCircle = false, Prediction = 0, AutoPrediction = false, PriorityOnly = false, FastLead = false, VoidTarget = false },
    Camlock = {
        Enabled = false, ToggleKey = "C", Mode = "Toggle", AutoToggle = false,
        HitPart = "HumanoidRootPart", EasingStyle = "Quad", EasingDirection = "Out",
        FOVRadius = 150, ShowCircle = false, ClosestPointMode = "Default", ClosestPointScale = 0,
        Smooth = 0, PullStrengthEnabled = false, PullStrengthBase = 0, PullStrengthMove = 0,
        PredictionEnabled = false, PredictionX = 0, PredictionY = 0, PredictionZ = 0,
        MaxDistance = 0,
        Conditions = { ForceField = false, Visible = false, Carried = false, Knocked = false, SelfKnocked = false },
    },
    TriggerBot = { Enabled = false, FOV = 60, Delay = 0.25, Bind = "V" },
    RapidFire = { Enabled = false, Floor = 0.05 },
    Resolver = { Enabled = false, Forgiveness = 10, Refresh = 1.5 },
    Strafe = { Enabled = false, Bind = "G", Radius = 45, Height = 10, Speed = 40, SelectRadius = 400, Random = false, RandBind = "H", RandSelect = 3000, RandRadius = 45, RandSpeed = 60 },
    HitSounds = { Enabled = false, Sound = "Bubble", Volume = 5 },
    HitEffect = { Enabled = false, Time = 0.5, Color = Color3.fromRGB(255, 60, 60) },
    WorldVisuals = { Fullbright = false, NoShadows = false, AmbientEnabled = false, AmbientColor = Color3.fromRGB(140, 110, 255), Saturation = 0 },
    ESP = { Enabled = false, Bind = "P", Active = false, Box = false, Name = false, Health = false, Armor = false, Distance = false, Tracer = false, Look = false, RenderDist = 500, ForceFrames = false, Color = Color3.fromRGB(255, 0, 0) },
    Speed = { Enabled = false, Value = 50, Active = false, Bind = "X" },
    Jump = { Enabled = false, Value = 100, Active = false, Bind = "Z" },
    Spider = { Enabled = false, Value = 55, Active = false, Bind = "Space" },
    Hitbox = { HeadSize = 1, Transparency = 0.5, Color = Color3.fromRGB(255, 105, 180), Enabled = false },
    AutoArmor = { Enabled = false },
    AutoTarget = { Enabled = false, Range = 1000 },
    SpamStomp = { Enabled = false },
    Shop = { Auto = {}, AmmoCount = 2 },
    Avatar = { Headless = false, Korblox = false, NoAccessories = false },
    AntiStomp = { Enabled = false },
    Sticky = { Enabled = false },
    Misc = { InfJump = false, SaveReset = false, ClickTP = false, ClickTPBind = "T", NoClip = false, NoClipBind = "N", NoClipActive = false, ReturnDeath = false, KeybindsHUD = true, KeybindsHUDActive = true, KeybindsHUDTransparency = 0.25, TabsLayout = "Side" },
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

local skinLoaderLoaded = false
local _skinOk, _skinErr = false, "loading..."
task.delay(3, function()
    -- v239: a re-inject seconds after eject starts the skin engine while the
    -- executor is still settling - that window produced the load-time storms.
    -- If eject happened less than 15s ago, wait out the remainder first.
    do
        local _ejT = type(getgenv) == "function" and getgenv().VAVILON_EJECT_T or nil
        if type(_ejT) == "number" then
            local _since = os.time() - _ejT
            if _since >= 0 and _since < 15 then
                pcall(print, "[Vavilon] fresh re-inject after eject - skin engine start delayed " .. tostring(15 - _since) .. "s")
                task.wait(15 - _since)
            end
        end
    end
    -- v230: if a C stack storm is active at init time the CTN gate used to
    -- swallow the whole skin engine startup (early return, no retry, no
    -- message) - skins never applied and nothing ever printed. Wait out the
    -- pause window, then start the engine anyway.
    local _initTries = 0
    while _initTries < 60 do
        local _stI = type(getgenv) == "function" and getgenv().VAVILON_STORM or nil
        if not (_stI and os.clock() < (_stI.t or 0)) then break end
        if _initTries == 0 then
            pcall(print, "[Vavilon] storm active at skin engine init - waiting it out")
        end
        task.wait(3)
        _initTries = _initTries + 1
    end
    CTN_NO_VIRTUALIZE(function()
local _ok1, _err1 = pcall(function()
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
    local _v16WarnAt = 0
    local wait = task.wait
    local function v16(p1)
        local _scMsg = tostring(p1)
        _pcall(function()
            local _stE = type(getgenv) == "function" and getgenv().VAVILON_STORM or nil
            if _stE and _scMsg:find("stack overflow", 1, true) then
                -- v227: use the shared backoff instead of a flat 5s pause
                if state._sfyStorm then
                    state._sfyStorm(_scMsg)
                else
                    _stE.t = os.clock() + 5
                    _stE.n = (_stE.n or 0) + 1
                end
            end
        end)
        -- v227: warn anti-spam (see state._sfy)
        if os.clock() > (_v16WarnAt or 0) then
            _v16WarnAt = os.clock() + 2
            warn("[SkinChanger Error]:", _scMsg)
        end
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
            -- v212: built-in gun skin textures, external-method asset IDs
            -- (direct TextureID write on the Default part - works even when the
            -- game's SkinModules module is missing, renamed or changed). One
            -- entry per weapon per skin; guns missing here fall through to the
            -- game module as before.
            -- v215: FULL baked skin texture table from the in-game dump
-- (584 texture entries across 18 weapons); resolved FIRST by v48,
-- works even when the game's SkinModules module is missing
t13.value99 = {
    ["1984"] = { ["[AK47]"] = "rbxassetid://9402123344", ["[AR]"] = "rbxassetid://9401997867", ["[AUG]"] = "rbxassetid://9401825845", ["[Double-Barrel SG]"] = "rbxassetid://9401429541", ["[Drum-Shotgun]"] = "rbxassetid://16689465255", ["[DrumGun]"] = "rbxassetid://9381540698", ["[Flamethrower]"] = "rbxassetid://9400536953", ["[Glock]"] = "rbxassetid://9401696528", ["[LMG]"] = "rbxassetid://9400165161", ["[P90]"] = "rbxassetid://9399883452", ["[RPG]"] = "rbxassetid://9399837867", ["[Rifle]"] = "rbxassetid://11005598085", ["[SMG]"] = "rbxassetid://9387602769", ["[Shotgun]"] = "rbxassetid://9387838948", ["[SilencerAR]"] = "rbxassetid://9401997867", ["[Silencer]"] = "rbxassetid://9401696528", ["[TacticalShotgun]"] = "rbxassetid://9402269596" },
    ["Battleworn Blue"] = { ["[AK47]"] = "rbxassetid://8213551140", ["[AR]"] = "rbxassetid://8212972476", ["[Drum-Shotgun]"] = "rbxassetid://16677041651", ["[SilencerAR]"] = "rbxassetid://8212972476" },
    ["Battleworn Green"] = { ["[AK47]"] = "rbxassetid://8213540594", ["[AR]"] = "rbxassetid://8212952678", ["[AUG]"] = "rbxassetid://8212698585", ["[Double-Barrel SG]"] = "rbxassetid://8212275962", ["[Drum-Shotgun]"] = "rbxassetid://16677029205", ["[DrumGun]"] = "rbxassetid://8185356861", ["[Flamethrower]"] = "rbxassetid://8205935393", ["[Glock]"] = "rbxassetid://8212444417", ["[LMG]"] = "rbxassetid://8205498477", ["[P90]"] = "rbxassetid://8205069485", ["[RPG]"] = "rbxassetid://8200732479", ["[Revolver]"] = "rbxassetid://8174665752", ["[Rifle]"] = "rbxassetid://11005121335", ["[SMG]"] = "rbxassetid://8199419655", ["[Shotgun]"] = "rbxassetid://8200212723", ["[SilencerAR]"] = "rbxassetid://8212952678", ["[Silencer]"] = "rbxassetid://8212444417", ["[TacticalShotgun]"] = "rbxassetid://9202807512" },
    ["Battleworn Lilac"] = { ["[Glock]"] = "rbxassetid://8212451534", ["[Silencer]"] = "rbxassetid://8212451534" },
    ["Battleworn Orange"] = { ["[AK47]"] = "rbxassetid://8213558744", ["[AR]"] = "rbxassetid://8212975065", ["[AUG]"] = "rbxassetid://8212708853", ["[Double-Barrel SG]"] = "rbxassetid://8212282697", ["[Drum-Shotgun]"] = "rbxassetid://16677121846", ["[DrumGun]"] = "rbxassetid://8185410368", ["[Flamethrower]"] = "rbxassetid://8205948312", ["[Glock]"] = "rbxassetid://8212455391", ["[LMG]"] = "rbxassetid://8205517033", ["[P90]"] = "rbxassetid://8205123590", ["[RPG]"] = "rbxassetid://8200757388", ["[Rifle]"] = "rbxassetid://11005088938", ["[SMG]"] = "rbxassetid://8199473055", ["[Shotgun]"] = "rbxassetid://8200235920", ["[SilencerAR]"] = "rbxassetid://8212975065", ["[Silencer]"] = "rbxassetid://8212455391", ["[TacticalShotgun]"] = "rbxassetid://9202877794" },
    ["Battleworn Pink"] = { ["[AK47]"] = "rbxassetid://8213556073", ["[AR]"] = "rbxassetid://8212991595", ["[AUG]"] = "rbxassetid://8212725557", ["[Drum-Shotgun]"] = "rbxassetid://16677013306", ["[DrumGun]"] = "rbxassetid://8200161894", ["[Flamethrower]"] = "rbxassetid://8206047590", ["[Glock]"] = "rbxassetid://8212459430", ["[LMG]"] = "rbxassetid://8205523035", ["[P90]"] = "rbxassetid://8205144857", ["[RPG]"] = "rbxassetid://8200764100", ["[Revolver]"] = "rbxassetid://8174725170", ["[Rifle]"] = "rbxassetid://11005005067", ["[SMG]"] = "rbxassetid://8199477007", ["[Shotgun]"] = "rbxassetid://8200239202", ["[SilencerAR]"] = "rbxassetid://8212991595", ["[Silencer]"] = "rbxassetid://8212459430", ["[TacticalShotgun]"] = "rbxassetid://9202903532" },
    ["Battleworn Purple"] = { ["[AK47]"] = "rbxassetid://8213553838", ["[AR]"] = "rbxassetid://8212955941", ["[AUG]"] = "rbxassetid://8212740914", ["[Double-Barrel SG]"] = "rbxassetid://8212279414", ["[Drum-Shotgun]"] = "rbxassetid://16677050965", ["[DrumGun]"] = "rbxassetid://8185370548", ["[Flamethrower]"] = "rbxassetid://8205939544", ["[Glock]"] = "rbxassetid://8212448336", ["[LMG]"] = "rbxassetid://8205505332", ["[P90]"] = "rbxassetid://8205076879", ["[RPG]"] = "rbxassetid://8200745198", ["[Revolver]"] = "rbxassetid://8174703251", ["[Rifle]"] = "rbxassetid://11005107116", ["[SMG]"] = "rbxassetid://8199431005", ["[Shotgun]"] = "rbxassetid://8200227785", ["[SilencerAR]"] = "rbxassetid://8212955941", ["[Silencer]"] = "rbxassetid://8212448336", ["[TacticalShotgun]"] = "rbxassetid://9202833643" },
    ["Battleworn Red"] = { ["[AK47]"] = "rbxassetid://8213544761", ["[AR]"] = "rbxassetid://8212959581", ["[AUG]"] = "rbxassetid://8212702975", ["[Drum-Shotgun]"] = "rbxassetid://16677055685", ["[DrumGun]"] = "rbxassetid://8185380857", ["[LMG]"] = "rbxassetid://8205510598", ["[P90]"] = "rbxassetid://8205089535", ["[RPG]"] = "rbxassetid://8200751938", ["[Revolver]"] = "rbxassetid://8175126370", ["[Rifle]"] = "rbxassetid://11004990352", ["[SMG]"] = "rbxassetid://8199451863", ["[Shotgun]"] = "rbxassetid://8200231458", ["[SilencerAR]"] = "rbxassetid://8212959581", ["[TacticalShotgun]"] = "rbxassetid://9202860371" },
    ["Battleworn Silver"] = { ["[AUG]"] = "rbxassetid://8212718221", ["[Double-Barrel SG]"] = "rbxassetid://8212286567", ["[Flamethrower]"] = "rbxassetid://8205943484", ["[SMG]"] = "rbxassetid://8199458294" },
    ["Battleworn Yellowish"] = { ["[Revolver]"] = "rbxassetid://8175111007" },
    ["Biohazard"] = { ["[AK47]"] = "rbxassetid://8213570295", ["[AR]"] = "rbxassetid://8213165917", ["[AUG]"] = "rbxassetid://8212784351", ["[Double-Barrel SG]"] = "rbxassetid://8212375936", ["[DrumGun]"] = "rbxassetid://8185845811", ["[Flamethrower]"] = "rbxassetid://8206488418", ["[Glock]"] = "rbxassetid://8212630941", ["[LMG]"] = "rbxassetid://8205697183", ["[P90]"] = "rbxassetid://8205367433", ["[RPG]"] = "rbxassetid://8201028034", ["[Revolver]"] = "rbxassetid://8174086219", ["[Rifle]"] = "rbxassetid://11002735610", ["[SMG]"] = "rbxassetid://8199866150", ["[Shotgun]"] = "rbxassetid://8200611946", ["[SilencerAR]"] = "rbxassetid://8213165917", ["[Silencer]"] = "rbxassetid://8212630941", ["[TacticalShotgun]"] = "rbxassetid://9203513612" },
    ["Black & White"] = { ["[AK47]"] = "rbxassetid://8213564638", ["[AUG]"] = "rbxassetid://8213284596", ["[Double-Barrel SG]"] = "rbxassetid://8213280304", ["[DrumGun]"] = "rbxassetid://8185562852", ["[Flamethrower]"] = "rbxassetid://8213235948", ["[Glock]"] = "rbxassetid://8213282241", ["[LMG]"] = "rbxassetid://8205575208", ["[P90]"] = "rbxassetid://8205257625", ["[RPG]"] = "rbxassetid://8200850424", ["[Revolver]"] = "rbxassetid://8174185468", ["[Rifle]"] = "rbxassetid://11003890838", ["[SMG]"] = "rbxassetid://8199502936", ["[Shotgun]"] = "rbxassetid://8200281207", ["[Silencer]"] = "rbxassetid://8213282241", ["[TacticalShotgun]"] = "rbxassetid://9203220557" },
    ["Black White"] = { ["[Drum-Shotgun]"] = "rbxassetid://16677918724" },
    ["Blue Wrap"] = { ["[AK47]"] = "rbxassetid://11698561489", ["[AR]"] = "rbxassetid://11698534667", ["[AUG]"] = "rbxassetid://11698514224", ["[Double-Barrel SG]"] = "rbxassetid://11698398802", ["[DrumGun]"] = "rbxassetid://11698163446", ["[Flamethrower]"] = "rbxassetid://11698368556", ["[Glock]"] = "rbxassetid://11698455542", ["[LMG]"] = "rbxassetid://11698339260", ["[P90]"] = "rbxassetid://11698322674", ["[RPG]"] = "rbxassetid://11698306888", ["[Revolver]"] = "rbxassetid://11691558717", ["[Rifle]"] = "rbxassetid://11698597549", ["[SMG]"] = "rbxassetid://11698185046", ["[Shotgun]"] = "rbxassetid://11698229652", ["[SilencerAR]"] = "rbxassetid://11698534667", ["[Silencer]"] = "rbxassetid://11698455542", ["[TacticalShotgun]"] = "rbxassetid://11698585498" },
    ["Christmas Wrap"] = { ["[AK47]"] = "rbxassetid://11698558392", ["[AR]"] = "rbxassetid://11698532205", ["[AUG]"] = "rbxassetid://11698511107", ["[Double-Barrel SG]"] = "rbxassetid://11698395299", ["[DrumGun]"] = "rbxassetid://11698156920", ["[Flamethrower]"] = "rbxassetid://11698359790", ["[Glock]"] = "rbxassetid://11698421659", ["[LMG]"] = "rbxassetid://11698336424", ["[P90]"] = "rbxassetid://11698320640", ["[RPG]"] = "rbxassetid://11698303361", ["[Revolver]"] = "rbxassetid://11691406715", ["[Rifle]"] = "rbxassetid://11698595906", ["[SMG]"] = "rbxassetid://11698177379", ["[Shotgun]"] = "rbxassetid://11698222649", ["[SilencerAR]"] = "rbxassetid://11698532205", ["[Silencer]"] = "rbxassetid://11698421659", ["[TacticalShotgun]"] = "rbxassetid://11698582341" },
    ["DH-Stars"] = { ["[Double-Barrel SG]"] = "rbxassetid://9379871038" },
    ["Danger"] = { ["[AK47]"] = "rbxassetid://8213561927", ["[AR]"] = "rbxassetid://8213019535", ["[AUG]"] = "rbxassetid://8212747403", ["[Double-Barrel SG]"] = "rbxassetid://8212316849", ["[DrumGun]"] = "rbxassetid://8185515967", ["[Flamethrower]"] = "rbxassetid://8206051335", ["[Glock]"] = "rbxassetid://8212481264", ["[LMG]"] = "rbxassetid://8205558639", ["[P90]"] = "rbxassetid://8205219107", ["[RPG]"] = "rbxassetid://8200822253", ["[Revolver]"] = "rbxassetid://8174602579", ["[Rifle]"] = "rbxassetid://11004865054", ["[SMG]"] = "rbxassetid://8199481436", ["[Shotgun]"] = "rbxassetid://8200263229", ["[SilencerAR]"] = "rbxassetid://8213019535", ["[Silencer]"] = "rbxassetid://8212481264", ["[TacticalShotgun]"] = "rbxassetid://9203188586" },
    ["Fish"] = { ["[Double-Barrel SG]"] = "rbxassetid://11982219253", ["[Shotgun]"] = "rbxassetid://11990563033" },
    ["Future"] = { ["[AR]"] = "rbxassetid://8213025576", ["[AUG]"] = "rbxassetid://8212749719", ["[Double-Barrel SG]"] = "rbxassetid://8212323155", ["[DrumGun]"] = "rbxassetid://8185721916", ["[Flamethrower]"] = "rbxassetid://8206268974", ["[Glock]"] = "rbxassetid://8212487510", ["[LMG]"] = "rbxassetid://8205585472", ["[P90]"] = "rbxassetid://8205265666", ["[RPG]"] = "rbxassetid://8200866435", ["[Rifle]"] = "rbxassetid://11003588453", ["[SMG]"] = "rbxassetid://8199514095", ["[Shotgun]"] = "rbxassetid://8200452630", ["[SilencerAR]"] = "rbxassetid://8213025576", ["[Silencer]"] = "rbxassetid://8212487510", ["[TacticalShotgun]"] = "rbxassetid://9203241308" },
    ["Galaxy"] = { ["[AK47]"] = "rbxassetid://9402132929", ["[AR]"] = "rbxassetid://9402007158", ["[AUG]"] = "rbxassetid://9401832956", ["[Double-Barrel SG]"] = "rbxassetid://9401441647", ["[Drum-Shotgun]"] = "rbxassetid://16677641392", ["[DrumGun]"] = "rbxassetid://9381577172", ["[Flamethrower]"] = "rbxassetid://9400558000", ["[Glock]"] = "rbxassetid://9401709916", ["[LMG]"] = "rbxassetid://9400170566", ["[P90]"] = "rbxassetid://9399887933", ["[RPG]"] = "rbxassetid://9399842353", ["[Revolver]"] = "rbxassetid://9370936730", ["[Rifle]"] = "rbxassetid://11005648299", ["[SMG]"] = "rbxassetid://9387614760", ["[Shotgun]"] = "rbxassetid://9387933478", ["[SilencerAR]"] = "rbxassetid://9402007158", ["[Silencer]"] = "rbxassetid://9401709916", ["[TacticalShotgun]"] = "rbxassetid://9402279010" },
    ["Glassy"] = { ["[AK47]"] = "rbxassetid://9402177431", ["[AR]"] = "rbxassetid://9402055602", ["[AUG]"] = "rbxassetid://9401880668", ["[Double-Barrel SG]"] = "rbxassetid://9401514811", ["[DrumGun]"] = "rbxassetid://9381654654", ["[Flamethrower]"] = "rbxassetid://9400780662", ["[Glock]"] = "rbxassetid://9401756373", ["[LMG]"] = "rbxassetid://9400188666", ["[P90]"] = "rbxassetid://9399907224", ["[RPG]"] = "rbxassetid://9399859827", ["[Revolver]"] = "rbxassetid://9381241993", ["[Rifle]"] = "rbxassetid://11005857694", ["[SMG]"] = "rbxassetid://9387705178", ["[Shotgun]"] = "rbxassetid://9387975634", ["[SilencerAR]"] = "rbxassetid://9402055602", ["[Silencer]"] = "rbxassetid://9401756373", ["[TacticalShotgun]"] = "rbxassetid://9402335893" },
    ["Gold Glory"] = { ["[AK47]"] = "rbxassetid://8213606202", ["[AR]"] = "rbxassetid://8213175568", ["[AUG]"] = "rbxassetid://8212809463", ["[Double-Barrel SG]"] = "rbxassetid://8212394280", ["[Drum-Shotgun]"] = "rbxassetid://16677186951", ["[DrumGun]"] = "rbxassetid://8186168230", ["[Flamethrower]"] = "rbxassetid://8208010648", ["[Glock]"] = "rbxassetid://8212667115", ["[LMG]"] = "rbxassetid://8205719479", ["[P90]"] = "rbxassetid://8205397990", ["[RPG]"] = "rbxassetid://8201059812", ["[Revolver]"] = "rbxassetid://8173955378", ["[Rifle]"] = "rbxassetid://11002383233", ["[SMG]"] = "rbxassetid://8199883519", ["[Shotgun]"] = "rbxassetid://8200657428", ["[SilencerAR]"] = "rbxassetid://8213175568", ["[Silencer]"] = "rbxassetid://8212667115", ["[TacticalShotgun]"] = "rbxassetid://9203647967" },
    ["Halloween"] = { ["[AR]"] = "rbxassetid://11241216355" },
    ["Icey"] = { ["[AK47]"] = "rbxassetid://8213567693", ["[AR]"] = "rbxassetid://8213028694", ["[AUG]"] = "rbxassetid://8212763285", ["[Double-Barrel SG]"] = "rbxassetid://8212348203", ["[Drum-Shotgun]"] = "rbxassetid://16677229978", ["[DrumGun]"] = "rbxassetid://8185793923", ["[Flamethrower]"] = "rbxassetid://8206347935", ["[Glock]"] = "rbxassetid://8212534706", ["[LMG]"] = "rbxassetid://8205620131", ["[P90]"] = "rbxassetid://8205325456", ["[RPG]"] = "rbxassetid://8200890494", ["[Revolver]"] = "rbxassetid://8174472966", ["[Rifle]"] = "rbxassetid://11003474703", ["[SMG]"] = "rbxassetid://8199653818", ["[Shotgun]"] = "rbxassetid://8200567741", ["[SilencerAR]"] = "rbxassetid://8213028694", ["[Silencer]"] = "rbxassetid://8212534706", ["[TacticalShotgun]"] = "rbxassetid://9203412138" },
    ["Inferno"] = { ["[AK47]"] = "rbxassetid://9402094255", ["[AR]"] = "rbxassetid://9401972413", ["[AUG]"] = "rbxassetid://9401802930", ["[Double-Barrel SG]"] = "rbxassetid://9401416743", ["[Drum-Shotgun]"] = "rbxassetid://16689348102", ["[DrumGun]"] = "rbxassetid://9381496666", ["[Flamethrower]"] = "rbxassetid://9400503673", ["[Glock]"] = "rbxassetid://9401670081", ["[LMG]"] = "rbxassetid://9400160302", ["[P90]"] = "rbxassetid://9399878713", ["[RPG]"] = "rbxassetid://9399831924", ["[Revolver]"] = "rbxassetid://9370404463", ["[Rifle]"] = "rbxassetid://11005464864", ["[SMG]"] = "rbxassetid://9387593777", ["[Shotgun]"] = "rbxassetid://9387831940", ["[SilencerAR]"] = "rbxassetid://9401972413", ["[Silencer]"] = "rbxassetid://9401670081", ["[TacticalShotgun]"] = "rbxassetid://9402244359" },
    ["Jungle Blaster"] = { ["[AK47]"] = "rbxassetid://9402075015", ["[AR]"] = "rbxassetid://9401951892", ["[AUG]"] = "rbxassetid://9401790525", ["[Double-Barrel SG]"] = "rbxassetid://9401115062", ["[Drum-Shotgun]"] = "rbxassetid://16689483120", ["[DrumGun]"] = "rbxassetid://9381458764", ["[Flamethrower]"] = "rbxassetid://9400231739", ["[Glock]"] = "rbxassetid://9401623473", ["[LMG]"] = "rbxassetid://9400157516", ["[P90]"] = "rbxassetid://9399869525", ["[RPG]"] = "rbxassetid://9399823174", ["[Revolver]"] = "rbxassetid://9370252940", ["[Rifle]"] = "rbxassetid://11005316501", ["[SMG]"] = "rbxassetid://9383258180", ["[Shotgun]"] = "rbxassetid://9387823994", ["[SilencerAR]"] = "rbxassetid://9401951892", ["[Silencer]"] = "rbxassetid://9401623473", ["[TacticalShotgun]"] = "rbxassetid://9402233425" },
    ["Light Camo"] = { ["[Drum-Shotgun]"] = "rbxassetid://16689491845" },
    ["Luck"] = { ["[AK47]"] = "rbxassetid://12806176107", ["[AR]"] = "rbxassetid://12806134043", ["[AUG]"] = "rbxassetid://12806062046", ["[Double-Barrel SG]"] = "rbxassetid://12805836044", ["[Drum-Shotgun]"] = "rbxassetid://16689728694", ["[DrumGun]"] = "rbxassetid://12805073311", ["[Flamethrower]"] = "rbxassetid://12805759408", ["[Glock]"] = "rbxassetid://12805896214", ["[LMG]"] = "rbxassetid://12805709973", ["[P90]"] = "rbxassetid://12805653252", ["[RPG]"] = "rbxassetid://12805600861", ["[Revolver]"] = "rbxassetid://12804964131", ["[Rifle]"] = "rbxassetid://12806251553", ["[SMG]"] = "rbxassetid://12805137874", ["[Shotgun]"] = "rbxassetid://12805506654", ["[SilencerAR]"] = "rbxassetid://12806134043", ["[Silencer]"] = "rbxassetid://12805896214", ["[TacticalShotgun]"] = "rbxassetid://12806214848" },
    ["Matrix"] = { ["[AK47]"] = "rbxassetid://9402147406", ["[AR]"] = "rbxassetid://9402023983", ["[AUG]"] = "rbxassetid://9401855319", ["[Double-Barrel SG]"] = "rbxassetid://9401457713", ["[DrumGun]"] = "rbxassetid://9381601709", ["[Flamethrower]"] = "rbxassetid://9400582867", ["[Glock]"] = "rbxassetid://9401727978", ["[LMG]"] = "rbxassetid://9400178599", ["[P90]"] = "rbxassetid://9399894480", ["[RPG]"] = "rbxassetid://9399850204", ["[Revolver]"] = "rbxassetid://9380928144", ["[Rifle]"] = "rbxassetid://11005757368", ["[SMG]"] = "rbxassetid://9387681455", ["[Shotgun]"] = "rbxassetid://9387945198", ["[SilencerAR]"] = "rbxassetid://9402023983", ["[Silencer]"] = "rbxassetid://9401727978", ["[TacticalShotgun]"] = "rbxassetid://9402295362" },
    ["Patriot"] = { ["[AK47]"] = "rbxassetid://9402153356", ["[AR]"] = "rbxassetid://9402025791", ["[AUG]"] = "rbxassetid://9401860175", ["[Double-Barrel SG]"] = "rbxassetid://9401462565", ["[Drum-Shotgun]"] = "rbxassetid://16689431385", ["[DrumGun]"] = "rbxassetid://9381609962", ["[Flamethrower]"] = "rbxassetid://9400735643", ["[Glock]"] = "rbxassetid://9401734730", ["[LMG]"] = "rbxassetid://9400182123", ["[P90]"] = "rbxassetid://9399897656", ["[RPG]"] = "rbxassetid://9399852838", ["[Revolver]"] = "rbxassetid://9381087467", ["[Rifle]"] = "rbxassetid://11005714634", ["[SMG]"] = "rbxassetid://9387686285", ["[Shotgun]"] = "rbxassetid://9387953763", ["[SilencerAR]"] = "rbxassetid://9402025791", ["[Silencer]"] = "rbxassetid://9401734730", ["[TacticalShotgun]"] = "rbxassetid://9402301039" },
    ["Pink Fuchsia"] = { ["[AK47]"] = "rbxassetid://9402143081", ["[AR]"] = "rbxassetid://9402014215", ["[AUG]"] = "rbxassetid://9401850278", ["[Double-Barrel SG]"] = "rbxassetid://9401454599", ["[Drum-Shotgun]"] = "rbxassetid://16689527835", ["[DrumGun]"] = "rbxassetid://9381588907", ["[Flamethrower]"] = "rbxassetid://9400576948", ["[Glock]"] = "rbxassetid://9401723658", ["[LMG]"] = "rbxassetid://9400176153", ["[P90]"] = "rbxassetid://9399892203", ["[RPG]"] = "rbxassetid://9399847783", ["[Revolver]"] = "rbxassetid://9379588832", ["[Rifle]"] = "rbxassetid://11005735080", ["[SMG]"] = "rbxassetid://9387676494", ["[Shotgun]"] = "rbxassetid://9387941195", ["[SilencerAR]"] = "rbxassetid://9402014215", ["[Silencer]"] = "rbxassetid://9401723658", ["[TacticalShotgun]"] = "rbxassetid://9402291717" },
    ["Premium Red"] = { ["[AK47]"] = "rbxassetid://9402165796", ["[AR]"] = "rbxassetid://9402044786", ["[AUG]"] = "rbxassetid://9401873003", ["[Double-Barrel SG]"] = "rbxassetid://9401505985", ["[DrumGun]"] = "rbxassetid://9381636386", ["[Flamethrower]"] = "rbxassetid://9400770169", ["[Glock]"] = "rbxassetid://9401747845", ["[LMG]"] = "rbxassetid://9400184078", ["[P90]"] = "rbxassetid://9399899904", ["[RPG]"] = "rbxassetid://9399855314", ["[Revolver]"] = "rbxassetid://9381169424", ["[Rifle]"] = "rbxassetid://11005808616", ["[SMG]"] = "rbxassetid://9387692876", ["[Shotgun]"] = "rbxassetid://9387966449", ["[SilencerAR]"] = "rbxassetid://9402044786", ["[Silencer]"] = "rbxassetid://9401747845", ["[TacticalShotgun]"] = "rbxassetid://9402318974" },
    ["Premium Yellow"] = { ["[AK47]"] = "rbxassetid://9402168602", ["[AR]"] = "rbxassetid://9402049161", ["[AUG]"] = "rbxassetid://9401877388", ["[Double-Barrel SG]"] = "rbxassetid://9401510373", ["[DrumGun]"] = "rbxassetid://9381646935", ["[Flamethrower]"] = "rbxassetid://9400778632", ["[Glock]"] = "rbxassetid://9401750648", ["[LMG]"] = "rbxassetid://9400186284", ["[P90]"] = "rbxassetid://9399901738", ["[RPG]"] = "rbxassetid://9399857061", ["[Revolver]"] = "rbxassetid://9381205789", ["[Rifle]"] = "rbxassetid://11005835348", ["[SMG]"] = "rbxassetid://9387695275", ["[Shotgun]"] = "rbxassetid://9387971280", ["[SilencerAR]"] = "rbxassetid://9402049161", ["[Silencer]"] = "rbxassetid://9401750648", ["[TacticalShotgun]"] = "rbxassetid://9402324986" },
    ["Purple Yellow Wrap"] = { ["[AK47]"] = "rbxassetid://11698565005", ["[AR]"] = "rbxassetid://11698536498", ["[AUG]"] = "rbxassetid://11698517061", ["[Double-Barrel SG]"] = "rbxassetid://11698405675", ["[Drum-Shotgun]"] = "rbxassetid://16677910627", ["[DrumGun]"] = "rbxassetid://11698166618", ["[Flamethrower]"] = "rbxassetid://11698374020", ["[Glock]"] = "rbxassetid://11698428136", ["[LMG]"] = "rbxassetid://11698342231", ["[P90]"] = "rbxassetid://11698324470", ["[RPG]"] = "rbxassetid://11698310571", ["[Revolver]"] = "rbxassetid://11691734370", ["[Rifle]"] = "rbxassetid://11698600572", ["[SMG]"] = "rbxassetid://11698181071", ["[Shotgun]"] = "rbxassetid://11698286812", ["[SilencerAR]"] = "rbxassetid://11698536498", ["[Silencer]"] = "rbxassetid://11698428136", ["[TacticalShotgun]"] = "rbxassetid://11698587778" },
    ["Rainbow"] = { ["[AK47]"] = "rbxassetid://12899655828", ["[AR]"] = "rbxassetid://12899633890", ["[AUG]"] = "rbxassetid://12899730688", ["[Double-Barrel SG]"] = "rbxassetid://12899533307", ["[Drum-Shotgun]"] = "rbxassetid://16677272911", ["[DrumGun]"] = "rbxassetid://12899291391", ["[Flamethrower]"] = "rbxassetid://12899496204", ["[Glock]"] = "rbxassetid://12899580244", ["[LMG]"] = "rbxassetid://12899469894", ["[P90]"] = "rbxassetid://12899451616", ["[RPG]"] = "rbxassetid://12899423289", ["[Revolver]"] = "rbxassetid://12898879990", ["[Rifle]"] = "rbxassetid://12899704735", ["[SMG]"] = "rbxassetid://12899335260", ["[Shotgun]"] = "rbxassetid://12899388473", ["[SilencerAR]"] = "rbxassetid://12899633890", ["[Silencer]"] = "rbxassetid://12899580244", ["[TacticalShotgun]"] = "rbxassetid://12899678631" },
    ["Red Death"] = { ["[AK47]"] = "rbxassetid://8213572965", ["[AR]"] = "rbxassetid://8213168054", ["[AUG]"] = "rbxassetid://8212802637", ["[Double-Barrel SG]"] = "rbxassetid://8212384179", ["[Drum-Shotgun]"] = "rbxassetid://16677149439", ["[DrumGun]"] = "rbxassetid://8186385983", ["[Flamethrower]"] = "rbxassetid://8206707126", ["[Glock]"] = "rbxassetid://8212637463", ["[LMG]"] = "rbxassetid://8205713344", ["[P90]"] = "rbxassetid://8205381104", ["[RPG]"] = "rbxassetid://8201055935", ["[Revolver]"] = "rbxassetid://8173928665", ["[Rifle]"] = "rbxassetid://11002464706", ["[SMG]"] = "rbxassetid://8199875638", ["[Shotgun]"] = "rbxassetid://8200647420", ["[SilencerAR]"] = "rbxassetid://8213168054", ["[Silencer]"] = "rbxassetid://8212637463", ["[TacticalShotgun]"] = "rbxassetid://9203641766" },
    ["Red Hot"] = { ["[AK47]"] = "rbxassetid://9368888318", ["[AR]"] = "rbxassetid://9401937265", ["[AUG]"] = "rbxassetid://9401784838", ["[Double-Barrel SG]"] = "rbxassetid://9400904953", ["[DrumGun]"] = "rbxassetid://9381379210", ["[Flamethrower]"] = "rbxassetid://9400200285", ["[Glock]"] = "rbxassetid://9401611034", ["[LMG]"] = "rbxassetid://9399928853", ["[P90]"] = "rbxassetid://9399866877", ["[RPG]"] = "rbxassetid://9399820193", ["[Revolver]"] = "rbxassetid://9367918526", ["[Rifle]"] = "rbxassetid://11005271062", ["[SMG]"] = "rbxassetid://9383235024", ["[Shotgun]"] = "rbxassetid://9387819403", ["[SilencerAR]"] = "rbxassetid://9401937265", ["[Silencer]"] = "rbxassetid://9401611034", ["[TacticalShotgun]"] = "rbxassetid://9402226585" },
    ["Red Tiger"] = { ["[AK47]"] = "rbxassetid://9402128607", ["[AR]"] = "rbxassetid://9402003717", ["[AUG]"] = "rbxassetid://9401836335", ["[Double-Barrel SG]"] = "rbxassetid://9401436298", ["[DrumGun]"] = "rbxassetid://9381562454", ["[Flamethrower]"] = "rbxassetid://9400550556", ["[Glock]"] = "rbxassetid://9401714006", ["[LMG]"] = "rbxassetid://9400167413", ["[P90]"] = "rbxassetid://9399886010", ["[RPG]"] = "rbxassetid://9399840628", ["[Revolver]"] = "rbxassetid://9370881350", ["[Rifle]"] = "rbxassetid://11005631418", ["[SMG]"] = "rbxassetid://9387607679", ["[Shotgun]"] = "rbxassetid://9387930616", ["[SilencerAR]"] = "rbxassetid://9402003717", ["[Silencer]"] = "rbxassetid://9401714006", ["[TacticalShotgun]"] = "rbxassetid://9402275753" },
    ["Snow Wrap"] = { ["[AK47]"] = "rbxassetid://11698567925", ["[AR]"] = "rbxassetid://11698542283", ["[AUG]"] = "rbxassetid://11698520432", ["[Double-Barrel SG]"] = "rbxassetid://11698411164", ["[DrumGun]"] = "rbxassetid://11698171250", ["[Flamethrower]"] = "rbxassetid://11698381683", ["[Glock]"] = "rbxassetid://11698450494", ["[LMG]"] = "rbxassetid://11698345931", ["[P90]"] = "rbxassetid://11698328153", ["[RPG]"] = "rbxassetid://11698313175", ["[Revolver]"] = "rbxassetid://11698051393", ["[Rifle]"] = "rbxassetid://11698603515", ["[SMG]"] = "rbxassetid://11698207341", ["[Shotgun]"] = "rbxassetid://11698280015", ["[SilencerAR]"] = "rbxassetid://11698542283", ["[Silencer]"] = "rbxassetid://11698450494", ["[TacticalShotgun]"] = "rbxassetid://11698590246" },
    ["Valentine"] = { ["[AK47]"] = "rbxassetid://12115438326", ["[AR]"] = "rbxassetid://12115236401", ["[AUG]"] = "rbxassetid://12115122137", ["[Double-Barrel SG]"] = "rbxassetid://12114956009", ["[DrumGun]"] = "rbxassetid://12110731451", ["[Flamethrower]"] = "rbxassetid://12114451976", ["[Glock]"] = "rbxassetid://12115024879", ["[LMG]"] = "rbxassetid://12114906111", ["[P90]"] = "rbxassetid://12114736740", ["[RPG]"] = "rbxassetid://12114648605", ["[Revolver]"] = "rbxassetid://12110413906", ["[Rifle]"] = "rbxassetid://12115564779", ["[SMG]"] = "rbxassetid://12110803753", ["[Shotgun]"] = "rbxassetid://12111111962", ["[SilencerAR]"] = "rbxassetid://12115236401", ["[Silencer]"] = "rbxassetid://12115024879", ["[TacticalShotgun]"] = "rbxassetid://12115525020" },
    ["Venom"] = { ["[AK47]"] = "rbxassetid://9402109360", ["[AR]"] = "rbxassetid://9401985175", ["[AUG]"] = "rbxassetid://9401812015", ["[Double-Barrel SG]"] = "rbxassetid://9401418244", ["[DrumGun]"] = "rbxassetid://9381523079", ["[Flamethrower]"] = "rbxassetid://9400520290", ["[Glock]"] = "rbxassetid://9401683246", ["[LMG]"] = "rbxassetid://9400162704", ["[P90]"] = "rbxassetid://9399880968", ["[RPG]"] = "rbxassetid://9399835270", ["[Revolver]"] = "rbxassetid://9370655779", ["[Rifle]"] = "rbxassetid://11005542274", ["[SMG]"] = "rbxassetid://9387598203", ["[Shotgun]"] = "rbxassetid://9387835160", ["[SilencerAR]"] = "rbxassetid://9401985175", ["[Silencer]"] = "rbxassetid://9401683246", ["[TacticalShotgun]"] = "rbxassetid://9402258939" },
    ["White Stripes"] = { ["[AK47]"] = "rbxassetid://9402137566", ["[AR]"] = "rbxassetid://9402011516", ["[AUG]"] = "rbxassetid://9401844534", ["[Double-Barrel SG]"] = "rbxassetid://9401449568", ["[DrumGun]"] = "rbxassetid://9381571514", ["[Flamethrower]"] = "rbxassetid://9400569162", ["[Glock]"] = "rbxassetid://9401719450", ["[LMG]"] = "rbxassetid://9400173576", ["[P90]"] = "rbxassetid://9399890039", ["[RPG]"] = "rbxassetid://9399845630", ["[Revolver]"] = "rbxassetid://9378802766", ["[Rifle]"] = "rbxassetid://11005666467", ["[SMG]"] = "rbxassetid://9387673853", ["[Shotgun]"] = "rbxassetid://9387936870", ["[SilencerAR]"] = "rbxassetid://9402011516", ["[Silencer]"] = "rbxassetid://9401719450", ["[TacticalShotgun]"] = "rbxassetid://9402283247" },
}
shared.VavilonBakedSkins = t13.value99
-- v217: baked per-skin shoot sounds from the F9 dump (weapon -> skin -> id)
t13.value98 = {
    ["[AK47]"] = { ["Balloon"] = "rbxassetid://77339223520257", ["Block"] = "rbxassetid://138878950726382", ["Emerald"] = "rbxassetid://103040553991088", ["GPOII"] = "rbxassetid://78583197428542", ["Heartbreak"] = "rbxassetid://85000144708220", ["Kingpin"] = "rbxassetid://75691007582052", ["Lovely"] = "rbxassetid://110934942751821", ["SteamPunk"] = "rbxassetid://136909360369090", ["XMAS24"] = "rbxassetid://123011868543903" },
    ["[AUG]"] = { ["GPOII"] = "rbxassetid://95563780564111", ["Military"] = "rbxassetid://17112890716" },
    ["[Deagle]"] = { ["Balloon"] = "rbxassetid://135720398759973", ["ETERNAL"] = "rbxassetid://72264670843921", ["Gold"] = "rbxassetid://15399809021", ["Kawaii"] = "rbxassetid://84628908853159", ["Sakura"] = "rbxassetid://1898322396", ["Shark"] = "rbxassetid://71153739828259", ["SpiderLily"] = "rbxassetid://110614647697589", ["World"] = "rbxassetid://129375913068889" },
    ["[Double-Barrel SG]"] = { ["8-BIT"] = "rbxassetid://13326578563", ["Aqua"] = "rbxassetid://137783932140587", ["Arcade"] = "rbxassetid://110368146859788", ["Balloon"] = "rbxassetid://88727203512067", ["Beary"] = "rbxassetid://116474115862608", ["Block"] = "rbxassetid://93400904715157", ["Blossom"] = "rbxassetid://139081905154614", ["Brainrot"] = "rbxassetid://111800302123591", ["Bubu"] = "rbxassetid://107323774030401", ["Butterfly"] = "rbxassetid://91190443400371", ["Candy"] = "rbxassetid://14723117395", ["Car"] = "rbxassetid://14756582969", ["Cartoon"] = "rbxassetid://14220912852", ["Cat"] = "rbxassetid://18544603790", ["Cupid"] = "rbxassetid://16288437724", ["Dog"] = "rbxassetid://100523775391013", ["Dragon"] = "rbxassetid://14217795454", ["Duck"] = "rbxassetid://110943889630181", ["ETERNAL"] = "rbxassetid://95707762760616", ["Emerald"] = "rbxassetid://125041355318256", ["Etheral"] = "rbxassetid://15399811188", ["Flower"] = "rbxassetid://14056053588", ["GPOII"] = "rbxassetid://98362382710844", ["Golden Age"] = "rbxassetid://4915503055", ["Gothic"] = "rbxassetid://17602201464", ["Grumpy"] = "rbxassetid://125554376391633", ["Halloween 26"] = "rbxassetid://87910177306648", ["Halloween23"] = "rbxassetid://14924282919", ["Heartbreak"] = "rbxassetid://98535314062308", ["Heaven"] = "rbxassetid://14489852879", ["Ice"] = "rbxassetid://15406386266", ["Iced Out"] = "rbxassetid://18451942374", ["Jellyfish"] = "rbxassetid://111122815625474", ["Kawaii"] = "rbxassetid://105741227380431", ["Kingpin"] = "rbxassetid://119974798460939", ["Love"] = "rbxassetid://16261762000", ["Lovely"] = "rbxassetid://119355039072313", ["Magma"] = "rbxassetid://15213898825", ["Metal"] = "rbxassetid://18451940456", ["Military"] = "rbxassetid://17112869797", ["Music"] = "rbxassetid://111174517017211", ["Mystical"] = "rbxassetid://14489879252", ["Nightmare"] = "rbxassetid://112852649518907", ["Ninja"] = "rbxassetid://16261771310", ["Paper"] = "rbxassetid://2216910282", ["Penguin"] = "rbxassetid://18118815374", ["Petal"] = "rbxassetid://126687851372723", ["Portal"] = "rbxassetid://16058593129", ["PumpkinCat"] = "rbxassetid://135460031313216", ["Reptile"] = "rbxassetid://18765107628", ["Ribbon"] = "rbxassetid://95628005967537", ["Ruby"] = "rbxassetid://17357456635", ["Samurai"] = "rbxassetid://137208667640870", ["Shader"] = "rbxassetid://16770021510", ["Shark"] = "rbxassetid://77007323642188", ["Short Cake"] = "rbxassetid://119641390502237", ["Shrimp"] = "rbxassetid://137934105715537", ["ShrimpII"] = "rbxassetid://137934105715537", ["Skull"] = "rbxassetid://128192636594926", ["Soul"] = "rbxassetid://14909164664", ["SoulII"] = "rbxassetid://123435432846282", ["Spooky"] = "rbxassetid://15213877115", ["Stars"] = "rbxassetid://14389114705", ["SteamPunk"] = "rbxassetid://107987652499446", ["Sushi"] = "rbxassetid://107260280041961", ["Tact"] = "rbxassetid://13988900457", ["Toy"] = "rbxassetid://13613388954", ["Undead"] = "rbxassetid://15223916929", ["Unicorn"] = "rbxassetid://18765222975", ["Water"] = "rbxassetid://13814990235", ["Wild West"] = "rbxassetid://16059272442", ["Wire"] = "rbxassetid://79458401721332", ["World"] = "rbxassetid://96505402143194", ["Wraith"] = "rbxassetid://90493052103619", ["XMAS"] = "rbxassetid://15687264072", ["XMAS24"] = "rbxassetid://137028053918695", ["Xmas25"] = "rbxassetid://96586386001838" },
    ["[Drum-Shotgun]"] = { ["Cat"] = "rbxassetid://18544602257", ["Gothic"] = "rbxassetid://17602205811", ["Music"] = "rbxassetid://90787137211901", ["Smoking Gun"] = "rbxassetid://13998711419" },
    ["[DrumGun]"] = { ["Balloon"] = "rbxassetid://107594773250490", ["Block"] = "rbxassetid://139299573953114", ["Lovely"] = "rbxassetid://77106819060358" },
    ["[Flamethrower]"] = { ["8-BIT"] = "rbxassetid://13326580115", ["Cartoon"] = "rbxassetid://14221003962", ["Doll"] = "rbxassetid://14756581082", ["Duck"] = "rbxassetid://81035822617326", ["Etheral"] = "rbxassetid://15399809966", ["Kitty"] = "rbxassetid://13483026017", ["Love"] = "rbxassetid://16261763131", ["Metal"] = "rbxassetid://18451940702", ["Mystical"] = "rbxassetid://14489872762", ["Nightmare"] = "rbxassetid://106964303019596", ["Penguin"] = "rbxassetid://18118813295", ["Ruby"] = "rbxassetid://17357495951", ["Shader"] = "rbxassetid://16770006541", ["Short Cake"] = "rbxassetid://117398846352558", ["Shrimp"] = "rbxassetid://111331347593896", ["Spooky"] = "rbxassetid://15214302197", ["Stars"] = "rbxassetid://14389134755", ["VIP"] = "rbxassetid://126752127101770", ["Water"] = "rbxassetid://13814992711", ["Wire"] = "rbxassetid://112387917734373", ["XMAS"] = "rbxassetid://15688971249", ["XMAS24"] = "rbxassetid://113245452705209" },
    ["[Flintlock]"] = { ["Balloon"] = "rbxassetid://93873923648475", ["ETERNAL"] = "rbxassetid://104242512975033", ["Music"] = "rbxassetid://93873923648475" },
    ["[LMG]"] = { ["Candy"] = "rbxassetid://14748185495", ["Grumpy"] = "rbxassetid://128423995004738", ["SteamPunk"] = "rbxassetid://127133529146734", ["Toy"] = "rbxassetid://13613391426" },
    ["[Revolver]"] = { ["67"] = "rbxassetid://73728984303088", ["8-BIT"] = "rbxassetid://13326584088", ["Aqua"] = "rbxassetid://77877805688791", ["Arcade"] = "rbxassetid://110368146859788", ["Arcane"] = "rbxassetid://138294775037037", ["Balloon"] = "rbxassetid://128173194634855", ["Beary"] = "rbxassetid://79176333823171", ["Blaze"] = "rbxassetid://14217797127", ["Block"] = "rbxassetid://120844949960456", ["Blossom"] = "rbxassetid://118191571968642", ["Brainrot"] = "rbxassetid://77072005767426", ["Bubu"] = "rbxassetid://72355942395359", ["Butterfly"] = "rbxassetid://135313010828275", ["Candy"] = "rbxassetid://14723119555", ["CandyCane"] = "rbxassetid://134944277318607", ["Cartoon"] = "rbxassetid://14221101923", ["Cat"] = "rbxassetid://18544605344", ["Cloud"] = "rbxassetid://14056055126", ["Cupid"] = "rbxassetid://16288431925", ["DH-Stars II"] = "rbxassetid://14489869355", ["DH-Verified"] = "rbxassetid://14489870949", ["Devil"] = "rbxassetid://14056056444", ["Dog"] = "rbxassetid://92939773583554", ["Dragon"] = "rbxassetid://14217797127", ["Duck"] = "rbxassetid://9068554227", ["ETERNAL"] = "rbxassetid://77402954139971", ["Emerald"] = "rbxassetid://119530007559356", ["Etheral"] = "rbxassetid://15399809021", ["GPO-Magma"] = "rbxassetid://13998711419", ["Galactic"] = "rbxassetid://13633362452", ["Gift"] = "rbxassetid://112857941112336", ["Golden Age"] = "rbxassetid://1898322396", ["Gothic"] = "rbxassetid://17602200008", ["Grumpy"] = "rbxassetid://78903650873779", ["Halloween 26"] = "rbxassetid://125317720843900", ["Halloween23"] = "rbxassetid://14924285721", ["Heartbreak"] = "rbxassetid://75266404083038", ["Heaven"] = "rbxassetid://14489857436", ["Ice"] = "rbxassetid://15406384208", ["Iced Out"] = "rbxassetid://18451940923", ["Jellyfish"] = "rbxassetid://85220466131662", ["Kingpin"] = "rbxassetid://139960164192232", ["Kitty"] = "rbxassetid://13483022860", ["Long Revolver"] = "rbxassetid://15399809021", ["Love"] = "rbxassetid://16261765368", ["Lovely"] = "rbxassetid://103455625507300", ["Metal"] = "rbxassetid://18451940254", ["Military"] = "rbxassetid://17112871265", ["Music"] = "rbxassetid://118684771066024", ["Mystical"] = "rbxassetid://14489866118", ["Nightmare"] = "rbxassetid://115296346118531", ["Ninja"] = "rbxassetid://16261769155", ["Numbers"] = "rbxassetid://15213902810", ["Paper"] = "rbxassetid://2216910282", ["Penguin"] = "rbxassetid://18118806821", ["Petal"] = "rbxassetid://76767718985581", ["Portal"] = "rbxassetid://16058589069", ["PrestigeCandyCane"] = "rbxassetid://134944277318607", ["PumpkinCat"] = "rbxassetid://97573309604247", ["PurpleRedDualRev"] = "rbxassetid://78926603310634", ["Raygun"] = "rbxassetid://14924279286", ["Red Skull"] = "rbxassetid://13487882844", ["Reptile"] = "rbxassetid://18765105546", ["Ribbon"] = "rbxassetid://110258794101678", ["Ruby"] = "rbxassetid://17357458201", ["Runic"] = "rbxassetid://127779654910836", ["Samurai"] = "rbxassetid://98007273539077", ["Shader"] = "rbxassetid://16770025133", ["Shark"] = "rbxassetid://114336681419439", ["Short Cake"] = "rbxassetid://105992000298300", ["Shrimp"] = "rbxassetid://73490821658639", ["Skeleton"] = "rbxassetid://14756583545", ["Skull"] = "rbxassetid://98205941197426", ["Soul"] = "rbxassetid://14909152822", ["SoulII"] = "rbxassetid://87939395577246", ["Spectre"] = "rbxassetid://121242311511721", ["Spooky"] = "rbxassetid://15213881775", ["Stars"] = "rbxassetid://14389138191", ["SteamPunk"] = "rbxassetid://116559352331694", ["Summer"] = "rbxassetid://77877805688791", ["Sushi"] = "rbxassetid://76854891484529", ["Tact"] = "rbxassetid://13850086195", ["Thunder II"] = "rbxassetid://14389138191", ["Toy"] = "rbxassetid://13613387797", ["Toy Revolver"] = "rbxassetid://1583819337", ["Undead"] = "rbxassetid://15156010943", ["Unicorn"] = "rbxassetid://18765097838", ["VIP"] = "rbxassetid://81346891510006", ["Void"] = "rbxassetid://14756584250", ["Water"] = "rbxassetid://13814989290", ["Web-Hero"] = "rbxassetid://13814390550", ["Web-Hero II"] = "rbxassetid://13814390550", ["Web-Hero III"] = "rbxassetid://13814390550", ["Wild West"] = "rbxassetid://16058573275", ["Wire"] = "rbxassetid://78998428531397", ["World"] = "rbxassetid://105501727653885", ["Wraith"] = "rbxassetid://78663382121406", ["Wrapped"] = "rbxassetid://138260441260915", ["XMAS"] = "rbxassetid://15687321055", ["XMAS24"] = "rbxassetid://72097093595333", ["Xmas25"] = "rbxassetid://121145407969220" },
    ["[Rifle]"] = { ["Balloon"] = "rbxassetid://112605254462451", ["Block"] = "rbxassetid://140484839977883", ["ETERNAL"] = "rbxassetid://135094373377312", ["GPO-Light"] = "rbxassetid://4815420566", ["Grumpy"] = "rbxassetid://128876136252634", ["Lovely"] = "rbxassetid://130915564792085", ["Metal"] = "rbxassetid://18451941131", ["SteamPunk"] = "rbxassetid://97798369957302", ["VIP"] = "rbxassetid://90494782417836" },
    ["[SMG]"] = { ["Block"] = "rbxassetid://134966710075594", ["ETERNAL"] = "rbxassetid://107013024403667", ["GPOII"] = "rbxassetid://4815420566", ["Tact"] = "rbxassetid://13850089197", ["Wire"] = "rbxassetid://129021245022676" },
    ["[Shotgun]"] = { ["Balloon"] = "rbxassetid://133173125798359", ["Brainrot"] = "rbxassetid://87313699968788", ["Halloween23"] = "rbxassetid://14924268000", ["Kitty"] = "rbxassetid://13483035672", ["Lovely"] = "rbxassetid://118290900618078", ["Tact"] = "rbxassetid://13988901716" },
    ["[SilencerAR]"] = { ["Kawaii"] = "rbxassetid://92249210843758" },
    ["[Silencer]"] = { ["Mummy"] = "rbxassetid://14924271596", ["Tact"] = "rbxassetid://13850087044" },
    ["[TacticalShotgun]"] = { ["Balloon"] = "rbxassetid://123973895922055", ["Beary"] = "rbxassetid://75070852924504", ["Block"] = "rbxassetid://79110967026487", ["Brainrot"] = "rbxassetid://74223188353348", ["Cloud"] = "rbxassetid://14056055126", ["Dog"] = "rbxassetid://87912389027731", ["ETERNAL"] = "rbxassetid://122525750681675", ["GPO-Magma"] = "rbxassetid://13998711419", ["Galactic"] = "rbxassetid://13633363615", ["Halloween23"] = "rbxassetid://14924256223", ["Heartbreak"] = "rbxassetid://129994956077006", ["Ice"] = "rbxassetid://15406389055", ["Jellyfish"] = "rbxassetid://114828567215535", ["Love"] = "rbxassetid://16261768576", ["Lovely"] = "rbxassetid://91833342757364", ["Military"] = "rbxassetid://17112868370", ["Numbers"] = "rbxassetid://15213902810", ["Portal"] = "rbxassetid://16058586473", ["Soul"] = "rbxassetid://14918188609", ["Spooky"] = "rbxassetid://15213894253", ["SteamPunk"] = "rbxassetid://103648652190960", ["Summer"] = "rbxassetid://13814989290", ["Sushi"] = "rbxassetid://96891193071532", ["Tact"] = "rbxassetid://13850091297", ["Undead"] = "rbxassetid://15164928475", ["Unicorn"] = "rbxassetid://18765085012", ["Void"] = "rbxassetid://14756584641", ["Water"] = "rbxassetid://13814991449" },
}
shared.VavilonBakedSounds = t13.value98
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
                -- v219: do NOT require the SkinModules module by default. Its
                -- own embedded engine errors with "loadstring:983: attempt to
                -- index function with '<skin>'" whenever a skin is applied and
                -- can freeze the whole game. Everything we need works without
                -- it: baked textures/sounds are built in and knife/gun meshes
                -- come from the module's child folders (Meshes/Knives) which
                -- need no require. Set getgenv().VAVILON_ENABLE_SKIN_MODULE =
                -- true before injection to restore the original require.
                if not (type(getgenv) == "function" and getgenv().VAVILON_ENABLE_SKIN_MODULE) then
                    return nil
                end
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
                -- v212: built-in texture skins first - guaranteed assets even
                -- when the game's SkinModules module is missing or changed
                local _own = t13.value99[p15]
                if not _own then _own = t13.value99[p15:gsub("-", " ")] end
                if not _own then
                    -- v215: normalized match - "RedDeath"/"red death"/"Red Death" all hit
                    local _nk = p15:lower():gsub("%s", ""):gsub("-", "")
                    for _sk, _tbl in pairs(t13.value99) do
                        if _sk:lower():gsub("%s", ""):gsub("-", "") == _nk then _own = _tbl break end
                    end
                end
                if _own then
                    local _t = _own[p14]
                    if not _t then _t = _own["[" .. p14:gsub("%[", ""):gsub("%]", "") .. "]"] end
                    if _t then return { TextureID = _t } end
                end
                local v171 = v47()
                if not v171 then return nil end
                local v172 = v171[p14] or v171["[" .. p14:gsub("%[", ""):gsub("%]", "") .. "]"]
                -- v219: module entries may be non-tables - never index them
                if type(v172) ~= "table" then return nil end
                local _r1 = v172[p15]
                if not _r1 then _r1 = v172[(p15:gsub("-", " "))] end
                if not _r1 then _r1 = v172[(p15:gsub("-", ""))] end
                return _r1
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
-- v271 PASS 28: exact knife mount frames taken from the proven third-party
-- changer (KnifeCFrameData): same weld semantics as value13
-- (Part0 = tool Default part, Part1 = skin mesh, C0 = hold frame), one
-- exact CFrame per knife skin. Keyed tool name colon skin. Learned real
-- game offsets still replay on top when a genuine game mount was seen.
            t13.value11 = { ["[Silencer]:Electric"] = cFrame, ["[Glock]:Electric"] = cFrame, ["[Double-Barrel SG]:8 Bit"] = CFrame.Angles(math.pi / 2, 0, 0),
            ["[Knife]:Aqua"] = CFrame.new(-0.07, -0.02, 0.1517, 0, 1, 0, 1, 0, 0, 0, 0, -1),
            ["[Knife]:Arcane"] = CFrame.new(0, 0, 0, 0, 1, 0, -1, 0, 0, 0, 0, -1),
            ["[Knife]:Balloon"] = CFrame.new(-0.707, 0.1097, -0.0029, 0, 1, 0, 1, 0, 0, 0, 0, -1),
            ["[Knife]:Ban Hammer"] = CFrame.new(-0.0201, -0.0473, -0.0001, 0, 1, -0.0028, 0, -0.0028, -1, -1, 0, 0),
            ["[Knife]:Banana"] = CFrame.new(-0.3712, -0.1312, 0.0764, 0, 1, 0, 0, 0, -1, -1, 0, 0),
            ["[Knife]:Bat Sharp"] = CFrame.new(0.0206, 0.0713, -0.0302, 1, 0, 0, 0, -1, 0, 0, 0, -1),
            ["[Knife]:Beary"] = CFrame.new(0.1, -0.08, -1.8, 0, 1, 0, 1, 0, 0, 0, 0, -1),
            ["[Knife]:Black Marker"] = CFrame.new(0.0357, 0.0153, 0.0236, 0, 1, 0, 0, 0, 1, 1, 0, 0),
            ["[Knife]:Block"] = CFrame.new(-0.4198, -0.0009, 0.0199, 0, 0.0028, -1, 0, 1, 0.0028, 1, 0, 0),
            ["[Knife]:Blossom"] = CFrame.new(-0.6, 0.0272, -0.1611, 0, 1, 0, -1, 0, 0, 0, 0, 1),
            ["[Knife]:Blue Dagger"] = CFrame.new(0.6726, -0.0406, -0.1298, 0, 1, 0, -1, 0, 0, 0, 0, 1),
            ["[Knife]:Blue Marker"] = CFrame.new(0.0357, 0.0153, 0.0236, 0, 1, 0, 0, 0, 1, 1, 0, 0),
            ["[Knife]:Boxcutter"] = CFrame.new(0.1335, -0.0369, 0.0362, 1, 0, 0, 0, -1, 0, 0, 0, -1),
            ["[Knife]:Boy"] = CFrame.new(-0.0212, 0.1697, -0.0284, 0, 1, 0, 1, 0, 0, 0, 0, -1),
            ["[Knife]:Brainrot"] = CFrame.new(0, 0, 0, 0, 1, 0, -1, 0, 0, 0, 0, -1),
            ["[Knife]:Brown Marker"] = CFrame.new(0.0357, 0.0153, 0.0236, 0, 1, 0, 0, 0, 1, 1, 0, 0),
            ["[Knife]:Bubu"] = CFrame.new(0.006, 0.5219, 0.0138, 0, 0, -1, 1, 0, 0, 0, -1, 0),
            ["[Knife]:Buster"] = CFrame.new(0.2843, -0.008, 0.0139, 0, 1, 0, 0, 0, 1, 1, 0, 0),
            ["[Knife]:Butterfly"] = CFrame.new(0.248, -0.0401, -0.0659, 0, 1, 0, 1, 0, 0, 0, 0, -1),
            ["[Knife]:Candy"] = CFrame.new(0.8449, 0.132, -0.0134, 0, 0, -1, 0, 1, 0, 1, 0, 0),
            ["[Knife]:Candy Skewer"] = CFrame.new(-0.16, 0, 0, 0, 1, 0, 0, 0, 1, 1, 0, 0),
            ["[Knife]:Cartoon"] = CFrame.new(0.0095, 0.0122, 0.0054, 0, 1, 0, -1, 0, 0, 0, 0, 1),
            ["[Knife]:Cat"] = CFrame.new(-1.2578, 0.018, 0.0354, 0, 0, 1, 0, 1, 0, -1, 0, 0),
            ["[Knife]:Crystal Karambit"] = CFrame.new(-1.5997, -0.0777, -0.0473, 0, 0.3746, -0.9272, 0, 0.9272, 0.3746, 1, 0, 0),
            ["[Knife]:Cupid"] = CFrame.new(0.248, -0.0401, -0.0659, 0, 1, 0, 1, 0, 0, 0, 0, -1),
            ["[Knife]:CyanKarambit"] = CFrame.new(-0.07, -0.02, 0.1517, 0, 1, 0, 1, 0, 0, 0, 0, -1),
            ["[Knife]:Dog"] = CFrame.new(0, 0, 0, 0, 1, 0, -1, 0, 0, 0, 0, -1),
            ["[Knife]:Dragon"] = CFrame.new(0.1715, -0.0721, -0.0172, 0, 1, 0, -1, 0, 0, 0, 0, 1),
            ["[Knife]:Dual Bayonets"] = CFrame.new(-0.5204, 0.0484, -0.0011, 0, 1, 0, 1, 0, 0, 0, 0, -1),
            ["[Knife]:DualCryptos"] = CFrame.new(0.1149, 0.1385, -0.0219, 0, 1, 0, 0, 0, -1, -1, 0, 0),
            ["[Knife]:Duck"] = CFrame.new(0, 0, 0, 0, 1, 0, -1, 0, 0, 0, 0, -1),
            ["[Knife]:ETERNAL"] = CFrame.new(-0.2, 0.15, 0, 0, 1, 0, 0, 0, -1, -1, 0, 0),
            ["[Knife]:Emerald"] = CFrame.new(0.1545, 0.1167, 0.0003, 0, 1, 0, -1, 0, 0, 0, 0, 1),
            ["[Knife]:Emerald Butterfly"] = CFrame.new(0.1299, 0.0244, -0.0149, 1, 0, 0, 0, -1, 0, 0, 0, -1),
            ["[Knife]:Emerald-Bayonet"] = CFrame.new(0.248, -0.0401, -0.0659, 0, 1, 0, 1, 0, 0, 0, 0, -1),
            ["[Knife]:Etheral"] = CFrame.new(0.5409, -0.0025, 0.1248, -1, 0, 0, 0, 1, 0, 0, 0, -1),
            ["[Knife]:Frog"] = CFrame.new(0.7638, 0.0409, -0.0497, 0.3746, 0.9272, 0, -0.9272, 0.3746, 0, 0, 0, 1),
            ["[Knife]:GPO-Knife"] = CFrame.new(0.693, -0.0903, -0.0029, -1, 0, 0, 0, 1, 0, 0, 0, -1),
            ["[Knife]:GPO-Knife Prestige"] = CFrame.new(0.693, -0.0903, -0.0029, -1, 0, 0, 0, 1, 0, 0, 0, -1),
            ["[Knife]:GPOII"] = CFrame.new(0.248, -0.0401, -0.0659, 0, 1, 0, 1, 0, 0, 0, 0, -1),
            ["[Knife]:Galactic"] = CFrame.new(-0.2615, 0.0143, 0.0307, 0, 1, 0, 0, 0, 1, 1, 0, 0),
            ["[Knife]:Galactic-Red"] = CFrame.new(-0.2615, 0.0143, 0.0307, 0, 1, 0, 0, 0, 1, 1, 0, 0),
            ["[Knife]:Galaxy Karambit"] = CFrame.new(-1.2811, -0.0814, -0.0313, -0.342, -0.9397, 0, -0.9397, 0.342, 0, 0, 0, -1),
            ["[Knife]:GingerBread"] = CFrame.new(0.3, 0, 0, 0, 1, 0, 0, 0, -1, -1, 0, 0),
            ["[Knife]:Girl"] = CFrame.new(0.1689, 0.0224, 0.0336, 0, 1, 0, 1, 0, 0, 0, 0, -1),
            ["[Knife]:Golden"] = CFrame.new(0.2692, 0.0061, -0.0048, 0, 1, 0, 0, 0, -1, -1, 0, 0),
            ["[Knife]:Golden Age Tanto"] = CFrame.new(0.3955, -0.0088, -0.0174, 0, 1, 0, 1, 0, 0, 0, 0, -1),
            ["[Knife]:Gothic"] = CFrame.new(-0.1401, 0.0152, 0.0016, 0, 1, 0, 1, 0, 0, 0, 0, -1),
            ["[Knife]:Green Dagger"] = CFrame.new(0.0952, -0.0406, -0.0215, 0, 1, 0, 1, 0, 0, 0, 0, -1),
            ["[Knife]:Green Marker"] = CFrame.new(0.0357, 0.0153, 0.0236, 0, 1, 0, 0, 0, 1, 1, 0, 0),
            ["[Knife]:Grumpy"] = CFrame.new(-0.0426, -0.0865, 0.0101, 0.0028, 1, 0, 1, -0.0028, 0, 0, 0, -1),
            ["[Knife]:Halloween 26"] = CFrame.new(-1.5899, 0.0651, -0.113, -0.966, -0.217, 0.1406, -0.2205, 0.9753, -0.0099, -0.1349, -0.0405, -0.99),
            ["[Knife]:Halloween23"] = CFrame.new(0.2935, -0.2039, 0.0589, 0, 1, 0, 1, 0, 0, 0, 0, -1),
            ["[Knife]:Heartbreak"] = CFrame.new(0, 0, 0, 0, 1, 0, -1, 0, 0, 0, 0, -1),
            ["[Knife]:Heaven"] = CFrame.new(0.1476, 0.287, -0.0031, 0, 0.7986, 0.6018, 0, -0.6018, 0.7986, 1, 0, 0),
            ["[Knife]:Hoodmas"] = CFrame.new(0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1),
            ["[Knife]:Ice Sword"] = CFrame.new(0.2487, 0.0045, -0.0039, 0, 1, 0, 0, 0, -1, -1, 0, 0),
            ["[Knife]:Iced Out"] = CFrame.new(-1.5891, 0.185, -0.0039, -1, 0, 0, 0, 1, 0, 0, 0, -1),
            ["[Knife]:Jade"] = CFrame.new(0, 0, 0, 0, 1, 0, -1, 0, 0, 0, 0, -1),
            ["[Knife]:Jellyfish"] = CFrame.new(0, 0, 0, 0, 1, 0, -1, 0, 0, 0, 0, -1),
            ["[Knife]:Katar"] = CFrame.new(-0.5558, -0.5334, 0.0669, 0, 1, 0, 0, 0, 1, 1, 0, 0),
            ["[Knife]:Kawaii"] = CFrame.new(-0.2851, 0.0385, -0.0219, 0, -1, 0, 0, 0, -1, 1, 0, 0),
            ["[Knife]:Kingpin"] = CFrame.new(-0.6, 0.0145, 0.0096, 0, 1, 0, 0, 0, -1, -1, 0, 0),
            ["[Knife]:Kitchen"] = CFrame.new(0.0464, -0.2084, -0.0175, 0, 0, -1, 0, 1, 0, 1, 0, 0),
            ["[Knife]:Kunai"] = CFrame.new(0.0728, 0.0431, 0.0374, 0, -1, 0, -1, 0, 0, 0, 0, -1),
            ["[Knife]:Love"] = CFrame.new(-0.3523, 0.0615, -0.0601, 0, 1, 0, -1, 0, 0, 0, 0, 1),
            ["[Knife]:Love Kukri"] = CFrame.new(0.65, 0.4193, -0.0284, 0, 1, 0, 0, 0, -1, -1, 0, 0),
            ["[Knife]:Lovely"] = CFrame.new(-0.8, 0, 0, -1, 0, 0, 0, -0.9848, -0.1736, 0, -0.1736, 0.9848),
            ["[Knife]:Metal"] = CFrame.new(0.2734, 0.006, 0.0099, 0, 1, 0, -1, 0, 0, 0, 0, 1),
            ["[Knife]:Military"] = CFrame.new(0.0253, 0.1061, 0.0005, 0, 0, -1, 0, 1, 0, 1, 0, 0),
            ["[Knife]:Mochi"] = CFrame.new(-0.0296, 0.5273, -0.0353, 0, -0.0001, -1, 1, 0, 0, 0, -1, 0.0001),
            ["[Knife]:Moon"] = CFrame.new(0, 0, 0, 0, 1, 0, -1, 0, 0, 0, 0, -1),
            ["[Knife]:Music"] = CFrame.new(0, 0, 0, 0, 1, 0, -1, 0, 0, 0, 0, -1),
            ["[Knife]:Mystical"] = CFrame.new(0.1462, 0.0104, -0.0166, 0, 1, 0, 1, 0, 0, 0, 0, -1),
            ["[Knife]:Nightmare"] = CFrame.new(-0.0173, 0.0165, -0.0453, 0, 0, -1, 0, 1, 0, 1, 0, 0),
            ["[Knife]:Orange Marker"] = CFrame.new(0.0357, 0.0153, 0.0236, 0, 1, 0, 0, 0, 1, 1, 0, 0),
            ["[Knife]:Paper"] = CFrame.new(0, 0, 0, 0, 1, 0, -1, 0, 0, 0, 0, -1),
            ["[Knife]:Penguin Ice Cream"] = CFrame.new(-0.0782, 0.0323, -0.1721, 0, 1, 0, 0, 0, 1, 1, 0, 0),
            ["[Knife]:Petal"] = CFrame.new(-0.6, 0.0272, -0.1611, 0, 1, 0, -1, 0, 0, 0, 0, 1),
            ["[Knife]:Pink"] = CFrame.new(-0.2009, -0.0211, -0.0067, 0, 1, 0, -1, 0, 0, 0, 0, 1),
            ["[Knife]:Pink Marker"] = CFrame.new(0.0357, 0.0153, 0.0236, 0, 1, 0, 0, 0, 1, 1, 0, 0),
            ["[Knife]:Popsicle"] = CFrame.new(-0.0296, 0.5273, -0.0353, 0, -0.0001, -1, 1, 0, 0, 0, -1, 0.0001),
            ["[Knife]:Portal"] = CFrame.new(-0.1021, 0.1506, -0.0065, 0, 1, 0, 1, 0, 0, 0, 0, -1),
            ["[Knife]:PumpkinCat"] = CFrame.new(0, 0, 0, 0, 1, 0, -1, 0, 0, 0, 0, -1),
            ["[Knife]:Purple Dagger"] = CFrame.new(0.6804, -0.0405, -0.0369, 0, 1, 0, 1, 0, 0, 0, 0, -1),
            ["[Knife]:Purple Marker"] = CFrame.new(0.0357, 0.0153, 0.0236, 0, 1, 0, 0, 0, 1, 1, 0, 0),
            ["[Knife]:RGB Bubu"] = CFrame.new(0.006, 0.5219, 0.0138, 0, 0, -1, 1, 0, 0, 0, -1, 0),
            ["[Knife]:RGB Butterfly"] = CFrame.new(0.1299, 0.0244, -0.0149, 1, 0, 0, 0, -1, 0, 0, 0, -1),
            ["[Knife]:RGB Dual Bayonets"] = CFrame.new(-0.5204, 0.0484, -0.0011, 0, 1, 0, 1, 0, 0, 0, 0, -1),
            ["[Knife]:RGB Karambit"] = CFrame.new(0.1476, 0.287, -0.0031, 0, 0.7986, 0.6018, 0, -0.6018, 0.7986, 1, 0, 0),
            ["[Knife]:Ranked Bayonet"] = CFrame.new(0.248, -0.0401, -0.0659, 0, 1, 0, 1, 0, 0, 0, 0, -1),
            ["[Knife]:Raygun"] = CFrame.new(-0.4069, 0.0662, 0.0102, 1, 0, 0, 0, -1, 0, 0, 0, -1),
            ["[Knife]:Red Dagger"] = CFrame.new(0.1051, -0.0556, -0.015, 0, 1, 0, -1, 0, 0, 0, 0, 1),
            ["[Knife]:Red Marker"] = CFrame.new(0.0357, 0.0153, 0.0236, 0, 1, 0, 0, 0, 1, 1, 0, 0),
            ["[Knife]:Red Tiger"] = CFrame.new(0.1765, 0.0277, 0.0266, 0, 1, 0, -1, 0, 0, 0, 0, 1),
            ["[Knife]:Reporter Hammer"] = CFrame.new(-0.0201, -0.0473, -0.0001, 0, 1, -0.0028, 0, -0.0028, -1, -1, 0, 0),
            ["[Knife]:Reptile"] = CFrame.new(0.1179, 0.2743, -0.0466, 1, 0, 0, 0, 1, 0, 0, 0, 1),
            ["[Knife]:Ribbon"] = CFrame.new(-0.0296, 0.5273, -0.0353, 0, -0.0001, -1, 1, 0, 0, 0, -1, 0.0001),
            ["[Knife]:RoseKarambit"] = CFrame.new(-0.07, -0.02, 0.1517, 0, 1, 0, 1, 0, 0, 0, 0, -1),
            ["[Knife]:Ruby Fan"] = CFrame.new(-0.5311, -0.0073, 0.0273, 0, 1, 0, -1, 0, 0, 0, 0, 1),
            ["[Knife]:Runic"] = CFrame.new(0, 0, 0, 0, 1, 0, -1, 0, 0, 0, 0, -1),
            ["[Knife]:Sakura"] = CFrame.new(-0.8, 0, 0, 0, 1, 0, -1, 0, 0, 0, 0, -1),
            ["[Knife]:Samurai"] = CFrame.new(-0.6, 0.055, 0.0923, 0, 1, 0, 1, 0, 0, 0, 0, -1),
            ["[Knife]:Scissor"] = CFrame.new(0.0673, 0.0749, -0.033, -1, 0, 0, 0, -1, 0, 0, 0, 1),
            ["[Knife]:Screw Driver"] = CFrame.new(0.1096, -0.0281, 0.0006, 0, 1, 0, 0, 0, -1, -1, 0, 0),
            ["[Knife]:Shader"] = CFrame.new(0.3386, 0.0002, 0.0258, -1, 0, 0, 0, -1, 0, 0, 0, 1),
            ["[Knife]:Shadow"] = CFrame.new(1.125, 0, 0.0004, 0, 1, 0, 1, 0, 0, 0, 0, -1),
            ["[Knife]:Shark"] = CFrame.new(0.1605, 0.0067, 0.0064, 0, 1, 0, 0, 0, 1, 1, 0, 0),
            ["[Knife]:Short Cake"] = CFrame.new(-0.0201, -0.0473, -0.0001, 0, 1, -0.0028, 0, -0.0028, -1, -1, 0, 0),
            ["[Knife]:Shrimp"] = CFrame.new(-0.1428, -0.02, -0.0358, 0, 1, 0, 0, 0, -1, -1, 0, 0),
            ["[Knife]:Skull"] = CFrame.new(-0.6, -0.0305, -0.0528, 0, 1, 0, -1, 0, 0, 0, 0, 1),
            ["[Knife]:Solar"] = CFrame.new(0, 0, 0, 0, 1, 0, -1, 0, 0, 0, 0, -1),
            ["[Knife]:Soul"] = CFrame.new(0.1299, 0.0244, -0.0149, 1, 0, 0, 0, -1, 0, 0, 0, -1),
            ["[Knife]:SoulII"] = CFrame.new(-0.07, -0.02, 0.1517, 0, 1, 0, 1, 0, 0, 0, 0, -1),
            ["[Knife]:Spatula"] = CFrame.new(0.3012, 0.0112, -0.0121, 0, 1, 0, 0, 0, -1, -1, 0, 0),
            ["[Knife]:SpiderLily"] = CFrame.new(-0.6, 0.0145, 0.0096, 0, 1, 0, 0, 0, -1, -1, 0, 0),
            ["[Knife]:Spooky"] = CFrame.new(-0.1074, -0.0247, -0.0215, 0, 1, 0, 1, 0, 0, 0, 0, -1),
            ["[Knife]:Stars"] = CFrame.new(0.9835, 0.0367, -0.0015, 0, 1, 0, -1, 0, 0, 0, 0, 1),
            ["[Knife]:Sushi"] = CFrame.new(0, 0, 0, 0, 1, 0, -1, 0, 0, 0, 0, -1),
            ["[Knife]:Undead"] = CFrame.new(-0.0731, 0.0291, 0.0042, -1, 0, 0, 0, -1, 0, 0, 0, 1),
            ["[Knife]:Unicorn"] = CFrame.new(-0.07, -0.02, 0.1517, 0, 1, 0, 1, 0, 0, 0, 0, -1),
            ["[Knife]:VIP"] = CFrame.new(-0.1428, -0.02, -0.0358, 0, 1, 0, 0, 0, -1, -1, 0, 0),
            ["[Knife]:Vampire"] = CFrame.new(-0.09, 0.06, 0, 0, 1, 0, -1, 0, 0, 0, 0, -1),
            ["[Knife]:Void"] = CFrame.new(0.0116, 0.0247, 0.0023, 1, 0, 0, 0, 1, 0, 0, 0, 1),
            ["[Knife]:Watermelon"] = CFrame.new(0.1605, 0.0067, 0.0064, 0, 1, 0, 0, 0, 1, 1, 0, 0),
            ["[Knife]:White Tanto"] = CFrame.new(0.3955, -0.0088, -0.0174, 0, 1, 0, 1, 0, 0, 0, 0, -1),
            ["[Knife]:Wild West"] = CFrame.new(0.3838, 0.0115, -0.0011, 0, -1, 0, 1, 0, 0, 0, 0, 1),
            ["[Knife]:WinterKarambit"] = CFrame.new(0.3838, 0.0115, -0.0011, 0, -1, 0, 1, 0, 0, 0, 0, 1),
            ["[Knife]:Wire"] = CFrame.new(0.1149, 0.1385, -0.0219, 0, 1, 0, 0, 0, -1, -1, 0, 0),
            ["[Knife]:Wither"] = CFrame.new(0, 0, 0, 0, 1, 0, -1, 0, 0, 0, 0, -1),
            ["[Knife]:World"] = CFrame.new(0, 0, 0, 0, 1, 0, -1, 0, 0, 0, 0, -1),
            ["[Knife]:Wraith"] = CFrame.new(0, 0, 0, 0, 1, 0, -1, 0, 0, 0, 0, -1),
            ["[Knife]:XMAS"] = CFrame.new(-1.2728, -0.1281, -0.0394, 0, 0.7193, 0.6947, 0, 0.6947, -0.7193, -1, 0, 0),
            ["[Knife]:XMAS24"] = CFrame.new(0.248, -1, -0.0659, 0, 1, 0, 1, 0, 0, 0, 0, -1),
            ["[Knife]:Xmas25"] = CFrame.new(0, 0, 0, 0, 1, 0, -1, 0, 0, 0, 0, -1),
            }
            function t13.value12(p19, p20, p21)
                local key1 = p19.Name .. ":" .. p20
                local v205 = t13.value11[key1]
                if not v205 then
                    local k1 = key1:lower()
                    for k, v in pairs(t13.value11) do
                        if k:lower() == k1 then v205 = v break end
                    end
                end
                if v205 then t13._ovrKey = key1 return v205 end
                local v204 = p21
                if p21 then v204 = p21.CFrame if v204 then v204 = typeof(p21.CFrame) == "CFrame" end end
                if v204 then t13._ovrKey = nil return p21.CFrame end
                t13._ovrKey = nil
                return CFrame.new()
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
            -- v226: one-time crooked-hold diagnostics (MountCheck)
            local _mountDiagSeen = {}
            -- v273: one-time GeoMount print per skin+tool pair
            local _geoSeen = {}
            -- v237: one-time MountPos print per skin+tool pair - the full log
            -- still goes to shared.VavilonMountLog on every apply
            local _mpPrintSeen = {}
            -- v241: LEARNED GAME MOUNTS - the game's own SkinScript welds game
            -- skins into tools with the REAL mount offsets. A passive scan
            -- (2s loop over character + Backpack tools) records the skin root
            -- offset for every game-mounted skin, keyed tool|meshid:
            --   equipped tool  -> rel = Default.CFrame:ToObjectSpace(root.CFrame)
            --                     (ground truth, any weld target)
            --   Backpack tool  -> joint C0/C1 algebra, only when the joint
            --                     targets the Default part directly
            -- value13 then REPLAYS the learned offset instead of the identity
            -- guess. No manual dump: hold a weapon with a game skin once and
            -- the table fills itself (MountLearn lines in F9). Shared via
            -- getgenv() so it survives eject -> re-inject.
            local _learnedM = nil
            do
                -- v266: fresh table key - the pre-v266 table may hold
                -- poisoned entries (the learner used to record the script own
                -- clone mounts as game mounts); a new key abandons them while
                -- the table still survives eject and re-inject
                local _lg = type(getgenv) == "function" and getgenv().VAVILON_LEARNED_MOUNT_V2 or nil
                if type(_lg) ~= "table" then
                    _lg = {}
                    if type(getgenv) == "function" then getgenv().VAVILON_LEARNED_MOUNT_V2 = _lg end
                end
                _learnedM = _lg
            end
            local _learnSeenM = {}
            local function _meshIdOfM(_pM2)
                if not _pM2 then return nil end
                local _okI, _idI = pcall(function()
                    if _pM2:IsA("MeshPart") and _pM2.MeshId ~= "" then return _pM2.MeshId end
                    local _smI = _pM2:FindFirstChildOfClass("SpecialMesh")
                    if _smI and _smI.MeshId ~= "" then return _smI.MeshId end
                    return nil
                end)
                if _okI then return _idI end
                return nil
            end
            local function _learnToolM(_tlM, _eqM)
                local _hM = _tlM:FindFirstChild("Handle")
                if not _hM or not _hM:IsA("BasePart") then return end
                local _defM = _tlM:FindFirstChild("Default")
                if not (_defM and _defM:IsA("BasePart")) then
                    _defM = _hM:FindFirstChildOfClass("MeshPart")
                    if not _defM then
                        local _dd = _tlM:GetDescendants()
                        for _di = 1, #_dd do
                            if _dd[_di]:IsA("MeshPart") then _defM = _dd[_di] break end
                        end
                    end
                end
                if not _defM then return end
                local _tlN2 = _tlM.Name
                for _, _jM in ipairs(_tlM:GetDescendants()) do
                    if _jM:IsA("JointInstance") then
                        local _rootM = nil
                        if _jM.Part0 == _hM and _jM.Part1 and _jM.Part1 ~= _hM and _jM.Part1:IsDescendantOf(_tlM) then _rootM = _jM.Part1 end
                        if not _rootM and _jM.Part1 == _hM and _jM.Part0 and _jM.Part0 ~= _hM and _jM.Part0:IsDescendantOf(_tlM) then _rootM = _jM.Part0 end
                        if not _rootM and _jM.Part0 == _defM and _jM.Part1 and _jM.Part1 ~= _defM and _jM.Part1:IsDescendantOf(_tlM) then _rootM = _jM.Part1 end
                        if not _rootM and _jM.Part1 == _defM and _jM.Part0 and _jM.Part0 ~= _defM and _jM.Part0:IsDescendantOf(_tlM) then _rootM = _jM.Part0 end
                        if _rootM and _rootM.Name ~= "\000" then
                            -- v266: never learn from the script own clones -
                            -- every part of a skin clone made by value13 wears
                            -- the VavilonClone marker, a real game mount never
                            -- does; recording our own apply back as a game
                            -- mount locked the crooked offsets in
                            local _echoM = false
                            pcall(function()
                                local _anc21 = _rootM
                                while _anc21 and _anc21 ~= _tlM do
                                    if _anc21:GetAttribute("VavilonClone") then _echoM = true break end
                                    _anc21 = _anc21.Parent
                                end
                            end)
                            if not _echoM then
                            local _midM = _meshIdOfM(_rootM) or _rootM.Name
                            local _keyM = _tlN2 .. "|" .. tostring(_midM)
                            if not _learnedM[_keyM] then
                                local _relM = nil
                                pcall(function()
                                    if _eqM then
                                        _relM = _defM.CFrame:ToObjectSpace(_rootM.CFrame)
                                    elseif _jM.Part0 == _defM then
                                        _relM = _jM.C0 * _jM.C1:Inverse()
                                    elseif _jM.Part1 == _defM then
                                        _relM = _jM.C1 * _jM.C0:Inverse()
                                    end
                                end)
                                if _relM then
                                    _learnedM[_keyM] = _relM
                                    if not _learnSeenM[_keyM] then
                                        _learnSeenM[_keyM] = true
                                        pcall(function()
                                            print("[Vavilon] MountLearn: game mount for [" .. _tlN2 .. "] mesh " .. tostring(_midM) .. " rel=" .. tostring(_relM))
                                        end)
                                    end
                                end
                            end
                            end
                        end
                    end
                end
            end
            task.spawn(function()
                while not state._killed do
                    pcall(function()
                        -- v242: learn from EVERY player in the server, not only
                        -- LocalPlayer - a skin the user does not own gets
                        -- learned when another player holds it (their equipped
                        -- tool replicates with the real game welds)
                        local _plS = Players:GetPlayers()
                        for _psi = 1, #_plS do
                            local _chM2 = _plS[_psi].Character
                            if _chM2 then
                                for _, _tlM in ipairs(_chM2:GetChildren()) do
                                    if _tlM:IsA("Tool") then _learnToolM(_tlM, true) end
                                end
                            end
                        end
                        local _bpM2 = LocalPlayer:FindFirstChild("Backpack")
                        if _bpM2 then
                            for _, _tlM in ipairs(_bpM2:GetChildren()) do
                                if _tlM:IsA("Tool") then _learnToolM(_tlM, false) end
                            end
                        end
                    end)
                    task.wait(2)
                end
            end)
            function t13.value13(p25, p26, p27, p28)
                local clone = p26:Clone()
                -- v266: mark every part of a script-made skin clone - the
                -- MountLearn learner refuses to record mounts whose root
                -- wears this marker, so our own apply can never be learned
                -- back as a game mount (that echo locked crooked offsets in)
                pcall(function()
                    clone:SetAttribute("VavilonClone", true)
                    local _cd21 = clone:GetDescendants()
                    for _ci21 = 1, #_cd21 do
                        if _cd21[_ci21]:IsA("BasePart") then _cd21[_ci21]:SetAttribute("VavilonClone", true) end
                    end
                end)
                -- v219: never let scripts inside skin meshes run (freeze guard)
                do
                    local _sd = clone:GetDescendants()
                    for _si = 1, #_sd do
                        if _sd[_si]:IsA("Script") or _sd[_si]:IsA("LocalScript") then _sd[_si].Disabled = true end
                    end
                end
                -- v237: clone hygiene - cloned rigs often carry ParticleEmitters,
                -- Trails, Beams and lights; dozens of such clones welded into
                -- the character on every skin change is a client-freeze
                -- trigger. Effects off in the clone, every part Massless so
                -- the humanoid never carries the rig weight. (Sounds are kept:
                -- the shoot-sound fallback reads them.)
                do
                    local _hy = clone:GetDescendants()
                    for _hi = 1, #_hy do
                        local _hc = _hy[_hi]
                        if _hc:IsA("ParticleEmitter") or _hc:IsA("Trail") or _hc:IsA("Beam") or _hc:IsA("Fire") or _hc:IsA("Smoke") or _hc:IsA("Sparkles") or _hc:IsA("PointLight") or _hc:IsA("SurfaceLight") or _hc:IsA("SpotLight") then
                            pcall(function() _hc.Enabled = false end)
                        end
                        if _hc:IsA("BasePart") then
                            pcall(function() _hc.Massless = true end)
                        end
                    end
                end
                -- v236: folder entries can be whole Models (a rig with its
                -- own parts + welds). The game mounts such rigs by putting
                -- the rig root exactly on the tool part with an identity
                -- weld - the rig's internal welds then carry the geometry.
                -- Replicate that: clone the whole model, keep its internal
                -- welds, weld its root part to the tool part.
                if clone:IsA("Model") then
                    -- v242: topological rig root - the true mount root is the
                    -- part that NO internal weld points into (never a Part1).
                    -- The PrimaryPart / first-BasePart guesses were wrong for
                    -- many authored rigs and offset the whole mesh -> crooked
                    -- holds even with an identity weld.
                    local _ancM = nil
                    do
                        local _partsM = {}
                        local _isRootM = {}
                        local _md0 = clone:GetDescendants()
                        for _mi0 = 1, #_md0 do
                            local _d0 = _md0[_mi0]
                            if _d0:IsA("BasePart") then
                                _partsM[#_partsM + 1] = _d0
                                _isRootM[_d0] = true
                            end
                        end
                        for _mi1 = 1, #_md0 do
                            local _d1 = _md0[_mi1]
                            if _d1:IsA("JointInstance") then
                                local _p1M = _d1.Part1
                                if _p1M and _isRootM[_p1M] then _isRootM[_p1M] = false end
                            end
                        end
                        for _pi0 = 1, #_partsM do
                            if _isRootM[_partsM[_pi0]] then _ancM = _partsM[_pi0] break end
                        end
                        if not _ancM then _ancM = clone.PrimaryPart end
                        if not _ancM then
                            for _mi2 = 1, #_md0 do
                                if _md0[_mi2]:IsA("BasePart") then _ancM = _md0[_mi2] break end
                            end
                        end
                    end
                    if not _ancM then return nil end
                    -- v237: part cap - a giant rig welded into the character
                    -- can lock the client; skip it and say so once
                    local _capN = 0
                    do
                        local _cd = clone:GetDescendants()
                        for _ci = 1, #_cd do
                            if _cd[_ci]:IsA("BasePart") then _capN = _capN + 1 end
                        end
                    end
                    if _capN > 100 then
                        pcall(function()
                            print("[Vavilon] Apply skipped: skin rig has " .. _capN .. " parts (over the v237 100-part freeze cap)")
                        end)
                        return nil
                    end
                    local _md = clone:GetDescendants()
                    for _mi = 1, #_md do
                        local _mp = _md[_mi]
                        if _mp:IsA("BasePart") then
                            _mp.Anchored = false
                            _mp.CanCollide = false
                            if _mp ~= _ancM and not _mp:FindFirstChildWhichIsA("JointInstance") then
                                local _wM = Instance.new("Weld")
                                _wM.Part0 = _mp
                                _wM.Part1 = _ancM
                                _wM.C0 = _ancM.CFrame:ToObjectSpace(_mp.CFrame)
                                _wM.Name = "\000"
                                _wM.Parent = _mp
                            end
                        end
                    end
                    clone.Name = "\000"
                    clone:PivotTo(p25.CFrame * p27)
                    local _offM = clone:GetPivot():ToObjectSpace(_ancM.CFrame)
                    local _wld = Instance.new("Weld")
                    _wld.Part0 = _ancM
                    _wld.Part1 = p25
                    do
                        -- v241: learned game mount replay (whole-rig branch) -
                        -- the game own offset for this exact mesh replaces the
                        -- computed identity-style frame
                        local _midA = _meshIdOfM(_ancM) or _ancM.Name
                        local _tlN = (p25.Parent and p25.Parent.Name) or "?"
                        local _lm = (not p28) and _learnedM[_tlN .. "|" .. tostring(_midA)] or nil
                        if _lm then
                            _wld.C0 = _lm
                            local _lmKey = "U|" .. _tlN .. "|" .. tostring(_midA)
                            if not _learnSeenM[_lmKey] then
                                _learnSeenM[_lmKey] = true
                                pcall(function()
                                    print("[Vavilon] MountLearn: applied game mount on [" .. _tlN .. "] mesh " .. tostring(_midA) .. " c0=" .. tostring(_lm))
                                end)
                            end
                        else
                            _wld.C0 = _offM:Inverse() * p27:Inverse()
                        end
                    end
                    _wld.Name = "\000"
                    _wld.Parent = _ancM
                    p25.Transparency = 1
                    clone.Parent = p25
                    pcall(function()
                        print("[Vavilon] Apply '" .. tostring(p25:GetAttribute("SkinName") or "?") .. "' on '" .. tostring((p25.Parent and p25.Parent.Name) or "?") .. "' whole-rig mount (v236 game-style, anchor=" .. tostring(_ancM.Name) .. ")")
                    end)
                    return clone
                end
                clone.Anchored = false
                clone.CanCollide = false
                clone.Name = "\000"
                clone.CFrame = p25.CFrame * p27
                local finalC0 = p27:Inverse()
                -- v234: BAKED GAME MOUNT OFFSETS - the v233 MOUNT SCAN dump with
                -- real numbers proved the game places the skin root EXACTLY at
                -- the tool Default part CFrame with identity rotation (both
                -- [Revolver]:Ninja and [Double-Barrel SG]:Wraith show the skin
                -- root rel vs Default = identity). Our old bbox centering
                -- shifted skins away from the true game position -> crooked
                -- holds. Skins WITHOUT a tuned mount frame (p27 == identity)
                -- now mount game-style (identity weld at the Default part);
                -- skins with an explicit t13.value11 / FLAT_KNIFE frame or a
                -- module-entry CFrame keep their tuned mount.
                local _gameM = p27 == CFrame.new()
                if _gameM then
                    finalC0 = CFrame.new()
                    clone.CFrame = p25.CFrame
                end
                -- v273: GEOMETRY AUTO-MOUNT for long gun skins. Skins whose
                -- catalog CFrame is missing or wrong held 90/180 deg off
                -- (the pink candy DB pointed backwards at the hand, the
                -- christmas DB pointed straight up beside the hand). The
                -- mesh geometry itself says how the skin must be held:
                -- the clone bbox long axis maps onto the weapon barrel axis
                -- (Muzzle/Aim part when present, else the Default part's own
                -- long axis), and the mesh authored up maps onto the weapon
                -- up (grip side read from the Handle part). Long skins then
                -- get their own size-based centering from the bbox step
                -- below. Baked changer frames (p28) and learned real game
                -- mounts always win over this fallback; knives keep their
                -- tuned mount tables.
                local _geoR = nil
                do
                    local _tlG = p25.Parent
                    local _tlNn = _tlG and _tlG.Name or ""
                    if (not p28) and clone:IsA("BasePart") and _tlNn:lower():find("knife") == nil then
                        pcall(function()
                            local _fwd = nil
                            local _muz = _tlG and (_tlG:FindFirstChild("Muzzle") or _tlG:FindFirstChild("Aim"))
                            if _muz and _muz:IsA("BasePart") then
                                local _rel = p25.CFrame:ToObjectSpace(_muz.CFrame).Position
                                if _rel.Magnitude > 0.05 then _fwd = Vector3.new(_rel.X, _rel.Y, _rel.Z).Unit end
                            end
                            if not _fwd then
                                local _s = p25.Size
                                if _s.X >= _s.Y and _s.X >= _s.Z and _s.X > 0.05 then
                                    _fwd = Vector3.new(1, 0, 0)
                                elseif _s.Y >= _s.X and _s.Y >= _s.Z and _s.Y > 0.05 then
                                    _fwd = Vector3.new(0, 1, 0)
                                elseif _s.Z > 0.05 then
                                    _fwd = Vector3.new(0, 0, 1)
                                end
                            end
                            if _fwd then
                                local _up = nil
                                local _hnd = _tlG and _tlG:FindFirstChild("Handle")
                                if _hnd and _hnd:IsA("BasePart") then
                                    local _rel = p25.CFrame:ToObjectSpace(_hnd.CFrame).Position
                                    if _rel.Magnitude > 0.05 then
                                        local _dG = Vector3.new(_rel.X, _rel.Y, _rel.Z).Unit
                                        _up = -(_dG - _fwd * _dG:Dot(_fwd))
                                        if _up.Magnitude > 0.05 then _up = _up.Unit else _up = nil end
                                    end
                                end
                                if not _up then
                                    local _c1 = Vector3.new(0, 1, 0)
                                    if math.abs(_c1:Dot(_fwd)) > 0.9 then _c1 = Vector3.new(0, 0, 1) end
                                    _up = (_c1 - _fwd * _c1:Dot(_fwd)).Unit
                                end
                                local _cs = clone.Size
                                local _a1v, _a1n
                                if _cs.X >= _cs.Y and _cs.X >= _cs.Z then
                                    _a1v, _a1n = Vector3.new(1, 0, 0), "X"
                                elseif _cs.Y >= _cs.X and _cs.Y >= _cs.Z then
                                    _a1v, _a1n = Vector3.new(0, 1, 0), "Y"
                                else
                                    _a1v, _a1n = Vector3.new(0, 0, 1), "Z"
                                end
                                local _a2 = Vector3.new(0, 1, 0)
                                if _a1n == "Y" then _a2 = Vector3.new(0, 0, 1) end
                                _a2 = _a2 - _a1v * _a2:Dot(_a1v)
                                if _a2.Magnitude <= 0.05 then
                                    _a2 = Vector3.new(1, 0, 0)
                                    if _a1n == "X" then _a2 = Vector3.new(0, 0, 1) end
                                    _a2 = _a2 - _a1v * _a2:Dot(_a1v)
                                end
                                if _a2.Magnitude > 0.05 then
                                    _a2 = _a2.Unit
                                    local _n = CFrame.fromMatrix(Vector3.new(), _a1v, _a2, _a1v:Cross(_a2))
                                    local _m = CFrame.fromMatrix(Vector3.new(), _fwd, _up, _fwd:Cross(_up))
                                    _geoR = _m * _n:Inverse()
                                end
                            end
                        end)
                    end
                end
                if _geoR then
                    clone.CFrame = p25.CFrame * _geoR
                    _gameM = false
                    pcall(function()
                        local _skG = p25:GetAttribute("SkinName") or p26.Name or "?"
                        local _tlG2 = (p25.Parent and p25.Parent.Name) or "?"
                        local _gKey = _tlG2 .. "|" .. _skG
                        if not _geoSeen[_gKey] then
                            _geoSeen[_gKey] = true
                            print("[Vavilon] GeoMount: '" .. _skG .. "' on '" .. _tlG2 .. "' auto-oriented by mesh bbox (long axis -> barrel, mesh up -> grip side)")
                        end
                    end)
                end
                if (not _gameM and not p28) or _geoR then
                pcall(function()
                    local ext = clone.ExtentsCFrame
                    local hExt = p25.ExtentsCFrame
                    if ext and hExt then
                        local off = clone.CFrame:ToObjectSpace(ext)
                        local rot = clone.CFrame - clone.CFrame.Position
                        local desired = CFrame.new(hExt.Position) * rot * off:Inverse()
                        finalC0 = desired:Inverse() * p25.CFrame
                        clone.CFrame = desired
                    end
                end)
                end
                -- v241: learned game mount replay (plain-part branch) - the
                -- game own offset for this exact mesh replaces the identity
                -- guess; the MountPos report below then prints the REAL c0
                do
                    local _midA = _meshIdOfM(clone)
                    if not _midA and clone:IsA("BasePart") then _midA = clone.Name end
                    local _tlN = (p25.Parent and p25.Parent.Name) or "?"
                    local _lm = (not p28) and _midA and _learnedM[_tlN .. "|" .. tostring(_midA)] or nil
                    if _lm then
                        finalC0 = _lm
                        clone.CFrame = p25.CFrame * _lm
                        local _lmKey = "U|" .. _tlN .. "|" .. tostring(_midA)
                        if not _learnSeenM[_lmKey] then
                            _learnSeenM[_lmKey] = true
                            pcall(function()
                                print("[Vavilon] MountLearn: applied game mount on [" .. _tlN .. "] mesh " .. tostring(_midA) .. " c0=" .. tostring(_lm))
                            end)
                        end
                    end
                end
                -- v226: crooked-hold detector - measure how far the skin mesh's
                -- authored orientation deviates from the weapon's own rotation
                -- (ExtentsCFrame centering fixes position, never rotation)
                do
                    -- v240: the angle math is fully isolated from the rel=/c0=
                    -- report. This executor rejects rel.m00 ("m00 is not a
                    -- valid member of CFrame") and the failed pcall used to
                    -- skip the WHOLE MountPos line. Now the angle comes from a
                    -- method-only chain (ToAxisAngle -> LookVector dot - both
                    -- in their own pcall), rel is computed separately, and a
                    -- failed angle only drops the ROT~ suffix.
                    local _angDeg, _angErr = nil, nil
                    do
                        local _okA, _aV = _pcall(function()
                            local r1 = p25.CFrame - p25.CFrame.Position
                            local r2 = clone.CFrame - clone.CFrame.Position
                            local rel = r1:Inverse() * r2
                            local _okT, _ax, _ay, _az, _an = _pcall(function()
                                return rel:ToAxisAngle()
                            end)
                            if _okT and type(_an) == "number" then
                                local _d = math.deg(_an)
                                if _d > 180 then _d = 360 - _d end
                                if _d < 0 then _d = -_d end
                                return _d
                            end
                            local _okL, _ld = _pcall(function()
                                local _dot = rel.LookVector:Dot(Vector3.new(0, 0, -1))
                                if _dot ~= _dot then return 0 end
                                local _c = _dot
                                if _c > 1 then _c = 1 end
                                if _c < -1 then _c = -1 end
                                return math.deg(math.acos(_c))
                            end)
                            if _okL and type(_ld) == "number" then return _ld end
                            error("no angle access on this executor (m-components, ToAxisAngle and LookVector all failed)")
                        end)
                        if _okA and type(_aV) == "number" then _angDeg = _aV else _angErr = tostring(_aV) end
                    end
                    local _relFull = nil
                    _pcall(function() _relFull = p25.CFrame:ToObjectSpace(clone.CFrame) end)
                    -- v240: SkinName attribute can be unreadable on the same
                    -- executors (GetAttribute silently nil) - fall back to the
                    -- cloned folder entry name (e.g. DB/Tact), never "?"
                    local _skA = p25:GetAttribute("SkinName") or p26.Name or "?"
                    local _toolA = (p25.Parent and p25.Parent.Name) or "?"
                    -- v228: MountPos - print the FULL mount transform (same
                    -- rel= format as MOUNTPART in the SKIN DUMP) so our applied
                    -- position can be compared line-by-line with real skins
                    -- v238: the report never printed in ANY user log even after
                    -- the clamp fix - so the failure is somewhere else. Every
                    -- step now reports its own failure ONCE, no typeof()
                    -- dependency (it may be broken/missing in the executor)
                    if _angErr then
                        local _keyE = "E|" .. _toolA .. "|" .. _angErr
                        if not _mountDiagSeen[_keyE] then
                            _mountDiagSeen[_keyE] = true
                            print("[Vavilon] MountPos diag angle unavailable on '" .. _skA .. "' on '" .. _toolA .. "': " .. _angErr .. " (MountPos report still prints, only ROT~ is skipped)")
                        end
                    end
                    if _relFull ~= nil then
                        local _okR, _rErr = pcall(function()
                            -- v233: GetComponents silently fails in some executors -
                            -- tostring prints the same 12 numbers and never errors
                            local _fmS = "CFrame.new(" .. tostring(_relFull) .. ")"
                            -- v232: also report the final weld C0 we set, so our
                            -- apply can be compared c0-vs-c0 with the game's own mounts
                            local _fcS = "CFrame.new(" .. tostring(finalC0) .. ")"
                            local _mpLine = "[MountPos] '" .. _skA .. "' on '" .. _toolA .. "' rel=" .. _fmS .. " c0=" .. _fcS .. ((type(_angDeg) == "number" and _angDeg > 15) and (" ROT~" .. string.format("%.0f", _angDeg) .. "deg") or "")
                            -- v237: print ONE line per skin+tool pair - printing on
                            -- EVERY apply during Random-Skin spam multiplies the
                            -- print storm that can lock the client completely;
                            -- every line is still buffered below
                            local _mpKey = _toolA .. "|" .. _skA
                            if not _mpPrintSeen[_mpKey] then
                                _mpPrintSeen[_mpKey] = true
                                print("[Vavilon] " .. _mpLine)
                            end
                            -- v231: buffer for the dump delivery (print may be
                            -- swallowed by the executor)
                            shared.VavilonMountLog = shared.VavilonMountLog or {}
                            local _mlog = shared.VavilonMountLog
                            table.insert(_mlog, _mpLine)
                            if #_mlog > 300 then table.remove(_mlog, 1) end
                        end)
                        if not _okR then
                            local _keyR = "R|" .. _toolA .. "|" .. tostring(_rErr)
                            if not _mountDiagSeen[_keyR] then
                                _mountDiagSeen[_keyR] = true
                                print("[Vavilon] MountPos report FAILED on '" .. _skA .. "' on '" .. _toolA .. "': " .. tostring(_rErr))
                            end
                        end
                    end
                    if type(_angDeg) == "number" and _angDeg > 15 then
                        local _keyA = _toolA .. "|" .. _skA
                        if not _mountDiagSeen[_keyA] then
                            _mountDiagSeen[_keyA] = true
                            if p28 then
                                print("[Vavilon] MountCheck: '" .. _skA .. "' on '" .. _toolA .. "' rotated " .. string.format("%.0f", _angDeg) .. " deg - exact baked changer frame applied, this rotation is part of the proven mount, not an error")
                            else
                                print("[Vavilon] MountCheck: '" .. _skA .. "' on '" .. _toolA .. "' mesh rotated " .. string.format("%.0f", _angDeg) .. " deg vs weapon - THIS skin holds crooked (report it)")
                            end
                        end
                    end
                end
                local Weld = Instance.new("Weld")
                Weld.Part0 = clone
                Weld.Part1 = p25
                Weld.C0 = finalC0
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
            -- v226: is a skin actually usable on a weapon? Skins whose folder
            -- children are plain Parts (SkinScript-driven) can never be cloned
            -- and only waste dropdown space - the lists now skip them.
            function t13.valueUsable(pskin, pweapon)
                if type(pskin) ~= "string" or pskin == "" then return false end
                -- baked texture skins paint the weapon directly - usable
                local _bsU = shared.VavilonBakedSkins
                if type(_bsU) == "table" and type(_bsU[pskin]) == "table" then
                    if not pweapon then return true end
                    if _bsU[pskin][pweapon] then return true end
                end
                -- special knives use the grip-only path (Handle painted)
                if v43(pskin) then return true end
                if not t13.value6 then return false end
                local _namesU = { pskin, (pskin:gsub(" ", "")), (pskin:gsub(" ", "_")), (pskin:gsub("-", " ")), (pskin:gsub("-", "")) }
                local _wl = nil
                if type(pweapon) == "string" then _wl = ((pweapon:lower()):gsub("%[", "")):gsub("%]", "") end
                local function _wMatch(_pn)
                    if not _wl then return true end
                    local _pl = _pn:lower()
                    if _wl == "knife" then return false end
                    if _wl == "revolver" then return _pl:find("rev") ~= nil end
                    if _wl == "double-barrel sg" then return _pl:find("db") ~= nil or _pl:find("double") ~= nil end
                    if _wl == "tacticalshotgun" then return _pl:find("tac") ~= nil end
                    if _wl == "shotgun" then return _pl:find("shotgun") ~= nil or _pl == "sg" or _pl:find("^sg") ~= nil end
                    if _wl == "deagle" then return _pl:find("deagle") ~= nil end
                    if _wl == "flintlock" then return _pl:find("flint") ~= nil end
                    if _wl == "smg" then return _pl:find("smg") ~= nil or _pl:find("uzi") ~= nil end
                    if _wl == "glock" then return _pl:find("glock") ~= nil end
                    if _wl == "silencer" then return (_pl:find("silencer") ~= nil and _pl:find("silencerar") == nil) or _pl == "sil" or _pl:find("supp") ~= nil end
                    if _wl == "silencerar" then return _pl:find("silencerar") ~= nil end
                    if _wl == "ar" then return _pl == "ar" end
                    if _wl == "ak47" then return _pl:find("ak") ~= nil end
                    if _wl == "drumgun" or _wl == "drum-shotgun" then return _pl:find("drum") ~= nil end
                    if _wl == "aug" then return _pl:find("aug") ~= nil end
                    if _wl == "rifle" then return _pl:find("rifle") ~= nil end
                    if _wl == "p90" then return _pl:find("p90") ~= nil end
                    if _wl == "lmg" then return _pl:find("lmg") ~= nil end
                    if _wl == "flamethrower" then return _pl:find("flame") ~= nil or _pl:find("ft") ~= nil end
                    if _wl == "rpg" then return _pl:find("rpg") ~= nil or _pl:find("launcher") ~= nil end
                    return true
                end
                local _knivesU = t13.value6:FindFirstChild("Knives")
                if _knivesU then
                    for _, _nm in ipairs(_namesU) do
                        local _kf = _knivesU:FindFirstChild(_nm)
                        if _kf and _kf:IsA("BasePart") then
                            if not _wl or _wl == "knife" then return true end
                        end
                    end
                end
                local _meshesU = t13.value6:FindFirstChild("Meshes")
                if _meshesU then
                    for _, _nm in ipairs(_namesU) do
                        local _mf = _meshesU:FindFirstChild(_nm)
                        if _mf then
                            if _mf:IsA("BasePart") then
                                if _wMatch(_mf.Name) then return true end
                            elseif _mf:IsA("Folder") or _mf:IsA("Model") then
                                for _, _dU in ipairs(_mf:GetDescendants()) do
                                    if _dU:IsA("BasePart") and _wMatch(_dU.Name) then return true end
                                end
                            end
                        end
                    end
                end
                return false
            end
            shared.VavilonSkinUsable = t13.valueUsable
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
            -- v218: one-time F9 diagnostics for knife skin application
            local _knifeDiagSeen = {}
            -- v222: one-time F9 diagnostics for gun skin application
            -- (TacticalShotgun bug: only 1 skin works on it - these lines
            -- show exactly which path every gun skin takes)
            local _gunDiagSeen = {}
            function t13.value17(p36, p37)
                if not p36 then return end
                -- v272: central engine off switch - VAVILON_CLONE_FALLBACK=false
                -- blocks every clone apply right here (click path, watcher and
                -- draw path all funnel through value17), one visible F9 line
                if type(getgenv) == "function" and getgenv().VAVILON_CLONE_FALLBACK == false then
                    if not t13._engOffSeen then
                        t13._engOffSeen = true
                        pcall(function() print("[Vavilon] skin engine OFF (VAVILON_CLONE_FALLBACK=false) - clone applies blocked centrally") end)
                    end
                    return
                end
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
                        -- v218: diagnose the grip-only path
                        if not _knifeDiagSeen[p37 .. "|nodefault"] then
                            _knifeDiagSeen[p37 .. "|nodefault"] = true
                            print("[Vavilon] KnifeSkin '" .. tostring(p37) .. "': tool '" .. tostring(p36.Name) .. "' has no Default MeshPart - grip-only path (Handle MeshPart: " .. tostring(Handle:IsA("MeshPart")) .. ")")
                        end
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
                        -- v218: no Default part - paint the Handle mesh directly
                        if v290 and type(v290.TextureID) == "string" and v290.TextureID:sub(1, 12) == "rbxassetid://" and Handle:IsA("MeshPart") then
                            value2[p36].OriginalTextureID = Handle.TextureID
                            value2[p36].OriginalTransparency = Handle.Transparency
                            value2[p36].Default = Handle
                            _pcall(function()
                                Handle.TextureID = v290.TextureID
                                Handle.Transparency = 0
                            end)
                            if not _knifeDiagSeen[p37 .. "|handletex"] then
                                _knifeDiagSeen[p37 .. "|handletex"] = true
                                print("[Vavilon] KnifeSkin '" .. tostring(p37) .. "': painted Handle directly (" .. v290.TextureID .. ")")
                            end
                        end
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
                    -- v218: knife meshes may also live in the shared Meshes folder
                    if not v315 and not v43(p37) and t13.value6 then
                        local _mkMeshes = t13.value6:FindFirstChild("Meshes")
                        if _mkMeshes then
                            local _mk2 = _mkMeshes:FindFirstChild(p37)
                            if not _mk2 then _mk2 = _mkMeshes:FindFirstChild((p37:gsub(" ", ""))) end
                            if not _mk2 then _mk2 = _mkMeshes:FindFirstChild((p37:gsub(" ", "_"))) end
                            if not _mk2 then _mk2 = _mkMeshes:FindFirstChild((p37:gsub("-", " "))) end
                            if not _mk2 then _mk2 = _mkMeshes:FindFirstChild((p37:gsub("-", ""))) end
                            if _mk2 then if _mk2:IsA("BasePart") then v315 = _mk2 else v315 = _mk2:GetChildren() end end
                        end
                    end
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
                        if p37_2 then if p37_2:IsA("BasePart") then v315 = p37_2 else v315 = p37_2:GetChildren() end end
                    end
                end
                -- v223: the applied clone (if any) - its folder may contain the
                -- skin's own shoot Sound, used below as a sound fallback
                local _appliedClone = nil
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
                                if v325 and not v323:IsA("BasePart") then
                                    -- v236: accept ANY BasePart (MeshPart, Part,
                                    -- UnionOperation) - Parts-only folders like
                                    -- Zombie2026 were rejected before; Models are
                                    -- dug into for their first BasePart
                                    v325 = false
                                    pcall(function()
                                        local _dm = v323:FindFirstChildWhichIsA("BasePart", true)
                                        if _dm then v323 = _dm v325 = true end
                                    end)
                                end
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
                            -- v224: [Shotgun] skins whose part is named "Shotgun"
                            if v326:find("shotgun") and v313 == "shotgun" then v316 = v323 g324 = true end
                            -- v225: XMAS 'Sg' / Halloween 'SG' parts for [Shotgun]
                            if (v326 == "sg" or v326:find("^sg")) and v313 == "shotgun" then v316 = v323 g324 = true end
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
                            -- v225: 'FT'/'ft'/'FTWater'/'FTPixel'/'ElectricFT' parts carry no "flame" substring
                            if (v326:find("flame") or v326:find("ft")) and v313 == "flamethrower" then v316 = v323 g324 = true end
                            if g324 then break end
                            -- v225: [Drum-Shotgun] skins reuse the 'Drum'/'ElectricDrum' parts
                            if v326:find("drum") and (v313 == "drumgun" or v313 == "drum-shotgun") then v316 = v323 g324 = true end
                            if g324 then break end
                            if v326:find("ak") and v313 == "ak47" then v316 = v323 g324 = true end
                            if g324 then break end
                            if v326:find("smg") and v313 == "smg" then v316 = v323 g324 = true end
                            if g324 then break end
                            if v326:find("lmg") and v313 == "lmg" then v316 = v323 g324 = true end
                            if g324 then break end
                            if v326:find("p90") and v313 == "p90" then v316 = v323 g324 = true end
                            if g324 then break end
                            -- v225: ETERNAL 'Flint'/'Flintlock' parts
                            if v326:find("flint") and v313 == "flintlock" then v316 = v323 g324 = true end
                            if g324 then break end
                            -- v225: 'Uzi' parts are the [SMG] model
                            if v326:find("uzi") and v313 == "smg" then v316 = v323 g324 = true end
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
                            -- v225: 'Launcher'/'launcher' part is the RPG launcher - remember it
                            -- as a soft candidate (real RPG part still wins when present)
                            if v326:find("launcher") and v313 == "rpg" and not g303 then g303 = v323 end
                        until v326:find("deagle") and v313 == "deagle"
                        if not g324 then v316 = v323 end
                        g324 = false
                        -- v225: skins that only ship the launcher mesh (Skull/Unicorn
                        -- part-only sets) still resolve on [RPG]
                        if not v316 and g303 then v316 = g303 end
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
                                if v337 and not v336:IsA("BasePart") then
                                    -- v236: any BasePart inside Models counts
                                    v337 = false
                                    pcall(function()
                                        local _dm2 = v336:FindFirstChildWhichIsA("BasePart", true)
                                        if _dm2 then v336 = _dm2 v337 = true end
                                    end)
                                end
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
                -- v217: a baked rbxassetid texture always wins over the game
                -- module clone - guaranteed visible recolor even when the
                -- game's SkinModules mesh is missing or fails to render
                if not v312 and type(v314) == "table" and type(v314.TextureID) == "string" and v314.TextureID:sub(1, 12) == "rbxassetid://" then
                    v316 = nil
                end
                if v312 and v316 and not _knifeDiagSeen[p37 .. "|clone"] then
                    _knifeDiagSeen[p37 .. "|clone"] = true
                    print("[Vavilon] KnifeSkin '" .. tostring(p37) .. "': mesh found ('" .. tostring(v316.Name) .. "') - applying via clone")
                end
                if v312 and not v316 and not _knifeDiagSeen[p37 .. "|nomesh"] then
                    _knifeDiagSeen[p37 .. "|nomesh"] = true
                    local _kf = (t13.value6 and t13.value6:FindFirstChild("Knives") ~= nil) or false
                    local _mf = (t13.value6 and t13.value6:FindFirstChild("Meshes") ~= nil) or false
                    print("[Vavilon] KnifeSkin '" .. tostring(p37) .. "': NO mesh (Knives folder: " .. tostring(_kf) .. ", Meshes folder: " .. tostring(_mf) .. ", module entry: " .. tostring(v314 ~= nil) .. ", module tex: " .. tostring(v314 and v314.TextureID or "none") .. ") - send this line to the dev")
                end
                -- v222: one-time per tool+skin gun path diagnostics - prints the
                -- resolved skin source (clone/texture/none) so a broken weapon
                -- (TacticalShotgun only applies 1 skin) can be diagnosed from F9
                if not v312 and not _gunDiagSeen[p36.Name .. "|" .. p37] then
                    _gunDiagSeen[p36.Name .. "|" .. p37] = true
                    local _path = "NONE"
                    if v316 then
                        _path = "clone('" .. v316.Name .. "')"
                    elseif type(v314) == "table" and type(v314.TextureID) == "string" then
                        _path = "texture(" .. v314.TextureID .. ")"
                    end
                    local _meshF = "no"
                    if v315 ~= nil then _meshF = "yes" end
                    local _pc = 0
                    do
                        local _pd = p36:GetDescendants()
                        for _pi = 1, #_pd do
                            if _pd[_pi]:IsA("BasePart") then _pc = _pc + 1 end
                        end
                    end
                    -- v224: which mount CFrame will be used + the skin folder's
                    -- own part names - the TacticalShotgun "path=NONE" cases are
                    -- folders whose parts are named differently than expected
                    local _grip = (t13.value12(p36, p37, v314) == CFrame.new()) and "identity" or "custom"
                    local _pnames = ""
                    if type(v315) == "table" then
                        local _pn = {}
                        local _pcn = 0
                        for _pci = 1, #v315 do
                            local _pch = v315[_pci]
                            if typeof(_pch) == "Instance" and _pch.Name then
                                _pcn = _pcn + 1
                                if _pcn <= 8 then table.insert(_pn, _pch.Name) end
                            end
                        end
                        _pnames = table.concat(_pn, ",")
                    elseif typeof(v315) == "Instance" then
                        _pnames = v315.Name
                    end
                    print("[Vavilon] GunSkin '" .. tostring(p37) .. "' on " .. tostring(p36.Name) .. ": baked=" .. tostring(v314 ~= nil) .. ", meshFolder=" .. _meshF .. ", path=" .. _path .. ", parts=" .. _pc .. ", grip=" .. _grip .. ", folderParts=" .. (_pnames ~= "" and _pnames or "-") .. " - if the skin does not show or holds crooked, send this line to the dev")
                end
                if v316 then
                    local v339 = t13.value12(p36, p37, v314)
                    if v312 and v339 == CFrame.new() then
                        v339 = FLAT_KNIFE_MOUNT_ROTATIONS[p37:lower():gsub(" ", "")] or FLAT_KNIFE_MOUNT_ROTATIONS[v316.Name:lower():gsub(" ", "")] or v339
                    end
                    -- v223: one-time diag - a knife clone mounted with identity
                    -- rotation may hold crooked; these lines tell us WHICH skins
                    -- need a mount-rotation entry
                    if v312 and v339 == CFrame.new() and not _knifeDiagSeen[p37 .. "|grip"] then
                        _knifeDiagSeen[p37 .. "|grip"] = true
                        print("[Vavilon] KnifeSkin '" .. tostring(p37) .. "': no mount rotation (identity grip) - if it holds crooked, send this line to the dev")
                    end
                    local v340 = t13.value13(Default, v316, v339, t13._ovrKey ~= nil)
                    _appliedClone = v340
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
                            local v345 = t13.value13(Default, TextureID2, v344, t13._ovrKey ~= nil)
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
                if not v405 then
                    -- v217: baked per-skin shoot sound from the dump
                    local _snd = t13.value98[p36.Name]
                    if not _snd then
                        local _wn = p36.Name:gsub("%[", ""):gsub("%]", "")
                        _snd = t13.value98[_wn]
                    end
                    if _snd then
                        v405 = _snd[p37] or _snd[p37:gsub("-", " ")]
                        if not v405 then
                            local _snk = p37:lower():gsub("%s", ""):gsub("-", "")
                            for _ssk, _sid in pairs(_snd) do
                                if _ssk:lower():gsub("%s", ""):gsub("-", "") == _snk then v405 = _sid break end
                            end
                        end
                    end
                end
                -- v223: the cloned skin folder often carries the skin's OWN
                -- shoot sound - use it when neither the module nor the baked
                -- table has an entry ("some skins do not have their own sound")
                if not v405 and _appliedClone then
                    local _csd = _appliedClone:GetDescendants()
                    for _ci = 1, #_csd do
                        local _cs = _csd[_ci]
                        if _cs:IsA("Sound") and (_cs.Name == "Shoot" or _cs.Name == "ShootSound") and _cs.SoundId ~= "" then
                            v405 = _cs.SoundId
                            break
                        end
                    end
                end
                -- v270: SkinAssets GunShootSounds fallback (the recipe the
                -- third-party changer uses - per weapon, per skin ValueBase)
                if not v405 then
                    local _gsOK, _gsRoot = pcall(function()
                        local _sa = game:GetService("ReplicatedStorage"):FindFirstChild("SkinAssets")
                        if not _sa then return nil end
                        return _sa:FindFirstChild("GunShootSounds")
                    end)
                    if _gsOK and _gsRoot then
                        local _gw = _gsRoot:FindFirstChild(p36.Name)
                        if not _gw then _gw = _gsRoot:FindFirstChild(p36.Name:gsub("%[", ""):gsub("%]", "")) end
                        if _gw then
                            local _gsk = _gw:FindFirstChild(p37)
                            if not _gsk then _gsk = _gw:FindFirstChild(p37:gsub("-", " ")) end
                            if _gsk and _gsk:IsA("ValueBase") then v405 = _gsk.Value end
                        end
                    end
                end
                if v405 and t13.value2[p36].ShootSound then
                    t13.value2[p36].ShootSound.SoundId = v405
                end
            end
            local SKIN_ANIM_EQUIP = {
            balloon = "rbxassetid://124182131683316",
            chainscythe = "rbxassetid://89859487509559",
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
            galactic = "rbxassetid://8254762807",
            galacticred = "rbxassetid://8254762807",
            goldenagetanto = "rbxassetid://8254762807",
            dualbayonets = "rbxassetid://16769784949",
            dualcryptos = "rbxassetid://132868184282031",
            emerald = "rbxassetid://78637958125532",
            emeraldbutterfly = "rbxassetid://14918233734",
            etheral = "rbxassetid://15403988048",
            galaxykarambit = "rbxassetid://15715272012",
            gpoii = "rbxassetid://92791536536689",
            halloween26 = "rbxassetid://99764555779962",
            icedout = "rbxassetid://18465353361",
            icesword = "rbxassetid://15151055793",
            jade = "rbxassetid://100861370551954",
            jellyfish = "rbxassetid://8254762807",
            kawaii = "rbxassetid://134033751260618",
            kingpin = "rbxassetid://71018644852803",
            love = "rbxassetid://16281379714",
            lovely = "rbxassetid://88357511114476",
            metal = "rbxassetid://18465336853",
            military = "rbxassetid://17117447141",
            mochi = "rbxassetid://101065656790507",
            moon = "rbxassetid://101025626362890",
            music = "rbxassetid://8254762807",
            penguin = "rbxassetid://18152340282",
            petal = "rbxassetid://108789057440441",
            popsicle = "rbxassetid://101863446850286",
            portal = "rbxassetid://16058633881",
            pumpkincat = "rbxassetid://135534851501997",
            purplereddualrev = "rbxassetid://16769747881",
            reporterhammer = "rbxassetid://101734082455033",
            reptile = "rbxassetid://18788955930",
            rgbbubu = "rbxassetid://114901551128354",
            rgbdualbayonets = "rbxassetid://16769784949",
            ribbon = "rbxassetid://124102609796063",
            rosekarambit = "rbxassetid://133322604274534",
            ruby = "rbxassetid://17363280469",
            runic = "rbxassetid://122368020117982",
            sakura = "rbxassetid://8254762807",
            shark = "rbxassetid://121283743397220",
            shortcake = "rbxassetid://105768023775917",
            shrimp = "rbxassetid://132059469725225",
            solar = "rbxassetid://117446264210938",
            soul = "rbxassetid://14918233734",
            soulii = "rbxassetid://127492294952252",
            spiderlily = "rbxassetid://71018644852803",
            shadow = "rbxassetid://8254762807",
            spooky = "rbxassetid://15229606419",
            stars = "rbxassetid://14477490491",
            steampunk = "rbxassetid://87959068092843",
            sushi = "rbxassetid://113664070470351",
            undead = "rbxassetid://15171600346",
            whitetanto = "rbxassetid://8254762807",
            world = "rbxassetid://8254762807",
            unicorn = "rbxassetid://18770826285",
            watermelon = "rbxassetid://121283743397220",
            wildwest = "rbxassetid://16058148839",
            winterkarambit = "rbxassetid://122662874877696",
            wire = "rbxassetid://97840089951430",
            wither = "rbxassetid://8254762807",
            wraith = "rbxassetid://127687327772559",
            xmas = "rbxassetid://15685400944",
            xmas24 = "rbxassetid://75179196503233",
            xmas25 = "rbxassetid://86045955210187",
            }
            local function playSkinEquip(pchar, pskin, ptool)
                -- v220: these equip animations are KNIFE animations - a gun with
                -- the same skin name (Balloon/Lovely/Metal/Galaxy/...) must not
                -- play them (that was the "wrong animations" bug)
                if ptool and not (ptool.Name:lower():find("knife") ~= nil or ptool.Name == "[Knife]") then return end
                local Humanoid = pchar and pchar:FindFirstChild("Humanoid")
                if not Humanoid then return end
                local Animator = Humanoid:FindFirstChildOfClass("Animator")
                if not Animator then return end
                -- v222: names like "Galactic-Red" / "RGB Dual Bayonets" must
                -- resolve too - strip spaces AND dashes before the lookup
                local id = SKIN_ANIM_EQUIP[(pskin:lower():gsub(" ", "")):gsub("-", "")]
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
                -- v270: clone skinning is ON by default now - the proven
                -- route (the third-party changer works exactly like this);
                -- set getgenv dot VAVILON_CLONE_FALLBACK = false to turn
                -- it off (the native equip still fires alongside)
                if type(getgenv) == "function" and getgenv().VAVILON_CLONE_FALLBACK == false then return nil end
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
                        -- v223: equip animation for special knives too
                        playSkinEquip(LocalPlayer.Character, v413, p39)
                    end)
                    table.insert(t13.value2[p39].Connections, connection3)
                    if p39.Parent == LocalPlayer.Character then
                        t13.value8(LocalPlayer.Character, p39, v413)
                        -- v223: special knives (GPO/Tanto/Heaven/daggers/...) never
                        -- played the equip animation - the v43 branch skipped it
                        playSkinEquip(LocalPlayer.Character, v413, p39)
                    end
                else
                    t13.value17(p39, v413)
                    if not t13.value2[p39] then return end
                    local connection = p39.Equipped:Connect(function()
                        if not t13.value2[p39] then return end
                        if p39.Parent ~= LocalPlayer.Character then return end
                        t13.value17(p39, v413)
                        playSkinEquip(LocalPlayer.Character, v413, p39)
                    end)
                    if not t13.value2[p39].Connections then t13.value2[p39].Connections = {} end
                    table.insert(t13.value2[p39].Connections, connection)
                    if p39.Parent == LocalPlayer.Character then t13.value17(p39, v413) playSkinEquip(LocalPlayer.Character, v413, p39) end
                end
            end
            function t13.value18p(p39)
                -- v223: eject kills the skin engine - after eject the surviving
                -- watchers must NEVER re-apply a skin (that was the "eject does
                -- not remove skins fully" bug: watchers re-skinned fresh tools)
                if state._skinKilled then return end
                local _sok, _serr = _pcall(t13.value18, p39)
                if not _sok then v16(_serr) end
            end

            -- v265: SKIN UNLOCK PASS 21 - VISUAL CLICK-APPLY bridge: a
            -- client-side EquipSkins write does NOT make the game mount a
            -- skin the player does not own (the v264 log proved the value is
            -- kept by the server yet nothing mounts on draw) - so the case
            -- UI click handler now ALSO drives this proven skin engine: it
            -- sets the wanted skin for that weapon and re-applies it right
            -- away (clone mount with the learned game offsets, or a
            -- TextureID repaint), the Heartbeat watcher then keeps it on
            -- every later draw. Exposed as getgenv dot VAVILON_APPLY_SKIN.
            function t13.value21(p57, p58)
                if state._skinKilled then return false, "skin engine stopped" end
                if type(p57) ~= "string" or type(p58) ~= "string" or #p57 == 0 or #p58 == 0 then return false, "bad arguments" end
                -- v270: the visual clone engine is ON by default now (the
                -- native equip still fires alongside - the server keeps
                -- ignoring it for unowned skins); set getgenv dot
                -- VAVILON_CLONE_FALLBACK = false to turn the engine off
                if type(getgenv) == "function" and getgenv().VAVILON_CLONE_FALLBACK == false then
                    return true, "clone fallback is off - draw the weapon, the native equip decides"
                end
                local v455 = t13.value1()
                if not (type(v455) == "table" and type(v455.Skins) == "table") then return false, "no skin config" end
                if v455.Enabled == false then v455.Enabled = true end
                local _bare21 = p57:gsub("%[", ""):gsub("%]", "")
                v455.Skins["[" .. _bare21 .. "]"] = p58
                local _hit21 = 0
                local _roots21 = { LocalPlayer.Character, LocalPlayer:FindFirstChildOfClass("Backpack") }
                for _ri21 = 1, 2 do
                    local _rt21 = _roots21[_ri21]
                    if _rt21 then
                        local _rc21 = _rt21:GetChildren()
                        for _ci21 = 1, #_rc21 do
                            local _tl21 = _rc21[_ci21]
                            if _tl21:IsA("Tool") then
                                local _tb21 = _tl21.Name:gsub("%[", ""):gsub("%]", "")
                                if "[" .. _tb21 .. "]" == "[" .. _bare21 .. "]" then
                                    _hit21 = _hit21 + 1
                                    local _ok21, _err21 = _pcall(t13.value18p, _tl21)
                                    if not _ok21 then v16(_err21) end
                                end
                            end
                        end
                    end
                end
                return true, "skin set, applied to " .. _hit21 .. " tool(s) in hands/backpack"
            end
            if type(getgenv) == "function" then
                getgenv().VAVILON_APPLY_SKIN = function(p57, p58) return t13.value21(p57, p58) end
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
                -- v223: tracked in state.Connections - an untracked watcher
                -- survived eject and re-applied skins after it
                local _ca = p40.ChildAdded:Connect(function(child)
                    if child:IsA("Tool") then wait(0.1) t13.value18p(child) end
                end)
                table.insert(state.Connections, _ca)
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
                -- v223: tracked in state.Connections (eject kills it)
                local _cb = p41.ChildAdded:Connect(function(child)
                    if child:IsA("Tool") then wait(0.1) t13.value18p(child) end
                end)
                table.insert(state.Connections, _cb)
            end
            v47()
            local Character = LocalPlayer.Character
            if not Character then Character = LocalPlayer.CharacterAdded:Wait() end
            local Backpack = LocalPlayer:WaitForChild("Backpack", 5)
            v54(Character)
            if Backpack then v55(Backpack) end
            -- v171: tracked in state.Connections - an untracked copy survived eject and
            -- kept re-arming the dead skin engine on every respawn after a re-inject
            table.insert(state.Connections, LocalPlayer.CharacterAdded:Connect(function(character)
                -- v224: after death the game rebuilds the gun models, but the
                -- tool instances survive in the backpack with SkinName still
                -- recorded - value18 early-returned and the skin never came
                -- back ("skins fall off after death"). Wipe the recorded state
                -- (with a full visual restore) so every tool is re-skinned
                -- from scratch when it re-enters the character.
                do
                    local _clr = next
                    local _ct, _cv = _clr(t13.value2)
                    while _ct do
                        _pcall(t13.value16, _ct)
                        _ct, _cv = _clr(t13.value2, _ct)
                    end
                    t13.value2 = {}
                    t13.value3 = {}
                    t13.value4 = {}
                end
                wait(0.5)
                v54(character)
                local Backpack2 = LocalPlayer:WaitForChild("Backpack", 5)
                if Backpack2 then v55(Backpack2) end
            end))
            function t13.value19()
                -- v244: one pass at a time - during Random-Skin spam the apply path
                -- yields, the Heartbeat watcher starts a new value19 pass on top of
                -- the suspended one, the passes stack up and the executor kills the
                -- deepest metamethod call with C stack overflow (loadstring:2559 -
                -- function value19 in the user log). A pass is skipped while storm
                -- hooks are off, the body runs in one pcall, and a failed pass backs
                -- the watcher off 5s instead of escalating the storm.
                if t13._v19Busy and os.clock() < (t13._v19Until or 0) then return end
                local _stV = type(getgenv) == "function" and getgenv().VAVILON_STORM or nil
                if _stV and os.clock() < (_stV.t or 0) then return end
                t13._v19Busy = true
                t13._v19Until = os.clock() + 30
                local _ok19, _err19 = _pcall(function()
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
                end)
                t13._v19Busy = false
                if not _ok19 then
                    t13._hbNext = os.clock() + 5
                    v16("value19 pass failed - skin watcher paused 5s: " .. tostring(_err19))
                end
            end
            t13.value20 = ""
            -- v171: tracked in state.Connections - an untracked copy survived eject and
            -- resurrected the dead skin engine whenever a config touched shared.Saved,
            -- fighting the fresh engine over the same weapon parts
            table.insert(state.Connections, RunService.Heartbeat:Connect(function()
                -- v142: skin watcher does not need per-frame polling
                if os.clock() < (t13._hbNext or 0) then return end
                t13._hbNext = os.clock() + 0.25
                -- v244: the watcher body itself calls through the hook layer
                -- (t13.value1() is an index call) - an overflow here used to
                -- escape uncaught and escalate the storm to 30s/90s pauses;
                -- now the pass fails into a 5s backoff instead
                local _okH, _errH = _pcall(function()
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
                end
                if str ~= t13.value20 then
                    t13.value20 = str
                    t13.value19()
                end
                end)
                if not _okH then
                    t13._hbNext = os.clock() + 5
                    v16("skin watcher pass failed - paused 5s: " .. tostring(_errH))
                end
            end))

            shared.VavilonSkinReset = function()
                local _n2, _n3 = 0, 0
                local _nextR = next
                local t2, v2 = _nextR(t13.value2)
                while t2 do
                    _pcall(t13.value16, t2)
                    _n2 = _n2 + 1
                    t2, v2 = _nextR(t13.value2, t2)
                end
                local t3, v3 = _nextR(t13.value3)
                while t3 do
                    _pcall(v46, t3, false)
                    _n3 = _n3 + 1
                    t3, v3 = _nextR(t13.value3, t3)
                end
                t13.value2 = {}
                t13.value3 = {}
                t13.value4 = {}
                -- v223: report the reset so "eject left skins on" can be
                -- diagnosed from F9 (reset 0 = the skin came from elsewhere)
                print("[Vavilon] SkinChanger: reset " .. _n2 .. " tool skin(s), " .. _n3 .. " special knife(s)")
            end
        end)()
    end
end)
_skinOk = _ok1
if not _ok1 then _skinErr = _err1 end
if _skinOk then
    skinLoaderLoaded = true
else
    warn("[Vavilon] SkinChanger init failed:", _skinErr)
end
end)()
end)

-- v213: skin dump - type "vskin" in the game chat (or run
-- getgenv().VAVILON_DUMP_SKINS()) and every weapon/skin entry the game's
-- SkinModules module has gets printed to F9 as [Vavilon] SKIN ... lines.
-- Send that block back and ALL of it gets baked into the built-in table.
getgenv().VAVILON_DUMP_SKINS = function()
    -- v231: some executors swallow print() so F9 shows nothing even when the
    -- script clearly runs. The dump now collects every line it prints and
    -- delivers the full text OUTSIDE the console: clipboard, executor file,
    -- and an on-screen copy box.
    local _realPrint = print
    local _outT = {}
    local print = function(...)
        local _parts = {}
        for _pi = 1, select("#", ...) do _parts[_pi] = tostring(select(_pi, ...)) end
        table.insert(_outT, table.concat(_parts, " "))
        _realPrint(...)
    end
    print("[Vavilon] SKIN DUMP START - copy everything below and send it back")
    -- Part 0: SkinModules folders (the meshes the game's clone path uses)
    do
        local _smf = services.ReplicatedStorage:FindFirstChild("SkinModules")
        if _smf then
            for _, _sub in ipairs(_smf:GetChildren()) do
                if _sub:IsA("Folder") or _sub:IsA("Model") then
                    print("[Vavilon] SMFOLDER " .. _sub.Name .. " | " .. tostring(#_sub:GetChildren()) .. " children")
                    for _, _c in ipairs(_sub:GetChildren()) do
                        local _extra = ""
                        if _c:IsA("MeshPart") then
                            _extra = " | mesh=" .. tostring(_c.MeshId) .. " tex=" .. tostring(_c.TextureID)
                        elseif _c:IsA("Folder") or _c:IsA("Model") then
                            local _mp = _c:FindFirstChildWhichIsA("MeshPart", true)
                            if _mp then _extra = " | mesh=" .. tostring(_mp.MeshId) .. " tex=" .. tostring(_mp.TextureID) end
                        end
                        print("[Vavilon] SM " .. _sub.Name .. " | " .. _c.Name .. " | " .. _c.ClassName .. _extra)
                    end
                end
            end
        else
            print("[Vavilon] SMFOLDER: SkinModules not found in ReplicatedStorage")
        end
    end
    -- Part 1: SkinModules module (meshes / texture tables per weapon per skin)
    local sm = services.ReplicatedStorage:FindFirstChild("SkinModules")
    if sm then
        local cloneOk, mod
        if type(getgenv) == "function" and getgenv().VAVILON_ENABLE_SKIN_MODULE then
            cloneOk, mod = pcall(function() return require(sm:Clone()) end)
        else
            -- v219: requiring the module starts its own (crashing) engine
            cloneOk, mod = false, "skipped - SkinModules module engine is disabled (v219 freeze fix); folder dump (SMFOLDER/SM lines) still works"
        end
        if cloneOk and type(mod) == "table" then
            for wname, skins in pairs(mod) do
                if type(skins) == "table" then
                    for sname, val in pairs(skins) do
                        local tv = typeof(val)
                        if tv == "Instance" then
                            local kind = val.ClassName
                            local extra = ""
                            if val:IsA("MeshPart") then
                                extra = "mesh=" .. tostring(val.MeshId) .. " tex=" .. tostring(val.TextureID)
                            elseif val:IsA("SpecialMesh") then
                                extra = "mesh=" .. tostring(val.MeshId) .. " tex=" .. tostring(val.TextureId)
                            elseif val:IsA("DataModelMesh") then
                                extra = "tex=" .. tostring(val.TextureId)
                            elseif val:IsA("Sound") then
                                extra = "sound=" .. tostring(val.SoundId)
                            end
                            print("[Vavilon] SKIN " .. tostring(wname) .. " | " .. tostring(sname) .. " | " .. kind .. " | " .. extra)
                        elseif tv == "table" then
                            print("[Vavilon] SKIN " .. tostring(wname) .. " | " .. tostring(sname) .. " | table | tex=" .. tostring(val.TextureID or val.TextureId or ""))
                        else
                            print("[Vavilon] SKIN " .. tostring(wname) .. " | " .. tostring(sname) .. " | " .. tv .. " | val=" .. tostring(val))
                        end
                    end
                end
            end
        else
            print("[Vavilon] SKIN DUMP: SkinModules require failed - " .. tostring(mod))
        end
    else
        print("[Vavilon] SKIN DUMP: SkinModules not found in ReplicatedStorage")
    end
    -- Part 2: SkinAssets (shoot sounds + handle particle FX + anything else)
    local sa = services.ReplicatedStorage:FindFirstChild("SkinAssets")
    if sa then
        for _, cont in ipairs(sa:GetChildren()) do
            local cname = cont.Name
            for _, item in ipairs(cont:GetChildren()) do
                if cname == "GunShootSounds" then
                    if item:IsA("Folder") or item:IsA("Model") then
                        for _, sv in ipairs(item:GetChildren()) do
                            if sv:IsA("StringValue") then
                                print("[Vavilon] SOUND " .. item.Name .. " | " .. sv.Name .. " | " .. sv.Value)
                            elseif sv:IsA("Sound") then
                                print("[Vavilon] SOUND " .. item.Name .. " | " .. sv.Name .. " | " .. tostring(sv.SoundId))
                            end
                        end
                    elseif item:IsA("StringValue") then
                        print("[Vavilon] SOUND " .. item.Name .. " | <direct> | " .. item.Value)
                    elseif item:IsA("Sound") then
                        print("[Vavilon] SOUND " .. item.Name .. " | <direct> | " .. tostring(item.SoundId))
                    end
                elseif cname == "GunHandleParticle" then
                    for _, de in ipairs(item:GetDescendants()) do
                        if de:IsA("ParticleEmitter") then
                            print("[Vavilon] FX " .. item.Name .. " | " .. de.Name .. " | tex=" .. tostring(de.Texture) .. " color=" .. tostring(de.Color) .. " rate=" .. tostring(de.Rate) .. " light=" .. tostring(de.LightEmission))
                        elseif de:IsA("Sound") then
                            print("[Vavilon] FX " .. item.Name .. " | " .. de.Name .. " | sound=" .. tostring(de.SoundId))
                        end
                    end
                else
                    if item:IsA("StringValue") then
                        print("[Vavilon] SA " .. cname .. " | " .. item.Name .. " | " .. item.Value)
                    elseif item:IsA("Sound") then
                        print("[Vavilon] SA " .. cname .. " | " .. item.Name .. " | " .. tostring(item.SoundId))
                    elseif item:IsA("Animation") then
                        print("[Vavilon] SA " .. cname .. " | " .. item.Name .. " | anim=" .. tostring(item.AnimationId))
                    elseif item:IsA("MeshPart") then
                        print("[Vavilon] SA " .. cname .. " | " .. item.Name .. " | mesh=" .. tostring(item.MeshId) .. " tex=" .. tostring(item.TextureID))
                    else
                        print("[Vavilon] SA " .. cname .. " | " .. item.Name .. " (" .. item.ClassName .. ", " .. tostring(#item:GetChildren()) .. " children)")
                    end
                end
            end
        end
    else
        print("[Vavilon] SKIN DUMP: SkinAssets not found in ReplicatedStorage")
    end
    -- Part 3 (v224): txt-style per-skin asset map - every known asset of a
    -- skin printed together under its name, like the SkinChanger.txt layout
    -- (one look = one skin = all its assets). Uses the BAKED tables and the
    -- SkinModules FOLDERS - the module require stays disabled (v219).
    do
        print("[Vavilon] SKINASSET MAP START - one SKIN block per skin, send it all back")
        -- v229: original-position formatter (same rel= layout as MOUNTPART)
        -- v233: GetComponents + string.format silently fails in some executors
        -- (v232 dump: every POS line came back as the empty fallback). tostring
        -- on a CFrame never fails and prints the same 12 numbers.
        local function _cfstrD(_cf)
            local _okC, _sC = pcall(function()
                return "CFrame.new(" .. tostring(_cf) .. ")"
            end)
            if _okC and _sC then return _sC end
            return "CFrame.new()"
        end
        local _smf = services.ReplicatedStorage:FindFirstChild("SkinModules")
        local _knives = _smf and _smf:FindFirstChild("Knives") or nil
        local _meshes = _smf and _smf:FindFirstChild("Meshes") or nil
        local _sa = services.ReplicatedStorage:FindFirstChild("SkinAssets")
        local _ksa = _sa and _sa:FindFirstChild("KnifeSkinAnimation") or nil
        -- invert the baked sound table (weapon -> skin -> id) into skin -> weapon -> id
        local _sndBySkin = {}
        local _bs = shared.VavilonBakedSounds
        if type(_bs) == "table" then
            for _w, _tbl in pairs(_bs) do
                if type(_tbl) == "table" then
                    for _s, _id in pairs(_tbl) do
                        _sndBySkin[_s] = _sndBySkin[_s] or {}
                        _sndBySkin[_s][_w] = _id
                    end
                end
            end
        end
        -- collect every known skin name
        local _seen = {}
        local _order = {}
        local function _touch(_n)
            if _n and _n ~= "" and not _seen[_n] then
                _seen[_n] = true
                table.insert(_order, _n)
            end
        end
        local _bsk = shared.VavilonBakedSkins
        if type(_bsk) == "table" then for _sk in pairs(_bsk) do _touch(_sk) end end
        if _knives then for _, _c in ipairs(_knives:GetChildren()) do _touch(_c.Name) end end
        if _meshes then for _, _c in ipairs(_meshes:GetChildren()) do _touch(_c.Name) end end
        if _ksa then for _, _c in ipairs(_ksa:GetChildren()) do _touch(_c.Name) end end
        for _s in pairs(_sndBySkin) do _touch(_s) end
        table.sort(_order, function(a, b) return a:lower() < b:lower() end)
        local function _norm(_s) return _s:lower():gsub("%s", ""):gsub("-", "") end
        for _, _sn in ipairs(_order) do
            local _nk = _norm(_sn)
            local _lines = {}
            local _hasMesh = false
            -- baked textures (skin -> weapons)
            if type(_bsk) == "table" then
                local _baked
                for _sk, _tbl in pairs(_bsk) do
                    if _norm(_sk) == _nk then _baked = _tbl break end
                end
                if _baked then
                    for _w, _id in pairs(_baked) do
                        table.insert(_lines, "  TEX " .. tostring(_w) .. " = " .. tostring(_id))
                    end
                end
            end
            -- knife folder entry
            if _knives then
                local _kc = _knives:FindFirstChild(_sn) or _knives:FindFirstChild((_sn:gsub(" ", ""))) or nil
                -- v226: only mesh skins are dumped - Parts-only entries cannot
                -- be cloned and are no use for position copying
                if _kc and _kc:IsA("MeshPart") then
                    table.insert(_lines, "  KNIFE mesh=" .. tostring(_kc.MeshId) .. " tex=" .. tostring(_kc.TextureID))
                    -- v229: original authored position of the knife mesh itself
                    table.insert(_lines, "  POS knife = " .. _cfstrD(_kc.CFrame))
                    _hasMesh = true
                end
            end
            -- gun folder entry (per-part names + mesh/tex)
            if _meshes then
                local _mc = _meshes:FindFirstChild(_sn) or _meshes:FindFirstChild((_sn:gsub(" ", ""))) or nil
                if _mc and not _mc:IsA("MeshPart") then
                    for _, _part in ipairs(_mc:GetChildren()) do
                        -- v226: Parts-only gun parts are skipped (cannot be cloned)
                        if _part:IsA("MeshPart") then
                            table.insert(_lines, "  GUNPART " .. _part.Name .. " mesh=" .. tostring(_part.MeshId) .. " tex=" .. tostring(_part.TextureID))
                            -- v229: original authored position of this gun part
                            table.insert(_lines, "  POS " .. _part.Name .. " = " .. _cfstrD(_part.CFrame))
                            _hasMesh = true
                        end
                    end
                elseif _mc then
                    table.insert(_lines, "  GUN mesh=" .. tostring(_mc.MeshId) .. " tex=" .. tostring(_mc.TextureID))
                    -- v229: original authored position of the gun mesh itself
                    table.insert(_lines, "  POS gun = " .. _cfstrD(_mc.CFrame))
                    _hasMesh = true
                end
            end
            -- baked sounds
            local _snd
            for _s2, _tbl2 in pairs(_sndBySkin) do
                if _norm(_s2) == _nk then _snd = _tbl2 break end
            end
            if _snd then
                for _w, _id in pairs(_snd) do
                    table.insert(_lines, "  SND " .. tostring(_w) .. " = " .. tostring(_id))
                end
            end
            -- equip animation
            if _ksa then
                local _ac = _ksa:FindFirstChild(_sn) or _ksa:FindFirstChild((_sn:gsub(" ", ""))) or nil
                if _ac and _ac:IsA("Animation") then
                    table.insert(_lines, "  ANIM = " .. tostring(_ac.AnimationId))
                end
            end
            -- v229: animations + sounds stored directly in the skin's
            -- SkinAssets folder (every skin gets its own anim/sound lines)
            if _sa then
                local _saDir = _sa:FindFirstChild(_sn) or _sa:FindFirstChild((_sn:gsub(" ", ""))) or nil
                if _saDir then
                    for _, _an in ipairs(_saDir:GetDescendants()) do
                        if _an:IsA("Animation") then
                            table.insert(_lines, "  ANIM " .. _an.Name .. " = " .. tostring(_an.AnimationId))
                        elseif _an:IsA("Sound") then
                            table.insert(_lines, "  SND " .. _an.Name .. " = " .. tostring(_an.SoundId))
                        elseif _an:IsA("StringValue") then
                            table.insert(_lines, "  SND " .. _an.Name .. " = " .. tostring(_an.Value))
                        end
                    end
                end
            end
            -- v226: skins without a single mesh asset are not dumped at all
            if #_lines > 0 and _hasMesh then
                print("[Vavilon] SKIN [" .. _sn .. "]")
                for _li = 1, #_lines do print("[Vavilon] " .. _lines[_li]) end
            end
        end
        print("[Vavilon] SKINASSET MAP DONE")
    end
    -- Part 4 (v226): MOUNT scan - copies the POSITION of every skinned mesh
    -- currently welded into a tool (by the game's own SkinScript or by us),
    -- relative to the Handle. These rel= CFrame lines are what a crooked skin
    -- needs to be fixed. Equip the weapon with the game skin ON, run the dump
    -- (vskin), send the MOUNT lines back. Mesh-less skins have no position to
    -- copy and are skipped everywhere now.
    do
        print("[Vavilon] MOUNT SCAN START - v232 reads weld C0/C1 now; equip game skins (Icey/Future/Biohazard/Hoodmas/Shadow/SteamPunk...), hold the weapon, then send these lines back")
        -- v233: tostring-based formatter (GetComponents silently fails in
        -- some executors - the v232 dump showed rel/c0/c1 all empty)
        local function _cfstrM(_cf)
            local _okC, _sC = pcall(function()
                return "CFrame.new(" .. tostring(_cf) .. ")"
            end)
            if _okC and _sC then return _sC end
            return "CFrame.new()"
        end
        local _plrM = game:GetService("Players").LocalPlayer
        local _IDENTM = "CFrame.new(0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1)"
        local function _scanToolM(_tool)
            local _handleM = _tool:FindFirstChild("Handle")
            if not _handleM or not _handleM:IsA("BasePart") then return end
            local _skM = _handleM:GetAttribute("SkinName")
            pcall(function()
                print("[Vavilon] MOUNT [" .. _tool.Name .. "] skin='" .. tostring(_skM or "?") .. "' grip=" .. _cfstrM(_tool.GripCFrame))
            end)
            -- v232: the REAL mount offset lives in the tool's joints, not in
            -- part CFrames - parts of a Backpack tool / fresh weld all share
            -- the Handle CFrame at read time, which is why the first dump
            -- came back all-identity. Collect joints once, then match.
            local _jointsM = {}
            for _, _wM in ipairs(_tool:GetDescendants()) do
                if _wM:IsA("JointInstance") then table.insert(_jointsM, _wM) end
            end
            for _, _pM in ipairs(_tool:GetDescendants()) do
                if _pM:IsA("BasePart") and _pM ~= _handleM then
                    local _meshM = "-"
                    if _pM:IsA("MeshPart") then _meshM = tostring(_pM.MeshId) end
                    local _tagM = _pM.Name == "\000" and " (vavilon clone)" or ""
                    local _weldS, _c0S, _c1S = "-", nil, nil
                    for _, _jM in ipairs(_jointsM) do
                        local _jp0 = _jM.Part0
                        local _jp1 = _jM.Part1
                        if _jp0 == _pM or _jp1 == _pM then
                            _weldS = _jM.ClassName .. "(" .. tostring(_jp0 and _jp0.Name or "?") .. "->" .. tostring(_jp1 and _jp1.Name or "?") .. ")"
                            pcall(function() _c0S = _cfstrM(_jM.C0) end)
                            pcall(function() _c1S = _cfstrM(_jM.C1) end)
                            break
                        end
                    end
                    local _okR, _relS = pcall(function()
                        return _cfstrM(_handleM.CFrame:ToObjectSpace(_pM.CFrame))
                    end)
                    if _okR and _relS then
                        if _relS == _IDENTM then _relS = _relS .. " (identity)" end
                        print("[Vavilon] MOUNTPART [" .. _tool.Name .. "] skin='" .. tostring(_skM or "?") .. "' part='" .. _pM.Name .. "'" .. _tagM .. " mesh=" .. _meshM .. " rel=" .. _relS .. " weld=" .. _weldS .. (type(_c0S) == "string" and (" c0=" .. _c0S) or "") .. (type(_c1S) == "string" and (" c1=" .. _c1S) or ""))
                    end
                end
            end
        end
        local _chM = _plrM.Character
        if _chM then
            for _, _tM in ipairs(_chM:GetChildren()) do
                if _tM:IsA("Tool") then _scanToolM(_tM) end
            end
        end
        local _bpM = _plrM:FindFirstChild("Backpack")
        if _bpM then
            for _, _tM in ipairs(_bpM:GetChildren()) do
                if _tM:IsA("Tool") then _scanToolM(_tM) end
            end
        end
        print("[Vavilon] MOUNT SCAN DONE")
    end
    print("[Vavilon] SKIN DUMP DONE - send the whole block back")
    -- v231: deliver the dump outside the console
    local _dumpText = table.concat(_outT, "\n")
    do
        local _ml = type(shared) == "table" and shared.VavilonMountLog or nil
        if _ml and #_ml > 0 then
            table.insert(_outT, "[Vavilon] MOUNTPOS LOG (" .. tostring(#_ml) .. " applies since load):")
            for _mi = 1, #_ml do table.insert(_outT, _ml[_mi]) end
            _dumpText = table.concat(_outT, "\n")
        end
    end
    shared.VavilonLastDump = _dumpText
    pcall(function()
        if type(setclipboard) == "function" then setclipboard(_dumpText)
        elseif type(setcliptem) == "function" then setcliptem(_dumpText)
        elseif type(toclipboard) == "function" then toclipboard(_dumpText) end
    end)
    pcall(function()
        if type(writefile) == "function" then writefile("vavilon_dump.txt", _dumpText) end
    end)
    pcall(function()
        local _cg = game:GetService("CoreGui")
        local _oldB = _cg:FindFirstChild("_vavilonDumpBox")
        if _oldB then _oldB:Destroy() end
        local _gui = Instance.new("ScreenGui")
        _gui.Name = "_vavilonDumpBox"
        _gui.ResetOnSpawn = false
        _gui.Parent = _cg
        local _fr = Instance.new("Frame")
        _fr.Size = UDim2.new(0, 640, 0, 480)
        _fr.Position = UDim2.new(0.5, -320, 0.5, -240)
        _fr.BackgroundColor3 = Color3.fromRGB(18, 18, 24)
        _fr.BorderSizePixel = 0
        _fr.Active = true
        _fr.Parent = _gui
        local _ttl = Instance.new("TextLabel")
        _ttl.Size = UDim2.new(1, -90, 0, 30)
        _ttl.BackgroundTransparency = 1
        _ttl.Text = "VAVILON DUMP (" .. tostring(#_dumpText) .. " chars) - click the box, Ctrl+A then Ctrl+C"
        _ttl.TextColor3 = Color3.fromRGB(235, 235, 245)
        _ttl.TextSize = 13
        _ttl.Font = Enum.Font.Gotham
        _ttl.TextXAlignment = Enum.TextXAlignment.Left
        _ttl.Parent = _fr
        local _cls = Instance.new("TextButton")
        _cls.Size = UDim2.new(0, 80, 0, 30)
        _cls.Position = UDim2.new(1, -80, 0, 0)
        _cls.BackgroundColor3 = Color3.fromRGB(60, 30, 30)
        _cls.Text = "CLOSE"
        _cls.TextColor3 = Color3.fromRGB(240, 240, 240)
        _cls.TextSize = 13
        _cls.Font = Enum.Font.Gotham
        _cls.Parent = _fr
        _cls.MouseButton1Click:Connect(function() _gui:Destroy() end)
        local _tb = Instance.new("TextBox")
        _tb.Size = UDim2.new(1, -16, 1, -44)
        _tb.Position = UDim2.new(0, 8, 0, 36)
        _tb.BackgroundColor3 = Color3.fromRGB(10, 10, 14)
        _tb.TextColor3 = Color3.fromRGB(220, 220, 230)
        _tb.TextSize = 12
        _tb.Font = Enum.Font.Code
        _tb.MultiLine = true
        _tb.ClearTextOnFocus = false
        _tb.Text = string.sub(_dumpText, 1, 19000)
        _tb.Parent = _fr
    end)
    _realPrint("[Vavilon] DUMP COPIED: " .. tostring(#_dumpText) .. " chars -> clipboard (if supported) + vavilon_dump.txt (if supported) + on-screen box")
end
getgenv().VAVILON_MOUNTLOG = function()
    local _ml = (type(shared) == "table" and shared.VavilonMountLog) or {}
    local _txt = table.concat(_ml, "\n")
    pcall(function()
        if type(setclipboard) == "function" then setclipboard(_txt)
        elseif type(setcliptem) == "function" then setcliptem(_txt)
        elseif type(toclipboard) == "function" then toclipboard(_txt) end
    end)
    pcall(function()
        if type(writefile) == "function" then writefile("vavilon_mountlog.txt", _txt) end
    end)
    pcall(print, "[Vavilon] MountPos log: " .. tostring(#_ml) .. " lines -> clipboard / vavilon_mountlog.txt")
end
do
    local _dumpPlr = game:GetService("Players").LocalPlayer
    pcall(function()
        _dumpPlr.Chatted:Connect(function(msg)
            if type(msg) ~= "string" then return end
            if msg:lower():gsub("%s", "") ~= "vskin" then return end
            pcall(getgenv().VAVILON_DUMP_SKINS)
        end)
    end)
end
task.delay(6, function()
    pcall(function()
        local CP = game:GetService("ContentProvider")
        local sm = services.ReplicatedStorage:FindFirstChild("SkinModules")
        if not sm then return end
        local assets = {}
        local function collect(container)
            if not container then return end
            for _, c in ipairs(container:GetChildren()) do
                if c:IsA("MeshPart") then
                    table.insert(assets, c)
                elseif c:IsA("Folder") or c:IsA("Model") then
                    for _, d in ipairs(c:GetDescendants()) do
                        if d:IsA("MeshPart") or d:IsA("Sound") or d:IsA("Animation") then table.insert(assets, d) end
                    end
                end
            end
        end
        collect(sm:FindFirstChild("Meshes"))
        collect(sm:FindFirstChild("Knives"))
        for i = 1, #assets, 8 do
            local chunk = {}
            for j = i, math.min(i + 7, #assets) do table.insert(chunk, assets[j]) end
            CP:PreloadAsync(chunk)
            task.wait(0.1)
        end
    end)
end)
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
    ['[Double-Barrel SG]'] = { name = "Double-Barrel SG", skins = { "Default", "Valentine", "Galaxy", "Luck", "Inferno", "Matrix", "RedDeath", "GoldGlory", "Red Hot", "Christmas Wrap", "Golden Age", "Electric", "Golden", "Shadow", "67", "Aqua", "Arcade", "Arcane", "Balloon", "Barbie", "Beary", "BIT8", "Blaze", "Block", "Blossom", "Brainrot", "Bubu", "Butterfly", "Candy", "CandyCane", "Cartoon", "Cat", "Cupid", "CyanPack", "Dog", "Dragon", "Duck", "Emerald", "ESKETIT", "ETERNAL", "Etheral", "Galactic", "Gift", "Gingerbread", "Gold", "gothic", "GPO", "GPOII", "Grumpy", "Halloween", "Halloween 26", "Heartbreak", "Heaven", "HERO", "Hoodmas", "Ice", "IcedOut", "Jellyfish", "Kawaii", "Kingpin", "Kitty", "Love", "Lovely", "Mc", "Metal", "Military", "Music", "Mystical", "Nightmare", "Ninja", "Numbers", "Paper", "Penguin", "Petal", "Popular", "Portal", "PumpkinCat", "PurpleRedDualRev", "Raygun", "RedSkull", "Reptile", "Ribbon", "Ruby", "Runic", "Sakura", "Samurai", "Shader", "Shark", "Short Cake", "Shrimp", "Skull", "Soul", "SoulII", "Spectre", "SpiderLily", "Spooky", "Stars", "SteamPunk", "Summer", "Sushi", "Tact", "Toy", "Undead", "Unicorn", "VIP", "Void", "Water", "WildWest", "Wire", "World", "Wraith", "Wrapped", "XMAS", "XMAS24", "Xmas25", "Zombie2026" } },
    ['[Revolver]'] = { name = "Revolver", skins = { "Default", "Valentine", "Galaxy", "Luck", "Inferno", "Matrix", "RedDeath", "GoldGlory", "Red Hot", "Christmas Wrap", "Golden Age", "Electric", "Golden", "Shadow", "67", "Aqua", "Arcade", "Arcane", "Balloon", "Barbie", "Beary", "BIT8", "Blaze", "Block", "Blossom", "Brainrot", "Bubu", "Butterfly", "Candy", "CandyCane", "Cartoon", "Cat", "Cupid", "CyanPack", "Dog", "Dragon", "Duck", "Emerald", "ESKETIT", "ETERNAL", "Etheral", "Galactic", "Gift", "Gingerbread", "Gold", "gothic", "GPO", "GPOII", "Grumpy", "Halloween", "Halloween 26", "Heartbreak", "Heaven", "HERO", "Hoodmas", "Ice", "IcedOut", "Jellyfish", "Kawaii", "Kingpin", "Kitty", "Love", "Lovely", "Mc", "Metal", "Military", "Music", "Mystical", "Nightmare", "Ninja", "Numbers", "Paper", "Penguin", "Petal", "Popular", "Portal", "PumpkinCat", "PurpleRedDualRev", "Raygun", "RedSkull", "Reptile", "Ribbon", "Ruby", "Runic", "Sakura", "Samurai", "Shader", "Shark", "Short Cake", "Shrimp", "Skull", "Soul", "SoulII", "Spectre", "SpiderLily", "Spooky", "Stars", "SteamPunk", "Summer", "Sushi", "Tact", "Toy", "Undead", "Unicorn", "VIP", "Void", "Water", "WildWest", "Wire", "World", "Wraith", "Wrapped", "XMAS", "XMAS24", "Xmas25", "Zombie2026" } },
    ['[TacticalShotgun]'] = { name = "TacticalShotgun", skins = { "Default", "Valentine", "Galaxy", "Luck", "Inferno", "Matrix", "RedDeath", "GoldGlory", "Red Hot", "Christmas Wrap", "Golden Age", "Electric", "Golden", "Shadow", "67", "Aqua", "Arcade", "Arcane", "Balloon", "Barbie", "Beary", "BIT8", "Blaze", "Block", "Blossom", "Brainrot", "Bubu", "Butterfly", "Candy", "CandyCane", "Cartoon", "Cat", "Cupid", "CyanPack", "Dog", "Dragon", "Duck", "Emerald", "ESKETIT", "ETERNAL", "Etheral", "Galactic", "Gift", "Gingerbread", "Gold", "gothic", "GPO", "GPOII", "Grumpy", "Halloween", "Halloween 26", "Heartbreak", "Heaven", "HERO", "Hoodmas", "Ice", "IcedOut", "Jellyfish", "Kawaii", "Kingpin", "Kitty", "Love", "Lovely", "Mc", "Metal", "Military", "Music", "Mystical", "Nightmare", "Ninja", "Numbers", "Paper", "Penguin", "Petal", "Popular", "Portal", "PumpkinCat", "PurpleRedDualRev", "Raygun", "RedSkull", "Reptile", "Ribbon", "Ruby", "Runic", "Sakura", "Samurai", "Shader", "Shark", "Short Cake", "Shrimp", "Skull", "Soul", "SoulII", "Spectre", "SpiderLily", "Spooky", "Stars", "SteamPunk", "Summer", "Sushi", "Tact", "Toy", "Undead", "Unicorn", "VIP", "Void", "Water", "WildWest", "Wire", "World", "Wraith", "Wrapped", "XMAS", "XMAS24", "Xmas25", "Zombie2026" } },
    ['[Shotgun]'] = { name = "Shotgun", skins = { "Default", "Valentine", "Galaxy", "Luck", "Inferno", "Matrix", "RedDeath", "GoldGlory", "Red Hot", "Christmas Wrap", "Golden Age", "Electric", "Golden", "Shadow", "67", "Aqua", "Arcade", "Arcane", "Balloon", "Barbie", "Beary", "BIT8", "Blaze", "Block", "Blossom", "Brainrot", "Bubu", "Butterfly", "Candy", "CandyCane", "Cartoon", "Cat", "Cupid", "CyanPack", "Dog", "Dragon", "Duck", "Emerald", "ESKETIT", "ETERNAL", "Etheral", "Galactic", "Gift", "Gingerbread", "Gold", "gothic", "GPO", "GPOII", "Grumpy", "Halloween", "Halloween 26", "Heartbreak", "Heaven", "HERO", "Hoodmas", "Ice", "IcedOut", "Jellyfish", "Kawaii", "Kingpin", "Kitty", "Love", "Lovely", "Mc", "Metal", "Military", "Music", "Mystical", "Nightmare", "Ninja", "Numbers", "Paper", "Penguin", "Petal", "Popular", "Portal", "PumpkinCat", "PurpleRedDualRev", "Raygun", "RedSkull", "Reptile", "Ribbon", "Ruby", "Runic", "Sakura", "Samurai", "Shader", "Shark", "Short Cake", "Shrimp", "Skull", "Soul", "SoulII", "Spectre", "SpiderLily", "Spooky", "Stars", "SteamPunk", "Summer", "Sushi", "Tact", "Toy", "Undead", "Unicorn", "VIP", "Void", "Water", "WildWest", "Wire", "World", "Wraith", "Wrapped", "XMAS", "XMAS24", "Xmas25", "Zombie2026" } },
    ['[SilencerAR]'] = { name = "SilencerAR", skins = { "Default", "Valentine", "Galaxy", "Luck", "Inferno", "Matrix", "RedDeath", "GoldGlory", "Red Hot", "Christmas Wrap", "Golden Age", "Electric", "Golden", "Shadow", "67", "Aqua", "Arcade", "Arcane", "Balloon", "Barbie", "Beary", "BIT8", "Blaze", "Block", "Blossom", "Brainrot", "Bubu", "Butterfly", "Candy", "CandyCane", "Cartoon", "Cat", "Cupid", "CyanPack", "Dog", "Dragon", "Duck", "Emerald", "ESKETIT", "ETERNAL", "Etheral", "Galactic", "Gift", "Gingerbread", "Gold", "gothic", "GPO", "GPOII", "Grumpy", "Halloween", "Halloween 26", "Heartbreak", "Heaven", "HERO", "Hoodmas", "Ice", "IcedOut", "Jellyfish", "Kawaii", "Kingpin", "Kitty", "Love", "Lovely", "Mc", "Metal", "Military", "Music", "Mystical", "Nightmare", "Ninja", "Numbers", "Paper", "Penguin", "Petal", "Popular", "Portal", "PumpkinCat", "PurpleRedDualRev", "Raygun", "RedSkull", "Reptile", "Ribbon", "Ruby", "Runic", "Sakura", "Samurai", "Shader", "Shark", "Short Cake", "Shrimp", "Skull", "Soul", "SoulII", "Spectre", "SpiderLily", "Spooky", "Stars", "SteamPunk", "Summer", "Sushi", "Tact", "Toy", "Undead", "Unicorn", "VIP", "Void", "Water", "WildWest", "Wire", "World", "Wraith", "Wrapped", "XMAS", "XMAS24", "Xmas25", "Zombie2026" } },
    ['[Silencer]'] = { name = "Silencer", skins = { "Default", "Valentine", "Galaxy", "Luck", "Inferno", "Matrix", "RedDeath", "GoldGlory", "Red Hot", "Christmas Wrap", "Golden Age", "Electric", "Golden", "Shadow", "67", "Aqua", "Arcade", "Arcane", "Balloon", "Barbie", "Beary", "BIT8", "Blaze", "Block", "Blossom", "Brainrot", "Bubu", "Butterfly", "Candy", "CandyCane", "Cartoon", "Cat", "Cupid", "CyanPack", "Dog", "Dragon", "Duck", "Emerald", "ESKETIT", "ETERNAL", "Etheral", "Galactic", "Gift", "Gingerbread", "Gold", "gothic", "GPO", "GPOII", "Grumpy", "Halloween", "Halloween 26", "Heartbreak", "Heaven", "HERO", "Hoodmas", "Ice", "IcedOut", "Jellyfish", "Kawaii", "Kingpin", "Kitty", "Love", "Lovely", "Mc", "Metal", "Military", "Music", "Mystical", "Nightmare", "Ninja", "Numbers", "Paper", "Penguin", "Petal", "Popular", "Portal", "PumpkinCat", "PurpleRedDualRev", "Raygun", "RedSkull", "Reptile", "Ribbon", "Ruby", "Runic", "Sakura", "Samurai", "Shader", "Shark", "Short Cake", "Shrimp", "Skull", "Soul", "SoulII", "Spectre", "SpiderLily", "Spooky", "Stars", "SteamPunk", "Summer", "Sushi", "Tact", "Toy", "Undead", "Unicorn", "VIP", "Void", "Water", "WildWest", "Wire", "World", "Wraith", "Wrapped", "XMAS", "XMAS24", "Xmas25", "Zombie2026" } },
    ['[Glock]'] = { name = "Glock", skins = { "Default", "Valentine", "Galaxy", "Luck", "Inferno", "Matrix", "RedDeath", "GoldGlory", "Red Hot", "Christmas Wrap", "Golden Age", "Electric", "Golden", "Shadow", "67", "Aqua", "Arcade", "Arcane", "Balloon", "Barbie", "Beary", "BIT8", "Blaze", "Block", "Blossom", "Brainrot", "Bubu", "Butterfly", "Candy", "CandyCane", "Cartoon", "Cat", "Cupid", "CyanPack", "Dog", "Dragon", "Duck", "Emerald", "ESKETIT", "ETERNAL", "Etheral", "Galactic", "Gift", "Gingerbread", "Gold", "gothic", "GPO", "GPOII", "Grumpy", "Halloween", "Halloween 26", "Heartbreak", "Heaven", "HERO", "Hoodmas", "Ice", "IcedOut", "Jellyfish", "Kawaii", "Kingpin", "Kitty", "Love", "Lovely", "Mc", "Metal", "Military", "Music", "Mystical", "Nightmare", "Ninja", "Numbers", "Paper", "Penguin", "Petal", "Popular", "Portal", "PumpkinCat", "PurpleRedDualRev", "Raygun", "RedSkull", "Reptile", "Ribbon", "Ruby", "Runic", "Sakura", "Samurai", "Shader", "Shark", "Short Cake", "Shrimp", "Skull", "Soul", "SoulII", "Spectre", "SpiderLily", "Spooky", "Stars", "SteamPunk", "Summer", "Sushi", "Tact", "Toy", "Undead", "Unicorn", "VIP", "Void", "Water", "WildWest", "Wire", "World", "Wraith", "Wrapped", "XMAS", "XMAS24", "Xmas25", "Zombie2026" } },
    ['[AR]'] = { name = "AR", skins = { "Default", "Valentine", "Galaxy", "Luck", "Inferno", "Matrix", "RedDeath", "GoldGlory", "Red Hot", "Christmas Wrap", "Golden Age", "Electric", "Golden", "Shadow", "67", "Aqua", "Arcade", "Arcane", "Balloon", "Barbie", "Beary", "BIT8", "Blaze", "Block", "Blossom", "Brainrot", "Bubu", "Butterfly", "Candy", "CandyCane", "Cartoon", "Cat", "Cupid", "CyanPack", "Dog", "Dragon", "Duck", "Emerald", "ESKETIT", "ETERNAL", "Etheral", "Galactic", "Gift", "Gingerbread", "Gold", "gothic", "GPO", "GPOII", "Grumpy", "Halloween", "Halloween 26", "Heartbreak", "Heaven", "HERO", "Hoodmas", "Ice", "IcedOut", "Jellyfish", "Kawaii", "Kingpin", "Kitty", "Love", "Lovely", "Mc", "Metal", "Military", "Music", "Mystical", "Nightmare", "Ninja", "Numbers", "Paper", "Penguin", "Petal", "Popular", "Portal", "PumpkinCat", "PurpleRedDualRev", "Raygun", "RedSkull", "Reptile", "Ribbon", "Ruby", "Runic", "Sakura", "Samurai", "Shader", "Shark", "Short Cake", "Shrimp", "Skull", "Soul", "SoulII", "Spectre", "SpiderLily", "Spooky", "Stars", "SteamPunk", "Summer", "Sushi", "Tact", "Toy", "Undead", "Unicorn", "VIP", "Void", "Water", "WildWest", "Wire", "World", "Wraith", "Wrapped", "XMAS", "XMAS24", "Xmas25", "Zombie2026" } },
    ['[AK47]'] = { name = "AK47", skins = { "Default", "Valentine", "Galaxy", "Luck", "Inferno", "Matrix", "RedDeath", "GoldGlory", "Red Hot", "Christmas Wrap", "Golden Age", "Electric", "Golden", "Shadow", "67", "Aqua", "Arcade", "Arcane", "Balloon", "Barbie", "Beary", "BIT8", "Blaze", "Block", "Blossom", "Brainrot", "Bubu", "Butterfly", "Candy", "CandyCane", "Cartoon", "Cat", "Cupid", "CyanPack", "Dog", "Dragon", "Duck", "Emerald", "ESKETIT", "ETERNAL", "Etheral", "Galactic", "Gift", "Gingerbread", "Gold", "gothic", "GPO", "GPOII", "Grumpy", "Halloween", "Halloween 26", "Heartbreak", "Heaven", "HERO", "Hoodmas", "Ice", "IcedOut", "Jellyfish", "Kawaii", "Kingpin", "Kitty", "Love", "Lovely", "Mc", "Metal", "Military", "Music", "Mystical", "Nightmare", "Ninja", "Numbers", "Paper", "Penguin", "Petal", "Popular", "Portal", "PumpkinCat", "PurpleRedDualRev", "Raygun", "RedSkull", "Reptile", "Ribbon", "Ruby", "Runic", "Sakura", "Samurai", "Shader", "Shark", "Short Cake", "Shrimp", "Skull", "Soul", "SoulII", "Spectre", "SpiderLily", "Spooky", "Stars", "SteamPunk", "Summer", "Sushi", "Tact", "Toy", "Undead", "Unicorn", "VIP", "Void", "Water", "WildWest", "Wire", "World", "Wraith", "Wrapped", "XMAS", "XMAS24", "Xmas25", "Zombie2026" } },
    ['[SMG]'] = { name = "SMG", skins = { "Default", "Valentine", "Galaxy", "Luck", "Inferno", "Matrix", "RedDeath", "GoldGlory", "Red Hot", "Christmas Wrap", "Golden Age", "Electric", "Golden", "Shadow", "67", "Aqua", "Arcade", "Arcane", "Balloon", "Barbie", "Beary", "BIT8", "Blaze", "Block", "Blossom", "Brainrot", "Bubu", "Butterfly", "Candy", "CandyCane", "Cartoon", "Cat", "Cupid", "CyanPack", "Dog", "Dragon", "Duck", "Emerald", "ESKETIT", "ETERNAL", "Etheral", "Galactic", "Gift", "Gingerbread", "Gold", "gothic", "GPO", "GPOII", "Grumpy", "Halloween", "Halloween 26", "Heartbreak", "Heaven", "HERO", "Hoodmas", "Ice", "IcedOut", "Jellyfish", "Kawaii", "Kingpin", "Kitty", "Love", "Lovely", "Mc", "Metal", "Military", "Music", "Mystical", "Nightmare", "Ninja", "Numbers", "Paper", "Penguin", "Petal", "Popular", "Portal", "PumpkinCat", "PurpleRedDualRev", "Raygun", "RedSkull", "Reptile", "Ribbon", "Ruby", "Runic", "Sakura", "Samurai", "Shader", "Shark", "Short Cake", "Shrimp", "Skull", "Soul", "SoulII", "Spectre", "SpiderLily", "Spooky", "Stars", "SteamPunk", "Summer", "Sushi", "Tact", "Toy", "Undead", "Unicorn", "VIP", "Void", "Water", "WildWest", "Wire", "World", "Wraith", "Wrapped", "XMAS", "XMAS24", "Xmas25", "Zombie2026" } },
    ['[P90]'] = { name = "P90", skins = { "Default", "Valentine", "Galaxy", "Luck", "Inferno", "Matrix", "RedDeath", "GoldGlory", "Red Hot", "Christmas Wrap", "Golden Age", "Electric", "Golden", "Shadow", "67", "Aqua", "Arcade", "Arcane", "Balloon", "Barbie", "Beary", "BIT8", "Blaze", "Block", "Blossom", "Brainrot", "Bubu", "Butterfly", "Candy", "CandyCane", "Cartoon", "Cat", "Cupid", "CyanPack", "Dog", "Dragon", "Duck", "Emerald", "ESKETIT", "ETERNAL", "Etheral", "Galactic", "Gift", "Gingerbread", "Gold", "gothic", "GPO", "GPOII", "Grumpy", "Halloween", "Halloween 26", "Heartbreak", "Heaven", "HERO", "Hoodmas", "Ice", "IcedOut", "Jellyfish", "Kawaii", "Kingpin", "Kitty", "Love", "Lovely", "Mc", "Metal", "Military", "Music", "Mystical", "Nightmare", "Ninja", "Numbers", "Paper", "Penguin", "Petal", "Popular", "Portal", "PumpkinCat", "PurpleRedDualRev", "Raygun", "RedSkull", "Reptile", "Ribbon", "Ruby", "Runic", "Sakura", "Samurai", "Shader", "Shark", "Short Cake", "Shrimp", "Skull", "Soul", "SoulII", "Spectre", "SpiderLily", "Spooky", "Stars", "SteamPunk", "Summer", "Sushi", "Tact", "Toy", "Undead", "Unicorn", "VIP", "Void", "Water", "WildWest", "Wire", "World", "Wraith", "Wrapped", "XMAS", "XMAS24", "Xmas25", "Zombie2026" } },
    ['[LMG]'] = { name = "LMG", skins = { "Default", "Valentine", "Galaxy", "Luck", "Inferno", "Matrix", "RedDeath", "GoldGlory", "Red Hot", "Christmas Wrap", "Golden Age", "Electric", "Golden", "Shadow", "67", "Aqua", "Arcade", "Arcane", "Balloon", "Barbie", "Beary", "BIT8", "Blaze", "Block", "Blossom", "Brainrot", "Bubu", "Butterfly", "Candy", "CandyCane", "Cartoon", "Cat", "Cupid", "CyanPack", "Dog", "Dragon", "Duck", "Emerald", "ESKETIT", "ETERNAL", "Etheral", "Galactic", "Gift", "Gingerbread", "Gold", "gothic", "GPO", "GPOII", "Grumpy", "Halloween", "Halloween 26", "Heartbreak", "Heaven", "HERO", "Hoodmas", "Ice", "IcedOut", "Jellyfish", "Kawaii", "Kingpin", "Kitty", "Love", "Lovely", "Mc", "Metal", "Military", "Music", "Mystical", "Nightmare", "Ninja", "Numbers", "Paper", "Penguin", "Petal", "Popular", "Portal", "PumpkinCat", "PurpleRedDualRev", "Raygun", "RedSkull", "Reptile", "Ribbon", "Ruby", "Runic", "Sakura", "Samurai", "Shader", "Shark", "Short Cake", "Shrimp", "Skull", "Soul", "SoulII", "Spectre", "SpiderLily", "Spooky", "Stars", "SteamPunk", "Summer", "Sushi", "Tact", "Toy", "Undead", "Unicorn", "VIP", "Void", "Water", "WildWest", "Wire", "World", "Wraith", "Wrapped", "XMAS", "XMAS24", "Xmas25", "Zombie2026" } },
    ['[DrumGun]'] = { name = "DrumGun", skins = { "Default", "Valentine", "Galaxy", "Luck", "Inferno", "Matrix", "RedDeath", "GoldGlory", "Red Hot", "Christmas Wrap", "Golden Age", "Electric", "Golden", "Shadow", "67", "Aqua", "Arcade", "Arcane", "Balloon", "Barbie", "Beary", "BIT8", "Blaze", "Block", "Blossom", "Brainrot", "Bubu", "Butterfly", "Candy", "CandyCane", "Cartoon", "Cat", "Cupid", "CyanPack", "Dog", "Dragon", "Duck", "Emerald", "ESKETIT", "ETERNAL", "Etheral", "Galactic", "Gift", "Gingerbread", "Gold", "gothic", "GPO", "GPOII", "Grumpy", "Halloween", "Halloween 26", "Heartbreak", "Heaven", "HERO", "Hoodmas", "Ice", "IcedOut", "Jellyfish", "Kawaii", "Kingpin", "Kitty", "Love", "Lovely", "Mc", "Metal", "Military", "Music", "Mystical", "Nightmare", "Ninja", "Numbers", "Paper", "Penguin", "Petal", "Popular", "Portal", "PumpkinCat", "PurpleRedDualRev", "Raygun", "RedSkull", "Reptile", "Ribbon", "Ruby", "Runic", "Sakura", "Samurai", "Shader", "Shark", "Short Cake", "Shrimp", "Skull", "Soul", "SoulII", "Spectre", "SpiderLily", "Spooky", "Stars", "SteamPunk", "Summer", "Sushi", "Tact", "Toy", "Undead", "Unicorn", "VIP", "Void", "Water", "WildWest", "Wire", "World", "Wraith", "Wrapped", "XMAS", "XMAS24", "Xmas25", "Zombie2026" } },
    ['[AUG]'] = { name = "AUG", skins = { "Default", "Valentine", "Galaxy", "Luck", "Inferno", "Matrix", "RedDeath", "GoldGlory", "Red Hot", "Christmas Wrap", "Golden Age", "Electric", "Golden", "Shadow", "67", "Aqua", "Arcade", "Arcane", "Balloon", "Barbie", "Beary", "BIT8", "Blaze", "Block", "Blossom", "Brainrot", "Bubu", "Butterfly", "Candy", "CandyCane", "Cartoon", "Cat", "Cupid", "CyanPack", "Dog", "Dragon", "Duck", "Emerald", "ESKETIT", "ETERNAL", "Etheral", "Galactic", "Gift", "Gingerbread", "Gold", "gothic", "GPO", "GPOII", "Grumpy", "Halloween", "Halloween 26", "Heartbreak", "Heaven", "HERO", "Hoodmas", "Ice", "IcedOut", "Jellyfish", "Kawaii", "Kingpin", "Kitty", "Love", "Lovely", "Mc", "Metal", "Military", "Music", "Mystical", "Nightmare", "Ninja", "Numbers", "Paper", "Penguin", "Petal", "Popular", "Portal", "PumpkinCat", "PurpleRedDualRev", "Raygun", "RedSkull", "Reptile", "Ribbon", "Ruby", "Runic", "Sakura", "Samurai", "Shader", "Shark", "Short Cake", "Shrimp", "Skull", "Soul", "SoulII", "Spectre", "SpiderLily", "Spooky", "Stars", "SteamPunk", "Summer", "Sushi", "Tact", "Toy", "Undead", "Unicorn", "VIP", "Void", "Water", "WildWest", "Wire", "World", "Wraith", "Wrapped", "XMAS", "XMAS24", "Xmas25", "Zombie2026" } },
    ['[Rifle]'] = { name = "Rifle", skins = { "Default", "Valentine", "Galaxy", "Luck", "Inferno", "Red Hot", "Christmas Wrap", "Golden Age", "Electric", "Golden", "Shadow", "67", "Aqua", "Arcade", "Arcane", "Balloon", "Barbie", "Beary", "BIT8", "Blaze", "Block", "Blossom", "Brainrot", "Bubu", "Butterfly", "Candy", "CandyCane", "Cartoon", "Cat", "Cupid", "CyanPack", "Dog", "Dragon", "Duck", "Emerald", "ESKETIT", "ETERNAL", "Etheral", "Galactic", "Gift", "Gingerbread", "Gold", "gothic", "GPO", "GPOII", "Grumpy", "Halloween", "Halloween 26", "Heartbreak", "Heaven", "HERO", "Hoodmas", "Ice", "IcedOut", "Jellyfish", "Kawaii", "Kingpin", "Kitty", "Love", "Lovely", "Mc", "Metal", "Military", "Music", "Mystical", "Nightmare", "Ninja", "Numbers", "Paper", "Penguin", "Petal", "Popular", "Portal", "PumpkinCat", "PurpleRedDualRev", "Raygun", "RedSkull", "Reptile", "Ribbon", "Ruby", "Runic", "Sakura", "Samurai", "Shader", "Shark", "Short Cake", "Shrimp", "Skull", "Soul", "SoulII", "Spectre", "SpiderLily", "Spooky", "Stars", "SteamPunk", "Summer", "Sushi", "Tact", "Toy", "Undead", "Unicorn", "VIP", "Void", "Water", "WildWest", "Wire", "World", "Wraith", "Wrapped", "XMAS", "XMAS24", "Xmas25", "Zombie2026" } },
    ['[Drum-Shotgun]'] = { name = "Drum-Shotgun", skins = { "Default", "Valentine", "Galaxy", "Luck", "Inferno", "Red Hot", "Christmas Wrap", "Golden Age", "Electric", "Golden", "Shadow", "67", "Aqua", "Arcade", "Arcane", "Balloon", "Barbie", "Beary", "BIT8", "Blaze", "Block", "Blossom", "Brainrot", "Bubu", "Butterfly", "Candy", "CandyCane", "Cartoon", "Cat", "Cupid", "CyanPack", "Dog", "Dragon", "Duck", "Emerald", "ESKETIT", "ETERNAL", "Etheral", "Galactic", "Gift", "Gingerbread", "Gold", "gothic", "GPO", "GPOII", "Grumpy", "Halloween", "Halloween 26", "Heartbreak", "Heaven", "HERO", "Hoodmas", "Ice", "IcedOut", "Jellyfish", "Kawaii", "Kingpin", "Kitty", "Love", "Lovely", "Mc", "Metal", "Military", "Music", "Mystical", "Nightmare", "Ninja", "Numbers", "Paper", "Penguin", "Petal", "Popular", "Portal", "PumpkinCat", "PurpleRedDualRev", "Raygun", "RedSkull", "Reptile", "Ribbon", "Ruby", "Runic", "Sakura", "Samurai", "Shader", "Shark", "Short Cake", "Shrimp", "Skull", "Soul", "SoulII", "Spectre", "SpiderLily", "Spooky", "Stars", "SteamPunk", "Summer", "Sushi", "Tact", "Toy", "Undead", "Unicorn", "VIP", "Void", "Water", "WildWest", "Wire", "World", "Wraith", "Wrapped", "XMAS", "XMAS24", "Xmas25", "Zombie2026" } },
    ['[Deagle]'] = { name = "Deagle", skins = { "Default", "Valentine", "Galaxy", "Luck", "Inferno", "Red Hot", "Christmas Wrap", "Golden Age", "Electric", "Golden", "Shadow", "67", "Aqua", "Arcade", "Arcane", "Balloon", "Barbie", "Beary", "BIT8", "Blaze", "Block", "Blossom", "Brainrot", "Bubu", "Butterfly", "Candy", "CandyCane", "Cartoon", "Cat", "Cupid", "CyanPack", "Dog", "Dragon", "Duck", "Emerald", "ESKETIT", "ETERNAL", "Etheral", "Galactic", "Gift", "Gingerbread", "Gold", "gothic", "GPO", "GPOII", "Grumpy", "Halloween", "Halloween 26", "Heartbreak", "Heaven", "HERO", "Hoodmas", "Ice", "IcedOut", "Jellyfish", "Kawaii", "Kingpin", "Kitty", "Love", "Lovely", "Mc", "Metal", "Military", "Music", "Mystical", "Nightmare", "Ninja", "Numbers", "Paper", "Penguin", "Petal", "Popular", "Portal", "PumpkinCat", "PurpleRedDualRev", "Raygun", "RedSkull", "Reptile", "Ribbon", "Ruby", "Runic", "Sakura", "Samurai", "Shader", "Shark", "Short Cake", "Shrimp", "Skull", "Soul", "SoulII", "Spectre", "SpiderLily", "Spooky", "Stars", "SteamPunk", "Summer", "Sushi", "Tact", "Toy", "Undead", "Unicorn", "VIP", "Void", "Water", "WildWest", "Wire", "World", "Wraith", "Wrapped", "XMAS", "XMAS24", "Xmas25", "Zombie2026" } },
    ['[Flintlock]'] = { name = "Flintlock", skins = { "Default", "Valentine", "Galaxy", "Luck", "Inferno", "Red Hot", "Christmas Wrap", "Golden Age", "Electric", "Golden", "Shadow", "67", "Aqua", "Arcade", "Arcane", "Balloon", "Barbie", "Beary", "BIT8", "Blaze", "Block", "Blossom", "Brainrot", "Bubu", "Butterfly", "Candy", "CandyCane", "Cartoon", "Cat", "Cupid", "CyanPack", "Dog", "Dragon", "Duck", "Emerald", "ESKETIT", "ETERNAL", "Etheral", "Galactic", "Gift", "Gingerbread", "Gold", "gothic", "GPO", "GPOII", "Grumpy", "Halloween", "Halloween 26", "Heartbreak", "Heaven", "HERO", "Hoodmas", "Ice", "IcedOut", "Jellyfish", "Kawaii", "Kingpin", "Kitty", "Love", "Lovely", "Mc", "Metal", "Military", "Music", "Mystical", "Nightmare", "Ninja", "Numbers", "Paper", "Penguin", "Petal", "Popular", "Portal", "PumpkinCat", "PurpleRedDualRev", "Raygun", "RedSkull", "Reptile", "Ribbon", "Ruby", "Runic", "Sakura", "Samurai", "Shader", "Shark", "Short Cake", "Shrimp", "Skull", "Soul", "SoulII", "Spectre", "SpiderLily", "Spooky", "Stars", "SteamPunk", "Summer", "Sushi", "Tact", "Toy", "Undead", "Unicorn", "VIP", "Void", "Water", "WildWest", "Wire", "World", "Wraith", "Wrapped", "XMAS", "XMAS24", "Xmas25", "Zombie2026" } },
    ['[RPG]'] = { name = "RPG", skins = { "Default", "Galaxy", "Inferno", "Matrix", "RedDeath", "GoldGlory" } },
    ['[Flamethrower]'] = { name = "Flamethrower", skins = { "Default", "Galaxy", "Inferno", "Matrix", "RedDeath", "GoldGlory" } },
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

-- v159: properly RELEASE a carried player before restoring anything. While the
-- grab constraint exists, our client owns the victim's physics - rewriting their
-- HRP mid-grab collapses the whole assembly and both bodies fall apart as
-- "plasticine". Fires the game's own drop remote, then removes the constraint.
state._releaseGrabs = function()
    local me = LocalPlayer.Character
    for _, plr in ipairs(services.Players:GetPlayers()) do
        if plr ~= LocalPlayer then
            local c = plr.Character
            local g = c and c:FindFirstChild("GRABBING_CONSTRAINT")
            if g and me then
                local mine = false
                pcall(function()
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
                    pcall(function()
                        local m = services.ReplicatedStorage:FindFirstChild("MainEvent")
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
    if settings.Camlock.PredictionEnabled and not (settings.Sticky and settings.Sticky.Enabled) then
        local RootPart = Character:FindFirstChild("HumanoidRootPart")
        if RootPart then
            HitPosition = HitPosition + RootPart.Velocity * Vector3.new(settings.Camlock.PredictionX, settings.Camlock.PredictionY, settings.Camlock.PredictionZ)
        end
    end
    return HitPosition
end

local function _camGetBestTarget(excludePlayer, aliveOnly)
    local Closest = nil
    local Distance = settings.Camlock.FOVRadius > 0 and settings.Camlock.FOVRadius or math.huge
    local pClosest = nil
    local pDistance = settings.Camlock.FOVRadius > 0 and settings.Camlock.FOVRadius or math.huge
    local MousePosition = services.UIS:GetMouseLocation()
    for _, plr in ipairs(services.Players:GetPlayers()) do
        if plr ~= LocalPlayer and plr ~= excludePlayer and plr.Character and _tagOf(plr) ~= "whitelist" then
            local Character = plr.Character
            local HumanoidRootPart = Character:FindFirstChild("HumanoidRootPart")
            if HumanoidRootPart and aliveOnly then
                local hum = Character:FindFirstChildOfClass("Humanoid")
                if not hum or hum.Health <= 0 or _camIsKnocked(Character) then HumanoidRootPart = nil end
            end
            if HumanoidRootPart then
                local Position, OnScreen = camera:WorldToViewportPoint(HumanoidRootPart.Position)
                do
                    local skip = false
                    if settings.Camlock.Conditions.ForceField and Character:FindFirstChild("Forcefield") then skip = true end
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

local _camUpdate = CTN_NO_VIRTUALIZE(function()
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
    if settings.Sticky and settings.Sticky.Enabled then
        Smoothing = 1
    end
    local EasedSmoothing = services.TweenService:GetValue(Smoothing, Enum.EasingStyle[settings.Camlock.EasingStyle], Enum.EasingDirection[settings.Camlock.EasingDirection])
    camera.CFrame = camera.CFrame:Lerp(CFrame.new(camera.CFrame.Position, HitPosition), EasedSmoothing)
end)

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
    -- v157: Auto Target forces silent aim live while it hunts a selected player,
    -- regardless of Hold/Toggle mode or the bind - without this AT fired raw cursor
    -- shots that missed every orbit pass ("AT does nothing" bug)
    if state._atAimOn then return true end
    if not settings.Silent.Enabled then return false end
    if settings.Silent.Mode == "Always" then return true end
    return settings.Silent.Active == true
end

local function _aimPartOf(char)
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
end

local _wallParams = RaycastParams.new()
_wallParams.FilterType = Enum.RaycastFilterType.Exclude
_wallParams.RespectCanCollide = true
local function _silentWallClear(part)
    local origin = camera.CFrame.Position
    local ignore = { LocalPlayer.Character }
    for _, pl in ipairs(services.Players:GetPlayers()) do
        if pl.Character then table.insert(ignore, pl.Character) end
    end
    _wallParams.FilterDescendantsInstances = ignore
    return workspace:Raycast(origin, part.Position - origin, _wallParams) == nil
end

state._resolvePos = CTN_NO_VIRTUALIZE(function(root, fallback)
    if not root or not root.Parent then return fallback end
    local h = state.ResolverHist
    if not h then h = setmetatable({}, { __mode = "k" }) state.ResolverHist = h end
    local rec = h[root]
    if not rec then rec = { entries = {}, refresh = 0, scan = 0, pattern = nil } h[root] = rec end
    local nowT = os.clock()
    if nowT - rec.refresh >= settings.Resolver.Refresh then
        table.clear(rec.entries)
        rec.refresh = nowT
        rec.pattern = nil
    end
    local cur = root.Position
    local entries = rec.entries
    entries[#entries + 1] = cur
    if #entries > 80 then table.remove(entries, 1) end
    if #entries < 10 then return fallback end
    local tol = settings.Resolver.Forgiveness
    local voidDist = math.abs(cur.X) + math.abs(cur.Z)
    if voidDist < 8955 then tol = tol + 5 end
    local myChar = LocalPlayer.Character
    local myRoot = myChar and myChar:FindFirstChild("HumanoidRootPart")
    if myRoot then
        local pen = ((cur - myRoot.Position).Magnitude / 100) * 2
        tol = math.clamp(tol - pen, 1, 100)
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
    return rec.pattern or fallback
end)

local _strafeTarget = nil

local function _voidLike(part)
    -- v131: adaptive hidden detection - off-screen, behind camera, or far outside the normal Y band
    local okP, sp = pcall(function() return camera:WorldToScreenPoint(part.Position) end)
    if not okP or not sp then return true end
    if not sp.Z or sp.Z <= 0 then return true end
    return part.Position.Y < -50 or part.Position.Y > 400
end

local function _getTarget(fov, forceScan)
    local mpos = Vector2.new(mouse.X, mouse.Y)
    -- v150: Auto Target forces silent aim onto its target, cursor position is irrelevant
    if (settings.Strafe.Enabled or settings.AutoTarget.Enabled) and not forceScan and _strafeTarget then
        local schar = _strafeTarget and _strafeTarget.Character
        local shum = schar and schar:FindFirstChildOfClass("Humanoid")
        if shum and shum.Health > 0 and _tagOf(_strafeTarget) ~= "whitelist"
            and (not settings.Silent.Knock or not _checkKnock(schar)) then
            local spart = _aimPartOf(schar)
            if spart and ((not settings.Silent.Wall or _silentWallClear(spart)) or (settings.Silent.VoidTarget and _voidLike(spart))) then
                return spart
            end
        end
    end
    do
        if _Camlock.Active and _Camlock.Target and _Camlock.Target.Character then
            local cchar = _Camlock.Target.Character
            local chum = cchar:FindFirstChildOfClass("Humanoid")
            if chum and chum.Health > 0 and _tagOf(_Camlock.Target) ~= "whitelist"
                and (not settings.Silent.Knock or not _checkKnock(cchar)) then
                local cpart = _aimPartOf(cchar)
                if cpart and ((not settings.Silent.Wall or _silentWallClear(cpart)) or (settings.Silent.VoidTarget and _voidLike(cpart))) then
                    return cpart
                end
            end
        end
    end
    local best = nil
    local bestDist = fov or settings.Silent.FOV
    local pBest = nil
    local pBestDist = fov or settings.Silent.FOV
    local vBest, vBestDist = nil, fov or settings.Silent.FOV
    local pVBest, pVBestDist = nil, fov or settings.Silent.FOV
    local priOnly = settings.Silent.PriorityOnly
    local players = services.Players:GetPlayers()
    local hasPri = false
    if priOnly then
        for _, v in ipairs(players) do
            if v ~= LocalPlayer and _tagOf(v) == "priority" then hasPri = true break end
        end
    end
    local closestPartMode = (settings.Silent.AimPart == "Closest Part")
    for _, v in ipairs(players) do
        local tag = _tagOf(v)
        if tag ~= "whitelist" and (not hasPri or tag == "priority") and v ~= LocalPlayer and v.Character then
            local hum = v.Character:FindFirstChildOfClass("Humanoid")
            if hum and hum.Health > 0 and (not settings.Silent.Knock or not _checkKnock(v.Character)) then
                local useP = (tag == "priority")
                local lim = useP and pBestDist or bestDist
                local nearEnough = true
                if closestPartMode then
                    local hrp = v.Character:FindFirstChild("HumanoidRootPart")
                    if hrp then
                        local rpos, ron = camera:WorldToScreenPoint(hrp.Position)
                        if not ron or (Vector2.new(rpos.X, rpos.Y) - mpos).Magnitude > (lim + 160) then
                            nearEnough = false
                        end
                    end
                end
                if nearEnough then
                    local part = _aimPartOf(v.Character)
                    if part then
                        local pos, on = camera:WorldToScreenPoint(part.Position)
                        local vec = Vector2.new(pos.X, pos.Y)
                        local dist = (vec - mpos).Magnitude
                        local isVoid = settings.Silent.VoidTarget and _voidLike(part)
                        if on then
                            if dist < lim then
                                local good = not settings.Silent.Wall or _silentWallClear(part)
                                if good then
                                    if useP then pBestDist = dist pBest = part else bestDist = dist best = part end
                                end
                            end
                        elseif isVoid and dist < (useP and pVBestDist or vBestDist) then
                            if useP then pVBestDist = dist pVBest = part else vBestDist = dist vBest = part end
                        end
                    end
                end
            end
        end
    end
    if pBest then return pBest end
    if best then return best end
    if pVBest then return pVBest end
    return vBest
end

local function _strafePick(selRadius)
    local mpos = Vector2.new(mouse.X, mouse.Y)
    local best, bestDist = nil, selRadius or settings.Strafe.SelectRadius
    for _, v in ipairs(services.Players:GetPlayers()) do
        if v ~= LocalPlayer and _tagOf(v) ~= "whitelist" and v.Character then
            local ch = v.Character
            local hum = ch:FindFirstChildOfClass("Humanoid")
            local hrp = ch:FindFirstChild("HumanoidRootPart")
            if hum and hum.Health > 0 and hrp and not _checkKnock(ch) then
                local spos, on = camera:WorldToScreenPoint(hrp.Position)
                if on then
                    local d = (Vector2.new(spos.X, spos.Y) - mpos).Magnitude
                    if d < bestDist then best = v bestDist = d end
                end
            end
        end
    end
    return best
end

local _trackRoot, _trackPos, _trackTime, _trackVel = nil, nil, 0, Vector3.new()
local function _silentTrackReset(root)
    _trackRoot = root
    _trackPos = root.Position
    _trackTime = os.clock()
    _trackVel = root.Velocity
    if _trackVel.Magnitude > 600 then _trackVel = _trackVel.Unit * 600 end
    if _trackVel.X ~= _trackVel.X then _trackVel = Vector3.new() end
end
local _silentTrack = CTN_NO_VIRTUALIZE(function()
    local root = _trackRoot
    if not root or not root.Parent then _trackRoot = nil return end
    local now = os.clock()
    local dt = now - _trackTime
    if dt >= 0.05 then
        local mv = (root.Position - _trackPos) / dt
        if mv.Magnitude > 600 then mv = mv.Unit * 600 end
        _trackVel = _trackVel + (mv - _trackVel) * math.clamp(dt * 8, 0.2, 1)
        _trackPos = root.Position
        _trackTime = now
    end
    if settings.Resolver.Enabled then
        pcall(state._resolvePos, root, root.Position)
    end
end)

local _pingTable = {
    { 200, 300, 0.18742 }, { 180, 195, 0.16779 }, { 140, 180, 0.16 }, { 110, 140, 0.15934 },
    { 105, 110, 0.138 }, { 90, 105, 0.136 }, { 80, 90, 0.134 }, { 70, 80, 0.131 },
    { 60, 70, 0.1229 }, { 50, 60, 0.1225 }, { 0, 50, 0.1256 },
}
local function _silentPrediction()
    if not settings.Silent.AutoPrediction then return settings.Silent.Prediction end
    local ok, ping = pcall(function()
        return services.Stats.Network.ServerStatsItem["Data Ping"]:GetValue()
    end)
    if not ok or type(ping) ~= "number" then return settings.Silent.Prediction end
    for _, e in ipairs(_pingTable) do
        if ping >= e[1] and ping < e[2] then return e[3] end
    end
    return 0.1256
end

local _aimCache, _aimPartCache, _aimCacheTime = nil, nil, 0
local _silentAimData; _silentAimData = CTN_NO_VIRTUALIZE(function()
    local now = os.clock()
    if (now - _aimCacheTime) < 0.025 and (not _aimPartCache or _aimPartCache.Parent) then
        return _aimCache, _aimPartCache
    end
    local pos, tgtPart = nil, nil
    pcall(function()
        local target = _getTarget()
        if not target or not target.Parent then return end
        tgtPart = target
        local pred = _silentPrediction()
        if pred ~= 0 then
            local tchar = target.Parent
            local troot = (tchar and tchar:FindFirstChild("HumanoidRootPart")) or target
            if troot ~= _trackRoot then _silentTrackReset(troot) end
            local vel = _trackVel
            if vel.X ~= vel.X or vel.Y ~= vel.Y or vel.Z ~= vel.Z then vel = Vector3.new() end
            local lead = pred
            if settings.Silent.FastLead then
                -- v131: adaptive lead - scales continuously with the selected target's speed
                lead = pred * (1 + math.min(vel.Magnitude, 600) / 200)
            elseif vel.Magnitude > 90 then
                -- v130: mild built-in lead so plain silent still registers fast movers
                lead = pred * math.min(1 + (vel.Magnitude - 90) / 150, 1.6)
            end
            -- v130: adaptive vertical lead - none while grounded, tight while airborne
            local yDamp = (math.abs(vel.Y) < 5) and 0 or 0.15
            local leadVel = Vector3.new(vel.X, vel.Y * yDamp, vel.Z)
            pos = target.Position + leadVel * lead
        else
            pos = target.Position
        end
        if settings.Resolver.Enabled then
            local tchar = target.Parent
            local troot = (tchar and tchar:FindFirstChild("HumanoidRootPart")) or target
            if troot ~= _trackRoot then _silentTrackReset(troot) end
            local vel = _trackVel
            if vel.X ~= vel.X or vel.Y ~= vel.Y or vel.Z ~= vel.Z then vel = Vector3.new() end
            local okR, resolved = pcall(state._resolvePos, troot, target.Position)
            if okR and resolved then
                local leadR = pred
                if settings.Silent.FastLead then
                    leadR = pred * (1 + math.min(vel.Magnitude, 600) / 200)
                elseif vel.Magnitude > 90 then
                    leadR = pred * math.min(1 + (vel.Magnitude - 90) / 150, 1.6)
                end
                local yDampR = (math.abs(vel.Y) < 5) and 0 or 0.15
                local leadVelR = Vector3.new(vel.X, vel.Y * yDampR, vel.Z)
                pos = resolved + leadVelR * leadR
            end
        end
    end)
    if pos and (pos.X ~= pos.X or pos.Y ~= pos.Y or pos.Z ~= pos.Z) then pos = nil tgtPart = nil end
    _aimCache = pos
    _aimPartCache = tgtPart
    _aimCacheTime = now
    return pos, tgtPart
end)
local function _silentAimPos()
    local pos = _silentAimData()
    return pos
end

local _gh, _old
local _ok, _res = pcall(function()
    return require(services.ReplicatedStorage.Modules.GunHandler)
end)
if _ok then
    _gh = _res
    _old = _gh.getAim
    _gh.getAim = CTN_NO_VIRTUALIZE(function(origin, maxDist)
        -- v156: pass through untouched after eject - a stale hook layer broke all shooting
        if state._killed or (type(getgenv) == "function" and getgenv().VAVILON_DEAD) then return _old(origin, maxDist) end
        if _silentOn() then
            local okAim, sdir, sdist = pcall(function()
                local aimPos = _silentAimPos()
                if not aimPos then return nil end
                local off = aimPos - origin
                local mag = off.Magnitude
                if mag < 1 or mag ~= mag then return nil end
                local dir = off.Unit
                if dir.X ~= dir.X or dir.Y ~= dir.Y or dir.Z ~= dir.Z then return nil end
                return _avoidWhitelist(origin, dir, maxDist or 200), math.min(mag, maxDist or 200)
            end)
            if okAim and sdir and sdist and sdir.X == sdir.X and sdist == sdist then return sdir, sdist end
        end
        local fdir, fdist = _old(origin, maxDist)
        if fdir then
            fdir = _avoidWhitelist(origin, fdir, fdist)
        end
        return fdir, fdist
    end)
end

local _namecallOk = false
task.spawn(CTN_NO_VIRTUALIZE(function()
    local _mainEvent = services.ReplicatedStorage:FindFirstChild("MainEvent")
        or services.ReplicatedStorage:WaitForChild("MainEvent", 15)
    if not (_mainEvent and type(hookmetamethod) == "function" and type(newcclosure) == "function") then return end
    local _unpack = unpack or table.unpack
    -- v249: SKIN REMOTE WATCH - clicking a locked skin with the lock hidden
    -- still does not equip, so the click is validated either by a remote call
    -- or by client-side logic. This extends the ONE existing namecall hook
    -- (no second hook layer - the storm lesson) to log every FireServer or
    -- InvokeServer on remote objects: rate limited, deduped per remote and
    -- first argument, hard capped; getgenv().VAVILON_SKINWATCH(true) re-arms.
    local _remOn = true
    local _remCount = 0
    local _remLast = 0
    local _remSeen = {}
    local function _remDump(args)
        local s = ""
        for i = 1, math.min(#args, 4) do
            local a = args[i]
            local t = type(a)
            local piece
            if t == "string" then piece = string.sub(a, 1, 60)
            elseif t == "number" or t == "boolean" then piece = tostring(a)
            else piece = "<" .. t .. ">" end
            s = s .. (i > 1 and " | " or "") .. piece
        end
        if #args > 4 then s = s .. " | +" .. tostring(#args - 4) end
        return s
    end
    local function _remLog(mth, target, args)
        local now = os.clock()
        if now - _remLast < 0.1 then return end
        _remLast = now
        _remCount = _remCount + 1
        if _remCount > 200 then
            _remOn = false
            pcall(print, "[Vavilon] SkinRemote watch cap reached - watch off, getgenv dot VAVILON_SKINWATCH true re-arms")
            return
        end
        local okN, fp = pcall(function() return target:GetFullName() end)
        if not okN then fp = tostring(target) end
        local sig = mth .. "|" .. fp .. "|" .. tostring(args[1])
        local seen = _remSeen[sig] or 0
        if seen >= 8 then return end
        _remSeen[sig] = seen + 1
        pcall(print, "[Vavilon] SkinRemote [" .. mth .. "] " .. fp .. " args: " .. _remDump(args))
    end
    local _namecall
    local _ncWrap = newcclosure(function(self, ...)
        local _mth = getnamecallmethod()
        if self == _mainEvent then
            -- v207 (LuaProtect): the MainEvent branch keeps its checks; the
            -- common path (any non-MainEvent namecall) is one method compare
            -- plus the v249 watch guard below
            if state._killed or (type(getgenv) == "function" and getgenv().VAVILON_DEAD) or _mth ~= "FireServer" then return _namecall(self, ...) end
            local args = { ... }
            if (args[1] == "UpdateMousePos" or args[1] == "UpdateMousePosUnscoped") and _silentOn() then
                local npos = _silentAimPos()
                if npos then args[2] = npos end
            end
            -- v249: the equip may ride MainEvent - log it too (minus mouse-pos spam)
            if _remOn and args[1] ~= "UpdateMousePos" and args[1] ~= "UpdateMousePosUnscoped" then
                _remLog("FireServer", self, args)
            end
            return _namecall(self, _unpack(args))
        end
        -- v249: skin remote watch on every other remote object
        if _remOn and (_mth == "FireServer" or _mth == "InvokeServer") then
            local okC, isR = pcall(function() return self:IsA("RemoteEvent") or self:IsA("RemoteFunction") or self:IsA("UnreliableRemoteEvent") end)
            if okC and isR then
                local args = { ... }
                if args[1] ~= "UpdateMousePos" and args[1] ~= "UpdateMousePosUnscoped" then
                    _remLog(_mth, self, args)
                end
            end
        end
        return _namecall(self, ...)
    end)
    _namecall = hookmetamethod(game, "__namecall", _ncWrap)
    -- v249: manual watch toggle (also re-arms after the cap)
    if type(getgenv) == "function" then
        getgenv().VAVILON_SKINWATCH = function(on)
            _remOn = (on ~= false)
            _remCount = 0
            pcall(print, "[Vavilon] SkinRemote watch " .. (_remOn and "ON" or "OFF"))
        end
        -- v258: state getter so the repeating equip probes can report the
        -- watch state (on flag + how many remote calls were logged)
        getgenv().VAVILON_SKINWATCH_STATE = function()
            return _remOn, _remCount
        end
    end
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
end))

local _mouseHitOk = false
task.spawn(CTN_NO_VIRTUALIZE(function()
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
                if state._killed or (type(getgenv) == "function" and getgenv().VAVILON_DEAD) then return _oldIndex(t, k) end
                if settings.Silent.Enabled and _silentOn() then
                    local pos, part = _silentAimData()
                    if part and part.Parent then
                        if k == "Target" then return part end
                        if pos and pos.X == pos.X then return CFrame.new(pos) end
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
    if okH then _mouseHitOk = true end
end))

local _spreadLib, _originalRoll
pcall(function()
    local gunHandlerScript = services.ReplicatedStorage:WaitForChild("Modules", 15):WaitForChild("GunHandler", 15)
    _spreadLib = require(gunHandlerScript:WaitForChild("Spread", 15))
end)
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
end))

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
Instance.new("UICorner", _bgFrame).CornerRadius = UDim.new(0, 12)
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

local _sidebar = Instance.new("Frame")
_sidebar.Name = "_sidebar"
_sidebar.Size = UDim2.new(0, 205, 1, 0)
_sidebar.BackgroundColor3 = themes["Dark"].Sidebar
_sidebar.BorderSizePixel = 0
_sidebar.Parent = _main
Instance.new("UICorner", _sidebar).CornerRadius = UDim.new(0, 12)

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

-- v201: slow breathing pulse on the logo glows (staggered periods)
pcall(function()
    services.TweenService:Create(_logoGlow, TweenInfo.new(2.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { BackgroundTransparency = 0.9 }):Play()
    services.TweenService:Create(_logoGlow2, TweenInfo.new(3.4, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { BackgroundTransparency = 0.9 }):Play()
    services.TweenService:Create(_logoGlow3, TweenInfo.new(4.2, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { BackgroundTransparency = 0.94 }):Play()
end)

local _title = Instance.new("TextLabel")
_title.Size = UDim2.new(1, -84, 0, 40)
_title.Position = UDim2.new(0, 16, 0, 8)
_title.BackgroundTransparency = 1
_title.Text = "Vavilon"
_title.TextColor3 = themes["Dark"].Text
_title.TextXAlignment = Enum.TextXAlignment.Left
_title.TextYAlignment = Enum.TextYAlignment.Center
_title.Font = Enum.Font.GothamBold
_title.TextSize = 20
_title.ZIndex = 5
_title.Parent = _sidebar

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
_brandTag.Size = UDim2.new(1, -24, 0, 14)
_brandTag.Position = UDim2.new(0, 16, 0, 46)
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
_pageHolder.Size = UDim2.new(1, -30, 1, -68)
_pageHolder.Position = UDim2.new(0, 15, 0, 56)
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
_statsLine.Parent = _main
table.insert(state.Elements, { type = "text", label = _statsLine })
state._statsLineRef = _statsLine
do
    local _stFrames, _stLast = 0, os.clock()
    table.insert(state.Connections, services.RunService.Heartbeat:Connect(CTN_NO_VIRTUALIZE(function()
        _stFrames = _stFrames + 1
        local nowS = os.clock()
        if nowS - _stLast >= 0.5 then
            local fps = math.floor(_stFrames / (nowS - _stLast) + 0.5)
            _stFrames = 0
            _stLast = nowS
            local pingTxt = "--"
            pcall(function()
                local ms = LocalPlayer:GetNetworkPing() * 1000
                pingTxt = tostring(math.floor(ms + 0.5)) .. "ms"
            end)
            pcall(function() _statsLine.Text = "FPS " .. tostring(fps) .. "   PING " .. pingTxt end)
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
        local _stE = type(getgenv) == "function" and getgenv().VAVILON_STORM or nil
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
    container.BackgroundColor3 = val and themes[state.Current].Accent or Color3.fromRGB(82, 82, 94)
    container.BackgroundTransparency = val and 0 or 0.35
    container.BorderSizePixel = 0
    container.Parent = row
    Instance.new("UICorner", container).CornerRadius = UDim.new(1, 0)
    -- v201: accent ring around the switch (bright when ON, faint when OFF)
    local cstroke = Instance.new("UIStroke")
    cstroke.Color = themes[state.Current].Accent
    cstroke.Thickness = 1
    cstroke.Transparency = val and 0.2 or 0.8
    cstroke.Parent = container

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
            BackgroundTransparency = t and 0 or 0.35
        }):Play()
        services.TweenService:Create(thumb, TweenInfo.new(0.2), {
            Position = t and UDim2.new(1, -21, 0.5, -9) or UDim2.new(0, 3, 0.5, -9)
        }):Play()
        pcall(function() services.TweenService:Create(cstroke, TweenInfo.new(0.2), { Transparency = t and 0.2 or 0.8 }):Play() end)
    end

    local function toggle()
        val = not val
        element.isOn = val
        state.Values[key] = val
        _playClick()
        anim(val)
        -- v201: thumb pop + toast feedback
        pcall(function()
            services.TweenService:Create(thumb, TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = UDim2.new(0, 21, 0, 21) }):Play()
            task.delay(0.08, function()
                pcall(function()
                    services.TweenService:Create(thumb, TweenInfo.new(0.16, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = UDim2.new(0, 18, 0, 18) }):Play()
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
    thumb.InputBegan:Connect(function(input)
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
    pop.Position = UDim2.new(0, anchorBtn.AbsolutePosition.X - _main.AbsolutePosition.X + anchorBtn.AbsoluteSize.X - 110, 0, anchorBtn.AbsolutePosition.Y - _main.AbsolutePosition.Y + anchorBtn.AbsoluteSize.Y + 2)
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
    local _stMm = type(getgenv) == "function" and getgenv().VAVILON_STORM or nil
    if not (_stMm and os.clock() < (_stMm.t or 0)) then
        local lbls = {}
        for _, c in ipairs(pop:GetChildren()) do
            if c:IsA("TextButton") then table.insert(lbls, c) end
        end
        for _, b in ipairs(lbls) do b.TextTransparency = 1 end
        for i, b in ipairs(lbls) do
            services.TweenService:Create(b, TweenInfo.new(0.14 + i * 0.02, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { TextTransparency = 0 }):Play()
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
    { label = "Spam Stomp", tab = "Rage", words = "spam stomp finish body" },
    { label = "Rapid Fire", tab = "Rage", words = "rapid fire fire rate" },
    { label = "Resolver", tab = "Rage", words = "resolver forgiveness desync" },
    { label = "Auto Armor", tab = "Shop", words = "auto armor buy shop" },
    { label = "Auto Buy (after death)", tab = "Shop", words = "auto buy guns ammo shop after death" },
    { label = "ESP", tab = "Misc", words = "esp box name health armor distance tracer drawing wallhack chams" },
    { label = "Speed / Jump / Spider", tab = "Misc", words = "speed jump spider walkspeed jumppower speedhack hack" },
    { label = "No Clip", tab = "Misc", words = "noclip no clip through walls noclipping" },
    { label = "Anti Stomp", tab = "Misc", words = "anti stomp protect reset" },
    { label = "Hit Sounds", tab = "Visuals", words = "hit sound bubble volume" },
    { label = "Hit Effect", tab = "Visuals", words = "hit effect color time" },
    { label = "World Visuals", tab = "Visuals", words = "fullbright no shadows ambient saturation" },
    { label = "Sky / Fog", tab = "SkyBox", words = "sky fog contrast atmosphere" },
    { label = "Whitelist / Priority", tab = "Whitelist", words = "whitelist priority players ignore" },
    { label = "Avatar (Headless / Korblox)", tab = "Avatar", words = "headless korblox avatar leg" },
    { label = "Skin Changer", tab = "Skin Changer", words = "skin changer weapon guns" },
    { label = "Theme", tab = "Theme", words = "theme accent color interface background" },
    { label = "Menu Keybind", tab = "Settings", words = "menu keybind key ui sound" },
    { label = "Configs", tab = "Configs", words = "config save load delete setup" },
    { label = "Session Dashboard", tab = "Session", words = "session stats fps ping uptime stomps log" },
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
    box.Parent = pop
    Instance.new("UICorner", box).CornerRadius = UDim.new(0, 8)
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
        local _stR = type(getgenv) == "function" and getgenv().VAVILON_STORM or nil
        if _stR and os.clock() < (_stR.t or 0) then return end
        for _, c in ipairs(sf:GetChildren()) do
            if c:IsA("TextButton") or c:IsA("TextLabel") then c:Destroy() end
        end
        q = string.lower(tostring(q or ""))
        local n = 0
        for _, e in ipairs(_SEARCH_INDEX) do
            local hay = string.lower(e.label .. " " .. e.tab .. " " .. (e.words or ""))
            if q == "" or string.find(hay, q, 1, true) then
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
                n = n + 1
                if n >= 14 then break end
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
    state._searchPanel = pop
    pcall(_render, "")
    -- v201-style fade-in
    pcall(function()
        pop.BackgroundTransparency = 1
        services.TweenService:Create(pop, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 0 }):Play()
        services.TweenService:Create(pst, TweenInfo.new(0.16), { Transparency = 0.5 }):Play()
    end)
end

-- ---------------------------- sidebar top buttons
do
    local sb = Instance.new("ImageButton")
    sb.Name = "_searchBtn"
    sb.Size = UDim2.new(0, 26, 0, 26)
    sb.Position = UDim2.new(1, -36, 0, 12)
    sb.BackgroundTransparency = 1
    sb.Image = "rbxassetid://10734943674"
    sb.ImageColor3 = themes["Dark"].Text
    sb.AutoButtonColor = true
    sb.ZIndex = 6
    sb.Parent = _sidebar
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
    hud.AutomaticSize = Enum.AutomaticSize.Y
    hud.Size = UDim2.new(0, 148, 0, 0)
    hud.Position = UDim2.new(1, -160, 0, 110)
    hud.BackgroundColor3 = Color3.fromRGB(18, 18, 24)
    hud.BackgroundTransparency = 0.25
    hud.BorderSizePixel = 0
    hud.ZIndex = 40
    hud.Parent = ScreenGui
    Instance.new("UICorner", hud).CornerRadius = UDim.new(0, 10)
    local hudSt = Instance.new("UIStroke")
    hudSt.Color = themes["Dark"].Stroke
    hudSt.Transparency = 0.5
    hudSt.Parent = hud
    local hudList = Instance.new("UIListLayout")
    hudList.Padding = UDim.new(0, 2)
    hudList.SortOrder = Enum.SortOrder.LayoutOrder
    hudList.Parent = hud
    local hudPad = Instance.new("UIPadding")
    hudPad.PaddingTop = UDim.new(0, 6)
    hudPad.PaddingBottom = UDim.new(0, 8)
    hudPad.PaddingLeft = UDim.new(0, 10)
    hudPad.PaddingRight = UDim.new(0, 10)
    hudPad.Parent = hud
    local hudTitle = Instance.new("TextLabel")
    hudTitle.Size = UDim2.new(1, 0, 0, 14)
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
        r.Size = UDim2.new(1, 0, 0, 15)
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
            if not always then
                r.Visible = (settings.Misc.KeybindsHUDActive == false) or act
            end
            if not r.Visible then return end
            r.Text = label .. "  [" .. tostring(btxt) .. "]"
            r.TextColor3 = act and themes[state.Current].Accent or Color3.fromRGB(158, 158, 168)
        end
    end
    _hudRow(1, "Silent", function() return settings.Silent.Bind end, function() return settings.Silent.Enabled end)
    _hudRow(2, "Speed", function() return settings.Speed.Bind end, function() return settings.Speed.Enabled and settings.Speed.Active end)
    _hudRow(3, "Jump", function() return settings.Jump.Bind end, function() return settings.Jump.Enabled and settings.Jump.Active end)
    _hudRow(4, "Spider", function() return settings.Spider.Bind end, function() return settings.Spider.Enabled and settings.Spider.Active end)
    _hudRow(5, "NoClip", function() return settings.Misc.NoClipBind end, function() return settings.Misc.NoClip and settings.Misc.NoClipActive end)
    _hudRow(6, "Menu", function() return settings.MenuKey end, nil, true)

    -- v205: sidebar quick-bar chips removed by request (toggle via tabs / keybinds only)

    -- shared 4Hz refresher for HUD rows + visibility
    local _hudNext = 0
    table.insert(state.Connections, services.RunService.Heartbeat:Connect(CTN_NO_VIRTUALIZE(function()
        local nowH = os.clock()
        if nowH < _hudNext then return end
        _hudNext = nowH + 0.25
        pcall(function()
            hud.Visible = settings.Misc.KeybindsHUD ~= false
            if hud.Visible then
                -- v207: configurable panel opacity (0 = solid, 0.9 = almost invisible)
                local _tr = tonumber(settings.Misc.KeybindsHUDTransparency)
                if _tr then
                    _tr = math.clamp(_tr, 0, 0.9)
                    hud.BackgroundTransparency = _tr
                    pcall(function() hudSt.Transparency = math.clamp(0.5 + _tr, 0, 1) end)
                end
                for _, fn in ipairs(hudRows) do pcall(fn) end
            end
        end)
    end)))
end

local _spectate = { player = nil, conn = nil, apply = nil }

local function _spectateStop()
    if _spectate.conn then pcall(function() _spectate.conn:Disconnect() end) _spectate.conn = nil end
    _spectate.player = nil
    _spectate.apply = nil
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if hum and workspace.CurrentCamera then workspace.CurrentCamera.CameraSubject = hum end
    pcall(function() if state._spectateBtn then state._spectateBtn.Text = "Spectate" end end)
end

local function _spectateStart(plr)
    _spectateStop()
    if not plr or plr == LocalPlayer then return end
    _spectate.player = plr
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
    Instance.new("UICorner", box).CornerRadius = UDim.new(0, 4)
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
    local markLbl = Instance.new("TextLabel")
    markLbl.Size = UDim2.new(1, 0, 1, 0)
    markLbl.BackgroundTransparency = 1
    markLbl.Text = "✓"
    markLbl.TextColor3 = Color3.fromRGB(15, 15, 18)
    markLbl.TextSize = 18
    markLbl.Font = Enum.Font.SourceSansBold
    markLbl.TextXAlignment = Enum.TextXAlignment.Center
    markLbl.TextYAlignment = Enum.TextYAlignment.Center
    markLbl.ZIndex = 4
    markLbl.Parent = mark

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
    thumb.InputBegan:Connect(state._sfy(startDragging))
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
        state._ripple(main)
        scroll.Visible = not scroll.Visible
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
    return row
end

local _keybindCapture = false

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
    btn.Text = def
    btn.TextColor3 = themes[state.Current].Text
    btn.Font = Enum.Font.GothamBold
    btn.TextSize = 13
    btn.Parent = row
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)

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
        if input.UserInputType ~= Enum.UserInputType.Keyboard then return end
        if input.KeyCode == Enum.KeyCode.Escape then
            _stopBinding()
            btn.Text = def
        elseif not gpe then
            btn.Text = input.KeyCode.Name
            _stopBinding()
            if cb then cb(input.KeyCode.Name) end
        end
    end)
    return row
end

local function _makeText(parent, y, text, height)
    if text:find("━━━", 1, true) == 1 then
        local clean = text:gsub("━", ""):gsub("^%s+", ""):gsub("%s+$", "")
        local hdr = Instance.new("TextLabel")
        hdr.Name = "_vSecHdr"
        hdr.Size = UDim2.new(1, -20, 0, 20)
        hdr.Position = UDim2.new(0, 10, 0, y)
        hdr.BackgroundTransparency = 1
        hdr.Text = clean
        hdr.TextColor3 = themes[state.Current].Text
        hdr.TextSize = 14
        hdr.Font = Enum.Font.GothamBold
        hdr.TextXAlignment = Enum.TextXAlignment.Left
        hdr.Parent = parent
        table.insert(state.Elements, { type = "text", label = hdr })
        local line = Instance.new("Frame")
        line.Name = "_vSecLine"
        line.Size = UDim2.new(1, -20, 0, 1)
        line.Position = UDim2.new(0, 10, 0, y + 24)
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
    box.Parent = parent
    table.insert(state.Elements, { type = "text", label = box })
    Instance.new("UICorner", box).CornerRadius = UDim.new(0, 8)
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
                else
                    state.PlayerTags[v.UserId] = "priority"
                end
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
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)
    table.insert(state.Elements, { type = "button", btn = btn })
    btn.MouseButton1Click:Connect(function()
        _playClick()
        if cb then cb() end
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
    nameBox.ZIndex = 31
    nameBox.Parent = pop
    Instance.new("UICorner", nameBox).CornerRadius = UDim.new(0, 6)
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
    manualBox.ZIndex = 31
    manualBox.Parent = pop
    Instance.new("UICorner", manualBox).CornerRadius = UDim.new(0, 6)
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

local _applyTheme, _applySky, _customSky, _fovCircle, _camCircle, _updateFovCircle, _skyStash, _applyBackground, _bgGradTween, _vis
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


local _fcR, _fcC, _ccR, _ccC
_updateFovCircle = CTN_NO_VIRTUALIZE(function()
    local visible = settings.Silent.Enabled and settings.Silent.ShowCircle and (settings.Silent.Mode == "Always" or settings.Silent.Active)
    local camVisible = settings.Camlock.Enabled and settings.Camlock.ShowCircle and settings.Camlock.FOVRadius > 0
    if not visible and not camVisible and not (_fovCircle and _fovCircle.Visible) and not (_camCircle and _camCircle.Visible) then
        return
    end
    pcall(function()
        if visible then
            if not _fovCircle then _fovCircle = _makeFrameCircle() _fcR = nil _fcC = nil end
            if not _fovCircle.Visible then _fovCircle.Visible = true end
            local r = math.min(settings.Silent.FOV, 900)
            if _fcR ~= r then _fcR = r _fovCircle.Radius = r end
            local col = settings.ESP.Color
            if _fcC ~= col then _fcC = col _fovCircle.Color = col end
            local m = services.UIS:GetMouseLocation()
            local gi = services.GuiService:GetGuiInset()
            _fovCircle.Position = Vector2.new(m.X - gi.X, m.Y - gi.Y)
        elseif _fovCircle and _fovCircle.Visible then
            _fovCircle.Visible = false
        end
        if camVisible then
            if not _camCircle then _camCircle = _makeFrameCircle() _ccR = nil _ccC = nil end
            if not _camCircle.Visible then _camCircle.Visible = true end
            local r2 = math.min(settings.Camlock.FOVRadius, 900)
            if _ccR ~= r2 then _ccR = r2 _camCircle.Radius = r2 end
            local col2 = Color3.fromRGB(255, 170, 80)
            if _ccC ~= col2 then _ccC = col2 _camCircle.Color = col2 end
            local m2 = services.UIS:GetMouseLocation()
            local gi2 = services.GuiService:GetGuiInset()
            _camCircle.Position = Vector2.new(m2.X - gi2.X, m2.Y - gi2.Y)
        elseif _camCircle and _camCircle.Visible then
            _camCircle.Visible = false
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
    print("[Vavilon] Probe " .. label .. ": " .. #lines .. " players (alive=" .. alive .. " knocked=" .. knocked .. " stripped=" .. stripped .. ")")
    -- v194: brief mode - bisect probes inside eject; header only, no 18 lines
    if not brief then
        for _, l in ipairs(lines) do print("[Vavilon] P " .. l) end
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
                print("[Vavilon] LogErr: " .. e.message:sub(1, 200))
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
    do
        -- v198: stay silent while a C stack overflow storm is active
        local _stE = type(getgenv) == "function" and getgenv().VAVILON_STORM or nil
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
            print("[Vavilon] DESYNC: " .. missing .. "/" .. others .. " players lost their HumanoidRootPart locally - their characters stopped streaming. Shots may not register; only a rejoin restores it.")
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
    if _n > 0 then print("[Vavilon] Eject: CoreGui sweep removed " .. _n .. " leftover gui(s) (" .. tostring(tag) .. ")") end
end
local function _killAll()
    local _okEj, _errEj = pcall(function()
        -- v167: report the TRUE pre-eject feature state first (the old diag line
        -- printed AFTER the resets, so silent/speed/esp always showed false)
        print("[Vavilon] Eject: state silent=" .. tostring(settings.Silent.Enabled) .. "/" .. tostring(settings.Silent.Active) .. " speed=" .. tostring(settings.Speed.Enabled) .. " esp=" .. tostring(settings.ESP.Enabled) .. " camlock=" .. tostring(_Camlock.Target ~= nil) .. " antistomp=" .. tostring(settings.AntiStomp.Enabled) .. " autoTarget=" .. tostring(settings.AutoTarget.Enabled) .. " stompsFired=" .. tostring(state._stompFires or 0) .. " shopTps=" .. tostring(state._shopTps or 0))
        -- v175: the old cleanup destroyed the fake char WITHOUT restoring
        -- LocalPlayer.Character - the pointer stayed on the destroyed model, so
        -- every script reading LocalPlayer.Character kept erroring after eject
        -- (the same Framework error-storm chain documented in v162/v169: nearby
        -- ragdolls mangle into "plasticine" and skins fall back to default blocky
        -- while fresh joiners load normally). Repoint to the real body first.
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
                        print("[Vavilon] Eject: fake char cleared, character repointed")
                    else
                        print("[Vavilon] Eject: fake char cleared, real body not found")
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
        settings.Avatar.Headless = false
        settings.Avatar.Korblox = false
        settings.Avatar.NoAccessories = false
        if LocalPlayer.Character then
            pcall(function()
                local head = LocalPlayer.Character:FindFirstChild("Head")
                local face = LocalPlayer.Character:FindFirstChild("Face")
                if head then head.Transparency = 0 end
                if face then face.Transparency = 0 end
            end)
            -- v152: bring hidden accessories (hair/hats) back on eject
            state._accSetHidden(LocalPlayer.Character, false)
        end
        _camDisable()
        if _Camlock.Connection then pcall(function() _Camlock.Connection:Disconnect() end) _Camlock.Connection = nil end
        settings.Silent.ShowCircle = false
        if _fovCircle then pcall(function() _fovCircle.Visible = false end) _fovCircle = nil end
        if _camCircle then pcall(function() _camCircle.Visible = false end) _camCircle = nil end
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
        -- v223: kill the skin engine FIRST - after eject nothing may re-apply
        -- a skin (untracked ChildAdded watchers used to re-skin fresh tools)
        state._skinKilled = true
        if shared.VavilonSkinReset then
            pcall(shared.VavilonSkinReset)
            task.delay(0.25, function() pcall(shared.VavilonSkinReset) end)
        end
        -- v148/v159/v174: restore ONLY players we actually modified, and ONLY when
        -- the body is STABLE (state._hbStable). The old eject path Size-wrote every
        -- cached body at once - including ones mid-ragdoll (just thrown/knocked,
        -- K.O not replicated yet) - which mangled the ragdoll into "plasticine".
        -- Stable bodies restore immediately; unstable ones get their outline
        -- removed now and a re-checked delayed restore instead (never writing into
        -- a moving ragdoll; knocked bodies are skipped - the v173 loop already
        -- restored them at knock time).
        pcall(function() state._releaseGrabs() end)
        local _hbRestored, _hbSkipped, _hbDeferred = 0, 0, 0
        local function _ejRestore(root2, c2)
            root2.Size = c2.ors or Vector3.new(2, 2, 1)
            root2.Transparency = 1
            root2.Material = Enum.Material.Plastic
            root2.CanCollide = (c2.occ ~= nil) and c2.occ or true
            root2.CanQuery = true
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
                            pcall(function()
                                local ol = root:FindFirstChild("_vavilonOutline")
                                if ol then ol:Destroy() end
                            end)
                            task.spawn(function()
                                for _i = 1, 6 do
                                    task.wait(2)
                                    local ch2 = pl.Character
                                    local rt2 = ch2 and ch2:FindFirstChild("HumanoidRootPart")
                                    if not (ch2 and rt2) then return end
                                    local be2 = ch2:FindFirstChild("BodyEffects")
                                    local ko2 = be2 and (be2:FindFirstChild("K.O") or be2:FindFirstChild("KO"))
                                    if ko2 and ko2.Value then _hbSkipped = _hbSkipped + 1 return end
                                    if state._hbStable and state._hbStable(pl, rt2) then
                                        _hbRestored = _hbRestored + 1
                                        pcall(function() _ejRestore(rt2, c) end)
                                        return
                                    end
                                end
                            end)
                        end
                    end
                end)
            end
        end
        print("[Vavilon] Eject: hitbox restored " .. _hbRestored .. ", knocked skipped " .. _hbSkipped .. ", deferred " .. _hbDeferred)
        -- v177: capture the break moment - positions + first storm errors
        pcall(function() state._diagProbe("eject") end)
        task.delay(3, function() pcall(function() state._diagProbe("eject+3s") end) end)

        -- v166: one-time eject diagnostics for the plasticine hunt
        print("[Vavilon] Eject: diag silent=" .. tostring(settings.Silent.Enabled) .. "/" .. tostring(settings.Silent.Active) .. " namecallHook=" .. tostring(_namecallOk) .. " mouseIndexHook=" .. tostring(_mouseHitOk) .. " spreadHook=" .. tostring(_spreadLib ~= nil and _originalRoll ~= nil))
        if LocalPlayer.Character then
            local char = LocalPlayer.Character
            local head = char:FindFirstChild("Head")
            local face = char:FindFirstChild("Face")
            if head then head.Transparency = 0 end
            if face then face.Transparency = 0 end
            -- v126: Korblox hides the RIGHT leg, so restore the RIGHT leg (from cache values)
            for _, pn in ipairs({ "RightUpperLeg", "RightLowerLeg", "RightFoot" }) do
                local part = char:FindFirstChild(pn)
                if part then
                    local kc = state.KorbloxCache[part]
                    if kc then
                        pcall(function() part.Material = kc.mat end)
                        pcall(function() part.Color = kc.col end)
                    end
                    pcall(function() part.Transparency = (kc and kc.tr) or 0 end)
                end
            end
            state.KorbloxCache = setmetatable({}, { __mode = "k" })
        end
        -- v152: bring hidden accessories back (v171: the old call read an undefined
        -- global char - always nil - so hidden accessories silently stayed hidden)
        if LocalPlayer.Character then state._accSetHidden(LocalPlayer.Character, false) end
        state._diagProbe("eject+b1", true)
        if _hoverSound then pcall(function() _hoverSound:Destroy() end) end
        if _clickSound then pcall(function() _clickSound:Destroy() end) end
        if _vis and _vis.cleanupAll then pcall(_vis.cleanupAll) end
        state._diagProbe("eject+b2", true)
    end)
    -- v174: the old silent pcall could swallow an error BEFORE the hitbox
    -- restore, leaving every body expanded after eject - report it instead
    if not _okEj then print("[Vavilon] Eject: cleanup error: " .. tostring(_errEj)) end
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
    state.HitboxCache = setmetatable({}, { __mode = "k" })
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
        print("[Vavilon] Eject: drawings hidden " .. tostring(#_killList) .. " (no Remove - replication safe)")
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
    print("[Vavilon] Eject: metamethod hooks restore attempted (index/namecall/spread)")
    state._killed = true
    -- v239: stamp the eject time - a fresh re-inject on the same client gives
    -- the skin engine a short grace period (see the init gate below)
    pcall(function() getgenv().VAVILON_EJECT_T = os.time() end)
    print("[Vavilon] Ejected - all visuals removed")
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
local _hitLastHealth, _hitLastChar = nil, nil
local _hitNext, _hitTgtChar = 0, nil
table.insert(state.Connections, services.RunService.Heartbeat:Connect(CTN_NO_VIRTUALIZE(function()
    if not settings.HitSounds.Enabled and not settings.HitEffect.Enabled then
        _hitLastChar = nil
        _hitLastHealth = nil
        return
    end
    local nowHS = os.clock()
    if nowHS >= _hitNext then
        _hitNext = nowHS + 0.08
        local tcharHS = nil
        pcall(function()
            if _Camlock.Active and _Camlock.Target and _Camlock.Target.Character then tcharHS = _Camlock.Target.Character end
            if not tcharHS and _strafeTarget and _strafeTarget.Character then tcharHS = _strafeTarget.Character end
            if not tcharHS and settings.Silent.Enabled then
                local _, stp = _silentAimData()
                if stp and stp.Parent then tcharHS = stp.Parent end
            end
        end)
        _hitTgtChar = tcharHS
    end
    local tc = _hitTgtChar
    if not (tc and tc.Parent) then
        _hitLastChar = nil
        _hitLastHealth = nil
        return
    end
    local hum = tc:FindFirstChildOfClass("Humanoid")
    if not hum then return end
    local curr = math.round(hum.Health)
    if _hitLastChar ~= tc then
        _hitLastChar = tc
        _hitLastHealth = curr
        return
    end
    local prev = _hitLastHealth
    _hitLastHealth = curr
    if prev ~= nil and curr < prev then
        _playHitSound()
        if settings.HitEffect.Enabled then
            pcall(function()
                if not tc:FindFirstChild("_vavilonHitFx") then
                    local hl = Instance.new("Highlight")
                    hl.Name = "_vavilonHitFx"
                    hl.FillColor = settings.HitEffect.Color
                    hl.OutlineColor = Color3.fromRGB(255, 255, 255)
                    hl.FillTransparency = 0.35
                    hl.OutlineTransparency = 0.1
                    hl.Parent = tc
                    local tw = services.TweenService:Create(hl, TweenInfo.new(settings.HitEffect.Time, Enum.EasingStyle.Sine, Enum.EasingDirection.In), { FillTransparency = 1, OutlineTransparency = 1 })
                    tw:Play()
                    tw.Completed:Connect(function() pcall(function() hl:Destroy() end) end)
                    task.delay(settings.HitEffect.Time + 0.5, function() pcall(function() hl:Destroy() end) end)
                end
            end)
        end
    end
end)))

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
state._applyCollapse = function(panel)
    if not panel or not panel.Parent then return end
    -- v214: remember the ORIGINAL layout Y of every element the first time we
    -- see it; every fold/unfold re-stacks the panel from those originals, so
    -- folding several sections in any order can never drift or double rows
    -- (the old live-shift-by-stale-threshold logic mispositioned everything)
    local kids = {}
    for _, c in ipairs(panel:GetChildren()) do
        local okG = pcall(function() return c:IsA("GuiObject") end)
        if okG and c:IsA("GuiObject") then
            if c:GetAttribute("_vOrigY") == nil then
                pcall(function() c:SetAttribute("_vOrigY", c.Position.Y.Offset) end)
            end
            table.insert(kids, c)
        end
    end
    if #kids == 0 then return end
    table.sort(kids, function(a, b) return a:GetAttribute("_vOrigY") < b:GetAttribute("_vOrigY") end)
    for i, c in ipairs(kids) do
        local nxt = kids[i + 1]
        local pitch = nxt and (nxt:GetAttribute("_vOrigY") - c:GetAttribute("_vOrigY")) or c.Size.Y.Offset
        pcall(function() c:SetAttribute("_vPitch", pitch) end)
    end

    local groups = {}
    local cur = nil
    for _, c in ipairs(kids) do
        if c.Name == "_vSecHdr" then
            cur = { hdr = c, members = {} }
            table.insert(groups, cur)
        elseif cur and c.Name ~= "_vSecBtn" then
            table.insert(cur.members, c)
        end
    end

    -- re-stack: visible elements keep their original order, hidden elements
    -- donate their pitch (their height + margin) to everything below them
    local _relayout = function()
        local delta = 0
        for _, c in ipairs(kids) do
            local oy = c:GetAttribute("_vOrigY")
            local pitch = c:GetAttribute("_vPitch") or c.Size.Y.Offset
            if not c.Visible then
                delta = delta + pitch
            else
                pcall(function() c.Position = UDim2.new(c.Position.X.Scale, c.Position.X.Offset, 0, oy - delta) end)
            end
        end
        for _, g in ipairs(groups) do
            pcall(function()
                if g.btn and g.hdr then g.btn.Position = UDim2.new(0, 10, 0, g.hdr.Position.Y.Offset) end
            end)
        end
        pcall(function()
            local maxY = 0
            for _, c in ipairs(kids) do
                if c.Visible then
                    local bot = c.Position.Y.Offset + c.Size.Y.Offset
                    if bot > maxY then maxY = bot end
                end
            end
            panel.CanvasSize = UDim2.new(0, 0, 0, maxY + 20)
        end)
    end

    for _, g in ipairs(groups) do
        local hdr = g.hdr
        local span = 0
        for _, m in ipairs(g.members) do
            span = span + (m:GetAttribute("_vPitch") or 0)
        end
        if span > 4 then
            g.open = true
            g.span = span
            local chev = hdr:FindFirstChild("_vChevron")
            if not chev then
                pcall(function()
                    chev = Instance.new("ImageLabel")
                    chev.Name = "_vChevron"
                    chev.Size = UDim2.new(0, 14, 0, 14)
                    chev.Position = UDim2.new(1, -26, 0, 3)
                    chev.BackgroundTransparency = 1
                    chev.Image = "rbxassetid://10709790948"
                    chev.ImageColor3 = themes[state.Current].Accent
                    chev.Rotation = 0
                    chev.ZIndex = 6
                    chev.Parent = hdr
                end)
            end
            g.chev = chev
            -- v214: exactly one click button per header even if _applyCollapse
            -- somehow runs twice on the same panel
            local btn = nil
            for _, c in ipairs(kids) do
                if c.Name == "_vSecBtn" and c:GetAttribute("_vSecFor") == tostring(hdr:GetAttribute("_vOrigY")) then btn = c break end
            end
            if not btn then
                pcall(function()
                    btn = Instance.new("TextButton")
                    btn.Name = "_vSecBtn"
                    btn.Size = UDim2.new(1, -20, 0, 26)
                    btn.Position = UDim2.new(0, 10, 0, hdr.Position.Y.Offset)
                    btn.BackgroundTransparency = 1
                    btn.Text = ""
                    btn.TextTransparency = 1
                    btn.ZIndex = 6
                    btn:SetAttribute("_vSecFor", tostring(hdr:GetAttribute("_vOrigY")))
                    btn.Parent = panel
                    btn.MouseEnter:Connect(function() _playHover() end)
                    btn.MouseButton1Click:Connect(function()
                        _playClick()
                        g.open = not g.open
                        for _, m in ipairs(g.members) do m.Visible = g.open end
                        pcall(function() if g.chev then g.chev.Rotation = g.open and 0 or -90 end end)
                        _relayout()
                    end)
                end)
            end
            g.btn = btn
        end
    end
    _relayout()
end

local function _buildPageContent(page, tabName)
        local twoCol = (tabName == "Combat" or tabName == "Rage" or tabName == "Shop" or tabName == "Visuals" or tabName == "Misc" or tabName == "SkyBox")
        local panel = Instance.new("ScrollingFrame")
        panel.Name = "_panel"
        panel.Size = twoCol and UDim2.new(0.5, -8, 1, -66) or UDim2.new(1, 0, 1, -66)
        panel.Position = UDim2.new(0, 0, 0, 62)
        panel.BackgroundColor3 = themes["Dark"].Panel
        panel.BorderSizePixel = 0
        panel.ScrollBarThickness = 3
        panel.ScrollBarImageColor3 = themes["Dark"].Accent
        panel.CanvasSize = UDim2.new(0, 0, 0, 0)
        panel.ScrollingDirection = Enum.ScrollingDirection.Y
        panel.Parent = page
        Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 12)

        local panelR = nil
        if twoCol then
            panelR = Instance.new("ScrollingFrame")
            panelR.Name = "_panelR"
            panelR.Size = UDim2.new(0.5, -8, 1, -66)
            panelR.Position = UDim2.new(0.5, 8, 0, 62)
            panelR.BackgroundColor3 = themes["Dark"].Panel
            panelR.BorderSizePixel = 0
            panelR.ScrollBarThickness = 3
            panelR.ScrollBarImageColor3 = themes["Dark"].Accent
            panelR.CanvasSize = UDim2.new(0, 0, 0, 0)
            panelR.ScrollingDirection = Enum.ScrollingDirection.Y
            panelR.Parent = page
            Instance.new("UICorner", panelR).CornerRadius = UDim.new(0, 12)
            local paddingR = Instance.new("UIPadding")
            paddingR.PaddingTop = UDim.new(0, 10)
            paddingR.PaddingBottom = UDim.new(0, 10)
            paddingR.PaddingLeft = UDim.new(0, 5)
            paddingR.PaddingRight = UDim.new(0, 5)
            paddingR.Parent = panelR
        end

        local padding = Instance.new("UIPadding")
        padding.PaddingTop = UDim.new(0, 10)
        padding.PaddingBottom = UDim.new(0, 10)
        padding.PaddingLeft = UDim.new(0, 5)
        padding.PaddingRight = UDim.new(0, 5)
        padding.Parent = panel

        local leftPanel = panel
        local leftYOff = 0
        local yOff = 0

        if tabName == "Combat" then
            _makeText(panel, yOff, "━━━ Silent Aim ━━━", 24) yOff = yOff + 30
            _makeCheck(panel, yOff, "Silent Aim", "silent_enabled", settings.Silent.Enabled, settings.Silent.Mode, function(v, m)
                if m then
                    settings.Silent.Mode = m
                    settings.Silent.Active = false
                    if _updateFovCircle then _updateFovCircle() end
                else
                    settings.Silent.Enabled = v
                    if _updateFovCircle then _updateFovCircle() end
                end
            end, true) yOff = yOff + 38
            if settings.Silent.Enabled then
            if settings.Silent.Mode ~= "Always" then
                _makeKeybind(panel, yOff, "Silent Keybind", settings.Silent.Bind, function(v) settings.Silent.Bind = v end) yOff = yOff + 40
            end
            _makeToggle(panel, yOff, "Wall Check", "silent_wall", settings.Silent.Wall, function(v) settings.Silent.Wall = v end) yOff = yOff + 38
            _makeToggle(panel, yOff, "Knock Check", "silent_knock", settings.Silent.Knock, function(v) settings.Silent.Knock = v end) yOff = yOff + 40
            _makeSlider(panel, yOff, "Silent FOV Radius", "silent_fov", settings.Silent.FOV, 0, 1000, 1, function(v) settings.Silent.FOV = v end) yOff = yOff + 38
            _makeToggle(panel, yOff, "Show FOV Circle", "silent_showcircle", settings.Silent.ShowCircle, function(v)
                settings.Silent.ShowCircle = v
                if _updateFovCircle then _updateFovCircle() end
            end) yOff = yOff + 38
            _makeToggle(panel, yOff, "Auto Prediction (ping)", "silent_autopred", settings.Silent.AutoPrediction, function(v) settings.Silent.AutoPrediction = v end) yOff = yOff + 38
            _makeToggle(panel, yOff, "Auto Lead (adapts to target speed)", "silent_fastlead", settings.Silent.FastLead, function(v) settings.Silent.FastLead = v end) yOff = yOff + 38
            _makeToggle(panel, yOff, "Void Targeting (adaptive - hidden targets)", "silent_void", settings.Silent.VoidTarget, function(v) settings.Silent.VoidTarget = v end) yOff = yOff + 38
            _makeSlider(panel, yOff, "Silent Prediction", "silent_pred", settings.Silent.Prediction, 0, 0.3, 0.001, function(v) settings.Silent.Prediction = v end) yOff = yOff + 42
            _makeSlider(panel, yOff, "Bullet Spread", "silent_spread", settings.Silent.Spread, 0, 100, 1, function(v) settings.Silent.Spread = v end) yOff = yOff + 40
            do
                local _apOpts = { "Head", "Body", "Left Leg", "Right Leg", "Left Arm", "Right Arm", "Closest Part" }
                _makeDropdown(panel, yOff, "Aim Part", _apOpts, table.find(_apOpts, settings.Silent.AimPart) or 1, function(i, v) settings.Silent.AimPart = v end) yOff = yOff + 46
            end
            end
            _makeToggle(panel, yOff, "Only Priority Targets", "silent_prionly", settings.Silent.PriorityOnly, function(v) settings.Silent.PriorityOnly = v end, true) yOff = yOff + 38
            if settings.Silent.PriorityOnly then
                _makeText(panel, yOff, "Priority: silent aims ONLY at these players", 18) yOff = yOff + 22
                yOff = yOff + _makePriorityPicker(panel, yOff)
            end
            _makeText(panel, yOff, "━━━ Trigger Bot ━━━", 24) yOff = yOff + 30
            _makeToggle(panel, yOff, "Trigger Bot", "trigger_enabled", settings.TriggerBot.Enabled, function(v) settings.TriggerBot.Enabled = v end, true) yOff = yOff + 38
            if settings.TriggerBot.Enabled then
            _makeKeybind(panel, yOff, "Trigger Keybind", settings.TriggerBot.Bind, function(v) settings.TriggerBot.Bind = v end) yOff = yOff + 40
            _makeSlider(panel, yOff, "Trigger FOV", "trigger_fov", settings.TriggerBot.FOV, 10, 500, 1, function(v) settings.TriggerBot.FOV = v end) yOff = yOff + 38
            _makeSlider(panel, yOff, "Trigger Delay", "trigger_delay", settings.TriggerBot.Delay, 0.05, 1, 0.05, function(v) settings.TriggerBot.Delay = v end) yOff = yOff + 42
            end

            _makeToggle(panel, yOff, "Rapid Fire", "rapid_enabled", settings.RapidFire.Enabled, function(v)
                settings.RapidFire.Enabled = v
                if _rfRearm then _rfRearm(v) end
            end, true) yOff = yOff + 38
            _makeSlider(panel, yOff, "Fire Rate Floor (s)", "rapid_floor", settings.RapidFire.Floor, 0, 0.2, 0.01, function(v)
                settings.RapidFire.Floor = v
            end) yOff = yOff + 42


            leftYOff = yOff
            panel = panelR
            yOff = 0

            _makeText(panel, yOff, "━━━ Camlock ━━━", 24) yOff = yOff + 30
            _makeCheck(panel, yOff, "Camlock", "cam_enabled", settings.Camlock.Enabled, settings.Camlock.Mode, function(v, m)
                if m then
                    settings.Camlock.Mode = m
                    if m == "Always" then _camDisable() end
                else
                    settings.Camlock.Enabled = v
                    if not v then _camDisable() end
                end
            end, true) yOff = yOff + 38
            if settings.Camlock.Enabled then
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
            _makeToggle(panel, yOff, "Knock Check", "cam_knock", settings.Camlock.Conditions.Knocked, function(v) settings.Camlock.Conditions.Knocked = v end) yOff = yOff + 38
            _makeToggle(panel, yOff, "Sticky Aim", "sticky_enabled", settings.Sticky.Enabled, function(v) settings.Sticky.Enabled = v end, true) yOff = yOff + 38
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
            _makeText(panel, yOff, "━━━ Orbit ━━━", 24) yOff = yOff + 30
            _makeToggle(panel, yOff, "Orbit", "strafe_enabled", settings.Strafe.Enabled, function(v)
                settings.Strafe.Enabled = v
                if not v then _strafeTarget = nil end
            end, true) yOff = yOff + 38
            -- v132: sections collapse when their toggle is off
            if settings.Strafe.Enabled then
                _makeKeybind(panel, yOff, "Orbit Select Bind", settings.Strafe.Bind, function(v) settings.Strafe.Bind = v end) yOff = yOff + 40
                _makeSlider(panel, yOff, "Orbit Select Distance", "strafe_select", settings.Strafe.SelectRadius, 50, 5000, 1, function(v) settings.Strafe.SelectRadius = v end) yOff = yOff + 38
                _makeSlider(panel, yOff, "Orbit Radius", "strafe_radius", settings.Strafe.Radius, 5, 100, 1, function(v) settings.Strafe.Radius = v end) yOff = yOff + 38
                _makeSlider(panel, yOff, "Orbit Speed", "strafe_speed", settings.Strafe.Speed, 1, 500, 1, function(v) settings.Strafe.Speed = v end) yOff = yOff + 42
            end
            _makeText(panel, yOff, "━━━ Resolver ━━━", 24) yOff = yOff + 30
            _makeToggle(panel, yOff, "Resolver", "resolver_enabled", settings.Resolver.Enabled, function(v) settings.Resolver.Enabled = v end, true) yOff = yOff + 38
            if settings.Resolver.Enabled then
            _makeSlider(panel, yOff, "Forgiveness", "resolver_forg", settings.Resolver.Forgiveness, 0, 20, 0.1, function(v) settings.Resolver.Forgiveness = v end) yOff = yOff + 38
            _makeSlider(panel, yOff, "Refresh Time (s)", "resolver_refr", settings.Resolver.Refresh, 0, 10, 0.5, function(v) settings.Resolver.Refresh = v end) yOff = yOff + 42
            end

            leftYOff = yOff
            panel = panelR
            yOff = 0

            _makeText(panel, yOff, "━━━ Hitbox Expander ━━━", 24) yOff = yOff + 30
            _makeToggle(panel, yOff, "Hitbox Expander", "hitbox_enabled", settings.Hitbox.Enabled, function(v) settings.Hitbox.Enabled = v end, true) yOff = yOff + 38
            if settings.Hitbox.Enabled then
            _makeSlider(panel, yOff, "Hitbox Size", "hitbox_size", settings.Hitbox.HeadSize, 0.01, 30, 0.01, function(v) settings.Hitbox.HeadSize = v end) yOff = yOff + 38
            _makeSlider(panel, yOff, "Transparency", "hitbox_trans", settings.Hitbox.Transparency, 0, 1, 0.01, function(v) settings.Hitbox.Transparency = v end) yOff = yOff + 46
            _makeColorPicker(panel, yOff, "Hitbox Color", settings.Hitbox.Color, function(color)
                settings.Hitbox.Color = color
            end) yOff = yOff + 44
            end

            _makeText(panel, yOff, "━━━ Auto Armor ━━━", 24) yOff = yOff + 30
            _makeToggle(panel, yOff, "Auto Armor", "autoarmor_enabled", settings.AutoArmor.Enabled, function(v)
                settings.AutoArmor.Enabled = v
            end, true) yOff = yOff + 38
            if settings.AutoArmor.Enabled then
            _makeText(panel, yOff, "Buys armor when it drops to 20%", 40) yOff = yOff + 46
            end
            _makeText(panel, yOff, "━━━ Death ━━━", 24) yOff = yOff + 30
            _makeToggle(panel, yOff, "Return After Death", "returndeath", settings.Misc.ReturnDeath, function(v)
                settings.Misc.ReturnDeath = v
            end, true) yOff = yOff + 38
            _makeToggle(panel, yOff, "Spam Stomp", "spamstomp_enabled", settings.SpamStomp.Enabled, function(v)
                settings.SpamStomp.Enabled = v
            end, true) yOff = yOff + 38
            _makeText(panel, yOff, "Auto Target moved to the Whitelist tab: tag players with Auto Target there and arm it in the Targets panel.", 40) yOff = yOff + 46
        elseif tabName == "Shop" then
            _makeText(panel, yOff, "━━━ Buy Now ━━━", 24) yOff = yOff + 30
            for _, gun in ipairs(state.ShopGuns) do
                _makeButton(panel, yOff, "Buy [" .. gun .. "]", function()
                    task.spawn(function()
                        if state._shopBuy and state._shopBuy(gun) then
                            print("[Vavilon] Shop: purchased [" .. gun .. "]")
                        else
                            print("[Vavilon] Shop: [" .. gun .. "] not found in Ignored.Shop")
                        end
                    end)
                end) yOff = yOff + 40
            end
            do
                _makeButton(panel, yOff, "Buy [Ammo] x " .. tostring(settings.Shop.AmmoCount or 2), function()
                    task.spawn(function()
                        if state._shopBuyAmmo and state._shopBuyAmmo(settings.Shop.AmmoCount) then
                            print("[Vavilon] Shop: ammo bought x" .. tostring(settings.Shop.AmmoCount or 2))
                        else
                            print("[Vavilon] Shop: no ammo stands found for owned guns")
                        end
                    end)
                end) yOff = yOff + 40
            end

            leftYOff = yOff
            panel = panelR
            yOff = 0

            _makeText(panel, yOff, "━━━ Auto Buy (restocks after death) ━━━", 24) yOff = yOff + 30
            _makeSlider(panel, yOff, "Ammo Buy Count (0 = off)", "shop_ammo_count", settings.Shop.AmmoCount, 0, 10, 1, function(v)
                settings.Shop.AmmoCount = v
            end) yOff = yOff + 38
            for _, gun in ipairs(state.ShopGuns) do
                _makeToggle(panel, yOff, gun, "shopauto_" .. gun, settings.Shop.Auto[gun] or false, function(v)
                    if v then
                        settings.Shop.Auto[gun] = true
                    else
                        settings.Shop.Auto[gun] = nil
                    end
                end, true) yOff = yOff + 38
            end
            yOff = yOff + 4
        elseif tabName == "Visuals" then
            _makeText(panel, yOff, "━━━ Hit Sounds ━━━", 24) yOff = yOff + 30
            _makeToggle(panel, yOff, "Hit Sounds", "hitsounds_enabled", settings.HitSounds.Enabled, function(v) settings.HitSounds.Enabled = v end, true) yOff = yOff + 38
            do
                local _defIdx = 1
                for i, n in ipairs(_hitSoundNames) do
                    if n == settings.HitSounds.Sound then _defIdx = i end
                end
                _makeDropdown(panel, yOff, "Hit Sound", _hitSoundNames, _defIdx, function(i, v)
                    settings.HitSounds.Sound = v
                end) yOff = yOff + 46
            end
            _makeSlider(panel, yOff, "Hit Sound Volume", "hitsounds_volume", settings.HitSounds.Volume, 0, 10, 0.1, function(v) settings.HitSounds.Volume = v end) yOff = yOff + 42

            _makeText(panel, yOff, "━━━ Hit Effect ━━━", 24) yOff = yOff + 30
            _makeToggle(panel, yOff, "Hit Effect (highlight)", "hiteffect_enabled", settings.HitEffect.Enabled, function(v) settings.HitEffect.Enabled = v end, true) yOff = yOff + 38
            _makeSlider(panel, yOff, "Hit Effect Time", "hiteffect_time", settings.HitEffect.Time, 0.1, 2, 0.1, function(v) settings.HitEffect.Time = v end) yOff = yOff + 44
            _makeColorPicker(panel, yOff, "Hit Effect Color", settings.HitEffect.Color, function(color)
                settings.HitEffect.Color = color
            end) yOff = yOff + 44

            leftYOff = yOff
            panel = panelR
            yOff = 0

            _makeText(panel, yOff, "━━━ World Visuals ━━━", 24) yOff = yOff + 30
            _makeToggle(panel, yOff, "Fullbright", "world_fb", settings.WorldVisuals.Fullbright, function(v)
                settings.WorldVisuals.Fullbright = v
                _vis.applyWorldVisuals()
            end) yOff = yOff + 38
            _makeToggle(panel, yOff, "Disable Shadows (FPS+)", "world_noshadows", settings.WorldVisuals.NoShadows, function(v)
                settings.WorldVisuals.NoShadows = v
                _vis.applyWorldVisuals()
            end) yOff = yOff + 38
            _makeToggle(panel, yOff, "Custom Ambient", "world_amb_on", settings.WorldVisuals.AmbientEnabled, function(v)
                settings.WorldVisuals.AmbientEnabled = v
                _vis.applyWorldVisuals()
            end, true) yOff = yOff + 38
            if settings.WorldVisuals.AmbientEnabled then
                _makeColorPicker(panel, yOff, "Ambient Color", settings.WorldVisuals.AmbientColor, function(color)
                    settings.WorldVisuals.AmbientColor = color
                    _vis.applyWorldVisuals()
                end) yOff = yOff + 44
            end
            _makeSlider(panel, yOff, "Saturation", "world_sat", settings.WorldVisuals.Saturation, -1, 2, 0.05, function(v)
                settings.WorldVisuals.Saturation = v
                _vis.applyWorldVisuals()
            end) yOff = yOff + 42

        elseif tabName == "SkyBox" then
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

            leftYOff = yOff
            panel = panelR
            yOff = 0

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
            end, true) yOff = yOff + 38
            if settings.Speed.Enabled then
            _makeSlider(panel, yOff, "Speed Value", "speed_value", settings.Speed.Value, 16, 500, 1, function(v) settings.Speed.Value = v end) yOff = yOff + 38
            _makeKeybind(panel, yOff, "Speed Keybind", settings.Speed.Bind, function(v) settings.Speed.Bind = v end) yOff = yOff + 40
            end
            _makeToggle(panel, yOff, "Jump Boost", "jump_enabled", settings.Jump.Enabled, function(v)
                settings.Jump.Enabled = v
                if not v then settings.Jump.Active = false
                    if LocalPlayer.Character then local h = LocalPlayer.Character:FindFirstChild("Humanoid") if h then h.JumpPower = 50 end end
                end
            end, true) yOff = yOff + 38
            if settings.Jump.Enabled then
            _makeSlider(panel, yOff, "Jump Value", "jump_value", settings.Jump.Value, 30, 500, 1, function(v) settings.Jump.Value = v end) yOff = yOff + 38
            _makeKeybind(panel, yOff, "Jump Keybind", settings.Jump.Bind, function(v) settings.Jump.Bind = v end) yOff = yOff + 40
            end
            _makeToggle(panel, yOff, "Spider Jump", "spider_enabled", settings.Spider.Enabled, function(v) settings.Spider.Enabled = v end, true) yOff = yOff + 38
            if settings.Spider.Enabled then
            _makeSlider(panel, yOff, "Spider Power", "spider_power", settings.Spider.Value, 30, 150, 1, function(v) settings.Spider.Value = v end) yOff = yOff + 38
            _makeKeybind(panel, yOff, "Spider Bind", settings.Spider.Bind, function(v) settings.Spider.Bind = v end) yOff = yOff + 46
            end

            _makeText(panel, yOff, "━━━ ESP ━━━", 24) yOff = yOff + 30
            _makeToggle(panel, yOff, "ESP", "esp_enabled", settings.ESP.Enabled, function(v)
                settings.ESP.Enabled = v
                settings.ESP.Active = v
            end, true) yOff = yOff + 38
            if settings.ESP.Enabled then
            _makeToggle(panel, yOff, "ESP Boxes", "esp_box", settings.ESP.Box, function(v) settings.ESP.Box = v end) yOff = yOff + 38
            _makeToggle(panel, yOff, "ESP Names", "esp_name", settings.ESP.Name, function(v) settings.ESP.Name = v end) yOff = yOff + 38
            _makeToggle(panel, yOff, "ESP Health", "esp_health", settings.ESP.Health, function(v) settings.ESP.Health = v end) yOff = yOff + 38
            _makeToggle(panel, yOff, "ESP Armor", "esp_armor", settings.ESP.Armor, function(v) settings.ESP.Armor = v end) yOff = yOff + 38
            _makeToggle(panel, yOff, "ESP Distance", "esp_distance", settings.ESP.Distance, function(v) settings.ESP.Distance = v end) yOff = yOff + 38
            _makeToggle(panel, yOff, "ESP Tracers", "esp_tracer", settings.ESP.Tracer, function(v) settings.ESP.Tracer = v end) yOff = yOff + 38
            _makeToggle(panel, yOff, "ESP Look Line", "esp_look", settings.ESP.Look, function(v) settings.ESP.Look = v end) yOff = yOff + 42
            _makeToggle(panel, yOff, "Force Frame ESP (use if nothing renders)", "esp_forceframes", settings.ESP.ForceFrames, function(v)
                settings.ESP.ForceFrames = v
                state.ESPDrawApi = nil
                state.EspForceRebuild = true
            end) yOff = yOff + 42
            _makeSlider(panel, yOff, "ESP Render Distance", "esp_rendist", settings.ESP.RenderDist, 25, 100000, 5, function(v)
                settings.ESP.RenderDist = v
            end) yOff = yOff + 46
            _makeColorPicker(panel, yOff, "ESP Color", settings.ESP.Color, function(color)
                settings.ESP.Color = color
            end) yOff = yOff + 44
            end

            leftYOff = yOff
            panel = panelR
            yOff = 0

            _makeText(panel, yOff, "━━━ Anti Stomp ━━━", 24) yOff = yOff + 30
            _makeToggle(panel, yOff, "Anti Stomp", "antistomp_enabled", settings.AntiStomp.Enabled, function(v)
                settings.AntiStomp.Enabled = v
            end) yOff = yOff + 38

            _makeText(panel, yOff, "━━━ Extra ━━━", 24) yOff = yOff + 30
            _makeToggle(panel, yOff, "Infinite Jump", "misc_infjump", settings.Misc.InfJump, function(v) settings.Misc.InfJump = v end) yOff = yOff + 38
            _makeToggle(panel, yOff, "Auto Reset", "misc_savereset", settings.Misc.SaveReset, function(v) settings.Misc.SaveReset = v end) yOff = yOff + 42
            _makeText(panel, yOff, "Auto Reset resets your character as soon as the invincibility after the server save ends.", 40) yOff = yOff + 46

            _makeText(panel, yOff, "━━━ Utilities ━━━", 24) yOff = yOff + 30
            _makeToggle(panel, yOff, "Click TP (teleport to aim point)", "misc_clicktp", settings.Misc.ClickTP, function(v) settings.Misc.ClickTP = v end) yOff = yOff + 38
            _makeKeybind(panel, yOff, "Click TP Keybind", settings.Misc.ClickTPBind, function(v) settings.Misc.ClickTPBind = v end) yOff = yOff + 40
            _makeToggle(panel, yOff, "No Clip", "misc_noclip", settings.Misc.NoClip, function(v) settings.Misc.NoClip = v settings.Misc.NoClipActive = v end) yOff = yOff + 38
            _makeKeybind(panel, yOff, "No Clip Keybind", settings.Misc.NoClipBind, function(v) settings.Misc.NoClipBind = v end) yOff = yOff + 40
            -- v203: keybinds HUD (compact overlay while the menu is hidden)
            _makeToggle(panel, yOff, "Keybinds HUD", "misc_keybindshud", settings.Misc.KeybindsHUD ~= false, function(v) settings.Misc.KeybindsHUD = v end) yOff = yOff + 38

        elseif tabName == "Whitelist" then
            -- v149: shrink the list panel so the action dock can sit pinned BELOW it
            panel.Size = UDim2.new(1, 0, 1, -116)
            -- v210: the gray English guide is now the page header itself -
            -- it sits at the very top, above everything else
            pcall(function()
                local pd = page:FindFirstChild("_pageDesc")
                if pd then
                    pd.Text = "LMB - toggle Auto Target on a player  |  RMB - set priority / whitelist  |  Spectate = watch the picked player"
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
            tgtHolder.Size = UDim2.new(1, 0, 0, math.max(#services.Players:GetPlayers() * 50, 1))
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
                    -- v158: LMB toggles Auto Target DIRECTLY on this player (no apply
                    -- step, no dock needed for targeting) - second click removes it
                    row.MouseButton1Click:Connect(function()
                        _playClick()
                        -- v209: track the picked player so the Spectate dock
                        -- button actually has someone to watch
                        state._tgtSel = { [v.UserId] = true }
                        if state.PlayerTags[v.UserId] == "autotarget" then
                            state.PlayerTags[v.UserId] = nil
                        else
                            state.PlayerTags[v.UserId] = "autotarget"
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
                                state.PlayerTags[v.UserId] = "priority"
                            elseif m == "Spectate" then
                                -- v209: spectate straight from the right-click menu
                                state._tgtSel = { [v.UserId] = true }
                                _spectateStart(v)
                            else
                                state.PlayerTags[v.UserId] = nil
                            end
                            tgtRebuild()
                        end, { "Priority", "Spectate", "None", "Whitelist" })
                    end)
                    ry = ry + 50
                end
            end
            tgtRebuild()
            tgtSearch:GetPropertyChangedSignal("Text"):Connect(tgtRebuild)
            yOff = yOff + math.max(#services.Players:GetPlayers() * 50, 1) + 6
            -- v146: small action dock at the list boundary - Spectate / Stop / Auto Target
            do
                -- v149: dock is fully separate - pinned under the list panel, same color as list rows
                local dock = Instance.new("Frame")
                dock.Size = UDim2.new(1, 0, 0, 44)
                dock.Position = UDim2.new(0, 0, 1, -54)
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
                local atb = dockBtn(96, 160, "Auto Target", function()
                    settings.AutoTarget.Enabled = not settings.AutoTarget.Enabled
                    if settings.AutoTarget.Enabled then
                        for _, pl in ipairs(selList()) do
                            state.PlayerTags[pl.UserId] = "autotarget"
                        end
                    else
                        -- v153: OFF = stop everything immediately, no jumping to another player
                        _strafeTarget = nil
                        state._atStomp = false
                        state._atAimOn = false
                    end
                    tgtRebuild()
                end)
            end
            _makeText(panel, yOff, "Spectate: watch a player through their camera without moving. Whitelist: bullets avoid them, aim features skip them. Priority: always targeted first.", 50) yOff = yOff + 60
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
                -- v152: reversible hide (transparency), Eject can fully restore it
                if LocalPlayer.Character then
                    state._accSetHidden(LocalPlayer.Character, v)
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

            local weaponOrder = {
                "[Knife]", "[Revolver]", "[Double-Barrel SG]", "[TacticalShotgun]",
                "[Shotgun]", "[Drum-Shotgun]", "[Deagle]", "[Flintlock]",
                "[Glock]", "[Silencer]", "[AR]", "[SilencerAR]",
                "[AK47]", "[SMG]", "[P90]", "[LMG]",
                "[DrumGun]", "[AUG]", "[Rifle]",
            }

            local moduleSkins = (type(shared.VavilonSkinModule) == "table" and shared.VavilonSkinModule) or {}

            local liveSkins = {}
            -- v216: knife skins are collected separately so their names never
            -- leak into gun skin dropdowns
            local liveKnifeSkins = {}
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
                            table.insert(liveKnifeSkins, f.Name)
                        end
                    end
                end
            end)
            -- v217: names that exist ONLY as knife skins (never on guns) -
            -- keeps knife names out of gun dropdowns no matter where they
            -- leak in from
            local _v217KnifeOnly = {}
            do
                local _gunNames = {}
                for _wk2, _wc2 in pairs(weaponConfigs) do
                    if _wk2 ~= "[Knife]" and type(_wc2) == "table" and type(_wc2.skins) == "table" then
                        for _, _sn2 in ipairs(_wc2.skins) do _gunNames[_sn2] = true end
                    end
                end
                local _kc2 = weaponConfigs["[Knife]"]
                if _kc2 and type(_kc2.skins) == "table" then
                    for _, _sn2 in ipairs(_kc2.skins) do
                        if not _gunNames[_sn2] then _v217KnifeOnly[_sn2] = true end
                    end
                end
                for _, _sn2 in ipairs(liveKnifeSkins) do
                    if not _gunNames[_sn2] then _v217KnifeOnly[_sn2] = true end
                end
            end

            local function _scSkins()
                if shared.Saved and shared.Saved.GunModifiers and shared.Saved.GunModifiers.SkinChanger then
                    return shared.Saved.GunModifiers.SkinChanger.Skins
                end
                return nil
            end

            local function _getWeaponSkins(weaponKey, fallback)
                local cached = state.SkinLists[weaponKey]
                if cached then return cached end
                local merged, seen = {}, {}
                local function add(n)
                    if type(n) == "string" and n ~= "" then
                        -- v226: mesh-less skins (folder children are plain
                        -- Parts, SkinScript-driven) can never be cloned - hide
                        -- them from every dropdown
                        local _usable = shared.VavilonSkinUsable
                        if _usable and not _usable(n, weaponKey) then
                            state._meshlessHidden = state._meshlessHidden or {}
                            state._meshlessHidden[n] = true
                            return
                        end
                        local k = n:lower():gsub(" ", ""):gsub("_", "")
                        if not seen[k] then
                            seen[k] = true
                            table.insert(merged, n)
                        end
                    end
                end
                -- v217: baked (dump) skins first - they are guaranteed to work
                if weaponKey ~= "[Knife]" and type(shared.VavilonBakedSkins) == "table" then
                    local _bnames = {}
                    for _bsk, _btbl in pairs(shared.VavilonBakedSkins) do
                        if _btbl[weaponKey] then table.insert(_bnames, _bsk) end
                    end
                    table.sort(_bnames)
                    for _, _bn in ipairs(_bnames) do add(_bn) end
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
                -- v216: knife folder names only belong to the Knife page
                if weaponKey == "[Knife]" then
                    for _, n in ipairs(liveKnifeSkins) do add(n) end
                end
                -- v217: knife-only names never leak into gun dropdowns
                if weaponKey ~= "[Knife]" then
                    for _mi = #merged, 1, -1 do
                        if _v217KnifeOnly[merged[_mi]] then table.remove(merged, _mi) end
                    end
                end
                -- v226: one-time F9 report of what got hidden
                if not state._meshlessReported then
                    state._meshlessReported = true
                    local _cntH, _namesH = 0, {}
                    for _hn in pairs(state._meshlessHidden or {}) do
                        _cntH = _cntH + 1
                        if #_namesH < 12 then table.insert(_namesH, _hn) end
                    end
                    if _cntH > 0 then
                        print("[Vavilon] SkinChanger: hidden " .. _cntH .. " mesh-less skin(s) (Parts-only, cannot be cloned): " .. table.concat(_namesH, ", ") .. ((_cntH > 12) and ", ..." or ""))
                    end
                end
                state.SkinLists[weaponKey] = merged
                return merged
            end

            local function _preloadSkin(skinName)
                task.spawn(function()
                    pcall(function()
                        local sm = services.ReplicatedStorage:FindFirstChild("SkinModules")
                        if not sm then return end
                        local target
                        local meshes = sm:FindFirstChild("Meshes")
                        if meshes then target = meshes:FindFirstChild(skinName) end
                        if not target then
                            local knives = sm:FindFirstChild("Knives")
                            if knives then target = knives:FindFirstChild(skinName) end
                        end
                        if target then
                            local parts = {}
                            if target:IsA("MeshPart") then table.insert(parts, target) end
                            for _, d in ipairs(target:GetDescendants()) do
                                if d:IsA("MeshPart") or d:IsA("Texture") or d:IsA("Decal") or d:IsA("Sound") then table.insert(parts, d) end
                            end
                            if #parts > 0 then services.ContentProvider:PreloadAsync(parts) end
                        end
                    end)
                end)
            end

            local hdr = Instance.new("Frame")
            hdr.Size = UDim2.new(1, -20, 0, 32)
            hdr.Position = UDim2.new(0, 10, 0, yOff)
            hdr.BackgroundTransparency = 1
            hdr.Parent = panel

            local statusLbl = Instance.new("TextLabel")
            statusLbl.Size = UDim2.new(1, -130, 1, 0)
            statusLbl.BackgroundTransparency = 1
            statusLbl.Font = Enum.Font.Gotham
            statusLbl.TextSize = 12
            statusLbl.TextXAlignment = Enum.TextXAlignment.Left
            statusLbl.TextTruncate = Enum.TextTruncate.AtEnd
            statusLbl.TextColor3 = skinLoaderLoaded and Color3.fromRGB(80, 255, 180) or Color3.fromRGB(255, 200, 80)
            statusLbl.Text = skinLoaderLoaded and ("Skin loader loaded · " .. #liveSkins .. " skins found") or ("Warning: " .. tostring(_skinErr):sub(1, 90))
            statusLbl.Parent = hdr
            table.insert(state.Elements, { type = "text", label = statusLbl })

            local reloadBtn = Instance.new("TextButton")
            reloadBtn.Size = UDim2.new(0, 120, 1, 0)
            reloadBtn.Position = UDim2.new(1, -120, 0, 0)
            reloadBtn.BackgroundColor3 = _inputColor()
            reloadBtn.BackgroundTransparency = 0.35
            reloadBtn.Text = "Reload skins"
            reloadBtn.TextColor3 = themes[state.Current].Text
            reloadBtn.Font = Enum.Font.Gotham
            reloadBtn.TextSize = 12
            reloadBtn.Parent = hdr
            Instance.new("UICorner", reloadBtn).CornerRadius = UDim.new(0, 8)
            reloadBtn.MouseButton1Click:Connect(function()
                _playClick()
                for _, other in pairs(state.SkinDropdowns) do
                    pcall(function() other:Destroy() end)
                end
                state.SkinDropdowns = {}
                state.SkinLists = {}
                task.defer(function() if _showPageFn and state.CurrentTab then _showPageFn(state.CurrentTab) end end)
            end)
            table.insert(state.Elements, { type = "button", btn = reloadBtn })
            yOff = yOff + 40

            local search = Instance.new("TextBox")
            search.Size = UDim2.new(1, -20, 0, 30)
            search.Position = UDim2.new(0, 10, 0, yOff)
            search.BackgroundColor3 = _inputColor()
            search.BackgroundTransparency = 0.35
            search.BorderSizePixel = 0
            search.PlaceholderText = "Search weapon..."
            search.Text = ""
            search.TextColor3 = themes[state.Current].Text
            search.PlaceholderColor3 = themes[state.Current].Text
            search.TextTransparency = 0.15
            search.Font = Enum.Font.Gotham
            search.TextSize = 13
            search.ClearTextOnFocus = false
            search.Parent = panel
            table.insert(state.Elements, { type = "text", label = search })
            Instance.new("UICorner", search).CornerRadius = UDim.new(0, 8)
            yOff = yOff + 38

            local listTop = yOff
            local rows, mainBtns = {}, {}

            local function _refreshWeaponFilter()
                local q = string.lower(search.Text)
                local vis = 0
                for _, r in ipairs(rows) do
                    local ok = q == "" or string.lower(r.wname):find(q, 1, true) ~= nil
                    r.frame.Visible = ok
                    if ok then vis = vis + 1 end
                end
                panel.CanvasSize = UDim2.new(0, 0, 0, listTop + vis * 52 + 76)
            end

            for _, weaponKey in ipairs(weaponOrder) do
                local config = weaponConfigs[weaponKey]
                if config then
                    local skinsList = _getWeaponSkins(weaponKey, config.skins)
                    local row = Instance.new("Frame")
                    row.Size = UDim2.new(1, -20, 0, 46)
                    row.Position = UDim2.new(0, 10, 0, listTop + #rows * 52)
                    row.BackgroundColor3 = _inputColor()
                    row.BackgroundTransparency = 0.5
                    row.BorderSizePixel = 0
                    row.Parent = panel
                    Instance.new("UICorner", row).CornerRadius = UDim.new(0, 10)

                    local bar = Instance.new("Frame")
                    bar.Size = UDim2.new(0, 4, 1, -12)
                    bar.Position = UDim2.new(0, 8, 0, 6)
                    bar.BackgroundColor3 = themes[state.Current].Accent
                    bar.BackgroundTransparency = 0.25
                    bar.BorderSizePixel = 0
                    bar.Parent = row
                    Instance.new("UICorner", bar).CornerRadius = UDim.new(0, 2)

                    local lbl = Instance.new("TextLabel")
                    lbl.Size = UDim2.new(1, -210, 0, 18)
                    lbl.Position = UDim2.new(0, 20, 0, 6)
                    lbl.BackgroundTransparency = 1
                    lbl.Text = config.name
                    lbl.TextColor3 = themes[state.Current].Text
                    lbl.TextSize = 13
                    lbl.Font = Enum.Font.GothamBold
                    lbl.TextXAlignment = Enum.TextXAlignment.Left
                    lbl.TextTruncate = Enum.TextTruncate.AtEnd
                    lbl.Parent = row

                    local countLbl = Instance.new("TextLabel")
                    countLbl.Size = UDim2.new(1, -210, 0, 12)
                    countLbl.Position = UDim2.new(0, 20, 1, -18)
                    countLbl.BackgroundTransparency = 1
                    countLbl.Text = tostring(#skinsList) .. " skins"
                    countLbl.TextColor3 = themes[state.Current].Text
                    countLbl.TextTransparency = 0.45
                    countLbl.TextSize = 10
                    countLbl.Font = Enum.Font.Gotham
                    countLbl.TextXAlignment = Enum.TextXAlignment.Left
                    countLbl.Parent = row

                    local sc = _scSkins()
                    local currentSkin = (sc and sc[weaponKey]) or "Default"
                    local mainBtn = Instance.new("TextButton")
                    mainBtn.Size = UDim2.new(0, 150, 0, 30)
                    mainBtn.Position = UDim2.new(1, -160, 0.5, -15)
                    mainBtn.BackgroundColor3 = _inputColor()
                    mainBtn.BackgroundTransparency = 0.25
                    mainBtn.Text = currentSkin
                    mainBtn.TextColor3 = themes[state.Current].Text
                    mainBtn.Font = Enum.Font.Gotham
                    mainBtn.TextSize = 12
                    mainBtn.TextTruncate = Enum.TextTruncate.AtEnd
                    mainBtn.ZIndex = 5
                    mainBtn.Parent = row
                    Instance.new("UICorner", mainBtn).CornerRadius = UDim.new(0, 8)

                    local scroll = Instance.new("ScrollingFrame")
                    scroll.Size = UDim2.new(0, 150, 0, math.min(#skinsList * 26 + 34, 240))
                    scroll.Position = UDim2.new(1, -160, 0, 48)
                    scroll.BackgroundColor3 = themes[state.Current].Panel
                    scroll.BackgroundTransparency = 0.05
                    scroll.BorderSizePixel = 0
                    scroll.Visible = false
                    scroll.ZIndex = 10
                    scroll.CanvasSize = UDim2.new(0, 0, 0, #skinsList * 26 + 34)
                    scroll.ScrollBarThickness = 2
                    scroll.ScrollBarImageColor3 = themes[state.Current].Accent
                    scroll.Parent = row
                    Instance.new("UICorner", scroll).CornerRadius = UDim.new(0, 8)

                    local ssearch = Instance.new("TextBox")
                    ssearch.Size = UDim2.new(1, -8, 0, 26)
                    ssearch.Position = UDim2.new(0, 4, 0, 4)
                    ssearch.BackgroundColor3 = _inputColor()
                    ssearch.BackgroundTransparency = 0.3
                    ssearch.BorderSizePixel = 0
                    ssearch.PlaceholderText = "Search skin..."
                    ssearch.Text = ""
                    ssearch.TextColor3 = themes[state.Current].Text
                    ssearch.PlaceholderColor3 = themes[state.Current].Text
                    ssearch.TextTransparency = 0.2
                    ssearch.Font = Enum.Font.Gotham
                    ssearch.TextSize = 12
                    ssearch.ClearTextOnFocus = false
                    ssearch.ZIndex = 11
                    ssearch.Parent = scroll
                    Instance.new("UICorner", ssearch).CornerRadius = UDim.new(0, 6)

                    local optionButtons = {}
                    for i, opt in ipairs(skinsList) do
                        local optBtn = Instance.new("TextButton")
                        optBtn.Size = UDim2.new(1, -6, 0, 24)
                        optBtn.Position = UDim2.new(0, 3, 0, (i - 1) * 26 + 34)
                        optBtn.BackgroundColor3 = (opt == currentSkin) and themes[state.Current].Accent or themes[state.Current].Panel
                        optBtn.BackgroundTransparency = (opt == currentSkin) and 0.35 or 0.2
                        optBtn.Text = "  " .. opt
                        optBtn.TextColor3 = (opt == currentSkin) and Color3.fromRGB(255, 255, 255) or themes[state.Current].Text
                        optBtn.TextSize = 12
                        optBtn.Font = Enum.Font.Gotham
                        optBtn.TextXAlignment = Enum.TextXAlignment.Left
                        optBtn.TextTruncate = Enum.TextTruncate.AtEnd
                        optBtn.ZIndex = 11
                        optBtn.Parent = scroll
                        Instance.new("UICorner", optBtn).CornerRadius = UDim.new(0, 6)
                        table.insert(optionButtons, { btn = optBtn, name = opt })
                        optBtn.MouseButton1Click:Connect(function()
                            _playClick()
                            mainBtn.Text = opt
                            scroll.Visible = false
                            local sk = _scSkins()
                            if sk then sk[weaponKey] = opt end
                            _preloadSkin(opt)
                        end)
                    end

                    local function _applySkinFilter()
                        local q = string.lower(ssearch.Text)
                        local pos = 0
                        for _, ob in ipairs(optionButtons) do
                            local ok = q == "" or string.lower(ob.name):find(q, 1, true) ~= nil
                            ob.btn.Visible = ok
                            if ok then
                                ob.btn.Position = UDim2.new(0, 3, 0, pos * 26 + 34)
                                pos = pos + 1
                            end
                        end
                        scroll.CanvasSize = UDim2.new(0, 0, 0, pos * 26 + 34)
                    end
                    ssearch:GetPropertyChangedSignal("Text"):Connect(_applySkinFilter)

                    local element = { type = "dropdown", label = lbl, main = mainBtn, scroll = scroll, items = optionButtons }
                    table.insert(state.Elements, element)

                    mainBtn.MouseButton1Click:Connect(function()
                        _playClick()
                        scroll.Visible = not scroll.Visible
                        for _, other in pairs(state.SkinDropdowns) do
                            if other ~= scroll then other.Visible = false end
                        end
                    end)
                    state.SkinDropdowns[weaponKey] = scroll

                    table.insert(rows, { frame = row, wname = config.name })
                    mainBtns[weaponKey] = mainBtn
                end
            end

            yOff = listTop + #rows * 52 + 6

            local rndBtn = Instance.new("TextButton")
            rndBtn.Size = UDim2.new(0.5, -14, 0, 32)
            rndBtn.Position = UDim2.new(0, 10, 0, yOff)
            rndBtn.BackgroundColor3 = _inputColor()
            rndBtn.BackgroundTransparency = 0.3
            rndBtn.Text = "Random All"
            rndBtn.TextColor3 = themes[state.Current].Text
            rndBtn.Font = Enum.Font.Gotham
            rndBtn.TextSize = 12
            rndBtn.Parent = panel
            Instance.new("UICorner", rndBtn).CornerRadius = UDim.new(0, 8)
            rndBtn.MouseButton1Click:Connect(function()
                _playClick()
                for _, weaponKey in ipairs(weaponOrder) do
                    local list = state.SkinLists[weaponKey]
                    local mb = mainBtns[weaponKey]
                    if list and #list > 0 and mb then
                        local pick = list[math.random(1, #list)]
                        local sk = _scSkins()
                        if sk then sk[weaponKey] = pick end
                        mb.Text = pick
                        _preloadSkin(pick)
                    end
                end
            end)
            table.insert(state.Elements, { type = "button", btn = rndBtn })

            local rstBtn = Instance.new("TextButton")
            rstBtn.Size = UDim2.new(0.5, -14, 0, 32)
            rstBtn.Position = UDim2.new(0.5, 4, 0, yOff)
            rstBtn.BackgroundColor3 = _inputColor()
            rstBtn.BackgroundTransparency = 0.3
            rstBtn.Text = "Reset All"
            rstBtn.TextColor3 = themes[state.Current].Text
            rstBtn.Font = Enum.Font.Gotham
            rstBtn.TextSize = 12
            rstBtn.Parent = panel
            Instance.new("UICorner", rstBtn).CornerRadius = UDim.new(0, 8)
            rstBtn.MouseButton1Click:Connect(function()
                _playClick()
                local sk = _scSkins()
                if sk then
                    for k in pairs(sk) do sk[k] = nil end
                end
                if shared.VavilonSkinReset then pcall(shared.VavilonSkinReset) end
                for _, weaponKey in ipairs(weaponOrder) do
                    if mainBtns[weaponKey] then mainBtns[weaponKey].Text = "Default" end
                end
            end)
            table.insert(state.Elements, { type = "button", btn = rstBtn })
            yOff = yOff + 42

            search:GetPropertyChangedSignal("Text"):Connect(_refreshWeaponFilter)
            _refreshWeaponFilter()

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
                _makeText(panel, yOff, "Put .png/.jpg pictures into workspace or workspace/vavilon_bg, then reopen this tab.", 40) yOff = yOff + 46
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
                    yOff = yOff + 38
                end
            end

            _makeText(panel, yOff, "━━━ Picture ID ━━━", 24) yOff = yOff + 30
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
            yOff = yOff + 38
            _makeButton(panel, yOff, "Apply Picture ID", function()
                settings.Background.Preset = "Custom"
                settings.Background.Custom = _bgIdBox.Text
                _applyBackground("Custom", _bgIdBox.Text)
            end)
            yOff = yOff + 38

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
            _makeText(panel, yOff, "Configs load only via the Load Config button. Fresh injects start with defaults.", 40) yOff = yOff + 50
        elseif tabName == "Settings" then
            _makeKeybind(panel, yOff, "Menu Toggle", settings.MenuKey, function(v) settings.MenuKey = v _hint.Text = v .. " to toggle" end) yOff = yOff + 44

            -- v207: keybinds HUD controls (previously Misc-only toggle)
            _makeText(panel, yOff, "━━━ Keybinds HUD ━━━", 24) yOff = yOff + 30
            _makeToggle(panel, yOff, "Show Keybinds HUD", "set_kbhud", settings.Misc.KeybindsHUD ~= false, function(v) settings.Misc.KeybindsHUD = v end) yOff = yOff + 38
            _makeToggle(panel, yOff, "Only Active Binds", "set_kbhudactive", settings.Misc.KeybindsHUDActive ~= false, function(v) settings.Misc.KeybindsHUDActive = v end) yOff = yOff + 38
            _makeSlider(panel, yOff, "HUD Transparency", "set_kbhudtr", settings.Misc.KeybindsHUDTransparency or 0.25, 0, 0.9, 0.05, function(v) settings.Misc.KeybindsHUDTransparency = v end) yOff = yOff + 46

            -- v207: where the tab bar lives
            _makeText(panel, yOff, "━━━ Tabs Layout ━━━", 24) yOff = yOff + 30
            _makeDropdown(panel, yOff, "Tab Bar Position", { "Side", "Top" }, (settings.Misc.TabsLayout == "Top") and 2 or 1, function(i, v)
                settings.Misc.TabsLayout = v
                pcall(function() if state._applyTabLayout then state._applyTabLayout(v) end end)
            end) yOff = yOff + 42

            _makeText(panel, yOff, "━━━ UI Click Sounds ━━━", 24) yOff = yOff + 30
            _makeToggle(panel, yOff, "Click Sounds", "uisound_enabled", settings.UISound.Enabled, function(v)
                settings.UISound.Enabled = v
            end) yOff = yOff + 38
            _makeDropdown(panel, yOff, "Click Sound", _UI_CLICK_SOUND_NAMES, table.find(_UI_CLICK_SOUND_NAMES, settings.UISound.Preset) or 1, function(i, v)
                settings.UISound.Preset = v
                _playClick()
            end) yOff = yOff + 42
            _makeSlider(panel, yOff, "Click Volume", "uisound_vol", settings.UISound.Volume, 0, 1, 0.05, function(v)
                settings.UISound.Volume = v
            end) yOff = yOff + 46

            -- v214: temporary full dump button (skins + shoot sounds + FX -> F9)
            _makeText(panel, yOff, "━━━ Dev Dump (temp) ━━━", 24) yOff = yOff + 30
            _makeButton(panel, yOff, "Dump Skins + Sounds + FX -> F9", function()
                pcall(function() getgenv().VAVILON_DUMP_SKINS() end)
                pcall(function() if state._toast then state._toast("Skin dump printed to F9", themes[state.Current].Accent) end end)
            end) yOff = yOff + 44

            _makeButton(panel, yOff, "Rejoin Server", function()
                pcall(function() game:GetService("TeleportService"):Teleport(game.PlaceId) end)
            end) yOff = yOff + 40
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
            end) yOff = yOff + 46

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
    for tabName, btn in pairs(state.Buttons) do
        local selected = state.Pages[tabName] and state.Pages[tabName].Visible
        btn.BackgroundColor3 = selected and (t.Select or t.Accent) or t.AccentLight
        btn.BackgroundTransparency = selected and 0 or 1
        btn.TextColor3 = selected and Color3.fromRGB(255, 255, 255) or t.Text
        local lbl = btn:FindFirstChild("_lbl")
        if lbl then lbl.TextColor3 = selected and Color3.fromRGB(255, 255, 255) or t.Text end
        local icon = btn:FindFirstChildOfClass("ImageLabel")
        if icon then icon.ImageColor3 = selected and Color3.fromRGB(255, 255, 255) or t.Text end
    end
    for _, page in pairs(state.Pages) do
        for _, pname in ipairs({ "_panel", "_panelR" }) do
            local panel = page:FindFirstChild(pname)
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
        local _stPg = type(getgenv) == "function" and getgenv().VAVILON_STORM or nil
        if _stPg and newPage and os.clock() < (_stPg.t or 0) and newPage:FindFirstChild("_panel") then
            newPage.Visible = true
            return
        end
    end
    if newPage then
        local oldPanel = newPage:FindFirstChild("_panel")
        local savedScroll = oldPanel and oldPanel.CanvasPosition or Vector2.new()
        local savedScrollR = Vector2.new()
        -- v214: keep the old panel VISIBLE while the new one builds - the tab
        -- used to sit empty for a couple of seconds on heavy pages
        if oldPanel then oldPanel.Name = "_panelOld" end
        local oldPanelR = newPage:FindFirstChild("_panelR")
        if oldPanelR then savedScrollR = oldPanelR.CanvasPosition oldPanelR.Name = "_panelROld" end
        for i2 = #state.Elements, 1, -1 do
            local e2 = state.Elements[i2]
            local lbl2 = e2 and e2.label
            if lbl2 and (not lbl2.Parent or not lbl2:IsDescendantOf(_pageHolder)) then table.remove(state.Elements, i2) end
        end
        local okBP, builtPanel = pcall(_buildPageContent, newPage, name)
        local _oldP = newPage:FindFirstChild("_panelOld")
        local _oldPR = newPage:FindFirstChild("_panelROld")
        if okBP then
            if _oldP then _oldP:Destroy() end
            if _oldPR then _oldPR:Destroy() end
        else
            -- v205: a failed build must not leave the page half-broken silently
            -- v214: restore the old panels, drop the broken partial build
            print("[Vavilon] page build error: " .. tostring(builtPanel):sub(1, 120))
            local _badP = newPage:FindFirstChild("_panel")
            if _badP then _badP:Destroy() end
            local _badPR = newPage:FindFirstChild("_panelR")
            if _badPR then _badPR:Destroy() end
            if _oldP then _oldP.Name = "_panel" builtPanel = _oldP end
            if _oldPR then _oldPR.Name = "_panelR" end
        end
        for i2 = #state.Elements, 1, -1 do
            local e2 = state.Elements[i2]
            local lbl2 = e2 and e2.label
            if lbl2 and (not lbl2.Parent or not lbl2:IsDescendantOf(_pageHolder)) then table.remove(state.Elements, i2) end
        end
        local rightPanel = newPage:FindFirstChild("_panelR")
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
            BackgroundColor3 = sel and (themes[state.Current].Select or themes[state.Current].Accent) or themes[state.Current].AccentLight,
            BackgroundTransparency = sel and 0 or 1
        }):Play()
        btn.TextColor3 = sel and Color3.fromRGB(255, 255, 255) or themes[state.Current].Text
        local icon = btn:FindFirstChildOfClass("ImageLabel")
        if icon then icon.ImageColor3 = sel and Color3.fromRGB(255, 255, 255) or themes[state.Current].Text end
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
            Silent = { Enabled = settings.Silent.Enabled, FOV = settings.Silent.FOV, Spread = settings.Silent.Spread, Wall = settings.Silent.Wall, Knock = settings.Silent.Knock, AimPart = settings.Silent.AimPart, ShowCircle = settings.Silent.ShowCircle, Mode = settings.Silent.Mode, Active = settings.Silent.Active, Bind = settings.Silent.Bind, Prediction = settings.Silent.Prediction, AutoPrediction = settings.Silent.AutoPrediction, PriorityOnly = settings.Silent.PriorityOnly, FastLead = settings.Silent.FastLead, VoidTarget = settings.Silent.VoidTarget },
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
            TriggerBot = { Enabled = settings.TriggerBot.Enabled, FOV = settings.TriggerBot.FOV, Delay = settings.TriggerBot.Delay, Bind = settings.TriggerBot.Bind },
            RapidFire = { Enabled = settings.RapidFire.Enabled, Floor = settings.RapidFire.Floor },
            Resolver = { Enabled = settings.Resolver.Enabled, Forgiveness = settings.Resolver.Forgiveness, Refresh = settings.Resolver.Refresh },
            Strafe = { Enabled = settings.Strafe.Enabled, Bind = settings.Strafe.Bind, Radius = settings.Strafe.Radius, Height = settings.Strafe.Height, Speed = settings.Strafe.Speed, SelectRadius = settings.Strafe.SelectRadius },
            HitSounds = { Enabled = settings.HitSounds.Enabled, Sound = settings.HitSounds.Sound, Volume = settings.HitSounds.Volume },
            HitEffect = { Enabled = settings.HitEffect.Enabled, Time = settings.HitEffect.Time, Color = col(settings.HitEffect.Color) },
            WorldVisuals = { Fullbright = settings.WorldVisuals.Fullbright, NoShadows = settings.WorldVisuals.NoShadows, AmbientEnabled = settings.WorldVisuals.AmbientEnabled, AmbientColor = col(settings.WorldVisuals.AmbientColor), Saturation = settings.WorldVisuals.Saturation },
            Avatar = { Headless = settings.Avatar.Headless, Korblox = settings.Avatar.Korblox, NoAccessories = settings.Avatar.NoAccessories },
            AntiStomp = { Enabled = settings.AntiStomp.Enabled },
            Sticky = { Enabled = settings.Sticky.Enabled },
            Misc = { InfJump = settings.Misc.InfJump, SaveReset = settings.Misc.SaveReset, ClickTP = settings.Misc.ClickTP, ClickTPBind = settings.Misc.ClickTPBind, NoClip = settings.Misc.NoClip, NoClipBind = settings.Misc.NoClipBind, ReturnDeath = settings.Misc.ReturnDeath, KeybindsHUD = settings.Misc.KeybindsHUD ~= false, KeybindsHUDActive = settings.Misc.KeybindsHUDActive ~= false, KeybindsHUDTransparency = settings.Misc.KeybindsHUDTransparency, TabsLayout = settings.Misc.TabsLayout },
            Sky = { Preset = settings.Sky.Preset, Custom = settings.Sky.Custom },
            Background = { Preset = settings.Background.Preset, Custom = settings.Background.Custom },
            UISound = { Enabled = settings.UISound.Enabled, Preset = settings.UISound.Preset, Volume = settings.UISound.Volume },
            CustomAvatar = { Enabled = settings.CustomAvatar.Enabled, Image = settings.CustomAvatar.Image, Name = settings.CustomAvatar.Name },
            TargetTags = targetTags,
            ESP = { Enabled = settings.ESP.Enabled, Bind = settings.ESP.Bind, Box = settings.ESP.Box, Name = settings.ESP.Name, Health = settings.ESP.Health, Armor = settings.ESP.Armor, Tracer = settings.ESP.Tracer, Distance = settings.ESP.Distance, Look = settings.ESP.Look, RenderDist = settings.ESP.RenderDist, ForceFrames = settings.ESP.ForceFrames, Color = col(settings.ESP.Color) },
            Speed = { Enabled = settings.Speed.Enabled, Value = settings.Speed.Value, Bind = settings.Speed.Bind },
            Jump = { Enabled = settings.Jump.Enabled, Value = settings.Jump.Value, Bind = settings.Jump.Bind },
            Spider = { Enabled = settings.Spider.Enabled, Value = settings.Spider.Value, Bind = settings.Spider.Bind },
            Hitbox = { Enabled = settings.Hitbox.Enabled, HeadSize = settings.Hitbox.HeadSize, Transparency = settings.Hitbox.Transparency, Color = col(settings.Hitbox.Color) },
            AutoArmor = { Enabled = settings.AutoArmor.Enabled },
            AutoTarget = { Enabled = settings.AutoTarget.Enabled, Range = settings.AutoTarget.Range },
            SpamStomp = { Enabled = settings.SpamStomp.Enabled },
            Shop = { Auto = settings.Shop.Auto, AmmoCount = settings.Shop.AmmoCount },
            Fog = { Color = col(settings.Fog.Color), Intensity = settings.Fog.Intensity, Contrast = settings.Fog.Contrast },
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
            if type(data.Silent.PriorityOnly) == "boolean" then settings.Silent.PriorityOnly = data.Silent.PriorityOnly end
            if type(data.Silent.FOV) == "number" then settings.Silent.FOV = data.Silent.FOV end
            if type(data.Silent.Spread) == "number" then settings.Silent.Spread = data.Silent.Spread end
            if data.Silent.Wall ~= nil then settings.Silent.Wall = data.Silent.Wall end
            if data.Silent.Knock ~= nil then settings.Silent.Knock = data.Silent.Knock end
            if type(data.Silent.AimPart) == "string" then settings.Silent.AimPart = data.Silent.AimPart end
            if data.Silent.ShowCircle ~= nil then settings.Silent.ShowCircle = data.Silent.ShowCircle end
            if type(data.Silent.Mode) == "string" then settings.Silent.Mode = data.Silent.Mode end
            if data.Silent.Enabled ~= nil then settings.Silent.Enabled = data.Silent.Enabled end
            -- v157: Active is now saved/loaded; old configs without it keep the legacy derive
            if data.Silent.Active ~= nil then settings.Silent.Active = data.Silent.Active == true and settings.Silent.Enabled == true else settings.Silent.Active = settings.Silent.Enabled == true and settings.Silent.Mode == "Always" or false end
            if type(data.Silent.Bind) == "string" then settings.Silent.Bind = data.Silent.Bind end
            if type(data.Silent.Prediction) == "number" then settings.Silent.Prediction = data.Silent.Prediction end
            if data.Silent.AutoPrediction ~= nil then settings.Silent.AutoPrediction = data.Silent.AutoPrediction end
            if data.Silent.FastLead ~= nil then settings.Silent.FastLead = data.Silent.FastLead and true or false end
            if data.Silent.VoidTarget ~= nil then settings.Silent.VoidTarget = data.Silent.VoidTarget and true or false end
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
                        state._accSetHidden(LocalPlayer.Character, true)
                    else
                        state._accSetHidden(LocalPlayer.Character, false)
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
        if type(data.TargetTags) == "table" then
            for k, tg in pairs(data.TargetTags) do
                local uid = tonumber(k)
                if uid and (tg == "whitelist" or tg == "priority") then state.PlayerTags[uid] = tg end
            end
        end
        if type(data.ESP) == "table" then
            if data.ESP.Enabled ~= nil then settings.ESP.Enabled = data.ESP.Enabled settings.ESP.Active = data.ESP.Enabled end
            if type(data.ESP.Bind) == "string" then settings.ESP.Bind = data.ESP.Bind end
            if data.ESP.ForceFrames ~= nil then settings.ESP.ForceFrames = data.ESP.ForceFrames and true or false end
            if data.ESP.Box ~= nil then settings.ESP.Box = data.ESP.Box end
            if data.ESP.Name ~= nil then settings.ESP.Name = data.ESP.Name end
            if data.ESP.Health ~= nil then settings.ESP.Health = data.ESP.Health end
            if data.ESP.Armor ~= nil then settings.ESP.Armor = data.ESP.Armor end
            if data.ESP.Tracer ~= nil then settings.ESP.Tracer = data.ESP.Tracer end
            if data.ESP.Distance ~= nil then settings.ESP.Distance = data.ESP.Distance end
            if data.ESP.Look ~= nil then settings.ESP.Look = data.ESP.Look end
            if type(data.ESP.RenderDist) == "number" then settings.ESP.RenderDist = data.ESP.RenderDist end
            settings.ESP.Color = col2(data.ESP.Color, settings.ESP.Color)
        end
        if type(data.Speed) == "table" then
            if data.Speed.Enabled ~= nil then settings.Speed.Enabled = data.Speed.Enabled settings.Speed.Active = data.Speed.Enabled end
            if type(data.Speed.Value) == "number" then settings.Speed.Value = data.Speed.Value end
            if type(data.Speed.Bind) == "string" then settings.Speed.Bind = data.Speed.Bind end
        end
        if type(data.Jump) == "table" then
            if data.Jump.Enabled ~= nil then settings.Jump.Enabled = data.Jump.Enabled settings.Jump.Active = data.Jump.Enabled end
            if type(data.Jump.Value) == "number" then settings.Jump.Value = data.Jump.Value end
            if type(data.Jump.Bind) == "string" then settings.Jump.Bind = data.Jump.Bind end
        end
        if type(data.Spider) == "table" then
            if data.Spider.Enabled ~= nil then settings.Spider.Enabled = data.Spider.Enabled settings.Spider.Active = data.Spider.Enabled end
            if type(data.Spider.Value) == "number" then settings.Spider.Value = data.Spider.Value end
            if type(data.Spider.Bind) == "string" then settings.Spider.Bind = data.Spider.Bind end
        end
        if type(data.Hitbox) == "table" then
            if data.Hitbox.Enabled ~= nil then settings.Hitbox.Enabled = data.Hitbox.Enabled end
            if type(data.Hitbox.HeadSize) == "number" then settings.Hitbox.HeadSize = data.Hitbox.HeadSize end
            if type(data.Hitbox.Transparency) == "number" then settings.Hitbox.Transparency = data.Hitbox.Transparency end
            settings.Hitbox.Color = col2(data.Hitbox.Color, settings.Hitbox.Color)
        end
        if type(data.AutoArmor) == "table" then
            if data.AutoArmor.Enabled ~= nil then settings.AutoArmor.Enabled = data.AutoArmor.Enabled end
        end
        if type(data.AutoTarget) == "table" then
            if data.AutoTarget.Enabled ~= nil then settings.AutoTarget.Enabled = data.AutoTarget.Enabled end
            if type(data.AutoTarget.Range) == "number" then settings.AutoTarget.Range = data.AutoTarget.Range end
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
            if data.Misc.SaveReset ~= nil then settings.Misc.SaveReset = data.Misc.SaveReset end
            if data.Misc.ClickTP ~= nil then settings.Misc.ClickTP = data.Misc.ClickTP end
            -- v203: keybinds HUD visibility
            if data.Misc.KeybindsHUD ~= nil then settings.Misc.KeybindsHUD = data.Misc.KeybindsHUD end
            if data.Misc.KeybindsHUDActive ~= nil then settings.Misc.KeybindsHUDActive = data.Misc.KeybindsHUDActive end
            if data.Misc.KeybindsHUDTransparency ~= nil then settings.Misc.KeybindsHUDTransparency = data.Misc.KeybindsHUDTransparency end
            if data.Misc.TabsLayout ~= nil then
                settings.Misc.TabsLayout = data.Misc.TabsLayout
                pcall(function() if state._applyTabLayout then state._applyTabLayout(settings.Misc.TabsLayout) end end)
            end
            if type(data.Misc.ClickTPBind) == "string" then settings.Misc.ClickTPBind = data.Misc.ClickTPBind end
            if data.Misc.NoClip ~= nil then settings.Misc.NoClip = data.Misc.NoClip settings.Misc.NoClipActive = data.Misc.NoClip end
            if data.Misc.ReturnDeath ~= nil then settings.Misc.ReturnDeath = data.Misc.ReturnDeath and true or false end
            if type(data.Misc.NoClipBind) == "string" then settings.Misc.NoClipBind = data.Misc.NoClipBind end
        end
        if type(data.Strafe) == "table" then
            if type(data.Strafe.Bind) == "string" then settings.Strafe.Bind = data.Strafe.Bind end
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
            if type(data.TriggerBot.Delay) == "number" then settings.TriggerBot.Delay = data.TriggerBot.Delay end
            if type(data.TriggerBot.Bind) == "string" then settings.TriggerBot.Bind = data.TriggerBot.Bind end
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
    if _vis then
        pcall(_vis.applyWorldVisuals)
    end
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

state.ShopGuns = { "Glock", "Silencer", "SMG", "Shotgun", "Tactical Shotgun", "Double-Barrel SG", "Rifle", "AK47", "Drum Gun", "Revolver", "Flamethrower" }

local _tabList = {
    "Combat", "Rage", "Shop", "Visuals", "SkyBox", "Misc", "Whitelist",
    "Avatar", "Skin Changer",
    "Theme", "Settings", "Configs", "Session"
}

local _tabIcons = {
    Combat = "rbxassetid://10734975692",
    Shop = "rbxassetid://10734952273",
    Rage = "rbxassetid://10723396107",
    Visuals = "rbxassetid://10734920149",
    SkyBox = "rbxassetid://10709805477",
    Misc = "rbxassetid://10723424838",
    Whitelist = "rbxassetid://10734920149",
    Avatar = "rbxassetid://10734920149",
    ["Skin Changer"] = "rbxassetid://10734975486",
    Theme = "rbxassetid://10734910430",
    Settings = "rbxassetid://10734950309",
    Configs = "rbxassetid://10734941499",
    Session = "rbxassetid://10723396107",
}

task.spawn(function()
    local _preloadIcons = {}
    for _, v in pairs(_tabIcons) do table.insert(_preloadIcons, v) end
    pcall(function() services.ContentProvider:PreloadAsync(_preloadIcons) end)
end)

local _tabDescriptions = {
    Combat = "Silent aim, camlock and hitbox",
    Rage = "Orbit, Resolver, Wall Bang, hitbox expander",
    Shop = "Buy guns and auto buy after death",
    Visuals = "Hit sounds, hit effect color, world visuals",
    SkyBox = "Fog, custom sky, contrast",
    Misc = "Speed, jump, spider, ESP, anti stomp",
    Whitelist = "Whitelist and priority players",
    Avatar = "Headless and Korblox leg",
    ["Skin Changer"] = "Skins apply live to held weapons",
    Theme = "Accent color for the interface",
    Settings = "Menu keybind",
    Configs = "Save and load your setup",
    Session = "Live stats, protections and event log",
}

-- v225: page render goes through the storm guard too - the checkbox/slider
-- factories showed up in the C stack overflow traces while a render was
-- running under a saturated C stack
do
    local _showPageImpl = _showPage
    _showPageFn = function(tab)
        local _stE = type(getgenv) == "function" and getgenv().VAVILON_STORM or nil
        if _stE and os.clock() < (_stE.t or 0) then return end
        local _okP, _errP = pcall(_showPageImpl, tab)
        if not _okP then
            local _scMsg = tostring(_errP)
            if _scMsg:find("stack overflow", 1, true) then
                state._sfyStorm(_scMsg)
            else
                warn("[Vavilon] page render error:", _scMsg)
            end
        end
    end
end

for _tabIdx, tabName in ipairs(_tabList) do
    local btn = Instance.new("TextButton")
    btn.Name = tabName .. "_btn"
    btn.LayoutOrder = _tabIdx
    btn.Size = UDim2.new(1, 0, 0, 34)
    btn.BackgroundColor3 = themes["Dark"].Select or themes["Dark"].Accent
    btn.BackgroundTransparency = 1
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

    -- v201: hover glow + click ripple on tab buttons
    btn.MouseEnter:Connect(function()
        _playHover()
        pcall(function()
            if state.CurrentTab == tabName then return end
            services.TweenService:Create(btn, TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 0.6, BackgroundColor3 = themes[state.Current].Accent }):Play()
            services.TweenService:Create(_btnLbl, TweenInfo.new(0.15), { TextColor3 = Color3.fromRGB(255, 255, 255) }):Play()
            services.TweenService:Create(_btnIcon, TweenInfo.new(0.15), { ImageColor3 = Color3.fromRGB(255, 255, 255) }):Play()
        end)
    end)
    btn.MouseLeave:Connect(function()
        pcall(function()
            if state.CurrentTab == tabName then return end
            services.TweenService:Create(btn, TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 1, BackgroundColor3 = themes[state.Current].AccentLight }):Play()
            services.TweenService:Create(_btnLbl, TweenInfo.new(0.15), { TextColor3 = themes[state.Current].Text }):Play()
            services.TweenService:Create(_btnIcon, TweenInfo.new(0.15), { ImageColor3 = themes[state.Current].Text }):Play()
        end)
    end)
    btn.MouseButton1Click:Connect(function()
        _playClick()
        state._ripple(btn)
        _showPage(tabName)
    end)
end

-- v207: tabs layout switcher - Side (classic left sidebar) or Top (horizontal bar)
state._applyTabLayout = function(mode)
    local top = (mode == "Top")
    if top then
        _sidebar.Size = UDim2.new(1, 0, 0, 52)
        _sidebarLine.Visible = false
        _tabRow.Position = UDim2.new(0, 200, 0, 8)
        _tabRow.Size = UDim2.new(1, -260, 0, 38)
        _tabRow.AutomaticCanvasSize = Enum.AutomaticSize.X
        _tabRow.CanvasSize = UDim2.new(0, 0, 0, 0)
        _tabRow.ScrollingDirection = Enum.ScrollingDirection.X
        _tabLayout.FillDirection = Enum.FillDirection.Horizontal
        _tabRowPad.PaddingBottom = UDim.new(0, 0)
        _content.Size = UDim2.new(1, -30, 1, -78)
        _content.Position = UDim2.new(0, 15, 0, 64)
    else
        _sidebar.Size = UDim2.new(0, 205, 1, 0)
        _sidebarLine.Visible = true
        _tabRow.Position = UDim2.new(0, 8, 0, 78)
        _tabRow.Size = UDim2.new(1, -16, 1, -148)
        _tabRow.AutomaticCanvasSize = Enum.AutomaticSize.Y
        _tabRow.CanvasSize = UDim2.new(0, 0, 0, 0)
        _tabRow.ScrollingDirection = Enum.ScrollingDirection.Y
        _tabLayout.FillDirection = Enum.FillDirection.Vertical
        _tabRowPad.PaddingBottom = UDim.new(0, 6)
        _content.Size = UDim2.new(1, -229, 1, -60)
        _content.Position = UDim2.new(0, 217, 0, 12)
    end
    -- v209: fixed-width pills with real gaps (AutomaticSize made them stretch
    -- and melt into each other); the footer avatar/name/fps hide in Top mode
    -- because the bottom-left area is page content there
    pcall(function()
        _footerAvatar.Visible = not top
        _footerName.Visible = not top
        if state._statsLineRef then state._statsLineRef.Visible = not top end
    end)
    _tabLayout.Padding = top and UDim.new(0, 8) or UDim.new(0, 4)
    for _atli, _atlName in ipairs(_tabList) do
        local btn = state.Buttons[_atlName]
        if btn then
            if top then
                -- v210: width fits the label so the text never overflows/runs
                btn.AutomaticSize = Enum.AutomaticSize.None
                btn.Size = UDim2.new(0, 44 + math.floor(string.len(_atlName) * 8.5), 0, 36)
            else
                btn.AutomaticSize = Enum.AutomaticSize.None
                btn.Size = UDim2.new(1, 0, 0, 34)
            end
        end
    end
    if state.CurrentTab then pcall(_showPage, state.CurrentTab) end
end
pcall(function() if settings.Misc.TabsLayout == "Top" then state._applyTabLayout("Top") end end)

-- v201: welcome feedback once the whole UI is up
pcall(function()
    if state._toast then
        state._toast("Vavilon " .. tostring(state.Version) .. " loaded", themes[state.Current].Accent)
        task.delay(0.4, function()
            pcall(function() if state._toast then state._toast("Menu key: " .. tostring(settings.MenuKey), themes[state.Current].AccentLight) end end)
        end)
    end
end)

table.insert(state.Connections, services.RunService.RenderStepped:Connect(CTN_NO_VIRTUALIZE(function()
    if settings.Silent.Enabled then pcall(_silentTrack) end
    _updateFovCircle()
end)))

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
state._asEngage = function(char, via)
    if not (char and settings.AntiStomp.Enabled) then return end
    if state._asEngaged then return end
    if type(getgenv) == "function" and getgenv().VAVILON_GEN ~= state._gen then
        print("[Vavilon] Anti Stomp: stale instance blocked (gen " .. tostring(state._gen) .. ")")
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
    print("[Vavilon] Anti Stomp: engaged (force reset, via " .. tostring(via) .. ")")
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
    -- v191: enforcement, same as the C++ source re-writing every 20ms -
    -- while the body is in K.O keep the death flags asserted every Heartbeat
    -- so nothing (regen, Framework races) un-kills it before respawn.
    if state._asEngaged and _ako and _ako.Value == true and _ase then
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
        local _koConn
        _koConn = ko:GetPropertyChangedSignal("Value"):Connect(function()
            if type(getgenv) == "function" and getgenv().VAVILON_GEN ~= state._gen then
                pcall(function() _koConn:Disconnect() end)
                return
            end
            if ko.Value == true then
                if settings.AntiStomp.Enabled then
                    state._asEngage(char, "event")
                elseif not state._asKoWarned then
                    state._asKoWarned = true
                    print("[Vavilon] Anti Stomp: K.O detected but Anti Stomp is disabled")
                end
            else
                state._asEngaged = nil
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
end)))

local _hbFrame = 0
-- v173: kept on state (not a local) - the main function was already at the 200-local limit
state._hbRestore = function(root, c, name)
    state.HitboxCache[root] = nil
    pcall(function()
        root.Size = c.ors or Vector3.new(2, 2, 1)
        root.Transparency = 1
        root.Material = Enum.Material.Plastic
        root.CanCollide = (c.occ ~= nil) and c.occ or true
        root.CanQuery = true
    end)
    if c.ol and c.ol ~= true then pcall(function() c.ol:Destroy() end) end
    if name and os.clock() - (state._hbLastLog or 0) >= 5 then
        state._hbLastLog = os.clock()
        print("[Vavilon] Hitbox: restored " .. name)
    end
end
-- v174: a body is only safe to Size-restore when it is STABLE: alive, standing,
-- not grabbed, not knocked and not mid-ragdoll. Writing HRP Size into an actively
-- ragdolling assembly (a body that was just thrown or knocked before the K.O flag
-- replicates) mangles it into "plasticine" - the eject path used to do exactly
-- that to every cached body at once.
state._hbStable = function(pl, root)
    local char = pl and pl.Character
    if not (char and root and root.Parent == char) then return false end
    if _camIsGrabbed(pl) then return false end
    local be = char:FindFirstChild("BodyEffects")
    local ko = be and (be:FindFirstChild("K.O") or be:FindFirstChild("KO"))
    if ko and ko.Value then return false end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if not (hum and hum.Health > 0) then return false end
    if hum.PlatformStand then return false end
    local st = hum:GetState()
    if st == Enum.HumanoidStateType.Ragdoll or st == Enum.HumanoidStateType.FallingDown or st == Enum.HumanoidStateType.Physics or st == Enum.HumanoidStateType.GettingUp then return false end
    return true
end
table.insert(state.Connections, services.RunService.RenderStepped:Connect(CTN_NO_VIRTUALIZE(function()
    if not settings.Hitbox.Enabled and not next(state.HitboxCache) then return end
    _hbFrame = _hbFrame + 1
    if _hbFrame % 2 ~= 0 then return end
    for _, v in pairs(services.Players:GetPlayers()) do
        if v ~= LocalPlayer and v.Character then
            local root = v.Character:FindFirstChild("HumanoidRootPart")
            if root then
                local c = state.HitboxCache[root]
                -- v173: the grab check now gates the WHOLE loop body, not just the
                -- expand branch. The old code protected grabbed players from being
                -- EXPANDED (v148) but the restore branch below still rewrote their
                -- HRP mid-grab - the exact grab-assembly collapse documented in v159,
                -- and the prime remaining "plasticine" trigger when nearby players
                -- get grabbed and thrown.
                local grabbed = _camIsGrabbed(v)
                if not grabbed and settings.Hitbox.Enabled and _tagOf(v) ~= "whitelist" then
                    local hum = v.Character:FindFirstChildOfClass("Humanoid")
                    local hbe = v.Character:FindFirstChild("BodyEffects")
                    local hko = hbe and (hbe:FindFirstChild("K.O") or hbe:FindFirstChild("KO"))
                    if hum and hum.Health > 0 and not (hko and hko.Value) then
                        if not c then
                            c = { ors = nil, color = nil, ol = false, occ = nil }
                            state.HitboxCache[root] = c
                        end
                        if c.ors == nil then c.ors = root.Size end
                        if c.occ == nil then c.occ = root.CanCollide end
                        local big = settings.Hitbox.HeadSize
                        if root.Size.X ~= big then
                            root.Size = Vector3.new(big, big, big)
                        end
                        root.CanCollide = false
                        if not root.CanQuery then root.CanQuery = true end
                        if root.Transparency ~= settings.Hitbox.Transparency then
                            root.Transparency = settings.Hitbox.Transparency
                        end
                        if c.color ~= settings.Hitbox.Color or root.Color ~= settings.Hitbox.Color then
                            c.color = settings.Hitbox.Color
                            root.Color = settings.Hitbox.Color
                            root.Material = Enum.Material.Neon
                        end
                        local ol = c.ol
                        if ol == false then
                            ol = root:FindFirstChild("_vavilonOutline")
                            if not ol then
                                ol = Instance.new("SelectionBox")
                                ol.Name = "_vavilonOutline"
                                ol.Adornee = root
                                ol.LineThickness = 0.05
                                ol.Color3 = Color3.fromRGB(0, 0, 0)
                                ol.Parent = root
                            end
                            c.ol = ol
                        end
                    else
                        -- v173: dead/knocked - RESTORE the original HRP immediately
                        -- instead of the v164 drop-only. Leaving the GIANT expanded
                        -- HRP inside the ragdoll assembly made every knock ragdoll
                        -- form around a huge invisible box - the "plasticine" look
                        -- with parts flying off (v150). Restoring returns our local
                        -- geometry to the size the server ALWAYS used, which repairs
                        -- the assembly instead of mangling it; the v164 no-write rule
                        -- was concluded while the grab-restore bug above and the
                        -- broken anti-stomp variants were still active (confounded).
                        if c then state._hbRestore(root, c, v.Name) end
                    end
                elseif c then
                    if grabbed then
                        -- v173: carried player - keep the cache, restore on release
                    else
                        state._hbRestore(root, c, v.Name)
                    end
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

local _arSpawnCycle = false
local _arPending = false
table.insert(state.Connections, LocalPlayer.CharacterAdded:Connect(function(char)
    _arSpawnCycle = true
    _arPending = false
    task.delay(10, function()
        if LocalPlayer.Character == char then _arSpawnCycle = false end
    end)
end))
task.spawn(function()
    while true do
        task.wait(0.5)
        if not settings.Misc.SaveReset then
            _arPending = false
        else
            local char = LocalPlayer.Character
            if char then
                local ff = char:FindFirstChildOfClass("ForceField")
                if _arSpawnCycle then
                    if not ff then _arSpawnCycle = false end
                elseif ff then
                    _arPending = true
                elseif _arPending then
                    _arPending = false
                    local h = char:FindFirstChildOfClass("Humanoid")
                    if h and h.Health > 0 then h.Health = 0 end
                end
            end
        end
    end
end)
table.insert(state.Connections, services.RunService.RenderStepped:Connect(CTN_NO_VIRTUALIZE(function()
    if not settings.Avatar.Korblox and not next(state.KorbloxCache) then return end
    local _nowK = os.clock()
    if _nowK < (state.KorbloxNext or 0) then return end
    state.KorbloxNext = _nowK + 0.1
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
                    if p.Transparency ~= 1 then p.Transparency = 1 end
                elseif kc then
                    p.Material = kc.mat
                    p.Color = kc.col
                    p.Transparency = kc.tr or 0
                    state.KorbloxCache[p] = nil
                end
            end
        end
    end
end)))

local function _espText(v, tag, hum, showHp, showDist, myRoot, root)
    local txt = v.Name
    if showHp and hum then
        txt = txt .. " " .. tostring(math.round(hum.Health)) .. "hp"
    end
    if showDist and myRoot then
        txt = txt .. " [" .. tostring(math.floor((myRoot.Position - root.Position).Magnitude + 0.5)) .. "m]"
    end
    if tag == "priority" then
        txt = "[PRI] " .. txt
    elseif tag == "whitelist" then
        txt = "[WL] " .. txt
    end
    return txt
end

local _espBlack = Color3.fromRGB(0, 0, 0)
local _espWasOn = false
local _espFrame = 0
local _espInsetY = 0

local function _frameLine()
    local f = Instance.new("Frame")
    f.BorderSizePixel = 0
    f.BackgroundColor3 = Color3.fromRGB(255, 0, 0)
    f.Visible = false
    f.ZIndex = 50
    f.Parent = ScreenGui
    local o = { Thickness = 2 }
    local function _apply()
        local fr, to = o.From, o.To
        if fr and to then
            local dx, dy = to.X - fr.X, to.Y - fr.Y
            local len = math.sqrt(dx * dx + dy * dy)
            local th = math.max(o.Thickness or 2, 1)
            if len < 1 then len = 1 end
            if len < th then th = len end
            f.AnchorPoint = Vector2.new(0, 0.5)
            f.Rotation = math.deg(math.atan2(dy, dx))
            f.Position = UDim2.new(0, fr.X, 0, fr.Y - _espInsetY)
            f.Size = UDim2.new(0, len, 0, th)
        end
    end
    return setmetatable(o, {
        __index = function(_, k)
            if k == "Visible" then return f.Visible end
            if k == "Color" then return f.BackgroundColor3 end
            if k == "Transparency" then return f.BackgroundTransparency end
            if k == "Remove" then return function() f:Destroy() end end
            return nil
        end,
        __newindex = function(_, k, v)
            if k == "Visible" then f.Visible = v return end
            if k == "Color" then f.BackgroundColor3 = v return end
            if k == "Transparency" then f.BackgroundTransparency = v return end
            if k == "Thickness" then o.Thickness = v _apply() return end
            rawset(o, k, v)
            if k == "From" or k == "To" then _apply() end
        end,
    })
end

local function _frameSquare(transp)
    local f = Instance.new("Frame")
    f.BorderSizePixel = 0
    f.BackgroundColor3 = Color3.fromRGB(255, 0, 0)
    f.BackgroundTransparency = transp
    f.Visible = false
    f.ZIndex = 50
    f.Parent = ScreenGui
    local o = {}
    return setmetatable(o, {
        __index = function(_, k)
            if k == "Visible" then return f.Visible end
            if k == "Color" then return f.BackgroundColor3 end
            if k == "Remove" then return function() f:Destroy() end end
            return nil
        end,
        __newindex = function(_, k, v)
            if k == "Visible" then f.Visible = v return end
            if k == "Color" then f.BackgroundColor3 = v return end
            if k == "Filled" or k == "Transparency" or k == "Thickness" then return end
            if k == "Position" then f.Position = UDim2.new(0, v.X, 0, v.Y - _espInsetY) return end
            if k == "Size" then f.Size = UDim2.new(0, math.max(v.X, 1), 0, math.max(v.Y, 1)) return end
        end,
    })
end

local function _espNewLine()
    if state.ESPDrawApi == nil then
        local okL = false
        if not settings.ESP.ForceFrames and type(Drawing) ~= "nil" then
            pcall(function()
                local t = Drawing.new("Line")
                t.Visible = false
                okL = true
            end)
        end
        state.ESPDrawApi = okL
        print("[Vavilon] ESP render: " .. (state.ESPDrawApi and "Drawing API" or "frame fallback (Drawing.new unavailable)"))
    end
    if not state.ESPDrawApi then
        return _frameLine()
    end
    local d = Drawing.new("Line")
    local _reg = type(getgenv) == "function" and getgenv().VAVILON_DRAWINGS
    if type(_reg) == "table" then _reg[#_reg + 1] = d end
    d.Thickness = 2
    d.Visible = false
    local o = {}
    return setmetatable(o, {
        __index = function(_, k)
            if k == "Visible" then return d.Visible end
            if k == "Color" then return d.Color end
            if k == "Remove" then return function() d:Remove() end end
            return nil
        end,
        __newindex = function(_, k, v)
            if k == "Visible" then d.Visible = v return end
            if k == "Color" then d.Color = v return end
            if k == "Thickness" then d.Thickness = v return end
            if k == "Transparency" then d.Transparency = v return end
            if k == "From" then d.From = v return end
            if k == "To" then d.To = v return end
            rawset(o, k, v)
        end,
    })
end

local function _espNewSquare(filled, transp)
    if state.ESPDrawApi == nil then
        local okS = false
        if type(Drawing) ~= "nil" then
            pcall(function()
                local t = Drawing.new("Line")
                t.Visible = false
                okS = true
            end)
        end
        state.ESPDrawApi = okS
    end
    if not state.ESPDrawApi then
        return _frameSquare(transp)
    end
    local d = Drawing.new("Square")
    local _reg = type(getgenv) == "function" and getgenv().VAVILON_DRAWINGS
    if type(_reg) == "table" then _reg[#_reg + 1] = d end
    d.Filled = filled and true or false
    d.Thickness = 1
    d.Transparency = transp or 1
    d.Visible = false
    local o = {}
    return setmetatable(o, {
        __index = function(_, k)
            if k == "Visible" then return d.Visible end
            if k == "Color" then return d.Color end
            if k == "Remove" then return function() d:Remove() end end
            return nil
        end,
        __newindex = function(_, k, v)
            if k == "Visible" then d.Visible = v return end
            if k == "Color" then d.Color = v return end
            if k == "Position" then d.Position = v return end
            if k == "Size" then d.Size = v return end
            if k == "Filled" or k == "Transparency" or k == "Thickness" then d[k] = v return end
            rawset(o, k, v)
        end,
    })
end

local function _espNewText()
    if state.ESPDrawApi == nil then
        local okT = false
        if type(Drawing) ~= "nil" then
            pcall(function()
                local t = Drawing.new("Line")
                t.Visible = false
                okT = true
            end)
        end
        state.ESPDrawApi = okT
    end
    if state.ESPDrawApi then
        local d = Drawing.new("Text")
        local _reg = type(getgenv) == "function" and getgenv().VAVILON_DRAWINGS
        if type(_reg) == "table" then _reg[#_reg + 1] = d end
        d.Size = 14
        d.Center = true
        d.Outline = true
        d.Visible = false
        pcall(function() d.Font = 2 end)
        local o = {}
        return setmetatable(o, {
            __index = function(_, k)
                if k == "Visible" then return d.Visible end
                if k == "Color" then return d.Color end
                if k == "Text" then return d.Text end
                if k == "Remove" then return function() d:Remove() end end
                return nil
            end,
            __newindex = function(_, k, v)
                if k == "Visible" then d.Visible = v return end
                if k == "Color" then d.Color = v return end
                if k == "Text" then d.Text = v return end
                if k == "Position" then d.Position = v return end
                rawset(o, k, v)
            end,
        })
    end
    local t = Instance.new("TextLabel")
    t.BackgroundTransparency = 1
    t.Font = Enum.Font.GothamBold
    t.TextSize = 14
    t.TextStrokeTransparency = 0.35
    t.TextXAlignment = Enum.TextXAlignment.Center
    t.Size = UDim2.new(0, 160, 0, 14)
    t.Visible = false
    t.ZIndex = 51
    t.Parent = ScreenGui
    local o = {}
    return setmetatable(o, {
        __index = function(_, k)
            if k == "Visible" then return t.Visible end
            if k == "Color" then return t.TextColor3 end
            if k == "Text" then return t.Text end
            if k == "Remove" then return function() t:Destroy() end end
            return nil
        end,
        __newindex = function(_, k, v)
            if k == "Visible" then t.Visible = v return end
            if k == "Color" then t.TextColor3 = v return end
            if k == "Text" then t.Text = v return end
            if k == "Position" then t.Position = UDim2.new(0, v.X - 80, 0, v.Y - _espInsetY) return end
            rawset(o, k, v)
        end,
    })
end

local _espHideDraw; _espHideDraw = CTN_NO_VIRTUALIZE(function(o)
    local d = o.d
    if not d then return end
    local c = d.c
    for i = 1, 8 do
        if c[i].Visible then c[i].Visible = false end
    end
    if d.hb.Visible then d.hb.Visible = false end
    if d.hf.Visible then d.hf.Visible = false end
    if d.ab.Visible then d.ab.Visible = false end
    if d.af.Visible then d.af.Visible = false end
    if d.tr.Visible then d.tr.Visible = false end
    if d.ll.Visible then d.ll.Visible = false end
    if d.tx.Visible then d.tx.Visible = false end
    if d.ix.Visible then d.ix.Visible = false end
end)

local function _espDestroy(o)
    if o.d then
        pcall(function()
            -- v198: never Remove - hide only (Remove correlates with the
            -- replication drop, both at eject and on respawn pool swaps)
            for i = 1, 8 do
                o.d.c[i].Visible = false
            end
            for _, k in ipairs({ "hb", "hf", "ab", "af", "tr", "ll", "tx", "ix" }) do
                o.d[k].Visible = false
            end
        end)
        o.d = nil
    end
end

local _espText; _espText = CTN_NO_VIRTUALIZE(function(v, tag, hum, showHp, showArmor, showDist, myRoot, root)
    local parts = {}
    if showHp and hum then
        parts[#parts + 1] = tostring(math.round(hum.Health)) .. "hp"
    end
    if showArmor then
        local be = v.Character and v.Character:FindFirstChild("BodyEffects")
        local ar = be and be:FindFirstChild("Armor")
        if ar then
            parts[#parts + 1] = tostring(math.round(ar.Value)) .. "ar"
        end
    end
    if showDist and myRoot then
        parts[#parts + 1] = tostring(math.floor((myRoot.Position - root.Position).Magnitude + 0.5)) .. "st"
    end
    return table.concat(parts, " | ")
end)

table.insert(state.Connections, services.RunService.RenderStepped:Connect(CTN_NO_VIRTUALIZE(function()
    local okESP, espErr = pcall(function()
    local espOn = settings.ESP.Enabled and settings.ESP.Active
    if not espOn then
        if _espWasOn then
            _espWasOn = false
            state.EspWasOnMirror = false
            for _, o in pairs(state.ESPPool) do
                _espHideDraw(o)
            end
        end
        return
    end
    _espWasOn = true
    if state.EspForceRebuild then
        state.EspForceRebuild = nil
        state.EspPoolRebuild = 0
    end
    if not state.EspWasOnMirror then
        state.EspWasOnMirror = true
        state.EspPoolRebuild = 0
    end
    do
        local _nowE = os.clock()
        if _nowE - _espFrame < 0.025 then return end
        _espFrame = _nowE
    end
    do
        local _nowR = os.clock()
        -- v197: the 15s periodic rebuild is GONE for Drawing mode - it
        -- destroyed and recreated 16*N drawings in one frame every 15s
        -- mid-session (the ESP 12->11->1 decay in the v196 log) and grew
        -- the eject drain to 1026 objects. Pool entries are now only
        -- rebuilt when a player respawns (o.root ~= root) or leaves.
        if state.ESPDrawApi == false and _nowR >= (state.EspPoolRebuild or 0) then
            state.EspPoolRebuild = _nowR + 60
            for _, o in pairs(state.ESPPool) do _espDestroy(o) end
            state.ESPPool = {}
        end
    end
    local espBox = settings.ESP.Box
    local espName = settings.ESP.Name
    local espHealth = settings.ESP.Health
    local espArmor = settings.ESP.Armor
    local espDist = settings.ESP.Distance
    local espTracer = settings.ESP.Tracer
    local espLook = settings.ESP.Look
    local cam = workspace.CurrentCamera
    if not cam then return end
    local camPos = cam.CFrame.Position
    local vp = cam.ViewportSize
    local fovTan = math.tan(math.rad(cam.FieldOfView / 2))
    do
        local gi = services.GuiService:GetGuiInset()
        _espInsetY = gi.Y
    end
    local myRoot = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
    for _, v in pairs(services.Players:GetPlayers()) do
        if v ~= LocalPlayer then
            local o = state.ESPPool[v.UserId]
            if v.Character then
                local char = v.Character
                local root = (o and o.root and o.root.Parent == char) and o.root or char:FindFirstChild("HumanoidRootPart")
                if root then
                    local tag = _tagOf(v)
                    local espColor = settings.ESP.Color
                    if tag == "priority" then
                        espColor = Color3.fromRGB(255, 200, 90)
                    elseif tag == "whitelist" then
                        espColor = Color3.fromRGB(80, 255, 180)
                    elseif tag == "autotarget" then
                        espColor = Color3.fromRGB(255, 90, 90)
                    end
                    if not o or o.root ~= root then
                        if o then _espDestroy(o) end
                        o = { root = root, lastText = nil, lastInfo = nil, lastColor = nil, nextText = 0, nextInfo = 0, lastHpKey = -1 }
                        local d = { c = {} }
                        for i = 1, 8 do d.c[i] = _espNewLine() end
                        for i = 1, 8 do d.c[i].Thickness = 3 end
                        for i = 1, 8 do d.c[i].From = Vector2.new(-50, -50) d.c[i].To = Vector2.new(-50, -50) end
                        d.hb = _espNewSquare(true, 0.6)
                        d.hb.Color = _espBlack
                        d.hf = _espNewSquare(true, 1)
                        d.ab = _espNewSquare(true, 0.6)
                        d.ab.Color = _espBlack
                        d.af = _espNewSquare(true, 1)
                        d.af.Color = Color3.fromRGB(52, 131, 235)
                        d.tr = _espNewLine()
                        d.tr.Thickness = 1
                        d.tr.Transparency = 0.25
                        d.ll = _espNewLine()
                        d.ll.Thickness = 1
                        d.tr.From = Vector2.new(-50, -50)
                        d.tr.To = Vector2.new(-50, -50)
                        d.ll.From = Vector2.new(-50, -50)
                        d.ll.To = Vector2.new(-50, -50)
                        d.tx = _espNewText()
                        d.ix = _espNewText()
                        d.tx.Position = Vector2.new(-50, -50)
                        d.ix.Position = Vector2.new(-50, -50)
                        o.d = d
                        state.ESPPool[v.UserId] = o
                    end
                    o.root = root
                    local hum = o.hum
                    if not (hum and hum.Parent == char) then
                        hum = char:FindFirstChildOfClass("Humanoid")
                        o.hum = hum
                    end
                    if o.lastColor ~= espColor then
                        o.lastColor = espColor
                        o.d.tx.Color = espColor
                        o.d.ix.Color = espColor
                    end
                    local d = o.d
                    local alive = not hum or hum.Health > 0
                    local pos2d, onScr = cam:WorldToViewportPoint(root.Position)
                    local pdOk = not myRoot or (myRoot.Position - root.Position).Magnitude <= settings.ESP.RenderDist
                    if alive and onScr and pdOk then
                        local distV = (camPos - root.Position).Magnitude
                        local boxH = math.clamp(6.5 * (vp.Y / 2) / (fovTan * distV), 24, 900)
                        local boxW = boxH * 0.7
                        local x0 = pos2d.X - boxW / 2
                        local y0 = pos2d.Y - boxH / 2
                        local x1 = x0 + boxW
                        local y1 = y0 + boxH
                        local cl = math.clamp(boxH / 3.2, 8, 90)
                        if espBox then
                            local c = d.c
                            c[1].From = Vector2.new(x0, y0) c[1].To = Vector2.new(x0 + cl, y0)
                            c[2].From = Vector2.new(x0, y0) c[2].To = Vector2.new(x0, y0 + cl)
                            c[3].From = Vector2.new(x1, y0) c[3].To = Vector2.new(x1 - cl, y0)
                            c[4].From = Vector2.new(x1, y0) c[4].To = Vector2.new(x1, y0 + cl)
                            c[5].From = Vector2.new(x0, y1) c[5].To = Vector2.new(x0 + cl, y1)
                            c[6].From = Vector2.new(x0, y1) c[6].To = Vector2.new(x0, y1 - cl)
                            c[7].From = Vector2.new(x1, y1) c[7].To = Vector2.new(x1 - cl, y1)
                            c[8].From = Vector2.new(x1, y1) c[8].To = Vector2.new(x1, y1 - cl)
                            for i = 1, 8 do
                                c[i].Color = espColor
                                c[i].Visible = true
                            end
                        elseif d.c[1].Visible then
                            for i = 1, 8 do d.c[i].Visible = false end
                        end
                        if espHealth and hum then
                            local frac = math.clamp(hum.Health / math.max(hum.MaxHealth, 1), 0, 1)
                            local hpKey = math.floor(frac * 20 + 0.5)
                            if o.lastHpKey ~= hpKey then
                                o.lastHpKey = hpKey
                                d.hf.Color = Color3.fromRGB(math.floor(255 * (1 - frac) + 0.5), math.floor(255 * frac + 0.5), 0)
                            end
                            d.hb.Position = Vector2.new(x0 - 8, y0)
                            d.hb.Size = Vector2.new(4, boxH)
                            d.hb.Visible = true
                            if frac > 0 then
                                d.hf.Position = Vector2.new(x0 - 7, y0 + boxH * (1 - frac))
                                d.hf.Size = Vector2.new(2, boxH * frac)
                                d.hf.Visible = true
                            else
                                d.hf.Visible = false
                            end
                        elseif d.hb.Visible then
                            d.hb.Visible = false
                            d.hf.Visible = false
                        end
                        if espArmor then
                            local be = char:FindFirstChild("BodyEffects")
                            local ar = be and be:FindFirstChild("Armor")
                            if ar then
                                local frac = math.clamp(ar.Value / 100, 0, 1)
                                d.ab.Position = Vector2.new(x1 + 4, y0)
                                d.ab.Size = Vector2.new(4, boxH)
                                d.ab.Visible = true
                                if frac > 0 then
                                    d.af.Position = Vector2.new(x1 + 5, y0 + boxH * (1 - frac))
                                    d.af.Size = Vector2.new(2, boxH * frac)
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
                        if espTracer then
                            d.tr.From = Vector2.new(pos2d.X, vp.Y)
                            d.tr.To = Vector2.new(pos2d.X, y1)
                            d.tr.Color = espColor
                            d.tr.Visible = true
                        elseif d.tr.Visible then
                            d.tr.Visible = false
                        end
                        if espLook then
                            local head = char:FindFirstChild("Head")
                            if head then
                                local lookLen = math.clamp(distV * 0.4, 1.5, 6)
                                local p1, ok1 = cam:WorldToViewportPoint(head.Position)
                                local p2, ok2 = cam:WorldToViewportPoint(head.Position + root.CFrame.LookVector * lookLen)
                                local okLen = (Vector2.new(p2.X, p2.Y) - Vector2.new(p1.X, p1.Y)).Magnitude <= math.max(vp.X, vp.Y) * 0.3
                                if ok1 and ok2 and okLen then
                                    d.ll.From = Vector2.new(p1.X, p1.Y)
                                    d.ll.To = Vector2.new(p2.X, p2.Y)
                                    d.ll.Color = espColor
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
                            local now = os.clock()
                            if now >= o.nextText then
                                o.nextText = now + 0.2
                                local nm = v.Name
                                if tag == "priority" then
                                    nm = "[PRI] " .. nm
                                elseif tag == "whitelist" then
                                    nm = "[WL] " .. nm
                                end
                                if o.lastText ~= nm then
                                    o.lastText = nm
                                    d.tx.Text = nm
                                end
                            end
                            d.tx.Position = Vector2.new(pos2d.X, y0 - 18)
                            d.tx.Color = espColor
                            d.tx.Visible = true
                        elseif d.tx.Visible then
                            d.tx.Visible = false
                        end
                        if espHealth or espArmor or espDist then
                            local now = os.clock()
                            if now >= o.nextInfo then
                                o.nextInfo = now + 0.2
                                local info = _espText(v, tag, hum, espHealth, espArmor, espDist, myRoot, root)
                                if o.lastInfo ~= info then
                                    o.lastInfo = info
                                    d.ix.Text = info
                                end
                            end
                            d.ix.Position = Vector2.new(pos2d.X, y1 + 4)
                            d.ix.Color = espColor
                            d.ix.Visible = true
                        elseif d.ix.Visible then
                            d.ix.Visible = false
                        end
                    else
                        _espHideDraw(o)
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
        local _nowS = os.clock()
        if _nowS - (state.EspStatLast or 0) >= 10 then
            state.EspStatLast = _nowS
            local _tracked, _drawn = 0, 0
            for _, o in pairs(state.ESPPool) do
                _tracked = _tracked + 1
                if o.d and o.d.c and o.d.c[1].Visible then _drawn = _drawn + 1 end
            end
            print("[Vavilon] ESP stats: " .. _drawn .. "/" .. _tracked .. " players drawn, mode=" .. (state.ESPDrawApi == false and "frames" or (state.ESPDrawApi and "Drawing" or "unset")))
        end
    end
    end)
    if not okESP then
        for _, o in pairs(state.ESPPool) do _espHideDraw(o) end
        if os.clock() - (state.EspErrLast or 0) >= 5 then
            state.EspErrLast = os.clock()
            print("[Vavilon] ESP error: " .. tostring(espErr))
        end
    end
end)))

table.insert(state.Connections, services.RunService.Heartbeat:Connect(function()
    if not settings.ESP.Enabled or not _espWasOn then return end
    if os.clock() - (_espFrame or 0) > 1 then
        for _, o in pairs(state.ESPPool) do _espHideDraw(o) end
    end
end))

table.insert(state.Connections, services.Players.PlayerRemoving:Connect(function(plr)
    local o = state.ESPPool[plr.UserId]
    if o then
        _espDestroy(o)
        state.ESPPool[plr.UserId] = nil
    end
end))

table.insert(state.Connections, services.RunService.Heartbeat:Connect(CTN_NO_VIRTUALIZE(function()
    if not settings.AutoArmor.Enabled then return end
    -- v211: stand down during a C stack overflow storm - shop teleports plus
    -- hooks were feeding the saturation (storms clustered around armor spam)
    do
        local _stAA = type(getgenv) == "function" and getgenv().VAVILON_STORM or nil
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
        print("[Vavilon] Auto Armor: tick (armor=" .. tostring(armor.Value) .. ")")
    end
    pcall(function()
        local shop = workspace:FindFirstChild("Ignored")
        shop = shop and shop:FindFirstChild("Shop")
        if not shop then
            print("[Vavilon] Auto Armor: Ignored.Shop not found (not Da Hood?)")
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
                            print("[Vavilon] Auto Armor: cash " .. tostring(_cash) .. " < price " .. tostring(_price) .. " - no shop teleport (replication safety), retrying in " .. tostring(state.AutoArmorBackoff) .. "s")
                        else
                            print("[Vavilon] Auto Armor: cash " .. tostring(_cash) .. " < price " .. tostring(_price) .. " - no shop teleport (replication safety)")
                        end
                        break
                    end
                    print("[Vavilon] Auto Armor: attempting purchase of '" .. item.Name .. "' (armor=" .. tostring(armor.Value) .. ")")
                    state._shopTps = (state._shopTps or 0) + 1
                    -- v194: log every shop teleport - v168 bisect flagged this
                    -- CFrame ping-pong as the replication-break trigger, and
                    -- the husk wave right after eject must be correlatable
                    -- against these lines in F9.
                    print("[Vavilon] Auto Armor: shop teleport #" .. tostring(state._shopTps))
                    local old = root.CFrame
                    state._shopBusy = true
                    state.AutoArmorLastTp = os.clock()
                    pcall(function() hum:UnequipTools() end)
                    -- v196 SwagMode port: stand ClickDetectors only activate when
                    -- we stand BELOW the stand head (-5), not hovering above it -
                    -- the +3 offset is why clicks silently never registered
                    root.CFrame = CFrame.new(head.Position - Vector3.new(0, 5, 0))
                    pcall(function() root.AssemblyLinearVelocity = Vector3.zero end)
                    -- v196: click every frame until the armor value actually rises
                    -- (SwagMode pattern), abort the instant cash runs out
                    local _abortedKo = false
                    for _ = 1, 30 do
                        if armor.Value > _pre then break end
                        if state._shopKilled(char) then _abortedKo = true break end
                        local _c2 = nil
                        pcall(function() _c2 = LocalPlayer.DataFolder.Currency.Value end)
                        if _price and _c2 and _c2 < _price then
                            print("[Vavilon] Auto Armor: cash ran out mid-purchase - aborting (replication safety)")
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
                    root.CFrame = old
                    state._shopBusy = nil
                    local _cashAfter = nil
                    pcall(function() _cashAfter = LocalPlayer.DataFolder.Currency.Value end)
                    if armor.Value > _pre then
                        -- v199: success was silent before - F9 could not tell a
                        -- real purchase from a silent no-op
                        state.AutoArmorFails = 0
                        state.AutoArmorBackoff = nil
                        print("[Vavilon] Auto Armor: PURCHASED (armor=" .. tostring(armor.Value) .. (type(_cashAfter) == "number" and (", cash left $" .. tostring(_cashAfter)) or "") .. ")")
                    elseif _abortedKo then
                        -- v199: getting knocked mid-purchase is combat, not a
                        -- broken buyer - do not feed the fail counter, but avoid
                        -- an instant re-teleport ping-pong under fire
                        state._armorKoAborts = (state._armorKoAborts or 0) + 1
                        print("[Vavilon] Auto Armor: aborted - knocked/died mid-purchase (" .. tostring(state._armorKoAborts) .. ")")
                        if state._armorKoAborts >= 4 then
                            state._armorKoAborts = 0
                            state.AutoArmorNext = os.clock() + 10
                            print("[Vavilon] Auto Armor: too many knock aborts - cooling down 10s")
                        end
                    else
                        state.AutoArmorFails = (state.AutoArmorFails or 0) + 1
                        if state.AutoArmorFails >= 4 then
                            state.AutoArmorFails = 0
                            state.AutoArmorBackoff = math.min((state.AutoArmorBackoff or 30) * 2, 300)
                            state.AutoArmorNext = os.clock() + state.AutoArmorBackoff
                            if type(_cashAfter) == "number" and _price and _cashAfter < _price then
                                print("[Vavilon] Auto Armor: CASH EMPTY (have $" .. tostring(_cashAfter) .. ", need $" .. tostring(_price) .. ") - waiting " .. tostring(state.AutoArmorBackoff) .. "s")
                            else
                                print("[Vavilon] Auto Armor: purchase not registering (armor stayed " .. tostring(armor.Value) .. ", cash=" .. tostring(_cashAfter) .. "), retrying in " .. tostring(state.AutoArmorBackoff) .. "s")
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
                        print("[Vavilon] Auto Armor: matched '" .. item.Name .. "' but no usable trigger (head=" .. tostring(head ~= nil) .. " detector=" .. tostring(cd ~= nil) .. " prompts=" .. tostring(#prompts) .. "): " .. table.concat(kids, ", "))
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
            print("[Vavilon] Auto Armor: no usable shop item (" .. tostring(#shop:GetChildren()) .. " children): " .. table.concat(names, ", "))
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
    if not (ko and ko.Value) then return false end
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
        print("[Vavilon] Shop: cash " .. tostring(_cashAA) .. " < ammo price " .. tostring(_priceAA) .. " - no shop teleport (replication safety)")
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
                root.CFrame = CFrame.new(part.Position - Vector3.new(0, 3, 0))
                pcall(function() root.AssemblyLinearVelocity = Vector3.zero end)
            end
            task.wait(0.03)
            for _ = 1, n do
                if state._shopKilled(char) then ok = false break end
                local _cAA = nil
                pcall(function() _cAA = LocalPlayer.DataFolder.Currency.Value end)
                if _priceAA and _cAA and _cAA < _priceAA then
                    print("[Vavilon] Shop: cash ran out mid ammo-buy - aborting (replication safety)")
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
                    root.CFrame = CFrame.new(part.Position - Vector3.new(0, 3, 0))
                    pcall(function() root.AssemblyLinearVelocity = Vector3.zero end)
                end
                task.wait(0.08)
            end
            if not ok then break end
        end
    end
    root.CFrame = old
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
                    root.CFrame = CFrame.new(part.Position - Vector3.new(0, 3, 0))
                    pcall(function() root.AssemblyLinearVelocity = Vector3.zero end)
                end
                task.wait(0.03)
                for _ = 1, count do
                    for _, prompt in ipairs(prompts) do
                        pcall(function() prompt.HoldDuration = 0 end)
                        pcall(fireproximityprompt, prompt)
                    end
                    for _, cd in ipairs(cds) do pcall(fireclickdetector, cd) end
                    if state._shopKilled(char) then root.CFrame = old state._shopBusy = nil return false end
                    if part and (root.CFrame.Position - (part.Position - Vector3.new(0, 3, 0))).Magnitude > 8 then
                        root.CFrame = CFrame.new(part.Position - Vector3.new(0, 3, 0))
                        pcall(function() root.AssemblyLinearVelocity = Vector3.zero end)
                    end
                    task.wait(0.08)
                end
                root.CFrame = old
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
            print("[Vavilon] Shop: item not found. Shop item names: " .. table.concat(names, " | "))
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
                    root.CFrame = CFrame.new(part.Position - Vector3.new(0, 3, 0))
                    pcall(function() root.AssemblyLinearVelocity = Vector3.zero end)
                end
                task.wait(0.03)
                -- v141: double-fire per tick, half the wall time
                for _ = 1, 10 do
                    if state._shopKilled(char) then root.CFrame = old state._shopBusy = nil return false end
                    local _cB = nil
                    pcall(function() _cB = LocalPlayer.DataFolder.Currency.Value end)
                    if _priceB and _cB and _cB < _priceB then
                        print("[Vavilon] Shop: cash ran out mid-buy - aborting (replication safety)")
                        root.CFrame = old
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
                    if state._shopKilled(char) then root.CFrame = old state._shopBusy = nil return false end
                    if part and (root.CFrame.Position - (part.Position - Vector3.new(0, 3, 0))).Magnitude > 8 then
                        root.CFrame = CFrame.new(part.Position - Vector3.new(0, 3, 0))
                        pcall(function() root.AssemblyLinearVelocity = Vector3.zero end)
                    end
                    task.wait(0.08)
                end
                root.CFrame = old
                state._shopBusy = nil
                local got = state._hasTool(itemName)
                if not got and os.clock() - (state.ShopStructLast or 0) >= 60 then
                    state.ShopStructLast = os.clock()
                    local kinds = {}
                    for _, d in ipairs(item:GetDescendants()) do
                        kinds[#kinds + 1] = d.ClassName
                    end
                    print("[Vavilon] Shop: purchase of [" .. itemName .. "] did not register. Item contains: " .. table.concat(kinds, ", "))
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
        print("[Vavilon] Shop: '" .. itemName .. "' not found in Ignored.Shop. Shop item names: " .. table.concat(names, " | "))
    end
    return false
end

table.insert(state.Connections, services.RunService.Heartbeat:Connect(CTN_NO_VIRTUALIZE(function()
    -- v211: stand down during a C stack overflow storm (same reason as Auto Armor)
    do
        local _stSC = type(getgenv) == "function" and getgenv().VAVILON_STORM or nil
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
                local _ammoTotal = 0
                local _cc = LocalPlayer.Character
                for _, _cont in ipairs({ _cc, LocalPlayer:FindFirstChildOfClass("Backpack") }) do
                    if _cont then
                        for _, t in ipairs(_cont:GetChildren()) do
                            if t:IsA("Tool") then
                                _ammoTotal = _ammoTotal + (state._gunAmmoOf(t) or 0)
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
        local mainAR = services.ReplicatedStorage:FindFirstChild("MainEvent")
        if mainAR then mainAR:FireServer("Reload") end
    end)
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
                    pcall(function() hr.CFrame = dcf + Vector3.new(0, 3, 0) end)
                    pcall(function() hr.AssemblyLinearVelocity = Vector3.zero end)
                    placed = true
                else
                    break
                end
            end
            task.wait(0.5)
        end
        if placed then print("[Vavilon] Returned to death location") end
    end)
end))

local _triggerNext, _noClipOn = 0, false
table.insert(state.Connections, services.RunService.RenderStepped:Connect(CTN_NO_VIRTUALIZE(function()
    if not settings.TriggerBot.Enabled or _main.Visible then return end
    if os.clock() < _triggerNext then return end
    local char = LocalPlayer.Character
    local tool = char and char:FindFirstChildOfClass("Tool")
    if not (tool and (tool:FindFirstChild("Ammo") or tool:FindFirstChild("Magazine"))) then return end
    local tpart = mouse.Target
    local tmodel = tpart and tpart:FindFirstAncestorOfClass("Model")
    local tplr = tmodel and services.Players:GetPlayerFromCharacter(tmodel)
    if tplr and tplr ~= LocalPlayer and _tagOf(tplr) ~= "whitelist" then
        local hum = tmodel:FindFirstChildOfClass("Humanoid")
        if hum and hum.Health > 0 and tpart then
            local pos, on = camera:WorldToScreenPoint(tpart.Position)
            if on then
                local gi = services.GuiService:GetGuiInset()
                local m = services.UIS:GetMouseLocation()
                local d = (Vector2.new(pos.X, pos.Y) - Vector2.new(m.X - gi.X, m.Y - gi.Y)).Magnitude
                if d <= settings.TriggerBot.FOV then
                    _triggerNext = os.clock() + math.max(settings.TriggerBot.Delay, 0.05)
                    pcall(function() tool:Activate() end)
                end
            end
        end
    end
end)))

-- v143: Auto Target (TP + auto-shoot + stomp + respawn-protection wait) and Spam Stomp
state._atCooldown = state._atCooldown or {}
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
table.insert(state.Connections, services.RunService.Heartbeat:Connect(function()
    if not (settings.AutoTarget.Enabled or settings.SpamStomp.Enabled) then return end
    -- v211: during a C stack overflow storm this tick is the biggest metamethod
    -- hook consumer (20 FindFirstChild calls/sec) - stand down until the
    -- breaker restores the hooks
    do
        local _stAT = type(getgenv) == "function" and getgenv().VAVILON_STORM or nil
        if _stAT and os.clock() < (_stAT.t or 0) then return end
    end
    if state._atBusy then return end
    local nowAT = os.clock()
    if nowAT < (state._atNext or 0) then return end
    state._atNext = nowAT + 0.05
    -- v163: 3s pause after a body is finished (stomped) - lets the respawn
    -- protection frame pass before hunting/attacking the next target
    -- v165: during the wait we hold a hidden spot UNDER the map near the
    -- finished body (re-TP every tick so we never fall into the void)
    -- v196: the post-kill pause must never delay a NEW downed target - hold
    -- under the map only while no tagged body is knocked; otherwise fall
    -- through so the stomp passes run immediately (instant stomp request)
    if nowAT < (state._atPause or 0) then
        local _koNow = false
        for _, plr in ipairs(services.Players:GetPlayers()) do
            if plr ~= LocalPlayer and _tagOf(plr) == "autotarget" then
                local c = plr.Character
                local be = c and c:FindFirstChild("BodyEffects")
                local ko = be and be:FindFirstChild("K.O")
                if ko and ko.Value then _koNow = true break end
            end
        end
        if not _koNow then
            if settings.AutoTarget.Enabled and state._atUnderPos then
                local chU = LocalPlayer.Character
                local hrU = chU and chU:FindFirstChild("HumanoidRootPart")
                if hrU then
                    hrU.CFrame = CFrame.new(state._atUnderPos)
                    pcall(function() hrU.AssemblyLinearVelocity = Vector3.zero end)
                end
            end
            return
        end
    end
    state._atUnderPos = nil
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if not (hum and root and hum.Health > 0) then return end
    local beSelf = char:FindFirstChild("BodyEffects")
    local koSelf = beSelf and beSelf:FindFirstChild("K.O")
    if koSelf and koSelf.Value then return end
    if state._shopBusy then return end
    local main = services.ReplicatedStorage:FindFirstChild("MainEvent")
    if not main then return end
    -- Spam Stomp: finish any downed body right next to us (no teleport)
    if settings.SpamStomp.Enabled or settings.AutoTarget.Enabled then
        for _, plr in ipairs(services.Players:GetPlayers()) do
            -- v176: stomp ONLY players the user tagged "Auto Target" (LMB in the
            -- player list) - the old loop finished ANY downed body standing next
            -- to us, including players we never selected
            if plr ~= LocalPlayer and _tagOf(plr) == "autotarget" then
                local c = plr.Character
                local be = c and c:FindFirstChild("BodyEffects")
                local ko = be and be:FindFirstChild("K.O")
                if not ko then
                    state._atStompCount[plr.UserId] = nil
                    -- v201: fresh body - clear the glue budget too
                    if state._stompGlueUntil then state._stompGlueUntil[plr.UserId] = nil end
                end
                if ko and not ko.Value then
                    state._atStompCount[plr.UserId] = nil
                    -- v201: body finished - reset the glue budget for the next knock
                    if state._stompGlueUntil then state._stompGlueUntil[plr.UserId] = nil end
                end
                -- v201: glue-time budget - if the server is slow to clear K.O
                -- we break away instead of staying pinned over the body 2-3s
                local _glueOk = true
                do
                    local gmap = state._stompGlueUntil
                    if not gmap then gmap = {} state._stompGlueUntil = gmap end
                    local gdl = gmap[plr.UserId]
                    if gdl == false then
                        _glueOk = false
                    elseif gdl and os.clock() > gdl then
                        gmap[plr.UserId] = false
                        state._atStompCount[plr.UserId] = nil
                        _glueOk = false
                    end
                end
                if ko and ko.Value and _glueOk and state._stompable(c) and (state._atStompCount[plr.UserId] or 0) < 6 then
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
                            print("[Vavilon] Spam Stomp: " .. plr.Name .. " (dist=" .. tostring(math.floor((spos - root.Position).Magnitude + 0.5)) .. ")")
                        end
                        -- v199: verify before EVERY stomp - stop the instant the
                        -- body is finished instead of blindly unloading 5
                        local _firedS = 0
                        -- v201: start the glue clock on the FIRST fire of this body
                        -- session; when the budget runs out the gate above breaks
                        -- away instead of keeping us pinned over the corpse
                        do
                            local gmap = state._stompGlueUntil
                            if gmap and gmap[plr.UserId] == nil then
                                gmap[plr.UserId] = os.clock() + 0.9
                            end
                        end
                        for _ = 1, 5 do
                            if not state._stompable(c) then break end
                            -- v200: re-pin on the LIVE body position before every
                            -- fire (reference autostomp pins the position thousands
                            -- of times per frame - drifting off the body makes
                            -- stomps not land)
                            local tr2 = c:FindFirstChild("HumanoidRootPart")
                            local body2 = state._atBodyPos(c, tr2)
                            if body2 and body2.Position then
                                -- v211: a body in the void must never drag us
                                -- under the map - break the glue and hold the
                                -- last ground position instead
                                if body2.Position.Y < -50 or body2.Position.Y >= 400 then
                                    break
                                end
                                root.CFrame = CFrame.new(body2.Position + Vector3.new(0, 2.5, 0))
                                pcall(function() root.AssemblyLinearVelocity = Vector3.zero end)
                            end
                            pcall(function() main:FireServer("Stomp") end)
                            -- v200: real E keypress alongside the remote - the
                            -- reference autostomp uses the REAL key; bare remotes
                            -- under-register (same pattern that fixed reload R)
                            if os.clock() >= (state._stompKeyNext or 0) then
                                state._stompKeyNext = os.clock() + 0.12
                                pcall(function()
                                    local vim = state._vim
                                    if not vim then
                                        vim = game:GetService("VirtualInputManager")
                                        state._vim = vim
                                    end
                                    vim:SendKeyEvent(true, Enum.KeyCode.E, false, game)
                                    task.delay(0.04, function()
                                        pcall(function() vim:SendKeyEvent(false, Enum.KeyCode.E, false, game) end)
                                    end)
                                end)
                            end
                            _firedS = _firedS + 1
                        end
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
        -- targets = ONLY players tagged "Auto Target" in the Whitelist tab (multiple supported);
        -- v151: no fallback - untagged players are never targeted, fired at or stomped
        local list = {}
        for _, plr in ipairs(services.Players:GetPlayers()) do
            if plr ~= LocalPlayer and _tagOf(plr) == "autotarget" then
                local c = plr.Character
                if c and not c:FindFirstChildOfClass("ForceField") then
                    -- v158: downed (K.O) bodies are handled ONLY by the stomp pass -
                    -- AT must never waste bullets (or shoot toward stale positions)
                    -- on a body that only needs a stomp
                    local beKO2 = c:FindFirstChild("BodyEffects")
                    local koT = beKO2 and (beKO2:FindFirstChild("K.O") or beKO2:FindFirstChild("KO"))
                    local tr = c:FindFirstChild("HumanoidRootPart")
                    local h = c:FindFirstChildOfClass("Humanoid")
                    if tr and h and h.Health > 0 and not (koT and koT.Value) then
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
        table.sort(list, function(a, b) return a.dist < b.dist end)
        -- v153 pass 1 (Cysense/MoonStand style): finish downed tagged bodies FIRST.
        -- Glue above the real torso every tick and Stomp until the body is finished.
        -- No Health/HRP requirement: the game often removes HumanoidRootPart from knocked
        -- characters, which is exactly why the old version never stomped them.
        -- v155: hover 2.5 studs ABOVE the body instead of teleporting INSIDE it -
        -- repeated TPs into an overlapping physics assembly kicked the ragdoll around
        -- the map, leaving mangled "plasticine" remains. Also capped at 6 stomps per
        -- body (K.O can stay true on a corpse until respawn).
        for _, plr in ipairs(services.Players:GetPlayers()) do
            if plr ~= LocalPlayer and _tagOf(plr) == "autotarget" then
                local c = plr.Character
                local be = c and c:FindFirstChild("BodyEffects")
                local ko = be and (be:FindFirstChild("K.O") or be:FindFirstChild("KO"))
                if not ko then
                    state._atStompCount[plr.UserId] = nil
                    -- v201: fresh body - clear the glue budget too
                    if state._stompGlueUntil then state._stompGlueUntil[plr.UserId] = nil end
                end
                if ko and not ko.Value then
                    -- v163: body finished (K.O cleared after our stomps) - wait 3s
                    -- before hunting the next target (respawn protection frame)
                    -- v165: the wait happens hidden UNDER the map near the body
                    if (state._atStompCount[plr.UserId] or 0) > 0 then
                        -- v201: post-kill hide shortened 3s -> 1.5s - less time
                        -- stuck under the map while friends can push us
                        state._atPause = nowAT + 1.5
                        local lpU = state._atLastPos[plr.UserId]
                        if lpU then state._atUnderPos = lpU + Vector3.new(0, -30, 0) end
                    end
                    state._atStompCount[plr.UserId] = nil
                    -- v201: body finished - reset the glue budget for the next knock
                    if state._stompGlueUntil then state._stompGlueUntil[plr.UserId] = nil end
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
                    local gmap = state._stompGlueUntil
                    if not gmap then gmap = {} state._stompGlueUntil = gmap end
                    local gdl = gmap[plr.UserId]
                    if gdl == false then
                        _glueOk = false
                    elseif gdl and os.clock() > gdl then
                        gmap[plr.UserId] = false
                        state._atStompCount[plr.UserId] = nil
                        _glueOk = false
                    end
                end
                if ko and ko.Value and _glueOk and state._stompable(c) and (state._atStompCount[plr.UserId] or 0) < 6 then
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
                        root.CFrame = CFrame.new(tpos + Vector3.new(0, 2.5, 0))
                        pcall(function() root.AssemblyLinearVelocity = Vector3.zero end)
                        -- v199: verify before EVERY stomp - stop the instant the
                        -- body is finished instead of blindly unloading 5
                        local _firedS = 0
                        -- v201: start the glue clock on the FIRST fire of this body
                        -- session; when the budget runs out the gate above breaks
                        -- away instead of keeping us pinned over the corpse
                        do
                            local gmap = state._stompGlueUntil
                            if gmap and gmap[plr.UserId] == nil then
                                gmap[plr.UserId] = os.clock() + 0.9
                            end
                        end
                        for _ = 1, 5 do
                            if not state._stompable(c) then break end
                            -- v200: re-pin on the LIVE body position before every
                            -- fire (reference autostomp pins the position thousands
                            -- of times per frame - drifting off the body makes
                            -- stomps not land)
                            local tr2 = c:FindFirstChild("HumanoidRootPart")
                            local body2 = state._atBodyPos(c, tr2)
                            if body2 and body2.Position then
                                -- v211: a body in the void must never drag us
                                -- under the map - break the glue and hold the
                                -- last ground position instead
                                if body2.Position.Y < -50 or body2.Position.Y >= 400 then
                                    break
                                end
                                root.CFrame = CFrame.new(body2.Position + Vector3.new(0, 2.5, 0))
                                pcall(function() root.AssemblyLinearVelocity = Vector3.zero end)
                            end
                            pcall(function() main:FireServer("Stomp") end)
                            -- v200: real E keypress alongside the remote - the
                            -- reference autostomp uses the REAL key; bare remotes
                            -- under-register (same pattern that fixed reload R)
                            if os.clock() >= (state._stompKeyNext or 0) then
                                state._stompKeyNext = os.clock() + 0.12
                                pcall(function()
                                    local vim = state._vim
                                    if not vim then
                                        vim = game:GetService("VirtualInputManager")
                                        state._vim = vim
                                    end
                                    vim:SendKeyEvent(true, Enum.KeyCode.E, false, game)
                                    task.delay(0.04, function()
                                        pcall(function() vim:SendKeyEvent(false, Enum.KeyCode.E, false, game) end)
                                    end)
                                end)
                            end
                            _firedS = _firedS + 1
                        end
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
        -- v199: reload must not wait for the 3s post-kill pause - an empty gun
        -- retries every 0.4s even while the attack pass is paused
        do
            local chR = LocalPlayer.Character
            local tR = chR and chR:FindFirstChildOfClass("Tool")
            local ammoR = tR and state._gunAmmoOf(tR)
            if ammoR and ammoR <= 0 and os.clock() >= (state._atReloadCd or 0) then
                state._atReloadCd = os.clock() + 0.4
                state._pressReload()
            end
        end
        -- v196: the 3s post-kill pause now only blocks the attack pass -
        -- stomping a freshly downed target must never wait for it
        if nowAT < (state._atPause or 0) then return end
        -- pass 2: attack the closest alive tagged target (orbit keeps its own flight)
        for _, e in ipairs(list) do
            do
                -- v150: fly around the target with the orbit engine; silent aim is forced
                -- onto this player via _strafeTarget, so the cursor position is irrelevant
                if _strafeTarget ~= e.plr then _strafeTarget = e.plr end
                state._atAimOn = true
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
                                local _wkey = weaponConfigs[t.Name] and t.Name or ("[" .. t.Name:gsub("%[", ""):gsub("%]", "") .. "]")
                                if _wkey ~= "[Knife]" and weaponConfigs[_wkey] then
                                    local am = state._gunAmmoOf(t)
                                    if am == nil or am > 0 then
                                        pcall(function() t.Parent = char end)
                                        if t.Parent ~= char then
                                            pcall(function() hum:EquipTool(t) end)
                                        end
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
                        local _tHeld = char:FindFirstChildOfClass("Tool")
                        local _amH = _tHeld and state._gunAmmoOf(_tHeld)
                        if _amH == 0 and (settings.Shop.AmmoCount or 0) > 0 and os.clock() >= (state._atAmmoNext or 0) then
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
                for _, tool2 in ipairs(char:GetChildren()) do
                    if tool2:IsA("Tool") and not state._atJustEquipped then
                        local _wkey2 = weaponConfigs[tool2.Name] and tool2.Name or ("[" .. tool2.Name:gsub("%[", ""):gsub("%]", "") .. "]")
                        if _wkey2 ~= "[Knife]" and weaponConfigs[_wkey2] then
                            local _am2 = state._gunAmmoOf(tool2)
                            -- v196/v199: empty gun (0/40) = reload inside Auto
                            -- Target - retries every 0.4s; one shared reload key
                            -- press per pass covers every empty gun in hand
                            if _am2 and _am2 <= 0 then
                                if os.clock() >= (state._atReloadCd or 0) then
                                    state._atReloadCd = os.clock() + 0.4
                                    state._pressReload()
                                end
                            else
                                -- nil ammo = unknown (Da Hood backpack guns can
                                -- report nil) - fire anyway, the old truthy check
                                -- silently skipped those guns entirely
                                pcall(function() tool2:Activate() end)
                            end
                        end
                    end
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
        print("[Vavilon] Auto Target error: " .. tostring(errAT))
    end
end))
table.insert(state.Connections, services.RunService.Stepped:Connect(function()
    do
        -- v198: stay silent while a C stack overflow storm is active
        local _stE = type(getgenv) == "function" and getgenv().VAVILON_STORM or nil
        if _stE and os.clock() < (_stE.t or 0) then return end
    end
    local char = LocalPlayer.Character
    if not char then return end
    if settings.Misc.NoClip and settings.Misc.NoClipActive then
        for _, p in ipairs(char:GetDescendants()) do
            if p:IsA("BasePart") then p.CanCollide = false end
        end
        _noClipOn = true
    elseif _noClipOn then
        for _, p in ipairs(char:GetDescendants()) do
            if p:IsA("BasePart") then p.CanCollide = true end
        end
        _noClipOn = false
    end
end))

table.insert(state.Connections, services.RunService.Heartbeat:Connect(CTN_NO_VIRTUALIZE(function()
    -- v150: Auto Target reuses the orbit flight, so keep the loop alive while it is armed
    if not settings.Strafe.Enabled and not settings.AutoTarget.Enabled then _strafeTarget = nil return end
    if settings.AutoTarget.Enabled and state._atStomp then return end
    if state._shopBusy then return end
    local tgt = _strafeTarget
    if not tgt then return end
    local schar = tgt.Character
    local shum = schar and schar:FindFirstChildOfClass("Humanoid")
    if not (schar and shum and shum.Health > 0) then
        _strafeTarget = nil
        return
    end
    do
        -- v160: knocked target - the game parks their real model high in the sky;
        -- orbiting it teleports US into the sky. Drop it; the AT stomp pass
        -- handles the body from its last ground position.
        local sbe = schar:FindFirstChild("BodyEffects")
        local sko = sbe and (sbe:FindFirstChild("K.O") or sbe:FindFirstChild("KO"))
        if sko and sko.Value then _strafeTarget = nil return end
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
        -- v200: ground-adaptive height - Da Hood sky-parks damaged/knocked models,
        -- the old formula blindly added Height to the target's (possibly airborne)
        -- Y and flew straight up / drifted randomly. Raycast down from the target
        -- and clamp the orbit base to the ground under them.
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
                baseY = math.min(baseY, hit.Position.Y)
            end
        end
        local pos = Vector3.new(sroot.Position.X + math.cos(angle) * rad, baseY + settings.Strafe.Height + bob, sroot.Position.Z + math.sin(angle) * rad)
        lroot.CFrame = CFrame.new(pos, sroot.Position)
    end
end)))

local _rfState = {
    cached = setmetatable({}, { __mode = "k" }),
    hooked = setmetatable({}, { __mode = "k" }),
    queued = setmetatable({}, { __mode = "k" }),
    conns = setmetatable({}, { __mode = "k" }),
    nextScan = 0,
    nextMaint = 0,
}
_rfRearm = function(on)
    if on then
        table.clear(_rfState.cached)
        table.clear(_rfState.hooked)
        _rfState.nextScan = 0
        _rfState.nextMaint = 0
    else
        for _, c in pairs(_rfState.conns) do pcall(function() c:Disconnect() end) end
        table.clear(_rfState.conns)
        table.clear(_rfState.hooked)
        table.clear(_rfState.queued)
    end
end
local function _rfZeroList(list)
    local floor = settings.RapidFire.Floor or 0
    for _, item in ipairs(list) do
        local fn = item.fn
        for _, i in ipairs(item.idx) do
            local ok, val = pcall(debug.getupvalue, fn, i)
            if ok and type(val) == "number" and val > floor then
                pcall(debug.setupvalue, fn, i, floor)
            end
        end
    end
end
local function _rfScanTool(tool)
    local list = {}
    pcall(function()
        for _, v in ipairs(getconnections(tool.Activated)) do
            local fn = v.Function
            if type(fn) == "function" then
                local idxs = {}
                local ok, info = pcall(debug.getinfo, fn)
                if ok and type(info) == "table" and info.nups then
                    for i = 1, info.nups do
                        local ok2, c = pcall(debug.getupvalue, fn, i)
                        if ok2 and type(c) == "number" then
                            table.insert(idxs, i)
                            if c ~= 0 then pcall(debug.setupvalue, fn, i, 0) end
                        end
                    end
                elseif type(getupvalues) == "function" then
                    local ok3, ups = pcall(getupvalues, fn)
                    if ok3 and type(ups) == "table" then
                        for i, c in pairs(ups) do
                            if type(i) == "number" and type(c) == "number" then
                                table.insert(idxs, i)
                                if c ~= 0 then pcall(debug.setupvalue, fn, i, 0) end
                            end
                        end
                    end
                end
                if #idxs > 0 then
                    table.insert(list, { fn = fn, idx = idxs })
                end
            end
        end
    end)
    return list
end
table.insert(state.Connections, services.RunService.Heartbeat:Connect(CTN_NO_VIRTUALIZE(function()
    if not settings.RapidFire.Enabled then return end
    if type(getconnections) ~= "function" then return end
    -- v197: 10Hz cap - the v196 log hit "C stack overflow" inside this
    -- Heartbeat; hammering the injector signal internals at 60Hz is the
    -- prime suspect
    local nowRF0 = os.clock()
    if nowRF0 < (state._rfNext or 0) then return end
    state._rfNext = nowRF0 + 0.1
    local char2 = LocalPlayer.Character
    local tool = char2 and char2:FindFirstChildOfClass("Tool")
    if not (tool and tool:FindFirstChild("GunScript")) then return end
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
                if not settings.RapidFire.Enabled or _rfState.queued[tool] then return end
                local c = _rfState.cached[tool]
                if c and #c > 0 then
                    _rfState.queued[tool] = true
                    task.defer(function()
                        _rfState.queued[tool] = nil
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
table.insert(state.Connections, services.UIS.InputBegan:Connect(function(input, gpe)
    if gpe then return end
    do
        -- v205: pause input handling while a C stack overflow storm is active
        local _stE = type(getgenv) == "function" and getgenv().VAVILON_STORM or nil
        if _stE and os.clock() < (_stE.t or 0) then return end
    end
    if _keybindCapture then return end
    if input.UserInputType == Enum.UserInputType.Keyboard then
        local key = input.KeyCode.Name
        if key == settings.MenuKey then
            _main.Visible = not _main.Visible
            if _main.Visible then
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
        if key == settings.Silent.Bind and settings.Silent.Enabled and settings.Silent.Mode ~= "Always" then
            if settings.Silent.Mode == "Hold" then
                settings.Silent.Active = true
            else
                settings.Silent.Active = not settings.Silent.Active
            end
            if _updateFovCircle then _updateFovCircle() end
        end
        -- v201: hotkey presses mirror their state as toasts
        if key == settings.Speed.Bind and settings.Speed.Enabled then
            settings.Speed.Active = not settings.Speed.Active
            pcall(function() if state._toast then state._toast("Speed:  " .. (settings.Speed.Active and "ON" or "OFF"), settings.Speed.Active and themes[state.Current].Accent or Color3.fromRGB(150, 150, 162)) end end)
        end
        if key == settings.Jump.Bind and settings.Jump.Enabled then
            settings.Jump.Active = not settings.Jump.Active
            pcall(function() if state._toast then state._toast("Jump:  " .. (settings.Jump.Active and "ON" or "OFF"), settings.Jump.Active and themes[state.Current].Accent or Color3.fromRGB(150, 150, 162)) end end)
        end
        if key == settings.Spider.Bind and settings.Spider.Enabled then
            settings.Spider.Active = not settings.Spider.Active
            pcall(function() if state._toast then state._toast("Spider:  " .. (settings.Spider.Active and "ON" or "OFF"), settings.Spider.Active and themes[state.Current].Accent or Color3.fromRGB(150, 150, 162)) end end)
        end
        if key == settings.Misc.ClickTPBind and settings.Misc.ClickTP then
            local c = LocalPlayer.Character
            local hrp = c and c:FindFirstChild("HumanoidRootPart")
            if hrp then
                pcall(function()
                    local cam = workspace.CurrentCamera
                    local mloc = services.UIS:GetMouseLocation()
                    local ray = cam:ViewportPointToRay(mloc.X, mloc.Y)
                    local params = RaycastParams.new()
                    params.FilterType = Enum.RaycastFilterType.Exclude
                    params.FilterDescendantsInstances = { c }
                    local res = workspace:Raycast(ray.Origin, ray.Direction * 5000, params)
                    if res and res.Position then
                        hrp.CFrame = CFrame.new(res.Position + Vector3.new(0, 3, 0))
                    end
                end)
            end
        end
        if key == settings.Misc.NoClipBind and settings.Misc.NoClip then
            settings.Misc.NoClipActive = not settings.Misc.NoClipActive
            -- v201: toast on noclip toggle
            pcall(function() if state._toast then state._toast("NoClip:  " .. (settings.Misc.NoClipActive and "ON" or "OFF"), settings.Misc.NoClipActive and themes[state.Current].Accent or Color3.fromRGB(150, 150, 162)) end end)
        end
        if key == settings.TriggerBot.Bind then
            settings.TriggerBot.Enabled = not settings.TriggerBot.Enabled
            -- v210: no full page rebuild from a keypress - rebuilding heavy
            -- pages (Skin Changer renders thousands of rows) froze the menu
            if state.CurrentTab == "Combat" then
                task.defer(function() if _showPageFn then _showPageFn("Combat") end end)
            end
        end
        if key == settings.Strafe.Bind then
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
        if key == settings.ESP.Bind then
            if settings.ESP.Enabled then
                settings.ESP.Active = not settings.ESP.Active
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
    if settings.Silent.Enabled and settings.Silent.Mode == "Hold" and input.KeyCode.Name == settings.Silent.Bind then
        settings.Silent.Active = false
        if _updateFovCircle then _updateFovCircle() end
    end
    if settings.Camlock.Enabled and settings.Camlock.Mode == "Hold" then
        if input.KeyCode == _camGetKeyCode(settings.Camlock.ToggleKey) then
            _camDisable()
        end
    end
end))

table.insert(state.Connections, LocalPlayer.CharacterAdded:Connect(function(char)
    task.spawn(function()
        if state._killed then return end
        for _ = 1, 40 do
            task.wait(0.25)
            if state._killed then return end
            pcall(function()
                local head = char:FindFirstChild("Head")
                local face = char:FindFirstChild("Face")
                if head and not settings.Hitbox.Enabled then head.Transparency = settings.Avatar.Headless and 1 or 0 end
                if face then face.Transparency = settings.Avatar.Headless and 1 or 0 end
                state._accSetHidden(char, settings.Avatar.NoAccessories)
            end)
        end
    end)
    state._accSetHidden(char, settings.Avatar.NoAccessories)
    _camDisable()
end))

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
        print("[Vavilon] Watchdog: cleaned up leftover visuals/threads")
    end)))
end
if type(getgenv) == "function" then
    getgenv().VAVILON_UNLOAD = function()
        state._killed = true
        -- v156: kill every v156+ hook layer (namecall/index/getAim all check this flag)
        if type(getgenv) == "function" then getgenv().VAVILON_DEAD = true end
        -- v239: UNLOAD never removed the metamethod hooks (only eject did),
        -- so a re-inject stacked a second dead layer on top of them. Remove
        -- them here as well; the fresh instance re-hooks a clean chain.
        pcall(function() if state._unhookIndex then state._unhookIndex() end end)
        pcall(function() if state._unhookNamecall then state._unhookNamecall() end end)
        pcall(function() if state._unhookSpread then state._unhookSpread() end end)
        -- v156: give the game its own getAim back - the stale hook broke all shooting
        pcall(function() if _gh and _old then _gh.getAim = _old end end)
        -- v175: same fake-char cleanup as eject - UNLOAD never touched it, so a
        -- re-inject kept LocalPlayer.Character on the fake/destroyed model and the
        -- Framework kept error-storming (plasticine + default skins for everyone)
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
                            print("[Vavilon] Unload: fake char cleared, character repointed")
                        else
                            print("[Vavilon] Unload: fake char cleared, real body not found")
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
            if _lch then
                pcall(function()
                    local _h = _lch:FindFirstChild("Head")
                    local _f = _lch:FindFirstChild("Face")
                    if _h then _h.Transparency = 0 end
                    if _f then _f.Transparency = 0 end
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
            if shared.VavilonSkinReset then pcall(shared.VavilonSkinReset) end
            pcall(function() state._releaseGrabs() end)
            -- v174: same stability gate as the eject path - UNLOAD used to
            -- Size-write any cached body that was not knocked/grabbed, including
            -- ones mid-ragdoll (just thrown, K.O not replicated yet), mangling
            -- them into plasticine. Stable bodies restore immediately; unstable
            -- ones get the outline removed now and a re-checked delayed restore
            -- (knocked bodies are skipped - the v173 loop already restored them).
            local _unRestored, _unDeferred = 0, 0
            local function _unRestore(root2, c2)
                root2.Size = c2.ors or Vector3.new(2, 2, 1)
                root2.Transparency = 1
                root2.Material = Enum.Material.Plastic
                root2.CanCollide = (c2.occ ~= nil) and c2.occ or true
                root2.CanQuery = true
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
                                pcall(function()
                                    local _ol = _rt:FindFirstChild("_vavilonOutline")
                                    if _ol then _ol:Destroy() end
                                end)
                                task.spawn(function()
                                    for _i = 1, 6 do
                                        task.wait(2)
                                        local _ch2 = _pl.Character
                                        local _rt2 = _ch2 and _ch2:FindFirstChild("HumanoidRootPart")
                                        if not (_ch2 and _rt2) then return end
                                        local _be2 = _ch2:FindFirstChild("BodyEffects")
                                        local _ko2 = _be2 and (_be2:FindFirstChild("K.O") or _be2:FindFirstChild("KO"))
                                        if _ko2 and _ko2.Value then return end
                                        if state._hbStable and state._hbStable(_pl, _rt2) then
                                            _unRestored = _unRestored + 1
                                            pcall(function() _unRestore(_rt2, _c) end)
                                            return
                                        end
                                    end
                                end)
                            end
                        end
                    end)
                end
            end
            print("[Vavilon] Unload: hitbox restored " .. _unRestored .. ", deferred " .. _unDeferred)
            pcall(function() state._diagProbe("unload") end)
            state.HitboxCache = setmetatable({}, { __mode = "k" })
        end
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
