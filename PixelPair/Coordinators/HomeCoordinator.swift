import UIKit

@MainActor
final class HomeCoordinator: Coordinator {
    var childCoordinators: [Coordinator] = []
    let navigationController: UINavigationController
    var onReset: (() -> Void)?

    private let container: AppContainer
    private weak var homeViewModel: HomeViewModel?

    init(navigationController: UINavigationController, container: AppContainer) {
        self.navigationController = navigationController
        self.container = container
    }

    func start() {
        let repository = container.petRepository
        guard let pet = repository.loadPet(), let couple = repository.loadCouple() else {
            onReset?()
            return
        }
        let viewModel = HomeViewModel(pet: pet,
                                      couple: couple,
                                      repository: repository,
                                      liveActivity: container.liveActivityService)
        viewModel.onOpenSettings = { [weak self] in self?.showSettings() }
        homeViewModel = viewModel

        let controller = HostingController(rootView: HomeView(viewModel: viewModel), hidesNavigationBar: true)
        navigationController.setViewControllers([controller], animated: true)
    }

    func refresh() {
        homeViewModel?.refresh()
    }

    private func showSettings() {
        guard let pet = container.petRepository.loadPet(),
              let couple = container.petRepository.loadCouple() else { return }
        let viewModel = SettingsViewModel(pet: pet, couple: couple)
        viewModel.onReset = { [weak self] in self?.resetAll() }
        let controller = HostingController(rootView: SettingsView(viewModel: viewModel), title: "Настройки")
        navigationController.pushViewController(controller, animated: true)
    }

    private func resetAll() {
        let liveActivity = container.liveActivityService
        Task { await liveActivity.stop() }
        container.petRepository.reset()
        onReset?()
    }
}
