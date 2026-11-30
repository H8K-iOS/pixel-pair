import UIKit

/// Корневой координатор: решает, показать онбординг или домашний экран.
@MainActor
final class AppCoordinator: Coordinator {
    var childCoordinators: [Coordinator] = []
    let navigationController: UINavigationController
    private let container: AppContainer

    init(navigationController: UINavigationController, container: AppContainer) {
        self.navigationController = navigationController
        self.container = container
    }

    func start() {
        container.startServices()
        if container.petSync.state != nil {
            showHome()
        } else {
            showOnboarding()
            restorePairIfPossible()
        }
    }

    /// Переустановка с живой сессией Firebase: пара есть на сервере, но не в кэше.
    /// Переходим на главный, только если человек ещё не начал онбординг.
    private func restorePairIfPossible() {
        let petSync = container.petSync
        Task { [weak self] in
            guard await petSync.restore(), let self else { return }
            let onboarding = self.childCoordinators.compactMap { $0 as? OnboardingCoordinator }.first
            if onboarding?.isAtStart ?? true { self.showHome() }
        }
    }

    func sceneDidBecomeActive() {
        container.petSync.refresh()
    }

    private func showOnboarding() {
        childCoordinators.removeAll()
        let coordinator = OnboardingCoordinator(navigationController: navigationController, container: container)
        coordinator.onFinish = { [weak self, weak coordinator] in
            guard let self, let coordinator else { return }
            self.removeChild(coordinator)
            self.showHome()
        }
        addChild(coordinator)
        coordinator.start()
    }

    private func showHome() {
        childCoordinators.removeAll()
        let coordinator = HomeCoordinator(navigationController: navigationController, container: container)
        coordinator.onReset = { [weak self] in
            self?.showOnboarding()
        }
        addChild(coordinator)
        coordinator.start()
    }
}
