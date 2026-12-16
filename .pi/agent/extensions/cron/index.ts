/**
 * CronCreate / CronList / CronDelete for pi: prompts on a 5-field cron
 * schedule, sent to this chat when it is idle.
 *
 * The names and parameters match Claude Code's cron tools, so a skill or a
 * workspace doctrine that says "CronCreate" (the ktrlr orchestrator's
 * heartbeat, for one) works unchanged in either harness.
 *
 * Unlike Claude Code's session-only jobs, these survive an extension reload,
 * a compaction and a restart of the same session: jobs are saved per session
 * id under ~/.pi/agent/cron/ and restored on session_start. Recurring jobs
 * expire 7 days after they were created, as Claude Code's do. A fire that
 * comes while the chat is busy is queued as a follow-up, not dropped.
 */

import {
  mkdirSync,
  readFileSync,
  renameSync,
  rmSync,
  writeFileSync,
} from "node:fs";
import { homedir } from "node:os";
import { join } from "node:path";
import type {
  ExtensionAPI,
  ExtensionContext,
} from "@earendil-works/pi-coding-agent";
import { Type } from "typebox";
import { parseCron } from "./cron.ts";

const TICK_MS = 15_000;
const MAX_AGE_MS = 7 * 24 * 60 * 60 * 1000;
const MAX_JOBS = 20;
const STORE_DIR = join(homedir(), ".pi", "agent", "cron");

type SavedJob = {
  id: string;
  cron: string;
  prompt: string;
  recurring: boolean;
  createdAt: number;
  lastMinute?: number;
};
type Job = SavedJob & { match: (d: Date) => boolean };

export default function cronExtension(pi: ExtensionAPI) {
  const jobs = new Map<string, Job>();
  let ctxRef: ExtensionContext | undefined;
  let storeFile: string | undefined;
  let tick: ReturnType<typeof setInterval> | undefined;

  function newId(): string {
    let n = jobs.size + 1;
    while (jobs.has(`cron-${n}`)) n++;
    return `cron-${n}`;
  }

  function save() {
    if (!storeFile) return;
    const saved: SavedJob[] = [...jobs.values()].map(
      ({ match: _match, ...job }) => job,
    );
    if (saved.length === 0) {
      rmSync(storeFile, { force: true });
      return;
    }
    mkdirSync(STORE_DIR, { recursive: true });
    const tmp = `${storeFile}.tmp`;
    writeFileSync(tmp, JSON.stringify(saved, null, 2));
    renameSync(tmp, storeFile);
  }

  function restore() {
    jobs.clear();
    if (!storeFile) return;
    let saved: SavedJob[];
    try {
      saved = JSON.parse(readFileSync(storeFile, "utf8"));
    } catch {
      return;
    }
    const now = Date.now();
    for (const job of saved) {
      if (job.recurring && now - job.createdAt > MAX_AGE_MS) continue;
      try {
        jobs.set(job.id, { ...job, match: parseCron(job.cron) });
      } catch {
        // A job saved by an older parser that no longer parses is dropped.
      }
    }
    save();
  }

  function deliver(prompt: string) {
    const ctx = ctxRef;
    if (!ctx) return;
    if (ctx.isIdle()) pi.sendUserMessage(prompt);
    else pi.sendUserMessage(prompt, { deliverAs: "followUp" });
  }

  function onTick() {
    const now = new Date();
    const minute = Math.floor(now.getTime() / 60_000);
    let changed = false;
    for (const job of [...jobs.values()]) {
      if (job.recurring && now.getTime() - job.createdAt > MAX_AGE_MS) {
        jobs.delete(job.id);
        changed = true;
        continue;
      }
      if (job.lastMinute === minute || !job.match(now)) continue;
      job.lastMinute = minute;
      changed = true;
      deliver(job.prompt);
      if (!job.recurring) jobs.delete(job.id);
    }
    if (changed) save();
  }

  pi.on("session_start", async (_event, ctx) => {
    ctxRef = ctx;
    const id = ctx.sessionManager.getSessionId();
    // An ephemeral session has no id to key a store by; its jobs live in memory only.
    storeFile = id ? join(STORE_DIR, `${id}.json`) : undefined;
    restore();
    tick ??= setInterval(onTick, TICK_MS);
  });

  pi.on("session_shutdown", async () => {
    if (tick) clearInterval(tick);
    tick = undefined;
    ctxRef = undefined;
  });

  pi.registerTool({
    name: "CronCreate",
    label: "Cron create",
    description:
      "Schedule a prompt to be sent to this chat on a 5-field cron expression in local time " +
      "(minute hour day-of-month month day-of-week), for example */30 * * * * for every 30 minutes. " +
      "Recurring jobs run until deleted or for 7 days; a one-shot job (recurring: false) runs once. " +
      "Jobs survive a reload or a restart of this session. Returns the job id.",
    promptSnippet:
      "Schedule a recurring prompt for this chat on a cron expression",
    parameters: Type.Object({
      cron: Type.String({
        description: "5-field cron expression in local time, e.g. */30 * * * *",
      }),
      prompt: Type.String({
        description: "The prompt to send when the job fires",
      }),
      recurring: Type.Optional(
        Type.Boolean({
          description: "true (default): fire on every match; false: fire once",
        }),
      ),
    }),
    async execute(_toolCallId, params) {
      if (jobs.size >= MAX_JOBS) {
        throw new Error(
          `This chat already has ${MAX_JOBS} cron jobs. Delete one first (CronList, CronDelete).`,
        );
      }
      const expr = params.cron.trim();
      const match = parseCron(expr);
      const id = newId();
      jobs.set(id, {
        id,
        cron: expr,
        prompt: params.prompt,
        recurring: params.recurring ?? true,
        createdAt: Date.now(),
        match,
      });
      save();
      return {
        content: [{ type: "text", text: `Scheduled ${id} (${expr}).` }],
        details: { id },
      };
    },
  });

  pi.registerTool({
    name: "CronList",
    label: "Cron list",
    description: "List this chat's cron jobs from CronCreate.",
    promptSnippet: "List this chat's cron jobs",
    parameters: Type.Object({}),
    async execute() {
      const rows = [...jobs.values()].map((j) => {
        const expires = j.recurring
          ? `expires ${new Date(j.createdAt + MAX_AGE_MS).toISOString().slice(0, 16)}Z`
          : "once";
        return `${j.id}  ${j.cron}  ${expires}  ${j.prompt}`;
      });
      return {
        content: [
          {
            type: "text",
            text: rows.length ? rows.join("\n") : "No cron jobs.",
          },
        ],
        details: {
          jobs: [...jobs.values()].map(({ match: _match, ...job }) => job),
        },
      };
    },
  });

  pi.registerTool({
    name: "CronDelete",
    label: "Cron delete",
    description: "Delete a cron job by the id CronCreate returned.",
    promptSnippet: "Delete one of this chat's cron jobs",
    parameters: Type.Object({
      id: Type.String({ description: "Job id from CronCreate or CronList" }),
    }),
    async execute(_toolCallId, params) {
      const found = jobs.delete(params.id);
      if (found) save();
      return {
        content: [
          {
            type: "text",
            text: found ? `Deleted ${params.id}.` : `No cron job ${params.id}.`,
          },
        ],
        details: { deleted: found },
      };
    },
  });
}
