import Combine
import SwiftUI

@MainActor
final class SettingsViewModel: ObservableObject {
    @Published private(set) var state: PairState
    let hasDebugMenu: Bool
    @Published var isConfirmingReset = false
    /// Черновик расписания, пока открыт лист «Когда <питомец> спит». `nil` — лист закрыт.
    @Published var sleepDraft: SleepSchedule?

    var onReset: (() -> Void)?
    var onOpenDebug: (() -> Void)?

    private let petSync: PetSyncService
    private let repository: PetRepository
    private var cancellable: AnyCancellable?

    init(state: PairState, petSync: PetSyncService, repository: PetRepository, hasDebugMenu: Bool) {
        self.state = state
        self.petSync = petSync
        self.repository = repository
        self.favoriteEmotions = repository.favoriteEmotions
        self.feedWithoutGames = repository.feedWithoutGames
        self.hasDebugMenu = hasDebugMenu
        cancellable = petSync.statePublisher
            .compactMap { $0 }
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.state = $0 }
    }

    // MARK: Длина визита (D23)

    /// Сколько питомец гостит у одного из вас, в минутах (1–4 ч, шаг 30 мин). Общая для пары,
    /// новое значение — со следующего визита.
    /// ios-architect: пока значение живёт только в этой ViewModel. Брать из общего состояния пары
    /// и в `setVisitLength(minutes:)` отправлять через petSync; интерфейс вью от этого не меняется.
    @Published private(set) var visitLengthMinutes: Int = VisitUI.defaultLengthMinutes

    func setVisitLength(minutes: Int) {
        let step = VisitUI.lengthStepMinutes
        let clamped = min(VisitUI.lengthMinutesRange.upperBound, max(VisitUI.lengthMinutesRange.lowerBound, minutes))
        visitLengthMinutes = clamped / step * step
    }

    var visitLengthFooter: String { "Сколько питомец гостит у одного из вас. Новое значение — со следующего визита" }

    // MARK: Кормление (D22)

    /// «Кормить без игр»: «Покормить» кормит сразу, без мини-игры. Только на этом телефоне.
    @Published var feedWithoutGames: Bool {
        didSet { repository.feedWithoutGames = feedWithoutGames }
    }

    // MARK: Любимые эмоции (docs/emotions.md)

    /// Эмоции, которые можно выбрать любимыми.
    var sendableEmotions: [EmotionInfo] { EmotionCatalog.sendable }
    /// Первая — в острове и на экране блокировки, первые две — в среднем виджете.
    @Published private(set) var favoriteEmotions: [PetEmotion]

    func setFavoriteEmotions(_ emotions: [PetEmotion]) {
        let valid = emotions.filter { $0.info?.source == .partner }
        guard !valid.isEmpty else { return }
        favoriteEmotions = valid
        repository.favoriteEmotions = valid
    }

    /// Тап по эмоции в настройках: выбрать или убрать. Любимых максимум две, хотя бы одна остаётся.
    func toggleFavorite(_ emotion: PetEmotion) {
        var list = favoriteEmotions
        if let index = list.firstIndex(of: emotion) {
            guard list.count > 1 else { return }
            list.remove(at: index)
        } else {
            list.append(emotion)
            if list.count > 2 { list.removeFirst() }
        }
        setFavoriteEmotions(list)
    }

    /// «1» — в острове, «2» — ещё и в виджете.
    func favoritePlace(_ emotion: PetEmotion) -> Int? {
        favoriteEmotions.firstIndex(of: emotion).map { $0 + 1 }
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

    // MARK: Длина визита (D23) — API для ползунка

    /// Длина визита пары в минутах: общая для обоих, как сон.
    var visitMinutes: Int { VisitLength.clamped(state.visitMinutes) }
    /// Границы и шаг ползунка: 1–4 ч, шаг 30 мин.
    var visitMinutesRange: ClosedRange<Int> { VisitLength.minMinutes...VisitLength.maxMinutes }
    var visitStepMinutes: Int { VisitLength.stepMinutes }
    /// «4 ч», «3 ч 30 мин».
    func visitLengthText(_ minutes: Int) -> String { VisitLength.text(minutes) }
    /// Подпись под ползунком.
    var visitLengthHint: String { "Сколько питомец гостит у одного из вас. Меняется для обоих со следующего визита." }
    /// «Меняет: Аня · вчера» (без рода, D10).
    var visitLengthChangeNote: String? {
        guard let change = state.lastVisitLengthChange else { return nil }
        let who = change.by == .me ? "ты" : state.partnerName
        return "Меняет: \(who) · \(change.at.formatted(date: .abbreviated, time: .shortened))"
    }

    /// Сохранить длину визита. Значение приводится к шагу и границам; без изменений ничего не уходит.
    /// Ползунок шлёт итог при отпускании, а не на каждый шаг.
    func setVisitLength(minutes: Int) {
        guard canEditSleepSchedule else { return }
        petSync.setVisitLength(minutes: VisitLength.clamped(minutes))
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

    // MARK: Лист выбора времени сна (лукбук, раздел «Сон»)

    /// Быстрые варианты в листе.
    let sleepPresets: [SleepSchedule] = [
        SleepSchedule(startMinutes: 22 * 60, endMinutes: 6 * 60),
        .default,
        SleepSchedule(startMinutes: 0, endMinutes: 8 * 60),
    ]

    /// Все минуты суток с шагом 15: колёса выбора не дают выбрать время вне шага.
    var sleepMinuteOptions: [Int] { Array(stride(from: 0, to: SleepSchedule.minutesPerDay, by: SleepSchedule.step)) }

    var sleepSheetTitle: String { "Когда \(pet.name) спит" }
    var sleepFooter: String {
        guard canEditSleepSchedule else { return "Время сна можно поменять, когда партнёр присоединится." }
        return "Расписание общее: \(state.partnerName) увидит изменение. Ночью \(pet.name) спит, а «Скучаю» ждут утра."
    }

    func editSleepTapped() {
        guard canEditSleepSchedule else { return }
        sleepDraft = sleepSchedule
    }

    func setDraftStart(_ minutes: Int) { sleepDraft?.startMinutes = minutes }
    func setDraftEnd(_ minutes: Int) { sleepDraft?.endMinutes = minutes }
    func applyPreset(_ preset: SleepSchedule) { sleepDraft = preset }

    /// «Мурка будет спать с 23:00 до 7:00».
    var draftPreview: String {
        guard let draft = sleepDraft else { return "" }
        return "\(pet.name) будет спать с \(SleepSchedule.clock(draft.startMinutes)) до \(SleepSchedule.clock(draft.endMinutes))"
    }

    /// «8 ч» или «8 ч 30 мин», либо ошибка, если сервер такое не примет.
    var draftDetail: String {
        guard let draft = sleepDraft else { return "" }
        let minutes = draft.durationMinutes
        if minutes < SleepSchedule.minDurationMinutes { return "Слишком коротко: минимум 4 часа" }
        if minutes > SleepSchedule.maxDurationMinutes { return "Слишком долго: максимум 14 часов" }
        let hours = minutes / 60, rest = minutes % 60
        let length = rest == 0 ? "\(hours) ч" : "\(hours) ч \(rest) мин"
        return "\(length) · у вас обоих по своим часам"
    }

    var isDraftValid: Bool { sleepDraft?.isValid ?? false }
    var isDraftChanged: Bool { sleepDraft != nil && sleepDraft != sleepSchedule }

    func saveSleepDraft() {
        guard let draft = sleepDraft, draft.isValid else { return }
        if draft != sleepSchedule { setSleepSchedule(draft) }
        sleepDraft = nil
    }

    func cancelSleepDraft() { sleepDraft = nil }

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
    /// Ступень ползунка, пока палец на нём; `nil` — показываем сохранённое значение.
    @State private var visitLengthDraft: Int?

    var body: some View {
        Form {
            Section {
                LabeledContent("Имя", value: viewModel.pet.name)
                LabeledContent("Кто", value: viewModel.pet.species.title)
            } header: {
                sectionHeader("Питомец")
            }
            Section {
                sleepRow(title: "Засыпает", minutes: viewModel.sleepSchedule.startMinutes)
                sleepRow(title: "Просыпается", minutes: viewModel.sleepSchedule.endMinutes)
            } header: {
                sectionHeader("Сон")
            } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(viewModel.sleepFooter)
                    if let note = viewModel.sleepChangeNote {
                        Text(note)
                    }
                }
                .font(Typo.caption)
            }
            visitLengthSection
            Section {
                Toggle("Кормить без игр", isOn: $viewModel.feedWithoutGames)
                    .tint(Palette.mint)
            } header: {
                sectionHeader("Кормление")
            } footer: {
                Text("«Покормить» сразу кормит, без мини-игры. Только на этом телефоне.")
                    .font(Typo.caption)
            }
            Section {
                ForEach(viewModel.sendableEmotions) { info in
                    Button { viewModel.toggleFavorite(info.emotion) } label: {
                        HStack(spacing: Space.s) {
                            EmotionIcon(emotion: info.emotion, size: 32)
                            Text(info.title)
                            Spacer()
                            if let place = viewModel.favoritePlace(info.emotion) {
                                Text("\(place)")
                                    .font(Typo.captionBold)
                                    .foregroundStyle(.white)
                                    .frame(width: 24, height: 24)
                                    .background(Circle().fill(Palette.heart))
                            }
                        }
                    }
                    .foregroundStyle(Palette.ink)
                    .accessibilityValue(viewModel.favoritePlace(info.emotion).map { "Любимая, \($0)" } ?? "")
                }
            } header: {
                sectionHeader("Любимые эмоции")
            } footer: {
                Text("Первая — в острове и на экране блокировки рядом со «Скучаю», обе — в среднем виджете.")
                    .font(Typo.caption)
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
        .sheet(isPresented: Binding(get: { viewModel.sleepDraft != nil },
                                    set: { if !$0 { viewModel.cancelSleepDraft() } })) {
            SleepScheduleSheet(viewModel: viewModel)
                .presentationDetents([.fraction(0.85), .large])
                .presentationDragIndicator(.visible)
        }
        .confirmationDialog("Удалить питомца?",
                            isPresented: $viewModel.isConfirmingReset,
                            titleVisibility: .visible) {
            Button("Удалить и начать заново", role: .destructive) { viewModel.confirmReset() }
        }
    }

    private func sleepRow(title: String, minutes: Int) -> some View {
        Button(action: viewModel.editSleepTapped) {
            LabeledContent(title) {
                Text(SleepSchedule.clock(minutes))
                    .font(Typo.bodyBold)
                    .monospacedDigit()
                    .foregroundStyle(Palette.ink)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Palette.ink.opacity(0.08)))
            }
        }
        .foregroundStyle(Palette.ink)
        .disabled(!viewModel.canEditSleepSchedule)
        .accessibilityHint("Меняет время сна для вас обоих")
    }

    /// «Длина визита» (D23, лукбук «Компоненты» → «Пиксельный ползунок»): значение справа от заголовка,
    /// пиксельный ползунок, подписи концов. Отправляется, когда палец отпущен.
    private var visitLengthSection: some View {
        let options = VisitUI.lengthOptions
        let saved = options.firstIndex(of: viewModel.visitLengthMinutes)
            ?? options.firstIndex(of: VisitUI.defaultLengthMinutes) ?? 0
        let index = visitLengthDraft ?? saved
        let minutes = options[min(index, options.count - 1)]
        return Section {
            VStack(alignment: .leading, spacing: Space.s) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Длина визита")
                    Spacer()
                    Text(VisitUI.lengthText(minutes: minutes))
                        .font(Typo.bodyBold)
                        .monospacedDigit()
                        .foregroundStyle(Palette.ink)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(RoundedRectangle(cornerRadius: 8).fill(Palette.ink.opacity(0.08)))
                        .contentTransition(.numericText())
                        .animation(.snappy(duration: 0.15), value: minutes)
                }
                PixelSlider(index: Binding(get: { index }, set: { visitLengthDraft = $0 }),
                            steps: options.count,
                            majorTick: { options[$0] % 60 == 0 },
                            accessibilityLabel: "Длина визита",
                            accessibilityValue: VisitUI.lengthText(minutes: minutes)) { committed in
                    viewModel.setVisitLength(minutes: options[committed])
                    visitLengthDraft = nil
                }
                HStack {
                    Text(VisitUI.lengthText(minutes: options.first ?? 60))
                    Spacer()
                    Text(VisitUI.lengthText(minutes: options.last ?? 240))
                }
                .font(Typo.caption)
                .foregroundStyle(Palette.muted)
                .accessibilityHidden(true)
            }
            .padding(.vertical, Space.xs)
        } header: {
            sectionHeader("Визит")
        } footer: {
            Text(viewModel.visitLengthFooter)
                .font(Typo.caption)
        }
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(Typo.captionBold)
            .foregroundStyle(Palette.muted)
            .textCase(nil)
    }
}

/// Лист «Когда <питомец> спит»: два колеса с шагом 15 минут, превью, быстрые варианты.
/// Сохраняется только по кнопке, чтобы партнёр не получал изменение на каждый поворот колеса.
private struct SleepScheduleSheet: View {
    @ObservedObject var viewModel: SettingsViewModel

    var body: some View {
        let draft = viewModel.sleepDraft ?? viewModel.sleepSchedule
        ScrollView {
            VStack(alignment: .leading, spacing: Space.m) {
                Text(viewModel.sleepSheetTitle)
                    .font(Typo.display(24))
                    .padding(.top, Space.l)

                HStack(spacing: Space.s) {
                    wheel(title: "Засыпает", selection: draft.startMinutes, set: viewModel.setDraftStart)
                    wheel(title: "Просыпается", selection: draft.endMinutes, set: viewModel.setDraftEnd)
                }

                HStack(spacing: Space.s) {
                    PetSpriteView(species: viewModel.pet.species, mood: .sleeping)
                        .frame(width: 44, height: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(viewModel.draftPreview).font(Typo.bodyBold)
                        Text(viewModel.draftDetail)
                            .font(Typo.caption)
                            .foregroundStyle(viewModel.isDraftValid ? Color.white.opacity(0.7) : Palette.heart)
                    }
                }
                .foregroundStyle(.white)
                .padding(Space.s)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: Radius.m).fill(Palette.night))

                HStack(spacing: Space.s) {
                    ForEach(viewModel.sleepPresets, id: \.self) { preset in
                        let isOn = preset == draft
                        Button { viewModel.applyPreset(preset) } label: {
                            Text(preset.text)
                                .font(Typo.captionBold)
                                .monospacedDigit()
                                .foregroundStyle(isOn ? Palette.heart : Palette.ink)
                                .padding(.horizontal, 10)
                                .frame(minHeight: 44)
                                .overlay(Capsule().stroke(isOn ? Palette.heart : Palette.line, lineWidth: 2))
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(isOn ? .isSelected : [])
                    }
                }
            }
            .padding(.horizontal, Space.l)
            .padding(.bottom, Space.l)
        }
        // Кнопка и подпись всегда видны внизу листа, при любой высоте и размере шрифта.
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: Space.s) {
                Button("Сохранить") { viewModel.saveSleepDraft() }
                    .buttonStyle(PixelButtonStyle())
                    .disabled(!viewModel.isDraftValid || !viewModel.isDraftChanged)
                Text("\(viewModel.partnerName) увидит новое время")
                    .font(Typo.caption)
                    .foregroundStyle(Palette.muted)
                    .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, Space.l)
            .padding(.top, Space.s)
            .padding(.bottom, Space.s)
            .background(Palette.paper)
        }
        .font(Typo.body)
        .foregroundStyle(Palette.ink)
        .background(Palette.paper.ignoresSafeArea())
    }

    private func wheel(title: String, selection: Int, set: @escaping (Int) -> Void) -> some View {
        VStack(spacing: 2) {
            Text(title)
                .font(Typo.caption)
                .foregroundStyle(Palette.muted)
            Picker(title, selection: Binding(get: { selection }, set: set)) {
                ForEach(viewModel.sleepMinuteOptions, id: \.self) { minutes in
                    Text(SleepSchedule.clock(minutes))
                        .font(Typo.bodyBold)
                        .monospacedDigit()
                        .tag(minutes)
                }
            }
            .pickerStyle(.wheel)
            .frame(height: 140)
            .clipped()
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Space.xs)
        .background(RoundedRectangle(cornerRadius: Radius.m).fill(Palette.surface))
        .overlay(RoundedRectangle(cornerRadius: Radius.m).stroke(Palette.ink, lineWidth: 2))
    }
}
