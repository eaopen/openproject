// SPDX-License-Identifier: GPL-3.0-only
const net = require("node:net");
const path = require("node:path");
(async () => {
  const chrome = (await import("@sparticuz/chromium")).default;
  process.env.CHROMIUM = await chrome.executablePath();
  if (!process.env.BENCH_PASSWORD)
    throw Error("Set the synthetic BENCH_PASSWORD");
  process.env.BENCH_RESET = path.join(__dirname, "reset.cjs");

  [18086, 18087, 18085, 18088].forEach((port, i) =>
    net
      .createServer((src) => {
        const dest = net.connect(8080, "192.0.2." + (231 + i));
        src.on("error", () => dest.destroy());
        dest.on("error", () => src.destroy());
        src.pipe(dest).pipe(src);
      })
      .listen(port, "127.0.0.1")
      .unref(),
  );
  if (process.argv[2] === "check") require("./check.cjs");
  else if (process.argv[2] === "cpu") require("./cpu.cjs");
  else require("../load.cjs");
})();
