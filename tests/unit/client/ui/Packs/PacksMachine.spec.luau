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

-- What a screen shows around the stage's middle, in stage px: half its width, then its top and bottom edge. The stage is
-- fitted into the safe area, so a phone shows a good deal more than the stage.
local SCREENS: { [string]: { half: number, top: number, bottom: number } } = {
	["Galaxy A06"] = { half = 1588, top = -228, bottom = 1167 },
	["568 x 320"] = { half = 1171, top = -239, bottom = 1080 },
	["iPad"] = { half = 960, top = -232, bottom = 1208 },
	["PC, 1920 x 1080"] = { half = 1014, top = -61, bottom = 1080 },
}

describe("the frames of what flies out of the stage", function()
	it("cover the whole screen, or they cut it off", function()
		local machine = PacksMachine.new(Instance.new("Frame"), 1, 2)
		for _, frame in { machine.loose, machine.burst } do
			local size = frame.Size
			for _, screen in SCREENS do
				expect(size.X.Offset / 2 >= screen.half).toBe(true)
				expect(540 - size.Y.Offset / 2 <= screen.top).toBe(true)
				expect(540 + size.Y.Offset / 2 >= screen.bottom).toBe(true)
			end
		end
	end)

	it("draw at the machine's scale all the same, or the strip would change size as it comes off", function()
		local machine = PacksMachine.new(Instance.new("Frame"), 1, 2)
		local function pxPerStud(frame: ViewportFrame): number
			local camera = frame.CurrentCamera :: Camera
			local studs = 2 * camera.CFrame.Position.Z * math.tan(math.rad(camera.FieldOfView / 2))
			return frame.Size.Y.Offset / studs
		end
		for _, frame in { machine.flight, machine.loose, machine.burst } do
			expect(math.abs(pxPerStud(frame) - pxPerStud(machine.view)) < 0.01).toBe(true)
		end
	end)
end)

describe("the pack's frame", function()
	it("stays as big as the stage: a bigger one may draw the pack less sharp", function()
		expect(PacksMachine.new(Instance.new("Frame"), 1, 2).flight.Size).toEqual(UDim2.fromOffset(1920, 1080))
	end)

	it("lets the torn pack go with its strip, or a tablet shows it cut off below the stage", function()
		for _, reducedMotion in { false, true } do -- reduced motion shows no wide frame
			local machine = PacksMachine.new(Instance.new("Frame"), 1, 2)
			local function frameAt(t: number): Instance?
				PacksMachine.draw(
					machine,
					PacksTimeline.sample(PacksTiming.VendMid, t, 0),
					Color3.new(),
					0,
					reducedMotion
				)
				return machine.body.part.Parent
			end
			expect(frameAt(1.8)).toBe(machine.flight)
			expect(frameAt(2.1)).toBe(if reducedMotion then machine.flight else machine.loose)
			expect(frameAt(1.2)).toBe(machine.flight) -- the next pack
		end
	end)
end)

describe("the torn-off strip", function()
	-- where it is on the stage, or nil once it doesn't show
	local function at(rows: { PacksTiming.Row }, t: number): Vector2?
		local machine = PacksMachine.new(Instance.new("Frame"), 1, 2)
		PacksMachine.draw(machine, PacksTimeline.sample(rows, t, 0), Color3.new(), 0, false)
		if not (machine.strip.part.Parent :: ViewportFrame).Visible or machine.strip.part.Transparency == 1 then
			return nil
		end
		local place = machine.strip.part.Position
		return Vector2.new(960 + place.X * 146, 540 - place.Y * 146)
	end

	it("flies up and out by itself, not down with the pack", function()
		for _, name in { "VendMid", "VendBased", "VendGoated" } do
			local rows, off = (PacksTiming :: any)[name] :: { PacksTiming.Row }, 0
			for _, r in rows do
				off = if r.layer == "Strip" then math.max(off, r.t0) else off
			end
			local last = assert(at(rows, off + 0.01), "it shows as it comes off")
			for t = off + 0.05, off + 0.4, 0.05 do
				local now = assert(at(rows, t), "it still shows")
				expect(now.X > last.X and now.Y < last.Y).toBe(true)
				last = now
			end
		end
	end)

	it("flies alone once the pack is gone, even if the frames before were skipped", function()
		local machine = PacksMachine.new(Instance.new("Frame"), 1, 2)
		local poses = PacksTimeline.sample(PacksTiming.VendMid, 2.2, 0)
		expect(poses.PackFly).toBeNil()
		PacksMachine.draw(machine, poses, Color3.new(), 0, false)
		expect(machine.flight.Visible).toBe(false)
		expect(machine.loose.Visible).toBe(true)
		expect(machine.strip.part.Parent).toBe(machine.loose)
	end)

	it("is back on its pack for the next one", function()
		local machine = PacksMachine.new(Instance.new("Frame"), 1, 2)
		PacksMachine.draw(machine, PacksTimeline.sample(PacksTiming.VendMid, 2.2, 0), Color3.new(), 0, false)
		PacksMachine.draw(machine, PacksTimeline.sample(PacksTiming.VendMid, 1.2, 0), Color3.new(), 0, false)
		expect(machine.loose.Visible).toBe(false)
		expect(machine.strip.part.Parent).toBe(machine.flight)
	end)

	it("comes off without a jump", function()
		for _, name in { "VendMid", "VendBased", "VendGoated" } do
			local rows, off = (PacksTiming :: any)[name] :: { PacksTiming.Row }, 0
			for _, r in rows do
				off = if r.layer == "Strip" then math.max(off, r.t0) else off
			end
			local before = assert(at(rows, off - 1e-3), "still on")
			local after = assert(at(rows, off + 1e-3), "just off")
			expect((before - after).Magnitude < 30).toBe(true)
		end
	end)

	it("has left every screen before it stops being drawn", function()
		for _, name in { "VendMid", "VendBased", "VendGoated" } do
			local rows, over = (PacksTiming :: any)[name] :: { PacksTiming.Row }, 0
			for _, r in rows do
				over = if r.layer == "Strip" then math.max(over, r.t1) else over
			end
			local last = assert(at(rows, over - 1e-3), "it shows to the end")
			for _, screen in SCREENS do
				-- 310 px: half its length, at its largest
				expect(last.X - 310 > 960 + screen.half or last.Y + 310 < screen.top).toBe(true)
			end
		end
	end)
end)
