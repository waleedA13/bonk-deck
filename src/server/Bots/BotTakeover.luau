--!strict
-- The order of a leaver takeover (#22, pure since #168). Cards and Curses move to the bot first, so its first life
-- has the build, then the round loop hands it the slot. If the loop refuses, it is undone: the bot leaves the bot
-- list, the cards go back to the leaver (so the leaver's own removal ends them) and combat forgets the build the
-- adopt gave the bot's id. Picks in an open draft don't come back (DraftService.adopt drops them). BotService
-- supplies the steps (DraftService.adopt, RoundService.handOver, CombatService.forget).
-- Spec: tests/unit/server/Bots/BotTakeover.spec.luau
export type Steps = {
	adopt: (from: number, to: number) -> (), -- move cards and Curses between combatant ids
	handOver: () -> boolean, -- give the bot the leaver's slot; false if the loop refused
	drop: () -> (), -- take the bot out of the bot list
	forget: () -> (), -- combat forgets the bot
}

local BotTakeover = {}

-- True if the bot now holds the leaver's slot; false after the undo.
function BotTakeover.run(leaverId: number, botId: number, steps: Steps): boolean
	steps.adopt(leaverId, botId)
	if steps.handOver() then
		return true
	end
	steps.drop()
	steps.adopt(botId, leaverId)
	steps.forget()
	return false
end

return table.freeze(BotTakeover)
