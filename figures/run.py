"""Render all 18 figures from the replication outputs and histogram exports."""
import csv
import datetime as dt
from pathlib import Path
import runpy
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import matplotlib.dates as mdates
import numpy as np

HERE = Path(__file__).resolve().parent
DATA = HERE / "data"
H = HERE.parent / "outputs" / "h12"
OUT = H.parent / "figures"
REF = HERE.parent / "reference" / "diagnostics"
OUT.mkdir(exist_ok=True, parents=True)
BLUE, RUST, GREEN = "#1F4E79", "#B35A2A", "#497349"
plt.rcParams.update({"font.family": "DejaVu Serif", "font.size": 10,
                     "axes.spines.top": False, "axes.spines.right": False,
                     "axes.edgecolor": "#99a6af", "axes.labelcolor": "#283747",
                     "axes.axisbelow": True, "axes.titlelocation": "left",
                     "legend.frameon": False, "axes.titlepad": 10,
                     "axes.grid": True, "axes.grid.axis": "y", "grid.color": "#e2e7eb"})
EVENTS = {"shanghai": ("Shanghai Upgrade", "2023-04-12"), "merge": ("The Merge", "2022-09-15")}
LABELS = {"hhi": "Scaled HHI", "top5": "Pareto α, top 5%", "top10": "Pareto α, top 10%"}
CUTOFFS = [*range(1, 11), 12, 15]


def read(path):
    with path.open(encoding="utf-8-sig", newline="") as f:
        return list(csv.DictReader(f))


def save_csv(name, rows):
    with (OUT / name).open("w", encoding="utf-8", newline="") as f:
        w = csv.DictWriter(f, fieldnames=list(rows[0]))
        w.writeheader()
        w.writerows(rows)


def col(rows, key):
    return np.array([float(r[key]) for r in rows])


def save(fig, name):
    for suffix in ("png", "pdf"):
        meta = {"CreationDate": None} if suffix == "pdf" else {}
        fig.savefig(OUT / f"Figure_{name}.{suffix}", dpi=200, bbox_inches="tight", metadata=meta)
    plt.close(fig)


def panels(n, m=1, size=(8.3, 9.3)):
    return plt.subplots(n, m, figsize=size, layout="constrained")


def timeline():
    fig, axes = panels(2, size=(9, 4.8))
    for i, (ax, event, panel) in enumerate(zip(axes, ("merge", "shanghai"), ("merge_h1", "shanghai"))):
        rows = read(H / (panel + ".csv"))
        title, date = EVENTS[event]
        dates = [dt.date.fromisoformat(s) for s in (rows[0]["date"], date, rows[-1]["date"])]
        ax.set(xlim=(dates[0], dates[2]), ylim=(-1, 1))
        ax.axis("off")
        ax.set_title(("A. Secondary event" if i == 0 else "B. Main event") + "   /   " + title)
        for j, (color, label) in enumerate(((BLUE, "Pre-event"), (RUST, "Post-event"))):
            start, end = dates[j:j+2]
            ax.axvspan(start, end, .36, .62, color=color, alpha=.13)
            ax.text(start + (end - start) / 2, 0, label, ha="center", va="center", color=color)
        ax.vlines(dates[1], -.36, .36, color=RUST, linestyles="--")
        for j, day in enumerate(dates):
            ax.text(day, .48 if j == 1 else -.55, day.isoformat(), ha=["left", "center", "right"][j])
    save(fig, 1)


def dynamics():
    weekly = read(H / "weekly_for_plot.csv")
    sh = read(H / "shanghai.csv")
    m = read(H / "merge_h1.csv")
    tail = read(HERE.parent / "h12/data/panel_H1_H2alpha_20220615_20221215_v2_merged_ok.csv")
    for i, (e, (title, when)) in enumerate(EVENTS.items()):
        d = sh if i == 0 else m
        dates = np.array([dt.date.fromisoformat(r["date"]) for r in d])
        serial = mdates.date2num(dates)
        post = dates >= dt.date.fromisoformat(when)
        f, axes = panels(3)
        g, weekly_axes = panels(3)
        for j, (key, label) in enumerate(LABELS.items()):
            ax, axw = axes[j], weekly_axes[j]
            if key == "hhi":
                values = col(d, "hhi_entity" if i == 0 else "hhi_entity_clean") * 10000
            else:
                values = col(sh if i == 0 else tail, "h2alpha_" + key) * 10000
            ax.plot(dates, values, color="#989fa3", lw=.95)
            ax.axvline(dt.date.fromisoformat(when), color=RUST, linestyle=":", lw=1)
            for mask, color, style in ((~post, BLUE, "-"), (post, RUST, "--")):
                x = serial[mask]
                ax.plot(dates[mask], np.polyval(np.polyfit(x, values[mask], 1), x), style, color=color)
            ax.xaxis.set_major_locator(mdates.MonthLocator())
            ax.xaxis.set_major_formatter(mdates.DateFormatter("%b %d"))
            ax.set_ylabel("Index × 10,000")
            rows = [r for r in weekly if r["event"] == e and r["outcome"] == key]
            if sorted(col(rows, "week")) != [w for w in range(-12, 13) if w != -1]:
                raise ValueError("Unexpected weekly specification")
            axw.axhline(0, color="#788894", lw=.8)
            for r in rows:
                w, y = int(r["week"]), float(r["estimate"])
                axw.errorbar(w, y, y - float(r["conf_low"]), fmt="o", color=BLUE if w < 0 else RUST,
                             markersize=4, capsize=2, lw=1)
            axw.set(xticks=[-12, -8, -4, -1, 0, 4, 8, 12], ylabel="Coefficient")
            for a in (ax, axw):
                a.set_title(f"{'ABC'[j]}. {label}")
        axes[-1].set_xlabel("Date")
        weekly_axes[-1].set_xlabel("Event week (reference week −1)")
        f.suptitle(f"{title}   /   Daily outcomes", fontsize=14)
        g.suptitle(f"{title}   /   Weekly estimates and 95% intervals", fontsize=14)
        save(f, 2 + i * 2)
        save(g, 3 + i * 2)


def forest(ax, rows, labels, title, color, baseline=False):
    y = np.arange(len(rows))
    point = col(rows, "estimate")
    if baseline:
        # In the published comparison the inputs were the four-decimal regression cells.
        point = np.round(point, 4)
        half = 1.96 * np.round(col(rows, "se"), 4)
    else:
        half = col(rows, "conf.high") - point
    ax.axvline(0, color="#86969f", ls="--", lw=.9)
    ax.errorbar(point, y, xerr=half, color=color, fmt="o", mfc="white", capsize=3, lw=1.3)
    ax.set(yticks=y, yticklabels=labels, xlabel="Coefficient")
    ax.set_ylim(len(y)-.5, -.5)
    ax.set_title(title)


def comparisons():
    slopes = [r for r in read(H / "coefficients.csv") if r["spec"] == "market" and r["lag"] == "7"
              and r["term"] == "post_trend" and r["outcome"] in LABELS]
    fig, axes = panels(1, 2, (10.2, 4.4))
    for ax, event, color in zip(axes, EVENTS, (BLUE, RUST)):
        rows = [r for r in slopes if r["event"] == event]
        forest(ax, rows, [LABELS[r["outcome"]] for r in rows], EVENTS[event][0], color, True)
    fig.suptitle("Post × Trend   /   Market controls, Newey–West lag 7")
    save(fig, 6)
    for k in [1, 2]:
        rows = read(H / f"h{k}_core_coefficients_for_plot.csv")
        fig, axes = panels(2, k, (8 if k == 1 else 12, 7))
        for i, ax in enumerate(axes.flat):
            term = ("post", "post_trend")[i % 2]
            block = [r for r in rows if r["term"] == term and
                     (k == 1 or r["spec"].startswith(("Shanghai", "Staking")[i // 2]))]
            labels = [r["spec"].replace("Staking", "Merge").replace("ctrls", "controls") for r in block]
            name = ("Level shift", "Slope shift")[i % 2]
            if k == 2:
                name = ("Shanghai" if i < 2 else "Merge") + "   /   " + name
            forest(ax, block, labels, name, BLUE if k == 1 else RUST)
        save(fig, f"A{k}")


def cutoff_plots():
    for i, file in enumerate(("h2_kgrid_3dates_v1.csv", "h2_kgrid_3dates_20220615_20221215_v1.csv")):
        data = read(DATA / file)
        np.testing.assert_allclose(col(data, "pareto_alpha") * col(data, "hill_xi"), 1, atol=1e-9)
        for j, (key, label) in enumerate((("pareto_alpha", "Pareto α"), ("hill_xi", "Hill ξ"))):
            fig, axes = panels(3)
            for a, (low, high, marks) in zip(axes, [(.1, 15, [.5, 1, 5, 10, 15]), (.1, 3, [.1, .5, 1]), (1, 15, [1, 5, 10, 15])]):
                for day, c, style in zip(sorted({r["date"] for r in data}), (BLUE, RUST, GREEN), ("-", "--", "-."), strict=True):
                    sub = sorted([r for r in data if r["date"] == day and low <= float(r["tail_pct"]) <= high],
                                 key=lambda r: float(r["tail_pct"]))
                    a.plot(col(sub, "tail_pct"), col(sub, key), style, color=c, lw=1.35, label=day)
                for x in marks:
                    a.axvline(x, color="#aeb8bf", ls=":", lw=.9)
                a.set(ylabel=label, xlabel="Tail cutoff (%)")
                a.set_title(f"{low}% to {high}%")
            axes[0].legend(ncol=3)
            save(fig, f"A{3 + i * 2 + j}")



def ks_statistics():
    """Pooled Shanghai pre-event histogram, including the entire boundary bin."""
    raw = sorted(read(DATA / "shanghai_pre_event_hist_20230112_20230411.csv"),
                 key=lambda r: int(r["bin_id"]), reverse=True)
    mid = col(raw, "log_balance_mid")
    count = col(raw, "bin_count").astype(np.int64)
    width = np.median(np.diff(np.unique(mid)))
    if count.sum() != int(raw[0]["total_n"]):
        raise ValueError("Pre-event histogram count mismatch")
    rows = []
    for p in CUTOFFS:
        end = 1 + np.searchsorted(count.cumsum(), np.ceil(count.sum() * p / 100))
        logx, n = mid[:end][::-1], count[:end][::-1]
        xmin = np.exp(logx[0] - width / 2)
        k = n.sum()
        alpha = k / np.sum(n * (logx - np.log(xmin)))
        fitted = 1 - (np.exp(logx) / xmin)**(-alpha)
        rows.append(dict(tail_pct=p, k=k, xmin=xmin, pareto_alpha=alpha,
                         ks_stat=np.max(np.abs(n.cumsum() / k - fitted))))
    save_csv("h2_pre_event_ks_by_cutoff.csv", rows)
    return rows


def cutoff_line(ax, rows, y, label, color=BLUE, band=None):
    pct = col(rows, "tail_pct")
    if list(pct) != CUTOFFS:
        raise ValueError("Unexpected cutoff grid")
    if band:
        ax.fill_between(pct, col(rows, band[0]), col(rows, band[1]), color=color, alpha=.12)
    ax.plot(pct, col(rows, y), "o-", ms=4, lw=1.35, color=color)
    for v in (5, 10):
        ax.axvline(v, color=RUST, ls=":", lw=1)
    ax.set(xticks=CUTOFFS, xlabel="Tail cutoff (%)", ylabel=label)


def tail_checks():
    stab = read(H / "h2_pre_event_stability_by_cutoff.csv")
    fig, axes = panels(2, size=(8, 7))
    cutoff_line(axes[0], stab, "mean_alpha", "Mean α × 10,000", BLUE, ("alpha_low", "alpha_high"))
    cutoff_line(axes[1], stab, "mean_xi", "Mean ξ", GREEN, ("xi_low", "xi_high"))
    fig.suptitle("Shanghai   /   Pre-event averages with 95% intervals")
    save(fig, "A7")
    fig, ax = panels(1, size=(8, 4.6))
    cutoff_line(ax, ks_statistics(), "ks_stat", "KS statistic")
    ax.set_title("Shanghai   /   Binned Pareto fit before the upgrade")
    save(fig, "A8")

    fig, axes = panels(2, size=(8, 7))
    rows = []
    for ax, (event, prefix) in zip(axes, [("Shanghai Upgrade", "shanghai"), ("The Merge / PoS transition", "staking")]):
        hist = read(DATA / (prefix + "_logccdf_hist_7d.csv"))
        for period, label, style, c in (("post_7d", "Post-event 7d", "--", RUST), ("pre_7d", "Pre-event 7d", "-", BLUE)):
            raw = sorted([r for r in hist if r["period"] == period], key=lambda r: int(r["bin_id"]))
            counts = col(raw, "bin_count")
            cumul = np.cumsum(counts[::-1])[::-1]
            np.testing.assert_array_equal(cumul, col(raw, "ccdf_count"))
            ccdf = cumul / counts.sum()
            np.testing.assert_allclose(ccdf, col(raw, "ccdf"), rtol=1e-12)
            mask = (ccdf > 0) & (ccdf <= .15)
            for r, v, use in zip(raw, ccdf, mask):
                if use:
                    rows.append(dict(r, period=label, ccdf=v, log_ccdf=np.log(v), event=event))
            ax.plot(col(raw, "log_balance_mid")[mask], np.log(ccdf[mask]), style, color=c, lw=1.3, label=label)
        ax.set_title(event)
        ax.set(xlabel="log ETH balance", ylabel="log CCDF")
        ax.legend()
    save_csv("h2_logccdf_tail_distribution_combined.csv", rows)
    save(fig, "A9")

    placebo = read(H / "h2_placebo_posttrend_distribution.csv")
    fig, axes = panels(2, size=(8, 7))
    for ax, s in zip(axes, ["Top 5%", "Top 10%"]):
        block = [r for r in placebo if r["series"] == s]
        if len(block) != 500 or len(set(col(block, "true_coef"))) != 1:
            raise ValueError("Invalid placebo draws")
        x = col(block, "fake_coef")
        width = np.ptp(x) / 34
        ax.hist(x, bins=np.linspace(x.min()-width/2, x.max()+width/2, 36), color="#dae7f1", edgecolor=BLUE)
        ax.axvline(float(block[0]["true_coef"]), color=RUST, label="Observed Shanghai break")
        ax.set_title(s)
        ax.set(xlabel="Placebo coefficient on Post × Trend", ylabel="Draws")
        ax.legend()
    save(fig, "A10")
    fig, ax = panels(1, size=(8, 4.6))
    ax.axhline(0, color="#7f8d94", lw=.8)
    cutoff_line(ax, read(H / "h2_sensitivity_posttrend_by_cutoff.csv"), "estimate",
                "Post × Trend", BLUE, ("conf.low", "conf.high"))
    ax.set_title("Shanghai   /   Sensitivity to the upper-tail cutoff")
    save(fig, "A11")


def verify():
    checks = []
    for ref in sorted(REF.glob("*.csv")):
        expected = read(ref)
        source = OUT if ref.name.startswith(("h2_logccdf", "h2_pre_event_ks")) else H
        actual = read(source / ref.name)
        if len(actual) != len(expected) or expected[0].keys() != actual[0].keys():
            raise ValueError(f"Shape mismatch in {ref.name}")
        for key in expected[0]:
            try:
                x, y = col(expected, key), col(actual, key)
            except ValueError:
                if any(a[key] != b[key] for a, b in zip(actual, expected)):
                    raise ValueError(f"Label mismatch in {ref.name} / {key}")
                continue
            np.testing.assert_allclose(y, x, rtol=1e-8, atol=1e-9, err_msg=f"{ref.name} / {key}")
            checks.append(dict(file=ref.name, field=key, rows=len(y), max_abs_diff=max(abs(x-y))))
    if len({r["file"] for r in checks}) != 7:
        raise ValueError("Missing plot references")
    save_csv("verification.csv", checks)
    print(f"Verified {sum(c['rows'] for c in checks):,} numeric entries in seven diagnostic series.")


if __name__ == "__main__":
    timeline()
    dynamics()
    comparisons()
    cutoff_plots()
    tail_checks()
    runpy.run_path(str(HERE / "index_diagram.py"))
    verify()

