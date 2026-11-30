import SwiftUI

/// Приглашённый: имя и код пары → вход в пару, первый визит у него.
@MainActor
final class JoinPairViewModel: ObservableObject {
    enum State: Equatable {
        case idle
        case loading
        case failed(String)
    }

    @Published var myName: String = ""
    @Published var code: String
    @Published private(set) var state: State = .idle
    /// Код пришёл из ссылки: экран Б1 «Тебя зовут в пару» вместо ввода кода.
    let cameFromLink: Bool

    var onJoined: ((PairState) -> Void)?

    private let service: PairingService

    init(service: PairingService, code: String = "") {
        self.service = service
        self.code = code
        self.cameFromLink = !code.isEmpty
    }

    var title: String { cameFromLink ? "Тебя зовут в пару" : "Введи код" }
    var subtitle: String {
        cameFromLink
            ? "Питомец будет гостить то у тебя, то у партнёра."
            : "6 символов из приглашения. Регистр не важен."
    }
    var isError: Bool {
        if case .failed = state { return true }
        return false
    }

    var canJoin: Bool {
        !myName.trimmed.isEmpty && InviteCode.normalized(code) != nil && state != .loading
    }

    func joinTapped() {
        Task { await join() }
    }

    func join() async {
        guard let code = InviteCode.normalized(code) else {
            state = .failed(PairingError.invalidCode.errorDescription ?? "")
            return
        }
        state = .loading
        do {
            let pair = try await service.joinPair(code: code, myName: myName.trimmed)
            state = .idle
            onJoined?(pair)
        } catch {
            state = .failed((error as? LocalizedError)?.errorDescription ?? PairingError.unknown.errorDescription ?? "")
        }
    }
}

/// Экраны Б1 (по ссылке) и В1 (ввод кода) из лукбука.
struct JoinPairView: View {
    @ObservedObject var viewModel: JoinPairViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                VStack(alignment: .leading, spacing: Space.s) {
                    Text(viewModel.title)
                        .font(Typo.display(30))
                    Text(viewModel.subtitle)
                        .font(Typo.body)
                        .foregroundStyle(Palette.muted)
                }

                if !viewModel.cameFromLink {
                    VStack(alignment: .leading, spacing: Space.s) {
                        InviteCodeField(code: $viewModel.code, isError: viewModel.isError)
                        if case .failed(let message) = viewModel.state {
                            Text(message)
                                .font(Typo.caption)
                                .foregroundStyle(Palette.heart)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: Space.s) {
                    Text("Как тебя зовут?")
                        .font(Typo.caption)
                        .foregroundStyle(Palette.muted)
                    TextField("Имя", text: $viewModel.myName)
                        .textContentType(.givenName)
                        .font(Typo.bodyBold)
                        .ppCard()
                }

                if viewModel.cameFromLink, case .failed(let message) = viewModel.state {
                    Text(message)
                        .font(Typo.caption)
                        .foregroundStyle(Palette.heart)
                }
            }
            .padding(Space.l)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) {
            Button {
                viewModel.joinTapped()
            } label: {
                if viewModel.state == .loading {
                    ProgressView().tint(.white)
                } else {
                    Text("Присоединиться")
                }
            }
            .buttonStyle(PixelButtonStyle())
            .disabled(!viewModel.canJoin)
            .padding(Space.l)
            .background(Palette.paper)
        }
        .font(Typo.body)
        .foregroundStyle(Palette.ink)
        .background(Palette.paper.ignoresSafeArea())
    }
}
