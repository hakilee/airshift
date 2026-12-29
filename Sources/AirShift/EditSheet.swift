import AirShiftCore
import SwiftUI

enum Editor: Identifiable {
  case fan(Int, Policy)
  case schedule(Schedule)

  var id: String {
    switch self {
    case .fan(let index, _): "fan-\(index)"
    case .schedule(let rule): rule.id.uuidString
    }
  }
}

struct EditSheet: View {
  let editor: Editor
  let model: Dashboard
  @State private var policy: Policy
  @State private var rule: Schedule
  @State private var confirmingDelete = false
  @Environment(\.dismiss) private var dismiss

  init(editor: Editor, model: Dashboard) {
    self.editor = editor
    self.model = model
    switch editor {
    case .fan(_, let policy):
      _policy = State(initialValue: policy)
      _rule = State(initialValue: Schedule())
    case .schedule(let rule):
      _policy = State(initialValue: rule.policy)
      _rule = State(initialValue: rule)
    }
  }

  private var availableFans: [Fan] {
    let selected: Int?
    switch editor {
    case .fan(let index, _): selected = index
    case .schedule: selected = rule.fan
    }
    return model.fans.filter { selected == nil || $0.id == selected }
  }

  private var issue: String? {
    if case .schedule = editor {
      if rule.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        return "Enter a name.".localized
      }
      if rule.weekdays.isEmpty { return "Select at least one starting day.".localized }
    }
    if policy.mode == .sensor || policy.mode == .smart {
      if availableFans.isEmpty
        || availableFans.contains(where: {
          !policy.validCurve(minimum: $0.minimum, maximum: $0.maximum)
        })
      {
        return "Use increasing temperatures and nondecreasing speeds within each fan’s range."
          .localized
      }
    } else if policy.mode != .automatic {
      if !(1...20000).contains(policy.rpm)
        || availableFans.contains(where: { !(($0.minimum)...($0.maximum)).contains(policy.rpm) })
      {
        return "Enter an RPM within the selected fan’s hardware range.".localized
      }
    }
    return nil
  }

  var body: some View {
    VStack(alignment: .leading, spacing: AirShiftDesign.Space.field) {
      Text(title).airHeading(.h1, font: AirShiftDesign.TypeStyle.sheet)
      Form {
        if case .schedule = editor {
          TextField("Name".localized, text: $rule.name)
          Picker("Apply to".localized, selection: $rule.fan) {
            Text("All fans".localized).tag(nil as Int?)
            ForEach(model.fans) { Text($0.name).tag(Optional($0.id)) }
            if let id = rule.fan, !model.fans.contains(where: { $0.id == id }) {
              Text(L10n.text("Fan \(id + 1) (unavailable)")).tag(Optional(id))
            }
          }
          LabeledContent("Starting days".localized) {
            HStack(spacing: AirShiftDesign.Space.tight) {
              let days = Calendar.autoupdatingCurrent.shortWeekdaySymbols
              ForEach(days.indices, id: \.self) { index in
                Toggle(
                  days[index],
                  isOn: Binding(
                    get: { rule.weekdays.contains(index + 1) },
                    set: {
                      if $0 {
                        rule.weekdays.insert(index + 1)
                      } else {
                        rule.weekdays.remove(index + 1)
                      }
                    }
                  )
                )
                .toggleStyle(.button)
              }
            }
          }
          DatePicker(
            "Starts".localized,
            selection: time($rule.startMinute),
            displayedComponents: .hourAndMinute
          )
          DatePicker(
            "Ends".localized,
            selection: time($rule.endMinute),
            displayedComponents: .hourAndMinute
          )
          Text(
            "Uses local time. An earlier end passes midnight; equal times cover 24 hours.".localized
          )
          .airNote()
          Divider()
        }
        Picker("Policy".localized, selection: $policy.mode) {
          ForEach(Mode.allCases) { Text($0.title).tag($0) }
        }
        switch policy.mode {
        case .automatic:
          Text("macOS controls the fan.".localized).foregroundStyle(AirShiftDesign.muted)
        case .minimum, .fixed:
          PolicyNumberField("Speed (RPM)".localized, value: $policy.rpm)
          if policy.mode == .minimum {
            Text(
              "Sets a floor and lets macOS raise fan speed. Requires a writable firmware minimum."
                .localized
            )
            .foregroundStyle(AirShiftDesign.muted)
            if availableFans.contains(where: { !$0.supportsMinimum }) {
              Label(
                "At least one selected fan cannot set a minimum; it stays in automatic.".localized,
                systemImage: "info.circle"
              )
              .foregroundStyle(AirShiftDesign.busy)
            }
          } else {
            Text(
              "Holds the requested RPM. AirShift releases manual control at high thermal pressure."
                .localized
            )
            .foregroundStyle(AirShiftDesign.muted)
          }
        case .sensor, .smart:
          Picker("Sensor".localized, selection: $policy.sensor) {
            ForEach(model.sensors) { sensor in
              Label(sensor.pickerTitle, systemImage: sensor.component.symbol).tag(sensor.id)
            }
            if !model.sensors.contains(where: { $0.id == policy.sensor }) {
              Text(L10n.text("\(policy.sensor) (unavailable)")).tag(policy.sensor)
            }
          }
          if policy.mode == .smart {
            PolicyNumberField("Minimum RPM".localized, value: $policy.rpm)
            Text(
              "AirShift controls RPM directly, not macOS. Sensor loss or high thermal pressure restores automatic control."
                .localized
            )
            .airNote()
          }
        }
      }
      .formStyle(.columns)
      .textFieldStyle(.roundedBorder)

      if policy.mode == .smart || policy.mode == .sensor,
        let minimum = availableFans.map(\.minimum).max(),
        let maximum = availableFans.map(\.maximum).min(), maximum > minimum
      {
        CurveEditor(
          policy: $policy,
          minimum: minimum,
          maximum: maximum,
          temperature: model.sensors.first { $0.id == policy.sensor }?.degrees
        )
      }
      if let issue {
        Label(issue, systemImage: "exclamationmark.circle").foregroundStyle(AirShiftDesign.busy)
      }
    }
    .scenePadding()
    .frame(width: AirShiftDesign.Layout.sheetWidth)
    .toolbar {
      if case .schedule = editor, model.settings.schedules.contains(where: { $0.id == rule.id }) {
        ToolbarItem(placement: .destructiveAction) {
          Button("Delete…".localized, role: .destructive) { confirmingDelete = true }
        }
      }
      ToolbarItem(placement: .cancellationAction) {
        Button("Cancel".localized, role: .cancel) { dismiss() }
          .keyboardShortcut(.cancelAction)
      }
      ToolbarItem(placement: .confirmationAction) {
        Button("Save".localized) {
          switch editor {
          case .fan(let index, _): model.settings.fans[index] = policy
          case .schedule:
            rule.name = rule.name.trimmingCharacters(in: .whitespacesAndNewlines)
            rule.policy = policy
            if let position = model.settings.schedules.firstIndex(where: { $0.id == rule.id }) {
              model.settings.schedules[position] = rule
            } else {
              model.settings.schedules.append(rule)
            }
          }
          dismiss()
        }
        .tint(AirShiftDesign.ink)
        .keyboardShortcut(.defaultAction)
        .disabled(issue != nil)
      }
    }
    .confirmationDialog("Delete this schedule?".localized, isPresented: $confirmingDelete) {
      Button("Delete Schedule".localized, role: .destructive) {
        model.settings.schedules.removeAll { $0.id == rule.id }
        dismiss()
      }
    }
  }

  private var title: String {
    switch editor {
    case .fan(let index, _): L10n.text("Fan \(index + 1) Policy")
    case .schedule: "Schedule".localized
    }
  }

  private func time(_ minute: Binding<Int>) -> Binding<Date> {
    Binding {
      Calendar.current.date(
        from: DateComponents(
          year: 2001,
          month: 1,
          day: 15,
          hour: minute.wrappedValue / 60,
          minute: minute.wrappedValue % 60
        )
      ) ?? .now
    } set: { date in
      let components = Calendar.current.dateComponents([.hour, .minute], from: date)
      minute.wrappedValue = (components.hour ?? 0) * 60 + (components.minute ?? 0)
    }
  }
}

private struct PolicyNumberField: View {
  let title: String
  @Binding var value: Int

  init(_ title: String, value: Binding<Int>) {
    self.title = title
    _value = value
  }

  var body: some View {
    LabeledContent(title) {
      TextField(title, value: $value, format: .number.grouping(.never))
        .labelsHidden()
        .multilineTextAlignment(.trailing)
        .frame(width: AirShiftDesign.Layout.numberFieldWidth)
    }
  }
}
