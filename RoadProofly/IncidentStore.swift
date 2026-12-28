import Foundation
import CoreLocation
import AVFoundation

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
    var videoSHA256: String?
    var cameraEventOffset: Double?
    var videoByteCount: Int64?
    var notes: String
    var requestedSecondsBefore: Int?
    var requestedSecondsAfter: Int?
    var isProtected: Bool?

    init(journeyID: UUID, location: CLLocation?, secondsBefore: Int = 20, secondsAfter: Int = 20) {
        self.id = UUID()
        self.journeyID = journeyID
        self.occurredAt = Date()
        self.latitude = location?.coordinate.latitude
        self.longitude = location?.coordinate.longitude
        self.horizontalAccuracy = location?.horizontalAccuracy
        self.source = "Manuálne"
        self.status = .waitingForVideo
        self.videoFileName = nil
        self.videoSHA256 = nil
        self.videoByteCount = nil
        self.notes = ""
        self.requestedSecondsBefore = secondsBefore
        self.requestedSecondsAfter = secondsAfter
        self.isProtected = false
    }
}

struct RoadJourney: Identifiable, Codable {
    let id: UUID
    let startedAt: Date
    var endedAt: Date?
}

private struct RoadStoreSnapshot: Codable {
    var incidents: [RoadIncident]
    var journeys: [RoadJourney]
}

@MainActor
final class IncidentStore: ObservableObject {
    @Published private(set) var incidents: [RoadIncident] = []
    @Published private(set) var activeJourneyID: UUID?
    @Published private(set) var journeys: [RoadJourney] = []
    @Published private(set) var storageError: String?

    private let fileURL: URL

    private let directory: URL
    private var loadFailed = false

    init(directory: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]) {
        self.directory = directory
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        fileURL = directory.appendingPathComponent("roadproofly-incidents.json")
        load()
    }

    func startJourney() {
        guard activeJourneyID == nil else { return }
        guard !loadFailed else { return }
        let journey = RoadJourney(id: UUID(), startedAt: Date(), endedAt: nil)
        journeys.insert(journey, at: 0)
        activeJourneyID = journey.id
        if !persist() {
            journeys.removeFirst()
            activeJourneyID = nil
        }
    }

    func stopJourney() {
        guard let id = activeJourneyID else { return }
        let previous = journeys
        if let index = journeys.firstIndex(where: { $0.id == id }) {
            journeys[index].endedAt = Date()
        }
        activeJourneyID = nil
        if !persist() {
            journeys = previous
            activeJourneyID = id
        }
    }

    /// Explicit DEV cleanup. Protected incidents require unprotecting first.
    /// The original is removed only after the updated database was persisted.
    func deleteIncident(_ id: UUID) throws {
        guard let index = incidents.firstIndex(where: { $0.id == id }) else { return }
        guard incidents[index].isProtected != true else {
            throw NSError(domain: "RoadProofly.Storage", code: 2,
                          userInfo: [NSLocalizedDescriptionKey: "Chránený incident najprv odomkni v detaile."])
        }
        let previous = incidents
        incidents.remove(at: index)
        persist()
        if let storageError {
            incidents = previous
            throw NSError(domain: "RoadProofly.Storage", code: 3,
                          userInfo: [NSLocalizedDescriptionKey: storageError])
        }
        let folder = directory.appendingPathComponent("Evidence", isDirectory: true)
            .appendingPathComponent(id.uuidString, isDirectory: true)
        if FileManager.default.fileExists(atPath: folder.path) {
            try FileManager.default.removeItem(at: folder)
        }
    }

    func updateProtection(_ protected: Bool, incidentID: UUID) {
        guard let index = incidents.firstIndex(where: { $0.id == incidentID }) else { return }
        let previous = incidents[index].isProtected
        incidents[index].isProtected = protected
        if !persist() { incidents[index].isProtected = previous }
    }

    func updateNotes(_ notes: String, incidentID: UUID) {
        guard let index = incidents.firstIndex(where: { $0.id == incidentID }) else { return }
        let previous = incidents[index].notes
        incidents[index].notes = notes
        if !persist() { incidents[index].notes = previous }
    }

    func markIncident(location: CLLocation?, secondsBefore: Int = 20, secondsAfter: Int = 20) {
        guard !loadFailed, let journeyID = activeJourneyID else { return }
        let incident = RoadIncident(journeyID: journeyID, location: location, secondsBefore: secondsBefore, secondsAfter: secondsAfter)
        incidents.insert(incident, at: 0)
        if !persist() { incidents.removeFirst() }
    }

    func attachVideo(from source: URL, to incidentID: UUID, recordingStart: Date? = nil) async throws {
        guard !loadFailed else { throw CocoaError(.fileReadCorruptFile) }
        let scoped = source.startAccessingSecurityScopedResource()
        defer { if scoped { source.stopAccessingSecurityScopedResource() } }
        let asset = AVURLAsset(url: source)
        let duration = try await asset.load(.duration).seconds
        let tracks = try await asset.loadTracks(withMediaType: .video)
        guard duration.isFinite, duration > 0, !tracks.isEmpty, try await asset.load(.isPlayable) else {
            throw IncidentExportError.invalidDuration
        }
        guard let index = incidents.firstIndex(where: { $0.id == incidentID }) else {
            throw CocoaError(.fileNoSuchFile)
        }
        let archive = try EvidenceArchive(directory: directory)
        let evidence = try archive.importOriginal(from: source, incidentID: incidentID)
        let previous = incidents[index]
        if let recordingStart {
            let offset = previous.occurredAt.timeIntervalSince(recordingStart)
            if offset >= 0, offset < duration { incidents[index].cameraEventOffset = offset }
        }
        incidents[index].videoFileName = evidence.originalFileName
        incidents[index].videoSHA256 = evidence.sha256
        incidents[index].videoByteCount = evidence.byteCount
        incidents[index].status = .imported
        persist()
        if let storageError {
            incidents[index] = previous
            throw NSError(domain: "RoadProofly.Storage", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: storageError])
        }
    }

    private func load() {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        do {
            let data = try Data(contentsOf: fileURL)
            let decoder = JSONDecoder()
            if let snapshot = try? decoder.decode(RoadStoreSnapshot.self, from: data) {
                incidents = snapshot.incidents
                journeys = snapshot.journeys
            } else {
                // Migration from the original incidents-only JSON format.
                incidents = try decoder.decode([RoadIncident].self, from: data)
                journeys = []
            }
            // Never silently resume a drive after process termination.
            activeJourneyID = nil
        } catch {
            loadFailed = true
            storageError = "Nepodarilo sa načítať uložené incidenty: \(error.localizedDescription)"
        }
    }

    @discardableResult
    private func persist() -> Bool {
        guard !loadFailed else { return false }
        do {
            let data = try JSONEncoder().encode(RoadStoreSnapshot(incidents: incidents, journeys: journeys))
            try data.write(to: fileURL, options: [.atomic, .completeFileProtectionUnlessOpen])
            storageError = nil
            return true
        } catch {
            storageError = "Incident sa nepodarilo bezpečne uložiť: \(error.localizedDescription)"
            return false
        }
    }
}
