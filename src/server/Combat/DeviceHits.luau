--!strict
-- How many shots hit per input device (#309). Shots land at once now, so auto-fire on a phone hits with every shot its
-- crosshair is on; this shows whether touch pulls ahead of gamepad and mouse.
-- LOG ONLY. The device is what the client says it is (Remotes.InputDevice), so nothing may read it for damage, hit
-- checks, aim help or who plays whom.
-- Counts players' shots of a running round (combat checks that), at players and bots alike. A shot goes to the device
-- its player named last. Bots, and players who named none, aren't counted. A shot that a dodge or spawn protection takes
-- is a miss here.
-- RoundService prints `line` after every round, with totals since the server started (server console, F9).
-- Spec: tests/unit/server/Combat/DeviceHits.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)

local DeviceHits = {}

type Totals = { shots: number, hits: number, players: number, seen: { [number]: boolean } }

local ORDER = { "Touch", "Gamepad", "Mouse" } -- Types.InputDevice, in the line's order

local devices: { [number]: string } = {}
local totals: { [string]: Totals } = {}

-- Specs start each test with this.
function DeviceHits.reset()
	table.clear(devices)
	for _, device in ORDER do
		totals[device] = { shots = 0, hits = 0, players = 0, seen = {} }
	end
end
DeviceHits.reset()

-- `id` plays on `device` from now on. Kept when they go to the menu, because the client names it only when it changes.
function DeviceHits.set(id: number, device: Types.InputDevice)
	devices[id] = device
end

-- `id` left the server.
function DeviceHits.forget(id: number)
	devices[id] = nil
end

function DeviceHits.shot(id: number)
	local device = devices[id]
	if not device then
		return
	end
	local sums = totals[device]
	sums.shots += 1
	if not sums.seen[id] then
		sums.seen[id] = true
		sums.players += 1
	end
end

-- The shot just counted hit someone.
function DeviceHits.hit(id: number)
	local device = devices[id]
	if device then
		totals[device].hits += 1
	end
end

function DeviceHits.line(): string
	local parts = {}
	for _, device in ORDER do
		local sums = totals[device]
		table.insert(
			parts,
			string.format(
				"%s %d of %d (%d%%), %d players",
				string.lower(device),
				sums.hits,
				sums.shots,
				sums.hits * 100 // math.max(sums.shots, 1),
				sums.players
			)
		)
	end
	return `[Combat] hit share by device: {table.concat(parts, "; ")}`
end

return table.freeze(DeviceHits)
