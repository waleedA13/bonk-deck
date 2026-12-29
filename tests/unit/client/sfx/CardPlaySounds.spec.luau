--!strict
-- The nine card play sounds (#181): shakoifish-dotcom's recipes, id by id, at the times the card effects count on (#138).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Client = StarterPlayer.StarterPlayerScripts.Client
local CardPlaySounds = require(Client.sfx.CardPlaySounds)
local CardWearLook = require(Client.vfx.CardWearLook)
local SoundManifest = require(Client.sfx.SoundManifest)
local ViewmodelCard = require(Client.vfx.Viewmodel.ViewmodelCard)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

-- Layers in order: https://github.com/waleedA13/bonk-deck/issues/181#issuecomment-7976620271
local PICKS: { [string]: string } = {
	ZoomiesPlay = "9117183955 9117183955 9125805758 9113863640",
	RocketNoodlesPlay = "9114578351 9117892017 9125805758",
	SpamClickerPlay = "9119713923 9119713923 9119713923 9119713923 9119713923 9113562288 9113863640",
	BananaDropPlay = "9113863640 9113836687 9113663566 9113854234",
	BubbleWrapArmorPlay = "9113263649 9113263649 9113263649 9113263649 9113263649 9117410302 9113263649 9113863640",
	ButterFingersPlay = "9113663566 9113537810 9125805758 9113863640",
	SauceTrailPlay = "9113863640 9113663566 9113663566 9113663566 9113663566",
	FastHandsPlay = "9125805758 9125805758 9125805758 9125805758 9114348888 9113562288 9113863640",
	MewingStreakPlay = "9125805758 9125514525 9116546067 9117042092 9117042092 9117042092 9119713923",
}

-- s after the play call, one per layer. Spam Clicker and Bubble Wrap Armor were retimed to their new looks:
-- https://github.com/waleedA13/bonk-deck/pull/242#issuecomment-8141537257
local DELAYS: { [string]: { number } } = {
	ZoomiesPlay = { 0, 0.1, 0.17, 0.17 },
	RocketNoodlesPlay = { 0, 0.015, 0.04 },
	SpamClickerPlay = { 0, 0.08, 0.14, 0.18, 0.2, 0.2, 0.2 },
	BananaDropPlay = { 0, 0.21, 0.5, 0.5 },
	BubbleWrapArmorPlay = { 0, 0.04, 0.08, 0.12, 0.16, 0.1, 0.24, 0.24 },
	ButterFingersPlay = { 0, 0.19, 0.2, 0.19 },
	SauceTrailPlay = { 0, 0.16, 0.37, 0.46, 0.55 },
	FastHandsPlay = { 0, 0.15, 0.26, 0.34, 0.44, 0.44, 0.44 },
	MewingStreakPlay = { 0, 0.09, 0.09, 0.14, 0.14, 0.14, 0.33 },
}

-- Per sound, over all its layers: volume, start, both speeds, length and delay, each added up from the comment.
local TOTALS: { [string]: { number } } = {
	ZoomiesPlay = { 1.417, 1.462, 10, 0.622, 0.44 },
	RocketNoodlesPlay = { 1.104, 1.56, 4.9, 0.757, 0.055 },
	SpamClickerPlay = { 2.039, 0.02, 11.46, 0.386, 1 },
	BananaDropPlay = { 2.58, 0.113, 9, 0.577, 1.21 },
	BubbleWrapArmorPlay = { 2.442, 0.593, 28, 1.24, 0.98 },
	ButterFingersPlay = { 2.151, 1.629, 11.4, 0.558, 0.58 },
	SauceTrailPlay = { 1.66, 0.38, 10.9, 0.522, 1.54 },
	FastHandsPlay = { 3.103, 5.601, 17.3, 0.982, 2.07 },
	MewingStreakPlay = { 1.037, 1.979, 15.9, 2.208, 0.93 },
}

local function totals(sound: SoundManifest.Sound): { number }
	local sum = { 0, 0, 0, 0, 0 }
	for _, part in SoundManifest.parts(sound) do
		for take in part.ids do
			local _, volume = SoundManifest.playback(part, take)
			sum[1] += volume
			sum[2] += if part.starts then part.starts[take] else 0
		end
		sum[3] += if part.pitch then part.pitch[1] + part.pitch[2] else 2
		sum[4] += part.maxLength or 0
		sum[5] += part.delay or 0
	end
	for i, value in sum do
		sum[i] = math.round(value * 1000) / 1000
	end
	return sum
end

describe("CardPlaySounds", function()
	it("keeps every number of the recipes", function()
		local sums = {}
		for name, sound in CardPlaySounds do
			sums[name] = totals(sound)
		end
		expect(sums).toEqual(TOTALS)
	end)

	it("is shakoifish-dotcom's recipes, layer by layer, at their times, and nothing else (#181)", function()
		local ids, delays = {}, {}
		for name, sound in CardPlaySounds do
			expect(SoundManifest.Sounds[name]).toBe(sound)
			local layers: { string }, times: { number } = {}, {}
			for i, part in SoundManifest.parts(sound) do
				layers[i] = string.gsub(table.concat(part.ids, "/"), "rbxassetid://", "")
				times[i] = part.delay or 0
				expect(string.find(part.source, "by shakoifish-dotcom 2026-12-23", 1, true) ~= nil).toBe(true)
				local pitch = part.pitch or { 1, 1 }
				expect(pitch[1]).toBe(pitch[2]) -- tuned: no jitter
			end
			ids[name], delays[name] = table.concat(layers, " "), times
		end
		expect(ids).toEqual(PICKS)
		expect(delays).toEqual(DELAYS)
	end)

	-- A play sound starts as the card's look first shows (CardFx)
	it("ends on the look's own beat (#138)", function()
		local function finger(t: number): number -- how far Spam Clicker's finger is down, `t` seconds in
			local s: any = { t = t, did = 99, run = 0, clock = 10, own = true, calm = false, phone = false }
			for _, piece in CardWearLook.pieces("SpamClicker", s) do
				if piece.name == "ClickArm" then
					return piece.roll
				end
			end
			return 0
		end
		local clicks = SoundManifest.parts(CardPlaySounds.SpamClickerPlay)
		local pops = SoundManifest.parts(CardPlaySounds.BubbleWrapArmorPlay)
		expect(finger(clicks[#clicks].delay or 0)).toBeGreaterThan(30) -- the last click is the press
		expect(finger(clicks[2].delay or 0)).toBeLessThan(5) -- which had not begun
		-- the wrap is tight while the arm is still up
		expect(pops[#pops].delay or 0).toBeLessThan(ViewmodelCard.ONTO.leaves - ViewmodelCard.ONTO.grows)
	end)

	it("is over within a second", function()
		for _, sound in CardPlaySounds do
			for _, part in SoundManifest.parts(sound) do
				local speed = if part.pitch then part.pitch[1] else 1
				expect((part.delay or 0) + (part.maxLength or math.huge) / speed).toBeLessThan(1)
			end
		end
	end)
end)
