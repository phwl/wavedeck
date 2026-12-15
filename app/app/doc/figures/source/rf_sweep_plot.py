"""Figure 11 of the manual: packets decoded through a simulated FM link with RF noise.

    python3 rf_sweep_plot.py      -> ../fig18-rf-sweep.png

Reads aprs-tests/results/6-rf-sweep.csv, written by aprs-tests/scripts/rf_sweep.py.
"""
import csv, os
from collections import defaultdict
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib import font_manager

HERE = os.path.dirname(os.path.abspath(__file__))
CSV = os.path.join(HERE, "..", "..", "..", "aprs-tests", "results", "6-rf-sweep.csv")
NAMES = ["Dire Wolf A+", "Dire Wolf A+ -F 1", "WaveDeck, no repair", "WaveDeck"]
STYLE = {"Dire Wolf A+": ("#A6A6A6", "-", "o"), "Dire Wolf A+ -F 1": ("#1A345E", "-", "s"),
         "WaveDeck, no repair": ("#E64626", "--", "^"), "WaveDeck": ("#E64626", "-", "D")}
LABEL = {"Dire Wolf A+": "Dire Wolf A+", "Dire Wolf A+ -F 1": "Dire Wolf A+, 1-bit repair",
         "WaveDeck, no repair": "WaveDeck without repair", "WaveDeck": "WaveDeck"}

for f in ("LiberationSans-Regular.ttf", "LiberationSans-Bold.ttf"):
    p = os.path.join("/usr/share/fonts/truetype/liberation", f)
    if os.path.exists(p):
        font_manager.fontManager.addfont(p)
plt.rcParams.update({"font.family": ["Liberation Sans", "Arial", "DejaVu Sans"], "font.size": 12})

found, trials = defaultdict(lambda: defaultdict(int)), defaultdict(int)
for row in csv.DictReader(open(CSV)):
    level = float(row["cnr_db"]); trials[level] += 1
    for n in NAMES:
        found[n][level] += int(row[f"{n} found"])
levels = sorted(l for l in trials if l >= 5)

fig, ax = plt.subplots(figsize=(10.5, 5.0), dpi=150)
for n in NAMES:
    colour, dash, mark = STYLE[n]
    ax.plot(levels, [100 * found[n][l] / (10 * trials[l]) for l in levels], color=colour, linestyle=dash,
            marker=mark, markersize=5, linewidth=2.2 if n == "WaveDeck" else 1.6, label=LABEL[n])
ax.set_xlim(max(levels) + 0.25, min(levels) - 0.25)            # signal falls to the right
ax.set_ylim(0, 102)
ax.set_xlabel("Carrier-to-noise ratio in a 12 kHz IF bandwidth (dB)")
ax.set_ylabel("Packets decoded (%)")
ax.grid(True, color="#E3E3E3"); ax.set_axisbelow(True)
for s in ("top", "right"):
    ax.spines[s].set_visible(False)
top = ax.secondary_xaxis("top", functions=(lambda c: c - 128.2, lambda d: d + 128.2))
top.set_xlabel("Approximate signal at the antenna for a noise figure of 5 dB (dBm)", color="#595959")
top.tick_params(colors="#595959")
ax.axhline(50, color="#BFBFBF", linewidth=1, linestyle=":")
ax.legend(loc="lower left", frameon=False)
fig.tight_layout()
out = os.path.join(HERE, "..", "fig18-rf-sweep.png")
fig.savefig(out)
print("saved", os.path.normpath(out))
