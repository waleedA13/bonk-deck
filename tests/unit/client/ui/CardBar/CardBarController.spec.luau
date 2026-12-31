--!strict
-- When a phone's hand opens by itself (#109, #28). CI has no local player, so a folder stands in for one.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local CardBarController = require(StarterPlayer.StarterPlayerScripts.Client.ui.CardBar.CardBarController)
local CardBarModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.CardBar.CardBarModel)
local CurseAim = require(StarterPlayer.StarterPlayerScripts.Client.ui.CardBar.CurseAim)

local describe, it, expect = JestGlobals.describe, JestGlobals.it, JestGlobals.expect
local beforeEach, afterEach, jest = JestGlobals.beforeEach, JestGlobals.afterEach, JestGlobals.jest

describe("CardBarController on a phone", function()
	local isPhone, newHand = CardBarModel.isPhone, CardBarModel.new
	local player: Folder
	local hand: CardBarModel.Hand -- the one the controller holds

	-- The raised card shows while the hand is open; in the resting deck it doesn't.
	local function open(): boolean
		local lifted = player:FindFirstChild("Lifted", true) :: GuiObject
		return lifted.Visible
	end

	beforeEach(function()
		jest.useFakeTimers();
		(CardBarModel :: any).new = function(...)
			hand = newHand(...)
			return hand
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
		(CardBarModel :: any).isPhone, (CardBarModel :: any).new = isPhone, newHand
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
end)
