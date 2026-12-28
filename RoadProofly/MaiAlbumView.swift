import SwiftUI

struct MaiAlbumView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var store: IncidentStore
    @AppStorage("cameraLocalIP") private var savedHost = ""
    @State private var address = ""
    @State private var camera: MaiCamera?
    @State private var token: String?
    @State private var movies: [MaiMovie] = []
    @State private var message = ""
    @State private var busy = false
    @State private var hasSavedPairing = false

    var body: some View {
        List {
            Section("Párovanie cez Wi-Fi") {
                TextField("IP adresa kamery", text: $address)
                    .keyboardType(.decimalPad).disabled(busy || token != nil)
                Text("Pripoj iPhone k Wi-Fi kamery a zadaj jej skutočnú lokálnu IP adresu. Aplikácia nesmie predpokladať rovnakú adresu pre všetky modely. Pri párovaní potvrď požiadavku na kamere.")
                if hasSavedPairing && token == nil {
                    Button("Pripojiť spárovanú kameru") {
                        perform {
                            guard let saved = try MaiPairingStore.read(settings.cameraProfiles.pairingAccount(host: address)) else {
                                throw MaiCamera.Failure("Spáruj kameru jej fyzickým tlačidlom.")
                            }
                            let client = try makeClient()
                            try await client.register(token: saved)
                            token = saved
                            message = "Kamera prijala uložené párovanie."
                        }
                    }.disabled(busy)
                }
                Button(hasSavedPairing ? "Spárovať znova tlačidlom kamery" : "Spárovať kameru") {
                    perform {
                        let client = try makeClient()
                        message = "Potvrď prístup na kamere."
                        let confirmed = try await client.pair()
                        try MaiPairingStore.save(confirmed, host: settings.cameraProfiles.pairingAccount(host: address))
                        token = confirmed
                        hasSavedPairing = true
                        savedHost = address
                        message = "Kamera potvrdila prístup."
                    }
                }.disabled(busy || token != nil)
            }
            if let camera, let token {
                Section("Videá v kamere") {
                    Text("Album otváraj pri zaparkovanom vozidle. Kamera môže počas prezerania alebo prenosu pozastaviť nahrávanie.")
                    Button("Otvoriť album a načítať záznamy") {
                        perform {
                            movies = []
                            movies = try await camera.list(token: token)
                            message = "Počet videí: \(movies.count). Album zatvorený."
                        }
                    }.disabled(busy || store.activeJourneyID != nil)
                    ForEach(movies) { movie in
                        Menu(movie.url.lastPathComponent) {
                            ForEach(store.incidents) { incident in
                                Button(incident.occurredAt.formatted(date: .abbreviated, time: .standard)) {
                                    perform {
                                        message = "Sťahujem " + movie.url.lastPathComponent
                                        let url = try await camera.download(movie, token: token)
                                        defer { try? FileManager.default.removeItem(at: url) }
                                        try await store.attachVideo(from: url, to: incident.id, recordingStart: CameraFileSelection.startTime(of: movie.url))
                                        message = "Originál je uložený pri vybranom incidente."
                                    }
                                }
                            }
                        }.disabled(busy || store.incidents.isEmpty || store.activeJourneyID != nil)
                    }
                    if !movies.isEmpty && store.incidents.isEmpty { Text("Na priradenie videa najprv vytvor incident.") }
                }
            }
            if !message.isEmpty { Text(message).accessibilityLabel(message) }
            if busy { ProgressView() }
        }
        .navigationTitle("Album 70mai")
        .navigationBarBackButtonHidden(busy)
        .onAppear { address = savedHost }
        .onChange(of: address, initial: true) { _, host in
            hasSavedPairing = (try? MaiPairingStore.read(settings.cameraProfiles.pairingAccount(host: host))) != nil
        }
        .onDisappear {
            if !busy { camera?.close(); camera = nil; token = nil; movies = [] }
        }
    }

    private func makeClient() throws -> MaiCamera {
        let client = try MaiCamera(host: address, clientIP: MaiCamera.wifiIP())
        camera?.close()
        camera = client
        return client
    }

    private func perform(_ action: @escaping @MainActor () async throws -> Void) {
        guard !busy else { return }
        busy = true
        Task { @MainActor in
            defer { busy = false }
            do { try await action() }
            catch { message = error.localizedDescription }
        }
    }
}
