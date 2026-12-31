# Conventions and tooling

## Comments and docs

Keep **code comments** short. A comment earns its place by saying *why*, not by
restating the line: one to four lines, no prose blocks above every property, no
retelling of the debugging session. Delete a stale comment rather than growing
it.

**Don't explain code by comparing it to swaync, waybar, or whatever else this
replaced.** A reader has no access to those configs. State the behaviour or the
intent: "the panel lists these already, so the toast would be redundant", not
"swaync hides its toasts". Where a measured constant comes from belongs in
`notes/`, not at the call site.

**The `notes/` files are the exception**: they are written for agents, so
measurements, rejected alternatives and long reasoning go there, and the comment
points at the file. But a note describes what the shell does **now**. When
something changes, rewrite the passage instead of adding a dated one after it,
and keep a rejected idea only while someone could plausibly retry it.

## Modules

- **A bar module is a `BarModule`** and holds its content directly, by plain
  inheritance. No `default property alias content`: it would reparent each
  module's `MouseArea`/`Timer`/tracker into a nested item and change what
  `anchors.fill: parent` means.
- **Two don't use it, on purpose**: `Workspaces.qml` rounds its output and
  drives five coupled springs off one `SpringGroup`; `Privacy.qml` springs each
  glyph rather than its own width.
- **Text colour is `root.textColor`**, never `Theme.groupText`: `ModuleLoader`
  binds it to the group's, so a module reads against whichever pill it is in.
  `Icon` defaults to `Theme.groupText` for the popups, so a bar glyph passes
  `color: root.textColor`. A state colour (Battery's red) overrides it.
- **`pragma ComponentBehavior: Bound` in every file**: it catches an unqualified
  `modelData` in a delegate silently resolving to an ancestor's.
- **State and policy live in `services/`**, views only read it, even when there
  is just one view (`MprisService`). Battery has none, since UPower is already a
  singleton.

## `scripts/lint.sh`

qmllint can't resolve `qs.*` imports, which Quickshell synthesises at runtime,
so the script builds a throwaway tree of qmldir files and symlinks, and lints
through it.

- **Nothing is suppressed by category.** That would hide real findings of the
  same kind. The script lists each known-unfixable finding with its reason
  (`--all` prints them): gaps in Quickshell's qmltypes, types qmllint can't
  follow across Quickshell's modules, and deliberate duck-typing. Wording
  changes between Qt versions, so walk the list on an upgrade.
- **An id never repeats a property's name** (`id-shadows-member`, Qt 6.12). For
  a service's `property Timer lead: Timer {}`, leave the id out and use
  `root.lead`. Where the object declares properties of its own, give it another
  id (`retryTimer`): through `root.` qmllint sees only the declared type.
  qmllint reports a clash only where the id is used from the property's own
  object, so the script checks the declarations itself.
- **Two more repo rules are checked**: no bare `Text {}`, and no hex colour
  outside `themes/` (Weather's temperature ramp excepted).
- **`.githooks/pre-commit`** lints what is staged, not the working tree. Not
  enabled by default: `git config core.hooksPath .githooks`.

## Rejected

- **A formatter**: `qmlformat` explodes one-line `Component { id: x; Y {} }`
  declarations and re-indents object literals.
- **Dropping `MpdService` for `Quickshell.Services.Mpris`**: kept at the user's
  request. The module would show any player, and needs `mpd-mpris.service`.
- **Refcounting services** (DankMaterialShell's `Ref.qml`): Quickshell builds a
  singleton on first use, so a service no layout names never starts.
- **Setting Qt tunables with `//@ pragma Env` on speculation**: the two in
  `shell.qml` were each measured first (`notes/rendering.md`).
