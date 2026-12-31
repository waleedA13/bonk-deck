--!strict
-- The peel everyone sees on the floor in place of the server's yellow block (#28).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterPlayer = game:GetService("StarterPlayer")
local Workspace = game:GetService("Workspace")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local jest = JestGlobals.jest

local Client = StarterPlayer.StarterPlayerScripts.Client
jest.mock(Client.sfx.Sfx, function()
	return { play = jest.fn() }
end)

local play = (require(Client.sfx.Sfx) :: any).play
local BananaPeelFx = require(Client.vfx.BananaPeelFx)
local BananaPeelLook = require(Client.vfx.BananaPeelLook)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local beforeEach = JestGlobals.beforeEach
local afterEach = JestGlobals.afterEach

local FLOOR = Vector3.new(10, 5, -20)
local made: { Instance } = {}

local function keep<T>(thing: T & Instance): T
	table.insert(made, thing)
	return thing
end

-- What the server drops (server/Movement/BananaPeels): a flat block lying on the floor point, `owner` dropped it.
local function block(at: Vector3, owner: number?): Part
	local folder = Workspace:FindFirstChild("BananaPeels")
	if folder == nil then
		local new = keep(Instance.new("Folder"))
		new.Name = "BananaPeels"
		new.Parent = Workspace
		folder = new
	end
	local part = keep(Instance.new("Part")) -- the folder may be another spec's, and stay
	part.Name = "BananaPeel"
	part.Anchored = true
	part.Size = Vector3.new(1.6, 0.3, 1.6)
	part.CFrame = CFrame.new(at + Vector3.yAxis * 0.15)
	part:SetAttribute("Owner", owner)
	part.Parent = folder
	return part
end

local function mesh(_art: BananaPeelFx.Art): BasePart
	local part = Instance.new("Part")
	part.Size = Vector3.new(2, 1.88, 2)
	return part
end

local function drawn(name: string): { BasePart }
	local found: { BasePart } = {}
	local folder = Workspace:FindFirstChild("BananaPeelFx")
	for _, part in (if folder then folder:GetChildren() else {}) :: { Instance } do
		if part.Name == name and part:IsA("BasePart") and part.Transparency < 1 then
			table.insert(found, part)
		end
	end
	return found
end

local function bot(at: Vector3, id: number): Model
	local bots = Workspace:FindFirstChild("Bots")
	if bots == nil then
		local new = keep(Instance.new("Folder"))
		new.Name = "Bots"
		new.Parent = Workspace
		bots = new
	end
	local model = keep(Instance.new("Model"))
	model:SetAttribute("BotId", id)
	local parts: { [string]: number } = { HumanoidRootPart = 3, Head = 4.5 }
	for name, up in parts do
		local part = Instance.new("Part")
		part.Name = name
		part.Anchored = true
		part.CFrame = CFrame.new(at + Vector3.yAxis * up)
		part.Parent = model
	end
	model.Parent = bots
	return model
end

local function listenHere()
	local camera = Workspace.CurrentCamera
	if camera then
		camera.CFrame = CFrame.new(FLOOR + Vector3.new(0, 5, 10))
	end
end

beforeEach(function()
	play.mockClear()
	local folder = Workspace:FindFirstChild("BananaPeels")
	if folder then
		folder:ClearAllChildren() -- another spec's peels would be drawn too
	end
end)

afterEach(function()
	BananaPeelFx.stop()
	for _, thing in made do
		thing:Destroy()
	end
	table.clear(made)
end)

describe("BananaPeelFx", function()
	it("has its two models and their picture uploaded", function()
		for _, art in { BananaPeelFx.Peel, BananaPeelFx.Star } do
			expect(art.mesh).toMatch("^rbxassetid://%d+$")
			expect(art.picture).toMatch("^rbxassetid://%d+$")
		end
	end)

	it("draws a peel on the floor where the server's block is, and hides the block", function()
		BananaPeelFx.start(mesh)
		local server = block(FLOOR)
		task.wait()
		BananaPeelFx.step(os.clock() + BananaPeelLook.LAND)
		expect(server.LocalTransparencyModifier).toBe(1)
		expect(server.Transparency).toBe(0) -- only hidden here: the server's part is not touched
		local peels = drawn("Peel")
		expect(#peels).toBe(1)
		expect(peels[1].Position.Y - peels[1].Size.Y / 2).toBeCloseTo(FLOOR.Y, 1)
		expect(peels[1].Size.X).toBeCloseTo(1.6, 2) -- a fifth smaller than the model: at its full 2 it looked too big
		expect((peels[1].Position - FLOOR).Magnitude).toBeLessThan(1.5)
	end)

	it("never touches the game", function()
		BananaPeelFx.start(mesh)
		block(FLOOR)
		task.wait()
		local peel = drawn("Peel")[1]
		expect(peel.Anchored).toBe(true)
		expect(peel.CanCollide or peel.CanQuery or peel.CanTouch).toBe(false)
	end)

	it("leaves the block in sight while there is no model: a trap is never invisible", function()
		BananaPeelFx.start(function(_art): BasePart
			error("no model")
		end)
		local server = block(FLOOR)
		task.wait()
		expect(server.LocalTransparencyModifier).toBe(0)
		expect(#drawn("Peel")).toBe(0)
	end)

	it("takes over the blocks that were there before its model came", function()
		local server = block(FLOOR)
		BananaPeelFx.start(mesh)
		task.wait()
		expect(server.LocalTransparencyModifier).toBe(1)
		expect(#drawn("Peel")).toBe(1)
	end)

	it("keeps the block in sight until the peel has been drawn once, or the first trap comes late", function()
		local drawnOnce = false
		BananaPeelFx.start(mesh, function()
			while not drawnOnce do
				task.wait()
			end
		end)
		local server = block(FLOOR)
		task.wait(0.1)
		expect(server.LocalTransparencyModifier).toBe(0)
		drawnOnce = true
		task.wait(0.1)
		expect(server.LocalTransparencyModifier).toBe(1)
		expect(#drawn("Peel")).toBe(1)
	end)

	it("drops a peel off whoever let it go, and one that lay there before just lies there", function()
		bot(FLOOR + Vector3.new(5, 0, 0), -5)
		bot(FLOOR + Vector3.new(40, 0, 0), -6)
		bot(FLOOR + Vector3.new(0, 0, 17), -8)
		BananaPeelFx.start(mesh)
		local function height(owner: number): number
			local server = block(FLOOR, owner)
			task.wait()
			BananaPeelFx.step(os.clock() - 1) -- as it was when it came
			local peel = drawn("Peel")[1]
			local up = peel.Position.Y - peel.Size.Y / 2 - FLOOR.Y
			server:Destroy()
			task.wait()
			BananaPeelFx.step(os.clock() + 2) -- gone again
			return up
		end
		expect(height(-5)).toBeGreaterThan(1)
		expect(height(-8)).toBeGreaterThan(1) -- your own dash is over before your peel comes back from the server
		expect(height(-6)).toBeCloseTo(0, 1) -- its owner is long gone from there
		expect(height(-7)).toBeCloseTo(0, 1) -- and this one's isn't in the game any more
	end)

	it("plops when a dropped peel hits the floor, and not for one that lay there before", function()
		bot(FLOOR + Vector3.new(5, 0, 0), -5)
		bot(FLOOR + Vector3.new(40, 0, 0), -6)
		listenHere()
		BananaPeelFx.start(mesh)
		block(FLOOR, -6)
		task.wait(BananaPeelLook.FALL + 0.1)
		expect(play).never.toHaveBeenCalled()
		local gone = block(FLOOR, -5)
		task.wait()
		gone:Destroy() -- somebody slipped on it while it fell
		task.wait(BananaPeelLook.FALL + 0.1)
		expect(play).never.toHaveBeenCalled()
		block(FLOOR, -5)
		task.wait(BananaPeelLook.FALL + 0.2)
		expect(play).toHaveBeenCalledTimes(1)
		expect(play.mock.calls[1][1]).toBe("BananaPlop")
	end)

	it("slips under a foot, quieter than under your own, and is silent when its time is up", function()
		listenHere()
		BananaPeelFx.start(mesh)
		local old = block(FLOOR)
		task.wait()
		old:Destroy()
		task.wait()
		BananaPeelFx.step(os.clock() + 2)
		expect(play).never.toHaveBeenCalled()
		local server = block(FLOOR)
		local victim = bot(FLOOR + Vector3.new(1, 0, 0), -3)
		task.wait()
		server:Destroy()
		victim:SetAttribute("SpinEndsAt", Workspace:GetServerTimeNow() + 1)
		task.wait()
		BananaPeelFx.step(os.clock())
		BananaPeelFx.step(os.clock() + 0.3)
		expect(play).toHaveBeenCalledTimes(1)
		expect(play.mock.calls[1][1]).toBe("BananaSlip")
		expect(play.mock.calls[1][2]).toBeLessThan(0.6)
	end)

	it("lets a peel whose time is up shrink away, and uses its part again", function()
		BananaPeelFx.start(mesh)
		local server = block(FLOOR)
		task.wait()
		server:Destroy()
		task.wait()
		BananaPeelFx.step(os.clock() + 2)
		expect(#drawn("Peel")).toBe(0)
		block(FLOOR)
		task.wait()
		expect(#drawn("Peel")).toBe(1)
		expect(#(Workspace:FindFirstChild("BananaPeelFx") :: Instance):GetChildren()).toBe(1)
	end)

	it("shoots the peel out from under whoever steps on it, and puts stars round their head", function()
		BananaPeelFx.start(mesh)
		local server = block(FLOOR)
		local victim = bot(FLOOR + Vector3.new(1, 0, 0), -3)
		bot(FLOOR + Vector3.new(6, 0, 0), -4)
		task.wait()
		server:Destroy()
		victim:SetAttribute("SpinEndsAt", Workspace:GetServerTimeNow() + 1)
		task.wait()
		local now = os.clock()
		BananaPeelFx.step(now)
		BananaPeelFx.step(now + 0.3)
		local peel = drawn("Peel")[1]
		expect((peel.Position - FLOOR).Magnitude).toBeGreaterThan(2)
		local stars = drawn("Star")
		expect(#stars).toBe(BananaPeelLook.STARS)
		for _, star in stars do
			expect((star.Position - (victim :: any).Head.Position).Magnitude).toBeLessThan(3)
		end
		BananaPeelFx.step(now + 3)
		expect(#drawn("Peel")).toBe(0)
	end)

	-- The server makes and removes that peel in one step, so its block never gets here
	it("shows the slip of somebody who got a peel right under their feet", function()
		BananaPeelFx.start(mesh)
		local victim = bot(FLOOR, -3)
		bot(FLOOR + Vector3.new(6, 0, 0), -4)
		task.wait()
		victim:SetAttribute("SpinEndsAt", Workspace:GetServerTimeNow() + 1)
		task.wait(0.15)
		BananaPeelFx.step(os.clock())
		local peels = drawn("Peel")
		expect(#peels).toBe(1)
		expect(peels[1].Position.Y).toBeGreaterThan(FLOOR.Y - 0.5)
		expect((peels[1].Position - FLOOR).Magnitude).toBeLessThan(6)
		expect(#drawn("Star")).toBe(BananaPeelLook.STARS)
	end)

	it("never throws the peel of somebody close by at your face", function()
		local camera = Workspace.CurrentCamera or keep(Instance.new("Camera"))
		local before, cameraBefore = Workspace.CurrentCamera, camera.CFrame
		Workspace.CurrentCamera = camera
		camera.CameraType = Enum.CameraType.Scriptable
		local eye = FLOOR + Vector3.new(0, 4.5, -5) -- they look along -Z, straight at you
		camera.CFrame = CFrame.lookAt(eye, FLOOR + Vector3.yAxis * 4.5)
		BananaPeelFx.start(mesh)
		local server = block(FLOOR)
		local victim = bot(FLOOR, -3)
		task.wait()
		server:Destroy()
		victim:SetAttribute("SpinEndsAt", Workspace:GetServerTimeNow() + 1)
		task.wait()
		local now, nearest, last = os.clock(), math.huge, FLOOR
		for i = 0, 10 do
			BananaPeelFx.step(now + i * BananaPeelLook.SLIP / 11)
			for _, peel in drawn("Peel") do
				last = peel.Position
				nearest = math.min(nearest, ((last - eye) * Vector3.new(1, 0, 1)).Magnitude)
			end
		end
		camera.CFrame = cameraBefore
		Workspace.CurrentCamera = before
		expect(nearest).toBeGreaterThan(4)
		expect(last.X).toBeGreaterThan(FLOOR.X + 2) -- your left: the gun is on the right
	end)

	it("throws the peel of somebody right in front of you away from you", function()
		local camera = Workspace.CurrentCamera or keep(Instance.new("Camera"))
		local before, cameraBefore = Workspace.CurrentCamera, camera.CFrame
		Workspace.CurrentCamera = camera
		camera.CameraType = Enum.CameraType.Scriptable
		local eye = FLOOR + Vector3.new(0, 4.5, -2.5) -- they look along -Z, straight at you
		camera.CFrame = CFrame.lookAt(eye, FLOOR + Vector3.yAxis * 4.5)
		BananaPeelFx.start(mesh)
		local server = block(FLOOR)
		local victim = bot(FLOOR, -3)
		task.wait()
		server:Destroy()
		victim:SetAttribute("SpinEndsAt", Workspace:GetServerTimeNow() + 1)
		task.wait()
		local now = os.clock()
		BananaPeelFx.step(now)
		BananaPeelFx.step(now + BananaPeelLook.SLIP / 2)
		local peel = drawn("Peel")[1]
		camera.CFrame = cameraBefore
		Workspace.CurrentCamera = before
		expect(peel.Position.Z).toBeGreaterThan(FLOOR.Z + 1)
	end)

	it("throws out one peel for one slip when a long frame comes in between", function()
		BananaPeelFx.start(mesh)
		local server = block(FLOOR)
		local victim = bot(FLOOR, -3)
		task.wait()
		RunService.Heartbeat:Wait() -- the slip arrives after this frame's step
		server:Destroy()
		victim:SetAttribute("SpinEndsAt", Workspace:GetServerTimeNow() + 1)
		task.defer(function() -- once the slip was heard of
			local from = os.clock()
			repeat
				local took = os.clock() - from
			until took > 0.1
		end)
		task.wait(0.15)
		expect(#drawn("Peel")).toBe(1)
	end)

	it("lets go of a body that left the world, and watches it again when it comes back", function()
		BananaPeelFx.start(mesh)
		local victim = bot(FLOOR, -3)
		local home = victim.Parent
		task.wait()
		victim.Parent = nil
		task.wait()
		victim:SetAttribute("SpinEndsAt", Workspace:GetServerTimeNow() + 1)
		task.wait(0.15)
		expect(#drawn("Peel")).toBe(0)
		victim.Parent = home
		task.wait()
		victim:SetAttribute("SpinEndsAt", Workspace:GetServerTimeNow() + 2)
		task.wait(0.15)
		expect(#drawn("Peel")).toBe(1)
	end)

	it("throws out one peel for one slip, the one that lay there", function()
		BananaPeelFx.start(mesh)
		local server = block(FLOOR)
		local victim = bot(FLOOR, -3)
		task.wait()
		server:Destroy()
		victim:SetAttribute("SpinEndsAt", Workspace:GetServerTimeNow() + 1)
		task.wait(0.15)
		BananaPeelFx.step(os.clock())
		expect(#drawn("Peel")).toBe(1)
		expect(#drawn("Star")).toBe(BananaPeelLook.STARS)
	end)

	it("takes the stars away when the spin ends", function()
		BananaPeelFx.start(mesh)
		local server = block(FLOOR)
		local victim = bot(FLOOR, -3)
		task.wait()
		server:Destroy()
		victim:SetAttribute("SpinEndsAt", Workspace:GetServerTimeNow() + 0.3) -- the server never clears it
		task.wait()
		BananaPeelFx.step(os.clock())
		expect(#drawn("Star")).toBe(BananaPeelLook.STARS)
		task.wait(0.4)
		BananaPeelFx.step(os.clock())
		expect(#drawn("Star")).toBe(0)
	end)

	it("keeps the stars clear of a Melon Head", function()
		BananaPeelFx.start(mesh)
		local function away(headScale: number): number
			local victim = bot(FLOOR, -3)
			victim:SetAttribute("HeadScale", headScale)
			local server = block(FLOOR)
			task.wait()
			server:Destroy()
			victim:SetAttribute("SpinEndsAt", Workspace:GetServerTimeNow() + 1)
			task.wait()
			local now = os.clock()
			BananaPeelFx.step(now)
			BananaPeelFx.step(now + 0.3)
			local nearest = math.huge
			for _, star in drawn("Star") do
				nearest = math.min(nearest, (star.Position - (victim :: any).Head.Position).Magnitude)
			end
			victim:Destroy()
			BananaPeelFx.step(now + 2)
			return nearest
		end
		expect(away(2)).toBeGreaterThan(away(1) * 1.8)
	end)

	-- Your view is inside the head of whoever you watch, so the stars would fly across it (Spectate hides that body)
	it("leaves the stars out over a head you look out of, and over somebody knocked out", function()
		BananaPeelFx.start(mesh)
		local function starsOver(change: (Model) -> ()): number
			local server = block(FLOOR)
			local victim = bot(FLOOR, -3)
			task.wait()
			server:Destroy()
			victim:SetAttribute("SpinEndsAt", Workspace:GetServerTimeNow() + 1)
			task.wait()
			BananaPeelFx.step(os.clock())
			change(victim)
			BananaPeelFx.step(os.clock())
			local count = #drawn("Star")
			victim:Destroy()
			BananaPeelFx.step(os.clock() + 2)
			return count
		end
		expect(starsOver(function() end)).toBe(BananaPeelLook.STARS)
		expect(starsOver(function(victim)
			(victim :: any).Head.LocalTransparencyModifier = 1
		end)).toBe(0)
		expect(starsOver(function(victim)
			victim:SetAttribute("Ragdolled", true) -- the knockout has stars of its own
		end)).toBe(0)
	end)

	it("shoots out the peel that was stepped on, not one beside it whose time was up just then", function()
		BananaPeelFx.start(mesh)
		local camera = Workspace.CurrentCamera :: Camera
		camera.CFrame = CFrame.new(FLOOR + Vector3.new(30, 5, 0)) -- a peel flies sideways from here: along Z, not to the other
		local old, stepped = block(FLOOR), block(FLOOR + Vector3.new(6, 0, 0))
		local victim = bot(FLOOR + Vector3.new(6, 0, 0), -3)
		task.wait()
		-- as the server does it in one step: the newest first
		stepped:Destroy()
		old:Destroy()
		victim:SetAttribute("SpinEndsAt", Workspace:GetServerTimeNow() + 1)
		task.wait()
		local now = os.clock()
		BananaPeelFx.step(now)
		BananaPeelFx.step(now + 0.2)
		local flying = 0
		for _, peel in drawn("Peel") do
			if peel.Position.Y > FLOOR.Y + 2 then
				flying += 1
				expect(peel.Position.X).toBeCloseTo(FLOOR.X + 6, 0)
			end
		end
		expect(flying).toBe(1)
	end)

	it("only shrinks a peel that runs out beside somebody still spinning from another one", function()
		BananaPeelFx.start(mesh)
		local first, second = block(FLOOR), block(FLOOR + Vector3.new(3, 0, 0))
		local victim = bot(FLOOR, -3)
		task.wait()
		first:Destroy()
		victim:SetAttribute("SpinEndsAt", Workspace:GetServerTimeNow() + 5)
		task.wait()
		BananaPeelFx.step(os.clock())
		BananaPeelFx.step(os.clock() + 1) -- the first one is gone
		second:Destroy()
		task.wait()
		local now = os.clock()
		BananaPeelFx.step(now)
		BananaPeelFx.step(now + 0.4) -- one that is slipped on is still in the air then
		expect(#drawn("Peel")).toBe(0)
	end)

	it("draws nothing when it is stopped while its model loads", function()
		BananaPeelFx.start(function(art): BasePart
			task.wait(0.1)
			return mesh(art)
		end)
		local server = block(FLOOR)
		BananaPeelFx.stop()
		task.wait(0.4)
		expect(server.LocalTransparencyModifier).toBe(0)
		expect(Workspace:FindFirstChild("BananaPeelFx")).toBeNil()
	end)

	it("leaves nothing behind", function()
		BananaPeelFx.start(mesh)
		local server = block(FLOOR)
		task.wait()
		BananaPeelFx.stop()
		expect(Workspace:FindFirstChild("BananaPeelFx")).toBeNil()
		expect(server.LocalTransparencyModifier).toBe(0)
	end)
end)
