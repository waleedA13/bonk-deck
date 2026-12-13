# HANDOFF: read this before starting any work

This is the shared source of truth for **everyone and everything working on this repo**: teammates and any tools or agents acting for them. Read it at the start of every session, follow it, and update it in the same PR as your change.

**Game:** BONK DECK, a 6-player card shooter (store title `BONK DECK [Card Shooter]`). Plan: vault `Ideas/Bonk Deck Merged Plan.md`.
**Last updated:** 2026-12-13 · **Current phase:** Week 0 (repo setup) → launch week (Mon 14 to Sun 20 Dec 2026)

---

## 1. Hard rules (never break these)

1. **Never push code or config to `main`.** Every change to `src/`, `tests/`, `tools/`, config files (rule 12) or Studio assets goes through a branch and a pull request. **Docs-only edits may go straight to `main`:** `HANDOFF.md`, `AGENTS.md`, `CLAUDE.md`, `README.md` and `docs/`, when the commit touches nothing else. Pull first (`git pull --ff-only`), keep the commit small, title it `docs: ...` (or `[I-<n>] docs: ...` if it belongs to an issue), and say what changed in Discord if it affects how others work. Changes to §1 or §2 still need the owner's OK (§8).
2. **Review your own PR with agents, then merge it yourself.** Nobody waits for a teammate's approval. Before merging: run `code-review` on the PR diff in a fresh agent or subagent (one that didn't write the change), plus every specialist review that fits (AGENTS.md, "Reviewing your own PR"). Fix every real finding and re-run until it's clean, then post a PR comment with what the reviews found, what you fixed, what you skipped and why, and what you checked by hand in Studio. Merge once that's done and **CI is green**, with a regular merge commit. Until CI exists, the clean agent review plus the local checks (AGENTS.md) are the gate. Agents merge only after their person says to merge that PR. Docs-only commits pushed straight to `main` (rule 1) have no PR and skip this. One exception stays: changes to §1 or §2 also need the owner's OK (§8).
3. **Claim before you start** (§4). Don't start work that someone else has claimed.
4. **One task = one branch = one PR.** Keep PRs small (under ~400 changed lines).
5. **Stay inside your role's files** (§2). If you need to change a file in someone else's area, ask in Discord first, or keep that change in its own small PR and tell them in Discord before you merge it (no need to wait for a reply).
6. **Edit scripts in VS Code only.** Rojo overwrites any script edited in Studio.
7. **Never commit secrets** (API keys, cookies, `.env`). Local keys go in `.env`, which is ignored.
8. **Original or licensed assets only.** No copyrighted songs or clips, no real people's faces or names, no brand logos, no existing meme characters. Licensed third-party material lives in `third_party/` with its source and terms listed.
9. **The server validates everything the client sends.** Never trust RemoteEvent arguments: hits, card picks and purchases are all checked on the server.
10. **No AI visible to players.** Tool names are fine in the repo, docs and settings. Nothing a player can see mentions AI (title, description, store page, thumbnails, in-game text, credits, badge and pass names, announcer lines, watermarks or generator artifacts in art). Check on the day 5 freeze and before every update goes live.
11. **Never ship with save bugs.** A known data loss or duplication bug blocks any publish.
12. **Don't change project-wide config** (`default.project.json`, `rokit.toml`, `wally.toml`, `selene.toml`, `stylua.toml`, `.github/`, `.claude/`) without saying so in the PR title, for example `[I-<n>] chore(config): add Jest`.
13. **Pull both repos before you start and before you push.** In this repo, branch from an up-to-date `main` (`git pull --ff-only`), and before every push merge the branch your PR targets (`git fetch origin`, then `git merge origin/main`). Merge, never rebase or force-push. In the vault, `git pull --rebase` its `main`.

---

## 2. Who owns what

| Area | Owner / lead | Notes |
|---|---|---|
| GitHub repo, settings, secrets | **waleedA13** (owner, Admin) | Everyone else has Write |
| Roblox Group **Risotto Games** (ID `237084865`), `BONK DECK Test` / `BONK DECK Live` experiences (ids below) | **waleedA13** | Developers edit Test only. Only the owner publishes to Live. |
| Discord, socials, ads, payouts | **waleedA13** | |
| Code: `src/` | Split by role (below), claimed per task (§4) | |
| Team notes: Obsidian vault [waleedA13/rmp-vault](https://github.com/waleedA13/rmp-vault) | Everyone | Bonk Deck notes live in `Ideas/` for now. Official state stays in this repo. |

| Experience | Universe ID | Start place ID | Team Create | Developer role |
|---|---|---|---|---|
| `BONK DECK Test` | `10786303950` | `101870048148986` | On | Edit experience (Playtest and Manage webhooks come with it) |
| `BONK DECK Live` | `10786307630` | `73151685891485` | Off | No permissions |

### Roles

| | **Programmer: hatimthegoat-ui** (`role: programmer`) | **Feel / front end: shakoifish-dotcom** (`role: feel`) | **World / art: waleedA13** (`role: world & art`) |
|---|---|---|---|
| **Owns** | Server and shared gameplay scripts: weapons and hit validation, card engine and modifier stack, rounds, draft, Leader and Curses, bots, data saving (ProfileStore), the shared remotes module, shop backend and receipts (week 2), anti-cheat stats, analytics, bug fixing | UI (HUD, draft screen, spectator camera, settings, Meme Mode toggle, awards screen, shop in week 2), VFX, animations, hit feedback (hit-stop, squash, sounds), mobile layout and aim-assist tuning, first-match warm-up, the 3 character skins, announcer lines, music and ambience | Cafeteria Clash map and its interactive props, weapon models, card art icons, cosmetic shop items, store icon, thumbnails, trailer |
| **Code** | `src/server/`, server-side logic in `src/shared/` (Types, Remotes, card engine) | `src/client/` UI, VFX and animation modules, UI style config in `src/shared/` | Card config entries in `src/shared/Cards/` (day 2), CollectionService tags in the map |
| **Why together** | Bugs are mostly in code, so the person who wrote the code fixes them | A hit needs an animation, an effect and a UI pop to land together | Models go straight into the map, and one person keeps the art style consistent |
| **Main tools** | Claude Ultra: Claude Code with the Studio MCP, Jest tests | Claude Code with the house UI kit, `folk-stud-ui`, `lihfolk-vfx`, `lihfolk-stud-voxel` for skins, `lihfolk-sfx` for audio | Claude Max: Claude Code with `roblox-map-builder` and `lihfolk-stud-voxel` (weapons, props); ChatGPT image generation for style board, card art, icon and thumbnails (cleaned up by hand) |
| **Reviews** | Own PRs, reviewed with agents (rule 2) | Own PRs, reviewed with agents (rule 2) | Own PRs, reviewed with agents (rule 2) |

**Contracts between roles**
- **Programmer and feel:** the programmer owns the server and the shared modules; feel owns client scripts for UI, VFX and animation. They meet at the shared remotes module and `src/shared/Types.luau`: the server fires an event ("hit landed", "card picked", "round ended"), the client decides how it looks and sounds. Changes to the remotes module go through their own PR, and the programmer posts the change in Discord before merging so feel can adapt.
- **Feel and world / art:** one shared style sheet (colors, outline thickness, font, rarity colors Mid gray to Brainrot rainbow). Card frames come from feel, card art from world / art.
- **World / art and programmer:** the map follows a spawn and cover checklist (6 spawns, bot navigation paths, storm center points, kill floor). World / art tags parts with CollectionService tags that the programmer's scripts read, so nobody edits the other's files.
- **The programmer is the bottleneck.** Cards and weapons are config, so feel and world / art add cards, stats and cosmetics by editing data, not code. If day 3 slips, bots move to week 2 first.

---

## 3. Current state

### Done
- [x] Research and plan (vault): `Ideas/Card Shooter Brainrot Research.md`, `Ideas/Bonk Deck GDD.md`, `Ideas/Bonk Deck Merged Plan.md` (reviewed by shakoifish-dotcom, fixes applied 2026-12-12).
- [x] Name chosen: BONK DECK (2026-12-12), store title `BONK DECK [Card Shooter]`, bracket update tags in front for each update.
- [x] Repo scaffold: `CLAUDE.md` (`@AGENTS.md`), `AGENTS.md` with the full Ragdoll Meme Party skill, plugin and MCP list, this file, the Obsidian hook (`tools/agent/check-obsidian.sh`, `.claude/settings.json`), `.gitignore`.

- [x] Launch-week issues #1 to #29 created in the milestone "Launch week (14 to 20 Dec)", same label scheme as ragdoll-meme-party plus `role: programmer`, `role: feel`, `role: world & art`, and `Order 7`. Start with the Order 1 issues: #1, #2, #3.
- [x] Test and Live experiences (#1, 2026-12-12): both private, owned by Risotto Games, ids in §2. hatimthegoat-ui (Roblox `hatim7676`) and shakoifish-dotcom (`Lazerthenazzer`) are in the group's **Developer** role, which has Edit on Test only. Live is R15 Only (Avatar Settings), genre Shooter / Deathmatch Shooter (locked until 11 Jan 2027), and has a placeholder description that #27 replaces. Live's content questionnaire is sent: Roblox rating **Mild**, descriptor Violence (Repeated/Mild), so Kids & Select stay open; IARC ratings pending (preview: ESRB E10+, PEGI 7, USK 6+).
- [x] Art style sheet (#3, agreed by shakoifish-dotcom 2026-12-13 on PR #31): vault `Design/Bonk Deck Art Direction.md`, section "Chosen". A mix: option C's comic look for characters, weapons and props (flat colours, outline shells on characters only) with option A's card and HUD layout and palette. #6, #7, #8, #9, #17 and #20 follow it.
- [x] Agent self-review (#33, 2026-12-13): each person reviews their own PRs with agents and merges them; no teammate approval. Rule in §1 rule 2 and AGENTS.md "Reviewing your own PR"; every open issue's Agent prompt follows it.
- [x] Toolchain, CI and remotes stubs (#2, 2026-12-13): Rojo, Rokit, Wally, Jest (jest-roblox), StyLua, Selene, luau-lsp, Gitleaks and the backdoor scan copied from ragdoll-meme-party; CI (`static`, `security`, `test`), the Task issue form with the BONK DECK role labels and the PR template. `src/` skeleton from §5 with `Remotes.luau` (Fire, HitLanded, Knockout, RoundState, StormUpdate, LeaderChanged, DraftOffers, PickCard, CardPicked), stub payload types in `Types.luau` and the plan's round and draft numbers in `Config.luau`, all with specs. Feel can mock the events now; #4, #13 and #16 firm up the payloads.
- [x] Docs copied from ragdoll-meme-party and adapted (#2, 2026-12-13): `docs/ONBOARDING.md`, `docs/ISSUES.md`, `docs/CI.md` and `docs/PERSONAS.md` (the same five players, rewritten for the card shooter). Links to setup files that only exist in ragdoll-meme-party (`docs/AGENT-SETUP.md`, `tools/agent/check-onboarding.sh`, `/onboard`) point at that repo.
- [x] Personas brought to seven (2026-12-13): `docs/PERSONAS.md` adds `lucas_br2014` (age 12, Brazil, plays in Portuguese on high ping) and `vee_stacks` (17 to 19, PC, came for the draft), both in the Comparison table, plus the "Before calling work done" section every open issue points at: one check per persona, answered in the PR with a capture or a number. Why these two: vault `Design/Bonk Deck Player Personas.md`. `docs/ISSUES.md` prompt templates and `docs/ONBOARDING.md` follow.
- [x] Cafeteria Clash graybox built (#6, 2026-12-12; a real 2-client session is still open, see Known issues): in `BONK DECK Test` (place version 9) at `Workspace.CafeteriaClash`, 144 x 112 studs, kitchen behind a full-height serving counter, open middle framed by 4 pillars with one salad bar as full-height cover beside the main storm point, lunch tables (low cover) and full-height cover on both halves. Tags in §6. Checked in Studio: no spawn sees another, no straight sightline over 100 studs (the corner-to-corner diagonals across the middle are 131 to 141, in mirrored pairs), no gap under 4 studs between cover, 1-player walk clean, Galaxy A06 and iPhone 17 Pro captures read clearly. Notes and captures: vault `Design/Bonk Deck Cafeteria Clash Graybox.md`. Unblocks #13 (storm, kill floor), #22 (bot nodes) and #20 (final art).
- [x] Chicken Blaster and server-checked hits (#4, PR #43, 2026-12-13): `Fire` has its server handler in `src/server/Combat/CombatService.luau` (request limit, payload shape and values, alive, shot id, live shot cap, muzzle near the server's position history and not through a wall, reload, fire rate). The server simulates every accepted shot itself (`ProjectileSim`, walls by world cast, players rewound to where the shooter saw them) and fires `HitLanded` and `Knockout`; the client never claims a hit. Other clients draw shots from the new `ShotFired` event. Ammo is published as Player attributes `Ammo`, `MagSize` and `ReloadEndsAt` (server time, 0 when not reloading). Weapon numbers are in `src/shared/Weapons/WeaponConfig.luau` (all placeholders, see Known issues), read through `WeaponStats.get` (#5 wraps it). Client: `src/client/Weapons/` (Input Action System `Combat.Fire` on left mouse and the right trigger, client-side pacing, a plain yellow ball as the placeholder shot). Checked in a local Studio copy (not the Team Create place): see Known issues for what the numbers do and don't show.
- [x] Announcer lines, music and ambience (#11, 2026-12-12): 14 original lines (vault `Design/Bonk Deck Audio.md`) spoken by the engine's `AudioTextToSpeech` (VoiceId 11, Host voice), so no voice assets are uploaded. Music loop Blu Can Swing 60 (APM Music, `1839940665`) and cafeteria ambience Spago Bar Area 1 (Pro Sound Effects, `9112875348`), both Roblox-licensed Creator Store audio. Ids, lines and `source` lines are in `src/shared/Audio/AudioConfig.luau`, which #23 hooks up.
- [x] Card data format and modifier stack (#5, PR #41): one file per card in `src/shared/Cards/Definitions/` (examples Zoomies and Extra Crispy), loaded and checked by the catalog (`Cards.get`, `Cards.all`); `CardValidator` names the card and field of every mistake. Each card's effect line is generated from its data by `CardText` (number first, halved numbers from the 3rd copy); a card only adds an optional one-line `flavour`. `Stacking` holds the copy rules and `wouldAddNothing` for the draft. Server side in `src/server/Cards/`: `ModifierStack` (`(base + sum(add)) * product(mul)`, copies after the 2nd at half value), `CardBuild` (one handler per Upgrade effect kind: `stat`, `onHit`, `onDodge`, `jump`, `shield`, `streak`) and `Curse` (the `curse` kind on the Leader: `apply`, `value`, `spend`, `marks`; refreshes, never past the round). How to add a card: `src/shared/Cards/README.md`. Unblocks #14 and #15, which now write only the data plus an optional `flavour` line (no effect text), and the curse and offer parts of #16.

- [x] Seven personas in the issues (2026-12-12): the Personas field and Agent prompt of every open issue (#4 to #30) name Lucas and Vee and check all seven. The PR template checklist now points at all seven (#45); the Task form placeholder only names two as an example and needs no change.

### Up next (launch week, see the plan's day table and the milestone)
- [ ] **Day 1, programmer:** Chicken Blaster with server-validated hits and the server handler for `Fire` (#4) in PR #43. Card format and modifier stack (#5) are done.
- [ ] **Day 1, feel:** HUD shell, style sheet, placeholder fire and hit VFX.
- [ ] **Day 1, world / art:** Chicken Blaster model (#8).
- [ ] **Before Mon 14 Dec, programmer:** hatim7676 opens `BONK DECK Test` in Studio once and confirms on #1 (Lazerthenazzer confirmed 2026-12-12). Accept the GitHub repo invite too.
- [ ] **Before Sun 20 Dec, owner (#29):** decide how hatim and shakoi see Live's analytics and error reports for launch-day monitoring and hotfixes: a Live view role for Developer, or the owner relays them. Write the answer in §2.
- [ ] **Before day 4, owner (#28):** pick the role or setting outside playtesters use on Test (the Developer role is edit access, not play-only) and note it in §2.
- [ ] **Owner (#29):** add a line on the 16+ trial to #29. If Live still has a 16+ audience on Sunday, the ad test and the D1 gate won't reach younger players. Check against current Creator Hub docs first.

### Known issues
- Cafeteria Clash (#6): a two-character test (second character spawned on the server) passed every cover and spawn case, but a real 2-client session (networking, shooting) is still to do, best once #4's Chicken Blaster is in. The engine picks spawn pads at random, so two players can share a pad until #13 assigns them. Watch the 131 to 141-stud corner diagonals and the kitchen (2 doors behind a tall counter, a possible camping spot) in the first 6-player playtest. East and west halves mirror each other; #20 should tell them apart.
- Live's questionnaire was answered for the launch build: no purchases, no crude humor, fantastical setting, no blood. **Re-submit it** (Creator Hub, Live, Content rating) when the week 2 shop ships, and if any burp or fart sound, red hit particles or a realistic setting gets added. New experiences start in the 16+ trial until enough engaged 16+ players play (vault `Research/Marketing/Kids and Select Evaluation.md`).
- Live still shows the name `BONK DECK Live`; set the store title `BONK DECK [Card Shooter]` with #27 before launch.
- Comic look not yet proven in game: the comic mock-up (first shelled Sir Yapsalot, flat Chicken Blaster, one table, one restyled card) and its PC and phone emulator captures are due Wed 16 Dec. The outline shells' cost on a real low-end phone is not measured until the day 4 phone check; if too high, characters fall back to a thin `Highlight` and shells move to week 2.
- Audio (#11) is picked from descriptions and load checks, not from a playtest: nobody has heard voice 11 or the two loops in a match yet. In #23's playtest, listen for clear words in the ambience crowd (rating Mild), check the loop seam of both tracks (the music is a 60 s library edit and may stop and restart audibly), and change `voiceId` if the Host voice doesn't fit. The `AudioConfig` spec now runs under Jest (#2) and passes.
- **CI doesn't run the tests yet.** The repo has no Open Cloud secret or CI variables, so the `test` job passes with a "Tests skipped" warning; only `static` and `security` really check a PR. Owner (#40): create a separate CI place and key and add `ROBLOX_OPEN_CLOUD_API_KEY`, `ROBLOX_CI_UNIVERSE_ID` and `ROBLOX_CI_PLACE_ID` (docs/CI.md, "Owner setup"). Until then, run `jest-roblox` locally (hidden Studio, signed in) before every push and paste the result in the PR.
- `jest-roblox <spec file>` fails with "No project contains the requested file(s)" (jest-roblox 0.4.12, same as ragdoll-meme-party). Use `jest-roblox --testPathPattern "shared/Config"` to run one spec, or run the whole suite.
- `PickCard` (#16) has no server handler yet, and Roblox queues client events until a handler connects. Each handler must rate limit and check every field before it trusts anything (rule 9). `Fire` has its handler (#4).
- Bots need ids that can't clash with a UserId (`CombatantId`), decided by the bots issue (#22). `CombatService.track(id, model)` takes any number, so bots can be tracked (hit and shoot) once that is decided.
- **Chicken Blaster numbers are placeholders** for the balance pass (#26): damage 20, fire interval 0.25 s, projectile speed 120 studs/s, no drop, radius 0.75, range 160, magazine 12, reload 1.6 s (`src/shared/Weapons/WeaponConfig.luau`). The server tolerances in `src/server/Combat/CombatConfig.luau` (muzzle 6 studs from the shooter, hitbox radius 1.25 and height 3.5, interpolation delay 0.1 s, rewind cap 0.4 s, 20 requests a second) are starting values too.
- **Fair hits at 150 ms are not verified.** Measured in a local Studio copy with a strafing dummy at 16 studs/s and a scripted client that leads it perfectly: a still target took 12 of 12 hits, a moving one about 8% at 0 ms and at 150 ms. The cause is the test setup, not settled lag maths: with Studio in the background (render 15 fps), remote events took about 330 ms each way while `GetNetworkPing` said 2 ms, so the server started each shot about 280 ms late. The same setup showed the client sees a server-moved character about 190 ms in the past at 0 ms (254 ms at 150 ms) without Server Authority, and about 100 ms (150 ms) with it; the code assumes half the ping plus 0.1 s. A focused 2-client session (or Team Test) at 150 ms has to check moving-target hits before launch; if they are low, tune `InterpDelaySeconds` and the fire time window in `CombatConfig`. Method and numbers: PR #43.
- No touch fire button yet: #18 adds an `InputBinding` with its `UIButton` to the `Combat.Fire` action (`src/client/Weapons/BlasterController.luau`); nothing else changes. Aim on touch and gamepad is the screen centre for now.
- The placeholder shot is a plain yellow ball (`src/client/Weapons/ShotVisuals.luau`). The chicken model (#8) and VFX and sound (#7) replace it; hit feedback hangs off `HitLanded` and `Knockout`.
- Knocked-out players stay at 0 health with nothing else happening until #13 handles knockouts and respawns. `CombatService` only lowers health (`Humanoid:TakeDamage`).
- `RoundState`, `StormUpdate` and `LeaderChanged` are one-shot events: a player who joins or rejoins mid-match sees nothing until the next change. #13 and #16 must send the current state to each joining player (`FireClient` on join, or attributes).
- When `CardPicked` fires is open for #16: broadcasting each pick during the 12 s draft would let players counter-pick, so it may need to wait until the draft closes.
- Text to speech has a request limit of 1 + 6 per player each minute for the whole experience. #23 must load announcer lines on first use, not all 14 on every client at join. Generating once on the server is cheaper but unverified: check that server-made speech reaches clients first.
- Card handlers (#5) are pure logic with nobody calling them yet. Combat (#4, #12) reads `Damage`, `FireRate`, `MagSize`, `ReloadTime`, `ProjectileSpeed` and `MaxHealth` through `CardBuild.stat`, runs each hit through `CardBuild.absorb` and feeds its third return (`dealt`, shield part included) to the attacker's `CardBuild.healOnHit`; **any hit restarts the victim's Mewing Streak, even one a shield takes whole** (`CardBuild.streakMultiplier` gets seconds since the last hit), and `CardBuild.dodgeDrops` runs on each dodge. Movement reads `MoveSpeed`, `JumpHeight` and `CardBuild.airJumps`. #16 keeps one curse list per Leader: `Curse.apply(list, card, now, roundEndsAt)` when a curse lands, combat reads `Curse.value` (read-only) and calls `Curse.spend(list, "ReloadTime", now)` once per finished reload, clients draw `Curse.marks`. #4's weapon config fields need to line up with these stat names.
- Nothing requires the card catalog at server start yet, so a broken card file fails the specs (and CI's type check) but not a running server until the first system loads it. #16 (or whichever system first uses cards) should require `Shared.Cards` from `init.server.luau`.
- **Draft picks (#16):** `Cards.has` only proves a card exists. #16 accepts a `PickCard` id only if it is in that player's own server-stored offers, while the draft is open, within the player's pick count. When building offers, #16 skips any card where `Stacking.wouldAddNothing(card, ownedCopies)` is true (a 2nd Banana Drop, a 3rd Triple Jump). Watch the behaviour-card stacking rule (§7) in the first playtest and in #26's balance pass.

---

## 4. How to claim work

1. Open Obsidian with the `rmp-vault` vault (commands at the top of CLAUDE.md) and keep it open. Pull both repos (rule 13) and check `gh pr list`.
2. Pick an open issue with your role label and no `status: blocked`.
3. Read the vault for the issue's topic and follow its `[[links]]` one level out.
4. Create a branch (`<role>/<short-name>`, for example `programmer/draft-engine`) and open a **draft PR** right away to claim it, titled `[I-<n>] <type>: <summary>`.
5. Write the failing test first, then the code. Run the checks (AGENTS.md).
6. Update this file's §3 and §7. Review the PR yourself with agents (rule 2), post the review comment, mark it ready and merge it once CI is green.
7. After merge: fix the issue's labels and remove `status: blocked` from issues whose dependencies are now closed. Add what you learned to the vault.

---

## 5. Code map and where new things go

Layout (created by #2 with the toolchain):

| Path | What goes there | Owner |
|---|---|---|
| `src/server/` | Services: rounds, draft, combat validation, bots, data, shop. Entry point `init.server.luau` starts them | Programmer |
| `src/client/` | Controllers and UI (`ui/`), VFX (`vfx/`), sound (`sfx/`) and animation modules, one file each. Entry point `init.client.luau` starts them | Feel |
| `src/shared/Types.luau` | Shared types | Programmer (posts changes in Discord) |
| `src/shared/Remotes.luau` | The one validated remotes module | Programmer (posts changes in Discord) |
| `src/shared/Cards/` | The card catalog (`init.luau`), format (`CardTypes.luau`) and validator; one file per card in `Definitions/` (id, name, rarity, type, target, text, effects). How to add a card: its `README.md` | Programmer owns the format; world / art and feel add files in `Definitions/` |
| `src/server/Cards/` | Modifier stack and the card effect handlers (`CardBuild`, `Curse`) | Programmer |
| `src/shared/Weapons/` | Weapon config (damage, fire rate, projectile speed, ammo, reload) and the projectile maths both sides use | Programmer |
| `src/server/Combat/` | `Fire` handler and checks (`ShotRules`), server projectile simulation, position history, magazines, shot stats, `WeaponStats.get` (the one function card modifiers wrap) | Programmer |
| `src/client/Weapons/` | Fire input (Input Action System), client pacing, placeholder shot visuals | Programmer (input and projectile visuals only; look and sound are feel's) |
| `src/shared/Config.luau` | Round timing, storm, draft rules, Meme Mode flags | Programmer |
| `src/shared/Audio/AudioConfig.luau` | Announcer lines, music and ambience ids with their `source` lines | Feel |
| `tests/` | Jest specs: modifier math, draft weighting, round state. A module's spec sits at the same path under `tests/unit/` (`src/shared/Config.luau` → `tests/unit/shared/Config.spec.luau`) | Whoever owns the code |
| `third_party/` | Licensed third-party code and art with `LICENSES.md` | Owner approves |

---

## 6. Studio and Team Create rules

- Scripts come from `src/` through Rojo; never edit scripts in Studio.
- The map is built in `BONK DECK Test` (Team Create). World / art owns the map; others ask before moving parts.
- Gameplay hooks in the map are CollectionService tags (spawns, bot paths, storm points, interactives), not scripts inside parts.
- Close other places while an agent drives the Studio MCP.

### Map tags (Cafeteria Clash, #6)

The map is `Workspace.CafeteriaClash`: `01_Shell` (floor, walls, kitchen walls), `02_Cover` (every part or model has `CoverType` = `Full`, at least 7.5 studs tall, or `Low`, at most 3.5), `03_Hooks` (the tagged parts below). Scripts find hooks by tag, never by path. Floor top is y = 0.

| Tag | Count | What it is | Attributes | Read by |
|---|---|---|---|---|
| `Spawn` | 6 | `SpawnLocation` pads, Neutral, `Duration = 0`; LookVector faces out of the alcove | `SpawnIndex` 1..6 | #13 (round spawns; until then the engine spawns on them) |
| `BotNode` | 45 | Invisible 1-stud parts at y = 2.5; `CanCollide`, `CanQuery` and `CanTouch` off, so they never block shots | `NodeId`, `Links` (comma list of NodeIds with a clear 2.4-stud corridor within 30 studs; symmetric, one connected graph) | #22 |
| `StormCenter` | 3 | Invisible points on open floor; `CanCollide`, `CanQuery` and `CanTouch` off | `Primary` (true on `StormCenter_Main`, beside the salad bar in the middle) | #13 |
| `Interactive` | 2 | Food-fight launcher stand-ins by the serving counter | `Kind = "FoodLauncher"`, `ScriptedFrom = "week 2"` | nothing at launch (week 2) |
| `KillFloor` | 1 | 600 x 2 x 600 slab at y = -40, invisible, `CanCollide` and `CanQuery` off, `CanTouch` on. The hall is walled with a full floor, so it only catches flung or out-of-bounds players: no ring-out edge at launch | none | #13 (instant knockout) |

The template `Baseplate` and stock `SpawnLocation` are parked in `ServerStorage._TemplateStarter`.

---

## 7. Decisions log

| Date | Decision |
|---|---|
| 2026-12-12 | Game is BONK DECK, a 6-player FFA card shooter with bots, 60 s rounds, first to 3 wins, private draft offers (4 for the bottom 3, last place picks 2), Curses auto-target the Leader. Full plan in the vault. |
| 2026-12-12 | Experiences (#1): Test and Live are group-owned and private; Developer role gets Edit on Test only and nothing on Live; Live is R15 Only with Team Create off; genre Shooter / Deathmatch Shooter. Content rating answered for the launch build (Mild). |
| 2026-12-12 | Roles: hatimthegoat-ui programmer, shakoifish-dotcom feel / front end, waleedA13 world / art. Any one of the other two can approve a PR (superseded 2026-12-13: own agent review, see below). |
| 2026-12-12 | Launch week is Mon 14 to Sun 20 Dec 2026: 15 cards, 2 weapons, 3 skins, 1 map, no money code. Shop, Gadgets and receipts in week 2. |
| 2026-12-12 | Toolchain copied from ragdoll-meme-party (Rojo, Rokit, Wally, Jest, CI) with one shared remotes module, no Zap. |
| 2026-12-12 | Same skills, plugins and MCP servers as Ragdoll Meme Party (AGENTS.md). Tool names allowed in the repo; nothing AI-related visible to players. |
| 2026-12-12 | Docs-only edits (HANDOFF, AGENTS, CLAUDE, README, `docs/`) may be pushed straight to `main`; code, config and Studio changes still need a PR (owner decision). |
| 2026-12-12 | Character skins (#9) and audio (#11) move from world / art to feel / front end. If feel falls behind, 1 skin ships at launch and the other 2 in week 2. |
| 2026-12-12 | Launch review applied: cards that do more than change a stat use effect kinds with one server handler each (#5); Bouncy Bullets and Big Head Mode move to week 2, replaced by Fast Hands and Rocket Noodles; no headshots at launch. |
| 2026-12-12 | Round rules (#13): a round where everyone is knocked out at once, or the timer runs out with 2+ alive, has no winner; a tie after round 7 goes to the most recent round winner; the kill floor is a knockout. Last-place tie-break falls back to fewest kills, then random (#16). |
| 2026-12-12 | No XP or Brain Cells unless 2 or more humans finish the match (#21), so bot lobbies and private servers can't farm rewards. |
| 2026-12-12 | 1 character skin at launch (Sir Yapsalot), 2 in week 2. Skin picker is #30. Food-fight launchers cut to week 2. |
| 2026-12-12 | Branch protection needs GitHub Pro on a private repo, so "PR and 1 approval for code" stays a team rule, not a setting (since 2026-12-13: PR, CI green and own agent review). |
| 2026-12-12 | Brainrot is a cosmetic layer with a Meme Mode toggle; original characters only. |
| 2026-12-12 | Map spawns (#6) are `SpawnLocation`s tagged `Spawn` (Neutral, no ForceField), so players spawn in the map before the round loop exists; #13 may move players itself and switch them off. Full cover is at least 7.5 studs and low cover at most 3.5, marked with a `CoverType` attribute. The middle stays open apart from one salad bar (full-height guard on a low base) so the storm's last circle has cover (owner OK after the agent review). |
| 2026-12-12 | Audio (#11): the announcer uses the engine's text to speech (VoiceId 11) with auto-translate off, instead of recorded or uploaded voice lines; music and ambience are Roblox-licensed Creator Store audio, so nothing is uploaded to the group (shakoifish-dotcom). |
| 2026-12-13 | Each person reviews their own PRs with agents (`code-review` in a fresh agent plus the specialist reviews that fit) and merges them once CI is green. No teammate approval needed; this replaces the "one of the other two approves" rule (owner decision, #33). Design agreements an issue asks for, like a style sheet both roles sign off, still need that person. |
| 2026-12-13 | Remotes (#2): one `RemoteEvent` per event in `src/shared/Remotes.luau`, each carrying one table typed in `Types.luau` that names players by UserId, not by Player or character (clients may not have them streamed in). `PickCard` (client to server) was added to the issue's list so the draft screen has something to send; `CardPicked` stays server to all clients because enemy cards are visible. `DraftOffers` goes only to its own player. |
| 2026-12-13 | Card format (#5): one file per card in `src/shared/Cards/Definitions/`, found by the catalog without a list, so card PRs written in parallel (#14, #15, #16) don't conflict. Card types live in `src/shared/Cards/CardTypes.luau`, not `Types.luau` (that file stays the remote payloads). Names are one line of at most 28 characters. Rarity ids are `Mid`, `Based`, `Goated`, `AuraFarmer`, `Brainrot`; the UI owns the words shown. Unknown fields fail the validator, so a typo can't be silently ignored. A `uses` curse can only count `ReloadTime` (the one stat combat counts uses of). |
| 2026-12-13 | Card stacking (#5, decided by hatimthegoat-ui on PR #41): behaviour cards follow the stat cards' soft cap (copies after the 2nd count half) for heal, shield, air jumps (rounded down) and streak numbers; Banana Drop's spin takes the longest copy and never gets longer. |
| 2026-12-13 | Time stats (#5, decided by hatimthegoat-ui): "X% faster" on a time stat means the time is X% shorter, "X% slower" X% longer. Fast Hands "reload 40% faster" is `ReloadTime` `mul = 0.6`. |
| 2026-12-13 | Card text (#5, decided by hatimthegoat-ui): the effect line is generated from the card's data, number first ("+20% move speed"), so it always matches the values and can be translated (Lucas, Vee). From the 3rd copy it shows the halved numbers (`CardText.effectLine(card, copy)`, `CardText.isHalfValue`). A hand-written line is optional `flavour`, one line of at most 80 characters. |
| 2026-12-13 | Dead picks (#5, decided by hatimthegoat-ui): the draft never offers a card that would add nothing for that player (a 2nd Banana Drop, a 3rd Triple Jump). The card engine answers it (`Stacking.wouldAddNothing`); #16 calls it. |
| 2026-12-13 | Repeated Curses (#5, decided by hatimthegoat-ui): the same Curse on the Leader again refreshes its timer or uses; the effect stays the strength of one copy. Every curse also ends at round end (`roundEndsAt`), whatever its seconds or uses. |
| 2026-12-13 | Shield hits (#5, decided by hatimthegoat-ui): a hit a shield takes, in part or whole, is still a hit. It restarts Mewing Streak, and damage into a shield counts as damage dealt for Vampire Fangs. #4 and #12 feed the hooks that way. |
| 2026-12-12 | Personas go from five to seven: `lucas_br2014` (a player who doesn't read English) and `vee_stacks` (a card strategist). Every issue and PR is checked against all seven (`docs/PERSONAS.md`, owner decision). |
| 2026-12-13 | Hits (#4): the server simulates every accepted shot itself as a point from its clamped fire time, with walls by world cast and players checked where the shooter saw them (server position history rewound by half the ping plus the interpolation delay, capped at 0.4 s). Clients only say "I fired" (`Fire`); there is no hit-claim remote. Why: no client claim to validate (smaller attack surface), bots (#22) need server shots anyway, card speed and size modifiers (#5) apply in one place, and Roblox staff say their own lag-compensated hit detection has no date. Other clients draw shots from `ShotFired` (server-built payload). Combat runs the same with Server Authority on or off (checked in a Studio copy). |

---

## 8. Updating this file

Update §3 (state) and §7 (decisions) in the same PR as your change. Change §1 or §2 only with the owner's approval, in a PR titled `chore(handoff): ...`.
