# Layout

## Imports

All cross-file imports go through Quickshell's synthesised `qs` module
(`import qs.shared`, `import qs.services`, …), rooted at this config directory,
never relative paths like `import "../shared"`. A file that uses a type from its
*own* directory imports that directory too, though QML would resolve it: without
the import, `scripts/lint.sh` can't tell a `pragma Singleton` from a type and
reports every property on it as missing. The one relative import is
`WeatherIcons.js` in `Weather.qml`, since a JS file has no module form here.

## File tree

Each file's header comment has the detail; this says what lives where, and why
when that isn't obvious.

```
shell.qml             one Bar per output (Variants over Quickshell.screens), the
                      shared windows, the monitor and toplevel refreshes, and
                      the config: per-screen module layout, bar auto-hide
Ipc.qml               every `qs ipc call` target (notifications, osd, bar,
                      debug): parses and reports, the state is the services'
modules/Bar.qml       PanelWindow per output. Renders whatever {left, center,
                      right} `layout` it is handed, with no per-module or
                      per-screen special case. Also the auto-hide state machine
modules/*.qml         one file per bar module: thin views, almost all of them
                      `BarModule`s
services/*.qml        pragma-Singleton state, plus the subprocess, network or
                      tracker behind it: one watch or fetch cycle for the whole
                      process, whatever the monitor count
themes/Theme.qml      palette and metrics of the bar
themes/NotificationTheme.qml  palette and metrics of the floating surfaces
                      (toasts, control centre, OSD colours)

shared/BarModule.qml  base type of a bar module: width easing, bar height, clip,
                      `contentVisible`, `textColor`. A module sets
                      `contentWidth` and its content, never `implicitWidth`
shared/StyledText.qml every piece of text in the shell. Owns render type, family,
                      size, weight and hinting, but not colour: there are
                      several palettes, so each site states it
shared/Icon.qml       a StyledText sized off Theme.iconSize, with a per-glyph
                      `sizeRatio`. Sets no anchors, on purpose
shared/InkIcon.qml    an Icon sized to its ink (Volume, Sunsetr); notes/style.md
shared/PressableIcon.qml  the clickable glyph of a popup or panel; not used by
                      bar modules. notes/style.md
shared/Screens.qml    the compositor seam: `byName()`, `focused()`,
                      `monitorFor()`, `scaleFor()`, and the pixel-grid helpers
                      `snap()`, `snapSurface()`, `snapTextInset()`,
                      `textLanding()`. A singleton with no state and no I/O,
                      hence not in services/. A port to another compositor
                      rewrites `focused()`, `monitorFor()` and `scaleFor()`
shared/TextGrid.qml   debug register of off-grid text; notes/text.md
shared/NotchWheelArea.qml  MouseArea emitting whole wheel notches
                      (`stepped(n)`) from high-res or touchpad deltas, ignoring
                      horizontal scroll (Volume, Backlight)
shared/EdgeRelease.qml  syncs one bar's hidden state to the Hyprland config
                      (notes/autohide.md). It does I/O but isn't a service:
                      there is one per Bar
shared/DropShadow.qml the shadow of toasts, list cards and the control centre.
                      Its `source` is a bare plate, never text (notes/text.md)
shared/WeatherIcons.js  glyph and description per weather code

shared/animations/    FrameSpring (every width and staged gesture), SpringGroup
                      (one clock for coupled springs), WorkspaceFrameSpring
                      (its own faster constants), PressSpring (press-scale of
                      clickable icons): notes/rendering.md. Ramp: the 0..1 stage
                      a staged animation reads off a spring, and `reveal()`, the
                      content fade of the OSD pill and hover popups

shared/bar/           the bar's layout machinery, used only by Bar.qml
  ModuleGroupRow.qml     the strip of module groups against one screen edge
  ModuleGroup.qml        one pill in that strip; the only reader of a layout
                         entry's shape
  ModuleRow.qml          a RowLayout of ModuleLoaders for a list of names. The
                         content of a ModuleGroup, and the bar's centre alone
  ModuleLoader.qml       resolves one module name to its Component

shared/popup/         hover popups and tooltips. A module popup lives inline in
                      its module, since it reads that module's state; only one
                      big enough earns a file here
  AnchoredPopupWindow.qml  positioning below a module and the device-grid surface
                         size; base of the next two
  HoverPopup.qml         the popup that unfolds out of the bar, with a close
                         grace (notes/popups.md): Clock, Weather, Privacy,
                         Volume, the workspace preview, and Sunsetr's
                         right-click menu, gated on a click as well
  Tooltip.qml            text on hover, no grace, no unfold
  HoverPopupArea.qml     MouseArea opening a HoverPopup after `hoverDwell`, built
                         on demand. `popupEnabled: false` skips the open,
                         `cancel()` drops a pending or open popup on a click
  TooltipLoader.qml      a Tooltip built only while it shows, since each is a
                         window: Battery, Notifications, Sunsetr, Tray
  MenuRow.qml            one choice in a popup menu; notes/style.md
  WorkspacePreviewPopup.qml  live mock-up of a workspace; notes/workspaces.md
  PopupCoordinator.qml   the hover policy: one hover popup open at a time, the
                         shared `hoverDwell`, and `trayMenuOwner`, the tray icon
                         whose menu is open (read by the bar's peek and Tray's
                         tooltip)

shared/osd/OsdWindow.qml  the on-screen display; notes/osd.md

shared/notifications/ toasts, and what they share with the panel;
                      notes/notifications.md
  NotificationCard.qml   one notification, in a toast or in the panel's list
  NotificationGroupCard.qml  one panel row: an app's card or collapsible stack
  NotificationPopupWindow.qml  the top-right toast stack
  DismissSlide.qml       the exit (and a row's entry) of toasts and panel rows
  CloseButton.qml        the round close glyph

shared/notificationpanel/  the control centre; notes/panels.md
  NotificationCenterPanel.qml  the panel's window
  ControlCenterSlide.qml the panel's own slide
  MprisNowPlayingWidget.qml  now-playing: paging, gestures, pager dots
  MprisNowPlayingContent.qml  one page of it
```

## Per-screen module layout

`shell.qml` decides which modules appear where. Monitor names in `mainScreens`
get `mainLayout`, every other output `defaultLayout`.

| | left | centre | right, from the inner end to the screen edge |
|---|---|---|---|
| `mainLayout` | `mpd`, then `submap` in its own cream group | `workspaces` | `tray`, `sunsetr`, `backlight`, `battery`, `volume`, `privacy`, `notifications`, `weather`, `clock` |
| `defaultLayout` | same | same | `backlight`, `battery`, `volume`, `notifications`, `clock` |

- **`mainScreens` comes from `mainScreensByHost`**, by hostname, with `"*"` for a
  host not listed. The hostname is `$HOSTNAME` if exported, else
  `/proc/sys/kernel/hostname`: shells set `HOSTNAME` without exporting it, so a
  Quickshell started by Hyprland usually doesn't have it, and Quickshell has no
  hostname API.
- **A layout is `{left, center, right}`.** `left` and `right` are lists of groups
  ordered from the screen edge inward, each `{modules, color?, textColor?,
  roundedSidePadding?}`. The colours default to the shared group palette;
  `roundedSidePadding` adds px on the rounded, centre-facing side only
  (`notes/style.md`). `center` is a plain list of module names.
- **To add a module**, add its name to `moduleComponents` in `Bar.qml`, then name
  it in a layout. A module no layout of an output names is never built there,
  which keeps the expensive ones (Tray, Privacy, Weather) free where unused.
- **The edge margins assume the current order.** The left row has no
  `outerMargin`, because the glyph bearing of `mpd`, its first module, covers
  it; the right one sets `Theme.moduleOuterMargin` for `clock`, its last. Put
  another module at a screen edge and that margin may need re-tuning.

### A group that empties

Groups on one edge draw as a chain of pills: each keeps its rounded
centre-facing cap, and the next one starts under it (earlier groups draw on
top). When all its modules hide, a group springs its width to zero, clipped and
anchored to the screen-edge side, so the submap group slides out from behind the
mpd group and back. Then it is hidden and the rest close up. `ModuleGroup` reads
its place in the visible chain off `Positioner.isFirstItem`/`index`, since a Row
skips hidden children.

The module must stay drawn while the pill shrinks over it:

- The group decides it is empty from `ModuleRow.hasContent` (is any module's
  `contentVisible` true), not from the row's width, which doesn't change.
- While empty, it raises `ModuleRow.keepShown`, so each `ModuleLoader` keeps its
  module visible. Once the group itself is hidden, that costs nothing.
- `BarModule` does *not* mirror `contentVisible` onto its own `visible`: it would
  blank a frame before the collapse began.
- Submap keeps its last name after the submap ends (`SubmapService.lastName`, set
  before `active` so the group sizes off the new name).

`SubmapService` seeds from `hyprctl -j submap` (`default` when there is none) at
start and on `configreloaded`, because Quickshell reports submaps only as change
events. Without the seed, a bar built mid-submap would say nothing until the next
change, worst in `ignore`, where every other bind is swallowed. An event arriving
while a seed is in flight wins over its answer.
