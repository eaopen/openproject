// SPDX-License-Identifier: GPL-3.0-only
const { chromium } = require("playwright");
const assert = require("node:assert/strict");

async function login(browser, port, user = "benchreader") {
  const page = await browser.newPage({baseURL: "http://127.0.0.1:" + port});
  await page.goto("/login", {waitUntil:"domcontentloaded"});
  await page.fill("#username",user);
  await page.fill("#password",process.env.BENCH_PASSWORD);
  await page.press("#password","Enter");
  await page.waitForURL(url => !url.pathname.includes("login"), {waitUntil:"domcontentloaded"});
  await page.addInitScript(() => {
    performance.setResourceTimingBufferSize(4000);
    window.busy = [];
    new PerformanceObserver(list => window.busy.push(...list.getEntries().map(e => [e.startTime,e.duration])))
      .observe({type:"longtask",buffered:true});
    const tick = () => {
      const row = document.querySelector(".wp-table--row");
      if (row?.offsetWidth && row.innerText.trim()) {
        requestAnimationFrame(() => { window.firstRow = performance.now(); });
      } else requestAnimationFrame(tick);
    };
    requestAnimationFrame(tick);
  });
  return {page,port,user};
}

async function sample({page,port,user}, round, mode = "single") {
  const ids = {};
  const record = r => {
    const url = new URL(r.url());
    if (url.pathname.startsWith("/api/") || r.request().resourceType() === "document")
      ids[url.pathname + url.search] = r.headers()["x-request-id"];
  };
  if (mode === "single") await page.waitForLoadState("networkidle");
  page.on("response",record);
  const query = page.waitForResponse(r => new URL(r.url()).pathname === "/api/v3/queries/default");
  const res = await page.goto("/work_packages", {waitUntil:"domcontentloaded",timeout:60000});
  assert.equal(res.status(),200);
  await page.waitForFunction(() => window.firstRow > 0, null, {timeout:60000});
  const data = await page.evaluate(() => {
    const n = performance.getEntriesByType("navigation")[0];
    const resources = performance.getEntriesByType("resource").filter(e => e.responseEnd <= firstRow);
    const api = resources.filter(e => e.name.includes("/api/")).map(e => {
      const u = new URL(e.name);
      return [u.pathname+u.search, e.startTime,e.responseStart,e.responseEnd,e.transferSize];
    });
    return {firstRow, ttfb:n.responseStart, html:n.responseEnd, dom:n.domContentLoadedEventEnd,
      busy: window.busy.reduce((s,[t,d]) => s+Math.max(0,Math.min(d,firstRow-t)),0),
      resources:resources.length,bytes:resources.reduce((s,e)=>s+e.transferSize,0),api};
  });
  page.off("response",record);
  const response = await query;
  assert.equal(response.status(),200);
  const items = (await response.json())._embedded.results._embedded.elements;
  assert.ok(items.length > 0 && !items.some(item => item.subject.startsWith("Restricted ")));
  assert.ok(!(await page.locator("body").innerText()).includes("Restricted "));
  for (const entry of data.api) {
    entry.push(ids[entry[0]]);
    entry[0] = entry[0].split("?")[0];
  }
  console.log(JSON.stringify({port,round,mode,user,count:items.length,id:res.headers()["x-request-id"],...data},(_,v) =>
    typeof v === "number" ? Math.round(v) : v));
}

module.exports = {login, sample};
if (require.main === module) (async () => {
  const browser = await chromium.launch({executablePath:process.env.CHROMIUM});
  try {
    const tests = [];
    for(const port of process.argv.slice(2).map(Number)) tests.push(await login(browser,port));
    for(let round=0; round<=Number(process.env.ROUNDS || 9); round++) {
      for (const test of tests) await sample(test,round);
      tests.push(tests.shift());
    }
  } finally { await browser.close(); }
})().catch(e => {console.error(e);process.exitCode=1;});
