# AirShift

AirShift is a native macOS fan monitor and scheduler. It shows fan speed and available temperature readings in a DeviceStand-inspired window, with a live RPM readout and quick pause in the menu bar.

## Build and open

Requires macOS 15 or later and Xcode or the Swift toolchain (Swift 6+).

```sh
swift test
./scripts/build-app.sh
open dist/AirShift.app
```

The build is ad-hoc signed for local use. Run `dist/AirShift.app/Contents/MacOS/AirShift --report` to check hardware capabilities without requesting administrator access.

## Fan policies

| Policy | Behavior |
| --- | --- |
| Automatic | Leaves the fan under firmware control. |
| Minimum RPM | Raises the firmware's automatic floor without preventing higher speeds. It is unavailable if the firmware exposes no writable floor; AirShift never substitutes a fixed speed. |
| Fixed RPM | Requests the exact RPM, within the hardware's operating range. |
| Temperature curve | Interpolates between minimum and maximum speed over a selected sensor's temperature range. An unavailable sensor releases the override. |

Each fan has a default policy. The first matching enabled schedule overrides it. Rules can cover all fans or a single fan, use local wall-clock time, and run overnight. The selected weekday is the start day; equal start/end times cover 24 hours. On clock changes AirShift reevaluates using the new local time.

AirShift starts in monitoring mode. Enable Control requests macOS administrator approval for that session. No helper is installed persistently. Rules run while AirShift is open, even if the dashboard is closed. Pause or quit releases any AirShift override; the helper also attempts restoration when communication ends. High thermal pressure releases manual overrides.

AppleSMC keys and write permissions vary by Mac and macOS version. A model can support monitoring without supporting changes. AirShift does not take over fans in manual mode when it starts applying a rule; put other fan controllers into automatic mode before testing. On fanless Macs the Sensors page can still display available temperature keys.
