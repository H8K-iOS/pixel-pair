import SwiftUI

/// Гардероб (D18, лукбук «Эмоции, виды и гардероб»): превью, вкладки «Вид», «Голова», «Шея».
/// Вещи меняются сразу в превью, вид — по «Сменить вид» с подтверждением.
/// Итог уходит на сервер при уходе с экрана (`viewModel.commit()` в `onDisappear`).
struct WardrobeView: View {
    @ObservedObject var viewModel: WardrobeViewModel
    @State private var rewardMilestone: Int?

    var body: some View {
        ScrollView {
            VStack(spacing: Space.m) {
                stage
                if let milestone = viewModel.pendingMilestones.first {
                    RewardCard(title: "Ниточка: \(StreakUI.days(milestone))",
                               species: viewModel.shownSpecies,
                               outfit: viewModel.shownOutfit) { rewardMilestone = milestone }
                } else if let note = viewModel.partnerRewardNote {
                    Text(note)
                        .font(Typo.caption)
                        .foregroundStyle(Palette.muted)
                }
                PixelSegmented(selection: $viewModel.tab)
                if let slot = viewModel.tab.slot {
                    itemsGrid(slot)
                } else if viewModel.tab == .place {
                    placeList
                } else {
                    speciesGrid
                }
            }
            .padding(Space.m)
        }
        .font(Typo.body)
        .foregroundStyle(Palette.ink)
        .background(Palette.paper.ignoresSafeArea())
        .alert(confirmTitle, isPresented: $viewModel.isConfirmingSpecies) {
            Button("Отмена", role: .cancel) { viewModel.cancelSpecies() }
            Button("Сменить") { viewModel.confirmSpecies() }
        } message: {
            Text(confirmMessage)
        }
        .sheet(item: Binding(get: { rewardMilestone.map(Milestone.init) }, set: { rewardMilestone = $0?.value })) { item in
            RewardSheet(milestone: item.value,
                        species: viewModel.shownSpecies,
                        outfit: viewModel.shownOutfit,
                        choices: viewModel.rewardChoices(for: item.value)) { accessory in
                viewModel.claim(milestone: item.value, accessory: accessory)
                rewardMilestone = nil
            }
        }
        .onDisappear { viewModel.commit() }
    }

    /// Временный список сцен: финальную вкладку «Место» верстает ui-designer (`WardrobeViewModel.places`).
    private var placeList: some View {
        VStack(spacing: Space.s) {
            ForEach(viewModel.places) { item in
                Button { viewModel.selectPlace(item) } label: {
                    HStack {
                        Text(item.scene.title).font(Typo.bodyBold)
                        Spacer()
                        if item.isCurrent { Image(systemName: "checkmark") }
                        if let caption = item.lockCaption {
                            Text(caption).font(Typo.caption).foregroundStyle(Palette.muted)
                            Image(systemName: "lock.fill")
                        }
                    }
                    .ppCard()
                }
                .buttonStyle(.plain)
                .disabled(!item.isUnlocked)
            }
        }
    }

    private struct Milestone: Identifiable {
        let value: Int
        var id: Int { value }
    }

    // MARK: Превью

    private var stage: some View {
        AnimatedPetView(species: viewModel.shownSpecies, mood: .idle, outfit: viewModel.shownOutfit)
            .frame(width: 112, height: 112)
            .frame(maxWidth: .infinity)
            .frame(height: 150)
            .background(RoundedRectangle(cornerRadius: Radius.m, style: .continuous).fill(Palette.surface))
            .overlay(RoundedRectangle(cornerRadius: Radius.m, style: .continuous).stroke(Palette.ink, lineWidth: 2))
            .overlay(alignment: .bottom) {
                if viewModel.previewSpecies != nil {
                    Text("Примерка")
                        .font(Typo.smallBold)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Palette.sun))
                        .padding(.bottom, Space.s)
                }
            }
            .accessibilityElement()
            .accessibilityLabel(stageLabel)
    }

    private var stageLabel: String {
        let worn = viewModel.shownOutfit.items.compactMap { $0.info?.title.lowercased() }
        return ([viewModel.petName, viewModel.shownSpecies.title.lowercased()] + worn).joined(separator: ", ")
    }

    // MARK: Вид

    private var speciesGrid: some View {
        VStack(spacing: Space.m) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Space.s), count: 4), spacing: Space.s) {
                ForEach(viewModel.speciesItems) { item in
                    let isSelected = viewModel.previewSpecies.map { $0 == item.info.species } ?? item.isCurrent
                    WardrobeCell(title: item.info.title, isSelected: isSelected, isLocked: false) {
                        PetSpriteView(species: item.info.species, mood: .idle, outfit: viewModel.shownOutfit)
                    } action: {
                        viewModel.preview(item.info.species)
                    }
                    .disabled(!viewModel.canEdit)
                }
            }
            if viewModel.previewSpecies != nil {
                Button("Сменить вид") { viewModel.doneWithSpecies() }
                    .buttonStyle(PixelButtonStyle())
                    .padding(.bottom, 4)
            }
            footnote("Примерка. Имя, одежда и ниточка сохранятся")
        }
    }

    private var confirmTitle: String {
        guard let info = viewModel.previewSpecies?.info else { return "" }
        return "\(viewModel.petName) станет \(info.titleInstrumental)"
    }

    private var confirmMessage: String {
        let partner = viewModel.partnerName.isEmpty ? "Партнёр" : viewModel.partnerName
        return "\(partner) тоже это увидит. Имя, одежда и ниточка сохранятся."
    }

    // MARK: Вещи

    private func itemsGrid(_ slot: AccessorySlot) -> some View {
        VStack(spacing: Space.m) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Space.s), count: 3), spacing: Space.s) {
                ForEach(viewModel.items(in: slot)) { item in
                    WardrobeCell(title: item.isUnlocked ? item.info.title : (item.lockCaption ?? item.info.title),
                                 isSelected: item.isWorn,
                                 isLocked: !item.isUnlocked) {
                        PetSpriteView(species: viewModel.shownSpecies, mood: .idle, outfit: trying(item))
                    } action: {
                        viewModel.toggle(item)
                    }
                    .disabled(!viewModel.canEdit || !item.isUnlocked || !item.fits)
                    .accessibilityLabel(item.info.title)
                    .accessibilityValue(item.isUnlocked ? (item.isWorn ? "Надето" : "") : (item.lockCaption ?? "Закрыто"))
                }
            }
            footnote("Повторный тап снимает вещь")
        }
    }

    /// Вещь в ячейке поверх остальной одежды.
    private func trying(_ item: WardrobeViewModel.Item) -> Outfit {
        var outfit = viewModel.shownOutfit
        outfit[item.info.slot] = item.id
        return outfit
    }

    private func footnote(_ text: String) -> some View {
        Text(text)
            .font(Typo.caption)
            .foregroundStyle(Palette.muted)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
    }
}

/// Ячейка гардероба: питомец в вещи и подпись. Выбранная — с сердечной рамкой, закрытая — серая с замком.
private struct WardrobeCell<Sprite: View>: View {
    let title: String
    let isSelected: Bool
    let isLocked: Bool
    @ViewBuilder let sprite: () -> Sprite
    let action: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Radius.s + 2, style: .continuous)
        Button(action: action) {
            VStack(spacing: 2) {
                sprite()
                    .frame(width: 44, height: 44)
                    .grayscale(isLocked ? 1 : 0)
                    .opacity(isLocked ? 0.45 : 1)
                HStack(spacing: 2) {
                    if isLocked {
                        Image(systemName: "lock.fill").font(.system(size: 10, weight: .bold))
                    }
                    Text(title)
                        .font(Typo.small)
                        .lineLimit(2)
                        .minimumScaleFactor(0.75)
                        .multilineTextAlignment(.center)
                }
                .foregroundStyle(isLocked ? Palette.muted : Palette.ink)
            }
            .padding(.vertical, Space.s)
            .padding(.horizontal, 2)
            .frame(maxWidth: .infinity, minHeight: 88)
            .background(shape.fill(Palette.surface))
            .overlay(shape.stroke(isSelected ? Palette.heart : Palette.line, lineWidth: isSelected ? 3 : 2))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Пиксельные вкладки «Вид / Голова / Шея» (как `.seg` в лукбуке).
private struct PixelSegmented: View {
    @Binding var selection: WardrobeViewModel.Tab

    var body: some View {
        HStack(spacing: 0) {
            ForEach(WardrobeViewModel.Tab.allCases) { tab in
                let isOn = selection == tab
                Button { selection = tab } label: {
                    Text(tab.title)
                        .font(Typo.captionBold)
                        .foregroundStyle(isOn ? Palette.paper : Palette.ink)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(isOn ? Palette.ink : Color.clear)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isOn ? [.isSelected, .isButton] : .isButton)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: Radius.s, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Radius.s, style: .continuous).stroke(Palette.ink, lineWidth: 2))
    }
}
