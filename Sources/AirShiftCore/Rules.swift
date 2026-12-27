import Foundation

public enum Mode: String, CaseIterable, Codable, Identifiable, Sendable {
  case automatic, minimum, fixed, sensor
  public var id: Self { self }
}

public struct Policy: Codable, Equatable, Sendable {
  public var mode: Mode = .automatic
  public var rpm = 2500
  public var sensor = "Tp09"
  public var lower = 55
  public var upper = 80

  public init(mode: Mode = .automatic, rpm: Int = 2500) {
    self.mode = mode
    self.rpm = rpm
  }

  public func target(temperature: Double?, minimum: Int, maximum: Int) -> Int? {
    switch mode {
    case .automatic:
      return nil
    case .minimum, .fixed:
      return rpm
    case .sensor:
      guard let temperature, temperature.isFinite, (0...100).contains(lower),
        (1...105).contains(upper), upper > lower, maximum > minimum
      else { return nil }
      let fraction = (temperature - Double(lower)) / Double(upper - lower)
      return minimum + Int((Double(maximum - minimum) * min(1, max(0, fraction))).rounded())
    }
  }
}

public struct Schedule: Codable, Equatable, Identifiable, Sendable {
  public var id = UUID()
  public var name = "New schedule"
  public var enabled = true
  public var weekdays: Set<Int> = Set(1...7)
  public var startMinute = 9 * 60
  public var endMinute = 18 * 60
  public var fan: Int?
  public var policy = Policy(mode: .fixed)

  public init() {}

  public func contains(weekday: Int, minute: Int) -> Bool {
    guard enabled, (1...7).contains(weekday), (0..<1440).contains(minute),
      (0..<1440).contains(startMinute), (0..<1440).contains(endMinute)
    else { return false }
    if startMinute < endMinute {
      return weekdays.contains(weekday) && (startMinute..<endMinute).contains(minute)
    }
    // Overnight (or 24 hours when the times match): the selected day owns the start.
    let previousDay = weekday == 1 ? 7 : weekday - 1
    return (minute >= startMinute && weekdays.contains(weekday))
      || (minute < endMinute && weekdays.contains(previousDay))
  }
}

public struct Settings: Codable, Equatable, Sendable {
  public var fans: [Int: Policy] = [:]
  public var schedules: [Schedule] = []
  public var showRPM = true

  public init() {}

  public func effective(for fan: Int, at date: Date, calendar: Calendar = .autoupdatingCurrent)
    -> (policy: Policy, rule: String?)
  {
    let time = calendar.dateComponents([.weekday, .hour, .minute], from: date)
    if let weekday = time.weekday, let hour = time.hour, let minute = time.minute,
      let match = applicableSchedules(for: fan)
        .first(where: {
          $0.contains(weekday: weekday, minute: hour * 60 + minute)
        })
    {
      return (match.policy, match.name)
    }
    return (fans[fan] ?? Policy(), nil)
  }

  public struct ScheduleBlock: Identifiable, Equatable, Sendable {
    public let rule: Schedule
    public let minutes: Range<Int>
    public var id: Int { minutes.lowerBound }
  }

  public func scheduleBlocks(for fan: Int, weekday: Int) -> [ScheduleBlock] {
    let rules = applicableSchedules(for: fan)
    let edges = Set([0, 1440] + rules.flatMap { [$0.startMinute, $0.endMinute] })
      .filter { (0...1440).contains($0) }.sorted()
    var blocks: [ScheduleBlock] = []
    for (start, end) in zip(edges, edges.dropFirst()) {
      guard let rule = rules.first(where: { $0.contains(weekday: weekday, minute: start) })
      else { continue }

      if let last = blocks.last, last.rule.id == rule.id, last.minutes.upperBound == start {
        blocks[blocks.count - 1] = ScheduleBlock(rule: rule, minutes: last.minutes.lowerBound..<end)
      } else {
        blocks.append(ScheduleBlock(rule: rule, minutes: start..<end))
      }
    }
    return blocks
  }

  private func applicableSchedules(for fan: Int) -> [Schedule] {
    schedules.filter { $0.enabled && ($0.fan == nil || $0.fan == fan) }
  }
}
