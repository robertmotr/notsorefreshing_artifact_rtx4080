# Draws the figures of plot_counters.py and plot_waiting.py again in pieces that fit on a slide, into a folder of
# their own. Nothing is measured or computed here: the two scripts do the drawing, with the same axes as in
# their own figures.
#   run<N>_<kind>.png         (a), (b), (c) side by side: block 0's access time and one kind of counter of run N
#   run<N>_<kind>_zoom.png    the same rows for (c) alone, zoomed in on the end of the hammer loop
#   waiting.png               left: block 0's access time over all samples of (c), counter run 1
#                             right: plot_waiting.py's figure, a few of those samples with the activate counter
# Usage: python3 separate_graphs.py [results folder, default results/rfm_hwcounters] [output folder, default <results folder>_slides]
import os
import sys

import matplotlib.pyplot as plt

import plot_counters
import plot_waiting

# The counters that go into one file together: the file's name -> what the name of such a signal contains.
KINDS = {"activates": "fb_actarb_activate", "l2_stalled": "cmd_bottleneck",
         "l2_reads": "rd_requests_received", "read_queue": "fb_rdbankq"}
WAITING_SAMPLES = 9     # how many samples the right half of waiting.png shows

results = sys.argv[1] if len(sys.argv) > 1 else "results/rfm_hwcounters"
output = sys.argv[2] if len(sys.argv) > 2 else results.rstrip("/") + "_slides"
os.makedirs(output, exist_ok=True)

for run in plot_counters.counter_runs(results):
    panels, whole, zoomed = plot_counters.read_counter_run(results, run)
    for kind, text in KINDS.items():
        chosen = [panel for panel in panels if text in panel[1]]    # panel[1] is the signal's name
        if chosen:
            plot_counters.draw_figure(chosen, whole, whole, os.path.join(output, f"run{run}_{kind}.png"))
        if chosen and zoomed:
            plot_counters.draw_figure(chosen, zoomed, whole, os.path.join(output, f"run{run}_{kind}_zoom.png"))

# waiting.png. The left graph spans the height of the two graphs on the right.
_, whole, _ = plot_counters.read_counter_run(results, 1)
_, block, data, _, samples = next(column for column in whole if column[0] == "c")
figure = plt.figure(figsize=(17.1, 4.8))
grid = figure.add_gridspec(2, 2, height_ratios=[1.4, 1])
left = figure.add_subplot(grid[:, 0])
top = figure.add_subplot(grid[0, 1])
bottom = figure.add_subplot(grid[1, 1], sharex=top)
first = plot_waiting.draw_waiting(top, bottom, results, None, WAITING_SAMPLES)

plot_counters.draw(left, data["access"], 0, samples)
left.axvspan(first, first + WAITING_SAMPLES, color=plot_counters.GREY, alpha=0.3, linewidth=0)
left.set_title(f"(c) block {block} hammered", loc="left", fontsize=9)
left.set_title("grey: the samples on the right", loc="right", fontsize=7, color=plot_counters.GREY)
left.set_ylabel("access time of block 0\n(clock cycles)", **plot_counters.LEFT_LABEL)
left.set_ylim(-0.04 * data["access"].max(), 1.1 * data["access"].max())
left.set_xlabel("Samples")
figure.tight_layout()
figure.savefig(os.path.join(output, "waiting.png"), dpi=110)
