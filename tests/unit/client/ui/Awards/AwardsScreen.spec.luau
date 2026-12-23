--!strict
-- The awards screen (#25, "Order Up"): what it writes on the trays and signs for one match summary.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local Workspace = game:GetService("Workspace")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Awards = StarterPlayer.StarterPlayerScripts.Client.ui.Awards
local AwardRules = require(Awards.AwardRules)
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
		bot:SetAttribute("BotId", -1)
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

	it("ends the reveal with every tray on the belt and the XP bar filled", function()
		local moving = AwardsScreen.new(parent, false)
		local endsAt = Workspace:GetServerTimeNow() + AwardRules.SHOW_SECONDS
		moving:show(AwardsPreview.summary("fewAwards", ME, "Me"), ME, endsAt)
		local body = moving.gui:FindFirstChild("Body") :: Instance
		local trays = (body:FindFirstChild("Belt") :: Instance):GetChildren() :: { any }
		local fill = body:FindFirstChild("Fill", true) :: Frame
		expect(#trays).toBe(3)
		expect(trays[3].Visible).toBe(false)
		local deadline = os.clock() + 5 -- the bar fills last
		while fill.Size.X.Scale < 0.619 and os.clock() < deadline do
			task.wait()
		end
		expect(fill.Size.X.Scale).toBeCloseTo(310 / 500, 2)
		for _, tray in trays do
			expect(tray.Visible).toBe(true)
			expect(body:FindFirstChild(tray.Name)).toBeNil() -- shown alone first on a phone, and gone again
		end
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
		task.wait(0.7) -- past the next tray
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
