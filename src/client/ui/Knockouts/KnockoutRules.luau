--!strict
-- Knockout rules, pure: which pop-up your own knockout makes, and who is on the "bonked by" card when you are the one
-- knocked out. HitLanded reaches a client before the Knockout it caused, so the last hit tells a headshot.
-- Spec: tests/unit/client/ui/Knockouts/KnockoutRules.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local WeaponConfig = require(ReplicatedStorage.Shared.Weapons.WeaponConfig)

local KnockoutRules = {}

KnockoutRules.DOUBLE_WINDOW = 3 -- s between your two knockouts for a double
KnockoutRules.CARD_SECONDS = 2.5 -- how long the card stays up
KnockoutRules.POP_UP_SECONDS = 0.97 -- a pop-up's slam and hold, before it leaves
KnockoutRules.BELL_VOLUME = 0.7 -- x its level in SoundManifest: under every sting, so a streak is the bigger sound
KnockoutRules.BELL_GAP = 0.3 -- s without a second bell: one launcher shot can bonk two, that would only be louder
KnockoutRules.STING_DELAY = 0.4 -- s from the bell to a streak's sting: its second, louder ring (0.2 to 0.3 s) is over
-- s until your last knockout's own sounds are over (#28): the round nearly always ends on one, and its end waits.
KnockoutRules.BELL_SOUND_SECONDS = 1.35 -- the bell (1.2) and the longest sting (0.95, after its delay)
KnockoutRules.CARD_SOUND_SECONDS = 0.85 -- when you are the one who is out: the tray's last bounce (0.65 s), and a breath
KnockoutRules.TOAST_SOUND_SECONDS = 1.15 -- the card's with Toasted (#451): the toaster's ding ends last

local WORDS = table.freeze({
	Bonk = "BONKED!",
	Head = "HEAD BONK!",
	Double = "DOUBLE BONK!",
	Streak = "IN A ROW!",
	Heads = "HEAD BONKS",
})

export type Show = {
	kind: "Bonk" | "Head" | "Double" | "Streak" | "Heads" | "Card", -- Heads: headshots in a row (#315)
	who: { number }, -- pop-up: who you knocked out, newest first; card: who did it, empty when nobody did
	weaponId: string?,
	streak: number?, -- how many in a row, from 2; a double can have it too
	toast: number?, -- card: who looks out of the toast, when the one who did it wears Toasted (#451)
}
export type State = {
	heads: { [number]: boolean }, -- victim -> whether your last hit on them was a headshot
	last: { victim: number, at: number }?, -- your last knockout
	outAt: number?, -- when you were last knocked out
	rangAt: number?, -- when the bell last rang
}

-- A count worth showing: the server leaves it out below 2.
local function inARow(count: any): number?
	return if type(count) == "number" and count >= 2 then count else nil
end

function KnockoutRules.new(): State
	return { heads = {} }
end

-- Remember a HitLanded payload. Returns what it shows: your headshots in a row, unless a knockout's pop-up or the card
-- has the screen.
function KnockoutRules.hit(state: State, payload: any, me: number, now: number): Show?
	if type(payload) ~= "table" or payload.attacker ~= me or type(payload.victim) ~= "number" then
		return nil
	end
	state.heads[payload.victim] = payload.headshot == true
	local streak, last, outAt = inARow(payload.headshotStreak), state.last, state.outAt
	if
		streak == nil
		or (last and now - last.at < KnockoutRules.POP_UP_SECONDS)
		or (outAt and now - outAt < KnockoutRules.CARD_SECONDS)
	then
		return nil
	end
	return { kind = "Heads", who = { payload.victim }, weaponId = payload.weaponId, streak = streak }
end

-- What a Knockout payload shows on your screen; nil when it isn't about you (the feed has those) or isn't one.
function KnockoutRules.knockout(state: State, payload: any, me: number, now: number): Show?
	if type(payload) ~= "table" or type(payload.victim) ~= "number" then
		return nil
	end
	local victim, attacker = payload.victim, payload.attacker
	if victim == me then
		state.outAt = now
		local who = if type(attacker) == "number" and attacker ~= me then { attacker } else {}
		return { kind = "Card", who = who, weaponId = payload.weaponId }
	elseif attacker ~= me then
		return nil
	end
	local head, last, outAt = state.heads[victim], state.last, state.outAt
	local streak = inARow(payload.streak)
	state.heads[victim] = nil
	state.last = { victim = victim, at = now }
	if outAt and now - outAt < KnockoutRules.CARD_SECONDS then
		return nil -- your last shot landed after you were out: the card has the screen
	elseif last and now - last.at <= KnockoutRules.DOUBLE_WINDOW then
		return { kind = "Double", who = { victim, last.victim }, weaponId = payload.weaponId, streak = streak }
	end
	return {
		kind = if streak then "Streak" elseif head then "Head" else "Bonk",
		who = { victim },
		weaponId = payload.weaponId,
		streak = streak,
	}
end

-- Whether your knockout rings the bell.
function KnockoutRules.bell(state: State, now: number): boolean
	local rang = state.rangAt
	if rang and now - rang < KnockoutRules.BELL_GAP then
		return false
	end
	state.rangAt = now
	return true
end

-- The sound after the bell when your knockouts come in a row (#315): bigger at 3 and at 5.
function KnockoutRules.sting(streak: number?): string?
	if streak == nil then
		return nil
	end
	return if streak >= 5 then "StreakSting5" elseif streak >= 3 then "StreakSting3" else "StreakSting"
end

-- The words on it, and the small line under them (a streak's; the number itself is on the burst, except a double's).
-- The storm and a fall off the map send the same payload, so the card names neither.
function KnockoutRules.words(show: Show): (string, string?)
	if show.kind == "Card" then
		return if #show.who > 0 or show.weaponId then "BONKED BY" else "KNOCKED OUT!"
	end
	if show.kind == "Heads" then
		return WORDS.Heads, WORDS.Streak
	elseif show.kind == "Double" and show.streak then
		return WORDS.Double, `{show.streak} {WORDS.Streak}`
	end
	return WORDS[show.kind]
end

-- A gun's name on the card. Map guns have no config with a name: their id is it, in words.
function KnockoutRules.gun(weaponId: string): string
	local stats = WeaponConfig.Weapons[weaponId]
	return if stats then stats.displayName else (string.gsub(weaponId, "(%l)(%u)", "%1 %2"))
end

return table.freeze(KnockoutRules)
