import SwiftUI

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
}

struct InvitePartnerView: View {
    @ObservedObject var viewModel: InvitePartnerViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                VStack(alignment: .leading, spacing: Space.s) {
                    Text("Позови партнёра")
                        .font(Typo.display(30))
                    Text("\(viewModel.petName) будет ходить в гости между вами.")
                        .font(Typo.body)
                        .foregroundStyle(Palette.muted)
                }

                VStack(alignment: .leading, spacing: Space.s) {
                    Text("Как тебя зовут")
                        .font(Typo.caption)
                        .foregroundStyle(Palette.muted)
                    TextField("Имя", text: $viewModel.myName)
                        .textContentType(.givenName)
                        .font(Typo.bodyBold)
                        .disabled(viewModel.code != nil)
                        .ppCard()
                }

                if let code = viewModel.code {
                    VStack(alignment: .leading, spacing: Space.s) {
                        Text("Код пары")
                            .font(Typo.caption)
                            .foregroundStyle(Palette.muted)
                        HStack {
                            Text(code)
                                .font(Typo.code)
                                .kerning(4)
                                .textSelection(.enabled)
                            Spacer()
                            ShareLink(item: viewModel.shareText) {
                                Image(systemName: "square.and.arrow.up")
                                    .font(.title3.weight(.semibold))
                            }
                            .accessibilityLabel("Отправить приглашение")
                        }
                        .ppCard()
                    }
                }

                if case .failed(let message) = viewModel.state {
                    Text(message)
                        .font(Typo.caption)
                        .foregroundStyle(Palette.heart)
                }
            }
            .padding(Space.l)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) {
            Group {
                if viewModel.code != nil {
                    Button("Дальше") { viewModel.finishTapped() }
                } else {
                    Button {
                        viewModel.createTapped()
                    } label: {
                        if viewModel.state == .loading {
                            ProgressView().tint(.white)
                        } else {
                            Text("Создать приглашение")
                        }
                    }
                    .disabled(!viewModel.canCreate)
                }
            }
            .buttonStyle(PixelButtonStyle())
            .padding(Space.l)
            .background(Palette.paper)
        }
        .font(Typo.body)
        .foregroundStyle(Palette.ink)
        .background(Palette.paper.ignoresSafeArea())
    }
}
