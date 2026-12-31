--[[
    Vavilon Extra: /char, визуальная оболочка поверх настоящего персонажа (R15, клиент)

    source = LocalPlayer.Character: не удаляется и не подменяется, локально невидим.
    clone  = картинка в CurrentCamera: без физики, повторяет позу, регдолл и 6 скейлов source.
    Все сетевые запросы идут через task.spawn; результат приходит в callback(ok, err, userId).
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")

local LocalPlayer = Players.LocalPlayer

local Extra = {}
Extra.CurrentEmotes = {}
Extra.CurrentEmoteSlots = {} -- [номер слота] = имя, для порядка в своём колесе

local KORBLOX_RIGHT_LEG = 139607718
local RENDER_STEP = "VavilonExtraShell"
local SCALES = {
    { value = "BodyWidthScale", property = "WidthScale" },
    { value = "BodyDepthScale", property = "DepthScale" },
    { value = "BodyHeightScale", property = "HeightScale" },
    { value = "HeadScale", property = "HeadScale" },
    { value = "BodyProportionScale", property = "ProportionScale" },
    { value = "BodyTypeScale", property = "BodyTypeScale" },
}
local LEG_CHAIN = {
    { "LowerTorso", "Root" },
    { "LeftUpperLeg", "LeftHip" },
    { "LeftLowerLeg", "LeftKnee" },
    { "LeftFoot", "LeftAnkle" },
}

local env: any = (getgenv and getgenv()) or _G
if env.__VavilonExtra and env.__VavilonExtra.Unload then
    pcall(env.__VavilonExtra.Unload)
end

local state: any = {
    target = nil, -- что просили в /char (ник или id)
    appliedTarget = nil,
    korblox = false,
    appliedKorblox = false,
    clone = nil,
    cloneEmote = nil,
    animationSet = nil,
    source = nil,
    generation = 0,
    previewViewport = nil,
    emote = nil,
    emoteData = nil,
    headless = false,
    noAccessories = false,
    recovering = false,
}

local idCache: any = {}
local descriptionCache: any = {} -- [userId] = HumanoidDescription (не изменять, только Clone)
local animationCache: any = {}
local hidden: any = {} -- объект source -> исходная Transparency
local visualOriginal: any = setmetatable({}, { __mode = "k" })
local visualApplied: any = setmetatable({}, { __mode = "k" })
local originalAnimations: any = setmetatable({}, { __mode = "k" })
local bindings: any = {}
local lifeConnections: any = {}

---------------------------------------------------------------------------
-- Общие утилиты
---------------------------------------------------------------------------

local function getHumanoid(character: any): any
    return character and character:FindFirstChildOfClass("Humanoid")
end

local function visibleModel(): any
    local clone = state.clone
    if clone then
        local ok, parent = pcall(function() return clone.Parent end)
        if ok and parent then return clone end
    end
    return LocalPlayer.Character
end

local function restartAnimate(character: any)
    local animate = character and character:FindFirstChild("Animate")
    if not animate or not animate:IsA("LocalScript") then return end
    local humanoid = getHumanoid(character)
    local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
    animate.Disabled = true
    if animator then
        for _, track in ipairs(animator:GetPlayingAnimationTracks()) do
            pcall(function() track:Stop(0) end)
        end
    end
    task.defer(function()
        if animate.Parent == character then animate.Disabled = false end
    end)
end

local function getAssetObjects(url: string): any
    local ok, objects = pcall(function()
        return (game :: any):GetObjects(url)
    end)
    if ok then return objects end
    if getobjects then return getobjects(url) end
    error(objects, 0)
end

---------------------------------------------------------------------------
-- Эмоции: играют на source (без конфликтов), клон копирует позу
---------------------------------------------------------------------------

local function stopEmoteTrack()
    local track = state.emote
    local cloneTrack = state.cloneEmote
    state.emote = nil
    state.cloneEmote = nil
    if track then pcall(function() track:Stop(0.15) end) end
    if cloneTrack then pcall(function() cloneTrack:Stop(0.15) end) end
end

function Extra.StopEmote(_character: any)
    stopEmoteTrack()
    return true
end

local function emoteValueId(value: any): any
    if type(value) == "table" then
        return value[1] or value.id or value.AnimationId or value.animationId or value.assetId
    end
    return value
end

-- Может ждать загрузку ассета, поэтому меню не должно зависеть от результата мгновенно
function Extra.PlayEmote(_character: any, animId: any): (any, string?)
    local humanoid = getHumanoid(LocalPlayer.Character)
    local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
    if not animator then return nil, "нет Animator" end

    if type(animId) == "string" and Extra.CurrentEmotes[animId] ~= nil then
        animId = emoteValueId(Extra.CurrentEmotes[animId])
    end
    local id = tostring(animId or ""):match("%d+")
    if not id then return nil, "неверный id" end

    stopEmoteTrack()
    local animation = Instance.new("Animation")
    animation.AnimationId = "rbxassetid://" .. id
    local ok, objects = pcall(getAssetObjects, "rbxassetid://" .. id)
    if ok and objects and objects[1] and objects[1]:IsA("Animation") then
        animation.AnimationId = objects[1].AnimationId
    end
    local loaded, track = pcall(function() return animator:LoadAnimation(animation) end)
    if not loaded then return nil, tostring(track) end

    stopEmoteTrack() -- пока ждали ассет, могли запустить другую
    track.Priority = Enum.AnimationPriority.Action4
    state.emote = track
    track:Play(0.15)
    local clone = state.clone
    local cloneAnimator = clone and getHumanoid(clone) and getHumanoid(clone):FindFirstChildOfClass("Animator")
    if cloneAnimator then
        local okClone, cloneTrack = pcall(function() return cloneAnimator:LoadAnimation(animation) end)
        if okClone and cloneTrack then
            cloneTrack.Priority = Enum.AnimationPriority.Action4
            state.cloneEmote = cloneTrack
            cloneTrack:Play(0.15)
        end
    end
    return track
end

-- Колесо на «.» читает дочерний HumanoidDescription живого Humanoid.
-- ApplyDescription не вызываем: внешность, одежда и скейлы source не меняются.
local function pushEmotes(character: any)
    local data = state.emoteData
    if not data or not character then return end
    task.spawn(function()
        local humanoid = character:WaitForChild("Humanoid", 10)
        if not humanoid then return end
        local description = humanoid:FindFirstChildOfClass("HumanoidDescription")
            or humanoid:WaitForChild("HumanoidDescription", 3)
        -- пока ждали, могли выбрать другой скин или возродиться
        if data ~= state.emoteData or LocalPlayer.Character ~= character then return end
        if not description then
            description = Instance.new("HumanoidDescription")
            description.Parent = humanoid
        end
        local ok, err = pcall(function()
            description:SetEmotes(data.emotes)
            description:SetEquippedEmotes(data.equipped)
        end)
        if not ok then warn("[Vavilon emotes]", err) end
    end)
end

local function syncEmotes(description: any)
    table.clear(Extra.CurrentEmotes)
    table.clear(Extra.CurrentEmoteSlots)
    state.emoteData = nil
    if not description then return end

    local okAll, emotes = pcall(function() return description:GetEmotes() end)
    local okEq, equipped = pcall(function() return description:GetEquippedEmotes() end)
    if not okAll or not emotes then return end

    local slots: any = {}
    if okEq and equipped then
        for _, slot in ipairs(equipped) do
            if emotes[slot.Name] then
                table.insert(slots, { Slot = slot.Slot, Name = slot.Name })
            end
        end
    end
    -- у цели ничего не экипировано: берём до 8 имеющихся, иначе колесо будет пустым
    local hasEquipped = #slots > 0
    if not hasEquipped then
        local names = {}
        for name in pairs(emotes) do
            table.insert(names, name)
        end
        table.sort(names)
        for index = 1, math.min(#names, 8) do
            table.insert(slots, { Slot = index, Name = names[index] })
        end
    end

    for _, slot in ipairs(slots) do
        Extra.CurrentEmoteSlots[slot.Slot] = slot.Name
        Extra.CurrentEmotes[slot.Name] = emotes[slot.Name]
    end
    if not hasEquipped then
        for name, ids in pairs(emotes) do
            Extra.CurrentEmotes[name] = ids
        end
    end

    local order = {}
    for _, slot in ipairs(slots) do
        order[#order + 1] = slot
    end
    state.emoteData = { emotes = emotes, equipped = order }
    pushEmotes(LocalPlayer.Character)
    pcall(function() StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.EmotesMenu, true) end)
end

---------------------------------------------------------------------------
-- Профили (кэш; вызывать только из task.spawn)
---------------------------------------------------------------------------

local function callPlayers(asyncName: string, oldName: string, ...): (boolean, any)
    local players: any = Players
    local args = table.pack(...)
    local ok, result = pcall(function()
        return players[asyncName](players, table.unpack(args, 1, args.n))
    end)
    if not ok then
        ok, result = pcall(function()
            return players[oldName](players, table.unpack(args, 1, args.n))
        end)
    end
    return ok, result
end

function Extra.ResolveUserId(nameOrId: any): (number?, string?)
    local text = tostring(nameOrId or ""):gsub("^%s+", ""):gsub("%s+$", "")
    text = text:gsub("^@", "")
    if text == "" then return nil, "пустой ник или id" end
    local numeric = tonumber(text)
    if numeric and numeric > 0 and numeric % 1 == 0 then return numeric end
    local key = text:lower()
    if idCache[key] then return idCache[key] end
    local ok, userId = callPlayers("GetUserIdFromNameAsync", "GetUserIdFromNameAsync", text)
    if not ok then return nil, "игрок не найден" end
    idCache[key] = userId
    return userId
end

local function fetchDescription(userId: number): any
    if descriptionCache[userId] then return descriptionCache[userId] end
    local ok, description = callPlayers("GetHumanoidDescriptionFromUserIdAsync", "GetHumanoidDescriptionFromUserId", userId)
    if not ok then return nil end
    descriptionCache[userId] = description
    return description
end

---------------------------------------------------------------------------
-- Анимации целевого скина
---------------------------------------------------------------------------

local ANIMATION_SLOTS = {
    { folder = "idle", property = "IdleAnimation", default = 507766388 },
    { folder = "walk", property = "WalkAnimation", default = 507777826 },
    { folder = "run", property = "RunAnimation", default = 507767714 },
    { folder = "jump", property = "JumpAnimation", default = 507765000 },
    { folder = "fall", property = "FallAnimation", default = 507767968 },
    { folder = "climb", property = "ClimbAnimation", default = 507765644 },
    { folder = "swim", property = "SwimAnimation", default = 507784897 },
    { folder = "swimidle", property = "SwimAnimation", default = 507785072 },
}

-- В desc лежит id каталожного пакета, а не самой анимации: достаём Animation изнутри
local function packAnimations(assetId: number, folderName: string): { string }
    local key = folderName .. ":" .. assetId
    if animationCache[key] then return animationCache[key] end
    local ids: { string } = {}
    local ok, objects = pcall(getAssetObjects, "rbxassetid://" .. assetId)
    if ok and objects then
        for _, object in ipairs(objects) do
            local list = object:GetDescendants()
            table.insert(list, object)
            table.sort(list, function(a, b) return a.Name < b.Name end)
            for _, item in ipairs(list) do
                if item:IsA("Animation") and item.Parent and item.Parent.Name:lower() == folderName then
                    table.insert(ids, item.AnimationId)
                end
            end
        end
    end
    if #ids > 0 then animationCache[key] = ids end
    return ids
end

-- Только загрузка (может ждать сеть), персонажа не трогает
local function loadAnimationSet(description: any): any
    local set = {}
    for _, slot in ipairs(ANIMATION_SLOTS) do
        local assetId = description[slot.property]
        local ids = if assetId ~= 0 then packAnimations(assetId, slot.folder) else {}
        if #ids == 0 then ids = { "rbxassetid://" .. slot.default } end
        set[slot.folder] = ids
    end
    return set
end

-- set == nil возвращает исходные анимации
local function writeAnimations(character: any, set: any)
    local animate = character and character:FindFirstChild("Animate")
    if not animate then return end
    for animation, id in pairs(originalAnimations) do
        if animation:IsDescendantOf(animate) then animation.AnimationId = id end
    end
    if set then
        for folderName, ids in pairs(set) do
            local folder = animate:FindFirstChild(folderName)
            if folder then
                local index = 0
                local children = folder:GetChildren()
                table.sort(children, function(a, b) return a.Name < b.Name end)
                for _, animation in ipairs(children) do
                    if animation:IsA("Animation") then
                        index += 1
                        if originalAnimations[animation] == nil then
                            originalAnimations[animation] = animation.AnimationId
                        end
                        animation.AnimationId = ids[(index - 1) % #ids + 1]
                    end
                end
            end
        end
    end
    restartAnimate(character)
end

---------------------------------------------------------------------------
-- Превью LIVE 3D AVATAR
---------------------------------------------------------------------------

local function isToolObject(object: any): boolean
    return object:IsA("Tool") or object:FindFirstAncestorOfClass("Tool") ~= nil
end

local function visualObjectKinds(object: any): (boolean, boolean)
    local head, accessory = false, false
    local current = object
    while current do
        if current.Name == "Head" or current.Name == "Face" then
            head = true
        end
        if current:IsA("Accessory") then
            accessory = true
        end
        current = current.Parent
    end
    return head, accessory
end

local function visualBase(object: any)
    local original = visualOriginal[object]
    if not original then
        local transparency = object.Transparency
        local ltm = object.LocalTransparencyModifier or 0
        if hidden[object] ~= nil then
            transparency = hidden[object]
            ltm = 0
        end
        original = {
            transparency = transparency,
            ltm = ltm,
        }
        visualOriginal[object] = original
    end
    return original
end

local function applyVisualObjectState(object: any): boolean
    if isToolObject(object) then return false end
    local head, accessory = visualObjectKinds(object)
    if not head and not accessory then return false end
    local original = visualBase(object)
    local applied = visualApplied[object]
    if not applied then
        applied = {}
        visualApplied[object] = applied
    end
    if head and state.headless then
        applied.headless = true
    else
        applied.headless = nil
    end
    if accessory and state.noAccessories then
        applied.noAccessories = true
    else
        applied.noAccessories = nil
    end
    local hidden = applied.headless == true or applied.noAccessories == true
    pcall(function()
        if hidden then
            object.Transparency = 1
            object.LocalTransparencyModifier = 1
        else
            object.Transparency = original.transparency
            object.LocalTransparencyModifier = original.ltm
        end
    end)
    return hidden
end

local function applyVisualStateToModel(model: any)
    if not model then return end
    pcall(function()
        for _, object in ipairs(model:GetDescendants()) do
            if object:IsA("BasePart") or object:IsA("Decal") then
                applyVisualObjectState(object)
            end
        end
    end)
end

local function renderPreview(viewport: any, character: any): boolean
    if not viewport or not character or not character.Parent then return false end
    local validCharacter, valid = pcall(function()
        local humanoid = getHumanoid(character)
        local root = character:FindFirstChild("HumanoidRootPart", true)
        if not root or not root.Parent then return false end
        if humanoid then
            if humanoid.Health <= 0 then return false end
            local okState, humanoidState = pcall(function() return humanoid:GetState() end)
            if okState and humanoidState == Enum.HumanoidStateType.Dead then return false end
        end
        return true
    end)
    if not validCharacter or not valid then return false end

    local copy
    local ok, err = pcall(function()
        character.Archivable = true
        for _, object in ipairs(character:GetDescendants()) do
            object.Archivable = true
        end
        copy = character:Clone()
        for _, object in ipairs(copy:GetDescendants()) do
            if object:IsA("LuaSourceContainer") then
                object:Destroy()
            elseif object:IsA("BasePart") or object:IsA("Decal") then
                if isToolObject(object) or object.LocalTransparencyModifier == 1 then
                    object.Transparency = 0
                end
                object.LocalTransparencyModifier = 0
            end
        end
        local root = copy:FindFirstChild("HumanoidRootPart", true)
        local humanoid = getHumanoid(copy)
        if not root then error("нет HumanoidRootPart", 0) end
        root.Anchored = true
        if humanoid then
            humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
        end

        for _, child in ipairs(viewport:GetChildren()) do
            if child:IsA("WorldModel") or child:IsA("Camera") then
                child:Destroy()
            end
        end
        local world = Instance.new("WorldModel")
        world.Parent = viewport
        copy:PivotTo(CFrame.new())
        copy.Parent = world
        applyVisualStateToModel(copy)

        local boxCFrame, boxSize = copy:GetBoundingBox()
        local camera = Instance.new("Camera")
        camera.FieldOfView = 30
        local distance = (math.max(boxSize.Y, boxSize.X) * 0.6) / math.tan(math.rad(15)) + boxSize.Z
        local center = boxCFrame.Position
        camera.CFrame = CFrame.lookAt(center + root.CFrame.LookVector * distance, center)
        camera.Parent = viewport
        viewport.CurrentCamera = camera
    end)
    if not ok and copy then pcall(function() copy:Destroy() end) end
    if not ok then warn("[Vavilon Preview]", err) end
    return ok
end

---------------------------------------------------------------------------
-- Скрытие source (Shirt/Pants/ShirtGraphic рисуются на деталях и исчезают вместе с ними)
---------------------------------------------------------------------------

local function restoreHiddenObject(object: any, transparency: any)
    local original = visualOriginal[object]
    local base = transparency
    local ltm = 0
    if original then
        base = original.transparency
        ltm = original.ltm or 0
    elseif base == nil then
        base = object.Transparency
    end
    if not original then
        original = { transparency = base, ltm = ltm }
        visualOriginal[object] = original
    end
    hidden[object] = nil
    visualApplied[object] = nil
    pcall(function()
        object.Transparency = base
        object.LocalTransparencyModifier = ltm
    end)
end

local function restoreToolTree(tool: any)
    local restore = {}
    for object, transparency in pairs(hidden) do
        if object == tool or object:IsDescendantOf(tool) then
            table.insert(restore, { object = object, transparency = transparency })
        end
    end
    for _, item in ipairs(restore) do
        restoreHiddenObject(item.object, item.transparency)
    end
end

local function track(object: any)
    if object:IsA("Tool") or object:FindFirstAncestorOfClass("Tool") then
        local tool = object:IsA("Tool") and object or object:FindFirstAncestorOfClass("Tool")
        if tool then restoreToolTree(tool) end
        pcall(function() object.LocalTransparencyModifier = 0 end)
        return
    end
    if object:IsA("BasePart") or object:IsA("Decal") then
        local original = visualBase(object)
        if hidden[object] == nil then
            hidden[object] = original.transparency
        end
        object.Transparency = 1
        object.LocalTransparencyModifier = 1
    end
end

local function enforceHidden(source: any)
    local restore = {}
    for object, transparency in pairs(hidden) do
        if isToolObject(object) then
            table.insert(restore, { object = object, transparency = transparency })
        else
            pcall(function()
                object.Transparency = 1
                object.LocalTransparencyModifier = 1
            end)
        end
    end
    for _, item in ipairs(restore) do
        restoreHiddenObject(item.object, item.transparency)
    end
    if source and os.clock() >= (state.nextToolScan or 0) then
        state.nextToolScan = os.clock() + 0.25
        pcall(function()
            for _, object in ipairs(source:GetDescendants()) do
                if isToolObject(object) then
                    if hidden[object] ~= nil then
                        restoreHiddenObject(object, hidden[object])
                    end
                    pcall(function() object.LocalTransparencyModifier = 0 end)
                end
            end
        end)
    end
end

local function showSource()
    for object, transparency in pairs(hidden) do
        restoreHiddenObject(object, transparency)
    end
    table.clear(hidden)
    applyVisualStateToModel(LocalPlayer.Character)
end

---------------------------------------------------------------------------
-- Привязка клона к source
---------------------------------------------------------------------------

local function unbind()
    for _, connection in ipairs(bindings) do
        connection:Disconnect()
    end
    table.clear(bindings)
    pcall(function() RunService:UnbindFromRenderStep(RENDER_STEP) end)
end

local function findJoint(model: any, partName: string, jointName: string): any
    local part = model:FindFirstChild(partName)
    local joint = part and part:FindFirstChild(jointName)
    return if joint and joint:IsA("Motor6D") then joint else nil
end

-- Расстояние от центра корня до подошвы в позе покоя (по суставам, без анимации)
local function legDepth(model: any): number?
    local cframe = CFrame.new()
    for _, link in ipairs(LEG_CHAIN) do
        local joint = findJoint(model, link[1], link[2])
        if not joint then return nil end
        cframe = cframe * joint.C0 * joint.C1:Inverse()
    end
    local foot = model:FindFirstChild("LeftFoot")
    return foot.Size.Y / 2 - cframe.Position.Y
end

local function jointKey(motor: any): string
    return motor.Parent.Name .. "/" .. motor.Name
end

local refresh -- объявлено заранее: нужен в RenderStep внутри bind

local function setCloneParent(clone: any, camera: any): boolean
    if state.clone ~= clone or not camera then return false end
    local ok, parent = pcall(function()
        clone.Parent = camera
        return clone.Parent
    end)
    return ok and parent == camera
end

local function recoverClone(clone: any)
    local current = state.clone == clone
    if current then state.clone = nil end
    pcall(function() clone:Destroy() end)
    if current and not state.recovering and (state.target or state.korblox) then
        state.recovering = true
        task.spawn(refresh)
        task.delay(2, function() state.recovering = false end)
    end
end

local function bind(source: any)
    unbind()
    local clone = state.clone
    if not clone then return end
    local sourceHumanoid = getHumanoid(source)
    local sourceRoot = source:FindFirstChild("HumanoidRootPart")
    local cloneOk, cloneHumanoid, cloneRoot = pcall(function()
        return getHumanoid(clone), clone:FindFirstChild("HumanoidRootPart")
    end)
    if not cloneOk or not cloneHumanoid or not cloneRoot then
        recoverClone(clone)
        return
    end
    if not sourceHumanoid or not sourceRoot then return end

    local sourceJoints: any = {}
    local cloneJoints: any = {}
    local cloneVisuals: any = {}

    local function addSourceJoint(object: any)
        if object:IsA("Motor6D") and object.Part0 and object.Part1
            and not (object:IsA("Tool") or object:FindFirstAncestorOfClass("Tool")) then
            sourceJoints[jointKey(object)] =
                { motor = object, part0 = object.Part0, part1 = object.Part1 }
        end
    end

    local function collectClone()
        table.clear(cloneJoints)
        table.clear(cloneVisuals)
        for _, object in ipairs(clone:GetDescendants()) do
            if object:IsA("Motor6D") then
                cloneJoints[jointKey(object)] = object
            elseif object:IsA("BasePart") or object:IsA("Decal") then
                table.insert(cloneVisuals, object)
                if object:IsA("BasePart") then
                    object.CanCollide = false
                    object.CanTouch = false
                    object.CanQuery = false
                    object.Massless = true
                end
            end
        end
    end

    local rebuildQueued = false
    local function rebuild()
        rebuildQueued = false
        if state.clone ~= clone then return end
        pcall(function()
            cloneHumanoid:BuildRigFromAttachments()
            collectClone()
            applyVisualStateToModel(clone)
            local depth = legDepth(clone)
            if depth then
                cloneHumanoid.HipHeight = math.max(depth - cloneRoot.Size.Y / 2, 0)
            end
            Extra.UpdatePreview()
        end)
    end
    local function queueRebuild()
        if not rebuildQueued then
            rebuildQueued = true
            task.defer(rebuild)
        end
    end

    local watched: any = {}
    local function syncScale(name: string)
        pcall(function()
            local from = sourceHumanoid:FindFirstChild(name)
            local value = if from and from:IsA("NumberValue") then from.Value else 1.0
            local to = cloneHumanoid:FindFirstChild(name)
            if not to then
                to = Instance.new("NumberValue")
                to.Name = name
                to.Parent = cloneHumanoid
            end
            if to.Value ~= value then
                to.Value = value
                queueRebuild()
            end
            if from and from:IsA("NumberValue") and not watched[from] then
                watched[from] = true
                table.insert(bindings, from.Changed:Connect(function() syncScale(name) end))
            end
        end)
    end
    for _, scale in ipairs(SCALES) do
        syncScale(scale.value)
    end
    table.insert(bindings, sourceHumanoid.ChildAdded:Connect(function(child)
        for _, scale in ipairs(SCALES) do
            if child.Name == scale.value then syncScale(scale.value) end
        end
    end))

    pcall(function()
        for _, object in ipairs(source:GetDescendants()) do
            track(object)
            if not (object:IsA("Tool") or object:FindFirstAncestorOfClass("Tool")) then
                addSourceJoint(object)
            end
        end
    end)
    table.insert(bindings, source.DescendantAdded:Connect(function(object)
        track(object)
        if not (object:IsA("Tool") or object:FindFirstAncestorOfClass("Tool")) then
            addSourceJoint(object)
        end
    end))

    if workspace.CurrentCamera and not setCloneParent(clone, workspace.CurrentCamera) then
        recoverClone(clone)
        return
    end
    pcall(function() cloneRoot.Anchored = true end)
    pcall(collectClone)
    applyVisualStateToModel(clone)
    queueRebuild()

    local offset = 0
    local function follow()
        if not sourceRoot.Parent or not cloneRoot.Parent then return end
        pcall(function()
            local cloneDepth, sourceDepth = legDepth(clone), legDepth(source)
            if cloneDepth and sourceDepth then offset = cloneDepth - sourceDepth end
            cloneRoot.CFrame = sourceRoot.CFrame + Vector3.new(0, offset, 0)
        end)
    end

    table.insert(bindings, RunService.PreSimulation:Connect(function()
        pcall(function()
            if not source.Parent or not sourceRoot.Parent or not cloneRoot.Parent then return end
            for key, cloneMotor in pairs(cloneJoints) do
                local joint = sourceJoints[key]
                if joint then
                    local motor = joint.motor
                    if motor.Parent and motor.Enabled then
                        cloneMotor.Transform = motor.Transform
                    elseif joint.part0.Parent and joint.part1.Parent then
                        local relative = joint.part0.CFrame:ToObjectSpace(joint.part1.CFrame)
                        cloneMotor.Transform = motor.C0:Inverse() * relative * motor.C1
                    end
                end
            end
            for _, object in ipairs(cloneVisuals) do
                if object:IsA("BasePart") then object.CanCollide = false end
            end
            if state.emote and sourceHumanoid.MoveDirection.Magnitude > 0.1 then
                stopEmoteTrack()
            end
        end)
    end))

    RunService:BindToRenderStep(RENDER_STEP, Enum.RenderPriority.Camera.Value + 1, function()
        pcall(function()
            enforceHidden(source)
            local camera = workspace.CurrentCamera
            if camera and clone.Parent ~= camera then
                if not setCloneParent(clone, camera) then
                    recoverClone(clone)
                    return
                end
            end
            if not camera then return end
            follow()
            local head = source:FindFirstChild("Head")
            local firstPerson = head and (camera.CFrame.Position - head.Position).Magnitude < 1
            for _, object in ipairs(clone:GetDescendants()) do
                if object:IsA("BasePart") or object:IsA("Decal") then
                    if isToolObject(object) then
                        object.LocalTransparencyModifier = 0
                    else
                        local isHidden = applyVisualObjectState(object)
                        if not isHidden then
                            object.LocalTransparencyModifier = if firstPerson then 1 else 0
                        end
                    end
                end
            end
        end)
    end)
    follow()
end

---------------------------------------------------------------------------
-- Сборка клона
---------------------------------------------------------------------------

local function removeShell()
    unbind()
    stopEmoteTrack()
    showSource()
    local clone = state.clone
    state.clone = nil
    if clone then pcall(function() clone:Destroy() end) end
    state.animationSet = nil
end

local function createClone(description: any, korblox: boolean): (any, string?)
    local desc = description:Clone()
    local humanoid = getHumanoid(LocalPlayer.Character)
    for _, scale in ipairs(SCALES) do
        local value = humanoid and humanoid:FindFirstChild(scale.value)
        ;(desc :: any)[scale.property] = if value then value.Value else 1.0
    end
    if korblox then desc.RightLeg = KORBLOX_RIGHT_LEG end

    local ok, clone = callPlayers("CreateHumanoidModelFromDescriptionAsync",
        "CreateHumanoidModelFromDescription", desc, Enum.HumanoidRigType.R15)
    if not ok then return nil, tostring(clone) end
    local cloneHumanoid = getHumanoid(clone)
    local cloneRoot = clone:FindFirstChild("HumanoidRootPart")
    if not cloneHumanoid or not cloneRoot then
        pcall(function() clone:Destroy() end)
        return nil, "клон собран не полностью"
    end
    for _, object in ipairs(clone:GetDescendants()) do
        if object:IsA("LuaSourceContainer") then object:Destroy() end
    end
    clone.Name = "VavilonShell"
    clone.Archivable = true
    cloneHumanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
    cloneHumanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
    cloneHumanoid.RequiresNeck = false
    cloneHumanoid.BreakJointsOnDeath = false
    cloneHumanoid.EvaluateStateMachine = false
    cloneRoot.Anchored = true
    if korblox then
        -- голень и стопу не трогаем: у этого ассета их прозрачность задана самим пакетом
        local leg = clone:FindFirstChild("RightUpperLeg")
        if leg then leg.Transparency = 0 end
    end
    return clone
end

-- Единственная точка пересборки: приводит персонажа к state.target + state.korblox
function refresh(callback: any)
    state.generation += 1
    local generation = state.generation
    local target, korblox = state.target, state.korblox

    task.spawn(function()
        local function done(ok: boolean, err: string?, userId: number?)
            if not ok and generation == state.generation then
                state.target, state.korblox = state.appliedTarget, state.appliedKorblox
                warn("[Vavilon /char]", err)
            end
            if callback then task.spawn(callback, ok, err, userId) end
        end
        local function stale(): boolean
            return generation ~= state.generation
        end

        if not target and not korblox then
            removeShell()
            state.appliedTarget, state.appliedKorblox = nil, false
            writeAnimations(LocalPlayer.Character, nil)
            syncEmotes(descriptionCache[LocalPlayer.UserId] or fetchDescription(LocalPlayer.UserId))
            Extra.UpdatePreview()
            return done(true)
        end

        local source: any = LocalPlayer.Character
        local humanoid = getHumanoid(source)
        if not humanoid or humanoid.RigType ~= Enum.HumanoidRigType.R15 then
            return done(false, "нужен R15-персонаж")
        end

        local userId: number? = LocalPlayer.UserId
        if target then
            local resolved, err = Extra.ResolveUserId(target)
            if not resolved then return done(false, err) end
            userId = resolved
        end
        local description = fetchDescription(userId :: number)
        if stale() then return done(false, "запрос устарел") end
        if not description then return done(false, "не удалось загрузить аватар") end

        local animationSet = if target then loadAnimationSet(description) else nil
        local clone, err = createClone(description, korblox)
        if stale() then
            if clone then pcall(function() clone:Destroy() end) end
            return done(false, "запрос устарел")
        end
        if not clone then return done(false, err) end

        unbind()
        local previousClone = state.clone
        state.clone = clone
        if previousClone and previousClone ~= clone then
            pcall(function() previousClone:Destroy() end)
        end
        state.animationSet = animationSet
        state.appliedTarget, state.appliedKorblox = target, korblox

        -- если во время загрузки был респавн, привяжется уже новый персонаж
        local current: any = LocalPlayer.Character
        if current and current:FindFirstChild("HumanoidRootPart") then
            pcall(bind, current)
            pcall(writeAnimations, current, animationSet)
        end
        pcall(syncEmotes, description)
        pcall(Extra.UpdatePreview)
        done(true, nil, userId)
    end)
end

---------------------------------------------------------------------------
-- Публичный API
---------------------------------------------------------------------------

function Extra.ApplyAppearance(_character: any, nameOrId: any, callback: any): boolean
    state.target = nameOrId
    refresh(callback)
    return true -- только "запрос принят"; итог в callback
end

function Extra.SetKorblox(_character: any, enabled: boolean, callback: any): boolean
    state.korblox = enabled == true
    refresh(callback)
    return true
end

function Extra.SetVisualState(_character: any, options: any): boolean
    if type(options) ~= "table" then return false end
    if options.Headless ~= nil then state.headless = options.Headless == true end
    if options.NoAccessories ~= nil then state.noAccessories = options.NoAccessories == true end
    applyVisualStateToModel(state.clone)
    local character = _character or LocalPlayer.Character
    if not state.clone and character then
        applyVisualStateToModel(character)
    end
    Extra.UpdatePreview()
    return true
end

function Extra.ResetAppearance(_character: any, callback: any): boolean
    state.target = nil
    refresh(callback)
    return true
end

local function copyEmotesToCharacter(character: any): (boolean, string?)
    if not state.emoteData then return false, "no copied emotes" end
    local humanoid = getHumanoid(character)
    if not humanoid then return false, "no Humanoid" end
    local description = humanoid:FindFirstChildOfClass("HumanoidDescription")
    if not description then
        description = Instance.new("HumanoidDescription")
        description.Parent = humanoid
    end
    local data = state.emoteData
    local ok, err = pcall(function()
        description:SetEmotes(data.emotes)
        description:SetEquippedEmotes(data.equipped)
    end)
    if not ok then return false, tostring(err) end
    return true
end

function Extra.CopyEmotes(_character: any): (boolean, string?)
    return copyEmotesToCharacter(_character or LocalPlayer.Character)
end

function Extra.BindPreview(viewport: any): boolean
    state.previewViewport = viewport
    return Extra.UpdatePreview()
end

function Extra.UpdatePreview(character: any, viewport: any): boolean
    if viewport then state.previewViewport = viewport end
    if character == nil or character == state.clone or character == state.source then
        character = visibleModel()
    end
    return renderPreview(viewport or state.previewViewport, character)
end

---------------------------------------------------------------------------
-- Респавн и выгрузка
---------------------------------------------------------------------------

local function previewLater(character: any, delay: number)
    task.delay(delay, function()
        if LocalPlayer.Character == character and character.Parent then
            pcall(Extra.UpdatePreview, nil, state.previewViewport)
        end
    end)
end

local function appearanceLoaded(): boolean
    local ok, result = pcall(function() return LocalPlayer:HasAppearanceLoaded() end)
    return not ok or result == true
end

local function onCharacterRemoving()
    unbind()
    stopEmoteTrack()
    showSource()
    local clone = state.clone
    state.clone = nil
    if clone then pcall(function() clone:Destroy() end) end
end

local function onCharacterAdded(character: any)
    state.source = character
    previewLater(character, 0.25)
    if not state.target and not state.korblox then return end

    local humanoid = character:WaitForChild("Humanoid", 10)
    local root = character:WaitForChild("HumanoidRootPart", 10)
    local animate = character:WaitForChild("Animate", 10)
    if not humanoid or not root then return end
    if not animate then warn("[Vavilon /char] нет Animate, клон соберётся без замены анимаций") end

    local deadline = os.clock() + 5
    while not appearanceLoaded() and os.clock() < deadline do
        task.wait(0.1)
    end
    task.wait(0.25)
    if LocalPlayer.Character ~= character or (not state.target and not state.korblox) then return end
    refresh()
end

local function onAppearanceLoaded(character: any)
    task.delay(0.15, function()
        previewLater(character, 0.1)
        local humanoid = getHumanoid(character)
        if LocalPlayer.Character ~= character or not humanoid or humanoid.Health <= 0 then return end
        if not state.target and not state.korblox then return end
        local camera = workspace.CurrentCamera
        if not state.clone or not camera or state.clone.Parent ~= camera then
            refresh()
        end
    end)
end

function Extra.Unload()
    state.generation += 1
    state.target, state.korblox = nil, false
    state.headless, state.noAccessories = false, false
    state.previewViewport = nil
    for _, connection in ipairs(lifeConnections) do
        connection:Disconnect()
    end
    table.clear(lifeConnections)
    local hadShell = state.clone ~= nil
    removeShell()
    if hadShell then
        writeAnimations(LocalPlayer.Character, nil)
        syncEmotes(descriptionCache[LocalPlayer.UserId])
    end
end

table.insert(lifeConnections, LocalPlayer.CharacterRemoving:Connect(onCharacterRemoving))
table.insert(lifeConnections, LocalPlayer.CharacterAdded:Connect(onCharacterAdded))
table.insert(lifeConnections, LocalPlayer.CharacterAppearanceLoaded:Connect(onAppearanceLoaded))
env.__VavilonExtra = Extra

return Extra
