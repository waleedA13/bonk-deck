--!strict
-- What the kill feed draws for a weapon. How it looks is checked by eye in Studio on PC and in the phone emulator.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local KillFeed = require(StarterPlayer.StarterPlayerScripts.Client.ui.KillFeed.KillFeed)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local beforeEach = JestGlobals.beforeEach
local afterEach = JestGlobals.afterEach

local holder: Folder

beforeEach(function()
	holder = Instance.new("Folder")
end)

afterEach(function()
	holder:Destroy()
end)

describe("KillFeed.icon", function()
	it("shows the gun's real model, and no badge behind it", function()
		KillFeed.icon(holder, "StarterPistol")
		local picture = holder:FindFirstChild("Picture", true) :: Instance
		expect(picture.ClassName).toBe("ViewportFrame")
		expect(picture:FindFirstChild("Mesh", true)).never.toBeNil()
		expect(holder:FindFirstChild("Body", true)).toBeNil()
	end)

	it("keeps the launcher's uploaded picture", function()
		KillFeed.icon(holder, "FoodLauncher")
		expect((holder:FindFirstChild("Picture", true) :: Instance).ClassName).toBe("ImageLabel")
	end)

	it("keeps a badge for the storm and for a gun without a model", function()
		for _, kind in { "Storm", "Generic" } do
			KillFeed.icon(holder, kind)
			local icon = holder:FindFirstChild(`Icon{kind}`) :: Instance
			expect(icon:FindFirstChild("Body")).never.toBeNil()
			expect(icon:FindFirstChild("Picture")).toBeNil()
		end
	end)
end)
