--!strict
-- Callout rules (#23): which pop-up each event makes, line rotation, Meme Mode, one pop-up at a time.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local TextService = game:GetService("TextService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local CalloutRules = require(StarterPlayer.StarterPlayerScripts.Client.ui.Callouts.CalloutRules)
local HudModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.HudModel)
local KillFeedModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.KillFeed.KillFeedModel)
local TouchLayout = require(StarterPlayer.StarterPlayerScripts.Client.Input.TouchLayout)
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

	it("says how to win as your first round starts, then rotates (#28)", function()
		for _, memeMode in { true, false } do
			local s = CalloutRules.new()
			local first = CalloutRules.line(s, "RoundStart", memeMode) :: any
			expect(first.text).toBe("Last one standing wins!")
			expect((CalloutRules.line(s, "RoundStart", memeMode) :: any).text).never.toBe(first.text)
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
	it("lets only the match win and the storm replace what is up: the match is over, or it costs you health", function()
		for event in CalloutRules.PRIORITY do
			local now = event == "MatchWin" or event == "Storm"
			expect(`{event}: {CalloutRules.givesWay(event)}`).toBe(`{event}: {now}`)
		end
	end)
end)

describe("CalloutRules.storm (#28)", function()
	it("is for you while you stand outside the circle", function()
		local s = CalloutRules.new()
		expect(CalloutRules.storm(s, false, true, 0)).toBe(false)
		expect(CalloutRules.storm(s, true, true, 1)).toBe(true)
		expect(CalloutRules.storm(s, true, true, 6)).toBe(true)
		expect(CalloutRules.storm(s, false, true, 7)).toBe(false)
	end)

	it("never comes again once you have found the way back", function()
		local s = CalloutRules.new()
		CalloutRules.storm(s, true, true, 1)
		CalloutRules.storm(s, false, true, 3)
		expect(CalloutRules.storm(s, true, true, 20)).toBe(false)
	end)

	it("comes again after a slip over the edge, a knockout or a round that ended outside", function()
		local s = CalloutRules.new()
		CalloutRules.storm(s, true, true, 1)
		CalloutRules.storm(s, false, true, 1.3) -- a slip
		expect(CalloutRules.storm(s, true, true, 2)).toBe(true)
		expect(CalloutRules.storm(s, true, false, 6)).toBe(false) -- out, or the round is over
		CalloutRules.storm(s, false, true, 30)
		expect(CalloutRules.storm(s, true, true, 60)).toBe(true)
	end)
end)

describe("CalloutRules.LAYER", function()
	it("is over the spectating bar, and under the awards and the map vote with their backdrops", function()
		expect(CalloutRules.LAYER).toBeGreaterThan(11) -- the bar (Spectate)
		expect(CalloutRules.LAYER).toBeLessThan(MapVoteScreen.LAYER - 1) -- the awards are on the same two layers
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

describe("CalloutRules.place on a phone (#347)", function()
	-- Safe areas under Roblox's top bar, and the crosshair in them: the middle of the whole screen.
	local PHONES = {
		{ name = "568 x 320", safe = Vector2.new(568, 262), crosshair = 102 },
		{ name = "Galaxy A06", safe = Vector2.new(705, 280), crosshair = 121.5 },
		{ name = "667 x 375", safe = Vector2.new(667, 317), crosshair = 129.5 },
		{ name = "iPhone 17 Pro", safe = Vector2.new(750, 323), crosshair = 143 },
		{ name = "748 x 390", safe = Vector2.new(748, 332), crosshair = 137 },
	}

	local function place(phone: typeof(PHONES[1])): (Rect, number)
		local _, box, lines = CalloutRules.place(phone.safe, phone.crosshair)
		return box :: Rect, lines :: number
	end

	it("never covers the knockout feed, however full, and the feed keeps its newest line", function()
		for _, phone in PHONES do
			local feed = KillFeedModel.new()
			for victim = 1, 6 do -- the last one is the Leader
				KillFeedModel.push(feed, { victim = victim, attacker = 9 }, 1, 0)
			end
			local box, lines = place(phone)
			local shown = math.min(#feed.lines, lines)
			local step = KillFeedModel.LINE_HEIGHT + KillFeedModel.LINE_GAP
			local feedEnds = KillFeedModel.layout(phone.safe).top + shown * step - KillFeedModel.LINE_GAP
			expect(`{phone.name}: {shown >= 1}, {box.Min.Y - feedEnds} px under it`).toBe(
				`{phone.name}: true, 8 px under it`
			)
		end
	end)

	it("is top right: beside the round timer, above the thumb buttons, off the crosshair", function()
		for _, phone in PHONES do
			local box = place(phone)
			local timerEnds = (phone.safe.X + HudModel.Sizes.Pill.X * HudModel.scale(phone.safe)) / 2
			local buttons = TouchLayout.compute(phone.safe, { left = 0, top = 0, right = 0, bottom = 0 })
			local highest = TouchLayout.highest(buttons)
			expect(box.Min.X).toBeGreaterThanOrEqual(timerEnds)
			expect(box.Min.X).toBeGreaterThan(phone.safe.X / 2 + CalloutRules.CROSSHAIR_CLEAR)
			expect(box.Max.X).toBe(phone.safe.X - KillFeedModel.RIGHT)
			expect(box.Max.Y).toBeLessThanOrEqual(highest.center.Y - highest.size / 2 - 8)
		end
	end)

	it("starts on a whole pixel, because a UDim offset can't hold half of one", function()
		for _, phone in PHONES do
			local box = place(phone)
			expect(box.Min.Y % 1).toBe(0)
		end
	end)

	it("fits every line in two rows of at least MinText", function()
		for _, phone in PHONES do
			local box = place(phone)
			local room = CalloutRules.captionRoom(phone.safe, box)
			local height = CalloutRules.CAPTION_HEIGHT * HudModel.scale(phone.safe)
			expect(height).toBeLessThan(box.Height) -- air to the sticker's edge
			for event, lines in CalloutRules.LINES do
				for _, line in lines do
					local width = CalloutRules.captionWidth(line.text, room, "en-us") * HudModel.scale(phone.safe)
					local size = TextService:GetTextSize(
						line.text,
						UiStyle.MinText,
						Enum.Font.FredokaOne,
						Vector2.new(width, 1e4)
					)
					local fits = if size.Y <= height and size.X <= width then "fits" else `{size} in {width}`
					expect(`{phone.name} {event} "{line.text}": {fits}`).toBe(
						`{phone.name} {event} "{line.text}": fits`
					)
				end
			end
		end
	end)

	it("is as narrow as its words, never wider than the feed's lines", function()
		for _, phone in PHONES do
			local room = CalloutRules.captionRoom(phone.safe, (place(phone)))
			expect(CalloutRules.captionWidth("Trays up. Bonk!", room, "en-us")).toBeLessThan(room)
			expect(CalloutRules.captionWidth(string.rep("Leader down! ", 9), room, "en-us")).toBe(room)
		end
	end)

	it("splits a long line in two about as long as each other, so no word stands alone", function()
		local text = "Leader down! Clean-up on aisle one."
		local width = CalloutRules.captionWidth(text, 260, "en-us") -- about the Galaxy A06's
		local whole = TextService:GetTextSize(text, CalloutRules.TEXT[2], Enum.Font.FredokaOne, Vector2.new(1e4, 1e4))
		expect(width / whole.X).toBeGreaterThan(0.5)
		expect(width / whole.X).toBeLessThan(0.7)
	end)

	it("gives a translation all the room, since only the English line can be measured", function()
		expect(CalloutRules.captionWidth("Trays up. Bonk!", 260, "pt-br")).toBe(260)
	end)

	it("lies over the feed and under the card pop, which takes that corner for its second", function()
		expect(CalloutRules.PHONE_LAYER).toBeGreaterThan(4) -- KillFeed
		expect(CalloutRules.PHONE_LAYER).toBeLessThan(10) -- Hud
	end)
end)

describe("CalloutRules.place on a PC and a tablet", function()
	local SCREENS = { Vector2.new(1920, 1080), Vector2.new(1366, 768), Vector2.new(1024, 768) }
	local BAR = 58 -- GUI space starts under the top bar

	it("stays centred under the round pill, off the crosshair, with the whole feed", function()
		for _, screen in SCREENS do
			local safe = screen - Vector2.new(0, BAR)
			local fit, crosshair = HudModel.scale(safe), screen.Y / 2 - BAR
			local top, box, lines = CalloutRules.place(safe, crosshair)
			expect(top).toBeCloseTo((HudModel.Sizes.Margin + HudModel.Sizes.Pill.Y + 6) * fit, 3)
			expect(box).toBe(nil)
			expect(lines).toBe(nil)
			expect(top + CalloutRules.STICKER_HEIGHT * fit * CalloutRules.POP).toBeLessThan(crosshair)
		end
	end)

	it("does so before there is a camera, too", function()
		local _, box = CalloutRules.place(Vector2.new(1920, 1022), math.huge)
		expect(box).toBe(nil)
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
