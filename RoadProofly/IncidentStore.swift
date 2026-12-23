import Foundation
import CoreLocation

enum IncidentStatus: String, Codable, CaseIterable {
    case waitingForVideo = "Čaká na video"
    case imported = "Video priradené"
    case failed = "Chyba"
}

struct RoadIncident: Identifiable, Codable {
    let id: UUID
    let journeyID: UUID
    let occurredAt: Date
    let latitude: Double?
    let longitude: Double?
    let horizontalAccuracy: Double?
    let source: String
    var status: IncidentStatus
    var videoFileName: String?
    var notes: String

    init(journeyID: UUID, location: CLLocation?) {
        self.id = UUID()
        self.journeyID = journeyID
        self.occurredAt = Date()
        self.latitude = location?.coordinate.latitude
        self.longitude = location?.coordinate.longitude
        self.horizontalAccuracy = location?.horizontalAccuracy
        self.source = "Manuálne"
        self.status = .waitingForVideo
        self.videoFileName = nil
        self.notes = ""
    }
}

@MainActor
final class IncidentStore: ObservableObject {
    @Published private(set) var incidents: [RoadIncident] = []
    @Published private(set) var activeJourneyID: UUID?
    @Published private(set) var storageError: String?

    private let fileURL: URL

    init() {
        let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        fileURL = directory.appendingPathComponent("roadproofly-incidents.json")
        load()
    }

    func startJourney() {
        guard activeJourneyID == nil else { return }
        activeJourneyID = UUID()
    }

    func stopJourney() {
        activeJourneyID = nil
    }

    func markIncident(location: CLLocation?) {
        guard let journeyID = activeJourneyID else { return }
        let incident = RoadIncident(journeyID: journeyID, location: location)
        incidents.insert(incident, at: 0)
        persist()
    }

    private func load() {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        do {
            incidents = try JSONDecoder().decode([RoadIncident].self, from: Data(contentsOf: fileURL))
        } catch {
            storageError = "Nepodarilo sa načítať uložené incidenty: \(error.localizedDescription)"
        }
    }

    private func persist() {
        do {
            let data = try JSONEncoder().encode(incidents)
            try data.write(to: fileURL, options: [.atomic, .completeFileProtectionUnlessOpen])
            storageError = nil
        } catch {
            storageError = "Incident sa nepodarilo bezpečne uložiť: \(error.localizedDescription)"
        }
    }
}
