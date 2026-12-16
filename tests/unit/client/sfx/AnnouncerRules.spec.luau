--!strict
-- Announcer rules (#23): which call each event makes, line rotation, Meme Mode, one voice at a time.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local AnnouncerRules = require(StarterPlayer.StarterPlayerScripts.Client.sfx.AnnouncerRules)
local AudioConfig = require(ReplicatedStorage.Shared.Audio.AudioConfig)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local events = AudioConfig.Announcer.events

describe("AnnouncerRules.knockout", function()
	it("calls a plain knockout", function()
		local s = AnnouncerRules.new()
		expect(AnnouncerRules.knockout(s, { victim = 2, attacker = 1 }, nil, 0)).toBe("Knockout")
	end)

	it("calls the Leader going down over anything else", function()
		local s = AnnouncerRules.new()
		AnnouncerRules.knockout(s, { victim = 3, attacker = 1 }, nil, 0)
		expect(AnnouncerRules.knockout(s, { victim = 2, attacker = 1 }, 2, 1)).toBe("LeaderDown")
	end)

	it("calls a double when one player gets two knockouts inside the window", function()
		local s = AnnouncerRules.new()
		AnnouncerRules.knockout(s, { victim = 2, attacker = 1 }, nil, 10)
		expect(AnnouncerRules.knockout(s, { victim = 3, attacker = 1 }, nil, 10 + AnnouncerRules.DOUBLE_WINDOW - 0.1)).toBe(
			"DoubleKnockout"
		)
		expect(AnnouncerRules.knockout(s, { victim = 4, attacker = 1 }, nil, 20)).toBe("Knockout")
	end)

	it("calls a storm knockout (no attacker) a plain knockout and ignores a bad payload", function()
		local s = AnnouncerRules.new()
		expect(AnnouncerRules.knockout(s, { victim = 2 }, nil, 0)).toBe("Knockout")
		expect(AnnouncerRules.knockout(s, nil, nil, 0)).toBe(nil)
		expect(AnnouncerRules.knockout(s, { victim = "x" }, nil, 0)).toBe(nil)
	end)
end)

describe("AnnouncerRules.roundState", function()
	it("calls the round start once, when the phase turns to Round", function()
		local s = AnnouncerRules.new()
		expect(AnnouncerRules.roundState(s, { phase = "Intermission", round = 1, endsAt = 0 })).toBe(nil)
		expect(AnnouncerRules.roundState(s, { phase = "Round", round = 1, endsAt = 0 })).toBe("RoundStart")
		expect(AnnouncerRules.roundState(s, { phase = "Round", round = 1, endsAt = 0 })).toBe(nil)
	end)

	it("calls the round's winner or nobody when the draft opens", function()
		local s = AnnouncerRules.new()
		AnnouncerRules.roundState(s, { phase = "Round", round = 1, endsAt = 0 })
		expect(AnnouncerRules.roundState(s, { phase = "Draft", round = 1, endsAt = 0, winner = 5 })).toBe("RoundWin")
		AnnouncerRules.roundState(s, { phase = "Round", round = 2, endsAt = 0 })
		expect(AnnouncerRules.roundState(s, { phase = "Draft", round = 2, endsAt = 0 })).toBe("RoundNoWinner")
	end)

	it("calls the match win at the match end", function()
		local s = AnnouncerRules.new()
		AnnouncerRules.roundState(s, { phase = "Round", round = 5, endsAt = 0 })
		expect(AnnouncerRules.roundState(s, { phase = "MatchEnd", round = 5, endsAt = 0, winner = 5 })).toBe("MatchWin")
	end)

	it("stays quiet on the first state a late joiner gets, then calls live changes", function()
		for _, phase in { "Round", "Draft", "MatchEnd" } do
			local s = AnnouncerRules.new()
			expect(AnnouncerRules.roundState(s, { phase = phase, round = 2, endsAt = 0, winner = 5 })).toBe(nil)
		end
		local s = AnnouncerRules.new()
		AnnouncerRules.roundState(s, { phase = "Draft", round = 2, endsAt = 0 })
		expect(AnnouncerRules.roundState(s, { phase = "Round", round = 3, endsAt = 0 })).toBe("RoundStart")
	end)
end)

describe("AnnouncerRules.line", function()
	it("rotates through an event's lines", function()
		local s = AnnouncerRules.new()
		local seen = {}
		for _ = 1, #events.Knockout do
			local line = AnnouncerRules.line(s, events, "Knockout", true)
			seen[(line :: any).text] = true
		end
		for _, l in events.Knockout do
			expect(seen[l.text]).toBe(true)
		end
	end)

	it("skips meme lines when Meme Mode is off", function()
		local s = AnnouncerRules.new()
		for _ = 1, 6 do
			local line = AnnouncerRules.line(s, events, "MatchWin", false)
			expect(line and line.meme).toBeFalsy()
		end
	end)

	it("returns nil for an unknown event", function()
		expect(AnnouncerRules.line(AnnouncerRules.new(), events, "Nope", true)).toBe(nil)
	end)

	it("has a visual twin icon for every event", function()
		for name in events do
			expect(AnnouncerRules.ICONS[name]).toBeDefined()
		end
	end)
end)

describe("AnnouncerRules queue", function()
	it("plays at once when nothing is speaking", function()
		local s = AnnouncerRules.new()
		AnnouncerRules.offer(s, "Knockout", 0)
		expect(AnnouncerRules.take(s, 0)).toBe("Knockout")
		expect(AnnouncerRules.take(s, 0)).toBe(nil)
	end)

	it("keeps the most important waiting call", function()
		local s = AnnouncerRules.new()
		AnnouncerRules.offer(s, "Knockout", 0)
		AnnouncerRules.offer(s, "RoundWin", 0)
		AnnouncerRules.offer(s, "Knockout", 0)
		expect(AnnouncerRules.take(s, 0)).toBe("RoundWin")
	end)

	it("drops a call that waited too long", function()
		local s = AnnouncerRules.new()
		AnnouncerRules.offer(s, "Knockout", 0)
		expect(AnnouncerRules.take(s, AnnouncerRules.STALE + 0.1)).toBe(nil)
	end)
end)
