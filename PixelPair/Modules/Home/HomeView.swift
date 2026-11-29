import SwiftUI

struct HomeView: View {
    @ObservedObject var viewModel: HomeViewModel

    var body: some View {
        ScrollView {
            VStack(spacing: Space.m) {
                header
                PetRoomView(species: viewModel.pet.species, mood: viewModel.pet.mood)
                    .frame(height: 210)
                    .ppCard(padding: 0)
                VisitStatusCard(viewModel: viewModel)
                statusCard
                actions
                islandCard
            }
            .padding(Space.m)
        }
        .font(Typo.body)
        .foregroundStyle(Palette.ink)
        .background(Palette.paper.ignoresSafeArea())
        .onAppear { viewModel.refresh() }
        .alert("Dynamic Island",
               isPresented: Binding(get: { viewModel.islandError != nil },
                                    set: { if !$0 { viewModel.islandError = nil } })) {
            Button("Понятно", role: .cancel) {}
        } message: {
            Text(viewModel.islandError ?? "")
        }
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text(viewModel.title)
                    .font(Typo.display(32))
                Text(viewModel.subtitle)
                    .font(Typo.body)
                    .foregroundStyle(Palette.muted)
            }
            Spacer()
            Button(action: viewModel.openSettings) {
                Image(systemName: "gearshape.fill")
                    .font(.title3)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Настройки")
        }
        .padding(.top, Space.s)
    }

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            HStack {
                Text("Настроение").font(Typo.caption).foregroundStyle(Palette.muted)
                Spacer()
                MoodChip(mood: viewModel.pet.mood)
            }
            meter(title: "Сытость", value: viewModel.pet.satiety, color: Palette.sun)
            meter(title: "Любовь", value: viewModel.pet.love, color: Palette.heart)
            if let text = viewModel.lastEventText {
                Text(text)
                    .font(Typo.caption)
                    .foregroundStyle(Palette.muted)
            }
        }
        .ppCard()
    }

    private func meter(title: String, value: Double, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title).font(Typo.bodyBold)
                Spacer()
                Text("\(Int((value * 100).rounded()))%")
                    .font(Typo.caption.monospacedDigit())
                    .foregroundStyle(Palette.muted)
            }
            PixelMeter(value: value, color: color)
                .frame(height: 10)
        }
    }

    private var actions: some View {
        HStack(spacing: Space.s) {
            ForEach(PetAction.allCases, id: \.self) { action in
                let isRecent = viewModel.recentAction == action
                Button {
                    viewModel.perform(action)
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: isRecent ? "checkmark" : action.symbol)
                            .contentTransition(.symbolEffect(.replace))
                            .symbolEffect(.bounce, value: isRecent ? viewModel.pet.lastEvent : nil)
                        Text(isRecent ? action.doneTitle : action.title)
                            .font(Typo.captionBold)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                            .contentTransition(.opacity)
                    }
                    .padding(.vertical, Space.s)
                }
                .buttonStyle(PixelButtonStyle(kind: isRecent ? .accent(color(for: action)) : .secondary))
                .animation(.snappy, value: isRecent)
                .accessibilityValue(isRecent ? "Сделано" : "")
            }
        }
        .padding(.bottom, 4)
        .disabled(!viewModel.canPerformActions)
        .sensoryFeedback(.success, trigger: viewModel.pet.lastEvent)
    }

    private func color(for action: PetAction) -> Color {
        switch action {
        case .feed: return Palette.sun
        case .pet: return Palette.mint
        case .missYou: return Palette.heart
        }
    }

    private var islandCard: some View {
        Toggle(isOn: Binding(get: { viewModel.isIslandOn }, set: { viewModel.setIsland($0) })) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Питомец в Dynamic Island").font(Typo.bodyBold)
                Text("Без острова он будет на экране блокировки")
                    .font(Typo.caption)
                    .foregroundStyle(Palette.muted)
            }
        }
        .tint(Palette.mint)
        .ppCard()
    }
}

/// Комната питомца. В приложении он ходит плавно, в отличие от острова.
struct PetRoomView: View {
    let species: PetSpecies
    let mood: PetMood

    private let spriteSize: CGFloat = 96
    private let speed: Double = 36 // pt/s

    private var walks: Bool { mood == .idle || mood == .happy || mood == .missing }

    var body: some View {
        GeometryReader { geo in
            // Не ставим на паузу, когда кот стоит: он всё равно жуёт, плачет или дышит.
            TimelineView(.animation(minimumInterval: walks ? 1.0 / 12 : 1.0 / 2)) { context in
                let t = context.date.timeIntervalSinceReferenceDate
                let travel = max(1, geo.size.width - spriteSize - Space.l * 2)
                let period = Double(travel) / speed
                let phase = t.truncatingRemainder(dividingBy: period * 2) / period
                let goingRight = phase < 1
                let progress = goingRight ? phase : 2 - phase
                let x = walks ? Space.l + travel * progress : (geo.size.width - spriteSize) / 2

                ZStack(alignment: .topLeading) {
                    Rectangle()
                        .fill(Palette.line)
                        .frame(height: 10)
                        .frame(maxHeight: .infinity, alignment: .bottom)

                    PetSpriteView(species: species,
                                  mood: mood,
                                  frame: Int(t * 2),
                                  walkStep: walks ? Int(t * 4) : nil)
                        .frame(width: spriteSize, height: spriteSize)
                        .scaleEffect(x: walks && !goingRight ? -1 : 1, y: 1)
                        .position(x: x + spriteSize / 2, y: geo.size.height - 10 - spriteSize / 2)

                    if mood == .sleeping {
                        Text("z Z")
                            .font(Typo.display(22))
                            .foregroundStyle(Palette.muted)
                            .position(x: geo.size.width / 2 + spriteSize / 2, y: geo.size.height - spriteSize - 20)
                    }
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel("\(species.title), \(mood.title.lowercased())")
    }
}
