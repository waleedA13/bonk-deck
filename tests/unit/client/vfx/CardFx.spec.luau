--!strict
-- A thrown Curse as it leaves the hand (#138): where it flies, and that its hit keeps to the hand's clock.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local Workspace = game:GetService("Workspace")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local vfx = StarterPlayer.StarterPlayerScripts.Client.vfx
local CardFx = require(vfx.CardFx)
local CardPieceFx = require(vfx.CardPieceFx)
local CardPlayLook = require(vfx.CardPlayLook)
local CurseFx = require(vfx.CurseFx)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterEach = JestGlobals.afterEach

local BOT = -6
local AT = Vector3.new(700, 300, 700) -- away from any map

describe("CardFx.face", function()
	it("draws a Curse as the green card you hold, not in its rarity's colour", function()
		for _, cardId in { "ButterFingers", "SauceTrail", "MelonHead" } do
			local holder = Instance.new("Frame")
			local _, color = CardFx.face(cardId, holder)
			expect(color).toBe(UiStyle.Colors.Curse)
			local rim = holder:FindFirstChild("Rim", true)
			expect(rim and (rim :: ImageLabel).ImageColor3).toBe(UiStyle.Colors.Curse)
			holder:Destroy()
		end
	end)
end)

describe("CardFx.letGo", function()
	local made: { Instance } = {}
	local restore: (() -> ())? = nil

	afterEach(function()
		if restore then
			restore()
			restore = nil
		end
		CardFx.stop()
		CurseFx.stop()
		CardPieceFx.stop()
		for _, instance in made do
			instance:Destroy()
		end
		table.clear(made)
	end)

	local function look(from: Vector3): Camera
		local before, camera = Workspace.CurrentCamera, Instance.new("Camera")
		camera.CFrame = CFrame.lookAt(from, AT - Vector3.zAxis)
		camera.Parent = Workspace
		Workspace.CurrentCamera = camera
		restore = function()
			Workspace.CurrentCamera = before
			camera:Destroy()
		end
		return camera
	end

	it("your own throw at nobody stays where it is on your screen while you turn", function()
		local camera = look(AT)
		local to, whole =
			CardFx.letGo("SauceTrail", true, nil, CFrame.new(AT + Vector3.new(-0.35, -0.1, -0.7)), os.clock())
		local first = camera.CFrame:PointToObjectSpace(to())
		camera.CFrame *= CFrame.Angles(0, math.rad(40), 0)
		local turned = camera.CFrame:PointToObjectSpace(to())
		expect(whole).toBe(false)
		expect(first.X).toBeLessThan(0)
		expect((turned - first).Magnitude).toBeLessThan(0.01)
	end)

	it("flies to the player the server says it hit, whatever stands between now, unless they are out", function()
		look(AT + Vector3.zAxis * 20)
		local bots = Instance.new("Folder")
		bots.Name = "Bots"
		local model = Instance.new("Model")
		model:SetAttribute("BotId", BOT)
		local humanoid = Instance.new("Humanoid")
		humanoid.Parent = model
		local root = Instance.new("Part")
		root.Name = "HumanoidRootPart"
		root.Anchored = true
		root.Position = AT
		root.Parent = model
		model.Parent = bots
		local wall = Instance.new("Part")
		wall.Anchored = true
		wall.Size = Vector3.new(20, 20, 1)
		wall.Position = AT + Vector3.zAxis * 10
		wall.Parent = bots
		bots.Parent = Workspace
		made = { bots } :: { Instance }
		local from = CFrame.new(AT + Vector3.zAxis * 20)
		for _, cardId in { "ButterFingers", "SauceTrail", "MelonHead" } do
			local to, whole = CardFx.letGo(cardId, false, nil, from, os.clock(), BOT)
			expect(`{cardId} {whole} {(to() - AT).Magnitude < 0.01}`).toBe(`{cardId} true true`)
		end
		humanoid.Health = 0
		local _, whole = CardFx.letGo("SauceTrail", false, nil, from, os.clock(), BOT)
		expect(whole).toBe(false)
	end)

	it("splashes as the card arrives, also when a slow frame let it go late", function()
		look(AT + Vector3.zAxis * 20) -- an effect is drawn only near the camera
		local models = Instance.new("Folder")
		models.Name = "CardModels"
		local pack = Instance.new("Model")
		pack.Name = "PackCards"
		for _, name in { "Pop", "Dab", "Splat" } do
			local part = Instance.new("Part")
			part.Name = name
			part.Parent = pack
		end
		pack.Parent = models
		models.Parent = ReplicatedStorage
		local bots = Instance.new("Folder")
		bots.Name = "Bots"
		local model = Instance.new("Model")
		model:SetAttribute("BotId", BOT)
		local root = Instance.new("Part")
		root.Name = "HumanoidRootPart"
		root.Anchored = true
		root.Position = AT
		root.Parent = model
		model.Parent = bots
		bots.Parent = Workspace
		made = { models, bots } :: { Instance }
		CurseFx.onCurseState({
			target = BOT,
			curses = { { cardId = "SauceTrail", endsAt = Workspace:GetServerTimeNow() + 60 } },
		})
		local function pops(): number
			local count = 0
			local folder = Workspace:FindFirstChild("CardPieceFx")
			for _, part in if folder then folder:GetChildren() else {} do
				count += if part:IsA("BasePart") and part.Name == "Pop" and part.Transparency == 0 then 1 else 0
			end
			return count
		end
		local now = os.clock()
		local left = 0.1 -- of its flight, when the slow frame is over
		local to, whole = CardFx.letGo(
			"SauceTrail",
			false,
			nil,
			CFrame.new(AT + Vector3.zAxis * 20),
			now - CardPlayLook.FLIGHT + left
		)
		expect(whole).toBe(true)
		expect((to() - AT).Magnitude).toBeLessThan(0.01)
		CardPieceFx.step(now + left - 0.03)
		expect(pops()).toBe(0)
		CardPieceFx.step(now + left + 0.03)
		expect(pops()).toBeGreaterThan(0)
	end)
end)
