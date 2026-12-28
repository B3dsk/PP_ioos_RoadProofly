import XCTest
@testable import RoadProofly

final class BlackVueTests: XCTestCase {
    func testNativeVideoIndexResolvesOnlyCameraFiles() throws {
        let index = "n:/Record/20261227_120000_NF.mp4,s:400\r\nn:/Record/20261227_120000_NF.mp4,s:400\r\nn:/Record/../bad.mp4,s:1\r\nn:/Record/image.jpg,s:30"
        let endpoint = try XCTUnwrap(URL(string: "http://192.168.8.1/blackvue_vod.cgi"))
        let recordings = try CameraHTTPService.blackVueRecordings(Data(index.utf8), at: endpoint)
        XCTAssertEqual(recordings.map(\.url.absoluteString), ["http://192.168.8.1/Record/20261227_120000_NF.mp4"])
    }
}
