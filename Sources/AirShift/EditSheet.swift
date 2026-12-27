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
            if rule.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return "Enter a name." }
            if rule.weekdays.isEmpty { return "Select at least one starting day." }
        }
        if policy.mode == .sensor {
            if !(0...100).contains(policy.lower) || !(1...105).contains(policy.upper) || policy.lower >= policy.upper {
                return "Use an increasing temperature range between 0 and 105 °C."
            }
        } else if policy.mode != .automatic {
            if !(1...20000).contains(policy.rpm)
                || availableFans.contains(where: { !(($0.minimum)...($0.maximum)).contains(policy.rpm) }) {
                return "Enter an RPM within the selected fan’s hardware range."
            }
        }
        return nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title).font(.title2.bold())
            Form {
                if case .schedule = editor {
                    TextField("Name", text: $rule.name)
                    Picker("Apply to", selection: $rule.fan) {
                        Text("All fans").tag(nil as Int?)
                        ForEach(model.fans) { Text($0.name).tag(Optional($0.id)) }
                        if let id = rule.fan, !model.fans.contains(where: { $0.id == id }) {
                            Text("Fan \(id + 1) (unavailable)").tag(Optional(id))
                        }
                    }
                    LabeledContent("Starting days") {
                        HStack(spacing: 4) {
                            let days = Calendar.autoupdatingCurrent.shortWeekdaySymbols
                            ForEach(days.indices, id: \.self) { index in
                                Toggle(days[index], isOn: Binding(
                                    get: { rule.weekdays.contains(index + 1) },
                                    set: {
                                        if $0 { rule.weekdays.insert(index + 1) }
                                        else { rule.weekdays.remove(index + 1) }
                                    }
                                ))
                                .toggleStyle(.button)
                            }
                        }
                    }
                    DatePicker("Starts", selection: time($rule.startMinute), displayedComponents: .hourAndMinute)
                    DatePicker("Ends", selection: time($rule.endMinute), displayedComponents: .hourAndMinute)
                    Text("Uses local time. An earlier end passes midnight; equal times cover 24 hours.")
                        .font(.callout).foregroundStyle(.secondary)
                    Divider()
                }
                Picker("Policy", selection: $policy.mode) {
                    ForEach(Mode.allCases) { Text($0.title).tag($0) }
                }
                switch policy.mode {
                case .automatic:
                    Text("macOS controls the fan.").foregroundStyle(.secondary)
                case .minimum, .fixed:
                    TextField("Speed (RPM)", value: $policy.rpm, format: .number.grouping(.never))
                    if policy.mode == .minimum {
                        Text("Sets a floor and lets macOS raise fan speed. Requires a writable firmware minimum.")
                            .foregroundStyle(.secondary)
                        if availableFans.contains(where: { !$0.supportsMinimum }) {
                            Label("At least one selected fan cannot set a minimum; it stays in automatic.", systemImage: "info.circle")
                                .foregroundStyle(.orange)
                        }
                    } else {
                        Text("Holds the requested RPM. AirShift releases manual control at high thermal pressure.")
                            .foregroundStyle(.secondary)
                    }
                case .sensor:
                    Picker("Sensor", selection: $policy.sensor) {
                        ForEach(model.sensors) { Text($0.id).tag($0.id) }
                        if !model.sensors.contains(where: { $0.id == policy.sensor }) {
                            Text("\(policy.sensor) (unavailable)").tag(policy.sensor)
                        }
                    }
                    TextField("Minimum at (°C)", value: $policy.lower, format: .number)
                    TextField("Maximum at (°C)", value: $policy.upper, format: .number)
                    Text("Speed rises linearly across this range. If the sensor is unavailable, macOS takes over.")
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if let issue { Label(issue, systemImage: "exclamationmark.circle").foregroundStyle(.orange) }
            HStack {
                if case .schedule = editor, model.settings.schedules.contains(where: { $0.id == rule.id }) {
                    Button("Delete…", role: .destructive) { confirmingDelete = true }
                }
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Save") {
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
                .keyboardShortcut(.defaultAction)
                .disabled(issue != nil)
            }
        }
        .padding(24)
        .frame(width: 540)
        .confirmationDialog("Delete this schedule?", isPresented: $confirmingDelete) {
            Button("Delete Schedule", role: .destructive) {
                model.settings.schedules.removeAll { $0.id == rule.id }
                dismiss()
            }
        }
    }

    private var title: String {
        switch editor {
        case .fan(let index, _): "Fan \(index + 1) Policy"
        case .schedule: "Schedule"
        }
    }

    private func time(_ minute: Binding<Int>) -> Binding<Date> {
        Binding {
            Calendar.current.date(
                from: DateComponents(year: 2001, month: 1, day: 15,
                    hour: minute.wrappedValue / 60, minute: minute.wrappedValue % 60)) ?? .now
        } set: { date in
            let components = Calendar.current.dateComponents([.hour, .minute], from: date)
            minute.wrappedValue = (components.hour ?? 0) * 60 + (components.minute ?? 0)
        }
    }
}
