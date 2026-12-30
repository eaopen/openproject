# Isolated Chromium and contention diagnostics

This runs only on a disposable Linux x86-64 Docker host. Use the open fixture and three
reader accounts from [the candidate benchmark](../BETA4.md). No production data, volumes,
sessions, or Docker socket should be mounted. Reserve 192.0.2.224/27 for the internal
oepb4qa bridge. Assign .231, .232, .233 and .234 to stock, Beta 2, Beta 3 and the candidate.
Serve each web process on 8080, with the application host set to 127.0.0.1 on the corresponding
18086, 18087, 18085 or 18088 port. boot.cjs runs four loopback TCP relays inside the Chromium
container so the browser reaches only that bridge. No host ports or WAN connection are needed.

Use Node 20.20.2 bookworm and a disposable directory with script/performance mounted as
/qa/src, dependencies under /qa/node_modules and working directory /qa. Install playwright-core
1.56.1, alias playwright to that module, and install @sparticuz/chromium 141.0.0. The Debian
image needs NSS and NSPR. This run unpacked the browser package's bin/al2023.tar.br into
/qa/libs and set LD_LIBRARY_PATH=/qa/libs/lib for the Chromium container. Allocate 1 GiB
shared memory. Give the browser, Rails and PostgreSQL disjoint CPU sets (4, 4 and 2 logical
cores here). Use a fresh container for each command with the temporary BENCH_PASSWORD and
the same read-only working directory. Collect stdout outside the container.

- Run `node src/lan/boot.cjs check` to check 20 and 50 rows per page and the query-string fallback.
- Run `BENCH_DISPOSABLE_CACHE=1 node src/lan/boot.cjs warm cold` for single.jsonl.
  reset.cjs flushes the designated oepb4cache0–3 Memcached instances. Keep these caches private.
- Run `node src/lan/boot.cjs concurrent` for multi.jsonl.
- Save the four web containers' GET /work_packages and /api/v3/queries/default log lines,
  excluding params, in rails.log. Run `python3 check_default.py browser single.jsonl multi.jsonl`
  from script/performance with the corresponding paths. The revised gate requires warm single-reader P95 ≤2500 ms.
  Use `python3 lan/summary.py DIRECTORY` for request correlation and a CSV without request IDs.
- Run `node src/lan/boot.cjs cpu` separately. Chrome DevTools counters cover navigation to
  detection of the populated row. CPU categories can overlap. Timings do not measure the
  display compositor or a user interaction after the page is ready.

## Optional diagnostic run

Keep the native hook out of timed release runs and shipping images. It uses CRuby 4 internal
thread events. Copy /usr/local/include/ruby-4.0.0 from the exact image to include, then compile
inside a separate Linux container with the matching ABI:

```sh
gcc -shared -O2 -fPIC -Iinclude -Iinclude/x86_64-linux waitprobe.c -o waitprobe.so
```

Mount waitprobe.so and bench.rb read-only at /tmp in the disposable Rails container. In a
temporary copy of config.ru after loading the environment and before mapping the application,
add `require "/tmp/bench"` and `use Probe`. Compare two and four workers using a temporary
Puma config with only the workers directive changed. Keep the CPU set fixed.

BENCH rows report PID, path, wall ms, Ruby thread CPU ms, READY-to-RESUMED ms, aggregate
Active Record checkout ms, Puma enqueue-to-pickup ms, busy connections and waiters at exit.
These are overlapping measures. READY-to-RESUMED includes OS scheduling. A reused connection
without a new queue event records zero. Queue timing excludes upstream socket waits. Checkout
includes connection setup. The end-of-request pool sample can miss transient contention.
