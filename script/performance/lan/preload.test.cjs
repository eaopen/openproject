// SPDX-License-Identifier: GPL-3.0-only
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const test = require("node:test");
const vm = require("node:vm");

const view = fs.readFileSync(
  path.resolve(__dirname, "../../../app/views/work_packages/index.html.erb"),
  "utf8",
);
const script = view.match(
  /nonced_javascript_tag data: \{ default_query:[^\n]+%>([\s\S]*?)<% end %>/,
)[1];

function links({ size, hash, preview, blocked, endpoint } = {}) {
  const result = [];
  const document = {
    currentScript: {
      dataset: { defaultQuery: endpoint || "/sub/api/v3/queries/default" },
    },
    documentElement: { hasAttribute: () => preview },
    createElement: () => ({}),
    head: { appendChild: (link) => result.push(link) },
  };
  const localStorage = {
    getItem(key) {
      assert.equal(key, "pagination.perPage");
      if (blocked) throw Error("Storage unavailable");
      return size;
    },
  };
  vm.runInNewContext(script, {
    URL,
    document,
    localStorage,
    location: { origin: "https://example.test", hash },
  });
  return result;
}

test("preload matches the API client and retains the installation path", () => {
  for (const size of [undefined, "50"]) {
    assert.deepEqual(links({ size }), [
      {
        rel: "preload",
        as: "fetch",
        crossOrigin: "use-credentials",
        href:
          "https://example.test/sub/api/v3/queries/default?pageSize=" +
          (size || 20),
      },
    ]);
  }
});

test("skip speculative queries when the URL or preferences are ambiguous", () => {
  for (const params of [
    { blocked: true },
    { preview: true },
    { hash: "#other" },
    { size: "-1" },
    { size: "20&foo=bar" },
    { size: "10000" },
    { endpoint: "//other.test/api/v3/queries/default" },
  ])
    assert.deepEqual(links(params), []);
});
