import AppKit
import SwiftUI

struct AirShift: App {
  @State private var dashboard = Dashboard()
  @Environment(\.openWindow) private var openWindow

  var body: some Scene {
    Window("AirShift", id: "dashboard") {
      DashboardView(model: dashboard)
        .frame(
          minWidth: AirShiftDesign.Layout.minimumWindow.width,
          minHeight: AirShiftDesign.Layout.minimumWindow.height
        )
    }
    .defaultSize(AirShiftDesign.Layout.defaultWindow)
    .windowToolbarStyle(.unified(showsTitle: false))

    MenuBarExtra {
      Button("Open AirShift".localized) {
        openWindow(id: "dashboard")
        NSApp.activate()
      }
      .keyboardShortcut("1")
      Divider()
      if dashboard.fans.isEmpty { Text("No fan data".localized) }
      ForEach(dashboard.fans) { fan in Text("\(fan.name): \(fan.rpm) RPM") }
      Divider()
      if dashboard.controlling {
        Button("Pause rules and use Automatic".localized, action: dashboard.pause)
      } else {
        Button("Enable fan control".localized, action: dashboard.enable)
          .disabled(dashboard.authorizing || dashboard.fans.isEmpty)
      }
      Button("Quit AirShift".localized) { NSApp.terminate(nil) }
        .keyboardShortcut("q")
    } label: {
      HStack(spacing: AirShiftDesign.Space.tight) {
        Image(nsImage: AirShiftMark.menuIcon).renderingMode(.template)
        if dashboard.settings.showRPM, let rpm = dashboard.fans.map(\.rpm).max() {
          Text("\(rpm) RPM").monospacedDigit()
        }
      }
      .accessibilityLabel("AirShift")
    }
  }
}

@main
private enum Launcher {
  static func main() {
    if CommandLine.arguments.dropFirst().elementsEqual(["--report"]) {
      let snapshot = Monitor.read()
      print(snapshot.available ? "AppleSMC fan data available" : "AppleSMC fan data unavailable")
      for fan in snapshot.fans {
        print(
          "\(fan.name): \(fan.rpm) RPM [\(fan.minimum)...\(fan.maximum)], mode \(fan.hardwareMode), writable minimum: \(fan.supportsMinimum)"
        )
      }
      for sensor in snapshot.sensors {
        print("\(sensor.id): \(sensor.degrees.formatted(.number.precision(.fractionLength(1)))) °C")
      }
      Darwin.exit(snapshot.available ? 0 : 1)
    }
    AirShift.main()
  }
}
