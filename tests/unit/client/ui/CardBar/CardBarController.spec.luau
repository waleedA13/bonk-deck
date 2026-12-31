--!strict
-- When a phone's hand opens by itself (#109, #28). CI has no local player, so a folder stands in for one.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local CardBarController = require(StarterPlayer.StarterPlayerScripts.Client.ui.CardBar.CardBarController)
local CardBarModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.CardBar.CardBarModel)

local describe, it, expect = JestGlobals.describe, JestGlobals.it, JestGlobals.expect
local beforeEach, afterEach = JestGlobals.beforeEach, JestGlobals.afterEach

describe("CardBarController on a phone", function()
	local isPhone, openSeconds = CardBarModel.isPhone, CardBarModel.OPEN_SECONDS
	local player: Folder

	-- The raised card shows while the hand is open; in the resting deck it doesn't.
	local function open(): boolean
		local lifted = player:FindFirstChild("Lifted", true) :: GuiObject
		return lifted.Visible
	end

	beforeEach(function()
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
		(CardBarModel :: any).isPhone, (CardBarModel :: any).OPEN_SECONDS = isPhone, openSeconds
		player:Destroy()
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
		(CardBarModel :: any).OPEN_SECONDS = 0.1
		CardBarController.setBlocked("NotSpawned")
		CardBarController.setHand({ "ThiccSkin", "Zoomies" }, nil)
		CardBarController.setBlocked(nil)
		expect(open()).toBe(true)
		task.wait(0.4)
		expect(open()).toBe(false)
		CardBarController.setBlocked("NotAlive")
		expect(open()).toBe(false)
	end)
end)
