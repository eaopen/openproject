// SPDX-License-Identifier: GPL-3.0-only
const { chromium } = require("playwright");
const { execFileSync } = require("node:child_process");
const { login, sample } = require("./trace.cjs");

(async () => {
  const browser = await chromium.launch({executablePath:process.env.CHROMIUM});
  try {
    const tests = [];
    const users = process.argv.includes("concurrent") ? ["benchreader", "benchreader2", "benchreader3"] : ["benchreader"];
    for (const port of [18086,18087,18085,18088]) {
      const group = [];
      for (const user of users) group.push(await login(browser,port,user));
      tests.push(group);
    }
    for (const mode of process.argv.slice(2)) {
      const rounds = {pilot:3, warm:20, cold:5, concurrent:7}[mode];
      if (!Number.isInteger(rounds)) throw Error("Unknown scenario");
      for (let i = 0; i <= rounds; i++) {
        for (const group of tests) {
          const batch = mode === "concurrent" ? group : group.slice(0,1);
          await Promise.all(batch.map(({page}) => page.waitForLoadState("networkidle")));
          if (mode === "cold") execFileSync(process.env.BENCH_RESET,[String(group[0].port)]);
          await Promise.all(batch.map(test => sample(test,i,mode)));
          await Promise.all(batch.map(({page}) => page.waitForLoadState("networkidle")));
        }
        tests.push(tests.shift());
      }
    }
  } finally { await browser.close(); }
})().catch(e => {console.error(e);process.exitCode=1;});
