---
name: hive-drive
description: >
  Save documents to the repo's Drive space (`.hive/`) and open them beside the ktrlr session, and
  push documents or create share links with the hive CLI when the user asks. Use when a result
  reads better rendered than as terminal text (tables, comparisons, reports, diagrams, file trees,
  call paths, PR and issue cards), when a skill saves a doc or mockup to Drive, or when the user
  asks to push a doc or share a link to it.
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

Markdown docs render these as components in the Drive tab and on share links:

- `hive-tree` fence: a file tree from a flat list of paths, with added, modified, deleted, or
  renamed status and a note per file.
- `hive-calls` fence: a call tree. The reader selects a row to read its explanation.
- `hive-forge` fence: static PR and issue cards. Fetch the data when you write the doc.
- `[[wikilinks]]`: links to other docs in the same space, by path or file name.
- `mermaid` fence: diagrams. Use `flowchart LR` for dependency graphs.

Read `references/fences.md` (in this skill's directory) before you write one. It has the
YAML keys, the required fields, and where each one renders. A body that does not validate shows
as an error above the raw YAML. Outside the Drive reader and share links (GitHub, terminal, TUI) the
fences show as YAML code blocks and wikilinks as plain text, so never put them in a PR or issue
body. HTML docs do not parse them.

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

## Push and share

`push` uploads documents to a drive server, and `share` prints a public link to a pushed
document. Run them only when the user asks, and only for the documents they named.

```sh
hive drive push plans/ship.md
hive drive share plans/ship.md --expires 7d
```

- Paths are relative to `.hive/`. From the repo checkout the CLI picks
  the repo's space. Elsewhere pass `--repo owner/name` or `--workspace <name>`.
- Always pass paths to `push`. With none it uploads the whole space.
- `push` skips unchanged documents, so push again after a revision. `share` on the same path
  returns the same link.
- Anyone with the link can read the document. Without `--expires` (`1d`, `7d`, `30d`) a new link
  never expires, so say which in chat.
- If `push` fails for a missing login or server, ask the user to run
  `! hive drive login <server>`. It reads a token from a prompt.

## In chat

Still give a one or two line summary in chat, with the document path, and the link when you
shared one.
