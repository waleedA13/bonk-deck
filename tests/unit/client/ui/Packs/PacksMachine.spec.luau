--!strict
-- The 3D vending machine (#111): the torn pack has to be ready before the first pack tears.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Packs = StarterPlayer.StarterPlayerScripts.Client.ui.Packs
local PacksArt = require(Packs.PacksArt)
local PacksMachine = require(Packs.PacksMachine)
local PacksTimeline = require(Packs.PacksTimeline)
local PacksTiming = require(Packs.PacksTiming)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("PacksMachine.new", function()
	it("draws the torn pack's meshes with the machine, since a mesh loads only once it is drawn", function()
		local machine = PacksMachine.new(Instance.new("Frame"), 1, 2)
		local drawn: { [string]: boolean } = {}
		for _, part in machine.view:GetChildren() do
			local mesh = part:FindFirstChildOfClass("SpecialMesh")
			if mesh and (part :: Part).Transparency == 0 then
				drawn[mesh.MeshId] = true
			end
		end
		expect(drawn[PacksArt.PackBody.mesh]).toBe(true)
		expect(drawn[PacksArt.PackStrip.mesh]).toBe(true)
	end)

	it("moves them with the machine while it slides away", function()
		local machine = PacksMachine.new(Instance.new("Frame"), 1, 2)
		local rows = PacksTiming.VendMid
		local function offsets(t: number): { CFrame }
			PacksMachine.draw(machine, PacksTimeline.sample(rows, t, 0), Color3.new(), 0, false)
			local cabinet = machine.pieces.Cabinet.part.CFrame
			local found = {}
			for _, part in machine.view:GetChildren() do
				if part.Name == "Spare" then
					table.insert(found, cabinet:ToObjectSpace((part :: Part).CFrame))
				end
			end
			return found
		end
		local still, leaving = offsets(0.02), offsets(1.2)
		expect(#still).toBe(2)
		for i, offset in still do
			-- the machine shrinks a little on its way out
			expect((offset.Position - leaving[i].Position).Magnitude < 0.4).toBe(true)
		end
	end)
end)

describe("the machine's place", function()
	it("leaves room under its front foot, or its own frame cuts the foot off", function()
		local machine = PacksMachine.new(Instance.new("Frame"), 1, 2)
		PacksMachine.draw(machine, PacksTimeline.sample(PacksTiming.Idle, 0, 0), Color3.new(), 0, false)
		local cabinet = machine.pieces.Cabinet
		local toMachine = cabinet.part.CFrame * CFrame.Angles(0, -math.pi, 0) * CFrame.new(-cabinet.at)
		local foot = toMachine * Vector3.new(-1.66, 0, 1.08) -- its lowest corner, from tools/blender/packs/layout.py
		local camera = machine.view.CurrentCamera :: Camera
		local away = camera.CFrame.Position.Z - foot.Z
		local low = 540 - 540 * foot.Y / (away * math.tan(math.rad(camera.FieldOfView / 2)))
		expect(low > 900 and low < 1080 - 24).toBe(true)
	end)
end)

describe("PacksMachine.TRAY", function()
	it("is where the pack's flight starts, so it still ends in the middle of the screen", function()
		for _, name in { "VendMid", "VendBased", "VendGoated" } do
			local fly = PacksTimeline.sample((PacksTiming :: any)[name], 1.3, 0).PackFly
			local at = PacksMachine.TRAY + Vector2.new(fly.x, fly.y)
			expect((at - Vector2.new(960, 560)).Magnitude < 3).toBe(true)
		end
	end)
end)

describe("PacksMachine.draw", function()
	it("squashes the pack when the light changes colour, but not with reduced motion", function()
		local machine = PacksMachine.new(Instance.new("Frame"), 1, 2)
		local poses = PacksTimeline.sample(PacksTiming.VendGoated, 2.31, 0)
		local function shape(reducedMotion: boolean): number
			PacksMachine.draw(machine, poses, Color3.new(), 0, reducedMotion)
			local size = machine.body.mesh.Scale
			return size.X / size.Y
		end
		expect(shape(false) > 1.5).toBe(true)
		expect(math.abs(shape(true) - 1) < 1e-3).toBe(true)
	end)

	it("throws the torn-off strip away, but with reduced motion it is just gone", function()
		local machine = PacksMachine.new(Instance.new("Frame"), 1, 2)
		-- the strip's and the torn pack's transparency at `t`: it tears from 1.26 s and comes off at 1.88 s
		local function seen(t: number, reducedMotion: boolean): { number }
			PacksMachine.draw(machine, PacksTimeline.sample(PacksTiming.VendMid, t, 0), Color3.new(), 0, reducedMotion)
			return { machine.strip.part.Transparency, machine.body.part.Transparency }
		end
		expect(seen(1.7, true)).toEqual({ 0, 0 })
		expect(seen(2, false)).toEqual({ 0, 0 })
		expect(seen(2, true)).toEqual({ 1, 0 })
	end)
end)
