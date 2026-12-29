# AirShift

A macOS fan monitor with per-fan controls and a weekly schedule.

![AirShift showing the weekly timeline with example fan schedules](Design/Screenshots/schedules.jpg)

Requires macOS 15+ and Xcode 26+.

```sh
./scripts/build-app.sh
open dist/AirShift.app
```

AirShift starts in monitoring mode. Enable fan control to apply schedules.

In **Temperature curve**, click between the endpoints to add a point, drag to adjust it, or enter exact values. The last point uses each fan’s maximum RPM. Below the first point, you can return control to macOS.

**Smart minimum** uses the same curve but holds your chosen RPM floor at low temperatures. AirShift controls the fan directly; this is not macOS automatic control. **Minimum RPM** keeps macOS in control and requires firmware support.
