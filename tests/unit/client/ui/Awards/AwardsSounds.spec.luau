--!strict
-- The awards screen's sounds (#25): each one starts on the motion it belongs to, once.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Client = StarterPlayer.StarterPlayerScripts.Client
local AwardsMotion = require(Client.ui.Awards.AwardsMotion)
local AwardsSounds = require(Client.ui.Awards.AwardsSounds)
local SoundManifest = require(Client.sfx.SoundManifest)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

type Changes = { [string]: any }

local function show(changes: Changes?): AwardsSounds.Show
	local new: { [string]: any } = {
		winner = true,
		deals = AwardsMotion.deals(6, 3),
		own = 3,
		xp = 70,
		levels = 0,
		brainCells = 35,
		packs = 0,
		still = false,
	}
	for name, value in (changes or {}) :: Changes do
		new[name] = if value == "none" then nil else value
	end
	return new :: any
end

local function all(changes: Changes?): { string }
	return AwardsSounds.between(AwardsSounds.cues(show(changes)), -1, 60)
end

local function count(names: { string }, name: string): number
	local found = 0
	for _, other in names do
		if other == name then
			found += 1
		end
	end
	return found
end

describe("AwardsSounds", function()
	it("plays each sound on the frame its piece lands", function()
		local cues = AwardsSounds.cues(show())
		for _, moment in
			{
				{ AwardsMotion.LAND, "AwardsLand" },
				{ AwardsMotion.HIT, "AwardsWin" },
				{ AwardsMotion.deals(6, 3)[3] + AwardsMotion.DEAL_SECONDS, "AwardsMine" },
				{ AwardsMotion.XP, "AwardsXp" },
				{ AwardsMotion.BRAIN, "AwardsBrain" },
			} :: { { any } }
		do
			expect(AwardsSounds.between(cues, moment[1] - 0.001, moment[1])).toEqual({ moment[2] })
			expect(AwardsSounds.between(cues, moment[1], moment[1] + 0.001)).toEqual({})
		end
	end)

	it("flicks once for each card", function()
		expect(count(all(), "AwardsDeal")).toBe(6)
		expect(count(all({ deals = AwardsMotion.deals(6, nil), own = "none" }), "AwardsDeal")).toBe(6)
		expect(count(all({ deals = {}, own = "none" }), "AwardsDeal")).toBe(0)
	end)

	it("cheers only for an award of the player's own", function()
		expect(count(all(), "AwardsMine")).toBe(1)
		expect(count(all({ own = "none" }), "AwardsMine")).toBe(0)
	end)

	it("plays the win only when somebody won", function()
		expect(count(all(), "AwardsWin")).toBe(1)
		expect(count(all({ winner = false }), "AwardsWin")).toBe(0)
	end)

	it("lets a crown from the shop squeak along as it lands, also under Reduced Motion", function()
		for _, still in { false, true } do
			local cues = AwardsSounds.cues(show({ ownCrown = true, still = still }))
			local landing = AwardsSounds.between(cues, AwardsMotion.HIT - 0.001, AwardsMotion.HIT)
			table.sort(landing)
			expect(landing).toEqual({ "AwardsWin", "BigCheese" })
		end
		expect(count(all(), "BigCheese")).toBe(0)
		expect(count(all({ ownCrown = true, winner = false }), "BigCheese")).toBe(0)
	end)

	it("pays only what was earned", function()
		expect(count(all({ levels = 1, packs = 1 }), "AwardsLevel")).toBe(1)
		expect(count(all({ levels = 1, packs = 1 }), "AwardsBrain")).toBe(2) -- the Brain Cells, then the pack
		expect(count(all(), "AwardsLevel")).toBe(0)
		local nothing = all({ xp = 0, brainCells = 0 })
		expect(count(nothing, "AwardsXp") + count(nothing, "AwardsBrain")).toBe(0)
	end)

	it("keeps to the win and the own award under Reduced Motion, where nothing flies", function()
		expect(all({ still = true, levels = 1, packs = 1 })).toEqual({ "AwardsWin", "AwardsMine" })
	end)

	it("comes in the order it is seen", function()
		local before = -1
		for _, cue in AwardsSounds.cues(show({ levels = 1, packs = 1 })) do
			expect(cue.at).toBeGreaterThanOrEqual(before)
			before = cue.at
		end
	end)

	it("has a licensed take for every name, and lists them all, to cut them when the screen closes", function()
		for _, name in all({ levels = 1, packs = 1, ownCrown = true }) do
			expect(table.find(AwardsSounds.NAMES, name)).never.toBeNil()
		end
		for _, name in AwardsSounds.NAMES do
			local sound = SoundManifest.Sounds[name]
			expect(sound).toBeDefined()
			for _, part in SoundManifest.parts(sound) do
				expect((string.find(part.source, "Creator Store, Roblox-licensed", 1, true))).toBe(1)
			end
		end
	end)

	it("never bends a tune: only the card flicks change pitch from play to play", function()
		for _, name in AwardsSounds.NAMES do
			for _, part in SoundManifest.parts(SoundManifest.Sounds[name]) do
				local pitch = part.pitch or { 1, 1 }
				expect(pitch[1] == pitch[2]).toBe(name ~= "AwardsDeal")
			end
		end
	end)
end)
