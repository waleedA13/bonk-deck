--!strict
-- When a phone's hand opens by itself, and what a press on it sounds like (#109, #28). CI has no local player, so a
-- folder stands in for one, and the sounds are stand-ins too.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local describe, it, expect = JestGlobals.describe, JestGlobals.it, JestGlobals.expect
local beforeEach, afterEach, jest = JestGlobals.beforeEach, JestGlobals.afterEach, JestGlobals.jest

local Client = StarterPlayer.StarterPlayerScripts.Client
jest.mock(Client.sfx.Sfx, function()
	return { play = jest.fn() }
end)

local play = (require(Client.sfx.Sfx) :: any).play
local CardBar = require(Client.ui.CardBar.CardBar)
local CardBarController = require(Client.ui.CardBar.CardBarController)
local CardBarModel = require(Client.ui.CardBar.CardBarModel)
local CurseAim = require(Client.ui.CardBar.CurseAim)
local CurseMark = require(Client.ui.CardBar.CurseMark)

describe("CardBarController on a phone", function()
	local isPhone, newHand, newBar, aimed = CardBarModel.isPhone, CardBarModel.new, CardBar.new, CurseMark.aimed
	local player: Folder
	local hand: CardBarModel.Hand -- the one the controller holds
	local bar: CardBar.Bar

	-- The raised card shows while the hand is open; in the resting deck it doesn't.
	local function open(): boolean
		local lifted = player:FindFirstChild("Lifted", true) :: GuiObject
		return lifted.Visible
	end

	beforeEach(function()
		jest.useFakeTimers()
		play.mockClear();
		(CardBarModel :: any).new = function(...)
			hand = newHand(...)
			return hand
		end
		(CardBar :: any).new = function(...)
			bar = newBar(...)
			return bar
		end
		(CurseMark :: any).aimed = function() -- nobody under the crosshair
			return nil
		end
		(CardBarModel :: any).isPhone = function() -- a test's window can have any size
			return true
		end
		player = Instance.new("Folder")
		for _, name in { "PlayerGui", "PlayerScripts" } do
			local child = Instance.new("Folder")
			child.Name = name
			child.Parent = player
		end
		CardBarController.start(player)
	end)

	afterEach(function()
		CardBarController.stop();
		(CardBarModel :: any).isPhone, (CardBarModel :: any).new = isPhone, newHand;
		(CardBar :: any).new, (CurseMark :: any).aimed = newBar, aimed
		player:Destroy()
		jest.useRealTimers()
	end)

	it("opens as the round starts for you, so you see that you can play a card now", function()
		CardBarController.setBlocked("NotInRound")
		CardBarController.setHand({ "ThiccSkin", "Zoomies" }, nil)
		expect(open()).toBe(false)
		CardBarController.setBlocked("NotSpawned") -- the round runs, your body isn't there yet
		expect(open()).toBe(false)
		CardBarController.setBlocked(nil)
		expect(open()).toBe(true)
	end)

	it("folds again by itself, and stays folded when you are out", function()
		CardBarController.setBlocked("NotSpawned")
		CardBarController.setHand({ "ThiccSkin", "Zoomies" }, nil)
		CardBarController.setBlocked(nil)
		jest.advanceTimersByTime(1000 * CardBarModel.OPEN_SECONDS - 100)
		expect(open()).toBe(true)
		jest.advanceTimersByTime(200)
		expect(open()).toBe(false)
		CardBarController.setBlocked("NotAlive")
		expect(open()).toBe(false)
	end)

	it("plays no card with a tap that came to open the deck as the round opened it", function()
		CardBarController.setBlocked("NotSpawned")
		CardBarController.setHand({ "ThiccSkin", "Zoomies" }, nil)
		CardBarController.setBlocked(nil) -- the raised card is under the finger now
		local function tap(): string?
			return CurseAim.press(hand, function()
				return nil
			end, os.clock()).id
		end
		jest.advanceTimersByTime(100)
		expect(tap()).toBeNil()
		jest.advanceTimersByTime(1000 * CurseAim.AGAIN)
		expect(tap()).toBe("ThiccSkin")
	end)

	-- What was heard since the last time.
	local function heard(): { string }
		local names = {}
		for _, call in play.mock.calls do
			table.insert(names, call[1])
		end
		play.mockClear()
		return names
	end

	-- A press on the raised card, through the action its key and its tap share.
	local function use()
		jest.useRealTimers() -- the action answers a frame later
		player.Parent = ReplicatedStorage
		local binding = Instance.new("InputBinding")
		binding.Type = Enum.InputBindingType.Scriptable
		binding.Parent = (player :: any).PlayerScripts.Cards.Use
		binding:Fire(true)
		binding:Fire(false)
		task.wait()
		binding:Destroy()
	end

	it("clicks for a tap that opens the deck and for one that switches cards", function()
		CardBarController.setHand({ "ThiccSkin", "Zoomies" }, nil)
		bar.onTap(2)
		expect(open()).toBe(true)
		expect(hand.selected).toBe(1)
		expect(heard()).toEqual({ "MenuPress" })
		bar.onTap(2)
		expect(hand.selected).toBe(2)
		expect(heard()).toEqual({ "MenuPress" })
	end)

	it("clicks when the raised card opens the deck or readies a Curse, but a played card has its own sound", function()
		local sent = {}
		CardBarController.setSender(function(cardId: string)
			table.insert(sent, cardId)
		end)
		CardBarController.setHand({ "ButterFingers" }, nil)
		use()
		expect(hand.armed).toBe(false)
		expect(heard()).toEqual({ "MenuPress" })
		use()
		expect(hand.armed).toBe(true)
		expect(heard()).toEqual({ "MenuPress" })
		CardBarController.setHand({ "Zoomies" }, nil)
		use()
		expect(sent).toEqual({ "Zoomies" })
		expect(heard()).toEqual({})
	end)

	it("sounds the refusal when a press can't play the card", function()
		CardBarController.setHand({ "ButterFingers" }, nil)
		use() -- opens
		use() -- readies
		heard()
		use() -- at nobody
		expect(heard()).toEqual({ "Refused" })
		CardBarController.setBlocked("NotInRound")
		use()
		expect(heard()).toEqual({ "Refused" })
	end)

	it("sounds the refusal when the server gives the card back", function()
		CardBarController.setHand({ "Zoomies" }, nil)
		use() -- opens
		use() -- plays
		heard()
		CardBarController.setHand({ "Zoomies" }, nil)
		CardBarController.giveBack("Zoomies", "AddsNothing")
		expect(heard()).toEqual({ "Refused" })
	end)

	it("keeps a late refusal quiet once another screen covers the hand", function()
		CardBarController.setHand({ "Zoomies" }, nil)
		use() -- opens
		use() -- plays
		heard()
		local awards = Instance.new("ScreenGui")
		awards.Name = "Awards"
		awards.Parent = (player :: any).PlayerGui
		CardBarController.setHand({ "Zoomies" }, nil)
		CardBarController.giveBack("Zoomies", "NotInRound")
		expect(heard()).toEqual({})
	end)
end)
