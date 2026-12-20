--!strict
-- Skin picker (#30): which skins are listed, which a player can pick, and which one shows as picked.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local SkinPickerModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.SkinPicker.SkinPickerModel)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local SKINS = SkinPickerModel.SKINS

local function ids(): { string }
	local list = {}
	for _, skin in SKINS do
		table.insert(list, skin.id)
	end
	return list
end

-- Every skin has a model except `missing`.
local function hasModel(missing: string?): (id: string) -> boolean
	return function(id: string): boolean
		return id ~= missing
	end
end

describe("SkinPickerModel", function()
	it("lists our skins only, the three starter characters first, with no own-avatar choice", function()
		expect(ids()).toEqual({ "SirYapsalot", "CapyBaraBa", "LilRizzler", "Gilt", "Rook", "Iris", "Forge" })
		for _, skin in SKINS do
			expect(skin.name).toBe(string.upper(skin.name))
			expect(#skin.blurb > 0).toBe(true)
		end
	end)

	it("reads OwnedSkins as a set, and nil while the server sends none", function()
		expect(SkinPickerModel.owned("SirYapsalot,CapyBaraBa")).toEqual({ SirYapsalot = true, CapyBaraBa = true })
		expect(SkinPickerModel.owned(" Gilt , ,Rook")).toEqual({ Gilt = true, Rook = true })
		expect(SkinPickerModel.owned("")).toEqual({})
		expect(SkinPickerModel.owned(nil)).toBeNil()
		expect(SkinPickerModel.owned(5)).toBeNil()
	end)

	it("opens an owned skin with a model, locks one not owned, and marks one with no model as soon", function()
		local owned = { SirYapsalot = true, Forge = true }
		expect(SkinPickerModel.state("SirYapsalot", true, owned)).toBe("Open")
		expect(SkinPickerModel.state("Gilt", true, owned)).toBe("Locked")
		expect(SkinPickerModel.state("Forge", false, owned)).toBe("Soon")
		-- No OwnedSkins yet (server side not built): every skin in the game counts as owned.
		expect(SkinPickerModel.state("Gilt", true, nil)).toBe("Open")
	end)

	it("picks the equipped skin, else the default, else the first open one", function()
		local all = hasModel()
		expect(SkinPickerModel.chosen("Rook", "SirYapsalot", all, nil)).toBe(5)
		expect(SkinPickerModel.chosen(nil, "CapyBaraBa", all, nil)).toBe(2)
		expect(SkinPickerModel.chosen("Nope", "Nope", all, nil)).toBe(1)
		-- An equipped skin the player doesn't own (or that left the game) falls back.
		expect(SkinPickerModel.chosen("Rook", "SirYapsalot", all, { SirYapsalot = true })).toBe(1)
		expect(SkinPickerModel.chosen("Rook", nil, hasModel("Rook"), nil)).toBe(1)
		expect(SkinPickerModel.chosen(nil, nil, all, { Iris = true })).toBe(6)
	end)

	it("falls back to the first skin when none is open", function()
		expect(SkinPickerModel.chosen(nil, nil, hasModel(), {})).toBe(1)
	end)
end)
