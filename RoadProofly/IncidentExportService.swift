import Foundation
import AVFoundation
import UIKit
import MapKit

enum IncidentExportError: LocalizedError {
    case missingVideo, invalidDuration, noLocation
    var errorDescription: String? {
        switch self {
        case .missingVideo: return "Originálne video ešte nie je importované."
        case .invalidDuration: return "Video nemá platnú dĺžku alebo požadovaný úsek nie je dostupný."
        case .noLocation: return "Incident nemá uloženú GPS polohu."
        }
    }
}

enum IncidentExportService {
    static func originalURL(for incident: RoadIncident, directory: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]) throws -> URL {
        guard let file = incident.videoFileName else { throw IncidentExportError.missingVideo }
        return directory
            .appendingPathComponent("Evidence", isDirectory: true)
            .appendingPathComponent(incident.id.uuidString, isDirectory: true)
            .appendingPathComponent(file)
    }

    /// The source recording is never modified. The source-to-incident time alignment
    /// must be supplied by the user until a camera clock connector is verified.
    static func exportClip(incident: RoadIncident, eventOffsetSeconds: Double, directory: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]) async throws -> URL {
        let source = try originalURL(for: incident, directory: directory)
        let asset = AVURLAsset(url: source)
        let duration = try await asset.load(.duration)
        let seconds = CMTimeGetSeconds(duration)
        guard seconds.isFinite, seconds > 0, eventOffsetSeconds >= 0,
              eventOffsetSeconds <= seconds else { throw IncidentExportError.invalidDuration }
        let start = max(0, eventOffsetSeconds - Double(incident.requestedSecondsBefore ?? 20))
        let end = min(seconds, eventOffsetSeconds + Double(incident.requestedSecondsAfter ?? 20))
        guard end > start else { throw IncidentExportError.invalidDuration }
        guard let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetPassthrough) else {
            throw IncidentExportError.invalidDuration
        }
        let output = FileManager.default.temporaryDirectory
            .appendingPathComponent("RoadProofly-clip-\(incident.id.uuidString).mp4")
        try? FileManager.default.removeItem(at: output)
        session.outputURL = output
        session.outputFileType = .mp4
        session.timeRange = CMTimeRange(start: CMTime(seconds: start, preferredTimescale: 600),
                                        end: CMTime(seconds: end, preferredTimescale: 600))
        await session.export()
        guard session.status == .completed else {
            throw session.error ?? IncidentExportError.invalidDuration
        }
        return output
    }

    static func makePDF(incident: RoadIncident) throws -> URL {
        let output = FileManager.default.temporaryDirectory
            .appendingPathComponent("RoadProofly-report-\(incident.id.uuidString).pdf")
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 595, height: 842))
        let data = renderer.pdfData { context in
            context.beginPage()
            let paragraph = NSMutableParagraphStyle()
            paragraph.lineBreakMode = .byWordWrapping
            let title: [NSAttributedString.Key: Any] = [
                .font: UIFont.boldSystemFont(ofSize: 24), .foregroundColor: UIColor.black
            ]
            let body: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 13), .foregroundColor: UIColor.black,
                .paragraphStyle: paragraph
            ]
            ("RoadProofly – záznam incidentu" as NSString)
                .draw(in: CGRect(x: 36, y: 36, width: 520, height: 42), withAttributes: title)
            let fields = [
                "ID: \(incident.id.uuidString)",
                "Čas: \(incident.occurredAt.formatted(date: .complete, time: .standard))",
                "Zdroj: \(incident.source)",
                "GPS: \(incident.latitude.map(String.init(describing:)) ?? "nezaznamenané"), \(incident.longitude.map(String.init(describing:)) ?? "nezaznamenané")",
                "Presnosť GPS: \(incident.horizontalAccuracy.map { String(format: "%.1f m", $0) } ?? "neznáma")",
                "Video: \(incident.videoFileName ?? "nepriradené")",
                "SHA-256: \(incident.videoSHA256 ?? "nedostupný")",
                "Požadovaný úsek: \(incident.requestedSecondsBefore ?? 20) s pred / \(incident.requestedSecondsAfter ?? 20) s po",
                "Poznámky: \(incident.notes)"
            ]
            (fields.joined(separator: "\n\n") as NSString)
                .draw(in: CGRect(x: 36, y: 98, width: 520, height: 620), withAttributes: body)
            ("Report je informatívny; sám nepreukazuje pravosť udalosti." as NSString)
                .draw(in: CGRect(x: 36, y: 790, width: 520, height: 25), withAttributes: body)
        }
        try data.write(to: output, options: .atomic)
        return output
    }
}
