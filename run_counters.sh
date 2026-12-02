#!/bin/bash
# The three RFM_leakage experiments of run.sh, each repeated once per counter run.
# Usage: ./run_counters.sh [conflict threshold, default 680] [output folder, default results_counters]
# Needs GPU_TOOLS=/path/to/nv_gpu_tools (built). Both programs take all free GPU memory for a moment.
set -e
THRESHOLD=${1:-680}
OUT=${2:-results_counters}
GPU_TOOLS=${GPU_TOOLS:-../nv_gpu_tools}
RMSPY=$GPU_TOOLS/build/librmspy.so
mkdir -p "$OUT"

echo "Other compute processes on the GPU (should be none):"
nvidia-smi --query-compute-apps=pid,process_name,used_memory --format=csv,noheader

# The three hammered blocks, picked as run.sh picks them. Block 0 is always the timed one.
./LastPagesEvaluaiton "$THRESHOLD" > "$OUT/blocking_blocks.txt"
mv conflict_times.txt rfm_times.txt "$OUT/"
OTHER_BANK=8000
CONFLICT_ONLY=$(awk '$2 <= 3000 {print $1; exit}' "$OUT/rfm_times.txt")
BLOCKING=$(awk '$2 > 3000 {print $1; exit}' "$OUT/rfm_times.txt")

# RFM_leakage's third argument is the counter run, 1 to 13. What each run counts is decided in
# RFM_leakage.cu (counterSignals) and printed into the run's info.txt.
for experiment in "a $OTHER_BANK" "b $CONFLICT_ONLY" "c $BLOCKING"; do
    set -- $experiment
    for run in $(seq 13); do
        DIR="$OUT/$1_0_$2/run$run"
        mkdir -p "$DIR"
        LD_PRELOAD=$RMSPY ./RFM_leakage 0 "$2" "$run" > "$DIR/info.txt" 2> "$DIR/totals.txt"
        mv RFM_Leakage_data.txt RFM_Leakage_sample_times.txt "$DIR/"

        # TODO: what the actual fuck is this slop below?
        # Keep the snapshots from 0.1 ms before the two loops to 0.1 ms after them. The rest is the
        # 5 ms hwcountersBegin() waits before the kernel starts.
        FIRST=$(grep " loop: from" "$DIR/info.txt" | awk '{print $4}' | sort | head -1)
        LAST=$(grep " loop: from" "$DIR/info.txt" | awk '{print $6}' | sort | tail -1)
        awk -F, -v first="$FIRST" -v last="$LAST" '
            NR == 1                             { print; next }
            $2 != "" && $2 > last + 100000      { exit }
            $2 != "" && $2 >= first - 100000    { inside = 1 }
            inside' RFM_Leakage_counters.csv > "$DIR/counters.csv"
        echo "($1) block $2 run $run: slow samples $(awk '$1 > 3000' "$DIR/RFM_Leakage_data.txt" | wc -l), $(head -1 "$DIR/totals.txt")"
    done
done

python3 graph_scripts/plot_counters.py "$OUT"
