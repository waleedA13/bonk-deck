--!strict
-- BotDraft (#22): how a bot picks from its offers. Each bot has one theme for the match and prefers cards of that
-- theme, so its build is readable (Vee); rarity breaks the rest; Curses only when it trails the Leader.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Cards = require(ReplicatedStorage.Shared.Cards)
local BotDraft = require(ServerScriptService.Server.Bots.BotDraft)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local function card(id: string): Cards.Card
	return Cards.get(id) :: Cards.Card
end

describe("BotDraft.themeOf", function()
	it("sorts every Upgrade on launch into one of the four themes, by what it changes", function()
		expect(BotDraft.themeOf(card("SpamClicker"))).toBe("Spray")
		expect(BotDraft.themeOf(card("BiggerMag"))).toBe("Spray")
		expect(BotDraft.themeOf(card("FastHands"))).toBe("Spray")
		expect(BotDraft.themeOf(card("ExtraCrispy"))).toBe("Hitter")
		expect(BotDraft.themeOf(card("RocketNoodles"))).toBe("Hitter")
		expect(BotDraft.themeOf(card("VampireFangs"))).toBe("Hitter")
		expect(BotDraft.themeOf(card("ThiccSkin"))).toBe("Tank")
		expect(BotDraft.themeOf(card("Zoomies"))).toBe("Mover")
		expect(BotDraft.themeOf(card("MoonShoes"))).toBe("Mover")
		expect(BotDraft.themeOf(card("TripleJump"))).toBe("Mover")
		expect(BotDraft.themeOf(card("BananaDrop"))).toBe("Mover")
		-- #177: the weapon cards go to the theme their weapon suits
		expect(BotDraft.themeOf(card("ChickenBlaster"))).toBe("Spray")
		expect(BotDraft.themeOf(card("NoodleSniper"))).toBe("Hitter")
		for _, c in Cards.all() do
			if c.type == "Upgrade" then
				expect(BotDraft.themeOf(c) ~= nil).toBe(true)
			end
		end
	end)

	it("counts a healing card as a Tank card (#105)", function()
		expect(BotDraft.themeOf(card("HotSpring"))).toBe("Tank")
	end)

	it("counts the pack cards (#205) as Tank, Hitter and Mover cards", function()
		expect(BotDraft.themeOf(card("SnackBreak"))).toBe("Tank")
		expect(BotDraft.themeOf(card("MainCharacterEnergy"))).toBe("Hitter")
		expect(BotDraft.themeOf(card("UnderdogArc"))).toBe("Hitter")
		expect(BotDraft.themeOf(card("GravityIsOptional"))).toBe("Mover")
	end)

	it("counts a bounce card (#206) as a Hitter card", function()
		expect(BotDraft.themeOf(card("BouncyBullets"))).toBe("Hitter")
	end)

	it("gives a Curse no theme", function()
		expect(BotDraft.themeOf(card("ButterFingers"))).toBeNil()
	end)
end)

describe("BotDraft.choose", function()
	it("takes the card of its theme over a rarer one", function()
		local offers = { card("FastHands"), card("ThiccSkin"), card("ExtraCrispy") } -- Based Spray, Mid Tank, Mid Hitter
		expect(BotDraft.choose(offers, 1, { theme = "Tank", leaderGap = 0 })).toEqual({ "ThiccSkin" })
	end)

	it("takes the rarer card when none matches its theme", function()
		local offers = { card("ExtraCrispy"), card("FastHands"), card("Zoomies") }
		expect(BotDraft.choose(offers, 1, { theme = "Tank", leaderGap = 0 })).toEqual({ "FastHands" })
	end)

	it("keeps the offer order on a tie, so the choice is the same every time for the same offers", function()
		local offers = { card("ExtraCrispy"), card("Zoomies") } -- both Mid, neither Tank
		expect(BotDraft.choose(offers, 1, { theme = "Tank", leaderGap = 0 })).toEqual({ "ExtraCrispy" })
		expect(BotDraft.choose({ offers[2], offers[1] }, 1, { theme = "Tank", leaderGap = 0 })).toEqual({ "Zoomies" })
	end)

	it("takes a Curse when it trails the Leader, and skips it when it doesn't", function()
		local offers = { card("ExtraCrispy"), card("ButterFingers") }
		expect(BotDraft.choose(offers, 1, { theme = "Tank", leaderGap = 2 })).toEqual({ "ButterFingers" })
		expect(BotDraft.choose(offers, 1, { theme = "Tank", leaderGap = 0 })).toEqual({ "ExtraCrispy" })
	end)

	it("still prefers its own theme over a Curse", function()
		local offers = { card("ThiccSkin"), card("SauceTrail") }
		expect(BotDraft.choose(offers, 1, { theme = "Tank", leaderGap = 3 })).toEqual({ "ThiccSkin" })
	end)

	it("takes its best cards in order when it has 2 picks, never more than it was offered", function()
		local offers = { card("Zoomies"), card("ThiccSkin"), card("FastHands"), card("ExtraCrispy") }
		expect(BotDraft.choose(offers, 2, { theme = "Mover", leaderGap = 0 })).toEqual({ "Zoomies", "FastHands" })
		expect(BotDraft.choose({ card("Zoomies") }, 2, { theme = "Mover", leaderGap = 0 })).toEqual({ "Zoomies" })
		expect(BotDraft.choose({}, 1, { theme = "Mover", leaderGap = 0 })).toEqual({})
	end)

	it("never takes Bubble Wrap Armor, a Tank bot neither (waleedA13, #430)", function()
		local offers = { card("BubbleWrapArmor"), card("ThiccSkin") } -- both Tank, the first one rarer
		expect(BotDraft.choose(offers, 2, { theme = "Tank", leaderGap = 0 })).toEqual({ "ThiccSkin" })
	end)
end)

describe("BotDraft.pickTheme", function()
	it("gives each of the four themes from a seed, the same one for the same seed", function()
		local seen = {}
		for seed = 1, 200 do
			seen[BotDraft.pickTheme(Random.new(seed))] = true
		end
		expect(seen.Spray and seen.Hitter and seen.Tank and seen.Mover).toBe(true)
		expect(BotDraft.pickTheme(Random.new(7))).toBe(BotDraft.pickTheme(Random.new(7)))
	end)
end)
