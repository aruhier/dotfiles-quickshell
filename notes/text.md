# Text rendering

## Text weight goes through Inter's `wght` axis, not `font.bold`

Inter is variable, and `StyledText` sets `font.variableAxes: ({ "wght": wght })`,
450 by default (`Theme.fontWeight`) and 700 for `bold`. Measured at 12px:

| | advance | ink |
|---|---|---|
| plain, `font.weight: 450` or `500` | 126px | 320 |
| axis `wght: 450` | 127px | 351 |
| `font.bold: true` | 126px | 472 |
| `font.styleName: "Bold"` | 130px | 486 |
| axis `wght: 700` | 130px | 479 |

By-number weights snap to a named instance, so 450 and 500 both render as
Regular. `font.bold` keeps Regular's advances and adds ink: Qt synthesises it.
Only the axis reaches the real faces and the weights between them.

Two silent traps:

- **The axis overrides a site's `font.bold` and `font.styleName`.** `font.bold`
  over it smears a synthetic bold on the 450 outline; `styleName` is ignored.
  Use `bold` / `wght`.
- **Don't bind the axis to `font.weight`**: writing `variableAxes` notifies the
  whole `font` group, a binding loop at every text site. Hence the separate
  properties.

`Workspaces.qml`'s `FontMetrics` carries the same axis, or pill widths are
measured off a narrower face than the labels use.

## Text is unhinted unless an item says so

Qt Quick's native text path ignores fontconfig's `hintslight`: an item with no
`font.hintingPreference` renders exactly like `PreferNoHinting`.
`StyledText` asks for **`PreferVerticalHinting`**, which gains a little
sharpness (55.6% of ink in fully covered pixels against 53.5%) and keeps every
glyph's shape.

**Don't "upgrade" it to full hinting.** It scores best (61.5%) and looks worst:
at 12px the autohinter mangles Inter (uneven spacing, a spur on `p`, blocky `S`
and `5`) and drops thin strokes from Nerd Font glyphs. Measure to find the
lever, look at the pixels at 9x to decide.

## Where text lands

Three facts, which together explain every blurry-text bug hit here:

1. **Outside a layer, Qt rounds a text item's position to whole device pixels**
   before rasterising, even under an off-grid ancestor. Vertically that is
   enough everywhere, and at scale 1 horizontally too.
2. **At a fractional scale, a fractional *logical* x was seen to fringe text**
   (stems at uneven weights, like a font-weight bug), in the panel's cards and
   in a toast, and both went away once the text landed on whole logical px.
   **It no longer reproduces**: on Qt 6.12.1 at 1.25, unlayered `StyledText` at
   12, 15 and 16px starting at x + 0 to 0.8 renders the same pixels, at most
   moved by a whole one (2026-12-31). Same at scale 1, tried
   at 12px with the workspace names. Other scales weren't tried. The landing
   code below stays, being harmless, but look at the pixels before adding more.
3. **Inside a layer, everything is resampled.** A `MultiEffect` source is drawn
   as a filtered texture, so at half a device pixel off, all of it blurs.

### Never put text in an effect's source

The source is an empty background plate, and the content is a sibling drawn
after the effect. Unlayered and off-grid is already sharper than layered and
snapped, and needs to know nothing about the scale.

### `Screens.snap()` is for borders and containers

It rounds a logical length to whole device pixels, so a 1px border draws as one
solid column instead of two half-lit ones. The scale comes from Hyprland:
`ShellScreen.devicePixelRatio` is the integer legacy scale, 2 on a 1.25 output.
No constant works for every output (a multiple of 4 at 1.25, 3 at 1.333, 5 at
1.6). The theme keeps the designed numbers; only the call sites snap.

### In front of text, solve for the landing

A length can be whole in device pixels and still land text on a fractional
logical x: 26px snaps to 26.4 at 1.25. And whether a subtree lands whole
depends on where its *container* is, so rounding the inset itself doesn't work
in general either (42 of 60 scale/width combinations still landed fractional,
0 of 60 when solved).

`Screens.snapTextInset(inset, edge, screen)` takes where the inset starts, in
window coordinates, and returns one that lands on a whole logical pixel, also a
whole device pixel when the scale puts one within 2px. `Screens.textLanding()`
is the same for a position.

- Use it for the **last offset in front of text**. Edges, borders and
  containers take `snap()`.
- Give it the container's *resting* position, never one mid-animation.
- The control centre solves both insets from the panel's resting edges
  (`contentInset`, `contentRightInset`).
- The toast stack places its left edge with it (`stackX`) and sizes itself with
  `snapSurface`, which is whole in both spaces, so what hangs off its right edge
  lands too. The gap to the screen edge takes the difference: 10px at most
  scales, 9 at 1.333, 8 at 1.25 and 1.75.

**Off the grid, and fine**: the bar's workspace labels, centred in their pills.
Rounding their x changed no glyph at 1.25, it only moved one by a pixel, and
changed nothing at scale 1. Toast
action buttons, which split the width `n` ways, are off it too.

### At the end of a slide, text steps and plates glide

Glyphs are rounded to device pixels every frame, while the plate, a layer
texture, isn't. In the slow end of a settle, the text takes one 1px step on its
own against a card that looks still, and seems to shift. So `ControlCenterSlide`:

- snaps the margin over the **last 2 device pixels** only, so plate and text
  take the same final step (snapping the whole slide reads as stepping, see
  notes/panels.md);
- parks the spring within half a device pixel. `FrameSpring.isSettled()`
  compares a velocity in px/s to a pixel epsilon, so a critically damped settle
  runs ~130ms past the last visible change.

### Checking it at runtime

`TextGrid` tracks every `StyledText`, and `qs ipc call debug textGrid` lists the
visible ones starting off a whole logical px, with their screen and file. Run
it at rest, with the surfaces to check open, on every scale to support
(`notes/method.md`, "Testing another scale"). Outputs at scale 1 are skipped. It
reports a position, not a blur: compare the pixels before fixing one (point 2
above).

Off by default. It needs `QS_DEBUG_TEXTGRID` at process start, so a reload isn't
enough, and a restart drops the notification history:

```
systemctl --user set-environment QS_DEBUG_TEXTGRID=1
systemctl --user restart quickshell
# ... qs ipc call debug textGrid ...
systemctl --user unset-environment QS_DEBUG_TEXTGRID
systemctl --user restart quickshell
```

## Text is plain, never `AutoText`

`StyledText` sets `textFormat: Text.PlainText`. Qt's default guesses whether a
string is HTML, and most text here comes from other programs: notification
bodies (browsers pass page-controlled text through), MPRIS and tray titles. An
`<img src="https://…">` in one would be fetched. A site that ever needs markup
sets `textFormat` itself, on a string the shell controls.

## Rejected

- **FreeType stem darkening** (`FREETYPE_PROPERTIES`): it needs linear blending,
  and Qt blends text in sRGB, so glyphs come out heavy and fuzzy. Process-wide,
  too.
- **Subpixel antialiasing**: HDMI-A-1 is rotated and DP-1 is a QD-OLED with a
  non-stripe layout, so two screens would fringe, and Qt has no per-screen
  control.
- **Disabling `wp_fractional_scale_manager_v1`** for sharper text: Qt then
  renders every surface at 2x for the compositor to shrink.
- **Tabular figures** (`tnum`) to stop the clock and volume changing width: the
  evenly spaced digits read as odd in Inter, `11` especially. The shift is
  accepted.
- **Leaving `TextGrid` commented out** instead of behind a variable: two edits
  to keep in step, unseen by lint, and half-enabled it reports "0 of 0".
