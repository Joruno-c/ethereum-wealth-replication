"""Check retained query exports and assemble the two historical import files offline."""

import csv
import math
from datetime import date, timedelta
from decimal import Decimal
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
ARCHIVE = ROOT / "sources" / "bigquery" / "historical"
SOURCES = ROOT / "sources" / "data"
GRIDS = ROOT / "figures" / "data"
OUT = ROOT / "outputs" / "bigquery" / "historical"
WINDOWS = {
    "shanghai": ("2023-01-12", "2023-04-12", "2023-07-12"),
    "merge": ("2022-06-15", "2022-09-15", "2022-12-15"),
}
# Integer tenths of a percentage point, mapped to the suffix in the v2 export.
CUTS = {1: "01", 5: "05", 10: "1", 50: "5", 100: "10"}


def rows(path):
    with path.open(encoding="utf-8-sig", newline="") as f:
        for row in csv.DictReader(f):
            if None in row or any(not s for s in row.values()):
                raise ValueError(f"{path.name}: empty or malformed row")
            # Shanghai's complete HHI file uses YYYY/M/D. Keep its numeric text unchanged.
            row["date"] = date(*map(int, row["date"].replace("/", "-").split("-")))
            yield row


def daily(path, dates):
    result = {}
    for row in rows(path):
        day = row["date"]
        if day in result:
            raise ValueError(f"{path.name}: duplicate day {day}")
        result[day] = row
    if sorted(result) != dates:
        raise ValueError(f"{path.name}: missing or unexpected dates")
    return result


def check(event):
    start, anchor, end = map(date.fromisoformat, WINDOWS[event])
    dates = [start + timedelta(days=i) for i in range((end - start).days + 1)]
    span = f"{start:%Y%m%d}_{end:%Y%m%d}"
    sh = event == "shanghai"
    hhi = daily(ARCHIVE / f"hhi_daily_{span}_entity_clean_final.csv", dates)
    active = daily(ARCHIVE / (f"ctrl_active_addr_std_{span}.csv" if sh else
                             f"h1_placebo_modelready_{span}.csv"), dates)
    tails = daily(ARCHIVE / f"h2alpha_daily_entity_clean_{span}_v2.csv", dates)
    if sh:
        prelim = daily(ARCHIVE / f"hhi_entity_{span}.csv", dates)
        transactions = daily(ARCHIVE / f"ctrl_tx_count_std_{span}.csv", dates)
        flows = daily(ARCHIVE / f"ctrl_net_staking_flow_{span}.csv", dates)
    h_ref = daily(SOURCES / f"{event}_hhi.csv", dates)
    t_ref = daily(SOURCES / f"{event}_hill.csv", dates)
    audit = {}

    def compare(key, label, left, right, tolerance=0):
        error = abs(float(left) - float(right))
        if not math.isfinite(error) or error > tolerance:
            raise ValueError(f"{event} {key} {label}: {left} vs {right}, limit {tolerance}")
        item = audit.setdefault(label, dict(event=event, check=label, comparisons=0,
                                            different=0, max_abs_delta=0.0, tolerance=tolerance))
        item["comparisons"] += 1
        item["different"] += int(error > 0)
        item["max_abs_delta"] = max(error, item["max_abs_delta"])

    def tail_check(key, label, n, step, k, alpha, xi):
        # Integer arithmetic avoids roundoff at exact rank boundaries.
        if int(n) <= 0 or not (float(alpha) > 0 and float(xi) > 0):
            raise ValueError(f"{event} {key}: invalid tail population or estimator")
        compare(key, label + "_k", int(k), (int(n) * step + 999) // 1000)
        compare(key, label + "_reciprocal", float(alpha) * float(xi), 1, 1e-12)

    # Recreate the projections in SQL 23 and 24. Read the original CSV inputs
    # exclusively here. The normalized source series above are checks only.
    export = []
    for d in dates:
        h, a, t = hhi[d], active[d], tails[d]
        raw = h["hhi_raw" if sh else "hhi_entity_clean"]
        if not 0 < float(raw) <= 1 or int(h["n_entities"]) <= 0 or int(a["active_addr_cnt"]) <= 0:
            raise ValueError(f"{event} {d}: invalid HHI, population or activity count")
        compare(d, "clean_hhi_count", h["n_entities"], h_ref[d]["n_clean"])
        compare(d, "active_addresses", a["active_addr_cnt"], h_ref[d]["active_addr_cnt"])
        compare(d, "raw_hhi", raw, h_ref[d]["hhi"], 1e-9 if sh else 0)
        if sh:
            # The earlier 25/26 export supplied panel counts only. Its HHI is
            # kept here to audit scaling, never as the dependent variable.
            compare(d, "preliminary_count", prelim[d]["n_entities"], h_ref[d]["n_panel"])
            compare(d, "preliminary_hhi_scale", float(prelim[d]["hhi_entity"]) * 10000,
                    prelim[d]["hhi_entity_10000"], 1e-10)
            if int(transactions[d]["tx_count"]) <= 0:
                raise ValueError(f"Invalid successful transaction count on {d}")
            compare(d, "net_staking_flow", float(flows[d]["deposit_eth"]) -
                    float(flows[d]["withdrawal_eth"]), flows[d]["net_staking_flow"], 1e-9)
            compare(d, "scaled_hhi", h["hhi_10000_scale"], h_ref[d]["scaled_hhi"], 8e-6)
            compare(d, "csv_hhi_scaling", float(raw) * 10000, h["hhi_10000_scale"], 5.1e-6)
        else:
            # SQL 15 includes SQL 11's HHI columns and the controls from SQL 12-14.
            for key in ("n_entities", "total_entity_eth", "hhi_entity_clean"):
                compare(d, "merge_join_" + key, h[key], a[key])
            compare(d, "net_staking_flow", float(a["deposit_eth"]) - float(a["withdrawal_eth"]),
                    a["net_staking_flow"])
        for key in ("n_entities_positive", "hill_xi_top5pct", "hill_xi_top10pct"):
            compare(d, key, t[key], t_ref[d][key])
        for step, suffix in CUTS.items():
            tag = f"_top{suffix}pct"
            tail_check((d, step), "v2", t["n_entities_positive"], step, t["k" + tag],
                       t["pareto_alpha" + tag], t["hill_xi" + tag])
        export.append(dict(date=d.isoformat(), hhi_entity=raw, n_entities=h["n_entities"],
                           active_addr_cnt=a["active_addr_cnt"],
                           n_entities_positive=t["n_entities_positive"],
                           hill_xi_top5pct=t["hill_xi_top5pct"],
                           hill_xi_top10pct=t["hill_xi_top10pct"]))

    # SQL 19 and 22 cover each tenth of a percent from 0.1% through 15%.
    grid = GRIDS / ("h2_kgrid_3dates_v1.csv" if sh else f"h2_kgrid_3dates_{span}_v1.csv")
    expected = {(d, step) for d in (anchor - timedelta(days=1), anchor, end)
                for step in range(1, 151)}
    for row in rows(grid):
        d = row["date"]
        tenths = Decimal(row["tail_pct"]) * 10
        step = int(tenths)
        key = d, step
        if step != tenths or key not in expected:
            raise ValueError(f"{grid.name}: duplicate or unexpected date/cutoff {key}")
        expected.remove(key)
        tail_check(key, "grid", row["n_entities"], step, row["k"], row["pareto_alpha"],
                   row["hill_xi"])
        compare(key, "grid_population", row["n_entities"], tails[d]["n_entities_positive"])
        compare(key, "grid_max_balance", row["xmax"], tails[d]["max_entity_balance_eth"])
        if step in CUTS:
            for field in ("k", "xmin", "pareto_alpha", "hill_xi"):
                compare(key, "grid_v2_" + field, row[field], tails[d][f"{field}_top{CUTS[step]}pct"],
                        1e-11 if field in ("pareto_alpha", "hill_xi") else 0)
    if expected:
        raise ValueError(f"{grid.name}: {len(expected)} missing grid points")
    return export, list(audit.values())


def write(name, data):
    with (OUT / name).open("w", encoding="utf-8", newline="") as f:
        writer = csv.DictWriter(f, fieldnames=list(data[0]), lineterminator="\n")
        writer.writeheader()
        writer.writerows(data)


def main():
    checked = {event: check(event) for event in WINDOWS}
    OUT.mkdir(parents=True, exist_ok=True)
    summary = []
    for event, (daily_rows, stats) in checked.items():
        write(f"{event}.csv", daily_rows)
        summary.extend(stats)
    write("export_checks.csv", summary)
    counts = {label: sum(r["comparisons"] for r in summary if r["check"] == label)
              for label in ("raw_hhi", "v2_k", "grid_k", "grid_v2_k")}
    print(f"Historical CSVs: {counts['raw_hhi']} days, {counts['v2_k']} daily tails, "
          f"{counts['grid_k']} grid points, {counts['grid_v2_k']} common date/cutoff pairs.")
    print(f"{sum(r['comparisons'] for r in summary)} numerical checks passed. "
          "See outputs/bigquery/historical/export_checks.csv.")


if __name__ == "__main__":
    main()
