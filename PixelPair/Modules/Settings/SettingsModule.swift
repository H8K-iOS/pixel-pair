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
            Section("Питомец") {
                LabeledContent("Имя", value: viewModel.pet.name)
                LabeledContent("Кто", value: viewModel.pet.species.title)
            }
            Section("Пара") {
                LabeledContent("Ты", value: viewModel.couple.myName)
                LabeledContent("Партнёр", value: viewModel.couple.partnerName)
                LabeledContent("Код пары", value: viewModel.couple.pairCode)
            }
            Section {
                Button("Начать заново", role: .destructive) { viewModel.resetTapped() }
            } footer: {
                Text("Питомец и связь с партнёром удалятся с этого телефона.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Palette.paper.ignoresSafeArea())
        .confirmationDialog("Удалить питомца?",
                            isPresented: $viewModel.isConfirmingReset,
                            titleVisibility: .visible) {
            Button("Удалить и начать заново", role: .destructive) { viewModel.confirmReset() }
        }
    }
}
