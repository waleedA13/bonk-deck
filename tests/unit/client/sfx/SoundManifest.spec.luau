--!strict
-- The hit sound list (#23): every real id has a source line, frequent sounds have takes, picks never repeat.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Config = require(ReplicatedStorage.Shared.Config)
local SoundManifest = require(StarterPlayer.StarterPlayerScripts.Client.sfx.SoundManifest)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

type Picks = { [string]: { { number } } } -- sound name -> its parts -> the ids of each part

local function expectPicks(picks: Picks, date: string)
	for name, parts in picks do
		local sound = SoundManifest.Sounds[name]
		expect(sound).toBeDefined()
		local list = SoundManifest.parts(sound)
		expect(#list).toBe(#parts)
		for i, ids in parts do
			local expected: { string } = {}
			for _, id in ids do
				table.insert(expected, `rbxassetid://{id}`)
			end
			expect(list[i].ids).toEqual(expected)
			local picked = string.find(list[i].source, `picked by shakoifish-dotcom {date}`, 1, true)
			expect(picked ~= nil).toBe(true)
		end
	end
end

local function delays(name: string): { number }
	local list: { number } = {}
	for i, part in SoundManifest.parts(SoundManifest.Sounds[name]) do
		list[i] = part.delay or 0
	end
	return list
end

-- The one speed of a part that is a tune or a fixed length: no jitter.
local function fixedPitch(part: SoundManifest.Sound): number
	local pitch = part.pitch or { 1, 1 }
	expect(pitch[1]).toBe(pitch[2])
	return pitch[1]
end

describe("SoundManifest", function()
	it("ships with no problems", function()
		expect(SoundManifest.check(SoundManifest.Sounds)).toEqual({})
	end)

	it("has a sound for both weapons' hits", function()
		expect(SoundManifest.Sounds.ChickenHit).toBeDefined()
		expect(SoundManifest.Sounds.NoodleHit).toBeDefined()
	end)

	it("has shakoifish-dotcom's batch 1 picks, take by take, with the pick on each source line (#181)", function()
		expectPicks({
			BonkHeadshot = {
				{ 9125782351, 9125782023, 9125781216 },
				{ 9120917438, 9120917609, 9120917604, 9120917605, 9120917794 },
				{ 9113564874, 9113574140, 9113568839 },
			},
			PistolFire = { { 9119669380, 9119669532, 9119669618 } },
			PistolReload = { { 9118138684, 9118138693, 9118139174 } },
			WeaponSwap = { { 9114633396 } },
			CardPlay = { { 9126047581 }, { 9113562288 }, { 9113263649 } },
		}, "2026-12-21")
	end)

	it("has shakoifish-dotcom's batch 2 picks, take by take, with the pick on each source line (#181)", function()
		local ratchet = { 9118043063, 9118043348 }
		expectPicks({
			LauncherCrank = { ratchet, ratchet, ratchet },
			LauncherThump = { { 9114578351, 9114578152, 9114578275 }, { 9113863528, 9113863785 } },
			LauncherWhistle = { { 9119198140, 9119198140 } }, -- twice: two launchers can fly at once
			VampireFangsHeal = { { 9119055161, 9119055963, 9119056218 }, { 9120218320 }, { 9120218320 } },
			ThiccSkinHurt = { { 9118736023, 9118736388, 9118736375, 9118736386 }, { 9112752667, 9112752910 } },
			ExtraCrispyHit = { { 9113734831, 9113734737, 9113734745 }, { 9119166425, 9119165650 } },
			MoonShoesJump = { { 9113537810, 9113537940, 9113537936 } },
			MoonShoesLand = { { 9113854411, 9113854234, 9113854527 }, { 9114457494 } },
			TripleJumpAir = { { 9117017471, 9117017335, 9117019318 } },
			BiggerMagReload = { { 9117531572 }, { 9119716036 }, { 9119716036 }, { 9119716036 } },
		}, "2026-12-23")
	end)

	it("has shakoifish-dotcom's sounds for the six pack cards, take by take (#207)", function()
		local flaps = { 9113819357, 9113819190, 9113819586, 9113819700, 9113819353 }
		local poofs = { 9116406610, 9116406643, 9116407225 }
		local rings = { 9116223893, 9116224467, 9116223567 }
		local ice = { 9114865628, 9114865174, 9114865191, 9114864974 }
		expectPicks({
			SnackBite = { { 9113660664, 9113660777, 9113138343 } },
			SnackBreakHeal = { { 9119834248, 9119834424, 9119833793 } },
			MainCharacterFlash = { { 9116384799, 9116385056, 9116385087 } },
			MainCharacterCape = { flaps },
			MainCharacterEnd = { poofs },
			GlideOpen = { flaps, poofs },
			GlideClose = { poofs },
			UnderdogFin = { { 9125702697, 9125702803, 9125702439 } },
			UnderdogBite = { { 9119055727, 9119055501, 9119057428 } },
			PerfectDodgeCharge = { rings },
			PerfectDodgeFull = { rings, rings },
			PerfectDodge = { { 9116904355, 9116904685, 9116904242 }, ice },
			PerfectDodgeHit = { ice },
			BulletBounce = { { 9113863445, 9113863640, 9113863766 } },
		}, "2026-12-22")
	end)

	it("starts Snack Break's apple take at its bite, not at the 0.93 s of quiet before it (#207)", function()
		expect(SoundManifest.Sounds.SnackBite.starts).toEqual({ 0.03, 0.063, 0.93 })
	end)

	it("keeps the one loud heal and the one loud bounce down with their other takes (#207)", function()
		-- Peaks in Studio at full sliders, gains at 1: heal 0.11, 0.11, 0.32; bounce 0.14, 0.37, 0.10.
		expect(SoundManifest.Sounds.SnackBreakHeal.gains).toEqual({ 1, 1, 0.4 })
		expect(SoundManifest.Sounds.BulletBounce.gains).toEqual({ 1, 0.4, 1 })
	end)

	it("rings the second dodge charge twice, each higher than the ring before it (#207)", function()
		local ring = SoundManifest.Sounds.PerfectDodgeCharge.pitch or { 1, 1 }
		local full = SoundManifest.parts(SoundManifest.Sounds.PerfectDodgeFull)
		expect(#full).toBe(2)
		for _, part in full do
			local pitch = part.pitch or { 1, 1 }
			expect(pitch[1]).toBeGreaterThan(ring[2])
			ring = pitch
		end
		expect(full[2].delay or 0).toBeGreaterThan(0)
	end)

	it("cranks once per pull of the food launcher's wind-up (#157), each turn over before the next", function()
		expect(delays("LauncherCrank")).toEqual({ 0, 0.29, 0.59 })
		for _, part in SoundManifest.parts(SoundManifest.Sounds.LauncherCrank) do
			local slowest = if part.pitch then part.pitch[1] else 1
			expect((part.maxLength or math.huge) / slowest).toBeLessThan(0.29)
		end
	end)

	it("has shakoifish-dotcom's batch 4 picks for the deck page and the menu (#181)", function()
		local flick, tap = 9114035590, 9117558895
		expectPicks({
			DeckAdd = { { flick, 9114035348, 9114035710 }, { tap, 9117577553, 9117556699 } },
			DeckRemove = { { 9118104432, 9118108368, 9118107443 } },
			DeckBlocked = { { 9113895904, 9113895969 } },
			DeckAutoBuild = { { flick }, { flick }, { flick }, { flick }, { flick }, { flick }, { flick }, { tap } },
			DeckSaved = { { 9125482360 }, { 9117042092 }, { 9117042092 } },
			DeckRefused = { { 9126267420, 9126267607, 9120885468 }, { 9126267420 } },
			MenuPress = { { 9117848037, 9117848338, 9117848644 } },
			MenuHover = { { 9113563366, 9113563538 } },
		}, "2026-12-24")
	end)

	it("riffles Auto Build faster and faster, and ends on DeckAdd's tap (#181)", function()
		local times = delays("DeckAutoBuild")
		for i = 3, #times do
			expect(times[i] - times[i - 1]).toBeGreaterThan(0)
			expect(times[i] - times[i - 1] <= times[i - 1] - (times[i - 2] or 0)).toBe(true)
		end
	end)

	it("stamps a saved deck, then dings twice, the second note higher (#181)", function()
		local _, first, second = table.unpack(SoundManifest.parts(SoundManifest.Sounds.DeckSaved))
		expect(second.delay or 0).toBeGreaterThan(first.delay or 0)
		expect(fixedPitch(second)).toBeGreaterThan(fixedPitch(first))
	end)

	it("skips the silence before each late hit, take by take (#181)", function()
		expect(SoundManifest.Sounds.ThiccSkinHurt.starts).toEqual({ 0.013, 0.366, 0.426, 0.361 })
		expect(SoundManifest.Sounds.ExtraCrispyHit.starts).toEqual({ 0.503, 0.473, 0.443 })
		expect(SoundManifest.Sounds.MoonShoesJump.starts).toEqual({ 0.055, 0.067, 0.354 })
	end)

	it("has shakoifish-dotcom's popper, knockout and streak picks, with the pick on each source line (#181)", function()
		expectPicks({
			PopperHit = {
				{ 9117183621, 9117183624, 9117183939 },
				{ 9117374240, 9117374405, 9117374562, 9117374754 },
			},
			KnockoutConfirm = { { 9125390321, 9125390321 } }, -- twice: a double bonk's second bell keeps the first ringing
			StreakSting = { { 9120223923 } },
			StreakSting3 = { { 9120224341 } },
			StreakSting5 = { { 9120224034 } },
		}, "2026-12-26")
	end)

	it("never changes the pitch of the popper's hit or of a signal by itself (#315)", function()
		-- Hits in a row climb one semitone each. Random pitch would hide that, and players learn the other two by ear.
		for _, name in { "PopperHit", "KnockoutConfirm", "StreakSting", "StreakSting3", "StreakSting5" } do
			for _, part in SoundManifest.parts(SoundManifest.Sounds[name]) do
				expect(fixedPitch(part)).toBe(1)
			end
		end
	end)

	it("whistles for the jelly's whole 1.5 s flight and stops as it lands (#157)", function()
		local whistle = SoundManifest.Sounds.LauncherWhistle
		expect((whistle.maxLength or 0) / fixedPitch(whistle)).toBeCloseTo(1.5, 3)
	end)

	it("has shakoifish-dotcom's Backyard picks, take by take, with the pick on each source line (#181)", function()
		local twist = { 9120225040, 9120224646, 9120224811 }
		expectPicks({
			TrampolineBoing = { { 9113864447, 9113864676, 9113864832 }, { 9118736013, 9118736782, 9118736997 } },
			SprinklerHiss = { { 9114828285 } },
			SprinklerBurst = { { 9120502958, 9120502978 } },
			GnomeLock = { twist, twist, { 9118745995, 9118745348, 9118746214 } },
			GnomeSpray = { { 9119063324, 9119063139, 9119063322 } },
		}, "2026-12-26")
	end)

	it("hisses for the sprinkler's whole warning, from where the take builds up (#102)", function()
		local hiss = SoundManifest.Sounds.SprinklerHiss
		expect(hiss.starts).toEqual({ 1.8 })
		expect((hiss.maxLength or 0) / fixedPitch(hiss)).toBeCloseTo(Config.Sprinkler.WarnSeconds, 3)
	end)

	it("winds the gnome up twice, right up to its spray, while the rubber stretches (#102)", function()
		local parts = SoundManifest.parts(SoundManifest.Sounds.GnomeLock)
		local function longest(part: SoundManifest.Sound): number
			return (part.maxLength or math.huge) / (if part.pitch then part.pitch[1] else 1)
		end
		local second = parts[2].delay or 0
		expect(longest(parts[1])).toBeLessThanOrEqual(second)
		local quiet = Config.GnomeTurret.WarnSeconds - (second + longest(parts[2])) -- s of silence before the spray
		expect(quiet >= 0 and quiet < 0.05).toBe(true)
		expect(longest(parts[3])).toBeCloseTo(Config.GnomeTurret.WarnSeconds, 3)
	end)

	it("plays Vampire Fangs' two notes and Bigger Mag's three clicks rising, one after the other", function()
		for _, name in { "VampireFangsHeal", "BiggerMagReload" } do
			local parts = SoundManifest.parts(SoundManifest.Sounds[name])
			for i = 3, #parts do
				expect(fixedPitch(parts[i])).toBeGreaterThan(fixedPitch(parts[i - 1]))
				expect(parts[i].delay or 0).toBeGreaterThan(parts[i - 1].delay or 0)
			end
		end
	end)

	it("plays CardPlay's slap and pop at the times shakoifish-dotcom gave (#181)", function()
		local parts = SoundManifest.parts(SoundManifest.Sounds.CardPlay)
		expect(parts[2].delay).toBe(0.13)
		expect(parts[3].delay).toBe(0.18)
	end)

	it("has shakoifish-dotcom's Kitchen picks, take by take, with the pick on each source line (#181)", function()
		expectPicks({
			ToasterCoils = { { 9116259834, 9116260150, 9116260154 }, { 9116993621 } },
			ToasterPop = {
				{ 9114497488, 9114497821, 9114497592, 9114497683 },
				{ 9126101846, 9126102076, 9126102242 },
			},
			FridgeFans = {
				{ 9116993085, 9116993235, 9116993445, 9116993437 },
				{ 9114858761, 9114858775, 9114858767 },
			},
			FridgeBlast = {
				{ 9113865022, 9113865387, 9113865463, 9113865125 },
				{ 9125611419, 9125611312, 9125611291 },
			},
			IceBreak = { { 9125610930, 9125611268, 9125610927 } },
		}, "2026-12-26")
	end)

	it("heats the toaster's coils until the toast pops, and hardly longer (#244)", function()
		local hum = SoundManifest.parts(SoundManifest.Sounds.ToasterCoils)[2]
		local pitch, length = hum.pitch or { 1, 1 }, hum.maxLength or math.huge
		expect(length / pitch[2]).toBeGreaterThanOrEqual(Config.Toaster.StandSeconds)
		expect(length / pitch[1]).toBeLessThan(Config.Toaster.StandSeconds + 0.1) -- its loudest part has to meet the pop
	end)

	it("dings a tenth of a second after the toaster's spring", function()
		expect(delays("ToasterPop")).toEqual({ 0, 0.1 })
	end)

	it("runs the fridge's fans for the whole warning, its crackle while feet are frozen (#244)", function()
		for _, part in SoundManifest.parts(SoundManifest.Sounds.FridgeFans) do
			expect((part.maxLength or 0) / fixedPitch(part)).toBeCloseTo(Config.Fridge.WarnSeconds, 3)
		end
		local crackle = SoundManifest.parts(SoundManifest.Sounds.FridgeBlast)[2]
		expect((crackle.maxLength or 0) / fixedPitch(crackle)).toBeCloseTo(Config.Fridge.FreezeSeconds, 3)
	end)

	it("flags a delay on the sound itself, only extra layers can wait", function()
		expect(SoundManifest.check({
			Late = {
				ids = { "rbxassetid://1", "rbxassetid://2", "rbxassetid://3" },
				source = "s",
				volume = 0.5,
				delay = 0.1,
			},
		} :: any)).toEqual({ "Late: only an extra layer can have a delay" })
	end)

	it("flags a real id with no source, a bad id, too few takes and a bad volume", function()
		local problems = SoundManifest.check({
			NoSource = { ids = { "rbxassetid://1", "rbxassetid://2", "rbxassetid://3" }, source = "", volume = 0.5 },
			BadId = { ids = { "http://x", "rbxassetid://2", "rbxassetid://3" }, source = "s", volume = 0.5 },
			OneTake = { ids = { "rbxassetid://1" }, source = "s", volume = 0.5 },
			Loud = { ids = { "rbxassetid://1", "rbxassetid://2", "rbxassetid://3" }, source = "s", volume = 3 },
		} :: any)
		expect(problems).toEqual({
			"BadId: id 1 is not rbxassetid://<number>",
			`Loud: volume must be 0..1`,
			"NoSource: real ids with no source",
			`OneTake: needs at least {SoundManifest.MIN_TAKES} takes`,
		})
	end)

	it("lets a rare sound ship with one take", function()
		expect(SoundManifest.check({
			Reload = { ids = { "rbxassetid://1" }, source = "s", volume = 0.5, rare = true },
		} :: any)).toEqual({})
	end)

	it("needs only one take per extra layer, the first layer keeps the take rule", function()
		expect(SoundManifest.check({
			Bonk = {
				ids = { "rbxassetid://1", "rbxassetid://2", "rbxassetid://3" },
				source = "s",
				volume = 0.5,
				layers = { { ids = { "rbxassetid://4" }, source = "s", volume = 0.4, delay = 0.05 } },
			},
		} :: any)).toEqual({})
	end)

	it("checks every extra layer's ids, source, volume, takes, delay and nesting", function()
		local problems = SoundManifest.check({
			Bonk = {
				ids = { "rbxassetid://1", "rbxassetid://2", "rbxassetid://3" },
				source = "s",
				volume = 0.5,
				layers = {
					{ ids = { "x" }, source = "", volume = 2, delay = -1 },
					{ ids = {}, source = "s", volume = 0.5 },
					{
						ids = { "rbxassetid://5" },
						source = "s",
						volume = 0.5,
						layers = { { ids = { "rbxassetid://6" }, source = "s", volume = 0.5 } },
					},
				} :: { any },
			},
		} :: any)
		expect(problems).toEqual({
			"Bonk layer 2: delay must be 0 or more",
			"Bonk layer 2: id 1 is not rbxassetid://<number>",
			"Bonk layer 2: real ids with no source",
			"Bonk layer 2: volume must be 0..1",
			"Bonk layer 3: needs at least 1 take",
			"Bonk layer 4: a layer can't have layers",
		})
	end)
end)

describe("SoundManifest per-take starts and gains", function()
	local ids = { "rbxassetid://1", "rbxassetid://2", "rbxassetid://3" }

	it("accepts one start and one gain per take", function()
		expect(SoundManifest.check({
			Fine = { ids = ids, source = "s", volume = 0.5, starts = { 0, 0.02, 0.2 }, gains = { 1, 1.4, 3.9 } },
		} :: any)).toEqual({})
	end)

	it("flags a list that misses a take, a negative start and a gain outside 0 to 10", function()
		expect(SoundManifest.check({
			Counts = { ids = ids, source = "s", volume = 0.5, starts = { 0 }, gains = { 1, 1 } },
			Values = { ids = ids, source = "s", volume = 0.5, starts = { 0, -1, 0 }, gains = { 0, 1, 11 } },
		} :: any)).toEqual({
			"Counts: needs one gain per take",
			"Counts: needs one start per take",
			"Values: gain 1 must be above 0 and at most 10",
			"Values: gain 3 must be above 0 and at most 10",
			"Values: start 2 must be 0 or more",
		})
	end)

	it("plays a take from after its silence, for maxLength, at its own level", function()
		local sound = {
			ids = ids,
			source = "s",
			volume = 0.5,
			maxLength = 0.25,
			starts = { 0, 0.02, 0.5 },
			gains = { 1, 2, 4 },
		} :: any
		local region, volume = SoundManifest.playback(sound, 3)
		expect(region).toEqual(NumberRange.new(0.5, 0.75))
		expect(volume).toBe(2)
	end)

	it("plays the whole take at the sound's own volume without them", function()
		local region, volume = SoundManifest.playback({ ids = ids, source = "s", volume = 0.5 } :: any, 2)
		expect(region).toEqual(NumberRange.new(0, SoundManifest.WHOLE_TAKE))
		expect(volume).toBe(0.5)
	end)
end)

describe("SoundManifest.parts", function()
	it("is the sound itself when it has no layers", function()
		local sound = { ids = { "rbxassetid://1" }, source = "s", volume = 0.5 } :: any
		local parts = SoundManifest.parts(sound)
		expect(#parts).toBe(1)
		expect(parts[1]).toBe(sound)
	end)

	it("lists the sound first, then its layers in order", function()
		local a = { ids = { "rbxassetid://2" }, source = "s", volume = 0.5 }
		local b = { ids = { "rbxassetid://3" }, source = "s", volume = 0.5 }
		local sound = { ids = { "rbxassetid://1" }, source = "s", volume = 0.5, layers = { a, b } } :: any
		local parts = SoundManifest.parts(sound)
		expect(#parts).toBe(3)
		expect(parts[1]).toBe(sound)
		expect(parts[2]).toBe(a)
		expect(parts[3]).toBe(b)
	end)
end)

describe("SoundManifest.nextTake", function()
	it("never plays the same take twice in a row", function()
		local bag = SoundManifest.newBag()
		local last = 0
		for _ = 1, 200 do
			local i = SoundManifest.nextTake(bag, 3, Random.new(1))
			expect(i ~= last).toBe(true)
			expect(i >= 1 and i <= 3).toBe(true)
			last = i
		end
	end)

	it("plays every take in each round", function()
		local bag = SoundManifest.newBag()
		local rng = Random.new(7)
		local seen = {}
		for _ = 1, 5 do
			seen[SoundManifest.nextTake(bag, 5, rng)] = true
		end
		for i = 1, 5 do
			expect(seen[i]).toBe(true)
		end
	end)

	it("returns 1 for a single take", function()
		expect(SoundManifest.nextTake(SoundManifest.newBag(), 1, Random.new(1))).toBe(1)
	end)
end)
