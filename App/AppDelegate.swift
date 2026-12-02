import UIKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
  var window: UIWindow?

  func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
  ) -> Bool {
    let window = UIWindow(frame: UIScreen.main.bounds)
    let vc = UIViewController()
    vc.view.backgroundColor = .black
    let label = UILabel()
    label.textColor = .white
    label.numberOfLines = 0
    label.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
    label.translatesAutoresizingMaskIntoConstraints = false
    label.text = "Probing AVPlayer…"
    label.tag = 7
    vc.view.addSubview(label)
    NSLayoutConstraint.activate([
      label.leadingAnchor.constraint(equalTo: vc.view.leadingAnchor, constant: 16),
      label.trailingAnchor.constraint(equalTo: vc.view.trailingAnchor, constant: -16),
      label.topAnchor.constraint(equalTo: vc.view.safeAreaLayoutGuide.topAnchor, constant: 16),
    ])
    window.rootViewController = vc
    window.makeKeyAndVisible()
    self.window = window

    Task { @MainActor in
      let report = await Probe.runAll()
      label.text = report
    }
    return true
  }
}
