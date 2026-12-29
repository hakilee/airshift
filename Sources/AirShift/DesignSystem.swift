import AppKit
import SwiftUI

enum AirShiftDesign {
  static let logoPaper = neutral(0xC8, 0x52)
  static let canvas = neutral(0xFF, 0x19)
  static let card = neutral(0xF7, 0x23)
  static let navigation = neutral(0xF1, 0x26)
  static let ink = neutral(0x14, 0xF7)
  static let muted = neutral(0x68, 0xB7)
  static let smart = adaptive(0x36751B, 0xA3D88B)
  static let fixed = adaptive(0x245B9D, 0xA3C7FF)
  static let minimum = adaptive(0x176B68, 0x7AD7CF)
  static let busy = adaptive(0x95500F, 0xF6B775)
  static let alert = adaptive(0xAE342B, 0xFF9A90)

  private static func neutral(_ light: UInt8, _ dark: UInt8) -> Color {
    adaptive(Int(light) * 0x010101, Int(dark) * 0x010101)
  }

  private static func adaptive(_ light: Int, _ dark: Int) -> Color {
    Color(
      nsColor: NSColor(name: nil) { appearance in
        let hex = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
        return NSColor(
          srgbRed: CGFloat(hex >> 16) / 255,
          green: CGFloat((hex >> 8) & 255) / 255,
          blue: CGFloat(hex & 255) / 255,
          alpha: 1
        )
      }
    )
  }

  enum TypeStyle {
    static let title = Font.title.bold()
    static let sheet = Font.title2.bold()
    static let section = Font.title3.weight(.semibold)
    static let rowSymbol = Font.title2
    static let label = Font.body.weight(.medium)
    static let body = Font.body
    static let action = Font.body.weight(.semibold)
    static let note = Font.callout
  }

  enum Space {
    static let caption: CGFloat = 2
    static let tight: CGFloat = 4
    static let related: CGFloat = 8
    static let row: CGFloat = 12
    static let field: CGFloat = 16
    static let section: CGFloat = 24
  }

  enum Layout {
    static let minimumWindow = CGSize(width: 780, height: 550)
    static let defaultWindow = CGSize(width: 960, height: 640)
    static let sheetWidth: CGFloat = 480
    static let inset = Space.section
    static let heading: CGFloat = 46
    static let headerActionHeight: CGFloat = 32
    static let rowActionWidth: CGFloat = 54
    static let rowActionHeight: CGFloat = 24
    static let numberFieldWidth: CGFloat = 76
    static let sensorHeaderHeight: CGFloat = 34
    static let sensorRowHeight: CGFloat = 30
    static let rule: CGFloat = 1
    static let detailGap = Space.caption
    static let cardGap = Space.field
    static let fanCardWidth: CGFloat = 285
    static let cardRadius = Space.field
    static let icon = Space.section
    static let menuIcon: CGFloat = 22
    static let iconGap = Space.row
  }

  enum Sidebar {
    static let brandGap = Space.tight
    static let defaultWidth = 216.0
    static let inset = Space.related
    static let row: CGFloat = 32
    static let listInset: CGFloat = 10
    static let radius: CGFloat = 20

    static func width(_ proposed: CGFloat) -> CGFloat {
      min(256, max(200, proposed))
    }
  }
}
