import UIKit

/// Приветствие → выбор питомца → соединение с партнёром.
@MainActor
final class OnboardingCoordinator: Coordinator {
    var childCoordinators: [Coordinator] = []
    let navigationController: UINavigationController
    var onFinish: (() -> Void)?

    private let container: AppContainer
    private var draft = Draft()

    private struct Draft {
        var species: PetSpecies = .cat
        var name: String = PetSpecies.cat.suggestedName
    }

    init(navigationController: UINavigationController, container: AppContainer) {
        self.navigationController = navigationController
        self.container = container
    }

    func start() {
        let viewModel = WelcomeViewModel()
        viewModel.onContinue = { [weak self] in self?.showChoosePet() }
        let controller = HostingController(rootView: WelcomeView(viewModel: viewModel), hidesNavigationBar: true)
        navigationController.setViewControllers([controller], animated: true)
    }

    private func showChoosePet() {
        let viewModel = ChoosePetViewModel()
        viewModel.onContinue = { [weak self] species, name in
            self?.draft = Draft(species: species, name: name)
            self?.showPairing()
        }
        let controller = HostingController(rootView: ChoosePetView(viewModel: viewModel))
        navigationController.pushViewController(controller, animated: true)
    }

    private func showPairing() {
        let viewModel = PairingViewModel(service: container.pairingService)
        viewModel.onPaired = { [weak self] couple in self?.finish(with: couple) }
        let controller = HostingController(rootView: PairingView(viewModel: viewModel))
        navigationController.pushViewController(controller, animated: true)
    }

    private func finish(with couple: Couple) {
        let pet = Pet(name: draft.name, species: draft.species)
        container.petRepository.save(pet)
        container.petRepository.save(couple)
        onFinish?()
    }
}
