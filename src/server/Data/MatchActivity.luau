--!strict
-- What each player did in the current match (#21), so rewards only pay players who took part (RewardConfig's
-- MinActiveShots and MinActiveDamage). Counted only from server hooks: combat (#4) calls DataRuntime.shotAccepted for
-- each shot the server accepted and DataRuntime.damageDealt for damage it applied. Nothing here reads a client claim.
-- It also counts the knockouts the streak bonus pays for (#314, DataRuntime.streakKnockout).
-- DataRuntime resets every count when a match starts and clears the finishers once the match is paid.
-- Spec: tests/unit/server/Data/MatchActivity.spec.luau

-- `streakKnockouts`: knockouts from the 2nd in a row on.
export type Counts = { shots: number, damage: number, streakKnockouts: number }

local MatchActivity = {}
MatchActivity.__index = MatchActivity

export type MatchActivity = typeof(setmetatable({} :: { _counts: { [Player]: Counts } }, MatchActivity))

function MatchActivity.new(): MatchActivity
	return setmetatable({ _counts = {} }, MatchActivity)
end

local function countsFor(self: MatchActivity, player: Player): Counts
	local counts = self._counts[player]
	if not counts then
		counts = { shots = 0, damage = 0, streakKnockouts = 0 }
		self._counts[player] = counts
	end
	return counts
end

-- A new match started: every count starts again from zero, not only the players in it. One match runs per server,
-- so a player who dropped out of an earlier match and turns up in this one's finishers without being in its start
-- roster can't be paid on the earlier match's activity. `_players` is the start roster, kept for the hook's shape.
function MatchActivity.matchStarted(self: MatchActivity, _players: { Player })
	table.clear(self._counts)
end

function MatchActivity.shotAccepted(self: MatchActivity, player: Player)
	local counts = countsFor(self, player)
	counts.shots += 1
end

-- Damage the server applied from this player's attack. Anything but a positive finite number is ignored.
function MatchActivity.damageDealt(self: MatchActivity, player: Player, amount: number)
	if type(amount) ~= "number" or not (amount > 0 and amount < math.huge) then
		return
	end
	local counts = countsFor(self, player)
	counts.damage += amount
end

-- The player knocked someone out for the 2nd time or more in a row (#314).
function MatchActivity.streakKnockout(self: MatchActivity, player: Player)
	local counts = countsFor(self, player)
	counts.streakKnockouts += 1
end

-- A copy of the player's counts in the current match.
function MatchActivity.get(self: MatchActivity, player: Player): Counts
	local counts = self._counts[player]
	return if counts then table.clone(counts) else { shots = 0, damage = 0, streakKnockouts = 0 }
end

-- Forgets these players' counts (their match was paid).
function MatchActivity.clear(self: MatchActivity, players: { Player })
	for _, player in players do
		self._counts[player] = nil
	end
end

function MatchActivity.playerRemoving(self: MatchActivity, player: Player)
	self._counts[player] = nil
end

-- How many players it holds counts for, for specs to catch leaks.
function MatchActivity.trackedCount(self: MatchActivity): number
	local n = 0
	for _ in self._counts do
		n += 1
	end
	return n
end

return MatchActivity
