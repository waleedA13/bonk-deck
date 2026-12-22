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

	it("has shakoifish-dotcom's batch 1 picks, take by take, with the pick on each source line (#181)", function()
		local picks: { [string]: { { number } } } = {
			BonkHeadshot = {
				{ 9125782351, 9125782023, 9125781216 },
				{ 9120917438, 9120917609, 9120917604, 9120917605, 9120917794 },
				{ 9113564874, 9113574140, 9113568839 },
			},
			PistolFire = { { 9119669380, 9119669532, 9119669618 } },
			PistolReload = { { 9118138684, 9118138693, 9118139174 } },
			WeaponSwap = { { 9114633396 } },
			CardPlay = { { 9126047581 }, { 9113562288 }, { 9113263649 } },
		}
		for name, parts in picks do
			local sound = SoundManifest.Sounds[name]
			expect(sound).toBeDefined()
			local list = SoundManifest.parts(sound)
			expect(#list).toBe(#parts)
			for i, ids in parts do
				local expected: { string } = {}
				for _, id in ids do
					table.insert(expected, `rbxassetid://{id}`)
				end
				expect(list[i].ids).toEqual(expected)
				local picked = string.find(list[i].source, "picked by shakoifish-dotcom 2026-12-21", 1, true)
				expect(picked ~= nil).toBe(true)
			end
		end
	end)

	it("plays CardPlay's slap and pop at the times shakoifish-dotcom gave (#181)", function()
		local parts = SoundManifest.parts(SoundManifest.Sounds.CardPlay)
		expect(parts[2].delay).toBe(0.13)
		expect(parts[3].delay).toBe(0.18)
	end)

	it("flags a delay on the sound itself, only extra layers can wait", function()
		expect(SoundManifest.check({
			Late = {
				ids = { "rbxassetid://1", "rbxassetid://2", "rbxassetid://3" },
				source = "s",
				volume = 0.5,
				delay = 0.1,
			},
		} :: any)).toEqual({ "Late: only an extra layer can have a delay" })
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

	it("lets a rare sound ship with one take", function()
		expect(SoundManifest.check({
			Reload = { ids = { "rbxassetid://1" }, source = "s", volume = 0.5, rare = true },
		} :: any)).toEqual({})
	end)

	it("needs only one take per extra layer, the first layer keeps the take rule", function()
		expect(SoundManifest.check({
			Bonk = {
				ids = { "rbxassetid://1", "rbxassetid://2", "rbxassetid://3" },
				source = "s",
				volume = 0.5,
				layers = { { ids = { "rbxassetid://4" }, source = "s", volume = 0.4, delay = 0.05 } },
			},
		} :: any)).toEqual({})
	end)

	it("checks every extra layer's ids, source, volume, takes, delay and nesting", function()
		local problems = SoundManifest.check({
			Bonk = {
				ids = { "rbxassetid://1", "rbxassetid://2", "rbxassetid://3" },
				source = "s",
				volume = 0.5,
				layers = {
					{ ids = { "x" }, source = "", volume = 2, delay = -1 },
					{ ids = {}, source = "s", volume = 0.5 },
					{
						ids = { "rbxassetid://5" },
						source = "s",
						volume = 0.5,
						layers = { { ids = { "rbxassetid://6" }, source = "s", volume = 0.5 } },
					},
				} :: { any },
			},
		} :: any)
		expect(problems).toEqual({
			"Bonk layer 2: delay must be 0 or more",
			"Bonk layer 2: id 1 is not rbxassetid://<number>",
			"Bonk layer 2: real ids with no source",
			"Bonk layer 2: volume must be 0..1",
			"Bonk layer 3: needs at least 1 take",
			"Bonk layer 4: a layer can't have layers",
		})
	end)
end)

describe("SoundManifest per-take starts and gains", function()
	local ids = { "rbxassetid://1", "rbxassetid://2", "rbxassetid://3" }

	it("accepts one start and one gain per take", function()
		expect(SoundManifest.check({
			Fine = { ids = ids, source = "s", volume = 0.5, starts = { 0, 0.02, 0.2 }, gains = { 1, 1.4, 3.9 } },
		} :: any)).toEqual({})
	end)

	it("flags a list that misses a take, a negative start and a gain outside 0 to 10", function()
		expect(SoundManifest.check({
			Counts = { ids = ids, source = "s", volume = 0.5, starts = { 0 }, gains = { 1, 1 } },
			Values = { ids = ids, source = "s", volume = 0.5, starts = { 0, -1, 0 }, gains = { 0, 1, 11 } },
		} :: any)).toEqual({
			"Counts: needs one gain per take",
			"Counts: needs one start per take",
			"Values: gain 1 must be above 0 and at most 10",
			"Values: gain 3 must be above 0 and at most 10",
			"Values: start 2 must be 0 or more",
		})
	end)

	it("plays a take from after its silence, for maxLength, at its own level", function()
		local sound = {
			ids = ids,
			source = "s",
			volume = 0.5,
			maxLength = 0.25,
			starts = { 0, 0.02, 0.5 },
			gains = { 1, 2, 4 },
		} :: any
		local region, volume = SoundManifest.playback(sound, 3)
		expect(region).toEqual(NumberRange.new(0.5, 0.75))
		expect(volume).toBe(2)
	end)

	it("plays the whole take at the sound's own volume without them", function()
		local region, volume = SoundManifest.playback({ ids = ids, source = "s", volume = 0.5 } :: any, 2)
		expect(region).toEqual(NumberRange.new(0, SoundManifest.WHOLE_TAKE))
		expect(volume).toBe(0.5)
	end)
end)

describe("SoundManifest.parts", function()
	it("is the sound itself when it has no layers", function()
		local sound = { ids = { "rbxassetid://1" }, source = "s", volume = 0.5 } :: any
		local parts = SoundManifest.parts(sound)
		expect(#parts).toBe(1)
		expect(parts[1]).toBe(sound)
	end)

	it("lists the sound first, then its layers in order", function()
		local a = { ids = { "rbxassetid://2" }, source = "s", volume = 0.5 }
		local b = { ids = { "rbxassetid://3" }, source = "s", volume = 0.5 }
		local sound = { ids = { "rbxassetid://1" }, source = "s", volume = 0.5, layers = { a, b } } :: any
		local parts = SoundManifest.parts(sound)
		expect(#parts).toBe(3)
		expect(parts[1]).toBe(sound)
		expect(parts[2]).toBe(a)
		expect(parts[3]).toBe(b)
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
