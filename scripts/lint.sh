#!/usr/bin/env bash
# Static-check every .qml file in this shell with qmllint.
#
# Files import each other as `qs.shared`, `qs.services` and so on, a module
# Quickshell synthesises at runtime with no qmldir on disk — so qmllint alone
# resolves none of it and every cross-file type comes back unknown. This builds
# a throwaway shim tree spelling out the same layout, points qmllint at it with
# -I, and deletes it afterwards. The files are linted through the shim's
# symlinks, not their repo paths: qmllint checks each `pragma Singleton` against
# the qmldir beside the file it was given, and only the shim has one.
#
# Quiet on success. Unfixable findings are suppressed individually with a
# reason (see SUPPRESSED), never by category, so anything new still fails.
# Three repo rules qmllint can't see are checked too: no bare `Text {}` (use
# StyledText), no hex colour outside themes/ (see RULES), and no id repeating
# the name of the property it is assigned to.
#
# Usage: scripts/lint.sh [--all] [files...]
#          --all    also list the suppressed findings, with reasons
#        (default: every .qml file in the repo)
set -euo pipefail

# Physical path: run through ~/.config/quickshell, a symlink to this repo,
# plain pwd keeps the link, and find doesn't descend a symlinked start point.
repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
qmllint="$(command -v qmllint || echo /usr/lib64/qt6/bin/qmllint)"
[ -x "$qmllint" ] || { echo "lint: qmllint not found" >&2; exit 127; }

show_all=0
if [ "${1:-}" = "--all" ]; then
    show_all=1
    shift
fi

shim="$(mktemp -d)"
trap 'rm -rf "$shim"' EXIT

# One qmldir per source directory, mirroring `qs.<dir>.<subdir>`. A file whose
# first line is `pragma Singleton` has to be declared `singleton` here too, or
# qmllint reads it as a type rather than an instance and reports every property
# on it as missing.
python3 - "$repo" "$shim" <<'SHIM'
import pathlib, sys
repo, out = pathlib.Path(sys.argv[1]).resolve(), pathlib.Path(sys.argv[2])
for d in [repo] + [p for p in repo.rglob("*") if p.is_dir() and ".git" not in p.parts]:
    qmls = sorted(d.glob("*.qml"))
    if not qmls:
        continue
    rel = d.relative_to(repo)
    target = out / "qs" / rel
    target.mkdir(parents=True, exist_ok=True)
    lines = ["module qs" + ("." + ".".join(rel.parts) if rel.parts else "")]
    for q in qmls:
        singleton = q.read_text().startswith("pragma Singleton")
        lines.append(("singleton " if singleton else "") + q.stem + " 1.0 " + q.name)
        (target / q.name).symlink_to(q)
    (target / "qmldir").write_text("\n".join(lines) + "\n")
# qmllint looks for its settings upward from the linted file.
(out / "qs" / ".qmllint.ini").symlink_to(repo / ".qmllint.ini")
SHIM

if [ "$#" -gt 0 ]; then
    files=("$@")
else
    mapfile -t files < <(find "$repo" -name '*.qml' -not -path '*/.git/*' | sort)
fi
# With no files qmllint prints its usage, which would only surface later as
# "no parseable output".
[ "${#files[@]}" -gt 0 ] || { echo "lint: no .qml files found under $repo" >&2; exit 2; }

linted=()
for f in "${files[@]}"; do
    real="$(realpath -- "$f")"
    case "$real" in
        "$repo"/*) linted+=("$shim/qs/${real#"$repo"/}") ;;
        *) linted+=("$real") ;;
    esac
done

# stderr is kept, not dropped: a qmllint that crashes or can't read its
# config would otherwise look like a clean run.
report="$("$qmllint" --json - -I "$shim" -I /usr/lib64/qt6/qml "${linted[@]}" 2>"$shim/stderr" || true)"
if [ -s "$shim/stderr" ]; then
    echo "lint: qmllint wrote to stderr:" >&2
    cat "$shim/stderr" >&2
fi

# The report goes through the environment: stdin already carries this filter's
# own source, via the heredoc.
REPO="$repo" SHIM="$shim" SHOW_ALL="$show_all" REPORT="$report" python3 - "${files[@]}" <<'FILTER'
import json, os, re, sys

repo = os.environ["REPO"].rstrip("/") + "/"
shim = os.environ["SHIM"].rstrip("/") + "/qs/"
show_all = os.environ["SHOW_ALL"] == "1"

# Known-unfixable findings, suppressed individually rather than by category.
# Every one is either a gap in Quickshell's own qmltypes or a place this shell
# duck-types on purpose. Entries: (path suffix or "*", id, message prefix, why).
SUPPRESSED = [
    # --- Quickshell qmltypes gaps -------------------------------------------
    # Since Qt 6.12 qmllint names a type reached through another Quickshell
    # module but can't see its members (notes/conventions.md).
    ("*", "uncreatable-type", "Type PanelWindow is not creatable.",
     "quickshell-window.qmltypes declares PanelWindowInterface isCreatable:false; "
     "Quickshell substitutes the real backend at runtime"),
    ("*", "missing-property", 'Member "values" not found on type "UntypedObjectModel"',
     "ObjectModel is exported by Quickshell, unresolved through a service module"),
    ("*", "missing-property", 'Member "updateAnchor" not found on type "PopupAnchor"',
     "PopupAnchor is exported by Quickshell, unresolved through a window type"),
    ("shared/popup/AnchoredPopupWindow.qml", "missing-property",
     'Member "rect" not found on type "PopupAnchor"', "same PopupAnchor"),
    ("shared/popup/AnchoredPopupWindow.qml", "unqualified",
     'no matching signal found for handler "onAnchoring"', "same PopupAnchor"),
] + [
    ("shared/popup/AnchoredPopupWindow.qml", "missing-property",
     'Could not find property "%s".' % name, "same PopupAnchor, its `anchor {}` group")
    for name in ("window", "adjustment", "gravity", "edges")
] + [
    (path, "missing-property", 'Could not find property "%s".' % name,
     "PanelWindow.margins is type Margins, a gadget Quickshell does not export")
    for path, name in (("modules/Bar.qml", "bottom"),
                       ("shared/osd/OsdWindow.qml", "bottom"),
                       ("shared/notifications/NotificationPopupWindow.qml", "top"),
                       ("shared/notifications/NotificationPopupWindow.qml", "right"))
] + [
    ("modules/Tray.qml", "incompatible-type",
     "Cannot assign binding of type int to Edges::Flags",
     "OR-ing two Edges flags is an int to qmllint; the engine converts it"),
    ("shell.qml", "missing-property",
     'Member "name" not found on type "QuickshellScreenInfo"',
     "ShellScreen is exported by Quickshell, unresolved through a window type"),
    ("shell.qml", "redundant-optional-chaining",
     "Redundant optional chaining for lookup on non-voidable and non-nullable "
     "type QuickshellScreenInfo",
     "same ShellScreen: it is a pointer, null with no output"),

    # --- deliberate duck-typing in this shell -------------------------------
    ("shared/bar/ModuleLoader.qml", "missing-property",
     'Member "contentVisible" not found on type "QObject"',
     "Loader.item is statically QObject and this Loader is deliberately "
     "heterogeneous: BarModule and Privacy declare contentVisible, Workspaces "
     "does not, hence the `=== undefined` probe. Typing it would mean forcing "
     "every placeable module onto one base class, which Workspaces (a Rectangle "
     "owning its own SpringGroup) should not be"),
    ("shared/bar/ModuleLoader.qml", "missing-property",
     'Member "textColor" not found on type "QObject"',
     "same probe: the group's text colour is handed only to modules that "
     "declare it (BarModule); Workspaces and Privacy colour themselves"),
    ("shared/notifications/NotificationPopupWindow.qml", "missing-property",
     'Member "naturalWidth" not found on type "QQuickItem"',
     "Repeater.itemAt() is statically QQuickItem; naturalWidth is an alias on "
     "the inline delegate"),
]


def suppression_for(path, warning):
    for suffix, wid, prefix, reason in SUPPRESSED:
        if suffix != "*" and not path.endswith(suffix):
            continue
        if warning.get("id") == wid and warning.get("message", "").startswith(prefix):
            return reason
    return None


# Repo rules, checked line by line on the source: (regex, message, path
# suffixes exempt). Comments are skipped.
RULES = [
    (re.compile(r"(?<![\w.])Text\s*\{"),
     "bare Text {} — use StyledText, which owns the render type and font",
     ("shared/StyledText.qml",)),
    (re.compile(r'"#[0-9A-Fa-f]{3,8}"'),
     "hex colour outside themes/ — bind a Theme/NotificationTheme colour",
     ("themes/Theme.qml", "themes/NotificationTheme.qml",
      # The temperature ramp: one reader, so it stays there (AGENTS.md).
      "modules/Weather.qml")),
]

# `property Timer x: Timer { id: x }`. qmllint's id-shadows-member only reports
# a clash where the id is used from the property's own object, so most pass.
ID_REPEATS_PROPERTY = re.compile(
    r"^( *)(?:(?:readonly|required) )*property [\w.<>]+ (\w+): [\w.]+ \{\n"
    r"(?:(?!\1\}).*\n)*?\1    id: \2\b", re.M)

rule_findings = []
for path in sys.argv[1:]:
    name = path[len(repo):] if path.startswith(repo) else path
    with open(path) as f:
        source = f.read()
    for n, line in enumerate(source.splitlines(), 1):
        code = line.split("//", 1)[0]
        for pattern, message, exempt in RULES:
            if not name.endswith(exempt) and pattern.search(code):
                rule_findings.append("%s:%d: %s [repo-rule]" % (name, n, message))
    for match in ID_REPEATS_PROPERTY.finditer(source):
        rule_findings.append("%s:%d: id repeats the name of its property \"%s\" [repo-rule]"
                             % (name, source.count("\n", 0, match.end()) + 1, match[2]))

try:
    report = json.loads(os.environ["REPORT"])
except json.JSONDecodeError:
    print("lint: qmllint produced no parseable output", file=sys.stderr)
    sys.exit(2)

actionable, suppressed = [], []
for entry in report.get("files", []):
    name = entry.get("filename", "?")
    name = name[len(shim):] if name.startswith(shim) else name
    for w in entry.get("warnings", []):
        where = "%s:%s:%s" % (name, w.get("line"), w.get("column"))
        reason = suppression_for(name, w)
        if reason:
            suppressed.append((where, w, reason))
        else:
            actionable.append("%s: %s [%s]" % (where, w.get("message"), w.get("id")))

if show_all:
    for where, w, reason in suppressed:
        print("  known %s: %s [%s]" % (where, w.get("message"), w.get("id")))
        print("        reason: %s" % reason)
    print()

actionable += rule_findings
for line in actionable:
    print(line)

if actionable:
    print("\nlint: %d finding(s)" % len(actionable), file=sys.stderr)
    sys.exit(1)

hint = "" if show_all else " (%d known-unfixable suppressed; --all to list them)" % len(suppressed)
print("lint: clean%s" % hint)
FILTER
