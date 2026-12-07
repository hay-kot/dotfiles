---
name: memory
description: Recall and save long-lived memories in the ktrl daemon (`ktrl memory`) across every scope -- the person's own preferences, an agent workspace, a repository, a project, or global. Use at the start of non-trivial work to recall what applies, and to save a lesson only when it is important and will hold for future sessions.
---

# Memory

The ktrl daemon keeps memories: short, durable lessons that future agents recall. Use them lightly. A memory is worth saving only when a future session would go wrong without it. Most sessions should save nothing.

## Recall

At the start of non-trivial work, recall once:

```sh
ktrl memory recall                          # this session's or chat's chain, ranked
ktrl memory recall --query "inbox workflows" # add words about the work
ktrl memory show <id>                       # read one in full
```

Recall builds the scope chain for you, narrowest first:

- In a coding session: `repo/<owner>/<name>`, its `project/` tags, then global. It ranks memories about the files the branch changed first.
- In a workspace chat: `workspace/<key>`, then global.
- The person's own scope `user/hayden` joins every chain.

Add `--scope <scope>` for a scope outside the chain, such as another repo the work touches. Recall answers titles only, so read a memory before you rely on it.

When a recalled memory is wrong or stale, fix it. Give it feedback (`ktrl memory feedback <id>`), edit it (`ktrl memory edit <id>`), or retire it (`ktrl memory retire <id>`). Do not save a second memory that contradicts the first.

## What deserves a memory

Save one when all of these hold:

- It is important. Getting it wrong costs real time, breaks something, or goes against what the person clearly wants.
- It is durable. It still holds next week, not just for this task.
- It is not already written down. If the repo's docs, AGENTS.md or a config comment say it, leave it there. A memory does not repeat the code.

Good memories:

- A preference the person stated or corrected you on more than once ("Keep inbox folders by project, not by source").
- A hazard that is not obvious from the code ("The daemon has no route to the LAN until macOS grants Local Network").
- A convention or decision with a reason that would otherwise be lost.

Do not save:

- Progress, task state or what you did this session. Use `ktrl task` or the conversation for that.
- Anything you guessed or have not confirmed.
- Secrets. The daemon refuses anything that looks like a key, token or password.
- One memory per small step. One good memory beats five thin ones.

If you are not sure it is worth saving, it is not. When the person asks you to remember something, save it.

## Pick the scope

| Scope | For | Example |
|---|---|---|
| `user` | The person's own preferences that hold everywhere. Add `--visibility private`. | How they like PRs written |
| `workspace/<key>` | One agent workspace and its chats. The default in a chat. | How this workspace's config is laid out |
| `repo/<owner>/<name>` | One repository. The default in a coding session. Add `--path` globs when it is about certain files. | A build quirk in one package |
| `project/<name>` | Several repos that share a project tag. | A deploy rule across a service's repos |
| `global` | True for every repo and workspace, and not about the person. Rare. | |

A chat has no scope of its own. A lesson from a chat goes to its workspace, or to `user` when it is about the person.

## Save

```sh
ktrl memory add "Fold renovate inboxes; the person reads them weekly" \
  --kind convention --scope user --visibility private \
  --body "Asked twice to keep renovate inboxes out of the way. Collapse their folders when you add new ones."

ktrl memory add "Run svx up before the web e2e tests" \
  --kind hazard --path "web/e2e/**" \
  --body "The tests expect the API on :8080. Without svx they fail with ECONNREFUSED, which looks like a code fault." \
  --cite "web/e2e/setup.ts:baseURL: 'http://localhost:8080'"
```

- The title is one line an agent can act on, at most 120 characters. It is what a recall shows.
- Keep the body to a few sentences. Say why, not only what. Link a Drive document for more (`--link source:drive:...`).
- `--kind` is one of `lesson` (default), `hazard`, `convention`, `fact` or `pr`.
- `--cite PATH:QUOTE` ties a repo memory to a line of code, so recall marks it stale when that line goes away.
- `--link source:pr:owner/repo#123` records where it came from.

After you save one, tell the person in one line what you saved and its scope, so they can remove it.
