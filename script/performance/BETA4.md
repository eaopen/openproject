# OEP 18.0 Beta 4 candidate

Target the first populated row on /work_packages as seen by a private-project reader. The release
gate requires a warm single-user P95 of at most 2500 ms. Keep the cold and three-reader distributions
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

**Earlier candidate failed.** On the shared Linux AMD64 host with an internal Docker network,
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

## Follow-up on the isolated bridge

**Passed the revised 2500 ms gate.** The same 20 warm samples yielded a 2358 ms P95 and failed the previous 1200 ms limit. These results supersede the earlier
candidate measurements for the preload experiment. They do not represent production
or a controlled comparison of WAN versus LAN latency. The browser now runs on the
server too, with different CPU performance and a different Chromium build.

See [reproduction and diagnostic setup](lan/README.md). All four builds used two
Puma workers with 4–16 threads each, DB pool size 17 per process, PostgreSQL 18.7
and private Memcached instances. The application, database and browser used separate
logical CPU sets. Testing used full navigation to the global work package list.

The candidate starts an authenticated same-origin fetch preload while parsing the
HTML head, overlapping the default query with frontend initialization. It still waits
for Rails to return the head. HTML generation and the query do not run concurrently
inside Rails. The template is limited to logged-in global list visits without query
parameters. It uses the stored page size and leaves API authorization unchanged.

An anonymous-mode preload produced a second request due to a credentials-mode mismatch.
Use-credentials produced one request per visit. Chromium verified both 20 and 50 as page
sizes and ordinary XHR for a parameterized URL. Synthetic script tests cover subpath URL
construction, storage errors, fragments, Turbo preview and cross-origin rejection.
Other browsers, live subpath deployments and Turbo transitions remain unverified.

| LAN Chromium in ms | Stock 18.0.3 | Beta 2 | Beta 3 | Candidate |
| --- | ---: | ---: | ---: | ---: |
| Warm first row median | 2832 | 2588.5 | 2661.5 | 2004 |
| Warm first row P95 | 3318 | 3170 | 2924 | 2358 |
| HTML complete | 392 | 410.5 | 397 | 394.5 |
| HTML end to query start | 900.5 | 868 | 876.5 | 56 |
| Default API duration | 1043 | 833 | 844.5 | 888 |
| Query end to row | 527.5 | 510 | 550 | 658 |
| Long tasks before row | 912 | 927.5 | 938.5 | 945 |
| Cold first row median | 3340 | 2949 | 2835 | 2392 |
| Cold first row max (n=5) | 3386 | 3207 | 3075 | 2534 |

The post-query interval now includes unfinished startup work. The gain is attributable
to overlap in the measured timeline. The API by itself did not become faster than Beta 3.

### Puma diagnostic, excluded from the release gate

A separate instrumented run used a fixed 20-item credentialed preload with the same
candidate backend. Compare 4 waves of three readers per worker configuration. The
following medians are exploratory. The Ruby hook and the application middleware
are absent from the four-way timing run and the image.

| Three-reader diagnostic | 2 workers | 4 workers |
| --- | ---: | ---: |
| First row ms | 2508 | 2632 |
| Default query Rack wall ms | 1386 | 1438 |
| Request thread CPU ms | 537 | 639 |
| GVL READY to RESUMED ms | 478 | 292 |
| Puma queue ms | 0.26 | 0.28 |
| Checkout ms | 0.02 | 0.07 |
| Largest sampled busy pool count per worker | 3 | 2 |
| Largest sampled waiter count | 0 | 0 |

Workers reduced time waiting to resume Ruby execution but did not improve the
measured first row. Connection checkout and worker queue delays were small.
Keep default concurrency and pool settings. No environment or production changes.

### Three-reader LAN and browser CPU results

| LAN ms | Stock 18.0.3 | Beta 2 | Beta 3 | Candidate |
| --- | ---: | ---: | ---: | ---: |
| Three readers first row median | 3661 | 3253 | 3261 | 2886 |
| Three readers first row P95 | 4328 | 3716 | 3819 | 3156 |
| Three readers API median | 1560 | 1141 | 1178 | 1671 |
| Three readers API Rails median | 1540 | 1127 | 1159 | 1646 |
| Three readers API P95 | 1953 | 1685 | 1735 | 1787 |

Across 204 navigations including warm-ups the resource traces contained 204 distinct default
query IDs with 20 results each. All 184 timed samples matched their Rails logs. Earlier dispatch
reduced first-row latency but increased median concurrent API time compared with Beta 3.
In a separate DevTools counter run with five measured navigations per build the Beta 3 and
candidate script medians were 401 and 412 ms, layout 278 and 266 ms, style recalculation 221
and 194 ms, and total renderer task time 1317 and 1247 ms. These overlap with API execution.
Collect a browser flame chart of initialization and layout before making further concurrency
changes. Test deferring unrelated startup requests and rendering only the visible initial rows
without changing permission checks or the API payload. No upstream CI or production rollout.
