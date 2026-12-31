# Privacy indicator

`services/PrivacyService.qml` scans Pipewire's nodes; `modules/Privacy.qml` is a
thin view: mic, screen and camera glyphs, each springing its own width, and a
hover popup listing the apps behind them.

## How it works

- **One `PwObjectTracker` over every node** (`nodeTracker`), in a singleton
  built on first use. An untracked node never gets its `properties` bound,
  whatever its class, so every read here depends on it. It deliberately doesn't
  filter on `isStream` (see Rejected).
- **Mic: `media.class === "Stream/Input/Audio"`, exact.** A headset's permanent
  `bluez_capture_internal` node is `Stream/Input/Audio/Internal`, and a prefix
  match lights the mic whenever it is connected.
- **Minus what isn't a mic** (`isMicCapture`), since every record stream has
  that class:
  - recordings of a sink or its monitor (`stream.capture.sink`);
  - peak meters like pavucontrol's (`stream.monitor`, or a `media.category` of
    `Monitor`/`Manager`);
  - loopback, echo-cancel and filter plumbing (`node.link-group`).

  Flags are strings, `"true"` or `"1"`.
- **Any open capture stream counts**: `PwNode` doesn't expose its state, so
  open-but-idle can't be told from running.
- **Screen or camera: a `Stream/Input/Video` consumer, told apart by what it is
  linked from** (`Pipewire.linkGroups`, no tracker needed). The consumers
  themselves are indistinguishable. A source that is a camera *device*
  (`device.api` of `v4l2` or `libcamera` — not merely set, audio devices carry
  `"alsa"` — or a `v4l2_input.*` / `libcamera_input.*` name, readable before
  properties bind) makes it a camera; anything else is a screen. A consumer not
  linked yet shows nothing.
- **Apps are merged by a case-folded name**: Firefox is "Firefox" on its mic
  stream and only `node.name` "firefox" on its video one. A later node's
  `application.name` and icon win.
- `PwNode.type` stays `Untracked` and `isStream` false for video streams:
  Quickshell has no `PwNodeType` for them.

## Known limits

- **Capture outside PipeWire is invisible**: wlr-screencopy (grim, wf-recorder,
  this shell's own previews), and any app opening `/dev/video*` directly
  (Chromium, Zoom, Discord, ffmpeg).
- A v4l2loopback device (OBS's virtual camera) reads as a camera.
- **The camera/screen split is untested end to end**: no webcam on the desktop.

## Rejected

- **Polling `pw-dump`**: rests on the belief that Quickshell can't see a video
  stream's properties, which is only true of an untracked one.
- **Filtering the tracker on `isStream`**, either way: it is false for the video
  streams that matter, so any result is a coincidence.
- **`PwNodeType.AudioInStream` for the mic**: no video counterpart, so the
  glyphs couldn't share a mechanism.
- **Matching the capture node's name** (as DankMaterialShell and Noctalia do):
  here it says nothing about screens.
- **Telling screen from camera by whether the portal's `Video/Source` node
  exists**: wrong for a camera on during a cast, for a cast stopped from the
  portal side, on a reload mid-cast, and with any other portal.
- **`PwNodeLinkTracker` on the default source for the mic**: a capture device
  has idle internal links, which read as recording.
- **The scan inline in the module**: two bars listing `privacy` ran two trackers
  over every node.

## Lesson

A "confirmed" finding can encode the wrong mechanism. The failure behind the
`pw-dump` workaround was real, but the write-up blamed the media class instead
of tracked vs untracked, which was never isolated. Before removing a workaround,
or relying on an old "impossible", re-run the original failing case.
