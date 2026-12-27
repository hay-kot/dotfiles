---
name: review-doc
description: >
  Write a review context doc for the current branch or a PR: what changed, a before and after
  diagram, why, risk, and where to look first. Saves it to Drive and opens it beside the ktrlr
  session. Use only when invoked directly.
argument-hint: "[PR number | base-branch]"
disable-model-invocation: true
allowed-tools: "Read,Write,Bash(git status:*),Bash(git log:*),Bash(git diff:*),Bash(git merge-base:*),Bash(git rev-parse:*),Bash(git remote:*),Bash(gh pr view:*),Bash(gh pr diff:*),Bash(gh pr checks:*),Bash(find:*),Bash(ktrl memory recall:*),Bash(ktrl drive init:*),Bash(ktrl drive show:*),Bash(~/.claude/skills/research/scripts/doc-meta.sh)"
---

# Review doc

A doc the author reads before a review, or hands to a reviewer, so the change makes sense in one pass. It is local: it goes to Drive (`.hive/reviews/`) and nowhere else. Do not comment on, edit or open anything on GitHub.

Read `references/template.md` first. It has the section order, what goes in each section, and a full example. Load the `ktrlr-drive` skill and read its `references/fences.md` before you write a fence.

## Steps

1. **Scope.** The base is the repo's default branch unless the argument names another. With a PR number, run `gh pr view <n> --json title,body,number,url,author,isDraft,baseRefName,headRefOid` and `gh pr diff <n>`. Otherwise use `git diff $(git merge-base origin/<base> HEAD)...HEAD` plus uncommitted changes. Run `~/.claude/skills/research/scripts/doc-meta.sh` for the repository, branch and commit.
2. **Read the change.** Read the diff, then the code around the hunks that matter. Work out what the change does and why. The PR body, commits and a linked task are sources for the why. If the why is unclear, say so in the doc instead of guessing.
3. **Memories.** Run `ktrl memory recall` once. Read the ones that apply to the changed files. Name them under Risk. If none apply, say nothing about memories.
4. **Risk.** Judge `low`, `medium` or `high` from the size, whether the paths are sensitive, the memories that apply, and what you could not check. Keep what you could not check in its own list, apart from the reasons. This is your judgment, not a measured rate: say so.
5. **Diagram.** See "Before and after" below. This step is not optional unless nothing structural changes.
6. **Write.** Save to `.hive/reviews/YYYY-MM-DD-<slug>-context.md`. The slug comes from the PR title or the branch. If `.hive` is missing, run `ktrl drive init`, never `mkdir`. If the file exists, read it first and keep the same path for a rerun. The `-context` suffix keeps it apart from the `review` skill's reports in the same folder.
7. **Show it.** Run `ktrl drive show reviews/<file>` once. Outside ktrlr (no `KTRLR_SESSION`), skip it.
8. **Chat.** Reply in three lines or fewer: the risk level, what changed in one sentence, and the file path. Do not paste the doc.

## Before and after

Draw one by default. The person wants to see the shape of the change, not only read about it. Write two `mermaid` fences, stacked, the "Before" one first under a `### Before` heading and the "After" one under `### After`.

- **Draw one** when the change moves a flow, a data path, who calls what, an ordering, a lifecycle, a state machine, a boundary between components, or a config or deploy path.
- **Skip it** only when nothing structural changes: a typo, a dependency bump, a pure rename, copy or style tweaks, a test-only change. Keep the `## Before and after` heading and write one sentence that says why there is no diagram. A new feature that adds a path still gets one: Before shows the path without it.
- **Same shape both times.** Use `flowchart LR` unless a sequence reads better. Keep node ids the same for things that did not change, so the eye finds what moved. Cap each diagram at about 12 nodes: draw the part the change touches, not the whole system.
- **Mark the change.** In the After block, add `classDef changed stroke-width:3px` and put `:::changed` on each new or altered node and edge target. Show removed things only in Before.
- **Label the edges** that carry the point of the change: what is sent, how many, how often.
- **Quote** labels that hold punctuation or parentheses. Keep labels short.
- **Do not** use a `before-after` fence. ktrlr has none, and it would show as raw YAML.

## Other fences

Use them when they help a reader, and skip them when a sentence or a table reads as well.

- `ktrlr-tree` for the files the change touches, when it touches more than three.
- `ktrlr-calls` when the path of one request through the code is the hard part.
- `glossary` (keys `term`, `def`, `aliases`) when the change uses words in a specific sense a reader could get wrong.
- Put each fence at the start of a line, not inside a list or quote.

## Honesty rules

- Claim a check only when you ran it or can point at it, such as a CI result with its date. Everything else goes under Not checked.
- Do not claim the tests pass because they exist.
- Do not invent a line number. Read it from the file.
- State the head commit in the doc, so a reader knows what it describes.
