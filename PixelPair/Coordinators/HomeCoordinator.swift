import UIKit

@MainActor
final class HomeCoordinator: Coordinator {
    var childCoordinators: [Coordinator] = []
    let navigationController: UINavigationController
    var onReset: (() -> Void)?

    private let container: AppContainer

    init(navigationController: UINavigationController, container: AppContainer) {
        self.navigationController = navigationController
        self.container = container
    }

    func start() {
        guard let state = container.petSync.state else {
            onReset?()
            return
        }
        let viewModel = HomeViewModel(state: state,
                                      petSync: container.petSync,
                                      liveActivity: container.liveActivityService)
        viewModel.onOpenSettings = { [weak self] in self?.showSettings() }
        viewModel.onOpenWardrobe = { [weak self] in self?.showWardrobe() }
        viewModel.onOpenFeedGame = { [weak self] in self?.showFeedGame() }
        let repository = container.petRepository
        viewModel.feedsWithoutGames = { repository.feedWithoutGames }
        viewModel.onPairDissolved = { [weak self] in self?.resetAll() }

        let controller = HostingController(rootView: HomeView(viewModel: viewModel), hidesNavigationBar: true)
        navigationController.setViewControllers([controller], animated: true)
    }

    private func showWardrobe() {
        guard !childCoordinators.contains(where: { $0 is WardrobeCoordinator }) else { return }
        let coordinator = WardrobeCoordinator(navigationController: navigationController, container: container)
        coordinator.onFinish = { [weak self, weak coordinator] in
            guard let self, let coordinator else { return }
            self.removeChild(coordinator)
        }
        addChild(coordinator)
        coordinator.start()
    }

    private func showFeedGame() {
        guard !childCoordinators.contains(where: { $0 is FeedCoordinator }) else { return }
        let coordinator = FeedCoordinator(navigationController: navigationController, container: container)
        coordinator.onFinish = { [weak self, weak coordinator] in
            guard let self, let coordinator else { return }
            self.removeChild(coordinator)
        }
        addChild(coordinator)
        coordinator.start()
    }

    private func showSettings() {
        guard let state = container.petSync.state else { return }
        let viewModel = SettingsViewModel(state: state, petSync: container.petSync,
                                          repository: container.petRepository, hasDebugMenu: container.partnerSimulator != nil)
        viewModel.onReset = { [weak self] in self?.leavePairAndReset() }
        viewModel.onOpenDebug = { [weak self] in self?.showDebugMenu() }
        let controller = HostingController(rootView: SettingsView(viewModel: viewModel), title: "Настройки")
        navigationController.pushViewController(controller, animated: true)
    }

    private func showDebugMenu() {
        guard let simulator = container.partnerSimulator else { return }
        let viewModel = DebugMenuViewModel(simulator: simulator, petSync: container.petSync)
        let controller = HostingController(rootView: DebugMenuView(viewModel: viewModel), title: "Отладка")
        navigationController.pushViewController(controller, animated: true)
    }

    private func leavePairAndReset() {
        let pairing = container.pairingService
        Task { [weak self] in
            try? await pairing.leavePair()
            self?.resetAll()
        }
    }

    private func resetAll() {
        let liveActivity = container.liveActivityService
        Task { await liveActivity.endAll() }
        container.petSync.resetLocal()
        onReset?()
    }
}
