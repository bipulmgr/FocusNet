import ManagedSettings
import ManagedSettingsUI
import UIKit

/// What the user sees when opening a shielded app during a session.
class ShieldConfigurationExtension: ShieldConfigurationDataSource {
  private func config(_ name: String?) -> ShieldConfiguration {
    ShieldConfiguration(
      backgroundBlurStyle: .systemUltraThinMaterialDark,
      backgroundColor: UIColor(red: 0.26, green: 0.22, blue: 0.79, alpha: 1), // #4338CA
      icon: UIImage(systemName: "circle.circle"),
      title: ShieldConfiguration.Label(text: "Paused by FocusNet", color: .white),
      subtitle: ShieldConfiguration.Label(
        text: "\(name ?? "This app") is shielded until your focus session ends. End it any time in FocusNet.",
        color: UIColor.white.withAlphaComponent(0.85)),
      primaryButtonLabel: ShieldConfiguration.Label(text: "Back to focus", color: UIColor(red: 0.26, green: 0.22, blue: 0.79, alpha: 1)),
      primaryButtonBackgroundColor: .white
    )
  }

  override func configuration(shielding application: Application) -> ShieldConfiguration {
    config(application.localizedDisplayName)
  }

  override func configuration(shielding application: Application, in category: ActivityCategory) -> ShieldConfiguration {
    config(application.localizedDisplayName)
  }

  override func configuration(shielding webDomain: WebDomain) -> ShieldConfiguration {
    config(webDomain.domain)
  }

  override func configuration(shielding webDomain: WebDomain, in category: ActivityCategory) -> ShieldConfiguration {
    config(webDomain.domain)
  }
}
