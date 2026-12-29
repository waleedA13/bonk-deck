--!strict
-- Everyone in a match, bots included: found, named and shown by combatant id.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local Workspace = game:GetService("Workspace")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local describe, it, expect = JestGlobals.describe, JestGlobals.it, JestGlobals.expect
local beforeEach, afterEach = JestGlobals.beforeEach, JestGlobals.afterEach

local Client = StarterPlayer.StarterPlayerScripts.Client
local Fighters = require(Client.Fighters)
local Spectate = require(Client.Camera.Spectate)
local MenuIcons = require(Client.ui.MainMenu.MenuIcons)

describe("Fighters", function()
	local folder: Folder
	local connections: { RBXScriptConnection }

	local function bot(id: number?, name: string, inRound: boolean): Model
		local model = Instance.new("Model")
		model:SetAttribute("BotId", id)
		model:SetAttribute("DisplayName", name)
		model:SetAttribute("InRound", inRound)
		model.Parent = folder
		return model
	end

	beforeEach(function()
		connections = {}
		folder = Instance.new("Folder")
		folder.Name = "Bots"
	end)

	afterEach(function()
		for _, connection in connections do
			connection:Disconnect()
		end
		folder:Destroy()
	end)

	it("finds a bot's body and name by its id", function()
		bot(-4, "TrayRunner", true)
		local body = bot(-5, "SoggyFries", true)
		folder.Parent = Workspace
		expect(Fighters.find(-5)).toBe(body)
		expect(Fighters.name(-5)).toBe("SoggyFries")
	end)

	it("knows whose body a part belongs to, a hat's part too", function()
		local body = bot(-5, "SoggyFries", true)
		local hat = Instance.new("Accessory")
		local handle = Instance.new("Part")
		handle.Parent = hat
		hat.Parent = body
		folder.Parent = Workspace
		expect(Fighters.of(handle)).toBe(-5)
		expect(Fighters.of(folder)).toBeNil()
	end)

	it("has no body or name for an unknown id, or before the server made any bot", function()
		expect(Fighters.find(-5)).toBeNil()
		expect(Fighters.name(-5)).toBeNil()
		folder.Parent = Workspace
		expect(Fighters.find(-5)).toBeNil()
	end)

	it("lists only the bots, skipping anything else in the folder", function()
		local body = bot(-4, "TrayRunner", true)
		bot(nil, "a stray model", true)
		folder.Parent = Workspace
		expect(Fighters.bots()).toEqual({ [-4] = body })
	end)

	it("hears of every bot body: those there, and those that come later", function()
		local seen: { [number]: Model } = {}
		Fighters.watchBots(connections, function(id, model)
			seen[id] = model
		end)
		local first = bot(-4, "TrayRunner", true)
		folder.Parent = Workspace
		task.wait() -- ChildAdded can fire deferred
		local later = bot(-5, "SoggyFries", true)
		task.wait()
		expect(seen).toEqual({ [-4] = first, [-5] = later })
	end)

	it("hears of the bots already playing when you join late", function()
		local body = bot(-4, "TrayRunner", true)
		folder.Parent = Workspace
		local seen: { [number]: Model } = {}
		Fighters.watchBots(connections, function(id, model)
			seen[id] = model
		end)
		expect(seen).toEqual({ [-4] = body })
	end)

	it("shows a player's avatar, and the robot for a bot, which has none", function()
		local image = Instance.new("ImageLabel")
		Fighters.headshot(image, -4, 48)
		local robot = MenuIcons.mode(image, "WarmUp")
		expect(image.Image).toBe(robot.Image)
		expect(image.ImageRectOffset).toEqual(robot.ImageRectOffset)
		expect(image.ImageRectSize).toEqual(robot.ImageRectSize)
		Fighters.headshot(image, 11, 48)
		expect(image.Image).toBe("rbxthumb://type=AvatarHeadShot&id=11&w=48&h=48")
		expect(image.ImageRectSize).toEqual(Vector2.zero) -- the whole picture again
		image:Destroy()
	end)

	it("lets a knocked-out player watch the bots still in the round", function()
		bot(-4, "TrayRunner", true)
		bot(-5, "SoggyFries", false)
		folder.Parent = Workspace
		local still: { [number]: boolean } = {}
		for _, entry in Spectate.source.entries() do
			if entry.id < 0 then
				still[entry.id] = entry.inRound
			end
		end
		expect(still).toEqual({ [-4] = true, [-5] = false })
		expect(Spectate.source.name(-4)).toBe("TrayRunner")
	end)
end)
