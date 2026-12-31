# Hover popups: unfold and fold

`shared/popup/HoverPopup.qml`. The popups unfold out of the bar and fold back
into it: the OSD pill's rise (`notes/osd.md`) upside down and cut to one stage,
because these are bar surfaces and the bar keeps a still look.

## The gesture

- **Open:** the plate's height springs from a 20px strip (its two corners) to
  the resting height, under damped (ζ ≈ 0.68, ~5.4% past). The content is laid
  out at full size, clipped by the plate, and fades in over `Ramp.reveal()`.
- **Fold:** after the 200ms grace, just past critical (ζ ≈ 1.08), one stroke with
  no wobble. Aimed half the travel past the strip, so it doesn't decelerate into
  the bar, and parked as it reaches it. At least a strip's height past: aimed at
  the strip itself, a plate with no travel would never start, park or dismiss.
- **`close()` stays instant** (another popup taking over, or a click): what
  follows is the feedback.
- **Re-hover mid-fold reverses** from wherever the plate is. The coordinator
  stays pointed at a folding popup until it parks, so the bar's peek holds.

Measured on DP-1 (380px plate): open settled by ~380ms, fold ~130ms.

## Details that matter

- **Held at the strip until the window's first frame** (`_presented`). That frame
  takes ~12ms, by which time a free spring has run ~50px: a stutter at the start.
- **Surface slack below the plate** (`slackHeight`) is 6% of the travel, for the
  overshoot. Derived, so a tall preview can't clip its border. The input `mask`
  is the resting rect, so while the plate is shorter than that, the empty part
  below it takes clicks. Accepted.
- **The plate's height goes through `Screens.snap()`**, so the bottom border stays
  one solid row while it moves.
- **The content is never `visible: false` at opacity 0**: `ScreencopyView` gates
  its capture on effective visibility, so the preview's windows would pop in
  blank halfway open.
- **`isShown`** is what a subtype narrows `visible` with: it stays true through
  the fold.
- **`_shown` is cleared before `snapTo()`**, which re-enters `onValueChanged`;
  the other order emits `dismissed` twice.

## Hyprland

Hyprland (0.56.2, 0.57.0) never fades a layer's popups in, but on unmap it fades
a snapshot out, ignoring the layer's `no_anim`. What fades is the 20px strip, for
~300ms. Accepted; hiding the plate below the strip before unmapping would blank
the snapshot.

## Not done

- **No wind-up on the fold**, unlike the OSD: it would delay a close that has
  already waited 200ms. Not tried.
- **Tooltips** don't unfold. If they ever do, extract the gesture into its own
  type and use a stiffer spring.

## Rejected

- **`no_anim` on the `quickshell-bar` layer**: doesn't reach popups, see above.
- **Driving the spring by hand** instead of a bound `to`: longer, and a re-hover
  before the first frame settled below the strip.
