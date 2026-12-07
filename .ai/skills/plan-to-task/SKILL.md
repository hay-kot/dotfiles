---
name: plan-to-task
description: >
  Create a ktrl task epic from the current plan file, inserting the ENTIRE PLAN TEXT
  into the epic and creating subtasks to track all work items.
allowed-tools: "Read,Bash(ktrl task:*),Bash(echo:*),Bash(bpcopy:*),Bash(cat:*)"
disable-model-invocation: true
---

# Plan to ktrl task

Converts a Claude Code plan file into a ktrl task epic with subtasks.

## Instructions

When this command is invoked:

1. **Locate the most recent (active) plan file**: Read the current plan file from the plans directory

2. **Extract the plan content**: Get the ENTIRE TEXT of the plan

3. **Create the epic with subtasks**: Use the **JSON stdin format** to create the epic and all subtasks in a single call. This avoids shell escaping issues with `--desc`.

   Build a JSON object and pipe it to `ktrl task create --input -`:
   ```bash
   cat <<'JSONEOF' | ktrl task create --input -
   {
     "title": "Epic title here",
     "type": "epic",
     "desc": "Full plan text here (escaped for JSON)",
     "children": [
       {"title": "Step 1: ...", "ref": "s1"},
       {"title": "Step 2: ...", "desc": "details", "blockers": ["s1"]}
     ]
   }
   JSONEOF
   ```

   - The epic description must contain the COMPLETE plan text
   - Each major work item becomes a child task
   - Use clear, actionable titles for subtasks
   - `repo` defaults to the calling ktrlr session's repo; outside a ktrlr session, set `"repo": "owner/repo"` on the epic

   **CRITICAL**: Do NOT use `--desc` flag for long text. Always use the JSON stdin format: plan text breaks shell quoting, and the flags create only one item.

4. **Copy the epic id**: Put the epic id on the clipboard
   - echo <epic id> | bpcopy

## Notes

- **ALWAYS use the JSON stdin format** — never pass plan text via `--desc` flag (shell quoting mangles it)
- The epic description must contain the COMPLETE plan text
- Subtasks should capture all trackable work items from the plan
- Escape the plan text properly for JSON (newlines as `\n`, quotes as `\"`)
- Preserve any dependencies or sequential ordering from the plan: give a task a `"ref"` label and list it in a later task's `"blockers"` array (see `ktrl task create --help`)
