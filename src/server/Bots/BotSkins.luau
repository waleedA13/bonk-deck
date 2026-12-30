--!strict
-- Which of our skins each bot wears (#430). Not written yet: the spec comes first.
-- Spec: tests/unit/server/Bots/BotSkins.spec.luau
local BotSkins = {}

function BotSkins.body(_id: number, _skins: Instance?, _players: { string }, _rng: Random): Model?
	return nil
end

function BotSkins.of(_id: number): string?
	return nil
end

function BotSkins.give(_id: number, _skin: string) end

function BotSkins.forget(_id: number) end

return table.freeze(BotSkins)
