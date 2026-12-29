import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { createRequire } from "node:module";
const require = createRequire(import.meta.url);
const command = process.argv[2];
assert.ok(command);

function call(input, failure, args = []) {
  const { status, stdout, stderr, error } = spawnSync(command, args, {
    input, encoding: "utf8", maxBuffer: 10 * 1024 * 1024,
  });
  if (error) throw error;
  if (failure) {
    assert.equal(status, 2, stderr);
    assert.equal(stdout, "");
    assert.match(stderr, failure);
    return;
  }
  assert.equal(status, 0, stderr);
  assert.equal(stderr, "");
  assert.ok(stdout.endsWith("\n"));
  return JSON.parse(stdout);
}

const request = items => call(JSON.stringify(items));
const labels = ["", "✓", "0", "1 issue", "Staged <2> & 'now'", "&amp;", "\"f\"", "👩‍💻", "A\r\nB", "ᾀ αΣ", "Линк", "処理中"];
const classes = [undefined, null, "", " custom  ", "one two", "β&γ", "'<button>'"];
const attrs = [
  undefined,
  { role: "status", "aria-label": "Summary" },
  { "data-slot": "generated-chip", "data-triage": "todo", title: "✓" },
  { "data-status": "override", "aria-hidden": "true" },
  { "data-slot": null, role: "img", "data-tone": "ok", "aria-label": "\"new\" & 'open'" },
  { id: "a", dir: "rtl", lang: "ar", "data-status": null },
  { "data-badge": "approval", "data-row-action": true, "aria-hidden": false },
  { "data-cause-kind": "unknown", "data-clickable": false, "data-x_1": "" },
];
const cases = [];
for (const variant of [undefined, null, "default", "secondary", "outline", "success", "warning", "destructive", "muted"]) {
  for (const text of labels) for (const className of classes) {
    for (const attributes of attrs) cases.push({ op: "badge", text, variant, className, attributes });
  }
}
const statuses = [...new Set([
  undefined, null, "", "  ", "ok", "failed", "queued", "pending", "running", "WAITING_APPROVAL",
  "waiting-review", "cancelled", "success", "warning", "fixed", "skipped", "stopped",
  "healthy", "unknown", "draft", "ready", "constructor", "__proto__", "toString", " --- ",
  "a_ßeta", "FOO__bar", "title=<'x'>&", "ΟΣ-ΟΣΑ", "İ--i", "𐐨_𐐀", "🤝", "完成", "\ufeffRed\u3000",
  "degraded", "awaiting-human", "wedged-node", "runaway-loop", "failing", "accepted", "parked", "launching",
  "reconnecting", "quiet", "no-capacity", "done", "finished", "continued", "succeeded", "succeeded-with-failures",
  "complete", "completed", "closed", "produced", "broken", "blocked", "stalled", "failure", "error", "denied",
  "canceled", "stale", "orphaned", "active", "current", "in-progress", "inprogress", "working", "retrying",
  "streaming", "partial", "missing-tests", "missing", "waiting", "waiting-approval", "waiting-event", "waiting-timer",
  "waiting-quota", "paused", "recovering", "starting", "suspended", "open", "todo", "skipped", "  HeAlThY ", "WEDGED_NODE",
])];
for (const status of statuses) for (const label of [undefined, null, "", "✓", "Tap <here>"]) {
  for (const withDot of [undefined, true, false]) for (const attributes of attrs) {
    cases.push({ op: "status", status, label, withDot, attributes, className: classes[cases.length % classes.length] });
  }
}

for (const [name, version] of [["gui", "19.2.8"], ["smithers", "19.3.1"], ["0.33.0", "19.2.8"], ["0.35.0", "19.2.8"]]) {
  const ref = require("./reference/" + name + "/render.cjs");
  assert.equal(ref.version, version);
  assert.equal(cases.length, 16368);
  for (let i = 0; i < cases.length; i += 256) {
    const inputs = cases.slice(i, i + 256);
    const profile = { "0.33.0": "registry_033", "0.35.0": "registry_035" }[name];
    const actual = request(inputs.map(p => p.op === "status" ? { ...p, profile } : p));
    assert.equal(actual.length, inputs.length);
    inputs.forEach((props, index) => {
      assert.deepEqual(actual[index], { ok: true, value: ref.render(props) }, name + " " + JSON.stringify(props));
    });
  }
  console.log("PASS", cases.length, name, "static HTML comparisons with React", version);
}

const invalid = [
  [false, "ExpectedRequest"],
  [{ op: "status", profile: "next" }, "UnknownProfile"],
  [{ op: "badge", text: "x", attributes: { title: true } }, "ExpectedText"],
  [{}, "UnknownOperation"],
  [{ op: "badge", text: "x", variant: "red" }, "UnknownVariant"],
  [{ op: "badge", text: 2 }, "ExpectedText"],
  [{ op: "status", withDot: 1 }, "ExpectedBoolean"],
  [{ op: "badge", text: "x", asChild: true }, "UnsupportedProp"],
  [{ op: "status", attributes: [] }, "ExpectedAttributes"],
  [{ op: "status", attributes: { style: "hidden" } }, "UnsupportedAttribute"],
  [{ op: "status", attributes: { "aria-label": {} } }, "ExpectedText"],
  [{ op: "status", attributes: Object.fromEntries(Array.from({ length: 65 }, (_, i) => ["data-test" + i, ""])) }, "TooManyAttributes"],
  [{ op: "badge", text: "&".repeat(210000) }, "TooLarge"],
];
const recovery = { op: "status", status: "ok" };
const batch = request([...invalid.map(x => x[0]), recovery]);
invalid.forEach(([, message], index) => assert.deepEqual(batch[index], { ok: false, error: "TypeError", message }));
assert.deepEqual(batch.at(-1), request([recovery])[0]);
assert.deepEqual(call("[]".padEnd(1048576)), []);
call("[]".padEnd(1048577), /StreamTooLong/);
call("[", /UnexpectedEndOfInput|SyntaxError/);
call('[{"op":"badge","op":"status"}]', /DuplicateField/);
call("[".repeat(65) + "]".repeat(65), /TooDeep/);
call("[]", /JSON array/, ["bad"]);
assert.equal(request(Array(256).fill(recovery)).length, 256);
call(JSON.stringify(Array(257).fill(recovery)), /BatchTooLarge/);
assert.equal(request([recovery])[0].ok, true);
console.log("PASS per-item errors, batch limits and recovery");
