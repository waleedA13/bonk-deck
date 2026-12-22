--!strict
-- The headshot BONK! sticker (#115): its on-screen size stays readable from point blank to across the map.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local CombatFx = require(StarterPlayer.StarterPlayerScripts.Client.vfx.CombatFx)
local HeadshotFx = require(StarterPlayer.StarterPlayerScripts.Client.vfx.HeadshotFx)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterEach = JestGlobals.afterEach

describe("HeadshotFx.stickerHeight", function()
	it("draws the 1.5-stud sticker at its real size in between", function()
		-- 1080 px tall, 70 degree view, 15 studs away: 1.5 studs is about 77 px
		local h = HeadshotFx.stickerHeight(1080, 15, 70)
		expect(h >= 76 and h <= 78).toBe(true)
	end)

	it("never shrinks below 64 px far away or grows past 84 px up close", function()
		expect(HeadshotFx.stickerHeight(1080, 120, 70)).toBe(HeadshotFx.MIN_HEIGHT)
		expect(HeadshotFx.stickerHeight(1080, 3, 70)).toBe(HeadshotFx.MAX_HEIGHT)
		expect(HeadshotFx.MIN_HEIGHT).toBe(64)
		expect(HeadshotFx.MAX_HEIGHT).toBe(84)
	end)

	it("falls back to the smallest size for a target behind the camera or a broken view", function()
		expect(HeadshotFx.stickerHeight(1080, 0, 70)).toBe(HeadshotFx.MIN_HEIGHT)
		expect(HeadshotFx.stickerHeight(1080, -5, 70)).toBe(HeadshotFx.MIN_HEIGHT)
		expect(HeadshotFx.stickerHeight(1080, 0 / 0, 70)).toBe(HeadshotFx.MIN_HEIGHT)
	end)
end)

describe("HeadshotFx.besideOffset", function()
	it(
		"moves your own sticker beside the ring on a phone, where the round timer sits right above the crosshair",
		function()
			local h = 64
			local x = HeadshotFx.besideOffset(338, h, true, 1.3)
			expect(x - h >= HeadshotFx.RING_PX * 1.3 / 2).toBe(true) -- its left edge clears the ring at its biggest
		end
	)

	it("keeps the sticker over the head on taller screens and for hits you only watch", function()
		expect(HeadshotFx.besideOffset(720, 64, true, 1.3)).toBe(0)
		expect(HeadshotFx.besideOffset(338, 64, false, 1.3)).toBe(0)
	end)
end)

describe("HeadshotFx.ringFit", function()
	-- How far the ring ever reaches from the crosshair: its spikes at its biggest scale, with a touch of overshoot.
	local function reach(size: number, first: number, last: number): number
		return HeadshotFx.RING_REACH * size * math.max(first, last, 1.02)
	end

	it("never reaches the round timer, whatever the weapon's pop, down to a small phone", function()
		for _, room in { 27, 36, 43, 60, 90, 110, 170, 310 } do
			for _, pop in { 1, 1.3, 1.6, 1.9 } do
				expect(reach(HeadshotFx.ringFit(room, pop)) < room).toBe(true)
			end
		end
	end)

	it("keeps the full ring and the weapon's pop where there is room, or no timer at all", function()
		for _, room in { 170, math.huge } do
			local size, first, last = HeadshotFx.ringFit(room, 1.9)
			expect(size).toBe(HeadshotFx.RING_PX)
			expect(first).toBe(1.9)
			expect(last > 1).toBe(true) -- it still grows a little on the way out
		end
	end)

	it("never shrinks to nothing when the timer sits on the crosshair", function()
		expect((HeadshotFx.ringFit(-20, 1.3))).toBe(HeadshotFx.RING_MIN)
	end)
end)

describe("HeadshotFx pool", function()
	it("keeps a small fixed pool: no particles, at most a few billboards", function()
		expect(HeadshotFx.POOL <= 4).toBe(true)
	end)
end)

describe("HeadshotFx.play", function()
	local made: { Instance } = {}
	local cameraHome: CFrame? = nil
	local stickerImage = HeadshotFx.STICKER_IMAGE

	local function target(): Model
		if workspace.CurrentCamera == nil then
			local new = Instance.new("Camera")
			new.Parent = workspace
			local world: any = workspace
			world.CurrentCamera = new
		end
		local camera = workspace.CurrentCamera :: Camera
		cameraHome = cameraHome or camera.CFrame
		camera.CFrame = CFrame.new(0, 5000, 0) -- clear of the map
		local model = Instance.new("Model")
		local head = Instance.new("Part")
		head.Name = "Head"
		head.Anchored = true
		head.CFrame = camera.CFrame * CFrame.new(0, 0, -20)
		head.Parent = model
		model.Parent = workspace
		table.insert(made, model)
		return model
	end

	afterEach(function()
		HeadshotFx.reset()
		CombatFx.reset()
		HeadshotFx.STICKER_IMAGE = stickerImage
		if cameraHome then
			-- Every spec shares this camera: left up here, effects that skip far targets drew nothing (ShieldPopFx).
			(workspace.CurrentCamera :: Camera).CFrame = cameraHome
			cameraHome = nil
		end
		for _, thing in made do
			thing:Destroy()
		end
		table.clear(made)
	end)

	it("draws nothing without a sticker image", function()
		HeadshotFx.STICKER_IMAGE = ""
		expect(HeadshotFx.play(target(), "30", true)).toBe(false)
		expect(workspace:FindFirstChild(HeadshotFx.FOLDER_NAME)).toBe(nil)
	end)

	it("draws nothing over a head hidden behind cover, so it never gives away where a player hides", function()
		HeadshotFx.STICKER_IMAGE = "rbxassetid://1"
		local model = target()
		local wall = Instance.new("Part")
		wall.Anchored = true
		wall.Size = Vector3.new(6, 6, 1)
		wall.CFrame = (workspace.CurrentCamera :: Camera).CFrame * CFrame.new(0, 0, -10)
		wall.Parent = workspace
		table.insert(made, wall)
		task.wait()
		expect(HeadshotFx.play(model, nil, false)).toBe(false)
		expect(HeadshotFx.burst(model, false)).toBe(false)
		wall:Destroy()
		task.wait()
		expect(HeadshotFx.burst(model, false)).toBe(true) -- the same head in the open
	end)

	it("skips a watched headshot out of view, so it can't use up the flash your own needs", function()
		CombatFx.reset()
		local model = target()
		local head = (model :: any).Head :: BasePart
		local view = (workspace.CurrentCamera :: Camera).CFrame
		head.CFrame = view * CFrame.new(0, 0, 15) -- behind you
		expect(HeadshotFx.burst(model, false)).toBe(false)
		head.CFrame = view * CFrame.new(15, 0, -3) -- far off to the side
		expect(HeadshotFx.burst(model, false)).toBe(false)
		head.CFrame = view * CFrame.new(0, 0, -15)
		expect(HeadshotFx.burst(model, true)).toBe(true)
	end)

	it("draws nothing when the camera is inside the head: you are spectating the player who got hit", function()
		HeadshotFx.STICKER_IMAGE = "rbxassetid://1"
		local model = target()
		local head = (model :: any).Head :: BasePart
		head.CFrame = (workspace.CurrentCamera :: Camera).CFrame * CFrame.new(0, 0, -0.3) -- they moved since that frame
		expect(HeadshotFx.play(model, nil, false)).toBe(false)
		expect(HeadshotFx.burst(model, false)).toBe(false)
	end)

	it("restarts on the same target, even while the last sticker is fading out", function()
		HeadshotFx.STICKER_IMAGE = "rbxassetid://1"
		local model = target()
		expect(HeadshotFx.play(model, nil, true)).toBe(true)
		task.wait(0.65) -- the exit runs from 0.59 to 0.74 s
		expect(HeadshotFx.play(model, nil, true)).toBe(true)
		task.wait(0.2) -- past the first exit's end, well before the second's start
		local folder = workspace:FindFirstChild(HeadshotFx.FOLDER_NAME) :: Folder
		local shown = 0
		for _, gui in folder:GetChildren() do
			if (gui :: BillboardGui).Enabled then
				shown += 1
				expect(((gui :: any).Sticker :: ImageLabel).ImageTransparency).toBe(0)
			end
		end
		expect(shown).toBe(1)
	end)
end)
