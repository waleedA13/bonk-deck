--!strict
-- Confetti knockout (#19): payload check, once per character, all-ages colours and the phone budget.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local Sfx = require(StarterPlayer.StarterPlayerScripts.Client.sfx.Sfx)
local Knockout = require(StarterPlayer.StarterPlayerScripts.Client.vfx.Knockout)
local CombatFx = require(StarterPlayer.StarterPlayerScripts.Client.vfx.CombatFx)
local HitFeedback = require(StarterPlayer.StarterPlayerScripts.Client.vfx.HitFeedback)
local HitFeel = require(StarterPlayer.StarterPlayerScripts.Client.vfx.HitFeel)
local PopQuizFx = require(StarterPlayer.StarterPlayerScripts.Client.vfx.PopQuizFx)
local PopQuizLook = require(StarterPlayer.StarterPlayerScripts.Client.vfx.PopQuizLook)
local VfxBudget = require(StarterPlayer.StarterPlayerScripts.Client.vfx.VfxBudget)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterAll = JestGlobals.afterAll

local ME = 1001
local OTHER = 2002

local function body(at: Vector3): Model
	local model = Instance.new("Model")
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Anchored = true
	root.Position = at
	root.Parent = model
	local head = Instance.new("Part")
	head.Name = "Head"
	head.Anchored = true
	head.Position = at + Vector3.new(0, 1.5, 0)
	head.Parent = model
	model.PrimaryPart = root
	model.Parent = workspace
	return model
end

afterAll(function()
	Knockout.reset()
	Sfx.stop() -- a bought effect is heard for real, and another spec would find this mixer
end)

describe("Knockout payload", function()
	it("needs a numeric victim; attacker and weapon may be missing (storm, kill floor)", function()
		expect(Knockout.valid({ victim = OTHER })).toBe(true)
		expect(Knockout.valid({ victim = OTHER, attacker = ME, weaponId = "ChickenBlaster" })).toBe(true)
		expect(Knockout.valid(nil)).toBe(false)
		expect(Knockout.valid({ victim = "x" })).toBe(false)
		expect(Knockout.valid({ victim = 0 / 0 })).toBe(false)
	end)

	it("is important to the budget when you took part", function()
		expect(Knockout.important({ victim = ME }, ME)).toBe(true)
		expect(Knockout.important({ victim = OTHER, attacker = ME }, ME)).toBe(true)
		expect(Knockout.important({ victim = OTHER, attacker = 3003 }, ME)).toBe(false)
	end)
end)

describe("Knockout.effectOf", function()
	it("is the one its owner equipped in the shop, and only theirs", function()
		local owner, other = Instance.new("Folder"), Instance.new("Folder")
		owner:SetAttribute("ShopKnockoutEffect", "PopQuiz")
		local people: { [number]: Instance } = { [ME] = owner, [OTHER] = other }
		local function find(id: number): Instance?
			return people[id]
		end
		expect(Knockout.effectOf({ victim = OTHER, attacker = ME }, find)).toBe(PopQuizFx.play)
		expect(Knockout.effectOf({ victim = ME, attacker = OTHER }, find)).toBeNil() -- being knocked out shows theirs
		expect(Knockout.effectOf({ victim = ME, attacker = 3003 }, find)).toBeNil() -- a bot
		expect(Knockout.effectOf({ victim = ME }, find)).toBeNil() -- the storm
	end)
end)

describe("Knockout.play with a bought effect", function()
	it("plays it in place of the confetti and the stars, once per body", function()
		Knockout.reset()
		local loser = body(Vector3.zero)
		local calls = {}
		local function bought(model: Model, eye: Vector3?, detail: number?, still: boolean?)
			table.insert(calls, { model = model, eye = eye, detail = detail, still = still })
			return true
		end
		local eye = Vector3.new(0, 5, 20)
		expect(Knockout.play({ victim = OTHER, attacker = ME }, loser, ME, eye, nil, false, bought)).toBe(true)
		expect(Knockout.play({ victim = OTHER, attacker = ME }, loser, ME, eye, nil, false, bought)).toBe(false)
		expect(#calls).toBe(1)
		expect(calls[1].model).toBe(loser)
		expect(calls[1].eye).toBe(eye)
		expect(Knockout.lastRig()).toBeNil()
		expect(Knockout.lastStars()).toBeNil()
		loser:Destroy()
	end)

	it("takes your hit marker off the giant kernel's face; somebody else's knockout leaves it alone", function()
		local folder = Instance.new("Folder")
		folder.Parent = workspace
		HitFeedback.guiParent = folder
		local hold = HitFeedback.MARKER_HOLD
		HitFeedback.MARKER_HOLD = 5 -- a slow test server must not end it by itself
		local function bought()
			return true
		end
		for attacker, left in { [ME] = false, [OTHER + 1] = true } do
			local loser = body(Vector3.zero)
			HitFeedback.showMarker(HitFeel.tier("Finisher"))
			Knockout.play({ victim = OTHER, attacker = attacker }, loser, ME, Vector3.new(0, 5, 20), nil, false, bought)
			local marker = folder:FindFirstChild("Marker", true) :: Frame
			expect(marker.Visible).toBe(true) -- the hit itself is still marked
			task.wait(PopQuizLook.BODY + 0.04)
			expect(marker.Visible).toBe(left)
			loser:Destroy()
		end
		HitFeedback.MARKER_HOLD = hold
		HitFeedback.stop()
		HitFeedback.guiParent = nil
		folder:Destroy()
	end)

	it("shows its calm version under Reduced Motion", function()
		local loser, still = body(Vector3.zero), nil
		Knockout.play({ victim = OTHER }, loser, ME, Vector3.new(0, 5, 20), nil, true, function(_m, _e, _d, calm)
			still = calm
			return true
		end)
		expect(still).toBe(true)
		loser:Destroy()
	end)

	it("falls back to the normal knockout when it can't play, and never plays in the face you look out of", function()
		Knockout.reset()
		local loser, mine = body(Vector3.zero), body(Vector3.zero)
		local asked = 0
		local function not_ready()
			asked += 1
			return false
		end
		expect(Knockout.play({ victim = OTHER }, loser, ME, Vector3.new(0, 5, 20), nil, false, not_ready)).toBe(true)
		expect(asked).toBe(1)
		expect(Knockout.lastRig()).never.toBeNil()
		Knockout.play({ victim = ME, attacker = OTHER }, mine, ME, Vector3.new(0, 1.65, 0), nil, false, not_ready)
		expect(asked).toBe(1)
		-- a fast fall leaves the camera a few studs behind the head it looks out of, which is hidden for it
		local fast = body(Vector3.zero);
		(fast:FindFirstChild("Head") :: BasePart).LocalTransparencyModifier = 1
		Knockout.play({ victim = ME, attacker = OTHER }, fast, ME, Vector3.new(0, 1.65, 6), nil, false, not_ready)
		expect(asked).toBe(1)
		fast:Destroy()
		loser:Destroy()
		mine:Destroy()
	end)
end)

describe("Knockout.play", function()
	it("bursts at the body's root and plays once per character", function()
		Knockout.reset()
		local model = body(Vector3.new(4, 3, 9))
		expect(Knockout.play({ victim = OTHER }, model, ME, nil)).toBe(true)
		local rig = Knockout.lastRig() :: any
		expect(rig.part.Position:FuzzyEq(Vector3.new(4, 3, 9), 1e-3)).toBe(true)
		expect(Knockout.play({ victim = OTHER }, model, ME, nil)).toBe(false) -- same life, a second event does nothing
		model:Destroy()
	end)

	it("skips a body that isn't loaded (streamed out, or already gone)", function()
		expect(Knockout.play({ victim = OTHER }, nil, ME, nil)).toBe(false)
		expect(Knockout.play({ victim = OTHER }, Instance.new("Model"), ME, nil)).toBe(false)
	end)

	it(
		"doesn't burst in the face you look out of (yours, or the one you spectate), but does for somebody that close",
		function()
			Knockout.reset()
			local eye = Vector3.new(0, 1.65, 0) -- a head over the root
			local mine, theirs, outside = body(Vector3.zero), body(Vector3.zero), body(Vector3.zero)
			expect(Knockout.play({ victim = ME }, mine, ME, eye)).toBe(false)
			expect((Knockout.lastStars() :: BillboardGui).Adornee).toBe(mine:FindFirstChild("Head"))
			expect(Knockout.play({ victim = ME }, outside, ME, Vector3.new(0, 2, 12))).toBe(true) -- seen from outside
			expect(Knockout.play({ victim = OTHER }, theirs, ME, eye)).toBe(true)
			local seen = body(Vector3.zero)
			expect(Knockout.play({ victim = OTHER }, seen, ME, eye, OTHER)).toBe(false)
			seen:Destroy()
			mine:Destroy()
			theirs:Destroy()
			outside:Destroy()
		end
	)

	it("puts dizzy stars over the head", function()
		Knockout.reset()
		local model = body(Vector3.zero)
		Knockout.play({ victim = OTHER }, model, ME, nil)
		local stars = Knockout.lastStars() :: BillboardGui
		expect(stars.Adornee).toBe(model:FindFirstChild("Head"))
		expect(stars.Enabled).toBe(true)
		expect(#stars:GetChildren() >= Knockout.STAR_COUNT).toBe(true)
		model:Destroy()
	end)
end)

describe("Knockout with Reduce Motion", function()
	it("throws nothing: only stars that stand still over the head", function()
		Knockout.reset()
		local model = body(Vector3.zero)
		expect(Knockout.play({ victim = OTHER }, model, ME, nil, nil, true)).toBe(false)
		expect(Knockout.lastRig()).toBeNil()
		local stars = Knockout.lastStars() :: BillboardGui
		expect(stars.Enabled).toBe(true)
		expect(stars.Adornee).toBe(model:FindFirstChild("Head"))
		local across: { number } = {}
		for _, star in stars:GetChildren() do
			table.insert(across, (star :: GuiObject).Position.X.Offset)
		end
		table.sort(across)
		for i = 2, #across do
			expect(across[i] - across[i - 1] > 20).toBe(true) -- side by side, none behind another
		end
		model:Destroy()
	end)

	it("turns the stars only without it", function()
		-- Whether a ring has moved by the time the next knockout draws every ring again.
		local function moves(still: boolean): boolean
			Knockout.reset()
			local first, second = body(Vector3.zero), body(Vector3.zero)
			Knockout.play({ victim = OTHER }, first, ME, nil, nil, still)
			local star = (Knockout.lastStars() :: BillboardGui):FindFirstChildWhichIsA("GuiObject") :: GuiObject
			local at = star.Position
			task.wait(0.05)
			Knockout.play({ victim = OTHER }, second, ME, nil, nil, still)
			local moved = star.Position ~= at
			first:Destroy()
			second:Destroy()
			return moved
		end
		expect(moves(false)).toBe(true)
		expect(moves(true)).toBe(false)
	end)
end)

describe("Knockout look and budget", function()
	it(
		"is never red (all ages, Danger is reserved) and every piece has the ink edge that reads on the cream floor",
		function()
			local pieces = 0
			for _, burst in Knockout.Recipe.bursts do
				for _, color in burst.colors do
					expect(color).never.toEqual(UiStyle.Colors.Danger)
					local h, s = color:ToHSV()
					local red = (h < 0.04 or h > 0.96) and s > 0.5
					expect(red).toBe(false)
					expect(color).never.toEqual(UiStyle.Colors.Ink) -- a dark speck reads as dirt
				end
				if burst.name ~= "Flash" and burst.name ~= "Puff" then
					expect(burst.props.Texture).toBe(CombatFx.Images.HeadStar)
					pieces += 1
				end
			end
			expect(pieces > 0).toBe(true)
		end
	)

	it("fits every burst's life inside the rig's busy time", function()
		for _, burst in Knockout.Recipe.bursts do
			expect(burst.lifetime.Max <= Knockout.Recipe.life).toBe(true)
		end
	end)

	it("can't push every hit effect and the knockouts together past either live-particle cap", function()
		-- every pooled rig busy at once; phones play each burst at touch quality (VfxBudget.count)
		local function worst(quality: number): number
			local total = 0
			local recipes = { Knockout.Recipe }
			for _, recipe in CombatFx.Recipes do
				table.insert(recipes, recipe)
			end
			for _, recipe in recipes do
				local per = 0
				for _, burst in recipe.bursts do
					per += VfxBudget.count(burst.count, quality)
				end
				total += per * recipe.pool
			end
			return total
		end
		expect(worst(VfxBudget.QUALITY) <= VfxBudget.MAX_LIVE).toBe(true)
		expect(worst(VfxBudget.TOUCH_QUALITY) <= VfxBudget.TOUCH_MAX_LIVE).toBe(true)
	end)
end)
