import AirShiftCore
import AppKit
import Combine
import FanHardware
import Foundation

struct Fan: Identifiable {
  let id: Int
  let rpm: Int
  let minimum: Int
  let maximum: Int
  let hardwareMode: Int
  let supportsMinimum: Bool

  var name: String { L10n.text("Fan \(id + 1)") }
}

struct Sensor: Identifiable {
  enum Component: String, CaseIterable, Identifiable {
    case cpu = "CPU"
    case gpu = "GPU"
    case memory = "Memory"
    case battery = "Battery"
    case other = "Other sensors"

    var id: Self { self }

    var symbol: String {
      switch self {
      case .cpu: "cpu"
      case .gpu: "square.stack.3d.up"
      case .memory: "memorychip"
      case .battery: "battery.100percent"
      case .other: "thermometer.medium"
      }
    }
  }

  let id: String
  let degrees: Double

  var component: Component {
    switch id {
    case "Tp01", "Tp05", "Tp09", "Tp0D", "Tp0X", "Tp0b", "TC0P", "TC0D": .cpu
    case "Tg05", "Tg0D", "Tg0j", "TG0P": .gpu
    case "Tm02", "Tm06": .memory
    case "TB0T": .battery
    default: .other
    }
  }

  var location: String? {
    switch id {
    case "TC0P", "TG0P": "Proximity".localized
    case "TC0D": "Diode".localized
    case "TB0T": "Hotspot".localized
    default: nil
    }
  }

  var pickerTitle: String {
    guard component != .other else { return id }
    return [component.rawValue.localized, location, id].compactMap { $0 }.joined(separator: " · ")
  }
}

struct Monitor {
  static let sensorKeys = [
    "Tp01", "Tp05", "Tp09", "Tp0D", "Tp0X", "Tp0b", "Tg05", "Tg0D", "Tg0j",
    "Tm02", "Tm06", "Ts0P", "TB0T", "TC0P", "TC0D", "TG0P",
  ]

  static func read() -> (fans: [Fan], sensors: [Sensor], available: Bool) {
    let connection = fan_open()
    defer { fan_close(connection) }
    let count = fan_count(connection)
    let fans: [Fan] = (0..<max(0, Int(count)))
      .compactMap { index in
        var value = FanReading()
        guard fan_read(connection, Int32(index), &value) != 0 else { return nil }
        return Fan(
          id: index,
          rpm: Int(value.current.rounded()),
          minimum: Int(ceil(value.minimum)),
          maximum: Int(floor(value.maximum)),
          hardwareMode: Int(value.mode),
          supportsMinimum: value.floorWritable != 0
        )
      }
    let sensors: [Sensor] =
      connection == 0
      ? []
      : sensorKeys.compactMap { key in
        var temperature: Float = 0
        guard fan_temperature(connection, key, &temperature) != 0 else { return nil }
        return Sensor(id: key, degrees: Double(temperature))
      }
    return (fans, sensors, count >= 0 && Int(count) == fans.count)
  }
}

@MainActor @Observable
final class Dashboard {
  private static let storageKey = "control-settings"
  var settings: Settings {
    didSet {
      if let data = try? JSONEncoder().encode(settings) {
        UserDefaults.standard.set(data, forKey: Self.storageKey)
      }
    }
  }
  private(set) var fans: [Fan] = []
  private(set) var sensors: [Sensor] = []
  private(set) var hardwareAvailable = false
  private(set) var authorizing = false
  private(set) var controlling = false
  private(set) var results: [Int: String] = [:]
  private(set) var date = Date()
  var error: String?
  private let session = ControlSession()
  private var authorizationTask: Task<Void, Never>?
  private var observation: Set<AnyCancellable> = []
  private var curves: [Int: CurveControl] = [:]
  private var sleeping = false
  private var generation = 0

  init() {
    settings =
      UserDefaults.standard.data(forKey: Self.storageKey)
      .flatMap { try? JSONDecoder().decode(Settings.self, from: $0) } ?? Settings()
    let workspace = NSWorkspace.shared.notificationCenter
    workspace.publisher(for: NSWorkspace.willSleepNotification)
      .sink { [weak self] _ in Task { @MainActor in self?.sleeping = true } }
      .store(in: &observation)
    workspace.publisher(for: NSWorkspace.didWakeNotification)
      .sink { [weak self] _ in Task { @MainActor in self?.sleeping = false } }
      .store(in: &observation)
    Task { await monitor() }
  }

  private func monitor() async {
    while !Task.isCancelled {
      await refresh()
      try? await Task.sleep(for: .seconds(1))
    }
  }

  func enable() {
    guard !authorizing, !controlling else { return }
    authorizing = true
    error = nil
    generation += 1
    let token = generation
    authorizationTask = Task {
      defer { if token == generation { authorizing = false } }
      do {
        try await session.open()
        guard token == generation else { return }
        controlling = true
      } catch {
        if token == generation { self.error = error.localizedDescription }
      }
    }
  }

  func pause() {
    curves.removeAll()
    generation += 1
    let token = generation
    let hadControl = controlling
    controlling = false
    authorizationTask?.cancel()
    results.removeAll()
    error = nil
    authorizing = true
    Task {
      // Behind any in-flight request; report whether restoration succeeded.
      let reply = try? await session.send([])
      await session.stop()
      guard token == generation else { return }
      authorizing = false
      if reply?.contains(Int32(FAN_RESTORE_FAILED.rawValue)) == true {
        error = "A fan did not accept the automatic reset. The helper is retrying.".localized
      } else if hadControl && reply == nil {
        error = "Could not confirm automatic control. Check the hardware modes below.".localized
      }
    }
  }

  private func refresh() async {
    let snapshot = await Task.detached(priority: .utility) { Monitor.read() }.value
    fans = snapshot.fans
    sensors = snapshot.sensors
    hardwareAvailable = snapshot.available
    date = Date()
    guard controlling else { return }
    let token = generation
    var requests = Array(repeating: FanRequest(), count: Int(FAN_LIMIT))
    var issues: [Int: String] = [:]

    var nextCurves: [Int: CurveControl] = [:]
    if !sleeping && hardwareAvailable {
      for fan in fans {
        let policy = settings.effective(for: fan.id, at: date).policy
        guard policy.mode != .automatic else { continue }
        if policy.mode == .minimum && !fan.supportsMinimum {
          issues[fan.id] = "This Mac does not expose a writable automatic minimum.".localized
          continue
        }
        let target: Int
        if policy.mode == .sensor || policy.mode == .smart {
          guard let sensor = sensors.first(where: { $0.id == policy.sensor }),
            sensor.degrees.isFinite,
            policy.validCurve(minimum: fan.minimum, maximum: fan.maximum)
          else {
            issues[fan.id] = "Sensor unavailable or curve invalid; using automatic.".localized
            continue
          }
          var control = curves[fan.id] ?? CurveControl()
          let requested = control.target(
            for: policy,
            temperature: sensor.degrees,
            minimum: fan.minimum,
            maximum: fan.maximum
          )
          nextCurves[fan.id] = control
          guard let requested else { continue }
          target = requested
        } else {
          target = policy.rpm
        }
        guard let rpm = Int32(exactly: target) else {
          issues[fan.id] = "RPM is outside this fan's hardware range.".localized
          continue
        }
        let mode = policy.mode == .minimum ? FAN_MINIMUM : FAN_FIXED
        requests[fan.id] = FanRequest(mode: Int32(mode.rawValue), rpm: rpm)
      }
    }
    curves = nextCurves
    do {
      let reply = try await session.send(requests)
      guard token == generation else { return }
      for fan in fans {
        switch reply[fan.id] {
        case Int32(FAN_OK.rawValue): continue
        case Int32(FAN_UNAVAILABLE.rawValue):
          issues[fan.id] = "This firmware does not support the requested control.".localized
        case Int32(FAN_IN_USE.rawValue):
          issues[fan.id] =
            "Another fan controller is active. Return that fan to automatic first.".localized
        case Int32(FAN_OUT_OF_RANGE.rawValue):
          issues[fan.id] = "RPM is outside this fan's hardware range.".localized
        case Int32(FAN_RESTORE_FAILED.rawValue):
          issues[fan.id] = "The fan did not accept the automatic reset.".localized
        case Int32(FAN_THERMAL_LIMIT.rawValue):
          issues[fan.id] = "High thermal pressure; using automatic.".localized
        default:
          issues[fan.id] = "The fan rejected the requested setting; using automatic.".localized
        }
        curves[fan.id] = nil
      }
      results = issues
    } catch {
      guard token == generation else { return }
      controlling = false
      curves.removeAll()
      results.removeAll()
      self.error = error.localizedDescription
    }
  }
}
