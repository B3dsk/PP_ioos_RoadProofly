import SwiftUI

@main
struct RoadProoflyApp: App {
    @StateObject private var store = IncidentStore()
    @StateObject private var location = LocationTracker()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .environmentObject(location)
        }
    }
}
