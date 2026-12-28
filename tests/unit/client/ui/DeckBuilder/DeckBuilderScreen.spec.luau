--!strict
-- The deck builder screen (#110): it draws one card per owned card, the counters and the status line,
-- and SAVE is pressable only when the status says so.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local TextService = game:GetService("TextService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Cards = require(ReplicatedStorage.Shared.Cards)
local Config = require(ReplicatedStorage.Shared.Config)
local Types = require(ReplicatedStorage.Shared.Types)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local Client = StarterPlayer.StarterPlayerScripts.Client
local DeckBuilderModel = require(Client.ui.DeckBuilder.DeckBuilderModel)
local DeckBuilderScreen = require(Client.ui.DeckBuilder.DeckBuilderScreen)
local HudModel = require(Client.ui.HudModel)
local MenuPages = require(Client.ui.MainMenu.MenuPages)
local UiKit = require(Client.ui.UiKit)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local function parts(): MenuPages.Parts
	return {
		slab = function(name: string, parent: Instance, text: string, kind: UiKit.ButtonKind, onPress: () -> ()): any
			local holder = Instance.new("Frame")
			holder.Name = name
			holder.Parent = parent
			local button = UiKit.button("Button", holder, text, kind, onPress)
			return { holder = holder, button = button }
		end,
		corner = function() end,
		inkStroke = function() end,
		soonTag = function(_: Instance): Frame
			return Instance.new("Frame")
		end,
		bind = function() end,
	}
end

local function builder(): DeckBuilderModel.Builder
	local owned = {}
	for _, id in Config.Deck.StarterCards do
		owned[id] = { level = 1, dupes = 0 }
	end
	local b = DeckBuilderModel.new({ ownedCards = owned, decks = {} })
	DeckBuilderModel.autoBuild(b, Random.new(3))
	return b
end

-- A page body as the menu makes it for a safe area of `size` real px: a UIScale on a root that is bigger by as much.
local function menuBody(size: Vector2): (ScreenGui, Frame)
	local scale = HudModel.scale(size)
	local gui = Instance.new("ScreenGui")
	local safeArea = Instance.new("Frame")
	safeArea.Size = UDim2.fromOffset(size.X, size.Y)
	safeArea.Parent = gui
	local root = Instance.new("Frame")
	root.Size = UDim2.fromScale(1 / scale, 1 / scale)
	local ui = Instance.new("UIScale")
	ui.Scale = scale
	ui.Parent = root
	root.Parent = safeArea
	local body = Instance.new("Frame")
	body.Size = UDim2.fromScale(1, 1)
	body.Parent = root
	return gui, body
end

-- Whether `text` doesn't fit `label` even at the label's smallest text.
local function isCut(label: TextLabel, text: string): boolean
	local size = (label:FindFirstChildOfClass("UITextSizeConstraint") :: UITextSizeConstraint).MinTextSize
	local box = label.AbsoluteSize
	for word in string.gmatch(text, "%S+") do
		if TextService:GetTextSize(word, size, Enum.Font.FredokaOne, Vector2.new(1e4, 1e4)).X > box.X then
			return true
		end
	end
	return TextService:GetTextSize(text, size, Enum.Font.FredokaOne, Vector2.new(box.X, 1e4)).Y > box.Y
end

local NO_OP = { add = function() end, remove = function() end, autoBuild = function() end, save = function() end }

describe("DeckBuilderScreen", function()
	it("centres the words of AUTO BUILD and SAVE DECK: as much room above as below", function()
		local body = Instance.new("Frame")
		body.Size = UDim2.fromOffset(1280, 720)
		local screen = DeckBuilderScreen.new(body, parts(), NO_OP)
		for _, slab in { screen.autoBuild, screen.save } do
			local padding = slab.button:FindFirstChildOfClass("UIPadding") :: UIPadding
			expect(padding.PaddingTop).toEqual(padding.PaddingBottom)
		end
		DeckBuilderScreen.destroy(screen)
		body:Destroy()
	end)

	it("says it is loading, with SAVE off, before the first deck arrives", function()
		local gui = Instance.new("ScreenGui")
		local body = Instance.new("Frame")
		body.Size = UDim2.fromOffset(1280, 720)
		body.Parent = gui
		local screen = DeckBuilderScreen.new(body, parts(), NO_OP)
		DeckBuilderScreen.loading(screen, false)
		expect(screen.status.Text).toBe("LOADING DECK...")
		expect(screen.counters.brainrot.title.Text).toBe("MYTHIC") -- Meme Mode off, before there is a deck too
		expect(screen.save.button.Interactable).toBe(false)
		-- nothing on the page looks ready before there is a deck, and a gamepad has nothing to start on here
		expect(screen.autoBuild.button.Interactable).toBe(false)
		expect(screen.prev.Visible).toBe(false)
		expect(screen.next.Visible).toBe(false)
		expect(screen.pageLabel.Visible).toBe(false)
		for _, counter in { screen.counters.cards, screen.counters.aura, screen.counters.brainrot } do
			expect(counter.box.BackgroundColor3).toEqual(UiStyle.Colors.Ink)
		end
		expect(DeckBuilderScreen.firstButton(screen)).toBeNil()
		DeckBuilderScreen.draw(screen, builder(), { text = "READY TO SAVE", kind = "Ready", canSave = true })
		expect(screen.autoBuild.button.Interactable).toBe(true)
		expect(screen.next.Visible).toBe(true)
		expect(screen.pageLabel.Visible).toBe(true)
		DeckBuilderScreen.destroy(screen)
		expect(screen.content.Parent).toBeNil()
		gui:Destroy()
	end)

	it(
		"silences the menu press only where the page plays its own sound: cards, deck bars and AUTO BUILD (#181)",
		function()
			local gui = Instance.new("ScreenGui")
			local body = Instance.new("Frame")
			body.Size = UDim2.fromOffset(1280, 720)
			body.Parent = gui
			local quiet: { [GuiButton]: boolean } = {}
			local recording = parts()
			recording.bind = function(button: GuiButton, _: Instance, silent: boolean?)
				quiet[button] = silent == true
			end
			local slab = recording.slab
			recording.slab = function(name, parent, text, kind, onPress, _hover, silent): any
				local made = slab(name, parent, text, kind, onPress)
				quiet[made.button] = silent == true
				return made
			end
			local screen = DeckBuilderScreen.new(body, recording, NO_OP)
			DeckBuilderScreen.draw(screen, builder(), { text = "READY TO SAVE", kind = "Ready", canSave = true })
			local _, row = next(screen.rows)
			local _, tile = next(screen.tiles)
			for _, button in { (row :: any).button, (tile :: any).button, screen.autoBuild.button } do
				expect(quiet[button]).toBe(true)
			end
			for _, button in { screen.save.button, screen.chips[1].button, screen.prev, screen.next } do
				expect(quiet[button]).toBe(false)
			end
			DeckBuilderScreen.destroy(screen)
			gui:Destroy()
		end
	)

	it("grows a button from its middle, never one that a list or grid places", function()
		local gui = Instance.new("ScreenGui")
		local body = Instance.new("Frame")
		body.Size = UDim2.fromOffset(1280, 720)
		body.Parent = gui
		local holders: { GuiObject } = {}
		local recording = parts()
		recording.bind = function(_: GuiButton, holder: Instance)
			table.insert(holders, holder :: GuiObject)
		end
		local screen = DeckBuilderScreen.new(body, recording, NO_OP)
		DeckBuilderScreen.draw(screen, builder(), { text = "READY TO SAVE", kind = "Ready", canSave = true })
		expect(#holders > #Config.Deck.StarterCards).toBe(true)
		for _, holder in holders do
			expect(holder.AnchorPoint.Y).toBe(0.5)
			local parent = holder.Parent :: Instance
			expect(parent:FindFirstChildWhichIsA("UIGridStyleLayout")).toBeNil()
		end
		-- under Reduced Motion nothing grows, so a press shows as a darker fill
		local _, row = next(screen.rows)
		for _, button in { (row :: any).button, screen.chips[1].button, screen.prev, screen.next } do
			expect(button.AutoButtonColor).toBe(true)
		end
		gui:Destroy()
	end)

	it("fits every rarity's chip beside the page number", function()
		for count = 2, 6 do -- ALL and one to five rarities
			local width = DeckBuilderScreen.chipWidth(count)
			expect(count * width + (count - 1) * DeckBuilderScreen.CHIP_GAP <= 1.0001).toBe(true)
		end
		expect(DeckBuilderScreen.chipWidth(4)).toBe(0.22) -- today's four keep their size
	end)

	it("names the Brainrot counter by its tier with Meme Mode off", function()
		local body = Instance.new("Frame")
		body.Size = UDim2.fromOffset(1280, 720)
		local screen = DeckBuilderScreen.new(body, parts(), NO_OP)
		local status: DeckBuilderModel.Status = { text = "READY TO SAVE", kind = "Ready", canSave = true }
		DeckBuilderScreen.draw(screen, builder(), status)
		expect(screen.counters.brainrot.title.Text).toBe("BRAINROT")
		DeckBuilderScreen.draw(screen, builder(), status, false)
		expect(screen.counters.brainrot.title.Text).toBe("MYTHIC")
		body:Destroy()
	end)

	it("keeps phone words whole and phone buttons big enough to tap", function()
		-- real px free under the top bar: the smallest phone, the Galaxy A06, a taller one,
		-- and the narrowest one with height to spare
		for _, size in { Vector2.new(568, 262), Vector2.new(705, 280), Vector2.new(669, 338), Vector2.new(568, 320) } do
			local gui, body = menuBody(size)
			local scale = HudModel.scale(size)
			local screen = DeckBuilderScreen.new(body, parts(), NO_OP)
			DeckBuilderScreen.draw(screen, builder(), { text = "ADD 13 MORE CARDS", kind = "Problem", canSave = false })
			expect(math.abs(body.AbsoluteSize.X - size.X) < 1).toBe(true)
			expect(screen.chipRow.AbsoluteSize.Y > 43).toBe(true)
			-- a card's name: 14 px a line, and "(PLASTIC)" is 58 px wide at that size
			local card = screen.grid.AbsoluteSize
				* Vector2.new(screen.gridLayout.CellSize.X.Scale, screen.gridLayout.CellSize.Y.Scale)
			local long, short = screen.tiles.VampireFangs.name, screen.tiles.BananaDrop.name
			expect(long.Size.Y.Scale * card.Y >= 42).toBe(true)
			expect(short.Size.Y.Scale * card.Y >= 28).toBe(true)
			expect(long.Size.X.Scale * card.X >= 58).toBe(true)
			-- the status has room for two lines, and BRAINROT (60 px) for its word
			expect(screen.status.AbsoluteSize.Y >= 28).toBe(true)
			local title = screen.counters.brainrot.title.AbsoluteSize
			expect(title.X >= 60 and title.Y >= 14).toBe(true)
			-- deck bars of 44 px with half of the second one in view, and nothing over the name
			local _, row = next(screen.rows)
			local r = row :: any
			local bar = r.button.Size.Y.Offset
			expect(3 + 1.5 * bar + 5 <= screen.deck.AbsoluteSize.Y / scale).toBe(true)
			expect(bar * scale >= 44).toBe(true)
			local wide = screen.deck.AbsoluteSize.X / scale - 14
			expect(0.02 * wide + r.window.Size.Y.Scale * bar <= r.name.Position.X.Scale * wide).toBe(true)
			local nameEnd = (r.name.Position.X.Scale + r.name.Size.X.Scale) * wide
			expect(nameEnd <= 0.985 * wide - r.count.Size.Y.Scale * bar).toBe(true)
			gui:Destroy()
		end
	end)

	it("keeps the longest words of the pack cards whole on a phone", function()
		-- CHARACTER is 72 px wide, UNDERDOG 65 and OPTIONAL 60 at 14 px: at that size from the Galaxy A06 up, smaller below it
		local words: { [string]: number } = { MainCharacterEnergy = 72, UnderdogArc = 65, GravityIsOptional = 60 }
		for size, smallest in { [Vector2.new(669, 280)] = 14, [Vector2.new(568, 262)] = 11 } do
			local gui, body = menuBody(size)
			local screen = DeckBuilderScreen.new(body, parts(), NO_OP)
			local owned = { level = 1, dupes = 0 }
			local b = DeckBuilderModel.new({
				ownedCards = {
					MainCharacterEnergy = owned,
					UnderdogArc = owned,
					GravityIsOptional = owned,
					Zoomies = owned,
				},
				decks = {},
			})
			DeckBuilderScreen.draw(screen, b, { text = "ADD 25 MORE CARDS", kind = "Problem", canSave = false })
			local card = screen.grid.AbsoluteSize.X * screen.gridLayout.CellSize.X.Scale
			for id, word in words do
				local name = screen.tiles[id].name
				expect(name.Size.X.Scale * card >= word * smallest / 14).toBe(true)
				expect((name:FindFirstChildOfClass("UITextSizeConstraint") :: any).MinTextSize <= smallest).toBe(true)
			end
			expect(screen.tiles.Zoomies.name.Size.X.Scale < 1.03).toBe(true) -- the other names keep their room
			gui:Destroy()
		end
	end)

	it("keeps the deck bars big enough to tap on a small tablet", function()
		local size = Vector2.new(1024, 542) -- real px free under the top bar: the PC layout, drawn small
		local gui, body = menuBody(size)
		local screen = DeckBuilderScreen.new(body, parts(), NO_OP)
		DeckBuilderScreen.draw(screen, builder(), { text = "READY TO SAVE", kind = "Ready", canSave = true })
		expect(screen.compact).toBe(false)
		local _, row = next(screen.rows)
		local bar = (row :: any).button.Size.Y.Offset * HudModel.scale(size)
		expect(bar >= 44).toBe(true)
		expect((row :: any).name.Size.Y.Scale * bar >= 34).toBe(true) -- two lines of 14 px, for the longest names
		gui:Destroy()
	end)

	it("spreads the cards over the whole row and uses a phone's spare height", function()
		-- a low PC window and the Galaxy A06 (the height decides), a taller phone and a tablet (the width decides)
		for _, size in { Vector2.new(1280, 510), Vector2.new(705, 280), Vector2.new(669, 338), Vector2.new(1024, 710) } do
			local gui, body = menuBody(size)
			local screen = DeckBuilderScreen.new(body, parts(), NO_OP)
			local box = screen.grid.AbsoluteSize
			expect(box.X > 0).toBe(true)
			local cell, pad = screen.gridLayout.CellSize, screen.gridLayout.CellPadding
			local across = 4 * cell.X.Scale + 3 * pad.X.Scale
			expect(across > 0.99 and across <= 1).toBe(true)
			local aspect = cell.X.Scale * box.X / (cell.Y.Scale * box.Y)
			expect(aspect > 0.59 and aspect < 0.73).toBe(true)
			local rows = if screen.compact then 1 else 2
			local down = rows * cell.Y.Scale + (rows - 1) * pad.Y.Scale
			expect(down <= 1.0001).toBe(true)
			-- the arrows sit level with the middle of the cards
			local grid = screen.grid
			local middle = grid.Position.Y.Scale + grid.Size.Y.Scale * down / 2
			expect(math.abs(middle - screen.prev.Position.Y.Scale) < 0.001).toBe(true)
			expect(screen.gridLayout.HorizontalAlignment).toBe(Enum.HorizontalAlignment.Left) -- a short page stays put
			gui:Destroy()
		end
	end)

	it("switches to the phone wording when a drawn deck becomes phone sized", function()
		local gui = Instance.new("ScreenGui")
		local body = Instance.new("Frame")
		body.Size = UDim2.fromOffset(1280, 720)
		body.Parent = gui
		local screen = DeckBuilderScreen.new(body, parts(), NO_OP)
		DeckBuilderScreen.draw(screen, builder(), { text = "READY TO SAVE", kind = "Ready", canSave = true })
		local long, short = screen.tiles.VampireFangs, screen.tiles.BananaDrop
		expect(long.name.Size.Y.Scale > short.name.Size.Y.Scale).toBe(true) -- a tablet's card is narrow too
		body.Size = UDim2.fromOffset(844, 390)
		DeckBuilderScreen.fit(screen)
		for _, tile in screen.tiles do
			expect(string.find(tile.strip.Text, "ADD") == nil).toBe(true) -- the word pushed the count off the strip
		end
		expect(long.name.Size.Y.Scale > short.name.Size.Y.Scale).toBe(true) -- three words, three lines
		DeckBuilderScreen.destroy(screen)
		gui:Destroy()
	end)

	it("shows what a card does over MY DECK, then gives MY DECK back", function()
		local gui, body = menuBody(Vector2.new(1280, 662))
		local screen = DeckBuilderScreen.new(body, parts(), NO_OP)
		DeckBuilderScreen.draw(screen, builder(), { text = "READY TO SAVE", kind = "Ready", canSave = true })
		DeckBuilderScreen.showInfo(screen, "ThiccSkin")
		local first = screen.info :: Frame
		DeckBuilderScreen.showInfo(screen, "VampireFangs") -- straight from one card to the next
		expect(first.Parent).toBeNil()
		local info = screen.info :: Frame
		expect((info:FindFirstChild("Title") :: TextLabel).Text).toBe("VAMPIRE FANGS (PLASTIC)")
		expect((info:FindFirstChild("Effect", true) :: TextLabel).Text).toBe("20% of the damage you deal heals you")
		expect(info:FindFirstChild("ArtWindow")).never.toBeNil()
		expect(info.AbsoluteSize).toEqual(screen.deckPanel.AbsoluteSize)
		expect(info.Active).toBe(true) -- a second finger can't take out a card it can't see
		for _, object in info:GetDescendants() do -- the menu layers by ZIndex alone, so a lower one hides behind the face
			if object:IsA("GuiObject") then
				expect(object.ZIndex >= info.ZIndex).toBe(true)
			end
		end
		DeckBuilderScreen.showInfo(screen, nil)
		expect(info.Parent).toBeNil()
		expect(screen.info).toBeNil()
		DeckBuilderScreen.showInfo(screen, "Zoomies")
		DeckBuilderScreen.showPage(screen) -- the card pointed at may be gone from the page
		expect(screen.info).toBeNil()
		gui:Destroy()
	end)

	it("adds a card on a tap, never when a hold is let go", function()
		local gui, body = menuBody(Vector2.new(705, 280))
		local added: { string } = {}
		local actions = table.clone(NO_OP) :: any
		actions.add = function(cardId: string)
			table.insert(added, cardId)
		end
		local screen = DeckBuilderScreen.new(body, parts(), actions)
		DeckBuilderScreen.draw(screen, builder(), { text = "READY TO SAVE", kind = "Ready", canSave = true })
		local lift = DeckBuilderScreen.touch(screen, "Zoomies", 0)
		DeckBuilderScreen.press(screen, "Zoomies") -- lifted before the panel showed: a tap, however slow the phone
		lift()
		expect(#added).toBe(1)
		task.wait(0.1)
		expect(screen.info).toBeNil() -- MY DECK stays, so the player sees the card go in
		lift = DeckBuilderScreen.touch(screen, "Zoomies", 0)
		task.wait(0.1)
		expect(screen.info).never.toBeNil()
		lift()
		DeckBuilderScreen.press(screen, "Zoomies")
		expect(#added).toBe(1)
		task.wait(0.2)
		expect(screen.info).toBeNil()
		DeckBuilderScreen.press(screen, "Zoomies") -- a gamepad already on this card: only the letting go was skipped
		expect(#added).toBe(2)

		-- two fingers: a second one on another card takes the panel, but the first is still a hold
		local liftFirst = DeckBuilderScreen.touch(screen, "Zoomies", 0)
		local liftSecond = DeckBuilderScreen.touch(screen, "ThiccSkin", 0)
		task.wait(0.1)
		liftFirst()
		DeckBuilderScreen.press(screen, "Zoomies")
		task.wait(0.2)
		expect(#added).toBe(2)
		expect(((screen.info :: Frame):FindFirstChild("Title") :: TextLabel).Text).toBe("THICC SKIN")
		liftSecond()
		DeckBuilderScreen.press(screen, "ThiccSkin")
		expect(#added).toBe(2)
		gui:Destroy()
	end)

	it("follows the pointer from card to card, and drops an ask that is called off", function()
		local gui, body = menuBody(Vector2.new(1280, 662))
		local screen = DeckBuilderScreen.new(body, parts(), NO_OP)
		DeckBuilderScreen.draw(screen, builder(), { text = "READY TO SAVE", kind = "Ready", canSave = true })
		DeckBuilderScreen.point(screen, "Zoomies", 0)
		DeckBuilderScreen.point(screen, "ThiccSkin", 0)
		DeckBuilderScreen.leave(screen, "Zoomies") -- can come after the next card's enter
		task.wait(0.1)
		expect(((screen.info :: Frame):FindFirstChild("Title") :: TextLabel).Text).toBe("THICC SKIN")
		DeckBuilderScreen.leave(screen, "ThiccSkin")
		DeckBuilderScreen.point(screen, "Zoomies", 0) -- across the gap to the next card
		task.wait(0.2)
		expect(((screen.info :: Frame):FindFirstChild("Title") :: TextLabel).Text).toBe("ZOOMIES")
		DeckBuilderScreen.leave(screen, "Zoomies")
		if task.wait() < 0.1 then -- a slow frame may already have closed it
			expect(screen.info).never.toBeNil() -- between two cards MY DECK doesn't flash back
		end
		task.wait(0.2)
		expect(screen.info).toBeNil()
		DeckBuilderScreen.point(screen, "Zoomies", 0)
		DeckBuilderScreen.showPage(screen)
		task.wait(0.1)
		expect(screen.info).toBeNil()
		DeckBuilderScreen.point(screen, "Zoomies", 0)
		DeckBuilderScreen.destroy(screen)
		task.wait(0.1)
		expect(screen.info).toBeNil()
		gui:Destroy()
	end)

	-- 262 px is what Roblox's top bar leaves of a 568 x 320 phone; the simulator's phones lose 20 more.
	-- Effect words about 30% longer stand for a translation.
	for _, height in { 262, 242 } do
		it(`shows every card's whole name and effect in the info panel at 568 x {height}`, function()
			local gui, body = menuBody(Vector2.new(568, height))
			local screen = DeckBuilderScreen.new(body, parts(), NO_OP)
			DeckBuilderScreen.draw(screen, builder(), { text = "READY TO SAVE", kind = "Ready", canSave = true })
			local cut = {}
			local function check(id: string, label: TextLabel, text: string)
				if isCut(label, text) then
					table.insert(cut, `{id} {label.Name}: {text}`)
				end
			end
			for _, card in Cards.all() do
				DeckBuilderScreen.showInfo(screen, card.id)
				local info = screen.info :: Frame
				expect(info:FindFirstChild("ArtWindow")).toBeNil() -- the finger is on the picture already
				local title = info:FindFirstChild("Title") :: TextLabel
				local effect = info:FindFirstChild("Effect", true) :: TextLabel
				expect(height < 262 or effect.AbsoluteSize.Y >= 42).toBe(true) -- there still three lines at 14 px
				check(card.id, title, title.Text)
				check(card.id, effect, effect.Text)
				local longer = string.gsub(effect.Text, "%a+", function(word)
					return word .. string.rep("e", math.round(#word * 0.3))
				end)
				check(card.id, effect, longer)
			end
			expect(cut).toEqual({})
			gui:Destroy()
		end)

		it(`shows every refusal whole in the status line at 568 x {height}`, function()
			local gui, body = menuBody(Vector2.new(568, height))
			local screen = DeckBuilderScreen.new(body, parts(), NO_OP)
			local totals = { cards = 0, aura = Config.Deck.MaxAura + 99, brainrot = 0 }
			local cut = {}
			local function check(reason: Types.DeckRefusal, cardId: string?)
				local text = DeckBuilderModel.message(reason, cardId, totals)
				if isCut(screen.status, text) then
					table.insert(cut, text)
				end
			end
			for _, reason in { "TooFewCards", "OverAuraCap", "TooManyBrainrot", "NotLoaded", "BadPayload" } :: { any } do
				check(reason)
			end
			for _, card in Cards.all() do
				check("NotOwned", card.id)
				check("CharacterCard", card.id)
				check("UnknownCard", card.id)
				check("TooManyCopies", card.id)
			end
			expect(cut).toEqual({})
			gui:Destroy()
		end)
	end

	it("draws a card per owned card, the deck list, the counters and the status", function()
		local gui = Instance.new("ScreenGui")
		local body = Instance.new("Frame")
		body.Size = UDim2.fromOffset(1280, 720)
		body.Parent = gui
		local screen = DeckBuilderScreen.new(body, parts(), NO_OP)
		local b = builder()
		DeckBuilderScreen.draw(screen, b, { text = "READY TO SAVE", kind = "Ready", canSave = true })
		local count = 0
		for _ in screen.tiles do
			count += 1
		end
		expect(count).toBe(#Config.Deck.StarterCards)
		local tick = screen.counters.cards.box:FindFirstChild("Icon") :: ImageLabel
		expect(screen.counters.cards.value.Text).toBe(tostring(Config.Deck.MinCards)) -- enough cards: no "/25"
		expect(tick.Visible).toBe(true)
		expect(screen.counters.aura.value.Text).toBe(`{DeckBuilderModel.totals(b).aura}/{Config.Deck.MaxAura}`)
		expect(screen.status.Text).toBe("READY TO SAVE")
		expect(screen.statusFace:FindFirstChildOfClass("UIStroke")).toBeNil() -- a message, not a button
		expect(screen.save.button.Interactable).toBe(true)
		expect(DeckBuilderScreen.firstButton(screen)).never.toBeNil()
		local rows = 0
		for _, child in screen.deck:GetChildren() do
			rows += if child:IsA("GuiButton") then 1 else 0
		end
		expect(rows > 0).toBe(true)

		-- a PC page holds 8 of the 17 starter cards (15 launch cards and 2 weapon cards, #177): pages of 8, 8 and 1;
		-- the arrows wrap past either end; a rarity chip filters
		expect(#screen.shown).toBe(8)
		local all = screen.chips[1].button
		expect(all.BackgroundColor3).toEqual(UiStyle.Colors.Action) -- yellow only while it is the chosen one
		screen.page = 3
		DeckBuilderScreen.showPage(screen)
		expect(#screen.shown).toBe(#Config.Deck.StarterCards - 16)
		screen.page = 4
		DeckBuilderScreen.showPage(screen)
		expect(screen.page).toBe(1)
		screen.page = 0
		DeckBuilderScreen.showPage(screen)
		expect(screen.page).toBe(3)
		screen.tier = "Epic"
		DeckBuilderScreen.showPage(screen)
		expect(#screen.shown).toBe(2) -- the two Goated launch cards
		expect(screen.pageLabel.Visible).toBe(false) -- one page: no "1/1"
		expect(all.BackgroundColor3).toEqual(UiStyle.Menu.Paint.White.face)
		for _, chip in screen.chips do
			expect(chip.button.Size.X.Scale > 1).toBe(chip.tier == "Epic") -- the chosen one stands out
		end
		for _, id in screen.shown do
			expect(screen.tiles[id].cell.Visible).toBe(true)
		end
		expect(#screen.chips).toBe(4) -- ALL and the three rarities the launch cards have

		-- every control can be tapped: no ancestor (a kit sticker or panel, say) switches input off
		local controls: { GuiObject } =
			{ screen.tiles[screen.shown[1]].button, screen.chips[1].button, screen.prev, screen.next }
		for _, child in screen.deck:GetChildren() do
			if child:IsA("GuiButton") then
				table.insert(controls, child)
				break
			end
		end
		for _, control in controls do
			local at: Instance? = control
			while at and at:IsA("GuiObject") do
				expect(at.Interactable).toBe(true)
				at = at.Parent
			end
		end

		-- a deck bar lives on between draws (a gamepad's selection sits on it) and goes with its last copy
		local id = next(screen.rows) :: string
		local bar = screen.rows[id].button
		DeckBuilderScreen.draw(screen, b, { text = "READY TO SAVE", kind = "Ready", canSave = true })
		expect(screen.rows[id].button).toBe(bar)
		for _ = 1, Config.Deck.MaxCopies do
			DeckBuilderModel.remove(b, id)
		end
		DeckBuilderScreen.draw(screen, b, { text = "ADD 3 MORE CARDS", kind = "Problem", canSave = false })
		expect(screen.rows[id]).toBeNil()
		expect(bar.Parent).toBeNil()
		local left = DeckBuilderModel.totals(b).cards
		expect(screen.counters.cards.value.Text).toBe(`{left}/{Config.Deck.MinCards}`) -- too few: how many it needs
		expect(tick.Visible).toBe(false)
		expect(screen.counters.cards.value.Size).toEqual(screen.counters.aura.value.Size) -- the full box again
		expect(screen.counters.cards.value.TextXAlignment).toBe(Enum.TextXAlignment.Center)
		expect(screen.counters.aura.box:FindFirstChild("Icon")).toBeNil() -- a maximum never gets a tick
		expect(screen.save.button.Interactable).toBe(false)
		expect(screen.statusFace.BackgroundColor3).toEqual(UiStyle.Colors.Danger)
		gui:Destroy()
	end)
end)
