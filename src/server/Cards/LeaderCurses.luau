--!strict
-- The one curse list and its target (#16): the Leader at the start of a round, hit by every Curse picked in the
-- draft before it. The draft calls `set` once per round start with `now` = the round's start, so a 10 s Sauce Trail
-- runs for the round's first 10 s, `clear` when a draft opens or a match starts, and `forget` when a player leaves
-- with nobody taking their slot, and `handOver` when a bot takes it (#22). No remote can name a target: only the draft's close writes it, from the round loop's
-- Leader.
-- Combat reads a cursed stat with `value` (read-only) and calls `spend` once per reload it starts. Clients get
-- `state` through Remotes.CurseState (#23 draws it). A repeated Curse refreshes rather than stacks (Curse.apply).
-- Spec: tests/unit/server/Cards/LeaderCurses.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CardTypes = require(ReplicatedStorage.Shared.Cards.CardTypes)
local Types = require(ReplicatedStorage.Shared.Types)
local Curse = require(script.Parent.Curse)

type Listener = (previousTarget: number?) -> ()

local target: number? = nil
local curses: { Curse.ActiveCurse } = {}
local listeners: { Listener } = {}

-- Each listener in its own thread, so one that errors or yields can't stop the caller (a combat request) or the
-- rest. A listener disconnected during this dispatch isn't called later in it.
local function changed(previousTarget: number?)
	for _, listener in table.clone(listeners) do
		if table.find(listeners, listener) then
			task.spawn(listener, previousTarget)
		end
	end
end

local LeaderCurses = {}

-- Starts this round's curses on `newTarget`, replacing last round's list. `now` is the round's start and
-- `roundEndsAt` its end (server time); every curse ends by then.
function LeaderCurses.set(newTarget: number, cards: { CardTypes.Card }, now: number, roundEndsAt: number)
	local previous = target
	target = newTarget
	curses = {}
	for _, card in cards do
		Curse.apply(curses, card, now, roundEndsAt)
	end
	changed(previous)
end

-- `value` of `stat` for combatant `id`, with the running curses on it if `id` is the target. Spends nothing.
function LeaderCurses.value(id: number, stat: CardTypes.StatName, value: number, now: number): number
	if id ~= target then
		return value
	end
	return Curse.value(curses, stat, value, now)
end

-- One real use of `stat` by `id` (a reload starting). Returns true when it spent a curse use.
function LeaderCurses.spend(id: number, stat: CardTypes.StatName, now: number): boolean
	if id ~= target then
		return false
	end
	local before = {}
	for index, curse in curses do
		before[index] = curse.usesLeft
	end
	Curse.spend(curses, stat, now)
	for index, curse in curses do
		if curse.usesLeft ~= before[index] then
			changed(target)
			return true
		end
	end
	return false
end

-- Ends every curse (a draft opens, a match starts).
function LeaderCurses.clear()
	if target == nil and #curses == 0 then
		return
	end
	local previous = target
	target = nil
	curses = {}
	changed(previous)
end

-- Combatant `id` left the match and nobody took the slot: if they are the target, their curses die with them (plan
-- 4.8). Their wins left too, so nobody else inherits the curses.
function LeaderCurses.forget(id: number)
	if id == target then
		LeaderCurses.clear()
	end
end

-- A bot took the slot of `fromId` (#22): it has their round wins, so it is the Leader they were, and the running
-- curses on them carry on against the bot.
function LeaderCurses.handOver(fromId: number, toId: number)
	if fromId == target then
		target = toId
		changed(fromId)
	end
end

-- What clients see: the target and its running curses, one entry per curse effect.
function LeaderCurses.state(now: number): Types.CurseStatePayload
	local running = {}
	for _, curse in curses do
		if Curse.isActive(curse, now) then
			table.insert(running, { cardId = curse.cardId, endsAt = curse.endsAt, usesLeft = curse.usesLeft })
		end
	end
	return { target = target, curses = running }
end

-- Calls `listener(previousTarget)` after every set, clear and spend that used a curse. Returns a disconnect.
function LeaderCurses.onChanged(listener: Listener): () -> ()
	table.insert(listeners, listener)
	return function()
		local index = table.find(listeners, listener)
		if index then
			table.remove(listeners, index)
		end
	end
end

-- For specs: no target, no curses, no listeners.
function LeaderCurses.reset()
	target = nil
	curses = {}
	table.clear(listeners)
end

return table.freeze(LeaderCurses)
