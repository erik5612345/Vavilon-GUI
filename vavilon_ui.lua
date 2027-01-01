local Extra = (function()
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

local function renderPreview(viewport: any, character: any, visualState: any): boolean
    if not viewport or not character then return false end
    visualState = visualState or {
        Headless = state.headless == true,
        NoAccessories = state.noAccessories == true,
    }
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
        local archivable = {}
        local function makeArchivable(object)
            local ok, value = pcall(function() return object.Archivable end)
            if not ok then return end
            archivable[object] = value
            pcall(function() object.Archivable = true end)
        end
        makeArchivable(character)
        for _, object in ipairs(character:GetDescendants()) do makeArchivable(object) end
        local cloneOk, cloned = pcall(function() return character:Clone() end)
        for object, value in pairs(archivable) do
            local target, originalValue = object, value
            pcall(function() target.Archivable = originalValue end)
        end
        if not cloneOk then error(cloned, 0) end
        copy = cloned
        local remove = {}
        for _, object in ipairs(copy:GetDescendants()) do
            if object:IsA("Tool") then
                if not object:FindFirstAncestorOfClass("Tool") then
                    table.insert(remove, object)
                end
            elseif object:IsA("LuaSourceContainer") then
                table.insert(remove, object)
            elseif object:IsA("BasePart") or object:IsA("Decal") then
                local head, accessory = visualObjectKinds(object)
                local hide = (head and visualState.Headless == true)
                    or (accessory and visualState.NoAccessories == true)
                local originalTransparency = object.Transparency
                local originalModifier = object.LocalTransparencyModifier or 0
                if object:IsA("BasePart") then
                    object.Anchored = true
                    object.CanCollide = false
                    object.CanQuery = false
                    object.CanTouch = false
                    object.Massless = true
                end
                if hide then
                    object.Transparency = 1
                    object.LocalTransparencyModifier = 1
                elseif originalModifier == 1 then
                    object.Transparency = 0
                    object.LocalTransparencyModifier = 0
                else
                    object.Transparency = originalTransparency
                    object.LocalTransparencyModifier = originalModifier
                end
            end
        end
        for _, object in ipairs(remove) do
            pcall(function() object:Destroy() end)
        end
        local root = copy:FindFirstChild("HumanoidRootPart", true)
        local humanoid = getHumanoid(copy)
        if not root then error("нет HumanoidRootPart", 0) end
        if copy:IsA("Model") then
            pcall(function() copy.PrimaryPart = root end)
        end
        if humanoid then
            humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
        end

        for _, child in ipairs(viewport:GetChildren()) do
            if child:IsA("WorldModel") or child:IsA("Camera") then
                child:Destroy()
            end
        end
        local world = Instance.new("WorldModel")
        world.Name = "VavilonAvatarPreview"
        world.Parent = viewport
        pcall(function() viewport.WorldModel = world end)
        copy.Parent = world
        pcall(function() copy:PivotTo(CFrame.new()) end)

        local boxCFrame, boxSize = copy:GetBoundingBox()
        if boxSize.X <= 0 or boxSize.Y <= 0 or boxSize.Z <= 0 then
            boxCFrame = CFrame.new(0, 2, 0)
            boxSize = Vector3.new(2, 4, 1)
        end
        local camera = Instance.new("Camera")
        camera.FieldOfView = 30
        local distance = math.max((math.max(boxSize.Y, boxSize.X) * 0.6) / math.tan(math.rad(15)) + boxSize.Z, 3)
        local center = boxCFrame.Position
        local look = root.CFrame.LookVector
        if look.Magnitude < 0.1 then look = Vector3.new(0, 0, -1) end
        camera.CFrame = CFrame.lookAt(center + look * distance, center)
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

function Extra.UpdatePreview(character: any, viewport: any, visualState: any): boolean
    if viewport then state.previewViewport = viewport end
    if character == nil then character = visibleModel() end
    return renderPreview(viewport or state.previewViewport, character, visualState)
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
end)()

Extra.BuildHitboxExpander = (function()
local Extra = {}
local C = {
	bg = Color3.fromRGB(5, 5, 7), panel = Color3.fromRGB(11, 12, 16), border = Color3.fromRGB(31, 33, 43),
	ice = Color3.fromRGB(158, 176, 204), cyan = Color3.fromRGB(92, 225, 230),
	stone = Color3.fromRGB(17, 18, 24), stone2 = Color3.fromRGB(22, 24, 31), wood = Color3.fromRGB(38, 29, 28),
}
---------------------------------------------------------------- UI helpers
local function new(className, props, parent)
	local obj = Instance.new(className)
	for k, v in pairs(props) do obj[k] = v end
	obj.Parent = parent
	return obj
end

local function label(parent, text, pos, size, color)
	return new("TextLabel", {
		BackgroundTransparency = 1, Font = Enum.Font.Code, Text = text, TextScaled = true,
		TextColor3 = color, Position = pos, Size = size, ZIndex = 20,
	}, parent)
end

---------------------------------------------------------------- Hitbox banner
local W, H = 192, 96

local function place(frame, x, y, w, h)
	frame.Position = UDim2.fromScale(x / W, y / H)
	frame.Size = UDim2.fromScale(w / W, h / H)
end

local function px(parent, x, y, w, h, color, z, transparency)
	local f = new("Frame", {
		BackgroundColor3 = color, BorderSizePixel = 0, ZIndex = z or 2,
		BackgroundTransparency = transparency or 0,
	}, parent)
	place(f, x, y, w, h)
	return f
end

local function drawLab(canvas)
	for row = 0, 9 do
		local offset = (row % 2) * 8
		for col = -1, 11 do
			local x = col * 18 + offset
			local x1, x2 = math.max(x, 0), math.min(x + 17, W)
			if x2 > x1 then px(canvas, x1, row * 8, x2 - x1, 7, (row + col) % 3 == 0 and C.stone2 or C.stone, 2) end
		end
	end
	px(canvas, 0, 82, W, 14, C.panel, 3)
	px(canvas, 0, 82, W, 1, C.border, 4)

	-- витраж
	local glass = { C.cyan, C.ice, Color3.fromRGB(70, 74, 130), Color3.fromRGB(40, 100, 125) }
	px(canvas, 81, 12, 30, 40, C.border, 3)
	px(canvas, 85, 9, 22, 3, C.border, 3)
	for i = 0, 2 do
		for j = 0, 4 do
			px(canvas, 83 + i * 9, 14 + j * 7, 8, 6, glass[(i + j * 3) % 4 + 1], 4, 0.55)
		end
	end

	for _, cx in ipairs({ 17, 40, 151, 174 }) do
		local length = (cx == 17 or cx == 174) and 11 or 7
		for i = 0, length do
			if i % 2 == 0 then px(canvas, cx, i * 4, 3, 4, C.border, 4) else px(canvas, cx + 1, i * 4, 1, 4, C.ice, 4, 0.4) end
		end
	end

	local runes = { { 1, 0, 1, 2, 1, 0, 0, 1 }, { 0, 0, 1, 1, 2, 2, 1, 3 }, { 1, 0, 0, 1, 2, 1, 1, 2 } }
	for i, x in ipairs({ 7, 27, 54, 134, 162, 182 }) do
		local rune = runes[(i - 1) % 3 + 1]
		for k = 1, #rune, 2 do
			px(canvas, x + rune[k], 55 + (i % 2) * 8 + rune[k + 1], 1, 1, C.cyan, 4, 0.2)
		end
	end

	-- полки с колбами
	for _, sx in ipairs({ 4, 156 }) do
		px(canvas, sx, 43, 32, 2, C.wood, 5)
		for i = 0, 3 do
			local color = i % 2 == 0 and C.cyan or C.ice
			px(canvas, sx + 3 + i * 7, 37, 4, 6, color, 5, 0.45)
			px(canvas, sx + 4 + i * 7, 34, 2, 3, C.ice, 5, 0.3)
		end
	end
end

local function drawCharacter(canvas)
	local skin, shirt, pants = C.ice, Color3.fromRGB(48, 54, 74), Color3.fromRGB(28, 31, 44)
	px(canvas, 91, 42, 10, 9, skin, 8)
	px(canvas, 90, 41, 12, 3, C.border, 9)
	px(canvas, 93, 46, 2, 2, C.bg, 9)
	px(canvas, 98, 46, 2, 2, C.bg, 9)
	px(canvas, 89, 52, 14, 13, shirt, 8)
	px(canvas, 95, 53, 2, 8, C.cyan, 9)
	for _, x in ipairs({ 84, 104 }) do
		px(canvas, x, 52, 4, 5, shirt, 8)
		px(canvas, x, 58, 4, 5, skin, 8)
		px(canvas, x, 64, 4, 3, skin, 8)
	end
	for _, x in ipairs({ 89, 97 }) do
		px(canvas, x, 66, 6, 7, pants, 8)
		px(canvas, x, 74, 6, 6, pants, 8)
		px(canvas, x - 1, 81, 7, 2, C.ice, 8)
	end
end

function Extra.BuildHitboxExpander(bannerFrame, state, callbacks)
	state, callbacks = state or {}, callbacks or {}
	local root = new("Frame", {
		Name = "HitboxBanner", Size = UDim2.fromScale(1, 1), BackgroundColor3 = C.bg,
		BorderSizePixel = 0, ClipsDescendants = true,
	}, bannerFrame)
	new("UIStroke", { Color = C.border, Thickness = 1 }, root)

	local canvas = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1,
	}, root)
	new("UIAspectRatioConstraint", { AspectRatio = W / H }, canvas)

	drawLab(canvas)
	drawCharacter(canvas)

	px(canvas, 56, 1, 80, 10, C.panel, 18)
	px(canvas, 56, 11, 80, 1, C.cyan, 19)
	label(canvas, "HITBOX // SIZE LAB", UDim2.fromScale(58 / W, 2 / H), UDim2.fromScale(76 / W, 8 / H), C.cyan)
	px(canvas, 40, 86, 112, 9, C.bg, 18)
	local footer = label(canvas, "", UDim2.fromScale(42 / W, 87 / H), UDim2.fromScale(108 / W, 7 / H), C.ice)

	local pool, used = {}, 0
	local function dot(x, y, w, h, color, z, transparency)
		used += 1
		local f = pool[used]
		if not f then
			f = new("Frame", { BorderSizePixel = 0 }, canvas)
			pool[used] = f
		end
		f.BackgroundColor3, f.ZIndex, f.BackgroundTransparency, f.Visible = color, z, transparency, true
		place(f, x, y, w, h)
	end

	-- пиксельная линия; горизонтальные и вертикальные рисуются одним кадром
	local function line(x0, y0, x1, y1, color, z, transparency)
		if x0 == x1 or y0 == y1 then
			dot(math.min(x0, x1), math.min(y0, y1), math.abs(x1 - x0) + 1, math.abs(y1 - y0) + 1, color, z, transparency)
			return
		end
		local steps = math.max(math.abs(x1 - x0), math.abs(y1 - y0))
		for i = 0, steps do
			dot(math.round(x0 + (x1 - x0) * i / steps), math.round(y0 + (y1 - y0) * i / steps), 1, 1, color, z, transparency)
		end
	end

	local function axis(value, fallback)
		return math.clamp(math.floor(tonumber(value) or fallback or 1), 1, 20)
	end

	local controller = {}
	local destroyed = false
	local x, y, z = 1, 1, 1

	function controller.Update(a, b)
		if destroyed then return end
		local s = (a == controller and b) or (a ~= controller and a) or state
		x, y, z = axis(s.sizeX, x), axis(s.sizeY, y), axis(s.sizeZ, z)

		local w = 28 + (x - 1) * 2
		local h = math.round(40 + (y - 1) * 0.9)
		local dx = 6 + (z - 1)
		local dy = math.round(3 + (z - 1) * 0.5)
		local l = math.round(96 - (w + dx) / 2)
		local r, bottom = l + w, 84
		local t = bottom - h

		used = 0
		local back, front = C.ice, C.cyan
		line(l + dx, t - dy, r + dx, t - dy, back, 6, 0.45)
		line(l + dx, bottom - dy, r + dx, bottom - dy, back, 6, 0.45)
		line(l + dx, t - dy, l + dx, bottom - dy, back, 6, 0.45)
		line(r + dx, t - dy, r + dx, bottom - dy, back, 6, 0.45)
		for _, corner in ipairs({ { l, t }, { r, t }, { l, bottom }, { r, bottom } }) do
			line(corner[1], corner[2], corner[1] + dx, corner[2] - dy, back, 7, 0.2)
		end
		line(l, t, r, t, front, 12, 0)
		line(l, bottom, r, bottom, front, 12, 0)
		line(l, t, l, bottom, front, 12, 0)
		line(r, t, r, bottom, front, 12, 0)
		for i = used + 1, #pool do pool[i].Visible = false end

		footer.Text = string.format("SIZE X %d // Y %d // Z %d", x, y, z)
		if callbacks.OnUpdate then task.spawn(callbacks.OnUpdate, x, y, z) end
	end

	function controller.Destroy()
		if destroyed then return end
		destroyed = true
		root:Destroy()
	end

	controller.Update()
	return controller
end

return Extra.BuildHitboxExpander
end)()

local Icons = (function()
-- vavilon_icons.lua : 12x12 gothic-terminal pixel icons for Vavilon-GUI
-- "#" = solid pixel, "+" = dim pixel, "." = empty
local CollectionService = game:GetService("CollectionService")

local Icons = {}
local TAG = "VavilonIcon"
local DEFAULT = Color3.fromRGB(158, 176, 204)
local DIM = 0.55

local DATA = {
	["Overview"] = { -- shield with eye
		"##.######.##", "############", "#..........#", "#...####...#",
		"#.##++++##.#", "##++####++##", "#.##++++##.#", "#...####...#",
		".#........#.", "..#......#..", "...##..##...", ".....##.....",
	},
	["Camera"] = { -- lens
		"....####....", "..##....##..", ".#..++++..#.", ".#.+....+.#.",
		"#.+..##..+.#", "#.+.#+##.+.#", "#.+.####.+.#", "#.+..##..+.#",
		".#.+....+.#.", ".#..++++..#.", "..##....##..", "....####....",
	},
	["World"] = { -- crescent and star
		"....####....", "..####......", ".###....#...", ".##.....#...",
		"###...#####.", "###.....#...", "###....#.#..", "###.........",
		".###.......#", ".####....##.", "..########..", "....####....",
	},
	["Interface"] = { -- terminal window
		"############", "#.#.#......#", "############", "#..........#",
		"#.#........#", "#..#.+++++.#", "#.#........#", "#..........#",
		"#.++++++...#", "#......####.", "#..........#", "############",
	},
	["Silent Aim"] = { -- crosshair
		".....##.....", "...######...", "..#..##..#..", ".#...++...#.",
		".#........#.", "###+.##.+###", "###+.##.+###", ".#........#.",
		".#...++...#.", "..#..##..#..", "...######...", ".....##.....",
	},
	["Camlock"] = { -- lock in a target frame
		"###......###", "#..........#", "#...####...#", "...#....#...",
		"...#....#...", "..########..", "..###..###..", "..###..###..",
		"..####.###..", "#.########.#", "#..........#", "###......###",
	},
	["Bullet Spread"] = { -- fan of bullets
		".....##.....", "##...##...##", "##...##...##", ".+...##...+.",
		"..+..++..+..", "..+..++..+..", "...+....+...", "...+.++.+...",
		"....+..+....", "....####....", "...######...", "...######...",
	},
	["Hitbox Expander"] = { -- wireframe cube
		"....########", "...#+.....##", "..#.+....#.#", ".#..+...#..#",
		"########...#", "#...+..#...#", "#...+..#...#", "#...++++#+##",
		"#..+...#..#.", "#.+....#.#..", "#+.....##...", "########....",
	},
	["Resolver"] = { -- desynced skull
		"...######...", "..########..", ".##########.", "+##..##..###",
		".##..##..##+", ".##########.", "+####..####.", "..########..",
		"...#.##.#...", "...#.##.#..+", ".+..........", "....+..++...",
	},
	["Visuals"] = { -- all-seeing eye
		".....##.....", "..+..##..+..", "...+....+...", "....####....",
		"..##++++##..", ".#..####..#.", "#..##..##..#", ".#..####..#.",
		"..##++++##..", "....####....", "............", "............",
	},
	["ESP"] = { -- figure in a box
		"###......###", "#....##....#", "#...####...#", ".....##.....",
		"...######...", "..#.####.#..", "..#.####.#..", "....####....",
		"....#..#....", "#...#..#...#", "#..##..##..#", "###......###",
	},
	["Misc"] = { -- winged ghost
		"....####....", "...######...", "...#.##.#...", "#..#.##.#..#",
		"##.######.##", "############", "############", "##.######.##",
		"#..######..#", "...######...", "...#.##.#...", "............",
	},
	["Skin Changer"] = { -- revolver
		"............", "............", ".#........#.", "############",
		"##########..", ".#++#++##...", ".#########..", ".####..#....",
		"####.##.....", "####........", "####........", "###.........",
	},
	["Avatar"] = { -- bust
		"....####....", "...######...", "..########..", "..########..",
		"..########..", "...######...", "....####....", ".....##.....",
		"..###++###..", ".####++####.", "############", "############",
	},
	["Whitelist"] = { -- crown and checked list
		"#....##....#", "##..####..##", "############", "############",
		"............", "...#........", "#.#..+++++++", ".#..........",
		"............", "...#........", "#.#..+++++++", ".#..........",
	},
	["Shop"] = { -- chest with a cross
		"............", "..########..", ".#++++++++#.", "#++++++++++#",
		"############", "#....##....#", "#..######..#", "#..######..#",
		"#....##....#", "#....##....#", "#..........#", "############",
	},
	["Animations"] = { -- running figure
		".......##...", ".......##...", "....####....", "+..#.###....",
		"..#..##.##..", "+....##...#.", ".....###....", "+...##.##...",
		"...##...#...", "..##....##..", ".##......#..", "#........##.",
	},
	["Settings"] = { -- gear
		".....##.....", ".##..##..##.", ".##########.", "..###..###..",
		"..##....##..", "####....####", "####....####", "..##....##..",
		"..###..###..", ".##########.", ".##..##..##.", ".....##.....",
	},
	["Configs"] = { -- floppy disk
		"##########..", "#.#++++#.##.", "#.#++#+#..##", "#.#++#+#...#",
		"#.######...#", "#..........#", "#.########.#", "#.#......#.#",
		"#.#.++++.#.#", "#.#......#.#", "#.#.++++.#.#", "############",
	},
}

local FALLBACK = {
	"............", "...######...", "..##....##..", "..##....##..",
	"........##..", "......###...", ".....##.....", ".....##.....",
	"............", ".....##.....", ".....##.....", "............",
}

local function normalize(name)
	return (string.lower(tostring(name)):gsub("[%s_%-]", ""))
end

local LOOKUP = {}
for name, grid in pairs(DATA) do
	LOOKUP[normalize(name)] = grid
end

local function clear(container)
	for _, child in ipairs(container:GetChildren()) do
		if CollectionService:HasTag(child, TAG) then
			child:Destroy()
		end
	end
end

function Icons.Render(tabName, container, color)
	color = color or DEFAULT
	clear(container)

	local holder = Instance.new("Frame")
	holder.Name = TAG
	holder.BackgroundTransparency = 1
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.fromScale(0.5, 0.5)
	holder.Size = UDim2.fromScale(1, 1)
	holder.ZIndex = container.ZIndex + 1
	CollectionService:AddTag(holder, TAG)

	local ratio = Instance.new("UIAspectRatioConstraint")
	ratio.Parent = holder

	-- neighbouring pixels of one kind are merged into a single Frame
	for y, row in ipairs(LOOKUP[normalize(tabName)] or FALLBACK) do
		local x = 1
		while x <= 12 do
			local char = row:sub(x, x)
			local last = x
			while last < 12 and row:sub(last + 1, last + 1) == char do
				last += 1
			end
			if char ~= "." then
				local f = Instance.new("Frame")
				f.BorderSizePixel = 0
				f.BackgroundColor3 = color
				f.BackgroundTransparency = char == "+" and DIM or 0
				f.Position = UDim2.fromScale((x - 1) / 12, (y - 1) / 12)
				f.Size = UDim2.fromScale((last - x + 1) / 12, 1 / 12)
				f.ZIndex = holder.ZIndex
				f.Parent = holder
			end
			x = last + 1
		end
	end

	holder.Parent = container
	return holder
end

function Icons.SetColor(container, newColor)
	for _, child in ipairs(container:GetChildren()) do
		if CollectionService:HasTag(child, TAG) then
			for _, pixel in ipairs(child:GetChildren()) do
				if pixel:IsA("Frame") then
					pixel.BackgroundColor3 = newColor or DEFAULT
				end
			end
		end
	end
end

return Icons
end)()

local ExtraIcons = Icons

local Scenes = (function()
--[[
    VAVILON-GUI // vavilon_scenes.lua
    10 пиксель-арт баннеров. Только визуал: модуль не читает и не меняет игру.

    local ctl = Scenes.BuildSilentAim(banner, state, callbacks)
    ctl.Update({ fov = 180 })   -- поля можно передавать частично
    ctl.Destroy()

    Виртуальная сетка 192 x 96 (пропорция 2:1), растягивается под баннер.
    Hitbox и Orbit расширяют сетку под пропорции баннера (квадратные пиксели).
]]

local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local ContentProvider = game:GetService("ContentProvider")

local Scenes = {}
local TAG = "VavilonScene"
local GW, GH = 192, 96

local rgb = Color3.fromRGB
local C = {
    bg = rgb(5, 5, 7), bg2 = rgb(11, 12, 16), line = rgb(31, 33, 43), line2 = rgb(18, 19, 26),
    ice = rgb(158, 176, 204), glint = rgb(214, 228, 255), steel = rgb(90, 101, 125),
    black = rgb(0, 0, 0), brick = rgb(24, 19, 22), brick2 = rgb(31, 24, 27),
    wood = rgb(38, 29, 24), wood2 = rgb(56, 43, 34), iron = rgb(40, 43, 54),
    stone = rgb(44, 47, 58), stone2 = rgb(62, 66, 80), stone3 = rgb(27, 29, 37),
    flame = rgb(235, 170, 90), flameHot = rgb(255, 232, 180), velvet = rgb(34, 10, 18),
}

---------------------------------------------------------------- primitives
-- размеры виртуальной сетки и ZIndex каждого контейнера
local dims = setmetatable({}, { __mode = "k" })

local function frame(parent, gx, gy, gw, gh, z)
    local d = dims[parent]
    local f = Instance.new("Frame")
    f.BorderSizePixel = 0
    f.BackgroundTransparency = 1
    f.Position = UDim2.fromScale(gx / d.w, gy / d.h)
    f.Size = UDim2.fromScale(gw / d.w, gh / d.h)
    f.ZIndex = z or d.z
    f.Parent = parent
    return f
end

-- alpha = непрозрачность (1 = сплошной)
local function px(parent, gx, gy, gw, gh, color, alpha, z)
    local f = frame(parent, gx, gy, gw, gh, z)
    f.BackgroundColor3 = color
    f.BackgroundTransparency = 1 - (alpha or 1)
    return f
end

local function group(parent, gx, gy, gw, gh, z)
    local f = frame(parent, gx, gy, gw, gh, z)
    dims[f] = { w = gw, h = gh, z = z or dims[parent].z }
    return f
end

local function move(obj, gx, gy)
    local d = dims[obj.Parent]
    obj.Position = UDim2.fromScale(gx / d.w, gy / d.h)
end

local function resize(obj, gw, gh)
    local d = dims[obj.Parent]
    obj.Size = UDim2.fromScale(gw / d.w, gh / d.h)
end

local function stroke(obj, color, thickness, enabled)
    local s = Instance.new("UIStroke")
    s.Color = color
    s.Thickness = thickness or 1
    s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    s.Enabled = enabled ~= false
    s.Parent = obj
    return s
end

local function label(parent, gx, gy, gw, gh, text, color, z)
    local d = dims[parent]
    local t = Instance.new("TextLabel")
    t.BackgroundTransparency = 1
    t.BorderSizePixel = 0
    t.Position = UDim2.fromScale(gx / d.w, gy / d.h)
    t.Size = UDim2.fromScale(gw / d.w, gh / d.h)
    t.Font = Enum.Font.Code
    t.Text = text
    t.TextColor3 = color or C.ice
    t.TextScaled = true
    t.TextXAlignment = Enum.TextXAlignment.Left
    t.ZIndex = z or 25
    t.Parent = parent
    local limit = Instance.new("UITextSizeConstraint")
    limit.MaxTextSize = 14
    limit.MinTextSize = 6
    limit.Parent = t
    return t
end

local function button(parent, gx, gy, gw, gh, z)
    local d = dims[parent]
    local b = Instance.new("TextButton")
    b.BackgroundTransparency = 1
    b.BorderSizePixel = 0
    b.Text = ""
    b.AutoButtonColor = false
    b.Position = UDim2.fromScale(gx / d.w, gy / d.h)
    b.Size = UDim2.fromScale(gw / d.w, gh / d.h)
    b.ZIndex = z or 20
    b.Parent = parent
    return b
end

local function lerp(a, b, t) return a + (b - a) * t end
local function damp(rate, dt) return 1 - math.exp(-rate * dt) end
local function num(v, default) return tonumber(v) or default end
local function unit(v, default) -- принимает и 0..1, и 0..100
    v = num(v, default)
    if v > 1 then v = v / 100 end
    return math.clamp(v, 0, 1)
end

-- пул точек: пиксельные линии и окружности без Rotation
local function dotPool(parent, n, color, size, z)
    local dots = {}
    for i = 1, n do
        dots[i] = px(parent, 0, 0, size, size, color, 1, z)
        dots[i].Visible = false
    end
    local pool = { dots = dots }
    function pool.line(x1, y1, x2, y2, fade)
        for i, d in ipairs(dots) do
            local t = i / n
            d.Visible = true
            d.BackgroundTransparency = fade and (1 - t) * 0.9 or 0
            move(d, lerp(x1, x2, t), lerp(y1, y2, t))
        end
    end
    function pool.circle(cx, cy, r, spin)
        for i, d in ipairs(dots) do
            local a = i / n * math.pi * 2 + (spin or 0)
            d.Visible = true
            move(d, cx + math.cos(a) * r, cy + math.sin(a) * r)
        end
    end
    function pool.hide()
        for _, d in ipairs(dots) do d.Visible = false end
    end
    return pool
end

local function crosshair(parent, color, z)
    local g = group(parent, 0, 0, 13, 13, z)
    px(g, 6, 0, 1, 4, color); px(g, 6, 9, 1, 4, color)
    px(g, 0, 6, 4, 1, color); px(g, 9, 6, 4, 1, color)
    px(g, 6, 6, 1, 1, C.glint)
    for _, p in ipairs({ { 2, 2 }, { 10, 2 }, { 2, 10 }, { 10, 10 } }) do
        px(g, p[1], p[2], 1, 1, color, 0.7)
    end
    return g, function(x, y) move(g, x - 6.5, y - 6.5) end
end

---------------------------------------------------------------- lifecycle
local function isShown(obj)
    local node = obj
    while node do
        if node:IsA("GuiObject") and not node.Visible then return false end
        if node:IsA("LayerCollector") and not node.Enabled then return false end
        node = node.Parent
    end
    return true
end

local function scene(bannerFrame, state, title)
    for _, child in ipairs(bannerFrame:GetChildren()) do
        if CollectionService:HasTag(child, TAG) then child:Destroy() end
    end

    local root = Instance.new("Frame")
    root.Name = TAG
    root.Size = UDim2.fromScale(1, 1)
    root.BackgroundColor3 = C.bg
    root.BorderSizePixel = 0
    root.ClipsDescendants = true
    root.ZIndex = bannerFrame.ZIndex
    CollectionService:AddTag(root, TAG)
    dims[root] = { w = GW, h = GH, z = 1 }
    stroke(root, C.line, 1)

    local ctx = { root = root, state = state or {}, steps = {}, applies = {}, conns = {}, alive = true, t = 0 }

    local ctl = {}
    function ctl.Destroy()
        if not ctx.alive then return end
        ctx.alive = false
        for _, c in ipairs(ctx.conns) do c:Disconnect() end
        table.clear(ctx.conns)
        table.clear(ctx.steps)
        table.clear(ctx.applies)
        root:Destroy()
    end
    function ctl.Update(newState)
        if not ctx.alive then return end
        if newState and newState ~= ctx.state then
            for k, v in pairs(newState) do ctx.state[k] = v end
        end
        for _, fn in ipairs(ctx.applies) do fn(ctx.state) end
    end

    function ctx.finish()
        local t = label(root, 3, 2, 120, 7, title, C.steel, 28)
        t.TextStrokeTransparency = 0.2
        t.TextStrokeColor3 = C.bg
        root.Parent = bannerFrame

        local wasLive = root:IsDescendantOf(game)
        table.insert(ctx.conns, root.Destroying:Connect(ctl.Destroy))
        table.insert(ctx.conns, root.AncestryChanged:Connect(function()
            if root:IsDescendantOf(game) then
                wasLive = true
            elseif wasLive then
                ctl.Destroy()
            end
        end))
        table.insert(ctx.conns, RunService.RenderStepped:Connect(function(dt)
            if not isShown(root) then return end
            dt = math.min(dt, 0.05)
            ctx.t += dt
            for _, fn in ipairs(ctx.steps) do fn(dt, ctx.t, ctx.state) end
        end))
        ctl.Update()
        return ctl
    end

    ctx.ctl = ctl
    return ctx
end

---------------------------------------------------------------- shared props
local function bricks(p, x, y, w, h, base, alt, seed)
    local rng = Random.new(seed)
    px(p, x, y, w, h, base)
    local rows = math.ceil(h / 7)
    for r = 0, rows - 1 do
        local ry = y + r * 7
        px(p, x, ry, w, 1, C.bg, 0.8)
        local off = (r % 2) * 8
        for bx = off, w - 1, 16 do
            px(p, x + bx, ry, 1, math.min(7, y + h - ry), C.bg, 0.8)
            if rng:NextNumber() < 0.28 and bx + 15 <= w and ry + 7 <= y + h then
                px(p, x + bx + 1, ry + 1, 15, 6, alt, rng:NextNumber(0.4, 1))
                px(p, x + bx + 1, ry + 1, 15, 1, C.stone2, 0.15)
            end
        end
    end
end

local function crack(p, x, y, len, seed, color)
    local rng = Random.new(seed)
    for _ = 1, len do
        px(p, x, y, 1, 2, color or C.bg)
        px(p, x + 1, y + 1, 1, 1, C.stone2, 0.2)
        x += rng:NextInteger(-1, 1)
        y += 2
    end
end

-- конус света слоями
local function cone(p, cx, top, bottom, w1, w2, color, strength, z)
    local rows = 16
    local h = (bottom - top) / rows
    for i = 0, rows - 1 do
        local k = i / (rows - 1)
        local w = lerp(w1, w2, k)
        px(p, cx - w / 2, top + i * h, w, h, color, strength * (1 - k * 0.65), z)
        px(p, cx - w / 4, top + i * h, w / 2, h, color, strength * 0.5 * (1 - k), z)
    end
end

local function flame(ctx, p, x, y, z)
    local halo = px(p, x - 5, y - 6, 12, 14, C.flame, 0.07, z)
    local outer = px(p, x, y, 2, 4, C.flame, 1, z)
    local core = px(p, x, y + 2, 2, 2, C.flameHot, 1, z)
    local tip = px(p, x, y - 1, 1, 1, C.flame, 0.8, z)
    local seed = x * 0.37
    table.insert(ctx.steps, function(_, t)
        local n = math.noise(t * 7, seed)
        halo.BackgroundTransparency = 0.92 + n * 0.05
        move(outer, x, y - math.max(n, 0) * 2)
        resize(outer, 2, 4 + math.max(n, 0) * 2)
        move(tip, x + (n > 0 and 1 or 0), y - 1 - math.abs(n) * 3)
        core.BackgroundTransparency = math.abs(n) * 0.5
    end)
end

local function fog(ctx, p, y, count, alpha, z)
    local rng = Random.new(y * 31)
    for _ = 1, count do
        local w, x = rng:NextInteger(24, 60), rng:NextInteger(0, GW)
        local yy, v = y + rng:NextInteger(-4, 5), rng:NextNumber(2, 7)
        local f = group(p, x, yy, w, 5, z)
        px(f, w * 0.15, 0, w * 0.6, 2, C.ice, alpha * 0.7)
        px(f, 0, 2, w, 3, C.ice, alpha)
        table.insert(ctx.steps, function(_, t)
            move(f, (x + t * v) % (GW + w) - w, yy + math.sin(t + x) * 0.8)
        end)
    end
end

---------------------------------------------------------------- R15
local PARTS = { "Head", "Torso", "Arms", "Legs" }
local AIM = { Head = { 12, 4 }, Torso = { 12, 16 }, Arms = { 3, 18 }, Legs = { 9, 38 } }

-- фигура 24 x 52 виртуальных единиц
local function r15(parent, x, y, z, alpha, tint)
    local g = group(parent, x, y, 24, 52, z)
    local skin = tint or rgb(70, 72, 86)
    local cloth = tint or rgb(26, 28, 37)
    local cloth2 = tint or rgb(19, 20, 27)
    local rec = { g = g, strokes = {}, legs = {}, segs = {} }

    local function seg(part, sx, sy, w, h, color)
        local f = group(g, sx, sy, w, h)
        f.BackgroundColor3 = color
        f.BackgroundTransparency = 1 - alpha
        px(f, 0, 0, 1, h, C.ice, 0.35 * alpha)          -- свет слева
        px(f, w - 1, 0, 1, h, C.black, 0.45 * alpha)    -- тень справа
        px(f, 0, h - 1, w, 1, C.black, 0.5 * alpha)     -- шов R15
        rec.strokes[part] = rec.strokes[part] or {}
        table.insert(rec.strokes[part], stroke(f, C.ice, 1.5, false))
        table.insert(rec.segs, f)
        return f
    end

    local head = seg("Head", 8, 0, 8, 8, skin)
    px(head, 0, 0, 8, 2, cloth2, alpha)
    px(head, 1.5, 3.5, 1.5, 1, C.glint, alpha)
    px(head, 5, 3.5, 1.5, 1, C.glint, alpha)
    local ut = seg("Torso", 6, 9, 12, 10, cloth)
    px(ut, 5.5, 1, 1, 9, C.steel, alpha)
    px(ut, 3, 0, 6, 2, cloth2, alpha)
    local lt = seg("Torso", 6, 19, 12, 5, cloth2)
    px(lt, 0, 1, 12, 1, C.steel, 0.7 * alpha)
    for _, ax in ipairs({ 0, 19 }) do
        seg("Arms", ax, 9, 5, 10, cloth)
        local fa = seg("Arms", ax, 19, 5, 11, cloth2)
        px(fa, 0, 7, 5, 4, skin, alpha)
    end
    for i, lx in ipairs({ 6, 13 }) do
        local up = seg("Legs", lx, 25, 5, 13, cloth2)
        local low = seg("Legs", lx, 39, 5, 13, cloth)
        px(low, 0, 10, 5, 3, C.black, alpha)
        rec.legs[i] = { up = up, low = low, x = lx }
    end

    function rec.highlight(part, color)
        for name, list in pairs(rec.strokes) do
            for _, s in ipairs(list) do
                s.Enabled = name == part
                s.Color = color or C.ice
            end
        end
    end
    function rec.walk(phase, amp)
        for i, l in ipairs(rec.legs) do
            local lift = math.max(0, math.sin(phase + i * math.pi)) * amp
            move(l.up, l.x, 25 - lift * 0.4)
            move(l.low, l.x, 39 - lift)
        end
    end
    return rec
end

local function partButtons(ctx, fig, callbacks)
    local zones = {
        Head = { { 7, 0, 10, 9 } }, Torso = { { 6, 9, 12, 16 } },
        Arms = { { 0, 9, 6, 22 }, { 18, 9, 6, 22 } }, Legs = { { 6, 25, 12, 27 } },
    }
    for _, name in ipairs(PARTS) do
        for _, r in ipairs(zones[name]) do
            local b = button(fig.g, r[1], r[2], r[3], r[4], 20)
            b.Name = name
            table.insert(ctx.conns, b.Activated:Connect(function()
                ctx.state.targetPart = name
                fig.highlight(name)
                if callbacks.onSelectPart then callbacks.onSelectPart(name) end
            end))
        end
    end
end

---------------------------------------------------------------- 1. SILENT AIM
function Scenes.BuildSilentAim(bannerFrame, state, callbacks)
    callbacks = callbacks or {}
    local ctx = scene(bannerFrame, state, "SILENT AIM // TARGET FIELD")
    local r = ctx.root

    bricks(r, 0, 0, GW, 78, C.brick, C.brick2, 11)
    crack(r, 30, 14, 11, 3); crack(r, 158, 30, 14, 8); crack(r, 66, 46, 8, 5)
    for _, x in ipairs({ 18, 168 }) do -- двутавры
        px(r, x, 0, 10, 80, C.iron, 1, 2)
        px(r, x + 3, 0, 4, 80, C.bg2, 1, 2)
        px(r, x, 0, 1, 80, C.steel, 0.6, 2)
        for y = 6, 74, 12 do
            px(r, x + 1, y, 1, 1, C.ice, 0.6, 2); px(r, x + 8, y, 1, 1, C.ice, 0.6, 2)
        end
    end
    px(r, 0, 9, GW, 5, C.iron, 1, 3); px(r, 0, 9, GW, 1, C.steel, 0.7, 3)
    px(r, 0, 78, GW, 18, C.bg2, 1, 3)
    for y = 80, 95, 5 do px(r, 0, y, GW, 1, C.line, 0.8, 3) end

    local function crate(x, y, s)
        px(r, x - 1, y + s, s + 4, 2, C.black, 0.7, 4)
        px(r, x, y, s, s, C.wood, 1, 4)
        px(r, x, y, s, 2, C.wood2, 1, 4); px(r, x, y + s - 2, s, 2, C.wood2, 1, 4)
        px(r, x, y, 2, s, C.wood2, 1, 4); px(r, x + s - 2, y, 2, s, C.wood2, 1, 4)
        for i = 2, s - 4, 2 do px(r, x + i, y + i, 2, 2, C.wood2, 1, 4) end
    end
    crate(30, 62, 18); crate(34, 46, 14); crate(143, 64, 17); crate(158, 68, 13)

    px(r, 91, 9, 10, 5, C.iron, 1, 5); px(r, 93, 14, 6, 2, C.flameHot, 0.8, 5)
    cone(r, 96, 16, 86, 10, 74, C.glint, 0.045, 5)
    px(r, 76, 83, 40, 3, C.black, 0.6, 6)

    local fig = r15(r, 84, 32, 8, 1)
    partButtons(ctx, fig, callbacks)

    local fovRing = dotPool(r, 36, C.steel, 1, 12)
    local tracer = dotPool(r, 22, C.glint, 1, 14)
    local _, aimAt = crosshair(r, C.ice, 15)
    local flash = px(r, 171, 71, 6, 4, C.flameHot, 1, 16)
    px(r, 175, 73, 17, 5, C.iron, 1, 15); px(r, 182, 77, 6, 10, C.bg2, 1, 15)
    local spark = px(r, 0, 0, 3, 3, C.glint, 1, 17)

    px(r, 3, 85, 88, 9, C.bg, 0.94, 24)
    px(r, 3, 85, 1, 9, C.ice, 1, 24)
    local badge = label(r, 6, 86, 83, 7, "", C.ice, 26)

    local rng = Random.new()
    local ax, ay, clock, hx, hy = 96, 36, 0, 96, 36
    table.insert(ctx.applies, function(S)
        local part = AIM[S.targetPart] and S.targetPart or "Head"
        fig.highlight(part)
        badge.Text = string.format("FOV %d // HIT %d%% // %s",
            num(S.fov, 120), num(S.hitChance, 100), part)
    end)
    table.insert(ctx.steps, function(dt, t, S)
        local part = AIM[S.targetPart] and S.targetPart or "Head"
        fig.highlight(part)
        badge.Text = string.format("FOV %d // HIT %d%% // %s",
            num(S.fov, 120), num(S.hitChance, 100), part)
        ax = lerp(ax, 84 + AIM[part][1], damp(9, dt))
        ay = lerp(ay, 32 + AIM[part][2], damp(9, dt))
        aimAt(ax, ay)
        fovRing.circle(ax, ay, math.clamp(num(S.fov, 120) / 500 * 34, 7, 34), t * 0.25)

        clock += dt
        if clock > 1.1 then
            clock = 0
            local hit = rng:NextNumber(0, 100) <= num(S.hitChance, 100)
            hx = ax + (hit and 0 or rng:NextInteger(14, 24) * (rng:NextNumber() < 0.5 and -1 or 1))
            hy = ay + (hit and 0 or rng:NextInteger(-8, 8))
        end
        local live = clock < 0.22
        flash.Visible = clock < 0.08
        spark.Visible = clock > 0.08 and clock < 0.3
        move(spark, hx - 1, hy - 1)
        if live then tracer.line(174, 73, hx, hy, true) else tracer.hide() end
    end)
    return ctx.finish()
end

---------------------------------------------------------------- 2. CAMLOCK
function Scenes.BuildCamlock(bannerFrame, state, callbacks)
    callbacks = callbacks or {}
    local ctx = scene(bannerFrame, state, "CAMLOCK // NIGHT TRACK")
    local r = ctx.root
    local rng = Random.new(21)

    for i = 0, 7 do px(r, 0, i * 9, GW, 9, rgb(8 + i * 2, 9 + i * 2, 15 + i * 3)) end
    for _ = 1, 26 do px(r, rng:NextInteger(0, GW), rng:NextInteger(2, 32), 1, 1, C.glint, rng:NextNumber(0.2, 0.7)) end

    -- дальние шпили
    for _, s in ipairs({ { 8, 34, 10 }, { 24, 20, 12 }, { 44, 40, 8 }, { 132, 28, 11 }, { 150, 14, 13 }, { 172, 36, 9 } }) do
        local x, top, w = s[1], s[2], s[3]
        px(r, x, top + 14, w, 66 - top, C.line2, 1, 2)
        for i = 0, 6 do
            local ww = (i + 1) / 7 * w
            px(r, x + (w - ww) / 2, top + i * 2, ww, 2, C.line2, 1, 2)
        end
        px(r, x + w / 2, top - 5, 1, 6, C.steel, 0.6, 2)
        px(r, x + w / 2 - 1, top - 3, 3, 1, C.steel, 0.6, 2)
        px(r, x + w / 2 - 1, top + 20, 2, 4, C.flame, 0.45, 2)
    end
    for _, x in ipairs({ 58, 96, 120 }) do -- дальние фонари
        px(r, x, 50, 1, 16, C.line, 1, 3)
        px(r, x - 4, 45, 9, 9, C.flame, 0.07, 3)
        px(r, x - 1, 48, 3, 3, C.flame, 0.6, 3)
    end
    fog(ctx, r, 57, 6, 0.05, 4)

    -- перила и настил
    px(r, 0, 62, GW, 3, C.stone, 1, 5); px(r, 0, 62, GW, 1, C.stone2, 1, 5)
    for x = 2, GW, 9 do
        px(r, x + 1, 65, 3, 12, C.stone3, 1, 5); px(r, x, 68, 5, 4, C.stone3, 1, 5)
    end
    for x = 0, GW, 48 do
        px(r, x, 56, 7, 22, C.stone, 1, 6); px(r, x + 1, 53, 5, 3, C.stone2, 1, 6); px(r, x + 3, 49, 1, 4, C.steel, 1, 6)
    end
    px(r, 0, 77, GW, 8, C.stone, 1, 6); px(r, 0, 77, GW, 1, C.stone2, 1, 6)
    bricks(r, 0, 85, GW, 11, C.stone3, C.stone, 4)
    for x = 14, GW, 48 do -- арки под мостом
        for i = 0, 4 do px(r, x + 10 - i * 3, 86 + i * 2, 4 + i * 6, 2, C.bg, 1, 7) end
    end

    local shadow = px(r, 0, 80, 20, 2, C.black, 0.6, 7)
    local fig = r15(r, 84, 29, 8, 1)
    partButtons(ctx, fig, callbacks)
    local lead = px(r, 0, 0, 3, 3, C.glint, 0.6, 13)
    local tether = dotPool(r, 10, C.steel, 1, 13)
    local lock, aimAt = crosshair(r, C.ice, 15)
    local status = label(r, 120, 2, 69, 7, "", C.steel, 28)
    status.TextXAlignment = Enum.TextXAlignment.Right

    local run, x, y, vx, vy = 0, 84, 29, 0, 0
    local ax, ay = 96, 45
    table.insert(ctx.steps, function(dt, _, S)
        local part = AIM[S.targetPart] and S.targetPart or "Head"
        fig.highlight(part)
        local on = S.enabled == true
        local nx, ny = x, y
        if on then
            run += dt
            nx = 84 + math.sin(run * 1.15) * 62
            local hop = (run % 2.4) / 0.55
            ny = 29 - (hop < 1 and math.sin(hop * math.pi) * 13 or 0)
            fig.walk(run * 11, 3)
        else
            nx, ny = lerp(x, 84, damp(5, dt)), lerp(y, 29, damp(5, dt))
            fig.walk(0, 0)
        end
        if dt > 0 then
            vx = lerp(vx, (nx - x) / dt, damp(12, dt))
            vy = lerp(vy, (ny - y) / dt, damp(12, dt))
        end
        x, y = nx, ny
        move(fig.g, x, y)
        move(shadow, x + 2, 80)

        local px0, py0 = x + AIM[part][1], y + AIM[part][2]
        local gx = math.clamp(px0 + vx * num(S.predictionX, 0.13), 4, GW - 4)
        local gy = math.clamp(py0 + vy * num(S.predictionY, 0.1), 4, GH - 4)
        local k = damp(1 / (0.02 + unit(S.smoothness, 0.3) * 0.5), dt)
        ax, ay = lerp(ax, gx, k), lerp(ay, gy, k)
        aimAt(ax, ay)
        move(lead, gx - 1.5, gy - 1.5)
        lead.Visible = on
        lock.Visible = true
        if on then tether.line(ax, ay, px0, py0) else tether.hide() end
        status.Text = on and "TRACKING " .. part or "IDLE"
    end)
    return ctx.finish()
end

---------------------------------------------------------------- 3. BULLET SPREAD
function Scenes.BuildBulletSpread(bannerFrame, state, callbacks)
    callbacks = callbacks or {}
    local ctx = scene(bannerFrame, state, "BULLET SPREAD // GRAVEYARD")
    local r = ctx.root

    bricks(r, 0, 0, GW, 82, C.bg2, C.line2, 31)
    for x = 44, 148, 8 do -- решётка
        px(r, x, 8, 2, 74, C.iron, 0.8, 2); px(r, x, 8, 1, 74, C.steel, 0.3, 2)
        px(r, x - 1, 6, 4, 2, C.iron, 1, 2); px(r, x, 3, 2, 3, C.steel, 0.7, 2)
    end
    px(r, 40, 20, 112, 2, C.iron, 1, 2); px(r, 40, 62, 112, 2, C.iron, 1, 2)
    for _, x in ipairs({ 14, 160 }) do -- колонны
        px(r, x, 10, 18, 72, C.stone3, 1, 3)
        for i = 3, 15, 4 do px(r, x + i, 14, 1, 64, C.bg, 0.6, 3) end
        px(r, x + 1, 14, 1, 64, C.stone2, 0.6, 3)
        px(r, x - 4, 6, 26, 4, C.stone, 1, 3); px(r, x - 2, 10, 22, 4, C.stone3, 1, 3)
        px(r, x - 3, 78, 24, 4, C.stone, 1, 3)
    end
    px(r, 0, 82, GW, 14, C.stone3, 1, 4); px(r, 0, 82, GW, 1, C.stone2, 0.6, 4)

    -- плита
    for i = 0, 5 do
        local w = 34 + i * 6 + (i == 5 and 0 or 2)
        px(r, 96 - w / 2, 12 + i * 2, w, 2, C.stone, 1, 5)
        px(r, 96 - w / 2, 12 + i * 2, 2, 2, C.stone2, 1, 5)
    end
    px(r, 64, 24, 64, 58, C.stone, 1, 5)
    px(r, 64, 24, 2, 58, C.stone2, 1, 5); px(r, 123, 24, 5, 58, C.stone3, 1, 5)
    px(r, 60, 80, 72, 6, C.stone2, 1, 6); px(r, 60, 84, 72, 2, C.stone3, 1, 6)
    px(r, 93, 26, 6, 34, C.stone3, 1, 6); px(r, 83, 34, 26, 6, C.stone3, 1, 6) -- крест
    px(r, 93, 26, 2, 34, C.stone2, 1, 6); px(r, 83, 34, 26, 2, C.stone2, 1, 6)
    for y = 66, 74, 4 do px(r, 78, y, 36, 1, C.bg, 0.55, 6) end
    crack(r, 112, 14, 16, 4, C.bg2); crack(r, 72, 50, 12, 9, C.bg2)
    local rng = Random.new(8)
    for _ = 1, 40 do
        px(r, rng:NextInteger(66, 122), rng:NextInteger(26, 78), 1, 1,
            rng:NextNumber() < 0.5 and C.stone2 or C.stone3, 1, 6)
    end

    local box = group(r, 76, 34, 40, 30, 10)
    box.BackgroundColor3 = C.ice
    box.BackgroundTransparency = 0.94
    stroke(box, C.ice, 1)
    local readout = label(r, 134, 87, 56, 7, "", C.ice, 26)
    px(r, 132, 86, 59, 9, C.bg, 0.92, 24)

    -- пистолет и вспышка
    px(r, 8, 87, 18, 5, C.iron, 1, 15); px(r, 9, 91, 6, 5, C.bg, 1, 15); px(r, 8, 87, 18, 1, C.steel, 1, 15)
    local flash = group(r, 25, 83, 12, 12, 16)
    px(flash, 0, 4, 9, 4, C.flame); px(flash, 2, 5, 10, 2, C.flameHot); px(flash, 3, 1, 3, 10, C.flame, 0.7)
    flash.Visible = false
    local tracer = dotPool(r, 18, C.glint, 1, 14)

    local marks, sparks = {}, {}
    local cx, cy, w, h = 96, 49, 30, 24
    local clock, since, hx, hy = 0, 1, 96, 49

    local function shoot()
        if not ctx.alive then return end
        hx = cx + rng:NextNumber(-w / 2 + 1.5, w / 2 - 1.5)
        hy = cy + rng:NextNumber(-h / 2 + 1.5, h / 2 - 1.5)
        since = 0
        local m = group(r, hx - 1.5, hy - 1.5, 3, 3, 9)
        px(m, 0, 1, 3, 1, C.bg); px(m, 1, 0, 1, 3, C.bg); px(m, 1, 1, 1, 1, C.black); px(m, 2, 2, 1, 1, C.stone2)
        table.insert(marks, { f = m, x = hx, y = hy, age = 0 })
        if #marks > 16 then table.remove(marks, 1).f:Destroy() end
        for _ = 1, 4 do
            local s = px(r, hx, hy, 1, 1, C.flameHot, 1, 17)
            table.insert(sparks, { f = s, x = hx, y = hy, vx = rng:NextNumber(-22, 22), vy = rng:NextNumber(-24, 10), age = 0 })
        end
    end
    local hitArea = button(r, 0, 0, GW, GH, 20)
    table.insert(ctx.conns, hitArea.Activated:Connect(function() shoot(); clock = 0 end))

    table.insert(ctx.steps, function(dt, _, S)
        local tw = 6 + math.clamp(num(S.spreadX, 30), 0, 100) / 100 * 46
        local th = 6 + math.clamp(num(S.spreadY, 30), 0, 100) / 100 * 42
        w, h = lerp(w, tw, damp(10, dt)), lerp(h, th, damp(10, dt))
        move(box, cx - w / 2, cy - h / 2); resize(box, w, h)
        readout.Text = string.format("X %d / Y %d", num(S.spreadX, 30), num(S.spreadY, 30))

        clock += dt; since += dt
        if clock >= 0.35 then clock = 0; shoot() end
        flash.Visible = since < 0.06
        if since < 0.1 then tracer.line(27, 89, hx, hy, true) else tracer.hide() end

        for i = #marks, 1, -1 do
            local m = marks[i]
            m.age += dt
            local outside = math.abs(m.x - cx) > w / 2 - 1.4 or math.abs(m.y - cy) > h / 2 - 1.4
            if outside or m.age > 5 then
                m.f:Destroy(); table.remove(marks, i)
            end
        end
        for i = #sparks, 1, -1 do
            local s = sparks[i]
            s.age += dt; s.vy += 60 * dt
            s.x = math.clamp(s.x + s.vx * dt, cx - w / 2, cx + w / 2 - 1)
            s.y = math.clamp(s.y + s.vy * dt, cy - h / 2, cy + h / 2 - 1)
            if s.age > 0.35 then
                s.f:Destroy(); table.remove(sparks, i)
            else
                move(s.f, s.x, s.y); s.f.BackgroundTransparency = s.age / 0.35
            end
        end
    end)
    return ctx.finish()
end

---------------------------------------------------------------- 4. RESOLVER
function Scenes.BuildResolver(bannerFrame, state, callbacks)
    local ctx = scene(bannerFrame, state, "RESOLVER // DESYNC GHOST")
    local r = ctx.root

    bricks(r, 0, 0, GW, 80, C.stone3, C.line, 47)
    px(r, 0, 0, GW, 80, C.bg, 0.45)
    for _, x in ipairs({ 8, 70, 132 }) do -- арки
        local w = 52
        for i = 0, 9 do
            local ww = w * math.sin((i + 1) / 10 * math.pi / 2)
            local ax, y = x + (w - ww) / 2, 14 + i * 3
            px(r, ax, y, ww, 3, C.bg, 1, 2)
            px(r, ax - 3, y, 3, 3, C.stone, 1, 2); px(r, ax + ww, y, 3, 3, C.stone, 1, 2)
        end
        px(r, x, 44, w, 36, C.bg, 1, 2)
        px(r, x - 3, 44, 3, 36, C.stone, 1, 2); px(r, x + w, 44, 3, 36, C.stone, 1, 2)
        for bx = x + 7, x + w - 6, 9 do px(r, bx, 24, 1, 56, C.iron, 0.7, 2) end
        px(r, x, 52, w, 1, C.iron, 0.7, 2)
    end
    for _, x in ipairs({ 63, 125, 184 }) do
        px(r, x, 37, 2, 9, C.wood2, 1, 3); px(r, x - 2, 36, 6, 2, C.iron, 1, 3)
        flame(ctx, r, x, 31, 4)
    end
    px(r, 0, 80, GW, 16, C.stone3, 1, 3); px(r, 0, 80, GW, 1, C.stone2, 0.7, 3)
    for x = 0, GW, 22 do px(r, x, 81, 1, 15, C.bg, 0.8, 3) end
    px(r, 0, 88, GW, 1, C.bg, 0.8, 3)

    local ghost = r15(r, 60, 30, 8, 0.28, C.ice)
    local real = r15(r, 110, 30, 9, 1)
    local echo = dotPool(r, 12, C.ice, 1, 7)
    local _, aimAt = crosshair(r, C.glint, 15)
    local brackets = group(r, 0, 0, 30, 56, 14)
    for _, b in ipairs({ { 0, 0, 1, 1 }, { 30, 0, -1, 1 }, { 0, 56, 1, -1 }, { 30, 56, -1, -1 } }) do
        local x, y, sx, sy = table.unpack(b)
        px(brackets, sx > 0 and x or x - 6, sy > 0 and y or y - 1, 6, 1, C.ice)
        px(brackets, sx > 0 and x or x - 1, sy > 0 and y or y - 6, 1, 6, C.ice)
    end
    px(r, 118, 2, 72, 9, C.bg, 0.92, 24)
    local status = label(r, 120, 3, 68, 7, "", C.ice, 26)

    local rng = Random.new()
    local run, clock, jit = 0, 0, 0
    local sx, ax, gx, fooled = 110, 122, 60, false
    table.insert(ctx.steps, function(dt, _, S)
        local forgive = unit(S.forgiveness, 0.5)
        local refresh = math.clamp(num(S.refreshTime, 0.2), 0.02, 1)
        local q = math.clamp(forgive * 0.6 + (1 - refresh) * 0.4, 0, 1)

        run += dt
        local rx = 98 + math.sin(run * 0.8) * 58
        move(real.g, rx, 30); real.walk(run * 9, 2.5)

        jit += dt
        if jit > 0.07 then
            jit = 0
            gx = math.clamp(rx + (rng:NextNumber() < 0.5 and -1 or 1) * rng:NextNumber(14, 40), 4, 164)
        end
        move(ghost.g, gx, 30 + rng:NextInteger(-1, 1)); ghost.walk(run * 17, 4)
        echo.line(gx + 12, 46, rx + 12, 46, true)

        clock += dt
        if clock >= refresh then
            clock = 0
            fooled = rng:NextNumber() < (1 - q) * 0.45
            sx = (fooled and gx or rx) + rng:NextNumber(-1, 1) * (1 - q) * 14
        end
        ax = lerp(ax, sx + 12, damp(6 + q * 30, dt))
        aimAt(ax, 46)
        move(brackets, ax - 15, 28)
        status.Text = string.format("%s %d%%", fooled and "DESYNC" or "LOCKED", q * 100 + 0.5)
        status.TextColor3 = fooled and C.steel or C.glint
    end)
    return ctx.finish()
end

---------------------------------------------------------------- 5. VISUALS / PIANO
-- Основной ассет + встроенный запасной звук, пока основной не подтверждён
local MAIN_SOUND = "rbxassetid://9114488653"
local FALLBACK_SOUND = "rbxasset://sounds/electronicpingshort.wav"
local BASE_PITCH = 0.75
local soundId, soundChecked = FALLBACK_SOUND, false

local function checkSound()
    if soundChecked then return end
    soundChecked = true
    task.spawn(function()
        pcall(function()
            ContentProvider:PreloadAsync({ MAIN_SOUND }, function(_, status)
                if status == Enum.AssetFetchStatus.Success then soundId = MAIN_SOUND end
            end)
        end)
    end)
end

function Scenes.BuildVisuals(bannerFrame, state, callbacks)
    callbacks = callbacks or {}
    local ctx = scene(bannerFrame, state, "VISUALS // REQUIEM PIANO")
    local r = ctx.root
    checkSound()

    px(r, 0, 0, GW, 72, C.bg2)
    for _, x in ipairs({ 30, 82, 134 }) do -- стрельчатые окна
        for i = 0, 7 do
            local w = 4 + i * 3
            px(r, x + 14 - w / 2, 8 + i * 2, w, 2, C.line, 1, 2)
        end
        px(r, x + 1, 24, 26, 30, C.line, 1, 2)
        px(r, x + 4, 24, 20, 28, rgb(14, 18, 30), 1, 2)
        px(r, x + 13, 12, 2, 40, C.line, 1, 2); px(r, x + 4, 32, 20, 1, C.line, 1, 2)
    end
    for _, x in ipairs({ 0, 62, 116, 182 }) do
        px(r, x, 0, 10, 72, C.line2, 1, 3); px(r, x + 2, 0, 1, 72, C.line, 1, 3); px(r, x + 7, 0, 1, 72, C.line, 1, 3)
    end
    px(r, 0, 72, GW, 24, C.bg, 1, 3)
    for x = 0, GW, 24 do px(r, x, 72, 12, 24, C.line2, 0.5, 3) end

    -- рояль
    px(r, 52, 16, 62, 4, C.stone3, 1, 4)
    for i = 0, 6 do px(r, 56 + i * 7, 20 + i * 2, 66 - i * 7, 2, C.bg, 1, 4) end -- поднятая крышка
    px(r, 112, 20, 1, 16, C.steel, 1, 4)
    px(r, 36, 34, 120, 22, C.bg, 1, 5); stroke(px(r, 36, 34, 120, 22, C.bg, 0, 5), C.line, 1)
    px(r, 36, 34, 120, 1, C.steel, 1, 5)
    for x = 44, 140, 16 do -- резьба
        px(r, x, 40, 8, 10, C.line2, 1, 6); px(r, x + 3, 38, 2, 14, C.line, 1, 6); px(r, x + 1, 44, 6, 2, C.line, 1, 6)
    end
    px(r, 36, 56, 120, 28, C.line2, 1, 6); px(r, 36, 83, 120, 2, C.steel, 0.6, 6)
    px(r, 40, 85, 6, 9, C.bg2, 1, 6); px(r, 146, 85, 6, 9, C.bg2, 1, 6)

    for _, x in ipairs({ 17, 175 }) do -- канделябры
        px(r, x - 6, 86, 13, 3, C.iron, 1, 7); px(r, x, 46, 1, 40, C.steel, 1, 7)
        px(r, x - 9, 54, 19, 1, C.steel, 1, 7)
        for _, o in ipairs({ -9, 0, 9 }) do
            local top = o == 0 and 38 or 46
            px(r, x + o - 1, top, 3, 54 - top, C.ice, 0.75, 7)
            flame(ctx, r, x + o - 1, top - 5, 8)
        end
    end

    -- ступени до минора; чёрные клавиши дают проходящие тоны
    local WHITE = { 0, 2, 3, 5, 7, 8, 11, 12, 14, 15 }
    local BLACK = { { 1, 1 }, { 2, 4 }, { 4, 6 }, { 5, 9 }, { 6, 10 }, { 8, 13 }, { 9, 16 } }
    local KW, X0, Y0, KH = 11.4, 39, 58, 24

    local function play(semi)
        local s = Instance.new("Sound")
        s.SoundId = soundId
        s.Volume = 0.45
        s.PlaybackSpeed = BASE_PITCH * 2 ^ (semi / 12)
        local reverb = Instance.new("ReverbSoundEffect")
        reverb.DecayTime = 2.2
        reverb.Parent = s
        s.Parent = ctx.root
        s.Ended:Connect(function() s:Destroy() end)
        s:Play()
        task.delay(4, function() s:Destroy() end)
    end

    local keys = {}
    local function key(index, semi, x, y, w, h, color, z)
        local f = px(r, x, y, w, h, color, 1, z)
        local lip = px(r, x, y + h - 2, w, 2, C.black, 0.35, z)
        local b = button(r, x, y, w, h, z >= 12 and 21 or 20)
        local k = { f = f, lip = lip, x = x, y = y, h = h, color = color, press = 0 }
        keys[index] = k
        table.insert(ctx.conns, b.Activated:Connect(function()
            k.press = 0.25
            play(semi)
            if callbacks.onKeyPress then callbacks.onKeyPress(index) end
        end))
    end
    for i, semi in ipairs(WHITE) do
        key(i, semi, X0 + (i - 1) * KW, Y0, KW - 0.8, KH, rgb(188, 194, 208), 9)
    end
    for i, b in ipairs(BLACK) do
        key(10 + i, b[2], X0 + b[1] * KW - 3.8, Y0, 6.8, 14, rgb(12, 13, 18), 12)
    end

    table.insert(ctx.steps, function(dt)
        for _, k in ipairs(keys) do
            k.press = math.max(0, k.press - dt)
            local down = k.press > 0
            move(k.f, k.x, k.y + (down and 1.2 or 0))
            move(k.lip, k.x, k.y + k.h - 2 + (down and 1.2 or 0))
            k.f.BackgroundColor3 = down and C.ice or k.color
            k.lip.Visible = not down
        end
    end)
    return ctx.finish()
end

---------------------------------------------------------------- 6. ESP (только превью)
function Scenes.BuildESP(bannerFrame, state, callbacks)
    local ctx = scene(bannerFrame, state, "ESP // NIGHT ALLEY")
    local r = ctx.root

    bricks(r, 0, 0, GW, 82, C.brick, C.brick2, 61)
    crack(r, 24, 20, 12, 2); crack(r, 122, 10, 10, 12)
    -- граффити: буквы DH из пикселей
    local GLYPH = { D = { "110", "101", "101", "101", "110" }, H = { "101", "101", "111", "101", "101" } }
    for n, ch in ipairs({ "D", "H" }) do
        for y, row in ipairs(GLYPH[ch]) do
            for x = 1, 3 do
                if row:sub(x, x) == "1" then
                    px(r, 40 + (n - 1) * 14 + x * 3, 46 + y * 3 + x % 2, 3, 3, C.steel, 0.55, 2)
                end
            end
        end
    end
    px(r, 46, 65, 1, 8, C.steel, 0.4, 2); px(r, 63, 64, 1, 5, C.steel, 0.4, 2)
    for _, y in ipairs({ 24, 48 }) do -- пожарная лестница
        px(r, 142, y, 48, 2, C.iron, 1, 3); px(r, 142, y - 10, 48, 1, C.iron, 1, 3)
        for x = 142, 190, 6 do px(r, x, y - 10, 1, 10, C.iron, 1, 3) end
        for i = 0, 7 do px(r, 150 + i * 4, y + 2 + i * 3, 9, 1, C.steel, 0.5, 3) end
    end
    px(r, 0, 82, GW, 14, C.bg2, 1, 3); px(r, 0, 82, GW, 1, C.line, 1, 3)
    px(r, 8, 62, 30, 23, rgb(22, 30, 32), 1, 4); px(r, 6, 59, 34, 4, C.iron, 1, 4)
    for x = 12, 34, 6 do px(r, x, 65, 2, 18, C.black, 0.45, 4) end
    px(r, 24, 56, 10, 3, C.line, 1, 4); px(r, 40, 80, 6, 4, C.line, 1, 4)

    px(r, 118, 12, 3, 72, C.iron, 1, 5); px(r, 96, 10, 25, 2, C.iron, 1, 5)
    px(r, 91, 11, 11, 4, C.iron, 1, 5); px(r, 93, 15, 7, 2, C.flameHot, 0.9, 5)
    cone(r, 96, 17, 87, 8, 62, C.flameHot, 0.04, 6)
    px(r, 74, 84, 44, 3, C.flameHot, 0.1, 6)

    local FX, FY, FW, FH = 84, 32, 24, 52
    local fig = r15(r, FX, FY, 8, 1)
    -- рамка привязана к контейнеру силуэта: ровно 3 px с каждой стороны
    local bx, by, bw, bh = FX, FY, FW, FH
    local box = group(fig.g, 0, 0, FW, FH, 11)
    box.Position = UDim2.new(0, -3, 0, -3)
    box.Size = UDim2.new(1, 6, 1, 6)
    stroke(box, C.ice, 1).Transparency = 0.65
    for _, c in ipairs({ { 0, 0 }, { 1, 0 }, { 0, 1 }, { 1, 1 } }) do
        px(box, c[1] * (FW - 7), c[2] * (FH - 1), 7, 1, C.glint)
        px(box, c[1] * (FW - 1), c[2] * (FH - 7), 1, 7, C.glint)
    end
    local hpBack = px(fig.g, 0, 0, 2, FH, C.bg, 1, 11)
    hpBack.Position = UDim2.new(0, -8, 0, -3)
    hpBack.Size = UDim2.new(0, 3, 1, 6)
    stroke(hpBack, C.line, 1)
    dims[hpBack] = { w = 1, h = 1, z = 12 }
    local hpFill = px(hpBack, 0, 0, 1, 1, C.glint, 1, 12)
    local name = label(r, bx - 24, by - 8, bw + 48, 7, "", C.glint, 26)
    name.TextXAlignment = Enum.TextXAlignment.Center
    name.TextStrokeTransparency = 0
    local tracer = dotPool(r, 8, C.ice, 1, 11)

    table.insert(ctx.steps, function(_, t, S)
        local color = S.espColor or C.ice
        box.Visible = S.box ~= false
        for _, c in ipairs(box:GetChildren()) do
            if c:IsA("UIStroke") then c.Color = color else c.BackgroundColor3 = color end
        end
        local hp = S.hp and unit(S.hp, 1) or 0.65 + math.sin(t) * 0.35
        hpBack.Visible = S.health ~= false
        move(hpFill, 0, 1 - hp); resize(hpFill, 1, hp)
        hpFill.BackgroundColor3 = C.steel:Lerp(C.glint, hp)

        local parts = {}
        if S.name ~= false then table.insert(parts, S.targetName or "Target") end
        if S.distance ~= false then table.insert(parts, string.format("[%dm]", num(S.dist, 42))) end
        name.Text = table.concat(parts, " ")
        name.TextColor3 = color

        if S.tracer ~= false then
            tracer.line(96, 95, FX + FW / 2, by + bh, false)
            for _, d in ipairs(tracer.dots) do d.BackgroundColor3 = color end
        else
            tracer.hide()
        end
    end)
    return ctx.finish()
end

---------------------------------------------------------------- 7. MISC
function Scenes.BuildMisc(bannerFrame, state, callbacks)
    local ctx = scene(bannerFrame, state, "MISC // HAUNTED GRAVEYARD")
    local r = ctx.root
    local rng = Random.new(77)

    for i = 0, 7 do px(r, 0, i * 10, GW, 10, rgb(6 + i, 8 + i * 2, 12 + i * 3)) end
    for x = 0, GW, 4 do -- дальние холмы
        local h = 14 + math.floor(math.noise(x * 0.035, 3) * 14)
        px(r, x, 70 - h, 4, h + 10, C.line2, 1, 2)
    end
    for x = 3, GW, 7 do -- ограда
        px(r, x, 56, 1, 20, C.iron, 0.7, 3); px(r, x - 1, 55, 3, 2, C.iron, 0.7, 3)
    end
    px(r, 0, 61, GW, 1, C.iron, 0.7, 3)
    px(r, 0, 76, GW, 20, C.bg2, 1, 4); px(r, 0, 76, GW, 1, C.line, 1, 4)

    local function cross(x, y, h, lean)
        for i = 0, h - 1, 2 do px(r, x + math.floor((h - i) * lean), y + i, 3, 2, C.stone, 1, 5) end
        px(r, x - 4 + math.floor(h * 0.7 * lean), y + h * 0.28, 11, 3, C.stone, 1, 5)
        px(r, x - 3, y + h - 1, 10, 2, C.bg, 1, 5)
    end
    local function tomb(x, w, h)
        local y = 80 - h
        px(r, x + 2, y, w - 4, 2, C.stone, 1, 5); px(r, x, y + 2, w, h - 2, C.stone, 1, 5)
        px(r, x, y + 2, 1, h - 2, C.stone2, 1, 5); px(r, x + w - 2, y + 2, 2, h - 2, C.stone3, 1, 5)
        px(r, x + 3, y + 5, w - 7, 1, C.bg, 0.6, 5); px(r, x + 4, y + 8, w - 9, 1, C.bg, 0.6, 5)
        px(r, x - 2, 79, w + 4, 2, C.stone3, 1, 5)
    end
    cross(18, 55, 26, 0.18); tomb(36, 15, 20); cross(70, 63, 18, -0.2)
    tomb(94, 13, 15); tomb(122, 18, 24); cross(158, 52, 29, -0.12); tomb(172, 14, 17)

    local function bush(x, y, depth, dx)
        if depth == 0 then return end
        for i = 1, depth + 1 do px(r, x + dx * i, y - i, 1, 2, rgb(36, 32, 34), 1, 6) end
        local nx, ny = x + dx * (depth + 1), y - depth - 1
        bush(nx, ny, depth - 1, dx)
        bush(nx, ny, depth - 1, rng:NextInteger(-1, 1))
    end
    for _, x in ipairs({ 6, 58, 112, 150, 188 }) do
        bush(x, 84, 3, -1); bush(x, 84, 3, 1); bush(x, 84, 2, 0)
    end

    local tail = {}
    for i = 1, 7 do tail[i] = px(r, 0, 0, 10 - i, 8 - i * 0.7, C.ice, 0.4 - i * 0.045, 8) end
    local ghost = group(r, 0, 0, 18, 22, 9)
    local function g(x, y, w, h) px(ghost, x, y, w, h, C.ice, 0.62) end
    g(5, 0, 8, 2); g(3, 2, 12, 2); g(1, 4, 16, 13)
    local hem = {}
    for i = 0, 3 do hem[i + 1] = px(ghost, 1 + i * 4.3, 17, 3, 4, C.ice, 0.55) end
    local eyes = group(ghost, 0, 0, 18, 22)
    px(eyes, 4, 7, 3, 4, C.bg); px(eyes, 11, 7, 3, 4, C.bg); px(eyes, 8, 13, 2, 2, C.bg2, 0.8)
    px(eyes, 4, 7, 1, 1, C.glint); px(eyes, 11, 7, 1, 1, C.glint)

    fog(ctx, r, 82, 10, 0.07, 11)
    fog(ctx, r, 90, 8, 0.09, 12)
    px(r, 130, 2, 60, 9, C.bg, 0.9, 24)
    local readout = label(r, 132, 3, 56, 7, "", C.ice, 26)

    local x, dir, run, history = 10, 1, 0, {}
    local wasJumping = false
    table.insert(ctx.steps, function(dt, t, S)
        local speedEnabled = S.speedEnabled == true and S.speedActive == true
        local jumpEnabled = S.jumpEnabled == true and S.jumpActive == true
        local speed = speedEnabled and math.clamp(num(S.walkSpeed, 16), 16, 500) or 16
        local jumpPower = jumpEnabled and math.clamp(num(S.jumpPower, 100), 30, 500) or 50
        local jumping = jumpPower > 50
        if jumping ~= wasJumping then
            run = 0
            wasJumping = jumping
        end
        x += dir * (6 + speed * 0.75) * dt
        if x > GW - 20 then x, dir = GW - 20, -1 elseif x < 2 then x, dir = 2, 1 end
        run += dt
        local y = 46 + math.sin(t * 3) * 3
        if jumping then
            local jumpHeight = math.clamp(8 + jumpPower * 0.22, 12, 52)
            local jumpTime = math.clamp(0.55 + jumpPower / 500, 0.55, 1.1)
            local k = (run % 2) / jumpTime
            if k < 1 then y -= math.sin(k * math.pi) * jumpHeight end
        end
        move(ghost, x, y)
        move(eyes, dir * 1.5, 0)
        for i, h in ipairs(hem) do move(h, 1 + (i - 1) * 4.3, 16.5 + math.sin(t * 8 + i * 1.7) * 1.5) end
        table.insert(history, 1, { x + 9 - dir * 7, y + 12 })
        history[40] = nil
        for i, s in ipairs(tail) do
            local p = history[math.min(#history, i * 4)]
            move(s, p[1] - dir * i * 2 - (10 - i) / 2, p[2] + math.sin(t * 9 - i) * 2)
        end
        readout.Text = string.format("WS %d // JP %d%s", speed, jumpPower, jumping and " // JUMP" or "")
    end)
    return ctx.finish()
end

---------------------------------------------------------------- 8. SKIN CHANGER
-- слои: {x, y, w, h, тон}; тон: 1 основной, 2 тень, 3 рукоять, 4 блик
local WEAPONS = {
    Revolver = {
        { 4, 8, 28, 5, 1 }, { 4, 8, 28, 1, 4 }, { 6, 13, 24, 2, 2 }, { 5, 6, 2, 2, 2 },
        { 30, 7, 14, 11, 1 }, { 32, 9, 10, 2, 2 }, { 32, 13, 10, 2, 2 }, { 44, 8, 7, 9, 1 },
        { 49, 4, 3, 5, 2 }, { 31, 18, 2, 6, 2 }, { 33, 23, 9, 2, 2 }, { 42, 18, 2, 6, 2 }, { 37, 18, 2, 4, 4 },
        { 46, 16, 9, 6, 3 }, { 49, 22, 9, 5, 3 }, { 52, 27, 9, 5, 3 },
    },
    ["Double-Barrel"] = {
        { 0, 9, 40, 3, 1 }, { 0, 9, 40, 1, 4 }, { 0, 13, 40, 3, 1 }, { 0, 12, 40, 1, 2 }, { 1, 7, 1, 2, 4 },
        { 16, 16, 20, 4, 3 }, { 40, 8, 11, 10, 1 }, { 42, 6, 2, 2, 2 }, { 47, 6, 2, 2, 2 }, { 43, 11, 5, 2, 4 },
        { 42, 18, 2, 4, 2 }, { 44, 21, 8, 2, 2 }, { 45, 18, 1, 3, 4 }, { 49, 18, 1, 3, 4 },
        { 51, 10, 6, 9, 3 }, { 57, 12, 7, 10, 3 }, { 64, 13, 8, 12, 3 }, { 72, 14, 2, 12, 2 },
    },
    Knife = {
        { 2, 15, 4, 2, 4 }, { 6, 13, 6, 5, 1 }, { 12, 11, 10, 8, 1 }, { 22, 10, 24, 9, 1 },
        { 12, 11, 34, 1, 4 }, { 14, 16, 32, 1, 2 }, { 26, 8, 3, 2, 1 }, { 32, 8, 3, 2, 1 }, { 38, 8, 3, 2, 1 },
        { 46, 6, 4, 18, 2 }, { 50, 11, 19, 8, 3 }, { 53, 11, 2, 8, 2 }, { 58, 11, 2, 8, 2 }, { 63, 11, 2, 8, 2 },
        { 69, 10, 5, 10, 1 },
    },
    SMG = {
        { 2, 11, 12, 4, 1 }, { 1, 10, 2, 6, 2 }, { 14, 8, 38, 11, 1 }, { 14, 8, 38, 1, 4 }, { 17, 11, 2, 5, 2 },
        { 21, 11, 2, 5, 2 }, { 25, 11, 2, 5, 2 }, { 30, 5, 16, 3, 2 }, { 16, 4, 2, 4, 2 }, { 48, 4, 2, 4, 2 },
        { 28, 19, 8, 8, 2 }, { 26, 27, 8, 7, 2 }, { 36, 19, 10, 2, 2 }, { 44, 19, 8, 7, 3 }, { 46, 26, 8, 6, 3 },
        { 52, 9, 16, 2, 2 }, { 52, 15, 12, 2, 2 }, { 66, 9, 3, 12, 2 },
    },
}

function Scenes.BuildSkinChanger(bannerFrame, state, callbacks)
    local ctx = scene(bannerFrame, state, "SKIN CHANGER // WEAPON STAND")
    local r = ctx.root

    px(r, 0, 0, GW, GH, C.bg2)
    px(r, 10, 10, 122, 76, C.velvet, 1, 2)
    for x = 14, 126, 10 do
        px(r, x, 10, 4, 76, C.black, 0.22, 2); px(r, x + 6, 10, 1, 76, rgb(70, 22, 36), 0.35, 2)
    end
    for _, f in ipairs({ { 8, 8, 126, 3 }, { 8, 85, 126, 3 }, { 8, 8, 3, 80 }, { 131, 8, 3, 80 } }) do
        px(r, f[1], f[2], f[3], f[4], C.iron, 1, 3)
    end
    for _, c in ipairs({ { 8, 8 }, { 129, 8 }, { 8, 83 }, { 129, 83 } }) do
        px(r, c[1], c[2], 5, 5, C.steel, 1, 3); px(r, c[1] + 2, c[2] + 2, 1, 1, C.glint, 1, 3)
    end
    for _, x in ipairs({ 18, 122 }) do -- цепи
        local links = group(r, x, 0, 4, 46, 4)
        for i = 0, 8 do
            if i % 2 == 0 then
                stroke(px(links, 0, i * 5, 4, 6, C.steel, 0), C.steel, 1)
            else
                px(links, 1.5, i * 5, 1, 6, C.steel)
            end
        end
        table.insert(ctx.steps, function(_, t) move(links, x + math.sin(t * 0.9 + x) * 0.8, 0) end)
    end
    local holders = {}
    for _, x in ipairs({ 52, 90 }) do -- держатели
        local stem = px(r, x, 60, 3, 16, C.iron, 1, 5)
        local cradle = group(r, x - 4, 55, 11, 8, 7)
        px(cradle, 0, 0, 2, 7, C.steel); px(cradle, 9, 0, 2, 7, C.steel); px(cradle, 0, 5, 11, 2, C.steel)
        px(r, x - 5, 76, 13, 3, C.iron, 1, 5)
        table.insert(holders, { x = x, stem = stem, cradle = cradle })
    end
    cone(r, 71, 11, 80, 16, 100, C.glint, 0.018, 6)

    px(r, 138, 36, 51, 26, C.bg, 1, 24); stroke(px(r, 138, 36, 51, 26, C.bg, 0, 24), C.line, 1)
    local wName = label(r, 141, 39, 46, 8, "", C.glint, 26)
    local sName = label(r, 141, 49, 46, 7, "", C.ice, 26)
    local swatch = px(r, 141, 58, 45, 2, C.ice, 1, 26)

    local stand, parts, current = nil, {}, nil
    local shown, target = C.steel, C.steel

    local function rebuild(weapon)
        if stand then stand:Destroy() end
        current, parts = weapon, {}
        local data = WEAPONS[weapon]
        local minX, maxX = math.huge, 0
        for _, d in ipairs(data) do minX, maxX = math.min(minX, d[1]), math.max(maxX, d[1] + d[3]) end
        stand = group(r, 71 - (maxX - minX) * 0.65, 22, (maxX - minX) * 1.3, 36 * 1.3, 8)
        local virtual = group(stand, 0, 0, dims[stand].w, dims[stand].h)
        dims[virtual] = { w = maxX - minX, h = 36, z = 8 }
        for _, d in ipairs(data) do -- тень
            px(virtual, d[1] - minX + 1.5, d[2] + 2, d[3], d[4], C.black, 0.45, 8)
        end
        for _, d in ipairs(data) do
            local f = px(virtual, d[1] - minX, d[2], d[3], d[4], C.steel, 1, 9)
            table.insert(parts, { f = f, tone = d[5], x = d[1] - minX + d[3] / 2 })
        end
        parts.width = maxX - minX
        local left = 71 - parts.width * 0.65
        for _, h in ipairs(holders) do
            local vx, bottom = (h.x + 1.5 - left) / 1.3 + minX, 0
            for _, d in ipairs(data) do
                if vx >= d[1] and vx <= d[1] + d[3] then bottom = math.max(bottom, d[2] + d[4]) end
            end
            local y = 22 + (bottom > 0 and bottom or 30) * 1.3
            move(h.cradle, h.x - 4, y - 5)
            move(h.stem, h.x, y); resize(h.stem, 3, 76 - y)
        end
    end

    table.insert(ctx.steps, function(dt, t, S)
        local weapon = WEAPONS[S.weapon] and S.weapon or "Revolver"
        if weapon ~= current then rebuild(weapon) end
        target = typeof(S.skinColor) == "Color3" and S.skinColor or C.steel
        shown = shown:Lerp(target, damp(6, dt))
        local sweep = (t * 34) % (parts.width + 50) - 15
        for _, p in ipairs(parts) do
            local col
            if p.tone == 1 then col = shown
            elseif p.tone == 2 then col = shown:Lerp(C.black, 0.55)
            elseif p.tone == 3 then col = shown:Lerp(C.wood, 0.75)
            else col = shown:Lerp(C.glint, 0.6) end
            local glow = math.max(0, 1 - math.abs(p.x - sweep) / 9)
            p.f.BackgroundColor3 = col:Lerp(C.glint, glow * 0.75)
        end
        wName.Text = weapon .. " //"
        sName.Text = tostring(S.skinName or "Default")
        swatch.BackgroundColor3 = shown
    end)
    return ctx.finish()
end
---------------------------------------------------------------- wide scenes
-- Сетка подстраивается под пропорции баннера: вся ширина занята, пиксели квадратные.
local CYAN, PANEL = rgb(92, 225, 230), rgb(14, 16, 22)

local function wideScene(bannerFrame, state, title, build)
    local ctx = scene(bannerFrame, state, title)
    local world, lastW, lastH

    local function rebuild()
        if not ctx.alive then return end
        local size = ctx.root.AbsoluteSize
        local w, h = GW, GH
        if size.X > 0 and size.Y > 0 then
            local u = math.min(size.Y / GH, size.X / GW)
            w, h = size.X / u, size.Y / u
        end
        if world and math.abs(w - lastW) < 0.5 and math.abs(h - lastH) < 0.5 then return end
        lastW, lastH = w, h
        table.clear(ctx.steps)
        if world then world:Destroy() end
        world = Instance.new("Frame")
        world.BackgroundTransparency = 1
        world.BorderSizePixel = 0
        world.Size = UDim2.fromScale(1, 1)
        world.ZIndex = 1
        world.Parent = ctx.root
        dims[world] = { w = w, h = h, z = 1 }
        build(ctx, world, w, h)
        for _, fn in ipairs(ctx.steps) do fn(0, ctx.t, ctx.state) end
    end

    local ctl = ctx.finish()
    table.insert(ctx.conns, ctx.root:GetPropertyChangedSignal("AbsoluteSize"):Connect(rebuild))
    rebuild()
    return ctl
end

-- принимает и Settings целиком (S.Hitbox / S.Strafe), и саму подтаблицу
local function sub(S, key)
    return type(S[key]) == "table" and S[key] or S
end

local function pick(S, default, ...)
    for _, key in ipairs({ ... }) do
        local v = tonumber(S[key])
        if v then return v end
    end
    return default
end

local function iceFlame(ctx, p, x, y, z)
    local halo2 = px(p, x - 7, y - 8, 16, 18, CYAN, 0.04, z)
    local halo = px(p, x - 3, y - 4, 8, 10, CYAN, 0.08, z)
    local outer = px(p, x, y, 2, 4, CYAN, 1, z)
    local core = px(p, x, y + 2, 2, 2, C.glint, 1, z)
    local tip = px(p, x, y - 1, 1, 1, C.ice, 0.9, z)
    local sparks = {}
    for i = 1, 3 do sparks[i] = px(p, x, y, 0.7, 0.7, CYAN, 1, z) end
    local seed = x * 0.37
    table.insert(ctx.steps, function(_, t)
        local n = math.noise(t * 7, seed)
        halo.BackgroundTransparency = 0.91 + n * 0.05
        halo2.BackgroundTransparency = 0.96 + n * 0.025
        move(outer, x, y - math.max(n, 0) * 2)
        resize(outer, 2, 4 + math.max(n, 0) * 2)
        move(tip, x + (n > 0 and 1 or 0), y - 1 - math.abs(n) * 3)
        core.BackgroundTransparency = math.abs(n) * 0.5
        for i, s in ipairs(sparks) do
            local k = (t * 0.8 + i / 3 + seed) % 1
            move(s, x + 1 + math.sin(t * 3 + i * 2) * 3 * k, y - k * 15)
            s.BackgroundTransparency = k
        end
    end)
end

local function candle(ctx, p, x, baseY, height, z)
    px(p, x - 3, baseY, 8, 2, C.iron, 1, z)
    px(p, x - 1, baseY - height, 4, height, C.ice, 0.7, z)
    px(p, x - 1, baseY - height, 1, height, C.glint, 0.8, z)
    px(p, x + 2, baseY - height + 1, 1, 4, C.glint, 0.6, z)
    iceFlame(ctx, p, x, baseY - height - 5, z + 1)
end

-- стрельчатая арка: x = левый край ниши, w = ширина проёма
local function gothicArch(p, x, top, w, bottom, z)
    local rows, rh = 14, 2
    for i = 0, rows - 1 do
        local ww = w * math.max(0.08, ((i + 1) / rows) ^ 0.62)
        local ax, y = x + (w - ww) / 2, top + i * rh
        px(p, ax, y, ww, rh, C.bg, 1, z)
        px(p, ax - 3, y, 3, rh, C.stone, 1, z); px(p, ax + ww, y, 3, rh, C.stone, 1, z)
        px(p, ax - 1, y, 1, rh, C.stone2, 1, z); px(p, ax + ww, y, 1, rh, C.stone2, 1, z)
    end
    local y = top + rows * rh
    px(p, x, y, w, bottom - y, C.bg, 1, z)
    px(p, x - 3, y, 3, bottom - y, C.stone, 1, z); px(p, x + w, y, 3, bottom - y, C.stone, 1, z)
    px(p, x - 1, y, 1, bottom - y, C.stone2, 1, z); px(p, x + w, y, 1, bottom - y, C.stone2, 1, z)
    for by = y + 5, bottom - 4, 9 do
        px(p, x - 3, by, 3, 1, C.bg, 1, z); px(p, x + w, by, 3, 1, C.bg, 1, z)
    end
    px(p, x + w / 2 - 2, top - 3, 4, 4, C.stone2, 1, z)
    px(p, x + w / 2 - 0.5, top - 7, 1, 4, C.steel, 1, z)
    px(p, x - 5, bottom - 3, w + 10, 3, C.stone2, 1, z)
end

---------------------------------------------------------------- 9. HITBOX
-- шкала превью сжата: size = HITBOX_MAX даёт самый большой параллелепипед
local HITBOX_MAX = 30

local function buildHitbox(ctx, p, W, H)
    local oy = H - GH -- лишняя высота уходит в стену сверху
    local cx, floorY = W / 2, oy + 74
    local mid = oy + 52 -- центр фигуры и хитбокса

    bricks(p, 0, 0, W, floorY, C.stone3, C.line, 83)
    px(p, 0, 0, W, floorY, C.bg, 0.42)
    crack(p, W * 0.28, oy + 10, 9, 14); crack(p, W * 0.74, oy + 18, 11, 6)
    px(p, 0, oy + 2, W, 3, C.stone, 0.7); px(p, 0, oy + 2, W, 1, C.stone2, 0.7)

    local archW = math.min(30, W * 0.14)
    for _, x in ipairs({ 6, W - 6 - archW }) do gothicArch(p, x, oy + 14, archW, floorY, 2) end
    for _, x in ipairs({ 6 + archW / 2 - 1, W - 7 - archW / 2 }) do candle(ctx, p, x, floorY - 4, 12, 3) end
    for _, x in ipairs({ W * 0.27, W * 0.73 }) do -- настенные факелы
        px(p, x - 2, oy + 36, 6, 2, C.iron, 1, 3)
        px(p, x, oy + 36, 2, 10, C.wood2, 1, 3)
        px(p, x - 1, oy + 45, 4, 2, C.iron, 1, 3)
        iceFlame(ctx, p, x, oy + 31, 4)
    end

    -- пол: перспективная сетка
    px(p, 0, floorY, W, H - floorY, C.bg2, 1, 3)
    px(p, 0, floorY, W, 1, C.steel, 0.8, 4)
    for _, d in ipairs({ 3, 7, 12, 18 }) do px(p, 0, floorY + d, W, 0.7, C.line, 1, 4) end
    local vy = floorY - 22
    for i = -9, 9 do
        for y = floorY + 1, H - 1, 1.5 do
            local x = cx + i * W / 14 * (y - vy) / (H - vy)
            if x >= 0 and x < W then px(p, x, y, 0.8, 1.5, C.line, 1, 4) end
        end
    end
    px(p, cx - 24, floorY + 3, 48, 3, C.black, 0.55, 5)

    -- боковые шкалы и прицельные метки
    local scaleX = { 6 + archW + 9, W - 6 - archW - 10 }
    for side, x in ipairs(scaleX) do
        px(p, x, oy + 14, 1, 58, C.steel, 0.8, 5)
        for i = 0, 29 do
            local len = i % 5 == 0 and 5 or 2
            px(p, side == 1 and x + 1 or x - len, oy + 14 + i * 2, len, 0.6, C.ice, i % 5 == 0 and 0.9 or 0.45, 5)
        end
    end
    local markers = { px(p, 0, 0, 4, 1.4, CYAN, 1, 6), px(p, 0, 0, 4, 1.4, CYAN, 1, 6) }
    for _, m in ipairs({ { cx - 68, oy + 24 }, { cx + 68, oy + 24 }, { cx - 68, oy + 62 }, { cx + 68, oy + 62 } }) do
        px(p, m[1] - 3, m[2], 7, 0.7, C.steel, 0.8, 5); px(p, m[1], m[2] - 3, 0.7, 7, C.steel, 0.8, 5)
    end

    local fig = r15(p, cx - 12, oy + 26, 10, 1)
    fig.highlight(nil)

    -- 3D-каркас: задняя грань (z 8) -> фигура (z 10) -> боковые грани и передняя (z 14)
    local tinted = {}
    local function part(gw, gh, z, alpha)
        local f = px(p, 0, 0, gw, gh, CYAN, alpha, z)
        table.insert(tinted, f)
        return f
    end
    local function rect(z, alpha)
        local e = { part(1, 1, z, alpha), part(1, 1, z, alpha), part(1, 1, z, alpha), part(1, 1, z, alpha) }
        return function(x, y, w, h)
            move(e[1], x, y); resize(e[1], w, 1)
            move(e[2], x, y + h - 1); resize(e[2], w, 1)
            move(e[3], x, y); resize(e[3], 1, h)
            move(e[4], x + w - 1, y); resize(e[4], 1, h)
        end
    end
    local backFill, frontFill = part(1, 1, 7, 0.1), part(1, 1, 13, 0.1)
    local backRect, frontRect = rect(8, 0.55), rect(15, 1)
    local STRIPS = 12
    local topFill, sideFill = {}, {}
    for i = 1, STRIPS do
        topFill[i] = part(1, 1, 12, 0.1)
        sideFill[i] = part(1, 1, 12, 0.1)
    end
    local edges = {}
    for i = 1, 4 do
        edges[i] = dotPool(p, 40, CYAN, 1, i == 4 and 8 or 14) -- 4-е ребро скрытое
        for _, d in ipairs(edges[i].dots) do
            table.insert(tinted, d)
        end
    end
    local corners = {}
    for i = 1, 8 do
        local z = i <= 4 and 16 or 9
        corners[i] = { px(p, 0, 0, 5, 1.6, C.glint, i <= 4 and 1 or 0.6, z), px(p, 0, 0, 1.6, 5, C.glint, i <= 4 and 1 or 0.6, z) }
    end

    px(p, 3, H - 10, W - 6, 9, C.bg, 0.94, 24)
    px(p, 3, H - 10, 1, 9, CYAN, 1, 25)
    local dimsText = label(p, 7, H - 9, W * 0.6 - 7, 7, "", C.glint, 26)
    local volText = label(p, W * 0.6, H - 9, W * 0.4 - 7, 7, "", C.ice, 26)
    volText.TextXAlignment = Enum.TextXAlignment.Right

    local cw, ch, cd
    local function toPixels(v, lo, hi)
        return lo + math.clamp(v / HITBOX_MAX, 0, 1) ^ 0.6 * (hi - lo)
    end

    table.insert(ctx.steps, function(dt, t, S)
        local hb = sub(S, "Hitbox")
        local uniform = pick(hb, 10, "Size", "HeadSize")
        local sx = pick(hb, uniform, "Width", "SizeX", "X")
        local sy = pick(hb, uniform, "Height", "SizeY", "Y")
        local sz = pick(hb, uniform, "Depth", "SizeZ", "Z")
        local trValue = num(hb.Transparency, 0.7)
        local tr = trValue > 1 and math.clamp(trValue / 100, 0, 1) or math.clamp(trValue, 0, 1)
        local color = typeof(hb.Color) == "Color3" and hb.Color or CYAN

        local tw, th, td = toPixels(sx, 12, 96), toPixels(sy, 16, 58), toPixels(sz, 5, 30)
        local k = damp(12, dt)
        cw, ch, cd = lerp(cw or tw, tw, k), lerp(ch or th, th, k), lerp(cd or td, td, k)

        local dx, dy = cd * 0.8, -cd * 0.45
        local fx, fy = cx - cw / 2 - dx / 2, mid - ch / 2 - dy / 2
        local bx, by = fx + dx, fy + dy
        frontRect(fx, fy, cw, ch); backRect(bx, by, cw, ch)

        local fill = (1 - tr) * 0.35
        move(frontFill, fx, fy); resize(frontFill, cw, ch)
        frontFill.BackgroundTransparency = 1 - fill * 0.55
        move(backFill, bx, by); resize(backFill, cw, ch)
        backFill.BackgroundTransparency = 1 - fill * 0.45
        for i = 1, STRIPS do
            local a = i / STRIPS
            move(topFill[i], fx + dx * a, fy + dy * a); resize(topFill[i], cw, -dy / STRIPS)
            topFill[i].BackgroundTransparency = 1 - fill
            move(sideFill[i], fx + cw + dx * (i - 1) / STRIPS, fy + dy * a); resize(sideFill[i], dx / STRIPS, ch)
            sideFill[i].BackgroundTransparency = 1 - fill * 0.75
        end

        local x2, y2 = fx + cw - 1, fy + ch - 1
        edges[1].line(fx, fy, bx, by)
        edges[2].line(x2, fy, x2 + dx, by)
        edges[3].line(x2, y2, x2 + dx, y2 + dy)
        edges[4].line(fx, y2, bx, y2 + dy)

        for _, f in ipairs(tinted) do f.BackgroundColor3 = color end

        for face, o in ipairs({ { fx, fy }, { bx, by } }) do
            for i, c in ipairs({ { 0, 0 }, { 1, 0 }, { 0, 1 }, { 1, 1 } }) do
                local pair = corners[(face - 1) * 4 + i]
                local x, y = o[1] + c[1] * cw, o[2] + c[2] * ch
                move(pair[1], x - c[1] * 5, y - c[2] * 1.6)
                move(pair[2], x - c[1] * 1.6, y - c[2] * 5)
            end
        end

        local my = math.clamp(fy, oy + 14, oy + 70) + math.sin(t * 2) * 0.4
        move(markers[1], scaleX[1] - 4, my)
        move(markers[2], scaleX[2] + 1, my)

        dimsText.Text = string.format("X %.1f  Y %.1f  Z %.1f", sx, sy, sz)
        volText.Text = string.format("VOL %d // T %.2f", math.floor(sx * sy * sz + 0.5), tr)
    end)
end

function Scenes.BuildHitbox(bannerFrame, state)
    return wideScene(bannerFrame, state, "HITBOX // SIZE LAB", buildHitbox)
end

---------------------------------------------------------------- 10. ORBIT
-- масштабы превью: значения настройки, дающие максимум на экране
local ORBIT_MAX_RADIUS, ORBIT_MAX_HEIGHT = 100, 200
local ORBIT_RAD_PER_SPEED = 0.025

local function buildOrbit(ctx, p, W, H)
    local oy = H - GH
    local cx, groundY = W / 2, oy + 74
    local rng = Random.new(53)

    for i = 0, 7 do px(p, 0, i * (oy + 56) / 8, W, (oy + 56) / 8 + 0.5, rgb(5 + i, 6 + i * 2, 10 + i * 3)) end
    for _ = 1, 40 do px(p, rng:NextNumber(0, W), rng:NextNumber(2, oy + 36), 0.8, 0.8, C.glint, rng:NextNumber(0.2, 0.7)) end
    local mx = W * 0.72 -- луна
    px(p, mx - 9, oy + 3, 28, 28, C.ice, 0.04)
    px(p, mx + 2, oy + 8, 8, 2, C.glint, 0.8); px(p, mx, oy + 10, 12, 10, C.glint, 0.8)
    px(p, mx + 2, oy + 20, 8, 2, C.glint, 0.8); px(p, mx + 3, oy + 12, 3, 3, C.ice, 0.9)

    bricks(p, 0, oy + 48, W, 16, C.stone3, C.line, 29) -- стена двора
    px(p, 0, oy + 47, W, 2, C.stone, 1)
    for x = 30, W - 30, 16 do
        px(p, x, oy + 42, 1, 6, C.iron, 1); px(p, x - 1, oy + 41, 3, 2, C.steel, 0.8)
    end

    local function column(x, top, alpha, z)
        px(p, x, top, 10, oy + 66 - top, C.stone3, alpha, z)
        px(p, x + 1, top, 1, oy + 66 - top, C.stone2, alpha, z)
        for _, i in ipairs({ 3, 6 }) do px(p, x + i, top + 2, 1, oy + 62 - top, C.bg, 0.7 * alpha, z) end
        px(p, x - 3, top - 3, 16, 3, C.stone, alpha, z); px(p, x - 1, top - 6, 12, 3, C.stone3, alpha, z)
        px(p, x - 3, top - 3, 16, 1, C.stone2, alpha, z)
        px(p, x - 3, oy + 66, 16, 3, C.stone, alpha, z)
    end
    column(34, oy + 30, 0.6, 2); column(W - 44, oy + 30, 0.6, 2)
    column(8, oy + 14, 1, 3); column(W - 18, oy + 14, 1, 3)
    candle(ctx, p, 25, oy + 66, 10, 4); candle(ctx, p, W - 27, oy + 66, 10, 4)

    -- каменная плитка с перспективой
    px(p, 0, oy + 63, W, H - oy - 63, C.bg2, 1, 4)
    local rows = { 63, 67, 72, 78, 86, 96 }
    for i = 1, #rows - 1 do
        local y, h = oy + rows[i], rows[i + 1] - rows[i]
        local tw = 14 + i * 5
        local x = -((i % 2) * tw / 2)
        while x < W do
            px(p, x + 0.6, y + 0.6, tw - 1.2, h - 1.2, C.stone3, rng:NextNumber(0.35, 0.85), 4)
            px(p, x + 0.6, y + 0.6, tw - 1.2, 0.6, C.stone2, 0.35, 4)
            x += tw
        end
    end

    local ring = {}
    for i = 1, 56 do ring[i] = px(p, 0, 0, 2, 1, C.ice, 0.8, 6) end
    local drop = {}
    for i = 1, 24 do drop[i] = px(p, 0, 0, 0.8, 1.6, CYAN, 0.6, 6) end
    local spot = px(p, 0, 0, 8, 2, CYAN, 0.45, 6)

    px(p, cx - 13, groundY - 2, 26, 3, C.black, 0.6, 7)
    local fig = r15(p, cx - 12, groundY - 52, 10, 1)
    fig.highlight(nil)

    local trail = {}
    for i = 1, 9 do trail[i] = px(p, 0, 0, 7 - i * 0.6, 7 - i * 0.6, CYAN, 0.45, 7) end

    local ghost = group(p, 0, 0, 16, 20, 14)
    local body = {}
    local function g(x, y, w, h, color, alpha)
        local f = px(ghost, x, y, w, h, color or C.ice, alpha or 0.85)
        table.insert(body, { f = f, a = alpha or 0.85 })
        return f
    end
    g(5, 0, 6, 2); g(3, 2, 10, 2); g(2, 4, 12, 8); g(1, 7, 14, 6)
    g(3, 2, 2, 6, C.glint, 0.9); g(12, 4, 2, 9, C.steel, 0.9)
    g(0, 9, 1, 4, C.ice, 0.5); g(15, 9, 1, 4, C.ice, 0.5)
    local hem = {}
    for i = 1, 4 do
        hem[i] = { top = g(1 + (i - 1) * 3.7, 13, 3, 3), tip = g(1.5 + (i - 1) * 3.7, 16, 1.5, 3, C.ice, 0.55) }
    end
    local eyes = group(ghost, 0, 0, 16, 20)
    local function eye(x)
        for _, d in ipairs({ { x - 1, 5, 5, 5, C.bg, 1 }, { x, 6, 3, 3, CYAN, 1 }, { x + 1, 6, 1, 1, C.glint, 1 } }) do
            local f = px(eyes, d[1], d[2], d[3], d[4], d[5], d[6])
            table.insert(body, { f = f, a = d[6] })
        end
    end
    eye(4); eye(10)

    px(p, 3, H - 10, W - 6, 9, C.bg, 0.94, 24)
    px(p, 3, H - 10, 1, 9, CYAN, 1, 25)
    local readout = label(p, 7, H - 9, W - 14, 7, "", C.glint, 26)

    local angle, cr, ch = 0.8, nil, nil
    local wasFront

    table.insert(ctx.steps, function(dt, t, S)
        local s = sub(S, "Strafe")
        local radius = pick(s, 10, "Radius", "OrbitRadius")
        local height = pick(s, 5, "Height", "OrbitHeight")
        local speed = pick(s, 10, "Speed", "OrbitSpeed")

        local maxRx = math.max(30, math.min(W / 2 - 34, 100))
        local tr = lerp(18, maxRx, math.clamp(radius / ORBIT_MAX_RADIUS, 0, 1))
        local th = math.clamp(height / ORBIT_MAX_HEIGHT, -0.4, 1) * 28
        local k = damp(10, dt)
        cr, ch = lerp(cr or tr, tr, k), lerp(ch or th, th, k)
        angle = (angle + dt * math.clamp(speed, -500, 500) * ORBIT_RAD_PER_SPEED) % (math.pi * 2)

        local rx, ry, alt = cr, math.min(cr * 0.24, 11), 22 + ch
        local function at(a)
            return cx + math.cos(a) * rx, groundY + math.sin(a) * ry, math.sin(a)
        end

        for i, d in ipairs(ring) do
            local x, y, depth = at(i / #ring * math.pi * 2)
            move(d, x - 1, y - 0.5)
            d.ZIndex = depth < 0 and 6 or 11
            d.BackgroundTransparency = depth < 0 and 0.6 or 0.15
        end

        local x, floor, depth = at(angle)
        local y = floor - alt + math.sin(t * 4) * 1.2
        local front = depth >= 0
        local dim = front and 1 or 0.55

        move(ghost, x - 8, y - 9)
        if front ~= wasFront then
            wasFront = front
            local z = front and 16 or 8
            ghost.ZIndex = z
            for _, o in ipairs(ghost:GetDescendants()) do
                if o:IsA("GuiObject") then o.ZIndex = z end
            end
            eyes.ZIndex = z
            for _, o in ipairs(eyes:GetDescendants()) do
                if o:IsA("GuiObject") then o.ZIndex = z + 1 end
            end
        end
        for _, b in ipairs(body) do b.f.BackgroundTransparency = 1 - b.a * dim end
        for i, h in ipairs(hem) do
            local wave = math.sin(t * 9 + i * 1.7) * 1.4
            resize(h.top, 3, 3 + wave * 0.6)
            move(h.tip, 1.5 + (i - 1) * 3.7 + wave * 0.5, 15.5 + wave)
        end
        local heading = -math.sin(angle) * (speed >= 0 and 1 or -1)
        move(eyes, speed == 0 and 0 or heading * 1.2, 0)

        local dir = speed >= 0 and 1 or -1
        for i, d in ipairs(trail) do
            local tx, tf, td = at(angle - dir * i * 0.13)
            local size = 7 - i * 0.6
            move(d, tx - size / 2, tf - alt + math.sin(t * 9 - i) * 1.2 - size / 2 + 2)
            d.Visible = speed ~= 0
            d.ZIndex = td < 0 and 7 or 15
            d.BackgroundTransparency = 1 - (0.45 - i * 0.045) * (td < 0 and 0.55 or 1)
        end

        move(spot, x - 4, floor - 1)
        spot.ZIndex = front and 11 or 6
        for i, d in ipairs(drop) do
            local dy = y + 11 + (i - 1) * 3.2
            d.Visible = dy < floor - 1
            move(d, x - 0.4, dy)
            d.ZIndex = front and 15 or 7
        end

        readout.Text = string.format("R %.1f  H %.1f  SPD %.1f // %s", radius, height, speed, front and "FRONT" or "BEHIND")
    end)
end

function Scenes.BuildOrbit(bannerFrame, state)
    return wideScene(bannerFrame, state, "ORBIT // TRAJECTORY LAB", buildOrbit)
end
return Scenes
end)()

local modules, loaded = {}, {}
local function import(name)
	if loaded[name] == nil then
		loaded[name] = modules[name]()
	end
	return loaded[name]
end

local unregisterControlHandle

local function registerControlHandle(tab, control)
	if type(tab) ~= "table" or type(control) ~= "table" then return end
	local registry = tab._controlRegistry
	if not registry then
		registry = {}
		tab._controlRegistry = registry
	end
	for _, existing in ipairs(registry) do
		if existing == control then return end
	end
	table.insert(registry, control)
	local instance = control.Instance
	if instance and instance.Destroying and not control._registryDestroyBound then
		control._registryDestroyBound = true
		instance.Destroying:Connect(function() unregisterControlHandle(tab, control) end)
	end
end

unregisterControlHandle = function(tab, control)
	local registry = type(tab) == "table" and tab._controlRegistry or nil
	if not registry then return end
	for index = #registry, 1, -1 do
		if registry[index] == control then table.remove(registry, index) end
	end
end

local function ensureControlHandle(tab, control)
	if type(control) ~= "table" then return control end
	if type(control.Get) ~= "function" then
		function control:Get() return control.Value end
	end
	if type(control.Set) ~= "function" then
		function control:Set(value, silent)
			if self ~= control then
				silent = value
				value = self
			end
			control.Value = value
			if not silent and control.Callback then control.Callback(value) end
		end
	end
	if type(control.GetValue) ~= "function" then
		function control:GetValue() return control:Get() end
	end
	if type(control.SetValue) ~= "function" then
		function control:SetValue(value, silent)
			if self ~= control then
				silent = value
				value = self
			end
			control:Set(value, silent)
		end
	end
	registerControlHandle(tab, control)
	return control
end

modules["GothicTabs"] = function()
--[[
    VAVILON-GUI // vavilon_tabs.lua
    Готические каменные плашки верхних вкладок. Только оформление и переключение.

    local bar = Tabs.new(topPanel)
    bar:AddTab("Hitbox", Icons.Hitbox, function()
        return Scenes.BuildHitbox(banner, Settings.Hitbox)  -- контроллер с .Destroy()
    end)
    bar:Select("Hitbox")
    bar:Destroy()

    icon может быть:
      * function(holder) — ваш рендер, рисует в holder 12x12
      * GuiObject — шаблон, будет склонирован
      * таблица из 12 строк, где "0", "." и пробел = пусто
]]

local Tabs = {}
Tabs.__index = Tabs

local hex = Color3.fromHex
local C = {
    bg = hex("#0B0C10"), bgHover = hex("#0E1016"), bgOn = hex("#12151E"), void = hex("#050507"),
    line = hex("#1F212B"), ice = hex("#9EB0CC"), glint = hex("#D6E4FF"), cyan = hex("#5CE1E6"),
}
local HEIGHT = 30

local function px(parent, position, size, color, z)
    local f = Instance.new("Frame")
    f.BorderSizePixel = 0
    f.Position = position
    f.Size = size
    f.BackgroundColor3 = color
    f.ZIndex = z
    f.Parent = parent
    return f
end

local function drawIcon(holder, icon)
    if type(icon) == "function" then
        icon(holder)
    elseif typeof(icon) == "Instance" then
        local copy = icon:Clone()
        copy.Position = UDim2.fromOffset(0, 0)
        copy.Parent = holder
    elseif type(icon) == "table" then
        for y, row in ipairs(icon) do
            for x = 1, #row do
                local ch = row:sub(x, x)
                if ch ~= "0" and ch ~= "." and ch ~= " " then
                    px(holder, UDim2.fromOffset(x - 1, y - 1), UDim2.fromOffset(1, 1), C.ice, holder.ZIndex)
                end
            end
        end
    end
end

-- перекрашиваются только пиксели, форма иконки не меняется
local function tint(holder, color)
    for _, o in ipairs(holder:GetDescendants()) do
        if o:IsA("ImageLabel") then
            o.ImageColor3 = color
        elseif o:IsA("GuiObject") and o.BackgroundTransparency < 1 then
            o.BackgroundColor3 = color
        end
    end
end

-- options.tintIcons = true: перекрашивать и ваши function/GuiObject иконки под состояние вкладки
function Tabs.new(parent, options)
    local list = Instance.new("ScrollingFrame")
    list.Name = "VavilonTabs"
    list.BackgroundColor3 = C.void
    list.BorderSizePixel = 0
    list.Active = true
    list.Size = UDim2.new(1, 0, 0, HEIGHT + 10)
    list.CanvasSize = UDim2.new()
    list.AutomaticCanvasSize = Enum.AutomaticSize.X
    list.ScrollingDirection = Enum.ScrollingDirection.X
    list.ScrollBarThickness = 2
    list.ScrollBarImageColor3 = C.ice
    list.ZIndex = parent.ZIndex + 1
    list.Parent = parent

    local layout = Instance.new("UIListLayout")
    layout.FillDirection = Enum.FillDirection.Horizontal
    layout.SortOrder = Enum.SortOrder.LayoutOrder
    layout.Padding = UDim.new(0, 4)
    layout.Parent = list

    local padding = Instance.new("UIPadding")
    padding.PaddingLeft = UDim.new(0, 4)
    padding.PaddingRight = UDim.new(0, 4)
    padding.PaddingTop = UDim.new(0, 3)
    padding.Parent = list

    local self = setmetatable({ root = list, tabs = {}, order = 0, conns = {}, alive = true,
        tintIcons = options and options.tintIcons == true }, Tabs)
    table.insert(self.conns, list.Destroying:Connect(function() self:Destroy() end))
    return self
end

function Tabs:_paint(tab)
    local on = self.active == tab
    local hover = tab.hover and not on
    local b = tab.button
    b.BackgroundColor3 = on and C.bgOn or (hover and C.bgHover or C.bg)
    tab.stroke.Color = on and C.ice or (hover and C.ice:Lerp(C.line, 0.55) or C.line)
    tab.bevel.BackgroundColor3 = on and C.glint or C.ice
    tab.bevel.BackgroundTransparency = on and 0 or (hover and 0.45 or 0.8)
    tab.base.BackgroundColor3 = on and C.ice or C.void
    tab.glowTop.Visible = on
    tab.glowBottom.Visible = on
    for _, n in ipairs(tab.notches) do n.Visible = on end
    local color = (on or hover) and C.glint or C.ice
    tab.text.TextColor3 = color
    if tab.tintable then tint(tab.icon, color) end
end

function Tabs:AddTab(name, icon, build)
    assert(self.alive, "Tabs destroyed")
    assert(not self.tabs[name], "duplicate tab: " .. name)
    self.order += 1
    local z = self.root.ZIndex + 1

    local b = Instance.new("TextButton")
    b.Name = name
    b.LayoutOrder = self.order
    b.AutomaticSize = Enum.AutomaticSize.X
    b.Size = UDim2.fromOffset(0, HEIGHT)
    b.BorderSizePixel = 0
    b.AutoButtonColor = false
    b.Active = true
    b.Text = ""
    b.ZIndex = z
    b.Parent = self.root

    -- контент задаёт ширину; декор со Scale лежит в отдельном слое и ширину не раздувает
    local content = Instance.new("Frame")
    content.BackgroundTransparency = 1
    content.AutomaticSize = Enum.AutomaticSize.X
    content.Size = UDim2.fromOffset(0, HEIGHT)
    content.ZIndex = z + 2
    content.Parent = b

    local holder = Instance.new("Frame")
    holder.BackgroundTransparency = 1
    holder.Position = UDim2.fromOffset(9, 9)
    holder.Size = UDim2.fromOffset(12, 12)
    holder.ZIndex = z + 3
    holder.Parent = content
    drawIcon(holder, icon)
    for _, o in ipairs(holder:GetDescendants()) do -- для ZIndexBehavior.Global
        if o:IsA("GuiObject") and o.ZIndex < z + 3 then o.ZIndex = z + 3 end
    end

    local text = Instance.new("TextLabel")
    text.BackgroundTransparency = 1
    text.Position = UDim2.fromOffset(27, 0)
    text.AutomaticSize = Enum.AutomaticSize.X
    text.Size = UDim2.fromOffset(0, HEIGHT)
    text.Font = Enum.Font.Code
    text.TextSize = 12
    text.TextXAlignment = Enum.TextXAlignment.Left
    text.Text = name
    text.ZIndex = z + 3
    text.Parent = content
    local pad = Instance.new("UIPadding")
    pad.PaddingRight = UDim.new(0, 10)
    pad.Parent = text

    local s = Instance.new("UIStroke")
    s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    s.Thickness = 1
    s.Parent = b

    local tab = { name = name, button = b, icon = holder, text = text, stroke = s, build = build, hover = false,
        tintable = type(icon) == "table" or self.tintIcons }

    -- ширина декора следует за контентом в пикселях
    local deco = Instance.new("Frame")
    deco.BackgroundTransparency = 1
    deco.Size = UDim2.fromOffset(0, HEIGHT)
    deco.ZIndex = z + 1
    deco.Parent = b

    local function full(y, h, color, dz)
        return px(deco, UDim2.new(0, 1, 0, y), UDim2.new(1, -2, 0, h), color, z + dz)
    end
    tab.bevel = full(1, 1, C.ice, 2)
    tab.base = full(HEIGHT - 3, 2, C.void, 2)
    tab.glowTop = full(2, 3, C.glint, 1)
    tab.glowTop.BackgroundTransparency = 0.82
    tab.glowBottom = full(HEIGHT - 6, 3, C.ice, 1)
    tab.glowBottom.BackgroundTransparency = 0.78

    -- каменные сколы
    for _, c in ipairs({ { 0, 4, 6, 3 }, { 1, -9, HEIGHT - 9, 4 } }) do
        local chip = px(deco, UDim2.new(c[1], c[2], 0, c[3]), UDim2.fromOffset(c[4], 1), C.ice, z + 1)
        chip.BackgroundTransparency = 0.82
    end

    tab.notches = {}
    for _, c in ipairs({ { 0, 0, 0, 0 }, { 1, -1, 0, 0 }, { 0, 0, 1, -1 }, { 1, -1, 1, -1 } }) do
        local sx, sy = c[1], c[3]
        table.insert(tab.notches, px(deco, UDim2.new(sx, sx == 1 and -5 or 0, sy, sy == 1 and -2 or 0), UDim2.fromOffset(5, 2), C.cyan, z + 4))
        table.insert(tab.notches, px(deco, UDim2.new(sx, sx == 1 and -2 or 0, sy, sy == 1 and -5 or 0), UDim2.fromOffset(2, 5), C.cyan, z + 4))
    end

    local function fit()
        deco.Size = UDim2.fromOffset(b.AbsoluteSize.X / self:_scale(), HEIGHT)
    end

    for _, c in ipairs({
        b:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit),
        b.MouseEnter:Connect(function() tab.hover = true; self:_paint(tab) end),
        b.MouseLeave:Connect(function() tab.hover = false; self:_paint(tab) end),
        b.Activated:Connect(function() self:Select(name) end),
    }) do
        table.insert(self.conns, c)
    end

    self.tabs[name] = tab
    fit()
    self:_paint(tab)
    return b
end

-- учитывает UIScale на предках, чтобы декор не "уезжал"
function Tabs:_scale()
    local scale, node = 1, self.root
    while node do
        local s = node:FindFirstChildOfClass("UIScale")
        if s then scale *= s.Scale end
        node = node.Parent
    end
    return math.max(scale, 0.01)
end

function Tabs:SetActive(name)
    local tab = self.tabs[name]
    if not self.alive or not tab then return end
    local previous = self.active
    self.active = tab
    if previous and previous ~= tab then self:_paint(previous) end
    self:_paint(tab)
end

function Tabs:_closeScene()
    local ctl = self.controller
    self.controller = nil
    if ctl and ctl.Destroy then ctl.Destroy() end -- отключает RenderStepped сцены
end

function Tabs:Select(name)
    local tab = self.tabs[name]
    if not self.alive or not tab or self.active == tab then return end
    local previous = self.active
    self:_closeScene()
    self.active = tab
    if previous then self:_paint(previous) end
    self:_paint(tab)
    if tab.build then self.controller = tab.build() end
end

-- вызвать при закрытии/сворачивании меню
function Tabs:Close()
    self:_closeScene()
    local previous = self.active
    self.active = nil
    if previous then self:_paint(previous) end
end

function Tabs:Destroy()
    if not self.alive then return end
    self.alive = false
    self:_closeScene()
    for _, c in ipairs(self.conns) do c:Disconnect() end
    table.clear(self.conns)
    table.clear(self.tabs)
    self.active = nil
    self.root:Destroy()
end

return Tabs
end

modules["Character"] = function()
--[[
	Character: the Reaper himself.
	  Back layer  (ZIndex 1)  hood and skull, shoulders and scythe, smoke, the moving eyes
	  Front layer (ZIndex 100)  the bone hand, five parts, on top of the window edge

	character:Pose(t) places everything for the moment t of the entrance (seconds). It keeps
	no state between calls, so the entrance can be reversed at any point without a jump.
	character:Animate(deltaTime) runs what lives on its own: gaze, breathing and smoke.

	Distances are in matrix cells unless a comment says otherwise.
]]

local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")

local Core = import("Core")
local PixelArt = import("PixelArt")
local Smoke = import("Smoke")
local Sprite = import("ReaperSprite")

local BACK_LAYER = 1
local FRONT_LAYER = 100

local HEADROOM = 6 -- free rows above the scythe for the breathing
local OVERLAP = 2 -- rows of the back layer that lie under the window edge

local HAND_LIFT = 26 -- raises the claws clear of the window edge
local FINGER_LIFT = 4 -- extra rows, so the fingers close after the palm

-- seconds
local RISE_START, RISE_TIME = 0.18, 0.95
local GRIP_START, GRIP_TIME = 0.98, 0.28
local FINGER_DELAY = 0.06
local EYES_START, EYES_TIME = 0.70, 0.35

local GLOW, GLOW_INHALED = 0.20, 0.34 -- opacity
local GLOW_STEP = 0.02
local EYE_SHIFT_X = 3 -- leaves a cell to the rim of the socket
local EYE_SHIFT_UP, EYE_SHIFT_DOWN = 1, 2
local EYE_REACH = 110 -- distance from the eyes to the cursor for the full shift
local EYE_SPEED = 11

local BREATH_TIME = 4.6 -- seconds for one breath
local INHALED, EXHALING, EXHALED = 0.36, 0.44, 0.84 -- shares of a breath
local HEAD_LAG = 0.03
local SHOULDER_RISE, HEAD_RISE = 2, 3
local SMOKE_FROM, SMOKE_TO = 0.45, 0.74
local SMOKE_GAP = 0.024 -- seconds between puffs

local FINGERS = { Pinky = 0, Ring = 1, Middle = 2, Index = 3 }

-- The eye, cell by cell: name, colour, x, y, width, height. The first two are its glow.
local EYE = {
	{ "Glow", "E", -2, 0, 10, 4 },
	{ "Glow", "E", -1, -1, 8, 6 },
	{ "Iris", "D", 1, 0, 4, 4 },
	{ "Iris", "E", 2, 0, 2, 4 },
	{ "Iris", "E", 0, 1, 6, 2 },
	{ "Pupil", "F", 2, 1, 2, 2 },
}

local Character = {}
Character.__index = Character

Character.Duration = GRIP_START + GRIP_TIME + 4 * FINGER_DELAY
Character.Columns = Sprite.Columns
Character.Rows = Sprite.EdgeRow + Sprite.HandReach

local function progress(t, start, duration)
	return math.clamp((t - start) / duration, 0, 1)
end

local function easeOutCubic(x)
	return 1 - (1 - x) ^ 3
end

local function easeInOutQuad(x)
	if x < 0.5 then
		return 2 * x * x
	end
	return 1 - (2 - 2 * x) ^ 2 / 2
end

local function easeInOutSine(x)
	return 0.5 - math.cos(math.pi * x) / 2
end

-- How full the chest is, 0 to 1, at a given share of the breath.
local function chest(phase)
	phase = phase % 1
	if phase < INHALED then
		return easeInOutSine(phase / INHALED)
	elseif phase < EXHALING then
		return 1
	elseif phase < EXHALED then
		return 1 - easeInOutSine((phase - EXHALING) / (EXHALED - EXHALING))
	end
	return 0
end

-- The meshes never change, so they are computed once per game session.
local meshCache

local function getMeshes()
	if not meshCache then
		meshCache = {
			Head = PixelArt.mesh(Sprite.Head, Sprite.HeadOrder),
			Torso = PixelArt.mesh(Sprite.Torso, Sprite.TorsoOrder),
			Hand = {},
		}
		for _, part in ipairs(Sprite.Hand) do
			meshCache.Hand[part.Name] = PixelArt.mesh(part.Pixels, Sprite.HandOrder)
		end
	end
	return meshCache
end

function Character.new(root)
	local self = setmetatable({
		_pixel = 0,
		_time = 0,
		_tracking = true,
		_enabled = true,
		_breathing = true,
		_smoking = true,
		_lookX = 0,
		_lookY = 0,
		_phase = 0,
		_depth = 1, -- 0 to 1, fades the breathing in and out
		_puffDelay = 0,
		_lit = 0,
		_eyeColor = Color3.fromRGB(158, 176, 204),
		_eyeAlarm = false,
		_eyeFlashUntil = 0,
		_eyeFlashColor = Color3.fromRGB(214, 228, 255),
		_currentEyeColor = Color3.fromRGB(158, 176, 204),
		_flames = {},
		_flameNext = 1,
		FrameCount = 0,
	}, Character)

	local colors = {}
	for key, hex in pairs(Sprite.Palette) do
		colors[key] = Color3.fromHex(hex)
	end
	local meshes = getMeshes()

	-- Cut off just under the window edge, so nothing shows below a folded window.
	self.Back = Core.new("Frame", {
		Name = "ReaperBody",
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		ZIndex = BACK_LAYER,
		Parent = root,
	})
	self._figure = Core.new("Frame", {
		Name = "Figure",
		BackgroundTransparency = 1,
		ZIndex = BACK_LAYER,
		Parent = self.Back,
	})
	self._head = self:_addSprite("Head", meshes.Head, colors, BACK_LAYER, self._figure)
	self._torso = self:_addSprite("Torso", meshes.Torso, colors, BACK_LAYER, self._figure)
	self._smoke = Smoke.new(self._figure, BACK_LAYER)
	self.FrameCount = self.FrameCount + self._smoke.FrameCount
	self:_createEyes(colors) -- after the smoke: the eyes shine through it
	self:_createFlames(root)

	self.Front = Core.new("Frame", {
		Name = "ReaperHand",
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		ZIndex = FRONT_LAYER,
		Parent = root,
	})
	self._hand = {}
	for _, part in ipairs(Sprite.Hand) do
		local sprite = self:_addSprite(part.Name, meshes.Hand[part.Name], colors, FRONT_LAYER, self.Front)
		sprite.Instance.Visible = true
		sprite.Instance.ZIndex = FRONT_LAYER
		for _, frame in ipairs(sprite.Frames) do
			frame.Visible = true
			frame.ZIndex = FRONT_LAYER
		end
		table.insert(self._hand, { sprite = sprite, row = part.FirstRow, finger = FINGERS[part.Name] })
	end
	return self
end

function Character:_addSprite(name, mesh, colors, layer, parent)
	local sprite = PixelArt.newSprite(mesh, colors, layer)
	sprite.Instance.Name = name
	sprite.Instance.Parent = parent
	self.FrameCount = self.FrameCount + #sprite.Frames
	return sprite
end

function Character:_createEyes(colors)
	self._face = Core.new("Frame", {
		Name = "Face",
		BackgroundTransparency = 1,
		ZIndex = BACK_LAYER,
		Parent = self._figure,
	})
	self._eyes = {}
	for _, socket in ipairs(Sprite.Eyes) do
		local clip = Core.new("Frame", {
			Name = "Socket",
			BackgroundTransparency = 1,
			ClipsDescendants = true,
			ZIndex = BACK_LAYER,
			Parent = self._face,
		})
		local iris = Core.new("Frame", {
			Name = "Eye",
			BackgroundTransparency = 1,
			ZIndex = BACK_LAYER,
			Parent = clip,
		})
		local frames = {}
		for index, cells in ipairs(EYE) do
			frames[index] = Core.new("Frame", {
				Name = cells[1],
				BackgroundColor3 = colors[cells[2]],
				BackgroundTransparency = 1,
				ZIndex = BACK_LAYER,
				Parent = iris,
			})
		end
		self.FrameCount = self.FrameCount + #frames
		table.insert(self._eyes, { socket = socket, clip = clip, iris = iris, frames = frames })
	end
end

local FLAME_COUNT = 16
local FLAME_LIFE = 0.35
local FLAME_ZINDEX = 50

function Character:_createFlames(root)
	self._flameLayer = Core.new("Frame", {
		Name = "EyeFlames",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = FLAME_ZINDEX,
		Parent = root,
	})
	for i = 1, FLAME_COUNT do
		local spark = Core.new("Frame", {
			Name = "Flame",
			BackgroundColor3 = Color3.fromRGB(214, 228, 255),
			BackgroundTransparency = 1,
			Visible = false,
			ZIndex = FLAME_ZINDEX,
			Parent = self._flameLayer,
		})
		table.insert(self._flames, { instance = spark, alive = false })
	end
	self.FrameCount = self.FrameCount + FLAME_COUNT
end

function Character:EmitFlame()
	if not self._flames or #self._flames == 0 or not self._flameLayer then return end
	if not self.Back.Visible or not self._flameLayer.Parent.Visible then return end
	local origin = self._flameLayer.AbsolutePosition
	local color = self._currentEyeColor or Color3.fromRGB(214, 228, 255)
	local countPerEye = 7
	for eyeIndex, eye in ipairs(self._eyes) do
		local eyePosition = eye.iris.AbsolutePosition
		local eyeSize = eye.iris.AbsoluteSize
		local centerX = eyePosition.X - origin.X + eyeSize.X / 2
		local centerY = eyePosition.Y - origin.Y + eyeSize.Y / 2
		local dirX = eyeIndex == 1 and -1 or 1
		for n = 1, countPerEye do
			local flame = self._flames[self._flameNext]
			self._flameNext = self._flameNext % FLAME_COUNT + 1
			flame.alive = true
			flame.age = 0
			flame.x = centerX + (math.random() - 0.5) * 8
			flame.y = centerY + (math.random() - 0.5) * 4
			flame.vx = dirX * (25 + math.random() * 35)
			flame.vy = -(55 + math.random() * 45)
			flame.size = math.random() < 0.5 and 4 or 5
			flame.instance.BackgroundColor3 = color
			flame.instance.BackgroundTransparency = 0
			flame.instance.Position = UDim2.fromOffset(Core.round(flame.x), Core.round(flame.y))
			flame.instance.Size = UDim2.fromOffset(flame.size, flame.size)
			flame.instance.Visible = true
		end
	end
end

function Character:_stepFlames(deltaTime)
	if not self._flameLayer then return end
	self._flameLayer.Visible = self.Back.Visible and self._flameLayer.Parent.Visible
	if #self._flames == 0 then return end
	for _, flame in ipairs(self._flames) do
		if flame.alive then
			flame.age = flame.age + deltaTime
			if flame.age >= FLAME_LIFE then
				flame.alive = false
				flame.instance.Visible = false
			else
				flame.x = flame.x + flame.vx * deltaTime
				flame.y = flame.y + flame.vy * deltaTime
				flame.vy = flame.vy + 120 * deltaTime
				local spent = flame.age / FLAME_LIFE
				flame.instance.Position = UDim2.fromOffset(
					Core.round(flame.x),
					Core.round(flame.y)
				)
				flame.instance.Size = UDim2.fromOffset(flame.size, flame.size)
				flame.instance.BackgroundTransparency = spent
			end
		end
	end
end

-- x is the left side of the matrix inside the root; the window edge is at y = 0.
function Character:Layout(x, pixel)
	self._x = x
	if self._pixel ~= pixel then
		self._pixel = pixel
		self._eyeX, self._breathOffset = nil, nil
		self._head:SetPixelSize(pixel)
		self._torso:SetPixelSize(pixel)
		self._smoke:SetPixelSize(pixel)
		for _, part in ipairs(self._hand) do
			part.sprite:SetPixelSize(pixel)
		end
		for _, eye in ipairs(self._eyes) do
			local socket = eye.socket
			eye.clip.Position = UDim2.fromOffset(Core.round(socket.Column * pixel), Core.round(socket.Row * pixel))
			eye.clip.Size = UDim2.fromOffset(Core.round(socket.Width * pixel), Core.round(socket.Height * pixel))
			for index, frame in ipairs(eye.frames) do
				local cells = EYE[index]
				local left, top = Core.round(cells[3] * pixel), Core.round(cells[4] * pixel)
				frame.Position = UDim2.fromOffset(left, top)
				frame.Size = UDim2.fromOffset(
					Core.round((cells[3] + cells[5]) * pixel) - left,
					Core.round((cells[4] + cells[6]) * pixel) - top
				)
			end
		end
	end
	local above = Core.round((Sprite.EdgeRow + HEADROOM) * pixel)
	self.Back.Position = UDim2.fromOffset(x, -above)
	self.Back.Size = UDim2.fromOffset(Core.round(Sprite.Columns * pixel), above + Core.round(OVERLAP * pixel))
	self:Pose(self._time)
	self:_placeEyes()
	self:_placeBreath()
end

---------------------------------------------------------------------------
-- Entrance

function Character:Pose(t)
	self._time = t
	local pixel = self._pixel
	local edge = Sprite.EdgeRow
	local depth = edge + OVERLAP + HEAD_RISE
	local sunk = (1 - easeOutCubic(progress(t, RISE_START, RISE_TIME))) * depth * pixel

	-- Until the grip begins the hand exists only above the edge, as if it came from behind.
	local top = (edge + OVERLAP) * pixel
	local below = t < GRIP_START and 0 or (HAND_LIFT + 2) * pixel
	self.Front.Position = UDim2.fromOffset(self._x, -Core.round(top))
	self.Front.Size = UDim2.fromOffset(Core.round(Sprite.HandColumns * pixel), Core.round(top + below))
	self.Front.ClipsDescendants = t < GRIP_START

	local palmLift = (1 - easeInOutQuad(progress(t, GRIP_START, GRIP_TIME))) * HAND_LIFT
	for _, part in ipairs(self._hand) do
		local lift = palmLift
		if part.finger then
			local start = GRIP_START + (part.finger + 1) * FINGER_DELAY
			lift = lift + (1 - easeInOutQuad(progress(t, start, GRIP_TIME))) * FINGER_LIFT
		end
		local y = (part.row - edge - lift) * pixel + sunk + top
		part.sprite.Instance.Position = UDim2.fromOffset(0, Core.round(y))
	end

	local visible = self._enabled and t > RISE_START
	self.Back.Visible = visible
	self.Front.Visible = visible
	if not visible then
		self._phase, self._puffDelay = 0, 0
		self._smoke:Clear()
		return
	end

	self._figure.Position = UDim2.fromOffset(0, Core.round(HEADROOM * pixel + sunk))
	self._lit = easeInOutQuad(progress(t, EYES_START, EYES_TIME))
	self:_paintEyes()
end

---------------------------------------------------------------------------
-- Eyes

function Character:_paintEyes()
	local full = self._breathing and chest(self._phase) * self._depth or 0
	local glow = Core.round((GLOW + (GLOW_INHALED - GLOW) * full) / GLOW_STEP) * GLOW_STEP
	local color = self._eyeColor or Color3.fromRGB(158, 176, 204)
	if self._eyeAlarm then
		local pulse = 0.5 + 0.5 * math.sin(os.clock() * 8)
		color = Core.mix(Color3.fromRGB(58, 10, 18), Color3.fromRGB(201, 74, 90), pulse)
	elseif os.clock() < (self._eyeFlashUntil or 0) then
		color = self._eyeFlashColor or Color3.fromRGB(214, 228, 255)
	end
	if glow == self._paintedGlow and self._lit == self._paintedLit and color == self._paintedColor then
		return
	end
	self._paintedGlow, self._paintedLit, self._paintedColor = glow, self._lit, color
	self._currentEyeColor = color
	for _, eye in ipairs(self._eyes) do
		for index, frame in ipairs(eye.frames) do
			if EYE[index][1] ~= "Pupil" then frame.BackgroundColor3 = color end
			frame.BackgroundTransparency = 1 - (EYE[index][1] == "Glow" and glow or 1) * self._lit
		end
	end
end

function Character:SetEyeColor(color)
	self._eyeColor = color or Color3.fromRGB(158, 176, 204)
	self._paintedColor = nil
	self:_paintEyes()
end

function Character:FlashEyes(color, duration)
	self._eyeFlashColor = color or Color3.fromRGB(214, 228, 255)
	self._eyeFlashUntil = os.clock() + (duration or 0.25)
	self._paintedColor = nil
	self:_paintEyes()
end

function Character:SetEyeAlarm(enabled)
	self._eyeAlarm = enabled == true
	self._paintedColor = nil
	self:_paintEyes()
end

-- Moves both eyes by the same amount, so they never cross or drift apart.
function Character:_placeEyes()
	local pixel = self._pixel
	local vertical = self._lookY < 0 and EYE_SHIFT_UP or EYE_SHIFT_DOWN
	local x = Core.round((Sprite.EyeRest.Column + self._lookX * EYE_SHIFT_X) * pixel)
	local y = Core.round((Sprite.EyeRest.Row + self._lookY * vertical) * pixel)
	if x == self._eyeX and y == self._eyeY then
		return
	end
	self._eyeX, self._eyeY = x, y
	for _, eye in ipairs(self._eyes) do
		eye.iris.Position = UDim2.fromOffset(x, y)
	end
end

function Character:_track(deltaTime)
	local goalX, goalY = 0, 0
	if self._tracking then
		-- GetMouseLocation counts from the screen corner, AbsolutePosition from below the top bar.
		local mouse = UserInputService:GetMouseLocation() - GuiService:GetGuiInset()
		local pixel = self._pixel
		local origin = self.Back.AbsolutePosition
		local deltaX = mouse.X - (origin.X + Sprite.SkullColumn * pixel)
		local deltaY = mouse.Y - (origin.Y + (HEADROOM + Sprite.EyeRow) * pixel)
		local distance = math.sqrt(deltaX * deltaX + deltaY * deltaY)
		if distance > 0 then
			local strength = math.min(1, distance / (EYE_REACH * pixel))
			goalX = deltaX / distance * strength
			goalY = deltaY / distance * strength
		end
	end
	local blend = 1 - math.exp(-EYE_SPEED * deltaTime)
	self._lookX = self._lookX + (goalX - self._lookX) * blend
	self._lookY = self._lookY + (goalY - self._lookY) * blend
	self:_placeEyes()
end

---------------------------------------------------------------------------
-- Breathing

-- The shoulders lift with the chest, the head follows a moment later and a little higher.
function Character:_placeBreath()
	local pixel = self._pixel
	local shoulders = Core.round(chest(self._phase) * SHOULDER_RISE * self._depth * pixel)
	local head = Core.round(chest(self._phase - HEAD_LAG) * HEAD_RISE * self._depth * pixel)
	if shoulders ~= self._shoulderOffset or self._breathOffset == nil then
		self._shoulderOffset = shoulders
		self._torso.Instance.Position = UDim2.fromOffset(0, -shoulders)
	end
	if head ~= self._breathOffset then
		self._breathOffset = head
		self._head.Instance.Position = UDim2.fromOffset(0, -head)
		self._face.Position = UDim2.fromOffset(0, -head)
	end
end

function Character:_breathe(deltaTime)
	local standing = self._time >= Character.Duration
	-- The first breath waits for the grip; one that has begun goes on while he sinks.
	if standing or self._phase > 0 then
		self._phase = (self._phase + deltaTime / BREATH_TIME) % 1
	end
	local goal = self._breathing and 1 or 0
	if self._depth ~= goal then
		local change = deltaTime / 0.6
		self._depth = goal > self._depth and math.min(1, self._depth + change) or math.max(0, self._depth - change)
	end
	self:_placeBreath()
	self:_paintEyes()

	local exhaling = self._phase >= SMOKE_FROM and self._phase < SMOKE_TO
	if standing and exhaling and self._smoking and self._breathing then
		self._puffDelay = self._puffDelay - deltaTime
		while self._puffDelay <= 0 do
			self._puffDelay = self._puffDelay + SMOKE_GAP
			local mouth = Sprite.Mouth
			local column = mouth.Column + (math.random() - 0.5) * mouth.Width
			self._smoke:Emit(column, mouth.Row - self._breathOffset / self._pixel)
		end
	end
	self._smoke:Step(deltaTime)
end

-- Animator callback, once per frame.
function Character:Animate(deltaTime)
	if self.Back.Visible then
		self:_track(deltaTime)
		self:_breathe(deltaTime)
	end
	self:_stepFlames(deltaTime)
end

---------------------------------------------------------------------------
-- Switches

function Character:SetTracking(enabled)
	self._tracking = enabled
end

function Character:SetBreathing(enabled)
	self._breathing = enabled
end

function Character:SetSmoke(enabled)
	self._smoking = enabled
end

function Character:SetEnabled(enabled)
	self._enabled = enabled
	self:Pose(self._time)
end

return Character
end

modules["Core"] = function()
--[[
	Core: the small tools every other module is built on.
	  Core.new     creates an instance from a property table (Parent is applied last)
	  Core.Maid    owns connections and callbacks, releases them all at once
	  Core.Loop    one RenderStepped connection shared by every animator
	  Core.drag    follows one pointer press until it is released
]]

local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Core = {}

---------------------------------------------------------------------------
-- Instances

local DEFAULTS = {
	Frame = { BorderSizePixel = 0 },
	TextLabel = { BorderSizePixel = 0, BackgroundTransparency = 1, Text = "" },
	TextButton = { BorderSizePixel = 0, AutoButtonColor = false, Text = "" },
	TextBox = { BorderSizePixel = 0, ClearTextOnFocus = false, Text = "" },
	ScrollingFrame = { BorderSizePixel = 0, BackgroundTransparency = 1 },
}

function Core.new(className, properties)
	local instance = Instance.new(className)
	for key, value in pairs(DEFAULTS[className] or {}) do
		instance[key] = value
	end
	for key, value in pairs(properties) do
		if key ~= "Parent" then
			instance[key] = value
		end
	end
	instance.Parent = properties.Parent
	return instance
end

function Core.padding(parent, left, top, right, bottom)
	return Core.new("UIPadding", {
		PaddingLeft = UDim.new(0, left),
		PaddingTop = UDim.new(0, top),
		PaddingRight = UDim.new(0, right or left),
		PaddingBottom = UDim.new(0, bottom or top),
		Parent = parent,
	})
end

function Core.list(parent, gap, direction)
	return Core.new("UIListLayout", {
		FillDirection = direction or Enum.FillDirection.Vertical,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, gap or 0),
		Parent = parent,
	})
end

---------------------------------------------------------------------------
-- Maid

local Maid = {}
Maid.__index = Maid

function Maid.new()
	return setmetatable({ _tasks = {} }, Maid)
end

-- Accepts a connection, a function or an instance.
function Maid:Give(item)
	table.insert(self._tasks, item)
	return item
end

function Maid:Clean()
	local tasks = self._tasks
	self._tasks = {}
	for index = #tasks, 1, -1 do
		local item = tasks[index]
		if type(item) == "function" then
			item()
		elseif typeof(item) == "RBXScriptConnection" then
			item:Disconnect()
		else
			item:Destroy()
		end
	end
end

Core.Maid = Maid

---------------------------------------------------------------------------
-- Loop: connected only while it is active and has something to animate

local Loop = {}
Loop.__index = Loop

function Loop.new()
	return setmetatable({ _entries = {}, _active = false, _connection = nil }, Loop)
end

function Loop:_sync()
	local needed = self._active and #self._entries > 0
	if needed and not self._connection then
		self._connection = RunService.RenderStepped:Connect(function(deltaTime)
			self:_step(deltaTime)
		end)
	elseif not needed and self._connection then
		self._connection:Disconnect()
		self._connection = nil
	end
end

function Loop:_step(deltaTime)
	-- _entries is replaced, never edited, so callbacks may add or remove animators freely
	for _, entry in ipairs(self._entries) do
		if entry.alive then
			entry.callback(deltaTime)
		end
	end
end

function Loop:Add(callback)
	local entry = { callback = callback, alive = true }
	local entries = {}
	for _, other in ipairs(self._entries) do
		table.insert(entries, other)
	end
	table.insert(entries, entry)
	self._entries = entries
	self:_sync()

	return function()
		if not entry.alive then
			return
		end
		entry.alive = false
		local remaining = {}
		for _, other in ipairs(self._entries) do
			if other ~= entry then
				table.insert(remaining, other)
			end
		end
		self._entries = remaining
		self:_sync()
	end
end

function Loop:SetActive(active)
	self._active = active
	self:_sync()
end

function Loop:Destroy()
	for _, entry in ipairs(self._entries) do
		entry.alive = false
	end
	self._entries = {}
	self:SetActive(false)
end

Core.Loop = Loop

---------------------------------------------------------------------------
-- Pointer helpers

function Core.isPress(input)
	return input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch
end

function Core.vector2(position)
	if typeof(position) == "Vector3" then return Vector2.new(position.X, position.Y) end
	return position
end

-- Calls onMove(position) while the press that started with `input` lasts.
-- Returns a function that ends the drag early.
function Core.drag(input, onMove, onEnd)
	local moved, ended
	local finished = false

	local function finish()
		if finished then
			return
		end
		finished = true
		moved:Disconnect()
		ended:Disconnect()
		if onEnd then
			onEnd()
		end
	end

	moved = UserInputService.InputChanged:Connect(function(changed)
		local isMouse = input.UserInputType == Enum.UserInputType.MouseButton1
			and changed.UserInputType == Enum.UserInputType.MouseMovement
		if isMouse or changed == input then
			onMove(Core.vector2(changed.Position))
		end
	end)
	ended = UserInputService.InputEnded:Connect(function(released)
		if released == input or (released.UserInputType == input.UserInputType
			and input.UserInputType == Enum.UserInputType.MouseButton1) then
			finish()
		end
	end)

	onMove(Core.vector2(input.Position))
	return finish
end

function Core.round(value)
	return math.floor(value + 0.5)
end

function Core.lerp(from, to, share)
	return from + (to - from) * share
end

function Core.mix(from, to, share)
	return Color3.new(Core.lerp(from.R, to.R, share), Core.lerp(from.G, to.G, share), Core.lerp(from.B, to.B, share))
end

return Core
end

modules["Icons"] = function()
--[[
	Icons: 9x9 one-colour pixel icons, drawn with the same mesher as the Reaper.
	Icons.new returns a transparent frame and the list of Frames to recolour.
]]

local Core = import("Core")
local PixelArt = import("PixelArt")

local Icons = {}

Icons.Shapes = {
	Skull = {
		"..#####..",
		".#######.",
		"#########",
		"#..###..#",
		"#..###..#",
		"####.####",
		".#######.",
		"..#.#.#..",
		"..#.#.#..",
	},
	Eye = {
		".........",
		"..#####..",
		".#.....#.",
		"#..###..#",
		"#..###..#",
		"#..###..#",
		".#.....#.",
		"..#####..",
		".........",
	},
	Moon = {
		"...####..",
		".####....",
		".###.....",
		"####.....",
		"####.....",
		"####....#",
		".####..##",
		".#######.",
		"...####..",
	},
	Sliders = {
		".#.......",
		"###.#####",
		".#.......",
		".....#...",
		"####.###.",
		".....#...",
		"..#......",
		"##.######",
		"..#......",
	},
	Scythe = {
		"..#####..",
		".#######.",
		"##...####",
		"......##.",
		".....##..",
		"....##...",
		"...##....",
		"..##.....",
		".##......",
	},
	Close = {
		"##.....##",
		"###...###",
		".###.###.",
		"..#####..",
		"...###...",
		"..#####..",
		".###.###.",
		"###...###",
		"##.....##",
	},
	Minus = {
		".........",
		".........",
		".........",
		".#######.",
		".#######.",
		".#######.",
		".........",
		".........",
		".........",
	},
	Plus = {
		".........",
		"...###...",
		"...###...",
		".#######.",
		".#######.",
		".#######.",
		"...###...",
		"...###...",
		".........",
	},
	Down = {
		".........",
		".........",
		"##.....##",
		"###...###",
		".###.###.",
		"..#####..",
		"...###...",
		"....#....",
		".........",
	},
}

function Icons.new(theme, name, pixel, token)
	local shape = Icons.Shapes[name]
	if not shape then
		error("Unknown icon: " .. tostring(name), 2)
	end
	local sprite = PixelArt.newSprite(PixelArt.mesh(shape, "#"), { ["#"] = theme:Color(token) }, 1)
	sprite:SetPixelSize(pixel)
	sprite.Instance.Name = name .. "Icon"
	sprite.Instance.Size = UDim2.fromOffset(9 * pixel, 9 * pixel)
	for _, frame in ipairs(sprite.Frames) do
		theme:Paint(frame, { BackgroundColor3 = token })
	end
	return sprite.Instance, sprite.Frames
end

function Icons.shift(theme, frames, token)
	for _, frame in ipairs(frames) do
		theme:Shift(frame, { BackgroundColor3 = token })
	end
end

-- A sprite centred in its parent.
function Icons.centered(theme, name, pixel, token, parent)
	local icon, frames = Icons.new(theme, name, pixel, token)
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Position = UDim2.fromScale(0.5, 0.5)
	icon.Parent = parent
	return icon, frames
end

return Icons
end

modules["Look"] = function()
--[[
	Look: the parts every surface of the interface is made of.
	  Look.fill      the face of a plate, drawn under everything else in its parent
	  Look.outline   a pixel border with stepped corners
	  Look.text      a label in one of the styles of Theme.Type
	  Look.entry     a text field
	  Look.states    tells a button when it is pointed at or pressed
]]

local Core = import("Core")
local Theme = import("Theme")

local Look = {}

local LINE_LAYER = 5

-- Reports "Idle", "Hover" or "Press" for a button. The connections die with the button.
function Look.states(button, onState)
	local inside = false
	button.MouseEnter:Connect(function()
		inside = true
		onState("Hover")
	end)
	button.MouseLeave:Connect(function()
		inside = false
		onState("Idle")
	end)
	button.InputBegan:Connect(function(input)
		if Core.isPress(input) then
			onState("Press")
		end
	end)
	button.InputEnded:Connect(function(input)
		if Core.isPress(input) then
			onState(inside and input.UserInputType ~= Enum.UserInputType.Touch and "Hover" or "Idle")
		end
	end)
end

function Look.fill(theme, parent, token, inset)
	inset = inset or 1
	local fill = Core.new("Frame", {
		Name = "Fill",
		Position = UDim2.fromOffset(inset, inset),
		Size = UDim2.new(1, -inset * 2, 1, -inset * 2),
		ZIndex = 0,
		Parent = parent,
	})
	return theme:Paint(fill, { BackgroundColor3 = token })
end

local Outline = {}
Outline.__index = Outline

--[[
	options.Token        colour of the lines
	options.Top, Bottom  other colours for the upper and the lower side
	options.Thickness    1 by default
	options.Inset        distance from the sides of the parent
	The parent must have no layout and no padding.
]]
function Look.outline(theme, parent, options)
	local t, inset = options.Thickness or 1, options.Inset or 0
	local corner, start = inset + t, inset + t * 2
	local side = options.Token
	local top, bottom = options.Top or side, options.Bottom or side
	local self = setmetatable({ _theme = theme, Frames = {} }, Outline)
	for _, line in ipairs({
		{ top, UDim2.new(0, start, 0, inset), UDim2.new(1, -start * 2, 0, t) },
		{ bottom, UDim2.new(0, start, 1, -inset - t), UDim2.new(1, -start * 2, 0, t) },
		{ side, UDim2.new(0, inset, 0, start), UDim2.new(0, t, 1, -start * 2) },
		{ side, UDim2.new(1, -inset - t, 0, start), UDim2.new(0, t, 1, -start * 2) },
		{ top, UDim2.new(0, corner, 0, corner), UDim2.fromOffset(t, t) },
		{ top, UDim2.new(1, -corner - t, 0, corner), UDim2.fromOffset(t, t) },
		{ bottom, UDim2.new(0, corner, 1, -corner - t), UDim2.fromOffset(t, t) },
		{ bottom, UDim2.new(1, -corner - t, 1, -corner - t), UDim2.fromOffset(t, t) },
	}) do
		local frame = Core.new("Frame", {
			Name = "Line",
			Position = line[2],
			Size = line[3],
			ZIndex = options.ZIndex or LINE_LAYER,
			Parent = parent,
		})
		theme:Paint(frame, { BackgroundColor3 = line[1] })
		table.insert(self.Frames, frame)
	end
	return self
end

function Outline:Shift(token, duration)
	for _, frame in ipairs(self.Frames) do
		self._theme:Shift(frame, { BackgroundColor3 = token }, duration)
	end
end

local function protectedText(parent)
	while parent do
		if parent.Name == "VavilonScene" then return true end
		if parent.GetAttribute and parent:GetAttribute("VavilonProtectedScene") then return true end
		parent = parent.Parent
	end
	return false
end

local function style(instance, kind, properties)
	local protected = protectedText(properties.Parent)
	local types = protected and Theme.Type or (Theme.UnifiedType or Theme.Type)
	for key, value in pairs(types[kind] or {}) do
		instance[key] = value
	end
	for key, value in pairs(properties) do
		if key ~= "Parent" then
			instance[key] = value
		end
	end
	if not protected then
		if kind ~= "Title" then
			instance.Font = Enum.Font.Code
			instance.TextSize = kind == "Heading" and 13 or (kind == "Small" and 11 or 12)
		end
		instance.TextScaled = false
		instance.TextTruncate = instance.TextWrapped and Enum.TextTruncate.None or Enum.TextTruncate.AtEnd
	end
end

function Look.text(theme, kind, properties, token)
	local label = Core.new("TextLabel", {
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	style(label, kind, properties)
	theme:Paint(label, { TextColor3 = token or "Text" })
	label.Parent = properties.Parent
	return label
end

function Look.entry(theme, properties, token, kind)
	local entry = Core.new("TextBox", {
		Name = "Entry",
		BackgroundTransparency = 1,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	style(entry, kind or "Label", properties)
	theme:Paint(entry, { TextColor3 = token or "Text", PlaceholderColor3 = "TextDim" })
	entry.Parent = properties.Parent
	return entry
end

return Look
end

modules["Motion"] = function()
--[[
	Motion: numbers that glide to their goal.
		local x = motion:Value(0, 18, function(now) frame.Position = ... end)
		x:To(120)     glides there; a new goal on the way keeps the speed, so nothing jerks
		x:Set(120)    jumps there
		x:Nudge(30)   pushes the value aside, it glides back to its goal
		x:Stop()      forgets it, for things that are about to be destroyed

	Every value is a critically damped spring: quick start, soft landing, no overshoot. The
	result does not depend on the frame rate, and nothing runs while every value rests.
	motion.Enabled = false turns all glides into jumps.
]]

local Core = import("Core")

local LONGEST_FRAME = 1 / 20
local PRECISION = 0.002

local Value = {}
Value.__index = Value

function Value:Set(goal)
	self.now, self.goal, self._speed = goal, goal, 0
	self._active, self._done = false, nil
	self._apply(goal)
end

-- onDone runs once, when the value has arrived. A newer call replaces it.
function Value:To(goal, onDone)
	self.goal = goal
	if not self._motion.Enabled or (self.now == goal and self._speed == 0) then
		self:Set(goal)
		if onDone then
			onDone()
		end
		return
	end
	self._done = onDone
	self._active = true
	self._motion:_list(self)
end

function Value:Nudge(distance)
	if self._motion.Enabled then
		self.now = self.now + distance
		self._apply(self.now)
		self:To(self.goal)
	end
end

function Value:Stop()
	self._active, self._done = false, nil
end

function Value:_advance(deltaTime)
	local rate = self._rate
	local distance = self.now - self.goal
	local pull = (self._speed + rate * distance) * deltaTime
	local decay = math.exp(-rate * deltaTime)
	self.now = self.goal + (distance + pull) * decay
	self._speed = (self._speed - rate * pull) * decay

	if math.abs(self.now - self.goal) < self._precision and math.abs(self._speed) < self._precision * rate then
		local done = self._done
		self._listed = false
		self:Set(self.goal)
		if done then
			done()
		end
		return false
	end
	self._apply(self.now)
	return true
end

local Motion = {}
Motion.__index = Motion

function Motion.new()
	local loop = Core.Loop.new()
	loop:SetActive(true)
	return setmetatable({ Enabled = true, _loop = loop, _moving = {} }, Motion)
end

-- rate: how quickly it follows; 10 is calm, 18 is brisk, 30 is almost at once.
-- precision: how close counts as arrived; about 0.2 for pixels.
function Motion:Value(start, rate, apply, precision)
	local value = setmetatable({
		now = start,
		goal = start,
		_speed = 0,
		_rate = rate,
		_precision = precision or PRECISION,
		_apply = apply,
		_motion = self,
		_active = false,
		_listed = false,
	}, Value)
	apply(start)
	return value
end

function Motion:_list(value)
	if value._listed then
		return
	end
	value._listed = true
	table.insert(self._moving, value)
	if not self._stop then
		self._stop = self._loop:Add(function(deltaTime)
			self:_step(math.min(deltaTime, LONGEST_FRAME))
		end)
	end
end

function Motion:_step(deltaTime)
	local current, kept = self._moving, {}
	self._moving = kept -- a callback may start more values, they join the new list
	for _, value in ipairs(current) do
		if not value._active then
			value._listed = false
		elseif value:_advance(deltaTime) then
			table.insert(kept, value)
		end
	end
	if #self._moving == 0 and self._stop then
		self._stop()
		self._stop = nil
	end
end

function Motion:Destroy()
	self._loop:Destroy()
	self._moving = {}
	self.Enabled = false
end

return Motion
end

modules["PixelArt"] = function()
--[[
	PixelArt: turns a character matrix into as few Frames as possible.

	Colours are painted one after another in `order`. A rectangle of an early colour may
	run underneath cells that a later colour will repaint, so it can stay large instead of
	being cut around every detail. The visible result is identical to the matrix.
]]

local Core = import("Core")

local PixelArt = {}

-- Returns a list of { x, y, width, height, key } in matrix cells, in paint order.
function PixelArt.mesh(rows, order)
	local rank = {}
	for index = 1, #order do
		rank[string.sub(order, index, index)] = index
	end

	local height, width = #rows, #rows[1]
	local grid, done = {}, {}
	local cells = {} -- for every level, the cells of that colour from the top left on
	for level = 1, #order do
		cells[level] = {}
	end
	for y = 1, height do
		grid[y], done[y] = {}, {}
		for x = 1, width do
			local key = string.sub(rows[y], x, x)
			if key == "." then
				grid[y][x] = 0
			else
				local level = rank[key] or error("Colour " .. key .. " is missing from the paint order")
				grid[y][x] = level
				table.insert(cells[level], { x, y })
			end
		end
	end

	local rectangles = {}

	-- Best rectangle that starts on row y and contains column x: grow it down row by row,
	-- narrowing the free span, and keep the size that settles the most new cells.
	local function place(x, y, level)
		local low, high = 1, width
		local bestCount, bestLeft, bestRight, bestBottom = 0, x, x, y
		local count, left, right = 0, width, 1

		local bottom = y
		while bottom <= height and grid[bottom][x] >= level do
			local row = grid[bottom]
			local spanLow, spanHigh = x, x
			while spanLow > low and row[spanLow - 1] >= level do
				spanLow = spanLow - 1
			end
			while spanHigh < high and row[spanHigh + 1] >= level do
				spanHigh = spanHigh + 1
			end

			local narrowed = spanLow > low or spanHigh < high
			low, high = spanLow, spanHigh
			local firstRow = bottom
			if narrowed then
				-- the span shrank, so earlier rows must be counted again
				count, left, right, firstRow = 0, width, 1, y
			end
			for cellY = firstRow, bottom do
				for cellX = low, high do
					if grid[cellY][cellX] == level and not done[cellY][cellX] then
						count = count + 1
						left = math.min(left, cellX)
						right = math.max(right, cellX)
					end
				end
			end
			if count > bestCount then
				bestCount, bestLeft, bestRight, bestBottom = count, left, right, bottom
			end
			bottom = bottom + 1
		end

		for cellY = y, bestBottom do
			for cellX = bestLeft, bestRight do
				if grid[cellY][cellX] == level then
					done[cellY][cellX] = true
				end
			end
		end
		table.insert(rectangles, {
			x = bestLeft - 1,
			y = y - 1,
			width = bestRight - bestLeft + 1,
			height = bestBottom - y + 1,
			key = string.sub(order, level, level),
		})
	end

	for level = 1, #order do
		for _, cell in ipairs(cells[level]) do
			if not done[cell[2]][cell[1]] then
				place(cell[1], cell[2], level)
			end
		end
	end
	return rectangles
end

-- Sprite: a transparent container with one Frame per rectangle.
local Sprite = {}
Sprite.__index = Sprite

-- colors maps a key to a Color3.
function PixelArt.newSprite(rectangles, colors, zIndex)
	local container = Core.new("Frame", { Name = "Pixels", BackgroundTransparency = 1, ZIndex = zIndex })
	local frames = {}
	-- Equal ZIndex siblings are drawn in the order they were added, which is the paint order.
	for index, rectangle in ipairs(rectangles) do
		frames[index] = Core.new("Frame", {
			Name = "Pixel",
			BackgroundColor3 = colors[rectangle.key],
			ZIndex = zIndex,
			Parent = container,
		})
	end
	return setmetatable({ Instance = container, Frames = frames, _rectangles = rectangles, _pixel = 0 }, Sprite)
end

-- pixel may be fractional. Both edges of a rectangle are rounded to whole screen pixels, so
-- neighbours always meet on the same line and no seams open between them.
function Sprite:SetPixelSize(pixel)
	if self._pixel == pixel then
		return
	end
	self._pixel = pixel
	for index, rectangle in ipairs(self._rectangles) do
		local frame = self.Frames[index]
		local left, top = Core.round(rectangle.x * pixel), Core.round(rectangle.y * pixel)
		local right = Core.round((rectangle.x + rectangle.width) * pixel)
		local bottom = Core.round((rectangle.y + rectangle.height) * pixel)
		frame.Position = UDim2.fromOffset(left, top)
		frame.Size = UDim2.fromOffset(right - left, bottom - top)
	end
end

return PixelArt
end

modules["ReaperSprite"] = function()
--[[
	ReaperSprite: pixel data only, no logic.

	One character is one logical pixel: "." is empty, anything else is a key of Palette. A small
	letter repeats the character before it: "4a" is "44", "4b" is "444", up to "4z", 27 times.
	Head and Torso share one 232x136 grid and are drawn on top of each other, Torso in front.
	They are separate so they can move by different amounts when the Reaper breathes; each
	continues a little beneath the other, so no gap opens between them. The last 8 rows lie
	below the window edge for the same reason. The hand uses the same grid, cut into parts so
	that each finger can settle on the edge on its own.
]]

local ReaperSprite = {}

ReaperSprite.Columns = 232
ReaperSprite.Rows = 136
ReaperSprite.EdgeRow = 128 -- number of rows above the window edge
ReaperSprite.SkullColumn = 97.5
ReaperSprite.EyeRow = 80
ReaperSprite.Mouth = { Column = 97.5, Row = 107, Width = 18 }

-- The part of the hand that hangs over the window: columns [HandLeft, HandRight), rows below the edge.
ReaperSprite.HandLeft = 17
ReaperSprite.HandRight = 57
ReaperSprite.HandReach = 24

ReaperSprite.Palette = {
	["0"] = "#020204",
	["1"] = "#07070B",
	["2"] = "#0D0E14",
	["3"] = "#12131B",
	["4"] = "#181924",
	["5"] = "#26242E",
	["6"] = "#2F2D39",
	["7"] = "#3B3847",
	["8"] = "#545063",
	["9"] = "#726D82",
	["A"] = "#908BA0",
	["B"] = "#383C4D",
	["C"] = "#565C73",
	["D"] = "#7A8298",
	["E"] = "#A8B8D0",
	["F"] = "#F2F6FF",
}

-- Colours are painted in this order; see PixelArt.mesh for why the order matters.
ReaperSprite.HeadOrder = "2314507689A"
ReaperSprite.TorsoOrder = "42365DB7EC81F"
ReaperSprite.HandOrder = "089A5746D2C"

ReaperSprite.Head = {
	".z.z.z.z.z.z.z.z.o",
	".z.z.z.z.z.z.z.z.o",
	".z.z.z.z.z.z.z.z.o",
	".z.z.z.z.z.z.z.z.o",
	".z.z.z.z.z.z.z.z.o",
	".z.z.z.z.z.z.z.z.o",
	".z.z.z.z.z.z.z.z.o",
	".z.z.z.z.z.z.z.z.o",
	".z.z.z.z.z.z.z.z.o",
	".z.z.z.z.z.z.z.z.o",
	".z.z.z.z.z.z.z.z.o",
	".z.z.z.z.z.z.z.z.o",
	".z.z.z.z.z.z.z.z.o",
	".z.z.z.z.z.z.z.z.o",
	".z.z.z.z.z.z.z.z.o",
	".z.z.z.z.z.z.z.z.o",
	".z.z.z.z.z.z.z.z.o",
	".z.z.z.z.z.z.z.z.o",
	".z.z.z.z.z.z.z.z.o",
	".z.z.z.z.z.z.z.z.o",
	".z.z.z.z.z.z.z.z.o",
	".z.z.z.z.z.z.z.z.o",
	".z.z.z.z.z.z.z.z.o",
	".z.z.z.z.z.z.z.z.o",
	".z.z.z.z.z.z.z.z.o",
	".z.z.z.z.z.z.z.z.o",
	".z.z.z.z.z.z.z.z.o",
	".z.z.z.m3e.z.z.z.z.v",
	".z.z.z.k3k.z.z.z.z.r",
	".z.z.z.h2a3n.z.z.z.z.p",
	".z.z.z.e2d3d4c3f.z.z.z.z.o",
	".z.z.z.c2d3f4c3h.z.z.z.z.m",
	".z.z.z.b2b3g4g3a2a3c.z.z.z.z.l",
	".z.z.z.2b3d4m32b3d.z.z.z.z.j",
	".z.z.z2c3d4o3a2b3a2.z.z.z.z.i",
	".z.z.y2a3c4v2f.z.z.z.z.g",
	".z.z.w2c3a4x2g.z.z.z.z.f",
	".z.z.v3f4l5a4j3b2d.z.z.z.z.e",
	".z.z.u23f4k5c4i3b2e.z.z.z.z.d",
	".z.z.t2c3d4k5c4i3b2f.z.z.z.z.c",
	".z.z.s2d3d4k5c4l3a2e.z.z.z.z.b",
	".z.z.s2b3c4n5d4k3a2e.z.z.z.z.b",
	".z.z.r2c3c4n5d4l32f.z.z.z.z.a",
	".z.z.q2c3c4m5f4h3a4b3b2d.z.z.z.z.",
	".z.z.p32c3a4o5f4h3b4a3b2d3.z.z.z.z",
	".z.z.p32b3b4n5g4i3g2c3.z.z.z.z",
	".z.z.o3a2b3b4n5g4d3b4a3g2c3a.z.z.z.y",
	".z.z.o3a2a3e4l5g4d3l2c3a.z.z.z.y",
	".z.z.n3a2b3e4l5b6b5b4c3n2b3a.z.z.z.x",
	".z.z.n3a2b3e4j5d6b5b4c3n2b3a.z.z.z.x",
	".z.z.m3a2b3d4l5d6b5b4c3n2c3a.z.z.z.w",
	".z.z.m3a2b3d4i5n4c3m2d3.z.z.z.w",
	".z.z.m32c32a4k5g3e54c3n2c3.z.z.z.w",
	".z.z.l3a2f4k5c3d1e4d3m2c32.z.z.z.v",
	".z.z.l232f4k5c3d1e4d3n2d.z.z.z.v",
	".z.z.l2e14n0o4b3n2d.z.z.z.v",
	".z.z.l2e14m0q4a3j4a3a2e.z.z.z.u",
	".z.z.l2f4d5c4c0s43d4a3c4a32f.z.z.z.u",
	".z.z.k32f4c5d4b0g3f0f3d4a3c4a32f.z.z.z.u",
	".z.z.k32e4c5a2a5a3a0e34j2b0b3a53g4a2f.z.z.z.u",
	".z.z.k32e4c50a25a0d3c4c5d4d30b35a23e4a202e.z.z.z.t",
	".z.z.k32c124b5a0a250d3c4a5i4b3a0b5a203g02c3a.z.z.z.t",
	".z.z.j3a2c14c5a0f3c5a4a5m3b015203g012b3a.z.z.z.t",
	".z.z.j3a2a0a24c5b0d3a5f7h4b5b3b0c3g202d.z.z.z.t",
	".z.z.j3a2a0a4d5a0d3b5c7m5f30c4b3c202d.z.z.z.t",
	".z.z.i3a2c4e530b24c5c7o5d3b0b4a3c412d.z.z.z.t",
	".z.z.i3a2c4f0c245f7r5b3b0b43c412d.z.z.z.t",
	".z.z.i3a2c4c540a342b5d7t5b4d0a3c42f.z.z.z.s",
	".z.z.h3a2d4b5a20a34c5d7q6b5b4d0a3c4a2e.z.z.z.s",
	".z.z.h3a2d4b5a0b354a6a7u6c75d40b3534a2e.z.z.z.s",
	".z.z.h3a2c4c510b3546a7a8c7p8c75d40b3534a2f.z.z.z.r",
	".z.z.g3b2c4b520b367e8c7b57j8f5d40c354a2f.z.z.z.r",
	".z.z.g3a2d4b520b6a7e8b9a8a76b7b6c89a8d58a7a460b354a2g.z.z.z.q",
	".z.z.f3b2c4d0b2678a9a878c9d6a7b6a89c8c68d7610a354a2g.z.z.z.q",
	".z.z.f3b2c4d0b467a6a78a7b8b9b76a76a79b8c767b5b7640b24a3a2e.z.z.z.q",
	".z.z.f3a2c4e0b462a1c6b78b9b86a76a89b8a7b6720b5b410a24a3a2f.z.z.z.p",
	".z.z.e3b2c4b5a0b4a61k8d5a6b898b1k3b0b4b3a2e.z.z.z.p",
	".z.z.e3c2b4b5a0b4a1e0e1b7b4a64a5781b0e1d2b0b4c32f.z.z.z.o",
	".z.z.d3d2b4b50b24a1b0j1a5a2d571a0h1c0720b4c32g.z.z.z.n",
	".z.z.d3a2c3a4b50b2471b0j1b2b6a2a1b0j1a0730b4b3a2g.z.z.z.n",
	".z.z.c3a2d3a4c0b3481b0j1b2576b21b0j1a08420b4a3a2g.z.z.z.n",
	".z.z.c3a2d3a4b0c3481b0j1b458a9641b0j1a38420c43b2g.z.z.z.m",
	".z.z.b3a2e34c0c34751c0h1a5a7A897541a0h1c48420c43b2g.z.z.z.m",
	".z.z.b3a2a3d4b0d3478021d0a1d45a7A9a854a1d0a1f7a430c4c2h.z.z.z.l",
	".z.z.b32b3b4d0b423458323a1f217a5a9A9a865b121f2303743a0c154a3a2f.z.z.z.l",
	".z.z.a2d3b4b0d4a3458723a2c0a2a57c9897865a6a1a0a2f8a453b0b5a3b2a1a2c.z.z.z.k",
	".z.z.a2c3c4b0d4a6c8a41a2d687e0106a5a68a52d1a49a75b430b153b2a1a2c.z.z.z.k",
	".z.z.a2c3c4b0d246c89c6b9b878a7a10b17675a8b6c9c7a865420b154b321a2c.z.z.z.k",
	".z.z.a2d3a4b0f2468a67a5a8Ab87b8a670d7675a7bAc67d86420f4a32a1a2b1b.z.z.z.h",
	".z.z.a2d3a4b0f246a8b6a8a7g690a10c7f6a7d8a76a420f4a3a21a2b1c.z.z.z.g",
	".z.z.a2d3a4a0h4b7a68b752b7e0a1a0b7e2a5a7a8a7b43a20f4b321a2b1c3.z.z.z.f",
	".z.z.a2d34b0h24a5a7b6b5a248a7810a1210a187b5245b7b5a4a30h4b321a2b1c3a.z.z.z.e",
	".z.z.b2c34b0h24c7a5f47b810a1210b867a5a45g4a30h4b321a2a1c3a.z.z.z.f",
	".z.x3a1b2c34a0k15a4a1a2b5b78781c21b0867a5a3c1a4c10i4b321a2a1b3c.z.z.z.e",
	".z.x3a1b2c34a0s2b5a78782c721a2867a53c0q4b321a2a1b3c1.z.z.z.d",
	".z.y21b2c34a0s14b5787a80a8950a87c535a0s4a321a21a2a3b1c.z.z.z.b",
	".z.y21c2b34a0m20f645787a8768686787c5350c40a30l4a321a21a2a3a.z.z.z.g",
	".z.y21c3c4a0m23b0c65a78e6b87b87a5350c42b0l4a32c132a3a.z.z.z.g",
	".z.z2a3e4a0n3b0c5b78e7678b78757450c43a0n432c3a231a.z.z.z.g",
	".z.z2a3e4a0n34520b5a7a8b98b69a7978757450c54a0n432a3b2a31a.z.z.z.g",
	".z.z2a3d4b0n34520b4a7a87898b79a798b5a4a0b25420n432a3b2a1b.z.z.z.g",
	".z.z.23d4c0m34520b2a53878b9a7a878c2a4a0b25420n3a2a3d1b.z.z.z.g",
	".z.z.23a1b34b0m4a540b4a5b4a85787657a5c4b0b5a40n3a2a3d1b.z.z.z.h",
	".z.z.2b1b34b0m34560b26a78395d674354875a10b5a40n3a2a3c1c.z.z.z.h",
	".z.z.a2a1b3d0l4a5640b368a69479748a4784874a10a354a20m3a203b1d.z.z.z.h",
	".z.z.a2a1b2a3b0l454642141a8749389859a75847a0a40a354540l3a2a03a1b.z.z.z.k",
	".z.z.a2a1b2a3b0l454653a42a4a06089849a7150352542a754540l3a0b3a1b.z.z.z.k",
	".z.z.b2d0a3b0a2b0f354674c60d194a7a20d5a124754540l3a0b31b.z.z.z.l",
	".z.z.b2d0a3b0a2b0f14b75c61530i14a25d74a50i20a3b0b1b.z.z.z.m",
	".z.z.b2d0a3b0a2c0f25475c417a26b70c637a235b7a43a0f2c0a30d1b.z.z.z.m",
	".z.z.c2c0a1a3a0a2b0g2457a47a47a486a75847a37a4a5b75420g2b0a230d1a.z.z.z.n",
	".z.z.c2c1c3c2c10f357a645454a84a7286a7246a456b520g2b0b2a0d1.z.z.z.o",
	".z.z.d2a1d3c2c10g36b5a75476a12a3a4a756a456b30h2a30a30f.z.z.z.p",
	".z.z.d2a1c3d2d0h36b5787a6a85b684756a56b30i2a3c0f.z.z.z.p",
	".z.z.e2a1a3g2b0i2675457576a7b6a45a745b40h2a3d0f.z.z.z.q",
	".z.z.e2b3h232c0g47a457576a7b6a46c75a0h2b3b0g.z.z.z.r",
	".z.z.f2a3d1c23b2a0g157g8b7g3a0h2a43a0h.z.z.z.r",
	".z.z.f2b3c1c2a3b2a0f1a57a8d9b87d5a30i4b30h.z.z.z.s",
	".z.z.g2a3a1e2c34b0h7a8d9b87d50i34b20d20b.z.z.z.t",
	".z.z.h2b1b2e0a4b0i58k7a30g23c0e2a0b.z.z.z.t",
	".z.z.h2b1b2d10b4a0i257b5d7c0i23a0f2a0b.z.z.z.u",
	".z.z.i1d2d10d2b0h4b2d4b0j20f2b0b.z.z.z.v",
	".z.z.i1c2f0z0i2b0e2a0d.z.z.z.v",
	".z.z.j1a2i0z0g2b0d20d2.z.z.z.w",
	".z.z.k2d1b2b0z0m2b0d.z.z.z.x",
	".z.z.l2b1d0z0o2b0c.z.z.z.y",
	".z.z.l2b1d0z0v.z.z.z.y",
	".z.z.m2a1d0z0u.z.z.z.z",
	".z.z.m1c0z0x.z.z.z.z",
	".z.z.m1c0z0x.z.z.z.z",
	".z.z.m1c0z0x.z.z.z.z",
	".z.z.m1c0z0x.z.z.z.z",
	".z.z.m1c0z0x.z.z.z.z",
	".z.z.m1c0z0x.z.z.z.z",
	".z.z.m1c0z0x.z.z.z.z",
	".z.z.m1c0z0x.z.z.z.z",
}

ReaperSprite.Torso = {
	".z.z.z.z.z.z.z.z.o",
	".z.z.z.z.z.z.z.z.o",
	".z.z.z.z.z.z.j2b.z.z.a",
	".z.z.z.z.z.z.j28a2b.z.y",
	".z.z.z.z.z.z.i28b6a2.z.y",
	".z.z.z.z.z.z.i28a6b2.z.y",
	".z.z.z.z.z.z.f4a8c6b2.z.y",
	".z.z.z.z.z.z.f4DEbD6b.z.z",
	".z.z.z.z.z.z.f4aEbDaBa.z.z",
	".z.z.z.z.z.z.f4Da4DbBa4a.z.x",
	".z.z.z.z.z.z.f4DaCB4aBa4.z.y",
	".z.z.z.z.z.z.f4DCaBb4b.z.y",
	".z.z.z.z.z.z.e4DaC4Bb4a.z.z",
	".z.z.z.z.z.z.e4DC4F4Ba4.z.z.",
	".z.z.z.z.z.z.d4DaC4F4Ba4b.z.y",
	".z.z.z.z.z.z.d4DaCBc4Da4b.z.w",
	".z.z.z.z.z.z.d4DCaBc4CaDb4b.z.t",
	".z.z.z.z.z.z.b4Da4CBd4CcDb4b.z.r",
	".z.z.z.z.z.z.b4DEb4aB4aBCdBaDa4b.z.p",
	".z.z.z.z.z.z.b4aEbDaB4aBCdBcDa4b.z.n",
	".z.z.z.z.z.z.b4Da4aDaBa4BcCdBbDa4a.z.m",
	".z.z.z.z.z.z.b4DCaBa4Ba4BcChDb4a.z.k",
	".z.z.z.z.z.z.a4DaCaBc4bBbCjDa4a.z.j",
	".z.z.z.z.z.z.a4Da4aBb41CaBdCbBdCbDa4a.z.h",
	".z.z.z.z.z.z.a4DC4F4Ba417bBmCaDC4a.z.g",
	".z.z.z.z.z.z.4DaC4F4Ba41Da7cBlCaDa4a.z.e",
	".z.z.z.z.z.z.4DaCB4Ba41De7bBfCgD4a.z.d",
	".z.z.z.z.z.z4aDCaBc41EaDeBgCgDa4a.z.c",
	".z.z.z.z.z.y4aEDCBc41aEdDeBfCh4a.z.b",
	".z.z.z.z.z.y4DE4aBc41EhDd7aBdCfDa4.z.a",
	".z.z.z.z.z.x4DaEaDa4Ba41.aEa.aEdDc7bBcCgD4.z.",
	".z.z.z.z.z.zDEaDbB4a1.eEfCc7BdCfDa4.z",
	".z.z.z.z.z.z.1aDaBb4.gEfDbCa7aBcCdDb4.y",
	".z.z.z.z.z.z.1615aB4a.jEfCb7BdCaBaCaD4a.x",
	".z.z.z.z.z.z.161a531.oEcDCb7aBbCbBc4a.w",
	".z.z.z.z.z.z16b1531.pEdCb7BcCbBbD4a.v",
	".z.z.z.z.z.z16b1a31.qEbDaCaDbBfCDa4.v",
	".z.z.z.z.z.z1a5b13.uEDeBfCaDa4.u",
	".z.z.z.z.z.y1615b1a.vEbDbBfCbDa4.t",
	".z.z.z.z.z.y16a153a1.wEcDcBdCbD4a.s",
	".z.z.z.z.z.y16a153a.yEdDaB7BbCbDa4.s",
	".z.z.z.z.z.x16c131.zFaDEaDa7aBbCaBDa4.r",
	".z.z.z.z.z.x186b131.z.aFDEaDa7BcCBaD4a.q",
	".z.z.z.z.z.x186b1a.z.cFDEbDBfDa4.q",
	".z.z.z.z.z.w18a6b41.z.dFaEaDBhD4.p",
	".z.z.z.z.z.w18a6a4a1.z.eFaEDcBeD4a.o",
	".z.z.z.z.z.w186b41.z.gFaEaDaBdCDa4.o",
	".z.z.z.z.z.v18a6b41.z.jEbCBcCaD4a.n",
	".z.z.z.z.z.v18a6a4a1.z.jFEaCaBbCbD4.n",
	".z.z.z.z.z.v186b41.z.kFaEDCBcCaD4a.m",
	".z.z.z.z.z.u18a56a41.z.lFaDCaBcCaD4.m",
	".z.z.z.z.z.u18a5a4a1.z.mFaECDBbCaD4a.l",
	".z.z.z.z.z.u185b41.z.oFEbBcCaD4.l",
	".z.z.z.z.z.t18a2a541.z.pEbBdCD4a.k",
	".z.z.z.z.z.t1852a541.z.qEaDaBbCDa4.k",
	".z.z.z.z.z.t1852a51.z.sFDaBcCD4.k",
	".z.z.z.z.z.s18a5a241.z.sFaEBcCDa4.j",
	".z.z.z.z.z.s18a754a1.z.tFEDaBbCD4.j",
	".z.z.z.z.z.s187a641.z.wDaBbCD4a.i",
	".z.z.z.z.z.r18a76a41.z.xEDBaCDa4.i",
	".z.z.z.z.z.r17b64a1.z.xEDBaCaD4.i",
	".z.z.z.z.z.r17b641.z.yFDaBaCD4a.h",
	".z.z.z.z.z.q187b641.z.yFaDBaCBD4.h",
	".z.z.z.z.z.q187b4a1.z.zFDCBbD4.h",
	".z.z.z.z.z.q17c41.z.z.aDCBbD4a.g",
	".z.z.z.z.z.p187c41.z.z.aDbBaDa4.g",
	".z.z.z.z.z.p187564a1.z.z.bEDBbD4.g",
	".z.z.z.z.z.p175a641.z.z.cEaDBaD4.g",
	".z.z.z.z.z.o1875a641.z.z.dEDBaDa4.f",
	".z.z.z.z.z.o1875a4a1.z.z.dEaDBaD4.f",
	".z.z.z.z.z.o1875a41.z.z.fEaBaD4.f",
	".z.z.z.z.z.n18a6b41.z.z.fEaDBD4.f",
	".z.z.z.z.z.n18a6b41.z.z.gDaBDa4.e",
	".z.z.z.z.z.n17a6a4a1.z.z.iBaD4.e",
	".z.z.z.z.z.m17b6a41.z.z.jDBD4.e",
	".z.z.z.z.z.m17b6a41.z.z.jDBD4.e",
	".z.z.z.z.z.m17b64a1.z.z.jEBD4.e",
	".z.z.z.z.z.l17b6a41.z.z.kEDb4.d",
	".z.z.z.z.z.l187a6a41.z.z.lEDa4.d",
	".z.z.z.z.z.l187a64a1.z.z.lE7D4.d",
	".z.z.z.z.z.k187a6a41.z.z.mEDa4.d",
	".z.z.z.z.z.k187a6a41.z.z.nED4.d",
	".z.z.z.z.z.k187a54a1.z.z.nED4.d",
	".z.z.z.z.z.j18a5b41.z.z.oEa4a.c",
	".z.z.z.z.z.j18a5b41.z.z.pED4.c",
	".z.z.z.z.z.j1852a541.z.z.pED4.c",
	".z.z.z.z.z.i18a52a51.z.z.qEa4.c",
	".z.z.z.z.z.i18a52a41.z.z.rE4.c",
	".z.z.z.z.z.i18a564a1.z.z.rE4.c",
	".z.z.z.z.z.c4.c18a75641.z.z.sE4.c",
	".z.z.z.z.z.c4b.a18a76a41.z.z.tE.c",
	".z.y4c.z.z.z.4c.17b64a1.z.z.tE.c",
	".z.x4d.z.z.z.4c17c641.z.z.uE.c",
	".z.w4e.z.z.z.4c17c641.z.z.vE.b",
	".z.v4c24b.z.z.z4c17c4a1.z.z.vE.b",
	".z.u4a64a2a4a.z.z.z4b187c41.z.z.z.",
	".z.n6b4e6a42a4a.z.z.z4b187c414a.z.z.y",
	".z.m6c4b1a46a42a4b.z.z.y4b185a64a14b.z.z.x",
	".z.k6b4e1b6a42a4b.z.z.x4b18a5a6414d.z.z.w",
	".z.h6a46a4b6a4a1b464a24b.z.z.x2b18a76a414e.z.z.v",
	".z.d6b46a4e6b41b46a42a4b.z.z.w2b187a64a14b14c.z.z.t",
	".z.6f4d5a4b6a4a1a46a42a4b.z.z.t1a2c8a76a414b1a4e.z.z.r",
	".w6d4g24a5a2a46c1b6b2b4a.z.z.t1a2c8a76a414b1a4h6a.z.z.m",
	".y4j2a45b24a6b41a6b2b4b.z.z.r1b2c87a64a14a1a4b6a4f6a.z.z.k",
	".z.a4g2b5b2a46b41b6a2c4a.z.z.q1c2b8a76a414b1a4b6a2a454d6a.z.z.i",
	".z.4i2a5c24b6b1a6c2a4a.z.z.q1b2c8a76a414b1a4a6b25b4f6a.z.z.g",
	".z.b3c4d25c2a4a6b1b6b2b4a.z.z.o1c2c87a64a14a1a4b6a2a5b4i6a.z.z.d",
	".z3f4e2a5a2c6c1a6b2b4a.z.z.n1d2b8a7a6414a1b4a6b2a5b4k6a.z.z.b",
	".x6a3b5b34f2a5b2c6a1b46b2a4a.z.z.l1d2c8a7a6414a1a4a6b2a5c2a4k6a.z.z.",
	".w6a3a5d3a4e2a5b2c6c146b2a4a.z.z.l1d2c87b41e4a6b2a5c2a4m6b.z.x",
	".v6a5e3c1b3a1a4b5a2b6c1a6b2a4b.z.z.j1e2a1787b41d4a6a2b5c2b4i.z.z.d",
	".t6a5e3a1f3b4d5a2a6d1a46b2a4.z.z.i1e2a61787b41d46b2a5c2a35j6a.z.z.b",
	".r56a5d3a1f3d4e5a2c6a1a46b2a4a.z.z.h1e2a61785a4a1b4a6c2a5c2a3f5c36b.z.z.a",
	".q65e3a1f3b5c4f5a2b6b1a6c24a.z.z.g1f6a17a5b41c46c2a5b2c3a1b3a5c3b6b.z.z",
	".o6b5b3b1f3a5f4g5a2a6c1a6b2b5.z.z.e1f6b1752a541b4a6b25d24c3b1b3a5c3a6b.z.y",
	".n565d3a1e3a5d3a1b3b4i6b1a6a2b5a.z.z.d1f6b1752a541b46b2a5c2a4c3b1e5d3a6b.z.w",
	".l6a5d31e3c5c3a1d3e54g6a1a46a2a5.z.z.c1e6c18752a51b6d25c24e5a3a1d3b5b3a6b.z.v",
	".k6b5c3a1e3a5c3b1d3f54g6b146a2b5.z.z.a1f6b4187a64a14a6c2a5b2a4e5c1d3b5d3a6a.z.u",
	".j16a5c3a1d3b5c3b1b3i4i6b4a6a2a5.z.z.a1e6c4187a64a146c2a5b4c3b135e3a1b3b5c3a6a.z.t",
	".i5e3b1d3b5a3d1c3m1a4c6c4a6a2b.z.z1f6c18a76a41a46a2b5b4d3a1b3a5c3a1d3a5c36c.z.r",
	".h65d3b1e3a5b3d1b3o1b4a6c416b2b.z.x1e6b4a1a8a76a416c2a5b4f3a1b35c3a1e3a5c36c.z.q",
	".g165c3a1d3c5b3d1c3o1b4d6a1a6b2a5.z.v1f6b4a1a87a64a16b425b4g3a1b3b5b3c1b3b5c36c.z.p",
	".f6b5a3c1c3d5a3e1b3q1c4c6a1a6a2a5.z.v1d6b4c18a76a416c4a5a4a3i1b3b5b3b1c3b5b3b6b.z.o",
	".f6a5b3b1c3d5b3e1b3q1c4e61a4a24a.z.t1e6b4a1418a76a416a4b5a4b3i1b3b5b3c1c3a5b3b6c.z.n",
	".e6a5b3c1b3e5a3e1b3r1e4c6a1a4d.z.r1f6b41c87a64a16a4e3l1a3b5b3d1c3c5a3b6a1.z.m",
	".d1635b3b1b3e5a3f1b3s1e4c6a14d.z.r1c4f1b8a76a4164g3l1b3c5a3d1b3c5a3c61a.z.l",
	".d1635a3c1b3e5a3f1a3t1i4h.z.p1c4f1c8a76a4164e3n1b3c5a3e1b3h631.z.l",
	".c3i1a3f53z3d1l4a1a4a.z.n1c4g1c7b641a4f3o1a3l1a3l.z.k",
	".c3z3x1r.z.n14l17c6414f3z3s.z.k",
	".c3z3x1r.z.n14l17b6a414f3z3s.z.k",
	".c3z3x1r.z.n14l187a6414g3z3s.z.k",
	".c3z3x1r.z.n14k18a76a414g3z3s.z.k",
	".c3z3x1r.z.n14k18a764a14g3z3s.z.k",
	".c3z3x1r.z.n14k187a6414h3z3s.z.k",
	".c3z3x1r.z.n14j18a7a6414h3z3s.z.k",
	".c3z3x1r.z.n14j18a7a4a14h3z3s.z.k",
}

-- Hand parts are cropped to the first HandColumns columns; FirstRow is a zero-based matrix row.
ReaperSprite.HandColumns = 76
ReaperSprite.Hand = {
	{ Name = "Palm", FirstRow = 118, Pixels = {
		".z.d57.f6a45.z.c",
		".z.d5a.g040.z.c",
		".z.d5a.g0c.h6.s",
		".x4.e40.g0c.i86.q",
		".x4.e0a4.g0c.i8a9a8.m",
		".x0.e0b.g0d.h78b798.k",
		".w0a.f0a.g0e.h7a.789a7a.h",
		".w0a.f0b.f0f.j7a8a9a8.6.e",
		".w0a.f0b.g0e.k6a7c5.7.d",
	} },
	{ Name = "Pinky", FirstRow = 118, Pixels = {
		".t46a4.z.w",
		".t8987a.z.v",
		".t5a7a.z.w",
		".r28A97.z.x",
		".r689a75.z.w",
		".r68987.z.x",
		".r79a7a.z.x",
		".r79a75.z.x",
		".r9b7.z.y",
		".q59a8.z.z",
		".p09b0.z.z",
		".p09a80.z.z",
		".r6a.z.z.",
		".q898.z.z.",
		".q9b7.z.z",
		".q78a7.z.z",
		".q5787.z.z",
		".r7984.z.y",
		".r5987.z.y",
		".r5987.z.y",
		".s9a8.z.y",
		".r58b6.z.x",
		".s7c4.z.w",
		".t7b5.z.w",
		".t6a4.z.x",
		".u26a.z.w",
		".v6a4.z.v",
		".v46a.z.v",
	} },
	{ Name = "Ring", FirstRow = 115, Pixels = {
		".z26a4.z.q",
		".z7Aa97.z.p",
		".y59b87.z.p",
		".y7c8a.z.p",
		".y78aAa9.z.p",
		".y79Aa98.z.p",
		".y78Aa8a.z.p",
		".y589A86.z.p",
		".z79A96.z.p",
		".z79A96.z.p",
		".z79A96.z.p",
		".z79A96.z.p",
		".z68Aa8.z.p",
		".y06Ab90.z.o",
		".y08A8a90.z.o",
		".z8a5a7.z.p",
		".z.8a9a.z.p",
		".z.8Ab8.z.o",
		".z689b6.z.o",
		".z.789a6.z.o",
		".z.789a6.z.o",
		".z.a79a7.z.o",
		".z.a4897.z.o",
		".z.b8986.z.n",
		".z.b89a6.z.n",
		".z.b89a8.z.n",
		".z.b7898.z.n",
		".z.b75b.z.n",
		".z.c57b.z.m",
		".z.c57b2.z.l",
		".z.d746a.z.l",
		".z.d464a.z.l",
		".z.e6a4.z.l",
		".z.e6a.z.m",
		".z.fD.z.m",
		".z.fC.z.m",
	} },
	{ Name = "Middle", FirstRow = 113, Pixels = {
		".z.g5Aa94.z.h",
		".z.g9Aa98.z.h",
		".z.f78d7.z.g",
		".z.f7a89aA8.z.g",
		".z.f58aAb9.z.g",
		".z.g8a9A9a.z.g",
		".z.g7a9A9a5.z.f",
		".z.g5789A9.z.g",
		".z.h789A9.z.g",
		".z.h289A96.z.f",
		".z.i78Aa8.z.f",
		".z.i58Aa9.z.f",
		".z.i28Aa97.z.e",
		".z.j8Ac.z.e",
		".z.j9A9b.z.e",
		".z.i08a5a780.z.c",
		".z.j079A80.z.d",
		".z.k9Ab9.z.d",
		".z.k9Ab8.z.d",
		".z.k8c7.z.d",
		".z.k789a7.z.d",
		".z.k589a7.z.d",
		".z.l89a7.z.d",
		".z.l79a8.z.d",
		".z.l79a8.z.d",
		".z.l79a8.z.d",
		".z.l79b4.z.c",
		".z.l89b7.z.c",
		".z.l687b.z.c",
		".z.l6a7b.z.c",
		".z.l78987.z.c",
		".z.l7b87.z.c",
		".z.l6a457.z.c",
		".z.l6b5a.z.c",
		".z.n87.z.d",
		".z.n87.z.d",
		".z.nDa.z.d",
		".z.nCD.z.d",
		".z.nCa.z.d",
	} },
	{ Name = "Index", FirstRow = 113, Pixels = {
		".z.p59A84.z",
		".z.o89c84.y",
		".z.p8789A8.y",
		".z.p79Ab96.x",
		".z.p789Aa96.x",
		".z.q7a9Aa94.w",
		".z.q6b9Aa82.v",
		".z.r6b9Aa847.t",
		".z.s6a8Ab957.s",
		".z.t68Ab9847.r",
		".z.u8985a745.r",
		".z.u7a58984.s",
		".z.v79Ab7.s",
		".z.v79c8.s",
		".z.w89b6.s",
		".z.w09b0.s",
		".z.w089a0.s",
		".z.x89a.t",
		".z.x89a.t",
		".z.x79a7.s",
		".z.w589b5.r",
		".z.w58a9a7.r",
		".z.w5c75.r",
		".z.w259a7.s",
		".z.w478b.s",
		".z.w67a6a.s",
		".z.w6a464.s",
		".z.w6c.t",
		".z.wDCDa.t",
		".z.yDa.t",
		".z.yDa.t",
		".z.yC.u",
	} },
}

-- Eye sockets in matrix cells: the area the glowing iris (6x4 cells) moves in, and its place at rest.
ReaperSprite.Eyes = {
	{ Column = 79, Row = 76, Width = 14, Height = 9 },
	{ Column = 102, Row = 76, Width = 14, Height = 9 },
}
ReaperSprite.EyeRest = { Column = 4, Row = 2 }
local function unpackRows(rows)
	for index, row in ipairs(rows) do
		rows[index] = string.gsub(row, "([%.%dA-F])(%l)", function(key, count)
			return string.rep(key, string.byte(count) - 95)
		end)
	end
end

unpackRows(ReaperSprite.Head)
unpackRows(ReaperSprite.Torso)
for _, part in ipairs(ReaperSprite.Hand) do
	unpackRows(part.Pixels)
end

return ReaperSprite
end

modules["Row"] = function()
--[[
	Row: one line of a card, the ground every control is built on. A row has no plate of its
	own; pointing at it lights a small blade on the left and moves the name towards the control.
]]

local Core = import("Core")
local Look = import("Look")

local Row = {}

Row.Height = 28
local STEP = 7 -- how far the name moves

--[[
	options.Name     text on the left
	options.Height   Row.Height by default; the name stays in the first Row.Height pixels
	options.Reserve  width kept free on the right for the control itself
	options.Class    "TextButton" by default; "Frame" for rows that only show something
]]
function Row.new(section, options)
	local window = section.Window
	local theme = window.Theme
	local height = options.Height or Row.Height
	local row = Core.new(options.Class or "TextButton", {
		Name = options.Name or "Row",
		BackgroundTransparency = 1,
		LayoutOrder = section:_nextOrder(),
		Size = UDim2.new(1, 0, 0, height),
	})
	local label = Look.text(theme, "Label", {
		Name = "Label",
		Text = options.Name or "",
		Size = UDim2.new(1, -(options.Reserve or 0) - STEP, 0, height),
		Parent = row,
	})

	if row:IsA("TextButton") then
		local blade = Core.new("Frame", {
			Name = "Blade",
			AnchorPoint = Vector2.new(0, 0.5),
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(-2, height / 2),
			Parent = row,
		})
		theme:Paint(blade, { BackgroundColor3 = "Accent" })
		local lit = window.Motion:Value(0, 22, function(share)
			label.Position = UDim2.fromOffset(Core.round(share * STEP), 0)
			blade.Size = UDim2.fromOffset(2, Core.round(share * 16))
			blade.BackgroundTransparency = 1 - share
		end, 0.02)
		Look.states(row, function(state)
			lit:To(state == "Idle" and 0 or 1)
		end)
		if section.Tab and section.Tab._registerDemoCleanup then
			section.Tab:_registerDemoCleanup(function() lit:Stop() end)
		end
	end
	row.Parent = section.List
	return row, label
end

--[[
	Turns a table of parts into a control:
	  control:Get()                  current value
	  control:Set(value, silent)     changes it, calls the callback unless silent
	  control:SetDisabled(flag)      dims the row and blocks the input
]]
function Row.control(section, row, options, methods)
	local control = { Instance = row }
	local theme = section.Window.Theme
	local shade

	function control:Get()
		control.Value = methods.get()
		return control.Value
	end

	function control:Set(value, silent)
		if self ~= control then
			silent = value
			value = self
		end
		methods.set(value)
		control.Value = methods.get()
		if not silent then
			control:_fire()
		end
	end

	function control:GetValue()
		return control:Get()
	end

	function control:SetValue(value, silent)
		if self ~= control then
			silent = value
			value = self
		end
		control:Set(value, silent)
	end

	function control:_fire()
		control.Value = methods.get()
		if options.Callback then
			task.spawn(options.Callback, control.Value)
		end
	end

	function control:SetDisabled(disabled)
		if self ~= control then disabled = self end
		if disabled and not shade then
			shade = Core.new("TextButton", {
				Name = "Shade",
				BackgroundTransparency = 0.35,
				Size = UDim2.fromScale(1, 1),
				ZIndex = 20,
			})
			theme:Paint(shade, { BackgroundColor3 = "Card" })
			shade.Parent = row
		elseif not disabled and shade then
			theme:Release(shade)
			shade:Destroy()
			shade = nil
		end
	end

	control.Value = methods.get()
	registerControlHandle(section.Tab, control)
	if options.Disabled then
		control:SetDisabled(true)
	end
	return control
end

return Row
end

modules["Scene"] = function()
--[[
	Scene: a living pixel picture at the top of a page. It is drawn in cells of 3x3 pixels with
	the colours of the Reaper, and moves only while it can be seen.

		tab:AddScene({ Rows = 48, Build = function(scene) ... end })

	Build may set
		scene.Step(deltaTime, time)    every frame
		scene.Layout(columns)          when the width changes; columns is a number of cells
		scene:OnDrag(onStart, onMove)  makes the picture draggable, onMove(cells from the press)

	scene.Left, scene.Middle and scene.Right are the origins to draw from: x = 0 is the left side,
	the middle and the right side of the picture, whatever its width. Middle lies under the others.
]]

local Core = import("Core")
local Look = import("Look")
local PixelArt = import("PixelArt")
local Palette = import("ReaperSprite").Palette

local CELL = 3
local RIM = 4
local ROOM = 100 -- a page that has less than this left for its cards shows no picture

local Scene = {}
Scene.__index = Scene

Scene.Cell = CELL
Scene.Colors = {}
for key, hex in pairs(Palette) do
	Scene.Colors[key] = Color3.fromHex(hex)
end

function Scene.new(tab, options)
	local theme = tab.Window.Theme
	local height = options.Rows * CELL + RIM * 2
	local self = setmetatable({
		Tab = tab,
		Window = tab.Window,
		Rows = options.Rows,
		Columns = 0,
		Height = height,
		_time = 0,
	}, Scene)

	self.Instance = Core.new("Frame", {
		Name = "Scene",
		BackgroundTransparency = 1,
		LayoutOrder = 1,
		Size = UDim2.new(1, 0, 0, height),
		Parent = tab._content,
	})
	Look.fill(theme, self.Instance, "Pit", 2)
	Look.outline(theme, self.Instance, { Token = "Edge", Top = "EdgeLit", Thickness = 2 })
	self.Instance:SetAttribute("VavilonProtectedScene", true)
	self.Stage = Core.new("Frame", {
		Name = "Stage",
		BackgroundColor3 = Scene.Colors["1"],
		ClipsDescendants = true,
		Position = UDim2.fromOffset(RIM, RIM),
		Size = UDim2.new(1, -RIM * 2, 1, -RIM * 2),
		Parent = self.Instance,
	})
	self.Stage:SetAttribute("VavilonProtectedScene", true)
	for name, origin in pairs({ Middle = { 0.5, 1 }, Left = { 0, 2 }, Right = { 1, 2 } }) do
		self[name] = self:Group(self.Stage, origin[2])
		self[name].Position = UDim2.fromScale(origin[1], 0)
	end
	options.Build(self)
	return self
end

---------------------------------------------------------------------------
-- Drawing

-- An invisible frame that carries a part of the picture.
function Scene:Group(parent, layer)
	return Core.new("Frame", { Name = "Group", BackgroundTransparency = 1, ZIndex = layer or 1, Parent = parent })
end

-- color: a key of the palette or a Color3. Later parts lie on top of earlier ones.
function Scene:Rect(parent, x, y, width, height, color, layer)
	local frame = Core.new("Frame", {
		Name = "Cells",
		BackgroundColor3 = Scene.Colors[color] or color,
		ZIndex = layer or 1,
		Parent = parent,
	})
	self:Put(frame, x, y, width, height)
	return frame
end

function Scene:Put(frame, x, y, width, height)
	local left, top = Core.round(x * CELL), Core.round(y * CELL)
	frame.Position = UDim2.fromOffset(left, top)
	if width then
		frame.Size = UDim2.fromOffset(Core.round((x + width) * CELL) - left, Core.round((y + height) * CELL) - top)
	end
end

-- rows: strings of palette keys, "." is empty. x, y: the left upper cell.
function Scene:Sprite(parent, rows, x, y, layer)
	local order, seen = "", {}
	for _, row in ipairs(rows) do
		for key in string.gmatch(row, "[^%.]") do
			if not seen[key] then
				seen[key] = true
				order = order .. key
			end
		end
	end
	return self:Shapes(parent, PixelArt.mesh(rows, order), x, y, layer)
end

-- rectangles: { x, y, width, height, key } in cells. Used for outlines that are computed.
function Scene:Shapes(parent, rectangles, x, y, layer)
	local sprite = PixelArt.newSprite(rectangles, Scene.Colors, layer or 1)
	sprite:SetPixelSize(CELL)
	sprite.Instance.Position = UDim2.fromOffset(Core.round((x or 0) * CELL), Core.round((y or 0) * CELL))
	sprite.Instance.Parent = parent
	return sprite
end

-- A filled circle as a list for Shapes, its middle is at 0, 0.
function Scene.disc(radius, key)
	local rectangles = {}
	for y = -radius, radius - 1 do
		local half = Core.round(math.sqrt(radius * radius - (y + 0.5) * (y + 0.5)))
		local last = rectangles[#rectangles]
		if last and last.x == -half then
			last.height = last.height + 1
		elseif half > 0 then
			table.insert(rectangles, { x = -half, y = y, width = half * 2, height = 1, key = key })
		end
	end
	return rectangles
end

-- The same "random" number from 0 to 1 for the same index and salt: stars, moss, dust.
function Scene.scatter(index, salt)
	return math.sin(index * 12.9898 + salt * 78.233) * 43758.5453 % 1
end

-- A line of hills from column `from` to `to`: height(x) is its upper side, `floor` the lower one.
function Scene.ridge(from, to, floor, key, height)
	local rectangles = {}
	for x = from, to - 1 do
		local top = Core.round(height(x))
		local last = rectangles[#rectangles]
		if last and last.y == top then
			last.width = last.width + 1
		else
			table.insert(rectangles, { x = x, y = top, width = 1, height = floor - top, key = key })
		end
	end
	return rectangles
end

-- x, y are pixels from the corner of the picture that `side` names: "Left" or "Right".
function Scene:Text(kind, side, x, y, width, token)
	local right = side == "Right"
	return Look.text(self.Window.Theme, kind, {
		AnchorPoint = Vector2.new(right and 1 or 0, 0),
		Position = UDim2.new(right and 1 or 0, right and -x or x, 0, y),
		Size = UDim2.fromOffset(width, 30),
		TextXAlignment = right and Enum.TextXAlignment.Right or Enum.TextXAlignment.Left,
		ZIndex = 20,
		Parent = self.Stage,
	}, token)
end

---------------------------------------------------------------------------
-- Life

function Scene:OnDrag(onStart, onMove)
	local grip = Core.new("TextButton", {
		Name = "Grip",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 30,
		Parent = self.Stage,
	})
	grip.InputBegan:Connect(function(input)
		if Core.isPress(input) then
			local start = Core.vector2(input.Position)
			onStart()
			self.Window:_beginDrag(input, function(position)
				onMove((position.X - start.X) / CELL, (position.Y - start.Y) / CELL)
			end)
		end
	end)
	return grip
end

function Scene:_layout(width, height)
	self.Columns = (width - RIM * 2) / CELL
	self.Instance.Visible = height >= self.Height + ROOM
	if self.Layout then
		self.Layout(self.Columns)
	end
end

function Scene:_step(deltaTime)
	self._time = self._time + deltaTime
	if self.Step then
		self.Step(deltaTime, self._time)
	end
end

return Scene
end

modules["Section"] = function()
--[[
	Section: a card with a name and rows of controls.
		section:AddToggle { Name, Default, Callback }   and so on, see src/Controls
	Every control returns an object with Get, Set and SetDisabled.
]]

local Core = import("Core")
local Look = import("Look")

local HEAD = 36 -- from the upper side of the card to the first row
local SIDE, FOOT = 12, 12

local Section = {}
Section.__index = Section

function Section.new(tab, options, order, column)
	local window = tab.Window
	local theme = window.Theme
	local self = setmetatable({ Tab = tab, Window = window, _order = 0 }, Section)

	self.Instance = Core.new("Frame", {
		Name = options.Name or "Section",
		BackgroundTransparency = 1,
		LayoutOrder = order,
		Size = UDim2.new(1, 0, 0, HEAD + FOOT),
		Parent = column,
	})
	Look.fill(theme, self.Instance, "Card", 2)
	Look.outline(theme, self.Instance, { Token = "Edge", Top = "EdgeLit", Thickness = 2 })
	Look.outline(theme, self.Instance, { Token = "Stroke", Inset = 4 })
	Look.text(theme, "Heading", {
		Name = "Heading",
		Text = options.Name or "",
		Position = UDim2.fromOffset(SIDE, 8),
		Size = UDim2.new(1, -SIDE * 2, 0, 24),
		Parent = self.Instance,
	}, "Accent")

	self.List = Core.new("Frame", {
		Name = "Rows",
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(SIDE, HEAD),
		Size = UDim2.new(1, -SIDE * 2, 0, 0),
		Parent = self.Instance,
	})
	Core.list(self.List, 4)
	local function fit()
		self.Instance.Size = UDim2.new(1, 0, 0, HEAD + FOOT + math.ceil(self.List.AbsoluteSize.Y))
	end
	self.List:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit()
	return self
end

function Section:_nextOrder()
	self._order = self._order + 1
	return self._order
end

for method, create in pairs({
	AddToggle = import("Toggle"),
	AddSlider = import("Slider"),
	AddChoice = import("Choice"),
	AddDropdown = import("Dropdown"),
	AddKeybind = import("Keybind"),
	AddColorPicker = import("ColorPicker"),
	AddInput = import("Input"),
	AddButton = import("Button"),
	AddGraph = import("Graph"),
	AddLabel = import("Text").Label,
	AddParagraph = import("Text").Paragraph,
	AddDivider = import("Text").Divider,
}) do
	Section[method] = function(self, options)
		return create(self, options or {})
	end
end

return Section
end

modules["Smoke"] = function()
--[[
	Smoke: white breath made of small square puffs. The puffs are created once and reused.
	  smoke:Emit(column, row)   releases one puff, in matrix cells
	  smoke:Step(deltaTime)     moves, grows and fades every live puff
	One puff is almost clear; neighbours follow the same path and overlap, so together they
	read as two white wisps, one on each side of the face. Everything snaps to the matrix
	grid, so it looks drawn with the same pixels as the Reaper.
]]

local Core = import("Core")

local WHITE = Color3.new(1, 1, 1)
local COUNT = 64
local STRIPS = 2
local FADE_IN = 0.1 -- seconds
local OPACITY = 0.32
local OPACITY_STEP = 0.02
local SPREAD = 19 -- sideways speed at the lips, cells per second
local RISE = 25 -- the speed the smoke settles at, cells per second
local DRAG, LIFT_RATE = 0.65, 1.5 -- how fast both speeds change
local CURL, CURL_SPEED = 9, 2.3 -- sideways swirl, cells per second
local DRIFT = 1.9 -- how fast the path of a wisp wanders

local Smoke = {}
Smoke.__index = Smoke

local function between(low, high)
	return low + (high - low) * math.random()
end

function Smoke.new(parent, zIndex)
	local self = setmetatable({ _puffs = {}, _next = 1, _side = 1, _pixel = 1, _clock = 0, FrameCount = COUNT * STRIPS }, Smoke)
	self.Instance = Core.new("Frame", {
		Name = "Smoke",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = zIndex,
		Parent = parent,
	})
	for index = 1, COUNT do
		local holder = Core.new("Frame", {
			Name = "Puff",
			BackgroundTransparency = 1,
			Visible = false,
			ZIndex = zIndex,
			Parent = self.Instance,
		})
		-- a wide strip and a shorter one on top of it; they never overlap
		local strips = {}
		for strip = 1, STRIPS do
			strips[strip] = Core.new("Frame", {
				Name = "Strip",
				BackgroundColor3 = WHITE,
				BackgroundTransparency = 1,
				ZIndex = zIndex,
				Parent = holder,
			})
		end
		self._puffs[index] = { holder = holder, strips = strips, alive = false }
	end
	return self
end

function Smoke:SetPixelSize(pixel)
	self._pixel = pixel
	self:Clear()
end

function Smoke:Clear()
	for _, puff in ipairs(self._puffs) do
		puff.alive = false
		puff.holder.Visible = false
	end
end

function Smoke:Emit(column, row)
	local puff = self._puffs[self._next]
	self._next = self._next % COUNT + 1
	self._side = -self._side -- the stream parts to both sides of the face

	puff.alive = true
	puff.age = 0
	puff.life = between(3, 3.7)
	puff.x, puff.y = column, row
	-- the clock bends the whole wisp, chance only roughens its outline
	puff.speedX = self._side * (SPREAD + math.sin(self._clock * DRIFT) * 4 + between(-2, 2))
	puff.speedY = between(0, 3)
	puff.sway = self._clock * DRIFT + self._side
	puff.from, puff.to = between(1, 3), between(7, 13)
	puff.lean = math.random() -- where the upper strip sits on the lower one

	-- nothing is drawn yet
	puff.size, puff.opacity, puff.cellX, puff.cellY = nil, nil, nil, nil
end

function Smoke:_draw(puff, size, opacity)
	local pixel = self._pixel
	local cellX, cellY = Core.round(puff.x - size / 2), Core.round(puff.y - size / 2)
	if cellX ~= puff.cellX or cellY ~= puff.cellY then
		puff.cellX, puff.cellY = cellX, cellY
		puff.holder.Position = UDim2.fromOffset(Core.round(cellX * pixel), Core.round(cellY * pixel))
	end
	if size ~= puff.size then
		puff.size = size
		local split = math.floor(size / 2)
		local short = math.max(1, Core.round(size * 0.6))
		local shift = Core.round((size - short) * puff.lean)
		local middle, whole = Core.round(split * pixel), Core.round(size * pixel)
		local left, right = Core.round(shift * pixel), Core.round((shift + short) * pixel)
		local upper, lower = puff.strips[1], puff.strips[2]
		upper.Position, upper.Size = UDim2.fromOffset(left, 0), UDim2.fromOffset(right - left, middle)
		lower.Position, lower.Size = UDim2.fromOffset(0, middle), UDim2.fromOffset(whole, whole - middle)
	end
	if opacity ~= puff.opacity then
		puff.opacity = opacity
		for _, strip in ipairs(puff.strips) do
			strip.BackgroundTransparency = 1 - opacity
		end
	end
	puff.holder.Visible = true
end

function Smoke:Step(deltaTime)
	self._clock = self._clock + deltaTime
	for _, puff in ipairs(self._puffs) do
		if puff.alive then
			puff.age = puff.age + deltaTime
			if puff.age >= puff.life then
				puff.alive = false
				puff.holder.Visible = false
			else
				puff.speedX = puff.speedX * math.exp(-DRAG * deltaTime)
				puff.speedY = puff.speedY + (-RISE - puff.speedY) * (1 - math.exp(-LIFT_RATE * deltaTime))
				puff.x = puff.x + (puff.speedX + math.sin(puff.age * CURL_SPEED + puff.sway) * CURL * math.min(1, puff.age)) * deltaTime
				puff.y = puff.y + puff.speedY * deltaTime

				local spent = puff.age / puff.life
				local size = Core.round(puff.from + (puff.to - puff.from) * math.sqrt(spent))
				local opacity = OPACITY * math.min(1, puff.age / FADE_IN) * (1 - spent)
				self:_draw(puff, size, Core.round(opacity / OPACITY_STEP) * OPACITY_STEP)
			end
		end
	end
end

return Smoke
end

modules["Tab"] = function()
--[[
	Tab: a plate in the strip above and the page behind it.
	The page is one scrolling column: an optional living picture, then two columns of cards.
	Scrolling glides: the content first stays where it was, then follows the scroll bar.
]]

local UserInputService = game:GetService("UserInputService")

local Core = import("Core")
local LegacyIcons = import("Icons")
local Look = import("Look")
local Scene = import("Scene")
local Section = import("Section")

local PAD, GAP = 12, 8
local BAR = 4 -- the scroll bar
local BAR_IMAGE = "rbxasset://textures/ui/Scroll/scroll-middle.png"
local TWO_COLUMNS_FROM = 520
local SLIDE = 44 -- how far a new page comes from the side
local BEAT = 0.11 -- seconds between two flickers of the flames

local PIXEL_TAB_ALIASES = {
	Hitbox = "Hitbox Expander",
	Rage = "Hitbox Expander",
	avatar = "Avatar",
	Combat = "Camlock",
	Orbit = "Misc",
}
local ACTIVE_ICON_COLOR = Color3.fromRGB(214, 228, 255)
local INACTIVE_ICON_COLOR = Color3.fromRGB(110, 120, 140)
local HOVER_ICON_COLOR = Color3.fromRGB(203, 213, 230)

local function pixelTabName(name)
	return PIXEL_TAB_ALIASES[name] or name
end

local Tab = {}
Tab.__index = Tab

-- options: Name, Icon (a name from Icons.Shapes)
function Tab.new(window, options, index)
	local self = setmetatable({
		Name = options.Name,
		Window = window,
		Index = index,
		_sections = 0,
		_flames = {},
		_beat = 0,
		_tick = 0,
	}, Tab)
	self:_createButton(options)
	self:_createPage(options)
	return self
end

function Tab:_createButton(options)
	local theme = self.Window.Theme
	self.Button = Core.new("TextButton", {
		Name = options.Name,
		BackgroundTransparency = 1,
		ZIndex = 2,
	})
	local iconName = options.Icon or "Skull"
	local isAsset = type(iconName) == "string" and iconName:sub(1, 14) == "rbxassetid://"
	local textIcon = not isAsset and not LegacyIcons.Shapes[iconName]
	self._pixelIcon = false
	if isAsset then
		self._icon = Core.new("ImageLabel", {
			Name = "Icon",
			Image = iconName,
			BackgroundTransparency = 1,
			ImageTransparency = 0,
			Size = UDim2.fromOffset(18, 18),
			ScaleType = Enum.ScaleType.Fit,
			Parent = self.Button,
		})
		self._iconFrames = {}
	elseif textIcon then
		self._icon = Look.text(theme, "Strong", {
			Name = "Icon",
			Text = options.Name,
			Size = UDim2.fromOffset(90, 20),
			Parent = self.Button,
		}, "TextDim")
		self._iconFrames = {}
	else
		self._icon = Core.new("Frame", {
			Name = "Icon",
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Size = UDim2.fromOffset(18, 18),
			ZIndex = 2,
			Parent = self.Button,
		})
		self._iconFrames = {}
		self._pixelIcon = true
		Icons.Render(pixelTabName(options.Name), self._icon, INACTIVE_ICON_COLOR)
	end
	self._icon.AnchorPoint = Vector2.new(0.5, 0.5)
	self._icon.Parent = self.Button
	self._label = Look.text(theme, "Strong", {
		Name = "Label",
		Text = options.Name,
		Parent = self.Button,
	}, "TextDim")
	if textIcon then self._label.Visible = false end

	-- the icon hops up a little when it is pointed at
	local motion = self.Window.Motion
	self._hop = motion:Value(0, 24, function(height)
		self._icon.Position = UDim2.new(0, self._icon.Position.X.Offset, 0.5, -Core.round(height))
	end, 0.1)
	self._x = motion:Value(0, 17, function(x)
		self.Button.Position = UDim2.fromOffset(Core.round(x), 0)
	end, 0.2)
	self._iconX = motion:Value(0, 17, function(x)
		self._icon.Position = UDim2.new(0, Core.round(x), 0.5, self._icon.Position.Y.Offset)
	end, 0.2)
	Look.states(self.Button, function(state)
		self._hovered = state ~= "Idle"
		self._hop:To(state == "Hover" and 2 or 0)
		self:_paint()
	end)
	self.Button.Activated:Connect(function()
		self.Window:SelectTab(self)
	end)
end

function Tab:_createPage(options)
	local theme = self.Window.Theme
	self.Page = Core.new("Frame", {
		Name = options.Name,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
	})
	self._scroll = Core.new("ScrollingFrame", {
		Name = "Scroll",
		BottomImage = BAR_IMAGE,
		CanvasSize = UDim2.new(),
		MidImage = BAR_IMAGE,
		ScrollBarThickness = BAR,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		Size = UDim2.fromScale(1, 1),
		TopImage = BAR_IMAGE,
		Parent = self.Page,
	})
	theme:Paint(self._scroll, { ScrollBarImageColor3 = "EdgeLit" })
	self._content = Core.new("Frame", {
		Name = "Content",
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -PAD * 2 - BAR, 0, 0),
		Parent = self._scroll,
	})
	Core.list(self._content, GAP)

	local function fit()
		self._scroll.CanvasSize = UDim2.fromOffset(0, math.ceil(self._content.AbsoluteSize.Y) + PAD * 2)
	end
	self._content:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit()

	self._columns = Core.new("Frame", {
		Name = "Columns",
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = 2,
		Size = UDim2.new(1, 0, 0, 0),
		Parent = self._content,
	})
	self._columnsLayout = Core.list(self._columns, GAP, Enum.FillDirection.Horizontal)
	for order, side in ipairs({ "Left", "Right" }) do
		self[side] = Core.new("Frame", {
			Name = side,
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			LayoutOrder = order,
			Size = UDim2.new(0.5, -GAP / 2, 0, 0),
			Parent = self._columns,
		})
		Core.list(self[side], GAP)
	end
	self:_createGlide()
end

function Tab:_createGlide()
	local motion = self.Window.Motion
	self._lag = motion:Value(0, 15, function(offset)
		self._content.Position = UDim2.fromOffset(PAD, PAD + Core.round(offset))
	end, 0.3)
	self._slide = motion:Value(0, 15, function(offset)
		self.Page.Position = UDim2.fromOffset(Core.round(offset), 0)
	end, 0.3)

	local last = 0
	self._scroll:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
		local moved = self._scroll.CanvasPosition.Y - last
		last = last + moved
		-- a finger already moves the page smoothly
		if self.Page.Visible and UserInputService:GetLastInputType() ~= Enum.UserInputType.Touch then
			self._lag:Nudge(moved)
		end
	end)
end

function Tab:_paint()
	local theme = self.Window.Theme
	local lively = self._selected or self._hovered
	if self._pixelIcon then
		Icons.SetColor(self._icon, self._selected and ACTIVE_ICON_COLOR or (self._hovered and HOVER_ICON_COLOR or INACTIVE_ICON_COLOR))
	else
		LegacyIcons.shift(theme, self._iconFrames, self._selected and "Accent" or (self._hovered and "Text" or "TextDim"))
	end
	theme:Shift(self._label, { TextColor3 = lively and "Text" or "TextDim" })
end

-- direction: 1 when the page comes from the right, -1 from the left, 0 without a slide.
function Tab:_setSelected(selected, direction)
	self._selected = selected
	self.Page.Visible = selected
	if selected then
		self._lag:Set(0)
		self._slide:Set(direction * SLIDE)
		self._slide:To(0)
	end
	self:_paint()
end

-- x, width: place in the strip. named: false leaves only the icon.
function Tab:_place(x, width, named, atOnce)
	self.Button.Size = UDim2.new(0, width, 1, 0)
	self._label.Visible = named
	self._label.Position = UDim2.fromOffset(42, 0)
	self._label.Size = UDim2.new(1, -46, 1, -1)
	local method = atOnce and "Set" or "To"
	self._x[method](self._x, x)
	self._iconX[method](self._iconX, named and 24 or math.floor(width / 2))
end

-- width, height: the visible part of the page.
function Tab:_layout(width, height)
	local free = width - PAD * 2 - BAR
	local double = free >= TWO_COLUMNS_FROM
	self._columnsLayout.FillDirection = double and Enum.FillDirection.Horizontal or Enum.FillDirection.Vertical
	local size = double and UDim2.new(0.5, -GAP / 2, 0, 0) or UDim2.new(1, 0, 0, 0)
	self.Left.Size = size
	self.Right.Size = size
	self._width, self._height = free, height
	if self.Scene then
		self.Scene:_layout(free, height)
	end
end

-- Runs every frame while the page is on screen.
function Tab:_step(deltaTime)
	if self.Scene and self.Scene.Instance.Visible and self._scroll.CanvasPosition.Y < self.Scene.Height + PAD then
		self.Scene:_step(deltaTime)
	end
	self._beat = self._beat + deltaTime
	if self._beat >= BEAT then
		self._beat = 0
		self._tick = self._tick + 1
		for _, flicker in ipairs(self._flames) do
			flicker(self._tick)
		end
	end
end

-- callback(tick) runs about nine times a second while the page is on screen.
function Tab:_onFlicker(callback)
	table.insert(self._flames, callback)
end

-- A living picture above the cards, see Scene.
function Tab:AddScene(options)
	self.Scene = Scene.new(self, options)
	if self._width then
		self.Scene:_layout(self._width, self._height)
	end
	return self.Scene
end

-- options: Name, Side = "Left" | "Right" (alternates when omitted)
function Tab:AddSection(options)
	if type(options) == "string" then
		options = { Name = options }
	end
	self._sections = self._sections + 1
	local side = options.Side or (self._sections % 2 == 1 and "Left" or "Right")
	return Section.new(self, options, self._sections, assert(self[side], "Side must be Left or Right"))
end

return Tab
end

modules["Theme"] = function()
--[[
	Theme: colour tokens and the link between a token and an instance property.
	  theme:Paint(instance, { BackgroundColor3 = "Card" })          sets it now
	  theme:Shift(instance, { BackgroundColor3 = "Hover" }, 0.18)   tweens to it
	Both remember the token, so theme:Apply("Other") recolours a live interface.
]]

local TweenService = game:GetService("TweenService")

local Theme = {}
Theme.__index = Theme

Theme.Default = "Reaper"

local RELIEF = { Shell = true, Pit = true, Edge = true, EdgeLit = true, Bone = true, Glow = true }

Theme.Presets = {
	Reaper = {
		Background = Color3.fromHex("#050507"),
		Card = Color3.fromHex("#0A0B0F"),
		Stroke = Color3.fromHex("#1F212B"),
		Accent = Color3.fromHex("#9EB0CC"),
		TextDim = Color3.fromHex("#6E788C"),
		Text = Color3.fromHex("#CBD5E6"),
		Hover = Color3.fromHex("#141824"),
		Active = Color3.fromHex("#9EB0CC"),
		-- the relief of the frame, taken from the colours of the Reaper
		Shell = Color3.fromHex("#12131A"),
		Pit = Color3.fromHex("#050507"),
		Edge = Color3.fromHex("#1F212B"),
		EdgeLit = Color3.fromHex("#3A465E"),
		Bone = Color3.fromHex("#6E788C"),
		Glow = Color3.fromHex("#D6E4FF"),
	},
}

local function face(family, weight)
	return Font.new("rbxasset://fonts/families/" .. family .. ".json", weight)
end

-- Blackletter for names, a plain steel-sign sans for everything that has to be read quickly.
-- TextSize is the height of a whole line in Roblox, so the letters are much smaller than it.
Theme.Type = {
	Title = { FontFace = face("GrenzeGotisch", Enum.FontWeight.Bold), TextSize = 40 },
	Heading = { FontFace = face("GrenzeGotisch", Enum.FontWeight.Bold), TextSize = 29 },
	Label = { FontFace = face("TitilliumWeb", Enum.FontWeight.Regular), TextSize = 22 },
	Strong = { FontFace = face("TitilliumWeb", Enum.FontWeight.Bold), TextSize = 22 },
	Small = { FontFace = face("TitilliumWeb", Enum.FontWeight.Regular), TextSize = 19 },
}

Theme.UnifiedType = {
	Title = Theme.Type.Title,
	Heading = { Font = Enum.Font.Code, TextSize = 13 },
	Label = { Font = Enum.Font.Code, TextSize = 12 },
	Strong = { Font = Enum.Font.Code, TextSize = 12 },
	Small = { Font = Enum.Font.Code, TextSize = 11 },
}

function Theme.new(name)
	local self = setmetatable({ _links = {} }, Theme)
	self:Apply(name or Theme.Default)
	return self
end

function Theme:Color(token)
	local color = self._colors[token]
	if not color then
		error("Unknown theme token: " .. tostring(token), 2)
	end
	return color
end

function Theme:_link(instance, property, token)
	local link = self._links[instance]
	if not link then
		link = {}
		self._links[instance] = link
	end
	local changed = link[property] ~= token
	link[property] = token
	return changed
end

function Theme:Paint(instance, tokens)
	for property, token in pairs(tokens) do
		self:_link(instance, property, token)
		instance[property] = self:Color(token)
	end
	return instance
end

function Theme:Shift(instance, tokens, duration)
	local goal = {}
	local changed = false
	for property, token in pairs(tokens) do
		if self:_link(instance, property, token) then
			changed = true
			goal[property] = self:Color(token)
		end
	end
	if changed then
		Theme.tween(instance, duration or 0.18, goal)
	end
end

-- A zero duration applies the goal at once.
function Theme.tween(instance, duration, goal)
	if duration <= 0 then
		for property, value in pairs(goal) do
			instance[property] = value
		end
		return nil
	end
	local info = TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local tween = TweenService:Create(instance, info, goal)
	tween:Play()
	return tween
end

-- Accepts a preset name or a table of tokens. The relief tokens may be left out.
function Theme:Apply(theme)
	local colors = theme
	if type(theme) == "string" then
		colors = Theme.Presets[theme]
		if not colors then
			error("Unknown theme: " .. theme, 2)
		end
	end
	local complete = {}
	for token, color in pairs(Theme.Presets.Reaper) do
		if not colors[token] and not RELIEF[token] then
			error("Theme is missing the token " .. token, 2)
		end
		complete[token] = colors[token] or color
	end
	colors = complete
	self._colors = colors
	for instance, link in pairs(self._links) do
		for property, token in pairs(link) do
			instance[property] = colors[token]
		end
	end
end

-- Forgets a branch that is about to be destroyed.
function Theme:Release(root)
	self._links[root] = nil
	for _, instance in ipairs(root:GetDescendants()) do
		self._links[instance] = nil
	end
end

function Theme:Destroy()
	self._links = {}
end

return Theme
end

modules["Toasts"] = function()
--[[
	Toasts: short notes in the lower right corner. They glide in, move up when a new one comes
	and stay visible while the window is hidden. toasts:Push { Title, Text, Duration = 4 }
]]

local Core = import("Core")
local Look = import("Look")

local WIDTH, HEIGHT = 300, 76
local GAP, MARGIN = 10, 16
local LIMIT = 4
local OUTSIDE = WIDTH + MARGIN + 8

local Toasts = {}
Toasts.__index = Toasts

function Toasts.new(gui, theme, motion)
	local holder = Core.new("Frame", {
		Name = "Toasts",
		AnchorPoint = Vector2.new(1, 1),
		BackgroundTransparency = 1,
		Position = UDim2.new(1, -MARGIN, 1, -MARGIN),
		Size = UDim2.fromOffset(WIDTH, 0),
		ZIndex = 3,
		Parent = gui,
	})
	return setmetatable({ _holder = holder, _theme = theme, _motion = motion, _items = {} }, Toasts)
end

-- The newest note is the lowest one.
function Toasts:_arrange()
	for index, item in ipairs(self._items) do
		item.y:To(-(#self._items - index) * (HEIGHT + GAP))
	end
end

function Toasts:Push(options)
	local theme = self._theme
	if #self._items >= LIMIT then
		self._items[1].close()
	end

	local card = Core.new("TextButton", {
		Name = "Toast",
		AnchorPoint = Vector2.new(0, 1),
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(WIDTH, HEIGHT),
		Parent = self._holder,
	})
	Look.fill(theme, card, "Shell", 2)
	local toastOutline = Look.outline(theme, card, { Token = "Edge", Top = "EdgeLit", Thickness = 2 })
	if options.Accent then
		for _, line in ipairs(toastOutline.Frames) do line.BackgroundColor3 = options.Accent end
	end
	local toastTitle = Look.text(theme, "Heading", {
		Text = options.Title or "",
		Position = UDim2.fromOffset(16, 6),
		Size = UDim2.new(1, -32, 0, 32),
		Parent = card,
	}, "Accent")
	if options.Accent then toastTitle.TextColor3 = options.Accent end
	Look.text(theme, "Label", {
		Text = options.Text or "",
		Position = UDim2.fromOffset(16, 36),
		Size = UDim2.new(1, -32, 0, 26),
		Parent = card,
	})

	local item = {}
	local function place()
		card.Position = UDim2.fromOffset(Core.round(item.x.now), Core.round(item.y.now))
	end
	item.x, item.y = { now = OUTSIDE }, { now = 0 }
	item.x = self._motion:Value(OUTSIDE, 13, place, 0.3)
	item.y = self._motion:Value(0, 13, place, 0.3)
	table.insert(self._items, item)

	function item.close()
		if item.closed then
			return
		end
		item.closed = true
		for index, other in ipairs(self._items) do
			if other == item then
				table.remove(self._items, index)
				break
			end
		end
		self:_arrange()
		item.x:To(OUTSIDE, function()
			item.y:Stop()
			theme:Release(card)
			card:Destroy()
		end)
	end

	item.x:To(0)
	self:_arrange()
	card.Activated:Connect(item.close)
	task.delay(options.Duration or 4, item.close)
	return item.close
end

return Toasts
end

modules["Window"] = function()
--[[
	Window: the frame the Reaper holds, the strip of tabs, the pages, popups and keys.

	Layers inside the root:  1 Reaper  2 panel  3 rail (the edge he holds)  100 his hand
	The root moves only when the user drags it; the entrance animates what is inside.
]]

local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")

local Core = import("Core")
local Binding = import("Binding")
local Character = import("Character")
local Icons = import("Icons")
local Look = import("Look")
local Motion = import("Motion")
local Sprite = import("ReaperSprite")
local Tab = import("Tab")
local Theme = import("Theme")
local Toasts = import("Toasts")

local MARGIN = 16
local LOW_SCREEN, LOW_MARGIN = 420, 6 -- phones held sideways: less air, the tabs move into the header
local BEZEL = 12 -- the frame around the strip and the page
local HEADER_LOW = 46
local STRIP = 44
local GAP = 8
local FOOT = 28
local FOOT_FROM = 330 -- lower windows have no footer
local SUBTITLE_FROM = 480 -- a narrower footer has room for the key only
local CONTROLS_WIDTH = 60
local TAB_NAMED, TAB_ICON = 122, 48 -- the least width of a tab with its name and without

local PANEL_TIME = 0.18 -- the panel fades in, then its content
local CONTENT_TIME = 0.25
local HIDE_SPEED = 2.6
local LONGEST_FRAME = 1 / 20 -- a hitch slows the entrance down instead of skipping it

-- Screen pixels per matrix cell: the largest that still leaves a usable window is taken.
local PIXEL_STEPS = {
	{ pixel = 2, width = 520, height = 380 },
	{ pixel = 1.5, width = 400, height = 320 },
	{ pixel = 1.25, width = 300, height = 250 },
	{ pixel = 1, width = 0, height = 0 },
}
local LOWEST_BODY = 120

local Window = {}
Window.__index = Window

function Window:_closePopup()
	if type(self) == "table" and type(self._popupClose) == "function" then
		local close = self._popupClose
		self._popupClose = nil
		close()
	end
end

local function closePopup(self)
	if type(self) == "table" and type(self._closePopup) == "function" then self:_closePopup() end
end

function Window.new(gui, options)
	local theme = Theme.new(options.Theme)
	local self = setmetatable({
		Gui = gui,
		Theme = theme,
		Motion = Motion.new(),
		Tabs = {},
		_maid = Core.Maid.new(),
		_loop = Core.Loop.new(),
		_size = options.Size or Vector2.new(840, 600),
		_offset = Vector2.new(0, 0),
		_keyHandlers = {},
		_time = 0,
		_collapsed = false,
		_shown = false,
		isMenuOpen = true,
		isAnimating = false,
		_visibilityToken = 0,
		_throwTweens = {},
		_activeThrowState = nil,
		_pendingMenuVisible = nil,
		_hasShown = false,
		_toggleKey = options.ToggleKey or Enum.KeyCode.F6,
	}, Window)

	self.Root = Core.new("Frame", {
		Name = "Root",
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 1,
		Parent = gui,
	})
	self.mainContainer = self.Root
	self.Reaper = Character.new(self.Root)
	self.reaperContainer = self.Reaper.Back
	self.reaperFrontContainer = self.Reaper.Front
	self:_createPanel()
	self:_createHeader(options)
	self:_createStrip()
	self:_createPages(options)
	self:_createOpener()
	self:_createGlide()
	self.Toasts = Toasts.new(gui, theme, self.Motion)

	self:_addAnimator(function(deltaTime)
		self.Reaper:Animate(deltaTime)
		if self._current and self._content.Visible and self._main.Visible then
			self._current:_step(math.min(deltaTime, LONGEST_FRAME))
		end
	end)

	self._maid:Give(gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		self:_layout()
	end))
	self._maid:Give(UserInputService.InputBegan:Connect(function(input, processed)
		self:_handleInput(input, processed)
		if not Core.isPress(input) or not self._shown or self.isAnimating or not self.Panel then return end
		local pointer = Core.vector2(input.Position)
		local topLeft = Core.vector2(self.Panel.AbsolutePosition)
		local panelSize = Core.vector2(self.Panel.AbsoluteSize)
		if pointer.X >= topLeft.X and pointer.X <= topLeft.X + panelSize.X
			and pointer.Y >= topLeft.Y and pointer.Y <= topLeft.Y + panelSize.Y then
			if self.EmitReaperFlame then pcall(function() self:EmitReaperFlame() end) end
		end
	end))
	self:SetToggleKey(self._toggleKey)
	self:_layout()
	self:_pose()
	return self
end

---------------------------------------------------------------------------
-- Construction

function Window:_createPanel()
	local theme = self.Theme
	self.Panel = Core.new("Frame", {
		Name = "Panel",
		Active = true, -- clicks on the window must not reach the game
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 2,
		Parent = self.Root,
	})
	self.Rail = Core.new("Frame", {
		Name = "Rail",
		Position = UDim2.fromOffset(4, 0),
		ZIndex = 3,
		Parent = self.Root,
	})
	theme:Paint(self.Rail, { BackgroundColor3 = "EdgeLit" })
	local shade = Core.new("Frame", {
		Name = "Shade",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0.5, 0),
		ZIndex = 3,
		Parent = self.Rail,
	})
	theme:Paint(shade, { BackgroundColor3 = "Edge" })

	-- Everything that fades in at once when the window opens.
	self._shell = { Look.fill(theme, self.Panel, "Shell", 2), self.Rail, shade }
	for _, border in ipairs({
		Look.outline(theme, self.Panel, { Token = "Pit", Thickness = 2 }),
		Look.outline(theme, self.Panel, { Token = "Edge", Inset = 2, Thickness = 2 }),
	}) do
		for _, frame in ipairs(border.Frames) do
			table.insert(self._shell, frame)
		end
	end

	self._content = Core.new("Frame", {
		Name = "Content",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Parent = self.Panel,
	})
	-- Covers the content while it appears.
	self._veil = Core.new("Frame", {
		Name = "Veil",
		Position = UDim2.fromOffset(4, 4),
		Size = UDim2.new(1, -8, 1, -8),
		ZIndex = 2,
		Parent = self.Panel,
	})
	theme:Paint(self._veil, { BackgroundColor3 = "Shell" })
end

function Window:_createHeader(options)
	local theme = self.Theme
	self._header = Core.new("Frame", {
		Name = "Header",
		Active = true,
		BackgroundTransparency = 1,
		ZIndex = 1,
		Parent = self._content,
	})
	self._title = Look.text(theme, "Title", {
		Name = "Title",
		Text = options.Title or "Reaper",
		ZIndex = 2,
		Parent = self._header,
	}, "Accent")

	local controls = Core.new("Frame", {
		Name = "Controls",
		AnchorPoint = Vector2.new(1, 0.5),
		BackgroundTransparency = 1,
		Position = UDim2.new(1, -BEZEL - 2, 0.5, 2),
		Size = UDim2.fromOffset(CONTROLS_WIDTH, 28),
		Parent = self._header,
	})
	local fold = self:_createControl(controls, "Fold", 0, function()
		self:SetCollapsed(not self._collapsed)
	end)
	self._foldIcons = { (Icons.centered(theme, "Minus", 1, "TextDim", fold)), (Icons.centered(theme, "Plus", 1, "TextDim", fold)) }
	self._foldIcons[2].Visible = false
	local close = self:_createControl(controls, "Close", 32, function()
		self:Hide()
	end)
	Icons.centered(theme, "Close", 1, "TextDim", close)
	close.Modal = true -- frees the cursor in first person while the window is open

	self._header.InputBegan:Connect(function(input)
		if not Core.isPress(input) then
			return
		end
		closePopup(self)
		local start, offset = Core.vector2(input.Position), self._offset
		self:_beginDrag(input, function(position)
			self._offset = offset + Vector2.new(position.X - start.X, position.Y - start.Y)
			self:_place()
		end)
	end)
end

function Window:_createControl(parent, name, x, onPress)
	local theme = self.Theme
	local button = Core.new("TextButton", {
		Name = name,
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(x, 0),
		Size = UDim2.fromOffset(28, 28),
		Parent = parent,
	})
	local fill = Look.fill(theme, button, "Card", 1)
	local border = Look.outline(theme, button, { Token = "Edge" })
	Look.states(button, function(state)
		theme:Shift(fill, { BackgroundColor3 = state == "Idle" and "Card" or "Edge" })
		border:Shift(state == "Idle" and "Edge" or "EdgeLit")
	end)
	button.Activated:Connect(onPress)
	return button
end

function Window:_createStrip()
	local theme = self.Theme
	self._main = Core.new("Frame", { Name = "Main", BackgroundTransparency = 1, Parent = self._content })
	self._strip = Core.new("Frame", {
		Name = "Strip",
		BackgroundTransparency = 1,
		Parent = self._main,
	})
	Look.fill(theme, self._strip, "Pit", 2)
	Look.outline(theme, self._strip, { Token = "Stroke", Bottom = "Edge", Thickness = 2 })
	self._tabScroll = Core.new("ScrollingFrame", {
		Name = "Tabs",
		CanvasSize = UDim2.new(),
		Position = UDim2.fromOffset(4, 4),
		ScrollBarThickness = 0,
		ScrollingDirection = Enum.ScrollingDirection.X,
		Size = UDim2.new(1, -8, 1, -8),
		Parent = self._strip,
	})

	-- One lit plate for all tabs. It slides to the chosen one.
	local marker = Core.new("Frame", { Name = "Marker", BackgroundTransparency = 1, Parent = self._tabScroll })
	Look.fill(theme, marker, "Hover", 1)
	Look.outline(theme, marker, { Token = "Edge", Top = "EdgeLit" })
	local light = Core.new("Frame", {
		Name = "Light",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 1),
		Size = UDim2.new(1, -20, 0, 2),
		ZIndex = 6,
		Parent = marker,
	})
	theme:Paint(light, { BackgroundColor3 = "Accent" })
	self._markerX = self.Motion:Value(0, 17, function(x)
		marker.Position = UDim2.fromOffset(Core.round(x), 0)
	end, 0.2)
	self._markerWidth = self.Motion:Value(0, 17, function(width)
		marker.Size = UDim2.new(0, Core.round(width), 1, 0)
	end, 0.2)
end

function Window:_createPages(options)
	local theme = self.Theme
	self._well = Core.new("Frame", {
		Name = "Well",
		BackgroundTransparency = 1,
		Parent = self._main,
	})
	Look.fill(theme, self._well, "Background", 2)
	Look.outline(theme, self._well, { Token = "Stroke", Bottom = "Edge", Thickness = 2 })
	self._pages = Core.new("Frame", {
		Name = "Pages",
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Position = UDim2.fromOffset(4, 4),
		Size = UDim2.new(1, -8, 1, -8),
		Parent = self._well,
	})
	-- A new page comes out of the dark.
	local curtain = Core.new("Frame", {
		Name = "Curtain",
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		ZIndex = 10,
		Parent = self._pages,
	})
	theme:Paint(curtain, { BackgroundColor3 = "Background" })
	self._curtain = self.Motion:Value(0, 13, function(dark)
		curtain.BackgroundTransparency = 1 - math.clamp(dark, 0, 1)
		curtain.Visible = dark > 0.01
	end, 0.01)

	self._foot = Core.new("Frame", {
		Name = "Foot",
		AnchorPoint = Vector2.new(0, 1),
		BackgroundTransparency = 1,
		Position = UDim2.new(0, BEZEL + 4, 1, -3),
		Size = UDim2.new(1, -BEZEL * 2 - 8, 0, FOOT - 3),
		Parent = self._main,
	})
	self._hint = Look.text(theme, "Small", {
		Name = "Hint",
		Size = UDim2.fromScale(0.6, 1),
		Parent = self._foot,
	}, "TextDim")
	self._subtitle = Look.text(theme, "Small", {
		Name = "Subtitle",
		Position = UDim2.fromScale(0.6, 0),
		Size = UDim2.fromScale(0.4, 1),
		Text = options.Subtitle or "",
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = self._foot,
	}, "TextDim")
end

-- Touch devices have no toggle key, so a hidden window leaves a small button behind.
function Window:_createOpener()
	local theme = self.Theme
	self._opener = Core.new("TextButton", {
		Name = "Opener",
		AnchorPoint = Vector2.new(0, 0.5),
		BackgroundTransparency = 1,
		Position = UDim2.new(0, 12, 0.35, 0),
		Size = UDim2.fromOffset(46, 46),
		Visible = false,
		Parent = self.Gui,
	})
	Look.fill(theme, self._opener, "Shell", 2)
	Look.outline(theme, self._opener, { Token = "Edge", Top = "EdgeLit", Thickness = 2 })
	Icons.centered(theme, "Skull", 3, "Accent", self._opener)
	self._opener.Activated:Connect(function()
		self:setMenuVisible(true)
	end)
end

function Window:_createGlide()
	local function move()
		self.Root.Position = UDim2.fromOffset(Core.round(self._x.now), Core.round(self._y.now))
	end
	self._x = { now = 0 }
	self._y = { now = 0 }
	self._x = self.Motion:Value(0, 26, move, 0.2)
	self._y = self.Motion:Value(0, 26, move, 0.2)
	-- 0 open, 1 folded up to the header
	self._fold = { now = 0 }
	self._fold = self.Motion:Value(0, 15, function(share)
		if self._height then
			self:_applyFold(share)
		end
	end)
end

---------------------------------------------------------------------------
-- Layout

function Window:_layout()
	local screen = self.Gui.AbsoluteSize
	if screen.X < 1 or screen.Y < 1 then
		return
	end
	closePopup(self)

	local low = screen.Y < LOW_SCREEN
	local margin = low and LOW_MARGIN or MARGIN
	local width = math.floor(math.clamp(screen.X - MARGIN * 2, 280, math.max(280, self._size.X)))
	local pixel, height
	for _, step in ipairs(PIXEL_STEPS) do
		pixel = step.pixel
		height = math.floor(math.min(self._size.Y, screen.Y - Sprite.EdgeRow * pixel - margin * 2))
		if width >= step.width and height >= step.height then
			break
		end
	end
	-- the header is as high as the claws are long
	local headerHeight = math.max(HEADER_LOW, Core.round((Sprite.HandReach + 4) * pixel))
	height = math.max(height, headerHeight + LOWEST_BODY)
	self._width, self._height, self._pixel, self._headerHeight = width, height, pixel, headerHeight

	-- The skull stands in the middle unless the scythe would stick out on the right.
	local reaperX = math.floor(math.min(width / 2 - Sprite.SkullColumn * pixel, width - Sprite.Columns * pixel - 4))

	self.Rail.Size = UDim2.new(1, -8, 0, Core.round(3 * pixel))
	self._header.Size = UDim2.new(1, 0, 0, headerHeight)
	self._main.Position = UDim2.fromOffset(0, headerHeight)
	self._main.Size = UDim2.new(1, 0, 0, height - headerHeight)
	self._foot.Visible = height >= FOOT_FROM
	self._subtitle.Visible = width >= SUBTITLE_FROM
	self._hint.Size = UDim2.fromScale(self._subtitle.Visible and 0.6 or 1, 1)

	local handEnd = math.ceil(reaperX + Sprite.HandRight * pixel) + 14
	local besideHand = width - handEnd - CONTROLS_WIDTH - BEZEL * 2
	local inHeader = low and besideHand >= TAB_NAMED + TAB_ICON * 3
	self._stripWidth = inHeader and besideHand or width - BEZEL * 2
	self._strip.Position = UDim2.fromOffset(inHeader and handEnd or BEZEL, inHeader and 4 - headerHeight or 0)
	self._strip.Size = UDim2.fromOffset(self._stripWidth, inHeader and headerHeight - 5 or STRIP)
	local pageTop = inHeader and 0 or STRIP + GAP
	local below = self._foot.Visible and FOOT or BEZEL
	self._well.Position = UDim2.fromOffset(BEZEL, pageTop)
	self._well.Size = UDim2.new(1, -BEZEL * 2, 1, -pageTop - below)

	-- The title stands left of the hand, or right of it when there is no room.
	local left = BEZEL + 6
	local room = reaperX + Sprite.HandLeft * pixel - left - 6
	if room < 90 then
		left = handEnd
		room = width - BEZEL * 2 - CONTROLS_WIDTH - left
	end
	self._title.Position = UDim2.new(0, left, 0.5, -20)
	self._title.Size = UDim2.fromOffset(math.max(0, math.floor(room)), 44)

	self._pageWidth = width - BEZEL * 2 - 8
	self._pageHeight = height - headerHeight - pageTop - below - 8
	for _, tab in ipairs(self.Tabs) do
		tab:_layout(self._pageWidth, self._pageHeight)
	end
	self:_fitTabs(true)
	self.Reaper:Layout(reaperX, pixel)
	self:_applyFold(self._fold.now)
	self:_place(true)
end

-- The tabs share the strip. When their names do not fit, only the chosen tab keeps its name and
-- the others shrink to their icons; if even that is too wide, the strip scrolls.
function Window:_fitTabs(atOnce)
	local count = #self.Tabs
	if count == 0 or not self._stripWidth then
		return
	end
	local free = self._stripWidth - 8
	local allNamed = free / count >= TAB_NAMED
	local icon = math.max(TAB_ICON, math.floor((free - TAB_NAMED) / math.max(1, count - 1)))
	local plain = allNamed and math.floor(free / count) or icon
	local chosen = allNamed and plain or math.max(TAB_NAMED, free - icon * (count - 1))

	local x = 0
	for _, tab in ipairs(self.Tabs) do
		local current = tab == self._current
		local width = current and chosen or plain
		tab:_place(x, width, allNamed or current, atOnce)
		if current then
			local method = atOnce and "Set" or "To"
			self._markerX[method](self._markerX, x)
			self._markerWidth[method](self._markerWidth, width)
		end
		x = x + width
	end
	self._tabScroll.CanvasSize = UDim2.fromOffset(x, 0)
end
-- Folding moves only the lower side of the window; the edge he holds stays where it is.
function Window:_applyFold(share)
	local height = Core.round(Core.lerp(self._height, self._headerHeight, share))
	self.Root.Size = UDim2.fromOffset(self._width, height)
	self._main.Visible = share < 1
end

function Window:SetCollapsed(collapsed)
	if self._destroyed or self._collapsed == collapsed then
		return
	end
	self._collapsed = collapsed
	self._foldIcons[1].Visible = not collapsed
	self._foldIcons[2].Visible = collapsed
	closePopup(self)
	self._fold:To(collapsed and 1 or 0)
end

-- Centres the window together with the Reaper, adds the drag offset, keeps the header on screen.
function Window:_place(atOnce)
	local screen = self.Gui.AbsoluteSize
	local above = Sprite.EdgeRow * self._pixel
	local baseX = (screen.X - self._width) / 2
	local baseY = (screen.Y - self._height - above) / 2 + above
	local x = math.clamp(baseX + self._offset.X, 80 - self._width, screen.X - 80)
	local y = math.clamp(baseY + self._offset.Y, 0, math.max(0, screen.Y - self._headerHeight))
	self._offset = Vector2.new(x - baseX, y - baseY)
	if atOnce then
		self._x:Set(x)
		self._y:Set(y)
	else
		self._x:To(x)
		self._y:To(y)
	end
end

---------------------------------------------------------------------------
-- Entrance

-- Registers callback(deltaTime), called every frame while the window is on screen.
-- Returns a function that removes the animator.
function Window:_addAnimator(callback)
	return self._loop:Add(callback)
end

local function throwPositionOffset(position, x, y)
	return UDim2.new(position.X.Scale, position.X.Offset + x, position.Y.Scale, position.Y.Offset + y)
end

local function captureThrowGui(object, items)
	if object:IsA("GuiObject") then
		items[object] = {
			background = object.BackgroundTransparency,
			text = (object:IsA("TextLabel") or object:IsA("TextButton")) and object.TextTransparency or nil,
		}
	end
	for _, child in ipairs(object:GetChildren()) do
		captureThrowGui(child, items)
	end
end

local function stopThrowTweens(window)
	for _, tween in ipairs(window._throwTweens or {}) do
		if tween then pcall(function() tween:Cancel() end) end
	end
	window._throwTweens = {}
end

local function captureThrowState(window)
	stopThrowTweens(window)
	if window._stopTimeline then
		window._stopTimeline()
		window._stopTimeline = nil
	end
	window._time = Character.Duration
	window._replaying = false
	window:_pose()
	window._x:Stop()
	window._y:Stop()
	window._loop:SetActive(false)
	local state = {
		homeX = window._x.now,
		homeY = window._y.now,
		backPosition = window.Reaper.Back.Position,
		frontPosition = window.Reaper.Front.Position,
		flamePosition = window.Reaper._flameLayer and window.Reaper._flameLayer.Position or nil,
		fadeItems = {},
	}
	captureThrowGui(window.Reaper.Back, state.fadeItems)
	captureThrowGui(window.Reaper.Front, state.fadeItems)
	if window.Reaper._flameLayer then captureThrowGui(window.Reaper._flameLayer, state.fadeItems) end
	return state
end

local function setThrowFade(state, fade)
	for object, values in pairs(state.fadeItems) do
		if object.Parent then
			object.BackgroundTransparency = 1 - (1 - values.background) * fade
			if values.text ~= nil then object.TextTransparency = 1 - (1 - values.text) * fade end
		end
	end
end

local function moveThrowReaper(window, state, x, y)
	window.Reaper.Back.Position = throwPositionOffset(state.backPosition, x, y)
	window.Reaper.Front.Position = throwPositionOffset(state.frontPosition, x, y)
	if window.Reaper._flameLayer and state.flamePosition then
		window.Reaper._flameLayer.Position = throwPositionOffset(state.flamePosition, x, y)
	end
end

local function restoreThrowState(window, state)
	setThrowFade(state, 1)
	moveThrowReaper(window, state, 0, 0)
	window.Root.Position = UDim2.fromOffset(state.homeX, state.homeY)
	window.Root.Rotation = 0
	window._x:Set(state.homeX)
	window._y:Set(state.homeY)
end

local function tweenThrowPosition(window, instance, position, duration, style, direction)
	if not instance or not instance.Parent then return end
	local tween = TweenService:Create(instance, TweenInfo.new(math.max(duration, 0.01), style, direction), { Position = position })
	table.insert(window._throwTweens, tween)
	tween:Play()
	return tween
end

local function setMenuContainersVisible(window, visible)
	if window.mainContainer then window.mainContainer.Visible = visible end
	if window.reaperContainer then window.reaperContainer.Visible = visible end
	if window.reaperFrontContainer then window.reaperFrontContainer.Visible = visible end
	if window.Reaper and window.Reaper._flameLayer then
		window.Reaper._flameLayer.Visible = visible
	end
end

function Window:_throwClose(expectedToken)
	local token = expectedToken or self._visibilityToken
	if self._visibilityToken ~= token then return end
	local state = captureThrowState(self)
	self._activeThrowState = state
	self._shown = false
	self.isMenuOpen = false
	local durationScale = self.Motion.Enabled and 1 or 0.2
	local alarm = self.Reaper._eyeAlarm
	self.Reaper:FlashEyes(alarm and Color3.fromRGB(201, 74, 90) or Color3.fromRGB(158, 176, 204), 0.18)
	self.Reaper:EmitFlame()
	local captureTime = 0.12 * durationScale
	local shift = math.max(24, self._width * 0.22)
	tweenThrowPosition(self, self.Reaper.Back, throwPositionOffset(state.backPosition, shift, 0), captureTime, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
	tweenThrowPosition(self, self.Reaper.Front, throwPositionOffset(state.frontPosition, shift, 0), captureTime, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
	if self.Reaper._flameLayer and state.flamePosition then
		tweenThrowPosition(self, self.Reaper._flameLayer, throwPositionOffset(state.flamePosition, shift, 0), captureTime, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
	end
	self.Root.Rotation = -1.2
	task.wait(captureTime)
	if self._destroyed or self._visibilityToken ~= token then return end
	local throwTime = 0.18 * durationScale
	tweenThrowPosition(self, self.Root, UDim2.fromOffset(-self._width - 80, state.homeY), throwTime, Enum.EasingStyle.Quint, Enum.EasingDirection.In)
	task.wait(throwTime)
	if self._destroyed or self._visibilityToken ~= token then return end
	local fadeTime = 0.15 * durationScale
	for step = 0, 10 do
		local share = step / 10
		setThrowFade(state, 1 - share)
		moveThrowReaper(self, state, shift, -54 * share)
		if step < 10 then task.wait(fadeTime / 10) end
		if self._destroyed or self._visibilityToken ~= token then return end
	end
	restoreThrowState(self, state)
	self._activeThrowState = nil
end

function Window:_throwOpen(expectedToken)
	local token = expectedToken or self._visibilityToken
	if self._visibilityToken ~= token then return end
	local state = captureThrowState(self)
	self._activeThrowState = state
	self._shown = true
	self.isMenuOpen = true
	self._opener.Visible = false
	self.Root.Visible = true
	setMenuContainersVisible(self, true)
	self:_pose()
	local durationScale = self.Motion.Enabled and 1 or 0.2
	setThrowFade(state, 0)
	moveThrowReaper(self, state, 0, -54)
	local startX = -self._width - 80
	self.Root.Position = UDim2.fromOffset(startX, state.homeY)
	local travelTime = 0.32 * durationScale
	tweenThrowPosition(self, self.Root, UDim2.fromOffset(state.homeX, state.homeY), travelTime, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	for step = 0, 10 do
		local share = step / 10
		setThrowFade(state, share)
		moveThrowReaper(self, state, 0, -54 * (1 - share))
		if step < 10 then task.wait(travelTime / 10) end
		if self._destroyed or self._visibilityToken ~= token then return end
	end
	restoreThrowState(self, state)
	self._activeThrowState = nil
	self._time = Character.Duration
	self:_pose()
	self._loop:SetActive(true)
end

local function finishMenuVisibility(window, token, visible, force)
	if window._destroyed or window._visibilityToken ~= token then return end
	if not force and not window.isAnimating then return end
	window._visibilityToken = token + 1
	if window._stopTimeline then
		window._stopTimeline()
		window._stopTimeline = nil
	end
	local state = window._activeThrowState
	if state then
		restoreThrowState(window, state)
		window._activeThrowState = nil
	end
	window.isAnimating = false
	window._shown = visible
	window.isMenuOpen = visible
	local pending = window._pendingMenuVisible
	window._pendingMenuVisible = nil
	if visible then
		window._hasShown = true
		window.Root.Visible = true
		setMenuContainersVisible(window, true)
		window._opener.Visible = false
		window._loop:SetActive(true)
		window._time = Character.Duration
		window:_pose()
	else
		window.Root.Visible = false
		setMenuContainersVisible(window, false)
		window:_rest()
	end
	if pending ~= nil and pending ~= visible and not window._destroyed then
		task.defer(function()
			if not window._destroyed then window:setMenuVisible(pending, true, true) end
		end)
	end
end

function Window:setMenuVisible(visible, silent, queued)
	if self._destroyed then return end
	visible = visible == true
	if self.isAnimating then
		if queued then self._pendingMenuVisible = visible end
		return
	end
	self._pendingMenuVisible = nil
	stopThrowTweens(self)
	if self._activeThrowState then
		restoreThrowState(self, self._activeThrowState)
		self._activeThrowState = nil
	end
	if visible == self._shown then
		self.isMenuOpen = visible
		if visible then
			self._hasShown = true
			self.Root.Visible = true
			setMenuContainersVisible(self, true)
			self:_pose()
			self._opener.Visible = false
			self._loop:SetActive(true)
		else
			if self._stopTimeline then
				self._stopTimeline()
				self._stopTimeline = nil
			end
			self.Root.Visible = false
			setMenuContainersVisible(self, false)
			self:_rest()
		end
		return
	end
	self:_cancelInteractions()
	self.isAnimating = true
	self._visibilityToken = self._visibilityToken + 1
	local token = self._visibilityToken
	self._shown = visible
	self.isMenuOpen = visible
	if not visible and not silent and self.Toasts then
		pcall(function()
			self.Toasts:Push({
				Title = "Vavilon",
				Text = "Menu hidden — press F6 to restore",
				Duration = 3,
			})
		end)
	end
	self._replaying = false
	self._loop:SetActive(true)
	if visible then
		self._hasShown = true
		self.Root.Visible = true
		setMenuContainersVisible(self, true)
		self._opener.Visible = false
		self:_play(1)
	else
		self:_play(-1)
	end
	local duration = visible and Character.Duration or Character.Duration / HIDE_SPEED
	task.delay(duration * 2 + 0.5, function()
		finishMenuVisibility(self, token, visible, true)
	end)
end

function Window:ToggleThrow()
	if self._destroyed then return end
	self:setMenuVisible(not self.isMenuOpen, false, true)
end

function Window:_pose()
	-- during a replay only the Reaper moves, the panel stays fully open
	local t = self._replaying and Character.Duration or self._time
	local shell = math.clamp(t / PANEL_TIME, 0, 1)
	if shell ~= self._shellShown then
		self._shellShown = shell
		for _, frame in ipairs(self._shell) do
			frame.BackgroundTransparency = 1 - shell
		end
	end
	local content = math.clamp((t - PANEL_TIME) / CONTENT_TIME, 0, 1)
	self._content.Visible = t >= PANEL_TIME
	self._veil.Visible = t >= PANEL_TIME and content < 1
	self._veil.BackgroundTransparency = content
	self.Reaper:Pose(self._time)
	if self._shown and not self.isAnimating and self.Reaper._enabled then
		self.Reaper.Front.Visible = true
	end
end

function Window:_play(direction)
	self._direction = direction
	if self._stopTimeline then
		return
	end
	self._stopTimeline = self:_addAnimator(function(deltaTime)
		local speed = self._direction > 0 and 1 or -HIDE_SPEED
		local last = Character.Duration
		self._time = math.clamp(self._time + math.min(deltaTime, LONGEST_FRAME) * speed, 0, last)
		self:_pose()
		if self._replaying and speed < 0 and self._time <= PANEL_TIME then
			self._direction = 1 -- he is out of sight, bring him back up
			return
		end
		if (speed > 0 and self._time >= last) or (speed < 0 and self._time <= 0) then
			self._replaying = false
			self._stopTimeline()
			self._stopTimeline = nil
			if speed < 0 then
				self:_rest()
			end
			if self.isAnimating and self._visibilityToken then
				local token = self._visibilityToken
				local visible = self._shown
				task.defer(finishMenuVisibility, self, token, visible, true)
			end
		end
	end)
end

function Window:_rest()
	self.Root.Visible = false
	setMenuContainersVisible(self, false)
	self._loop:SetActive(false)
	self._opener.Visible = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
end

function Window:Show()
	self:setMenuVisible(true, false, true)
end

function Window:Hide()
	self:setMenuVisible(false, false, true)
end

function Window:IsVisible()
	return self._shown
end

-- Sends the Reaper down behind the window and back up; the panel stays where it is.
function Window:ReplayEntrance()
	if self._shown and not self._stopTimeline then
		self._replaying = true
		self:_play(-1)
	end
end

---------------------------------------------------------------------------
-- Tabs

-- options: Name, Icon
function Window:AddTab(options)
	local tab = Tab.new(self, options, #self.Tabs + 1)
	tab.Button.Parent = self._tabScroll
	tab.Page.Parent = self._pages
	table.insert(self.Tabs, tab)
	if self._pageWidth then
		tab:_layout(self._pageWidth, self._pageHeight)
	end
	if not self._current then
		self._current = tab
		tab:_setSelected(true, 0)
	end
	self:_fitTabs(true)
	return tab
end

function Window:SelectTab(tab)
	local last = self._current
	if last == tab then
		return
	end
	closePopup(self)
	last:_setSelected(false)
	self._current = tab
	tab:_setSelected(true, tab.Index > last.Index and 1 or -1)
	self._curtain:Set(1)
	self._curtain:To(0)
	self:_fitTabs()
end

---------------------------------------------------------------------------
-- Popups, drags and keys

-- Unrolls a frame under `anchor`. Returns it and a function that rolls it up again.
function Window:_openPopup(anchor, width, height, onClose)
	closePopup(self)
	local theme = self.Theme
	local layer = Core.new("Frame", {
		Name = "PopupLayer",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 2,
		Parent = self.Gui,
	})
	local catcher = Core.new("TextButton", {
		Name = "Catcher",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Parent = layer,
	})

	local screen = self.Gui.AbsoluteSize
	local origin = anchor.AbsolutePosition - layer.AbsolutePosition
	local size = anchor.AbsoluteSize
	local x = math.clamp(origin.X + size.X - width, 4, math.max(4, screen.X - width - 4))
	local y, upwards = origin.Y + size.Y + 5, false
	if y + height > screen.Y - 4 then
		y, upwards = math.max(4, origin.Y - height - 5), true
	end

	local sleeve = Core.new("Frame", {
		Name = "Sleeve",
		AnchorPoint = Vector2.new(0, upwards and 1 or 0),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Position = UDim2.fromOffset(x, upwards and y + height or y),
		ZIndex = 2,
		Parent = layer,
	})
	local popup = Core.new("Frame", {
		Name = "Popup",
		Active = true,
		AnchorPoint = Vector2.new(0, upwards and 0 or 1),
		BackgroundTransparency = 1,
		Position = UDim2.fromScale(0, upwards and 0 or 1),
		Size = UDim2.fromOffset(width, height),
		Parent = sleeve,
	})
	Look.fill(theme, popup, "Shell", 2)
	Look.outline(theme, popup, { Token = "EdgeLit", Thickness = 2 })

	local unrolled = self.Motion:Value(0, 24, function(now)
		sleeve.Size = UDim2.fromOffset(width, Core.round(math.max(0, now)))
	end, 0.3)
	unrolled:To(height)

	local open = true
	local function close()
		if not open then
			return
		end
		open = false
		self._popupClose = nil
		catcher:Destroy()
		onClose()
		unrolled:To(0, function()
			theme:Release(layer)
			layer:Destroy()
		end)
	end
	self._popupClose = close
	catcher.Activated:Connect(close)
	return popup, close
end

function Window:_beginDrag(input, onMove, onEnd)
	if self._endDrag then
		self._endDrag()
	end
	self._endDrag = Core.drag(input, onMove, function()
		self._endDrag = nil
		if onEnd then
			onEnd()
		end
	end)
end

-- While a keybind listens, keys belong to it alone.
function Window:_captureKeyboard(cancel)
	local capture = { cancel = cancel }
	self._capture = capture
	return function()
		capture.cancel = nil
		-- the same key press must not reach the shortcuts, whatever the handler order
		task.defer(function()
			if self._capture == capture then
				self._capture = nil
			end
		end)
	end
end

function Window:_cancelInteractions()
	if type(self) ~= "table" then return end
	closePopup(self)
	Binding.cancelCapture(self)
	if type(self._endDrag) == "function" then
		self._endDrag()
	end
	if type(self._capture) == "table" and type(self._capture.cancel) == "function" then
		self._capture.cancel()
	end
end

function Window:_onKey(handler)
	table.insert(self._keyHandlers, handler)
end

function Window:_handleInput(input, processed)
	if Binding.isCapturing(self) or self._keybindMenuOpen then return end
	if input.UserInputType ~= Enum.UserInputType.Keyboard then return end
	local focused
	pcall(function() focused = UserInputService:GetFocusedTextBox() end)
	if input.KeyCode == self._toggleKey and not focused and not self._capture then
		self:setMenuVisible(not self.isMenuOpen, false, true)
		return
	end
	if focused or processed or self._capture then return end
	for _, handler in ipairs(self._keyHandlers) do
		handler(input.KeyCode)
	end
end

function Window:SetToggleKey(key)
	self._toggleKey = typeof(key) == "EnumItem" and key or Enum.KeyCode.F6
	self._hint.Text = self._toggleKey.Name .. " hides and shows the menu"
end

-- keepGui: the gui is already being destroyed by someone else.
function Window:Destroy(keepGui)
	if self._destroyed then
		return
	end
	self:_cancelInteractions()
	Binding.destroyWindow(self)
	self._destroyed = true
	self._visibilityToken = self._visibilityToken + 1
	stopThrowTweens(self)
	self._shown = false
	self.isMenuOpen = false
	self.isAnimating = false
	self._loop:Destroy()
	self.Motion:Destroy()
	self._maid:Clean()
	self._keyHandlers = {}
	self.Theme:Destroy()
	if not keepGui then
		self.Gui:Destroy()
	end
end

return Window
end

modules["Button"] = function()
-- Button { Name, Primary = false, Callback }
-- A stone slab. A band of light crosses it when it is pointed at, a press pushes it down.

local Core = import("Core")
local Look = import("Look")
local Row = import("Row")

local DEPTH = 2
local BAND = 46
local LOOKS = {
	Plain = { Fill = "Hover", Lit = "Edge", Line = "Edge", Top = "EdgeLit", Side = "Edge", Text = "Text" },
	Primary = { Fill = "Accent", Lit = "Text", Line = "Accent", Top = "Text", Side = "EdgeLit", Text = "Background" },
}

return function(section, options)
	local window = section.Window
	local theme = window.Theme
	local look = options.Primary and LOOKS.Primary or LOOKS.Plain

	local holder = Core.new("Frame", {
		Name = options.Name,
		BackgroundTransparency = 1,
		LayoutOrder = section:_nextOrder(),
		Size = UDim2.new(1, 0, 0, 30),
		Parent = section.List,
	})
	local side = Core.new("Frame", {
		Name = "Side",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 4),
		Size = UDim2.new(1, 0, 1, -6),
		Parent = holder,
	})
	Look.fill(theme, side, look.Side, 1)
	Look.outline(theme, side, { Token = look.Side })
	local face = Core.new("TextButton", {
		Name = "Face",
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Size = UDim2.new(1, 0, 1, -6),
		ZIndex = 6,
		Parent = holder,
	})
	Core.padding(face, 6, 2)
	local fill = Look.fill(theme, face, look.Fill, 1)
	Look.outline(theme, face, { Token = look.Line, Top = look.Top })
	local band = Core.new("Frame", {
		Name = "Band",
		BackgroundTransparency = 0.82,
		Size = UDim2.new(0, BAND, 1, -4),
		Visible = false,
		Parent = face,
	})
	theme:Paint(band, { BackgroundColor3 = "Glow" })
	local caption = Look.text(theme, "Strong", {
		Name = "Caption",
		Size = UDim2.new(1, 0, 1, -1),
		Text = options.Name,
		TextXAlignment = Enum.TextXAlignment.Center,
		ZIndex = 2,
		Parent = face,
	}, look.Text)

	local press = window.Motion:Value(0, 30, function(depth)
		face.Position = UDim2.fromOffset(0, 4 + Core.round(depth))
	end, 0.1)
	local sweep = window.Motion:Value(0, 7, function(share)
		band.Position = UDim2.new(share, -BAND * (1 - share), 0, 2)
		band.Visible = share > 0.01 and share < 0.985
	end, 0.01)

	local last = "Idle"
	Look.states(face, function(state)
		if state == "Hover" and last == "Idle" then
			sweep:Set(0)
			sweep:To(1)
		end
		last = state
		theme:Shift(fill, { BackgroundColor3 = state == "Idle" and look.Fill or look.Lit })
		press:To(state == "Press" and DEPTH - 1 or 0)
	end)

	local control = Row.control(section, holder, options, {
		get = function() end,
		set = function() end,
	})
	face.Activated:Connect(function()
		control:_fire()
	end)

	function control:SetText(text)
		caption.Text = text
	end
	return control
end
end

modules["Choice"] = function()
-- Choice { Name, Options = { "A", "B" }, Default = first, Width = 200, Callback(string) }
-- For two to four short options that should all be seen. A lit plate slides to the chosen one.

local Core = import("Core")
local Look = import("Look")
local Row = import("Row")

local HEIGHT = 28

return function(section, options)
	local window = section.Window
	local theme = window.Theme
	local items = options.Options
	assert(type(items) == "table" and #items > 1, "Choice needs at least two Options")
	local width = options.Width or 200
	local cell = math.floor((width - 6) / #items)
	width = cell * #items + 6

	local index = 1
	for position, item in ipairs(items) do
		if item == options.Default then
			index = position
		end
	end

	local row = Row.new(section, { Name = options.Name, Reserve = width + 8, Height = 30 })
	local channel = Core.new("Frame", {
		Name = "Channel",
		AnchorPoint = Vector2.new(1, 0.5),
		BackgroundTransparency = 1,
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.fromOffset(width, HEIGHT),
		Parent = row,
	})
	Look.fill(theme, channel, "Pit", 1)
	Look.outline(theme, channel, { Token = "Edge" })
	local plate = Core.new("Frame", {
		Name = "Plate",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(cell, HEIGHT - 4),
		Parent = channel,
	})
	Look.fill(theme, plate, "Accent", 1)
	Look.outline(theme, plate, { Token = "Accent", Bottom = "EdgeLit" })
	local glide = window.Motion:Value((index - 1) * cell, 20, function(x)
		plate.Position = UDim2.fromOffset(2 + Core.round(x), 2)
	end, 0.2)

	local captions = {}
	local function render()
		glide:To((index - 1) * cell)
		for position, caption in ipairs(captions) do
			theme:Shift(caption, { TextColor3 = position == index and "Background" or "TextDim" })
		end
	end

	local control = Row.control(section, row, options, {
		get = function()
			return items[index]
		end,
		set = function(new)
			for position, item in ipairs(items) do
				if item == new then
					index = position
				end
			end
			render()
		end,
	})

	for position, item in ipairs(items) do
		local button = Core.new("TextButton", {
			Name = item,
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(3 + (position - 1) * cell, 0),
			Size = UDim2.fromOffset(cell, HEIGHT),
			ZIndex = 6,
			Parent = channel,
		})
		captions[position] = Look.text(theme, "Label", {
			Size = UDim2.new(1, 0, 1, -1),
			Text = item,
			TextXAlignment = Enum.TextXAlignment.Center,
			Parent = button,
		}, "TextDim")
		Look.states(button, function(state)
			if position ~= index then
				theme:Shift(captions[position], { TextColor3 = state == "Idle" and "TextDim" or "Text" })
			end
		end)
		button.Activated:Connect(function()
			if position ~= index then
				control:Set(item)
			end
		end)
	end
	render()
	return control
end
end

modules["ColorPicker"] = function()
-- ColorPicker { Name, Default = Color3, Callback(Color3) }
-- The popup has a saturation/value field, a hue strip and a HEX field.

local Core = import("Core")
local Look = import("Look")
local Row = import("Row")

local WIDTH, HEIGHT = 224, 214
local PAD = 12
local INNER = WIDTH - PAD * 2

local function toHex(color)
	return string.format("#%02X%02X%02X", Core.round(color.R * 255), Core.round(color.G * 255), Core.round(color.B * 255))
end

local function fromHex(text)
	local digits = string.match(text, "^%s*#?(%x%x%x%x%x%x)%s*$")
	return digits and Color3.fromHex("#" .. digits)
end

return function(section, options)
	local window = section.Window
	local theme = window.Theme
	local hue, saturation, brightness = Color3.toHSV(options.Default or Color3.new(1, 1, 1))
	local refresh, closePopup

	local row = Row.new(section, { Name = options.Name, Reserve = 134 })
	local frame = Core.new("Frame", {
		Name = "Swatch",
		AnchorPoint = Vector2.new(1, 0.5),
		BackgroundTransparency = 1,
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.fromOffset(44, 26),
		Parent = row,
	})
	local border = Look.outline(theme, frame, { Token = "Edge", Thickness = 2 })
	local swatch = Core.new("Frame", {
		Name = "Color",
		Position = UDim2.fromOffset(4, 4),
		Size = UDim2.new(1, -8, 1, -8),
		Parent = frame,
	})
	local code = Look.text(theme, "Small", {
		Name = "Code",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -54, 0, 0),
		Size = UDim2.new(0, 80, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = row,
	}, "TextDim")

	local function current()
		return Color3.fromHSV(hue, saturation, brightness)
	end
	local function render()
		swatch.BackgroundColor3 = current()
		code.Text = toHex(current())
		if refresh then
			refresh()
		end
	end
	render()

	local control = Row.control(section, row, options, {
		get = current,
		set = function(color)
			local newHue
			newHue, saturation, brightness = Color3.toHSV(color)
			-- greys carry no hue; keep the chosen one so the strip does not jump
			if saturation > 0 and brightness > 0 then
				hue = newHue
			end
			render()
		end,
	})

	local function dragArea(area, onMove)
		area.InputBegan:Connect(function(input)
			if Core.isPress(input) then
				window:_beginDrag(input, function(position)
					local origin, size = area.AbsolutePosition, area.AbsoluteSize
					onMove(
						math.clamp((position.X - origin.X) / math.max(1, size.X), 0, 1),
						math.clamp((position.Y - origin.Y) / math.max(1, size.Y), 0, 1)
					)
					render()
					control:_fire()
				end)
			end
		end)
	end

	local function open()
		local popup, close = window:_openPopup(frame, WIDTH, HEIGHT, function()
			refresh, closePopup = nil, nil
			border:Shift("Edge")
		end)
		closePopup = close
		border:Shift("EdgeLit")

		local field = Core.new("TextButton", {
			Name = "Field",
			BackgroundColor3 = Color3.new(1, 1, 1),
			Position = UDim2.fromOffset(PAD, PAD),
			Size = UDim2.fromOffset(INNER, 116),
			Parent = popup,
		})
		local tint = Core.new("UIGradient", { Parent = field })
		local shade = Core.new("Frame", {
			Name = "Shade",
			BackgroundColor3 = Color3.new(0, 0, 0),
			Size = UDim2.fromScale(1, 1),
			Parent = field,
		})
		Core.new("UIGradient", {
			Rotation = 90,
			Transparency = NumberSequence.new(1, 0),
			Parent = shade,
		})
		local cursor = Core.new("Frame", {
			Name = "Cursor",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(12, 12),
			ZIndex = 2,
			Parent = field,
		})
		Look.outline(theme, cursor, { Token = "Text", Thickness = 2 })

		local strip = Core.new("TextButton", {
			Name = "Hue",
			BackgroundColor3 = Color3.new(1, 1, 1),
			Position = UDim2.fromOffset(PAD, 140),
			Size = UDim2.fromOffset(INNER, 14),
			Parent = popup,
		})
		local stops = {}
		for index = 0, 6 do
			table.insert(stops, ColorSequenceKeypoint.new(index / 6, Color3.fromHSV(index / 6 % 1, 1, 1)))
		end
		Core.new("UIGradient", { Color = ColorSequence.new(stops), Parent = strip })
		local pointer = Core.new("Frame", {
			Name = "Pointer",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(4, 20),
			Parent = strip,
		})
		theme:Paint(pointer, { BackgroundColor3 = "Text" })

		local box = Core.new("Frame", {
			Name = "Box",
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(PAD, 168),
			Size = UDim2.fromOffset(INNER, 32),
			Parent = popup,
		})
		Look.fill(theme, box, "Pit", 1)
		Look.outline(theme, box, { Token = "Edge" })
		local hex = Look.entry(theme, {
			Size = UDim2.new(1, 0, 1, -1),
			TextXAlignment = Enum.TextXAlignment.Center,
			Parent = box,
		}, "TextDim", "Small")

		refresh = function()
			tint.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromHSV(hue, 1, 1))
			cursor.BackgroundColor3 = current()
			cursor.Position = UDim2.fromScale(saturation, 1 - brightness)
			pointer.Position = UDim2.fromScale(hue, 0.5)
			hex.Text = toHex(current())
		end
		refresh()

		dragArea(field, function(x, y)
			saturation, brightness = x, 1 - y
		end)
		dragArea(strip, function(x)
			hue = math.min(x, 0.999)
		end)
		hex.FocusLost:Connect(function()
			local color = fromHex(hex.Text)
			if color then
				control:Set(color)
			elseif refresh then
				refresh()
			end
		end)
	end

	row.Activated:Connect(function()
		if closePopup then
			closePopup()
		else
			open()
		end
	end)
	return control
end
end

modules["Dropdown"] = function()
-- Dropdown { Name, Options = { "A", "B" }, Default, Multi = false, Placeholder = "Choose", Callback }
-- Single: the value is a string or nil. Multi: the value is a list in the order of Options.

local Core = import("Core")
local Icons = import("Icons")
local Look = import("Look")
local Row = import("Row")
local Theme = import("Theme")

local WIDTH = 160
local ITEM_HEIGHT = 28
local MAX_ITEMS = 6

return function(section, options)
	local window = section.Window
	local theme = window.Theme
	local items = options.Options or {}
	local selected = {} -- set of chosen options
	local closePopup

	local row = Row.new(section, { Name = options.Name, Reserve = WIDTH + 8, Height = 30 })
	local box = Core.new("Frame", {
		Name = "Box",
		AnchorPoint = Vector2.new(1, 0.5),
		BackgroundTransparency = 1,
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.fromOffset(WIDTH, 28),
		Parent = row,
	})
	Look.fill(theme, box, "Pit", 1)
	local border = Look.outline(theme, box, { Token = "Edge" })
	local text = Look.text(theme, "Label", {
		Name = "Value",
		Position = UDim2.fromOffset(8, 0),
		Size = UDim2.new(1, -30, 1, -1),
		Parent = box,
	})
	local arrow, arrowFrames = Icons.new(theme, "Down", 1, "TextDim")
	arrow.AnchorPoint = Vector2.new(1, 0.5)
	arrow.Parent = box
	local nod = window.Motion:Value(0, 24, function(y)
		arrow.Position = UDim2.new(1, -10, 0.5, Core.round(y))
	end, 0.1)

	local function chosen()
		local list = {}
		for _, item in ipairs(items) do
			if selected[item] then
				table.insert(list, item)
			end
		end
		return list
	end

	local function render()
		local list = chosen()
		text.Text = #list > 0 and table.concat(list, ", ") or (options.Placeholder or "Choose")
		theme:Shift(text, { TextColor3 = #list > 0 and "Text" or "TextDim" })
	end

	local function assign(value)
		selected = {}
		if type(value) ~= "table" then
			value = { value }
		end
		for _, item in ipairs(items) do
			for _, wanted in pairs(value) do
				if wanted == item and (options.Multi or next(selected) == nil) then
					selected[item] = true
				end
			end
		end
		render()
	end
	assign(options.Default)

	local control = Row.control(section, row, options, {
		get = function()
			local list = chosen()
			if options.Multi then
				return list
			end
			return list[1]
		end,
		set = assign,
	})

	local function addItem(scroll, index, item, close)
		local entry = Core.new("TextButton", {
			Name = item,
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(0, (index - 1) * ITEM_HEIGHT),
			Size = UDim2.new(1, 0, 0, ITEM_HEIGHT),
			Parent = scroll,
		})
		theme:Paint(entry, { BackgroundColor3 = "Edge" })
		local mark = Core.new("Frame", {
			Name = "Mark",
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 10, 0.5, 0),
			Size = UDim2.fromOffset(2, 14),
			Parent = entry,
		})
		theme:Paint(mark, { BackgroundColor3 = "Accent" })
		local caption = Look.text(theme, "Label", {
			Text = item,
			Position = UDim2.fromOffset(20, 0),
			Size = UDim2.new(1, -26, 1, -1),
			Parent = entry,
		})

		local function paint()
			mark.Visible = selected[item] == true
			theme:Shift(caption, { TextColor3 = selected[item] and "Accent" or "Text" })
		end
		paint()
		Look.states(entry, function(state)
			Theme.tween(entry, 0.14, { BackgroundTransparency = state == "Idle" and 1 or 0.35 })
		end)
		entry.Activated:Connect(function()
			if options.Multi then
				selected[item] = not selected[item] or nil
				paint()
				render()
				control:_fire()
			else
				control:Set(item)
				close()
			end
		end)
	end

	local function open()
		local visibleItems = math.clamp(#items, 1, MAX_ITEMS)
		local popup, close = window:_openPopup(box, WIDTH, visibleItems * ITEM_HEIGHT + 16, function()
			closePopup = nil
			border:Shift("Edge")
			Icons.shift(theme, arrowFrames, "TextDim")
			nod:To(0)
		end)
		closePopup = close
		border:Shift("EdgeLit")
		Icons.shift(theme, arrowFrames, "Accent")
		nod:To(3)

		local scroll = Core.new("ScrollingFrame", {
			Name = "Items",
			CanvasSize = UDim2.fromOffset(0, #items * ITEM_HEIGHT + 12),
			ScrollBarThickness = #items > MAX_ITEMS and 3 or 0,
			ScrollingDirection = Enum.ScrollingDirection.Y,
			Position = UDim2.fromOffset(4, 4),
			Size = UDim2.new(1, -8, 1, -16),
			Parent = popup,
		})
		theme:Paint(scroll, { ScrollBarImageColor3 = "EdgeLit" })
		for index, item in ipairs(items) do
			addItem(scroll, index, item, close)
		end
	end

	row.Activated:Connect(function()
		if closePopup then
			closePopup()
		elseif #items > 0 then
			open()
		end
	end)

	-- Replaces the list and keeps the choices that still exist.
	function control:SetOptions(newItems)
		if closePopup then
			closePopup()
		end
		local keep = chosen()
		items = newItems
		assign(keep)
	end
	return control
end
end

modules["Graph"] = function()
-- Graph { Name, Suffix = "", Ceiling = 60 }
-- The last measurements as a row of bars. graph:Push(number) adds one on the right.
-- The scale grows with the highest bar and never sinks below Ceiling.

local Core = import("Core")
local Look = import("Look")
local Row = import("Row")

local BARS = 40
local HEIGHT = 44

return function(section, options)
	local window = section.Window
	local theme = window.Theme
	local suffix = options.Suffix or ""
	local values = {}

	local row, label = Row.new(section, { Name = options.Name, Height = Row.Height + HEIGHT + 6, Class = "Frame" })
	theme:Paint(label, { TextColor3 = "TextDim" })
	local number = Look.text(theme, "Small", {
		Name = "Value",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(110, Row.Height),
		Text = "",
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = row,
	}, "Accent")
	local well = Core.new("Frame", {
		Name = "Well",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, Row.Height),
		Size = UDim2.new(1, 0, 0, HEIGHT),
		Parent = row,
	})
	Look.fill(theme, well, "Pit", 1)
	Look.outline(theme, well, { Token = "Stroke", Bottom = "Edge" })
	local field = Core.new("Frame", {
		Name = "Field",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(4, 4),
		Size = UDim2.new(1, -8, 1, -7),
		Parent = well,
	})

	local bars, tops = {}, {}
	for index = 1, BARS do
		bars[index] = Core.new("Frame", {
			Name = "Bar",
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.fromScale((index - 1) / BARS, 1),
			Size = UDim2.new(1 / BARS, -2, 0, 0),
			Parent = field,
		})
		theme:Paint(bars[index], { BackgroundColor3 = "Edge" })
		tops[index] = Core.new("Frame", { Name = "Top", Size = UDim2.new(1, 0, 0, 2), Visible = false, Parent = bars[index] })
		theme:Paint(tops[index], { BackgroundColor3 = index == BARS and "Glow" or "Accent" })
	end

	-- Between two measurements the bars slide by one place, so the graph flows.
	local flow = window.Motion:Value(0, 9, function(share)
		field.Position = UDim2.new(share / BARS, 4, 0, 4)
	end)

	local function render()
		local ceiling = options.Ceiling or 60
		for _, value in ipairs(values) do
			ceiling = math.max(ceiling, value)
		end
		for index = 1, BARS do
			local value = values[#values - BARS + index]
			tops[index].Visible = value ~= nil
			bars[index].Size = UDim2.new(1 / BARS, -2, value and math.max(0.05, value / ceiling) or 0, 0)
		end
	end

	local control = Row.control(section, row, options, {
		get = function()
			return values[#values]
		end,
		set = function() end,
	})

	function control:Push(value)
		table.insert(values, value)
		if #values > BARS then
			table.remove(values, 1)
		end
		number.Text = tostring(Core.round(value)) .. suffix
		render()
		flow:Set(1)
		flow:To(0)
	end
	return control
end
end

modules["Input"] = function()
-- Input { Name, Default = "", Placeholder = "", MaxLength, Typing(string), Callback(string) }
-- Typing runs at every letter, Callback when the field loses focus and the text has changed.

local Core = import("Core")
local Look = import("Look")
local Row = import("Row")

return function(section, options)
	local window = section.Window
	local theme = window.Theme
	local value = options.Default or ""

	local row = Row.new(section, { Name = options.Name, Reserve = 188, Height = 30 })
	local box = Core.new("Frame", {
		Name = "Box",
		AnchorPoint = Vector2.new(1, 0.5),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.fromOffset(180, 28),
		Parent = row,
	})
	Look.fill(theme, box, "Pit", 1)
	Look.outline(theme, box, { Token = "Edge" })
	local entry = Look.entry(theme, {
		PlaceholderText = options.Placeholder or "",
		Position = UDim2.fromOffset(8, 0),
		Size = UDim2.new(1, -16, 1, -1),
		Text = value,
		Parent = box,
	})
	local line = Core.new("Frame", {
		Name = "Focus",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 2, 1, 0),
		ZIndex = 6,
		Parent = box,
	})
	theme:Paint(line, { BackgroundColor3 = "Accent" })
	local focus = window.Motion:Value(0, 14, function(share)
		line.Size = UDim2.new(share, -4 * share, 0, 2)
	end)

	local function limit(text)
		-- cut between characters, so letters of any alphabet stay whole
		local cut = options.MaxLength and utf8.offset(text, options.MaxLength + 1)
		return cut and string.sub(text, 1, cut - 1) or text
	end

	local control = Row.control(section, row, options, {
		get = function()
			return value
		end,
		set = function(new)
			value = limit(tostring(new or ""))
			entry.Text = value
		end,
	})

	row.Activated:Connect(function()
		entry:CaptureFocus()
	end)
	entry.Focused:Connect(function()
		focus:To(1)
	end)
	entry.FocusLost:Connect(function()
		focus:To(0)
		if limit(entry.Text) ~= value then
			control:Set(entry.Text)
		else
			entry.Text = value
		end
	end)
	if options.Typing then
		entry:GetPropertyChangedSignal("Text"):Connect(function()
			options.Typing(limit(entry.Text))
		end)
	end
	return control
end
end

modules["Binding"] = function()
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Binding = {}
local globalWindow = {}
local states = {}
local listeners = {}
local captures = {}
local connections = {}
local lastWheel = {}
local wheelGuard = {}
local mouseButtons = {}
local vkStates = {
	[0x05] = { down = false, initialized = false },
	[0x06] = { down = false, initialized = false },
}
local mouseVKDown = { [0x05] = false, [0x06] = false }

local function enumName(item)
	local ok, name = pcall(function() return item.Name end)
	if ok and type(name) == "string" then return name end
	return tostring(item)
end

local function enumIs(value, enumType)
	if typeof(value) ~= "EnumItem" then return false end
	local ok, result = pcall(function() return value.EnumType == enumType end)
	return ok and result == true
end

local function mouseButton(number)
	local cached = mouseButtons[number]
	if cached then return cached end
	local ok, item = pcall(function() return Enum.UserInputType["MouseButton" .. number] end)
	if ok and item then
		mouseButtons[number] = item
		return item
	end
	return nil
end

do
	local ok, items = pcall(function() return Enum.UserInputType:GetEnumItems() end)
	if ok and type(items) == "table" then
		for _, item in ipairs(items) do
			local name = enumName(item):match("MouseButton(%d+)$")
			local number = tonumber(name)
			if number then mouseButtons[number] = item end
		end
	end
	for index = 1, 5 do mouseButton(index) end
end

local function vkLabel(code)
	if code == 0x05 then return "MB4" end
	if code == 0x06 then return "MB5" end
	return string.format("VK 0x%02X", code)
end

local function makeBind(kind, code, label, name)
	if kind == "VK" and code == 0x05 then name = name or "XButton1" end
	if kind == "VK" and code == 0x06 then name = name or "XButton2" end
	return { kind = kind, code = code, label = label, name = name }
end

local function copyBind(bind)
	if not bind then return nil end
	return makeBind(bind.kind, bind.code, bind.label, bind.name)
end

local function normalize(value)
	if value == nil then return nil end
	if type(value) == "table" then
		if value.kind == "Key" then
			local key = normalize(value.code)
			if key and (key.kind == "Key" or key.kind == "VK") then
				return makeBind(key.kind, key.code, value.label or key.label, value.name or key.name)
			end
		elseif value.kind == "Mouse" then
			local mouse = normalize(value.code)
			if mouse and (mouse.kind == "Mouse" or mouse.kind == "VK") then
				return makeBind(mouse.kind, mouse.code, value.label or mouse.label, value.name or mouse.name)
			end
		elseif value.kind == "Wheel" then
			local direction = value.label or value.code
			if direction == "WheelDown" or value.code == "WheelDown" then return makeBind("Wheel", "WheelDown", "WheelDown") end
			if direction == "WheelUp" or value.code == "WheelUp" or value.code == Enum.UserInputType.MouseWheel then
				return makeBind("Wheel", "WheelUp", "WheelUp")
			end
		elseif value.kind == "VK" then
			local code = tonumber(value.code)
			if code and code >= 0 and code <= 255 and code == math.floor(code) then
				return makeBind("VK", code, value.label or vkLabel(code), value.name)
			end
		end
		return nil
	end
	if enumIs(value, Enum.KeyCode) then
		local name = enumName(value)
		if name == "XButton1" then return makeBind("VK", 0x05, "MB4") end
		if name == "XButton2" then return makeBind("VK", 0x06, "MB5") end
		return makeBind("Key", value, name)
	end
	if enumIs(value, Enum.UserInputType) then
		if value == Enum.UserInputType.MouseWheel then return nil end
		local inputName = enumName(value)
		if inputName == "MouseButton4" or inputName == "XButton1" then return makeBind("VK", 0x05, "MB4") end
		if inputName == "MouseButton5" or inputName == "XButton2" then return makeBind("VK", 0x06, "MB5") end
		for number = 1, 5 do
			if value == mouseButton(number) then
				if number <= 3 then return makeBind("Mouse", value, "MB" .. number) end
				return makeBind("VK", number + 1, "MB" .. number)
			end
		end
		return nil
	end
	if type(value) == "number" then
		if value >= 0 and value <= 255 and value == math.floor(value) then
			return makeBind("VK", value, vkLabel(value))
		end
		return nil
	end
	if type(value) ~= "string" then return nil end
	local name = value
	if name == "" or name == "None" then return nil end
	if name == "WheelUp" or name == "WheelDown" then return makeBind("Wheel", name, name) end
	local side = name:match("^XButton([12])$")
	if side then
		local number = tonumber(side) + 3
		return makeBind("VK", number + 1, "MB" .. number)
	end
	local number = tonumber(name:match("^MB([1-5])$") or name:match("^MouseButton([1-5])$"))
	if number then
		if number <= 3 then
			local code = mouseButton(number)
			if code then return makeBind("Mouse", code, "MB" .. number) end
		else
			return makeBind("VK", number + 1, "MB" .. number)
		end
	end
	local shortName = name:match("^Enum%.KeyCode%.(.+)$") or name:match("^KeyCode%.(.+)$") or name
	local ok, key = pcall(function() return Enum.KeyCode[shortName] end)
	if ok and key then return makeBind("Key", key, key.Name) end
	return nil
end

function Binding.normalize(value) return normalize(value) end
function Binding.copy(bind) return copyBind(normalize(bind)) end
function Binding.label(bind)
	local normalized = normalize(bind)
	return normalized and normalized.label or "None"
end
function Binding.legacy(bind)
	local normalized = normalize(bind)
	if not normalized then return nil end
	if normalized.kind == "Key" then return normalized.code end
	if normalized.kind == "Mouse" then return enumName(normalized.code) end
	return normalized.name or normalized.label
end
function Binding.equals(left, right)
	local a, b = normalize(left), normalize(right)
	if not a or not b then return a == b end
	return a.kind == b.kind and a.code == b.code
end
function Binding.inputBind(input)
	if not input then return nil end
	if input.UserInputType ~= Enum.UserInputType.Keyboard then
		local inputName = enumName(input.UserInputType)
		if inputName == "MouseButton4" or inputName == "XButton1" then return makeBind("VK", 0x05, "MB4") end
		if inputName == "MouseButton5" or inputName == "XButton2" then return makeBind("VK", 0x06, "MB5") end
	end
	if input.UserInputType == Enum.UserInputType.Keyboard then
		if input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.Unknown then return nil end
		return normalize(input.KeyCode)
	end
	for number = 1, 5 do
		if input.UserInputType == mouseButton(number) then
			if number <= 3 then return makeBind("Mouse", input.UserInputType, "MB" .. number) end
			return makeBind("VK", number + 1, "MB" .. number)
		end
	end
	return nil
end
function Binding.wheelBind(input)
	if not input or input.UserInputType ~= Enum.UserInputType.MouseWheel or not input.Position then return nil end
	if input.Position.Z > 0 then return makeBind("Wheel", "WheelUp", "WheelUp") end
	if input.Position.Z < 0 then return makeBind("Wheel", "WheelDown", "WheelDown") end
	return nil
end
function Binding.matches(bind, input)
	local normalized = normalize(bind)
	if not normalized then return false end
	if normalized.kind == "Wheel" then return Binding.equals(normalized, Binding.wheelBind(input)) end
	return Binding.equals(normalized, Binding.inputBind(input))
end

local function focusedTextBox()
	local ok, focused = pcall(function() return UserInputService:GetFocusedTextBox() end)
	return ok and focused ~= nil
end

local function stateBind(state)
	local ok, value = pcall(state.get)
	if not ok then return nil end
	return normalize(value)
end

local function stateEnabled(state)
	if not state.enabled then return true end
	local ok, enabled = pcall(state.enabled)
	return ok and enabled ~= false
end

local function elementContains(state, position)
	if not state.element or not position then return false end
	local ok, result = pcall(function()
		local element = state.element
		if not element.Parent or not element.Visible then return false end
		local origin = element.AbsolutePosition
		local size = element.AbsoluteSize
		return position.X >= origin.X and position.X <= origin.X + size.X
			and position.Y >= origin.Y and position.Y <= origin.Y + size.Y
	end)
	return ok and result == true
end

local function forEachState(window, callback)
	local snapshot = {}
	for _, state in ipairs(states) do
		if not window or state.window == window then table.insert(snapshot, state) end
	end
	for _, state in ipairs(snapshot) do callback(state) end
end

local function notify(bind, phase, input)
	local snapshot = {}
	for index, listener in ipairs(listeners) do snapshot[index] = listener end
	for _, listener in ipairs(snapshot) do pcall(listener, copyBind(bind), phase, input) end
end

local ensureConnections

local function finishCapture(window, bind, reason)
	local capture = captures[window]
	if not capture then return end
	captures[window] = nil
	local state = capture.state
	if reason == "cancel" then
		if state.captureCancel then pcall(state.captureCancel) end
	elseif state.captureAccept then
		pcall(state.captureAccept, bind, reason)
	end
	if state.captureEnd then pcall(state.captureEnd) end
end

local routeVK
local readVK

local function routePress(window, input, emit)
	if window._keybindMenuOpen or focusedTextBox() then return end
	local bind = Binding.inputBind(input)
	if not bind then return end
	if bind.kind == "VK" then
		mouseVKDown[bind.code] = true
		routeVK(bind.code, true, input)
		return
	end
	if emit then notify(bind, "pressed", input) end
	forEachState(window, function(state)
		if not stateEnabled(state) or not Binding.equals(stateBind(state), bind) then return end
		if bind.kind ~= "Key" and elementContains(state, input.Position) then return end
		if state.press then pcall(state.press, bind) end
	end)
end

local function routeWheel(window, input, emit)
	if window._keybindMenuOpen then return end
	local bind = Binding.wheelBind(input)
	if not bind then return end
	local now = os.clock()
	if wheelGuard[window] and now < wheelGuard[window] then return end
	local previous = lastWheel[window]
	if previous and previous.code == bind.code and now - previous.time < 0.03 then return end
	lastWheel[window] = { code = bind.code, time = now }
	if focusedTextBox() then return end
	if emit then notify(bind, "pressed", input) end
	forEachState(window, function(state)
		if not stateEnabled(state) or not Binding.equals(stateBind(state), bind) then return end
		if elementContains(state, input.Position) then return end
		if state.press then pcall(state.press, bind) end
		if state.release then pcall(state.release, bind) end
	end)
	if emit then notify(bind, "released", input) end
end

local function handleCapture(window, input, processed)
	local capture = captures[window]
	if not capture or processed or focusedTextBox() or window._keybindMenuOpen then return end
	if Binding.wheelBind(input) then
		finishCapture(window, Binding.wheelBind(input), "input")
		wheelGuard[window] = os.clock() + 0.08
		return
	end
	local isMouse = input.UserInputType ~= Enum.UserInputType.Keyboard
	if isMouse and input.UserInputType == Enum.UserInputType.MouseButton2 and elementContains(capture.state, input.Position) then return end
	if isMouse and input.UserInputType == Enum.UserInputType.MouseButton1
		and os.clock() - capture.started < 0.2 and elementContains(capture.state, input.Position) then return end
	if input.UserInputType == Enum.UserInputType.Keyboard then
		if input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.Unknown then
			finishCapture(window, nil, "cancel")
			return
		end
		if input.KeyCode == Enum.KeyCode.Backspace then finishCapture(window, nil, "backspace") return end
	end
	local bind = Binding.inputBind(input)
	if bind then
		if bind.kind == "VK" then
			mouseVKDown[bind.code] = true
			local vk = vkStates[bind.code]
			if vk then vk.down, vk.initialized = true, true end
		end
		finishCapture(window, bind, "input")
	end
end

routeVK = function(code, down, input)
	local vk = vkStates[code]
	if not vk then return end
	if not vk.initialized then
		vk.down, vk.initialized = false, true
		if not down then return end
	end
	if down == vk.down then return end
	vk.down = down
	local bind = makeBind("VK", code, vkLabel(code))
	local suspended = focusedTextBox() or next(captures) ~= nil
	for _, state in ipairs(states) do
		if state.window._keybindMenuOpen then suspended = true end
	end
	if not suspended or not down then notify(bind, down and "pressed" or "released", input) end
	forEachState(nil, function(state)
		local window = state.window
		local capture = captures[window]
		if capture then
			if down and capture.state == state then finishCapture(window, bind, "vk") end
			return
		end
		if not Binding.equals(stateBind(state), bind) then return end
		if down then
			if window._keybindMenuOpen then return end
			if not suspended and stateEnabled(state) and state.press
				and not (input and input.Position and elementContains(state, input.Position)) then
				pcall(state.press, bind)
			end
		elseif state.release then
			pcall(state.release, bind)
		end
	end)
end

readVK = function(code)
	local ok, getter = pcall(function() return iskeypressed end)
	if (not ok or type(getter) ~= "function") and type(getgenv) == "function" then
		local envOk, env = pcall(getgenv)
		if envOk and type(env) == "table" then getter = env.iskeypressed end
	end
	if type(getter) ~= "function" then return false end
	local pressedOk, pressed = pcall(getter, code)
	return pressedOk and pressed == true
end

local function pollVK()
	for code in pairs(vkStates) do
		routeVK(code, readVK(code) or mouseVKDown[code] == true, nil)
	end
end

local function disconnect()
	for _, connection in pairs(connections) do pcall(function() connection:Disconnect() end) end
	connections = {}
	lastWheel, wheelGuard = {}, {}
	mouseVKDown = { [0x05] = false, [0x06] = false }
	for _, state in pairs(vkStates) do state.down, state.initialized = false, false end
end

local function inputWindows()
	local windows = {}
	for _, state in ipairs(states) do if state.window then windows[state.window] = true end end
	if #listeners > 0 or #states == 0 then windows[globalWindow] = true end
	return windows
end

local function globalInputSuspended()
	if next(captures) ~= nil then return true end
	for _, state in ipairs(states) do
		if state.window._keybindMenuOpen then return true end
	end
	return false
end

ensureConnections = function()
	if connections.began then return end
	connections.began = UserInputService.InputBegan:Connect(function(input, processed)
		local windows = inputWindows()
		local suspended = globalInputSuspended()
		for window in pairs(windows) do
			if window ~= globalWindow or not suspended then
				if captures[window] then
					handleCapture(window, input, processed)
				elseif not processed then
					local emit = window == globalWindow
					if Binding.wheelBind(input) then routeWheel(window, input, emit) else routePress(window, input, emit) end
				end
			end
		end
	end)
	connections.ended = UserInputService.InputEnded:Connect(function(input)
		local bind = Binding.inputBind(input)
		if not bind then return end
		if bind.kind == "VK" then
			mouseVKDown[bind.code] = false
			routeVK(bind.code, readVK(bind.code) == true, input)
			return
		end
		notify(bind, "released", input)
		forEachState(nil, function(state)
			if Binding.equals(stateBind(state), bind) and state.release then pcall(state.release, bind) end
		end)
	end)
	connections.changed = UserInputService.InputChanged:Connect(function(input, processed)
		if not Binding.wheelBind(input) then return end
		local windows = inputWindows()
		local suspended = globalInputSuspended()
		for window in pairs(windows) do
			if window ~= globalWindow or not suspended then
				if captures[window] then handleCapture(window, input, processed)
				elseif not processed then routeWheel(window, input, window == globalWindow) end
			end
		end
	end)
	connections.step = RunService.RenderStepped:Connect(pollVK)
end

local function unregister(state)
	local capture = captures[state.window]
	if capture and capture.state == state then finishCapture(state.window, nil, "cancel") end
	for index = #states, 1, -1 do if states[index] == state then table.remove(states, index) end end
	if #states == 0 and #listeners == 0 and not next(captures) then disconnect() end
end

function Binding.subscribe(callback)
	assert(type(callback) == "function")
	ensureConnections()
	table.insert(listeners, callback)
	local subscribed = true
	return function()
		if not subscribed then return end
		subscribed = false
		for index = #listeners, 1, -1 do
			if listeners[index] == callback then table.remove(listeners, index) end
		end
		if #states == 0 and #listeners == 0 and not next(captures) then disconnect() end
	end
end

function Binding.register(window, state)
	assert(type(window) == "table" and type(state) == "table")
	ensureConnections()
	table.insert(states, state)
	local registered = true
	return function()
		if not registered then return end
		registered = false
		unregister(state)
	end
end

function Binding.startCapture(window, state)
	ensureConnections()
	if captures[window] then finishCapture(window, nil, "cancel") end
	captures[window] = { state = state, started = os.clock() }
	if state.captureStart then pcall(state.captureStart) end
end

function Binding.cancelCapture(window)
	finishCapture(window, nil, "cancel")
end

function Binding.isCapturing(window, state)
	local capture = captures[window]
	return capture ~= nil and (not state or capture.state == state)
end

function Binding.destroyWindow(window)
	finishCapture(window, nil, "cancel")
	for index = #states, 1, -1 do if states[index].window == window then table.remove(states, index) end end
	if #states == 0 and #listeners == 0 and not next(captures) then disconnect() end
end

return Binding
end

modules["KeybindMenu"] = function()
local Core = import("Core")

return {
	open = function(window, anchor, options)
		options = options or {}
		if not window or type(window._openPopup) ~= "function" then return function() end end
		local theme = window.Theme
		local closed = false
		local close
		local function closedByCatcher()
			if closed then return end
			closed = true
			window._keybindMenuOpen = false
			if options.onClose then options.onClose() end
		end
		local modes = options.modes or { "Toggle", "Hold", "Always" }
		local showAssign = options.assign ~= false
		local itemCount = #modes + (showAssign and 3 or 0)
		local menuHeight = itemCount * 24 + math.max(0, itemCount - 1) * 2 + 24
		local popup
		popup, close = window:_openPopup(anchor, 156, menuHeight, closedByCatcher)
		window._keybindMenuOpen = true
		local content = Core.new("Frame", {
			Name = "KeybindMenu",
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 0),
			Parent = popup,
		})
		Core.list(content, 2)
		Core.padding(content, 6, 6, 6, 6)
		local function finish(callback)
			if closed then return end
			closed = true
			window._keybindMenuOpen = false
			close()
			if options.onClose then options.onClose() end
			if callback then callback() end
		end
		local function item(label, callback)
			local button = Core.new("TextButton", {
				Name = "Item",
				Text = label,
				Font = Enum.Font.Code,
				TextSize = 12,
				TextColor3 = theme:Color("Text"),
				BackgroundColor3 = theme:Color("Hover"),
				BackgroundTransparency = 0.15,
				Size = UDim2.new(1, 0, 0, 24),
				Parent = content,
			})
			button.Activated:Connect(function() finish(callback) end)
		end
		local function modeItem(name)
			item((options.mode == name and "• " or "") .. name, function()
				if options.onMode then options.onMode(name) end
			end)
		end
		for _, name in ipairs(modes) do modeItem(name) end
		if showAssign then
			item("MB4 (X1)", function() if options.onAssign then options.onAssign("MB4") end end)
			item("MB5 (X2)", function() if options.onAssign then options.onAssign("MB5") end end)
			item("None", function() if options.onAssign then options.onAssign(nil) end end)
		end
		return function() finish() end
	end,
}
end

modules["Keybind"] = function()
local Core = import("Core")
local Look = import("Look")
local Row = import("Row")
local Binding = import("Binding")
local KeybindMenu = import("KeybindMenu")

local WIDTH = 124
local DEPTH = 2

return function(section, options)
	options = options or {}
	local window = section.Window
	local theme = window.Theme
	local value = Binding.normalize(options.Default)
	local mode = options.Mode or options.DefaultMode or "Toggle"
	if mode ~= "Toggle" and mode ~= "Hold" and mode ~= "Always" then mode = "Toggle" end
	local active = mode == "Always"
	local listening = false
	local captureEndedAt = -math.huge
	local disabled = options.Disabled == true
	local control
	local popupClose
	local unregister
	local listeners = {}
	local row, text, border, press, cap

	if options.Simple then
		row = Core.new("TextButton", {
			Name = "Keybind",
			Text = "",
			TextTruncate = Enum.TextTruncate.AtEnd,
			TextScaled = false,
			TextSize = 12,
			Font = Enum.Font.Code,
			TextColor3 = theme:Color("Text"),
			BackgroundColor3 = Color3.fromRGB(14, 16, 22),
			Size = UDim2.new(1, 0, 0, 30),
			LayoutOrder = section:_nextOrder(),
			Parent = section.List,
		})
		text = row
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 0)
		corner.Parent = row
		Core.padding(row, 6, 2)
	else
		local label
		row, label = Row.new(section, { Name = options.Name, Reserve = WIDTH + 8, Height = 30 })
		local key = Core.new("Frame", {
			Name = "Key",
			AnchorPoint = Vector2.new(1, 0.5),
			BackgroundTransparency = 1,
			Position = UDim2.fromScale(1, 0.5),
			Size = UDim2.fromOffset(WIDTH, 28),
			Parent = row,
		})
		Look.fill(theme, key, "Edge", 1)
		Look.outline(theme, key, { Token = "Pit" })
		cap = Core.new("Frame", {
			Name = "Cap",
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 1, -DEPTH),
			ZIndex = 6,
			Parent = key,
		})
		Look.fill(theme, cap, "Hover", 1)
		border = Look.outline(theme, cap, { Token = "Edge", Top = "EdgeLit" })
		text = Look.text(theme, "Label", {
			Name = "Name",
			Position = UDim2.fromOffset(6, 0),
			Size = UDim2.new(1, -12, 1, -1),
			TextXAlignment = Enum.TextXAlignment.Center,
			Parent = cap,
		})
		press = window.Motion:Value(0, 28, function(depth)
			cap.Position = UDim2.fromOffset(0, Core.round(depth))
		end, 0.1)
	end

	local function render()
		local caption = listening and "..." or (value and value.label or "None")
		if options.Simple then
			row.Text = caption
			theme:Shift(row, { TextColor3 = listening and "Accent" or (value and "Text" or "TextDim") })
		else
			text.Text = caption
			theme:Shift(text, { TextColor3 = listening and "Accent" or (value and "Text" or "TextDim") })
			border:Shift(listening and "Accent" or "EdgeLit")
			press:To(listening and DEPTH - 1 or 0)
		end
	end

	local function notifyChange()
		if options.Callback then pcall(options.Callback, Binding.legacy(value)) end
		if options.OnChanged then pcall(options.OnChanged, Binding.copy(value)) end
		if control and type(control.OnChanged) == "function" then pcall(control.OnChanged, Binding.copy(value)) end
		for _, listener in ipairs(listeners) do pcall(listener, Binding.copy(value)) end
	end

	local function setValue(new, silent)
		local normalized = Binding.normalize(new)
		if Binding.equals(value, normalized) then
			render()
			return
		end
		value = normalized
		if control then
			control.Value = Binding.legacy(value)
			control.Bind = Binding.copy(value)
		end
		render()
		if not silent then notifyChange() end
	end

	local function setActive(next)
		next = next == true
		if active == next then return end
		active = next
		if control then control.Active = active end
		if options.OnStateChanged then pcall(options.OnStateChanged, active, Binding.copy(value)) end
		if control and type(control.OnStateChanged) == "function" then
			pcall(control.OnStateChanged, active, Binding.copy(value))
		end
	end

	render()
	control = Row.control(section, row, { Disabled = options.Disabled }, {
		get = function() return Binding.legacy(value) end,
		set = function(new) setValue(new, false) end,
	})
	control.Value = Binding.legacy(value)
	control.Bind = Binding.copy(value)
	control.DefaultValue = options.Default
	control.DefaultKey = options.Default
	control.DefaultBind = Binding.copy(value)
	control.Mode = mode
	control.Active = active
	control.Listening = false
	control.Button = row
	control.Frame = row

	function control:GetValue() return Binding.copy(value) end
	function control:SetValue(new, silent)
		if self ~= control then
			silent = new
			new = self
		end
		control:Set(new, silent)
	end
	function control:GetKey() return Binding.legacy(value) end
	function control:SetKey(new, silent)
		if self ~= control then
			silent = new
			new = self
		end
		control:Set(new, silent)
	end
	function control:GetBind() return Binding.copy(value) end
	function control:Set(new, silent) setValue(new, silent) end
	function control:GetMode() return mode end
	function control:SetMode(next)
		if self ~= control then next = self end
		if next ~= "Toggle" and next ~= "Hold" and next ~= "Always" then return end
		mode = next
		control.Mode = next
		if next == "Always" then setActive(not disabled) else setActive(false) end
		if options.OnModeChanged then pcall(options.OnModeChanged, next) end
	end
	function control:IsActive() return active end
	function control:AddChangedListener(listener)
		if type(listener) ~= "function" then return function() end end
		table.insert(listeners, listener)
		return function()
			for index = #listeners, 1, -1 do
				if listeners[index] == listener then table.remove(listeners, index) end
			end
		end
	end

	local baseSetDisabled = control.SetDisabled
	function control:SetDisabled(flag)
		if self ~= control then flag = self end
		disabled = flag == true
		if disabled then
			control:StopListening()
			setActive(false)
		elseif mode == "Always" then
			setActive(true)
		end
		baseSetDisabled(control, disabled)
	end

	local function openMenu()
		if popupClose then popupClose() end
		popupClose = KeybindMenu.open(window, row, {
			mode = mode,
			modes = options.Modes or { "Toggle", "Hold", "Always" },
			onMode = function(next) control:SetMode(next) end,
			onAssign = function(bind) setValue(bind, false) end,
			onClose = function() popupClose = nil end,
		})
	end

	local captureState = {
		window = window,
		get = function() return value end,
		element = row,
		enabled = function() return not disabled end,
		press = function(bind)
			if disabled then return end
			if press then press:Nudge(DEPTH) end
			if mode == "Toggle" then
				setActive(not active)
			elseif mode == "Hold" then
				setActive(true)
			else
				setActive(true)
			end
			if options.Pressed then pcall(options.Pressed, Binding.legacy(bind)) end
			if type(control.Pressed) == "function" then pcall(control.Pressed, Binding.copy(bind)) end
		end,
		release = function(bind)
			if mode == "Hold" then setActive(false) end
			if options.Released then pcall(options.Released, Binding.legacy(bind)) end
			if type(control.Released) == "function" then pcall(control.Released, Binding.copy(bind)) end
		end,
		captureStart = function()
			listening = true
			control.Listening = true
			render()
		end,
		captureAccept = function(bind, reason)
			captureEndedAt = os.clock()
			if bind == nil and reason == "backspace" and options.AllowNone == false then
				control:StopListening()
				return
			end
			setValue(bind, false)
			control:StopListening()
		end,
		captureCancel = function()
			captureEndedAt = os.clock()
			control:StopListening()
		end,
	}

	function control:StartListening()
		if disabled then return end
		if listening then
			self:StopListening()
			return
		end
		Binding.startCapture(window, captureState)
	end
	function control:StopListening()
		if Binding.isCapturing(window, captureState) then Binding.cancelCapture(window) end
		listening = false
		control.Listening = false
		render()
	end

	unregister = Binding.register(window, captureState)
	row.Activated:Connect(function()
		if not listening and os.clock() - captureEndedAt > 0.25 then control:StartListening() end
	end)
	row.InputBegan:Connect(function(input)
		if disabled then return end
		if input.UserInputType == Enum.UserInputType.MouseButton2 then
			if listening then control:StopListening() end
			openMenu()
		end
	end)

	if section.Tab and section.Tab._registerDemoCleanup then
		section.Tab:_registerDemoCleanup(function()
			if Binding.isCapturing(window, captureState) then Binding.cancelCapture(window) end
			if popupClose then
				popupClose()
				popupClose = nil
			end
			if unregister then
				unregister()
				unregister = nil
			end
			if press then press:Stop() end
		end)
	end
	return control
end
end

modules["Slider"] = function()
-- Slider { Name, Min, Max, Step = 1, Default = Min, Suffix = "", Format, Parse, Callback(number) }
-- A coffin on a rail. The number on the right is a text field, an exact value can be typed in.
-- Format(number) and Parse(text) replace the usual number text, for example with a clock time.

local Core = import("Core")
local Look = import("Look")
local PixelArt = import("PixelArt")
local Row = import("Row")

local KNOB = {
	"..ooo..",
	".o#+#o.",
	"o##+##o",
	"o#+++#o",
	"o##+##o",
	"o##+##o",
	".o#+#o.",
	".o###o.",
	"..ooo..",
}
local KNOB_WIDTH, KNOB_HEIGHT = 7, 9
local FIELD = 110
local knobMesh

return function(section, options)
	local window = section.Window
	local theme = window.Theme
	local min, max = options.Min, options.Max
	local step = options.Step or 1
	local suffix = options.Suffix or ""
	assert(type(min) == "number" and type(max) == "number" and max > min, "Slider needs Min < Max")
	assert(step > 0, "Slider Step must be positive")

	local decimals = 0
	while decimals < 4 and math.abs(step * 10 ^ decimals - Core.round(step * 10 ^ decimals)) > 1e-6 do
		decimals = decimals + 1
	end

	local function snap(number)
		local snapped = min + Core.round((math.clamp(number, min, max) - min) / step) * step
		local factor = 10 ^ decimals
		return math.clamp(Core.round(snapped * factor) / factor, min, max)
	end
	local function plain(number)
		return string.format("%." .. decimals .. "f", number)
	end
	local function format(number)
		return options.Format and options.Format(number) or plain(number) .. suffix
	end
	local function parse(text)
		if options.Parse then
			return options.Parse(text)
		end
		return tonumber((string.gsub(string.gsub(text, ",", "."), "[^%d%.%-]", "")))
	end

	local value = snap(options.Default or min)

	local row = Row.new(section, { Name = options.Name, Height = 36, Reserve = FIELD + 8 })
	local field = Look.entry(theme, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(FIELD, 28),
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = row,
	}, "Accent", "Small")
	local underline = Core.new("Frame", {
		Name = "Underline",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 31),
		Parent = row,
	})
	theme:Paint(underline, { BackgroundColor3 = "Accent" })
	local editing = window.Motion:Value(0, 22, function(width)
		underline.Size = UDim2.fromOffset(Core.round(width), 1)
	end, 0.3)

	-- The hit area is taller than the rail, so it is easy to grab, also with a finger.
	local area = Core.new("TextButton", {
		Name = "Area",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 22),
		Size = UDim2.new(1, 0, 0, 14),
		Parent = row,
	})
	local rail = Core.new("Frame", {
		Name = "Rail",
		AnchorPoint = Vector2.new(0, 0.5),
		BackgroundTransparency = 1,
		Position = UDim2.new(0, 0, 0.5, -2.5),
		Size = UDim2.new(1, 0, 0, 5),
		Parent = area,
	})
	Look.fill(theme, rail, "Pit", 1)
	Look.outline(theme, rail, { Token = "Stroke", Bottom = "Edge" })
	local fill = Core.new("Frame", { Name = "Steel", Position = UDim2.fromOffset(1, 1), Parent = rail })
	local shine = Core.new("Frame", { Name = "Shine", Size = UDim2.new(1, 0, 0, 1), Parent = fill })
	theme:Paint(fill, { BackgroundColor3 = "EdgeLit" })
	theme:Paint(shine, { BackgroundColor3 = "Accent" })

	-- The knob travels inside this frame, so it never sticks out at the ends.
	local path = Core.new("Frame", {
		Name = "Path",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(KNOB_WIDTH / 2, 0),
		Size = UDim2.new(1, -KNOB_WIDTH, 1, 0),
		ZIndex = 6,
		Parent = rail,
	})
	knobMesh = knobMesh or PixelArt.mesh(KNOB, "o#+")
	local knob = PixelArt.newSprite(knobMesh, {
		o = theme:Color("Pit"),
		["#"] = theme:Color("Accent"),
		["+"] = theme:Color("EdgeLit"),
	}, 1)
	knob:SetPixelSize(1)
	knob.Instance.Parent = path
	local faces = {}
	for index, rectangle in ipairs(knobMesh) do
		local token = rectangle.key == "o" and "Pit" or (rectangle.key == "#" and "Accent" or "EdgeLit")
		theme:Paint(knob.Frames[index], { BackgroundColor3 = token })
		if token == "Accent" then
			table.insert(faces, knob.Frames[index])
		end
	end

	local dragging, hovered = false, false
	local lift = 0
	local glide
	local function draw()
		local ratio = glide.now
		fill.Size = UDim2.new(ratio, -2 * ratio, 1, -2)
		knob.Instance.Position = UDim2.new(
			ratio, -KNOB_WIDTH / 2,
			0.5, -KNOB_HEIGHT / 2 - Core.round(lift)
		)
	end
	local function ratio()
		return (value - min) / (max - min)
	end
	glide = { now = ratio() }
	glide = window.Motion:Value(ratio(), 30, function()
		draw()
	end, 0.0015)
	local raise = window.Motion:Value(0, 26, function(height)
		lift = height
		draw()
	end, 0.1)

	local typing = false
	local function render()
		glide:To(ratio())
		if not typing then
			field.Text = format(value)
		end
	end
	render()

	local control = Row.control(section, row, options, {
		get = function()
			return value
		end,
		set = function(new)
			value = snap(new)
			render()
		end,
	})

	local function paint()
		local lively = dragging or hovered
		raise:To(lively and 1 or 0)
		for _, frame in ipairs(faces) do
			theme:Shift(frame, { BackgroundColor3 = lively and "Text" or "Accent" })
		end
	end
	area.MouseEnter:Connect(function()
		hovered = true
		paint()
	end)
	area.MouseLeave:Connect(function()
		hovered = false
		paint()
	end)
	area.InputBegan:Connect(function(input)
		if dragging or not Core.isPress(input) then
			return
		end
		dragging = true
		paint()
		window:_beginDrag(input, function(position)
			local share = (position.X - path.AbsolutePosition.X) / math.max(1, path.AbsoluteSize.X)
			local new = snap(min + (max - min) * math.clamp(share, 0, 1))
			if new ~= value then
				control:Set(new)
			end
		end, function()
			dragging = false
			paint()
		end)
	end)

	field.Focused:Connect(function()
		typing = true
		editing:To(FIELD)
		field.Text = options.Format and format(value) or plain(value)
	end)
	field.FocusLost:Connect(function()
		typing = false
		editing:To(0)
		local typed = parse(field.Text)
		if typed and snap(typed) ~= value then
			control:Set(typed)
		else
			render()
		end
	end)
	return control
end
end

modules["Text"] = function()
-- Lines that only show something: Label { Name, Value }, Paragraph { Text }, Divider {}

local Core = import("Core")
local Look = import("Look")
local Row = import("Row")

local Text = {}

function Text.Label(section, options)
	local theme = section.Window.Theme
	local row, label = Row.new(section, { Name = options.Name, Height = 32, Class = "Frame" })
	label.Size = UDim2.new(0.55, 0, 1, 0)
	theme:Paint(label, { TextColor3 = "TextDim" })
	local value = Look.text(theme, "Small", {
		Name = "Value",
		Position = UDim2.fromScale(0.55, 0),
		Size = UDim2.fromScale(0.45, 1),
		Text = tostring(options.Value or ""),
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = row,
	})
	return Row.control(section, row, options, {
		get = function()
			return value.Text
		end,
		set = function(new)
			value.Text = tostring(new)
		end,
	})
end

function Text.Paragraph(section, options)
	local theme = section.Window.Theme
	local holder = Core.new("Frame", {
		Name = "Paragraph",
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = section:_nextOrder(),
		Size = UDim2.new(1, 0, 0, 0),
		Parent = section.List,
	})
	Core.padding(holder, 0, 4)
	local label = Look.text(theme, "Small", {
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.new(1, 0, 0, 0),
		Text = options.Text or "",
		TextTruncate = Enum.TextTruncate.None,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		Parent = holder,
	}, "TextDim")
	return Row.control(section, holder, options, {
		get = function()
			return label.Text
		end,
		set = function(new)
			label.Text = tostring(new)
		end,
	})
end

function Text.Divider(section)
	local holder = Core.new("Frame", {
		Name = "Divider",
		BackgroundTransparency = 1,
		LayoutOrder = section:_nextOrder(),
		Size = UDim2.new(1, 0, 0, 13),
		Parent = section.List,
	})
	local line = Core.new("Frame", {
		Name = "Line",
		Position = UDim2.fromOffset(0, 6),
		Size = UDim2.new(1, 0, 0, 1),
		Parent = holder,
	})
	section.Window.Theme:Paint(line, { BackgroundColor3 = "Edge" })
	return { Instance = holder }
end

return Text
end

modules["Toggle"] = function()
-- Toggle { Name, Default = false, Callback(boolean) }
-- A candle in a niche. On: it burns. Off: the flame sinks and a thread of smoke rises.

local Core = import("Core")
local Look = import("Look")
local Row = import("Row")

local WIDTH, HEIGHT = 24, 24
local MIDDLE = WIDTH / 2
local WICK = 12 -- y of the flame's root
local LEAN = { 0, 0, 1, 0, -1, 0, 1, 0 } -- how the flame bends from beat to beat
local GROW = { 0, 1, 0, 2, 1, 0, 1, 2 }

return function(section, options)
	local window = section.Window
	local theme = window.Theme
	local value = options.Default == true

	local row, label = Row.new(section, { Name = options.Name, Reserve = WIDTH + 8 })
	local niche = Core.new("Frame", {
		Name = "Niche",
		AnchorPoint = Vector2.new(1, 0.5),
		BackgroundTransparency = 1,
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.fromOffset(WIDTH, HEIGHT),
		ZIndex = 10,
		Parent = row,
	})
	local nicheOffset
	local function alignNiche()
		local rowRight = row.AbsolutePosition.X + row.AbsoluteSize.X
		local listRight = section.List.AbsolutePosition.X + section.List.AbsoluteSize.X
		local offset = listRight - rowRight
		if offset == nicheOffset then return end
		nicheOffset = offset
		niche.Position = UDim2.new(1, offset, 0.5, 0)
	end
	alignNiche()
	local nicheConnections = {
		row:GetPropertyChangedSignal("AbsolutePosition"):Connect(alignNiche),
		row:GetPropertyChangedSignal("AbsoluteSize"):Connect(alignNiche),
		section.List:GetPropertyChangedSignal("AbsolutePosition"):Connect(alignNiche),
		section.List:GetPropertyChangedSignal("AbsoluteSize"):Connect(alignNiche),
	}
	if section.Tab and section.Tab._registerDemoCleanup then
		section.Tab:_registerDemoCleanup(function()
			for _, connection in ipairs(nicheConnections) do connection:Disconnect() end
		end)
	end
	Look.fill(theme, niche, "Pit", 1)
	local border = Look.outline(theme, niche, { Token = "Edge" })

	local function part(name, token, x, y, width, height, layer)
		local frame = Core.new("Frame", {
			Name = name,
			Position = UDim2.fromOffset(x, y),
			Size = UDim2.fromOffset(width, height),
			ZIndex = layer or 1,
			Parent = niche,
		})
		return theme:Paint(frame, { BackgroundColor3 = token })
	end
	local halo = part("Halo", "Accent", 2, 2, WIDTH - 4, 22)
	local glow = part("Glow", "Accent", 6, 4, WIDTH - 12, 16)
	part("Dish", "EdgeLit", MIDDLE - 7, HEIGHT - 5, 14, 2, 2)
	part("Wax", "Bone", MIDDLE - 3, WICK + 3, 6, HEIGHT - WICK - 8, 2)
	part("Drip", "Bone", MIDDLE - 5, WICK + 5, 2, 4, 2)
	part("Shadow", "EdgeLit", MIDDLE + 1, WICK + 5, 2, HEIGHT - WICK - 10, 3)
	part("Wick", "Edge", MIDDLE - 1, WICK, 2, 3, 3)
	local flame = part("Flame", "Accent", 0, 0, 0, 0, 4)
	local tip = part("Tip", "Accent", 0, 0, 0, 0, 4)
	local core = part("Core", "Glow", 0, 0, 0, 0, 5)
	local thread = part("Thread", "Bone", 0, 0, 0, 0, 4)

	local phase = (section._order or 0) * 3 -- neighbours do not flicker together
	local lean, grow = 0, 0
	local power

	local function draw(share)
		local height = Core.round((8 + grow) * share)
		local width = Core.round(6 * math.min(1, share * 1.4) / 2) * 2
		flame.Position = UDim2.fromOffset(MIDDLE - width / 2, WICK + 1 - height)
		flame.Size = UDim2.fromOffset(width, height)
		local point = share > 0.5 and 3 or 0
		tip.Position = UDim2.fromOffset(MIDDLE - 1, WICK + 1 - height - point)
		tip.Size = UDim2.fromOffset(2, point)
		local heart = Core.round(5 * share)
		core.Position = UDim2.fromOffset(MIDDLE - 1, WICK + 1 - heart)
		core.Size = UDim2.fromOffset(2, heart)
		halo.BackgroundTransparency = 1 - 0.1 * share
		glow.BackgroundTransparency = 1 - (0.16 + 0.02 * grow) * share
	end
	power = window.Motion:Value(value and 1 or 0, 15, draw, 0.02)

	local wisp = window.Motion:Value(1, 4, function(share)
		thread.Position = UDim2.fromOffset(MIDDLE - 1, Core.round(WICK - 3 - share * 11))
		thread.Size = UDim2.fromOffset(2, 4)
		thread.BackgroundTransparency = math.min(1, 0.45 + share * 0.55)
	end, 0.02)
	if section.Tab and section.Tab._registerDemoCleanup then
		section.Tab:_registerDemoCleanup(function()
			power:Stop()
			wisp:Stop()
		end)
	end

	local function render(quietly)
		theme:Shift(label, { TextColor3 = value and "Text" or "TextDim" })
		border:Shift(value and "EdgeLit" or "Edge")
		power:To(value and 1 or 0)
		if value then
			wisp:Set(1)
		elseif not quietly then
			wisp:Set(0)
			wisp:To(1)
		end
	end
	render(true)

	section.Tab:_onFlicker(function(tick)
		if value and power.now > 0.9 then
			local beat = (tick + phase) % #LEAN + 1
			if lean ~= LEAN[beat] or grow ~= GROW[beat] then
				lean, grow = LEAN[beat], GROW[beat]
				draw(power.now)
			end
		end
	end)

	local control = Row.control(section, row, options, {
		get = function()
			return value
		end,
		set = function(new)
			local changed = value ~= (new == true)
			value = new == true
			render(not changed)
		end,
	})
	row.Activated:Connect(function()
		control:Set(not value)
	end)
	return control
end
end

modules["ReaperUI"] = function()
--[[
	ReaperUI: a window with a pixel Reaper leaning over its upper edge.

		local ReaperUI = require(path.to.ReaperUI)
		local controller = ReaperUI.new({ Title = "Reaper", Subtitle = "v1.0" })

		local tab = controller:AddTab({ Name = "Camera", Icon = "Eye" })
		local section = tab:AddSection("Field of view")
		section:AddSlider({ Name = "Angle", Min = 40, Max = 110, Default = 70, Callback = print })

		controller:Show()

	src/Section.lua lists every control, src/Scene.lua explains the living pictures.

	Options of ReaperUI.new (all optional):
		Title, Subtitle   text in the header and in the lower right corner
		ToggleKey         Enum.KeyCode, RightShift by default
		Theme             preset name or a table of tokens, "Reaper" by default
		Size              Vector2, 840x600 by default; shrinks on small screens
		Parent            PlayerGui by default
		Name              name of the ScreenGui, "ReaperUI" by default
]]

local Players = game:GetService("Players")

local Core = import("Core")
local Theme = import("Theme")
local Window = import("Window")

local ReaperUI = { Themes = Theme.Presets, DefaultTheme = Theme.Default }

local Controller = {}
Controller.__index = Controller

function ReaperUI.new(options)
	options = options or {}
	local parent = options.Parent or Players.LocalPlayer:WaitForChild("PlayerGui")
	local name = options.Name or "ReaperUI"

	-- A second run replaces the first. Destroying the gui also destroys its controller.
	local previous = parent:FindFirstChild(name)
	if previous then
		previous:Destroy()
	end

	local gui = Core.new("ScreenGui", {
		Name = name,
		DisplayOrder = 100,
		IgnoreGuiInset = true,
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Parent = parent,
	})
	local controller = setmetatable({ Window = Window.new(gui, options) }, Controller)
	gui.Destroying:Connect(function()
		controller.Window:Destroy(true)
	end)
	return controller
end

function Controller:Show()
	self.Window:Show()
end

function Controller:Hide()
	self.Window:Hide()
end

function Controller:Toggle()
	if self.Window.ToggleThrow then
		self.Window:ToggleThrow()
	elseif self.Window:IsVisible() then
		self.Window:Hide()
	else
		self.Window:Show()
	end
end

function Controller:IsVisible()
	return self.Window:IsVisible()
end

function Controller:AddTab(options)
	return self.Window:AddTab(options)
end

-- options: Title, Text, Duration
function Controller:Notify(options)
	return self.Window.Toasts:Push(options)
end

function Controller:SetToggleKey(key)
	self.Window:SetToggleKey(key)
end

function Controller:SetTheme(theme)
	self.Window.Theme:Apply(theme)
end

-- false: everything jumps to its place at once
function Controller:SetSmoothMotion(enabled)
	self.Window.Motion.Enabled = enabled
end

function Controller:Destroy()
	self.Window:Destroy()
end

return ReaperUI
end


modules["Crypt"] = function()
--[[
	Crypt: one candle burns for every player on the server, the big one on the altar is yours.
	Pointing at a candle shows the name. A minute of the session runs through the hourglass.
]]

local Players = game:GetService("Players")

local Core = import("Core")

local FLOOR, ALTAR = 38, 33 -- the rows things stand on
local REACH = 170 -- the wall is drawn this far to both sides
local CAPTION, ALONE = "A candle for every player", "Your candle" -- ALONE: no room for the others
local FIRST, GAP, SIDE = 19, 8, 29 -- small candles: distance from the middle, between them, to the sides
local BEAT = 0.1
local LEAN = { 0, 0, 0.34, 0, -0.34, 0, 0.34, 0 }
local GROW = { 0, 0.34, 0, 0.67, 0.34, 0, 0.34, 0.67 }

local BIG = {
	"...AA98..",
	"..AAA988.",
	"..AAA988.",
	"..AAA988.",
	".AAAA988.",
	".A.AA9888",
	"...AA98.8",
	"...AA98..",
	"..AAA98..",
	"..AAA988.",
	".AAAA988.",
	"AAAAA9888",
	"CDDDDDDCC",
	".BBCCBBB.",
}
local SKULL = {
	"..AAAA99..",
	".AAAAAA99.",
	".AAAAAAA98",
	".A00AA00A8",
	".A00AA00A8",
	".AAA00AA98",
	"..A9A9A9..",
	"..9.9.9...",
}
local BULB = { 9, 9, 9, 9, 7, 5, 3, 1 } -- width of the glass, row by row

local function buildWall(scene)
	scene:Rect(scene.Middle, -REACH, 0, REACH * 2, FLOOR, "3")
	for course = 0, 4 do
		scene:Rect(scene.Middle, -REACH, course * 8 + 7, REACH * 2, 1, "1")
		for x = -REACH + course % 2 * 10, REACH, 20 do
			scene:Rect(scene.Middle, x, course * 8, 1, 7, "1")
			if (x * 7 + course * 5) % 3 == 0 then
				scene:Rect(scene.Middle, x + 1, course * 8, 19, 1, "5")
			end
		end
	end

	-- the niche behind the altar
	scene:Shapes(scene.Middle, scene.disc(17, "7"), 0, 20)
	scene:Rect(scene.Middle, -17, 20, 34, ALTAR - 20, "6")
	scene:Shapes(scene.Middle, scene.disc(15, "1"), 0, 20)
	scene:Rect(scene.Middle, -15, 20, 30, ALTAR - 20, "1")

	scene:Rect(scene.Middle, -REACH, FLOOR, REACH * 2, 10, "4")
	scene:Rect(scene.Middle, -REACH, FLOOR, REACH * 2, 1, "8")
	scene:Rect(scene.Middle, -REACH, FLOOR + 1, REACH * 2, 1, "6")
	for x = -REACH + 6, REACH, 26 do
		scene:Rect(scene.Middle, x, FLOOR + 2, 1, 8, "2")
	end
	scene:Rect(scene.Middle, -20, ALTAR, 40, 1, "9")
	scene:Rect(scene.Middle, -20, ALTAR + 1, 40, 1, "7")
	scene:Rect(scene.Middle, -18, ALTAR + 2, 36, FLOOR - ALTAR + 8, "5")
	scene:Rect(scene.Middle, -14, ALTAR + 5, 28, 6, "4")
end

-- x, y: the wick. size: 1 for the small candles, 2 for the big one.
local function newFlame(scene, group, x, y, size, phase)
	local halos = {}
	for _, halo in ipairs(size == 2 and { { 34, 0.045 }, { 21, 0.06 }, { 11, 0.12 } } or { { 10, 0.05 }, { 5, 0.1 } }) do
		local sprite = scene:Shapes(group, scene.disc(halo[1], "E"), x, y - size * 2)
		table.insert(halos, { frames = sprite.Frames, light = halo[2] })
	end
	local body, tip, core = scene:Rect(group, 0, 0, 0, 0, "E", 2), scene:Rect(group, 0, 0, 0, 0, "E", 2),
		scene:Rect(group, 0, 0, 0, 0, "F", 3)
	local flame = { power = 0, goal = 1 }

	function flame.draw(tick)
		local beat = (tick + phase) % #LEAN + 1
		local power = flame.power
		local width = (size + 1) * math.min(1, power * 1.5)
		local height = (size * 2 + GROW[beat]) * power
		local point = power > 0.4 and size * 0.67 or 0
		scene:Put(body, x - width / 2, y - height, width, height)
		scene:Put(tip, x - size * 0.34 + LEAN[beat], y - height - point, size * 0.67, point)
		scene:Put(core, x - size * 0.34, y - height * 0.6, size * 0.67, height * 0.6)
		for _, halo in ipairs(halos) do
			for _, frame in ipairs(halo.frames) do
				frame.BackgroundTransparency = 1 - halo.light * power * (0.8 + GROW[beat] * 0.4)
			end
		end
	end
	return flame
end

local function buildHourglass(scene)
	local glass = scene:Group(scene.Left)
	glass.Position = UDim2.fromOffset(7 * scene.Cell, (FLOOR - 22) * scene.Cell)
	for _, y in ipairs({ 0, 20 }) do
		scene:Rect(glass, 0, y, 15, 1, "D")
		scene:Rect(glass, 0, y + 1, 15, 1, "B")
	end
	scene:Rect(glass, 1, 2, 1, 18, "C")
	scene:Rect(glass, 13, 2, 1, 18, "B")
	local upper, lower = {}, {}
	for index, width in ipairs(BULB) do
		for _, y in ipairs({ 2 + index, 19 - index }) do
			scene:Rect(glass, 6.5 - width / 2, y, width + 2, 1, "7")
			scene:Rect(glass, 7.5 - width / 2, y, width, 1, "4")
		end
		upper[index] = scene:Rect(glass, 7.5 - width / 2, 0, width, 0, "A", 2)
		lower[index] = scene:Rect(glass, 7.5 - width / 2, 0, width, 0, "A", 2)
	end
	local stream = scene:Rect(glass, 0, 0, 0, 0, "A", 2)

	-- share: how much of the sand has run through
	return function(share, tick)
		local rows = #BULB
		for index, width in ipairs(BULB) do
			local left = math.clamp((1 - share) * rows - (rows - index), 0, 1)
			scene:Put(upper[index], 7.5 - width / 2, 3 + index - left, width, left)
			local fallen = math.clamp(share * rows - (index - 1), 0, 1)
			scene:Put(lower[index], 7.5 - width / 2, 20 - index - fallen, width, fallen)
		end
		local bottom = 19 - share * rows
		scene:Put(stream, 7.17 + tick % 2 * 0.34, 10, 0.67, share < 0.99 and math.max(0, bottom - 10) or 0)
	end
end

local function build(scene)
	buildWall(scene)
	local drawSand = buildHourglass(scene)
	for _, place in ipairs({ { -26, 30 }, { -15, 30 }, { -21, 23 } }) do
		scene:Sprite(scene.Right, SKULL, place[1], place[2])
	end
	local caption = scene:Text("Small", "Left", 10, 4, 320, "TextDim")
	local title = CAPTION
	caption.Text = title

	local motes = {}
	for index = 1, 9 do
		local mote = scene:Rect(scene.Middle, 0, 0, 0.67, 0.67, "A", 4)
		mote.BackgroundTransparency = 0.55
		motes[index] = { frame = mote, x = scene.scatter(index, 1) * 2 - 1, y = scene.scatter(index, 2) * 40, speed = 1 + index % 3 * 0.6 }
	end

	local candles = {} -- in the order the players came
	local shownSand = 0
	local tick, sinceBeat, sinceCount = 0, 0, math.huge

	local function add(player)
		local own = player == Players.LocalPlayer
		local group = scene:Group(scene.Middle, 3)
		local height = own and #BIG or 5 + #candles * 5 % 4
		if own then
			scene:Sprite(group, BIG, -4, -height)
		else
			for index, key in ipairs({ "A", "9", "8" }) do
				scene:Rect(group, index - 2, -height, 1, height, key)
			end
			scene:Rect(group, -2, 1 - height, 1, 3, "A")
			scene:Rect(group, -3, -1, 7, 1, "C")
		end
		local reach = Core.new("Frame", {
			Name = "Reach",
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(-3 * scene.Cell, -(height + 6) * scene.Cell),
			Size = UDim2.fromOffset(7 * scene.Cell, (height + 6) * scene.Cell),
			ZIndex = 5,
			Parent = group,
		})
		reach.MouseEnter:Connect(function()
			caption.Text = own and player.Name .. ", that is you" or player.Name
		end)
		reach.MouseLeave:Connect(function()
			caption.Text = title
		end)
		local flame = newFlame(scene, group, 0.5, -height - 0.34, own and 2 or 1, #candles * 3)
		flame.draw(0)
		table.insert(candles, { player = player, own = own, group = group, flame = flame })
	end

	local function place()
		local index, limit = 0, scene.Columns / 2 - SIDE
		for _, candle in ipairs(candles) do
			local x, y = 0, ALTAR
			if not candle.own then
				x = FIRST + 6 + math.floor(index / 2) * GAP
				candle.group.Visible = x <= limit
				x = index % 2 == 0 and x or -x
				index, y = index + 1, FLOOR
			end
			candle.group.Position = UDim2.fromOffset(Core.round(x * scene.Cell), y * scene.Cell)
		end
	end
	scene.Layout = function(columns)
		title = columns / 2 - SIDE >= FIRST + 6 and CAPTION or ALONE
		caption.Text = title
		place()
	end

	local function count()
		local here, changed = {}, false
		for _, player in ipairs(Players:GetPlayers()) do
			here[player] = true
		end
		for _, candle in ipairs(candles) do
			candle.flame.goal = here[candle.player] and 1 or 0
			here[candle.player] = nil
		end
		for _, player in ipairs(Players:GetPlayers()) do
			if here[player] then
				add(player)
				changed = true
			end
		end
		if changed then
			place()
		end
	end

	-- true while the flame is growing or sinking
	local function burn(flame, deltaTime)
		if flame.power == flame.goal then
			return false
		end
		flame.power = Core.lerp(flame.power, flame.goal, 1 - math.exp(-5 * deltaTime))
		if math.abs(flame.power - flame.goal) < 0.02 then
			flame.power = flame.goal
		end
		return true
	end

	scene.Step = function(deltaTime, time)
		sinceCount = sinceCount + deltaTime
		if sinceCount > 0.5 then
			sinceCount = 0
			count()
		end
		sinceBeat = sinceBeat + deltaTime
		local beat = sinceBeat >= BEAT
		if beat then
			sinceBeat, tick = 0, tick + 1
		end

		for index = #candles, 1, -1 do
			local candle = candles[index]
			if burn(candle.flame, deltaTime) or beat then
				candle.flame.draw(tick)
			end
			if candle.flame.goal == 0 and candle.flame.power == 0 then
				candle.group:Destroy()
				table.remove(candles, index)
				place()
			end
		end

		-- the sand flows back quickly when a new minute begins
		local share = workspace.DistributedGameTime % 60 / 60
		shownSand = Core.lerp(shownSand, share, 1 - math.exp(-7 * deltaTime))
		if beat then
			drawSand(shownSand, tick)
		end

		for _, mote in ipairs(motes) do
			local y = (mote.y - time * mote.speed) % (FLOOR - 2)
			local x = mote.x * scene.Columns / 2 + math.sin(time * 0.5 + mote.y) * 2
			scene:Put(mote.frame, x, y)
		end
	end
end

return { Rows = 48, Build = build }
end

modules["Graveyard"] = function()
--[[
	Graveyard: the view through the camera. The landscape zooms with the real field of view,
	the lantern stands where the player is: it gets smaller with the distance and leaves the
	picture in first person. Dragging sideways turns the zoom.

		Graveyard({ Fov = function() return number end, SetFov = function(number) end })
]]

local Players = game:GetService("Players")

local Core = import("Core")

local HORIZON = 33 -- the row everything zooms around
local REACH = 232
local FOLLOW = 9 -- how quickly the picture follows the settings
local DRAG = 0.4 -- degrees for one cell

local SKY = { { 0, 9, "3" }, { 9, 8, "4" }, { 17, 7, "5" }, { 24, 5, "6" }, { 29, 4, "7" } }
local STONE = {
	"..999..",
	".9AA98.",
	"9AAAA98",
	"9A00A98",
	"9AAAA88",
	"9A00A88",
	"9AAAA88",
	"9AAA988",
	"8888887",
}
local CROSS = {
	"..99..",
	"..98..",
	"999998",
	"999888",
	"..98..",
	"..98..",
	"..98..",
	"..98..",
	".9988.",
	"888887",
}
local CHURCH = {
	".......2.......",
	"......222......",
	".......2.......",
	"......222......",
	".....22222.....",
	".....22222.....",
	"....2222222....",
	"....22E2E22....",
	"....22E2E22....",
	"...222222222...",
	"..22222222222..",
	".2222222222222.",
	".22E222E222E22.",
	".22E222E222E22.",
	".2222222222222.",
}
local TREE = {
	"1......1....1...",
	"11..1..1...11.1.",
	".11.1.11..11.11.",
	"..1111.1111.11..",
	"...111..11111...",
	"1...111.111.....",
	"11...111111..11.",
	".11111.1111111..",
	"....11111111....",
	"......1111......",
	"......1111......",
	".......111......",
	".......111......",
	".......1111.....",
	"......11111.....",
	".....1111111....",
}
local LANTERN = {
	"....DC....",
	"...D..C...",
	"..DDCCCC..",
	".DCCCCCCB.",
	".D0EEEE0B.",
	".D0EFFE0B.",
	".D0EFFE0B.",
	".D0EEEE0B.",
	".DCCCCCCB.",
	"...CCBB...",
	"....CB....",
	"....CB....",
	"....CB....",
	"....CB....",
	"....CB....",
	"....CB....",
	"...CCBB...",
}

return function(options)
	return {
		Rows = 48,
		Build = function(scene)
			for _, band in ipairs(SKY) do
				scene:Rect(scene.Middle, -REACH, band[1], REACH * 2, band[2], band[3])
			end
			scene:Rect(scene.Middle, -REACH, HORIZON, REACH * 2, 15, "5")

			-- everything that zooms, far things first; coordinates start at the horizon
			local world = scene:Group(scene.Middle)
			world.Position = UDim2.fromOffset(0, HORIZON * scene.Cell)
			local parts = {}
			local function add(sprite, x, y)
				table.insert(parts, { sprite = sprite, x = x, y = y })
			end
			for index = 1, 44 do
				local star = { { x = 0, y = 0, width = 1, height = 1, key = index % 4 == 0 and "E" or "9" } }
				add(scene:Shapes(world, star), Core.round(scene.scatter(index, 3) * 380 - 190), -13 - Core.round(scene.scatter(index, 5) * 42))
			end
			add(scene:Shapes(world, scene.disc(10, "9")), 58, -20)
			add(scene:Shapes(world, scene.disc(9, "A")), 58, -20)
			add(scene:Shapes(world, { { x = 0, y = 0, width = 4, height = 3, key = "9" }, { x = 6, y = 5, width = 3, height = 2, key = "9" } }), 52, -24)
			add(scene:Shapes(world, scene.ridge(-REACH, REACH, 1, "4", function(x)
				return -5 - 3 * math.sin(x * 0.045 + 1) - 2 * math.sin(x * 0.11)
			end)), 0, 0)
			add(scene:Sprite(world, CHURCH, 0, 0), -62, -20)
			for index = 1, 40 do -- grass
				local dark = { { x = 0, y = 0, width = 3, height = 1, key = "4" }, { x = 1, y = -1, width = 1, height = 1, key = "6" } }
				add(scene:Shapes(world, dark), Core.round(scene.scatter(index, 7) * 360 - 180), 4 + Core.round(scene.scatter(index, 9) * 15))
			end
			for x = -REACH, REACH - 1, 8 do
				add(scene:Shapes(world, {
					{ x = 0, y = 0, width = 1, height = 6, key = "2" },
					{ x = 4, y = 0, width = 1, height = 6, key = "2" },
					{ x = 0, y = 2, width = 8, height = 1, key = "2" },
				}), x, -4)
			end
			add(scene:Sprite(world, TREE, 0, 0), 28, -13)
			for _, grave in ipairs({
				{ STONE, -118, 0 }, { CROSS, -98, 2 }, { STONE, -40, 1 }, { CROSS, -24, -3 },
				{ STONE, 16, -2 }, { CROSS, 60, 1 }, { STONE, 84, 3 }, { CROSS, 120, 0 }, { STONE, 150, 2 },
			}) do
				add(scene:Sprite(world, grave[1], 0, 0), grave[2], grave[3])
			end

			local lantern = scene:Group(scene.Middle, 3)
			local glows = {}
			for _, glow in ipairs({ { 13, 0.05 }, { 8, 0.09 } }) do
				table.insert(glows, { sprite = scene:Shapes(lantern, scene.disc(glow[1], "E")), light = glow[2] })
			end
			local post = scene:Sprite(lantern, LANTERN, 0, 0)

			-- the frame of the viewfinder
			for side, x in pairs({ Left = { 3, 3 }, Right = { -10, -4 } }) do
				for _, y in ipairs({ { 3, 3 }, { 44, 38 } }) do
					scene:Rect(scene[side], x[1], y[1], 7, 1, "D", 5)
					scene:Rect(scene[side], x[2], y[2], 1, 7, "D", 5)
				end
			end
			local caption = scene:Text("Small", "Left", 20, 12, 240, "Text")
			caption.Text = "Drag to change the angle"
			local angle = scene:Text("Strong", "Right", 20, 12, 80, "Text")

			local function goal()
				local player = Players.LocalPlayer
				local fov = math.clamp(options.Fov(), 20, 120)
				local first = player.CameraMode == Enum.CameraMode.LockFirstPerson
				return {
					fov = fov,
					scale = (math.tan(math.rad(35)) / math.tan(math.rad(fov / 2))) ^ 0.7,
					size = (40 / math.clamp(player.CameraMaxZoomDistance, 10, 200)) ^ 0.4,
					sunk = first and 60 or 0,
				}
			end
			local shown = goal()

			local function draw()
				local pixel = scene.Cell * shown.scale
				for _, part in ipairs(parts) do
					part.sprite:SetPixelSize(pixel)
					part.sprite.Instance.Position = UDim2.fromOffset(Core.round(part.x * pixel), Core.round(part.y * pixel))
				end
				local size = pixel * shown.size
				post:SetPixelSize(size)
				post.Instance.Position = UDim2.fromOffset(Core.round(-5 * size), Core.round(-17 * size))
				for _, glow in ipairs(glows) do
					glow.sprite:SetPixelSize(size)
					glow.sprite.Instance.Position = UDim2.fromOffset(0, Core.round(-11 * size))
				end
				lantern.Position = UDim2.fromOffset(0, Core.round((HORIZON + 7 + shown.sunk) * scene.Cell))
				angle.Text = Core.round(shown.fov) .. "°"
			end
			draw()

			scene.Step = function(deltaTime, time)
				local target, moved = goal(), false
				local share = scene.Window.Motion.Enabled and 1 - math.exp(-FOLLOW * deltaTime) or 1
				for key, value in pairs(target) do
					if shown[key] ~= value then
						moved = true
						shown[key] = Core.lerp(shown[key], value, share)
						if math.abs(shown[key] - value) < 0.002 then
							shown[key] = value
						end
					end
				end
				if moved then
					draw()
				end
				local flicker = 0.85 + 0.15 * math.sin(time * 7) * math.sin(time * 3.1)
				for _, glow in ipairs(glows) do
					local transparency = 1 - Core.round(glow.light * flicker * 200) / 200
					for _, frame in ipairs(glow.sprite.Frames) do
						frame.BackgroundTransparency = transparency
					end
				end
			end

			local start = 0
			scene:OnDrag(function()
				start = options.Fov()
			end, function(columns)
				if columns ~= 0 then
					options.SetFov(start - columns * DRAG)
				end
			end)
		end,
	}
end
end

modules["Raven"] = function()
--[[
	Raven: the bird that carries the notifications. The sign on the left shows the message as it
	is typed. scene:Send(deliver) makes the raven take off with the letter; deliver() runs when
	it has left the picture. If the raven is away or cannot be seen, deliver() runs at once.
]]

local Core = import("Core")

local BRANCH = 34 -- the row the raven sits on
local PERCH = -56 -- from the right side
local LEAVE_TIME, AWAY_TIME, RETURN_TIME = 0.95, 1.1, 1.0
local FLAP = 0.07
local SIGN_FROM = 130 -- a narrower picture has room for the raven only

local BODY = {
	"........00BB0...",
	"......00BCBB0...",
	".....0BCCBBB00..",
	"....0BCCBBBB00..",
	"...00BCBBBB000..",
	"..000BBBBB0000..",
	".000000BBB000...",
	"0000..000000....",
	"000......0.0....",
	".........0.0....",
	"........00.00...",
}
local HEAD = {
	"..0000....",
	".0BBB00...",
	".0BBB0000.",
	".00BB00000",
	"..00000...",
}
local FLYING = {
	"..............0000...",
	"00..0000000000BB0000.",
	"000000BBBBBBBB00000000",
	"00..00000BBB0000.....",
	"......0000000........",
}
local WINGS = {
	{
		"00..........",
		"0000........",
		".000000.....",
		".0BB0000....",
		"..0BBB000...",
		"...0BBB000..",
		"....0BBB000.",
	},
	{
		"000000000...",
		".00BBBBB000.",
		"...0BBBBB000",
	},
	{
		"...0BBBB000.",
		"...0BBB00...",
		"..0BBB00....",
		"..0BB00.....",
		".0000.......",
		".00.........",
	},
}
local WING_PLACES = { { 3, -6 }, { 2, 0 }, { 3, 2 } }
local LETTER = {
	"AAAAAAA",
	"A9AAA9A",
	"AA9A9AA",
	"AAA9AAA",
}
local POSES = { { 0, 0 }, { 0, 0 }, { 1, 0 }, { 0, 1 }, { 0, 0 }, { -1, 0 } }

for index, row in ipairs(FLYING) do -- every row of a sprite has the same length
	FLYING[index] = row .. string.rep(".", 22 - #row)
end

local function build(scene)
	for _, band in ipairs({ { 0, 10, "4" }, { 10, 9, "5" }, { 19, 9, "6" }, { 28, 20, "7" } }) do
		scene:Rect(scene.Middle, -170, band[1], 340, band[2], band[3])
	end
	for index = 1, 22 do
		local size = index % 6 == 0 and 1 or 0.67
		scene:Rect(scene.Middle, scene.scatter(index, 1) * 270 - 135, scene.scatter(index, 2) * 27 + 1, size, size, index % 3 == 0 and "E" or "A")
	end

	-- the moon and the clouds that pass in front of it
	local glow = scene:Shapes(scene.Right, scene.disc(24, "D"), -48, 22)
	for _, frame in ipairs(glow.Frames) do
		frame.BackgroundTransparency = 0.93
	end
	scene:Shapes(scene.Right, scene.disc(18, "9"), -48, 22)
	scene:Shapes(scene.Right, scene.disc(17, "A"), -48, 22)
	for _, crater in ipairs({ { -60, 12, 5, 4 }, { -40, 9, 4, 3 }, { -37, 24, 6, 5 }, { -58, 27, 3, 2 }, { -48, 15, 2, 2 } }) do
		scene:Rect(scene.Right, crater[1], crater[2], crater[3], crater[4], "9")
	end
	local clouds = {}
	for index, y in ipairs({ 8, 17, 28 }) do
		local group = scene:Group(scene.Right)
		for part, cloud in ipairs({ { 0, 0, 30, 1 }, { 5, 1, 34, 1 }, { 11, -1, 12, 1 } }) do
			local frame = scene:Rect(group, cloud[1], cloud[2], cloud[3], cloud[4], part == 2 and "6" or "8")
			frame.BackgroundTransparency = 0.25
		end
		clouds[index] = { group = group, y = y, speed = 1.2 + index * 0.5, start = index * 47 }
	end

	scene:Shapes(scene.Middle, scene.ridge(-170, 170, 48, "3", function(x)
		return 43 - 2.5 * math.sin(x * 0.07) - 1.5 * math.sin(x * 0.19 + 1)
	end))

	-- the tree on the right with the long branch
	for _, wood in ipairs({
		{ -9, 0, 9, 48 }, { -10, 8, 1, 16 }, { -11, 24, 2, 24 }, { -13, 38, 2, 10 }, { -16, 43, 3, 5 }, { -20, 46, 4, 2 },
		{ -26, 32, 26, 4 }, { -46, 33, 22, 3 }, { -66, 34, 22, 2 }, { -78, 35, 14, 1 }, { -84, 34, 7, 1 },
		{ -72, 30, 1, 4 }, { -73, 28, 1, 3 }, { -30, 28, 2, 5 }, { -32, 25, 2, 4 }, { -33, 22, 1, 4 },
		{ -64, 36, 1, 4 }, { -65, 39, 1, 2 }, { -38, 36, 2, 3 }, { -39, 38, 1, 4 }, { -14, 36, 6, 3 },
		{ -16, 6, 8, 3 }, { -22, 4, 8, 2 }, { -29, 2, 8, 2 }, { -12, 28, 4, 4 },
	}) do
		scene:Rect(scene.Right, wood[1], wood[2], wood[3], wood[4], "1")
	end
	for _, bark in ipairs({
		{ -45, 33, 19, 0.34 }, { -65, 34, 20, 0.34 }, { -8, 4, 0.67, 14 }, { -9, 26, 0.67, 15 },
		{ -5, 10, 0.67, 9 }, { -6, 30, 0.67, 12 }, { -3, 22, 0.67, 10 },
	}) do
		scene:Rect(scene.Right, bark[1], bark[2], bark[3], bark[4], "5")
	end

	-- the sign with the message
	local sign = scene:Group(scene.Left, 2)
	local board = scene:Group(sign)
	local chains = { scene:Rect(sign, 0, 0, 0, 0, "8"), scene:Rect(sign, 0, 0, 0, 0, "8") }
	local paper = { scene:Rect(board, 0, 0, 0, 0, "7"), scene:Rect(board, 0, 0, 0, 0, "A"), scene:Rect(board, 0, 0, 0, 0, "9") }
	local text = scene:Text("Strong", "Left", 0, 0, 0, "Background")
	text.Parent = board
	text.TextXAlignment = Enum.TextXAlignment.Center
	local boardWidth = 0

	scene.Layout = function(columns)
		sign.Visible = columns >= SIGN_FROM
		boardWidth = math.floor(math.clamp(columns * 0.42, 38, 92))
		scene:Put(paper[1], 0, 0, boardWidth, 16)
		scene:Put(paper[2], 1, 1, boardWidth - 2, 14)
		scene:Put(paper[3], 1, 14, boardWidth - 2, 1)
		text.Position = UDim2.fromOffset(4 * scene.Cell, 2 * scene.Cell)
		text.Size = UDim2.fromOffset((boardWidth - 8) * scene.Cell, 12 * scene.Cell)
	end

	-- the raven, sitting and flying
	local perched = scene:Group(scene.Right, 3)
	scene:Sprite(perched, BODY, 0, 4)
	local head = scene:Group(perched)
	scene:Sprite(head, HEAD, 0, 0)
	local eye = scene:Rect(head, 4, 2, 1, 1, "F")
	local flying = scene:Group(scene.Right, 3)
	flying.Visible = false
	scene:Sprite(flying, FLYING, 0, 0)
	scene:Rect(flying, 16, 1, 1, 1, "F")
	local wings = {}
	for index, wing in ipairs(WINGS) do
		local place = WING_PLACES[index]
		wings[index] = scene:Sprite(flying, wing, place[1], place[2], 2).Instance
	end
	local letter = scene:Sprite(flying, LETTER, 9, 6).Instance

	local state, since = "perched", 0
	local flap, sinceFlap = 1, 0
	local pose, nextPose = 1, 0
	local delivery

	local function enter(name)
		state, since = name, 0
		perched.Visible = name == "perched"
		flying.Visible = name == "leaving" or name == "returning"
		letter.Visible = name == "leaving"
	end
	enter("perched")

	local function fly(x, y, deltaTime)
		scene:Put(flying, x, y)
		sinceFlap = sinceFlap + deltaTime
		if sinceFlap > FLAP then
			sinceFlap, flap = 0, flap % 4 + 1
		end
		for index, wing in ipairs(wings) do
			wing.Visible = index == (flap == 4 and 2 or flap)
		end
	end

	local function sit(deltaTime, time)
		nextPose = nextPose - deltaTime
		if nextPose <= 0 then
			pose = pose % #POSES + 1
			nextPose = 0.7 + pose * 13 % 5 * 0.5
		end
		local breath = math.sin(time * 2.2) > 0 and 0.34 or 0
		scene:Put(perched, PERCH, BRANCH - 15)
		scene:Put(head, 7 + POSES[pose][1], POSES[pose][2] + breath)
		eye.BackgroundColor3 = scene.Colors[time % 3.4 < 0.13 and "0" or "F"]
	end

	scene.Step = function(deltaTime, time)
		since = since + deltaTime
		local sway = math.sin(time * 0.9) * 0.8
		for index, chain in ipairs(chains) do
			local x = 12 + (index == 1 and 5 or boardWidth - 6)
			scene:Put(chain, x + sway * 0.5, 0, 0.67, 14)
		end
		scene:Put(board, 12 + sway, 14 + math.abs(sway) * 0.2)
		for _, cloud in ipairs(clouds) do
			local span = scene.Columns + 60
			scene:Put(cloud.group, -((cloud.start + time * cloud.speed) % span), cloud.y)
		end

		if state == "perched" then
			sit(deltaTime, time)
		elseif state == "leaving" then
			local share = since / LEAVE_TIME
			local way = share * share * 0.6 + share * 0.4
			fly(PERCH - 2 + way * 70, BRANCH - 12 - math.sin(share * 2.6) * 9, deltaTime)
			if share >= 1 then
				enter("away")
				delivery()
			end
		elseif state == "away" then
			if since >= AWAY_TIME then
				enter("returning")
			end
		else
			local share = math.min(1, since / RETURN_TIME)
			local way = 1 - (1 - share) * (1 - share)
			fly(Core.lerp(-scene.Columns - 24, PERCH - 2, way), Core.lerp(-6, BRANCH - 11, way * way), deltaTime)
			if share >= 1 then
				enter("perched")
			end
		end
	end

	function scene:SetMessage(message)
		text.Text = message
	end

	function scene:Send(deliver)
		if state ~= "perched" or not scene.Instance.Visible then
			deliver()
			return
		end
		delivery = deliver
		enter("leaving")
		fly(PERCH - 2, BRANCH - 12, 0)
	end
end

return { Rows = 48, Build = build }
end

modules["Valley"] = function()
--[[
	Valley: a small copy of the real Lighting. Time moves the sun and the moon, colours the sky
	and turns the shadows; brightness, exposure, ambient light, fog and shadows act on it as they
	do on the world. Dragging sideways moves the sun, and with it the time.

		Valley({ SetTime = function(hours) end })
]]

local Lighting = game:GetService("Lighting")

local Core = import("Core")

local GROUND = 36
local REACH = 170
local FOLLOW = 8
local ARC = 0.84 -- share of the width the sun crosses in twelve hours

local function colors(list)
	local result = {}
	for hex in string.gmatch(list, "%S+") do
		table.insert(result, Color3.fromHex(hex))
	end
	return result
end

-- the sky from the top down, then far hills, near hills, ground, stone and its dark side
local NIGHT = colors("#07070B #0A0A10 #0D0E14 #12131B #1C1D29 #181924 #12131B #0D0E14 #3B3847 #26242E")
local DUSK = colors("#26242E #3B3847 #545063 #726D82 #A79FB0 #545063 #3B3847 #26242E #726D82 #3B3847")
local DAY = colors("#565C73 #667089 #7A8298 #8F9CB4 #A8B8D0 #7A8298 #565C73 #474C61 #908BA0 #545063")
local FOG = { 0, 0, 0.15, 0.4, 0.75, 0.95, 0.8, 0.45, 0.35, 0.35 } -- how much fog reaches each of them
local BANDS = { { 0, 9 }, { 9, 8 }, { 17, 7 }, { 24, 6 }, { 30, 6 } }

local STONES = { { -112, 0 }, { -84, 4 }, { -58, 1 }, { -31, 5 }, { -8, 2 }, { 21, 4 }, { 47, 1 }, { 76, 5 }, { 104, 2 }, { 130, 4 } }
local CHAPEL = {
	"....0....",
	"...000...",
	"....0....",
	"...000...",
	"..00000..",
	".0000000.",
	".0000000.",
	".0000000.",
	".0000000.",
}

local function clock(hours)
	local minutes = Core.round(hours * 60) % 1440
	return string.format("%02d:%02d", math.floor(minutes / 60), minutes % 60)
end

local function scaled(color, factor)
	return Color3.new(math.min(1, color.R * factor), math.min(1, color.G * factor), math.min(1, color.B * factor))
end

return function(options)
	return {
		Rows = 48,
		Build = function(scene)
			local middle = scene.Middle
			local layers = {} -- frames that share a colour, in the order of NIGHT
			for index, band in ipairs(BANDS) do
				layers[index] = { scene:Rect(middle, -REACH, band[1], REACH * 2, band[2], "0") }
			end

			local stars = {}
			for index = 1, 30 do
				local size = index % 5 == 0 and 1 or 0.67
				local y = 1 + scene.scatter(index, 1) * 26
				stars[index] = { frame = scene:Rect(middle, 0, y, size, size, "E"), x = scene.scatter(index, 2) - 0.5, y = y }
			end
			local sun = scene:Group(middle)
			local halo = scene:Shapes(sun, scene.disc(10, "F"))
			scene:Shapes(sun, scene.disc(5, "F"))
			local moon = scene:Group(middle)
			scene:Shapes(moon, scene.disc(6, "A"))
			for _, crater in ipairs({ { -3, -2, 3, 2 }, { 1, 1, 2, 2 }, { -2, 3, 2, 1 } }) do
				scene:Rect(moon, crater[1], crater[2], crater[3], crater[4], "9")
			end

			layers[6] = scene:Shapes(middle, scene.ridge(-REACH, REACH, GROUND, "0", function(x)
				return 26 - 4 * math.sin(x * 0.04 + 0.6) - 2.4 * math.sin(x * 0.093)
			end)).Frames
			layers[7] = scene:Sprite(middle, CHAPEL, 70, 20).Frames
			for _, frame in ipairs(scene:Shapes(middle, scene.ridge(-REACH, REACH, GROUND + 1, "0", function(x)
				return 31 - 2.6 * math.sin(x * 0.06 + 2.4) - 1.6 * math.sin(x * 0.15 + 1)
			end)).Frames) do
				table.insert(layers[7], frame)
			end
			local windows = { scene:Rect(middle, 73, 26, 1, 2, "E"), scene:Rect(middle, 75, 26, 1, 2, "E") }
			layers[8] = { scene:Rect(middle, -REACH, GROUND, REACH * 2, 12, "0") }

			layers[9], layers[10] = {}, {}
			local shadows = {}
			for index, stone in ipairs(STONES) do
				local x, y = stone[1], GROUND + stone[2]
				for row = 1, 3 do
					table.insert(shadows, { frame = scene:Rect(middle, x, y + row, 6, 1, "0"), x = x, y = y + row, row = row })
				end
				if index % 3 == 0 then
					table.insert(layers[9], scene:Rect(middle, x + 2, y - 9, 2, 10, "0"))
					table.insert(layers[9], scene:Rect(middle, x, y - 7, 6, 2, "0"))
					table.insert(layers[10], scene:Rect(middle, x + 3, y - 9, 1, 10, "0"))
				else
					table.insert(layers[9], scene:Rect(middle, x + 1, y - 8, 4, 1, "0"))
					table.insert(layers[9], scene:Rect(middle, x, y - 7, 6, 8, "0"))
					table.insert(layers[10], scene:Rect(middle, x + 5, y - 7, 1, 8, "0"))
					table.insert(layers[10], scene:Rect(middle, x + 1, y - 5, 3, 1, "0"))
				end
			end

			local caption = scene:Text("Small", "Left", 10, 4, 240, "Text")
			caption.Text = "Drag to change the time"
			local time = scene:Text("Strong", "Right", 10, 4, 80, "Text")

			local shown, night
			local function read()
				return {
					ClockTime = Lighting.ClockTime,
					Brightness = Lighting.Brightness,
					ExposureCompensation = Lighting.ExposureCompensation,
					-- 0: clear, 1: fog up to the nearest stones
					Fog = math.clamp(1 - math.log(math.max(Lighting.FogEnd, 50) / 50) / math.log(100), 0, 1),
					Shadows = Lighting.GlobalShadows and 1 or 0,
					Ambient = Lighting.Ambient,
					FogColor = Lighting.FogColor,
				}
			end

			local function draw()
				local hours = shown.ClockTime % 24
				local height = math.sin((hours - 6) / 12 * math.pi) -- 1 at noon, -1 at midnight
				local day = math.clamp((height + 0.1) / 0.5, 0, 1)
				local dusk = math.max(0, 1 - math.abs(height - 0.05) / 0.4)
				local exposure = 2 ^ (shown.ExposureCompensation * 0.45)
				local light = exposure * math.clamp((math.max(shown.Brightness, 0) / 2) ^ 0.35, 0.4, 1.8)
				night = 1 - day

				for index, frames in ipairs(layers) do
					local color = Core.mix(Core.mix(NIGHT[index], DAY[index], day), DUSK[index], dusk * 0.8)
					color = scaled(color, index <= #BANDS and exposure or light)
					if index > #BANDS then
						color = Core.mix(color, shown.Ambient, index == 10 and 0.3 or 0.12)
					end
					color = Core.mix(color, shown.FogColor, FOG[index] * shown.Fog)
					for _, frame in ipairs(frames) do
						frame.BackgroundColor3 = color
					end
				end

				local up = hours >= 6 and hours < 18
				local share = (up and hours - 6 or (hours - 18) % 24) / 12
				local x = (share - 0.5) * scene.Columns * ARC
				local y = GROUND - math.sin(share * math.pi) * 27
				sun.Visible, moon.Visible = up, not up
				scene:Put(up and sun or moon, x, y)
				for _, frame in ipairs(halo.Frames) do
					frame.BackgroundTransparency = 1 - math.clamp(0.14 * light, 0.05, 0.3)
				end

				local length = math.clamp((0.5 - share) * -26, -13, 13)
				local ground = layers[8][1].BackgroundColor3
				for _, shadow in ipairs(shadows) do
					scene:Put(shadow.frame, shadow.x + length * shadow.row / 3, shadow.y)
					shadow.frame.BackgroundColor3 = scaled(ground, 0.55)
					shadow.frame.BackgroundTransparency = 1 - shown.Shadows * (up and 0.9 or 0.45)
				end
				for _, window in ipairs(windows) do
					window.BackgroundTransparency = math.clamp(1 - night * (1 - shown.Fog * 0.8), 0, 1)
				end
				time.Text = clock(hours)
			end


			local function twinkle(now)
				for index, star in ipairs(stars) do
					local pulse = 0.65 + 0.35 * math.sin(now * (0.6 + index % 4 * 0.3) + index)
					local visible = night * (1 - shown.Fog * 0.6) * pulse
					star.frame.BackgroundTransparency = 1 - Core.round(visible * 20) / 20
				end
			end


			scene.Layout = function(columns)
				shown = shown or read()
				for _, star in ipairs(stars) do
					scene:Put(star.frame, star.x * columns, star.y)
				end
				draw()
				twinkle(0)
			end

			scene.Step = function(deltaTime, now)
				local target, moved = read(), false
				-- the shorter way around the clock
				local ahead = (target.ClockTime - shown.ClockTime + 12) % 24 - 12
				target.ClockTime = shown.ClockTime + ahead
				local share = scene.Window.Motion.Enabled and 1 - math.exp(-FOLLOW * deltaTime) or 1
				for key, value in pairs(target) do
					local current = shown[key]
					if typeof(value) == "Color3" then
						if current ~= value then
							moved = true
							local gap = math.max(math.abs(current.R - value.R), math.abs(current.G - value.G), math.abs(current.B - value.B))
							shown[key] = gap < 0.004 and value or Core.mix(current, value, share)
						end
					elseif current ~= value then
						moved = true
						shown[key] = math.abs(current - value) < 0.002 and value or Core.lerp(current, value, share)
					end
				end
				if moved then
					draw()
				end
				if moved or night > 0 then
					twinkle(now)
				end
			end

			local start = 0
			scene:OnDrag(function()
				start = Lighting.ClockTime
			end, function(columns)
				if columns ~= 0 then
					options.SetTime((start + columns / (scene.Columns * ARC) * 12) % 24)
				end
			end)
		end,
	}
end
end

modules["NovaAdapter"] = function()
local ReaperUI = import("ReaperUI")
local Window = import("Window")
local Binding = import("Binding")
local Section = import("Section")
local Core = import("Core")
local Look = import("Look")
local Theme = import("Theme")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local Icons = import("Icons")
local Crypt = import("Crypt")
local Graveyard = import("Graveyard")
local Raven = import("Raven")
local Valley = import("Valley")
local GothicTabs = import("GothicTabs")

local Adapter = { ReaperUI = ReaperUI, Binding = Binding }
Adapter.Extra = Extra
Adapter.PixelIcons = ExtraIcons
Adapter.Accents = {
	Violet = Color3.fromRGB(158, 176, 204),
	Ocean = Color3.fromRGB(158, 176, 204),
	Mint = Color3.fromRGB(107, 163, 139),
	Sakura = Color3.fromRGB(201, 74, 90),
	Amber = Color3.fromRGB(158, 176, 204),
	Coral = Color3.fromRGB(201, 74, 90),
	Lime = Color3.fromRGB(107, 163, 139),
	Cyber = Color3.fromRGB(158, 176, 204),
}

local Controls = {}
Controls.__index = Controls

local VOID, BG, PANEL, LINE = Color3.fromHex("#050507"), Color3.fromHex("#0B0C10"), Color3.fromHex("#12151E"), Color3.fromHex("#1F212B")
local ICE, GLINT, CYAN, DIM = Color3.fromHex("#9EB0CC"), Color3.fromHex("#D6E4FF"), Color3.fromHex("#5CE1E6"), Color3.fromHex("#5C6478")
local CARD_W, GAP = 286, 8
local ControlsSection = {}
ControlsSection.__index = ControlsSection
setmetatable(ControlsSection, { __index = Section })

local function controlsNew(class, parent, props)
    local object = Instance.new(class)
    for key, value in pairs(props) do
        object[key] = value
    end
    object.Parent = parent
    return object
end

local function controlsFrame(parent, x, y, width, height, color, z)
    return controlsNew("Frame", parent, {
        Position = UDim2.fromOffset(x, y),
        Size = UDim2.fromOffset(width, height),
        BackgroundColor3 = color,
        BorderSizePixel = 0,
        ZIndex = z,
    })
end

local function controlsText(parent, value, size, color, z, props)
    local label = controlsNew("TextLabel", parent, {
        BackgroundTransparency = 1,
        Text = tostring(value or ""),
        TextSize = size,
        TextColor3 = color,
        Font = Enum.Font.Code,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Center,
        TextTruncate = Enum.TextTruncate.AtEnd,
        ZIndex = z,
    })
    for key, item in pairs(props or {}) do
        label[key] = item
    end
    return label
end

local function controlsPress(input)
    return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
end

function Controls.new(parent, options)
    options = options or {}
    local embedded = options.embedded == true
    local z = (parent.ZIndex or 1) + 1
    local root = controlsNew("ScrollingFrame", parent, {
        Name = "VavilonControls",
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Size = embedded and UDim2.new(1, 0, 0, 0) or UDim2.fromScale(1, 1),
        CanvasSize = UDim2.new(),
        ScrollBarThickness = embedded and 0 or 3,
        ScrollBarImageColor3 = ICE,
        ScrollingEnabled = not embedded,
        ScrollingDirection = Enum.ScrollingDirection.Y,
        LayoutOrder = 2,
        ZIndex = z,
    })
    local self = setmetatable({
        root = root,
        z = z,
        sections = {},
        conns = {},
        drags = {},
        rows = {},
        cleanups = {},
        alive = true,
        embedded = embedded,
        tab = options.tab,
    }, Controls)
    self:_watch(root:GetPropertyChangedSignal("AbsoluteSize"), function()
        self:_layout()
    end)
    self:_watch(root.Destroying, function()
        self:Destroy()
    end)
    self:_layout()
    return self
end

function Controls:_watch(signal, callback)
    local connection = signal:Connect(callback)
    table.insert(self.conns, connection)
    return connection
end

function Controls:_layout()
    if not self.alive or self._layingOut then return end
    self._layingOut = true
    local width = self.root.AbsoluteSize.X
    if width <= 0 then
        width = self.tab and self.tab._width or (CARD_W * 2 + GAP * 3)
    end
    local columns = width >= 520 and 2 or 1
    local cardWidth = columns == 2 and math.floor((width - GAP * 3) / 2) or width - GAP * 2
    local fullCardWidth = width - GAP * 2
    cardWidth = math.max(1, cardWidth)
    fullCardWidth = math.max(1, fullCardWidth)
    local left = GAP
    local heights = {}
    for index = 1, columns do
        heights[index] = GAP
    end
    for _, section in ipairs(self.sections) do
        local full = columns == 1 or section.fullWidth == true
        local sectionWidth = full and fullCardWidth or cardWidth
        local column = 1
        local y
        if full then
            y = math.max(heights[1], heights[2] or 0)
        else
            column = columns == 2 and heights[2] < heights[1] and 2 or 1
            y = heights[column]
        end
        section.frame.Position = UDim2.fromOffset(left + (column - 1) * (cardWidth + GAP), y)
        section.frame.Size = UDim2.fromOffset(sectionWidth, section.height)
        if full then
            heights[1] = y + section.height + GAP
            if columns == 2 then heights[2] = heights[1] end
        else
            heights[column] = y + section.height + GAP
        end
    end
    local canvasHeight = math.max(heights[1], heights[2] or 0)
    self.root.CanvasSize = UDim2.fromOffset(0, canvasHeight)
    if self.embedded then
        self.root.Size = UDim2.new(1, 0, 0, canvasHeight)
    end
    self._layingOut = false
end

function Controls:_endDrag()
    for _, connection in ipairs(self.drags) do
        pcall(function()
            connection:Disconnect()
        end)
    end
    table.clear(self.drags)
    if self.alive then
        self.root.ScrollingEnabled = not self.embedded
    end
end

function Controls:Destroy()
    if not self.alive then return end
    self.alive = false
    self:_endDrag()
    for _, connection in ipairs(self.conns) do
        pcall(function()
            connection:Disconnect()
        end)
    end
    table.clear(self.conns)
    for _, row in ipairs(self.rows) do
        if row and row.Parent then
            pcall(function()
                row:Destroy()
            end)
        end
    end
    table.clear(self.rows)
    for _, cleanup in ipairs(self.cleanups) do
        pcall(cleanup)
    end
    table.clear(self.cleanups)
    table.clear(self.sections)
    if self.root then
        pcall(function()
            self.root:Destroy()
        end)
    end
end

function Controls:Section(title, options)
    if type(title) == "table" then
        options = title
        title = options.Name
    end
    options = options or {}
    local z = self.z + 1
    local card = controlsFrame(self.root, 0, 0, CARD_W, 32, BG, z)
    card.Name = tostring(title or "Section")
    controlsNew("UIStroke", card, { Color = LINE })
    controlsNew("Frame", card, {
        Position = UDim2.fromOffset(1, 1),
        Size = UDim2.new(1, -2, 0, 1),
        BackgroundColor3 = ICE,
        BackgroundTransparency = 0.45,
        BorderSizePixel = 0,
        ZIndex = z + 1,
    })
    controlsFrame(card, 9, 9, 3, 12, CYAN, z + 1)
    controlsText(card, title, 12, GLINT, z + 1, {
        Position = UDim2.fromOffset(18, 7),
        Size = UDim2.new(1, -26, 0, 16),
    })
    controlsNew("Frame", card, {
        Position = UDim2.fromOffset(8, 27),
        Size = UDim2.new(1, -16, 0, 1),
        BackgroundColor3 = LINE,
        BorderSizePixel = 0,
        ZIndex = z + 1,
    })
    for _, corner in ipairs({ { 0, 0 }, { 1, 0 }, { 0, 1 }, { 1, 1 } }) do
        local cx, cy = corner[1], corner[2]
        controlsNew("Frame", card, {
            Position = UDim2.new(cx, cx == 1 and -6 or 0, cy, cy == 1 and -2 or 0),
            Size = UDim2.fromOffset(6, 2),
            BackgroundColor3 = ICE,
            BorderSizePixel = 0,
            ZIndex = z + 2,
        })
        controlsNew("Frame", card, {
            Position = UDim2.new(cx, cx == 1 and -2 or 0, cy, cy == 1 and -6 or 0),
            Size = UDim2.fromOffset(2, 6),
            BackgroundColor3 = ICE,
            BorderSizePixel = 0,
            ZIndex = z + 2,
        })
    end
    local section = setmetatable({
        page = self,
        frame = card,
        height = 36,
        fullWidth = options.fullWidth == true,
        z = z + 1,
        Tab = self.tab,
        Window = self.tab and self.tab.Window,
        List = card,
        Instance = card,
        _order = 0,
    }, ControlsSection)
    table.insert(self.sections, section)
    self:_layout()
    return section
end

function ControlsSection:_nextOrder()
    self._order += 1
    return self._order
end

function ControlsSection:_row(height)
    height = tonumber(height) or 22
    local row = controlsNew("Frame", self.frame, {
        Name = "Row",
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(9, self.height - 4),
        Size = UDim2.new(1, -18, 0, height),
        ZIndex = self.z,
    })
    self.height += height + 2
    table.insert(self.page.rows, row)
    self.page:_layout()
    return row
end

function ControlsSection:_autoRow()
    local row = self:_row(0)
    row.AutomaticSize = Enum.AutomaticSize.Y
    row.Size = UDim2.new(1, -18, 0, 0)
    local layout = Instance.new("UIListLayout")
    layout.FillDirection = Enum.FillDirection.Vertical
    layout.HorizontalAlignment = Enum.HorizontalAlignment.Left
    layout.VerticalAlignment = Enum.VerticalAlignment.Top
    layout.SortOrder = Enum.SortOrder.LayoutOrder
    layout.Padding = UDim.new(0, 4)
    layout.Parent = row
    local heights = { [row] = 0 }
    self.page:_watch(row:GetPropertyChangedSignal("AbsoluteSize"), function()
        local height = math.ceil(row.AbsoluteSize.Y)
        if heights[row] == height then return end
        self.height += height - heights[row]
        heights[row] = height
        self.page:_layout()
    end)
    return row
end

function ControlsSection:_legacyRow(height)
    local row = height == "auto" and self:_autoRow() or self:_row(height)
    if height ~= "auto" then
        local layout = Instance.new("UIListLayout")
        layout.FillDirection = Enum.FillDirection.Vertical
        layout.HorizontalAlignment = Enum.HorizontalAlignment.Left
        layout.VerticalAlignment = Enum.VerticalAlignment.Top
        layout.SortOrder = Enum.SortOrder.LayoutOrder
        layout.Padding = UDim.new(0, 4)
        layout.Parent = row
    end
    local adapter = setmetatable({
        Tab = self.Tab,
        Window = self.Window,
        Instance = self.frame,
        List = row,
        _order = 0,
        _controlsSection = self,
    }, { __index = Section })
    return row, adapter
end

function ControlsSection:_legacy(height, method, ...)
    local _, adapter = self:_legacyRow(height)
    return method(adapter, ...)
end

function ControlsSection:Toggle(name, default, callback, options)
    options = options or {}
    local z, page = self.z, self.page
    local row = self:_row(22)
    local value = default == true
    local hit = controlsNew("TextButton", row, {
        BackgroundTransparency = 1,
        Text = "",
        Size = UDim2.fromScale(1, 1),
        ZIndex = z + 1,
    })
    local modes = options.modes
    local label = controlsText(row, name, 12, ICE, z + 2, {
        Size = UDim2.new(1, modes and -90 or -26, 1, 0),
    })
    local box = controlsNew("Frame", row, {
        Position = UDim2.new(1, -18, 0, 2),
        Size = UDim2.fromOffset(18, 18),
        BackgroundColor3 = VOID,
        BorderSizePixel = 0,
        ZIndex = z + 2,
    })
    local border = controlsNew("UIStroke", box, { Color = LINE })
    local wax = controlsFrame(box, 7, 9, 4, 6, DIM, z + 3)
    controlsFrame(box, 4, 15, 10, 1, DIM, z + 3)
    controlsFrame(box, 8, 7, 1, 2, DIM, z + 3)
    local flame = {
        controlsFrame(box, 8, 3, 2, 5, CYAN, z + 4),
        controlsFrame(box, 7, 5, 4, 3, CYAN, z + 4),
        controlsFrame(box, 8, 6, 2, 2, GLINT, z + 5),
    }
    local modeButton
    local handle = {
        Instance = row,
        Value = value,
        DefaultValue = value,
        Mode = modes and modes[1] or "Toggle",
    }
    local function paint()
        for _, item in ipairs(flame) do
            item.Visible = value
        end
        wax.BackgroundColor3 = value and GLINT or DIM
        border.Color = value and ICE or LINE
        box.BackgroundColor3 = value and PANEL or VOID
        label.TextColor3 = value and GLINT or ICE
    end
    function handle:Get()
        return value
    end
    function handle:Set(nextValue, silent)
        if self ~= handle then
            silent = nextValue
            nextValue = self
        end
        value = nextValue == true
        handle.Value = value
        paint()
        if not silent and callback then
            callback(value)
        end
    end
    function handle:GetValue()
        return handle.Value
    end
    function handle:SetValue(nextValue, silent)
        if self ~= handle then
            silent = nextValue
            nextValue = self
        end
        handle:Set(nextValue, silent)
    end
    function handle:SetDisabled(disabled)
        if self ~= handle then disabled = self end
        disabled = disabled == true
        hit.Active = not disabled
        hit.AutoButtonColor = not disabled
        label.TextTransparency = disabled and 0.5 or 0
        if modeButton then
            modeButton.Active = not disabled
            modeButton.TextTransparency = disabled and 0.5 or 0
        end
    end
    function handle:SetMode(nextMode)
        if self ~= handle then
            nextMode = self
        end
        if not modes then return end
        local index = table.find(modes, nextMode)
        if not index then return end
        handle.Mode = nextMode
        if modeButton then
            modeButton.Text = nextMode
        end
        if options.onMode then
            options.onMode(nextMode)
        end
    end
    paint()
    registerControlHandle(self.Tab, handle)
    page:_watch(hit.Activated, function()
        handle:Set(not value)
    end)
    if modes and #modes > 0 then
        local index = table.find(modes, options.mode or options.initialMode) or 1
        handle.Mode = modes[index]
        modeButton = controlsNew("TextButton", row, {
            Position = UDim2.new(1, -86, 0, 2),
            Size = UDim2.fromOffset(62, 18),
            BackgroundColor3 = PANEL,
            BorderSizePixel = 0,
            AutoButtonColor = false,
            Font = Enum.Font.Code,
            TextSize = 11,
            TextColor3 = GLINT,
            Text = modes[index],
            ZIndex = z + 3,
        })
        controlsNew("UIStroke", modeButton, { Color = LINE, ApplyStrokeMode = Enum.ApplyStrokeMode.Border })
        page:_watch(modeButton.Activated, function()
            local window = self.Window
            if not window then return end
            local KeybindMenu = import("KeybindMenu")
            KeybindMenu.open(window, modeButton, {
                modes = modes,
                mode = handle.Mode,
                assign = false,
                onMode = function(nextMode) handle:SetMode(nextMode) end,
            })
        end)
    end
    if options.disabled then
        handle:SetDisabled(true)
    end
    return handle
end

function ControlsSection:Slider(name, min, max, default, step, callback, options)
    options = options or {}
    local z, page = self.z, self.page
    min = tonumber(min) or 0
    max = tonumber(max) or 100
    if max == min then max = min + 1 end
    step = tonumber(step) or 1
    if step <= 0 then step = 0.000001 end
    default = tonumber(default) or min
    local row = self:_row(30)
    local label = controlsText(row, name, 12, ICE, z + 1, {
        Size = UDim2.new(1, -56, 0, 16),
    })
    local readout = controlsNew("TextBox", row, {
        Position = UDim2.new(1, -54, 0, 0),
        Size = UDim2.fromOffset(54, 16),
        BackgroundTransparency = 1,
        Text = "",
        TextSize = 11,
        TextColor3 = GLINT,
        Font = Enum.Font.Code,
        TextXAlignment = Enum.TextXAlignment.Right,
        TextYAlignment = Enum.TextYAlignment.Center,
        TextTruncate = Enum.TextTruncate.AtEnd,
        ClearTextOnFocus = false,
        ZIndex = z + 2,
    })
    local track = controlsNew("TextButton", row, {
        Position = UDim2.fromOffset(0, 19),
        Size = UDim2.new(1, 0, 0, 8),
        BackgroundColor3 = VOID,
        BorderSizePixel = 0,
        AutoButtonColor = false,
        Text = "",
        ZIndex = z + 1,
    })
    controlsNew("UIStroke", track, { Color = LINE, ApplyStrokeMode = Enum.ApplyStrokeMode.Border })
    local fill = controlsNew("Frame", track, {
        BackgroundColor3 = ICE,
        BorderSizePixel = 0,
        ZIndex = z + 2,
        Position = UDim2.fromOffset(1, 2),
        Size = UDim2.fromOffset(0, 4),
    })
    local knob = controlsNew("Frame", track, {
        AnchorPoint = Vector2.new(0.5, 0.5),
        BackgroundColor3 = GLINT,
        BorderSizePixel = 0,
        Size = UDim2.fromOffset(5, 12),
        ZIndex = z + 3,
    })
    controlsNew("UIStroke", knob, { Color = CYAN, Transparency = 0.4 })
    for index = 1, 4 do
        controlsNew("Frame", track, {
            Position = UDim2.new(index / 5, 0, 0, 3),
            Size = UDim2.fromOffset(1, 2),
            BackgroundColor3 = DIM,
            BorderSizePixel = 0,
            ZIndex = z + 2,
        })
    end
    local decimals = 0
    while decimals < 4 and math.abs(step * 10 ^ decimals - math.floor(step * 10 ^ decimals + 0.5)) > 1e-6 do
        decimals += 1
    end
    local value
    local typing = false
    local handle = {
        Instance = row,
        Min = min,
        Max = max,
        Step = step,
        DefaultValue = default,
    }
    local function formatted(nextValue)
        if options.Format then
            return tostring(options.Format(nextValue))
        end
        return string.format("%." .. decimals .. "f", nextValue) .. tostring(options.Suffix or "")
    end
    function handle:Get()
        return value
    end
    function handle:Set(nextValue, silent)
        if self ~= handle then
            silent = nextValue
            nextValue = self
        end
        local numeric = tonumber(nextValue) or value or min
        numeric = math.clamp(numeric, min, max)
        local snapped = min + math.floor((numeric - min) / step + 0.5) * step
        if step >= 0.0001 then
            local factor = 10 ^ decimals
            snapped = math.floor(snapped * factor + 0.5) / factor
        end
        snapped = math.clamp(snapped, min, max)
        local changed = snapped ~= value
        value = snapped
        handle.Value = value
        local share = max > min and (value - min) / (max - min) or 0
        fill.Size = UDim2.new(share, -2 * share, 0, 4)
        knob.Position = UDim2.fromScale(share, 0.5)
        if not typing then
            readout.Text = formatted(value)
        end
        if changed and not silent and callback then
            callback(value)
        end
    end
    function handle:GetValue()
        return handle.Value
    end
    function handle:SetValue(nextValue, silent)
        if self ~= handle then
            silent = nextValue
            nextValue = self
        end
        handle:Set(nextValue, silent)
    end
    function handle:SetDisabled(disabled)
        if self ~= handle then disabled = self end
        disabled = disabled == true
        track.Active = not disabled
        readout.Active = not disabled
        label.TextTransparency = disabled and 0.5 or 0
        readout.TextTransparency = disabled and 0.5 or 0
    end
    handle.Set(default, true)
    registerControlHandle(self.Tab, handle)
    self.page:_watch(readout.Focused, function()
        typing = true
        readout.Text = options.Format and formatted(value) or tostring(value)
    end)
    self.page:_watch(readout.FocusLost, function()
        typing = false
        local text = readout.Text
        local parsed
        if options.Parse then
            parsed = options.Parse(text)
        else
            parsed = tonumber((string.gsub(string.gsub(text, ",", "."), "[^%d%.%-]", "")))
        end
        if parsed then
            handle.Set(parsed)
        else
            readout.Text = formatted(value)
        end
    end)
    local function from(input)
        local width = track.AbsoluteSize.X
        if width > 0 then
            handle.Set(min + (max - min) * math.clamp((input.Position.X - track.AbsolutePosition.X) / width, 0, 1))
        end
    end
    page:_watch(track.InputBegan, function(input)
        if not controlsPress(input) then return end
        page:_endDrag()
        from(input)
        table.insert(page.drags, UserInputService.InputChanged:Connect(function(changed)
            if changed.UserInputType == Enum.UserInputType.MouseMovement or changed.UserInputType == Enum.UserInputType.Touch then
                from(changed)
            end
        end))
        table.insert(page.drags, UserInputService.InputEnded:Connect(function(ended)
            if controlsPress(ended) then
                page:_endDrag()
            end
        end))
        page.root.ScrollingEnabled = false
    end)
    if options.disabled then
        handle.SetDisabled(true)
    end
    return handle
end

local function controlsButton(page, parent, name, callback, style, z, size)
    style = string.lower(tostring(style or "Secondary"))
    local background = PANEL
    local foreground = GLINT
    local border = LINE
    if style == "primary" then
        background = ICE
        foreground = VOID
        border = GLINT
    elseif style == "danger" or style == "dangersolid" then
        foreground = Color3.fromRGB(201, 74, 90)
        border = foreground
    end
    local button = controlsNew("TextButton", parent, {
        Size = size or UDim2.new(1, 0, 0, 30),
        BackgroundColor3 = background,
        BorderSizePixel = 0,
        AutoButtonColor = false,
        Font = Enum.Font.Code,
        TextSize = 12,
        TextColor3 = foreground,
        Text = tostring(name or ""),
        TextTruncate = Enum.TextTruncate.AtEnd,
        TextScaled = false,
        ZIndex = z,
    })
    local stroke = controlsNew("UIStroke", button, { Color = border, ApplyStrokeMode = Enum.ApplyStrokeMode.Border })
    local function paint(hovered)
        button.BackgroundColor3 = hovered and (style == "primary" and GLINT or Color3.fromRGB(20, 24, 36)) or background
        stroke.Color = hovered and (style == "primary" and GLINT or ICE) or border
    end
    page:_watch(button.MouseEnter, function()
        paint(true)
    end)
    page:_watch(button.MouseLeave, function()
        paint(false)
    end)
    page:_watch(button.Activated, function()
        if callback then
            callback(button)
        end
    end)
    return button
end

local function makeButtonHandle(button, tab, callback)
    local handle = { Instance = button, Button = button, Value = nil }
    function handle:Get() return nil end
    function handle:Set() end
    function handle:GetValue() return nil end
    function handle:SetValue() end
    function handle:SetText(value)
        button.Text = tostring(value or "")
    end
    function handle:SetDisabled(disabled)
        if self ~= handle then disabled = self end
        disabled = disabled == true
        button.Active = not disabled
        button.BackgroundTransparency = disabled and 0.5 or 0
    end
    function handle:_fire()
        if callback then callback(button) end
    end
    ensureControlHandle(tab, handle)
    local fields = { Instance = true, Button = true, Value = true }
    return setmetatable(handle, {
        __index = function(_, key)
            local value = button[key]
            if type(value) == "function" then
                return function(...) return value(button, ...) end
            end
            return value
        end,
        __newindex = function(_, key, value)
            if fields[key] or rawget(handle, key) ~= nil then
                rawset(handle, key, value)
            else
                button[key] = value
            end
        end,
    })
end

function ControlsSection:Button(name, callback, options)
    options = options or {}
    local row = self:_row(options.height or 24)
    local button = controlsButton(self.page, row, name, callback, options.style or options.Style, self.z + 1, UDim2.new(1, 0, 1, -2))
    return makeButtonHandle(button, self.Tab, callback)
end

function ControlsSection:AddToggle(label, initialValue, callback, description, modes, initialMode, onMode)
    if type(label) == "table" then
        local options = label
        local handle = self:Toggle(options.Name, options.Default, options.Callback, {
            modes = options.Modes or options.modes,
            mode = options.Mode or options.mode,
            onMode = options.OnMode or options.onMode,
            disabled = options.Disabled,
        })
        return handle
    end
    return self:Toggle(label, initialValue, callback, {
        modes = modes,
        mode = initialMode,
        onMode = onMode,
    })
end

function ControlsSection:AddSlider(label, minimum, maximum, initialValue, callback, format, step)
    if type(label) == "table" then
        local options = label
        return self:Slider(options.Name, options.Min, options.Max, options.Default, options.Step, options.Callback, {
            Suffix = options.Suffix,
            Format = options.Format,
            Parse = options.Parse,
            disabled = options.Disabled,
        })
    end
    minimum = tonumber(minimum) or 0
    maximum = tonumber(maximum) or 100
    if maximum == minimum then maximum = minimum + 1 end
    step = tonumber(step)
    if not step or step <= 0 then step = 0.000001 end
    initialValue = tonumber(initialValue) or minimum
    local formatFunction
    if type(format) == "string" then
        formatFunction = function(value)
            return string.format(format, value)
        end
    elseif type(format) == "function" then
        formatFunction = format
    else
        formatFunction = function(value)
            return string.format("%.2f", value)
        end
    end
    return self:Slider(label, minimum, maximum, initialValue, step, callback, { Format = formatFunction })
end

function ControlsSection:AddButton(text, style, callback, parent)
    if type(text) == "table" then
        local options = text
        local control = self:Button(options.Name, function()
            if options.Callback then
                options.Callback()
            end
        end, { style = options.Style or options.style or (options.Primary and "Primary" or "Secondary") })
        if options.Disabled then
            control:SetDisabled(true)
        end
        return control
    end
    if type(style) == "function" then
        callback = style
        style = "Secondary"
    end
    if parent then
        return controlsButton(self.page, parent, text, callback, style, self.z + 1)
    end
    return self:Button(text, callback, { style = style })
end

function ControlsSection:AddChoice(...)
    return self:_legacy(34, Section.AddChoice, ...)
end

function ControlsSection:AddDropdown(label, items, selectedIndex, callback)
    if type(label) == "table" then
        return self:_legacy(34, Section.AddDropdown, label)
    end
    items = items or {}
    selectedIndex = selectedIndex or 1
    local wrapper = { SelectedIndex = selectedIndex, SelectedValue = items[selectedIndex], Value = items[selectedIndex] }
    local control = self:_legacy(34, Section.AddDropdown, {
        Name = label,
        Options = items,
        Default = items[selectedIndex],
        Callback = function(value)
            local index = 1
            for itemIndex, item in ipairs(items) do
                if item == value then
                    index = itemIndex
                    break
                end
            end
            wrapper.SelectedIndex = index
            wrapper.SelectedValue = value
            wrapper.Value = value
            if callback then
                callback(index, value)
            end
        end,
    })
    wrapper.Instance = control.Instance
    ensureControlHandle(self.Tab, wrapper)
    function wrapper:Get()
        return self.SelectedValue
    end
    function wrapper:Set(value, silent)
        if self ~= wrapper then
            silent = value
            value = self
        end
        wrapper:SetValue(value, silent)
    end
    function wrapper:GetValue()
        return self.SelectedValue
    end
    function wrapper:SetValue(value, silent)
        for index, item in ipairs(items) do
            if item == value then
                self:SetSelectedIndex(index, silent)
                return
            end
        end
    end
    function wrapper:SetSelectedIndex(index, silent)
        index = math.clamp(math.floor(tonumber(index) or 1), 1, math.max(1, #items))
        self.SelectedIndex = index
        self.SelectedValue = items[index]
        self.Value = items[index]
        control:Set(items[index], silent)
    end
    function wrapper:SetDisabled(disabled)
        control:SetDisabled(disabled)
    end
    return wrapper
end

function ControlsSection:AddKeybind(...)
    return self:_legacy(36, Section.AddKeybind, ...)
end

function ControlsSection:AddColorPicker(label, initialColor, callback)
    if type(label) == "table" then
        return self:_legacy(34, Section.AddColorPicker, label)
    end
    local wrapper = { Value = initialColor, DefaultValue = initialColor }
    local control = self:_legacy(34, Section.AddColorPicker, {
        Name = label,
        Default = initialColor,
        Callback = function(color)
            wrapper.Value = color
            if callback then
                callback(color)
            end
        end,
    })
    wrapper.Instance = control.Instance
    ensureControlHandle(self.Tab, wrapper)
    function wrapper:Get()
        return self.Value
    end
    function wrapper:Set(value, silent)
        if self ~= wrapper then
            silent = value
            value = self
        end
        wrapper:SetValue(value, silent)
    end
    function wrapper:GetValue()
        return self.Value
    end
    function wrapper:SetValue(value, silent)
        self.Value = value
        control:Set(value, silent)
    end
    function wrapper:SetColor(value, silent)
        self.Value = value
        control:Set(value, silent)
    end
    function wrapper:SetDisabled(disabled)
        control:SetDisabled(disabled)
    end
    return wrapper
end

function ControlsSection:AddInput(options)
    return self:_legacy(34, Section.AddInput, options)
end

function ControlsSection:AddGraph(options)
    return self:_legacy(82, Section.AddGraph, options)
end

function ControlsSection:AddLabel(text, textSize, color, parent)
    if type(text) == "table" then
        if text.Parent then
            return Section.AddLabel(self, text)
        end
        return self:_legacy(32, Section.AddLabel, text)
    end
    if parent then
        return Section.AddLabel(self, text, textSize, color, parent)
    end
    return self:_legacy(32, Section.AddLabel, text, textSize, color, parent)
end

function ControlsSection:AddFixedLabel(text, textSize, color, parent)
    if parent then
        return Section.AddFixedLabel(self, text, textSize, color, parent)
    end
    return self:_legacy(32, Section.AddFixedLabel, text, textSize, color, parent)
end

function ControlsSection:AddTextBox(...)
    return self:_legacy(34, Section.AddTextBox, ...)
end

function ControlsSection:AddParagraph(options)
    return self:_legacy("auto", Section.AddParagraph, options)
end

function ControlsSection:AddDivider(options)
    return self:_legacy(16, Section.AddDivider, options)
end

function ControlsSection:AddInfoRow(...)
    return self:_legacy(30, Section.AddInfoRow, ...)
end

function ControlsSection:AddAvatarPreview(options)
    return self:_legacy(294, Section.AddAvatarPreview, options)
end

function ControlsSection:AddWeaponPreview(options)
    return self:_legacy(174, Section.AddWeaponPreview, options)
end

function ControlsSection:AddFovPreview(...)
    return self:_legacy(194, Section.AddFovPreview, ...)
end

function ControlsSection:AddHitboxPreview()
    return self:_legacy(194, Section.AddHitboxPreview)
end

function ControlsSection:AddScrollingList(height)
    return self:_legacy((tonumber(height) or 180) + 4, Section.AddScrollingList, height)
end

function ControlsSection:AddPlayerRow(playerName, items, selectedIndex, onSelect, onTag, player, parent)
    if parent then
        return Section.AddPlayerRow(self, playerName, items, selectedIndex, onSelect, onTag, player, parent)
    end
    return self:_legacy(40, Section.AddPlayerRow, playerName, items, selectedIndex, onSelect, onTag, player, parent)
end

function ControlsSection:AddPriorityPicker(getTag, setTag)
    return self:_legacy(224, Section.AddPriorityPicker, getTag, setTag)
end

function ControlsSection:AddFPSGraph()
    return self:_legacy(79, Section.AddFPSGraph)
end

function ControlsSection:AddAccentPresets(onChange)
    return self:_legacy(34, Section.AddAccentPresets, onChange)
end

Adapter.Controls = Controls
local PIXEL_ICONS = {
	VavilonCrosshair = {
		"....#....",
		"...###...",
		"..#.#.#..",
		".#..#..#.",
		"####.####",
		".#..#..#.",
		"..#.#.#..",
		"...###...",
		"....#....",
	},
	VavilonBullet = {
		"....#....",
		"...###...",
		"..#####..",
		".#######.",
		"..#####..",
		"...###...",
		"....#....",
		"...#.#...",
		"..#...#..",
	},
	VavilonSword = {
		"......##.",
		".....###.",
		"....###..",
		"...###...",
		"..###....",
		".###.....",
		"###......",
		"#..##....",
		"...##....",
	},
	VavilonFlame = {
		"....#....",
		"...##....",
		"..###.#..",
		".####.##.",
		".######..",
		"#######..",
		".#####...",
		"..###....",
		"...#.....",
	},
	VavilonBag = {
		"...###...",
		"..#...#..",
		".#######.",
		".#.....#.",
		".#..#..#.",
		".#..#..#.",
		".#.....#.",
		".#######.",
		".........",
	},
	VavilonSparkle = {
		"....#....",
		"....#....",
		"...###...",
		".#..#..#.",
		"..#####..",
		".#..#..#.",
		"...###...",
		"....#....",
		"....#....",
	},
	VavilonBrackets = {
		"##.....##",
		"#.......#",
		"#..###..#",
		"#..#.#..#",
		"#..###..#",
		"#.......#",
		"##.....##",
		".........",
		".........",
	},
	VavilonCloud = {
		".........",
		"...##....",
		"..####...",
		".######..",
		"#######.#",
		".#######.",
		"..#####..",
		".........",
		".........",
	},
	VavilonPuzzle = {
		"..###....",
		".#...#...",
		".#...####",
		".#......#",
		".#...####",
		".#...#...",
		"..###....",
		".........",
		".........",
	},
	VavilonShield = {
		".#######.",
		".#.....#.",
		".#..#..#.",
		".#..#..#.",
		".#...#.#.",
		".#....##.",
		"..#...#..",
		"...#.#...",
		"....#....",
	},
	VavilonPalette = {
		"..#####..",
		".#.....#.",
		"#..#.#..#",
		"#..#.#..#",
		"#...#...#",
		".#.....#.",
		"..#####..",
		"....##...",
		"...##....",
	},
	VavilonPerson = {
		"...###...",
		"..#...#..",
		"..#.#.#..",
		"...###...",
		"....#....",
		"..#####..",
		".##.#.##.",
		".#..#..#.",
		"....#....",
	},
	VavilonPlay = {
		"##.......",
		"###......",
		"####.....",
		"#####....",
		"######...",
		"#####....",
		"####.....",
		"###......",
		"##.......",
	},
	VavilonGear = {
		"..#...#..",
		"...#.#...",
		"..#####..",
		".##...##.",
		"##.....##",
		".##...##.",
		"..#####..",
		"...#.#...",
		"..#...#..",
	},
	VavilonFolder = {
		".........",
		".##...##.",
		".#.....#.",
		".#.....#.",
		".#######.",
		".#.....#.",
		".#.....#.",
		".#######.",
		".........",
	},
}

for name, shape in pairs(PIXEL_ICONS) do
	Icons.Shapes[name] = shape
end

local ICONS = {
	Overview = "Skull",
	Camera = "Eye",
	World = "Moon",
	Interface = "Sliders",
	["Silent Aim"] = "VavilonCrosshair",
	["Bullet Spread"] = "VavilonBullet",
	Combat = "VavilonSword",
	Rage = "VavilonFlame",
	Camlock = "VavilonSword",
	Hitbox = "VavilonBrackets",
	Orbit = "VavilonPuzzle",
	Resolver = "VavilonShield",
	Shop = "VavilonBag",
	Visuals = "VavilonSparkle",
	ESP = "VavilonBrackets",
	Misc = "VavilonPuzzle",
	Whitelist = "VavilonShield",
	["Skin Changer"] = "VavilonPalette",
	avatar = "VavilonPerson",
	Animations = "VavilonPlay",
	Settings = "VavilonGear",
	Configs = "VavilonFolder",
}

local function iconFor(name)
	return ICONS[name] or "Sliders"
end

local GOTHIC_PIXEL_ALIASES = {
    Hitbox = "Hitbox Expander",
    Rage = "Hitbox Expander",
    avatar = "Avatar",
    Combat = "Camlock",
    Orbit = "Misc",
}

local function gothicIcon(name)
    local pixelName = GOTHIC_PIXEL_ALIASES[name] or name
    return function(holder)
        ExtraIcons.Render(pixelName, holder, Color3.fromRGB(158, 176, 204))
    end
end

local function addTabMethods(tab, name, subtitle)
	tab.Name = name
	tab.Subtitle = subtitle
	tab._hop = { To = function() end, Set = function() end }
	tab._label.TextSize = 12
	function tab:_place(x, width, named, atOnce)
		self.Button.Size = UDim2.new(0, width, 1, 0)
		self._label.Visible = true
		self._label.Position = UDim2.fromOffset(34, 0)
		self._label.Size = UDim2.new(1, -38, 1, -1)
		local method = atOnce and "Set" or "To"
		self._x[method](self._x, x)
		self._iconX[method](self._iconX, 18)
	end
	tab._demoCleanups = {}
	function tab:_registerDemoCleanup(cleanup)
		if cleanup then table.insert(self._demoCleanups, cleanup) end
	end
	function tab:_getControls()
		if not self._controls or not self._controls.alive then
			self._controls = Controls.new(self._content, { embedded = true, tab = self })
			self._columns.Visible = false
			self._controlsDestroyed = nil
		end
		return self._controls
	end
	function tab:AddSection(options)
		if type(options) == "string" then
			options = { Name = options }
		end
		options = options or {}
		self._sections += 1
		return self:_getControls():Section(options.Name or "Section")
	end
	function tab:AddCard(title, column)
		self._sections += 1
		return self:_getControls():Section(title, { fullWidth = column == "full" })
	end
	function tab:ClearCards()
		for _, cleanup in ipairs(self._demoCleanups) do pcall(cleanup) end
		self._demoCleanups = {}
		if self.Scene then
			self.Window.Theme:Release(self.Scene.Instance)
			self.Scene.Instance:Destroy()
			self.Scene = nil
		end
		if self._controls then
			self._controls:Destroy()
			self._controls = nil
		end
		for _, side in ipairs({ "Left", "Right" }) do
			for _, child in ipairs(self[side]:GetChildren()) do
				child:Destroy()
			end
		end
		for _, child in ipairs(self._content:GetChildren()) do
			if child.Name == "FullCards" then child:Destroy() end
		end
		self._columns.Visible = false
		self._sections = 0
		self._controlRegistry = {}
		self._flames = {}
	end
	return tab
end

function Adapter.CreateWindow(self, options)
	options = options or {}
	local controller = ReaperUI.new({
		Title = options.Title or "Vavilon",
		Subtitle = options.Subtitle or "",
		Theme = options.Theme or "Reaper",
		ToggleKey = options.ToggleKey or Enum.KeyCode.F6,
	})
	local window = controller.Window
	window._controller = controller
	window.ScreenGui = window.Gui
	window.Accent = options.Accent or window.Theme:Color("Accent")
	window.UIScale = { Scale = 1 }
	window.OnClose = nil
	window.OnAccentChanged = nil

	local baseAddTab = window.AddTab
	local baseSelectTab = window.SelectTab
	local baseIsVisible = window.IsVisible
	local baseDestroy = window.Destroy

	window._tabScroll.Visible = false
	local gothicTabs = GothicTabs.new(window._strip, { tintIcons = true })
	gothicTabs.root.Name = "GothicTabs"
	gothicTabs.root.Position = UDim2.fromOffset(4, 4)
	gothicTabs.root.Size = UDim2.new(1, -8, 1, -8)
	gothicTabs.root.ZIndex = 10
	window._gothicTabs = gothicTabs

	function window:_fitTabs()
	end

	function window:_revealTab(tab)
		local controller = self._gothicTabs
		local entry = tab and controller and controller.tabs[tab.Name]
		if not entry then return end
		local root = controller.root
		local button = entry.button
		local visible = root.AbsoluteSize.X
		if visible <= 0 then return end
		local x = button.AbsolutePosition.X - root.AbsolutePosition.X + root.CanvasPosition.X
		local current = root.CanvasPosition.X
		if x < current then
			root.CanvasPosition = Vector2.new(x, 0)
		elseif x + button.AbsoluteSize.X > current + visible then
			root.CanvasPosition = Vector2.new(x + button.AbsoluteSize.X - visible, 0)
		end
	end

	function window:AddTab(name, subtitle, title)
		local options
		local tabSubtitle
		if type(name) == "table" then
			options = name
			if type(options.Icon) ~= "string" or not Icons.Shapes[options.Icon] then
				options.Icon = iconFor(options.Name)
			end
			tabSubtitle = options.Subtitle
		else
			options = { Name = name, Icon = iconFor(name) }
			tabSubtitle = subtitle
		end
		local tab = baseAddTab(self, options)
		local result = addTabMethods(tab, options.Name, tabSubtitle)
		local tabName = options.Name
		tab._gothicButton = gothicTabs:AddTab(tabName, gothicIcon(tabName), function()
			window:SelectTab(tab)
		end)
		if self._current == tab then gothicTabs:SetActive(tabName) end
		self:_fitTabs(true)
		return result
	end

	function window:SelectTab(tab, instant)
		local previous = self._current
		if previous and previous ~= tab and previous._controls then
			previous._controlsDestroyed = true
			previous:ClearCards()
		end
		baseSelectTab(self, tab)
		if self._gothicTabs and tab then
			self._gothicTabs:SetActive(tab.Name)
		end
		self:_revealTab(tab)
		if self._tabCallback then self._tabCallback(tab) end
	end

	function window:SetVisible(visible)
		self:setMenuVisible(visible == true, true, true)
	end

	function window:ToggleVisible()
		self:setMenuVisible(not self.isMenuOpen, false, true)
	end

	function window:IsVisible()
		return baseIsVisible(self)
	end

	function window:Destroy(keepGui)
		for _, tab in ipairs(self.Tabs or {}) do
			if tab._controls or tab.Scene or (tab._demoCleanups and #tab._demoCleanups > 0) then
				tab:ClearCards()
			end
		end
		if self._gothicTabs then
			self._gothicTabs:Destroy()
			self._gothicTabs = nil
		end
		baseDestroy(self, keepGui)
	end

	function window:FlashReaperEyes(color, duration)
		if self.Reaper then self.Reaper:FlashEyes(color, duration) end
	end

	function window:EmitReaperFlame()
		if not self.Reaper then return end
		local alarm = self.Reaper._eyeAlarm == true
		local color = alarm and Color3.fromRGB(201, 74, 90) or Color3.fromRGB(158, 176, 204)
		self.Reaper:FlashEyes(color, 0.12)
		local now = os.clock()
		if now - (self._lastReaperFlameAt or 0) >= 0.035 then
			self._lastReaperFlameAt = now
			self.Reaper:EmitFlame()
		end
	end

	function window:SetReaperAlarm(enabled)
		if self.Reaper then self.Reaper:SetEyeAlarm(enabled) end
	end

	function window:Toast(text, accent)
		self._controller:Notify({ Title = "Vavilon", Text = tostring(text), Duration = 3, Accent = accent })
	end

	function window:SetTheme(theme)
		if theme and theme.Accent then
			self.Accent = theme.Accent
			if self.OnAccentChanged then self.OnAccentChanged(self.Accent) end
		end
	end

	function window:SetBackground(name, customPath)
		self.Background = customPath or name
	end

	function window:_registerFPSCallback(callback)
		self._fpsCallback = callback
		if self._fpsConnection then return end
		local frames, elapsed = 0, 0
		self._fpsConnection = RunService.RenderStepped:Connect(function(deltaTime)
			frames = frames + 1
			elapsed = elapsed + deltaTime
			if elapsed >= 0.5 then
				if self._fpsCallback then self._fpsCallback(frames / elapsed) end
				frames, elapsed = 0, 0
			end
		end)
	end

	function window:_registerTabCallback(callback)
		self._tabCallback = callback
	end

	if options.Visible == false then controller:Hide() else controller:Show() end
	return window
end

local baseAddToggle = Section.AddToggle
local baseAddSlider = Section.AddSlider
local baseAddDropdown = Section.AddDropdown
local baseAddButton = Section.AddButton
local baseAddLabel = Section.AddLabel
local baseAddKeybind = Section.AddKeybind
local baseAddColorPicker = Section.AddColorPicker

function Section.AddToggle(self, label, initialValue, callback, description, modes, initialMode, onMode)
	if type(label) == "table" then return baseAddToggle(self, label) end
	local theme = self.Window.Theme
	local mode = initialMode
	if modes and #modes > 0 then
		local found = false
		for _, item in ipairs(modes) do
			if item == mode then found = true break end
		end
		if not found then mode = modes[1] end
	else
		mode = "Toggle"
	end
	local wrapper = { Value = initialValue == true, DefaultValue = initialValue == true, Mode = mode }
	local control = baseAddToggle(self, {
		Name = label,
		Default = wrapper.Value,
		Callback = function(value)
			wrapper.Value = value
			if callback then callback(value) end
		end,
	})
	wrapper.Instance = control.Instance
	function wrapper:Get() return self.Value end
	function wrapper:Set(value, silent)
		if self ~= wrapper then
			silent = value
			value = self
		end
		wrapper:SetValue(value, silent)
	end
	function wrapper:GetValue() return self.Value end
	function wrapper:SetValue(value, silent)
		self.Value = value == true
		control:Set(self.Value, silent)
	end
	ensureControlHandle(self.Tab, wrapper)
	function wrapper:SetDisabled(disabled) control:SetDisabled(disabled) end
	if modes and #modes > 0 then
		local modeButton = Core.new("TextButton", {
			Name = "Mode",
			Text = wrapper.Mode,
			TextSize = 12,
			Font = Enum.Font.Code,
			TextColor3 = theme:Color("Text"),
			BackgroundColor3 = Color3.fromRGB(14, 16, 22),
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.fromScale(0.78, 0.5),
			Size = UDim2.fromOffset(80, 24),
			Parent = control.Instance,
		})
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 0)
		corner.Parent = modeButton
		modeButton.Activated:Connect(function()
			local KeybindMenu = import("KeybindMenu")
			KeybindMenu.open(self.Window, modeButton, {
				modes = modes,
				mode = wrapper.Mode,
				assign = false,
				onMode = function(nextMode)
					wrapper.Mode = nextMode
					modeButton.Text = nextMode
					if onMode then onMode(nextMode) end
				end,
			})
		end)
	end
	return wrapper
end

function Section.AddSlider(self, label, minimum, maximum, initialValue, callback, format, step)
	if type(label) == "table" then return baseAddSlider(self, label) end
	minimum = tonumber(minimum) or 0
	maximum = tonumber(maximum) or 100
	if maximum == minimum then maximum = minimum + 1 end
	step = tonumber(step)
	if not step or step <= 0 then step = 0.000001 end
	local formatFn
	if type(format) == "string" then
		formatFn = function(value) return string.format(format, value) end
	elseif type(format) == "function" then
		formatFn = format
	else
		formatFn = function(value) return string.format("%.2f", value) end
	end
	initialValue = tonumber(initialValue) or minimum
	local wrapper = { Value = initialValue, DefaultValue = initialValue, Min = minimum, Max = maximum, Step = step }
	local control = baseAddSlider(self, {
		Name = label,
		Min = minimum,
		Max = maximum,
		Default = initialValue,
		Step = step,
		Format = formatFn,
		Callback = function(value)
			wrapper.Value = value
			if callback then callback(value) end
		end,
	})
	wrapper.Instance = control.Instance
	function wrapper:Get() return self.Value end
	function wrapper:Set(value, silent)
		if self ~= wrapper then
			silent = value
			value = self
		end
		wrapper:SetValue(value, silent)
	end
	function wrapper:GetValue() return self.Value end
	function wrapper:SetValue(value, silent)
		self.Value = value
		control:Set(self.Value, silent)
	end
	ensureControlHandle(self.Tab, wrapper)
	function wrapper:SetDisabled(disabled) control:SetDisabled(disabled) end
	return wrapper
end

function Section.AddDropdown(self, label, items, selectedIndex, callback)
	if type(label) == "table" then return baseAddDropdown(self, label) end
	items = items or {}
	selectedIndex = selectedIndex or 1
	local wrapper = { SelectedIndex = selectedIndex, SelectedValue = items[selectedIndex], Value = items[selectedIndex] }
	local control = baseAddDropdown(self, {
		Name = label,
		Options = items,
		Default = items[selectedIndex],
		Callback = function(value)
			wrapper.SelectedValue = value
			wrapper.Value = value
			local index = 1
			for i, item in ipairs(items) do
				if item == value then index = i break end
			end
			wrapper.SelectedIndex = index
			if callback then callback(index, value) end
		end,
	})
	wrapper.Instance = control.Instance
	function wrapper:Get() return self.SelectedValue end
	function wrapper:Set(value, silent)
		if self ~= wrapper then
			silent = value
			value = self
		end
		wrapper:SetValue(value, silent)
	end
	function wrapper:GetValue() return self.SelectedValue end
	function wrapper:SetValue(value, silent)
		for index, item in ipairs(items) do
			if item == value then
				self.SelectedIndex = index
				self.SelectedValue = item
				self.Value = item
				control:Set(item, silent)
				return
			end
		end
	end
	function wrapper:SetSelectedIndex(index, silent)
		self.SelectedIndex = index
		self.SelectedValue = items[index]
		self.Value = items[index]
		control:Set(items[index], silent)
	end
	function wrapper:SetDisabled(disabled) control:SetDisabled(disabled) end
	ensureControlHandle(self.Tab, wrapper)
	return wrapper
end

function Section.AddButton(self, text, style, callback, parent)
	if type(text) == "table" then return baseAddButton(self, text) end
	if type(style) == "function" then callback = style style = "Secondary" end
	style = string.lower(tostring(style or "Secondary"))
	local theme = self.Window.Theme
	local background = Color3.fromRGB(14, 16, 22)
	local foreground = theme:Color("Text")
	local border = theme:Color("Edge")
	if style == "primary" then
		background = theme:Color("Accent")
		foreground = theme:Color("Background")
	elseif style == "danger" or style == "dangersolid" then
		foreground = Color3.fromRGB(201, 74, 90)
		border = foreground
	end
	local button = Core.new("TextButton", {
		Name = "Button",
		Text = tostring(text or ""),
		TextSize = 12,
		Font = Enum.Font.Code,
		TextColor3 = foreground,
		BackgroundColor3 = background,
		Size = UDim2.new(1, 0, 0, 30),
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextScaled = false,
		LayoutOrder = parent and 0 or self:_nextOrder(),
		Parent = parent or self.List,
	})
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 0)
	corner.Parent = button
	local stroke = Instance.new("UIStroke")
	stroke.Color = border
	stroke.Thickness = 1
	stroke.Parent = button
	Core.padding(button, 6, 2)
	local function paint(hovered)
		if hovered then
			button.BackgroundColor3 = style == "primary" and theme:Color("Glow") or Color3.fromRGB(20, 24, 36)
			stroke.Color = style == "primary" and theme:Color("Glow") or theme:Color("Accent")
		else
			button.BackgroundColor3 = background
			stroke.Color = border
		end
		button.TextColor3 = foreground
	end
	paint(false)
	button.MouseEnter:Connect(function() paint(true) end)
	button.MouseLeave:Connect(function() paint(false) end)
	button.Activated:Connect(function()
		if callback then callback(button) end
	end)
	return button
end

function Section.AddLabel(self, text, textSize, color, parent)
	if type(text) == "table" then return baseAddLabel(self, text) end
	local theme = self.Window.Theme
	local rawText = tostring(text or "")
	local heading = rawText:match("^[A-Z0-9 %_%-/%.%:]+$") ~= nil
	textSize = ((tonumber(textSize) or 11) >= 13 and heading) and 13 or 11
	return Core.new("TextLabel", {
		Name = "Label",
		Text = rawText,
		TextSize = textSize,
		Font = Enum.Font.Code,
		TextColor3 = color or (heading and theme:Color("Text") or theme:Color("TextDim")),
		BackgroundTransparency = 1,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextScaled = false,
		Size = UDim2.new(1, 0, 0, textSize + 6),
		LayoutOrder = parent and 0 or self:_nextOrder(),
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = parent or self.List,
	})
end

function Section.AddFixedLabel(self, text, textSize, color, parent)
	local label = self:AddLabel(text, 11, color, parent)
	label:SetAttribute("NovaFixedTextColor", true)
	return label
end

function Section.AddTextBox(self, label, initialText, callback)
	local theme = self.Window.Theme
	local box = Core.new("TextBox", {
		Name = "Input",
		Text = tostring(initialText or ""),
		PlaceholderText = tostring(label or "Enter text"),
		TextSize = 12,
		Font = Enum.Font.Code,
		TextColor3 = theme:Color("Text"),
		PlaceholderColor3 = theme:Color("TextDim"),
		BackgroundColor3 = Color3.fromRGB(14, 16, 22),
		Size = UDim2.new(1, 0, 0, 30),
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextScaled = false,
		LayoutOrder = self:_nextOrder(),
		ClearTextOnFocus = false,
		Parent = self.List,
	})
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 0)
	corner.Parent = box
	local stroke = Instance.new("UIStroke")
	stroke.Color = theme:Color("Edge")
	stroke.Thickness = 1
	stroke.Parent = box
	Core.padding(box, 6, 2)
	box.MouseEnter:Connect(function() stroke.Color = theme:Color("Accent") end)
	box.MouseLeave:Connect(function() stroke.Color = theme:Color("Edge") end)
	box.Focused:Connect(function() stroke.Color = theme:Color("Accent") end)
	box.FocusLost:Connect(function(enterPressed, text)
		stroke.Color = theme:Color("Edge")
		if callback then callback(text, enterPressed) end
	end)
	return box
end

function Section.AddKeybind(self, label, initialBind, callback, modes, initialMode, onMode)
	if type(label) == "table" then return baseAddKeybind(self, label) end
	if type(initialBind) == "function" then callback = initialBind initialBind = nil end
	local legacyString = type(initialBind) == "string"
	return baseAddKeybind(self, {
		Name = label,
		Default = initialBind,
		Simple = true,
		Mode = initialMode or (modes and modes[1]) or "Toggle",
		Modes = modes,
		OnModeChanged = onMode,
		Callback = function(value)
			if not callback then return end
			if legacyString and typeof(value) == "EnumItem" then
				local ok, name = pcall(function() return value.Name end)
				if ok then value = name end
			end
			callback(value)
		end,
	})
end

function Section.AddColorPicker(self, label, initialColor, callback)
	if type(label) == "table" then return baseAddColorPicker(self, label) end
	local wrapper = { Value = initialColor, DefaultValue = initialColor }
	local control = baseAddColorPicker(self, {
		Name = label,
		Default = initialColor,
		Callback = function(color)
			wrapper.Value = color
			if callback then callback(color) end
		end,
	})
	wrapper.Instance = control.Instance
	function wrapper:Get() return self.Value end
	function wrapper:Set(value, silent)
		if self ~= wrapper then
			silent = value
			value = self
		end
		wrapper:SetValue(value, silent)
	end
	function wrapper:GetValue() return self.Value end
	function wrapper:SetValue(value, silent)
		self.Value = value
		control:Set(value, silent)
	end
	function wrapper:SetColor(value, silent)
		self.Value = value
		control:Set(value, silent)
	end
	function wrapper:SetDisabled(disabled) control:SetDisabled(disabled) end
	ensureControlHandle(self.Tab, wrapper)
	return wrapper
end

function Section.AddInfoRow(self, key, value)
	local theme = self.Window.Theme
	local container = Core.new("Frame", {
		Name = "InfoRow",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 28),
		LayoutOrder = self:_nextOrder(),
		Parent = self.List,
	})
	Core.new("TextLabel", {
		Name = "Key",
		Text = tostring(key or ""),
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextScaled = false,
		TextSize = 11,
		Font = Enum.Font.Code,
		TextColor3 = theme:Color("TextDim"),
		BackgroundTransparency = 1,
		Size = UDim2.new(0.5, 0, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = container,
	})
	local valueLabel = Core.new("TextLabel", {
		Name = "Value",
		Text = tostring(value or ""),
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextScaled = false,
		TextSize = 11,
		Font = Enum.Font.Code,
		TextColor3 = theme:Color("Text"),
		BackgroundTransparency = 1,
		Size = UDim2.new(0.5, 0, 1, 0),
		Position = UDim2.fromScale(0.5, 0),
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = container,
	})
	return {
		Frame = container,
		ValueLabel = valueLabel,
		SetValue = function(self, newValue)
			self.ValueLabel.Text = tostring(newValue)
		end,
	}
end

local function previewText(parent, theme, text, position, size, token)
	return Core.new("TextLabel", {
		Name = "PreviewLabel",
		Text = tostring(text or ""),
		Position = position,
		Size = size,
		BackgroundTransparency = 1,
		TextColor3 = theme:Color(token or "TextDim"),
		TextSize = 11,
		Font = Enum.Font.Code,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextScaled = false,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		Parent = parent,
	})
end

local function previewHeartbeat(section, callback)
	local connection = RunService.Heartbeat:Connect(function(deltaTime)
		pcall(callback, deltaTime)
	end)
	if section and section.Tab and section.Tab._registerDemoCleanup then
		section.Tab:_registerDemoCleanup(function() connection:Disconnect() end)
	end
	return connection
end

local function previewRotate(section, frame, target)
	local grip = Core.new("TextButton", {
		Name = "DragGrip",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 30,
		Parent = frame,
	})
	grip.InputBegan:Connect(function(input)
		if not Core.isPress(input) then return end
		local start = Core.vector2(input.Position)
		local initialRotation, initialPosition = 0, target.Position
		pcall(function() initialRotation = target.Rotation end)
		section.Window:_beginDrag(input, function(position)
			local delta = position - start
			pcall(function() target.Rotation = initialRotation + delta.X * 0.45 end)
			target.Position = UDim2.new(
				initialPosition.X.Scale, initialPosition.X.Offset + delta.X * 0.12,
				initialPosition.Y.Scale, initialPosition.Y.Offset
			)
		end)
	end)
	return grip
end

local function buildExtraAvatarPreview(section, options, container, viewport)
    local theme = section.Window.Theme
    local accent = theme:Color("Accent")
    local state = {
        Headless = options.Headless == true,
        NoAccessories = options.NoAccessories == true,
        Korblox = options.Korblox == true,
    }
    local status = previewText(container, theme, "DRAG TO ROTATE", UDim2.fromOffset(10, 268), UDim2.new(1, -20, 0, 16), "TextDim")
    local preview = {
        Frame = container,
        Viewport = viewport,
        State = state,
    }
    local destroyed = false
    local token = 0
    local currentModel
    local ownsModel = false
    local yaw = math.rad(180)
    local lastInteraction = 0
    local lifeConnections = {}

    local function clearOwnedModel()
        if ownsModel and currentModel then
            pcall(function() currentModel:Destroy() end)
        end
        currentModel = nil
        ownsModel = false
    end

    local function setCurrentModel(model, owned)
        if currentModel ~= model or (ownsModel and owned ~= true) then
            clearOwnedModel()
        end
        currentModel = model
        ownsModel = owned == true
    end

    local function eachRenderedModel(callback)
        local world = viewport:FindFirstChildOfClass("WorldModel")
        if not world then return end
        for _, model in ipairs(world:GetChildren()) do
            if model:IsA("Model") then pcall(callback, model) end
        end
    end

    local function applyPreviewState()
        eachRenderedModel(function(model)
            if state.Headless then
                for _, name in ipairs({ "Head", "Face" }) do
                    local part = model:FindFirstChild(name, true)
                    if part then
                        pcall(function()
                            part.Transparency = 1
                            part.LocalTransparencyModifier = 1
                            if part:IsA("BasePart") then
                                part.CanCollide = false
                                part.CanQuery = false
                                part.CanTouch = false
                            end
                        end)
                    end
                end
            end
            if state.NoAccessories then
                for _, object in ipairs(model:GetDescendants()) do
                    if object:IsA("Accessory") then
                        pcall(function() object:Destroy() end)
                    end
                end
            end
        end)
        if status then
            status.Text = state.Korblox and "KORBLOX BONE // LIVE" or "DRAG TO ROTATE"
            status.TextColor3 = state.Korblox and accent or theme:Color("TextDim")
        end
    end

    local function renderCurrent()
        if destroyed then return false end
        local target = currentModel
        if target == Players.LocalPlayer.Character then target = nil end
        local callOk, result = pcall(Extra.UpdatePreview, target, viewport, state)
        local ok = callOk and result == true
        preview.WorldModel = viewport:FindFirstChildOfClass("WorldModel")
        preview.Camera = viewport.CurrentCamera
        if ok then applyPreviewState() end
        return ok
    end

    local function fetchDescription(userId)
        local ok, description = pcall(function()
            return Players:GetHumanoidDescriptionFromUserIdAsync(userId)
        end)
        if not ok then
            ok, description = pcall(function()
                return Players:GetHumanoidDescriptionFromUserId(userId)
            end)
        end
        if ok then return description end
        return nil
    end

    function preview:LoadUser(nameOrId)
        if destroyed then return false, "destroyed" end
        token += 1
        local mine = token
        if nameOrId == nil or nameOrId == "" then
            nameOrId = Players.LocalPlayer.UserId
        end
        self.LastUser = nameOrId
        if status then status.Text = "LOADING AVATAR..." end
        local userId, resolveError = Extra.ResolveUserId(nameOrId)
        if not userId then
            if status then status.Text = tostring(resolveError or "AVATAR UNAVAILABLE") end
            return false, resolveError
        end
        local description = fetchDescription(userId)
        if destroyed or mine ~= token then return false, "cancelled" end
        if not description then
            if status then status.Text = "AVATAR UNAVAILABLE" end
            return false, "avatar unavailable"
        end
        if state.Korblox then
            pcall(function() description.RightLeg = 139607718 end)
        end
        local buildOk, model = pcall(function()
            return Players:CreateHumanoidModelFromDescriptionAsync(description, Enum.HumanoidRigType.R15)
        end)
        if not buildOk then
            buildOk, model = pcall(function()
                return Players:CreateHumanoidModelFromDescription(description, Enum.HumanoidRigType.R15)
            end)
        end
        if destroyed or mine ~= token then
            if buildOk and model then pcall(function() model:Destroy() end) end
            return false, "cancelled"
        end
        if not buildOk or not model then
            if status then status.Text = tostring(model or "AVATAR UNAVAILABLE") end
            return false, tostring(model or "avatar unavailable")
        end
        setCurrentModel(model, true)
        renderCurrent()
        return true
    end

    function preview:SetState(next)
        if destroyed or type(next) ~= "table" then return end
        local previousKorblox = state.Korblox
        local changed = false
        for key in pairs(state) do
            if next[key] ~= nil and state[key] ~= (next[key] == true) then
                state[key] = next[key] == true
                changed = true
            end
        end
        if not changed then return end
        if previousKorblox ~= state.Korblox and self.LastUser then
            task.spawn(function()
                if not destroyed then self:LoadUser(self.LastUser) end
            end)
        else
            renderCurrent()
        end
    end

    function preview:Refresh()
        return renderCurrent()
    end

    function preview:SetCharacter(model)
        if destroyed then return false, "destroyed" end
        token += 1
        model = model or Players.LocalPlayer.Character
        setCurrentModel(model, false)
        self.LastUser = nil
        return renderCurrent()
    end

    function preview:SetThumbnail(userId)
        if not userId or destroyed then return end
        task.spawn(function()
            if not destroyed then self:LoadUser(userId) end
        end)
    end

    function preview:Reset()
        if destroyed then return false, "destroyed" end
        token += 1
        setCurrentModel(Players.LocalPlayer.Character, false)
        self.LastUser = nil
        return renderCurrent()
    end

    function preview:Destroy()
        if destroyed then return end
        destroyed = true
        token += 1
        for _, connection in ipairs(lifeConnections) do
            pcall(function() connection:Disconnect() end)
        end
        table.clear(lifeConnections)
        if Extra and type(Extra.BindPreview) == "function" then
            pcall(Extra.BindPreview, nil)
        end
        clearOwnedModel()
        container:Destroy()
    end

    local grip = Core.new("TextButton", {
        Name = "ViewportDrag",
        BackgroundTransparency = 1,
        Size = UDim2.fromScale(1, 1),
        ZIndex = 10,
        Parent = viewport,
    })
    grip.InputBegan:Connect(function(input)
        if not Core.isPress(input) then return end
        lastInteraction = os.clock()
        local start = Core.vector2(input.Position)
        Core.drag(input, function(position)
            lastInteraction = os.clock()
            yaw += (position.X - start.X) * 0.01
            eachRenderedModel(function(model)
                pcall(function() model:PivotTo(CFrame.Angles(0, yaw, 0)) end)
            end)
        end)
    end)

    table.insert(lifeConnections, Players.LocalPlayer.CharacterAdded:Connect(function(character)
        if not ownsModel then setCurrentModel(character, false) end
        task.delay(0.25, function()
            if not destroyed then renderCurrent() end
        end)
    end))
    table.insert(lifeConnections, Players.LocalPlayer.CharacterAppearanceLoaded:Connect(function()
        task.delay(0.15, function()
            if not destroyed then renderCurrent() end
        end)
    end))
    previewHeartbeat(section, function(deltaTime)
        if destroyed or not container.Parent then return end
        if os.clock() - lastInteraction < 2 then return end
        eachRenderedModel(function(model)
            pcall(function()
                if model.Parent then
                    model:PivotTo(model:GetPivot() * CFrame.Angles(0, deltaTime * 0.12, 0))
                end
            end)
        end)
    end)

    if section.Tab and section.Tab._registerDemoCleanup then
        section.Tab:_registerDemoCleanup(function() preview:Destroy() end)
    end

    pcall(Extra.BindPreview, viewport)
    preview:SetCharacter(options.GetCharacter and options.GetCharacter() or Players.LocalPlayer.Character)
    return preview
end

function Section.AddAvatarPreview(self, options)
	options = options or {}
	local theme = self.Window.Theme
	local accent = theme:Color("Accent")
	local container = Core.new("Frame", {
		Name = "AvatarPreview",
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Size = UDim2.new(1, 0, 0, 290),
		LayoutOrder = self:_nextOrder(),
		Parent = self.List,
	})
	Look.fill(theme, container, "Pit", 1)
	Look.outline(theme, container, { Token = "Edge", Top = "EdgeLit", Thickness = 1 })
	previewText(container, theme, "LIVE 3D AVATAR", UDim2.fromOffset(10, 7), UDim2.new(1, -20, 0, 18), "Accent")
	local viewport = Instance.new("ViewportFrame")
	viewport.Name = "AvatarViewport"
	viewport.Position = UDim2.fromOffset(8, 30)
	viewport.Size = UDim2.new(1, -16, 0, 235)
	viewport.BackgroundColor3 = theme:Color("Pit")
	viewport.BackgroundTransparency = 0.08
	viewport.Active = true
	pcall(function() viewport.Ambient = Color3.fromRGB(220, 220, 230) end)
	pcall(function() viewport.LightColor = Color3.fromRGB(255, 255, 255) end)
	pcall(function() viewport.LightDirection = Vector3.new(-0.5, -1, -1) end)
	viewport.Parent = container
	if Extra and type(Extra.BindPreview) == "function" then
		return buildExtraAvatarPreview(self, options, container, viewport)
	end
	local world
	local okWorld, createdWorld = pcall(function() return Instance.new("WorldModel") end)
	if okWorld and createdWorld then
		world = createdWorld
		world.Name = "AvatarWorld"
		pcall(function() world.Parent = viewport end)
		pcall(function() viewport.WorldModel = world end)
	else
		world = viewport
	end
	local camera
	local okCamera, createdCamera = pcall(function() return Instance.new("Camera") end)
	if okCamera and createdCamera then
		camera = createdCamera
		camera.Name = "AvatarCamera"
		camera.Parent = viewport
		pcall(function() viewport.CurrentCamera = camera end)
	else
		camera = viewport.CurrentCamera
	end
	if camera then pcall(function() camera.FieldOfView = 38 end) end
	local status = previewText(container, theme, "DRAG TO ROTATE", UDim2.fromOffset(10, 268), UDim2.new(1, -20, 0, 16), "TextDim")
	local state = {
		Headless = options.Headless == true,
		NoAccessories = options.NoAccessories == true,
		Korblox = options.Korblox == true,
	}
	local sourceModel, clone, rootPart
	local originalParts = {}
	local yaw = 180
	local function updateCamera()
		if not camera then return end
		pcall(function()
			camera.FieldOfView = 38
			local rootPos = rootPart and rootPart.Position or Vector3.new()
			camera.CFrame = CFrame.lookAt(rootPos + Vector3.new(0, 0.5, -5.5), rootPos + Vector3.new(0, 0.2, 0))
		end)
	end
	local function clearClone()
		if clone then pcall(function() clone:Destroy() end) end
		clone = nil
		rootPart = nil
		originalParts = {}
	end
	local function getProperty(object, name)
		local ok, value = pcall(function() return object[name] end)
		if ok then return value end
		return nil
	end
	local function setProperty(object, name, value)
		if value == nil then return end
		pcall(function() object[name] = value end)
	end
	local function isProtectedKorbloxObject(object)
		local current = object
		while current do
			if current.GetAttribute and current:GetAttribute("VavilonCustomKorbloxPart") == true then
				return true
			end
			current = current.Parent
		end
		return false
	end

	local function remember(object)
		if not object or originalParts[object] then return end
		local values = {
			tr = getProperty(object, "Transparency"),
			ltm = getProperty(object, "LocalTransparencyModifier"),
			canCollide = getProperty(object, "CanCollide"),
			canQuery = getProperty(object, "CanQuery"),
			canTouch = getProperty(object, "CanTouch"),
			meshes = {},
		}
		if object:IsA("BasePart") then
			for _, mesh in ipairs(object:GetDescendants()) do
				if (mesh:IsA("CharacterMesh") or mesh:IsA("SpecialMesh")) and not isProtectedKorbloxObject(mesh) then
					local ok, copied = pcall(function() return mesh:Clone() end)
					table.insert(values.meshes, { original = mesh, copied = ok and copied or nil, parent = mesh.Parent })
				end
			end
		end
		originalParts[object] = values
	end
	local function hidePart(object)
		if not object or isProtectedKorbloxObject(object) then return end
		remember(object)
		pcall(function() object.Transparency = 1 end)
		pcall(function() object.LocalTransparencyModifier = 1 end)
		if object:IsA("BasePart") then
			pcall(function()
				object.CanCollide = false
				object.CanQuery = false
				object.CanTouch = false
			end)
			for _, mesh in ipairs(object:GetDescendants()) do
				if (mesh:IsA("CharacterMesh") or mesh:IsA("SpecialMesh")) and not isProtectedKorbloxObject(mesh) then pcall(function() mesh:Destroy() end) end
			end
		end
	end
	local function restoreParts()
		for object, values in pairs(originalParts) do
			if object and object.Parent then
				setProperty(object, "Transparency", values.tr)
				setProperty(object, "LocalTransparencyModifier", values.ltm)
				if object:IsA("BasePart") then
					setProperty(object, "CanCollide", values.canCollide)
					setProperty(object, "CanQuery", values.canQuery)
					setProperty(object, "CanTouch", values.canTouch)
				end
				for _, mesh in ipairs(values.meshes) do
					if mesh.copied and not mesh.copied.Parent then pcall(function() mesh.copied.Parent = mesh.parent or object end) end
				end
			end
		end
		originalParts = {}
	end
	local function applyState()
		if not clone then return end
		restoreParts()
		if state.Headless then
			hidePart(clone:FindFirstChild("Head", true))
			hidePart(clone:FindFirstChild("Face", true))
		end
		if state.NoAccessories then
			for _, object in ipairs(clone:GetDescendants()) do
				if object:IsA("Accessory") then
					for _, part in ipairs(object:GetDescendants()) do
						if part:IsA("BasePart") then hidePart(part) end
					end
				end
			end
		end
		if Extra and type(Extra.UpdatePreview) == "function" then
			Extra.UpdatePreview(clone, viewport)
		end
		status.Text = state.Korblox and "KORBLOX BONE // LIVE" or "DRAG TO ROTATE"
		status.TextColor3 = state.Korblox and accent or theme:Color("TextDim")
	end
	local function descriptionFrom(source)
		if source and source:IsA("HumanoidDescription") then return source end
		local humanoid = source and source:FindFirstChildOfClass("Humanoid")
		if not humanoid and Players.LocalPlayer.Character then
			humanoid = Players.LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
		end
		if humanoid and humanoid.GetAppliedDescription then
			local ok, description = pcall(function() return humanoid:GetAppliedDescription() end)
			if ok and description then return description end
		end
		return Instance.new("HumanoidDescription")
	end
	local function cleanModel(source)
		if not source then return nil end
		if not source:IsA("HumanoidDescription") then
			local oldArchivable = source.Archivable
			pcall(function() source.Archivable = true end)
			local clonedOk, cloned = pcall(function() return source:Clone() end)
			pcall(function() source.Archivable = oldArchivable end)
			if clonedOk and cloned then return cloned end
		end
		local ok, model = pcall(function()
			return Players:CreateHumanoidModelFromDescription(descriptionFrom(source), Enum.HumanoidRigType.R15)
		end)
		if ok and model then return model end
		return nil
	end

	local function prepareClone(source)
		clearClone()
		sourceModel = source
		if not source then
			status.Text = "NO CHARACTER"
			return
		end
		local model = cleanModel(source)
		if not model then
			status.Text = "AVATAR CLONE FAILED"
			return
		end
		clone = model
		clone.Name = "VavilonR15Preview"
		for _, object in ipairs(clone:GetDescendants()) do
			if object:IsA("Script") or object:IsA("LocalScript") or object:IsA("ModuleScript") then
				pcall(function() object:Destroy() end)
			elseif object:IsA("BasePart") then
				pcall(function()
					object.Anchored = true
					object.CanCollide = false
					object.CanQuery = false
					object.CanTouch = false
					object.Massless = true
					object.LocalTransparencyModifier = 0
				end)
			end
		end
		pcall(function() clone.Parent = world end)
		local root = clone:FindFirstChild("HumanoidRootPart", true)
			or clone:FindFirstChild("UpperTorso", true)
			or clone:FindFirstChild("Torso", true)
		if root then
			if clone:IsA("Model") then pcall(function() clone.PrimaryPart = root end) end
			pcall(function() clone:PivotTo(CFrame.Angles(0, math.rad(180), 0)) end)
			rootPart = clone:FindFirstChild(root.Name, true) or root
		end
		applyState()
		updateCamera()
	end
	local preview = { Frame = container, Viewport = viewport, WorldModel = world, Camera = camera, State = state }
	function preview:SetState(next)
		for key in pairs(state) do
			if type(next) == "table" and next[key] ~= nil then state[key] = next[key] == true end
		end
		applyState()
	end
	function preview:Refresh()
		applyState()
		updateCamera()
	end
	function preview:SetCharacter(model)
		prepareClone(model or Players.LocalPlayer.Character)
	end
	function preview:SetThumbnail(userId)
		if not userId then return end
		if tonumber(userId) == tonumber(Players.LocalPlayer.UserId) then
			self:SetCharacter(Players.LocalPlayer.Character)
			return
		end
		if not options.LoadAvatar then
			status.Text = "AVATAR LOADER UNAVAILABLE"
			return
		end
		status.Text = "LOADING AVATAR..."
		task.spawn(function()
			local ok, model, err = pcall(options.LoadAvatar, userId)
			if ok and model then
				self:SetCharacter(model)
			else
				status.Text = tostring(err or "AVATAR UNAVAILABLE")
			end
		end)
	end
	local grip = Core.new("TextButton", {
		Name = "ViewportDrag",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 10,
		Parent = viewport,
	})
	grip.InputBegan:Connect(function(input)
		if not Core.isPress(input) then return end
		local start = Core.vector2(input.Position)
		Core.drag(input, function(position)
			yaw = yaw - (position.X - start.X) * 0.01
			if clone then pcall(function() clone:PivotTo(CFrame.Angles(0, math.rad(yaw), 0) * CFrame.new(0, 0, 0)) end) end
		end)
	end)
	local checkElapsed = 0
	previewHeartbeat(self, function(deltaTime)
		if not container.Parent then return end
		checkElapsed = checkElapsed + deltaTime
		if checkElapsed < 0.5 then return end
		checkElapsed = 0
		local nextSource
		if options.GetCharacter then
			nextSource = options.GetCharacter()
		elseif not sourceModel or sourceModel == Players.LocalPlayer.Character then
			nextSource = Players.LocalPlayer.Character
		end
		if nextSource and nextSource ~= sourceModel then preview:SetCharacter(nextSource) end
	end)
	updateCamera()
	preview:SetCharacter(options.GetCharacter and options.GetCharacter() or Players.LocalPlayer.Character)
	return preview
end

function Section.AddWeaponPreview(self, options)
	options = options or {}
	local theme = self.Window.Theme
	local accent = theme:Color("Accent")
	local container = Core.new("Frame", {
		Name = "WeaponPreview",
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Size = UDim2.new(1, 0, 0, 170),
		LayoutOrder = self:_nextOrder(),
		Parent = self.List,
	})
	Look.fill(theme, container, "Pit", 1)
	Look.outline(theme, container, { Token = "Edge", Top = "EdgeLit", Thickness = 1 })
	previewText(container, theme, "INTERACTIVE SKIN LAB", UDim2.fromOffset(10, 7), UDim2.new(1, -20, 0, 18), "Accent")
	local stage = Core.new("Frame", {
		Name = "Stage",
		Position = UDim2.fromOffset(8, 30),
		Size = UDim2.new(1, -16, 0, 105),
		BackgroundColor3 = theme:Color("Pit"),
		BackgroundTransparency = 0.12,
		ClipsDescendants = true,
		Active = true,
		Parent = container,
	})
	local model = Core.new("Frame", {
		Name = "Model",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(140, 100),
		BackgroundTransparency = 1,
		Parent = stage,
	})
	local weaponLabel = previewText(container, theme, options.Weapon or "Weapon", UDim2.fromOffset(10, 140), UDim2.new(0.5, -10, 0, 18), "Text")
	local skinLabel = previewText(container, theme, options.Skin or "Default", UDim2.new(0.5, 5, 0, 140), UDim2.new(0.5, -15, 0, 18), "Accent")
	skinLabel.TextXAlignment = Enum.TextXAlignment.Right
	local function part(name, x, y, width, height, color, rounded)
		local frame = Core.new("Frame", {
			Name = name,
			Position = UDim2.fromOffset(x, y),
			Size = UDim2.fromOffset(width, height),
			BackgroundColor3 = color,
			Parent = model,
		})
		if rounded then
			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(0, rounded)
			corner.Parent = frame
		end
		return frame
	end
	local function colorForSkin(name)
		local hash = 0
		for index = 1, #name do hash = (hash * 33 + string.byte(name, index)) % 997 end
		local colors = {
			accent,
			theme:Color("Glow"),
			theme:Color("TextDim"),
			Color3.fromRGB(107, 163, 139),
			theme:Color("Active"),
			Color3.fromRGB(201, 74, 90),
		}
		return colors[hash % #colors + 1]
	end
	local function build(weapon, skin)
		for _, child in ipairs(model:GetChildren()) do child:Destroy() end
		local color = colorForSkin(skin)
		local dark = theme:Color("Edge")
		if tostring(weapon):lower():find("knife", 1, true) then
			part("Blade", 48, 8, 14, 62, color, 2)
			part("Tip", 52, 2, 6, 10, color, 1)
			part("Guard", 34, 68, 42, 7, dark, 2)
			part("Handle", 49, 75, 12, 25, dark, 2)
		else
			part("Barrel", 18, 35, 92, 10, color, 2)
			part("Body", 38, 45, 48, 20, color, 2)
			part("Grip", 67, 65, 15, 30, dark, 2)
			part("Sight", 48, 27, 18, 8, dark, 1)
			part("Trigger", 52, 65, 8, 12, accent, 1)
		end
	end
	local preview = { Frame = container, Stage = stage, Model = model }
	function preview:SetWeapon(weapon, skin)
		self.Weapon = tostring(weapon or "Weapon")
		self.Skin = tostring(skin or "Default")
		weaponLabel.Text = self.Weapon
		skinLabel.Text = self.Skin
		build(self.Weapon, self.Skin)
	end
	previewRotate(self, stage, model)
	local scan = Core.new("Frame", {
		Name = "Scan",
		Size = UDim2.fromOffset(3, 1),
		BackgroundColor3 = theme:Color("Glow"),
		BackgroundTransparency = 0.35,
		ZIndex = 20,
		Parent = stage,
	})
	local elapsed = 0
	previewHeartbeat(self, function(deltaTime)
		if not container.Parent then return end
		elapsed = elapsed + deltaTime
		scan.Position = UDim2.new((elapsed * 0.35) % 1, 0, 0.1, 0)
		scan.Size = UDim2.new(0, 3, 0.8, 0)
	end)
	preview:SetWeapon(options.Weapon or "Weapon", options.Skin or "Default")
	return preview
end

function Section.AddFovPreview(self, radius, circleVisible)
	local theme = self.Window.Theme
	local accent = theme:Color("Accent")
	local container = Core.new("Frame", {
		Name = "FovPreview",
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Size = UDim2.new(1, 0, 0, 190),
		LayoutOrder = self:_nextOrder(),
		Parent = self.List,
	})
	Look.fill(theme, container, "Pit", 1)
	Look.outline(theme, container, { Token = "Edge", Top = "EdgeLit", Thickness = 1 })
	previewText(container, theme, "LIVE FOV", UDim2.fromOffset(10, 7), UDim2.new(1, -20, 0, 16), "Accent")
	for index = 1, 4 do
		Core.new("Frame", {
			Name = "Grid",
			Position = UDim2.fromScale(index / 5, 0),
			Size = UDim2.fromOffset(1, 1),
			BackgroundColor3 = theme:Color("Edge"),
			BackgroundTransparency = 0.84,
			Parent = container,
		})
		Core.new("Frame", {
			Name = "Grid",
			Position = UDim2.fromScale(0, index / 5),
			Size = UDim2.fromOffset(1, 1),
			BackgroundColor3 = theme:Color("Edge"),
			BackgroundTransparency = 0.84,
			Parent = container,
		})
	end
	local circle = Core.new("Frame", {
		Name = "Circle",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.54),
		BackgroundColor3 = accent,
		BackgroundTransparency = 0.42,
		Parent = container,
	})
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = circle
	local circleStroke = Instance.new("UIStroke")
	circleStroke.Color = accent
	circleStroke.Thickness = 2
	circleStroke.Transparency = 0.25
	circleStroke.Parent = circle
	local crossH = Core.new("Frame", {
		Name = "CrossH",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.54),
		Size = UDim2.fromOffset(34, 2),
		BackgroundColor3 = theme:Color("Text"),
		Parent = container,
	})
	local crossV = Core.new("Frame", {
		Name = "CrossV",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.54),
		Size = UDim2.fromOffset(2, 34),
		BackgroundColor3 = theme:Color("Text"),
		Parent = container,
	})
	local dots = {}
	for _, position in ipairs({ { 0.25, 0.3 }, { 0.75, 0.3 }, { 0.25, 0.78 }, { 0.75, 0.78 } }) do
		dots[#dots + 1] = Core.new("Frame", {
			Name = "TargetDot",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(position[1], position[2]),
			Size = UDim2.fromOffset(6, 6),
			BackgroundColor3 = accent,
			Parent = container,
		})
	end
	local scan = Core.new("Frame", {
		Name = "Scan",
		Size = UDim2.new(1, 0, 0, 2),
		BackgroundColor3 = accent,
		BackgroundTransparency = 0.5,
		ZIndex = 20,
		Parent = container,
	})
	local radiusLabel = previewText(container, theme, "", UDim2.fromOffset(10, 168), UDim2.new(1, -20, 0, 16), "TextDim")
	local preview = { Frame = container, Radius = radius or 150, CircleVisible = circleVisible ~= false, UseAccent = true }
	function preview:SetRadius(value)
		self.Radius = tonumber(value) or 150
		local size = math.clamp(self.Radius * 0.5, 20, 160)
		circle.Size = UDim2.fromOffset(size, size)
		radiusLabel.Text = "RADIUS " .. tostring(math.round(self.Radius))
	end
	function preview:SetCircleVisible(value)
		self.CircleVisible = value ~= false
		circle.Visible = self.CircleVisible
	end
	function preview:SetColor(value)
		self.Color = value
		circle.BackgroundColor3 = value
		circleStroke.Color = value
		for _, dot in ipairs(dots) do dot.BackgroundColor3 = value end
	end
	function preview:SetAccent()
		self:SetColor(self.Color or theme:Color("Accent"))
	end
	local elapsed = 0
	previewHeartbeat(self, function(deltaTime)
		if not container.Parent then return end
		elapsed = elapsed + deltaTime
		scan.Position = UDim2.new(0, 0, (elapsed * 0.22) % 1, 0)
		for index, dot in ipairs(dots) do
			dot.BackgroundTransparency = 0.25 + 0.25 * math.sin(elapsed * 3 + index)
		end
	end)
	preview:SetRadius(preview.Radius)
	preview:SetCircleVisible(preview.CircleVisible)
	return preview
end

function Section.AddHitboxPreview(self)
	local theme = self.Window.Theme
	local accent = theme:Color("Accent")
	local container = Core.new("Frame", {
		Name = "HitboxPreview",
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Size = UDim2.new(1, 0, 0, 190),
		LayoutOrder = self:_nextOrder(),
		Parent = self.List,
	})
	Look.fill(theme, container, "Pit", 1)
	Look.outline(theme, container, { Token = "Edge", Top = "EdgeLit", Thickness = 1 })
	previewText(container, theme, "HITBOX LAB", UDim2.fromOffset(10, 7), UDim2.new(1, -20, 0, 16), "Accent")
	for index = 1, 4 do
		Core.new("Frame", {
			Name = "Grid",
			Position = UDim2.fromScale(index / 5, 0),
			Size = UDim2.fromOffset(1, 1),
			BackgroundColor3 = theme:Color("Edge"),
			BackgroundTransparency = 0.84,
			Parent = container,
		})
		Core.new("Frame", {
			Name = "Grid",
			Position = UDim2.fromScale(0, index / 5),
			Size = UDim2.fromOffset(1, 1),
			BackgroundColor3 = theme:Color("Edge"),
			BackgroundTransparency = 0.84,
			Parent = container,
		})
	end
	local box = Core.new("Frame", {
		Name = "Box",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.54),
		Size = UDim2.fromOffset(60, 60),
		BackgroundColor3 = accent,
		BackgroundTransparency = 0.5,
		Parent = container,
	})
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 0)
	corner.Parent = box
	local boxStroke = Instance.new("UIStroke")
	boxStroke.Color = accent
	boxStroke.Thickness = 2
	boxStroke.Parent = box
	local scan = Core.new("Frame", {
		Name = "Scan",
		Size = UDim2.new(1, 0, 0, 2),
		BackgroundColor3 = accent,
		BackgroundTransparency = 0.5,
		ZIndex = 20,
		Parent = container,
	})
	local statusLabel = previewText(container, theme, "READY", UDim2.fromOffset(10, 168), UDim2.new(1, -20, 0, 16), "TextDim")
	local preview = { Frame = container, Enabled = true, Color = accent, UseAccent = true, _opacity = 100 }
	local function paint()
		box.Visible = true
		local opacity = preview.Enabled and ((preview._opacity or 100) / 100) or 0.45
		box.BackgroundTransparency = 1 - math.clamp(opacity, 0, 1) * 0.65
		boxStroke.Transparency = preview.Enabled and 0.15 or 0.55
		statusLabel.Text = preview.Enabled and "ENABLED // LIVE" or "DISABLED // GHOST PREVIEW"
		statusLabel.TextColor3 = preview.Enabled and accent or theme:Color("TextDim")
	end
	function preview:SetDimensions(x, y, z, opacity, enabled)
		self._opacity = opacity or 100
		if enabled ~= nil then self.Enabled = not not enabled end
		local size = math.clamp(((x or 5) + (y or 5) + (z or 5)) / 3 * 10, 10, 140)
		box.Size = UDim2.fromOffset(size, size)
		paint()
	end
	function preview:SetEnabled(value)
		self.Enabled = not not value
		paint()
	end
	function preview:SetColor(value)
		self.Color = value
		box.BackgroundColor3 = value
		boxStroke.Color = value
		scan.BackgroundColor3 = value
	end
	function preview:SetAccent()
		self:SetColor(self.Color or theme:Color("Accent"))
	end
	local elapsed = 0
	previewHeartbeat(self, function(deltaTime)
		if not container.Parent then return end
		elapsed = elapsed + deltaTime
		scan.Position = UDim2.new(0, 0, (elapsed * 0.22) % 1, 0)
	end)
	paint()
	return preview
end

function Section.AddScrollingList(self, height)
	local scroll = Core.new("ScrollingFrame", {
		Name = "PlayerList",
		Size = UDim2.new(1, 0, 0, height or 180),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Active = true,
		ClipsDescendants = true,
		ScrollBarThickness = 4,
		CanvasSize = UDim2.fromOffset(0, 12),
		LayoutOrder = self:_nextOrder(),
		Parent = self.List,
	})
	return scroll
end

function Section.AddPlayerRow(self, playerName, items, selectedIndex, onSelect, onTag, player, parent)
	items = items or {}
	selectedIndex = selectedIndex or 1
	local section = self
	local theme = self.Window.Theme
	local container = Core.new("Frame", {
		Name = "PlayerRow",
		BackgroundColor3 = Color3.fromRGB(14, 16, 22),
		Size = UDim2.new(1, 0, 0, 36),
		LayoutOrder = parent and 0 or self:_nextOrder(),
		Parent = parent or self.List,
	})
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 0)
	corner.Parent = container
	local containerStroke = Instance.new("UIStroke")
	containerStroke.Color = theme:Color("Edge")
	containerStroke.Thickness = 1
	containerStroke.Transparency = 0.25
	containerStroke.Parent = container
	local selectButton = Core.new("TextButton", {
		Name = "Select",
		Text = "",
		BackgroundTransparency = 1,
		AutoButtonColor = false,
		Size = UDim2.new(1, 0, 1, 0),
		ZIndex = 1,
		Parent = container,
	})
	local nameButton = Core.new("TextButton", {
		Name = "Player",
		Text = tostring(playerName or ""),
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextScaled = false,
		TextSize = 12,
		Font = Enum.Font.Code,
		TextColor3 = theme:Color("Text"),
		BackgroundTransparency = 1,
		Size = UDim2.new(0.65, 0, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 2,
		Parent = container,
	})
	local tagButton = Core.new("TextButton", {
		Name = "Tag",
		Text = tostring(items[selectedIndex] or items[1] or ""),
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextScaled = false,
		TextSize = 12,
		Font = Enum.Font.Code,
		TextColor3 = theme:Color("Text"),
		BackgroundColor3 = Color3.fromRGB(14, 16, 22),
		Size = UDim2.fromOffset(120, 28),
		Position = UDim2.new(1, -124, 0, 4),
		ZIndex = 3,
		Parent = container,
	})
	local avatar, avatarStroke
	local row = {
		Frame = container,
		NameButton = nameButton,
		TagButton = tagButton,
		Items = items,
		Index = selectedIndex,
		Player = player,
		Selected = false,
		BaseBackgroundColor = theme:Color("Card"),
		ActiveModes = {},
	}
	function row:SetIndex(index, silent)
		if #self.Items == 0 then return self.Index end
		index = math.clamp(math.floor(tonumber(index) or 1), 1, #self.Items)
		self.Index = index
		tagButton.Text = tostring(self.Items[index] or "")
		if not silent and onTag then onTag(index, self.Items[index]) end
		return self.Index
	end
	function row:GetIndex() return self.Index end
	function row:GetValue() return self.Items[self.Index] end
	function row:SetStatusText(text)
		tagButton.Text = tostring(text or "")
	end
	function row:SetActiveModes(modes)
		self.ActiveModes = type(modes) == "table" and modes or {}
	end
	function row:SetBaseBackground(color)
		self.BaseBackgroundColor = color or theme:Color("Card")
		if not self.Selected then container.BackgroundColor3 = self.BaseBackgroundColor end
	end
	function row:SetSelected(selected)
		selected = selected == true
		if selected then
			local previous = section._selectedPlayerRow
			if previous and previous ~= row and previous.Frame and previous.Frame.Parent then previous:SetSelected(false) end
			section._selectedPlayerRow = row
			section._selectedPlayerId = player and player.UserId or nil
		elseif section._selectedPlayerRow == row then
			section._selectedPlayerRow = nil
			if section._selectedPlayerId == (player and player.UserId or nil) then section._selectedPlayerId = nil end
		end
		self.Selected = selected
		container.BackgroundColor3 = selected and Color3.fromRGB(22, 27, 38) or self.BaseBackgroundColor
		containerStroke.Color = selected and Color3.fromRGB(74, 90, 120) or theme:Color("Edge")
		containerStroke.Transparency = selected and 0 or 0.25
		nameButton.TextColor3 = selected and Color3.fromRGB(214, 228, 255) or theme:Color("Text")
		tagButton.TextColor3 = selected and Color3.fromRGB(158, 176, 204) or theme:Color("Text")
		if avatarStroke then
			avatarStroke.Color = selected and Color3.fromRGB(158, 176, 204) or Color3.fromRGB(31, 33, 43)
			avatarStroke.Transparency = selected and 0 or 0.35
		end
	end
	local function activateSelection()
		row:SetSelected(true)
		if onSelect then onSelect() end
	end
	selectButton.Activated:Connect(activateSelection)
	nameButton.Activated:Connect(activateSelection)
	local statusPopupClose
	tagButton.Activated:Connect(function()
		if #row.Items == 0 then return end
		if #row.Items <= 2 then
			row:SetIndex(row.Index % #row.Items + 1)
			return
		end
		if statusPopupClose then
			statusPopupClose()
			return
		end
		local popup, close
		popup, close = self.Window:_openPopup(tagButton, 150, #row.Items * 32 + 12, function() statusPopupClose = nil end)
		statusPopupClose = close
		local layer = popup.Parent.Parent
		layer.ZIndex = 50
		popup.Parent.ZIndex = 50
		popup.ZIndex = 51
		for _, child in ipairs(popup:GetChildren()) do child:Destroy() end
		popup.BackgroundColor3 = Color3.fromRGB(11, 12, 16)
		popup.BackgroundTransparency = 0
		local popupStroke = Instance.new("UIStroke")
		popupStroke.Color = Color3.fromRGB(31, 33, 43)
		popupStroke.Thickness = 1
		popupStroke.Parent = popup
		local modes = row.Items
		local function choose(mode)
			local index = 1
			for i, item in ipairs(row.Items) do if item == mode then index = i break end end
			if statusPopupClose then
				local currentClose = statusPopupClose
				statusPopupClose = nil
				currentClose()
			end
			row:SetIndex(index, true)
			row:SetStatusText(mode)
			if onTag then onTag(index, mode) end
		end
		for index, mode in ipairs(modes) do
			local active = (row.ActiveModes and row.ActiveModes[mode]) or mode == row:GetValue()
			local option = Core.new("TextButton", {
				Name = "Status_" .. mode:gsub(" ", ""),
				Text = mode,
				TextTruncate = Enum.TextTruncate.AtEnd,
				TextScaled = false,
				TextSize = 12,
				Font = Enum.Font.Code,
				TextColor3 = active and Color3.fromRGB(158, 176, 204) or Color3.fromRGB(110, 120, 140),
				BackgroundColor3 = active and Color3.fromRGB(22, 27, 38) or Color3.fromRGB(11, 12, 16),
				BackgroundTransparency = 0,
				Position = UDim2.fromOffset(4, 4 + (index - 1) * 32),
				Size = UDim2.new(1, -8, 0, 28),
				ZIndex = 52,
				Parent = popup,
			})
			local optionStroke = Instance.new("UIStroke")
			optionStroke.Color = active and Color3.fromRGB(158, 176, 204) or Color3.fromRGB(31, 33, 43)
			optionStroke.Thickness = 1
			optionStroke.Parent = option
			option.MouseEnter:Connect(function() option.BackgroundColor3 = Color3.fromRGB(31, 33, 43) end)
			option.MouseLeave:Connect(function() option.BackgroundColor3 = active and Color3.fromRGB(22, 27, 38) or Color3.fromRGB(11, 12, 16) end)
			option.Activated:Connect(function() choose(mode) end)
		end
	end)
	if player then
		avatar = Core.new("ImageButton", {
			Name = "Avatar",
			Size = UDim2.fromOffset(28, 28),
			Position = UDim2.fromOffset(4, 4),
			BackgroundTransparency = 1,
			Image = "rbxthumb://type=AvatarHeadShot&id=" .. tostring(player.UserId) .. "&w=100&h=100",
			ScaleType = Enum.ScaleType.Fit,
			Active = true,
			ZIndex = 4,
			Parent = container,
		})
		local avatarCorner = Instance.new("UICorner")
		avatarCorner.CornerRadius = UDim.new(1, 0)
		avatarCorner.Parent = avatar
		avatarStroke = Instance.new("UIStroke")
		avatarStroke.Color = theme:Color("Edge")
		avatarStroke.Thickness = 1
		avatarStroke.Transparency = 0.35
		avatarStroke.Parent = avatar
		nameButton.Position = UDim2.fromOffset(36, 0)
		nameButton.Size = UDim2.new(0.65, -36, 1, 0)
		avatar.Activated:Connect(activateSelection)
		task.spawn(function()
			local ok, url = pcall(function()
				return Players:GetUserThumbnailAsync(player.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100)
			end)
			if ok and url and avatar.Parent then avatar.Image = url end
		end)
	end
	return row
end

function Section.AddPriorityPicker(self, getTag, setTag)
	local list = self:AddScrollingList(180)
	local rebuild
	local search = self:AddTextBox("Search players", "", nil)
	search:GetPropertyChangedSignal("Text"):Connect(function()
		if rebuild then rebuild() end
	end)
	rebuild = function()
		if not list.Parent then return end
		local selectedPlayerId = self._selectedPlayerId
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
			row.Frame.Position = UDim2.fromOffset(0, (index - 1) * 36)
			if selectedPlayerId == player.UserId then row:SetSelected(true) end
			list.CanvasSize = UDim2.fromOffset(0, math.max(1, #players) * 36 + 12)
		end
	end
	rebuild()
	return list
end

function Section.AddFPSGraph(self)
	local theme = self.Window.Theme
	local container = Core.new("Frame", {
		Name = "FPSGraph",
		BackgroundColor3 = theme:Color("Card"),
		Size = UDim2.new(1, 0, 0, 75),
		LayoutOrder = self:_nextOrder(),
		Parent = self.List,
	})
	local label = Core.new("TextLabel", {
		Name = "Value",
		Text = "-- FPS",
		TextSize = 12,
		Font = Enum.Font.Code,
		TextColor3 = theme:Color("Accent"),
		BackgroundTransparency = 1,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextScaled = false,
		Size = UDim2.new(1, 0, 1, 0),
		Parent = container,
	})
	local graph = { Frame = container, History = {}, MsHistory = {} }
	function graph:SetInfoRows(averageRow, peakRow)
		self.AverageRow = averageRow
		self.PeakRow = peakRow
	end
	local frames, elapsed, peak = 0, 0, 0
	self.Window:_addAnimator(function(deltaTime)
		frames = frames + 1
		elapsed = elapsed + deltaTime
		peak = math.max(peak, deltaTime)
		if elapsed >= 0.5 then
			local fps = frames / elapsed
			label.Text = string.format("%.0f FPS", fps)
			if graph.AverageRow then graph.AverageRow:SetValue(string.format("%.1f ms", elapsed / math.max(1, frames) * 1000)) end
			if graph.PeakRow then graph.PeakRow:SetValue(string.format("%.1f ms", peak * 1000)) end
			frames, elapsed, peak = 0, 0, 0
		end
	end)
	return graph
end

local ACCENT_ORDER = { "Violet", "Ocean", "Mint", "Sakura", "Amber", "Coral", "Lime", "Cyber" }
function Section.AddAccentPresets(self, onChange)
	local container = Core.new("Frame", {
		Name = "AccentPresets",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 30),
		LayoutOrder = self:_nextOrder(),
		Parent = self.List,
	})
	for index, name in ipairs(ACCENT_ORDER) do
		local swatch = Core.new("TextButton", {
			Name = name,
			Text = "",
			BackgroundColor3 = Adapter.Accents[name],
			Size = UDim2.fromOffset(28, 28),
			Position = UDim2.fromOffset((index - 1) * 36, 0),
			Parent = container,
		})
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 0)
		corner.Parent = swatch
		swatch.Activated:Connect(function()
			if onChange then onChange(name) end
		end)
	end
	return container
end

local function selectorParent(options)
	local parent = options.Parent
	if parent and parent:IsA("ScreenGui") then return parent, false end
	local gui = Instance.new("ScreenGui")
	gui.Name = "_vavilonSelectorGui"
	gui.DisplayOrder = 3000
	gui.IgnoreGuiInset = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.ResetOnSpawn = false
	gui.Parent = parent or Players.LocalPlayer:WaitForChild("PlayerGui")
	return gui, true
end

function Adapter.CreateModeSelector(self, options)
	options = options or {}
	local parent, owned = selectorParent(options)
	local theme = Theme.new(options.Theme or "Reaper")
	local root = Core.new("Frame", {
		Name = "_vavilonModeSelector",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = theme:Color("Background"),
		BackgroundTransparency = 1,
		ZIndex = 1,
		Parent = parent,
	})
	local panel = Core.new("Frame", {
		Name = "SelectorPanel",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(600, 320),
		BackgroundTransparency = 1,
		ZIndex = 2,
		Parent = root,
	})
	Look.fill(theme, panel, "Shell", 2)
	Look.outline(theme, panel, { Token = "Edge", Top = "EdgeLit", Thickness = 2 })
	local panelScale = Instance.new("UIScale")
	panelScale.Name = "Scale"
	panelScale.Parent = panel
	local camera = workspace.CurrentCamera
	local screen = camera and camera.ViewportSize
	if screen and screen.X > 0 and screen.Y > 0 then
		panelScale.Scale = math.max(0.5, math.min(1, (screen.X - 40) / 600, (screen.Y - 40) / 320))
	end
	Look.text(theme, "Heading", {
		Name = "Title",
		Text = "Choose your game",
		Position = UDim2.fromOffset(24, 20),
		Size = UDim2.new(1, -48, 0, 40),
		Parent = panel,
	}, "Accent")
	Look.text(theme, "Small", {
		Name = "Subtitle",
		Text = "Select the profile for this place",
		Position = UDim2.fromOffset(24, 58),
		Size = UDim2.new(1, -48, 0, 24),
		Parent = panel,
	}, "TextDim")
	local selector = { Frame = root, Panel = panel, Cards = {}, _owned = owned, _parent = parent, _theme = theme }
	function selector:Destroy()
		if self._destroyed then return end
		self._destroyed = true
		if self._theme then
			pcall(function() self._theme:Release(self.Frame) end)
			self._theme:Destroy()
		end
		if self.Frame then self.Frame:Destroy() end
		if self._owned and self._parent then self._parent:Destroy() end
	end
	function selector:Select(card)
		if self._picked or self._destroyed then return end
		self._picked = true
		if options.OnPick then options.OnPick(card) end
		self:Destroy()
	end
	local count = #(options.Cards or {})
	local gap = 12
	local margin = 24
	local cardWidth = math.floor((600 - margin * 2 - gap * math.max(0, count - 1)) / math.max(1, count))
	for index, source in ipairs(options.Cards or {}) do
		local item = {
			Id = source.Id or source.gid or source.Name or tostring(index),
			Title = tostring(source.Title or source.Name or ("Mode " .. index)),
			Subtitle = tostring(source.Subtitle or ""),
			Icon = source.Icon,
			Highlighted = not not source.Highlighted,
		}
		local x = margin + (index - 1) * (cardWidth + gap)
		local button = Core.new("TextButton", {
			Name = "ModeCard" .. index,
			Text = "",
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(cardWidth, 174),
			Position = UDim2.fromOffset(x, 96),
			ZIndex = 3,
			Parent = panel,
		})
		local fill = Look.fill(theme, button, item.Highlighted and "Hover" or "Card", 1)
		local border = Look.outline(theme, button, {
			Token = item.Highlighted and "Accent" or "Edge",
			Top = item.Highlighted and "EdgeLit" or "Edge",
			Thickness = 1,
		})
		if type(item.Icon) == "string" and string.find(item.Icon, "rbxassetid://", 1, true) == 1 then
			Core.new("ImageLabel", {
				Name = "Icon",
				Image = item.Icon,
				BackgroundTransparency = 1,
				Size = UDim2.fromOffset(32, 32),
				Position = UDim2.fromOffset(16, 14),
				ScaleType = Enum.ScaleType.Fit,
				Parent = button,
			})
		else
			local iconName = Icons.Shapes[item.Icon] and item.Icon or "Skull"
			local icon = Icons.new(theme, iconName, 2, "Accent")
			icon.AnchorPoint = Vector2.new(0, 0)
			icon.Position = UDim2.fromOffset(16, 14)
			icon.Parent = button
		end
		Look.text(theme, "Heading", {
			Name = "Title",
			Text = item.Title,
			TextSize = 13,
			Position = UDim2.fromOffset(16, 56),
			Size = UDim2.new(1, -32, 0, 28),
			Parent = button,
		}, "Text")
		Look.text(theme, "Small", {
			Name = "Subtitle",
			Text = item.Subtitle,
			TextSize = 11,
			Position = UDim2.fromOffset(16, 88),
			Size = UDim2.new(1, -32, 0, 42),
			TextWrapped = true,
			Parent = button,
		}, "TextDim")
		if item.Highlighted then
			Look.text(theme, "Small", {
				Name = "Badge",
				Text = "DETECTED",
				TextSize = 11,
				Position = UDim2.fromOffset(16, 142),
				Size = UDim2.new(1, -32, 0, 20),
				Parent = button,
			}, "Accent")
		end
		button.MouseEnter:Connect(function()
			theme:Shift(fill, { BackgroundColor3 = "Hover" })
			border:Shift("Accent")
			if options.OnHover then options.OnHover(item) end
		end)
		button.MouseLeave:Connect(function()
			theme:Shift(fill, { BackgroundColor3 = item.Highlighted and "Hover" or "Card" })
			border:Shift(item.Highlighted and "Accent" or "Edge")
		end)
		button.Activated:Connect(function()
			if options.OnClick then options.OnClick() end
			selector:Select(item)
		end)
		item.Button = button
		table.insert(selector.Cards, item)
	end
	return selector
end

local function hudParent(options)
	local parent = options.Parent
	if parent and parent:IsA("ScreenGui") then return parent, false end
	local gui = Instance.new("ScreenGui")
	gui.Name = "_vavilonHudGui"
	gui.ResetOnSpawn = false
	gui.Parent = parent or Players.LocalPlayer:WaitForChild("PlayerGui")
	return gui, true
end

function Adapter.CreateKeybindHUD(self, options)
	options = options or {}
	local parent, owned = hudParent(options)
	local theme = Theme.new(options.Theme or "Reaper")
	local ice = Color3.fromRGB(158, 176, 204)
	local steel = Color3.fromRGB(110, 120, 140)
	local hud = Core.new("Frame", {
		Name = "_vavilonHud",
		AutomaticSize = Enum.AutomaticSize.None,
		Size = UDim2.fromOffset(320, 60),
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 8, 1, -95),
		BackgroundColor3 = Color3.fromRGB(5, 5, 7),
		BackgroundTransparency = 0,
		Active = true,
		ZIndex = 40,
		Parent = parent,
	})
	local scale = Instance.new("UIScale")
	scale.Name = "Scale"
	scale.Scale = options.Scale or 0.85
	scale.Parent = hud
	local stroke = Instance.new("UIStroke")
	stroke.Name = "Stroke"
	stroke.Color = Color3.fromRGB(31, 33, 43)
	stroke.Thickness = 2
	stroke.Transparency = 0
	stroke.Parent = hud
	local padding = Instance.new("UIPadding")
	padding.Name = "Padding"
	padding.PaddingLeft = UDim.new(0, 8)
	padding.PaddingRight = UDim.new(0, 8)
	padding.PaddingTop = UDim.new(0, 6)
	padding.PaddingBottom = UDim.new(0, 6)
	local content = Core.new("Frame", {
		Name = "Content",
		AutomaticSize = Enum.AutomaticSize.XY,
		Size = UDim2.fromOffset(0, 0),
		BackgroundTransparency = 1,
		Parent = hud,
	})
	padding.Parent = content
	local outer = Instance.new("UIListLayout")
	outer.Name = "OuterLayout"
	outer.FillDirection = Enum.FillDirection.Vertical
	outer.Padding = UDim.new(0, 3)
	outer.SortOrder = Enum.SortOrder.LayoutOrder
	outer.Parent = content
	local listHolder = Core.new("Frame", {
		Name = "Rows",
		AutomaticSize = Enum.AutomaticSize.XY,
		Size = UDim2.fromOffset(0, 28),
		BackgroundTransparency = 1,
		LayoutOrder = 1,
		Parent = content,
	})
	local list = Instance.new("UIListLayout")
	list.Name = "List"
	list.FillDirection = Enum.FillDirection.Horizontal
	list.VerticalAlignment = Enum.VerticalAlignment.Center
	list.Padding = UDim.new(0, 5)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = listHolder
	local function fitHud()
		local size = content.AbsoluteSize
		local hudScale = math.max(0.01, scale.Scale)
		if size.X > 0 and size.Y > 0 then
			local width = math.floor(size.X / hudScale + 0.5)
			local height = math.floor(size.Y / hudScale + 0.5)
			if math.abs(hud.Size.X.Offset - width) > 0.5 or math.abs(hud.Size.Y.Offset - height) > 0.5 then
				hud.Size = UDim2.fromOffset(width, height)
			end
		end
	end
	content:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitHud)
	scale:GetPropertyChangedSignal("Scale"):Connect(fitHud)
	fitHud()
	local inner = Core.new("Frame", {
		Name = "InnerBorder",
		Position = UDim2.fromOffset(2, 2),
		Size = UDim2.new(1, -4, 1, -4),
		BackgroundTransparency = 1,
		Active = false,
		ZIndex = 42,
		Parent = hud,
	})
	local innerStroke = Instance.new("UIStroke")
	innerStroke.Color = Color3.fromRGB(18, 19, 26)
	innerStroke.Thickness = 1
	innerStroke.Transparency = 0
	innerStroke.Parent = inner
	local accentLine = Core.new("Frame", {
		Name = "AccentLine",
		Position = UDim2.fromOffset(2, 0),
		Size = UDim2.new(1, -4, 0, 1),
		BackgroundColor3 = ice,
		BackgroundTransparency = 0.25,
		Active = false,
		ZIndex = 44,
		Parent = hud,
	})
	local corners = {}
	for _, spec in ipairs({
		{ UDim2.new(0, 3, 0, 3), UDim2.fromOffset(5, 1) },
		{ UDim2.new(0, 3, 0, 3), UDim2.fromOffset(1, 5) },
		{ UDim2.new(1, -8, 0, 3), UDim2.fromOffset(5, 1) },
		{ UDim2.new(1, -4, 0, 3), UDim2.fromOffset(1, 5) },
		{ UDim2.new(0, 3, 1, -4), UDim2.fromOffset(5, 1) },
		{ UDim2.new(0, 3, 1, -8), UDim2.fromOffset(1, 5) },
		{ UDim2.new(1, -8, 1, -4), UDim2.fromOffset(5, 1) },
		{ UDim2.new(1, -4, 1, -8), UDim2.fromOffset(1, 5) },
	}) do
		local corner = Core.new("Frame", {
			Position = spec[1],
			Size = spec[2],
			BackgroundColor3 = ice,
			BackgroundTransparency = 0,
			Active = false,
			ZIndex = 43,
			Parent = hud,
		})
		table.insert(corners, corner)
	end
	local controller = {
		Frame = hud,
		Scale = scale,
		Stroke = stroke,
		List = list,
		Rows = {},
		_owned = owned,
		_parent = parent,
		_theme = theme,
		_transparency = 0,
	}
	local dragInput, dragStart, hudStart
	local dragBegan = hud.InputBegan:Connect(function(input)
		if not Core.isPress(input) then return end
		dragInput, dragStart, hudStart = input, Core.vector2(input.Position), hud.Position
	end)
	local dragChanged = UserInputService.InputChanged:Connect(function(input)
		if not dragInput or not dragStart or not hud.Parent then return end
		local mouseMove = dragInput.UserInputType == Enum.UserInputType.MouseButton1
			and input.UserInputType == Enum.UserInputType.MouseMovement
		if not mouseMove and input ~= dragInput then return end
		local delta = Core.vector2(input.Position) - dragStart
		hud.Position = UDim2.new(hudStart.X.Scale, hudStart.X.Offset + delta.X, hudStart.Y.Scale, hudStart.Y.Offset + delta.Y)
	end)
	local dragEnded = UserInputService.InputEnded:Connect(function(input)
		if not dragInput then return end
		if input == dragInput or input.UserInputType == dragInput.UserInputType then
			dragInput, dragStart, hudStart = nil, nil, nil
		end
	end)
	function controller:SetTransparency(value)
		value = math.clamp(tonumber(value) or 0, 0, 0.9)
		self._transparency = value
		self.Frame.BackgroundTransparency = value
		self.Stroke.Transparency = value
		innerStroke.Transparency = value
		accentLine.BackgroundTransparency = math.clamp(0.25 + value, 0, 1)
		for _, corner in ipairs(corners) do corner.BackgroundTransparency = value end
		for _, entry in ipairs(self.Rows) do
			entry.Frame.BackgroundTransparency = value
			entry.Frame.TextTransparency = value
			entry.Stroke.Transparency = value
			entry.Indicator.BackgroundTransparency = value
		end
	end
	function controller:AddRow(order, label, bindFn, activeFn, always)
		local row = Core.new("TextLabel", {
			Name = "BindRow",
			Text = tostring(label or ""),
			TextTruncate = Enum.TextTruncate.None,
			TextScaled = false,
			TextSize = 12,
			Font = Enum.Font.Code,
			TextColor3 = steel,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Center,
			BackgroundColor3 = Color3.fromRGB(14, 16, 22),
			BackgroundTransparency = self._transparency,
			TextTransparency = self._transparency,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, 28),
			LayoutOrder = order or (#self.Rows + 1),
			ZIndex = 41,
			Parent = listHolder,
		})
		local rowStroke = Instance.new("UIStroke")
		rowStroke.Name = "Stroke"
		rowStroke.Color = Color3.fromRGB(31, 33, 43)
		rowStroke.Thickness = 1
		rowStroke.Transparency = self._transparency
		rowStroke.Parent = row
		local rowPadding = Instance.new("UIPadding")
		rowPadding.Name = "Padding"
		rowPadding.PaddingLeft = UDim.new(0, 12)
		rowPadding.PaddingRight = UDim.new(0, 8)
		rowPadding.PaddingTop = UDim.new(0, 2)
		rowPadding.PaddingBottom = UDim.new(0, 2)
		rowPadding.Parent = row
		local indicator = Core.new("Frame", {
			Name = "Indicator",
			Position = UDim2.fromOffset(-8, 6),
			Size = UDim2.fromOffset(2, 12),
			BackgroundColor3 = ice,
			BackgroundTransparency = self._transparency,
			Visible = false,
			Active = false,
			ZIndex = 42,
			Parent = row,
		})
		local entry = { Frame = row, Label = label, Bind = bindFn, Active = activeFn, Always = always, Stroke = rowStroke, Indicator = indicator }
		table.insert(self.Rows, entry)
		local update = function()
			local okBind, bindText = false, nil
			if type(bindFn) == "function" then okBind, bindText = pcall(bindFn) end
			if not okBind and type(bindFn) == "function" then bindText = "?" end
			local active = false
			if type(activeFn) == "function" then
				local okActive, value = pcall(activeFn)
				active = okActive and value == true
			end
			local filter = false
			if type(options.OnlyActive) == "function" then
				local okFilter, value = pcall(options.OnlyActive)
				if okFilter then filter = value end
			end
			row.Visible = always or filter == false or active
			if not row.Visible then return end
			if bindFn == nil then
				row.Text = tostring(label or "")
			else
				bindText = tostring(bindText)
				if bindText == "nil" or bindText == "" then bindText = "None" end
				row.Text = tostring(label or "") .. " [" .. bindText .. "]"
			end
			row.TextColor3 = active and ice or steel
			row.BackgroundColor3 = active and Color3.fromRGB(22, 27, 38) or Color3.fromRGB(14, 16, 22)
			rowStroke.Color = active and Color3.fromRGB(58, 70, 94) or Color3.fromRGB(31, 33, 43)
			indicator.Visible = active
		end
		entry.Update = update
		update()
		fitHud()
		return update
	end
	function controller:Fit()
		fitHud()
		task.defer(fitHud)
	end
	function controller:Refresh()
		for _, entry in ipairs(self.Rows) do entry.Update() end
		fitHud()
	end
	function controller:SetAccent()
		self:Refresh()
	end
	function controller:SetTheme()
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
		fitHud()
	end
	function controller:Destroy()
		if self._destroyed then return end
		self._destroyed = true
		for _, connection in ipairs({ dragBegan, dragChanged, dragEnded }) do pcall(function() connection:Disconnect() end) end
		if self._theme then
			pcall(function() self._theme:Release(self.Frame) end)
			self._theme:Destroy()
		end
		if self.Frame then self.Frame:Destroy() end
		if self._owned and self._parent then self._parent:Destroy() end
	end
	return controller
end

local function styleSettingsControl(root)
	if not root or not root.Parent or root:GetAttribute("VavilonSettingsStyled") then return end
	root:SetAttribute("VavilonSettingsStyled", true)
	local ice = Color3.fromRGB(158, 176, 204)
	local steel = Color3.fromRGB(110, 120, 140)
	local dark = Color3.fromRGB(11, 12, 16)
	local darkAlt = Color3.fromRGB(14, 16, 22)
	local hover = Color3.fromRGB(20, 24, 36)
	local border = Color3.fromRGB(31, 33, 43)
	local dangerBorder = Color3.fromRGB(201, 74, 90)
	local dangerText = Color3.fromRGB(201, 74, 90)
	local function walk(instance, callback)
		callback(instance)
		for _, child in ipairs(instance:GetChildren()) do walk(child, callback) end
	end
	local function hasAncestor(instance, names)
		local parent = instance.Parent
		while parent do
			if names[parent.Name] then return true end
			parent = parent.Parent
		end
		return false
	end
	local function paint(instance, color)
		if instance:IsA("Frame") or instance:IsA("TextButton") or instance:IsA("TextBox") then
			instance.BackgroundColor3 = color
			instance.BackgroundTransparency = 0
		end
	end
	local function outline(instance, color)
		local stroke = instance:FindFirstChildOfClass("UIStroke")
		if not stroke then
			stroke = Instance.new("UIStroke")
			stroke.Parent = instance
		end
		stroke.Color = color
		stroke.Thickness = 1
	end
	local function square(instance)
		for _, child in ipairs(instance:GetChildren()) do
			if child:IsA("UICorner") then child.CornerRadius = UDim.new(0, 0) end
		end
	end
	local function findDescendant(instance, name)
		for _, child in ipairs(instance:GetChildren()) do
			if child.Name == name then return child end
			local found = findDescendant(child, name)
			if found then return found end
		end
		return nil
	end
	local function danger(button)
		if button.Text == "Eject" then return true end
		for _, descendant in ipairs(button:GetDescendants()) do
			if (descendant:IsA("TextLabel") or descendant:IsA("TextButton")) and descendant.Text == "Eject" then return true end
		end
		return false
	end
	local function paintButton(button, hovered)
		local isDanger = danger(button)
		local background = hovered and hover or (isDanger and darkAlt or dark)
		local line = hovered and ice or (isDanger and dangerBorder or border)
		local caption = hovered and (isDanger and dangerText or ice) or ice
		paint(button, background)
		outline(button, line)
		square(button)
		button.Font = Enum.Font.Code
		button.TextColor3 = caption
		for _, descendant in ipairs(button:GetDescendants()) do
			if descendant:IsA("UICorner") then
				descendant.CornerRadius = UDim.new(0, 0)
			elseif descendant:IsA("Frame") and descendant.Name == "Fill" then
				paint(descendant, background)
			elseif descendant:IsA("Frame") and descendant.Name == "Line" then
				descendant.BackgroundColor3 = line
			elseif descendant:IsA("TextLabel") or descendant:IsA("TextButton") then
				descendant.Font = Enum.Font.Code
				descendant.TextColor3 = caption
			end
		end
	end
	walk(root, function(instance)
		if instance:IsA("TextLabel") or instance:IsA("TextButton") or instance:IsA("TextBox") then
			local currentSize = instance.TextSize
			instance.Font = Enum.Font.Code
			instance.TextSize = instance.Name == "Heading" and 13 or (currentSize >= 13 and 13 or (currentSize <= 11 and 11 or 12))
			instance.TextScaled = false
			instance.TextTruncate = instance.TextWrapped and Enum.TextTruncate.None or Enum.TextTruncate.AtEnd
		end
		if instance:IsA("UICorner") then
			instance.CornerRadius = UDim.new(0, 0)
		elseif instance:IsA("TextBox") then
			paint(instance, dark)
			instance.Font = Enum.Font.Code
			instance.TextColor3 = ice
			instance.PlaceholderColor3 = steel
			outline(instance, border)
			square(instance)
			instance.MouseEnter:Connect(function()
				paint(instance, hover)
				outline(instance, ice)
			end)
			instance.MouseLeave:Connect(function()
				paint(instance, dark)
				outline(instance, border)
			end)
			instance.Focused:Connect(function() outline(instance, ice) end)
			instance.FocusLost:Connect(function() outline(instance, border) end)
		elseif instance:IsA("TextLabel") then
			instance.Font = Enum.Font.Code
			local interactive = hasAncestor(instance, { Button = true, Face = true, Keybind = true, Cap = true, Key = true, Box = true })
			instance.TextColor3 = interactive and ice or steel
		elseif instance:IsA("TextButton") then
			instance.Font = Enum.Font.Code
			if instance.Name == "Button" or instance.Name == "Face" or instance.Name == "Keybind" then
				paintButton(instance, false)
				instance.MouseEnter:Connect(function() paintButton(instance, true) end)
				instance.MouseLeave:Connect(function() paintButton(instance, false) end)
			else
				local container = findDescendant(instance, "Cap") or findDescendant(instance, "Key") or findDescendant(instance, "Box")
				if container then
					local function hoverContainer(hovered)
						paint(container, hovered and hover or darkAlt)
						outline(container, hovered and ice or border)
						for _, descendant in ipairs(container:GetDescendants()) do
							if descendant:IsA("Frame") and descendant.Name == "Fill" then
								paint(descendant, hovered and hover or darkAlt)
							elseif descendant:IsA("Frame") and descendant.Name == "Line" then
								descendant.BackgroundColor3 = hovered and ice or border
							end
						end
					end
					instance.MouseEnter:Connect(function() hoverContainer(true) end)
					instance.MouseLeave:Connect(function() hoverContainer(false) end)
				end
			end
		elseif instance:IsA("Frame") then
			local container = instance.Name == "Box" or instance.Name == "Niche" or instance.Name == "Key" or instance.Name == "Cap" or instance.Name == "Side"
			if container then
				paint(instance, darkAlt)
				outline(instance, border)
				square(instance)
			elseif instance.Name == "Fill" and not hasAncestor(instance, { Face = true, Button = true, Keybind = true }) and hasAncestor(instance, { Box = true, Niche = true, Key = true, Cap = true, Side = true }) then
				paint(instance, darkAlt)
			elseif instance.Name == "Line" and not hasAncestor(instance, { Face = true, Button = true, Keybind = true }) and hasAncestor(instance, { Box = true, Niche = true, Key = true, Cap = true, Side = true }) then
				instance.BackgroundColor3 = border
			end
		end
	end)
end

local baseSectionNew = Section.new
function Section.new(tab, options, order, column)
	local section = baseSectionNew(tab, options, order, column)
	section.Frame = section.Instance
	if tab.Name == "Settings" or (tab.Page and tab.Page.Name == "Settings") then
		section.List.ChildAdded:Connect(function(child)
			task.defer(function()
				if child.Parent == section.List then styleSettingsControl(child) end
			end)
		end)
	end
	return section
end

function Section:_addControl(control, height)
	if height then control.Size = UDim2.new(1, 0, 0, height) end
	control.LayoutOrder = self:_nextOrder()
	control.Parent = self.List
	return control
end

local function buildOverview(window, tab)
	local player = Players.LocalPlayer
	tab:AddScene(Crypt)
	local session = tab:AddSection({ Name = "This session", Side = "Left" })
	session:AddLabel({ Name = "Player", Value = player.Name })
	local playersLabel = session:AddLabel({ Name = "Players here", Value = #Players:GetPlayers() })
	local timeLabel = session:AddLabel({ Name = "Time played", Value = "00:00" })
	local fpsGraph = session:AddGraph({ Name = "Frame rate", Suffix = " fps", Ceiling = 75 })
	local frames, elapsed = 0, 0
	tab:_registerDemoCleanup(window:_addAnimator(function(deltaTime)
		frames = frames + 1
		elapsed = elapsed + deltaTime
		if elapsed >= 0.5 then
			fpsGraph:Push(frames / elapsed)
			local seconds = math.floor(workspace.DistributedGameTime)
			timeLabel:Set(string.format("%02d:%02d", math.floor(seconds / 60), seconds % 60))
			playersLabel:Set(#Players:GetPlayers())
			frames, elapsed = 0, 0
		end
	end))
	local reaper = tab:AddSection({ Name = "The Reaper", Side = "Right" })
	for _, switch in ipairs({
		{ "Show the Reaper", "SetEnabled" },
		{ "Eyes follow the cursor", "SetTracking" },
		{ "Breathing", "SetBreathing" },
		{ "Smoke on the exhale", "SetSmoke" },
	}) do
		reaper:AddToggle({
			Name = switch[1],
			Default = true,
			Callback = function(enabled)
				window.Reaper[switch[2]](window.Reaper, enabled)
			end,
		})
	end
	reaper:AddButton({
		Name = "Replay entrance",
		Primary = true,
		Callback = function()
			window:ReplayEntrance()
		end,
	})
end

local function buildCamera(window, tab)
	local minFov, maxFov = 40, 110
	local firstPerson, free = "First person", "Free"
	local player = Players.LocalPlayer
	local defaultFov = workspace.CurrentCamera.FieldOfView
	local fovGlide = window.Motion:Value(defaultFov, 16, function(value)
		workspace.CurrentCamera.FieldOfView = value
	end, 0.02)
	local fov
	tab:AddScene(Graveyard({
		Fov = function()
			return workspace.CurrentCamera.FieldOfView
		end,
		SetFov = function(value)
			if fov then fov:Set(value) end
		end,
	}))
	local view = tab:AddSection({ Name = "Field of view", Side = "Left" })
	fov = view:AddSlider({
		Name = "Angle",
		Min = minFov,
		Max = maxFov,
		Default = defaultFov,
		Suffix = "°",
		Callback = function(value)
			fovGlide:To(value)
		end,
	})
	view:AddKeybind({
		Name = "Zoom in",
		Default = Enum.KeyCode.V,
		Pressed = function()
			fovGlide:To(fovGlide.goal > minFov and minFov or fov:Get())
		end,
	})
	view:AddButton({
		Name = "Reset angle",
		Callback = function()
			fov:Set(defaultFov)
		end,
	})
	local distance = tab:AddSection({ Name = "Distance", Side = "Right" })
	distance:AddSlider({
		Name = "Farthest zoom",
		Min = 10,
		Max = 200,
		Default = math.min(player.CameraMaxZoomDistance, 200),
		Suffix = " studs",
		Callback = function(value)
			player.CameraMaxZoomDistance = value
		end,
	})
	distance:AddChoice({
		Name = "View",
		Options = { free, firstPerson },
		Default = player.CameraMode == Enum.CameraMode.LockFirstPerson and firstPerson or free,
		Callback = function(mode)
			player.CameraMode = mode == firstPerson and Enum.CameraMode.LockFirstPerson or Enum.CameraMode.Classic
		end,
	})
end

local function buildWorld(window, tab)
	local original = {}
	for _, property in ipairs({
		"ClockTime", "Brightness", "ExposureCompensation", "GlobalShadows", "Ambient", "FogColor", "FogEnd",
	}) do
		original[property] = Lighting[property]
	end
	local worldControls = {}
	local function bind(property)
		return function(value)
			Lighting[property] = value
		end
	end
	tab:AddScene(Valley({
		SetTime = function(hours)
			if worldControls.ClockTime then worldControls.ClockTime:Set(hours) end
		end,
	}))
	local light = tab:AddSection({ Name = "Light", Side = "Left" })
	worldControls.ClockTime = light:AddSlider({
		Name = "Time of day",
		Min = 0,
		Max = 24,
		Step = 0.25,
		Default = original.ClockTime,
		Format = function(hours)
			return string.format("%02d:%02d", math.floor(hours), math.floor(hours % 1 * 60 + 0.5))
		end,
		Parse = function(text)
			local hours, minutes = string.match(text, "^%s*(%d+):(%d+)%s*$")
			return hours and tonumber(hours) + tonumber(minutes) / 60 or tonumber(text)
		end,
		Callback = bind("ClockTime"),
	})
	worldControls.Brightness = light:AddSlider({
		Name = "Brightness", Min = 0, Max = 10, Step = 0.1, Default = original.Brightness, Callback = bind("Brightness"),
	})
	worldControls.ExposureCompensation = light:AddSlider({
		Name = "Exposure", Min = -3, Max = 3, Step = 0.1, Default = original.ExposureCompensation,
		Callback = bind("ExposureCompensation"),
	})
	worldControls.GlobalShadows = light:AddToggle({
		Name = "Shadows", Default = original.GlobalShadows, Callback = bind("GlobalShadows"),
	})
	local air = tab:AddSection({ Name = "Air", Side = "Right" })
	worldControls.Ambient = air:AddColorPicker({
		Name = "Ambient light", Default = original.Ambient, Callback = bind("Ambient"),
	})
	worldControls.FogColor = air:AddColorPicker({
		Name = "Fog color", Default = original.FogColor, Callback = bind("FogColor"),
	})
	worldControls.FogEnd = air:AddSlider({
		Name = "Fog distance", Min = 50, Max = 5000, Step = 50, Default = original.FogEnd, Suffix = " studs",
		Callback = bind("FogEnd"),
	})
	air:AddButton({
		Name = "Restore original light",
		Callback = function()
			for property, control in pairs(worldControls) do
				control:Set(original[property], true)
				Lighting[property] = original[property]
			end
			window._controller:Notify({ Title = "World", Text = "Original light restored" })
		end,
	})
end

local function buildInterface(window, tab)
	local controller = window._controller
	local raven = tab:AddScene(Raven)
	local messageText = "The Reaper is here"
	raven:SetMessage(messageText)
	local post = tab:AddSection({ Name = "Raven post", Side = "Left" })
	local message = post:AddInput({
		Name = "Message",
		Default = messageText,
		Placeholder = "Write a message",
		MaxLength = 32,
		Typing = function(text)
			raven:SetMessage(text)
		end,
	})
	local duration = post:AddSlider({ Name = "Stays for", Min = 1, Max = 10, Default = 4, Suffix = " s" })
	post:AddButton({
		Name = "Send notification",
		Primary = true,
		Callback = function()
			local text, seconds = message:Get(), duration:Get()
			raven:Send(function()
				controller:Notify({ Title = "Raven post", Text = text, Duration = seconds })
			end)
		end,
	})
	local general = tab:AddSection({ Name = "Menu", Side = "Right" })
	general:AddKeybind({
		Name = "Menu key",
		Default = window._toggleKey or Enum.KeyCode.RightShift,
		AllowNone = false,
		Callback = function(key)
			controller:SetToggleKey(key)
			if window.OnMenuKeyChanged then window.OnMenuKeyChanged(key) end
		end,
	})
	general:AddToggle({
		Name = "Smooth motion",
		Default = true,
		Callback = function(enabled)
			controller:SetSmoothMotion(enabled)
		end,
	})
	general:AddParagraph({
		Text = "Drag the window by its upper edge. While you choose a key, Escape cancels.",
	})
end

local SceneIntegration = (function()
    local builders = {
        ["Silent Aim"] = Scenes.BuildSilentAim,
        Camlock = Scenes.BuildCamlock,
        ["Bullet Spread"] = Scenes.BuildBulletSpread,
        Resolver = Scenes.BuildResolver,
        Visuals = Scenes.BuildVisuals,
        ESP = Scenes.BuildESP,
        Misc = Scenes.BuildMisc,
        ["Skin Changer"] = Scenes.BuildSkinChanger,
        Hitbox = Scenes.BuildHitbox,
        Orbit = Scenes.BuildOrbit,
    }

    local SCENE_ALIASES = { Rage = "Hitbox", Combat = "Camlock" }
    local function canonical(tabName)
        return SCENE_ALIASES[tabName] or tabName
    end

    local function number(value, fallback)
        return tonumber(value) or fallback
    end

    local function field(parent, key, fallback)
        if type(parent) ~= "table" then return fallback end
        local value = parent[key]
        if value == nil then return fallback end
        return value
    end

    local function externalPart(value)
        value = tostring(value or "Head")
        if value == "Head" then return "Head" end
        if value == "Body" or value == "Torso" or value == "UpperTorso"
            or value == "LowerTorso" or value == "HumanoidRootPart" then
            return "Torso"
        end
        if value:find("Arm", 1, true) then return "Arms" end
        if value:find("Leg", 1, true) or value:find("Foot", 1, true) then return "Legs" end
        return "Head"
    end

    local function actualPart(tabName, part, current)
        current = tostring(current or "")
        if part == "Torso" then
            return tabName == "Camlock" and "UpperTorso" or "Body"
        elseif part == "Arms" then
            if tabName == "Camlock" then
                return current:find("Right", 1, true) and "RightUpperArm" or "LeftUpperArm"
            end
            return current == "Right Arm" and "Right Arm" or "Left Arm"
        elseif part == "Legs" then
            if tabName == "Camlock" then
                return current:find("Right", 1, true) and "RightUpperLeg" or "LeftUpperLeg"
            end
            return current == "Right Leg" and "Right Leg" or "Left Leg"
        end
        return "Head"
    end

    local function sceneWeapon(value)
        local name = tostring(value or "Revolver")
        if name == "Revolver" or name == "Double-Barrel" or name == "Knife" or name == "SMG" then
            return name
        end
        local lower = string.lower(name)
        if lower:find("knife", 1, true) then return "Knife" end
        if lower:find("shotgun", 1, true) or lower:find("double", 1, true) then return "Double-Barrel" end
        if lower:find("silencerar", 1, true) or lower:find("smg", 1, true)
            or lower:find("ak47", 1, true) or lower:find("p90", 1, true)
            or lower:find("lmg", 1, true) or lower:find("aug", 1, true)
            or lower:find("rifle", 1, true) or lower:find("drumgun", 1, true)
            or lower == "ar" then
            return "SMG"
        end
        if lower:find("silencer", 1, true) or lower:find("revolver", 1, true)
            or lower:find("deagle", 1, true) or lower:find("glock", 1, true)
            or lower:find("pistol", 1, true) or lower:find("flintlock", 1, true) then
            return "Revolver"
        end
        return "SMG"
    end

    local function skinColor(value)
        local name = tostring(value or "Default")
        local colors = {
            Color3.fromRGB(158, 176, 204), Color3.fromRGB(143, 112, 160),
            Color3.fromRGB(88, 155, 255), Color3.fromRGB(163, 230, 53),
            Color3.fromRGB(251, 191, 36),
        }
        local hash = 0
        for index = 1, #name do hash = (hash * 33 + string.byte(name, index)) % 997 end
        return colors[hash % #colors + 1]
    end

    local function readState(tabName, settings, tab)
        local result = {}
        if tabName == "Silent Aim" then
            local silent = settings.Silent or {}
            result.fov = number(field(silent, "FOV", 120), 120)
            result.hitChance = number(field(silent, "HitChance", 100), 100)
            result.targetPart = externalPart(field(silent, "AimPart", "Head"))
        elseif tabName == "Camlock" then
            local camlock = settings.Camlock or {}
            result.enabled = field(camlock, "Enabled", false) == true
            result.targetPart = externalPart(field(camlock, "HitPart", "UpperTorso"))
            result.smoothness = number(field(camlock, "Smooth", 0.25), 0.25)
            result.predictionX = number(field(camlock, "PredictionX", 0.13), 0.13)
            result.predictionY = number(field(camlock, "PredictionY", 0.12), 0.12)
        elseif tabName == "Bullet Spread" then
            local silent = settings.Silent or {}
            result.spreadX = number(field(silent, "HorizontalSpread", field(silent, "Spread", 30)), 30)
            result.spreadY = number(field(silent, "VerticalSpread", field(silent, "Spread", 30)), 30)
        elseif tabName == "Resolver" then
            local resolver = settings.Resolver or {}
            result.forgiveness = math.clamp(number(field(resolver, "Forgiveness", 10), 10) / 20, 0, 1)
            result.refreshTime = math.clamp(number(field(resolver, "Refresh", 1.5), 1.5) / 10, 0.02, 1)
        elseif tabName == "Hitbox" then
            local hitbox = settings.Hitbox or {}
            local fallback = number(field(hitbox, "HeadSize", 5), 5)
            result.sizeX = number(field(hitbox, "Width", fallback), fallback)
            result.sizeY = number(field(hitbox, "Height", fallback), fallback)
            result.sizeZ = number(field(hitbox, "Depth", fallback), fallback)
        elseif tabName == "ESP" then
            local esp = settings.ESP or {}
            result.box = field(esp, "Box", false) == true
            result.health = field(esp, "Health", false) == true
            result.name = field(esp, "Name", false) == true
            result.distance = field(esp, "Distance", false) == true
            result.tracer = field(esp, "Tracer", false) == true
            local color = field(esp, "Color", nil)
            result.espColor = typeof(color) == "Color3" and color or Color3.fromRGB(158, 176, 204)
            result.hp = 100
            result.targetName = "Target_R15"
            result.dist = 42
        elseif tabName == "Misc" then
            local speed = settings.Speed or {}
            local jump = settings.Jump or {}
            result.walkSpeed = number(field(speed, "Value", 50), 50)
            result.jumpPower = number(field(jump, "Value", 100), 100)
            result.speedEnabled = field(speed, "Enabled", false) == true
            result.speedActive = field(speed, "Active", false) == true
            result.jumpEnabled = field(jump, "Enabled", false) == true
            result.jumpActive = field(jump, "Active", false) == true
        elseif tabName == "Skin Changer" then
            local weapon = tab.Page:GetAttribute("VavilonWeapon") or "Revolver"
            local skinName = tostring(tab.Page:GetAttribute("VavilonSkin") or "Default")
            result.weapon = sceneWeapon(weapon)
            result.skinName = skinName
            result.skinColor = skinColor(skinName)
        end
        return result
    end

    return {
        Rows = 58,
        Supports = function(tabName)
            return builders[canonical(tabName)] ~= nil
        end,
        Build = function(scene, tabName, options, tab)
            options = options or {}
            tabName = canonical(tabName)
            local settings = options.Settings or {}
            local liveState = tabName == "Hitbox" or tabName == "Orbit"
            if tabName == "Hitbox" then settings.Hitbox = settings.Hitbox or {} end
            if tabName == "Orbit" then settings.Strafe = settings.Strafe or {} end
            if tabName == "Silent Aim" then settings.Silent = settings.Silent or {} end
            if tabName == "Camlock" then settings.Camlock = settings.Camlock or {} end
            scene.Stage.Active = true
            local state = liveState and settings or readState(tabName, settings, tab)
            local controller
            local callbacks = {}
            callbacks.onKeyPress = function(index)
                if options.OnShot then pcall(options.OnShot, index) end
            end
            if tabName == "Silent Aim" or tabName == "Camlock" then
                callbacks.onSelectPart = function(part)
                    local silentPart = actualPart("Silent Aim", part, field(settings.Silent, "AimPart", "Head"))
                    local camPart = actualPart("Camlock", part, field(settings.Camlock, "HitPart", "UpperTorso"))
                    state.targetPart = part
                    if tabName == "Silent Aim" then
                        settings.Silent.AimPart = silentPart
                    else
                        settings.Camlock.HitPart = camPart
                    end
                    if options.OnTargetPart then options.OnTargetPart(silentPart, camPart, part) end
                    if controller and controller.Update then controller.Update(state) end
                end
            end
            controller = builders[tabName](scene.Stage, state, callbacks)
            for _, descendant in ipairs(scene.Stage:GetDescendants()) do
                if descendant:IsA("TextButton") then descendant.Active = true end
            end
            local function sync(force)
                if liveState then
                    if controller and controller.Update then controller.Update() end
                    return
                end
                local nextState = readState(tabName, settings, tab)
                local changed = force == true
                for key, value in pairs(nextState) do
                    if state[key] ~= value then
                        state[key] = value
                        changed = true
                    end
                end
                if changed and controller and controller.Update then controller.Update(state) end
            end
            scene.Step = function()
                sync(false)
            end
            function scene:Update(nextState)
                if nextState then
                    if liveState then
                        local key = tabName == "Hitbox" and "Hitbox" or "Strafe"
                        local target = settings[key]
                        local source = type(nextState[key]) == "table" and nextState[key] or nextState
                        for field, value in pairs(source) do
                            if field ~= "Hitbox" and field ~= "Strafe" then target[field] = value end
                        end
                    else
                        for key, value in pairs(nextState) do state[key] = value end
                    end
                end
                if controller and controller.Update then controller.Update(state) end
            end
            function scene:Refresh()
                sync(true)
            end
            function scene:SetWeapon(weapon, skinName)
                if weapon then tab.Page:SetAttribute("VavilonWeapon", weapon) end
                if skinName then tab.Page:SetAttribute("VavilonSkin", skinName) end
                sync(true)
            end
            function scene:SetSkin(skinName)
                if skinName then tab.Page:SetAttribute("VavilonSkin", skinName) end
                sync(true)
            end
            scene.Controller = controller
            sync(true)
            return scene
        end,
    }
end)()

function Adapter.BuildTabScene(self, tab, tabName, options)
	if not SceneIntegration.Supports(tabName) then return nil end
	return tab:AddScene({
		Rows = SceneIntegration.Rows,
		Build = function(scene) SceneIntegration.Build(scene, tabName, options, tab) end,
	})
end

function Adapter.BuildDemoTab(self, name, window, tab)
	if name == "Overview" then
		buildOverview(window, tab)
	elseif name == "Camera" then
		buildCamera(window, tab)
	elseif name == "World" then
		buildWorld(window, tab)
	elseif name == "Interface" then
		buildInterface(window, tab)
	else
		error("Unknown demo tab: " .. tostring(name))
	end
	return tab
end

return Adapter
end

return import("NovaAdapter")
