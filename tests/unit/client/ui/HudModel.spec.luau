--!strict
-- The HUD's numbers and layout math (#7): pure, so the HUD itself only draws what these return.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Config = require(ReplicatedStorage.Shared.Config)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local Cards = require(ReplicatedStorage.Shared.Cards)
local CardText = require(ReplicatedStorage.Shared.Cards.CardText)
local HudModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.HudModel)
local TouchLayout = require(StarterPlayer.StarterPlayerScripts.Client.Input.TouchLayout)
local CurseModel = require(StarterPlayer.StarterPlayerScripts.Client.vfx.CurseModel)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("HudModel.clock", function()
	it("counts down as m:ss, rounding up so 0:00 means the phase is over", function()
		expect(HudModel.clock(59.2)).toBe("1:00")
		expect(HudModel.clock(45)).toBe("0:45")
		expect(HudModel.clock(9.01)).toBe("0:10")
		expect(HudModel.clock(0.4)).toBe("0:01")
		expect(HudModel.clock(0)).toBe("0:00")
	end)

	it("never shows a negative or broken time", function()
		expect(HudModel.clock(-3)).toBe("0:00")
		expect(HudModel.clock(0 / 0)).toBe("0:00")
		expect(HudModel.clock(math.huge)).toBe("0:00")
	end)
end)

describe("HudModel.roundText", function()
	it("shows the round out of the match's most rounds", function()
		expect(HudModel.roundText(2)).toBe(`ROUND 2/{Config.Match.MaxRounds}`)
	end)

	it("clamps a bad round number into 1..MaxRounds", function()
		expect(HudModel.roundText(0)).toBe(`ROUND 1/{Config.Match.MaxRounds}`)
		expect(HudModel.roundText(99)).toBe(`ROUND {Config.Match.MaxRounds}/{Config.Match.MaxRounds}`)
		expect(HudModel.roundText(0 / 0)).toBe(`ROUND 1/{Config.Match.MaxRounds}`)
	end)
end)

describe("HudModel.stormIn", function()
	it("counts down to the storm from the round's end time", function()
		-- The round ends at 100, so it started at 100 - RoundSeconds and the storm starts StormStartSeconds later.
		local endsAt = 100
		local start = endsAt - Config.Round.RoundSeconds
		expect(HudModel.stormIn(endsAt, start)).toBe(Config.Round.StormStartSeconds)
		expect(HudModel.stormIn(endsAt, start + 30)).toBe(Config.Round.StormStartSeconds - 30)
	end)

	it("is zero or less once the storm is shrinking", function()
		local endsAt = 100
		local stormAt = endsAt - Config.Round.RoundSeconds + Config.Round.StormStartSeconds
		expect(HudModel.stormIn(endsAt, stormAt) <= 0).toBe(true)
		expect(HudModel.stormIn(endsAt, stormAt + 5) <= 0).toBe(true)
	end)
end)

describe("HudModel.health", function()
	it("returns the fill share and whether it's low", function()
		local share, low = HudModel.health(100, 100)
		expect(share).toBe(1)
		expect(low).toBe(false)
		share, low = HudModel.health(25, 100)
		expect(share).toBe(0.25)
		expect(low).toBe(true)
	end)

	it("clamps over-heal, negatives and broken numbers", function()
		expect((HudModel.health(150, 100))).toBe(1)
		expect((HudModel.health(-5, 100))).toBe(0)
		expect((HudModel.health(0 / 0, 100))).toBe(0)
		expect((HudModel.health(50, 0))).toBe(0)
	end)

	it("shows full health between fights and until this round's body has spawned, never a red 0", function()
		expect(HudModel.shownHealth("Draft", 0, 100, false)).toBe(100) -- knocked out, the draft is up
		expect(HudModel.shownHealth("Intermission", 0, 100, false)).toBe(100)
		expect(HudModel.shownHealth("Round", 0, 100, true)).toBe(100) -- the fight began, the new body is loading
		expect(HudModel.shownHealth("Round", 0, 100, false)).toBe(0) -- knocked out in this fight
		expect(HudModel.shownHealth("Round", 40, 100, false)).toBe(40)
	end)

	it("writes HP as a whole number, rounding up so a sliver of health never shows 0", function()
		expect(HudModel.hpText(99.2)).toBe("100")
		expect(HudModel.hpText(0.3)).toBe("1")
		expect(HudModel.hpText(0)).toBe("0")
		expect(HudModel.hpText(-4)).toBe("0")
	end)
end)

describe("HudModel.healthColor", function()
	it("slides from green through yellow and orange to red", function()
		expect(HudModel.healthColor(1):ToHex()).toBe("61ed65")
		expect(HudModel.healthColor(0.7):ToHex()).toBe("ffdb28")
		expect(HudModel.healthColor(0.45):ToHex()).toBe("ff9127")
		expect(HudModel.healthColor(0.2):ToHex()).toBe("ff393e")
		local between = HudModel.healthColor(0.85)
		expect(between.R > 0.6 and between.R < 0.8).toBe(true) -- half way from the green's 0.38 to the yellow's 1
	end)

	it("holds its last colours past the ends", function()
		expect(HudModel.healthColor(0):ToHex()).toBe("f52239")
		expect(HudModel.healthColor(2):ToHex()).toBe("61ed65")
	end)

	it("stands out from the ink of the empty part at every health, so the end of the bar reads at a glance", function()
		for hp = 0, 100, 5 do
			if CurseModel.contrast(HudModel.healthColor(hp / 100), UiStyle.Colors.Ink) < 4 then
				error(`too close to the ink at {hp} health`)
			end
		end
	end)
end)

describe("HudModel.hpRight", function()
	it("rides the end of the fill, inside it", function()
		expect(HudModel.hpRight(1, 283)).toBe(276)
		expect(HudModel.hpRight(0.5, 283)).toBe(135)
	end)

	it(
		"never covers the end of the fill: beside it, on the empty part, once the heart and number don't fit in it",
		function()
			expect(HudModel.hpRight(0.2, 283) - HudModel.HP_TAG).toBe(64) -- the fill ends at 57
			for _, track in { 283, 183 } do -- a full bar, and the shortest one
				for hp = 1, 100 do
					local fillEnd = math.round(hp / 100 * track)
					local right = HudModel.hpRight(hp / 100, track)
					local left = right - HudModel.HP_TAG
					local inside = left >= 7 and right <= fillEnd - 7
					local beside = left >= fillEnd + 7 and right <= track - 7
					if not (inside or beside) then
						error(`{left} to {right} at {hp} health, where the fill ends at {fillEnd} of {track}`)
					end
				end
			end
		end
	)
end)

describe("HudModel.vitalsWidth", function()
	it("is full length on a computer and on a Galaxy A06", function()
		for _, screen in { Vector2.new(1920, 1080), Vector2.new(1280, 720), Vector2.new(670, 302) } do
			expect(HudModel.vitalsWidth(screen)).toBe(HudModel.Sizes.Vitals.X)
		end
	end)

	it("stays clear of the round timer in the middle of the narrowest phone", function()
		local phone = Vector2.new(568, 320)
		local scale = HudModel.scale(phone)
		local barEnds = (HudModel.Sizes.Margin + HudModel.vitalsWidth(phone)) * scale
		expect(barEnds <= phone.X / 2 - HudModel.Sizes.Pill.X / 2 * scale).toBe(true)
	end)
end)

describe("HudModel with hands on (#109)", function()
	it("shortens the bar on a computer, where the hand sits beside it, and keeps a phone's", function()
		for _, screen in { Vector2.new(1920, 1022), Vector2.new(1280, 662) } do
			expect(HudModel.vitalsWidth(screen, true)).toBe(HudModel.HANDS_VITALS)
		end
		for _, screen in { Vector2.new(568, 262), Vector2.new(705, 280) } do
			expect(HudModel.vitalsWidth(screen, true)).toBe(HudModel.vitalsWidth(screen))
		end
	end)

	it("fits every card you can play in a round left of the round timer", function()
		expect(HudModel.PLAYED_MAX).toBe(Config.Hands.MaxCards + 1) -- a full hand and the character card
		for _, screen in
			{ Vector2.new(568, 262), Vector2.new(705, 280), Vector2.new(1024, 710), Vector2.new(1920, 1022) }
		do
			local card, step = HudModel.playedRow(screen)
			local right = HudModel.Sizes.Margin + step * (HudModel.PLAYED_MAX - 1) + card.X
			local timer = screen.X / HudModel.scale(screen) / 2 - HudModel.Sizes.Pill.X / 2
			expect(`{screen.X} {right < timer}`).toBe(`{screen.X} true`)
			expect(`{screen.X} {step >= card.X / 2}`).toBe(`{screen.X} true`) -- half of each picture shows
		end
	end)
end)

describe("HudModel.wins", function()
	it("fills one pip per round win, up to the wins needed", function()
		expect(HudModel.wins(0)).toEqual({ false, false, false })
		expect(HudModel.wins(2)).toEqual({ true, true, false })
		expect(HudModel.wins(9)).toEqual({ true, true, true })
		expect(#HudModel.wins(1)).toBe(Config.Match.WinsNeeded)
	end)
end)

describe("HudModel.roster", function()
	it("lists the round's players, those still in first, in the order they joined the round", function()
		local inRound = { [1] = true, [2] = false, [3] = true }
		expect(HudModel.roster({ 1, 2, 3 }, inRound)).toEqual({
			{ id = 1, out = false },
			{ id = 3, out = false },
			{ id = 2, out = true },
		})
	end)

	it("counts a player who left mid-round as out", function()
		expect(HudModel.roster({ 4, 5 }, { [5] = true })).toEqual({
			{ id = 5, out = false },
			{ id = 4, out = true },
		})
	end)

	it("never shows more faces than a server holds", function()
		local order, inRound = {}, {}
		for i = 1, Config.Match.MaxPlayers + 3 do
			table.insert(order, i)
			inRound[i] = true
		end
		expect(#HudModel.roster(order, inRound)).toBe(Config.Match.MaxPlayers)
	end)
end)

describe("HudModel.scale", function()
	it("scales the HUD by the safe area's short side, clamped", function()
		expect(HudModel.scale(Vector2.new(1920, 1080))).toBe(HudModel.MAX_SCALE)
		expect(HudModel.scale(Vector2.new(667, 375))).toBe(HudModel.MIN_SCALE)
		expect(HudModel.scale(Vector2.new(1280, 720))).toBe(1)
		expect(HudModel.scale(Vector2.new(0, 0))).toBe(HudModel.MIN_SCALE)
	end)

	it("keeps every HUD text at least the phone minimum after the smallest scale", function()
		for name, size in HudModel.TextSizes do
			if size * HudModel.MIN_SCALE < UiStyle.MinText then
				error(`{name} draws at {size * HudModel.MIN_SCALE} px on the smallest phone`)
			end
		end
	end)

	it("keeps HP in the left half of a phone, clear of the crosshair", function()
		local phone = Vector2.new(667, 375)
		local drawn = (HudModel.Sizes.Margin + HudModel.Sizes.Vitals.X) * HudModel.scale(phone)
		expect(drawn <= phone.X / 2).toBe(true)
	end)
end)

describe("HudModel.popBox", function()
	-- Safe areas under Roblox's top bar: the smallest phone, the Galaxy A06, two common phones, a tablet and PC.
	local SAFE = {
		Vector2.new(568, 262),
		Vector2.new(705, 280),
		Vector2.new(667, 317),
		Vector2.new(748, 332),
		Vector2.new(800, 422), -- a small tablet, a short window: room beside the crosshair, but the aim button is near
		Vector2.new(960, 542),
		Vector2.new(1024, 710),
		Vector2.new(1280, 662),
		Vector2.new(1920, 1022),
	}

	it("sits beside the crosshair, level with it, where there is room under the round timer", function()
		local safe = Vector2.new(1280, 662)
		local s = HudModel.scale(safe)
		local box = HudModel.popBox(safe)
		expect(box.Min.X).toBeCloseTo(safe.X * (0.5 + HudModel.Sizes.PopSide), 3)
		expect((box.Min.Y + box.Max.Y) / 2).toBeCloseTo(safe.Y / 2, 3)
		expect(box.Width).toBeCloseTo(HudModel.Sizes.Pop.X * s, 3)
	end)

	it("never covers the round timer, the gear, the weapon strip or the middle of the screen", function()
		for _, safe in SAFE do
			local s = HudModel.scale(safe)
			local box = HudModel.popBox(safe)
			local timerRight = safe.X / 2 + HudModel.Sizes.Pill.X / 2 * s
			local timerBottom = (HudModel.Sizes.Margin + HudModel.Sizes.Pill.Y) * s
			expect(box.Min.X >= timerRight or box.Min.Y >= timerBottom).toBe(true)
			expect(box.Min.X).toBeGreaterThan(safe.X / 2)
			expect(box.Min.Y).toBeGreaterThanOrEqual(0)
			expect(box.Max.Y).toBeLessThan(safe.Y - (HudModel.Sizes.Margin + 92) * s) -- 92: the weapon slots, room above them
			local gear = TouchLayout.compute(safe, { left = 0, top = 0, right = 0, bottom = 0 }).Settings
			expect(box.Max.X).toBeLessThan(gear.center.X - gear.size / 2)
		end
	end)

	it("leaves the crosshair box free, 16 % of half the screen to each side", function()
		for _, safe in SAFE do
			expect(HudModel.popBox(safe).Min.X).toBeGreaterThan(safe.X / 2 * 1.16)
		end
	end)

	it("stays clear of the touch buttons, but for DODGE's and the aim button's rim on the smallest phone", function()
		for _, safe in SAFE do
			local box = HudModel.popBox(safe)
			local buttons = TouchLayout.compute(safe, { left = 0, top = 0, right = 0, bottom = 0 })
			for _, id in TouchLayout.BUTTONS do
				local b = buttons[id]
				local under = box.Max.Y - (b.center.Y - b.size / 2)
				if under > 0 and box.Max.X - (b.center.X - b.size / 2) > 0.01 then
					expect(id == "Dodge" or id == "Aim").toBe(true)
					expect(safe.X).toBe(568)
					expect(under).toBeLessThanOrEqual(6)
				end
			end
		end
	end)

	it("keeps the card tall enough for the phone minimum and wide enough for its effect line", function()
		for _, safe in SAFE do
			local box = HudModel.popBox(safe)
			-- every text box on the card is at least a tenth of its height (UiKit.card)
			expect(box.Height / 10).toBeGreaterThan(UiStyle.MinText)
			-- "+20% move speed" is 99 px wide at 14 px (measured), in a box 0.92 of the card's width
			expect(box.Width * 0.92).toBeGreaterThan(100)
		end
	end)
end)

describe("HudModel.fan", function()
	it("places nothing for no cards", function()
		expect(#HudModel.fan(0)).toBe(0)
	end)

	it("spreads the cards evenly and tilts them like a hand, centre upright", function()
		local slots = HudModel.fan(3)
		expect(#slots).toBe(3)
		expect(slots[1].rotation < 0).toBe(true)
		expect(slots[2].rotation).toBe(0)
		expect(slots[3].rotation > 0).toBe(true)
		expect(slots[1].x < slots[2].x and slots[2].x < slots[3].x).toBe(true)
	end)

	it("overlaps more as cards pile up, so the fan never grows past its width", function()
		for count = 1, 20 do
			local slots = HudModel.fan(count)
			local last = slots[count]
			expect(last.x + HudModel.Sizes.FanCard.X <= HudModel.Sizes.Fan.X + 0.001).toBe(true)
			expect(math.abs(last.rotation) <= HudModel.FAN_MAX_TILT).toBe(true)
		end
	end)
end)

describe("HudModel.stormCountdown", function()
	it("counts down to the storm only during a round", function()
		local endsAt = 1000
		local now = endsAt - 60 -- the round just started
		local expected = HudModel.stormIn(endsAt, now)
		expect(HudModel.stormCountdown("Round", endsAt, now)).toBe(expected)
		expect(HudModel.stormCountdown("Draft", endsAt, now)).toBeNil()
		expect(HudModel.stormCountdown("Intermission", endsAt, now)).toBeNil()
		expect(HudModel.stormCountdown("MatchEnd", endsAt, now)).toBeNil()
	end)

	it("hides the countdown when the end time is broken", function()
		expect(HudModel.stormCountdown("Round", 0 / 0, 5)).toBeNil()
		expect(HudModel.stormCountdown("Round", math.huge, 5)).toBeNil()
	end)
end)

describe("HudModel.stormBreaks", function()
	it("is the moment the countdown you saw reaches 0, once", function()
		expect(HudModel.stormBreaks(1, 0, true)).toBe(true)
		expect(HudModel.stormBreaks(0, 0, true)).toBe(false)
		expect(HudModel.stormBreaks(2, 1, true)).toBe(false)
	end)

	it("is not a storm that already ran when you came in, nor a round that ends", function()
		expect(HudModel.stormBreaks(-1, 0, true)).toBe(false) -- nothing shown yet
		expect(HudModel.stormBreaks(nil, 0, true)).toBe(false)
		expect(HudModel.stormBreaks(5, nil, true)).toBe(false)
	end)

	it("stays quiet once you are out: the skip to the round's end starts the storm right after a knockout", function()
		expect(HudModel.stormBreaks(22, 0, false)).toBe(false)
		expect(HudModel.stormBreaks(22, 0, true)).toBe(true)
	end)
end)

describe("HudModel.stormHurts", function()
	it("is every loss of health outside the storm's circle (#28)", function()
		expect(HudModel.stormHurts(100, 95, true)).toBe(true)
		expect(HudModel.stormHurts(100, 95, false)).toBe(false)
	end)

	it("is not a heal, nor the loss that knocks you out: that one has its own sound", function()
		expect(HudModel.stormHurts(50, 80, true)).toBe(false)
		expect(HudModel.stormHurts(50, 50, true)).toBe(false)
		expect(HudModel.stormHurts(5, 0, true)).toBe(false)
	end)
end)

describe("HudModel.cardStandIn", function()
	it("shows a picked card by its id at Mid until the card config (#5) gives names and tiers", function()
		local info = HudModel.cardStandIn("MoonShoes")
		expect(info.name).toBe("MoonShoes")
		expect(info.tier).toBe("Common")
	end)

	it("never shows an empty or huge name", function()
		expect(HudModel.cardStandIn("").name).toBe("?")
		expect(#HudModel.cardStandIn(string.rep("x", 200)).name <= HudModel.CARD_NAME_MAX).toBe(true)
	end)
end)

describe("HudModel.cardInfo", function()
	it("names a known card from the card config, with its tier and its effect line", function()
		local zoomies = assert(Cards.get("Zoomies"))
		local info = HudModel.cardInfo("Zoomies", zoomies, 1)
		expect(info.name).toBe("Zoomies")
		expect(info.tier).toBe("Common")
		expect(info.effect).toBe(CardText.effectLine(zoomies, 1))
	end)

	it("shows the line for the copy just picked (half value from the 3rd)", function()
		local zoomies = assert(Cards.get("Zoomies"))
		expect(HudModel.cardInfo("Zoomies", zoomies, 3).effect).toBe(CardText.effectLine(zoomies, 3))
	end)

	it("maps every card rarity onto a style-sheet tier", function()
		local expected: { [string]: string } =
			{ Mid = "Common", Based = "Rare", Goated = "Epic", AuraFarmer = "Legendary", Brainrot = "Mythic" }
		local zoomies = assert(Cards.get("Zoomies"))
		for rarity, tier in expected do
			local card = table.clone(zoomies) :: any
			card.rarity = rarity
			expect(HudModel.cardInfo("Zoomies", card, 1).tier).toBe(tier)
			expect(UiStyle.Rarity[tier]).toBeDefined()
		end
	end)

	it("falls back to the stand-in for an id the config does not know", function()
		local info = HudModel.cardInfo("NotACard", nil, 1)
		expect(info.name).toBe("NotACard")
		expect(info.tier).toBe("Common")
		expect(info.effect).toBeNil()
	end)
end)

describe("HudModel hand rules", function()
	it("lets only the local player's own picks into the fan", function()
		expect(HudModel.ownPick({ playerId = 1001, cardId = "A" }, 1001)).toBe(true)
		expect(HudModel.ownPick({ playerId = 2002, cardId = "A" }, 1001)).toBe(false)
		expect(HudModel.ownPick({ playerId = 1001 }, 1001)).toBe(false)
		expect(HudModel.ownPick({ playerId = 1001, cardId = 5 }, 1001)).toBe(false)
		expect(HudModel.ownPick("nope", 1001)).toBe(false)
	end)

	it("keeps the hand when the server repeats a round-1 state (draft 1, a resend for a joiner)", function()
		expect(HudModel.clearsHand(1, 1)).toBe(false)
	end)

	it("keeps Curse picks out of your own hand: a Curse goes on the Leader, it is not yours", function()
		local zoomies = assert(Cards.get("Zoomies"))
		local curse = table.clone(zoomies) :: any
		curse.type = "Curse"
		expect(HudModel.joinsHand(zoomies)).toBe(true)
		expect(HudModel.joinsHand(curse)).toBe(false)
		expect(HudModel.joinsHand(nil)).toBe(true) -- an unknown id still shows, as itself
	end)

	it("clears the hand when a match starts: round 1 in any phase, or the round number going down", function()
		expect(HudModel.clearsHand(nil, 1)).toBe(true)
		expect(HudModel.clearsHand(4, 1)).toBe(true)
		expect(HudModel.clearsHand(5, 2)).toBe(true)
		expect(HudModel.clearsHand(2, 2)).toBe(false)
		expect(HudModel.clearsHand(2, 3)).toBe(false)
		expect(HudModel.clearsHand(nil, 3)).toBe(false) -- joined mid-match: keep what the server sends
	end)

	-- #135: MENU mid-match hands the cards to a bot or ends them, and a PLAY again starts with none
	it("drops a player's hand and build once they are out of the match", function()
		expect(HudModel.dropsHand(false)).toBe(true)
		expect(HudModel.dropsHand(nil)).toBe(true)
		expect(HudModel.dropsHand(true)).toBe(false) -- PLAY: keep whatever the next draft deals
	end)

	it("caps the fan at the most cards a match can deal", function()
		expect(HudModel.FAN_MAX_CARDS).toBe((Config.Match.MaxRounds - 1) * Config.Draft.LastPlacePicks)
		local slots = HudModel.fan(HudModel.FAN_MAX_CARDS)
		for i = 2, #slots do
			expect(slots[i].x > slots[i - 1].x).toBe(true) -- still readable as separate cards
		end
	end)
end)

describe("HudModel.matchCount", function()
	-- #135: the server's match starts on the players who pressed PLAY, so the count on screen must be the same ones
	it("counts the players who pressed PLAY, not the ones in the main menu", function()
		local function player(inMatch: boolean?): Instance
			local stand = Instance.new("Folder")
			stand:SetAttribute("InMatch", inMatch)
			return stand
		end
		expect(HudModel.matchCount({ player(true), player(false), player(nil) })).toBe(1)
		expect(HudModel.matchCount({ player(true), player(true) })).toBe(2)
		expect(HudModel.matchCount({})).toBe(0)
	end)
end)

describe("HudModel.waitingText", function()
	local need = Config.Match.MinPlayers

	it("shows the players here out of the players needed", function()
		expect(HudModel.waitingText(1)).toBe(`1/{need}`)
	end)

	it("never shows more than needed, or less than nobody", function()
		expect(HudModel.waitingText(need + 3)).toBe(`{need}/{need}`)
		expect(HudModel.waitingText(-1)).toBe(`0/{need}`)
	end)
end)
