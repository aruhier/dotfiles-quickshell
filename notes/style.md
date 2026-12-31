# Style notes

## The bar

- **The bottom border is real added height**, not painted over the content:
  `implicitHeight: Theme.barHeight + Theme.barBorderHeight` in `Bar.qml`.

- **The left and right groups are half-stadiums**, rounded only on the side
  facing the centre. A second group on the same edge (the cream submap group)
  keeps that shape and tucks under the previous group's cap: a flat seam
  between two colours reads as one pill cut in two. It pads `capRadius +
  groupEdgePadding` on that side, so its text sits 18px from the cap tip like
  its neighbour's. A group's colours come from its layout entry (`color`,
  `textColor`), the one place a coloured group is defined.

- **The 12px group padding is one-sided**, on the centre-facing edge. Anchor the
  inner row to the flush edge, not `centerIn`, or that side gets it too.

- **Modules sit `Theme.moduleSpacing` (10px) apart, each with 6px of its own
  padding on either side** (`BarModule.padding` is the total, 12). Only the
  module against the screen edge needs more, `Theme.moduleOuterMargin` (4px),
  set as the right group's `outerMargin`. Not on the left, where Mpd's glyph
  bearing already covers it.

- **Workspace colour follows state**: has windows = `workspaceBg` (teal), empty
  = `workspaceEmptyBg` (cream), urgent = `workspaceUrgent`, active on its monitor
  but not focused = `workspaceActiveBg`, focused = accent through the sliding
  `selection`. Labels are a separate static layer on top, so only the square
  moves. A populated, unfocused workspace must stay teal.

- **The centre group's cream caps are a fixed 15px on the container**
  (`capWidth`), not a margin around the buttons.

- **A workspace button is its label plus padding, with a minimum width**, tuned
  by eye (`targetPreferredWidth`).

- **Every module eases its `implicitWidth`** through a `FrameSpring`, which
  reflows the whole bar smoothly.

- **A bar module is clicked as a whole**, with a pointer cursor and no hover or
  press feedback: the bar keeps a still, flat look. The exception is the
  workspace pills, separate targets side by side, which darken on hover
  (`Theme.workspaceHoverDarken`).

- **A bar glyph whose cell margin shows goes through `shared/InkIcon`**, which
  sizes the icon to its ink and puts it flush left. Nerd Font glyphs sit at
  varying offsets in their cells (the volume speaker by 21% of a cell at low
  level), which shows as uneven gaps. Accepted: Volume changes width when its
  glyph does.

- **`roundedSidePadding` evens out the gap to a group's cap across screens**
  when the first module differs. 2 on `defaultLayout`'s right group matches
  DP-1's; it depends on which tray icon comes first there, so it can drift.

## Text and glyphs

- **Use `StyledText` / `Icon`, never a bare `Text {}`.** They own the render
  type (Qt's default shows colour fringing here), family, size, weight and
  hinting. Lint enforces it.

- **Weight is `bold`/`wght`, never `font.bold`, `font.weight` or
  `font.styleName`**, and **hinting stays `PreferVerticalHinting`**. Both in
  `notes/text.md`. A `FontMetrics` measuring the same face needs the same axis
  and hinting (`Workspaces.qml`).

- **`font.family` takes one family**, not a CSS-style list: Qt resolves a
  comma-joined string to just the icon font, and `font.families` doesn't exist
  on this Qt's `Text`. `Theme.fontFamily` is Inter alone, and Qt falls back per
  glyph for the icons.

## Popups and panels

- **A clickable glyph or label is a `shared/PressableIcon.qml`**, never a
  `StyledText` + `MouseArea` pair. It owns the shared feel: press-shrink, accent
  on hover, pointer cursor, and the `interactive` gate for all three. A
  hand-rolled target silently misses the hover colour. `hitPadding` widens tiny
  ones. The hover colour is laid over the site's own `color` binding, so a
  toggle that binds `color` to its state keeps working. The notification ✕ is
  `CloseButton` (a filled circle) and follows the same rule: accent fill, black
  glyph.

- **A row in a list of choices is a `shared/popup/MenuRow.qml`**: full-width
  `Theme.groupBg` fill on hover, text colour unchanged, no shrink, no animation.
  Accent isn't the hover here because teal means "on" in this bar, and accent on
  `groupBg` is only ~3.4:1. Its popup takes `padding: 4` and `spacing: 0`, so the
  rows meet.

- **A popup that stays open when the cursor moves onto it needs a grace timer.**
  It is a separate surface a few px away, so a plain `anchorHover ||
  popupHover` closes it on the way. Its own hover is a `HoverHandler`, not a
  `MouseArea` behind the content: Qt delivers hover to an accepting item's
  *ancestors*, not to items *behind* it.

- **`Layout.fillWidth` on a delegate that is itself a `Layout`** does nothing
  unless `Layout.maximumWidth` is overridden too: a nested layout's maximum is
  clamped to its implicit width.

## The pixel grid

A 1px border off the device grid draws as two half-lit columns. The reasoning
and the text side are in `notes/text.md`.

- **An effect's source is a bare plate, never the content**: a layer is
  resampled at fractional offsets, text inside it blurs.

- **Offsets that place a bordered surface go through `Screens.snap()`**, and so
  does a bordered item's own size, or its two edges can't both be on the grid
  (the OSD pill's 66px is 82.5 device px).

- **A surface's own size goes through `Screens.snapSurface()`.** Snapping inside
  can't help when the surface is a fractional number of device px: the
  compositor resamples the buffer, and the last row comes out faint. Popups set
  `wantedWidth`/`wantedHeight`; `AnchoredPopupWindow` rounds the surface *up*,
  and the slack is padding rather than a stretched layout.

- **The bar itself is the exception**: 25px is 31.25 device px at 1.25, which
  leaves a faint row under its 3px stripe (see Rejected).

- **`Screens.qml` is the compositor seam.** The fractional scale comes from
  Hyprland, since Qt exposes it nowhere. For an unknown screen the scale reads
  1, and `snap()` becomes the identity on whole numbers.

- **Adjacent same-colour `Rectangle`s in a row can show a 1px seam** from
  fractional widths. `Workspaces.qml` rounds its widths and turns
  `antialiasing` off.

## Rejected

- **Snapping the bar's surface** like the popups': it would need an explicit
  exclusive zone, an input mask for the transparent strip and auto-hide kept on
  the designed height, all for one faint row under a 3px stripe. A design height
  that is a multiple of 4 only fits some scales.
- **Snapping a popup's frame inside its surface** instead of the surface: a
  resampled buffer has no whole last row to snap to.
- **`//@ pragma NativeTextRendering`** instead of `StyledText`: covers the render
  type only.
