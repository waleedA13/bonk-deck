--!strict
-- The map vote screen (#129): every image it can show is in the list that is loaded before the vote opens, and the
-- title says how the vote ended.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local describe, it, expect = JestGlobals.describe, JestGlobals.it, JestGlobals.expect

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local MapVote = StarterPlayer.StarterPlayerScripts.Client.ui.MapVote
local MapVoteArt = require(MapVote.MapVoteArt)
local MapVoteModel = require(MapVote.MapVoteModel)
local MapVoteScreen = require(MapVote.MapVoteScreen)

local function noop() end

-- The pack button of a stand-in screen, hidden as when no pack waits.
local function packButton(): MapVoteScreen.Pack
	return MapVoteScreen.newPack(Instance.new("Folder"), noop)
end

describe("MapVoteScreen.pictures", function()
	it("lists the frame, the VS burst, the banner, the vote token and every map", function()
		local found: { [string]: boolean } = {}
		local gui = Instance.new("ScreenGui")
		for _, id in { MapVoteArt.CardFrame, MapVoteArt.VsBurst, MapVoteArt.NextBanner, MapVoteArt.VoteToken } do
			local label = Instance.new("ImageLabel")
			label.Image = id
			label.Parent = gui
		end
		Instance.new("ImageLabel").Parent = gui -- an empty picture has nothing to load
		for _, id in MapVoteScreen.pictures({ gui = gui } :: any) do
			expect(id).never.toBe("")
			found[id] = true
		end
		for _, id in { MapVoteArt.CardFrame, MapVoteArt.VsBurst, MapVoteArt.NextBanner, MapVoteArt.VoteToken } do
			expect(found[id]).toBe(true)
		end
		for _, map in { "CafeteriaClash", "GrandmasBackyard", "MicrowaveKitchen" } do
			expect(`{map}: {found[MapVoteArt.Maps[map]]}`).toBe(`{map}: true`)
		end
		gui:Destroy()
	end)
end)

describe("MapVoteScreen.reveal", function()
	it("calls a tie a tie, and any other result the next map", function()
		-- A stand-in with no cards: the real ones draw the local player's face, and CI has no local player.
		local title, sign = Instance.new("TextLabel"), Instance.new("Frame")
		local screen: any =
			{ cards = {}, title = title, clock = sign, versus = sign, pack = packButton(), reducedMotion = true }
		local choices = { { id = "CafeteriaClash" }, { id = "GrandmasBackyard" } }
		local function titleAfter(first: number, second: number): string
			local vote = assert(MapVoteModel.new({ choices = choices, endsAt = 10 }, 0))
			MapVoteModel.finish(vote, { id = "CafeteriaClash", counts = { first, second } })
			MapVoteScreen.arrange(screen, Vector2.new(705, 280)) -- a phone's title sits left of the countdown
			MapVoteScreen.reveal(screen, vote)
			expect(title.Position.X.Scale).toBe(0.5) -- alone in its row now
			return title.Text
		end
		expect(titleAfter(2, 2)).toBe("TIE!")
		expect(titleAfter(2, 1)).toBe("NEXT MAP")
		expect(titleAfter(0, 0)).toBe("NEXT MAP") -- nobody voted, so nothing was tied
		title:Destroy()
		sign:Destroy()
	end)
end)

describe("MapVoteScreen.arrange", function()
	-- A stand-in, as above: only what arrange moves.
	local function standIn(): any
		local function card(): any
			return { button = Instance.new("TextButton") }
		end
		return {
			cards = { card(), card() },
			title = Instance.new("TextLabel"),
			clock = Instance.new("Frame"),
			versus = Instance.new("Frame"),
			pack = packButton(),
			grow = 0,
		}
	end

	it("draws a phone's cards at the layout's size and place, and grows the winner no further", function()
		local area = Vector2.new(705, 280) -- Galaxy A06
		local layout = assert(MapVoteModel.layout(area))
		local screen = standIn()
		MapVoteScreen.arrange(screen, area)
		for slot, x in { layout.left, layout.right } do
			local button = screen.cards[slot].button
			expect(button.Size.X.Scale * area.X).toBeCloseTo(layout.size, 1)
			expect(button.Size.Y.Scale * area.Y).toBeCloseTo(layout.size, 1)
			expect(button.Position.X.Scale * area.X).toBeCloseTo(x, 1)
			expect(button.Position.Y.Scale * area.Y).toBeCloseTo(layout.y, 1)
		end
		expect(screen.grow).toBe(1)
	end)

	it("puts a phone's countdown beside the title, above the cards", function()
		local area = Vector2.new(568, 262)
		local screen = standIn()
		MapVoteScreen.arrange(screen, area)
		local title, clock = screen.title, screen.clock
		local titleEnds = (title.Position.X.Scale + title.Size.X.Scale / 2) * area.X
		local clockStarts = (clock.Position.X.Scale - clock.Size.X.Scale / 2) * area.X
		expect(clockStarts).toBeGreaterThan(titleEnds)
		expect((clock.Position.Y.Scale + clock.Size.Y.Scale / 2) * area.Y).toBeLessThanOrEqual(MapVoteModel.TITLE_ROW)
		expect(title.TextXAlignment).toBe(Enum.TextXAlignment.Right)
	end)

	it("goes back to the PC's places when the same screen is a big window again", function()
		local screen = standIn()
		MapVoteScreen.arrange(screen, Vector2.new(568, 262))
		MapVoteScreen.arrange(screen, Vector2.new(1920, 1022))
		expect(screen.cards[1].button.Position).toEqual(UDim2.fromScale(0.29, 0.6))
		expect(screen.cards[2].button.Position).toEqual(UDim2.fromScale(0.71, 0.6))
		expect(screen.cards[1].button.Size).toEqual(UDim2.fromScale(0.38, 0.68))
		expect(screen.title.Position).toEqual(UDim2.fromScale(0.5, 0.07))
		expect(screen.clock.Position).toEqual(UDim2.fromScale(0.5, 0.18))
		expect(screen.versus.Position).toEqual(UDim2.fromScale(0.5, 0.58))
		expect(screen.title.TextXAlignment).toBe(Enum.TextXAlignment.Center)
		expect(screen.grow).toBe(1.06)
	end)

	it("waits while the screen has no size yet", function()
		local screen = standIn()
		local before = screen.cards[1].button.Size
		MapVoteScreen.arrange(screen, Vector2.zero)
		expect(screen.cards[1].button.Size).toEqual(before)
	end)
end)

describe("MapVoteScreen.follow", function()
	-- The test server draws no screen, so this gui says its own size and tells of a change itself.
	local function resizable(area: Vector2): (any, (area: Vector2) -> ())
		local changed: () -> ()
		local gui: any = { AbsoluteSize = area }
		function gui:GetPropertyChangedSignal(property: string)
			expect(property).toBe("AbsoluteSize")
			return {
				Connect = function(_, callback: () -> ())
					changed = callback
				end,
			}
		end
		local screen: any = {
			gui = gui,
			cards = { { button = Instance.new("TextButton") }, { button = Instance.new("TextButton") } },
			title = Instance.new("TextLabel"),
			clock = Instance.new("Frame"),
			versus = Instance.new("Frame"),
			stamp = Instance.new("Frame"),
			pack = packButton(),
			grow = 0,
		}
		screen.stamp.Visible = false
		MapVoteScreen.follow(screen)
		return screen, function(newArea: Vector2)
			gui.AbsoluteSize = newArea
			changed()
		end
	end

	it("lays the vote out again when the screen's size comes in or changes", function()
		local screen, resize = resizable(Vector2.zero) -- just enabled: no size yet
		local button = screen.cards[1].button
		local area = Vector2.new(705, 280)
		resize(area)
		local phone = assert(MapVoteModel.layout(area))
		expect(button.Size.X.Scale * area.X).toBeCloseTo(phone.size, 1)
		resize(Vector2.new(1920, 1022))
		expect(button.Size).toEqual(UDim2.fromScale(0.38, 0.68))
	end)

	it("leaves the result where it is", function()
		local screen, resize = resizable(Vector2.zero)
		resize(Vector2.new(705, 280))
		local before = screen.title.Position
		screen.stamp.Visible = true -- NEXT! is up
		resize(Vector2.new(568, 262))
		expect(screen.title.Position).toEqual(before)
	end)
end)

describe("MapVoteScreen.setPack", function()
	-- A stand-in, as above, on a screen of this size.
	local function on(area: Vector2): any
		local function card(): any
			return { button = Instance.new("TextButton") }
		end
		local screen: any = {
			gui = { AbsoluteSize = area },
			cards = { card(), card() },
			title = Instance.new("TextLabel"),
			clock = Instance.new("Frame"),
			versus = Instance.new("Frame"),
			stamp = Instance.new("Frame"),
			pack = packButton(),
			grow = 0,
			reducedMotion = true,
		}
		screen.stamp.Visible = false
		MapVoteScreen.arrange(screen, area)
		return screen
	end

	it("shows how many packs wait, and lets a press through only while one can be opened", function()
		local screen = on(Vector2.new(705, 280))
		local pack = screen.pack
		expect(pack.holder.Visible).toBe(false)
		MapVoteScreen.setPack(screen, "Open", 120)
		expect(pack.holder.Visible).toBe(true)
		expect(pack.words.Text).toBe("OPEN\nPACK")
		expect(pack.count.Text).toBe("99")
		expect(pack.button.Interactable and pack.art.Interactable).toBe(true)
		MapVoteScreen.setPack(screen, "Saved", 1)
		expect(pack.words.Text).toBe("SAVED IN\nPACKS")
		expect(pack.count.Text).toBe("1")
		expect(pack.button.Interactable or pack.art.Interactable).toBe(false)
		MapVoteScreen.setPack(screen, nil, 0)
		expect(pack.holder.Visible).toBe(false)
	end)

	it("moves the cards aside for the button, and back when no pack waits", function()
		for _, area in { Vector2.new(705, 280), Vector2.new(1024, 718) } do
			local screen = on(area)
			local card = screen.cards[2].button
			local alone = card.Position
			MapVoteScreen.setPack(screen, "Open", 1)
			expect(card.Position.X.Scale).toBeLessThan(alone.X.Scale)
			local holder, spot = screen.pack.holder, MapVoteModel.packSpot(area)
			expect(holder.Position.X.Scale * area.X).toBeCloseTo(spot.x, 1)
			expect(holder.Size.X.Scale * area.X).toBeCloseTo(spot.width, 1)
			MapVoteScreen.setPack(screen, nil, 0)
			expect(card.Position).toEqual(alone)
		end
	end)

	it("leaves the result where it is", function()
		local screen = on(Vector2.new(705, 280))
		local before = screen.cards[2].button.Position
		screen.stamp.Visible = true -- NEXT! is up as the server counts this match's pack
		MapVoteScreen.setPack(screen, "Saved", 1)
		expect(screen.pack.holder.Visible).toBe(false)
		expect(screen.cards[2].button.Position).toEqual(before)
	end)

	it("leads a gamepad from the second card to the button and back, only while it can be pressed", function()
		local screen = on(Vector2.new(1920, 1022))
		local card, button = screen.cards[2].button, screen.pack.button
		expect(card.NextSelectionRight).toBeNil()
		MapVoteScreen.setPack(screen, "Open", 1)
		expect(card.NextSelectionRight).toBe(button)
		expect(button.NextSelectionLeft).toBe(card)
		expect(button.Selectable).toBe(true)
		MapVoteScreen.setPack(screen, "Saved", 1)
		expect(card.NextSelectionRight).toBeNil()
		expect(button.Selectable).toBe(false)
	end)

	it("sways the pack while it can be opened, and holds it still with Reduce Motion", function()
		for _, reduced in { false, true } do
			local screen = on(Vector2.new(705, 280))
			local swaying = false
			screen.reducedMotion = reduced
			screen.pack.sway = {
				Play = function()
					swaying = true
				end,
				Cancel = function()
					swaying = false
				end,
			}
			MapVoteScreen.setPack(screen, "Open", 1)
			expect(swaying).toBe(not reduced)
			MapVoteScreen.setPack(screen, "Saved", 1)
			expect(swaying).toBe(false)
		end
	end)
end)

describe("MapVoteScreen.inkLabel", function()
	it("is dark ink without an outline, for words on a light card", function()
		local parent = Instance.new("Frame")
		local label = MapVoteScreen.inkLabel("Name", parent, 40)
		expect(label.TextColor3).toBe(UiStyle.Colors.Ink)
		expect((label:FindFirstChildOfClass("UIStroke") :: UIStroke).Enabled).toBe(false)
		parent:Destroy()
	end)
end)
