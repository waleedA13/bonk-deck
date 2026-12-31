--!strict
-- Curse visuals (#23): finding the target's body, a player's character or a bot's model.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local Workspace = game:GetService("Workspace")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local describe, it, expect, afterEach = JestGlobals.describe, JestGlobals.it, JestGlobals.expect, JestGlobals.afterEach
local beforeEach = JestGlobals.beforeEach

local CardPieceFx = require(StarterPlayer.StarterPlayerScripts.Client.vfx.CardPieceFx)
local CardPlayLook = require(StarterPlayer.StarterPlayerScripts.Client.vfx.CardPlayLook)
local CurseFx = require(StarterPlayer.StarterPlayerScripts.Client.vfx.CurseFx)
local CurseModel = require(StarterPlayer.StarterPlayerScripts.Client.vfx.CurseModel)
local CardIconsModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.CardIcons.CardIconsModel)
local ViewmodelCard = require(StarterPlayer.StarterPlayerScripts.Client.vfx.Viewmodel.ViewmodelCard)
local WeaponBarModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.WeaponBarModel)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)

describe("CurseFx.characterOf", function()
	local folder: Folder? = nil

	afterEach(function()
		if folder then
			folder:Destroy()
			folder = nil
		end
	end)

	it("finds a bot's body by its BotId, since a bot has no Player", function()
		local bots = Instance.new("Folder")
		bots.Name = "Bots"
		local other = Instance.new("Model")
		other:SetAttribute("BotId", -4)
		other.Parent = bots
		local body = Instance.new("Model")
		body:SetAttribute("BotId", -5)
		body.Parent = bots
		bots.Parent = Workspace
		folder = bots
		expect(CurseFx.characterOf(-5)).toBe(body)
	end)

	it("returns nil for no target or an unknown id", function()
		expect(CurseFx.characterOf(nil)).toBeNil()
		expect(CurseFx.characterOf(-99)).toBeNil()
	end)
end)

describe("CurseFx.hangBeside (#266)", function()
	local parts: { Part } = {}

	afterEach(function()
		for _, part in parts do
			part:Destroy()
		end
		table.clear(parts)
	end)

	it("moves the curse card next to its target's icons, and back over the head without them", function()
		local screens = Instance.new("Folder")
		local icon = Instance.new("BillboardGui")
		icon.Size = UDim2.fromOffset(44, 58)
		CurseFx.hangBeside(icon, screens, -5)
		expect(icon.SizeOffset).toEqual(Vector2.zero)
		local icons = Instance.new("BillboardGui")
		icons.Name = CardIconsModel.guiName(-5)
		icons.Size = UDim2.fromOffset(116, 108)
		icons.Parent = screens
		CurseFx.hangBeside(icon, screens, -4) -- someone else's
		expect(icon.SizeOffset).toEqual(Vector2.zero)
		CurseFx.hangBeside(icon, screens, -5)
		expect(icon.SizeOffset.X).toBeCloseTo(CurseModel.beside(116, 44), 4)
		icons.Enabled = false
		CurseFx.hangBeside(icon, screens, -5)
		expect(icon.SizeOffset).toEqual(Vector2.zero)
	end)

	it("hides the card while a wall hides the head it hangs over", function()
		local camera = Workspace.CurrentCamera :: Camera
		local head = Instance.new("Part")
		head.Anchored = true
		head.CanCollide = false
		head.CFrame = camera.CFrame * CFrame.new(0, 0, -20)
		head.Parent = Workspace
		local wall = head:Clone()
		wall.CanCollide = true
		wall.Transparency = 1 -- the maps' cover is an unseen box under the art
		wall.Size = Vector3.new(6, 6, 1)
		wall.CFrame = camera.CFrame * CFrame.new(0, 0, -10)
		wall.Parent = Workspace
		parts = { head, wall }
		local icon = Instance.new("BillboardGui")
		icon.Adornee = head
		task.wait()
		CurseFx.hangBeside(icon, nil, -5)
		expect(icon.Enabled).toBe(false)
		wall:Destroy()
		task.wait()
		CurseFx.hangBeside(icon, nil, -5)
		expect(icon.Enabled).toBe(true)
	end)
end)

describe("CurseFx.dropSplat (#145)", function()
	local floor: Part? = nil

	afterEach(function()
		CurseFx.stop()
		if floor then
			floor:Destroy()
			floor = nil
		end
	end)

	it("draws an Ink ring round the green on the pooled part itself, with no extra parts", function()
		local ground = Instance.new("Part")
		ground.Anchored = true
		ground.Size = Vector3.new(20, 1, 20)
		ground.Position = Vector3.new(900, 199.5, 900) -- top at y 200, away from any map
		ground.Parent = Workspace
		floor = ground

		CurseFx.dropSplat(Vector3.new(900, 203, 900), Instance.new("Model"))
		local lands = math.huge
		for _, item in (Workspace:FindFirstChild(CurseFx.FOLDER_NAME) :: Folder):GetDescendants() do
			if item:IsA("BasePart") then
				lands = math.min(lands, item.Size.Y)
			end
		end
		expect(lands).toBeLessThan(CurseFx.SPLAT_SIZE.Min / 2) -- it spreads from there

		local folder = Workspace:FindFirstChild(CurseFx.FOLDER_NAME) :: Folder
		expect(folder).never.toBeNil()
		local parts, shown = 0, 0
		for _, item in folder:GetDescendants() do
			if item:IsA("BasePart") then
				parts += 1
				expect(item.Transparency).toBe(1)
				expect(item.CanCollide).toBe(false)
				expect(item.CanQuery).toBe(false)
				expect(item.CastShadow).toBe(false)
				local fill = item:FindFirstChild("Fill", true) :: Frame
				local edge = fill:FindFirstChild("Edge") :: UIStroke
				expect(fill.BackgroundColor3:ToHex()).toBe(UiStyle.Colors.Curse:ToHex())
				expect(edge.Color:ToHex()).toBe(UiStyle.Colors.Ink:ToHex())
				-- the green disc plus the stroke on both sides fills the 256 px canvas exactly
				expect(fill.Size.X.Scale).toBeCloseTo(1 - CurseModel.SPLAT_EDGE, 5)
				expect(fill.Size.Y.Scale).toBeCloseTo(1 - CurseModel.SPLAT_EDGE, 5)
				expect(edge.Thickness).toBeCloseTo(256 * CurseModel.SPLAT_EDGE / 2, 3)
				if edge.Transparency == 0 then
					shown += 1
					expect(fill.BackgroundTransparency).toBe(0)
					expect(item.Position.Y).toBeCloseTo(200.05, 2)
					expect(item.CFrame.RightVector.Y).toBeCloseTo(1, 3) -- the pictured face looks up
				end
			end
		end
		expect(parts).toBe(CurseModel.SPLAT_POOL)
		expect(shown).toBe(1)
	end)

	it("lies on the floor, not on a trigger box or a fighter who walks on and leaves it in the air", function()
		local ground = Instance.new("Part")
		ground.Anchored = true
		ground.Size = Vector3.new(40, 1, 20)
		ground.Position = Vector3.new(900, 199.5, 900) -- top at y 200
		ground.Parent = Workspace
		floor = ground
		local trigger = Instance.new("Part")
		trigger.Anchored = true
		trigger.CanCollide = false
		trigger.Position = Vector3.new(890, 201, 900)
		trigger.Parent = ground
		local bots = Instance.new("Folder")
		bots.Name = "Bots"
		local fighter = Instance.new("Part")
		fighter.Anchored = true
		fighter.Position = Vector3.new(910, 201, 900)
		fighter.Parent = bots
		bots.Parent = Workspace

		local laid = {}
		for _, over in { trigger, fighter } do
			CurseFx.dropSplat(over.Position + Vector3.yAxis * 2, Instance.new("Model"))
		end
		for _, part in (Workspace:FindFirstChild(CurseFx.FOLDER_NAME) :: Folder):GetChildren() do
			if (part :: BasePart).Position.X > 800 then
				table.insert(laid, (part :: BasePart).Position.Y)
			end
		end
		bots:Destroy()
		expect(#laid).toBe(2)
		expect(laid[1]).toBeCloseTo(200.05, 2)
		expect(laid[2]).toBeCloseTo(200.05, 2)
	end)
end)

describe("CurseFx.selfIcon", function()
	it("hangs from the weapon strip's spot for it, and from a screen of its own without a strip", function()
		local playerGui = Instance.new("Folder")
		expect(CurseFx.selfParent(playerGui):FindFirstAncestorOfClass("ScreenGui")).never.toBeNil()
		local strip = Instance.new("ScreenGui")
		strip.Name = "WeaponBar"
		local count = Instance.new("TextLabel")
		count.Name = "Count"
		count.Parent = strip
		local spot = Instance.new("Frame")
		spot.Name = "CurseSpot"
		spot.Parent = count
		strip.Parent = playerGui
		expect(CurseFx.selfParent(playerGui)).toBe(spot)
	end)

	it("sits left of the ammo count's two digits, no higher or lower than the count, with its bar beside it", function()
		local count = Vector2.new(120, 46) -- WeaponBar's Count, design px, its text at the right end
		local digits = 56 -- two of them at that text size, with the outlines
		local holder, bar = CurseFx.selfIcon(Instance.new("Frame"))
		local icon = holder:FindFirstChild("ButterCard") :: Frame
		-- both hang from the holder's bottom right corner, and that is on the spot
		local spot = WeaponBarModel.curseSpot(false)
		local corner = count * Vector2.new(spot.X.Scale, spot.Y.Scale) + Vector2.new(spot.X.Offset, spot.Y.Offset)
		expect(holder.Position).toEqual(UDim2.new())
		local function place(object: Frame): Rect
			expect(object.AnchorPoint).toEqual(Vector2.one)
			local max = corner + Vector2.new(object.Position.X.Offset, object.Position.Y.Offset)
			return Rect.new(max - Vector2.new(object.Size.X.Offset, object.Size.Y.Offset), max)
		end
		expect(holder.AnchorPoint).toEqual(Vector2.one)
		local iconBox, barBox = place(icon), place(bar)
		expect(iconBox.Max.X).toBeLessThanOrEqual(count.X - digits)
		expect(barBox.Max.X).toBeLessThanOrEqual(iconBox.Min.X - 6)
		for _, box in { iconBox, barBox } do
			expect(box.Min.Y).toBeGreaterThanOrEqual(0)
			expect(box.Max.Y).toBeLessThanOrEqual(count.Y)
			expect(count.X - box.Min.X).toBeLessThanOrEqual(141) -- further left is your raised card's frame on an iPad (#109)
		end
	end)
end)

describe("CurseFx on the body a Curse is on (#138)", function()
	local BOT = -5
	local AT = Vector3.new(900, 300, 900) -- away from any map
	local made: { Instance } = {}
	local view: CFrame? = nil -- the camera's place, when a test moved it

	local function block(size: Vector3, at: Vector3, parent: Instance): Part
		local part = Instance.new("Part")
		part.Anchored = true
		part.Size = size
		part.Position = at
		part.Parent = parent
		return part
	end

	local function curse(cardId: string?, target: number?, uses: number?)
		local curses = {}
		if cardId then
			table.insert(curses, { cardId = cardId, endsAt = Workspace:GetServerTimeNow() + 60, usesLeft = uses or 2 })
		end
		CurseFx.onCurseState({ target = target or BOT, curses = curses })
	end

	beforeEach(function()
		local models = Instance.new("Folder")
		models.Name = "CardModels"
		local pack = Instance.new("Model")
		pack.Name = "PackCards"
		for _, name in { "Butter", "Splat" } do
			block(Vector3.one, Vector3.zero, pack).Name = name
		end
		pack.Parent = models
		models.Parent = ReplicatedStorage
		local bots = Instance.new("Folder")
		bots.Name = "Bots"
		local model = Instance.new("Model")
		model:SetAttribute("BotId", BOT)
		block(Vector3.new(2, 2, 1), AT, model).Name = "HumanoidRootPart"
		model.Parent = bots
		bots.Parent = Workspace
		made = { models, bots }
	end)

	afterEach(function()
		CurseFx.stop()
		CardPieceFx.stop()
		for _, instance in made do
			instance:Destroy()
		end
		if view then
			(Workspace.CurrentCamera :: Camera).CFrame = view
			view = nil
		end
	end)

	it("puts the butter or the sauce on them while the Curse runs, and takes it off with it", function()
		curse("ButterFingers")
		expect(CardPieceFx.wearing(BOT, "ButterFingers")).toBe(true)
		expect(CardPieceFx.wearing(BOT, "SauceTrail")).toBe(false)
		curse("SauceTrail")
		CardPieceFx.wear(BOT, "SauceTrail", false, 0) -- it hits
		curse("SauceTrail")
		expect(CardPieceFx.wearing(BOT, "ButterFingers")).toBe(false)
		expect(CardPieceFx.wearing(BOT, "SauceTrail")).toBe(true)
		curse("SauceTrail", BOT - 1) -- a bot took their slot
		expect(CardPieceFx.wearing(BOT, "SauceTrail")).toBe(false)
		expect(CardPieceFx.wearing(BOT - 1, "SauceTrail")).toBe(true)
		CurseFx.stop()
		expect(CardPieceFx.wearing(BOT - 1, "SauceTrail")).toBe(false)
	end)

	it(
		"keeps the last hand in butter while its reload runs, also when the server's word on the use comes first",
		function()
			curse("ButterFingers", BOT, 1)
			curse(nil) -- the last use is spent, and ReloadEndsAt is not here yet
			expect(CardPieceFx.wearing(BOT, "ButterFingers")).toBe(true)
			task.wait(CurseModel.SPENT + 0.15) -- this body has none
			expect(CardPieceFx.wearing(BOT, "ButterFingers")).toBe(false)
		end
	)

	it("keeps a bot's last hand in butter for as long as the server says its reload runs (#430)", function()
		local body = CurseFx.characterOf(BOT) :: Model
		curse("ButterFingers", BOT, 1)
		curse(nil)
		body:SetAttribute("ReloadEndsAt", Workspace:GetServerTimeNow() + CurseModel.SPENT + 0.6)
		task.wait(CurseModel.SPENT + 0.15)
		expect(CardPieceFx.wearing(BOT, "ButterFingers")).toBe(true)
		task.wait(0.7)
		expect(CardPieceFx.wearing(BOT, "ButterFingers")).toBe(false)
	end)

	it("a new Curse's look comes on as its card hits, not before", function()
		local throw = ViewmodelCard.TIMES.activate + CardPlayLook.FLIGHT
		for _, cardId in { "ButterFingers", "SauceTrail" } do
			expect(CurseFx.HIT).toBeCloseTo(throw + ViewmodelCard.LETS_GO[cardId], 1)
		end
		block(Vector3.new(2, 1.6, 1), AT, CurseFx.characterOf(BOT) :: Model).Name = "UpperTorso"
		curse("SauceTrail")
		local now = os.clock()
		local function splats(): number
			local count = 0
			local drawn = Workspace:FindFirstChild("CardPieceFx") -- made with the first piece
			for _, part in if drawn then drawn:GetChildren() else {} do
				count += if part.Name == "Splat" and (part :: BasePart).Transparency == 0 then 1 else 0
			end
			return count
		end
		view = (Workspace.CurrentCamera :: Camera).CFrame;
		(Workspace.CurrentCamera :: Camera).CFrame = CFrame.lookAt(AT + Vector3.zAxis * 20, AT)
		CardPieceFx.step(now + CurseFx.HIT - 0.1)
		local early = splats()
		CardPieceFx.step(now + CurseFx.HIT + 0.3)
		local late = splats()
		expect(early).toBe(0)
		expect(late).toBeGreaterThan(0)
	end)

	it("leaves a body that was knocked out alone: nothing on it, and no card hits it", function()
		local model = CurseFx.characterOf(BOT) :: Model
		local humanoid = Instance.new("Humanoid")
		humanoid.Parent = model
		curse("ButterFingers")
		expect(CardPieceFx.wearing(BOT, "ButterFingers")).toBe(true)
		expect(CurseFx.inReach("ButterFingers", AT + Vector3.new(0, 0, 40))).never.toBeNil()
		humanoid.Health = 0
		curse("ButterFingers")
		expect(CardPieceFx.wearing(BOT, "ButterFingers")).toBe(false)
		expect(CurseFx.inReach("ButterFingers", AT + Vector3.new(0, 0, 40))).toBeNil()
	end)

	it("drips sauce off whoever runs once the card has hit, and stops as they are knocked out", function()
		local model = CurseFx.characterOf(BOT) :: Model
		local humanoid = Instance.new("Humanoid")
		humanoid.Parent = model
		local root = model:FindFirstChild("HumanoidRootPart") :: BasePart
		curse("SauceTrail")
		task.wait(0.1)
		expect(root:FindFirstChild("SauceDrip")).toBeNil() -- the card is still on its way
		CardPieceFx.wear(BOT, "SauceTrail", false, 0) -- it hits
		task.wait(0.1)
		expect(root:FindFirstChild("SauceDrip")).never.toBeNil()
		humanoid.Health = 0
		task.wait(0.1)
		expect(root:FindFirstChild("SauceDrip")).toBeNil()
	end)

	-- A Curse from somebody's hand (#109), as the server's AimedCurse tells it
	local function thrown(target: number, cardId: string?, more: { [string]: any }?): { string }
		local on: { [string]: any } = { target = target, cardId = cardId, immune = false }
		if cardId then
			on.endsAt = Workspace:GetServerTimeNow() + 60
			on.usesLeft = if cardId == "ButterFingers" then 2 else nil
		end
		for key, value in (more or {}) :: { [string]: any } do
			on[key] = value
		end
		return CurseFx.onAimed(on :: any)
	end

	it("keeps each player's thrown Curse apart, and the draft's word on the Leader leaves them alone", function()
		expect(thrown(BOT, "ButterFingers", { by = 7 })).toEqual({ "ButterFingers" })
		expect(thrown(BOT - 1, "SauceTrail", { by = BOT })).toEqual({ "SauceTrail" })
		expect(CardPieceFx.wearing(BOT, "ButterFingers")).toBe(true)
		expect(CardPieceFx.wearing(BOT - 1, "SauceTrail")).toBe(true)
		curse(nil, 0)
		expect(CardPieceFx.wearing(BOT, "ButterFingers")).toBe(true)
		thrown(BOT - 1, nil) -- the round is over for them
		expect(CardPieceFx.wearing(BOT - 1, "SauceTrail")).toBe(false)
		expect(CardPieceFx.wearing(BOT, "ButterFingers")).toBe(true)
	end)

	it("takes a Curse that another replaced off as the new card hits, also with one slow reload to go", function()
		for _, pair in { { "ButterFingers", "SauceTrail" }, { "SauceTrail", "ButterFingers" } } do
			local first, second = pair[1], pair[2]
			thrown(BOT, first, { by = 7, usesLeft = if first == "ButterFingers" then 1 else nil })
			CardPieceFx.wear(BOT, first, false, 0) -- it hits
			thrown(BOT, second, { by = 8, replaced = first })
			expect(CardPieceFx.newest(BOT)).toBe(first) -- until then, or what is older would show for a second
			CardPieceFx.wear(BOT, second, false, 0)
			task.wait(0.1)
			expect(CardPieceFx.wearing(BOT, first)).toBe(false)
			expect(CardPieceFx.newest(BOT)).toBe(second)
			thrown(BOT, nil)
			expect(CardPieceFx.newest(BOT)).toBeNil()
		end
	end)

	it("a card played after a thrown Curse takes its look off, the Leader's own pick never the draft's", function()
		thrown(BOT, "ButterFingers", { by = 7 })
		CardPieceFx.wear(BOT, "ButterFingers", false, 0) -- it hits
		CardPieceFx.wear(BOT, "ThiccSkin", false, 0)
		expect(CardPieceFx.newest(BOT)).toBe("ThiccSkin")
		thrown(BOT, nil)
		CardPieceFx.clearWorn()
		-- In the draft both land as the round starts, the pick last
		curse("ButterFingers")
		CardPieceFx.wear(BOT, "ButterFingers", false, 0)
		CardPieceFx.wear(BOT, "ThiccSkin", false, 0)
		expect(CardPieceFx.newest(BOT)).toBe("ButterFingers")
		curse(nil, 0)
		expect(CardPieceFx.newest(BOT)).toBe("ThiccSkin")
	end)

	it("Melon Head takes the look of any other Curse off at once, as the head grows then, and makes way too", function()
		for _, other in { "ButterFingers", "SauceTrail" } do
			thrown(BOT, other, { by = 7 })
			CardPieceFx.wear(BOT, other, false, 0) -- it hits
			thrown(BOT, "MelonHead", { by = 8, replaced = other })
			expect(CardPieceFx.wearing(BOT, other)).toBe(false)
			expect(CardPieceFx.newest(BOT)).toBe("MelonHead")
			thrown(BOT, other, { by = 7, replaced = "MelonHead" })
			CardPieceFx.wear(BOT, other, false, 0)
			task.wait(0.1)
			expect(CardPieceFx.wearing(BOT, "MelonHead")).toBe(false)
			thrown(BOT, nil)
		end
		thrown(BOT, "MelonHead", { by = 7, endsAt = Workspace:GetServerTimeNow() + 0.1 })
		task.wait(0.3)
		expect(CardPieceFx.wearing(BOT, "MelonHead")).toBe(false) -- it ran out
	end)

	it("leaves the first puddle as soon as there is floor under whoever was in the air", function()
		local function laid(): number
			local count = 0
			for _, part in (Workspace:FindFirstChild(CurseFx.FOLDER_NAME) :: Folder):GetChildren() do
				count += if ((part :: BasePart).Position - AT).Magnitude < 10 then 1 else 0
			end
			return count
		end
		curse("SauceTrail")
		CardPieceFx.wear(BOT, "SauceTrail", false, 0) -- it hits
		task.wait(CurseModel.SPLAT_INTERVAL + 0.1)
		expect(laid()).toBe(0)
		table.insert(made, block(Vector3.new(20, 1, 20), AT - Vector3.yAxis * 3.5, Workspace))
		task.wait(CurseModel.SPLAT_INTERVAL + 0.1)
		expect(laid()).toBe(1) -- they stand still, so no second one
	end)

	it("dries up the puddles of a Sauce Trail that another Curse replaced, and nobody else's", function()
		table.insert(made, block(Vector3.new(20, 1, 20), AT - Vector3.yAxis * 3.5, Workspace))
		local function wet(): number
			local count = 0
			for _, item in (Workspace:FindFirstChild(CurseFx.FOLDER_NAME) :: Folder):GetDescendants() do
				count += if item:IsA("UIStroke") and item.Transparency < 1 then 1 else 0
			end
			return count
		end
		thrown(BOT, "SauceTrail", { by = 7 })
		CurseFx.dropSplat(AT, CurseFx.characterOf(BOT) :: Model)
		CurseFx.dropSplat(AT + Vector3.xAxis * 4, Instance.new("Model"))
		task.wait(0.3)
		expect(wet()).toBe(2)
		thrown(BOT, "ButterFingers", { by = 8, replaced = "SauceTrail" })
		task.wait(0.4)
		expect(wet()).toBe(1)
		task.wait(1.2) -- its own slow fade would have begun by now
		expect(wet()).toBe(1)
	end)

	it("puts a thrown Curse's look on later when its card has to wait its turn in the hand", function()
		thrown(BOT, "SauceTrail", { by = 7 })
		CurseFx.arrives(BOT, "SauceTrail", 0)
		task.wait()
		expect(CardPieceFx.waiting(BOT, "SauceTrail")).toBe(false)
		thrown(BOT - 1, "SauceTrail", { by = 7 })
		CurseFx.arrives(BOT - 1, "SauceTrail", 3)
		expect(CardPieceFx.waiting(BOT - 1, "SauceTrail")).toBe(true)
	end)

	it("lets a thrown card reach only the body its Curse is on, in sight and in range", function()
		local from = AT + Vector3.new(0, 0, 40)
		expect(CurseFx.inReach("ButterFingers", from)).toBeNil() -- nobody is cursed
		curse("ButterFingers")
		local root = CurseFx.inReach("ButterFingers", from)
		assert(root, "in sight")
		expect(root.Name).toBe("HumanoidRootPart")
		expect(CurseFx.inReach("SauceTrail", from)).toBeNil() -- not on them
		expect(CurseFx.inReach("ButterFingers", AT + Vector3.new(0, 0, 130))).toBeNil() -- Config.Hands.CurseRange is 120
		local thrower = Instance.new("Model")
		block(Vector3.one, from - Vector3.new(0, 0, 2), thrower)
		thrower.Parent = Workspace
		table.insert(made, thrower)
		expect(CurseFx.inReach("ButterFingers", from)).toBeNil()
		expect(CurseFx.inReach("ButterFingers", from, thrower)).toBe(root) -- their own body is never in the way
		table.insert(made, block(Vector3.new(20, 20, 1), AT + Vector3.new(0, 0, 20), Workspace))
		expect(CurseFx.inReach("ButterFingers", from, thrower)).toBeNil() -- behind a wall
	end)
end)
