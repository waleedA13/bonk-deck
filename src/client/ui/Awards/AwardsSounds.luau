--!strict
-- Which sounds the awards screen starts (#25), read off AwardsMotion's timeline so a sound stays on its motion when
-- the timing changes. Names only: the takes are SoundManifest entries, and AwardsController plays them. Pure.
-- Spec: tests/unit/client/ui/Awards/AwardsSounds.spec.luau

local AwardsMotion = require(script.Parent.AwardsMotion)

local AwardsSounds = {}

-- Every sound of the screen, to cut when it closes.
AwardsSounds.NAMES = table.freeze({
	"AwardsLand", -- the winner's card slams down
	"AwardsWin", -- the crown lands on their head
	"BigCheese", -- and it is one from the shop (#451)
	"AwardsDeal", -- a card is flicked out
	"AwardsMine", -- the player's own award lands
	"AwardsXp",
	"AwardsLevel",
	"AwardsBrain", -- Brain Cells, and a pack
})

export type Cue = { at: number, name: string }
export type Show = {
	winner: boolean,
	ownCrown: boolean?, -- the winner wears one from the shop
	deals: { number }, -- when each card takes off (AwardsMotion.deals)
	own: number?, -- which of them is the player's
	xp: number,
	levels: number,
	brainCells: number,
	packs: number,
	still: boolean, -- Reduced Motion: only what tells something new
}

-- A show's sounds in the order they are heard.
function AwardsSounds.cues(show: Show): { Cue }
	local cues: { Cue } = {}
	local function add(at: number, name: string)
		table.insert(cues, { at = at, name = name })
	end
	if show.winner then
		add(AwardsMotion.HIT, "AwardsWin")
		if show.ownCrown then
			add(AwardsMotion.HIT, "BigCheese")
		end
	end
	if show.own then
		add(show.deals[show.own] + AwardsMotion.DEAL_SECONDS, "AwardsMine")
	end
	if not show.still then
		add(AwardsMotion.LAND, "AwardsLand")
		for _, start in show.deals do
			add(start, "AwardsDeal")
		end
		if show.xp > 0 then
			add(AwardsMotion.XP, "AwardsXp")
		end
		if show.levels > 0 then
			add(AwardsMotion.LEVEL, "AwardsLevel")
		end
		if show.brainCells > 0 then
			add(AwardsMotion.BRAIN, "AwardsBrain")
		end
		if show.packs > 0 then
			add(AwardsMotion.PACK, "AwardsBrain")
		end
	end
	table.sort(cues, function(a, b)
		return a.at < b.at
	end)
	return cues
end

-- The sounds that start after `from` and up to `to`.
function AwardsSounds.between(cues: { Cue }, from: number, to: number): { string }
	local names: { string } = {}
	for _, cue in cues do
		if cue.at > from and cue.at <= to then
			table.insert(names, cue.name)
		end
	end
	return names
end

return AwardsSounds
