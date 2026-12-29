import AirShiftCore
import SwiftUI

struct DashboardView: View {
  enum Page: String, CaseIterable, Identifiable {
    case fans = "Fans"
    case schedules = "Schedules"
    case sensors = "Sensors"
    case settings = "Settings"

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
  @AppStorage("sidebarWidth") private var sidebarWidth = AirShiftDesign.Sidebar.defaultWidth
  @GestureState private var resizeOffset: CGFloat = 0

  private var sidebarEdge: CGFloat { AirShiftDesign.Sidebar.width(sidebarWidth + resizeOffset) }

  var body: some View {
    HStack(spacing: 0) {
      sidebar
      VStack(spacing: 0) {
        PageHeading(title: page.rawValue.localized, subtitle: subtitle) {
          if page == .schedules {
            Button("Add Schedule…".localized, systemImage: "plus") {
              var rule = Schedule()
              rule.name = "New schedule".localized
              edit = .schedule(rule)
            }
            .buttonBorderShape(.capsule)
            .modifier(GlassAction(primary: true))
            .keyboardShortcut("n")
          }
          controlAction
        }
        .padding(.horizontal, AirShiftDesign.Layout.inset)

        ScrollView {
          VStack(alignment: .leading, spacing: AirShiftDesign.Layout.cardGap) {
            if let error = model.error {
              Label(error, systemImage: "exclamationmark.triangle")
                .font(AirShiftDesign.TypeStyle.note)
                .foregroundStyle(AirShiftDesign.alert)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.updatesFrequently)
            }
            switch page {
            case .fans: fans
            case .schedules: schedules
            case .sensors: sensors
            case .settings: settings
            }
          }
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(.top, AirShiftDesign.Layout.cardGap)
          .padding([.horizontal, .bottom], AirShiftDesign.Layout.inset)
        }
        .id(page)
        .scrollBounceBehavior(.basedOnSize)
      }
      .padding(.top, AirShiftDesign.Layout.inset)
      .foregroundStyle(AirShiftDesign.ink)
    }
    .overlay(alignment: .leading) {
      resizeHandle.offset(x: sidebarEdge - AirShiftDesign.Sidebar.inset / 2)
    }
    .ignoresSafeArea(.container, edges: .top)
    .background(AirShiftDesign.canvas)
    .toolbar {
      if #available(macOS 26, *) {
        ToolbarSpacer(.fixed, placement: .navigation)
      } else {
        ToolbarItem(placement: .navigation) {
          Color.clear
            .frame(width: AirShiftDesign.Sidebar.inset, height: AirShiftDesign.Layout.rule)
            .accessibilityHidden(true)
        }
      }
    }
    .toolbarBackground(.hidden, for: .windowToolbar)
    .sheet(item: $edit) { item in
      EditSheet(editor: item, model: model)
    }
  }

  @ViewBuilder private var controlAction: some View {
    if model.authorizing {
      ProgressView()
        .controlSize(.small)
        .accessibilityLabel("Waiting for authorization".localized)
    } else {
      Button(
        model.controlling ? "Pause Control".localized : "Enable Control…".localized,
        systemImage: model.controlling ? "pause" : "power"
      ) {
        if model.controlling { model.pause() } else { model.enable() }
      }
      .buttonBorderShape(.capsule)
      .modifier(GlassAction(primary: page != .schedules && !model.controlling))
      .disabled(!model.controlling && (model.fans.isEmpty || !model.hardwareAvailable))
    }
  }

  private var subtitle: String {
    switch page {
    case .fans: model.controlling ? "Control enabled".localized : "Monitoring only".localized
    case .schedules: "The first matching schedule wins for each fan.".localized
    case .sensors: "Temperature readings from this Mac".localized
    case .settings: "Menu bar and control preferences".localized
    }
  }

  private var sidebar: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack(spacing: AirShiftDesign.Sidebar.brandGap) {
        AirShiftMark()
        Text("AirShift").font(AirShiftDesign.TypeStyle.section)
      }
      .padding(.horizontal, AirShiftDesign.Space.field)
      .frame(height: AirShiftDesign.Layout.heading, alignment: .bottom)
      .padding(.vertical, AirShiftDesign.Space.tight)

      GeometryReader { viewport in
        let occupied =
          AirShiftDesign.Sidebar.row * CGFloat(Page.allCases.count)
          + 2 * AirShiftDesign.Sidebar.listInset
        List(selection: $page) {
          Group {
            ForEach(Page.allCases.filter { $0 != .settings }) { destination in
              link(destination)
            }
            Color.clear
              .frame(height: max(0, viewport.size.height - occupied))
              .selectionDisabled()
              .accessibilityHidden(true)
            link(.settings)
          }
          .listRowInsets(EdgeInsets())
        }
        .listStyle(.sidebar)
        .listItemTint(.monochrome)
        .scrollContentBackground(.hidden)
        .environment(\.defaultMinListRowHeight, AirShiftDesign.Sidebar.row)
        .scrollBounceBehavior(.basedOnSize)
      }
    }
    .frame(width: sidebarEdge - AirShiftDesign.Sidebar.inset)
    .padding(.top, AirShiftDesign.Layout.inset)
    .background { SidebarSurface().padding(.top, AirShiftDesign.Sidebar.inset) }
    .padding([.leading, .bottom], AirShiftDesign.Sidebar.inset)
  }

  private func link(_ destination: Page) -> some View {
    let count =
      switch destination {
      case .fans: model.fans.count
      case .schedules: model.settings.schedules.count
      case .sensors: model.sensors.count
      case .settings: 0
      }
    return Label(destination.rawValue.localized, systemImage: destination.icon)
      .badge(count)
      .lineLimit(1)
      .font(page == destination ? AirShiftDesign.TypeStyle.action : AirShiftDesign.TypeStyle.body)
      .padding(.leading, AirShiftDesign.Space.caption)
      .tag(destination)
      .modifier(SidebarSelection(selected: page == destination))
  }

  private var resizeHandle: some View {
    Color.clear
      .frame(width: AirShiftDesign.Sidebar.inset)
      .contentShape(Rectangle())
      .gesture(
        DragGesture(minimumDistance: 1, coordinateSpace: .global)
          .updating($resizeOffset) { value, offset, _ in offset = value.translation.width }
          .onEnded { value in
            sidebarWidth = AirShiftDesign.Sidebar.width(sidebarWidth + value.translation.width)
          }
      )
      .accessibilityElement()
      .accessibilityLabel("Sidebar width".localized)
      .accessibilityValue("\(Int(sidebarEdge)) pt")
      .accessibilityAdjustableAction { direction in
        let step = AirShiftDesign.Space.related
        sidebarWidth = AirShiftDesign.Sidebar.width(
          sidebarWidth + (direction == .increment ? step : -step)
        )
      }
      .pointerStyle(.columnResize)
  }

  private var fans: some View {
    Group {
      if model.fans.isEmpty {
        ContentUnavailableView(
          model.hardwareAvailable ? "No fans detected".localized : "Fan data unavailable".localized,
          systemImage: "fan",
          description: Text("Available temperature readings are still shown in Sensors.".localized)
        )
      }
      LazyVGrid(
        columns: [
          GridItem(
            .adaptive(minimum: AirShiftDesign.Layout.fanCardWidth),
            spacing: AirShiftDesign.Layout.cardGap,
            alignment: .top
          )
        ],
        alignment: .leading,
        spacing: AirShiftDesign.Layout.cardGap
      ) {
        ForEach(model.fans) { fan in
          let active = model.settings.effective(for: fan.id, at: model.date)
          let defaultPolicy = model.settings.fans[fan.id] ?? Policy()
          VStack(alignment: .leading, spacing: AirShiftDesign.Space.tight) {
            HStack(alignment: .top, spacing: AirShiftDesign.Space.related) {
              RowLabel(symbol: "fan", title: fan.name)
              Text("\(fan.rpm.formatted()) RPM")
                .font(AirShiftDesign.TypeStyle.section.monospacedDigit())
                .fixedSize()
            }
            Text(L10n.text("Default: \(defaultPolicy.summary)"))
              .airNote()
              .padding(.leading, AirShiftDesign.Layout.icon + AirShiftDesign.Layout.iconGap)
            ProgressView(value: Double(fan.rpm), total: Double(max(fan.rpm, fan.maximum)))
              .accessibilityLabel("Fan speed compared to maximum".localized)
            HStack(spacing: AirShiftDesign.Space.related) {
              Text("\(fan.minimum.formatted())–\(fan.maximum.formatted()) RPM")
                .airNote()
                .accessibilityLabel(
                  L10n.text("Hardware range: \(fan.minimum) to \(fan.maximum) RPM")
                )
              Spacer(minLength: 0)
              Button {
                edit = .fan(fan.id, defaultPolicy)
              } label: {
                Text("Edit…".localized)
              }
              .modifier(RowAction())
              .accessibilityLabel(L10n.text("Edit \(fan.name)"))
            }
            if fan.hardwareMode > 0 {
              Label("Manual hardware mode".localized, systemImage: "hand.raised")
                .font(AirShiftDesign.TypeStyle.note)
                .foregroundStyle(AirShiftDesign.muted)
            }
            if let name = active.rule {
              Text(
                model.controlling
                  ? L10n.text("Scheduled: \(name) · \(active.policy.summary)")
                  : L10n.text("Matching schedule: \(name) · \(active.policy.summary)")
              )
              .airNote()
            }
            if let issue = model.results[fan.id] {
              Text(issue).airNote(color: AirShiftDesign.busy)
            }
          }
          .modifier(CardSurface())
        }
      }
    }
  }

  private var schedules: some View {
    Group {
      if model.settings.schedules.isEmpty {
        ContentUnavailableView(
          "No schedules".localized,
          systemImage: "clock",
          description: Text("Add a rule to change a fan policy by weekday and time.".localized)
        )
      }
      if !model.settings.schedules.isEmpty {
        WeeklyTimeline(
          settings: model.settings,
          fanIDs: Array(Set(model.fans.map(\.id) + model.settings.schedules.compactMap(\.fan)))
            .sorted(),
          now: model.date
        ) { edit = .schedule($0) }
      }
      ForEach(Array(model.settings.schedules.enumerated()), id: \.element.id) { index, rule in
        HStack(spacing: AirShiftDesign.Space.row) {
          VStack(alignment: .leading, spacing: AirShiftDesign.Space.tight) {
            RowLabel(
              symbol: "clock",
              title: rule.name,
              detail:
                "\(rule.daySummary) · \(rule.timeSummary) · \(rule.fan.map { L10n.text("Fan \($0 + 1)") } ?? "All fans".localized)"
            )
            Text(rule.policy.summary)
              .font(AirShiftDesign.TypeStyle.note)
              .padding(.leading, AirShiftDesign.Layout.icon + AirShiftDesign.Layout.iconGap)
          }
          ControlGroup {
            Button {
              model.settings.schedules.swapAt(index, index - 1)
            } label: {
              Image(systemName: "chevron.up")
            }
            .disabled(index == 0)
            .help("Move earlier".localized)
            .accessibilityLabel(L10n.text("Move \(rule.name) earlier"))
            Button {
              model.settings.schedules.swapAt(index, index + 1)
            } label: {
              Image(systemName: "chevron.down")
            }
            .disabled(index == model.settings.schedules.count - 1)
            .help("Move later".localized)
            .accessibilityLabel(L10n.text("Move \(rule.name) later"))
          }
          .controlSize(.small)
          .fixedSize()
          Button {
            edit = .schedule(rule)
          } label: {
            Text("Edit…".localized)
          }
          .modifier(RowAction())
          .accessibilityLabel(L10n.text("Edit \(rule.name)"))
          Toggle(
            L10n.text("Enable \(rule.name)"),
            isOn: Binding(
              get: { model.settings.schedules.first { $0.id == rule.id }?.enabled ?? false },
              set: { value in
                if let position = model.settings.schedules.firstIndex(where: { $0.id == rule.id }) {
                  model.settings.schedules[position].enabled = value
                }
              }
            )
          )
          .toggleStyle(.switch)
          .labelsHidden()
        }
        .modifier(CardSurface())
      }
    }
  }

  private var sensors: some View {
    Group {
      if model.sensors.isEmpty {
        ContentUnavailableView("No sensors available".localized, systemImage: "thermometer.medium")
      } else {
        ForEach(Sensor.Component.allCases) { component in
          let readings = model.sensors.filter { $0.component == component }
          if !readings.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
              HStack(spacing: AirShiftDesign.Layout.iconGap) {
                Image(systemName: component.symbol)
                  .font(AirShiftDesign.TypeStyle.rowSymbol)
                  .frame(width: AirShiftDesign.Layout.icon)
                  .foregroundStyle(AirShiftDesign.muted)
                  .accessibilityHidden(true)
                Text(component.rawValue.localized)
                  .airHeading(.h2, font: AirShiftDesign.TypeStyle.section)
              }
              .frame(minHeight: AirShiftDesign.Layout.sensorHeaderHeight)

              ForEach(readings) { sensor in
                HStack(spacing: AirShiftDesign.Space.related) {
                  if let location = sensor.location {
                    Text(location).font(AirShiftDesign.TypeStyle.label)
                  }
                  Text(sensor.id).font(.system(.callout, design: .monospaced))
                    .foregroundStyle(AirShiftDesign.muted)
                  Spacer(minLength: 0)
                  Text(sensor.degrees, format: .number.precision(.fractionLength(1)))
                    .monospacedDigit()
                  Text("°C").foregroundStyle(AirShiftDesign.muted)
                }
                .frame(minHeight: AirShiftDesign.Layout.sensorRowHeight)
                .padding(.leading, AirShiftDesign.Layout.icon + AirShiftDesign.Layout.iconGap)
                .overlay(alignment: .topLeading) {
                  if sensor.id != readings.first?.id {
                    Divider()
                  }
                }
                .accessibilityElement(children: .combine)
              }
            }
            .modifier(CardSurface())
          }
        }
      }
    }
  }

  private var settings: some View {
    VStack(alignment: .leading, spacing: AirShiftDesign.Space.row) {
      Toggle("Show highest RPM in the menu bar".localized, isOn: $model.settings.showRPM)
      Divider()
      Text(
        "AirShift starts in monitoring mode. Schedules apply while the app is open and control is enabled; pausing or quitting releases AirShift’s overrides."
          .localized
      )
      .font(AirShiftDesign.TypeStyle.note).foregroundStyle(AirShiftDesign.muted)
    }
    .modifier(CardSurface())
  }
}

extension Policy {
  var summary: String {
    switch mode {
    case .automatic: mode.title
    case .fixed, .minimum: "\(mode.title) · \(rpm.formatted()) RPM"
    case .smart: "\(mode.title) · \(rpm.formatted()) RPM · MAX \(upper) °C"
    case .sensor: "\(sensor) · \(lower)–\(upper) °C"
    }
  }
}

extension Schedule {
  var daySummary: String {
    if weekdays.count == 7 { return "Every day".localized }
    let days = Calendar.autoupdatingCurrent.shortWeekdaySymbols
    return days.indices.filter { weekdays.contains($0 + 1) }.map { days[$0] }
      .joined(separator: ", ")
  }

  var timeSummary: String {
    let start = DateComponents(hour: startMinute / 60, minute: startMinute % 60)
    let end = DateComponents(hour: endMinute / 60, minute: endMinute % 60)
    let formatter = DateFormatter()
    formatter.timeStyle = .short
    let calendar = Calendar.autoupdatingCurrent
    guard let from = calendar.date(from: start), let to = calendar.date(from: end) else {
      return ""
    }
    let suffix =
      startMinute == endMinute
      ? " (+24 h)".localized : (endMinute < startMinute ? " (+1 day)".localized : "")
    return "\(formatter.string(from: from))–\(formatter.string(from: to))\(suffix)"
  }
}
