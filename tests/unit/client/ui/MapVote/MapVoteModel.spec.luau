--!strict
-- The map vote screen's rules (#129): which payloads it draws, which taps it sends, the countdown and the winner.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local MapVoteModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.MapVote.MapVoteModel)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local NOW = 1000
local OPENED = NOW - 1 -- the vote has been up for a second, so taps count

local function payload(): any
	return {
		choices = {
			{ id = "CafeteriaClash", name = "Cafeteria Clash", icon = "rbxassetid://123" } :: any,
			{ id = "GrandmasBackyard", name = "Grandma's Backyard" },
		},
		endsAt = NOW + 10,
		counts = { 0, 1 },
	}
end

local function open(): MapVoteModel.Vote
	return assert(MapVoteModel.new(payload(), OPENED))
end

describe("MapVoteModel.new", function()
	it("takes the two maps, their icons, the end time and the counts", function()
		local vote = open()
		expect(#vote.choices).toBe(2)
		expect(vote.choices[1].name).toBe("Cafeteria Clash")
		expect(vote.choices[1].icon).toBe("rbxassetid://123")
		expect(vote.choices[2].icon).toBeNil()
		expect(vote.counts[2]).toBe(1)
		expect(vote.mine).toBeNil()
		expect(vote.winner).toBeNil()
	end)

	it("drops a payload that is not a vote between two maps", function()
		expect(MapVoteModel.new(nil, OPENED)).toBeNil()
		local one = payload()
		table.remove(one.choices)
		expect(MapVoteModel.new(one, OPENED)).toBeNil()
		local three = payload()
		table.insert(three.choices, { id = "Third", name = "Third" })
		expect(MapVoteModel.new(three, OPENED)).toBeNil()
		local noId = payload()
		noId.choices[1].id = ""
		expect(MapVoteModel.new(noId, OPENED)).toBeNil()
		local nanEnd = payload()
		nanEnd.endsAt = 0 / 0
		expect(MapVoteModel.new(nanEnd, OPENED)).toBeNil()
	end)

	it("falls back to the id for a missing name, and drops an icon that is not an image id", function()
		local p = payload()
		p.choices[1].name = nil
		p.choices[1].icon = "javascript:1"
		local vote = assert(MapVoteModel.new(p, OPENED))
		expect(vote.choices[1].name).toBe("CafeteriaClash")
		expect(vote.choices[1].icon).toBeNil()
	end)

	it("starts from zero when the counts are missing or wrong", function()
		local p = payload()
		p.counts = { -1, "2" :: any }
		local vote = assert(MapVoteModel.new(p, OPENED))
		expect(vote.counts[1]).toBe(0)
		expect(vote.counts[2]).toBe(0)
	end)
end)

describe("MapVoteModel.tally", function()
	it("takes new counts in the order of the choices", function()
		local vote = open()
		expect(MapVoteModel.tally(vote, { counts = { 3, 2 } })).toBe(true)
		expect(vote.counts[1]).toBe(3)
		expect(vote.counts[2]).toBe(2)
	end)

	it("ignores counts that don't fit the two maps", function()
		local vote = open()
		expect(MapVoteModel.tally(vote, { counts = { 3 } })).toBe(false)
		expect(MapVoteModel.tally(vote, { counts = { 1, 0 / 0 } })).toBe(false)
		expect(MapVoteModel.tally(vote, nil)).toBe(false)
		expect(vote.counts[2]).toBe(1)
	end)

	it("ignores a tally after the result", function()
		local vote = open()
		MapVoteModel.finish(vote, { id = "CafeteriaClash", byVote = true, counts = { 2, 1 } })
		expect(MapVoteModel.tally(vote, { counts = { 0, 5 } })).toBe(false)
		expect(vote.counts[2]).toBe(1)
	end)
end)

describe("MapVoteModel.choose", function()
	it("sends the tapped map's id and remembers it as this player's vote", function()
		local vote = open()
		expect(MapVoteModel.choose(vote, 2, NOW)).toBe("GrandmasBackyard")
		expect(vote.mine).toBe(2)
	end)

	it("lets the player change their mind, but sends nothing for the same map twice", function()
		local vote = open()
		MapVoteModel.choose(vote, 2, NOW)
		expect(MapVoteModel.choose(vote, 2, NOW + 1)).toBeNil()
		expect(MapVoteModel.choose(vote, 1, NOW + 1)).toBe("CafeteriaClash")
		expect(vote.mine).toBe(1)
	end)

	it("sends nothing for a change too soon after the last one, so the server's limit never drops a vote", function()
		local vote = open()
		MapVoteModel.choose(vote, 1, NOW)
		expect(MapVoteModel.choose(vote, 2, NOW + MapVoteModel.TAP_SECONDS / 2)).toBeNil()
		expect(vote.mine).toBe(1)
		expect(MapVoteModel.choose(vote, 2, NOW + MapVoteModel.TAP_SECONDS * 2)).toBe("GrandmasBackyard")
	end)

	it("sends nothing for a tap just as the vote opens: a thumb still on JUMP or DODGE is over a card", function()
		local vote = assert(MapVoteModel.new(payload(), NOW))
		expect(MapVoteModel.choose(vote, 2, NOW + MapVoteModel.OPEN_SECONDS / 2)).toBeNil()
		expect(vote.mine).toBeNil()
		expect(MapVoteModel.choose(vote, 2, NOW + MapVoteModel.OPEN_SECONDS * 2)).toBe("GrandmasBackyard")
	end)

	it("waits again when the cards come back from behind the menu", function()
		local vote = open()
		MapVoteModel.shown(vote, NOW)
		expect(MapVoteModel.choose(vote, 2, NOW + MapVoteModel.OPEN_SECONDS / 2)).toBeNil()
		expect(MapVoteModel.choose(vote, 2, NOW + MapVoteModel.OPEN_SECONDS * 2)).toBe("GrandmasBackyard")
	end)

	it("sends nothing once the time is up, after the result, or for a slot that isn't a card", function()
		local vote = open()
		expect(MapVoteModel.choose(vote, 1, NOW + 10)).toBeNil()
		expect(MapVoteModel.choose(vote, 3, NOW)).toBeNil()
		expect(MapVoteModel.choose(vote, 0, NOW)).toBeNil()
		MapVoteModel.finish(vote, { id = "CafeteriaClash", byVote = false, counts = { 0, 0 } })
		expect(MapVoteModel.choose(vote, 2, NOW)).toBeNil()
		expect(vote.mine).toBeNil()
	end)
end)

describe("MapVoteModel.finish", function()
	it("marks the map that plays next and keeps the final counts", function()
		local vote = open()
		expect(MapVoteModel.finish(vote, { id = "GrandmasBackyard", byVote = true, counts = { 1, 4 } })).toBe(2)
		expect(vote.winner).toBe(2)
		expect(vote.counts[2]).toBe(4)
	end)

	it("still marks the rotation's pick after a tie", function()
		local vote = open()
		expect(MapVoteModel.finish(vote, { id = "CafeteriaClash", byVote = false, counts = { 2, 2 } })).toBe(1)
	end)

	it("keeps the last counts when the result's counts are wrong", function()
		local vote = open()
		local wrong = { 1, "x" :: any }
		expect(MapVoteModel.finish(vote, { id = "GrandmasBackyard", byVote = true, counts = wrong })).toBe(2)
		expect(vote.counts[2]).toBe(1)
	end)

	it("closes without a winner when the map that loaded wasn't on offer", function()
		local vote = open()
		expect(MapVoteModel.finish(vote, { id = "Elsewhere", byVote = false, counts = { 0, 0 } })).toBeNil()
		expect(vote.closed).toBe(true)
		expect(MapVoteModel.finish(vote, nil)).toBeNil()
	end)
end)

describe("MapVoteModel.tied", function()
	it("is true only when both maps have the same votes, and at least one each", function()
		local vote = open()
		MapVoteModel.finish(vote, { id = "CafeteriaClash", byVote = false, counts = { 2, 2 } })
		expect(MapVoteModel.tied(vote)).toBe(true)
		vote.counts = { 0, 0 }
		expect(MapVoteModel.tied(vote)).toBe(false)
		vote.counts = { 1, 2 }
		expect(MapVoteModel.tied(vote)).toBe(false)
	end)
end)

describe("MapVoteModel.secondsLeft", function()
	it("counts down in whole seconds and stops at zero", function()
		local vote = open()
		expect(MapVoteModel.secondsLeft(vote, NOW)).toBe(10)
		expect(MapVoteModel.secondsLeft(vote, NOW + 9.2)).toBe(1)
		expect(MapVoteModel.secondsLeft(vote, NOW + 30)).toBe(0)
	end)
end)

describe("MapVoteModel.look", function()
	it("gives every launch map its own colour", function()
		local cafe = MapVoteModel.look("CafeteriaClash", 1)
		local yard = MapVoteModel.look("GrandmasBackyard", 2)
		expect(cafe.color).never.toBe(yard.color)
	end)

	it("keeps a launch map's colour whichever card it is on", function()
		expect(MapVoteModel.look("GrandmasBackyard", 1).color).toBe(MapVoteModel.look("GrandmasBackyard", 2).color)
	end)

	it("gives an unknown map a look by its slot, so the two cards never match", function()
		expect(MapVoteModel.look("NewMap", 1).color).never.toBe(MapVoteModel.look("OtherMap", 2).color)
	end)
end)

describe("MapVoteModel.layout", function()
	-- The safe area under the top bar: iPhone SE, the same with a home bar, Galaxy A06, iPhone 7, iPhone 17 Pro.
	local PHONES = {
		Vector2.new(568, 262),
		Vector2.new(568, 242),
		Vector2.new(705, 280),
		Vector2.new(667, 317),
		Vector2.new(750, 323),
	}
	local OUTLINE = 5
	local EDGE = 8 -- px clear of the safe area's edges
	local TILT = math.rad(MapVoteModel.TILT)

	-- Half of what a card covers each way: it leans, but its round corners keep it from reaching a square's corners.
	local function half(size: number): number
		local corner = 0.115 * size
		return (size / 2 - corner) * (math.cos(TILT) + math.sin(TILT)) + corner + OUTLINE
	end

	it("leaves a PC as it was", function()
		for _, area in { Vector2.new(1920, 1022), Vector2.new(1366, 710), Vector2.new(1024, 710) } do
			expect(MapVoteModel.layout(area)).toBeNil()
		end
	end)

	it("makes a phone's cards bigger: they were 0.68 of the height", function()
		for _, area in PHONES do
			local layout = assert(MapVoteModel.layout(area))
			expect(layout.size / area.Y).toBeGreaterThan(0.72)
		end
	end)

	it("keeps the cards on the screen, apart and under the title, with and without the pack strip", function()
		for _, area in PHONES do
			for _, beside in { 0, MapVoteModel.PACK_STRIP } do
				local layout = assert(MapVoteModel.layout(area, beside))
				local reach = half(layout.size)
				local at = `{area} {beside}`
				expect(`{at} left {layout.left - reach >= EDGE}`).toBe(`{at} left true`)
				expect(`{at} right {layout.right + reach <= area.X - math.max(beside, EDGE)}`).toBe(`{at} right true`)
				expect(`{at} apart {layout.right - layout.left >= 2 * reach}`).toBe(`{at} apart true`)
				expect(`{at} top {layout.y - reach >= MapVoteModel.TITLE_ROW}`).toBe(`{at} top true`)
				expect(`{at} bottom {layout.y + reach <= area.Y - EDGE}`).toBe(`{at} bottom true`)
			end
		end
	end)

	it("keeps the size when a pack waits, and centres the cards when none does", function()
		for _, area in PHONES do
			local alone = assert(MapVoteModel.layout(area))
			local packed = assert(MapVoteModel.layout(area, MapVoteModel.PACK_STRIP))
			expect(packed.size).toBe(alone.size)
			expect((alone.left + alone.right) / 2).toBeCloseTo(area.X / 2)
		end
	end)
end)

describe("MapVoteModel.pack", function()
	it("offers a pack only while an opening still fits, then says it is saved", function()
		local vote = open()
		expect(MapVoteModel.pack(vote, 2, 2)).toBe("Open")
		expect(MapVoteModel.pack(vote, 2, 0)).toBe("Saved")
		MapVoteModel.finish(vote, { id = "CafeteriaClash", counts = { 2, 1 } })
		expect(MapVoteModel.pack(vote, 2, 2)).toBe("Saved") -- the winner is up: nothing takes a press any more
	end)

	it("shows nothing without a pack, or before the server has said", function()
		expect(MapVoteModel.pack(open(), 0, 0)).toBeNil()
		expect(MapVoteModel.pack(open(), nil, 0)).toBeNil()
	end)
end)

describe("MapVoteModel.packSpot", function()
	-- The phones above, then iPads, a laptop, a PC and an ultrawide.
	local AREAS = {
		Vector2.new(568, 262),
		Vector2.new(568, 242),
		Vector2.new(705, 280),
		Vector2.new(667, 317),
		Vector2.new(750, 323),
		Vector2.new(1024, 718),
		Vector2.new(1180, 770),
		Vector2.new(1366, 710),
		Vector2.new(1920, 1022),
		Vector2.new(3440, 1382),
	}

	it("keeps OPEN PACK a thumb wide, on the screen and 8 px off the cards, the winner's growth too", function()
		local tilt = math.rad(MapVoteModel.TILT)
		for _, area in AREAS do
			local spot, layout = MapVoteModel.packSpot(area), MapVoteModel.layout(area, MapVoteModel.PACK_STRIP)
			local wide = MapVoteModel.WIDE
			local size = if layout then layout.size else math.min(wide.width * area.X, wide.height * area.Y) * wide.grow
			local corner = 0.115 * size
			local reach = (size / 2 - corner) * (math.cos(tilt) + math.sin(tilt)) + corner + 5 -- its outline too
			local left = if layout then layout.left else wide.left * area.X - spot.shift
			local right = if layout then layout.right else wide.right * area.X - spot.shift
			expect(`{area} clear of the card: {spot.x - spot.width / 2 - (right + reach) >= 8}`).toBe(
				`{area} clear of the card: true`
			)
			expect(`{area} on the screen: {area.X - (spot.x + spot.width / 2) >= 7.99}`).toBe(
				`{area} on the screen: true`
			)
			expect(`{area} the other card too: {left - reach >= 7.99}`).toBe(`{area} the other card too: true`)
			expect(`{area} wide enough: {spot.width >= 100}`).toBe(`{area} wide enough: true`)
		end
	end)

	it("moves a PC's cards only when the strip beside them is too narrow", function()
		expect(MapVoteModel.packSpot(Vector2.new(1920, 1022)).shift).toBe(0)
		expect(MapVoteModel.packSpot(Vector2.new(1024, 718)).shift).toBeGreaterThan(0)
	end)
end)
