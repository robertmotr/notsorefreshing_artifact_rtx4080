# Reproducing the paper's RFM detection on an RTX 4080 without sudo

## Short version

1. `LastPagesEvaluaiton` finds the blocks that share a DRAM bank with block 0, then hammers each one while timing block 0.
2. `RFM_leakage <timed block> <hammered block>` records the 1000 access times that Figure 5 plots.

On the 4080 both needed small changes. With them, Figure 4 and all three panels of Figure 5 come out as in the paper.

## What the paper does

A "block" is a 128-byte cache line; a 2 MB page has 16384 of them. All times are GPU clock cycles (2505 MHz here).

| Step | Paper | Program | What is measured |
|---|---|---|---|
| 1 | section 3.3, Figure 4 | `LastPagesEvaluaiton` (kernel `CompareTwoAddrs`) | Load block 0 and block i back to back, 250 times, keep the fastest. A slower pair means same bank, different row. |
| 2 | section 3.4, Observation 3 | `LastPagesEvaluaiton` (kernel `Communication`) | A second kernel loads and discards one such block 100000 times. Block 0's mean access time above 3000 cycles is what the paper calls RFM blocking. |
| 3 | section 3.4, Figure 5 | `RFM_leakage` (kernel `RFM_Timing`) | Block 0's access time, 1000 samples, while a second kernel hammers a chosen block. |

The paper's Algorithm 1 (take the last free 2 MB page) replaces it, and that is what the two programs above use.

## Steps

Run these on the lab machine, in this folder. Both programs take all free GPU memory for about a second, so check `who` and `nvidia-smi` first.

```
make            # builds LastPagesEvaluaiton and RFM_leakage with the artifact's flags
./run.sh 680    # 680 = conflict threshold; takes under a minute; writes results/
```

`run.sh` does this:

```
./LastPagesEvaluaiton 680     # steps 1 and 2: conflict_times.txt, rfm_times.txt, blocking blocks on stdout
./RFM_leakage 0 8000          # Figure 5(a): a block in another bank
./RFM_leakage 0 5890          # Figure 5(b): first block of rfm_times.txt below 3000
./RFM_leakage 0 6016          # Figure 5(c): first block of rfm_times.txt above 3000
python3 plot_figures.py results 680
```

Choosing the threshold: open `results/fig4_access_times.png` and take any value in the gap. Here ordinary pairs took 584 to 665 cycles and the conflicting ones 695 to 705. `run.sh` prints how many blocks it found; the 4080 gives 48 conflicting, 24 of them blocking.