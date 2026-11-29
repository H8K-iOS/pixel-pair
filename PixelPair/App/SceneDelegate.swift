import UIKit

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    private var appCoordinator: AppCoordinator?

    func scene(_ scene: UIScene,
               willConnectTo session: UISceneSession,
               options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = scene as? UIWindowScene else { return }

        Appearance.apply()

        let navigationController = UINavigationController()
        let window = UIWindow(windowScene: windowScene)
        window.rootViewController = navigationController

        let coordinator = AppCoordinator(navigationController: navigationController, container: AppContainer())
        coordinator.start()

        window.makeKeyAndVisible()
        self.window = window
        self.appCoordinator = coordinator
    }

    func sceneDidBecomeActive(_ scene: UIScene) {
        appCoordinator?.sceneDidBecomeActive()
    }
}

private enum Appearance {
    static func apply() {
        let appearance = UINavigationBarAppearance()
        appearance.configureWithTransparentBackground()
        appearance.titleTextAttributes = [.foregroundColor: UIColor(Palette.ink)]
        UINavigationBar.appearance().standardAppearance = appearance
        UINavigationBar.appearance().scrollEdgeAppearance = appearance
        UINavigationBar.appearance().tintColor = UIColor(Palette.ink)
    }
}
