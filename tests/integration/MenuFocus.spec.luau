--!strict
-- MenuFocus (#135): a player with no character (in the main menu, or waiting for a seat) has their ReplicationFocus
-- on a server part at the menu backdrop, so under StreamingEnabled the map streams in behind the menu; a player with
-- a character streams round it as usual (focus cleared). Fake players: the fields MenuFocus reads and writes.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local MenuBackdrop = require(ReplicatedStorage.Shared.MenuBackdrop)
local MenuFocus = require(ServerScriptService.Server.Rounds.MenuFocus)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterAll = JestGlobals.afterAll

local made: { Instance } = {}
local shared: BasePart? = nil -- MenuFocus's own part, made by these specs

afterAll(function()
	for _, instance in made do
		instance:Destroy()
	end
	if shared then
		shared:Destroy() -- MenuFocus makes a new one the next time it needs it
	end
end)

local function fakePlayer(character: Model?): any
	return { UserId = -9201, Parent = workspace, Character = character, ReplicationFocus = nil :: Instance? }
end

describe("MenuFocus", function()
	it("points a player with no character at the menu backdrop, on a part of the server's own", function()
		local fake = fakePlayer(nil)
		MenuFocus.refresh(fake)
		local focus = fake.ReplicationFocus
		expect(focus ~= nil and focus:IsA("BasePart")).toBe(true)
		local part = focus :: BasePart
		shared = part
		expect(part.Parent).toBe(workspace)
		expect(part.Anchored).toBe(true)
		expect(part.CanCollide).toBe(false)
		expect(part.CanQuery).toBe(false)
		expect(part.Transparency).toBe(1)
	end)

	it("follows the backdrop's map, and moves to a new map's spot when it loads", function()
		local map = Instance.new("Model")
		map.Name = MenuBackdrop.MAP_NAME
		local floor = Instance.new("Part")
		floor.Anchored = true
		floor.Position = Vector3.new(300, 0, 300)
		floor.Parent = map
		map.Parent = workspace
		table.insert(made, map)
		MenuFocus.place(map)
		local fake = fakePlayer(nil)
		MenuFocus.refresh(fake)
		expect((fake.ReplicationFocus :: BasePart).Position).toEqual((MenuBackdrop.EYE + MenuBackdrop.TARGET) / 2)

		local other = Instance.new("Model")
		other.Name = "SomeOtherMap"
		local ground = Instance.new("Part")
		ground.Anchored = true
		ground.Position = Vector3.new(-40, 2, 90)
		ground.Parent = other
		other.PrimaryPart = ground
		other.Parent = workspace
		table.insert(made, other)
		MenuFocus.place(other)
		expect((fake.ReplicationFocus :: BasePart).Position).toEqual(Vector3.new(-40, 2, 90)) -- same part, moved
	end)

	it("clears the focus once the player has a character, and sets it again when the body goes", function()
		local body = Instance.new("Model")
		table.insert(made, body)
		local fake = fakePlayer(nil)
		MenuFocus.refresh(fake)
		expect(fake.ReplicationFocus).never.toBeNil()
		fake.Character = body
		MenuFocus.refresh(fake)
		expect(fake.ReplicationFocus).toBeNil()
		fake.Character = nil
		MenuFocus.refresh(fake)
		expect(fake.ReplicationFocus).never.toBeNil()
	end)

	it("clears a focus left on a part that is gone", function()
		local gone = Instance.new("Part")
		gone:Destroy()
		local body = Instance.new("Model")
		table.insert(made, body)
		local fake = fakePlayer(body)
		fake.ReplicationFocus = gone
		MenuFocus.refresh(fake)
		expect(fake.ReplicationFocus).toBeNil()
	end)
end)
