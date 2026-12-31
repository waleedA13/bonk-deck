--!strict
-- What a HitLanded and your own shot set off. A test server has no LocalPlayer, so onHitLanded throws at the first piece
-- that needs one: what is checked here has to come before that.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Client = StarterPlayer.StarterPlayerScripts.Client
local CardActiveFx = require(Client.vfx.CardActiveFx)
local CardFx = require(Client.vfx.CardFx)
local CardFxModel = require(Client.vfx.CardFxModel)
local CardPieceFx = require(Client.vfx.CardPieceFx)
local CombatFx = require(Client.vfx.CombatFx)
local CurseFx = require(Client.vfx.CurseFx)
local Curses = require(Client.Curses)
local Spectate = require(Client.Camera.Spectate)
local FxController = require(Client.vfx.FxController)
local PistolFx = require(Client.vfx.PistolFx)
local OtherGuns = require(Client.sfx.OtherGuns)
local Sfx = require(Client.sfx.Sfx)
local ShieldPopFx = require(Client.vfx.ShieldPopFx)
local Viewmodel = require(Client.vfx.Viewmodel.Viewmodel)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local beforeEach = JestGlobals.beforeEach
local afterEach = JestGlobals.afterEach
local jest = JestGlobals.jest

local BOT = -715 -- no other spec's bot

describe("FxController.onHitLanded and card shields", function()
	local bots: Folder
	local body: Model

	beforeEach(function()
		bots = Instance.new("Folder")
		bots.Name = "Bots"
		body = Instance.new("Model")
		body:SetAttribute("BotId", BOT)
		local root = Instance.new("Part")
		root.Name = "HumanoidRootPart"
		root.Anchored = true
		root.Parent = body
		body.PrimaryPart = root
		body.Parent = bots
		bots.Parent = workspace
	end)
	afterEach(function()
		ShieldPopFx.clear(body)
		bots:Destroy()
	end)

	local function hit(shieldLeft: number?)
		pcall(
			FxController.onHitLanded,
			{
				shotId = 1,
				attacker = -716,
				victim = BOT,
				weaponId = "StarterPistol",
				position = Vector3.new(0, 1, 0),
				shieldLeft = shieldLeft,
			} :: any
		)
	end

	it("shows the shield of whoever was hit, and ends it on the hit that breaks it", function()
		hit(18)
		expect(ShieldPopFx.shieldLeft(body)).toBe(18)
		hit(6)
		expect(ShieldPopFx.shieldLeft(body)).toBe(6)
		hit(0)
		expect(ShieldPopFx.isActive(body)).toBe(false)
	end)

	it("breaks a shield nobody saw before, when one hit takes all of it", function()
		hit(0)
		local root = body:FindFirstChild("HumanoidRootPart") :: Instance
		expect(root:FindFirstChild("ShieldPopFxBreak")).never.toBeNil()
	end)

	it("shows nothing on a body without a shield", function()
		hit(nil)
		expect(ShieldPopFx.isActive(body)).toBe(false)
	end)
end)

describe("FxController.shapes", function()
	it("warms the cards' models with the guns, so a match's first card shows its mesh in time", function()
		local before = ReplicatedStorage:FindFirstChild("CardModels")
		local models = before or Instance.new("Folder")
		local flame = Instance.new("Part")
		flame.Parent = models
		models.Name = "CardModels"
		models.Parent = ReplicatedStorage
		local found = table.find(FxController.shapes(), flame)
		flame:Destroy()
		if before == nil then
			models:Destroy()
		end
		expect(found ~= nil).toBe(true)
	end)
end)

describe("FxController.dropGone", function()
	it("lets go of a bot whose body is gone, and keeps bots that are here and every player", function()
		local here = Instance.new("Model")
		here.Parent = workspace
		local bodies: { [number]: any } = {}
		for id, character in { [BOT] = Instance.new("Model"), [BOT - 1] = here, [7] = Instance.new("Model") } do
			bodies[id] = { character = character, spawnedAt = 0, freeAt = 0 }
		end
		FxController.dropGone(bodies)
		here:Destroy()
		expect(bodies[BOT]).toBeNil()
		expect(bodies[BOT - 1]).never.toBeNil()
		expect(bodies[7]).never.toBeNil() -- a player's goes when they leave
	end)
end)

describe("FxController.showShield", function()
	local gui: Folder
	local body: Model

	beforeEach(function()
		gui = Instance.new("Folder")
		body = Instance.new("Model")
		local root = Instance.new("Part")
		root.Name = "HumanoidRootPart"
		root.Anchored = true
		root.Parent = body
		body.Parent = workspace
	end)
	afterEach(function()
		ShieldPopFx.clear(body)
		body:Destroy()
		gui:Destroy()
	end)

	it("puts your shield's number on screen in a round, and takes it away after it", function()
		FxController.showShield(body, 30, true, gui)
		expect(ShieldPopFx.chipText(gui)).toBe("+30")
		FxController.showShield(body, 30, false, gui)
		expect(ShieldPopFx.chipText(gui)).toBeNil()
	end)

	it("leaves a loss to the hit, which knows where it landed", function()
		FxController.showShield(body, 30, true, gui)
		FxController.showShield(body, 12, true, gui)
		expect(ShieldPopFx.shieldLeft(body)).toBe(30)
	end)

	it("follows the server when no hit explains the loss: a new life without the card", function()
		FxController.showShield(body, 30, true, gui)
		FxController.showShield(body, 12, true, gui, true)
		expect(ShieldPopFx.shieldLeft(body)).toBe(12)
		FxController.showShield(body, 0, true, gui, true)
		expect(ShieldPopFx.chipText(gui)).toBeNil()
	end)

	it("shows nothing without a shield", function()
		FxController.showShield(body, 0, true, gui)
		FxController.showShield(body, nil, true, gui)
		expect(ShieldPopFx.isActive(body)).toBe(false)
	end)
end)

describe("FxController at the end of a match", function()
	local phase: any
	local models: Folder

	local function curse()
		pcall(
			FxController.onCurseState,
			{
				target = BOT,
				curses = { { cardId = "ButterFingers", endsAt = workspace:GetServerTimeNow() + 60, usesLeft = 1 } },
			} :: any
		)
	end

	beforeEach(function()
		phase = workspace:GetAttribute("RoundPhase")
		workspace:SetAttribute("RoundPhase", "Round")
		models = Instance.new("Folder")
		models.Name = "CardModels"
		local pack = Instance.new("Model")
		pack.Name = "PackCards"
		local butter = Instance.new("Part")
		butter.Name = "Butter"
		butter.Parent = pack
		pack.Parent = models
		models.Parent = ReplicatedStorage
	end)
	afterEach(function()
		workspace:SetAttribute("RoundPhase", phase)
		CurseFx.stop()
		CardPieceFx.stop()
		models:Destroy()
	end)

	it("takes a Curse's look off with the match, and no reload during the awards puts it back", function()
		curse()
		expect(CardPieceFx.wearing(BOT, "ButterFingers")).toBe(true)
		pcall(FxController.matchOver)
		expect(CardPieceFx.wearing(BOT, "ButterFingers")).toBe(false)
		task.wait(0.1) -- the Curse's own step would put it back: the server lets a Curse run past the match
		expect(CardPieceFx.wearing(BOT, "ButterFingers")).toBe(false)
		workspace:SetAttribute("RoundPhase", "MatchEnd")
		curse()
		expect(CardPieceFx.wearing(BOT, "ButterFingers")).toBe(false)
	end)
end)

-- Your own shot is heard (#181): shotFired plays the sound of the gun that fired, once.
local SHOT = { shotId = 1, origin = Vector3.zero, direction = Vector3.zAxis, firedAt = 0 }

-- Only what a shot sets off is under test: no camera or gun is needed, and nothing is really played or drawn.
local stubbed: { [any]: { [string]: any } } = {
	[Sfx] = {},
	[OtherGuns] = {},
	[Spectate] = {},
	[CombatFx] = {},
	[PistolFx] = {},
	[Viewmodel] = {
		boostedNow = function()
			return false
		end,
		shot = function() end,
		muzzle = function() end,
	},
}
local played: { string } = {}
stubbed[Sfx].play = function(name: string)
	table.insert(played, name)
end
local around: { { sound: string, at: Vector3 } } = {}
stubbed[OtherGuns].play = function(name: string, position: Vector3)
	table.insert(around, { sound = name, at = position })
end
local watched: number? = nil
stubbed[Spectate].watched = function()
	return watched
end
local shown: { string } = {}
stubbed[CombatFx].playShot = function()
	table.insert(shown, "puff")
end
stubbed[CombatFx].playHit = function(_payload: any, _me: number, _camera: Vector3?, heavy: boolean?)
	table.insert(shown, if heavy then "big hit" else "hit")
	return true
end
stubbed[PistolFx].muzzle = function()
	table.insert(shown, "pistol pop")
end

local function swap()
	for module, stubs in stubbed do
		for name, stub in stubs do
			stubs[name], module[name] = module[name], stub
		end
	end
end

describe("FxController.otherShot", function()
	beforeEach(function()
		table.clear(played)
		table.clear(around)
		watched = nil
		swap()
	end)
	afterEach(swap)

	local MUZZLE = Vector3.new(20, 3, 7)
	local function shot(weaponId: string, origin: any?): any
		return { attacker = BOT, weaponId = weaponId, origin = origin or MUZZLE, direction = Vector3.zAxis }
	end

	it("lets you hear the gun of a player or a bot from where they fired it", function()
		FxController.otherShot(shot("NoodleSniper"))
		FxController.otherShot(shot("StarterPistol"))
		expect(around).toEqual({ { sound = "NoodleFire", at = MUZZLE }, { sound = "PistolFire", at = MUZZLE } })
		expect(played).toEqual({})
	end)

	it("sounds like your own gun while you look out of the shooter's eyes", function()
		watched = BOT
		FxController.otherShot(shot("ChickenBlaster"))
		expect(played).toEqual({ "ChickenFire" })
		expect(around).toEqual({})
	end)

	it("stays silent for a gun with no shot sound, or a shot from nowhere", function()
		FxController.otherShot(shot("Banana"))
		FxController.otherShot(shot("StarterPistol", Vector3.new(0 / 0, 0, 0)))
		expect(around).toEqual({})
		expect(played).toEqual({})
	end)
end)

describe("FxController.shotFired", function()
	beforeEach(function()
		table.clear(played)
		table.clear(shown)
		swap()
	end)
	afterEach(swap)

	it("plays the sound of the gun that fired, once", function()
		FxController.shotFired(SHOT, "ChickenBlaster")
		expect(played).toEqual({ "ChickenFire" })
		FxController.shotFired(SHOT, "NoodleSniper")
		expect(played).toEqual({ "ChickenFire", "NoodleFire" })
		expect(shown).toEqual({ "puff", "puff" })
	end)

	it("gives the starter pistol its own pop and sound, once and with no food gun puff", function()
		FxController.shotFired(SHOT, "StarterPistol")
		expect(played).toEqual({ "PistolFire" })
		expect(shown).toEqual({ "pistol pop" })
	end)

	it("treats a shot that names no gun as the starter pistol's, until the server says what you hold", function()
		FxController.shotFired(SHOT)
		expect(played).toEqual({ "PistolFire" })
		expect(shown).toEqual({ "pistol pop" })
	end)

	it("stays silent for a gun with no shot sound", function()
		FxController.shotFired(SHOT, "Banana")
		expect(played).toEqual({})
	end)
end)

-- A Practice Range target (#24) is only on your screen: no HitLanded comes for it, so the range calls this.
describe("FxController.practiceHit", function()
	beforeEach(function()
		table.clear(played)
		table.clear(shown)
		swap()
		for _, weaponId in { "StarterPistol", "ChickenBlaster", "NoodleSniper" } do
			FxController.practiceHit({ attacker = 7, victim = 0, weaponId = weaponId, position = Vector3.yAxis })
		end
	end)
	afterEach(swap)

	it("is heard once, with the sound that gun's hits make in a match", function()
		expect(played).toEqual({ "PopperHit", "ChickenHit", "NoodleHit" })
	end)

	it("draws the Noodle Sniper's bigger hit", function()
		expect(shown).toEqual({ "hit", "hit", "big hit" })
	end)
end)

describe("FxController.onCardPlayed, a card from somebody's hand (#109)", function()
	local bots: Folder
	local seen: { string } = {}
	local behind: { number } = {} -- s until the look of each kept card lands
	local real: { [any]: { [string]: any } } = {}

	local function stub(module: any, name: string, with: any)
		real[module] = real[module] or {}
		real[module][name] = module[name]
		module[name] = with
	end

	beforeEach(function()
		jest.useFakeTimers()
		table.clear(seen)
		table.clear(behind)
		stub(CardActiveFx, "refresh", function() end) -- reads the local player
		stub(CardFx, "play", function(cardId: string, id: number, target: number?)
			table.insert(seen, if target then `play {cardId} {id} at {target}` else `play {cardId} {id}`)
		end)
		stub(CardFx, "keep", function(cardId: string, id: number, lands: number?)
			table.insert(seen, `keep {cardId} {id}`)
			table.insert(behind, lands or 0)
		end)
		bots = Instance.new("Folder")
		bots.Name = "Bots"
		local body = Instance.new("Model")
		body:SetAttribute("BotId", BOT)
		Instance.new("Humanoid").Parent = body
		body.Parent = bots
		bots.Parent = workspace
	end)
	afterEach(function()
		jest.useRealTimers()
		FxController.matchOver()
		for module, functions in real do
			for name, before in functions do
				module[name] = before
			end
		end
		table.clear(real)
		Curses.reset()
		bots:Destroy()
	end)

	local function plays(cardId: string, id: number?)
		FxController.onCardPlayed({ playerId = id or BOT, cardId = cardId })
	end

	local function wait(seconds: number)
		jest.advanceTimersByTime(seconds * 1000)
	end

	it("plays it at once, and a second one as the first has hit", function()
		plays("ThiccSkin")
		plays("BubbleWrapArmor")
		wait(CardFxModel.TURN - 0.05)
		expect(seen).toEqual({ `play ThiccSkin {BOT}` })
		wait(0.1)
		expect(seen).toEqual({ `play ThiccSkin {BOT}`, `play BubbleWrapArmor {BOT}` })
	end)

	it("sends a Curse to the one the server says it landed on, also when it waits its turn", function()
		plays("ThiccSkin")
		local thrown: any = { target = 7, cardId = "SauceTrail", endsAt = math.huge, by = BOT, immune = false }
		Curses.receive(thrown)
		plays("SauceTrail")
		Curses.receive({ target = 8, cardId = "MelonHead", endsAt = 1e9, by = BOT, immune = true } :: any)
		wait(CardFxModel.TURN + 0.2)
		expect(seen[2]).toBe(`play SauceTrail {BOT} at 7`)
	end)

	it("leaves the card's look alone for someone with no body here, or out by the card's turn", function()
		plays("ThiccSkin", BOT - 1) -- a bot that takes a leaver's slot: their cards come before its body
		expect(seen).toEqual({ `keep ThiccSkin {BOT - 1}` })
		plays("ThiccSkin")
		plays("BubbleWrapArmor");
		((bots:GetChildren()[1] :: Instance):FindFirstChildOfClass("Humanoid") :: Humanoid).Health = 0
		wait(CardFxModel.TURN + 0.2)
		expect(seen[3]).toBe(`keep BubbleWrapArmor {BOT}`)
	end)

	it("lands a card that gets no turn behind the ones in line, or an older card's look would stay on", function()
		plays("ThiccSkin", BOT - 1) -- nobody in line, so it is on at once
		expect(behind).toEqual({ 0 })
		for _, cardId in { "ThiccSkin", "MoonShoes", "Zoomies", "VampireFangs", "TripleJump", "BananaDrop" } do
			plays(cardId)
		end
		expect(#behind).toBeGreaterThan(2)
		local kept = #behind - 1
		wait(10)
		local turned = #seen - #behind
		expect(turned + kept).toBe(6)
		local before = turned * CardFxModel.TURN -- by then the last one in line has hit
		for i = 2, #behind do
			expect(behind[i]).toBeGreaterThan(before)
			before = behind[i]
		end
	end)

	it("drops what still waits its turn when the round ends", function()
		plays("ThiccSkin")
		plays("BubbleWrapArmor")
		FxController.matchOver()
		wait(CardFxModel.TURN + 0.2)
		expect(seen).toEqual({ `play ThiccSkin {BOT}` })
	end)

	it("plays nothing for a payload that isn't one", function()
		FxController.onCardPlayed("SauceTrail" :: any)
		plays("NoSuchCard")
		expect(seen).toEqual({})
	end)
end)
