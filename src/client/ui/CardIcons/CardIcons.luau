--!strict
-- Card icons over every player and the Leader crown (#17), look approved by shakoifish-dotcom on 2026-12-13
-- (icons A, Leader A): a row of compact UiKit cards over the head, "x2" on repeats, "+n" past MAX_ICONS; the Leader
-- gets a gold crown (Aura Farmer) with win pips above the row, and an arrow at the screen edge while off screen.
-- Rules in CardIconsModel (spec). One BillboardGui per player, fixed px size and MaxDistance, redrawn only when
-- that player's build or the Leader changes; the per-frame work is the one edge arrow.
--   CardPicked    -> that player's build (a Curse is skipped: it lands on the Leader, not the picker)
--   LeaderChanged -> move the crown
--   RoundState    -> a new match clears every build
-- Not fed by any event yet: the Leader's win count for the pips (no field in the stubs, see the PR).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Cards = require(ReplicatedStorage.Shared.Cards)
local Config = require(ReplicatedStorage.Shared.Config)
local Types = require(ReplicatedStorage.Shared.Types)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local UiKit = require(script.Parent.Parent.UiKit)
local HudModel = require(script.Parent.Parent.HudModel)
local StormMath = require(script.Parent.Parent.Parent.vfx.StormMath)
local CardIconsModel = require(script.Parent.CardIconsModel)

local CardIcons = {}

local Colors = UiStyle.Colors
local GOLD = UiStyle.rarity("Legendary").color
local CROWN = Vector2.new(44, 30) -- px
local PIP = 9 -- px
local ARROW_MARGIN = 40 -- px from the safe area's edge
local HEAD_OFFSET = Vector3.new(0, 2.6, 0)

type Entry = { gui: BillboardGui, row: Frame, crown: Frame }
export type Resolver = (userId: number) -> Model?

type State = {
	builds: { [number]: CardIconsModel.Build },
	entries: { [number]: Entry },
	leader: number?,
	wins: { [number]: number },
	lastRound: number?,
	resolve: Resolver,
	folder: Folder,
	arrow: Frame,
	arrowGui: ScreenGui,
	connections: { RBXScriptConnection },
}

local state: State? = nil

local function current(): State
	return assert(state, "CardIcons.start() has not run")
end

local function defaultResolve(userId: number): Model?
	local player = Players:GetPlayerByUserId(userId)
	return if player then player.Character else nil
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

local function setPips(crown: Frame, wins: number)
	local lit = CardIconsModel.winPips(wins, Config.Match.WinsNeeded)
	local pips = crown:FindFirstChild("Pips")
	if pips == nil then
		return
	end
	for i = 1, Config.Match.WinsNeeded do
		local pip = pips:FindFirstChild(`Pip{i}`)
		if pip and pip:IsA("Frame") then
			pip.BackgroundColor3 = if i <= lit then GOLD else Colors.Panel
		end
	end
end

local function entryFor(s: State, userId: number): Entry?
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
	local crown = buildCrown(gui)
	gui.Parent = s.folder
	local entry: Entry = { gui = gui, row = row, crown = crown }
	s.entries[userId] = entry
	return entry
end

local function redraw(s: State, userId: number)
	local entry = entryFor(s, userId)
	if entry == nil then
		return
	end
	for _, child in entry.row:GetChildren() do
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
		local count = CardIconsModel.countText(icon.count)
		if count then
			badge(holder, count, Colors.Panel, Vector2.new(22, 16), UDim2.new(1, 4, 0, -4), Vector2.new(1, 0))
		end
		holder.Parent = entry.row
	end
	if overflow > 0 then
		local chip = badge(
			entry.row,
			`+{overflow}`,
			Colors.Panel,
			Vector2.new(CardIconsModel.ICON.X, 22),
			UDim2.new(),
			Vector2.zero
		)
		chip.LayoutOrder = #icons + 1
	end
	local width = math.max(CardIconsModel.width(#icons, overflow), CROWN.X + 20)
	local isLeader = s.leader == userId
	entry.crown.Visible = isLeader
	setPips(entry.crown, s.wins[userId] or 0)
	local crownHeight = if isLeader then CROWN.Y + PIP + 8 else 0
	entry.gui.Size = UDim2.fromOffset(width + 8, CardIconsModel.ICON.Y + crownHeight + 6)
	entry.gui.Enabled = #icons > 0 or isLeader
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
	if HudModel.clearsHand(s.lastRound, payload.round) then
		local ids = {}
		for id in s.builds do
			table.insert(ids, id)
		end
		table.clear(s.builds)
		table.clear(s.wins)
		for _, id in ids do
			redraw(s, id)
		end
	end
	s.lastRound = payload.round
end

-- A player's wins this match, for the crown's pips. Shortcut: only the preview calls this; no remote carries
-- wins yet (ask #13/#16 for a field), so live matches show empty pips.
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

local function updateArrow()
	local s = state
	if s == nil then
		return
	end
	local entry = if s.leader and s.leader ~= Players.LocalPlayer.UserId then s.entries[s.leader] else nil
	local head = entry and entry.gui.Adornee
	local camera = Workspace.CurrentCamera
	if head == nil or not head:IsA("BasePart") or camera == nil then
		s.arrow.Visible = false
		return
	end
	local point = camera:WorldToViewportPoint(head.Position + HEAD_OFFSET)
	local inset = s.arrowGui.AbsolutePosition
	local edge, angle, inside =
		StormMath.edgeArrow(point - Vector3.new(inset.X, inset.Y, 0), s.arrowGui.AbsoluteSize, ARROW_MARGIN)
	s.arrow.Visible = not inside
	if not inside then
		s.arrow.Position = UDim2.fromOffset(edge.X, edge.Y)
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
	local folder = Instance.new("Folder")
	folder.Name = "CardIcons"
	folder.Parent = playerGui
	local arrowGui, arrow = buildArrow(playerGui)
	local s: State = {
		builds = {},
		entries = {},
		leader = nil,
		wins = {},
		lastRound = nil,
		resolve = defaultResolve,
		folder = folder,
		arrow = arrow,
		arrowGui = arrowGui,
		connections = {},
	}
	state = s
	table.insert(s.connections, RunService.RenderStepped:Connect(updateArrow))
	-- A respawned character gets its billboard back.
	local function watch(player: Player)
		table.insert(
			s.connections,
			player.CharacterAdded:Connect(function()
				task.defer(redraw, s, player.UserId)
			end)
		)
	end
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	table.insert(s.connections, Players.PlayerAdded:Connect(watch))
	table.insert(
		s.connections,
		Players.PlayerRemoving:Connect(function(player: Player)
			local entry = s.entries[player.UserId]
			if entry then
				entry.gui:Destroy()
			end
			s.entries[player.UserId] = nil
			s.builds[player.UserId] = nil
		end)
	)
	task.spawn(function()
		local Remotes = require(ReplicatedStorage.Shared.Remotes)
		if state ~= s then
			return
		end
		table.insert(s.connections, Remotes.CardPicked.OnClientEvent:Connect(CardIcons.onCardPicked))
		table.insert(s.connections, Remotes.LeaderChanged.OnClientEvent:Connect(CardIcons.onLeaderChanged))
		table.insert(s.connections, Remotes.RoundState.OnClientEvent:Connect(CardIcons.onRoundState))
	end)
end

return CardIcons
