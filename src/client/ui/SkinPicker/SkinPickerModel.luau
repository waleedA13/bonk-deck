--!strict
-- Skin picker (#30), pure rules: the skins we list, which ones a player can pick and which one shows as picked.
-- The server owns the truth: Player attributes `OwnedSkins` (ids joined by commas) and `EquippedSkin` (an id).

local SkinPickerModel = {}

export type Skin = {
	id: string, -- the model's name in ReplicatedStorage.Skins
	name: string,
	color: string, -- its tile, burst and backdrop: a UiStyle.Menu.Paint name
	blurb: string, -- one short line for the card beside the character
}

export type State = "Open" | "Locked" | "Soon"

-- The starter first. A skin with no model in the game shows as SOON, so listing one early is safe.
SkinPickerModel.SKINS = table.freeze({
	{ id = "SirYapsalot", name = "SIR YAPSALOT", color = "Pink", blurb = "Never stops talking. Never." },
	{ id = "CapyBaraBa", name = "CAPY BARA-BA", color = "Teal", blurb = "Too chill to lose." },
	{ id = "LilRizzler", name = "LIL RIZZLER", color = "Green", blurb = "Small kid. Big talk." },
	{ id = "Gilt", name = "GILT", color = "Yellow", blurb = "All gold, no guilt." },
	{ id = "Rook", name = "ROOK", color = "Blue", blurb = "Top hat. Straight face." },
	{ id = "Iris", name = "IRIS", color = "Purple", blurb = "Sweet until the draft." },
	{ id = "Forge", name = "FORGE", color = "Orange", blurb = "Runs hot. Always." },
} :: { Skin })

-- The `OwnedSkins` attribute as a set; nil while the server sends none (then every skin in the game counts).
function SkinPickerModel.owned(attribute: unknown): { [string]: boolean }?
	if type(attribute) ~= "string" then
		return nil
	end
	local set = {}
	for _, id in string.split(attribute, ",") do
		id = string.match(id, "^%s*(.-)%s*$") :: string
		if id ~= "" then
			set[id] = true
		end
	end
	return set
end

function SkinPickerModel.state(id: string, hasModel: boolean, owned: { [string]: boolean }?): State
	if not hasModel then
		return "Soon"
	end
	return if owned == nil or owned[id] then "Open" else "Locked"
end

-- The tile that shows as picked: the equipped skin, else the default, else the first open one, else the first.
function SkinPickerModel.chosen(
	equipped: string?,
	default: string?,
	hasModel: (id: string) -> boolean,
	owned: { [string]: boolean }?
): number
	local function openIndex(id: string?): number?
		for i, skin in SkinPickerModel.SKINS do
			if skin.id == id and SkinPickerModel.state(skin.id, hasModel(skin.id), owned) == "Open" then
				return i
			end
		end
		return nil
	end
	local index = openIndex(equipped) or openIndex(default)
	if index then
		return index
	end
	for i, skin in SkinPickerModel.SKINS do
		if SkinPickerModel.state(skin.id, hasModel(skin.id), owned) == "Open" then
			return i
		end
	end
	return 1
end

return SkinPickerModel
