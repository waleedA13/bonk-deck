--!strict
-- Card icons over every player and the Leader crown (#17), look approved by shakoifish-dotcom on 2026-12-13
-- (icons A, Leader A): a row of compact UiKit cards over the head, only while you spectate (#421), "x2" on repeats,
-- "+n" past MAX_ICONS; the Leader gets a gold crown (Aura Farmer) on an ink tag with their name in the same gold, and
-- win pips under it (#266, look A of 2026-12-25, in place of an arrow at the screen edge).
-- Rules in CardIconsModel (spec). One BillboardGui per player, fixed px size and MaxDistance, redrawn only when
-- that player's build, the Leader or your spectating changes; the per-frame work is fading the round timer and hiding
-- all of it, Roblox's own name and health bar too, while a wall hides the head.
--   CardPicked    -> that player's build (a Curse is skipped: it lands on the Leader, not the picker)
--   CardPlayed    -> the same, for a card played from the hand (#109)
--   Curses        -> after the icons: a slime skull while a thrown Curse is on them, and it crossed out once no more land
--                    on them this round
--   LeaderChanged -> move the crown and the gold name
--   RoundState    -> a new match clears every build; with hands on, the end of the round does
--   RoundWins     -> player attribute: the Leader's win pips
--   Spectating    -> your own attribute: every row comes or goes; the builds are counted all the time

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextService = game:GetService("TextService")
local Workspace = game:GetService("Workspace")

local Cards = require(ReplicatedStorage.Shared.Cards)
local Config = require(ReplicatedStorage.Shared.Config)
local Types = require(ReplicatedStorage.Shared.Types)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local Curses = require(script.Parent.Parent.Parent.Curses)
local Fighters = require(script.Parent.Parent.Parent.Fighters)
local CurseArt = require(script.Parent.Parent.CurseArt)
local UiKit = require(script.Parent.Parent.UiKit)
local HudModel = require(script.Parent.Parent.HudModel)
local CardIconsModel = require(script.Parent.CardIconsModel)
local CardArt = require(script.Parent.CardArt)

local CardIcons = {}

CardIcons.CROWN_PICTURE = "rbxassetid://129089197962555" -- group-owned Image, drawn by tools/art/hud/leader_crown.py

local Colors = UiStyle.Colors
local GOLD = UiStyle.rarity("Legendary").color
local NAME_WIDTH = CardIconsModel.width(CardIconsModel.MAX_ICONS, 0) -- px, the longest name: a full row of icons
local TAG_PADDING = 9 -- px, either side of the name
local TAG_MIN = 60 -- px, so the corners of the crown's foot never stick out
local HEAD_OFFSET = CardIconsModel.HEAD_OFFSET

export type Entry = {
	gui: BillboardGui,
	row: Frame,
	crown: Frame?, -- this and the name are built only while this player leads
	name: TextLabel?,
	marks: number?,
	shows: boolean?, -- there is something in it
	hidden: boolean?, -- their head is, or a wall is in front of it
}
export type Resolver = (userId: number) -> Model?

type State = {
	builds: { [number]: CardIconsModel.Build },
	entries: { [number]: Entry },
	leader: number?,
	watched: number?, -- whose cards the spectator bar shows; kept after spectating ends
	watchedRow: Frame?, -- where it shows them, with hands on: played cards come and go while you watch
	wins: { [number]: number },
	lastRound: number?,
	resolve: Resolver,
	playerGui: Instance,
	pill: GuiObject?, -- the HUD's round timer, faded while icons are behind it
	pillLooks: { [Instance]: { [string]: number } }, -- its parts' own transparencies, to fade from
	pillFade: number, -- 0 shown to 1 gone, eased each frame
	pillSearch: number, -- os.clock() of the last search for a missing timer
	watchers: { [number]: { RBXScriptConnection } }, -- per player, dropped on PlayerRemoving
	connections: { RBXScriptConnection },
}

local state: State? = nil

local function current(): State
	return assert(state, "CardIcons.start() has not run")
end

local function stroke(object: GuiObject, thickness: number)
	local s = Instance.new("UIStroke")
	s.Color = Colors.Ink
	s.Thickness = thickness
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = object
end

local function corner(object: GuiObject, radius: UDim)
	local c = Instance.new("UICorner")
	c.CornerRadius = radius
	c.Parent = object
end

local function badge(parent: Instance, text: string, color: Color3, size: Vector2, position: UDim2, anchor: Vector2)
	local tag = UiKit.label("Badge", parent, 16)
	tag.AnchorPoint = anchor
	tag.Position = position
	tag.Size = UDim2.fromOffset(size.X, size.Y)
	tag.BackgroundTransparency = 0
	tag.BackgroundColor3 = color
	tag.Text = text
	tag.ZIndex = 3
	corner(tag, UDim.new(0, 5))
	stroke(tag, 2)
	return tag
end

-- The gold crown with its win pips. The holder is as big as the billboard; redraw puts the pips under the name.
local function buildCrown(parent: Instance): Frame
	local crown = Instance.new("Frame")
	crown.Name = "Crown"
	crown.BackgroundTransparency = 1
	crown.Size = UDim2.fromScale(1, 1)
	local picture = Instance.new("ImageLabel")
	picture.Name = "Picture"
	picture.BackgroundTransparency = 1
	picture.Image = CardIcons.CROWN_PICTURE
	picture.AnchorPoint = Vector2.new(0.5, 0)
	picture.Position = UDim2.fromScale(0.5, 0)
	picture.Size = UDim2.fromOffset(CardIconsModel.CROWN.X, CardIconsModel.CROWN.Y)
	picture.Parent = crown
	local pips = Instance.new("Frame")
	pips.Name = "Pips"
	pips.BackgroundTransparency = 1
	pips.Size = UDim2.new(1, 0, 0, CardIconsModel.DOT)
	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Horizontal
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.Padding = UDim.new(0, 2)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = pips
	for i = 1, Config.Match.WinsNeeded do
		local pip = Instance.new("Frame") -- an ink disc with the win in it
		pip.Name = `Pip{i}`
		pip.LayoutOrder = i
		pip.Size = UDim2.fromOffset(CardIconsModel.DOT, CardIconsModel.DOT)
		pip.BackgroundColor3 = Colors.Ink
		corner(pip, UDim.new(0.5, 0))
		local win = Instance.new("Frame")
		win.Name = "Win"
		win.AnchorPoint = Vector2.new(0.5, 0.5)
		win.Position = UDim2.fromScale(0.5, 0.5)
		win.Size = UDim2.fromOffset(CardIconsModel.DOT - 5, CardIconsModel.DOT - 5)
		win.ZIndex = 2
		corner(win, UDim.new(0.5, 0))
		stroke(win, 1)
		win.Parent = pip
		pip.Parent = pips
	end
	pips.Parent = crown
	crown.Parent = parent
	return crown
end

-- Puts the pips at `y`: gold for a win, a white ring for one still to get. No `wins` (a bot: the server only publishes
-- players' RoundWins) shows no pips, not zero wins.
local function setPips(crown: Frame, wins: number?, y: number)
	local pips = crown:FindFirstChild("Pips") :: Frame
	pips.Visible = wins ~= nil
	pips.Position = UDim2.fromOffset(0, y)
	local lit = CardIconsModel.winPips(wins or 0, Config.Match.WinsNeeded)
	for i = 1, Config.Match.WinsNeeded do
		local win = (pips:FindFirstChild(`Pip{i}`) :: Frame):FindFirstChild("Win") :: Frame
		win.BackgroundColor3 = if i <= lit then GOLD else Colors.Ink
		local ring = win:FindFirstChildOfClass("UIStroke") :: UIStroke
		ring.Color = if i <= lit then GOLD else Colors.Text
	end
end

-- The name Roblox's own tag over `humanoid` shows, in gold on an ink tag that fits round it.
local function goldName(parent: Instance, humanoid: Humanoid): TextLabel
	local label = UiKit.number("Name", parent, 16)
	label.AnchorPoint = Vector2.new(0.5, 0)
	label.BackgroundColor3 = Colors.Ink
	label.BackgroundTransparency = 0
	label.TextColor3 = GOLD
	label.TextWrapped = false
	label.ZIndex = 2 -- over the crown's foot
	corner(label, UDim.new(0.5, 0))
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft, padding.PaddingRight = UDim.new(0, TAG_PADDING), UDim.new(0, TAG_PADDING)
	padding.Parent = label
	local body = humanoid.Parent
	label.Text = if humanoid.DisplayName == "" and body then body.Name else humanoid.DisplayName
	if label.TextBounds.X > NAME_WIDTH then
		label.TextSize = UiStyle.MinText
	end
	local width = math.min(math.ceil(label.TextBounds.X) + 1, NAME_WIDTH) + 2 * TAG_PADDING
	label.Size = UDim2.fromOffset(math.max(width, TAG_MIN), CardIconsModel.TAG)
	label.TextTruncate = Enum.TextTruncate.AtEnd -- after TextBounds, which is the cut text's once this is on
	return label
end

-- Drops a name measured too early, so the next draw measures it again.
function CardIcons.forgetName(entry: Entry)
	if entry.name then
		entry.name:Destroy()
		entry.name = nil
	end
end

-- While a fighter `leads`, their name is gold and Roblox's white tag, which can't be coloured, is hidden; the tag is
-- back after. Their health bar stays. No `humanoid`: their body isn't here now, so ask again when it is.
function CardIcons.markName(entry: Entry, humanoid: Humanoid?, leads: boolean)
	if not leads then
		CardIcons.forgetName(entry)
	elseif humanoid and entry.name == nil then
		entry.name = goldName(entry.gui, humanoid)
	end
	if humanoid and leads then
		humanoid.NameDisplayDistance = 0 -- only Subject reads it
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Subject
	elseif humanoid then
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Viewer
	end
end

-- Fits the billboard round its icons (`rowWidth` px, 0 for none) and, while they lead, the marker over them.
function CardIcons.markLeader(entry: Entry, humanoid: Humanoid?, leads: boolean, wins: number?, rowWidth: number)
	local gui = entry.gui
	gui.Enabled = leads or rowWidth > 0 -- before the name is measured
	CardIcons.markName(entry, humanoid, leads)
	if leads then
		local crown = entry.crown or buildCrown(gui)
		entry.crown = crown
		local at = CardIconsModel.marker(rowWidth > 0, wins ~= nil)
		setPips(crown, wins, at.dots)
		local width = math.max(rowWidth, CardIconsModel.CROWN.X)
		if entry.name then
			entry.name.Position = UDim2.new(0.5, 0, 0, at.name)
			width = math.max(width, entry.name.Size.X.Offset)
		end
		gui.Size = UDim2.fromOffset(width + 8, at.height)
		gui.SizeOffset = Vector2.new(0, at.lift)
		return
	end
	if entry.crown then
		entry.crown:Destroy()
		entry.crown = nil
	end
	gui.Size = UDim2.fromOffset(rowWidth + 8, CardIconsModel.HEIGHT)
	gui.SizeOffset = Vector2.zero
end

local function entryFor(s: State, userId: number): Entry?
	-- Your own cards are in the HUD fan, and in first person (#60) a row over your head would sit above the camera.
	if userId == Players.LocalPlayer.UserId then
		return nil
	end
	local existing = s.entries[userId]
	local model = s.resolve(userId)
	local head = model and model:FindFirstChild("Head")
	if head == nil or not head:IsA("BasePart") then
		return existing
	end
	if existing and existing.gui.Adornee == head then
		return existing
	end
	if existing then
		existing.gui:Destroy()
	end
	local gui = Instance.new("BillboardGui")
	gui.Name = CardIconsModel.guiName(userId)
	gui.Adornee = head
	gui.StudsOffsetWorldSpace = HEAD_OFFSET
	gui.LightInfluence = 0
	gui.MaxDistance = CardIconsModel.MAX_DISTANCE
	gui.ResetOnSpawn = false
	local row = Instance.new("Frame")
	row.Name = "Row"
	row.BackgroundTransparency = 1
	row.AnchorPoint = Vector2.new(0.5, 1)
	row.Position = UDim2.fromScale(0.5, 1)
	row.Size = UDim2.new(1, 0, 0, CardIconsModel.ICON.Y)
	row.Parent = gui
	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Horizontal
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.VerticalAlignment = Enum.VerticalAlignment.Bottom
	list.Padding = UDim.new(0, CardIconsModel.GAP)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = row
	gui.Parent = s.playerGui -- not in a Folder: a respawn clears PlayerGui's Folders, ResetOnSpawn or not
	local entry: Entry = { gui = gui, row = row, crown = nil, name = nil }
	s.entries[userId] = entry
	return entry
end

-- Clears `row` and draws the cards of `build` in it, and first what `drawMarks` adds; returns its width in px.
local function drawRow(row: Frame, build: CardIconsModel.Build?, drawMarks: (() -> number)?): number
	for _, child in row:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	local marks = if drawMarks then drawMarks() else 0
	local icons, overflow = CardIconsModel.icons(build or CardIconsModel.newBuild(), marks)
	for i, icon in icons do
		local holder = Instance.new("Frame")
		holder.Name = `Icon{i}`
		holder.LayoutOrder = i
		holder.BackgroundTransparency = 1
		holder.Size = UDim2.fromOffset(CardIconsModel.ICON.X, CardIconsModel.ICON.Y)
		local info = HudModel.cardInfo(icon.cardId, Cards.get(icon.cardId), icon.count)
		local card = UiKit.card("Card", holder, info, { compact = true })
		card.Size = UDim2.fromScale(1, 1)
		local art = card:FindFirstChild("ArtWindow")
		if art and art:IsA("GuiObject") then
			CardArt.apply(art, icon.cardId)
		end
		local count = CardIconsModel.countText(icon.count)
		if count then
			badge(holder, count, Colors.Panel, Vector2.new(22, 16), UDim2.new(1, 4, 0, -4), Vector2.new(1, 0))
		end
		holder.Parent = row
	end
	if overflow > 0 then
		local chip =
			badge(row, `+{overflow}`, Colors.Panel, Vector2.new(CardIconsModel.ICON.X, 22), UDim2.new(), Vector2.zero)
		chip.LayoutOrder = #icons + 1
	end
	return CardIconsModel.width(#icons, overflow, marks)
end

-- The Curse's marks in `row`, after the icons. Returns how many: none for someone who is out.
function CardIcons.drawMarks(row: Frame, userId: number, humanoid: Humanoid?): number
	if humanoid and humanoid.Health <= 0 then
		return 0
	end
	local marks = 0
	local function add(part: string)
		marks += 1
		local mark = CurseArt.label(part, row, part)
		mark.LayoutOrder = CardIconsModel.MAX_ICONS + 1 + marks
		mark.Size = UDim2.fromOffset(CardIconsModel.MARK, CardIconsModel.MARK)
	end
	if Curses.running(userId, Workspace:GetServerTimeNow()) then
		add("cursed")
	end
	if Curses.immune(userId) then
		add("immune")
	end
	return marks
end

-- Nothing over a hidden head: not the billboard, and not Roblox's own name and health bar.
local function showOver(entry: Entry, humanoid: Humanoid?)
	entry.gui.Enabled = entry.shows == true and not entry.hidden
	CardIcons.markName(entry, humanoid, entry.crown ~= nil)
	if humanoid and entry.hidden then
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	end
end

-- Each frame, seen from `from`: a wall in front of a fighter's head hides everything over it. Roblox does that for its
-- own tag, but not behind an unseen part (Transparency over 0.99), and most of the Backyard's cover is such a box under
-- its art. The billboards are so many px high at any distance, so from far away they stood out over the wall.
-- So does a head that is hidden itself: a body that turned into popcorn (#451), or whoever you look out of.
function CardIcons.hideBehindWalls(entries: { [number]: Entry }, from: Vector3)
	local sight = Fighters.sight()
	for _, entry in entries do
		local head = entry.gui.Adornee
		local body = head and head.Parent
		if head and head:IsA("BasePart") and body then
			local hidden = head.LocalTransparencyModifier >= 1
				or Workspace:Raycast(from, head.Position - from, sight) ~= nil
			if hidden ~= entry.hidden then
				entry.hidden = hidden
				showOver(entry, body:FindFirstChildOfClass("Humanoid"))
			end
		end
	end
end

-- Everything over one fighter's head: their marks, their cards while you spectate (#421), the crown while they lead.
function CardIcons.drawOver(
	entry: Entry,
	userId: number,
	humanoid: Humanoid?,
	build: CardIconsModel.Build?,
	spectating: boolean,
	leads: boolean,
	wins: number?
)
	local width = drawRow(entry.row, CardIconsModel.overHead(build, spectating), function()
		entry.marks = CardIcons.drawMarks(entry.row, userId, humanoid)
		return entry.marks :: number
	end)
	CardIcons.markLeader(entry, humanoid, leads, wins, width)
	entry.shows = entry.gui.Enabled
	showOver(entry, humanoid)
end

local function redraw(s: State, userId: number)
	if s.watchedRow and s.watched == userId then
		drawRow(s.watchedRow, s.builds[userId])
	end
	local entry = entryFor(s, userId)
	if entry == nil then
		return
	end
	local model = s.resolve(userId)
	local humanoid = if model then model:FindFirstChildOfClass("Humanoid") else nil
	local spectating = Players.LocalPlayer:GetAttribute("Spectating") == true
	CardIcons.drawOver(entry, userId, humanoid, s.builds[userId], spectating, s.leader == userId, s.wins[userId])
end

-- The thrown Curse on one player changed: their marks do as its card hits, and as it runs out, which nobody sends.
local function onAimedCurse(on: Curses.On)
	local s = current()
	local function draw()
		if state == s then
			redraw(s, on.target)
		end
	end
	if on.by then
		Curses.whenHit(on.target, draw)
	else
		draw()
	end
	if on.cardId and on.endsAt then
		task.delay(on.endsAt - Workspace:GetServerTimeNow() + 0.05, draw)
	end
end

-- The same row in another frame (the spectator bar, #19); nil clears it. The frame brings its own layout.
function CardIcons.drawInto(row: Frame, userId: number?)
	local s = current()
	s.watched = userId
	s.watchedRow = if Config.Hands.Enabled then row else nil
	drawRow(row, s.builds[userId or 0])
end

function CardIcons.onCardPicked(payload: Types.CardPickedPayload)
	local s = current()
	if typeof(payload) ~= "table" or typeof(payload.playerId) ~= "number" or typeof(payload.cardId) ~= "string" then
		return
	end
	local card = Cards.get(payload.cardId)
	local build = s.builds[payload.playerId] or CardIconsModel.newBuild()
	s.builds[payload.playerId] = build
	if CardIconsModel.add(build, payload.cardId, card and card.type) then
		redraw(s, payload.playerId)
	end
end

function CardIcons.onLeaderChanged(payload: Types.LeaderChangedPayload)
	local s = current()
	local before = s.leader
	s.leader = CardIconsModel.leader(payload)
	if before then
		redraw(s, before)
	end
	if s.leader then
		redraw(s, s.leader)
	end
end

function CardIcons.onRoundState(payload: Types.RoundStatePayload)
	local s = current()
	if typeof(payload) ~= "table" or typeof(payload.round) ~= "number" then
		return
	end
	if CardIconsModel.clears(Config.Hands.Enabled, payload.phase, s.lastRound, payload.round) then
		-- every billboard that shows something. Wins stay: the server resets RoundWins itself
		local ids = {}
		for id in s.entries do
			table.insert(ids, id)
		end
		table.clear(s.builds)
		if s.watchedRow then -- on its own: whoever you watched may have no entry any more
			drawRow(s.watchedRow, s.builds[s.watched or 0])
		end
		for _, id in ids do
			if id < 0 and s.resolve(id) == nil then -- a bot that left with the last match
				s.entries[id].gui:Destroy()
				s.entries[id] = nil
			else
				redraw(s, id)
			end
		end
	end
	s.lastRound = payload.round
end

-- A player's wins this match, for the crown's pips: from the server's RoundWins attribute, or from the preview.
function CardIcons.setWins(userId: number, wins: number)
	local s = current()
	s.wins[userId] = wins
	redraw(s, userId)
end

-- For the preview: find dummies instead of players' characters.
function CardIcons.setResolver(resolve: Resolver)
	current().resolve = resolve
end

local FADE_SPEED = 8 -- per second, so the timer eases out in about a tenth of a second
local LOOKS = table.freeze({
	Frame = { "BackgroundTransparency" },
	TextLabel = { "BackgroundTransparency", "TextTransparency" },
	ImageLabel = { "BackgroundTransparency", "ImageTransparency" },
	UIStroke = { "Transparency" },
})

-- The HUD's round timer (Hud.luau names it RoundPill), found once and again only if the HUD is rebuilt.
local function findPill(s: State): GuiObject?
	if s.pill and s.pill.Parent then
		return s.pill
	end
	if os.clock() - s.pillSearch < 0.5 then
		return nil
	end
	s.pillSearch = os.clock()
	local hud = Players.LocalPlayer:FindFirstChild("PlayerGui")
	local pill = hud and hud:FindFirstChild("RoundPill", true)
	if pill == nil or not pill:IsA("GuiObject") then
		return nil
	end
	s.pill = pill
	table.clear(s.pillLooks)
	for _, part in { pill :: Instance, table.unpack(pill:GetDescendants()) } do
		local props = LOOKS[part.ClassName]
		if props then
			local looks = {}
			for _, prop in props do
				looks[prop] = (part :: any)[prop]
			end
			s.pillLooks[part] = looks
		end
	end
	return pill
end

-- The parts of `holder` you see, and where. A frame without a background only holds others, so they count instead.
function CardIcons.shown(holder: Instance): { CardIconsModel.Rect }
	local rects: { CardIconsModel.Rect } = {}
	for _, child in holder:GetChildren() do
		if not child:IsA("GuiObject") or not child.Visible then
			continue
		end
		if child:IsA("Frame") and child.BackgroundTransparency >= 1 then
			for _, rect in CardIcons.shown(child) do
				table.insert(rects, rect)
			end
		else
			table.insert(rects, { position = child.AbsolutePosition, size = child.AbsoluteSize })
		end
	end
	return rects
end

-- Fade the round timer while anything over a head is behind it (it always draws over billboards). The outer boxes are
-- only the cheap first test: both have empty corners, beside the crown and beside the faces (#421).
local function updatePill(s: State, camera: Camera, dt: number)
	local pill = findPill(s)
	if pill == nil then
		return
	end
	local rect = { position = pill.AbsolutePosition, size = pill.AbsoluteSize } -- already includes its gui's safe inset
	local target = 0
	for _, entry in s.entries do
		local head = entry.gui.Adornee
		if entry.gui.Enabled and head and head:IsA("BasePart") and head.Parent then
			local point, onScreen = camera:WorldToScreenPoint(head.Position + HEAD_OFFSET) -- screen space, under the top bar like the GUI
			local distance = (camera.CFrame.Position - head.Position).Magnitude
			if onScreen and distance <= CardIconsModel.MAX_DISTANCE then
				local size = entry.gui.AbsoluteSize
				local topLeft = Vector2.new(point.X, point.Y) - size * (Vector2.new(0.5, 0.5) + entry.gui.SizeOffset)
				if
					CardIconsModel.overlaps(rect, topLeft, size)
					and CardIconsModel.behind(CardIcons.shown(pill), CardIcons.shown(entry.gui), topLeft)
				then
					target = math.max(target, CardIconsModel.fade(entry.marks or 0))
				end
			end
		end
	end
	if s.pillFade == target then
		return
	end
	local step = dt * FADE_SPEED
	s.pillFade += math.clamp(target - s.pillFade, -step, step)
	for part, looks in s.pillLooks do
		for prop, original in looks do
			(part :: any)[prop] = CardIconsModel.faded(original, s.pillFade)
		end
	end
end

function CardIcons.start()
	if state then
		return
	end
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local s: State = {
		builds = {},
		entries = {},
		leader = nil,
		watched = nil,
		watchedRow = nil,
		wins = {},
		lastRound = nil,
		resolve = Fighters.find,
		playerGui = playerGui,
		pill = nil,
		pillLooks = {},
		pillFade = 0,
		pillSearch = -math.huge,
		watchers = {},
		connections = {},
	}
	state = s
	table.insert(
		s.connections,
		RunService.RenderStepped:Connect(function(dt)
			local camera = Workspace.CurrentCamera
			if camera then
				CardIcons.hideBehindWalls(s.entries, camera.CFrame.Position)
				updatePill(s, camera, dt)
			end
		end)
	)
	-- A respawned character gets its billboard back, and so does a Head that streams back in. The Humanoid has the name.
	local function drawsWith(child: Instance): boolean
		return child.Name == "Head" or child:IsA("Humanoid")
	end
	local function watchCharacter(player: Player, character: Model)
		local userId = player.UserId
		local watchers = s.watchers[userId]
		if watchers[3] then
			watchers[3]:Disconnect() -- the last character's; slots 1 and 2 are the player's own
		end
		watchers[3] = character.ChildAdded:Connect(function(child)
			if drawsWith(child) and state == s then
				redraw(s, userId)
			end
		end)
		task.defer(redraw, s, userId)
	end
	local function watch(player: Player)
		if player == Players.LocalPlayer then
			return
		end
		local function readWins()
			local wins = player:GetAttribute("RoundWins")
			CardIcons.setWins(player.UserId, if type(wins) == "number" then wins else 0)
		end
		s.watchers[player.UserId] = {
			player.CharacterAdded:Connect(function(character)
				watchCharacter(player, character)
			end),
			player:GetAttributeChangedSignal("RoundWins"):Connect(readWins),
			-- #135: MENU mid-match: the server hands their cards to a bot or ends them, so their build goes too. On PLAY as
			-- well: they start with none, and whoever was still loading at MENU got their old cards after it.
			player:GetAttributeChangedSignal("InMatch"):Connect(function()
				if s.builds[player.UserId] then
					s.builds[player.UserId] = nil
					redraw(s, player.UserId)
				end
			end),
		}
		readWins()
		if player.Character then
			watchCharacter(player, player.Character)
		end
	end
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	table.insert(s.connections, Players.PlayerAdded:Connect(watch))
	table.insert(
		s.connections,
		Players.LocalPlayer:GetAttributeChangedSignal("Spectating"):Connect(function()
			for id in s.entries do
				redraw(s, id)
			end
		end)
	)
	-- Each new bot body gets its row back, and so does one whose Head or Humanoid comes after it.
	Fighters.watchBots(s.connections, function(id, body)
		body.ChildAdded:Connect(function(child) -- goes with the body
			if drawsWith(child) and state == s then
				redraw(s, id)
			end
		end)
		task.defer(redraw, s, id)
	end)
	table.insert(
		s.connections,
		Players.PlayerRemoving:Connect(function(player: Player)
			local entry = s.entries[player.UserId]
			if entry then
				entry.gui:Destroy()
			end
			s.entries[player.UserId] = nil
			s.builds[player.UserId] = nil
			s.wins[player.UserId] = nil
			local watchers = s.watchers[player.UserId]
			if watchers then
				for _, connection in watchers do
					connection:Disconnect()
				end
			end
			s.watchers[player.UserId] = nil
		end)
	)
	-- Not in a task.spawn: these connect before start() returns, so before any other listener (see init.client).
	local Remotes = require(ReplicatedStorage.Shared.Remotes)
	table.insert(s.connections, Remotes.CardPicked.OnClientEvent:Connect(CardIcons.onCardPicked))
	table.insert(s.connections, Remotes.CardPlayed.OnClientEvent:Connect(CardIcons.onCardPicked)) -- the same payload
	table.insert(s.connections, Remotes.LeaderChanged.OnClientEvent:Connect(CardIcons.onLeaderChanged))
	if Config.Hands.Enabled then -- a mark goes with a knockout
		table.insert(
			s.connections,
			Remotes.Knockout.OnClientEvent:Connect(function(payload: Types.KnockoutPayload)
				task.delay(0.2, redraw, s, payload.victim) -- their health can get here just after
			end)
		)
	end
	Curses.listen(onAimedCurse)
	-- Someone who joins while there is a Leader gets the name before the game's font: it measures too narrow in the
	-- stand-in one and is cut ("Play..."). GetTextBoundsAsync returns once the font is in (PreloadAsync on a label
	-- returned at once in Studio).
	task.spawn(function()
		local params = Instance.new("GetTextBoundsParams")
		params.Text, params.Font, params.Size, params.Width = "A", UiStyle.Font, UiStyle.MinText, 100
		pcall(TextService.GetTextBoundsAsync, TextService, params)
		local entry = if state == s and s.leader then s.entries[s.leader] else nil
		if entry and s.leader then
			CardIcons.forgetName(entry)
			redraw(s, s.leader)
		end
	end)
end

-- Apart from start(): a late joiner's first RoundState goes to its first listener, which has to be the HUD.
function CardIcons.followRounds()
	local Remotes = require(ReplicatedStorage.Shared.Remotes)
	table.insert(current().connections, Remotes.RoundState.OnClientEvent:Connect(CardIcons.onRoundState))
	-- Whoever joins as a match ends still gets its cards: the round on Workspace clears them in the lobby. Deferred, so
	-- it comes after those queued events.
	-- shortcut: hands on, a client that loads through a whole draft keeps the last round's cards until the next one;
	-- CardPlayed would need its round number
	task.defer(function()
		CardIcons.onRoundState({
			phase = Workspace:GetAttribute("RoundPhase"),
			round = Workspace:GetAttribute("Round"),
		} :: any)
	end)
end

return CardIcons
