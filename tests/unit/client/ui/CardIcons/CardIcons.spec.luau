--!strict
-- The Leader's name in gold over their icons (#266), in place of Roblox's own white tag, and the tag back when the lead
-- goes. Where it sits over a moving player is a Studio check.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local Workspace = game:GetService("Workspace")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local describe, it, expect = JestGlobals.describe, JestGlobals.it, JestGlobals.expect
local beforeEach, afterEach = JestGlobals.beforeEach, JestGlobals.afterEach

local Config = require(ReplicatedStorage.Shared.Config)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local Client = StarterPlayer.StarterPlayerScripts.Client
local Curses = require(Client.Curses)
local ui = Client.ui
local CurseArt = require(ui.CurseArt)
local CardIcons = require(ui.CardIcons.CardIcons)
local CardIconsModel = require(ui.CardIcons.CardIconsModel)

local Kinds = Enum.HumanoidDisplayDistanceType

local guis: { Instance } = {}

-- A fighter's body and their billboard. `gold`: the names in it; `tag`: whether Roblox's white one shows.
local function fighter(name: string, displayName: string)
	local model = Instance.new("Model")
	model.Name = name
	local humanoid = Instance.new("Humanoid")
	humanoid.DisplayName = displayName
	humanoid.Parent = model
	local gui = Instance.new("BillboardGui")
	gui.Parent = Workspace -- text has no measured width outside the world
	table.insert(guis, gui)
	return {
		humanoid = humanoid,
		entry = { gui = gui, row = Instance.new("Frame"), crown = nil, name = nil } :: any,
		gold = function(): { string }
			local texts = {}
			for _, child in gui:GetChildren() do
				table.insert(texts, (child :: TextLabel).Text)
			end
			return texts
		end,
		tag = function(): boolean
			return humanoid.DisplayDistanceType == Kinds.Viewer or humanoid.NameDisplayDistance > 0
		end,
	}
end

describe("CardIcons.markName", function()
	afterEach(function()
		for _, gui in guis do
			gui:Destroy()
		end
		table.clear(guis)
	end)

	it("gives the Leader their name in the crown's gold and hides the white one", function()
		local bot = fighter("Bot3", "Sir Clucks")
		CardIcons.markName(bot.entry, bot.humanoid, true)
		CardIcons.markName(bot.entry, bot.humanoid, true) -- drawn again: a card, a win
		expect(bot.gold()).toEqual({ "Sir Clucks" })
		expect(bot.tag()).toBe(false)
		local label = bot.entry.name :: TextLabel
		expect(label.TextColor3).toBe(UiStyle.rarity("Legendary").color)
		expect(label.TextSize).toBeGreaterThanOrEqual(UiStyle.MinText)
	end)

	it("gives the white name back when someone else takes the lead", function()
		local bot = fighter("Bot3", "Sir Clucks")
		CardIcons.markName(bot.entry, bot.humanoid, true)
		CardIcons.markName(bot.entry, bot.humanoid, false)
		expect(bot.gold()).toEqual({})
		expect(bot.tag()).toBe(true)
	end)

	it("gives it back too when their body was away as the lead went", function()
		local bot = fighter("Bot3", "Sir Clucks")
		CardIcons.markName(bot.entry, bot.humanoid, true)
		CardIcons.markName(bot.entry, nil, false)
		expect(bot.gold()).toEqual({})
		CardIcons.markName(bot.entry, bot.humanoid, false) -- the body is back
		expect(bot.tag()).toBe(true)
	end)

	it("waits for a body that comes in later", function()
		local bot = fighter("Bot3", "Sir Clucks")
		CardIcons.markName(bot.entry, nil, true)
		expect(bot.gold()).toEqual({})
		CardIcons.markName(bot.entry, bot.humanoid, true)
		expect(bot.gold()).toEqual({ "Sir Clucks" })
	end)

	it("leaves everyone else's white name and the Leader's health bar alone", function()
		local bot, leader = fighter("Bot1", "Gravy Goblin"), fighter("Bot3", "Sir Clucks")
		local distance, kind = leader.humanoid.HealthDisplayDistance, leader.humanoid.HealthDisplayType
		CardIcons.markName(bot.entry, bot.humanoid, false)
		CardIcons.markName(leader.entry, leader.humanoid, true)
		expect(bot.gold()).toEqual({})
		expect(bot.tag()).toBe(true)
		expect(leader.humanoid.DisplayDistanceType).never.toBe(Kinds.None) -- None hides the health bar as well
		expect(leader.humanoid.HealthDisplayDistance).toBe(distance)
		expect(leader.humanoid.HealthDisplayType).toBe(kind)
	end)

	it("uses the body's name when there is no display name, as Roblox's tag does", function()
		local dummy = fighter("Dummy", "")
		CardIcons.markName(dummy.entry, dummy.humanoid, true)
		expect(dummy.gold()).toEqual({ "Dummy" })
	end)

	it("puts the name on a solid ink tag, so it reads in front of any wall", function()
		local bot = fighter("Bot3", "Sir Clucks")
		CardIcons.markName(bot.entry, bot.humanoid, true)
		local tag = bot.entry.name :: TextLabel
		expect(tag.BackgroundTransparency).toBe(0)
		expect(tag.BackgroundColor3).toBe(UiStyle.Colors.Ink)
	end)

	it("measures the name in a billboard that is still hidden: a Leader without cards", function()
		local bot, hidden = fighter("Bot3", "Sir Clucks"), fighter("Bot4", "Sir Clucks")
		hidden.entry.gui.Enabled = false
		CardIcons.markName(bot.entry, bot.humanoid, true)
		CardIcons.markLeader(hidden.entry, hidden.humanoid, true, nil, 0)
		expect(hidden.entry.name.Size.X.Offset).toBe(bot.entry.name.Size.X.Offset)
		expect(hidden.entry.gui.Enabled).toBe(true)
	end)

	it("keeps the tag wider than the crown's foot, however short the name", function()
		local bot = fighter("Bot3", "Al")
		CardIcons.markName(bot.entry, bot.humanoid, true)
		expect(bot.entry.name.Size.X.Offset).toBeGreaterThanOrEqual(60)
	end)

	it("fits the tag round the name, up to a full row of icons", function()
		local widths = {}
		for i, name in { "Mayo Max", "Sir Clucks Jr", "WWWWWWWWWWWWWWWWWWWW" } do
			local bot = fighter("Bot1", name)
			CardIcons.markName(bot.entry, bot.humanoid, true)
			local tag = bot.entry.name :: TextLabel
			widths[i] = tag.Size.X.Offset
			if i < 3 then
				expect(widths[i]).toBeGreaterThan(tag.TextBounds.X)
				expect(widths[i] - tag.TextBounds.X).toBeLessThan(24)
				expect(tag.TextFits).toBe(true)
			end
		end
		expect(widths[1]).toBeLessThan(widths[2])
		expect(widths[2]).toBeLessThan(widths[3])
		expect(widths[3]).toBeLessThanOrEqual(CardIconsModel.width(CardIconsModel.MAX_ICONS, 0) + 20)
	end)

	it("keeps the longest name on one line, in smaller letters, and ends it with dots", function()
		local bot = fighter("Bot1", "WWWWWWWWWWWWWWWWWWWW") -- 20 letters, the most Roblox allows
		CardIcons.markName(bot.entry, bot.humanoid, true)
		local label = bot.entry.name :: TextLabel
		expect(label.TextSize).toBe(UiStyle.MinText)
		expect(label.TextWrapped).toBe(false)
		expect(label.TextScaled).toBe(false)
		expect(label.TextTruncate).toBe(Enum.TextTruncate.AtEnd)
	end)
end)

describe("CardIcons.markLeader", function()
	local M = CardIconsModel

	afterEach(function()
		for _, gui in guis do
			gui:Destroy()
		end
		table.clear(guis)
	end)

	local function won(entry: any): { boolean }
		local out = {}
		for i = 1, Config.Match.WinsNeeded do
			out[i] = entry.crown.Pips[`Pip{i}`].Win.BackgroundColor3 == UiStyle.rarity("Legendary").color
		end
		return out
	end

	it("puts the crown, the name, the win dots and the icons where the model says", function()
		local leader = fighter("Bot3", "Sir Clucks")
		local entry = leader.entry
		CardIcons.markLeader(entry, leader.humanoid, true, 2, 30)
		local at = M.marker(true, true)
		expect(entry.crown.Picture.Image).toBe(CardIcons.CROWN_PICTURE)
		expect(entry.name.Position.Y.Offset).toBe(at.name)
		expect(entry.crown.Pips.Position.Y.Offset).toBe(at.dots)
		expect(entry.crown.Pips.Visible).toBe(true)
		expect(won(entry)).toEqual({ true, true, false })
		expect(entry.gui.Size.Y.Offset).toBe(at.height)
		expect(math.abs(entry.gui.SizeOffset.Y - at.lift)).toBeLessThan(0.001)
		expect(entry.gui.Size.X.Offset).toBeGreaterThanOrEqual(entry.name.Size.X.Offset)
	end)

	it("is as wide as a full row of icons, and closes up when the cards end with their round", function()
		local leader = fighter("Bot3", "Sir Clucks")
		local entry = leader.entry
		local full = M.width(M.MAX_ICONS, 0)
		CardIcons.markLeader(entry, leader.humanoid, true, 2, full)
		expect(entry.gui.Size.X.Offset).toBeGreaterThanOrEqual(full)
		CardIcons.markLeader(entry, leader.humanoid, true, 2, 0)
		expect(entry.gui.Size.Y.Offset).toBe(M.marker(false, true).height)
		expect(entry.gui.Enabled).toBe(true)
		expect(entry.name.Text).toBe("Sir Clucks")
	end)

	it("measures the name again once the font is in: until then it's too narrow, and the name is cut", function()
		local leader = fighter("Bot3", "Sir Clucks")
		local entry = leader.entry
		CardIcons.markLeader(entry, leader.humanoid, true, 2, 30)
		local fits = entry.name.Size
		entry.name.Size = UDim2.fromOffset(fits.X.Offset - 12, fits.Y.Offset) -- as measured in the stand-in font
		CardIcons.forgetName(entry)
		CardIcons.markLeader(entry, leader.humanoid, true, 2, 30)
		expect(entry.name.Size).toEqual(fits)
		local names = 0
		for _, child in entry.gui:GetChildren() do
			names += if child.Name == "Name" then 1 else 0
		end
		expect(names).toBe(1)
	end)

	it("follows a win, and shows a bot no dots", function()
		local leader = fighter("Bot3", "Sir Clucks")
		CardIcons.markLeader(leader.entry, leader.humanoid, true, 1, 30)
		CardIcons.markLeader(leader.entry, leader.humanoid, true, 2, 30)
		expect(won(leader.entry)).toEqual({ true, true, false })
		CardIcons.markLeader(leader.entry, leader.humanoid, true, nil, 30)
		expect(leader.entry.crown.Pips.Visible).toBe(false)
	end)

	it("takes it all off when the lead goes, and hides a billboard with nothing left in it", function()
		local bot = fighter("Bot3", "Sir Clucks")
		CardIcons.markLeader(bot.entry, bot.humanoid, true, 2, 30)
		CardIcons.markLeader(bot.entry, bot.humanoid, false, 2, 30)
		expect(#bot.entry.gui:GetChildren()).toBe(0)
		expect(bot.entry.gui.Size).toEqual(UDim2.fromOffset(30 + 8, M.HEIGHT))
		expect(bot.entry.gui.SizeOffset).toEqual(Vector2.zero)
		expect(bot.entry.gui.Enabled).toBe(true)
		CardIcons.markLeader(bot.entry, bot.humanoid, false, 2, 0)
		expect(bot.entry.gui.Enabled).toBe(false)
	end)
end)

describe("CardIcons.drawOver (#421)", function()
	local BOT = -8
	local M = CardIconsModel

	afterEach(function()
		Curses.reset()
		for _, gui in guis do
			gui:Destroy()
		end
		table.clear(guis)
	end)

	-- BOT with two cards, as you see them: what is in their row, and their billboard.
	local function seen(spectating: boolean, leads: boolean?): ({ string }, BillboardGui)
		local bot = fighter("Bot3", "Sir Clucks")
		local build = M.newBuild()
		M.add(build, "Zoomies")
		M.add(build, "ExtraCrispy")
		CardIcons.drawOver(bot.entry, BOT, bot.humanoid, build, spectating, leads == true, nil)
		local names = {}
		for _, child in bot.entry.row:GetChildren() do
			table.insert(names, child.Name)
		end
		table.sort(names)
		return names, bot.entry.gui
	end

	it("shows no cards while you play, and all of them while you spectate", function()
		local names, gui = seen(false)
		expect(names).toEqual({})
		expect(gui.Enabled).toBe(false)
		names, gui = seen(true)
		expect(names).toEqual({ "Icon1", "Icon2" })
		expect(gui.Enabled).toBe(true)
	end)

	it("keeps a Curse's mark while you play", function()
		Curses.receive({
			target = BOT,
			cardId = "SauceTrail",
			endsAt = Workspace:GetServerTimeNow() + 10,
			immune = false,
		})
		local names, gui = seen(false)
		expect(names).toEqual({ "cursed" })
		expect(gui.Enabled).toBe(true)
		expect(gui.Size).toEqual(UDim2.fromOffset(M.MARK + 8, M.HEIGHT))
	end)

	it("keeps the Leader's marker while you play, closed up where the cards were", function()
		local names, gui = seen(false, true)
		expect(names).toEqual({})
		expect(gui.Enabled).toBe(true)
		expect(gui.Size.Y.Offset).toBe(M.marker(false, false).height)
		names, gui = seen(true, true)
		expect(names).toEqual({ "Icon1", "Icon2" })
		expect(gui.Size.Y.Offset).toBe(M.marker(true, false).height)
	end)
end)

describe("CardIcons.hideBehindWalls", function()
	local FROM = Vector3.new(600, 300, 600) -- your camera, away from any map
	local HEAD = FROM + Vector3.new(0, 0, -20)
	local bots: Folder

	beforeEach(function()
		bots = Instance.new("Folder")
		bots.Name = "Bots" -- where the server keeps them
		bots.Parent = Workspace
		table.insert(guis, bots)
	end)

	afterEach(function()
		for _, made in guis do
			made:Destroy()
		end
		table.clear(guis)
	end)

	local function block(position: Vector3, parent: Instance): Part
		local part = Instance.new("Part")
		part.Anchored = true
		part.Size = Vector3.new(4, 4, 1)
		part.Position = position
		part.Parent = parent
		return part
	end

	-- A bot in the open, 20 studs in front of you, with everything drawn over it.
	local function stand(leads: boolean, spectating: boolean?): any
		local bot = fighter("Bot3", "Sir Clucks") :: any
		local model = bot.humanoid.Parent
		local head = block(HEAD, model)
		head.Name = "Head"
		model.Parent = bots
		bot.entry.gui.Adornee = head
		bot.draw = function(nowLeads: boolean)
			local build = CardIconsModel.newBuild()
			CardIconsModel.add(build, "Zoomies")
			CardIcons.drawOver(bot.entry, -8, bot.humanoid, build, spectating == true, nowLeads, nil)
		end
		bot.look = function()
			task.wait() -- a wall that has just come or gone
			CardIcons.hideBehindWalls({ [-8] = bot.entry }, FROM)
			return { tag = bot.humanoid.DisplayDistanceType, marks = bot.entry.gui.Enabled }
		end
		bot.draw(leads)
		return bot
	end

	local function wall(): Part
		local part = block((FROM + HEAD) / 2, Workspace)
		part.Transparency = 1 -- the maps' cover is an unseen box under the art: Roblox's own tag shows through it
		table.insert(guis, part)
		return part
	end

	it("hides Roblox's own name and health bar while a wall hides the head, and gives them back", function()
		local bot = stand(false)
		expect(bot.look()).toEqual({ tag = Kinds.Viewer, marks = false })
		local cover = wall()
		expect(bot.look()).toEqual({ tag = Kinds.None, marks = false }) -- None: the name and the bar
		cover:Destroy()
		expect(bot.look()).toEqual({ tag = Kinds.Viewer, marks = false })
	end)

	it(
		"leaves nothing over a head that is hidden itself: a body that turned into popcorn, or whoever you look out of",
		function()
			for _, leads in { true, false } do
				local bot = stand(leads, not leads)
				local seen = { tag = if leads then Kinds.Subject else Kinds.Viewer, marks = true }
				expect(bot.look()).toEqual(seen)
				local head = bot.entry.gui.Adornee :: BasePart
				head.LocalTransparencyModifier = 1
				expect(bot.look()).toEqual({ tag = Kinds.None, marks = false })
				head.LocalTransparencyModifier = 0 -- you watch somebody else now
				expect(bot.look()).toEqual(seen)
			end
		end
	)

	it("hides the Leader's crown and gold name, and a watched fighter's cards, the same way", function()
		local leader, other = stand(true), stand(false, true)
		expect(leader.look()).toEqual({ tag = Kinds.Subject, marks = true })
		expect(other.look()).toEqual({ tag = Kinds.Viewer, marks = true })
		local cover = wall()
		expect(leader.look()).toEqual({ tag = Kinds.None, marks = false })
		expect(other.look()).toEqual({ tag = Kinds.None, marks = false })
		cover:Destroy()
		expect(leader.look()).toEqual({ tag = Kinds.Subject, marks = true })
		expect(leader.entry.name.Text).toBe("Sir Clucks")
		expect(other.look()).toEqual({ tag = Kinds.Viewer, marks = true })
	end)

	it("keeps them hidden when they are drawn again behind the wall, also when the lead is lost there", function()
		local leader, open = stand(true), fighter("Bot4", "Sir Clucks")
		local cover = wall()
		leader.look()
		CardIcons.forgetName(leader.entry)
		leader.draw(true)
		expect(leader.entry.gui.Enabled).toBe(false)
		expect(leader.humanoid.DisplayDistanceType).toBe(Kinds.None)
		CardIcons.markName(open.entry, open.humanoid, true)
		expect(leader.entry.name.Size).toEqual(open.entry.name.Size) -- and measured as if it showed
		leader.draw(false)
		expect(leader.look()).toEqual({ tag = Kinds.None, marks = false })
		cover:Destroy()
		expect(leader.look()).toEqual({ tag = Kinds.Viewer, marks = false })
	end)

	it("looks past other fighters and past art without a body of its own", function()
		local bot = stand(false)
		block((FROM + HEAD) / 2, bots)
		wall().CanCollide = false
		expect(bot.look()).toEqual({ tag = Kinds.Viewer, marks = false })
	end)
end)

describe("CardIcons.shown (#421)", function()
	it("is only what you see: not a hidden part, and what a frame without a background holds, not the frame", function()
		local function part(class: string, parent: Instance?, clear: boolean?): any
			local made = Instance.new(class) :: any
			made.BackgroundTransparency = if clear then 1 else 0
			made.Parent = parent
			return made
		end
		local timer = part("Frame", nil, true) -- on no screen its parts have no size, so count them
		part("TextLabel", part("Frame", timer)) -- the sticker, with the clock on it: one
		local faces = part("Frame", timer, true)
		part("ImageLabel", faces)
		part("TextLabel", faces, true) -- letters show without a background
		Instance.new("UIListLayout").Parent = faces
		expect(#CardIcons.shown(timer)).toBe(3)
		faces.Visible = false
		expect(#CardIcons.shown(timer)).toBe(1)
	end)
end)

describe("CardIcons.drawMarks (#109)", function()
	local BOT = -8

	afterEach(Curses.reset)

	-- What shows over BOT's head after the server's word, left to right, by the picture itself.
	local function marks(on: { [string]: any }, humanoid: Humanoid?): { string }
		on.target = BOT
		Curses.receive(on)
		local row = Instance.new("Frame")
		local count = CardIcons.drawMarks(row, BOT, humanoid)
		local labels = row:GetChildren() :: { any }
		table.sort(labels, function(a, b)
			return a.LayoutOrder < b.LayoutOrder
		end)
		local names = {}
		for _, label in labels do
			expect(label.LayoutOrder).toBeGreaterThan(CardIconsModel.MAX_ICONS) -- after the cards and their "+n"
			expect(label.Size).toEqual(UDim2.fromOffset(CardIconsModel.MARK, CardIconsModel.MARK))
			for name, corner in CurseArt.PARTS do
				if label.ImageRectOffset == corner then
					table.insert(names, name)
				end
			end
		end
		expect(count).toBe(#names)
		return names
	end
	local function later(): number
		return Workspace:GetServerTimeNow() + 10
	end

	it("shows a Curse while it runs, and that nobody can curse them again", function()
		expect(marks({ cardId = "SauceTrail", endsAt = later(), immune = false })).toEqual({ "cursed" })
		expect(marks({ cardId = "MelonHead", endsAt = later(), immune = true })).toEqual({ "cursed", "immune" })
		expect(marks({ cardId = "MelonHead", endsAt = later() - 20, immune = true })).toEqual({ "immune" }) -- it ran out
		expect(marks({ immune = false })).toEqual({})
	end)

	it("shows nothing over someone who is out", function()
		local bot = fighter("Bot3", "Sir Clucks")
		bot.humanoid.Health = 0
		expect(marks({ cardId = "SauceTrail", endsAt = later(), immune = true }, bot.humanoid)).toEqual({})
		bot.entry.gui:Destroy()
	end)
end)
