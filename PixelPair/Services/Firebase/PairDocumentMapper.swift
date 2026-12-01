import Foundation

/// Перевод документа `pairs/{pairId}` (docs/architecture-sync.md, раздел 1) в `PairState`
/// с точки зрения этого телефона. Без Firebase: на вход словарь, где `Timestamp` уже заменены на `Date`
/// (`FirestoreValues.normalized`), поэтому маппер покрыт unit-тестами.
enum PairDocumentMapper {
    static func pairState(from data: [String: Any], pairId: String, myUid: String,
                          previous: PairState? = nil) -> PairState? {
        guard let members = data["members"] as? [String], members.contains(myUid),
              let statusRaw = data["status"] as? String, let status = PairStatus(rawValue: statusRaw),
              let petData = data["pet"] as? [String: Any],
              let pet = pet(from: petData, myUid: myUid, previousId: previous?.pairId == pairId ? previous?.pet.id : nil)
        else { return nil }

        let names = data["names"] as? [String: String] ?? [:]
        let partnerUid = members.first { $0 != myUid }
        var visit: Visit?
        if let visitData = data["visit"] as? [String: Any] {
            visit = self.visit(from: visitData, myUid: myUid)
        }
        var state = PairState(pairId: pairId,
                              status: status,
                              myName: names[myUid] ?? previous?.myName ?? "",
                              partnerName: partnerUid.flatMap { names[$0] } ?? "",
                              inviteCode: data["inviteCode"] as? String,
                              pet: pet,
                              visit: visit,
                              rev: data["rev"] as? Int ?? 0)
        if let sleep = data["sleepSchedule"] as? [String: Any], let schedule = schedule(from: sleep) {
            state.sleepSchedule = schedule
        }
        if let change = data["lastSleepChange"] as? [String: Any], let schedule = schedule(from: change),
           let byUid = change["byUid"] as? String, let at = change["at"] as? Date {
            state.lastSleepChange = SleepScheduleChange(schedule: schedule, by: byUid == myUid ? .me : .partner, at: at)
        }
        if let partnerUid, let missYouAt = (petData["missYouAt"] as? [String: Any])?[partnerUid] as? Date {
            state.pet.partnerMissYouAt = missYouAt
        }
        return state
    }

    static func pet(from data: [String: Any], myUid: String, previousId: UUID?) -> Pet? {
        guard let name = data["name"] as? String,
              let speciesRaw = data["species"] as? String,
              let species = PetSpecies(rawValue: speciesRaw) else { return nil }
        var pet = Pet(id: previousId ?? UUID(), name: name, species: species)
        pet.satiety = double(data["satiety"]) ?? pet.satiety
        pet.love = double(data["love"]) ?? pet.love
        pet.lastInteractionAt = data["lastInteractionAt"] as? Date
        pet.updatedAt = data["updatedAt"] as? Date ?? .now
        if let event = data["lastEvent"] as? [String: Any],
           let actionRaw = event["action"] as? String, let action = PetAction(rawValue: actionRaw),
           let byUid = event["byUid"] as? String, let at = event["at"] as? Date {
            pet.lastEvent = PetEvent(id: (event["id"] as? String).flatMap(UUID.init(uuidString:)) ?? UUID(),
                                     action: action,
                                     by: byUid == myUid ? .me : .partner,
                                     at: at,
                                     count: event["count"] as? Int ?? 1)
        }
        return pet
    }

    static func visit(from data: [String: Any], myUid: String) -> Visit? {
        guard let id = data["id"] as? String,
              let hostUid = data["hostUid"] as? String,
              let startedAt = data["startedAt"] as? Date,
              let endsAt = data["endsAt"] as? Date else { return nil }
        let reason = (data["reason"] as? String).flatMap(Visit.Reason.init(rawValue:)) ?? .auto
        return Visit(id: id, host: hostUid == myUid ? .me : .partner, startedAt: startedAt, endsAt: endsAt, reason: reason)
    }

    /// Поля события для `pairs/{pairId}/events/{event.id}` (их проверяют правила Firestore).
    /// `clientAt` — `Date`, сервис превращает его в `Timestamp`.
    static func eventFields(_ event: SyncEvent, myUid: String) -> [String: Any] {
        switch event.kind {
        case .action(let action):
            return ["type": "action", "action": action.rawValue, "byUid": myUid, "clientAt": event.at]
        case .sendPet(let visitId):
            return ["type": "sendPet", "visitId": visitId, "byUid": myUid, "clientAt": event.at]
        case .setSleepSchedule(let schedule):
            return ["type": "setSleepSchedule", "startMinutes": schedule.startMinutes,
                    "endMinutes": schedule.endMinutes, "byUid": myUid, "clientAt": event.at]
        }
    }

    /// Событие уже видно в снимке с сервера, накладывать его оптимистично больше не нужно.
    static func isReflected(_ event: SyncEvent, in state: PairState) -> Bool {
        switch event.kind {
        case .action:
            guard let last = state.pet.lastEvent else { return false }
            return last.by == .me && last.at >= event.at.addingTimeInterval(-1)
        case .sendPet(let visitId):
            return state.visit?.id != visitId
        case .setSleepSchedule(let schedule):
            return state.sleepSchedule == schedule
        }
    }

    /// `{startMinutes, endMinutes}` → расписание. Неправильное (старый или битый документ) — `nil`.
    static func schedule(from data: [String: Any]) -> SleepSchedule? {
        guard let start = data["startMinutes"] as? Int, let end = data["endMinutes"] as? Int else { return nil }
        let schedule = SleepSchedule(startMinutes: start, endMinutes: end)
        return schedule.isValid ? schedule : nil
    }

    private static func double(_ value: Any?) -> Double? {
        if let value = value as? Double { return value }
        if let value = value as? Int { return Double(value) }
        if let value = value as? NSNumber { return value.doubleValue }
        return nil
    }
}
