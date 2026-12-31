# Backlight

`services/BacklightService.qml`. Nothing polls.

- **Discovery: `Qt.labs.folderlistmodel`** over `/sys/class/backlight` with
  `showDirs: true`: the entries are symlinks to directories. Nothing else in
  Quickshell can list a directory. `rank()` puts real devices before
  `acpi_video*` (a mirror) and `nvidia*` (often a stub).
- **Values: two `FileView`s.** `reload()` fires `onLoaded` even for identical
  bytes, so the parse lives there. `brightness` is watched: a userspace write to
  it (brightnessctl) does raise an inotify event, checked live.
- **`actual_brightness` is watched too**, only as a trigger to re-read
  `brightness`: the kernel notifies *that* file for changes it makes itself
  (firmware-handled Fn keys). Unverified, no such machine at hand.
- **The perceptual curve is in QML**: `percent = (raw/maxRaw) ^ (1/exponent)`,
  exponent 4, inverse on write. `nudge()` forces at least ±1 raw, so a step at
  the dark end is never dead. Writes clamp to `minRaw: 1`.
- **Two entry points**: `bump(steps)` for wheel notches, 0.05 each, and
  `bumpPercent(points)` for the `osd brightness` IPC call.
- **Writes run `brightnessctl -d <device>`**: the node is root-owned, and it has
  the logind helper.
- **`raw` updates before the write runs**, so the label tracks the wheel.
  `Process.exec()` isn't a queue, so a burst parks its latest target in
  `pendingRaw`.
- **Reads are ignored while writing**, and the file is re-read once after the
  last write. Otherwise a write's own inotify event lands mid-burst with the
  previous value, and the next notch starts from it.
- **The resync hangs on `running` falling, not `onExited`**, which never fires
  when brightnessctl is missing (`notes/quickshell-quirks.md`).

## Rejected

- **Polling the values** on a timer: the watch works.
- **`brightnessctl --exponent` for the curve**: ties it to the installed version.
- **Allowing raw 0**: switches the panel off, with only another backlight write
  to undo it.
