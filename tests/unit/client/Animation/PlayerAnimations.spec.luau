--!strict
-- Player animations on your own character (#158): the pure card gate PlayerAnimations keeps, which decides when the
-- card play pose is due (at the draft's close, on the body that spawns for the round, never at your own pick), and
-- shotFired, BlasterController's local shot, doing nothing without a loaded character. The tracks themselves are
-- checked in Studio.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local PlayerAnimations = require(StarterPlayer.StarterPlayerScripts.Client.Animation.PlayerAnimations)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local WINDOW = PlayerAnimations.CardWindowSeconds

-- A gate that saw a draft open live at t = 0 and an own pick at t = 1.
local function pickedDraft(): PlayerAnimations.CardGate
	local gate = PlayerAnimations.newCardGate("Round")
	PlayerAnimations.cardPhase(gate, "Draft", 0)
	PlayerAnimations.cardPick(gate, 1)
	return gate
end

describe("PlayerAnimations card gate", function()
	it("is not due at your own pick, only after the draft closes", function()
		local gate = pickedDraft()
		expect(PlayerAnimations.cardDue(gate, 1, 2)).toBe(false)
		PlayerAnimations.cardPhase(gate, "Round", 10)
		expect(PlayerAnimations.cardDue(gate, 10.5, 11)).toBe(true)
	end)

	it("plays once per draft", function()
		local gate = pickedDraft()
		PlayerAnimations.cardPhase(gate, "Round", 10)
		expect(PlayerAnimations.cardDue(gate, 10.5, 11)).toBe(true)
		expect(PlayerAnimations.cardDue(gate, 10.5, 11)).toBe(false)
		expect(PlayerAnimations.cardDue(gate, 12, 12)).toBe(false)
	end)

	it("waits for the body that spawns after the close, not the one from the round before", function()
		local gate = pickedDraft()
		PlayerAnimations.cardPhase(gate, "Round", 10)
		expect(PlayerAnimations.cardDue(gate, 3, 10)).toBe(false)
		expect(PlayerAnimations.cardDue(gate, nil, 10)).toBe(false)
		expect(PlayerAnimations.cardDue(gate, 10, 10.2)).toBe(true)
	end)

	it("is never due without an own card this draft", function()
		local gate = PlayerAnimations.newCardGate("Round")
		PlayerAnimations.cardPhase(gate, "Draft", 0)
		PlayerAnimations.cardPhase(gate, "Round", 10)
		expect(PlayerAnimations.cardDue(gate, 10.5, 11)).toBe(false)
	end)

	it("counts the auto-pick that arrives just after the close", function()
		local gate = PlayerAnimations.newCardGate("Round")
		PlayerAnimations.cardPhase(gate, "Draft", 0)
		PlayerAnimations.cardPhase(gate, "Round", 10)
		PlayerAnimations.cardPick(gate, 10.01)
		expect(PlayerAnimations.cardDue(gate, 10.5, 11)).toBe(true)
	end)

	it("ignores an own card heard outside a live draft and its close", function()
		-- a joining player hears the cards already public (the phase was Draft when they joined: not seen live)
		local joined = PlayerAnimations.newCardGate("Draft")
		PlayerAnimations.cardPick(joined, 1)
		PlayerAnimations.cardPhase(joined, "Round", 10)
		expect(PlayerAnimations.cardDue(joined, 10.5, 11)).toBe(false)
		-- mid-round, long after the close
		local late = PlayerAnimations.newCardGate("Round")
		PlayerAnimations.cardPhase(late, "Draft", 0)
		PlayerAnimations.cardPhase(late, "Round", 10)
		PlayerAnimations.cardPick(late, 10 + WINDOW + 1)
		expect(PlayerAnimations.cardDue(late, 10 + WINDOW + 1, 10 + WINDOW + 1)).toBe(false)
	end)

	it("expires when no body spawns within the window", function()
		local gate = pickedDraft()
		PlayerAnimations.cardPhase(gate, "Round", 10)
		expect(PlayerAnimations.cardDue(gate, 10 + WINDOW + 1, 10 + WINDOW + 1)).toBe(false)
	end)

	it("drops the pick when the match ends during the draft (no reveal)", function()
		local gate = pickedDraft()
		PlayerAnimations.cardPhase(gate, "MatchEnd", 10)
		PlayerAnimations.cardPhase(gate, "Intermission", 20)
		expect(PlayerAnimations.cardDue(gate, 20.5, 21)).toBe(false)
	end)

	it("forgets last draft's pick when a new draft opens", function()
		local gate = pickedDraft()
		PlayerAnimations.cardPhase(gate, "Round", 10)
		PlayerAnimations.cardPhase(gate, "Draft", 100)
		PlayerAnimations.cardPhase(gate, "Round", 112)
		expect(PlayerAnimations.cardDue(gate, 112.5, 113)).toBe(false)
	end)

	it("ignores a repeat of the same phase", function()
		local gate = pickedDraft()
		PlayerAnimations.cardPhase(gate, "Draft", 5)
		PlayerAnimations.cardPhase(gate, "Round", 10)
		expect(PlayerAnimations.cardDue(gate, 10.5, 11)).toBe(true)
	end)
end)

describe("PlayerAnimations.isOwnCard", function()
	it("is a card event about you, never another player's or a broken payload", function()
		expect(PlayerAnimations.isOwnCard({ playerId = 7, cardId = "ExtraCrispy" }, 7)).toBe(true)
		expect(PlayerAnimations.isOwnCard({ playerId = 8, cardId = "ExtraCrispy" }, 7)).toBe(false)
		expect(PlayerAnimations.isOwnCard({ cardId = "ExtraCrispy" }, 7)).toBe(false)
		expect(PlayerAnimations.isOwnCard("ExtraCrispy", 7)).toBe(false)
		expect(PlayerAnimations.isOwnCard(nil, 7)).toBe(false)
	end)
end)

describe("PlayerAnimations.shotFired", function()
	it("does nothing without a loaded character (this spec runs on a server, where no rig ever loads)", function()
		expect(function()
			PlayerAnimations.shotFired("ChickenBlaster")
			PlayerAnimations.shotFired("NoodleSniper")
			PlayerAnimations.shotFired("Banana")
		end).never.toThrow()
	end)
end)
