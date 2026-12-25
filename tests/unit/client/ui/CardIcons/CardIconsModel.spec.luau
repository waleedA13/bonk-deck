--!strict
-- The card icons over each player and the Leader marker (#17): which icons show, in what order, and when.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local CardIconsModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.CardIcons.CardIconsModel)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("CardIconsModel.add", function()
	it("keeps cards in the order they were picked, one icon per card with a copy count", function()
		local build = CardIconsModel.newBuild()
		CardIconsModel.add(build, "Zoomies")
		CardIconsModel.add(build, "ExtraCrispy")
		CardIconsModel.add(build, "Zoomies")
		local icons, overflow = CardIconsModel.icons(build)
		expect(#icons).toBe(2)
		expect(icons[1].cardId).toBe("Zoomies")
		expect(icons[1].count).toBe(2)
		expect(icons[2].cardId).toBe("ExtraCrispy")
		expect(icons[2].count).toBe(1)
		expect(overflow).toBe(0)
	end)

	it("never adds a Curse to the picker's build (it lands on the Leader)", function()
		local build = CardIconsModel.newBuild()
		expect(CardIconsModel.add(build, "SauceTrail", "Curse")).toBe(false)
		expect(#(CardIconsModel.icons(build))).toBe(0)
	end)
end)

describe("CardIconsModel.icons", function()
	it("shows at most MAX_ICONS and counts the rest as overflow", function()
		local build = CardIconsModel.newBuild()
		for i = 1, CardIconsModel.MAX_ICONS + 2 do
			CardIconsModel.add(build, `Card{i}`)
		end
		local icons, overflow = CardIconsModel.icons(build)
		expect(#icons).toBe(CardIconsModel.MAX_ICONS - 1)
		expect(overflow).toBe(3)
	end)

	it("shows exactly MAX_ICONS without an overflow chip when they all fit", function()
		local build = CardIconsModel.newBuild()
		for i = 1, CardIconsModel.MAX_ICONS do
			CardIconsModel.add(build, `Card{i}`)
		end
		local icons, overflow = CardIconsModel.icons(build)
		expect(#icons).toBe(CardIconsModel.MAX_ICONS)
		expect(overflow).toBe(0)
	end)
end)

describe("CardIconsModel.countText", function()
	it("labels repeats and hides the count for a single copy", function()
		expect(CardIconsModel.countText(1)).toBeNil()
		expect(CardIconsModel.countText(2)).toBe("x2")
		expect(CardIconsModel.countText(12)).toBe("x12")
	end)
end)

describe("CardIconsModel.width", function()
	it("is the icons' width plus the gaps, so the billboard hugs its icons", function()
		local w = CardIconsModel.width(3, 0)
		expect(w).toBe(3 * CardIconsModel.ICON.X + 2 * CardIconsModel.GAP)
		expect(CardIconsModel.width(4, 2)).toBe(5 * CardIconsModel.ICON.X + 4 * CardIconsModel.GAP)
		expect(CardIconsModel.width(0, 0)).toBe(0)
	end)
end)

describe("CardIconsModel.leader", function()
	it("reads a LeaderChanged payload, nil for nobody or a bad payload", function()
		expect(CardIconsModel.leader({ leader = 42 })).toBe(42)
		expect(CardIconsModel.leader({ leader = nil })).toBeNil()
		expect(CardIconsModel.leader({ leader = "42" })).toBeNil()
		expect(CardIconsModel.leader(nil)).toBeNil()
	end)

	it("lights one win pip per round win, never more than the match needs", function()
		expect(CardIconsModel.winPips(2, 3)).toBe(2)
		expect(CardIconsModel.winPips(9, 3)).toBe(3)
		expect(CardIconsModel.winPips(-1, 3)).toBe(0)
	end)
end)

-- Enemy icons straight ahead sit right under the HUD's round timer, which always draws on top of them: the timer
-- fades while any player's icons overlap it (shakoifish-dotcom, 2026-12-13).
describe("CardIconsModel.overlaps", function()
	local pill = { position = Vector2.new(300, 10), size = Vector2.new(200, 80) }

	it("is true when an icon row touches the timer", function()
		expect(CardIconsModel.overlaps(pill, Vector2.new(450, 60), Vector2.new(100, 50))).toBe(true)
		expect(CardIconsModel.overlaps(pill, Vector2.new(250, 0), Vector2.new(400, 200))).toBe(true)
	end)

	it("is false when the row is clear of it, edges only touching included", function()
		expect(CardIconsModel.overlaps(pill, Vector2.new(500, 10), Vector2.new(50, 50))).toBe(false)
		expect(CardIconsModel.overlaps(pill, Vector2.new(300, 90), Vector2.new(50, 50))).toBe(false)
		expect(CardIconsModel.overlaps(pill, Vector2.new(0, 0), Vector2.new(100, 100))).toBe(false)
	end)

	it("ignores an empty row", function()
		expect(CardIconsModel.overlaps(pill, Vector2.new(350, 30), Vector2.zero)).toBe(false)
	end)
end)

describe("CardIconsModel.arrowTo", function()
	it("points at the Leader, also while you watch someone else", function()
		expect(CardIconsModel.arrowTo(5, 7, nil)).toBe(5)
		expect(CardIconsModel.arrowTo(5, 7, 6)).toBe(5)
		expect(CardIconsModel.arrowTo(-2, 7, nil)).toBe(-2) -- a bot leads
	end)

	it("points at nobody when nobody leads or you lead", function()
		expect(CardIconsModel.arrowTo(nil, 7, nil)).toBeNil()
		expect(CardIconsModel.arrowTo(7, 7, nil)).toBeNil()
	end)

	it("points at nobody while you watch the Leader", function()
		expect(CardIconsModel.arrowTo(5, 7, 5)).toBeNil()
	end)
end)

describe("CardIconsModel.faded", function()
	it("fades toward invisible by FADE, keeping what was already see-through", function()
		expect(CardIconsModel.faded(0, 0)).toBe(0)
		expect(CardIconsModel.faded(0, 1)).toBe(CardIconsModel.FADE)
		expect(CardIconsModel.faded(1, 1)).toBe(1)
		expect(CardIconsModel.faded(0.5, 1)).toBeCloseTo(0.5 + 0.5 * CardIconsModel.FADE)
	end)
end)

-- A camera on a whole `screen`, 4.5 studs up. Like the engine, it looks at the middle of the whole screen, while
-- WorldToScreenPoint counts from the corner of the area under the top bar (`corner`), where the arrow's layer starts.
local function focalOn(screen: Vector2): number
	return screen.Y / 2 / math.tan(math.rad(70 / 2))
end

local function cameraOn(screen: Vector2, corner: Vector2, yaw: number, pitch: number?): any
	local cframe = CFrame.new(0, 4.5, 0)
		* CFrame.Angles(0, math.rad(yaw), 0)
		* CFrame.Angles(math.rad(pitch or 0), 0, 0)
	local focal = focalOn(screen)
	return {
		CFrame = cframe,
		WorldToScreenPoint = function(_self, world: Vector3): (Vector3, boolean)
			local p = cframe:PointToObjectSpace(world)
			local at = screen / 2 + Vector2.new(p.X, -p.Y) * (focal / -p.Z)
			local onScreen = p.Z < 0 and at.X >= 0 and at.X <= screen.X and at.Y >= 0 and at.Y <= screen.Y
			return Vector3.new(at.X - corner.X, at.Y - corner.Y, -p.Z), onScreen
		end,
	}
end

describe("CardIconsModel.leaderArrow", function()
	-- The Leader's crown is 60 studs ahead of yaw 0 and 2.6 studs above the camera. `screen`, `corner` and `size` (the
	-- arrow's layer) were read in Studio's device emulator. The places are worked out by hand, in the layer's pixels:
	-- from the middle of the whole screen (where the camera looks) toward the Leader, until 40 px inside the layer.
	local CROWN = Vector3.new(0, 7.1, -60)
	local SCREENS = {
		{
			name = "a PC window",
			screen = Vector2.new(1041, 679),
			corner = Vector2.new(0, 58),
			size = Vector2.new(1041, 621),
			left = Vector2.new(40, 239.9),
			right = Vector2.new(1001, 239.9),
			behind = Vector2.new(617.8, 40),
		},
		{
			name = "a Galaxy A06",
			screen = Vector2.new(799, 359),
			corner = Vector2.new(47, 58),
			size = Vector2.new(705, 280),
			left = Vector2.new(40, 94.4),
			right = Vector2.new(665, 94.4),
			behind = Vector2.new(385.3, 40),
		},
		{
			name = "an iPhone 17 Pro",
			screen = Vector2.new(874, 401),
			corner = Vector2.new(62, 78),
			size = Vector2.new(750, 323),
			left = Vector2.new(40, 93.5),
			right = Vector2.new(710, 93.5),
			behind = Vector2.new(408.2, 40),
		},
	}

	for _, s in SCREENS do
		local function arrow(yaw: number, pitch: number?): (Vector2, number, boolean)
			return CardIconsModel.leaderArrow(cameraOn(s.screen, s.corner, yaw, pitch), CROWN, Vector2.zero, s.size)
		end

		for _, case in
			{
				-- Behind and 30 degrees to a side: 2.6 up for every 30 across, so 5 degrees above level.
				{ side = "left", yaw = -150, at = s.left, angle = -175.0 },
				{ side = "right", yaw = 150, at = s.right, angle = -5.0 },
				-- 1 degree off straight behind: 2.6 up for every 1.05 across, so at the top edge.
				{ side = "top", yaw = 179, at = s.behind, angle = -68.1 },
			}
		do
			it(`points from the {case.side} edge at a Leader behind you on {s.name}`, function()
				local at, angle, onScreen = arrow(case.yaw)
				expect(onScreen).toBe(false)
				expect((at - case.at).Magnitude).toBeLessThan(0.2)
				expect(math.abs(angle - case.angle)).toBeLessThan(0.1)
			end)
		end

		it(`points up at a Leader straight behind you, and down once you look down, on {s.name}`, function()
			local middle = s.screen.X / 2 - s.corner.X
			local level, up = arrow(180)
			expect((level - Vector2.new(middle, 40)).Magnitude).toBeLessThan(0.2)
			expect(math.abs(up - -90)).toBeLessThan(0.1)
			local lowered, down = arrow(180, -5)
			expect((lowered - Vector2.new(middle, s.size.Y - 40)).Magnitude).toBeLessThan(0.2)
			expect(math.abs(down - 90)).toBeLessThan(0.1)
		end)

		it(`counts from the layer's own corner on {s.name}`, function()
			local moved = Vector2.new(30, 10)
			for _, yaw in { 10, 150, 179 } do
				local at, angle = CardIconsModel.leaderArrow(cameraOn(s.screen, s.corner, yaw), CROWN, moved, s.size)
				-- the same as a layer at 0, 0 on a screen whose corner is that much further in
				local same = cameraOn(s.screen, s.corner + moved, yaw)
				local expected, expectedAngle = CardIconsModel.leaderArrow(same, CROWN, Vector2.zero, s.size)
				expect((at - expected).Magnitude).toBeLessThan(0.01)
				expect(math.abs(angle - expectedAngle)).toBeLessThan(0.01)
			end
		end)

		it(`says the Leader is on screen, near an edge too, on {s.name}`, function()
			local _, _, ahead = arrow(10)
			expect(ahead).toBe(true)
			local inside = s.corner.X + s.size.X - 20 - s.screen.X / 2 -- 20 px inside the layer, clear of any notch
			local at, _, nearEdge = arrow(math.deg(math.atan(inside / focalOn(s.screen))))
			expect(at.X).toBeCloseTo(s.size.X - 40, 3) -- inside the margin, so edgeArrow alone would show it
			expect(nearEdge).toBe(true)
		end)
	end
end)
