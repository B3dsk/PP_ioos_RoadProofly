import Foundation
import CryptoKit

/// Explicit, user-triggered backup. Originals and database are copied, never moved.
/// The destination should be a user-selected folder with a valid security-scoped URL.
struct EvidenceMaintenance {
    struct BackupResult {
        let destination: URL
        let fileCount: Int
    }

    static func backup(to selectedFolder: URL) throws -> BackupResult {
        let scoped = selectedFolder.startAccessingSecurityScopedResource()
        defer { if scoped { selectedFolder.stopAccessingSecurityScopedResource() } }
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let folder = selectedFolder.appendingPathComponent("RoadProofly-Backup-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var copied = 0
        let database = support.appendingPathComponent("roadproofly-incidents.json")
        if FileManager.default.fileExists(atPath: database.path) {
            try FileManager.default.copyItem(at: database, to: folder.appendingPathComponent(database.lastPathComponent))
            copied += 1
        }
        let evidence = support.appendingPathComponent("Evidence", isDirectory: true)
        if FileManager.default.fileExists(atPath: evidence.path) {
            let destination = folder.appendingPathComponent("Evidence", isDirectory: true)
            try FileManager.default.copyItem(at: evidence, to: destination)
            let enumerator = FileManager.default.enumerator(at: destination, includingPropertiesForKeys: [.isRegularFileKey])
            while let file = enumerator?.nextObject() as? URL {
                if (try? file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true {
                    copied += 1
                }
            }
        }
        guard copied > 0 else { throw CocoaError(.fileNoSuchFile) }
        return BackupResult(destination: folder, fileCount: copied)
    }

    /// Safe retention preview. Never deletes the sole original or protected evidence.
    static func retentionCandidates(incidents: [RoadIncident], olderThan days: Int) -> [RoadIncident] {
        let cutoff = Date().addingTimeInterval(-Double(max(1, days)) * 86400)
        return incidents.filter { ($0.isProtected ?? false) == false && $0.occurredAt < cutoff }
    }
}
