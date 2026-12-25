--!strict
-- Sends players between the main place and the Practice Range (#24), the one way the range code teleports.
--   send             TeleportAsync with bounded retries: it can throw (network, a reserved server not starting),
--                    so it is tried `Tries` times with `Backoff` waits in between, then given up. A `wanted` check
--                    before each try drops a trip the player no longer wants (they pressed PLAY meanwhile).
--   lateRetryDelay   a teleport can still fail after TeleportAsync returned (TeleportService.TeleportInitFailed). A
--                    flooded or failed one is sent again with the options Roblox hands back (the same reserved
--                    server), at most `LateRetries` times; any other result (bad place, not allowed, full) never.
-- TeleportService and the wait are passed in (`Deps`), so the spec runs no teleport.
-- Spec: tests/unit/server/Range/RangeTeleport.spec.luau

local RangeTeleport = {}

export type Deps = {
	teleport: (placeId: number, players: { Player }, options: TeleportOptions?) -> (),
	wait: (seconds: number) -> (),
}
export type Result = "Sent" | "Failed" | "Cancelled"

RangeTeleport.Tries = 3
RangeTeleport.Backoff = table.freeze({ 1, 2 }) -- seconds before the 2nd and 3rd try
RangeTeleport.LateRetries = 2
local FAILURE_DELAY = 2
local FLOODED_DELAY = 10

-- Teleports `players` to `placeId`. "Sent" once a call went through (the teleport can still fail late), "Failed"
-- after every try threw, "Cancelled" when `wanted` (checked before each try) says the trip is no longer wanted.
function RangeTeleport.send(
	deps: Deps,
	placeId: number,
	players: { Player },
	options: TeleportOptions?,
	wanted: (() -> boolean)?
): Result
	for try = 1, RangeTeleport.Tries do
		if wanted and not wanted() then
			return "Cancelled"
		end
		local ok, err = pcall(function(): any
			deps.teleport(placeId, players, options)
			return nil
		end)
		if ok then
			return "Sent"
		end
		warn(`[Range] teleport to {placeId} try {try} failed: {err}`)
		if try < RangeTeleport.Tries then
			deps.wait(RangeTeleport.Backoff[try] or RangeTeleport.Backoff[#RangeTeleport.Backoff])
		end
	end
	return "Failed"
end

-- Seconds to wait before sending a late-failed teleport again, or nil to give up. `used`: late retries so far.
function RangeTeleport.lateRetryDelay(result: Enum.TeleportResult, used: number): number?
	if used >= RangeTeleport.LateRetries then
		return nil
	elseif result == Enum.TeleportResult.Flooded then
		return FLOODED_DELAY
	elseif result == Enum.TeleportResult.Failure then
		return FAILURE_DELAY
	end
	return nil
end

return table.freeze(RangeTeleport)
