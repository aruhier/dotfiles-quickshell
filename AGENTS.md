# AGENTS.md

A Quickshell status bar with a fixed visual identity (dark bar, teal accent,
pill-shaped module groups) and a fixed per-monitor module layout. Not meant to
grow new features beyond what's already here unless asked.

**Source of truth for any shared visual value is `themes/`** — `Theme.qml`
(bar palette, type, bar geometry) and `NotificationTheme.qml` (the floating
surfaces' palette, type, radii, panel insets, and the one gesture bump those
surfaces share). They win over any prose, including these notes. A value only
one file reads — a gesture's own distances and springs, a surface's own
metrics — lives in that file, next to the comment that says why it is what it
is. Equal values of the same kind are bound, not repeated. See `notes/rendering.md`.

## Keep this file short

This file is a router, nothing else. It stays under ~60 lines. Anything longer
than a line — a measurement, a rejected alternative, the reasoning behind a
non-obvious choice — goes in the matching `notes/` file, not here. When a note
grows a new subject, add a `notes/` file and one row below; don't inline it.

Notes are written for agents, so long-form belongs there: measurements,
rejected alternatives, why something is the way it is. Code comments stay short
and say *why* (see `notes/conventions.md`).

## Read before writing code

| File | Covers |
|---|---|
| `notes/layout.md` | File tree, what each module/service/shared type does, the `qs.*` import rule, per-screen module layout |
| `notes/conventions.md` | Comment style, `BarModule`/`StyledText`/`Icon`, `pragma ComponentBehavior: Bound`, `scripts/lint.sh`, ideas considered and rejected |
| `notes/style.md` | Visual rules beyond Theme.qml: bar geometry, group/pill construction, spacing, easing on width changes |
| `notes/qml-gotchas.md` | QML and Quickshell traps already hit here — binding cascades, Loader visibility, anchoring re-fire |
| `notes/quickshell-quirks.md` | Upstream Quickshell bugs and the local workaround for each, to remove when fixed; walk it on every Quickshell upgrade |
| `notes/limitations.md` | Per-module known limitations, and which are deliberate; the only note for Mpd, Weather, Tray and the calendar |

## Read when touching a subject

| File | Covers |
|---|---|
| `notes/rendering.md` | Animation and refresh rate: the 60Hz cap and its two real fixes, `FrameSpring`, idle-CPU cost of running animations, Vulkan RHI |
| `notes/text.md` | Font weight via Inter's `wght` axis, hinting, and where text has to land on the pixel grid to stay sharp |
| `notes/popups.md` | Hover popups' unfold/fold: springs, first-frame hold, slack, Hyprland's popup fade |
| `notes/panels.md` | Control center: per-screen placement, slide animation, visibility races, click-triggered popups |
| `notes/notifications.md` | The notification daemon, toasts and control-centre rows: staged gestures, the incremental list, replacements, IPC |
| `notes/osd.md` | The OSD: staged springs (the reference for every other gesture), script messages, audio device changes, lock-key reads, contrast over bright windows |
| `notes/battery.md` | What UPower gets wrong here, and why the critical pulse is bounded |
| `notes/backlight.md` | `BacklightService` sysfs reads and inotify |
| `notes/sunsetr.md` | Sunsetr widget: event socket, toggle, right-click menu, suspend via a systemd timer |
| `notes/privacy.md` | Mic, screen-share and camera detection from PipeWire nodes and links |
| `notes/autohide.md` | Per-workspace bar hiding for OLED: rules, IPC overrides, delay/slide/peek, special workspaces |
| `notes/workspaces.md` | Hover previews via per-window screencopy |
| `notes/review.md` | "Full review" on request: two read-only agents, one Quickshell/Hyprland correctness, one code quality |
| `notes/method.md` | How to screenshot and verify visually, probe a running shell, and measure CPU/frames without fooling yourself |
