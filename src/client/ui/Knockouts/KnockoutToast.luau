--!strict
-- Toasted (#451), from the shop: on the "bonked by" card of whoever its owner knocks out, a toaster stands in the
-- owner's place. It chews, throws out a slice of toast, and has bitten a corner off it. The one who was knocked out
-- looks out of the slice: they see themselves. A phone's low strip has room for the slice alone.
-- One sheet of pictures, cut and measured by tools/art/shop/toasted_card.py. Numbers are studs of that model, from the
-- floor under the toaster's middle, x to the right, y up. Spec: tests/unit/client/ui/Knockouts/KnockoutToast.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local UiKit = require(script.Parent.Parent.UiKit)

local KnockoutToast = {}

KnockoutToast.ITEM = "Toasted" -- ShopItems' id
KnockoutToast.SHEET = "rbxassetid://70899158384402" -- tools/art/shop/export/toasted/ToastedCard.png

local PX = 110 -- of the sheet, per stud
local SLICE = 2.1 -- the slice's width and height
local SLOT = 1.757 -- the slice stands up to here in the toaster when it is all the way out
local WINDOW = Vector2.new(0, 0.44) * SLICE -- its middle, from the middle of the slice's lower edge
local FACE = 0.72 * SLICE -- the picture in it: a little bigger than the window, the crust hides the rest
local SKY = Color3.fromRGB(104, 201, 250)
local LEVER_TRAVEL = 0.78
local ROOM = 60 -- px: in a box lower than this the face would be a speck on the toaster, so only the slice shows

type Cell = { at: Vector2, size: Vector2, middle: Vector2 }

local function cell(left: number, top: number, wide: number, tall: number, x: number, y: number): Cell
	return { at = Vector2.new(left, top), size = Vector2.new(wide, tall), middle = Vector2.new(x, y) }
end

local CELLS: { [string]: Cell } = table.freeze({
	Slice = cell(0, 0, 255, 253, 0.014, 1.036), -- its window is open. From the middle of its own lower edge
	Back = cell(255, 0, 368, 238, -0.036, 0.882),
	Front = cell(623, 0, 365, 236, -0.050, 0.873), -- what is before the slice
	Goggles = cell(0, 253, 225, 91, -0.101, 1.296),
	Bite = cell(225, 253, 91, 84, 0.255, 0.660),
	Laugh = cell(316, 253, 121, 65, -0.100, 0.608),
	Puff = cell(437, 253, 82, 64, 0, 0),
	Lever = cell(519, 253, 70, 50, 1.745, 1.482), -- up
	Crumb = cell(589, 253, 36, 37, 0, 0),
})

-- What the box shows: the middle and the size of the view.
local VIEWS: { [string]: { middle: Vector2, tall: number } } = table.freeze({
	Toaster = { middle = Vector2.new(0.3, 1.95), tall = 4.3 },
	Toast = { middle = Vector2.new(0.02, 1.04), tall = 2.14 },
})
local YOU = Vector2.new(1.2, 2.15) -- the tag, beside the slice

export type Pose = {
	lever: number, -- 0 up, 1 down
	squash: number, -- the toaster's height
	out: number, -- how much of the slice is over the slot
	tilt: number, -- degrees, clockwise
	goggles: number, -- heights
	laugh: number,
}

-- Seconds after the slam began, and the pose then. The card hits and settles while the toaster chews.
local KEYS: { { number } } = table.freeze({
	{ 0, 1, 0.82, 0, 0, 0.8, 0.35 },
	{ 0.09, 1, 0.95, 0, 0, 0.92, 1 },
	{ 0.18, 1, 0.82, 0, 0, 0.8, 0.35 },
	{ 0.23, 0, 1.12, 0.45, 0, 1, 0.9 },
	{ 0.28, 0, 1.03, 1.12, 8, 1.08, 1.2 },
	{ 0.35, 0, 1, 1.5, 20, 1.08, 1.2 },
	{ 0.39, 0, 1, 1.5, 21, 1.08, 1.2 },
	{ 0.51, 0, 0.94, 0.86, 2, 1, 1.1 },
	{ 0.62, 0, 1, 0.97, 8, 1, 1 },
})
KnockoutToast.POP = 0.2 -- when the lever springs up: the sound starts here
local TAG_AT = 0.51 -- the slice lands
local DIZZY = 0.95 -- s the face keeps staggering after it came out

-- Thrown out with the slice, then they fall: from x, speed, and turn.
local CRUMBS = table.freeze({ { -0.4, -3.6, 6.2, 20 }, { 0.5, 4.2, 7.4, 50 }, { 0.3, 3, 4.6, 80 } })
local CRUMB_SECONDS = 0.52
-- Smoke from the slice, one after the other: x, and when.
local PUFFS = table.freeze({ { -0.45, 0.37 }, { 0.35, 0.53 } })
local PUFF_SECONDS = 0.75
local STILL_AT = 1.3 -- the last smoke is gone: from here on nothing moves

function KnockoutToast.pose(t: number): Pose
	local key = KEYS[#KEYS]
	for i = 2, #KEYS do
		local from, to = KEYS[i - 1], KEYS[i]
		if t < to[1] then
			local p = math.clamp((t - from[1]) / (to[1] - from[1]), 0, 1)
			p = p * p * (3 - 2 * p)
			key = table.create(#to, 0)
			for n, value in to do
				key[n] = from[n] + (value - from[n]) * p
			end
			break
		end
	end
	return { lever = key[2], squash = key[3], out = key[4], tilt = key[5], goggles = key[6], laugh = key[7] }
end

local function picture(name: string, parent: Instance, from: string?): ImageLabel
	local source = CELLS[from or name]
	local label = Instance.new("ImageLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.Image = KnockoutToast.SHEET
	label.ImageRectOffset = source.at
	label.ImageRectSize = source.size
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Parent = parent
	return label
end

-- Draws it at rest in `frame`, which is as big as the picture. `face` puts the one in the toast into a frame of the
-- size it is told, in px. `named`: with a tag that says who that is, where the card has room for it.
function KnockoutToast.draw(
	parent: Instance,
	position: Vector2,
	size: Vector2,
	named: boolean,
	face: (parent: Instance, size: number) -> ()
): Frame
	local kind = if size.Y < ROOM then "Toast" else "Toaster"
	local unit = size.Y / VIEWS[kind].tall -- px per stud
	local frame = Instance.new("Frame")
	frame.Name = kind
	frame.BackgroundTransparency = 1
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromOffset(position.X + size.X / 2, position.Y + size.Y / 2)
	frame.Size = UDim2.fromOffset(size.X, size.Y)
	if kind == "Toaster" then
		picture("Lever", frame)
		picture("Back", frame)
	end
	local slice = Instance.new("Frame")
	slice.Name = "Slice"
	slice.BackgroundTransparency = 1
	slice.AnchorPoint = Vector2.new(0.5, 0.5)
	slice.Parent = frame
	local cellSize = CELLS.Slice.size / PX
	local window = WINDOW - CELLS.Slice.middle
	local sky = Instance.new("Frame")
	sky.Name = "Sky"
	sky.BackgroundColor3 = SKY
	sky.BorderSizePixel = 0
	sky.AnchorPoint = Vector2.new(0.5, 0.5)
	sky.Position = UDim2.fromScale(0.5 + window.X / cellSize.X, 0.5 - window.Y / cellSize.Y)
	sky.Size = UDim2.fromScale(FACE / cellSize.X, FACE / cellSize.Y)
	sky.Parent = slice
	face(sky, FACE * unit)
	local bread = picture("Bread", slice, "Slice")
	bread.Position = UDim2.fromScale(0.5, 0.5)
	bread.Size = UDim2.fromScale(1, 1)
	if kind == "Toaster" then
		for _, name in { "Front", "Goggles", "Laugh", "Bite" } do
			picture(name, frame)
		end
		for i in CRUMBS do
			picture(`Crumb{i}`, frame, "Crumb")
		end
		for i in PUFFS do
			picture(`Puff{i}`, frame, "Puff")
		end
		if named then
			local text = math.max(math.round(0.39 * unit), UiStyle.MinText)
			local tag, holder = UiKit.sticker("You", frame, UiStyle.Colors.Text, UDim.new(0.3, 0))
			holder.AnchorPoint = Vector2.new(0.5, 0.5)
			holder.Size = UDim2.fromOffset(text * 2.5, text * 1.4)
			holder.Rotation = -8
			Instance.new("UIScale").Parent = holder
			local word = UiKit.number("YouWord", tag, text)
			word.Size = UDim2.fromScale(1, 1)
			word.Text = "YOU"
			word.TextColor3 = UiStyle.Colors.Ink
			local stroke = word:FindFirstChildOfClass("UIStroke")
			if stroke then
				stroke.Enabled = false -- ink on ink only makes the letters fat
			end
		end
	end
	frame.Parent = parent
	KnockoutToast.animate(frame)(math.huge)
	return frame
end

-- Sets a drawn one in motion: the result places every piece as it is `t` seconds after the slam.
function KnockoutToast.animate(frame: Frame): (t: number) -> ()
	local alone = frame.Name == "Toast"
	local look = VIEWS[frame.Name]
	local view = Vector2.new(look.tall * frame.Size.X.Offset / frame.Size.Y.Offset, look.tall)
	-- Found once: the card moves these every frame.
	local pieces: { [string]: GuiObject } = {}
	local sizes: { [string]: Vector2 } = {}
	for _, piece in frame:GetChildren() do
		local source = CELLS[string.match(piece.Name, "%a+") :: string] -- Crumb2 is cut from Crumb
		if source then
			pieces[piece.Name] = piece :: GuiObject
			sizes[piece.Name] = source.size / PX
		end
	end
	local function place(name: string, at: Vector2, tall: number?, scale: number?, turn: number?)
		local object = pieces[name]
		local size = sizes[name] * (scale or 1)
		object.Position = UDim2.fromScale(0.5 + (at.X - look.middle.X) / view.X, 0.5 - (at.Y - look.middle.Y) / view.Y)
		object.Size = UDim2.fromScale(size.X / view.X, size.Y * (tall or 1) / view.Y)
		object.Rotation = turn or 0
	end
	local slice = pieces.Slice
	local person = (slice:FindFirstChild("Sky") :: Instance):FindFirstChildWhichIsA("GuiObject")
	local tag = frame:FindFirstChild("You") :: Frame?
	local tagScale = if tag then tag:FindFirstChildOfClass("UIScale") else nil
	if tag then
		local at = (YOU - look.middle) / view
		tag.Position = UDim2.fromScale(0.5 + at.X, 0.5 - at.Y)
	end

	local still = false
	return function(t: number)
		if still and t >= STILL_AT then
			return
		end
		still = t >= STILL_AT
		local pose = KnockoutToast.pose(t)
		local since = t - KnockoutToast.POP
		local lean = math.rad(pose.tilt)
		-- Alone it only hops where it stands: there is no toaster to come out of, and words right beside it.
		local foot = if alone
			then (math.max(pose.out, 0.4) - 0.97) * 0.35 * SLICE
			else SLOT * pose.squash - (1 - pose.out) * SLICE
		local up = CELLS.Slice.middle.Y
		place("Slice", Vector2.new(up * math.sin(lean), foot + up * math.cos(lean)), nil, nil, pose.tilt)
		if person then
			local calm = math.max(1 - math.max(since, 0) / DIZZY, 0)
			person.Rotation = if since > 0 and calm > 0 then 13 * calm * math.sin(since * 13) else 0
		end
		if alone then
			return
		end
		slice.Visible = foot > 0.15 -- lower, it would hang out between the toaster's feet
		for _, name in { "Back", "Front" } do
			place(name, CELLS[name].middle * Vector2.new(1, pose.squash), pose.squash)
		end
		local lever = CELLS.Lever.middle
		place("Lever", Vector2.new(lever.X, (lever.Y - LEVER_TRAVEL * pose.lever) * pose.squash), pose.squash)
		local heights: { [string]: number } = { Goggles = pose.goggles, Laugh = pose.laugh, Bite = 1 }
		for name, tall in heights do
			place(name, CELLS[name].middle * Vector2.new(1, pose.squash), tall * pose.squash)
		end
		pieces.Bite.Visible = since > 0
		for i, crumb in CRUMBS do
			local q = math.clamp(since, 0, CRUMB_SECONDS)
			local scale = 1.25 * (1 - (q / CRUMB_SECONDS) ^ 4)
			local at = Vector2.new(crumb[1] + crumb[2] * q, 2 + crumb[3] * q - 11 * q * q)
			place(`Crumb{i}`, at, nil, scale, crumb[4] + 500 * q)
			pieces[`Crumb{i}`].Visible = q > 0 and q < CRUMB_SECONDS
		end
		for i, puff in PUFFS do
			local p = math.clamp((t - puff[2]) / PUFF_SECONDS, 0, 1)
			local scale = 1.5 * math.sin(math.pi * p) ^ 0.6
			place(`Puff{i}`, Vector2.new(puff[1], 4 + p), nil, scale, 20 * p)
			pieces[`Puff{i}`].Visible = p > 0 and p < 1
		end
		if tag and tagScale then
			local p = math.clamp((t - TAG_AT) / 0.15, 0, 1)
			tag.Visible = p > 0
			tagScale.Scale = 1 + 0.35 * (1 - p) ^ 2
		end
	end
end

return table.freeze(KnockoutToast)
