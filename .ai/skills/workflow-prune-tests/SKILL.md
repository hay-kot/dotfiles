---
name: workflow-prune-tests
description: Repo-wide (or PR or path scoped) test suite cleanup. Finds duplicate, subsumed, mock-only, and change-detector tests that agents piled up, then deletes, merges into table-driven cases, and pulls repeated setup into shared fixtures. Proves every change keeps coverage and killed mutants. Run only when invoked directly.
argument-hint: "[global | pr [number] | paths...]"
disable-model-invocation: true
---

# Prune tests

Agents add tests faster than anyone reads them. Over time a suite collects copies of the same case, tests that only check a mock was called, tests pinned to internals that break on every refactor, and the same 20 lines of setup pasted into every file. This workflow shrinks the suite without losing what it protects.

The rule that governs everything: **a test earns its place by catching a bug no other test catches.** Line count, test count, and coverage percentage are not the goal. Fewer tests with the same killed-mutant set is a win.

## Scope

`$ARGUMENTS` is the scope. Resolve it to a file list before anything else and print it.

- `global` or blank -- the whole repo.
- `pr` -- files the current branch changed against its merge base with the default branch (`origin/HEAD`, else `main`), plus uncommitted changes. With a number (`pr 123`), use `gh pr diff 123 --name-only` (`tea` for Gitea) and check out that branch first.
- Anything else -- paths, packages, or globs (`internal/store`, `./pkg/...`, `src/**/*.test.ts`).

How the scope applies here:

- Only tests inside the scope are candidates. Tests outside it are never edited, but count them when checking whether an in-scope test is subsumed.
- In `pr` scope, candidates are the tests the branch added or changed, plus tests for production files it changed. The usual question is whether the new tests repeat what the suite already had. Work on the PR's branch instead of a new one.
- The baseline, coverage, and mutation runs cover the production code those tests exercise, not just the scope directory.
- Shared helpers go in the scope's existing fixture location. If the best home for a helper is outside the scope, put it in the report instead of moving it.

## Preconditions

- Start from a clean tree on a new branch (`chore/prune-tests` or the `hay-kot/` prefix in grafana repos), or on the PR's branch in `pr` scope. Never work on main.
- The suite passes. If it doesn't, stop and report the failures. This is not a debugging workflow.
- Find the test command with `mi --ls` first (if it stalls, use the runner's own list, such as `mise tasks`). Note how long a full run takes, since that decides how often you can afford to run it.

## 1. Baseline

Record before touching anything:

- Test count and wall time of the full suite.
- Coverage per production file (`go test -coverprofile`, `pytest --cov --cov-context=test`, `vitest --coverage`, `cargo llvm-cov`, etc). If the coverage provider isn't a repo dependency, install it outside the repo and point the runner at it instead of adding a dependency (vitest: `--coverage.provider=custom --coverage.customProviderModule=<path>/@vitest/coverage-v8/dist/index.js`).
- Per-test coverage where it's cheap. coverage.py dynamic contexts give it in one run. In Go, run `-run '^TestName$'` per test with its own profile. Skip this on suites where it would take more than ~10 minutes and fall back to the static signals below.
- Mutation testing on a sample, if a tool is already available or runs without adding a repo dependency: gremlins or go-mutesting (Go), mutmut (Python), Stryker (JS/TS), cargo-mutants (Rust), PIT (JVM). Limit it to the packages you expect to touch. Save the killed/survived list. Mutation tools default to one worker per CPU, so run them with a small worker count (gremlins `--workers 2`), one package at a time, never from parallel subagents. Set a per-package time limit (about 10 minutes) and record a skip when a package goes over.

Write the baseline numbers into the report header so the end state can be compared.

## 2. Find candidates

Split the scope by package or directory and fan out one read-only subagent per area when the repo is large. Each one gets the area, the baseline coverage data for it, and the smell list below. Each returns findings with `file:line`, the smell, and the evidence. Tell each one: "Returning no findings for an area is a successful outcome."

Smells, in the order they usually pay off:

1. **Duplicate** -- two tests exercise the same path with inputs that differ only cosmetically. Per-test coverage sets are identical (Jaccard 1.0) or one is a strict subset of another (subsumed).
2. **Copy-paste cases** -- N near-identical test functions that differ by input and expected value. Merge into one table-driven or parameterized test.
3. **Tests the mock** -- asserts only that a mock was called, or that a stub returned what the test told it to return. Gate question: "Is this testing real behavior or the existence of a mock?" Delete or rewrite against a real or fake implementation.
4. **Change detector** -- asserts on private fields, call order, exact log strings, or internal struct shapes. Fails on refactors that keep behavior. Rewrite against the public contract or delete.
5. **Pseudo-tested code** -- replace a function body with a bare return (zero value, `nil`, empty). If its tests still pass, they don't test it. This is the Descartes extreme-mutation idea and works in any language without a tool.
6. **Repeated setup** -- the same fixture construction across many tests or files. Extract to a shared helper, fixture, or `testdata/` file.
7. **Test-only production code** -- exported methods, flags, or hooks that exist only so a test can reach in. Remove the hook and test through the real API.
8. **Wrong layer** -- an end-to-end or integration test that repeats what a unit test already proves, or the reverse. Keep each invariant in the lowest layer that can prove it. When the two overlap, delete the higher-layer test, not the lower one, unless the lower test checks less.

Do not flag:

- Regression tests tied to an issue or incident (check the name, comments, and `git log -S` for the test). These stay unless a merged case clearly keeps the same input.
- Contract tests at a public API boundary, even if internal tests cover the same lines.
- Authorization and access-control tests, unless the same request with the same assertion exists elsewhere. A golden or snapshot file is not a replacement.
- Tests that look redundant on coverage but assert different outputs. Same lines covered is not the same thing checked.

## 3. Consolidation rules

- **DAMP over DRY.** Shared setup must not hide what a test needs. A reader should see the inputs that matter in the test or the table row. Extract construction boilerplate, not the values under test.
- Table rows get a descriptive `name`. Each row should still read as one test case.
- One shared fixture location per package, following whatever convention the repo already has (`testutil`, `conftest.py`, `test/helpers`). Don't invent a new one when one exists.
- Don't merge tests across packages or modules just to save lines.
- Keep the test framework the repo already uses. No new assertion libraries.

## 4. Report and gate

Save to `.hive/workflows/YYYY-MM-DD-prune-tests.md` (if `.hive` is missing, run `ktrl drive init`, never `mkdir`). Group by action:

- **Delete** -- with the evidence (subsumed-by test name, or the pseudo-test result).
- **Merge** -- the tests that become one table, and the new test name.
- **Extract setup** -- the helper signature and its call sites.
- **Rewrite** -- mock or change-detector tests, with what the rewrite asserts instead.
- **Kept on purpose** -- candidates you rejected and why (regression, contract, different assertion).

Put security or flakiness problems found during the scan (real network calls, committed credentials) in their own section at the top; they are not prunes. Then lead with the projected numbers: tests before/after (for table-driven suites, top-level tests and cases), lines removed, expected coverage change. Stop and wait for the user to approve groups. If the plan removes more than 30% of the tests in any package, call that out explicitly in the summary.

## 5. Apply and prove

Work one package at a time, one commit per package or per action group (if you fan the edits out to subagents, run every test, coverage and mutation pass one at a time across them, for example behind a shared lock, since they share CPU and test services with everything else on the machine):

1. Apply the approved changes, one action group at a time and committing each before starting the next, so a group's commit holds only its own hunks even when two groups touch the same file.
2. Run the package tests. They pass.
3. Check coverage for the production files in that package. It does not drop. A drop means a deleted test was load-bearing: restore it or add the missing case to the merged table.
4. If you have a mutation baseline for the package, rerun it on the same files. The killed set after must contain the killed set before. A newly surviving mutant means put a case back.
5. Commit with a `test:` prefix. The body says which tests went where and the before/after numbers.

After the last package, run the full suite and record the final numbers next to the baseline in the report.

## Follow-ups

Handle small, scoped follow-ups yourself instead of listing them: a bug found along the way, a small alignment, a missed caller, a stale comment or doc. Put them on a branch stacked on this workflow's branch, one commit per item, with a test for each behavior fix. When the main work goes out as a PR, make it a real GitHub stack with `gh stack` (github/gh-stack), not just a PR whose base is another branch: `gh stack init <workflow-branch> <followups-branch>` adopts both branches, and `gh stack submit --auto --open` pushes them and links or creates their PRs.

Leave in the report only what is large or needs a call: reshaping a subsystem (rewriting the event bus, moving a whole layer), changing what a public API returns, schema changes, CI workflow changes, credential rotation, and product decisions. The report says which follow-ups went into the stacked branch and which stayed, with the reason.

**Reply:** baseline vs final (tests, lines, wall time, coverage, mutation score if measured), what was applied, what was kept on purpose, and anything you rolled back because a check caught it, and which follow-ups went into the stacked branch versus the report.
