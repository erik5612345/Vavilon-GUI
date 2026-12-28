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
