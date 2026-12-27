--!strict
-- The onboarding funnel's steps and their order rule (#21). Ported from ragdoll-meme-party's OnboardingSteps (#86).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local FunnelSteps = require(ServerScriptService.Server.Data.FunnelSteps)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local function numbers(entries: { FunnelSteps.Entry }): { number }
	local out = {}
	for _, entry in entries do
		table.insert(out, entry.step)
	end
	return out
end

describe("FunnelSteps", function()
	it("lists the seven steps in order, numbered from 1, with their dashboard names", function()
		local expected = {
			{ id = "Joined", name = "Joined" },
			{ id = "PressedPlay", name = "Pressed PLAY" },
			{ id = "FirstMatchStarted", name = "First match started" },
			{ id = "FirstShot", name = "First shot" },
			{ id = "FirstRoundFinished", name = "First round finished" },
			{ id = "FirstMatchFinished", name = "First match finished" },
			{ id = "SecondMatchStarted", name = "Second match started" },
		}
		expect(#FunnelSteps.Steps).toBe(#expected)
		for i, step in expected do
			expect(FunnelSteps.Steps[i].id).toBe(step.id)
			expect(FunnelSteps.Steps[i].name).toBe(step.name)
			expect(FunnelSteps.stepOf(step.id :: FunnelSteps.StepId)).toBe(i)
		end
	end)

	it("logs Joined as step 1 with its name", function()
		local due = FunnelSteps.reach(FunnelSteps.new(), "Joined")
		expect(#due).toBe(1)
		expect(due[1].step).toBe(1)
		expect(due[1].name).toBe("Joined")
	end)

	it("never logs a step twice", function()
		local progress = FunnelSteps.new()
		FunnelSteps.reach(progress, "Joined")
		expect(numbers(FunnelSteps.reach(progress, "Joined"))).toEqual({})
		expect(numbers(FunnelSteps.reach(progress, "PressedPlay"))).toEqual({ 2 })
		expect(numbers(FunnelSteps.reach(progress, "PressedPlay"))).toEqual({})
	end)

	it("holds a step reached early until the steps before it are logged, then logs them in order", function()
		local progress = FunnelSteps.new()
		FunnelSteps.reach(progress, "Joined")
		FunnelSteps.reach(progress, "PressedPlay")
		FunnelSteps.reach(progress, "FirstMatchStarted")
		-- Knocked out by the storm before ever firing: logging step 5 now would mark step 4 done on the dashboard.
		expect(numbers(FunnelSteps.reach(progress, "FirstRoundFinished"))).toEqual({})
		expect(numbers(FunnelSteps.reach(progress, "FirstShot"))).toEqual({ 4, 5 })
	end)

	it("logs every step once, in order, however they arrive", function()
		local progress = FunnelSteps.new()
		local logged: { number } = {}
		for _, id in
			{
				"SecondMatchStarted",
				"FirstRoundFinished",
				"Joined",
				"FirstMatchFinished",
				"FirstMatchStarted",
				"PressedPlay",
			}
		do
			for _, n in numbers(FunnelSteps.reach(progress, id :: FunnelSteps.StepId)) do
				table.insert(logged, n)
			end
		end
		expect(logged).toEqual({ 1, 2, 3 })
		for _, n in numbers(FunnelSteps.reach(progress, "FirstShot")) do
			table.insert(logged, n)
		end
		expect(logged).toEqual({ 1, 2, 3, 4, 5, 6, 7 })
	end)

	it("says whether a step was reached, logged yet or not", function()
		local progress = FunnelSteps.new()
		expect(FunnelSteps.hasReached(progress, "FirstShot")).toBe(false)
		FunnelSteps.reach(progress, "FirstShot")
		expect(FunnelSteps.hasReached(progress, "FirstShot")).toBe(true)
	end)

	it("ignores an unknown step id", function()
		local progress = FunnelSteps.new()
		expect(numbers(FunnelSteps.reach(progress, "Bogus" :: any))).toEqual({})
		expect(numbers(FunnelSteps.reach(progress, "Joined"))).toEqual({ 1 })
	end)
end)
