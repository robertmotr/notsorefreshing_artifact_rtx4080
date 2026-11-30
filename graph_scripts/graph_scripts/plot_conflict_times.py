# Histogram of the pair access times written by LastPagesEvaluaiton (the paper's Figure 4).
# Usage: python3 plot_conflict_times.py [conflict_times.txt]
import sys
import numpy as np
import matplotlib
matplotlib.use("Agg")  # only writes a PNG, so no display is needed
import matplotlib.pyplot as plt

path = sys.argv[1] if len(sys.argv) > 1 else "conflict_times.txt"
blocks, times = np.loadtxt(path, unpack=True)

one_cycle_bins = np.arange(times.min(), times.max() + 2)
plt.hist(times, bins=one_cycle_bins)
plt.yscale("log")  # the same-bank pairs are only a few dozen of the 16384 blocks
plt.xlabel("Access time of block 0 + block i (GPU clock cycles)")
plt.ylabel("Number of blocks")
plt.title("Row-buffer conflict scan")
plt.savefig(path.replace(".txt", ".png"), dpi=150)
