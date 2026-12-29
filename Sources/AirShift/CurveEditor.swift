import AirShiftCore
import SwiftUI

struct CurveEditor: View {
  @Binding var policy: Policy
  let minimum: Int
  let maximum: Int
  let temperature: Double?
  @State private var selected = 0
  @State private var dragging: Int?

  private var points: [CurvePoint] { policy.curve(minimum: minimum, maximum: maximum) }
  private var last: Int { points.count - 1 }
  private var tint: Color { policy.mode == .smart ? AirShiftDesign.smart : AirShiftDesign.fixed }

  private func update(_ index: Int, degrees: Int, speed: Int) {
    guard points.indices.contains(index) else { return }
    if index == 0 {
      policy.lower = degrees
      if policy.mode == .smart {
        policy.rpm = speed
      } else {
        policy.startRPM = speed == minimum ? nil : speed
      }
    } else if index == last {
      policy.upper = degrees
    } else {
      policy.points?[index - 1] = CurvePoint(degrees, speed)
    }
  }

  private func position(_ point: CurvePoint, size: CGSize) -> CGPoint {
    let x = min(105, max(0, point.temperature))
    let y = min(maximum, max(minimum, point.rpm))
    return CGPoint(
      x: size.width * Double(x) / 105,
      y: size.height * Double(maximum - y) / Double(maximum - minimum)
    )
  }

  private func move(_ location: CGPoint, size: CGSize) {
    guard size.width > 0, size.height > 0 else { return }
    let x = Int((location.x / size.width * 105).rounded())
    let y =
      Int(((Double(maximum) - location.y / size.height * Double(maximum - minimum)) / 50).rounded())
      * 50
    if dragging == nil {
      let hits = points.indices.filter { index in
        let p = position(points[index], size: size)
        return hypot(p.x - location.x, p.y - location.y) <= 11
      }
      if let hit = hits.first {
        selected = hit
        dragging = hit
        return
      } else if let index = points.indices.first(where: { points[$0].temperature > x }),
        index > 0, x > points[index - 1].temperature
      {
        var middle = policy.points ?? []
        middle.insert(CurvePoint(x, y), at: index - 1)
        policy.points = middle
        selected = index
      } else {
        return
      }
      dragging = selected
    }
    guard let index = dragging, points.indices.contains(index) else { return }
    let low = index == 0 ? 0 : points[index - 1].temperature + 1
    let high = index == last ? 105 : points[index + 1].temperature - 1
    let floor = index == 0 ? minimum : points[index - 1].rpm
    let ceiling = index == last ? maximum : points[index + 1].rpm
    update(index, degrees: min(high, max(low, x)), speed: min(ceiling, max(floor, y)))
  }

  private var graph: some View {
    GeometryReader { geometry in
      let size = geometry.size
      ZStack(alignment: .topLeading) {
        Path { path in
          for tick in 0...4 {
            let y = size.height * CGFloat(tick) / 4
            path.move(to: CGPoint(x: 0, y: y))
            path.addLine(to: CGPoint(x: size.width, y: y))
          }
        }
        .stroke(AirShiftDesign.muted.opacity(0.22), lineWidth: 1)
        if let temperature, temperature.isFinite, (0...105).contains(temperature) {
          Rectangle().fill(AirShiftDesign.busy.opacity(0.7))
            .frame(width: 1).offset(x: size.width * temperature / 105)
        }
        Path { path in
          let first = position(points[0], size: size)
          path.move(
            to: CGPoint(
              x: policy.mode == .sensor && policy.automaticBelow == true ? first.x : 0,
              y: first.y
            )
          )
          for point in points { path.addLine(to: position(point, size: size)) }
          path.addLine(to: CGPoint(x: size.width, y: 0))
        }
        .stroke(tint, style: StrokeStyle(lineWidth: 2.5, lineJoin: .round))
        ForEach(points.indices, id: \.self) { index in
          Circle().fill(selected == index ? tint : AirShiftDesign.card)
            .overlay(Circle().stroke(tint, lineWidth: 2))
            .frame(width: 10, height: 10)
            .position(position(points[index], size: size))
        }
      }
      .contentShape(Rectangle())
      .gesture(
        DragGesture(minimumDistance: 0)
          .onChanged { event in
            move(event.location, size: size)
          }
          .onEnded { _ in dragging = nil }
      )
    }
    .frame(height: 124)
    .padding(.horizontal, 6)
    .padding(.vertical, 8)
  }

  var body: some View {
    VStack(alignment: .leading, spacing: AirShiftDesign.Space.related) {
      HStack {
        Text("Temperature curve".localized).font(AirShiftDesign.TypeStyle.label)
        Spacer()
        if let temperature {
          Text(temperature, format: .number.precision(.fractionLength(1)))
            .foregroundStyle(AirShiftDesign.busy)
          Text("°C")
        }
        Text("MAX · \(maximum.formatted()) RPM").foregroundStyle(AirShiftDesign.muted)
      }
      graph
      HStack {
        Text("0 °C")
        Spacer()
        Text("Click to add a point. Drag to adjust.".localized)
        Spacer()
        Text("105 °C")
      }
      .font(.caption).foregroundStyle(AirShiftDesign.muted)
      HStack {
        Picker("Point".localized, selection: $selected) {
          ForEach(points.indices, id: \.self) { index in
            Text("\(points[index].temperature) °C").tag(index)
          }
        }
        .labelsHidden().fixedSize()
        let index = min(selected, last)
        TextField(
          "Temperature".localized,
          value: Binding(
            get: { points[min(index, last)].temperature },
            set: {
              update(index, degrees: min(105, max(0, $0)), speed: points[min(index, last)].rpm)
            }
          ),
          format: .number.grouping(.never)
        )
        .frame(width: 48)
        Text("°C")
        if index == last {
          Text("MAX").bold()
        } else {
          TextField(
            "Speed (RPM)".localized,
            value: Binding(
              get: { points[min(index, last)].rpm },
              set: { update(index, degrees: points[min(index, last)].temperature, speed: $0) }
            ),
            format: .number.grouping(.never)
          )
          .frame(width: 72)
          Text("RPM")
        }
        Spacer()
        Button {
          selected = 0
          policy.points?.remove(at: index - 1)
        } label: {
          Image(systemName: "minus.circle")
        }
        .help("Remove point".localized).disabled(index == 0 || index == last)
        Button("Reset".localized) {
          selected = 0
          policy.points = nil
          policy.startRPM = nil
          policy.lower = 55
          policy.upper = 80
          policy.rpm = min(maximum, max(minimum, 2500))
          policy.automaticBelow = nil
        }
      }
      .textFieldStyle(.roundedBorder)
      if policy.mode == .sensor {
        Toggle(
          "Automatic below the first point".localized,
          isOn: Binding(
            get: { policy.automaticBelow == true },
            set: { policy.automaticBelow = $0 }
          )
        )
      }
      Text(
        "Each fan reaches its own maximum at the last point. Speed drops after 2 °C of cooling."
          .localized
      )
      .airNote()
    }
    .modifier(CardSurface())
  }
}
