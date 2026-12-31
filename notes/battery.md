# Battery

`modules/Battery.qml` reads `Quickshell.Services.UPower` directly. The config is
shared by a laptop with a battery and a desktop without one; both cases matter.

## Reading UPower

- **`UPowerDevice.percentage` is 0..1**, unlike upower's D-Bus property.
- **Don't trust `UPower.onBattery`**: on the Qualcomm laptop the daemon reports
  `false` while discharging (its `line_power` device sits at `online: yes` with
  nothing plugged in). `plugged` reads the battery's own `PendingCharge`
  instead, which is "on the adapter, not charging", including the 80% charge
  limit. Prefer the device's state for anything else too.
- **A battery must be present**: `isLaptopBattery` doesn't check `isPresent`,
  and upowerd keeps a device for an empty bay, which would read as 0%.
- **Gate on real data, not on the fallback.** With no battery `percent` falls
  back to 0, which passes any "is it low?" test. That ran the critical pulse
  forever on the desktop, behind a hidden module, at 3.2% of a core. Hence
  `contentVisible &&` in `criticalBlink`.
- **Don't name a property `state`**: it shadows `QQuickItem`'s own.

## Drawing

- **The level and plug glyphs are upright, so they are rotated 90°**; the
  charging bolt isn't (`rotateIcon`).
- **A rotated `Text` needs a wrapper sized off
  `TextMetrics.tightBoundingRect`**: `rotation` doesn't affect implicit size,
  and `implicitHeight` is the whole line box, ~5px more than the ink, which left
  a loose gap before the icon.
- **Bold is on the percentage only**: the Nerd Font has no bold face, so Qt would
  synthesise a smeared one.

## The critical pulse

At 15% or less the label and icon turn `Theme.critical`, the label goes bold,
and the pair pulses 1 → 0.6 over 1.2s each way, three times (~7s). Then the red
text carries the warning.

- **Bounded, because any running animation costs full frame rate**
  (notes/rendering.md). Left on, it cost 3.67% of a core, on a laptop that is
  running out; bounded, nothing once it stops.
- **The trough stops at 0.6**: fading eats contrast. `Theme.critical` is 4.4:1
  on `groupBg` and would be 1.6:1 at 0.3.
- **Not on the adapter**, charging or held: not an emergency.
- **It re-fires on each further percent *lost***, never on a mere change:
  UPower wobbles a point either way. `pulsedAt` is the low-water mark. It is
  kept when the blink drops out, or a flapping charger would re-arm a full
  pulse, and clears only above `rearmAbove` (20%).
- **Driven from handlers, with no `running:` binding**: `restart()` breaks one,
  so both together work exactly once. `Component.onCompleted` is needed too: on
  a reload with the battery already critical, the binding can settle before the
  handler is connected.

## Rejected

- **Reading `/sys/class/power_supply` directly**: the laptop's
  `qcom-battmgr-bat` has neither `capacity` nor `charge_now`, and a negative
  `power_now`. upowerd handles that and smooths the rate.
- **A slower or shallower pulse** to save power: measured identical.
- **A Timer stepping the opacity**: ~9x cheaper than an endless pulse, but
  costs forever and blinks hard.
- **A blinking red module background**: a solid block fights the pill groups.
