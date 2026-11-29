import SwiftUI

@MainActor
final class SettingsViewModel: ObservableObject {
    let pet: Pet
    let couple: Couple
    @Published var isConfirmingReset = false

    var onReset: (() -> Void)?

    init(pet: Pet, couple: Couple) {
        self.pet = pet
        self.couple = couple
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
                LabeledContent("Ты", value: viewModel.couple.myName)
                LabeledContent("Партнёр", value: viewModel.couple.partnerName)
                LabeledContent("Код пары") {
                    Text(viewModel.couple.pairCode)
                        .font(Typo.codeInline)
                }
            } header: {
                sectionHeader("Пара")
            }
            Section {
                Button("Начать заново", role: .destructive) { viewModel.resetTapped() }
            } footer: {
                Text("Питомец и связь с партнёром удалятся с этого телефона.")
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
