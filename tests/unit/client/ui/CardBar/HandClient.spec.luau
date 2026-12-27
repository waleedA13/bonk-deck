--!strict
-- Spec for src/client/ui/CardBar/HandClient.luau: the switch (#105) and whose body counts as alive (#109). The
-- remotes and the bar need a real client; that part is checked in Studio.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local HandClient = require(StarterPlayer.StarterPlayerScripts.Client.ui.CardBar.HandClient)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("HandClient.start", function()
	it("builds nothing while hands are off", function()
		-- the specs run on a server, which has no LocalPlayer, so building the bar would throw
		expect(function()
			HandClient.start(false)
		end).never.toThrow()
	end)
end)

describe("HandClient.alive", function()
	local function body(health: number): Model
		local model = Instance.new("Model")
		local humanoid = Instance.new("Humanoid")
		humanoid.Health = health
		humanoid.Parent = model
		return model
	end

	it("is true for a body with health left, also while an older one leaves", function()
		expect(HandClient.alive(body(100), nil)).toBe(true)
		expect(HandClient.alive(body(100), body(100))).toBe(true)
	end)

	it("is false with no body, an empty one or no health", function()
		expect(HandClient.alive(nil, nil)).toBe(false)
		expect(HandClient.alive(Instance.new("Model"), nil)).toBe(false)
		expect(HandClient.alive(body(0), nil)).toBe(false)
	end)

	it("is false, not an error, for the last round's body while it leaves", function()
		local old = body(100)
		expect(HandClient.alive(old, old)).toBe(false)
	end)
end)
