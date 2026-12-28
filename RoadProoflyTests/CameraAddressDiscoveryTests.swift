import Foundation
import XCTest
@testable import RoadProofly

private final class DiscoveryReply: URLProtocol {
    static var methods: [String] = []
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Self.methods.append(request.httpMethod ?? "")
        if request.httpMethod == "HEAD" {
            client?.urlProtocol(self, didFailWithError: URLError(.networkConnectionLost))
        } else {
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocolDidFinishLoading(self)
        }
    }
    override func stopLoading() {}
}

final class CameraAddressDiscoveryTests: XCTestCase {
    func testGetFallbackFindsServerThatDisconnectsHead() async {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [DiscoveryReply.self]
        DiscoveryReply.methods = []
        let host = await CameraAddressDiscovery.findRespondingHost(hosts: ["192.168.0.1"], configuration: config)
        XCTAssertEqual(host, "192.168.0.1")
        XCTAssertEqual(DiscoveryReply.methods, ["HEAD", "GET"])
    }
}
