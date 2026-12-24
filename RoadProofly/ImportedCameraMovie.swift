import Foundation
import CoreTransferable
import UniformTypeIdentifiers

/// Camera-agnostic import from the iPhone photo library.
/// The picker supplies a temporary file; it is copied before the picker releases it.
struct ImportedCameraMovie: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .movie) { received in
            let ext = received.file.pathExtension.isEmpty ? "mov" : received.file.pathExtension
            let target = FileManager.default.temporaryDirectory
                .appendingPathComponent("roadproofly-photo-" + UUID().uuidString)
                .appendingPathExtension(ext)
            try FileManager.default.copyItem(at: received.file, to: target)
            return ImportedCameraMovie(url: target)
        }
    }
}
