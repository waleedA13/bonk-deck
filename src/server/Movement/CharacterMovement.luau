--!strict
-- Movement cards on a character (#66): Zoomies (`MoveSpeed`), Moon Shoes (`JumpHeight`) and Underdog Arc's speed (#205)
-- through the card build, and the two allowances the client spends, published by CombatService as Player attributes:
-- Triple Jump's `AirJumps` (shared/Movement/AirJumpRules) and Gravity Is Optional's `FallSpeedCut` (#205, GlideRules).
-- CombatService calls `apply` on every new character and on every `setBuild`, so a pick lands at once, mid-life
-- included.
-- Jump height, not jump power: `UseJumpPower` is switched off on every character, so the Moon Shoes number is the
-- studs it adds, whatever the place's StarterPlayer says (a Rojo-built place starts on JumpPower 50, about 6.4 studs).
-- Server Authority is off (HANDOFF §7): the client owns its character, so a modified client can ignore these
-- numbers. The server only logs what it can see (MovementEvidence); never punish on it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AirJumpRules = require(ReplicatedStorage.Shared.Movement.AirJumpRules)
local GlideRules = require(ReplicatedStorage.Shared.Movement.GlideRules)
local CardBuild = require(script.Parent.Parent.Cards.CardBuild)

local CharacterMovement = {}

-- Before cards: Roblox's own defaults (StarterPlayer CharacterWalkSpeed and CharacterJumpHeight).
CharacterMovement.BaseWalkSpeed = 16
CharacterMovement.BaseJumpHeight = 7.2

-- `winsBehind`: round wins behind the Leader, for Underdog Arc (#205); nil is 0.
function CharacterMovement.walkSpeed(build: CardBuild.Build, winsBehind: number?): number
	local speed = CardBuild.stat(build, "MoveSpeed", CharacterMovement.BaseWalkSpeed)
	return math.max(speed * (1 + CardBuild.underdogBonus(build, winsBehind or 0)), 0)
end

-- Capped at MaxJumpRise like the rest of a flight: stacked Moon Shoes copies (4 or more) stop adding height there,
-- so a plain ground jump can't clear an outer wall from the tallest cover either (HANDOFF §7, jump cap).
function CharacterMovement.jumpHeight(build: CardBuild.Build): number
	local height = CardBuild.stat(build, "JumpHeight", CharacterMovement.BaseJumpHeight)
	return math.clamp(height, 0, AirJumpRules.Config.MaxJumpRise)
end

-- Whole air jumps, capped at AirJumpRules.Config.MaxAirJumps.
function CharacterMovement.airJumps(build: CardBuild.Build): number
	return AirJumpRules.allowance(CardBuild.airJumps(build))
end

-- How much slower a fall is while jump is held, capped at GlideRules.Config.MaxCut.
function CharacterMovement.fallSpeedCut(build: CardBuild.Build): number
	return GlideRules.cut(CardBuild.fallSpeedCut(build))
end

-- Sets the character's walk speed and jump height from the build, or 0 and 0 while it is `held`: spinning on
-- a banana peel, or its feet frozen (#244).
function CharacterMovement.apply(humanoid: Humanoid, build: CardBuild.Build, held: boolean?, winsBehind: number?)
	humanoid.UseJumpPower = false
	humanoid.WalkSpeed = if held then 0 else CharacterMovement.walkSpeed(build, winsBehind)
	humanoid.JumpHeight = if held then 0 else CharacterMovement.jumpHeight(build)
end

return table.freeze(CharacterMovement)
