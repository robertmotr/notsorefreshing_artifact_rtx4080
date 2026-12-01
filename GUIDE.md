# Reproducing the paper's RFM detection on an RTX 4080 without sudo

Paper: "Not so Refreshing" (USENIX Security 2025), section 3.4, Figures 4 and 5.
Artifact: Zenodo record 14884501, `notsorefreshing_artifact.zip` (md5 `1e96f969ce44e7c36725c9c5bbd16684`). The paper links record 14751122, a version of the same record that holds only the five side-channel datasets.
Everything below was run on dh2020pc19 (RTX 4080, driver 580.178.04, CUDA 11.8) on 2026-11-30.

## Short version

Two of the artifact's programs are enough, and neither needs root or MPS:

1. `LastPagesEvaluaiton` finds the blocks that share a DRAM bank with block 0, then hammers each one while timing block 0.
2. `RFM_leakage <timed block> <hammered block>` records the 1000 access times that Figure 5 plots.

On the 4080 both needed small changes (listed below). With them, Figure 4 and all three panels of Figure 5 come out as in the paper.

## What the paper does

A "block" is a 128-byte cache line; a 2 MB page has 16384 of them. All times are GPU clock cycles (2505 MHz here).

| Step | Paper | Program | What is measured |
|---|---|---|---|
| 1 | section 3.3, Figure 4 | `LastPagesEvaluaiton` (kernel `CompareTwoAddrs`) | Load block 0 and block i back to back, 250 times, keep the fastest. A slower pair means same bank, different row. |
| 2 | section 3.4, Observation 3 | `LastPagesEvaluaiton` (kernel `Communication`) | A second kernel loads and discards one such block 100000 times. Block 0's mean access time above 3000 cycles is what the paper calls RFM blocking. |
| 3 | section 3.4, Figure 5 | `RFM_leakage` (kernel `RFM_Timing`) | Block 0's access time, 1000 samples, while a second kernel hammers a chosen block. |

Not usable here: `gddr_reverseengineering` reads physical addresses from a patched driver through `sudo dmesg`. The paper's Algorithm 1 (take the last free 2 MB page) replaces it, and that is what the two programs above use.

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

## What I changed in the artifact, and why

The full diff against the Zenodo files is `changes.patch`; changed lines carry `[4080]`.

`LastPagesEvaluaiton.cu`
- `:400` the conflict threshold is the first argument. The artifact's 750 is for the RTX 4060 and finds nothing on the 4080.
- `:331` both addresses come from the same page (it was the last page and the one before it), so the block numbers can be passed to `RFM_leakage`.
- `:407`, `:450` every pair time and every hammer-test mean is written to a file. The artifact printed only the blocks above 3000.
- `:401` optional second argument: the reference block instead of block 0.

`RFM_leakage.cu`
- `:207` Algorithm 1 is switched on (it was commented out) and the plain `cudaMalloc` is off. With the plain allocation the block numbers did not carry over: `0 6016` was slow, `0 10794` and `6016 0` were not, in 3 of 3 runs. On the last page all three are slow. I do not know why the plain allocation differs.
- `:37` the hammer loop length is a build option. The artifact's 1000 gives 42 slow samples, the same number as in the `RFM_Leakage_data.txt` shipped with the artifact. The Makefile builds with 5000, which gives 235; the paper's Figure 5(c) shows about 200.

## Results on the 4080 (`results_dh2020pc19/`)

- **Figure 4** (`fig4_access_times.png`): the conflict cluster is separate, as in the paper, at 695 to 705 instead of 740 to 760.
- **Step 2** (`rfm_times.png`): hammering 24 of the 48 blocks puts block 0 at about 6000 cycles; the other 24 leave it at about 650.
- **Figure 5** (`fig5_rfm_leakage.png`): (a) flat near 610 with a spike about every 40 samples, (b) fluctuating between 600 and 1200, (c) 235 slow samples of 5000 to 13000 cycles, then back to 610.
- **Sub-banks**: the bank has 16 groups of four blocks in this page. Pairwise `RFM_leakage` runs split them into exactly two sets that slow each other (`extra_checks/pairs_last_page.txt`, `same_row_pairs.txt`). The paper reports 3 for the 4060 and 2 for the 3070 Ti and 3080.

## What this does and does not show

The artifact measures only block 0's latency. It never observes an RFM command or counter; "RFM" is the paper's explanation for the slow samples. Three things from my runs to look at before accepting it for the 4080:

1. **The slow part grows in step with the hammer loop**: 42, 235 and 999 slow samples for 1000, 5000 and 100000 iterations, about 375 to 410 cycles per iteration (`extra_checks/hammer_length.txt`). Sample 0 is already slow, and block 0 is back to normal as soon as the loop ends.
2. **The two sets cut through rows.** By the scan, blocks 0, 96, 130 and 226 are one row (none conflicts with another, all conflict with 6016). Hammering 96 slows block 0; hammering 130 or 226 does not. The other three rows split the same way (`extra_checks/other_reference_blocks.txt`). A counter of row activations would not separate two halves of one row, as far as I can see. The row assignment itself comes from timing only; I have no ground truth for it.
3. **The hammer test in step 2 is not fully stable.** In 2 of 12 runs a blocking block came out below 3000 (three blocks in total, one with no slow-down at all; `extra_checks/hammer_test_in_between_example.txt`). Rerun, or confirm a block with `RFM_leakage`, whose count was the same in every run to within one sample.
