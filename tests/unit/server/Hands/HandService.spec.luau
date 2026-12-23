--!strict
-- HandService (#105): who may play which card, with hand-built hands and fakes for everything outside it.
-- What a play does to a real body: tests/integration/PlayCard.spec.luau.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local CardBuild = require(ServerScriptService.Server.Cards.CardBuild)
local Config = require(ReplicatedStorage.Shared.Config)
local HandRules = require(ServerScriptService.Server.Hands.HandRules)
local HandService = require(ServerScriptService.Server.Hands.HandService)
local Types = require(ReplicatedStorage.Shared.Types)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local beforeEach = JestGlobals.beforeEach
local afterEach = JestGlobals.afterEach

local ME, OTHER = 1, 2

local clock = 100
local enabled = true
local inRound: { [number]: boolean } = {}
local alive: { [number]: boolean } = {}
local held: { [number]: string } = {}
local levels: { [number]: { [string]: number } } = {}
local builds: { { id: number, build: CardBuild.Build, atOnce: boolean? } } = {}
local states: { { id: number, payload: Types.HandStatePayload } } = {}
local plays: { Types.CardPlayedPayload } = {}
local order: { string } = {}

local function player(id: number): any
	return { UserId = id }
end

local function hand(cards: { string }, character: string?): HandRules.Hand
	return { deck = table.clone(cards), pile = {}, cards = table.clone(cards), character = character }
end

local function lastState(): Types.HandStatePayload
	return states[#states].payload
end

-- What the client's request does, one second after the last one unless `same` (the same frame).
local function ask(id: number, payload: any, same: boolean?): (boolean, string?)
	if not same then
		clock += 1
	end
	return HandService.playCard(player(id), payload)
end

local function play(id: number, cardId: string, same: boolean?): (boolean, string?)
	return ask(id, { cardId = cardId }, same)
end

beforeEach(function()
	clock += 100
	enabled = true
	inRound, alive = { [ME] = true, [OTHER] = true }, { [ME] = true, [OTHER] = true }
	for _, list in { held, levels, builds, states, plays, order } :: { any } do
		table.clear(list)
	end
	HandService.use({
		enabled = function()
			return enabled
		end,
		clock = function()
			return clock
		end,
		inRound = function(id)
			return inRound[id] == true
		end,
		alive = function(id)
			return alive[id] == true
		end,
		cardWeapon = function(id)
			return held[id]
		end,
		levelsOf = function(id)
			return levels[id]
		end,
		setBuild = function(id, build, _now, atOnce)
			table.insert(order, "build")
			table.insert(builds, { id = id, build = build, atOnce = atOnce })
			held[id] = CardBuild.weapon(build) or held[id]
		end,
		sendHand = function(id, payload)
			table.insert(order, "hand")
			table.insert(states, { id = id, payload = payload })
		end,
		sendPlayed = function(payload)
			table.insert(order, "played")
			table.insert(plays, payload)
		end,
		log = function() end,
	})
end)

afterEach(function()
	HandService.forget(ME)
	HandService.forget(OTHER)
	expect(HandService.trackedCount()).toBe(0)
end)

describe("HandService hands", function()
	it("sends a hand to its owner only: sorted, with the character card apart", function()
		HandService.give(ME, hand({ "Zoomies", "BiggerMag", "Zoomies" }, "HotSpring"))
		expect(#states).toBe(1)
		expect(states[1]).toEqual({
			id = ME,
			payload = { cards = { "BiggerMag", "Zoomies", "Zoomies" }, character = "HotSpring" },
		})
	end)
end)

describe("HandService playing a card", function()
	it("takes one copy out, builds it in at once, tells the owner the hand and everyone the card", function()
		HandService.give(ME, hand({ "Zoomies", "Zoomies", "BiggerMag" }))
		table.clear(states)
		table.clear(order)
		expect((play(ME, "Zoomies"))).toBe(true)
		expect(lastState()).toEqual({ cards = { "BiggerMag", "Zoomies" } })
		expect(plays).toEqual({ { playerId = ME, cardId = "Zoomies" } })
		expect(#builds).toBe(1)
		expect(builds[1].id).toBe(ME)
		expect(builds[1].atOnce).toBe(true)
		expect(CardBuild.stat(builds[1].build, "MoveSpeed", 16)).toBeCloseTo(19.2, 5)
		expect(order).toEqual({ "build", "hand", "played" })
	end)

	it("plays the character card once", function()
		HandService.give(ME, hand({}, "PaperPlateArmor"))
		expect((play(ME, "PaperPlateArmor"))).toBe(true)
		expect(lastState()).toEqual({ cards = {} })
		expect({ play(ME, "PaperPlateArmor") } :: { any }).toEqual({ false, "NotHeld" } :: { any })
	end)

	it("adds every card played this round to the build, copies under the stacking rule", function()
		HandService.give(ME, hand({ "ThiccSkin", "ThiccSkin", "ThiccSkin", "Zoomies" }))
		for _, id in { "ThiccSkin", "Zoomies", "ThiccSkin", "ThiccSkin" } do
			expect((play(ME, id))).toBe(true)
		end
		local build = builds[4].build
		expect(CardBuild.stat(build, "MaxHealth", 100)).toBeCloseTo(100 + 15 + 15 + 7.5, 5)
		expect(CardBuild.stat(build, "MoveSpeed", 16)).toBeCloseTo(19.2, 5)
	end)

	it("counts cards at the player's levels, fixed at their first play of the round", function()
		levels[ME] = { ThiccSkin = 5 }
		HandService.give(ME, hand({ "ThiccSkin", "Zoomies" }))
		play(ME, "ThiccSkin")
		expect(CardBuild.stat(builds[1].build, "MaxHealth", 100)).toBeCloseTo(116.2, 5)
		levels[ME] = { ThiccSkin = 1 }
		play(ME, "Zoomies")
		expect(CardBuild.stat(builds[2].build, "MaxHealth", 100)).toBeCloseTo(116.2, 5)
	end)

	it("keeps players apart: one hand never pays for another", function()
		HandService.give(ME, hand({ "Zoomies" }))
		HandService.give(OTHER, hand({ "BiggerMag" }))
		expect({ play(OTHER, "Zoomies") } :: { any }).toEqual({ false, "NotHeld" } :: { any })
		expect((play(ME, "Zoomies"))).toBe(true)
		expect(#builds).toBe(1)
	end)

	it("empties the round's cards from every build at the round's end and keeps unplayed cards", function()
		HandService.give(ME, hand({ "ThiccSkin", "Zoomies" }))
		play(ME, "ThiccSkin")
		HandService.endRound()
		expect(CardBuild.stat(builds[2].build, "MaxHealth", 100)).toBe(100)
		expect(builds[2].atOnce).toBeNil() -- the body keeps its health until the next one, as in the draft
		play(ME, "Zoomies")
		expect(CardBuild.stat(builds[3].build, "MaxHealth", 100)).toBe(100)
	end)
end)

describe("HandService refusals: the card stays and nothing else happens", function()
	-- Asks, then checks that no build, broadcast or hand change came of it.
	local function refused(payload: any, reason: string)
		HandService.give(ME, hand({ "ButterFingers", "ChickenBlaster", "Zoomies" }, "HotSpring"))
		table.clear(states)
		expect({ ask(ME, payload) } :: { any }).toEqual({ false, reason } :: { any })
		expect(#builds).toBe(0)
		expect(#plays).toBe(0)
		expect(#states).toBe(1) -- the client took the card out of its bar already, so it hears what it holds
		expect(states[1]).toEqual({
			id = ME,
			payload = {
				cards = { "ButterFingers", "ChickenBlaster", "Zoomies" },
				character = "HotSpring",
				refused = reason,
			},
		} :: any)
	end

	it("anything but exactly { cardId = a short string }", function()
		local bad: { any } = {
			false,
			5,
			0 / 0,
			math.huge,
			"Zoomies",
			Vector3.zero,
			{},
			{ "Zoomies" },
			{ cardId = 5 },
			{ cardId = 0 / 0 },
			{ cardId = { "Zoomies" } },
			{ cardId = "Zoomies", target = OTHER },
			{ cardId = "Zoomies", playerId = OTHER },
			{ cardId = string.rep("Z", 65) },
			{ cardId = string.rep("Z", 200000) },
			{ cardId = "\255\254" },
			setmetatable({}, {
				__index = function()
					error("a metamethod ran")
				end,
			}),
		}
		for _, payload in bad do
			refused(payload, "BadPayload")
		end
		clock += 1
		HandService.give(ME, hand({ "Zoomies" }))
		expect({ HandService.playCard(player(ME), nil) } :: { any }).toEqual({ false, "BadPayload" } :: { any })
	end)

	it("a card not in the hand, real or not", function()
		refused({ cardId = "ThiccSkin" }, "NotHeld")
		refused({ cardId = "FingerGuns" }, "NotHeld") -- another character's card
		refused({ cardId = "FreeWin" }, "NotHeld")
		refused({ cardId = "" }, "NotHeld")
	end)

	it("between rounds, and for someone who isn't in this round", function()
		inRound[ME] = nil
		refused({ cardId = "Zoomies" }, "NotInRound")
	end)

	it("a knocked-out player", function()
		alive[ME] = nil
		refused({ cardId = "Zoomies" }, "NotAlive")
	end)

	it("a Curse, until #106 gives it a target", function()
		refused({ cardId = "ButterFingers" }, "NeedsTarget")
	end)

	it("a weapon card for the weapon already held (#177)", function()
		held[ME] = "ChickenBlaster"
		refused({ cardId = "ChickenBlaster" }, "WeaponHeld")
	end)

	it("a player with no hand: no reply either", function()
		expect({ play(ME, "Zoomies") } :: { any }).toEqual({ false, "NotHeld" } :: { any })
		expect(#states).toBe(0)
	end)
end)

describe("HandService weapon cards (#177)", function()
	it("takes the other weapon, then the first one again: only the one in slot 2 is refused", function()
		HandService.give(ME, hand({ "ChickenBlaster", "ChickenBlaster", "NoodleSniper" }))
		expect((play(ME, "ChickenBlaster"))).toBe(true)
		expect({ play(ME, "ChickenBlaster") } :: { any }).toEqual({ false, "WeaponHeld" } :: { any })
		expect((play(ME, "NoodleSniper"))).toBe(true)
		expect(CardBuild.weapon(builds[2].build)).toBe("NoodleSniper")
		expect((play(ME, "ChickenBlaster"))).toBe(true)
		expect(CardBuild.weapon(builds[3].build)).toBe("ChickenBlaster")
		expect(lastState().cards).toEqual({})
	end)
end)

describe("HandService under abuse", function()
	it("plays one copy once when it is asked for twice in the same frame", function()
		HandService.give(ME, hand({ "Zoomies", "BiggerMag" }))
		expect((play(ME, "Zoomies"))).toBe(true)
		expect({ play(ME, "Zoomies", true) } :: { any }).toEqual({ false, "NotHeld" } :: { any })
		expect(#plays).toBe(1)
	end)

	it("answers no more than the limit in a second, whatever is sent, and starts again after it", function()
		local limit = Config.Hands.PlayRequestsPerSecond
		HandService.give(ME, hand({ "Zoomies" }))
		table.clear(states)
		clock += 1
		for i = 1, 500 do
			ask(ME, if i % 2 == 0 then { cardId = "Nope" } else "junk", true)
		end
		expect(#states).toBe(limit)
		expect({ play(ME, "Zoomies", true) } :: { any }).toEqual({ false, "RateLimited" } :: { any })
		expect(#builds).toBe(0)
		expect((play(ME, "Zoomies"))).toBe(true)
	end)

	it("lets an honest player empty a full hand in one second", function()
		local cards = table.create(Config.Hands.MaxCards, "Zoomies")
		HandService.give(ME, hand(cards, "HotSpring"))
		clock += 1
		for _ = 1, Config.Hands.MaxCards do
			expect((play(ME, "Zoomies", true))).toBe(true)
		end
		expect((play(ME, "HotSpring", true))).toBe(true)
	end)

	it("limits each player on their own", function()
		HandService.give(OTHER, hand({ "Zoomies" }))
		clock += 1
		for _ = 1, 100 do
			ask(ME, "junk", true)
		end
		expect((play(OTHER, "Zoomies", true))).toBe(true)
	end)

	it("plays nothing for a player who has left", function()
		HandService.give(ME, hand({ "Zoomies" }))
		table.clear(states)
		HandService.forget(ME)
		expect({ play(ME, "Zoomies") } :: { any }).toEqual({ false, "NotHeld" } :: { any })
		expect(#builds + #plays + #states).toBe(0)
	end)

	it("does nothing at all while hands are off", function()
		HandService.give(ME, hand({ "Zoomies" }))
		table.clear(states)
		enabled = false
		expect({ play(ME, "Zoomies") } :: { any }).toEqual({ false, "Off" } :: { any })
		expect(#builds + #plays + #states).toBe(0)
	end)
end)

describe("Config.Hands", function()
	it("is still off, with a play limit that fits a full hand", function()
		expect(Config.Hands.Enabled).toBe(false)
		expect(Config.Hands.PlayRequestsPerSecond > Config.Hands.MaxCards + 1).toBe(true)
	end)
end)

return nil
