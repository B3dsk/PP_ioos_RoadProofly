import Foundation

struct CameraProfile: Codable, Identifiable {
    let id: UUID
    var name: String
    var settings: [String: String]
}

struct CameraProfiles: Codable {
    static let storageKey = "roadproofly.cameraProfiles"
    static let deviceKeys = ["cameraBrand", "cameraModel", "cameraSSID", "cameraManifestURL",
                             "cameraLocalIP", "cameraLiveURL", "cameraLiveFormat", "cameraProbeHost",
                             "cameraProbePort", "cameraBLEIdentifier"]
    var activeID: UUID
    var profiles: [CameraProfile]
    let originalID: UUID

    static func load(_ defaults: UserDefaults) -> Self {
        if let data = defaults.data(forKey: storageKey),
           let book = try? JSONDecoder().decode(Self.self, from: data),
           book.profiles.contains(where: { $0.id == book.activeID }) { return book }
        let profile = CameraProfile(id: UUID(), name: defaults.string(forKey: "cameraSSID").flatMap { $0.isEmpty ? nil : $0 } ?? "Nepriradená kamera", settings: [:])
        let book = Self(activeID: profile.id, profiles: [profile], originalID: profile.id)
        book.save(defaults)
        return book
    }

    private func save(_ defaults: UserDefaults) {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: Self.storageKey) }
    }

    mutating func add(_ name: String, defaults: UserDefaults) {
        let profile = CameraProfile(id: UUID(), name: name, settings: [:])
        profiles.append(profile)
        select(profile.id, defaults: defaults)
    }

    mutating func select(_ id: UUID, defaults: UserDefaults) {
        guard id != activeID, let target = profiles.first(where: { $0.id == id }),
              let current = profiles.firstIndex(where: { $0.id == activeID }) else { return }
        profiles[current].settings = Dictionary(uniqueKeysWithValues: Self.deviceKeys.compactMap { key in
            defaults.string(forKey: key).map { (key, $0) }
        })
        for key in Self.deviceKeys { defaults.set(target.settings[key], forKey: key) }
        activeID = id
        save(defaults)
    }

    func pairingAccount(host: String) -> String {
        activeID == originalID ? host : activeID.uuidString + "/" + host
    }
}
