--!strict
-- The gun that a played card changes (#138): the fried gun with its flame, the big magazine with its bolts.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local Workspace = game:GetService("Workspace")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local CardGunFx = require(StarterPlayer.StarterPlayerScripts.Client.vfx.CardGunFx)
local CardGunLook = require(StarterPlayer.StarterPlayerScripts.Client.vfx.CardGunLook)
local CardPieceFx = require(StarterPlayer.StarterPlayerScripts.Client.vfx.CardPieceFx)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local beforeEach = JestGlobals.beforeEach
local afterEach = JestGlobals.afterEach

local made: { Instance } = {}
local images = table.clone(CardGunFx.Images)

local function model(name: string, parts: { string }, parent: Instance): Model
	local m = Instance.new("Model")
	m.Name = name
	for i, partName in parts do
		local part = Instance.new("Part")
		part.Name = partName
		part.Anchored = true
		part.Size = Vector3.one
		part.CFrame = CFrame.new(0, i - 1, 0)
		part.Parent = m
	end
	m.WorldPivot = CFrame.identity
	m.Parent = parent
	table.insert(made, m)
	return m
end

local WHO = -7 -- a combatant id

-- Draws a few frames at `elapsed`, past the ones the plain gun stays under a fried one
local function settle(elapsed: number)
	for _ = 1, 4 do
		CardGunFx.stepAt(WHO, elapsed)
	end
end

local function newGun(): Model
	local gun = model("ChickenBlaster", { "Mesh" }, Workspace)
	local muzzle = Instance.new("Attachment")
	muzzle.Name = "Muzzle"
	muzzle.Parent = gun:FindFirstChild("Mesh")
	return gun
end

describe("CardGunFx", function()
	beforeEach(function()
		local folder = Instance.new("Folder")
		folder.Name = "CardModels"
		folder.Parent = ReplicatedStorage
		table.insert(made, folder)
		model("ChickenBlasterFried", { "Mesh" }, folder)
		model("BigMag", { "Mesh", "Bolt1", "Bolt2" }, folder)
		model("Flame", { "Core", "Tongue1", "Tongue2", "Tongue3", "Tip1", "Tip2" }, folder)
		for name in CardGunFx.Images do
			CardGunFx.Images[name] = "rbxassetid://1"
		end
	end)

	afterEach(function()
		CardGunFx.stop()
		CardPieceFx.stop()
		for _, instance in made do
			instance:Destroy()
		end
		table.clear(made)
		for name, id in images do
			CardGunFx.Images[name] = id
		end
	end)

	it("is ready only for a card whose models and pictures are here", function()
		expect(CardGunFx.ready("ExtraCrispy")).toBe(true)
		expect(CardGunFx.ready("BiggerMag")).toBe(true)
		expect(CardGunFx.ready("Zoomies")).toBe(false)
		CardGunFx.Images.crumb = ""
		expect(CardGunFx.ready("ExtraCrispy")).toBe(false)
		expect(CardGunFx.ready("BiggerMag")).toBe(true)
		CardGunFx.Images.crumb = "rbxassetid://1"
		(ReplicatedStorage:FindFirstChild("CardModels") :: any).Flame:Destroy()
		expect(CardGunFx.ready("ExtraCrispy")).toBe(false)
	end)

	it("keeps a phone at 32 live particles or fewer, and under the phone cap with six players", function()
		for _, cardId in { "ExtraCrispy", "BiggerMag" } do
			expect(CardGunFx.live(cardId, true)).toBeLessThanOrEqual(32)
			expect(CardGunFx.live(cardId, true) * 6).toBeLessThanOrEqual(360)
			expect(CardGunFx.live(cardId, false) * 6).toBeLessThanOrEqual(900)
		end
	end)

	it("swaps the plain gun for the fried one, and puts the plain one back on cancel", function()
		local gun = newGun()
		local plain = gun:FindFirstChild("Mesh") :: BasePart
		CardGunFx.play("ExtraCrispy", WHO, false, 0, function()
			return gun
		end)
		CardGunFx.stepAt(WHO, 0)
		expect(plain.Transparency).toBe(0)
		CardGunFx.stepAt(WHO, CardGunLook.REVEAL + 0.01)
		expect(gun:FindFirstChild("CardChanged")).never.toBeNil()
		expect(plain.Transparency).toBe(0) -- a phone draws a new mesh a frame late: the hand must not be empty
		CardGunFx.stepAt(WHO, CardGunLook.REVEAL + 1) -- a slow frame later it still might
		expect(plain.Transparency).toBe(0)
		settle(CardGunLook.REVEAL + 1)
		expect(plain.Transparency).toBe(1)
		CardGunFx.cancel(WHO)
		expect(plain.Transparency).toBe(0)
		expect(gun:FindFirstChild("CardChanged")).toBeNil()
	end)

	it("gives the plain gun back as a newer card lands, and changes it again once a Curse is over", function()
		local gun = newGun()
		local plain = gun:FindFirstChild("Mesh") :: BasePart
		for _, cardId in { "ExtraCrispy", "BiggerMag" } do
			CardGunFx.play(cardId, WHO, false, 0, function()
				return gun
			end)
			CardPieceFx.wear(WHO, cardId, false, 0)
			settle(1)
			expect(plain.Transparency).toBe(if cardId == "ExtraCrispy" then 1 else 0)
			local count = 0
			for _, child in gun:GetChildren() do
				count += if child.Name == "CardChanged" then 1 else 0
			end
			expect(count).toBe(1) -- the magazine took the crust off
		end
		CardPieceFx.wear(WHO, "SauceTrail", false, 0) -- without its model here: no look, so nothing changes
		settle(1)
		expect(gun:FindFirstChild("CardChanged")).never.toBeNil()
		CardPieceFx.wear(WHO, "MelonHead", false, 0)
		settle(1)
		expect(gun:FindFirstChild("CardChanged")).toBeNil()
		expect(plain.Transparency).toBe(0)
		CardPieceFx.unwear(WHO, "MelonHead")
		settle(1)
		expect(gun:FindFirstChild("CardChanged")).never.toBeNil()
	end)

	it("leaves a gun visible that has no fried model, and sets the flame on it", function()
		local gun = newGun()
		gun.Name = "NoodleSniper"
		CardGunFx.play("ExtraCrispy", WHO, true, 0, function()
			return gun
		end)
		settle(1)
		expect((gun:FindFirstChild("Mesh") :: BasePart).Transparency).toBe(0)
		expect((Workspace:FindFirstChild("CardGunFx") :: BasePart):FindFirstChild("Flame")).never.toBeNil()
	end)

	it("marks the gun while a card's look is on it, so its reload leaves out the toss", function()
		local gun = newGun()
		local function current(): Model?
			return gun
		end
		CardGunFx.play("BiggerMag", WHO, false, 0, current)
		CardGunFx.stepAt(WHO, 0)
		expect(gun:GetAttribute("CardChanged")).toBeNil()
		settle(1)
		expect(gun:GetAttribute("CardChanged")).toBe("BiggerMag")
		CardGunFx.cancel(WHO)
		expect(gun:GetAttribute("CardChanged")).toBeNil()
	end)

	it("hangs the magazine on the plain gun, which stays visible", function()
		local gun = newGun()
		CardGunFx.play("BiggerMag", WHO, false, 0, function()
			return gun
		end)
		CardGunFx.stepAt(WHO, CardGunLook.REVEAL + 0.01)
		expect((gun:FindFirstChild("Mesh") :: BasePart).Transparency).toBe(0)
		expect(gun:FindFirstChild("CardChanged")).never.toBeNil()
	end)

	it("leans the magazine out from behind your own arm, and lets it hang straight on other players' guns", function()
		for _, own in { true, false } do
			local gun = newGun()
			CardGunFx.play("BiggerMag", WHO, own, 0, function()
				return gun
			end)
			CardGunFx.stepAt(WHO, CardGunLook.REVEAL + 1)
			local magazine = (gun:FindFirstChild("CardChanged") :: Model):FindFirstChild("Mesh") :: BasePart
			expect(magazine.CFrame.UpVector.X > 0.5).toBe(own)
			CardGunFx.cancel(WHO)
		end
	end)

	it(
		"burns with a solid flame on top of your gun, the embers leave it higher up, and it goes with the card",
		function()
			local gun = newGun()
			CardGunFx.play("ExtraCrispy", WHO, true, 0, function()
				return gun
			end)
			CardGunFx.stepAt(WHO, 2)
			local rig = Workspace:FindFirstChild("CardGunFx") :: BasePart
			local flame = rig:FindFirstChild("Flame") :: Model
			local muzzle = (gun:FindFirstChild("Muzzle", true) :: Attachment).WorldPosition
			local core = flame:FindFirstChild("Core") :: BasePart
			local own = CardGunLook.OWN_FLAME
			-- The test's core is 1 stud wide with its middle on the model's root
			expect(core.Size.X).toBeCloseTo(own.size, 3)
			expect(core.Position.X).toBeCloseTo(muzzle.X, 3)
			expect(core.Position.Y).toBeCloseTo(muzzle.Y + own.up, 3)
			expect(core.Position.Z).toBeCloseTo(muzzle.Z + own.back, 3)
			expect(rig.Position.Y).toBeGreaterThan(muzzle.Y + 0.5)
			expect((flame:FindFirstChild("Tongue1") :: BasePart).Size.Y).never.toBe(1)
			CardGunFx.cancel(WHO)
			expect(Workspace:FindFirstChild("CardGunFx")).toBeNil()
		end
	)

	it("burns bigger on another player's gun, right on the muzzle", function()
		local gun = newGun()
		CardGunFx.play("ExtraCrispy", WHO, false, 0, function()
			return gun
		end)
		CardGunFx.stepAt(WHO, 1)
		local rig = Workspace:FindFirstChild("CardGunFx") :: BasePart
		local core = (rig:FindFirstChild("Flame") :: Model):FindFirstChild("Core") :: BasePart
		expect(core.Size.X).toBeGreaterThan(CardGunLook.OWN_FLAME.size * 2)
		expect((core.Position - (gun:FindFirstChild("Muzzle", true) :: Attachment).WorldPosition).Magnitude).toBeCloseTo(
			0,
			3
		)
	end)

	it("turns its good side to you: the flame faces the way your gun does", function()
		local gun = newGun()
		CardGunFx.play("ExtraCrispy", WHO, true, 0, function()
			return gun
		end)
		local looks: { Vector3 } = {}
		for turn = 0, 1 do
			gun:PivotTo(CFrame.Angles(0, turn * math.pi / 2, 0))
			CardGunFx.stepAt(WHO, 2)
			local rig = Workspace:FindFirstChild("CardGunFx") :: BasePart
			local core = (rig:FindFirstChild("Flame") :: Model):FindFirstChild("Core") :: BasePart
			looks[turn + 1] = core.CFrame.LookVector
		end
		expect(math.abs(looks[1]:Dot(looks[2]))).toBeLessThan(0.3) -- a quarter turn apart
	end)

	it("keeps the look on through a second copy, until that copy's own flash covers the gun", function()
		local gun = newGun()
		local plain = gun:FindFirstChild("Mesh") :: BasePart
		local function current(): Model?
			return gun
		end
		CardGunFx.play("ExtraCrispy", WHO, true, 0, current)
		settle(1)
		CardGunFx.play("ExtraCrispy", WHO, true, 5, current)
		CardGunFx.stepAt(WHO, 5)
		expect(plain.Transparency).toBe(1)
		expect(gun:FindFirstChild("CardChanged")).never.toBeNil()
		-- Its hit: the plain gun with a bright rim, then the fried one again. Its clock starts over there.
		CardGunFx.stepAt(WHO, 5 + CardGunLook.CONTACT + 0.025)
		expect(gun:FindFirstChild("CardGunFlash")).never.toBeNil()
		CardGunFx.stepAt(WHO, CardGunLook.REVEAL + 0.01)
		expect(plain.Transparency).toBe(0)
		settle(CardGunLook.REVEAL + 0.01)
		expect(plain.Transparency).toBe(1)
	end)

	it("never fills the gun with one flat colour, and gives it its own shape back after the squash", function()
		local gun = newGun()
		local plain = gun:FindFirstChild("Mesh") :: BasePart
		CardGunFx.play("Zoomies", WHO, true, 0, function()
			return gun
		end)
		local squashed = false
		for frame = 0, 60 do
			CardGunFx.stepAt(WHO, frame / 60)
			local flash = gun:FindFirstChild("CardGunFlash")
			if flash and flash:IsA("Highlight") then
				expect(flash.FillTransparency).toBe(1)
			end
			squashed = squashed or plain.Size.Z < 0.9
		end
		expect(squashed).toBe(true)
		expect(plain.Size).toBe(Vector3.one)
		expect(plain.CFrame).toBe(CFrame.identity)
		-- A swap in the middle of the squash
		CardGunFx.stepAt(WHO, CardGunLook.CONTACT + 0.03)
		expect(plain.Size.Z).toBeLessThan(0.9)
		CardGunFx.cancel(WHO)
		expect(plain.Size).toBe(Vector3.one)
	end)

	it("gives the gun of a card that leaves nothing on it the same hit, in the colour it is given", function()
		local gun = newGun()
		CardGunFx.play("BubbleWrapArmor", WHO, true, 0, function()
			return gun
		end, "4FB2FF")
		CardGunFx.stepAt(WHO, CardGunLook.CONTACT + 0.01)
		local rim = gun:FindFirstChild("CardGunFlash") :: Highlight
		expect(rim).never.toBeNil()
		expect(rim.FillTransparency).toBe(1)
		expect(rim.OutlineColor.B > rim.OutlineColor.R).toBe(true)
		CardGunFx.stepAt(WHO, CardGunLook.DONE)
		expect(gun:FindFirstChild("CardGunFlash")).toBeNil()
		expect(CardGunFx.hits("BubbleWrapArmor")).toBe(true)
		expect(CardGunFx.hits("ExtraCrispy")).toBe(CardGunFx.ready("ExtraCrispy"))
	end)

	it("gives the gun its own shape back after two different cards hit it together", function()
		-- Both ways round: the card that lands second must also be the one that lets go last, in one of them
		for _, order in { { "Zoomies", "MoonShoes" }, { "MoonShoes", "Zoomies" } } do
			local gun = newGun()
			local plain = gun:FindFirstChild("Mesh") :: BasePart
			for _, cardId in order do
				CardGunFx.play(cardId, WHO, true, 0, function()
					return gun
				end)
				CardGunFx.stepAt(WHO, CardGunLook.CONTACT + 0.03) -- the next one lands on a gun already squashed
			end
			expect(plain.Size.Z).toBeLessThan(0.9)
			CardGunFx.stepAt(WHO, CardGunLook.DONE + 0.1)
			expect(plain.Size).toBe(Vector3.one)
			expect(plain.CFrame).toBe(CFrame.identity)
			CardGunFx.cancel(WHO)
		end
	end)

	it("does not hit the gun with a card that was taken away first, but keeps what it leaves", function()
		local gun = newGun()
		local plain = gun:FindFirstChild("Mesh") :: BasePart
		CardGunFx.play("ExtraCrispy", WHO, true, 0, function()
			return gun
		end)
		CardGunFx.miss(WHO, os.clock() + CardGunLook.CONTACT - 0.1)
		CardGunFx.stepAt(WHO, CardGunLook.CONTACT + 0.03)
		expect(gun:FindFirstChild("CardGunFlash")).toBeNil()
		expect(plain.Size).toBe(Vector3.one)
		CardGunFx.stepAt(WHO, 1)
		expect(gun:FindFirstChild("CardChanged")).never.toBeNil()
		-- One that has already hit goes on
		CardGunFx.cancel(WHO)
		CardGunFx.play("Zoomies", WHO, true, 0, function()
			return gun
		end)
		CardGunFx.miss(WHO, os.clock() + CardGunLook.CONTACT + 0.05)
		CardGunFx.stepAt(WHO, CardGunLook.CONTACT + 0.03)
		expect(plain.Size.Z).toBeLessThan(0.9)
	end)

	it("leaves the arms where they are on a gun whose pivot hangs on one of its parts", function()
		local gun = newGun()
		local plain = gun:FindFirstChild("Mesh") :: BasePart
		plain.PivotOffset = CFrame.new(0, 0, 2)
		gun.PrimaryPart = plain
		local arms = Instance.new("Model")
		arms.Name = "Arms"
		local hand = Instance.new("Part")
		hand.Parent = arms
		arms.Parent = gun
		gun:PivotTo(CFrame.identity)
		local rest = hand.CFrame
		CardGunFx.play("Zoomies", WHO, true, 0, function()
			return gun
		end)
		for frame = 0, 60 do
			gun:PivotTo(CFrame.identity) -- as Viewmodel does every frame
			CardGunFx.stepAt(WHO, frame / 60)
			expect((hand.Position - rest.Position).Magnitude).toBeLessThan(1e-3)
		end
	end)

	it("moves to the new gun after a weapon swap or a respawn, with no gun in between", function()
		local first = newGun()
		local second = newGun()
		local current: Model? = first
		CardGunFx.play("ExtraCrispy", WHO, false, 0, function()
			return current
		end)
		CardGunFx.stepAt(WHO, 1)
		current = nil
		CardGunFx.stepAt(WHO, 1.05)
		current = second
		CardGunFx.stepAt(WHO, 1.1)
		expect((second:FindFirstChild("Mesh") :: BasePart).Transparency).toBe(0)
		settle(1.1)
		expect((first:FindFirstChild("Mesh") :: BasePart).Transparency).toBe(0)
		expect(first:FindFirstChild("CardChanged")).toBeNil()
		expect((second:FindFirstChild("Mesh") :: BasePart).Transparency).toBe(1)
	end)
end)
