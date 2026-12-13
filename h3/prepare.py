"""Build the H3 panel from harmonized indicator extracts, before model selection."""
from collections import defaultdict
import csv
from pathlib import Path

import numpy as np

BASE = Path(__file__).resolve().parent
OUT = BASE.parent / "outputs" / "h3"
MACRO = ["gdp_per_capita", "inflation_rate", "trade_gdp_ratio", "unemployment_rate",
         "urbanization_rate", "compulsory_edu_years"]
ID = ["iso3", "year"]
INPUT = ["wealth_gini", "ca_score", "fi_star_l1", "fm_star_l1", *[s + "_l1" for s in MACRO]]


def write(name, rows):
    OUT.mkdir(parents=True, exist_ok=True)
    with (OUT / (name + ".csv")).open("w", encoding="utf-8", newline="") as f:
        csv.writer(f, lineterminator="\n").writerows(rows)


def read(name):
    with (BASE / "data" / (name + ".csv")).open(encoding="utf-8-sig", newline="") as f:
        data = {}
        for row in csv.DictReader(f):
            key = row.pop("iso3"), int(row.pop("year"))
            if key in data or len(key[0]) != 3:
                raise ValueError(f"Invalid or duplicate {name} key {key}")
            data[key] = row
    return data


def aggregate(name, names, scores, weights):
    """Fit PC1 on complete rows. Square loadings and apply to zero-filled rows."""
    if scores.shape[1] == 1:
        weights.append([name, names[0], 1, len(scores)])
        return scores[:, 0]
    complete = scores[np.isfinite(scores).all(axis=1)]
    z = (complete - complete.mean(axis=0)) / complete.std(axis=0)
    loadings = np.linalg.eigh(z.T @ z)[1][:, -1] ** 2
    w = loadings / loadings.sum()
    weights.extend([name, label, val, len(complete)] for label, val in zip(names, w))
    raw = np.nan_to_num(scores) @ w
    return (raw - raw.min()) / np.ptp(raw)


def subindex(block, weights, cuts):
    records = read(block)
    keys = sorted(records)
    if block == "FID":
        for row in records.values():
            row["pension"] = row.pop("pension_annual") or row["pension_q4"]
            del row["pension_q4"]
    if block == "FIE":
        for key, row in records.items():
            margin, assets = row.pop("interest_margin"), row.pop("average_total_assets")
            nim = 100 * float(margin) / float(assets) if margin and assets and float(assets) else ""
            records[key] = {"nim": nim, **row}
    names = list(records[keys[0]])
    columns = []
    for indicator in names:
        last = {}
        values = []
        for iso, year in keys:
            x = records[iso, year][indicator]
            if x:
                last[iso] = float(x)
            values.append(last.get(iso, np.nan))
        values = np.array(values)
        if block in ("FIA", "FID"):
            values = np.nan_to_num(values)
        lo, hi = np.nanquantile(values, [0.05, 0.95])
        cuts.append([block, indicator, lo, hi])
        score = (values.clip(lo, hi) - lo) / (hi - lo)
        if indicator in ("nim", "spread"):
            score = 1 - score
        columns.append(np.nan_to_num(score))
    result = aggregate(block, names, np.column_stack(columns), weights)
    # Reproduce the precision of the two market-index CSVs consumed by FM.py.
    if block in ("FMD", "FME"):
        result = [float(format(x, ".2e" if x < 1e-4 else ".9f")) for x in result]
    return dict(zip(keys, result))


def financial_indices():
    weights = [["index", "component", "weight", "fit_n"]]
    cuts = [["block", "indicator", "p05", "p95"]]
    indices = []
    for name, blocks in [("FI", ["FIA", "FID", "FIE"]), ("FM", ["FMD", "FME"])]:
        parts = [subindex(b, weights, cuts) for b in blocks]
        keys = sorted(set().union(*parts))
        scores = np.array([[p.get(k, np.nan) for p in parts] for k in keys])
        result = aggregate(name, blocks, scores, weights)
        indices.append(dict(zip(keys, result)))
        write(name, [[*ID, name, *blocks], *[[*key, val, *np.nan_to_num(row)]
               for key, val, row in zip(keys, result, scores)]])
    write("pca_weights", weights)
    write("winsorization", cuts)
    return indices


def adoption():
    ranks = defaultdict(dict)
    for (iso, year), row in read("ranks").items():
        ranks[year][iso] = row["overall_rank_text"]
    result = {}
    audit = [[*ID, "rank", "ranked_countries", "ca_score"]]
    for year, group in sorted(ranks.items()):
        n = len(group)
        max_rank = max(float(r) for r in group.values() if r != "Among lowest")
        for iso, raw in group.items():
            rank = (max_rank + 1 + n) / 2 if raw == "Among lowest" else float(raw)
            # Match the nine decimal places in the archived adoption file.
            score = round(min(1, max(0, 1 - (rank - 1) / (n - 1))), 9)
            result[iso, year] = score
            audit.append([iso, year, rank, n, score])
    write("adoption", audit)
    return result


def panel():
    fi, fm = financial_indices()
    ca = adoption()
    gini = read("wealth")
    macro = read("macro")
    rows = []
    for iso, year in sorted(gini.keys() & ca.keys()):
        previous = iso, year - 1
        m = macro.get(previous, {})
        row = [iso, year, float(gini[iso, year]["wealth_gini"]), ca[iso, year],
               fi.get(previous, ""), fm.get(previous, ""), *[m.get(v, "") for v in MACRO]]
        rows.append(row)
    write("h3_lagged", [[*ID, *INPUT], *rows])
    return rows
