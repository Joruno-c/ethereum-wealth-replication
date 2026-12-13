"""Print the local SQL plan or process one explicitly selected BigQuery step."""
import argparse
import csv
import io
from pathlib import Path
import re
import shutil
import subprocess
import sys

from cutoffs import CUTS, shanghai, single_cutoffs

HERE = Path(__file__).resolve().parent
SQL = HERE.parent / "sql"
OUT = HERE.parents[1] / "outputs" / "bigquery"
# 07 depends on 09 and 10. The core panels do not require 07, 13–15, 18–19, 22 or 25–28.
ORDER = [1, 2, 3, 4, 5, 6, 16, 17, 23, 8, 9, 10, 11, 12, 20, 21, 24,
         7, 13, 14, 15, 18, 19, 22, 25, 26, 27, 28]
EXPORTS = {"23": ("shanghai", 182), "24": ("merge", 184)}
COLUMNS = ["date", "hhi_entity", "n_entities", "active_addr_cnt",
           "n_entities_positive", "hill_xi_top5pct", "hill_xi_top10pct"]


def queries():
    """Resolve dependencies from the actual SQL. Reject untracked input or output tables."""
    with (HERE / "table_inventory.csv").open(encoding="utf-8", newline="") as f:
        tables = {row["step"]: row["table_name"] for row in csv.DictReader(f)}
    generated = {tables["00"]: "00"}
    paths = [path for directory in ("archive", "recovered", "exports")
             for path in (SQL / directory).glob("[0-9][0-9]_*.sql")]
    index = {int(path.name[:2]): path for path in paths}
    if len(paths) != len(ORDER) or set(index) != set(ORDER):
        raise ValueError("Expected exactly one query per numbered step")
    files = [(f"{n:02d}", index[n]) for n in ORDER]
    files.extend((p.stem, p) for p in sorted((SQL / "diagnostics").glob("*.sql")))
    for key, path in files:
        sql = path.read_text(encoding="utf-8-sig").strip()
        body = re.sub(r"(?m)^\s*--[^\n]*", "", sql).strip()
        if ";" in body.rstrip(";") or not re.match(r"(?:CREATE TABLE|WITH|SELECT)\s", body):
            raise ValueError(f"Expected a single query in {path.name}")
        local = set(re.findall(r"`eth_work\.(\w+)`", body))
        target = tables.get(key)
        if target:
            if not body.startswith(f"CREATE TABLE `eth_work.{target}`") or target in generated:
                raise ValueError(f"Unexpected destination in {path.name}")
            local.remove(target)
        elif body.startswith("CREATE"):
            raise ValueError(f"Expected a read-only export in {path.name}")
        needs = sorted(generated[table] for table in local)
        if target:
            generated[target] = key
        if key.startswith("h2_daily_cutoff_grid_"):
            if shanghai(CUTS) != sql.removesuffix(";"):
                raise ValueError("Grid generator differs from the archived SQL")
        yield key, path, needs, sql
    for key, sql in single_cutoffs():
        yield key, None, ["06"], sql


def run_step(key, sql, args):
    """Use bq standard input so long SQL and quoted identifiers survive all shells."""
    bq = shutil.which("bq")
    if not bq:
        raise SystemExit("Install the BigQuery CLI (bq) for cloud modes.")
    cmd = [bq, "--project_id=" + args.project, "--location=US"]
    export = key in EXPORTS or not key.isdigit()
    if args.execute and export:
        name, expected = EXPORTS.get(key, (key, None))
        destination = OUT / "exports" / (name + ".csv")
        if destination.exists():
            raise SystemExit(f"Move the previous export first: {destination}")
        cmd.extend(["--quiet", "--format=csv"])
    cmd.extend(["query", "--use_legacy_sql=false"])
    if args.dry_run:
        cmd.append("--dry_run")
    else:
        cmd.append(f"--maximum_bytes_billed={args.max_bytes}")
        if export:
            cmd.append("--max_rows=10000")
    capture = args.execute and export
    result = subprocess.run(cmd, input=sql.encode("utf-8"),
                            stdout=subprocess.PIPE if capture else None)
    if result.returncode:
        if capture:
            sys.stderr.buffer.write(result.stdout)
        raise SystemExit(result.returncode)
    if capture:
        rows = list(csv.reader(io.StringIO(result.stdout.decode("utf-8-sig"))))
        if len(rows) < 2 or len(rows) >= 10001 or any(len(r) != len(rows[0]) for r in rows):
            raise ValueError("Empty, malformed or possibly truncated bq output")
        if expected and (len(rows) != expected + 1 or rows[0] != COLUMNS):
            raise ValueError("Unexpected daily export shape. Inspect the source tables.")
        destination.parent.mkdir(parents=True, exist_ok=True)
        with destination.open("x", encoding="utf-8", newline="") as stream:
            csv.writer(stream, lineterminator="\n").writerows(rows)
        print(f"Wrote {len(rows)-1} rows to {destination}")


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--step", help="Two-digit step or diagnostic filename without .sql")
    p.add_argument("--project", help="Cloud project ID. Required for cloud modes")
    p.add_argument("--dataset", default="eth_work", help="Dedicated US dataset")
    action = p.add_mutually_exclusive_group()
    action.add_argument("--dry-run", action="store_true", help="Ask bq to validate only this step")
    action.add_argument("--execute", action="store_true", help="Submit ONE potentially billable query")
    p.add_argument("--max-bytes", type=int, help="Positive per-query billing cap in bytes")
    args = p.parse_args()
    if not re.fullmatch(r"[A-Za-z_][A-Za-z_0-9]{0,1023}", args.dataset):
        p.error("Invalid dataset ID")
    if args.project is not None and not re.fullmatch(r"[a-z][a-z0-9-]{4,28}[a-z0-9]", args.project):
        p.error("Invalid project ID")
    cloud = args.execute or args.dry_run
    if cloud and not (args.project and args.step):
        p.error("Cloud modes require --project and --step")
    if args.execute and (args.max_bytes is None or args.max_bytes <= 0):
        p.error("--execute requires a positive --max-bytes")
    if args.max_bytes is not None and not args.execute:
        p.error("--max-bytes is only used with --execute")
    plan = list(queries())
    if not args.step:
        print("Offline plan. 00 is the label map. No queries submitted.")
        for key, path, needs, _ in plan:
            source = path.relative_to(SQL) if path else "cutoffs.py (single cutoff)"
            print(f"{key:>2}  needs {','.join(needs) or '-':<14}  {source}")
        return
    for key, _, _, sql in plan:
        if key == args.step:
            dataset = (args.project + "." if args.project else "") + args.dataset
            rendered = sql.replace("`eth_work.", f"`{dataset}.")
            if cloud:
                run_step(key, rendered, args)
            else:
                print(rendered)
            return
    p.error("Unknown step. Run without arguments to list valid names.")


if __name__ == "__main__":
    main()
