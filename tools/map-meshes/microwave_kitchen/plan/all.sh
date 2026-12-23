#!/bin/bash
# Every layout check, then the gate (50 rules). About 90 s. Needs numpy and scipy, and the team vault next to the repo.
set -e
cd "$(dirname "$0")"
mkdir -p out
python3 checks.py > out/checks.txt; python3 extra.py > out/extra.txt; python3 options.py > out/options.txt; python3 round1.py > out/round1.txt; python3 round2.py > out/round2.txt; python3 gate.py > out/gate.txt || true; grep -v ^INFO out/gate.txt
