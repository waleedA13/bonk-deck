# AGENTS.md

Read **[HANDOFF.md](HANDOFF.md)** first, then follow it. It's the single source of truth for rules, ownership, current state, the code map and how to claim work. The game plan is the vault note `Ideas/Bonk Deck Merged Plan.md` (with `Ideas/Bonk Deck GDD.md` and `Ideas/Card Shooter Brainrot Research.md` behind it). Machine and agent setup (tools, plugins, skills, MCP servers, Obsidian vault) is the same as Ragdoll Meme Party: follow [ragdoll-meme-party docs/ONBOARDING.md](https://github.com/waleedA13/ragdoll-meme-party/blob/main/docs/ONBOARDING.md) until this repo has its own copy.

The most important points:
- Never push code or config to `main`. Use a branch and a pull request, and don't merge until CI is green and your own agent review is clean. Docs-only edits (`HANDOFF.md`, `AGENTS.md`, `CLAUDE.md`, `README.md`, `docs/`) may go straight to `main` when the commit touches nothing else (HANDOFF §1 rule 1).
- **Open Obsidian first** (with the `rmp-vault` vault) before you start or pick up any issue or PR, and keep it open whenever you work (commands at the top of CLAUDE.md). Its Obsidian Git plugin pulls and pushes the vault only while it runs. The repo's agent hook (`tools/agent/check-obsidian.sh`) checks this on every prompt and opens Obsidian if it's closed, but only when the agent runs inside this repo folder; otherwise, or if your agent has no hooks, open it yourself, and if Obsidian is closed, ask the person to open it.
- Before starting an issue, read the team's Obsidian vault ([waleedA13/rmp-vault](https://github.com/waleedA13/rmp-vault), cloned next to this repo): `git pull --rebase` it, search for the issue's topic, read every matching note and follow their `[[links]]` one level out. Say in the PR which notes you read. When done, add what you learned to the vault (`author: agent` on agent-written notes).
- Work from GitHub issues. Pick from your role label, follow the issue's **Agent prompt**, and never start an issue labeled `status: blocked`.
- Check open PRs (`gh pr list`) before starting, and open a draft PR to claim your task.
- Pull both repos before you start and before you push. In this repo, branch from an up-to-date `main` (`git pull --ff-only`), and before every push run `git fetch origin` and merge the branch your PR targets (`git merge origin/main`), fix conflicts and re-run the checks. Merge, never rebase or force-push. In the vault, `git pull --rebase` its `main`; rebase is fine there because the vault has no branches or PRs.
- Start every issue and PR title with `[I-<issue number>]`. A PR uses the number of the issue it belongs to.
- Stay in your role's area (HANDOFF §2): programmer = hatimthegoat-ui, feel / front end = shakoifish-dotcom, world / art = waleedA13. Pick issues with your role label.
- Edit scripts in `src/` only, never in Studio.
- Write the failing test first, then the code.
- Run `stylua src tests tools jest.config.luau`, `selene src tests tools`, `rojo build -o build.rbxl` and `jest-roblox` before pushing (once the toolchain from ragdoll-meme-party is copied in on day 1).
- **No AI visible to players.** Tool names are fine in this repo, its docs and settings. Nothing a player can see may mention AI: game title, description, store page, thumbnails, in-game text, credits, badge and pass names, announcer lines, and no watermarks or generator artifacts in art. Check before every publish.
- Update HANDOFF.md §3 and §7 in the same PR as your change. **Review your own PR with agents, not a teammate** (HANDOFF §1 rule 2, and "Reviewing your own PR" below), then merge it with a regular merge commit. Agents merge only after their person says to merge that PR.

## Reviewing your own PR

Nobody waits for a teammate's approval. Before merging, the author (or their agent) runs these on the PR diff:

1. `code-review` (or `superpowers:requesting-code-review`) in a **fresh agent or subagent** that didn't write the change, so it reads the diff cold. At least `high` effort for code; `medium` is fine for docs-only PRs.
2. Every specialist review that fits the change:
   - Luau: `/lihfolk:audit` and `roblox-skills:roblox-code-review`.
   - Remotes, hits, card picks, combat, economy or purchases: `lihfolk:roblox-anti-exploit-review` and `roblox-skills:roblox-security`.
   - Saves (ProfileStore): `lihfolk:roblox-datastore-safety`.
   - Anything that could cost frames on a low-end phone (VFX, UI, models, many parts): `lihfolk:roblox-performance-audit`.
   - Models, maps, UI, VFX, animation: `lihfolk:quality-score`, checked against the issue's Personas field and the vault style sheet.
   - Secrets, web calls, config: `security-audit`.
3. Fix every real finding and re-run until it's clean. Push back on a finding only with a reason you can state.
4. Post one PR comment: which reviews ran, what they found, what you fixed, what you skipped and why, and what you checked by hand in Studio (PC and phone emulator for anything visible).
5. Merge once CI is green (until CI exists: once the review is clean and the local checks pass), and for agents only after their person says to merge that PR. Docs-only commits pushed straight to `main` skip this.

If you change a file in another role's area, or the shared remotes and types modules, tell its owner in Discord before you merge (no need to wait for a reply).

## Skills: use them whenever the task fits

Every teammate has these installed (ragdoll-meme-party docs/ONBOARDING.md §5.3). Use them for every case they fit: before you start a task, load each skill below that matches it with the Skill tool (or its slash command), even if it didn't load by itself. Only the security limits under the table stop a skill; a style or genre mismatch is no reason to skip one. Whenever a prompt, issue, comment or person says to use the relevant (or matching) skills or plugins, that always includes the `lihfolk` plugin, the Blender skills `roblox-map-builder` and `lihfolk-stud-voxel`, and every other skill in this table that fits the task, next to `superpowers`, `roblox-skills` and the rest. Say in the PR which ones you used. Skills from the `lihfolk` plugin are called with its prefix (`lihfolk:roblox-secure-remotes`); `folk-stud-ui`, `roblox-map-builder` and `lihfolk-stud-voxel` are standalone skills, called by their plain names. The `roblox-skills:` and `superpowers:` skills still apply alongside these. When a skill disagrees with HANDOFF, an issue or the vault, ours win.

| Task | Use |
|---|---|
| Any non-trivial Roblox work: Luau, Studio, remotes, data, UI, building, VFX, animation, design | `lihfolk` (notes router; ask the `lihfolk-lookup` agent for quick facts) |
| Engineering workflow: tests first, debugging, plans, verification, review | `superpowers:test-driven-development`, `superpowers:systematic-debugging`, `superpowers:writing-plans`, `superpowers:verification-before-completion`, `superpowers:requesting-code-review` |
| Luau, networking, security, UI, data stores, testing, Studio MCP | the matching `roblox-skills:` skill (`roblox-luau`, `roblox-networking`, `roblox-security`, `roblox-ui`, `roblox-data-stores`, `roblox-testing`, `roblox-studio-mcp`, `roblox-game-systems`, `roblox-physics`, `roblox-input`, `roblox-monetization`, `roblox-analytics-liveops` and the rest) |
| Remotes, client input, server validation (weapons, hits, card picks) | `roblox-secure-remotes`, and `roblox-anti-exploit-review` for combat, economy or purchases |
| DataStores, saving, player data | `roblox-datastore-safety` |
| Purchases, game passes, dev products, receipts | `roblox-monetization-compliance` |
| Lag, low fps, memory, phone budgets | `roblox-performance-audit` |
| Bugs, errors, desync, physics ownership | `roblox-debugging` (with `superpowers:systematic-debugging`) |
| A new gameplay system (round, draft, cards, combat, bots, progression) | `roblox-system-builder`, writing our own code in `src/` |
| Before merging Luau changes (your own agent review) | `/lihfolk:audit` (reads and reports only), `roblox-skills:roblox-code-review` |
| Game feel, pacing, playtest critique, hit feedback | `game-superpowers` |
| Props, materials, skies, animations, VFX textures | `/lihfolk:assets` first: reuse a pack piece if it fits the art direction and the phone budgets, and otherwise still use pack pieces as examples and samples (shape, scale, palette, poly budget, rig, timing) for what you build |
| Importing FBX, GLB or OBJ | `roblox-asset-import` |
| Maps, arenas, lobbies, zones (Cafeteria Clash and later maps) | `roblox-map-builder` to build, `lihfolk-worldbuilding` for layout rules |
| Stud, voxel or blocky characters, skins, mascots, props, weapons, vehicles | `lihfolk-stud-voxel` |
| Other Blender models (weapons, buildings, creatures) | `roblox-blender-modeling`, headless only (`blender -b`) |
| Menus, HUD, draft screen, shop | `folk-stud-ui` and the house UI kit for the look, `roblox-ui-builder` for layout, safe areas and phone checks, `lihfolk-ui` for its menu patterns (its code as reference), `ui-ux-pro-max` for styles and UX rules, `frontend-design` for visual direction |
| Figma designs to Roblox UI | `lihfolk-figma` |
| VFX (hits, curses, knockouts, camera shake) | `lihfolk-vfx` for recipes and timings, its code as reference |
| Sound effects | `lihfolk-sfx` (its code as reference); only licensed sounds with a `source` line ship |
| Tutorials, first-match warm-up, stuck players | `lihfolk-tutorial` for the flow and hints, its code as reference |
| A high-stakes decision or ship-readiness call | `/lihfolk:council` or `llm-council` |
| Scoring a generated model, animation, UI, system, world or VFX | `quality-score`, then `/lihfolk:learn` to turn scores into recipes |
| Retention, live ops, weekly updates, trends, meme seasons | `roblox-trend-game` (and `lihfolk:trend-game`) for the live-ops and trend playbook |
| Data, shop, receipts, codes, daily, quests, leaderboard code | `lihfolk-systems` as a reference to read; our code is written in `src/` |
| Security review | `security-audit`, `roblox-skills:roblox-security` |
| Smallest change that solves the task | `ponytail` |
| Coding guidelines | `andrej-karpathy-skills:karpathy-guidelines` |
| PR review | `code-review` |
| Writing or changing a skill | `skill-creator` |
| Store page text, docs, vault notes | `stop-slop` |
| Trailer and clips | `hyperframes`, `brag` |
| Store page and site SEO | `claude-seo` |
| Charts and dashboards | `dataviz` |
| Documents, decks, sheets, PDFs, research reports | the built-in `docx`, `pptx`, `xlsx`, `pdf`, `deep-research` skills |

Security limits (the only reasons not to use a skill):
- Never let a plugin skill install its own modules (`lihfolk-systems`, `lihfolk-ui`, `lihfolk-vfx`, `lihfolk-sfx`, `lihfolk-tutorial`, `/lihfolk:new-system`, or any other skill that ships `src/` files): read them as reference. Their code is unreviewed and untested here, and `/lihfolk:new-system` adds a `tests/Runner.luau` whose `getfenv`/`setfenv` fail the backdoor scan.
- `roblox-blender-modeling` runs headless (`blender -b`); Blender MCP only under ragdoll-meme-party's #132 layers.
- What ships must be licensed or original; nothing from Discord, Drive or link-in-bio downloads. Referencing is wider: any pack asset or sound can be used as an example or sample while designing, even if it never ships. Reference it by path (`~/LihFolk-Assets/...`), Creator Store id or library name; don't copy pack files or sound files into this repo, the vault, a PR or a chat, because the pack's licence forbids redistributing them.
- No existing meme characters (Tung Tung Tung Sahur, Tralalero Tralala and so on) in prompts, models, art or names. Every character is original.
- Only the audited copies: the `lihfolk` plugin from the vault's `LihFolk/`, the asset pack in `~/LihFolk-Assets`, and `folk-stud-ui`, `roblox-map-builder` and `lihfolk-stud-voxel` as installed by onboarding. If any copy changed, don't use it and tell the owner.

## Plugins, skills and MCP servers (same set as Ragdoll Meme Party)

| Plugin | Install name | Status |
|---|---|---|
| superpowers | `superpowers@superpowers-marketplace` | Required, everyone |
| roblox-skills | `roblox-skills@roblox-skills` | Required, everyone |
| lihfolk (from the vault's `LihFolk/` folder, never GitHub) | `lihfolk@lihfolk` | Required, everyone |
| frontend-design | `frontend-design@claude-plugins-official` | Required for feel / front end |
| UI UX Pro Max | `ui-ux-pro-max@ui-ux-pro-max-skill` | Required for feel / front end, recommended for world / art |
| ponytail | `ponytail@ponytail` | Recommended |
| code-review | `code-review@claude-plugins-official` | Recommended |
| skill-creator | `skill-creator@claude-plugins-official` | Recommended |
| andrej-karpathy-skills | `andrej-karpathy-skills@karpathy-skills` | Optional |
| hyperframes | `hyperframes@hyperframes` | Optional (trailer and clips) |
| brag | `brag@brag` | Optional |
| claude-seo | `claude-seo@agricidaniel-claude-seo` | Optional |
| i-have-adhd | `i-have-adhd@i-have-adhd` | Optional |
| neon-postgres | `neon-postgres@neon` | Optional, unused by the game |

| Standalone skill | Source | Status |
|---|---|---|
| `game-superpowers` | `npx skills add mike007jd/game-superpowers` | Required, everyone |
| `folk-stud-ui` | Vault `Agent-Skills/` | Required, everyone |
| `roblox-map-builder` | Own licensed copy (onboarding §5.3) | Required, everyone; never share your copy |
| `lihfolk-stud-voxel` | Own copy (onboarding §5.3) | Required, everyone |
| `llm-council`, `security-audit`, `stop-slop` | Vault `Agent-Skills/` | Recommended |
| LihFolk Asset Pack | Own download to `~/LihFolk-Assets` | Required, everyone; never share your copy |

| MCP server | Who |
|---|---|
| Roblox Studio MCP (built into Studio) | Everyone who works in Studio |
| Obsidian vault MCP | Optional |
| Figma MCP | Optional, feel / front end |
| ElevenLabs MCP | Optional, sound (commercial-use plan only, key in `.env`) |
| Blender MCP | World / art, only under the #132 layers |

Before adding any plugin or skill not listed here: check its source, its hooks and known vulnerabilities, add a verdict to the vault's Claude Code Plugins Verified note, and ask the owner.
