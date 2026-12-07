# Draws a few slow samples of experiment (c) on a time axis: block 0's access time on top, each step as wide as
# that read lasted, and below it the activate counter of counter run 1 exactly as it was recorded, one step per
# snapshot. Nothing is summed per sample here (plot_counters.py does that). Writes waiting.png.
# Usage: python3 plot_waiting.py [results folder, default results/rfm_hwcounters] [first sample] [number of samples, default 9]
#
# Without a first sample the figure starts where the zoomed column of plot_counters.py starts: 20 samples before
# the one in which the hammer loop ends.
import csv
import glob
import os
import re
import statistics
import sys

import matplotlib
matplotlib.use("Agg")  # only writes a PNG file, so no display is needed
import matplotlib.pyplot as plt

BLUE, TEXT, GREY = "#257de0", "#191919", "#666666"
plt.rcParams.update({"axes.edgecolor": GREY, "axes.labelcolor": TEXT, "text.color": TEXT,
                     "xtick.color": GREY, "ytick.color": GREY, "axes.spines.top": False,
                     "axes.spines.right": False, "font.size": 8})
LEFT_LABEL = {"fontsize": 8, "rotation": 0, "ha": "right", "va": "center", "multialignment": "left", "labelpad": 8}


def draw_waiting(top, bottom, results, first=None, count=9):
    """Draws `count` samples of experiment (c), counter run 1, from sample `first` on: the access times on the
    axis `top`, the activate counter's snapshots on the axis `bottom`. Returns the first sample drawn."""
    experiment = glob.glob(os.path.join(results, "c_0_*"))[0]
    folder = os.path.join(experiment, "run1")
    info = open(os.path.join(folder, "info.txt")).read()
    access = [float(value) for value in open(os.path.join(folder, "RFM_Leakage_data.txt")).read().split()]
    starts = [int(line) for line in open(os.path.join(folder, "RFM_Leakage_sample_times.txt"))]   # ns, when each sample began

    if first is None:
        hammer_end = int(re.search(r"hammer loop: from \d+ to (\d+)", info).group(1))
        first = max(0, sum(start <= hammer_end for start in starts) - 1 - 20)
    begin, end = starts[first], starts[first + count]

    # The activate counter of block 0's chip and channel, as in plot_counters.py.
    rows = list(csv.reader(open(os.path.join(folder, "counters.csv"))))
    channel = re.search(r"timed block \d+: .* channel (\d+),", info).group(1)
    column = next(c for c, name in enumerate(rows[0]) if f"fb_actarb_activate_ch{channel}_subp" in name)
    perfmon, signal = rows[0][column].split(".")
    # One snapshot: the ns it ended at, the ns it lasted, the activates counted in it. The times are 19 digits, so
    # they are subtracted as integers. A snapshot without a time or without this perfmon's record is left out.
    snapshots = [(int(row[1]) - begin, int(row[2]), int(row[column])) for row in rows[1:]
                 if row[1] != "" and row[column] != "" and begin < int(row[1]) <= end]

    # Sample i is the step from its start to the start of sample i+1.
    shown = access[first:first + count]
    top.plot([(starts[k] - begin) / 1000 for k in range(first, first + count + 1)], shown + shown[-1:],
             color=BLUE, linewidth=0.7, drawstyle="steps-post")
    top.set_title(f"(c) block {os.path.basename(experiment).split('_')[2]} hammered, samples {first} to {first + count - 1}",
                  loc="left", fontsize=9)
    top.set_ylabel("access time of block 0\n(clock cycles)", **LEFT_LABEL)
    top.set_ylim(-0.04 * max(shown), 1.1 * max(shown))

    # Snapshot j is the step from where it began to where it ended.
    times = [(snapshots[0][0] - snapshots[0][1]) / 1000] + [ended / 1000 for ended, _, _ in snapshots]
    counts = [activates for _, _, activates in snapshots]
    bottom.plot(times, counts + counts[-1:], color=BLUE, linewidth=0.7, drawstyle="steps-post")
    short = signal.replace("fbpa02pm_", "").replace("_subpmux", "")
    bottom.set_title(f"{perfmon.split(':')[1]}  {short}", loc="left", fontsize=7, pad=2)    # the counter's name
    snapshot_length = statistics.median(lasted for _, lasted, _ in snapshots)
    bottom.set_ylabel(f"activates per\ncounter snapshot\n({snapshot_length:.0f} ns)", **LEFT_LABEL)
    bottom.set_yticks(range(max(counts) + 1))
    bottom.set_ylim(-0.04 * max(counts), 1.1 * max(counts))
    bottom.set_xlabel("Time (µs)")
    for axis in (top, bottom):
        axis.tick_params(labelbottom=True, labelleft=True, labelsize=7)    # numbers on both graphs
        axis.set_xlim(0, (end - begin) / 1000)
    return first


if __name__ == "__main__":
    results = sys.argv[1] if len(sys.argv) > 1 else "results/rfm_hwcounters"
    first = int(sys.argv[2]) if len(sys.argv) > 2 else None
    count = int(sys.argv[3]) if len(sys.argv) > 3 else 9
    figure, (top, bottom) = plt.subplots(2, 1, sharex=True, figsize=(9.9, 4.8), gridspec_kw={"height_ratios": [1.4, 1]})
    draw_waiting(top, bottom, results, first, count)
    figure.tight_layout()
    figure.savefig(os.path.join(results, "waiting.png"), dpi=110)
