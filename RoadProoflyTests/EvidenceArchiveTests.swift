import XCTest
@testable import RoadProofly

final class EvidenceArchiveTests: XCTestCase {
    func testImportIsIdempotentAndDoesNotChangeSource() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let source = root.appendingPathComponent("camera.mp4")
        let bytes = Data("test video bytes".utf8)
        try bytes.write(to: source)
        let archive = try EvidenceArchive(directory: root)
        let id = UUID()
        let first = try archive.importOriginal(from: source, incidentID: id)
        let second = try archive.importOriginal(from: source, incidentID: id)
        XCTAssertEqual(first.sha256, second.sha256)
        XCTAssertEqual(first.byteCount, Int64(bytes.count))
        XCTAssertEqual(try Data(contentsOf: source), bytes)
    }

    func testEmptyFileIsRejected() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let source = root.appendingPathComponent("empty.mp4")
        try Data().write(to: source)
        let archive = try EvidenceArchive(directory: root)
        XCTAssertThrowsError(try archive.importOriginal(from: source, incidentID: UUID()))
    }
}
