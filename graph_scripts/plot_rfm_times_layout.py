# rfm_times.txt (block 0's mean access time while each conflicting block is hammered) as bars, with each block's
# place as amap decodes it in a grid under its bar. Also writes the same as a table.
# Usage: python3 plot_rfm_times_layout.py [results folder, default results/rfm_hwcounters]
# Reads rfm_times.txt and amap_blocks.txt (what `amap ADDRESS...` printed for block 0 first, then the blocks;
# run_counters.sh writes it) and writes rfm_times_layout.png and rfm_times_layout.csv into that folder.
import os
import re
import sys

import matplotlib
matplotlib.use("Agg")  # only writes a PNG file, so no display is needed
import matplotlib.pyplot as plt
from matplotlib.patches import Patch, Rectangle

results = sys.argv[1] if len(sys.argv) > 1 else "results/rfm_hwcounters"
BLUE, ORANGE, TEXT, GREY, SAME = "#257de0", "#f47230", "#191919", "#666666", "#dddddd"
plt.rcParams.update({"axes.edgecolor": GREY, "axes.labelcolor": TEXT, "text.color": TEXT, "xtick.color": GREY,
                     "ytick.color": GREY, "axes.spines.top": False, "axes.spines.right": False, "font.size": 9})

# The fields of amap's decode that are drawn. The driver reports one FBPA per FBP on this card, so FBP = FBPA.
FIELDS = [("FBP = FBPA", "fbpa"), ("L2 unit (LTC)", "ltc"), ("L2 slice (LTS)", "slice"), ("chip (subpartition)", "chip"),
          ("channel", "channel"), ("bank", "bank"), ("row", "row"), ("column", "column")]
decoded = re.findall(r"\n(0x[0-9a-f]+)\n  DRAM, amaplib numbers   LTC \d+, subpartition \d+, pseudo channel (\d+), "
                     r"bank (\d+), row (\d+), column (\d+)\n  DRAM, hardware numbers  LTC (\d+), FBPA (\d+), "
                     r"subpartition (\d+).*\n  L2 path                 slice (\d+)",
                     open(os.path.join(results, "amap_blocks.txt")).read())
base = int(decoded[0][0], 16)       # block 0; block i is at block 0's address + 128 i
place = {}
for address, *numbers in decoded:
    place[(int(address, 16) - base) // 128] = dict(zip(("channel", "bank", "row", "column", "ltc", "fbpa", "chip", "slice"),
                                                       map(int, numbers)), address=address)
times = {int(line.split()[0]): float(line.split()[1]) for line in open(os.path.join(results, "rfm_times.txt"))}

with open(os.path.join(results, "rfm_times_layout.csv"), "w") as table:
    table.write("block,physical address," + ",".join(name for name, _ in FIELDS) + ",mean access time of block 0\n")
    for block in [0] + sorted(times):
        fields = ",".join(str(place[block][key]) for _, key in FIELDS)
        time = f"{times[block]:.0f}" if block in times else "(the timed block)"
        table.write(f"{block},{place[block]['address']},{fields},{time}\n")

# x positions: block 0 first (in the grid only), then the blocks grouped by DRAM row. A DRAM row is one half of
# amap's row: columns 0-511 or 512-1023.
def dram_row(block):
    return (place[block]["bank"], place[block]["row"], place[block]["column"] >= 512)

positions, groups, x = {0: 0}, [], 2
for group in sorted({dram_row(block) for block in times}):
    blocks = sorted(block for block in times if dram_row(block) == group)
    groups.append((group, x, x + len(blocks) - 1))
    for block in blocks:
        positions[block] = x
        x += 1
    x += 1      # a gap between DRAM rows

figure, (bars, grid) = plt.subplots(2, 1, sharex=True, figsize=(18, 8.5), gridspec_kw={"height_ratios": [3, 2.2]})
for block in times:
    same_slice = place[block]["slice"] == place[0]["slice"]
    bars.bar(positions[block], times[block], width=0.75, color=BLUE if same_slice else ORANGE)
for (bank, row, upper), first, last in groups:
    bars.text((first + last) / 2, 1.02, f"bank {bank}, row {row}, columns {'512-1023' if upper else '0-511'}",
              transform=bars.get_xaxis_transform(), ha="center")
    bars.axvline(last + 1, color=GREY, linewidth=0.8, linestyle=":")
bars.set_ylabel("block 0's mean access time\nwhile the block is hammered\n(clock cycles)", rotation=0, ha="right", va="center")
bars.legend(handles=[Patch(color=BLUE, label="goes through block 0's L2 slice"),
                     Patch(color=ORANGE, label="goes through the other L2 slice")],
            loc="upper left", frameon=False, bbox_to_anchor=(0.0, 1.16), ncol=2)

# The grid: one row per field, one column per block, grey where the value is the same as block 0's.
for row, (name, key) in enumerate(FIELDS):
    for block, position in positions.items():
        value = place[block][key]
        grid.add_patch(Rectangle((position - 0.47, row - 0.45), 0.94, 0.9, linewidth=0.5, edgecolor="#bbbbbb",
                                 facecolor=SAME if value == place[0][key] else "white"))
        grid.text(position, row, str(value), ha="center", va="center", fontsize=6.5 if value < 10000 else 5.5,
                  fontweight="bold" if block == 0 else "normal")
grid.set_ylim(len(FIELDS) - 0.5, -0.5)
grid.set_yticks(range(len(FIELDS)), [name for name, _ in FIELDS])
grid.tick_params(axis="y", length=0)
grid.spines[["left", "bottom"]].set_visible(False)
grid.set_xticks(sorted(positions.values()), ["block 0\n(timed)"] + [str(block) for block in sorted(times, key=positions.get)],
               rotation=90, fontsize=7)
grid.set_xlim(-0.6, x - 1.4)
grid.set_title("amap's decode of each block's physical address (grey: the same as block 0)", loc="left", fontsize=9)
figure.tight_layout()
figure.savefig(os.path.join(results, "rfm_times_layout.png"), dpi=140)
