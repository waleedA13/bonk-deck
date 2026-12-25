--!strict
-- The dodge's "lean and squash" pose over time (#18, capped in #158): lean into the dash and squash on push-off,
-- stretch mid-dash, settle back to normal, all inside about a third of a second, with the head kept inside the
-- server's head zone (#114) the whole way. And the tilt of your own view, which starts on the press.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local DodgeLean = require(StarterPlayer.StarterPlayerScripts.Client.Animation.DodgeLean)
local CombatConfig = require(ServerScriptService.Server.Combat.CombatConfig)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

-- Default R15 block rig at scale 1 (tools/anim/rig.py): the Root joint's pivot (LowerTorso) is 1.0 below the
-- HumanoidRootPart's centre (3.1924 to 2.1924 above the ground) and the Head centre 1.6738 above it (4.8662).
local ROOT_PIVOT_BELOW = 1.0
local HEAD_ABOVE = 1.6738

-- How far the head centre has moved from rest `t` seconds into a dodge, sideways and up, on an `arm` from the pivot.
local function headMoved(t: number, arm: number): (number, number)
	local degrees, lift = DodgeLean.pose(t)
	local angle = math.rad(degrees)
	return arm * math.sin(angle), arm * math.cos(angle) - arm + lift
end

describe("DodgeLean.pose", function()
	it("starts and ends at rest", function()
		local lean, lift = DodgeLean.pose(0)
		expect(lean).toBe(0)
		expect(lift).toBe(0)
		lean, lift = DodgeLean.pose(DodgeLean.Seconds)
		expect(lean).toBe(0)
		expect(lift).toBe(0)
		lean, lift = DodgeLean.pose(5)
		expect(lean).toBe(0)
		expect(lift).toBe(0)
		lean, lift = DodgeLean.pose(-1)
		expect(lean).toBe(0)
		expect(lift).toBe(0)
	end)

	it("leans fully and squashes down on push-off, then stretches up mid-dash", function()
		local lean, lift = DodgeLean.pose(DodgeLean.PushSeconds)
		expect(lean).toBe(DodgeLean.LeanDegrees)
		expect(lift).toBe(DodgeLean.Squash)
		expect(lift).toBeLessThan(0)
		local _, stretch = DodgeLean.pose(DodgeLean.HoldUntil)
		expect(stretch).toBeCloseTo(DodgeLean.Stretch, 6)
		expect(stretch).toBeGreaterThan(0)
	end)

	it("never leans past the maximum and finishes within the dash's i-frames plus a short settle", function()
		for t = 0, DodgeLean.Seconds, 0.01 do
			local lean = DodgeLean.pose(t)
			expect(lean).toBeGreaterThanOrEqual(0)
			expect(lean).toBeLessThanOrEqual(DodgeLean.LeanDegrees)
		end
		expect(DodgeLean.Seconds).toBeLessThanOrEqual(0.4)
	end)

	it("caps the lean at 12 degrees and the squash at about 0.15 studs, with the stretch scaled to match", function()
		expect(DodgeLean.LeanDegrees).toBeLessThanOrEqual(12)
		expect(math.abs(DodgeLean.Squash)).toBeLessThanOrEqual(0.15)
		-- the stretch keeps #18's stretch-to-squash ratio (0.12 to 0.25)
		expect(DodgeLean.Stretch / math.abs(DodgeLean.Squash)).toBeCloseTo(0.12 / 0.25, 2)
	end)

	it("keeps the head centre inside the server's head zone at every moment of the dodge", function()
		-- The lean turns the body about the Root joint's pivot. Measured on the default R15 block rig
		-- (tools/anim/rig.py PIVOTS and CENTRES): the pivot sits 1.0 below the HumanoidRootPart's centre and the
		-- Head centre 1.6738 above it, so the head swings on a 2.6738 stud arm.
		local arm = ROOT_PIVOT_BELOW + HEAD_ABOVE
		local most, mostFromZone = 0, 0
		for t = 0, DodgeLean.Seconds, 0.005 do
			local sideways, upward = headMoved(t, arm)
			local moved = math.sqrt(sideways * sideways + upward * upward)
			-- the zone's centre is HeadOffset above the root; the rest head sits a little above it
			local above = HEAD_ABOVE - CombatConfig.HeadOffset + upward
			local fromZone = math.sqrt(sideways * sideways + above * above)
			most, mostFromZone = math.max(most, moved), math.max(mostFromZone, fromZone)
			expect(moved).toBeLessThan(CombatConfig.HeadRadius)
			expect(fromZone).toBeLessThan(CombatConfig.HeadRadius)
		end
		-- The worst moment is the end of push-off (full 12 degree lean on the full 0.15 squash): the head moves
		-- 0.594 studs from rest, 0.586 from the zone's centre. That leaves about 0.006 studs of the 0.6 radius, so a
		-- clip playing on top (each may move the head up to AnimationRules.MaxHeadOffset, 0.2) can carry the
		-- visible head out of the zone for that instant. Not failed here: the lean and the squash were picked by the
		-- person (#158).
		local sideways, upward = headMoved(DodgeLean.PushSeconds, arm)
		expect(math.sqrt(sideways * sideways + upward * upward)).toBeCloseTo(0.5937, 3)
		expect(most).toBeCloseTo(0.5937, 3)
		expect(mostFromZone).toBeCloseTo(0.5858, 3)
	end)
end)

describe("DodgeLean.tilt", function()
	-- An unturned camera: it looks along -Z with +X on its right.
	local function tilt(t: number, direction: Vector3, scoped: number): number
		return DodgeLean.tilt(t, Vector3.xAxis, direction, scoped)
	end
	local RIGHT: Vector3 = Vector3.xAxis

	it("leans your view toward the dash, as far as the dash goes sideways", function()
		-- Degrees about the view's axis: negative turns it clockwise, so your head goes down on the right.
		expect(tilt(0.07, RIGHT, 0)).toBeCloseTo(-4, 6)
		expect(tilt(0.07, -RIGHT, 0)).toBeCloseTo(4, 6)
		expect(tilt(0.07, Vector3.new(0.6, 0, -0.8), 0)).toBeCloseTo(-2.4, 5)
	end)

	it("stays level on a dash straight ahead or back, whichever way you face", function()
		-- Turned cameras leave a rounding error in the sideways part, so its sign alone must never count.
		for heading = 0, 355, 5 do
			for _, pitch in { -60, 0, 60 } do
				local camera = CFrame.Angles(0, math.rad(heading), 0) * CFrame.Angles(math.rad(pitch), 0, 0)
				local look = camera.LookVector
				local ahead = Vector3.new(look.X, 0, look.Z).Unit
				for _, direction in { ahead, -ahead } do
					expect(math.abs(DodgeLean.tilt(0.07, camera.RightVector, direction, 0))).toBeLessThan(0.001)
				end
			end
		end
	end)

	it("gives way to the scope, so a scoped aim stays level", function()
		expect(tilt(0.07, RIGHT, 1)).toBeCloseTo(0, 6)
		expect(tilt(0.07, RIGHT, 0.75)).toBeCloseTo(-1, 6)
	end)

	it("is level on the press and again from 0.28 s on", function()
		for _, t in { -1, 0, 0.28, 0.4, 5 } do
			expect(tilt(t, RIGHT, 0)).toBeCloseTo(0, 6)
		end
	end)

	it("eases back the whole way from its peak, with no hold and no jump", function()
		local before = math.abs(tilt(0.07, RIGHT, 0))
		for t = 0.08, 0.28, 0.01 do
			local now = math.abs(tilt(t, RIGHT, 0))
			expect(now).toBeLessThan(before)
			expect(before - now).toBeLessThan(0.7)
			before = now
		end
	end)
end)

-- A joint stand-in: the step only reads and writes Transform.
local function newLean(): (DodgeLean.Lean, { Transform: CFrame }, Model, Folder)
	local folder = Instance.new("Folder")
	local character = Instance.new("Model")
	character.Parent = folder
	local joint = { Transform = CFrame.new() }
	local lean: DodgeLean.Lean = {
		character = character,
		joint = joint,
		animator = nil,
		started = 0,
		axis = Vector3.zAxis,
		base = nil,
		written = nil,
	}
	return lean, joint, character, folder
end

describe("DodgeLean.step", function()
	it("draws the pose on the Root joint while the lean plays", function()
		local lean, joint, _, folder = newLean()
		expect(DodgeLean.step(lean, DodgeLean.PushSeconds)).toBe(true)
		local degrees, lift = DodgeLean.pose(DodgeLean.PushSeconds)
		local expected = CFrame.new(0, lift, 0) * CFrame.fromAxisAngle(Vector3.zAxis, math.rad(degrees))
		expect(joint.Transform.Position.Y).toBeCloseTo(expected.Position.Y, 6)
		expect(joint.Transform.UpVector:Dot(expected.UpVector)).toBeCloseTo(1, 6)
		folder:Destroy()
	end)

	it("puts the animation's pose back each frame before drawing on it again", function()
		local lean, joint, _, folder = newLean()
		DodgeLean.step(lean, 0.03)
		DodgeLean.step(lean, 0.04)
		local degrees = DodgeLean.pose(0.04)
		-- built on the clean base, not on last frame's lean
		expect(math.deg(math.acos(math.clamp(joint.Transform.UpVector.Y, -1, 1)))).toBeCloseTo(degrees, 3)
		folder:Destroy()
	end)

	it("restores the base and stops when the lean is over", function()
		local lean, joint, _, folder = newLean()
		DodgeLean.step(lean, 0.1)
		expect(DodgeLean.step(lean, DodgeLean.Seconds)).toBe(false)
		expect(joint.Transform == CFrame.new()).toBe(true)
		folder:Destroy()
	end)

	it("stops at once and puts the base back when the character is ragdolled mid-lean", function()
		-- Ragdoll.knockOut keeps the Root joint enabled, so a lean still drawing would bend the ragdoll for 0.3 s.
		local lean, joint, character, folder = newLean()
		expect(DodgeLean.step(lean, 0.03)).toBe(true)
		expect(joint.Transform == CFrame.new()).toBe(false)
		character:SetAttribute("Ragdolled", true)
		expect(DodgeLean.step(lean, 0.04)).toBe(false)
		expect(joint.Transform == CFrame.new()).toBe(true)
		folder:Destroy()
	end)

	it("never draws on a body that is already ragdolled", function()
		local lean, joint, character, folder = newLean()
		character:SetAttribute("Ragdolled", true)
		expect(DodgeLean.step(lean, 0.03)).toBe(false)
		expect(joint.Transform == CFrame.new()).toBe(true)
		folder:Destroy()
	end)

	it("stops when the body is removed", function()
		local lean, _, character, folder = newLean()
		character.Parent = nil
		expect(DodgeLean.step(lean, 0.03)).toBe(false)
		folder:Destroy()
	end)

	it("leaves a pose an animation wrote since alone", function()
		local lean, joint, character, folder = newLean()
		DodgeLean.step(lean, 0.03)
		local animated = CFrame.new(0, 0.5, 0)
		joint.Transform = animated
		character:SetAttribute("Ragdolled", true)
		expect(DodgeLean.step(lean, 0.04)).toBe(false)
		expect(joint.Transform == animated).toBe(true)
		folder:Destroy()
	end)
end)
