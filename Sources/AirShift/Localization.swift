import AirShiftCore
import Foundation

enum L10n {
  private static let bundle =
    Bundle.main.url(forResource: "AirShift_AirShift", withExtension: "bundle")
    .flatMap(Bundle.init(url:)) ?? .module

  static func text(_ key: String.LocalizationValue) -> String {
    String(localized: key, bundle: bundle)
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
    case .smart: "Smart minimum".localized
    case .sensor: "Temperature curve".localized
    }
  }
}
