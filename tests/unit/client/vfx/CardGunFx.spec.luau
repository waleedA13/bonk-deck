--!strict
-- The gun that a played card changes (#138): the fried gun with its flame, the big magazine with its bolts.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local Workspace = game:GetService("Workspace")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local CardGunFx = require(StarterPlayer.StarterPlayerScripts.Client.vfx.CardGunFx)
local CardGunLook = require(StarterPlayer.StarterPlayerScripts.Client.vfx.CardGunLook)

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
		CardGunFx.Images.flame = ""
		expect(CardGunFx.ready("ExtraCrispy")).toBe(false)
		expect(CardGunFx.ready("BiggerMag")).toBe(true)
		CardGunFx.Images.flame = "rbxassetid://1"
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
		expect(plain.Transparency).toBe(1)
		expect(gun:FindFirstChild("CardChanged")).never.toBeNil()
		CardGunFx.cancel(WHO)
		expect(plain.Transparency).toBe(0)
		expect(gun:FindFirstChild("CardChanged")).toBeNil()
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

	it("stands the flame on the muzzle, not under it", function()
		local gun = newGun()
		for _, own in { true, false } do
			CardGunFx.play("ExtraCrispy", WHO, own, 0, function()
				return gun
			end)
			CardGunFx.stepAt(WHO, 1)
			local muzzle = (gun:FindFirstChild("Muzzle", true) :: Attachment).WorldPosition
			local rig = Workspace:FindFirstChild("CardGunFx") :: BasePart
			-- The fire's root is 0.38 of the picture under its middle, and a particle is drawn twice its Size across
			local drawn = 2 * (rig:FindFirstChild("flame") :: ParticleEmitter).Size.Keypoints[1].Value
			expect(rig.Position.Y - 0.38 * drawn).toBeCloseTo(muzzle.Y, 3)
			CardGunFx.cancel(WHO)
		end
	end)

	it("burns with a solid flame: every piece starts at the muzzle, and it goes with the card", function()
		local gun = newGun()
		CardGunFx.play("ExtraCrispy", WHO, true, 0, function()
			return gun
		end)
		CardGunFx.stepAt(WHO, 1)
		local rig = Workspace:FindFirstChild("CardGunFx") :: BasePart
		local flame = rig:FindFirstChild("Flame") :: Model
		local muzzle = (gun:FindFirstChild("Muzzle", true) :: Attachment).WorldPosition
		local core = flame:FindFirstChild("Core") :: BasePart
		-- The test's core is 1 stud high with its middle on the model's root
		expect(core.Position.X).toBeCloseTo(muzzle.X, 3)
		expect(core.Position.Y).toBeCloseTo(muzzle.Y, 3)
		expect((flame:FindFirstChild("Tongue1") :: BasePart).Size.Y).never.toBe(1)
		CardGunFx.cancel(WHO)
		expect(Workspace:FindFirstChild("CardGunFx")).toBeNil()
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
		expect((first:FindFirstChild("Mesh") :: BasePart).Transparency).toBe(0)
		expect(first:FindFirstChild("CardChanged")).toBeNil()
		expect((second:FindFirstChild("Mesh") :: BasePart).Transparency).toBe(1)
	end)
end)
