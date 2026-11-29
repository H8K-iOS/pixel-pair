import SwiftUI

@MainActor
final class ChoosePetViewModel: ObservableObject {
    @Published private(set) var selected: PetSpecies = .cat
    @Published var name: String = ""

    var onContinue: ((PetSpecies, String) -> Void)?

    var namePlaceholder: String { selected.suggestedName }
    var resolvedName: String { name.trimmed.isEmpty ? selected.suggestedName : name.trimmed }

    func select(_ species: PetSpecies) {
        selected = species
    }

    func continueTapped() {
        onContinue?(selected, resolvedName)
    }
}

struct ChoosePetView: View {
    @ObservedObject var viewModel: ChoosePetViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                VStack(alignment: .leading, spacing: Space.s) {
                    Text("Кого заведёте?")
                        .font(Typo.display(30))
                    Text("Питомец будет общий: его увидите вы оба.")
                        .font(Typo.body)
                        .foregroundStyle(Palette.muted)
                }

                HStack(spacing: Space.s) {
                    ForEach(PetSpecies.allCases) { species in
                        SpeciesCard(species: species, isSelected: viewModel.selected == species) {
                            viewModel.select(species)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: Space.s) {
                    Text("Имя")
                        .font(Typo.caption)
                        .foregroundStyle(Palette.muted)
                    TextField(viewModel.namePlaceholder, text: $viewModel.name)
                        .font(Typo.bodyBold)
                        .submitLabel(.done)
                        .ppCard()
                }
            }
            .padding(Space.l)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) {
            Button("Дальше") { viewModel.continueTapped() }
                .buttonStyle(PixelButtonStyle())
                .padding(Space.l)
                .background(Palette.paper)
        }
        .foregroundStyle(Palette.ink)
        .background(Palette.paper.ignoresSafeArea())
    }
}

private struct SpeciesCard: View {
    let species: PetSpecies
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Radius.m, style: .continuous)
        Button(action: action) {
            VStack(spacing: Space.s) {
                AnimatedPetView(species: species, mood: isSelected ? .happy : .idle)
                    .frame(height: 64)
                Text(species.title)
                    .font(Typo.bodyBold)
            }
            .padding(.vertical, Space.m)
            .frame(maxWidth: .infinity)
            .background(shape.fill(Palette.surface))
            .overlay(shape.stroke(isSelected ? Palette.heart : Palette.line, lineWidth: isSelected ? 3 : 2))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
