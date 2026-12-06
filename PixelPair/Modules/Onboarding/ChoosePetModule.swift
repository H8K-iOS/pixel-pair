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
    @FocusState private var isNameFocused: Bool

    // Без ScrollView: экран и так помещается, а прокрутка с клавиатурой и анимированными
    // карточками давала лишние перерасчёты лейаута.
    var body: some View {
        VStack(alignment: .leading, spacing: Space.l) {
            VStack(alignment: .leading, spacing: Space.s) {
                Text("Кто будет гостить у вас?")
                    .font(Typo.display(30))
                    .fixedSize(horizontal: false, vertical: true)
                Text("Питомец общий, его увидите вы оба.")
                    .font(Typo.body)
                    .foregroundStyle(Palette.muted)
            }

            // Семь видов: сетка по четыре, как вкладка «Вид» в гардеробе (лукбук).
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Space.s), count: 4), spacing: Space.s) {
                ForEach(PetSpecies.allCases) { species in
                    SpeciesCard(species: species, isSelected: viewModel.selected == species) {
                        isNameFocused = false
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
                    .focused($isNameFocused)
                    .submitLabel(.done)
                    .onSubmit { isNameFocused = false }
                    .autocorrectionDisabled()
                    .ppCard()
            }

            Spacer(minLength: 0)

            Button("Дальше") {
                isNameFocused = false
                viewModel.continueTapped()
            }
            .buttonStyle(PixelButtonStyle())
        }
        .padding(Space.l)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .font(Typo.body)
        .foregroundStyle(Palette.ink)
        .background(Palette.paper.ignoresSafeArea())
        // Клавиатура перекрывает низ, а не сжимает экран: меньше перерасчётов, кнопка «Дальше» под ней.
        .ignoresSafeArea(.keyboard, edges: .bottom)
    }
}

private struct SpeciesCard: View {
    let species: PetSpecies
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Radius.m, style: .continuous)
        Button(action: action) {
            VStack(spacing: Space.xs) {
                Group {
                    if isSelected {
                        AnimatedPetView(species: species, mood: .happy)
                    } else {
                        PetSpriteView(species: species, mood: .idle)
                    }
                }
                .frame(height: 48)
                Text(species.title)
                    .font(Typo.caption)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .padding(.vertical, Space.s)
            .padding(.horizontal, 2)
            .frame(maxWidth: .infinity)
            .background(shape.fill(Palette.surface))
            .overlay(shape.stroke(isSelected ? Palette.heart : Palette.line, lineWidth: isSelected ? 3 : 2))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
