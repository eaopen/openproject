// SPDX-License-Identifier: GPL-3.0-only
const { chromium } = require("playwright"),
  { login } = require("../trace.cjs");
(async () => {
  const browser = await chromium.launch({
    executablePath: process.env.CHROMIUM,
  });
  try {
    const { page } = await login(browser, 18088);
    for (const [size, path] of [
      [20, ""],
      [50, ""],
      [20, "?offset=1"],
    ]) {
      await page.evaluate(
        (n) =>
          n === 20
            ? localStorage.removeItem("pagination.perPage")
            : localStorage.setItem("pagination.perPage", n),
        size,
      );
      const calls = [];
      const track = (r) => {
        if (r.url().includes("/queries/default"))
          calls.push([r.url(), r.resourceType()]);
      };
      page.on("request", track);
      await page.goto("/work_packages" + path, {
        waitUntil: "domcontentloaded",
      });
      await page.waitForFunction(() => window.firstRow > 0);
      await page.waitForLoadState("networkidle");
      page.off("request", track);
      console.log(
        size,
        path,
        calls,
        await page.locator(".wp-table--row").count(),
      );
      if (
        calls.length !== 1 ||
        !calls[0][0].endsWith("pageSize=" + size) ||
        calls[0][1] !== (path ? "xhr" : "other")
      )
        throw Error("unexpected request");
    }
  } finally {
    await browser.close();
  }
})().catch((e) => {
  console.error(e);
  process.exitCode = 1;
});
