--!strict
-- Card icons over every player and the Leader crown (#17), look approved by shakoifish-dotcom on 2026-12-13
-- (icons A, Leader A): a row of compact UiKit cards over the head, "x2" on repeats, "+n" past MAX_ICONS; the Leader
-- gets a gold crown (Aura Farmer) with win pips above the row, and an arrow at the screen edge while off screen.
-- Rules in CardIconsModel (spec). One BillboardGui per player, fixed px size and MaxDistance, redrawn only when
-- that player's build or the Leader changes; the per-frame work is the one edge arrow.
--   CardPicked    -> that player's build (a Curse is skipped: it lands on the Leader, not the picker)
--   CardPlayed    -> the same, for a card played from the hand (#109)
--   LeaderChanged -> move the crown
--   RoundState    -> a new match clears every build; with hands on, the end of the round does
--   RoundWins     -> player attribute: the Leader's win pips

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Cards = require(ReplicatedStorage.Shared.Cards)
local Config = require(ReplicatedStorage.Shared.Config)
local Types = require(ReplicatedStorage.Shared.Types)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local Fighters = require(script.Parent.Parent.Parent.Fighters)
local UiKit = require(script.Parent.Parent.UiKit)
local CalloutRules = require(script.Parent.Parent.Callouts.CalloutRules)
local HudModel = require(script.Parent.Parent.HudModel)
local CardIconsModel = require(script.Parent.CardIconsModel)
local KillFeedModel = require(script.Parent.Parent.KillFeed.KillFeedModel)
local BuffRow = require(script.Parent.Parent.Parent.vfx.BuffRow)
local CardArt = require(script.Parent.CardArt)

local CardIcons = {}

local Colors = UiStyle.Colors
local GOLD = UiStyle.rarity("Legendary").color
local CROWN = Vector2.new(44, 30) -- px
local PIP = 9 -- px
local HEAD_OFFSET = Vector3.new(0, 2.6, 0)

type Entry = { gui: BillboardGui, row: Frame, crown: Frame? } -- crown built only while this player leads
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
	arrow: Frame,
	arrowGui: ScreenGui,
	pill: GuiObject?, -- the HUD's round timer, faded while icons are behind it
	pillLooks: { [Instance]: { [string]: number } }, -- its parts' own transparencies, to fade from
	pillFade: number, -- 0 shown to 1 faded, eased each frame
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

-- The gold crown with win pips under it, drawn from frames until #10's art exists.
local function buildCrown(parent: Instance): Frame
	local crown = Instance.new("Frame")
	crown.Name = "Crown"
	crown.BackgroundTransparency = 1
	crown.Size = UDim2.fromOffset(CROWN.X, CROWN.Y + PIP + 4)
	crown.AnchorPoint = Vector2.new(0.5, 0)
	crown.Position = UDim2.fromScale(0.5, 0)
	crown.Visible = false
	local band = Instance.new("Frame")
	band.Name = "Band"
	band.BackgroundColor3 = GOLD
	band.Position = UDim2.fromOffset(0, CROWN.Y * 0.45)
	band.Size = UDim2.fromOffset(CROWN.X, CROWN.Y * 0.55)
	band.ZIndex = 2
	corner(band, UDim.new(0, 4))
	stroke(band, 3)
	band.Parent = crown
	for i, x in { 0.12, 0.5, 0.88 } do
		local spike = Instance.new("Frame")
		spike.Name = `Spike{i}`
		spike.BackgroundColor3 = GOLD
		spike.AnchorPoint = Vector2.new(0.5, 0.5)
		spike.Position = UDim2.new(x, 0, 0, CROWN.Y * 0.42)
		spike.Size = UDim2.fromOffset(CROWN.Y * 0.42, CROWN.Y * 0.42)
		spike.Rotation = 45
		spike.ZIndex = 1
		stroke(spike, 3)
		spike.Parent = crown
	end
	local pips = Instance.new("Frame")
	pips.Name = "Pips"
	pips.BackgroundTransparency = 1
	pips.AnchorPoint = Vector2.new(0.5, 1)
	pips.Position = UDim2.fromScale(0.5, 1)
	pips.Size = UDim2.fromOffset(CROWN.X + 20, PIP)
	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Horizontal
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.Padding = UDim.new(0, 3)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = pips
	for i = 1, Config.Match.WinsNeeded do
		local pip = Instance.new("Frame")
		pip.Name = `Pip{i}`
		pip.LayoutOrder = i
		pip.Size = UDim2.fromOffset(PIP, PIP)
		pip.BackgroundColor3 = Colors.Panel
		corner(pip, UDim.new(0.5, 0))
		stroke(pip, 1.5)
		pip.Parent = pips
	end
	pips.Parent = crown
	crown.Parent = parent
	return crown
end

-- No `wins` (a bot: the server only publishes players' RoundWins) shows no pips, not zero wins.
local function setPips(crown: Frame, wins: number?)
	local pips = crown:FindFirstChild("Pips")
	if pips == nil or not pips:IsA("Frame") then
		return
	end
	pips.Visible = wins ~= nil
	local lit = CardIconsModel.winPips(wins or 0, Config.Match.WinsNeeded)
	for i = 1, Config.Match.WinsNeeded do
		local pip = pips:FindFirstChild(`Pip{i}`)
		if pip and pip:IsA("Frame") then
			pip.BackgroundColor3 = if i <= lit then GOLD else Colors.Panel
		end
	end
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
	gui.Name = `Icons{userId}`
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
	local entry: Entry = { gui = gui, row = row, crown = nil }
	s.entries[userId] = entry
	return entry
end

-- Clears `row` and draws a player's cards in it; returns the icons drawn and the cards behind the "+n" chip.
local function drawRow(s: State, userId: number, row: Frame): (number, number)
	for _, child in row:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	local build = s.builds[userId] or CardIconsModel.newBuild()
	local icons, overflow = CardIconsModel.icons(build)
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
	return #icons, overflow
end

local function redraw(s: State, userId: number)
	if s.watchedRow and s.watched == userId then
		drawRow(s, userId, s.watchedRow)
	end
	local entry = entryFor(s, userId)
	if entry == nil then
		return
	end
	local icons, overflow = drawRow(s, userId, entry.row)
	local width = math.max(CardIconsModel.width(icons, overflow), CROWN.X + 20)
	local isLeader = s.leader == userId
	if isLeader then
		local crown = entry.crown or buildCrown(entry.gui)
		entry.crown = crown
		setPips(crown, s.wins[userId])
		crown.Visible = true
		local mark = s.arrow:FindFirstChild("Crown")
		if mark and mark:IsA("Frame") then
			setPips(mark, s.wins[userId]) -- the edge arrow shows the same crown
		end
	elseif entry.crown then
		entry.crown:Destroy()
		entry.crown = nil
	end
	local crownHeight = if isLeader then CROWN.Y + PIP + 8 else 0
	entry.gui.Size = UDim2.fromOffset(width + 8, CardIconsModel.ICON.Y + crownHeight + 6)
	entry.gui.Enabled = icons > 0 or isLeader
end

-- The same row in another frame (the spectator bar, #19); nil clears it. The frame brings its own layout.
function CardIcons.drawInto(row: Frame, userId: number?)
	local s = current()
	s.watched = userId
	s.watchedRow = if Config.Hands.Enabled then row else nil
	drawRow(s, userId or 0, row)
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
			drawRow(s, s.watched or 0, s.watchedRow)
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

local function buildArrow(parent: Instance): (ScreenGui, Frame)
	local gui = Instance.new("ScreenGui")
	gui.Name = "LeaderArrow"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.DisplayOrder = 5
	local arrow = Instance.new("Frame")
	arrow.Name = "Arrow"
	arrow.BackgroundTransparency = 1
	arrow.AnchorPoint = Vector2.new(0.5, 0.5)
	arrow.Size = UDim2.fromOffset(46, 46)
	arrow.Visible = false
	local disc = Instance.new("Frame")
	disc.Name = "Disc"
	disc.BackgroundColor3 = GOLD
	disc.Size = UDim2.fromScale(1, 1)
	corner(disc, UDim.new(0.5, 0))
	stroke(disc, 3)
	disc.Parent = arrow
	local tip = Instance.new("Frame")
	tip.Name = "Tip"
	tip.BackgroundColor3 = GOLD
	tip.AnchorPoint = Vector2.new(0.5, 0.5)
	tip.Position = UDim2.fromScale(1, 0.5)
	tip.Size = UDim2.fromOffset(18, 18)
	tip.Rotation = 45
	tip.ZIndex = 0
	stroke(tip, 3)
	tip.Parent = arrow
	local mark = buildCrown(arrow)
	mark.Visible = true
	mark.Position = UDim2.fromScale(0.5, 0.5)
	mark.AnchorPoint = Vector2.new(0.5, 0.5)
	local scale = Instance.new("UIScale")
	scale.Scale = 0.6
	scale.Parent = mark
	arrow.Parent = gui
	gui.Parent = parent
	return gui, arrow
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

-- Fade the round timer while any player's icon row is behind it (it always draws over billboards).
local function updatePill(s: State, camera: Camera, dt: number)
	local pill = findPill(s)
	if pill == nil then
		return
	end
	local rect = { position = pill.AbsolutePosition, size = pill.AbsoluteSize } -- already includes its gui's safe inset
	local hidden = false
	for _, entry in s.entries do
		local head = entry.gui.Adornee
		if entry.gui.Enabled and head and head:IsA("BasePart") and head.Parent then
			local point, onScreen = camera:WorldToScreenPoint(head.Position + HEAD_OFFSET) -- screen space, under the top bar like the GUI
			local distance = (camera.CFrame.Position - head.Position).Magnitude
			if onScreen and distance <= CardIconsModel.MAX_DISTANCE then
				local size = entry.gui.AbsoluteSize
				local topLeft = Vector2.new(point.X, point.Y) - size / 2
				if CardIconsModel.overlaps(rect, topLeft, size) then
					hidden = true
					break
				end
			end
		end
	end
	local target = if hidden then 1 else 0
	if s.pillFade == target then
		return
	end
	local step = dt * FADE_SPEED
	s.pillFade = if hidden then math.min(1, s.pillFade + step) else math.max(0, s.pillFade - step)
	for part, looks in s.pillLooks do
		for prop, original in looks do
			(part :: any)[prop] = CardIconsModel.faded(original, s.pillFade)
		end
	end
end

-- What the Leader arrow must not sit under, in the arrow's layer: the HP bar, the owned cards, the round timer, the
-- kill feed, the pop-up words under it on a phone and the buff icons by the bar. `origin`: that layer's place.
function CardIcons.hudBoxes(playerGui: Instance, origin: Vector2): { CardIconsModel.Rect }
	local boxes = {}
	local function add(piece: Instance?)
		if piece and piece:IsA("GuiObject") and piece.Visible then
			table.insert(boxes, { position = piece.AbsolutePosition - origin, size = piece.AbsoluteSize })
		end
	end
	local hud = playerGui:FindFirstChild("Hud")
	local root = hud and hud:FindFirstChild("Root")
	if root then -- Hud.luau's names
		add(root:FindFirstChild("Vitals"))
		add(root:FindFirstChild("RoundPill"))
		local cards = root:FindFirstChild("OwnedCards")
		if cards and cards:FindFirstChildWhichIsA("GuiObject") then -- no cards yet: nothing there
			add(cards)
		end
	end
	local feed = playerGui:FindFirstChild("KillFeed")
	local lines = feed and feed:FindFirstChild("Lines")
	if lines and lines:IsA("GuiObject") then
		local shown = 0
		for _, line in lines:GetChildren() do
			shown += if line:IsA("GuiObject") then 1 else 0
		end
		if shown > 0 then -- its frame has room for more lines: all of it would push the arrow under the SWAP button
			table.insert(boxes, {
				position = lines.AbsolutePosition - origin,
				size = Vector2.new(
					lines.AbsoluteSize.X,
					shown * (KillFeedModel.LINE_HEIGHT + KillFeedModel.LINE_GAP) - KillFeedModel.LINE_GAP
				),
			})
		end
	end
	local words = playerGui:FindFirstChild("BonkCallouts")
	if words and words:IsA("ScreenGui") and words.DisplayOrder == CalloutRules.PHONE_LAYER then
		add(words:FindFirstChild("Sticker"))
	end
	for _, name in BuffRow.ORDER do
		local chip = playerGui:FindFirstChild(name)
		add(chip and chip:FindFirstChild("Holder"))
	end
	return boxes
end

local function updateArrow(dt: number)
	local s = state
	if s == nil then
		return
	end
	local view = Workspace.CurrentCamera
	if view then
		updatePill(s, view, dt)
	end
	local me = Players.LocalPlayer
	local watched = if me:GetAttribute("Spectating") == true then s.watched else nil
	local target = CardIconsModel.arrowTo(s.leader, me.UserId, watched)
	local entry = if target then s.entries[target] else nil
	local head = entry and entry.gui.Adornee
	local camera = Workspace.CurrentCamera
	if head == nil or not head:IsA("BasePart") or head.Parent == nil or camera == nil then
		s.arrow.Visible = false
		return
	end
	local layer = s.arrowGui
	local edge, angle, onScreen =
		CardIconsModel.leaderArrow(camera, head.Position + HEAD_OFFSET, layer.AbsolutePosition, layer.AbsoluteSize)
	s.arrow.Visible = not onScreen
	if not onScreen then
		local last = Vector2.new(s.arrow.Position.X.Offset, s.arrow.Position.Y.Offset)
		local at = CardIconsModel.clearOf(
			edge,
			layer.AbsoluteSize,
			CardIcons.hudBoxes(s.playerGui, layer.AbsolutePosition),
			last
		)
		s.arrow.Position = UDim2.fromOffset(at.X, at.Y)
		local tip = s.arrow:FindFirstChild("Tip")
		if tip and tip:IsA("Frame") then
			local r = math.rad(angle)
			tip.Position = UDim2.fromScale(0.5 + math.cos(r) * 0.55, 0.5 + math.sin(r) * 0.55)
		end
	end
end

function CardIcons.start()
	if state then
		return
	end
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local arrowGui, arrow = buildArrow(playerGui)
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
		arrow = arrow,
		arrowGui = arrowGui,
		pill = nil,
		pillLooks = {},
		pillFade = 0,
		pillSearch = -math.huge,
		watchers = {},
		connections = {},
	}
	state = s
	table.insert(s.connections, RunService.RenderStepped:Connect(updateArrow))
	-- A respawned character gets its billboard back, and so does a Head that streams back in.
	local function watchCharacter(player: Player, character: Model)
		local userId = player.UserId
		local watchers = s.watchers[userId]
		if watchers[3] then
			watchers[3]:Disconnect() -- the last character's; slots 1 and 2 are the player's own
		end
		watchers[3] = character.ChildAdded:Connect(function(child)
			if child.Name == "Head" and state == s then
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
	-- Each new bot body gets its row back, and so does one whose Head comes after it.
	Fighters.watchBots(s.connections, function(id, body)
		body.ChildAdded:Connect(function(child) -- goes with the body
			if child.Name == "Head" and state == s then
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
