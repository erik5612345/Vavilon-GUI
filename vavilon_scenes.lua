--[[
    VAVILON-GUI // vavilon_scenes.lua
    10 пиксель-арт баннеров. Только визуал: модуль не читает и не меняет игру.

    local Scenes = require(path.to.vavilon_scenes)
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
    table.insert(ctx.steps, function(dt, t, S)
        local speed = math.clamp(num(S.walkSpeed, 16), 0, 250)
        local jp = S.jumpPower
        local jumping = jp == true or (type(jp) == "number" and jp > 50)
        x += dir * (6 + speed * 0.75) * dt
        if x > GW - 20 then x, dir = GW - 20, -1 elseif x < 2 then x, dir = 2, 1 end
        run += dt
        local y = 46 + math.sin(t * 3) * 3
        if jumping then
            local k = (run % 2) / 0.8
            if k < 1 then y -= math.sin(k * math.pi) * 32 end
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
        readout.Text = string.format("WS %d%s", speed, jumping and " // JUMP" or "")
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
local HITBOX_MAX = 50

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
        local uniform = pick(hb, 10, "Size")
        local sx = pick(hb, uniform, "Width", "SizeX", "X")
        local sy = pick(hb, uniform, "Height", "SizeY", "Y")
        local sz = pick(hb, uniform, "Depth", "SizeZ", "Z")
        local tr = unit(hb.Transparency, 0.7)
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
local ORBIT_MAX_RADIUS, ORBIT_MAX_HEIGHT = 30, 20
local ORBIT_RAD_PER_SPEED = 0.25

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
        angle = (angle + dt * math.clamp(speed, -50, 50) * ORBIT_RAD_PER_SPEED) % (math.pi * 2)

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

-- === БЛОК ТЕСТОВОГО ПРОСМОТРА СЦЕН (УДАЛИТЬ ПЕРЕД ВСТРОЙКОЙ В vavilon_ui.lua) ===
local CoreGui = game:GetService("CoreGui")
local old = CoreGui:FindFirstChild("VavilonScenesPreview")
if old then old:Destroy() end

local gui = Instance.new("ScreenGui")
gui.Name = "VavilonScenesPreview"
gui.ResetOnSpawn = false
gui.Parent = CoreGui

local win = Instance.new("Frame", gui)
win.Size = UDim2.new(0, 540, 0, 357)
win.Position = UDim2.new(0.5, -270, 0.5, -178)
win.BackgroundColor3 = Color3.fromHex("#050507")
win.BorderColor3 = Color3.fromHex("#1F212B")
win.BorderSizePixel = 2
win.Active = true
win.Draggable = true

local title = Instance.new("TextLabel", win)
title.Size = UDim2.new(1, -40, 0, 26)
title.Position = UDim2.new(0, 8, 0, 2)
title.BackgroundTransparency = 1
title.TextXAlignment = Enum.TextXAlignment.Left
title.Font = Enum.Font.Code
title.TextSize = 13
title.TextColor3 = Color3.fromHex("#9EB0CC")
title.Text = "VAVILON SCENES PREVIEW (DRAG ME)"

local closeBtn = Instance.new("TextButton", win)
closeBtn.Size = UDim2.new(0, 24, 0, 22)
closeBtn.Position = UDim2.new(1, -28, 0, 4)
closeBtn.BackgroundColor3 = Color3.fromHex("#0E1016")
closeBtn.BorderColor3 = Color3.fromHex("#1F212B")
closeBtn.Font = Enum.Font.Code
closeBtn.TextSize = 13
closeBtn.TextColor3 = Color3.fromHex("#9EB0CC")
closeBtn.Text = "X"
closeBtn.MouseButton1Click:Connect(function() gui:Destroy() end)

-- Контейнер баннера строго 2:1 (384x192, как просил Claude)
local banner = Instance.new("Frame", win)
banner.Size = UDim2.new(0, 384, 0, 192)
banner.Position = UDim2.new(0.5, -192, 0, 32)
local WIDE = { BuildHitbox = true, BuildOrbit = true }
banner.BackgroundColor3 = Color3.fromHex("#0B0C10")
banner.BorderColor3 = Color3.fromHex("#1F212B")
banner.ClipsDescendants = true

local state = {
	enabled = true,
	fov = 180,
	hitChance = 100,
	targetPart = "Head",
	smoothness = 0.25,
	predictionX = 0.13,
	predictionY = 0.12,
	spreadX = 45,
	spreadY = 60,
	forgiveness = 0.7,
	refreshTime = 0.15,
	walkSpeed = 65,
	jumpPower = 80,
	weapon = "Revolver",
	skinName = "ICE REAPER",
	skinColor = Color3.fromHex("#9EB0CC"),
	box = true, health = true, name = true, distance = true, tracer = true,
	hp = 85, targetName = "Target_R15", dist = 42, espColor = Color3.fromHex("#9EB0CC"),
	Hitbox = { Width = 10, Height = 12, Depth = 8, Transparency = 0.5, Color = Color3.fromHex("#5CE1E6") },
	Strafe = { Radius = 12, Height = 6, Speed = 8 },
}

local currentCtrl = nil
local list = {
	{"SilentAim", "BuildSilentAim"},
	{"Camlock", "BuildCamlock"},
	{"Spread", "BuildBulletSpread"},
	{"Resolver", "BuildResolver"},
	{"Piano", "BuildVisuals"},
	{"ESP", "BuildESP"},
	{"Misc", "BuildMisc"},
	{"Skins", "BuildSkinChanger"},
	{"Hitbox", "BuildHitbox"},
	{"Orbit", "BuildOrbit"},
}

local function loadScene(methodName)
	if currentCtrl and currentCtrl.Destroy then
		pcall(currentCtrl.Destroy)
	end
	for _, ch in ipairs(banner:GetChildren()) do
		ch:Destroy()
	end
	local fn = Scenes[methodName]
	banner.Size = UDim2.new(0, WIDE[methodName] and 520 or 384, 0, 192)
	banner.Position = UDim2.new(0.5, WIDE[methodName] and -260 or -192, 0, 32)
	if fn then
		currentCtrl = fn(banner, state, {
			onSelectPart = function(part)
				state.targetPart = part
				title.Text = "SELECTED PART: " .. tostring(part)
				if currentCtrl and currentCtrl.Update then currentCtrl.Update(state) end
			end
		})
	end
end

for i, item in ipairs(list) do
	local col = (i - 1) % 4
	local row = math.floor((i - 1) / 4)
	local btn = Instance.new("TextButton", win)
	btn.Size = UDim2.new(0, 92, 0, 26)
	btn.Position = UDim2.new(0, 78 + col * 97, 0, 234 + row * 31)
	btn.BackgroundColor3 = Color3.fromHex("#0E1016")
	btn.BorderColor3 = Color3.fromHex("#1F212B")
	btn.Font = Enum.Font.Code
	btn.TextSize = 12
	btn.TextColor3 = Color3.fromHex("#9EB0CC")
	btn.Text = item[1]
	btn.MouseButton1Click:Connect(function()
		loadScene(item[2])
	end)
end

loadScene("BuildSilentAim")

return Scenes
