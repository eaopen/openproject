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

## OpenEA Project 18.0.0-beta.1

Use `LARGE=1 bash script/performance/run.sh` for the large fixture. The candidate now mounts the five modified Ruby files.
The initial fixture expects the two default demo projects with IDs 1 and 2. Only use disposable databases.
The SQL fixture adds 12,000 work packages with five journal versions each. It models read load, not a valid import for editing.

For browser checks, keep a separate isolated copy of the seeded bench database, apply large.sql once with psql ON_ERROR_STOP,
then run reader.rb via Rails runner against it with a random BENCH_PASSWORD. Serve the original and candidate images
on loopback ports 18086 and 18085 respectively with separate secrets, HTTP, static assets and matching host settings.
Use the same BENCH_PASSWORD with Node, Playwright 1.66.1 and Chromium.
Run `node script/performance/browser.cjs` with CHROMIUM optionally pointing to a local executable.
The test verifies member access, private project denial, anonymous denial and visible content.
It checks navigation to first visible activity detail or work package row plus two animation frames.
One warm-up and three samples per page are used. A median above 125% of stock fails.

| Workload on synthetic data | Stock ms | OEP ms | SQL stock / OEP |
| --- | ---: | ---: | ---: |
| Rails admin activity, 691 events | 3001 | 1675 | 531 / 62 |
| Rails admin 20 work packages | 593 | 669 | 49 / 49 |
| Rails admin 100 work packages | 886 | 1078 | 52 / 52 |
| Chromium reader activity | 3412 | 2096 | n/a |
| Chromium reader work packages | 4782 | 2358 | n/a |

Measured on 2026-12-30 with 12,107 work packages and 60,198 journals. The reader belongs to just one private project.
Browser and Rails sampling overlapped on a shared host. The list controls were slower in Rails and variable in Chromium.
No list speedup is claimed. These samples do not cover all roles, languages, concurrent writes or upgrade paths.
