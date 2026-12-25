--!strict
-- Melon Head (#115): the drawn head follows the server's `HeadScale` model attribute (#114).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local MelonHead = require(StarterPlayer.StarterPlayerScripts.Client.vfx.MelonHead)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterEach = JestGlobals.afterEach

describe("MelonHead.scaleOf", function()
	it("uses the server's scale as it is between 1 and the server's cap", function()
		expect(MelonHead.scaleOf(1)).toBe(1)
		expect(MelonHead.scaleOf(1.5)).toBe(1.5)
		expect(MelonHead.scaleOf(MelonHead.MAX_SCALE)).toBe(MelonHead.MAX_SCALE)
	end)

	it("clamps to 1..MAX_SCALE, the same range as the server's head zone", function()
		expect(MelonHead.MAX_SCALE).toBe(2) -- CombatConfig.MaxHeadScale (#114); update both together
		expect(MelonHead.scaleOf(5)).toBe(2)
		expect(MelonHead.scaleOf(0.3)).toBe(1)
	end)

	it("treats a missing or broken attribute as a normal head", function()
		expect(MelonHead.scaleOf(nil)).toBe(1)
		expect(MelonHead.scaleOf(0 / 0)).toBe(1)
		expect(MelonHead.scaleOf(math.huge)).toBe(1)
		expect(MelonHead.scaleOf("2")).toBe(1)
	end)
end)

describe("MelonHead on a bot", function()
	local made: { Instance } = {}

	afterEach(function()
		MelonHead.stop()
		for _, thing in made do
			thing:Destroy()
		end
		table.clear(made)
	end)

	it(
		"resizes the head and its hat from the neck, even when the head arrives late, and goes back to normal",
		function()
			local bots = workspace:FindFirstChild("Bots")
			if bots == nil then
				local folder = Instance.new("Folder")
				folder.Name = "Bots"
				folder.Parent = workspace
				table.insert(made, folder)
				bots = folder
			end
			MelonHead.start()
			local model = Instance.new("Model")
			model:SetAttribute("HeadScale", 2)
			local hat = Instance.new("Accessory")
			local handle = Instance.new("Part")
			handle.Name = "Handle"
			handle.Size = Vector3.new(1, 0.5, 1)
			local hatPoint = Instance.new("Attachment")
			hatPoint.Name = "HatAttachment"
			hatPoint.Parent = handle
			handle.Parent = hat
			hat.Parent = model
			model.Parent = bots
			table.insert(made, model)
			task.wait(0.1)
			local head = Instance.new("Part")
			head.Name = "Head"
			head.Anchored = true
			head.Size = Vector3.new(1.2, 1.2, 1.2)
			local neck = Instance.new("Attachment")
			neck.Name = "NeckRigAttachment"
			neck.Position = Vector3.new(0, -0.6, 0)
			neck.Parent = head
			hatPoint:Clone().Parent = head
			head.Parent = model
			task.wait(0.5)
			expect(head.Size:FuzzyEq(Vector3.new(2.4, 2.4, 2.4), 0.001)).toBe(true)
			expect(neck.Position:FuzzyEq(Vector3.new(0, -1.2, 0), 0.001)).toBe(true)
			expect(handle.Size:FuzzyEq(Vector3.new(2, 1, 2), 0.001)).toBe(true)
			-- Streamed out and back in at its normal size: big again, and never grown twice.
			local again = head:Clone()
			again.Size = Vector3.new(1.2, 1.2, 1.2)
			head.Parent = nil
			again.Parent = model
			task.wait(0.1)
			expect(again.Size:FuzzyEq(Vector3.new(2.4, 2.4, 2.4), 0.001)).toBe(true)
			expect(handle.Size:FuzzyEq(Vector3.new(2, 1, 2), 0.001)).toBe(true)
			again.Parent = nil
			again.Parent = model
			task.wait(0.1)
			expect(again.Size:FuzzyEq(Vector3.new(2.4, 2.4, 2.4), 0.001)).toBe(true)
			again.Parent = nil
			head.Parent = model
			task.wait(0.1)
			model:SetAttribute("HeadScale", 1)
			task.wait(0.5)
			expect(head.Size:FuzzyEq(Vector3.new(1.2, 1.2, 1.2), 0.001)).toBe(true)
			expect(neck.Position:FuzzyEq(Vector3.new(0, -0.6, 0), 0.001)).toBe(true)
			expect(handle.Size:FuzzyEq(Vector3.new(1, 0.5, 1), 0.001)).toBe(true)
		end
	)
end)
