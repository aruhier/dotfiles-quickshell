# Quickshell quirks

Upstream Quickshell behaviour this repo works around, one entry per quirk,
so a workaround can go when upstream fixes it. "Seen" gives the version and how
it was established, "Workaround" what to grep for, "Fixed when" how to tell. The
reasoning behind each workaround stays in its subject note; this file only
indexes it.

When upgrading Quickshell, walk this list. Re-test the original failure
before removing anything (see the lesson at the end of `notes/privacy.md`).
Our own QML traps, not upstream's, are in `notes/qml-gotchas.md`. The `src/`
paths are Quickshell's; `connection.cpp` is the one in
`src/wayland/hyprland/ipc/`.

## Hyprland IPC

- **`refreshToplevels()` never takes a window off its old workspace's
  `toplevels`.** It re-points `t.workspace` and inserts into the new list;
  only the `movewindowv2` handler removes from the old one. A refresh whose
  reply lands before a move's `movewindowv2` leaves the window in both lists
  until it closes or the old workspace is destroyed. `openwindow` for an
  already-known address leaks the same way.
  - Seen: 0.3.1 and 0.3.2, read in `connection.cpp` (`refreshToplevels`, the
    `movewindowv2` handler) and `workspace.cpp` (`insertToplevel`). The race
    itself is inferred, not reproduced. A pinned window is *not* a trigger on
    Hyprland 0.56: it sends `movewindowv2` (tested live, 2026-09-29).
  - Workaround: every reader filters `t.workspace === ws`:
    `Workspaces.qml` (`windows`), `WorkspacePreviewPopup.qml` (`shows()`),
    `Bar.qml` (`singleTiledOn`). Detail: `notes/workspaces.md`.
  - Fixed when: `refreshToplevels()` removes the toplevel from the workspace
    it leaves.

- **A refresh asked for while one of the same kind is in flight is dropped,
  not queued**, and nothing signals when one lands.
  - Seen: 0.3.1 and 0.3.2, read in `connection.cpp`: each `refreshX` returns
    early on its `requestingX` flag.
  - Workaround: `services/HyprlandRefreshService.qml` coalesces every ask and
    sends each refresh twice. Detail: `notes/autohide.md`.
  - Fixed when: a refresh asked mid-flight is re-run after the current one,
    or a completion signal exists. The service could then call straight
    through, or go.

- **Events don't update `lastIpcObject`.** `floating`, `hidden`, `grouped`
  and window geometry only change on `refreshToplevels()`; monitor
  `x/y/width/height/scale` and `transform` only on `refreshMonitors()`.
  Quickshell runs that one itself only on connect, `configreloaded`,
  `monitoraddedv2`, and when a destroyed workspace leaves a monitor without one.
  - Seen: 0.3.1, observed; the list of refreshes read in 0.3.2's
    `connection.cpp`.
  - Workaround, windows: `shell.qml` refreshes toplevels on the events in
    `toplevelEvents`; `WorkspacePreviewPopup.qml` refreshes both on open.
    Detail: `notes/autohide.md`, `notes/workspaces.md`.
  - Workaround, scale: a scale change on a connected output (kanshi setting it
    after the hotplug, a monitor rule) triggers no refresh, so every snap would
    keep the old scale. It does change the logical size, so `shell.qml`
    refreshes monitors on any screen's `geometryChanged`.
  - Fixed when: `lastIpcObject` follows the matching events.

- **`workspacev2` is applied to the *focused* monitor.** Moving a workspace
  to another output makes Hyprland switch the old output to a new
  workspace, and Quickshell credits that switch to the wrong monitor.
  - Seen: 0.3.x, observed; still in 0.3.2's `connection.cpp`.
  - Workaround: `shell.qml` refreshes monitors on `moveworkspacev2`. Detail:
    `notes/autohide.md`.
  - Fixed when: a workspace moved off a bar's output leaves that bar on the
    output's real workspace with the refresh removed.

- **`focusedmon` is read as `MONNAME,WORKSPACENAME`, but Hyprland 0.57 sends
  the workspace id there**, as in `focusedmonv2`. Focusing another output sends
  no `workspacev2` that would correct it, so that monitor is left with no active
  workspace (no focused pill anywhere), or with one whose *name* is that id
  (id 8 gives the workspace named "8", which is id 10).
  - Seen: Quickshell 0.3.2, Hyprland 0.57.0, 2026-10-28: captured on socket2
    (`focusedmon>>DP-1,4` with workspace 4 named "f") and read in
    `connection.cpp` (`focusedmon` handler).
  - Workaround: `shell.qml` refreshes monitors on `focusedmonv2`, which resets
    each one's active workspace. It uses `HyprlandRefreshService.monitorsNow()`,
    which skips the 50ms lead because the wrong state is visible. The null still
    reaches QML first, so `Bar.qml` holds the last non-null `workspace`;
    without that, focusing a hide-listed output showed its bar for one
    `hideDelay`.
  - Not covered: a workspace credited by a name/id clash keeps its wrong
    `monitor` until a workspace refresh, which nothing here sends.
  - Fixed when: Quickshell reads `focusedmonv2`'s id, or Hyprland sends the
    name in `focusedmon` again. Check: with the refresh removed, focusing a
    workspace on another output by keybind moves the accent pill.

- **Submaps exist only as `submap>>` events**, with no current-state
  property, so a shell built mid-submap sees none until the next change.
  - Seen: 0.3.2, nothing about submaps in `src/wayland/hyprland/ipc/`.
  - Workaround: `services/SubmapService.qml` seeds from `hyprctl -j submap`.
    Detail: `notes/layout.md`.
  - Fixed when: `Hyprland` exposes the active submap as a property.

- **`Hyprland.dispatch` can't carry a plain `hl.*` call.** With a Lua config,
  its string ends up wrapped in `hl.dispatch(...)`.
  - Seen: 0.3.2's `dispatch()` sends `dispatch <string>` unchanged, so the
    wrapping is Hyprland's.
  - Workaround: `shared/EdgeRelease.qml` runs `hyprctl eval` in a `Process`.
    Detail: `notes/autohide.md`.
  - Fixed when: a raw eval is available from QML.

## Screens and windows

- **An unplugged output's `ShellScreen` dangles instead of going null.** It
  stays truthy and emits no change, so `screen || fallback` never falls back
  (`qs log`: `attempted to use dangling screen object`).
  - Seen: 0.3.1, in the live log after a DP-2 unplug.
  - Workaround: `NotificationService` and `OsdService` clear any stored
    screen missing from `Quickshell.screens` on `screensChanged`.
  - Fixed when: a stored `ShellScreen` reads null after its output goes.

- **`Hyprland.monitorFor()` is a one-shot lookup.** A binding on it doesn't
  re-run when `Hyprland.monitors` changes. When an output drops out and comes
  back, the binding is left holding the deleted monitor or null until a
  reload.
  - Seen: 0.3.1, after DP-2 flapped (`qs log`: `Got removal for monitor
    "DP-2" which was not previously tracked`), 2026-10-03.
  - Workaround: `Screens.monitorFor()` finds the monitor by name in
    `Hyprland.monitors.values`, which notifies; `Bar.qml` and `scaleFor()`
    use it.
  - Fixed when: a binding on `Hyprland.monitorFor()` follows an output
    being removed and added back.

- **Layer-shell windows never get their real `QScreen`**, so Qt's animation
  driver reads the wrong vsync interval and drops every GUI-thread animation
  to about 60Hz.
  - Seen: a `Screen.name` probe in a window shown on DP-1 read HDMI-A-1, the
    primary one.
  - Workaround: `//@ pragma Env QSG_USE_SIMPLE_ANIMATION_DRIVER=1` in
    `shell.qml`. Detail: `notes/rendering.md` (FrameSpring is a separate,
    Qt-side cap and stays).
  - Fixed when: the default driver runs at the output's rate without the
    pragma, measured as in `notes/method.md`.

- **A `PopupWindow`'s `screen` isn't the output it's shown on.** A popup
  anchored to the bar on DP-1 read HDMI-A-1, so a scale looked up through it
  was 1.
  - Seen: 0.3.1, logged live from the weather popup (2026-09-29).
  - Workaround: `AnchoredPopupWindow` reads `_barScreen` off the anchor's
    window. Detail: `notes/style.md` (`snapSurface()`).
  - Fixed when: a popup's `screen` matches its anchor window's.

- **A `HyprlandFocusGrab` listing a `PopupWindow` blocks pointer input to
  that popup.** With `windows: [popup, barWindow]` and the grab active, the
  popup got no hover or clicks at all; `cleared` did fire on an outside
  click.
  - Seen: Quickshell 0.3.2, Hyprland 0.57.2, 2026-11-18, on Sunsetr's
    right-click menu: a `HoverHandler` per row logged nothing with the grab
    active and every row's hover with `active: false`, cursor moved the same
    way both times. Not narrowed down to Quickshell or Hyprland; a grab on
    a `PanelWindow` alone is untested.
  - Workaround: no grab; the menu closes when the cursor leaves it, like the
    hover popups. Detail: `notes/sunsetr.md`.
  - Fixed when: a popup inside an active grab gets hover and clicks.

## Process and lifecycle

- **A `Process` that fails to start only clears `running`**; `exited` never
  fires, so a retry hung on `onExited` never runs.
  - Seen: 0.3.1 and 0.3.2, read in `src/io/process.cpp` (`onErrorOccurred`
    emits only `runningChanged`; `onFinished` emits `exited`, then
    `runningChanged`).
  - Workaround: `BacklightService`'s resync, `MpdService`'s idleloop restart,
    `EdgeRelease`'s retry and `SunsetrService`'s `ctlProc` act on `running`
    falling. Detail: `notes/backlight.md`, `notes/limitations.md`.
  - Fixed when: a failed start emits `exited` (or an error signal).

- **`onAnchoring` can run with the anchor item in no window**: `TypeError:
  Cannot read property 'mapFromItem' of null` from `AnchoredPopupWindow.qml`,
  during a reload with a hover popup open.
  - Seen: 0.3.2, three reloads in a row, then never again, nor in 92 reloads of
    a minimal `qs -p` test. Cause unknown: a reload does take the old bar's
    window away, but it hides the popup first.
  - Mitigation, not a verified fix: `onAnchoring` returns early on a null
    `contentItem`, and the next anchoring recomputes.
  - Fixed when: unknown. If it comes back, log the popup's state and a stack
    trace in `onAnchoring`.

- **The config watcher can lose a file replaced by a new inode** (`sed -i`):
  later edits to it, in place or not, no longer reload the shell.
  `systemctl --user restart quickshell` resets it.
  - Seen: 0.3.2, twice, not narrowed down. Once a lazily loaded file
    (`AnchoredPopupWindow.qml`) stayed unwatched even after a reload; the other
    time a reload did run, but the bar kept `themes/Theme.qml`'s old value.
  - Workaround: edit in place, and only trust what you see or measure once a
    reload has run after the write. Restart when none comes.
  - Fixed when: an inode-replacing edit still reloads.

- **A failed `Socket` connect raises no change on `connected`**, and logs a
  `ServerNotFoundError` warning each time. Setting `connected = true` again
  retries. A peer closing the connection does clear it.
  - Seen: 0.3.2, 2026-11-18: `connected` stayed false through failed attempts
    with no `connectedChanged`, and the log gained a warning per attempt. The
    retry needs 0.3.2: its changelog fixes attempts made after a failed one.
  - `Socket` does have an `error` signal (`src/io/socket.hpp`), not tried here.
    It could replace the timer's trigger, not the lock watch, which is what
    avoids attempts while the daemon is stopped.
  - Workaround: `SunsetrService` retries on a timer, only while
    `sunsetr.lock` exists. Detail: `notes/sunsetr.md`.
  - Fixed when: a failed attempt no longer logs a warning; plain retries would
    then do.

- **No SIGTERM handling, and no QML hook tells quit from reload.**
  `Component.onDestruction` fires on reload too, after the new bars exist.
  - Seen: 0.3.2, whose sources install no handler for it (only for crashes).
  - Workaround: the Hyprland Lua side reverts EdgeRelease on `layer.closed`.
    Detail: `notes/autohide.md`.
  - Fixed when: QML can run on quit, distinct from reload.

- **`PersistentProperties` only persists as a direct child of a
  `Singleton`/Scope.** Detail: `notes/qml-gotchas.md`.
  - Seen: 0.3.1, probed with a `qs -p` config.
  - Workaround: `NotificationService` is a `Singleton`, not a `QtObject`.
  - Fixed when: one inside a `QtObject` singleton keeps its value over a reload.
