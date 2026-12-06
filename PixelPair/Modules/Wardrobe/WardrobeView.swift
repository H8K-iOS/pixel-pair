import SwiftUI

/// Временный экран гардероба, чтобы фича работала на моке. Финальный вид рисует ui-designer
/// по `docs/wardrobe.md`, данные и действия — в `WardrobeViewModel`.
/// Важно для замены: при уходе с экрана вызвать `viewModel.commit()` (здесь — в `onDisappear`).
struct WardrobeView: View {
    @ObservedObject var viewModel: WardrobeViewModel

    var body: some View {
        VStack(spacing: Space.m) {
            PetSpriteView(species: viewModel.shownSpecies, mood: viewModel.shownMood)
                .frame(width: 120, height: 120)
                .padding(.top, Space.m)
            Picker("Раздел", selection: $viewModel.tab) {
                ForEach(WardrobeViewModel.Tab.allCases) { tab in
                    Text(tab.title).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, Space.m)

            List {
                if let slot = viewModel.tab.slot {
                    ForEach(viewModel.items(in: slot)) { item in
                        Button { viewModel.toggle(item) } label: {
                            HStack {
                                Text(item.info.title)
                                Spacer()
                                if item.isWorn { Image(systemName: "checkmark") }
                                if !item.isUnlocked {
                                    Text(item.lockCaption ?? "").font(Typo.caption).foregroundStyle(Palette.muted)
                                    Image(systemName: "lock.fill")
                                }
                            }
                        }
                        .disabled(!item.isUnlocked || !item.fits)
                    }
                } else {
                    ForEach(viewModel.speciesItems) { item in
                        Button { viewModel.preview(item.info.species) } label: {
                            HStack {
                                Text(item.info.title)
                                Spacer()
                                if item.isCurrent { Image(systemName: "checkmark") }
                                if item.isPreviewed { Text("примерка").font(Typo.caption) }
                            }
                        }
                    }
                    if viewModel.previewSpecies != nil {
                        Button("Готово") { viewModel.doneWithSpecies() }
                    }
                }
                ForEach(viewModel.pendingMilestones, id: \.self) { milestone in
                    Section("Подарок за \(milestone) дней") {
                        ForEach(viewModel.rewardChoices(for: milestone)) { info in
                            Button(info.title) { viewModel.claim(milestone: milestone, accessory: info.id) }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
        }
        .font(Typo.body)
        .background(Palette.paper.ignoresSafeArea())
        .confirmationDialog(viewModel.speciesConfirmText ?? "", isPresented: $viewModel.isConfirmingSpecies,
                            titleVisibility: .visible) {
            Button("Сменить") { viewModel.confirmSpecies() }
            Button("Отмена", role: .cancel) { viewModel.cancelSpecies() }
        }
        .onDisappear { viewModel.commit() }
    }
}
