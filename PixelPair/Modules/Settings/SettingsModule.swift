import SwiftUI

@MainActor
final class SettingsViewModel: ObservableObject {
    let state: PairState
    let hasDebugMenu: Bool
    @Published var isConfirmingReset = false

    var onReset: (() -> Void)?
    var onOpenDebug: (() -> Void)?

    init(state: PairState, hasDebugMenu: Bool) {
        self.state = state
        self.hasDebugMenu = hasDebugMenu
    }

    var pet: Pet { state.pet }
    var myName: String { state.myName }
    var partnerName: String { state.partnerName.isEmpty ? "ждём" : state.partnerName }
    var pairCode: String? { state.inviteCode }

    func debugTapped() {
        onOpenDebug?()
    }

    func resetTapped() {
        isConfirmingReset = true
    }

    func confirmReset() {
        onReset?()
    }
}

struct SettingsView: View {
    @ObservedObject var viewModel: SettingsViewModel

    var body: some View {
        Form {
            Section {
                LabeledContent("Имя", value: viewModel.pet.name)
                LabeledContent("Кто", value: viewModel.pet.species.title)
            } header: {
                sectionHeader("Питомец")
            }
            Section {
                LabeledContent("Ты", value: viewModel.myName)
                LabeledContent("Партнёр", value: viewModel.partnerName)
                if let code = viewModel.pairCode {
                    LabeledContent("Код пары") {
                        Text(code)
                            .font(Typo.codeInline)
                    }
                }
            } header: {
                sectionHeader("Пара")
            }
            if viewModel.hasDebugMenu {
                Section {
                    Button("Отладка: партнёр и визиты") { viewModel.debugTapped() }
                } footer: {
                    Text("Пока нет сервера, партнёра изображает телефон.")
                        .font(Typo.caption)
                }
            }
            Section {
                Button("Начать заново", role: .destructive) { viewModel.resetTapped() }
            } footer: {
                Text("Ты выйдешь из пары, питомец и связь с партнёром удалятся с этого телефона.")
                    .font(Typo.caption)
            }
        }
        .font(Typo.body)
        .scrollContentBackground(.hidden)
        .background(Palette.paper.ignoresSafeArea())
        .confirmationDialog("Удалить питомца?",
                            isPresented: $viewModel.isConfirmingReset,
                            titleVisibility: .visible) {
            Button("Удалить и начать заново", role: .destructive) { viewModel.confirmReset() }
        }
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(Typo.captionBold)
            .foregroundStyle(Palette.muted)
            .textCase(nil)
    }
}
