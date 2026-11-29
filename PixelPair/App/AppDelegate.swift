import UIKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        TextFonts.registerIfNeeded()
        applyNavigationBarFonts()
        return true
    }

    /// Заголовок и кнопка «Назад» в навбаре тем же пиксельным шрифтом, что и экраны.
    /// Фон и цвета остаются системными: у края — прозрачный, при прокрутке — размытие.
    private func applyNavigationBarFonts() {
        let titleFont = TextFonts.uiFont(TextFonts.bold, size: 17, relativeTo: .headline)
        let buttonFont = TextFonts.uiFont(TextFonts.regular, size: 17, relativeTo: .body)
        let buttons = UIBarButtonItemAppearance()
        buttons.normal.titleTextAttributes = [.font: buttonFont]

        func styled(_ appearance: UINavigationBarAppearance) -> UINavigationBarAppearance {
            appearance.titleTextAttributes = [.font: titleFont]
            appearance.buttonAppearance = buttons
            appearance.backButtonAppearance = buttons
            return appearance
        }
        let standard = UINavigationBarAppearance()
        standard.configureWithDefaultBackground()
        let edge = UINavigationBarAppearance()
        edge.configureWithTransparentBackground()

        let bar = UINavigationBar.appearance()
        bar.standardAppearance = styled(standard)
        bar.compactAppearance = styled(standard)
        bar.scrollEdgeAppearance = styled(edge)
    }

    func application(_ application: UIApplication,
                     configurationForConnecting connectingSceneSession: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: "Default", sessionRole: connectingSceneSession.role)
        configuration.delegateClass = SceneDelegate.self
        return configuration
    }
}
