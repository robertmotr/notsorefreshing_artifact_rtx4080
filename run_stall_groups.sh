#!/bin/bash
# The stall group scan: sorts the blocks of the last page into groups of blocks that stall each other.
# Usage: ./run_stall_groups.sh [output folder, default results/stall_groups]
# Takes about 20 minutes. Check `who` and nvidia-smi first: nothing else should use the GPU.
# Writes stall_groups.txt (one line per group) and run.log (what the program printed).
set -eo pipefail
OUT=${1:-results/stall_groups}
PROGRAM=$(realpath stall_groups)

# stall_groups goes on from a stall_groups.txt it finds, so a new scan needs a folder without one.
# To go on with a scan that was stopped, run the program in that folder by hand.
if [ -e "$OUT/stall_groups.txt" ]; then echo "$OUT already holds a scan: remove that folder for a new one"; exit 1; fi
mkdir -p "$OUT"
cd "$OUT"
"$PROGRAM" | tee run.log

echo "groups: $(wc -l < stall_groups.txt)   (RTX 4080: 32, of 512 blocks each)"
