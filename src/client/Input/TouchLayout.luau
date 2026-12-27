--!strict
-- Where the touch buttons go (#18, layout A "thumb arc", picked 2026-12-14): one big fire button under the right
-- thumb, jump and dodge on an arc around it, weapon swap straight above it (#178; a Gadget button gets its own spot
-- later), the sniper's aim button left of dodge (#313), the settings gear in the top right. Pure: give it the ScreenGui's size and safe insets in pixels, it returns centres and sizes in pixels.
-- Sizes follow the screen's short side so a small phone and a tablet both get thumb-sized buttons, never under
-- 44 px (vault Research/UI-UX/Roblox UI Conventions).
-- Spec: tests/unit/client/Input/TouchLayout.spec.luau

local TouchLayout = {}

export type Insets = { left: number, top: number, right: number, bottom: number }
export type Button = { center: Vector2, size: number }
export type Layout = { [string]: Button }

TouchLayout.BUTTONS = { "Fire", "Jump", "Dodge", "Swap", "Aim", "Settings" }

local GAP = 16 -- between fire and the arc
local SWAP_GAP = 24 -- between fire and swap: wider, so nobody swaps by accident while shooting (#178)
local AIM_GAP = 10 -- between dodge and aim
local GEAR = 44

function TouchLayout.compute(size: Vector2, insets: Insets): Layout
	local short = math.min(size.X, size.Y)
	local fire = math.clamp(math.round(short * 0.22), 72, 120)
	local small = math.max(48, math.round(fire * 0.66))
	local margin = math.max(12, math.round(short * 0.05))
	local right = size.X - insets.right
	local fireCenter = Vector2.new(right - margin - fire / 2, size.Y - insets.bottom - margin - fire / 2)
	local radius = fire / 2 + small / 2 + GAP
	local swapUp = fire / 2 + small / 2 + SWAP_GAP
	local function onArc(degrees: number): Button
		local a = math.rad(degrees)
		return { center = fireCenter + Vector2.new(math.cos(a), -math.sin(a)) * radius, size = small }
	end
	local dodge = onArc(135)
	return {
		Fire = { center = fireCenter, size = fire },
		Jump = onArc(180),
		Dodge = dodge,
		Swap = { center = fireCenter - Vector2.new(0, swapUp), size = small },
		Aim = { center = dodge.center - Vector2.new(small + AIM_GAP, 0), size = small },
		Settings = { center = Vector2.new(right - margin - GEAR / 2, insets.top + margin + GEAR / 2), size = GEAR },
	}
end

-- The thumb button nearest the top (never the gear): what sits above the thumb must end over it.
function TouchLayout.highest(layout: Layout): Button
	local highest = layout.Fire
	for name, button in layout do
		if name ~= "Settings" and button.center.Y - button.size / 2 < highest.center.Y - highest.size / 2 then
			highest = button
		end
	end
	return highest
end

return TouchLayout
