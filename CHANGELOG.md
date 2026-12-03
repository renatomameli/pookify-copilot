# Changelog

All notable changes to Pookify Copilot are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and
[Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

- A turn that waits on a shell without sending hooks (typically a background one) no longer turns
  Idle after 15 minutes: a blocking `crit` child shows **Review in Crit**, and any other live shell
  shows **Waiting on shell**.
- `ISLAND_FORCE_EXPAND=1` demos now stay open when you click elsewhere. Those clicks were the
  cause of the "dev build sometimes renders collapsed" glitch.
- After a permission prompt is answered, the session shows the running tool again instead of
  "Awaiting permission" until that tool finishes (Copilot sends no hook for the answer; its event
  log records it).
- Copilot runs without a terminal, such as background `copilot -p` jobs a script starts in its own
  session, are no longer listed: there is no window to open. This replaces the narrower orphan check.
- Demo sessions show again (the orphan check had hidden their stand-in processes).
- When Copilot restarts itself (for example with `--yolo --session-id …`), its waiting parent
  process no longer shows as an extra, unopenable "Copilot <pid>" Idle row.
- While Copilot waits on a foreground [Crit](https://github.com/tomasz-tomczyk/crit) review, the
  session shows **Review in Crit** and counts as ready, since it is waiting on you. Headless
  subcommands such as `crit comment` or `crit share` still show as running.
- Copilot processes suspended with Ctrl+Z are hidden until resumed with `fg`; they no longer show as
  an extra Idle row next to the Copilot that now runs in that terminal.
- A row found only through process discovery is no longer named after a session that already has
  its own row.
- A session waiting on a question (`ask_user`) or a permission prompt now stays marked as waiting
  while Copilot runs other tools in parallel; previously those tools flipped it back to
  "Thinking…". Batched `toolCalls` hook payloads from newer Copilot versions are parsed too.
- Rows show Copilot's session name (for example "Review Merge Request 22746") instead of the
  working-directory folder, which was often just the home directory name.
- The session whose terminal window or Ghostty tab is frontmost is outlined in the stack (with an
  eye icon in Classic style).
- A turn that Copilot abandons after exhausting its retries ("Execution failed") now shows
  **Failed – retry** instead of staying on "Recovering…" until the stale-state backstop.
- Clicking a session that runs in a tab or window of a shared Ghostty instance now focuses that
  exact tab (via Ghostty 1.3's scripting support; macOS asks once for permission to control
  Ghostty). Previously Ghostty just showed its last-used window.
- Turn timers past an hour read `1h05m` / `1d16h` instead of e.g. `2422:07`.
- Clicking a session reliably brings its terminal to the front, even when macOS ignores the
  activation request from the background island app (it now also asks the window server directly).
- Copilot processes left running after their terminal window was closed no longer appear as
  unopenable Idle rows.
- Click and activation diagnostics are now readable with
  `log show --predicate 'subsystem == "com.pookify.copilot"'`.
- Added an optional **Block Craft** style: code-drawn pixel blocks in inventory slots, mining
  cracks while working, flashing TNT for permission, gems when finished, XP timers, and an XP bar.
- Added an optional **F1 Pit Wall** style: a carbon-fibre timing tower with positions, team
  stripes, sector lights, BOX BOX permission calls, chequered flags, and start lights.
- Added an optional **Slot Machine** style (right-click → Style): casino cabinet with gold reels,
  marquee bulbs, a winning line, JACKPOT results, and a pull lever that spins the reels.
- Replaced SwiftUI `@State` with a `@StateObject` box so the app builds with Command Line Tools 27,
  which expand `@State` as a macro without shipping the SwiftUI macro plugin.
- Demo sessions no longer pick up real Copilot processes.
- Hover is now tracked by the AppKit pointer router instead of SwiftUI `onHover`, restoring the
  hover-to-expand animation and adding row hover highlights (slot rows lift and glow).

- Clicking a session row activates the terminal or IDE application that owns the corresponding
  Copilot process without pinning the closed bar to that session.
- The closed multi-session island shows a green ready-session count whenever one or more sessions
  have completed.
- Snapshots are deduplicated by Copilot process and delayed older hook events are ignored, keeping
  stale completed sessions from overriding current work.
- Completed sessions now keep the ready-count bar visible after all active work finishes. The bar
  clears when those Copilot sessions close or begin another turn.
- With one session remaining, clicking anywhere on the island opens its terminal and collapses
  the panel as visual confirmation. Hover stays suppressed until the pointer exits, so this
  feedback remains visible even when the target terminal was already frontmost.
- Open Copilot sessions now remain in the stack as **Idle** between turns instead of disappearing,
  so two open terminals always produce two selectable session entries.
- Transparent panel areas now use window-level mouse pass-through, preventing the enlarged
  ten-session host panel from blocking clicks in fullscreen applications.
- The top bar, multi-session rows, and single-session status now have independent click targets
  rather than competing through an ancestor island gesture.
- Session clicks are dispatched from AppKit using the visible row geometry, avoiding unreliable
  SwiftUI actions in a nonactivating panel.
- Installation now blocks hook-driven relaunches, terminates the previous process, and starts a
  fresh app instance so upgrades cannot leave an old binary running in memory.
- Live Copilot sessions no longer disappear after two hours without a hook event; only stale
  snapshots without a live process identity are age-reaped.
- Missing hook snapshots are reconstructed from live interactive Copilot CLI processes as Idle,
  so every open terminal remains visible and selectable.
- Process fallback accepts official GitHub Copilot npm and Homebrew install paths only.
- The green collapsed badge now shows `ready/open` instead of only the ready count.
- Right-click now opens a native AppKit context menu through the window router, restoring reliable
  Display and Quit actions in the nonactivating overlay.
- The expanded session stack now shows ten complete rows before scrolling instead of three.

## [0.1.0]

- Ported the Pookify notch interface to GitHub Copilot CLI's native hook events.
- Added thinking, tool, subagent, compaction, permission, input-request, completion, and error
  states with multi-session urgency ordering.
- Added an isolated bundle ID, app/support paths, executable, and owned user-level Copilot hook
  file so the app can coexist with upstream Pookify.
- Made `preToolUse` reporting fail open so helper failures cannot deny Copilot tools.
- Replaced Claude artwork and icon selection with a dependency-free SwiftUI robot glyph.
- Preserved local-only operation with no network calls or analytics.
