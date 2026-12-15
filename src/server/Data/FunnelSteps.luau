--!strict
-- The onboarding funnel (#21): the steps of a new player's first session, in order, and the rule for when each is
-- logged. Pure: Funnel.luau does the counting and the logging. Ported from ragdoll-meme-party's
-- src/shared/Onboarding/OnboardingSteps.luau (#86), with BONK DECK's steps:
--   1 Joined                profile loaded
--   2 First match started   the first match the player is in
--   3 First shot            the first shot the server accepted (#4): the first action
--   4 First round finished  the first round the player was in ended, won or knocked out
--   5 First match finished  the first match the player was in ended: the first reward screen
--   6 Second match started  they stayed for another match: the second loop
-- Each step is logged once per player, and only after every step before it. A step reached early (knocked out by
-- the storm before ever firing) is held and logged right after the steps before it: Roblox marks skipped steps done
-- when a later one is logged, so logging out of order would hide the drop at the skipped step.
-- Spec: tests/unit/server/Data/FunnelSteps.spec.luau

export type StepId =
	"Joined"
	| "FirstMatchStarted"
	| "FirstShot"
	| "FirstRoundFinished"
	| "FirstMatchFinished"
	| "SecondMatchStarted"

export type Step = { id: StepId, name: string }

-- What to log: the step number (1-based) and its name on the Creator Hub funnel dashboard.
export type Entry = { step: number, name: string }

export type Progress = {
	reached: { [number]: boolean },
	logged: number, -- every step up to this one is logged
}

local FunnelSteps = {}

local function makeStep(id: StepId, name: string): Step
	return table.freeze({ id = id, name = name })
end

-- The order is the step number. Renaming a step shows a warning on the dashboard, so keep the names stable and add
-- new steps at the end.
local steps: { Step } = table.freeze({
	makeStep("Joined", "Joined"),
	makeStep("FirstMatchStarted", "First match started"),
	makeStep("FirstShot", "First shot"),
	makeStep("FirstRoundFinished", "First round finished"),
	makeStep("FirstMatchFinished", "First match finished"),
	makeStep("SecondMatchStarted", "Second match started"),
})
FunnelSteps.Steps = steps

local stepNumbers: { [string]: number } = {}
for i, step in FunnelSteps.Steps do
	stepNumbers[step.id] = i
end

-- The step number of `id`, or nil for an unknown id.
function FunnelSteps.stepOf(id: StepId): number?
	return stepNumbers[id]
end

function FunnelSteps.new(): Progress
	return { reached = {}, logged = 0 }
end

-- Marks `id` as reached and returns the steps to log now, in order (often none). Never returns a step twice.
function FunnelSteps.reach(progress: Progress, id: StepId): { Entry }
	local due: { Entry } = {}
	local n = stepNumbers[id]
	if not n or progress.reached[n] then
		return due
	end
	progress.reached[n] = true
	while progress.reached[progress.logged + 1] do
		progress.logged += 1
		table.insert(due, { step = progress.logged, name = FunnelSteps.Steps[progress.logged].name })
	end
	return due
end

-- True once `id` was reached, whether or not it's logged yet.
function FunnelSteps.hasReached(progress: Progress, id: StepId): boolean
	local n = stepNumbers[id]
	return n ~= nil and progress.reached[n] == true
end

return FunnelSteps
