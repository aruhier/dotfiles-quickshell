# Sunsetr

`modules/Sunsetr.qml` over `services/SunsetrService.qml`: the state at a glance,
a click to enable or disable, a right-click menu to suspend, and on hover the
period, temperature, next change and location (plus gamma when not 100% and the
preset when not `default`). In `mainLayout` only.

## Event source

sunsetr (0.12.6) broadcasts on `$XDG_RUNTIME_DIR/sunsetr-events.sock`, one JSON
object per line; a new client gets the current state straight away. A Quickshell
`Socket` reads it, so nothing is forked. Events
(https://psi4j.github.io/sunsetr/advanced/ipc.html):

- `state_applied`: `active_preset`, `period`, `state` (`stable` |
  `transitioning`), `progress`, `current_temp`, `current_gamma`,
  `target_temp`/`target_gamma`, `next_period` (RFC 3339 with nanoseconds, which
  JS `Date` won't parse, so the fraction is cut to ms)
- `period_changed`: `from_period`, `to_period`
- `preset_changed`: `from_preset`, `to_preset`, `target_*`
- `config_changed`: `target_*`

Periods: `day`, `sunset`, `night`, `sunrise`, `static`. Mode and location aren't
on the socket: `sunsetr get --json` gives them, on connect and on a preset or
config change.

## Enabled = connected

"Disabled" means the daemon isn't running: sunsetr has no pause, and stopping it
resets gamma. A click runs `sunsetr stop` (which also stops one started outside
systemd) or `systemctl --user start sunsetr.service` (so it isn't the shell's
child).

- **Connects are keyed on `$XDG_RUNTIME_DIR/sunsetr.lock`**, watched with a
  `FolderListModel`: a clean exit removes it, so a stopped daemon gets no
  attempts, each of which would log a warning.
- **With the lock up and no connection, a timer retries** from 1s, doubling to
  10s. The cap is low because a killed instance leaves its lock and the next
  reuses the file: no change is raised, and only the timer finds it.
- The lock appears just before the socket, so one `ServerNotFoundError` per
  start and one `PeerClosedError` per stop are normal in the log.
- On disconnect every socket-fed field resets, and until the first
  `state_applied` the module shows the neutral bulb and "Connecting…".
- The module hides only when `sunsetr` isn't on PATH, checked once at start.
  Stopped, it has to stay clickable.

## Right-click menu

"Enabled" and "Suspend for" 30 min / 1 / 2 / 4 / 8 h, as a flat list of
`MenuRow`s. It is a `HoverPopup` whose `anchorHovered` is `menuOpen` and the
module's hover, since Quickshell has no QML-built native menu, so it folds once
the cursor leaves both. A second right click, a left click or a pick closes it
at once. A pick runs its action before closing: `close()` tears down the rows.

**A suspend** stops sunsetr and creates `sunsetr-resume.timer`:
`systemd-run --user --collect --on-calendar="<UTC time> UTC"`, starting
`sunsetr.service`.

- Absolute time, not `--on-active`: that clock stops during sleep, and its
  resume time can't be read back. UTC, so a DST change can't make it ambiguous.
- `--collect`, or a failed resume stays loaded and its name blocks the next one.
- A loaded transient unit's name can't be reused, so an earlier timer is stopped
  first.
- Read back with `systemctl --user show` at start and after every command, so
  "Suspended until" survives a reload; and every 30s once the time has passed,
  in case sunsetr didn't come back.
- Enabling cancels the timer, and so does sunsetr connecting while one is
  pending. The exception is the read-back right after our own suspend
  (`ownSuspend`), which can land before the socket notices the stop.

## Glyphs

A filled bulb whenever the screen is warmed (night, sunset, sunrise, and the
static mode), an outline whenever it is neutral: day, stopped or connecting. The
*colour* follows the daemon, dimmed only while stopped, so a running daemon by
day doesn't read as off. Not the sun and moon, which Weather uses beside it.
Size and offset were set by eye; it is an `InkIcon` (`notes/style.md`).

Not exercised live: a real sunset/sunrise transition, and preset switches.

## Rejected

- **Closing the menu on an outside click with `HyprlandFocusGrab`**: with the
  grab active the popup got no pointer input at all
  (`notes/quickshell-quirks.md`). The user preferred close-on-leave to a
  screen-sized click catcher.
- **A blind reconnect timer**: a warning per attempt, for as long as sunsetr is
  stopped.
- **Watching the socket instead of the lock**: `FolderListModel` doesn't list
  sockets.
