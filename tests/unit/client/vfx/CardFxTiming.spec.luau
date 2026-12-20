--!strict
-- The card effects' data (#138): every layer must be drawable by CardActiveLook and stay inside the design's limits.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local vfx = StarterPlayer.StarterPlayerScripts.Client.vfx
local CardActiveLook = require(vfx.CardActiveLook)
local CardFxModel = require(vfx.CardFxModel)
local CardFxTiming = require(vfx.CardFxTiming)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local SOCKETS = {
	screen_centre = true,
	gun_muzzle = true,
	gun_body = true,
	off_hand = true,
	wrist = true,
	hit_point = true,
	floor_ahead = true,
	health_bar = true,
}
local EASINGS = { linear = true, quad_in = true, quad_out = true, sine_in_out = true, back_out = true }

describe("CardFxTiming", function()
	it("has the play moment and an effect for every active card", function()
		expect(CardFxTiming.effects.PlayCard).never.toBe(nil)
		for cardId in CardFxModel.ACTIVE do
			expect(CardFxTiming.effects[cardId]).never.toBe(nil)
		end
	end)

	it("uses only known textures, sockets, clocks and easings, under a second", function()
		for _, layers in CardFxTiming.effects do
			for _, layer in layers do
				expect(CardFxTiming.textures[layer.tex]).never.toBe(nil)
				expect(CardActiveLook.Images[layer.tex]).never.toBe(nil)
				expect(SOCKETS[layer.a]).toBe(true)
				expect(layer.b == nil or SOCKETS[layer.b] == true).toBe(true)
				expect(EASINGS[layer.ease]).toBe(true)
				expect(layer.f0 <= layer.f1).toBe(true)
				expect(layer.f1 < 60).toBe(true)
				expect(layer.own or layer.other).toBe(true)
				if layer.b then
					expect(layer.line == "travel" or layer.line == "stretch").toBe(true)
				end
				if layer.line == "stretch" then
					expect(#layer.span).toBe(4)
				end
			end
		end
	end)

	it("draws every layer inside its life with a real size and an opacity from 0 to 1", function()
		for _, layers in CardFxTiming.effects do
			for _, layer in layers do
				for _, frame in { layer.f0, (layer.f0 + layer.f1) / 2, layer.f1 } do
					local s = CardFxModel.sprite(layer, frame) :: CardFxModel.Sprite
					expect(s).never.toBe(nil)
					expect(s.w > 0 and s.h > 0).toBe(true)
					expect(s.alpha >= 0 and s.alpha <= 1).toBe(true)
				end
			end
		end
	end)

	it("covers the screen only for Extra Crispy's two-frame impact", function()
		for name, layers in CardFxTiming.effects do
			for _, layer in layers do
				if layer.full then
					expect(name).toBe("ExtraCrispy")
					expect(layer.f1 - layer.f0 <= 1).toBe(true)
					expect(layer.other).toBe(false)
				end
			end
		end
	end)

	it("never tints with a reserved HUD, danger or curse colour", function()
		local reserved = { FFDC5A = true, FF5532 = true, ["8BE33B"] = true } -- UiStyle's Action, Danger and Curse
		for _, layers in CardFxTiming.effects do
			for _, layer in layers do
				expect(reserved[layer.tint:upper()]).toBe(nil)
			end
		end
	end)
end)
