# OpenEA Performance regression suite

Run `bash script/performance/run.sh` from a local Linux Docker host with Python 3.9+, Bash and OpenSSL.
It starts an ephemeral, network-isolated PostgreSQL 18 instance with official demo seeds and 70 synthetic edits.
It does not need a deployment, credentials or an existing database.
Set BASE_IMAGE and PG_IMAGE for locally verified equivalents of the pinned application version and PostgreSQL 18.
Use only trusted images. EXTRA_IMAGE optionally measures another schema-compatible build against the same fixture.
For custom builds requiring migrations, restore a copy of the synthetic fixture into a separate isolated database first.
Save its runner output as extra.log alongside stock.log and candidate.log, then rerun
`python3 script/performance/check.py OUTPUT_DIRECTORY`.

The candidate mounts only the two changed activity files over the stock image.
Each admin workload runs once for warm-up and five times for measurement. Rails SQL query cache
is cleared between iterations. Work package checks cover ordered IDs, subjects and links.
Activity checks cover event count and ordered detail text. These checks do not cover full HTTP responses,
ordinary user permissions, browser rendering or external cache performance.

Missing samples, mismatched signatures, SQL increases over two queries or loss of the activity
SQL improvement fail the check. A median over 125% of baseline warns by default.
Use STRICT_TIMING=1 to fail on a dedicated runner. Compare medians across multiple runs.

## Initial measurements on 2026-12-30

OpenProject 18.0.3, Ruby 4.0.10, PostgreSQL 18.7, 107 work packages and 164 activity events.

| Rails workload | Stock median ms | Candidate median ms | SQL stock / candidate |
| --- | ---: | ---: | ---: |
| Activity run 1 | 711 | 549 | 129 / 60 |
| Activity run 2 | 708 | 489 | 129 / 60 |
| 20 work packages, run 2 | 844 | 510 | 49 / 49 |
| 100 work packages, run 2 | 759 | 729 | 52 / 52 |

List measurements are controls. No list code changed. Timing varies on a shared host.
Before release, run upstream specs, verify ordinary and restricted users and check the latest upstream fixes.
