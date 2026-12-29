local emoteTracks = setmetatable({}, { __mode = "k" })

local function getAnimator(character)
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
    return humanoid, animator
end

local function stopEmoteTracks(character)
    if not character then return end
    local active = emoteTracks[character]
    emoteTracks[character] = nil
    if active then
        pcall(function() active:Stop(0.1) end)
    end
    local _, animator = getAnimator(character)
    if not animator then return end
    for _, track in ipairs(animator:GetPlayingAnimationTracks()) do
        if track.Priority == Enum.AnimationPriority.Action4 or track.Priority == Enum.AnimationPriority.Action then
            pcall(function() track:Stop(0.1) end)
        end
    end
end

local function restoreIdle(character)
    if not character then return end
    pcall(restartAnimate, character)
    local humanoid = character:FindFirstChildOfClass("Humanoid")
    if humanoid then
        pcall(function() humanoid:ChangeState(Enum.HumanoidStateType.Landed) end)
    end
end

function Extra.StopEmote(character)
    stopEmoteTracks(character)
    restoreIdle(character)
    return true
end

local function emoteValueId(value)
    if type(value) == "table" then
        return value[1] or value.id or value.AnimationId or value.animationId or value.assetId
    end
    return value
end

local function takeOverTrack(character, animator, track)
    emoteTracks[character] = track
    track.Priority = Enum.AnimationPriority.Action4
    for _, other in ipairs(animator:GetPlayingAnimationTracks()) do
        if other ~= track then
            pcall(function() other:Stop(0.1) end)
        end
    end
    pcall(function()
        track.Stopped:Connect(function()
            if emoteTracks[character] == track then
                emoteTracks[character] = nil
                restoreIdle(character)
            end
        end)
    end)
end

function Extra.PlayEmote(character, animId)
    local humanoid, animator = getAnimator(character)
    if not humanoid then return nil, "нет Humanoid" end
    if not animator then return nil, "нет Animator" end

    local emoteName = nil
    if type(animId) == "string" and Extra.CurrentEmotes[animId] ~= nil then
        emoteName = animId
        animId = emoteValueId(Extra.CurrentEmotes[animId]) or animId
    end
    local id = tostring(animId or ""):match("%d+")
    if not id and not emoteName then return nil, "неверный id" end

    stopEmoteTracks(character)

    local assetAnimationId = nil
    if id then
        local ok, objects = pcall(getAssetObjects, "rbxassetid://" .. id)
        if ok and objects and objects[1] and objects[1]:IsA("Animation") then
            assetAnimationId = objects[1].AnimationId
        end
    end

    if emoteName and not assetAnimationId then
        local before = {}
        for _, track in ipairs(animator:GetPlayingAnimationTracks()) do
            before[track] = true
        end
        local ok, played = pcall(function() return humanoid:PlayEmote(emoteName) end)
        if ok and played then
            for _, track in ipairs(animator:GetPlayingAnimationTracks()) do
                if not before[track] then
                    takeOverTrack(character, animator, track)
                    return track
                end
            end
            return true
        end
    end

    if not id then
        restoreIdle(character)
        return nil, "неверный id"
    end

    local animation = Instance.new("Animation")
    animation.AnimationId = assetAnimationId or ("rbxassetid://" .. id)
    local ok, track = pcall(function() return animator:LoadAnimation(animation) end)
    if not ok then
        restoreIdle(character)
        return nil, tostring(track)
    end
    takeOverTrack(character, animator, track)
    track:Play(0.1)
    return track
end

KORBLOX_UPPER_NAME = "VavilonKorbloxUpper"
KORBLOX_LOWER_NAME = "VavilonKorbloxLower"
KORBLOX_UPPER_MESH_ASSET = "rbxassetid://101851696"
KORBLOX_LOWER_MESH_ASSET = "rbxassetid://101851582"
KORBLOX_TEXTURE_ASSET = "rbxassetid://101851545"

local KORBLOX_UPPER_REFERENCE_LEG_SIZE = Vector3.new(1, 1.217, 1)
local KORBLOX_LOWER_REFERENCE_LEG_SIZE = Vector3.new(1, 1.193, 1)
local KORBLOX_UPPER_OFFSET = Vector3.new(0, 0, 0)
local KORBLOX_LOWER_OFFSET = Vector3.new(0, 0, 0)
local KORBLOX_MIN_SCALE = 0.65
local KORBLOX_MAX_SCALE = 1.8

local function removeBone(character)
    clearKorbloxConnections(character)
    for _, name in ipairs({ KORBLOX_UPPER_NAME, KORBLOX_LOWER_NAME, KORBLOX_LEGACY_NAME, "_VavilonKorbloxBone", "_VavilonKorbloxTip" }) do
        local bone = character:FindFirstChild(name, true)
        while bone do
            bone:Destroy()
            bone = character:FindFirstChild(name, true)
        end
    end
end

local function setLegTransparency(character, upper, lower, foot)
    local values = { upper, lower, foot }
    for i, name in ipairs(RIGHT_LEG) do
        local part = character:FindFirstChild(name)
        if part and part:IsA("BasePart") then
            if values[i] == 1 then
                if part:GetAttribute("_OrigTrans") == nil then
                    part:SetAttribute("_OrigTrans", part.Transparency)
                    part:SetAttribute("_OrigTransModifier", part.LocalTransparencyModifier)
                end
                part.Transparency = 1
                part.LocalTransparencyModifier = 1
            else
                local original = part:GetAttribute("_OrigTrans")
                local originalModifier = part:GetAttribute("_OrigTransModifier")
                part.Transparency = original ~= nil and original or values[i]
                part.LocalTransparencyModifier = originalModifier ~= nil and originalModifier or values[i]
                part:SetAttribute("_OrigTrans", nil)
                part:SetAttribute("_OrigTransModifier", nil)
            end
        end
    end
end

local function positive(value)
    return math.max(tonumber(value) or 1, 0.001)
end

local function korbloxScales(humanoid)
    local function value(name)
        local ok, current = pcall(function()
            local object = humanoid and humanoid:FindFirstChild(name)
            return object and object.Value or 1
        end)
        if not ok then return 1 end
        return positive(current)
    end
    return value("BodyHeightScale"), value("BodyWidthScale"), value("BodyDepthScale")
end

local function korbloxRatio(bodyScale, size, reference)
    local proportion = positive(size) / positive(reference)
    return math.clamp((bodyScale + proportion) * 0.5, KORBLOX_MIN_SCALE, KORBLOX_MAX_SCALE)
end

local function setKorbloxMeshScale(part, scale, offset)
    local mesh = part and part:FindFirstChildOfClass("SpecialMesh")
    if not mesh then return end
    mesh.Scale = scale
    mesh.Offset = offset * scale
end

local function updateKorbloxScale(character)
    if not character or character:GetAttribute(ATTR_CUSTOM) ~= true then return end
    local upper = character:FindFirstChild("RightUpperLeg")
    local lower = character:FindFirstChild("RightLowerLeg")
    if not upper or not lower then return end
    local humanoid = character:FindFirstChildOfClass("Humanoid")
    local heightScale, widthScale, depthScale = korbloxScales(humanoid)
    local upperReference = KORBLOX_UPPER_REFERENCE_LEG_SIZE
    local lowerReference = KORBLOX_LOWER_REFERENCE_LEG_SIZE
    local width = korbloxRatio(widthScale, (upper.Size.X + lower.Size.X) * 0.5, (upperReference.X + lowerReference.X) * 0.5)
    local depth = korbloxRatio(depthScale, (upper.Size.Z + lower.Size.Z) * 0.5, (upperReference.Z + lowerReference.Z) * 0.5)
    local height = korbloxRatio(heightScale, upper.Size.Y + lower.Size.Y, upperReference.Y + lowerReference.Y)
    local scale = Vector3.new(width, height, depth)
    setKorbloxMeshScale(character:FindFirstChild(KORBLOX_UPPER_NAME, true), scale, KORBLOX_UPPER_OFFSET)
    setKorbloxMeshScale(character:FindFirstChild(KORBLOX_LOWER_NAME, true), scale, KORBLOX_LOWER_OFFSET)
end

local function updatePartTransform(part, leg)
    if not part or not leg or not part.Parent then return end
    local weld = part:FindFirstChildOfClass("Weld")
    if weld then
        weld.Part0, weld.Part1 = leg, part
        weld.C0, weld.C1 = CFrame.new(), CFrame.new()
    end
    pcall(function() part.CFrame = leg.CFrame end)
end

local function updateKorbloxTransform(character)
    if not character or character:GetAttribute(ATTR_CUSTOM) ~= true then return end
    updatePartTransform(character:FindFirstChild(KORBLOX_UPPER_NAME, true), character:FindFirstChild("RightUpperLeg"))
    updatePartTransform(character:FindFirstChild(KORBLOX_LOWER_NAME, true), character:FindFirstChild("RightLowerLeg"))
end

local function watchKorbloxScale(character)
    clearKorbloxConnections(character)
    local humanoid = character:FindFirstChildOfClass("Humanoid")
    local upper = character:FindFirstChild("RightUpperLeg")
    local lower = character:FindFirstChild("RightLowerLeg")
    if not humanoid or not upper or not lower then return end
    local connections = {}
    korbloxConnections[character] = connections
    local function changed()
        if not character.Parent or character:GetAttribute(ATTR_CUSTOM) ~= true then
            clearKorbloxConnections(character)
            return
        end
        updateKorbloxScale(character)
        updateKorbloxTransform(character)
    end
    local function connect(object, property, callback)
        if not object then return end
        local ok, connection = pcall(function()
            return object:GetPropertyChangedSignal(property):Connect(callback)
        end)
        if ok and connection then table.insert(connections, connection) end
    end
    for _, name in ipairs({ "BodyWidthScale", "BodyDepthScale", "BodyHeightScale" }) do
        connect(humanoid:FindFirstChild(name), "Value", changed)
    end
    connect(upper, "Size", changed)
    connect(lower, "Size", changed)
    for _, name in ipairs(RIGHT_LEG) do
        local part = character:FindFirstChild(name)
        if part then
            local function hide()
                if character:GetAttribute(ATTR_CUSTOM) ~= true then return end
                if part.Transparency ~= 1 then part.Transparency = 1 end
                if part.LocalTransparencyModifier ~= 1 then part.LocalTransparencyModifier = 1 end
            end
            connect(part, "Transparency", hide)
            connect(part, "LocalTransparencyModifier", hide)
        end
    end
    local ok, ancestry = pcall(function()
        return character.AncestryChanged:Connect(function(_, parent)
            if not parent then clearKorbloxConnections(character) end
        end)
    end)
    if ok and ancestry then table.insert(connections, ancestry) end
end

local function createKorbloxPart(name, meshId, leg)
    local part = Instance.new("Part")
    part.Name = name
    part.Size = Vector3.new(1, 1, 1)
    part.Transparency = 0
    part.LocalTransparencyModifier = 0
    part.CanCollide = false
    part.CanTouch = false
    part.CanQuery = false
    part.Anchored = false
    part.Massless = true
    part:SetAttribute(KORBLOX_CUSTOM_PART_ATTR, true)
    local mesh = Instance.new("SpecialMesh")
    mesh.Name = "VavilonKorbloxMesh"
    mesh.MeshType = Enum.MeshType.FileMesh
    mesh.MeshId = meshId
    mesh.TextureId = KORBLOX_TEXTURE_ASSET
    mesh.Parent = part
    part.CFrame = leg.CFrame
    local weld = Instance.new("Weld")
    weld.Part0 = leg
    weld.Part1 = part
    weld.C0 = CFrame.new()
    weld.C1 = CFrame.new()
    weld.Parent = part
    part.Parent = leg
    return part
end

function Extra.SetKorblox(character, enabled)
    if not character then return false end
    local ok, err = pcall(function()
        removeBone(character)
        character:SetAttribute(ATTR_CUSTOM, false)
        setLegTransparency(character, 0, 0, 0)
        if not enabled then return end
        local upperLeg = character:FindFirstChild("RightUpperLeg")
        local lowerLeg = character:FindFirstChild("RightLowerLeg")
        if not upperLeg or not lowerLeg then
            error("R15 right leg not found", 0)
        end
        setLegTransparency(character, 1, 1, 1)
        character:SetAttribute(ATTR_CUSTOM, true)
        createKorbloxPart(KORBLOX_UPPER_NAME, KORBLOX_UPPER_MESH_ASSET, upperLeg)
        createKorbloxPart(KORBLOX_LOWER_NAME, KORBLOX_LOWER_MESH_ASSET, lowerLeg)
        updateKorbloxScale(character)
        updateKorbloxTransform(character)
        watchKorbloxScale(character)
    end)
    if not ok then
        pcall(function()
            removeBone(character)
            character:SetAttribute(ATTR_CUSTOM, false)
            setLegTransparency(character, 0, 0, 0)
        end)
        warn("[Vavilon Korblox]", err)
        return false, tostring(err)
    end
    return true
end

ScaleAdapter = (function()
    local states = setmetatable({}, { __mode = "k" })
    local pending = setmetatable({}, { __mode = "k" })
    local axes = {
        { key = "Width", description = "WidthScale", humanoid = "BodyWidthScale" },
        { key = "Depth", description = "DepthScale", humanoid = "BodyDepthScale" },
    }
    local direct = {
        { key = "Height", description = "HeightScale", humanoid = "BodyHeightScale" },
        { key = "Head", description = "HeadScale", humanoid = "HeadScale" },
        { key = "Proportion", description = "ProportionScale", humanoid = "BodyProportionScale" },
        { key = "BodyType", description = "BodyTypeScale", humanoid = "BodyTypeScale" },
    }

    local function number(value)
        return tonumber(value) or 1
    end

    local function combine(server, target)
        return math.clamp(server * target, 0.55, 1.8)
    end

    local function same(a, b)
        return a ~= nil and b ~= nil and math.abs(a - b) < 0.0001
    end

    local function disconnect(state)
        if not state then return end
        for _, connection in ipairs(state.connections) do
            pcall(function() connection:Disconnect() end)
        end
        state.connections = {}
    end

    local function write(humanoid, name, value)
        local object = humanoid:FindFirstChild(name)
        if object then
            pcall(function() object.Value = value end)
        end
    end

    local function writeScales(state)
        state.syncing = true
        for _, axis in ipairs(direct) do
            write(state.humanoid, axis.humanoid, state.target[axis.key])
        end
        for _, axis in ipairs(axes) do
            local value = combine(state.server[axis.key], state.target[axis.key])
            state.expected[axis.key] = value
            write(state.humanoid, axis.humanoid, value)
        end
        state.syncing = false
    end

    local function refresh(state)
        pcall(function() state.humanoid:BuildRigFromAttachments() end)
        updateKorbloxScale(state.character)
        updateKorbloxTransform(state.character)
    end

    local function rebuild(state)
        if state.suspended or states[state.character] ~= state or not state.character.Parent then return end
        state.revision += 1
        local revision = state.revision
        writeScales(state)
        task.defer(function()
            if state.suspended or states[state.character] ~= state or state.revision ~= revision then return end
            refresh(state)
        end)
    end

    local function watch(state, axis)
        local object = state.humanoid:FindFirstChild(axis.humanoid)
        if not object then return end
        local connection = object:GetPropertyChangedSignal("Value"):Connect(function()
            if state.suspended or states[state.character] ~= state or state.syncing then return end
            local current = number(object.Value)
            if same(current, state.expected[axis.key]) then return end
            state.server[axis.key] = current
            rebuild(state)
        end)
        table.insert(state.connections, connection)
    end

    local function prepare(character, humanoid, description)
        if not description or not humanoid then return nil end
        local previous = states[character]
        local server, target = {}, {}
        for _, axis in ipairs(axes) do
            local object = humanoid:FindFirstChild(axis.humanoid)
            local current = number(object and object.Value)
            if previous and same(current, previous.expected[axis.key]) then
                current = previous.server[axis.key]
            end
            server[axis.key] = current
            target[axis.key] = number(description[axis.description])
        end
        for _, axis in ipairs(direct) do
            target[axis.key] = tonumber(description[axis.description])
        end
        local ok, adaptedDescription = pcall(function()
            local copy = description:Clone()
            for _, axis in ipairs(axes) do
                copy[axis.description] = combine(server[axis.key], target[axis.key])
            end
            return copy
        end)
        if previous then previous.suspended = true end
        local adaptation = {
            character = character,
            humanoid = humanoid,
            description = ok and adaptedDescription or nil,
            server = server,
            target = target,
            expected = {},
            connections = {},
            previous = previous,
            revision = 0,
            syncing = false,
            suspended = false,
        }
        pending[character] = adaptation
        return adaptation
    end

    local function commit(character, adaptation)
        if not adaptation or adaptation.cancelled or pending[character] ~= adaptation then return false end
        pending[character] = nil
        local previous = adaptation.previous
        if states[character] ~= previous then return false end
        states[character] = adaptation
        adaptation.previous = nil
        if previous then disconnect(previous) end
        disconnect(adaptation)
        writeScales(adaptation)
        refresh(adaptation)
        for _, axis in ipairs(axes) do watch(adaptation, axis) end
        return true
    end

    local function cancel(adaptation)
        if not adaptation or adaptation.cancelled then return end
        adaptation.cancelled = true
        local isPending = pending[adaptation.character] == adaptation
        if isPending then pending[adaptation.character] = nil end
        if isPending and adaptation.previous and states[adaptation.character] == adaptation.previous then
            adaptation.previous.suspended = false
        end
    end

    local function reset(character)
        pending[character] = nil
        local state = states[character]
        states[character] = nil
        if state then
            state.suspended = true
            disconnect(state)
        end
    end

    return { Prepare = prepare, Commit = commit, Cancel = cancel, Reset = reset }
end)()

function Extra.ApplyAppearance(character, nameOrId)
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    if not humanoid or humanoid.RigType ~= Enum.HumanoidRigType.R15 then
        return false, "нужен R15-персонаж"
    end
    local request = beginRequest(character)
    local requestId = request.id
    local function current()
        if isApplying[character] ~= requestId then return false end
        local activeRequestId = activeRequestIds[character]
        if requestId ~= activeRequestId then return false end
        return requestIsCurrent(request)
    end
    local function yield()
        task.wait(0.01)
        if not current() then error("запрос устарел", 0) end
    end
    local function fail(message)
        cancelRequest(request, true)
        return false, message
    end
    return asyncCall(function()
        if not current() then return false, "запрос устарел" end
        local userId, err = Extra.ResolveUserId(nameOrId)
        task.wait(0.01)
        if not current() then return fail("запрос устарел") end
        if not userId then return fail(err) end

        local profileJobs = {
            function()
                local appModel = fetchAppearance(userId)
                if not current() then
                    if appModel then pcall(function() appModel:Destroy() end) end
                    return
                end
                request.appModel = appModel
            end,
            function()
                request.description = fetchDescription(userId)
            end,
        }
        if not runParallel(profileJobs, AVATAR_REQUEST_TIMEOUT) then
            return fail("request timed out")
        end
        if not current() then return fail("запрос устарел") end
        local desc = request.description
        if not desc then return fail("не удалось загрузить аватар") end

        request.adaptation = ScaleAdapter.Prepare(character, humanoid, desc)
        local modelDescription = request.adaptation and request.adaptation.description or desc
        local refModel = buildModel(modelDescription, modelCacheKey(userId, modelDescription))
        task.wait(0.01)
        if not current() then
            if refModel then pcall(function() refModel:Destroy() end) end
            return fail("запрос устарел")
        end
        if not refModel then return fail("не удалось загрузить аватар") end
        request.refModel = refModel

        if not preloadAssets(request.refModel, request.appModel, desc) then
            return fail("request timed out")
        end
        task.wait(0.01)
        if not current() then return fail("запрос устарел") end

        local ok, applyError = pcall(function()
            if not current() then error("запрос устарел", 0) end
            pcall(Extra.StopEmote, character)
            local custom = character:GetAttribute(ATTR_CUSTOM) == true
            removeBone(character)
            character:SetAttribute(ATTR_CUSTOM, false)
            setLegTransparency(character, 0, 0, 0)
            snapshot(character, yield)
            yield()
            clearLook(character, yield)
            applyBody(character, request.refModel, yield)
            pcall(function() humanoid:BuildRigFromAttachments() end)
            local refHumanoid = request.refModel:FindFirstChildOfClass("Humanoid")
            if refHumanoid and not humanoid.AutomaticScalingEnabled then
                humanoid.HipHeight = refHumanoid.HipHeight
            end

            local source = request.refModel:FindFirstChildOfClass("Accessory") and request.refModel or request.appModel
            if source then
                for _, child in ipairs(source:GetChildren()) do
                    if child:IsA("Accessory") then
                        attachAccessory(character, cloneSafe(child))
                        yield()
                    end
                end
            end
            for _, className in ipairs(CLOTHES) do
                local item = request.refModel:FindFirstChildOfClass(className)
                    or (request.appModel and request.appModel:FindFirstChildOfClass(className))
                if item then cloneSafe(item).Parent = character end
                yield()
            end

            applyFace(character, request.refModel, request.appModel, desc)
            yield()
            Extra.SetKorblox(character, custom)
            applyAnimations(character, request.refModel, request.appModel, yield)
            restartAnimate(character)
            syncEmotes(character, safe(function() return desc:GetEmotes() end),
                safe(function() return desc:GetEquippedEmotes() end))
        end)

        if not current() then return fail("запрос устарел") end
        if not ok then return fail(tostring(applyError)) end
        if not ScaleAdapter.Commit(character, request.adaptation) then
            return fail("не удалось применить масштаб аватара")
        end
        if not current() then return fail("запрос устарел") end
        completeRequest(request)
        return true, nil, userId
    end, AVATAR_REQUEST_TIMEOUT, function()
        if activeRequests[character] == request then cancelRequest(request, true) end
    end, function(cancel)
        request.cancelWait = cancel
    end)
end

function Extra.ResetAppearance(character)
    if not character then return false, "нет персонажа" end
    ScaleAdapter.Reset(character)
    local active = activeRequests[character]
    if active then cancelRequest(active) end
    pcall(Extra.StopEmote, character)
    local snap = snapshots[character]
    if not snap then return false, "нечего восстанавливать" end
    local humanoid = character:FindFirstChildOfClass("Humanoid")

    removeBone(character)
    character:SetAttribute(ATTR_CUSTOM, false)
    setLegTransparency(character, 0, 0, 0)
    clearLook(character)

    if humanoid then
        humanoid.AutomaticScalingEnabled = false
        for name, value in pairs(snap.scales) do
            local v = humanoid:FindFirstChild(name)
            if v then v.Value = value end
        end
    end

    for name, data in pairs(snap.parts) do
        local part = character:FindFirstChild(name)
        if part then
            if data.mesh and part:IsA("MeshPart") then
                pcall(function() part:ApplyMesh(data.mesh) end)
                part.TextureID = data.mesh.TextureID
                replaceWrapTargets(part, data.mesh)
            end
            part.Size, part.Transparency, part.Color = data.size, data.transparency, data.color
            local originalSize = part:FindFirstChild("OriginalSize")
            if originalSize and data.originalSize then originalSize.Value = data.originalSize end
            for attName, cf in pairs(data.attachments) do
                local att = part:FindFirstChild(attName)
                if att then
                    att.CFrame = cf
                    local originalPosition = att:FindFirstChild("OriginalPosition")
                    if originalPosition and data.originals[attName] then originalPosition.Value = data.originals[attName] end
                end
            end
        end
    end

    if humanoid then
        pcall(function() humanoid:BuildRigFromAttachments() end)
    end

    for key, motor in pairs(findMotors(character)) do
        local saved = snap.motors[key]
        if saved then motor.C0, motor.C1 = saved[1], saved[2] end
    end

    local head = character:FindFirstChild("Head")
    if head then
        for _, item in ipairs(snap.head) do cloneSafe(item).Parent = head end
    end
    for _, item in ipairs(snap.clothes) do cloneSafe(item).Parent = character end
    for _, item in ipairs(snap.accessories) do attachAccessory(character, cloneSafe(item)) end

    local animate = character:FindFirstChild("Animate")
    if animate then
        for _, name in ipairs(ANIMS) do
            local current = animate:FindFirstChild(name)
            if current then current:Destroy() end
        end
        for _, value in pairs(snap.anims) do
            local current = animate:FindFirstChild(value.Name)
            if current then current:Destroy() end
            cloneSafe(value).Parent = animate
        end
    end

    if humanoid then
        humanoid.HipHeight = snap.hipHeight
        humanoid.AutomaticScalingEnabled = snap.autoScale
    end
    restartAnimate(character)
    syncEmotes(character, snap.emotes, snap.equipped)
    return true
end
