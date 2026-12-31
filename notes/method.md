# Verification method

## Screenshots

```sh
hyprctl monitors -j                  # geometry; -o and -g are exclusive
grim -g "2560,0 3840x28" out.png
```

- **`-g` takes logical coordinates in the compositor's layout, the PNG is in
  physical pixels.** On a scaled output, divide the scale back out.
- **Grab a few px past the bar's height**: at a fractional scale the last row
  sits on a partial device pixel, and an exact crop seems to miss the border.
- **`+repage` after each ImageMagick `-crop`**, or the next crop measures from
  the original's origin.
- **Look at what is behind the target first**: a closed panel's region shows
  whatever window is there, the user's mail included.
- **Compare the aggregate first**: measure a group's total width before zooming
  on icons. A spacing error spread over many gaps passes every per-glyph check.
- **Gaps**: a brightness-threshold column scan, clustering columns into glyphs,
  beats a raw pixel diff, which antialiasing fills with false positives.
- **Wait for a popup to settle before a still** (500ms of dwell, then ~380ms):
  its content is still fading in before that and looks see-through.

**For motion, one still shows nothing.** Take a burst of thin `grim` captures
across the moving edge (~12ms apart, timestamped names) and diff each against a
reference, triggering the gesture from inside the loop. For same-tick property
races, log the values per frame instead.

## Driving Hyprland for a test

- `hyprctl dispatch` takes Lua: `hl.dsp.focus({workspace = "s"})`,
  `hl.exec_cmd(cmd, {workspace = "f"})`. There is no `silent`, so exec switches
  to that workspace.
- `hl.dsp.window.close({address = ...})` **ignored the address and closed the
  active window**, the terminal running the session. Kill test windows by pid.

## Testing another scale

Kanshi owns the outputs: it disables any its profile doesn't name (a headless
one included) and sets DP-1's 1.25, which the Lua config doesn't.

1. `systemctl --user stop kanshi.service`.
2. One `hyprctl eval` setting the test output's scale *and* re-stating the
   others in full, with kanshi's values. Any `hl.monitor` re-applies every rule,
   so an output left out loses its scale or its `bitdepth = 10`.
3. Focus the test output (`hl.dsp.focus({ monitor = "DP-2" })`): toasts and the
   panel open on the focused one. Test them separately, since no toast shows
   while the panel is open.
4. `qs ipc call debug textGrid` (notes/text.md), plus a `grim -o` to see it
   landed there.
5. Restore the test output's rule in full, start kanshi, and check
   `currentFormat` and `refreshRate` against the start.

Hyprland only takes scales giving a whole logical size: on 2560x1440, 1, 1.25,
1.333, 1.6, 1.667 and 2. 1.2 silently becomes 1.25.

## Probing Quickshell state without disturbing the running bar

`qs -p <dir>` on a throwaway `shell.qml` reads live service state. **`console.log`
is invisible by default**, which looks just like code that never ran:

```sh
qs -p /tmp/probe --no-color --log-rules 'qml=true' 2>&1 | grep 'DEBUG qml:'
```

Logs also land in `/run/user/1000/quickshell/by-id/*/log.qslog`, readable with
`qs log`. A change that "did nothing" may have failed to load and left the shell
on its last good config: check there first.

- Have the probe load the real source, not a pasted copy.
- Run the old and new logic side by side over the same live state.
- For a timing fix, trust only a restarted process: after many hot reloads,
  stale instances can still react and log.

## Measuring CPU, frames, and idle cost

- **Wait ~6s after every edit.** A reload burns a few hundred ms, and sampling
  through it gives pure noise. `touch` doesn't trigger a reload; the contents
  have to change.
- **Idle check**: `strace -f -c` shows no `sendmsg` when truly idle, ~90/s when
  rendering every frame at 90Hz. If `kernel.yama.ptrace_scope = 1` blocks it, use
  per-thread **voluntary context switches** from `/proc/<pid>/task/*/status`,
  sampled twice: ~1.2 wakeups per vblank on an output means it renders every
  frame. That says which windows render, where `%CPU` only says "high".
- **`QSG_RENDER_TIMING` is block-buffered into a file**, so a short phase can
  read as zero frames. Launch under `stdbuf -o0 -e0`, append to one log and slice
  it by offset; truncating it mid-run doesn't work.
- **A log in `FrameSpring`'s `onValueChanged` counts integration sub-steps**, 4
  per frame at 60Hz and 1-2 at 240Hz, not frames.
- **`pkill -f 'qs -p'` kills its own shell**, whose command line matches. Kill a
  probe by pid.
- **Bisect by layout**: empty `mainLayout`/`defaultLayout` in `shell.qml`,
  reload, and add modules back in halves. It also separates the modules from the
  always-built windows (toasts, control centre, OSD).
