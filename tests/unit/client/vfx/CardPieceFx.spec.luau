--!strict
-- The cards' solid looks drawn in the world (#138): right pieces, right place, nothing left behind.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local Workspace = game:GetService("Workspace")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local CardActiveFx = require(StarterPlayer.StarterPlayerScripts.Client.vfx.CardActiveFx)
local CardPieceFx = require(StarterPlayer.StarterPlayerScripts.Client.vfx.CardPieceFx)
local Sfx = require(StarterPlayer.StarterPlayerScripts.Client.sfx.Sfx)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local beforeEach = JestGlobals.beforeEach
local afterEach = JestGlobals.afterEach

local BOT = -7
local made: { Instance } = {}

local function models(names: { string })
	local before = ReplicatedStorage:FindFirstChild("CardModels")
	if before then
		before:Destroy() -- a test's own set takes the place of beforeEach's
	end
	local folder = Instance.new("Folder")
	folder.Name = "CardModels"
	local pack = Instance.new("Model")
	pack.Name = "PackCards"
	pack.WorldPivot = CFrame.identity
	for _, name in names do
		local part = Instance.new("Part")
		part.Name = name
		part.Size = Vector3.one
		part.Parent = pack
	end
	pack.Parent = folder
	folder.Parent = ReplicatedStorage
	table.insert(made, folder)
end

-- A bot's body, as the server keeps it: a root and one foot, whose sole is on the floor.
local function body(at: Vector3): (Model, BasePart, BasePart)
	local model = Instance.new("Model")
	model:SetAttribute("BotId", BOT)
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(2, 2, 1)
	root.Anchored = true
	root.CFrame = CFrame.new(at + Vector3.yAxis * 3)
	root.Parent = model
	local foot = Instance.new("Part")
	foot.Name = "LeftFoot"
	foot.Size = Vector3.one
	foot.Anchored = true
	foot.CFrame = CFrame.new(at + Vector3.new(-0.5, 0.5, 0))
	foot.Parent = model
	model.Parent = Workspace:FindFirstChild("Bots") :: Instance
	return model, root, foot
end

-- The pieces on show, by name
local function shown(): { [string]: { BasePart } }
	local found: { [string]: { BasePart } } = {}
	local folder = Workspace:FindFirstChild("CardPieceFx")
	for _, part in if folder then folder:GetChildren() else {} do
		if part:IsA("BasePart") and part.Transparency == 0 then
			found[part.Name] = found[part.Name] or {}
			table.insert(found[part.Name], part)
		end
	end
	return found
end

describe("CardPieceFx", function()
	beforeEach(function()
		models({ "Banana", "Butter", "Glove", "MoonBoot", "SpeedFin", "SpeedSmear" })
		local bots = Instance.new("Folder")
		bots.Name = "Bots"
		bots.Parent = Workspace
		table.insert(made, bots)
	end)

	afterEach(function()
		Sfx.stop() -- a hit is heard for real, and another spec would find this mixer
		CardPieceFx.stop()
		for _, instance in made do
			instance:Destroy()
		end
		table.clear(made)
	end)

	it("starts a card's moment after its delay, and only what is worn follows the player", function()
		local _, root = body(Vector3.zero)
		local _, other = body(Vector3.new(0, 0, 6))
		CardPieceFx.moment("BananaDrop", root, false, 0.2)
		CardPieceFx.moment("FastHands", other, false, 0.2)
		local now = os.clock()
		CardPieceFx.step(now + 0.1)
		expect(shown().Banana).toBeNil()
		CardPieceFx.step(now + 0.22)
		local banana, glove = shown().Banana[1].Position, shown().Glove[1].Position
		root.CFrame += Vector3.new(20, 0, 0)
		other.CFrame += Vector3.new(20, 0, 0)
		CardPieceFx.step(now + 0.23)
		expect((shown().Banana[1].Position - banana).Magnitude).toBeLessThan(2)
		expect((shown().Glove[1].Position - glove).Magnitude).toBeGreaterThan(15)
	end)

	it("ends a moment on time, and uses its pieces again instead of making new ones", function()
		local _, root = body(Vector3.zero)
		for _ = 1, 5 do
			CardPieceFx.moment("BananaDrop", root, false, 0)
			CardPieceFx.step(os.clock() + 0.05)
			expect(#shown().Banana).toBe(1)
			CardPieceFx.step(os.clock() + 1)
			expect(next(shown()) == nil).toBe(true)
		end
		local count = 0
		for _, part in (Workspace:FindFirstChild("CardPieceFx") :: Instance):GetChildren() do
			count += if part.Name == "Banana" then 1 else 0
		end
		expect(count).toBe(1)
	end)

	it("ends a card's moment as the next one's begins on the same body, and no other body's", function()
		local _, root = body(Vector3.zero)
		local _, other = body(Vector3.new(0, 0, 6))
		CardPieceFx.moment("BananaDrop", other, false, 0)
		CardPieceFx.moment("FastHands", root, false, 0.1)
		CardPieceFx.moment("BananaDrop", root, false, 0) -- heard of later, and there first
		local now = os.clock()
		CardPieceFx.step(now + 0.05)
		expect(#shown().Banana).toBe(2)
		expect(shown().Glove).toBeNil()
		CardPieceFx.step(now + 0.13)
		expect(#shown().Banana).toBe(1)
		expect(shown().Glove).never.toBeNil()
	end)

	it("a new card takes the look of the last one off, also one that leaves nothing itself", function()
		body(Vector3.zero)
		CardPieceFx.wear(BOT, "MoonShoes", false, 0)
		CardPieceFx.wear(BOT, "BananaDrop", false, 2)
		local now = os.clock()
		CardPieceFx.step(now + 1.9)
		expect(shown().MoonBoot).never.toBeNil() -- the new one has not landed yet
		CardPieceFx.step(now + 2.1)
		expect(next(shown()) == nil).toBe(true)
		CardPieceFx.wear(BOT, "MoonShoes", false, 3) -- played again
		CardPieceFx.step(now + 2.9)
		expect(next(shown()) == nil).toBe(true)
		CardPieceFx.step(now + 3.2)
		expect(shown().MoonBoot).never.toBeNil()
	end)

	it("keeps both landings of a card played twice when the later one is known first", function()
		body(Vector3.zero)
		-- 3: a copy that got no turn, so it lands behind the cards in line. 0: one that is on already
		for _, copies in { { 3, 1 }, { 1, 3 }, { 0, 3, 1 } } do
			CardPieceFx.clearWorn()
			for _, lands in copies do
				CardPieceFx.wear(BOT, "MoonShoes", false, lands)
			end
			CardPieceFx.wear(BOT, "BananaDrop", false, 2)
			local now = os.clock()
			CardPieceFx.step(now + 1.5)
			expect(shown().MoonBoot).never.toBeNil()
			CardPieceFx.step(now + 2.5)
			expect(next(shown()) == nil).toBe(true)
			CardPieceFx.step(now + 3.5)
			expect(shown().MoonBoot).never.toBeNil()
		end
	end)

	it("a Curse takes the look of your last card off while it runs", function()
		local model = body(Vector3.zero)
		local hand = Instance.new("Part")
		hand.Name = "LeftHand"
		hand.Anchored = true
		hand.CFrame = CFrame.new(-1, 3, 0)
		hand.Parent = model
		CardPieceFx.wear(BOT, "MoonShoes", false, 0)
		CardPieceFx.wear(BOT, "ButterFingers", false, 1)
		local now = os.clock()
		CardPieceFx.step(now + 0.9)
		expect(shown().MoonBoot).never.toBeNil()
		expect(shown().Butter).toBeNil()
		CardPieceFx.step(now + 1.2)
		expect(shown().MoonBoot).toBeNil()
		expect(shown().Butter).never.toBeNil()
		CardPieceFx.unwear(BOT, "ButterFingers")
		CardPieceFx.step(now + 1.3)
		expect(shown().MoonBoot).never.toBeNil()
		expect(shown().Butter).toBeNil()
	end)

	it("keeps a worn look on the body part it belongs to", function()
		local _, _, foot = body(Vector3.zero)
		CardPieceFx.wear(BOT, "MoonShoes", false, 0.2)
		local now = os.clock()
		CardPieceFx.step(now + 0.1)
		expect(shown().MoonBoot).toBeNil() -- the card has not landed yet
		CardPieceFx.step(now + 2)
		local boot = shown().MoonBoot
		expect(#boot).toBe(1) -- this body has one foot only
		expect(boot[1].Position.Y).toBeCloseTo(0, 1) -- its sole is the foot's
		foot.CFrame += Vector3.new(0, 5, 0)
		CardPieceFx.step(now + 2.1)
		expect(shown().MoonBoot[1].Position.Y).toBeCloseTo(5, 1)
	end)

	it("keeps Spam Clicker's button on the outer front of the arm, facing out", function()
		models({ "ClickFoot" })
		local model = body(Vector3.zero)
		local arm = Instance.new("Part")
		arm.Name = "RightLowerArm"
		arm.Size = Vector3.new(0.6, 0.62, 0.54)
		arm.Anchored = true
		arm.CFrame = CFrame.new(1, 2, 0)
		for joint, y in { RightWristRigAttachment = -0.2, RightElbowRigAttachment = 0.15 } :: { [string]: number } do
			local spot = Instance.new("Attachment")
			spot.Name, spot.Position = joint, Vector3.new(0, y, 0)
			spot.Parent = arm
		end
		arm.Parent = model
		CardPieceFx.wear(BOT, "SpamClicker", false, 0)
		CardPieceFx.step(os.clock() + 2)
		local button = shown().ClickFoot[1]
		for _, out in { button.Position - arm.Position, button.CFrame.UpVector } do
			expect(out.X).toBeGreaterThan(0)
			expect(out.Z).toBeLessThan(0) -- the arm's front
		end
	end)

	it("keeps a bot's looks through its respawn: gone with the old body, on the new one at once", function()
		local first = body(Vector3.zero)
		CardPieceFx.wear(BOT, "MoonShoes", false, 0)
		local now = os.clock()
		CardPieceFx.step(now + 1)
		expect(#shown().MoonBoot).toBe(1)
		first:Destroy()
		CardPieceFx.step(now + 2)
		expect(next(shown()) == nil).toBe(true)
		expect(CardPieceFx.wearing(BOT, "MoonShoes")).toBe(true)
		body(Vector3.new(30, 0, 0))
		CardPieceFx.step(now + 5)
		expect(shown().MoonBoot[1].Position.X).toBeGreaterThan(25)
	end)

	it("squashes the boots when the card works, and takes them off when the player leaves", function()
		body(Vector3.zero)
		CardPieceFx.wear(BOT, "MoonShoes", false, 0)
		expect(CardPieceFx.wearing(BOT, "Zoomies")).toBe(false)
		local now = os.clock()
		CardPieceFx.step(now + 1)
		local tall = shown().MoonBoot[1].Size.Y
		CardPieceFx.worked(BOT, "MoonShoes", now + 1)
		CardPieceFx.step(now + 1.08)
		expect(shown().MoonBoot[1].Size.Y / tall).toBeLessThan(0.7)
		CardPieceFx.clearWorn(BOT - 1) -- someone else
		expect(CardPieceFx.wearing(BOT, "MoonShoes")).toBe(true)
		CardPieceFx.clearWorn(BOT)
		CardPieceFx.step(now + 1.1)
		expect(next(shown()) == nil).toBe(true)
	end)

	it("snaps the foam thumb at the pace of the shots", function()
		models({ "FoamGun", "FoamThumb" })
		local model = body(Vector3.zero)
		local hand = Instance.new("Part")
		hand.Name = "LeftHand"
		hand.Size = Vector3.one * 0.58 -- a skin's
		hand.Anchored = true
		hand.CFrame = CFrame.new(-1, 3, 0)
		hand.Parent = model
		CardPieceFx.wear(BOT, "FingerGuns", false, 0)
		local now = os.clock() + 5
		local function apart(at: number): number -- degrees between the thumb and its hand
			CardPieceFx.step(at)
			local thumb, gun = shown().FoamThumb[1].CFrame.UpVector, shown().FoamGun[1].CFrame.UpVector
			return math.deg(math.acos(math.clamp(thumb:Dot(gun), -1, 1)))
		end
		local rest = apart(now)
		for shot = 0, 2 do -- 14 a second
			CardPieceFx.worked(BOT, "FingerGuns", now + 0.073 * shot)
		end
		expect(apart(now + 0.146 + 0.02) - rest).toBeGreaterThan(40)
		expect(apart(now + 0.146 + 0.055) - rest).toBeLessThan(3) -- a slow phone draws a frame of it up, too
	end)

	it("butters the hands of the body a Curse is on, scrapes one off as a use is spent, and cleans up after", function()
		local model = body(Vector3.zero)
		for name, x in { LeftHand = -1, RightHand = 1 } :: { [string]: number } do
			local hand = Instance.new("Part")
			hand.Name = name
			hand.Size = Vector3.one * 0.58 -- a skin's
			hand.Anchored = true
			hand.CFrame = CFrame.new(x, 3, 0)
			hand.Parent = model
		end
		CardPieceFx.wear(BOT, "ButterFingers", false, 0)
		CardPieceFx.setLeft(BOT, "ButterFingers", 2)
		local now = os.clock()
		CardPieceFx.step(now + 1)
		expect(#shown().Butter).toBe(2)
		local wide = shown().Butter[1].Size
		expect(math.max(wide.X, wide.Y, wide.Z)).toBeGreaterThan(0.58) -- the hand is in it
		CardPieceFx.setLeft(BOT, "ButterFingers", 1)
		CardPieceFx.step(now + 1.1)
		expect(#shown().Butter).toBe(1)
		expect(shown().Butter[1].Position.X).toBeCloseTo(-1, 1) -- the left one
		CardPieceFx.unwear(BOT, "ButterFingers")
		expect(CardPieceFx.wearing(BOT, "ButterFingers")).toBe(false)
		CardPieceFx.step(now + 1.2)
		expect(shown().Butter).toBeNil()
		CardPieceFx.unwear(BOT + 1, "ButterFingers") -- nobody we ever saw
	end)

	it("keeps the look on through a second copy, which lands again when its time comes", function()
		body(Vector3.zero)
		CardPieceFx.wear(BOT, "MoonShoes", false, 0)
		local now = os.clock()
		CardPieceFx.step(now + 1)
		local tall = shown().MoonBoot[1].Size.Y
		CardPieceFx.wear(BOT, "MoonShoes", false, 5)
		CardPieceFx.step(now + 4)
		expect(shown().MoonBoot[1].Size.Y).toBeCloseTo(tall, 3)
		CardPieceFx.step(now + 5.08)
		expect(shown().MoonBoot[1].Size.Y).toBeGreaterThan(tall * 1.04) -- landing
		CardPieceFx.step(now + 7)
		expect(shown().MoonBoot[1].Size.Y).toBeCloseTo(tall, 3)
	end)

	it("hides a watched player's pieces with their body, so a spectator sees the room", function()
		local _, root = body(Vector3.zero)
		CardPieceFx.wear(BOT, "MoonShoes", false, 0)
		CardPieceFx.moment("BananaDrop", root, false, 0)
		local now = os.clock()
		CardPieceFx.step(now + 0.2)
		expect(shown().MoonBoot[1].LocalTransparencyModifier).toBe(0)
		root.LocalTransparencyModifier = 1 -- what Spectate does to every part of the body it watches
		CardPieceFx.step(now + 0.21)
		expect(shown().MoonBoot[1].LocalTransparencyModifier).toBe(1)
		expect(shown().Banana[1].LocalTransparencyModifier).toBe(1)
	end)

	it("a thrown Curse's star stands out in front of the body at any distance, and grows no bigger up close", function()
		models({ "Pop", "Dab" })
		local _, root = body(Vector3.zero)
		local before, camera = Workspace.CurrentCamera, Instance.new("Camera")
		camera.Parent = Workspace
		Workspace.CurrentCamera = camera
		local wide = {}
		for i, far in { 3, 5, 10, 40 } do
			CardPieceFx.stop()
			camera.CFrame = CFrame.lookAt(Vector3.new(0, 2.65, far), Vector3.new(0, 2.65, 0))
			local now = os.clock()
			CardPieceFx.moment("SauceTrail", root, false, 0)
			CardPieceFx.step(now + 0.03)
			local ink
			for _, part in shown().Pop do
				ink = if ink == nil or part.Size.X > ink.Size.X then part else ink
				expect(part.Position.Z).toBeGreaterThan(0.95) -- a padded chest's front, 1.85 with the vest, is the look's own
				expect(part.Position.Z).toBeLessThan(far - 0.5)
			end
			wide[i] = ink.Size.X / (far - ink.Position.Z) -- how wide it is on the screen
		end
		Workspace.CurrentCamera = before
		camera:Destroy()
		expect(wide[1]).toBeCloseTo(wide[3], 1)
		expect(wide[2]).toBeCloseTo(wide[3], 1)
		expect(wide[4]).toBeLessThan(wide[3])
	end)

	it("a thrown Curse colours the whole body it hits for a moment, but not your own", function()
		models({ "Pop", "Dab" })
		local character, root = body(Vector3.zero)
		local before, camera = Workspace.CurrentCamera, Instance.new("Camera")
		camera.Parent = Workspace
		camera.CFrame = CFrame.lookAt(Vector3.new(0, 3, 10), Vector3.new(0, 3, 0))
		Workspace.CurrentCamera = camera
		local function colour(): Highlight?
			local folder = Workspace:FindFirstChild("CardPieceFx")
			local found = folder and folder:FindFirstChild("CurseHit")
			return if found and found:IsA("Highlight") and found.Enabled then found else nil
		end
		local now = os.clock()
		CardPieceFx.moment("ButterFingers", root, false, 0)
		CardPieceFx.step(now + 0.02)
		local hit = colour() :: Highlight
		local adornee, clear, outline, depth = hit.Adornee, hit.FillTransparency, hit.OutlineTransparency, hit.DepthMode
		CardPieceFx.step(now + 0.2)
		local after = colour()
		CardPieceFx.stop()
		now = os.clock()
		CardPieceFx.moment("ButterFingers", root, true, 0)
		CardPieceFx.step(now + 0.02)
		local own, drops, star = colour(), #(shown().Dab or {}), shown().Pop
		Workspace.CurrentCamera = before
		camera:Destroy()
		expect(adornee).toBe(character)
		expect(clear).toBeCloseTo(0.52, 2)
		expect(outline).toBe(1)
		expect(depth).toBe(Enum.HighlightDepthMode.Occluded) -- nobody is seen through a wall
		expect(after).toBeNil()
		expect(own).toBeNil()
		expect(drops).toBeGreaterThan(3)
		expect(star).toBeNil()
	end)

	it("a thrown Curse still in the air hits nobody who is out by then, and nobody once the match is over", function()
		models({ "Pop", "Dab" })
		local character, root = body(Vector3.zero)
		local humanoid = Instance.new("Humanoid")
		humanoid.Parent = character
		local before, camera = Workspace.CurrentCamera, Instance.new("Camera")
		camera.Parent = Workspace
		camera.CFrame = CFrame.lookAt(Vector3.new(0, 3, 10), Vector3.new(0, 3, 0))
		Workspace.CurrentCamera = camera
		local function stars(meanwhile: () -> ()): number
			CardPieceFx.stop()
			local now = os.clock()
			CardPieceFx.moment("SauceTrail", root, false, 0.1)
			meanwhile()
			CardPieceFx.step(now + 0.13)
			return #(shown().Pop or {})
		end
		local hit = stars(function() end)
		local over = stars(CardPieceFx.clearWorn)
		local out = stars(function()
			humanoid.Health = 0
		end)
		Workspace.CurrentCamera = before
		camera:Destroy()
		expect(hit).toBeGreaterThan(0)
		expect(over).toBe(0)
		expect(out).toBe(0)
	end)

	it("puts off a Curse's look that is not on yet when its card is still in the air", function()
		local hand = Instance.new("Part")
		hand.Name = "LeftHand"
		hand.Anchored = true
		hand.CFrame = CFrame.new(-1, 3, 0)
		hand.Parent = body(Vector3.zero)
		local now = os.clock()
		CardPieceFx.wear(BOT, "ButterFingers", false, 1)
		CardPieceFx.wear(BOT, "ButterFingers", false, 1.5)
		CardPieceFx.step(now + 1.2)
		expect(shown().Butter).toBeNil()
		CardPieceFx.step(now + 1.7)
		expect(shown().Butter).never.toBeNil()
	end)

	it("knows which cards have a solid look whose models are here", function()
		expect(CardPieceFx.hasWorn("MoonShoes")).toBe(true)
		expect(CardPieceFx.hasWorn("VampireFangs")).toBe(false) -- no FangTop in this test's models
		expect(CardPieceFx.hasWorn("ButterFingers")).toBe(false) -- a Curse is never on the one who plays it
		expect(CardPieceFx.hasMoment("BananaDrop")).toBe(true)
		expect(CardPieceFx.hasMoment("MewingStreak")).toBe(false)
		expect(CardPieceFx.hasMoment("MoonShoes")).toBe(false)
	end)

	it("bursts on the near side of the gun in your hands, painted, then leaves nothing", function()
		models({ "Pop", "Tick" })
		local camera = Workspace.CurrentCamera :: Camera
		local gun = Instance.new("Model")
		local barrel = Instance.new("Part")
		barrel.Anchored = true
		barrel.Parent = gun
		local muzzle = Instance.new("Attachment")
		muzzle.Name = "Muzzle"
		muzzle.Position = Vector3.new(0, 1, -5)
		muzzle.Parent = barrel
		gun.WorldPivot = CFrame.identity
		gun.Parent = camera
		table.insert(made, gun)
		local before = camera.CFrame
		camera.CFrame = CFrame.new(-4, 5, 4) -- the gun well under and right of the crosshair
		CardPieceFx.hit("FF761C", 3, 0)
		local now = os.clock()
		CardPieceFx.step(now + 0.02)
		local stars = shown().Pop
		local side = Vector3.new(-0.35, 0.6, -3)
		local at = side + (camera.CFrame.Position - side).Unit * 1.7
		expect(#stars).toBe(3)
		local inked = false
		for _, star in stars do
			expect((star.Position - at).Magnitude).toBeLessThan(0.01)
			inked = inked or star.Color == Color3.fromHex("1A1A2E")
		end
		expect(inked).toBe(true)
		CardPieceFx.step(now + 1)
		expect(shown().Pop).toBeNil()

		-- A card that is taken away before it lands never bursts
		CardPieceFx.hit("FF761C", 3, 0.5)
		CardPieceFx.miss(os.clock() + 0.4)
		CardPieceFx.step(os.clock() + 0.52)
		expect(shown().Pop).toBeNil()
		-- One that broke before the card that was taken away still does
		CardPieceFx.hit("FF761C", 3, 0.5)
		CardPieceFx.miss(os.clock() + 1)
		CardPieceFx.step(os.clock() + 0.52)
		expect(#shown().Pop).toBe(3)
		CardPieceFx.step(os.clock() + 2)
		camera.CFrame = before
	end)

	it("is heard once as it lands, on your gun or on you, and never if it was taken away first", function()
		local heard: { string }, play = {}, Sfx.play
		Sfx.play = function(name: string): boolean
			table.insert(heard, name)
			return true
		end
		local now = os.clock()
		CardPieceFx.hit("FF761C", 3, 0.5)
		CardPieceFx.step(now + 0.4)
		local early = #heard
		CardPieceFx.step(now + 0.52)
		CardPieceFx.step(now + 0.56)
		CardPieceFx.hit("87CEFF", 5, 1, true)
		CardPieceFx.step(now + 1.1)
		CardPieceFx.hit("FF761C", 3, 2)
		CardPieceFx.miss(now + 1.9)
		CardPieceFx.step(now + 2.1)
		CardPieceFx.step(now + 4)
		Sfx.play = play
		expect(early).toBe(0)
		expect(heard).toEqual({ "CardSlam", "CardSlap" })
	end)

	it("draws nothing past the cull distance", function()
		local camera = Workspace.CurrentCamera :: Camera
		body(camera.CFrame.Position + Vector3.new(400, 0, 0))
		CardPieceFx.wear(BOT, "MoonShoes", false, 0)
		CardPieceFx.step(os.clock() + 1)
		expect(next(shown()) == nil).toBe(true)
	end)

	it("draws nothing on a body well behind the camera, and all of it once you turn round", function()
		local camera = Workspace.CurrentCamera :: Camera
		local before = camera.CFrame
		body(Vector3.zero)
		CardPieceFx.wear(BOT, "MoonShoes", false, 0)
		camera.CFrame = CFrame.lookAt(Vector3.new(0, 3, 40), Vector3.new(0, 3, 80))
		CardPieceFx.step(os.clock() + 1)
		expect(next(shown()) == nil).toBe(true)
		camera.CFrame = CFrame.lookAt(Vector3.new(0, 3, 40), Vector3.new(0, 3, 0))
		CardPieceFx.step(os.clock() + 1.1)
		expect(#shown().MoonBoot).toBe(1)
		camera.CFrame = before
	end)

	it("pops Bubble Wrap Armor's bubbles with the shield its player has left", function()
		models({ "WrapSleeve", "BubbleVest", "WrapStud", "WrapSpent" })
		local model = body(Vector3.zero)
		local torso = Instance.new("Part")
		torso.Name = "UpperTorso"
		torso.Anchored = true
		torso.CFrame = CFrame.new(0, 3, 0)
		torso.Parent = model
		model:SetAttribute("Shield", 30)
		CardPieceFx.wear(BOT, "BubbleWrapArmor", false, 0)
		local now = os.clock() + 2
		CardPieceFx.step(now)
		expect(#shown().BubbleVest).toBe(1)
		expect(#shown().WrapStud).toBe(12)
		model:SetAttribute("Shield", 15)
		CardPieceFx.step(now + 0.1)
		CardPieceFx.step(now + 0.4)
		expect(#shown().WrapStud).toBe(6)
		expect(#shown().WrapSpent).toBe(6) -- three in front, three on the back
	end)

	it("takes a plate off Paper Plate Armor for every ten health its player loses, and puts it back", function()
		models({ "PlateTaped", "PaperPlate", "PlateTape", "PlateScrap" })
		local model = body(Vector3.zero)
		local torso = Instance.new("Part")
		torso.Name = "UpperTorso"
		torso.Anchored = true
		torso.CFrame = CFrame.new(0, 3, 0)
		torso.Parent = model
		local humanoid = Instance.new("Humanoid")
		humanoid.MaxHealth = 140
		humanoid.Health = 140
		humanoid.Parent = model
		CardPieceFx.wear(BOT, "PaperPlateArmor", false, 0)
		local now = os.clock() + 2
		CardPieceFx.step(now)
		local all = #shown().PaperPlate
		expect(all).toBeGreaterThan(1)
		humanoid.Health = 110 -- three of the four: this body has only a chest, and arms and shoulders lose theirs first
		CardPieceFx.step(now + 0.1)
		CardPieceFx.step(now + 1)
		expect(#shown().PaperPlate).toBeLessThan(all)
		humanoid.Health = 140
		CardPieceFx.step(now + 1.1)
		CardPieceFx.step(now + 2)
		expect(#shown().PaperPlate).toBe(all)
	end)

	it("fills Hot Spring's tub round the feet of whoever stands still, and takes it away as they run", function()
		models({ "SpringTowel", "SpringTub", "SpringWater", "SpringSteam", "SpringHeart" })
		local model, root = body(Vector3.new(10, 0, 0))
		local humanoid = Instance.new("Humanoid")
		humanoid.Health = 50
		humanoid.Parent = model
		CardPieceFx.wear(BOT, "HotSpring", false, 0)
		local now = os.clock()
		for frame = 1, 80 do
			CardPieceFx.step(now + frame / 60)
		end
		local feet = root.Position - Vector3.yAxis * 3
		expect(#shown().SpringTub).toBe(1)
		expect((shown().SpringTub[1].Position - feet).Magnitude).toBeLessThan(1)
		expect(shown().SpringHeart).toBeNil() -- no healing yet
		humanoid.Health = 52.5
		CardPieceFx.step(now + 81 / 60)
		CardPieceFx.step(now + 90 / 60)
		expect(#shown().SpringHeart).toBe(1)
		for frame = 91, 110 do
			root.CFrame += Vector3.xAxis * 0.3
			CardPieceFx.step(now + frame / 60)
		end
		expect(shown().SpringTub).toBeNil()
		expect(shown().SpringHeart).toBeNil()
	end)

	it("shows your own Hot Spring without a gun up, and none of it once you are knocked out", function()
		models({ "SpringTowel", "SpringTub", "SpringWater", "SpringWave", "SpringHeart" })
		local model, root = body(Vector3.new(10, 0, 0))
		local humanoid = Instance.new("Humanoid")
		humanoid.Health = 50
		humanoid.Parent = model
		CardPieceFx.wear(BOT, "HotSpring", true, 0)
		local now = os.clock()
		for frame = 1, 80 do
			CardPieceFx.step(now + frame / 60)
		end
		local camera = Workspace.CurrentCamera :: Camera
		expect((shown().SpringTub[1].Position - root.Position).Magnitude).toBeLessThan(4)
		expect(#shown().SpringWave).toBe(1) -- on your screen, not on the body
		expect((shown().SpringWave[1].Position - camera.CFrame.Position).Magnitude).toBeLessThan(3)
		humanoid.Health = 0
		for frame = 81, 200 do
			CardPieceFx.step(now + frame / 60)
		end
		expect(shown().SpringTub).toBeNil()
		expect(shown().SpringWave).toBeNil()
	end)

	it("snaps Finger Guns' thumb with its player's own shots, nobody else's", function()
		models({ "FoamGun", "FoamThumb", "FoamMitt", "FoamCuff", "FoamBang" })
		local model = body(Vector3.zero)
		for _, name in { "LeftHand", "RightHand" } do
			local hand = Instance.new("Part")
			hand.Name = name
			hand.Anchored = true
			hand.CFrame = CFrame.new(0, 3, 0)
			hand.Parent = model
		end
		CardPieceFx.wear(BOT, "FingerGuns", false, 0)
		CardPieceFx.step(os.clock() + 0.02)
		CardActiveFx.onShot(BOT - 1)
		CardPieceFx.step(os.clock() + 0.02)
		expect(#shown().FoamGun).toBe(1)
		expect(shown().FoamBang).toBeNil()
		CardActiveFx.onShot(BOT)
		CardPieceFx.step(os.clock() + 0.02)
		expect(#shown().FoamBang).toBeGreaterThan(0)
	end)

	it("puts the sauce on a skin's own chest and back, and on its cape when it has one", function()
		models({ "Splat", "Dab" })
		local model = body(Vector3.zero)
		local torso = Instance.new("Part")
		torso.Name = "UpperTorso"
		torso.Anchored = true
		for _, name in { "Waist", "Neck", "RightShoulder" } do
			local joint = Instance.new("Attachment")
			joint.Name = name .. "RigAttachment"
			joint.Parent = torso
		end
		torso.Parent = model
		-- The skins' own numbers: a cape makes the part deeper to the back, so its joints are no longer in its middle
		for _, skin in
			{
				{
					size = Vector3.new(1.56, 2.27, 1.36),
					joint = -0.32,
					waist = -0.04,
					neck = 1.04,
					front = -0.7,
					back = 0.51,
				},
				{
					size = Vector3.new(1.24, 1.24, 0.94),
					joint = 0.01,
					waist = -0.55,
					neck = 0.52,
					front = -0.48,
					back = 0.49,
				},
			}
		do
			torso.Size = skin.size
			torso.CFrame = CFrame.new(0, 3, 0);
			(torso:FindFirstChild("WaistRigAttachment") :: Attachment).Position = Vector3.new(0, skin.waist, skin.joint);
			(torso:FindFirstChild("NeckRigAttachment") :: Attachment).Position = Vector3.new(0, skin.neck, skin.joint);
			(torso:FindFirstChild("RightShoulderRigAttachment") :: Attachment).Position =
				Vector3.new(0.5, skin.neck - 0.2, skin.joint)
			CardPieceFx.stop()
			CardPieceFx.wear(BOT, "SauceTrail", false, 0)
			CardPieceFx.step(os.clock() + 2)
			local front, back = math.huge, -math.huge
			for _, splat in shown().Splat do
				front, back = math.min(front, splat.Position.Z), math.max(back, splat.Position.Z)
				expect(splat.Position.Y - 3).toBeGreaterThan((skin.waist + skin.neck) / 2 - 0.1)
			end
			expect(math.abs(front - skin.front)).toBeLessThan(0.05)
			expect(math.abs(back - skin.back)).toBeLessThan(0.05)
		end
	end)

	it("keeps the vest's bubbles as wide as the chest asks, however deep the skin is", function()
		models({ "WrapSleeve", "BubbleVest", "WrapStud" })
		local model = body(Vector3.zero)
		local torso = Instance.new("Part")
		torso.Name = "UpperTorso"
		torso.Anchored = true
		torso.Size = Vector3.new(1, 1.5, 1.35) -- a cape makes it this deep
		torso.CFrame = CFrame.new(0, 3, 0)
		local rig: { [string]: Vector3 } =
			{ Waist = Vector3.yAxis * -0.6, Neck = Vector3.yAxis * 0.6, RightShoulder = Vector3.xAxis * 0.46 }
		for name, position in rig do
			local joint = Instance.new("Attachment")
			joint.Name = name .. "RigAttachment"
			joint.Position = position
			joint.Parent = torso
		end
		torso.Parent = model
		CardPieceFx.wear(BOT, "BubbleWrapArmor", false, 0)
		CardPieceFx.step(os.clock() + 2)
		for _, dome in shown().WrapStud do
			expect(dome.Size.Z * 0.29).toBeLessThan(0.66 * 1.22 * 0.46) -- its width, and how far apart they are
		end
		expect(#shown().WrapStud).toBe(12)
	end)

	it("keeps the sleeve as thick as the arm when a stray triangle makes the skin's part deeper", function()
		models({ "WrapSleeve", "WrapSleeveFull" })
		local model = body(Vector3.zero)
		local arm = Instance.new("Part")
		arm.Name, arm.Anchored, arm.Size, arm.CFrame =
			"LeftLowerArm", true, Vector3.new(0.6, 0.62, 0.54), CFrame.new(-1, 3, 0)
		for joint, y in { Wrist = -0.176, Elbow = 0.176 } :: { [string]: number } do
			local spot = Instance.new("Attachment")
			spot.Name, spot.Position = "Left" .. joint .. "RigAttachment", Vector3.yAxis * y
			spot.Parent = arm
		end
		arm.Parent = model
		CardPieceFx.wear(BOT, "BubbleWrapArmor", false, 0)
		local now = os.clock() + 2
		CardPieceFx.step(now)
		local before = shown().WrapSleeveFull[1].Size
		arm.Size = Vector3.new(0.672, 0.775, 0.646) -- Capy Bara-Ba's since #264, his arm did not change
		CardPieceFx.step(now + 0.1)
		local after = shown().WrapSleeveFull[1].Size
		expect(after.X / before.X).toBeLessThan(1.06)
		expect(after.X / before.X).toBeGreaterThan(0.99)
	end)

	it(
		"makes the sleeves and the shoulder pads wider on Roblox's own body: its arms are square, a skin's are round",
		function()
			models({ "WrapSleeve", "WrapSleeveFull", "PadSleeve", "PuffArm", "PaperPlate" })
			local model = body(Vector3.zero)
			local function limb(name: string, size: Vector3, at: Vector3, joint: string, spot: Vector3): BasePart
				local part = Instance.new("Part")
				part.Name, part.Size, part.CFrame, part.Anchored = name, size, CFrame.new(at), true
				local attachment = Instance.new("Attachment")
				attachment.Name, attachment.Position = joint, spot
				attachment.Parent = part
				part.Parent = model
				return part
			end
			local hands: { [string]: BasePart } = {}
			for side, out in { Left = -1, Right = 1 } :: { [string]: number } do
				limb(
					side .. "UpperArm",
					Vector3.new(1, 1.17, 1),
					Vector3.new(1.5 * out, 3.2, 0),
					side .. "ShoulderRigAttachment",
					Vector3.new(-0.5 * out, 0.39, 0)
				)
				limb(side .. "LowerArm", Vector3.new(1, 1.05, 1), Vector3.new(1.5 * out, 2.5, 0), "Other", Vector3.zero)
				hands[side] =
					limb(side .. "Hand", Vector3.new(1, 0.3, 1), Vector3.new(1.5 * out, 1.9, 0), "Other", Vector3.zero)
			end
			local function arms(cardId: string, name: string): { BasePart }
				CardPieceFx.clearWorn(BOT)
				CardPieceFx.wear(BOT, cardId, false, 0)
				CardPieceFx.step(os.clock() + 2)
				return shown()[name]
			end
			local sleeve = arms("BubbleWrapArmor", "WrapSleeveFull")[1].Size
			local pad = arms("ThiccSkin", "PuffArm")[1].Size
			local function shoulderPlate(): number -- the highest plate out by an arm
				local top = -math.huge
				for _, plate in arms("PaperPlateArmor", "PaperPlate") do
					if math.abs(plate.Position.X) > 0.8 then
						top = math.max(top, plate.Position.Y)
					end
				end
				return top
			end
			local round = shoulderPlate()
			for side, hand in hands do
				local grip = Instance.new("Attachment") -- the stock body has one, our skins don't (ViewmodelArms)
				grip.Name = side .. "GripAttachment"
				grip.Parent = hand
			end
			local wraps = arms("BubbleWrapArmor", "WrapSleeveFull")
			expect(#wraps).toBe(2)
			for _, wide in wraps do
				expect(wide.Size.X / sleeve.X * 0.92).toBeGreaterThan(1.22) -- measured: no corner comes through, also with no air left
				expect(wide.Size.Y).toBeCloseTo(sleeve.Y, 3)
			end
			local pads = arms("ThiccSkin", "PuffArm")
			expect(#pads).toBe(2)
			for _, wide in pads do
				expect(wide.Size.X / pad.X).toBeGreaterThan(1.26)
				expect(math.abs(wide.Position.X)).toBeCloseTo(1.5, 1) -- round the arm, not beside it
			end
			expect(shoulderPlate() - round).toBeGreaterThan(0.15) -- on top of the square arm, not sunk into it
		end
	)

	it(
		"puts your sleeves on both forearms of the arms that hold the gun, bubbles towards you, as big as the arm",
		function()
			models({ "WrapSleeve", "WrapDome" })
			body(Vector3.zero)
			local camera = Workspace.CurrentCamera :: Camera
			local gun, arms = Instance.new("Model"), Instance.new("Model")
			arms.Name = "Arms"
			arms.Parent = gun
			local function forearm(name: string, at: CFrame): BasePart
				local part = Instance.new("Part")
				part.Name = name
				part.Size = Vector3.new(0.6, 0.62, 0.54) * 0.25
				part.CFrame = at
				for joint, y in { Wrist = -0.07, Elbow = 0.07 } :: { [string]: number } do
					local spot = Instance.new("Attachment")
					spot.Name = string.gsub(name, "LowerArm", "") .. joint .. "RigAttachment"
					spot.Position = Vector3.new(0, y, 0)
					spot.Parent = part
				end
				part.Parent = arms
				return part
			end
			local eye = camera.CFrame
			local left = forearm("LeftLowerArm", eye * CFrame.new(-0.4, 0, -1) * CFrame.Angles(0, 2, 0.3))
			forearm("RightLowerArm", eye * CFrame.new(0.4, -0.3, -1) * CFrame.Angles(0.5, -1, 0))
			gun.Parent = camera
			table.insert(made, gun)
			CardPieceFx.wear(BOT, "BubbleWrapArmor", true, 0)
			CardPieceFx.step(os.clock() + 1)
			local sleeves, domes = shown().WrapSleeve, shown().WrapDome
			expect(#sleeves).toBe(2)
			expect(#domes).toBe(12)
			local nearest = math.huge
			for _, sleeve in sleeves do
				nearest = math.min(nearest, (sleeve.Position - left.Position).Magnitude)
				expect(sleeve.Size.X).toBeCloseTo(0.25, 1)
			end
			expect(nearest).toBeCloseTo(0, 3)
			for _, dome in domes do
				local arm = if (dome.Position - left.Position).Magnitude < 0.3
					then left
					else arms:FindFirstChild("RightLowerArm") :: BasePart
				local to = (eye.Position - arm.Position).Unit
				expect((dome.Position - arm.Position):Dot(to)).toBeGreaterThan(0)
			end
			-- No arms yet: nothing in the air
			arms:Destroy()
			CardPieceFx.step(os.clock() + 1.1)
			expect(next(shown()) == nil).toBe(true)
		end
	)

	it("bursts a card for yourself at the screen's bottom edge, with a gun up or without", function()
		models({ "Pop", "Tick" })
		CardPieceFx.hit("87CEFF", 5, 0, true)
		CardPieceFx.step(os.clock() + 0.02)
		local camera = Workspace.CurrentCamera :: Camera
		expect(#shown().Pop).toBe(3)
		local at = camera.CFrame:PointToObjectSpace(shown().Pop[1].Position)
		expect(at.X).toBeLessThan(0)
		expect(at.Y / -at.Z / math.tan(math.rad(camera.FieldOfView) / 2)).toBeLessThan(-0.8)
	end)

	it("puts your own looks on the gun the camera holds, and on nothing while there is none", function()
		body(Vector3.zero)
		CardPieceFx.wear(BOT, "Zoomies", true, 0)
		CardPieceFx.step(os.clock() + 1)
		expect(next(shown()) == nil).toBe(true)
		local gun = Instance.new("Model")
		local mesh = Instance.new("Part")
		mesh.CFrame = CFrame.new(0, 50, 0)
		mesh.Parent = gun
		gun.Parent = Workspace.CurrentCamera
		table.insert(made, gun)
		CardPieceFx.step(os.clock() + 1.1)
		expect((shown().SpeedFin[1].Position - Vector3.new(0, 50, 0)).Magnitude).toBeLessThan(5)
	end)
end)
