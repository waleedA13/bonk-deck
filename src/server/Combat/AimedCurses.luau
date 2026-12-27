--!strict
-- The Curses players throw at each other with hands on (#106): one running Curse per player, and how many landed on
-- each this round. HandService decides whether a throw stands and calls `land`; what a Curse does over time is
-- Cards/Curse. The draft's Leader Curses (Cards/LeaderCurses) are kept apart and stay as they are.
--   A new Curse takes the running one's place. After Config.Hands.CursesPerRound landed, the same card again
--     included, the player is immune until the round ends; the last one still runs to its end.
--   Combat reads a cursed stat with `value` (spends nothing) and calls `spend` once per reload it starts. It reads the
--     head's size (Melon Head) with `headScale` for every pose it stores.
--   Listeners hear every change except a Curse running out: clients have its `endsAt`.
-- No services and no clock of its own: the caller passes server time. Nothing here yields.
-- Spec: tests/unit/server/Combat/AimedCurses.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CardTypes = require(ReplicatedStorage.Shared.Cards.CardTypes)
local Config = require(ReplicatedStorage.Shared.Config)
local Types = require(ReplicatedStorage.Shared.Types)
local Curse = require(script.Parent.Parent.Cards.Curse)

type Listener = (id: number, by: number?, replaced: string?) -> ()
type Entry = {
	curses: { Curse.ActiveCurse }, -- the effects of the last Curse that landed, also after it ended
	landed: number, -- Curses that landed this round
}

local entries: { [number]: Entry } = {} -- only players a Curse landed on this round
local listeners: { Listener } = {}

local AimedCurses = {}

-- Each listener in its own thread, so one that errors or yields can't stop the caller (a combat request) or the rest.
local function changed(id: number, by: number?, replaced: string?)
	for _, listener in table.clone(listeners) do
		if table.find(listeners, listener) then
			task.spawn(listener, id, by, replaced)
		end
	end
end

local function active(id: number, now: number): Curse.ActiveCurse?
	local entry = entries[id]
	if entry then
		for _, curse in entry.curses do
			if Curse.isActive(curse, now) then
				return curse
			end
		end
	end
	return nil
end

-- Puts `card` on `target`, in place of the Curse running on them. The caller has checked they aren't immune.
function AimedCurses.land(target: number, card: CardTypes.Card, by: number, now: number, roundEndsAt: number)
	local running = active(target, now)
	local curses: { Curse.ActiveCurse } = {}
	Curse.apply(curses, card, now, roundEndsAt)
	local before = entries[target]
	entries[target] = { curses = curses, landed = (if before then before.landed else 0) + 1 }
	changed(target, by, if running then running.cardId else nil)
end

function AimedCurses.isImmune(target: number): boolean
	local entry = entries[target]
	return entry ~= nil and entry.landed >= Config.Hands.CursesPerRound
end

-- The card id of the Curse running on `target`.
function AimedCurses.running(target: number, now: number): string?
	local curse = active(target, now)
	return if curse then curse.cardId else nil
end

-- `value` of `stat` for combatant `id`, with their running Curse on it.
function AimedCurses.value(id: number, stat: CardTypes.StatName, value: number, now: number): number
	local entry = entries[id]
	return if entry then Curse.value(entry.curses, stat, value, now) else value
end

-- How many times as big `id`'s head is: 1, or more under Melon Head.
function AimedCurses.headScale(id: number, now: number): number
	local entry = entries[id]
	if entry then
		for _, curse in entry.curses do
			local scale = curse.effect.headScale
			if scale and Curse.isActive(curse, now) then
				return scale
			end
		end
	end
	return 1
end

-- One real use of `stat` by `id` (a reload starting). Returns true when it spent a use of their Curse.
function AimedCurses.spend(id: number, stat: CardTypes.StatName, now: number): boolean
	local entry = entries[id]
	if entry == nil then
		return false
	end
	local before = {}
	for index, curse in entry.curses do
		before[index] = curse.usesLeft
	end
	Curse.spend(entry.curses, stat, now)
	for index, curse in entry.curses do
		if curse.usesLeft ~= before[index] then
			changed(id)
			return true
		end
	end
	return false
end

-- What clients see of `id`. `by` and `replaced` belong to a throw, so HandService adds them.
function AimedCurses.state(id: number, now: number): Types.AimedCursePayload
	local curse = active(id, now)
	return {
		target = id,
		cardId = if curse then curse.cardId else nil,
		endsAt = if curse then curse.endsAt else nil,
		usesLeft = if curse then curse.usesLeft else nil,
		immune = AimedCurses.isImmune(id),
	}
end

-- Everyone a Curse landed on this round, sorted.
function AimedCurses.targets(): { number }
	local ids = {}
	for id in entries do
		table.insert(ids, id)
	end
	table.sort(ids)
	return ids
end

-- A bot takes a leaver's slot (#22): the running Curse and the count go with it.
function AimedCurses.adopt(fromId: number, toId: number)
	local entry = entries[fromId]
	if entry then
		entries[fromId], entries[toId] = nil, entry
		changed(fromId)
		changed(toId)
	end
end

-- `id` left the match and nobody took the slot.
function AimedCurses.forget(id: number)
	if entries[id] then
		entries[id] = nil
		changed(id)
	end
end

-- The round is over: no Curses, and nobody is immune.
function AimedCurses.clear()
	local ids = AimedCurses.targets()
	table.clear(entries)
	for _, id in ids do
		changed(id)
	end
end

-- Calls `listener(id, by, replaced)` after every change to the Curse or the count of `id`. `by` (who threw it) and
-- `replaced` (the running Curse's card id it took the place of) only for a throw that landed. Returns a disconnect.
function AimedCurses.onChanged(listener: Listener): () -> ()
	table.insert(listeners, listener)
	return function()
		local index = table.find(listeners, listener)
		if index then
			table.remove(listeners, index)
		end
	end
end

-- For specs: no Curses, no listeners.
function AimedCurses.reset()
	table.clear(entries)
	table.clear(listeners)
end

return table.freeze(AimedCurses)
