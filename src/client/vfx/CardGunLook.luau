--!strict
-- What the gun looks like while a card lands on it (#138), pure: seconds since the wind-up began in, which copy of the
-- gun to show and how fat its outline is out. The slap and the gun's kick are the Viewmodel's; it shares this clock.
-- Times are Astra's approved pose sheets at 60 frames a second (vault: Design/Bonk Deck Card Effects.md).
-- shortcut: nothing draws it yet, wire it into CardFx once the fried gun and magazine meshes are uploaded.
-- Spec: tests/unit/client/vfx/CardGunLook.spec.luau
local CardGunLook = {}

local FRAME = 1 / 60
CardGunLook.CONTACT = 11 * FRAME -- the card touches the gun: flat in the card's colour for one frame
CardGunLook.WHITE = 12 * FRAME -- gun and hands solid white, 3 frames
CardGunLook.REVEAL = 15 * FRAME -- the changed gun, which then stays

-- skin "tint" is the flat copy in the card's colour, "changed" the fried gun or the gun with its big magazine
export type Look = { skin: "normal" | "tint" | "white" | "changed", outline: number }

-- The outline after the white frames, { time, share of its fattest }, straight lines between.
local OUTLINE: { [string]: { { number } } } = {
	ExtraCrispy = { { 15 * FRAME, 23 / 28 }, { 21 * FRAME, 14 / 28 }, { 24 * FRAME, 9 / 28 }, { 30 * FRAME, 0 } },
	BiggerMag = { { 15 * FRAME, 23 / 28 }, { 21 * FRAME, 14 / 28 }, { 26 * FRAME, 6 / 28 }, { 30 * FRAME, 0 } },
}

function CardGunLook.at(cardId: string, elapsed: number, reduceMotion: boolean): Look
	local keys = OUTLINE[cardId]
	if keys == nil or elapsed < CardGunLook.CONTACT then
		return { skin = "normal", outline = 0 }
	elseif reduceMotion then
		return { skin = "changed", outline = 0 }
	elseif elapsed < CardGunLook.WHITE then
		return { skin = "tint", outline = 0 }
	elseif elapsed < CardGunLook.REVEAL then
		return { skin = "white", outline = 1 }
	end
	for i = 2, #keys do
		local from, to = keys[i - 1], keys[i]
		if elapsed < to[1] then
			return { skin = "changed", outline = math.map(elapsed, from[1], to[1], from[2], to[2]) }
		end
	end
	return { skin = "changed", outline = 0 }
end

return CardGunLook
