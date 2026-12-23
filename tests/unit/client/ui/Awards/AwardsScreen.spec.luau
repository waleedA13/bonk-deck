--!strict
-- The awards screen (#25, "Order Up"): what it writes on the trays and signs for one match summary.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local Workspace = game:GetService("Workspace")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Awards = StarterPlayer.StarterPlayerScripts.Client.ui.Awards
local AwardRules = require(Awards.AwardRules)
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
		expect(text("Packs")).toBe("🎴 +1")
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

	-- A moving show on a phone, held at a moment of its timeline.
	local function open(scenario: string): (AwardsScreen.AwardsScreen, (seconds: number) -> ())
		local moving = AwardsScreen.new(parent, false)
		moving:show(AwardsPreview.summary(scenario, ME, "Me"), ME, 0)
		return moving, function(seconds)
			moving._openedAt = os.clock() - seconds
			moving:_place()
		end
	end

	local function find(from: Instance, name: string): any
		return from:FindFirstChild(name, true)
	end

	it("shows a phone the awards big in two groups, the player's own in the middle of the last", function()
		local moving, at = open("full")
		local first, second, belt = find(moving.gui, "Group1"), find(moving.gui, "Group2"), find(moving.gui, "Belt")
		at(1.8)
		expect(first.Position.X.Offset).toBe(0)
		expect(math.abs(second.Position.X.Offset)).toBeGreaterThanOrEqual(480) -- a whole screen away
		expect(belt.Visible).toBe(false)
		at(3)
		expect(math.abs(first.Position.X.Offset)).toBeGreaterThanOrEqual(480)
		expect(second.Position.X.Offset).toBe(0)
		local mine = second:FindFirstChild("CardGoblin")
		expect(mine.Position.X.Offset).toBeCloseTo(240, 0)
		expect(text("Award", mine)).toBe("Card Goblin")
		expect(text("Number", mine)).toBe("7")
		at(4)
		expect(second.Visible).toBe(false)
		expect(belt.Visible).toBe(true)
		expect(#belt:GetChildren()).toBe(6)
		moving:hide()
	end)

	it("brings one to three awards as one group", function()
		local moving, at = open("fewAwards")
		at(1.8)
		expect(#find(moving.gui, "Group1"):GetChildren()).toBe(3)
		expect(find(moving.gui, "Group2")).toBeNil()
		moving:hide()
	end)

	it("counts a big tray's number up as it lands", function()
		local moving, at = open("full")
		local mine = find(moving.gui, "Group2"):FindFirstChild("CardGoblin")
		at(AwardsMotion.SECOND)
		expect(text("Number", mine)).toBe("0")
		at(AwardsMotion.SECOND + 0.4)
		expect(text("Number", mine)).toBe("7")
		moving:hide()
	end)

	it("pays the rewards one after the other", function()
		local moving, at = open("levelUp")
		at(4)
		expect(text("Level", moving.gui)).toBe("Lv 4")
		expect(text("BrainCells", moving.gui)).toBe("🧠 +0")
		expect(find(moving.gui, "Packs").Visible).toBe(false)
		at(5.2)
		expect(text("Level", moving.gui)).toBe("Lv 5!")
		expect(text("BrainCells", moving.gui)).toBe("🧠 +35")
		expect(find(moving.gui, "Packs").Visible).toBe(true)
		expect(find(moving.gui, "Fill").Size.X.Scale).toBeCloseTo(40 / 500, 2)
		moving:hide()
	end)

	it("ends on the very picture a late player sees", function()
		for _, scenario in { "full", "fewAwards", "levelUp", "noAwards", "noReward" } do
			local moving, at = open(scenario)
			for step = 0, 120 do -- every moment on the way, so nothing is left where it should not be
				at(step / 20)
			end
			show(scenario)
			local function pieces(from: Instance): { any }
				local list = {}
				for _, child in from:GetChildren() do
					if child:IsA("GuiObject") and child.Visible then -- the groups are gone from the watched one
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
					expect(twin.Rotation).toBe(piece.Rotation)
					if piece:IsA("TextLabel") then
						expect(twin.Text).toBe(piece.Text)
					end
					same(piece, twin)
				end
			end
			same(find(screen.gui, "Body"), find(moving.gui, "Body"))
			moving:hide()
			screen:hide()
		end
	end)

	it("turns a trophy's pictures in its own time, and never under Reduced Motion", function()
		AwardsScreen.Images.CardGoblin = "rbxassetid://1"
		local moving, at = open("full")
		AwardsScreen.Images.CardGoblin = ""
		local picture = find(find(moving.gui, "Group2"):FindFirstChild("CardGoblin"), "Art") :: ImageLabel
		at(2)
		expect(picture.ImageRectOffset).toEqual(Vector2.zero)
		at(AwardsMotion.SECOND + 5.5 / 12)
		expect(picture.ImageRectOffset).toEqual(Vector2.new(256, 256)) -- the sixth
		moving:hide()

		AwardsScreen.Images.CardGoblin = "rbxassetid://1"
		screen:show(AwardsPreview.summary("full", ME, "Me"), ME, 0)
		AwardsScreen.Images.CardGoblin = ""
		screen._openedAt = os.clock() - AwardsMotion.SECOND - 5.5 / 12
		screen:_place()
		picture = find(find(screen.gui, "Group2"):FindFirstChild("CardGoblin"), "Art") :: ImageLabel
		expect(picture.ImageRectOffset).toEqual(Vector2.zero)
		expect(find(screen.gui, "Group2").Position.X.Offset).toBe(0)
	end)

	it("runs by itself, and goes on from the same moment when the screen changes size", function()
		local moving = open("full")
		task.wait(0.5)
		local winner = find(moving.gui, "Winner")
		local came = os.clock() - moving._openedAt
		expect(came).toBeGreaterThan(0.44)
		expect(winner.Rotation).toBeCloseTo(0, 1) -- risen
		moving:_draw()
		expect(find(moving.gui, "Winner").Rotation).toBeCloseTo(0, 1) -- not back under the counter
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
		local body = moving.gui:FindFirstChild("Body") :: Instance
		expect(#body:GetChildren()).toBeGreaterThan(0)
		moving:hide()
		task.wait(0.1)
		expect(#body:GetChildren()).toBe(0)
	end)

	it("stays shut once the awards are over", function()
		screen:show(AwardsPreview.summary("full", ME, "Me"), ME, Workspace:GetServerTimeNow() - 0.1)
		expect(screen.gui.Enabled).toBe(false)
	end)

	it("closes both layers", function()
		show("full")
		expect(screen.gui.Enabled).toBe(true)
		screen:hide()
		expect(screen.gui.Enabled).toBe(false)
		expect((parent:FindFirstChild("AwardsBackdrop") :: ScreenGui).Enabled).toBe(false)
	end)
end)
