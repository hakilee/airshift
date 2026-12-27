import AirShiftCore
import SwiftUI

struct DashboardView: View {
    enum Page: String, CaseIterable, Identifiable {
        case fans = "Fans", schedules = "Schedules", sensors = "Sensors", settings = "Settings"

        var id: Self { self }
        var icon: String {
            switch self {
            case .fans: "fan"
            case .schedules: "clock"
            case .sensors: "thermometer.medium"
            case .settings: "gearshape"
            }
        }
    }

    @Bindable var model: Dashboard
    @State private var page: Page = .fans
    @State private var edit: Editor?
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .firstTextBaseline) {
                    Text(page.rawValue).font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                    Spacer()
                    if model.authorizing {
                        ProgressView().controlSize(.small)
                    } else if model.controlling {
                        Button("Pause Control", action: model.pause)
                    } else {
                        Button("Enable Control…", action: model.enable)
                            .buttonStyle(.borderedProminent)
                            .disabled(model.fans.isEmpty || !model.hardwareAvailable)
                    }
                }
                if let error = model.error {
                    Label(error, systemImage: "exclamationmark.circle")
                        .font(.callout).foregroundStyle(.orange).accessibilityAddTraits(.updatesFrequently)
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        switch page {
                        case .fans: fans
                        case .schedules: schedules
                        case .sensors: sensors
                        case .settings: settings
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 2)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .sheet(item: $edit) { item in
            EditSheet(editor: item, model: model)
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 8) {
                Image(systemName: "fan.circle.fill").font(.title2)
                Text("AirShift").font(.headline)
            }
            .padding(.horizontal, 12)
            List(selection: $page) {
                ForEach(Page.allCases) { destination in
                    Label(destination.rawValue, systemImage: destination.icon).tag(destination)
                }
            }
            .listStyle(.sidebar)
            .listItemTint(.monochrome)
            .scrollContentBackground(.hidden)
            Label(
                model.controlling ? "Control enabled" : "Monitoring only",
                systemImage: model.controlling ? "circle.fill" : "circle"
            )
            .font(.footnote.weight(.medium))
            .foregroundStyle(model.controlling ? Color.accentColor : Color.secondary)
            .padding(.horizontal, 12)
        }
        .padding(.vertical, 16)
        .frame(width: 190)
        .background(colorScheme == .dark ? .white.opacity(0.06) : .black.opacity(0.045),
                    in: RoundedRectangle(cornerRadius: 20))
        .padding([.leading, .vertical], 10)
    }

    private var fans: some View {
        Group {
            if model.fans.isEmpty {
                ContentUnavailableView(
                    model.hardwareAvailable ? "No fans detected" : "Fan data unavailable",
                    systemImage: "fan",
                    description: Text("Available temperature readings are still shown in Sensors."))
            }
            ForEach(model.fans) { fan in
                let active = model.settings.effective(for: fan.id, at: model.date)
                let defaultPolicy = model.settings.fans[fan.id] ?? Policy()
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .firstTextBaseline) {
                        Label(fan.name, systemImage: "fan").font(.headline)
                        Spacer()
                        Text("\(fan.rpm.formatted()) RPM").font(.title2.bold().monospacedDigit())
                    }
                    ProgressView(value: Double(fan.rpm), total: Double(max(fan.rpm, fan.maximum)))
                        .accessibilityLabel("Fan speed compared to maximum")
                    HStack {
                        Text("Hardware range: \(fan.minimum.formatted())–\(fan.maximum.formatted()) RPM")
                        Spacer()
                        if fan.hardwareMode > 0 { Label("Manual hardware mode", systemImage: "hand.raised") }
                    }
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    Divider()
                    HStack(alignment: .firstTextBaseline) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Default: \(defaultPolicy.summary)").font(.callout.weight(.medium))
                            if let name = active.rule {
                                Text("\(model.controlling ? "Scheduled" : "Matching schedule"): \(name) · \(active.policy.summary)")
                                    .font(.callout).foregroundStyle(.secondary)
                            }
                            if let issue = model.results[fan.id] {
                                Text(issue).font(.callout).foregroundStyle(.orange)
                            }
                        }
                        Spacer(minLength: 16)
                        Button("Edit…") { edit = .fan(fan.id, defaultPolicy) }
                            .accessibilityLabel("Edit \(fan.name)")
                    }
                }
                .card()
            }
        }
    }

    private var schedules: some View {
        Group {
            HStack {
                Text("The first matching schedule wins for each fan.").foregroundStyle(.secondary)
                Spacer()
                Button("Add Schedule…", systemImage: "plus") { edit = .schedule(Schedule()) }
            }
            if model.settings.schedules.isEmpty {
                ContentUnavailableView("No schedules", systemImage: "clock",
                    description: Text("Add a rule to change a fan policy by weekday and time."))
            }
            ForEach(Array(model.settings.schedules.enumerated()), id: \.element.id) { index, rule in
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(rule.name).font(.headline)
                        Text("\(rule.daySummary) · \(rule.timeSummary) · \(rule.fan.map { "Fan \($0 + 1)" } ?? "All fans")")
                            .font(.callout).foregroundStyle(.secondary)
                        Text(rule.policy.summary).font(.callout)
                    }
                    Spacer()
                    ControlGroup {
                        Button {
                            model.settings.schedules.swapAt(index, index - 1)
                        } label: {
                            Image(systemName: "chevron.up")
                        }
                        .disabled(index == 0)
                        .help("Move earlier")
                        .accessibilityLabel("Move \(rule.name) earlier")
                        Button {
                            model.settings.schedules.swapAt(index, index + 1)
                        } label: {
                            Image(systemName: "chevron.down")
                        }
                        .disabled(index == model.settings.schedules.count - 1)
                        .help("Move later")
                        .accessibilityLabel("Move \(rule.name) later")
                    }
                    Button("Edit…") { edit = .schedule(rule) }
                        .accessibilityLabel("Edit \(rule.name)")
                    Toggle("Enable \(rule.name)", isOn: Binding(
                        get: { model.settings.schedules.first { $0.id == rule.id }?.enabled ?? false },
                        set: { value in
                            if let position = model.settings.schedules.firstIndex(where: { $0.id == rule.id }) {
                                model.settings.schedules[position].enabled = value
                            }
                        }
                    ))
                    .toggleStyle(.switch)
                    .labelsHidden()
                }
                .card()
            }
        }
    }

    private var sensors: some View {
        Group {
            if model.sensors.isEmpty {
                ContentUnavailableView("No sensors available", systemImage: "thermometer.medium")
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(model.sensors) { sensor in
                        HStack {
                            Text(sensor.id).font(.system(.body, design: .monospaced))
                            Spacer()
                            Text(sensor.degrees, format: .number.precision(.fractionLength(1)))
                                .monospacedDigit()
                            Text("°C").foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 8)
                        if sensor.id != model.sensors.last?.id { Divider() }
                    }
                }
                .card()
            }
        }
    }

    private var settings: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle("Show highest RPM in the menu bar", isOn: $model.settings.showRPM)
            Divider()
            Text("AirShift starts in monitoring mode. Schedules apply while the app is open and control is enabled; pausing or quitting releases AirShift’s overrides.")
                .font(.callout).foregroundStyle(.secondary)
        }
        .card()
    }
}

private extension View {
    func card() -> some View {
        padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 16))
            .overlay {
                RoundedRectangle(cornerRadius: 16).strokeBorder(.primary.opacity(0.08))
                    .allowsHitTesting(false)
            }
    }
}

extension Policy {
    var summary: String {
        switch mode {
        case .automatic: mode.title
        case .fixed, .minimum: "\(mode.title) · \(rpm.formatted()) RPM"
        case .sensor: "\(sensor) · \(lower)–\(upper) °C"
        }
    }
}

extension Schedule {
    var daySummary: String {
        if weekdays.count == 7 { return "Every day" }
        let days = Calendar.autoupdatingCurrent.shortWeekdaySymbols
        return days.indices.filter { weekdays.contains($0 + 1) }.map { days[$0] }.joined(separator: ", ")
    }

    var timeSummary: String {
        let start = DateComponents(hour: startMinute / 60, minute: startMinute % 60)
        let end = DateComponents(hour: endMinute / 60, minute: endMinute % 60)
        let formatter = DateFormatter()
        formatter.timeStyle = .short
        let calendar = Calendar.autoupdatingCurrent
        guard let from = calendar.date(from: start), let to = calendar.date(from: end) else { return "" }
        let suffix = startMinute == endMinute ? " (+24 h)" : (endMinute < startMinute ? " (+1 day)" : "")
        return "\(formatter.string(from: from))–\(formatter.string(from: to))\(suffix)"
    }
}
