--[[
    VAVILON-GUI // vavilon_tabs.lua
    Готические каменные плашки верхних вкладок. Только оформление и переключение.

    local Tabs = require(path.to.vavilon_tabs)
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
