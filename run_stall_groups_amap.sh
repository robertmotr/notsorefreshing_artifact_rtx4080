#!/bin/bash
# The stall group scan, with where amap puts every block of the page next to its group.
# Usage: ./run_stall_groups_amap.sh [output folder, default results/stall_groups_amap]
# Needs nv_gpu_tools built, at GPU_TOOLS (default ../nv_gpu_tools, as in the Makefile).
# Takes about 20 minutes. Check `who` and nvidia-smi first: nothing else should use the GPU.
# Writes stall_groups.txt (one line per group), stall_groups_topology.txt (one line per block) and run.log.
set -eo pipefail
OUT=${1:-results/stall_groups_amap}
GPU_TOOLS=${GPU_TOOLS:-../unsuspicious_nvidia_gpu_tools}
RMSPY=$GPU_TOOLS/build/librmspy.so      # stall_groups_amap asks it for the page's physical address
[ -e "$RMSPY" ] || { echo "$RMSPY is missing: build nv_gpu_tools, or set GPU_TOOLS to where it is"; exit 1; }
RMSPY=$(realpath "$RMSPY")
PROGRAM=$(realpath stall_groups_amap)
PLAIN=$(realpath -m results/stall_groups/stall_groups.txt)      # what run_stall_groups.sh wrote, if it was run

# stall_groups_amap goes on from a stall_groups.txt it finds, so a new scan needs a folder without one.
# To go on with a scan that was stopped, run the program in that folder by hand.
if [ -e "$OUT/stall_groups.txt" ]; then echo "$OUT already holds a scan: remove that folder for a new one"; exit 1; fi
mkdir -p "$OUT"
cd "$OUT"
LD_PRELOAD=$RMSPY "$PROGRAM" | tee run.log

echo "groups in exactly one L2 slice: $(grep -c ', L2 slices 1,' run.log) of $(grep -c '^Group' run.log)"
echo "groups in all 16 banks of a chip and channel: $(grep -c ', banks 16$' run.log) of $(grep -c '^Group' run.log)"
if [ -e "$PLAIN" ]; then
    if cmp -s stall_groups.txt "$PLAIN"; then
        echo "groups identical to $PLAIN"
    else
        echo "groups DIFFER from $PLAIN"
    fi
fi
