--!strict
-- SkinService (#182): the OwnedSkins and EquippedSkin Player attributes, the EquipSkin handler (rate limit, type,
-- ownership, a loaded save) and spawning a player in their skin. No real Players or DataStores: stand-in players, a
-- stand-in StarterPlayer and an injected save. Spawning for real (LoadCharacterAsync, the stock Animate, the hit
-- zones on a skin) is checked in Studio.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local SkinRules = require(ServerScriptService.Server.Skins.SkinRules)
local SkinService = require(ServerScriptService.Server.Skins.SkinService)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

-- One request's outcome as "id/why", so a nil id and its reason compare in one line.
local function outcome(id: string?, why: string?): string
	return `{id}/{why}`
end

type FakePlayer = { UserId: number, Name: string, attributes: { [string]: any } }

local function fakePlayer(userId: number): Player
	local fake = { UserId = userId, Name = `P{userId}`, attributes = {} } :: any
	function fake.SetAttribute(self: FakePlayer, name: string, value: any)
		self.attributes[name] = value
	end
	function fake.GetAttribute(self: FakePlayer, name: string): any
		return self.attributes[name]
	end
	return fake :: Player
end

local function attribute(player: Player, name: string): any
	return ((player :: any) :: FakePlayer).attributes[name]
end

-- A skin model as the place keeps them: R15 Humanoid, root, head, no scripts.
local function skinModel(name: string, rigType: Enum.HumanoidRigType?): Model
	local model = Instance.new("Model")
	model.Name = name
	local humanoid = Instance.new("Humanoid")
	humanoid.RigType = rigType or Enum.HumanoidRigType.R15
	humanoid.Parent = model
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Parent = model
	model.PrimaryPart = root
	local head = Instance.new("Part")
	head.Name = "Head"
	head.Parent = model
	return model
end

type Setup = {
	service: SkinService.SkinService,
	folder: Folder,
	starter: Folder,
	saved: { [Player]: string }, -- the saved pick of each loaded player
	loadOutcome: { [Player]: boolean }, -- whenLoaded's answer; missing: still loading
	waiting: { [Player]: { (boolean) -> () } },
	writes: { { player: Player, id: string } },
	loads: { { player: Player, starter: string?, isClone: boolean, count: number } },
	loadDelay: { seconds: number },
	loadError: { message: string? },
}

type Options = { noFolder: boolean?, models: { Model }?, default: string? }

local function setup(options: Options?): Setup
	local opts: Options = options or {} :: Options
	local folder = Instance.new("Folder")
	folder.Name = "Skins"
	folder:SetAttribute("DefaultSkin", opts.default or "SirYapsalot")
	local models: { Model } = opts.models or { skinModel("SirYapsalot"), skinModel("CapyBaraBa") }
	for _, model in models do
		model.Parent = folder
	end
	local starter = Instance.new("Folder")
	starter.Name = "StarterPlayer"
	local s = {
		folder = folder,
		starter = starter,
		saved = {},
		loadOutcome = {},
		waiting = {},
		writes = {},
		loads = {},
		loadDelay = { seconds = 0 },
		loadError = { message = nil },
	} :: Setup
	s.service = SkinService.new({
		skins = if opts.noFolder then nil else folder,
		starterPlayer = starter,
		load = function(player: Player)
			local found = starter:FindFirstChild("StarterCharacter")
			local count = 0
			for _, child in starter:GetChildren() do
				if child.Name == "StarterCharacter" then
					count += 1
				end
			end
			local name = if found then found:GetAttribute("SkinIdForSpec") :: string? else nil
			table.insert(s.loads, {
				player = player,
				starter = name,
				isClone = found ~= nil and found.Parent == starter and found ~= folder:FindFirstChild(name or ""),
				count = count,
			})
			if s.loadDelay.seconds > 0 then
				task.wait(s.loadDelay.seconds)
			end
			if s.loadError.message then
				error(s.loadError.message)
			end
		end,
		saved = function(player: Player): string?
			return s.saved[player]
		end,
		save = function(player: Player, id: string): boolean
			if s.saved[player] == nil then
				return false
			end
			s.saved[player] = id
			table.insert(s.writes, { player = player, id = id })
			return true
		end,
		whenLoaded = function(player: Player, callback: (boolean) -> ())
			local loaded = s.loadOutcome[player]
			if loaded ~= nil then
				callback(loaded)
				return
			end
			local list = s.waiting[player] or {}
			s.waiting[player] = list
			table.insert(list, callback)
		end,
	})
	-- Every skin tells the spec which one it is, so a clone in StarterPlayer can be named.
	for _, model in folder:GetChildren() do
		model:SetAttribute("SkinIdForSpec", model.Name)
	end
	return s
end

-- A player whose save loaded with `saved` as their pick ("" for none).
local function joined(s: Setup, userId: number, saved: string): Player
	local player = fakePlayer(userId)
	s.saved[player] = saved
	s.loadOutcome[player] = true
	s.service:playerAdded(player)
	return player
end

describe("SkinService attributes", function()
	it("sets OwnedSkins on join, then EquippedSkin from the save once it loads", function()
		local s = setup()
		local player = fakePlayer(1)
		s.service:playerAdded(player)
		expect(attribute(player, "OwnedSkins")).toBe("CapyBaraBa,SirYapsalot")
		expect(attribute(player, "EquippedSkin")).toBe(nil) -- still loading
		s.saved[player] = "CapyBaraBa"
		for _, callback in s.waiting[player] do
			callback(true)
		end
		expect(attribute(player, "EquippedSkin")).toBe("CapyBaraBa")
		expect(#s.writes).toBe(0) -- loading never writes the save
	end)

	it("gives an old save with no equippedSkin the folder's DefaultSkin", function()
		local s = setup()
		expect(attribute(joined(s, 1, ""), "EquippedSkin")).toBe("SirYapsalot")
	end)

	it("keeps the avatar for a player who picked it", function()
		local s = setup()
		expect(attribute(joined(s, 1, SkinRules.Avatar), "EquippedSkin")).toBe(SkinRules.Avatar)
	end)

	it("sets no EquippedSkin when the save never loads", function()
		local s = setup()
		local player = fakePlayer(1)
		s.loadOutcome[player] = false
		s.service:playerAdded(player)
		expect(attribute(player, "EquippedSkin")).toBe(nil)
	end)

	it("leaves models out that aren't usable skins", function()
		local withScript = skinModel("Sneaky")
		Instance.new("Script").Parent = withScript
		local s =
			setup({ models = { skinModel("SirYapsalot"), withScript, skinModel("Blocky", Enum.HumanoidRigType.R6) } })
		local player = joined(s, 1, "Sneaky")
		expect(attribute(player, "OwnedSkins")).toBe("SirYapsalot")
		expect(attribute(player, "EquippedSkin")).toBe("SirYapsalot")
	end)

	it("works with no Skins folder: nothing owned, everyone in their own avatar", function()
		local s = setup({ noFolder = true })
		local player = joined(s, 1, "SirYapsalot")
		expect(attribute(player, "OwnedSkins")).toBe("")
		expect(attribute(player, "EquippedSkin")).toBe(SkinRules.Avatar)
	end)
end)

describe("SkinService.equip", function()
	it("saves an owned pick and shows it in EquippedSkin", function()
		local s = setup()
		local player = joined(s, 1, "")
		expect((s.service:equip(player, "CapyBaraBa", 1))).toBe("CapyBaraBa")
		expect(s.writes).toEqual({ { player = player, id = "CapyBaraBa" } })
		expect(attribute(player, "EquippedSkin")).toBe("CapyBaraBa")
		expect((s.service:equip(player, SkinRules.Avatar, 1.1))).toBe(SkinRules.Avatar)
		expect(attribute(player, "EquippedSkin")).toBe(SkinRules.Avatar)
	end)

	it("drops a skin the player doesn't own, a wrong type and a pick before the save loads, saving nothing", function()
		local s = setup()
		local player = joined(s, 1, "")
		expect(outcome(s.service:equip(player, "LilRizzler", 1))).toBe("nil/NotOwned")
		expect(outcome(s.service:equip(player, { id = "CapyBaraBa" }, 1.1))).toBe("nil/BadPayload")
		local early = fakePlayer(2)
		s.service:playerAdded(early)
		expect(outcome(s.service:equip(early, "CapyBaraBa", 1))).toBe("nil/NotLoaded")
		expect(#s.writes).toBe(0)
		expect(attribute(player, "EquippedSkin")).toBe("SirYapsalot") -- the picker snaps back to this
		expect(attribute(early, "EquippedSkin")).toBe(nil)
	end)

	it("drops spam past 4 a second", function()
		local s = setup()
		local player = joined(s, 1, "")
		for i = 1, 4 do
			expect((s.service:equip(player, "CapyBaraBa", 1 + i * 0.01))).toBe("CapyBaraBa")
		end
		expect(outcome(s.service:equip(player, "SirYapsalot", 1.5))).toBe("nil/RateLimited")
		expect(attribute(player, "EquippedSkin")).toBe("CapyBaraBa")
		expect(#s.writes).toBe(4)
	end)

	it("forgets a player who leaves", function()
		local s = setup()
		local player = joined(s, 1, "")
		s.service:equip(player, "CapyBaraBa", 1)
		s.service:playerRemoving(player)
		expect(s.service:trackedCount()).toBe(0)
	end)
end)

describe("SkinService.loadCharacter", function()
	it("spawns the player from a copy of their skin, then takes the copy away", function()
		local s = setup()
		local player = joined(s, 1, "CapyBaraBa")
		s.service:loadCharacter(player)
		expect(s.loads).toEqual({ { player = player, starter = "CapyBaraBa", isClone = true, count = 1 } })
		expect(s.starter:FindFirstChild("StarterCharacter")).toBe(nil)
		expect(s.folder:FindFirstChild("CapyBaraBa")).never.toBe(nil) -- the folder keeps its model
	end)

	it("spawns the avatar with no StarterCharacter, and a player not loaded yet in the DefaultSkin", function()
		local s = setup()
		local avatar = joined(s, 1, SkinRules.Avatar)
		s.service:loadCharacter(avatar)
		local early = fakePlayer(2)
		s.service:playerAdded(early)
		s.service:loadCharacter(early)
		expect(s.loads[1].starter).toBe(nil)
		expect(s.loads[1].count).toBe(0)
		expect(s.loads[2].starter).toBe("SirYapsalot")
	end)

	it("uses a pick only from the next spawn on", function()
		local s = setup()
		local player = joined(s, 1, "")
		s.service:loadCharacter(player)
		s.service:equip(player, "CapyBaraBa", 1)
		s.service:loadCharacter(player)
		expect(s.loads[1].starter).toBe("SirYapsalot")
		expect(s.loads[2].starter).toBe("CapyBaraBa")
	end)

	it("loads one player at a time, so two spawns never share StarterPlayer", function()
		local s = setup()
		local a = joined(s, 1, "SirYapsalot")
		local b = joined(s, 2, "CapyBaraBa")
		s.loadDelay.seconds = 0.05
		local done = 0
		task.spawn(function()
			s.service:loadCharacter(a)
			done += 1
		end)
		task.spawn(function()
			s.service:loadCharacter(b)
			done += 1
		end)
		local started = os.clock()
		while done < 2 and os.clock() - started < 2 do
			task.wait()
		end
		expect(done).toBe(2)
		expect(s.loads[1]).toEqual({ player = a, starter = "SirYapsalot", isClone = true, count = 1 })
		expect(s.loads[2]).toEqual({ player = b, starter = "CapyBaraBa", isClone = true, count = 1 })
		expect(s.starter:FindFirstChild("StarterCharacter")).toBe(nil)
	end)

	it("cleans up and lets the next spawn through when a load fails, passing the error on", function()
		local s = setup()
		local player = joined(s, 1, "SirYapsalot")
		s.loadError.message = "load broke"
		local ok, err = pcall(function(): nil
			s.service:loadCharacter(player)
			return nil
		end)
		expect(ok).toBe(false)
		expect(tostring(err)).toMatch("load broke")
		expect(s.starter:FindFirstChild("StarterCharacter")).toBe(nil)
		s.loadError.message = nil
		s.service:loadCharacter(player)
		expect(#s.loads).toBe(2)
	end)

	it("takes the place's own StarterCharacter out, so the avatar pick spawns the avatar", function()
		local folder = Instance.new("Folder")
		local placeDefault = Instance.new("Model")
		placeDefault.Name = "StarterCharacter"
		placeDefault.Parent = folder
		local service = SkinService.new({
			skins = (function()
				local skins = Instance.new("Folder")
				skinModel("SirYapsalot").Parent = skins
				return skins
			end)(),
			starterPlayer = folder,
			load = function() end,
			saved = function()
				return nil
			end,
			save = function()
				return false
			end,
			whenLoaded = function() end,
		})
		expect(folder:FindFirstChild("StarterCharacter")).toBe(nil)
		expect(service:trackedCount()).toBe(0)
	end)

	it("leaves the place's StarterCharacter alone when there are no usable skins", function()
		local folder = Instance.new("Folder")
		local placeDefault = Instance.new("Model")
		placeDefault.Name = "StarterCharacter"
		placeDefault.Parent = folder
		SkinService.new({
			skins = nil,
			starterPlayer = folder,
			load = function() end,
			saved = function()
				return nil
			end,
			save = function()
				return false
			end,
			whenLoaded = function() end,
		})
		expect(folder:FindFirstChild("StarterCharacter")).toBe(placeDefault)
	end)
end)

return nil
