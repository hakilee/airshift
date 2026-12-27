import AirShiftCore
import Foundation

enum L10n {
  static func text(_ key: String.LocalizationValue) -> String {
    String(localized: key, bundle: .module)
  }
}

extension String {
  var localized: String { L10n.text(String.LocalizationValue(self)) }
}

extension Mode {
  var title: String {
    switch self {
    case .automatic: "Automatic".localized
    case .minimum: "Minimum RPM".localized
    case .fixed: "Fixed RPM".localized
    case .sensor: "Temperature curve".localized
    }
  }
}
