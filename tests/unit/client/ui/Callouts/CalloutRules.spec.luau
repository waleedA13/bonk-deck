--!strict
-- Callout rules (#23): which pop-up each event makes, line rotation, Meme Mode, one pop-up at a time.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local CalloutRules = require(StarterPlayer.StarterPlayerScripts.Client.ui.Callouts.CalloutRules)
local DraftModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.Draft.DraftModel)
local HudModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.HudModel)
local MapVoteScreen = require(StarterPlayer.StarterPlayerScripts.Client.ui.MapVote.MapVoteScreen)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("CalloutRules.knockout", function()
	it("calls a plain knockout", function()
		local s = CalloutRules.new()
		expect(CalloutRules.knockout(s, { victim = 2, attacker = 1 }, nil, 0)).toBe("Knockout")
	end)

	it("calls the Leader going down over anything else", function()
		local s = CalloutRules.new()
		CalloutRules.knockout(s, { victim = 3, attacker = 1 }, nil, 0)
		expect(CalloutRules.knockout(s, { victim = 2, attacker = 1 }, 2, 1)).toBe("LeaderDown")
	end)

	it("calls a double when one player gets two knockouts inside the window", function()
		local s = CalloutRules.new()
		CalloutRules.knockout(s, { victim = 2, attacker = 1 }, nil, 10)
		expect(CalloutRules.knockout(s, { victim = 3, attacker = 1 }, nil, 10 + CalloutRules.DOUBLE_WINDOW - 0.1)).toBe(
			"DoubleKnockout"
		)
		expect(CalloutRules.knockout(s, { victim = 4, attacker = 1 }, nil, 20)).toBe("Knockout")
	end)

	it("calls a storm knockout (no attacker) a plain knockout and ignores a bad payload", function()
		local s = CalloutRules.new()
		expect(CalloutRules.knockout(s, { victim = 2 }, nil, 0)).toBe("Knockout")
		expect(CalloutRules.knockout(s, nil, nil, 0)).toBe(nil)
		expect(CalloutRules.knockout(s, { victim = "x" }, nil, 0)).toBe(nil)
	end)
end)

describe("CalloutRules.roundState", function()
	it("calls the round start once, when the phase turns to Round", function()
		local s = CalloutRules.new()
		expect(CalloutRules.roundState(s, { phase = "Intermission", round = 1, endsAt = 0 })).toBe(nil)
		expect(CalloutRules.roundState(s, { phase = "Round", round = 1, endsAt = 0 })).toBe("RoundStart")
		expect(CalloutRules.roundState(s, { phase = "Round", round = 1, endsAt = 0 })).toBe(nil)
	end)

	it("calls the round's winner or nobody when the draft opens", function()
		local s = CalloutRules.new()
		CalloutRules.roundState(s, { phase = "Round", round = 1, endsAt = 0 })
		expect(CalloutRules.roundState(s, { phase = "Draft", round = 1, endsAt = 0, winner = 5 })).toBe("RoundWin")
		CalloutRules.roundState(s, { phase = "Round", round = 2, endsAt = 0 })
		expect(CalloutRules.roundState(s, { phase = "Draft", round = 2, endsAt = 0 })).toBe("RoundNoWinner")
	end)

	it("calls the match win at the match end", function()
		local s = CalloutRules.new()
		CalloutRules.roundState(s, { phase = "Round", round = 5, endsAt = 0 })
		expect(CalloutRules.roundState(s, { phase = "MatchEnd", round = 5, endsAt = 0, winner = 5 })).toBe("MatchWin")
	end)

	it("stays quiet on the first state a late joiner gets, then calls live changes", function()
		for _, phase in { "Round", "Draft", "MatchEnd" } do
			local s = CalloutRules.new()
			expect(CalloutRules.roundState(s, { phase = phase, round = 2, endsAt = 0, winner = 5 })).toBe(nil)
		end
		local s = CalloutRules.new()
		CalloutRules.roundState(s, { phase = "Draft", round = 2, endsAt = 0 })
		expect(CalloutRules.roundState(s, { phase = "Round", round = 3, endsAt = 0 })).toBe("RoundStart")
	end)
end)

describe("CalloutRules.line", function()
	it("rotates through an event's lines", function()
		local s = CalloutRules.new()
		local seen = {}
		for _ = 1, #CalloutRules.LINES.Knockout do
			local line = CalloutRules.line(s, "Knockout", true)
			seen[(line :: any).text] = true
		end
		for _, l in CalloutRules.LINES.Knockout do
			expect(seen[l.text]).toBe(true)
		end
	end)

	it("skips meme lines when Meme Mode is off", function()
		local s = CalloutRules.new()
		for _ = 1, 6 do
			local line = CalloutRules.line(s, "MatchWin", false)
			expect(line and line.meme).toBeFalsy()
		end
	end)

	it("returns nil for an unknown event", function()
		expect(CalloutRules.line(CalloutRules.new(), "Nope", true)).toBe(nil)
	end)

	it("has an icon, a priority and a line for every event, even with Meme Mode off", function()
		for name in CalloutRules.PRIORITY do
			expect(CalloutRules.ICONS[name]).toEqual(expect.any("string"))
			local line = CalloutRules.line(CalloutRules.new(), name, false)
			expect(`{name}: {line ~= nil}`).toBe(`{name}: true`)
		end
		for name, lines in CalloutRules.LINES do
			expect(CalloutRules.PRIORITY[name]).toEqual(expect.any("number"))
			for i, line in lines do
				expect(`{name} {i}: {line.text ~= ""}`).toBe(`{name} {i}: true`)
			end
		end
	end)
end)

describe("CalloutRules.seconds", function()
	it("keeps a short line up for the minimum and a longer one until it can be read", function()
		expect(CalloutRules.seconds("Bonked!")).toBe(CalloutRules.MIN_SECONDS)
		expect(CalloutRules.seconds(string.rep("a", 40))).toBeCloseTo(40 / CalloutRules.READ_SPEED)
	end)

	it("never holds a line so long that the one waiting behind it is dropped", function()
		for event, lines in CalloutRules.LINES do
			for _, line in lines do
				local fits = CalloutRules.seconds(line.text) <= CalloutRules.STALE - 0.15 -- room for a slow phone's frame
				expect(`{event} "{line.text}": {fits}`).toBe(`{event} "{line.text}": true`)
			end
		end
	end)
end)

describe("CalloutRules.givesWay", function()
	it("lets anything bigger replace a knockout at once, so a round win never waits behind Bonked!", function()
		for _, event in { "LeaderCursed", "DoubleKnockout", "LeaderDown", "RoundNoWinner", "RoundWin", "MatchWin" } do
			expect(`{event}: {CalloutRules.givesWay("Knockout", event)}`).toBe(`{event}: true`)
		end
		expect(CalloutRules.givesWay("DoubleKnockout", "RoundWin")).toBe(true)
	end)

	it("lets a second knockout wait its turn", function()
		expect(CalloutRules.givesWay("Knockout", "Knockout")).toBe(false)
		expect(CalloutRules.givesWay("DoubleKnockout", "Knockout")).toBe(false)
	end)

	it("lets the match win replace anything, because the map vote opens with it and covers what was up", function()
		for showing in CalloutRules.PRIORITY do
			expect(`{showing}: {CalloutRules.givesWay(showing, "MatchWin")}`).toBe(`{showing}: true`)
		end
	end)

	it("lets every other callout be read to its end", function()
		expect(CalloutRules.givesWay("LeaderCursed", "RoundStart")).toBe(false)
		expect(CalloutRules.givesWay("LeaderDown", "RoundWin")).toBe(false)
	end)
end)

describe("CalloutRules.layer", function()
	it("puts the match win over the map vote, which opens with it, and under the main menu", function()
		expect(CalloutRules.layer("MatchWin")).toBeGreaterThan(MapVoteScreen.LAYER)
		expect(CalloutRules.layer("MatchWin")).toBeLessThan(20) -- MainMenu's
	end)

	it("keeps every other callout over the spectating bar, under a vote, a draft and a menu", function()
		for event in CalloutRules.PRIORITY do
			if event ~= "MatchWin" then
				expect(`{event}: {CalloutRules.layer(event)}`).toBe(`{event}: 12`) -- the bar (Spectate) is on 11
			end
		end
	end)
end)

describe("CalloutRules.crosshair", function()
	-- The screen's height, the safe area's height and top (inside the notch and system bars) and the top bar, read in
	-- Studio's device emulator. Like the engine, ViewportSize is the safe area and the camera looks at the whole
	-- screen's centre; GUI space starts under the top bar, inside the safe area.
	local SCREENS = {
		{ name = "PC", height = 679, safe = 679, top = 0, bar = 58 },
		{ name = "Galaxy A06", height = 359, safe = 338, top = 0, bar = 58 },
		{ name = "iPhone 17 Pro", height = 401, safe = 381, top = 20, bar = 58 },
	}

	it("is where the camera looks, on a screen with or without a notch", function()
		for _, screen in SCREENS do
			local cframe = CFrame.new(10, 5, 10) * CFrame.Angles(math.rad(10), math.rad(25), 0)
			local focal = screen.height / 2 / math.tan(math.rad(70 / 2))
			local camera: any = {
				CFrame = cframe,
				ViewportSize = Vector2.new(800, screen.safe),
				WorldToScreenPoint = function(_self, at: Vector3): Vector3
					local p = cframe:PointToObjectSpace(at)
					return Vector3.new(400, screen.height / 2 + p.Y / p.Z * focal - screen.top - screen.bar, -p.Z)
				end,
			}
			local y = CalloutRules.crosshair(camera, 5) -- a layer that starts 5 px down
			local expected = screen.height / 2 - screen.top - screen.bar - 5
			expect(`{screen.name}: {math.round(y * 10) / 10}`).toBe(`{screen.name}: {expected}`)
		end
	end)
end)

describe("CalloutRules.place", function()
	-- viewport sizes; GUI space starts under a 58 px top bar
	local SCREENS = {
		{ name = "PC", size = Vector2.new(1920, 1080), phone = false },
		{ name = "small PC", size = Vector2.new(1366, 768), phone = false },
		{ name = "tablet", size = Vector2.new(1024, 768), phone = false },
		{ name = "phone", size = Vector2.new(873, 393), phone = true },
		{ name = "small phone", size = Vector2.new(667, 375), phone = true },
	}
	local BAR = 58

	it("never covers the crosshair, even at the pop's biggest", function()
		for _, screen in SCREENS do
			local area = screen.size - Vector2.new(0, BAR)
			local fit, crosshair = HudModel.scale(area), screen.size.Y / 2 - BAR
			for event in CalloutRules.PRIORITY do
				if event ~= "MatchWin" then -- the vote covers the crosshair by then
					local _, _, y = CalloutRules.place(event, fit, crosshair)
					local bottom = y.Offset + CalloutRules.STICKER_HEIGHT * fit * CalloutRules.POP
					local clear = y.Offset >= crosshair + CalloutRules.CROSSHAIR_CLEAR or bottom < crosshair
					expect(`{screen.name} {event}: {clear}`).toBe(`{screen.name} {event}: true`)
				end
			end
		end
	end)

	it("puts the sticker on a whole pixel on every phone, because a UDim offset can't hold half of one", function()
		for _, crosshair in { 138.5, 129.5, 121.25 } do
			local _, _, y = CalloutRules.place("Knockout", 0.75, crosshair)
			expect(y.Offset).toBe(math.ceil(crosshair + CalloutRules.CROSSHAIR_CLEAR))
		end
	end)

	it("puts the match win between the map vote's countdown and its VS, even at the pop's biggest", function()
		for _, screen in SCREENS do
			local area = screen.size - Vector2.new(0, BAR)
			local fit = HudModel.scale(area)
			local _, _, y = CalloutRules.place("MatchWin", fit, screen.size.Y / 2 - BAR)
			local top = y.Scale * area.Y + y.Offset
			expect(top).toBeGreaterThan(0.24 * area.Y) -- MapVoteScreen's Timer ends here
			-- and its Versus starts here
			expect(top + CalloutRules.STICKER_HEIGHT * fit * CalloutRules.POP).toBeLessThan(0.45 * area.Y)
		end
	end)

	it(
		"starts what a round can end on beside the draft cards on a phone, which open with it and are drawn over it",
		function()
			for _, screen in SCREENS do
				if screen.phone then
					local area = screen.size - Vector2.new(0, BAR)
					for count = 3, DraftModel.MAX_OFFERS do
						local card, gap = DraftModel.place(count, area)
						local cardsEnd = DraftModel.MARGIN + card.X * count + gap * (count - 1)
						for _, event in { "RoundWin", "RoundNoWinner", "LeaderDown" } do
							local anchor, x = CalloutRules.place(event, HudModel.scale(area), screen.size.Y / 2 - BAR)
							expect(anchor).toBe(0)
							expect(area.X / 2 + x).toBeGreaterThan(cardsEnd)
						end
					end
				end
			end
		end
	)

	it("centres everything else, and everything on a screen with room under the round pill", function()
		local beside = { RoundWin = true, RoundNoWinner = true, LeaderDown = true }
		for event in CalloutRules.PRIORITY do
			if not beside[event] then
				local anchor, x = CalloutRules.place(event, 0.75, 138)
				expect(`{event}: {anchor}, {x}`).toBe(`{event}: 0.5, 0`)
			end
			-- math.huge: no camera yet
			local anchor, x, y = CalloutRules.place(event, 1, math.huge)
			expect(`{event}: {anchor}, {x}`).toBe(`{event}: 0.5, 0`)
			if event ~= "MatchWin" then
				expect(y).toEqual(UDim.new(0, HudModel.Sizes.Margin + HudModel.Sizes.Pill.Y + 6))
			end
		end
	end)
end)

describe("CalloutRules.slide", function()
	it("leaves a line that fits where it is", function()
		expect(CalloutRules.slide(-34, 340, 436)).toBe(-34)
	end)

	it("moves a long or translated line left until its end is on the screen", function()
		local x = CalloutRules.slide(-34, 405, 333)
		expect(x).toBeLessThan(-34)
		expect(x + 405).toBe(333 - CalloutRules.EDGE)
	end)
end)

describe("CalloutRules queue", function()
	it("shows at once when nothing else is up", function()
		local s = CalloutRules.new()
		CalloutRules.offer(s, "Knockout", 0)
		expect(CalloutRules.take(s, 0)).toBe("Knockout")
		expect(CalloutRules.take(s, 0)).toBe(nil)
	end)

	it("keeps the most important waiting call", function()
		local s = CalloutRules.new()
		CalloutRules.offer(s, "Knockout", 0)
		CalloutRules.offer(s, "RoundWin", 0)
		CalloutRules.offer(s, "Knockout", 0)
		expect(CalloutRules.take(s, 0)).toBe("RoundWin")
	end)

	it("drops a call that waited too long", function()
		local s = CalloutRules.new()
		CalloutRules.offer(s, "Knockout", 0)
		expect(CalloutRules.take(s, CalloutRules.STALE + 0.1)).toBe(nil)
	end)
end)
