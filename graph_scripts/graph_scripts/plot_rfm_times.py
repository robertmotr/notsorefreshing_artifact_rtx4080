# Mean access time of block 0 while each same-bank block is hammered, written by LastPagesEvaluaiton.
# Usage: python3 plot_rfm_times.py [rfm_times.txt]
import sys
import numpy as np
import matplotlib
matplotlib.use("Agg")  # only writes a PNG, so no display is needed
import matplotlib.pyplot as plt

path = sys.argv[1] if len(sys.argv) > 1 else "rfm_times.txt"
blocks, means = np.loadtxt(path, unpack=True)

labels = [str(int(block)) for block in blocks]
plt.figure(figsize=(12, 5))
plt.bar(labels, means)
plt.xticks(rotation=90)
plt.xlabel("Hammered block (128-byte block index in the 2MB page)")
plt.ylabel("Mean access time of block 0 (GPU clock cycles)")
plt.title("RFM blocking per same-bank block")
plt.tight_layout()
plt.savefig(path.replace(".txt", ".png"), dpi=150)
