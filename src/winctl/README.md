# winctl

Hotkey-driven window placement for macOS. A Raycast hotkey runs a small
script, the script calls `winctl`, and `winctl` moves windows through the
Accessibility API and exits. Nothing new stays running in the background.

## What it is for

A handful of fixed desktop workflows, each on one hotkey, with the setup kept
as code in this repo. The main screen is a 32" monitor, so nothing goes full
screen.

1. Pop Slack up centered over everything, reply, put it away.
2. Browser on the left, Ktrlr on the right, swapping between 36/64 and 60/40.
   The sides never change, only the ratio.
3. Bring the browser to the center of the screen (about the middle
   two-thirds).
4. During a meeting, put the meeting on the right and the browser or another
   app on the left.
5. Send something like YouTube to the secondary screen (a portrait 27"
   monitor, or the laptop).
6. Pop Obsidian up centered for a moment, then put it away.

Built so far: 1, 2, 3, and 6. See [Not built yet](#not-built-yet) for the rest.

## How it fits together

```
Raycast hotkey
  -> ~/.config/raycast/scripts/<name>.sh   (from .config/raycast/scripts/)
    -> ~/.local/bin/winctl <command> ...   (built from src/winctl/main.swift)
      -> Accessibility API: open and hide apps, read and set window frames
```

| Piece   | Lives in                       | Notes                                                                                                                         |
| ------- | ------------------------------ | ----------------------------------------------------------------------------------------------------------------------------- |
| Source  | `src/winctl/main.swift`        | One file, no dependencies.                                                                                                    |
| Build   | `mise run winctl`              | Task in `mise.dev.toml`. Compiles into `~/.local/bin/winctl`. Not part of `dotsync`, so run it after source changes and on a new Mac. |
| Scripts | `.config/raycast/scripts/`     | Raycast Script Commands. They call winctl by absolute path because Raycast does not run them with the login shell's PATH.    |
| Hotkeys | Raycast settings               | Not in the repo. Raycast keeps hotkeys in its own encrypted settings.                                                        |

## Commands

`winctl summon <bundle-id> <x,y,w,h>`

- App not in front: open it (launching it if needed), remember where its
  window is and which app had focus, and place the window.
- In front but out of place: remember where the window is and move it to the
  position.
- In front and in place: put the window back where it was remembered and give
  focus back to the app that had it. With nothing remembered, or if the
  remembered spot is no longer on any screen, hide the app instead. macOS then
  returns focus to the previous app.

`winctl split <left-bundle-id> <right-bundle-id> <ratio,...>`

- Opens both apps. The left one gets the first ratio of the screen width, the
  right one gets the rest.
- Both already split at one of the ratios: step to the next ratio.
- Either window out of place: restore the left window's current ratio, or the
  first ratio if it matches none, without stepping.
- Focus stays on whichever of the two had it. Otherwise the left app gets it.

Positions and ratios are fractions of the screen's usable area (menu bar and
Dock excluded), as decimals or `a/b`. `x,y,w,h` is measured from the top-left
corner. To center a window of width `w`, use `x = (1 - w) / 2`.

Every command targets the main screen, the one with the menu bar.

Exit codes: 0 success, 1 runtime failure, 2 bad arguments. Errors go to
stderr; the scripts redirect it to stdout so Raycast shows the message in its
HUD.

## Current scripts

| Script              | Runs                                                    | Notes                                                                 |
| ------------------- | ------------------------------------------------------- | --------------------------------------------------------------------- |
| `obsidian-peek.sh`  | `summon md.obsidian 0.225,0.03,0.55,0.94`               |                                                                       |
| `slack-peek.sh`     | `summon com.tinyspeck.slackmacgap 0.225,0.03,0.55,0.94` | Slack is only on the work Mac. Elsewhere it fails with "cannot open". |
| `zen-hive-split.sh` | `split app.zen-browser.zen dev.ktrlr.app 0.36,0.6`      | Zen left, Ktrlr right. Ktrlr gets 64% first, then 40%.                |
| `zen-center.sh`     | `summon app.zen-browser.zen 1/6,0.03,2/3,0.94`          | Middle two-thirds. A press while it is in place puts Zen back.        |

Find an app's bundle ID with `osascript -e 'id of app "Obsidian"'`.

## Setting up a Mac

1. `mise run winctl` to build.
2. `mise bootstrap dotfiles apply` to link the scripts into
   `~/.config/raycast/scripts`.
3. Raycast Settings > Extensions > Script Commands > Add Directories, and pick
   `~/.config/raycast/scripts` (cmd+shift+G in the file picker to type the
   path).
4. For each command: find it in Raycast, cmd+K > Configure Command > Record
   Hotkey. Rectangle Pro only uses ctrl+opt+cmd with the arrow keys, so
   ctrl+opt+cmd plus a letter is free.
5. Raycast needs Accessibility permission (System Settings > Privacy &
   Security > Accessibility). winctl uses Raycast's grant.

## Design decisions

These came out of comparing the alternatives. Keep them unless the reason no
longer holds.

- **No resident process.** Hammerspoon could do all of this in Lua, but it is
  one more always-running app. Raycast already runs and owns global hotkeys,
  so it is the hotkey layer, and winctl only runs per press.
- **Not Rectangle Pro layouts.** Rectangle Pro stays installed for drag-to-snap
  and the ctrl+opt halves and thirds. Its Layouts could cover most of these
  workflows, but the config is GUI-only: export and import is a manual JSON
  blob with numeric action IDs and pixel coordinates, and nothing loads it
  from a file.
- **Not a Raycast extension.** Raycast's Window Management API needs Raycast
  Pro, which this account does not have.
- **The caller's Accessibility grant.** macOS attributes winctl's
  Accessibility use to the app that launched it: Raycast for hotkeys, the
  terminal when run by hand. Rebuilding winctl does not need a new grant.
- **`NSWorkspace.openApplication` to launch and focus.** Since macOS 14, a background process
  cannot reliably bring another app forward with
  `NSRunningApplication.activate`. Opening also launches the app, or
  reopens a window when none is showing. Each call takes about 60ms, so it
  runs while the window is waited for instead of before it. The split opens both apps
  from one background queue, in order, so the app that should keep focus opens last.
- **`summon` places, then raises.** `openApplication` brings the app to the front, so
  with a window that is already there, opening first showed it at its old
  spot, in front, before it moved. Now the window moves while its app is still
  in the background and the open runs after. Only when the app has no window
  yet (not running, or hidden so that AX lists none) does it open first and
  wait for one, and the old spot can show then. `split` still opens first.
- **Coordinate conversion.** `NSScreen` frames have a bottom-left origin. AX
  positions are top-left, anchored at the primary screen's top edge.
  `usableArea(of:)` converts between them.
- **No animation.** macOS has no animated move for another app's window, so a
  slide has to be a run of small AX moves, and it looked janky. Windows land
  in one move instead. An earlier version slid them over 0.12s, eased, one step
  per display refresh; git history has it.
- **Landing order, then read back.** AX has no way to set a whole frame, so
  between two writes the window is half moved, and what shows then must never
  be the desktop. A window moving right is moved first: at its old size it
  hangs past the screen edge, which shows nothing, while resizing first leaves
  a strip of desktop along the right edge. Any other window is resized first,
  then moved, then resized again at once, because a resize that would run past
  the screen edge from where the window currently is gets clamped to fit.
  Each pass writes only what differs and reads the frame back at once, because
  apps sometimes apply a request late or round it. It waits 5ms before another
  read only when the frame is off, so a clean landing costs no sleep. Up to
  three passes, then it logs what it missed. A landing also stops at once when
  an app stops answering, and after a 1.5s budget for the whole run, so one
  hung app cannot hold the lock. The starting frames are read once and reused
  for the grow-before-shrink order and the first pass. Skipping unchanged writes matters because each write
  makes the app repaint, which showed as flicker. The 5ms and the read before a
  second pass leave a gap long enough to see, which is why the second size write
  does not wait for it.
- **Grow before shrink, each group at once.** In a split, the window that
  grows lands first, so the wallpaper never shows between the two windows. The
  windows in one group land concurrently, because apps answer at different
  speeds and one after the other the slow one lags.
- **`AXEnhancedUserInterface` off before every step.** While it is on, Zen
  ignores AX moves but still applies resizes, so the window ends up stuck
  partway with its height clamped. Activating an app switches it back on, and
  opening can activate apps while the window is placed, so it goes off again
  just before each window lands. Measured on Zen; Chromium and Electron apps have similar
  problems. The original value comes back after the move.
- **Runs take turns, for 300ms.** Each run holds a lock file
  (`$TMPDIR/winctl.lock`). Without it, two quick presses place the same window
  at two targets and leave it between them. A press that cannot get the lock
  within 300ms is dropped. Queued behind a slow run, it would replay later as a
  toggle and undo the press before it, which looked like needing several
  presses. A double press of the split still swaps twice when each run takes
  under 300ms.
- **8-point tolerance for "in place".** Apps round or clamp a requested size,
  so with exact matching "hide when in place" would never fire for some apps.
- **`split` stores nothing.** It reads the current ratio back from the
  windows instead of remembering it, so moving windows by hand never confuses
  it.
- **`summon` remembers one origin per app.** A second press cannot put a window
  back without knowing where it was, so `~/Library/Application Support/winctl/origins.json`
  holds the frame and the app that had focus, per bundle ID. The file is
  written only while the run holds the lock. A press that finds the window out
  of place records its current spot again, so a window you moved by hand is put
  back to where you left it. Pressing the restore clears the entry. Delete the
  file to forget everything.

## Log

Misplaced windows and slow presses are rare, so a run that takes over 400ms,
misses its target after three passes, drops a press, or fails appends one line
to `~/Library/Logs/winctl.log`: the time, the arguments, the total, and the
time at each phase (`lock`, `window`, `placed`, `opened`). `WINCTL_TRACE=1
winctl ...` prints the line for any run to stderr. Read the log after a bad
press to see which phase took the time.

## Adding a workflow

- An existing command fits: copy a script in `.config/raycast/scripts/`, keep
  `@raycast.packageName Windows` and `@raycast.mode silent`, run
  `mise bootstrap dotfiles apply`, then assign a hotkey in Raycast.
- It needs new behavior: add a command function in `main.swift`, add it to
  `run()` and the usage text, then run `swift format -i src/winctl/main.swift`,
  `swift format lint src/winctl/main.swift`, and `mise run winctl`.

## Testing

There are no automated tests, because the behavior depends on live windows.
Test by hand from a terminal that has Accessibility permission.

- Run a script the way Raycast does:
  `env -i HOME="$HOME" /bin/bash ~/.config/raycast/scripts/<name>.sh`
- Read a window's frame:
  `osascript -e 'tell application "System Events" to get {position, size} of window 1 of process "Obsidian"'`
  Process names can differ from app names: Zen is `zen`.
- Tests move and hide the user's real windows. Say so before running them,
  and expect the user to be clicking around at the same time.

## Not built yet

Rough plans for the remaining workflows:

- **4, meeting on the right.** A `pair` command: the frontmost window to the
  right third, the window behind it (next in `CGWindowListCopyWindowInfo`
  order) to the left two-thirds. That works for Zoom and for a meeting in its
  own browser window.
- **5, side screen.** A `throw` command that moves the focused window to the
  other screen: the top half on the portrait monitor, the full screen on the
  laptop.
