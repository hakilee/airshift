import SwiftUI

struct PageHeading<Actions: View>: View {
  let title: String
  let subtitle: String
  @ViewBuilder let actions: Actions

  var body: some View {
    let heading = VStack(alignment: .leading, spacing: AirShiftDesign.Space.tight) {
      Text(title).airHeading(.h1, font: AirShiftDesign.TypeStyle.title)
      Text(subtitle)
        .font(AirShiftDesign.TypeStyle.note)
        .monospacedDigit()
        .foregroundStyle(AirShiftDesign.muted)
        .fixedSize(horizontal: false, vertical: true)
    }
    let controls = HStack(spacing: AirShiftDesign.Space.related) { actions }.fixedSize()
    ViewThatFits(in: .horizontal) {
      HStack(spacing: AirShiftDesign.Space.field) {
        heading.frame(maxWidth: .infinity, alignment: .leading)
        controls
      }
      VStack(alignment: .leading, spacing: AirShiftDesign.Space.related) {
        heading
        controls
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .frame(minHeight: AirShiftDesign.Layout.heading)
    .navigationTitle(title)
    .navigationSubtitle(subtitle)
  }
}

struct GlassAction: ViewModifier {
  var primary = false

  func body(content: Content) -> some View {
    if #available(macOS 26, *) {
      content.buttonStyle(CapsuleAction(primary: primary))
    } else if primary {
      content.buttonStyle(.borderedProminent).tint(AirShiftDesign.ink).controlSize(.large)
    } else {
      content.buttonStyle(.bordered).controlSize(.large)
    }
  }

  @available(macOS 26, *)
  private struct CapsuleAction: ButtonStyle {
    let primary: Bool
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
      configuration.label
        .font(AirShiftDesign.TypeStyle.label)
        .padding(.horizontal, AirShiftDesign.Space.row)
        .frame(minHeight: AirShiftDesign.Layout.headerActionHeight)
        .contentShape(.capsule)
        .opacity(isEnabled ? 1 : 0.45)
        .glassEffect(
          (primary ? Glass.regular.tint(AirShiftDesign.ink.opacity(0.13)) : .regular)
            .interactive(isEnabled),
          in: .capsule
        )
    }
  }
}

struct RowAction: ViewModifier {
  @State private var hovering = false

  func body(content: Content) -> some View {
    content.buttonStyle(ActionStyle(hovering: hovering))
      .onHover { hovering = $0 }
  }

  private struct ActionStyle: ButtonStyle {
    let hovering: Bool

    func makeBody(configuration: Configuration) -> some View {
      configuration.label
        .font(AirShiftDesign.TypeStyle.action)
        .lineLimit(1)
        .underline(hovering && !configuration.isPressed)
        .padding(.horizontal, AirShiftDesign.Space.related)
        .frame(
          minWidth: AirShiftDesign.Layout.rowActionWidth,
          minHeight: AirShiftDesign.Layout.rowActionHeight
        )
        .opacity(configuration.isPressed ? 0.65 : 1)
        .contentShape(Rectangle())
    }
  }
}

struct CardSurface: ViewModifier {
  @Environment(\.colorSchemeContrast) private var contrast

  func body(content: Content) -> some View {
    let shape = RoundedRectangle(cornerRadius: AirShiftDesign.Layout.cardRadius, style: .continuous)
    content
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.horizontal, AirShiftDesign.Space.field)
      .padding(.vertical, AirShiftDesign.Space.related)
      .background(AirShiftDesign.card, in: shape)
      .overlay {
        shape.strokeBorder(
          AirShiftDesign.ink.opacity(contrast == .increased ? 0.3 : 0.05),
          lineWidth: AirShiftDesign.Layout.rule
        )
        .allowsHitTesting(false)
      }
  }
}

struct RowLabel: View {
  let symbol: String
  let title: String
  var detail: String?

  var body: some View {
    HStack(spacing: AirShiftDesign.Layout.iconGap) {
      Image(systemName: symbol)
        .font(AirShiftDesign.TypeStyle.rowSymbol)
        .frame(width: AirShiftDesign.Layout.icon)
        .foregroundStyle(AirShiftDesign.muted)
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: AirShiftDesign.Layout.detailGap) {
        Text(title)
          .font(AirShiftDesign.TypeStyle.label)
          .minimumScaleFactor(0.95)
          .lineLimit(1)
        if let detail {
          Text(detail).airNote().lineLimit(2)
        }
      }
      .truncationMode(.middle)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

extension Text {
  func airHeading(_ level: AccessibilityHeadingLevel, font: Font) -> some View {
    self
      .font(font)
      .accessibilityHeading(level)
      .accessibilityAddTraits(.isHeader)
  }

  func airNote(color: Color = AirShiftDesign.muted) -> some View {
    self
      .font(AirShiftDesign.TypeStyle.note)
      .foregroundStyle(color)
      .lineSpacing(AirShiftDesign.Layout.detailGap)
      .fixedSize(horizontal: false, vertical: true)
  }
}
