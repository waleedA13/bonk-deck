--!strict
-- The shop's room: closed lockers as the page opens, open ones after the show, and nothing running once it is shut.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Client = StarterPlayer.StarterPlayerScripts.Client
local MenuModel = require(Client.ui.MainMenu.MenuModel)
local MenuMotion = require(Client.ui.MainMenu.MenuMotion)
local ShopArt = require(Client.ui.Shop.ShopArt)
local ShopModel = require(Client.ui.Shop.ShopModel)
local ShopScene = require(Client.ui.Shop.ShopScene)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local beforeEach = JestGlobals.beforeEach
local afterEach = JestGlobals.afterEach

describe("ShopScene", function()
	local parent: Frame
	local scene: ShopScene.Scene

	beforeEach(function()
		parent = Instance.new("Frame")
		scene = ShopScene.new(parent)
	end)

	afterEach(function()
		ShopScene.run(scene, false)
		parent:Destroy()
		MenuMotion.reduced = false
	end)

	it("starts with every locker shut and ends with every locker open", function()
		ShopScene.step(scene, 0, true)
		for _, door in scene.doors do
			expect(door.shut.image.Visible).toBe(true)
			expect(door.leaf.image.Visible).toBe(false)
		end
		ShopScene.step(scene, 5, true)
		for _, door in scene.doors do
			expect(door.shut.image.Visible).toBe(false)
			expect(door.leaf.image.Visible).toBe(true)
			expect(door.leaf.image.Size.X.Scale).toBeCloseTo(door.leaf.cell.w / ShopScene.SIZE.X, 4)
		end
	end)

	it("rings the counter bell first, and has every locker open and every item landed within a second", function()
		ShopScene.step(scene, 0, true)
		expect(scene.poses[1].image.Visible).toBe(true) -- his hand comes down
		expect(scene.ding.image.Visible).toBe(false)
		ShopScene.step(scene, 0.1, true)
		expect(scene.poses[2].image.Visible).toBe(true) -- and rests on the bell from here on
		expect(scene.ding.image.Visible).toBe(true)
		ShopScene.step(scene, 1, true)
		local early = {}
		for _, image in scene.stage:GetChildren() do
			if image:IsA("ImageLabel") then
				early[image] = image.Size
			end
		end
		ShopScene.step(scene, 5, true)
		expect(scene.poses[2].image.Visible).toBe(true)
		expect(scene.ding.image.Visible).toBe(false)
		for image, size in early do
			expect(image.Size.X.Scale).toBeCloseTo(size.X.Scale, 2)
			expect(image.Size.Y.Scale).toBeCloseTo(size.Y.Scale, 2)
		end
	end)

	it("swings the doors: they take several frames to open", function()
		local door, between = scene.doors[1], 0
		for frame = 0, 60 do
			ShopScene.step(scene, frame / 60, true)
			local shut = door.shut.image.Visible and door.shut.image.Size.X.Scale * ShopScene.SIZE.X
			local leaf = door.leaf.image.Visible and door.leaf.image.Size.X.Scale * ShopScene.SIZE.X
			if (shut and shut < door.shut.cell.w * 0.99) or (leaf and leaf < door.leaf.cell.w * 0.99) then
				between += 1
			end
		end
		expect(between).toBeGreaterThan(7)
	end)

	it("never lets an item bounce out through its locker's roof", function()
		for i, item in ShopModel.ITEMS do
			local _, roof = ShopModel.locker(i)
			local p = scene.items[item.id]
			local foot = p.cell.z - p.cell.h / 2
			for frame = 0, 60 do
				ShopScene.step(scene, frame / 60, true)
				expect(foot + p.image.Size.Y.Scale * ShopScene.SIZE.Y).toBeLessThanOrEqual(roof)
			end
		end
	end)

	it("plays the opening once: the next time the lockers already stand open", function()
		expect(ShopScene.start(scene)).toBe(0)
		expect(ShopScene.start(scene)).toBeGreaterThan(1)
	end)

	it("marks the picked item's locker, and only that one", function()
		ShopScene.pick(scene, "BigCheese")
		local first = scene.rim.Position
		ShopScene.pick(scene, "Toasted")
		expect(scene.rim.Position).never.toBe(first)
		expect(scene.picked).toBe("Toasted")
	end)

	it("runs only while the page shows", function()
		ShopScene.run(scene, true)
		expect(scene.runner ~= nil).toBe(RunService:IsClient()) -- a spec's server has no frames to run on
		local runner = scene.runner or parent.Changed:Connect(function() end)
		scene.runner = runner
		ShopScene.run(scene, false)
		expect(scene.runner).toBeNil()
		expect(runner.Connected).toBe(false)
	end)

	it("stands open and still under Reduced Motion, however late an item was picked before", function()
		MenuMotion.reduced = true
		ShopScene.pick(scene, "Toasted")
		scene.pickedAt = 1000
		ShopScene.step(scene, 0, true)
		expect(scene.doors[1].leaf.image.Visible).toBe(false)
		ShopScene.run(scene, true)
		expect(scene.runner).toBeNil()
		expect(scene.doors[1].leaf.image.Visible).toBe(true)
		local toast = scene.items.Toasted
		expect(toast.image.Size.Y.Scale).toBeCloseTo(toast.cell.h / ShopScene.SIZE.Y, 3)
	end)

	it("ends at the screen's edges, so it never lies over the page that slides past it", function()
		local page = Vector2.new(940, 373)
		local at = ShopModel.layout(page, MenuModel.layout(true))
		ShopScene.fit(scene, at, true, page, 62)
		expect(scene.window.ClipsDescendants).toBe(true)
		expect(scene.window.Position.X.Offset).toBe(-62)
		expect(scene.window.Size.X.Offset).toBe(940 + 2 * 62)
		-- The room itself stays where the layout wants it.
		local left = scene.window.Position.X.Offset + scene.stage.Position.X.Offset
		local top = scene.window.Position.Y.Offset + scene.stage.Position.Y.Offset
		expect(left).toBeCloseTo(at.origin.X - 15 * at.unit, 0)
		expect(top).toBeCloseTo(at.origin.Y - 13 * at.unit, 0)
	end)

	it("has a picture for each item, and every picture lies on its sheet", function()
		for _, item in ShopModel.ITEMS do
			expect(ShopArt.CELLS[`item{item.id}`]).never.toBeNil()
		end
		for _, cell in ShopArt.CELLS do
			expect((string.find(ShopArt.SHEETS[cell.sheet], "^rbxassetid://%d+$"))).never.toBeNil() -- uploaded
			expect(cell.px.X + cell.size.X).toBeLessThanOrEqual(1024)
			expect(cell.px.Y + cell.size.Y).toBeLessThanOrEqual(1024)
		end
	end)
end)
