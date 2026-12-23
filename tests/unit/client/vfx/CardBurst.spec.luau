--!strict
-- Card powers as particles (#138): which cards have one, and that six players of them fit the phone budget.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local Workspace = game:GetService("Workspace")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local CardBurst = require(StarterPlayer.StarterPlayerScripts.Client.vfx.CardBurst)
local ViewmodelCard = require(StarterPlayer.StarterPlayerScripts.Client.vfx.Viewmodel.ViewmodelCard)
local VfxBudget = require(StarterPlayer.StarterPlayerScripts.Client.vfx.VfxBudget)

local afterEach = JestGlobals.afterEach
local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("CardBurst", function()
	local images = table.clone(CardBurst.Images)
	local function upload()
		for name in CardBurst.Images do
			CardBurst.Images[name] = "rbxassetid://1"
		end
	end
	afterEach(function()
		CardBurst.stop()
		for name, id in images do
			CardBurst.Images[name] = id
		end
	end)

	it("is ready only for a card with a recipe and every one of its pictures", function()
		upload()
		expect(CardBurst.ready("NoSuchCard")).toBe(false)
		expect(CardBurst.ready("ExtraCrispy")).toBe(true)
		CardBurst.Images.fb_ec_burn = ""
		expect(CardBurst.ready("ExtraCrispy")).toBe(false)
		expect(CardBurst.ready("Zoomies")).toBe(true)
	end)

	it("draws nothing for a place that is not on screen, and stops at cancel", function()
		upload()
		local root = Instance.new("Part")
		root.Anchored = true
		root.Parent = Workspace
		local onScreen = false
		CardBurst.play("ExtraCrispy", root, true, 0, function(name): Vector3?
			return if onScreen or name == "card" then Vector3.zero else nil
		end)
		local step = CardBurst.stepAt(root, 10) -- long after every beat: only the marks are left, all on the gun
		expect(step).toBe(0)
		onScreen = true
		expect(CardBurst.stepAt(root, 20) > 0).toBe(true)
		CardBurst.cancel(root)
		expect(CardBurst.stepAt(root, 30)).toBe(0)
		root:Destroy()
	end)

	it("ends the lasting mark when its body leaves the world", function()
		upload()
		local body = Instance.new("Model")
		local root = Instance.new("Part")
		root.Anchored = true
		root.Parent = body
		body.Parent = Workspace
		CardBurst.play("ExtraCrispy", root, true, 0, function(): Vector3?
			return Vector3.zero
		end)
		expect(CardBurst.stepAt(root, 10) > 0).toBe(true)
		body.Parent = nil -- a respawn on the client: the old character is unparented, its parts still inside it
		expect(CardBurst.stepAt(root, 20)).toBe(0)
		body.Parent = Workspace
		expect(CardBurst.stepAt(root, 30)).toBe(0) -- ended, not only hidden
		body:Destroy()
	end)

	it(
		"gives every card a beat order, layers and pictures that exist, and a face gone before the hand lets go",
		function()
			local handLetsGo = ViewmodelCard.TIMES.release - ViewmodelCard.TIMES.activate
			local count = 0
			for _, recipe in CardBurst.Recipes do
				count += 1
				local last = -math.huge
				for _, beat in recipe.beats do
					expect(recipe.layers[beat.emit]).never.toBe(nil)
					expect(beat.t >= last).toBe(true)
					last = beat.t
				end
				for _, mark in recipe.mark do
					expect(recipe.layers[mark.emit]).never.toBe(nil)
				end
				for _, layer in recipe.layers do
					expect(
						CardBurst.Images[layer.image] ~= nil or string.match(layer.image, "^rbxassetid://%d+$") ~= nil
					).toBe(true)
				end
				expect(recipe.face.at + recipe.face.seconds <= handLetsGo).toBe(true)
			end
			expect(count).toBe(9)
		end
	)

	it("keeps six players' card powers plus the combat effects under the phone's live-particle cap", function()
		local combat = 164 -- CombatFx's worst case at touch quality (VfxBudget's header)
		for cardId in CardBurst.Recipes do
			local live = CardBurst.live(cardId, VfxBudget.TOUCH_QUALITY)
			expect(live > 0).toBe(true)
			expect(live * 6 + combat <= VfxBudget.TOUCH_MAX_LIVE).toBe(true)
		end
	end)

	it("keeps six players' lasting marks under the cap with combat and knockouts going on", function()
		local fight = 164 + 57 -- CombatFx's and Knockout's worst cases at touch quality
		for _, recipe in CardBurst.Recipes do
			local marks = 0
			for _, mark in recipe.mark do
				local life = recipe.layers[mark.emit].life
				marks += VfxBudget.count(mark.count, VfxBudget.TOUCH_QUALITY) * math.ceil(
					(life[2] or life[1]) / mark.every
				)
			end
			expect(marks * 6 + fight <= VfxBudget.TOUCH_MAX_LIVE).toBe(true)
		end
	end)
end)
