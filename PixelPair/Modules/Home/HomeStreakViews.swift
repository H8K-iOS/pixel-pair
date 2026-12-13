import SwiftUI

// Вью главного экрана для эмоций, ниточки и подарка (лукбук, «Эмоции, виды и гардероб»).
// Логики здесь нет: данные и действия приходят из `HomeViewModel`.

/// Чип «12 дней» в углу комнаты. По тапу — лист «Ниточка».
struct ThreadChip: View {
    let text: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                ThreadIcon().frame(width: 10, height: 12)
                Text(text)
                    .font(Typo.smallBold)
                    .monospacedDigit()
            }
            .foregroundStyle(Palette.ink)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Capsule().fill(Palette.paper))
            .overlay(Capsule().stroke(Palette.ink, lineWidth: 2))
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Ниточка: \(text)")
        .accessibilityHint("Открывает подробности")
    }
}

/// Вешалка в углу комнаты: вход в гардероб (D18).
struct HangerButton: View {
    /// Есть неполученный подарок за веху: красная точка.
    var hasGift: Bool = false
    /// Не используется: плашка сама контрастна. Оставлено для совместимости вызова.
    var onDark: Bool = false
    let action: () -> Void

    private static let sprite = PixelSprite(rows: [
        "......oo......",
        ".....o..o.....",
        "........o.....",
        ".......o......",
        "......oo......",
        ".....o..o.....",
        "...oo....oo...",
        ".oo........oo.",
        "oooooooooooooo",
    ])

    var body: some View {
        // Плашка как у ниточки: свой фон и обводка, поэтому видна на любой сцене и в любой теме.
        // (Раньше вешалка рисовалась цветом текста и пропадала на светлой стене в тёмной теме.)
        Button(action: action) {
            HStack(spacing: 6) {
                PixelSpriteView(sprite: Self.sprite, palette: SpritePalette(colors: [.outline: Palette.ink]))
                    .frame(width: 18, height: 12)
                Text("Гардероб")
                    .font(Typo.smallBold)
            }
            .foregroundStyle(Palette.ink)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Capsule().fill(Palette.paper))
            .overlay(Capsule().stroke(Palette.ink, lineWidth: 2))
            .overlay(alignment: .topTrailing) {
                if hasGift {
                    Circle().fill(Palette.heart)
                        .frame(width: 10, height: 10)
                        .overlay(Circle().stroke(Palette.paper, lineWidth: 2))
                        .offset(x: 3, y: -3)
                }
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(hasGift ? "Гардероб, есть подарок" : "Гардероб")
    }
}

/// Ряд эмоций над кнопками: «Скучаю» и пять эмоций. Открывается долгим нажатием на «Скучаю» или «…».
struct EmotionPicker: View {
    let species: PetSpecies
    /// Имя партнёра для подписи «Передать: Макс» (без склонения имени, решение D10).
    var partnerName: String = ""
    let emotions: [EmotionInfo]
    /// Только что отправленная эмоция: на кнопке галочка.
    let sent: PetEmotion?
    let onMissYou: () -> Void
    let onSend: (PetEmotion) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            // Подсказка: эмоции уходят партнёру, а не питомцу.
            Text(partnerName.isEmpty ? "Передать партнёру" : "Передать: \(partnerName)")
                .font(Typo.captionBold)
                .foregroundStyle(Palette.muted)
                .padding(.horizontal, 8)
                .padding(.top, 4)
                .accessibilityHidden(true)
        HStack(spacing: 2) {
            cell(title: PetAction.missYou.title, isSent: false, action: onMissYou) {
                // Как в острове: розовое сердце на полупрозрачном круге, эмоции — на сплошном цветном.
                Image(systemName: "heart.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Palette.heart)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Palette.heart.opacity(0.14)))
            }
            ForEach(emotions) { info in
                cell(title: info.title, isSent: sent == info.emotion, action: { onSend(info.emotion) }) {
                    EmotionIcon(emotion: info.emotion, size: 30)
                }
            }
        }
        }
        .padding(4)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Palette.surface))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Palette.ink, lineWidth: 2))
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Palette.ink).offset(y: 4))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(partnerName.isEmpty ? "Эмоции для партнёра" : "Эмоции для: \(partnerName)")
    }

    private func cell<Icon: View>(title: String, isSent: Bool, action: @escaping () -> Void,
                                  @ViewBuilder icon: () -> Icon) -> some View {
        Button(action: action) {
            VStack(spacing: 2) {
                ZStack {
                    icon()
                    if isSent {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(Palette.mint)
                            .background(Circle().fill(Palette.surface))
                            .offset(x: 12, y: -12)
                    }
                }
                .frame(width: 30, height: 30)
                Text(title)
                    .font(Typo.small)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .frame(maxWidth: .infinity, minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(Palette.ink)
        .accessibilityLabel(title)
        .accessibilityValue(isSent ? "Отправлено" : "")
    }
}

/// Плашка над кнопками: подарок за веху ждёт выбора.
struct RewardCard: View {
    let title: String
    let species: PetSpecies
    let outfit: Outfit
    let action: () -> Void

    var body: some View {
        HStack(spacing: Space.s) {
            AnimatedPetView(species: species, mood: .happy, emotion: .surprised, outfit: outfit)
                .frame(width: 40, height: 40)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Typo.bodyBold)
                Text("Выберите обновку для пары")
                    .font(Typo.caption)
                    .foregroundStyle(Palette.muted)
            }
            Spacer(minLength: 0)
            Button("Выбрать", action: action)
                .buttonStyle(PixelButtonStyle(kind: .primary))
                .frame(width: 112)
                .padding(.bottom, 4)
        }
        .ppCard(padding: Space.s)
    }
}

/// Лист «Ниточка»: длина, лучший результат, 14 дней точками, выходные и до подарка.
/// Кто пропустил день, не показываем (streaks.md).
struct ThreadSheet: View {
    let daysText: String
    let best: Int
    let recent: [StreakRecord]
    let freezes: Int
    let daysToGift: Int?
    let todayText: String
    let isCountedToday: Bool
    let hasGift: Bool
    let onGift: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.m) {
                HStack(spacing: Space.s) {
                    ThreadIcon().frame(width: 16, height: 20)
                    Text("Ниточка: \(daysText)")
                        .font(Typo.display(26))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text("Лучший результат — \(StreakUI.days(best))")
                    .font(Typo.caption)
                    .foregroundStyle(Palette.muted)

                dots

                row(title: "Выходные в запасе") {
                    HStack(spacing: 4) {
                        ForEach(0..<2, id: \.self) { index in
                            DayOffMark(isOn: index < freezes)
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(freezes) из 2")
                }
                if let daysToGift, daysToGift > 0 {
                    row(title: "До подарка") {
                        Text("ещё \(StreakUI.days(daysToGift))").font(Typo.bodyBold)
                    }
                }

                Text(todayText)
                    .font(Typo.bodyBold)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(RoundedRectangle(cornerRadius: Radius.s).fill(isCountedToday ? Palette.mint.opacity(0.18) : Palette.heart.opacity(0.12)))

                if hasGift {
                    Button("Выбрать подарок", action: onGift)
                        .buttonStyle(PixelButtonStyle())
                        .padding(.bottom, 4)
                }

                Text("Любой жест засчитывает день: «Скучаю», эмоция, передача, еда или ласка. День идёт от пробуждения до пробуждения. Если день пропущен, питомец берёт выходной, и ниточка цела.")
                    .font(Typo.caption)
                    .foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(Space.l)
        }
        .font(Typo.body)
        .foregroundStyle(Palette.ink)
        .background(Palette.paper.ignoresSafeArea())
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    /// Последние 14 дней: засчитан — сердечный квадрат, выходной — «z», пусто — пунктир.
    private var dots: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 6) {
            ForEach(Array(recent.suffix(14).enumerated()), id: \.offset) { _, record in
                DayDot(result: record.result)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Последние дни: засчитано \(recent.suffix(14).filter { $0.result == .counted }.count) из \(min(recent.count, 14))")
    }

    private func row<Value: View>(title: String, @ViewBuilder value: () -> Value) -> some View {
        HStack {
            Text(title)
            Spacer()
            value()
        }
        .padding(.vertical, Space.xs)
        .overlay(alignment: .bottom) { Rectangle().fill(Palette.line).frame(height: 2) }
    }
}

private struct DayDot: View {
    let result: StreakRecord.Result

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 4, style: .continuous)
        Group {
            switch result {
            case .counted:
                shape.fill(Palette.heart)
            case .dayOff:
                DayOffMark(isOn: true)
            case .missed:
                shape.strokeBorder(Palette.line, style: StrokeStyle(lineWidth: 2, dash: [3, 2]))
            }
        }
        .frame(height: 22)
    }
}

/// Выходной: «z» на сером, питомец спит. Без снежинок и огня.
private struct DayOffMark: View {
    let isOn: Bool

    var body: some View {
        Text("z")
            .font(Typo.smallBold)
            .foregroundStyle(isOn ? Palette.ink : Palette.muted.opacity(0.5))
            .frame(width: 22, height: 22)
            .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Palette.line.opacity(isOn ? 1 : 0.4)))
    }
}

/// Подарок за веху (D19): 1 из 2 вещей. Выбирает тот, кто открыл первым.
struct RewardSheet: View {
    let milestone: Int
    let species: PetSpecies
    let outfit: Outfit
    let choices: [AccessoryInfo]
    let onClaim: (AccessoryID) -> Void

    @State private var selected: AccessoryID?

    var body: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            Text("Ниточка: \(StreakUI.days(milestone))")
                .font(Typo.display(26))
            Text(choices.count > 1
                 ? "Подарок для пары. Выберите одну вещь, она останется навсегда."
                 : "Подарок для пары. Вещь останется навсегда.")
                .font(Typo.body)
                .foregroundStyle(Palette.muted)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: Space.s) {
                ForEach(choices) { info in
                    let isSelected = current == info.id
                    Button { selected = info.id } label: {
                        VStack(spacing: Space.xs) {
                            AnimatedPetView(species: species, mood: .idle, outfit: wearing(info))
                                .frame(width: 72, height: 72)
                            Text(info.title).font(Typo.caption)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, Space.s)
                        .background(RoundedRectangle(cornerRadius: Radius.m).fill(Palette.surface))
                        .overlay(RoundedRectangle(cornerRadius: Radius.m)
                            .stroke(isSelected ? Palette.heart : Palette.line, lineWidth: isSelected ? 3 : 2))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }

            if let id = current, let info = id.info {
                Button("Выбрать \(info.titleLower)") { onClaim(id) }
                    .buttonStyle(PixelButtonStyle())
                    .padding(.bottom, 4)
            }

            Text("Выбирает тот, кто открыл первым. Второй увидит выбор")
                .font(Typo.caption)
                .foregroundStyle(Palette.muted)
                .frame(maxWidth: .infinity)
                .multilineTextAlignment(.center)
            Spacer(minLength: 0)
        }
        .padding(Space.l)
        .font(Typo.body)
        .foregroundStyle(Palette.ink)
        .background(Palette.paper.ignoresSafeArea())
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
    }

    private var current: AccessoryID? { selected ?? choices.first?.id }

    /// Примерка подарка поверх того, что уже надето.
    private func wearing(_ info: AccessoryInfo) -> Outfit {
        var result = outfit
        result[info.slot] = info.id
        return result
    }
}
