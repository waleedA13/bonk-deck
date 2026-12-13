#!/usr/bin/env bash
# Fails if our own code uses patterns that malicious Roblox free models use to load hidden code:
#   require(<asset id>)  - loads a module from the Roblox catalog at runtime
#   loadstring(...)      - runs a string as code
#   getfenv / setfenv    - rewrites a script's environment
# Run from the repo root: bash scripts/check-backdoors.sh
set -euo pipefail

pattern='require[[:space:]]*\([[:space:]]*[0-9]+[[:space:]]*\)|(^|[^[:alnum:]_.:])(loadstring|getfenv|setfenv)[[:space:]]*\('

if grep -rnE --include='*.luau' --include='*.lua' "$pattern" src tests; then
	echo
	echo "Found a pattern that free-model backdoors use (see above). Remove it, or ask the team in #dev if it's needed."
	exit 1
fi

echo "No backdoor patterns found."
