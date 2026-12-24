import Foundation

/// A brand profile is not proof of protocol compatibility.
/// Each concrete model requires a verified connector before video sync is enabled.
struct CameraBrandProfile: Identifiable {
    let id: String
    let displayName: String
    let connectionMethod: String
    let videoIntegrationVerified: Bool
}

enum CameraCatalog {
    static let brands: [CameraBrandProfile] = [
        .init(id: "70mai", displayName: "70mai", connectionMethod: "Wi-Fi hotspot", videoIntegrationVerified: false),
        .init(id: "VIOFO", displayName: "VIOFO", connectionMethod: "Wi-Fi hotspot", videoIntegrationVerified: false),
        .init(id: "DDPAI", displayName: "DDPAI", connectionMethod: "Wi-Fi hotspot", videoIntegrationVerified: false),
        .init(id: "Thinkware", displayName: "Thinkware", connectionMethod: "Podľa modelu", videoIntegrationVerified: false),
        .init(id: "BlackVue", displayName: "BlackVue", connectionMethod: "Podľa modelu", videoIntegrationVerified: false),
        .init(id: "Garmin", displayName: "Garmin", connectionMethod: "Podľa modelu", videoIntegrationVerified: false),
        .init(id: "Nextbase", displayName: "Nextbase", connectionMethod: "Podľa modelu", videoIntegrationVerified: false),
        .init(id: "Sencor", displayName: "Sencor", connectionMethod: "Podľa modelu", videoIntegrationVerified: false),
        .init(id: "Mio MiVue", displayName: "Mio MiVue", connectionMethod: "Podľa modelu", videoIntegrationVerified: false),
        .init(id: "Navitel", displayName: "Navitel", connectionMethod: "Podľa modelu", videoIntegrationVerified: false),
        .init(id: "LAMAX", displayName: "LAMAX", connectionMethod: "Podľa modelu", videoIntegrationVerified: false),
        .init(id: "TrueCam", displayName: "TrueCam", connectionMethod: "Podľa modelu", videoIntegrationVerified: false),
        .init(id: "Niceboy", displayName: "Niceboy", connectionMethod: "Podľa modelu", videoIntegrationVerified: false),
        .init(id: "Xblitz", displayName: "Xblitz", connectionMethod: "Podľa modelu", videoIntegrationVerified: false),
        .init(id: "NavRoad", displayName: "NavRoad", connectionMethod: "Podľa modelu", videoIntegrationVerified: false),
        .init(id: "Prido", displayName: "Prido", connectionMethod: "Podľa modelu", videoIntegrationVerified: false),
        .init(id: "70mai Omni", displayName: "70mai Omni", connectionMethod: "Podľa modelu", videoIntegrationVerified: false),
        .init(id: "Vantrue", displayName: "Vantrue", connectionMethod: "Podľa modelu", videoIntegrationVerified: false),
        .init(id: "AZDOME", displayName: "AZDOME", connectionMethod: "Podľa modelu", videoIntegrationVerified: false),
        .init(id: "Wolfbox", displayName: "Wolfbox", connectionMethod: "Podľa modelu", videoIntegrationVerified: false),
        .init(id: "Kenwood", displayName: "Kenwood", connectionMethod: "Podľa modelu", videoIntegrationVerified: false),
        .init(id: "Pioneer", displayName: "Pioneer", connectionMethod: "Podľa modelu", videoIntegrationVerified: false),
        .init(id: "Transcend", displayName: "Transcend", connectionMethod: "Podľa modelu", videoIntegrationVerified: false),
        .init(id: "DOD", displayName: "DOD", connectionMethod: "Podľa modelu", videoIntegrationVerified: false),
        .init(id: "Xiaomi", displayName: "Xiaomi", connectionMethod: "Podľa modelu", videoIntegrationVerified: false),
        .init(id: "Garett", displayName: "Garett", connectionMethod: "Podľa modelu", videoIntegrationVerified: false),
        .init(id: "Blaupunkt", displayName: "Blaupunkt", connectionMethod: "Podľa modelu", videoIntegrationVerified: false),
        .init(id: "Iná", displayName: "Iná / manuálny import", connectionMethod: "Manuálny import", videoIntegrationVerified: false)
    ]

    static func profile(for brand: String) -> CameraBrandProfile? {
        brands.first { $0.id == brand }
    }
}

protocol DashcamConnector {
    var manufacturer: String { get }
    var supportedModels: [String] { get }
    func verifyCamera() async throws -> Bool
    func listRecordings() async throws -> [URL]
}

/// A safe fallback until the camera's actual protocol is reverse-engineered
/// or officially documented. Does not report a false connected state.
struct UnavailableDashcamConnector: DashcamConnector {
    let manufacturer: String
    var supportedModels: [String] { [] }
    func verifyCamera() async throws -> Bool { false }
    func listRecordings() async throws -> [URL] {
        throw NSError(domain: "RoadProofly.Camera", code: 1,
                      userInfo: [NSLocalizedDescriptionKey: "Pre tento model zatiaľ nie je overené rozhranie na získanie videí. Použi manuálny import."])
    }
}
