<!-- Title: [I-<issue>] <type>: <summary> -->
Closes #

## What changed

## Personas
<!-- docs/PERSONAS.md: who this helps, who it could hurt, the churn risk it touches -->

## Vault notes
<!-- HANDOFF §4: notes you read and what they changed (or "none relevant"), plus any note you added or updated -->

## Skills used
<!-- AGENTS.md, "Skills: use them whenever the task fits": which skills you loaded for which part, and whether /lihfolk:audit ran on Luau changes (or "none fit") -->

## How to test
1. `rojo serve`, connect in Studio
2.

## Checklist
- [ ] Tests: a spec was added or updated, and it failed before the change (see docs/CI.md, "Test-first workflow")
- [ ] Tested in Studio (Play Solo, and a 2-player local server if it touches networking)
- [ ] Tested on mobile emulator if it touches UI or controls
- [ ] No copyrighted songs, clips, or real people's faces/names
- [ ] Server validates anything the client sends
- [ ] Checked against the personas (docs/PERSONAS.md): low-end phone, sound off, dead time, griefing, pay-to-win
- [ ] If `wally.lock` changed: the new packages were reviewed
- [ ] HANDOFF.md updated (§3, and §7 for any decision)
- [ ] Matching skills loaded (AGENTS.md list), and `/lihfolk:audit` run on Luau changes
- [ ] Vault read before starting, and what I learned added back (HANDOFF §4)
- [ ] Reviewed with agents and the review comment posted (HANDOFF §1 rule 2)
