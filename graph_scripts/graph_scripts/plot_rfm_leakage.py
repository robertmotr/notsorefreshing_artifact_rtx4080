# Access time of every sample written by RFM_leakage (the paper's Figure 5).
# Usage: python3 plot_rfm_leakage.py [RFM_Leakage_data.txt]
import sys
import numpy as np
import matplotlib
matplotlib.use("Agg")  # only writes a PNG, so no display is needed
import matplotlib.pyplot as plt

path = sys.argv[1] if len(sys.argv) > 1 else "RFM_Leakage_data.txt"
times = np.loadtxt(path)

plt.plot(times)
plt.xlabel("Samples")
plt.ylabel("Access time (GPU clock cycles)")
plt.title("RFM leakage")
plt.savefig(path.replace(".txt", ".png"), dpi=150)
