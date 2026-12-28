import AVFoundation
import Foundation

struct CameraFileSelection {
    let url: URL
    let startedAt: Date?

    enum SelectionError: LocalizedError {
        case noMatch, ambiguous
        var errorDescription: String? {
            switch self {
            case .noMatch: return "Žiadne z vybraných videí podľa času v názve nepokrýva incident. Skontroluj hodiny kamery alebo vyber jeden súbor ručne."
            case .ambiguous: return "Čas incidentu pokrýva viac videí. Vyber konkrétny originál."
            }
        }
    }

    // 70mai stores local camera time in filenames such as NO20260131-235959-000001F.MP4.
    static func startTime(of url: URL, timeZone: TimeZone = .current) -> Date? {
        let name = url.deletingPathExtension().lastPathComponent
        guard let range = name.range(of: #"(?<![0-9])20[0-9]{6}-[0-9]{6}(?![0-9])"#, options: .regularExpression) else { return nil }
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.timeZone = timeZone
        format.dateFormat = "yyyyMMdd-HHmmss"
        format.isLenient = false
        let stamp = String(name[range])
        guard let date = format.date(from: stamp), format.string(from: date) == stamp else { return nil }
        return date
    }

    static func select(from urls: [URL], at incident: Date) async throws -> Self {
        if urls.count == 1, let url = urls.first {
            return Self(url: url, startedAt: startTime(of: url))
        }
        var match: Self?
        for url in urls {
            guard let start = startTime(of: url), start <= incident else { continue }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let duration = try await AVURLAsset(url: url).load(.duration).seconds
            guard duration.isFinite, incident.timeIntervalSince(start) < duration else { continue }
            guard match == nil else { throw SelectionError.ambiguous }
            match = Self(url: url, startedAt: start)
        }
        guard let match else { throw SelectionError.noMatch }
        return match
    }
}
