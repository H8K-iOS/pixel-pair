import UIKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        TextFonts.registerIfNeeded()
        applyNavigationBarFonts()
        return true
    }

    /// Единственное место настройки навбара: заголовок и кнопка «Назад» тем же пиксельным шрифтом
    /// и цветом ink, что и экраны. Фон у края прозрачный, при прокрутке — размытие.
    private func applyNavigationBarFonts() {
        let titleFont = TextFonts.uiFont(TextFonts.bold, size: 17, relativeTo: .headline)
        let buttonFont = TextFonts.uiFont(TextFonts.regular, size: 17, relativeTo: .body)
        let buttons = UIBarButtonItemAppearance()
        let ink = UIColor(Palette.ink)
        buttons.normal.titleTextAttributes = [.font: buttonFont, .foregroundColor: ink]

        func styled(_ appearance: UINavigationBarAppearance) -> UINavigationBarAppearance {
            appearance.titleTextAttributes = [.font: titleFont, .foregroundColor: ink]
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
        bar.tintColor = ink
    }

    func application(_ application: UIApplication,
                     configurationForConnecting connectingSceneSession: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: "Default", sessionRole: connectingSceneSession.role)
        configuration.delegateClass = SceneDelegate.self
        return configuration
    }
}
