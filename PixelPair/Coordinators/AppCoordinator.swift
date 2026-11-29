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
        let repository = container.petRepository
        if repository.loadPet() != nil, repository.loadCouple() != nil {
            showHome()
        } else {
            showOnboarding()
        }
    }

    func sceneDidBecomeActive() {
        childCoordinators
            .compactMap { $0 as? HomeCoordinator }
            .forEach { $0.refresh() }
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
