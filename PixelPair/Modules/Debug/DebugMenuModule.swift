import Combine
import SwiftUI

/// Debug-меню мок-сервера: партнёр-симулятор, чтобы пройти весь сценарий пары на одном телефоне.
@MainActor
final class DebugMenuViewModel: ObservableObject {
    @Published private(set) var state: PairState?
    @Published var isShortVisits: Bool {
        didSet { simulator.isShortVisits = isShortVisits }
    }

    private let simulator: PartnerSimulator
    private var cancellable: AnyCancellable?

    init(simulator: PartnerSimulator, petSync: PetSyncService) {
        self.simulator = simulator
        self.isShortVisits = simulator.isShortVisits
        self.state = petSync.state
        cancellable = petSync.statePublisher
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.state = $0 }
    }

    var isWaiting: Bool { state?.status == .waiting }
    var isActive: Bool { state?.status == .active }
    var isPetWithPartner: Bool { state?.visit?.host == .partner }

    var summary: String {
        guard let state else { return "Пары нет" }
        var lines = ["Статус: \(state.status.rawValue), rev \(state.rev)"]
        if let visit = state.visit {
            let time = visit.endsAt.formatted(date: .omitted, time: .standard)
            lines.append("Визит: \(visit.host == .me ? "у меня" : "у партнёра") до \(time) (\(visit.reason.rawValue))")
        }
        lines.append("Настроение: \(state.pet.mood.title)")
        lines.append("Сон: \(state.sleepSchedule.text)")
        let streak = PetEngine.settleStreak(state.streak, now: .now)
        let today = streak.today.map { "\($0.byMe ? "я" : "–")/\($0.byPartner ? "партнёр" : "–")" } ?? "–/–"
        lines.append("Стрик: \(streak.count) (лучший \(streak.best)), заморозки \(streak.freezes), сегодня \(today)")
        if let emotion = state.pet.activeEmotion, emotion.isActive(at: .now) {
            lines.append("Эмоция: \(emotion.emotion.rawValue) от \(emotion.by == .me ? "меня" : "партнёра")")
        }
        lines.append("Гардероб: \(state.wardrobe.unlocked.map(\.rawValue).joined(separator: ", "))")
        return lines.joined(separator: "\n")
    }

    func partnerJoins() { simulator.partnerJoins() }
    func partnerMissesYou() { simulator.partnerPerforms(.missYou) }
    func partnerFeeds() { simulator.partnerPerforms(.feed) }
    func partnerPets() { simulator.partnerPerforms(.pet) }
    func partnerSendsBack() { simulator.partnerSendsPetBack() }
    func endVisitNow() { simulator.endVisitNow() }
    func partnerChangesSleep() { simulator.partnerChangesSleepSchedule() }
    func partnerSendsEmotion() { simulator.partnerSendsEmotion() }
    func dayPassedBothGestured() { simulator.dayPassedBothGestured() }
    func dayMissed() { simulator.dayMissed() }
    func unlockAllAccessories() { simulator.unlockAllAccessories() }
}

struct DebugMenuView: View {
    @ObservedObject var viewModel: DebugMenuViewModel

    var body: some View {
        Form {
            Section {
                Text(viewModel.summary)
                    .font(Typo.caption)
            } header: {
                header("Сейчас")
            }
            Section {
                Button("Партнёр присоединился") { viewModel.partnerJoins() }
                    .disabled(!viewModel.isWaiting)
            } header: {
                header("Пара")
            }
            Section {
                Button("Партнёр скучает") { viewModel.partnerMissesYou() }
                Button("Партнёр кормит") { viewModel.partnerFeeds() }
                Button("Партнёр гладит") { viewModel.partnerPets() }
                Button("Партнёр меняет время сна") { viewModel.partnerChangesSleep() }
                Button("Партнёр передаёт эмоцию") { viewModel.partnerSendsEmotion() }
            } header: {
                header("Действия партнёра")
            }
            .disabled(!viewModel.isActive)
            Section {
                Button("Прошёл день, оба сделали жест") { viewModel.dayPassedBothGestured() }
                Button("Пропущен день") { viewModel.dayMissed() }
                Button("Открыть все вещи") { viewModel.unlockAllAccessories() }
            } header: {
                header("Стрик и гардероб")
            }
            .disabled(!viewModel.isActive)
            Section {
                Button("Партнёр отправляет питомца мне") { viewModel.partnerSendsBack() }
                    .disabled(!viewModel.isPetWithPartner)
                Button("Закончить визит сейчас") { viewModel.endVisitNow() }
                    .disabled(!viewModel.isActive)
                Toggle("Короткие визиты (2 мин)", isOn: $viewModel.isShortVisits)
            } header: {
                header("Визиты")
            } footer: {
                Text("Короткие визиты действуют со следующего визита.")
                    .font(Typo.caption)
            }
        }
        .font(Typo.body)
        .scrollContentBackground(.hidden)
        .background(Palette.paper.ignoresSafeArea())
    }

    private func header(_ title: String) -> some View {
        Text(title)
            .font(Typo.captionBold)
            .foregroundStyle(Palette.muted)
            .textCase(nil)
    }
}
