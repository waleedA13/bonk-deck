--!strict
-- The biscuits of whoever heals by Snack Break (#207): beside the others' bodies, at the bottom of your own screen.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local Workspace = game:GetService("Workspace")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local jest = JestGlobals.jest
local describe, it, expect = JestGlobals.describe, JestGlobals.it, JestGlobals.expect
local beforeEach, afterEach = JestGlobals.beforeEach, JestGlobals.afterEach

local Client = StarterPlayer.StarterPlayerScripts.Client
jest.mock(Client.sfx.Sfx, function()
	return { play = jest.fn() }
end)
local play = (require(Client.sfx.Sfx) :: any).play
local CardBarModel = require(Client.ui.CardBar.CardBarModel)
local HudModel = require(Client.ui.HudModel)
local WeaponBarModel = require(Client.ui.WeaponBarModel)
local CardFxModel = require(Client.vfx.CardFxModel)
local SnackBreakFx = require(Client.vfx.SnackBreakFx)

local SPOT = Vector3.new(40, 60, 40)
local EYE = SPOT + Vector3.new(0, 0, -12) -- in front of a body that looks along -Z
local A, B = -7101, -7102

local made: { Instance } = {}
local cards = CardFxModel.new()
local screen: Folder

local function body(id: number, at: Vector3, health: number): Model
	local bots = Workspace:FindFirstChild("Bots")
	if bots == nil then
		local new = Instance.new("Folder")
		new.Name = "Bots"
		new.Parent = Workspace
		table.insert(made, new)
		bots = new
	end
	local model = Instance.new("Model")
	model:SetAttribute("BotId", id)
	local parts: { [string]: Vector3 } =
		{ HumanoidRootPart = Vector3.new(2, 2, 1), UpperTorso = Vector3.new(1.3, 1.6, 1) }
	for name, size in parts do
		local part = Instance.new("Part")
		part.Name, part.Size, part.Anchored = name, size, true
		part.CFrame = CFrame.new(at)
		part.Parent = model
	end
	local humanoid = Instance.new("Humanoid")
	humanoid.MaxHealth = 100
	humanoid.Health = health
	humanoid.Parent = model
	model.Parent = bots
	table.insert(made, model)
	return model
end

local function heal(model: Model, by: number)
	local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	humanoid.Health = math.min(humanoid.Health + by, humanoid.MaxHealth)
	model:SetAttribute("Healing", true)
end

local function shown(parent: Instance?): { [string]: BasePart }
	local found: { [string]: BasePart } = {}
	for _, part in (if parent then parent:GetDescendants() else {}) :: { Instance } do
		if part:IsA("BasePart") and part.Transparency < 1 then
			found[part.Name] = part
		end
	end
	return found
end

local function world(): { [string]: BasePart }
	return shown(Workspace:FindFirstChild("SnackBreakFx"))
end

local function names(found: { [string]: BasePart }): string
	local list = {}
	for name in found do
		table.insert(list, name)
	end
	table.sort(list)
	return table.concat(list, " ")
end

-- A frame at `now`, seen by whoever has the id `mine`. Returns whether your own biscuit was bitten in it.
local function frame(now: number, mine: number?, calm: boolean?, eye: Vector3?, watching: boolean?): boolean
	return SnackBreakFx.step(now, {
		eye = eye or EYE,
		mine = mine,
		screen = screen,
		calm = calm == true,
		few = false,
		watching = watching,
	})
end

beforeEach(function()
	screen = Instance.new("Folder")
	table.insert(made, screen)
	SnackBreakFx.load(function()
		return Instance.new("Part")
	end, function() end)
	for _, id in { A, B } do
		CardFxModel.onPlayed(cards, { playerId = id, cardId = "SnackBreak" })
	end
	SnackBreakFx.refresh(cards)
end)

afterEach(function()
	SnackBreakFx.stop()
	CardFxModel.clear(cards)
	for _, thing in made do
		thing:Destroy()
	end
	table.clear(made)
end)

-- An uploaded model's face looks along -Z: the upload turns the file half round.
it("shows its face, not its plain back, beside somebody and on your own screen", function()
	for _, mine in { false, true } do
		local who = body(A, SPOT, 40)
		local id = if mine then A else nil
		frame(0, id)
		heal(who, 1.5)
		frame(1, id)
		frame(1.45, id)
		local biscuit = (if mine then shown(screen) else world()).Biscuit
		local toYou = if mine then Vector3.zAxis else (EYE - biscuit.Position).Unit -- your own one's camera looks along -Z
		expect(biscuit.CFrame.LookVector:Dot(toYou)).toBeGreaterThan(0.9)
		who:Destroy()
		frame(1.6)
	end
end)

describe("SnackBreakFx, somebody else", function()
	it("shows a biscuit beside their free arm, then a bitten one with a heart, in time with their health", function()
		local other = body(A, SPOT, 40)
		frame(0)
		expect(names(world())).toBe("")
		heal(other, 1.5)
		frame(1)
		frame(1.1)
		expect(names(world())).toBe("") -- a bite falls on a step of health: it starts a little later
		frame(1.45)
		expect(names(world())).toBe("Biscuit")
		expect(world().Biscuit.Position.X).toBeLessThan(SPOT.X - 1) -- their left, the gun is on the right
		frame(1.6)
		expect(world().Biscuit).toBeNil()
		expect(world().Heart).never.toBeNil()
		frame(1.9)
		expect(names(world())).toBe("Bitten Heart")
		frame(2.4)
		expect(names(world())).toBe("Biscuit") -- the next one
		expect(#screen:GetChildren()).toBe(0)
	end)

	it("the heart stays on its side while you run past them; only the next biscuit turns round", function()
		local other = body(A, SPOT, 40)
		local side = SPOT + Vector3.new(-12, 0, -1.05)
		local front, back = side - Vector3.zAxis * 0.3, side + Vector3.zAxis * 0.3
		frame(0)
		heal(other, 1.5)
		frame(1, nil, false, front)
		frame(1.9, nil, false, front)
		local before = world().Heart.Position
		frame(1.9, nil, false, back)
		expect((world().Heart.Position - before).Magnitude).toBeLessThan(0.3)
		frame(2.9, nil, false, back)
		expect((world().Heart.Position - before).Magnitude).toBeGreaterThan(0.6)
	end)

	it("never tells where somebody hides: nothing shows while a wall is between you", function()
		local other = body(A, SPOT, 40)
		frame(0)
		heal(other, 1.5)
		frame(1)
		frame(1.9)
		expect(names(world())).toBe("Bitten Heart")
		local wall = Instance.new("Part")
		wall.Anchored = true
		wall.Size = Vector3.new(3, 12, 1)
		wall.Position = SPOT + Vector3.new(0, 0, -6)
		wall.Parent = Workspace
		table.insert(made, wall)
		frame(1.92)
		expect(names(world())).toBe("")
		wall.CanCollide = false -- you see through foam
		frame(1.94)
		expect(names(world())).toBe("Bitten Heart")
	end)

	it("is gone in the frame the healing stops, or they are knocked out", function()
		local other = body(A, SPOT, 40)
		frame(0)
		heal(other, 1.5)
		frame(1)
		frame(1.9)
		other:SetAttribute("Healing", false)
		frame(1.92)
		expect(names(world())).toBe("")
		heal(other, 1.5)
		frame(3)
		frame(3.9)
		expect(names(world())).toBe("Bitten Heart");
		(other:FindFirstChildOfClass("Humanoid") :: Humanoid).Health = 0
		frame(3.92)
		expect(names(world())).toBe("")
	end)

	it("is not shown for another card's healing, nor once the card is gone", function()
		local other, plain = body(A, SPOT, 40), body(-7103, SPOT, 40)
		frame(0)
		heal(plain, 5)
		frame(1)
		frame(1.9)
		expect(names(world())).toBe("")
		heal(other, 1.5)
		frame(2)
		frame(2.9)
		expect(names(world())).toBe("Bitten Heart")
		CardFxModel.remove(cards, A)
		SnackBreakFx.refresh(cards)
		expect(names(world())).toBe("")
	end)

	it("shows no biscuit when the first step is all there is to heal", function()
		local other = body(A, SPOT, 98)
		frame(0)
		heal(other, 1.5)
		frame(1)
		frame(1.9)
		expect(names(world())).toBe("")
	end)

	it("stays where it was while a banana spins them", function()
		local other = body(A, SPOT, 40)
		frame(0)
		heal(other, 1.5)
		frame(1)
		frame(1.7)
		local before = world().Bitten.Position
		other:SetAttribute("SpinEndsAt", Workspace:GetServerTimeNow() + 5);
		(other:FindFirstChild("HumanoidRootPart") :: BasePart).CFrame = CFrame.new(SPOT) * CFrame.Angles(0, 2, 0)
		frame(1.8)
		expect((world().Bitten.Position - before).Magnitude).toBeLessThan(0.05)
	end)

	it("has its side from the first frame on: seen from behind it does not jump over after the wait", function()
		local other = body(A, SPOT, 40)
		local behind = SPOT + Vector3.new(0, 0, 12)
		frame(0, nil, true, behind)
		heal(other, 1.5)
		frame(1, nil, true, behind)
		local first = world().Bitten.CFrame
		frame(1.45, nil, true, behind)
		expect(world().Bitten.CFrame).toBe(first)
	end)

	it("is one still biscuit with Reduced Motion", function()
		local other = body(A, SPOT, 40)
		frame(0, nil, true)
		heal(other, 1.5)
		for _, now in { 1, 1.45, 1.6, 2.3 } do
			frame(now, nil, true)
			expect(names(world())).toBe("Bitten")
		end
	end)
end)

describe("SnackBreakFx, your own", function()
	it("waits whole for every second step of health and is bitten on that very frame, on your screen only", function()
		local me = body(A, SPOT, 40)
		frame(0, A)
		heal(me, 1.5)
		expect(frame(1, A)).toBe(false)
		expect(names(shown(screen))).toBe("Biscuit")
		expect(frame(1.62, A)).toBe(false) -- the second step is late
		expect(names(shown(screen))).toBe("Biscuit")
		heal(me, 1.5)
		expect(frame(1.64, A)).toBe(true)
		expect(shown(screen).Bitten).never.toBeNil()
		expect(shown(screen).Heart).toBeNil() -- yours is the one on your health bar
		heal(me, 1.5)
		expect(frame(2.1, A)).toBe(false)
		expect(names(shown(screen))).toBe("Bitten")
		frame(2.4, A)
		expect(names(shown(screen))).toBe("Biscuit")
		heal(me, 1.5)
		expect(frame(2.6, A)).toBe(true)
		expect(names(world())).toBe("")
	end)

	it("is on your own screen only, with its crunch: whoever you watch has the SPECTATING bar there", function()
		for _, watching in { false, true } do
			play.mockClear()
			local me = body(A, SPOT, 40)
			frame(0, A, false, nil, watching)
			heal(me, 1.5)
			frame(1, A, false, nil, watching)
			expect(#play.mock.calls).toBe(0)
			heal(me, 1.5)
			expect(frame(1.5, A, false, nil, watching)).toBe(not watching)
			expect(names(shown(screen)):find("Bitten") ~= nil).toBe(not watching)
			expect(#play.mock.calls).toBe(if watching then 0 else 1)
			me:Destroy()
			frame(1.6, A)
		end
	end)

	it("goes away by its size: a see-through part turns grey in a ViewportFrame", function()
		local me = body(A, SPOT, 40)
		frame(0, A)
		heal(me, 1.5)
		frame(1, A)
		heal(me, 1.5)
		expect(frame(1.5, A)).toBe(true)
		frame(1.9, A)
		local whole = shown(screen).Bitten.Size.X
		frame(2.18, A)
		expect(shown(screen).Bitten.Transparency).toBe(0)
		expect(shown(screen).Bitten.Size.X).toBeLessThan(whole / 2)
	end)

	it("starts where a full hand of cards ends; on a phone the cards are up at the side", function()
		local screens =
			{ Vector2.new(1264, 592), Vector2.new(1920, 1080), Vector2.new(1180, 820), Vector2.new(1024, 768) }
		for _, size in screens do
			for _, touch in { false, true } do
				local at = SnackBreakFx.place(size, touch)
				local _, _, card = CardBarModel.layout(HudModel.PLAYED_MAX, 1, size, touch)
				local left = at.X * size.X - SnackBreakFx.OWN * size.Y / 2
				expect(left).toBeGreaterThan(CardBarModel.MARGIN + card.position.X + card.size.X)
				if touch then -- a tablet has the two weapon slots and the reload box right of the cards
					local slots = WeaponBarModel.HELD_SLOT.X + WeaponBarModel.TOUCH_GAP + WeaponBarModel.SLOT.X
					expect(left).toBeGreaterThan(WeaponBarModel.TOUCH_LEFT * size.X + slots * HudModel.scale(size))
				end
				expect(at.X).toBeLessThan(0.78)
				-- under the use key's cap, which hangs out over the raised card's right side (CardBar)
				local _, _, raised = CardBarModel.layout(HudModel.PLAYED_MAX, 1, size - Vector2.new(0, 58), touch)
				local key = 58 + raised.position.Y + 38
				expect((at.Y - SnackBreakFx.OWN / 2) * size.Y).toBeGreaterThan(key)
			end
		end
		for _, size in { Vector2.new(568, 320), Vector2.new(705, 338), Vector2.new(844, 390) } do
			local middle, half = SnackBreakFx.place(size, true).X * size.X, SnackBreakFx.OWN * size.Y / 2
			expect((middle - half) / size.X).toBeGreaterThan(0.2) -- right of the stick
			expect(middle + half).toBeLessThan(0.36 * size.X - 0.045 * size.Y) -- left of Hot Spring's heart
		end
	end)

	it("does not take the first step for two when the health comes a frame after the news", function()
		local me = body(A, SPOT, 40)
		frame(0, A)
		me:SetAttribute("Healing", true)
		frame(1, A)
		heal(me, 1.5)
		expect(frame(1.02, A)).toBe(false)
		heal(me, 1.5)
		expect(frame(1.5, A)).toBe(true)
	end)

	it(
		"flashes the edge of the screen green once as it begins, not when you start to watch somebody who heals",
		function()
			local me, other = body(A, SPOT, 40), body(B, SPOT, 40)
			frame(0, A)
			heal(me, 1.5)
			heal(other, 1.5)
			frame(1, A)
			frame(1.06, A)
			expect(screen:FindFirstChild("BonkHealEdge")).never.toBeNil()
			frame(1.5, A)
			expect(screen:FindFirstChild("BonkHealEdge")).toBeNil()
			frame(1.52, B, false, nil, true)
			frame(1.56, B, false, nil, true)
			expect(screen:FindFirstChild("BonkHealEdge")).toBeNil()
			expect(names(shown(screen))).toBe("")
		end
	)

	it("does not flash while its models still load: there is no biscuit to go with it", function()
		local fresh: any = nil
		jest.isolateModules(function()
			fresh = require(Client.vfx.SnackBreakFx)
		end)
		fresh.load(function()
			return coroutine.yield()
		end, function() end)
		fresh.refresh(cards)
		local me = body(A, SPOT, 40)
		local view = { eye = EYE, mine = A, screen = screen, calm = false, few = false }
		fresh.step(0, view)
		heal(me, 1.5)
		fresh.step(1, view)
		fresh.step(1.06, view)
		expect(screen:FindFirstChild("BonkHealEdge")).toBeNil()
		fresh.stop()
	end)

	it("keeps the edge calm with Reduced Motion and leaves nothing behind when it stops", function()
		local me = body(A, SPOT, 40)
		frame(0, A, true)
		heal(me, 1.5)
		frame(1, A, true)
		frame(1.06, A, true)
		expect(screen:FindFirstChild("BonkHealEdge")).toBeNil()
		expect(names(shown(screen))).toBe("Bitten")
		SnackBreakFx.stop()
		expect(#screen:GetChildren()).toBe(0)
		expect(Workspace:FindFirstChild("SnackBreakFx")).toBeNil()
	end)
end)
