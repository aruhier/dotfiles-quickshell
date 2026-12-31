# Known limitations

- **`Privacy.qml`** shows mic, screen-share and camera icons, a thin view
  over `PrivacyService` — see `notes/privacy.md` for its known limits.
- **`AudioService.qml`**'s default-device OSD (notes/osd.md) watches nodes
  only. An ALSA route switch on one node — headphones into a jack on the same
  card — isn't seen: Quickshell 0.3.2 exposes no `PwDevice`/`Route`
  (`pactl subscribe` would be the way, at the cost of an owned subprocess).
  Nor is a change behind a virtual sink (EasyEffects, a filter chain) that
  stays the default. Both deliberate. Two nodes sharing a nickname (the
  onboard card's stereo and surround profiles, two identical DACs) switch
  silently: a new name under the same label is taken for a recreated node.
- **`Volume.qml`**'s hover popup shows the default sink and source, each
  with a level track. It opens only while a sink is ready: with a source
  and no sink the module itself is hidden, so there is nothing to hover.
  The source's value can be blank for a frame on open, until the popup's
  own `PwObjectTracker` binds it (without a Privacy module nothing else
  tracks the source). The popup re-anchors on the module's width changes —
  the one popup whose module resizes under it (wheel, mute) — since
  `AnchoredPopupWindow` repositions only on its own resize or the bar's.
- **`Mpd.qml`** shells out to `mpc`, since Quickshell has no mpd client:
  `mpc idleloop player` for events, `mpc status` and `mpc current` on each. It
  isn't MPRIS-based, unlike the control centre's widget.
  - `MpdService` never restarts a read in flight. `running = false` kills it, but
    its partial output still reaches the collector, and an `mpc status` cut off
    before its `volume:` line reads as "disconnected". Hence the dirty flag and
    the re-run on exit.
  - Tags fall back in the `mpc current` format (`[%artist%|%name%]`,
    `[%title%|%file%]`), since a missing one expands to "" and a web stream has
    no artist.
  - idleloop restarts after 5s, doubling to 30s. That is keyed on `running`, not
    `exited`, which never fires when mpc is missing
    (`notes/quickshell-quirks.md`).
- **`Weather.qml`** shows an icon and temperature, and a popup with the current,
  hourly and daily forecast. Units are fixed metric (°C, km/h), and stale data
  is deliberately not dimmed.
  - **Refresh**: every 15 min. A failure retries after 30s, doubling to 15 min,
    and not at all while NetworkManager's connectivity is None.
  - **Connectivity changes are what catch a resume**: a suspend stops the
    timer's monotonic clock. On any change other than to None, the service
    refetches if it was offline, errored or stale by the wall clock, else
    re-arms the timer for what is left.
  - **Requests are aborted after 15s** (`requestTimeout`). QML's
    `XMLHttpRequest` has no `timeout` (still so in 6.12.1), and a socket stalled
    by a suspend or a captive portal never reaches DONE, which would leave
    `loading` true for good.
  - **Location** is `QS_WEATHER_LAT`/`QS_WEATHER_LON` when both parse as numbers
    (the footer then reads "Current location", there being no name), else ip-api
    over plain http. It is looked up again when connectivity comes back from
    None and on a manual refresh (a click on the module, or the popup's button).
    A failed re-lookup keeps the old coordinates and retries next cycle.
  - **Deliberate gaps**: if NM wasn't running when the shell started,
    Quickshell's `Networking` never retries and stays Unknown (timer only). A
    link NM keeps up across a suspend (a WireGuard default route) may raise no
    change, so data can be 15 min plus the suspend old, and a network change
    never reported as None (a VPN hop) doesn't re-locate. A request in flight
    across the suspend delays fresh data by up to ~45s.
- **`Clock.qml`'s calendar is pinned to start on Monday**, because the
  quickshell process may not get the session's `LC_TIME`: here it ran
  with only `LANG=en_US.UTF-8` while the terminal had `LC_TIME=en_GB.UTF-8`,
  so the grid started on Sunday. `firstDayOfWeek` at the top of the file
  pins it, to `Qt.Monday`; `Qt.locale().firstDayOfWeek` there would follow
  the locale again, once the service gets `LC_TIME`.
- **`Tray.qml`'s icon order isn't stable**: nothing sorts the icons, so it is
  registration order and varies per restart. Not a bug to chase.
- **`Battery.qml`** has no service: UPower is already a process-wide singleton,
  and nothing here needs a tracker. The rest is in `notes/battery.md`.
