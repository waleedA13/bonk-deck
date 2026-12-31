--!strict
-- The weapon strip's logic (#82), pure: which slots show and with which key, which is held, and the ammo text.
-- WeaponBar draws what these return. Spec: tests/unit/client/ui/WeaponBarModel.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local WeaponConfig = require(ReplicatedStorage.Shared.Weapons.WeaponConfig)
local WeaponSlots = require(ReplicatedStorage.Shared.Weapons.WeaponSlots)
local TouchLayout = require(script.Parent.Parent.Input.TouchLayout)
local HudModel = require(script.Parent.HudModel)

local WeaponBarModel = {}

-- Slot sizes (#178), design px: the agreed sizes are on a phone's screen, where the HUD draws at MIN_SCALE.
WeaponBarModel.HELD_SLOT = Vector2.new(76, 46) / HudModel.MIN_SCALE
WeaponBarModel.SLOT = Vector2.new(60, 36) / HudModel.MIN_SCALE
-- Three weapons on touch (#304, the Practice Range): narrow enough to end before the hand on the gun.
WeaponBarModel.HELD_SLOT_SMALL = Vector2.new(58, 40) / HudModel.MIN_SCALE
WeaponBarModel.SLOT_SMALL = Vector2.new(44, 32) / HudModel.MIN_SCALE
WeaponBarModel.SLOT_GAP = 8
WeaponBarModel.TOUCH_GAP = 11 -- 8 px or more on every phone: a UDim offset drops the part after the point
WeaponBarModel.BOTTOM = 2 -- design px under the slots
WeaponBarModel.TOUCH_LEFT = 0.4 -- share of the screen where the slots start on touch: Roblox's thumbstick ends there
WeaponBarModel.TOUCH_ROOM = 10 / HudModel.MIN_SCALE -- what a tap may miss a slot by on top: your raised card ends there
-- The reload box on touch (#347): 105 x 48 px on a phone, room for two two-digit numbers.
WeaponBarModel.RELOAD = Vector2.new(140, 64)
-- Design px from where the slots start to the box: it ends where two slots do. With three it stays there, or the
-- sniper's aim button would lie on it on the smallest phone.
WeaponBarModel.RELOAD_LEFT = WeaponBarModel.HELD_SLOT.X
	+ WeaponBarModel.TOUCH_GAP
	+ WeaponBarModel.SLOT.X
	- WeaponBarModel.RELOAD.X
-- Design px from the strip's bottom to the top of the slots' tap areas on touch.
WeaponBarModel.TOUCH_TAPS = WeaponBarModel.BOTTOM + WeaponBarModel.HELD_SLOT.Y + WeaponBarModel.TOUCH_ROOM
WeaponBarModel.RELOAD_UP = math.ceil(WeaponBarModel.TOUCH_TAPS + WeaponBarModel.TOUCH_GAP) -- design px under the box
WeaponBarModel.TOUCH_HEIGHT = WeaponBarModel.RELOAD_UP + WeaponBarModel.RELOAD.Y -- design px of the strip on touch
WeaponBarModel.CURSE_ICON = 34 -- design px, your own Butter Fingers icon's width (CurseFx)
WeaponBarModel.CURSE_WIDE = 78 -- design px, from the box's left to that icon's right on top of it: short of the gear
WeaponBarModel.CURSE_GAP = 6 -- design px between that icon and the box: both ink outlines fit in it
WeaponBarModel.PAIR_GAP = 4 -- design px between the shots left and the magazine size in the box
WeaponBarModel.KEY_TEXT = 19 -- design px, the number key under a slot
WeaponBarModel.KEY_GAP = 3
WeaponBarModel.CARD_SLOT = 2 -- the slot a weapon card fills
WeaponBarModel.FLY_SECONDS = 0.18 -- a new card weapon's card flies into its slot
WeaponBarModel.SETTLE_SECONDS = 0.08 -- then the slot settles

local MIN_TAP = math.ceil(UiStyle.MinTouch / HudModel.MIN_SCALE)

export type ReloadState = "Full" | "Missing" | "Reloading"
export type Slot = { id: string, key: string, held: boolean, shown: boolean }

-- One slot per weapon in WeaponConfig.Order (#177). A weapon in `heldList` (the held weapons in slot order, from
-- shared/Weapons/WeaponSlots) is shown with its number key; the rest are hidden: the starter alone before a weapon
-- card, the starter and the card weapon after one, all three in the Practice Range.
function WeaponBarModel.slots(heldId: string?, heldList: { string }): { Slot }
	local slots = {}
	for _, id in WeaponConfig.Order do
		local index = table.find(heldList, id)
		table.insert(slots, {
			id = id,
			key = if index then tostring(index) else "",
			held = id == heldId,
			shown = index ~= nil,
		})
	end
	return slots
end

-- Whether the slots draw small: more of them than a match has, on touch.
function WeaponBarModel.small(input: Enum.PreferredInput, heldList: { string }): boolean
	return input == Enum.PreferredInput.Touch and #heldList > WeaponBarModel.CARD_SLOT
end

function WeaponBarModel.slotSize(held: boolean, small: boolean): Vector2
	if small then
		return if held then WeaponBarModel.HELD_SLOT_SMALL else WeaponBarModel.SLOT_SMALL
	end
	return if held then WeaponBarModel.HELD_SLOT else WeaponBarModel.SLOT
end

-- The picture's share of its room's height: a slot narrower than `aspect` (width over height, WeaponPicture) gets a
-- lower one, so the whole weapon still shows.
function WeaponBarModel.pictureHeight(slot: Vector2, aspect: number): number
	return math.min(1, slot.X / slot.Y / aspect)
end

-- Design px between two slots.
function WeaponBarModel.gap(input: Enum.PreferredInput): number
	return if input == Enum.PreferredInput.Touch then WeaponBarModel.TOUCH_GAP else WeaponBarModel.SLOT_GAP
end

-- What a tap picks the slot on: the slot and the key under it, or on touch the room above it (see drop).
function WeaponBarModel.tapSize(held: boolean, small: boolean, input: Enum.PreferredInput): Vector2
	local slot = WeaponBarModel.slotSize(held, small)
	if input == Enum.PreferredInput.Touch then
		return (slot + Vector2.new(0, WeaponBarModel.TOUCH_ROOM)):Max(Vector2.one * MIN_TAP)
	end
	return slot + Vector2.new(0, WeaponBarModel.KEY_GAP + WeaponBarModel.KEY_TEXT)
end

-- Px across where the reload box starts, `scale` being the HUD's.
function WeaponBarModel.reloadLeft(safeWidth: number, scale: number): number
	return WeaponBarModel.TOUCH_LEFT * safeWidth + WeaponBarModel.RELOAD_LEFT * scale
end

-- The reload box's bottom left corner while you look through a scope on touch, in px from the safe area's top left.
-- 8 px under the settings gear's place and in line with it, or higher where SWAP would come nearer than 8 px: on the
-- smallest phones, where it lies under the gear in the Practice Range (a match doesn't show the gear).
function WeaponBarModel.scopedReload(safeArea: Vector2): Vector2
	local buttons = TouchLayout.compute(safeArea, { left = 0, top = 0, right = 0, bottom = 0 })
	local gear, swap = buttons.Settings, buttons.Swap
	local size = WeaponBarModel.RELOAD * HudModel.scale(safeArea)
	local under = gear.center.Y + gear.size / 2
	local over = swap.center.Y - swap.size / 2
	return Vector2.new(gear.center.X + gear.size / 2 - size.X, math.min(under + 8 + size.Y, over - 8))
end

-- The bottom right corner of your Butter Fingers icon: in the reload box on touch, left of it, else in the ammo count,
-- left of its two digits. In the box beside a scope (`scoped`): on top of it, left of the settings gear.
function WeaponBarModel.curseSpot(touch: boolean, scoped: boolean?): UDim2
	if scoped then
		return UDim2.fromOffset(WeaponBarModel.CURSE_WIDE, -WeaponBarModel.CURSE_GAP)
	end
	return if touch then UDim2.new(0, -WeaponBarModel.CURSE_GAP, 1, 0) else UDim2.new(1, -60, 1, 0)
end

-- Whether slot 2 is drawn as an empty outline: nothing but the starter is held.
function WeaponBarModel.emptySlot(heldList: { string }): boolean
	return #heldList < WeaponBarModel.CARD_SLOT
end

-- The weapon whose card flies into slot 2 now, and what to pass as `seen` next time. Ask only while the bar shows:
-- a weapon card is picked in the draft, with the bar hidden, so it flies in when the round starts.
function WeaponBarModel.arrival(seen: string, cardWeapon: unknown, allHeld: boolean): (string?, string)
	local weapon = WeaponSlots.cardWeapon(cardWeapon)
	local fly = if weapon and weapon ~= seen and not allHeld then weapon else nil
	return fly, weapon or ""
end

-- The weapon the swap button (and gamepad Y) picks, or nil when there is no other one.
function WeaponBarModel.swapTo(heldId: string, heldList: { string }): string?
	local id = WeaponSlots.nextOf(heldList, heldId)
	return if id ~= heldId then id else nil
end

local function rounds(n: unknown): string
	return if typeof(n) == "number" and n == n then tostring(math.max(math.floor(n), 0)) else "-"
end

-- The big count and the small magazine size, as text.
function WeaponBarModel.ammo(ammo: unknown, magSize: unknown): (string, string)
	return rounds(ammo), rounds(magSize)
end

-- What the reload box shows, from the server's `Ammo`, `MagSize` and `ReloadEndsAt` (0 while no reload runs). Only
-- "Missing" takes a tap.
function WeaponBarModel.reloadState(ammo: unknown, magSize: unknown, reloadEndsAt: unknown): ReloadState
	if typeof(reloadEndsAt) == "number" and reloadEndsAt > 0 then
		return "Reloading"
	elseif typeof(ammo) == "number" and typeof(magSize) == "number" and ammo < magSize then
		return "Missing"
	end
	return "Full"
end

-- Design px between the box's two numbers: none for two wide ones, which would reach its icon and its edge.
function WeaponBarModel.pairGap(count: string, mag: string): number
	return if #count + #mag > 3 then 0 else WeaponBarModel.PAIR_GAP
end

function WeaponBarModel.name(id: string?): string
	local config = id and WeaponConfig.Weapons[id]
	return if config then config.displayName else ""
end

-- The last quarter of the magazine (and empty) tints the count, so a reload never surprises you.
function WeaponBarModel.lowAmmo(ammo: unknown, magSize: unknown): boolean
	if typeof(ammo) ~= "number" or typeof(magSize) ~= "number" or magSize <= 0 then
		return false
	end
	return ammo <= magSize / 4
end

-- The number keys under the weapons: not on touch, where you tap the weapon.
function WeaponBarModel.showsKeys(input: Enum.PreferredInput): boolean
	return input ~= Enum.PreferredInput.Touch
end

-- Design px a slot sits under the top of its tap area: at the bottom of it without number keys (touch).
function WeaponBarModel.drop(held: boolean, small: boolean, input: Enum.PreferredInput): number
	if WeaponBarModel.showsKeys(input) then
		return 0
	end
	return WeaponBarModel.tapSize(held, small, input).Y - WeaponBarModel.slotSize(held, small).Y
end

return WeaponBarModel
