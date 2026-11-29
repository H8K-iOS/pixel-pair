import SwiftUI
import WidgetKit

struct PetEntry: TimelineEntry {
    let date: Date
    let pet: Pet?
    let partnerName: String
    /// Пара целиком: у кого питомец, до какого времени визит, ждём ли партнёра.
    var pair: PairState?

    var isPetWithMe: Bool { pair?.isPetWithMe ?? false }
    var visitEndsAt: Date? { pair?.visit?.endsAt }

    static let sample = PetEntry(date: .now,
                                 pet: Pet(name: "Мурка", species: .cat, satiety: 0.6, love: 0.9, mood: .happy),
                                 partnerName: "Аня")
}

struct PetProvider: TimelineProvider {
    func placeholder(in context: Context) -> PetEntry { .sample }

    func getSnapshot(in context: Context, completion: @escaping (PetEntry) -> Void) {
        completion(context.isPreview ? .sample : entry(at: .now, from: SharedStore.shared.pairState))
    }

    /// Шесть записей на шесть часов вперёд: настроение и визиты меняются без запуска приложения.
    /// Автопереход визита предсказываем той же логикой, что и сервер (`PetEngine.refreshed`).
    func getTimeline(in context: Context, completion: @escaping (Timeline<PetEntry>) -> Void) {
        let now = Date()
        let pair = SharedStore.shared.pairState
        var dates = (0..<6).map { now.addingTimeInterval(Double($0) * 3600) }
        if let endsAt = pair?.visit?.endsAt, endsAt > now { dates.append(endsAt.addingTimeInterval(1)) }
        let entries = dates.sorted().map { entry(at: $0, from: pair) }
        completion(Timeline(entries: entries, policy: .atEnd))
    }

    private func entry(at date: Date, from pair: PairState?) -> PetEntry {
        let refreshed = pair.map { PetEngine.refreshed($0, now: date) }
        return PetEntry(date: date,
                        pet: refreshed?.pet,
                        partnerName: refreshed?.partnerName ?? "",
                        pair: refreshed)
    }
}

struct PetWidget: Widget {
    let kind = "PetWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: PetProvider()) { entry in
            PetWidgetView(entry: entry)
                .font(Typo.body)
                .containerBackground(Palette.paper, for: .widget)
        }
        .configurationDisplayName("Питомец")
        .description("Ваш общий питомец и быстрые действия.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct PetWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: PetEntry

    var body: some View {
        if let pet = entry.pet {
            switch family {
            case .systemMedium: medium(pet)
            default: small(pet)
            }
        } else {
            Text("Заведите питомца в приложении")
                .font(Typo.caption)
                .foregroundStyle(Palette.muted)
                .multilineTextAlignment(.center)
        }
    }

    private func small(_ pet: Pet) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            IslandAnimatedSprite(species: pet.species, mood: pet.mood, size: 80)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            Text(pet.name)
                .font(Typo.display(16))
                .foregroundStyle(Palette.ink)
            PixelMeter(value: pet.love, color: Palette.heart, segments: 8)
                .frame(height: 6)
        }
    }

    private func medium(_ pet: Pet) -> some View {
        HStack(spacing: Space.m) {
            IslandAnimatedSprite(species: pet.species, mood: pet.mood, size: 104)
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(pet.name).font(Typo.display(18))
                    Spacer()
                    Text(pet.mood.title).font(Typo.caption).foregroundStyle(Palette.muted)
                }
                PixelMeter(value: pet.satiety, color: Palette.sun).frame(height: 6)
                PixelMeter(value: pet.love, color: Palette.heart).frame(height: 6)
                PetActionButtons(size: 32, tint: Palette.ink)
            }
            .foregroundStyle(Palette.ink)
        }
    }
}
