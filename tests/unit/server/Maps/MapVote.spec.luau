--!strict
-- MapVote (#128): the tally rules for the map vote, pure. One live vote per voter, only offered maps, nothing after
-- the close; most votes wins, a tie or no votes keeps the rotation's pick (the first choice).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local MapVote = require(ServerScriptService.Server.Maps.MapVote)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local PICK, OTHER = "CafeteriaClash", "GrandmasBackyard" -- the rotation's pick comes first

describe("MapVote", function()
	it("keeps the rotation's pick when nobody votes", function()
		local vote = MapVote.new({ PICK, OTHER })
		expect(MapVote.counts(vote)).toEqual({ 0, 0 })
		expect(MapVote.winner(vote)).toBe(PICK)
	end)

	it("plays the map with the most votes, even when it isn't the rotation's pick", function()
		local vote = MapVote.new({ PICK, OTHER })
		expect(MapVote.cast(vote, 1, OTHER)).toBe(true)
		expect(MapVote.cast(vote, 2, OTHER)).toBe(true)
		expect(MapVote.cast(vote, 3, PICK)).toBe(true)
		expect(MapVote.counts(vote)).toEqual({ 1, 2 })
		expect(MapVote.winner(vote)).toBe(OTHER)
	end)

	it("keeps the rotation's pick on a tie", function()
		local vote = MapVote.new({ PICK, OTHER })
		MapVote.cast(vote, 1, OTHER)
		MapVote.cast(vote, 2, PICK)
		expect(MapVote.winner(vote)).toBe(PICK)
	end)

	it("keeps the rotation's pick on a tie between the other choices too", function()
		local vote = MapVote.new({ PICK, OTHER, "MicrowaveKitchen" })
		MapVote.cast(vote, 1, OTHER)
		MapVote.cast(vote, 2, "MicrowaveKitchen")
		expect(MapVote.counts(vote)).toEqual({ 0, 1, 1 })
		expect(MapVote.winner(vote)).toBe(PICK)
	end)

	it("counts one live vote per voter: a changed vote replaces the old one", function()
		local vote = MapVote.new({ PICK, OTHER })
		MapVote.cast(vote, 1, PICK)
		MapVote.cast(vote, 1, OTHER)
		MapVote.cast(vote, 1, OTHER)
		expect(MapVote.counts(vote)).toEqual({ 0, 1 })
		expect(MapVote.winner(vote)).toBe(OTHER)
	end)

	it(
		"refuses a map that isn't on offer, and anything that isn't a map id, without touching the voter's vote",
		function()
			local vote = MapVote.new({ PICK, OTHER })
			MapVote.cast(vote, 1, OTHER)
			for _, bad in { "MicrowaveKitchen", "", 1, true, {}, { OTHER } } :: { any } do
				expect(MapVote.cast(vote, 1, bad)).toBe(false)
			end
			expect(MapVote.cast(vote, 2, nil)).toBe(false)
			expect(MapVote.counts(vote)).toEqual({ 0, 1 })
		end
	)

	it("refuses every vote after the close and keeps the result", function()
		local vote = MapVote.new({ PICK, OTHER })
		MapVote.cast(vote, 1, OTHER)
		MapVote.close(vote)
		expect(MapVote.isOpen(vote)).toBe(false)
		expect(MapVote.cast(vote, 2, PICK)).toBe(false)
		expect(MapVote.cast(vote, 3, PICK)).toBe(false)
		expect(MapVote.cast(vote, 1, PICK)).toBe(false) -- not even a change
		expect(MapVote.counts(vote)).toEqual({ 0, 1 })
		expect(MapVote.winner(vote)).toBe(OTHER)
	end)

	it("drops a leaver's vote", function()
		local vote = MapVote.new({ PICK, OTHER })
		MapVote.cast(vote, 1, OTHER)
		MapVote.cast(vote, 2, PICK)
		MapVote.cast(vote, 3, OTHER)
		MapVote.withdraw(vote, 3)
		MapVote.withdraw(vote, 99) -- never voted
		expect(MapVote.counts(vote)).toEqual({ 1, 1 })
		expect(MapVote.winner(vote)).toBe(PICK) -- now a tie
	end)

	it("says whether a voter's vote changed anything, so repeats don't resend the tally", function()
		local vote = MapVote.new({ PICK, OTHER })
		expect(MapVote.cast(vote, 1, PICK)).toBe(true)
		expect(MapVote.cast(vote, 1, PICK)).toBe(false) -- the same vote again
		expect(MapVote.cast(vote, 1, OTHER)).toBe(true)
	end)

	it("doesn't share the choices list it was given", function()
		local choices = { PICK, OTHER }
		local vote = MapVote.new(choices)
		choices[2] = "MicrowaveKitchen"
		expect(MapVote.cast(vote, 1, "MicrowaveKitchen")).toBe(false)
		expect(MapVote.choices(vote)).toEqual({ PICK, OTHER })
	end)
end)
