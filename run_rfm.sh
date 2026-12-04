#!/bin/bash
# The paper's RFM detection: scan of the last page, three RFM_leakage runs (Figure 5 a, b, c), figures.
# Usage: ./run.sh [conflict threshold, default 655] [output folder, default results/rfm]
# Both programs take all free GPU memory for a moment, so run this when nobody else uses the GPU.
set -e
THRESHOLD=${1:-655}
OUT=${2:-results/rfm}
mkdir -p "$OUT"
rm -f "$OUT"/fig5[abc]_0_*.txt      # an earlier run may have picked other blocks

echo "Other compute processes on the GPU (should be none):"
nvidia-smi --query-compute-apps=pid,process_name,used_memory --format=csv,noheader

# Scan of the last 2 MB page against block 0, then the hammer test on every conflicting block.
# stdout = the blocks whose hammering raised block 0's mean access time above 3000 cycles.
./LastPagesEvaluaiton "$THRESHOLD" > "$OUT/blocking_blocks.txt"
mv conflict_times.txt rfm_times.txt "$OUT/"
echo "conflicting blocks: $(wc -l < "$OUT/rfm_times.txt")   of these blocking: $(wc -l < "$OUT/blocking_blocks.txt")   (RTX 4080: 48 and 24)"
sleep 2s

# One hammered block of each kind for Figure 5. Block 0 is always the timed one.
OTHER_BANK=8000                                                       # (a) must not be in rfm_times.txt
CONFLICT_ONLY=$(awk '$2 <= 3000 {print $1; exit}' "$OUT/rfm_times.txt")   # (b) same bank, no blocking
BLOCKING=$(awk '$2 > 3000 {print $1; exit}' "$OUT/rfm_times.txt")         # (c) same bank, blocking
if [ -z "$CONFLICT_ONLY" ] || [ -z "$BLOCKING" ]; then
    echo "threshold $THRESHOLD found no conflicting or no blocking block: pick one in the gap of $OUT/conflict_times.txt"
    exit 1
fi
if grep -q "^$OTHER_BANK " "$OUT/rfm_times.txt"; then echo "block $OTHER_BANK conflicts with block 0, pick another"; exit 1; fi

for run in "a $OTHER_BANK" "b $CONFLICT_ONLY" "c $BLOCKING"; do
    set -- $run
    ./RFM_leakage 0 "$2" > /dev/null
    mv RFM_Leakage_data.txt "$OUT/fig5$1_0_$2.txt"
    echo "Figure 5($1): hammered block $2, samples above 3000 cycles: $(awk '$1 > 3000' "$OUT/fig5$1_0_$2.txt" | wc -l)"
    sleep 2s
done

python3 graph_scripts/plot_figures.py "$OUT" "$THRESHOLD"
