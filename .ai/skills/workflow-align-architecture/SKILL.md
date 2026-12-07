---
name: workflow-align-architecture
description: Repo-wide (or PR or path scoped) architecture drift review. Recovers the pattern the code is trying to follow (DDD, hexagonal, clean, layered, CQRS, modular monolith), maps where the code converges with it and where it half-follows it, then proposes either finishing the pattern or dropping it, and locks the result in with an enforced dependency rule. Run only when invoked directly.
argument-hint: "[global | pr [number] | paths...] [--pattern name]"
disable-model-invocation: true
---

# Align architecture

Codebases drift. Half the services use repositories and the other half call the DB from handlers. There are "aggregates" that are just structs with setters. A `domain` package imports `http`. Agents make this worse because they copy whichever example is nearest. This workflow finds the pattern the code is reaching for, shows where it falls short, and makes it consistent one way or the other.

The goal is one consistent shape, not the textbook shape. Dropping a pattern the repo doesn't need is a valid outcome and often the right one.

## Scope

`$ARGUMENTS` starts with the scope. Resolve it to a file list before anything else and print it. An optional `--pattern name` (ddd, hexagonal, clean, layered, cqrs, modular-monolith) limits the review to that pattern.

- `global` or blank -- the whole repo.
- `pr` -- files the current branch changed against its merge base with the default branch (`origin/HEAD`, else `main`), plus uncommitted changes. With a number (`pr 123`), use `gh pr diff 123 --name-only` (`tea` for Gitea) and check out that branch first.
- Anything else -- paths, packages, or globs (`internal/billing`, `services/*`, `./pkg/...`).

How the scope applies here:

- In `pr` scope, the question is whether the branch adds drift. Diff the dependency graph at the merge base against HEAD and report only edges the branch added or removed, plus near-misses in changed files. Pre-existing drift goes in a short "already there" list, not in the proposals. Work on the PR's branch.
- The intended model always comes from repo-wide evidence. A scoped run judges its slice against the whole repo's architecture, not one invented for the slice.
- Map and classify only edges that start or end in the scope. Edges leaving the scope are findings. Edges between two out-of-scope components are not.
- Convergence ratios count the whole repo, so an align or drop call reflects the real majority. Note when the scope disagrees with the rest.
- Changes and enforcement rules stay inside the scope. A boundary rule can be scoped (go-arch-lint components, import-linter `containers`, dependency-cruiser `from.path`).

## 1. Find the intended architecture

Take the rules from the repo, not from general knowledge. Look in this order:

1. ADRs, design docs, README, AGENTS.md, CLAUDE.md, and `find .hive/ -type f` for plans or research that state an architecture.
2. Existing boundary config: go-arch-lint, arch-go, depguard, dependency-cruiser, import-linter, Deptrac, Packwerk, ArchUnit, eslint import rules.
3. Directory and package names (`domain`, `ports`, `adapters`, `usecase`, `infra`, `repository`, `aggregate`, `command`, `query`).
4. `git log` for refactors that moved code toward a structure. The most recent deliberate refactor usually shows the intent best.

If nothing states the intent, run step 2.1 first (extract the graph), infer the model from where the code converges most, and mark it as inferred in the report. Then stop for confirmation before classifying edges.

Write a short **intended model**: the components (layers, bounded contexts, ports, modules), what each owns, and the allowed dependency directions between them. Each rule cites its evidence. Ask the user to confirm the model before going further if it was inferred.

## 2. Map the real structure

Use the reflexion model method (Murphy, Notkin, Sullivan):

1. Extract the real dependency graph from imports, not from keyword search. Use direct edges, not the transitive closure: `go list -f '{{.ImportPath}}{{range .Imports}} {{.}}{{end}}' ./...`, then again with `-test`, reporting test-only edges separately. Or `go-arch-lint graph`, `depcruise --output-type json`, `pydeps`, `madge`, or plain import parsing. Frameworks with auto-imports (Nuxt, unplugin-auto-import) hide most component and composable edges: resolve them from `.nuxt/imports.d.ts` and `components.d.ts`, or say the graph is partial. Count type-only imports separately.
2. Map each file or package to a component of the intended model. Write the mapping down as a table or glob list.
3. Classify every edge between components:
   - **Convergence** -- in the model and in the code.
   - **Divergence** -- in the code but not allowed by the model (domain imports infra, handler calls the DB).
   - **Absence** -- in the model but not in the code (a port with no adapter, a context with no repository).
4. Refine the mapping and repeat until the divergences are real and not mapping mistakes.

Then look for semantic near-misses that import graphs can't see. Fan out read-only subagents, one per component or bounded context, each given the intended model and its slice of the mapping. Pick an agent type that can run `git log` (read-only, but with a shell), or run the history checks yourself on what they return. Typical near-misses:

- Anemic aggregates: domain types with public setters and all logic in services.
- Repositories that return ORM rows or leak query builders instead of domain types.
- Ports defined next to their only adapter, or adapters that define their own interface.
- Transactions spanning several aggregates; cross-context calls that reach into another context's internals instead of its API.
- Commands that return data, queries that mutate.
- Two or more competing ways to do the same job (three HTTP clients, two config loaders).

Each finding is labeled **observed** (seen in code with `file:line`), **inferred**, or **unverified**. Drift can be deliberate: check git history and comments before calling something a violation.

## 3. Align or drop, per pattern

For each pattern in the model, decide with the evidence:

- **Align** when most of the code already converges, the domain has real rules and invariants, and the divergences are a minority. Finish the pattern in the stragglers.
- **Drop** when most modules diverge, the domain is mostly CRUD or glue, or the pattern's layers only forward calls. Collapse the ceremony into the simpler shape the code already has. A pattern most of the code ignores is aspirational, not architecture.
- **Split** when one part of the repo has real domain logic and the rest doesn't. Keep the pattern where it earns its keep and say explicitly where it stops.

Give the convergence ratio for each pattern (for example 14 of 18 services use the repository) so the call is visible.

## 4. Report and gate

Save to `.hive/workflows/YYYY-MM-DD-align-architecture.md` (if `.hive` is missing, run `ktrl drive init`, never `mkdir`). Include:

- The intended model with evidence, and whether it was stated or inferred.
- The dependency graph summary: convergences, divergences, absences per component. A diagram helps here.
- Per pattern: the align/drop/split call, the ratio, and the reasoning.
- Proposed changes, each with `file:line`, current shape, target shape (signatures and file moves, no bodies), and effort (S/M/L).
- The enforcement rule you plan to add.

For the decision-heavy parts (align vs drop on a core pattern), spawn one fresh skeptic subagent per call with the evidence but not your reasoning, and have it argue the other side. Record its verdict.

Stop and wait for approval. Architecture changes are exactly what an agent should not do silently.

## 5. Apply and lock in

- Work on a branch. One component or one move per commit, never mixed with behavior changes. Tests green after each. `refactor:` prefix. Rerun codegen after each move and check its diff: moving a type between packages can rename generated API types (swag names types by package), which is a public contract change.
- Do the cheap consistency fixes first (moving a misplaced import, inverting one dependency), then the bigger reshapes.
- Add an enforced rule so the drift can't come back, using a ratchet so existing violations don't block CI. Prefer the boundary tool the repo already runs. Write each layer rule as deny-the-prefix plus allow-the-exceptions, not a list of named packages, and probe it with a throwaway import of a package the rule doesn't name:
  - Go: go-arch-lint (`.go-arch-lint.yml`), arch-go, or `depguard` rules in golangci-lint.
  - TS/JS: dependency-cruiser with a known-violations baseline.
  - Python: import-linter contracts (`layers`, `forbidden`, `independence`) with `ignore_imports` for the known list.
  - PHP: Deptrac with a baseline file. Ruby: Packwerk with `package_todo.yml`. JVM: ArchUnit with `FreezingArchRule`.
- Prove the rule: reintroduce one of the divergences you fixed, run the check, paste the failure, revert.
- Wire it into the existing lint or test task (`mi --ls`) so CI and local runs match.
- Add the model (components and allowed directions) to AGENTS.md or CLAUDE.md, pointing at the rule file as the source of truth.

## Follow-ups

Handle small, scoped follow-ups yourself instead of listing them: a bug found along the way, a small alignment, a missed caller, a stale comment or doc. Put them on a branch stacked on this workflow's branch, one commit per item, with a test for each behavior fix. When the main work goes out as a PR, make it a real GitHub stack with `gh stack` (github/gh-stack), not just a PR whose base is another branch: `gh stack init <workflow-branch> <followups-branch>` adopts both branches, and `gh stack submit --auto --open` pushes them and links or creates their PRs.

Leave in the report only what is large or needs a call: reshaping a subsystem (rewriting the event bus, moving a whole layer), changing what a public API returns, schema changes, CI workflow changes, credential rotation, and product decisions. The report says which follow-ups went into the stacked branch and which stayed, with the reason.

**Reply:** the model (stated or inferred), the align/drop/split call per pattern with ratios, what was changed, the enforcement rule and its proof, and what's left baselined, and which follow-ups went into the stacked branch versus the report.
