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

    var onJoined: ((PairState) -> Void)?

    private let service: PairingService

    init(service: PairingService, code: String = "") {
        self.service = service
        self.code = code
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

struct JoinPairView: View {
    @ObservedObject var viewModel: JoinPairViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                VStack(alignment: .leading, spacing: Space.s) {
                    Text("Код от партнёра")
                        .font(Typo.display(30))
                    Text("Питомец уже ждёт и сразу придёт к тебе в гости.")
                        .font(Typo.body)
                        .foregroundStyle(Palette.muted)
                }

                field(title: "Как тебя зовут") {
                    TextField("Имя", text: $viewModel.myName)
                        .textContentType(.givenName)
                }

                field(title: "Код пары") {
                    TextField("K7M2QX", text: $viewModel.code)
                        .font(Typo.code)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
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

    private func field<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Space.s) {
            Text(title)
                .font(Typo.caption)
                .foregroundStyle(Palette.muted)
            content()
                .font(Typo.bodyBold)
                .ppCard()
        }
    }
}
