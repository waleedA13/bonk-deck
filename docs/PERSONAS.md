# Player personas

Seven players to design for. Check every issue and PR against them (see [How to use](#how-to-use) below). They're based on the launch plan (vault `Ideas/Bonk Deck Merged Plan.md`, 2026-12-12), not on a played build, so update them after the first playtests and whenever the loop changes.

Two numbers from the plan (they go in `src/shared/Config.luau`) shape most of the friction below:

- **A round lasts up to 60 s, then a 12 s draft.** A player knocked out in the first seconds watches the spectator camera for most of a minute, then has 12 s to read 3 or 4 cards.
- **A match is first to 3 round wins (4 to 6 minutes) with 6 players.** Bots fill empty slots after 30 s in queue, so a quiet server means a 30 s wait and then a lobby that is mostly bots.

---

## 1. `zoey_bloxx2015`: the sound-off tablet kid

- **Player profile:** Under 13 (age 9). iPad 7th gen, touch. Sessions of 15 to 25 minutes. F2P; maybe a 400 Robux gift card on her birthday.
- **Play context:** After school at the kitchen table with the sound off. Plays alone, but joins a classmate when she sees them online.
- **What hooks her:** A rubber chicken flying across the cafeteria and a confetti knockout, which are funny with no audio. Three fat touch buttons (fire, jump, dodge) and aim assist that lets her land a hit. A card with a big icon she can pick without reading, like Moon Shoes.
- **Quit triggers:** A 12 s draft where every card is a line of small text and percentages. A first match of 6-player chaos with no warm-up, where she is knocked out before she finds the fire button. Curses or announcer calls she only notices with sound on. Touch buttons that sit under the HUD or the card icons.
- **Spending and progression:** Free things she can wear: a skin or knockout effect unlocked by levels, something to show her friend. If she spends anything in the week 2 shop, it's one skin she saw someone wear in the lobby.
- **Discovery and sharing:** The home page "Recommended" row and what her classmates play. Never clips; tells friends about "the game where you shoot chickens".
- **Chat:** `how do i play`

## 2. `TTV_bonkgremlin`: the clip farmer

- **Player profile:** Teen (15 to 16). PC with OBS or the Windows Game Bar. Sessions of 1 to 3 hours. Occasional spender (Friday allowance).
- **Play context:** Late evenings and weekends with a 3 to 4 person Discord call. Plays to make TikTok and Shorts clips; a session with nothing funny on camera counts as wasted.
- **What hooks them:** A stacked build the whole lobby laughs at (Triple Jump, Moon Shoes and Zoomies on one player). A Curse landing on the friend who was bragging, with Sauce Trail giving them away. The awards screen calling someone "Card Goblin" on camera.
- **Quit triggers:** Hits that look wrong from the spectator camera or in the recording, so the clip looks laggy even when the shot felt clean. The draft and the awards screen pushing the next funny moment further away. A HUD and card icons that crowd the frame and can't be hidden. Announcer slang that already sounds old, with no Meme Mode toggle to turn it down.
- **Spending and progression:** Anything that makes the clip funnier: knockout effects, weapon skins like the Golden Chicken, card backs. A hide-HUD option and a good spectator camera keep them longer than any skin.
- **Discovery and sharing:** TikTok and Shorts first, then Roblox search. Invites the whole call into a private server. Each posted clip is free acquisition, so this player is the most valuable per hour.
- **Chat (voice):** "Nobody shoot him, I'm recording, curse him again, DO IT AGAIN."

## 3. `xX_Kai_Xx`: the server-hopper on a cracked phone (high churn)

- **Player profile:** Teen (13 to 14). A 4-year-old Android with 3 GB RAM, on mobile data. Sessions of 5 to 10 minutes across many games. Strict F2P, no payment method.
- **Play context:** On the bus and in short breaks. Solo. Decides whether a game is worth it in the first 90 seconds.
- **What hooks him:** Shooting something within seconds of joining, because bots fill the lobby. Aim assist that makes a phone feel fair against PC players. A match short enough to finish before his stop.
- **Quit triggers:** Sitting in a queue for the full 30 s before bots fill it. Frame drops when 6 players' projectiles, card effects and confetti go off together, then a crash to the home page. Bots that stand still or all move the same way, so the server feels empty. A warm-up he can't skip.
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

## 6. `lucas_br2014`: the player who doesn't read English

- **Player profile:** Age 12, Brazil, speaks Portuguese. A mid-range Android (4 GB RAM) on home Wi-Fi, far from the nearest server, so his ping is often 120 to 200 ms. Sessions of 20 to 40 minutes. Mostly F2P, with a small Robux top-up now and then.
- **Play context:** Afternoons, with two school friends in a WhatsApp call. His Roblox is set to Portuguese, so text in labels gets translated automatically, but text inside images and the spoken announcer do not (the announcer has auto-translate off, HANDOFF §7).
- **What hooks him:** A card he understands from its icon and one number, like a shoe with "+50%". A Curse he can see on the Leader (the Sauce Trail) without being told. Hits that feel fair at his ping.
- **Quit triggers:** A 12 s draft where the effect is an English slang sentence. Card and tier names that mean nothing once translated (Mewing Streak, Goated) with no icon or number beside them. A cue that exists only as an announcer line. Words painted into card art, thumbnails or map signs. Translated text that is about a third longer and spills out of buttons and cards. A warm-up that teaches with paragraphs.
- **Spending and progression:** Levels and free skins first. If he spends, it's on a skin his friends recognise. Prices must be plain numbers.
- **Discovery and sharing:** Brazilian Roblox YouTubers and what his friends play. Shares the link in a group chat. A game that works in Portuguese spreads through the whole class.
- **Chat:** `alguem br?`

## 7. `vee_stacks`: the build crafter

- **Player profile:** Older teen (17 to 19). PC, mouse and keyboard. Sessions of 1 to 2 hours, several evenings a week. Moderate spender on things that show mastery, never on power.
- **Play context:** Has played other card shooters and deck games, and came for the draft more than the shooting. Plays with one or two friends, reads update notes, and is the loudest voice in the Discord about balance.
- **What hooks them:** Planning a build over several rounds (Fast Hands, then Rocket Noodles). Reading enemy card icons and drafting the counter. Coming back from last place with 2 picks. Exact numbers to argue about.
- **Quit triggers:** Card text that hides the numbers ("reloads faster"). Rules the game never shows, like stat cards giving half value after the 2nd copy. One build that wins every match. Offers that feel random, so there is nothing to plan. Bots that draft nonsense, so enemy builds aren't worth reading. A 15-card pool solved in two evenings with nothing new the week after. Meme names and announcer slang with no Meme Mode toggle.
- **Spending and progression:** Card backs, animated card art and mastery borders later on. Saved stats per card or build. **Cards are never sold:** a paid card would end the game for this player on the spot.
- **Discovery and sharing:** YouTube and Discord, searching "card shooter". Writes long, specific feedback, brings friends for a private server, and tells everyone when a patch fixes or breaks a card.
- **Chat:** `2nd fast hands is half value, take rocket noodles`

---

## Comparison

| Persona | Device | Main motivation | Biggest churn risk | Best retention lever |
|---|---|---|---|---|
| zoey_bloxx2015 | iPad, touch, sound off | Visual slapstick, easy hits | A draft she can't read in 12 s, chaos with no warm-up | Card icons and one-line effects, the first-match warm-up, visual-only cues |
| TTV_bonkgremlin | PC | Funny clips for TikTok/Shorts | Hits look laggy to spectators and in recordings | Smooth spectator camera, hide-HUD option, big readable knockouts |
| xX_Kai_Xx | Low-end Android | Shooting within seconds | Queue wait, frame drops, lifeless bots | Fast bot fill, a mobile performance budget for projectiles and VFX, aim assist |
| MegsPlaysWithMaya | Laptop + phone | Safe shared laughs with her kid | Toxic chat, slang she dislikes, unclear prices | Private servers, Meme Mode toggle, fixed-price cosmetics |
| BigCheese_Bloxian | PC + phone | Status, wins, rare cosmetics | Over-punished Leader, bot lobbies, exploited hits | Server-side hit and pick checks, saved progress, the win-spread check |
| lucas_br2014 | Mid-range Android, Portuguese, high ping | Playing with friends in his own language | English-only cards, cues and art; text that overflows when translated | Icon and number on every card, text in labels (never in images), a visual cue for every announcer call |
| vee_stacks | PC | Builds, counters and exact numbers | Vague card text, hidden rules, one dominant build, a stale card pool | Exact numbers and caps on cards, visible enemy cards, balance notes, new cards each week |

Three changes help all seven: cut dead time (spectator camera for knocked-out players, fast bot fill, no long screens between rounds), make every card readable at a glance (icon plus one line, visible on enemies), and check every hit and card pick on the server before it counts.

---

## How to use

**Writing an issue:** fill in the **Personas** field of the Task form. Name the personas the work helps, any it could hurt, and the churn risk it touches. "None" is a fine answer for pure tooling, but say why.

**Opening a PR:** fill in the **Personas** section of the PR template the same way, based on what the PR actually does.

**Before calling work done, check:**

- **Kai:** does it still run on a low-end phone? Count parts, projectiles, effects and remotes per second.
- **Zoey:** can you understand it with the sound off and no reading? Do touch controls stay clear of the HUD?
- **Dead time:** does it add waiting, or remove it?
- **Meg:** can a stranger use it to grief, or does it expose kids to chat?
- **BigCheese:** can a client fake it? Does it sell an advantage?
- **Lucas:** does it work without reading English? Text sits in labels (not inside images) with room for strings about a third longer, and every cue has an icon, a number or an effect, not only a spoken or written English line.
- **Vee:** does the card or rule say exactly what it does (numbers, caps, limits), and does it leave a real choice to make?

If a change helps one persona at another's cost, say so in the issue or PR instead of picking one quietly.
