--!strict
-- The hit sound list (#23): every real id has a source line, frequent sounds have takes, picks never repeat.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local SoundManifest = require(StarterPlayer.StarterPlayerScripts.Client.sfx.SoundManifest)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("SoundManifest", function()
	it("ships with no problems", function()
		expect(SoundManifest.check(SoundManifest.Sounds)).toEqual({})
	end)

	it("has a sound for both weapons' hits", function()
		expect(SoundManifest.Sounds.ChickenHit).toBeDefined()
		expect(SoundManifest.Sounds.NoodleHit).toBeDefined()
	end)

	it("flags a real id with no source, a bad id, too few takes and a bad volume", function()
		local problems = SoundManifest.check({
			NoSource = { ids = { "rbxassetid://1", "rbxassetid://2", "rbxassetid://3" }, source = "", volume = 0.5 },
			BadId = { ids = { "http://x", "rbxassetid://2", "rbxassetid://3" }, source = "s", volume = 0.5 },
			OneTake = { ids = { "rbxassetid://1" }, source = "s", volume = 0.5 },
			Loud = { ids = { "rbxassetid://1", "rbxassetid://2", "rbxassetid://3" }, source = "s", volume = 3 },
		} :: any)
		expect(problems).toEqual({
			"BadId: id 1 is not rbxassetid://<number>",
			`Loud: volume must be 0..1`,
			"NoSource: real ids with no source",
			`OneTake: needs at least {SoundManifest.MIN_TAKES} takes`,
		})
	end)
end)

describe("SoundManifest.nextTake", function()
	it("never plays the same take twice in a row", function()
		local bag = SoundManifest.newBag()
		local last = 0
		for _ = 1, 200 do
			local i = SoundManifest.nextTake(bag, 3, Random.new(1))
			expect(i ~= last).toBe(true)
			expect(i >= 1 and i <= 3).toBe(true)
			last = i
		end
	end)

	it("plays every take in each round", function()
		local bag = SoundManifest.newBag()
		local rng = Random.new(7)
		local seen = {}
		for _ = 1, 5 do
			seen[SoundManifest.nextTake(bag, 5, rng)] = true
		end
		for i = 1, 5 do
			expect(seen[i]).toBe(true)
		end
	end)

	it("returns 1 for a single take", function()
		expect(SoundManifest.nextTake(SoundManifest.newBag(), 1, Random.new(1))).toBe(1)
	end)
end)
