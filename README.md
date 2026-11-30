<div align="center">

# Pookify Copilot

The GitHub Copilot CLI dynamic island for your MacBook.

<img src="docs/hero.png" alt="Pookify Copilot showing ten synthetic Copilot CLI sessions in an expanded macOS status island">

</div>

Pookify Copilot is an unofficial macOS notch app that shows what local Copilot CLI sessions
are doing: thinking, reading, editing, running commands, delegating, waiting for permission,
requesting input, finishing, or failing. Multiple sessions are sorted by urgency in an expandable
stack.

<p align="center">
  <img src="docs/editing-state.png" alt="Expanded Pookify Copilot island showing an active editing operation and file name" width="49%">
  <img src="docs/ready-count.png" alt="Collapsed Pookify Copilot island showing three completed sessions in its green ready badge" width="49%">
</p>

## Requirements

- macOS 14 or later
- Apple Silicon by default (`UNIVERSAL=1` also builds for Intel)
- Swift 6 / Xcode Command Line Tools
- GitHub Copilot CLI with hooks support (1.0.82 or newer)

Install the command-line tools first if needed:

```bash
xcode-select --install
```

## Install

Clone, build, and install:

```bash
git clone https://github.com/renatomameli/pookify-copilot.git
cd pookify-copilot
./scripts/install.sh
```

The installer builds `/Applications/Pookify Copilot.app`, installs its helper under
`~/Library/Application Support/Pookify Copilot/bin/`, and creates the owned user hook file
`~/.copilot/hooks/pookify-copilot.json`.

Restart Copilot CLI after installation because hook configurations are loaded when the CLI
starts. The island appears when Copilot opens and the app quits itself after all tracked sessions
close.

> If `COPILOT_HOME` is set, the installer writes the hook below `$COPILOT_HOME/hooks/`.

## Multiple sessions

Run as many local Copilot CLI sessions as you want. The closed island shows the session needing
the most attention. Permission and input requests take priority and auto-expand once. Hover or
click the island to open the full session stack. Clicking a row brings that session's existing
terminal or IDE to the foreground while the closed bar continues following the most urgent
session. Each row shows Copilot's session name, and the session whose window you are in is
outlined. A session blocked on a foreground `crit` review shows **Review in Crit** and counts as
ready, because it is waiting on you. Open sessions remain listed as **Idle** between turns, so every terminal stays
selectable. If a hook snapshot is missing, Pookify also discovers the live local Copilot process
and restores it as **Idle**. When one or more sessions finish, the closed island shows
**ready/open** in a green badge. The badge remains visible after all work finishes until those Copilot
sessions close or start another turn. Up to ten sessions are shown at once before scrolling.
When only one session remains, click anywhere on the island to open that terminal. The island
collapses as confirmation, including when that terminal was already frontmost.

<p align="center">
  <img src="docs/session-stack.png" alt="Expanded Pookify Copilot stack with ten synthetic sessions ordered by urgency" width="520">
</p>

## Slot Machine style

Right-click the island and choose **Style → Slot Machine** for a casino cabinet: red body,
gold bezels, flaming reel text, chasing marquee bulbs, and a pull lever with a green knob. Each
session is a row of three reels (project · activity · timer). The most urgent session sits on the
blinking winning line, finished sessions hit **JACKPOT** 🍒, idle ones show 🍋, and permission
requests pulse 🔔 in amber. Expanding the island or clicking the lever spins the reels.
**Style → Classic** restores the original look; the choice is remembered.

<p align="center">
  <img src="docs/slot-machine.png" alt="Pookify Copilot in Slot Machine style: gold-framed reels per session, a JACKPOT result, marquee bulbs, and a pull lever" width="440">
</p>

## F1 Pit Wall style

**Style → F1 Pit Wall** turns the island into a timing tower on carbon fibre with a red racing
trim. Every session gets a position, a team-color stripe, three mini-sector lights, a race status,
and its lap clock. Permission requests flash **BOX BOX**, finished sessions take the chequered
flag 🏁 with an all-purple lap, errors are a **DNF**, and idle sessions sit **IN PIT**. Expanding
the island plays the five-light start sequence while the rows slide in.

<p align="center">
  <img src="docs/pit-wall.png" alt="Pookify Copilot in F1 Pit Wall style: a timing tower with positions, team stripes, sector lights, BOX BOX, and a chequered flag" width="400">
</p>

## Block Craft style

**Style → Block Craft** is a blocky voxel look inspired by Minecraft, with code-drawn pixel art on a
stone texture with a grass rim. Each session sits in a bevelled inventory slot, and the session
the closed bar is showing gets a white hotbar frame. Working sessions mine a stone block whose
cracks grow, permission requests flash a TNT block (**TNT! Allow?**), finished sessions show a
gem, errors are lava (**You died**), and idle sessions sleep on a grass block. Activities become
Crafting, Mining, Smelting, and Brewing. The elapsed time is a green XP number, and an XP bar fills
as sessions finish. Rows pop in like picked-up items when the island opens. All artwork is
original; this project is not affiliated with Mojang or Microsoft.

<p align="center">
  <img src="docs/block-craft.png" alt="Pookify Copilot in Block Craft style: inventory slots with pixel blocks, TNT permission, mining activities, XP timers, and an XP bar" width="400">
</p>

## Undersea style

**Style → Undersea** is an original cartoon lagoon: sunlit water with retro flower clouds, rising
bubbles, swaying seaweed, and a sunny yellow rim. Each session is a wooden plank sign with a bobbing
sea creature: a jellyfish while working (Diving, Building, Cooking, Surfing), a swinging ship bell for
permission (**Ahoy! Allow?**), an oyster with its pearl when finished, an anchor when
**Shipwrecked**, and a seashell while snoozing. Timers float in foam bubbles, and the planks bob up
from below when the island opens.

<p align="center">
  <img src="docs/undersea.png" alt="Pookify Copilot in Undersea style: wooden plank signs with sea creatures, bubble timers, flower clouds, and seaweed" width="400">
</p>

## Update

Pull the latest source and run the installer again:

```bash
git pull
./scripts/install.sh
```

The installer stops the running app before replacing it, then launches the new version. Copilot
CLI only needs restarting when the generated hook configuration itself changes.

## Uninstall

```bash
./scripts/uninstall.sh
```

This removes only Pookify Copilot's owned hook file, local state/helper files, and application.
Other Copilot settings and hooks are untouched.

## How it works

Copilot CLI invokes `island-hook` for lifecycle events such as `userPromptSubmitted`,
`preToolUse`, `postToolUse`, `agentStop`, and `sessionEnd`. The helper normalizes those events
into one small JSON file per session under:

```text
~/Library/Application Support/Pookify Copilot/state.d/
```

The app polls that directory, ranks live sessions, and renders the highest-priority state on the
closed bar. The `notification` hook is restricted to `permission_prompt` and
`elicitation_dialog`; `permissionRequest` is deliberately not used because it fires before every
permission evaluation, including requests that never block the user.

`preToolUse` command hooks normally fail closed in Copilot CLI. The generated command explicitly
ends with `|| true`, ensuring a missing or broken status helper can never deny a tool.

To preview every state without installing hooks, see [DEMO.md](DEMO.md).

## Scope and limitations

- Supports local GitHub Copilot CLI sessions. It does not install hooks into the VS Code
  extension or Copilot cloud agent.
- On a notched Mac, the island fuses with the hardware notch. Other Macs get a synthetic notch.
- The transparent host window ignores mouse events outside the visible island, including over
  fullscreen applications.
- With several displays, right-click the island and use **Display** to move it immediately.
  **Automatic** returns it to the built-in notched display. The choice is remembered.
- Terminal focusing follows the Copilot process to its owning macOS application. In Ghostty 1.3+
  it focuses the exact tab or window, matched by the Copilot session name in the tab title; macOS
  asks once for permission to control Ghostty (reset with `tccutil reset AppleEvents
  com.pookify.copilot`). Other apps that host several sessions show their most recent window.
- A turn that terminates without an `agentStop` or `sessionEnd` event is hidden by a conservative
  stale-state backstop.

## Privacy

Everything runs locally. There are no network calls, accounts, telemetry, or analytics. Prompt
text, code, tool output, and transcripts are not persisted. See [PRIVACY.md](PRIVACY.md).

## Attribution and trademarks

This project is based on [Pookify](https://github.com/eyadhammouda/pookify), used under the MIT
License. It is an independent project and is not affiliated with or endorsed by GitHub or Apple.
See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) and [TRADEMARKS.md](TRADEMARKS.md).

## License

MIT. See [LICENSE](LICENSE).
