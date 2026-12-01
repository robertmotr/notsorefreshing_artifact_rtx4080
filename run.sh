#!/bin/bash
# Steps 2 to 4 of GUIDE.md: scan, three leakage runs, figures.
# Usage: ./run.sh [conflict threshold, default 680] [output folder, default results]
# Both programs take all free GPU memory for a moment, so run this when nobody else uses the GPU.
set -e
THRESHOLD=${1:-680}
OUT=${2:-results}
mkdir -p "$OUT"

echo "Other compute processes on the GPU (should be none):"
nvidia-smi --query-compute-apps=pid,process_name,used_memory --format=csv,noheader

# Scan of the last 2 MB page against block 0, then the hammer test on every conflicting block.
# stdout = the blocks whose hammering raised block 0's mean access time above 3000 cycles.
./LastPagesEvaluaiton "$THRESHOLD" > "$OUT/blocking_blocks.txt"
mv conflict_times.txt rfm_times.txt "$OUT/"
echo "conflicting blocks: $(wc -l < "$OUT/rfm_times.txt")   of these blocking: $(wc -l < "$OUT/blocking_blocks.txt")   (RTX 4080: 48 and 24)"

# One hammered block of each kind for Figure 5. Block 0 is always the timed one.
OTHER_BANK=8000                                                       # (a) must not be in rfm_times.txt
CONFLICT_ONLY=$(awk '$2 <= 3000 {print $1; exit}' "$OUT/rfm_times.txt")   # (b) same bank, no blocking
BLOCKING=$(awk '$2 > 3000 {print $1; exit}' "$OUT/rfm_times.txt")         # (c) same bank, blocking
if grep -q "^$OTHER_BANK " "$OUT/rfm_times.txt"; then echo "block $OTHER_BANK conflicts with block 0, pick another"; exit 1; fi

for run in "a $OTHER_BANK" "b $CONFLICT_ONLY" "c $BLOCKING"; do
    set -- $run
    ./RFM_leakage 0 "$2" > /dev/null
    mv RFM_Leakage_data.txt "$OUT/fig5$1_0_$2.txt"
    echo "Figure 5($1): hammered block $2, samples above 3000 cycles: $(awk '$1 > 3000' "$OUT/fig5$1_0_$2.txt" | wc -l)"
done

python3 graph_scripts/plot_figures.py "$OUT" "$THRESHOLD"
