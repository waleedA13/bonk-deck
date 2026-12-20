--!strict
-- Player animation ids (#158), one entry per slot, each with a `source` line (HANDOFF rule 8). Every id is owned by
-- the Risotto Games group (237084865), uploaded with the Open Cloud Assets API on 2026-12-19; never use a personal
-- upload. Idle, Walk, Run and Jump are LihFolk Asset Pack clips (licence: private group upload allowed; the pack files
-- never go in this repo). Every other clip is hand-keyed by us (tools/anim/). A slot set to Placeholder is skipped.
-- How each slot plays (priority, loop, fades, body layer) is in AnimationRules.
-- Spec: tests/unit/shared/Animation/AnimationRules.spec.luau

local AnimationIds = {}

export type Slot =
	"Idle"
	| "Walk"
	| "Run"
	| "Jump"
	| "Fall"
	| "Land"
	| "FireBlaster"
	| "FireSniper"
	| "ReloadBlaster"
	| "ReloadSniper"
	| "FlinchFront"
	| "FlinchBack"
	| "FlinchLeft"
	| "FlinchRight"
	| "CardPlay"

export type Entry = {
	id: string,
	source: string,
}

local PLACEHOLDER = "rbxassetid://0"
AnimationIds.Placeholder = PLACEHOLDER

local function pack(slot: string, assetId: number): Entry
	return table.freeze({
		id = `rbxassetid://{assetId}`,
		source = `LihFolk Asset Pack, Animations/Locomotion/{slot}.rbxmx, private group upload`,
	})
end

local function ours(slot: string, assetId: number): Entry
	return table.freeze({
		id = `rbxassetid://{assetId}`,
		source = `Original, hand-keyed for BONK DECK (tools/anim/clips/{slot}.json)`,
	})
end

-- Every slot in the slot table's order, for loading all tracks once per Animator.
AnimationIds.Order = table.freeze({
	"Idle",
	"Walk",
	"Run",
	"Jump",
	"Fall",
	"Land",
	"FireBlaster",
	"FireSniper",
	"ReloadBlaster",
	"ReloadSniper",
	"FlinchFront",
	"FlinchBack",
	"FlinchLeft",
	"FlinchRight",
	"CardPlay",
} :: { Slot })

AnimationIds.Slots = table.freeze({
	Idle = pack("Idle", 98428352828907),
	Walk = pack("Walk", 138345324354581),
	Run = pack("Run", 86324735892478),
	Jump = pack("Jump", 107272502616285),
	Fall = ours("Fall", 138722092843945),
	Land = ours("Land", 105118107266571),
	FireBlaster = ours("FireBlaster", 139766627546291),
	FireSniper = ours("FireSniper", 133828841465215),
	ReloadBlaster = ours("ReloadBlaster", 92697903532225),
	ReloadSniper = ours("ReloadSniper", 97927739572577),
	FlinchFront = ours("FlinchFront", 77014691229301),
	FlinchBack = ours("FlinchBack", 116454240502715),
	FlinchLeft = ours("FlinchLeft", 79085095960865),
	FlinchRight = ours("FlinchRight", 88189556351595),
	CardPlay = ours("CardPlay", 81263688380070),
} :: { [Slot]: Entry })

return AnimationIds
