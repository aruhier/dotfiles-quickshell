# Rendering, animation, and refresh rate

One process drives outputs at 240, 144 and 60Hz. Three standing rules:

- **Anything that ticks per frame must be gated on having something to do.** A
  running animation re-renders every window each frame, process-wide, whether or
  not a pixel changed.
- **Round spring output that feeds a non-antialiased edge.** At 240Hz the
  shimmer is visible.
- **Coupled springs need one shared clock** (`SpringGroup`).

## Why animations get capped near 60Hz

Two independent caps, each needing its own fix:

| Cap | Mechanism | Fix |
|---|---|---|
| `SpringAnimation` steps at ~60Hz however often it is ticked | inside `QQuickSpringAnimation` | `FrameSpring.qml` |
| all GUI-thread animations drop to a ~60Hz timer | Quickshell never sets the real `QScreen` on layer-shell windows, so Qt paces off the primary screen (HDMI-A-1, 60Hz), sees DP-1's frames arrive too fast and decides vsync is broken | `//@ pragma Env QSG_USE_SIMPLE_ANIMATION_DRIVER=1` in `shell.qml` |

Updates per second on DP-1, each fix alone and together:

| | default driver | with the pragma |
|---|---|---|
| `Behavior { SpringAnimation }` | 62 | **62** |
| `NumberAnimation` | 63 (and ~4% short) | 241 |
| `FrameSpring` | ~60 | **~240** |

So the pragma doesn't make `SpringAnimation` usable, and `FrameSpring` alone
can't create frames nobody asked for. Together they cost about twice the CPU for
four times the frames, and only while something moves.

The pragma takes effect **at process start only**; testing it needs a restart.
`QSG_INFO=1` prints "broken vsync throttling" when the cap is active. It can go
once Quickshell sets the real screen (`notes/quickshell-quirks.md`).

## FrameSpring

`shared/animations/FrameSpring.qml` integrates the mass-spring-damper equation
itself (1/240s sub-steps), driven by a `FrameAnimation`, which fires once per
rendered frame with the true elapsed time. The defaults (460/35/0.6) are the
Hyprland config's `springSlide` curve, in the same units. It drives every
module's width and every staged gesture.

**Bind `to:`, don't drive it by hand.** Bound, the spring snaps on creation and
retargets on every change. Doing that by hand fails silently when half done: the
module animates in from 0 on each reload, or its width freezes at the startup
value. `snapTo()`/`retarget()` stay for springs with no single resting
expression. `NaN` is the unset sentinel, since 0 is a real target.

### SpringGroup: one clock

The workspaces' pill width, delegate widths and selection indicator must stay
locked together. With a `FrameAnimation` each, they measure their own elapsed
time and drift, which reads as wobble. `SpringGroup` advances them all with one
`dt`; a spring joins by declaring `group:`.

- **Gated declaratively** (`running: group.anyRunning`) on the springs' own
  `running`, so there is no stop side to forget.
- **A spring unregisters itself in `Component.onDestruction`.** One destroyed
  mid-animation emits no `runningChanged`, which would leave the driver on
  forever, and a destroyed QObject in a JS array isn't null: it throws on any
  access. Don't test for a dead QObject by truthiness.

### Round the output into non-antialiased edges

`wsDelegate` and `selection` are `antialiasing: false` (flush buttons, no
seams). An unrounded spring value on such an edge rounds to different device
pixels from frame to frame: shimmer, not motion. Every use of a Workspaces
spring's `.value` goes through `Math.round()`. More damping doesn't help; past
critical it only lengthens the tail.

## Idle cost of a running animation

An always-running `FrameAnimation` cost a constant 7-8% of a core, though its
callback did nothing: **the callback's cost is not the cost.** While any
animation runs, every showing window syncs, renders and swaps each frame, so one
stuck animation costs the *sum* of all outputs' refresh rates (444 frames/s
here). Gated, it is zero commits.

**The cost is binary, not proportional to speed.** A pulse five times slower
measured the same. How long it runs is the only lever, so bound it
(`notes/battery.md`).

## Vulkan RHI backend

`//@ pragma Env QSG_RHI_BACKEND=vulkan` is a memory win and nothing else: ~170MB
against ~257MB with 6 layer-shell windows, most of it per window. It fixes
neither cap above.

- `ScreencopyView` works on it (checked live, dmabuf import).
- `radv is not a conformant Vulkan implementation` at startup is harmless.
- Vulkan rebuilds the swapchain on every window resize, which GL doesn't.
  Suspect it if the toast stack, which sizes itself to its content, ever looks
  janky.

Measuring any of this: `notes/method.md` first. Its traps have each invalidated
a whole round.

## Rejected

- **Going back to `Behavior { SpringAnimation {} }`** now that the pragma is
  there: still 62 updates/s, see the table.
- **`QSG_FIXED_ANIMATION_STEP=0`** against the cap: changes the step per tick,
  not the tick rate.
- **One spring object integrating several values** (DankMaterialShell's
  `VectorSpringMotion`) instead of `SpringGroup`: needs a fixed set of
  components, and the workspace list varies.
