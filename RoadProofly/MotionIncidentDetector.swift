import Foundation
import CoreMotion

/// Experimental foreground motion detection. Phone orientation and vehicle
/// mounting affect readings; every candidate requires driver confirmation.
@MainActor
final class MotionIncidentDetector: ObservableObject {
    @Published private(set) var running = false
    @Published private(set) var candidate: String?
    @Published private(set) var lastError: String?
    private let manager = CMMotionManager()
    private var lastTrigger = Date.distantPast

    func start() {
        guard manager.isDeviceMotionAvailable else {
            lastError = "Senzory pohybu nie sú dostupné."
            return
        }
        guard !running else { return }
        manager.deviceMotionUpdateInterval = 0.1
        running = true
        lastError = nil
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, error in
            guard let self else { return }
            if let error {
                self.lastError = error.localizedDescription
                return
            }
            guard let motion else { return }
            guard Date().timeIntervalSince(self.lastTrigger) > 15 else { return }
            let a = motion.userAcceleration
            let magnitude = sqrt(a.x*a.x + a.y*a.y + a.z*a.z)
            let rotation = motion.rotationRate
            let turn = sqrt(rotation.x*rotation.x + rotation.y*rotation.y + rotation.z*rotation.z)
            if magnitude > 2.5 {
                self.candidate = "Možný náraz"
            } else if magnitude > 0.75 {
                self.candidate = "Možné prudké brzdenie alebo zrýchlenie"
            } else if turn > 2.8 {
                self.candidate = "Možný vyhýbací manéver"
            } else {
                return
            }
            self.lastTrigger = Date()
        }
    }

    func dismissCandidate() { candidate = nil }

    func stop() {
        manager.stopDeviceMotionUpdates()
        running = false
        candidate = nil
    }
}
