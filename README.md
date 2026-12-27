# AirShift

A macOS fan monitor with per-fan controls and a weekly schedule.

![AirShift showing the weekly timeline with example fan schedules](Design/Screenshots/schedules.jpg)

Requires macOS 15+ and Xcode 26+.

```sh
./scripts/build-app.sh
open dist/AirShift.app
```

AirShift starts in monitoring mode. Enable fan control to apply schedules. Minimum RPM depends on firmware support.
