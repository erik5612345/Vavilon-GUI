--!nocheck
-- vavilon_extra.lua : клиентский кастомизатор R15 + превью. Использование: local Extra = loadstring(src)()

local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local UserInputService = game:GetService("UserInputService")

local Extra = {}
Extra.CurrentEmotes = {}

local KORBLOX_NAME = "VavilonKorbloxBone"
local KORBLOX_LEG_ASSET = 139607718
local ATTR_BUILTIN = "VavilonBuiltinKorblox"
local ATTR_CUSTOM = "VavilonCustomKorblox"

local C = {
	bg = Color3.fromRGB(5, 5, 7), panel = Color3.fromRGB(11, 12, 16), border = Color3.fromRGB(31, 33, 43),
	ice = Color3.fromRGB(158, 176, 204), cyan = Color3.fromRGB(92, 225, 230),
	stone = Color3.fromRGB(17, 18, 24), stone2 = Color3.fromRGB(22, 24, 31), wood = Color3.fromRGB(38, 29, 28),
}

local R15 = {
	"HumanoidRootPart", "LowerTorso", "UpperTorso", "Head",
	"LeftUpperArm", "LeftLowerArm", "LeftHand", "RightUpperArm", "RightLowerArm", "RightHand",
	"LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "RightUpperLeg", "RightLowerLeg", "RightFoot",
}
local RIGHT_LEG = { "RightUpperLeg", "RightLowerLeg", "RightFoot" }
local SCALES = { "BodyHeightScale", "BodyWidthScale", "BodyDepthScale", "HeadScale", "BodyProportionScale", "BodyTypeScale" }
local CLOTHES = { "Shirt", "Pants", "ShirtGraphic", "BodyColors" }
local ANIMS = { "idle", "walk", "run", "jump", "fall", "climb", "swim", "swimidle", "mood" }

local snapshots = {}
local generations = setmetatable({}, { __mode = "k" })

---------------------------------------------------------------- helpers
local function safe(fn, ...)
	local ok, result = pcall(fn, ...)
	if ok then return result end
	return nil
end

local function isHeadVisual(obj)
	return obj:IsA("Decal") or obj:IsA("Texture") or obj:IsA("SurfaceAppearance")
		or obj:IsA("FaceControls") or obj:IsA("DataModelMesh")
end

local function cloneSafe(obj)
	local old = obj.Archivable
	obj.Archivable = true
	local copy = obj:Clone()
	obj.Archivable = old
	return copy
end

local function replaceWrapTargets(dst, src)
	for _, child in ipairs(dst:GetChildren()) do
		if child:IsA("WrapTarget") then child:Destroy() end
	end
	for _, child in ipairs(src:GetChildren()) do
		if child:IsA("WrapTarget") then cloneSafe(child).Parent = dst end
	end
end

local function findMotors(character)
	local list = {}
	for _, partName in ipairs(R15) do
		local part = character:FindFirstChild(partName)
		if part then
			for _, m in ipairs(part:GetChildren()) do
				if m:IsA("Motor6D") then list[partName .. "/" .. m.Name] = m end
			end
		end
	end
	return list
end

local function restartAnimate(character)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local animate = character:FindFirstChild("Animate")
	if animate and animate:IsA("LocalScript") then animate.Disabled = true end
	local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
	if animator then
		for _, track in ipairs(animator:GetPlayingAnimationTracks()) do
			local p = track.Priority
			if p == Enum.AnimationPriority.Core or p == Enum.AnimationPriority.Idle or p == Enum.AnimationPriority.Movement then
				track:Stop(0)
			end
		end
	end
	if animate and animate:IsA("LocalScript") then
		task.defer(function()
			if animate.Parent then animate.Disabled = false end
		end)
	end
end

local function syncEmotes(character, emotes, equipped)
	Extra.CurrentEmotes = emotes or {}
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local hd = humanoid and humanoid:FindFirstChildOfClass("HumanoidDescription")
	if not hd then return end
	pcall(function() hd:SetEmotes(emotes or {}) end)
	pcall(function() hd:SetEquippedEmotes(equipped or {}) end)
	if firesignal then
		pcall(function() firesignal(hd.EmotesChanged, hd:GetEmotes()) end)
		pcall(function() firesignal(hd.EquippedEmotesChanged, hd:GetEquippedEmotes()) end)
	end
end

---------------------------------------------------------------- ResolveUserId
function Extra.ResolveUserId(nameOrId)
	local text = tostring(nameOrId or ""):match("^%s*(.-)%s*$")
	if text == "" then return nil, "пустой ввод" end
	if text:match("^%d+$") then return tonumber(text) end

	local req = request or http_request or (syn and syn.request)
	if req then
		local ok, id = pcall(function()
			local res = req({
				Url = "https://users.roblox.com/v1/usernames/users",
				Method = "POST",
				Headers = { ["Content-Type"] = "application/json" },
				Body = HttpService:JSONEncode({ usernames = { text }, excludeBannedUsers = false }),
			})
			assert(res and res.StatusCode == 200, "HTTP error")
			local body = HttpService:JSONDecode(res.Body)
			return body.data[1] and body.data[1].id
		end)
		if ok and id then return id end
	end

	local ok, id = pcall(function() return Players:GetUserIdFromNameAsync(text) end)
	if ok and id then return id end
	return nil, "пользователь не найден: " .. text
end

local function fetchDescription(userId)
	return safe(function() return Players:GetHumanoidDescriptionFromUserIdAsync(userId) end)
		or safe(function() return Players:GetHumanoidDescriptionFromUserId(userId) end)
end

local function buildModel(desc)
	return safe(function() return Players:CreateHumanoidModelFromDescriptionAsync(desc, Enum.HumanoidRigType.R15) end)
		or safe(function() return Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15) end)
end

---------------------------------------------------------------- snapshot
local function snapshot(character)
	if snapshots[character] then return snapshots[character] end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local snap = { parts = {}, motors = {}, scales = {}, clothes = {}, accessories = {}, head = {}, anims = {} }

	for _, name in ipairs(R15) do
		local part = character:FindFirstChild(name)
		if part and part:IsA("BasePart") then
			local data = {
				size = part.Size, transparency = part.Transparency, color = part.Color,
				attachments = {}, originals = {},
			}
			if part:IsA("MeshPart") then
				data.mesh = cloneSafe(part)
				for _, child in ipairs(data.mesh:GetChildren()) do
					if not child:IsA("WrapTarget") then child:Destroy() end
				end
			end
			for _, child in ipairs(part:GetChildren()) do
				if child:IsA("Attachment") then
					data.attachments[child.Name] = child.CFrame
					local op = child:FindFirstChild("OriginalPosition")
					if op then data.originals[child.Name] = op.Value end
				end
			end
			local os = part:FindFirstChild("OriginalSize")
			data.originalSize = os and os.Value
			snap.parts[name] = data
		end
	end

	for key, motor in pairs(findMotors(character)) do
		snap.motors[key] = { motor.C0, motor.C1 }
	end

	if humanoid then
		snap.autoScale = humanoid.AutomaticScalingEnabled
		snap.hipHeight = humanoid.HipHeight
		for _, name in ipairs(SCALES) do
			local v = humanoid:FindFirstChild(name)
			if v then snap.scales[name] = v.Value end
		end
		local hd = humanoid:FindFirstChildOfClass("HumanoidDescription")
		if hd then
			snap.emotes = safe(function() return hd:GetEmotes() end)
			snap.equipped = safe(function() return hd:GetEquippedEmotes() end)
		end
	end

	for _, child in ipairs(character:GetChildren()) do
		if child:IsA("Accessory") then
			table.insert(snap.accessories, cloneSafe(child))
		elseif table.find(CLOTHES, child.ClassName) then
			table.insert(snap.clothes, cloneSafe(child))
		end
	end

	local head = character:FindFirstChild("Head")
	if head then
		for _, child in ipairs(head:GetChildren()) do
			if isHeadVisual(child) then table.insert(snap.head, cloneSafe(child)) end
		end
	end

	local animate = character:FindFirstChild("Animate")
	if animate then
		for _, value in ipairs(animate:GetChildren()) do
			if value:IsA("StringValue") then snap.anims[value.Name] = cloneSafe(value) end
		end
	end

	snapshots[character] = snap
	character.AncestryChanged:Connect(function(_, parent)
		if not parent then
			task.defer(function()
				if not character.Parent then snapshots[character] = nil end
			end)
		end
	end)
	return snap
end

---------------------------------------------------------------- accessories / face / anims
local function attachAccessory(character, accessory)
	local handle = accessory:FindFirstChild("Handle")
	if not handle then accessory:Destroy() return end
	for _, d in ipairs(accessory:GetDescendants()) do
		if d:IsA("JointInstance") or d:IsA("WeldConstraint") then
			if d.Name == "AccessoryWeld" then d:Destroy() end
		end
	end

	local target, c0, c1
	for _, att in ipairs(handle:GetChildren()) do
		if att:IsA("Attachment") then
			for _, name in ipairs(R15) do
				local part = character:FindFirstChild(name)
				local other = part and part:FindFirstChild(att.Name)
				if other and other:IsA("Attachment") then
					target, c0, c1 = part, other.CFrame, att.CFrame
					break
				end
			end
		end
		if target then break end
	end
	if not target then
		target = character:FindFirstChild("Head")
		c0, c1 = CFrame.new(0, 0.5, 0), CFrame.new()
	end
	if not target then accessory:Destroy() return end

	handle.Anchored = false
	handle.CanCollide = false
	handle.Massless = true
	handle.CFrame = target.CFrame * c0 * c1:Inverse()
	accessory.Parent = character

	local old = handle:FindFirstChild("AccessoryWeld")
	if old then old:Destroy() end
	local weld = Instance.new("Weld")
	weld.Name = "AccessoryWeld"
	weld.Part0, weld.Part1 = target, handle
	weld.C0, weld.C1 = c0, c1
	weld.Parent = handle
end

local function clearLook(character)
	for _, child in ipairs(character:GetChildren()) do
		if child:IsA("Accessory") or child:IsA("CharacterMesh") or table.find(CLOTHES, child.ClassName) then
			child:Destroy()
		end
	end
	local head = character:FindFirstChild("Head")
	if head then
		for _, child in ipairs(head:GetChildren()) do
			if isHeadVisual(child) then child:Destroy() end
		end
	end
end

local function applyFace(character, refModel, appModel, desc)
	local head = character:FindFirstChild("Head")
	if not head then return end
	local refHead = refModel:FindFirstChild("Head")
	local hasFace = false
	if refHead then
		for _, child in ipairs(refHead:GetChildren()) do
			if isHeadVisual(child) then
				cloneSafe(child).Parent = head
				if child:IsA("Decal") or child:IsA("FaceControls") or child:IsA("SurfaceAppearance") then hasFace = true end
			end
		end
		if refHead:IsA("MeshPart") and refHead.TextureID ~= "" then hasFace = true end
	end
	if hasFace then return end

	local face = appModel and appModel:FindFirstChild("face", true)
	if face and face:IsA("Decal") then
		cloneSafe(face).Parent = head
	elseif desc.Face and desc.Face > 0 then
		-- desc.Face это id ассета, а не текстуры; GetObjects есть только в некоторых средах
		local objects = safe(function() return game:GetObjects("rbxassetid://" .. desc.Face) end)
		if objects and objects[1] and objects[1]:IsA("Decal") then objects[1].Parent = head end
	end
end

local function applyAnimations(character, refModel, appModel)
	local animate = character:FindFirstChild("Animate")
	if not animate then return end
	local sources = {}
	if appModel then
		table.insert(sources, appModel:FindFirstChild("R15Anim"))
		table.insert(sources, appModel:FindFirstChild("Animate"))
	end
	-- refModel идёт последним и имеет приоритет
	table.insert(sources, refModel:FindFirstChild("Animate"))

	for _, source in pairs(sources) do
		for _, name in ipairs(ANIMS) do
			local value = source:FindFirstChild(name)
			if value and value:FindFirstChildOfClass("Animation") then
				local old = animate:FindFirstChild(name)
				if old then old:Destroy() end
				cloneSafe(value).Parent = animate
			end
		end
	end
end

---------------------------------------------------------------- Korblox
local function removeBone(character)
	local bone = character:FindFirstChild(KORBLOX_NAME)
	while bone do
		bone:Destroy()
		bone = character:FindFirstChild(KORBLOX_NAME)
	end
end

local function setLegTransparency(character, upper, lower, foot)
	local values = { upper, lower, foot }
	for i, name in ipairs(RIGHT_LEG) do
		local part = character:FindFirstChild(name)
		if part then part.Transparency = values[i] end
	end
end

function Extra.SetKorblox(character, enabled)
	if not character then return false end
	removeBone(character)
	character:SetAttribute(ATTR_CUSTOM, enabled == true)
	if not enabled then
		local hidden = character:GetAttribute(ATTR_BUILTIN) and 1 or 0
		setLegTransparency(character, 0, hidden, hidden)
		return true
	end

	local upper = character:FindFirstChild("RightUpperLeg")
	if not upper then return false end
	setLegTransparency(character, 1, 1, 1)

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local heightValue = humanoid and humanoid:FindFirstChild("BodyHeightScale")
	local scale = heightValue and heightValue.Value or 1

	local bone = Instance.new("Part")
	bone.Name = KORBLOX_NAME
	bone.Size = Vector3.new(1, 2, 1)
	bone.CanCollide, bone.CanTouch, bone.CanQuery = false, false, false
	bone.Massless = true

	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.FileMesh
	mesh.MeshId = "rbxassetid://101851696"
	mesh.TextureId = "rbxassetid://101851254"
	mesh.Scale = Vector3.one * scale
	mesh.Parent = bone

	local offset = CFrame.new(0, -0.66 * scale, 0)
	bone.CFrame = upper.CFrame * offset
	local weld = Instance.new("Weld")
	weld.Part0, weld.Part1 = upper, bone
	weld.C0 = offset
	weld.Parent = bone
	bone.Parent = character
	return true
end

local function detectBuiltinKorblox(refModel, desc)
	if desc.RightLeg == KORBLOX_LEG_ASSET then return true end
	local value = refModel:FindFirstChild("BodyHeightScale", true)
	local h = math.max(value and value.Value or 1, 0.1)
	local lower = refModel:FindFirstChild("RightLowerLeg")
	local foot = refModel:FindFirstChild("RightFoot")
	-- делим на рост, чтобы миниатюрные тела не считались Korblox
	return (lower ~= nil and lower.Size.Y / h < 0.8) or (foot ~= nil and foot.Size.Y / h < 0.25)
end

---------------------------------------------------------------- Apply / Reset
local function applyBody(character, refModel)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local refHumanoid = refModel:FindFirstChildOfClass("Humanoid")

	-- иначе авто-скейл перезапишет наши Size из старых OriginalSize
	humanoid.AutomaticScalingEnabled = false
	for _, name in ipairs(SCALES) do
		local dst, src = humanoid:FindFirstChild(name), refHumanoid:FindFirstChild(name)
		if dst and src then dst.Value = src.Value end
	end

	for _, name in ipairs(R15) do
		local dst, src = character:FindFirstChild(name), refModel:FindFirstChild(name)
		if dst and src then
			if dst:IsA("MeshPart") and src:IsA("MeshPart") then
				local ok, err = pcall(function() dst:ApplyMesh(src) end)
				if not ok then warn("[Extra] ApplyMesh " .. name .. ": " .. tostring(err)) end
				dst.TextureID = src.TextureID
				replaceWrapTargets(dst, src)
			end
			dst.Size = src.Size
			dst.Color = src.Color

			local srcSize, dstSize = src:FindFirstChild("OriginalSize"), dst:FindFirstChild("OriginalSize")
			if srcSize and dstSize then dstSize.Value = srcSize.Value end

			for _, att in ipairs(src:GetChildren()) do
				if att:IsA("Attachment") then
					local target = dst:FindFirstChild(att.Name)
					if not target then
						target = Instance.new("Attachment")
						target.Name = att.Name
						target.Parent = dst
					end
					target.CFrame = att.CFrame
					local a, b = att:FindFirstChild("OriginalPosition"), target:FindFirstChild("OriginalPosition")
					if a and b then b.Value = a.Value end
				end
			end
		end
	end

	local refMotors = findMotors(refModel)
	for key, motor in pairs(findMotors(character)) do
		local src = refMotors[key]
		if src then motor.C0, motor.C1 = src.C0, src.C1 end
	end
	humanoid.HipHeight = refHumanoid.HipHeight
end

function Extra.ApplyAppearance(character, nameOrId)
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.RigType ~= Enum.HumanoidRigType.R15 then
		return false, "нужен R15-персонаж"
	end
	local generation = (generations[character] or 0) + 1
	generations[character] = generation

	local userId, err = Extra.ResolveUserId(nameOrId)
	if not userId then return false, err end

	-- сначала всё загружаем, потом меняем: при ошибке персонаж не трогается
	local appModel = safe(function() return Players:GetCharacterAppearanceAsync(userId) end)
	local desc = fetchDescription(userId)
	local refModel = desc and buildModel(desc)

	local function cleanup()
		if appModel then appModel:Destroy() end
		if refModel then refModel:Destroy() end
	end
	if not refModel then cleanup() return false, "не удалось загрузить аватар" end
	if generations[character] ~= generation or not character.Parent then
		cleanup()
		return false, "запрос устарел"
	end

	local ok, applyError = pcall(function()
		snapshot(character)
		local custom = character:GetAttribute(ATTR_CUSTOM) == true
		removeBone(character)
		clearLook(character)
		applyBody(character, refModel)

		-- refModel первым: его аксессуары уже отмасштабированы под тело
		local source = refModel:FindFirstChildOfClass("Accessory") and refModel or appModel
		if source then
			for _, child in ipairs(source:GetChildren()) do
				if child:IsA("Accessory") then attachAccessory(character, cloneSafe(child)) end
			end
		end
		for _, className in ipairs(CLOTHES) do
			local item = refModel:FindFirstChildOfClass(className)
				or (appModel and appModel:FindFirstChildOfClass(className))
			if item then cloneSafe(item).Parent = character end
		end

		applyFace(character, refModel, appModel, desc)

		local builtin = detectBuiltinKorblox(refModel, desc)
		character:SetAttribute(ATTR_BUILTIN, builtin)
		if custom then
			Extra.SetKorblox(character, true)
		else
			local hidden = builtin and 1 or 0
			setLegTransparency(character, 0, hidden, hidden)
		end

		applyAnimations(character, refModel, appModel)
		restartAnimate(character)
		syncEmotes(character, safe(function() return desc:GetEmotes() end),
			safe(function() return desc:GetEquippedEmotes() end))
	end)

	cleanup()
	if not ok then return false, tostring(applyError) end
	return true
end

function Extra.ResetAppearance(character)
	if not character then return false, "нет персонажа" end
	generations[character] = (generations[character] or 0) + 1
	local snap = snapshots[character]
	if not snap then return false, "нечего восстанавливать" end
	local humanoid = character:FindFirstChildOfClass("Humanoid")

	removeBone(character)
	clearLook(character)
	character:SetAttribute(ATTR_CUSTOM, false)
	character:SetAttribute(ATTR_BUILTIN, false)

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
			local os = part:FindFirstChild("OriginalSize")
			if os and data.originalSize then os.Value = data.originalSize end
			for attName, cf in pairs(data.attachments) do
				local att = part:FindFirstChild(attName)
				if att then
					att.CFrame = cf
					local op = att:FindFirstChild("OriginalPosition")
					if op and data.originals[attName] then op.Value = data.originals[attName] end
				end
			end
		end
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

---------------------------------------------------------------- Emotes
local emoteTracks = setmetatable({}, { __mode = "k" })

-- animId: имя эмоции из CurrentEmotes, id эмоции или id анимации
function Extra.PlayEmote(character, animId)
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid then return nil, "нет Humanoid" end
	if type(animId) == "string" and Extra.CurrentEmotes[animId] then
		local ok, played = pcall(function() return humanoid:PlayEmote(animId) end)
		if ok and played then return true end
		animId = Extra.CurrentEmotes[animId][1]
	end
	local id = tostring(animId or ""):match("%d+")
	if not id then return nil, "неверный id" end

	local animation = Instance.new("Animation")
	animation.AnimationId = "rbxassetid://" .. id
	local objects = safe(function() return game:GetObjects("rbxassetid://" .. id) end)
	if objects and objects[1] and objects[1]:IsA("Animation") then
		animation.AnimationId = objects[1].AnimationId
	end

	local animator = humanoid:FindFirstChildOfClass("Animator")
	if not animator then return nil, "нет Animator" end
	local ok, track = pcall(function() return animator:LoadAnimation(animation) end)
	if not ok then return nil, tostring(track) end
	if emoteTracks[character] then emoteTracks[character]:Stop(0.1) end
	emoteTracks[character] = track
	track.Priority = Enum.AnimationPriority.Action
	track:Play(0.1)
	return track
end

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

---------------------------------------------------------------- 3D viewport
function Extra.CreateViewport(viewportFrame)
	viewportFrame.BackgroundColor3 = C.panel
	viewportFrame.BackgroundTransparency = 0
	viewportFrame.Active = true
	viewportFrame.Ambient = Color3.fromRGB(150, 155, 170)
	viewportFrame.LightColor = C.ice
	viewportFrame.LightDirection = Vector3.new(-1, -2, 1)

	local world = new("WorldModel", {}, viewportFrame)
	local camera = new("Camera", { FieldOfView = 36 }, viewportFrame)
	camera.CFrame = CFrame.lookAt(Vector3.new(0, 0, -10.2), Vector3.zero)
	viewportFrame.CurrentCamera = camera

	local title = label(viewportFrame, "LIVE 3D AVATAR", UDim2.fromScale(0.05, 0.02), UDim2.fromScale(0.9, 0.07), C.cyan)
	local hint = label(viewportFrame, "DRAG TO ROTATE", UDim2.fromScale(0.05, 0.92), UDim2.fromScale(0.9, 0.05), C.ice)

	local controller = {}
	local model, pivotOffset
	local yaw, lastX, dragInput = 0, 0, nil
	local token, korblox, destroyed = 0, false, false
	local connections = {}

	local function rotate()
		if model then model:PivotTo(CFrame.Angles(0, yaw, 0) * pivotOffset) end
	end

	local function show(newModel)
		if model then model:Destroy() end
		model = newModel
		for _, d in ipairs(model:GetDescendants()) do
			if d:IsA("LuaSourceContainer") then d:Destroy() end
		end
		local rootPart = model:FindFirstChild("HumanoidRootPart")
		if rootPart then rootPart.Anchored = true end
		model.Parent = world
		local box = model:GetBoundingBox()
		pivotOffset = CFrame.new(-box.Position) * model:GetPivot()
		rotate()
	end

	function controller.LoadUser(nameOrId)
		if destroyed then return false, "уничтожен" end
		token += 1
		local mine = token
		local userId, err = Extra.ResolveUserId(nameOrId)
		if not userId then return false, err end
		local desc = fetchDescription(userId)
		local built = desc and buildModel(desc)
		if destroyed or mine ~= token then
			if built then built:Destroy() end
			return false, "запрос устарел"
		end
		if not built then return false, "не удалось загрузить аватар" end

		show(built)
		local builtin = detectBuiltinKorblox(model, desc)
		model:SetAttribute(ATTR_BUILTIN, builtin)
		if korblox then
			Extra.SetKorblox(model, true)
		elseif builtin then
			setLegTransparency(model, 0, 1, 1)
		end
		return true
	end

	function controller.SetKorblox(enabled)
		korblox = enabled == true
		if model and not destroyed then Extra.SetKorblox(model, korblox) end
	end

	function controller.Reset()
		yaw, korblox = 0, false
		return controller.LoadUser(Players.LocalPlayer.UserId)
	end

	function controller.Destroy()
		if destroyed then return end
		destroyed = true
		token += 1
		for _, c in ipairs(connections) do c:Disconnect() end
		world:Destroy()
		camera:Destroy()
		title:Destroy()
		hint:Destroy()
	end

	table.insert(connections, viewportFrame.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragInput, lastX = input, input.Position.X
		end
	end))
	table.insert(connections, UserInputService.InputChanged:Connect(function(input)
		if not dragInput then return end
		local mouse = dragInput.UserInputType == Enum.UserInputType.MouseButton1
			and input.UserInputType == Enum.UserInputType.MouseMovement
		if mouse or input == dragInput then
			yaw += (input.Position.X - lastX) * 0.012
			lastX = input.Position.X
			rotate()
		end
	end))
	table.insert(connections, UserInputService.InputEnded:Connect(function(input)
		if dragInput and (input == dragInput or input.UserInputType == dragInput.UserInputType) then
			dragInput = nil
		end
	end))

	return controller
end

return Extra
