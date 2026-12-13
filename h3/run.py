"""Recreate and verify the country-year tables. Run from the repository root."""
import csv
import os
import re
from collections import Counter

# Avoid parallel overhead on many small regressions.
os.environ["OPENBLAS_NUM_THREADS"] = "1"
os.environ["MKL_NUM_THREADS"] = "1"

import numpy as np
from scipy.special import stdtr

from prepare import BASE, INPUT, panel, write

NAMES = INPUT.copy()
NAMES[4] = "lngdp"
LABEL = ["Wealth Gini", "Crypto adoption score", "Financial institutions index, lagged",
         "Financial markets index, lagged", "Log GDP per capita", "Inflation, lagged",
         "Trade openness, lagged", "Unemployment, lagged", "Urbanization, lagged",
         "Compulsory education years, lagged", "Constant"]
MODELS = ["(1) FE only", "(2) + FD controls", "(3) + Macro controls"]
END = [2, 4, 10]  # number of variables including the dependent variable


def stars(p):
    return "***" if p < .01 else "**" if p < .05 else "*" if p < .10 else ""


def dummies(groups, years):
    # Drop the alphabetically first country and earliest year as in Stata.
    return np.column_stack([np.ones(len(groups)), np.eye(groups.max() + 1)[groups, 1:],
                            np.eye(years.max() + 1)[years, 1:]])


def regress(data, country, year):
    y, x = data[:, 0], data[:, 1:]
    _, groups = np.unique(country, return_inverse=True)
    _, times = np.unique(year, return_inverse=True)
    design = np.column_stack((x, dummies(groups, times)))
    n, k = design.shape
    g = groups.max() + 1
    # Invert the triangular factor, avoiding normal equations.
    q, r = np.linalg.qr(design)
    left_inv = np.linalg.solve(r, q.T)[:data.shape[1]]
    beta = np.linalg.solve(r, q.T @ y)
    resid = y - design @ beta
    r2 = 1 - np.sum(resid**2) / np.sum((y - y.mean())**2)
    influence = np.zeros((g, left_inv.shape[0]))
    np.add.at(influence, groups, left_inv.T * resid[:, None])
    # Stata regress, vce(cluster country_id). Country and year dummies count in k.
    se = np.sqrt((influence**2).sum(axis=0) * (g / (g-1)) * ((n-1) / (n-k)))
    b = beta[:len(se)]
    p = 2 * stdtr(g-1, -np.abs(b / se))
    return dict(b=b, se=se, p=p, obs=n, countries=g, r2=r2)


def coverage(country, year, data, samples):
    rows = [["Model", "Years", "Countries", "Observations", "Full coverage countries",
             "Min years", "Median years", "Panel type", "Missing among previous sample"]]
    for j, keep in enumerate(samples):
        counts = np.array(list(Counter(country[keep]).values()))
        yrs = np.unique(year[keep])
        losses = []
        if j:
            for col in range(END[j-1], END[j]):
                name = {2: "FI", 3: "FM"}.get(col, NAMES[col])
                n = np.isnan(data[samples[j-1], col]).sum()
                losses.append(f"{name}={n}")
        rows.append([MODELS[j], f"{yrs.min()}-{yrs.max()}", len(counts), keep.sum(),
                     (counts == len(yrs)).sum(), counts.min(), np.median(counts),
                     "Balanced" if counts.min() == len(yrs) else "Unbalanced", "; ".join(losses)])
    return rows


def diagnostics(data, country, year):
    # Stata imported the descriptive sample as floats and generated lngdp as float.
    x = data.astype(np.float32).astype(float)
    desc = [["Variable", "N", "Mean", "SD", "Min", "P25", "Median", "P75", "Max"]]
    for label, series in zip(NAMES, x.T):
        quantiles = np.quantile(series, [0, .25, .50, .75, 1], method="averaged_inverted_cdf")
        values = [series.mean(), series.std(ddof=1), *quantiles]
        desc.append([label, len(series), *[f"{v:.3f}" for v in values]])
    corr = np.corrcoef(data.T)
    df = len(data) - 2
    a14 = [["Variable", *[f"({i+1})" for i in range(len(corr))]]]
    for i, row in enumerate(corr):
        values = []
        for r in row[:i]:
            p = 2 * stdtr(df, -abs(r) * np.sqrt(df / (1-r**2)))
            values.append(f"{r:.3f}" + stars(p))
        a14.append([f"({i+1}) {LABEL[i]}", *values, "1.000", *([""] * (len(row)-i-1))])
    fixed = dummies(np.unique(country, return_inverse=True)[1], np.unique(year, return_inverse=True)[1])
    regressors = data[:, 1:]
    resid = regressors - fixed @ np.linalg.lstsq(fixed, regressors, rcond=None)[0]
    vifs = np.diag(np.linalg.inv(np.corrcoef(resid.T)))
    a15 = [["Variable", "VIF", "Tolerance"]]
    a15.extend([name, f"{v:.3f}", f"{1/v:.3f}"] for name, v in zip(LABEL[1:], vifs))
    return desc, a14, a15


def baseline_table(est):
    table = [["Variable", *MODELS]]
    for idx, label in enumerate(LABEL[1:], start=1):
        row = [label]
        for j, model in enumerate(est):
            if idx >= END[j] and label != "Constant":
                row.append("")
                continue
            m = idx-1 if label != "Constant" else -1
            b, se, p = (model[v][m] for v in ("b", "se", "p"))
            if idx in (5, 6):
                row.append(f"{b:.2e}{stars(p)} ({se:.2e})")
            else:
                digits = 5 if idx <= 4 else 6 if idx < 10 else 3
                row.append(f"{b:.{digits}f}{stars(p)} ({se:.6f})")
        table.append(row)
    table.extend([["Country fixed effects", "Yes", "Yes", "Yes"],
                  ["Year fixed effects", "Yes", "Yes", "Yes"],
                  ["Observations", *[model["obs"] for model in est]],
                  ["R-squared", *[f"{model['r2']:.3f}" for model in est]]])
    return table


def compare_stata(results):
    checks = []
    for test, archive, variable in [("Baseline", "baseline", "variable"),
                                    ("Robustness", "robustness", "keyvar")]:
        path = BASE / "checks" / f"H3_{archive}_results_long.csv"
        with path.open(encoding="utf-8-sig", newline="") as f:
            for row in csv.DictReader(f):
                key = row.get("test", test), row["model"], row[variable]
                actual = results[key]
                for field, value in zip(["b", "se", "p", "obs", "countries", "r2"], actual):
                    expected = float(row[field])
                    if not np.isclose(value, expected, rtol=1e-6, atol=1e-11):
                        raise ValueError(f"{key} {field} differs from Stata: {value} vs {expected}")
                    checks.append([*key, field, value, expected, abs(value-expected)])
    write("check_stata", [["test", "model", "term", "field", "calculated", "stata", "abs_error"], *checks])
    if len(checks) != 114:
        raise ValueError("Incomplete Stata checks")


def compare_report(tables):
    mismatches = []
    for tag, rows in tables.items():
        name = "table_" + tag
        write(name, rows)
        with (BASE.parent / "reference" / (name + ".csv")).open(encoding="utf-8-sig", newline="") as f:
            ref = list(csv.reader(f))
        if tag == "A8":
            # Omit the prose descriptions and isolate the missing-value counts.
            ref = [[r[0], *r[2:-1], "; ".join(re.findall(r"\w+=\d+", r[-1]))] for r in ref]
        for i, (row, expected) in enumerate(zip(rows[1:], ref[1:], strict=True), start=1):
            for j, (value, printed) in enumerate(zip(row, expected, strict=True)):
                if " ".join(str(value).split()) != " ".join(printed.split()):
                    mismatches.append([tag, i, j, value, printed])
    write("report_differences", [["table", "row", "column", "calculated", "printed"], *mismatches])
    expected_differences = [
        ["4", 6, 8, "21922.762", "21922.760"],
        ["5", 14, 1, "0.994", "0.995"],
    ]
    if expected_differences != mismatches:
        raise ValueError(f"Unexpected report comparison. See report_differences.csv: {mismatches}")
    print("H3 report checks passed with two documented differences (see h3/README.md).")


def main():
    rows = panel()
    country = np.array([r[0] for r in rows])
    year = np.array([r[1] for r in rows])
    data = np.array([[float(v) if v != "" else np.nan for v in r[2:]] for r in rows])
    data[:, 4] = np.log(data[:, 4]).astype(np.float32)  # Stata gen lngdp
    previous = {(c, y+1): score for c, y, score in zip(country, year, data[:, 1])}
    lag = data.copy()
    lag[:, 1] = np.array([previous.get((c, y), np.nan) for c, y in zip(country, year)], dtype=np.float32)
    samples = [np.isfinite(data[:, :k]).all(axis=1) for k in END]
    full = samples[-1]
    a8 = coverage(country, year, data, samples)
    desc, a14, a15 = diagnostics(data[full], country[full], year[full])
    a9 = [["Robustness check", "Model", "Key variable", "Coefficient (SE)", "p-value",
           "Observations", "Countries", "R-squared", "Sample rule"]]
    base, results = [], {}
    for test, matrix in [("Baseline", data), ("Common sample", data), ("Lagged CA", lag)]:
        for label, end in zip(MODELS, END):
            keep = full if test == "Common sample" else np.isfinite(matrix[:, :end]).all(axis=1)
            est = regress(matrix[keep, :end], country[keep], year[keep])
            key = "ca_score_l1" if test == "Lagged CA" else "ca_score"
            for j, name in enumerate([key, *NAMES[2:end], "_cons"]):
                results[test, label, name] = [est[v][j] for v in ("b", "se", "p")] + [
                    est[v] for v in ("obs", "countries", "r2")]
            if test == "Baseline":
                base.append(est)
            else:
                b, se, p, obs, countries, r2 = results[test, label, key]
                rule = "Full-model common sample" if test == "Common sample" else "Model-specific lagged-CA sample"
                a9.append([test, label, key, f"{b:.5f}{stars(p)} ({se:.5f})", f"{p:.3f}",
                           obs, countries, f"{r2:.3f}", rule])
    write("estimates", [["test", "model", "term", "b", "se", "p", "obs", "countries", "r2"],
                        *[[*k, *v] for k, v in results.items()]])
    iqr = np.diff(np.quantile(data[full, 1], [.25, .75]))[0]
    b = base[-1]["b"][0]
    write("magnitude", [["adoption_iqr", "coefficient", "gini_change", "percentage_points"],
                        [iqr, b, iqr*b, iqr*b*100]])
    compare_report({"4": desc, "5": baseline_table(base), "A8": a8, "A9": a9, "A14": a14, "A15": a15})
    compare_stata(results)
    print("H3 panel:", len(rows), "rows. Baseline sample sizes:", [m["obs"] for m in base])


if __name__ == "__main__":
    main()
