import Combine
import SwiftUI

@MainActor
final class SettingsViewModel: ObservableObject {
    @Published private(set) var state: PairState
    let hasDebugMenu: Bool
    @Published var isConfirmingReset = false

    var onReset: (() -> Void)?
    var onOpenDebug: (() -> Void)?

    private let petSync: PetSyncService
    private var cancellable: AnyCancellable?

    init(state: PairState, petSync: PetSyncService, hasDebugMenu: Bool) {
        self.state = state
        self.petSync = petSync
        self.hasDebugMenu = hasDebugMenu
        cancellable = petSync.statePublisher
            .compactMap { $0 }
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.state = $0 }
    }

    // MARK: Расписание сна (D11)

    /// Одно расписание на пару, действует по местному времени каждого.
    var sleepSchedule: SleepSchedule { state.sleepSchedule }
    /// «23:00–7:00».
    var sleepScheduleText: String { state.sleepSchedule.text }
    /// Менять расписание можно, когда пара собрана.
    var canEditSleepSchedule: Bool { state.status == .active }
    /// Даты для `DatePicker(displayedComponents: .hourAndMinute)`.
    var sleepStart: Date { SleepSchedule.date(forMinutes: sleepSchedule.startMinutes) }
    var sleepEnd: Date { SleepSchedule.date(forMinutes: sleepSchedule.endMinutes) }
    /// Шаг выбора времени (минуты) и допустимая длительность сна.
    var sleepStepMinutes: Int { SleepSchedule.step }
    var sleepRuleHint: String { "Сон от 4 до 14 часов, шаг 15 минут" }
    /// Последнее изменение: «Меняет: Аня · вчера» (без рода, D10).
    var sleepChangeNote: String? {
        guard let change = state.lastSleepChange else { return nil }
        let who = change.by == .me ? "ты" : state.partnerName
        return "Меняет: \(who) · \(change.at.formatted(date: .abbreviated, time: .shortened))"
    }

    /// Проверить расписание до отправки (например, чтобы подсветить ошибку в пикере).
    func isValidSleepSchedule(_ schedule: SleepSchedule) -> Bool { schedule.isValid }

    /// Сохранить новое расписание. Неправильное игнорируется (`isValidSleepSchedule`).
    func setSleepSchedule(_ schedule: SleepSchedule) {
        guard canEditSleepSchedule, schedule.isValid else { return }
        petSync.updateSleepSchedule(schedule)
    }

    /// Удобный вариант для двух `DatePicker`: время округляется до 15 минут.
    func setSleepSchedule(start: Date, end: Date) {
        setSleepSchedule(SleepSchedule(start: start, end: end))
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
