# Draws the paper's Figure 4 and Figure 5 and the per-block hammer result from the files run.sh wrote.
# Usage: python3 plot_figures.py [results folder, default results/rfm] [conflict threshold, default 655]
import glob
import os
import sys

import numpy as np
import matplotlib
matplotlib.use("Agg")  # only writes PNG files, so no display is needed
import matplotlib.pyplot as plt

folder = sys.argv[1] if len(sys.argv) > 1 else "results/rfm"
threshold = float(sys.argv[2]) if len(sys.argv) > 2 else 655.0

BLUE, TEXT, GREY = "#257de0", "#191919", "#666666"
plt.rcParams.update({"axes.edgecolor": GREY, "axes.labelcolor": TEXT, "text.color": TEXT,
                     "xtick.color": GREY, "ytick.color": GREY, "axes.spines.top": False,
                     "axes.spines.right": False, "grid.color": "#e6e6e6", "font.size": 9})

# Figure 4: how long block 0 + block i take together, for every block i of the 2 MB page.
blocks, pair_times = np.loadtxt(os.path.join(folder, "conflict_times.txt"), unpack=True)
conflicts = pair_times[pair_times > threshold]
fig, ax = plt.subplots(figsize=(6, 3.2))
ax.hist(pair_times, bins=np.arange(pair_times.min(), pair_times.max() + 5, 5), color=BLUE)
ax.set_yscale("log")  # the conflicting blocks are a few dozen of 16384, invisible on a linear axis
ax.axvline(threshold, color=GREY, linestyle="--", linewidth=1)
ax.text(threshold, ax.get_ylim()[1], f" threshold {threshold:.0f}", va="top", color=GREY)
if len(conflicts):
    ax.annotate(f"row buffer conflict\n({len(conflicts)} blocks)", xy=(conflicts.mean(), 30),
                xytext=(conflicts.mean(), 600), ha="center", arrowprops={"arrowstyle": "->", "color": GREY})
ax.set_xlabel("Access time of block 0 + block i, GPU SM clock cycles")
ax.set_ylabel("Number of blocks")
ax.set_title("Figure 4: access time distribution")
fig.tight_layout()
fig.savefig(os.path.join(folder, "fig4_access_times.png"), dpi=160)

# Figure 5: block 0's access time, sample by sample, while another block is hammered.
panel_titles = {"a": "(a) other bank", "b": "(b) same bank, not blocking", "c": "(c) same bank, blocking"}
fig, axes = plt.subplots(1, 3, figsize=(13, 3.2))
for ax, panel in zip(axes, "abc"):
    path = glob.glob(os.path.join(folder, f"fig5{panel}_0_*.txt"))[0]
    hammered_block = os.path.basename(path)[:-4].split("_")[2]
    times = np.loadtxt(path)
    ax.plot(times, color=BLUE, linewidth=0.7)
    ax.set_title(f"{panel_titles[panel]} (block {hammered_block})")
    ax.set_xlabel("Samples")
    ax.grid(axis="y")
    slow_samples = np.flatnonzero(times > 3000)
    if len(slow_samples) > 20:  # zoom on 20 slow samples, like the inset of the paper's Figure 5(c)
        inset = ax.inset_axes([0.45, 0.35, 0.5, 0.5])
        inset.plot(np.arange(20), times[:20], color=BLUE, linewidth=1)
        inset.set_xlabel("samples 0 to 19", fontsize=8)
        inset.tick_params(labelsize=7)
axes[0].set_ylabel("Access time of block 0, clock cycles")
fig.suptitle("Figure 5: access time of block 0 while a second kernel hammers another block")
fig.tight_layout()
fig.savefig(os.path.join(folder, "fig5_rfm_leakage.png"), dpi=160)

# Section 3.4's grouping step: block 0's mean access time while each conflicting block is hammered.
hammered, means = np.loadtxt(os.path.join(folder, "rfm_times.txt"), unpack=True, ndmin=2)
fig, ax = plt.subplots(figsize=(11, 3.4))
ax.bar([str(int(block)) for block in hammered], means, color=BLUE, width=0.7)
ax.axhline(3000, color=GREY, linestyle="--", linewidth=1)
ax.text(-0.4, 3050, "paper suggests >3000 cycles is RFM blocking", ha="left", va="bottom", color=GREY)
ax.tick_params(axis="x", rotation=90)
ax.set_xlabel("Hammered block (128-byte block number inside the 2 MB page)")
ax.set_ylabel("Mean access time of block 0, clock cycles")
ax.set_title("Hammer test on every block that conflicts with block 0")
fig.tight_layout()
fig.savefig(os.path.join(folder, "rfm_times.png"), dpi=160)
