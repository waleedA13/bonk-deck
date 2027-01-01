--!strict
-- The awards screen (#25, "Winning Hand"): what it writes on the cards and signs for one match summary.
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
local WinCrown = require(Awards.WinCrown)
local CalloutRules = require(Awards.Parent.Callouts.CalloutRules)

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

	it("puts six whole 20-letter names on the cards", function()
		show("longNames")
		local cards = screen.gui:FindFirstChild("Cards", true) :: Instance
		local seen = {}
		for _, card in cards:GetChildren() do
			local name = string.gsub(text("Player", card), "\n", "")
			expect(#name).toBe(20)
			seen[name] = true
		end
		local count = 0
		for _ in seen do
			count += 1
		end
		expect(count).toBe(6)
	end)

	it("says YOU on the local player's card, and what it is for", function()
		show("full")
		local card = screen.gui:FindFirstChild("CardGoblin", true) :: Instance
		expect(text("Player", card)).toBe("YOU")
		expect(text("Number", card)).toBe("7")
		expect(text("Word", card)).toBe("cards")
		expect((string.gsub(text("Award", card), "\n", " "))).toBe("Card Goblin")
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

	local function button(name: string): any
		return screen.gui:FindFirstChild(name, true)
	end

	it("shows OPEN PACK only while a pack waits, with how many", function()
		show("full")
		expect(button("OpenPack").Visible).toBe(false)
		screen:setPacks(3) -- the count came after the screen opened
		expect(button("OpenPack").Visible).toBe(true)
		expect(text("Count", button("OpenPack"))).toBe("3")
		screen:setPacks(120)
		expect(text("Count", button("OpenPack"))).toBe("99")
		screen:setPacks(0)
		expect(button("OpenPack").Visible).toBe(false)
	end)

	it("says how far the next level and its pack are", function()
		show("full")
		expect(text("ToGo")).toBe("190 XP to go") -- 310 of 500
		expect(text("Level")).toBe("Lv 4")
		expect(text("NextLevel")).toBe("Lv 5")
	end)

	it("says why a match paid nothing, and still offers a waiting pack", function()
		show("noReward")
		expect(text("NoReward")).toBe("No XP this time")
		expect(screen.gui:FindFirstChild("Why", true)).toBeNil() -- two players fought: no reason is sure
		show("alone")
		expect(text("Why")).toBe("Play with 1 more real player to earn it")
		show("idle")
		expect(text("Why")).toBe("Join the fight to earn it")
		screen:setPacks(1)
		expect(button("OpenPack").Visible).toBe(true)
		expect(screen.gui:FindFirstChild("XpBar", true)).toBeNil()
	end)

	it("stays open and says YOU'RE IN! after PLAY AGAIN, until the next show", function()
		show("full")
		expect(text("Words", button("Play"))).toBe("PLAY AGAIN")
		expect(text("Under", button("Play"))).toBe("Joining automatically")
		local before = button("Play").BackgroundColor3
		screen:again()
		expect(screen.gui.Enabled).toBe(true)
		expect(text("Words", button("Play"))).toBe("YOU'RE IN!")
		expect(button("Play").BackgroundColor3).never.toEqual(before)
		expect(button("Play"):FindFirstChild("Under", true)).toBeNil()
		screen:setPacks(1) -- draws everything again
		expect(text("Words", button("Play"))).toBe("YOU'RE IN!")
		show("full")
		expect(text("Words", button("Play"))).toBe("PLAY AGAIN")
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

	it("stands a silent copy of the winner on the big card", function()
		local head = standBot("Head")
		Instance.new("Sound").Parent = head
		show("botWinner")
		local view = screen.gui:FindFirstChild("View", true) :: ViewportFrame
		expect(view:FindFirstChildOfClass("Model")).never.toBeNil()
		expect(view.CurrentCamera).never.toBeNil()
		expect(view:FindFirstChildWhichIsA("Sound", true)).toBeNil()
		expect(head:FindFirstChildOfClass("Sound")).never.toBeNil() -- the real one keeps its own
	end)

	-- Where a part's top (1) or bottom (-1) edge is in the picture: 0 at its top, 1 at its bottom.
	local function edgeOf(name: string, side: number): number
		local view = screen.gui:FindFirstChild("View", true) :: ViewportFrame
		local part = (view:FindFirstChildOfClass("Model") :: Model):FindFirstChild(name) :: BasePart
		local camera = view.CurrentCamera :: Camera
		local away = math.abs(camera.CFrame.Position.Z - part.Position.Z)
		local up = part.Position.Y + side * part.Size.Y / 2 - camera.CFrame.Position.Y
		return 0.5 - up / (2 * away * math.tan(math.rad(camera.FieldOfView / 2)))
	end

	it("shows the winner's whole body with room for the crown, whatever hat, wings or cape they wear", function()
		local head = standBot("Head")
		local bot = head.Parent :: Model
		head.Size = Vector3.one * 1.2
		head.Position = Vector3.new(0, 4.6, 0)
		local function add(name: string, size: Vector3, position: Vector3)
			local part = Instance.new("Part")
			part.Name, part.Size, part.Position, part.Anchored = name, size, position, true
			part.Parent = bot
		end
		add("UpperTorso", Vector3.new(2, 1.6, 1), Vector3.new(0, 3.2, 0))
		add("RightFoot", Vector3.new(1, 0.3, 1), Vector3.new(0.5, 0.15, 0))
		show("botWinner")
		local bare = edgeOf("Head", 1)
		expect(edgeOf("RightFoot", -1)).toBeGreaterThan(0.92) -- the toes reach lower, and the white edge
		expect(edgeOf("RightFoot", -1)).toBeLessThanOrEqual(1)
		expect(bare).toBeGreaterThan(0.1) -- the crown stands on it
		expect(bare).toBeLessThan(0.25)
		add("Hat", Vector3.new(1, 3, 1), Vector3.new(0, 6.7, 0))
		add("Wings", Vector3.new(8, 9, 3), Vector3.new(0, 4, 2))
		local chest = bot:FindFirstChild("UpperTorso") :: BasePart
		chest.Size, chest.Position = Vector3.new(2, 4.2, 2), Vector3.new(0, 1.4, 0.4) -- a cape is part of the chest
		show("botWinner")
		expect(edgeOf("Head", 1)).toBeCloseTo(bare, 3)
	end)

	it("cuts the winner out like a sticker: plain white copies behind them, on every side", function()
		local head = standBot("Head")
		Instance.new("Decal").Parent = head
		show("botWinner")
		local view = screen.gui:FindFirstChild("View", true) :: ViewportFrame
		local eye = (view.CurrentCamera :: Camera).CFrame.Position
		local winner = (view:FindFirstChildOfClass("Model") :: Model):FindFirstChild("Head") :: BasePart
		local count, middle = 0, Vector3.zero
		for _, model in view:GetChildren() do
			if model.Name == "Edge" then
				local part = model:FindFirstChild("Head") :: BasePart
				count += 1
				middle += part.Position
				expect(part.Color).toEqual(Color3.new(1, 1, 1))
				expect(part:FindFirstChildOfClass("Decal")).toBeNil()
				expect(part.Size.Y).toBeCloseTo(2 * winner.Size.Y, 2) -- twice as big, twice as far: the same size
				expect(math.abs(part.Position.Z - eye.Z)).toBeCloseTo(2 * math.abs(winner.Position.Z - eye.Z), 2)
			end
		end
		expect(count).toBeGreaterThanOrEqual(6)
		expect(middle.X / count - eye.X).toBeCloseTo(2 * (winner.Position.X - eye.X), 2)
		expect(winner:FindFirstChildOfClass("Decal")).never.toBeNil()
	end)

	it("puts the crown on the skull under a tall plume, and on top of a small tuft", function()
		local head = standBot("Head")
		head.Size = Vector3.one * 1.2
		show("botWinner")
		local bare = edgeOf("Head", 1)
		local plume = Instance.new("Attachment")
		plume.Name = "PlumeRigAttachment"
		plume.Position = Vector3.new(0, 0.4, 0)
		plume.Parent = head
		show("botWinner")
		expect(edgeOf("Head", 1)).toBeCloseTo(bare, 3)
		plume.Position = Vector3.new(0, 0.1, 0)
		show("botWinner")
		expect(edgeOf("Head", 1)).toBeLessThan(bare - 0.03) -- the plume goes up behind the crown
	end)

	it("shows a winner who already left as a round picture", function()
		show("full")
		local portrait = screen.gui:FindFirstChild("Portrait", true) :: any
		expect(portrait.Size.X.Offset).toBe(portrait.Size.Y.Offset)
		for _, piece in { portrait, portrait:FindFirstChild("Art", true) :: Instance } do
			expect((piece:FindFirstChildOfClass("UICorner") :: UICorner).CornerRadius.Scale).toBeGreaterThanOrEqual(0.5)
		end
	end)

	it("sets the crown on the winner's head, as wide as that head", function()
		local head = standBot("Head")
		head.Size = Vector3.one * 1.2
		show("botWinner")
		local small = screen.gui:FindFirstChild("Crown", true) :: GuiObject
		local before = small.Size.Y.Scale
		local foot = Instance.new("Part")
		foot.Name, foot.Size, foot.Position, foot.Anchored = "LeftFoot", Vector3.one, Vector3.new(0, -12, 0), true
		foot.Parent = head.Parent -- a taller body in the same picture: a smaller head
		show("botWinner")
		expect((screen.gui:FindFirstChild("Crown", true) :: GuiObject).Size.Y.Scale).toBeLessThan(0.6 * before)
	end)

	it("has an uploaded picture of its own for every part, every award and the winner", function()
		local seen = {}
		for _, images in { AwardsScreen.Images, AwardsScreen.Parts :: { [string]: string } } do
			for _, image in images do
				expect(image).toMatch("^rbxassetid://%d+$")
				expect(seen[image]).toBeNil()
				seen[image] = true
			end
		end
		show("full")
		for _, card in (screen.gui:FindFirstChild("Cards", true) :: Instance):GetChildren() do
			local picture = card:FindFirstChild("Art", true) :: ImageLabel
			expect(picture.Image).toBe(AwardsScreen.Images[card.Name])
		end
	end)

	it("gives each of the six cards its own stand-in when a trophy has no picture", function()
		local real = table.clone(AwardsScreen.Images)
		for id in real do
			AwardsScreen.Images[id] = ""
		end
		show("full")
		for id, image in real do
			AwardsScreen.Images[id] = image
		end
		local seen = {}
		for _, card in (screen.gui:FindFirstChild("Cards", true) :: Instance):GetChildren() do
			local icon = text("Art", card)
			expect(icon).never.toBe("")
			expect(seen[icon]).toBeNil()
			seen[icon] = true
		end
	end)

	it("shows only the calm pose of a trophy's sheet under Reduced Motion", function()
		show("full")
		local card = screen.gui:FindFirstChild("CardGoblin", true) :: Instance
		local picture = card:FindFirstChild("Art", true) :: ImageLabel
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
		moving:setPacks(if scenario == "levelUp" then 1 else 0) -- the pack that level brought
		moving:show(AwardsPreview.summary(scenario, ME, "Me"), ME, 0)
		return moving, function(seconds)
			moving._openedAt = os.clock() - seconds
			moving:_place()
		end, body
	end

	local OWN = AwardsMotion.deals(6, 3)[3] -- when the local player's card takes off in the "full" show

	local function find(from: Instance, name: string): any
		return from:FindFirstChild(name, true)
	end

	it("keeps every word on its card", function()
		for _, size in { PHONE, Vector2.new(1024, 550), Vector2.new(1024, 710), Vector2.new(1920, 1022) } do
			for _, scenario in { "full", "longNames" } do
				local moving, at, body = open(scenario, true, size)
				at(6)
				for _, card in find(body, "Cards"):GetChildren() do
					for _, name in { "Number", "Word", "Player", "Award" } do
						local label, em = find(card, name), 0
						for _, line in string.split(label.Text, "\n") do
							em = math.max(em, AwardsLayout.em(line))
						end
						expect(em * label.TextSize).toBeLessThanOrEqual(card.Size.X.Offset - 4)
						expect(label.TextSize).toBeGreaterThanOrEqual(UiStyle.MinText)
					end
				end
				moving:hide()
			end
		end
	end)

	it("keeps the winner's two numbers readable on a small phone, with twenty knockouts too", function()
		local moving: any, _, body = open("full", true, Vector2.new(640, 302))
		moving._summary.players[1].knockouts = 20
		moving:_draw()
		for _, name in { "RoundWins", "Knockouts" } do
			local sign, wide = find(body, name), 0
			for _, part in { "Number", "Word" } do
				local label = find(sign, part)
				wide += AwardsLayout.em(label.Text) * label.TextSize
				expect(label.TextSize).toBeGreaterThanOrEqual(UiStyle.MinText)
			end
			expect(wide).toBeLessThan(sign.Size.X.Offset - 4)
		end
		moving:hide()
	end)

	it("writes every award's name in one size", function()
		for _, size in { PHONE, Vector2.new(1920, 1022) } do
			local moving, _, body = open("full", true, size)
			local first: number? = nil
			for _, card in find(body, "Cards"):GetChildren() do
				first = first or find(card, "Award").TextSize
				expect(find(card, "Award").TextSize).toBe(first)
			end
			moving:hide()
		end
	end)

	it("deals the cards out from the bottom middle, the player's own last, on phone and PC alike", function()
		for _, size in { PHONE, Vector2.new(1366, 710) } do
			local moving, at, body = open("full", false, size)
			local cards = find(body, "Cards")
			local mine = cards:FindFirstChild("CardGoblin")
			at(AwardsMotion.DEAL - 0.01)
			for _, card in cards:GetChildren() do
				expect(card.Visible).toBe(false)
			end
			at(AwardsMotion.DEAL + 0.02)
			local flying = 0
			for _, card in cards:GetChildren() do
				if card.Visible then
					flying += 1
					expect(card.Position.Y.Offset).toBeGreaterThan(0.75 * size.Y)
				end
			end
			expect(flying).toBe(1)
			at(OWN - 0.01)
			expect(mine.Visible).toBe(false)
			at(OWN + AwardsMotion.DEAL_SECONDS)
			expect(#cards:GetChildren()).toBe(6)
			for _, card in cards:GetChildren() do
				expect(card.Visible).toBe(true)
				expect(card.Position.Y.Offset).toBeLessThan(0.75 * size.Y)
				expect(math.abs(card.Rotation)).toBeGreaterThan(0.5)
			end
			expect(mine.ZIndex).toBeGreaterThan(cards:FindFirstChild("BonkMachine").ZIndex)
			moving:hide()
		end
	end)

	it("counts each number up as its card lands", function()
		local moving, at, body = open("full")
		local mine = find(body, "CardGoblin")
		at(OWN + AwardsMotion.DEAL_SECONDS)
		expect(text("Number", mine)).toBe("0")
		at(OWN + AwardsMotion.DEAL_SECONDS + AwardsMotion.COUNT_SECONDS + 0.05)
		expect(text("Number", mine)).toBe("7")
		moving:hide()
	end)

	it("grows every piece from its middle, so no number jumps sideways as it lands", function()
		local moving, at, body = open("levelUp")
		at(3)
		for _, scale in body:GetDescendants() do
			if scale:IsA("UIScale") then
				local piece = scale.Parent :: GuiObject
				expect(`{piece.Name} {piece.AnchorPoint}`).toBe(`{piece.Name} {Vector2.new(0.5, 0.5)}`)
			end
		end
		moving:hide()
	end)

	it("fills the round picture with the robot of a bot whose body is gone, on a big screen too", function()
		standBot("Torso")
		local moving, at, body = open("botWinner", true, Vector2.new(1920, 1022))
		at(6)
		local portrait = body:FindFirstChild("Portrait", true) :: any
		local robot = portrait:FindFirstChild("Art", true) :: any
		expect(portrait.Size.Y.Offset * robot.Size.Y.Scale).toBeLessThanOrEqual(100) -- scaled text stops growing there
		expect(robot.Size.Y.Scale * robot:FindFirstChildOfClass("UIScale").Scale).toBeGreaterThan(0.6)
		moving:hide()
	end)

	it("shows a big dark crown nobody wears when nobody won", function()
		local moving, at, body = open("noAwards")
		at(4)
		expect(find(body, "Crown")).toBeNil()
		local shadow = find(body, "NobodysCrown")
		expect(shadow.Image).toBe(AwardsScreen.Images.Mvp)
		expect(shadow.ImageColor3).toEqual(UiStyle.Colors.Ink)
		expect(shadow.Size.Y.Scale).toBeGreaterThan(0.4)
		moving:hide()
	end)

	it("keeps the crown over a bare head and off its eyes, however the winner cheers", function()
		local head = standBot("Head")
		head.Size, head.Position = Vector3.one * 1.2, Vector3.new(0, 5, 0)
		local bot = head.Parent :: Model
		local before = head
		for _, one in
			{
				{ "UpperTorso", 3.6, "Neck", 4.4 },
				{ "LowerTorso", 2.6, "Waist", 2.8 },
				{ "HumanoidRootPart", 3, "Root", 2.6 },
			} :: { { any } }
		do
			local part = Instance.new("Part")
			part.Name, part.Size, part.Anchored = one[1], Vector3.new(2, 1.6, 1), true
			part.Position = Vector3.new(0, one[2], 0)
			part.Parent = bot
			local joint = Instance.new("Motor6D")
			joint.Name, joint.Part0, joint.Part1 = one[3], part, before
			joint.C0 = CFrame.new(0, one[4] - part.Position.Y, 0)
			joint.C1 = CFrame.new(0, one[4] - before.Position.Y, 0)
			joint.Parent = part
			before = part
		end
		local moving, at, body = open("botWinner")
		local view = find(body, "View")
		local camera = view.CurrentCamera :: Camera
		local copy = find(view:FindFirstChildOfClass("Model"), "Head") :: BasePart
		local crown = find(body, "Crown")
		local hero = find(body, "Hero").Size
		local w, h = hero.X.Offset, hero.Y.Offset
		-- a point of the head in the picture, in px
		local function seen(at_: Vector3): Vector2
			local p = camera.CFrame:PointToObjectSpace(copy.CFrame * at_)
			local px = h / 2 / math.tan(math.rad(camera.FieldOfView / 2)) / -p.Z
			return Vector2.new(w / 2 + p.X * px, h / 2 - p.Y * px)
		end
		for t = AwardsMotion.HIT + 0.5, 5.4, 0.1 do
			at(t)
			local turn, size = math.rad(crown.Rotation), crown.Size.Y.Scale * h
			local down = Vector2.new(-math.sin(turn), math.cos(turn))
			local middle = Vector2.new(
				crown.Position.X.Scale * w,
				crown.Position.Y.Scale * h + (0.5 - crown.AnchorPoint.Y) * size -- it turns round its middle
			)
			local band = middle + down * size * (0.5 - 0.117) -- the picture is clear under the band
			for _, x in { -0.18, 0.18 } do
				local eye = seen(Vector3.new(x, 0.17, -0.6))
				expect((eye - band):Dot(down) / size).toBeGreaterThan(0)
			end
			local top = seen(Vector3.new(0, 0.6, 0))
			expect(math.abs((top - band):Dot(Vector2.new(down.Y, -down.X))) / size).toBeLessThan(0.07)
		end
		moving:hide()
	end)

	it("has no crown to feel when nobody won", function()
		local moving, at = open("noAwards")
		at(AwardsMotion.HIT - 0.01)
		local before = moving._burst.Size.X.Offset
		at(AwardsMotion.HIT)
		expect(moving._burst.Size.X.Offset).toBeLessThanOrEqual(before)
		expect(moving._burst.Position.X.Offset).toBe(0)
		moving:hide()
	end)

	it("rolls up over the fight, folds and sweeps the hand off, and drops out whole", function()
		local moving, at, body = open("full")
		local under, root = moving._under, moving._root
		local function leave(left: number)
			moving._endsAt = Workspace:GetServerTimeNow() + left
			moving:_place()
		end
		at(0)
		expect(under.Position.Y.Offset).toBeGreaterThanOrEqual(PHONE.Y)
		expect(root.Position).toEqual(under.Position)
		expect(moving:settled()).toBe(false) -- a gamepad gets its button once the bar is there
		at(4)
		expect(under.Position.Y.Offset).toBe(0)
		expect(moving:settled()).toBe(true)
		local dropped = 0
		(moving :: any)._dropFocus = function()
			dropped += 1
		end
		leave(1)
		expect(moving:hides()).toBe(true)
		leave(AwardsMotion.EXIT_SECONDS) -- a moment before the wall goes, for a controller that looks 5 times a second
		expect(moving:hides()).toBe(false)
		expect(moving:settled()).toBe(true)
		expect(dropped).toBe(0)
		local cards = find(body, "Cards")
		local function spread(): number
			local low, high = math.huge, -math.huge
			for _, card in cards:GetChildren() do
				low, high = math.min(low, card.Position.X.Offset), math.max(high, card.Position.X.Offset)
			end
			return high - low
		end
		local open_ = spread()
		leave(AwardsMotion.EXIT_SECONDS - 0.17)
		expect(spread()).toBeLessThan(0.6 * open_) -- one hand of cards
		leave(0.17) -- everything but the wall and the bar has gone
		for _, card in cards:GetChildren() do
			expect(card.Position.X.Offset - card.Size.X.Offset / 2).toBeGreaterThanOrEqual(PHONE.X)
		end
		expect(find(body, "Signs").Position.Y.Offset).toBeLessThanOrEqual(-0.4 * PHONE.Y)
		expect(under.Position.Y.Offset).toBeLessThan(0.25 * PHONE.Y) -- on its way: no empty wall
		expect(moving:settled()).toBe(false)
		expect(dropped).toBe(1) -- lets go of it before the button is off the screen
		leave(0) -- its last moment
		expect(under.Position.Y.Offset).toBeGreaterThanOrEqual(PHONE.Y)
		expect(root.Position).toEqual(under.Position)
		moving:hide()
	end)

	it("takes no press before the crown lands: that tap was meant for the fight", function()
		local moving, at = open("levelUp")
		local opened = 0
		moving.openPack = function()
			opened += 1
		end
		local clicks = 0
		moving.play = function(name)
			clicks += if name == "MenuPress" then 1 else 0
		end
		at(0.3)
		moving:again()
		moving:open()
		expect(text("Words", moving._play)).toBe("PLAY AGAIN")
		expect(opened).toBe(0)
		expect(clicks).toBe(0)
		at(AwardsMotion.HIT + 0.1)
		moving:again()
		moving:again() -- in already
		moving:open()
		expect(clicks).toBe(1) -- PLAY AGAIN's; the pack machine has its own button sound
		expect(text("Words", moving._play)).toBe("YOU'RE IN!")
		expect(opened).toBe(1)
		moving:hide()
	end)

	it("keeps the bar's words readable and off each other, down to the smallest phone", function()
		for _, size in
			{
				Vector2.new(568, 262),
				Vector2.new(640, 302),
				Vector2.new(705, 280),
				Vector2.new(1024, 710),
				Vector2.new(1920, 1022),
			}
		do
			for case = 0, 3 do -- a pack waits or not, a streak bonus or none
				local packs = case % 2
				local moving, at, body = open("full", true, size)
				local summary = AwardsPreview.summary("full", ME, "Me")
				local reward: any = table.clone(summary.reward :: any)
				reward.xp, reward.brainCells, reward.streakBonus = 100, 50, 10 * (case // 2) -- the most a match pays
				reward.level, reward.levelXp, reward.xpToNext = 12, 100, 1300
				summary.reward = reward
				moving:show(summary, ME, 0)
				moving:setPacks(packs)
				at(6)
				local strip = find(body, "Rewards")
				for _, line in
					{ { "Xp", "Brain", "BrainCells", "ToGo", "Next" }, { "Level", "XpBar", "NextLevel", "Next" } }
				do
					local from = 0
					for _, name in line do
						local piece = find(strip, name)
						local left = piece.Position.X.Offset - piece.AnchorPoint.X * piece.Size.X.Offset
						expect(left).toBeGreaterThanOrEqual(from - 1)
						from = left + piece.Size.X.Offset
						if piece:IsA("TextLabel") then
							expect(piece.TextSize).toBeGreaterThanOrEqual(UiStyle.MinText)
							expect(AwardsLayout.em(piece.Text) * piece.TextSize).toBeLessThanOrEqual(
								piece.Size.X.Offset + 1
							)
						end
					end
					expect(from).toBeLessThanOrEqual(strip.Size.X.Offset + 1)
				end
				expect(find(strip, "XpBar").Size.X.Offset).toBeGreaterThan(100)
				for _, key in { moving._play, moving._pack } do
					for _, label in find(key, "Face"):GetDescendants() do
						if label:IsA("TextLabel") and key.Visible then
							local wide = 0
							for _, row in string.split(label.Text, "\n") do
								wide = math.max(wide, AwardsLayout.em(row) * label.TextSize)
							end
							expect(label.TextSize).toBeGreaterThanOrEqual(UiStyle.MinText)
							expect(wide).toBeLessThanOrEqual(key.Size.X.Offset - 8)
						end
					end
				end
				moving:hide()
			end
		end
	end)

	it("fits the reason for no XP on the smallest phone, beside a waiting pack", function()
		for _, scenario in { "alone", "idle" } do
			local moving, _, body = open(scenario, true, Vector2.new(568, 262))
			moving:setPacks(1)
			local why = find(body, "Why")
			expect(why.TextSize).toBeGreaterThanOrEqual(UiStyle.MinText)
			expect(AwardsLayout.em(why.Text) * why.TextSize).toBeLessThanOrEqual(find(body, "Rewards").Size.X.Offset)
			moving:hide()
		end
	end)

	it("gives the player's own card the white rim and every other one its award's colour, at any size", function()
		local parts = AwardsScreen.Parts
		local rim, mineRim = parts.Rim, parts.MyRim
		parts.Rim, parts.MyRim = "rbxassetid://1", "rbxassetid://2"
		local moving, at, body = open("full")
		parts.Rim, parts.MyRim = rim, mineRim
		at(4)
		local seen: { [string]: boolean } = {}
		for _, card in find(body, "Cards"):GetChildren() do
			local own, edge = card.Name == "CardGoblin", find(card, "Rim")
			expect(edge.Image).toBe(if own then "rbxassetid://2" else "rbxassetid://1")
			expect(math.abs(edge.SliceScale * 512 - card.Size.Y.Offset)).toBeLessThanOrEqual(1) -- its corners shrink with it
			local field = find(card, "Field").ImageColor3:ToHex()
			expect(edge.ImageColor3:ToHex()).toBe(if own then "ffffff" else field)
			expect(seen[field]).toBeNil()
			seen[field] = true
		end
		moving:hide()
	end)

	it("runs the footer from edge to edge and to the very bottom, notch and home bar included", function()
		local moving = AwardsScreen.new(parent, true)
		local body = moving._body
		local size = { AbsoluteSize = Vector2.new(705, 280), AbsolutePosition = Vector2.new(35, 58), Enabled = false }
		moving.gui = size :: any
		moving._backdrop = { AbsoluteSize = Vector2.new(740, 360), AbsolutePosition = Vector2.zero } :: any
		moving:show(AwardsPreview.summary("full", ME, "Me"), ME, 0)
		local footer = find(body, "Footer")
		expect(footer.Position.X.Offset).toBeLessThanOrEqual(-35)
		expect(footer.Position.X.Offset + footer.Size.X.Offset).toBeGreaterThanOrEqual(705)
		expect(footer.Position.Y.Offset + footer.Size.Y.Offset).toBeGreaterThanOrEqual(360 - 58)
		moving:hide()
	end)

	it("lets the title grow on a big screen, where text stops growing at 100", function()
		local moving, _, body = open("youWin", false, Vector2.new(2560, 1382))
		local label = find(body, "Title")
		expect(label.TextSize).toBeLessThanOrEqual(100)
		expect(label.TextSize * label.UIScale.Scale).toBeGreaterThan(130)
		moving:hide()
	end)

	it("shows as many cards as there are awards", function()
		local moving, _, body = open("fewAwards")
		expect(#find(body, "Cards"):GetChildren()).toBe(3)
		moving:hide()
		moving:show(AwardsPreview.summary("noAwards", ME, "Me"), ME, 0)
		expect(#find(body, "Cards"):GetChildren()).toBe(0)
		moving:hide()
	end)

	it("keeps the crown out of sight until it falls", function()
		local moving, at, body = open("full")
		at(0.1) -- the screen is still rolling up, and what waits above it would show over the fight
		expect(find(body, "Crown").Visible).toBe(false)
		at(AwardsMotion.HIT)
		expect(find(body, "Crown").Visible).toBe(true)
		local landed = find(body, "Crown").Position.Y.Scale
		at(AwardsMotion.HIT - 0.05)
		expect(find(body, "Crown").Position.Y.Scale).toBeLessThan(landed)
		moving:hide()
	end)

	-- The "full" show again, won by somebody whose own crown is this picture; the local player only watches.
	local function crowned(reduced: boolean?): (any, (seconds: number) -> (), any)
		local moving: any, at, body = open("full", reduced)
		moving.crownOf = function(id: number): string?
			return if id == 1 then "rbxassetid://1" else nil
		end
		moving:show(AwardsPreview.summary("full", ME, "Me"), ME, 0)
		return moving, at, body
	end

	it("puts the winner's own crown on their head, for everyone who watches", function()
		local moving, at, body = crowned()
		expect(find(body, "Crown").Image).toBe("rbxassetid://1")
		at(AwardsMotion.CROWN + 0.05)
		expect(find(body, "Crown").ImageRectOffset).toEqual(Vector2.new(256, 0)) -- still shut
		at(AwardsMotion.HIT + 0.2)
		expect(find(body, "Crown").ImageRectOffset).toEqual(Vector2.new(0, 256)) -- the mouse is out
		moving:hide()
	end)

	it("gives a winner without a crown of their own the free one", function()
		local moving, at, body = crowned()
		moving:show(AwardsPreview.summary("youWin", ME, "Me"), ME, 0)
		at(AwardsMotion.HIT)
		expect(find(body, "Crown").Image).toBe(AwardsScreen.Images.Mvp)
		expect(find(body, "Crown").ImageRectOffset).toEqual(Vector2.zero) -- it moves first with the cheer
		moving:hide()
	end)

	it("keeps the winner's own crown when they leave while the screen is up", function()
		local moving, _, body = crowned()
		moving.crownOf = function()
			return nil
		end
		moving:_draw() -- a turned phone, or a pack that was counted late
		expect(find(body, "Crown").Image).toBe("rbxassetid://1")
		moving:hide()
	end)

	it("shows the calm picture of the winner's own crown under Reduced Motion", function()
		local moving, at, body = crowned(true)
		expect(find(body, "Crown").Image).toBe("rbxassetid://1")
		for t = 0, 5 do
			at(t)
			expect(find(body, "Crown").Visible).toBe(true)
			expect(find(body, "Crown").ImageRectOffset).toEqual(Vector2.zero)
			expect(find(body, "Crown").ImageRectSize).toEqual(Vector2.new(256, 256))
		end
		moving:hide()
	end)

	it("draws the winner's own crown once from the start, so it isn't late when it falls", function()
		local moving, at, body = crowned()
		at(0)
		local early = false
		for _, object in body:GetDescendants() do
			if object:IsA("ImageLabel") and object.Image == "rbxassetid://1" and object.Name == "Early" then
				early = object.Visible
			end
		end
		expect(early).toBe(true)
		moving:hide()
	end)

	it("pays the rewards one after the other", function()
		local moving, at, body = open("levelUp")
		at(AwardsMotion.XP)
		expect(text("Level", body)).toBe("Lv 4")
		expect(text("NextLevel", body)).toBe("Lv 5")
		expect(text("BrainCells", body)).toBe("+0")
		expect(moving._pack.Visible).toBe(false) -- this match's own pack
		at(AwardsMotion.PACK + 0.3)
		expect(text("Level", body)).toBe("Lv 5!")
		expect(text("BrainCells", body)).toBe("+35")
		expect(text("NextLevel", body)).toBe("Lv 6")
		expect(text("ToGo", body)).toBe("460 XP to go")
		expect(moving._pack.Visible).toBe(true)
		expect(find(body, "Fill").Size.X.Scale).toBeCloseTo(40 / 500, 2)
		moving:hide()
	end)

	it("counts up to everything the match paid, the streak bonus included", function()
		local moving, at, body = open("full")
		moving:hide()
		local summary = AwardsPreview.summary("full", ME, "Me")
		local reward: any = table.clone(summary.reward :: any)
		reward.brainCells, reward.streakBonus = 50, 10
		summary.reward = reward
		moving:show(summary, ME, 0)
		at(AwardsMotion.DONE + 0.1)
		expect(text("BrainCells", body)).toBe("+60")
		moving:hide()
	end)

	it("says how much of it came from streaks once it is counted, on its own line (#315)", function()
		local moving, at, body = open("streak")
		at(AwardsMotion.BRAIN + 0.1)
		expect(find(body, "Streak").Visible).toBe(false)
		at(AwardsMotion.DONE + 0.1)
		expect(find(body, "Streak").Visible).toBe(true)
		expect(text("StreakWords", body)).toBe("Streak bonus")
		expect(text("StreakCells", body)).toBe("+6")
		expect(text("BrainCells", body)).toBe("+41")
		moving:hide()
	end)

	it("has no streak line without a streak", function()
		for _, bonus in { 0, -1 } do -- -1: a server without the field
			local moving, _, body = open("full")
			local summary = AwardsPreview.summary("full", ME, "Me")
			local reward: any = table.clone(summary.reward :: any)
			reward.streakBonus = if bonus < 0 then nil else bonus
			summary.reward = reward
			moving:show(summary, ME, 0)
			expect(body:FindFirstChild("Streak", true)).toBeNil()
			moving:hide()
		end
	end)

	it("gives the streak bonus a row between the numbers and the level, down to the smallest phone (#315)", function()
		for _, size in
			{ Vector2.new(568, 262), PHONE, Vector2.new(705, 280), Vector2.new(1024, 710), Vector2.new(1920, 1022) }
		do
			for _, packs in { 0, 1 } do
				local moving, _, body = open("streak", true, size)
				moving:setPacks(packs)
				local strip = find(body, "Rewards")
				local function box(name: string): (number, number, number, number) -- left, right, top, bottom
					local piece = find(strip, name)
					local at, by, from = piece.Position, piece.Size, piece.AnchorPoint
					local left = at.X.Offset - from.X * by.X.Offset
					local middle = at.Y.Scale * strip.Size.Y.Offset + at.Y.Offset + (0.5 - from.Y) * by.Y.Offset
					-- a label's box is 1.2 of its text; what is drawn of a letter with no tail is 0.75
					local tall = if piece:IsA("TextLabel") then 0.75 * piece.TextSize else by.Y.Offset
					return left, left + by.X.Offset, middle - tall / 2, middle + tall / 2
				end
				local left, right, top, bottom = box("Streak")
				expect(left).toBeGreaterThanOrEqual(0)
				expect(right).toBeLessThanOrEqual((box("Next")) + 1)
				local line = find(strip, "Streak")
				for _, name in { "Xp", "Brain", "BrainCells", "ToGo" } do
					local from, to, high, low = box(name)
					expect(high).toBeGreaterThanOrEqual(-1)
					for _, under in { "StreakWords", "StreakBadge" } do -- each piece, not the line's box: it has empty corners
						local piece = find(line, under)
						local at, by = piece.Position, piece.Size -- placed by its middle
						if math.abs(left + at.X.Offset - (from + to) / 2) < (by.X.Offset + to - from) / 2 then
							local above = if under == "StreakBadge"
								then top + 1 -- the points of its burst
								else top + at.Y.Offset - 0.75 * piece.TextSize / 2
							expect(low).toBeLessThanOrEqual(above)
						end
					end
				end
				for _, name in { "Level", "XpBar", "NextLevel" } do
					local _, _, high, low = box(name)
					expect(high).toBeGreaterThanOrEqual(bottom - 1)
					expect(low).toBeLessThanOrEqual(strip.Size.Y.Offset + 1)
				end
				for _, name in { "StreakWords", "StreakCells" } do
					expect(find(strip, name).TextSize).toBeGreaterThanOrEqual(UiStyle.MinText)
				end
				moving:hide()
			end
		end
	end)

	it("flies the brains no higher over the cards with a streak line than without (#315)", function()
		local function highest(scenario: string): number
			local moving, at, body = open(scenario)
			local tall, top = find(body, "Rewards").Size.Y.Offset, math.huge
			for step = 0, 12 do
				at(AwardsMotion.BRAIN - 0.02 * step)
				for _, one in find(body, "Rewards"):GetChildren() do
					if one.Name == "Flying" and one.Visible then
						top = math.min(top, one.Position.Y.Scale * tall + one.Position.Y.Offset)
					end
				end
			end
			moving:hide()
			return top
		end
		local usual = highest("full")
		expect(usual).toBeLessThan(math.huge)
		expect(highest("streak")).toBeGreaterThanOrEqual(usual - 1)
	end)

	local function pieces(from: Instance): { any }
		local list = {}
		for _, child in from:GetChildren() do
			if child:IsA("GuiObject") and child.Visible then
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

	it("offers a pack from before as soon as the bar is there", function()
		local moving, at = open("full")
		moving:setPacks(2)
		at(AwardsMotion.BAR - 0.05)
		expect(moving._pack.Visible).toBe(false)
		at(AwardsMotion.BAR + 0.05)
		expect(moving._pack.Visible).toBe(true)
		moving:hide()
	end)

	it("counts this match's own pack in only when it is won", function()
		local moving, at = open("levelUp") -- brings one
		at(AwardsMotion.PACK - 0.5)
		expect(moving._pack.Visible).toBe(false)
		moving:setPacks(2) -- one more, from before
		expect(moving._pack.Visible).toBe(true)
		expect(text("Count", moving._pack)).toBe("1")
		at(AwardsMotion.PACK + 0.05)
		expect(text("Count", moving._pack)).toBe("2")
		moving:hide()
	end)

	it("keeps the pack's count off the award names on the cards", function()
		for _, size in { Vector2.new(568, 262), PHONE } do
			local moving = open("levelUp", true, size)
			local badge = find(moving._pack, "Badge")
			local top = badge.Position.Y.Offset - badge.Size.Y.Offset / 2
			-- the middle of the button's face is 0.425 of its height down; the names end some 7 px over the bar
			expect(0.425 * moving._pack.Size.Y.Offset + top).toBeGreaterThan(-9)
			moving:hide()
		end
	end)

	it("counts the XP to go down with the bar", function()
		local moving, at, body = open("full")
		at(AwardsMotion.XP)
		expect(text("ToGo", body)).toBe("260 XP to go") -- before this match's 70
		at(AwardsMotion.XP + 0.25)
		local fill = find(body, "Fill").Size.X.Scale
		expect(text("ToGo", body)).toBe(`{math.round((1 - fill) * 500)} XP to go`)
		at(AwardsMotion.DONE + 0.1)
		expect(text("ToGo", body)).toBe("190 XP to go")
		moving:hide()
	end)

	it("counts the XP up while the bar fills", function()
		local moving, at, body = open("levelUp")
		at(AwardsMotion.XP - 0.05)
		expect(text("Xp", body)).toBe("+0 XP")
		at(AwardsMotion.XP + 0.02) -- a first part of it, with the first note
		expect(text("Xp", body)).toBe("+17 XP")
		at(AwardsMotion.LEVEL + 0.1)
		expect(text("Xp", body)).never.toBe("+0 XP")
		at(AwardsMotion.PACK + 0.3)
		expect(text("Xp", body)).toBe("+70 XP")
		moving:hide()
	end)

	it("never stands still once it is dealt: stars, trophies, cards and light, each a little", function()
		local moving, at, body = open("full")
		local star = find(body, "Star")
		local card = find(body, "CardGoblin")
		local prize = find(card, "Art")
		at(math.huge)
		local home = card.Position.Y.Offset
		local function look(): { any }
			return {
				star.Size,
				prize.Position,
				prize.Rotation,
				card.Position,
				find(body, "Big").Rotation,
				moving._burst.Rotation,
			}
		end
		for step = 0, 5 do
			at(2.6 + step * 0.5)
			local before = look()
			at(2.75 + step * 0.5)
			local moved = 0
			for i, now in look() do
				if now ~= before[i] then
					moved += 1
				end
			end
			expect(moved).toBeGreaterThanOrEqual(5)
			-- small enough to read: a card floats, it doesn't swim
			expect(math.abs(card.Position.Y.Offset - home)).toBeLessThanOrEqual(0.02 * card.Size.Y.Offset)
		end
		moving:hide()
	end)

	it("keeps the light over everything above the bar however it turns", function()
		local moving, at, body = open("full")
		local floor = find(body, "Footer").Position.Y.Offset
		for step = 0, 12 do
			at(step)
			local turn = math.rad(math.abs(moving._burst.Rotation))
			local size = moving._burst.Size
			local w, h = size.X.Offset, size.Y.Offset
			-- a rectangle turned by `turn` still holds that area when both fit into its own width and height
			expect(PHONE.X * math.cos(turn) + floor * math.sin(turn)).toBeLessThanOrEqual(w + 1)
			expect(floor * math.cos(turn) + PHONE.X * math.sin(turn)).toBeLessThanOrEqual(h + 1)
		end
		moving:hide()
	end)

	it("draws every trophy once from the start, too small to see, so none is late on its card", function()
		local moving, at, body = open("full")
		at(0)
		local drawn: { [string]: boolean } = {}
		for _, object in body:GetDescendants() do
			if object:IsA("ImageLabel") and object.Visible and object.Size == UDim2.fromOffset(2, 2) then
				drawn[object.Image] = true
			end
		end
		for name, id in AwardsScreen.Images do
			expect(if drawn[id] then name else `{name} is late`).toBe(name)
		end
		moving:hide()
	end)

	it("lets a late player in when everything is dealt, and it still moves for them", function()
		screen.reducedMotion = false
		show("full")
		local star = screen.gui:FindFirstChild("Star", true) :: GuiObject
		local cards = screen.gui:FindFirstChild("Cards", true) :: Instance
		for _, card in cards:GetChildren() do
			expect((card :: GuiObject).Visible).toBe(true)
		end
		expect(text("Number", cards:FindFirstChild("CardGoblin"))).toBe("7")
		local before = star.Size
		task.wait(0.2)
		expect(star.Size).never.toEqual(before)
	end)

	it("moves around one finished picture, whatever happened on the way", function()
		for _, scenario in { "full", "longNames", "fewAwards", "levelUp", "noAwards", "noReward" } do
			local watched, at, seen = open(scenario)
			for step = 0, 120 do -- through every moment, so nothing is left behind on the way
				at(step / 20)
			end
			at(math.huge)
			local late, _, body = open(scenario)
			late._openedAt = -math.huge
			late:_draw()
			same(body, seen)
			same(late._play, watched._play)
			same(late._pack, watched._pack)
			watched:hide()
			late:hide()
		end
	end)

	it("turns a trophy's pictures in its own time, and never under Reduced Motion", function()
		for _, reduced in { false, true } do
			local moving, at, body = open("full", reduced)
			local picture = find(find(body, "CardGoblin"), "Art") :: ImageLabel
			at(AwardsMotion.TROPHIES)
			expect(picture.ImageRectOffset).toEqual(Vector2.zero)
			at(AwardsMotion.TROPHIES + 5.5 / 12) -- the sixth picture
			expect(picture.ImageRectOffset).toEqual(if reduced then Vector2.zero else Vector2.new(256, 256))
			moving:hide()
		end
	end)

	it("runs by itself, and goes on from the same moment when the screen changes size", function()
		local moving, at, body = open("full")
		task.wait(0.6)
		expect(find(body, "Winner").Visible).toBe(true) -- landed
		at(OWN + 0.05) -- the own card is on its way, the others lie there
		moving:_draw()
		local cards = find(body, "Cards")
		expect(cards:FindFirstChild("BonkMachine").Visible).toBe(true) -- not dealt a second time
		local onTheWay = cards:FindFirstChild("CardGoblin").Position.Y.Offset
		at(4)
		expect(cards:FindFirstChild("CardGoblin").Position.Y.Offset).toBeLessThan(onTheWay) -- nor there already
		moving:hide()
	end)

	it("lies as a finished hand at once under Reduced Motion", function()
		local moving, at, body = open("full", true)
		at(0)
		for _, card in find(body, "Cards"):GetChildren() do
			expect(card.Visible).toBe(true)
			expect(text("Number", card)).never.toBe("0")
		end
		expect(moving._under.Position.Y.Offset).toBe(0)
		moving:hide()
	end)

	it("moves nothing from the first moment to the last under Reduced Motion", function()
		local moving, at, body = open("levelUp", true)
		local late, _, finished = open("levelUp")
		late._openedAt = -math.huge
		late:_draw()
		for _, moment in { 0, 0.5, 1, 2, 5.9 } do
			at(moment)
			same(finished, body)
			same(late._play, moving._play)
			same(late._pack, moving._pack)
		end
		moving._endsAt = Workspace:GetServerTimeNow() + 0.05 -- where the others fold up and drop out
		moving:_place()
		same(finished, body)
		expect(moving._under.Position.Y.Offset).toBe(0)
		moving:hide()
		late:hide()
	end)

	-- What a show plays, held at each of `moments` in turn.
	local function hear(scenario: string, reduced: boolean, moments: { number }): { string }
		local moving, at = open(scenario, reduced)
		local heard: { string } = {}
		moving.play = function(name)
			table.insert(heard, name)
		end
		for _, moment in moments do
			at(moment)
			moving:_draw() -- a turned phone must not play anything again
		end
		moving:hide()
		return heard
	end

	it("plays each sound once, as its piece lands", function()
		local moments = {}
		for step = 0, 120 do
			moments[step + 1] = step / 20
		end
		local heard = hear("levelUp", false, moments)
		expect(heard[1]).toBe("AwardsLand")
		local count: { [string]: number } = {}
		for _, name in heard do
			count[name] = (count[name] or 0) + 1
		end
		expect(count).toEqual({
			AwardsLand = 1,
			AwardsWin = 1,
			AwardsDeal = 6,
			AwardsMine = 1,
			AwardsXp = 1,
			AwardsLevel = 1,
			AwardsBrain = 2,
		})
		expect(hear("levelUp", true, moments)).toEqual({ "AwardsWin", "AwardsMine" })
		expect(table.find(hear("noAwards", false, moments), "AwardsWin")).toBeNil()
	end)

	it("neither sounds, moves nor redraws behind an opening pack, and goes on when it closes (#367)", function()
		local opened, at, body = open("levelUp")
		local moving = opened :: any
		local heard, draws, covered = {} :: { string }, 0, true
		moving.play = function(name)
			table.insert(heard, name)
		end
		moving.covered = function()
			return covered
		end
		moving._draw = function(self)
			draws += 1
			AwardsScreen._draw(self)
		end
		at(AwardsMotion.DONE)
		moving:setPacks(0) -- the pack is being opened
		expect(heard).toEqual({})
		expect(draws).toBe(0)
		expect(text("BrainCells", body)).toBe("+0")
		covered = false
		moving:setPacks(0)
		at(AwardsMotion.DONE + 0.1)
		expect(draws).toBe(1)
		expect(moving._pack.Visible).toBe(false)
		expect(text("BrainCells", body)).never.toBe("+0")
		expect(heard).toEqual({}) -- what was due behind the pack is over
		moving:hide()
	end)

	it("is silent for a late player, who sees the finished screen", function()
		local heard = 0
		screen.reducedMotion = false
		screen.play = function()
			heard += 1
		end
		show("levelUp")
		task.wait(0.1)
		expect(heard).toBe(0)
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

	it("lies over the pop-ups with its backdrop, so Match won! can't cover the winner", function()
		expect((parent:FindFirstChild("AwardsBackdrop") :: ScreenGui).DisplayOrder).toBeGreaterThan(CalloutRules.LAYER)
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
		local card, crown, cheese = parts.Card, images.Mvp, WinCrown.Images.BigCheese
		parts.Card, images.Mvp, WinCrown.Images.BigCheese = "rbxassetid://1", "rbxassetid://2", "rbxassetid://3"
		local seen: { [string]: boolean } = {}
		for _, object in screen:pictures() do
			seen[(object :: ImageLabel).Image] = true
		end
		parts.Card, images.Mvp, WinCrown.Images.BigCheese = card, crown, cheese
		expect(seen["rbxassetid://1"]).toBe(true)
		expect(seen["rbxassetid://2"]).toBe(true)
		expect(seen["rbxassetid://3"]).toBe(true) -- a crown from the shop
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
