--!strict
-- The hands of the fighter you watch (#265): their arms and gun in front of your camera although their body is hidden, the
-- gun they hold, a kick for each of their shots, the off hand at work in a reload, and nothing left once they are out.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local Workspace = game:GetService("Workspace")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Client = StarterPlayer.StarterPlayerScripts.Client
local SpectateHands = require(Client.Camera.SpectateHands)
local CardPieceFx = require(Client.vfx.CardPieceFx)
local CombatFx = require(Client.vfx.CombatFx)
local PistolFx = require(Client.vfx.PistolFx)
local ViewmodelArms = require(Client.vfx.Viewmodel.ViewmodelArms)
local Types = require(ReplicatedStorage.Shared.Types)
local WeaponConfig = require(ReplicatedStorage.Shared.Weapons.WeaponConfig)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local beforeEach = JestGlobals.beforeEach
local afterEach = JestGlobals.afterEach

local FRAME = 1 / 60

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

-- A body somebody fights in: arms, root and Humanoid, hidden by Spectate.
local function fighter(): Model
	local model = Instance.new("Model")
	for _, side in { "Right", "Left" } do
		limb(model, side .. "Hand", { [side .. "WristRigAttachment"] = 0.12, [side .. "GripAttachment"] = -0.15 })
		limb(model, side .. "LowerArm", { [side .. "WristRigAttachment"] = -0.5, [side .. "ElbowRigAttachment"] = 0.2 })
		limb(model, side .. "UpperArm", { [side .. "ElbowRigAttachment"] = -0.35 })
	end
	limb(model, "HumanoidRootPart", {})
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

-- The off hand's place on the gun.
local function offHand(): Vector3
	local model = shown()
	local arms = model and model:FindFirstChild("Arms")
	local hand = arms and arms:FindFirstChild("LeftHand")
	assert(model and hand and hand:IsA("BasePart"), "a left hand")
	return model:GetPivot():PointToObjectSpace(hand.Position)
end

beforeEach(function()
	camera = Instance.new("Camera")
	camera.CFrame = CFrame.new(5, 10, 5) * CFrame.Angles(0, 1, 0)
	camera.Parent = Workspace
end)

afterEach(function()
	SpectateHands.clear()
	PistolFx.reset() -- the muzzle pops: other specs look for these folders too
	CombatFx.reset()
	for _, item in made do
		item:Destroy()
	end
	table.clear(made)
	camera:Destroy()
end)

describe("SpectateHands.draw", function()
	it("shows the watched fighter's arms and gun in front of the camera, though their body is hidden", function()
		SpectateHands.draw(camera, FRAME, 1, fighter(), player("StarterPistol"))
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
		SpectateHands.draw(camera, FRAME, 1, body, signals)
		expect(gun()).toBe("Hands_NoodleSniper")
		signals:SetAttribute("Weapon", "StarterPistol")
		SpectateHands.draw(camera, FRAME, 1.02, body, signals)
		expect(gun()).toBe("Hands_NoodleSniper") -- on its way down
		SpectateHands.draw(camera, FRAME, 1.02 + WeaponConfig.SwapSeconds, body, signals)
		expect(gun()).toBe("Hands_StarterPistol")
	end)

	it("shows the next fighter's arms when you switch", function()
		local first, second = fighter(), fighter()
		local hand = second:FindFirstChild("RightHand") :: BasePart
		hand.Color = Color3.new(0, 1, 0)
		SpectateHands.draw(camera, FRAME, 1, first, player("StarterPistol"))
		SpectateHands.draw(camera, FRAME, 1.02, second, player("StarterPistol"))
		local arms = (shown() :: any).Arms
		expect(arms.RightHand.Color).toEqual(hand.Color)
		expect(#camera:GetChildren()).toBe(1)
	end)

	it("takes them away with a knockout, the end of their round and nobody to watch", function()
		local body, signals = fighter(), player("StarterPistol")
		local function up(): boolean
			SpectateHands.draw(camera, FRAME, 1, body, signals)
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
		SpectateHands.draw(camera, FRAME, 1, nil, nil)
		expect(shown()).toBeNil()
		expect(#camera:GetChildren()).toBe(0)
	end)

	it("never passes for the gun in your own hands: your cards' looks stay off it", function()
		local current = Workspace.CurrentCamera
		assert(current, "a camera")
		SpectateHands.draw(current, FRAME, 1, fighter(), player("StarterPistol"))
		expect(current:FindFirstChildWhichIsA("Model", true)).never.toBeNil()
		expect(CardPieceFx.gun()).toBeNil()
	end)

	it("waits for arms that are still loading", function()
		local body = fighter()
		local hand = body:FindFirstChild("LeftHand") :: BasePart
		hand.Parent = nil
		SpectateHands.draw(camera, FRAME, 1, body, body)
		expect(shown()).toBeNil()
		hand.Parent = body
		SpectateHands.draw(camera, FRAME, 1.02, body, body)
		expect(shown()).never.toBeNil()
	end)

	it("takes the off hand to work in a reload, also one you join on its way, and puts it back", function()
		local body, signals = fighter(), player("StarterPistol")
		SpectateHands.draw(camera, FRAME, 1, body, signals)
		local rest = offHand()
		signals:SetAttribute("ReloadTime", 100) -- long: the spec's own time must not count
		signals:SetAttribute("ReloadEndsAt", Workspace:GetServerTimeNow() + 72) -- the hand is at the gun's side
		SpectateHands.draw(camera, FRAME, 1.02, body, signals)
		expect((offHand() - rest).Magnitude > 0.05).toBe(true)
		signals:SetAttribute("ReloadEndsAt", 0)
		SpectateHands.draw(camera, 1, 2.02, body, signals)
		expect((offHand() - rest).Magnitude < 0.01).toBe(true)
	end)
end)

-- A reload that goes on after the gun was put away and drawn again.
describe("SpectateHands and a reload under a swap", function()
	it("doesn't take the off hand back half way through", function()
		local body, signals = fighter(), player("StarterPistol")
		local endsAt = Workspace:GetServerTimeNow() + 72
		signals:SetAttribute("ReloadTime", 100)
		signals:SetAttribute("ReloadEndsAt", endsAt)
		SpectateHands.draw(camera, FRAME, 1, body, signals)
		local reloading = offHand()
		signals:SetAttribute("Weapon", "NoodleSniper")
		signals:SetAttribute("ReloadEndsAt", 0)
		for clock = 1, 2, 0.1 do
			SpectateHands.draw(camera, 0.1, clock, body, signals)
		end
		signals:SetAttribute("Weapon", "StarterPistol")
		signals:SetAttribute("ReloadEndsAt", endsAt)
		for clock = 2, 3, 0.1 do
			SpectateHands.draw(camera, 0.1, clock, body, signals)
		end
		expect(gun()).toBe("Hands_StarterPistol")
		expect((offHand() - reloading).Magnitude > 0.05).toBe(true)
	end)
end)

describe("SpectateHands.shot", function()
	it("kicks the gun back and pops at its muzzle, for the watched fighter's shot only", function()
		local body, signals = fighter(), player("StarterPistol")
		SpectateHands.draw(camera, FRAME, 1, body, signals)
		SpectateHands.shot(camera, shot(7, "StarterPistol"), fighter(), 1)
		SpectateHands.draw(camera, FRAME, 1.03, body, signals)
		local still = pivot().Position.Z
		local function pop(): BillboardGui?
			local folder = Workspace:FindFirstChild(PistolFx.FOLDER_NAME)
			return if folder then folder:FindFirstChild("Muzzle") :: BillboardGui? else nil
		end
		expect(pop()).toBeNil()
		SpectateHands.shot(camera, shot(8, "StarterPistol"), body, 1)
		local puff, model = pop(), shown()
		assert(puff and puff.Adornee and model, "a pop on their gun")
		expect(puff.Adornee:IsDescendantOf(model)).toBe(true)
		SpectateHands.draw(camera, FRAME, 1.03, body, signals)
		expect(pivot().Position.Z - still > 0.02).toBe(true)
	end)

	it("learns a bot's gun from its shots, also before you watch it", function()
		local bot = fighter()
		SpectateHands.shot(camera, shot(-1001, "NoodleSniper"), bot, 1)
		SpectateHands.draw(camera, FRAME, 1.02, bot, bot)
		expect(gun()).toBe("Hands_NoodleSniper")
		SpectateHands.shot(camera, shot(-1001, "ChickenBlaster"), bot, 1.1)
		SpectateHands.draw(camera, FRAME, 1.12, bot, bot)
		expect(gun()).toBe("Hands_ChickenBlaster") -- it has fired already: no swap first
	end)

	it("ignores a gun it doesn't know and a shooter with no body", function()
		local bot = fighter()
		SpectateHands.shot(camera, shot(-1001, "Nope"), bot, 1)
		SpectateHands.shot(camera, shot(-1002, "NoodleSniper"), nil, 1)
		SpectateHands.draw(camera, FRAME, 1.02, bot, bot)
		expect(gun()).toBe("Hands_StarterPistol")
	end)
end)
