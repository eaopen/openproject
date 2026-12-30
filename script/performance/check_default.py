# SPDX-License-Identifier: GPL-3.0-only
"""Compare default Rails runs or Chromium traces in stock, Beta 2, 3, 4 order."""
import json
import math
import sys
from collections import defaultdict
from pathlib import Path
from statistics import median

PORTS = (18086, 18087, 18085, 18088)
PHASES = ("query", "schema", "permissions", "serialization")


def p95(values):
    return sorted(values)[math.ceil(0.95 * len(values)) - 1]


def profile(files):
    if len(files) != 4:
        raise ValueError("Expected four runner logs")
    fingerprints = set()
    print("build items", *PHASES, "total")
    for port, path in zip(PORTS, files):
        metrics = []
        for line in Path(path).read_text().splitlines():
            if line.startswith("DEFAULT "):
                _, index, size, digest, phases = line.split(" ", 4)
                if int(index) != len(metrics):
                    raise ValueError("Missing or repeated default query")
                fingerprints.add((size, digest))
                times = json.loads(phases)
                row = [times[k] for k in PHASES]
                metrics.append([*row, sum(row)])
        if len(metrics) != 12 or len(fingerprints) != 1:
            raise ValueError("Incomplete run or changed response")
        print(port, size, *(round(median(col)) for col in zip(*metrics[3:])))


def browser(files):
    samples = defaultdict(dict)
    for path in files:
        for line in Path(path).read_text().splitlines():
            row = json.loads(line)
            key = (row["mode"], row["port"])
            pair = row["round"], row["user"]
            if row["count"] != 20 or pair in samples[key]:
                raise ValueError("Expected a full unique page sample")
            [api] = [a for a in row["api"] if a[0] == "/api/v3/queries/default"]
            _, start, first, end, *_ = api
            html, total = row["html"], row["firstRow"]
            if not 0 < html <= start <= first <= end <= total:
                raise ValueError("Invalid API timeline")
            samples[key][pair] = [total, html, start-html, end-start, total-end]
    print("mode port n median p95 html gap api render apiP95")
    for mode, rounds in [("warm", 20), ("cold", 5), ("concurrent", 7)]:
        users = ["benchreader"]
        if mode == "concurrent":
            users += ["benchreader2", "benchreader3"]
        for port in PORTS:
            rows = samples[mode, port]
            if set(rows) != {(i, u) for i in range(rounds+1) for u in users}:
                raise ValueError(f"Incomplete {mode} run on {port}")
            total, *rest = zip(*(v for (i, _), v in rows.items() if i))
            print(mode, port, len(total), median(total), p95(total),
                  *(median(col) for col in rest), p95(rest[2]))
    if p95([v[0] for (i, _), v in samples["warm", 18088].items() if i]) > 2500:
        raise SystemExit("Beta 4 blocked: warm first row P95 exceeds 2500 ms")


if __name__ == "__main__":
    {"profile": profile, "browser": browser}[sys.argv[1]](sys.argv[2:])
