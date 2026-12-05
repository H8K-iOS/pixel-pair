import UIKit

/// Гардероб — отдельный экран (D18), push из `HomeCoordinator`.
@MainActor
final class WardrobeCoordinator: Coordinator {
    var childCoordinators: [Coordinator] = []
    let navigationController: UINavigationController
    /// Экран закрыт, изменения отправлены.
    var onFinish: (() -> Void)?

    private let container: AppContainer

    init(navigationController: UINavigationController, container: AppContainer) {
        self.navigationController = navigationController
        self.container = container
    }

    func start() {
        guard let state = container.petSync.state else {
            onFinish?()
            return
        }
        let viewModel = WardrobeViewModel(state: state, petSync: container.petSync)
        viewModel.onFinish = { [weak self] in self?.onFinish?() }
        let controller = HostingController(rootView: WardrobeView(viewModel: viewModel), title: "Гардероб")
        navigationController.pushViewController(controller, animated: true)
    }
}
