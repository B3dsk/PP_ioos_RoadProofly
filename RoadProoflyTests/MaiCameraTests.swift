import XCTest
@testable import RoadProofly

private final class CameraReply: URLProtocol {
    static var replies: [(String, [String: Any])] = []
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        guard let url = request.url, !Self.replies.isEmpty else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        let (endpoint, body) = Self.replies.removeFirst()
        XCTAssertEqual(url.lastPathComponent, endpoint)
        XCTAssertTrue(url.query?.contains("-signkey=") == true)
        let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: try! JSONSerialization.data(withJSONObject: body))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

final class MaiCameraTests: XCTestCase {
    func testPhysicalConfirmationThenReadAlbum() async throws {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [CameraReply.self]
        let camera = try MaiCamera(host: "192.168.0.1", clientIP: "192.168.0.7", configuration: config)
        defer { camera.close() }
        let ok: [String: Any] = ["ResultCode": 0]
        CameraReply.replies = [
            ("BindByBanya.cgi", ["ResultCode": 0, "Result": ["Token":"temporary","timestamp":"1234"]]),
            ("UserconfirmByBanya.cgi", ["ResultCode": 0, "Result": ["Token":"confirmed"]]),
            ("client.cgi", ok), ("setaccessalbum.cgi", ok),
            ("getfilecount.cgi", ["ResultCode":0,"Result":[["type":0,"count":1]]]),
            ("getfilelist.cgi", ["ResultCode":0,"Result":[["path":"sd/Normal/Front","name":"video.mp4","size":"42"]]]),
            ("setaccessalbum.cgi", ok)
        ]
        let token = try await camera.pair()
        XCTAssertEqual(token, "confirmed")
        let movies = try await camera.list(token: token)
        XCTAssertEqual(movies.map(\.url.absoluteString), ["http://192.168.0.1/sd/Normal/Front/video.mp4"])
        XCTAssertEqual(movies.first?.size, 42)
        XCTAssertTrue(CameraReply.replies.isEmpty)
    }

    func testAlbumCloseFailureDoesNotReportSuccessOrRetryClose() async throws {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [CameraReply.self]
        let camera = try MaiCamera(host: "192.168.0.1", clientIP: "192.168.0.7", configuration: config)
        defer { camera.close() }
        CameraReply.replies = [
            ("setaccessalbum.cgi", ["ResultCode": 0]),
            ("getfilecount.cgi", ["ResultCode": 0, "Result": []]),
            ("setaccessalbum.cgi", ["ResultCode": -1])
        ]
        do {
            _ = try await camera.list(token: "confirmed")
            XCTFail("Album close failure must not be reported as success")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("Skontroluj na kamere"))
            XCTAssertTrue(CameraReply.replies.isEmpty)
        }
    }

    func testRejectedPairingStopsBeforeRegistration() async throws {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [CameraReply.self]
        let camera = try MaiCamera(host: "192.168.0.1", clientIP: "192.168.0.7", configuration: config)
        defer { camera.close() }
        CameraReply.replies = [
            ("BindByBanya.cgi", ["ResultCode":0,"Result":["Token":"temporary","timestamp":"1234"]]),
            ("UserconfirmByBanya.cgi", ["ResultCode":-1])
        ]
        do { _ = try await camera.pair(); XCTFail("Unconfirmed client accepted") }
        catch let error as MaiCamera.Failure {
            XCTAssertTrue(CameraReply.replies.isEmpty)
            XCTAssertTrue(error.localizedDescription.contains("UserconfirmByBanya.cgi"))
            XCTAssertTrue(error.localizedDescription.contains("-1"))
        }
    }

    func testPairingWaitsForPhysicalConfirmationBeforeRegistering() async throws {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [CameraReply.self]
        let camera = try MaiCamera(host: "192.168.0.1", clientIP: "192.168.0.7", configuration: config)
        defer { camera.close() }
        CameraReply.replies = [
            ("BindByBanya.cgi", ["ResultCode": 0, "Result": ["Token": "temporary", "timestamp": "1234"]]),
            ("UserconfirmByBanya.cgi", ["ResultCode": -6674]),
            ("UserconfirmByBanya.cgi", ["ResultCode": 0, "Result": ["Token": "confirmed"]]),
            ("client.cgi", ["ResultCode": 0])
        ]
        let token = try await camera.pair()
        XCTAssertEqual(token, "confirmed")
        XCTAssertTrue(CameraReply.replies.isEmpty)
    }
}
