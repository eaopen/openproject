# OEP 18.0 Beta 4 candidate

Target the first populated row on /work_packages as seen by a private-project reader. The release
gate requires a warm single-user P95 of at most 1200 ms. Keep the cold and three-reader distributions
separate. A passing response comparison alone cannot authorize a release.

## Reproduction

1. Use the disposable PostgreSQL 18.7 bench fixture with vector and large.sql as described in README.md.
   Serve stock 18.0.3, OEP Beta 2, Beta 3 and the candidate on loopback ports 18086, 18087, 18085
   and 18088. Use identical CPU placement and web settings. Stop background workers. Give each build a
   separate memcached:1.6-alpine container on the internal Docker network oepb4qa, with names
   oepb4cache0 through oepb4cache3 in the order above. Never connect this suite to a live installation.
2. Run reader.rb with a strong disposable BENCH_PASSWORD and BENCH_READER_SUFFIX set successively to
   the empty string, 2 and 3. On the original fixture the 12000 synthetic items are closed. First run
   default.rb via bundle exec rails runner in each build and preserve the logs in separate files.
3. Apply open.sql once via psql -v ON_ERROR_STOP=1 to the synthetic database. This changes the generated
   items and latest journal rows to New. Repeat the runner comparison. Use the same host setting for
   all runner processes if URLs are absolute. Run shares.rb to exercise group and direct permissions.
4. Use Node with Playwright and the same Chromium, BENCH_PASSWORD and CHROMIUM settings as browser.cjs.
   Run from script/performance. If Chromium runs remotely, BENCH_RESET must point to a trusted executable
   invoking cold.sh on the isolated Docker host with the supplied loopback port. Only enable the reset
   in the disposable environment. Keep logs outside the repository.

```sh
python3 check_default.py profile stock.log beta2.log beta3.log candidate.log
BENCH_DISPOSABLE_CACHE=1 BENCH_RESET="$PWD/cold.sh" node load.cjs warm cold > single.jsonl
node load.cjs concurrent > concurrent.jsonl
python3 check_default.py browser single.jsonl concurrent.jsonl
```

## Interpretation

The runner uses Query.new_default and the same query service and representer as the browser API with
pageSize=20. It omits route authorization, middleware and transport. It measures 12 requests per build,
discarding the first three for timing and matching complete parsed response hashes including warm-ups.
Timings use a monotonic clock. Query includes scope preparation, counting, fetching and eager loading.
Schema includes pair selection, construction and the schema collection representation. Permission time
covers the five UserPermissibleService entry points including their SQL. Serialization includes remaining
representer work and JSON encoding. Nested instrumented calls are charged to the innermost phase.
Medians are independent. Lazy work is charged when executed.

Chromium rotates build order each round and waits for prior requests to settle. Discard round zero of
each scenario. Measure 20 warm navigations, five Memcached flushes with browser and database caches
retained, and seven waves of three distinct logged-in readers per build. These are synchronized bursts,
not sustained throughput. P95 uses nearest rank. The cold P95 is the maximum of five exploratory
observations. No conclusions about a cold database, fresh process or simultaneous revocation follow.

## Results on 2026-12-30

**Release blocked.** On the shared Linux AMD64 host with an internal Docker network,
the warm Chromium gate failed. The candidate defers construction of an entity scope until the
project permission check fails, and uses a direct membership test for single permission names.
It introduces no cross-request authorization or response cache.

| Runner medians in ms, full page | Stock 18.0.3 | Beta 2 | Beta 3 | Candidate |
| --- | ---: | ---: | ---: | ---: |
| Query and loading | 323 | 323 | 331 | 317 |
| Schema | 77 | 65 | 68 | 69 |
| Permission checks | 267 | 160 | 162 | 156 |
| Remaining serialization | 266 | 198 | 199 | 194 |
| Total | 961 | 756 | 769 | 782 |
| Original fixture total, 13 rows | 784 | 733 | 778 | 763 |

The original fixture and the full-page fixture each produced one matching response digest
across all four builds. An additional SQL call-site probe ran during one measured candidate
iteration. Separate authorization checks covered query management, calendars, membership,
project phases and other actions. Combining these decisions would change access semantics.

| Chromium, ms | Stock 18.0.3 | Beta 2 | Beta 3 | Candidate |
| --- | ---: | ---: | ---: | ---: |
| Warm first row median | 2841 | 2772 | 2724 | 2732 |
| Warm first row P95 | 3558 | 3296 | 3581 | 3933 |
| Warm HTML median | 1402 | 1553 | 1534 | 946 |
| Rails portion of HTML | 364 | 358 | 361 | 341 |
| HTML end to default query start | 195 | 202 | 194 | 704 |
| Default query | 1137 | 980 | 943 | 992 |
| Rails portion of default query | 1047 | 820 | 808 | 825 |
| Query end to visible row | 74 | 71 | 70 | 72 |
| Cold first row median | 3062 | 2364 | 2946 | 2887 |
| Cold first row maximum | 3468 | 2979 | 3048 | 2946 |
| Cold Rails default query median | 1420 | 1302 | 1199 | 1248 |

The browser reached the isolated host over SSH forwarding. Rails timings come from matching
request IDs. Gaps include work outside the controller, scheduling, browser delays and transport.
No causal attribution to the network alone is warranted. Do not compare these full-page
numbers directly with the smaller default list measured for the Beta 3 release.

| Three-reader waves, ms | Stock | Beta 2 | Beta 3 | Candidate |
| --- | ---: | ---: | ---: | ---: |
| First row median | 3877 | 3871 | 3596 | 3762 |
| First row P95 | 4819 | 4985 | 4461 | 4622 |
| Default query median | 1823 | 1915 | 1762 | 1842 |
| Rails portion of default query | 1552 | 1342 | 1193 | 1515 |
| Default query P95 | 2762 | 2669 | 2301 | 3005 |

These distributions do not support replacing Beta 3. Each of 184 measured browser responses
contained 20 results and passed the restricted-title check. Test users shared a project role.
This does not cover concurrent rights mutation or production traffic.

## Diagnostic controls

Seven additional navigations (five immediate, two with 16 seconds idle) showed variable waits in
both groups. Idle time alone did not explain the spikes. For a separate path check we made six
authenticated requests to each endpoint from Chromium over the forwarded connection and six
using a Python HTTP client on the Docker host against the same candidate. No concurrent load was
generated during those requests.

| Endpoint | Chromium median / Rails | Host HTTP median / Rails |
| --- | ---: | ---: |
| Work package HTML | 1092 / 372 ms | 344 / 327 ms |
| Default query, 20 rows | 1082 / 765 ms | 753 / 738 ms |

The median per-request residual was 715 / 343 ms from Chromium and 13 / 14 ms from the host.
These are separate request probes, not a local first-row measurement. Clients, compression,
connection reuse and forwarding differ. A co-located Chromium comparison using the same harness
would better isolate transport. Even direct requests leave little headroom for configuration and
painting. Profile query loading and request contention before introducing additional caches.
All nine full-fixture sharing states matched across the four builds.
