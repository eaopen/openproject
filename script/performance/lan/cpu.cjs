// SPDX-License-Identifier: GPL-3.0-only
const { chromium } = require("playwright");
const { login } = require("../trace.cjs");
const { strict: assert } = require("node:assert");

async function counters(session) {
  const { metrics } = await session.send("Performance.getMetrics");
  return Object.fromEntries(metrics.map(({ name, value }) => [name, value]));
}

(async () => {
  const browser = await chromium.launch({
    executablePath: process.env.CHROMIUM,
  });
  try {
    for (const port of [18085, 18088]) {
      const { page } = await login(browser, port);
      const session = await page.context().newCDPSession(page);
      await session.send("Performance.enable");
      for (let i = 0; i <= 5; i++) {
        await page.waitForLoadState("networkidle");
        const before = await counters(session);
        await page.goto("/work_packages", { waitUntil: "domcontentloaded" });
        await page.waitForFunction(() => window.firstRow > 0);
        const after = await counters(session);
        const timings = await page.evaluate(() => {
          const calls = performance
            .getEntriesByType("resource")
            .filter(
              (e) => new URL(e.name).pathname === "/api/v3/queries/default",
            );
          return {
            firstRow: Math.round(window.firstRow),
            queries: calls.length,
          };
        });
        assert.equal(timings.queries, 1);
        for (const key of [
          "ScriptDuration",
          "LayoutDuration",
          "RecalcStyleDuration",
          "TaskDuration",
        ]) {
          timings[key] = Math.round(1000 * (after[key] - before[key]));
          assert.ok(timings[key] >= 0);
        }
        console.log(JSON.stringify({ port, round: i, ...timings }));
      }
      await page.context().close();
    }
  } finally {
    await browser.close();
  }
})().catch((e) => {
  console.error(e);
  process.exitCode = 1;
});
