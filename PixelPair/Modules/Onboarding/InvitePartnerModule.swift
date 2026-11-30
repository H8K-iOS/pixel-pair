import SwiftUI
import UIKit

/// Пригласивший: имя → пара создаётся на сервере → код и ссылка для партнёра.
@MainActor
final class InvitePartnerViewModel: ObservableObject {
    enum State: Equatable {
        case editing
        case loading
        case created(code: String)
        case failed(String)
    }

    @Published var myName: String = ""
    @Published private(set) var state: State = .editing
    /// Код только что скопирован: подпись под ним на пару секунд меняется.
    @Published private(set) var didCopy = false

    let petName: String
    let species: PetSpecies

    /// Пара создана: координатор передаёт её в синхронизацию.
    var onCreated: ((PairState) -> Void)?
    /// Пользователь отправил приглашение и идёт на главный экран.
    var onFinish: (() -> Void)?

    private let service: PairingService

    init(service: PairingService, species: PetSpecies, petName: String) {
        self.service = service
        self.species = species
        self.petName = petName
    }

    var canCreate: Bool { !myName.trimmed.isEmpty && state != .loading }

    var code: String? {
        if case .created(let code) = state { return code }
        return nil
    }

    var shareText: String {
        PairInvite(code: code ?? "", pairId: "").shareText(petName: petName)
    }

    func createTapped() {
        Task { await create() }
    }

    func create() async {
        state = .loading
        do {
            let pair = try await service.createPair(petName: petName, species: species, myName: myName.trimmed)
            state = .created(code: pair.inviteCode ?? "")
            onCreated?(pair)
        } catch {
            state = .failed((error as? LocalizedError)?.errorDescription ?? PairingError.unknown.errorDescription ?? "")
        }
    }

    func finishTapped() {
        onFinish?()
    }

    func copyCode() {
        guard let code else { return }
        UIPasteboard.general.string = code
        didCopy = true
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            self?.didCopy = false
        }
    }
}

/// Экраны А3 «Как тебя зовут?» и А4 «Позови партнёра» (лукбук). Один экран с двумя состояниями:
/// пока пары нет — имя, после создания — код и приглашение.
struct InvitePartnerView: View {
    @ObservedObject var viewModel: InvitePartnerViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                if let code = viewModel.code {
                    invite(code: code)
                } else {
                    nameStep
                }

                if case .failed(let message) = viewModel.state {
                    Text(message)
                        .font(Typo.caption)
                        .foregroundStyle(Palette.heart)
                }
            }
            .padding(Space.l)
            .animation(.snappy, value: viewModel.code)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: Space.s) {
                if viewModel.code != nil {
                    ShareLink(item: viewModel.shareText) {
                        Text("Отправить приглашение")
                    }
                    .buttonStyle(PixelButtonStyle())
                    Button("Дальше") { viewModel.finishTapped() }
                        .buttonStyle(PixelButtonStyle(kind: .secondary))
                } else {
                    Button {
                        viewModel.createTapped()
                    } label: {
                        if viewModel.state == .loading {
                            ProgressView().tint(.white)
                        } else {
                            Text("Дальше")
                        }
                    }
                    .buttonStyle(PixelButtonStyle())
                    .disabled(!viewModel.canCreate)
                }
            }
            .padding(Space.l)
            .background(Palette.paper)
        }
        .font(Typo.body)
        .foregroundStyle(Palette.ink)
        .background(Palette.paper.ignoresSafeArea())
    }

    private var nameStep: some View {
        VStack(alignment: .leading, spacing: Space.l) {
            VStack(alignment: .leading, spacing: Space.s) {
                Text("Как тебя зовут?")
                    .font(Typo.display(30))
                Text("Так тебя увидит партнёр.")
                    .font(Typo.body)
                    .foregroundStyle(Palette.muted)
            }
            TextField("Имя", text: $viewModel.myName)
                .textContentType(.givenName)
                .font(Typo.bodyBold)
                .submitLabel(.done)
                .onSubmit { if viewModel.canCreate { viewModel.createTapped() } }
                .ppCard()
        }
    }

    private func invite(code: String) -> some View {
        VStack(alignment: .leading, spacing: Space.l) {
            VStack(alignment: .leading, spacing: Space.s) {
                Text("Позови партнёра")
                    .font(Typo.display(30))
                Text("\(viewModel.petName) будет ходить в гости между вами.")
                    .font(Typo.body)
                    .foregroundStyle(Palette.muted)
            }
            AnimatedPetView(species: viewModel.species, mood: .missing)
                .frame(width: 96, height: 96)
                .frame(maxWidth: .infinity)
            Button(action: viewModel.copyCode) {
                VStack(spacing: Space.xs) {
                    Text("Код пары")
                        .font(Typo.caption)
                        .foregroundStyle(Palette.muted)
                    Text(code)
                        .font(Typo.code)
                        .kerning(6)
                        .foregroundStyle(Palette.ink)
                    Text(viewModel.didCopy ? "Скопировано" : "Нажми, чтобы скопировать")
                        .font(Typo.caption)
                        .foregroundStyle(viewModel.didCopy ? Palette.mint : Palette.muted)
                        .contentTransition(.opacity)
                }
                .frame(maxWidth: .infinity)
                .ppCard()
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Код пары \(code.map(String.init).joined(separator: " ")). Скопировать")
            .sensoryFeedback(.success, trigger: viewModel.didCopy) { _, copied in copied }
        }
    }
}
