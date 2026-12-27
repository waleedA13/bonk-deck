--!strict
-- Spec for src/client/ui/CardBar/Refusals.luau: why a card can't be played, and the line that says so (#109).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Refusals = require(StarterPlayer.StarterPlayerScripts.Client.ui.CardBar.Refusals)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("Refusals.blocked", function()
	it("lets you play only while a round runs and you are in it", function()
		expect(Refusals.blocked("Round", true, true)).toBeNil()
		expect(Refusals.blocked("Round", false, true)).toBe("NotAlive")
		expect(Refusals.blocked("Round", false, false)).toBe("NotAlive")
	end)

	it("waits for your body when the round has you but you haven't spawned yet", function()
		expect(Refusals.blocked("Round", true, false)).toBe("NotSpawned")
	end)

	it("waits for the next round in every other phase, also for someone still marked as in", function()
		for _, phase in { "Intermission", "Draft", "MatchEnd" } do
			expect(Refusals.blocked(phase, true, true)).toBe("NotInRound")
			expect(Refusals.blocked(phase, false, false)).toBe("NotInRound")
		end
	end)

	it("waits while the phase isn't known yet", function()
		expect(Refusals.blocked(nil, true, true)).toBe("NotInRound")
	end)
end)

describe("Refusals.text", function()
	it("says why, for each reason a player can meet", function()
		expect(Refusals.text("NotInRound")).toBe("Wait for the next round")
		expect(Refusals.text("NotAlive")).toBe("You're out this round")
		expect(Refusals.text("NotSpawned")).toBe("Wait until you spawn")
		expect(Refusals.text("NeedsTarget")).toBe("Needs a target")
		expect(Refusals.text("WeaponHeld")).toBe("You have this weapon")
		expect(Refusals.text("AddsNothing")).toBe("Adds nothing right now")
		expect(Refusals.text("NotHeld")).toBe("That card is gone")
		expect(Refusals.text("BadTarget")).toBe("Pick another player")
		expect(Refusals.text("TargetDown")).toBe("They're out right now")
		expect(Refusals.text("Immune")).toBe("They're immune this round")
		expect(Refusals.text("TooFar")).toBe("Too far away")
		expect(Refusals.text("NoSight")).toBe("Something's in the way")
	end)

	it("falls back to a general line for no answer or a reason it doesn't know", function()
		expect(Refusals.text(nil)).toBe("Didn't work, try again")
		expect(Refusals.text("RateLimited")).toBe("Didn't work, try again")
	end)
end)
