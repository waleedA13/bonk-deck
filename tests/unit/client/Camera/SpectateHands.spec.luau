--!strict
-- The hands of the fighter you watch (#265): their arms and gun in front of your camera although their body is hidden, the
-- gun they hold, a kick for each of their shots, and nothing left once they are out.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local Workspace = game:GetService("Workspace")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Client = StarterPlayer.StarterPlayerScripts.Client
local SpectateHands = require(Client.Camera.SpectateHands)
local CardPieceFx = require(Client.vfx.CardPieceFx)
local ViewmodelArms = require(Client.vfx.Viewmodel.ViewmodelArms)
local Types = require(ReplicatedStorage.Shared.Types)
local WeaponConfig = require(ReplicatedStorage.Shared.Weapons.WeaponConfig)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local beforeEach = JestGlobals.beforeEach
local afterEach = JestGlobals.afterEach

local camera: Camera
local made: { Instance } = {}

local function limb(model: Model, name: string, joints: { [string]: number })
	local part = Instance.new("Part")
	part.Name = name
	part.Size = Vector3.new(0.8, 1, 0.8)
	part.LocalTransparencyModifier = 1 -- as Spectate leaves the watched body
	for joint, y in joints do
		local a = Instance.new("Attachment")
		a.Name = joint
		a.Position = Vector3.new(0, y, 0)
		a.Parent = part
	end
	part.Parent = model
end

-- A body somebody fights in: arms and Humanoid, hidden by Spectate.
local function fighter(): Model
	local model = Instance.new("Model")
	for _, side in { "Right", "Left" } do
		limb(model, side .. "Hand", { [side .. "WristRigAttachment"] = 0.12, [side .. "GripAttachment"] = -0.15 })
		limb(model, side .. "LowerArm", { [side .. "WristRigAttachment"] = -0.5, [side .. "ElbowRigAttachment"] = 0.2 })
		limb(model, side .. "UpperArm", { [side .. "ElbowRigAttachment"] = -0.35 })
	end
	Instance.new("Humanoid").Parent = model
	model:SetAttribute("InRound", true)
	model.Parent = Workspace
	table.insert(made, model)
	return model
end

-- What the server publishes on a Player.
local function player(weapon: string): Instance
	local signals = Instance.new("Folder")
	signals:SetAttribute("Weapon", weapon)
	signals:SetAttribute("InRound", true)
	table.insert(made, signals)
	return signals
end

local function shot(attacker: number, weapon: string): Types.ShotFiredPayload
	return {
		shotId = 1,
		attacker = attacker,
		weaponId = weapon,
		origin = Vector3.zero,
		direction = -Vector3.zAxis,
		endPosition = Vector3.new(0, 0, -20),
		hit = "None",
		startedAt = 0,
	} :: any
end

local function shown(): Model?
	return camera:FindFirstChildWhichIsA("Model", true)
end

local function gun(): string?
	local model = shown()
	return if model then model.Name else nil
end

local function pivot(): CFrame
	local model = shown()
	assert(model, "hands are up")
	return camera.CFrame:ToObjectSpace(model:GetPivot())
end

beforeEach(function()
	camera = Instance.new("Camera")
	camera.CFrame = CFrame.new(5, 10, 5) * CFrame.Angles(0, 1, 0)
	camera.Parent = Workspace
end)

afterEach(function()
	SpectateHands.clear()
	for _, item in made do
		item:Destroy()
	end
	table.clear(made)
	camera:Destroy()
end)

describe("SpectateHands.draw", function()
	it("shows the watched fighter's arms and gun in front of the camera, though their body is hidden", function()
		SpectateHands.draw(camera, 1, fighter(), player("StarterPistol"))
		local model = shown()
		local arms = model and model:FindFirstChild("Arms")
		assert(model and arms, "arms")
		for _, name in ViewmodelArms.PARTS do
			expect(arms:FindFirstChild(name)).never.toBeNil()
		end
		for _, part in model:GetDescendants() do
			if part:IsA("BasePart") then
				expect(part.LocalTransparencyModifier).toBe(0)
				expect(part.Anchored).toBe(true)
				expect(part.CanQuery).toBe(false)
			end
		end
		local at = pivot().Position
		expect(at.Z < -0.3).toBe(true)
		expect(at.X > 0).toBe(true) -- low and right, like your own
		expect(at.Y < 0).toBe(true)
	end)

	it("holds the gun that player holds, and swaps it when they do", function()
		local body, signals = fighter(), player("NoodleSniper")
		SpectateHands.draw(camera, 1, body, signals)
		expect(gun()).toBe("Hands_NoodleSniper")
		signals:SetAttribute("Weapon", "StarterPistol")
		SpectateHands.draw(camera, 1.02, body, signals)
		expect(gun()).toBe("Hands_NoodleSniper") -- on its way down
		SpectateHands.draw(camera, 1.02 + WeaponConfig.SwapSeconds, body, signals)
		expect(gun()).toBe("Hands_StarterPistol")
	end)

	it("is that gun's own model, not the stand-in", function()
		local weapons = ReplicatedStorage:FindFirstChild("Weapons") or Instance.new("Folder")
		if not weapons.Parent then
			weapons.Name = "Weapons"
			weapons.Parent = ReplicatedStorage
			table.insert(made, weapons)
		end
		local model, mark = Instance.new("Model"), Instance.new("Part")
		model.Name, mark.Name = "SpecGun", "SpecMark"
		mark.Parent = model
		model.Parent = weapons
		table.insert(made, model)
		SpectateHands.draw(camera, 1, fighter(), player("SpecGun"))
		local up = shown()
		expect(up and up:FindFirstChild("SpecMark")).never.toBeNil()
	end)

	it("starts the next fighter's hands at rest, whatever the last one was doing", function()
		local second = fighter()
		SpectateHands.draw(camera, 100, second, player("StarterPistol"))
		local rest = pivot().Position
		SpectateHands.clear()
		local first, signals = fighter(), player("StarterPistol")
		SpectateHands.draw(camera, 1, first, signals)
		SpectateHands.shot(shot(7, "StarterPistol"), first, 1)
		signals:SetAttribute("Weapon", "NoodleSniper")
		SpectateHands.draw(camera, 1.02, first, signals)
		expect((pivot().Position - rest).Magnitude > 0.02).toBe(true)
		SpectateHands.draw(camera, 1.03, second, player("StarterPistol"))
		expect((pivot().Position - rest).Magnitude < 0.001).toBe(true)
	end)

	it("shows the next fighter's arms when you switch", function()
		local first, second = fighter(), fighter()
		local hand = second:FindFirstChild("RightHand") :: BasePart
		hand.Color = Color3.new(0, 1, 0)
		SpectateHands.draw(camera, 1, first, player("StarterPistol"))
		SpectateHands.draw(camera, 1.02, second, player("StarterPistol"))
		local arms = (shown() :: any).Arms
		expect(arms.RightHand.Color).toEqual(hand.Color)
		expect(#camera:GetChildren()).toBe(1)
	end)

	it("takes them away with a knockout, the end of their round and nobody to watch", function()
		local body, signals = fighter(), player("StarterPistol")
		local function up(): boolean
			SpectateHands.draw(camera, 1, body, signals)
			return shown() ~= nil
		end
		expect(up()).toBe(true)
		body:SetAttribute("Ragdolled", true)
		expect(up()).toBe(false)
		body:SetAttribute("Ragdolled", nil)
		expect(up()).toBe(true)
		local phase = Workspace:GetAttribute("RoundPhase")
		Workspace:SetAttribute("RoundPhase", "Round")
		signals:SetAttribute("InRound", false)
		local out = up()
		signals:SetAttribute("InRound", true)
		local back = up()
		Workspace:SetAttribute("RoundPhase", "Draft")
		local inDraft = up()
		Workspace:SetAttribute("RoundPhase", phase)
		expect(out).toBe(false)
		expect(back).toBe(true)
		expect(inDraft).toBe(false)
		expect(up()).toBe(true)
		SpectateHands.draw(camera, 1, nil, nil)
		expect(shown()).toBeNil()
		expect(#camera:GetChildren()).toBe(0)
	end)

	it("never passes for the gun in your own hands: your cards' looks stay off it", function()
		local current = Workspace.CurrentCamera
		assert(current, "a camera")
		SpectateHands.draw(current, 1, fighter(), player("StarterPistol"))
		expect(current:FindFirstChildWhichIsA("Model", true)).never.toBeNil()
		expect(CardPieceFx.gun()).toBeNil()
	end)

	it("draws a plain body's thick arms about as thin as a skin's and as long as they are, so the gun shows", function()
		local function hand(size: number): Vector3
			local body = fighter()
			for _, part in body:GetChildren() do
				if part:IsA("BasePart") then
					part.Size = Vector3.new(size, 1, size)
				end
			end
			SpectateHands.draw(camera, 1, body, body)
			return (shown() :: any).Arms.RightHand.Size
		end
		local skin, plain = hand(0.53), hand(0.98)
		expect(math.abs(plain.X / skin.X - 1) < 0.05).toBe(true)
		expect(plain.Y).toBeCloseTo(skin.Y, 3)
		expect(hand(0.4).X).toBeCloseTo(skin.X * 0.4 / 0.53, 3) -- a skin keeps its own
	end)

	it("makes a plain body's sleeves thinner too, but no shorter, and leaves them in the elbow (#443)", function()
		local function sleeve(size: number): (Vector3, number)
			local body = fighter()
			for _, part in body:GetChildren() do
				if part:IsA("BasePart") then
					part.Size = Vector3.new(size, 1, size)
				end
			end
			SpectateHands.draw(camera, 1, body, body)
			local arms = (shown() :: any).Arms
			local part = arms.LeftSleeve :: BasePart
			local start = part.CFrame * Vector3.new(-part.Size.X / 2, 0, 0)
			return part.Size, (start - arms.LeftUpperArm.LeftElbowRigAttachment.WorldPosition).Magnitude
		end
		local skin = sleeve(0.53)
		local plain, gap = sleeve(0.98)
		expect(plain.X).toBeCloseTo(skin.X, 3) -- a cylinder runs along X
		expect(math.abs(plain.Y / skin.Y - 1) < 0.05).toBe(true)
		expect(math.abs(plain.Z / skin.Z - 1) < 0.05).toBe(true)
		expect(gap < 0.001).toBe(true)
	end)

	it("waits for arms that are still loading", function()
		local body = fighter()
		local hand = body:FindFirstChild("LeftHand") :: BasePart
		hand.Parent = nil
		SpectateHands.draw(camera, 1, body, body)
		expect(shown()).toBeNil()
		hand.Parent = body
		SpectateHands.draw(camera, 1.02, body, body)
		expect(shown()).never.toBeNil()
	end)
end)

describe("SpectateHands.shot", function()
	it("kicks the gun back for the watched fighter's shot only", function()
		local body, signals = fighter(), player("StarterPistol")
		SpectateHands.draw(camera, 1, body, signals)
		SpectateHands.shot(shot(7, "StarterPistol"), fighter(), 1)
		SpectateHands.draw(camera, 1.03, body, signals)
		local still = pivot().Position.Z
		SpectateHands.shot(shot(8, "StarterPistol"), body, 1)
		SpectateHands.draw(camera, 1.03, body, signals)
		expect(pivot().Position.Z - still > 0.02).toBe(true)
	end)

	it("learns a bot's gun from its shots, also before you watch it", function()
		local bot = fighter()
		SpectateHands.shot(shot(-1001, "NoodleSniper"), bot, 1)
		SpectateHands.draw(camera, 1.02, bot, bot)
		expect(gun()).toBe("Hands_NoodleSniper")
		SpectateHands.shot(shot(-1001, "ChickenBlaster"), bot, 1.1)
		SpectateHands.draw(camera, 1.12, bot, bot)
		expect(gun()).toBe("Hands_ChickenBlaster") -- it has fired already: no swap first
	end)

	it("takes the server's word for a bot's gun over its shots, once there is one (#430)", function()
		local bot = fighter()
		SpectateHands.shot(shot(-1001, "NoodleSniper"), bot, 1)
		bot:SetAttribute("Weapon", "NoodleSniper")
		SpectateHands.draw(camera, 1.02, bot, bot)
		bot:SetAttribute("Weapon", "ChickenBlaster")
		SpectateHands.draw(camera, 1.04, bot, bot)
		expect(gun()).toBe("Hands_NoodleSniper") -- on its way down, as with a player
		SpectateHands.shot(shot(-1001, "NoodleSniper"), bot, 1.05) -- fired before the change, here after it
		SpectateHands.draw(camera, 1.04 + WeaponConfig.SwapSeconds, bot, bot)
		expect(gun()).toBe("Hands_ChickenBlaster")
	end)

	it("ignores a gun it doesn't know and a shooter with no body", function()
		local bot = fighter()
		SpectateHands.shot(shot(-1001, "Nope"), bot, 1)
		SpectateHands.shot(shot(-1002, "NoodleSniper"), nil, 1)
		SpectateHands.draw(camera, 1.02, bot, bot)
		expect(gun()).toBe("Hands_StarterPistol")
	end)
end)
