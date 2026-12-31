# OSD

`shared/osd/OsdWindow.qml` is one bottom-centre pill for the whole process:
glyph, track and percentage for volume and backlight, glyph and word for a lock
key or a message. `OsdService` holds what is showing (`kind`), where (`screen`)
and a message's payload. It is held for 2500ms, part of which is the rise.

- **Painted as a notification surface**: colours come from
  `NotificationTheme`, geometry is its own. `quickshell-osd` needs the `blur`
  layerrule, plus `no_anim`, since the window springs itself in and out.
- **It rises out of the bottom edge.** `margins.bottom` is 0 and the resting
  gap is room *inside* the surface, because animating a layer-shell margin
  reconfigures the surface every frame. Hyprland masks blur by alpha, so the
  empty part costs no blur.
- **The resting place is a share of the output's height**
  (`bottomEdgeFraction`, 0.07), so it lands alike on 1440 and 2160 panels.
- **`AudioService.maxPct` (100)** is the ceiling for volume steps and the
  track's scale. A volume already past it becomes the ceiling for that step, so
  a step *up* from 130% doesn't land on 100.

## Who calls it

Keybinds and scripts go through `Ipc.qml`: the `osd` target's `volume`, `mute`,
`brightness`, `lock` and `message`, and the `bar` target, which shows a message
after an auto-hide override. The exception is a default audio device change,
which Quickshell sees itself (below). `show(kind, screen?)` lands on the
focused output when no screen is given, and a hide finishes where it started.

Everything is keybind-driven on purpose: a bind costs nothing until pressed,
where an evdev reader is a permanent process (see Rejected).

## Entry and exit are staged, off spring values rather than timers

The icon alone rises, on a plate that is just its padding, and the plate opens
around it. On the way out the plate narrows, the pill hops up as a wind-up, and
drops under the edge. Measured on DP-1:

| | entry | exit |
|---|---|---|
| glyph pill rises / drops | 0 → 245ms | 2843 → 3005ms |
| plate widens / narrows | 247 → 500ms | 2542 → 2810ms |
| bump | ~10px, apex ~310ms | ~18px, apex 2843ms |

Three latches, each set when a spring *value* reaches a place:

| latch | set when | releases |
|---|---|---|
| `risen` | `slide.value <= 0` | the widening |
| `narrowed` | `opened <= 0.2` | the wind-up |
| `wound` | `slide.value <= -bump` | the drop |

- **The stages must overlap**, or the gesture reads as separate beats. The
  widening starts inside the rise's settling; `narrowed` at 0.2 has the pill
  leaving while the plate still closes ~7px a frame. At 0.06 only an invisible
  residual was left and the exit read as three gestures.
- **Latches, not comparisons**: each spring crosses its trigger and comes back,
  so a bare `slide.value <= 0` would collapse the plate on the first dip.
  `wound` starts **true**, or a fresh shell winds the pill up into view.
- **An OSD re-shown mid-exit reverses** from wherever it is, for free.
- **`overshoot` (32px) is slack in the surface** on both axes: a window clips
  its contents. `travel` is still the distance the pill covers.
- **The rise is under damped, the drop isn't**: an undershoot would sink the
  pill below the screen and bounce it back. The closing width is damped past 1
  too, or it undershoots its own glyph.
- **The wind-up aims past `bump` and is caught by the latch**, so `bump` is the
  hop's height and the multiplier its speed. 1.5x; 2.5x read as a flick. It is
  nearly twice the rise's bump because it is a whole gesture, not a landing.
- **The drop aims 1.5x past the edge** and is parked once the pill clears it.
  Aimed at the edge, a spring decelerates into it and the last pixels creep.
- **To change the pace, scale the pair**: `stiffness / k²` with `damping / k`
  makes a spring k times longer and leaves its damping ratio alone. Never the
  stiffness on its own.
- Everything past the glyph is one `detail` item fading over
  `Ramp.reveal()` (0.45 → 0.80), and invisible at 0 so the track never lays out
  without room. Plain opacity, no layer (notes/text.md).

**Every show re-arms `slide`** (`onShowingChanged`). `OsdService.show` sets the
screen before the kind, so moving to an output with another `travel` re-parks
the pill through `snapTo`, which also overwrites the spring's target. If `to`
was already 0, nothing else would start it: no pill, then a ghost when the hide
timer fires. Don't retarget from `onTravelChanged` instead: `travel` also
changes with no show (an unplug mid-exit).

## Word pills and widths

A word pill hugs its word, up to a quarter of the output's logical width
(`maxWidthFraction`, never under `pillWidth`), then elides. The logical pixel is
about the same physical size on every output here, so a share of the width is
what follows a larger screen. Level pills stay at 420px.

- The surface is sized to that cap plus `overshoot`. It takes no input, but
  Hyprland redraws the whole box each frame while it animates, 1.5–1.8x the
  area of a level pill's. Idle cost is nil: it unmaps.
- **Moving to a narrower output mid-show**: `onMaxPillWidthChanged` cuts the
  plate to the new cap and retargets it (`snapTo` overwrites the target here
  too). The pill is centred off `implicitWidth`, not `parent.width`, which
  follows a configure later and put it 64px off centre for a few frames.
- **Accepted**: moving to a *wider* output clips up to 48px of a long message
  for ~2 frames, while the old buffer is still up. The clean fix is one surface
  width for all outputs, at the cost of more blur area on the smaller ones.

## Messages

`qs ipc call osd message <glyph> <text>`, for transient feedback from scripts;
anything worth keeping is a notification. A non-zero exit from `qs` means no
shell is answering. It exits 0 for a handler the shell doesn't have.

- The glyph is a literal Nerd Font character (bash: `$'\U000f02cb'`), always
  lit. Empty, it falls back to `󰋽`. Whitespace is flattened, since a newline
  wraps even in plain text.
- **Empty text is an icon-only pill** that never widens. `narrowed` is true
  outright for it: `Ramp.ramp` over an empty span is 1, so `opened` would never
  fall and the pill would never drop.

## Default audio device changes

When Pipewire's default sink or source moves to another device, `AudioService`
emits `defaultChanged(glyph, text)` and `OsdService` shows it. `󰓃` for a sink,
`󰍬` for a source, both when both move, with the node's `nickname` (then
`description`, then `name`). Two names are joined by an em dash between em
spaces, since `·` already means "a detail follows" here, or shown once if they
are the same.

**Compared by `node.name`, not the object**: a PipeWire or WirePlumber restart
recreates the nodes under the same names. What stays silent:

| case | why |
|---|---|
| shell start, reload | the first sighting per direction is a baseline |
| first 2s after Pipewire (re)connects | `grace`: WirePlumber can publish late, or pick a fallback before a USB DAC enumerates |
| `Pipewire.ready` is false | same |
| a null default | the gap between an unplug and the next pick, or nothing left to name |
| a short-lived fallback after a null | `settle` waits 1s then |
| new name, same label | the same device recreated |
| picking the device already in use | nothing changed; accepted, the audio scripts give no feedback of their own |

- `settle` is 100ms normally, to gather a card's sink and source into one pill,
  and **1s after a null default** (`sawGap`): a WirePlumber-only restart never
  drops `ready`, destroys every ALSA node, and may publish a fallback before the
  configured device is back. The cost is an unplug's pill arriving a second
  late. The restart and login paths were reasoned out, not exercised.
- `settle` reads `ready` and `grace` when it fires, not when armed, or a change
  pending across a quick reconnect is announced inside `grace`.
- No tracker is needed: `name`, `nickname` and `description` are constant and
  filled before a node is bound.
- `OsdService` must be built at start-up (`shell.qml` reads its `screen`), or
  the baseline would be taken by whatever first touched `AudioService`.

## Lock keys

**Nothing to subscribe to**: the kernel never raises an inotify event for
`/sys/class/leds/*/brightness` (checked with `IN_ALL_EVENTS` while the keys
were pressed), so the state is read on demand.

**`FileView` can't re-read synchronously.** `blockLoading` blocks the initial
load only; after `reload()`, `text()` still returns the old content, and
re-pointing `path` returns the first file's. So `LockKeysService` runs
`cat /sys/class/leds/*::<key>/brightness` (the glob covers hotplug and several
keyboards) and shows the OSD from `refreshed(key)`.

**A singleton is built on first use**, here a keypress. Any state it loads
asynchronously (a `FolderListModel` takes ~500ms) isn't there for that first
call; the `cat` has no such state.

### xkb unlocks a lock key on *release*

xkb locks on press but unlocks on release, so when turning a lock *off* the LED
changes only once the key comes up (114ms later in one measurement, however
long the key is held), while the bind reaches the shell ~12ms after the press.

**A lock key always toggles**, so a read equal to the value from before the
press is provably early. `LockKeysService` re-reads every 30ms until it
changes, and gives up after 1000ms (a keyboard with no LED). That needs a
known "before", so all three are read silently at creation. A side effect: an
IPC call that toggles nothing takes the full second to show.

## A fixed grey on a translucent plate loses its contrast over a bright window

The plate's rendered colour follows what is behind it, so a fixed grey track
(`#404040`) crosses it: +20 levels over a dark desktop, −5 over a white window
(at the plate's alpha then, 0.875). The track is therefore a tint *over* the
plate, `NotificationTheme.bgOverlay` (white at 10%): about +22 and +20 at
today's 0.94. The teal fill is opaque and needs nothing.

`bgButton` still has this at its one use, `NotificationCard.qml`'s action
chips. `bgOverlay` is the fix if it ever shows.

## Rejected

- **An evdev reader** for the lock keys: a long-lived process per keyboard plus
  hotplug handling, waking on every event.
- **Binding the lock keys on release** (`release = true`): Hyprland never fires
  them.
- **Glyphs by audio device** (headphones, TV, Bluetooth): `device.icon-name` is
  `audio-card-analog` on every node and only one sets a form factor, so it
  would be guesswork or a table to maintain.
- **Icon names in the message IPC**: there is no name→glyph table here, and a
  script can spell any glyph.
- **An `on` argument on the message IPC**: `qs ipc` has no optional arguments,
  and a script reporting what it did wants the lit glyph.
- **A wider level pill on large outputs**: only its track would get longer.
- **An opaque plate** for the track's contrast: the blur is the look. **An
  outline on the track** has the same problem as the fixed grey.
- **A drop shadow on the pill**: a few levels darker along the bottom edge and
  nothing else; the outline and the blur already define it.
