--!strict
-- Everyone else's gun (#28): which shots get a voice, and the way from the shooter's spot to the speakers.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local Workspace = game:GetService("Workspace")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Client = StarterPlayer.StarterPlayerScripts.Client
local HitFeel = require(Client.vfx.HitFeel)
local OtherGuns = require(Client.sfx.OtherGuns)
local Sfx = require(Client.sfx.Sfx)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local beforeEach = JestGlobals.beforeEach
local afterEach = JestGlobals.afterEach

describe("OtherGuns.pick", function()
	local function voice(freeAt: number, distance: number): OtherGuns.Heard
		return { freeAt = freeAt, distance = distance }
	end

	it("takes the voice that has been free the longest, so the takes go round", function()
		expect(OtherGuns.pick({ voice(4, 10), voice(2, 10), voice(3, 10) }, 50, 5)).toBe(2)
		expect(OtherGuns.pick({ voice(9, 90), voice(5, 10) }, 50, 5)).toBe(2) -- free from that moment on
	end)

	it("gives a near shot the farthest one's voice when all are busy, and drops a far one", function()
		local busy = { voice(9, 40), voice(9, 90), voice(9, 60) }
		expect(OtherGuns.pick(busy, 50, 5)).toBe(2)
		expect(OtherGuns.pick(busy, 90, 5)).toBeNil()
		expect(OtherGuns.pick(busy, 120, 5)).toBeNil()
	end)
end)

describe("OtherGuns", function()
	local oldCamera = Workspace.CurrentCamera
	local camera: Camera

	beforeEach(function()
		camera = Instance.new("Camera")
		camera.Parent = Workspace
		Workspace.CurrentCamera = camera
		OtherGuns.start()
	end)

	afterEach(function()
		OtherGuns.stop()
		Sfx.stop()
		Workspace.CurrentCamera = oldCamera
		camera:Destroy()
	end)

	local function emitters(): { AudioEmitter }
		local found = {}
		for _, item in Workspace.Terrain:GetDescendants() do
			if item:IsA("AudioEmitter") then
				table.insert(found, item)
			end
		end
		return found
	end

	local function sounding(emitter: AudioEmitter): { string }
		local names = {}
		for _, player in emitter:GetChildren() do
			if player:IsA("AudioPlayer") and player.IsPlaying then
				table.insert(names, player.Name)
			end
		end
		return names
	end

	it("plays the gun where it was fired, and only that gun", function()
		local at = Vector3.new(30, 5, -12)
		OtherGuns.play("PistolFire", at)
		local heard = 0
		for _, emitter in emitters() do
			local names = sounding(emitter)
			if #names > 0 then
				heard += 1
				expect(names).toEqual({ "PistolFire" })
				expect(((emitter.Parent :: Attachment).WorldPosition - at).Magnitude).toBeLessThan(0.01)
			end
		end
		expect(heard).toBe(1)
	end)

	it("never sounds more than its voices, whatever six players fire", function()
		for i = 1, 20 do
			OtherGuns.play("ChickenFire", Vector3.new(i, 0, 0))
		end
		local heard = 0
		for _, emitter in emitters() do
			heard += if #sounding(emitter) > 0 then 1 else 0
		end
		expect(#emitters()).toBe(OtherGuns.VOICES)
		expect(heard).toBe(OtherGuns.VOICES)
	end)

	it("is ready for every gun with a shot sound, one take of each layer in every voice", function()
		expect(#emitters()).toBe(OtherGuns.VOICES)
		for _, emitter in emitters() do
			for _, name in HitFeel.FIRE_SOUND do
				expect(emitter:FindFirstChild(name)).never.toBeNil()
			end
		end
	end)

	it("is heard from the camera, through the Sfx fader only, and quieter with distance", function()
		local listener = camera:FindFirstChildOfClass("AudioListener") :: AudioListener
		local out = listener:FindFirstChildOfClass("Wire") :: Wire
		expect(out.SourceInstance).toBe(listener)
		expect(out.TargetInstance).toBe(Sfx.bus("Sfx"))
		for _, emitter in emitters() do
			expect(emitter.AudioInteractionGroup).toBe(listener.AudioInteractionGroup) -- or it isn't heard at all
			expect(emitter.AudioInteractionGroup).never.toBe("") -- the engine's own listener stays out of it
			local curve = emitter:GetDistanceAttenuation()
			local last = 1.01
			for _, studs in { 15, 50, 110, 200 } do
				expect(curve[studs]).toBeLessThan(last)
				last = curve[studs]
			end
			expect(last).toBeGreaterThan(0) -- a fight across the map can still be heard
		end
	end)

	it("leaves nothing behind", function()
		OtherGuns.stop()
		expect(emitters()).toEqual({})
		expect(camera:GetChildren()).toEqual({})
		OtherGuns.play("PistolFire", Vector3.zero) -- after the end: nothing, and no error
	end)
end)
