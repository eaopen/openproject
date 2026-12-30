# SPDX-License-Identifier: GPL-3.0-only
import json
import sys
from pathlib import Path


def read(filename):
    rows = {}
    shares = []
    for line in Path(filename).read_text().splitlines():
        if line.startswith("SHARE "):
            shares.append(line)
        elif line.startswith(("PROFILE admin ", "PROFILE benchreader ")):
            _, user, size, values = line.split(" ", 3)
            rows[user, size] = json.loads(values)
    if set(rows) != {(u, n) for u in ("admin", "benchreader") for n in ("20", "100")}:
        raise ValueError("Missing list samples")
    if (len(shares) != 9 or len(set(shares)) != 4
            or not shares[0] == shares[4] == shares[5] == shares[8]
            or not shares[1] == shares[3] == shares[6]):
        raise ValueError("Invalid share/revoke sequence")
    return rows, shares


def compare(stock, previous, candidate):
    base, first, second = map(read, (stock, previous, candidate))
    if not base[1] == first[1] == second[1]:
        raise ValueError("Shared item output changed")
    for key, row in second[0].items():
        a, b = base[0][key], first[0][key]
        print(*key, "ms", *(round(x[0]) for x in [a, b, row]), "SQL", *(x[5] for x in [a, b, row]))
        if not a[-1] == b[-1] == row[-1]:
            raise ValueError(f"{key} payload mismatch")
        if row[0] > 1.25 * min(a[0], b[0]) or row[5] > min(a[5], b[5]) + 2:
            raise ValueError(f"{key} regression")
        if row[7] < 1 or row[6] >= a[6] or row[4] >= a[4]:
            raise ValueError(f"{key} missing cache or permission improvement")
    if second[0]["benchreader", "100"][5] > second[0]["benchreader", "20"][5] + 2:
        raise ValueError("Reader queries grew with page size")


if __name__ == "__main__":
    compare(*sys.argv[1:])
