--!strict
-- The shop's room: closed lockers as the page opens, open ones after the show, and nothing running once it is shut.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Client = StarterPlayer.StarterPlayerScripts.Client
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

	it("pulls the lever down and lets it go", function()
		local function shown(): number
			for i, pose in scene.poses do
				if pose.image.Visible then
					return i
				end
			end
			return 0
		end
		ShopScene.step(scene, 0, true)
		expect(shown()).toBe(1)
		ShopScene.step(scene, 0.25, true)
		expect(shown()).toBe(3)
		ShopScene.step(scene, 5, true)
		expect(shown()).toBe(1)
	end)

	it("marks the picked item's locker, and only that one", function()
		ShopScene.pick(scene, "BigCheese")
		local first = scene.rim.Position
		ShopScene.pick(scene, "Toasted")
		expect(scene.rim.Position).never.toBe(first)
		expect(scene.picked).toBe("Toasted")
	end)

	it("runs only while the page shows, and stands still under Reduced Motion", function()
		ShopScene.run(scene, true)
		expect(scene.runner ~= nil).toBe(RunService:IsClient()) -- a spec's server has no frames to run on
		ShopScene.run(scene, false)
		expect(scene.runner).toBeNil()
		MenuMotion.reduced = true
		ShopScene.run(scene, true)
		expect(scene.runner).toBeNil()
		expect(scene.doors[1].leaf.image.Visible).toBe(true) -- straight to the open lockers
	end)

	it("has a picture for each item, and every picture lies on its sheet", function()
		for _, item in ShopModel.ITEMS do
			expect(ShopArt.CELLS[`item{item.id}`]).never.toBeNil()
		end
		for _, cell in ShopArt.CELLS do
			expect(ShopArt.SHEETS[cell.sheet]).never.toBeNil()
			expect(cell.px.X + cell.size.X).toBeLessThanOrEqual(1024)
			expect(cell.px.Y + cell.size.Y).toBeLessThanOrEqual(1024)
		end
	end)
end)
