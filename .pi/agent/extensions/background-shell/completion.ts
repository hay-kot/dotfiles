import { stripVTControlCharacters } from "node:util";
import { type MessageRenderer } from "@earendil-works/pi-coding-agent";
import {
  mixColors,
  MouseRegion,
  Text,
  truncateToWidth,
} from "@earendil-works/pi-tui";

export interface CompletedJob {
  id?: string;
  status?: string;
  path?: string;
  summary?: string;
  // Data for a program that reads the session, such as ktrlr. Older messages lack it.
  exitCode?: number | null;
  startedAt?: number;
  endedAt?: number;
}

// Messages persisted before batching carry a single job's status and summary
// at the top level, so resumed sessions still need that shape.
export interface CompletionDetails extends CompletedJob {
  jobs?: CompletedJob[];
}

const FAILED = new Set(["failed", "timed_out"]);

function oneLine(text: string) {
  return stripVTControlCharacters(text).replace(/[\s\x00-\x1f\x7f]+/g, " ");
}

function statusColor(status?: string) {
  if (status && FAILED.has(status)) return "error" as const;
  if (status === "killed") return "warning" as const;
  return "success" as const;
}

function tally(jobs: CompletedJob[]) {
  const counts = new Map<string, number>();
  for (const job of jobs) {
    const status = job.status ?? "completed";
    counts.set(status, (counts.get(status) ?? 0) + 1);
  }
  return [...counts].map(([status, count]) => `${count} ${status}`).join(", ");
}

export function createCompletionRenderer(): MessageRenderer<CompletionDetails> {
  // Pi rebuilds message components on invalidation, including after mouse input.
  const states = new WeakMap<object, { expanded: boolean; global: boolean }>();
  return (message, options, theme) => {
    let state = states.get(message);
    if (!state) {
      state = { expanded: options.expanded, global: options.expanded };
      states.set(message, state);
    } else if (state.global !== options.expanded) {
      state.expanded = options.expanded;
      state.global = options.expanded;
    }
    const expansion = state;
    const content = stripVTControlCharacters(
      typeof message.content === "string"
        ? message.content
        : message.content
            .filter((block) => block.type === "text")
            .map((block) => block.text)
            .join("\n"),
    )
      .replace(/\r\n?/g, "\n")
      .replace(/\t/g, "  ")
      .replace(/[\x00-\x08\x0b-\x1f\x7f]/g, "");
    const details = message.details;
    const jobs: CompletedJob[] = details?.jobs?.length
      ? details.jobs
      : [
          {
            status: details?.status,
            summary:
              details?.summary ??
              content.split("\n")[1] ??
              "Background shell finished",
          },
        ];
    const worst = jobs.some((job) => job.status && FAILED.has(job.status))
      ? "failed"
      : jobs.some((job) => job.status === "killed")
        ? "killed"
        : "completed";
    const background =
      worst === "completed"
        ? "toolSuccessBg"
        : mixColors(
            theme.colors.toolPendingBg,
            theme.colors.toolErrorBg,
            0.4,
            "srgb",
          );

    function summaryLines() {
      const marker = theme.fg(
        statusColor(worst),
        expansion.expanded ? "v" : ">",
      );
      if (jobs.length === 1)
        return [
          `${marker} ${theme.fg("toolTitle", theme.bold(oneLine(jobs[0]!.summary ?? "")))}`,
        ];
      return [
        `${marker} ${theme.fg("toolTitle", theme.bold(`${jobs.length} background shells finished`))} ${theme.fg("dim", tally(jobs))}`,
        ...jobs.map(
          (job) =>
            `  ${theme.fg(statusColor(job.status), "*")} ${theme.fg("toolTitle", oneLine(job.summary ?? job.id ?? ""))}`,
        ),
      ];
    }

    return new MouseRegion(
      {
        render(width) {
          const padding = Math.min(
            options.outputPad,
            Math.max(0, Math.floor((width - 1) / 2)),
          );
          const contentWidth = Math.max(1, width - padding * 2);
          const lines = summaryLines().map((line) =>
            truncateToWidth(line, contentWidth),
          );
          if (expansion.expanded)
            lines.push("", theme.fg("toolOutput", content));
          return new Text(lines.join("\n"), padding, 0, (line) =>
            theme.style(line, { bg: background }),
          )
            .render(width)
            .map((line) => truncateToWidth(line, width));
        },
        invalidate() {},
      },
      (event) => {
        if (
          event.type !== "click" ||
          event.button !== "left" ||
          event.y < 0 ||
          event.y >= summaryLines().length
        )
          return undefined;
        expansion.expanded = !expansion.expanded;
        return { handled: true, render: true };
      },
    );
  };
}
