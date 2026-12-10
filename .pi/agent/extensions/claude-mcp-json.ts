/**
 * Loads MCP servers from a Claude Code `.mcp.json` (project scope) and
 * registers them with pi's built-in MCP support.
 *
 * Servers in pi's own `mcp.json` files win on a name clash. Like Claude Code,
 * a project's servers need approval before they start; see `approval()`.
 */
import { createHash } from "node:crypto";
import {
  existsSync,
  mkdirSync,
  readFileSync,
  realpathSync,
  writeFileSync,
} from "node:fs";
import { dirname, join } from "node:path";
import {
  getAgentDir,
  type ExtensionAPI,
  type ExtensionContext,
} from "@earendil-works/pi-coding-agent";

const FILE_NAME = ".mcp.json";
const APPROVALS_FILE = "claude-mcp-approvals.json";
const UNSUPPORTED_TYPES = new Set(["sse", "ws", "sdk"]);
const HTTP_TYPES = new Set(["http", "streamable-http"]);

interface ClaudeServer {
  type?: string;
  command?: string;
  args?: string[];
  env?: Record<string, string>;
  url?: string;
  headers?: Record<string, string>;
  headersHelper?: string;
  oauth?: { clientId?: string; callbackPort?: number; [key: string]: unknown };
  timeout?: number;
  alwaysLoad?: boolean;
}

type PiServer = Parameters<ExtensionAPI["registerMcpServer"]>[1];

interface Approval {
  sha256: string;
  approved: boolean;
}

interface Translated {
  config?: PiServer;
  problem?: string;
}

/** The nearest `.mcp.json` from `cwd` up to the repository root, if any. */
export function findMcpJson(cwd: string): string | undefined {
  let dir = cwd;
  for (;;) {
    const candidate = join(dir, FILE_NAME);
    if (existsSync(candidate)) return candidate;
    const parent = dirname(dir);
    if (existsSync(join(dir, ".git")) || parent === dir) return undefined;
    dir = parent;
  }
}

/**
 * Claude Code's expansion: `${VAR}` and `${VAR:-default}`. An unset variable
 * without a default stays as written, as Claude Code leaves it.
 */
export function expand(
  value: string,
  env: NodeJS.ProcessEnv = process.env,
): string {
  return value.replace(
    /\$\{([A-Za-z_][A-Za-z0-9_]*)(?::-([^}]*))?\}/g,
    (match, name: string, fallback: string | undefined) =>
      env[name] ?? fallback ?? match,
  );
}

function expandRecord(
  record: Record<string, string> | undefined,
  env: NodeJS.ProcessEnv,
) {
  if (!record) return undefined;
  return Object.fromEntries(
    Object.entries(record).map(([key, value]) => [key, expand(value, env)]),
  );
}

// pi runs an env or header value that starts with "!" as a shell command.
// Claude Code sends it as text, so such a server would behave differently.
function commandValue(record: Record<string, string> | undefined) {
  return Object.entries(record ?? {}).find(([, value]) =>
    value.startsWith("!"),
  )?.[0];
}

export function translate(
  server: ClaudeServer,
  projectDir: string,
  env: NodeJS.ProcessEnv = process.env,
): Translated {
  if (server.type && UNSUPPORTED_TYPES.has(server.type))
    return { problem: `type "${server.type}" is not supported by pi` };
  const base: Partial<PiServer> = {};
  if (typeof server.timeout === "number")
    base.timeout = Math.max(1, Math.ceil(server.timeout / 1000));
  if (server.alwaysLoad === true) base.exposure = "direct";

  const isHttp = server.type
    ? HTTP_TYPES.has(server.type)
    : !server.command && Boolean(server.url);
  if (isHttp) {
    if (!server.url) return { problem: "has no url" };
    const header = commandValue(server.headers);
    if (header)
      return {
        problem: `header ${header} starts with "!", which pi would run`,
      };
    const oauth =
      server.oauth &&
      Object.fromEntries(
        Object.entries({
          clientId: server.oauth.clientId,
          callbackPort: server.oauth.callbackPort,
        }).filter(([, value]) => value !== undefined),
      );
    return {
      config: {
        ...base,
        url: expand(server.url, env),
        headers: expandRecord(server.headers, env),
        oauth: oauth && Object.keys(oauth).length ? oauth : undefined,
      } as PiServer,
    };
  }

  if (server.type && server.type !== "stdio")
    return { problem: `unknown type "${server.type}"` };
  if (!server.command) return { problem: "has no command" };
  const variable = commandValue(server.env);
  if (variable)
    return { problem: `env ${variable} starts with "!", which pi would run` };
  return {
    config: {
      ...base,
      command: expand(server.command, env),
      args: server.args?.map((arg) => expand(arg, env)),
      // Claude Code starts stdio servers in the project root and sets
      // CLAUDE_PROJECT_DIR for them; servers written for it rely on both.
      cwd: projectDir,
      env: { CLAUDE_PROJECT_DIR: projectDir, ...expandRecord(server.env, env) },
    } as PiServer,
  };
}

function readJson<T>(path: string, fallback: T): T {
  try {
    return JSON.parse(readFileSync(path, "utf8")) as T;
  } catch {
    return fallback;
  }
}

/** pi's saved `/trust` decision for `dir` or its closest ancestor. */
export function savedTrust(
  dir: string,
  trust: Record<string, boolean>,
): boolean | undefined {
  for (let current = dir; ; current = dirname(current)) {
    if (current in trust) return trust[current];
    if (dirname(current) === current) return undefined;
  }
}

function describe(servers: Record<string, ClaudeServer>): string {
  return Object.entries(servers)
    .map(([name, s]) =>
      s.command
        ? `${name}: ${[s.command, ...(s.args ?? [])].join(" ")}`
        : `${name}: ${s.url ?? "(no command or url)"}`,
    )
    .join("\n");
}

/**
 * Whether the servers in `file` may start. pi asks for project trust only when
 * a folder has pi resources such as `.pi/settings.json`, so a repository whose
 * only config is `.mcp.json` counts as trusted with no prompt. A saved pi
 * `/trust` decision still counts; otherwise the person approves this exact
 * file content once in the TUI, and a changed file asks again.
 */
async function approval(
  ctx: ExtensionContext,
  file: string,
  content: string,
  servers: Record<string, ClaudeServer>,
): Promise<{ approved: boolean; reason?: string }> {
  if (!ctx.isProjectTrusted())
    return { approved: false, reason: "project is not trusted" };
  const projectDir = realpathSync(dirname(file));
  const agentDir = getAgentDir();
  const trusted = savedTrust(
    projectDir,
    readJson<Record<string, boolean>>(join(agentDir, "trust.json"), {}),
  );
  if (trusted === true) return { approved: true };
  if (trusted === false)
    return { approved: false, reason: "project trust was declined" };

  const sha256 = createHash("sha256").update(content).digest("hex");
  const approvalsPath = join(agentDir, APPROVALS_FILE);
  const approvals = readJson<Record<string, Approval>>(approvalsPath, {});
  const key = realpathSync(file);
  const saved = approvals[key];
  if (saved?.sha256 === sha256)
    return saved.approved
      ? { approved: true }
      : { approved: false, reason: "declined earlier" };

  // Only the TUI can ask. ktrlr's conversation view cancels dialogs at once,
  // and saving that cancel as a decline would hide the prompt for good.
  if (ctx.mode !== "tui")
    return {
      approved: false,
      reason: "not approved yet; start pi in a terminal here to approve it",
    };
  const approved = await ctx.ui.confirm(
    `Start the MCP servers in ${file}?`,
    `${describe(servers)}\n\nThese run with your permissions. You are asked again when the file changes.`,
  );
  approvals[key] = { sha256, approved };
  mkdirSync(agentDir, { recursive: true });
  writeFileSync(approvalsPath, `${JSON.stringify(approvals, null, 2)}\n`);
  return approved
    ? { approved: true }
    : { approved: false, reason: "declined" };
}

function ignoredFields(server: ClaudeServer): string[] {
  const fields: string[] = [];
  if (server.headersHelper) fields.push("headersHelper");
  for (const key of Object.keys(server.oauth ?? {}))
    if (key !== "clientId" && key !== "callbackPort")
      fields.push(`oauth.${key}`);
  return fields;
}

export default function claudeMcpJson(pi: ExtensionAPI) {
  let registered: string[] = [];

  function clear() {
    for (const name of registered) pi.unregisterMcpServer(name);
    registered = [];
  }

  async function load(ctx: ExtensionContext) {
    clear();
    const file = findMcpJson(ctx.cwd);
    if (!file) return;
    const warnings: string[] = [];
    const warn = (message: string) => warnings.push(message);
    let content = "";
    let servers: Record<string, ClaudeServer> = {};
    try {
      content = readFileSync(file, "utf8");
      servers = JSON.parse(content).mcpServers ?? {};
    } catch (err) {
      warn(`cannot read ${file}: ${String(err)}`);
    }
    const { approved, reason } = Object.keys(servers).length
      ? await approval(ctx, file, content, servers)
      : { approved: false, reason: undefined };
    if (!approved && reason) warn(`skipped ${file}: ${reason}`);
    if (approved) {
      const projectDir = dirname(file);
      for (const [name, server] of Object.entries(servers)) {
        const { config, problem } = translate(server, projectDir);
        if (!config) {
          warn(`skipped ${name}: ${problem}`);
          continue;
        }
        const ignored = ignoredFields(server);
        if (ignored.length) warn(`${name}: ignored ${ignored.join(", ")}`);
        try {
          pi.registerMcpServer(name, config);
          registered.push(name);
        } catch (err) {
          warn(`skipped ${name}: ${String(err)}`);
        }
      }
    }
    if (warnings.length && ctx.hasUI)
      ctx.ui.notify(`.mcp.json: ${warnings.join("; ")}`, "warning");
  }

  pi.on("session_start", (_event, ctx) => load(ctx));
  pi.on("session_shutdown", () => clear());
}
