# Control centre panel

`NotificationCenterPanel.qml` is one window for the whole process, shown while
`NotificationService.centerOpen` holds.

- **Opens on the screen that was clicked**: `toggleCenter(screen)` stores
  `centerScreen`, falling back to the main screen before the first click.
  Clicking the same screen's bell closes it, another's moves it there.
- **Moving while open** changes neither `centerOpen` nor the window's
  visibility, so `onScreenChanged` calls `slide.reopen()` and `takeFocus()`
  itself, or the panel would just appear at rest.
- **Click outside to close**: the surface covers the whole screen, with a
  `MouseArea` behind the panel. It doesn't use `PopupCoordinator`, which is
  hover policy (one cursor, one popup). If a second click-opened panel ever
  appears, that is the time to generalise.

## Staying mapped through the close

`visible: open || closing`; `closing` is cleared by the slide's `finished`. A
closing panel takes no input (`closingMask`) and gives up keyboard focus at once,
so it doesn't hold the desktop for the length of the slide.

**Each property write re-evaluates its bindings at once, before the next
statement.** In `onCenterOpenChanged`, `closing = true` has to come *before*
`open = false`. The other way round `visible` is false for one tick, which
unmaps the window: the panel vanishes for a frame, then slides. Order writes so
that no intermediate state is wrong.

## The slide

`ControlCenterSlide.qml`: four stages on one spring, two latches, all critically
damped. **Read `notes/osd.md`'s staging section first.** The panel gives it
where it rests and where it is off screen, and binds `margin`.

| stage | gate | spring | what it does |
|---|---|---|---|
| sweep in | opening, `!bumped` | 227 / 23.3 | 500px, aimed `1.2x` past the bump |
| settle | opening, `bumped` | 345 / 28.8 | eases the 18px bump back out |
| wind-up | closing, `!wound` | 455 / 32.9 | 24px onto the screen, aimed `1.2x` past |
| drop | closing, `wound` | 72 / 13.4 | off the edge, aimed `1.5x` past |

Measured on DP-1: at the resting line by 250ms, bump at 363ms, settled by
621ms. On close, the wind-up peaks at ~100ms and the panel is gone ~210ms later.
The exit pair are the toasts' numbers (`DismissSlide.qml`).

- **Why staged**: a single under-damped spring crosses its resting line at full
  speed and comes back in a slow, near-linear crawl, which reads as mechanical.
  Aimed past the bump and caught by a latch, it arrives slowly and eases back.
- **Why not `DismissSlide.qml`**: that drives a `Translate` from an assumed
  resting place. This panel can be closed while still arriving, and one spring
  on the margin picks it up wherever it is.
- **The bumps are pixels, not a damping ratio**, and nothing moves under the
  panel, so they read at full size.

### The panel is drawn wider than it reads

Both bumps pull the panel left, onto the screen, which would show its square,
outlined right edge and a strip of desktop. So `overscan` extends it past the
screen edge, and the margin rests at `-overscan`. It is bound to
`ControlCenterSlide.reach`, the furthest either stage aims (29px), so a bigger
bump can't reopen the gap.

It also covers a second problem: at a fractional scale, the last physical column
of a transparent window can stay unpainted when the visible edge is a child item
rather than the window's own `color` (which is why `Bar.qml` doesn't have it).
Any overscan of a logical pixel or more hides that.

- **Width and overscan are snapped separately, then added**: the left edge lands
  at their difference.
- **The contents stop at the visible edge** (`anchors.rightMargin:
  panel.edgeOverscan`), or their right padding would be off screen.
- **The insets are solved for where text lands** (`Screens.snapTextInset()`,
  notes/text.md), off the panel's *resting* position. Re-solving mid-slide would
  walk the list sideways.

## Rejected

- **Extending `PopupCoordinator` with a "pinned" mode** for this panel: there is
  one such panel, and its full-screen surface handles click-outside.
- **Snapping the slide to the device pixel grid every frame**: at 1.25 the slow
  tail advances one 0.8px step every ~10ms, which is visible stepping at 240Hz,
  to fix a blur the eye doesn't see in motion. Only resting offsets and the last
  two pixels are snapped.
