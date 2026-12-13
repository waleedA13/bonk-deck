**First, before starting or picking up any issue or PR: open Obsidian with the team vault and keep it open while you work.** The vault (`rmp-vault`, cloned next to this repo) only pulls and pushes through the Obsidian Git plugin while the app runs.

- macOS: `open -g "obsidian://open?vault=rmp-vault"`
- Windows (Git Bash or PowerShell): `start "" "obsidian://open?vault=rmp-vault"`
- Linux: `xdg-open "obsidian://open?vault=rmp-vault"`

Then `git pull --rebase` in the vault before reading notes. The repo's hook (`tools/agent/check-obsidian.sh`) also opens Obsidian, but only when the agent is started inside this repo folder; if it's started anywhere else, or has no hooks, run the command above yourself. If Obsidian won't open, tell the person and wait.

@AGENTS.md
