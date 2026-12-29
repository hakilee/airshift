import AirShiftCore
import SwiftUI

struct WeeklyTimeline: View {
  let settings: AirShiftCore.Settings
  let fanIDs: [Int]
  let now: Date
  let edit: (Schedule) -> Void
  @State private var selectedFan = 0
  @Environment(\.locale) private var locale

  private var calendar: Calendar {
    var calendar = Calendar.autoupdatingCurrent
    calendar.locale = locale
    return calendar
  }
  private var fan: Int { fanIDs.contains(selectedFan) ? selectedFan : fanIDs.first ?? 0 }
  private let ticks = [0, 6, 12, 18, 24]

  var body: some View {
    let time = calendar.dateComponents([.weekday, .hour, .minute], from: now)
    VStack(alignment: .leading, spacing: AirShiftDesign.Space.related) {
      HStack {
        Text("Weekly timeline".localized).airHeading(.h2, font: AirShiftDesign.TypeStyle.section)
        Spacer()
        if !fanIDs.isEmpty {
          Picker("Fan".localized, selection: Binding(get: { fan }, set: { selectedFan = $0 })) {
            ForEach(fanIDs, id: \.self) { id in Text(L10n.text("Fan \(id + 1)")).tag(id) }
          }
          .labelsHidden()
          .fixedSize()
        }
      }
      HStack(spacing: AirShiftDesign.Space.related) {
        Color.clear.frame(width: 42)
        HStack {
          ForEach(ticks, id: \.self) { hour in
            Text(String(format: "%02d:00", hour))
              .font(.caption.monospacedDigit())
              .foregroundStyle(AirShiftDesign.muted)
            if hour != ticks.last { Spacer(minLength: 0) }
          }
        }
      }
      ForEach(0..<7) { offset in
        let weekday = (calendar.firstWeekday + offset - 1) % 7 + 1
        let current = time.weekday == weekday
        HStack(spacing: AirShiftDesign.Space.related) {
          Text(calendar.shortStandaloneWeekdaySymbols[weekday - 1])
            .font(current ? AirShiftDesign.TypeStyle.action : AirShiftDesign.TypeStyle.note)
            .frame(width: 42, alignment: .leading)
            .accessibilityLabel(calendar.standaloneWeekdaySymbols[weekday - 1])
          GeometryReader { track in
            let width = track.size.width
            ZStack(alignment: .leading) {
              RoundedRectangle(cornerRadius: 4).fill(AirShiftDesign.ink.opacity(0.06))
              ForEach(ticks.dropFirst().dropLast(), id: \.self) { hour in
                Rectangle().fill(AirShiftDesign.ink.opacity(0.14))
                  .frame(width: 1)
                  .offset(x: width * Double(hour) / 24)
              }
              ForEach(settings.scheduleBlocks(for: fan, weekday: weekday)) { block in
                let title =
                  "\(block.rule.name): \(minuteLabel(block.minutes.lowerBound))–\(minuteLabel(block.minutes.upperBound))"
                Button {
                  edit(block.rule)
                } label: {
                  RoundedRectangle(cornerRadius: 3)
                    .fill(block.rule.policy.mode.timelineColor)
                    .frame(width: max(1, width * Double(block.minutes.count) / 1440))
                    .frame(height: 16)
                }
                .buttonStyle(.plain)
                .help(title)
                .accessibilityLabel(title)
                .offset(x: width * Double(block.minutes.lowerBound) / 1440)
              }
              if current, let hour = time.hour, let minute = time.minute {
                Rectangle().fill(AirShiftDesign.ink)
                  .frame(width: 2)
                  .offset(x: width * Double(hour * 60 + minute) / 1440)
                  .allowsHitTesting(false)
                  .accessibilityHidden(true)
              }
            }
          }
          .frame(height: 20)
        }
      }
      HStack(spacing: AirShiftDesign.Space.row) {
        ForEach(Mode.allCases) { mode in
          Label(mode.title, systemImage: "circle.fill")
            .font(.caption)
            .foregroundStyle(mode.timelineColor)
        }
      }
    }
    .modifier(CardSurface())
  }

  private func minuteLabel(_ minute: Int) -> String {
    String(format: "%02d:%02d", minute / 60, minute % 60)
  }
}

extension Mode {
  fileprivate var timelineColor: Color {
    switch self {
    case .automatic: AirShiftDesign.muted
    case .minimum: AirShiftDesign.minimum
    case .fixed: AirShiftDesign.fixed
    case .smart: AirShiftDesign.smart
    case .sensor: AirShiftDesign.busy
    }
  }
}
