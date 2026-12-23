import Foundation
import CryptoKit

struct ArchivedEvidence: Codable, Equatable {
    let incidentID: UUID
    let originalFileName: String
    let byteCount: Int64
    let sha256: String
    let importedAt: Date
}

/// Imports an untouched copy of a selected video into app-owned storage.
/// Never deletes or changes the source video.
struct EvidenceArchive {
    enum ArchiveError: LocalizedError {
        case missingSource
        case emptyFile
        case conflictingExistingFile
        var errorDescription: String? {
            switch self {
            case .missingSource: return "Zdrojový súbor neexistuje."
            case .emptyFile: return "Zdrojové video je prázdne."
            case .conflictingExistingFile: return "Existujúci originál sa líši. Nebol prepísaný."
            }
        }
    }

    private let directory: URL

    init(directory: URL? = nil) throws {
        let base = directory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        self.directory = base.appendingPathComponent("Evidence", isDirectory: true)
        try FileManager.default.createDirectory(at: self.directory, withIntermediateDirectories: true)
    }

    func importOriginal(from source: URL, incidentID: UUID) throws -> ArchivedEvidence {
        let scoped = source.startAccessingSecurityScopedResource()
        defer { if scoped { source.stopAccessingSecurityScopedResource() } }

        guard FileManager.default.fileExists(atPath: source.path) else { throw ArchiveError.missingSource }
        let folder = directory.appendingPathComponent(incidentID.uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        // The fixed destination name makes repeated imports idempotent.
        let originals = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("original.") }
        if let existing = originals.first {
            let hash = try sha256(url: source)
            guard try sha256(url: existing) == hash else { throw ArchiveError.conflictingExistingFile }
            return ArchivedEvidence(incidentID: incidentID, originalFileName: existing.lastPathComponent,
                                    byteCount: try fileSize(existing), sha256: hash, importedAt: Date())
        }
        let destination = folder.appendingPathComponent("original." + source.pathExtension.lowercased())
        let sourceHash = try sha256(url: source)
        let sourceSize = try fileSize(source)
        guard sourceSize > 0 else { throw ArchiveError.emptyFile }

        if FileManager.default.fileExists(atPath: destination.path) {
            guard try sha256(url: destination) == sourceHash else {
                throw ArchiveError.conflictingExistingFile
            }
        } else {
            // Copy to a temporary file; only move it into the final location after validation.
            let temp = folder.appendingPathComponent(UUID().uuidString + ".partial")
            defer { try? FileManager.default.removeItem(at: temp) }
            try FileManager.default.copyItem(at: source, to: temp)
            guard try fileSize(temp) == sourceSize,
                  try sha256(url: temp) == sourceHash else {
                throw CocoaError(.fileReadCorruptFile)
            }
            try FileManager.default.moveItem(at: temp, to: destination)
        }

        return ArchivedEvidence(
            incidentID: incidentID,
            originalFileName: destination.lastPathComponent,
            byteCount: sourceSize,
            sha256: sourceHash,
            importedAt: Date()
        )
    }

    private func fileSize(_ url: URL) throws -> Int64 {
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        return (attributes[.size] as? NSNumber)?.int64Value ?? 0
    }

    private func sha256(url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            let data = try handle.read(upToCount: 1024 * 1024) ?? Data()
            if data.isEmpty { break }
            hasher.update(data: data)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
