# Notifications

`services/NotificationService.qml` is the `org.freedesktop.Notifications`
daemon and owns every list and timer. `shared/notifications/` (toasts, cards)
and `shared/notificationpanel/` (the control centre) are thin views on it;
`modules/Notifications.qml` is the bar indicator. The surfaces are placed from
the screen, not from a bar module, so they are plain `PanelWindow`s rather
than `shared/popup/` types, with their own palette (`NotificationTheme`).

- **`Quickshell.Services.Notifications` is a compile-time option** (Gentoo:
  `USE=notifications` on `gui-apps/quickshell`). If notifications stop working
  after an upgrade, check that first.
- **Only one process can own the D-Bus name.** If another daemon gets
  installed, killing it isn't enough when it is D-Bus-activatable (swaync,
  dunst): mask its user unit.
- **The now-playing widget is a generic MPRIS client** (`MprisService`), not
  tied to MPD; MPD only shows there while `mpd-mpris.service` runs.
- **Do Not Disturb and history survive a reload, not a restart.** Do Not Disturb
  is kept by `PersistentProperties` (notes/qml-gotchas.md). For history,
  Quickshell's server re-emits its notifications to the new generation
  (`keepOnReload`, on by default), and `lastGeneration` is what stops them being
  toasted again. Their `time` restarts at the reload, and transients are
  dismissed.

## IPC

`qs ipc call notifications toggle|open|close|clear` (`Ipc.qml`), for keybinds.
A call has no widget to report a screen, so it targets the focused output.
`open` on an open panel does nothing, `close` closes it wherever it is, and
`clear` dismisses the history and closes the panel.

## The toast gesture

Staged like the OSD pill: **read `notes/osd.md`'s staging section first**.
Latches, overlapping stages and aiming springs past their target work the same
here; only the differences are below. The latches live on the delegate, since
every toast stages independently.

**What slides in is the icon alone**, on a plate 92px wide and 84px tall (the
card's insets mirrored around the icon), which then springs open to the card.
The content keeps the card's full size and position throughout and is only
*revealed* through the plate, so no text rewraps and no row reflows.

`NotificationPopupWindow` drives one number, `openWidth` (the spring).
`NotificationCard` derives `opened`, the plate's rect, the content's offset and
the reveal's opacity from it, and snaps every edge to the device grid. In the
control centre `openWidth` defaults to the card's width, so it all collapses to
the card's own rect.

Measured on DP-1, a 414px-wide toast:

| | entry | exit |
|---|---|---|
| icon pill slides | 0 → 214ms alone | leaves 229 → 450ms |
| plate opens / shuts | 214 → 714ms | 0 → 588ms, the last ~140 off the surface |
| bump | ~11px slide, ~8px per edge opening | 52px wind-up, 112 → 229ms |

### Plate

- **Centred sideways, pinned vertically.** The plate opens both ways from the
  middle of the card's width, but its height only grows downwards from where
  the icon is (`collapsedY`: 0 unless a three-line body makes the row taller
  than the 64px icon — test both shapes, a 2-line toast hides a bug there).
- **The height follows the width's progress, not its own spring**, so the
  edges land together. It uses the *clamped* progress: a bottom edge that
  overshot would open into the toast below.
- **The edges are snapped, the reveal is late.** A fractional plate edge
  shimmers (the clip is whole device pixels, the border isn't). The text fades
  in over the last quarter (`opened` 0.72 → 1), because the clip is a hard edge
  and would otherwise wipe it in letter by letter.
- **The reveal is `clip: true`, not a layer**, so text isn't resampled, and it
  is off once the plate is open. The shadow's `MultiEffect` stays outside the
  clipping item, or its blur would be cut.
- **The row keeps the card's full height** while the plate is small. An
  animated row height would reconfigure the layer surface every frame.

### Room for the overshoot

A window clips its contents, so the resting gap is room *inside* the surface:
`margins.right` is 0 and `mask` is the column, or the slack would swallow
clicks. On the left, `overshoot` is 24px: the slide's bump and the opening's
overshoot add up there, to ~17px. On the right they cancel, and the 8–10px edge
gap is enough — but at ζ 0.64 instead of 0.67 the plate would reach past the
screen edge.

`travel` is measured from the *collapsed plate's* left edge. From the card's,
most of the slide would happen off screen.

### Staging and tuning

- **The opening is released at `travel * 0.15`**, not at the resting line. Both
  stages move the icon left; released only once the slide has settled, the icon
  runs, stalls, and runs again.
- **`narrowed` is `opened <= 0.6`**: the hop has to start while the plate is
  still visibly closing, or the exit reads as three beats. At a fifth, a third
  and a half there was still a flat spot.
- **While leaving, the plate shrinks onto its own left edge** (`pinnedX`,
  latched when the exit begins), not onto the card's centre. A centred collapse
  drags the icon right at up to ~0.9px/ms against a hop pulling left, and no
  hop speed fixes that: slow ones stand still, fast ones turn with a yank.
- **The wind-up is stiff, critically damped and aimed 1.2x past the bump**, so
  it arrives near rest and the drop turns it round smoothly. How long a hop
  takes depends on the ratio of bump to aim, not on the bump's size.
- **The slide is far softer than the OSD's** (58/8.4 against 136/12.3): a
  toast's icon is off the surface for most of its travel, and at the OSD's
  constants the pill was on screen for only ~100ms.
- **To change a spring's pace, scale stiffness and damping together**, by the
  rule in `notes/osd.md`'s staging section.
- The exit ends by destroying the delegate, from inside the spring's own frame
  callback (`snapTo()` → `onRunningChanged` → `removeDisplayPopup()`).

The slide itself is `DismissSlide.qml`, shared with the control centre. The
window keeps what is specific to a toast: the `narrowed` gate, `closeX` and the
plate's spring.

## Rows in the control centre

**Dismissing** plays `DismissSlide` with no plate: an 18px wind-up, then off
the list's clip by ~345ms. 18 here reads the same as a toast's 52, most of
which is hidden by its collapsing plate.

- The dismissal happens *after* the gesture, from `finished`, through
  `NotificationService.dismissLater()`. That defers with `Qt.callLater`,
  because changing the model inside a spring's frame callback has segfaulted
  `QQuickRepeater::regenerate()`, and it checks each wrapper is still live.
- `Component.onDestruction` re-submits an exit cut short, so a click isn't
  lost if the delegate goes away mid-gesture.
- The card never dismisses anything: it emits `dismissRequested`, and the
  surface it is on decides. The Delete key goes through `itemAtIndex()`, with a
  direct call for a row that has no delegate.
- `Exit` snapshots its wrappers at the start. Reading the group's live list
  from the teardown segfaulted. If the group gained items meanwhile, the exit
  is `reset()` and the row arrives again with them; otherwise the row would
  stay parked past the clip.
- Whatever is leaving gets `enabled: false`.

**Arriving** is the same slide in from the clip (`playEntry` for a new
delegate, `enter()` for a kept row), settled by ~810ms with a ~17.6px bump. The
bump is the spring's own overshoot (~4.1% of the 454px travel), so it changes
with the panel's width.

- `arriving` on the wrapper says who plays it, and whoever plays it consumes
  it. A timed clear would be too early: `ListView` builds a new row at its next
  polish, after a `Qt.callLater` fires. Arrivals nobody played are dropped when
  the panel closes.
- A single row or a collapsed stack moves as a whole. In an expanded group only
  the one card moves, in or out.

**The rows around it jump**, both ways; see Rejected.

## The panel's list is incremental

The `ListView` reads `groupModel`, a `ListModel` of `NotifGroup` objects, so a
change touches one row instead of rebuilding every delegate and its shadow
texture. `notificationGroups` is the same rows as a list, for indexed access:
`groupModel.get(i)` sets up no binding.

- A group's `items` is reassigned whole, so an expanded group rebuilds its own
  cards. A collapsed one builds none (the Repeater's model is empty until
  `expanded`): ungated, an arrival into a collapsed group of 50 cost ~13ms.
- **Dead wrappers**: `ListView` releases a removed row later than the service
  drops its wrapper, and a dropped wrapper is a destroyed QObject: not null
  from JS, and it throws on any read. Every read is gated on
  `NotificationService.isLive()`, the one place that asks, since even `indexOf`
  throws on a dead object. Toasts read a snapshot instead
  (`PopupEntry.display`).
- `NotifGroup`s are cached by key and emptied, never destroyed, for the same
  reason; hence `peekCount` clamps at 0.
- A group rises on an arrival or a replacement and doesn't drop when its newest
  member goes.

## Replacements

For a `replaces_id` that matches a live notification, Quickshell updates the
existing `Notification` and emits only the per-field `*Changed` signals (0.3.1,
`server.cpp`). `NotifWrapper` listens to every shown or timed field and
coalesces them into one `bump()`, with a pending flag and `Qt.callLater`: the
server sets all fields in one property update group.

`bump()` treats it as an arrival: new `time`, front of history (only if it
isn't there already, or a progress stream would rebuild rows every second), and
back on the toast stack under the same rule as a new one. `updated` makes the
toast re-snapshot.

- **A toast mid-exit gets a new entry below it**, not a rescue: the exit is
  latched. The leaving one keeps showing what it left with.
- **A replacement doesn't move the toast stack** to the focused output unless
  nothing is shown or its output is gone; a progress notification would drag
  the stack around. "Nothing shown" is `toastsShown`, written by the toast
  window, because `popups` drops a toast as soon as it starts leaving.
- **It doesn't restart a hovered toast's timer** (`held`).

## Behaviour

- **No toast while the panel is open, except transients**, which are never in
  history and would show nowhere.
- **Do Not Disturb silences everything**, critical notifications included, by
  request. They only go to history.
- **At most 5 toasts** (`maxToasts`): a burst of 30 made a stack 2784px tall on
  a 1728px screen. The oldest leaves first, but not a critical one or the one
  under the cursor while there is another. It stays in history, unless transient.
  A leaving toast keeps its slot until its exit ends, so in a burst the window
  removes the oldest leaving ones outright, down to one over the cap.
- **At most 200 in history** (`maxHistory`), the oldest closing as expired. Each
  costs memory (74MB grew to 278MB with 1000, to 663MB with 3000) and expanding
  a group builds all its cards: ~55ms at 200, 861ms at 3000.
- **Hovering a toast stops its timeout**, which restarts in full on leave.
- **A body click invokes the default action and nothing more**: `invoke()`
  already closes a non-resident notification. With no action it dismisses. A
  `resident` one leaves the stack and stays in history.
- **A timed-out transient closes as expired** (reason 1), not dismissed (2).
- **`MprisService` selects a player, not an index**: an index shifts when an
  earlier player quits. The widget slides on `activePlayer`, not on `index`.
- **The now-playing widget has two exclusive gestures**: a player switch slides
  the pages, a new track on the same player pops the plate. A switch also
  changes the track, so `MprisService.suppressPop` keeps the pop from stacking
  on the slide. Neither runs while the panel is unmapped: tracks change all day,
  and a running spring re-renders every window.

## Toasts read as glass, like the OSD

- **A toast's plate is hidden** (`visible: !card.floating`) and only the
  shadow's `MultiEffect` paints it. An effect's source isn't excluded from
  normal painting, so a visible one is drawn twice and 0.89 alpha compounds to
  ~0.99. A control-centre card does compound; it sits on the panel's plate, and
  undoing it would lighten every row. So does the panel's own plate, from its
  nominal 0.875 to ~0.98. Its layerrule has `ignore_alpha = 0.9`, above that
  nominal alpha, so hiding it as the toast does would probably lose its blur
  too (inferred, not tried).
- **`bgFloating` is 0.94 alpha**, shared with the OSD. At 0.89, text behind a
  toast over a white window is legible enough to compete with the summary; much
  higher and the blur stops showing.
- **The surface needs its `blur` layerrule** in `~/.config/hypr/conf/rules.lua`,
  or the window behind shows through sharp. `ignore_alpha = 0.8` has to sit
  below the plate's alpha and above the shadow's. Check blur by eye: over a
  flat backdrop the sampled pixels are the same with and without it.
- `quickshell-notifications` has no `no_anim` rule, so Hyprland also fades the
  surface in with the first toast. A candidate if the entry ever looks doubled.

## Testing

- `notify-send -A` takes `NAME=Text`. `NAME,Text` silently becomes one action
  with that whole string as its identifier. `-A` also blocks until the
  notification closes, so background it.
- For replacements: `notify-send -p`, then `-r <id>`. Not with a transient: a
  timed-out one is closed for good, so `-r` makes a new notification.
- `-e` sends a transient.

## Rejected

- **Letting critical notifications through Do Not Disturb**: the user wants none.
- **A toast plate that keeps its right edge and opens left**: the icon travels
  the whole width in the direction of the slide that brought it in, so there is
  no landing to see.
- **Centring the plate vertically as well**: the text reads as sliding up under
  a plate opening around it.
- **Animating the list's slots open or shut**: the eye follows the card, and it
  puts every row below on a spring for a gesture that is already over.
- **`forceLayout()` on removal** to drop a dead delegate: it outlived even a
  deferred `destroy()`. Liveness goes through `isLive()`.
- **Centring the MPRIS transport row another way** than its
  `Layout.rightMargin` of art + gap: a `Translate` is flagged by lint as moving
  a layout-managed item, an `Item` root needs a hand-written `implicitHeight`,
  and a full-width row under the art makes the card taller. The margin's limit:
  below about the row's width + 188px, the last buttons are cut.
