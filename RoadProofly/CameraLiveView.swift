import SwiftUI
import AVKit
import WebKit
import MobileVLCKit

/// Camera-agnostic live preview. HTTP HLS is supported by AVPlayer;
/// HTTP MJPEG streams can be rendered by WKWebView. Proprietary 70mai
/// RTSP uses MobileVLCKit; each camera protocol must be verified.
struct CameraLiveView: View {
    @AppStorage("cameraLiveURL") private var liveURL = ""
    @AppStorage("cameraLiveFormat") private var liveFormat = "HLS"
    @State private var player: AVPlayer?
    @State private var playing = false
    @State private var message = "Zadaj adresu streamu podporovanú tvojou kamerou."
    @State private var validatedURL: URL?
    @State private var rtspController: RTSPPlayerController?
    @StateObject private var rtspProbe = RTSPProtocolProbe()
    @AppStorage("cameraProbeHost") private var probeHost = "192.168.0.1"
    @AppStorage("cameraProbePort") private var probePort = "554"

    var body: some View {
        Form {
            Section("Živý obraz kamery") {
                TextField("http://192.168.0.1/…", text: $liveURL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                Picker("Formát", selection: $liveFormat) {
                    Text("HLS / video HTTP").tag("HLS")
                    Text("MJPEG HTTP").tag("MJPEG")
                    Text("RTSP (univerzálne)").tag("RTSP")
                }
                if liveFormat == "RTSP" {
                    Button("Načítať profil 70mai M300 (test)") { liveURL = "rtsp://192.168.0.1:554/livestream/12"; probeHost = "192.168.0.1"; probePort = "554" }
                    Text("Zdokumentované pre M300, zatiaľ neoverené na M310 Plus 3K.").font(.footnote)
                    TextField("IP adresa kamery", text: $probeHost)
                    TextField("RTSP port", text: $probePort).keyboardType(.numberPad)
                    Button(rtspProbe.busy ? "Overujem RTSP…" : "Diagnostika RTSP portu a protokolu") {
                        if let port = UInt16(probePort) { rtspProbe.test(host: probeHost, port: port, path: URL(string: liveURL)?.path ?? "/") }
                    }.disabled(rtspProbe.busy)
                    Text(rtspProbe.result).font(.footnote).textSelection(.enabled)
                }
                Text("Obraz sa prehráva bez zvuku. Vyžaduje skutočnú URL streamu konkrétneho modelu kamery. Samotná IP adresa 192.168.0.1 nie je URL živého videa.")
                    .font(.footnote).foregroundStyle(.secondary)
                Button(playing ? "Zastaviť náhľad" : "Spustiť náhľad bez zvuku") {
                    if playing { stop() } else { start() }
                }
                Text(message).font(.footnote).foregroundStyle(.secondary)
            }
            if playing, let url = validatedURL {
                Section("Náhľad") {
                    if liveFormat == "RTSP", let rtspController {
                        VStack(alignment: .leading) {
                            RTSPCameraView(controller: rtspController).frame(height: 250)
                            Text(rtspController.status).font(.footnote)
                        }
                    } else if liveFormat == "MJPEG" {
                        MJPEGCameraWebView(url: url)
                            .frame(height: 250)
                    } else if let player {
                        VideoPlayer(player: player)
                            .frame(height: 250)
                    }
                }
            }
        }
        .navigationTitle("Live kamera")
        .onDisappear { stop() }
    }

    private func start() {
        guard let url = URL(string: liveURL),
              (liveFormat == "RTSP" ? url.scheme?.lowercased() == "rtsp" : ["http", "https"].contains(url.scheme?.lowercased() ?? "")),
              let host = url.host, Self.isLocal(host) else {
            message = "Zadaj platnú lokálnu HTTP/HTTPS adresu streamu."
            return
        }
        validatedURL = url
        if liveFormat == "RTSP" {
            probeHost = host
            probePort = String(url.port ?? 554)
            rtspController = RTSPPlayerController(url: url)
        } else if liveFormat == "HLS" {
            let video = AVPlayer(url: url)
            video.isMuted = true
            video.volume = 0
            player = video
            video.play()
        }
        playing = true
        message = liveFormat == "RTSP" ? "RTSP test prebieha. Výsledok sleduj pod obrazom." : "Náhľad otvorený; dostupnosť streamu ešte nie je overená."
    }

    private func stop() {
        rtspController?.stop()
        rtspController = nil
        player?.pause()
        player = nil
        validatedURL = nil
        playing = false
    }

    private static func isLocal(_ host: String) -> Bool {
        let h = host.lowercased()
        if h.hasSuffix(".local") { return true }
        let p = h.split(separator: ".").compactMap { Int($0) }
        guard p.count == 4, p.allSatisfy({ (0...255).contains($0) }) else { return false }
        return p[0] == 10 || (p[0] == 192 && p[1] == 168) ||
            (p[0] == 172 && (16...31).contains(p[1]))
    }
}

private struct MJPEGCameraWebView: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> WKWebView {
        let view = WKWebView()
        view.isOpaque = false
        view.scrollView.isScrollEnabled = false
        view.configuration.allowsInlineMediaPlayback = true
        view.load(URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData))
        return view
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        uiView.stopLoading()
        uiView.loadHTMLString("", baseURL: nil)
    }
}

@MainActor
final class RTSPPlayerController: NSObject, ObservableObject, VLCMediaPlayerDelegate {
    @Published var status = "Pripájam sa…"
    let mediaPlayer = VLCMediaPlayer()
    init(url: URL) {
        let media = VLCMedia(url: url)
        media.addOptions(["network-caching": 350, "rtsp-tcp": true, "no-audio": true])
        super.init()
        mediaPlayer.delegate = self
        mediaPlayer.media = media
        mediaPlayer.audio?.isMuted = true
    }
    func mediaPlayerStateChanged(_ notification: Notification!) {
        switch mediaPlayer.state {
        case .playing: status = "Video sa prehráva."
        case .buffering: status = "Načítavam obraz…"
        case .opening: status = "Otváram RTSP…"
        case .error: status = "RTSP chyba: stream alebo spojenie nie je dostupné."
        case .ended: status = "Stream skončil."
        case .stopped: status = "Prehrávanie zastavené."
        default: status = "Čakám na stream…"
        }
    }
    func stop() { mediaPlayer.delegate = nil; mediaPlayer.stop() }
}

struct RTSPCameraView: UIViewRepresentable {
    let controller: RTSPPlayerController
    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .black
        controller.mediaPlayer.drawable = view
        controller.mediaPlayer.play()
        controller.mediaPlayer.audio?.isMuted = true
        return view
    }
    func updateUIView(_ uiView: UIView, context: Context) {}
}
