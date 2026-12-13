"""Optional. Prepare the four columns the SQL uses from a user-supplied label snapshot."""
import argparse
import csv
import hashlib
import json
from pathlib import Path

SNAPSHOT = "c07828909e75c39f49b99b9f21514662b052ab1fbd37ccdfa03b089a73bf3353"


def read_labels(file):
    content = file.read_bytes()
    if hashlib.sha256(content).hexdigest() != SNAPSHOT:
        print("Input bytes differ from the research snapshot. Expect differences.")
    raw = json.loads(content.decode("utf-8-sig"))
    result = {}
    for address, info in raw.items():
        key = address.lower()
        if key in result:
            continue
        name = (info.get("name") or "").strip()
        primary = (info.get("labels") or [""])[0].strip()
        result[key] = (name, primary, (name or primary).lower())
    return result


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("snapshot", type=Path)
    parser.add_argument("destination", type=Path, help="New private CSV outside the repository")
    args = parser.parse_args()
    rows = read_labels(args.snapshot)
    with args.destination.open("x", encoding="utf-8", newline="") as f:
        writer = csv.writer(f)
        writer.writerow(["address", "name", "primary_label", "entity_id_prelim"])
        for address in sorted(rows):
            writer.writerow([address, *rows[address]])
    print(f"Wrote {len(rows):,} unique addresses.")
