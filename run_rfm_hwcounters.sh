#!/bin/bash
# The three RFM_leakage experiments of run.sh, each repeated once per counter run (1 and 2).
# Usage: ./run_counters.sh [conflict threshold, default 655] [output folder, default results/rfm_hwcounters]
# Needs nv_gpu_tools built, at GPU_TOOLS (default ../nv_gpu_tools, as in the Makefile).
# Both programs take all free GPU memory for a moment.
set -e
THRESHOLD=${1:-655}
OUT=${2:-results/rfm_hwcounters}
GPU_TOOLS=${GPU_TOOLS:-../unsuspicious_nvidia_gpu_tools}
RMSPY=$GPU_TOOLS/build/librmspy.so
for tool in "$RMSPY" "$GPU_TOOLS/build/amap"; do
    [ -e "$tool" ] || { echo "$tool is missing: build nv_gpu_tools, or set GPU_TOOLS to where it is"; exit 1; }
done
mkdir -p "$OUT"
rm -rf "$OUT"/[abc]_0_*      # an earlier run may have picked other blocks, and the figures draw every folder

echo "Other compute processes on the GPU (should be none):"
nvidia-smi --query-compute-apps=pid,process_name,used_memory --format=csv,noheader

# The three hammered blocks, picked as run.sh picks them. Block 0 is always the timed one.
./LastPagesEvaluaiton "$THRESHOLD" > "$OUT/blocking_blocks.txt"
mv conflict_times.txt rfm_times.txt "$OUT/"
OTHER_BANK=8000
CONFLICT_ONLY=$(awk '$2 <= 3000 {print $1; exit}' "$OUT/rfm_times.txt")
BLOCKING=$(awk '$2 > 3000 {print $1; exit}' "$OUT/rfm_times.txt")
if [ -z "$CONFLICT_ONLY" ] || [ -z "$BLOCKING" ]; then
    echo "threshold $THRESHOLD found no conflicting or no blocking block: pick one in the gap of $OUT/conflict_times.txt"
    exit 1
fi

# RFM_leakage's third argument is the counter run, 1 or 2. What each run counts is decided in
# RFM_leakage.cu (counterSignals) and printed into the run's info.txt.
for experiment in "a $OTHER_BANK" "b $CONFLICT_ONLY" "c $BLOCKING"; do
    set -- $experiment
    for run in 1 2; do
        DIR="$OUT/$1_0_$2/run$run"
        mkdir -p "$DIR"
        LD_PRELOAD=$RMSPY ./RFM_leakage 0 "$2" "$run" > "$DIR/info.txt" 2> "$DIR/totals.txt" ||
            { cat "$DIR/info.txt" "$DIR/totals.txt"; exit 1; }      # say why it failed
        mv RFM_Leakage_data.txt RFM_Leakage_sample_times.txt "$DIR/"
        mv RFM_Leakage_counters.csv "$DIR/counters.csv"
        echo "($1) block $2 run $run: slow samples $(awk '$1 > 3000' "$DIR/RFM_Leakage_data.txt" | wc -l), $(head -1 "$DIR/totals.txt")"
        sleep 2s
    done
done

# Where amap puts block 0 and the blocks of rfm_times.txt. RFM_leakage printed block 0's physical address, and
# block i is 128 i bytes after it (LastPagesEvaluaiton and RFM_leakage both take the last free 2 MB page).
BASE=$(sed -n 's/^timed block 0: physical address \(0x[0-9a-f]*\),.*/\1/p' "$OUT/a_0_$OTHER_BANK/run1/info.txt")
"$GPU_TOOLS/build/amap" $(for block in 0 $(awk '{print $1}' "$OUT/rfm_times.txt"); do printf "0x%x " $((BASE + 128 * block)); done) > "$OUT/amap_blocks.txt"

python3 graph_scripts/plot_counters.py "$OUT"
python3 graph_scripts/plot_waiting.py "$OUT"
python3 graph_scripts/plot_rfm_times_layout.py "$OUT"
