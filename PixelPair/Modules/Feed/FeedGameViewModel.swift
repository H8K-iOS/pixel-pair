import Combine
import Foundation
import UIKit

/// Игра кормления (D22, `docs/feeding.md`): карточка → отсчёт → игра → итог.
///
/// «Пропустить» на карточке и во время отсчёта кормит сразу (+0,20). Итог игры уходит на сервер
/// одним событием `feed` с `game` и `result`. Если за время игры партнёр накормил питомца до порога,
/// событие не отправляется: итог говорит, что животик полный, сытость не теряется.
@MainActor
final class FeedGameViewModel: ObservableObject {
    enum Phase: Equatable {
        case card
        /// 3, 2, 1, потом 0 — «Поехали!».
        case countdown(Int)
        case playing
        case result(Summary)
    }

    struct Summary: Equatable {
        let title: String
        var detail: String?
    }

    @Published private(set) var phase: Phase = .card
    @Published private(set) var catchGame: CatchGame?
    /// Последнее долетевшее угощение: «Ням!» над питомцем или «плюх».
    @Published private(set) var lastCatch: CatchGame.Catch?
    @Published private(set) var bowlGame: BowlGame?
    /// Реакция питомца на последний продукт в миске: искорки или «хм».
    @Published private(set) var lastReaction: BowlGame.Reaction?
    @Published private(set) var rhythmGame: RhythmGame?
    /// Оценка последнего тапа в ритме: «Ням!», «ням» или промах (без звука ошибки).
    @Published private(set) var lastGrade: RhythmGame.Grade?
    /// Последний удар, на который уже была вибрация.
    private var lastPulsedBeat = -1
    @Published private(set) var state: PairState

    let game: FeedGame
    var onFinish: (() -> Void)?

    private let petSync: PetSyncService
    private let reducedMotion: Bool
    private var cancellable: AnyCancellable?
    private var loop: Task<Void, Never>?
    private var startedAt: Date?
    private var isSent = false
    private let haptics = UIImpactFeedbackGenerator(style: .light)
    private let beatHaptics = UIImpactFeedbackGenerator(style: .soft)

    init(game: FeedGame, state: PairState, petSync: PetSyncService,
         reducedMotion: Bool = UIAccessibility.isReduceMotionEnabled) {
        self.game = game
        self.state = state
        self.petSync = petSync
        self.reducedMotion = reducedMotion
        cancellable = petSync.statePublisher
            .compactMap { $0 }
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.state = $0 }
    }

    // MARK: Что показать

    var petName: String { state.pet.name }
    var partnerName: String { state.partnerName }
    var species: PetSpecies { state.pet.species }
    var outfit: Outfit { state.pet.outfit ?? Outfit() }
    var scene: SceneArt { SceneLibrary.current(state) }
    var isNight: Bool { PetEngine.isNight(.now, sleep: state.sleepSchedule) }
    var favorite: (sprite: String, title: String) { FeedCatalog.favorite(for: species) }

    /// Сытость сейчас.
    var baseSatiety: Double { PetEngine.decayed(state.pet, sleep: state.sleepSchedule).satiety }

    /// Результат игры на этот момент, 0…1.
    var currentResult: Double? { catchGame?.result ?? bowlGame?.result ?? rhythmGame?.result }

    /// Шкала сверху: во время игры растёт по результату (как прибавка, если бы игра кончилась сейчас).
    var shownSatiety: Double {
        guard let currentResult, phase == .playing || isResult else { return baseSatiety }
        return min(1, baseSatiety + FeedRules.gain(FeedPlay(game: game, result: currentResult)))
    }

    /// Любимая миска дня собрана: питомец на итоге радуется встрече (`joy`).
    var petEmotion: PetEmotion? {
        isResult && bowlGame?.isPerfect == true ? .joy : nil
    }

    var isShownFull: Bool { shownSatiety >= PetEngine.fullSatiety }

    /// Досрочный конец: шкала дошла до порога за счёт набранного в игре. Минимальная прибавка
    /// (+0,15 при r = 0) сама игру не обрывает, иначе почти сытый питомец не дал бы сыграть ни секунды.
    private var reachedFull: Bool { (currentResult ?? 0) > 0 && isShownFull }

    /// Поза питомца: ест, пока ловит; радуется на итоге.
    var petMood: PetMood {
        switch phase {
        case .result: return .happy
        case .playing where lastCatch?.caught == true: return .eating
        case .playing where lastReaction == .sparkle: return .happy
        // В ритме питомец жуёт всю игру: челюсть двигается в такт.
        case .playing where rhythmGame != nil: return .eating
        default: return .idle
        }
    }

    var canSkip: Bool {
        switch phase {
        case .card, .countdown: return true
        default: return false
        }
    }

    private var isResult: Bool {
        if case .result = phase { return true }
        return false
    }

    // MARK: Действия

    func play() {
        guard phase == .card else { return }
        loop = Task { [weak self] in
            for n in [3, 2, 1, 0] {
                guard let self, !Task.isCancelled else { return }
                self.phase = .countdown(n)
                try? await Task.sleep(for: .milliseconds(n == 0 ? 600 : 800))
            }
            self?.startGame()
        }
    }

    /// «Пропустить»: кормит сразу, без игры (+0,20), и закрывает экран.
    func skip() {
        guard canSkip else { return }
        loop?.cancel()
        if !PetEngine.isFull(state.pet, sleep: state.sleepSchedule) {
            petSync.perform(.feed)
        }
        isSent = true
        onFinish?()
    }

    /// Палец над полем: доля ширины 0…1.
    func moveFinger(to x: Double) {
        catchGame?.targetX = min(1, max(0, x))
    }

    /// Тап в любом месте экрана в «Ритм-жевании».
    func tapRhythm() {
        guard phase == .playing, var rhythm = rhythmGame, let startedAt else { return }
        let grade = rhythm.tap(at: Date.now.timeIntervalSince(startedAt))
        rhythmGame = rhythm
        if let grade {
            lastGrade = grade
            haptics.impactOccurred(intensity: grade == .perfect ? 1 : 0.6)
        }
        checkEnd()
    }

    /// Тап по продукту в «Собери миску»: в миску, отменять нельзя.
    func pick(_ food: String) {
        guard phase == .playing, var bowl = bowlGame, let reaction = bowl.pick(food) else { return }
        bowlGame = bowl
        lastReaction = reaction
        haptics.impactOccurred(intensity: reaction == .sparkle ? 1 : 0.4)
        if reachedFull {
            finishGame(early: true)
        } else if bowl.isOver {
            finishGame(early: false)
        }
    }

    /// «Готово» на итоге или закрытие экрана.
    func done() {
        loop?.cancel()
        onFinish?()
    }

    // MARK: Игра

    private func startGame() {
        var rng = SystemRandomNumberGenerator()
        switch game {
        case .bowl:
            let day = PetEngine.pairToday(state.streak, now: .now, sleepEndMinutes: state.sleepSchedule.endMinutes)
            let favorites = BowlGame.dailyFavorites(pairId: state.pairId, day: day, catalog: FeedCatalog.bowlFoods)
            bowlGame = BowlGame(catalog: FeedCatalog.bowlFoods, favorites: favorites,
                                reducedMotion: reducedMotion, using: &rng)
        case .rhythm:
            rhythmGame = RhythmGame(reducedMotion: reducedMotion)
        case .catch:
            catchGame = CatchGame(favorite: favorite.sprite, regular: FeedCatalog.regular,
                                  reducedMotion: reducedMotion, using: &rng)
        }
        startedAt = .now
        phase = .playing
        haptics.prepare()
        loop = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(16))
                guard let self, self.phase == .playing else { return }
                self.tick(now: .now)
            }
        }
    }

    private func tick(now: Date) {
        guard let startedAt else { return }
        if var rhythm = rhythmGame {
            let missed = rhythm.advance(to: now.timeIntervalSince(startedAt))
            rhythmGame = rhythm
            if !missed.isEmpty { lastGrade = .miss }
            // Лёгкая вибрация на каждый удар: игра проходится без звука.
            if let beat = rhythm.beats.last(where: { $0.time <= rhythm.time }), beat.id > lastPulsedBeat {
                lastPulsedBeat = beat.id
                beatHaptics.impactOccurred(intensity: 0.5)
            }
            checkEnd()
            return
        }
        if var bowl = bowlGame {
            bowl.advance(to: now.timeIntervalSince(startedAt))
            bowlGame = bowl
            if bowl.isOver { finishGame(early: false) }
            return
        }
        guard var current = catchGame else { return }
        let events = current.advance(to: now.timeIntervalSince(startedAt))
        catchGame = current
        if let last = events.last {
            lastCatch = last
            if events.contains(where: \.caught) { haptics.impactOccurred() }
        }
        if reachedFull {
            finishGame(early: true)
        } else if current.isOver || current.time > current.totalDuration + 0.5 {
            finishGame(early: false)
        }
    }

    /// Конец ритма: все удары оценены или животик полный.
    private func checkEnd() {
        guard let rhythm = rhythmGame else { return }
        if reachedFull {
            finishGame(early: true)
        } else if rhythm.isOver {
            finishGame(early: false)
        }
    }

    private func finishGame(early: Bool) {
        guard !isSent else { return }
        let play: FeedPlay
        if let rhythmGame {
            play = FeedPlay(game: game, result: rhythmGame.result)
        } else if let bowlGame {
            play = FeedPlay(game: game, result: bowlGame.result)
        } else if let catchGame {
            play = FeedPlay(game: game, result: catchGame.result, treats: catchGame.treats, favorites: catchGame.favorites)
        } else {
            return
        }
        loop?.cancel()
        isSent = true
        // Пока шла игра, партнёр накормил до порога: не отправляем, сервер всё равно отклонит.
        if PetEngine.isFull(state.pet, sleep: state.sleepSchedule) {
            phase = .result(Summary(title: "\(partnerName) уже угощает: животик полный"))
            return
        }
        petSync.feed(play)
        phase = .result(Self.summary(play, early: early, favoriteTitle: favorite.title))
    }

    /// Итог (`docs/feeding.md`, «Тексты»).
    nonisolated static func summary(_ play: FeedPlay, early: Bool, favoriteTitle: String) -> Summary {
        if play.game == .rhythm {
            if early { return Summary(title: "Животик полный!") }
            let r = play.clampedResult
            guard r > 0 else { return Summary(title: "Немножко сытости всё равно в животике. Спасибо за угощение!") }
            let eaten = "Угощение съедено на \(Int((r * 100).rounded())) %"
            return r >= 0.9 ? Summary(title: "Идеальный ритм!", detail: eaten) : Summary(title: eaten)
        }
        if play.game == .bowl {
            if early { return Summary(title: "Животик полный!") }
            let matched = Int((play.clampedResult * Double(BowlGame.picksNeeded)).rounded())
            if matched == BowlGame.picksNeeded { return Summary(title: "Любимая миска дня!") }
            guard matched > 0 else {
                return Summary(title: "Немножко сытости всё равно в животике. Спасибо за угощение!")
            }
            return Summary(title: "Миска готова: \(matched) из \(BowlGame.picksNeeded) любимых")
        }
        let favorites = play.favorites ?? 0
        let detail = favorites > 0 ? "\(favoriteTitle): \(favorites)" : nil
        if early { return Summary(title: "Животик полный!", detail: detail) }
        let treats = play.treats ?? 0
        guard treats > 0 else {
            return Summary(title: "Немножко сытости всё равно в животике. Спасибо за угощение!")
        }
        return Summary(title: "\(treats) \(treatsWord(treats)) в животике", detail: detail)
    }

    nonisolated static func treatsWord(_ n: Int) -> String {
        let mod100 = n % 100, mod10 = n % 10
        if (11...14).contains(mod100) { return "угощений" }
        switch mod10 {
        case 1: return "угощение"
        case 2, 3, 4: return "угощения"
        default: return "угощений"
        }
    }
}
