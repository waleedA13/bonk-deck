# Player personas

Seven players to design for. Check every issue and PR against them (see [How to use](#how-to-use) and [Before calling work done](#before-calling-work-done) below). They're based on the launch plan (vault `Ideas/Bonk Deck Merged Plan.md`, 2026-12-12), not on a played build, so update them after the first playtests and whenever the loop changes. The vault note `Design/Bonk Deck Player Personas.md` records why there are seven and who was left out.

Two numbers from the plan (they go in `src/shared/Config.luau`) shape most of the friction below:

- **A round lasts up to 60 s, then a 12 s draft.** A player knocked out in the first seconds watches the spectator camera for most of a minute (about 10 s once only bots are left, #332), then has 12 s to read 3 or 4 cards.
- **A match is first to 3 round wins (4 to 6 minutes) with 6 players.** Bots fill empty slots after 5 s in queue (#330; 30 s before), so a quiet server means a short wait and then a lobby that is mostly bots. In a player's first match the bots react slower and aim wider at them, and at nobody else (#332).

---

## 1. `zoey_bloxx2015`: the sound-off tablet kid

- **Player profile:** Under 13 (age 9). iPad 7th gen, touch. Sessions of 15 to 25 minutes. F2P; maybe a 400 Robux gift card on her birthday.
- **Play context:** After school at the kitchen table with the sound off. Plays alone, but joins a classmate when she sees them online.
- **What hooks her:** A rubber chicken flying across the cafeteria and a confetti knockout, which are funny with no audio. Three fat touch buttons (fire, jump, dodge) and aim assist that lets her land a hit. A card with a big icon she can pick without reading, like Moon Shoes.
- **Quit triggers:** A 12 s draft where every card is a line of small text and percentages. A first match of 6-player chaos with no warm-up, where she is knocked out before she finds the fire button. Curses or round calls she only notices with sound on. Touch buttons that sit under the HUD or the card icons.
- **Spending and progression:** Free things she can wear: a skin or knockout effect unlocked by levels, something to show her friend. If she spends anything in the week 2 shop, it's one skin she saw someone wear in the lobby.
- **Discovery and sharing:** The home page "Recommended" row and what her classmates play. Never clips; tells friends about "the game where you shoot chickens".
- **Chat:** `how do i play`

## 2. `TTV_bonkgremlin`: the clip farmer

- **Player profile:** Teen (15 to 16). PC with OBS or the Windows Game Bar. Sessions of 1 to 3 hours. Occasional spender (Friday allowance).
- **Play context:** Late evenings and weekends with a 3 to 4 person Discord call. Plays to make TikTok and Shorts clips; a session with nothing funny on camera counts as wasted.
- **What hooks them:** A stacked build the whole lobby laughs at (Triple Jump, Moon Shoes and Zoomies on one player). A Curse landing on the friend who was bragging, with Sauce Trail giving them away. The awards screen calling someone "Card Goblin" on camera.
- **Quit triggers:** Hits that look wrong from the spectator camera or in the recording, so the clip looks laggy even when the shot felt clean. The draft and the awards screen pushing the next funny moment further away. A HUD and card icons that crowd the frame and can't be hidden. Pop-up slang that already sounds old, with no Meme Mode toggle to turn it down.
- **Spending and progression:** Anything that makes the clip funnier: knockout effects, weapon skins like the Golden Chicken, card backs. A hide-HUD option and a good spectator camera keep them longer than any skin.
- **Discovery and sharing:** TikTok and Shorts first, then Roblox search. Invites the whole call into a private server. Each posted clip is free acquisition, so this player is the most valuable per hour.
- **Chat (voice):** "Nobody shoot him, I'm recording, curse him again, DO IT AGAIN."

## 3. `xX_Kai_Xx`: the server-hopper on a cracked phone (high churn)

- **Player profile:** Teen (13 to 14). A 4-year-old Android with 3 GB RAM, on mobile data. Sessions of 5 to 10 minutes across many games. Strict F2P, no payment method.
- **Play context:** On the bus and in short breaks. Solo. Decides whether a game is worth it in the first 90 seconds.
- **What hooks him:** Shooting something within seconds of joining, because bots fill the lobby. Aim assist that makes a phone feel fair against PC players. A match short enough to finish before his stop.
- **Quit triggers:** Sitting in a queue: 5 s before bots fill it (#330), then the 10 s countdown. Frame drops when 6 players' projectiles, card effects and confetti go off together, then a crash to the home page. Bots that stand still or all move the same way, so the server feels empty. A warm-up he can't skip.
- **Spending and progression:** Won't spend. XP, Brain Cells and a visible level might bring him back. He still matters: he fills lobbies with humans, and a human lobby is what keeps the other six.
- **Discovery and sharing:** "Popular" and "Up and coming", picked by thumbnail and player count. Doesn't share.
- **Chat:** `dead game` (right before leaving)

## 4. `MegsPlaysWithMaya`: the parent who plays with her kid

- **Player profile:** 18+ (mid-30s). Laptop and phone. Sessions of 30 to 45 minutes. Impulse cosmetic buyer: 100 to 300 Robux on something her kid finds funny.
- **Play context:** Weekend afternoons in the same room as her 10-year-old. Picked this game because the weapons are foam, rubber and food, knockouts are confetti, and there is no blood.
- **What hooks her:** Matches short enough for "one more, then dinner". Both of them laughing at the same knockout. The kid beating her because last place got to pick 2 cards.
- **Quit triggers:** Toxic chat or strangers adding her kid. Voice lines or card names she doesn't want her kid repeating, with no Meme Mode toggle. Anything that lets one player single out her kid round after round (Curses only hit the Leader, keep it that way). Unclear prices, or anything that looks like a loot box.
- **Spending and progression:** A private server, so she controls who plays with her kid. Matching skins for two. A shop with fixed prices that says exactly what she gets.
- **Discovery and sharing:** Her kid picks the game; she lets it stay because it looks safe. Mentions it to other parents, never clips.
- **Chat:** `gg maya you got me again lol`

## 5. `BigCheese_Bloxian`: the leaderboard whale

- **Player profile:** Teen (16 to 17). PC at home, phone at school. Sessions of 2+ hours, daily. Heavy spender: a parent's card, 1,000 to 5,000 Robux a month on a game he likes.
- **Play context:** After homework, in public servers. Wants to be the best player in the room and own the rarest cosmetic.
- **What hooks him:** Winning a full lobby 3 rounds to 0 and taking the MVP award. Reading enemy card icons and drafting the counter. A skin or knockout effect that free players don't have yet.
- **Quit triggers:** Winning that feels like a penalty: two Curses on the Leader plus extra picks for the bottom 3, every round. Lobbies that are mostly bots, so a win counts for nothing. Exploiters landing hits they never made, or picking cards they weren't offered. Wins and levels that don't save. No ranked mode to climb (not planned until about 5K average CCU).
- **Spending and progression:** Weapon skins, knockout effects and card backs from the week 2 shop, later a season pass with visible tiers. **Never sell power:** no paid cards, stats or early characters. He'd buy them, but the other six personas would leave and his lobbies would empty.
- **Discovery and sharing:** Roblox YouTubers, groups, "Up and coming". Invites friends to beat them. Clips his wins.
- **Chat:** `ez 3-0 who wants a rematch`

## 6. `lucas_br2014`: the kid who plays in Portuguese

- **Player profile:** Under 13 (age 12). Lives in Brazil and plays in Portuguese. A mid-range phone, touch. He plays far from the server, so 150 ms of ping is a normal match for him.
- **Play context:** Roblox translates the text in labels into Portuguese for him. It leaves words inside images alone. Slang card and tier names like Mewing Streak or Goated mean nothing once translated.
- **What hooks him:** A card he can pick from its icon and number inside the 12 s draft: a speed icon and +20% tell him what Zoomies does. Weapons he can tell apart by shape and colour. A skin picker and settings he works by tapping portraits and icons. A warm-up that teaches by doing.
- **Quit triggers:** English words inside card art, map signs or thumbnails, which stay English. Translated text that runs about a third longer than the English and gets cut off in its label. A pop-up, a Curse or a round rule (the storm, a round with no winner, the tie rule) with no icon or number behind it. Hits that feel unfair at his ping. Award names that are slang jokes with no icon or stat beside them.
- **Spending and progression:** A level number and cosmetics he can see. In the week 2 shop, a fixed price next to a picture of the item tells him what he gets.
- **Discovery and sharing:** Picks a game by its icon and thumbnails, so those have to work without English. He reads the description in translation, so it stays plain text.
- **Chat:** `alguem fala portugues?`

## 7. `vee_stacks`: the drafter who reads every card

- **Player profile:** Older teen (17 to 19). PC. Came for the draft and finds the memes cringe.
- **Play context:** Searched for a card shooter and found the genre in the store title. Plays to stack a build over a match and to counter the builds on other players. When knocked out, watches the winning build through the spectator camera.
- **What hooks them:** Exact values on every card (Mewing Streak: +5% damage per 3 s, max 30%, lost when hit). Enemy card icons that stay distinct at small size, so they can read a build and draft against it. Draft rules that are the same every match: 3 offers, 4 for the three knocked out first, 2 picks for last place. An equal start with the whole card pool open to everyone. Plain tier names with Meme Mode off.
- **Quit triggers:** A rule the card doesn't show: stat cards drop to half value after the 2nd copy, and the last noodle in the Pool Noodle Sniper's magazine does 2x. Offers that feel random, or three cards with one obvious pick. One build that wins every match. Bots that draft at random, so reading an enemy build tells them nothing. Card text that differs from what the card does. Balance changes nobody writes down. A warm-up they can't skip. A card for sale.
- **Spending and progression:** Levels and stats that save. Cosmetics only: once a card is sold, the equal start they came for is gone.
- **Discovery and sharing:** Roblox search for "card shooter". They stay if the description says the game has a draft and that cards are never sold.
- **Chat:** `does a 3rd zoomies still give +20% or is it halved`

---

## Comparison

| Persona | Device | Main motivation | Biggest churn risk | Best retention lever |
|---|---|---|---|---|
| zoey_bloxx2015 | iPad, touch, sound off | Visual slapstick, easy hits | A draft she can't read in 12 s, chaos with no warm-up | Card icons and one-line effects, the first-match warm-up, visual-only cues |
| TTV_bonkgremlin | PC | Funny clips for TikTok/Shorts | Hits look laggy to spectators and in recordings | Smooth spectator camera, hide-HUD option, big readable knockouts |
| xX_Kai_Xx | Low-end Android | Shooting within seconds | Queue wait, frame drops, lifeless bots | Fast bot fill, a mobile performance budget for projectiles and VFX, aim assist |
| MegsPlaysWithMaya | Laptop + phone | Safe shared laughs with her kid | Toxic chat, slang she dislikes, unclear prices | Private servers, Meme Mode toggle, fixed-price cosmetics |
| BigCheese_Bloxian | PC + phone | Status, wins, rare cosmetics | Over-punished Leader, bot lobbies, exploited hits | Server-side hit and pick checks, saved progress, the win-spread check |
| lucas_br2014 | Mid-range phone, touch, high ping | Playing without reading English | English inside images, cut-off translated text | Icon and number first on every card and cue, labels with room for longer text, hits that hold up at 150 ms |
| vee_stacks | PC | The draft: building a stack and countering others | Hidden rules, offers with no real choice, random bot drafts | Exact values on every card, distinct enemy card icons, written balance changes, Meme Mode off |

Three changes help all seven: cut dead time (spectator camera for knocked-out players, fast bot fill, no long screens between rounds), make every card readable at a glance (icon, number and one line, visible on enemies), and check every hit and card pick on the server before it counts.

---

## How to use

**Writing an issue:** fill in the **Personas** field of the Task form. Name the personas the work helps, any it could hurt, and the churn risk it touches. "None" is a fine answer for pure tooling, but say why.

**Opening a PR:** fill in the **Personas** section of the PR template the same way, based on what the PR actually does.

**Before calling work done:** run the seven checks in the next section and put the evidence in the PR.

---

## Before calling work done

One pass per persona. Answer each question for the thing under review, with a capture or a number as evidence. "Not affected" is an answer when you say why.

- **Zoey:** can she understand it with no sound and no reading? Attach a muted phone-emulator capture with the touch controls clear of the HUD.
- **TTV:** does it look clean and funny in a 10 second clip? Attach a 10 s PC recording, from the spectator camera too if the change touches hits.
- **Kai:** does it run on a low-end phone, and is he shooting within seconds? Give the count of parts, projectiles, effects and remotes per second, and the seconds of waiting it adds or removes.
- **Meg:** is it safe, and are prices clear? Show that a stranger can't use it to grief or to reach a kid through chat, and attach a capture of any price.
- **BigCheese:** can a client fake it, and does it sell power? Name the server check and the test that covers it, and list what Robux buys.
- **Lucas:** does it work without reading English? Attach a capture where icons and numbers carry the meaning, with no words inside images and room for text a third longer. For hits, give the result at 150 ms of ping.
- **Vee:** does it say exactly what it does, and is there a real choice? Quote the card or rule text next to its value in the config.

If a change helps one persona at another's cost, say so out loud in the issue or PR instead of picking one quietly.
