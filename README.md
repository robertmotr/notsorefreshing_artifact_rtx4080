# Reproducing the paper's RFM detection on an RTX 4080 without sudo
# TODO: clean up slop
## Short version

1. `LastPagesEvaluaiton` finds the blocks that share a DRAM bank with block 0, then hammers each one while timing block 0.
2. `RFM_leakage <timed block> <hammered block>` records the 1000 access times that Figure 5 plots.
3. `stall_groups` sorts every block of the page into groups of blocks that stall each other. 
4. `stall_groups_amap` also writes where each block is in the memory chips.

Every script writes into its own folder under `results/`:

| Script | Folder | Takes |
|---|---|---|
| `run.sh` | `results/rfm` | under a minute |
| `run_counters.sh` | `results/rfm_hwcounters` | under a minute |
| `run_stall_groups.sh` | `results/stall_groups` | about 20 minutes |
| `run_stall_groups_amap.sh` | `results/stall_groups_amap` | about 20 minutes |

## What the paper does

A "block" is a 128-byte cache line; a 2 MB page has 16384 of them. All times are GPU clock cycles (2505 MHz here).

| Step | Paper | Program | What is measured |
|---|---|---|---|
| 1 | section 3.3, Figure 4 | `LastPagesEvaluaiton` (kernel `CompareTwoAddrs`) | Load block 0 and block i back to back, 250 times, keep the fastest. A slower pair means same bank, different row. |
| 2 | section 3.4, Observation 3 | `LastPagesEvaluaiton` (kernel `Communication`) | A second kernel loads and discards one such block 100000 times. Block 0's mean access time above 3000 cycles is what the paper calls RFM blocking. |
| 3 | section 3.4, Figure 5 | `RFM_leakage` (kernel `RFM_Timing`) | Block 0's access time, 1000 samples, while a second kernel hammers a chosen block. |

The paper's Algorithm 1 (take the last free 2 MB page) replaces it, and that is what the two programs above use.

## Steps

```
make            # builds the four programs with the artifact's flags; two of them need nv_gpu_tools (see Counters)
./run.sh 680    # 680 = conflict threshold; takes under a minute; writes results/rfm/
```

`run.sh` does this:

```
./LastPagesEvaluaiton 680     # steps 1 and 2: conflict_times.txt, rfm_times.txt, blocking blocks on stdout
./RFM_leakage 0 8000          # Figure 5(a): a block in another bank
./RFM_leakage 0 5890          # Figure 5(b): first block of rfm_times.txt below 3000
./RFM_leakage 0 6016          # Figure 5(c): first block of rfm_times.txt above 3000
python3 graph_scripts/plot_figures.py results/rfm 680
```

Choosing the threshold: open `results/rfm/fig4_access_times.png` and take any value in the gap. Here ordinary pairs took 584 to 665 cycles and the conflicting ones 695 to 705. `run.sh` prints how many blocks it found; the 4080 gives 48 conflicting, 24 of them blocking.

## Counters

`RFM_leakage` can also count hardware events while it samples. That needs the tools in `nv_gpu_tools` (built with `make` there) and `GPU_TOOLS=/path/to/nv_gpu_tools` when building here.

```
make GPU_TOOLS=../nv_gpu_tools
GPU_TOOLS=../nv_gpu_tools ./run_counters.sh 680     # the conflict threshold, as for run.sh; 6 runs, writes results/rfm_hwcounters/
```

`run_counters.sh` runs the three experiments of `run.sh` twice each. The third argument of `RFM_leakage` (1 or 2) picks what is counted; `counterSignals` in `RFM_leakage.cu` builds the names from where block 0 is.

| Run | Counted | Why |
|---|---|---|
| 1 | block 0's memory chip: activates (one per read); block 0's L2 slice: command stage stalled | in (c) the bank keeps activating during every slow sample, and the wait is in the L2 slice |
| 2 | block 0's L2 slice: reads received; its DRAM controller: read queue empty | the hammer's reads go through block 0's slice only in (c); DRAM is not backed up in (c) |

Then it decodes block 0 and the blocks of `rfm_times.txt` with `amap` from nv_gpu_tools (`amap_blocks.txt`) and draws:

- `graph_scripts/plot_counters.py`: `counters_run1.png` and `counters_run2.png`. Block 0's access time per sample on top, as in the paper's Figure 5, and that run's counters below on the same sample axis. Events are drawn per µs of the sample and states as % of the sample's time, so that a long sample does not look busier; every row has the same y axis in (a), (b) and (c).
- `graph_scripts/plot_waiting.py`: `waiting.png`. Nine slow samples of (c) on a time axis: block 0's access time on top, each step as wide as that read lasted, and below it the activate counter of run 1 as it was recorded, one step per snapshot (about 160 ns), with nothing summed per sample. A bank that takes no activates would read 0 for the width of a step.
- `graph_scripts/plot_rfm_times_layout.py`: `rfm_times_layout.png` and `rfm_times_layout.csv`. The bars of `rfm_times.png`, coloured by L2 slice, with amap's decode of each block (memory controller, L2 unit and slice, chip, channel, bank, row, column) in a grid under its bar.
- `graph_scripts/separate_graphs.py`: not run by the script. `python3 graph_scripts/separate_graphs.py` draws the figures of `plot_counters.py` and `plot_waiting.py` again in pieces that fit on a slide, into `results/rfm_hwcounters_slides/`: per counter run and kind of counter one file with (a), (b), (c) (`run1_activates.png`, `run1_l2_stalled.png`, `run2_l2_reads.png`, `run2_read_queue.png`) and one with the zoomed (c) alone (`..._zoom.png`), on the same axes as in `counters_run1.png` and `counters_run2.png`; and a `waiting.png` with block 0's access time over all samples of (c) on the left and the figure of `plot_waiting.py` on the right.

## Stall groups

Step 2 only hammers the blocks that share block 0's bank. `stall_groups` hammers every block of the page: it times one block, hammers every other block in turn, and puts the blocks that stall it into its group. Then it goes on with the next block that has no group yet. A stall is one sample of the timed block above 10000 cycles. The kernel is `RFM_leakage`'s.

Before the scan the program loads and discards every block of the page once. At the start of a run some blocks stall nothing when they are hammered, and without this pass the scan leaves them out of their groups and gives each a group of its own. The cause is not known; one load and discard of the block ends it.

```
./run_stall_groups.sh                                    # writes results/stall_groups/stall_groups.txt, one line per group
GPU_TOOLS=../nv_gpu_tools ./run_stall_groups_amap.sh     # the same scan, writes results/stall_groups_amap/
```

`stall_groups_amap` is `stall_groups` plus the lines marked `[amap]`. Before the scan it decodes the physical address of every block with `amap`, and it writes `stall_groups_topology.txt` next to `stall_groups.txt`: one line per block with its group, physical address, DRAM controller, memory chip, channel, bank, row, column, L2 unit and L2 slice. The script then prints how many groups are in exactly one L2 slice, and whether the groups are the ones `run_stall_groups.sh` found.

A folder that already holds a `stall_groups.txt` is not overwritten, because the programs go on from the file they find. Remove the folder for a new scan.
