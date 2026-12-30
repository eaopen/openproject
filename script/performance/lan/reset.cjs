#!/usr/bin/env node
// SPDX-License-Identifier: GPL-3.0-only
if (process.env.BENCH_DISPOSABLE_CACHE !== "1")
  throw Error("Requires disposable caches");
const net = require("node:net");
const i = ["18086", "18087", "18085", "18088"].indexOf(process.argv[2]);
if (i < 0) throw Error("bad port");
const s = net.connect(11211, "oepb4cache" + i, () =>
  s.write("flush_all\r\nquit\r\n"),
);
s.setTimeout(5000, () => s.destroy(Error("Cache did not respond")));
let out = "";
s.on("data", (d) => (out += d));
s.on("end", () => {
  if (out.trim() !== "OK") throw Error("flush failed");
});
