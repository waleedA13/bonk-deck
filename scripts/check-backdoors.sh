#!/usr/bin/env bash
# Fails if our own code uses patterns that malicious Roblox free models use to load hidden code:
#   require(<asset id>)  - loads a module from the Roblox catalog at runtime
#   loadstring(...)      - runs a string as code
#   getfenv / setfenv    - rewrites a script's environment
# Scans src, tests and tools (tools/ holds Luau that gets pasted into Studio).
# Fails closed: a grep error (missing folder, unreadable file) fails the scan instead of reading as clean.
# Run from the repo root: bash scripts/check-backdoors.sh
set -euo pipefail

pattern='require[[:space:]]*\([[:space:]]*[0-9]+[[:space:]]*\)|(^|[^[:alnum:]_.:])(loadstring|getfenv|setfenv)[[:space:]]*\('

# grep exits 0 on a match, 1 on no match and 2 on an error. `|| status=$?` keeps set -e from stopping here.
status=0
grep -rnE --include='*.luau' --include='*.lua' "$pattern" src tests tools || status=$?

case "$status" in
	0)
		echo
		echo "Found a pattern that free-model backdoors use (see above). Remove it, or ask the team in #dev if it's needed."
		exit 1
		;;
	1)
		echo "No backdoor patterns found."
		;;
	*)
		echo "The backdoor scan could not run (grep exit $status, see above), so nothing was checked." >&2
		exit 1
		;;
esac
