--!strict
-- Draws the card effects (#138) from CardFxTiming (designed by ChatGPT 6.3 Astra, approved by shakoifish-dotcom
-- 2026-12-20). Each effect starts on something the player can see themself use: the gun, the muzzle, the off hand,
-- the wrist, the point that was hit or the floor ahead. In first person those are the held weapon's own parts
-- (Viewmodel.socket) projected to the screen; for other players they are that character's hands and feet, and the
-- sizes are in avatar heights instead of screen heights.
-- Every layer is a pooled ImageLabel in one ScreenGui under the HUD, so the crosshair stays on top. One RenderStepped
-- connection while something plays. A texture with no uploaded id skips its layers; others' effects are culled by
-- VfxBudget and hidden behind walls.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local CardFxModel = require(script.Parent.CardFxModel)
local CardFxTiming = require(script.Parent.CardFxTiming)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local CardFxPass3 = require(script.Parent.CardFxPass3)
local VfxBudget = require(script.Parent.VfxBudget)
local Viewmodel = require(script.Parent.Viewmodel.Viewmodel)

local CardActiveLook = {}

-- Uploaded white textures by name (vault Assets/refs/bonk-deck/bonk-deck-i138-redo-pack/textures/fx_<name>.png).
-- Empty: that texture's layers are skipped.
CardActiveLook.Images = {
	burst = "",
	dust = "",
	bite = "",
	latch = "",
	ring = "",
	hex_plate = "",
	pad_half = "",
	splat = "",
	glint = "",
	crumb = "",
	details = "",
	speed_fan = "",
	speed_line = "",
	wind_streak = "",
	smear = "",
	ribbon = "",
} :: { [string]: string }
-- Pass 3's sheets (CardFxPass3.textures), one per card plus the shared opening.
for name in CardFxPass3.textures do
	CardActiveLook.Images[name] = ""
end
-- The Studio preview fills this instead (pictures built in memory, nothing uploaded).
CardActiveLook.Content = {} :: { [string]: Content }

export type View = "own" | "world" -- you in first person, or another player's character
export type Options = {
	clock: string?, -- which of the effect's clocks: "event" (default), "land", "flight", "contact"
	at: number?, -- the frame the effect is at when this is called (default 0; negative: lead-in frames first)
	minFrame: number?, -- only layers that start at or after this frame
	maxFrame: number?, -- only layers that start at or before this frame
	binding: string?, -- Spam Clicker: "fire" or "contact"
	rate: number?, -- frames a second (default CardFxModel.FPS); a slower flight stretches its frames
	hit: Vector3?, -- the hit point
	muzzle: Vector3?, -- shots: where it left the gun
	velocity: Vector3?, -- shots: studs/s; the hit point rides the shot when `hit` is nil
	tint: Color3?, -- layers tinted "card"
	sockets: { [string]: { number } }?, -- own view: fixed places for sockets, in screen heights from the centre
	alias: { [string]: string }?, -- draw one socket's layers at another
	screen: boolean?, -- false: leave out the layers that fill the screen
	label: string?, -- text for a layer with a label area (the play ribbon)
	key: string?, -- a new play with the same root and key replaces the old one (default: the effect's name)
	scale: number?, -- other players' view: sizes and offsets times this (default 1)
	loop: number?, -- repeat the effect's first `loop` frames until cancelled (a held card's lasting look)
	after: (() -> ())?, -- called once when the effect has played out (not when it is cancelled or replaced)
}

type Group = {
	root: BasePart,
	key: string,
	view: View,
	layers: { any },
	sprites: { [number]: ImageLabel }, -- by layer, only while that layer is on screen
	label: string?,
	drawn: { boolean },
	born: number, -- os.clock() at frame 0
	rate: number,
	last: number,
	origin: Vector3,
	floor: Vector3?,
	hit: Vector3?,
	muzzle: Vector3?,
	velocity: Vector3?,
	tint: Color3,
	sockets: { [string]: { number } },
	alias: { [string]: string },
	loop: number?,
	scale: number,
	after: (() -> ())?,
}

-- Own view, when the weapon isn't on screen (a test camera): screen heights from the centre.
local FALLBACK: { [string]: { number } } = {
	gun_muzzle = { 0.3, 0.2 },
	gun_body = { 0.46, 0.33 },
	wrist = { 0.6, 0.42 },
	off_hand = { 0.24, 0.4 },
	floor_ahead = { 0, 0.31 },
	health_bar = { 0, 0.4 },
	screen_centre = { 0, 0 },
}
local HAND: { [string]: string } =
	{ gun_muzzle = "RightHand", gun_body = "RightHand", wrist = "RightHand", off_hand = "LeftHand" }
local FOOT: { [string]: string } = { left_heel = "LeftFoot", right_heel = "RightFoot" }
local AVATAR_STUDS = 5 -- the "avatar height" other players' layers are sized in
local FEET = Vector3.new(0, -3, 0) -- from the root to the floor
local AIM_STUDS = 60 -- where a shot with no hit yet is drawn to
local POOL_MAX = 96
local WORLD_AT_ONCE = 8 -- the most sprites one effect shows at once on another player (pass3_to_luau.py checks it)
local WHITE = Color3.new(1, 1, 1)

local gui: ScreenGui? = nil
local pool: { ImageLabel } = {}
local busy = 0 -- sprites on screen now, out of POOL_MAX
local live: { Group } = {}
local connection: RBXScriptConnection? = nil
local scratch: CardFxModel.Sprite = {} :: any
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

local function screen(): ScreenGui
	local existing = gui
	if existing and existing.Parent then
		return existing
	end
	local g = Instance.new("ScreenGui")
	g.Name = "CardActiveFx"
	g.ResetOnSpawn = false
	g.IgnoreGuiInset = true
	g.ScreenInsets = Enum.ScreenInsets.None
	g.DisplayOrder = -2 -- under every HUD
	g.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	g.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	gui = g
	return g
end

-- The effects' own ScreenGui: the played card's face sits in it (CardFx), between the layers behind it and in front.
function CardActiveLook.gui(): ScreenGui
	return screen()
end

local function has(tex: string): boolean
	return (CardActiveLook.Content :: any)[tex] ~= nil or CardActiveLook.Images[tex] ~= ""
end

local function acquire(layer: any, tint: Color3, label: string?): ImageLabel
	local img = table.remove(pool)
	if img == nil then
		local made = Instance.new("ImageLabel")
		made.AnchorPoint = Vector2.new(0.5, 0.5)
		made.BackgroundTransparency = 1
		made.Active = false
		made.Parent = screen()
		img = made
	end
	local sprite = img :: ImageLabel
	busy += 1
	sprite.Visible = false
	sprite.Name = layer.id
	local content = CardActiveLook.Content[layer.tex]
	if layer.solid then -- a flat fill (the impact frame's black), no picture
		sprite.ImageContent = Content.none
		sprite.BackgroundColor3 = Color3.fromHex(layer.tint)
	elseif content then
		sprite.ImageContent = content
	else
		sprite.Image = CardActiveLook.Images[layer.tex]
	end
	sprite.ImageColor3 = if layer.tint == "card" then tint else Color3.fromHex(layer.tint)
	sprite.ZIndex = layer.z
	-- The part of the texture this layer shows; a mirrored layer reads it backwards.
	local size = CardFxTiming.textures[layer.tex] or CardFxPass3.textures[layer.tex]
	local rect = layer.rect or (if layer.ticks then { 0, 0, 256, 256 } else { 0, 0, size[1], size[2] })
	local x, y, w, h = rect[1], rect[2], rect[3], rect[4]
	if layer.flipX then
		x, w = x + w, -w
	end
	if layer.flipY then
		y, h = y + h, -h
	end
	sprite.ImageRectOffset = Vector2.new(x, y)
	sprite.ImageRectSize = Vector2.new(w, h)
	if layer.label and label then
		local uv = layer.label
		local text = Instance.new("TextLabel")
		text.BackgroundTransparency = 1
		text.Position = UDim2.fromScale(uv[1], uv[2])
		text.Size = UDim2.fromScale(uv[3] - uv[1], uv[4] - uv[2])
		text.FontFace = UiStyle.Font
		text.Text = label
		text.TextScaled = true
		text.TextColor3 = Color3.fromHex("1A1A2E")
		text.Parent = sprite
	end
	return sprite
end

local function release(img: ImageLabel)
	busy -= 1
	img.Visible = false
	img.BackgroundTransparency = 1
	img:ClearAllChildren()
	if #pool < POOL_MAX then
		table.insert(pool, img)
	else
		img:Destroy()
	end
end

local function recycle(g: Group)
	for _, img in g.sprites do
		release(img)
	end
	table.clear(g.sprites)
end

local function remove(root: BasePart, key: string)
	for n = #live, 1, -1 do
		if live[n].root == root and live[n].key == key then
			recycle(live[n])
			table.remove(live, n)
		end
	end
end

local function project(camera: Camera, p: Vector3): (number?, number)
	local v = camera:WorldToViewportPoint(p)
	if v.Z <= 0.2 then
		return nil, 0
	end
	return v.X, v.Y
end

local function part(g: Group, name: string): Vector3
	local character = g.root.Parent
	local found = character and character:FindFirstChild(name)
	return if found and found:IsA("BasePart") then found.Position else g.root.Position
end

-- Where a socket is on screen (px) for this group; nil when it is behind the camera or has no place in this view.
local function socket(
	camera: Camera,
	g: Group,
	layer: any,
	socketName: string,
	seconds: number,
	unit: number
): (number?, number)
	local name = g.alias[socketName] or socketName
	local viewport = camera.ViewportSize
	local fixed = if g.view == "own" then g.sockets[name] else nil
	if fixed then
		return viewport.X / 2 + fixed[1] * unit, viewport.Y / 2 + fixed[2] * unit
	end
	if name == "hit_point" then
		local p = g.hit
		if p == nil and g.muzzle and g.velocity then
			p = g.muzzle + g.velocity * math.max(seconds, 0)
		end
		if p == nil then
			return nil, 0
		end
		return project(camera, p)
	end
	if g.view == "world" then
		if name == "floor_ahead" or name == "screen_centre" then
			local obs = layer.obs
			if obs == nil and name == "screen_centre" then
				return nil, 0
			end
			local p = g.origin + FEET -- where it happened: a jump pad stays in the air, a landing on its tile
			if obs and FOOT[obs] then
				p = part(g, FOOT[obs])
			elseif obs == "ground_at_trailing_heel" then
				p = g.root.Position + FEET
			end
			return project(camera, p)
		end
		local hand = HAND[name]
		if hand == nil then
			return nil, 0
		end
		if name == "gun_muzzle" and g.muzzle then
			return project(camera, g.muzzle)
		end
		return project(camera, part(g, hand))
	end
	if name == "floor_ahead" and g.floor then
		return project(camera, g.floor)
	end
	local world = Viewmodel.socket(name)
	if world then
		return project(camera, world)
	end
	local fallback = FALLBACK[name]
	if fallback == nil then
		return nil, 0
	end
	return viewport.X / 2 + fallback[1] * unit, viewport.Y / 2 + fallback[2] * unit
end

-- Screen-anchored layers on your own view are drawn this much smaller, so they frame the edges and never the aim.
local OWN_SCREEN = 0.6

local function draw(camera: Camera, g: Group, frame: number)
	local viewport = camera.ViewportSize
	local unit = viewport.Y
	if g.view == "world" then -- avatar heights: px per stud at the character, times its height
		local v = camera:WorldToViewportPoint(g.root.Position)
		local above = camera:WorldToViewportPoint(g.root.Position + camera.CFrame.UpVector)
		unit = (v.Y - above.Y) * AVATAR_STUDS * g.scale
	end
	local seconds = frame / g.rate
	for j, layer in g.layers do
		local at = frame
		-- A one-frame flash or smear that fell between two drawn frames still gets its frame.
		if not g.drawn[j] and frame > layer.f1 and g.last < layer.f0 then
			at = layer.f0
		end
		if layer.once then -- one rendered frame, whatever the frame rate
			at = if CardFxModel.once(layer.f0, frame, g.drawn[j] == true) then layer.f0 else -1
		end
		local s = CardFxModel.sprite(layer, at, scratch)
		if s == nil then -- not on screen this frame: its sprite goes back to the pool
			local old = g.sprites[j]
			if old then
				release(old)
				g.sprites[j] = nil
			end
			continue
		end
		local img: ImageLabel = g.sprites[j] or acquire(layer, g.tint, g.label)
		g.sprites[j] = img
		local x, y, w, h, angle
		if layer.full then
			x, y, w, h, angle = viewport.X / 2, viewport.Y / 2, viewport.X, viewport.Y, 0
		else
			local ax, ay = socket(camera, g, layer, layer.a, seconds, unit)
			if ax == nil then
				img.Visible = false
				continue
			end
			x, y, w, h, angle = ax, ay, s.w * unit, s.h * unit, s.angle
			if g.view == "own" and layer.a == "screen_centre" then
				w, h = w * OWN_SCREEN, h * OWN_SCREEN
			end
			if layer.b then
				local bx, by = socket(camera, g, layer, layer.b, seconds, unit)
				if bx == nil then
					img.Visible = false
					continue
				end
				if layer.from then
					x += layer.from[1] * unit
					y += layer.from[2] * unit
				end
				local lx, ly, turn, length = CardFxModel.line(layer, s.u, x, y, bx, by, unit)
				x, y = lx, ly
				if length then
					w, angle = length, angle + turn
				elseif layer.face then
					angle += turn
				end
			end
			local ox, oy = s.x, s.y
			if g.view == "world" and layer.obsFrom then
				local to = layer.obsTo or layer.obsFrom
				ox = layer.obsFrom[1] + (to[1] - layer.obsFrom[1]) * s.u
				oy = layer.obsFrom[2] + (to[2] - layer.obsFrom[2]) * s.u
			elseif g.view == "world" and layer.a == "screen_centre" then
				ox, oy = 0, 0
			end
			x += ox * unit
			y += oy * unit
		end
		if layer.ticks then
			local cell = CardFxModel.cell(layer.ticks, at - layer.f0)
			img.ImageRectOffset = Vector2.new(
				(cell % 2) * 256 + (if layer.flipX then 256 else 0),
				(cell // 2) * 256 + (if layer.flipY then 256 else 0)
			)
		end
		img.Position = UDim2.fromOffset(x, y)
		img.Size = UDim2.fromOffset(w, h)
		img.Rotation = angle
		img.ImageTransparency = 1 - s.alpha
		if layer.solid then
			img.BackgroundTransparency = 1 - s.alpha
		end
		img.Visible = true
		g.drawn[j] = true
	end
	g.last = frame
end

local function visible(camera: Camera, g: Group): boolean
	local from = camera.CFrame.Position
	local character = g.root.Parent
	rayParams.FilterDescendantsInstances = { Players.LocalPlayer.Character :: Instance }
	local hit = Workspace:Raycast(from, g.root.Position - from, rayParams)
	return hit == nil or (character ~= nil and hit.Instance:IsDescendantOf(character))
end

local function step()
	local camera = Workspace.CurrentCamera
	if camera == nil then
		return
	end
	local now = os.clock()
	local finished: { () -> () }? = nil
	for n = #live, 1, -1 do
		local g = live[n]
		local frame = math.floor((now - g.born) * g.rate) -- held frames, see CardFxModel.FPS
		local done = g.loop == nil
		if g.loop then
			frame %= g.loop
		end
		-- An effect with something to follow it hands over on the frame after its last, so nothing blinks out
		local past = if g.after then 1 else 2
		for _, layer in g.layers do
			done = done and frame >= layer.f1 + past
		end
		if done or g.root.Parent == nil then
			if done and g.after then
				local list = finished or {}
				table.insert(list, g.after)
				finished = list
			end
			recycle(g)
			table.remove(live, n)
		elseif g.view == "own" or visible(camera, g) then
			draw(camera, g, frame)
		else
			for _, img in g.sprites do
				img.Visible = false
			end
		end
	end
	if finished then -- after the sweep: a callback may start or replace plays, which are drawn this same frame
		for _, after in finished do
			after()
		end
		step()
		return
	end
	if #live == 0 and connection then
		connection:Disconnect()
		connection = nil
	end
end

-- Plays `effect` (a CardFxTiming.effects or CardFxPass3.effects name) for `root`'s character as this client sees it. Returns whether
-- anything started.
function CardActiveLook.play(effect: string, view: View, root: BasePart, opts: Options?): boolean
	local o: Options = opts or {}
	local all = CardFxTiming.effects[effect] or CardFxPass3.effects[effect]
	local camera = Workspace.CurrentCamera
	if all == nil or root.Parent == nil or camera == nil then
		return false
	end
	if view == "world" then
		local distance = (camera.CFrame.Position - root.Position).Magnitude
		local touch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
		if not VfxBudget.decide(distance, false, VfxBudget.quality(touch)) then
			return false
		end
	end
	local key = o.key or effect
	remove(root, key)
	local clock = o.clock or "event"
	local layers = {}
	for _, layer in all do
		if
			layer.clock == clock
			and (if view == "own" then layer.own else layer.other)
			and has(layer.tex)
			and (o.minFrame == nil or layer.f0 >= o.minFrame)
			and (o.maxFrame == nil or layer.f0 <= o.maxFrame)
			and (o.binding == nil or layer.binding == o.binding)
			and (layer.group == nil or layer.group == "shot_1") -- the file's second shot is the same clip again
			and (o.screen ~= false or view == "world" or (layer.a ~= "screen_centre" and not layer.flash))
			and (layer.label == nil or o.label ~= nil) -- a text tag with no text is not drawn
		then
			table.insert(layers, layer)
		end
	end
	if #layers == 0 or (view == "world" and busy + WORLD_AT_ONCE > POOL_MAX) then
		return false
	end
	local rate = o.rate or CardFxModel.FPS
	local at = o.at or 0
	local velocity = o.velocity
	local hit = o.hit
	if hit == nil and velocity and o.muzzle and clock ~= "flight" then
		hit = o.muzzle + velocity.Unit * AIM_STUDS -- a shot with no hit yet: drawn toward where it was aimed
	end
	local floor: Vector3? = nil
	if view == "own" then -- lock the "floor ahead" to the spot it starts on, so turning the camera leaves it there
		local viewport = camera.ViewportSize
		local ray = camera:ViewportPointToRay(viewport.X / 2, viewport.Y * (0.5 + FALLBACK.floor_ahead[2]))
		rayParams.FilterDescendantsInstances = { root.Parent :: Instance }
		local found = Workspace:Raycast(ray.Origin, ray.Direction * 40, rayParams)
		floor = if found then found.Position else nil
	end
	local g: Group = {
		root = root,
		key = key,
		view = view,
		layers = layers,
		sprites = {},
		label = o.label,
		drawn = {},
		born = os.clock() - at / rate,
		rate = rate,
		last = at - 1,
		origin = root.Position,
		floor = floor,
		hit = hit,
		muzzle = o.muzzle,
		velocity = velocity,
		tint = o.tint or WHITE,
		sockets = o.sockets or {},
		alias = o.alias or {},
		loop = o.loop,
		scale = o.scale or 1,
		after = o.after,
	}
	table.insert(live, g)
	if connection == nil then
		connection = RunService.RenderStepped:Connect(step)
	end
	return true
end

-- Ends `root`'s plays under `key` now (a sprint that stopped, a shot that missed).
function CardActiveLook.cancel(root: BasePart, key: string)
	remove(root, key)
end

-- Ends every character's plays under `key` (the lasting looks at match end).
function CardActiveLook.cancelAll(key: string)
	for n = #live, 1, -1 do
		if live[n].key == key then
			recycle(live[n])
			table.remove(live, n)
		end
	end
end

function CardActiveLook.stop()
	if connection then
		connection:Disconnect()
		connection = nil
	end
	for _, g in live do
		recycle(g)
	end
	table.clear(live)
	for _, img in pool do
		img:Destroy()
	end
	table.clear(pool)
	busy = 0
	if gui then
		gui:Destroy()
		gui = nil
	end
end

return CardActiveLook
