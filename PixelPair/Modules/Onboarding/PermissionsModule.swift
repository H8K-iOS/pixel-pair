import SwiftUI

/// Экран разрешений перед системными запросами (onboarding.md, «Разрешения»; лукбук А5/Б3).
/// Сам запрос уведомлений появится на этапе 3: координатор подставит его в `onAllow`.
@MainActor
final class PermissionsViewModel: ObservableObject {
    let petName: String
    let species: PetSpecies
    /// Пустая строка, если партнёр ещё не присоединился.
    let partnerName: String
    /// Live Activities выключены в Настройках: показываем подсказку и кнопку «Открыть Настройки».
    let areActivitiesDisabled: Bool

    var onAllow: (() -> Void)?
    var onSkip: (() -> Void)?
    var onOpenSettings: (() -> Void)?

    init(petName: String, species: PetSpecies, partnerName: String, areActivitiesDisabled: Bool) {
        self.petName = petName
        self.species = species
        self.partnerName = partnerName
        self.areActivitiesDisabled = areActivitiesDisabled
    }

    var title: String { "Пусть \(petName) будет рядом" }

    var notificationsText: String {
        let who = partnerName.isEmpty ? "партнёр" : partnerName
        return "Чтобы знать, когда \(who) скучает и когда \(petName) приходит в гости"
    }

    var islandText: String {
        areActivitiesDisabled
            ? "\(petName) живёт в Dynamic Island и на экране блокировки. Включи «Live Activity» в Настройках"
            : "\(petName) живёт в острове, пока гостит у тебя"
    }

    func allowTapped() { onAllow?() }
    func skipTapped() { onSkip?() }
    func openSettingsTapped() { onOpenSettings?() }
}

struct PermissionsView: View {
    @ObservedObject var viewModel: PermissionsViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                Text(viewModel.title)
                    .font(Typo.display(30))
                    .fixedSize(horizontal: false, vertical: true)

                row(title: "Уведомления", text: viewModel.notificationsText) {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 20))
                        .foregroundStyle(Palette.heart)
                }

                VStack(alignment: .leading, spacing: Space.s) {
                    row(title: "Dynamic Island", text: viewModel.islandText) {
                        PetSpriteView(species: viewModel.species, mood: .idle)
                    }
                    if viewModel.areActivitiesDisabled {
                        Button("Открыть Настройки") { viewModel.openSettingsTapped() }
                            .buttonStyle(PixelButtonStyle(kind: .secondary))
                            .padding(.bottom, 4)
                    }
                }

                Text("Без разрешений всё тоже работает: останутся виджет и приложение.")
                    .font(Typo.caption)
                    .foregroundStyle(Palette.muted)
            }
            .padding(Space.l)
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: Space.s) {
                Button("Разрешить") { viewModel.allowTapped() }
                    .buttonStyle(PixelButtonStyle())
                Button("Не сейчас") { viewModel.skipTapped() }
                    .buttonStyle(PixelButtonStyle(kind: .secondary))
            }
            .padding(Space.l)
            .background(Palette.paper)
        }
        .font(Typo.body)
        .foregroundStyle(Palette.ink)
        .background(Palette.paper.ignoresSafeArea())
    }

    private func row<Icon: View>(title: String, text: String, @ViewBuilder icon: () -> Icon) -> some View {
        HStack(alignment: .top, spacing: Space.m) {
            icon()
                .frame(width: 28, height: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Typo.bodyBold)
                Text(text)
                    .font(Typo.caption)
                    .foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .ppCard()
    }
}
