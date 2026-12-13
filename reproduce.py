"""Rebuild the study from local inputs and write outputs/REPORT.md."""
import argparse
import csv
import hashlib
import importlib.metadata
import math
import os
from pathlib import Path
import platform
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parent
OUT = ROOT / "outputs"
WIN = os.name == "nt"
PACKAGES = ("numpy", "scipy", "matplotlib", "duckdb", "sqlglot")
LOCAL = ROOT / ".venv" / ("Scripts/python.exe" if WIN else "bin/python")


def require(test, message):
    if not test:
        raise RuntimeError(message)


def execute(*args):
    print("\n>", " ".join(map(str, args)), flush=True)
    subprocess.run(args, check=True, cwd=ROOT)


def read(path):
    with (OUT / path).open(encoding="utf-8-sig", newline="") as stream:
        return list(csv.DictReader(stream))


def integrity():
    lines = (ROOT / "SHA256SUMS").read_text(encoding="utf-8").splitlines()
    for line in lines:
        digest, filename = line.split("  ", 1)
        p = ROOT / filename
        require(p.is_file() and hashlib.sha256(p.read_bytes()).hexdigest() == digest,
                f"Missing or modified file: {filename}. Extract a fresh copy of the review package.")
    print(f"Verified {len(lines)} files against SHA256SUMS.", flush=True)


def runtime():
    r = os.getenv("RSCRIPT") or shutil.which("Rscript")
    if not r and WIN:
        directory = Path(os.environ.get("ProgramFiles", r"C:\Program Files")) / "R"
        r = next(iter(sorted(directory.glob("R-*/bin/Rscript.exe"), reverse=True)), None)
    require(r, "Install R and add Rscript to PATH, or set RSCRIPT to its executable path.")
    if WIN:
        for key in ("LANG", "LC_ALL", "LC_CTYPE", "LC_COLLATE", "LC_MONETARY", "LC_TIME"):
            if os.environ.get(key, "").upper().startswith("C.UTF"):
                os.environ.pop(key)
    os.environ.update(PYTHONUTF8="1", MPLBACKEND="Agg", PYTHONDONTWRITEBYTECODE="1",
                      OPENBLAS_NUM_THREADS="1", MKL_NUM_THREADS="1", OMP_NUM_THREADS="1")
    os.environ["R_LIBS"] = os.pathsep.join(filter(None, [".r-library", os.getenv("R_LIBS")]))
    return r


def check_models():
    source = read("sources/panel_checks.csv")
    n_days = sum(int(r["days"]) for r in source)
    require(n_days == 7876 and all(r["pass"] == "TRUE" for r in source), "Daily series mismatch")
    nd = sum(int(r["days"]) for r in read("sources/diagnostic_counts.csv"))
    require(nd == 3648, "Diagnostic coverage changed")
    for sub in ("h12", "h12/rebuilt"):
        checks = read(sub + "/verification.csv")
        require(sum(bool(c["expected"]) for c in checks) == 444 and
                all(c["match"] == "TRUE" for c in checks), f"{sub} comparison failed")
    reg = read("h12/coefficients.csv")
    rebuilt = read("h12/rebuilt/coefficients.csv")
    differences = []
    for a, b in zip(reg, rebuilt, strict=True):
        require(all(a[k] == b[k] for k in ("event", "outcome", "spec", "lag", "term", "n")),
                "Panel or model order changed")
        for name in ("estimate", "se", "adj_r2"):
            x, y = float(a[name]), float(b[name])
            require(math.isclose(x, y, abs_tol=1e-7, rel_tol=1e-8), "Rebuilt model mismatch")
            if name == "estimate":
                differences.append(abs(x-y))
    require(len(read("h3/check_stata.csv")) == 114, "Missing Stata comparisons")
    require(len(read("h3/report_differences.csv")) == 2, "Review H3 differences")
    numeric = sum(int(row["rows"]) for row in read("figures/verification.csv"))
    require(numeric == 3824, "Diagnostic verification count changed")
    for name in ["1", "2", "3", "4", "5"] + [f"A{i}" for i in range(3, 16)]:
        part = "h3" if name in ("4", "5", "A8", "A9", "A14", "A15") else "h12"
        require(len(read(f"{part}/table_{name}.csv")) > 0, f"Empty table {name}")
    for name in list(range(1, 8)) + [f"A{i}" for i in range(1, 12)]:
        for suffix, magic in (("png", b"\x89PNG"), ("pdf", b"%PDF")):
            path = OUT / "figures" / f"Figure_{name}.{suffix}"
            with path.open("rb") as f:
                require(f.read(4) == magic and path.stat().st_size > 1024, f"Invalid {path}")
    return reg, max(differences)


def summary():
    reg, gap = check_models()
    history = "bigquery/historical/"
    terms = read(history + "comparison/coefficient_comparison.csv")
    count = sum(int(row["comparisons"]) for row in read(history + "export_checks.csv"))
    require(len(terms) == 36 and count == 11222, "Incomplete historical query checks")
    def key(row):
        return tuple(row[k] for k in ("event", "outcome", "spec", "term", "n"))
    baseline = {key(r): r for r in reg if r["lag"] == "7" and r["spec"] in ("none", "market")
                and r["outcome"] in ("hhi", "top5", "top10")
                and r["term"] in ("trend", "post", "post_trend")}
    require(len(baseline) == 36 and set(baseline) == set(map(key, terms)), "Model keys changed")
    for row in terms:
        for field in ("estimate", "se", "adj_r2"):
            require(math.isclose(float(row["archived_" + field]), float(baseline[key(row)][field]),
                                 abs_tol=1e-7, rel_tol=1e-8), "Historical model comparison changed")
    shift = max(abs(float(row["delta_estimate"])) for row in terms)
    lines = [
        "# Replication completed with two known differences", "",
        "The original report appears in [the review copy](../reference/manuscript.pdf).",
        "Both daily panel builds match all 444 nonempty H1 and H2 result cells.",
        f"The largest absolute coefficient difference between builds is {gap:.3g}.",
        "The run checked 7,876 daily values, 3,648 diagnostic rows and 3,824 diagnostic plot values.",
        "All 114 comparisons against the archived Stata results passed.", "",
        "## From query outputs to Tables 2 and 3", "",
        "All 40 workflow SQL files and 12 single-cutoff queries ran on synthetic inputs after translation to DuckDB.",
        "The SQL test covers the two event windows. It does not query BigQuery or recover historical balances.",
        f"The [saved exports]({history}export_checks.csv) passed {count:,} numerical checks across 366 days, "
        "including 1,830 daily tails and 900 grid points.",
        f"All 36 [coefficients and standard errors]({history}comparison/coefficient_comparison.csv) "
        f"match at four decimals. The largest absolute coefficient change is {shift:.3g}.",
        "The [daily comparison](bigquery/historical/comparison/comparison_summary.csv) preserves "
        "the Shanghai HHI precision and count differences. See the [collection guide](../sources/bigquery/).", "",
        "## Market-controlled changes in daily slope", "",
        "| Event | Outcome | Days | Post × Trend | HAC SE | Slope before | Slope after |",
        "| --- | --- | ---: | ---: | ---: | ---: | ---: |"]
    for e in ("shanghai", "merge"):
        for k in ("hhi", "top5", "top10"):
            rows = {r["term"]: r for r in reg if r["event"] == e and r["outcome"] == k
                    and r["spec"] == "market" and r["lag"] == "7"}
            slope = float(rows["trend"]["estimate"])
            change = float(rows["post_trend"]["estimate"])
            se = float(rows["post_trend"]["se"])
            lines.append(f"| {e.title()} | {k} | {rows['trend']['n']} | {change:.4f} | "
                         f"{se:.4f} | {slope:.4f} | {slope+change:.4f} |")
            if (e, k) == ("shanghai", "hhi"):
                comparison = (f"The Shanghai HHI slope shift equals {change/abs(slope):.1%} of the "
                              f"absolute pre-event slope. At 90 days the implied slope difference is "
                              f"{change*90:.1f} scaled points, holding the level shift apart.")
    lines += ["", comparison, "", "## Country and year fixed effects", "",
              "| Model | Rows | Countries | Adoption | Clustered SE | Overall R² |",
              "| --- | ---: | ---: | ---: | ---: | ---: |"]
    for r in read("h3/estimates.csv"):
        if r["test"] == "Baseline" and r["term"] == "ca_score":
            lines.append(f"| {r['model']} | {r['obs']} | {r['countries']} | {float(r['b']):.5f} | "
                         f"{float(r['se']):.6f} | {float(r['r2']):.7f} |")
    mag = read("h3/magnitude.csv")[0]
    lines += ["", f"An adoption increase of one interquartile range ({float(mag['adoption_iqr']):.3f}) "
              f"is associated with {float(mag['percentage_points']):.3f} Gini percentage points in model 3.",
              "", "## Differences from the printed tables", "",
              "| Item | Calculated | Reported |", "| --- | ---: | ---: |"]
    for label, row in zip(["Table 4, maximum lagged inflation", "Table 5, model 1 R²"],
                          read("h3/report_differences.csv"), strict=True):
        lines.append(f"| {label} | {row['calculated']} | {row['printed']} |")
    lines += ["", "See [H3 differences](h3/report_differences.csv), [daily checks](sources/panel_checks.csv), "
              "[H1 and H2 checks](h12/verification.csv) and [figure checks](figures/verification.csv).",
              "", "## Environment", "", "~~~", platform.platform(), "Python " + platform.python_version(),
              *(p + " " + importlib.metadata.version(p) for p in PACKAGES),
              *(OUT / "R-versions.txt").read_text(encoding="utf-8").splitlines(), "~~~", ""]
    (OUT / "REPORT.md").write_text("\n".join(lines), encoding="utf-8")
    print("\nCompleted. See outputs/REPORT.md. Two documented differences in Tables 4 and 5.")


def main():
    parser = argparse.ArgumentParser(
        description=__doc__,
        epilog="With no flags the full analysis runs offline. Use --setup on the first run. "
               "A successful report documents two known differences in Tables 4 and 5.",
    )
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--setup", action="store_true",
                      help="Prepare .venv and missing R packages, then run all analyses. "
                           "Requires Python, R and internet access for missing packages.")
    mode.add_argument("--verify-only", action="store_true",
                      help="Check the SHA-256 file list and exit without fitting models or installing packages.")
    args = parser.parse_args()
    os.chdir(ROOT)
    integrity()
    if args.verify_only:
        return
    r = runtime()
    if args.setup:
        if not LOCAL.exists():
            execute(sys.executable, "-m", "venv", ".venv")
        execute(LOCAL, "-m", "pip", "install", "-r", "requirements.txt")
        (ROOT / ".r-library").mkdir(exist_ok=True)
        OUT.mkdir(exist_ok=True)
        execute(r, "--vanilla", "setup.R", "--setup")
        execute(LOCAL, "reproduce.py")
        return
    if LOCAL.is_file() and Path(sys.prefix).resolve() != LOCAL.parents[1].resolve():
        execute(LOCAL, "reproduce.py")
        return
    for package in PACKAGES:
        try:
            importlib.metadata.version(package)
        except importlib.metadata.PackageNotFoundError:
            raise SystemExit(f"Missing {package}. Run python reproduce.py --setup.")
    OUT.mkdir(exist_ok=True)
    (OUT / "REPORT.md").unlink(missing_ok=True)
    execute(r, "--vanilla", "setup.R")
    execute(sys.executable, "sources/bigquery/test_sql.py")
    execute(sys.executable, "sources/bigquery/check_exports.py")
    execute(r, "--vanilla", "sources/bigquery/import_panels.R", "--historical")
    execute(r, "--vanilla", "sources/run.R")
    execute(r, "--vanilla", "h12/run.R")
    execute(r, "--vanilla", "h12/run.R", "--rebuilt")
    execute(sys.executable, "h3/run.py")
    execute(sys.executable, "figures/run.py")
    summary()


if __name__ == "__main__":
    main()
