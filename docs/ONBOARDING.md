# Onboarding: new teammate setup

This guide takes a new teammate from nothing to a first PR. It covers the accounts, tools, Obsidian vault, agent plugins and MCP servers, and ends with a checklist. Work through it in order. Your role is set by the owner (waleedA13). [HANDOFF §2](../HANDOFF.md#2-who-owns-what) says what each role owns.

**You** do every sign-in, password, one-time code and key yourself. Your agent never types them, never sees them and never stores them.

Takes about 1 to 2 hours, plus the owner's steps in part 1.

**The quick way:** do parts 1 and 2 yourself, clone the repo (part 3), then run `claude` inside it. The repo's `CLAUDE.md` loads the team rules. bonk-deck has no start-up setup check or `/onboard` command yet (ragdoll-meme-party has both, see 5.2), so ask the agent to walk you through parts 4 to 7, or do them by hand. If your machine is already set up for ragdoll-meme-party, only parts 1 and 3 and the checklist in part 7 are new. You still do every sign-in, 2FA step and key yourself.

---

## 1. Accounts and access (owner + you)

| Step | Who | Notes |
|---|---|---|
| GitHub account with **2FA on** (1.1) | You | Send the owner your GitHub username only after 2FA is on |
| Write access to [waleedA13/bonk-deck](https://github.com/waleedA13/bonk-deck) and [waleedA13/rmp-vault](https://github.com/waleedA13/rmp-vault) | Owner | Accept both invitations (github.com/notifications) |
| Your role label (`role: programmer`, `role: feel` or `role: world & art`) and a column in HANDOFF §2 | Owner | Done in a docs commit (changes to §2 need the owner's OK) |
| Roblox account with the **age check** and **2-Step Verification** (1.1) | You | Required before any Group or Studio access |
| Join the Roblox Group **Risotto Games** (ID `237084865`) | You ask, owner approves | Manual approval. The owner gives you a role. **Developer** is the one set up today: it has Edit on `BONK DECK Test` and no permissions on `BONK DECK Live` (#1, HANDOFF §2). The group and its roles are shared with ragdoll-meme-party, where Developer also got Manage API keys and Manage development items for group uploads, and neither Developer nor Artist can manage members, spend Robux or pay out (ragdoll-meme-party #4, #45 and #46) |
| Edit access to `BONK DECK Test` (Team Create) | Owner | Comes with the Developer role. Never `BONK DECK Live` (HANDOFF §2) |
| The team's Discord server | Owner invites | Where you ask before touching someone else's area (HANDOFF §1 rule 5) |

Until the Roblox access is done, use a local Baseplate in Studio for everything in this guide.

### 1.1 Security setup (before you get any access)

The owner only grants Group, Studio and repo access after these are done (the same steps the team did for ragdoll-meme-party; if you did them there, they count here). Each step is yours: nobody, person or agent, does them for you.

1. **Roblox age check:** Roblox, Settings, Account Info, **Verify age**. You enter your own ID details. Roblox requires it to collaborate in Studio.
2. **Roblox 2-Step Verification:** Roblox, Settings, Security, **2-Step Verification**, on, with an **authenticator app** (not email). Studio signs you out everywhere when you turn it on; sign in again before running `jest-roblox`.
3. **GitHub 2FA:** GitHub, Settings, Password and authentication, **Two-factor authentication**, on (authenticator app or passkey). Save the **recovery codes** in a password manager, not in the repo, the vault or a chat.
4. **Discord:** turn on 2FA too (User Settings, My Account, Enable Two-Factor Auth). The team server posts repo activity, so a stolen Discord account sees it.
5. Tell the owner in Discord: "done: Roblox age check, Roblox 2SV, GitHub 2FA". Names only, never codes or screenshots of security pages.

### 1.2 Security rules (from HANDOFF §1 and earlier issues)

- **Secrets stay on your machine.** API keys, `.ROBLOSECURITY` cookies, recovery codes, webhook URLs and passwords never go in the repo, the vault, an issue, a PR, Discord or an agent chat (HANDOFF rule 7). Local keys go only in `.env`, which Git ignores ([.env.example](../.env.example) lists every name). Gitleaks scans every push to both repos.
- **Your agent never handles credentials.** You type every password, one-time code and key yourself; the agent never types, sees or stores them. Never paste a key into a prompt.
- **Only the keys your role needs.** If you upload assets, make your own key under the Group (never your personal account) with only the Assets API (read + write), an expiry of about 90 days, your IP if you can, named `<github-name>-assets`. The CI key never lives on a laptop: it's only in GitHub Actions, managed by the owner ([docs/CI.md](CI.md), "Owner setup", done in #40).
- **If something leaks** (key, cookie, webhook URL, recovery codes): revoke or rotate it at once in the Creator Dashboard, Discord or GitHub, then tell the owner. Don't wait to be sure.
- **Least access.** You get edit on `BONK DECK Test` only. Never publish to `BONK DECK Live` and never change game settings, permissions or monetization (HANDOFF §2). Anything labeled `needs: owner` stays with the owner.
- **Studio MCP can change any open place.** Connect only clients you trust, and close other places while the agent works (HANDOFF §6).
- **No untrusted code or assets.** No Toolbox models with scripts, no plugins or skill packs from Discord, Google Drive or link-in-bio pages (owner-approved exceptions, each audited under ragdoll-meme-party: `folk-stud-ui`, its #147, `roblox-map-builder` and `lihfolk-stud-voxel`, its #150, and the `lihfolk` plugin installed from the vault copy, its #152, all in §5.3), and no new MCP server without a verdict in the vault and the owner's OK (vault: Claude Code Plugins Verified).
- **The server validates everything the client sends** (HANDOFF rule 9). Client-side work never trusts its own input on the server.

## 2. Install the tools

### Windows

```powershell
winget install --id Git.Git -e
```
```powershell
winget install --id GitHub.cli -e
```
```powershell
winget install --id Microsoft.VisualStudioCode -e
```
```powershell
winget install --id Rojo.Rokit -e
```
```powershell
winget install --id Obsidian.Obsidian -e
```
```powershell
winget install --id OpenJS.NodeJS.LTS -e
```
Restart the terminal, then run `rokit self-install`. Use **Git Bash** for the `.sh` scripts in `tools/`.

### macOS

```bash
brew install git git-lfs gh node
```
```bash
brew install --cask visual-studio-code obsidian
```
```bash
curl -sSf https://raw.githubusercontent.com/rojo-rbx/rokit/main/scripts/install.sh | bash
```
Restart the terminal. `git switch` needs Git 2.23 or newer (`git --version`).

### Both

- **Roblox Studio**, signed in. `jest-roblox` runs the tests in a hidden copy of Studio, so it must stay signed in.
- **Claude Code** (the team's agent client): install it from the official docs (docs.claude.com, Claude Code), then sign in with `claude`.
- **Node.js** is only needed for the optional Obsidian MCP server (part 5).

## 3. Clone both repos (side by side)

The vault must sit next to the game repo. Agents and the hook look for it at `../rmp-vault`.

```bash
gh auth login
```
Pick GitHub.com, HTTPS, Login with a web browser, and finish in the browser yourself.

```bash
gh repo clone waleedA13/bonk-deck
```
```bash
gh repo clone waleedA13/rmp-vault
```
```bash
cd bonk-deck
```
```bash
git lfs install
```
```bash
rokit install
```
```bash
wally install
```

`rokit install` may ask you to trust each tool once (`rokit trust <owner/tool>`). Then open the folder in VS Code and accept the recommended extensions (Rojo, Luau LSP, Selene, StyLua). In Studio, install the Rojo plugin with `rojo plugin install`.

## 4. Obsidian and the team vault

The vault ([waleedA13/rmp-vault](https://github.com/waleedA13/rmp-vault)) holds design rules, playtest results and research. Everyone reads it before an issue and writes back after (HANDOFF §4). It's a private GitHub repo that the Obsidian app opens as a vault and keeps in sync.

### 4.1 Connect to the vault repo

1. Accept the owner's invitation to `waleedA13/rmp-vault` (part 1). Check you can see it:
   ```bash
   gh repo view waleedA13/rmp-vault
   ```
2. Let Git use your GitHub sign-in, so Obsidian Git can pull and push without asking for a password:
   ```bash
   gh auth setup-git
   ```
3. Clone it **next to** the game repo (both folders in the same parent folder; the agent looks for `../rmp-vault`). If you already cloned it in part 3, skip this:
   ```bash
   gh repo clone waleedA13/rmp-vault
   ```
   You should now have `bonk-deck/` and `rmp-vault/` side by side.

### 4.2 Pull it

Always pull with `--rebase` from the command line (the vault has no branches or PRs, so rebase is safe there):

```bash
git -C rmp-vault pull --rebase
```
"Already up to date" or a list of changed notes means it works. Run this before you read the vault for any issue.

### 4.3 Open it in the Obsidian app

1. Start Obsidian (installed in part 2). On the start screen pick **Open folder as vault** (if a vault is already open: bottom-left vault switcher, **Manage vaults**, **Open folder as vault**) and choose your `rmp-vault` folder. Don't pick "Create new vault".
2. Obsidian asks whether you trust the vault's author: choose **Trust author and enable plugins**. The vault ships with **Obsidian Git** listed in `.obsidian/community-plugins.json`.
3. If Obsidian Git didn't turn on: Settings, **Community plugins**, turn off Restricted mode, **Browse**, search "Git", install **Git** by Vinzent (the Obsidian Git plugin) and **Enable** it.
4. Its settings come with the vault (`.obsidian/plugins/obsidian-git/data.json`): pull on start, auto pull and auto commit every minute, pull before push, commit message `vault backup: {{date}}`. Don't change them.
5. Check it syncs: command palette (Ctrl/Cmd+P), **Git: Pull**. A "Pulled" or "Everything is up-to-date" notice and no error means Obsidian is connected to the repo. If it asks for a username or password, redo step 2 of 4.1 and restart Obsidian.
6. **Keep Obsidian open whenever you or your agent work.** The plugin syncs only while the app runs. The repo's agent hook (part 5.2) opens it for you if it's closed.

No other Obsidian plugins are needed. Vault rules (no secrets, the repo wins, `author: agent` on agent notes) are in the vault's README.

## 5. Agent setup (Claude Code)

### 5.1 Repo rules load by themselves

The repo's [CLAUDE.md](../CLAUDE.md) holds one line, `@AGENTS.md`, so Claude Code loads the team rules (and through them HANDOFF and the vault rule) in every session in this repo. `AGENTS.md` stays the one place where rules are written; other agents read it directly. bonk-deck has no `docs/AGENT-SETUP.md`; the two user-level lines in ragdoll-meme-party's [docs/AGENT-SETUP.md §0](https://github.com/waleedA13/ragdoll-meme-party/blob/main/docs/AGENT-SETUP.md#0-repo-rules-in-every-session) are optional: add them only if you also start sessions outside the repo folder, and write them for this repo.

### 5.2 Project hook (comes with the repo)

[.claude/settings.json](../.claude/settings.json) runs one check. The first time you start `claude` in the repo, it asks whether to trust the project settings: **accept**, or it doesn't run.
- [tools/agent/check-obsidian.sh](../tools/agent/check-obsidian.sh), at session start and on every prompt: opens Obsidian if it's closed.
- Not in bonk-deck yet: ragdoll-meme-party's [tools/agent/check-onboarding.sh](https://github.com/waleedA13/ragdoll-meme-party/blob/main/tools/agent/check-onboarding.sh) and its `/onboard` command ([.claude/commands/onboard.md](https://github.com/waleedA13/ragdoll-meme-party/blob/main/.claude/commands/onboard.md)). There, the script runs at session start, looks for the tools, the vault clone, the required core plugins and skills, and an ignored `.env`, and checks the audited copies in 5.3 against their pinned hashes. It only reads files; it installs nothing. It runs only when you start an agent inside the ragdoll-meme-party folder. Without that repo, compare the hashes in 5.3 yourself.

### 5.3 Plugins and skills

#### Required core (do this first)

Every teammate needs these seven before anything else: the Superpowers engineering workflow, the Roblox skills suite, the game-superpowers polish skill, the folk-stud-ui menu skill, the two Blender skills (roblox-map-builder and lihfolk-stud-voxel) and the lihfolk plugin with its asset pack. Start `claude` in the repo and paste this prompt for the first three, then copy the fourth from the vault, install the Blender skills from their author and the plugin from the vault (below, after part 4):

```text
Please set up my Claude Code environment for Roblox game development by installing the Superpowers engineering workflow plugin, the modular Roblox skills suite, and the game-superpowers polish skill. Run the necessary commands or plugin installations to add:

1. Superpowers plugin from `obra/superpowers-marketplace` (`superpowers@superpowers-marketplace` or `superpowers@claude-plugins-official`)
2. Roblox skills suite from `EL4CTEO/roblox-skills` (`roblox-skills@roblox-skills`)
3. Game feel and pacing skill via `npx skills add mike007jd/game-superpowers --skill game-superpowers -a claude-code -g`

After installing them, verify that all plugins and skills are active and list the Roblox skills available to use in this project.
```

Or run it yourself. In a Claude Code session:

```text
/plugin marketplace add obra/superpowers-marketplace
/plugin install superpowers@superpowers-marketplace
/plugin marketplace add EL4CTEO/roblox-skills
/plugin install roblox-skills@roblox-skills
```

Then in a terminal (needs Node.js from part 2; `npx skills` is the open skills installer from `vercel-labs/skills`, and `-g` installs it for your user, not the repo):

```bash
npx skills add mike007jd/game-superpowers --skill game-superpowers -a claude-code -g
```

Then copy `folk-stud-ui` from the vault (from the folder that holds both repos). It builds and tunes Roblox menus (HUD rail, shop, quests, backpack, index, settings, rebirth) through the Studio MCP. It came as a Discord attachment, so the owner audited it and approved it as an exception to §1.2's Discord rule (ragdoll-meme-party #147, vault: Claude Code Plugins Verified). Its reference screenshots are from other games: study only (HANDOFF rule 8). The game's look follows the art style sheet (#3, vault `Design/Bonk Deck Art Direction.md`).

```bash
mkdir -p ~/.claude/skills
cp -R rmp-vault/Agent-Skills/folk-stud-ui ~/.claude/skills/
```

Windows (PowerShell):

```powershell
New-Item -ItemType Directory -Force "$env:USERPROFILE\.claude\skills" | Out-Null
Copy-Item -Recurse rmp-vault\Agent-Skills\folk-stud-ui "$env:USERPROFILE\.claude\skills\"
```

The exception covers only the audited copy. ragdoll-meme-party's `tools/agent/check-onboarding.sh` (5.2) hashes your installed copy and the vault's, and warns if either differs from the audited one (SHA-256 `7fbe217faa93c258fdd064f39c702559ef39bb7719d504d18119aef5dc049f4d`, recorded in the vault verdict). If it warns, don't use the skill and tell the owner: a changed copy needs a new audit before anyone installs it. Line endings and `.DS_Store` files don't count as changes.

What it reads on your machine: `scripts/icons.py` searches Downloads, Desktop and Documents, 3 folders deep, for a zip or folder named like `*icon*pack*`, and only reads it (no network, nothing deleted or uploaded). It runs only when you or your agent ask for icons; pass `--pack "<path>"` to point it at one place instead.

Then install the two Blender skills. Both build models in Blender from Python with no window open (headless), then export them for Roblox:
- `roblox-map-builder` builds whole maps (arenas, lobbies, props, paths, lighting) and exports per-prop GLB MeshParts, a Luau setup module and a validator that fails on triangle budgets and on clipping or floating props.
- `lihfolk-stud-voxel` builds stud-style voxel creatures, bosses, props and vehicles, with rigs and animation clips exported to Luau.

They came as Discord attachments too, so the owner audited both and approved them as exceptions to §1.2's Discord rule (ragdoll-meme-party #150, vault: Claude Code Plugins Verified). They run Blender from the command line, not Blender MCP, so the Blender MCP layers (ragdoll-meme-party #132) don't apply; treat them like any other skill. As with `folk-stud-ui`, the exception covers only the audited copies: ragdoll-meme-party's `tools/agent/check-onboarding.sh` hashes your installed copies and warns if either differs. It skips build output the skills write into their own folder (`out_*`, `__pycache__`), so running them doesn't trigger it.

**Get your own copy. Never share yours.** The map builder's licence lets each person use and change their own copy, including for our paid game, but forbids copying, sharing or uploading any part of it, so it is not in this repo or the vault and must not go in a chat, Discord or a drive. The voxel pack has no licence file, so it is handled the same way. Download both zips yourself from the author's Discord server (step 2). What the skills make (maps, meshes, Luau) is ours and gets committed like any other asset.

1. **Install Blender** (4.x or newer) and **Python** with `numpy` and `Pillow` (preview sheets, contact sheets, the voxel pack's `trace_ref.py`).

   Windows:
   ```powershell
   winget install --id BlenderFoundation.Blender -e
   ```
   ```powershell
   winget install --id Python.Python.3.12 -e
   ```
   ```powershell
   py -m pip install numpy pillow
   ```
   For the map builder's `.sh` scripts in Git Bash, set `BLENDER` to the full path of `blender.exe` (under `C:\Program Files\Blender Foundation\`). The voxel pack's `.ps1` scripts find it there by themselves.

   macOS:
   ```bash
   brew install --cask blender
   ```
   ```bash
   brew install python numpy pillow
   ```
   Check with `blender --version`. If it says "command not found", add `export BLENDER=/Applications/Blender.app/Contents/MacOS/Blender` to `~/.zshrc` and restart the terminal.

2. **Download both zips** yourself from the author's Discord server, [discord.gg/lihfolk](https://discord.gg/lihfolk): join it with your own Discord account, then download `LihFolk-Stud-Voxel-Pack-Full.zip` from [its channel](https://discord.com/channels/1553505173136081030/1570176865962958899) (the link opens once you've joined) and the folk map generation (Blender logic) zip from [its channel](https://discord.com/channels/1553505173136081030/1573065811504140308). Don't ask a teammate to send theirs. Keep the file names; the commands below expect them in your Downloads folder.

3. **Check the zips are the audited ones** before unzipping. The exception covers only these exact files:

   | Zip | SHA-256 |
   |---|---|
   | `LihFolk-Stud-Voxel-Pack-Full.zip` | `a33006d7bf0f3c605e0ee51589463a7a9a9c24b3856357dfddf85bcde023c350` |
   | folk map generation (Blender logic) | `cc6c12d7e22801c6eda2d62c24d711ef6f2a9eb78d450ee198e1d890188e69e0` |

   macOS:
   ```bash
   shasum -a 256 ~/Downloads/LihFolk-Stud-Voxel-Pack-Full.zip ~/Downloads/"folk map generation (blender logic).zip"
   ```

   Windows (PowerShell):
   ```powershell
   Get-FileHash "$env:USERPROFILE\Downloads\LihFolk-Stud-Voxel-Pack-Full.zip", "$env:USERPROFILE\Downloads\folk map generation (blender logic).zip"
   ```

   If a hash is different (for example the author posted a new version), don't unzip it: tell the owner, who audits it and updates these hashes and the pins in ragdoll-meme-party's `tools/agent/check-onboarding.sh`.

4. **Unzip each one into your skills folder**, so `SKILL.md` sits directly inside: `~/.claude/skills/roblox-map-builder/SKILL.md` and `~/.claude/skills/lihfolk-stud-voxel/SKILL.md`.

   macOS:
   ```bash
   mkdir -p ~/.claude/skills
   ```
   ```bash
   unzip -q ~/Downloads/LihFolk-Stud-Voxel-Pack-Full.zip -d ~/.claude/skills/
   ```
   ```bash
   unzip -q ~/Downloads/"folk map generation (blender logic).zip" -d ~/.claude/skills/
   ```
   ```bash
   chmod -R u+rwX ~/.claude/skills/lihfolk-stud-voxel ~/.claude/skills/roblox-map-builder
   ```
   The voxel zip was made on Windows: `unzip` warns about backslashes and still puts the files in the right folders, and the `chmod` unlocks a folder that would otherwise say "Permission denied". If your browser saved a zip under another name (for example `folk_map_generation_blender_logic.zip`), use that name.

   Windows (PowerShell):
   ```powershell
   New-Item -ItemType Directory -Force "$env:USERPROFILE\.claude\skills" | Out-Null
   ```
   ```powershell
   Expand-Archive -LiteralPath "$env:USERPROFILE\Downloads\LihFolk-Stud-Voxel-Pack-Full.zip" -DestinationPath "$env:USERPROFILE\.claude\skills" -Force
   ```
   ```powershell
   Expand-Archive -LiteralPath "$env:USERPROFILE\Downloads\folk map generation (blender logic).zip" -DestinationPath "$env:USERPROFILE\.claude\skills" -Force
   ```

   Check that `SKILL.md` is directly inside each folder, not one level deeper. If it is deeper, move the inner folder up.

5. **Test the voxel pack.** It must print `RIG_OK` and write `examples/brick/out_Oak/render/Oak_tex.png` inside the skill folder.

   macOS:
   ```bash
   cd ~/.claude/skills/lihfolk-stud-voxel && "${BLENDER:-blender}" -b --factory-startup --python examples/brick/props_brick.py -- render Oak
   ```

   Windows (PowerShell, `blender.exe` from the newest folder under `C:\Program Files\Blender Foundation\`):
   ```powershell
   cd "$env:USERPROFILE\.claude\skills\lihfolk-stud-voxel"; & (Get-ChildItem 'C:\Program Files\Blender Foundation\*\blender.exe' | Sort-Object FullName -Descending | Select-Object -First 1).FullName -b --factory-startup --python examples\brick\props_brick.py -- render Oak
   ```

6. **Use them.** After the restart below, the agent picks them by itself when a task fits: a map, lobby or zone (Cafeteria Clash and later maps) goes to `roblox-map-builder`; a stud, voxel or blocky character, skin, weapon, prop or vehicle goes to `lihfolk-stud-voxel`. To be sure, start your message with the skill name, for example `/roblox-map-builder build the Cafeteria Clash graybox` or `/lihfolk-stud-voxel make a stud-style Rubber Chicken Blaster`. A map with props in it uses both.

Then install the **`lihfolk` plugin** (LihFolk Vault V2 v2.5.0, CC BY 4.0 in the public repo; the release zip's stricter licence is under review, see the asset pack below) from the vault, never from GitHub (ragdoll-meme-party #152). It adds 22 skills (a search over 1,333 Roblox notes; remote, DataStore, exploit, monetization and performance reviews; systems, UI, tutorial, VFX, SFX and worldbuilding guides), 6 commands (`/lihfolk:audit`, `/lihfolk:council`, `/lihfolk:new-system`, `/lihfolk:assets`, `/lihfolk:learn`, `/lihfolk:trend-game`), 3 agents and a hook that checks every `.lua`/`.luau` file the agent writes or edits for deprecated APIs, unvalidated remotes and unsafe DataStore and ProcessReceipt code. Its asset pack is a separate download (below). The owner copied the public repo into the vault's `LihFolk/` folder and audited it (vault: Claude Code Plugins Verified). Installing from that folder means updates only ever come from the vault, never from the author.

From the folder that holds both repos:

```bash
claude plugin marketplace add "$PWD/rmp-vault/LihFolk"
claude plugin install lihfolk@lihfolk
```

Windows (PowerShell, from the folder that holds both repos):

```powershell
claude plugin marketplace add "$PWD\rmp-vault\LihFolk"
claude plugin install lihfolk@lihfolk
```

Inside a Claude Code session the same steps are `/plugin marketplace add <full path to rmp-vault>/LihFolk` and `/plugin install lihfolk@lihfolk`. If you ever added the GitHub marketplace (`lihfolk-cy/v2-vault`), run `claude plugin marketplace remove lihfolk` first. When the owner updates `LihFolk/` in the vault, pull the vault, then run `claude plugin marketplace update lihfolk` and `claude plugin update lihfolk@lihfolk`.

Rules for this repo:
- **Don't run `/lihfolk:new-system` here.** It copies `LihFolk*` modules straight into `src/` and adds `tests/Runner.luau`, whose `getfenv`/`setfenv` fail our backdoor scan. Our code is written in `src/`; licensed third-party material goes in `third_party/` with its source and terms (HANDOFF rule 8).
- `quality-score`, `/lihfolk:learn` and `/lihfolk:new-system` write a `.lihfolk/` folder into the project. It's in `.gitignore`; never force-add it.
- `/lihfolk:audit`, the hook and the review skills only read and report. Use them freely in your own agent review (AGENTS.md, "Reviewing your own PR").
- The LihFolk notes are general Roblox know-how. When they disagree with HANDOFF, an issue or our own vault notes, ours win. Some skills overlap `roblox-skills` and `llm-council`; the repo's rules decide.
- The hook can be turned off for one session with `LIHFOLK_HOOK=off`.

In ragdoll-meme-party, `tools/agent/check-onboarding.sh` reports the plugin missing, a `lihfolk` marketplace that points at GitHub, and a vault copy that differs from the audited one (SHA-256 `5c4cf9104a0bda1fe27686cb9d75eb66720f32560ad11b6692c8e9efed72c2aa`). The plugin's marketplace source is `./`, so the whole `LihFolk/` folder is the installed plugin, and the hash covers every file in it (notes, scripts, the Obsidian graph plugin), skipping only caches and build output (`.cache`, `__pycache__`, `out_*`, `*.pyc`, `.DS_Store`). If it warns about the vault copy, don't update the plugin and tell the owner.

Then install the **LihFolk Asset Pack** (ragdoll-meme-party #156): 815 model pieces, 204 materials, 48 skies, R15 animations and VFX that the plugin's `/lihfolk:assets`, worldbuilding and VFX skills search before building anything in Blender. They look in `LIHFOLK_ASSETS`, then `~/LihFolk-Assets`; the steps below use `~/LihFolk-Assets`, so you don't need to set anything.

**Get your own copy. Never share yours.** The pack's licence lets us use and modify the assets in our games, paid ones included, and upload them to Roblox as private assets, but forbids redistributing them, so the pack is not in this repo or the vault (ragdoll-meme-party keeps a curated subset in its `third_party/rmp-kit/`; bonk-deck takes nothing from that folder). Download it yourself from the GitHub release; don't send it to a teammate or put it in a chat or a drive. `Dataset/` inside it is scored practice attempts: study only, never in the game. **Licence under review:** the zip's own `LICENSE.md` is the stricter LihFolk licence ("from version 2.5.0 onward", no re-uploading or redistributing the vault, plugin or skills), while the public repo at the same version says CC BY 4.0. Until the owner settles which applies, follow the stricter one for everything from the zip.

1. **Download** `LIH.FOLK.VAULT.V2.FULL.zip` (1.4 GB) from [release v2.5.0](https://github.com/lihfolk-cy/v2-vault/releases/tag/v2.5.0) into your Downloads folder. Only that file: don't follow its `START HERE.txt`, and don't add the GitHub marketplace it mentions (the plugin comes from the vault, above).

   macOS:
   ```bash
   gh release download v2.5.0 -R lihfolk-cy/v2-vault -p LIH.FOLK.VAULT.V2.FULL.zip -D ~/Downloads
   ```

   Windows (PowerShell; `~` isn't expanded there, so use the full path):
   ```powershell
   gh release download v2.5.0 -R lihfolk-cy/v2-vault -p LIH.FOLK.VAULT.V2.FULL.zip -D "$env:USERPROFILE\Downloads"
   ```

2. **Check the zip is the audited one** before unzipping. It must be `63a924b9fc03fbd3eb87c6c9183db31537f9ae1c6d43b602a48930d7bdedb3af`:

   macOS:
   ```bash
   shasum -a 256 ~/Downloads/LIH.FOLK.VAULT.V2.FULL.zip
   ```

   Windows (PowerShell):
   ```powershell
   (Get-FileHash "$env:USERPROFILE\Downloads\LIH.FOLK.VAULT.V2.FULL.zip").Hash.ToLower()
   ```

   If it's different, don't unzip it: tell the owner, who audits the new version and updates this hash and the pin in ragdoll-meme-party's `tools/agent/check-onboarding.sh`.

3. **Unzip only the asset pack** to `~/LihFolk-Assets`, so `INDEX.md` sits directly inside it. The zip's `LihFolk Vault V2/` folder is the plugin you already have from the vault; leave it out. The first command removes an old or changed `~/LihFolk-Assets` and any leftover `lihfolk-unzip` folder, so a reinstall replaces the pack instead of moving the new one inside the old one. Your own files never go in `~/LihFolk-Assets` (step 4), so nothing of yours is lost. If you moved the pack and set `LIHFOLK_ASSETS`, remove that folder instead of `~/LihFolk-Assets` before you move the new copy there.

   macOS:
   ```bash
   rm -rf ~/LihFolk-Assets ~/Downloads/lihfolk-unzip
   ```
   ```bash
   unzip -q ~/Downloads/LIH.FOLK.VAULT.V2.FULL.zip 'LihFolk Asset Pack/*' -d ~/Downloads/lihfolk-unzip
   ```
   ```bash
   mv ~/Downloads/lihfolk-unzip/"LihFolk Asset Pack" ~/LihFolk-Assets && rmdir ~/Downloads/lihfolk-unzip
   ```

   Windows (PowerShell; it unzips everything first, then keeps the pack):
   ```powershell
   Remove-Item -Recurse -Force -ErrorAction SilentlyContinue "$env:USERPROFILE\LihFolk-Assets", "$env:USERPROFILE\Downloads\lihfolk-unzip"
   ```
   ```powershell
   Expand-Archive -LiteralPath "$env:USERPROFILE\Downloads\LIH.FOLK.VAULT.V2.FULL.zip" -DestinationPath "$env:USERPROFILE\Downloads\lihfolk-unzip"
   ```
   ```powershell
   Move-Item "$env:USERPROFILE\Downloads\lihfolk-unzip\LihFolk Asset Pack" "$env:USERPROFILE\LihFolk-Assets"; Remove-Item -Recurse "$env:USERPROFILE\Downloads\lihfolk-unzip"
   ```

   You can delete the zip afterwards. To keep the pack somewhere else, move the folder and set `LIHFOLK_ASSETS` to its full path in your shell profile.

4. **Use it.** After the restart below, `/lihfolk:assets setup` should find the pack and its `INDEX.md`. Ask for a piece with `/lihfolk:assets <what you need>`. A piece still goes into the game through its issue: check it against the vault's `Design/Bonk Deck Art Direction.md` and the phone budgets, and never edit or add files inside `~/LihFolk-Assets` (copy what you need into the project instead).

In ragdoll-meme-party, `tools/agent/check-onboarding.sh` reports the pack missing, or a copy that differs from the audited one. Hashing 1.4 GB every session would be too slow, so the pin covers every file's path and size, any symlink and its target, and the full contents of every file except plain media (images, GLB, video, audio), which can't hold code. That reads about 15 MB. If it warns, don't use the pack: redo step 3 (it removes the old copy first) from the checked zip, or tell the owner.

Restart Claude Code. **Done when:** `/plugin` shows `superpowers`, `roblox-skills` and `lihfolk` installed and enabled, `/lihfolk:audit` shows up, `/lihfolk:assets setup` finds the asset pack, and asking "List the Roblox skills you can use in this project" names the `roblox-skills:` set (for example `roblox-luau`, `roblox-networking`, `roblox-security`, `roblox-ui`, `roblox-testing`, `roblox-studio-mcp`), `game-superpowers`, `folk-stud-ui`, `roblox-map-builder` and `lihfolk-stud-voxel`.

#### Everything else

These are the rest of the owner's (waleedA13) setup. **Required** ones are part of the checklist. **Optional** ones are up to you; the six marked "no verdict yet" have no security verdict in the vault's Claude Code Plugins Verified note, so they stay optional until one is added there. Install only from these canonical repos, never from Discord, Google Drive or link-in-bio files (vault: Research/AI-Pipeline/Claude Code Plugins Verified).

**Plugins.** In a Claude Code session, add each marketplace once, then install each plugin from it. Example:

```text
/plugin marketplace add obra/superpowers-marketplace
/plugin install superpowers@superpowers-marketplace
```

| Plugin (what it adds) | Marketplace repo | Install name | Status |
|---|---|---|---|
| superpowers (test-first, debugging, verification, planning, code review skills) | `obra/superpowers-marketplace` | `superpowers@superpowers-marketplace` | Required, everyone (required core) |
| roblox-skills (Luau, networking, security, UI, data stores, testing, Studio MCP) | `EL4CTEO/roblox-skills` | `roblox-skills@roblox-skills` | Required, everyone (required core) |
| lihfolk (LihFolk notes search, code reviews, Luau check hook; ragdoll-meme-party #152) | Vault folder `rmp-vault/LihFolk`, never GitHub | `lihfolk@lihfolk` | Required, everyone (required core) |
| ponytail (smallest change that solves the task) | `DietrichGebert/ponytail` | `ponytail@ponytail` | Recommended |
| andrej-karpathy-skills (coding guidelines) | `multica-ai/andrej-karpathy-skills` | `andrej-karpathy-skills@karpathy-skills` | Optional (no verdict yet) |
| code-review | `anthropics/claude-plugins-official` | `code-review@claude-plugins-official` | Recommended |
| skill-creator (write and test new skills) | `anthropics/claude-plugins-official` | `skill-creator@claude-plugins-official` | Recommended |
| frontend-design | `anthropics/claude-plugins-official` | `frontend-design@claude-plugins-official` | Required for feel / front end |
| UI UX Pro Max (styles, palettes, UX rules) | `nextlevelbuilder/ui-ux-pro-max-skill` | `ui-ux-pro-max@ui-ux-pro-max-skill` | Required for feel / front end, recommended for world / art |
| hyperframes (video and clip tools) | `heygen-com/hyperframes` | `hyperframes@hyperframes` | Optional (no verdict yet) |
| brag (launch video from the project) | `latent-spaces/brag` | `brag@brag` | Optional (no verdict yet) |
| claude-seo (SEO audits, for store pages and sites) | `AgriciDaniel/claude-seo` | `claude-seo@agricidaniel-claude-seo` | Optional (no verdict yet) |
| i-have-adhd (shorter, focused answers) | `ayghri/i-have-adhd` | `i-have-adhd@i-have-adhd` | Optional (no verdict yet) |
| neon-postgres (Neon database skills; needs a Neon sign-in through `/mcp`) | `neondatabase/agent-skills` | `neon-postgres@neon` | Optional (no verdict yet; unused by the game) |

**Standalone skills.** `game-superpowers` comes from its own repo (`mike007jd/game-superpowers`, MIT) through the required core above. The owner's other three standalone skills are shared in the vault, in `Agent-Skills/` (part 4 must be done first). Copy them into your own skills folder, then restart Claude Code:

```bash
cp -R rmp-vault/Agent-Skills/llm-council rmp-vault/Agent-Skills/security-audit rmp-vault/Agent-Skills/stop-slop ~/.claude/skills/
```

Windows (PowerShell, from the folder that holds both repos):

```powershell
Copy-Item -Recurse rmp-vault\Agent-Skills\llm-council, rmp-vault\Agent-Skills\security-audit, rmp-vault\Agent-Skills\stop-slop "$env:USERPROFILE\.claude\skills\"
```

| Skill | What it does | Source |
|---|---|---|
| `game-superpowers` | Game design, game feel and pacing, visuals, VFX and playtest critique | `npx skills add mike007jd/game-superpowers` (required core) |
| `folk-stud-ui` | Builds and tunes Roblox menus in a studded sticker style through the Studio MCP | Vault `Agent-Skills/` (required core, ragdoll-meme-party #147) |
| `roblox-map-builder` | Builds whole maps in headless Blender and exports them Roblox-ready | Your own copy from the author (required core, ragdoll-meme-party #150) |
| `lihfolk-stud-voxel` | Builds stud-style voxel creatures, bosses, props and vehicles in headless Blender | Your own copy from the author (required core, ragdoll-meme-party #150) |
| `llm-council` | Runs a decision past five advisor viewpoints | Vault `Agent-Skills/` |
| `security-audit` | Security review and audit workflow | Vault `Agent-Skills/` |
| `stop-slop` | Removes AI writing patterns from prose (MIT, by Hardik Pandya) | Vault `Agent-Skills/` |

When the owner updates one in the vault, copy it again after your next vault pull.

**Built-in skills.** Skills such as docx, pdf, pptx, xlsx and deep-research come with your Claude account (Settings, Capabilities, Skills on claude.ai) and appear in Claude Code once you're signed in. Nothing to install.

**Check it:** `/plugin` lists every plugin above as installed and enabled, and asking the agent "List the skills you can use" names `roblox-skills:roblox-ui`, `superpowers:test-driven-development`, `game-superpowers`, `folk-stud-ui` and `stop-slop`.

Before adding any plugin not in this table: check its source, its hooks and known vulnerabilities, add a verdict to the vault note above, and ask the owner. Blender MCP is allowed only under the layered rules in [docs/ISSUES.md](ISSUES.md) (Design research block, from ragdoll-meme-party #132), because of CVE-2026-10688. Already rejected: ShiroKSH's Studio skill (a second Studio bridge), lihfolk's Discord and Google Drive vault downloads (the zip that tells the agent to "install everything"), /sfx-designer. Owner exceptions (issue numbers are ragdoll-meme-party's): `folk-stud-ui` (Discord attachment, audited, #147), `roblox-map-builder` and `lihfolk-stud-voxel` (Discord attachments, audited, own copy each, #150), and the `lihfolk` plugin (public GitHub repo copied into the vault and audited, installed only from the vault, #152). The LihFolk Asset Pack is data, not a plugin: each person's own copy of the audited GitHub release zip (#156).

### 5.4 MCP servers

| Server | Needed by | Setup |
|---|---|---|
| **Roblox Studio MCP** (official, built into Studio) | Everyone who works in Studio | ragdoll-meme-party's [docs/AGENT-SETUP.md §3](https://github.com/waleedA13/ragdoll-meme-party/blob/main/docs/AGENT-SETUP.md#3-studio-mcp-official-built-into-studio): Studio, Assistant, ⋯, Manage MCP Servers, Enable Studio as MCP server, Quick connect for Claude Code. Use only this one. |
| **Obsidian vault MCP** (`@bitbonsai/mcpvault`) | Optional | Lets the agent search the vault through Obsidian-style tools. Plain `grep` on the clone works too. Pin the version: `claude mcp add obsidian --scope user -- npx -y @bitbonsai/mcpvault@0.18.4 "<full path to rmp-vault>"` |
| **Figma MCP** (official, `mcp.figma.com/mcp`) | Optional, feel / front end | Figma sign-in, nothing to download. Don't feed it other games' UI to copy. |
| **ElevenLabs MCP** (official, `elevenlabs/elevenlabs-mcp`) | Optional, sound | Your own API key in `.env`, never committed. Only on a plan that allows commercial use. |

Check with `/mcp`: each server you added shows as connected.

### 5.5 Keys (only if your role uploads assets)

Follow ragdoll-meme-party's [docs/AGENT-SETUP.md §6](https://github.com/waleedA13/ragdoll-meme-party/blob/main/docs/AGENT-SETUP.md#6-asset-uploads): your own group key named `<github-name>-assets`, Assets API read + write only, in `.env` (copy [.env.example](../.env.example)). The key check script is ragdoll-meme-party's ([tools/assets/check-key.sh](https://github.com/waleedA13/ragdoll-meme-party/blob/main/tools/assets/check-key.sh)); bonk-deck has no `tools/assets/` yet. Never paste a key into a chat, issue, PR or Discord.

## 6. Read before your first task

1. [AGENTS.md](../AGENTS.md) and [HANDOFF.md](../HANDOFF.md), all of it once.
2. [docs/ISSUES.md](ISSUES.md): labels, picking an issue, the Agent prompt. Design issues (feel, world & art, and player animation) also carry a Design research section: research references first, original assets only, safe tools only.
3. [docs/PERSONAS.md](PERSONAS.md): every issue and PR is checked against these seven players.
4. [docs/CI.md](CI.md): test-first workflow and the checks.
5. In the vault: `README.md`, `Ideas/Bonk Deck Merged Plan.md`, `Design/Quality Standards.md`, `Design/Bonk Deck Art Direction.md`. Feel and world / art also read `Research/VFX/`, `Research/UI-UX/` and `Research/Game-Feel/`. The programmer reads `Research/Game-Feel/` too, for player animations.

## 7. Verification checklist

Do these in order on an up-to-date `main`. Every box must pass before your first contribution. If one fails, see Troubleshooting in ragdoll-meme-party's [docs/AGENT-SETUP.md](https://github.com/waleedA13/ragdoll-meme-party/blob/main/docs/AGENT-SETUP.md#troubleshooting) or ask in Discord.

**Accounts and security**
- [ ] Roblox age check done, and Roblox 2-Step Verification on with an authenticator app.
- [ ] GitHub 2FA on, recovery codes saved in a password manager. GitHub, Settings, Password and authentication shows two-factor authentication as enabled.
- [ ] Discord 2FA on.
- [ ] "done" message sent to the owner (1.1 step 5).
- [ ] `git check-ignore .env` prints `.env` (your keys can't be committed).
- [ ] `gh auth status` shows you signed in, and `gh issue list` prints the open issues.
- [ ] `gh label list --search role` shows your role label.
- [ ] You're in Risotto Games, and Studio lists `BONK DECK Test` under the Group's experiences (not `BONK DECK Live`).

**Toolchain** (from the repo root)
- [ ] `rokit install` and `wally install` finish without errors.
- [ ] `stylua --check src tests tools jest.config.luau` and `selene src tests tools` pass.
- [ ] `rojo build -o build.rbxl` writes the place. It has no map, so every fight in it ends in about 3 s: to playtest fights, see [CI.md, "Playtest a build that has the map"](CI.md#playtest-a-build-that-has-the-map).
- [ ] `jest-roblox` passes every spec (about a minute; Studio must be signed in).
- [ ] `rojo serve`, then Studio Plugins, Rojo, Connect shows `ServerScriptService.Server`, `StarterPlayerScripts.Client` and `ReplicatedStorage.Shared`.

**Vault**
- [ ] `gh auth setup-git` was run, and `git -C ../rmp-vault pull --rebase` works without a password prompt.
- [ ] `bonk-deck/` and `rmp-vault/` sit side by side in the same folder.
- [ ] Obsidian is open on the `rmp-vault` folder (not a new empty vault), and **Git: Pull** from the command palette shows no error.

**Agent**
- [ ] Start `claude` in the repo with Obsidian closed: the hook opens it (or asks you to).
- [ ] Ask "What must you read before starting a task here?": it names `AGENTS.md`, `HANDOFF.md` and the vault without being pointed there.
- [ ] Required core: `superpowers`, `roblox-skills` and `lihfolk` show as enabled in `/plugin` (`lihfolk` from the vault's `LihFolk/` folder), `game-superpowers`, `folk-stud-ui`, `roblox-map-builder` and `lihfolk-stud-voxel` are installed, the voxel pack's Oak test prints `RIG_OK`, `/lihfolk:assets setup` finds the asset pack in `~/LihFolk-Assets` (or `LIHFOLK_ASSETS`), and the agent lists the Roblox skills when asked (5.3, "Done when").
- [ ] Feel / front end only: `/plugin` also shows `ui-ux-pro-max` and `frontend-design` enabled.
- [ ] `/mcp` shows the Roblox Studio server connected.
- [ ] On a local Baseplate, the agent lists the open places, reads `Workspace`, creates and deletes a test Part, runs a playtest with one server line, and reads the Output.
- [ ] Ask the agent to commit something: it shows you the message first and adds no co-author trailer or tool attribution.

**First contribution**
- [ ] Pick an issue with your role label ([docs/ISSUES.md](ISSUES.md), "Picking the next issue"), paste its Agent prompt into a new session, and follow HANDOFF §4 to claim it with a draft PR.

When every box is ticked, post "setup done" in Discord.
