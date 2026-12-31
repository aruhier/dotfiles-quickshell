# QML gotchas

QML and Quickshell traps hit in this repo. Upstream bugs with a local workaround
are in `notes/quickshell-quirks.md`.

- **A binding that only *calls* `Repeater.itemAt()` evaluates once and stays
  stale**, with no warning: QML tracks property reads, not method calls. Read
  `count` in the same expression: `repeater.count > index ?
  repeater.itemAt(index) : null`.

- **An inactive `Loader` still reserves `RowLayout` spacing** unless it is also
  `visible: false`.

- **Never bind a `Loader`'s `visible` to its item's `visible`: it deadlocks for
  good.** The item starts null, so the Loader is invisible; the item then loads
  under an invisible parent, so its own `visible` reads false whatever its
  condition, which keeps the Loader invisible. No warning, and widths keep
  computing, so it looks like a timing issue. Use a plain bool instead:
  `contentVisible` on the module, read by `ModuleLoader.qml`.

- **A delegate that declares *any* `required property` stops receiving the
  ambient `modelData`/`index`.** An unqualified `modelData` in it silently
  resolves to an ancestor's (here, the bar's screen). Declare the model value as
  required too, as `ModuleLoader.qml` does.

- **To centre a popup on its anchor, omit the `Left`/`Right` flag** from
  `PopupAnchor.edges` and `.gravity`; there is no "Center" flag. The compositor
  then centres it, with the popup's current size on every reposition, so don't
  compute an offset from `popup.width` yourself. `onAnchoring` is only for the
  anchor point. It runs on a popup resize, a bar move or resize, and a change of
  the anchor's own properties (0.3.2, `src/window/popupwindow.cpp`), not when
  our `anchorItem` changes: hence the explicit `anchor.updateAnchor()` in
  `AnchoredPopupWindow.qml`.

- **`ShellRoot` takes no attached objects**: `Component.onCompleted` on it is a
  load error that takes the config down. **`Connections` needs `import
  QtQuick`**, not `QtQml`. qmllint accepts both mistakes.

- **`PersistentProperties` only persists as a *direct child* of a Quickshell
  `Singleton`/Scope.** In a `QtObject` singleton, this repo's usual service
  shape, or as a property value, it silently resets on every reload. The
  restored value arrives just after creation, so read it through a binding, not
  in `Component.onCompleted`. `NotificationService` is a `Singleton` for this.

- **`transient` is a reserved word** in QML: a property by that name is a load
  error that takes every file using the type down. qmllint catches it.

- **Quickshell's Hyprland `active` is per monitor, `focused` is system-wide.**
  Use `focused` for the single accent highlight.

- **`HyprlandWorkspace` has no window count.** Count its `toplevels`, filtered on
  `t.workspace` (`notes/quickshell-quirks.md`), not `lastIpcObject.windows`,
  which goes stale.
