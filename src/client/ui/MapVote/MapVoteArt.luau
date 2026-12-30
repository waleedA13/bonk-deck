--!strict
-- The map vote screen's images (#129), all original Bonk Deck art on the Risotto Games group, with no words drawn in
-- (the game writes them, so they can be translated).

return table.freeze({
	CardFrame = "rbxassetid://89387685091126", -- greyscale lunch tray with a clear window, tinted per map; 1024 x 1024
	VsBurst = "rbxassetid://88103406975506", -- 512 x 512
	NextBanner = "rbxassetid://88579474932449", -- 1024 x 384, drawn with a 6 degree lean
	VoteToken = "rbxassetid://79501854742215", -- 256 x 256
	PackSheet = "rbxassetid://115159368151136", -- the awards' bar sheet (AwardsScreen.Parts.Bar): a pack is its first cell
	-- Each launch map's picture, 1536 x 896. The map Model's own `Icon` attribute wins when it is set (HANDOFF §6), but
	-- only these are drawn ahead of the vote: keep them the same.
	Maps = table.freeze({
		CafeteriaClash = "rbxassetid://83064329579089",
		GrandmasBackyard = "rbxassetid://118580105444242",
		MicrowaveKitchen = "rbxassetid://136471189789046",
	} :: { [string]: string }),
})
