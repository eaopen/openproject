# SPDX-License-Identifier: GPL-3.0-only
"""Read LAN JSONL and stripped Rails logs from the given directory. Write anonymized CSV."""
import csv
import json
import math
import re
import sys
from collections import defaultdict
from pathlib import Path
from statistics import median

builds = {18086: "stock", 18087: "beta2", 18085: "beta3", 18088: "candidate"}
directory = Path(sys.argv[1])
rails = {}
for line in (directory / "rails.log").read_text().splitlines():
    match = re.search(r"\[([a-f0-9-]{36})\] method=GET path=(\S+) .*?duration=([0-9.]+)", line)
    if match:
        rails[match[1]] = (match[2], float(match[3]))

columns = ("first_row", "html", "html_rails", "gap", "api", "api_rails", "after_api", "long_tasks")
groups = defaultdict(list)
with (directory / "samples.csv").open("w", newline="") as output:
    writer = csv.writer(output)
    writer.writerow(["build", "mode", "round", "reader", *(c + "_ms" for c in columns)])
    for name in ["single.jsonl", "multi.jsonl"]:
        for line in (directory / name).read_text().splitlines():
            r = json.loads(line)
            if not r["round"]:
                continue
            path = "/api/v3/queries/default"
            [query] = [e for e in r["api"] if e[0] == path]
            _, start, _, end, _, request_id = query
            html_path, html_time = rails[r["id"]]
            api_path, api_time = rails[request_id]
            if (html_path, api_path) != ("/work_packages", path):
                raise ValueError("Unmatched log entry")
            values = [r["firstRow"], r["html"], html_time, start-r["html"], end-start,
                      api_time, r["firstRow"]-end, r["busy"]]
            group = (builds[r["port"]], r["mode"])
            groups[group].append(values)
            writer.writerow([*group, r["round"], r["user"], *values])

print("build mode n", *columns, "p95")
for (build, mode), rows in sorted(groups.items()):
    p95 = sorted(r[0] for r in rows)[math.ceil(len(rows)*0.95)-1]
    print(build, mode, len(rows), *(round(median(c), 1) for c in zip(*rows)), p95)
