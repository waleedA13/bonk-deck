--!strict
-- What the Kitchen pieces draw (#102): each warning is the server's box and time, frozen feet show for as long as the
-- server holds them, and a round that ends drops what hasn't happened.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local Workspace = game:GetService("Workspace")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local describe, it, expect, beforeEach, afterEach =
	JestGlobals.describe, JestGlobals.it, JestGlobals.expect, JestGlobals.beforeEach, JestGlobals.afterEach

local Config = require(ReplicatedStorage.Shared.Config)
local Sfx = require(StarterPlayer.StarterPlayerScripts.Client.sfx.Sfx)
local HazardFx = require(StarterPlayer.StarterPlayerScripts.Client.vfx.HazardFx)
local KitchenFx = require(StarterPlayer.StarterPlayerScripts.Client.vfx.KitchenFx)
local KitchenFxModel = require(StarterPlayer.StarterPlayerScripts.Client.vfx.KitchenFxModel)
local ScreenEdge = require(StarterPlayer.StarterPlayerScripts.Client.vfx.ScreenEdge)

local AT = Vector3.new(1500, 200, 1700) -- the middle of the tray, away from any map
local SPOT = AT + Vector3.new(-10, 0, 34)
local COLD = AT + Vector3.new(-60, 12, 40) -- the middle of the cold zone's box
local COLD_SIZE = Vector3.new(29, 24, 18)
local WHITE = Color3.new(1, 1, 1)
local STAND = Config.Toaster.StandSeconds

local made: { Instance } = {}
local cameraBefore: CFrame
local heard: { string } = {} -- the sounds asked for
local silenced: { string } = {} -- the sounds cut short
local play, cut, still = Sfx.play, Sfx.cut, KitchenFx.still
local me, screen, touch = KitchenFx.me, KitchenFx.screen, HazardFx.touch

local function part(name: string, size: Vector3, position: Vector3, parent: Instance): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.Position = position
	p.Parent = parent
	return p
end

local function attachment(name: string, to: BasePart, world: CFrame)
	local a = Instance.new("Attachment")
	a.Name = name
	a.Parent = to
	a.WorldCFrame = world
end

-- A map with a folder of art, which stands beside the tagged parts and not under them, as in the real one.
local function map(): (Model, Folder)
	local model = Instance.new("Model")
	model.Name = "SpecKitchen"
	local art = Instance.new("Folder")
	art.Name = "04_Dressing"
	art.Parent = model
	model.Parent = Workspace
	table.insert(made, model)
	return model, art
end

-- The toaster as the map has it (HANDOFF section 6): a box with its tray in front of it.
local function toaster(): Part
	local box = part("Toaster", Vector3.new(27, 19, 17), AT + Vector3.new(-0.5, 9.5, -13.5), Workspace)
	attachment("Plate", box, CFrame.new(AT))
	attachment("Target", box, CFrame.new(SPOT))
	box:SetAttribute("Kind", "Toaster")
	table.insert(made, box)
	CollectionService:AddTag(box, "Interactive")
	return box
end

local function fridge(): Part
	local box = part("FridgeDoor", COLD_SIZE, COLD, Workspace)
	box.CanCollide, box.CanQuery, box.CanTouch = false, false, false
	local back = COLD - Vector3.new(14.5, 0, 0)
	attachment("Blast", box, CFrame.lookAt(back, back + Vector3.xAxis))
	box:SetAttribute("Kind", "FridgeDoor")
	table.insert(made, box)
	CollectionService:AddTag(box, "Interactive")
	return box
end

local function bot(id: number, floor: Vector3): Model
	local folder = Workspace:FindFirstChild("Bots")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "Bots"
		folder.Parent = Workspace
		table.insert(made, folder)
	end
	local model = Instance.new("Model")
	model.Name = `Bot{id}`
	model:SetAttribute("BotId", id)
	local root =
		part("HumanoidRootPart", Vector3.new(2, 2, 1), floor + Vector3.new(0, Config.Push.StandHeight, 0), model)
	model.PrimaryPart = root
	model.Parent = folder
	table.insert(made, model)
	return model
end

local function human(model: Model): Humanoid
	local humanoid = Instance.new("Humanoid")
	humanoid.HipHeight = Config.Push.StandHeight - 1
	humanoid.Parent = model
	return humanoid
end

-- Makes you the fighter `id`. Returns what your screen's edges are drawn in.
local function you(id: number): Instance
	local gui = Instance.new("Folder")
	table.insert(made, gui)
	KitchenFx.screen = function(): Instance?
		return gui
	end
	KitchenFx.me = function(): number?
		return id
	end
	return gui
end

local function camera(position: Vector3)
	(Workspace.CurrentCamera :: Camera).CFrame = CFrame.new(position)
end

local function rig(id: string): Instance?
	local folder = Workspace:FindFirstChild(KitchenFx.FOLDER_NAME)
	return folder and folder:FindFirstChild(id)
end

local function shapes(id: string): { [string]: any }
	local anchor = rig(id)
	local found = {}
	if anchor then
		for _, child in anchor:GetChildren() do
			if child:IsA("HandleAdornment") then
				found[child.Name] = child
			end
		end
	end
	return found
end

local function visible(id: string, name: string): boolean
	local shape = shapes(id)[name]
	return shape ~= nil and shape.Visible
end

-- The solid parts called `kind` that are in the world now.
local function solids(id: string, kind: string): { BasePart }
	local found = {}
	local anchor = rig(id)
	if anchor then
		for _, child in anchor:GetChildren() do
			if child:IsA("BasePart") and child.Transparency < 1 and child.Name:find(`^{kind}`) then
				table.insert(found, child)
			end
		end
	end
	return found
end

local function shownShards(): number
	return #solids("FridgeDoor", "Shard")
end

local function shown(id: string): boolean
	for _, shape in shapes(id) do
		if shape.Visible then
			return true
		end
	end
	return #solids(id, "") > 0
end

-- How far a shape on the cold zone's floor reaches from the fridge.
local function reach(name: string): number
	local shape = shapes("FridgeDoor")[name]
	return -shape.CFrame.Z + shape.Size.Z / 2
end

local function fired(at: number, combatant: number?)
	KitchenFx.onToaster({
		pieceId = "Toaster",
		combatantId = combatant or 1,
		firedAt = at,
		target = SPOT,
		landsAt = at + 0.77,
		readyAt = at + 4,
	}, at)
end

local function blast(at: number, now: number?)
	KitchenFx.onFridge({
		pieceId = "FridgeDoor",
		warnedAt = at - Config.Fridge.WarnSeconds,
		blastsAt = at,
		freezeSeconds = Config.Fridge.FreezeSeconds,
	}, now or at - Config.Fridge.WarnSeconds)
end

local function brightness(color: Color3): number
	return color.R + color.G + color.B
end

beforeEach(function()
	cameraBefore = (Workspace.CurrentCamera :: Camera).CFrame
	camera(AT + Vector3.new(-20, 5, 20))
	Sfx.play = function(name: string): boolean
		table.insert(heard, name)
		return true
	end
	Sfx.cut = function(name: string)
		table.insert(silenced, name)
	end
	KitchenFx.still = function() -- whatever this computer's own setting is
		return false
	end
end)

afterEach(function()
	KitchenFx.stop()
	Sfx.play, Sfx.cut, KitchenFx.still = play, cut, still
	KitchenFx.me, KitchenFx.screen, HazardFx.touch = me, screen, touch
	table.clear(heard)
	table.clear(silenced);
	(Workspace.CurrentCamera :: Camera).CFrame = cameraBefore
	for _, instance in made do
		instance:Destroy()
	end
	table.clear(made)
end)

describe("KitchenFx toaster, its tray", function()
	local RAW = Color3.fromRGB(240, 230, 220)

	local function dressed(state: string?): (Part, Part, Part)
		local model, art = map()
		local box = toaster()
		box.Parent = model
		local tray = part(KitchenFx.ART.Tray, Vector3.new(9, 0.1, 9), AT, art)
		local rods = part(KitchenFx.ART.Rods, Vector3.new(20, 2, 0.2), AT + Vector3.new(0, 4, -5), art)
		tray.Color, rods.Color = RAW, Color3.fromRGB(168, 100, 96)
		box:SetAttribute("Tray", state)
		KitchenFx.attach(box)
		return box, tray, rods
	end

	it("is lit when it works, dim while it waits and dark when it is off, or before the first round", function()
		local box, tray, rods = dressed("Ready")
		local lit, litRods = brightness(tray.Color), brightness(rods.Color)
		box:SetAttribute("Tray", "Wait")
		KitchenFx.refresh()
		local dim, dimRods = brightness(tray.Color), brightness(rods.Color)
		box:SetAttribute("Tray", "Off")
		KitchenFx.refresh()
		local dark, darkRods = brightness(tray.Color), brightness(rods.Color)
		expect(lit).toBeGreaterThan(brightness(RAW) * 0.95)
		expect(dim).toBeLessThan(lit * 0.7)
		expect(dark).toBeLessThan(dim * 0.7)
		expect(dimRods).toBeLessThan(litRods * 0.8)
		expect(darkRods).toBeLessThan(dimRods * 0.7)
		box:SetAttribute("Tray", nil)
		KitchenFx.refresh()
		expect(brightness(tray.Color)).toBeCloseTo(dark)
	end)

	it("follows the server's attribute by itself", function()
		local box, tray = dressed("Ready")
		local lit = brightness(tray.Color)
		box:SetAttribute("Tray", "Off")
		task.wait()
		expect(brightness(tray.Color)).toBeLessThan(lit * 0.5)
	end)

	it("dresses a tray that streams in after its toaster, and gives the art its own colours back", function()
		local model, art = map()
		local box = toaster()
		box.Parent = model
		box:SetAttribute("Tray", "Off")
		KitchenFx.attach(box)
		local tray = Instance.new("Part")
		tray.Name = KitchenFx.ART.Tray
		tray.Anchored = true
		tray.Color = RAW
		tray.Parent = art
		task.wait()
		expect(brightness(tray.Color)).toBeLessThan(brightness(RAW) * 0.5)
		KitchenFx.stop()
		expect(tray.Color:ToHex()).toBe(RAW:ToHex())
	end)

	it("keeps the art's own colour when a dimmed tray streams out and back in", function()
		local _, tray = dressed("Wait")
		local art, dim = tray.Parent, tray.Color:ToHex()
		tray.Parent = nil
		tray.Parent = art
		expect(tray.Color:ToHex()).toBe(dim)
		KitchenFx.stop()
		expect(tray.Color:ToHex()).toBe(RAW:ToHex())
	end)

	it("leaves nothing running on a tray whose toaster streams out while someone stands on it", function()
		local box, tray, rods = dressed("Ready")
		local rest = rods.Color:ToHex()
		human(bot(-741, AT))
		local gui = you(-741)
		box:SetAttribute("PopsFor", -741)
		KitchenFx.onStand(box, 100, 99.4)
		KitchenFx.step(99.7)
		expect(gui:FindFirstChild("BonkThrowEdge")).never.toBe(nil)
		KitchenFx.detach(box)
		KitchenFx.step(99.9)
		expect(gui:FindFirstChild("BonkThrowEdge")).toBe(nil)
		expect(rods.Color:ToHex()).toBe(rest)
		expect(shown("Toaster")).toBe(false)
		expect(silenced).toEqual({ "ToasterCoils" })
		KitchenFx.step(100.5)
		expect(tray.Color:ToHex()).toBe(RAW:ToHex())
		task.wait(0.1)
		expect(tray.Color:ToHex()).toBe(RAW:ToHex())
	end)

	it("heats its rods up to the pop, and cools them when the player steps off", function()
		local box, _, rods = dressed("Ready")
		local rest = brightness(rods.Color)
		KitchenFx.onStand(box, 100, 100 - STAND)
		KitchenFx.step(100 - STAND / 2)
		local warm = brightness(rods.Color)
		KitchenFx.step(99.99)
		local hot = brightness(rods.Color)
		expect(warm).toBeGreaterThan(rest * 1.1)
		expect(hot).toBeGreaterThan(warm * 1.1)
		KitchenFx.onStand(box, 0, 99.995)
		expect(brightness(rods.Color)).toBeCloseTo(rest, 2)
	end)
end)

describe("KitchenFx toaster, standing on it", function()
	it("raises a hoop round the tray by the pop: the player on it sees neither the floor nor the rods", function()
		local box = toaster()
		KitchenFx.onStand(box, 100, 100 - STAND)
		local function top(): number
			local cap = shapes("Toaster").HoopCap
			return cap.CFrame.Y + cap.Height / 2
		end
		KitchenFx.step(100 - STAND * 0.75)
		local early = top()
		KitchenFx.step(99.99)
		expect(visible("Toaster", "Hoop")).toBe(true)
		expect(top()).toBeGreaterThan(early + 0.8)
		expect(top()).toBeLessThan(2.6) -- under the eyes of the smallest player
		KitchenFx.onStand(box, 0, 99.99)
		expect(visible("Toaster", "Hoop")).toBe(false)
	end)

	it("closes a frame in on the screen of the player on the tray, and on nobody else's", function()
		local box, first, second = toaster(), bot(-741, AT), bot(-742, AT + Vector3.new(1, 0, 0))
		human(first)
		human(second)
		local gui = you(-741)
		box:SetAttribute("PopsFor", -741)
		KitchenFx.onStand(box, 100, 100 - STAND)
		KitchenFx.step(99.8)
		expect(gui:FindFirstChild("BonkThrowEdge")).never.toBe(nil)
		KitchenFx.onStand(box, 0, 99.95) -- stepped off
		expect(gui:FindFirstChild("BonkThrowEdge")).toBe(nil)
		KitchenFx.onStand(box, 101, 101 - STAND)
		KitchenFx.step(100.8)
		first:PivotTo(CFrame.new(AT + Vector3.new(12, Config.Push.StandHeight, 0))) -- before the server says so
		KitchenFx.step(100.9)
		expect(gui:FindFirstChild("BonkThrowEdge")).toBe(nil)
	end)

	it("shows the frame only to the one the server names, however many stand there", function()
		local box = toaster()
		for i, id in { -741, -742, -743 } do
			human(bot(id, AT + Vector3.new(i - 2, 0, 0)))
		end
		local function framed(id: number, t: number): boolean
			local gui = you(id)
			KitchenFx.step(t)
			return gui:FindFirstChild("BonkThrowEdge") ~= nil
		end
		box:SetAttribute("PopsFor", -741)
		KitchenFx.onStand(box, 100, 100 - STAND)
		expect(framed(-742, 99.7)).toBe(false) -- already there when the time for the first one arrived
		expect(framed(-741, 99.75)).toBe(true)
		expect(framed(-743, 99.8)).toBe(false)
		box:SetAttribute("PopsFor", -742) -- the first one steps off
		KitchenFx.onStand(box, 100.3, 99.9)
		expect(framed(-743, 100)).toBe(false)
		expect(framed(-741, 100.05)).toBe(false) -- back on it
		expect(framed(-742, 100.1)).toBe(true)
		box:SetAttribute("PopsFor", nil)
		KitchenFx.me = function(): number?
			return nil
		end
		KitchenFx.step(100.15) -- nobody named, and nobody to be
	end)

	it("shows no frame to a player who lies knocked out on the tray, or hangs over it", function()
		local box, body = toaster(), bot(-741, AT)
		local humanoid = human(body)
		local gui = you(-741)
		box:SetAttribute("PopsFor", -741)
		humanoid.Health = 0
		KitchenFx.onStand(box, 100, 100 - STAND)
		KitchenFx.step(99.8)
		expect(gui:FindFirstChild("BonkThrowEdge")).toBe(nil)
		KitchenFx.onStand(box, 0, 99.9)
		humanoid.Health = humanoid.MaxHealth
		body:PivotTo(CFrame.new(AT + Vector3.new(0, Config.Push.StandHeight + 3, 0)))
		KitchenFx.onStand(box, 101, 101 - STAND)
		KitchenFx.step(100.8)
		expect(gui:FindFirstChild("BonkThrowEdge")).toBe(nil)
	end)

	it("follows the toaster's own PopsAt, and one that was set before the toaster came", function()
		local box = toaster()
		box.Parent = (map())
		box:SetAttribute("PopsAt", Workspace:GetServerTimeNow() + 5)
		KitchenFx.attach(box)
		KitchenFx.step(Workspace:GetServerTimeNow() + 4.8)
		expect(visible("Toaster", "LineFront")).toBe(true)
		box:SetAttribute("PopsAt", 0)
		task.wait()
		expect(shown("Toaster")).toBe(false)
	end)

	it("closes a square on the middle of the tray by the pop", function()
		local box = toaster()
		KitchenFx.onStand(box, 100, 100 - STAND)
		expect(shapes("Toaster").LineFront.Size.X).toBeCloseTo(Config.Toaster.TraySize)
		KitchenFx.step(100 - STAND / 2)
		local found = shapes("Toaster")
		expect(found.LineFront.Size.X).toBeCloseTo(Config.Toaster.TraySize / 2)
		expect(found.LineLeft.Visible).toBe(true)
		expect(found.LineRight.CFrame.X).toBeCloseTo(-found.LineLeft.CFrame.X)
		KitchenFx.step(99.999)
		expect(shapes("Toaster").LineFront.Size.X).toBeLessThan(0.1)
	end)

	it("is gone at once when the player steps off, with its sound", function()
		local box = toaster()
		KitchenFx.onStand(box, 100, 100 - STAND)
		expect(heard).toEqual({ "ToasterCoils" })
		KitchenFx.step(99.8)
		KitchenFx.onStand(box, 0, 99.8)
		expect(shown("Toaster")).toBe(false)
		expect(silenced).toEqual({ "ToasterCoils" })
		KitchenFx.step(100.1)
		expect(shown("Toaster")).toBe(false)
	end)

	it("starts over for a stand that starts over", function()
		local box = toaster()
		KitchenFx.onStand(box, 100, 100 - STAND)
		KitchenFx.step(99.9)
		KitchenFx.onStand(box, 100 + STAND, 100)
		expect(shapes("Toaster").LineFront.Size.X).toBeCloseTo(Config.Toaster.TraySize)
		expect(silenced).toEqual({ "ToasterCoils" }) -- the first hum doesn't run on under the second
		expect(heard).toEqual({ "ToasterCoils", "ToasterCoils" })
	end)

	it("never throws by itself: only the server's event pops the toast", function()
		local box = toaster()
		KitchenFx.onStand(box, 100, 100 - STAND)
		KitchenFx.step(100.05)
		expect(#solids("Toaster", "Toast")).toBe(0)
		expect(visible("Toaster", "Hoop1")).toBe(false)
		KitchenFx.step(101)
		expect(shown("Toaster")).toBe(false)
	end)
end)

describe("KitchenFx toaster, the throw", function()
	it("flashes the tray, then sends hoops the way the player goes", function()
		toaster()
		fired(100)
		KitchenFx.step(100.02)
		expect(visible("Toaster", "Flash")).toBe(true)
		expect(shapes("Toaster").Flash.Size.X).toBeCloseTo(Config.Toaster.TraySize)
		expect(shapes("Toaster").Flash.Color3).toBe(WHITE)
		KitchenFx.step(100.28)
		expect(visible("Toaster", "Flash")).toBe(false)
		local hoop = shapes("Toaster").Hoop1
		expect(hoop.Visible).toBe(true)
		expect(hoop.CFrame.Y).toBeGreaterThan(Config.Toaster.Rise * 0.8)
		expect(hoop.CFrame.Y).toBeLessThan(Config.Toaster.Rise + 1)
		local anchor = rig("Toaster") :: Part
		local out = (anchor.CFrame * hoop.CFrame).Position - AT
		expect(Vector3.new(out.X, 0, out.Z).Unit:Dot((SPOT - AT).Unit)).toBeGreaterThan(0.98)
	end)

	it("pops a slice of toast out of the slot over the tray, and clears up after itself", function()
		local box = toaster()
		fired(100)
		KitchenFx.step(100.01)
		KitchenFx.step(100 + KitchenFxModel.TOAST_SECONDS / 2)
		local slice = solids("Toaster", "Toast")
		expect(#slice).toBe(KitchenFxModel.TOAST_PARTS)
		local top = box.Position.Y + box.Size.Y / 2
		for _, piece in slice do
			expect(piece.Position.Y).toBeGreaterThan(top + 4)
			expect(math.abs(piece.Position.X - box.Position.X)).toBeLessThan(2) -- its shoulders
			expect(piece.Position.Z).toBeGreaterThan(box.Position.Z) -- the slot on the tray's side
			expect(piece.Position.Z).toBeLessThan(box.Position.Z + box.Size.Z / 2)
		end
		KitchenFx.step(100 + KitchenFxModel.TOAST_SECONDS + 0.5)
		expect(shown("Toaster")).toBe(false)
	end)

	it("finishes a throw whose toaster streams out", function()
		local box = toaster()
		KitchenFx.attach(box)
		fired(100)
		KitchenFx.detach(box) -- before its first frame
		KitchenFx.step(100.3)
		expect(#solids("Toaster", "Toast")).toBe(KitchenFxModel.TOAST_PARTS)
		KitchenFx.step(102)
		expect(shown("Toaster")).toBe(false)
	end)

	it("flashes on a client that hears of the pop a moment late, and gives no late pop long after it", function()
		toaster()
		local payload =
			{ pieceId = "Toaster", combatantId = 1, firedAt = 100, target = SPOT, landsAt = 100.77, readyAt = 104 }
		KitchenFx.onToaster(payload, 100.12)
		KitchenFx.step(100.13)
		expect(visible("Toaster", "Flash")).toBe(true)
		expect(heard).toEqual({ "ToasterPop" })
		KitchenFx.step(102)
		KitchenFx.onToaster(payload, 100.6)
		KitchenFx.step(100.62)
		expect(#solids("Toaster", "")).toBe(0)
		expect(heard).toEqual({ "ToasterPop" })
	end)

	it("throws bits of toast off the tray and rolls a ring of cloud out, each with an ink edge", function()
		toaster()
		fired(100)
		KitchenFx.step(100.01)
		KitchenFx.step(100.15)
		expect(#solids("Toaster", "Lump")).toBeGreaterThan(5)
		expect(#solids("Toaster", "Edge")).toBe(#solids("Toaster", "Lump"))
		local bits = solids("Toaster", "Chunk")
		expect(#bits).toBeGreaterThan(3)
		for _, bit in bits do
			local lines = bit:FindFirstChildOfClass("SelectionBox") :: SelectionBox
			expect(lines.Visible).toBe(true)
			-- As thin as the bit is small: with one thickness for all, a shrinking bit ends as a black cage.
			expect(lines.LineThickness).toBeLessThan(0.1 * math.min(bit.Size.X, bit.Size.Y, bit.Size.Z))
		end
		KitchenFx.step(100.8)
		for _, d in (rig("Toaster") :: Instance):GetDescendants() do
			if d:IsA("SelectionBox") then
				expect(d.Visible).toBe(false) -- no lines left round nothing
			end
		end
	end)

	it("pops with its sound, and takes over from the stand's warning", function()
		local box = toaster()
		KitchenFx.onStand(box, 100, 100 - STAND)
		KitchenFx.step(99.98)
		fired(100)
		KitchenFx.step(100)
		KitchenFx.onStand(box, 0, 100.01) -- the attribute can come after the event
		KitchenFx.step(100.02)
		expect(heard).toEqual({ "ToasterCoils", "ToasterPop" })
		expect(silenced).toEqual({ "ToasterCoils" })
		expect(visible("Toaster", "Flash")).toBe(true)
		expect(visible("Toaster", "LineFront")).toBe(false)
	end)
end)

describe("KitchenFx toaster, where the player lands", function()
	it("closes a ring on the spot by the landing", function()
		toaster()
		fired(100)
		expect(shapes("ToasterSpot").Rim.Radius).toBeCloseTo(KitchenFx.SPOT)
		expect(shapes("ToasterSpot").Line.Radius).toBeCloseTo(KitchenFx.SPOT)
		KitchenFx.step(100.385)
		expect(shapes("ToasterSpot").Line.Radius).toBeCloseTo(KitchenFx.SPOT / 2, 1)
		KitchenFx.step(100.769)
		expect(shapes("ToasterSpot").Line.Radius).toBeLessThan(0.1)
		KitchenFx.step(102)
		expect(shown("ToasterSpot")).toBe(false)
	end)

	it("lies on the floor there is: the plate stands a little over the counter", function()
		toaster()
		table.insert(made, part("Disc", Vector3.new(25, 1, 25), SPOT + Vector3.new(0, -0.35, 0), Workspace))
		fired(100)
		expect((rig("ToasterSpot") :: Part).Position.Y).toBeCloseTo(SPOT.Y + 0.15, 2)
	end)

	it("shows even when the toaster itself is not streamed in", function()
		fired(100)
		expect(visible("ToasterSpot", "Rim")).toBe(true)
		expect(rig("Toaster")).toBe(nil)
	end)

	it("puffs under a player who came down, and not when nobody did", function()
		toaster()
		fired(100, -731)
		KitchenFx.step(100.78)
		KitchenFx.step(100.9)
		expect(#solids("ToasterSpot", "Lump")).toBe(0)
		bot(-731, SPOT)
		fired(200, -731)
		KitchenFx.step(200.78)
		KitchenFx.step(200.9)
		expect(#solids("ToasterSpot", "Lump")).toBeGreaterThan(3)
	end)

	it("waits for a player who comes down late: their throw starts when they hear of it", function()
		toaster()
		local thrown = bot(-731, SPOT + Vector3.new(6, 5, -6))
		fired(100, -731)
		KitchenFx.step(100.78)
		KitchenFx.step(100.85)
		expect(#solids("ToasterSpot", "Lump")).toBe(0)
		thrown:PivotTo(CFrame.new(SPOT + Vector3.new(1, 7, 0))) -- over the spot, still in the air
		KitchenFx.step(100.9)
		KitchenFx.step(100.95)
		expect(#solids("ToasterSpot", "Lump")).toBe(0)
		thrown:PivotTo(CFrame.new(SPOT + Vector3.new(0, Config.Push.StandHeight, 0)))
		KitchenFx.step(101)
		KitchenFx.step(101.1)
		expect(#solids("ToasterSpot", "Lump")).toBeGreaterThan(3)
		KitchenFx.step(102)
		expect(shown("ToasterSpot")).toBe(false)
	end)
end)

describe("KitchenFx fridge", function()
	it("rims the server's box from the start and fills it with frost exactly by the blast", function()
		fridge()
		blast(100)
		expect(reach("RimFront")).toBeCloseTo(29, 1)
		local left, right = shapes("FridgeDoor").RimLeft, shapes("FridgeDoor").RimRight
		expect(left.CFrame.X - left.Size.X / 2).toBeCloseTo(-9, 1)
		expect(right.CFrame.X + right.Size.X / 2).toBeCloseTo(9, 1)
		KitchenFx.step(100 - Config.Fridge.WarnSeconds / 2)
		for i = 1, KitchenFxModel.STRIPS do
			expect(reach(`Frost{i}`)).toBeGreaterThan(29 * 0.4)
			expect(reach(`Frost{i}`)).toBeLessThan(29 * 0.6)
		end
		KitchenFx.step(99.999)
		for i = 1, KitchenFxModel.STRIPS do
			expect(reach(`Frost{i}`)).toBeCloseTo(29, 0)
		end
	end)

	it("lies on the box's floor and starts at the fridge", function()
		fridge()
		blast(100)
		local anchor = rig("FridgeDoor") :: Part
		expect((anchor.Position - (COLD - Vector3.new(14.5, 12, 0))).Magnitude).toBeLessThan(0.01)
		expect(anchor.CFrame.LookVector:Dot(Vector3.xAxis)).toBeCloseTo(1)
	end)

	it("covers the zone's whole width, with no gap between two strips", function()
		fridge()
		blast(100)
		KitchenFx.step(99)
		local edges = {}
		for i = 1, KitchenFxModel.STRIPS do
			local strip = shapes("FridgeDoor")[`Frost{i}`]
			table.insert(edges, { strip.CFrame.X - strip.Size.X / 2, strip.CFrame.X + strip.Size.X / 2 })
		end
		table.sort(edges, function(a, b)
			return a[1] < b[1]
		end)
		expect(edges[1][1]).toBeCloseTo(-9, 1)
		expect(edges[#edges][2]).toBeCloseTo(9, 1)
		for i = 2, #edges do
			expect(edges[i][1]).toBeLessThan(edges[i - 1][2])
		end
	end)

	it("draws only thin lines over everything: the frost never hides who stands on it", function()
		fridge()
		blast(100)
		KitchenFx.step(99)
		for name, shape in shapes("FridgeDoor") do
			expect(shape.AlwaysOnTop).toBe(name:find("^Rim") ~= nil or name:find("^Line") ~= nil)
		end
	end)

	it("lets go of a fridge that streams out mid-warning: its lamp keeps the map's own colour", function()
		local model, art = map()
		local box = fridge()
		box.Parent = model
		local lamp = part(KitchenFx.ART.Lamp, Vector3.new(6, 1, 1), COLD, art)
		lamp.Color = Color3.fromRGB(90, 100, 110)
		KitchenFx.attach(box)
		blast(100)
		KitchenFx.step(99.9)
		expect(lamp.Color:ToHex()).never.toBe("5a646e")
		KitchenFx.detach(box)
		expect(shown("FridgeDoor")).toBe(false)
		expect(silenced).toEqual({ "FridgeFans" })
		KitchenFx.step(99.95)
		KitchenFx.attach(box) -- back again
		blast(200)
		KitchenFx.step(199.9)
		KitchenFx.step(203)
		expect(lamp.Color:ToHex()).toBe("5a646e")
	end)

	it("lets go of a fridge without a lamp too", function()
		local box = fridge()
		KitchenFx.attach(box)
		blast(100)
		KitchenFx.step(99)
		expect(shown("FridgeDoor")).toBe(true)
		KitchenFx.detach(box)
		KitchenFx.step(99.1)
		expect(shown("FridgeDoor")).toBe(false)
		expect(silenced).toEqual({ "FridgeFans" })
	end)

	it("keeps the ice on held feet when the fridge streams out after its blast, and leaves the lamp alone", function()
		local model, art = map()
		local box = fridge()
		box.Parent = model
		local lamp = part(KitchenFx.ART.Lamp, Vector3.new(6, 1, 1), COLD, art)
		lamp.Color = Color3.fromRGB(90, 100, 110)
		KitchenFx.attach(box)
		local body = bot(-741, COLD - Vector3.new(0, 12, 0))
		blast(100)
		KitchenFx.step(100.01)
		body:SetAttribute("FrozenUntil", 100.75)
		KitchenFx.step(100.2)
		KitchenFx.detach(box)
		KitchenFx.step(100.3)
		expect(shown("Ice-741")).toBe(true)
		expect(lamp.Color:ToHex()).toBe("5a646e")
	end)

	it("hands your screen's ice over to the freeze without a gap when it comes with lag", function()
		fridge()
		local body, gui = bot(-741, COLD - Vector3.new(0, 12, 0)), you(-741)
		blast(100)
		KitchenFx.step(99.95)
		local function ice(): number
			local corner = gui:FindFirstChild("Corner1", true)
			return if corner then (corner :: Frame).Size.Y.Scale / ScreenEdge.CORNER else 0
		end
		local warned = ice()
		for step = 1, 40 do
			local t = 100 + step * 0.01
			if step == 18 then
				body:SetAttribute("FrozenUntil", 100.75)
			end
			KitchenFx.step(t)
			expect(ice()).toBeGreaterThan(warned * 0.75)
		end
		expect(ice()).toBeCloseTo(1)
	end)

	it("pushes a wall of ice along behind the frost's front, for players who see the floor edge-on", function()
		fridge()
		blast(100)
		KitchenFx.step(99)
		local wall = solids("FridgeDoor", "Shard")
		expect(#wall).toBe(KitchenFxModel.STRIPS)
		expect(#solids("FridgeDoor", "InkShard")).toBe(#wall)
		for _, tooth in wall do
			expect(math.abs(tooth.Position.X - (COLD.X - 14.5 + 29 * 0.6))).toBeLessThan(5)
			expect(tooth.Position.Y).toBeGreaterThan(COLD.Y - 12)
		end
	end)

	it("stands in more than one blue, so the ice shows in front of the pale fridge", function()
		fridge()
		blast(100)
		for _, t in { 99, 100.2 } do
			KitchenFx.step(t)
			local dark, pale = math.huge, 0
			for _, shard in solids("FridgeDoor", "Shard") do
				dark = math.min(dark, brightness(shard.Color))
				pale = math.max(pale, brightness(shard.Color))
			end
			expect(dark).toBeLessThan(pale * 0.9)
		end
	end)

	it("steps from deep blue near the fridge to pale at its front, with no gap between, until feet are free", function()
		fridge()
		blast(100)
		for _, t in { 98, 99.5, 100.2, 100.6 } do
			KitchenFx.step(t)
			for i = 1, KitchenFxModel.STRIPS do
				local all = shapes("FridgeDoor")
				local deep, mid, frost = all[`Deep{i}`], all[`Mid{i}`], all[`Frost{i}`]
				expect(deep.Visible and mid.Visible and frost.Visible).toBe(true)
				expect(brightness(deep.Color3)).toBeLessThan(brightness(mid.Color3) * 0.85)
				expect(brightness(mid.Color3)).toBeLessThan(brightness(frost.Color3) * 0.95)
				expect(reach(`Mid{i}`)).toBeGreaterThan(reach(`Deep{i}`) + 1)
				expect(reach(`Frost{i}`)).toBeGreaterThan(reach(`Mid{i}`) + 1)
				local function top(shape: any): number
					return shape.CFrame.Y + shape.Size.Y / 2
				end
				expect(top(deep)).toBeGreaterThan(top(mid)) -- one over the other: two blues at one height flicker
				expect(top(mid)).toBeGreaterThan(top(frost))
			end
		end
		blast(200)
		KitchenFx.step(200.01)
		for _, name in { "Deep1", "Mid1", "Frost1" } do
			expect(shapes("FridgeDoor")[name].Color3).toBe(WHITE)
		end
		KitchenFx.step(200 + Config.Fridge.FreezeSeconds + KitchenFxModel.MELT_SECONDS + 0.01)
		expect(visible("FridgeDoor", "Deep1")).toBe(false)
	end)

	it("puts a little ice on the screen of who stands in the zone, wherever they look", function()
		fridge()
		local body = bot(-741, COLD - Vector3.new(0, 12, 0))
		local humanoid, gui = human(body), you(-741)
		local function ice(): number
			local edge = gui:FindFirstChild("BonkFrostEdge")
			local corner = edge and edge:FindFirstChild("Corner1")
			return if corner then (corner :: Frame).Size.Y.Scale / ScreenEdge.CORNER else 0
		end
		blast(100)
		KitchenFx.step(98)
		local early = ice()
		expect(early).toBeGreaterThan(0)
		KitchenFx.step(99.9)
		expect(ice()).toBeGreaterThan(early)
		expect(ice()).toBeLessThan(0.75)
		body:PivotTo(body:GetPivot() + Vector3.new(0, 0, 20)) -- out of it
		KitchenFx.step(99.92)
		expect(ice()).toBe(0)
		body:PivotTo(body:GetPivot() - Vector3.new(0, 0, 20))
		KitchenFx.step(99.95)
		KitchenFx.step(100.01)
		expect(ice()).toBeGreaterThan(early) -- the server's freeze is still on its way
		body:SetAttribute("FrozenUntil", 100.75)
		KitchenFx.step(100.05)
		KitchenFx.step(100.2)
		expect(ice()).toBeCloseTo(1)
		body:SetAttribute("FrozenUntil", nil)
		KitchenFx.step(100.75)
		KitchenFx.step(100.75 + KitchenFxModel.BREAK_SECONDS + 0.01)
		expect(ice()).toBe(0)
		blast(200)
		KitchenFx.step(199)
		humanoid.Health = 0
		KitchenFx.step(199.5)
		expect(ice()).toBe(0)
		humanoid.Health = humanoid.MaxHealth
		KitchenFx.step(199.6)
		expect(ice()).toBeGreaterThan(0)
		KitchenFx.onRoundState({ phase = "Draft" }, 199.7)
		expect(ice()).toBe(0)
	end)

	it("lets the ice on your screen melt when the blast didn't catch you", function()
		fridge()
		bot(-741, COLD - Vector3.new(0, 12, 0))
		local gui = you(-741)
		blast(100)
		KitchenFx.step(99.9)
		KitchenFx.step(100.01)
		KitchenFx.step(100.45)
		expect(gui:FindFirstChild("BonkFrostEdge")).toBe(nil)
	end)

	it("flashes white at the blast, then rings it with ice while feet are frozen", function()
		fridge()
		blast(100)
		local function atItsBack(): number -- the half next to the fridge, far from the front of the frost by now
			local found = 0
			for _, shard in solids("FridgeDoor", "Shard") do
				found += if shard.Position.X < COLD.X then 1 else 0
			end
			return found
		end
		KitchenFx.step(99.9)
		expect(atItsBack()).toBe(0)
		KitchenFx.step(100.01)
		expect(shapes("FridgeDoor").Frost1.Color3).toBe(WHITE)
		KitchenFx.step(100.2)
		expect(atItsBack()).toBeGreaterThan(1)
		expect(shapes("FridgeDoor").Frost1.Color3).never.toBe(WHITE)
		expect(shownShards()).toBeGreaterThan(7)
		expect(visible("FridgeDoor", "RimFront")).toBe(false) -- the warning is over: stepping in is safe now
		expect(visible("FridgeDoor", "Line1")).toBe(false)
		KitchenFx.step(100 + Config.Fridge.FreezeSeconds - 0.01)
		expect(shownShards()).toBeGreaterThan(7)
		expect(visible("FridgeDoor", "Frost1")).toBe(true)
		KitchenFx.step(100 + Config.Fridge.FreezeSeconds + KitchenFxModel.MELT_SECONDS + 0.01)
		expect(shownShards()).toBe(0)
		expect(visible("FridgeDoor", "Frost1")).toBe(false)
	end)

	it("gives each shard of ice an ink edge", function()
		fridge()
		blast(100)
		KitchenFx.step(100.01)
		KitchenFx.step(100.3)
		expect(shownShards()).toBeGreaterThan(7)
		expect(#solids("FridgeDoor", "InkShard")).toBe(shownShards())
	end)

	it("brightens the fridge's lamp up to the blast, then gives it back", function()
		local model, art = map()
		local box = fridge()
		box.Parent = model
		local lamp = part(KitchenFx.ART.Lamp, Vector3.new(0.4, 1.6, 14), COLD, art)
		lamp.Color = Color3.fromRGB(124, 152, 180)
		local rest = lamp.Color
		KitchenFx.attach(box)
		blast(100)
		KitchenFx.step(99.9)
		expect(brightness(lamp.Color)).toBeGreaterThan(brightness(rest) * 1.2)
		KitchenFx.step(103)
		expect(lamp.Color:ToHex()).toBe(rest:ToHex())
	end)

	it("runs its fans up to the blast, or until the round drops the warning", function()
		fridge()
		blast(100)
		KitchenFx.step(99.9)
		expect(heard).toEqual({ "FridgeFans" })
		KitchenFx.step(100)
		expect(silenced).toEqual({ "FridgeFans" })
		expect(heard).toEqual({ "FridgeFans", "FridgeBlast" })
		blast(200)
		KitchenFx.onRoundState({ phase = "Draft" }, 199)
		expect(shown("FridgeDoor")).toBe(false)
		expect(silenced).toEqual({ "FridgeFans", "FridgeFans" })
		KitchenFx.step(200.1)
		expect(shown("FridgeDoor")).toBe(false)
		expect(#heard).toBe(3)
	end)

	it("keeps the ice of a blast that came just before the round's end", function()
		fridge()
		blast(100)
		KitchenFx.step(100.01)
		KitchenFx.onRoundState({ phase = "MatchEnd" }, 100.02)
		KitchenFx.step(100.2)
		expect(shownShards()).toBeGreaterThan(7)
	end)

	it("shows no late blast when the warning reaches the client long after it", function()
		fridge()
		blast(100, 100.6)
		KitchenFx.step(100.6)
		expect(shownShards()).toBe(0)
		expect(heard).toEqual({})
	end)

	it("does nothing for a fridge this client doesn't have", function()
		blast(100)
		KitchenFx.step(99)
		expect(shown("FridgeDoor")).toBe(false)
	end)
end)

describe("KitchenFx frozen feet", function()
	local FLOOR = COLD - Vector3.new(0, 12, 0)

	it("packs ice round the feet of whoever the server froze, for as long as it holds them", function()
		fridge()
		local caught, free = bot(-741, FLOOR), bot(-742, FLOOR + Vector3.new(30, 0, 0))
		blast(100)
		KitchenFx.step(100.05)
		expect(shown("Ice-741")).toBe(false) -- the attribute is not here yet
		caught:SetAttribute("FrozenUntil", 100.75)
		KitchenFx.step(100.1)
		local ice = solids("Ice-741", "Lump")
		expect(#ice).toBeGreaterThan(0)
		expect((ice[1].Position - FLOOR).Magnitude).toBeLessThan(2)
		expect(shown("Ice-742")).toBe(false)
		expect(free:GetAttribute("FrozenUntil")).toBe(nil)
		KitchenFx.step(100.7)
		expect(#solids("Ice-741", "Lump")).toBeGreaterThan(0)
	end)

	it("stands on the floor under a short body and a tall one", function()
		fridge()
		for i, hip in { 1.2, 2.2 } do
			local caught = bot(-740 - i, FLOOR + Vector3.new(6 * i, 0, 0))
			human(caught).HipHeight = hip
			caught:PivotTo(CFrame.new(FLOOR + Vector3.new(6 * i, 1 + hip, 0)))
			caught:SetAttribute("FrozenUntil", 100.75)
		end
		blast(100)
		KitchenFx.step(100.01)
		KitchenFx.step(100.2)
		for i = 1, 2 do
			local ice = solids(`Ice{-740 - i}`, "Lump")[1]
			expect(ice.Position.Y - ice.Size.Y / 2).toBeCloseTo(FLOOR.Y, 2)
		end
	end)

	it("frees the ice of a fighter who has thawed: new ones keep coming in a long match", function()
		fridge()
		local caught = bot(-741, FLOOR)
		blast(100)
		KitchenFx.step(100.01)
		caught:SetAttribute("FrozenUntil", 100.75)
		KitchenFx.step(100.1)
		expect(rig("Ice-741")).never.toBe(nil)
		caught:SetAttribute("FrozenUntil", nil)
		KitchenFx.step(100.76)
		KitchenFx.step(100.76 + KitchenFxModel.BREAK_SECONDS + 0.01)
		expect(rig("Ice-741")).toBe(nil)
	end)

	it("breaks it the moment the server lets go, early for a dodge", function()
		fridge()
		local caught = bot(-741, FLOOR)
		for i, phone in { false, true } do -- a computer draws more of them, and the later ones are bigger
			HazardFx.touch = function(): boolean
				return phone
			end
			local at = 100 * i
			blast(at)
			KitchenFx.step(at + 0.01)
			caught:SetAttribute("FrozenUntil", at + 0.75)
			KitchenFx.step(at + 0.02)
			KitchenFx.step(at + 0.15) -- full-grown by now
			local whole = solids("Ice-741", "Lump")[1].Size.X
			caught:SetAttribute("FrozenUntil", nil)
			KitchenFx.step(at + 0.2)
			KitchenFx.step(at + 0.25)
			expect(heard[#heard]).toBe("IceBreak")
			local splinters = solids("Ice-741", "Lump")
			expect(#splinters).toBe(KitchenFxModel.splinters(phone, 1))
			for _, splinter in splinters do
				expect(splinter.Size.X).toBeLessThan(whole / 2)
			end
			KitchenFx.step(at + 0.2 + KitchenFxModel.BREAK_SECONDS + 0.01)
			expect(shown("Ice-741")).toBe(false)
		end
	end)

	it("stays within a phone's 30 solid parts when everyone in the match thaws at once", function()
		HazardFx.touch = function(): boolean
			return true
		end
		fridge()
		local caught = {}
		for i = 1, 6 do
			caught[i] = bot(-740 - i, FLOOR + Vector3.new(3 * i - 10, 0, 0))
			caught[i]:SetAttribute("FrozenUntil", 100.75)
		end
		blast(100)
		KitchenFx.step(100)
		KitchenFx.step(100.1)
		for _, body in caught do
			body:SetAttribute("FrozenUntil", nil)
		end
		for _, t in { 100.75, 100.78, 100.85, 100.95 } do
			KitchenFx.step(t)
			local parts = #solids("FridgeDoor", "")
			for i = 1, 6 do
				local own = #solids(`Ice{-740 - i}`, "")
				expect(own).toBeGreaterThan(0)
				parts += own
			end
			expect(parts).toBeLessThan(31)
		end
	end)

	it("stays within them when one dodges out while the others are still frozen", function()
		HazardFx.touch = function(): boolean
			return true
		end
		fridge()
		local caught = {}
		for i = 1, 6 do
			caught[i] = bot(-740 - i, FLOOR + Vector3.new(3 * i - 10, 0, 0))
			caught[i]:SetAttribute("FrozenUntil", 100.75)
		end
		blast(100)
		KitchenFx.step(100)
		KitchenFx.step(100.2)
		caught[1]:SetAttribute("FrozenUntil", nil)
		KitchenFx.step(100.3)
		KitchenFx.step(100.35)
		expect(#solids("Ice-741", "")).toBeGreaterThan(0)
		local parts = #solids("FridgeDoor", "")
		for i = 1, 6 do
			parts += #solids(`Ice{-740 - i}`, "")
		end
		expect(parts).toBeLessThan(31)
	end)

	it("breaks at a knockout too: a body that lies there isn't held", function()
		fridge()
		local caught = bot(-741, FLOOR)
		local humanoid, gui = human(caught), you(-741)
		blast(100)
		KitchenFx.step(100.01)
		caught:SetAttribute("FrozenUntil", 100.75)
		KitchenFx.step(100.1)
		humanoid.Health = 0 -- the server takes the attribute off only at 100.75
		KitchenFx.step(100.2)
		KitchenFx.step(100.2 + KitchenFxModel.BREAK_SECONDS + 0.01)
		expect(shown("Ice-741")).toBe(false)
		expect(gui:FindFirstChild("BonkFrostEdge")).toBe(nil) -- or it lies over the player you watch next
	end)

	it("puts ice on your own screen while your feet are held, and on nobody else's", function()
		fridge()
		local mine, other = bot(-741, FLOOR), bot(-742, FLOOR + Vector3.new(5, 0, 0))
		local gui = you(-741)
		blast(100)
		KitchenFx.step(100.01)
		other:SetAttribute("FrozenUntil", 100.75)
		KitchenFx.step(100.1)
		KitchenFx.step(100.46) -- the chill of standing there is over
		expect(gui:FindFirstChild("BonkFrostEdge")).toBe(nil)
		mine:SetAttribute("FrozenUntil", 100.75)
		KitchenFx.step(100.47)
		KitchenFx.step(100.55)
		expect(gui:FindFirstChild("BonkFrostEdge")).never.toBe(nil)
		mine:SetAttribute("FrozenUntil", nil)
		KitchenFx.step(100.75)
		KitchenFx.step(100.75 + KitchenFxModel.BREAK_SECONDS + 0.01)
		expect(gui:FindFirstChild("BonkFrostEdge")).toBe(nil)
	end)

	it("sounds one break for everyone who thaws in the same moment", function()
		fridge()
		local first, second = bot(-741, FLOOR), bot(-742, FLOOR + Vector3.new(5, 0, 0))
		blast(100)
		KitchenFx.step(100.01)
		for _, model in { first, second } do
			model:SetAttribute("FrozenUntil", 100.75)
		end
		KitchenFx.step(100.1)
		first:SetAttribute("FrozenUntil", nil)
		KitchenFx.step(100.76)
		second:SetAttribute("FrozenUntil", nil)
		KitchenFx.step(100.78)
		local breaks = 0
		for _, name in heard do
			if name == "IceBreak" then
				breaks += 1
			end
		end
		expect(breaks).toBe(1)
	end)

	it("lets go of a body that is gone", function()
		fridge()
		local caught = bot(-741, FLOOR)
		blast(100)
		KitchenFx.step(100.01)
		caught:SetAttribute("FrozenUntil", 100.75)
		KitchenFx.step(100.1)
		caught.Parent = nil
		KitchenFx.step(100.2)
		expect(shown("Ice-741")).toBe(false)
	end)
end)

describe("KitchenFx under Reduced Motion", function()
	beforeEach(function()
		KitchenFx.still = function()
			return true
		end
	end)

	it("keeps the lines, the flash and the ice on feet, and drops what flies", function()
		local box = toaster()
		fridge()
		local caught = bot(-741, COLD - Vector3.new(0, 12, 0))
		KitchenFx.onStand(box, 100, 100 - STAND)
		blast(100)
		KitchenFx.step(99.9)
		expect(visible("Toaster", "LineFront")).toBe(true)
		expect(visible("FridgeDoor", "Line1")).toBe(true)
		expect(shownShards()).toBe(0)
		fired(100)
		caught:SetAttribute("FrozenUntil", 100.75)
		KitchenFx.step(100.01)
		expect(visible("Toaster", "Flash")).toBe(true)
		expect(shapes("FridgeDoor").Frost1.Color3).toBe(WHITE)
		KitchenFx.step(100.2)
		expect(visible("Toaster", "Hoop1")).toBe(false)
		expect(#solids("Toaster", "")).toBe(0)
		expect(shownShards()).toBe(0)
		expect(visible("FridgeDoor", "Frost1")).toBe(true)
		expect(#solids("Ice-741", "Lump")).toBeGreaterThan(0)
	end)
end)
