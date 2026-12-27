--!strict
-- AimedCurses (#106): the Curse running on each player, how many landed this round, and what its listeners hear.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local AimedCurses = require(ServerScriptService.Server.Combat.AimedCurses)
local Cards = require(ReplicatedStorage.Shared.Cards)
local CombatConfig = require(ServerScriptService.Server.Combat.CombatConfig)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterEach = JestGlobals.afterEach

local ME, FOE, OTHER, BOT = 1, 2, 3, -4
local NOW, ROUND_END = 100, 190
local SAUCE = Cards.get("SauceTrail") :: Cards.Card -- 10 s
local BUTTER = Cards.get("ButterFingers") :: Cards.Card -- 2 reloads at 2x
local MELON = Cards.get("MelonHead") :: Cards.Card -- a 2x head for 8 s

-- What listeners hear, as text (a list can't hold nil), with the Curse and the immunity they read at that moment.
local function listen(now: number): { string }
	local heard: { string } = {}
	AimedCurses.onChanged(function(id: number, by: number?, replaced: string?)
		local state = AimedCurses.state(id, now)
		table.insert(heard, `{id} by {by} replaced {replaced}: {state.cardId} immune={state.immune}`)
	end)
	return heard
end

afterEach(function()
	AimedCurses.reset()
end)

describe("AimedCurses", function()
	it("runs one Curse per player: a new one takes the old one's place", function()
		AimedCurses.land(ME, SAUCE, FOE, NOW, ROUND_END)
		AimedCurses.land(ME, BUTTER, OTHER, NOW + 1, ROUND_END)
		expect(AimedCurses.state(ME, NOW + 1)).toEqual({
			target = ME,
			cardId = "ButterFingers",
			endsAt = ROUND_END,
			usesLeft = 2,
			immune = true,
		})
	end)

	it("makes a player immune after 2 this round, the same card twice included, and nobody else", function()
		AimedCurses.land(ME, SAUCE, FOE, NOW, ROUND_END)
		expect(AimedCurses.isImmune(ME)).toBe(false)
		AimedCurses.land(ME, SAUCE, FOE, NOW + 1, ROUND_END)
		expect(AimedCurses.isImmune(ME)).toBe(true)
		expect(AimedCurses.running(ME, NOW + 10.9)).toBe("SauceTrail")
		expect(AimedCurses.running(ME, NOW + 11)).toBeNil()
		expect(AimedCurses.isImmune(ME)).toBe(true)
		expect(AimedCurses.isImmune(OTHER)).toBe(false)
	end)

	it("never runs past the round's end", function()
		AimedCurses.land(ME, SAUCE, FOE, ROUND_END - 3, ROUND_END)
		expect(AimedCurses.state(ME, ROUND_END - 3).endsAt).toBe(ROUND_END)
	end)

	it("slows only the cursed player's next 2 reloads", function()
		AimedCurses.land(ME, BUTTER, FOE, NOW, ROUND_END)
		expect(AimedCurses.value(ME, "ReloadTime", 2, NOW)).toBe(4)
		expect(AimedCurses.value(OTHER, "ReloadTime", 2, NOW)).toBe(2)
		expect({ AimedCurses.spend(ME, "ReloadTime", NOW), AimedCurses.spend(ME, "ReloadTime", NOW) }).toEqual({
			true,
			true,
		})
		expect(AimedCurses.spend(ME, "ReloadTime", NOW)).toBe(false)
		expect(AimedCurses.value(ME, "ReloadTime", 2, NOW)).toBe(2)
		expect(AimedCurses.running(ME, NOW)).toBeNil()
	end)
end)

describe("AimedCurses.headScale", function()
	it("is 2 for 8 s on a player with Melon Head, and 1 for everyone else", function()
		AimedCurses.land(ME, MELON, FOE, NOW, ROUND_END)
		expect(AimedCurses.headScale(ME, NOW)).toBe(2)
		expect(AimedCurses.headScale(ME, NOW + 7.9)).toBe(2)
		expect(AimedCurses.headScale(ME, NOW + 8)).toBe(1)
		expect(AimedCurses.headScale(FOE, NOW)).toBe(1)
	end)

	it("goes back to 1 when another Curse takes its place, and when the round ends", function()
		AimedCurses.land(ME, MELON, FOE, NOW, ROUND_END)
		AimedCurses.land(ME, SAUCE, FOE, NOW + 1, ROUND_END)
		expect(AimedCurses.headScale(ME, NOW + 1)).toBe(1)
		AimedCurses.land(OTHER, MELON, FOE, NOW, ROUND_END)
		AimedCurses.clear()
		expect(AimedCurses.headScale(OTHER, NOW + 1)).toBe(1)
	end)

	it("is never more than combat's head zone can grow, for any card", function()
		for _, card in Cards.all() do
			for _, effect in card.effects :: { any } do
				local scale = effect.headScale or 1
				expect(`{card.id} fits={scale <= CombatConfig.MaxHeadScale}`).toBe(`{card.id} fits=true`)
			end
		end
	end)
end)

describe("AimedCurses listeners", function()
	it("hear who changed, and for a throw who threw it and which running Curse it replaced", function()
		local heard = listen(NOW + 30)
		AimedCurses.land(ME, SAUCE, FOE, NOW + 25, ROUND_END)
		AimedCurses.land(ME, BUTTER, OTHER, NOW + 26, ROUND_END)
		AimedCurses.land(OTHER, SAUCE, ME, NOW, ROUND_END)
		AimedCurses.land(OTHER, BUTTER, FOE, NOW + 27, ROUND_END) -- the first one ended at NOW + 10
		expect(heard).toEqual({
			`{ME} by {FOE} replaced nil: SauceTrail immune=false`,
			`{ME} by {OTHER} replaced SauceTrail: ButterFingers immune=true`,
			`{OTHER} by {ME} replaced nil: nil immune=false`,
			`{OTHER} by {FOE} replaced nil: ButterFingers immune=true`,
		})
	end)

	it("hear when a Curse is used up, and that the player stays immune if 2 landed", function()
		for landed = 1, 2 do
			AimedCurses.reset()
			for _ = 1, landed do
				AimedCurses.land(ME, BUTTER, FOE, NOW, ROUND_END)
			end
			local heard = listen(NOW)
			AimedCurses.spend(OTHER, "ReloadTime", NOW)
			AimedCurses.spend(ME, "ReloadTime", NOW)
			AimedCurses.spend(ME, "ReloadTime", NOW)
			AimedCurses.spend(ME, "ReloadTime", NOW)
			local immune = landed == 2
			expect(heard).toEqual({
				`{ME} by nil replaced nil: ButterFingers immune={immune}`,
				`{ME} by nil replaced nil: nil immune={immune}`,
			})
			expect(AimedCurses.state(ME, NOW)).toEqual({ target = ME, immune = immune })
		end
	end)

	it("hear nothing more once disconnected, and one that errors stops nobody", function()
		AimedCurses.onChanged(function()
			error("listener bug (expected in this spec)")
		end)
		local calls = 0
		local disconnect = AimedCurses.onChanged(function()
			calls += 1
		end)
		AimedCurses.land(ME, SAUCE, FOE, NOW, ROUND_END)
		disconnect()
		AimedCurses.land(ME, SAUCE, FOE, NOW, ROUND_END)
		expect(calls).toBe(1)
	end)
end)

describe("AimedCurses when a player leaves or the round ends", function()
	it("moves the Curse and the count to the bot that takes the slot", function()
		AimedCurses.land(ME, BUTTER, FOE, NOW, ROUND_END)
		local heard = listen(NOW)
		AimedCurses.adopt(ME, BOT)
		AimedCurses.adopt(OTHER, FOE) -- no Curse landed on them: nothing to move
		expect(heard).toEqual({
			`{ME} by nil replaced nil: nil immune=false`,
			`{BOT} by nil replaced nil: ButterFingers immune=false`,
		})
		expect(AimedCurses.state(ME, NOW)).toEqual({ target = ME, immune = false })
		AimedCurses.land(BOT, SAUCE, FOE, NOW, ROUND_END)
		expect(AimedCurses.isImmune(BOT)).toBe(true)
		AimedCurses.adopt(BOT, ME) -- a takeover that failed is undone
		expect(AimedCurses.running(ME, NOW)).toBe("SauceTrail")
		expect(AimedCurses.isImmune(ME)).toBe(true)
	end)

	it("ends everything at the round's end, and forgets a leaver", function()
		for _, id in { OTHER, ME, ME } do
			AimedCurses.land(id, SAUCE, FOE, NOW, ROUND_END)
		end
		expect(AimedCurses.targets()).toEqual({ ME, OTHER })
		local heard = listen(NOW)
		AimedCurses.clear()
		AimedCurses.clear()
		expect(heard).toEqual({
			`{ME} by nil replaced nil: nil immune=false`,
			`{OTHER} by nil replaced nil: nil immune=false`,
		})
		expect(AimedCurses.targets()).toEqual({})

		AimedCurses.land(ME, SAUCE, FOE, NOW, ROUND_END)
		table.clear(heard)
		AimedCurses.forget(OTHER)
		AimedCurses.forget(ME)
		expect(heard).toEqual({ `{ME} by nil replaced nil: nil immune=false` })
		expect(AimedCurses.targets()).toEqual({})
	end)
end)

return nil
