--!strict
-- What the knockout pop-up and card draw. How they look is checked by eye in Studio on PC and in the phone emulator.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local Workspace = game:GetService("Workspace")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local Client = StarterPlayer.StarterPlayerScripts.Client
local Sfx = require(Client.sfx.Sfx) :: any
local SoundManifest = require(Client.sfx.SoundManifest)
local KnockoutLayout = require(Client.ui.Knockouts.KnockoutLayout)
local KnockoutRules = require(Client.ui.Knockouts.KnockoutRules)
local KnockoutToast = require(Client.ui.Knockouts.KnockoutToast)
local Knockouts = require(Client.ui.Knockouts.Knockouts)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local beforeEach = JestGlobals.beforeEach
local afterEach = JestGlobals.afterEach

local PC = Vector2.new(640, 220)
local PHONE = Vector2.new(381, 37)
local PLACE = Vector2.new(174, 59) -- a pop-up's, on the smallest phone

local holder: Folder
local bots: Folder

beforeEach(function()
	holder = Instance.new("Folder")
	bots = Instance.new("Folder")
	bots.Name = "Bots"
	local bot = Instance.new("Model")
	bot:SetAttribute("BotId", -3)
	bot:SetAttribute("DisplayName", "GravyGoblin")
	local head = Instance.new("Part")
	head.Name = "Head"
	head.Parent = bot
	local hand = Instance.new("Part")
	hand.Name = "LeftHand"
	hand.Parent = bot
	local script = Instance.new("LocalScript")
	script.Parent = bot
	bot.Parent = bots
	bots.Parent = Workspace
end)

afterEach(function()
	holder:Destroy()
	bots:Destroy()
end)

local function text(frame: Instance, name: string): string?
	local label = frame:FindFirstChild(name, true)
	return if label and label:IsA("TextLabel") then label.Text else nil
end

describe("Knockouts.draw", function()
	it("puts the face, the words and the name on your pop-up", function()
		local frame = Knockouts.draw(holder, { kind = "Bonk", who = { -3 }, weaponId = "StarterPistol" }, PC)
		expect(text(frame, "Words")).toBe("BONKED!")
		expect(text(frame, "Name")).toBe("GravyGoblin")
		local face = frame:FindFirstChild("Face1", true) :: Instance
		expect(face:IsA("ViewportFrame")).toBe(true)
		expect(face:FindFirstChild("Head", true)).never.toBeNil()
		expect(face:FindFirstChildWhichIsA("LocalScript", true)).toBeNil()
		expect(face:FindFirstChild("LeftHand", true)).toBeNil() -- the face alone
	end)

	it("shows a picture instead of the body of somebody who left", function()
		local frame = Knockouts.draw(holder, { kind = "Double", who = { -3, 12345 } }, PC)
		expect((frame:FindFirstChild("Face1", true) :: Instance).ClassName).toBe("ViewportFrame")
		expect((frame:FindFirstChild("Face2", true) :: Instance).ClassName).toBe("ImageLabel")
		expect(text(frame, "Name")).toBeNil()
	end)

	it("puts the number of a streak on the burst, with no face and no name (#315)", function()
		local frame = Knockouts.draw(holder, { kind = "Streak", who = { -3 }, streak = 3 }, PLACE)
		expect(text(frame, "Digits")).toBe("3")
		expect(text(frame, "Words")).toBe("IN A ROW!")
		expect(frame:FindFirstChild("Face1", true)).toBeNil()
		expect(text(frame, "Name")).toBeNil()
		expect((frame:FindFirstChild("Burst") :: ImageLabel).Image).never.toBe("")
		local heads = Knockouts.draw(holder, { kind = "Heads", who = { -3 }, streak = 2 }, PLACE)
		expect(text(heads, "Digits")).toBe("2")
		expect(text(heads, "Words")).toBe("HEAD BONKS")
		expect(text(heads, "Name")).toBe("IN A ROW!")
	end)

	it("lets a streak's words shrink for a longer translation, never below the smallest text", function()
		local frame = Knockouts.draw(holder, { kind = "Heads", who = { -3 }, streak = 2 }, PLACE)
		for _, name in { "Words", "Name" } do
			local label = frame:FindFirstChild(name, true) :: TextLabel
			local limit = label:FindFirstChildOfClass("UITextSizeConstraint") :: UITextSizeConstraint
			expect(label.TextScaled).toBe(true)
			expect(limit.MaxTextSize).toBeLessThanOrEqual(label.Size.Y.Offset)
			expect(limit.MinTextSize).toBe(UiStyle.MinText)
		end
	end)

	it("keeps both faces of a double and puts the streak under it", function()
		local show = { kind = "Double" :: "Double", who = { -3, -3 }, streak = 3 }
		local frame = Knockouts.draw(holder, show, PLACE)
		expect(text(frame, "Words")).toBe("DOUBLE BONK!")
		expect(text(frame, "Name")).toBe("3 IN A ROW!")
		expect(frame:FindFirstChild("Face1", true)).never.toBeNil()
		expect(frame:FindFirstChild("Face2", true)).never.toBeNil()
		expect(frame:FindFirstChild("Digits", true)).toBeNil()
	end)

	it("still shows the face of a body its popcorn or a camera hides on this screen (#451)", function()
		local bot = bots:FindFirstChildOfClass("Model") :: Model
		(bot:FindFirstChild("Head") :: BasePart).LocalTransparencyModifier = 1
		local frame = Knockouts.draw(holder, { kind = "Double" :: "Double", who = { -3, -3 }, streak = 2 }, PLACE)
		for _, item in frame:GetDescendants() do
			if item:IsA("BasePart") then
				expect(item.LocalTransparencyModifier).toBe(0)
			end
		end
	end)

	it("draws each streak's own piece, and no empty picture", function()
		for _, show in
			{
				{ kind = "Streak", streak = 3, piece = "Speed" },
				{ kind = "Streak", streak = 5, piece = "Points" },
				{ kind = "Heads", streak = 2, piece = "Cross" },
			}
		do
			local frame = Knockouts.draw(holder, { kind = show.kind :: any, who = { -3 }, streak = show.streak }, PLACE)
			local piece = frame:FindFirstChild(show.piece, true) :: ImageLabel
			expect(piece.Image).toBe(Knockouts.Images[show.piece])
			for _, item in frame:GetDescendants() do
				if item:IsA("ImageLabel") then
					expect(`{item.Name} {item.Image ~= ""}`).toBe(`{item.Name} true`)
				end
			end
		end
	end)

	it("changes only the number when one more headshot lands", function()
		local frame = Knockouts.draw(holder, { kind = "Heads", who = { -3 }, streak = 2 }, PLACE)
		local before = #frame:GetDescendants()
		Knockouts.count(frame, 3)
		for _, label in (frame:FindFirstChild("Number") :: Instance):GetChildren() do -- the digits and their outlines
			if label:IsA("TextLabel") then
				expect(`{label.Name} {label.Text}`).toBe(`{label.Name} 3`)
			end
		end
		expect(#frame:GetDescendants()).toBe(before)
	end)

	it("puts who and which gun on the card, the gun's name only where it fits", function()
		local show = { kind = "Card" :: "Card", who = { -3 }, weaponId = "StarterPistol" }
		local pc = Knockouts.draw(holder, show, PC)
		expect(text(pc, "Words")).toBe("BONKED BY")
		expect(text(pc, "Name")).toBe("GravyGoblin")
		expect(text(pc, "GunName")).toBe("Foam Popper")
		local phone = Knockouts.draw(holder, show, PHONE)
		expect(text(phone, "Name")).toBe("GravyGoblin")
		expect(phone:FindFirstChild("Gun", true)).never.toBeNil()
		expect(text(phone, "GunName")).toBeNil()
	end)

	it("puts their gun in the hands of a killer with arms", function()
		local bot = bots:FindFirstChildOfClass("Model") :: Model
		local small = bot:FindFirstChild("Head") :: BasePart
		small.Size = Vector3.one
		for _, name in { "UpperTorso", "RightUpperArm", "RightLowerArm", "RightHand", "LeftUpperArm", "LeftLowerArm" } do
			local part = Instance.new("Part")
			part.Name = name
			part.Size = Vector3.one
			part.Parent = bot
		end
		local show = { kind = "Card" :: "Card", who = { -3 }, weaponId = "StarterPistol" }
		local face = Knockouts.draw(holder, show, PC):FindFirstChild("Face1") :: Instance
		local body = (face:FindFirstChild("LeftUpperArm", true) :: Instance).Parent :: Instance
		expect(body:FindFirstChildOfClass("Model")).never.toBeNil()
		-- and the view is wide enough for their shoulders, however small the head
		local head = body:FindFirstChild("Head") :: BasePart
		local camera = face:FindFirstChildOfClass("Camera") :: Camera
		local far = (camera.CFrame.Position - head.Position).Magnitude
		expect(2 * far * math.tan(math.rad(camera.FieldOfView / 2))).toBeGreaterThan(2.5)
	end)

	it("draws the ink round a character equally thick on every side", function()
		local frame = Knockouts.draw(holder, { kind = "Card", who = { -3 }, weaponId = "StarterPistol" }, PC)
		local ink = frame:FindFirstChild("Face1") :: ViewportFrame
		local heads: { [boolean]: BasePart } = {}
		for _, item in ink:GetDescendants() do
			if item.Name == "Head" and item:IsA("BasePart") then
				heads[item:FindFirstAncestor("Body") ~= nil] = item
			end
		end
		local more = heads[false].Size - heads[true].Size
		expect(more.X).toBeGreaterThan(0.05)
		expect(math.abs(more.X - more.Y) + math.abs(more.X - more.Z)).toBeLessThan(0.001)
		expect(heads[false].Position).toEqual(heads[true].Position)
		-- Where a point is drawn, from the top of the ink's frame: the same in both, or the body sits off its ink.
		local function drawn(view: ViewportFrame, share: number, point: Vector3): number
			local camera = view.CurrentCamera :: Camera
			local seen = camera.CFrame:PointToObjectSpace(point)
			return share * (0.5 - seen.Y / -seen.Z / 2 / math.tan(math.rad(camera.FieldOfView / 2)))
		end
		local body = ink:FindFirstChild("Body") :: ViewportFrame
		for _, up in { 0.5, -1 } do
			local point = heads[true].CFrame * Vector3.new(0, up * heads[true].Size.Y, 0)
			local off = drawn(ink, 1, point) - drawn(body, body.Size.Y.Scale, point)
			expect(math.abs(off)).toBeLessThan(0.004)
		end
	end)

	it("never draws the ink thinner than a pixel, however small the face", function()
		local frame = Knockouts.draw(holder, { kind = "Card", who = { -3 }, weaponId = "StarterPistol" }, PHONE)
		local ink = frame:FindFirstChild("Face1") :: ViewportFrame
		local body = ink:FindFirstChild("Body") :: ViewportFrame
		local inked = ink:FindFirstChildOfClass("Model") :: Model
		local shown = body:FindFirstChildOfClass("Model") :: Model
		local head = inked:FindFirstChild("Head") :: BasePart
		local line = (head.Size.Y - (shown:FindFirstChild("Head") :: BasePart).Size.Y) / 2
		local camera = ink.CurrentCamera :: Camera
		local far = (camera.CFrame.Position - head.Position).Magnitude
		local seen = 2 * far * math.tan(math.rad(camera.FieldOfView / 2)) -- studs from the top to the bottom
		expect(line / seen * ink.Size.Y.Offset).toBeGreaterThan(0.95)
	end)

	it("draws the lowest strip without a face", function()
		for _, who in { { -3 }, {} } do
			local low =
				Knockouts.draw(holder, { kind = "Card", who = who, weaponId = "FoodLauncher" }, Vector2.new(360, 18))
			expect(low:FindFirstChild("Face1")).toBeNil()
			expect(low:FindFirstChild("Nobody")).toBeNil()
			expect(text(low, "Words")).toBe("BONKED BY")
		end
	end)

	it("names a map gun nobody shot, and nobody for the storm or a fall", function()
		local launcher = Knockouts.draw(holder, { kind = "Card", who = {}, weaponId = "FoodLauncher" }, PC)
		expect(text(launcher, "Words")).toBe("BONKED BY")
		expect(text(launcher, "Name")).toBe("Food Launcher")
		expect(text(launcher, "GunName")).toBeNil()
		local storm = Knockouts.draw(holder, { kind = "Card", who = {} }, PC)
		expect(text(storm, "Name")).toBe("KNOCKED OUT!")
		expect(text(storm, "Words")).toBeNil()
		expect(storm:FindFirstChild("Face1", true)).toBeNil()
		local title = storm:FindFirstChild("Name", true) :: TextLabel
		expect(title.TextTruncate).toBe(Enum.TextTruncate.None) -- or the slam cuts its end off
	end)

	it("never takes a tap away from the thumbstick or a button", function()
		for _, toast in { 0, -3 } do
			local show = { kind = "Card" :: "Card", who = { -3 }, weaponId = "StarterPistol", toast = toast }
			if toast == 0 then
				show.toast = nil :: any
			end
			for _, item in Knockouts.draw(holder, show, PC):GetDescendants() do
				if item:IsA("GuiObject") then
					expect(`{item.Name} {item.Active}`).toBe(`{item.Name} false`)
				end
			end
		end
	end)

	it("puts the one knocked out in the toast, and keeps the killer's name and gun where they were (#451)", function()
		local you = (bots:FindFirstChildOfClass("Model") :: Model):Clone()
		you:SetAttribute("BotId", -4);
		(you:FindFirstChild("Head") :: BasePart).Color = Color3.new(1, 0, 0)
		you.Parent = bots
		for _, size in { PC, Vector2.new(419, 96), PHONE } do
			local show = { kind = "Card" :: "Card", who = { -3 }, weaponId = "StarterPistol" }
			local plain = Knockouts.draw(holder, show, size)
			local toasted =
				Knockouts.draw(holder, { kind = "Card", who = { -3 }, weaponId = "StarterPistol", toast = -4 }, size)
			for _, name in { "Name", "Words", "Tag", "Plate", "Gun", "Slab" } do
				local was, now = plain:FindFirstChild(name) :: GuiObject, toasted:FindFirstChild(name) :: GuiObject
				expect(now.Position).toEqual(was.Position)
				expect(now.Size).toEqual(was.Size)
			end
			expect(text(toasted, "Name")).toBe("GravyGoblin")
			local body = (toasted:FindFirstChild("Face1", true) :: Instance):FindFirstChild("Body") :: Instance
			expect((body:FindFirstChild("Head", true) :: BasePart).Color).toEqual(Color3.new(1, 0, 0))
			expect(body:FindFirstChild("LeftHand", true)).toBeNil() -- only the head, or it is a speck in the window
			expect(toasted:FindFirstChild("You", true) ~= nil).toBe(size == PC)
		end
	end)

	it("shows your own head in the toast although first person hides it (#451)", function()
		local head = bots:FindFirstChild("Head", true) :: BasePart
		head.LocalTransparencyModifier = 1
		local frame = Knockouts.draw(holder, { kind = "Card", who = { -9 }, toast = -3 }, PC)
		expect((frame:FindFirstChild("Head", true) :: BasePart).LocalTransparencyModifier).toBe(0)
	end)

	it("moves the toaster with the card (#451)", function()
		local frame = Knockouts.draw(holder, { kind = "Card", who = { -3 }, toast = -3 }, PC)
		local slice = frame:FindFirstChild("Slice", true) :: GuiObject
		Knockouts.animate(frame, PC, Vector2.new(400, 300))(0.05, 1)
		expect(slice.Visible).toBe(false)
	end)
end)

describe("Knockouts.animate", function()
	local HOLD = 1
	local centre = Vector2.new(400, 300)

	it("holds every plate and word where it was drawn", function()
		for _, kind in { "Bonk", "Double", "Card" } do
			local who = if kind == "Double" then { -3, -3 } else { -3 }
			local frame = Knockouts.draw(holder, { kind = kind :: any, who = who, weaponId = "StarterPistol" }, PC)
			local at: { [Instance]: Vector2 } = {}
			for _, item in frame:GetChildren() do
				if item:IsA("GuiObject") then
					at[item] = Vector2.new(item.Position.X.Offset, item.Position.Y.Offset)
				end
			end
			local move = Knockouts.animate(frame, PC, centre)
			move(0, HOLD)
			move(0.85, HOLD)
			for item, home in at do
				if item:IsA("TextLabel") or item.Name == "Plate" or item.Name == "Slab" or item.Name == "Tag" then
					local now = (item :: GuiObject).Position
					local position = Vector2.new(now.X.Scale, now.Y.Scale) * PC
						+ Vector2.new(now.X.Offset, now.Y.Offset)
					expect(`{kind} {item.Name} {(position - home).Magnitude < 1}`).toBe(`{kind} {item.Name} true`)
				end
			end
			expect(math.abs(frame.Position.X.Offset - centre.X)).toBeLessThan(12)
			expect(frame.Position.Y.Offset).toBe(300)
		end
	end)

	it("slams the card in as one sticker: its plates, words and gun never move on their own", function()
		local frame = Knockouts.draw(holder, { kind = "Card", who = { -3 }, weaponId = "StarterPistol" }, PC)
		local move = Knockouts.animate(frame, PC, centre)
		for _, name in { "Plate", "Slab", "Tag", "Words", "Name", "GunName", "Gun" } do
			local item = frame:FindFirstChild(name) :: GuiObject
			local position, size = item.Position, item.Size
			for _, t in { 0, 0.05, 0.1, 0.5 } do
				move(t, HOLD)
				expect(`{name} {t} {item.Position == position and item.Size == size}`).toBe(`{name} {t} true`)
			end
		end
	end)

	it("bumps a streak's number by itself when it changes, with the rest standing still (#315)", function()
		local frame = Knockouts.draw(holder, { kind = "Heads", who = { -3 }, streak = 2 }, PLACE)
		local move = Knockouts.animate(frame, PLACE, centre, nil, 1.06)
		local number = frame:FindFirstChild("Number") :: Frame
		local grown = number:FindFirstChildOfClass("UIScale") :: UIScale
		local size, slab = number.Size, frame:FindFirstChild("Slab") :: GuiObject
		move(0.5, HOLD)
		expect(grown.Scale).toBeCloseTo(1, 4)
		local rest, at = frame.Position, slab.Position
		move(0.52, HOLD, 0.5) -- one more headshot, half a second in
		expect(grown.Scale).toBeGreaterThan(1.1)
		expect(frame.Position).toEqual(rest)
		expect(slab.Position).toEqual(at)
		expect(number.Size).toEqual(size) -- text follows a scale, not a size
	end)

	it("draws the number bigger than the engine's largest text on a PC, moving or not (#315)", function()
		local place = KnockoutLayout.popUp(Vector2.new(1920, 1022)).size
		local tall = KnockoutLayout.popUpParts("Streak", place, 5).Number.size.Y
		expect(tall).toBeGreaterThan(100)
		local frame = Knockouts.draw(holder, { kind = "Streak", who = { -3 }, streak = 5 }, place)
		local digits = frame:FindFirstChild("Digits", true) :: TextLabel
		local grown = (digits.Parent :: Instance):FindFirstChildOfClass("UIScale") :: UIScale
		expect(digits.TextSize).toBeLessThanOrEqual(100)
		expect(digits.TextSize * grown.Scale).toBeCloseTo(tall, 0)
		Knockouts.animate(frame, place, centre)(0.5, HOLD)
		expect(digits.TextSize * grown.Scale).toBeCloseTo(tall, 0)
	end)

	it("lets a shrinking word's smallest size shrink with the slam, or the word loses its end (#315)", function()
		local frame = Knockouts.draw(holder, { kind = "Streak", who = { -3 }, streak = 2 }, PLACE)
		local words = frame:FindFirstChild("Words") :: Instance
		local limit = words:FindFirstChildOfClass("UITextSizeConstraint") :: UITextSizeConstraint
		local move = Knockouts.animate(frame, PLACE, centre, nil, 1.06)
		local whole = frame:FindFirstChildOfClass("UIScale") :: UIScale
		for _, t in { 0, 0.03, 0.15 } do
			move(t, HOLD)
			expect(whole.Scale).toBeLessThan(1)
			expect(limit.MinTextSize).toBeLessThanOrEqual(UiStyle.MinText * whole.Scale)
		end
		move(0.5, HOLD)
		expect(limit.MinTextSize).toBe(UiStyle.MinText) -- readable once it stands
	end)

	it("throws it off the left edge at the end", function()
		local frame = Knockouts.draw(holder, { kind = "Card", who = { -3 }, weaponId = "StarterPistol" }, PC)
		Knockouts.animate(frame, PC, centre)(HOLD + 0.22, HOLD)
		local scale = (frame:FindFirstChildOfClass("UIScale") :: UIScale).Scale
		expect(frame.Position.X.Offset + PC.X / 2 * scale).toBeLessThan(0)
	end)

	it("throws one that sits right of the crosshair off the right edge, and never crosses over (#109)", function()
		local width = 705
		local at = Vector2.new(578, 62)
		local size = Vector2.new(240, 112)
		local frame = Knockouts.draw(holder, { kind = "Bonk", who = { -3 }, weaponId = "StarterPistol" }, size)
		local move = Knockouts.animate(frame, size, at, width)
		for _, t in { 0, 0.05, 0.1, 0.5, HOLD, HOLD + 0.1, HOLD + 0.15 } do
			move(t, HOLD)
			expect(`{t} {frame.Position.X.Offset > width / 2 + 100}`).toBe(`{t} true`)
		end
		move(HOLD + 0.22, HOLD)
		local scale = (frame:FindFirstChildOfClass("UIScale") :: UIScale).Scale
		expect(frame.Position.X.Offset - size.X / 2 * scale).toBeGreaterThan(width)
	end)

	it("throws even the smallest one past the strip beside a phone's camera, not into thin air (#315)", function()
		local width, notch = 568, 59
		local frame = Knockouts.draw(holder, { kind = "Streak", who = { -3 }, streak = 5 }, PLACE)
		Knockouts.animate(frame, PLACE, Vector2.new(470, 80), width, 1)(HOLD + 0.22, HOLD)
		local scale = (frame:FindFirstChildOfClass("UIScale") :: UIScale).Scale
		expect(frame.Position.X.Offset - PLACE.X / 2 * scale).toBeGreaterThan(width + notch)
	end)
end)

describe("Knockouts.dress (#451)", function()
	local function toastOf(equipped: string?, kind: string, who: { number }): number?
		local killer = Instance.new("Folder")
		killer:SetAttribute("ShopKnockoutCard", equipped)
		local show = { kind = kind :: any, who = who }
		Knockouts.dress(show, 7, function(id)
			return if id == 2 then killer else nil
		end)
		killer:Destroy()
		return (show :: any).toast
	end

	it("toasts you only when the one who did it wears Toasted", function()
		expect(toastOf("Toasted", "Card", { 2 })).toBe(7)
		expect(toastOf(nil, "Card", { 2 })).toBeNil()
		expect(toastOf("PopQuiz", "Card", { 2 })).toBeNil()
		expect(toastOf("Toasted", "Card", { -3 })).toBeNil() -- a bot, or somebody who left
		expect(toastOf("Toasted", "Card", {})).toBeNil() -- the storm
		expect(toastOf("Toasted", "Bonk", { 2 })).toBeNil() -- your own pop-up
	end)
end)

describe("Knockouts.ring (#28)", function()
	local realPlay = Sfx.play
	local heard: { string }

	beforeEach(function()
		heard = {}
		Sfx.play = function(name: string): boolean
			table.insert(heard, name)
			return true
		end
	end)
	afterEach(function()
		Sfx.play = realPlay
	end)

	-- First: the wait lives on between these, and only a longer one replaces it.
	it("sounds your own knockout and holds the round's end back until it is over", function()
		Knockouts.ring(KnockoutRules.new(), { kind = "Card", who = {} })
		expect(heard).toEqual({ "KnockedOut" })
		expect(Knockouts.quietIn()).toBeGreaterThan(0)
		expect(Knockouts.quietIn()).toBeLessThanOrEqual(KnockoutRules.CARD_SOUND_SECONDS)
	end)

	it("holds it back until the toaster's ding is over too (#451)", function()
		Knockouts.ring(KnockoutRules.new(), { kind = "Card", who = { 2 }, toast = 7 })
		expect(heard).toEqual({ "KnockedOut" }) -- the toaster's comes with the slice
		expect(Knockouts.quietIn()).toBeGreaterThan(KnockoutRules.CARD_SOUND_SECONDS)
		task.wait(KnockoutToast.POP + 0.1) -- in here: later it would play for real, and another spec would find that mixer
		expect(heard).toEqual({ "KnockedOut", "Toasted" })
		expect(SoundManifest.Sounds.Toasted).never.toBeNil() -- Sfx.play only stays silent on a wrong name
	end)

	it("holds it back for the whole bell of a knockout you made", function()
		Knockouts.ring(KnockoutRules.new(), { kind = "Bonk", who = { 2 } })
		expect(heard).toEqual({ "KnockoutConfirm" })
		expect(Knockouts.quietIn()).toBeGreaterThan(KnockoutRules.CARD_SOUND_SECONDS)
		local bell = assert(SoundManifest.Sounds.KnockoutConfirm.maxLength, "the bell has a length")
		expect(KnockoutRules.BELL_SOUND_SECONDS).toBeGreaterThanOrEqual(bell)
	end)

	it("still waits for that bell when you are out right after it", function()
		Knockouts.ring(KnockoutRules.new(), { kind = "Bonk", who = { 2 } })
		Knockouts.ring(KnockoutRules.new(), { kind = "Card", who = {} })
		expect(Knockouts.quietIn()).toBeGreaterThan(KnockoutRules.CARD_SOUND_SECONDS)
	end)
end)
