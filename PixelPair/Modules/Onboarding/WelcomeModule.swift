import SwiftUI

@MainActor
final class WelcomeViewModel: ObservableObject {
    var onContinue: (() -> Void)?
    var onHaveCode: (() -> Void)?

    func continueTapped() {
        onContinue?()
    }

    func haveCodeTapped() {
        onHaveCode?()
    }
}

struct WelcomeView: View {
    @ObservedObject var viewModel: WelcomeViewModel

    var body: some View {
        VStack(spacing: Space.l) {
            Spacer()
            HStack(alignment: .bottom, spacing: Space.m) {
                AnimatedPetView(species: .cat, mood: .idle)
                    .frame(width: 96, height: 96)
                Image(systemName: "heart.fill")
                    .font(.title)
                    .foregroundStyle(Palette.heart)
                    .padding(.bottom, Space.l)
                AnimatedPetView(species: .bunny, mood: .happy)
                    .frame(width: 96, height: 96)
            }
            VStack(spacing: Space.s) {
                Text("Pixel Pair")
                    .font(Typo.display(44, relativeTo: .largeTitle))
                    .foregroundStyle(Palette.ink)
                Text("Один питомец на двоих. Он гостит то у тебя, то у партнёра и приносит «скучаю».")
                    .font(Typo.body)
                    .foregroundStyle(Palette.muted)
                    .multilineTextAlignment(.center)
            }
            Spacer()
            VStack(spacing: Space.s) {
                Button("Завести питомца") { viewModel.continueTapped() }
                    .buttonStyle(PixelButtonStyle())
                Button("У меня есть код") { viewModel.haveCodeTapped() }
                    .buttonStyle(PixelButtonStyle(kind: .secondary))
            }
        }
        .padding(Space.l)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .font(Typo.body)
        .background(Palette.paper.ignoresSafeArea())
    }
}
