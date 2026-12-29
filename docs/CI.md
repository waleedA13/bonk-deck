# CI and testing

## The pipeline

Every pull request and every push to `main` runs [.github/workflows/ci.yml](../.github/workflows/ci.yml). It also runs on `main` every Monday at 06:17 UTC, and anyone can start it by hand (Actions → CI → **Run workflow**):

```
static   ─┐ Format (StyLua) · Lint (Selene) · Types (luau-lsp, strict) · Python tool tests · Build (Rojo)   ~30 s
security ─┘ Secret scan (Gitleaks, all commits) · Backdoor scan                                             ~15 s
   │ (both run at the same time)
   ▼
test       Unit + integration tests inside Roblox (Jest, via Open Cloud)                                    ~1 to 2 min
           waits for `static`; PRs test in parallel; skipped for docs-only PRs
```

- Every check in a job runs even if an earlier one fails, so one run shows every problem.
- A new push to a PR cancels that PR's older run. Every push to `main` gets its own run, so merges close together never drop one.
- `test` jobs of different PRs run at the same time. Roblox allows 5 Luau task starts per minute per API key. When that's used up, Roblox answers 429 and jest-roblox waits and tries again a few times. If Roblox keeps refusing, the run ends with `Roblox Infrastructure Error` and no spec has run: start it again a few minutes later. Each run's tasks are pinned to the place version that run uploaded, so parallel runs can share the one CI place. There's no shared concurrency group: GitHub keeps only one waiting job per group and cancels the others.
- **Set up for bonk-deck (#40, 2026-12-16):** the `test` job runs on every PR that changes more than docs, on the private `BONK DECK CI` experience (ids in HANDOFF §2). The specs run on a server there, so client code that hooks `RenderStepped`, `PreRender` or `BindToRenderStep` under a spec must check `RunService:IsClient()` first.
- **Time limits of a spec run** (`jest.config.luau`): `test.projectTimeout`, 180 s, is how long the specs may take inside Roblox, loading them included. Keep it below `timeout`, 240 s, the limit for the whole Open Cloud task, or no results come back. jest-roblox's default for `projectTimeout` is 60 s, which cut off more than 20 test runs on 2026-12-25 (UTC). Green runs that day needed 44 to 54 s for the tests alone (`tests` in the `Duration` line), and loading comes on top. Early on 2026-12-25 (US Pacific time), with 2,636 to 2,710 tests, `run tests` in the log took 58 to 69 s in four runs on `main`. On 2026-12-28, with 4,044 to 4,400 tests, it took 110 to 156 s in 26 runs. The slowest specs were made faster that day, and the first run of PR #412 took 96 s with 4,406 tests: before you add one that waits or computes for long, read [Keep specs fast](#keep-specs-fast). A cut-off run says `Timed out after ...s, aborting tests` and `Tests (0)`, and names no failing spec. Its `No test was seen` only means that jest-roblox can't tell which spec ran last. Look for a spec file that hangs before you raise the number: `Script timeout: exhausted allowed execution time` in the game output means that one computed too long without a pause. If the log says `Execution timed out` and `within 285s` under `Roblox Infrastructure Error` instead (the 240 s plus 45 s for the start), Roblox never reported an end, and the specs may not even have started: run the failed job again once.
- StyLua and Selene check `tools/` as well as `src` and `tests`. Types aren't checked there: scripts in `tools/` aren't in a Rojo project, so luau-lsp has no sourcemap for them.
- **Python tool tests (#167):** `static` runs the map-mesh tests (`python3 -m unittest discover -s tools/map-meshes`), the animation tool tests (`tools/anim`, `test_*.py`), then builds the clips and runs `tools/anim/check_clips.py`, which fails if a clip moves the head out of the hit zone, lifts or slides a grounded foot or overbends a hip. Standard library only; Blender scripts don't run in CI.
- **Selene's Roblox API list is pinned (#167):** `roblox.yml` in the repo root is committed, and selene reads it instead of downloading the current Roblox API, so a Roblox deprecation can't turn `main` red with no repo change. To refresh it on purpose: run `selene generate-roblox-std` in the repo root, run `selene src tests tools`, fix or note what it finds, and commit `roblox.yml` in its own `chore(config)` PR.
- **Type definitions (#2):** the type check downloads luau-lsp's `globalTypes.d.luau` from GitHub on every run, at the commit pinned in `ci.yml`. GitHub sometimes answers 503 (11 of 300 runs between 25 and 27 Dec 2026, UTC), mostly for a few seconds, now and then for more than 30 s on one machine (numbers in PR #349). So `curl` asks up to 7 more times, over about 2 minutes. Each failed try leaves a line `curl: (22) ... 503` in the log, in a green run too. If the step ends with `exit code 22`, or another number right under a `curl:` line, the file never came and no types were checked: run the failed job again a few minutes later. If that line says 404, the address in `ci.yml` is wrong (commit or file path) and another run won't help. Type errors end with `exit code 1`.
- **Weekly run:** it tests `main` with nothing changed, so a failure means the Open Cloud key expired or was revoked, or a Roblox engine update broke a spec. GitHub emails the person who last edited the schedule when a scheduled run fails. It also counts as key use, so the 60-day "unused" expiry never triggers.
- `static` saves the built game place (`game-place`) as a download on the run page for 7 days.
- **End-to-end (E2E)** isn't automated: Playwright can't drive the Roblox client. Use the PR template's manual checklist, plus a Studio smoke playtest for risky networking changes (weapons, hits, card picks).

## Tools

All tools are pinned in [rokit.toml](../rokit.toml). `rokit install` installs the exact same versions CI uses.

| Tool | Used for |
|---|---|
| StyLua | Formatting (`stylua.toml`, `.styluaignore`) |
| Selene | Linting (`selene.toml`) |
| luau-lsp | Type checking in strict mode (`.luaurc`) |
| Rojo | Building places (`default.project.json` for the game, `test.project.json` for tests) |
| Wally | Packages (`wally.toml`, `wally.lock`). Jest is a dev dependency in `DevPackages/`. |
| jest-roblox | Runs Jest specs inside Roblox (`jest.config.luau`) |
| Gitleaks | Secret scanning |

## Run the checks on your machine

**Windows (PowerShell) or Mac (Terminal)**, from the repo root:

```bash
rokit install
```
```bash
wally install
```
```bash
stylua src tests tools jest.config.luau
```
```bash
selene src tests tools
```
```bash
rojo build -o build.rbxl
```
```bash
jest-roblox
```

### Playtest a build that has the map

`build.rbxl` has **no map**: maps live in `BONK DECK Test`, not in the repo. Played as it is, everyone falls and every fight ends in about 3 s (#136), and the server log says `[Rounds] round 1 started with no Spawn pads`. Use it to check that the code builds, not to judge fights. To get a local place with the map:

1. Open `BONK DECK Test` in Studio and, in Edit, run this through the Studio MCP's `execute_luau`. It only reads the map. Don't press Play, save or publish there.
   ```lua
   local map = game.ServerStorage.Maps.CafeteriaClash
   local data = game:GetService("SerializationService"):SerializeInstancesAsync({ map })
   local text = buffer.tostring(game:GetService("EncodingService"):Base64Encode(data))
   local part = 1 -- run again with 2, 3... until the answer is empty
   return string.sub(text, (part - 1) * 70000 + 1, part * 70000)
   ```
2. Save the parts one after the other in `build/map.txt` (`build/` is git-ignored), then decode it from the repo root into `build/CafeteriaClash.rbxm`.

   Windows (PowerShell):
   ```powershell
   [IO.File]::WriteAllBytes("$PWD\build\CafeteriaClash.rbxm", [Convert]::FromBase64String((Get-Content build\map.txt -Raw)))
   ```
   Mac (Terminal):
   ```bash
   tr -d '\n' < build/map.txt | base64 -D > build/CafeteriaClash.rbxm
   ```
3. Copy `default.project.json` to `build/playtest.project.json`. Put `../` in front of every path in the copy, and add this to its `tree`:
   ```json
   "Workspace": { "CafeteriaClash": { "$path": "CafeteriaClash.rbxm" } }
   ```
4. Close `BONK DECK Test` first, so nothing runs in the Team Create place (HANDOFF §6). Then run `rojo build build/playtest.project.json -o build/playtest.rbxl`, open that file and press Play. With no `ServerStorage.Maps`, the server plays the map in Workspace.

This place has the map only. Weapon models and skins from `BONK DECK Test` are missing, so stand-ins show. Its Workspace, StarterPlayer, Players and Lighting settings are missing too (`StreamingEnabled` is on in Test), so don't judge streaming or the look here. The Lighting values are in HANDOFF §6 ("Lighting"). The others aren't written down: read them in Test's Properties panel.

**Mac setup (once):** install [Rokit](https://github.com/rojo-rbx/rokit) with its install script, then restart the terminal:

```bash
curl -sSf https://raw.githubusercontent.com/rojo-rbx/rokit/main/scripts/install.sh | bash
```

On Windows, follow [docs/ONBOARDING.md](ONBOARDING.md), part 2.

**Git version:** `git switch` (used in the agent prompts in [docs/ISSUES.md](ISSUES.md)) needs Git 2.23 or newer. Check with `git --version`. Older Macs ship an old Git; install a current one with Homebrew (`brew install git`).

## Where tests go

```
src/shared/Audio/AudioConfig.luau              ← code
tests/unit/shared/Audio/AudioConfig.spec.luau  ← its unit test (same path under tests/unit/)
tests/integration/<Feature>.spec.luau          ← systems working together
```

- **Unit tests** cover one module. Keep game logic (modifier math, draft weighting, round state, Leader and last-place tie-breaks) in pure modules with no `game:GetService` calls, so they're easy to test.
- **Integration tests** cover services working together (for example the round loop, the draft and the remotes module). Services should take what they depend on (clock, players, random source) as arguments, so tests can pass fakes.
- Test files end in `.spec.luau`. They're only built into the test place (`test.project.json`), so they never ship in the game.
- Inside Roblox's Open Cloud test runs, **physics doesn't simulate and server scripts don't start by themselves**. Tests build what they need themselves. Projectile travel, hit feel and bot movement are checked by playtesting.

### Keep specs fast

All spec files run one after the other and share the 180 s above. A real wait costs the same on every machine, so try these in this order:

1. **No wait:** put the timing in a pure function that takes the time as an argument, and check that (`HurtFlash.level(flash, now)`).
2. **Fake timers** for code that uses `task.delay`, `task.cancel` or `os.clock`: `JestGlobals.jest.useFakeTimers()`, then `advanceTimersByTime(ms)`, and `useRealTimers()` in `afterEach` (`PushBody.spec.luau`). Switch them on before the thing you test starts: the fake `os.clock()` begins at 0, and a `task.delay` set earlier stays real. Tweens, particles and RunService events don't follow them. While they are on, a `task.wait` in the spec itself never comes back: wait for real frames with `RunService.Heartbeat:Wait()`, two of them if the module works in a Heartbeat handler, because your spec can wake up before it.
3. **A shorter time** where a test only waits for an end: set the module's own setting to a share of what it came with (`ShieldPopFx.CONFIG.timeScale`, `MenuSounds.FADE`, `HitSide.HOLD`), and put that value back in `afterEach`. Never write a number of your own in either place: it repairs a wrong setting in the game, and no test sees it. Shorten the wait by the same share, or the test no longer sees an effect that lasts too long. In a shorter wait, a setting that is far too long can also fit into Jest's 5 s per test: check its upper limit too (`MenuSounds.spec.luau`). Leave at least 0.1 s between the end of the effect and the check (for most effects: don't go below half the time), and add one bare `task.wait()`, because a slow server's last frame can be longer than that. Keep the full time where one long frame could turn a good test red: for a look into the middle of an effect (the fade out in `MenuSounds.spec.luau`), and for an effect that ends in two steps, where a frame handler starts the last timer (`StreakGlowFx.spec.luau`).
4. **Side by side** where the full time matters: `tests/support/sideBySide.luau` runs the bodies of several tests at the same time, and each test still passes or fails under its own name (`Hud.spec.luau`). Each body builds its own HUD, character or screen, and none changes a setting that another one reads. Look into the game's module too: where one list or one loop serves everybody, one test clears up what another one left behind, and the mistake stays hidden. Never use it together with fake timers: they also stop the clock that it waits on, for every body.

**Long computing** is worse than slow. Jest pauses only once after each spec file, and Roblox stops a script that goes on too long without a pause (10 s in Studio). The run then hangs until the limit and names no spec. That stopped a run of PR #305 on 2026-12-28, most likely in `ViewmodelCard.spec.luau`, which took up to 8 s on GitHub. Leave out work whose answer is already known: its `inBox` no longer goes through the 121 points of a card that lies wholly to one side of the crosshair box.

`tests/setup/FastExpect.luau` runs before every spec file. Jest builds all 48 of its checks for every `expect()`, and the suite calls it about 180,000 times. FastExpect builds only the one that is asked for: still Jest's own, with the same message at the same line. If its spec says that it doesn't run, look first whether the `setupFilesAfterEnv` line is still in `jest.config.luau`. If it is, a Jest update most likely moved the checks, and FastExpect has to look for them in the new place. Until then the other specs still work, only slower.

`jest-roblox --verbose` prints how long each test took. In a side-by-side group the first test shows the time of the whole group, and `-t` with one name still runs all its bodies. To run one alone, change its `test(` to `it(` for a moment.

## Test-first workflow (red, green, refactor)

1. **Red:** write or extend a spec for the behavior you're about to build. Run it and watch it fail:
   ```bash
   jest-roblox --testPathPattern "shared/Audio/AudioConfig"
   ```
   `--testPathPattern` takes a part of the spec's path under `tests/unit/`. Passing the spec file itself (`jest-roblox tests/unit/...spec.luau`) fails in jest-roblox 0.4.12 with "No project contains the requested file(s)".
2. **Green:** write the smallest code that makes it pass. Run the same command.
3. **Refactor:** clean up, then run every test with `jest-roblox`.
4. Push. CI runs the full suite in Roblox (once the owner setup below is done).

Useful filters:
- `jest-roblox -t "draft"` runs only tests whose name matches.
- `jest-roblox --testPathPattern "shared/Config"` runs only the spec files whose path matches.

**In PRs:** commit the failing spec first (`test: …`), then the code (`feat: …` or `fix: …`). Don't merge while tests are red. Your own agent review (AGENTS.md, "Reviewing your own PR") checks that every new service, card effect handler or weapon has a spec.

## Owner setup (once, before the `test` job can run)

**Done for bonk-deck (#40, 2026-12-16).** CI experience `BONK DECK CI` (universe `10789040165`, place `138525723214256`), User key `bonk-deck-ci` on waleedA13's account, **expires 16 Mar 2027**: rotate it before then (step 2, "Rotating"). The steps below stay as the reference for rotating the key or setting up a new repo.

Without the secret and both variables, the `test` job **fails** with a "Tests not run" error (since #163). Setup is done, so a missing key or variable means it was deleted, renamed or not copied over when the key was rotated: fix the setting, don't skip. A new repo stays red until these steps are done.

- **Fork and Dependabot PRs** never get the secret, so their `test` job fails with a "Tests not run" error that says a maintainer has to run the specs: in Actions → CI → **Run workflow**, pick the PR's branch (for a fork, push its commits to a branch in this repo first). A run a maintainer starts gets the secret, and it uses that branch's own workflow, tool pins and scripts, so **read the fork's full diff first, and never run it while it touches, for example, `.github/`, `rokit.toml`, `wally.toml`, `wally.lock`, `*.project.json` or `scripts/`**: a change there could steal `ROBLOX_OPEN_CLOUD_API_KEY`. A fork or Dependabot PR that only changes docs skips green like any docs-only PR.
- **Docs-only PRs** (checked before the secret) skip the tests with a "Tests skipped" notice only when `git diff` against the base branch works and lists nothing but `.md` files and `docs/`. If `git diff` fails (no merge base, bad ref), the job fails instead of skipping.

1. **Create a separate place for CI** under the Group (for example `BONK DECK CI`). **Never use `BONK DECK Test` or `BONK DECK Live`:** each test run uploads a place that has only scripts, which would replace the map.
2. **Create an Open Cloud API key** at [Creator Hub → API Keys](https://create.roblox.com/dashboard/credentials?activeTab=ApiKeysTab), with your own account selected (a **User** key, not a Group key):
   - Add the `universe-places` and `luau-execution-sessions` API systems. Turn on the experience restriction for each, add **only** the CI experience, and pick **Write**. That gives `universe-places:write` and `universe.place.luau-execution-session:write`.
   - Leave IP restriction off: GitHub runners use changing IPs.
   - Expiry: 90 days. The key also stops working after 60 days unused.
   - **Rotating:** before it expires, create a new key the same way, paste it over the old value of the same GitHub secret, then delete the old key.
   - **Checking a key without a CI run:** Open Cloud's `POST https://apis.roblox.com/api-keys/v1/introspect` (JSON body `{"apiKey": "<key>"}`) returns the key's scopes, experience restriction and expiry. Only the owner runs it, on their own machine.
3. **Add it to GitHub** (repo → Settings → Secrets and variables → Actions):
   - Secret `ROBLOX_OPEN_CLOUD_API_KEY`: the key.
   - Variable `ROBLOX_CI_UNIVERSE_ID`: the CI experience's universe ID.
   - Variable `ROBLOX_CI_PLACE_ID`: the CI place ID.

**`LoadStringEnabled`:** Jest loads spec files with `loadstring`, so `test.project.json` turns on `ServerScriptService.LoadStringEnabled`. Never add it to `default.project.json`: the game must not run code from strings.

**Why the key is scoped this narrowly:** anyone with Write access could change the workflow in their own branch and print the secret. A free private repo can't require an approval before secrets are used. With this scope, a leaked key can only touch the empty CI place. The workflow also gives the key only to the step that runs the tests, not to the setup steps before it (a difference from ragdoll-meme-party's workflow).

## Packages and supply chain

- No audit tool covers Wally packages (npm audit, OSV-Scanner and Dependabot don't support it). Instead:
  - Pin exact versions in `wally.toml` and commit `wally.lock`. CI fails if `wally install` changes or creates `wally.lock`, or the lock isn't committed (#167; wally 0.3.2 has no `--locked` flag; the check uses `git status`, so a deleted lock that `wally install` writes back as a new file fails too), so a `wally.toml` edit needs its lock in the same PR: run `wally install` and commit both.
  - Review every `wally.lock` change in the PR.
  - Only add packages from well-known authors.
- Dependabot updates the GitHub Actions used in CI weekly. Every action is pinned to an exact commit.
- `scripts/check-backdoors.sh` blocks `require(<asset id>)`, `loadstring`, `getfenv` and `setfenv`, which are how malicious free models load hidden code.
