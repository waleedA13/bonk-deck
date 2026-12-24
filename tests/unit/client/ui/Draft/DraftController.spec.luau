--!strict
-- Leaving the match from the menu (#135) takes the open draft and the hand off the draft screen. The controller's
-- wiring needs a real client (LocalPlayer, RenderStepped), so that part is a Studio check.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Draft = StarterPlayer.StarterPlayerScripts.Client.ui.Draft
local DraftController = require(Draft.DraftController)
local DraftModel = require(Draft.DraftModel)
local DraftScreen = require(Draft.DraftScreen)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local beforeEach = JestGlobals.beforeEach
local afterEach = JestGlobals.afterEach

describe("DraftController.dropCards", function()
	local folder: Folder
	local screen: DraftScreen.Screen
	local owned: { [string]: number }

	beforeEach(function()
		folder = Instance.new("Folder")
		folder.Parent = ReplicatedStorage
		screen = DraftScreen.new(folder, function() end, true)
		owned = { SpamClicker = 2 }
		DraftScreen.setHand(screen, owned)
		local draft = DraftModel.new({ offers = { "TripleJump", "GlassCannon", "ThiccSkin" }, picks = 1, endsAt = 100 })
		DraftScreen.show(screen, assert(draft, "the offers are valid"), owned)
	end)

	afterEach(function()
		folder:Destroy()
	end)

	it("closes the open draft, so PLAY before its timer ends doesn't bring back cards the server won't take", function()
		expect(screen.draft ~= nil).toBe(true)
		DraftController.dropCards(screen, owned)
		expect(screen.draft == nil).toBe(true)
		expect(screen.gui.Enabled).toBe(false)
		expect(#screen.slots).toBe(0)
	end)

	it("empties the hand, so the next draft doesn't show cards from before you left", function()
		expect(#screen.hand:GetChildren()).toBe(2)
		DraftController.dropCards(screen, owned)
		expect(next(owned) == nil).toBe(true)
		expect(#screen.hand:GetChildren()).toBe(0)
	end)
end)
