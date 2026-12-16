import assert from "node:assert/strict";
import { existsSync, mkdtempSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import test from "node:test";

// The extension keeps its store under $HOME; point it at a temp dir before the
// module loads so tests never touch the real ~/.pi.
process.env.HOME = mkdtempSync(join(tmpdir(), "pi-cron-test-"));
const { harness, load } = await import("./runtime.mjs");
const { parseCron } = await load(".pi/agent/extensions/cron/cron.ts");
const store = join(process.env.HOME, ".pi/agent/cron/test-session.json");

const at = (y, mo, d, h, mi) => new Date(y, mo - 1, d, h, mi);

test("parseCron matches steps, ranges, lists and day fields", () => {
  const every30 = parseCron("*/30 * * * *");
  assert.equal(every30(at(2026, 12, 9, 10, 0)), true);
  assert.equal(every30(at(2026, 12, 9, 10, 30)), true);
  assert.equal(every30(at(2026, 12, 9, 10, 15)), false);

  const weekdays9 = parseCron("0 9 * * 1-5");
  assert.equal(weekdays9(at(2026, 12, 14, 9, 0)), true); // Monday
  assert.equal(weekdays9(at(2026, 12, 13, 9, 0)), false); // Sunday

  const sunday = parseCron("0 8 * * 7");
  assert.equal(sunday(at(2026, 12, 13, 8, 0)), true);

  assert.throws(() => parseCron("* * * *"), /5 fields/);
  assert.throws(() => parseCron("61 * * * *"), /bad cron field/);
});

async function setup(t) {
  rmSync(store, { force: true });
  t.mock.timers.enable({
    apis: ["setInterval", "Date"],
    now: at(2026, 12, 16, 10, 0).getTime(),
  });
  const h = await harness(".pi/agent/extensions/cron/index.ts");
  await h.emit("session_start", { reason: "startup" });
  t.after(() => h.emit("session_shutdown", { reason: "quit" }));
  return h;
}

const call = (h, name, params = {}) =>
  h.tools.get(name).execute("call-1", params);
// Step the clock the way a real one moves: one 15s cron tick at a time.
const advanceMinutes = (t, n) => {
  for (let i = 0; i < n * 4; i++) t.mock.timers.tick(15_000);
};

test("a recurring job fires once per matching minute and is saved", async (t) => {
  const h = await setup(t);
  const created = await call(h, "CronCreate", {
    cron: "*/30 * * * *",
    prompt: "Run the pass",
  });
  assert.match(created.content[0].text, /Scheduled cron-1/);
  assert.equal(JSON.parse(readFileSync(store, "utf8")).length, 1);

  advanceMinutes(t, 1); // 10:00 -> 10:01: the 10:00 minute matched once
  assert.deepEqual(
    h.prompts.map((p) => p.content),
    ["Run the pass"],
  );

  advanceMinutes(t, 29); // through 10:30
  assert.equal(h.prompts.length, 2);

  const listed = await call(h, "CronList");
  assert.match(
    listed.content[0].text,
    /cron-1 {2}\*\/30 \* \* \* \* {2}expires/,
  );
});

test("a one-shot job fires once and is removed", async (t) => {
  const h = await setup(t);
  await call(h, "CronCreate", {
    cron: "1 10 * * *",
    prompt: "Once",
    recurring: false,
  });
  advanceMinutes(t, 3);
  assert.deepEqual(
    h.prompts.map((p) => p.content),
    ["Once"],
  );
  assert.match((await call(h, "CronList")).content[0].text, /No cron jobs/);
  assert.equal(existsSync(store), false);
});

test("a fire while the chat is busy is queued as a follow-up", async (t) => {
  const h = await setup(t);
  h.ctx.isIdle = () => false;
  await call(h, "CronCreate", { cron: "* * * * *", prompt: "Busy" });
  advanceMinutes(t, 1);
  assert.equal(h.prompts[0].options?.deliverAs, "followUp");
});

test("jobs survive a reload of the same session, and delete persists", async (t) => {
  const h = await setup(t);
  await call(h, "CronCreate", { cron: "*/30 * * * *", prompt: "Keep me" });
  await h.emit("session_shutdown", { reason: "reload" });

  const again = await harness(".pi/agent/extensions/cron/index.ts");
  await again.emit("session_start", { reason: "reload" });
  t.after(() => again.emit("session_shutdown", { reason: "quit" }));
  assert.match(
    (await call(again, "CronList")).content[0].text,
    /cron-1 .* Keep me/,
  );

  const deleted = await call(again, "CronDelete", { id: "cron-1" });
  assert.equal(deleted.details.deleted, true);
  assert.equal(existsSync(store), false);
});

test("recurring jobs expire after 7 days", async (t) => {
  const h = await setup(t);
  await call(h, "CronCreate", { cron: "0 12 * * *", prompt: "Daily" });
  advanceMinutes(t, 8 * 24 * 60);
  const fired = h.prompts.length;
  assert.ok(fired >= 6 && fired <= 7, `fired ${fired} times in 7 days`);
  assert.match((await call(h, "CronList")).content[0].text, /No cron jobs/);
});
