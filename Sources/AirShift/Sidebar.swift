import AppKit
import SwiftUI

struct AirShiftMark: View {
  private static func layer(_ name: String) -> NSImage? {
    let url =
      Bundle.main.url(forResource: name, withExtension: "svg")
      ?? URL(fileURLWithPath: "Design/AirShift.icon/Assets/\(name).svg")
    return NSImage(contentsOf: url)
  }

  private static let paper = layer("Paper")
  private static let ink = layer("Ink")
  static let menuIcon: NSImage = {
    let renderer = ImageRenderer(content: AirShiftMark(menuBar: true))
    renderer.scale = 2
    let icon =
      renderer.nsImage ?? NSImage(systemSymbolName: "fan", accessibilityDescription: nil)
    icon?.isTemplate = true
    return icon ?? NSImage()
  }()

  var menuBar = false

  var body: some View {
    let width = menuBar ? AirShiftDesign.Layout.menuIcon : AirShiftDesign.Layout.icon
    ZStack {
      if let paper = Self.paper, let ink = Self.ink {
        if !menuBar {
          Image(nsImage: paper).renderingMode(.template).resizable()
            .foregroundStyle(AirShiftDesign.logoPaper)
        }
        Image(nsImage: ink)
          .renderingMode(.template)
          .resizable()
          .foregroundStyle(AirShiftDesign.ink)
      } else {
        Image(nsImage: NSApp.applicationIconImage).resizable()
      }
    }
    .frame(width: width * 1254 / 830, height: width * 1254 / 830)
    .frame(width: width, height: width)
    .accessibilityHidden(true)
  }
}

struct SidebarSurface: View {
  var body: some View {
    let shape = RoundedRectangle(cornerRadius: AirShiftDesign.Sidebar.radius, style: .continuous)
    if #available(macOS 26, *) {
      Color.clear.glassEffect(.regular, in: shape)
    } else {
      shape.fill(AirShiftDesign.navigation)
    }
  }
}

struct SidebarSelection: ViewModifier {
  let selected: Bool
  @State private var hovering = false
  @Environment(\.colorSchemeContrast) private var contrast

  func body(content: Content) -> some View {
    content
      .frame(maxWidth: .infinity, minHeight: AirShiftDesign.Sidebar.row, alignment: .leading)
      .contentShape(Rectangle())
      .onHover { hovering = $0 }
      .listRowBackground(background)
  }

  private var background: some View {
    let shape = RoundedRectangle(
      cornerRadius: AirShiftDesign.Sidebar.radius / 2,
      style: .continuous
    )
    return ZStack {
      if #available(macOS 26, *), selected {
        Color.clear.glassEffect(
          .regular.tint(AirShiftDesign.ink.opacity(0.1)).interactive(),
          in: shape
        )
      } else if selected || hovering {
        shape.fill(AirShiftDesign.ink.opacity(selected ? 0.14 : 0.05))
      }
      if selected && contrast == .increased {
        shape.strokeBorder(AirShiftDesign.ink.opacity(0.6), lineWidth: AirShiftDesign.Layout.rule)
      }
    }
    .background {
      if selected { SuppressListHighlight().allowsHitTesting(false) }
    }
    .padding(.horizontal, AirShiftDesign.Sidebar.inset)
    .padding(.vertical, AirShiftDesign.Layout.rule)
    .accessibilityHidden(true)
  }
}

private struct SuppressListHighlight: NSViewRepresentable {
  final class Anchor: NSView {
    override func viewDidMoveToWindow() {
      super.viewDidMoveToWindow()
      guard let list = enclosingScrollView?.documentView as? NSTableView,
        list.selectionHighlightStyle != .none
      else { return }
      list.selectionHighlightStyle = .none
    }
  }

  func makeNSView(context: Context) -> Anchor { Anchor() }
  func updateNSView(_ view: Anchor, context: Context) {}
}
