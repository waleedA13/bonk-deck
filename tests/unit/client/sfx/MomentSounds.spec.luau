--!strict
-- The sounds for moments that were silent: shakoifish-dotcom's picks of 2026-12-28 (#181), and of 2026-12-30 (#28) for
-- the banana peel, the storm's damage, your own knockout and the round's start and end, and of 2026-12-31 (#451) for the
-- shop, id by id.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Client = StarterPlayer.StarterPlayerScripts.Client
local Config = require(ReplicatedStorage.Shared.Config)
local KnockoutRules = require(Client.ui.Knockouts.KnockoutRules)
local KnockoutToast = require(Client.ui.Knockouts.KnockoutToast)
local MomentSounds = require(Client.sfx.MomentSounds)
local SoundManifest = require(Client.sfx.SoundManifest)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

-- Layers in order, a layer's takes joined by "/".
local PICKS: { [string]: string } = {
	Dodge = "9120972321/9120972444/9120972323 9113819689/9113820125/9113818802 9120728815/9120729007/9120728883",
	CardPick = "9114035590/9114035348/9114035710 9120972321/9120972323 9113562288 9117183955/9117183621",
	ChickenReloadGrab = "9113248780/9113250227",
	ChickenReloadSqueak = "9125994313",
	ChickenReloadSeat = "9117531572 9113562288",
	ChickenReloadReady = "9119713923",
	NoodleReloadGrab = "9113248780/9113250227",
	NoodleReloadPop = "9119669532",
	NoodleReloadSeat = "9114578351 9113562288",
	NoodleReloadReady = "9119713923",
	BonkedYou = "9117969687/9117969717/9117969878 9120880314/9120880067/9120880810 9113535217",
	StormStart = "9125805758 9116329927",
	BananaPlop = "9113663566 9113537810",
	BananaSlip = "9113836375 9120972321 9113863640",
	StormHurt = "9117892017/9117892017/9117892017 9120880314/9120880067/9120880810",
	KnockedOut = "9113535217 9113854234 9116546067 9116546067 9116546067",
	RoundStart = "9125514525 9125514525 9125514525 9114578351 9113535217 9116546067",
	RoundEnd = "9125514525 9125514525 9125514525 9114024181",
	ShopBell = "9114058992 9114058992",
	BigCheese = "9116546067 9114447920 9118058012",
	Toasted = "9119580104 9117841863 9114058992 9113660777",
	ShopBought = "9117841863 9125482360 9114058992 9114058992 9114058992",
}
local ISSUE_28 = {
	BananaPlop = true,
	BananaSlip = true,
	StormHurt = true,
	KnockedOut = true,
	RoundStart = true,
	RoundEnd = true,
}
local ISSUE_451 = { ShopBell = true, BigCheese = true, ShopBought = true, Toasted = true }

-- When a sound is over at the latest, in s from its start.
local function seconds(name: string): number
	local last = 0
	for _, part in SoundManifest.parts(MomentSounds[name]) do
		local slowest = if part.pitch then part.pitch[1] else 1
		last = math.max(last, (part.delay or 0) + assert(part.maxLength, "every part of these has a length") / slowest)
	end
	return last
end

describe("MomentSounds", function()
	it("is shakoifish-dotcom's picks, layer by layer, with the pick on each source line, and nothing else", function()
		local ids = {}
		for name, sound in MomentSounds do
			expect(SoundManifest.Sounds[name]).toBe(sound)
			local layers: { string } = {}
			local day = if ISSUE_451[name]
				then "2026-12-31 (#451)"
				elseif ISSUE_28[name] then "2026-12-30 (#28)"
				else "2026-12-28 (#181)"
			for i, part in SoundManifest.parts(sound) do
				layers[i] = string.gsub(table.concat(part.ids, "/"), "rbxassetid://", "")
				expect(string.find(part.source, `by shakoifish-dotcom {day}`, 1, true) ~= nil).toBe(true)
			end
			ids[name] = table.concat(layers, " ")
		end
		expect(ids).toEqual(PICKS)
	end)

	it("lets a picked card land in the hand 0.3 s after the press, as the draft screen's card does", function()
		local parts = SoundManifest.parts(MomentSounds.CardPick)
		expect(parts[3].delay).toBeCloseTo(0.29)
		expect(parts[4].delay).toBeCloseTo(0.29)
	end)

	it("is done hurting before the storm hurts again (#28)", function()
		expect(seconds("StormHurt")).toBeLessThan(Config.Storm.TickSeconds / 2)
	end)

	it("lets the tray fall as the card slams in, and is over when the round's end may sound (#28)", function()
		local first = SoundManifest.parts(MomentSounds.KnockedOut)[3]
		expect(first.delay).toBeCloseTo(0.09)
		expect(seconds("KnockedOut")).toBeLessThanOrEqual(KnockoutRules.CARD_SOUND_SECONDS)
	end)

	it("rings the shop's bell twice, the second ding higher (#451)", function()
		local parts = SoundManifest.parts(MomentSounds.ShopBell)
		expect(parts[2].delay).toBeCloseTo(0.15)
		expect(parts[1].maxLength or math.huge).toBeLessThan(0.15) -- stopped before the second one, not under it
		expect((parts[2].pitch or { 0 })[1]).toBeGreaterThan((parts[1].pitch or { 1 })[1])
	end)

	it("lands the cheese crown first, then its mouse squeaks (#451)", function()
		local parts = SoundManifest.parts(MomentSounds.BigCheese)
		expect(parts[2].delay).toBeCloseTo(0.01)
		expect(parts[3].delay).toBeCloseTo(0.08)
	end)

	it("pops the toast up, dings, and only then takes the bite (#451)", function()
		local parts = SoundManifest.parts(MomentSounds.Toasted)
		expect(parts[2].delay).toBeCloseTo(0.01)
		expect(parts[3].delay).toBeCloseTo(0.04)
		expect(parts[4].delay).toBeCloseTo(0.22)
		expect(KnockoutToast.POP + seconds("Toasted")).toBeLessThanOrEqual(KnockoutRules.TOAST_SOUND_SECONDS)
	end)

	it("pops the bought item up, hits as YOURS! lands, and the counter bell climbs after it (#451)", function()
		local parts = SoundManifest.parts(MomentSounds.ShopBought)
		expect(parts[2].delay).toBeCloseTo(0.41)
		for i = 3, 5 do
			expect(parts[i].delay or 0).toBeGreaterThan(parts[i - 1].delay or math.huge)
		end
		for i = 4, 5 do
			expect((parts[i].pitch or { 0 })[1]).toBeGreaterThan((parts[i - 1].pitch or { math.huge })[1])
		end
		local last = parts[5]
		expect((last.delay or 0) + (last.maxLength or math.huge) / (last.pitch or { 1 })[1]).toBeLessThan(1.2)
	end)

	-- WeaponSounds times a reload's parts by the real reload, so none of them may bring its own fixed time.
	it("gives no part of a reload a delay of its own", function()
		for name, sound in MomentSounds do
			if string.find(name, "Reload") then
				for _, part in SoundManifest.parts(sound) do
					expect(part.delay).toBeNil()
				end
			end
		end
	end)
end)
