# OpenEA Performance regression suite

Run `bash script/performance/run.sh` from a local Linux Docker host with Python 3.9+, Bash and OpenSSL.
It starts an ephemeral, network-isolated PostgreSQL 18 instance with official demo seeds and 70 synthetic edits.
It does not need a deployment, credentials or an existing database.
Set BASE_IMAGE and PG_IMAGE for locally verified equivalents of the pinned application version and PostgreSQL 18.
Use only trusted images. EXTRA_IMAGE optionally measures another schema-compatible build against the same fixture.
For custom builds requiring migrations, restore a copy of the synthetic fixture into a separate isolated database first.
Save its runner output as extra.log alongside stock.log and candidate.log, then rerun
`python3 script/performance/check.py OUTPUT_DIRECTORY`.

The candidate mounts all Ruby overlays declared in the versioned Dockerfile.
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

Use `LARGE=1 bash script/performance/run.sh` for the large fixture. Beta 1 mounted five Ruby files.
The initial fixture expects the two default demo projects with IDs 1 and 2. Only use disposable databases.
The SQL fixture adds 12,000 work packages with five journal versions each. It models read load, not a valid import for editing.

For browser checks, keep a separate isolated copy of the seeded bench database, apply large.sql once with psql ON_ERROR_STOP,
then run reader.rb via Rails runner against it with a random BENCH_PASSWORD. Serve the original and candidate images
on loopback ports 18086 and 18085 respectively, plus Beta 1 on 18087 with separate secrets, HTTP, static assets and matching host settings.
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

## OpenEA Project 18.0.0-beta.2

After loading large.sql and reader.rb as above, run `bash script/performance/run_lists.sh` with BENCH_NETWORK,
BENCH_DB and BENCH_CACHE set to an internal disposable Docker network, a PostgreSQL container serving the synthetic
bench database and a Memcached container. Never run these scripts against production. The sharing probe creates
and revokes a single work package membership in a rolled-back transaction. Stop all workers during the experiment.

Run the three images sequentially. Each workload discards three warm-ups and takes the median of 15 samples.
The PROFILE columns are elapsed ms, preparation ms, serialization ms, allocated objects, project permission calls,
SQL events excluding cached queries, single cache reads, multi reads and SHA256 of all returned elements.
Preparation includes constructing the collection. Serialization includes deferred database work.
Individual medians are independent. The counter records calls, not unique permissions.
The first run with one warm-up and seven measured samples showed high variation on the first 20-item admin case.
It exceeded the 25% threshold against Beta 1 by roughly two percentage points. The longer run below used the same threshold.
The application and PostgreSQL were pinned to separate CPU sets on a shared host. No browser loads ran during this series.

| Rails median ms | Stock 18.0.3 | Beta 1 | Beta 2 | SQL stock / Beta 2 |
| --- | ---: | ---: | ---: | ---: |
| Admin 20 | 524 | 525 | 496 | 41 / 41 |
| Admin 100 | 904 | 907 | 769 | 41 / 41 |
| Reader 20 | 659 | 664 | 486 | 69 / 50 |
| Reader 100 | 1986 | 1977 | 856 | 149 / 50 |

For the reader's 100 items, serialization fell from 1654 ms to 547 ms and preparation from 323 to 307 ms.
Project permission calls fell from 2900 to 1909. A single multi-read replaced 100 per-item reads.
The old list slowdown did not reproduce under this workload. The earlier run used different data ordering,
cache settings and overlapping browser traffic, so it cannot isolate a cause.

Run compare_lists.py with the stock, previous and candidate logs in that order. It checks full element digests,
sharing transitions, read counts, permission calls, SQL growth and a 25% median time budget relative to both baselines.

| Chromium reader median ms | Stock | Beta 1 | Beta 2 |
| --- | ---: | ---: | ---: |
| Activity | 2529 | 1912 | 1495 |
| Work packages | 2847 | 2697 | 3282 |

Three warmed navigation samples per page passed the 25% budget against both controls.
The list in Chromium was 15% slower than stock and 22% slower than Beta 1. The Rails benchmark isolates a different
workload and does not establish a browser speedup. Reader access, restricted-item denial,
anonymous denial and the lack of restricted titles in the rendered UI were checked in each image.

### Cache contract and release retest

Run cache_contract.rb only on a disposable copy of the synthetic fixture with a dedicated Memcached
container named oepcontract. It clears that test cache. Set BENCH_DISPOSABLE_CACHE=1 and
OPENPROJECT_CACHE__MEMCACHE__SERVER=oepcontract:11211 with the memcache Rails store.
The probe checks cold, warm, half-warm and simulated multi-read timeout paths and alternates users.
It rejects duplicate keys in the final collection and non-normalized nested hashes.
For each user the 20-item responses matched byte for byte. A failed batch falls back to regular fetches.
A real distributed cache outage and simultaneous membership changes remain untested.

The final candidate preserves the upstream as_json normalization step. The candidate was retested
against the same unchanged controls after this fix. The share probe uses fresh user instances per
request and checks direct sharing and revocation, not group membership propagation.

## OpenEA Project 18.0.0-beta.3

Use the large isolated fixture and reader described above, with stock 18.0.3 on 18086,
Beta 2 on 18087 and Beta 3 on 18085. Keep workers stopped. Run run_lists.sh for the
15-sample runner benchmark and the nine sharing states. The latter checks viewer → editor →
viewer → revoked, joining a group with an existing share, then losing that share while keeping
a separate direct share. It checks ordered elements, update and delete links, and compares
serialized elements across builds. Changes roll back. Concurrent revocation is outside this test.

Run browser.cjs for the existing two-page smoke test. Use the same Chromium and password
settings for the rotating-order trace below. Keep server logs local and discard params.

```sh
node script/performance/trace.cjs 18086 18087 18085 > trace.jsonl
# Collect the three web containers' Rails logs for this run
for web in "$STOCK" "$PREVIOUS" "$CANDIDATE"; do
  docker logs "$web" 2>&1 | grep -E 'path=/(work_packages |api/v3/queries/default )' | sed 's/ params=.*//'
done > rails.log
python3 script/performance/compare_trace.py trace.jsonl rails.log
```

After one warm-up, each navigation waits for the prior page to settle before starting.
Resource Timing and Rails logs are joined by request ID. The first-row proxy is the next
animation frame after a visible populated row. HTML, gap to query start (including configuration),
default query and remaining time to the row sum to the total per sample. Medians need not add.
The post-query interval includes JavaScript, DOM work and frame scheduling. HTML minus Rails
and query TTFB minus Rails include network, SSH forwarding, queueing and uninstrumented server
time. Parallel API times overlap. Long-task time only covers completed tasks of at least 50 ms.
Missing samples or a first-row median over 125% of either control fail the trace.

| Warm Rails median ms (SQL) | Stock | Beta 2 | Beta 3 |
| --- | ---: | ---: | ---: |
| Admin 20 | 484 (41) | 495 (41) | 496 (41) |
| Admin 100 | 902 (41) | 776 (41) | 809 (41) |
| Reader 20 | 671 (69) | 477 (50) | 480 (50) |
| Reader 100 | 1970 (149) | 851 (50) | 883 (50) |

On 12,107 synthetic work packages, reader 100 allocations fell from 495,434 in Beta 2 to
490,997 in Beta 3. Time rose 3.8%. This change removes repeated module filtering within
a single authorization decision. It adds no user or role cache. There is no demonstrated
incremental Rails latency win over Beta 2. All four ordered payload hashes and the nine
sharing states matched across all three images.

| Chromium median ms (9 measured navigations per build) | Stock | Beta 2 | Beta 3 |
| --- | ---: | ---: | ---: |
| First row | 1772 | 1698 | 1804 |
| HTML / Rails inside HTML | 473 / 370 | 495 / 374 | 543 / 441 |
| Gap before query / configuration | 194 / 98 | 225 / 128 | 243 / 139 |
| Default query / Rails inside query | 1029 / 958 | 891 / 813 | 922 / 859 |
| Query TTFB less Rails / response body | 67 / 1 | 65 / 1 | 60 / 1 |
| After query to row | 78 | 82 | 77 |
| First row min–max | 1577–1905 | 1550–1849 | 1569–3191 |

Six API resources completed before the row at the median. Beta 3's slowest measured
row included 2136 ms inside the default query and 80 ms after its response. Its first four
measured rows were slower than the subsequent five. The controls had already served pilot
requests. The earlier Beta 2 slowdown did not reproduce consistently. The isolated runner
uses descending IDs and omits the default query's embedded schemas, page shell and concurrent
requests. No evidence points to slower row painting. Shared-host scheduling, warm-up and
transport remain confounders. No frontend assets were changed.

The separate three-sample browser.cjs smoke medians were 2728 / 1745 / 1897 ms for
activity and 1847 / 1817 / 1914 ms for work packages in stock / Beta 2 / Beta 3 order.
The checks passed including authenticated access and restricted and anonymous denial.

| Repeat after all builds served both pages (9 more samples) | Stock | Beta 2 | Beta 3 |
| --- | ---: | ---: | ---: |
| First row ms | 1626 | 1510 | 1580 |
| HTML / Rails inside HTML | 456 / 358 | 446 / 363 | 439 / 342 |
| Gap before query / configuration | 215 / 109 | 186 / 95 | 201 / 109 |
| Default query / Rails inside query | 874 / 828 | 803 / 743 | 800 / 755 |
| Query TTFB less Rails / response body | 53 / 0 | 53 / 0 | 62 / 1 |
| After query to row | 79 | 75 | 77 |
| First row min–max | 1561–1720 | 1448–1630 | 1473–1758 |

Both traces passed. Beta 3 trailed Beta 2 by 70 ms on the repeat, with overlapping ranges.
The next useful profiling target is the default query under concurrent page load.
