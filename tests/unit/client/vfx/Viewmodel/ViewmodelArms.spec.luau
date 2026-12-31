--!strict
-- The first-person arms (#82): copies of the player's own R15 arms (their skin colour and shirt) posed around the
-- weapon's grip, with no joints, physics, shadows or name tag, and their joints meeting where the rig's do.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local SkinPickerModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.SkinPicker.SkinPickerModel)
local Viewmodel = require(StarterPlayer.StarterPlayerScripts.Client.vfx.Viewmodel.Viewmodel)
local ViewmodelArms = require(StarterPlayer.StarterPlayerScripts.Client.vfx.Viewmodel.ViewmodelArms)
local ViewmodelMath = require(StarterPlayer.StarterPlayerScripts.Client.vfx.Viewmodel.ViewmodelMath)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local function attach(part: BasePart, name: string, at: Vector3)
	local a = Instance.new("Attachment")
	a.Name = name
	a.Position = at
	a.Parent = part
end

local function limb(model: Model, name: string, size: Vector3): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = Color3.fromRGB(200, 120, 60)
	p.Anchored = false
	p.CanCollide = true
	p.Parent = model
	local joint = Instance.new("Motor6D")
	joint.Parent = p
	return p
end

-- A small R15-shaped character: hands, lower and upper arms with their rig attachments, a shirt and a script.
local function character(): Model
	local model = Instance.new("Model")
	for _, side in { "Right", "Left" } do
		local hand = limb(model, side .. "Hand", Vector3.new(0.75, 0.9, 0.77))
		attach(hand, side .. "WristRigAttachment", Vector3.new(0, 0.12, 0))
		attach(hand, side .. "GripAttachment", Vector3.new(0, -0.15, 0))
		local lower = limb(model, side .. "LowerArm", Vector3.new(0.8, 1.16, 0.9))
		attach(lower, side .. "WristRigAttachment", Vector3.new(0, -0.55, 0))
		attach(lower, side .. "ElbowRigAttachment", Vector3.new(0, 0.2, 0))
		local upper = limb(model, side .. "UpperArm", Vector3.new(0.94, 1.2, 0.76))
		attach(upper, side .. "ElbowRigAttachment", Vector3.new(0, -0.35, 0))
		attach(upper, side .. "ShoulderRigAttachment", Vector3.new(0, 0.4, 0))
	end
	local shirt = Instance.new("Shirt")
	shirt.ShirtTemplate = "rbxassetid://1"
	shirt.Parent = model
	local humanoid = Instance.new("Humanoid")
	humanoid.Parent = model
	local script = Instance.new("LocalScript")
	script.Parent = model:FindFirstChild("RightHand")
	return model
end

local function child(parent: Instance, name: string): Instance
	local found = parent:FindFirstChild(name)
	assert(found, name)
	return found
end

-- Arms as our skins have them (Rook's numbers): no grips, and the arm lies slanted in its parts.
local function skinned(): Model
	local model = Instance.new("Model")
	for _, side in { "Right", "Left" } do
		local x = if side == "Left" then 1 else -1
		local hand = limb(model, side .. "Hand", Vector3.new(0.599, 0.594, 0.544))
		attach(hand, side .. "WristRigAttachment", Vector3.new(0.012 * x, 0.252, 0.083))
		local lower = limb(model, side .. "LowerArm", Vector3.new(0.609, 0.712, 0.538))
		attach(lower, side .. "WristRigAttachment", Vector3.new(-0.074 * x, -0.26, -0.034))
		attach(lower, side .. "ElbowRigAttachment", Vector3.new(0.028 * x, 0.066, 0.05))
		local upper = limb(model, side .. "UpperArm", Vector3.new(0.663, 0.87, 0.508))
		attach(upper, side .. "ElbowRigAttachment", Vector3.new(-0.112 * x, -0.262, -0.037))
		attach(upper, side .. "ShoulderRigAttachment", Vector3.new(0.203 * x, 0.242, 0.007))
	end
	return model
end

-- Points round the end of an arm: of its sleeve (a cylinder along X), or of the upper arm without one.
local function openEnd(arms: Model, side: string): { Vector3 }
	local upper = child(arms, side .. "UpperArm") :: BasePart
	local sleeve = arms:FindFirstChild(side .. "Sleeve") :: BasePart?
	local points = {}
	for step = 0, 15 do
		local a = step / 16 * 2 * math.pi
		local round = Vector3.new(0, math.cos(a), math.sin(a))
		if sleeve then
			table.insert(points, sleeve.CFrame * (sleeve.Size / 2 * (Vector3.xAxis + round)))
		else
			table.insert(points, upper.CFrame * (upper.Size / 2 * Vector3.new(round.Y, 1, round.Z)))
		end
	end
	return points
end

local POSE: ViewmodelArms.Pose = ViewmodelArms.POSES.ChickenBlaster

describe("ViewmodelArms.build", function()
	it("copies all six arm parts from the character", function()
		local arms = ViewmodelArms.build(character(), POSE, 1)
		assert(arms, "built")
		for _, name in ViewmodelArms.PARTS do
			expect(arms:FindFirstChild(name)).never.toBeNil()
		end
	end)

	it("keeps the skin colour but takes every part out of physics, queries and shadows", function()
		local arms = ViewmodelArms.build(character(), POSE, 1)
		assert(arms, "built")
		for _, name in ViewmodelArms.PARTS do
			local part = child(arms, name) :: BasePart
			expect(part.Color).toEqual(Color3.fromRGB(200, 120, 60))
			expect(part.Anchored).toBe(true)
			expect(part.CanCollide).toBe(false)
			expect(part.CanTouch).toBe(false)
			expect(part.CanQuery).toBe(false)
			expect(part.CastShadow).toBe(false)
		end
	end)

	it("drops joints and scripts", function()
		local arms = ViewmodelArms.build(character(), POSE, 1)
		assert(arms, "built")
		for _, d in arms:GetDescendants() do
			expect(d:IsA("JointInstance") or d:IsA("Constraint") or d:IsA("BaseScript")).toBe(false)
		end
	end)

	it("wears the character's shirt on a humanoid that shows no name or health", function()
		local arms = ViewmodelArms.build(character(), POSE, 1)
		assert(arms, "built")
		expect(arms:FindFirstChildOfClass("Shirt")).never.toBeNil()
		local humanoid = arms:FindFirstChildOfClass("Humanoid")
		assert(humanoid, "humanoid")
		expect(humanoid.DisplayDistanceType).toBe(Enum.HumanoidDisplayDistanceType.None)
	end)

	it("puts the right hand's grip on the weapon's grip and joins wrists and elbows", function()
		local arms = ViewmodelArms.build(character(), POSE, 1)
		assert(arms, "built")
		local function at(part: string, attachment: string): Vector3
			return (child(child(arms :: Model, part), attachment) :: Attachment).WorldPosition
		end
		expect((at("RightHand", "RightGripAttachment") - POSE.Right.grip.Position).Magnitude).toBeLessThan(1e-3)
		for _, side in { "Right", "Left" } do
			local wrist = at(side .. "Hand", side .. "WristRigAttachment")
				- at(side .. "LowerArm", side .. "WristRigAttachment")
			local elbow = at(side .. "LowerArm", side .. "ElbowRigAttachment")
				- at(side .. "UpperArm", side .. "ElbowRigAttachment")
			expect(wrist.Magnitude).toBeLessThan(1e-3)
			expect(elbow.Magnitude).toBeLessThan(1e-3)
		end
	end)

	it("pivots at the weapon's grip so it moves and scales with the weapon", function()
		local arms = ViewmodelArms.build(character(), POSE, 1)
		assert(arms, "built")
		expect(arms.WorldPivot.Position.Magnitude).toBeLessThan(1e-6)
	end)

	it("grows the arms by `size` but keeps the right grip on the weapon's grip", function()
		local arms = ViewmodelArms.build(character(), POSE, 1.5)
		assert(arms, "built")
		-- The viewmodel scales the arms with the weapon from here (ScaleTo is absolute, so it multiplies this).
		expect(arms:GetScale()).toBeCloseTo(1.5)
		local hand = child(arms, "RightHand") :: BasePart
		expect((hand.Size - Vector3.new(0.75, 0.9, 0.77) * 1.5).Magnitude).toBeLessThan(1e-3)
		local grip = child(hand, "RightGripAttachment") :: Attachment
		expect((grip.WorldPosition - POSE.Right.grip.Position).Magnitude).toBeLessThan(1e-3)
	end)

	it("gives a skin without grip attachments the stock R15 grip, so the arm runs back from the weapon", function()
		local skin = character()
		for _, side in { "Right", "Left" } do
			(child(child(skin, side .. "Hand"), side .. "GripAttachment")):Destroy()
		end
		local straight = CFrame.identity
		local pose: ViewmodelArms.Pose = {
			Right = { grip = CFrame.identity, wrist = straight, elbow = straight },
			Left = { grip = CFrame.new(0, 0, -2), wrist = straight, elbow = straight },
		}
		local arms = ViewmodelArms.build(skin, pose, 1)
		assert(arms, "built")
		local hand = child(arms, "RightHand") :: BasePart
		local upper = child(arms, "RightUpperArm") :: BasePart
		-- The weapon's barrel is -Z, so its holder's shoulder sits behind it (+Z), not above or below it.
		expect(upper.Position.Z - hand.Position.Z).toBeGreaterThan(1)
		expect(math.abs(upper.Position.Y - hand.Position.Y)).toBeLessThan(0.5)
	end)

	it("builds nothing for a character without arms", function()
		expect(ViewmodelArms.build(Instance.new("Model"), POSE, 1)).toBeNil()
	end)

	it("holds the Foam Popper with both hands on the grip, the left one over the right one's fingers", function()
		-- The stock R15 grip, turned as on a real hand: our skins come without grips of their own.
		local rig = character()
		for _, side in { "Right", "Left" } do
			child(child(rig, side .. "Hand"), side .. "GripAttachment"):Destroy()
		end
		local arms = ViewmodelArms.build(rig, ViewmodelArms.POSES.StarterPistol, Viewmodel.ARMS_SIZE)
		assert(arms, "built")
		local function at(name: string): CFrame
			return (child(arms :: Model, name) :: BasePart).CFrame
		end
		local across = at("LeftHand").Position - at("RightHand").Position
		expect(across.X).toBeLessThan(-0.15) -- round the grip's left side
		expect(across.Y).toBeLessThan(-0.1) -- under the trigger guard
		expect(across.Z).toBeLessThan(-0.3) -- in front of the right hand
		expect(across.Z).toBeGreaterThan(-0.7) -- and still on it, not out under the barrel
		expect(-at("LeftHand").UpVector.X).toBeGreaterThan(0.6) -- its fingers (-Y) wrap round the front
		-- Seen from above the forearms come in like a V.
		local left = (at("LeftLowerArm").Position - at("LeftHand").Position).Unit
		local right = (at("RightLowerArm").Position - at("RightHand").Position).Unit
		expect(left.X).toBeLessThan(-0.35)
		expect(left.Y).toBeLessThan(-0.2)
		expect(right.X).toBeGreaterThan(left.X + 0.5)
	end)

	it("keeps the left arm off the Noodle Sniper's bare foam (#199)", function()
		-- The bare foam in front of the receiver, from the model (tools/blender/weapons/noodle_sniper.py): the tube's
		-- height over the grip, its radius, and how far ahead it starts and ends (its slight droop is left out).
		-- This checks touching only; whether the noodle shows in first person is a look, checked in Studio.
		local HEIGHT, RADIUS, FROM, TO = 0.77, 0.31, -2, -4.15
		-- The stock R15 grip, turned as on a real hand: this file's own grips aren't, so their arm would run up, not back.
		local rig = character()
		child(child(rig, "LeftHand"), "LeftGripAttachment"):Destroy()
		local arms = ViewmodelArms.build(rig, ViewmodelArms.POSES.NoodleSniper, Viewmodel.ARMS_SIZE)
		assert(arms, "built")
		for _, name in { "LeftHand", "LeftLowerArm", "LeftUpperArm" } do
			local part = child(arms, name) :: BasePart
			local half = part.Size / 2
			local gap = math.huge
			for step = 0, 20 do
				local foam = Vector3.new(0, HEIGHT, FROM + (TO - FROM) * step / 20)
				local at = part.CFrame:PointToObjectSpace(foam)
				gap = math.min(gap, (at - at:Max(-half):Min(half)).Magnitude)
			end
			expect(gap).toBeGreaterThan(RADIUS)
		end
	end)

	it("runs the arms off the screen at every field of view, at rest and while swapping (#443)", function()
		local rig = skinned()
		local scale = Viewmodel.MODEL_SCALE * Viewmodel.VIEW_SCALE
		local shown = {}
		for id, pose in ViewmodelArms.POSES do
			local arms = ViewmodelArms.build(rig, pose, Viewmodel.ARMS_SIZE)
			assert(arms, "built")
			local tune = ViewmodelMath.tuning(id)
			for step = 0, 50 do
				local t = step / 100 -- 0: at rest; from there through the whole swap
				local swap = ViewmodelMath.newPose()
				ViewmodelMath.sample(if t < ViewmodelMath.SWAP_CHANGE then tune.swapOut else tune.swapIn, t, swap)
				local view = CFrame.new(
					(Viewmodel.REST[id] + Vector3.new(swap.x, swap.y, swap.z)) * Viewmodel.VIEW_SCALE
				) * CFrame.Angles(math.rad(swap.pitch), math.rad(swap.yaw), math.rad(swap.roll)) * Viewmodel.REST_ROTATION
				for _, side in { "Right", "Left" } do
					for _, rim in openEnd(arms, side) do
						local at = view * (rim * scale)
						for _, fov in { 60, 70, 90, 110 } do
							local edge = -at.Z * math.tan(math.rad(fov) / 2)
							-- In the picture: ahead of the camera, above its bottom edge, and as wide as the Galaxy A06's
							if at.Z < -0.05 and at.Y > -edge and math.abs(at.X) < edge * 2.17 then
								shown[`{id} {side} at {fov}{if t > 0 then ", swapping" else ""}`] = true
							end
						end
					end
				end
			end
		end
		expect(shown).toEqual({})
	end)

	it("starts each sleeve in the elbow, along the arm and inside the skin's own sleeve (#443)", function()
		local arms = ViewmodelArms.build(skinned(), POSE, Viewmodel.ARMS_SIZE)
		assert(arms, "built")
		for _, side in { "Right", "Left" } do
			local upper = child(arms, side .. "UpperArm") :: BasePart
			local sleeve = child(arms, side .. "Sleeve") :: BasePart
			local elbow = (child(upper, side .. "ElbowRigAttachment") :: Attachment).WorldPosition
			local shoulder = (child(upper, side .. "ShoulderRigAttachment") :: Attachment).WorldPosition
			local start = sleeve.CFrame * Vector3.new(-sleeve.Size.X / 2, 0, 0)
			expect((start - elbow).Magnitude).toBeLessThan(1e-3)
			expect(sleeve.CFrame.RightVector:Dot((shoulder - elbow).Unit)).toBeGreaterThan(1 - 1e-4)
			expect(sleeve.Size.Y).toBeLessThan(upper.Size.Z)
			expect(sleeve.Anchored).toBe(true)
			expect(sleeve.CanCollide or sleeve.CanTouch or sleeve.CanQuery or sleeve.CastShadow).toBe(false)
		end
	end)

	it("gives the sleeve the skin's sleeve colour, or the arm's own where there is no texture (#443)", function()
		local function colour(rig: Model): Color3
			local arms = ViewmodelArms.build(rig, POSE, 1)
			assert(arms, "built")
			return (child(arms, "LeftSleeve") :: BasePart).Color
		end
		local rig = skinned()
		expect(colour(rig)).toEqual(Color3.fromRGB(200, 120, 60))
		for _, side in { "Right", "Left" } do
			local block = child(rig, side .. "UpperArm") :: BasePart
			local mesh = Instance.new("MeshPart") -- a skin: textured, so its Color says nothing
			mesh.Name, mesh.Size = block.Name, block.Size
			for _, joint in block:GetChildren() do
				joint.Parent = mesh
			end
			Instance.new("SurfaceAppearance").Parent = mesh
			block:Destroy()
			mesh.Parent = rig
		end
		rig.Name = "CapyBaraBa"
		expect(colour(rig)).toEqual(ViewmodelArms.SLEEVES.CapyBaraBa)
		rig.Name = "A skin of next season"
		expect(colour(rig)).toEqual(ViewmodelArms.SLEEVES.Rook)
		-- The body of a player you watch (#265) has their name; the server writes the skin's id on it.
		rig.Name = "SomePlayer"
		rig:SetAttribute("SkinId", "CapyBaraBa")
		expect(colour(rig)).toEqual(ViewmodelArms.SLEEVES.CapyBaraBa)
	end)

	it(
		"draws the sleeve in place of a plain body's upper arm, whose cut end would stick out beside it (#443)",
		function()
			local function upper(textured: boolean): BasePart
				local rig = Instance.new("Model")
				for _, side in { "Right", "Left" } do
					limb(rig, side .. "Hand", Vector3.new(1, 0.3, 1))
					limb(rig, side .. "LowerArm", Vector3.new(1, 1.2, 1))
					local arm = limb(rig, side .. "UpperArm", Vector3.new(1, 1.2, 1))
					attach(arm, side .. "ElbowRigAttachment", Vector3.new(0, -0.35, 0))
					-- The stock R15 shoulder: half a stud to the side, so the sleeve leaves the block at a slant.
					attach(
						arm,
						side .. "ShoulderRigAttachment",
						Vector3.new(if side == "Left" then 0.5 else -0.5, 0.42, 0)
					)
					if textured then
						Instance.new("SurfaceAppearance").Parent = arm
					end
				end
				local arms = ViewmodelArms.build(rig, POSE, 1)
				assert(arms, "built")
				expect((child(arms, "LeftSleeve") :: BasePart).Transparency).toBe(0)
				return child(arms, "LeftUpperArm") :: BasePart
			end
			expect(upper(false).Transparency).toBe(1)
			expect(upper(true).Transparency).toBe(0) -- a skin's own sleeve is part of its look
		end
	)

	it("knows the sleeve colour of every skin (#443)", function()
		for _, listed in SkinPickerModel.SKINS do
			expect(ViewmodelArms.SLEEVES[listed.id]).never.toBeNil()
		end
	end)

	it("keeps the sleeve on the arm wherever the off hand goes (#443)", function()
		local arms = ViewmodelArms.build(skinned(), POSE, Viewmodel.ARMS_SIZE)
		assert(arms, "built")
		arms:ScaleTo(arms:GetScale() * 0.17) -- as Viewmodel.dress does
		local arm: ViewmodelArms.Arm = {
			hand = child(arms, "LeftHand") :: BasePart,
			lower = child(arms, "LeftLowerArm") :: BasePart,
			upper = child(arms, "LeftUpperArm") :: BasePart,
			sleeve = child(arms, "LeftSleeve") :: BasePart,
		}
		local before = arm.upper.CFrame:ToObjectSpace(arm.sleeve.CFrame)
		local handAt, lowerAt = CFrame.new(1, 0, -2), CFrame.new(2, -1, -3)
		local upperAt = CFrame.new(3, -2, -4) * CFrame.Angles(0.3, 1.1, -0.4)
		ViewmodelArms.place(arm, "Left", handAt, lowerAt, upperAt)
		expect({ arm.hand.CFrame, arm.lower.CFrame, arm.upper.CFrame }).toEqual({ handAt, lowerAt, upperAt })
		local after = upperAt:ToObjectSpace(arm.sleeve.CFrame)
		expect((after.Position - before.Position).Magnitude).toBeLessThan(1e-4)
		expect(after.RightVector:Dot(before.RightVector)).toBeGreaterThan(1 - 1e-5)
	end)

	it("has a pose for every weapon", function()
		for _, id in require(ReplicatedStorage.Shared.Weapons.WeaponConfig).Order do
			expect(ViewmodelArms.POSES[id]).never.toBeNil()
		end
	end)
end)

describe("ViewmodelArms.chain", function()
	it(
		"hangs the forearm and upper arm off a hand placed anywhere, joined at wrist and elbow (#138 card pull)",
		function()
			local arms = ViewmodelArms.build(character(), POSE, 1.5)
			assert(arms, "built")
			local hand = child(arms, "LeftHand") :: BasePart
			local lower = child(arms, "LeftLowerArm") :: BasePart
			local upper = child(arms, "LeftUpperArm") :: BasePart
			local at = CFrame.new(3, -2, -4) * CFrame.Angles(0.3, 1.1, -0.4)
			local bend = CFrame.Angles(math.rad(25), 0, math.rad(10))
			local lowerAt, upperAt = ViewmodelArms.chain(hand, lower, upper, "Left", at, bend, bend)
			hand.CFrame, lower.CFrame, upper.CFrame = at, lowerAt, upperAt
			local function world(part: BasePart, name: string): Vector3
				return (child(part, name) :: Attachment).WorldPosition
			end
			expect((world(hand, "LeftWristRigAttachment") - world(lower, "LeftWristRigAttachment")).Magnitude).toBeLessThan(
				1e-3
			)
			expect((world(lower, "LeftElbowRigAttachment") - world(upper, "LeftElbowRigAttachment")).Magnitude).toBeLessThan(
				1e-3
			)
		end
	)

	it("puts the arm back exactly on the gun pose after the viewmodel scales and moves the arms", function()
		local arms = ViewmodelArms.build(character(), POSE, 1.5)
		assert(arms, "built")
		local lower = child(arms, "LeftLowerArm") :: BasePart
		local upper = child(arms, "LeftUpperArm") :: BasePart
		local hand = child(arms, "LeftHand") :: BasePart
		arms:ScaleTo(arms:GetScale() * 0.17) -- as Viewmodel.dress does
		arms:PivotTo(CFrame.new(5, 2, -3) * CFrame.Angles(0.2, -0.7, 0.1))
		local lowerAt, upperAt =
			ViewmodelArms.chain(hand, lower, upper, "Left", hand.CFrame, POSE.Left.wrist, POSE.Left.elbow)
		for _, pair in { { lowerAt, lower.CFrame }, { upperAt, upper.CFrame } } do
			local a, b = pair[1], pair[2]
			expect((a.Position - b.Position).Magnitude).toBeLessThan(1e-4)
			expect(a.LookVector:Dot(b.LookVector)).toBeGreaterThan(1 - 1e-5)
			expect(a.UpVector:Dot(b.UpVector)).toBeGreaterThan(1 - 1e-5)
		end
	end)
end)
