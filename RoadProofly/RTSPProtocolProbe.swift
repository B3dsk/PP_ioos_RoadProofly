import Foundation
import Network

/// Read-only RTSP OPTIONS probe; does not authenticate, pair, or change camera settings.
@MainActor
final class RTSPProtocolProbe: ObservableObject {
    @Published var result = "RTSP ešte neoverené."
    @Published var busy = false
    private var connection: NWConnection?

    func test(host: String = "192.168.0.1", port: UInt16 = 554, path: String = "/livestream/12") {
        guard !busy else { return }
        busy = true
        result = "Pripájam sa na RTSP port \(port)…"
        let conn = NWConnection(host: NWEndpoint.Host(host), port: NWEndpoint.Port(rawValue: port)!, using: .tcp)
        connection = conn
        let queue = DispatchQueue(label: "roadproofly.rtsp.probe")
        let request = "OPTIONS rtsp://\(host):\(port)\(path) RTSP/1.0\r\nCSeq: 1\r\nUser-Agent: RoadProofly-Diagnostics\r\n\r\n"
        var completed = false
        func finish(_ message: String) {
            guard !completed else { return }
            completed = true
            conn.cancel()
            Task { @MainActor in
                self.result = message
                self.busy = false
                self.connection = nil
            }
        }
        conn.stateUpdateHandler = { state in
            switch state {
            case .ready:
                conn.send(content: Data(request.utf8), completion: .contentProcessed { error in
                    if let error { finish("RTSP odoslanie zlyhalo: " + error.localizedDescription); return }
                    conn.receive(minimumIncompleteLength: 1, maximumLength: 8192) { data, _, _, error in
                        if let error { finish("RTSP odpoveď zlyhala: " + error.localizedDescription); return }
                        guard let data, let response = String(data: data, encoding: .utf8), !response.isEmpty else {
                            finish("RTSP port prijal spojenie, ale nevrátil čitateľnú odpoveď.")
                            return
                        }
                        let lines = response.components(separatedBy: "\r\n")
                        let status = lines.first ?? "Bez stavového riadka"
                        let publicHeader = lines.first(where: { $0.lowercased().hasPrefix("public:") }) ?? ""
                        finish("RTSP odpoveď: " + status + (publicHeader.isEmpty ? "" : "\n" + publicHeader))
                    }
                })
            case .failed(let error): finish("RTSP port \(port) nedostupný: " + error.localizedDescription)
            case .cancelled: break
            default: break
            }
        }
        conn.start(queue: queue)
        queue.asyncAfter(deadline: .now() + 6) { finish("RTSP timeout: kamera na porte 554 neodpovedala do 6 sekúnd.") }
    }
}
