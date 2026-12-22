# Issues, labels and agent prompts

Every piece of work is a GitHub issue. Each issue says **what order** it's done in, **how important** it is, and has an **agent prompt** that can be pasted into the agent's session to run it.

## Titles

**Every issue and PR title starts with `[I-<issue number>]`.**
- Issue: its own number, for example `[I-5] Card engine: ...`. Create the issue, then edit the title to add its number.
- PR: the number of the issue it belongs to, for example `[I-5] feat: card engine`. The description still says `Closes #5` (or `Part of #5` if it doesn't finish the issue).
- A PR with no issue: create the issue first, then use its number.
- Docs-only commits pushed straight to `main` (HANDOFF §1 rule 1) are titled `docs: ...`, or `[I-<n>] docs: ...` if they belong to an issue.

## Labels

| Label | Meaning |
|---|---|
| `Order 1` to `Order 7` | **Sequence.** Order 1 has no open dependencies. A higher order starts once the issues it lists under "Depends on" are closed. Issues with the same order can run in parallel. |
| `P0` | Critical: blocks other work or launch. Do now. |
| `P1` | High: needed for this milestone. |
| `P2` | Medium: should happen this milestone, can slip. |
| `P3` | Low: nice to have. |
| `type: feature` / `chore` / `art` / `marketing` | Kind of work |
| `area: server` / `client` / `shared` / `studio` | Where the work happens (`studio` = the Team Create place, `BONK DECK Test`) |
| `status: blocked` | Can't start or merge until every issue under "Depends on" is closed. Remove it as soon as the last one closes. |
| `status: in progress` | Someone is working on it: a claimed issue with a branch or draft PR, or a "Part of" PR merged with more to do. Also on draft PRs. |
| `status: in review` | A ready (non-draft) PR is open for it and waits for review or merge. Also on that PR. |
| `needs: owner` | Only the owner (waleedA13) can do it: accounts, money, keys, posting |
| `role: programmer` | Programmer, hatimthegoat-ui: server and shared gameplay scripts (weapons and hit validation, card engine, rounds, draft, Leader and Curses, bots), data saving, the shared remotes module, analytics, bug fixing, player animations, the first-person view (the held weapon's pose and its fire, reload, aim and swap motion), sound effects (finding, editing, uploading and wiring; feel picks), the Practice Range server |
| `role: feel` | Feel / front end, shakoifish-dotcom: UI (HUD, draft screen, spectator camera, settings, awards screen), VFX, hit feedback, mobile layout and aim-assist tuning, character skins, announcer lines, music and ambience, picking every sound take that ships |
| `role: world & art` | World / art, waleedA13: Cafeteria Clash map and its interactive props, weapon models, card art icons, cosmetic shop items, store icon, thumbnails, trailer |

Milestone: `Launch week (14 to 20 Dec)`. HANDOFF §2 has the full list of what each role owns.

## Picking the next issue

1. Open the current milestone.
2. Filter by **your role label** and skip anything labeled `status: blocked`. Take the **lowest Order** whose "Depends on" issues are all closed.
3. Within that, take the **highest priority** (P0 before P1).
4. Read the vault notes on the issue's topic (HANDOFF §4, step 3).
5. Claim it (HANDOFF §4): assign yourself and open a draft PR titled `[I-<n>] <type>: <summary>` that says `Closes #<n>`. Add `status: in progress` to the issue and the PR, then update the rest of the issue's labels (below).

## Keeping labels up to date

Labels only help if they're right. Update them at these points:

| When | What to do |
|---|---|
| You create an issue | Add one Order, one priority, one role, the type and area labels. Add `status: blocked` if any issue under "Depends on" is still open. |
| You claim an issue or open a draft PR | Add `status: in progress` to the issue and the draft PR. |
| You open a PR | Check the issue's labels still match the work (role, Order, priority, type, area). Fix any that changed. |
| You mark a PR ready | Swap `status: in progress` for `status: in review` on the issue and the PR. |
| A "Part of" PR merges and the issue has more to do | Set the issue back to `status: in progress` (or remove the status label if nobody is on the rest yet). |
| A PR merges and closes its issue | Remove `status: in progress` and `status: in review` from it. Find the open issues that list it under "Depends on". For each one whose dependencies are now all closed, remove `status: blocked`. |
| The scope or dependencies change | Update the labels and the "Depends on" field together. |

To find the issues that a closed issue unblocks:

```powershell
gh issue list --label "status: blocked" --search "#<closed issue> in:body"
gh issue edit <n> --remove-label "status: blocked"
```

To move an issue and its PR through the status labels:

```powershell
gh issue edit <n> --add-label "status: in progress"
gh pr edit <pr> --add-label "status: in progress"
gh issue edit <n> --remove-label "status: in progress" --add-label "status: in review"
gh pr edit <pr> --remove-label "status: in progress" --add-label "status: in review"
```

## Writing a new issue

Use the **Task** issue form. Fill in every field, including **Personas** (who the work helps or could hurt, out of the seven players in [PERSONAS.md](PERSONAS.md)), add one Order label, one priority label, one role label, the type and area labels and the milestone. Paste one of the prompt templates below into the "Agent prompt" field and fill in the `<...>` parts.

**A new screen or effect that shows game state needs two issues** (HANDOFF §2, "Contracts between roles"): a `role: programmer` issue for the server logic and the event it fires through the shared remotes module, and a `role: feel` issue for how it looks, moves and sounds on the client. Write both up front, and make the feel issue depend on the programmer one (or on event names already agreed in `src/shared/Remotes.luau` and `src/shared/Types.luau`), so neither role waits to find out it's needed.

**Every Agent prompt starts by telling the agent to read `HANDOFF.md` and `AGENTS.md`, then the team's Obsidian vault.** Not every agent loads `AGENTS.md` on its own, so the prompt is often the only way it sees the repo rules. Both templates below already do this; keep those steps when you edit them.

**Every design issue (`role: feel`, `role: world & art`, or a `role: programmer` player animation issue) has a Design research section** (art, models, animations, VFX, sound, UI, UX). Put it in the description, above the Agent prompt, and paste the same text into the Agent prompt just before `Rules:`. Use the block in [Design research block](#design-research-block) as it is; change it only to add issue-specific references.

### Design research block

```text
Design research (feel, world & art and player animation work: art, models, animations, VFX, sound, UI, UX):
1. Research before you build. For each part of this issue (model, animation, VFX, sound, HUD, flow), find how strong Roblox games and other well-made games handle the same moment (Studio playtests, Roblox games, YouTube or TikTok clips). Save small screenshots in the vault's `Assets/refs/` folder and link them from the issue's vault note, with two or three lines per reference on what makes it work. Don't commit screen recordings to the vault: attach them to the PR or link the source clip.
2. References are for study only. Everything we ship is original or licensed (HANDOFF rule 8): never trace, copy or re-export another game's art, audio or UI, and no existing meme characters. The one exception is a Creator Store asset that passes the insert_asset check in step 4, and only with the owner's OK. LihFolk Asset Pack pieces (`/lihfolk:assets`, including `Dataset/`) and `lihfolk-sfx` sounds are good examples and samples too, even when they don't ship: cite them by path (`~/LihFolk-Assets/...`), Creator Store id or library name, and don't copy their files into the vault or repo (licence).
3. Check the vault design rules first: `Design/Bonk Deck Art Direction.md` (section "Chosen", the shared style sheet from #3), `Design/Quality Standards.md`, `Research/VFX/` (mobile VFX budget), `Research/UI-UX/`, `Research/Game-Feel/`. Explain in the PR where your design follows them and where it doesn't. Menus and HUDs follow the style sheet; a new colour, font or frame style goes through the feel owner first.
4. Use the best tool for each asset, connected to the agent where that's safe:
   - Load the matching skills from the list in AGENTS.md ("Skills: use them whenever the task fits") before you build: `/lihfolk:assets` first for props, materials, skies, animations and VFX textures (reuse a pack piece if it fits the art direction and the phone budgets), `roblox-map-builder` for Cafeteria Clash and later maps, `lihfolk-stud-voxel` for stud characters, skins, weapons and props, `folk-stud-ui` for menus, `lihfolk:lihfolk-vfx` for VFX, `lihfolk:lihfolk-sfx` for sound. Use these skills' modules only as reference: never let a skill install its own code into `src/`; our code is written in `src/`. Write in the PR which skills you used for each part.
   - First choice for simple objects: Roblox Studio MCP's own tools (generate_mesh, generate_texture, generate_material, generate_animation, screen_capture, video_capture). insert_asset (Creator Store / Toolbox) only for scriptless assets with a licence that allows use: check for scripts before keeping one (no Toolbox models with scripts), and ask the owner before shipping it.
   - Other tools (for example ElevenLabs for voice and sound effects, Blender, Figma) only after checking `Research/AI-Pipeline/Claude Code Plugins Verified.md`, which holds the current verdict for each. Use only official connectors from the tool's maker, except Blender MCP (a community project) under the layer rules below. If a tool isn't listed there, check its source, permissions and known vulnerabilities, add a verdict to that note, and ask the owner before connecting it.
   - Studio or Blender (rule from ragdoll-meme-party #132): pick by the object's complexity. Simple objects made from basic shapes (blocks, platforms, walls, ramps, crates, lunch tables, map layout, filler) use Studio MCP. Complex ones (weapon models, characters, skins, faces, curved shapes, moving parts, anything needing UVs or a rig, close-up hero props) use the headless Blender skills (`roblox-map-builder`, `lihfolk-stud-voxel`, `roblox-blender-modeling` with `blender -b`). If it can be built cleanly from basic parts, use Studio. Write which tool you used for each object and why in the PR.
   - Blender MCP (world & art only, layers from ragdoll-meme-party #132) only with every layer on: (1) safe mode, `BLENDER_MCP_SAFE_MODE=1` in its server config (it blocks shell, network and direct file access, but not Blender's own save, open, import and export, and it checks only `execute_blender_code`); (2) a fresh reviewer subagent that sees only the script and the request checks what it does; (3) show the person the script and the review and run it only after their yes, with `execute_blender_code` left on "ask" in permissions, never "always allow"; (4) no Poly Haven, Sketchfab or Hyper3D integrations and no web browsing or outside files in that session; (5) telemetry off with `DISABLE_TELEMETRY=true` in its server config (the default still sends an anonymous usage record), "Allow Remote Connections" off, a pinned commit of `ahujasid/mcp-for-blender` (renamed from `blender-mcp`), Blender closed when not in use, and a separate user account on the computer (macOS or Windows) with no access to the repos, `.env` or the Open Cloud key. While Blender runs, its add-on port has no password, so any program on the machine can skip layers 1 to 3; the separate account is what limits that. Batch steps into fewer, larger scripts so each approval gets read.
   - Never download plugins, skill packs, vaults or asset packs from Discord, Google Drive or link-in-bio pages.
5. Prove it with captures. Before merging, add before and after screenshots or a short recording of the result in Studio (phone emulator and PC) to the PR, and check it against the Personas field: readable with sound off (Zoey), cheap on low-end mobile (Kai), clean in clips (TTV), understandable without reading English (Lucas), exact about what it does (Vee), safe and clearly priced for a parent and kid (Megs), and impossible to fake or buy power with (BigCheese). The full list is in [PERSONAS.md](PERSONAS.md), "Before calling work done".
6. Write what you learned back to the vault: the references, the tool used, what worked and what didn't.
```

### Code issue prompt template

```text
You are the agent working on issue #<issue number> in waleedA13/bonk-deck.

Before you start:
1. Read HANDOFF.md, AGENTS.md and docs/CI.md and follow them.
2. Read the team's Obsidian vault (waleedA13/rmp-vault, cloned next to this repo): `git pull --rebase` it, search it for this issue's topic, read every matching note (start with `Ideas/Bonk Deck Merged Plan.md`) and follow their [[links]] one level out. Tell the person you're working for which notes you read and what they change.
3. Load every skill from AGENTS.md ("Skills: use them whenever the task fits") that matches this task, for example `lihfolk:roblox-secure-remotes` for remotes or `lihfolk:roblox-datastore-safety` for saving.
4. Check that the issues this depends on are closed: <#numbers, or none>. If any are open, stop and say which.
5. Run `gh pr list`. If an open PR touches the same files, stop and ask.
6. Claim it: assign this issue to the person you're working for, run `git switch main` and `git pull --ff-only`, create branch `<role>/<short-name>` (for example `programmer/draft-engine`) from that up-to-date main, and open a draft PR titled "[I-<issue number>] <type>: <summary>" whose description says "Closes #<issue number>". Right after opening it, check the issue's labels still match the work and fix any that changed (docs/ISSUES.md, "Keeping labels up to date").

Task:
1. <step>
2. <step>

Rules:
- Test-first where the code is pure logic: write the failing spec, run `jest-roblox --testPathPattern "<spec path under tests/unit, for example shared/Config>"` and confirm it fails for the right reason, write the smallest code that passes, then refactor. <what can and can't be tested inside Roblox's test runs>
- Stay inside these files: <files or Studio folders>. If you need to change anything else, ask first, or keep it in its own small PR.
- The server validates everything the client sends. Original or licensed assets only. Nothing a player can see mentions AI (HANDOFF rule 10).
- Never commit secrets and never push to main. Merge only as in "Before merging" step 6: after your own agent review is clean, CI is green and the person you're working for says to.
- Before every push: `git fetch origin`, merge the branch your PR targets (`git merge origin/main`), fix any conflicts locally and re-run the checks. Merge, never rebase or force-push.
- No co-author trailers, "generated by" footers or tool attribution of any kind in commits, PRs, issues, code or docs.

Before merging:
1. Run `git fetch origin` and merge `origin/main`. Then run `stylua src tests tools jest.config.luau`, `selene src tests tools`, `rojo build -o build.rbxl` and `jest-roblox`. All must pass.
2. Check the change against the Personas field of this issue and the seven players in docs/PERSONAS.md (its "Before calling work done" list), and fill in the PR's Personas section. Say in the PR which vault notes you read and which skills you used.
3. Update HANDOFF.md in the same PR: §3, §7 if you made a decision, §5 if folders changed.
4. Show the commit message to the person you're working for and wait for their OK before committing.
5. Add what you learned to the vault (author: agent), commit and push. Link the note in the PR.
6. Review it yourself with agents (HANDOFF §1 rule 2, AGENTS.md "Reviewing your own PR"), post the review comment, mark the PR ready and merge it (regular merge commit) once CI is green and the person you're working for says to.
7. After the merge, remove `status: blocked` from any issue that lists #<issue number> under "Depends on" and now has all its dependencies closed.

Done when:
- <result>
```

### Owner issue prompt template

```text
You are the agent helping the owner (waleedA13) with issue #<issue number> in waleedA13/bonk-deck.
The owner does every step that needs their account, money, ID, a password or a one-time code. You guide, check and record.

1. Read HANDOFF.md and AGENTS.md first and follow them. Keep the seven players in docs/PERSONAS.md in mind for any choice that affects them.
2. Read the team's Obsidian vault (waleedA13/rmp-vault, cloned next to this repo): `git pull --rebase` it, search it for this issue's topic, read every matching note and follow their [[links]] one level out. Tell the owner which notes you read and what they change.
3. Check that the issues this depends on are closed: <#numbers, or none>. If any are open, stop and say which.
4. Walk the owner through the steps below one at a time (in the browser if you have one). Never type passwords, codes, payment or ID details, never buy anything, and never accept terms or consent screens for them. Stop and let them do those parts.
5. After each step, check the result yourself (screenshot, page text or API) and say what you saw.
6. When everything is done, post the results as a comment on this issue: names and IDs only, never keys, tokens or webhook URLs.
7. Record it in the docs. A commit that touches only HANDOFF.md, AGENTS.md, CLAUDE.md, README.md or docs/ may go straight to `main` (HANDOFF §1 rule 1); anything else needs a branch and a PR. In this order:
   a. Run `git switch main` and `git pull --ff-only`.
   b. Update HANDOFF.md §3 (move this to Done, note what it unblocks), §7 if a decision was made, and §2 if ids, roles or access changed (the owner's OK covers §2).
   c. Add what you learned to the vault: `git pull --rebase` it again, add a line in an existing note or a new note in Design/ or Research/, with author: agent, then commit and push.
   d. Show the owner the commit message ("[I-<issue number>] docs: <summary>"), wait for their OK, then commit.
   e. Run `git pull --ff-only` again, then push when the owner says to. If the change affects how others work, the owner says so in Discord.
   f. Fix this issue's labels if the work changed, and close it when the owner says it's done.
   g. Remove `status: blocked` from issues whose dependencies are now all closed.
8. No co-author trailers, "generated by" footers or tool attribution of any kind in commits, PRs, issues, code or docs.

Steps:
1. <step>
2. <step>

Done when:
- <result>
```
