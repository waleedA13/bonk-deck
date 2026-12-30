--!strict
-- BotBody (#158): the pure part of a bot's locomotion playback. The server sets a walk or run track's speed only
-- when it changes by a whole step, so a running bot doesn't replicate a new speed on every Humanoid.Running event
-- (which also cut a client's hit-stop freeze short). And a bot's body: in a skin or plain (#430), with what clients
-- read off it.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local AnimationRules = require(ReplicatedStorage.Shared.Animation.AnimationRules)
local BotBody = require(ServerScriptService.Server.Bots.BotBody)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterAll = JestGlobals.afterAll

afterAll(BotBody.reset)

local function near(actual: number?, expected: number)
	assert(actual, "expected a speed")
	expect(math.abs(actual - expected) < 1e-6).toBe(true)
end

describe("BotBody.locomotionSpeed", function()
	it("matches the body's speed to the clip's pace, rounded to a 0.05 step, when the clip just started", function()
		near(BotBody.locomotionSpeed(16, 16, nil), 1)
		near(BotBody.locomotionSpeed(13.7, 16, nil), 0.85) -- 0.856
		near(BotBody.locomotionSpeed(6.1, 8, nil), 0.75) -- 0.7625
	end)

	it("clamps to 0.5 .. 1.5", function()
		near(BotBody.locomotionSpeed(1, 8, nil), 0.5)
		near(BotBody.locomotionSpeed(40, 16, nil), 1.5)
	end)

	it("leaves a playing track alone while the rounded speed stays on its step", function()
		expect(BotBody.locomotionSpeed(16.2, 16, 1)).toBe(nil)
		expect(BotBody.locomotionSpeed(15.7, 16, 1)).toBe(nil) -- 0.981 rounds to 1
		expect(BotBody.locomotionSpeed(40, 16, 1.5)).toBe(nil)
	end)

	it("changes a playing track once the rounded speed moves a whole step, even by float noise", function()
		near(BotBody.locomotionSpeed(14.4, 16, 1), 0.9)
		-- 17 * 0.05 and 18 * 0.05 differ by a hair under 0.05 in floating point
		near(BotBody.locomotionSpeed(14.4, 16, 17 * 0.05), 0.9)
		near(BotBody.locomotionSpeed(13.6, 16, 18 * 0.05), 0.85)
	end)

	it("plays at 1 for a broken speed or pace", function()
		near(BotBody.locomotionSpeed(0 / 0, 16, nil), 1)
		near(BotBody.locomotionSpeed(math.huge, 16, nil), 1)
		near(BotBody.locomotionSpeed(8, 0, nil), 1)
		expect(BotBody.locomotionSpeed(0 / 0, 16, 1)).toBe(nil)
	end)
end)

describe("BotBody.new", function()
	local OWN = Color3.fromRGB(12, 34, 56)

	-- A skin as the place keeps them: an R15 Humanoid, a root and a head, no Animator and no scripts.
	local function skin(): Model
		local model = Instance.new("Model")
		model.Name = "CapyBaraBa"
		local humanoid = Instance.new("Humanoid")
		humanoid.RigType = Enum.HumanoidRigType.R15
		humanoid.Parent = model
		for _, name in { "HumanoidRootPart", "Head" } do
			local part = Instance.new("Part")
			part.Name = name
			part.Color = OWN
			part.Parent = model
		end
		model.PrimaryPart = model:FindFirstChild("HumanoidRootPart") :: BasePart
		return model
	end

	it(
		"dresses a bot in the skin it is given: the skin's own colours, our clips, the bot's name and id (#430)",
		function()
			local wanted = skin()
			local model = BotBody.new(-12347, "Skin Bot", 1, CFrame.new(0, 500, 0), wanted)
			expect(model == wanted).toBe(true)
			expect(wanted.Parent).toBe(workspace:FindFirstChild("Bots"))
			expect(wanted.Name).toBe("Skin Bot")
			expect(wanted:GetAttribute("BotId")).toBe(-12347)
			expect((wanted:FindFirstChild("Head") :: BasePart).Color).toEqual(OWN)
			expect(#(wanted:FindFirstChild("BotAnimations") :: Instance):GetChildren() > 0).toBe(true)
			expect(wanted:FindFirstChildWhichIsA("Animator", true)).never.toBeNil()
			expect((wanted.PrimaryPart :: BasePart):FindFirstChild("BotFacing")).never.toBeNil()
			wanted:Destroy()
		end
	)

	it("needs no default avatar for a skin: its body is there at once, also when that avatar can't load", function()
		BotBody.reset()
		local wanted = skin()
		local model: Model? = nil
		task.spawn(function()
			model = BotBody.new(-12352, "Quick Bot", 1, CFrame.new(0, 500, 0), wanted)
		end)
		local atOnce = model == wanted
		wanted:Destroy()
		expect(atOnce).toBe(true)
	end)

	it("gives a bot without a skin the plain body in its slot's colour", function()
		local one = BotBody.new(-12348, "Plain Bot", 1, CFrame.new(0, 500, 0)) :: Model
		local two = BotBody.new(-12349, "Other Bot", 2, CFrame.new(20, 500, 0)) :: Model
		local function colour(model: Model): Color3
			return (model:FindFirstChild("Head") :: BasePart).Color
		end
		expect(colour(one) == colour(two)).toBe(false)
		one:Destroy()
		two:Destroy()
	end)
end)

describe("BotBody.attributeChanged", function()
	-- Whether the body plays the clip of an animation slot right now.
	local function plays(model: Model, slot: string?): boolean
		local animator = model:FindFirstChildWhichIsA("Animator", true) :: Animator
		for _, track in animator:GetPlayingAnimationTracks() do
			if track.Animation and track.Animation.Name == slot then
				return true
			end
		end
		return false
	end

	it("puts the gun and its reload on the body, for the hands of a bot you watch (#430)", function()
		local model = BotBody.new(-12350, "Watched Bot", 1, CFrame.new(0, 500, 0)) :: Model
		local endsAt = workspace:GetServerTimeNow() + 1.4
		BotBody.attributeChanged(-12350, "Weapon", "NoodleSniper")
		BotBody.attributeChanged(-12350, "ReloadTime", 1.4)
		BotBody.attributeChanged(-12350, "ReloadEndsAt", endsAt)
		expect({
			model:GetAttribute("Weapon"),
			model:GetAttribute("ReloadTime"),
			model:GetAttribute("ReloadEndsAt"),
		} :: { any }).toEqual({ "NoodleSniper", 1.4, endsAt } :: { any })
		model:Destroy()
	end)

	it("plays the gun's fire clip on a shot, then its reload clip", function()
		local model = BotBody.new(-12351, "Shooting Bot", 1, CFrame.new(0, 500, 0)) :: Model
		BotBody.attributeChanged(-12351, "Weapon", "ChickenBlaster")
		BotBody.attributeChanged(-12351, "Ammo", 5)
		expect(plays(model, AnimationRules.fireSlot("ChickenBlaster"))).toBe(false)
		BotBody.attributeChanged(-12351, "Ammo", 4)
		expect(plays(model, AnimationRules.fireSlot("ChickenBlaster"))).toBe(true)
		BotBody.attributeChanged(-12351, "ReloadEndsAt", workspace:GetServerTimeNow() + 5)
		task.wait(0.6) -- the reload clip waits for the fire clip
		expect(plays(model, AnimationRules.reloadSlot("ChickenBlaster"))).toBe(true)
		model:Destroy()
	end)

	it("puts the card signals for effects on the bot's model (#138, #205), and nothing else it is passed", function()
		local model = BotBody.new(-12346, "Signal Bot", 1, CFrame.new(0, 500, 0))
		assert(model, "expected a bot body")
		BotBody.attributeChanged(-12346, "Healing", true)
		BotBody.attributeChanged(-12346, "UnderdogBonus", 0.15)
		BotBody.attributeChanged(-12346, "Shield", 30)
		expect(model:GetAttribute("Healing")).toBe(true)
		expect(model:GetAttribute("UnderdogBonus")).toBe(0.15)
		expect(model:GetAttribute("Shield")).toBe(30)
		BotBody.attributeChanged(-12346, "Shield", 0) -- broken: the number follows down to 0
		expect(model:GetAttribute("Shield")).toBe(0)
		-- Gravity Is Optional does nothing for a bot: the slow fall runs on a player's own client
		BotBody.attributeChanged(-12346, "FallSpeedCut", 0.75)
		expect(model:GetAttribute("FallSpeedCut")).toBeNil()
		model:Destroy()
	end)
end)

describe("BotBody.hit", function()
	it("does nothing for an id with no body (a player, or a bot already gone)", function()
		expect(function()
			BotBody.hit(-12345, Vector3.zero, false)
			BotBody.hit(-12345, Vector3.zero, true)
		end).never.toThrow()
	end)
end)

return nil
