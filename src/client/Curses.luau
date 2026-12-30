--!strict
-- Who a thrown Curse is on and who is immune, with hands on (#109): the server's AimedCurse, its last word on each
-- combatant id (a player's UserId, or a bot's). The remote has one listener, this one: Roblox hands the events queued
-- before a client was ready to the first listener only. Everything else asks or listens here.
-- Nothing here ends with a knockout: whoever draws it hides it for someone who is out.
-- Spec: tests/unit/client/Curses.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)

local Curses = {}

Curses.HIT = 1 -- s from the server's word on a throw to its card's hit (ViewmodelCard's activate and LETS_GO, CardPlayLook.FLIGHT)

export type On = Types.AimedCursePayload
type Listener = (on: On) -> ()

local states: { [number]: On } = {} -- only players with something on them
local throws: { [number]: { cardId: string, target: number } } = {} -- each thrower's last throw that landed
local hits: { [number]: number } = {} -- when the card last thrown at each player hits them (os.clock)
local listeners: { Listener } = {}
local connection: RBXScriptConnection? = nil

local function finite(n: any): boolean
	return typeof(n) == "number" and n == n and math.abs(n) ~= math.huge
end

-- `payload` comes from the server, but its shape is still checked before anything is drawn from it.
function Curses.receive(payload: any)
	if typeof(payload) ~= "table" or not finite(payload.target) or typeof(payload.immune) ~= "boolean" then
		return
	end
	local on: On = payload
	local cardId = on.cardId
	if cardId and finite(on.by) then
		throws[on.by :: number] = { cardId = cardId, target = on.target }
		hits[on.target] = os.clock() + Curses.HIT
	end
	local last = table.clone(on)
	last.by, last.replaced = nil, nil -- only the message of a throw is a throw
	states[on.target] = if cardId or on.immune then last else nil :: any
	for _, listener in listeners do
		task.spawn(listener, on)
	end
end

-- The Curse on `id` at server time `now`.
function Curses.running(id: number, now: number): string?
	local on = states[id]
	return if on and on.cardId and now < (on.endsAt or math.huge) then on.cardId else nil
end

function Curses.immune(id: number): boolean
	local on = states[id]
	return on ~= nil and on.immune
end

-- Who `by`'s last throw landed on, if it was `cardId`. The server says so just before its CardPlayed.
function Curses.thrownAt(by: number, cardId: string): number?
	local throw = throws[by]
	return if throw and throw.cardId == cardId then throw.target else nil
end

-- The card just thrown at `target` first waits its turn in the thrower's hand: it hits in `delay` seconds.
function Curses.arrives(target: number, delay: number)
	hits[target] = os.clock() + delay
end

-- Calls `act` as the card last thrown at `target` hits them: at once if it has.
function Curses.whenHit(target: number, act: () -> ())
	local left = (hits[target] or 0) - os.clock()
	if left > 0 then
		task.delay(left, Curses.whenHit, target, act)
	else
		act()
	end
end

-- Calls `listener` with every message, and first with what is on everyone now (`by` nil: those aren't new throws).
function Curses.listen(listener: Listener)
	for _, on in states do
		task.spawn(listener, on)
	end
	table.insert(listeners, listener)
end

function Curses.start()
	if connection then
		return
	end
	local Remotes = require(ReplicatedStorage.Shared.Remotes) -- here, so the specs can load this file
	connection = Remotes.AimedCurse.OnClientEvent:Connect(Curses.receive)
end

-- For the specs: nobody is cursed and nobody listens.
function Curses.reset()
	table.clear(states)
	table.clear(throws)
	table.clear(hits)
	table.clear(listeners)
end

return Curses
