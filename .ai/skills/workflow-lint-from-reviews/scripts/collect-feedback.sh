#!/usr/bin/env bash
# Gathers review feedback about one repository into a corpus directory, one
# file per source, so an agent can cluster it without reading every store.
#
# Usage: collect-feedback.sh [out-dir] [since-days]
# Run from inside the repository. Defaults: out-dir is a temp dir, 180 days.
#
# Sources (each skipped silently when absent):
#   claude.txt       user turns from Claude Code transcripts of this repo,
#                    including ktrlr and hive session clones (<name>-<6 chars>)
#   plannotator.md   annotations from ~/.plannotator/feedback and history submissions
#   hive-reviews.md  review docs in the repo's Hive Drive (.hive/reviews)
#   github.jsonl     PR review and inline comments from merged PRs (gh)
set -euo pipefail

out=${1:-$(mktemp -d)}
days=${2:-180}
mkdir -p "$out"

root=$(git rev-parse --show-toplevel)
remote=$(git remote get-url origin 2>/dev/null || true)
slug=$(printf '%s' "$remote" | sed -E 's#\.git$##; s#^.*[:/]([^/]+/[^/]+)$#\1#')
name=$(basename "${slug:-$root}")

# Session clones live at ~/.local/share/{ktrlr,hive}/repos/<name>-<id>; Claude Code
# names project dirs after the cwd with every non-alphanumeric char as "-".
name_re="(-${name}|-${name}-[a-z0-9]{6})$"

: >"$out/claude.txt"
if [ -d ~/.claude/projects ]; then
  find ~/.claude/projects -maxdepth 1 -type d | grep -E "$name_re" | while read -r dir; do
    find "$dir" -maxdepth 1 -name '*.jsonl' -mtime "-$days" | while read -r f; do
      # Human turns only: drop tool results, meta/command wrappers, subagents.
      jq -r --arg f "$(basename "$f")" '
        select(.type == "user" and (.isMeta | not) and (.isSidechain | not))
        | .message.content
        | if type == "string" then . else (map(select(.type == "text") | .text) | join("\n")) end
        | select(length > 0 and (startswith("<") | not))
        | "--- " + $f + "\n" + .' -- "$f" 2>/dev/null || true
    done
  done >>"$out/claude.txt"
fi

: >"$out/plannotator.md"
for d in ~/.plannotator/feedback/"$name" ~/.plannotator/feedback/"$name"-*; do
  [ -f "$d/index.jsonl" ] || continue
  jq -r 'select(.feedback != null) | "--- " + .ts + " " + (.surface // "") + "\n" + .feedback' -- "$d/index.jsonl" >>"$out/plannotator.md" 2>/dev/null || true
done
# history/<doc>/NNN.md are snapshots of the annotated document itself, not
# feedback; only submissions/ holds what the reviewer wrote.
for d in ~/.plannotator/history/"$name" ~/.plannotator/history/"$name"-*; do
  [ -d "$d" ] || continue
  find "$d" -type f -path '*/submissions/*.md' -mtime "-$days" -exec sh -c 'for f; do printf -- "--- %s\n" "$f"; cat "$f"; echo; done' _ {} + >>"$out/plannotator.md"
done

: >"$out/hive-reviews.md"
# The main checkout often has no .hive link while its session clones do; all
# of them point at the same Drive space, so dedupe on the resolved path.
for link in "$root/.hive" ~/.local/share/{ktrlr,hive}/repos/"$name"-*/.hive; do
  [ -L "$link" ] && [ -d "$link/reviews" ] && (cd -P "$link/reviews" && pwd)
done | sort -u | while read -r dir; do
  find "$dir" -type f -name '*.md' -mtime "-$days" -exec sh -c 'for f; do printf -- "--- %s\n" "$f"; cat "$f"; echo; done' _ {} +
done >>"$out/hive-reviews.md"

: >"$out/github.jsonl"
if [ -n "$slug" ] && printf '%s' "$remote" | grep -q github.com && command -v gh >/dev/null; then
  since=$(date -v-"${days}"d +%Y-%m-%d 2>/dev/null || date -d "-${days} days" +%Y-%m-%d)
  gh pr list -R "$slug" --state merged --search "merged:>=$since" --limit 100 --json number -q '.[].number' |
    while read -r n; do
      gh api "repos/$slug/pulls/$n/comments" --paginate \
        -q ".[] | {pr: $n, kind: \"inline\", user: .user.login, path, line, body}" 2>/dev/null || true
      gh api "repos/$slug/pulls/$n/reviews" --paginate \
        -q ".[] | select(.body != \"\") | {pr: $n, kind: \"review\", user: .user.login, body}" 2>/dev/null || true
    done | jq -c 'select(.user | test("\\[bot\\]$") | not)' >>"$out/github.jsonl" || true
fi

echo "corpus: $out (repo: ${slug:-$name}, last $days days)"
wc -lc "$out"/* | sed '$d'  # lines and bytes; a small line count can hide a huge file
