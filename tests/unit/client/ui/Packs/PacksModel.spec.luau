--!strict
-- The pack screen's rules (#111): the odds rows, what the server's pack messages may hold, the reveal order, the
-- rarity hint and the sticker on each card.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Cards = require(ReplicatedStorage.Shared.Cards)
local Config = require(ReplicatedStorage.Shared.Config)
local PackOdds = require(ReplicatedStorage.Shared.Cards.PackOdds)
local PacksModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.Packs.PacksModel)
local PacksTiming = require(StarterPlayer.StarterPlayerScripts.Client.ui.Packs.PacksTiming)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local TIERS: { PackOdds.Tier } = {
	{ rarity = "Mid", chance = 0.625, cards = {} },
	{ rarity = "Based", chance = 0.26, cards = {} },
	{ rarity = "Goated", chance = 0.115, cards = {} },
}

-- A real card of each rarity, so the specs follow the catalogue instead of naming cards.
local function cardOf(rarity: string): string
	for _, card in Cards.all() do
		if card.rarity == rarity then
			return card.id
		end
	end
	error(`no {rarity} card in the catalogue`)
end

describe("PacksModel.percent", function()
	it("shows one decimal", function()
		expect(PacksModel.percent(0.625)).toBe("62.5%")
		expect(PacksModel.percent(0.26)).toBe("26.0%")
		expect(PacksModel.percent(0.005)).toBe("0.5%")
		expect(PacksModel.percent(1)).toBe("100.0%")
	end)

	it("never shows a chance that exists as 0%", function()
		expect(PacksModel.percent(0.0004)).toBe("<0.1%")
		expect(PacksModel.percent(0)).toBe("0.0%")
	end)
end)

describe("PacksModel.oddsRows", function()
	it("gives each tier its style, name, pips and percent, in rarity order", function()
		local rows = PacksModel.oddsRows(TIERS)
		expect(#rows).toBe(3)
		expect(rows[1].tier).toBe("Common")
		expect(rows[1].name).toBe("Mid")
		expect(rows[1].pips).toBe(1)
		expect(rows[1].percent).toBe("62.5%")
		expect(rows[3].tier).toBe("Epic")
		expect(rows[3].name).toBe("Goated")
		expect(rows[3].pips).toBe(3)
		expect(rows[3].percent).toBe("11.5%")
	end)

	it("shows the same odds the server rolls with", function()
		local tiers = PackOdds.tiers(Cards.all())
		local rows = PacksModel.oddsRows(tiers)
		expect(#rows).toBe(#tiers)
		local total = 0
		for i, row in rows do
			expect(row.percent).toBe(PacksModel.percent(tiers[i].chance))
			total += tiers[i].chance
		end
		expect(math.abs(total - 1) < 1e-9).toBe(true)
	end)
end)

describe("PacksModel.pity", function()
	it("comes from Config, so the screen can't promise what the server doesn't give", function()
		local pity = PacksModel.pity()
		expect(pity.every).toBe(Config.Packs.PityEvery)
		expect(pity.tier).toBe(PacksModel.reveal({
			cardId = cardOf(Config.Packs.PityMinRarity),
			level = 1,
			new = true,
			brainCells = 0,
		}).tier)
	end)

	it(
		"says or better, and promises a new card only while one is missing (PackRoller gives a duplicate after)",
		function()
			local line = PacksModel.pityLine("Goated")
			for _, part in { tostring(Config.Packs.PityEvery), "Goated", "or better", "if you're missing one" } do
				expect((string.find(line, part, 1, true))).never.toBeNil()
			end
		end
	)
end)

describe("PacksModel.packs", function()
	it("reads a PackState count", function()
		expect(PacksModel.packs({ packs = 3 })).toBe(3)
		expect(PacksModel.packs({ packs = 0 })).toBe(0)
	end)

	it("drops anything that isn't a whole count of 0 or more", function()
		expect(PacksModel.packs(nil)).toBeNil()
		expect(PacksModel.packs({ packs = -1 })).toBeNil()
		expect(PacksModel.packs({ packs = 1.5 })).toBeNil()
		expect(PacksModel.packs({ packs = 0 / 0 })).toBeNil()
		expect(PacksModel.packs({ packs = "3" })).toBeNil()
	end)
end)

describe("PacksModel.result", function()
	it("reads an opened pack", function()
		local id = cardOf("Mid")
		local result = PacksModel.result({
			ok = true,
			cards = { { cardId = id, level = 2, new = false, brainCells = 0 } },
			packs = 1,
		})
		expect(result).never.toBeNil()
		local r = assert(result, "result")
		expect(r.ok).toBe(true)
		expect(#r.cards).toBe(1)
		expect(r.cards[1].cardId).toBe(id)
		expect(r.packs).toBe(1)
	end)

	it("reads a refusal", function()
		local r = assert(PacksModel.result({ ok = false, reason = "NoPacks", packs = 0 }), "refusal")
		expect(r.ok).toBe(false)
		expect(r.reason).toBe("NoPacks")
		expect(#r.cards).toBe(0)
	end)

	it("drops a message that isn't a pack result", function()
		expect(PacksModel.result(nil)).toBeNil()
		expect(PacksModel.result({ ok = "yes" })).toBeNil()
		expect(PacksModel.result({ ok = true, cards = "Zoomies" })).toBeNil()
		expect(PacksModel.result({ ok = true, cards = { { cardId = 5, level = 1, new = true, brainCells = 0 } } })).toBeNil()
		expect(PacksModel.result({
			ok = true,
			cards = { { cardId = "Zoomies", level = 0 / 0, new = true, brainCells = 0 } },
		})).toBeNil()
	end)
end)

describe("PacksModel.revealOrder", function()
	it("saves the best card for last and keeps the server's order inside a rarity", function()
		local mid, based, goated = cardOf("Mid"), cardOf("Based"), cardOf("Goated")
		local order = PacksModel.revealOrder({
			{ cardId = goated, level = 1, new = true, brainCells = 0 },
			{ cardId = mid, level = 1, new = true, brainCells = 0 },
			{ cardId = based, level = 1, new = true, brainCells = 0 },
		})
		expect(order).toEqual({ 2, 3, 1 })
		local same = PacksModel.revealOrder({
			{ cardId = mid, level = 1, new = true, brainCells = 0 },
			{ cardId = mid, level = 2, new = false, brainCells = 0 },
		})
		expect(same).toEqual({ 1, 2 })
	end)
end)

describe("PacksModel.reveal", function()
	it("marks a new card", function()
		local shown = PacksModel.reveal({ cardId = cardOf("Mid"), level = 1, new = true, brainCells = 0 })
		expect(shown.sticker).toBe("New")
		expect(shown.tier).toBe("Common")
		expect(shown.name).toBe((assert(Cards.get(cardOf("Mid")), "card")).name)
	end)

	it("shows a duplicate's level going up by one", function()
		local shown = PacksModel.reveal({ cardId = cardOf("Based"), level = 3, new = false, brainCells = 0 })
		expect(shown.sticker).toBe("LevelUp")
		expect(shown.fromLevel).toBe(2)
		expect(shown.level).toBe(3)
		expect(shown.tier).toBe("Rare")
	end)

	it("shows a duplicate past the top level as Brain Cells", function()
		local shown = PacksModel.reveal({
			cardId = cardOf("Mid"),
			level = Config.Packs.MaxCardLevel,
			new = false,
			brainCells = Config.Packs.MaxLevelDupeBrainCells,
		})
		expect(shown.sticker).toBe("Max")
		expect(shown.fromLevel).toBe(Config.Packs.MaxCardLevel)
		expect(shown.brainCells).toBe(Config.Packs.MaxLevelDupeBrainCells)
	end)

	it("shows a card the catalogue doesn't know by its id at the lowest tier", function()
		local shown = PacksModel.reveal({ cardId = "NotACard", level = 1, new = true, brainCells = 0 })
		expect(shown.name).toBe("NotACard")
		expect(shown.tier).toBe("Common")
	end)
end)

describe("PacksModel.stickerText", function()
	it("says NEW, the new level, or the Brain Cells a maxed copy gave", function()
		local mid = cardOf("Mid")
		expect(PacksModel.stickerText(PacksModel.reveal({ cardId = mid, level = 1, new = true, brainCells = 0 }))).toBe(
			"NEW!"
		)
		expect(PacksModel.stickerText(PacksModel.reveal({ cardId = mid, level = 3, new = false, brainCells = 0 }))).toBe(
			"LEVEL 3!"
		)
		expect(PacksModel.stickerText(PacksModel.reveal({ cardId = mid, level = 5, new = false, brainCells = 25 }))).toBe(
			"+25 CELLS"
		)
	end)
end)

describe("PacksModel.timingKey", function()
	it("plays Mid and Based their own way and every higher tier the Goated way", function()
		expect(PacksModel.timingKey("Common")).toBe("Mid")
		expect(PacksModel.timingKey("Rare")).toBe("Based")
		expect(PacksModel.timingKey("Epic")).toBe("Goated")
		expect(PacksModel.timingKey("Mythic")).toBe("Goated")
	end)
end)

describe("PacksModel.clock", function()
	local function near(a: number, b: number): boolean
		return math.abs(a - b) < 1e-6
	end
	local function clockOf(...: string)
		local cards = {}
		for _, rarity in { ... } do
			table.insert(cards, { cardId = cardOf(rarity), level = 1, new = true, brainCells = 0 })
		end
		return PacksModel.clock(cards)
	end

	it("matches the motion spec's pack clocks", function()
		local mid = clockOf("Mid", "Mid", "Mid")
		expect(mid.vend).toBe("Mid")
		expect(near(mid.flips[1], 2.96) and near(mid.flips[2], 3.83) and near(mid.flips[3], 4.7)).toBe(true)
		expect(near(mid.summary, 5.57)).toBe(true)
		local goated = clockOf("Goated", "Goated", "Goated")
		expect(goated.vend).toBe("Goated")
		expect(near(goated.flips[1], 4.41) and near(goated.flips[2], 5.86) and near(goated.flips[3], 7.31)).toBe(true)
		expect(near(goated.summary, 10.11)).toBe(true)
		expect(goated.keys).toEqual({ "GoatedQuick", "GoatedQuick", "Goated" }) -- only the last one gets the long build
	end)

	it("vends at the best card's pace and flips each card at its own", function()
		local mixed = clockOf("Mid", "Mid", "Goated")
		expect(mixed.vend).toBe("Goated")
		expect(near(mixed.flips[1], 4.41) and near(mixed.flips[2], 5.28) and near(mixed.flips[3], 6.15)).toBe(true)
		expect(near(mixed.summary, 8.95)).toBe(true)
		expect(mixed.keys).toEqual({ "Mid", "Mid", "Goated" })
	end)

	it("keeps a three-card open between 4 and 11 seconds (taps shorten it)", function()
		expect(clockOf("Mid", "Mid", "Mid").summary + 0.8 >= 4).toBe(true)
		expect(clockOf("Goated", "Goated", "Goated").summary + 0.8 <= 11).toBe(true)
	end)

	it("lists the show's beats: the pack tears, each card comes and turns, the summary", function()
		local beats = clockOf("Mid", "Mid", "Goated").beats
		local expected = { 3.13, 4.41, 4.57, 5.28, 5.44, 6.15, 7.35, 8.95 }
		expect(#beats).toBe(#expected)
		for i, beat in expected do
			expect(`{i}: {near(beats[i], beat)}`).toBe(`{i}: true`)
		end
		expect(near(clockOf("Mid", "Mid", "Mid").beats[1], 1.88)).toBe(true)
		expect(near(clockOf("Mid", "Mid", "Based").beats[1], 2.43)).toBe(true)
	end)

	it("lets a pack be opened between matches only while the longest one still ends before the fight", function()
		local longest = clockOf("Goated", "Goated", "Goated").summary
		expect(PacksModel.fits(longest + 2.01)).toBe(true) -- 2 s for the server's answer and a look at the cards
		expect(PacksModel.fits(longest + 1.99)).toBe(false)
		expect(PacksModel.fits(math.huge)).toBe(true)
	end)
end)

describe("PacksModel.untilFight", function()
	local LOBBY = Config.Round.IntermissionSeconds

	it("counts the match end's rest and the lobby after it", function()
		expect(PacksModel.untilFight("MatchEnd", 116, 100)).toBe(16 + LOBBY)
		expect(PacksModel.untilFight("MatchEnd", 116, 116)).toBe(LOBBY)
	end)

	it("counts the lobby down, and all of it while it waits for a player who may join any moment", function()
		expect(PacksModel.untilFight("Intermission", 110, 104)).toBe(6)
		expect(PacksModel.untilFight("Intermission", 0, 104)).toBe(LOBBY)
	end)

	it("is over in a round, in a draft and before the server has said anything", function()
		expect(PacksModel.untilFight("Round", 160, 100)).toBe(0)
		expect(PacksModel.untilFight("Draft", 110, 100)).toBe(0)
		expect(PacksModel.untilFight(nil, nil, 100)).toBe(0)
	end)
end)

describe("PacksModel.tint", function()
	it("shows the best card's colour only where the timeline has climbed to it", function()
		local best = Color3.new(1, 0.5, 0)
		expect(PacksModel.tint("#9AA3AD", best)).toEqual(Color3.fromHex("#9AA3AD"))
		expect(PacksModel.tint("#3B8CFF", best)).toEqual(Color3.fromHex("#3B8CFF"))
		expect(PacksModel.tint("#A24CFF", best)).toEqual(best)
		expect(PacksModel.tint("rarity", best)).toEqual(best)
		expect(PacksModel.tint(nil, best)).toEqual(Color3.new(1, 1, 1))
	end)
end)

describe("PacksModel.answer", function()
	it("shows every opened pack, even one that answers late", function()
		expect(PacksModel.answer(true, true, false)).toBe("Reveal") -- the press is waiting
		expect(PacksModel.answer(true, false, true)).toBe("Reveal") -- gave up waiting, still at the machine
		expect(PacksModel.answer(true, false, false)).toBe("Later") -- another pack is playing, or the screen is closed
	end)

	it("refuses only a press that still waits", function()
		expect(PacksModel.answer(false, true, false)).toBe("Refuse")
		expect(PacksModel.answer(false, false, true)).toBe("Ignore")
	end)
end)

describe("PacksModel.slab", function()
	it("shows the card's thickness edge-on", function()
		expect(PacksModel.slab(90)).toBe(1)
	end)

	it("doesn't stick out as a pale sheet while half of the face still shows", function()
		for _, yaw in { 60, 70, 110, 120 } do
			expect(PacksModel.slab(yaw)).toBe(0)
		end
	end)

	it("is gone whenever the face holds still, so no straight edge shows behind a shaped card", function()
		local held = 0
		for _, name in { "FlipMid", "FlipBased", "FlipGoated", "FlipGoatedQuick" } do
			for _, step in (PacksTiming :: any)[name] do
				if step.layer == "Turn" and step.r0 == step.r1 and step.r1 > 90 then
					held += 1
					expect(PacksModel.slab(step.r1)).toBe(0)
				end
			end
		end
		expect(held > 0).toBe(true)
		expect(PacksModel.slab(194)).toBe(0) -- the same tilt the other way
	end)
end)

describe("PacksModel.shine", function()
	it("never leaves the card, wherever its picture is", function()
		for step = -10, 10 do
			local left, right = PacksModel.shine(step / 10, 1.6)
			expect(left > 0 and right < 1 and left <= right).toBe(true)
		end
	end)

	it("shows the part of the picture that lies on the card, unstretched", function()
		local left, right, from, to = PacksModel.shine(0.4, 1.6)
		expect(from).toBeCloseTo((left - (0.5 + 0.4 - 0.8)) / 1.6)
		expect((to - from) * 1.6).toBeCloseTo(right - left)
	end)

	it("is gone once its picture has passed the card", function()
		local left, right = PacksModel.shine(1.5, 1.6)
		expect(left).toBe(right)
	end)
end)

describe("PacksModel.refusal", function()
	it("has words for every refusal", function()
		for _, reason in { "NoPacks", "BadPayload", "NotLoaded" } do
			expect(#PacksModel.refusal(reason :: any) > 0).toBe(true)
		end
	end)
end)
