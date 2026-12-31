# Bar auto-hide

Hides the bar on chosen workspaces, to keep a static strip off an OLED.

| Where | What |
|---|---|
| `shell.qml` | config: `barHideOn`, `barHideDelay` |
| `services/BarVisibilityService.qml` | the override maps and what each action does |
| `Ipc.qml` | the `bar` target: bar lookup, errors, the OSD message |
| `modules/Bar.qml` | the state machine |
| `shared/EdgeRelease.qml` | the sync to the Hyprland config |

## Model

The bar on an output is hidden when, first match wins:

1. its **output override** (`visibility <action> <monitor>`) is set;
2. its current workspace has a **workspace override**
   (`visibility_workspace …`), which follows it to any output;
3. `barHideOn["*"]` or `barHideOn[<monitor>]` lists the workspace **and it has
   exactly one tiled window**. A number matches the id, a string the name, and
   they aren't interchangeable: ids 1-8 are named `a s d f u i o p`, and id 10
   is named `"8"`.

**Counting windows**, for the rule only (an IPC `hide` ignores the count):

- All tiled windows count, on screen or not. Two stacked in one scrolling
  column count as two, since Quickshell can't see columns. A tab group counts
  once, by its first member: inactive tabs are *not* `hidden` in Hyprland.
- An empty workspace shows the bar, so its first window resizes once.
- `floating`, `hidden` and `grouped` are only in `lastIpcObject`, which no event
  updates, so `shell.qml` refreshes toplevels on the window events, through
  `HyprlandRefreshService`. That coalesces asks over 50ms and sends each twice,
  because Quickshell drops a refresh asked while one is in flight.
- A window not fetched yet is *not* counted. Counting it as tiled would bring
  the bar back for a moment whenever a floating dialog opens.

**Overrides**:

- Output beats workspace: the output call means "completely".
- `toggle` in auto forces the opposite of what shows now; while forced, it
  always goes back to auto, even if nothing visible changes (the OSD says
  "auto").
- Kept in memory, so a reload drops them. Keyed by name, so an output's survives
  an unplug, and because Hyprland gives a named workspace a new negative id each
  time it is created. A rename drops the override.

**Special workspaces need no handling**: Hyprland never reports one as a
monitor's regular workspace, so `activeWorkspace` is never special.

**Moving a workspace to another output** needs a monitor refresh
(`moveworkspacev2` in `shell.qml`): Quickshell credits the old output's switch
to the *focused* monitor. A focus change between outputs needs one too, and
`Bar.qml` holds its last non-null `workspace` over the gap; both in
`notes/quickshell-quirks.md`.

## Motion and reserved space

Three modes: shown (reserves space), hidden, and peek (overlays, reserves
nothing). One gesture for all: the bar slides out of the top edge, critically
damped (~170ms), with no bump, which would open a gap above it.

- **A rule-driven hide waits `barHideDelay`**, so passing through a workspace
  resizes nothing. The delay restarts while anything holds a peek.
- **Showing is immediate.**
- **Space follows `hiddenAfterDelay`, not the slide**: given up as the bar
  starts up, reserved as it starts down, so windows move with it. Released after
  the slide, it read as two motions with an empty strip between.
- **Cold start applies the first workspace as is** (`settleFirstWorkspace()`):
  Hyprland's state arrives after the bar is built. A reload hides this, the data
  being there already.
- **A fullscreen workspace skips the delay and the slide**
  (`settleFullscreen()`), or the bar draws over the incoming window. Not while a
  peek holds the bar. It reads `HyprlandWorkspace.hasFullscreen`, so a
  client-only fullscreen isn't seen.
- **IPC calls skip the delay** (`skipDelay()`), through the service's
  `overrideApplied` signal, and flash the new state on the OSD.
- Toasts drop their bar offset where the bar reserves no space. That jumps
  rather than slides, and a peek can overlap a toast; both accepted.

### Peek

- **Trigger**: a 1px input strip (`mask`) at the top edge, 250ms of rest,
  restarted by more than 40px of travel along it, since the edge is a path
  between side-by-side outputs. 400ms of grace on leaving.
- **Held** by the cursor, a hover popup or tray menu anchored to *this* bar, or
  the notification panel on this output. The tray icon clears its entry when
  destroyed: an app quitting with its menu open may never send `closed`.
- **Opening the panel peeks** rather than shows, since reserving space would
  resize every window twice. Closing it hands over to the grace timer.
- **Timed**: `qs ipc call bar peek <seconds> <monitor>`. It skips the hide
  delay, so it lasts the full time; a second call restarts it; on a shown bar it
  returns "nothing to peek". It ends without grace unless the cursor is on the
  bar, and early when the bar is shown for real or on a `hide`. Capped at a day:
  `Timer.interval` is an int, and an overflowed one never fires.
- `peeking` is derived, never stored: a flag reset by a handler could be wrong
  for one turn.

The hidden surface stays mapped and transparent, and renders nothing at rest.
Switching `exclusionMode` is a plain commit, no remap.

## Edge-to-edge window (`quickshell.bar_autohide`)

When the bar gives up its space over exactly one tiled window, that window also
loses gaps, border and rounding. `EdgeRelease.qml`, one per bar, runs
`hyprctl eval 'quickshell.bar_autohide(output, name)'`, with `nil` once the bar
takes its space back. The Lua side is `~/.config/hypr/conf/quickshell.lua`, not
in this repo.

- **Quickshell drives it** because a static `w[tv1]` rule can't see whether the
  bar is hidden. Two predicates would disagree in timing: two resizes.
- **A peek changes nothing**: it doesn't touch `reservesSpace`.
- **Leaving keeps the release** (`releasedWorkspace`) while that workspace would
  still hide the bar on the same output with one tiled window. A round trip then
  makes no call, and the window doesn't jump on return. One workspace per
  output.
- **`Hyprland.dispatch` can't carry it**: in Lua mode it wraps the string in
  `hl.dispatch(...)`.
- **Resent** on `configreloaded`, which drops runtime rules, and once at start,
  which undoes a release left by a shell that died hidden. The start one is
  deferred, or it would send `nil` before the bar settles on its workspace.
- **A failed call is retried once**, 2s later. Not in a loop: a missing Lua
  function fails every time.

On the Hyprland side:

- **A rule field can't be unset**, so the release writes the edge fields into
  the workspace's id rule, and the revert writes the global values back.
- **Any runtime workspace rule re-places the persistent workspaces**: each goes
  to its rule's monitor, or to the *focused* one if the rule names none (0.56.2
  and 0.57.0, tested live). So each is first pinned to the monitor it is on, and
  again on every `workspace.move_to_monitor`, or a refresh from something else
  (fullscreen on a scrolling workspace) sends a moved one back to a stale pin.
  The cost: after an unplug, workspaces stay where they were moved.
- **Special workspaces have `id = nil`** in `hl.get_workspaces()`. Comparing it
  throws and skips every workspace after it.
- **Shell stopped or crashed**: `layer.closed` on the last `quickshell-bar`
  surface of a monitor reverts it. Quickshell can't do this itself: it doesn't
  handle SIGTERM, and `Component.onDestruction` also fires on reload. A reload
  opens the new bar first, so it doesn't trigger. The closing surface is still
  listed inside its own handler, hence the address check.
- **Output unplugged**: `layer.closed` can't name a monitor that is gone, so
  `monitor.removed` releases too. Not tested with a real unplug.
- Saving any file of the Hyprland config reloads it. To try a handler without
  that, register a copy with `hyprctl eval`.

## `unhide`, not `show`

`qs ipc call bar visibility show DP-1` fails: Quickshell's CLI takes `show` as
its own subcommand, even in argument position. A `--` before the arguments gets
it through, but a keybind shouldn't depend on that.

## Rejected

- **Hiding after N minutes without a workspace switch**: resizes windows at an
  arbitrary moment, mid-reading.
- **Driving it from Hyprland's Lua config over IPC**: pushed state goes stale on
  a Quickshell reload and duplicates what Quickshell tracks.
- **Overlaying the bar during the hide delay with its space already released**,
  or **peeking it over the released window on return**: covers the browser tabs
  just switched to.
- **Flipping the reserved space during Hyprland's workspace slide**: no hook.
- **Hiding over an empty workspace**: saves a resize, but the user wants the bar
  there.
- **A fade for rule-driven hides**: the user preferred one motion everywhere.
- **Fake fullscreen** instead of the edge rule: it is per window, follows it to
  other workspaces, and covers the layer the bar peeks on.
- **A separate `name:` workspace rule toggled with `set_enabled()`** for the
  release, so a revert needs no values: it depended on Hyprland not merging it
  into the workspace's id rule.
- **Cleaning up on shutdown inside Quickshell** (a watchdog process per bar, or
  `ExecStopPost=`): an extra idle process each, or only covers the systemd unit.
