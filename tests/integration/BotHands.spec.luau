--!strict
-- The real BotService with hands on (#105): its own fill, bodies, seat making and leaver takeover on the real round
-- loop, so its calls into the hands can't go missing. Fake players; the loop is stepped by hand. One match, in order.
-- A match told with stand-in bots: HandMatch.spec.luau.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local AimedCurses = require(ServerScriptService.Server.Combat.AimedCurses)
local BotService = require(ServerScriptService.Server.Bots.BotService)
local BotSkins = require(ServerScriptService.Server.Bots.BotSkins)
local CharacterCards = require(ReplicatedStorage.Shared.Cards.CharacterCards)
local CombatService = require(ServerScriptService.Server.Combat.CombatService)
local Config = require(ReplicatedStorage.Shared.Config)
local DraftService = require(ServerScriptService.Server.Draft.DraftService)
local HandRounds = require(ServerScriptService.Server.Hands.HandRounds)
local HandService = require(ServerScriptService.Server.Hands.HandService)
local MatchEntryService = require(ServerScriptService.Server.Rounds.MatchEntryService)
local RoundService = require(ServerScriptService.Server.Rounds.RoundService)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterAll = JestGlobals.afterAll

local ME, PAL = -9301, -9302
local FIRST, LATER = Config.Hands.FirstDeal, Config.Hands.LaterDeal
local FULL = Config.Match.MaxPlayers

-- Six of our skins, one for everyone in a full match, as SkinService leaves them at start: with the head height it
-- measured (#307).
local skins = Instance.new("Folder")
skins.Name = "Skins"
for _, name in { "SirYapsalot", "Forge", "Iris", "Rook", "CapyBaraBa", "LilRizzler" } do
	local skin = Instance.new("Model")
	skin.Name = name
	skin:SetAttribute("HeadOffset", 1.6)
	skin:SetAttribute("SkinForSpec", name) -- a body carries its bot's name
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Parent = skin
	skin.PrimaryPart = root
	Instance.new("Humanoid").Parent = skin
	skin.Parent = skins
end
skins.Parent = ReplicatedStorage

-- Two nodes high above everything, with a clear line between them: a map for the bots that are put up there.
local NODE_A, NODE_B = Vector3.new(-40, 899.5, 0), Vector3.new(-40, 899.5, 60)
local nodes = Instance.new("Folder")
nodes.Name = "NodesForSpec"
for id, node in { SpecA = { NODE_A, "SpecB" }, SpecB = { NODE_B, "SpecA" } } :: { [string]: { any } } do
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.Size = Vector3.one
	part.Position = node[1]
	part:SetAttribute("NodeId", id)
	part:SetAttribute("Links", node[2])
	part:AddTag("BotNode")
	part.Parent = nodes
end
nodes.Parent = workspace

local enabled = true
local players: { [number]: any } = {}
local models: { Model } = {}
local clock = os.clock() -- MatchEntryService limits requests: each one here comes 100 s after the last

local function fakePlayer(id: number, skin: string?): any
	local fake = { UserId = id, DisplayName = `P{id}`, Name = `P{id}`, Parent = workspace, Character = nil :: Model? }
	local attributes: { [string]: any } = { EquippedSkin = skin }
	function fake.SetAttribute(_self: any, key: string, value: any)
		attributes[key] = value
	end
	function fake.GetAttribute(_self: any, key: string): any
		return attributes[key]
	end
	function fake.GetNetworkPing(_self: any): number
		return 0
	end
	function fake.IsDescendantOf(self: any): boolean
		return self.Parent ~= nil
	end
	function fake.LoadCharacterAsync(self: any)
		if self.Character then
			self.Character:Destroy()
		end
		local model = Instance.new("Model")
		local root = Instance.new("Part")
		root.Name = "HumanoidRootPart"
		root.Anchored = true
		root.Parent = model
		Instance.new("Humanoid").Parent = model
		model.PrimaryPart = root
		model:PivotTo(CFrame.new(0, 500, 0))
		model.Parent = workspace
		table.insert(models, model)
		self.Character = model
		CombatService.track(id, model, self)
	end
	players[id] = fake
	return fake
end

local function playerOf(id: number): any
	return players[id]
end

local function press(player: any, ready: boolean): string?
	clock += 100
	return (MatchEntryService.request(player, { ready = ready }, clock))
end

local function nextPhase()
	RoundService.step(RoundService.snapshot().endsAt)
	task.wait()
end

local function until_(done: () -> boolean): boolean
	local stop = os.clock() + 4 -- a spec gets 5 s
	while not done() and os.clock() < stop do
		task.wait()
	end
	return done()
end

local function inMatch(): { [number]: boolean }
	local set: { [number]: boolean } = {}
	for _, id in RoundService.snapshot().participants do
		set[id] = true
	end
	return set
end

-- Who is in `after` and not in `before`.
local function added(before: { [number]: boolean }, after: { [number]: boolean }): { number }
	local list = {}
	for id in after do
		if not before[id] then
			table.insert(list, id)
		end
	end
	return list
end

local function cardsOf(id: number): { string }
	local hand = HandService.handOf(id)
	return if hand then table.clone(hand.cards) else {}
end

local function characterOf(id: number): string?
	local hand = HandService.handOf(id)
	return if hand then hand.character else nil
end

local quiet: any = {
	FireClient = function() end,
	FireAllClients = function() end,
}
local serviceDeps: any = HandService.defaults({ HandState = quiet, CardPlayed = quiet, AimedCurse = quiet }, playerOf)
local roundDeps: any = HandRounds.defaults(playerOf)
local draftDeps: any = table.clone(DraftService.Defaults)
for _, deps in { serviceDeps, roundDeps } do
	deps.enabled = function()
		return enabled
	end
end
draftDeps.handsOn = serviceDeps.enabled
draftDeps.sendOffers = function() end
HandService.use(serviceDeps)
HandRounds.use(roundDeps)
DraftService.use(draftDeps)

local serverLeft: ((player: any) -> ())? = nil
HandService.start({
	PlayerAdded = { Connect = function() end } :: any,
	PlayerRemoving = {
		Connect = function(_self: any, handler: (player: any) -> ())
			serverLeft = handler
		end,
	} :: any,
})
local stopDraft = RoundService.onPhase(DraftService.phase)
HandRounds.start()
BotService.start()

afterAll(function()
	for _, player in players do
		press(player, false)
	end
	until_(function() -- no player left: BotService sends its bots home
		return next(BotService.list()) == nil
	end)
	for _ = 1, 5 do
		if RoundService.phase() ~= "Intermission" then
			nextPhase()
		end
	end
	enabled = false
	stopDraft()
	for _, model in models do
		model:Destroy()
	end
	local folder = workspace:FindFirstChild("Bots") -- BotBody's; other specs bring their own
	if folder then
		folder:Destroy()
	end
	skins:Destroy()
	nodes:Destroy()
end)

describe("BotService with hands on", function()
	local me, pal = fakePlayer(ME, "CapyBaraBa"), fakePlayer(PAL, "Forge")
	local dealt: { string } = {} -- the 3 cards ME saw before going to the menu

	it("fills the match with bots that play their cards as they spawn", function()
		press(me, true)
		press(pal, true)
		RoundService.step(workspace:GetServerTimeNow())
		expect(until_(function()
			return #RoundService.snapshot().participants == FULL
		end)).toBe(true)
		pal:SetAttribute("EquippedSkin", "LilRizzler") -- a skin that a bot wears in the lobby, like a player who joins late
		nextPhase()
		expect(RoundService.phase()).toBe("Round")
		for id in BotService.list() do
			expect(until_(function()
				return #cardsOf(id) < FIRST
			end)).toBe(true)
		end
		expect(#cardsOf(ME)).toBe(FIRST)
	end)

	it("leaves every bot's character card in its hand (waleedA13, #430)", function()
		for id in BotService.list() do -- each one has played its other cards by now
			local card = CharacterCards.forSkin(BotSkins.of(id))
			assert(card, "every one of our skins has a card")
			expect(characterOf(id)).toBe(card)
		end
	end)

	it("deals no bot Bubble Wrap Armor (waleedA13, #430)", function()
		for id in BotService.list() do
			local hand = HandService.handOf(id)
			assert(hand, "every bot holds a hand")
			expect(table.find(hand.deck, "BubbleWrapArmor")).toBeNil()
		end
	end)

	it("has a bot throw its Curse at the player it fights (#106)", function()
		local ids = {}
		for id in BotService.list() do
			table.insert(ids, id)
		end
		table.sort(ids)
		local thrower, target = ids[1], ids[2]
		for place, id in { thrower, target } do -- alone, high up and close enough to notice each other
			local root = BotService.list()[id].root :: BasePart
			root.Anchored = true
			root.CFrame = CFrame.new(place * 15, 900, 0)
		end
		HandService.give(thrower, { deck = {}, pile = {}, cards = { "SauceTrail" }, character = nil })
		HandRounds.playAll(thrower, "Tank", workspace:GetServerTimeNow() - 10) -- its wait is over
		expect(until_(function()
			CombatService.sample()
			return AimedCurses.running(target, workspace:GetServerTimeNow()) == "SauceTrail"
		end)).toBe(true)
		expect(#cardsOf(thrower)).toBe(0)
	end)

	it("has a bot jump now and then while it fights, once it walks straight at its next node (#430)", function()
		local ids = {}
		for id in BotService.list() do
			table.insert(ids, id)
		end
		table.sort(ids)
		local jumper, other = BotService.list()[ids[1]], BotService.list()[ids[2]]
		for place, bot in { jumper, other } do -- at the first node, close enough to notice each other
			local root = bot.root :: BasePart
			root.Anchored = true
			root.CFrame = CFrame.new(NODE_A + Vector3.new((place - 1) * 20, 0.5, 0))
		end
		local body = jumper.humanoid :: any
		local standIn = { -- no physics up there: a body on the floor that never gets anywhere
			Health = 100,
			MaxHealth = 100,
			WalkSpeed = 16,
			JumpHeight = 7.2,
			FloorMaterial = Enum.Material.Plastic,
			AutoRotate = true,
			Jump = false,
			to = Vector3.zero,
			MoveTo = function(self: any, to: Vector3)
				self.to = to
			end,
		}
		jumper.humanoid = standIn :: any
		jumper.jumpAt, jumper.airUntil = 0, 0
		local root = jumper.root :: BasePart
		root.AssemblyLinearVelocity = Vector3.new(0, 0, -16) -- it came the other way and turns
		until_(function()
			return standIn.to == NODE_B
		end)
		task.wait(0.4) -- four thinks
		local onTurn = standIn.Jump
		root.AssemblyLinearVelocity = Vector3.new(0, 0, 16)
		local jumped = until_(function()
			return standIn.Jump and jumper.airUntil > 0 -- a stuck bot hops as well, that one isn't it
		end)
		jumper.humanoid = body
		expect(standIn.to).toBe(NODE_B)
		expect(onTurn).toBe(false)
		expect(jumped).toBe(true)
	end)

	it("dresses every bot in a skin that nobody else in the match wears (#430)", function()
		local worn: { [string]: boolean } = { CapyBaraBa = true, LilRizzler = true } -- the two players'
		local bots = 0
		for _, bot in BotService.list() do
			local skin = (bot.model :: Model):GetAttribute("SkinForSpec") :: string?
			assert(skin, `{bot.name} wears no skin`)
			expect(worn[skin]).toBeNil()
			worn[skin] = true
			bots += 1
		end
		expect(bots).toBe(FULL - 2)
	end)

	it("moves a leaver's hand, character card and skin to the bot that takes the slot", function()
		nextPhase()
		expect(RoundService.phase()).toBe("Draft")
		local before, held = inMatch(), cardsOf(ME)
		expect(#held).toBe(FIRST + LATER)
		dealt = table.move(held, FIRST + 1, FIRST + LATER, 1, {})
		expect(press(me, false)).toBe("Leave")
		local new = added(before, inMatch())
		expect(#new).toBe(1)
		expect(cardsOf(new[1])).toEqual(held)
		expect(characterOf(new[1])).toBe("HotSpring")
		expect(BotSkins.of(new[1])).toBe("CapyBaraBa")
		expect(HandService.handOf(ME)).toBeNil()
	end)

	it("deals every bot the character card of the skin it wears (#430)", function()
		for id in BotService.list() do
			local card = CharacterCards.forSkin(BotSkins.of(id))
			assert(card, "every one of our skins has a card")
			expect(characterOf(id)).toBe(card)
		end
	end)

	it("gives a player back from the menu the same 3, and drops the hand and skin of the bot that made room", function()
		local before = inMatch()
		expect(press(me, true)).toBe("Join")
		nextPhase()
		expect(RoundService.phase()).toBe("Round")
		expect(cardsOf(ME)).toEqual(dealt)
		expect(characterOf(ME)).toBe("HotSpring")
		local gone = added(inMatch(), before)
		expect(#gone).toBe(1)
		expect(HandService.handOf(gone[1])).toBeNil()
		expect(BotSkins.of(gone[1])).toBeNil() -- free for another bot (#430)
	end)

	it("adds no second bot for a player who is knocked out and leaves again with nothing won (#135)", function()
		expect(RoundService.snapshot().wins[ME] or 0).toBe(0)
		me.Character.Humanoid.Health = 0 -- knocked out, then the menu
		RoundService.step(workspace:GetServerTimeNow()) -- the round finds the body down; Died may not come in CI
		expect(table.find(RoundService.snapshot().knockoutOrder, ME)).never.toBeNil()
		local before = inMatch()
		expect(press(me, false)).toBe("Leave")
		expect(added(before, inMatch())).toEqual({})
		expect(#RoundService.snapshot().participants).toBe(FULL - 1)
		expect(HandService.handOf(ME)).toBeNil()
	end)

	it("keeps the hand for the bot when the player leaves the server, and gives the same 3 on a rejoin", function()
		expect(press(me, true)).toBe("Join") -- someone has to stay for a takeover
		for _, id in cardsOf(PAL) do
			HandService.play(PAL, id) -- makes room, so all 3 new cards fit in the hand
		end
		local kept = #cardsOf(PAL)
		nextPhase()
		expect(RoundService.phase()).toBe("Draft")
		expect(HandService.handOf(ME)).toBeNil() -- no deal between rounds: theirs comes at the round start
		local before, held = inMatch(), cardsOf(PAL)
		expect(#held).toBe(kept + LATER)
		pal.Parent = nil
		assert(serverLeft, "HandService listens for leavers")(pal) -- the hands hear of it before the round loop does
		RoundService.playerLeaving(PAL)
		local new = added(before, inMatch())
		expect(#new).toBe(1)
		expect(cardsOf(new[1])).toEqual(held)
		task.wait()
		expect(HandService.handOf(PAL)).toBeNil()
		local back = fakePlayer(PAL) -- the save isn't loaded yet; the character card is still theirs
		expect(press(back, true)).toBe("Join")
		nextPhase()
		expect(RoundService.phase()).toBe("Round")
		expect(#cardsOf(ME)).toBe(LATER)
		expect(cardsOf(PAL)).toEqual(table.move(held, kept + 1, kept + LATER, 1, {}))
		expect(characterOf(PAL)).toBe(CharacterCards.forSkin("LilRizzler"))
	end)
end)

return nil
