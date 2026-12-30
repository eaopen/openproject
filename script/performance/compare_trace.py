# SPDX-License-Identifier: GPL-3.0-only
"""Join Chromium Resource Timing to Rails logs without collecting request params."""
import json
import re
import sys
from collections import defaultdict
from statistics import median


def report(trace, logs):
    durations = {}
    for line in logs:
        hit = re.search(r"\[([a-f0-9-]{36})\] method=GET path=(\S+) .*?duration=([0-9.]+)", line)
        if hit:
            durations[hit[1]] = (hit[2], float(hit[3]))
    samples = defaultdict(dict)
    for line in trace:
        data = json.loads(line)
        port, run = data["port"], data["round"]
        if not run:
            continue
        if run in samples[port]:
            raise ValueError("Duplicate sample")
        query = "/api/v3/queries/default"
        [(path, start, first, end, size, rid)] = [e for e in data["api"] if e[0] == query]
        [config] = [e for e in data["api"] if e[0] == "/api/v3/configuration"]
        html_path, html_ms = durations[data["id"]]
        api_path, api_ms = durations[rid]
        html = data["html"]
        row = data["firstRow"]
        if html_path != "/work_packages" or api_path != path or not html <= start <= first <= end <= row:
            raise ValueError("Unexpected navigation or query timing")
        samples[port][run] = (
            row, html, html_ms, html - html_ms, start - html,
            end - start, api_ms, first - start - api_ms, end - first, row - end,
            len(data["api"]), data["busy"], data["bytes"], config[3] - config[1], size
        )
    if set(samples) != {18085, 18086, 18087} or len({tuple(sorted(v)) for v in samples.values()}) != 1:
        raise ValueError("Expected matching rounds for all three builds")
    print("port row html railsHTML residualHTML gap api railsAPI residualTTFB body render calls busy bytes config queryBytes range")
    medians = {}
    for port in (18086, 18087, 18085):
        columns = list(zip(*samples[port].values()))
        if len(columns[0]) < 9:
            raise ValueError("Need at least nine warm samples")
        medians[port] = median(columns[0])
        print(port, *(round(median(col), 1) for col in columns), min(columns[0]), max(columns[0]))
    if medians[18085] > min(medians[18086], medians[18087]) * 1.25:
        raise ValueError("First row regression")


if __name__ == "__main__":
    with open(sys.argv[1]) as trace, open(sys.argv[2]) as logs:
        report(trace, logs)
