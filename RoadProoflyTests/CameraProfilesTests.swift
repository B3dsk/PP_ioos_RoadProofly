import XCTest
@testable import RoadProofly

final class CameraProfilesTests: XCTestCase {
    func testTwoCamerasWithSameNetworkAddressKeepSeparatePairingsAndSettings() {
        let suite = UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let host = "192.168.0.1"
        defaults.set("Auto A", forKey: "cameraSSID")
        defaults.set(host, forKey: "cameraLocalIP")
        var book = CameraProfiles.load(defaults)
        let first = book.activeID
        XCTAssertEqual(book.pairingAccount(host: host), host)
        book.add("Auto B", defaults: defaults)
        let second = book.activeID
        XCTAssertNil(defaults.string(forKey: "cameraSSID"))
        XCTAssertNotEqual(book.pairingAccount(host: host), host)
        defaults.set("Auto B", forKey: "cameraSSID")
        defaults.set("ble-b", forKey: "cameraBLEIdentifier")
        book = CameraProfiles.load(defaults)
        XCTAssertEqual(book.activeID, second)
        book.select(first, defaults: defaults)
        XCTAssertEqual(defaults.string(forKey: "cameraSSID"), "Auto A")
        XCTAssertNil(defaults.string(forKey: "cameraBLEIdentifier"))
        book.select(second, defaults: defaults)
        XCTAssertEqual(defaults.string(forKey: "cameraBLEIdentifier"), "ble-b")
    }
}
