# Draws, for every counter run of run_counters.sh, block 0's access time per sample on top (as in the paper's
# Figure 5) and the counters of interest below it on the same sample axis: (a), (b), (c) side by side, and (c)
# once more, zoomed in on the end of the hammer loop. Writes counters_run1.png, counters_run2.png, ...
# Usage: python3 plot_counters.py [results folder, default results/rfm_hwcounters]
#
# A counter's value for sample i is what it counted between the start of sample i and the start of sample i+1
# (RFM_Leakage_sample_times.txt). A snapshot that straddles a sample boundary is split between the two samples
# by time, so a value can be off by one snapshot (about 150 ns). Samples last from 0.2 to 4.5 us, so a count per
# sample would grow with the sample's length: events are drawn per us of the sample, states as % of the sample's
# time. Every row has the same y axis in every column, except block 0's access time in (a) and (b), as in Figure 5.
import csv
import glob
import os
import re
import sys

import numpy as np
import matplotlib
matplotlib.use("Agg")  # only writes PNG files, so no display is needed
import matplotlib.pyplot as plt

# The signals drawn: how ("per us" for events, "%" for states, "% busy" for an "empty" state, drawn as not
# empty), and what the y axis shows, written once on the far left of the row. {P} is block 0's channel.
SIGNALS = {"fb_actarb_activate_ch{P}_subp": ("per us", "activates per µs\nduring the sample"),
           "cmd_bottleneck_input_stalled": ("%", "% of the sample's time\nspent stalled"),
           "cmd_bottleneck_output_stalled": ("%", "% of the sample's time\nspent stalled"),
           "rd_requests_received": ("per us", "reads per µs\nduring the sample"),
           "fb_rdbankq_vc0_ch{P}_empty": ("% busy", "% of the sample's time\nthe queue holds\na request (not empty)")}

BLUE, TEXT, GREY = "#257de0", "#191919", "#666666"
plt.rcParams.update({"axes.edgecolor": GREY, "axes.labelcolor": TEXT, "text.color": TEXT,
                     "xtick.color": GREY, "ytick.color": GREY, "axes.spines.top": False,
                     "axes.spines.right": False, "font.size": 8})
LEFT_LABEL = {"fontsize": 8, "rotation": 0, "ha": "right", "va": "center", "multialignment": "left", "labelpad": 8}


def read_run(folder):
    """One run: access times, sample edges in ns since the first sample, and per perfmon its counts per sample."""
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
        times, counts = [], []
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
        counts = np.array(counts)
        cumulative = np.cumsum(counts, axis=0) - counts[0]      # counted since the first snapshot's time
        per_sample = np.array([np.diff(np.interp(edges, times, column)) for column in cumulative.T])
        perfmons[header[first].split(".")[0]] = {
            "names": [name.split(".", 1)[1] for name in header[first + 1:last]],
            "cycles": per_sample[0], "counts": per_sample[1:]}
    channel = re.search(r"timed block \d+: .* channel (\d+),", info).group(1)
    return {"access": access, "edges": edges, "perfmons": perfmons, "channel": channel,
            "hammer_end_sample": np.interp(hammer_end - origin, edges, np.arange(len(edges)), right=np.nan)}


def value_of(data, perfmon, column, unit):
    """One signal for every sample: per us of the sample, or % of the sample's time."""
    counted = data["perfmons"][perfmon]
    if unit == "per us":
        return counted["counts"][column] / (np.diff(data["edges"]) / 1000)
    busy = 100 * counted["counts"][column] / np.maximum(counted["cycles"], 1)
    return 100 - busy if unit == "% busy" else busy


def averages(data, perfmon, column):
    """Per us over the samples that began before the hammer loop ended, and over the samples after:
    all their counts divided by all their time. Returns (first sample, last sample + 1, rate) for each part."""
    counts = data["perfmons"][perfmon]["counts"][column]
    lengths = np.diff(data["edges"]) / 1000
    end = len(counts) if np.isnan(data["hammer_end_sample"]) else int(data["hammer_end_sample"]) + 1
    parts = [(0, end)] + ([(end, len(counts))] if end < len(counts) else [])
    return [(a, b, counts[a:b].sum() / lengths[a:b].sum()) for a, b in parts]


def draw(axis, values, first, last):
    """One counter, or the access times, for samples first .. last-1. Sample i is the step from i to i+1."""
    axis.plot(np.arange(first, last), values[first:last], color=BLUE, linewidth=0.7, drawstyle="steps-post")
    axis.tick_params(labelbottom=True, labelleft=True, labelsize=7)    # numbers on every graph


def counter_runs(results):
    """The numbers of the counter runs in a results folder: 1, 2, ..."""
    first_experiment = sorted(glob.glob(os.path.join(results, "[abc]_0_*")))[0]
    return range(1, len(glob.glob(os.path.join(first_experiment, "run*"))) + 1)


def read_counter_run(results, run):
    """One counter run of every experiment. Returns three lists: the signals of this run that are in SIGNALS, as
    (perfmon, name, column, unit, what the y axis shows); the whole columns, one per experiment; and the zoomed
    columns, one per experiment whose hammer loop ends inside the samples, on the samples around that end.
    A column is (letter, block, data, first sample, last sample)."""
    experiments = sorted(glob.glob(os.path.join(results, "[abc]_0_*")))
    runs = [read_run(os.path.join(experiment, f"run{run}")) for experiment in experiments]
    panels = [(perfmon, name, column, unit, shows) for perfmon, counted in runs[0]["perfmons"].items()
              for column, name in enumerate(counted["names"])
              for key, (unit, shows) in SIGNALS.items() if key.format(P=runs[0]["channel"]) in name]
    whole, zoomed = [], []
    for experiment, data in zip(experiments, runs):
        letter, _, block = os.path.basename(experiment).split("_")
        whole.append((letter, block, data, 0, len(data["access"])))
        if not np.isnan(data["hammer_end_sample"]):
            middle = int(data["hammer_end_sample"])
            zoomed.append((letter, block, data, max(0, middle - 20), min(len(data["access"]), middle + 15)))
    return panels, whole, zoomed


def draw_figure(panels, columns_to_draw, whole, path):
    """Writes one figure: a column per entry of columns_to_draw, with block 0's access time on top and a row per
    signal of panels below it. The y axes come from the whole columns, also when only some of them or only
    zoomed columns are drawn, so that figures drawn apart (separate_graphs.py) share their axes."""
    figure, axes = plt.subplots(len(panels) + 1, len(columns_to_draw), sharex="col", squeeze=False,
                                figsize=(1.8 + 5.4 * len(columns_to_draw), 2.9 + 1.9 * len(panels)),
                                gridspec_kw={"height_ratios": [1.4] + [1] * len(panels)})
    # per row, so that every column has the same y axis from 0
    highest = [max((data["access"].max() for letter, _, data, _, _ in whole if letter == "c"), default=0)]
    highest += [max(value_of(data, perfmon, signal_column, unit).max() for _, _, data, _, _ in whole)
                for perfmon, _, signal_column, unit, _ in panels]
    headroom = np.full(len(panels) + 1, 1.1)

    for column, (letter, block, data, first, last) in enumerate(columns_to_draw):
        zoomed = (last - first) < len(data["access"])
        top = axes[0][column]
        draw(top, data["access"], first, last)
        top.set_title(f"({letter}) block {block} hammered" + (f", samples {first} to {last - 1}" if zoomed else ""),
                      loc="left", fontsize=9)
        if column == 0:
            top.set_ylabel("access time of block 0\n(clock cycles)", **LEFT_LABEL)
        ends_inside = not np.isnan(data["hammer_end_sample"])
        top.set_title("dashed: the hammer loop ends" if ends_inside else "the hammer loop outlasts the samples",
                      loc="right", fontsize=7, color=GREY)
        if ends_inside:
            for axis in axes[:, column]:
                axis.axvline(data["hammer_end_sample"], color=GREY, linestyle="--", linewidth=0.8)

        for row, (perfmon, name, signal_column, unit, shows) in enumerate(panels, start=1):
            axis = axes[row][column]
            values = value_of(data, perfmon, signal_column, unit)
            draw(axis, values, first, last)
            short = name.replace("fbpa02pm_", "").replace("_subpmux", "").replace("ltc2pm_ltc_lts_", "")
            if unit == "% busy":        # drawn as 100% minus the counter, so the title says so
                short = f"100% - {short}"
            axis.set_title(f"{perfmon.split(':')[1]}  {short}", loc="left", fontsize=7, pad=2)    # the counter's name
            if column == 0:
                axis.set_ylabel(shows, **LEFT_LABEL)
            if "activate" in name:      # the average, while the hammer loop runs and after it ended
                texts = []
                for (_, _, rate), when in zip(averages(data, perfmon, signal_column),
                                              ("during hammer loop", "after hammer loop")):
                    texts.append(f"average {when}: {rate:.1f} per µs")
                axis.text(0.02, 0.97, "\n".join(texts), transform=axis.transAxes, va="top", fontsize=7.5,
                          bbox={"facecolor": "white", "edgecolor": "none", "pad": 1.5}, zorder=3)
                headroom[row] = 1.6     # room for that text above the line
        axes[-1][column].set_xlabel("Samples")
    for row, top_value in enumerate(highest):
        for axis, (letter, *_) in zip(axes[row], columns_to_draw):
            if row > 0 or letter == "c":
                axis.set_ylim(-0.04 * top_value, headroom[row] * max(top_value, 1e-9))
    figure.tight_layout()
    figure.savefig(path, dpi=110)
    plt.close(figure)


if __name__ == "__main__":
    results = sys.argv[1] if len(sys.argv) > 1 else "results/rfm_hwcounters"
    for run in counter_runs(results):
        panels, whole, zoomed = read_counter_run(results, run)
        draw_figure(panels, whole + zoomed, whole, os.path.join(results, f"counters_run{run}.png"))
