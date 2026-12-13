"""Build the four SQL label columns from a local JSON file or the pinned public snapshot."""
import argparse
import csv
import hashlib
import json
from pathlib import Path
from urllib.request import urlopen

SNAPSHOT = "c07828909e75c39f49b99b9f21514662b052ab1fbd37ccdfa03b089a73bf3353"
URL = ("https://raw.githubusercontent.com/brianleect/etherscan-labels/"
       "923aba72c7e2d0682f7ae6194b6140bd90668dc9/data/etherscan/combined/combinedAllLabels.json")


def read_labels(file):
    if file is None:
        with urlopen(URL, timeout=60) as response:
            content = response.read()
    else:
        content = file.read_bytes()
    digest = hashlib.sha256(content).hexdigest()
    print("Input SHA-256", digest)
    if digest != SNAPSHOT:
        if file is None:
            raise ValueError("Downloaded bytes do not match the study. No map written.")
        print("Local input differs from the research snapshot. Expect differences.")
    raw = json.loads(content.decode("utf-8-sig"))
    result = {}
    for address, info in raw.items():
        key = address.lower()
        if key in result:
            continue
        name = (info.get("name") or "").strip()
        primary = next((s.strip() for s in (info.get("labels") or []) if s and s.strip()), "")
        entity = " ".join((name or primary or key).lower().split())
        result[key] = (name, primary, entity)
    if digest == SNAPSHOT and len(result) != 29772:
        raise ValueError("Unexpected label count for the pinned snapshot")
    return result


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--download", action="store_true", help="Fetch and verify the pinned JSON")
    parser.add_argument("snapshot", type=Path, nargs="?", help="Local JSON, unless --download is used")
    parser.add_argument("destination", type=Path, help="New private CSV. Do not commit this file.")
    args = parser.parse_args()
    if args.download == (args.snapshot is not None):
        parser.error("Supply either --download or a local JSON file, then the destination")
    rows = read_labels(args.snapshot)
    args.destination.parent.mkdir(parents=True, exist_ok=True)
    with args.destination.open("x", encoding="utf-8", newline="") as f:
        writer = csv.writer(f)
        writer.writerow(["address", "name", "primary_label", "entity_id_prelim"])
        for address in sorted(rows):
            writer.writerow([address, *rows[address]])
    print(f"Wrote {len(rows):,} unique addresses.")
