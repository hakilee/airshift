import AirShiftCore
import Foundation
import Testing

@Test func overnightUsesStartingDayEvenAcrossTheWeekBoundary() {
  var rule = Schedule()
  rule.weekdays = [7]
  rule.startMinute = 1320
  rule.endMinute = 360
  #expect(!rule.contains(weekday: 7, minute: 1319))
  #expect(rule.contains(weekday: 7, minute: 1320))
  #expect(rule.contains(weekday: 1, minute: 359))
  #expect(!rule.contains(weekday: 1, minute: 360))
  #expect(!rule.contains(weekday: 2, minute: 120))
}

@Test func matchingTimesMeanTwentyFourHoursFromTheSelectedStart() {
  var rule = Schedule()
  rule.weekdays = [2]
  rule.startMinute = 540
  rule.endMinute = 540
  #expect(!rule.contains(weekday: 2, minute: 539))
  #expect(rule.contains(weekday: 2, minute: 540))
  #expect(rule.contains(weekday: 3, minute: 539))
  #expect(!rule.contains(weekday: 3, minute: 540))
}

@Test func firstMatchingRuleWinsAndUnmatchedFansKeepTheirOwnPolicy() throws {
  var settings = Settings()
  var first = Schedule()
  first.fan = 0
  first.policy = Policy(mode: .minimum, rpm: 2500)
  var second = Schedule()
  second.fan = 0
  second.policy = Policy(mode: .fixed, rpm: 2500)
  settings.schedules = [first, second]
  settings.fans[1] = Policy(mode: .fixed, rpm: 3200)
  let calendar = Calendar(identifier: .gregorian)
  let noon = try #require(
    calendar.date(from: DateComponents(year: 2026, month: 1, day: 5, hour: 12))
  )
  #expect(settings.effective(for: 0, at: noon, calendar: calendar).policy == first.policy)
  settings.schedules[0].enabled = false
  #expect(settings.effective(for: 0, at: noon, calendar: calendar).policy == second.policy)
  #expect(settings.effective(for: 1, at: noon, calendar: calendar).policy.rpm == 3200)
}

@Test func curveIsBoundedAndInvalidInputReturnsControlToTheSystem() {
  var curve = Policy(mode: .sensor)
  #expect(curve.target(temperature: nil, minimum: 1500, maximum: 4500) == nil)
  #expect(curve.target(temperature: 30, minimum: 1500, maximum: 4500) == 1500)
  #expect(curve.target(temperature: 67.5, minimum: 1500, maximum: 4500) == 3000)
  #expect(curve.target(temperature: 95, minimum: 1500, maximum: 4500) == 4500)
  curve.upper = curve.lower
  #expect(curve.target(temperature: 60, minimum: 1500, maximum: 4500) == nil)
}

@Test func schedulesAndFanSettingsRoundTrip() throws {
  var settings = Settings()
  settings.fans[0] = Policy(mode: .minimum, rpm: 2500)
  settings.schedules = [Schedule()]
  settings.showRPM = false
  let restored = try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(settings))
  #expect(restored == settings)
}

@Test func timelineUsesFanScopePriorityAndOvernightCarry() {
  var settings = Settings()
  var priority = Schedule()
  priority.fan = 0
  priority.weekdays = [2]
  priority.startMinute = 60
  priority.endMinute = 120
  var overnight = Schedule()
  overnight.weekdays = [1]
  overnight.startMinute = 1320
  overnight.endMinute = 180
  var disabled = Schedule()
  disabled.enabled = false
  settings.schedules = [disabled, priority, overnight]
  let monday = settings.scheduleBlocks(for: 0, weekday: 2)
  #expect(monday.map(\.minutes) == [0..<60, 60..<120, 120..<180])
  #expect(monday.map(\.rule.id) == [overnight.id, priority.id, overnight.id])
  #expect(settings.scheduleBlocks(for: 1, weekday: 2).map(\.minutes) == [0..<180])
  #expect(settings.scheduleBlocks(for: 0, weekday: 1).map(\.minutes) == [1320..<1440])
}
