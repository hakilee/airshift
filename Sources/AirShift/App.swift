import AppKit
import SwiftUI

struct AirShift: App {
  @State private var dashboard = Dashboard()
  @State private var statusMenu: StatusMenu?
  @Environment(\.openWindow) private var openWindow

  var body: some Scene {
    Window("AirShift", id: "dashboard") {
      DashboardView(model: dashboard)
        .frame(
          minWidth: AirShiftDesign.Layout.minimumWindow.width,
          minHeight: AirShiftDesign.Layout.minimumWindow.height
        )
        .onAppear {
          if statusMenu == nil {
            statusMenu = StatusMenu(dashboard: dashboard, openWindow: openWindow)
          }
        }
    }
    .defaultSize(AirShiftDesign.Layout.defaultWindow)
    .windowToolbarStyle(.unified(showsTitle: false))
  }
}

@MainActor
private final class StatusMenu: NSObject, NSMenuDelegate {
  private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
  private let dashboard: Dashboard
  private let openWindow: OpenWindowAction
  private var tracking = false

  init(dashboard: Dashboard, openWindow: OpenWindowAction) {
    self.dashboard = dashboard
    self.openWindow = openWindow
    super.init()
    let menu = NSMenu()
    menu.autoenablesItems = false
    menu.delegate = self
    item.menu = menu
    item.button?.image = AirShiftMark.menuIcon
    item.button?.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
    item.button?.setAccessibilityLabel("AirShift")
    observeRPM()
  }

  private func observeRPM() {
    withObservationTracking {
      updateTitle()
    } onChange: { [weak self] in
      Task { @MainActor in self?.observeRPM() }
    }
  }

  private func updateTitle() {
    let rpm = dashboard.settings.showRPM ? dashboard.fans.map(\.rpm).max() : nil
    let title = rpm.map { "\($0) RPM" } ?? ""
    guard let button = item.button, title != button.title,
      !tracking || title.count == button.title.count
    else { return }
    button.imagePosition = title.isEmpty ? .imageOnly : .imageLeading
    button.title = title
  }

  func menuNeedsUpdate(_ menu: NSMenu) {
    // Snapshot only on opening: replacing rows during tracking loses the highlighted item.
    guard !tracking else { return }
    menu.removeAllItems()
    menu.addItem(
      withTitle: "Open AirShift".localized,
      action: #selector(showDashboard),
      keyEquivalent: "1"
    )
    .target = self
    menu.addItem(.separator())
    let readings = dashboard.fans.map { "\($0.name): \($0.rpm) RPM" }
    for title in readings.isEmpty ? ["No fan data".localized] : readings {
      menu.addItem(withTitle: title, action: nil, keyEquivalent: "").isEnabled = false
    }
    menu.addItem(.separator())
    let control = menu.addItem(
      withTitle: dashboard.controlling
        ? "Pause rules and use Automatic".localized : "Enable fan control".localized,
      action: dashboard.controlling ? #selector(pause) : #selector(enable),
      keyEquivalent: ""
    )
    control.target = self
    control.isEnabled = dashboard.controlling || (!dashboard.authorizing && !dashboard.fans.isEmpty)
    menu.addItem(
      withTitle: "Quit AirShift".localized,
      action: #selector(NSApplication.terminate(_:)),
      keyEquivalent: "q"
    )
    .target = NSApp
  }

  func menuWillOpen(_ menu: NSMenu) { tracking = true }
  func menuDidClose(_ menu: NSMenu) {
    tracking = false
    updateTitle()
  }

  @objc private func showDashboard() {
    openWindow(id: "dashboard")
    NSApp.activate()
  }

  @objc private func pause() { dashboard.pause() }
  @objc private func enable() {
    if !dashboard.fans.isEmpty { dashboard.enable() }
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
