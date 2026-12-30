// SPDX-License-Identifier: GPL-3.0-only
const { chromium, request } = require("playwright");
const assert = require("node:assert/strict");

async function run(browser, port) {
  const baseURL = "http://127.0.0.1:" + port;
  const ctx = await browser.newContext({baseURL});
  const page = await ctx.newPage();
  page.setDefaultTimeout(60000);
  const errors = [];
  page.on("response", r => { if (r.status() >= 500) errors.push(r.status()); });
  try {
    await page.goto("/login", {waitUntil: "domcontentloaded"});
    await page.fill("#username", "benchreader");
    await page.fill("#password", process.env.BENCH_PASSWORD);
    await page.press("#password", "Enter");
    await page.waitForURL(url => !url.pathname.includes("login"), {waitUntil:"domcontentloaded"});
    const api = async id => ctx.request.get("/api/v3/work_packages/" + id, {maxRedirects:0});
    assert.equal((await api(10000)).status(), 200);
    assert.ok([403,404].includes((await api(10001)).status()));
    assert.ok([401,403,404].includes((await request.newContext({baseURL}).then(c => c.get("/api/v3/work_packages/10000"))).status()));
    const times = {};
    for (const [path, selector] of [["/activity", ".op-activity-list--item-detail"], ["/work_packages", ".wp-table--row"]]) {
      const durations = [];
      for(let i=0; i<4; i++) {
        const start = performance.now();
        await page.goto(path, {waitUntil:"domcontentloaded"});
        await page.locator(selector).first().waitFor({state:"visible"});
        await page.evaluate(() => new Promise(r => requestAnimationFrame(() => requestAnimationFrame(() => r()))));
        const elapsed = Math.round(performance.now()-start);
        const text = await page.locator("body").innerText();
        assert.ok(!text.includes("Restricted "));
        if(path === "/activity") assert.ok(text.includes("Visible 10000"));
        console.log(port,path,i,elapsed);
        if(i) durations.push(elapsed);
      }
      times[path] = durations.sort((a,b) => a-b)[1];
    }
    assert.deepEqual(errors, []);
    return times;
  } catch(e) {
    console.error(page.url(), (await page.locator("body").innerText()).slice(0,320));
    throw e;
  } finally { await ctx.close(); }
}

(async () => {
  const browser = await chromium.launch({executablePath:process.env.CHROMIUM});
  try {
    const stock = await run(browser,18086);
    const previous = await run(browser,18087);
    const candidate = await run(browser,18085);
    console.log({stock,previous,candidate});
    for(const page in stock) assert.ok(candidate[page] <= Math.min(stock[page],previous[page])*1.25, page);
  } finally { await browser.close(); }
})().catch(e => {console.error(e);process.exitCode=1;});
