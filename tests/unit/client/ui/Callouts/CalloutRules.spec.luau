--!strict
-- Callout rules (#23): which pop-up each event makes, line rotation, Meme Mode, one pop-up at a time.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local CalloutRules = require(StarterPlayer.StarterPlayerScripts.Client.ui.Callouts.CalloutRules)
local CardBarModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.CardBar.CardBarModel)
local DraftModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.Draft.DraftModel)
local HudModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.HudModel)
local TouchLayout = require(StarterPlayer.StarterPlayerScripts.Client.Input.TouchLayout)
local MapVoteModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.MapVote.MapVoteModel)
local MapVoteScreen = require(StarterPlayer.StarterPlayerScripts.Client.ui.MapVote.MapVoteScreen)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("CalloutRules.knockout", function()
	it("stays quiet for a knockout: the kill feed, your pop-up and your card (ui/Knockouts) show it", function()
		expect(CalloutRules.knockout({ victim = 2, attacker = 1 }, nil, 5)).toBe(nil)
		expect(CalloutRules.knockout({ victim = 2, attacker = 1 }, 3, 5)).toBe(nil)
		expect(CalloutRules.knockout({ victim = 2 }, nil, 2)).toBe(nil) -- the storm
	end)

	it("calls the Leader going down, by a player or by the storm", function()
		expect(CalloutRules.knockout({ victim = 2, attacker = 1 }, 2, 5)).toBe("LeaderDown")
		expect(CalloutRules.knockout({ victim = 2 }, 2, 5)).toBe("LeaderDown")
	end)

	it("never shows the Leader's knockout twice to the two players in it", function()
		expect(CalloutRules.knockout({ victim = 2, attacker = 1 }, 2, 1)).toBe(nil)
		expect(CalloutRules.knockout({ victim = 2, attacker = 1 }, 2, 2)).toBe(nil)
	end)

	it("ignores a bad payload", function()
		expect(CalloutRules.knockout(nil, 2, 5)).toBe(nil)
		expect(CalloutRules.knockout({ victim = "x" }, 2, 5)).toBe(nil)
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
		for _ = 1, #CalloutRules.LINES.RoundStart do
			local line = CalloutRules.line(s, "RoundStart", true)
			seen[(line :: any).text] = true
		end
		for _, l in CalloutRules.LINES.RoundStart do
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
		expect(CalloutRules.seconds("Trays up. Bonk!")).toBe(CalloutRules.MIN_SECONDS)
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
	it("lets only the match win replace what is up: the map vote opens with it and covers it", function()
		for event in CalloutRules.PRIORITY do
			expect(`{event}: {CalloutRules.givesWay(event)}`).toBe(`{event}: {event == "MatchWin"}`)
		end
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
			local _, _, y = CalloutRules.place("RoundStart", 0.75, crosshair)
			expect(y.Offset).toBe(math.ceil(crosshair + CalloutRules.CROSSHAIR_CLEAR))
		end
	end)

	it("puts the match win right of the map vote's countdown, clear of the title and both map cards", function()
		local screens = table.clone(SCREENS)
		table.insert(screens, { name = "4K", size = Vector2.new(3840, 2160), phone = false })
		for _, screen in screens do
			if not screen.phone then
				local area = screen.size - Vector2.new(0, BAR)
				local fit = HudModel.scale(area)
				local anchor, x, y = CalloutRules.place("MatchWin", fit, screen.size.Y / 2 - BAR)
				local top = y.Scale * area.Y + y.Offset
				expect(anchor).toBe(0)
				-- MapVoteScreen: the Timer's circle is 0.12 of the height, 7 px is its outline and the pop-up's. The
				-- title's words end at about 0.115 and the tilted cards start at 0.2427.
				expect(x).toBeGreaterThan(0.06 * area.Y + 7)
				expect(top).toBeGreaterThan(0.115 * area.Y)
				expect(top + CalloutRules.STICKER_HEIGHT * fit).toBeLessThan(0.2427 * area.Y)
			end
		end
	end)

	it("puts it over the title on a phone, left of the countdown, in the only row the cards leave free", function()
		for _, size in { Vector2.new(873, 393), Vector2.new(667, 375), Vector2.new(568, 320) } do
			local area = size - Vector2.new(0, BAR)
			local fit = HudModel.scale(area)
			local anchor, x, y = CalloutRules.place("MatchWin", fit, size.Y / 2 - BAR)
			expect(anchor).toBe(1)
			expect(x + 7).toBeLessThanOrEqual(MapVoteModel.CLOCK_X - MapVoteModel.CLOCK_SIZE / 2) -- 7: both outlines
			expect(y.Scale * area.Y + y.Offset).toBeGreaterThanOrEqual(0)
			-- Its lower edge may lie over the cards' outline, never over a picture.
			local bottom = y.Scale * area.Y + y.Offset + CalloutRules.STICKER_HEIGHT * fit
			expect(bottom).toBeLessThanOrEqual(MapVoteModel.TITLE_ROW + 5)
		end
	end)

	it(
		"starts what a round can end on beside the draft cards on a phone, which open with it and are drawn over it",
		function()
			for _, screen in SCREENS do
				if screen.phone then
					local area = screen.size - Vector2.new(0, BAR)
					for count = 3, DraftModel.MAX_OFFERS do
						local card, gap, _, _, left = DraftModel.place(count, area)
						local cardsEnd = left + card.X * count + gap * (count - 1)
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

	it("starts every line right of your hand on a phone with hands on (#109)", function()
		for _, screen in SCREENS do
			if screen.phone then
				local area = screen.size - Vector2.new(0, BAR)
				local _, _, hand = CardBarModel.layout(CardBarModel.MAX_SHOWN + 1, 1, area)
				local handEnds = CardBarModel.MARGIN + hand.position.X + hand.size.X
				for event in CalloutRules.PRIORITY do
					if event ~= "MatchWin" then
						local anchor, x = CalloutRules.place(event, HudModel.scale(area), screen.size.Y / 2 - BAR, true)
						expect(anchor).toBe(0)
						expect(area.X / 2 + x).toBeGreaterThanOrEqual(handEnds - 0.01)
					end
				end
			end
		end
	end)

	it("centres everything else, and everything on a screen with room under the round pill", function()
		local beside = { RoundWin = true, RoundNoWinner = true, LeaderDown = true, MatchWin = true }
		for event in CalloutRules.PRIORITY do
			if not beside[event] then
				local anchor, x = CalloutRules.place(event, 0.75, 138)
				expect(`{event}: {anchor}, {x}`).toBe(`{event}: 0.5, 0`)
			end
			-- math.huge: no camera yet
			if event ~= "MatchWin" then
				local anchor, x, y = CalloutRules.place(event, 1, math.huge)
				expect(`{event}: {anchor}, {x}`).toBe(`{event}: 0.5, 0`)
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

describe("CalloutRules.room", function()
	local PHONES = { Vector2.new(568, 262), Vector2.new(667, 317), Vector2.new(705, 280), Vector2.new(750, 323) }
	local NONE = { left = 0, top = 0, right = 0, bottom = 0 }

	it("ends a long line before the thumb buttons beside it", function()
		for _, area in PHONES do
			local fit, half = HudModel.scale(area), area.X / 2
			local buttons = {}
			for name, button in TouchLayout.compute(area, NONE) do
				if name ~= "Settings" then
					local reach = Vector2.new(button.size, button.size) / 2
					table.insert(buttons, Rect.new(button.center - reach, button.center + reach))
				end
			end
			local width = 385 * fit -- the longest line, on a Galaxy A06 in Studio
			for _, event in { "LeaderDown", "LeaderCursed" } do -- starts beside the draft cards, and centred
				local anchor, x, y = CalloutRules.place(event, fit, area.Y / 2 - 18)
				local bottom = y.Offset + CalloutRules.STICKER_HEIGHT * fit * CalloutRules.POP
				local room = CalloutRules.room(half, buttons, y.Offset, bottom)
				local right = half + CalloutRules.slide(x, width * (1 - anchor), room) + width * (1 - anchor)
				expect(right - width).toBeGreaterThan(0)
				for _, button in buttons do
					local covers = button.Min.X < right and button.Min.Y < bottom and button.Max.Y > y.Offset
					expect(`{area} {event}: covers {covers}`).toBe(`{area} {event}: covers false`)
				end
			end
		end
	end)

	it("is the whole half of the screen without buttons, or with ones above and below the line", function()
		expect(CalloutRules.room(335, {}, 180, 215)).toBe(335)
		local clear = { Rect.new(400, 100, 450, 180), Rect.new(400, 215, 450, 260) }
		expect(CalloutRules.room(335, clear, 180, 215)).toBe(335)
	end)
end)

describe("CalloutRules queue", function()
	it("shows at once when nothing else is up", function()
		local s = CalloutRules.new()
		CalloutRules.offer(s, "RoundStart", 0)
		expect(CalloutRules.take(s, 0)).toBe("RoundStart")
		expect(CalloutRules.take(s, 0)).toBe(nil)
	end)

	it("keeps the most important waiting call", function()
		local s = CalloutRules.new()
		CalloutRules.offer(s, "LeaderCursed", 0)
		CalloutRules.offer(s, "RoundWin", 0)
		CalloutRules.offer(s, "LeaderCursed", 0)
		expect(CalloutRules.take(s, 0)).toBe("RoundWin")
	end)

	it("drops a call that waited too long", function()
		local s = CalloutRules.new()
		CalloutRules.offer(s, "RoundStart", 0)
		expect(CalloutRules.take(s, CalloutRules.STALE + 0.1)).toBe(nil)
	end)
end)
