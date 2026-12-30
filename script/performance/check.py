# SPDX-License-Identifier: GPL-3.0-only
import json
import os
import statistics
import sys
from pathlib import Path


def read(path):
    results = {}
    for line in path.read_text().splitlines():
        if line.startswith("RESULT "):
            _, name, payload = line.split(" ", 2)
            row = json.loads(payload)
            if name in results or any(len(row[k]) != 5 or min(row[k]) <= 0 for k in ("sql", "ms")):
                raise ValueError(f"Invalid sample: {name}")
            results[name] = row
    if set(results) != {"list20", "list100", "activity"}:
        raise ValueError(f"Incomplete run: {path}")
    return results


def check(root):
    baseline = read(root / "stock.log")
    failed = []
    for label in ("candidate", "extra"):
        path = root / f"{label}.log"
        if label == "extra" and not path.exists():
            continue
        for name, row in read(path).items():
            ref = baseline[name]
            ms, sql = (statistics.median(row[k]) for k in ("ms", "sql"))
            ratio = ms / statistics.median(ref["ms"])
            print(label, name, ms, "ms", sql, "SQL", f"{ratio:.2f}x baseline")
            if row["data"] != ref["data"]:
                failed.append(f"{label} {name} output mismatch")
            if sql > statistics.median(ref["sql"]) + 2:
                failed.append(f"{label} {name} SQL regression")
            if name == "activity" and label == "candidate" and sql >= statistics.median(ref["sql"]):
                failed.append("Missing activity SQL improvement")
            if ratio > 1.25:
                print("Timing regression warning", label, name)
                if os.environ.get("STRICT_TIMING") == "1":
                    failed.append(f"{label} {name} timing regression")
    if failed:
        raise SystemExit("\n".join(failed))


if __name__ == "__main__":
    check(Path(sys.argv[1]))
