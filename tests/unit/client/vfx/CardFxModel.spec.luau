--!strict
-- The card effects' rules (#138): who holds which card, when a pick is played, a held card's sounds, far hits, jumps and landings.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Cards = require(ReplicatedStorage.Shared.Cards)
local CombatConfig = require(ServerScriptService.Server.Combat.CombatConfig)
local CardFxModel = require(StarterPlayer.StarterPlayerScripts.Client.vfx.CardFxModel)
local SoundManifest = require(StarterPlayer.StarterPlayerScripts.Client.sfx.SoundManifest)
local ViewmodelCard = require(StarterPlayer.StarterPlayerScripts.Client.vfx.Viewmodel.ViewmodelCard)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("CardFxModel.onPlayed", function()
	it("records the card for that player and says to play it", function()
		local s = CardFxModel.new()
		expect(CardFxModel.onPlayed(s, { playerId = 7, cardId = "Zoomies" })).toBe(true)
		expect(CardFxModel.holds(s, 7, "Zoomies")).toBe(true)
		expect(CardFxModel.holds(s, 8, "Zoomies")).toBe(false)
	end)

	it("ignores a bad payload or an unknown card", function()
		local s = CardFxModel.new()
		for _, bad in { nil :: any, 5, {}, { playerId = "x", cardId = "Zoomies" }, { playerId = 7, cardId = "Nope" } } do
			expect(CardFxModel.onPlayed(s, bad)).toBe(false)
		end
		expect(CardFxModel.holds(s, 7, "Nope")).toBe(false)
	end)

	it("plays a Curse but does not make the picker its holder", function()
		local s = CardFxModel.new()
		expect(CardFxModel.onPlayed(s, { playerId = 7, cardId = "SauceTrail" })).toBe(true)
		expect(CardFxModel.holds(s, 7, "SauceTrail")).toBe(false)
	end)
end)

describe("CardFxModel.clear and remove", function()
	it("forgets everyone at match end and one player on leave", function()
		local s = CardFxModel.new()
		CardFxModel.onPlayed(s, { playerId = 7, cardId = "Zoomies" })
		CardFxModel.onPlayed(s, { playerId = 8, cardId = "MoonShoes" })
		CardFxModel.remove(s, 7)
		expect(CardFxModel.holds(s, 7, "Zoomies")).toBe(false)
		expect(CardFxModel.holds(s, 8, "MoonShoes")).toBe(true)
		CardFxModel.clear(s)
		expect(CardFxModel.holds(s, 8, "MoonShoes")).toBe(false)
	end)
end)

-- A client that saw a draft open live at t = 0; it closes into the round at t = 10.
local function openDraft(): CardFxModel.Waiting
	local w = CardFxModel.newWaiting("Round")
	CardFxModel.phase(w, "Draft", 0)
	return w
end

describe("CardFxModel.due", function()
	it("holds a pick for the body that spawns after the draft closes, then gives it once", function()
		local w = openDraft()
		CardFxModel.hold(w, 7, "Zoomies", 1)
		expect(CardFxModel.due(w, 7, 1, 2)).toEqual({}) -- still picking
		CardFxModel.phase(w, "Round", 10)
		expect(CardFxModel.due(w, 7, 1, 10)).toEqual({}) -- the body from the round before
		expect(CardFxModel.due(w, 7, nil, 10.2)).toEqual({}) -- no body yet
		expect(CardFxModel.due(w, 8, 10.5, 11)).toEqual({}) -- somebody else
		expect(CardFxModel.due(w, 7, 10.5, 11)).toEqual({ "Zoomies" })
		expect(CardFxModel.due(w, 7, 10.5, 11)).toEqual({})
	end)

	it("keeps both cards of a last place, in the order they were picked", function()
		local w = openDraft()
		CardFxModel.hold(w, 7, "Zoomies", 1)
		CardFxModel.hold(w, 7, "MoonShoes", 2)
		CardFxModel.phase(w, "Round", 10)
		expect(CardFxModel.due(w, 7, 10.5, 11)).toEqual({ "Zoomies", "MoonShoes" })
	end)

	it("plays an auto-pick heard just after the close, even once an earlier card has played", function()
		local w = openDraft()
		CardFxModel.hold(w, 7, "Zoomies", 1)
		CardFxModel.phase(w, "Round", 10)
		expect(CardFxModel.due(w, 7, 10.5, 10.6)).toEqual({ "Zoomies" })
		CardFxModel.hold(w, 7, "MoonShoes", 10.7)
		CardFxModel.hold(w, 8, "ThiccSkin", 10.7)
		expect(CardFxModel.due(w, 7, 10.5, 10.7)).toEqual({ "MoonShoes" })
		expect(CardFxModel.due(w, 8, 10.4, 10.7)).toEqual({ "ThiccSkin" })
	end)

	it("never plays the cards a joining player is sent", function()
		local w = CardFxModel.newWaiting("Draft") -- open already: not seen opening
		CardFxModel.hold(w, 7, "Zoomies", 1)
		CardFxModel.phase(w, "Round", 10)
		expect(CardFxModel.due(w, 7, 10.5, 11)).toEqual({})
	end)

	it("forgets picks when the match ends in the draft, when a new draft opens and when the player leaves", function()
		local w = openDraft()
		CardFxModel.hold(w, 7, "Zoomies", 1)
		CardFxModel.phase(w, "MatchEnd", 5)
		CardFxModel.phase(w, "Draft", 100)
		CardFxModel.hold(w, 7, "MoonShoes", 101)
		CardFxModel.hold(w, 8, "ThiccSkin", 101)
		w.picks[8] = nil
		CardFxModel.phase(w, "Round", 112)
		expect(CardFxModel.due(w, 7, 112.5, 113)).toEqual({ "MoonShoes" })
		expect(CardFxModel.due(w, 8, 112.5, 113)).toEqual({})
	end)
end)

describe("CardFxModel.inherits", function()
	it("knows a leaver's cards sent again under the bot that takes their slot, before its first body", function()
		local w = openDraft()
		expect(CardFxModel.inherits(w, -1001, 1)).toBe(true)
		CardFxModel.body(w, -1001)
		expect(CardFxModel.inherits(w, -1001, 1)).toBe(false) -- from now on its cards are its own picks
		expect(CardFxModel.inherits(w, 7, 1)).toBe(false) -- a player only gets cards by picking them
	end)

	it("plays the own pick of a bot that took a knocked-out leaver's slot, so it had no body yet", function()
		local w = openDraft()
		CardFxModel.phase(w, "Round", 10)
		expect(CardFxModel.inherits(w, -1001, 10.1)).toBe(false) -- everyone's picks are shown at the close
		expect(CardFxModel.inherits(w, -1001, 14)).toBe(true) -- a takeover during the round
	end)
end)

describe("CardFxModel.sounds", function()
	it("names the held card's sound for its moment, and none for anyone else or another moment", function()
		local s = CardFxModel.new()
		local held = { "MoonShoes", "TripleJump", "VampireFangs", "ExtraCrispy", "ThiccSkin", "BiggerMag" }
		for _, cardId in { "SnackBreak", "BouncyBullets", "GravityIsOptional", table.unpack(held) } do
			CardFxModel.onPlayed(s, { playerId = 7, cardId = cardId })
		end
		expect(CardFxModel.sounds(s, 7, "jump")).toEqual({ "MoonShoesJump" })
		expect(CardFxModel.sounds(s, 7, "land")).toEqual({ "MoonShoesLand" })
		expect(CardFxModel.sounds(s, 7, "airJump")).toEqual({ "TripleJumpAir" })
		expect(CardFxModel.sounds(s, 7, "hurt")).toEqual({ "ThiccSkinHurt" })
		expect(CardFxModel.sounds(s, 7, "reload")).toEqual({ "BiggerMagReload" })
		expect(CardFxModel.sounds(s, 7, "heal")).toEqual({ "SnackBreakHeal" })
		expect(CardFxModel.sounds(s, 7, "bounce")).toEqual({ "BulletBounce" })
		expect(CardFxModel.sounds(s, 7, "glideOpen")).toEqual({ "GlideOpen" })
		expect(CardFxModel.sounds(s, 7, "glideClose")).toEqual({ "GlideClose" })
		local hit = CardFxModel.sounds(s, 7, "hit")
		table.sort(hit)
		expect(hit).toEqual({ "ExtraCrispyHit", "VampireFangsHeal" })
		expect(CardFxModel.sounds(s, 8, "jump")).toEqual({})
		CardFxModel.clear(s)
		expect(CardFxModel.sounds(s, 7, "jump")).toEqual({})
	end)

	it("only names sounds the manifest has", function()
		for _, byCard in CardFxModel.SOUNDS do
			for _, name in byCard do
				expect(SoundManifest.Sounds[name]).never.toBeNil()
			end
		end
	end)
end)

describe("CardFxModel.farHit", function()
	local BEYOND = ((Cards.get("RocketNoodles") :: any).effects[1] :: any).beyond

	-- A shot along -Z that hit `studs` from the server's muzzle, as CombatService sends it
	local function hit(studs: number): any
		local chest = Vector3.new(5, 10, -3)
		local position = chest - Vector3.zAxis * (CombatConfig.MuzzleForward + studs)
		return { shotId = 1, position = position, from = chest }
	end

	it("is a hit past the card's distance, measured from the muzzle like the server does", function()
		expect(CardFxModel.farHit(hit(3), "RocketNoodles")).toBe(false)
		expect(CardFxModel.farHit(hit(BEYOND - 0.1), "RocketNoodles")).toBe(false)
		expect(CardFxModel.farHit(hit(BEYOND + 0.1), "RocketNoodles")).toBe(true)
	end)

	it("is never a map piece's hit, a hit from nowhere, or another card's", function()
		local far = hit(BEYOND + 50)
		expect(CardFxModel.farHit({ shotId = 0, position = far.position, from = far.from }, "RocketNoodles")).toBe(
			false
		)
		expect(CardFxModel.farHit({ shotId = 1, position = far.position }, "RocketNoodles")).toBe(false)
		expect(CardFxModel.farHit(far, "SpamClicker")).toBe(false)
	end)
end)

describe("CardFxModel.motion", function()
	it("calls a takeoff from the ground a jump", function()
		local m = CardFxModel.newMotion()
		expect(CardFxModel.motion(m, 0, true, 1 / 60)).toBe(nil)
		expect(CardFxModel.motion(m, 40, false, 1 / 60)).toBe("jump")
	end)

	it("calls a sudden rise while airborne an air jump", function()
		local m = CardFxModel.newMotion()
		CardFxModel.motion(m, 0, true, 1 / 60)
		CardFxModel.motion(m, 40, false, 1 / 60)
		for _ = 1, 30 do
			CardFxModel.motion(m, -10, false, 1 / 60)
		end
		expect(CardFxModel.motion(m, 35, false, 1 / 60)).toBe("airJump")
	end)

	it("calls touching down after a real fall a landing, but not a step off a kerb", function()
		local m = CardFxModel.newMotion()
		CardFxModel.motion(m, 0, true, 1 / 60)
		CardFxModel.motion(m, -5, false, 1 / 60)
		expect(CardFxModel.motion(m, -5, true, 1 / 60)).toBe(nil)
		CardFxModel.motion(m, 40, false, 1 / 60)
		for _ = 1, 40 do
			CardFxModel.motion(m, -30, false, 1 / 60)
		end
		expect(CardFxModel.motion(m, 0, true, 1 / 60)).toBe("land")
	end)

	it("ignores gravity and bad numbers", function()
		local m = CardFxModel.newMotion()
		CardFxModel.motion(m, 0, false, 1 / 60)
		expect(CardFxModel.motion(m, -1, false, 1 / 60)).toBe(nil)
		expect(CardFxModel.motion(m, 0 / 0, false, 1 / 60)).toBe(nil)
	end)
end)

describe("CardFxModel.glide", function()
	it("opens once as a fall slows and closes once as it stops", function()
		local m = CardFxModel.newMotion()
		expect(CardFxModel.glide(m, false)).toBeNil()
		expect(CardFxModel.glide(m, true)).toBe("glideOpen")
		expect(CardFxModel.glide(m, true)).toBeNil()
		expect(CardFxModel.glide(m, false)).toBe("glideClose")
		expect(CardFxModel.glide(m, false)).toBeNil()
	end)
end)

describe("CardFxModel.turn", function()
	it("plays a card from the hand at once, and the next when that one has hit", function()
		expect(CardFxModel.turn(nil, 100)).toBe(100)
		expect(CardFxModel.turn(90, 100)).toBe(100)
		expect(CardFxModel.turn(100 + CardFxModel.TURN, 100.2)).toBe(100 + CardFxModel.TURN)
	end)

	it("gives a card none when it would play long after it worked", function()
		local freeAt = 100
		local played = 0
		for _ = 1, 10 do -- a whole hand at once
			local at = CardFxModel.turn(freeAt, 100)
			if at then
				played += 1
				freeAt = at + CardFxModel.TURN
				expect(at - 100).toBeLessThanOrEqual(2)
			end
		end
		expect(played).toBeGreaterThan(1)
		expect(played).toBeLessThan(5)
	end)

	it("lands what isn't played after the cards in line, and before one that is played next", function()
		expect(CardFxModel.behind(nil, 100)).toBe(0)
		expect(CardFxModel.behind(99, 100)).toBe(0)
		expect(CardFxModel.behind(102, 100)).toBeGreaterThan(2)
		expect(CardFxModel.behind(102, 100)).toBeLessThan(2 + ViewmodelCard.TIMES.activate)
	end)

	it("leaves time for the slowest card to hit before the next one comes up", function()
		local slowest = 0
		for _, card in Cards.all() do
			local at = if ViewmodelCard.slams(card.id)
				then ViewmodelCard.SLAM.hit
				else ViewmodelCard.LETS_GO[card.id] or ViewmodelCard.ONTO.slap
			slowest = math.max(slowest, ViewmodelCard.TIMES.activate + at)
		end
		expect(CardFxModel.TURN).toBeGreaterThanOrEqual(slowest)
	end)
end)
