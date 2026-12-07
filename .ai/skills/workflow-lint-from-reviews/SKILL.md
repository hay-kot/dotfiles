---
name: workflow-lint-from-reviews
description: Mine past review feedback for this repo (Claude Code chats, plannotator annotations, Hive Drive reviews, GitHub and Gitea PR comments), cluster it into recurring mistake classes, and turn each lintable class into a tested lint, Semgrep, ast-grep, or analyzer rule rolled out with a baseline. Run only when invoked directly.
argument-hint: "[global | pr [number] | paths...] [--days N]"
disable-model-invocation: true
---

# Lint from reviews

Every review comment that shows up twice is a rule nobody wrote down. This workflow reads the history of feedback on the repo, finds the comments that keep coming back, and turns the mechanical ones into checks that fail before a review ever happens.

Overlaps with `/correct`, which works the same idea from architecture down to docs. This workflow is the lint-and-rules leg of that, fed by a much wider corpus. When a class is better fixed by architecture or types, say so in the report and leave it for `/correct`.

## Scope

`$ARGUMENTS` starts with the scope. Resolve it before anything else and print it. An optional `--days N` sets how far back to read feedback (default 180).

- `global` or blank -- the whole repo.
- `pr` -- the current branch's PR. With a number (`pr 123`), that PR.
- Anything else -- paths, packages, or globs (`internal/api`, `./pkg/...`, `web/src/**`).

How the scope applies here:

- **global** -- mine the full corpus, and new rules cover the whole repo.
- **paths** -- the corpus still comes from the whole repo's history, because feedback rarely names a path. Keep a class only if its bad pattern occurs in the scope or a complaint points at a file in it. New rules apply only to the scope: Semgrep `paths.include`, ast-grep `files`, golangci-lint path exclusions for everything else, ESLint `files` globs. Say in the rule metadata that the scope is deliberate so a later run can widen it. Fix or baseline only the violations inside the scope.
- **pr** -- turn one review's lessons into rules. The seed is that PR's comments (`ghcomments <number>`, or `tea` for Gitea) plus the chats from its branch's sessions. Still run the collector, and keep a class only when the full corpus shows it at least once more outside this PR. A one-off comment is not a rule. New rules cover the whole repo. Fix violations in the PR's files and baseline the rest.

## 1. Collect the corpus

Run from the repo root:

```bash
~/.claude/skills/workflow-lint-from-reviews/scripts/collect-feedback.sh "$SCRATCH/corpus" "$DAYS"
```

`$SCRATCH` is your scratchpad dir. The script writes one file per source and prints line counts:

- `claude.txt` -- user turns from Claude Code transcripts in this repo and its ktrlr or hive session clones. Most corrections live here ("no, don't wrap that error", "we use X not Y").
- `plannotator.md` -- annotations from plannotator plan, diff, and doc reviews.
- `hive-reviews.md` -- agent review docs from the repo's Hive Drive `reviews/` folder. Treat findings the user acted on as stronger signal than raw agent findings.
- `github.jsonl` -- human review and inline comments on merged PRs (bots filtered out).

On solo or agent-driven repos most PRs merge without human review comments, so `github.jsonl` can be nearly empty. That is expected: `claude.txt` and `plannotator.md` carry most of the signal there.

For Gitea or Forgejo remotes, pull review comments with `tea` or `teaapi` (see the `tea` skill) and add them as `gitea.jsonl`. For an open PR, `ghcomments <number>` gives a clean view.

If the corpus is very large, split it by source and fan out one read-only subagent per source to extract candidate complaints. Each returns: quote, source/location, and the code pattern it complains about.

## 2. Cluster into classes

- Group by the underlying mistake, not the wording. "Don't swallow that error", "this err is ignored", and "log and return" can be one class.
- Drop noise: one-off product decisions, typo fixes, questions, and feedback on prose rather than code.
- A class counts once it shows up in at least two separate sessions, PRs, or reviews. Rank by frequency.
- Check the current code: grep for the bad pattern. A class with zero live occurrences and no recent complaints may already be fixed.
- Check existing config first. The fix might be enabling a rule that already exists in golangci-lint, ESLint, ruff, clippy, etc. That beats writing a custom rule every time. After enabling an existing check, split its hits into real ones and false positives before writing exclusions; a source-line exclusion often covers a directive comment (go-enum `// ENUM(...)`).

## 3. Route each class

Sort every class into one of these, and write down why:

- **Existing rule** -- a built-in linter or rule already catches it. Enable and configure it.
- **Custom rule** -- the bad shape is syntactic or needs only local type info. Write one (step 4).
- **Design out** -- a helper, type, or package boundary would make the mistake hard to write. Note it for `/correct` or `/workflow-align-architecture`.
- **Not lintable** -- it needs intent ("could this leak tenant data?"), the boundary is fuzzy, or you can't write clear passing and failing examples. Put it in the repo's AGENTS.md or CLAUDE.md as a short rule instead, and say it's unenforced.

A rule that fires on good code gets disabled. If you can't write three realistic `ok` cases that the rule leaves alone, it's not lintable yet.

## 4. Pick the tool and write the rule

Use what the repo already runs before adding a tool. Rough order:

- **Go:** golangci-lint built-ins and `forbidigo` / `depguard` for bans; `gocritic` with a ruleguard rules file for pattern rules (`m.Match(...).Where(...).Report(...)`); a `go/analysis` analyzer only when you need flow or cross-package facts.
- **TS/JS:** `no-restricted-syntax` and `no-restricted-imports` for simple bans; a local ESLint plugin rule when logic is involved.
- **Python:** ruff's built-ins and `banned-api` (TID251) for import bans. Ruff has no custom rules, so use Semgrep or ast-grep for anything else.
- **Any language, structural:** ast-grep (fast, good for agents) or Semgrep (better taint and metavariable conditions).
- **Formatting-shaped classes** (line breaks, one-line bodies): AST tools can't see layout. Use a Semgrep `pattern-regex` rule with `languages` set to the target language (so `nosemgrep` still works), and check its hit list against an AST scan.
- **Semgrep and tests:** with no `.semgrepignore`, Semgrep skips `tests/` and `*_test.go`. If a rule must cover tests, add a `.semgrepignore`, check that existing rules keep their scope (add `paths.exclude` where needed), and compare the hit count against an independent scan once.

Write each rule with the loop ast-grep recommends for agents: write a small failing example and a passing one, write the rule, test it on the examples, then run it across the repo and read every hit. For ast-grep, start from a plain `pattern`, add `kind`/`has`/`inside` only as needed, set `stopBy: end` on relational rules, and use `--debug-query=cst` to find node kinds. On zero matches, simplify and add pieces back one at a time.

Every rule needs:

- A message that names the fix, not just the problem ("use `errs.Wrap(err, op)` from `internal/errs`" beats "don't use fmt.Errorf").
- Tests: Semgrep `# ruleid:` / `# ok:` annotations with `semgrep test <rules-dir>` (`semgrep --test` misses rules in a dot directory such as `.semgrep/`). Don't put `nosemgrep` in `ok:` fixtures, since the test runner ignores it; test suppressions with a normal scan; ast-grep `valid` / `invalid` YAML with `ast-grep test`; `analysistest` for Go analyzers; ESLint `RuleTester`.
- A link back to the class in a comment or rule metadata, so the next person knows why it exists. Point at the commit message or an in-repo doc, never a `.hive` path: `.hive` is gitignored and missing for other contributors.

## 5. Prove it on a real past mistake

For each new rule: find a real commit, PR, or chat where the mistake happened. Reintroduce that code, run the check, paste the failure into the report, then revert the reintroduction. A rule that can't catch the mistake that motivated it doesn't ship. Review comments often land on branch commits that were later squash-merged, so the reviewed code may not be in main's history. Then rebuild it from the review quote and say so in the report.

## 6. Roll out with a baseline

Existing violations shouldn't block the change. Before you baseline, check each violation for a free fix. The same suppression reason on every line is a sign you didn't. Options, by tool:

- Fix them now if there are a handful and the fix is mechanical. One commit per rule.
- golangci-lint: `new-from-merge-base: main` in config.
- Semgrep: `semgrep ci --baseline-commit=$(git merge-base HEAD main)`.
- ESLint 9.24+: `eslint --suppress-rule <name>` writes `eslint-suppressions.json`; commit it.
- Otherwise inline suppressions with a reason on each line.

Wire every rule into the existing lint task (`mi --ls`) so local runs and CI run the same command. Don't add a second lint entry point.

## 7. Report

Save to `.hive/workflows/YYYY-MM-DD-lint-from-reviews.md` (if `.hive` is missing, run `ktrl drive init`, never `mkdir`). For each class: frequency, two or three representative quotes with sources, the route chosen, the rule ID and file, and the proof output. List the not-lintable classes with the AGENTS.md line you added.

Present the class list and routes before writing rules if there are more than five custom rules planned, and let the user pick. Otherwise build them, one commit per rule, on a branch.

## Follow-ups

Handle small, scoped follow-ups yourself instead of listing them: a bug found along the way, a small alignment, a missed caller, a stale comment or doc. Put them on a branch stacked on this workflow's branch, one commit per item, with a test for each behavior fix. When the main work goes out as a PR, make it a real GitHub stack with `gh stack` (github/gh-stack), not just a PR whose base is another branch: `gh stack init <workflow-branch> <followups-branch>` adopts both branches, and `gh stack submit --auto --open` pushes them and links or creates their PRs.

Leave in the report only what is large or needs a call: reshaping a subsystem (rewriting the event bus, moving a whole layer), changing what a public API returns, schema changes, CI workflow changes, credential rotation, and product decisions. The report says which follow-ups went into the stacked branch and which stayed, with the reason.

**Reply:** classes found (with counts), rules added and how each was proven, classes routed elsewhere, and how many existing violations each rule fixed or baselined, and which follow-ups went into the stacked branch versus the report.
