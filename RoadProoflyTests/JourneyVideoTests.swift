import AVFoundation
import XCTest
import PDFKit
@testable import RoadProofly

final class JourneyVideoTests: XCTestCase {
    @MainActor
    func testFailedStorageDoesNotShowAnActiveJourney() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        try Data("not a directory".utf8).write(to: root)
        let store = IncidentStore(directory: root)
        store.startJourney()
        XCTAssertNil(store.activeJourneyID)
        XCTAssertTrue(store.journeys.isEmpty)
        XCTAssertNotNil(store.storageError)
    }

    func testChooseCameraSegmentAcrossMidnight() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let fixture = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "incident", withExtension: "mp4"))
        let before = root.appendingPathComponent("NO20260131-235958-000001F.MP4")
        let after = root.appendingPathComponent("NO20260201-000000-000002F.MP4")
        for url in [before, after] { try FileManager.default.copyItem(at: fixture, to: url) }
        let boundary = try XCTUnwrap(CameraFileSelection.startTime(of: after))
        let match = try await CameraFileSelection.select(from: [after, before], at: boundary)
        XCTAssertEqual(match.url, after)
        do {
            _ = try await CameraFileSelection.select(from: [before, after], at: boundary.addingTimeInterval(4))
            XCTFail("Gap incorrectly matched a video")
        } catch CameraFileSelection.SelectionError.noMatch { }
    }

    @MainActor
    func testArchivedJourneyCanBeReopenedAndPlayed() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = IncidentStore(directory: root)
        store.startJourney()
        store.markIncident(location: nil)
        let incident = try XCTUnwrap(store.incidents.first)
        let video = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "incident", withExtension: "mp4"))
        try await store.attachVideo(from: video, to: incident.id, recordingStart: incident.occurredAt.addingTimeInterval(-1))
        store.stopJourney()

        let reopened = IncidentStore(directory: root)
        XCTAssertNil(reopened.activeJourneyID)
        XCTAssertNotNil(reopened.journeys.first?.endedAt)
        let saved = try XCTUnwrap(reopened.incidents.first)
        XCTAssertEqual(saved.id, incident.id)
        XCTAssertEqual(saved.cameraEventOffset, 1)
        let filename = try XCTUnwrap(saved.videoFileName)
        let copy = root.appendingPathComponent("Evidence").appendingPathComponent(saved.id.uuidString).appendingPathComponent(filename)
        XCTAssertEqual(try Data(contentsOf: video), try Data(contentsOf: copy))
        let playerAsset = AVURLAsset(url: copy)
        let playable = try await playerAsset.load(.isPlayable)
        XCTAssertTrue(playable)
        let frame = try await AVAssetImageGenerator(asset: playerAsset).image(at: .zero)
        XCTAssertEqual(frame.image.width, 64)

        let clip = try await IncidentExportService.exportClip(incident: saved, eventOffsetSeconds: 1, directory: root)
        defer { try? FileManager.default.removeItem(at: clip) }
        let exported = AVURLAsset(url: clip)
        let clipDuration = try await exported.load(.duration).seconds
        XCTAssertEqual(clipDuration, 2, accuracy: 0.1)
        let exportedFrame = try await AVAssetImageGenerator(asset: exported).image(at: .zero)
        XCTAssertEqual(exportedFrame.image.width, 64)
        let report = try IncidentExportService.makePDF(incident: saved)
        defer { try? FileManager.default.removeItem(at: report) }
        let pdf = try XCTUnwrap(PDFDocument(url: report))
        XCTAssertTrue(pdf.string?.contains(saved.id.uuidString) == true)
        XCTAssertEqual(try Data(contentsOf: video), try Data(contentsOf: copy))
    }

    @MainActor
    func testInvalidDownloadLeavesIncidentWaiting() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = IncidentStore(directory: root)
        store.startJourney()
        store.markIncident(location: nil)
        let id = try XCTUnwrap(store.incidents.first?.id)
        let file = root.appendingPathComponent("response.mp4")
        try Data("<html>Camera offline</html>".utf8).write(to: file)
        do {
            try await store.attachVideo(from: file, to: id)
            XCTFail("Invalid camera response accepted as video")
        } catch {
            XCTAssertNil(IncidentStore(directory: root).incidents.first?.videoFileName)
        }
    }
}
