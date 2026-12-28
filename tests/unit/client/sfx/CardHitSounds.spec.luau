--!strict
-- What a played card sounds like as it lands (#181, #138): every card has a sound, on its look's own beats, from clips
-- the game loads anyway.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Cards = require(ReplicatedStorage.Shared.Cards)
local Client = StarterPlayer.StarterPlayerScripts.Client
local CardFxModel = require(Client.vfx.CardFxModel)
local CardGunLook = require(Client.vfx.CardGunLook)
local CardHitSounds = require(Client.sfx.CardHitSounds)
local CardWearLook = require(Client.vfx.CardWearLook)
local SoundManifest = require(Client.sfx.SoundManifest)
local ViewmodelCard = require(Client.vfx.Viewmodel.ViewmodelCard)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

-- shortcut: these nine come with #181's PR 242 and are silent until then; empty the list once it is in
local IN_242 = {
	ZoomiesPlay = true,
	RocketNoodlesPlay = true,
	SpamClickerPlay = true,
	BananaDropPlay = true,
	BubbleWrapArmorPlay = true,
	ButterFingersPlay = true,
	SauceTrailPlay = true,
	FastHandsPlay = true,
	MewingStreakPlay = true,
}

local function starts(name: string, part: number): number
	return SoundManifest.parts(CardHitSounds[name])[part].delay or 0
end

-- A piece of a card's look on your own gun, `t` seconds after it lands
local function piece(cardId: string, name: string, t: number): any
	local s: any = { t = t, did = 99, run = 0, clock = 10, own = true, calm = false, phone = false }
	for _, p in CardWearLook.pieces(cardId, s) do
		if p.name == name then
			return p
		end
	end
	return nil
end

describe("CardHitSounds", function()
	it("gives every card a sound of its own when it is played", function()
		local silent: { string }, seen: { [string]: boolean } = {}, {}
		for _, card in Cards.all() do
			local name = CardFxModel.SOUNDS.play[card.id]
			if name == nil or seen[name] or not (SoundManifest.Sounds[name] or IN_242[name]) then
				table.insert(silent, card.id)
			else
				seen[name] = true
			end
		end
		expect(silent).toEqual({})
	end)

	it("is in the manifest, name by name", function()
		for name, sound in CardHitSounds do
			expect(SoundManifest.Sounds[name]).toBe(sound)
		end
		for _, name in { "CardSlam", "CardSlap", "BubblePop" } do
			expect(CardHitSounds[name]).toBeDefined()
		end
	end)

	it("loads no clip the game would not load without it", function()
		local loaded: { [string]: boolean } = {}
		for name, sound in SoundManifest.Sounds do
			if CardHitSounds[name] == nil then
				for _, part in SoundManifest.parts(sound) do
					for _, id in part.ids do
						loaded[id] = true
					end
				end
			end
		end
		local new: { string } = {}
		for name, sound in CardHitSounds do
			for _, part in SoundManifest.parts(sound) do
				for _, id in part.ids do
					if not loaded[id] then
						table.insert(new, `{name} {id}`)
					end
				end
			end
		end
		expect(new).toEqual({})
	end)

	-- A play sound starts as the card's look first shows: REVEAL on the gun, `grows` on your body
	it("falls on the look's own beats", function()
		expect(starts("BiggerMagPlay", 2)).toBeCloseTo(CardGunLook.LOCK - CardGunLook.REVEAL, 3) -- the magazine locks
		expect(starts("ExtraCrispyPlay", 2)).toBeCloseTo(CardGunLook.CONTACT + 0.1 - CardGunLook.REVEAL, 3) -- crumbs fly
		local snap, flap = starts("VampireFangsPlay", 2), starts("TripleJumpPlay", 2)
		expect(piece("VampireFangs", "FangTop", snap).pitch).toBeCloseTo(0, 1) -- the jaws are shut
		expect(piece("VampireFangs", "FangTop", snap - 0.03).pitch).toBeGreaterThan(5) -- and were not before
		expect(piece("TripleJump", "WingR", flap).roll).toBeGreaterThan(50) -- the wings still stand up
		expect(piece("TripleJump", "WingR", flap + 0.05).roll).toBeLessThan(-20) -- and beat down on it
	end)

	it("is over before the next card can land", function()
		local long: { string } = {}
		for name, sound in CardHitSounds do
			for _, part in SoundManifest.parts(sound) do
				local pitch = part.pitch or { 1, 1 }
				-- The next card starts TIMES.done after this one, and both land at the same point of their play
				if (part.delay or 0) + (part.maxLength or math.huge) / pitch[1] >= ViewmodelCard.TIMES.done then
					table.insert(long, name)
				end
			end
		end
		expect(long).toEqual({})
	end)
end)
