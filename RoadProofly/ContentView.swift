import SwiftUI
import UniformTypeIdentifiers
import PhotosUI

struct ContentView: View {
    @EnvironmentObject private var store: IncidentStore
    @EnvironmentObject private var location: LocationTracker
    @EnvironmentObject private var settings: AppSettings

    @State private var selectedIncidentID: UUID?
    @State private var isImporting = false
    @State private var showingPhotos = false
    @State private var selectedPhotoVideo: PhotosPickerItem?
    @State private var photoImportBusy = false
    @State private var importMessage: String?
    @State private var deleteTarget: UUID?
    @State private var deleteMessage: String?
    @State private var showSetup = false
    @StateObject private var motion = MotionIncidentDetector()

    private var isDriving: Bool { store.activeJourneyID != nil }

    var body: some View {
        TabView {
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        Label("RoadProofly", systemImage: "shield.lefthalf.filled")
                            .font(.largeTitle.bold())
                        Text("DEV 0.1 · Lokálna evidencia incidentov")
                            .foregroundStyle(.secondary)

                        GroupBox("Jazda") {
                            VStack(spacing: 12) {
                                Label(isDriving ? "Jazda aktívna" : "Jazda nie je spustená",
                                      systemImage: isDriving ? "car.fill" : "car")
                                Button(isDriving ? "Ukončiť jazdu" : "Spustiť jazdu") {
                                    if isDriving {
                                        store.stopJourney()
                                        if store.activeJourneyID == nil {
                                            location.stop()
                                            motion.stop()
                                        }
                                    } else {
                                        store.startJourney()
                                        if store.activeJourneyID != nil {
                                            location.start()
                                            if settings.captureMode == CaptureMode.combined.rawValue { motion.start() }
                                        }
                                    }
                                }
                                .buttonStyle(.borderedProminent)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(8)
                        }

                        Button {
                            store.markIncident(location: location.currentLocation, secondsBefore: settings.secondsBefore, secondsAfter: settings.secondsAfter)
                        } label: {
                            Label("OZNAČIŤ INCIDENT", systemImage: "exclamationmark.triangle.fill")
                                .font(.title3.bold())
                                .frame(maxWidth: .infinity, minHeight: 100)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.orange)
                        .disabled(!isDriving)

                        if let candidate = motion.candidate {
                            GroupBox("Senzory zaznamenali možnú udalosť") {
                                Text(candidate).font(.headline)
                                Text("Automatické vyhodnotenie je experimentálne a môže byť nepresné.")
                                    .font(.footnote).foregroundStyle(.secondary)
                                Button("Potvrdiť a uložiť incident") {
                                    store.markIncident(location: location.currentLocation, secondsBefore: settings.secondsBefore, secondsAfter: settings.secondsAfter)
                                    motion.dismissCandidate()
                                }
                                Button("Ignorovať") { motion.dismissCandidate() }
                            }
                        }
                        NavigationLink {
                            CameraLiveView().id(settings.cameraProfiles.activeID)
                        } label: {
                            Label("Živý obraz kamery (bez zvuku)", systemImage: "video")
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .buttonStyle(.bordered)
                        GroupBox("Stav") {
                            VStack(alignment: .leading, spacing: 8) {
                                Label(location.currentLocation == nil ? "GPS: bez aktuálnej polohy" : "GPS: poloha dostupná",
                                      systemImage: "location")
                                Label("Kamera: " + settings.connectionMessage, systemImage: "wifi")
                                Label("Incidenty: \(store.incidents.count)", systemImage: "tray.full")
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        if let error = store.storageError {
                            Text(error).foregroundStyle(.red)
                        }
                        if let error = location.locationError {
                            Text("GPS: \(error)").foregroundStyle(.secondary)
                        }
                        Text("Automatické získanie videa a fungovanie na pozadí nie sú overené. Prístup ku kamere závisí od modelu. Počas jazdy nemanipulujte s telefónom.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .padding()
                }
                .navigationTitle("Jazda")
            }
            .tabItem { Label("Jazda", systemImage: "car") }

            NavigationStack {
                List(store.incidents) { incident in
                    VStack(alignment: .leading, spacing: 5) {
                        Text(incident.occurredAt, format: .dateTime.day().month().year().hour().minute().second())
                            .font(.headline)
                        if !incident.notes.isEmpty {
                            Text(incident.notes).font(.subheadline)
                        }
                        Text(incident.status.rawValue)
                            .foregroundStyle(.secondary)
                        if let hash = incident.videoSHA256 {
                            Text("SHA-256: " + String(hash.prefix(16)) + "…")
                                .font(.caption2.monospaced())
                                .foregroundStyle(.secondary)
                        }

                        NavigationLink("Detail, mapa a poznámky") {
                            IncidentDetailView(incidentID: incident.id)
                        }
                        Button("Vybrať video alebo úseky z karty") {
                            selectedIncidentID = incident.id
                            isImporting = true
                        }
                        .buttonStyle(.bordered)
                        .accessibilityLabel("Importovať video k incidentu")

                        Button(photoImportBusy ? "Importujem video…" : "Vybrať video z Fotiek") {
                            selectedIncidentID = incident.id
                            showingPhotos = true
                        }
                        .buttonStyle(.bordered)
                        .disabled(photoImportBusy)

                        Text(incident.latitude.map { String(format: "GPS: %.5f, %.5f", $0, incident.longitude ?? 0) } ?? "GPS: nezaznamenané")
                            .font(.caption)
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button(role: .destructive) {
                            deleteTarget = incident.id
                        } label: {
                            Label("Zmazať", systemImage: "trash")
                        }
                        .disabled(incident.isProtected == true)
                    }
                    .contextMenu {
                        Button(role: .destructive) {
                            deleteTarget = incident.id
                        } label: {
                            Label("Zmazať incident", systemImage: "trash")
                        }
                        .disabled(incident.isProtected == true)
                    }
                }
                .overlay {
                    if store.incidents.isEmpty {
                        ContentUnavailableView("Zatiaľ žiadne incidenty", systemImage: "tray")
                    }
                }
                .confirmationDialog("Naozaj zmazať incident?", isPresented: Binding(
                    get: { deleteTarget != nil },
                    set: { if !$0 { deleteTarget = nil } }
                ), titleVisibility: .visible) {
                    Button("Zmazať incident aj uložené video", role: .destructive) {
                        if let id = deleteTarget {
                            do { try store.deleteIncident(id) }
                            catch { deleteMessage = error.localizedDescription }
                        }
                        deleteTarget = nil
                    }
                    Button("Zrušiť", role: .cancel) { deleteTarget = nil }
                } message: {
                    Text("Zmaže záznam a jeho originál uložený v RoadProofly. Súbory v kamere ani vo Fotkách sa nezmažú.")
                }
                .alert("Mazanie incidentu", isPresented: Binding(
                    get: { deleteMessage != nil },
                    set: { if !$0 { deleteMessage = nil } }
                )) {
                    Button("OK") { deleteMessage = nil }
                } message: {
                    Text(deleteMessage ?? "")
                }
                .photosPicker(isPresented: $showingPhotos, selection: $selectedPhotoVideo, matching: .videos)
                .onChange(of: selectedPhotoVideo) { _, item in
                            guard let item, let id = selectedIncidentID else { return }
                            photoImportBusy = true
                            Task {
                                defer {
                                    photoImportBusy = false
                                    selectedPhotoVideo = nil
                                }
                                do {
                                    guard let movie = try await item.loadTransferable(type: ImportedCameraMovie.self) else {
                                        throw CocoaError(.fileReadUnknown)
                                    }
                                    defer { try? FileManager.default.removeItem(at: movie.url) }
                                    try await store.attachVideo(from: movie.url, to: id)
                                    importMessage = "Video z Fotiek bezpečne uložené k incidentu."
                                } catch {
                                    importMessage = "Import z Fotiek zlyhal: " + error.localizedDescription
                                }
                            }
                        }
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu("Správa") {
                            ForEach(store.incidents.filter { $0.isProtected != true }) { incident in
                                Button(role: .destructive) {
                                    deleteTarget = incident.id
                                } label: {
                                    Text("Zmazať " + incident.occurredAt.formatted(date: .abbreviated, time: .shortened))
                                }
                            }
                        }
                    }
                }
                .navigationTitle("Incidenty")
                .fileImporter(isPresented: $isImporting,
                              allowedContentTypes: [.movie, .mpeg4Movie],
                              allowsMultipleSelection: true) { result in
                    guard let id = selectedIncidentID else { return }
                    switch result {
                    case .success(let urls):
                        guard let incident = store.incidents.first(where: { $0.id == id }) else { return }
                        Task {
                            do {
                                let match = try await CameraFileSelection.select(from: urls, at: incident.occurredAt)
                                try await store.attachVideo(from: match.url, to: id, recordingStart: match.startedAt)
                                importMessage = "Originál bol skopírovaný a overený."
                            } catch {
                                importMessage = "Import zlyhal: " + error.localizedDescription
                            }
                        }
                    case .failure(let error):
                        importMessage = "Výber videa zlyhal: " + error.localizedDescription
                    }
                }
                .alert("Import videa", isPresented: Binding(
                    get: { importMessage != nil },
                    set: { if !$0 { importMessage = nil } }
                )) {
                    Button("OK") { importMessage = nil }
                } message: {
                    Text(importMessage ?? "")
                }
            }
            .tabItem { Label("Incidenty", systemImage: "list.bullet.rectangle") }

            NavigationStack {
                List(store.journeys) { journey in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(journey.startedAt, format: .dateTime.day().month().year().hour().minute())
                            .font(.headline)
                        Text(journey.endedAt == nil ? "Neukončená jazda" : "Ukončená jazda")
                            .foregroundStyle(.secondary)
                        Text("Incidenty: \(store.incidents.filter { $0.journeyID == journey.id }.count)")
                            .font(.caption)
                    }
                }
                .overlay {
                    if store.journeys.isEmpty {
                        ContentUnavailableView("Žiadne uložené jazdy", systemImage: "car")
                    }
                }
                .navigationTitle("História jázd")
            }
            .tabItem { Label("Jazdy", systemImage: "clock.arrow.circlepath") }

            NavigationStack { SettingsView().id(settings.cameraProfiles.activeID) }
                .tabItem { Label("Nastavenia", systemImage: "gearshape") }
        }
        .onAppear { showSetup = !settings.setupComplete }
        .sheet(isPresented: $showSetup) {
            NavigationStack {
                SettingsView().id(settings.cameraProfiles.activeID)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Dokončiť") {
                                settings.setupComplete = true
                                showSetup = false
                            }
                        }
                    }
            }
        }
    }
}
