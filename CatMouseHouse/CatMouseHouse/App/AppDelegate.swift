import UIKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions:
                        [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        // Fail fast if someone edits BalanceConfig into an unwinnable state
        // — the same check the unit tests enforce (invariant I1).
        assert(BalanceConfig().validateInvariants().isEmpty,
               "BalanceConfig invariants violated: \(BalanceConfig().validateInvariants())")
        return true
    }

    func application(_ application: UIApplication,
                     configurationForConnecting connectingSceneSession: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        UISceneConfiguration(name: "Default Configuration",
                             sessionRole: connectingSceneSession.role)
    }
}
