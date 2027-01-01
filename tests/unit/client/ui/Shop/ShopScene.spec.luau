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
local Sfx = require(Client.sfx.Sfx)
local SoundManifest = require(Client.sfx.SoundManifest)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local beforeEach = JestGlobals.beforeEach
local afterEach = JestGlobals.afterEach

describe("ShopScene", function()
	local parent: Frame
	local scene: ShopScene.Scene

	-- Which of Capy's pictures a player sees.
	local function shows(pieces: { [any]: any }): { [any]: boolean }
		local seen = {}
		for key, p in pieces do
			if p.image.Visible and p.image.ImageTransparency < 0.5 then
				seen[key] = true
			end
		end
		return seen
	end

	beforeEach(function()
		parent = Instance.new("Frame")
		scene = ShopScene.new(parent)
	end)

	afterEach(function()
		ShopScene.run(scene, false)
		parent:Destroy()
		MenuMotion.reduced = false
		Sfx.stop() -- a show that played left its sound folder where the next spec file looks for its own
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
		expect(shows(scene.poses)).toEqual({ [1] = true }) -- his hand comes down
		expect(scene.ding.image.Visible).toBe(false)
		ShopScene.step(scene, 0.1, true)
		expect(shows(scene.poses)).toEqual({ [2] = true }) -- and rests on the bell from here on
		expect(scene.ding.image.Visible).toBe(true)
		ShopScene.step(scene, 1, true)
		local early = {}
		for _, image in scene.stage:GetChildren() do
			if image:IsA("ImageLabel") then
				early[image] = image.Size
			end
		end
		ShopScene.step(scene, 5, true)
		expect(shows(scene.poses)).toEqual({ [2] = true })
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
			for frame = 0, 60 do
				ShopScene.step(scene, frame / 60, true)
				local top = p.image.Position.Y.Scale - p.image.Size.Y.Scale / 2
				expect(13 - top * ShopScene.SIZE.Y).toBeLessThanOrEqual(roof)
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

	describe("once a purchase is theirs", function()
		local at: ShopModel.Layout

		-- Where a picture is: its middle and its size, in the scene's units.
		local function place(p: { image: ImageLabel }): (number, number, number, number)
			local size, middle = p.image.Size, p.image.Position
			return middle.X.Scale * 30 - 15, 13 - middle.Y.Scale * 17, size.X.Scale * 30, size.Y.Scale * 17
		end

		local function pictures(): { [ImageLabel]: string }
			local all = {}
			for _, image in scene.stage:GetChildren() do
				if image:IsA("ImageLabel") then
					all[image] = `{image.Visible} {image.Position} {image.Size} {image.Rotation}`
				end
			end
			return all
		end

		beforeEach(function()
			local page = Vector2.new(757, 427) -- 568 x 320, the smallest phone
			at = ShopModel.layout(page, MenuModel.layout(true))
			ShopScene.fit(scene, at, true, page, 0)
		end)

		it("holds each item up, whole and under the page icons, with a star behind it and YOURS! beside it", function()
			for _, item in ShopModel.ITEMS do
				ShopScene.cheer(scene, item.id)
				local show = scene.show :: ShopScene.Show
				local p = scene.items[item.id]
				for s = 0.6, 0.9, 0.05 do
					ShopScene.step(scene, 60, true, s)
					local x, z, wide, tall = place(p)
					expect(tall).toBeGreaterThan(p.cell.h * 1.1)
					expect(z + tall / 2).toBeLessThanOrEqual(at.top + 0.01)
					expect(math.abs(x)).toBeLessThan(5) -- clear of Capy
					expect(p.image.ZIndex).toBeGreaterThan(show.behind.ZIndex)
					expect(show.front.ZIndex).toBeGreaterThan(p.image.ZIndex)
					expect(show.stamp.Visible).toBe(true)
					-- The stamp leaves the face alone: its middle is past the item's side or close to it.
					expect(show.stamp.Position.X.Scale * 30 - 15).toBeGreaterThan(x + wide * 0.35)
					local _, _, star = place(show.stars[2])
					expect(star).toBeGreaterThan(wide)
				end
				ShopScene.hush(scene)
			end
		end)

		it("has Capy stand behind the counter in every picture, and never hop from one to the next", function()
			ShopScene.cheer(scene, "PopQuiz")
			local feet = {}
			for _, pieces: any in { scene.poses, (scene.show :: ShopScene.Show).fists } :: { any } do
				for _, p in pieces do
					table.insert(feet, p.cell.z - p.cell.h / 2)
				end
			end
			expect(#feet).toBe(5)
			for _, foot in feet do
				expect(foot).toBeCloseTo(feet[1], 1)
				expect(foot).toBeGreaterThan(3.4)
			end
		end)

		it("never lets Capy blink: each of his pictures is drawn, all but see-through, before its turn", function()
			ShopScene.step(scene, 0, true)
			expect(scene.poses[2].image.Visible).toBe(true)
			ShopScene.cheer(scene, "PopQuiz")
			ShopScene.step(scene, 60, true, 0)
			for _, fist in (scene.show :: ShopScene.Show).fists do
				expect(fist.image.Visible).toBe(true)
			end
			for s = 0, ShopScene.DONE - 0.01, 0.02 do
				ShopScene.step(scene, 60, true, s)
				local capys = 0
				for _, pieces: any in { scene.poses, (scene.show :: ShopScene.Show).fists } :: { any } do
					for _ in pairs(shows(pieces)) do
						capys += 1
					end
				end
				expect(capys).toBe(1)
			end
		end)

		it("has Capy punch the stamp in: it comes from his fist, and never ends as a speck", function()
			ShopScene.cheer(scene, "PopQuiz")
			local show = scene.show :: ShopScene.Show
			ShopScene.step(scene, 60, true, 0.41)
			local from = show.stamp.Position
			local up = shows(show.fists)
			expect(up.fistLow or up.fistMid).toBe(true)
			expect(shows(scene.poses)).toEqual({})
			ShopScene.step(scene, 60, true, 0.48)
			expect(shows(show.fists)).toEqual({ fistHigh = true })
			expect(from.X.Scale).toBeGreaterThan(show.stamp.Position.X.Scale)
			expect(from.Y.Scale).toBeLessThan(show.stamp.Position.Y.Scale)
			for s = 0.4, 1.4, 0.02 do
				ShopScene.step(scene, 60, true, s)
				if show.stamp.Visible then
					expect(show.grow.Scale).toBeGreaterThan(0.8)
				end
			end
			expect(show.stamp.Visible).toBe(false)
		end)

		it("throws the item's own bits out all round it, from behind it", function()
			for _, item in ShopModel.ITEMS do
				ShopScene.cheer(scene, item.id)
				ShopScene.step(scene, 60, true, 0.3)
				local x, z = place(scene.items[item.id])
				local left, right = 0, 0
				for _, bit in (scene.show :: ShopScene.Show).bits do
					local bx, bz = place(bit)
					expect(table.find(ShopArt.BITS[item.id], bit.image.Name)).never.toBeNil()
					expect(bit.image.Visible).toBe(true)
					expect(math.abs(bx - x)).toBeLessThan(7)
					expect(math.abs(bz - z)).toBeLessThan(5)
					if bx < x then
						left += 1
					else
						right += 1
					end
				end
				expect(math.min(left, right)).toBeGreaterThan(3)
				ShopScene.hush(scene)
			end
		end)

		it("puts everything back where it was, whether it ran to its end or a tap cut it short", function()
			for _, item in ShopModel.ITEMS do
				for _, cut in { 0.1, 0.5, 1.1, ShopScene.DONE } do
					ShopScene.step(scene, 60, true)
					local before, count = pictures(), #scene.stage:GetChildren()
					ShopScene.cheer(scene, item.id)
					ShopScene.step(scene, 60, true, cut)
					ShopScene.hush(scene) -- at once: B on a gamepad ends the show and closes the page in one go
					expect(scene.show).toBeNil()
					expect(pictures()).toEqual(before)
					expect(#scene.stage:GetChildren()).toBe(count)
					expect(scene.items[item.id].image.ZIndex).toBe(1)
				end
			end
		end)

		it("leaves the big smiling kernel in its locker while the loose ones fly", function()
			ShopScene.cheer(scene, "PopQuiz")
			for s = 0.1, 0.9, 0.1 do
				ShopScene.step(scene, 60, true, s)
				for _, p in scene.kernels do
					expect(p.image.Visible).toBe(p.image.Name == "kernel3")
				end
			end
		end)

		it("lands without a jump: its last frame is the resting picture", function()
			ShopScene.cheer(scene, "PopQuiz")
			ShopScene.step(scene, 60, true, ShopScene.DONE)
			local x, z, wide, tall = place(scene.items.PopQuiz)
			ShopScene.hush(scene)
			ShopScene.step(scene, 60, true)
			local x2, z2, wide2, tall2 = place(scene.items.PopQuiz)
			for i, value in { x, z, wide, tall } do
				expect(value).toBeCloseTo(({ x2, z2, wide2, tall2 })[i], 1)
			end
		end)

		it("only stamps it under Reduced Motion: nothing else moves", function()
			MenuMotion.reduced = true
			ShopScene.step(scene, 60, true)
			local before = pictures()
			ShopScene.cheer(scene, "BigCheese")
			local show = scene.show :: ShopScene.Show
			for s = 0, ShopScene.DONE, 0.1 do
				ShopScene.step(scene, 60, true, s)
				expect(pictures()).toEqual(before)
				expect(#show.stars + #show.bits).toBe(0)
			end
			local face = show.stamp:FindFirstChild("Face") :: Frame
			ShopScene.step(scene, 60, true, 0.3)
			expect(face.BackgroundTransparency).toBe(1)
			for s = 0.48, 1.2, 0.08 do -- all there when the sound's hit comes
				ShopScene.step(scene, 60, true, s)
				expect(show.stamp.Visible).toBe(true)
				expect(face.BackgroundTransparency).toBe(0)
			end
		end)

		it("plays the purchase sound once, as the item jumps, with and without Reduced Motion", function()
			local play = Sfx.play
			local played: { string } = {}
			(Sfx :: any).play = function(name: string)
				table.insert(played, name)
				return true
			end
			for i, reduced in { false, true } do
				MenuMotion.reduced = reduced
				ShopScene.cheer(scene, "PopQuiz")
				ShopScene.step(scene, 60, true, 0.05)
				expect(#played).toBe(i - 1)
				for s = 0.07, 1.4, 0.1 do
					ShopScene.step(scene, 60, true, s)
				end
				ShopScene.hush(scene)
			end
			(Sfx :: any).play = play
			expect(played).toEqual({ "ShopBought", "ShopBought" })
			for _, name in { "ShopBell", "ShopBought" } do -- a misspelled one is silent without an error
				expect(SoundManifest.Sounds[name]).toBeDefined()
			end
		end)

		it("leaves the item at its full size, however late it was picked", function()
			for _, reduced in { false, true } do
				MenuMotion.reduced = reduced
				scene.pickedAt = 1000 -- s after the page opened
				ShopScene.cheer(scene, "PopQuiz")
				ShopScene.step(scene, 60, true, if reduced then 0.5 else ShopScene.DONE)
				local bucket = scene.items.PopQuiz
				expect(bucket.image.Size.Y.Scale).toBeCloseTo(bucket.cell.h / ShopScene.SIZE.Y, 3)
				ShopScene.hush(scene)
				expect(bucket.image.Size.Y.Scale).toBeCloseTo(bucket.cell.h / ShopScene.SIZE.Y, 3)
			end
		end)

		it("ends with the page", function()
			ShopScene.run(scene, true)
			ShopScene.cheer(scene, "PopQuiz")
			ShopScene.run(scene, false)
			expect(scene.bought).toBeNil()
			expect(scene.runner).toBeNil()
		end)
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
		expect(math.abs(left - (at.origin.X - 15 * at.unit))).toBeLessThan(1) -- an offset holds whole pixels only
		expect(math.abs(top - (at.origin.Y - 13 * at.unit))).toBeLessThan(1)
	end)

	it("has a picture for each item, and every picture lies on its sheet", function()
		for _, item in ShopModel.ITEMS do
			expect(ShopArt.CELLS[`item{item.id}`]).never.toBeNil()
			expect(ShopArt.CELLS[`tray{item.id}`]).never.toBeNil()
			for _, bit in ShopArt.BITS[item.id] do
				expect(ShopArt.CELLS[bit]).never.toBeNil()
			end
		end
		for _, cell in ShopArt.CELLS do
			expect((string.find(ShopArt.SHEETS[cell.sheet], "^rbxassetid://%d+$"))).never.toBeNil() -- uploaded
			expect(cell.px.X + cell.size.X).toBeLessThanOrEqual(1024)
			expect(cell.px.Y + cell.size.Y).toBeLessThanOrEqual(1024)
		end
	end)
end)
