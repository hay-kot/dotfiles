---
name: ktrlr-drive
description: >
  Write markdown and HTML docs in the repo's Drive space (`.hive/`) with ktrlr's rendered
  components: `ktrlr-tree` for changed files, `ktrlr-calls` for call paths, `ktrlr-forge` for PR
  and issue cards, `ktrlr-chart` for numbers, `mermaid` for graphs, and `[[wikilinks]]`. Use
  before writing or editing any file under `.hive/` (plans, research, designs, reviews, reports),
  and to open a doc beside the ktrlr session with `ktrl drive show`.
---

# Drive

Drive is the folder of markdown and html documents for a repo. In a checkout it is `.hive/`, a
symlink into the Drive root (`ktrl drive projects` lists each project's `root`). ktrlr's Drive
reader shows the same files beside the session.

If `.hive` is missing, run `ktrl drive init`, never `mkdir`. Glob does not follow the symlink:
run `find .hive/ -type f` (keep the trailing slash) to list documents.

## Pick a format

- **Markdown** (`.md`) by default: plans, research, notes, reports, tables. The body may open
  with YAML front matter, and `title` sets the name the user sees. Keep the front matter valid YAML.
- **HTML** (`.html`) when the layout is the point: styled reports, drawn diagrams, mockups. The
  page renders in a sandboxed frame. Follow `drive-doc-style`, which lists what the frame allows.

## Markdown components

Markdown docs render these fences as components in ktrlr's Drive reader. When a doc holds one of
these kinds of content, use the fence, not a bullet list or a table:

- Files a change adds, changes, or deletes: `ktrlr-tree` fence, with a status and a note per file.
- How a call or request moves through the code: `ktrlr-calls` fence. The reader selects a row
  to read its explanation.
- Related PRs and issues: `ktrlr-forge` fence, static cards. Fetch the data when you write the doc.
- Numbers (metrics, benchmarks, counts): `ktrlr-chart` fence, with the data written into the
  block (ktrlr runs no query).
- Components and how they depend on each other: `mermaid` fence with `flowchart LR`.
- Another Drive doc: `[[wikilinks]]`, by path or file name.
- Words used in a specific sense: `glossary` fence. Its keys are in the `ktrlr-render` skill.

Read `references/fences.md` (in this skill's directory) before you write a fence. It has the
YAML keys, the required fields, and where each one renders. A body that does not validate shows
as an error above the raw YAML. Outside ktrlr (GitHub, terminal, TUI) the fences show as YAML
code blocks and wikilinks as plain text, so never put them in a PR or issue body. HTML docs do
not parse them.

## Documents

1. List the folder before you pick a path, and follow the sibling naming
   (`research/YYYY-MM-DD-<slug>.md`).
2. If the path exists, read it first. The user or another session may have changed it.
3. Write the whole document with your file tools. Keep the same path for revisions.
4. Only move or delete documents you wrote or were asked to touch. There is no trash.

## Show it

When a document is ready to read, open it once beside the session:

```sh
ktrl drive show research/2026-12-06-topic.md
```

- The path is relative to `.hive/`.
- It opens as a background tab marked unseen, so the user's terminal stays on screen.
- It needs `KTRLR_SESSION`, which every ktrlr session terminal has. Outside ktrlr, skip it.
- Open once, when the work is ready, not after every write. Nothing confirms that a tab opened,
  so always give the document path in chat too.

## In chat

Still give a one or two line summary in chat, with the document path.

The same fences also draw in your chat replies inside ktrlr. For a reply with numbers to compare,
a flow, a changed-file list, a call path or a list of PRs, use a fence from here or from
`ktrlr-render`. Put it at the start of a line, and keep to a plain sentence or table when that
reads as well.
