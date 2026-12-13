from __future__ import annotations

from pathlib import Path
import textwrap

import matplotlib.pyplot as plt
from matplotlib.patches import FancyArrowPatch, FancyBboxPatch


ROOT = Path(__file__).resolve().parents[1]
OUT_DIR = ROOT / "outputs" / "figures"
OUT_DIR.mkdir(parents=True, exist_ok=True)

plt.rcParams["font.family"] = "DejaVu Serif"
plt.rcParams["font.size"] = 11
plt.rcParams["font.weight"] = "normal"
plt.rcParams["font.style"] = "normal"


BLUE = "#2F5F8F"
GREEN = "#5E7F52"
RUST = "#B35A2A"
LIGHT = "#F4F8FC"
LIGHT_GREEN = "#F1F6EE"
LIGHT_RUST = "#F8EFE8"
GREY = "#6f6f6f"


def add_round_box(ax, xy, width, height, text, edge=BLUE, face="white", fontsize=11):
    x, y = xy
    patch = FancyBboxPatch(
        (x, y),
        width,
        height,
        boxstyle="round,pad=0.004,rounding_size=0.01",
        linewidth=1.2,
        edgecolor=edge,
        facecolor=face,
    )
    ax.add_patch(patch)
    ax.text(
        x + width / 2,
        y + height / 2,
        text,
        ha="center",
        va="center",
        fontsize=fontsize,
        color=edge if edge != GREY else GREY,
        fontweight="normal",
        fontstyle="normal",
        linespacing=1.15,
    )
    return patch


def add_text_box(ax, xy, width, height, lines, edge=BLUE, face="white", fontsize=8.6):
    x, y = xy
    patch = FancyBboxPatch(
        (x, y),
        width,
        height,
        boxstyle="round,pad=0.004,rounding_size=0.01",
        linewidth=1.2,
        edgecolor=edge,
        facecolor=face,
    )
    ax.add_patch(patch)
    wrapped_lines: list[str] = []
    for line in lines:
        if line.startswith("\u2022"):
            base = line[1:].strip()
            chunks = textwrap.wrap(base, width=22) or [base]
            wrapped_lines.append(u"\u2022 " + chunks[0])
            wrapped_lines.extend(["  " + c for c in chunks[1:]])
        else:
            chunks = textwrap.wrap(line, width=23) or [line]
            wrapped_lines.extend(chunks)
    y_cursor = y + height - 0.02
    for idx, line in enumerate(wrapped_lines):
        ax.text(
            x + 0.009,
            y_cursor - idx * 0.022,
            line,
            ha="left",
            va="top",
            fontsize=fontsize,
            color=edge if edge != GREY else GREY,
            fontweight="normal",
            fontstyle="normal",
            linespacing=1.1,
        )
    return patch


def add_arrow(ax, p1, p2, color=BLUE, linestyle="-"):
    arr = FancyArrowPatch(
        p1,
        p2,
        arrowstyle="-|>",
        mutation_scale=12,
        linewidth=1.2,
        color=color,
        linestyle=linestyle,
        shrinkA=4,
        shrinkB=4,
    )
    ax.add_patch(arr)


def step_box(ax, x, y, w, h, number, text):
    add_round_box(ax, (x, y), w, h, "", edge=BLUE, face=LIGHT)
    circle_color = BLUE if number <= 4 else GREEN
    if number == 7:
        circle_color = RUST
    circ = plt.Circle((x + w / 2, y + h - 0.045), 0.018, facecolor=circle_color, edgecolor=circle_color)
    ax.add_patch(circ)
    ax.text(x + w / 2, y + h - 0.045, str(number), ha="center", va="center", color="white", fontsize=9.5)
    wrapped = "\n".join(textwrap.wrap(text, width=16))
    ax.text(
        x + w / 2,
        y + h - 0.075,
        wrapped,
        ha="center",
        va="top",
        fontsize=8.6,
        color="#222222",
        fontweight="normal",
        fontstyle="normal",
        linespacing=1.05,
    )


fig = plt.figure(figsize=(13.5, 10))
ax = plt.axes([0, 0, 1, 1])
ax.set_xlim(0, 1)
ax.set_ylim(0, 1)
ax.axis("off")


# Top titles
fi_top = add_round_box(ax, (0.12, 0.87), 0.24, 0.06, "Financial Institutions (FI)", edge=BLUE, face=LIGHT)
fm_top = add_round_box(ax, (0.64, 0.87), 0.24, 0.06, "Financial Markets (FM)", edge=GREEN, face=LIGHT_GREEN)


# Mid-level blocks
fi_boxes = [
    add_round_box(ax, (0.05, 0.72), 0.10, 0.08, "FIA\nAccess", edge=BLUE, face=LIGHT),
    add_round_box(ax, (0.18, 0.72), 0.10, 0.08, "FID\nDepth", edge=BLUE, face=LIGHT),
    add_round_box(ax, (0.31, 0.72), 0.10, 0.08, "FIE\nEfficiency", edge=BLUE, face=LIGHT),
]
fm_boxes = [
    add_round_box(ax, (0.56, 0.72), 0.10, 0.08, "FMD\nDepth", edge=GREEN, face=LIGHT_GREEN),
    add_round_box(ax, (0.70, 0.72), 0.10, 0.08, "FMA\nAccess\nNot used in baseline", edge=GREY, face="#fbfbfb", fontsize=8.8),
    add_round_box(ax, (0.84, 0.72), 0.10, 0.08, "FME\nEfficiency", edge=GREEN, face=LIGHT_GREEN),
]


# Detail boxes
add_text_box(
    ax,
    (0.02, 0.42),
    0.14,
    0.25,
    [
        u"\u2022 Bank branches / 100k adults",
        u"\u2022 ATMs / 100k adults",
    ],
    face=LIGHT,
)
add_text_box(
    ax,
    (0.17, 0.42),
    0.16,
    0.25,
    [
        u"\u2022 Private-sector credit / GDP",
        u"\u2022 Pension fund assets / GDP",
        "Mutual funds and insurance excluded",
    ],
    face=LIGHT,
)
add_text_box(
    ax,
    (0.34, 0.42),
    0.16,
    0.25,
    [
        u"\u2022 Net interest margin (reversed)",
        u"\u2022 Lending-deposit spread (reversed)",
        u"\u2022 ROA",
        u"\u2022 ROE",
        "Non-interest income and overhead costs excluded",
    ],
    face=LIGHT,
)
add_text_box(
    ax,
    (0.54, 0.42),
    0.15,
    0.25,
    [
        u"\u2022 Market capitalization / GDP",
        u"\u2022 Stocks traded / GDP",
        "Bond-market variables excluded",
    ],
    edge=GREEN,
    face=LIGHT_GREEN,
)
add_text_box(
    ax,
    (0.70, 0.42),
    0.15,
    0.25,
    [
        "Omitted due to limited country coverage",
    ],
    edge=GREY,
    face="#fbfbfb",
)
add_text_box(
    ax,
    (0.86, 0.42),
    0.11,
    0.25,
    [
        u"\u2022 Turnover ratio",
    ],
    edge=GREEN,
    face=LIGHT_GREEN,
)


# connectors top to mid
for x_mid in (0.10, 0.23, 0.36):
    add_arrow(ax, (0.24, 0.87), (x_mid, 0.80))
for x_mid in (0.61, 0.75, 0.89):
    add_arrow(ax, (0.76, 0.87), (x_mid, 0.80), color=GREEN if abs(x_mid - 0.75) > 1e-6 else GREY)

# connectors mid to detail
for x in (0.10, 0.23, 0.36, 0.61, 0.75, 0.89):
    if abs(x - 0.75) < 1e-6:
        add_arrow(ax, (x, 0.72), (x, 0.66), color=GREY, linestyle="--")
    elif x >= 0.55:
        add_arrow(ax, (x, 0.72), (x, 0.66), color=GREEN)
    else:
        add_arrow(ax, (x, 0.72), (x, 0.66), color=BLUE)


# Construction steps
ax.text(
    0.5,
    0.355,
    "Construction steps",
    ha="center",
    va="center",
    fontsize=11,
    color=BLUE,
    fontweight="normal",
    fontstyle="normal",
)

step_texts = [
    "Collect updated country-year series",
    "Forward-fill and apply block-specific zero rules",
    "Winsorize (5th-95th pct.)",
    "Min-max normalize [0,1]",
    "Align direction (reverse NIM and spread)",
    "PCA weights within FI/FM sub-indices",
    "Form FI and FM indices on a 0–1 scale",
]
start_x = 0.027
gap = 0.022
box_w = 0.115
box_h = 0.21
y = 0.079
for i, text in enumerate(step_texts, start=1):
    x = start_x + (i - 1) * (box_w + gap)
    step_box(ax, x, y, box_w, box_h, i, text)
    if i < len(step_texts):
        add_arrow(ax, (x + box_w, y + box_h / 2), (x + box_w + gap, y + box_h / 2))


png_path = OUT_DIR / "Figure_7.png"
pdf_path = OUT_DIR / "Figure_7.pdf"
fig.savefig(png_path, dpi=200, facecolor="white", bbox_inches="tight")
fig.savefig(pdf_path, facecolor="white", bbox_inches="tight", metadata={"CreationDate": None})
plt.close(fig)



