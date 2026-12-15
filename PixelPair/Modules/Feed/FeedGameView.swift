import SwiftUI

/// Экран игры кормления (D22): фон — сцена пары, питомец в своей одежде, шкала сытости сверху.
/// Все кнопки в нижних двух третях экрана, кроме «Пропустить» справа вверху (как в спецификации).
struct FeedGameView: View {
    @ObservedObject var viewModel: FeedGameViewModel

    /// Размер питомца в поле игры.
    private let petSize: CGFloat = 72

    var body: some View {
        ZStack {
            SceneView(scene: viewModel.scene, isNight: viewModel.isNight, pixel: 5)
                .ignoresSafeArea()
                .accessibilityHidden(true)

            VStack(spacing: Space.m) {
                header
                field
                bottom
            }
            .padding(.horizontal, Space.m)
            .padding(.bottom, Space.m)
        }
        .animation(.snappy, value: viewModel.phase)
    }

    // MARK: Шапка: шкала и «Пропустить»

    private var header: some View {
        HStack(alignment: .center, spacing: Space.s) {
            SatietyBar(satiety: viewModel.shownSatiety, isFull: viewModel.isShownFull)
                .padding(.horizontal, Space.s)
                .padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: Radius.s, style: .continuous).fill(Palette.surface))
            Spacer(minLength: 0)
            if viewModel.canSkip {
                Button("Пропустить", action: viewModel.skip)
                    .font(Typo.captionBold)
                    .foregroundStyle(Palette.ink)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44)
                    .background(Capsule().fill(Palette.surface))
                    .overlay(Capsule().stroke(Palette.ink, lineWidth: 2))
                    .accessibilityHint("Покормить сразу, без игры")
            }
        }
        .padding(.top, Space.s)
    }

    // MARK: Поле

    private var field: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let height = proxy.size.height
            let petY = height - petSize / 2
            ZStack(alignment: .topLeading) {
                if let bowl = viewModel.bowlGame {
                    bowlScene(bowl, width: width, petY: petY)
                } else if let game = viewModel.catchGame, viewModel.phase == .playing {
                    ForEach(game.drops.filter { $0.state == .falling }) { drop in
                        if let y = drop.y(at: game.time) {
                            treat(drop)
                                .position(x: drop.x * width, y: y * (petY - petSize / 2))
                        }
                    }
                    pet(at: game.petX * width, y: petY)
                    if let last = viewModel.lastCatch, game.time - last.drop.land < 0.6 {
                        Text(last.caught ? (last.drop.isFavorite ? "\(viewModel.favorite.title)!" : "Ням!") : "плюх")
                            .font(last.caught ? Typo.display(18) : Typo.caption)
                            .foregroundStyle(last.caught ? Palette.ink : Palette.muted)
                            .padding(.horizontal, 8)
                            .background(Capsule().fill(Palette.surface.opacity(0.9)))
                            .position(x: (last.caught ? game.petX : last.drop.x) * width, y: petY - petSize)
                            .transition(.opacity)
                    }
                } else {
                    pet(at: width / 2, y: petY)
                }
            }
            .frame(width: width, height: height)
            .contentShape(Rectangle())
            // Палец в любом месте поля: питомец бежит за ним по горизонтали.
            .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                viewModel.moveFinger(to: value.location.x / max(width, 1))
            })
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(viewModel.phase == .playing ? "Поле игры, веди пальцем" : viewModel.petName)
        }
    }

    private func treat(_ drop: CatchGame.Drop) -> some View {
        FeedArt.view(drop.sprite)
            .frame(width: 36, height: 36)
            // Любимое лакомство с лёгким мерцанием.
            .opacity(drop.isFavorite ? 0.75 + 0.25 * sin((viewModel.catchGame?.time ?? 0) * 8) : 1)
    }

    private func pet(at x: CGFloat, y: CGFloat) -> some View {
        PetSpriteView(species: viewModel.species, mood: viewModel.petMood, emotion: viewModel.petEmotion,
                      outfit: viewModel.outfit)
            .frame(width: petSize, height: petSize)
            .position(x: x, y: y)
            .allowsHitTesting(false)
    }

    // MARK: «Собери миску»

    /// Питомец, перед ним миска с уже выбранными продуктами, над ним реакция на последний.
    private func bowlScene(_ bowl: BowlGame, width: CGFloat, petY: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            pet(at: width / 2 - 40, y: petY)
            FeedArt.view("bowl\(min(bowl.picks.count, BowlGame.picksNeeded))")
                .frame(width: 96, height: 48)
                .position(x: width / 2 + 48, y: petY + 8)
                .accessibilityLabel("В миске: \(bowl.picks.map(FeedCatalog.title).joined(separator: ", "))")
            if viewModel.phase == .playing, let reaction = viewModel.lastReaction {
                Text(reaction == .sparkle ? "✦ ✦" : "хм")
                    .font(reaction == .sparkle ? Typo.display(18) : Typo.caption)
                    .foregroundStyle(reaction == .sparkle ? Palette.sun : Palette.muted)
                    .padding(.horizontal, 8)
                    .background(Capsule().fill(Palette.surface.opacity(0.9)))
                    .position(x: width / 2 - 40, y: petY - petSize)
                    .id(bowl.picks.count)
                    .transition(.scale.combined(with: .opacity))
            }
        }
    }

    /// Сетка 2 × 3 продуктов: тап кладёт в миску, выбранные гаснут.
    private func bowlGrid(_ bowl: BowlGame) -> some View {
        VStack(spacing: Space.s) {
            HStack {
                Text("В миске \(bowl.picks.count) из \(BowlGame.picksNeeded)")
                Spacer()
                Text("\(Int(bowl.timeLeft.rounded(.up))) с")
                    .monospacedDigit()
            }
            .font(Typo.captionBold)
            .foregroundStyle(Palette.muted)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Space.s), count: 3), spacing: Space.s) {
                ForEach(bowl.foods, id: \.self) { food in
                    let isPicked = bowl.picks.contains(food)
                    Button { viewModel.pick(food) } label: {
                        VStack(spacing: 2) {
                            FeedArt.view(food).frame(width: 40, height: 40)
                            Text(FeedCatalog.title(food)).font(Typo.small).lineLimit(1).minimumScaleFactor(0.8)
                        }
                        .frame(maxWidth: .infinity, minHeight: 72)
                    }
                    .buttonStyle(PixelButtonStyle(kind: .secondary))
                    .disabled(isPicked)
                    .opacity(isPicked ? 0.4 : 1)
                    .accessibilityValue(isPicked ? "В миске" : "")
                }
            }
        }
        .ppCard()
    }

    // MARK: Низ: карточка, отсчёт, итог

    @ViewBuilder
    private var bottom: some View {
        switch viewModel.phase {
        case .card:
            VStack(alignment: .leading, spacing: Space.s) {
                Text(viewModel.game.title).font(Typo.display(22))
                Text(viewModel.game.rules).font(Typo.body)
                Button("Играть", action: viewModel.play)
                    .buttonStyle(PixelButtonStyle(kind: .primary))
                    .padding(.top, Space.s)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .ppCard()
        case .countdown(let n):
            Text(n > 0 ? "\(n)" : "Поехали!")
                .font(Typo.display(n > 0 ? 56 : 32))
                .foregroundStyle(Palette.ink)
                .frame(maxWidth: .infinity, minHeight: 120)
                .ppCard()
                .contentTransition(.numericText(countsDown: true))
                .accessibilityAddTraits(.updatesFrequently)
        case .playing:
            if let bowl = viewModel.bowlGame {
                bowlGrid(bowl)
            }
        case .result(let summary):
            VStack(alignment: .leading, spacing: Space.s) {
                Text(summary.title).font(Typo.display(20))
                    .fixedSize(horizontal: false, vertical: true)
                if let detail = summary.detail {
                    Text(detail).font(Typo.body).foregroundStyle(Palette.muted)
                }
                Button("Готово", action: viewModel.done)
                    .buttonStyle(PixelButtonStyle(kind: .primary))
                    .padding(.top, Space.s)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .ppCard()
        }
    }
}
