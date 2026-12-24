--!strict
-- The awards screen (#25, "Order Up"): what it writes on the trays and signs for one match summary.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local Workspace = game:GetService("Workspace")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local Awards = StarterPlayer.StarterPlayerScripts.Client.ui.Awards
local AwardRules = require(Awards.AwardRules)
local AwardsLayout = require(Awards.AwardsLayout)
local AwardsMotion = require(Awards.AwardsMotion)
local AwardsPreview = require(Awards.AwardsPreview)
local AwardsScreen = require(Awards.AwardsScreen)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local beforeEach = JestGlobals.beforeEach
local afterEach = JestGlobals.afterEach

local ME = 3

describe("AwardsScreen", function()
	local parent: Folder
	local screen: AwardsScreen.AwardsScreen
	local bots: Folder? = nil

	beforeEach(function()
		parent = Instance.new("Folder")
		screen = AwardsScreen.new(parent, true)
	end)

	afterEach(function()
		screen:hide()
		parent:Destroy()
		if bots then -- a folder left behind hides the next spec's own Bots
			bots:Destroy()
			bots = nil
		end
	end)

	-- Three seconds in: a late player sees the finished screen at once.
	local function show(scenario: string)
		local endsAt = Workspace:GetServerTimeNow() + AwardRules.SHOW_SECONDS - 3
		screen:show(AwardsPreview.summary(scenario, ME, "Me"), ME, endsAt)
	end

	local function text(name: string, from: Instance?): string
		local label = (from or screen.gui):FindFirstChild(name, true)
		assert(label and label:IsA("TextLabel"), `no label {name}`)
		return label.Text
	end

	it("puts six whole 20-letter names on the trays", function()
		show("longNames")
		local belt = screen.gui:FindFirstChild("Belt", true) :: Instance
		local seen = {}
		for _, tray in belt:GetChildren() do
			local name = string.gsub(text("Player", tray), "\n", "")
			expect(#name).toBe(20)
			seen[name] = true
		end
		local count = 0
		for _ in seen do
			count += 1
		end
		expect(count).toBe(6)
	end)

	it("says YOU on the local player's tray", function()
		show("full")
		local tray = screen.gui:FindFirstChild("CardGoblin", true) :: Instance
		expect(text("Player", tray)).toBe("YOU")
		expect(text("Number", tray)).toBe("7")
		expect(text("Word", tray)).toBe("cards")
	end)

	it("names the winner and their two numbers", function()
		show("full")
		expect(text("Title")).toBe("WINNER!")
		expect(text("Name")).toBe("NoodleKing")
		expect(text("Number", screen.gui:FindFirstChild("RoundWins", true))).toBe("3")
		expect(text("Number", screen.gui:FindFirstChild("Knockouts", true))).toBe("6")
	end)

	it("says so when nobody won a round, with no numbers", function()
		show("noAwards")
		expect(text("Title")).toBe("NO WINNER")
		expect(screen.gui:FindFirstChild("RoundWins", true)).toBeNil()
	end)

	it("shows a pack only when one was earned", function()
		show("full")
		expect(screen.gui:FindFirstChild("Packs", true)).toBeNil()
		show("levelUp")
		expect(text("Packs")).toBe("+1")
	end)

	-- The preview's bot in the arena, with one part.
	local function standBot(partName: string): Part
		local folder = Instance.new("Folder")
		folder.Name = "Bots"
		folder.Parent = Workspace
		bots = folder
		local bot = Instance.new("Model")
		bot:SetAttribute("BotId", -1001)
		local part = Instance.new("Part")
		part.Name = partName
		part.Anchored = true
		part.Parent = bot
		bot.Parent = folder
		return part
	end

	it("shows a picture instead of a winner who has no head", function()
		standBot("Torso")
		show("botWinner")
		local winner = screen.gui:FindFirstChild("Winner", true) :: Instance
		expect(winner:FindFirstChildWhichIsA("Model", true)).toBeNil()
		expect(text("Art", winner)).toBe("🤖")
	end)

	it("stands a silent copy of the winner in the hatch", function()
		local head = standBot("Head")
		Instance.new("Sound").Parent = head
		show("botWinner")
		local view = screen.gui:FindFirstChild("View", true) :: ViewportFrame
		expect(view:FindFirstChildOfClass("Model")).never.toBeNil()
		expect(view.CurrentCamera).never.toBeNil()
		expect(view:FindFirstChildWhichIsA("Sound", true)).toBeNil()
		expect(head:FindFirstChildOfClass("Sound")).never.toBeNil() -- the real one keeps its own
	end)

	it("shows the winner big, from the waist up, whatever hat, wings or cape they wear", function()
		-- How much of the picture the head fills, top to bottom.
		local function headShare(): number
			local view = screen.gui:FindFirstChild("View", true) :: ViewportFrame
			local copy = view:FindFirstChildOfClass("Model") :: Model
			local head = copy:FindFirstChild("Head") :: BasePart
			local camera = view.CurrentCamera :: Camera
			local away = math.abs(camera.CFrame.Position.Z - head.Position.Z)
			return head.Size.Y / (2 * away * math.tan(math.rad(camera.FieldOfView / 2)))
		end
		local head = standBot("Head")
		local bot = head.Parent :: Model
		head.Size = Vector3.one * 1.2
		head.Position = Vector3.new(0, 4.6, 0)
		local function add(name: string, size: Vector3, position: Vector3)
			local part = Instance.new("Part")
			part.Name, part.Size, part.Position, part.Anchored = name, size, position, true
			part.Parent = bot
		end
		add("LowerTorso", Vector3.new(2, 0.4, 1), Vector3.new(0, 2.2, 0))
		add("UpperTorso", Vector3.new(2, 1.6, 1), Vector3.new(0, 3.2, 0))
		add("RightFoot", Vector3.new(1, 0.3, 1), Vector3.new(0.5, 0.15, 0))
		show("botWinner")
		local bare = headShare()
		expect(bare).toBeGreaterThan(0.3)
		add("Hat", Vector3.new(1, 3, 1), Vector3.new(0, 6.7, 0))
		add("Wings", Vector3.new(8, 4, 3), Vector3.new(0, 4, 2))
		local chest = bot:FindFirstChild("UpperTorso") :: BasePart
		chest.Size, chest.Position = Vector3.new(2, 3.2, 2), Vector3.new(0, 2.4, 0.4) -- a cape is part of the chest
		show("botWinner")
		expect(headShare()).toBeCloseTo(bare, 3)
	end)

	it("gives each of the six trays its own stand-in while no trophy is uploaded", function()
		local real = table.clone(AwardsScreen.Images)
		for id in real do
			AwardsScreen.Images[id] = ""
		end
		show("full")
		for id, image in real do
			AwardsScreen.Images[id] = image
		end
		local seen = {}
		for _, tray in (screen.gui:FindFirstChild("Belt", true) :: Instance):GetChildren() do
			local icon = text("Art", tray)
			expect(icon).never.toBe("")
			expect(seen[icon]).toBeNil()
			seen[icon] = true
		end
	end)

	it("shows only the calm pose of a trophy's sheet under Reduced Motion", function()
		AwardsScreen.Images.CardGoblin = "rbxassetid://1"
		show("full")
		AwardsScreen.Images.CardGoblin = ""
		local tray = screen.gui:FindFirstChild("CardGoblin", true) :: Instance
		local picture = tray:FindFirstChild("Art", true) :: ImageLabel
		expect(picture.ImageRectSize).toEqual(Vector2.new(256, 256))
		expect(picture.ImageRectOffset).toEqual(Vector2.zero)
	end)

	-- A show on a phone or a screen of `size` (a stand-in for the guis' own size, which here is the test machine's), and
	-- a way to hold it at a moment of its timeline.
	local PHONE = Vector2.new(669, 317)
	local function open(
		scenario: string,
		reduced: boolean?,
		size: Vector2?
	): (AwardsScreen.AwardsScreen, (seconds: number) -> (), any)
		local moving = AwardsScreen.new(parent, reduced == true)
		local body = moving._body
		local stand = { AbsoluteSize = size or PHONE, AbsolutePosition = Vector2.zero, Enabled = false }
		moving.gui, moving._backdrop = stand :: any, table.clone(stand) :: any
		moving:show(AwardsPreview.summary(scenario, ME, "Me"), ME, 0)
		return moving, function(seconds)
			moving._openedAt = os.clock() - seconds
			moving:_place()
		end, body
	end

	local function find(from: Instance, name: string): any
		return from:FindFirstChild(name, true)
	end

	it("keeps names, words and award titles clear of the edges they stand between", function()
		for _, size in { PHONE, Vector2.new(1024, 550), Vector2.new(1024, 710), Vector2.new(1920, 1022) } do
			for _, scenario in { "full", "longNames" } do
				local moving, at, body = open(scenario, true, size)
				at(6)
				for _, row in { "Group1", "Group2", "Belt" } do
					local trays = body:FindFirstChild(row)
					for _, tray in (if trays then trays:GetChildren() else {}) :: { any } do
						local width, height = tray.Size.X.Offset, tray.Size.Y.Offset
						local edge, name = find(tray, "Chip").Position.X.Offset, find(tray, "Player")
						local em = 0
						for _, line in string.split(name.Text, "\n") do
							em = math.max(em, AwardsLayout.em(line))
						end
						-- Only a name that would get too small to read may come nearer.
						local gap = if name.TextSize <= UiStyle.MinText then -edge else 0.03 * height - 1 -- 1: whole px
						expect((width - em * name.TextSize) / 2 - edge).toBeGreaterThanOrEqual(gap)
						local title = tray:FindFirstChild("Award")
						for _, label in (if title then { title, find(tray, "Word") } else {}) :: { any } do
							expect(label.Position.X.Scale * width).toBeGreaterThan(edge)
							expect((label.Position.X.Scale + label.Size.X.Scale) * width).toBeLessThan(width - edge)
						end
					end
				end
				moving:hide()
			end
		end
	end)

	it("shows a phone the awards big in two groups, the player's own in the middle of the last", function()
		local moving, at, body = open("full")
		local first, second, belt = find(body, "Group1"), find(body, "Group2"), find(body, "Belt")
		at(1.8)
		expect(first.Position.X.Offset).toBe(0)
		expect(math.abs(second.Position.X.Offset)).toBeGreaterThanOrEqual(PHONE.X) -- a whole screen away
		expect(belt.Visible).toBe(false)
		at(3)
		expect(math.abs(first.Position.X.Offset)).toBeGreaterThanOrEqual(PHONE.X)
		expect(second.Position.X.Offset).toBe(0)
		local mine = second:FindFirstChild("CardGoblin")
		expect(math.abs(mine.Position.X.Offset - PHONE.X / 2)).toBeLessThanOrEqual(1)
		expect(text("Award", mine)).toBe("Card Goblin")
		expect(text("Number", mine)).toBe("7")
		at(4)
		expect(second.Visible).toBe(false)
		expect(belt.Visible).toBe(true)
		expect(#belt:GetChildren()).toBe(6)
		moving:hide()
	end)

	it("brings a PC all six at once, counting up when they have landed", function()
		local moving, at, body = open("full", false, Vector2.new(1366, 710))
		local belt = find(body, "Belt")
		at(AwardsMotion.BELT - 0.01)
		expect(belt.Position.X.Offset).toBe(-1366) -- a whole screen away
		at(AwardsMotion.ROOMY)
		expect(belt.Position.X.Offset).toBe(0)
		expect(text("Number", find(belt, "CardGoblin"))).toBe("0")
		at(2)
		expect(text("Number", find(belt, "CardGoblin"))).toBe("7")
		expect(find(body, "Group1")).toBeNil()
		moving:hide()
	end)

	it("rolls up and drops out whole, with nothing standing out above its pink edge", function()
		local moving, at = open("full")
		local under, root = moving._under, moving._root
		-- the cafeteria's pictures reach far above the screen: uncut they cover half the fight at both ends
		expect((find(under, "Stage").Parent :: Frame).ClipsDescendants).toBe(true)
		expect(find(under, "Lip").Parent).toBe(under) -- the edge itself is over the top, and must not be cut
		at(0)
		expect(under.Position.Y.Offset).toBeGreaterThanOrEqual(PHONE.Y)
		expect(root.Position).toEqual(under.Position)
		at(1)
		expect(under.Position.Y.Offset).toBe(0)
		moving._endsAt = Workspace:GetServerTimeNow() -- its last moment
		moving:_place()
		expect(under.Position.Y.Offset).toBeGreaterThanOrEqual(PHONE.Y)
		expect(root.Position).toEqual(under.Position)
		moving:hide()
	end)

	it("takes no CONTINUE before the crown lands: that tap was meant for the fight", function()
		local moving, at = open("full")
		at(0.3)
		moving:skip()
		expect(moving.gui.Enabled).toBe(true)
		at(AwardsMotion.HIT + 0.1)
		moving:skip()
		expect(moving.gui.Enabled).toBe(false)
	end)

	it("lays each award on its tray, the player's own on the one with the white rim, at any size", function()
		local parts = AwardsScreen.Parts
		local real = table.clone(parts)
		for name in parts do
			parts[name] = "rbxassetid://" .. #(name :: string) -- Tray, MyTray, NameSign, Title: all different
		end
		local moving, at, body = open("full")
		for name, image in real do
			parts[name] = image
		end
		local belt = find(body, "Belt")
		at(AwardsMotion.ROW + 0.02) -- shrinking into the row: the corners shrink with it, or they would swell up
		local mine = belt:FindFirstChild("CardGoblin")
		local early = mine.Picture.SliceScale
		expect(early / mine.Size.Y.Offset).toBeCloseTo(1 / 434, 5)
		at(4)
		expect(mine.Picture.SliceScale).toBeLessThan(early)
		for _, tray in belt:GetChildren() do
			expect(tray.Picture.SliceScale / tray.Size.Y.Offset).toBeCloseTo(1 / 434, 5)
			expect(tray.Picture.Image).toBe(`rbxassetid://{if tray == mine then #"MyTray" else #"Tray"}`)
		end
		moving:hide()
	end)

	it("hangs the signs from the very top of the screen", function()
		local moving = AwardsScreen.new(parent, true)
		local body = moving._body
		local size = { AbsoluteSize = PHONE, AbsolutePosition = Vector2.new(0, 58), Enabled = false }
		moving.gui = size :: any
		moving._backdrop = { AbsoluteSize = PHONE + Vector2.new(0, 58), AbsolutePosition = Vector2.zero } :: any
		moving:show(AwardsPreview.summary("full", ME, "Me"), ME, 0)
		for side, names in { Left = { "NameSign" }, Right = { "RoundWins", "Knockouts" } } :: { [string]: { string } } do
			local group = find(body, side)
			local chains = 0
			for _, chain in group:GetChildren() do
				if chain.Name == "Chain" then
					chains += 1
					expect(chain.Position.Y.Offset).toBe(-58) -- above the safe area, behind the top bar
					local lowest = find(group, names[#names])
					local foot = chain.Position.Y.Offset + chain.Size.Y.Offset
					expect(math.abs(foot - lowest.Position.Y.Offset)).toBeLessThan(lowest.Size.Y.Offset / 2) -- behind it
				end
			end
			expect(chains).toBe(2)
		end
		moving:hide()
	end)

	it("leaves no gap between the belt and its rollers, on whole px", function()
		for _, size in { PHONE, Vector2.new(669, 317), Vector2.new(844, 340), Vector2.new(1024, 550) } do
			local moving = open("full", false, size)
			local belt, rail = moving._belt, moving._rail
			expect(belt.Position.Y.Offset + belt.Size.Y.Offset).toBeGreaterThanOrEqual(rail.Position.Y.Offset)
			moving:hide()
		end
	end)

	it("lets the title fill its plate on a big screen, where text stops growing at 100", function()
		local moving, _, body = open("youWin", false, Vector2.new(2560, 1382))
		local label = find(body, "Title")
		expect(label.TextSize).toBeLessThanOrEqual(100)
		expect(label.TextSize * label.UIScale.Scale).toBeGreaterThan(130)
		moving:hide()
	end)

	it("runs the belt along with the trays, a picture wider than the screen", function()
		local moving, at, body = open("full")
		local belt, train = moving._slats, find(body, "Group1")
		at(AwardsMotion.BELT + 0.05)
		local beltFrom, trainFrom = belt.Position.X.Offset, train.Position.X.Offset
		at(AwardsMotion.BELT + 0.06)
		local tile = belt.TileSize.X.Offset
		local slip = (belt.Position.X.Offset - beltFrom) - (train.Position.X.Offset - trainFrom)
		expect(train.Position.X.Offset).toBeGreaterThan(trainFrom)
		expect(math.abs((slip + tile / 2) % tile - tile / 2)).toBeLessThanOrEqual(2)
		for step = 20, 80 do
			at(step / 20)
			expect(belt.Position.X.Offset).toBeLessThanOrEqual(0)
			expect(belt.Position.X.Offset + belt.Size.X.Offset).toBeGreaterThanOrEqual(0)
		end
		moving:hide()
	end)

	it("brings one to three awards as one group", function()
		local moving, _, body = open("fewAwards")
		expect(#find(body, "Group1"):GetChildren()).toBe(3)
		expect(find(body, "Group2")).toBeNil()
		moving:hide()
	end)

	it("counts a big tray's number up as it lands", function()
		local moving, at, body = open("full")
		local mine = find(body, "Group2"):FindFirstChild("CardGoblin")
		at(AwardsMotion.SECOND)
		expect(text("Number", mine)).toBe("0")
		at(AwardsMotion.SECOND + 0.4)
		expect(text("Number", mine)).toBe("7")
		moving:hide()
	end)

	it("keeps the crown out of sight until it falls", function()
		local moving, at, body = open("full")
		at(0.1) -- the counter is still rolling up, and what waits above it would show over the fight
		expect(find(body, "Crown").Visible).toBe(false)
		at(AwardsMotion.HIT)
		expect(find(body, "Crown").Visible).toBe(true)
		expect(find(body, "Crown").Position.Y.Scale).toBeCloseTo(0.28, 3)
		moving:hide()
	end)

	it("pays the rewards one after the other", function()
		local moving, at, body = open("levelUp")
		at(4)
		expect(text("Level", body)).toBe("Lv 4")
		expect(text("BrainCells", body)).toBe("+0")
		expect(find(body, "Packs").Visible).toBe(false)
		at(5.2)
		expect(text("Level", body)).toBe("Lv 5!")
		expect(text("BrainCells", body)).toBe("+35")
		expect(find(body, "Packs").Visible).toBe(true)
		expect(find(body, "Fill").Size.X.Scale).toBeCloseTo(40 / 500, 2)
		moving:hide()
	end)

	local function pieces(from: Instance): { any }
		local list = {}
		for _, child in from:GetChildren() do
			if child:IsA("GuiObject") and child.Visible then -- the big groups are gone by the end
				table.insert(list, child)
			end
		end
		return list
	end

	local function same(late: Instance, watched: Instance)
		local twins = pieces(watched)
		expect(#twins).toBe(#pieces(late))
		for i, piece in pieces(late) do
			local twin = twins[i]
			expect(twin.Name).toBe(piece.Name)
			expect(twin.Position).toEqual(piece.Position)
			expect(twin.Size).toEqual(piece.Size)
			expect(twin.Rotation).toBeCloseTo(piece.Rotation, 3) -- 0 and -0 look the same
			if piece:IsA("TextLabel") then
				expect(twin.Text).toBe(piece.Text)
			end
			same(piece, twin)
		end
	end

	it("ends on the very picture a late player sees", function()
		for _, scenario in { "full", "fewAwards", "levelUp", "noAwards", "noReward" } do
			local watched, at, seen = open(scenario)
			for step = 0, 120 do -- through every moment, so nothing is left behind on the way
				at(step / 20)
			end
			local late, _, body = open(scenario)
			late._openedAt = -math.huge
			late:_draw()
			same(body, seen)
			watched:hide()
			late:hide()
		end
	end)

	it("turns a trophy's pictures in its own time, and never under Reduced Motion", function()
		for _, reduced in { false, true } do
			AwardsScreen.Images.CardGoblin = "rbxassetid://1"
			local moving, at, body = open("full", reduced)
			AwardsScreen.Images.CardGoblin = ""
			local picture = find(find(body, "Group2"):FindFirstChild("CardGoblin"), "Art") :: ImageLabel
			at(1.5)
			expect(picture.ImageRectOffset).toEqual(Vector2.zero)
			at(AwardsMotion.SECOND + 5.5 / 12) -- the sixth picture
			expect(picture.ImageRectOffset).toEqual(if reduced then Vector2.zero else Vector2.new(256, 256))
			expect(find(body, "Group2").Position.X.Offset).toBe(0)
			moving:hide()
		end
	end)

	it("runs by itself, and goes on from the same moment when the screen changes size", function()
		local moving, _, body = open("full")
		task.wait(0.6)
		expect(find(body, "Winner").Rotation).toBeCloseTo(0, 1) -- risen
		moving:_draw()
		expect(find(body, "Winner").Rotation).toBeCloseTo(0, 1) -- not back under the counter
		expect(find(body, "Belt").Visible).toBe(false) -- nor at the end of the show
		moving:hide()
	end)

	it("still brings the big trays into the row when the screen changes size on their way", function()
		local moving, at, body = open("full")
		at(AwardsMotion.ROW + 0.02)
		moving:_draw()
		local tray = find(find(body, "Belt"), "CardGoblin")
		local onTheWay = tray.Size.Y.Offset
		at(4)
		expect(onTheWay).toBeGreaterThan(tray.Size.Y.Offset) -- not in its small place already
		moving:hide()
	end)

	it("draws once on opening and once for each new size, whenever the size's event comes", function()
		local moving = AwardsScreen.new(parent, false) :: any
		local draws, told, size = 0, false, PHONE
		moving._draw = function(self)
			draws += 1
			AwardsScreen._draw(self)
		end
		moving._backdrop = { AbsoluteSize = PHONE, AbsolutePosition = Vector2.zero, Enabled = false }
		moving.gui = setmetatable({ AbsolutePosition = Vector2.zero, Enabled = false }, {
			__index = function(_, key)
				if key == "AbsoluteSize" and not told then
					told = true
					moving:_moved() -- the first reading can fire the event on the spot
				end
				return if key == "AbsoluteSize" then size else nil
			end,
		})
		moving:show(AwardsPreview.summary("full", ME, "Me"), ME, 0)
		expect(draws).toBe(1)
		moving:_moved() -- or it comes a moment later, with nothing new to say
		expect(draws).toBe(1)
		size = Vector2.new(800, 360)
		moving:_moved() -- right after opening: the first layout, drawn at once
		expect(draws).toBe(2)
		moving._openedAt -= 1
		size = PHONE
		moving:_moved()
		moving:_moved()
		expect(draws).toBe(2)
		task.wait(0.2)
		expect(draws).toBe(3)
		moving:hide()
	end)

	it("closes itself when the awards end, not a moment into the map vote", function()
		screen:show(AwardsPreview.summary("full", ME, "Me"), ME, Workspace:GetServerTimeNow() + 0.3)
		expect(screen.gui.Enabled).toBe(true)
		task.wait(0.42)
		expect(screen.gui.Enabled).toBe(false)
		expect((parent:FindFirstChild("AwardsBackdrop") :: ScreenGui).Enabled).toBe(false)
	end)

	it("stays under the main menu, whose two layers start at 20", function()
		expect(screen.gui.DisplayOrder).toBeLessThan(20)
		expect((parent:FindFirstChild("AwardsBackdrop") :: ScreenGui).DisplayOrder).toBeLessThan(
			screen.gui.DisplayOrder
		)
	end)

	it("stops the reveal when it is closed half way", function()
		local moving = AwardsScreen.new(parent, false)
		local endsAt = Workspace:GetServerTimeNow() + AwardRules.SHOW_SECONDS
		moving:show(AwardsPreview.summary("full", ME, "Me"), ME, endsAt)
		local body = moving._body
		expect(#body:GetChildren()).toBeGreaterThan(0)
		moving:hide()
		task.wait(0.1)
		expect(#body:GetChildren()).toBe(0)
	end)

	it("stays shut once the awards are over", function()
		screen:show(AwardsPreview.summary("full", ME, "Me"), ME, Workspace:GetServerTimeNow() - 0.1)
		expect(screen.gui.Enabled).toBe(false)
	end)

	it("lists every picture it can show, to load them before it opens", function()
		local parts, images = AwardsScreen.Parts, AwardsScreen.Images
		local tray, crown = parts.Tray, images.Mvp
		parts.Tray, images.Mvp = "rbxassetid://1", "rbxassetid://2"
		local seen: { [string]: boolean } = {}
		for _, object in screen:pictures() do
			seen[(object :: ImageLabel).Image] = true
		end
		parts.Tray, images.Mvp = tray, crown
		expect(seen["rbxassetid://1"]).toBe(true)
		expect(seen["rbxassetid://2"]).toBe(true)
		expect(seen["rbxassetid://81492679456127"]).toBe(true) -- the cafeteria behind them
		expect(seen[""]).toBeNil() -- not uploaded yet
	end)

	it("closes both layers", function()
		show("full")
		expect(screen.gui.Enabled).toBe(true)
		screen:hide()
		expect(screen.gui.Enabled).toBe(false)
		expect((parent:FindFirstChild("AwardsBackdrop") :: ScreenGui).Enabled).toBe(false)
	end)
end)
