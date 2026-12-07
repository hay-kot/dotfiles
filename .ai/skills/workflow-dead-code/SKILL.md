---
name: workflow-dead-code
description: Repo-wide (or PR or path scoped) removal of dead code, unused dependencies, and duplicate functions that grew from different attempts at the same job. Tools find candidates, the agent verifies each one, and every removal is its own commit with build and tests green. Run only when invoked directly.
argument-hint: "[global | pr [number] | paths...]"
disable-model-invocation: true
---

# Dead code

Agents rarely delete. They add a new helper next to the old one, leave the abandoned approach in place, and keep a dependency because something once imported it. This workflow removes what nothing uses and merges what does the same job twice.

Deletion beats restructuring. A good run ends with less code and nothing new.

## Scope

`$ARGUMENTS` is the scope. Resolve it to a file list before anything else and print it.

- `global` or blank -- the whole repo.
- `pr` -- files the current branch changed against its merge base with the default branch (`origin/HEAD`, else `main`), plus uncommitted changes. With a number (`pr 123`), use `gh pr diff 123 --name-only` (`tea` for Gitea) and check out that branch first.
- Anything else -- paths, packages, or globs (`internal/legacy`, `./cmd/...`, `src/utils/**`).

How the scope applies here:

- Only code inside the scope is a removal candidate.
- In `pr` scope, look for two things: code the branch added that nothing uses, and code anywhere in the repo whose last caller the branch removed. For the second, take every symbol referenced on a removed line of the diff and check whether it still has callers. Also check for new helpers that duplicate an existing one. Work on the PR's branch.
- Reachability and reference checks always run across the whole repo. Code in scope is not dead because nothing in scope calls it.
- Dependency pruning runs only when the scope holds the manifest (`go.mod`, `package.json`, `pyproject.toml`). A scoped run inside a monorepo package prunes that package's manifest.
- Duplicates count when at least one copy is in scope. If the better survivor is outside the scope, put it in T3 instead of editing out-of-scope code.

## Preconditions

- Clean tree, new branch (or the PR's branch in `pr` scope), never main.
- Build and tests pass. Record the baseline: build warnings, test count, and lint count. Refuse to start on a red build.

## 1. Find candidates with tools

Use a tool for the first pass and the agent for judgment. Don't run a tool's auto-fix blindly.

- **Go:** `deadcode -test ./...` (golang.org/x/tools/cmd/deadcode) for unreachable functions. Use an x/tools version at least as new as the repo's Go toolchain, since older ones panic on newer syntax (`go run golang.org/x/tools/cmd/deadcode@latest`). `staticcheck` U1000 for unused identifiers, unless golangci-lint already runs `unused` or `staticcheck`: then record its count as the baseline and skip it. `go mod tidy` diff for modules. deadcode misses `go:linkname`, assembly, and reflection callers, so check those by hand.
- **TS/JS:** `knip` for unused files, exports, and dependencies. Commit before any `--fix`, since it rewrites package.json. For framework apps (Nuxt, Next, SvelteKit), check that knip found the framework's entry points (pages, layouts, middleware, plugins). If it didn't, pass a config from the scratchpad with `--config` instead of committing one. Auto-imported symbols (Nuxt composables and components) show up as unused: grep each by bare name before believing it. Use `--reporter json` if a reporter crashes.
- **Python:** `vulture --min-confidence 80`; `deptry` for unused dependencies.
- **Rust:** compiler warnings with `-W dead_code`; `cargo machete` or `cargo udeps` for deps.
- **Duplicates:** `jscpd` or `dupl` for copy-paste blocks. `dupl` takes directories, not Go package patterns (`dupl -t 60 -plumbing .`, not `./...`). For "same purpose, different code", list functions with their signatures and doc comments, group them by domain, and look for groups of two or more that do the same job. Fan out one read-only subagent per area on large repos.

If a tool isn't installed, run it without adding a repo dependency (`go run pkg@version`, `npx`, `uvx`). If that is blocked by the package manager's minimum release age, report the package and version and skip that tool.

## 2. Verify each candidate

A candidate is dead when nothing live references it. Check:

- Grep for the name across the whole repo, including strings (reflection, registries, templates, config, routes, CLI command tables). Run it from the repo root with `git grep`, so dot-directories (`.scaffold`, `.github`, `.claude`) and code templates count, and run it once more right before you commit the removal.
- Public API: an exported symbol in a library other repos import is not dead because this repo doesn't call it. Ask, or mark it as a breaking change.
- Callers that are only tests: the code is dead when its tests exist only to test it, and those tests go with it. Keep test seams (options that inject fakes), fixture constructors, and thin wrappers whose tests cover live code, and list them as kept.
- Entry points the tool can't see: `main` packages, plugins, generated code, build tags, platform-specific files.
- `git log -S<name>` for why it was added. A "kept for later" note needs a real plan or issue behind it.

For duplicates, pick the survivor: the one with better tests and more callers. Make sure it has tests that cover what the others did before deleting them.

## 3. Tier and gate

Sort into:

- **T1 safe deletes** -- unreferenced private code, unused files, unused deps, and `export` keywords on symbols used only inside their own file. Skip unused exported types unless the user asks; they are mostly noise.
- **T2 quick merges** -- duplicate helpers with matching behavior.
- **T3 needs a call** -- exported API, duplicates with subtly different behavior, anything touched by reflection or config.

Save to `.hive/workflows/YYYY-MM-DD-dead-code.md` (if `.hive` is missing, run `ktrl drive init`, never `mkdir`) with the evidence for each item. Apply T1 without waiting, in one commit per area (package or app), as long as each commit stays under ~300 lines. Gate only a single deletion over ~500 lines. A global run is almost always large and spans many packages, so don't gate on the total. Stop and ask before T2 and T3.

## 4. Apply

One commit per removal or per merge group:

1. Delete or merge.
2. Build, run tests, run the linter. Compare warnings with the baseline.
3. If anything breaks, revert that commit and move the item to T3 with the failure.

After the last removal, hand a fresh-context subagent the diff and have it list every removed or changed exported symbol and every remaining reference across the repo, including code templates, "keep in sync" mirrors, and docs. Per-commit build and tests miss these. Fix or revert what it finds before the PR.

Red flags that you've drifted from the task: writing more code than you remove, or creating new files.

## Follow-ups

Handle small, scoped follow-ups yourself instead of listing them: a bug found along the way, a small alignment, a missed caller, a stale comment or doc. Put them on a branch stacked on this workflow's branch, one commit per item, with a test for each behavior fix. When the main work goes out as a PR, make it a real GitHub stack with `gh stack` (github/gh-stack), not just a PR whose base is another branch: `gh stack init <workflow-branch> <followups-branch>` adopts both branches, and `gh stack submit --auto --open` pushes them and links or creates their PRs.

Leave in the report only what is large or needs a call: reshaping a subsystem (rewriting the event bus, moving a whole layer), changing what a public API returns, schema changes, CI workflow changes, credential rotation, and product decisions. The report says which follow-ups went into the stacked branch and which stayed, with the reason.

**Reply:** lines and dependencies removed, duplicates merged and which survived, T3 items waiting on a decision, and anything reverted with why, and which follow-ups went into the stacked branch versus the report.
