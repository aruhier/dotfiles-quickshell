# Workspaces

Elsewhere: colours, caps, button width and the `selection` indicator in
`notes/style.md`; the shared clock and the rounding in `notes/rendering.md`; the
`itemAt()` binding trap in `notes/qml-gotchas.md`.

## Clicking a pill

It dispatches `hl.dsp.focus({workspace, on_current_monitor})`, not
`HyprlandWorkspace.activate()`: that has no `on_current_monitor`, and sends the
name as a selector, where "8" reads as id 8. The id is sent only when positive.
A named workspace's is negative, which Hyprland reads as a relative move, so
those go as `"name:<name>"`.

## Hover previews

`WorkspacePreviewPopup` is a monitor-shaped canvas with one `ScreencopyView` per
window, placed from `hyprctl`'s `at`/`size`. Hyprland can capture an output or a
window, not a workspace, so the preview composes windows itself. Screencopy is a
Hyprland permission: `~/.config/hypr/conf/permissions.lua` allows quickshell.

- **Windows on workspaces not on any monitor still capture, live.** One resized
  while off screen keeps its old buffer until it redraws, so its thumbnail is
  briefly stretched.
- **Geometry is `lastIpcObject`, refreshed on open**, and so are the monitors: no
  event updates either (a runtime scale change included). `at`/`size` and
  monitor `x`/`y` are logical; monitor `width`/`height` are physical, so divide
  by `scale` and swap the axes on an odd `transform`.
- **Paint order**: tiled < floating < fullscreen, each by `focusHistoryID`
  descending, as each delegate's `z`. hyprctl's own order is creation order.
- **The Repeater's model is the bare `toplevels.values`**, which changes only
  when a window comes or goes. Hidden windows keep a delegate with no
  `captureSource`: setting one captures a frame even when not `live`.
- **A window can sit in two workspaces' `toplevels`**
  (`notes/quickshell-quirks.md`), so every reader checks `t.workspace`.
- **An empty workspace gets no popup** (`popupEnabled`). Teardown is keyed on
  `HoverPopup`'s `dismissed` signal.
- **A click calls `HoverPopupArea.cancel()`** first, which closes the popup and
  takes it off `PopupCoordinator`. A coordinator left pointing at a destroyed
  popup would call `close()` on it later.
- **Cost**: views exist only inside the open popup. Buffers are dmabufs at the
  window's full size, never CPU copies.

## Rejected

- **Output capture**: only shows the workspace currently on that monitor, plus
  the bar.
- **Filtering or sorting the Repeater's model**: the refresh on open would
  rebuild the array and every `ScreencopyView`.
- **`ScreencopyView.constraintSize`** to shrink buffers: it doesn't.
- **Tearing down when `visible` goes false**: a popup that never became visible
  would leak with its captures running.
