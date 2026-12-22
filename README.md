# BONK DECK

A goofy 6-player card shooter for Roblox. Everyone starts equal, drafts cards between short rounds, the losers get the best picks and the leader gets cursed. Store title: `BONK DECK [Card Shooter]`. Made by the Risotto Games team.

- **Launch week:** Mon 14 to Sun 20 Dec 2026 (milestone "Launch week (14 to 20 Dec)", issues #1 to #29).
- **Game plan:** vault `Ideas/Bonk Deck Merged Plan.md`, with `Ideas/Bonk Deck GDD.md` and `Ideas/Card Shooter Brainrot Research.md` behind it.
- **Rules, current state and who owns what:** [HANDOFF.md](HANDOFF.md). It wins over this README if they ever disagree.
- **Agent rules, skills and plugins:** [AGENTS.md](AGENTS.md).

## Pillars

1. **Cards make the chaos.** Builds stack into something the whole lobby laughs at.
2. **Losing is still fun.** Losers get better offers, the leader gets cursed.
3. **Everyone starts equal.** No card collection decides who wins.
4. **Easy to pick up.** One weapon, one gadget, cards explain themselves in one line.
5. **All ages.** Foam, rubber and food weapons, confetti knockouts, no blood.

## Team and roles

| Role | Person | GitHub label | Owns | Code |
|---|---|---|---|---|
| **Owner + world / art** | waleedA13 | `role: world & art` | GitHub repo, Roblox group and experiences, Discord, publishing to Live; the Cafeteria Clash map and its props, weapon models, card art icons, cosmetics, store icon, thumbnails, trailer | Card config entries in `src/shared/Cards/`, CollectionService tags in the map |
| **Programmer** | hatimthegoat-ui (Roblox `hatim7676`) | `role: programmer` | Weapons and hit validation, card engine and modifier stack, rounds, draft, Leader and Curses, bots, saves (ProfileStore), shared remotes, shop backend, analytics, bug fixing, player animations, the first-person view, sound effects (feel picks), the Practice Range server | `src/server/`, server logic in `src/shared/` (Types, Remotes, card engine), `src/client/Animation/`, `src/client/vfx/Viewmodel/`, `src/client/sfx/SoundManifest.luau` |
| **Feel / front end** | shakoifish-dotcom (Roblox `Lazerthenazzer`) | `role: feel` | HUD, draft screen, spectator camera, settings, Meme Mode, awards screen, VFX, hit feedback, mobile layout and aim assist, character skins, announcer, music and ambience, picking every sound take | `src/client/` (except `Animation/`, `vfx/Viewmodel/` and `sfx/SoundManifest.luau`), UI style config and `src/shared/Audio/` |

How the roles meet (details in HANDOFF §2):
- **Programmer and feel** share `src/shared/Remotes.luau` and `src/shared/Types.luau`. The server fires an event ("hit landed", "card picked"), the client decides how it looks and sounds. Remote changes get their own PR and a Discord post first.
- **Feel and world / art** share one style sheet (vault `Design/Bonk Deck Art Direction.md`). Card frames come from feel, card art from world / art.
- **World / art and programmer** meet at CollectionService tags in the map (`Spawn`, `BotNode`, `StormCenter`, `Interactive`, `KillFloor`, listed in HANDOFF §6). Scripts find hooks by tag, so nobody edits the other's files.

Every person reviews their own PRs with agents and merges them; nobody waits for a teammate's approval (HANDOFF §1 rule 2).

## Where things live

| What | Where |
|---|---|
| Code and tests | This repo (`waleedA13/bonk-deck`, private) |
| Team notes, design, research, playtests | Obsidian vault [waleedA13/rmp-vault](https://github.com/waleedA13/rmp-vault), cloned next to this repo |
| Map and Studio assets | Roblox group **Risotto Games** (ID `237084865`), experience `BONK DECK Test` (Team Create) |
| Team chat | Discord server **Risotto Games** |

| Experience | Universe ID | Start place ID | Who can edit |
|---|---|---|---|
| `BONK DECK Test` | `10786303950` | `101870048148986` | Group role **Developer** (Team Create on) |
| `BONK DECK Live` | `10786307630` | `73151685891485` | Owner only; only the owner publishes |

## Setup

The full step-by-step guide is Ragdoll Meme Party's [docs/ONBOARDING.md](https://github.com/waleedA13/ragdoll-meme-party/blob/main/docs/ONBOARDING.md) until this repo has its own copy. The short version:

### 1. Accounts and security (you do every sign-in yourself)

1. GitHub account with **2FA on**. Send the owner your username, then accept the invite to `waleedA13/bonk-deck` and `waleedA13/rmp-vault`.
2. Roblox account with the **age check** and **2-Step Verification** (authenticator app). Ask to join the group **Risotto Games**; the owner gives you the **Developer** role (edit on `BONK DECK Test` only).
3. Join the Discord server **Risotto Games** and turn on Discord 2FA.
4. Never put keys, cookies, recovery codes or webhook URLs in the repo, the vault, an issue, a PR, Discord or an agent chat. Local keys go in `.env`, which Git ignores. Your agent never types or sees a password or code.

### 2. Install the tools

macOS:
```bash
brew install git git-lfs gh node
```
```bash
brew install --cask visual-studio-code obsidian
```
```bash
curl -sSf https://raw.githubusercontent.com/rojo-rbx/rokit/main/scripts/install.sh | bash
```

Windows (PowerShell, then restart the terminal and run `rokit self-install`; use Git Bash for `.sh` scripts):
```powershell
winget install --id Git.Git -e
winget install --id GitHub.cli -e
winget install --id Microsoft.VisualStudioCode -e
winget install --id Rojo.Rokit -e
winget install --id Obsidian.Obsidian -e
winget install --id OpenJS.NodeJS.LTS -e
```

Both: **Roblox Studio** (signed in) and the team's agent client (install and sign-in steps in ONBOARDING §2).

### 3. Clone both repos side by side

The vault must sit next to this repo; agents and the Obsidian hook look for `../rmp-vault`.

```bash
gh auth login
```
```bash
gh auth setup-git
```
```bash
gh repo clone waleedA13/bonk-deck
```
```bash
gh repo clone waleedA13/rmp-vault
```

You should end up with `bonk-deck/` and `rmp-vault/` in the same folder.

### 4. Obsidian and the vault

Open the `rmp-vault` folder as a vault in Obsidian and turn on the **Obsidian Git** plugin. It pulls and pushes the vault only while Obsidian is open, so keep it open whenever you work. Open it from a terminal with:

```bash
open -g "obsidian://open?vault=rmp-vault"
```

(Windows: `start "" "obsidian://open?vault=rmp-vault"`.) The repo's agent hook (`tools/agent/check-obsidian.sh`, wired in `.claude/settings.json`) opens it for you when you start your agent inside this folder.

### 5. Plugins, skills and MCP servers

Install the same set as Ragdoll Meme Party (ONBOARDING §5). Required for everyone: `superpowers`, `roblox-skills`, `lihfolk` (from the vault's `LihFolk/` folder, never GitHub), `game-superpowers`, `folk-stud-ui`, `roblox-map-builder`, `lihfolk-stud-voxel` and the LihFolk Asset Pack in `~/LihFolk-Assets`. Role extras and the optional ones are listed in [AGENTS.md](AGENTS.md). Turn on the **Studio MCP** in Studio if you work in Studio. Don't add a plugin, skill or MCP server that isn't listed without the owner's OK.

### 6. Toolchain (arrives with #2)

Issue #2 copies Ragdoll Meme Party's toolchain here: Rojo, Rokit, Wally, Jest, StyLua, Selene and CI. Once it's merged:

```bash
rokit install
```
```bash
wally install
```
```bash
rojo plugin install
```

Before every push:
```bash
stylua src tests tools jest.config.luau && selene src tests tools && rojo build -o build.rbxl && jest-roblox
```

### 7. Check you're ready

- [ ] You can open `BONK DECK Test` in Studio (Team Create).
- [ ] `git -C rmp-vault pull --rebase` works and Obsidian shows the vault.
- [ ] Your agent started inside `bonk-deck/` loads the rules and doesn't warn about Obsidian.
- [ ] `gh issue list --label "role: <your role>"` shows your issues.

## How work flows

1. Open Obsidian, pull both repos (`git pull --ff-only` here, `git pull --rebase` in the vault) and check `gh pr list`.
2. Pick an open issue with your role label and no `status: blocked`. Follow its **Agent prompt**.
3. Read the vault notes for the issue's topic and their `[[links]]` one level out.
4. Branch from `main` (`<role>/<short-name>`) and open a **draft PR** right away to claim it, and add `status: in progress` to the issue and the PR. Every issue and PR title starts with `[I-<issue number>]`.
5. Tests first, then code. Edit scripts in VS Code under `src/`, never in Studio (Rojo overwrites Studio edits).
6. Before each push, `git fetch origin` and `git merge origin/main`. Merge, never rebase or force-push.
7. Update HANDOFF §3 and §7 in the same PR. Review the PR with agents (AGENTS.md "Reviewing your own PR"), post the review comment, then merge with a regular merge commit.
8. When the PR is ready, swap the issue and PR to `status: in review`. After merge: remove the status labels from the closed issue, remove `status: blocked` from issues whose dependencies are now closed, and write what you learned to the vault.

Docs-only changes (`README.md`, `HANDOFF.md`, `AGENTS.md`, `CLAUDE.md`, `docs/`) may go straight to `main` when the commit touches nothing else.

## Hard rules in short

The full list is HANDOFF §1. The ones that bite most:
- No pushes of code, config or Studio assets to `main`; branch and PR.
- The server validates everything the client sends.
- Original or licensed assets only. No existing meme characters, real people or brand logos.
- **No AI visible to players**: not in the title, store page, thumbnails, in-game text, credits or art.
- Never ship with a known save bug.
- Stay in your role's files; ask in Discord before changing someone else's.

## Repo layout

| Path | What | Owner |
|---|---|---|
| `src/server/` | Services: rounds, draft, combat validation, bots, data, shop | Programmer |
| `src/client/` | UI and VFX modules (Feel); player animations in `Animation/` (Programmer) | Feel, except `Animation/` |
| `src/shared/` | Types, Remotes, card engine, `Cards/`, `Weapons/`, `Config.luau`, `Audio/` | Programmer owns the formats; others add config entries |
| `tests/` | Jest specs | Whoever owns the code |
| `tools/agent/` | Agent hooks (Obsidian check) | Owner |
| `third_party/` | Licensed third-party material with `LICENSES.md` | Owner approves |

Most of `src/` is created on day 1 with the toolchain (#2). Today it holds `src/shared/Audio/AudioConfig.luau` and its spec.
