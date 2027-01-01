--!strict
-- The real BotService with hands on (#105): its own fill, bodies, seat making and leaver takeover on the real round
-- loop, so its calls into the hands can't go missing. Fake players; the loop is stepped by hand. One match, in order.
-- A match told with stand-in bots: HandMatch.spec.luau.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local AimedCurses = require(ServerScriptService.Server.Combat.AimedCurses)
local BotService = require(ServerScriptService.Server.Bots.BotService)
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

local ME, PAL, NEW = -9301, -9302, -9303
local FIRST, LATER = Config.Hands.FirstDeal, Config.Hands.LaterDeal
local FULL = Config.Match.MaxPlayers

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
	function fake.GetAttributes(_self: any): { [string]: any }
		return attributes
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
-- Every HandState of the match with a card in it that its receiver doesn't hold: somebody else's hand.
local leaks: { string } = {}
local lastSent: { [number]: any } = {} -- the last HandState each player got
local hands: any = {
	FireClient = function(_self, to: any, payload: any)
		lastSent[to.UserId] = payload
		local own = HandService.handOf(to.UserId)
		for _, cardId in payload.cards do
			if own == nil or table.find(own.cards, cardId) == nil then
				table.insert(leaks, `{cardId} to {to.UserId}`)
			end
		end
		if payload.character and (own == nil or own.character ~= payload.character) then
			table.insert(leaks, `{payload.character} to {to.UserId}`)
		end
	end,
	FireAllClients = function()
		table.insert(leaks, "a hand to everyone")
	end,
}
local serviceDeps: any = HandService.defaults({ HandState = hands, CardPlayed = quiet, AimedCurse = quiet }, playerOf)
local roundDeps: any = HandRounds.defaults(playerOf)
local deckOf = roundDeps.deckOf
roundDeps.deckOf = function(id: number): { string }
	return if id == NEW then table.create(25, "Zoomies") else deckOf(id) -- a deck no bot can have
end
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
		nextPhase()
		expect(RoundService.phase()).toBe("Round")
		for id in BotService.list() do
			expect(until_(function()
				return #cardsOf(id) < FIRST
			end)).toBe(true)
		end
		expect(#cardsOf(ME)).toBe(FIRST)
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

	it("moves a leaver's hand and character card to the bot that takes the slot", function()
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
		expect(HandService.handOf(ME)).toBeNil()
	end)

	it("gives a player back from the menu the same 3, and drops the hand of the bot that made room", function()
		local before = inMatch()
		expect(press(me, true)).toBe("Join")
		nextPhase()
		expect(RoundService.phase()).toBe("Round")
		expect(cardsOf(ME)).toEqual(dealt)
		expect(characterOf(ME)).toBe("HotSpring")
		local gone = added(inMatch(), before)
		expect(#gone).toBe(1)
		expect(HandService.handOf(gone[1])).toBeNil()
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
		expect(characterOf(PAL)).toBe("PaperPlateArmor")
	end)
end)

-- waleedA13, 2026-12-31: you never see another player's unused cards, only the ones they have played this round.
describe("BotService with hands on keeps every hand private", function()
	-- Every attribute that names a card in somebody's hand now. Every client can read attributes.
	local function shown(): { string }
		local list: { string } = {}
		local held: { [string]: boolean } = {}
		for id in inMatch() do
			for _, cardId in cardsOf(id) do
				held[cardId] = true
			end
			local character = characterOf(id)
			if character then
				held[character] = true
			end
		end
		assert(next(held), "nobody holds a card")
		local function read(from: any)
			for name, value in from:GetAttributes() do
				for cardId in held do
					-- these two name the gun someone has out, which may be a copy of a weapon card still in a hand
					local isGun = name == "Weapon" or name == "CardWeapon"
					if not isGun and string.find(tostring(value), cardId, 1, true) then
						table.insert(list, `{name} = {value}`)
					end
				end
			end
		end
		read(workspace)
		for _, player in players do
			read(player)
			read(player.Character or workspace)
		end
		for _, bot in BotService.list() do
			read(bot.model or workspace)
		end
		return list
	end

	it("deals a new player in a bot's seat from their own deck, never that bot's hand", function()
		local before = inMatch()
		expect(press(fakePlayer(NEW), true)).toBe("Join")
		nextPhase()
		expect(HandService.handOf(NEW)).toBeNil()
		expect(lastSent[NEW]).toBeNil()
		expect(shown()).toEqual({}) -- the 3 new cards are out
		nextPhase()
		expect(RoundService.phase()).toBe("Round")
		expect(#added(inMatch(), before)).toBe(1) -- the bot that made room
		expect(lastSent[NEW].cards).toEqual(table.create(FIRST, "Zoomies"))
	end)

	it("puts no card of a hand in an attribute", function()
		expect(shown()).toEqual({})
	end)

	it("sent nobody a card of somebody else's hand in all of this match", function()
		expect(leaks).toEqual({})
	end)
end)

return nil
