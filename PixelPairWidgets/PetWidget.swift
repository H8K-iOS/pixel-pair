import SwiftUI
import WidgetKit

struct PetEntry: TimelineEntry {
    let date: Date
    let pet: Pet?
    let partnerName: String

    static let sample = PetEntry(date: .now,
                                 pet: Pet(name: "Мурка", species: .cat, satiety: 0.6, love: 0.9, mood: .happy),
                                 partnerName: "Аня")
}

struct PetProvider: TimelineProvider {
    func placeholder(in context: Context) -> PetEntry { .sample }

    func getSnapshot(in context: Context, completion: @escaping (PetEntry) -> Void) {
        completion(context.isPreview ? .sample : entry(at: .now))
    }

    /// Шесть записей на шесть часов вперёд: голод и настроение меняются без запуска приложения.
    func getTimeline(in context: Context, completion: @escaping (Timeline<PetEntry>) -> Void) {
        let now = Date()
        let entries = (0..<6).map { hour in entry(at: now.addingTimeInterval(Double(hour) * 3600)) }
        completion(Timeline(entries: entries, policy: .atEnd))
    }

    private func entry(at date: Date) -> PetEntry {
        let store = SharedStore.shared
        return PetEntry(date: date,
                        pet: store.pet.map { PetEngine.decayed($0, now: date) },
                        partnerName: store.couple?.partnerName ?? "")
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
