import UIKit

/// Онбординг по схеме «приглашает и присоединяется» (решение D9, docs/onboarding.md):
/// - пригласивший: приветствие → выбор питомца → имя и приглашение;
/// - приглашённый: приветствие → «У меня есть код» → имя и код.
@MainActor
final class OnboardingCoordinator: Coordinator {
    var childCoordinators: [Coordinator] = []
    let navigationController: UINavigationController
    var onFinish: (() -> Void)?

    private let container: AppContainer

    init(navigationController: UINavigationController, container: AppContainer) {
        self.navigationController = navigationController
        self.container = container
    }

    func start() {
        let viewModel = WelcomeViewModel()
        viewModel.onContinue = { [weak self] in self?.showChoosePet() }
        viewModel.onHaveCode = { [weak self] in self?.showJoin(code: nil) }
        let controller = HostingController(rootView: WelcomeView(viewModel: viewModel), hidesNavigationBar: true)
        navigationController.setViewControllers([controller], animated: true)
    }

    /// Вход по ссылке-приглашению (этап 5): сразу экран присоединения с заполненным кодом.
    func showJoin(code: String?) {
        let viewModel = JoinPairViewModel(service: container.pairingService, code: code ?? "")
        viewModel.onJoined = { [weak self] state in self?.finish(with: state) }
        let controller = HostingController(rootView: JoinPairView(viewModel: viewModel))
        navigationController.pushViewController(controller, animated: true)
    }

    private func showChoosePet() {
        let viewModel = ChoosePetViewModel()
        viewModel.onContinue = { [weak self] species, name in
            self?.showInvite(species: species, petName: name)
        }
        let controller = HostingController(rootView: ChoosePetView(viewModel: viewModel))
        navigationController.pushViewController(controller, animated: true)
    }

    private func showInvite(species: PetSpecies, petName: String) {
        let viewModel = InvitePartnerViewModel(service: container.pairingService, species: species, petName: petName)
        viewModel.onCreated = { [weak self] state in self?.container.petSync.activate(with: state) }
        viewModel.onFinish = { [weak self] in self?.onFinish?() }
        let controller = HostingController(rootView: InvitePartnerView(viewModel: viewModel))
        navigationController.pushViewController(controller, animated: true)
    }

    private func finish(with state: PairState) {
        container.petSync.activate(with: state)
        onFinish?()
    }
}
