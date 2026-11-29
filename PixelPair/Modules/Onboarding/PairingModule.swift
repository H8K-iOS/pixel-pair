import SwiftUI

@MainActor
final class PairingViewModel: ObservableObject {
    enum State: Equatable {
        case idle
        case loading
        case failed(String)
    }

    @Published var myName: String = ""
    @Published var partnerCode: String = ""
    @Published private(set) var state: State = .idle

    let myCode: String
    var onPaired: ((Couple) -> Void)?

    private let service: PairingService

    init(service: PairingService) {
        self.service = service
        self.myCode = service.makeInviteCode()
    }

    var canPair: Bool {
        !myName.trimmed.isEmpty && partnerCode.trimmed.count == 6 && state != .loading
    }

    var inviteText: String {
        "Давай заведём общего питомца в Pixel Pair! Мой код: \(myCode)"
    }

    func pairTapped() {
        Task { await pair() }
    }

    func pair() async {
        state = .loading
        do {
            let couple = try await service.pair(myName: myName.trimmed, partnerCode: partnerCode)
            state = .idle
            onPaired?(couple)
        } catch {
            state = .failed(error.localizedDescription)
        }
    }
}

struct PairingView: View {
    @ObservedObject var viewModel: PairingViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                VStack(alignment: .leading, spacing: Space.s) {
                    Text("Соедините телефоны")
                        .font(Typo.display(30))
                    Text("Отправь свой код партнёру и введи его код.")
                        .font(Typo.body)
                        .foregroundStyle(Palette.muted)
                }

                field(title: "Как тебя зовут") {
                    TextField("Имя", text: $viewModel.myName)
                        .textContentType(.givenName)
                }

                VStack(alignment: .leading, spacing: Space.s) {
                    Text("Твой код")
                        .font(Typo.caption)
                        .foregroundStyle(Palette.muted)
                    HStack {
                        Text(viewModel.myCode)
                            .font(Typo.code)
                            .kerning(4)
                            .textSelection(.enabled)
                        Spacer()
                        ShareLink(item: viewModel.inviteText) {
                            Image(systemName: "square.and.arrow.up")
                                .font(.title3.weight(.semibold))
                        }
                        .accessibilityLabel("Отправить код")
                    }
                    .ppCard()
                }

                field(title: "Код партнёра") {
                    TextField("ABC123", text: $viewModel.partnerCode)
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
                viewModel.pairTapped()
            } label: {
                if viewModel.state == .loading {
                    ProgressView().tint(.white)
                } else {
                    Text("Соединиться")
                }
            }
            .buttonStyle(PixelButtonStyle())
            .disabled(!viewModel.canPair)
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
