--!strict
-- The lunch counter (#52): hover states, what each button sets off, and the still picture under Reduced Motion.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local LunchScene = require(StarterPlayer.StarterPlayerScripts.Client.ui.MainMenu.LunchScene)
local MenuModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.MainMenu.MenuModel)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local beforeEach = JestGlobals.beforeEach
local afterEach = JestGlobals.afterEach

local function hover(on: boolean, at: number, from: number?): any
	return { on = on, at = at, from = from or 0, since = at }
end

describe("LunchScene", function()
	local gui: ScreenGui
	local scene: LunchScene.Scene

	beforeEach(function()
		gui = Instance.new("ScreenGui")
		scene = LunchScene.new(gui)
		for _, name in { "Deck", "Skins", "Packs", "Play" } do
			LunchScene.tray(scene, gui, name, name)
		end
		for _, id in { "WarmUp", "CafeteriaClash", "PracticeRange" } do
			LunchScene.board(scene, gui, id, id, { x = 0, grow = 1 })
		end
	end)

	afterEach(function()
		LunchScene.run(scene, false)
		gui:Destroy()
	end)

	local function shown(list: { any }): number
		local count = 0
		for _, sprite in list do
			count += if sprite.image.Visible then 1 else 0
		end
		return count
	end

	-- What a hover sets off, by button.
	local function reaction(name: string): number
		local fly = scene.flyers
		if name == "Skins" then
			return shown(fly.friends)
		elseif name == "WarmUp" then
			return shown(fly.flames)
		elseif name == "CafeteriaClash" then
			return shown(fly.fight)
		elseif name == "PracticeRange" then
			return shown(fly.targets)
		end
		return shown(scene.buttons[name].extras)
	end

	it("gives every button its own reaction, and none of them plays unasked", function()
		LunchScene.step(scene, scene.started)
		for name in scene.buttons do
			expect(reaction(name)).toBe(0)
		end
		for name in scene.buttons do
			scene.hovers[name] = hover(true, -1e3)
			LunchScene.step(scene, scene.started)
			expect(reaction(name)).toBeGreaterThan(0)
			scene.hovers[name] = hover(false, -1e3)
			LunchScene.step(scene, scene.started)
			expect(reaction(name)).toBe(0)
		end
	end)

	it("shows one pack on PACKS: the tray's own makes way for the one that pops up", function()
		for _, on in { true, false } do
			scene.hovers.Packs = hover(on, -1e3)
			LunchScene.step(scene, scene.started)
			local own = scene.buttons.Packs.body:FindFirstChild("Icon") :: ImageLabel
			expect(own.ImageTransparency).toBe(if on then 1 else 0)
		end
	end)

	it("lights every sign, hovered or not", function()
		for _, on in { false, true } do
			for _, id in { "WarmUp", "CafeteriaClash", "PracticeRange" } do
				scene.hovers[id] = hover(on, -1e3)
				LunchScene.step(scene, scene.started)
				expect(shown(scene.buttons[id].extras)).toBe(1) -- its two rings of bulbs take turns
			end
		end
	end)

	it("makes a sign's picture, word and hover area bigger together, where it is told to hang", function()
		local small = scene.buttons.CafeteriaClash.holder
		local big = LunchScene.board(scene, gui, "CafeteriaClash", "CAFETERIA CLASH", { x = 1, grow = 1.22 }).holder
		expect(big.Size.X.Scale / small.Size.X.Scale).toBeCloseTo(1.22)
		expect(big.Size.Y.Scale / small.Size.Y.Scale).toBeCloseTo(1.22)
		expect(big.Position.X.Scale).toBeCloseTo(0.5 + 1 / 16)
		expect(big.Position.Y).toEqual(small.Position.Y)
		for _, piece in big:GetDescendants() do
			if piece:IsA("GuiObject") then
				expect({ piece.Size.X.Offset, piece.Size.Y.Offset }).toEqual({ 0, 0 }) -- all of it follows the holder
			end
		end
	end)

	it("turns Capy to the side a sign hangs on, wherever that is", function()
		local function look(x: number): Vector2
			LunchScene.board(scene, gui, "CafeteriaClash", "CAFETERIA CLASH", { x = x, grow = 1 })
			scene.hovered = "CafeteriaClash"
			LunchScene.step(scene, scene.started)
			return scene.capy[2].ImageRectOffset
		end
		local function cell(column: number, row: number): Vector2
			return Vector2.new(column, row) * 341 + Vector2.one
		end
		-- the three looks up on his second sheet: to our left, straight up and to our right
		expect({ look(-1.6), look(0), look(1.6) }).toEqual({ cell(1, 1), cell(2, 1), cell(0, 2) })
	end)

	it("springs a hover in to full and out to nothing", function()
		expect((LunchScene.spring(hover(true, 0), 0))).toBe(0)
		expect((LunchScene.spring(hover(true, 0), 1.5))).toBeCloseTo(1, 2)
		expect((LunchScene.spring(hover(false, 0, 1), 1))).toBe(0)
	end)

	it("fades out from where it was, so a quick brush never flashes", function()
		expect((LunchScene.spring(hover(false, 0, 0.1), 0))).toBeCloseTo(0.1, 5)
		expect((LunchScene.spring(hover(true, 0, 0.4), 0))).toBeCloseTo(0.4, 5)
	end)

	it("plays a sign's whole show on a tap, again from the start on the next one, then puts it away", function()
		local full = LunchScene.SHOW_SECONDS
		LunchScene.SHOW_SECONDS = 0.3
		LunchScene.tap(scene, "CafeteriaClash")
		local first = scene.hovers.CafeteriaClash.since
		expect(reaction("CafeteriaClash")).toBeGreaterThan(0)
		task.wait(0.2)
		LunchScene.tap(scene, "CafeteriaClash")
		task.wait(0.2) -- the first tap's time is up, the second one's isn't
		local again = scene.hovers.CafeteriaClash
		local onceMore = reaction("CafeteriaClash")
		task.wait(0.3)
		LunchScene.SHOW_SECONDS = full
		expect(again.since).toBeGreaterThan(first)
		expect(onceMore).toBeGreaterThan(0)
		expect(scene.hovers.CafeteriaClash.on).toBe(false)
		expect(scene.hovered).toBeNil()
		expect(reaction("CafeteriaClash")).toBe(0)
	end)

	it("throws food only when Capy wound up for it", function()
		local function flying(from: number): number
			for _, p in { from, 1.8 } do
				LunchScene.step(scene, scene.started + p)
			end
			return shown(scene.held)
		end
		expect(flying(1)).toBe(1)
		LunchScene.step(scene, scene.started + 3)
		scene.hovered = "Deck"
		expect(flying(1)).toBe(0)
	end)

	it("throws food under the logo, the badge, SETTINGS and a big sign", function()
		for throw = 0, 1 do
			for i = 0, 40 do
				LunchScene.step(scene, scene.started + throw * 4 + 0.6 + i * 0.05)
				local image = scene.held[throw + 1].image
				local top = (image.Position.Y.Scale - image.Size.Y.Scale / 2 - 0.5) * 9
				if image.Visible then
					expect(top).toBeGreaterThan(-2.46) -- a big sign's bottom edge, as it swings
				end
				if image.Visible and math.abs(image.Position.X.Scale - 0.5) > 4 / 16 then
					-- on the smallest phone: the logo's bottom edge on the left, SETTINGS' on the right
					expect(top).toBeGreaterThan(if image.Position.X.Scale < 0.5 then -1.77 else -0.68)
				end
			end
		end
	end)

	it("puts an icon clear of the word on every tray, and keeps PLAY's the biggest", function()
		-- left, top, right and bottom, as shares of the tray
		local function edges(object: GuiObject): (number, number, number, number)
			local x, y = object.Position.X.Scale, object.Position.Y.Scale
			local w, h = object.Size.X.Scale / 2, object.Size.Y.Scale / 2
			return x - w, y - h, x + w, y + h
		end
		for _, name in { "Deck", "Skins", "Packs", "Play" } do
			local tray = scene.buttons[name]
			local icon = (tray.body:FindFirstChild("Plate") or tray.body:FindFirstChild("Icon")) :: GuiObject
			local left, top, right, bottom = edges(icon)
			expect(top).toBeGreaterThan(if name == "Packs" then -0.05 else 0.05) -- the foil pack stands over the rim
			local wordLeft, wordTop, wordRight = edges(tray.label)
			expect(right <= wordLeft or bottom <= wordTop + 0.1).toBe(true) -- a word never fills its box to the top
			expect(math.min(left, wordLeft)).toBeGreaterThan(0)
			expect(math.max(right, wordRight)).toBeLessThan(1)
			if name ~= "Play" then
				local play = scene.buttons.Play
				expect(play.label.Size.Y.Scale * play.holder.Size.Y.Scale).toBeGreaterThan(
					tray.label.Size.Y.Scale * tray.holder.Size.Y.Scale
				)
			end
		end
	end)

	it("hides the turning sunburst above and below the wall's pictures, on a screen that shows more", function()
		-- top and bottom edge in stage units
		local function edges(object: GuiObject): (number, number)
			local middle, half = (object.Position.Y.Scale - 0.5) * 9, object.Size.Y.Scale * 9 / 2
			return middle - half, middle + half
		end
		local burst = scene.sunburst
		local middle = (burst.Position.Y.Scale - 0.5) * 9
		local reach = burst.Size.Y.Scale * 9 / math.sqrt(2) -- its corners, however far it has turned
		local above = scene.stage:FindFirstChild("WallTop") :: Frame
		local below = scene.stage:FindFirstChild("CounterEnd") :: Frame
		local aboveTop, aboveBottom = edges(above)
		local belowTop, belowBottom = edges(below)
		local wallTop = edges(scene.stage:FindFirstChild("Set1") :: ImageLabel)
		local _, wallBottom = edges(scene.stage:FindFirstChild("Set6") :: ImageLabel)
		expect(aboveTop).toBeLessThan(middle - reach)
		expect(aboveBottom).toBeGreaterThan(wallTop)
		expect(belowTop).toBeLessThan(wallBottom)
		expect(belowBottom).toBeGreaterThan(middle + reach)
		expect(above.BackgroundColor3).toEqual(scene.wall.BackgroundColor3)
		expect(below.BackgroundColor3).toEqual(scene.counter.BackgroundColor3)
		local order = scene.stage:GetChildren()
		for _, cover in { above, below } do
			expect(cover.Size.X.Scale).toBeGreaterThan(burst.Size.X.Scale * math.sqrt(2))
			expect(cover.BackgroundTransparency).toBe(0)
			expect(table.find(order, cover) :: number).toBeGreaterThan(table.find(order, burst) :: number) -- drawn in front
		end
	end)

	it("never moves a tray's tap area, only its picture", function()
		local deck = scene.buttons.Deck
		local before = { deck.holder.Position, deck.button.Position, deck.button.Size }
		scene.hovers.Deck = hover(true, -1e3)
		LunchScene.step(scene, scene.started)
		expect({ deck.holder.Position, deck.button.Position, deck.button.Size }).toEqual(before)
		expect(deck.body.Position).never.toEqual(UDim2.fromScale(0.5, 0.5))
	end)

	it("rests every tray at its own small tilt, hovered too, with its tap area level", function()
		LunchScene.step(scene, scene.started)
		local reach = -math.huge -- the right edge of the tray before, in stage units
		for _, name in { "Deck", "Skins", "Packs", "Play" } do
			local tray, rect = scene.buttons[name], MenuModel.TRAYS[name]
			local lean = math.rad(math.abs(tray.body.Rotation))
			expect(math.deg(lean)).toBeGreaterThan(0.5)
			expect(math.deg(lean)).toBeLessThan(4)
			expect(tray.holder.Rotation + tray.button.Rotation).toBe(0)
			local half = rect.hitW / 2 * math.cos(lean) + rect.hitH / 2 * math.sin(lean)
			expect(rect.x - half).toBeGreaterThan(reach)
			reach = rect.x + half
			local rest = tray.body.Rotation
			scene.hovers[name] = hover(true, -1e3)
			LunchScene.step(scene, scene.started)
			expect(math.abs(tray.body.Rotation - rest)).toBeLessThan(1.5) -- the wobble plays round the tilt
		end
	end)

	it("shows one Capy pose at a time through a whole throw", function()
		for i = 0, 80 do
			LunchScene.step(scene, scene.started + i * 0.1)
			expect(scene.capy[1].Visible).never.toBe(scene.capy[2].Visible)
		end
	end)

	it("runs per frame only while asked to, and stops on the still picture", function()
		expect(scene.runner).toBeNil()
		LunchScene.run(scene, true)
		expect(scene.runner ~= nil).toBe(RunService:IsClient()) -- CI runs specs on a server, which has no frames
		scene.runner = scene.runner or gui.Changed:Connect(function() end)
		for _, p in { 1, 1.8 } do
			LunchScene.step(scene, scene.started + p)
		end
		expect(shown(scene.held)).toBe(1)
		LunchScene.run(scene, false)
		expect(scene.runner).toBeNil()
		expect(shown(scene.held)).toBe(0)
	end)

	it("has an uploaded picture for every sheet", function()
		for _, id in LunchScene.SHEETS do
			expect((string.find(id, "^rbxassetid://%d+$"))).never.toBeNil()
		end
	end)
end)
