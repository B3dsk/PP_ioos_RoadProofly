import XCTest
import Network
@testable import RoadProofly

/// A loopback HTTP camera serving the same MP4 used by the evidence playback tests.
private final class AlbumServer {
    let listener: NWListener
    private let queue = DispatchQueue(label: "RoadProoflyTests.albumServer")
    init(video: Data) throws {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        listener = try NWListener(using: parameters)
        listener.newConnectionHandler = { connection in
            connection.start(queue: DispatchQueue.global())
            Self.readHeaders(connection, accumulated: Data(), video: video)
        }
    }

    private static func readHeaders(_ connection: NWConnection, accumulated: Data, video: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 8192) { data, _, complete, error in
            var request = accumulated
            if let data { request.append(data) }
            guard error == nil, request.count < 32768 else { connection.cancel(); return }
            guard request.range(of: Data("\r\n\r\n".utf8)) != nil else {
                if complete { connection.cancel() }
                else { readHeaders(connection, accumulated: request, video: video) }
                return
            }
            let target = String(decoding: request, as: UTF8.self).components(separatedBy: " ").dropFirst().first ?? ""
            let body: Data
            let status: String
            if target == "/sd/Normal/Front/clip.mp4" {
                body = video
                status = "200 OK"
            } else if target.hasPrefix("/cgi-bin/setaccessalbum.cgi?") {
                body = Data(#"{"ResultCode":0}"#.utf8)
                status = "200 OK"
            } else {
                body = Data()
                status = "404 Not Found"
            }
            var response = Data("HTTP/1.1 \(status)\r\nContent-Length: \(body.count)\r\nConnection: close\r\n\r\n".utf8)
            response.append(body)
            connection.send(content: response, completion: .contentProcessed { _ in connection.cancel() })
        }
    }

    func start() async throws -> UInt16 {
        try await withCheckedThrowingContinuation { continuation in
            listener.stateUpdateHandler = { [weak self] state in
                guard let self else { return }
                switch state {
                case .ready:
                    self.listener.stateUpdateHandler = nil
                    continuation.resume(returning: self.listener.port!.rawValue)
                case .failed(let error):
                    self.listener.stateUpdateHandler = nil
                    continuation.resume(throwing: error)
                default: break
                }
            }
            listener.start(queue: queue)
        }
    }
}

final class MaiDownloadTests: XCTestCase {
    func testWiFiTransferChecksActualBytesBeforeAcceptingFile() async throws {
        let fixture = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "incident", withExtension: "mp4"))
        let bytes = try Data(contentsOf: fixture)
        let server = try AlbumServer(video: bytes)
        defer { server.listener.cancel() }
        let port = try await server.start()
        let camera = try MaiCamera(host: "127.0.0.1", clientIP: "127.0.0.1", port: port)
        defer { camera.close() }
        let source = try XCTUnwrap(URL(string: "http://127.0.0.1:\(port)/sd/Normal/Front/clip.mp4"))
        let copy = try await camera.download(MaiMovie(url: source, size: Int64(bytes.count)), token: "fixture")
        defer { try? FileManager.default.removeItem(at: copy) }
        XCTAssertEqual(try Data(contentsOf: copy), bytes)
        do {
            _ = try await camera.download(MaiMovie(url: source, size: Int64(bytes.count + 1)), token: "fixture")
            XCTFail("Truncated recording accepted")
        } catch is MaiCamera.Failure { }
    }
}
