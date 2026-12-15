import UIKit

/// Игра кормления (D22): модальный экран поверх главного. Выбирает игру с чередованием:
/// случайная из готовых, но не та же, что в прошлый раз на этом телефоне.
@MainActor
final class FeedCoordinator: Coordinator {
    var childCoordinators: [Coordinator] = []
    let navigationController: UINavigationController
    /// Экран закрыт.
    var onFinish: (() -> Void)?

    private let container: AppContainer

    init(navigationController: UINavigationController, container: AppContainer) {
        self.navigationController = navigationController
        self.container = container
    }

    func start() {
        let repository = container.petRepository
        guard let state = container.petSync.state,
              let game = FeedGamePicker.next(after: repository.lastFeedGame) else {
            onFinish?()
            return
        }
        repository.lastFeedGame = game
        let viewModel = FeedGameViewModel(game: game, state: state, petSync: container.petSync)
        viewModel.onFinish = { [weak self] in self?.close() }
        let controller = HostingController(rootView: FeedGameView(viewModel: viewModel), hidesNavigationBar: true)
        controller.modalPresentationStyle = .fullScreen
        controller.isModalInPresentation = true
        navigationController.present(controller, animated: true)
    }

    private func close() {
        navigationController.dismiss(animated: true) { [weak self] in self?.onFinish?() }
    }
}
