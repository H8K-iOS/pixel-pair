import SwiftUI

@MainActor
final class WelcomeViewModel: ObservableObject {
    var onContinue: (() -> Void)?

    func continueTapped() {
        onContinue?()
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
                Text("Один питомец на двоих. Он живёт в Dynamic Island, а заботитесь о нём вы вдвоём.")
                    .font(Typo.body)
                    .foregroundStyle(Palette.muted)
                    .multilineTextAlignment(.center)
            }
            Spacer()
            Button("Завести питомца") { viewModel.continueTapped() }
                .buttonStyle(PixelButtonStyle())
        }
        .padding(Space.l)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .font(Typo.body)
        .background(Palette.paper.ignoresSafeArea())
    }
}
