--!strict
-- The machine's hum (#111): one sound that loops while the machine waits for a press, and only then. The pack count,
-- which the menu shows on its PACKS tray (#52). And a pack opened between two matches (#367): CI has no local player,
-- so the combat input and what start() binds are stand-ins.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local StarterPlayer = game:GetService("StarterPlayer")
local Workspace = game:GetService("Workspace")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Client = StarterPlayer.StarterPlayerScripts.Client
local jest = JestGlobals.jest
jest.mock(Client.Weapons.CombatInput, function()
	local context = Instance.new("InputContext")
	local fire = Instance.new("InputAction")
	fire.Parent = context
	return {
		context = context, -- the spec's own, so it can be switched and isn't collected
		get = function()
			return { Fire = fire }
		end,
	}
end)

local combat: InputContext = (require(Client.Weapons.CombatInput) :: any).context
local Cards = require(ReplicatedStorage.Shared.Cards)
local Config = require(ReplicatedStorage.Shared.Config)
local PacksController = require(Client.ui.Packs.PacksController)
local PacksScreen = require(Client.ui.Packs.PacksScreen)
local Sfx = require(Client.sfx.Sfx)

local afterAll, afterEach = JestGlobals.afterAll, JestGlobals.afterEach
local beforeEach = JestGlobals.beforeEach
local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

afterAll(function()
	Sfx.stop() -- the pack sounds are heard for real, and another spec would find this mixer
end)

describe("the menu's PACKS button", function()
	it("gets the pack count: what is known at once, then every change", function()
		local seen: { number | string } = {}
		PacksController.followCount(function(packs)
			table.insert(seen, packs or "none")
		end)
		PacksController.onPackState({ packs = 2 })
		PacksController.onPackState("nonsense")
		expect(seen).toEqual({ "none", 2 } :: { any })
		local late: number? = nil
		PacksController.followCount(function(packs)
			late = packs
		end)
		expect(late).toBe(2) -- a menu built after the count came
	end)

	it("does nothing before the screen is built", function()
		expect(function()
			PacksController.open()
		end).never.toThrow()
		expect(PacksController.isOpen()).toBe(false)
	end)
end)

describe("the machine's hum", function()
	local function hums(): { AudioPlayer }
		local found = {}
		for _, child in (SoundService:FindFirstChild(Sfx.FOLDER_NAME) :: Instance):GetChildren() do
			if child:IsA("AudioPlayer") and child.Name == "MachineHum" then
				table.insert(found, child)
			end
		end
		return found
	end

	it("is one looping sound, also when the idle rows start over", function()
		PacksController.cue("Idle", -1, 0, false)
		PacksController.cue("Idle", 0, 1.9, false)
		PacksController.cue("Idle", -1, 0.1, false)
		local found = hums()
		expect(#found).toBe(1)
		expect(found[1].Looping).toBe(true)
		expect(found[1].IsPlaying).toBe(true)
	end)

	it("stops when the machine starts a pack, and comes back with the machine", function()
		PacksController.cue("Idle", -1, 0, false)
		PacksController.cue("VendMid", 0, 0, false)
		expect(hums()[1].IsPlaying).toBe(false)
		PacksController.cue("Idle", -1, 0, false)
		expect(#hums()).toBe(1)
		expect(hums()[1].IsPlaying).toBe(true)
	end)
end)

describe("a pack between two matches", function()
	local playerGui: Folder
	local screen: PacksScreen.Screen
	local sent: number
	local bound: boolean
	local show = PacksScreen.show
	local before = { Workspace:GetAttribute("RoundPhase"), Workspace:GetAttribute("PhaseEndsAt") }

	-- The server's phase, which ends `seconds` from now.
	local function phase(name: string, seconds: number)
		Workspace:SetAttribute("RoundPhase", name)
		Workspace:SetAttribute("PhaseEndsAt", Workspace:GetServerTimeNow() + seconds)
	end

	local function window(name: string): ScreenGui
		local gui = Instance.new("ScreenGui")
		gui.Name = name
		gui.Parent = playerGui
		return gui
	end

	beforeEach(function()
		playerGui = Instance.new("Folder")
		sent, bound, combat.Enabled = 0, false, true
		(PacksScreen :: any).show = function(s: PacksScreen.Screen) -- the real one draws every frame, on a client only
			s.gui.Enabled = true
			PacksScreen.reset(s)
		end
		screen = PacksController.build(playerGui, {
			send = function()
				sent += 1
			end,
			eachFrame = function(on)
				bound = on
			end,
		})
		phase("MatchEnd", 14)
		PacksController.onPackState({ packs = 2 })
	end)

	afterEach(function()
		PacksController.warm(false)
		screen.gui.Enabled = false
		task.wait();
		(PacksScreen :: any).show = show
		playerGui:Destroy()
		Workspace:SetAttribute("RoundPhase", before[1])
		Workspace:SetAttribute("PhaseEndsAt", before[2])
	end)

	it("opens one straight away, and only one", function()
		PacksController.openInMatch()
		expect(screen.gui.Enabled and screen.match and bound).toBe(true)
		expect(screen.phase).toBe("Waiting")
		PacksController.openInMatch()
		expect(sent).toBe(1)
	end)

	it("stays shut without a pack", function()
		PacksController.onPackState({ packs = 0 })
		PacksController.openInMatch()
		expect(screen.gui.Enabled).toBe(false)
		expect(sent).toBe(0)
	end)

	it("offers packs only while a whole opening ends before the fight", function()
		local now = Workspace:GetServerTimeNow()
		expect(PacksController.openable(now)).toBe(2)
		expect(PacksController.openable(now + 14)).toBe(0) -- the lobby's 10 s are too short
		phase("Round", 40)
		expect(PacksController.openable(now)).toBe(0)
		PacksController.openInMatch()
		expect(screen.gui.Enabled).toBe(false)
	end)

	it("offers no second one once time runs out", function()
		PacksController.openInMatch()
		PacksController.frame()
		expect(screen.late).toBe(false)
		phase("Intermission", 9)
		PacksController.frame()
		expect(screen.late).toBe(true)
		expect(screen.gui.Enabled).toBe(true) -- the one that runs goes on
	end)

	it("closes when the fight starts, and behind the main menu", function()
		PacksController.openInMatch()
		phase("Round", Config.Round.RoundSeconds)
		PacksController.frame()
		expect(screen.gui.Enabled).toBe(false)
		task.wait()
		expect(bound or screen.match).toBe(false)

		phase("MatchEnd", 14)
		PacksController.openInMatch()
		window("MainMenu")
		PacksController.frame()
		expect(screen.gui.Enabled).toBe(false)
	end)

	it("goes on as the lobby starts, also when its end arrives a frame after the phase", function()
		PacksController.openInMatch()
		phase("Intermission", 0) -- still the match end's
		PacksController.frame()
		expect(screen.gui.Enabled).toBe(true)
		phase("Round", 60)
		PacksController.frame()
		expect(screen.gui.Enabled).toBe(false)
	end)

	it("keeps shooting off while it is open, and gives it back", function()
		PacksController.openInMatch()
		PacksController.frame()
		expect(combat.Enabled).toBe(false)
		combat.Enabled = true -- Settings closed over it
		PacksController.frame()
		expect(combat.Enabled).toBe(false)
		PacksScreen.hide(screen)
		task.wait()
		expect(combat.Enabled).toBe(true)
	end)

	it("leaves shooting off behind LEAVE THE MATCH? and the main menu", function()
		for _, name in { "LeaveBox", "MainMenu" } do
			PacksController.openInMatch()
			PacksController.frame()
			local over = window(name)
			PacksScreen.hide(screen)
			task.wait()
			expect(combat.Enabled).toBe(false)
			over:Destroy()
		end
	end)

	it("shows the vote's time while the vote is on", function()
		PacksController.openInMatch()
		PacksController.frame()
		expect(screen.vote.button.Visible).toBe(false)
		local vote = window("MapVote")
		phase("MatchEnd", 6.5)
		PacksController.frame()
		expect(screen.vote.word.Text).toBe("7")
		expect(screen.vote.button.Visible).toBe(true)
		vote.Enabled = false
		PacksController.frame()
		expect(screen.vote.button.Visible).toBe(false)
	end)

	it("keeps the cards of an answer that comes after it closed", function()
		PacksController.openInMatch()
		PacksScreen.hide(screen)
		task.wait()
		local reveal, shown = PacksScreen.reveal, 0
		(PacksScreen :: any).reveal = function()
			shown += 1
		end
		PacksController.onPackResult({
			ok = true,
			cards = { { cardId = "x", level = 1, new = true, brainCells = 0 } },
			packs = 1,
		})
		local early = shown
		PacksController.openInMatch(); -- the next visit shows them
		(PacksScreen :: any).reveal = reveal
		expect({ early, shown }).toEqual({ 0, 1 })
	end)

	it("draws a tiny copy of itself while OPEN PACK can be pressed, so no picture comes late", function()
		PacksController.warm(true)
		PacksController.warm(true) -- the awards ask again and again
		local copy = playerGui:FindFirstChild("PacksWarm") :: ScreenGui
		expect(#playerGui:GetChildren()).toBe(2)
		expect(copy.Enabled).toBe(true)
		expect(screen.gui.Enabled).toBe(false)
		local stage = copy:FindFirstChild("Stage") :: Frame
		expect((stage:FindFirstChildOfClass("UIScale") :: UIScale).Scale * stage.Size.X.Offset).toBeLessThan(20)
		for _, piece in copy:GetDescendants() do
			if piece:IsA("GuiButton") then
				expect(piece.Selectable).toBe(false)
			elseif piece:IsA("ImageLabel") then -- a CanvasGroup this small isn't drawn
				expect(piece:FindFirstAncestorWhichIsA("CanvasGroup")).toBeNil()
			end
		end

		PacksController.openInMatch()
		expect(playerGui:FindFirstChild("PacksWarm")).toBeNil()
		PacksController.warm(true)
		expect(playerGui:FindFirstChild("PacksWarm")).toBeNil() -- the real one is drawn now
		PacksScreen.hide(screen)
		PacksController.warm(true)
		expect(playerGui:FindFirstChild("PacksWarm")).toBeNil() -- and was, a moment ago
	end)

	it("drops the tiny copy with the awards", function()
		PacksController.warm(true)
		expect(playerGui:FindFirstChild("PacksWarm")).never.toBeNil()
		PacksController.warm(false)
		expect(playerGui:FindFirstChild("PacksWarm")).toBeNil()
	end)

	it("goes on in the main menu while a new match starts behind it", function()
		window("MainMenu")
		PacksController.open()
		screen.callbacks.vend()
		expect(sent).toBe(1)
		local function nextMatch()
			for _, name in { "MatchEnd", "Intermission", "Round", "Draft" } do
				phase(name, 1)
				PacksController.frame()
				expect(screen.gui.Enabled).toBe(true)
			end
		end
		nextMatch()
		local card = { cardId = Cards.all()[1].id, level = 1, new = true, brainCells = 0 }
		PacksController.onPackResult({ ok = true, cards = { card, card, card }, packs = 1 })
		nextMatch()
		expect(screen.phase).toBe("Open")
		expect(screen.packs).toBe(1)
		expect(bound or screen.match or screen.late).toBe(false)
	end)

	it("is not the menu's pack screen", function()
		expect(PacksController.coversMatch()).toBe(false)
		PacksController.openInMatch()
		expect(PacksController.isOpen()).toBe(false) -- the menu would hand a gamepad to it
		expect(PacksController.coversMatch()).toBe(true) -- what lies under it keeps quiet
		PacksScreen.hide(screen)
		expect(PacksController.coversMatch()).toBe(false)
	end)

	it("leaves a gamepad to the main menu that opens over it", function()
		local menu = window("MainMenu")
		expect(PacksScreen.covered(screen)).toBe(false) -- opened from the menu, it lies over it
		menu.Enabled = false
		PacksController.openInMatch()
		expect(PacksScreen.covered(screen)).toBe(false)
		menu.Enabled = true
		expect(PacksScreen.covered(screen)).toBe(true)
	end)

	it("gives a gamepad X when the machine offers no other pack", function()
		PacksController.openInMatch()
		for _, button in { screen.again.button, screen.done.button, screen.skipButton } :: { GuiButton } do
			button.Visible = false
		end
		screen.vend.button.Visible, screen.closeButton.Visible = true, true
		expect(PacksScreen.first(screen)).toBe(screen.vend.button)
		screen.vend.button.Visible = false
		expect(PacksScreen.first(screen)).toBe(screen.closeButton)
	end)
end)
