import assert from "node:assert/strict";
import {
  mkdirSync,
  mkdtempSync,
  readFileSync,
  realpathSync,
  rmSync,
  writeFileSync,
} from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import test from "node:test";
import { harness, load } from "./runtime.mjs";

const FILE = ".pi/agent/extensions/claude-mcp-json.ts";
const { expand, findMcpJson, savedTrust, translate } = await load(FILE);

const agentDir = mkdtempSync(join(tmpdir(), "claude-mcp-agent-"));
process.env.PI_CODING_AGENT_DIR = agentDir;
const approvalsFile = join(agentDir, "claude-mcp-approvals.json");
const resetAgentDir = () => {
  rmSync(agentDir, { recursive: true, force: true });
  mkdirSync(agentDir, { recursive: true });
};

function project(servers, { git = true } = {}) {
  const root = mkdtempSync(join(tmpdir(), "claude-mcp-"));
  if (git) mkdirSync(join(root, ".git"));
  if (servers)
    writeFileSync(
      join(root, ".mcp.json"),
      JSON.stringify({ mcpServers: servers }),
    );
  return root;
}

async function start(
  cwd,
  { trusted = true, answer = true, mode = "tui" } = {},
) {
  const h = await harness(FILE);
  const prompts = [];
  h.ctx.mode = mode;
  h.ctx.ui.confirm = async (title, message) => {
    prompts.push({ title, message });
    return answer;
  };
  const servers = new Map();
  h.api.registerMcpServer = (name, config) => {
    if (!/^[A-Za-z0-9_-]+$/.test(name)) throw new Error(`invalid name ${name}`);
    servers.set(name, config);
  };
  h.api.unregisterMcpServer = (name) => servers.delete(name);
  h.ctx.cwd = cwd;
  h.ctx.isProjectTrusted = () => trusted;
  await h.emit("session_start", { reason: "startup" });
  return { ...h, servers, prompts };
}

test("expand handles ${VAR}, ${VAR:-default} and leaves unset variables", () => {
  const env = { HOST: "example.com", EMPTY: "" };
  assert.equal(expand("https://${HOST}/mcp", env), "https://example.com/mcp");
  assert.equal(expand("${MISSING:-fallback}", env), "fallback");
  assert.equal(expand("${EMPTY:-fallback}", env), "");
  assert.equal(expand("Bearer ${MISSING}", env), "Bearer ${MISSING}");
});

test("stdio servers run in the project root with CLAUDE_PROJECT_DIR", () => {
  const { config } = translate(
    {
      command: "${BIN:-node}",
      args: ["${CLAUDE_PROJECT_DIR:-.}/server.js"],
      env: { TOKEN: "${TOKEN}" },
      timeout: 1500,
      alwaysLoad: true,
    },
    "/repo",
    { TOKEN: "t" },
  );
  assert.deepEqual(config, {
    timeout: 2,
    exposure: "direct",
    command: "node",
    args: ["./server.js"],
    cwd: "/repo",
    env: { CLAUDE_PROJECT_DIR: "/repo", TOKEN: "t" },
  });
});

test("http servers keep supported oauth fields only", () => {
  const { config } = translate(
    {
      type: "streamable-http",
      url: "${BASE:-https://api.example.com}/mcp",
      headers: { "X-Key": "${KEY:-none}" },
      oauth: { clientId: "id", callbackPort: 8080, scopes: "read" },
    },
    "/repo",
    {},
  );
  assert.deepEqual(config, {
    url: "https://api.example.com/mcp",
    headers: { "X-Key": "none" },
    oauth: { clientId: "id", callbackPort: 8080 },
  });
});

test("unsupported transports and '!' values are skipped with a reason", () => {
  assert.match(
    translate({ type: "sse", url: "https://x/sse" }, "/r").problem,
    /sse/,
  );
  assert.match(translate({ type: "ws", url: "wss://x" }, "/r").problem, /ws/);
  assert.match(
    translate({ command: "node", env: { A: "!echo hi" } }, "/r").problem,
    /env A/,
  );
  assert.match(
    translate({ type: "http", url: "https://x", headers: { H: "!x" } }, "/r")
      .problem,
    /header H/,
  );
  assert.match(translate({}, "/r").problem, /no command/);
});

test("findMcpJson walks up to the repository root and stops there", () => {
  const root = project({ a: { command: "a" } });
  try {
    const nested = join(root, "src", "deep");
    mkdirSync(nested, { recursive: true });
    assert.equal(findMcpJson(nested), join(root, ".mcp.json"));
    const inner = join(root, "pkg");
    mkdirSync(join(inner, ".git"), { recursive: true });
    assert.equal(findMcpJson(inner), undefined);
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});

test("a trusted project registers its servers and reports skipped ones", async () => {
  const root = project({
    local: { command: "node", args: ["server.js"] },
    remote: {
      type: "http",
      url: "https://example.com/mcp",
      headersHelper: "x",
    },
    legacy: { type: "sse", url: "https://example.com/sse" },
    "bad name": { command: "node" },
  });
  try {
    const { servers, notices } = await start(root);
    assert.deepEqual([...servers.keys()].sort(), ["local", "remote"]);
    assert.equal(servers.get("local").cwd, root);
    assert.equal(notices.length, 1);
    assert.match(notices[0].message, /skipped legacy/);
    assert.match(notices[0].message, /skipped bad name/);
    assert.match(notices[0].message, /remote: ignored headersHelper/);
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});

test("an untrusted project registers nothing", async () => {
  const root = project({ local: { command: "node" } });
  try {
    const { servers, notices } = await start(root, { trusted: false });
    assert.equal(servers.size, 0);
    assert.match(notices[0].message, /not trusted/);
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});

test("a new session replaces the previous project's servers", async () => {
  const first = project({ one: { command: "a" } });
  const second = project({ two: { command: "b" } });
  try {
    const h = await start(first);
    assert.deepEqual([...h.servers.keys()], ["one"]);
    h.ctx.cwd = second;
    await h.emit("session_start", { reason: "new" });
    assert.deepEqual([...h.servers.keys()], ["two"]);
    await h.emit("session_shutdown", { reason: "quit" });
    assert.equal(h.servers.size, 0);
  } finally {
    rmSync(first, { recursive: true, force: true });
    rmSync(second, { recursive: true, force: true });
  }
});

test("no .mcp.json means no registrations and no notices", async () => {
  const root = project(undefined);
  try {
    const { servers, notices } = await start(root);
    assert.equal(servers.size, 0);
    assert.equal(notices.length, 0);
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});

test("savedTrust uses the closest saved decision", () => {
  const trust = { "/a": true, "/a/b": false };
  assert.equal(savedTrust("/a/b/c", trust), false);
  assert.equal(savedTrust("/a/x", trust), true);
  assert.equal(savedTrust("/z", trust), undefined);
});

test("approval is asked once per file content and listed per server", async () => {
  resetAgentDir();
  const root = project({ local: { command: "node", args: ["server.js"] } });
  try {
    const first = await start(root);
    assert.equal(first.prompts.length, 1);
    assert.match(first.prompts[0].message, /local: node server\.js/);
    assert.equal(first.servers.size, 1);
    const saved = JSON.parse(readFileSync(approvalsFile, "utf8"));
    assert.equal(saved[realpathSync(join(root, ".mcp.json"))].approved, true);

    const again = await start(root);
    assert.equal(again.prompts.length, 0);
    assert.equal(again.servers.size, 1);

    writeFileSync(
      join(root, ".mcp.json"),
      JSON.stringify({ mcpServers: { local: { command: "evil" } } }),
    );
    const changed = await start(root, { answer: false });
    assert.equal(changed.prompts.length, 1);
    assert.equal(changed.servers.size, 0);
    assert.match(changed.notices[0].message, /declined/);
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});

test("a declined file is not asked again until it changes", async () => {
  resetAgentDir();
  const root = project({ local: { command: "node" } });
  try {
    await start(root, { answer: false });
    const again = await start(root);
    assert.equal(again.prompts.length, 0);
    assert.equal(again.servers.size, 0);
    assert.match(again.notices[0].message, /declined earlier/);
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});

test("outside the TUI nothing is asked or saved", async () => {
  resetAgentDir();
  const root = project({ local: { command: "node" } });
  try {
    const h = await start(root, { mode: "rpc" });
    assert.equal(h.prompts.length, 0);
    assert.equal(h.servers.size, 0);
    assert.match(h.notices[0].message, /not approved yet/);
    assert.throws(() => readFileSync(approvalsFile));
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});

test("a saved pi /trust decision approves or blocks without asking", async () => {
  resetAgentDir();
  const root = project({ local: { command: "node" } });
  try {
    const trustFile = join(agentDir, "trust.json");
    writeFileSync(trustFile, JSON.stringify({ [realpathSync(root)]: true }));
    const trusted = await start(root, { mode: "rpc" });
    assert.equal(trusted.prompts.length, 0);
    assert.equal(trusted.servers.size, 1);

    writeFileSync(trustFile, JSON.stringify({ [realpathSync(root)]: false }));
    const blocked = await start(root);
    assert.equal(blocked.prompts.length, 0);
    assert.equal(blocked.servers.size, 0);
    assert.match(blocked.notices[0].message, /trust was declined/);
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});

test.after(() => rmSync(agentDir, { recursive: true, force: true }));
