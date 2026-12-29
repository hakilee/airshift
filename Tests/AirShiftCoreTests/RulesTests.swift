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

@Test func customCurveInterpolatesAndUsesEachFansMaximum() {
  var policy = Policy(mode: .sensor)
  policy.startRPM = 2500
  policy.automaticBelow = true
  policy.points = [CurvePoint(65, 3200), CurvePoint(75, 4500)]
  policy.upper = 85
  #expect(policy.target(temperature: 45, minimum: 1500, maximum: 5400) == nil)
  #expect(policy.target(temperature: 55, minimum: 1500, maximum: 5400) == 2500)
  #expect(policy.target(temperature: 60, minimum: 1500, maximum: 5400) == 2850)
  #expect(policy.target(temperature: 70, minimum: 1500, maximum: 5400) == 3850)
  #expect(policy.target(temperature: 85, minimum: 1500, maximum: 5400) == 5400)
  #expect(policy.target(temperature: 100, minimum: 1500, maximum: 5800) == 5800)
}

@Test func smartMinimumUsesFloorAndRespondsToHeatingWithoutDelay() {
  var policy = Policy(mode: .smart, rpm: 2500)
  policy.automaticBelow = true
  policy.points = [CurvePoint(65, 3500)]
  var control = CurveControl()
  func speed(_ t: Double?) -> Int? {
    control.target(for: policy, temperature: t, minimum: 1500, maximum: 5000)
  }
  #expect(speed(40) == 2500)
  #expect(speed(65) == 3500)
  #expect(speed(64) == 3500)
  #expect(speed(62) == 3400)
  #expect(speed(80) == 5000)
  #expect(speed(nil) == nil)
  #expect(speed(60) == 3000)
  #expect(speed(.nan) == nil)
  #expect(speed(80) == 5000)
  policy.rpm = 3000
  #expect(speed(40) == 3000)
  policy.mode = .sensor
  #expect(speed(40) == nil)
}

@Test func invalidPointsFallBackToAutomatic() {
  var policy = Policy(mode: .smart)
  for points in [
    [CurvePoint(55, 3000)], [CurvePoint(60, 2300)], [CurvePoint(70, 5200)],
    [CurvePoint(70, 3500), CurvePoint(75, 3000)], [CurvePoint(80, 4500)],
  ] {
    policy.points = points
    #expect(policy.target(temperature: 70, minimum: 1500, maximum: 5000) == nil)
  }
}

@Test func legacyCurveAndNewScheduledCurvesRoundTrip() throws {
  let data = Data(#"{"mode":"sensor","sensor":"Tp09","rpm":2500,"lower":55,"upper":80}"#.utf8)
  let old = try JSONDecoder().decode(Policy.self, from: data)
  #expect(old.target(temperature: 67.5, minimum: 1500, maximum: 4500) == 3000)
  var settings = AirShiftCore.Settings()
  var schedule = Schedule()
  schedule.startMinute = 0
  schedule.endMinute = 0
  schedule.policy = Policy(mode: .smart, rpm: 2500)
  schedule.policy.points = [CurvePoint(70, 4000)]
  settings.schedules = [schedule]
  settings.fans[0] = old
  let decoded = try JSONDecoder()
    .decode(AirShiftCore.Settings.self, from: JSONEncoder().encode(settings))
  #expect(decoded == settings)
  #expect(
    decoded.effective(for: 0, at: Date()).policy
      .target(temperature: 70, minimum: 1500, maximum: 5000) == 4000
  )
}
