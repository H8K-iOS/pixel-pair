import SwiftUI

/// Временная карточка визита для этапа 0: где питомец, таймер, «Отправить», код приглашения.
/// Финальный вид рисует ui-designer: берёт данные из `HomeViewModel` (visit, isPetWithMe,
/// endsAt, canSendToPartner, sendToPartner(), isWaitingForPartner, inviteCode).
struct VisitStatusCard: View {
    @ObservedObject var viewModel: HomeViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            Text(viewModel.visitStatusText)
                .font(Typo.bodyBold)

            if viewModel.isWaitingForPartner, let code = viewModel.inviteCode {
                HStack {
                    Text(code)
                        .font(Typo.codeInline)
                        .kerning(3)
                        .textSelection(.enabled)
                    Spacer()
                    ShareLink(item: viewModel.inviteShareText) {
                        Image(systemName: "square.and.arrow.up")
                    }
                    .accessibilityLabel("Отправить приглашение")
                }
            } else if let endsAt = viewModel.endsAt, endsAt > .now {
                HStack(spacing: 4) {
                    Text(viewModel.isPetWithMe ? "Уйдёт сам через" : "Вернётся через")
                    Text(timerInterval: Date.now...endsAt, countsDown: true)
                        .monospacedDigit()
                }
                .font(Typo.caption)
                .foregroundStyle(Palette.muted)
            }

            if viewModel.canSendToPartner {
                Button("Отправить в гости: \(viewModel.partnerName)") { viewModel.sendToPartner() }
                    .buttonStyle(PixelButtonStyle(kind: .secondary))
                    .padding(.top, Space.xs)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .ppCard()
    }
}
