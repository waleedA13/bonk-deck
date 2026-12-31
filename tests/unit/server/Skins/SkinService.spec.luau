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
local sideBySide = require(ReplicatedStorage.Tests.support.sideBySide)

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
	humanoid.HipHeight = 2.19
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(2, 2, 1)
	root.Parent = model
	model.PrimaryPart = root
	local head = Instance.new("Part")
	head.Name = "Head"
	head.Position = Vector3.new(0, 1.65, 0)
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
	delayFor: { [Player]: number }, -- one player's load takes this long instead (a hung load)
	loadError: { message: string? },
	left: { [Player]: boolean },
	headOffsets: { [Player]: number }, -- the HeadOffset attribute of the body each player loaded with
	skinIds: { [Player]: string }, -- and its SkinId attribute
	kept: { [Player]: boolean }, -- whether the copy the load started with was still in StarterPlayer at its end
}

type Options = {
	noFolder: boolean?,
	models: { Model }?,
	default: string?,
	placeStarter: boolean?, -- the place has its own StarterCharacter ("Place" to the spec)
	lockSeconds: number?,
}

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
	if opts.placeStarter then
		local place = skinModel("StarterCharacter")
		place:SetAttribute("SkinIdForSpec", "Place")
		place.Parent = starter
	end
	local s = {
		folder = folder,
		starter = starter,
		saved = {},
		loadOutcome = {},
		waiting = {},
		writes = {},
		loads = {},
		loadDelay = { seconds = 0 },
		delayFor = {},
		loadError = { message = nil },
		left = {},
		headOffsets = {},
		skinIds = {},
		kept = {},
	} :: Setup
	s.service = SkinService.new({
		skins = if opts.noFolder then nil else folder,
		starterPlayer = starter,
		lockSeconds = opts.lockSeconds,
		load = function(player: Player)
			local found = starter:FindFirstChild("StarterCharacter")
			local count = 0
			for _, child in starter:GetChildren() do
				if child.Name == "StarterCharacter" then
					count += 1
				end
			end
			local name = if found then found:GetAttribute("SkinIdForSpec") :: string? else nil
			s.headOffsets[player] = if found then found:GetAttribute("HeadOffset") :: any else nil
			s.skinIds[player] = if found then found:GetAttribute("SkinId") :: any else nil
			table.insert(s.loads, {
				player = player,
				starter = name,
				isClone = found ~= nil and found.Parent == starter and found ~= folder:FindFirstChild(name or ""),
				count = count,
			})
			local delay = s.delayFor[player] or s.loadDelay.seconds
			if delay > 0 then
				task.wait(delay)
			end
			s.kept[player] = found == nil or found.Parent == starter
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
		isInGame = function(player: Player): boolean
			return not s.left[player]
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

	it("shows the DefaultSkin for a save that still holds Avatar, and leaves the save alone", function()
		local s = setup()
		expect(attribute(joined(s, 1, SkinRules.Avatar), "EquippedSkin")).toBe("SirYapsalot")
		expect(#s.writes).toBe(0)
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

	it("works with no Skins folder: nothing owned, no EquippedSkin, the place's own spawn", function()
		local s = setup({ noFolder = true })
		local player = joined(s, 1, "SirYapsalot")
		expect(attribute(player, "OwnedSkins")).toBe("")
		expect(attribute(player, "EquippedSkin")).toBe(nil)
		s.service:loadCharacter(player)
		expect(s.loads[1].starter).toBe(nil)
	end)
end)

describe("SkinService.equip", function()
	it("saves an owned pick and shows it in EquippedSkin", function()
		local s = setup()
		local player = joined(s, 1, "")
		expect((s.service:equip(player, "CapyBaraBa", 1))).toBe("CapyBaraBa")
		expect(s.writes).toEqual({ { player = player, id = "CapyBaraBa" } })
		expect(attribute(player, "EquippedSkin")).toBe("CapyBaraBa")
		expect(outcome(s.service:equip(player, SkinRules.Avatar, 1.1))).toBe("nil/NotOwned")
		expect(attribute(player, "EquippedSkin")).toBe("CapyBaraBa")
		expect(#s.writes).toBe(1)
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
	local test = sideBySide()

	it("spawns the player from a copy of their skin, then takes the copy away", function()
		local s = setup()
		local player = joined(s, 1, "CapyBaraBa")
		s.service:loadCharacter(player)
		expect(s.loads).toEqual({ { player = player, starter = "CapyBaraBa", isClone = true, count = 1 } })
		expect(s.starter:FindFirstChild("StarterCharacter")).toBe(nil)
		expect(s.folder:FindFirstChild("CapyBaraBa")).never.toBe(nil) -- the folder keeps its model
	end)

	it("writes the skin's id on the body, whose name is the player's: watched hands need it (#443)", function()
		local s = setup()
		local player = joined(s, 1, "CapyBaraBa")
		s.service:loadCharacter(player)
		expect(s.skinIds[player]).toBe("CapyBaraBa")
	end)

	it("spawns the body with its skin's measured head height, for combat's head zone (#307)", function()
		local low = skinModel("CapyBaraBa")
		local head = low:FindFirstChild("Head") :: BasePart
		head.Position = Vector3.new(0, 0.75, 0)
		low:SetAttribute("HeadOffset", 9) -- a leftover in the place is measured over
		local s = setup({ models = { skinModel("SirYapsalot"), low } })
		local player = joined(s, 1, "CapyBaraBa")
		s.service:loadCharacter(player)
		expect(s.headOffsets[player]).toBeCloseTo(0.75, 5)
	end)

	it("spawns a saved Avatar, and a player not loaded yet, in the DefaultSkin: no own avatar in a match", function()
		local s = setup()
		local avatar = joined(s, 1, SkinRules.Avatar)
		s.service:loadCharacter(avatar)
		local early = fakePlayer(2)
		s.service:playerAdded(early)
		s.service:loadCharacter(early)
		expect(s.loads[1]).toEqual({ player = avatar, starter = "SirYapsalot", isClone = true, count = 1 })
		expect(s.loads[2].starter).toBe("SirYapsalot")
		expect(attribute(avatar, "EquippedSkin")).toBe("SirYapsalot") -- the menu shows what they spawn in
	end)

	it("lets the next spawn through when a skin can't be copied, spawning the place's own StarterCharacter", function()
		local s = setup({ placeStarter = true })
		local a = joined(s, 1, "SirYapsalot")
		local b = joined(s, 2, "CapyBaraBa")
		local sir = s.folder:FindFirstChild("SirYapsalot") :: Model
		sir.Archivable = false -- Clone() gives nil now
		s.service:loadCharacter(a)
		s.service:loadCharacter(b)
		expect(s.loads[1]).toEqual({ player = a, starter = "Place", isClone = true, count = 1 })
		expect(s.loads[2]).toEqual({ player = b, starter = "CapyBaraBa", isClone = true, count = 1 })
		expect(s.starter:FindFirstChild("StarterCharacter")).toBe(nil)
	end)

	it("still spawns, with no StarterCharacter, when a skin can't be copied and the place has none", function()
		local s = setup()
		local a = joined(s, 1, "SirYapsalot")
		local sir = s.folder:FindFirstChild("SirYapsalot") :: Model
		sir.Archivable = false
		s.service:loadCharacter(a)
		s.service:loadCharacter(joined(s, 2, "CapyBaraBa"))
		expect(s.loads[1].starter).toBe(nil)
		expect(s.loads[1].count).toBe(0)
		expect(s.loads[2].starter).toBe("CapyBaraBa")
	end)

	test("stops waiting after lockSeconds for a load that hangs, so one stuck spawn can't block everyone", function()
		local s = setup({ lockSeconds = 0.2 })
		local stuck = joined(s, 1, "SirYapsalot")
		local after = joined(s, 2, "CapyBaraBa")
		s.delayFor[stuck] = 1
		local stuckDone = false
		task.spawn(function()
			s.service:loadCharacter(stuck)
			stuckDone = true
		end)
		local started = os.clock()
		s.service:loadCharacter(after)
		local waited = os.clock() - started
		expect(stuckDone).toBe(false)
		expect(waited < 0.6).toBe(true)
		-- the stuck load's copy was taken away first, so the next load saw only its own
		expect(s.loads[2]).toEqual({ player = after, starter = "CapyBaraBa", isClone = true, count = 1 })
		while not stuckDone and os.clock() - started < 3 do
			task.wait()
		end
		expect(stuckDone).toBe(true)
		expect(s.starter:FindFirstChild("StarterCharacter")).toBe(nil)
		s.service:loadCharacter(after) -- the late finish didn't leave the lock held
		expect(#s.loads).toBe(3)
	end)

	test("lets waiters behind a hung load take over one at a time, never from each other", function()
		local s = setup({ lockSeconds = 0.2 })
		local stuck = joined(s, 1, "SirYapsalot")
		local b = joined(s, 2, "CapyBaraBa")
		local c = joined(s, 3, "SirYapsalot")
		s.delayFor[stuck] = 1
		s.delayFor[b] = 0.1 -- each load is shorter than lockSeconds, so nobody should take it from them
		s.delayFor[c] = 0.1
		local done = 0
		for _, player in { stuck, b, c } do
			task.spawn(function()
				s.service:loadCharacter(player)
				done += 1
			end)
		end
		local started = os.clock()
		while done < 3 and os.clock() - started < 3 do
			task.wait()
		end
		expect(done).toBe(3)
		expect(s.kept[b]).toBe(true)
		expect(s.kept[c]).toBe(true)
		expect(s.kept[stuck]).toBe(false) -- the hung one is the only load given up on
		expect(s.starter:FindFirstChild("StarterCharacter")).toBe(nil)
	end)

	it("doesn't spawn a player who left while waiting for their turn", function()
		local s = setup()
		local a = joined(s, 1, "SirYapsalot")
		local gone = joined(s, 2, "CapyBaraBa")
		s.loadDelay.seconds = 0.1
		task.spawn(function()
			s.service:loadCharacter(a)
		end)
		task.defer(function()
			s.left[gone] = true
		end)
		s.service:loadCharacter(gone)
		expect(#s.loads).toBe(1)
		expect(s.loads[1].player).toBe(a)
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

	it("takes the place's own StarterCharacter out when there are skins, so a skin's copy is the only one", function()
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
