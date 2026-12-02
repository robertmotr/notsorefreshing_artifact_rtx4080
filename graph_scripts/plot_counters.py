# Draws, for every counter run of run_counters.sh, the RFM_leakage graph on top and each counter
# below it on the same sample axis, with the three experiments (a), (b), (c) side by side.
# Usage: python3 plot_counters.py [results folder]
#
# A counter's value for sample i is what it counted between the start of sample i and the start
# of sample i+1 (RFM_Leakage_sample_times.txt). A snapshot that straddles a sample boundary is
# split between the two samples by time, so a value can be off by one snapshot (about 140 ns).
import csv
import glob
import os
import re
import sys

import numpy as np
import matplotlib
matplotlib.use("Agg")  # only writes PNG files, so no display is needed
import matplotlib.pyplot as plt

results = sys.argv[1] if len(sys.argv) > 1 else "results"
SLOW = 3000         # access times above this are the paper's "blocked" samples
LEVEL = 16          # a 1-bit signal that is 1 for this many cycles of one snapshot is a state, not an event

BLUE, TEXT, GREY = "#257de0", "#191919", "#666666"
plt.rcParams.update({"axes.edgecolor": GREY, "axes.labelcolor": TEXT, "text.color": TEXT,
                     "xtick.color": GREY, "ytick.color": GREY, "axes.spines.top": False,
                     "axes.spines.right": False, "font.size": 8})


def read_run(folder):
    """One run: access times, sample edges in ns since the first sample, and per perfmon its snapshots."""
    info = open(os.path.join(folder, "info.txt")).read()
    hammer_end = int(re.search(r"hammer loop: from \d+ to (\d+)", info).group(1))
    access = np.loadtxt(os.path.join(folder, "RFM_Leakage_data.txt"))
    sample_times = [int(line) for line in open(os.path.join(folder, "RFM_Leakage_sample_times.txt"))]
    origin = sample_times[0]            # the times are 19 digits: subtract as integers, then use floats
    edges = np.array([time - origin for time in sample_times], dtype=float)

    rows = list(csv.reader(open(os.path.join(folder, "counters.csv"))))
    header, rows = rows[0], rows[1:]
    cycle_columns = [c for c, name in enumerate(header) if name.endswith(".cycles")]
    perfmons = {}
    for p, first in enumerate(cycle_columns):
        last = cycle_columns[p + 1] if p + 1 < len(cycle_columns) else len(header)
        times, counts, largest = [], [], np.zeros(last - first)
        waiting = np.zeros(last - first)        # counts of a snapshot whose time record is missing
        for row in rows:
            if row[first] == "":                # this perfmon's record is missing: its next one holds the counts
                continue
            values = np.array([float(value) for value in row[first:last]])
            if row[1] == "":
                waiting += values
                continue
            times.append(int(row[1]) - origin)
            counts.append(values + waiting)
            waiting[:] = 0
            if row[3] == "1" and 0 <= times[-1] <= edges[-1]:
                largest = np.maximum(largest, values)
        counts = np.array(counts)
        cumulative = np.cumsum(counts, axis=0) - counts[0]      # counted since the first snapshot's time
        per_sample = np.array([np.diff(np.interp(edges, times, column)) for column in cumulative.T])
        perfmons[header[first].split(".")[0]] = {
            "names": [name.split(".", 1)[1] for name in header[first + 1:last]],
            "cycles": per_sample[0], "counts": per_sample[1:], "largest": largest[1:]}
    return {"access": access, "edges": edges, "perfmons": perfmons,
            "hammer_end_sample": np.interp(hammer_end - origin, edges, np.arange(len(edges)), right=np.nan)}


def signals_of(perfmon):
    """Groups the columns name[0], name[1], ... of a signal that carries a number. Returns (name, columns)."""
    signals = {}
    for column, name in enumerate(perfmon["names"]):
        signals.setdefault(name.split("[")[0], []).append(column)
    return list(signals.items())


experiments = sorted(glob.glob(os.path.join(results, "[abc]_0_*")))
summary = open(os.path.join(results, "summary.csv"), "w")
summary.write("run,experiment,perfmon,signal,unit,slow_samples,other_samples\n")

for run in range(1, len(glob.glob(os.path.join(experiments[0], "run*"))) + 1):
    runs = [read_run(os.path.join(experiment, f"run{run}")) for experiment in experiments]
    panels = [(perfmon, name, columns) for perfmon in runs[0]["perfmons"]
              for name, columns in signals_of(runs[0]["perfmons"][perfmon])]

    # One column per experiment, and one more that zooms in on the samples around the end of the
    # hammer loop wherever that end lies inside the samples: (letter, block, data, first sample, last sample).
    columns_to_draw = []
    for experiment, data in zip(experiments, runs):
        letter, _, block = os.path.basename(experiment).split("_")
        columns_to_draw.append((letter, block, data, 0, len(data["access"])))
    for letter, block, data, _, _ in list(columns_to_draw):
        if not np.isnan(data["hammer_end_sample"]):
            middle = int(data["hammer_end_sample"])
            columns_to_draw.append((letter, block, data, max(0, middle - 20), min(len(data["access"]), middle + 15)))

    figure, axes = plt.subplots(len(panels) + 1, len(columns_to_draw), sharex="col", squeeze=False,
                                figsize=(5.4 * len(columns_to_draw), 2.0 + 0.85 * len(panels)),
                                gridspec_kw={"height_ratios": [2.2] + [1] * len(panels)})

    def draw(axis, values, first, last):
        """One counter, or the access times, for samples first .. last-1. Sample i is the step from i to i+1."""
        shown = values[first:last]
        axis.plot(np.arange(first, last), shown, color=BLUE, linewidth=0.7, drawstyle="steps-post")
        top = shown.max() if shown.max() > 0 else 1
        axis.set_ylim(-0.06 * top, 1.15 * top)      # a little room below, so that a line at 0 can be seen
        if not shown.any():
            axis.text(0.5, 0.5, "always 0", transform=axis.transAxes, ha="center", va="center", color=GREY, fontsize=7)

    for column, (letter, block, data, first, last) in enumerate(columns_to_draw):
        slow = data["access"] > SLOW
        zoomed = (last - first) < len(data["access"])
        top = axes[0][column]
        draw(top, data["access"], first, last)
        top.set_title(f"({letter}) block {block} hammered" + (f", samples {first} to {last - 1}" if zoomed else ""),
                      loc="left", fontsize=9)
        top.set_ylabel("access time of block 0\n(clock cycles)", fontsize=7)
        ends_inside = not np.isnan(data["hammer_end_sample"])
        top.set_title("dashed: the hammer loop ends" if ends_inside else "the hammer loop outlasts the samples",
                      loc="right", fontsize=7, color=GREY)
        if ends_inside:
            for axis in axes[:, column]:
                axis.axvline(data["hammer_end_sample"], color=GREY, linestyle="--", linewidth=0.8)

        for row, (perfmon, name, signal_columns) in enumerate(panels, start=1):
            counted = data["perfmons"][perfmon]
            cycles = np.maximum(counted["cycles"], 1)
            if len(signal_columns) > 1:     # a number: its average value while the sample lasted
                values = sum(counted["counts"][c] * 2 ** bit for bit, c in enumerate(signal_columns)) / cycles
                unit = f"average value ({len(signal_columns)} bits)"
            elif max(r["perfmons"][perfmon]["largest"][signal_columns[0]] for r in runs) >= LEVEL:
                values = 100 * counted["counts"][signal_columns[0]] / cycles
                unit = "% of the sample's cycles"
            else:
                values = counted["counts"][signal_columns[0]]
                unit = "count per sample"
            short = name.replace("fbpa02pm_", "").replace("_subpmux", "").replace("ltc2pm_ltc_lts_", "")
            draw(axes[row][column], values, first, last)
            axes[row][column].set_title(f"{perfmon.split(':')[1]}  {short}", loc="left", fontsize=7, pad=2)
            axes[row][column].set_title(unit, loc="right", fontsize=7, pad=2, color=GREY)
            if not zoomed:
                summary.write(f"{run},{letter},{perfmon},{short},{unit},"
                              f"{values[slow].mean() if slow.any() else ''},{values[~slow].mean()}\n")
        axes[-1][column].set_xlabel("Samples")
    figure.tight_layout()
    figure.savefig(os.path.join(results, f"counters_run{run}.png"), dpi=110)
    plt.close(figure)
summary.close()
