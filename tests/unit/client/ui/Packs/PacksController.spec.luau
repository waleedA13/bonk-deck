--!nocheck
-- The machine's hum (#111): one sound that loops while the machine waits for a press, and only then. And the pack
-- count, which the menu shows on its PACKS tray (#52).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Client = StarterPlayer.StarterPlayerScripts.Client
local PacksController = require(Client.ui.Packs.PacksController)
local Sfx = require(Client.sfx.Sfx)

local afterAll = JestGlobals.afterAll
local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("the machine's hum", function()
	afterAll(function()
		Sfx.stop()
	end)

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
