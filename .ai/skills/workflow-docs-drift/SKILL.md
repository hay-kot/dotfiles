---
name: workflow-docs-drift
description: Repo-wide (or PR or path scoped) check of docs and agent rules against the code. Lists what each README, doc, AGENTS.md, and CLAUDE.md claims (commands, flags, config keys, paths, APIs, conventions), checks each claim against the code, and fixes or flags the drift in both directions. Run only when invoked directly.
argument-hint: "[global | pr [number] | paths...]"
disable-model-invocation: true
---

# Docs drift

Docs rot quietly, and agent rule files rot worst: an AGENTS.md line about a function that was renamed months ago sends every new agent the wrong way. This workflow checks what the docs say against what the code does.

## Scope

`$ARGUMENTS` is the scope. Resolve it to a file list before anything else and print it.

- `global` or blank -- the whole repo.
- `pr` -- files the current branch changed against its merge base with the default branch (`origin/HEAD`, else `main`), plus uncommitted changes. With a number (`pr 123`), use `gh pr diff 123 --name-only` (`tea` for Gitea) and check out that branch first.
- Anything else -- paths, packages, or globs. They can name docs (`docs/`, `README.md`) or code (`internal/config`, `./cmd/...`).

How the scope applies here:

- In `pr` scope, the question is whether the branch left a doc behind. Changed docs are in scope, and so are docs that mention anything the branch renamed, removed, or added: paths, flags, config keys, commands, env vars. Pull those names from the diff, not just the file list. Work on the PR's branch.
- A doc in scope is checked in full, against code anywhere in the repo.
- A code path in scope pulls in every doc that makes claims about it (grep the docs for its paths, package names, commands, and config keys), plus the undocumented check for that code only.
- Fix only docs that are in scope or pulled in by scoped code.

## 1. List the docs

README files, `docs/`, CONTRIBUTING, AGENTS.md, CLAUDE.md, `.cursor/rules`, skill files in the repo, runbooks, user-facing help and support articles, and package-level comments that name files, commands, or identifiers, narrowed by the scope. Skip changelogs and release notes, since they describe the past on purpose.

## 2. Extract claims

For each doc, list the concrete, checkable claims:

- Commands and task names (`mi build`, `make test`, CLI subcommands, flags).
- Config keys, env vars, and their defaults.
- File paths, package names, function and type names.
- Install and setup steps, versions, and required tools.
- Behavior statements ("retries three times", "returns 404 when missing").
- Conventions and rules ("errors are wrapped with X", "never import Y from Z").

Fan out one read-only subagent per doc or doc group on large repos. Each returns claims with doc `file:line`. Re-verify every stale claim a subagent reports before you edit: subagents overreach, most of all on behavior claims.

## 3. Verify each claim

- **Mechanical claims** (paths, names, flags, keys, task names): check directly. Grep, run `--help`, run `mi --ls`, read the config struct.
- **Behavior claims**: find the code and read it. Run it when that's cheap.
- **Convention claims**: grep for the rule being broken. A rule broken in most of the code is drift in the doc or the code. Say which and why.

Also check the other direction: user-facing commands, flags, config keys, and env vars that exist in code but no doc mentions. On a global run this list gets long. Add only the entries a reader needs to follow the doc, and list the rest in one line per area.

Label each result **accurate**, **stale** (doc is wrong), **undocumented** (code has it, docs don't), or **unclear** (can't tell from the code).

## 4. Fix and report

- Fix stale mechanical claims directly: renamed paths, flags, task names, defaults. Follow each doc's existing style and wrapping, and any repo skill or rule for that doc type (frontmatter dates, formatters).
- Fix stale behavior claims where the code is clearly the source of truth. Flag the ones that read as a product promise or would need a code change.
- If a doc is generated, fix its source (struct comments, template) and rerun the generator. Editing the output gets reverted.
- For stale convention claims in AGENTS.md or CLAUDE.md, ask whether the code or the rule should change. If the rule should stay, suggest `/workflow-lint-from-reviews` or `/correct` to enforce it.
- Add short entries for undocumented user-facing features only where the doc already has a matching section. Don't write new docs sections unprompted.
- Leave **unclear** items for the user.

Save to `.hive/workflows/YYYY-MM-DD-docs-drift.md` (if `.hive` is missing, run `hive drive init`, never `mkdir`). Commit with a `docs:` prefix: one commit per doc on a small run, one per doc area (agent rules, reference, help articles) on a global run.

## Follow-ups

Handle small, scoped follow-ups yourself instead of listing them: a bug found along the way, a small alignment, a missed caller, a stale comment or doc. Put them on a branch stacked on this workflow's branch, one commit per item, with a test for each behavior fix. When the main work goes out as a PR, make it a real GitHub stack with `gh stack` (github/gh-stack), not just a PR whose base is another branch: `gh stack init <workflow-branch> <followups-branch>` adopts both branches, and `gh stack submit --auto --open` pushes them and links or creates their PRs.

Leave in the report only what is large or needs a call: reshaping a subsystem (rewriting the event bus, moving a whole layer), changing what a public API returns, schema changes, CI workflow changes, credential rotation, and product decisions. The report says which follow-ups went into the stacked branch and which stayed, with the reason.

**Reply:** claims checked, stale claims fixed, convention drift that needs a call, undocumented features added or flagged, and unclear items, and which follow-ups went into the stacked branch versus the report.
